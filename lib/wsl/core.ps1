<#
.DESCRIPTION
    Core WSL utility functions for checking WSL installation status, listing distributions,
    querying distribution state, detecting distribution types and versions.
#>

# Source dependencies
. "$PSScriptRoot\..\utils\utils.ps1"

<#
@need impl: Test-WslInstalled
:id: IMPL_WSL_TEST_WSLINSTALLED
:implements: REQ_WSL_WSL2
@endneed
#>
function Test-WslInstalled {
    <#
    .SYNOPSIS
        Checks if WSL (Windows Subsystem for Linux) is installed.

    .DESCRIPTION
        Tests whether the wsl.exe command is available on the system,
        indicating that WSL is installed.

    .OUTPUTS
        System.Boolean
        Returns $true if WSL is installed, $false otherwise.

    .EXAMPLE
        if (Test-WslInstalled) {
            Write-Host "WSL is available"
        }
    #>
    try {
        $wslCommand = Get-Command -Name "wsl" -ErrorAction SilentlyContinue
        return $null -ne $wslCommand
    }
    catch {
        return $false
    }
}

<#
@need impl: Assert-Wsl2Installed
:id: IMPL_WSL_ASSERT_WSL2INSTALLED
:implements: REQ_WSL_WSL2
@endneed
#>
function Assert-Wsl2Installed {
    <#
    .SYNOPSIS
        Throws if WSL 2 is not installed. Entry-point guard for Invoke-WslManager.
    .DESCRIPTION
        Validates that WSL is installed (wsl.exe exists) and that it is WSL 2
        (wsl --version succeeds). On legacy WSL 1 systems, wsl --version is not
        available. Intended to be called once at the Invoke-WslManager entry point.
    #>
    if (-not (Test-WslInstalled)) {
        throw "WSL is not installed. Please install WSL first."
    }

    # wsl --version only exists in WSL 2 (store app). On WSL 1 it fails.
    $null = wsl --version 2>&1
    if ($LASTEXITCODE -ne 0) {
        throw "WSL 2 is required but only WSL 1 was detected. Please upgrade: wsl-manager update-wsl"
    }
}

function Get-WslPlatformVersion {
    <#
    .SYNOPSIS
        Returns the version of WSL itself, e.g. 2.7.14.0, or $null if it cannot be read.
    .DESCRIPTION
        Reads the first line of 'wsl.exe --version'. Windows localises its label
        ("WSL version", "WSL-Version"), so the function takes the first version number
        on that line instead of matching the label. wsl.exe writes UTF-16, so null
        characters are removed first (SC-064).
    .OUTPUTS
        System.String
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param()

    $output = wsl.exe --version 2>&1
    if ($LASTEXITCODE -ne 0) {
        return $null
    }

    $firstLine = @($output |
            ForEach-Object { "$_" -replace '\x00', '' -replace '\r', '' -split "`n" } |
            Where-Object { -not [string]::IsNullOrWhiteSpace($_) }) | Select-Object -First 1
    if ($firstLine -match '\d+(\.\d+){1,3}') {
        return $Matches[0]
    }
    return $null
}

function Format-WslPlatformVersion {
    <#
    .SYNOPSIS
        Labels a WSL version for display, e.g. "WSL 3.0.1.0", or "WSL (version unknown)".
    .DESCRIPTION
        Takes the result of Get-WslPlatformVersion, so callers that also need the raw
        version read it once. The version of WSL itself is not the architecture of a
        distribution (1 or 2), which is why the label always carries the full number (SC-068).
    .PARAMETER Version
        The version from Get-WslPlatformVersion; $null or empty when it could not be read.
    .OUTPUTS
        System.String
    .EXAMPLE
        Format-WslPlatformVersion -Version (Get-WslPlatformVersion)
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [AllowNull()]
        [AllowEmptyString()]
        [string]$Version
    )

    if ($Version) {
        return "WSL $Version"
    }
    return "WSL (version unknown)"
}

<#
@need impl: Get-WslDistroList
:id: IMPL_WSL_GET_WSLDISTROLIST
:implements: REQ_WSL_TABLE
@endneed
#>
function Get-WslDistroList {
    <#
    .SYNOPSIS
        Gets a list of installed WSL distributions.

    .DESCRIPTION
        Returns an array of names of all WSL distributions installed on the system.
        When -Detailed is specified, returns structured objects with Name, State, Version, and IsDefault fields.
        Requires WSL to be installed.

    .PARAMETER Detailed
        When specified, returns PSCustomObject array with detailed information (Name, State, Version, IsDefault)
        instead of just distribution names. Uses wsl --list --verbose output.

    .OUTPUTS
        System.String[]
        An array of distribution names, or an empty array if none are installed.

        PSCustomObject[] (when -Detailed specified)
        Array of objects with Name, State, Version, IsDefault properties.

    .EXAMPLE
        $distros = Get-WslDistroList
        $distros | ForEach-Object { Write-Host "Found: $_" }

    .EXAMPLE
        $distros = Get-WslDistroList -Detailed
        $distros | Where-Object { $_.State -eq 'Running' } | ForEach-Object { Write-Host "$($_.Name) is running" }

    .EXAMPLE
        # Find all WSL2 distributions
        Get-WslDistroList -Detailed | Where-Object { $_.Version -eq 2 }

    .EXAMPLE
        # Get the default distribution
        Get-WslDistroList -Detailed | Where-Object { $_.IsDefault }
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $false)]
        [switch]$Detailed
    )

    if ($Detailed) {
        # Get verbose output with state and version information
        $output = wsl.exe --list --verbose 2>&1
        $lines = $output -split "`n"
        $results = @()

        foreach ($line in $lines) {
            # Clean up line: remove null chars (UTF-16), carriage returns, trim whitespace
            $cleanLine = $line -replace '\x00', '' -replace '\r', ''
            $cleanLine = $cleanLine.Trim()

            # Skip empty lines
            if ([string]::IsNullOrWhiteSpace($cleanLine)) {
                continue
            }

            # Skip header lines (contain NAME, STATE, VERSION, NOM, ÉTAT, STATUS keywords)
            if ($cleanLine -match '\bNAME\b|\bSTATE\b|\bVERSION\b|\bNOM\b|\bÉTAT\b|\bSTATUS\b') {
                continue
            }

            # Check for default marker (asterisk at start)
            $isDefault = $cleanLine.StartsWith('*')

            # Remove leading asterisk if present
            $workingLine = $cleanLine -replace '^\*\s*', ''
            $workingLine = $workingLine.Trim()

            # Split by whitespace into fields
            $fields = $workingLine -split '\s+' | Where-Object { -not [string]::IsNullOrWhiteSpace($_) }

            # We expect at least 3 fields: Name, State, Version
            if ($fields.Count -lt 3) {
                continue
            }

            # Handle multi-word state values (e.g., "Wird ausgeführt", "En cours d'exécution")
            # Version is always the last field, Name is the first, State is everything in between
            $name = $fields[0]
            $versionString = $fields[-1]

            # Validate that the version field is actually a number
            # If not, this line is not a valid distribution entry (e.g., informational message)
            $version = 0
            if (-not [int]::TryParse($versionString, [ref]$version)) {
                # Skip lines that don't have a valid numeric version field
                continue
            }

            $stateValue = ($fields[1..($fields.Count - 2)]) -join ' '

            # Normalize state to Running/Stopped
            $runningPatterns = @('Running', 'Wird', 'ausgeführt', 'cours', 'exécution', 'Ausführen')
            $isRunning = $false
            foreach ($pattern in $runningPatterns) {
                if ($stateValue -match $pattern) {
                    $isRunning = $true
                    break
                }
            }

            $state = if ($isRunning) { 'Running' } else { 'Stopped' }

            $results += [PSCustomObject]@{
                Name      = $name
                State     = $state
                Version   = $version
                IsDefault = $isDefault
            }
        }

        # Always return an array (even if empty)
        return @($results)
    }
    else {
        # Original behavior: return string array of names
        $distros = wsl.exe --list --quiet | ForEach-Object {
            # Clean up WSL output: remove null chars (UTF-16), carriage returns, and trim whitespace
            $_.Trim() -replace '\x00', '' -replace '\r', ''
        } | Where-Object { $_ -ne "" }

        if ($null -eq $distros) {
            return @()
        }

        return $distros
    }
}

function Get-WslDistroState {
    <#
    .SYNOPSIS
        Gets the current running state of a WSL distribution.

    .DESCRIPTION
        Queries wsl.exe --list --verbose to determine if a distribution is Running or Stopped.
        Handles localized output using pattern matching for different languages.

    .PARAMETER DistroName
        The name of the WSL distribution to check.

    .OUTPUTS
        System.String
        Returns 'Running' or 'Stopped'

    .EXAMPLE
        $state = Get-WslDistroState -DistroName "Debian"
        if ($state -eq 'Running') {
            Write-Host "Debian is currently running"
        }

    .EXAMPLE
        Get-WslDistroState -DistroName "Ubuntu-22.04"
        Returns: 'Running' or 'Stopped'

    .NOTES
        Supports localized WSL output (English, German, French, etc.) using pattern matching.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$DistroName
    )

    # Validate distribution exists
    Assert-WslDistroExists -DistroName $DistroName

    # Get verbose list output - call wsl.exe directly to capture output
    # (Invoke-CommandLine doesn't return captured output)
    # Refactored to use Get-WslDistroList -Detailed for centralization (Work Item #5)

    $distros = Get-WslDistroList -Detailed
    $distro = $distros | Where-Object { $_.Name -eq $DistroName }

    if (-not $distro) {
        # Double check if it exists but wasn't parsed correctly (should not happen with new parser)
        # Or if Get-WslDistroList (simple) found it but -Detailed didn't (state issue)
        throw "Unable to determine state for distribution '$DistroName'."
    }

    return $distro.State
}

function Test-WslDistroExists {
    <#
    .SYNOPSIS
        Tests if a WSL distribution exists.

    .DESCRIPTION
        Checks if the specified WSL distribution is installed on the system.
        This is a convenience wrapper around Get-WslDistroList.

    .PARAMETER DistroName
        The name of the WSL distribution to check.

    .OUTPUTS
        System.Boolean
        Returns $true if the distribution exists, $false otherwise.

    .EXAMPLE
        if (Test-WslDistroExists -DistroName "Debian") {
            Write-Host "Debian is installed"
        }

    .EXAMPLE
        Test-WslDistroExists -DistroName "Ubuntu-22.04"
        Returns: $true or $false
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Exists is a singular verb form, not a plural noun')]
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$DistroName
    )

    $DistroName = $DistroName.Trim()
    $distros = Get-WslDistroList
    return $DistroName -in $distros
}

function Assert-WslDistroExists {
    <#
    .SYNOPSIS
        Throws if the specified WSL distribution does not exist.
    .DESCRIPTION
        Guard function that validates a WSL distribution exists. Calls Get-WslDistroList
        directly (not Test-WslDistroExists) because it needs the list for the error message.
        Trims the distribution name internally.
    .PARAMETER DistroName
        The name of the WSL distribution to validate.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Exists is a singular verb form, not a plural noun')]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$DistroName
    )

    $distros = Get-WslDistroList
    $DistroName = $DistroName.Trim()
    if ($DistroName -notin $distros) {
        $installed = $distros -join ", "
        throw "Distribution '$DistroName' does not exist. Installed distributions: $installed"
    }
}

function Assert-WslDistroNotExists {
    <#
    .SYNOPSIS
        Throws if the specified WSL distribution already exists.
    .DESCRIPTION
        Guard function that validates a WSL distribution does not exist.
        Uses Test-WslDistroExists which handles .Trim() internally.
    .PARAMETER DistroName
        The name of the WSL distribution to validate.
    #>
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Exists is a singular verb form, not a plural noun')]
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$DistroName
    )

    if (Test-WslDistroExists -DistroName $DistroName) {
        throw "Distribution '$($DistroName.Trim())' already exists."
    }
}

function Test-WslDistroRunning {
    <#
    .SYNOPSIS
        Tests if a WSL distribution is currently running.

    .DESCRIPTION
        Checks if the specified WSL distribution is in a Running state.
        This is a convenience wrapper around Get-WslDistroState.

    .PARAMETER DistroName
        The name of the WSL distribution to check.

    .OUTPUTS
        System.Boolean
        Returns $true if the distribution is running, $false if stopped.

    .EXAMPLE
        if (Test-WslDistroRunning -DistroName "Debian") {
            Write-Host "Debian is running, will terminate before clone"
        }

    .EXAMPLE
        Test-WslDistroRunning -DistroName "Ubuntu-22.04"
        Returns: $true or $false
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$DistroName
    )

    # Validate distribution exists
    Assert-WslDistroExists -DistroName $DistroName

    $state = Get-WslDistroState -DistroName $DistroName
    return $state -eq 'Running'
}

function Get-WslDistroType {
    <#
    .SYNOPSIS
        Detects the type of a WSL distribution.

    .DESCRIPTION
        Reads /etc/os-release to determine the distribution family (Debian, Ubuntu, Arch, RHEL, etc.).
        Returns a normalized distribution type string.

    .PARAMETER DistroName
        The name of the WSL distribution to detect.

    .OUTPUTS
        System.String
        Returns one of: "debian", "ubuntu", "arch", "rhel", or "unknown"

    .EXAMPLE
        $type = Get-WslDistroType -DistroName "Debian"
        if ($type -in @("debian", "ubuntu")) {
            Write-Host "This is a Debian-based distribution"
        }

    .EXAMPLE
        Get-WslDistroType -DistroName "Ubuntu-22.04"
        Returns: "ubuntu"
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$DistroName
    )

    # Validate distribution exists
    Assert-WslDistroExists -DistroName $DistroName

    # Warm up the distro (ensure it's started and file system is accessible)
    # This is especially important for freshly imported/cloned distributions
    Invoke-WslDistroCommand -DistroName $DistroName -Command "echo warmup" -PrintCommand $false -StopAtError $false -Silent $true

    # Read ID field from /etc/os-release using simpler command without complex quoting
    $command = 'cat /etc/os-release | grep ^ID= | head -1 | cut -d= -f2'
    $result = Invoke-WslDistroCommand -DistroName $DistroName -Command $command -PrintCommand $false -StopAtError $false -PassThru

    # Clean up output (trim whitespace, remove quotes, convert to lowercase)
    if ([string]::IsNullOrWhiteSpace($result)) {
        $distroId = "unknown"
    }
    else {
        $distroId = $result.Trim().Trim('"').ToLower()
    }

    # Map distribution ID to family
    $distroType = switch -Regex ($distroId) {
        "^debian$" { "debian" }
        "^ubuntu$" { "ubuntu" }
        "^arch.*" { "arch" }
        "^(rhel|centos|fedora)$" { "rhel" }
        default { "unknown" }
    }

    return $distroType
}

function Get-WslDistroImagePath {
    <#
    .SYNOPSIS
        Returns the path of the disk image (VHDX) of a WSL distribution.

    .DESCRIPTION
        Reads the Lxss registry key of the current user, picks the subkey whose DistributionName
        equals the given name, and joins its BasePath and VhdFileName (ext4.vhdx when missing).
        A leading "\\?\" prefix of BasePath is removed.

    .PARAMETER DistroName
        The name of the WSL distribution.

    .OUTPUTS
        System.String
        The full path of the disk image.

    .EXAMPLE
        Get-WslDistroImagePath -DistroName "Debian"
        Returns: "C:\wsl\Debian\ext4.vhdx"
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$DistroName
    )

    $lxssKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Lxss'
    foreach ($subKey in @(Get-ChildItem -Path $lxssKey)) {
        $props = Get-ItemProperty -Path $subKey.PSPath
        if ($props.DistributionName -eq $DistroName) {
            $basePath = $props.BasePath -replace '^\\\\\?\\', ''
            $vhdFile = if ($props.PSObject.Properties['VhdFileName'] -and $props.VhdFileName) { $props.VhdFileName } else { 'ext4.vhdx' }
            $imagePath = Join-Path $basePath $vhdFile
            if (Test-Path -LiteralPath $imagePath) {
                return $imagePath
            }
            break
        }
    }

    throw "Disk image of distribution '$DistroName' not found."
}

function Get-FileAllocatedSize {
    <#
    .SYNOPSIS
        Returns the bytes a file takes on the drive.

    .DESCRIPTION
        Calls the Win32 function GetCompressedFileSizeW, which counts only the allocated clusters
        of a sparse file.

    .PARAMETER Path
        The path of the file.

    .OUTPUTS
        System.Int64
        The allocated size in bytes.

    .EXAMPLE
        Get-FileAllocatedSize -Path "C:\wsl\Debian\ext4.vhdx"
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$Path
    )

    if (-not ('ShortcutsNative.FileSize' -as [type])) {
        Add-Type -Namespace ShortcutsNative -Name FileSize -MemberDefinition @'
[DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
public static extern uint GetCompressedFileSizeW(string lpFileName, out uint lpFileSizeHigh);
'@
    }

    $high = [uint32]0
    $low = [ShortcutsNative.FileSize]::GetCompressedFileSizeW($Path, [ref]$high)
    if ($low -eq [uint32]::MaxValue) {
        $lastError = [System.Runtime.InteropServices.Marshal]::GetLastWin32Error()
        if ($lastError -ne 0) {
            throw "Cannot read the size of '$Path'."
        }
    }

    return ([long]$high -shl 32) -bor [long]$low
}

function Get-WslDistroImageSize {
    <#
    .SYNOPSIS
        Returns the allocated size of the disk image of a WSL distribution.

    .PARAMETER DistroName
        The name of the WSL distribution.

    .OUTPUTS
        System.Int64
        The allocated size in bytes.

    .EXAMPLE
        Get-WslDistroImageSize -DistroName "Debian"
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$DistroName
    )

    return Get-FileAllocatedSize -Path (Get-WslDistroImagePath -DistroName $DistroName)
}

function Test-Wsl2Version {
    <#
    .SYNOPSIS
        Checks if a WSL distribution is using WSL2 (not WSL1).

    .DESCRIPTION
        Validates that a WSL distribution is running on WSL2 by parsing the
        output of 'wsl.exe --list --verbose' and checking the VERSION column. Returns $true
        for WSL2 distributions, $false for WSL1 distributions.

    .PARAMETER DistroName
        The name of the WSL distribution to check.

    .OUTPUTS
        System.Boolean
        Returns $true if the distribution is WSL2, $false if WSL1.

    .EXAMPLE
        if (Test-Wsl2Version -DistroName "Debian") {
            Write-Host "Distribution is WSL2"
        } else {
            Write-Host "Distribution is WSL1 - upgrade with: wsl.exe --set-version Debian 2"
        }

    .NOTES
        Docker requires WSL2. Distributions can be upgraded from WSL1 to WSL2 using:
        wsl.exe --set-version <DistroName> 2
    #>
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$DistroName
    )

    # Validate distribution exists
    Assert-WslDistroExists -DistroName $DistroName

    # Get WSL version list - Refactored to use Get-WslDistroList -Detailed
    $distros = Get-WslDistroList -Detailed
    $distro = $distros | Where-Object { $_.Name -eq $DistroName }

    if (-not $distro) {
        # Distribution not found in output (shouldn't happen since we validated existence)
        return $false
    }

    return $distro.Version -eq 2
}

function Test-WslSystemd {
    <#
    .SYNOPSIS
        Checks if systemd is available and running in a WSL distribution.

    .DESCRIPTION
        Tests whether systemd is operational in a WSL distribution by attempting
        to run 'systemctl --version'. Returns $true if systemd is running,
        $false if systemd is not available, not installed, or not enabled in wsl.conf.

    .PARAMETER DistroName
        The name of the WSL distribution to check.

    .OUTPUTS
        System.Boolean
        Returns $true if systemd is operational, $false otherwise.

    .EXAMPLE
        if (Test-WslSystemd -DistroName "Debian") {
            Write-Host "Systemd is available"
        } else {
            Write-Host "Systemd is not available - enable it in /etc/wsl.conf"
        }

    .NOTES
        Systemd must be enabled in /etc/wsl.conf with:
        [boot]
        systemd=true

        The distribution must be restarted after enabling systemd.
    #>
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$DistroName
    )

    # Validate distribution exists
    Assert-WslDistroExists -DistroName $DistroName

    # Try to run systemctl --version
    try {
        $output = Invoke-WslDistroCommand -DistroName $DistroName -Command "systemctl --version" -StopAtError $false -PrintCommand $false -PassThru

        # If command succeeded and returned output, systemd is available
        if (-not [string]::IsNullOrWhiteSpace($output)) {
            return $true
        }
        else {
            return $false
        }
    }
    catch {
        # systemctl not found or systemd not running
        return $false
    }
}

function Stop-WslDistro {
    <#
    .SYNOPSIS
        Terminates a running WSL distribution.

    .DESCRIPTION
        Stops a running WSL distribution using wsl.exe --terminate.
        If the distribution is already stopped, displays an informational message.
        Supports ShouldProcess for -WhatIf and -Confirm parameters.

    .PARAMETER Name
        The name of the WSL distribution to terminate.

    .EXAMPLE
        Stop-WslDistro -Name "Debian"
        Terminates the Debian distribution after confirmation.

    .EXAMPLE
        Stop-WslDistro -Name "Ubuntu-22.04" -Confirm:$false
        Terminates Ubuntu 22.04 without prompting for confirmation.

    .EXAMPLE
        Stop-WslDistro -Name "Debian" -WhatIf
        Shows what would happen without actually terminating.

    .NOTES
        This function is safe to call on already-stopped distributions.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$Name
    )

    # Validate distribution exists
    Assert-WslDistroExists -DistroName $Name

    # Trim name for use in commands below
    $Name = $Name.Trim()

    # Check if distribution is running
    $isRunning = Test-WslDistroRunning -DistroName $Name

    if (-not $isRunning) {
        Write-Information "Distribution '$Name' is not running."
        return
    }

    # Terminate the distribution
    if ($PSCmdlet.ShouldProcess($Name, "Terminate WSL distribution")) {
        Invoke-CommandLine -CommandLine "wsl.exe --terminate $Name" -StopAtError $true -PrintCommand $false

        # Verify termination (wsl.exe --terminate can be asynchronous)
        $maxRetries = 3
        $baseDelay = 2  # base delay in seconds
        for ($i = 1; $i -le $maxRetries; $i++) {
            $delay = $baseDelay * $i
            if (-not (Test-WslDistroRunning -DistroName $Name)) {
                Write-Information "✓ Successfully terminated distribution '$Name'"
                return
            }
            Write-Information "Distribution '$Name' still running, waiting ${delay}s... (attempt $i/$maxRetries)"
            Start-Sleep -Seconds $delay
        }
        throw "Failed to terminate distribution '$Name' after $maxRetries attempts."
    }
}
