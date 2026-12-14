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
Check 'non-devkit repo ignored' ((Hook 'guard.ps1' @{ cwd = $tmp; tool_name = 'Bash'; tool_input = @{ command = 'git push -f' } }) -eq 0)

# --- legacy code reading ---
$profPath = Join-Path $env:DEVKIT_HOME "projects\$id1\profile.md"
Add-Content -Path $profPath -Value "read_max_lines: 50   # test`nignore_paths: generated/, *.gen.ts"
$ts = @('export class Foo {', '  constructor() {}', '  bar(x: number): number {', '    return helper(x)', '  }', '}', '')
$ts += (1..60 | ForEach-Object { "// filler $_" })
$ts += @('export function helper(n: number) {', '  return n + 1', '}', 'export const arrow = async (a: string) => a', 'export interface Shape { w: number }')
Set-Content -Path big.ts -Value $ts
Set-Content -Path user.ts -Value "import { helper } from './big'`nconst v = helper(1)`nconst w = helper(2)"
Set-Content -Path legacy.pas -Value "unit Legacy;`ninterface`ntype`n  TCliente = class`n  end;`nimplementation`nprocedure TCliente.Salvar;`nbegin`nend;`nfunction CalcularTotal(a: Integer): Integer;`nbegin`nend;"
Set-Content -Path util.py -Value "class Repo:`n    def load(self):`n        pass`n`nasync def fetch_all():`n    pass"
Set-Content -Path Mod.vb -Value "Public Class Pedido`n  Public Function Total() As Decimal`n  End Function`n  Private Sub Gravar()`n  End Sub`nEnd Class"
Set-Content -Path q.sql -Value "create or replace function public.increment_view(id uuid) returns void as `$`$ begin end `$`$;`nCREATE TABLE IF NOT EXISTS clientes (id int);"
Set-Content -Path Svc.cs -Value "namespace A {`n  public class ClienteService {`n    public async Task<int> Salvar(int x) {`n      return x;`n    }`n  }`n}"
Set-Content -Path x.php -Value "<?php`nclass Nota {`n  public function emitir() {}`n}`nfunction calcula_imposto(`$v) {}"
New-Item -ItemType Directory -Force generated, node_modules | Out-Null
Set-Content -Path generated\g.ts -Value 'export const a = 1'
Set-Content -Path node_modules\lib.js -Value 'module.exports = 1'
Set-Content -Path app.min.js -Value ('var a=1;' * 400)
git add big.ts user.ts legacy.pas util.py Mod.vb q.sql Svc.cs x.php generated/g.ts app.min.js; git commit -qm legacy 2>$null

$o = DK outline big.ts
Check 'outline TS: class, method, function, arrow, interface with ranges' ($o -match '1-\d+ class Foo' -and $o -match '3-\d+ method\s+bar' -and $o -match '68-\d+ func helper' -and $o -match 'func arrow' -and $o -match 'iface Shape' -and $o -match 'lines: 72')
$o = DK outline legacy.pas util.py Mod.vb q.sql Svc.cs x.php
Check 'outline Pascal' ($o -match 'class\s+TCliente' -and $o -match 'func\s+TCliente.Salvar' -and $o -match 'func\s+CalcularTotal')
Check 'outline Python' ($o -match 'class Repo' -and $o -match 'func\s+load' -and $o -match 'func fetch_all')
Check 'outline VB' ($o -match 'class Pedido' -and $o -match 'func\s+Total' -and $o -match 'func\s+Gravar')
Check 'outline SQL' ($o -match 'sql public.increment_view' -and $o -match 'sql clientes')
Check 'outline C#' ($o -match 'class\s+ClienteService' -and $o -match 'method\s+Salvar')
Check 'outline PHP' ($o -match 'class Nota' -and $o -match 'func\s+emitir' -and $o -match 'func calcula_imposto')
$o = DK refs helper
Check 'refs groups by file' ($o -match 'hits: 5 \| files: 2' -and $o -match 'user.ts \(3\): 1,2,3')
$o = DK hotspots 5
Check 'hotspots lists big file and ignores generated' ($o -match '72 \| \d+ \| no \| big.ts' -and -not ($o -match 'generated/g.ts'))

$cardDir = Join-Path $env:DEVKIT_HOME "projects\$id1\cards"
New-Item -ItemType Directory -Force $cardDir | Out-Null
Set-Content -Path (Join-Path $cardDir 'core.md') -Value "area: core`nfiles: big.ts, user.ts`nhashes:`nupdated:`npurpose: test"
Check 'card unsealed before seal' ((DK cards) -match 'core \| unsealed')
$null = DK card-seal core
Check 'card ok after seal' ((DK cards) -match 'core \| ok')
Add-Content -Path user.ts -Value 'const z = 3'
$o = DK cards
Check 'card stale after file change, names changed file' ($o -match 'core \| stale' -and $o -match 'changed: user.ts' -and -not ($o -match 'changed: big.ts'))
Check 'status reports stale card' ((DK status) -match 'not ok: core=stale')

$big = Join-Path $proj 'big.ts'
Check 'read: big file without limit blocked' ((Hook 'guard.ps1' @{ cwd = $proj; tool_name = 'Read'; tool_input = @{ file_path = $big } }) -eq 2)
Check 'read: big file with small range allowed' ((Hook 'guard.ps1' @{ cwd = $proj; tool_name = 'Read'; tool_input = @{ file_path = $big; offset = 60; limit = 40 } }) -eq 0)
Check 'read: limit above read_max blocked' ((Hook 'guard.ps1' @{ cwd = $proj; tool_name = 'Read'; tool_input = @{ file_path = $big; limit = 100 } }) -eq 2)
Check 'read: small file whole allowed' ((Hook 'guard.ps1' @{ cwd = $proj; tool_name = 'Read'; tool_input = @{ file_path = (Join-Path $proj 'user.ts') } }) -eq 0)
Check 'read: ignore_paths blocked' ((Hook 'guard.ps1' @{ cwd = $proj; tool_name = 'Read'; tool_input = @{ file_path = (Join-Path $proj 'generated\g.ts') } }) -eq 2)
Check 'read: default ignore (node_modules) blocked' ((Hook 'guard.ps1' @{ cwd = $proj; tool_name = 'Read'; tool_input = @{ file_path = (Join-Path $proj 'node_modules\lib.js') } }) -eq 2)
Check 'read: minified blocked' ((Hook 'guard.ps1' @{ cwd = $proj; tool_name = 'Read'; tool_input = @{ file_path = (Join-Path $proj 'app.min.js'); limit = 5 } }) -eq 2)
Check 'read: cat big file blocked' ((Hook 'guard.ps1' @{ cwd = $proj; tool_name = 'Bash'; tool_input = @{ command = 'cat big.ts' } }) -eq 2)
Check 'read: Get-Content big file blocked' ((Hook 'guard.ps1' @{ cwd = $proj; tool_name = 'PowerShell'; tool_input = @{ command = 'Get-Content -Raw big.ts' } }) -eq 2)
Check 'read: cat piped to head allowed' ((Hook 'guard.ps1' @{ cwd = $proj; tool_name = 'Bash'; tool_input = @{ command = 'cat big.ts | head -20' } }) -eq 0)
Set-Content -Path (Join-Path $temp 'exportar-csv\long.md') -Value (1..200)
Check 'read: big file in temp task folder allowed' ((Hook 'guard.ps1' @{ cwd = $proj; tool_name = 'Read'; tool_input = @{ file_path = (Join-Path $temp 'exportar-csv\long.md') } }) -eq 0)
Check 'read: file outside repo allowed' ((Hook 'guard.ps1' @{ cwd = $proj; tool_name = 'Read'; tool_input = @{ file_path = (Join-Path $hooks 'devkit-code.ps1') } }) -eq 0)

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
Check 'skill path placeholder replaced' (-not $skill.Contains('{{DEVKIT}}') -and $skill.Contains('hooks/devkit/devkit.ps1'))
$cm = [IO.File]::ReadAllText((Join-Path $ch 'CLAUDE.md'))
Check 'CLAUDE.md block written once' (([regex]::Matches($cm, 'devkit:start')).Count -eq 1)
& powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $repoRoot 'uninstall.ps1') -ClaudeHome $ch | Out-Null
$set = [IO.File]::ReadAllText((Join-Path $ch 'settings.json')) | ConvertFrom-Json
Check 'uninstall removes only devkit' ((-not (Test-Path (Join-Path $ch 'skills\dev'))) -and @($set.hooks.PreToolUse).Count -eq 1 -and -not $set.hooks.PSObject.Properties['SessionStart'])

Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
Write-Host "`n$($script:pass) passed, $($script:fail) failed"
if ($script:fail -gt 0) { exit 1 }
