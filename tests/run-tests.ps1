# Self-test: runs devkit CLI, hooks and installer against temp folders. Touches nothing real.
$ErrorActionPreference = 'Continue'
$repoRoot = Split-Path -Parent $PSScriptRoot
$hooks = Join-Path $repoRoot 'claude\hooks\devkit'
$tmp = Join-Path ([IO.Path]::GetTempPath()) ("devkit-test-" + [guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory -Force -Path $tmp | Out-Null
$env:DEVKIT_HOME = Join-Path $tmp 'devkit-home'
$proj = Join-Path $tmp 'proj'
$script:fail = 0; $script:pass = 0

function Check([string]$name, [bool]$ok) {
    if ($ok) { $script:pass++; Write-Host "ok   $name" } else { $script:fail++; Write-Host "FAIL $name" -ForegroundColor Red }
}
function DK { $out = & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $hooks 'devkit.ps1') @args 2>&1; return ($out -join "`n") }
function Hook([string]$file, $obj) {
    $json = $obj | ConvertTo-Json -Depth 5 -Compress
    $null = $json | & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $hooks $file) 2>$null
    return $LASTEXITCODE
}
function HookOut([string]$file, $obj) {
    $json = $obj | ConvertTo-Json -Depth 5 -Compress
    return (($json | & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $hooks $file) 2>$null) -join "`n")
}

# --- project id normalization ---
. (Join-Path $hooks 'devkit-lib.ps1')
New-Item -ItemType Directory -Force -Path $proj | Out-Null
Push-Location $proj
git init -q 2>$null; git config user.email t@t; git config user.name t
Set-Content -Path a.txt -Value 'a'; git add a.txt; git commit -qm init 2>$null
git remote add origin https://github.com/Acme/Demo.git
$id1 = Get-ProjectId $proj
git remote set-url origin git@github.com:acme/demo.git
$id2 = Get-ProjectId $proj
Check 'same id for https and ssh remotes' ($id1 -eq $id2 -and $id1 -like 'demo-*')

# --- CLI ---
$s = DK status
Check 'status before init: profile no' ($s -match 'profile: no')
$null = DK init
Check 'init creates memory dir' (Test-Path (Join-Path $env:DEVKIT_HOME "projects\$id1\lessons.md"))
$null = DK set-base
Set-Content -Path b.txt -Value 'b'; git add b.txt; git commit -qm b 2>$null
$s = DK status
Check 'stale files detected' ($s -match 'map_stale_files: 1' -and $s -match 'b.txt')
# pre-existing project hook, must keep running after devkit installs its own
[IO.File]::WriteAllText((Join-Path $proj '.git\hooks\pre-commit'), "#!/bin/sh`ntouch orig-hook-ran`nexit 0`n")
$null = DK new-task 'Exportar CSV!'
$s = DK status
Check 'new-task slug sanitized' ($s -match 'active_task: exportar-csv')
$temp = Join-Path $proj '_devkit-temp'
Check 'temp task folder created in repo with README' ((Test-Path (Join-Path $temp 'exportar-csv')) -and (Test-Path (Join-Path $temp 'LEIA-ME.md')))
Set-Content -Path (Join-Path $temp 'exportar-csv\spec.md') -Value 'x'
$gs = (git status --porcelain --untracked-files=all) -join "`n"
Check 'temp folder visible to git as untracked' ($gs -match '\?\? _devkit-temp/')
Check 'project .gitignore untouched' (-not (Test-Path (Join-Path $proj '.gitignore')))
Check 'pre-commit hook installed, original kept' ((Get-Content -Raw '.git\hooks\pre-commit') -match 'devkit-pre-commit' -and (Test-Path '.git\hooks\pre-commit.devkit-orig'))
git add -f _devkit-temp 2>$null; git commit -qm 'should fail' 2>$null; $code = $LASTEXITCODE
Check 'real commit with temp folder rejected by hook' ($code -ne 0)
git restore --staged _devkit-temp 2>$null
Set-Content -Path c.txt -Value 'c'; git add c.txt; git commit -qm c 2>$null; $code = $LASTEXITCODE
Check 'normal commit passes and original hook still runs' ($code -eq 0 -and (Test-Path 'orig-hook-ran'))
Remove-Item orig-hook-ran -ErrorAction SilentlyContinue
$o = DK set approved_plan x
Check 'set refuses approved_* keys' ($o -match 'error')
$null = DK set route 'plan>implement>review>pr'
$null = DK await plan

# --- approval hook ---
$ctxObj = @{ cwd = $proj }
$o = HookOut 'prompt-submit.ps1' @{ cwd = $proj; prompt = 'aprovado, mas muda X' }
$st = DK status
Check 'non-exact approval not recorded' (-not ($st -match 'approved_plan'))
$o = HookOut 'prompt-submit.ps1' @{ cwd = $proj; prompt = 'Aprovado!' }
$st = DK status
Check 'exact approval recorded' ($st -match 'approved_plan: \d' -and $o -match "approved gate 'plan'")

# --- guard: plan mode ---
$null = DK mode plan
$taskFile = Join-Path $temp 'exportar-csv\plan.md'
$stateFile = Join-Path $env:DEVKIT_HOME "projects\$id1\tasks\exportar-csv\state.md"
Check 'plan: edit in repo blocked' ((Hook 'guard.ps1' @{ cwd = $proj; tool_name = 'Edit'; tool_input = @{ file_path = (Join-Path $proj 'a.txt') } }) -eq 2)
Check 'plan: write to temp task folder allowed' ((Hook 'guard.ps1' @{ cwd = $proj; tool_name = 'Write'; tool_input = @{ file_path = $taskFile } }) -eq 0)
Check 'plan: git commit blocked' ((Hook 'guard.ps1' @{ cwd = $proj; tool_name = 'Bash'; tool_input = @{ command = 'git add . && git commit -m x' } }) -eq 2)
Check 'plan: git diff allowed' ((Hook 'guard.ps1' @{ cwd = $proj; tool_name = 'Bash'; tool_input = @{ command = 'git diff --stat' } }) -eq 0)
Check 'state.md edit blocked' ((Hook 'guard.ps1' @{ cwd = $proj; tool_name = 'Write'; tool_input = @{ file_path = $stateFile } }) -eq 2)
Check '.git/hooks edit blocked' ((Hook 'guard.ps1' @{ cwd = $proj; tool_name = 'Write'; tool_input = @{ file_path = (Join-Path $proj '.git\hooks\pre-commit') } }) -eq 2)
Check 'git add -f temp blocked' ((Hook 'guard.ps1' @{ cwd = $proj; tool_name = 'Bash'; tool_input = @{ command = 'git add -f _devkit-temp/x' } }) -eq 2)
Check 'git add . blocked while temp exists' ((Hook 'guard.ps1' @{ cwd = $proj; tool_name = 'Bash'; tool_input = @{ command = 'git add .' } }) -eq 2)
Check 'git add -A blocked while temp exists' ((Hook 'guard.ps1' @{ cwd = $proj; tool_name = 'PowerShell'; tool_input = @{ command = 'git add -A; git status' } }) -eq 2)

# --- guard: exec mode ---
$null = DK mode exec
Check 'exec: edit in repo allowed' ((Hook 'guard.ps1' @{ cwd = $proj; tool_name = 'Edit'; tool_input = @{ file_path = (Join-Path $proj 'a.txt') } }) -eq 0)
Check 'exec: prisma migrate blocked' ((Hook 'guard.ps1' @{ cwd = $proj; tool_name = 'PowerShell'; tool_input = @{ command = 'npx prisma migrate dev' } }) -eq 2)
Check 'exec: npm run migrate blocked' ((Hook 'guard.ps1' @{ cwd = $proj; tool_name = 'Bash'; tool_input = @{ command = 'npm run db:migrate' } }) -eq 2)
Check 'exec: commit without review blocked' ((Hook 'guard.ps1' @{ cwd = $proj; tool_name = 'Bash'; tool_input = @{ command = 'git commit -m x' } }) -eq 2)
Check 'exec: tests allowed' ((Hook 'guard.ps1' @{ cwd = $proj; tool_name = 'Bash'; tool_input = @{ command = 'npm test' } }) -eq 0)
Check 'exec: git add explicit file allowed' ((Hook 'guard.ps1' @{ cwd = $proj; tool_name = 'Bash'; tool_input = @{ command = 'git add src/a.ts src/b.ts' } }) -eq 0)
Check 'commit --no-verify blocked' ((Hook 'guard.ps1' @{ cwd = $proj; tool_name = 'Bash'; tool_input = @{ command = 'git commit --no-verify -m x' } }) -eq 2)
Check 'approved_ in command blocked' ((Hook 'guard.ps1' @{ cwd = $proj; tool_name = 'Bash'; tool_input = @{ command = 'echo approved_review: x >> state.md' } }) -eq 2)

# --- guard: always ---
$null = DK mode off
Check 'force push blocked' ((Hook 'guard.ps1' @{ cwd = $proj; tool_name = 'Bash'; tool_input = @{ command = 'git push origin main --force' } }) -eq 2)
Set-Content -Path (Join-Path $env:DEVKIT_HOME "projects\$id1\profile.md") -Value "name: demo`nprod_markers: prod-db.acme.com, PROD_DATABASE_URL"
Check 'prod marker blocked' ((Hook 'guard.ps1' @{ cwd = $proj; tool_name = 'Bash'; tool_input = @{ command = 'psql -h prod-db.acme.com' } }) -eq 2)
Check 'off: normal command allowed' ((Hook 'guard.ps1' @{ cwd = $proj; tool_name = 'Bash'; tool_input = @{ command = 'git status' } }) -eq 0)
Check 'git add -f blocked' ((Hook 'guard.ps1' @{ cwd = $proj; tool_name = 'Bash'; tool_input = @{ command = 'git add -f src/a.ts' } }) -eq 2)
Check 'git add combined -Af blocked' ((Hook 'guard.ps1' @{ cwd = $proj; tool_name = 'Bash'; tool_input = @{ command = 'git status && git add -Af src' } }) -eq 2)
Check 'git add --force blocked' ((Hook 'guard.ps1' @{ cwd = $proj; tool_name = 'PowerShell'; tool_input = @{ command = 'git add --force src/a.ts' } }) -eq 2)
Check 'git add then commit -F allowed' ((Hook 'guard.ps1' @{ cwd = $proj; tool_name = 'Bash'; tool_input = @{ command = 'git add src/a.ts && git commit -F msg.txt' } }) -eq 0)
Check 'git add text inside a search allowed' ((Hook 'guard.ps1' @{ cwd = $proj; tool_name = 'Bash'; tool_input = @{ command = 'grep -rn "git add -f" docs' } }) -eq 0)
Check 'temp name outside git add allowed' ((Hook 'guard.ps1' @{ cwd = $proj; tool_name = 'Bash'; tool_input = @{ command = 'git add src/a.ts; ls _devkit-temp' } }) -eq 0)
Check 'non-devkit repo ignored' ((Hook 'guard.ps1' @{ cwd = $tmp; tool_name = 'Bash'; tool_input = @{ command = 'git push -f' } }) -eq 0)

# --- session start ---
$null = DK mode plan
$o = HookOut 'session-start.ps1' @{ cwd = $proj }
$st = DK status
Check 'session-start injects profile and resets mode' ($o -match 'prod_markers' -and $o -match 'active_task: exportar-csv' -and $st -match 'mode: off')

$null = DK done
$st = DK status
Check 'done clears active task' ($st -match 'active_task: none')
Check 'done keeps temp docs' (Test-Path (Join-Path $temp 'exportar-csv\spec.md'))
$null = DK clean exportar-csv
Check 'clean removes temp folder' (-not (Test-Path $temp))
Pop-Location

# --- installer ---
$ch = Join-Path $tmp 'claude-home'
New-Item -ItemType Directory -Force -Path $ch | Out-Null
[IO.File]::WriteAllText((Join-Path $ch 'settings.json'), '{"theme":"auto","hooks":{"PreToolUse":[{"matcher":"Bash","hooks":[{"type":"command","command":"other.sh"}]}]}}')
& powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $repoRoot 'install.ps1') -ClaudeHome $ch | Out-Null
& powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $repoRoot 'install.ps1') -ClaudeHome $ch | Out-Null
$set = [IO.File]::ReadAllText((Join-Path $ch 'settings.json')) | ConvertFrom-Json
$pre = @($set.hooks.PreToolUse)
Check 'installer keeps other settings and hooks' ($set.theme -eq 'auto' -and ($pre | ConvertTo-Json -Depth 10) -match 'other.sh')
Check 'installer is idempotent (one devkit entry per event)' ($pre.Count -eq 2 -and @($set.hooks.SessionStart).Count -eq 1 -and @($set.hooks.UserPromptSubmit).Count -eq 1 -and @($set.hooks.PostToolUse).Count -eq 1)
Check 'hooks array stays an array' ($set.hooks.SessionStart[0].hooks[0].command -match 'session-start.ps1')
$skill = [IO.File]::ReadAllText((Join-Path $ch 'skills\dev\SKILL.md'))
Check 'help and steps copied' ((Test-Path (Join-Path $ch 'skills\dev\help.md')) -and (Test-Path (Join-Path $ch 'skills\dev\steps\plan.md')))
Check 'skill path placeholder replaced' (-not $skill.Contains('{{DEVKIT}}') -and $skill.Contains('hooks/devkit/devkit.ps1'))
$cm = [IO.File]::ReadAllText((Join-Path $ch 'CLAUDE.md'))
Check 'CLAUDE.md block written once' (([regex]::Matches($cm, 'devkit:start')).Count -eq 1)
& powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $repoRoot 'uninstall.ps1') -ClaudeHome $ch | Out-Null
$set = [IO.File]::ReadAllText((Join-Path $ch 'settings.json')) | ConvertFrom-Json
Check 'uninstall removes only devkit' ((-not (Test-Path (Join-Path $ch 'skills\dev'))) -and @($set.hooks.PreToolUse).Count -eq 1 -and -not $set.hooks.PSObject.Properties['SessionStart'])

# --- self-update ---
# upstream (bare) <- src clone (current working tree committed) ; install from src ; publish a new commit upstream
$upstream = Join-Path $tmp 'upstream.git'
$src = Join-Path $tmp 'src'
$work = Join-Path $tmp 'work'
git clone -q --bare $repoRoot $upstream 2>$null
git clone -q $upstream $src 2>$null
$null = robocopy $repoRoot $src /E /XD .git /NFL /NDL /NJH /NJS /NP
git -C $src -c user.email=t@t -c user.name=t commit -qam wip 2>$null; git -C $src add -A 2>$null
git -C $src -c user.email=t@t -c user.name=t commit -qm wip2 2>$null; git -C $src push -q origin HEAD 2>$null
$ch2 = Join-Path $tmp 'claude-home2'
New-Item -ItemType Directory -Force -Path $ch2 | Out-Null
& powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $src 'install.ps1') -ClaudeHome $ch2 | Out-Null
$dk2 = Join-Path $ch2 'hooks\devkit\devkit.ps1'
function DK2 { $out = & powershell -NoProfile -ExecutionPolicy Bypass -File $dk2 @args 2>&1; return ($out -join "`n") }
Push-Location $tmp
$o = DK2 update-check
Check 'update-check: none right after install' ($o -match 'update: none')
git clone -q $upstream $work 2>$null
Add-Content -Path (Join-Path $work 'README.md') -Value 'nova linha'
git -C $work -c user.email=t@t -c user.name=t commit -qam 'feat: novidade de teste' 2>$null; git -C $work push -q origin HEAD 2>$null
$o = DK2 update-check
Check 'update-check: available with commit subject' ($o -match 'update: available' -and $o -match 'commits: 1' -and $o -match 'novidade de teste')
$null = DK2 update-skip
Check 'update-skip: same version not offered again' ((DK2 update-check) -match 'update: skipped')
$o = DK2 update
Check 'update: pulls and reinstalls' ($o -match 'updated: ' -and (Get-Content -Raw (Join-Path $src 'README.md')) -match 'nova linha')
Check 'update-check: none after update' ((DK2 update-check) -match 'update: none')
Check 'update: hooks still installed' (Test-Path (Join-Path $ch2 'hooks\devkit\guard.ps1'))
Rename-Item (Join-Path $tmp 'upstream.git') 'gone.git'
Check 'update-check: unknown when offline' ((DK2 update-check) -match 'update: unknown')
Pop-Location

Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
Write-Host "`n$($script:pass) passed, $($script:fail) failed"
if ($script:fail -gt 0) { exit 1 }
