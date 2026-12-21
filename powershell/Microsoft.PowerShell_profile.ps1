# Microsoft.PowerShell_profile.ps1
# Minimal profile derived from github.com/alkaiyali/dotfiles.
# Kept:    PSReadLine block (section 1-2), starship cached init (section 7).
# Dropped: OCC gateway env vars, zoxide, ble.sh parity, `cat`->bat / `grep`->rg
#          aliases (bat/ripgrep aren't installed here), CompletionPredictor.
#
# Interactivity gate: everything visual is skipped for non-interactive shells,
# so scripts and agent-spawned shells stay fast.

$Interactive = $Host.Name -eq 'ConsoleHost' -and `
               [Environment]::UserInteractive -and `
               -not [Console]::IsOutputRedirected

# ═══ 1. PSReadLine options (interactive only) ═══
if ($Interactive) {
    Set-PSReadLineOption -PredictionSource History
    Set-PSReadLineOption -PredictionViewStyle InlineView
    Set-PSReadLineOption -EditMode Windows
    Set-PSReadLineOption -BellStyle None
    Set-PSReadLineOption -MaximumHistoryCount 32768
    Set-PSReadLineOption -HistorySaveStyle SaveIncrementally
    Set-PSReadLineOption -HistoryNoDuplicates
    Set-PSReadLineOption -HistorySearchCursorMovesToEnd
    Set-PSReadLineOption -ShowToolTips

    # Don't record short noise or anything that smells like a credential.
    Set-PSReadLineOption -AddToHistoryHandler {
        param($line)
        if ($line.Length -lt 4) { return $false }
        if ($line -match '(password|secret|token|apikey|-AsPlainText)') { return $false }
        # Don't let mistyped `cd` paths into history: PSReadLine's inline
        # prediction would keep suggesting them (e.g. `cd repo\holistic\`).
        if ($line -match '^\s*cd\s+([^\s;|&''"]+)\s*$') {
            $p = $Matches[1]
            if ($p -notmatch '^(--?|\+|~|\$|%|\*|\?)' -and $p -notmatch '[*?\[\]]') {
                if (-not (Test-Path -LiteralPath $p -PathType Container)) { return $false }
            }
        }
        return $true
    }

    Set-PSReadLineOption -Colors @{
        InlinePrediction = "`e[38;5;238m"
        Command          = "`e[38;5;110m"
        Parameter        = "`e[38;5;145m"
        Operator         = "`e[38;5;145m"
        String           = "`e[38;5;108m"
        Number           = "`e[38;5;180m"
        Variable         = "`e[38;5;152m"
        Comment          = "`e[38;5;242m"
        Error            = "`e[38;5;167m"
        Default          = "`e[38;5;252m"
    }

    # ═══ 2. Keybindings ═══
    Set-PSReadLineKeyHandler -Key UpArrow   -Function HistorySearchBackward
    Set-PSReadLineKeyHandler -Key DownArrow -Function HistorySearchForward
    Set-PSReadLineKeyHandler -Key Tab       -Function MenuComplete
    Set-PSReadLineKeyHandler -Key Escape    -Function RevertLine
    Set-PSReadLineKeyHandler -Chord 'Ctrl+f' -Function ForwardWord
}

# ═══ 3. fzf — hand-rolled bindings (no PSFzf module) ═══
# PSFzf 2.7.12 costs ~674 ms to import on this machine just to register two
# key handlers. These do the same job for ~0 ms of startup cost.
$env:FZF_DEFAULT_OPTS = '--height 40% --layout=reverse --border --info=inline'
# Deliberately NO fd/rg probe: a failing Get-Command walks every PATH entry
# and cost ~800 ms per shell here. If you install fd later, uncomment:
#   $env:FZF_DEFAULT_COMMAND = 'fd --type f --hidden --exclude .git'
# The fzf lookup is inside the gate too: non-interactive shells never need it.
if ($Interactive) { $global:FzfExe = (Get-Command fzf -ErrorAction SilentlyContinue).Source }

if ($Interactive -and $global:FzfExe) {

    # Ctrl+R — fuzzy history search, newest first, pre-filtered by what you typed
    Set-PSReadLineKeyHandler -Chord 'Ctrl+r' -ScriptBlock {
        try {
            $line = ''; $cursor = 0
            [Microsoft.PowerShell.PSConsoleReadLine]::GetBufferState([ref]$line, [ref]$cursor)
            $histFile = (Get-PSReadLineOption).HistorySavePath
            $hist = @(Get-Content -LiteralPath $histFile -ErrorAction SilentlyContinue |
                        Where-Object { $_ -and $_.Length -ge 3 } |
                        Select-Object -Unique)
            [array]::Reverse($hist)
            $picked = $hist | & $global:FzfExe --query $line
            if ($picked) {
                [Microsoft.PowerShell.PSConsoleReadLine]::RevertLine()
                [Microsoft.PowerShell.PSConsoleReadLine]::Insert([string]$picked)
            }
        } catch {
            [Microsoft.PowerShell.PSConsoleReadLine]::InvokePrompt()
        }
    }

    # Ctrl+T — file picker; bounded walk so it can't hang in a huge tree
    Set-PSReadLineKeyHandler -Chord 'Ctrl+t' -ScriptBlock {
        try {
            $file = Get-ChildItem -Recurse -File -Depth 4 -ErrorAction SilentlyContinue |
                        Where-Object { $_.FullName -notmatch '\\(node_modules|\.git|AppData|\.cache)\\' } |
                        ForEach-Object { $_.FullName } |
                        & $global:FzfExe
            if ($file) {
                $p = if ($file -match '[\s'']') { "'" + ($file -replace "'", "''") + "'" } else { $file }
                [Microsoft.PowerShell.PSConsoleReadLine]::Insert($p)
            }
        } catch {
            [Microsoft.PowerShell.PSConsoleReadLine]::InvokePrompt()
        }
    }
}

# ═══ 4. Aliases — native cmdlets only, no extra binaries ═══
Set-Alias ll Get-ChildItem

# ═══ 5. starship — cached init, interactive only, must be LAST ═══
if ($Interactive) {
    $sBin = (Get-Command starship -ErrorAction SilentlyContinue).Source
    if ($sBin) {
        $cacheDir = Join-Path $HOME '.cache'
        if (-not (Test-Path $cacheDir)) { New-Item -ItemType Directory -Path $cacheDir -Force | Out-Null }
        $sCache = Join-Path $cacheDir 'starship-pwsh.ps1'
        # NOTE: since starship 1.17, plain `init powershell` emits a 115-byte
        # trampoline that re-runs the binary on every prompt load (~174 ms).
        # Caching --print-full-init instead makes it a plain dot-source (~77 ms).
        if (-not (Test-Path $sCache) -or ((Get-Item $sBin).LastWriteTime -gt (Get-Item $sCache).LastWriteTime)) {
            & starship init powershell --print-full-init | Out-File -FilePath $sCache -Encoding utf8
        }
        . $sCache
        Enable-TransientPrompt
        function Invoke-Starship-TransientFunction { & starship module character }
    }
}

# ═══ 6. zoxide — cached init. MUST come AFTER starship ═══
# zoxide's PowerShell init does:  $global:__zoxide_prompt_old = $function:prompt
# then installs a wrapper prompt that calls __zoxide_hook to record the cwd.
# Run it before starship and starship overwrites the prompt -> the hook never
# fires and the database stays silently empty. Hence: starship first, zoxide last.
if ($Interactive) {
    $zBin = (Get-Command zoxide -ErrorAction SilentlyContinue).Source
    if ($zBin) {
        $cacheDir = Join-Path $HOME '.cache'
        if (-not (Test-Path $cacheDir)) { New-Item -ItemType Directory -Path $cacheDir -Force | Out-Null }
        $zCache = Join-Path $cacheDir 'zoxide-pwsh.ps1'
        if (-not (Test-Path $zCache) -or ((Get-Item $zBin).LastWriteTime -gt (Get-Item $zCache).LastWriteTime)) {
            # NOTE: no --cmd cd. Overriding cd with a function kills its native
            # path Tab-completion, and drops z/zi in favour of cd/cdi.
            # Native cd stays untouched and still feeds the database via the hook.
            & zoxide init powershell | Out-File -FilePath $zCache -Encoding utf8
        }
        . $zCache
    }
}

# fnm (Node version manager)
# `fnm env --use-on-cd` aliases `cd` to a bare one-arg wrapper, which throws
# away Set-Location's native completion (it falls back to file completion and
# loses -LiteralPath/-StackName). Redefine the wrapper as a proper Set-Location
# proxy and delegate path completion back to Set-Location, so `cd` keeps
# native tab-completion while fnm still auto-switches Node on cd.
fnm env --use-on-cd --shell powershell | Out-String | Invoke-Expression

function global:Set-LocationWithFnm {
    [CmdletBinding(DefaultParameterSetName = 'Path')]
    param(
        [Parameter(ParameterSetName = 'Path', Position = 0, ValueFromPipeline = $true, ValueFromPipelineByPropertyName = $true)]
        [string] $Path,
        [Parameter(ParameterSetName = 'LiteralPath', Mandatory = $true, ValueFromPipelineByPropertyName = $true)]
        [Alias('PSPath', 'LP')]
        [string] $LiteralPath,
        [Parameter(ParameterSetName = 'Stack', Mandatory = $true)]
        [string] $StackName,
        [Parameter(ValueFromPipelineByPropertyName = $true)]
        [switch] $PassThru
    )
    process {
        switch ($PSCmdlet.ParameterSetName) {
            'LiteralPath' { Microsoft.PowerShell.Management\Set-Location -LiteralPath $LiteralPath }
            'Stack'       { Microsoft.PowerShell.Management\Set-Location -StackName $StackName }
            default {
                if ($PSBoundParameters.ContainsKey('Path')) { Microsoft.PowerShell.Management\Set-Location -Path $Path }
                else { Microsoft.PowerShell.Management\Set-Location }
            }
        }
    }
    end { Set-FnmOnLoad }
}

if ($Interactive) {
    $fnmPathCompleter = {
        param($commandName, $parameterName, $wordToComplete, $commandAst, $fakeBoundParameters)
        $line = "Set-Location -$parameterName $wordToComplete"
        (TabExpansion2 -inputScript $line -cursorColumn $line.Length).CompletionMatches
    }
    Register-ArgumentCompleter -CommandName Set-LocationWithFnm -ParameterName Path -ScriptBlock $fnmPathCompleter
    Register-ArgumentCompleter -CommandName Set-LocationWithFnm -ParameterName LiteralPath -ScriptBlock $fnmPathCompleter
}
