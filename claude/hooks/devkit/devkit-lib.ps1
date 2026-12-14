# devkit shared functions. ASCII only. Windows PowerShell 5.1 compatible.
$ErrorActionPreference = 'Continue'
$script:DevkitHome = if ($env:DEVKIT_HOME) { $env:DEVKIT_HOME } else { Join-Path $HOME '.devkit' }
$script:Utf8NoBom = New-Object System.Text.UTF8Encoding $false
$script:TempName = '_devkit-temp'
try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch {}

function Write-Utf8([string]$Path, [string]$Text) {
    $dir = Split-Path -Parent $Path
    if ($dir -and -not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
    [System.IO.File]::WriteAllText($Path, $Text, $script:Utf8NoBom)
}

function Read-Utf8([string]$Path) {
    if ($Path -and (Test-Path -LiteralPath $Path)) { return [System.IO.File]::ReadAllText($Path, [System.Text.Encoding]::UTF8) }
    return ''
}

function Get-RepoRoot([string]$Dir) {
    if (-not $Dir) { $Dir = (Get-Location).Path }
    if (-not (Test-Path -LiteralPath $Dir)) { return $null }
    $r = git -C $Dir rev-parse --show-toplevel 2>$null
    if ($LASTEXITCODE -ne 0 -or -not $r) { return $null }
    return ([string]($r | Select-Object -First 1)).Trim()
}

function Get-ProjectKey([string]$Root) {
    $url = git -C $Root remote get-url origin 2>$null
    if ($LASTEXITCODE -eq 0 -and $url) {
        $u = ([string]($url | Select-Object -First 1)).Trim().ToLower()
        $u = $u -replace '\.git$', '' -replace '^[a-z][a-z0-9+.-]*://', '' -replace '^[^@/]+@', ''
        $u = $u -replace '^([^/:]+):(?!\d+/)', '$1/'
        return $u.TrimEnd('/')
    }
    return $Root.ToLower().Replace('\', '/').TrimEnd('/')
}

function Get-ProjectId([string]$Root) {
    $key = Get-ProjectKey $Root
    $name = (($key -split '/')[-1]) -replace '[^a-z0-9._-]', '-'
    $sha = [System.Security.Cryptography.SHA1]::Create()
    $bytes = $sha.ComputeHash([System.Text.Encoding]::UTF8.GetBytes($key))
    $hex = -join ($bytes[0..3] | ForEach-Object { $_.ToString('x2') })
    return "$name-$hex"
}

function Get-DevkitContext([string]$Dir) {
    $root = Get-RepoRoot $Dir
    if (-not $root) { return $null }
    $id = Get-ProjectId $root
    $pdir = Join-Path $script:DevkitHome ("projects\" + $id)
    # TaskDir  = human-readable task docs, temporary, inside the repo (self-ignored by git).
    # StateDir = control state (state.md), outside the repo.
    $ctx = [pscustomobject]@{
        Root = $root; Id = $id; Dir = $pdir; Exists = (Test-Path -LiteralPath $pdir)
        TempRoot = (Join-Path $root $script:TempName)
        Mode = 'off'; Task = ''; TaskDir = ''; StateDir = ''; State = ''
    }
    $m = (Read-Utf8 (Join-Path $pdir 'mode')).Trim()
    if ($m) { $ctx.Mode = $m }
    $t = (Read-Utf8 (Join-Path $pdir 'active')).Trim()
    if ($t) {
        $ctx.Task = $t
        $ctx.TaskDir = Join-Path $ctx.TempRoot $t
        $ctx.StateDir = Join-Path $pdir ("tasks\" + $t)
        $ctx.State = Read-Utf8 (Join-Path $ctx.StateDir 'state.md')
    }
    return $ctx
}

function Initialize-TempRoot($ctx) {
    # Temporary folder inside the repo. Its own .gitignore ('*') keeps it out of git
    # without touching the project's tracked .gitignore.
    $tr = $ctx.TempRoot
    if (-not (Test-Path -LiteralPath $tr)) { New-Item -ItemType Directory -Force -Path $tr | Out-Null }
    $gi = Join-Path $tr '.gitignore'
    if ((Read-Utf8 $gi).Trim() -ne '*') { Write-Utf8 $gi "*`n" }
    $readme = Join-Path $tr 'LEIA-ME.md'
    if (-not (Test-Path -LiteralPath $readme)) {
        $txt = "# PASTA TEMPORARIA DO DEVKIT - NAO COMMITAR`n`n" +
            "Documentos de trabalho das demandas do /dev (ideia, requisitos, plano, testes, revisao, prototipo).`n`n" +
            "- Ignorada pelo git pelo arquivo .gitignore desta pasta (conteudo: *). Nao altere esse arquivo.`n" +
            "- Nunca use git add -f nesta pasta.`n" +
            "- Pode ser apagada quando a demanda terminar (/dev pergunta antes de apagar).`n"
        Write-Utf8 $readme $txt
    }
}

function Get-KV([string]$Text, [string]$Key) {
    if (-not $Text) { return '' }
    $m = [regex]::Match($Text, '(?m)^' + [regex]::Escape($Key) + ':[ \t]*([^\r\n]*?)([ \t]+#[ \t].*)?[ \t]*\r?$')
    if ($m.Success) { return $m.Groups[1].Value }
    return ''
}

function Set-KV([string]$Path, [string]$Key, [string]$Value) {
    $t = (Read-Utf8 $Path) -replace "`r`n", "`n"
    $line = $Key + ': ' + $Value
    $rx = '(?m)^' + [regex]::Escape($Key) + ':.*$'
    if ([regex]::IsMatch($t, $rx)) {
        $t = [regex]::Replace($t, $rx, [System.Text.RegularExpressions.MatchEvaluator] { param($x) $line }, 'None')
    } else {
        if ($t.Length -gt 0 -and -not $t.EndsWith("`n")) { $t += "`n" }
        $t += $line + "`n"
    }
    Write-Utf8 $Path $t
}

function Read-HookInput {
    try { [Console]::InputEncoding = [System.Text.Encoding]::UTF8 } catch {}
    $raw = [Console]::In.ReadToEnd()
    if (-not $raw) { return $null }
    try { return ($raw | ConvertFrom-Json) } catch { return $null }
}

function Test-Under([string]$Path, [string]$Base) {
    if (-not $Path -or -not $Base) { return $false }
    try {
        $p = [System.IO.Path]::GetFullPath($Path).TrimEnd('\', '/').ToLower()
        $b = [System.IO.Path]::GetFullPath($Base).TrimEnd('\', '/').ToLower()
    } catch { return $false }
    return ($p -eq $b -or $p.StartsWith($b + '\'))
}

function Get-List([string]$Text, [string]$Key) {
    return @((Get-KV $Text $Key) -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ })
}

$script:MigrationRx = '(?i)(manage\.py\s+migrate\b|prisma\s+migrate\s+(dev|deploy|reset)|prisma\s+db\s+push|\b(rails|rake)\s+db:(migrate|rollback|reset|setup|drop)|knex\s+migrate:(latest|up|down|rollback)|sequelize(-cli)?\s+db:migrate|typeorm\b.*migration:(run|revert)|alembic\s+(upgrade|downgrade)|flyway\b.*\b(migrate|clean)\b|liquibase\b.*\b(update|rollback)\b|dotnet\s+ef\s+database\s+update|supabase\s+db\s+(push|reset)|drizzle-kit\s+(push|migrate)|artisan\s+migrate|\b(npm|pnpm|yarn)\s+(run\s+)?[\w:-]*migrat)'

function Test-Migration([string]$Cmd, [string]$ProfileText) {
    if (-not $Cmd) { return $false }
    if ($Cmd -match $script:MigrationRx) { return $true }
    foreach ($m in (Get-List $ProfileText 'migrate_markers')) {
        if ($Cmd.ToLower().Contains($m.ToLower())) { return $true }
    }
    return $false
}
