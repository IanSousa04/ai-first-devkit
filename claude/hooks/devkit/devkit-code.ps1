# devkit code-reading helpers: outline, refs, hotspots, knowledge cards. ASCII only.
# Dot-sourced by devkit.ps1 after devkit-lib.ps1.

$script:CodeExt = @('.js', '.jsx', '.ts', '.tsx', '.mjs', '.cjs', '.vue', '.py', '.cs', '.java', '.kt', '.php', '.sql',
    '.pas', '.dpr', '.pp', '.inc', '.vb', '.bas', '.cls', '.frm', '.vbs', '.go', '.rb', '.c', '.h', '.cpp', '.hpp', '.swift', '.scala')

function Get-OutlineRules([string]$Ext) {
    # Each rule: kind, regex with named group n. Order matters (first match wins per line).
    $js = @(
        @('class', '^\s*(export\s+)?(default\s+)?(abstract\s+)?class\s+(?<n>[A-Za-z_$][\w$]*)'),
        @('iface', '^\s*(export\s+)?(declare\s+)?(interface|enum)\s+(?<n>[A-Za-z_$][\w$]*)'),
        @('type', '^\s*(export\s+)?type\s+(?<n>[A-Za-z_$][\w$]*)\s*(<[^=]*>)?\s*='),
        @('func', '^\s*(export\s+)?(default\s+)?(async\s+)?function\s*\*?\s*(?<n>[A-Za-z_$][\w$]*)'),
        @('func', '^\s*(export\s+)?(const|let|var)\s+(?<n>[A-Za-z_$][\w$]*)\s*(:[^=]+)?=\s*(async\s+)?(function\b|\([^)]*\)\s*(:\s*[^=]+)?=>|[A-Za-z_$][\w$]*\s*=>)'),
        @('method', '^\s+(public\s+|private\s+|protected\s+|static\s+|async\s+|override\s+|readonly\s+|get\s+|set\s+)*(?<n>(?!if\b|for\b|while\b|switch\b|catch\b|return\b|function\b|else\b|do\b|try\b)[A-Za-z_$][\w$]*)\s*(<[^>]*>)?\([^;]*\)\s*(:\s*[^{;]+)?\{\s*$')
    )
    switch -regex ($Ext) {
        '^\.(js|jsx|ts|tsx|mjs|cjs|vue)$' { return $js }
        '^\.py$' { return @(@('class', '^\s*class\s+(?<n>\w+)'), @('func', '^\s*(async\s+)?def\s+(?<n>\w+)')) }
        '^\.(cs|java|kt|scala|swift)$' {
            return @(
                @('class', '^\s*(\[[^\]]*\]\s*)*((public|private|protected|internal|static|abstract|sealed|partial|final|open|data)\s+)*(class|interface|enum|record|struct|object)\s+(?<n>\w+)'),
                @('method', '^\s*((public|private|protected|internal|static|virtual|override|async|final|abstract|synchronized|sealed|suspend|fun)\s+)+[\w<>\[\],.?]*\s*(?<n>\w+)\s*(<[^>]*>)?\s*\(')
            )
        }
        '^\.php$' {
            return @(
                @('class', '^\s*(abstract\s+|final\s+)?(class|interface|trait|enum)\s+(?<n>\w+)'),
                @('func', '^\s*((public|private|protected|static|abstract|final)\s+)*function\s+&?(?<n>\w+)')
            )
        }
        '^\.sql$' {
            return @(
                @('sql', '(?i)^\s*create\s+(or\s+replace\s+)?(function|procedure|table|view|trigger|type|index|policy)\s+(if\s+not\s+exists\s+)?(?<n>[\w."]+)'),
                @('alter', '(?i)^\s*alter\s+table\s+(if\s+exists\s+)?(only\s+)?(?<n>[\w."]+)')
            )
        }
        '^\.(pas|dpr|pp|inc)$' {
            return @(
                @('class', '(?i)^\s*(?<n>\w+)\s*=\s*(packed\s+)?(class|record|interface)\b'),
                @('func', '(?i)^\s*(class\s+)?(procedure|function|constructor|destructor)\s+(?<n>[\w.]+)')
            )
        }
        '^\.(vb|bas|cls|frm|vbs)$' {
            return @(
                @('class', '(?i)^\s*((public|private|friend)\s+)?(class|module|structure|interface)\s+(?<n>\w+)'),
                @('func', '(?i)^\s*((public|private|friend|protected|shared|overrides|overridable|static)\s+)*(sub|function|property(\s+(get|let|set))?)\s+(?<n>\w+)')
            )
        }
        '^\.go$' { return @(@('type', '^type\s+(?<n>\w+)\s+(struct|interface)'), @('func', '^func\s+(\([^)]*\)\s*)?(?<n>\w+)')) }
        '^\.rb$' { return @(@('class', '^\s*(class|module)\s+(?<n>[\w:]+)'), @('func', '^\s*def\s+(self\.)?(?<n>[\w?!=]+)')) }
        '^\.(c|h|cpp|hpp)$' {
            return @(
                @('class', '^\s*(class|struct|enum)\s+(?<n>\w+)\s*[:{]?\s*$'),
                @('func', '^[A-Za-z_][\w\s\*&:<>,]*\s+\**(?<n>[A-Za-z_][\w:~]*)\s*\([^;]*$')
            )
        }
        default { return $js }
    }
}

function Get-Outline([string]$File) {
    $ext = [System.IO.Path]::GetExtension($File).ToLower()
    $rules = Get-OutlineRules $ext
    $compiled = @($rules | ForEach-Object { @{ kind = $_[0]; rx = New-Object System.Text.RegularExpressions.Regex($_[1]) } })
    $syms = New-Object System.Collections.Generic.List[object]
    $lineNo = 0
    foreach ($line in [System.IO.File]::ReadLines($File)) {
        $lineNo++
        if ($line.Length -gt 400) { continue }
        foreach ($c in $compiled) {
            $m = $c.rx.Match($line)
            if ($m.Success) {
                $indent = ($line.Length - $line.TrimStart().Length)
                $syms.Add([pscustomobject]@{ Start = $lineNo; End = 0; Kind = $c.kind; Name = $m.Groups['n'].Value; Indent = $indent })
                break
            }
        }
    }
    for ($i = 0; $i -lt $syms.Count; $i++) {
        $end = $lineNo
        for ($j = $i + 1; $j -lt $syms.Count; $j++) {
            if ($syms[$j].Indent -le $syms[$i].Indent) { $end = $syms[$j].Start - 1; break }
        }
        $syms[$i].End = $end
    }
    return [pscustomobject]@{ Lines = $lineNo; Symbols = $syms }
}

function Invoke-Outline($ctx, [string[]]$Files) {
    foreach ($f in $Files) {
        $full = if ([System.IO.Path]::IsPathRooted($f)) { $f } else { Join-Path (Get-Location).Path $f }
        if (-not (Test-Path -LiteralPath $full -PathType Leaf)) { Write-Output "${f}: not found"; continue }
        $o = Get-Outline $full
        $rel = if ($ctx) { Get-RelPath $full $ctx.Root } else { $f }
        Write-Output "file: $rel | lines: $($o.Lines) | symbols: $($o.Symbols.Count) (ranges approximate)"
        $o.Symbols | Select-Object -First 300 | ForEach-Object {
            Write-Output ("{0}-{1} {2} {3}{4}" -f $_.Start, $_.End, $_.Kind, (' ' * [Math]::Min([int]($_.Indent / 2), 6)), $_.Name)
        }
        if ($o.Symbols.Count -gt 300) { Write-Output "... $($o.Symbols.Count - 300) more" }
        if ($o.Symbols.Count -eq 0) { Write-Output 'no symbols found: use Grep for the term, then Read with offset/limit' }
    }
}

function Invoke-Refs($ctx, [string]$Symbol, [string]$Under, [switch]$ShowLines) {
    $prof = Read-Utf8 (Join-Path $ctx.Dir 'profile.md')
    $ign = @((Get-IgnorePatterns $prof) + ($script:TempName + '/'))
    $args2 = @('-C', $ctx.Root, 'grep', '-n', '-w', '-I', '-F', '-e', $Symbol)
    if ($Under) { $args2 += @('--', $Under) }
    $raw = & git @args2 2>$null
    $hits = @($raw | Where-Object { $_ } | ForEach-Object {
            $m = [regex]::Match($_, '^(?<f>[^:]+):(?<l>\d+):(?<t>.*)$')
            if ($m.Success -and -not (Test-PathMatch $m.Groups['f'].Value $ign)) {
                [pscustomobject]@{ File = $m.Groups['f'].Value; Line = [int]$m.Groups['l'].Value; Text = $m.Groups['t'].Value.Trim() }
            }
        })
    $groups = @($hits | Group-Object File | Sort-Object Count -Descending)
    Write-Output "refs: $Symbol | hits: $($hits.Count) | files: $($groups.Count)"
    foreach ($g in ($groups | Select-Object -First 40)) {
        $lines = @($g.Group | Select-Object -ExpandProperty Line)
        $shown = ($lines | Select-Object -First 15) -join ','
        if ($lines.Count -gt 15) { $shown += ",+$($lines.Count - 15)" }
        Write-Output "$($g.Name) ($($g.Count)): $shown"
        if ($ShowLines) {
            $g.Group | Select-Object -First 5 | ForEach-Object {
                $t = if ($_.Text.Length -gt 160) { $_.Text.Substring(0, 160) + '...' } else { $_.Text }
                Write-Output "  $($_.Line): $t"
            }
        }
    }
    if ($groups.Count -gt 40) { Write-Output "... $($groups.Count - 40) more files" }
}

function Invoke-Hotspots($ctx, [int]$Top = 20) {
    $prof = Read-Utf8 (Join-Path $ctx.Dir 'profile.md')
    $ign = @((Get-IgnorePatterns $prof) + ($script:TempName + '/'))
    $all = @(git -C $ctx.Root ls-files 2>$null | Where-Object { $_ -and -not (Test-PathMatch $_ $ign) })
    $code = @($all | Where-Object { $script:CodeExt -contains [System.IO.Path]::GetExtension($_).ToLower() })
    $testRx = '(?i)(^|/)(tests?|__tests__|spec)/|[._-](test|spec)s?\.[a-z]+$|Tests?\.[a-z]+$'
    $tests = @($code | Where-Object { $_ -match $testRx })
    $testText = (($tests | ForEach-Object { ($_ -split '/')[-1].ToLower() }) -join "`n")
    $churn = @{}
    foreach ($l in (git -C $ctx.Root log --since=2.years --name-only --format= 2>$null)) { if ($l) { $churn[$l] = 1 + [int]$churn[$l] } }
    $rows = foreach ($f in ($code | Where-Object { $_ -notmatch $testRx })) {
        $full = Join-Path $ctx.Root $f
        if (-not (Test-Path -LiteralPath $full -PathType Leaf)) { continue }
        $n = Get-LineCount $full
        $stem = [System.IO.Path]::GetFileNameWithoutExtension($f).ToLower()
        $hasTest = ($stem.Length -ge 3 -and $testText.Contains($stem))
        [pscustomobject]@{ Path = $f; Lines = $n; Churn = [int]$churn[$f]; Test = $hasTest; Dir = (($f -split '/') | Select-Object -First 2) -join '/' }
    }
    $rows = @($rows)
    $max = Get-ReadMax $prof
    Write-Output "code_files: $($rows.Count) | test_files: $($tests.Count) | read_max_lines: $max"
    Write-Output "## largest files (lines | churn 2y | test | path)"
    $rows | Sort-Object Lines -Descending | Select-Object -First $Top | ForEach-Object {
        Write-Output ("{0} | {1} | {2} | {3}" -f $_.Lines, $_.Churn, $(if ($_.Test) { 'yes' } else { 'no' }), $_.Path)
    }
    Write-Output "## areas (files | lines | big files > read_max | with test %)"
    $rows | Group-Object Dir | Sort-Object { ($_.Group | Measure-Object Lines -Sum).Sum } -Descending | Select-Object -First $Top | ForEach-Object {
        $sum = ($_.Group | Measure-Object Lines -Sum).Sum
        $big = @($_.Group | Where-Object { $_.Lines -gt $max }).Count
        $pct = [int](100 * @($_.Group | Where-Object { $_.Test }).Count / [Math]::Max(1, $_.Count))
        Write-Output ("{0} | {1} | {2} | {3}% | {4}" -f $_.Count, $sum, $big, $pct, $_.Name)
    }
}

# ---------- knowledge cards ----------
function Get-CardsDir($ctx) { return (Join-Path $ctx.Dir 'cards') }

function Get-FileHash10($ctx, [string]$Rel) {
    $full = Join-Path $ctx.Root $Rel
    if (-not (Test-Path -LiteralPath $full -PathType Leaf)) { return 'missing' }
    $h = git -C $ctx.Root hash-object -- $Rel 2>$null
    if ($LASTEXITCODE -ne 0 -or -not $h) { return 'error' }
    return ([string]$h).Trim().Substring(0, 10)
}

function Get-CardStatus($ctx, [string]$Area) {
    $p = Join-Path (Get-CardsDir $ctx) ($Area + '.md')
    if (-not (Test-Path -LiteralPath $p)) { return [pscustomobject]@{ Area = $Area; Status = 'missing'; Changed = @(); Files = 0; Updated = '' } }
    $t = Read-Utf8 $p
    $files = Get-List $t 'files'
    $hashes = Get-List $t 'hashes'
    $updated = Get-KV $t 'updated'
    if ($hashes.Count -eq 0) { return [pscustomobject]@{ Area = $Area; Status = 'unsealed'; Changed = @(); Files = $files.Count; Updated = $updated } }
    $changed = @()
    $map = @{}
    foreach ($h in $hashes) { $i = $h.LastIndexOf('@'); if ($i -gt 0) { $map[$h.Substring(0, $i)] = $h.Substring($i + 1) } }
    foreach ($f in $files) { if ($map[$f] -ne (Get-FileHash10 $ctx $f)) { $changed += $f } }
    $st = if ($changed.Count -gt 0) { 'stale' } else { 'ok' }
    return [pscustomobject]@{ Area = $Area; Status = $st; Changed = $changed; Files = $files.Count; Updated = $updated }
}

function Invoke-Cards($ctx) {
    $dir = Get-CardsDir $ctx
    $cards = @(Get-ChildItem -LiteralPath $dir -Filter '*.md' -ErrorAction SilentlyContinue)
    Write-Output "cards: $($cards.Count) | dir: $dir"
    foreach ($c in $cards) {
        $s = Get-CardStatus $ctx $c.BaseName
        $extra = if ($s.Changed.Count -gt 0) { ' | changed: ' + ($s.Changed -join ', ') } else { '' }
        Write-Output "$($s.Area) | $($s.Status) | files: $($s.Files) | updated: $($s.Updated)$extra"
    }
}

function Invoke-CardSeal($ctx, [string]$Area) {
    $p = Join-Path (Get-CardsDir $ctx) ($Area + '.md')
    if (-not (Test-Path -LiteralPath $p)) { Write-Output "error: card not found: $p"; return }
    $files = Get-List (Read-Utf8 $p) 'files'
    if ($files.Count -eq 0) { Write-Output 'error: card has no files: line'; return }
    $hs = @($files | ForEach-Object { $_ + '@' + (Get-FileHash10 $ctx $_) })
    Set-KV $p 'hashes' ($hs -join ', ')
    Set-KV $p 'updated' (Get-Date -Format 'yyyy-MM-dd')
    Write-Output "sealed: $Area ($($files.Count) files)"
}
