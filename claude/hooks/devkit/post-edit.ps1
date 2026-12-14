# PostToolUse hook. Lints only the edited file (profile: lint_file, lint_ext). Shows only the tail of errors.
. (Join-Path $PSScriptRoot 'devkit-lib.ps1')

$in = Read-HookInput
if (-not $in -or -not $in.tool_input) { exit 0 }
$cwd = if ($in.cwd) { [string]$in.cwd } else { (Get-Location).Path }
$ctx = Get-DevkitContext $cwd
if (-not $ctx -or -not $ctx.Exists) { exit 0 }

$path = [string]$in.tool_input.file_path
if (-not $path -or -not (Test-Under $path $ctx.Root) -or (Test-Under $path $ctx.TempRoot)) { exit 0 }
$prof = Read-Utf8 (Join-Path $ctx.Dir 'profile.md')
$tpl = Get-KV $prof 'lint_file'
if (-not $tpl -or $tpl -eq 'none') { exit 0 }
$exts = Get-List $prof 'lint_ext'
if ($exts.Count -gt 0 -and ([System.IO.Path]::GetExtension($path).ToLower() -notin ($exts | ForEach-Object { $_.ToLower() }))) { exit 0 }

$cmd = $tpl.Replace('{file}', '"' + $path + '"')
Push-Location -LiteralPath $ctx.Root
$out = cmd.exe /d /c "$cmd 2>&1"
$code = $LASTEXITCODE
Pop-Location
if ($code -ne 0) {
    $tail = @($out | Where-Object { $_ } | Select-Object -Last 25) -join "`n"
    [Console]::Error.WriteLine("devkit lint failed for ${path}:`n$tail")
    exit 2
}
exit 0
