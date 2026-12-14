# devkit self-update helpers. ASCII only. Dot-sourced by devkit.ps1.
# install.md (written by install.ps1 next to this file): repo, commit, branch, remote.
# ~/.devkit/update.md: skipped (latest commit the developer declined).

$script:InstallInfo = Join-Path $PSScriptRoot 'install.md'
$script:UpdateState = Join-Path $script:DevkitHome 'update.md'

function Invoke-GitQuiet([string]$Repo, [string[]]$GitArgs) {
    $env:GIT_TERMINAL_PROMPT = '0'
    $out = & git -C $Repo -c http.lowSpeedLimit=1000 -c http.lowSpeedTime=8 @GitArgs 2>$null
    return [pscustomobject]@{ Ok = ($LASTEXITCODE -eq 0); Out = @($out) }
}

function Get-UpdateInfo {
    # Returns status: none | available | skipped | unknown (+ reason)
    $info = Read-Utf8 $script:InstallInfo
    $r = [pscustomobject]@{ Status = 'unknown'; Reason = ''; Installed = ''; Latest = ''; Count = 0; Subjects = @(); Repo = ''; Branch = '' }
    if (-not $info) { $r.Reason = 'no install info; run install.ps1 again'; return $r }
    $r.Repo = Get-KV $info 'repo'
    $r.Branch = Get-KV $info 'branch'; if (-not $r.Branch -or $r.Branch -eq 'HEAD') { $r.Branch = 'main' }
    $r.Installed = Get-KV $info 'commit'
    if (-not $r.Installed) { $r.Reason = 'installed commit unknown'; return $r }
    if (-not $r.Repo -or -not (Test-Path -LiteralPath (Join-Path $r.Repo '.git'))) { $r.Reason = "devkit clone not found: $($r.Repo)"; return $r }
    $f = Invoke-GitQuiet $r.Repo @('fetch', '-q', 'origin', $r.Branch)
    if (-not $f.Ok) { $r.Reason = 'fetch failed (offline?)'; return $r }
    $l = Invoke-GitQuiet $r.Repo @('rev-parse', "origin/$($r.Branch)")
    if (-not $l.Ok -or -not $l.Out) { $r.Reason = 'remote branch not found'; return $r }
    $r.Latest = ([string]$l.Out[0]).Trim()
    if ($r.Latest -eq $r.Installed) { $r.Status = 'none'; return $r }
    $anc = Invoke-GitQuiet $r.Repo @('merge-base', '--is-ancestor', $r.Installed, $r.Latest)
    if (-not $anc.Ok) { $r.Status = 'none'; $r.Reason = 'installed version is not behind origin (local changes?)'; return $r }
    $c = Invoke-GitQuiet $r.Repo @('rev-list', '--count', "$($r.Installed)..$($r.Latest)")
    $r.Count = [int]([string]$c.Out[0]).Trim()
    $s = Invoke-GitQuiet $r.Repo @('log', '--format=%s', '-8', "$($r.Installed)..$($r.Latest)")
    $r.Subjects = @($s.Out | Where-Object { $_ })
    $skipped = Get-KV (Read-Utf8 $script:UpdateState) 'skipped'
    $r.Status = if ($skipped -and $skipped -eq $r.Latest) { 'skipped' } else { 'available' }
    return $r
}

function Invoke-UpdateCheck {
    $u = Get-UpdateInfo
    Write-Output "update: $($u.Status)"
    if ($u.Reason) { Write-Output "reason: $($u.Reason)" }
    if ($u.Installed) { Write-Output "installed: $($u.Installed.Substring(0, [Math]::Min(7, $u.Installed.Length)))" }
    if ($u.Latest) { Write-Output "latest: $($u.Latest.Substring(0, 7))" }
    if ($u.Status -in @('available', 'skipped')) {
        Write-Output "commits: $($u.Count)"
        $u.Subjects | ForEach-Object { Write-Output "- $_" }
    }
}

function Invoke-UpdateSkip {
    $u = Get-UpdateInfo
    if ($u.Status -ne 'available') { Write-Output "update: $($u.Status) (nothing to skip)"; return }
    Set-KV $script:UpdateState 'skipped' $u.Latest
    Write-Output "skipped: $($u.Latest.Substring(0, 7)) (will ask again only for a newer version)"
}

function Invoke-Update {
    $u = Get-UpdateInfo
    if ($u.Status -notin @('available', 'skipped')) {
        Write-Output "update: $($u.Status)"; if ($u.Reason) { Write-Output "reason: $($u.Reason)" }
        return
    }
    $st = Invoke-GitQuiet $u.Repo @('status', '--porcelain')
    if ($st.Out | Where-Object { $_ }) { Write-Output "error: devkit clone has local changes ($($u.Repo)); commit or discard them first"; return }
    $br = Invoke-GitQuiet $u.Repo @('rev-parse', '--abbrev-ref', 'HEAD')
    if (([string]$br.Out[0]).Trim() -ne $u.Branch) { Write-Output "error: devkit clone is not on branch $($u.Branch)"; return }
    $p = Invoke-GitQuiet $u.Repo @('pull', '--ff-only', '-q', 'origin', $u.Branch)
    if (-not $p.Ok) { Write-Output 'error: git pull --ff-only failed'; return }
    $installer = Join-Path $u.Repo 'install.ps1'
    $claudeHome = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
    $out = & powershell -NoProfile -ExecutionPolicy Bypass -File $installer -ClaudeHome $claudeHome 2>&1
    if ($LASTEXITCODE -ne 0) { Write-Output 'error: install.ps1 failed'; $out | Select-Object -Last 10 | ForEach-Object { Write-Output "  $_" }; return }
    Set-KV $script:UpdateState 'skipped' ''
    Write-Output "updated: $($u.Installed.Substring(0, 7)) -> $($u.Latest.Substring(0, 7)) ($($u.Count) commits)"
    Write-Output 'note: run /dev again to load the new skill text; restart the session if hooks changed'
}
