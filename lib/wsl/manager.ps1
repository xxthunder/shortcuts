<#
.DESCRIPTION
    WSL Manager orchestration — CLI entry point and TUI.
    This file is dot-sourced by wsl-manager.ps1 and sources commands.ps1 for action functions.
#>

# Suppress PSAvoidUsingWriteHost - Write-Host is required for colored interactive console output
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '', Justification = 'Interactive tool requires colored console output')]
param()

# Source dependencies
. "$PSScriptRoot\commands.ps1"


. "$PSScriptRoot\spectre.ps1"

<#
@need impl: Get-WslManagerPanel
:id: IMPL_WSL_GET_WSLMANAGERPANEL
:implements: REQ_WSL_MENU
@endneed
#>
function Get-WslManagerPanel {
    <#
    .SYNOPSIS
        Builds the WSL Manager panel with the distro table inside.

    .DESCRIPTION
        Wraps the distribution table content in a Spectre.Console panel with a dark blue
        rounded border and "WSL Manager" as the header text.

    .PARAMETER DistroContent
        A Spectre renderable or markup string for the distribution table.

    .OUTPUTS
        A Spectre renderable panel. Write it with Out-SpectreHost, not by emitting it to the
        pipeline: see Start-InteractiveMode.

    .EXAMPLE
        $table = Show-WslDistroTable -Distros $distros
        Get-WslManagerPanel -DistroContent $table | Out-SpectreHost
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        $DistroContent
    )

    $DistroContent |
        Format-SpectrePanel -Header "[bold deepskyblue1]WSL Manager[/]" -Border Rounded -Color DarkBlue -Expand
}

<#
@need impl: Show-WslMenu
:id: IMPL_WSL_SHOW_WSLMENU
:implements: REQ_WSL_MENU
@endneed
#>
function Show-WslMenu {
    <#
    .SYNOPSIS
        Displays the main menu using Read-SpectreSelection and returns the selected command.
    .OUTPUTS
        The command string (e.g. "install", "remove") or $null if the user cancels (Ctrl+C).
    #>
    [CmdletBinding()]
    param()

    # Menu choices: label -> command mapping
    # Labels: sentence case; "Start"/"Stop" rather than "Open terminal"/"Terminate" so the
    # two do not collide when the user types "term" into the search.
    # Order: distribution lifecycle first, then setup, then WSL-wide, then the menu's own
    # "Refresh list" right before Quit. The Commands Reference in docs/wsl-manager.md
    # follows the same order with the same headings.
    $menuChoices = [ordered]@{
        "Start distribution"                = "shell"
        "Stop distribution"                 = "terminate"
        "Install new distribution"          = "install"
        "Clone distribution"                = "clone"
        "Update distribution"               = "update"
        "Compact distribution"              = "compact"
        "Remove distribution"               = "remove"
        "Setup user account"                = "setup-user"
        "Setup dev stack (Ansible)"         = "setup-dev-stack"
        "Sync SSH config"                   = "sync-ssh-config"
        "Setup CA certificates (corporate)" = "setup-ca"
        "Setup proxy (corporate)"           = "setup-proxy"
        "Update WSL"                        = "update-wsl"
        "Shutdown WSL"                      = "shutdown"
        "Configure .wslconfig defaults"     = "configure-wsl"
        "Refresh list"                      = "refresh"
        "Quit"                              = "quit"
    }

    # Page size equals the entry count so the whole menu, Quit included, is visible without scrolling
    $selection = Read-SpectreSelection -Message "Select command" -Choices $menuChoices.Keys -PageSize $menuChoices.Count -EnableSearch

    if ($null -eq $selection) {
        return $null
    }

    return $menuChoices[$selection]
}

<#
@need impl: Start-InteractiveMode
:id: IMPL_WSL_START_INTERACTIVEMODE
:implements: REQ_WSL_NO_PROMPT, REQ_WSL_MENU, REQ_WSL_TABLE, REQ_WSL_MENU_LOOP
@endneed
#>
function Start-InteractiveMode {
    <#
    .SYNOPSIS
        Displays the TUI and handles user input.
    .OUTPUTS
        Returns $true if the menu completed successfully, $false if skipped.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param()

    if (Test-RunningInCIorTestEnvironment) {
        Write-WarningMsg "Interactive mode is not available in CI environment."
        Write-WarningMsg "Use command-line arguments instead: .\wsl-manager.ps1 list"
        return $false
    }

    $continue = $true
    while ($continue) {
        Clear-Host

        # Fetch current distributions once per loop iteration.
        # The fetched list is passed to action functions so they use consistent numbering
        # and do not re-fetch or reprint the table.
        $menuDistros = $null
        try {
            $menuDistros = @(Get-WslDistroList -Detailed)
        }
        catch {
            Write-ErrorMsg "$_"
        }

        # Build single panel: branding header + distro table
        $distroContent = if ($null -ne $menuDistros) {
            Show-WslDistroTable -Distros $menuDistros
        }
        else {
            "[yellow]Could not load distributions.[/]"
        }
        # Out-SpectreHost renders at the live console width. Emitting the renderable to the
        # pipeline instead would hand it to PowerShell's formatting engine, which opens one
        # format group for the whole script and keeps the console width it saw at the first
        # draw, so every redraw after a widening would wrap at the old width (SC-058).
        Get-WslManagerPanel -DistroContent $distroContent | Out-SpectreHost

        $command = Show-WslMenu

        if ($null -eq $command -or $command -eq "quit") {
            $continue = $false
        }
        else {
            if ($PSCmdlet.ShouldProcess($command, "Execute WSL command")) {
                $script:WslSkipContinuePause = $false
                try {
                    Invoke-WslCommand -Command $command -Distros $menuDistros
                }
                catch {
                    Write-ErrorMsg "$_"
                }
                # No pause when the user backed out of a distro picker: there is no output to read
                if (-not $script:WslSkipContinuePause) {
                    Read-Host -Prompt "Press Enter to continue"
                }
            }
        }
    }

    return $true
}

<#
@need impl: Invoke-WslManager
:id: IMPL_WSL_INVOKE_WSLMANAGER
:implements: REQ_WSL_DRIVE_PATH, REQ_WSL_WSL2, REQ_WSL_CLI_COMMAND, REQ_WSL_MENU
@endneed
#>
function Invoke-WslManager {
    <#
    .SYNOPSIS
        Main entry point for WSL Manager.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingPlainTextForPassword', 'Password', Justification = 'Passed through to Invoke-WslCommand for non-interactive WSL user creation.')]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingUsernameAndPasswordParams', '', Justification = 'Username and Password are passed through to Invoke-WslCommand for non-interactive WSL user creation.')]
    [CmdletBinding()]
    param(
        [Parameter(Position = 0)]
        [ValidateSet("list", "install", "shell", "clone", "remove", "update", "compact", "setup-user", "setup-proxy", "setup-ca", "setup-dev-stack", "sync-ssh-config", "repair-interop", "terminate", "shutdown", "update-wsl", "configure-wsl", "")]
        [string]$Command = "",

        [Parameter(Position = 1)]
        [string]$Name = "",

        [Parameter(Position = 2)]
        [string]$TargetName = "",

        [string]$Username = "",
        [string]$Password = "",
        [string[]]$Url = @(),
        [string]$Subject = "",
        [switch]$Remove,
        [ValidateSet("podman", "docker")]
        [string]$Runtime = "podman",
        [switch]$ClaudeCode,
        [string]$VarsFile = ""
    )

    Assert-WslDrivePath -Path $PSScriptRoot
    Assert-Wsl2Installed

    if ([string]::IsNullOrWhiteSpace($Command)) {
        Start-InteractiveMode
        return
    }

    Invoke-WslCommand -Command $Command -Name $Name -TargetName $TargetName -Username $Username -Password $Password -Url $Url -Subject $Subject -Remove:$Remove -Runtime $Runtime -ClaudeCode:$ClaudeCode -VarsFile $VarsFile
}
