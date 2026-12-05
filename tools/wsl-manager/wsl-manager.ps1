#Requires -Version 7.4

<#
.SYNOPSIS
    WSL Manager - Manage Windows Subsystem for Linux distributions.

.DESCRIPTION
    Interactive tool for managing WSL distributions.

    Commands:
      list             List installed distributions with state and version
      install          Install a new distribution from the online catalog
      shell            Open a terminal in a distribution (new Windows Terminal tab, or a new window)
      clone            Clone (export/import) an existing distribution
      remove           Unregister and delete a distribution
      update           Update packages in a distribution
      compact          Give the disk space a distribution has freed back to Windows (shuts down WSL, sparse image, fstrim)
      setup-user       Create a user account with sudo privileges
      setup-proxy      Configure corporate proxy settings
      setup-ca         Install or remove corporate root CA certificates, found by URL or by name
      setup-dev-stack  Set up the container runtime, DevPod and optionally Claude Code with Ansible (-Runtime podman|docker, -ClaudeCode, -VarsFile <path>)
      sync-ssh-config  Copy DevPod SSH config blocks to the Windows SSH config
      repair-interop   Repair Windows interop configuration in wsl.conf
      terminate        Stop a running distribution
      shutdown         Shut down the entire WSL subsystem
      update-wsl       Update WSL itself (wsl --update) and show the version before and after
      configure-wsl    Apply default global WSL settings to %USERPROFILE%\.wslconfig (idempotent)

    When called without a command, enters an interactive menu.

.PARAMETER Command
    The command to execute: list, install, shell, clone, remove, update, compact, setup-user, setup-proxy, setup-ca, setup-dev-stack, sync-ssh-config, repair-interop, terminate, shutdown, update-wsl, configure-wsl.
    If not specified, enters interactive mode.

.PARAMETER Name
    The name of the distribution (used with install, shell, clone and the per-distribution commands).
    For install: supports any distribution available from 'wsl.exe --list --online'.
    For clone: the source distribution name to clone from.
    Examples: Debian, Ubuntu, Ubuntu-22.04, Ubuntu-24.04, kali-linux.

.PARAMETER TargetName
    The target name for the cloned distribution (used with clone command).

.EXAMPLE
    .\wsl-manager.ps1
    Starts interactive mode.

.EXAMPLE
    .\wsl-manager.ps1 list
    Lists all installed WSL distributions.

.EXAMPLE
    .\wsl-manager.ps1 install Debian
    Installs a new Debian WSL distribution.

.EXAMPLE
    .\wsl-manager.ps1 install Ubuntu-22.04
    Installs an Ubuntu 22.04 LTS distribution.

.EXAMPLE
    .\wsl-manager.ps1 shell Debian
    Opens a shell in Debian: a new Windows Terminal tab when run inside Windows Terminal, otherwise a new console window.

.PARAMETER Username
    The username to create (used with setup-user command).
    Also the distribution user to set up with the setup-dev-stack command.
    If not provided, the user is prompted interactively.

.PARAMETER Password
    The password for the new user (used with setup-user command).
    If not provided, the user is prompted interactively.

.PARAMETER Runtime
    The container runtime for setup-dev-stack: podman (default) or docker.

.PARAMETER ClaudeCode
    Also installs Claude Code (used with setup-dev-stack).

.PARAMETER VarsFile
    A YAML file with extra variables for the dev-stack role (used with setup-dev-stack).
    The file must be on a Windows drive.

.PARAMETER Url
    HTTPS URLs whose certificate chain root is installed (used with setup-ca), e.g.
    https://www.google.com,https://jira.example.corp. Behind TLS inspection the root of any
    external site is the corporate root CA. The roots are installed without a prompt.

.PARAMETER Subject
    Wildcard pattern matched against the subject of the root certificates in
    Cert:\LocalMachine\Root (used with setup-ca command), e.g. '*Contoso*'.
    The matching certificates are installed without a prompt.

.PARAMETER Remove
    Remove the root certificates that setup-ca installed (used with setup-ca command).

.EXAMPLE
    .\wsl-manager.ps1 clone Debian MyProject
    Clones the Debian distribution to a new distribution named MyProject.

.EXAMPLE
    .\wsl-manager.ps1 setup-user Ubuntu-24.04 -Username wsluser -Password wsluser
    Creates a user named 'wsluser' in the Ubuntu-24.04 distribution without interactive prompts.

.EXAMPLE
    .\wsl-manager.ps1 setup-ca Ubuntu-24.04 -Url https://www.google.com,https://jira.example.corp
    Installs the roots of the certificate chains of both sites into Ubuntu-24.04.

.EXAMPLE
    .\wsl-manager.ps1 setup-ca Ubuntu-24.04 -Subject '*Contoso*'
    Installs the corporate root certificates whose subject contains "Contoso" into Ubuntu-24.04.

.EXAMPLE
    .\wsl-manager.ps1 setup-ca Ubuntu-24.04 -Remove
    Removes the root certificates that setup-ca installed from Ubuntu-24.04.

.EXAMPLE
    .\wsl-manager.ps1 configure-wsl
    Applies default WSL global settings to %USERPROFILE%\.wslconfig (idempotent).

.EXAMPLE
    .\wsl-manager.ps1 update-wsl
    Updates WSL itself after a confirmation and shows the version before and after.

#>

[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingPlainTextForPassword', 'Password', Justification = 'Passed through to Invoke-SetupUser for non-interactive WSL user creation.')]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingUsernameAndPasswordParams', '', Justification = 'Username and Password are passed through to Invoke-SetupUser for non-interactive WSL user creation.')]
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

. "$PSScriptRoot\..\..\lib\wsl\manager.ps1"

Invoke-WslManager -Command $Command -Name $Name -TargetName $TargetName -Username $Username -Password $Password -Url $Url -Subject $Subject -Remove:$Remove -Runtime $Runtime -ClaudeCode:$ClaudeCode -VarsFile $VarsFile
