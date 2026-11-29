#Requires -Version 5.1

<#
.SYNOPSIS
    Installation of Shortcuts - self-contained, two-mode installer.

.DESCRIPTION
    Installs the Shortcuts toolkit on Windows. Operates in two modes:

    Remote mode (irm .../install.ps1 | iex):
        Bootstraps Scoop and git inline, clones the repo, then delegates to local mode.

    Local mode (.\install.ps1 -InPlace):
        Sources lib utilities, installs Scoop dependencies, mandatory and optional
        tools, removes an existing Keypirinha or splits Alt+Space and Win+Alt+Space
        with it, sets the folders of the Shortcuts extension, and starts PowerToys.

    Can be dot-sourced (. .\install.ps1) to expose functions without running main logic.

.PARAMETER InPlace
    Run in local mode without cloning/updating the repository.
    Used by remote mode to delegate to the cloned script.

.PARAMETER Branch
    Branch to clone/pull in remote mode. Defaults to "develop".
    Used by CI to test feature branches via remote mode.

.PARAMETER SkipAdminCheck
    Skip the administrator-privilege check. Used by CI runners that always run elevated.

.EXAMPLE
    irm https://raw.githubusercontent.com/xxthunder/shortcuts/refs/heads/develop/bin/install.ps1 | iex

.EXAMPLE
    $tmp = Join-Path $Env:TEMP "install.ps1"; irm $url | Set-Content $tmp; & $tmp -Branch "feature/my-branch"; Remove-Item $tmp

.EXAMPLE
    .\bin\install.ps1 -InPlace
#>

# Suppress linter warnings for necessary patterns
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingInvokeExpression', '', Justification = 'Invoke-Expression is required for Scoop installer which returns a script string')]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '', Justification = 'Write-Host is required for colored console output in remote mode')]
[CmdletBinding()]
param (
    [Parameter(Mandatory = $false, HelpMessage = 'Install in place without cloning/updating the repository.')]
    [switch]$InPlace = $false,

    [Parameter(Mandatory = $false, HelpMessage = 'Branch to clone/pull in remote mode. Defaults to develop.')]
    [string]$Branch = "develop",

    [Parameter(Mandatory = $false, HelpMessage = 'Skip the administrator-privilege check. Used by CI runners that always run elevated.')]
    [switch]$SkipAdminCheck = $false
)

$ErrorActionPreference = 'Stop'
$InformationPreference = 'Continue'

#region Shared Functions (available in both modes)

function Test-AdminPrivilege {
    <#
    .SYNOPSIS
        Tests whether the current session is running with administrator privileges.
    #>
    $currentUser = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object Security.Principal.WindowsPrincipal($currentUser)
    return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function New-Shortcut {
    <#
    .SYNOPSIS
        Creates a Windows shortcut (.lnk) at the target path pointing to the given path.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param (
        [Parameter(Mandatory = $true, Position = 0)]
        [string]$target,
        [Parameter(Mandatory = $true, Position = 1)]
        [string]$path
    )
    if ($PSCmdlet.ShouldProcess($target, "Create shortcut")) {
        $WshShell = New-Object -ComObject WScript.Shell
        $Shortcut = $WshShell.CreateShortcut($target)
        $Shortcut.TargetPath = $path
        $Shortcut.Save()
    }
}

function New-StartupShortcut {
    <#
    .SYNOPSIS
        Creates a shortcut in the Windows Startup folder.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param (
        [Parameter(Mandatory = $true, Position = 0)]
        [string]$name,
        [Parameter(Mandatory = $true, Position = 1)]
        [string]$path
    )
    if ($PSCmdlet.ShouldProcess($name, "Create startup shortcut")) {
        $startupPath = Join-Path -Path $env:APPDATA -ChildPath "Microsoft\Windows\Start Menu\Programs\Startup"
        New-Shortcut -target (Join-Path -Path $startupPath -ChildPath "$name.lnk") -path $path
    }
}

#endregion

if (-not $InPlace) {
    #region Remote Mode - inline bootstrap, clone, delegate

    Set-StrictMode -Version Latest

    $repoUrl = "https://github.com/xxthunder/shortcuts.git"
    $shortcutsDir = "$Env:USERPROFILE\shortcuts"
    $branch = $Branch

    # Admin guard
    if (-not $SkipAdminCheck -and (Test-AdminPrivilege)) {
        Write-Host "ERROR: This script should not be run with administrator privileges. Please run it from a normal PowerShell console." -ForegroundColor Red
        exit 1
    }

    # Install Scoop if not present
    if (-not (Get-Command scoop -ErrorAction SilentlyContinue)) {
        Write-Host "==> Installing Scoop..." -ForegroundColor Cyan
        Invoke-RestMethod -Uri https://get.scoop.sh | Invoke-Expression
        # Refresh PATH so scoop is available
        $Env:Path = [System.Environment]::GetEnvironmentVariable("Path", "Machine") + ";" + [System.Environment]::GetEnvironmentVariable("Path", "User")
    }

    # Install git if not present
    if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
        Write-Host "==> Installing git..." -ForegroundColor Cyan
        scoop install git
        $Env:Path = [System.Environment]::GetEnvironmentVariable("Path", "Machine") + ";" + [System.Environment]::GetEnvironmentVariable("Path", "User")
    }

    # Clone or pull repository
    if (Test-Path $shortcutsDir) {
        Write-Host "==> Updating repository..." -ForegroundColor Cyan
        Push-Location $shortcutsDir
        try {
            git fetch origin $branch
            git checkout $branch
            git pull origin $branch
        }
        finally {
            Pop-Location
        }
    }
    else {
        Write-Host "==> Cloning repository..." -ForegroundColor Cyan
        git clone -b $branch $repoUrl $shortcutsDir
    }

    # Delegate to local mode (pass through SkipAdminCheck if set)
    $delegateArgs = @{ InPlace = $true }
    if ($SkipAdminCheck) { $delegateArgs['SkipAdminCheck'] = $true }
    Write-Host "==> Running local installer..." -ForegroundColor Cyan
    & "$shortcutsDir\bin\install.ps1" @delegateArgs
    exit

    #endregion
}
else {
    #region Local Mode - full installation with dot-sourceable functions

    # Resolve repo root from script location
    $script:repoRoot = Split-Path $PSScriptRoot -Parent

    # Source lib utilities
    . "$script:repoRoot\lib\utils\utils.ps1"

    #region Exposed Functions

    # Process names, each list stated once for every function that looks for them. Command
    # Palette and the extension run on their own, and the extension reads its folders only
    # when it starts, so a restart stops all three (as uat.ps1 of CmdPal.Extension.Shortcuts does)
    $script:PowerToysProcessName = @('PowerToys', 'Microsoft.CmdPal.UI', 'CmdPal.Extension.Shortcuts')
    $script:KeypirinhaProcessName = @('keypirinha', 'keypirinha-x64', 'keypirinha-x86')

    function Get-CommandPaletteSettingsPath {
        <#
        .SYNOPSIS
            Returns the path of Command Palette's settings.json in its package folder.
        #>
        Join-Path $Env:LOCALAPPDATA 'Packages\Microsoft.CommandPalette_8wekyb3d8bbwe\LocalState\settings.json'
    }

    function Install-Scoop {
        <#
        .SYNOPSIS
            Installs Scoop package manager if not already present. Idempotent.
        #>
        if (Get-Command scoop -ErrorAction SilentlyContinue) {
            Write-Status "Scoop is already installed"
            return
        }

        Write-Status "Installing Scoop..."
        $installer = Invoke-RestMethod -Uri https://get.scoop.sh
        Invoke-Expression $installer
        Initialize-EnvPath
        Write-Success "Scoop installed"
    }

    function Install-ScoopDependency {
        <#
        .SYNOPSIS
            Installs Scoop's own prerequisites in the correct dependency order.
        #>
        $deps = @('lessmsi', '7zip', 'innounp', 'dark')
        foreach ($dep in $deps) {
            Write-Status "Installing Scoop dependency: $dep"
            Invoke-CommandLine -CommandLine "scoop install $dep" -StopAtError $false
        }
    }

    function Install-Git {
        <#
        .SYNOPSIS
            Installs git via Scoop if not already available in PATH. Idempotent.
        #>
        if (Get-Command git -ErrorAction SilentlyContinue) {
            Write-Status "git is already installed"
            return
        }

        Write-Status "Installing git..."
        Invoke-CommandLine -CommandLine "scoop install git" -StopAtError $true
        Initialize-EnvPath
        Write-Success "git installed"
    }

    function Install-MandatoryToolset {
        <#
        .SYNOPSIS
            Installs mandatory tools from scoop_mandatory.json (pwsh, powertoys, cmdpal-shortcuts).
        #>
        $mandatoryJson = Join-Path $script:repoRoot 'scoop_mandatory.json'
        Write-Status "Installing mandatory tools..."
        Invoke-CommandLine -CommandLine "scoop import `"$mandatoryJson`"" -StopAtError $true
        Write-Success "Mandatory tools installed"
    }

    function Start-Launcher {
        <#
        .SYNOPSIS
            Starts PowerToys (Command Palette), or restarts it with -Restart. Skipped in CI,
            where headless runners cannot launch GUI apps.
        .DESCRIPTION
            A running PowerToys is left alone unless -Restart is given; then PowerToys,
            Command Palette and the Shortcuts extension are stopped and PowerToys is started
            again, so Command Palette reads a changed hotkey and the extension its changed
            folders.
        #>
        [CmdletBinding(SupportsShouldProcess)]
        param(
            [switch]$Restart
        )

        if (Test-RunningInCIorTestEnvironment) {
            return
        }
        $running = @(Get-Process -Name $script:PowerToysProcessName -ErrorAction SilentlyContinue | Where-Object { $_ })
        if ($running.Count -gt 0) {
            if (-not $Restart) {
                return
            }
            if (-not $PSCmdlet.ShouldProcess('PowerToys', 'Restart')) {
                return
            }
            Write-Status "Restarting PowerToys so Command Palette picks up its new settings..."
            try {
                $running | Stop-Process -Force -ErrorAction Stop
            }
            catch {
                Write-Warning "PowerToys could not be stopped ($($_.Exception.Message)); restart PowerToys by hand (tray icon, Exit, then start PowerToys) so Command Palette picks up its new settings."
                return
            }
            $running | Wait-Process -Timeout 10 -ErrorAction SilentlyContinue
        }
        elseif (-not $PSCmdlet.ShouldProcess('PowerToys', 'Start')) {
            return
        }
        Start-Process -FilePath (Join-Path $Env:USERPROFILE 'scoop\apps\powertoys\current\PowerToys.exe')
    }

    function ConvertTo-SortedJson {
        <#
        .SYNOPSIS
            Writes a settings value as compact JSON with the keys of an object sorted, so two
            values compare equal whatever order their keys were written in.
        #>
        param(
            [Parameter(Position = 0)]
            [AllowNull()]
            [object]$Value
        )

        if ($Value -is [System.Management.Automation.PSCustomObject]) {
            $sorted = [ordered]@{}
            foreach ($p in ($Value.PSObject.Properties | Sort-Object Name)) {
                $sorted[$p.Name] = $p.Value
            }
            return ConvertTo-Json ([pscustomobject]$sorted) -Depth 10 -Compress
        }
        return ConvertTo-Json $Value -Depth 10 -Compress
    }

    function Set-JsonSetting {
        <#
        .SYNOPSIS
            Sets one top-level key of a JSON settings file and keeps every other setting.
        .DESCRIPTION
            Creates the file and its directory when there is none; an empty file counts as
            none. A file that is not a JSON object is left unchanged, with a warning. Writes
            UTF-8 without a byte order mark, and only when the value changes.
        .OUTPUTS
            $true when the file was written with a new value, else $false.
        #>
        [CmdletBinding(SupportsShouldProcess)]
        param(
            [Parameter(Mandatory = $true)]
            [string]$Path,
            [Parameter(Mandatory = $true)]
            [string]$Name,
            [Parameter(Mandatory = $true)]
            [object]$Value,
            [string]$Action = "Set $Name"
        )

        if (-not $PSCmdlet.ShouldProcess($Path, $Action)) {
            return $false
        }
        $settings = $null
        if (Test-Path $Path) {
            $raw = Get-Content $Path -Raw -Encoding UTF8
            if (-not [string]::IsNullOrWhiteSpace($raw)) {
                try {
                    $settings = $raw | ConvertFrom-Json
                }
                catch {
                    $settings = $null
                }
                if ($settings -isnot [System.Management.Automation.PSCustomObject]) {
                    Write-Warning "Settings '$Path' are not a JSON object; $Name left unchanged."
                    return $false
                }
            }
        }
        else {
            New-Item -ItemType Directory -Path (Split-Path $Path -Parent) -Force | Out-Null
        }
        if ($null -eq $settings) {
            $settings = [pscustomobject]@{}
        }
        $old = $settings.PSObject.Properties[$Name]
        if ($old -and (ConvertTo-SortedJson $old.Value) -eq (ConvertTo-SortedJson $Value)) {
            return $false
        }
        $settings | Add-Member -NotePropertyName $Name -NotePropertyValue $Value -Force
        $json = $settings | ConvertTo-Json -Depth 10
        [System.IO.File]::WriteAllText($Path, $json, (New-Object System.Text.UTF8Encoding $false))
        return $true
    }

    function Set-CommandPaletteHotkey {
        <#
        .SYNOPSIS
            Sets Command Palette's activation shortcut to Alt+Space or Win+Alt+Space.
        .DESCRIPTION
            Merges the top-level key Hotkey into Command Palette's settings.json and keeps
            every other setting. A running Command Palette picks it up after a restart.
        .OUTPUTS
            $true when the hotkey changed, else $false.
        #>
        [CmdletBinding(SupportsShouldProcess)]
        param(
            [ValidateSet('Alt+Space', 'Win+Alt+Space')]
            [string]$Hotkey = 'Alt+Space',
            [string]$SettingsPath = (Get-CommandPaletteSettingsPath)
        )

        $value = [pscustomobject]@{ win = ($Hotkey -eq 'Win+Alt+Space'); ctrl = $false; alt = $true; shift = $false; code = 32; key = '' }
        Set-JsonSetting -Path $SettingsPath -Name 'Hotkey' -Value $value -Action "Set Command Palette hotkey to $Hotkey"
    }

    function Get-CommandPaletteHotkey {
        <#
        .SYNOPSIS
            Reads Command Palette's activation shortcut: Alt+Space, Win+Alt+Space, Other,
            or nothing when settings.json sets none. A Hotkey that is not a complete object
            reads as Other.
        #>
        param(
            [string]$SettingsPath = (Get-CommandPaletteSettingsPath)
        )

        if (-not (Test-Path $SettingsPath)) {
            return $null
        }
        try {
            $settings = Get-Content $SettingsPath -Raw -Encoding UTF8 | ConvertFrom-Json
        }
        catch {
            return $null
        }
        if ($settings -isnot [System.Management.Automation.PSCustomObject] -or -not $settings.PSObject.Properties['Hotkey']) {
            return $null
        }
        $h = $settings.Hotkey
        if ($h -isnot [System.Management.Automation.PSCustomObject]) {
            return 'Other'
        }
        foreach ($key in 'win', 'ctrl', 'alt', 'shift', 'code') {
            if (-not $h.PSObject.Properties[$key]) {
                return 'Other'
            }
        }
        if ($h.alt -and -not $h.ctrl -and -not $h.shift -and $h.code -eq 32) {
            if ($h.win) { return 'Win+Alt+Space' }
            return 'Alt+Space'
        }
        return 'Other'
    }

    function ConvertTo-CanonicalHotkey {
        <#
        .SYNOPSIS
            Writes a Keypirinha hotkey such as "alt + win + space" as Win+Alt+Space:
            modifiers in the order Win, Ctrl, Alt, Shift, then the key. A hotkey with
            another modifier comes back as given, trimmed, so it never matches a known key.
        #>
        param(
            [Parameter(Position = 0)]
            [AllowEmptyString()]
            [string]$Text
        )

        $parts = @($Text -split '\+' | ForEach-Object { $_.Trim() } | Where-Object { $_ })
        if ($parts.Count -eq 0) {
            return $null
        }
        $order = @('Win', 'Ctrl', 'Alt', 'Shift')
        $given = if ($parts.Count -gt 1) { $parts[0..($parts.Count - 2)] } else { @() }
        foreach ($m in $given) {
            if ($order -notcontains $m) {
                return $Text.Trim()
            }
        }
        $modifiers = foreach ($m in $order) { if ($given -contains $m) { $m } }
        $key = $parts[-1]
        $key = $key.Substring(0, 1).ToUpper() + $key.Substring(1).ToLower()
        return (@($modifiers) + $key) -join '+'
    }

    function Get-KeypirinhaHotkey {
        <#
        .SYNOPSIS
            Reads hotkey_run of the [app] section of Keypirinha's user Keypirinha.ini, in
            canonical form; nothing when the file does not set it.
        #>
        param(
            [Parameter(Mandatory = $true)]
            [string]$IniPath
        )

        if (-not (Test-Path $IniPath)) {
            return $null
        }
        $section = ''
        foreach ($line in Get-Content $IniPath -Encoding UTF8) {
            if ($line -match '^\s*\[(.+)\]\s*$') {
                $section = $Matches[1].Trim()
            }
            elseif ($section -eq 'app' -and $line -match '^\s*hotkey_run\s*=(.*)$') {
                return ConvertTo-CanonicalHotkey $Matches[1]
            }
        }
        return $null
    }

    function Set-KeypirinhaHotkey {
        <#
        .SYNOPSIS
            Sets hotkey_run in the [app] section of Keypirinha's user Keypirinha.ini and
            keeps every other line, the file's line endings and its byte order mark. A
            running Keypirinha applies it at once.
        #>
        [CmdletBinding(SupportsShouldProcess)]
        param(
            [Parameter(Mandatory = $true)]
            [ValidateSet('Alt+Space', 'Win+Alt+Space')]
            [string]$Hotkey,
            [Parameter(Mandatory = $true)]
            [string]$IniPath
        )

        if (-not $PSCmdlet.ShouldProcess($IniPath, "Set Keypirinha hotkey to $Hotkey")) {
            return
        }
        $entry = "hotkey_run = $Hotkey"
        $lines = [System.Collections.Generic.List[string]]::new()
        $newline = "`r`n"
        $bom = $false
        if (Test-Path $IniPath) {
            $bytes = [System.IO.File]::ReadAllBytes($IniPath)
            $bom = $bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF
            $text = [System.IO.File]::ReadAllText($IniPath)
            if ($text -notmatch "`r`n" -and $text -match "`n") {
                $newline = "`n"
            }
            $lines.AddRange([string[]]($text -split "`r?`n"))
            if ($lines.Count -gt 0 -and $lines[$lines.Count - 1] -eq '') {
                $lines.RemoveAt($lines.Count - 1)
            }
        }
        else {
            New-Item -ItemType Directory -Path (Split-Path $IniPath -Parent) -Force | Out-Null
        }

        $section = ''
        $appHeader = -1
        $done = $false
        for ($i = 0; $i -lt $lines.Count; $i++) {
            if ($lines[$i] -match '^\s*\[(.+)\]\s*$') {
                $section = $Matches[1].Trim()
                if ($section -eq 'app' -and $appHeader -lt 0) { $appHeader = $i }
            }
            elseif ($section -eq 'app' -and $lines[$i] -match '^\s*hotkey_run\s*=') {
                $lines[$i] = $entry
                $done = $true
                break
            }
        }
        if (-not $done) {
            if ($appHeader -ge 0) {
                $lines.Insert($appHeader + 1, $entry)
            }
            else {
                $lines.InsertRange(0, [string[]]@('[app]', $entry, ''))
            }
        }
        [System.IO.File]::WriteAllText($IniPath, (($lines -join $newline) + $newline), (New-Object System.Text.UTF8Encoding $bom))
    }

    function Remove-Keypirinha {
        <#
        .SYNOPSIS
            Stops Keypirinha, uninstalls it through scoop and removes its autostart entry.
        .DESCRIPTION
            scoop uninstall runs without -p, so the persisted portable profile stays and
            scoop install keypirinha brings Keypirinha back as it was.
        #>
        [CmdletBinding(SupportsShouldProcess)]
        param()

        if (-not $PSCmdlet.ShouldProcess('Keypirinha', 'Stop, uninstall and remove its autostart entry')) {
            return
        }
        Get-Process -Name $script:KeypirinhaProcessName -ErrorAction SilentlyContinue | Stop-Process -Force
        Write-Status "Uninstalling Keypirinha..."
        Invoke-CommandLine -CommandLine 'scoop uninstall keypirinha' -StopAtError $true
        Remove-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' -Name 'Keypirinha' -ErrorAction SilentlyContinue
        Write-Success "Keypirinha removed; its profile stays in scoop's persist folder"
    }

    function Invoke-LauncherMigration {
        <#
        .SYNOPSIS
            Settles the hotkeys of Command Palette and an existing Keypirinha.
        .DESCRIPTION
            Without Keypirinha, Command Palette gets Alt+Space. With Keypirinha, it asks
            whether to remove it (the default) or keep it; kept, it asks which launcher
            gets Alt+Space, and the other one gets Win+Alt+Space. When the two are already
            split between Alt+Space and Win+Alt+Space, it asks nothing and changes no key.
            Keypirinha counts as installed when scoop's current folder of it exists. In CI the
            first question answers Keep, so CI uninstalls nothing.
        .OUTPUTS
            $true when Command Palette's hotkey changed, else $false.
        #>
        param(
            [string]$KeypirinhaRoot = (Join-Path $Env:USERPROFILE 'scoop\apps\keypirinha')
        )

        if (-not (Test-Path (Join-Path $KeypirinhaRoot 'current'))) {
            return [bool](Set-CommandPaletteHotkey -Hotkey 'Alt+Space')
        }

        $iniPath = Join-Path $KeypirinhaRoot 'current\portable\Profile\User\Keypirinha.ini'
        $split = @((Get-CommandPaletteHotkey), (Get-KeypirinhaHotkey -IniPath $iniPath)) -join '|'
        if ($split -in @('Alt+Space|Win+Alt+Space', 'Win+Alt+Space|Alt+Space')) {
            Write-Status "Command Palette and Keypirinha already split Alt+Space and Win+Alt+Space; hotkeys unchanged"
            return $false
        }

        $running = if (Get-Process -Name $script:KeypirinhaProcessName -ErrorAction SilentlyContinue) { 'running' } else { 'not running' }
        $action = Get-UserChoice -message "Keypirinha found ($running). Command Palette replaces it:" -options @('Remove', 'Keep') -defaultOption 'Remove' -valueForCi 'Keep'
        if ($action -eq 'Remove') {
            Remove-Keypirinha | Out-Null
            return [bool](Set-CommandPaletteHotkey -Hotkey 'Alt+Space')
        }

        $winner = Get-UserChoice -message "Which launcher gets Alt+Space? The other one gets Win+Alt+Space." -options @('Command Palette', 'Keypirinha') -defaultOption 'Command Palette'
        if ($winner -eq 'Keypirinha') {
            $changed = [bool](Set-CommandPaletteHotkey -Hotkey 'Win+Alt+Space')
            Set-KeypirinhaHotkey -Hotkey 'Alt+Space' -IniPath $iniPath | Out-Null
        }
        else {
            $changed = [bool](Set-CommandPaletteHotkey -Hotkey 'Alt+Space')
            Set-KeypirinhaHotkey -Hotkey 'Win+Alt+Space' -IniPath $iniPath | Out-Null
        }
        return $changed
    }

    function Set-ShortcutsExtensionPattern {
        <#
        .SYNOPSIS
            Sets the folders of the Shortcuts extension to shortcuts and shortcuts_private.
        .DESCRIPTION
            Merges the key CmdPal.Extension.Shortcuts.Patterns into the settings.json of the
            extension's Store package and keeps every other setting. The value holds one
            pattern per line; the extension expands %USERPROFILE% itself. A running Command
            Palette picks it up after a restart.
        .OUTPUTS
            $true when the folders changed, else $false.
        #>
        [CmdletBinding(SupportsShouldProcess)]
        param(
            [string]$SettingsPath = (Join-Path $Env:LOCALAPPDATA 'Packages\karnomag.ShortcutsforCommandPalette_nsydvkza7yaey\LocalState\settings.json')
        )

        $patterns = @('%USERPROFILE%\shortcuts\**', '%USERPROFILE%\shortcuts_private\**') -join "`r`n"
        Set-JsonSetting -Path $SettingsPath -Name 'CmdPal.Extension.Shortcuts.Patterns' -Value $patterns -Action 'Set the Shortcuts extension folders'
    }

    function Invoke-Install {
        <#
        .SYNOPSIS
            Runs the install sequence.
        #>
        param(
            [Parameter(Mandatory = $true)]
            [string]$ShortcutsDir
        )

        Install-Scoop
        Install-ScoopDependency
        Install-Git
        Install-MandatoryToolset
        Install-PwshSpectreDependency
        Install-OptionalToolset

        # Post-install: private shortcuts directory
        New-Directory "$Env:USERPROFILE\shortcuts_private"

        # Post-install: AutoHotkey startup shortcut (only if autohotkey is installed)
        if (Get-Command autohotkey -ErrorAction SilentlyContinue) {
            New-StartupShortcut -name "shortcuts_hotkeys" -path "$ShortcutsDir\tools\AutoHotKey\hotkeys.cmd"
        }

        $hotkeyChanged = [bool](Invoke-LauncherMigration)
        $foldersChanged = [bool](Set-ShortcutsExtensionPattern)

        # Start PowerToys, or restart it so Command Palette reads what changed (skipped in CI)
        Start-Launcher -Restart:($hotkeyChanged -or $foldersChanged)
    }

    function Install-OptionalToolset {
        <#
        .SYNOPSIS
            Installs optional tools from scoop_optional.json.
            Prompts in interactive mode, skips in CI, installs unconditionally with -Force.

        .PARAMETER Force
            Install without prompting.
        #>
        param(
            [switch]$Force
        )

        $optionalJson = Join-Path $script:repoRoot 'scoop_optional.json'

        if ($Force) {
            Write-Status "Installing optional tools (forced)..."
            Invoke-CommandLine -CommandLine "scoop import `"$optionalJson`"" -StopAtError $true
            Write-Success "Optional tools installed"
            return
        }

        if (Test-RunningInCIorTestEnvironment) {
            Write-Status "CI environment detected - skipping optional tools"
            return
        }

        $install = Get-UserConfirmation -message "Install optional tools (windows-terminal, ditto, winmerge, sysinternals, vscode, autohotkey)?"
        if ($install) {
            Write-Status "Installing optional tools..."
            Invoke-CommandLine -CommandLine "scoop import `"$optionalJson`"" -StopAtError $true
            Write-Success "Optional tools installed"
        }
        else {
            Write-Status "Skipping optional tools"
        }
    }

    function Install-PwshSpectreDependency {
        <#
        .SYNOPSIS
            Installs PwshSpectreConsole for TUI-based shortcut tools.
        .DESCRIPTION
            Several shortcut tools use PwshSpectreConsole for their terminal UI.
            Cannot delegate to individual tools because install.ps1 must run
            under PS 5.1 while tool scripts require PS 7.4.
        #>

        # Ensure NuGet provider is available
        if (-not (Get-PackageProvider -Name NuGet -ListAvailable -ErrorAction SilentlyContinue)) {
            Write-Status "Installing NuGet package provider..."
            Install-PackageProvider -Name NuGet -MinimumVersion 2.8.5.201 -Force -Scope CurrentUser
        }

        # PwshSpectreConsole v2 (TUI primitives for shortcut tools)
        if (Get-InstalledModule -Name PwshSpectreConsole -MinimumVersion 2.0 -ErrorAction SilentlyContinue) {
            Write-Status "PwshSpectreConsole is already installed"
        }
        else {
            Write-Status "Installing PwshSpectreConsole..."
            Install-Module -Name PwshSpectreConsole -Repository PSGallery -Scope CurrentUser -Force -MinimumVersion 2.0 -SkipPublisherCheck
            Write-Success "PwshSpectreConsole installed"
        }
    }

    #endregion

    #region Main Execution (guarded - not triggered by dot-sourcing)

    if ($MyInvocation.InvocationName -ne '.') {
        Set-StrictMode -Version Latest

        # Admin guard
        if (-not $SkipAdminCheck -and (Test-AdminPrivilege)) {
            Write-Host "ERROR: This script should not be run with administrator privileges. Please run it from a normal PowerShell console." -ForegroundColor Red
            exit 1
        }

        $shortcutsDir = $script:repoRoot

        try {
            Invoke-Install -ShortcutsDir $shortcutsDir
            Write-Output "Installation/Update of Shortcuts was successful."
        }
        finally {
            if (-not (Test-RunningInCIorTestEnvironment)) {
                Read-Host -Prompt "Press Enter to continue ..."
            }
        }
    }

    #endregion
}
