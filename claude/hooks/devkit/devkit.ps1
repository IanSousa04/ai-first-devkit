# devkit CLI. Usage: devkit.ps1 <command> [args]
# Commands: status | init | set-base | stale | new-task <slug> | use-task <slug> | set <key> <value...>
#           await <gate> | mode <plan|exec|off> | done | clean [slug] | tokens <file...>
# Code:     outline <file...> | refs <symbol> [path] [--lines] | hotspots [n] | cards | card-seal <area>
param(
    [Parameter(Position = 0)][string]$Command = 'status',
    [Parameter(Position = 1, ValueFromRemainingArguments = $true)][string[]]$Rest
)
. (Join-Path $PSScriptRoot 'devkit-lib.ps1')
. (Join-Path $PSScriptRoot 'devkit-code.ps1')

function Fail([string]$Msg) { Write-Output "error: $Msg"; exit 1 }

$ctx = Get-DevkitContext (Get-Location).Path
if (-not $ctx -and $Command -notin @('tokens', 'outline')) { Write-Output 'repo: none'; exit 1 }

function Need-Task { if (-not $ctx.Task) { Fail 'no active task (use new-task or use-task)' } }
function State-Path { return (Join-Path $ctx.StateDir 'state.md') }

function Get-StaleFiles {
    $map = Join-Path $ctx.Dir 'map.md'
    if (-not (Test-Path -LiteralPath $map)) { return $null }
    $base = Get-KV (Read-Utf8 $map) 'base_commit'
    if (-not $base) { return @('?base_commit missing') }
    $files = git -C $ctx.Root diff --name-only $base HEAD 2>$null
    if ($LASTEXITCODE -ne 0) { return @('?base_commit not in history') }
    return @($files | Where-Object { $_ })
}

switch ($Command) {
    'status' {
        Write-Output "project_id: $($ctx.Id)"
        Write-Output "root: $($ctx.Root)"
        Write-Output "memory: $($ctx.Dir)"
        $hasProfile = Test-Path -LiteralPath (Join-Path $ctx.Dir 'profile.md')
        Write-Output ("profile: " + $(if ($hasProfile) { 'yes' } else { 'no' }))
        $stale = Get-StaleFiles
        if ($null -eq $stale) { Write-Output 'map: no' }
        else {
            Write-Output 'map: yes'
            Write-Output "map_stale_files: $($stale.Count)"
            $stale | Select-Object -First 30 | ForEach-Object { Write-Output "  - $_" }
        }
        $cardFiles = @(Get-ChildItem -LiteralPath (Get-CardsDir $ctx) -Filter '*.md' -ErrorAction SilentlyContinue)
        if ($cardFiles.Count -gt 0) {
            $bad = @($cardFiles | ForEach-Object { Get-CardStatus $ctx $_.BaseName } | Where-Object { $_.Status -ne 'ok' } | ForEach-Object { "$($_.Area)=$($_.Status)" })
            Write-Output ("cards: $($cardFiles.Count)" + $(if ($bad.Count) { ' | not ok: ' + ($bad -join ', ') } else { ' | all ok' }))
        } else { Write-Output 'cards: 0' }
        Write-Output "mode: $($ctx.Mode)"
        if ($ctx.Task) {
            Write-Output "active_task: $($ctx.Task)"
            Write-Output "task_dir: $($ctx.TaskDir)  (temporary; never commit; blocked by local pre-commit hook)"
            Write-Output '--- state.md'
            Write-Output ($ctx.State.TrimEnd())
        } else { Write-Output 'active_task: none' }
    }
    'init' {
        foreach ($d in @($ctx.Dir, (Join-Path $ctx.Dir 'tasks'))) { New-Item -ItemType Directory -Force -Path $d | Out-Null }
        $meta = Join-Path $ctx.Dir 'meta.md'
        if (-not (Test-Path -LiteralPath $meta)) { Write-Utf8 $meta ("key: " + (Get-ProjectKey $ctx.Root) + "`nroot: " + $ctx.Root + "`n") }
        foreach ($f in @('decisions.md', 'lessons.md')) {
            $p = Join-Path $ctx.Dir $f
            if (-not (Test-Path -LiteralPath $p)) { Write-Utf8 $p ("# " + $f.Replace('.md', '') + "`n") }
        }
        Write-Output "memory: $($ctx.Dir)"
        Write-Output "profile: $(Join-Path $ctx.Dir 'profile.md')"
        Write-Output "map: $(Join-Path $ctx.Dir 'map.md')"
    }
    'set-base' {
        $head = git -C $ctx.Root rev-parse HEAD 2>$null
        if ($LASTEXITCODE -ne 0) { Fail 'no commits in repo' }
        Set-KV (Join-Path $ctx.Dir 'map.md') 'base_commit' ([string]$head).Trim()
        Write-Output "base_commit: $(([string]$head).Trim())"
    }
    'stale' {
        $stale = Get-StaleFiles
        if ($null -eq $stale) { Write-Output 'map: no' } else { $stale | ForEach-Object { Write-Output $_ } }
    }
    'new-task' {
        if (-not $ctx.Exists) { Fail 'run init first' }
        $slug = (($Rest -join '-').ToLower() -replace '[^a-z0-9-]+', '-').Trim('-')
        if (-not $slug) { Fail 'slug required' }
        if ($slug.Length -gt 50) { $slug = $slug.Substring(0, 50).Trim('-') }
        $final = $slug; $i = 2
        while ((Test-Path -LiteralPath (Join-Path $ctx.Dir ("tasks\" + $final))) -or (Test-Path -LiteralPath (Join-Path $ctx.TempRoot $final))) { $final = "$slug-$i"; $i++ }
        $stateDir = Join-Path $ctx.Dir ("tasks\" + $final)
        New-Item -ItemType Directory -Force -Path $stateDir | Out-Null
        $state = "slug: $final`ncreated: $(Get-Date -Format 'yyyy-MM-dd')`nstatus: open`ndemand:`ntype:`nsize:`nflags:`nroute:`nstep:`nnext:`nawaiting:`n"
        Write-Utf8 (Join-Path $stateDir 'state.md') $state
        $hk = Initialize-TempRoot $ctx
        Write-Output "pre_commit_hook: $hk"
        $dir = Join-Path $ctx.TempRoot $final
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
        Write-Utf8 (Join-Path $ctx.Dir 'active') $final
        Write-Output "task: $final"
        Write-Output "task_dir: $dir  (temporary; never commit; blocked by local pre-commit hook)"
    }
    'clean' {
        # Deletes the temporary docs folder of a task (default: active task). Run only after the developer agrees.
        $slug = if ($Rest) { ($Rest -join '-') } else { $ctx.Task }
        if (-not $slug -or $slug -notmatch '^[a-z0-9-]+$') { Fail 'usage: clean <slug>' }
        $dir = Join-Path $ctx.TempRoot $slug
        if (Test-Path -LiteralPath $dir) { Remove-Item -LiteralPath $dir -Recurse -Force }
        $left = @(Get-ChildItem -LiteralPath $ctx.TempRoot -Directory -ErrorAction SilentlyContinue)
        if ((Test-Path -LiteralPath $ctx.TempRoot) -and $left.Count -eq 0) { Remove-Item -LiteralPath $ctx.TempRoot -Recurse -Force }
        Write-Output "cleaned: $dir"
    }
    'use-task' {
        $slug = ($Rest -join '-')
        if (-not (Test-Path -LiteralPath (Join-Path $ctx.Dir ("tasks\" + $slug)))) { Fail "task not found: $slug" }
        $hk = Initialize-TempRoot $ctx
        Write-Output "pre_commit_hook: $hk"
        New-Item -ItemType Directory -Force -Path (Join-Path $ctx.TempRoot $slug) | Out-Null
        Write-Utf8 (Join-Path $ctx.Dir 'active') $slug
        Write-Output "task: $slug"
    }
    'set' {
        Need-Task
        if (-not $Rest -or $Rest.Count -lt 1) { Fail 'usage: set <key> <value>' }
        $key = $Rest[0]
        if ($key -notmatch '^[a-z_]+$') { Fail 'invalid key' }
        if ($key -like 'approved*' -or $key -eq 'awaiting') { Fail 'approvals are recorded only by the developer prompt hook' }
        $val = if ($Rest.Count -gt 1) { ($Rest[1..($Rest.Count - 1)] -join ' ') } else { '' }
        Set-KV (State-Path) $key $val
        Write-Output "${key}: $val"
    }
    'await' {
        Need-Task
        $gate = ($Rest -join '')
        if ($gate -notmatch '^[a-z-]+$') { Fail 'usage: await <gate>' }
        Set-KV (State-Path) 'awaiting' $gate
        Write-Output "awaiting: $gate (developer must reply exactly 'aprovado')"
    }
    'mode' {
        $m = ($Rest -join '')
        if ($m -notin @('plan', 'exec', 'off')) { Fail 'usage: mode plan|exec|off' }
        if (-not $ctx.Exists) { Fail 'run init first' }
        Write-Utf8 (Join-Path $ctx.Dir 'mode') $m
        Write-Output "mode: $m"
    }
    'done' {
        Need-Task
        Set-KV (State-Path) 'status' 'done'
        Set-KV (State-Path) 'awaiting' ''
        Remove-Item -LiteralPath (Join-Path $ctx.Dir 'active') -Force -ErrorAction SilentlyContinue
        Write-Utf8 (Join-Path $ctx.Dir 'mode') 'off'
        Write-Output "done: $($ctx.Task)"
    }
    'tokens' {
        # Counts tokens with the Anthropic count_tokens endpoint (free, rate limited).
        # Auth: ANTHROPIC_API_KEY, or an `ant auth login` profile.
        if (-not $Rest) { Fail 'usage: tokens <file...>' }
        $headers = @{ 'anthropic-version' = '2023-06-01' }
        if ($env:ANTHROPIC_API_KEY) { $headers['x-api-key'] = $env:ANTHROPIC_API_KEY }
        else {
            $tok = ant auth print-credentials --access-token 2>$null
            if ($LASTEXITCODE -ne 0 -or -not $tok) { Fail 'no credentials: run `ant auth login` or set ANTHROPIC_API_KEY' }
            $headers['Authorization'] = 'Bearer ' + ([string]$tok).Trim()
        }
        $model = if ($env:DEVKIT_MODEL) { $env:DEVKIT_MODEL } else { 'claude-opus-5-5' }
        foreach ($f in $Rest) {
            $text = Read-Utf8 $f
            if (-not $text) { Write-Output "${f}: empty or missing"; continue }
            $body = @{ model = $model; messages = @(@{ role = 'user'; content = $text }) } | ConvertTo-Json -Depth 5
            try {
                $r = Invoke-RestMethod -Method Post -Uri 'https://api.anthropic.com/v1/messages/count_tokens' -Headers $headers `
                    -ContentType 'application/json; charset=utf-8' -Body ([System.Text.Encoding]::UTF8.GetBytes($body))
                Write-Output "${f}: $($r.input_tokens)"
            } catch { Write-Output "${f}: error $($_.Exception.Message)" }
        }
    }
    'outline' {
        if (-not $Rest) { Fail 'usage: outline <file...>' }
        Invoke-Outline $ctx $Rest
    }
    'refs' {
        if (-not $Rest) { Fail 'usage: refs <symbol> [path] [--lines]' }
        $show = $Rest -contains '--lines'
        $r = @($Rest | Where-Object { $_ -ne '--lines' })
        $under = if ($r.Count -gt 1) { $r[1] } else { '' }
        Invoke-Refs $ctx $r[0] $under -ShowLines:$show
    }
    'hotspots' {
        $n = 20
        if ($Rest) { [void][int]::TryParse($Rest[0], [ref]$n) }
        Invoke-Hotspots $ctx $n
    }
    'cards' { Invoke-Cards $ctx }
    'card-seal' {
        $a = ($Rest -join '-')
        if ($a -notmatch '^[a-z0-9-]+$') { Fail 'usage: card-seal <area> (lowercase, a-z0-9-)' }
        Invoke-CardSeal $ctx $a
    }
    default { Fail "unknown command: $Command" }
}
exit 0
