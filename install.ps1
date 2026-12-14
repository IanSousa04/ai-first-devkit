# Installs devkit into the user's Claude Code config (~/.claude). Nothing is written to project repos.
# Re-run after `git pull` to update. Windows PowerShell 5.1+.
param([string]$ClaudeHome = (Join-Path $HOME '.claude'))
$ErrorActionPreference = 'Stop'
$utf8 = New-Object System.Text.UTF8Encoding $false
$src = Join-Path $PSScriptRoot 'claude'
$hooksDir = Join-Path $ClaudeHome 'hooks\devkit'
$fwd = { param($p) $p -replace '\\', '/' }

New-Item -ItemType Directory -Force -Path $ClaudeHome, (Join-Path $ClaudeHome 'skills'), (Join-Path $ClaudeHome 'agents'), (Join-Path $ClaudeHome 'hooks') | Out-Null

# 1. skill
$skillDst = Join-Path $ClaudeHome 'skills\dev'
$skillMd = Join-Path $skillDst 'SKILL.md'
if ((Test-Path $skillMd) -and -not ([IO.File]::ReadAllText($skillMd).Contains('<!-- devkit -->'))) {
    throw "A different skill already exists at $skillDst. Rename it and run again."
}
if (Test-Path $skillDst) { Remove-Item $skillDst -Recurse -Force }
Copy-Item (Join-Path $src 'skills\dev') $skillDst -Recurse
$dk = & $fwd (Join-Path $hooksDir 'devkit.ps1')
[IO.File]::WriteAllText($skillMd, [IO.File]::ReadAllText($skillMd).Replace('{{DEVKIT}}', $dk), $utf8)

# 2. agents
Copy-Item (Join-Path $src 'agents\*.md') (Join-Path $ClaudeHome 'agents') -Force

# 3. hooks
if (Test-Path $hooksDir) { Remove-Item $hooksDir -Recurse -Force }
Copy-Item (Join-Path $src 'hooks\devkit') $hooksDir -Recurse

# 4. global CLAUDE.md block (pt-BR rule)
$claudeMd = Join-Path $ClaudeHome 'CLAUDE.md'
$block = [IO.File]::ReadAllText((Join-Path $src 'CLAUDE.devkit.md')).Trim()
$cur = if (Test-Path $claudeMd) { [IO.File]::ReadAllText($claudeMd) } else { '' }
$rx = '(?s)<!-- devkit:start -->.*?<!-- devkit:end -->'
if ($cur -match $rx) { $cur = [regex]::Replace($cur, $rx, [Text.RegularExpressions.MatchEvaluator] { param($m) $block }) }
else { $cur = ($cur.TrimEnd() + "`n`n" + $block + "`n").TrimStart() }
[IO.File]::WriteAllText($claudeMd, $cur, $utf8)

# 5. settings.json hooks (merge, keeps everything else; backup first)
$settingsPath = Join-Path $ClaudeHome 'settings.json'
if (Test-Path $settingsPath) {
    Copy-Item $settingsPath "$settingsPath.devkit-bak" -Force
    $s = [IO.File]::ReadAllText($settingsPath) | ConvertFrom-Json
} else { $s = New-Object psobject }
if (-not $s.PSObject.Properties['hooks']) { $s | Add-Member -NotePropertyName hooks -NotePropertyValue (New-Object psobject) }

function Get-HookCmd([string]$file) {
    return 'powershell -NoProfile -ExecutionPolicy Bypass -File "' + (& $fwd (Join-Path $hooksDir $file)) + '"'
}
$defs = @(
    @{ event = 'SessionStart'; matcher = ''; file = 'session-start.ps1' },
    @{ event = 'UserPromptSubmit'; matcher = ''; file = 'prompt-submit.ps1' },
    @{ event = 'PreToolUse'; matcher = 'Bash|PowerShell|Edit|Write|MultiEdit|NotebookEdit'; file = 'guard.ps1' },
    @{ event = 'PostToolUse'; matcher = 'Edit|Write|MultiEdit'; file = 'post-edit.ps1' }
)
foreach ($d in $defs) {
    $existing = @()
    if ($s.hooks.PSObject.Properties[$d.event]) {
        $existing = @(@($s.hooks.($d.event)) | Where-Object { ($_ | ConvertTo-Json -Depth 10 -Compress) -notmatch 'hooks/devkit/' })
    }
    $entry = New-Object psobject
    if ($d.matcher) { $entry | Add-Member -NotePropertyName matcher -NotePropertyValue $d.matcher }
    $h = New-Object psobject
    $h | Add-Member -NotePropertyName type -NotePropertyValue 'command'
    $h | Add-Member -NotePropertyName command -NotePropertyValue (Get-HookCmd $d.file)
    $h | Add-Member -NotePropertyName timeout -NotePropertyValue 30
    $entry | Add-Member -NotePropertyName hooks -NotePropertyValue @($h)
    $all = @($existing + $entry)
    if ($s.hooks.PSObject.Properties[$d.event]) { $s.hooks.($d.event) = $all }
    else { $s.hooks | Add-Member -NotePropertyName $d.event -NotePropertyValue $all }
}
[IO.File]::WriteAllText($settingsPath, ($s | ConvertTo-Json -Depth 20), $utf8)

# 6. install info (used by `devkit.ps1 update-check` / `update`)
$ErrorActionPreference = 'Continue'
$commit = git -C $PSScriptRoot rev-parse HEAD 2>$null
$branch = git -C $PSScriptRoot rev-parse --abbrev-ref HEAD 2>$null
$remote = git -C $PSScriptRoot remote get-url origin 2>$null
$dirty = git -C $PSScriptRoot status --porcelain 2>$null
$info = "repo: " + (& $fwd $PSScriptRoot) + "`n" +
    "commit: " + ([string]$commit).Trim() + "`n" +
    "branch: " + $(if ($branch) { ([string]$branch).Trim() } else { 'main' }) + "`n" +
    "remote: " + ([string]$remote).Trim() + "`n" +
    "dirty: " + $(if ($dirty) { 'yes' } else { 'no' }) + "`n" +
    "installed: " + (Get-Date -Format 'yyyy-MM-dd HH:mm') + "`n"
[IO.File]::WriteAllText((Join-Path $hooksDir 'install.md'), $info, $utf8)

Write-Host "devkit instalado em $ClaudeHome"
Write-Host "Memoria dos projetos: $(Join-Path $HOME '.devkit\projects')"
Write-Host 'Abra o Claude Code dentro de um repositorio e rode: /dev init'
