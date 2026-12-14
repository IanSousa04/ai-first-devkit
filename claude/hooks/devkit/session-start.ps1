# SessionStart hook. Injects the project profile (small, stable) so the agent does not re-read the repo.
. (Join-Path $PSScriptRoot 'devkit-lib.ps1')

$in = Read-HookInput
$cwd = if ($in -and $in.cwd) { [string]$in.cwd } else { (Get-Location).Path }
$ctx = Get-DevkitContext $cwd
if (-not $ctx -or -not $ctx.Exists) { exit 0 }

# Each /dev step sets its own mode; a new session starts unlocked.
Write-Utf8 (Join-Path $ctx.Dir 'mode') 'off'

$out = New-Object System.Collections.Generic.List[string]
$out.Add("[devkit] project: $($ctx.Id) | memory: $($ctx.Dir)")
$prof = Read-Utf8 (Join-Path $ctx.Dir 'profile.md')
if ($prof) { $out.Add('--- profile.md'); $out.Add($prof.TrimEnd()) }
else { $out.Add('profile: missing (run /dev init)') }
if ($ctx.Task) {
    $out.Add("active_task: $($ctx.Task) | step: $(Get-KV $ctx.State 'step') | next: $(Get-KV $ctx.State 'next') | awaiting: $(Get-KV $ctx.State 'awaiting') -> /dev continuar")
    $null = Initialize-TempRoot $ctx
    $out.Add("task_dir: $($ctx.TaskDir) (temporary; never commit; blocked by local pre-commit hook)")
}
Write-Output ($out -join "`n")
exit 0
