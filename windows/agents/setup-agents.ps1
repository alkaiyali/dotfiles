# setup-agents.ps1
# Sets up OpenCode, Codex (wired to an OpenCode Go subscription through OpenCode
# Console) and Orca on a fresh Windows machine. Idempotent-ish; safe to re-run.
#
# Usage:
#   .\windows\agents\setup-agents.ps1
#   .\windows\agents\setup-agents.ps1 -Force   # overwrite differing config files

param([switch]$Force)

#Requires -Version 5.1
$ErrorActionPreference = 'Stop'

$src = Split-Path -Parent $MyInvocation.MyCommand.Path

function Refresh-Path {
    $env:Path = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' + [Environment]::GetEnvironmentVariable('Path', 'User')
}

function Copy-Config {
    param([string]$From, [string]$To)
    if (-not (Test-Path -LiteralPath $From)) { return }
    if (Test-Path -LiteralPath $To) {
        $same = (Get-FileHash -LiteralPath $From).Hash -eq (Get-FileHash -LiteralPath $To).Hash
        if ($same) {
            Write-Host "  ok    $To"
            return
        }
        if (-not $Force) {
            Write-Host "  SKIP  $To (differs; pass -Force to overwrite)"
            return
        }
    }
    New-Item -ItemType Directory -Force (Split-Path -Parent $To) | Out-Null
    Copy-Item -LiteralPath $From -Destination $To -Force
    Write-Host "  copy  $To"
}

if (-not (Get-Command npm -ErrorAction SilentlyContinue)) {
    throw 'npm/node not found. Install Node.js first (bootstrap-new-machine.ps1 installs PowerShell only; use winget install OpenJS.NodeJS.LTS).'
}

Write-Host "`n=== 1. OpenCode CLI ==="
if (-not (Get-Command opencode -ErrorAction SilentlyContinue)) {
    npm install -g @opencode/cli
    Refresh-Path
} else {
    Write-Host ('opencode ' + (opencode --version))
}

Write-Host "`n=== 2. Codex CLI ==="
if (-not (Get-Command codex -ErrorAction SilentlyContinue)) {
    npm install -g @openai/codex
    Refresh-Path
} else {
    Write-Host ('codex ' + (codex --version))
}

Write-Host "`n=== 3. Orca ==="
if (-not (Get-Command orca -ErrorAction SilentlyContinue)) {
    winget install --id StablyAI.Orca --source winget --accept-source-agreements --accept-package-agreements
    Refresh-Path
    Write-Host 'Orca installed. Open it once so its runtime is running before the hooks step below.'
} else {
    Write-Host ('orca ' + (orca --version))
}

Write-Host "`n=== 4. OpenCode config ==="
$ocDst = Join-Path $HOME '.config\opencode'
New-Item -ItemType Directory -Force $ocDst | Out-Null
foreach ($name in 'opencode.jsonc', 'cli.json', 'tui.json') {
    Copy-Config (Join-Path $src "opencode\$name") (Join-Path $ocDst $name)
}
foreach ($sub in 'commands', 'agents') {
    $subSrc = Join-Path $src "opencode\$sub"
    if (-not (Test-Path -LiteralPath $subSrc)) { continue }
    Get-ChildItem -LiteralPath $subSrc -Filter '*.md' -File | ForEach-Object {
        Copy-Config $_.FullName (Join-Path $ocDst "$sub\$($_.Name)")
    }
}

# Shared skills live in dotfiles\skills and are junctioned into OpenCode's
# global skills folder so edits in the repo apply live on every machine.
$repoRoot = Split-Path -Parent (Split-Path -Parent $src)
$skillsSrc = Join-Path $repoRoot 'skills'
$skillsDst = Join-Path $ocDst 'skills'
if (Test-Path -LiteralPath $skillsSrc) {
    $existing = if (Test-Path -LiteralPath $skillsDst) { Get-Item -LiteralPath $skillsDst -Force } else { $null }
    if ($null -eq $existing) {
        New-Item -ItemType Junction -Path $skillsDst -Target $skillsSrc | Out-Null
        Write-Host "  link  $skillsDst -> $skillsSrc"
    } elseif ($existing.LinkType -eq 'Junction' -and $existing.Target -contains $skillsSrc) {
        Write-Host "  ok    $skillsDst -> $skillsSrc"
    } elseif ($existing.LinkType -eq 'Junction') {
        Remove-Item -LiteralPath $skillsDst -Force
        New-Item -ItemType Junction -Path $skillsDst -Target $skillsSrc | Out-Null
        Write-Host "  relink $skillsDst -> $skillsSrc"
    } else {
        Write-Host "  SKIP  $skillsDst (exists as a real file/folder; move it aside and re-run)"
    }
}
Write-Host '  note: cli.json / tui.json load the Orca OpenCode status plugin; Orca (or `orca agent hooks on`) creates the plugin files.'
Write-Host '  note: opencode.jsonc has user-specific MCP paths (Blender Python, Roblox) — adjust if they live elsewhere.'

Write-Host "`n=== 5. Codex -> OpenCode Go ==="
$codexConfig = Join-Path $HOME '.codex\config.toml'
$haveConsoleProvider = (Test-Path -LiteralPath $codexConfig) -and
    ((Get-Content -LiteralPath $codexConfig -Raw) -match 'opencode-console')
if ($haveConsoleProvider -and -not $Force) {
    Write-Host '  ok    Codex already configured for OpenCode Console (run with -Force to redo sign-in/setup)'
} else {
    Write-Host '  Sign in through the browser when prompted, then pick the workspace with the Go subscription.'
    npx -y @opencode/console setup codex --go
    if ($LASTEXITCODE -ne 0) { throw "opencode console setup failed (exit $LASTEXITCODE)" }
}

Write-Host "`n=== 6. Orca agent hooks ==="
if (Get-Command orca -ErrorAction SilentlyContinue) {
    orca agent hooks on | Out-Null
    if ($LASTEXITCODE -ne 0) {
        Write-Host '  SKIP  Orca hooks: is Orca running? Open Orca, then rerun: orca agent hooks on'
    } else {
        Write-Host '  ok    Orca managed hooks enabled (Codex hooks.json + approval hashes written)'
    }
}

Write-Host "`n=== 7. Orca Main bot persona ==="
$botDir = Join-Path $HOME '.orca\bots\main'
if (Test-Path -LiteralPath $botDir) {
    foreach ($name in 'SOUL.md', 'MEMORY.md') {
        Copy-Config (Join-Path $src "orca\bots\main\$name") (Join-Path $botDir $name)
    }
} else {
    Write-Host '  SKIP  Main bot folder not created yet (start Orca and create the Main bot, then rerun)'
}

Write-Host "`nDone. Sign in to OpenCode if needed (opencode then /connect -> OpenCode), then run codex or orca."
