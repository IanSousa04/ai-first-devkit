# PreToolUse hook. Exit 2 = block (stderr goes to the agent).
. (Join-Path $PSScriptRoot 'devkit-lib.ps1')

$in = Read-HookInput
if (-not $in) { exit 0 }
$cwd = if ($in.cwd) { [string]$in.cwd } else { (Get-Location).Path }
$ctx = Get-DevkitContext $cwd
if (-not $ctx -or -not $ctx.Exists) { exit 0 }

function Block([string]$Msg) {
    [Console]::Error.WriteLine("devkit guard: BLOCKED. $Msg Explain this to the developer in pt-BR and ask how to proceed. Do not work around this block.")
    exit 2
}

$tool = [string]$in.tool_name
$ti = $in.tool_input
$prof = Read-Utf8 (Join-Path $ctx.Dir 'profile.md')
$cmd = ''
if ($tool -in @('Bash', 'PowerShell') -and $ti) { $cmd = [string]$ti.command }
$path = ''
if ($ti) { foreach ($k in @('file_path', 'notebook_path')) { if ($ti.$k) { $path = [string]$ti.$k; break } } }
$isWrite = $tool -in @('Edit', 'Write', 'MultiEdit', 'NotebookEdit')

# --- always (inside a devkit project) ---
if ($isWrite -and $path -and (Test-Under $path $script:DevkitHome)) {
    $leaf = (Split-Path -Leaf $path).ToLower()
    if ($leaf -in @('state.md', 'mode', 'active')) { Block "$leaf is managed by devkit.ps1 only." }
}
$inTemp = $path -and (Test-Under $path $ctx.TempRoot)
if ($isWrite -and $path -and (Test-Under $path (Join-Path $ctx.Root '.git'))) {
    Block 'Files inside .git (including the devkit pre-commit hook) must not be edited.'
}
if ($cmd) {
    $tempExists = Test-Path -LiteralPath $ctx.TempRoot
    # Only the arguments of each `git add` count: `git commit -F msg.txt` or a pattern mentioned
    # elsewhere in the same command line is not a forced add. Git flags are case-sensitive.
    foreach ($add in [regex]::Matches($cmd, '(?i)\bgit\s+add\b[^\r\n;|&]*')) {
        $addArgs = $add.Value
        if ($addArgs -cmatch '(^|\s)(-[A-Za-z]*f[A-Za-z]*|--force)(?=\s|$)' -or $addArgs -match [regex]::Escape($script:TempName)) {
            Block 'The temporary devkit folder must never be committed; git add -f is not allowed.'
        }
    }
    if ($tempExists -and $cmd -match '(?i)\bgit\s+add\s+([^\r\n;|&]*\s)?(\.|-A|--all|\*)(\s|$|;|&|\|)') {
        Block "Broad git add would stage $($script:TempName)/. Add explicit files (changes.md list)."
    }
    if ($cmd -match '(?i)\bgit\s+commit\b[^\r\n;|&]*\s(-n\b|--no-verify\b)') {
        Block 'Skipping commit hooks (--no-verify) is not allowed.'
    }
    if ($cmd -match '(?i)\.git[\\/]+hooks') { Block 'The .git/hooks folder must not be changed by the agent.' }
    if ($cmd -match '(?i)\bgit\s+push\b[^\r\n;|&]*\s(--force(-with-lease)?\b|-f\b)') { Block 'Force push is never allowed.' }
    if ($cmd -match '(?i)approved_') { Block 'Approvals are recorded only when the developer types "aprovado".' }
    foreach ($m in (Get-List $prof 'prod_markers')) {
        if ($cmd.ToLower().Contains($m.ToLower())) { Block "Command references production marker '$m'." }
    }
}

# --- MODE: plan ---
if ($ctx.Mode -eq 'plan') {
    if ($isWrite -and (-not $path -or ((Test-Under $path $ctx.Root) -and -not $inTemp))) {
        Block "MODE: PLAN is read-only for project files. Write only to the task folder ($($script:TempName)/<slug>/)."
    }
    if ($cmd) {
        if ($cmd -match '(?i)\bgit\s+(commit|push|merge|rebase|reset|checkout|switch|stash|apply|am|cherry-pick|revert|tag|add|rm|mv|restore|clean)\b') {
            Block 'MODE: PLAN forbids git write commands.'
        }
        if ($cmd -match '(?i)\bgh\s+pr\s+(create|merge)\b') { Block 'MODE: PLAN forbids opening or merging PRs.' }
        if (Test-Migration $cmd $prof) { Block 'MODE: PLAN forbids migrations.' }
    }
}

# --- MODE: exec ---
if ($ctx.Mode -eq 'exec' -and $cmd) {
    if (Test-Migration $cmd $prof) { Block 'The agent never runs migrations; the developer runs them.' }
    if ($cmd -match '(?i)\bgit\s+commit\b' -and -not (Get-KV $ctx.State 'approved_review')) {
        Block 'Commit requires the review gate approved by the developer.'
    }
    if ($cmd -match '(?i)(\bgit\s+push\b|\bgh\s+pr\s+create\b)' -and -not (Get-KV $ctx.State 'approved_pr')) {
        Block 'Push / PR requires the pr gate approved by the developer.'
    }
    if ($cmd -match '(?i)\bgh\s+pr\s+merge\b') { Block 'The agent never merges PRs.' }
}
exit 0
