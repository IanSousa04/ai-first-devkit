# UserPromptSubmit hook. Records a gate approval only when the developer types exactly "aprovado".
. (Join-Path $PSScriptRoot 'devkit-lib.ps1')

$in = Read-HookInput
if (-not $in) { exit 0 }
$prompt = ([string]$in.prompt).Trim()
if ($prompt -notmatch '(?i)^(aprovad[oa]|aprovo|approved)[\s.!]*$') { exit 0 }

$cwd = if ($in.cwd) { [string]$in.cwd } else { (Get-Location).Path }
$ctx = Get-DevkitContext $cwd
if (-not $ctx -or -not $ctx.Exists -or -not $ctx.Task) { exit 0 }

$gate = Get-KV $ctx.State 'awaiting'
if (-not $gate) {
    Write-Output 'devkit: developer typed "aprovado" but no gate is awaiting. Nothing recorded.'
    exit 0
}
$statePath = Join-Path $ctx.TaskDir 'state.md'
Set-KV $statePath ('approved_' + ($gate -replace '-', '_')) (Get-Date -Format 'yyyy-MM-dd HH:mm')
Set-KV $statePath 'awaiting' ''
$next = Get-KV $ctx.State 'next'
Write-Output "devkit: developer approved gate '$gate' (recorded in state.md). Continue the /dev flow: set next step after '$gate' in route and run it."
exit 0
