# Removes devkit from ~/.claude. Project memory in ~/.devkit is kept (delete it by hand if you want).
param([string]$ClaudeHome = (Join-Path $HOME '.claude'))
$ErrorActionPreference = 'Stop'
$utf8 = New-Object System.Text.UTF8Encoding $false

$skillMd = Join-Path $ClaudeHome 'skills\dev\SKILL.md'
if ((Test-Path $skillMd) -and [IO.File]::ReadAllText($skillMd).Contains('<!-- devkit -->')) {
    Remove-Item (Join-Path $ClaudeHome 'skills\dev') -Recurse -Force
}
foreach ($a in @('devkit-explorer.md', 'devkit-reviewer.md')) {
    $p = Join-Path $ClaudeHome "agents\$a"
    if (Test-Path $p) { Remove-Item $p -Force }
}
$hooksDir = Join-Path $ClaudeHome 'hooks\devkit'
if (Test-Path $hooksDir) { Remove-Item $hooksDir -Recurse -Force }

$claudeMd = Join-Path $ClaudeHome 'CLAUDE.md'
if (Test-Path $claudeMd) {
    $t = [regex]::Replace([IO.File]::ReadAllText($claudeMd), '(?s)\s*<!-- devkit:start -->.*?<!-- devkit:end -->\s*', "`n")
    [IO.File]::WriteAllText($claudeMd, $t.Trim() + "`n", $utf8)
}

$settingsPath = Join-Path $ClaudeHome 'settings.json'
if (Test-Path $settingsPath) {
    Copy-Item $settingsPath "$settingsPath.devkit-bak" -Force
    $s = [IO.File]::ReadAllText($settingsPath) | ConvertFrom-Json
    if ($s.PSObject.Properties['hooks']) {
        foreach ($prop in @($s.hooks.PSObject.Properties)) {
            $keep = @(@($prop.Value) | Where-Object { ($_ | ConvertTo-Json -Depth 10 -Compress) -notmatch 'hooks/devkit/' })
            if ($keep.Count -eq 0) { $s.hooks.PSObject.Properties.Remove($prop.Name) } else { $s.hooks.($prop.Name) = $keep }
        }
        if (@($s.hooks.PSObject.Properties).Count -eq 0) { $s.PSObject.Properties.Remove('hooks') }
    }
    [IO.File]::WriteAllText($settingsPath, ($s | ConvertTo-Json -Depth 20), $utf8)
}
Write-Host 'devkit removido. Memoria em ~/.devkit mantida.'
