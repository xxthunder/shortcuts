<#
.DESCRIPTION
    WSL command execution functions for running commands inside distributions.
#>

# Source dependencies
. "$PSScriptRoot\..\utils\utils.ps1"

<#
@need impl: Invoke-WslDistroCommand
:id: IMPL_WSL_INVOKE_WSLDISTROCOMMAND
:implements: REQ_WSL_DISTRO_COMMAND
@endneed
#>
function Invoke-WslDistroCommand {
    <#
    .SYNOPSIS
        Executes a command inside a WSL distribution.

    .DESCRIPTION
        Runs a command within a specified WSL distribution using bash.
        Provides consistent error handling. By default, output flows to the console
        in real-time. Use -PassThru to capture and return the output as a string.

    .PARAMETER DistroName
        The name of the WSL distribution in which to execute the command.

    .PARAMETER Command
        The command to execute inside the distribution.

    .PARAMETER StopAtError
        If $true (default), throws an error when the command fails (non-zero exit code).
        If $false, continues execution.

    .PARAMETER PrintCommand
        If $true (default), prints the command being executed.
        If $false, executes silently without printing the command.

    .PARAMETER Silent
        If $true, suppresses command output display.
        If $false (default), displays output in real-time.

    .PARAMETER PassThru
        If specified, captures and returns the command output as a string.
        If not specified (default), output flows to console in real-time.

    .OUTPUTS
        System.String (only when -PassThru is specified)
        Returns the command output as a joined string when -PassThru is used.

    .EXAMPLE
        Invoke-WslDistroCommand -DistroName "Debian" -Command "apt update"
        Executes "apt update" with real-time console output.

    .EXAMPLE
        Invoke-WslDistroCommand -DistroName "Ubuntu" -Command "apt update" -PrintCommand $false
        Updates package lists without printing the command, output flows to console.

    .EXAMPLE
        $output = Invoke-WslDistroCommand -DistroName "Debian" -Command 'grep "^ID=" /etc/os-release' -PassThru
        Captures the output of a command for further processing.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$DistroName,

        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$Command,

        [Parameter(Mandatory = $false)]
        [bool]$StopAtError = $true,

        [Parameter(Mandatory = $false)]
        [bool]$PrintCommand = $true,

        [Parameter(Mandatory = $false)]
        [bool]$Silent = $false,

        [Parameter(Mandatory = $false)]
        [switch]$PassThru
    )

    # Validate distribution exists
    Assert-WslDistroExists -DistroName $DistroName

    # Escape double quotes for bash and dollar signs for PowerShell
    # We use double quotes around the command to allow bash variable expansion (e.g., $ID from /etc/os-release)
    # But we need to escape $ for PowerShell so it doesn't try to expand bash variables
    $escapedCommand = $Command.Replace('"', '\"').Replace('$', '`$')

    # Build the WSL command using expandable string with backtick-escaped command
    # The backticks in $escapedCommand will protect bash variables from PowerShell expansion
    $wslCommand = "wsl.exe --distribution $DistroName --exec bash -c `"$escapedCommand`""

    # Execute the command - capture output only if -PassThru is specified
    if ($PassThru) {
        $capturedOutput = Invoke-CommandLine -CommandLine $wslCommand -StopAtError $StopAtError -PrintCommand $PrintCommand -Silent $Silent

        # Return captured output as a joined string
        if ($capturedOutput) {
            return ($capturedOutput -join "`n")
        }
    }
    else {
        # Let output flow to console in real-time, don't return it
        Invoke-CommandLine -CommandLine $wslCommand -StopAtError $StopAtError -PrintCommand $PrintCommand -Silent $Silent
    }
}

<#
@need impl: Assert-WslDrivePath
:id: IMPL_WSL_ASSERT_WSLDRIVEPATH
:implements: REQ_WSL_DRIVE_PATH
@endneed
#>
function Assert-WslDrivePath {
    <#
    .SYNOPSIS
        Throws unless a path starts with a Windows drive letter.

    .DESCRIPTION
        wsl-manager converts only drive-letter paths (C:\...) to WSL mount paths. A UNC path
        such as \\wsl.localhost\... cannot be converted, so every script command fails.

    .PARAMETER Path
        The path to check.

    .EXAMPLE
        Assert-WslDrivePath -Path $PSScriptRoot
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$Path
    )

    if ($Path -notmatch '^[A-Za-z]:\\') {
        throw "wsl-manager must run from a Windows drive such as C:\, not from '$Path'. Copy the repository to a Windows drive and run it from there."
    }
}

function ConvertTo-WslMountPath {
    <#
    .SYNOPSIS
        Converts a Windows drive-letter path to a WSL mount path.

    .DESCRIPTION
        Resolves the path against the current folder, throws unless the result starts with a
        Windows drive letter, and returns the path as /mnt/<drive>/... with forward slashes.

    .PARAMETER Path
        A Windows path, absolute or relative to the current folder.

    .OUTPUTS
        System.String
        The WSL mount path.

    .EXAMPLE
        ConvertTo-WslMountPath -Path 'C:\Users\me\vars.yml'
        Returns /mnt/c/Users/me/vars.yml.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$Path
    )

    $fullPath = [System.IO.Path]::GetFullPath($Path, (Get-Location).ProviderPath)
    Assert-WslDrivePath -Path $fullPath

    return '/mnt/' + $fullPath.Substring(0, 1).ToLower() + $fullPath.Substring(2).Replace('\', '/')
}

function Invoke-WslDistroScript {
    <#
    .SYNOPSIS
        Executes a bash script file inside a WSL distribution.

    .DESCRIPTION
        Converts Windows script paths to WSL mount paths and executes the script
        via bash. Supports argument passing and exit code handling.

    .PARAMETER ScriptPath
        Windows path to the bash script (e.g., C:\path\to\script.sh)

    .PARAMETER DistroName
        Name of the WSL distribution to execute the script in

    .PARAMETER Arguments
        Optional array of arguments to pass to the script

    .PARAMETER StopAtError
        If true, throws on non-zero exit code. Default: true

    .PARAMETER PrintCommand
        If true, prints the command before execution. Default: true

    .PARAMETER ShowOutput
        Sends the script's output to the host, for a long-running script whose progress the
        user should see. Without it, the output is discarded.

    .OUTPUTS
        System.Int32
        Returns the exit code from the script execution.

    .EXAMPLE
        Invoke-WslDistroScript -ScriptPath "C:\scripts\setup.sh" -DistroName "Debian"

    .EXAMPLE
        Invoke-WslDistroScript -ScriptPath "C:\scripts\install.sh" -DistroName "Ubuntu" `
            -Arguments @("--user=developer", "--mode=production")

    .EXAMPLE
        $exitCode = Invoke-WslDistroScript -ScriptPath "C:\scripts\test.sh" -DistroName "Debian" -StopAtError $false
        if ($exitCode -ne 0) {
            Write-Host "Script failed with exit code: $exitCode"
        }
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$ScriptPath,

        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$DistroName,

        [Parameter(Mandatory = $false)]
        [string[]]$Arguments = @(),

        [Parameter(Mandatory = $false)]
        [bool]$StopAtError = $true,

        [Parameter(Mandatory = $false)]
        [bool]$PrintCommand = $true,

        [Parameter(Mandatory = $false)]
        [switch]$ShowOutput
    )

    # WSL mount paths exist only for drive-letter paths
    Assert-WslDrivePath -Path $ScriptPath

    # Validate script exists
    if (-not (Test-Path $ScriptPath)) {
        throw "Script not found: $ScriptPath"
    }

    # Validate distribution exists
    Assert-WslDistroExists -DistroName $DistroName

    # Convert Windows path to WSL mount path
    $wslPath = ConvertTo-WslMountPath -Path $ScriptPath

    # Build WSL command with arguments
    $argString = ""
    if ($Arguments.Count -gt 0) {
        $argString = " " + ($Arguments -join ' ')
    }

    # Execute via bash login shell (no need for script to be +x since we're invoking bash directly)
    # -l (login shell) causes bash to source /etc/profile and ~/.profile,
    # making proxy env vars configured by setup-proxy available to curl and other tools.
    # Note: scripts handle their own privilege escalation via sudo internally,
    # so we always run as the default (non-root) user to preserve environment
    # variables (e.g. proxy settings configured in .profile).
    $commandLine = "wsl.exe --distribution $DistroName --exec bash -l `"$wslPath`"$argString"

    # Execute; the output goes to the host or is discarded, so only the exit code is returned
    if ($ShowOutput) {
        Invoke-CommandLine -CommandLine $commandLine -StopAtError $StopAtError -PrintCommand $PrintCommand | Out-Host
    }
    else {
        Invoke-CommandLine -CommandLine $commandLine -StopAtError $StopAtError -PrintCommand $PrintCommand | Out-Null
    }

    # Return exit code
    return $LASTEXITCODE
}
