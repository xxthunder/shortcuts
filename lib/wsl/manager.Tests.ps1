<#
.DESCRIPTION
    Pester tests for manager.ps1
#>

# Stub functions mirror PwshSpectreConsole cmdlet names which use state-changing verbs
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Stub functions mirror PwshSpectreConsole cmdlet names')]
param()

BeforeAll {
    . "$PSScriptRoot\..\..\test\bin\lib\TestIsolation.ps1"
    Start-SutIsolation

    # Define stub functions for PwshSpectreConsole commands so Pester can mock them
    # without triggering module auto-import (which causes UTF-8 encoding warnings).
    # manager.ps1 skips Import-Module in test environments, so these stubs provide
    # the command names that Pester needs for Mock/Should -Invoke.
    # Note: Format-SpectreColumns and Format-SpectreRows use plural nouns to match
    # the real PwshSpectreConsole cmdlet names; renaming is not possible.
    function Read-SpectreSelection { param($Message, $Choices, $PageSize, [switch]$EnableSearch) $null = $Message, $Choices, $PageSize, $EnableSearch }
    function Read-SpectreText { param($Message, $DefaultAnswer, $Choices) $null = $Message, $DefaultAnswer, $Choices }
    function Get-SpectreEscapedText { param($Text) $Text }
    function Format-SpectrePanel { param($Header, $Border, $Color, [switch]$Expand) process { $null = $Header, $Border, $Color, $Expand; $_ } }
    function Format-SpectreTable { param($Border, $Color, $Title, [switch]$AllowMarkup, [switch]$Expand) process { $null = $Border, $Color, $Title, $AllowMarkup, $Expand; $_ } }
    function Out-SpectreHost { param([Parameter(ValueFromPipeline)]$Data) process { $null = $Data } }
    function Format-SpectreColumns {
        [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Must match PwshSpectreConsole cmdlet name')]
        param() process { $_ }
    }
    function Format-SpectreRows {
        [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseSingularNouns', '', Justification = 'Must match PwshSpectreConsole cmdlet name')]
        param() process { $_ }
    }
    function Write-SpectreFigletText { param($Text, $Alignment, $Color, [switch]$PassThru) $null = $Text, $Alignment, $Color, $PassThru }

    . "$PSScriptRoot\commands.ps1"
    . "$PSScriptRoot\manager.ps1"

    # Every drawn distribution table reads the WSL version for its title (SC-068).
    Mock Get-WslPlatformVersion { "3.0.1.0" }

    # The tests run from a \\wsl.localhost path, which Assert-WslDrivePath rejects (SC-066a).
    # The stub gives Pester the command name; the mock lets every test run from any path.
    if (-not (Get-Command Assert-WslDrivePath -ErrorAction SilentlyContinue)) {
        function Assert-WslDrivePath { param($Path) $null = $Path }
    }
    Mock Assert-WslDrivePath { }
}

AfterAll {
    Stop-SutIsolation
}

Describe "Get-WslManagerPanel" {
    BeforeEach {
        Mock Format-SpectrePanel { "mocked-panel" }
    }

    <#
    @need test: Get-WslManagerPanel.Should wrap content in an expanded panel with WSL Manager header and dark blue border
    :id: TEST_WSL_MENU_PANEL_HEADER
    :tests: REQ_WSL_MENU
    @endneed
    #>
    It "Should wrap content in an expanded panel with WSL Manager header and dark blue border" {
        Get-WslManagerPanel -DistroContent "mocked-table"

        Should -Invoke Format-SpectrePanel -Times 1 -ParameterFilter {
            $Header -like "*WSL Manager*" -and
            $Border -eq "Rounded" -and $Color -eq "DarkBlue" -and $Expand -eq $true
        }
    }
}

Describe "Show-WslMenu" {
    <#
    @need test: Show-WslMenu.Should call Read-SpectreSelection with menu choices
    :id: TEST_WSL_MENU_SEARCHABLE_CHOICES
    :tests: REQ_WSL_MENU
    @endneed
    #>
    It "Should call Read-SpectreSelection with menu choices" {
        Mock Read-SpectreSelection { "Quit" }

        Show-WslMenu

        Should -Invoke Read-SpectreSelection -Times 1 -ParameterFilter {
            $Message -eq "Select command" -and
            $Choices -contains "Install new distribution" -and
            $Choices -contains "Remove distribution" -and
            $Choices -contains "Stop distribution" -and
            $Choices -contains "Sync SSH config" -and
            -not ($Choices -contains "Terminate distribution") -and
            $Choices -contains "Setup dev stack (Ansible)" -and
            $Choices -contains "Quit" -and
            $EnableSearch -eq $true
        }
    }

    <#
    @need test: Show-WslMenu.Should return command string for selected menu option
    :id: TEST_WSL_MENU_MAPS_ENTRY_TO_COMMAND
    :tests: REQ_WSL_MENU
    @endneed
    #>
    It "Should return command string for selected menu option" {
        Mock Read-SpectreSelection { "Setup dev stack (Ansible)" }

        $result = Show-WslMenu

        $result | Should -Be "setup-dev-stack"
    }

    <#
    @need test: Show-WslMenu.Should no longer offer 'Setup Docker'
    :id: TEST_WSL_MENU_NO_SETUP_DOCKER
    :tests: REQ_WSL_MENU
    @endneed
    #>
    <#
    @need test: Show-WslMenu.Should no longer offer 'Setup Podman'
    :id: TEST_WSL_MENU_NO_SETUP_PODMAN
    :tests: REQ_WSL_MENU
    @endneed
    #>
    <#
    @need test: Show-WslMenu.Should no longer offer 'Setup DevPod'
    :id: TEST_WSL_MENU_NO_SETUP_DEVPOD
    :tests: REQ_WSL_MENU
    @endneed
    #>
    It "Should no longer offer '<Label>'" -ForEach @(
        @{ Label = "Setup Docker" }
        @{ Label = "Setup Podman" }
        @{ Label = "Setup DevPod" }
    ) {
        Mock Read-SpectreSelection { "Quit" }

        Show-WslMenu

        Should -Invoke Read-SpectreSelection -Times 1 -ParameterFilter { @($Choices) -notcontains $Label }
    }

    <#
    @need test: Show-WslMenu.Should offer exactly one 'Setup dev stack (Ansible)' entry
    :id: TEST_WSL_MENU_ONE_DEV_STACK_ENTRY
    :tests: REQ_WSL_MENU
    @endneed
    #>
    It "Should offer exactly one 'Setup dev stack (Ansible)' entry" {
        Mock Read-SpectreSelection { "Quit" }

        Show-WslMenu

        Should -Invoke Read-SpectreSelection -Times 1 -ParameterFilter {
            @(@($Choices) | Where-Object { $_ -eq "Setup dev stack (Ansible)" }).Count -eq 1
        }
    }

    <#
    @need test: Show-WslMenu.Should group the distribution entries first in the documented order and map 'Start distribution' to 'shell'
    :id: TEST_WSL_MENU_DISTRO_ENTRIES_FIRST
    :tests: REQ_WSL_MENU
    @endneed
    #>
    It "Should group the distribution entries first in the documented order and map 'Start distribution' to 'shell'" {
        Mock Read-SpectreSelection { "Start distribution" }

        $result = Show-WslMenu

        $result | Should -Be "shell"
        Should -Invoke Read-SpectreSelection -ParameterFilter {
            $Choices[0] -eq "Start distribution" -and
            $Choices[1] -eq "Stop distribution" -and
            $Choices[2] -eq "Install new distribution" -and
            $Choices[3] -eq "Clone distribution" -and
            $Choices[4] -eq "Update distribution" -and
            $Choices[5] -eq "Compact distribution" -and
            $Choices[6] -eq "Remove distribution" -and
            $Choices[7] -eq "Setup user account"
        }
    }

    <#
    @need test: Show-WslMenu.Should map 'Compact distribution' to 'compact'
    :id: TEST_WSL_MENU_MAPS_COMPACT
    :tests: REQ_WSL_MENU
    @endneed
    #>
    It "Should map 'Compact distribution' to 'compact'" {
        # Arrange
        Mock Read-SpectreSelection { "Compact distribution" }

        # Act
        $result = Show-WslMenu

        # Assert
        $result | Should -Be "compact"
    }

    <#
    @need test: Show-WslMenu.Should offer 'Refresh list' immediately before 'Quit' mapped to 'refresh'
    :id: TEST_WSL_MENU_REFRESH_BEFORE_QUIT
    :tests: REQ_WSL_MENU
    @endneed
    #>
    It "Should offer 'Refresh list' immediately before 'Quit' mapped to 'refresh'" {
        Mock Read-SpectreSelection { "Refresh list" }

        $result = Show-WslMenu

        $result | Should -Be "refresh"
        Should -Invoke Read-SpectreSelection -ParameterFilter {
            @($Choices)[-2] -eq "Refresh list" -and
            @($Choices)[-1] -eq "Quit"
        }
    }

    <#
    @need test: Show-WslMenu.Should offer 'Update WSL' right before 'Shutdown WSL' mapped to 'update-wsl'
    :id: TEST_WSL_MENU_UPDATE_WSL_BEFORE_SHUTDOWN
    :tests: REQ_WSL_MENU
    @endneed
    #>
    It "Should offer 'Update WSL' right before 'Shutdown WSL' mapped to 'update-wsl'" {
        Mock Read-SpectreSelection { "Update WSL" }

        $result = Show-WslMenu

        $result | Should -Be "update-wsl"
        Should -Invoke Read-SpectreSelection -ParameterFilter {
            $choices = @($Choices)
            $index = [array]::IndexOf($choices, "Update WSL")
            $index -ge 0 -and $choices[$index + 1] -eq "Shutdown WSL"
        }
    }

    <#
    @need test: Show-WslMenu.Should offer 'Setup CA certificates (corporate)' right before 'Setup proxy (corporate)' mapped to 'setup-ca'
    :id: TEST_WSL_MENU_SETUP_CA_BEFORE_PROXY
    :tests: REQ_WSL_MENU
    @endneed
    #>
    It "Should offer 'Setup CA certificates (corporate)' right before 'Setup proxy (corporate)' mapped to 'setup-ca'" {
        Mock Read-SpectreSelection { "Setup CA certificates (corporate)" }

        $result = Show-WslMenu

        $result | Should -Be "setup-ca"
        Should -Invoke Read-SpectreSelection -ParameterFilter {
            $choices = @($Choices)
            $index = [array]::IndexOf($choices, "Setup CA certificates (corporate)")
            $index -ge 0 -and $choices[$index + 1] -eq "Setup proxy (corporate)"
        }
    }

    <#
    @need test: Show-WslMenu.Should offer the 17 entries in the documented order
    :id: TEST_WSL_MENU_DOCUMENTED_ORDER
    :tests: REQ_WSL_MENU
    @endneed
    #>
    It "Should offer the 17 entries in the documented order" {
        # Arrange
        Mock Read-SpectreSelection { "Quit" }
        $documented = @(
            "Start distribution", "Stop distribution", "Install new distribution", "Clone distribution",
            "Update distribution", "Compact distribution", "Remove distribution", "Setup user account", "Setup dev stack (Ansible)",
            "Sync SSH config", "Setup CA certificates (corporate)", "Setup proxy (corporate)", "Update WSL",
            "Shutdown WSL", "Configure .wslconfig defaults", "Refresh list", "Quit"
        )

        # Act
        Show-WslMenu

        # Assert
        Should -Invoke Read-SpectreSelection -Times 1 -Exactly -ParameterFilter {
            (@($Choices) -join "|") -ceq ($documented -join "|")
        }
    }

    <#
    @need test: Show-WslMenu.Should show every entry on one page
    :id: TEST_WSL_MENU_FITS_ONE_PAGE
    :tests: REQ_WSL_MENU
    @endneed
    #>
    It "Should show every entry on one page" {
        Mock Read-SpectreSelection { "Quit" }

        Show-WslMenu

        Should -Invoke Read-SpectreSelection -ParameterFilter { $PageSize -ge @($Choices).Count }
    }

    <#
    @need test: Show-WslMenu.Should return 'quit' when Quit is selected
    :id: TEST_WSL_MENU_LOOP_QUIT_ENTRY
    :tests: REQ_WSL_MENU_LOOP
    @endneed
    #>
    It "Should return 'quit' when Quit is selected" {
        Mock Read-SpectreSelection { "Quit" }

        $result = Show-WslMenu

        $result | Should -Be "quit"
    }

    <#
    @need test: Show-WslMenu.Should return null when user cancels with Ctrl+C
    :id: TEST_WSL_MENU_LOOP_CTRL_C_ENTRY
    :tests: REQ_WSL_MENU_LOOP
    @endneed
    #>
    It "Should return null when user cancels with Ctrl+C" {
        Mock Read-SpectreSelection { $null }

        $result = Show-WslMenu

        $result | Should -Be $null
    }
}

Describe "Start-InteractiveMode" {
    Context "When in CI environment" {
        <#
        @need test: Start-InteractiveMode.When in CI environment.Should display message and exit
        :id: TEST_WSL_NO_PROMPT_MENU_REFUSED
        :tests: REQ_WSL_NO_PROMPT
        @endneed
        #>
        It "Should display message and exit" {
            Mock Test-RunningInCIorTestEnvironment { $true }
            Mock Write-Host {}

            $result = Start-InteractiveMode

            $result | Should -Be $false
            Should -Invoke Write-Host -ParameterFilter { $Object -like "*Interactive mode*not available*" }
        }

        <#
        @need test: Start-InteractiveMode.When in CI environment.Should refuse the menu and hint to use command arguments
        :id: TEST_WSL_NO_PROMPT_MENU_HINT
        :tests: REQ_WSL_NO_PROMPT
        @endneed
        #>
        It "Should refuse the menu and hint to use command arguments" {
            # Arrange
            Mock Test-RunningInCIorTestEnvironment { $true }
            Mock Write-WarningMsg {}
            Mock Show-WslMenu {}

            # Act
            $result = Start-InteractiveMode

            # Assert
            $result | Should -Be $false
            Should -Invoke Write-WarningMsg -ParameterFilter { $Message -like "*command-line arguments*" }
            Should -Invoke Show-WslMenu -Times 0 -Exactly
        }
    }

    Context "When running interactively" {
        BeforeEach {
            Mock Clear-Host {}
            Mock Read-Host {}
            Mock Show-WslDistroTable { "mocked-table" }
            Mock Get-WslManagerPanel {}
        }

        <#
        @need test: Start-InteractiveMode.When running interactively.Should exit when user selects Quit
        :id: TEST_WSL_MENU_LOOP_QUIT_ENDS
        :tests: REQ_WSL_MENU_LOOP
        @endneed
        #>
        It "Should exit when user selects Quit" {
            Mock Test-RunningInCIorTestEnvironment { $false }
            Mock Get-WslDistroList { @() } -ParameterFilter { $Detailed }
            Mock Show-WslMenu { "quit" }

            $result = Start-InteractiveMode

            $result | Should -Be $true
        }

        <#
        @need test: Start-InteractiveMode.When running interactively.Should exit when user cancels with Ctrl+C
        :id: TEST_WSL_MENU_LOOP_CTRL_C_ENDS
        :tests: REQ_WSL_MENU_LOOP
        @endneed
        #>
        It "Should exit when user cancels with Ctrl+C" {
            Mock Test-RunningInCIorTestEnvironment { $false }
            Mock Get-WslDistroList { @() } -ParameterFilter { $Detailed }
            Mock Show-WslMenu { $null }

            $result = Start-InteractiveMode

            $result | Should -Be $true
        }

        <#
        @need test: Start-InteractiveMode.When running interactively.Should build single manager panel with distro content
        :id: TEST_WSL_MENU_PANEL_WITH_TABLE
        :tests: REQ_WSL_MENU
        @endneed
        #>
        It "Should build single manager panel with distro content" {
            Mock Test-RunningInCIorTestEnvironment { $false }
            Mock Get-WslDistroList { @() } -ParameterFilter { $Detailed }
            Mock Show-WslMenu { "quit" }

            Start-InteractiveMode

            Should -Invoke Get-WslManagerPanel -Times 1
        }

        It "Should write the panel through Out-SpectreHost so every redraw uses the live console width" {
            # Emitting the renderable to the pipeline lets the formatting engine cache the
            # console width from the first draw for the whole session (SC-058)
            Mock Test-RunningInCIorTestEnvironment { $false }
            Mock Get-WslDistroList { @() } -ParameterFilter { $Detailed }
            Mock Show-WslMenu { "quit" }
            Mock Get-WslManagerPanel { "mocked-panel" }
            Mock Out-SpectreHost {}

            Start-InteractiveMode

            Should -Invoke Out-SpectreHost -Times 1 -Exactly -ParameterFilter { $Data -eq "mocked-panel" }
        }

        <#
        @need test: Start-InteractiveMode.When running interactively.Should pause for Enter after a command completes
        :id: TEST_WSL_MENU_LOOP_WAITS_FOR_ENTER
        :tests: REQ_WSL_MENU_LOOP
        @endneed
        #>
        It "Should pause for Enter after a command completes" {
            Mock Test-RunningInCIorTestEnvironment { $false }
            Mock Get-WslDistroList { @() } -ParameterFilter { $Detailed }
            $script:callCount = 0
            Mock Show-WslMenu {
                $script:callCount++
                if ($script:callCount -eq 1) { "update" }
                else { "quit" }
            }
            Mock Invoke-WslCommand {}

            Start-InteractiveMode

            Should -Invoke Read-Host -ParameterFilter { $Prompt -like "*Press Enter*" } -Times 1
        }

        <#
        @need test: Start-InteractiveMode.When running interactively.Should return straight to the menu when the picker went back
        :id: TEST_WSL_MENU_LOOP_NO_PAUSE_ON_BACK
        :tests: REQ_WSL_MENU_LOOP
        @endneed
        #>
        It "Should return straight to the menu when the picker went back" {
            Mock Test-RunningInCIorTestEnvironment { $false }
            Mock Get-WslDistroList { @() } -ParameterFilter { $Detailed }
            $script:callCount = 0
            Mock Show-WslMenu {
                $script:callCount++
                if ($script:callCount -eq 1) { "update" }
                else { "quit" }
            }
            Mock Invoke-WslCommand { $script:WslSkipContinuePause = $true }

            Start-InteractiveMode

            Should -Invoke Read-Host -ParameterFilter { $Prompt -like "*Press Enter*" } -Times 0
        }

        <#
        @need test: Start-InteractiveMode.When running interactively.Should reset the went-back flag before each command
        :id: TEST_WSL_MENU_LOOP_RESETS_BACK_FLAG
        :tests: REQ_WSL_MENU_LOOP
        @endneed
        #>
        It "Should reset the went-back flag before each command" {
            Mock Test-RunningInCIorTestEnvironment { $false }
            Mock Get-WslDistroList { @() } -ParameterFilter { $Detailed }
            $script:WslSkipContinuePause = $true
            $script:callCount = 0
            Mock Show-WslMenu {
                $script:callCount++
                if ($script:callCount -eq 1) { "update" }
                else { "quit" }
            }
            Mock Invoke-WslCommand {}

            Start-InteractiveMode

            Should -Invoke Read-Host -ParameterFilter { $Prompt -like "*Press Enter*" } -Times 1
        }

        It "Should dispatch to Invoke-WslCommand with 'setup-dev-stack'" {
            Mock Test-RunningInCIorTestEnvironment { $false }
            Mock Get-WslDistroList {
                @([PSCustomObject]@{ Name = "Debian"; State = "Running"; Version = 2; IsDefault = $true })
            } -ParameterFilter { $Detailed }
            $script:callCount = 0
            Mock Show-WslMenu {
                $script:callCount++
                if ($script:callCount -eq 1) { "setup-dev-stack" }
                else { "quit" }
            }
            Mock Invoke-WslCommand {}

            Start-InteractiveMode

            Should -Invoke Invoke-WslCommand -ParameterFilter { $Command -eq "setup-dev-stack" } -Times 1
        }

        It "Should dispatch to Invoke-WslCommand with 'sync-ssh-config'" {
            Mock Test-RunningInCIorTestEnvironment { $false }
            Mock Get-WslDistroList {
                @([PSCustomObject]@{ Name = "Debian"; State = "Running"; Version = 2; IsDefault = $true })
            } -ParameterFilter { $Detailed }
            $script:callCount = 0
            Mock Show-WslMenu {
                $script:callCount++
                if ($script:callCount -eq 1) { "sync-ssh-config" }
                else { "quit" }
            }
            Mock Invoke-WslCommand {}

            Start-InteractiveMode

            Should -Invoke Invoke-WslCommand -ParameterFilter { $Command -eq "sync-ssh-config" } -Times 1
        }

        It "Should dispatch to Invoke-WslCommand with 'setup-proxy'" {
            Mock Test-RunningInCIorTestEnvironment { $false }
            Mock Get-WslDistroList {
                @([PSCustomObject]@{ Name = "Debian"; State = "Running"; Version = 2; IsDefault = $true })
            } -ParameterFilter { $Detailed }
            $script:callCount = 0
            Mock Show-WslMenu {
                $script:callCount++
                if ($script:callCount -eq 1) { "setup-proxy" }
                else { "quit" }
            }
            Mock Invoke-WslCommand {}

            Start-InteractiveMode

            Should -Invoke Invoke-WslCommand -ParameterFilter { $Command -eq "setup-proxy" } -Times 1
        }

        <#
        @need test: Start-InteractiveMode.When running interactively.Should fetch distro list once per loop and pass it to Invoke-WslCommand
        :id: TEST_WSL_MENU_LOOP_FRESH_LIST
        :tests: REQ_WSL_MENU_LOOP
        @endneed
        #>
        It "Should fetch distro list once per loop and pass it to Invoke-WslCommand" {
            Mock Test-RunningInCIorTestEnvironment { $false }
            $mockDistros = @(
                [PSCustomObject]@{ Name = "Debian"; State = "Running"; Version = 2; IsDefault = $true }
            )
            Mock Get-WslDistroList { $mockDistros } -ParameterFilter { $Detailed }
            $script:callCount = 0
            Mock Show-WslMenu {
                $script:callCount++
                if ($script:callCount -eq 1) { "terminate" }
                else { "quit" }
            }
            Mock Invoke-WslCommand {}

            Start-InteractiveMode

            Should -Invoke Get-WslDistroList -Times 2  # once per menu loop iteration
            Should -Invoke Invoke-WslCommand -ParameterFilter { $Command -eq "terminate" -and $null -ne $Distros } -Times 1
        }

        <#
        @need test: Start-InteractiveMode.When running interactively.Should handle Get-WslDistroList errors gracefully
        :id: TEST_WSL_TABLE_LIST_ERROR_SHOWN
        :tests: REQ_WSL_TABLE
        @endneed
        #>
        It "Should handle Get-WslDistroList errors gracefully" {
            Mock Test-RunningInCIorTestEnvironment { $false }
            Mock Get-WslDistroList { throw "WSL service not available" } -ParameterFilter { $Detailed }
            Mock Write-ErrorMsg {}
            Mock Show-WslMenu { "quit" }

            Start-InteractiveMode

            Should -Invoke Write-ErrorMsg -ParameterFilter { $Message -like "*WSL service not available*" }
        }

        <#
        @need test: Start-InteractiveMode.When running interactively.Should show Could not load distributions in the panel and still offer the menu
        :id: TEST_WSL_TABLE_COULD_NOT_LOAD
        :tests: REQ_WSL_TABLE
        @endneed
        #>
        It "Should show Could not load distributions in the panel and still offer the menu" {
            # Arrange
            Mock Test-RunningInCIorTestEnvironment { $false }
            Mock Get-WslDistroList { throw "WSL service not available" } -ParameterFilter { $Detailed }
            Mock Write-ErrorMsg {}
            Mock Show-WslMenu { "quit" }

            # Act
            Start-InteractiveMode

            # Assert
            Should -Invoke Get-WslManagerPanel -Times 1 -Exactly -ParameterFilter { $DistroContent -like "*Could not load distributions.*" }
            Should -Invoke Show-WslMenu -Times 1 -Exactly
        }

        <#
        @need test: Start-InteractiveMode.When running interactively.Should handle Invoke-WslCommand errors gracefully
        :id: TEST_WSL_MENU_LOOP_COMMAND_ERROR_SHOWN
        :tests: REQ_WSL_MENU_LOOP
        @endneed
        #>
        It "Should handle Invoke-WslCommand errors gracefully" {
            Mock Test-RunningInCIorTestEnvironment { $false }
            Mock Get-WslDistroList {
                @([PSCustomObject]@{ Name = "Debian"; State = "Running"; Version = 2; IsDefault = $true })
            } -ParameterFilter { $Detailed }
            Mock Write-ErrorMsg {}
            Mock Invoke-WslCommand { throw "Command failed" }
            $script:callCount = 0
            Mock Show-WslMenu {
                $script:callCount++
                if ($script:callCount -eq 1) { "install" }
                else { "quit" }
            }

            Start-InteractiveMode

            Should -Invoke Write-ErrorMsg -ParameterFilter { $Message -like "*Command failed*" }
        }

        <#
        @need test: Start-InteractiveMode.When running interactively.Should show the error of a failed command and return to the menu
        :id: TEST_WSL_MENU_LOOP_STAYS_AFTER_ERROR
        :tests: REQ_WSL_MENU_LOOP
        @endneed
        #>
        It "Should show the error of a failed command and return to the menu" {
            # Arrange
            Mock Test-RunningInCIorTestEnvironment { $false }
            Mock Get-WslDistroList { @() } -ParameterFilter { $Detailed }
            Mock Write-ErrorMsg {}
            Mock Invoke-WslCommand { throw "Command failed" }
            $script:callCount = 0
            Mock Show-WslMenu {
                $script:callCount++
                if ($script:callCount -eq 1) { "update" }
                else { "quit" }
            }

            # Act
            Start-InteractiveMode

            # Assert
            Should -Invoke Write-ErrorMsg -Times 1 -Exactly -ParameterFilter { $Message -like "*Command failed*" }
            Should -Invoke Show-WslMenu -Times 2 -Exactly
        }
    }
}

Describe "Invoke-WslManager" {
    BeforeEach {
        Mock Assert-Wsl2Installed { }
    }

    <#
    @need test: Invoke-WslManager.Should accept the same commands and runtimes in the script as in the library
    :id: TEST_WSL_CLI_COMMAND_SCRIPT_SETS_MATCH
    :tests: REQ_WSL_CLI_COMMAND
    @endneed
    #>
    It "Should accept the same commands and runtimes in the script as in the library" {
        # Arrange
        # Parse the script instead of running it: a CLI user meets its ValidateSets first.
        $scriptPath = Join-Path $PSScriptRoot '..\..\tools\wsl-manager\wsl-manager.ps1'
        $tokens = $null; $errors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($scriptPath, [ref]$tokens, [ref]$errors)
        $getScriptSet = {
            param($ParameterName)
            $parameter = $ast.ParamBlock.Parameters | Where-Object { $_.Name.VariablePath.UserPath -eq $ParameterName }
            $attribute = $parameter.Attributes | Where-Object { $_.TypeName.Name -eq 'ValidateSet' }
            @($attribute.PositionalArguments | ForEach-Object { $_.Value })
        }
        $getLibrarySet = {
            param($ParameterName)
            $attribute = (Get-Command Invoke-WslManager).Parameters[$ParameterName].Attributes |
                Where-Object { $_ -is [System.Management.Automation.ValidateSetAttribute] }
            @($attribute.ValidValues)
        }

        # Act
        $scriptCommands = & $getScriptSet 'Command'
        $scriptRuntimes = & $getScriptSet 'Runtime'
        $libraryCommands = & $getLibrarySet 'Command'
        $libraryRuntimes = & $getLibrarySet 'Runtime'

        # Assert
        $errors | Should -BeNullOrEmpty
        $libraryCommands.Count | Should -BeGreaterThan 0
        $libraryRuntimes.Count | Should -BeGreaterThan 0
        $scriptCommands | Should -Be $libraryCommands
        $scriptRuntimes | Should -Be $libraryRuntimes
    }

    Context "When the library runs from a path WSL cannot map (SC-066a)" {
        <#
        @need test: Invoke-WslManager.When the library runs from a path WSL cannot map (SC-066a).Should check its library folder with Assert-WslDrivePath
        :id: TEST_WSL_DRIVE_PATH_CHECKED_AT_START
        :tests: REQ_WSL_DRIVE_PATH
        @endneed
        #>
        It "Should check its library folder with Assert-WslDrivePath" {
            Mock Invoke-UpdateWsl {}

            Invoke-WslManager -Command "update-wsl"

            Should -Invoke Assert-WslDrivePath -Times 1 -Exactly -ParameterFilter { $Path -eq $PSScriptRoot }
        }

        <#
        @need test: Invoke-WslManager.When the library runs from a path WSL cannot map (SC-066a).Should stop before it checks WSL or dispatches a command when the check throws
        :id: TEST_WSL_DRIVE_PATH_STOPS_BEFORE_COMMAND
        :tests: REQ_WSL_DRIVE_PATH
        @endneed
        #>
        It "Should stop before it checks WSL or dispatches a command when the check throws" {
            Mock Assert-WslDrivePath { throw "wsl-manager must run from a Windows drive" }
            Mock Invoke-UpdateWsl {}

            { Invoke-WslManager -Command "update-wsl" } | Should -Throw "*Windows drive*"

            Should -Invoke Assert-Wsl2Installed -Times 0 -Exactly
            Should -Invoke Invoke-UpdateWsl -Times 0 -Exactly
        }

        <#
        @need test: Invoke-WslManager.When the library runs from a path WSL cannot map (SC-066a).Should stop before interactive mode starts when the check throws
        :id: TEST_WSL_DRIVE_PATH_STOPS_BEFORE_MENU
        :tests: REQ_WSL_DRIVE_PATH
        @endneed
        #>
        It "Should stop before interactive mode starts when the check throws" {
            Mock Assert-WslDrivePath { throw "wsl-manager must run from a Windows drive" }
            Mock Start-InteractiveMode {}

            { Invoke-WslManager } | Should -Throw "*Windows drive*"

            Should -Invoke Start-InteractiveMode -Times 0 -Exactly
        }
    }

    Context "When WSL 2 is not available" {
        <#
        @need test: Invoke-WslManager.When WSL 2 is not available.Should throw for any command when Assert-Wsl2Installed fails
        :id: TEST_WSL_WSL2_STOPS_COMMAND
        :tests: REQ_WSL_WSL2
        @endneed
        #>
        It "Should throw for any command when Assert-Wsl2Installed fails" {
            Mock Assert-Wsl2Installed { throw "WSL is not installed. Please install WSL first." }

            { Invoke-WslManager -Command "list" } | Should -Throw "*WSL is not installed*"
        }

        <#
        @need test: Invoke-WslManager.When WSL 2 is not available.Should throw for interactive mode when Assert-Wsl2Installed fails
        :id: TEST_WSL_WSL2_STOPS_MENU
        :tests: REQ_WSL_WSL2
        @endneed
        #>
        It "Should throw for interactive mode when Assert-Wsl2Installed fails" {
            Mock Assert-Wsl2Installed { throw "WSL 2 is required but only WSL 1 was detected. Please upgrade: wsl --update" }

            { Invoke-WslManager } | Should -Throw "*WSL 2 is required*"
        }
    }

    Context "When a command is given as the first argument" {
        <#
        @need test: Invoke-WslManager.When a command is given as the first argument.Should run the command without the menu
        :id: TEST_WSL_CLI_COMMAND_RUNS_WITHOUT_MENU
        :tests: REQ_WSL_CLI_COMMAND
        @endneed
        #>
        It "Should run the command without the menu" {
            # Arrange
            Mock Invoke-WslCommand {}
            Mock Start-InteractiveMode {}
            Mock Show-WslMenu {}

            # Act
            Invoke-WslManager list

            # Assert
            Should -Invoke Invoke-WslCommand -Times 1 -Exactly -ParameterFilter { $Command -eq "list" }
            Should -Invoke Start-InteractiveMode -Times 0 -Exactly
            Should -Invoke Show-WslMenu -Times 0 -Exactly
        }

        <#
        @need test: Invoke-WslManager.When a command is given as the first argument.Should accept exactly the 17 commands
        :id: TEST_WSL_CLI_COMMAND_ACCEPTED_SET
        :tests: REQ_WSL_CLI_COMMAND
        @endneed
        #>
        It "Should accept exactly the 17 commands" {
            # Arrange
            $commands = @(
                "list", "install", "shell", "clone", "remove", "update", "compact", "setup-user", "setup-proxy",
                "setup-ca", "setup-dev-stack", "sync-ssh-config", "repair-interop", "terminate", "shutdown",
                "update-wsl", "configure-wsl"
            )

            # Act
            $validateSet = (Get-Command Invoke-WslManager).Parameters["Command"].Attributes |
                Where-Object { $_ -is [System.Management.Automation.ValidateSetAttribute] }
            $accepted = @($validateSet.ValidValues | Where-Object { $_ -ne "" })

            # Assert
            ($accepted -join "|") | Should -BeExactly ($commands -join "|")
        }

        <#
        @need test: Invoke-WslManager.When a command is given as the first argument.Should refuse any other command before anything runs
        :id: TEST_WSL_CLI_COMMAND_REFUSES_OTHER
        :tests: REQ_WSL_CLI_COMMAND
        @endneed
        #>
        It "Should refuse any other command before anything runs" {
            # Arrange
            Mock Invoke-WslCommand {}
            Mock Start-InteractiveMode {}

            # Act
            $act = { Invoke-WslManager -Command "frobnicate" }

            # Assert
            $act | Should -Throw "*does not belong to the set*"
            Should -Invoke Assert-WslDrivePath -Times 0 -Exactly
            Should -Invoke Assert-Wsl2Installed -Times 0 -Exactly
            Should -Invoke Invoke-WslCommand -Times 0 -Exactly
            Should -Invoke Start-InteractiveMode -Times 0 -Exactly
        }

        <#
        @need test: Invoke-WslManager.When a command is given as the first argument.Should refuse a runtime other than podman or docker before anything runs
        :id: TEST_WSL_CLI_COMMAND_REFUSES_RUNTIME
        :tests: REQ_WSL_CLI_COMMAND
        @endneed
        #>
        It "Should refuse a runtime other than podman or docker before anything runs" {
            # Arrange
            Mock Invoke-WslCommand {}

            # Act
            $act = { Invoke-WslManager -Command "setup-dev-stack" -Name "Debian" -Runtime "containerd" }

            # Assert
            $act | Should -Throw "*does not belong to the set*"
            Should -Invoke Assert-WslDrivePath -Times 0 -Exactly
            Should -Invoke Assert-Wsl2Installed -Times 0 -Exactly
            Should -Invoke Invoke-WslCommand -Times 0 -Exactly
        }
    }

    Context "When the distribution given is not in the table" {
        BeforeEach {
            Mock Get-WslDistroList {
                @(
                    [PSCustomObject]@{ Name = "Debian"; State = "Running"; Version = 2; IsDefault = $true },
                    [PSCustomObject]@{ Name = "Ubuntu"; State = "Stopped"; Version = 2; IsDefault = $false }
                )
            } -ParameterFilter { $Detailed }
            Mock Write-Host {}
            Mock Remove-WslDistro {}
        }

        <#
        @need test: Invoke-WslManager.When the distribution given is not in the table.Should do nothing for an unknown name
        :id: TEST_WSL_CLI_DISTRO_UNKNOWN_NAME_DOES_NOTHING
        :tests: REQ_WSL_CLI_DISTRO
        @endneed
        #>
        It "Should do nothing for an unknown name" {
            # Act
            Invoke-WslManager -Command "remove" -Name "Nope"

            # Assert
            Should -Invoke Remove-WslDistro -Times 0 -Exactly
        }

        <#
        @need test: Invoke-WslManager.When the distribution given is not in the table.Should do nothing for a number out of range
        :id: TEST_WSL_CLI_DISTRO_OUT_OF_RANGE_DOES_NOTHING
        :tests: REQ_WSL_CLI_DISTRO
        @endneed
        #>
        It "Should do nothing for a number out of range" {
            # Act
            Invoke-WslManager -Command "remove" -Name "3"

            # Assert
            Should -Invoke Remove-WslDistro -Times 0 -Exactly
        }
    }

    Context "When called with 'update-wsl' argument" {
        It "Should dispatch to Invoke-UpdateWsl" {
            Mock Invoke-UpdateWsl {}

            Invoke-WslManager -Command "update-wsl"

            Should -Invoke Invoke-UpdateWsl -Times 1
        }
    }

    Context "When called with 'list' argument" {
        <#
        @need test: Invoke-WslManager.When called with 'list' argument.Should call Show-WslDistroTable
        :id: TEST_WSL_CLI_COMMAND_LIST_PRINTS_TABLE
        :tests: REQ_WSL_CLI_COMMAND
        @endneed
        #>
        It "Should call Show-WslDistroTable" {
            Mock Show-WslDistroTable {}

            Invoke-WslManager -Command "list"

            Should -Invoke Show-WslDistroTable -Times 1
        }
    }

    Context "When called with 'remove' argument" {
        BeforeEach {
            Mock Get-WslDistroList {
                @(
                    [PSCustomObject]@{ Name = "Debian"; State = "Running"; Version = 2; IsDefault = $true },
                    [PSCustomObject]@{ Name = "Ubuntu"; State = "Stopped"; Version = 2; IsDefault = $false }
                )
            } -ParameterFilter { $Detailed }
            Mock Write-Host {}
            Mock Remove-WslDistro {}
            Mock Read-SpectreText { "y" }
        }

        It "Should prompt for distribution selection" {
            Mock Test-RunningInCIorTestEnvironment { $false }
            Mock Read-SpectreSelection { "Debian" }

            Invoke-WslManager -Command "remove"

            Should -Invoke Read-SpectreSelection -Times 1
            Should -Invoke Remove-WslDistro -ParameterFilter { $Name -eq "Debian" }
        }

        It "Should ask y/N with No as the Enter default before removing" {
            Mock Test-RunningInCIorTestEnvironment { $false }
            Mock Read-SpectreSelection { "Debian" }

            Invoke-WslManager -Command "remove"

            Should -Invoke Read-SpectreText -Times 1 -ParameterFilter {
                $Message -like "*Debian*" -and $DefaultAnswer -ceq "N" -and $Choices[1] -ceq "N"
            }
        }

        It "Should not remove when confirmation is denied" {
            Mock Test-RunningInCIorTestEnvironment { $false }
            Mock Read-SpectreSelection { "Debian" }
            Mock Read-SpectreText { "n" }

            Invoke-WslManager -Command "remove"

            Should -Invoke Remove-WslDistro -Times 0
            Should -Invoke Write-Host -ParameterFilter { $Object -like "*Cancelled*" }
        }

        It "Should not ask for confirmation when the name is given" {
            Mock Test-RunningInCIorTestEnvironment { $false }

            Invoke-WslManager -Command "remove" -Name "Debian"

            Should -Invoke Read-SpectreText -Times 0
            Should -Invoke Remove-WslDistro -ParameterFilter { $Name -eq "Debian" }
        }

        It "Should display available distributions" {
            Mock Test-RunningInCIorTestEnvironment { $false }
            Mock Show-WslDistroTable {}
            Mock Read-SpectreSelection { "Debian" }

            Invoke-WslManager -Command "remove"

            Should -Invoke Show-WslDistroTable -Times 1
        }

        It "Should cancel when selection is cancelled" {
            Mock Test-RunningInCIorTestEnvironment { $false }
            Mock Read-SpectreSelection { $null }

            Invoke-WslManager -Command "remove"

            Should -Invoke Write-Host -ParameterFilter { $Object -like "*cancel*" }
            Should -Invoke Remove-WslDistro -Times 0
        }

        <#
        @need test: Invoke-WslManager.When called with 'remove' argument.Should warn and skip in CI when no name is provided
        :id: TEST_WSL_NO_PROMPT_NO_NAME_DOES_NOTHING
        :tests: REQ_WSL_NO_PROMPT
        @endneed
        #>
        It "Should warn and skip in CI when no name is provided" {
            Mock Test-RunningInCIorTestEnvironment { $true }
            Mock Read-SpectreSelection { "Debian" }
            Mock Write-WarningMsg {}

            Invoke-WslManager -Command "remove"

            Should -Invoke Write-WarningMsg -ParameterFilter { $Message -like "*CI*" -and $Message -like "*-Name*" }
            Should -Invoke Read-SpectreSelection -Times 0
            Should -Invoke Remove-WslDistro -Times 0
        }

        It "Should remove using provided selection without prompting" {
            Mock Get-WslDistroList {
                @(
                    [PSCustomObject]@{ Name = "Debian"; State = "Running"; Version = 2; IsDefault = $true },
                    [PSCustomObject]@{ Name = "debian-test"; State = "Stopped"; Version = 2; IsDefault = $false }
                )
            } -ParameterFilter { $Detailed }
            Mock Read-SpectreSelection { "Debian" }

            Invoke-WslManager -Command "remove" -Name "debian-test"

            Should -Invoke Read-SpectreSelection -Times 0
            Should -Invoke Remove-WslDistro -ParameterFilter { $Name -eq "debian-test" -and $Confirm -eq $false }
        }
    }

    Context "When called with 'create' argument" {
        BeforeEach {
            Mock Write-Host {}
            Mock New-WslDistro {}
        }

        It "Should create distribution when name is provided" {
            Mock Get-WslAvailableDistro { @("Debian", "Ubuntu", "Ubuntu-22.04") }

            Invoke-WslManager -Command "install" -Name "Debian"

            Should -Invoke New-WslDistro -ParameterFilter { $Name -eq "Debian" }
        }

        It "Should support any available distribution" {
            Mock Get-WslAvailableDistro { @("Debian", "Ubuntu", "Ubuntu-22.04") }

            Invoke-WslManager -Command "install" -Name "Ubuntu-22.04"

            Should -Invoke New-WslDistro -ParameterFilter { $Name -eq "Ubuntu-22.04" }
        }

        It "Should prompt for distribution when name not provided" {
            Mock Test-RunningInCIorTestEnvironment { $false }
            Mock Get-WslAvailableDistro { @("Debian", "Ubuntu", "Ubuntu-22.04") }
            Mock Read-SpectreSelection { "Debian" }

            Invoke-WslManager -Command "install"

            Should -Invoke Read-SpectreSelection -Times 1
            Should -Invoke New-WslDistro -ParameterFilter { $Name -eq "Debian" }
        }

        It "Should offer available distributions dynamically" {
            Mock Test-RunningInCIorTestEnvironment { $false }
            Mock Get-WslAvailableDistro { @("Debian", "Ubuntu", "Ubuntu-22.04", "kali-linux") }
            Mock Read-SpectreSelection { "Debian" }

            Invoke-WslManager -Command "install"

            Should -Invoke Read-SpectreSelection -ParameterFilter {
                $Choices.Count -eq 5 -and $Choices -contains "kali-linux"
            }
        }

        It "Should cancel when selection is cancelled" {
            Mock Test-RunningInCIorTestEnvironment { $false }
            Mock Get-WslAvailableDistro { @("Debian", "Ubuntu") }
            Mock Read-SpectreSelection { $null }

            Invoke-WslManager -Command "install"

            Should -Invoke Write-Host -ParameterFilter { $Object -like "*cancel*" }
            Should -Invoke New-WslDistro -Times 0
        }

        It "Should warn and skip in CI when no name is provided" {
            Mock Test-RunningInCIorTestEnvironment { $true }
            Mock Get-WslAvailableDistro { @("Debian", "Ubuntu") }
            Mock Read-SpectreSelection { "Debian" }
            Mock Write-WarningMsg {}

            Invoke-WslManager -Command "install"

            Should -Invoke Write-WarningMsg -ParameterFilter { $Message -like "*CI*" -and $Message -like "*-Name*" }
            Should -Invoke Read-SpectreSelection -Times 0
            Should -Invoke New-WslDistro -Times 0
        }

        It "Should reject distribution not in available list" {
            Mock Get-WslAvailableDistro { @("Debian", "Ubuntu") }

            Invoke-WslManager -Command "install" -Name "InvalidDistro"

            Should -Invoke Write-Host -ParameterFilter { $Object -like "*not available*" }
            Should -Invoke New-WslDistro -Times 0
        }
    }

    Context "When called without arguments" {
        <#
        @need test: Invoke-WslManager.When called without arguments.Should call Start-InteractiveMode
        :id: TEST_WSL_MENU_STARTS_WITHOUT_COMMAND
        :tests: REQ_WSL_MENU
        @endneed
        #>
        It "Should call Start-InteractiveMode" {
            Mock Start-InteractiveMode { $true }

            Invoke-WslManager

            Should -Invoke Start-InteractiveMode -Times 1
        }
    }

    Context "When called with 'clone' argument" {
        BeforeEach {
            Mock Test-RunningInCIorTestEnvironment { $false }
            Mock Get-WslDistroList {
                @(
                    [PSCustomObject]@{ Name = "Debian"; State = "Running"; Version = 2; IsDefault = $true },
                    [PSCustomObject]@{ Name = "Ubuntu"; State = "Stopped"; Version = 2; IsDefault = $false }
                )
            } -ParameterFilter { $Detailed }
            Mock Write-Host {}
            Mock Copy-WslDistro {}
        }

        It "Should clone distribution when both names are provided" {
            Mock Read-SpectreSelection { "Ubuntu" }
            Mock Read-Host { "Other" }

            Invoke-WslManager -Command "clone" -Name "Debian" -TargetName "MyDebian"

            Should -Invoke Read-SpectreSelection -Times 0
            Should -Invoke Read-Host -Times 0
            Should -Invoke Copy-WslDistro -ParameterFilter {
                $SourceName -eq "Debian" -and $TargetName -eq "MyDebian"
            }
        }

        It "Should prompt for source when only target name provided" {
            Mock Read-SpectreSelection { "Debian" }

            Invoke-WslManager -Command "clone" -Name "" -TargetName "MyProject"

            Should -Invoke Read-SpectreSelection -Times 1
            Should -Invoke Copy-WslDistro -ParameterFilter {
                $SourceName -eq "Debian" -and $TargetName -eq "MyProject"
            }
        }

        It "Should prompt for target name when only source provided" {
            Mock Read-Host { "MyDebian" } -ParameterFilter { $Prompt -like "*target*" }

            Invoke-WslManager -Command "clone" -Name "Debian" -TargetName ""

            Should -Invoke Read-Host -ParameterFilter { $Prompt -like "*target*" }
            Should -Invoke Copy-WslDistro -ParameterFilter {
                $SourceName -eq "Debian" -and $TargetName -eq "MyDebian"
            }
        }

        It "Should prompt for both names when neither provided" {
            Mock Read-SpectreSelection { "Debian" }
            Mock Read-Host { "MyDebian" } -ParameterFilter { $Prompt -like "*target*" }

            Invoke-WslManager -Command "clone" -Name "" -TargetName ""

            Should -Invoke Read-SpectreSelection -Times 1
            Should -Invoke Read-Host -ParameterFilter { $Prompt -like "*target*" }
        }

        It "Should display installed distributions when prompting for source" {
            Mock Show-WslDistroTable {}
            Mock Read-SpectreSelection { "Debian" }
            Mock Read-Host { "MyProject" } -ParameterFilter { $Prompt -like "*target*" }

            Invoke-WslManager -Command "clone"

            Should -Invoke Show-WslDistroTable -Times 1
        }

        It "Should cancel when source selection is cancelled" {
            Mock Read-SpectreSelection { $null }

            Invoke-WslManager -Command "clone"

            Should -Invoke Write-Host -ParameterFilter { $Object -like "*cancel*" }
            Should -Invoke Copy-WslDistro -Times 0
        }

        It "Should cancel when no target name provided" {
            Mock Read-SpectreSelection { "Debian" }
            Mock Read-Host { "" } -ParameterFilter { $Prompt -like "*target*" }

            Invoke-WslManager -Command "clone"

            Should -Invoke Write-Host -ParameterFilter { $Object -like "*cancel*" }
            Should -Invoke Copy-WslDistro -Times 0
        }
    }

    Context "When called with 'update' argument" {
        BeforeEach {
            Mock Get-WslDistroList {
                @(
                    [PSCustomObject]@{ Name = "Debian"; State = "Running"; Version = 2; IsDefault = $true },
                    [PSCustomObject]@{ Name = "Ubuntu"; State = "Stopped"; Version = 2; IsDefault = $false }
                )
            } -ParameterFilter { $Detailed }
            Mock Write-Host {}
            Mock Update-WslDistro {}
        }

        It "Should prompt for distribution selection" {
            Mock Test-RunningInCIorTestEnvironment { $false }
            Mock Read-SpectreSelection { "Debian" }

            Invoke-WslManager -Command "update"

            Should -Invoke Read-SpectreSelection -Times 1
            Should -Invoke Update-WslDistro -ParameterFilter { $Name -eq "Debian" }
        }

        It "Should display available distributions" {
            Mock Test-RunningInCIorTestEnvironment { $false }
            Mock Show-WslDistroTable {}
            Mock Read-SpectreSelection { "Debian" }

            Invoke-WslManager -Command "update"

            Should -Invoke Show-WslDistroTable -Times 1
        }

        It "Should cancel when selection is cancelled" {
            Mock Test-RunningInCIorTestEnvironment { $false }
            Mock Read-SpectreSelection { $null }

            Invoke-WslManager -Command "update"

            Should -Invoke Write-Host -ParameterFilter { $Object -like "*cancel*" }
            Should -Invoke Update-WslDistro -Times 0
        }

        It "Should warn when no distributions exist" {
            Mock Get-WslDistroList { @() } -ParameterFilter { $Detailed }

            Invoke-WslManager -Command "update"

            Should -Invoke Write-Host -ParameterFilter { $Object -like "*No WSL distributions*" }
            Should -Invoke Update-WslDistro -Times 0
        }

        It "Should handle Update-WslDistro errors gracefully" {
            Mock Test-RunningInCIorTestEnvironment { $false }
            Mock Get-WslDistroList {
                @(
                    [PSCustomObject]@{ Name = "Arch"; State = "Running"; Version = 2; IsDefault = $true }
                )
            } -ParameterFilter { $Detailed }
            Mock Read-SpectreSelection { "Arch" }
            Mock Update-WslDistro { throw "Distribution 'Arch' is not a Debian/Ubuntu distribution" }

            { Invoke-WslManager -Command "update" } | Should -Throw "*not a Debian/Ubuntu*"
        }

        It "Should update using provided selection without prompting" {
            Mock Read-SpectreSelection { "Ubuntu" }

            Invoke-WslManager -Command "update" -Name "Debian"

            Should -Invoke Read-SpectreSelection -Times 0
            Should -Invoke Update-WslDistro -ParameterFilter { $Name -eq "Debian" -and $Confirm -eq $false }
        }
    }

    Context "When called with 'setup-user' argument" {
        It "Should call New-WslUser with correct parameters" {
            Mock Write-Host {}
            Mock New-WslUser {}

            Invoke-WslManager -Command "setup-user" -Name "Debian" -Username "testuser" -Password "pass"

            Should -Invoke New-WslUser -ParameterFilter {
                $DistroName -eq "Debian" -and
                $Username -eq "testuser" -and
                $Confirm -eq $false
            }
        }

        It "Should display success message after user creation" {
            Mock Write-Host {}
            Mock New-WslUser {}

            Invoke-WslManager -Command "setup-user" -Name "Ubuntu" -Username "developer" -Password "pass"

            Should -Invoke Write-Host -ParameterFilter { $Object -like "*Successfully created user*" }
        }

        It "Should handle invalid username with validation error" {
            Mock Write-Host {}
            Mock New-WslUser { throw "Invalid username 'InvalidUser'. Username must start with a lowercase letter" }

            { Invoke-WslManager -Command "setup-user" -Name "Debian" -Username "InvalidUser" -Password "pass" } | Should -Throw "*Invalid username*"
        }

        It "Should handle username that is too long" {
            Mock Write-Host {}
            $longUsername = "a" * 40
            Mock New-WslUser { throw "Username '$longUsername' is too long. Maximum length is 32 characters." }

            { Invoke-WslManager -Command "setup-user" -Name "Debian" -Username $longUsername -Password "pass" } | Should -Throw "*too long*"
        }

        It "Should handle user already exists error" {
            Mock Write-Host {}
            Mock New-WslUser { throw "User 'existinguser' already exists in distribution 'Debian'" }

            { Invoke-WslManager -Command "setup-user" -Name "Debian" -Username "existinguser" -Password "pass" } | Should -Throw "*already exists*"
        }

        It "Should skip when credentials are not provided" {
            Mock Write-Host {}
            Mock New-WslUser {}

            Invoke-WslManager -Command "setup-user" -Name "Debian"

            Should -Invoke Write-Host -ParameterFilter { $Object -like "*Skipping user setup in CI*" }
            Should -Invoke New-WslUser -Times 0
        }

        It "Should call New-WslUser without prompting when Username and Password are provided" {
            Mock Write-Host {}
            Mock New-WslUser {}

            Invoke-WslManager -Command "setup-user" -Name "Debian" -Username "testuser" -Password "pass"

            Should -Invoke New-WslUser -ParameterFilter {
                $DistroName -eq "Debian" -and $Username -eq "testuser" -and $Confirm -eq $false
            }
        }
    }

    Context "When called with 'setup-dev-stack' argument" {
        BeforeEach {
            Mock Get-WslDistroList {
                @(
                    [PSCustomObject]@{ Name = "Debian"; State = "Running"; Version = 2; IsDefault = $true },
                    [PSCustomObject]@{ Name = "Ubuntu"; State = "Stopped"; Version = 2; IsDefault = $false }
                )
            } -ParameterFilter { $Detailed }
        }

        It "Should prompt for distribution, runtime and Claude Code when Name is not provided" {
            Mock Test-RunningInCIorTestEnvironment { $false }
            Mock Write-Host {}
            Mock Read-SpectreSelection { "docker" } -ParameterFilter { $Message -like "*runtime*" }
            Mock Read-SpectreSelection { "Debian" } -ParameterFilter { $Message -like "*distribution*" }
            Mock Get-UserConfirmation { $true } -ParameterFilter { $message -like "*Claude Code*" }
            Mock Install-WslDevStack { $true }

            Invoke-WslManager -Command "setup-dev-stack"

            Should -Invoke Install-WslDevStack -Times 1 -Exactly -ParameterFilter {
                $DistroName -eq "Debian" -and $Runtime -eq "docker" -and $ClaudeCode
            }
        }

        It "Should call Install-WslDevStack with podman and no Claude Code when Name is provided" {
            Mock Install-WslDevStack { $true }

            Invoke-WslManager -Command "setup-dev-stack" -Name "Debian"

            Should -Invoke Install-WslDevStack -Times 1 -Exactly -ParameterFilter {
                $DistroName -eq "Debian" -and
                $Runtime -eq "podman" -and
                -not $ClaudeCode -and
                $Confirm -eq $false
            }
        }

        It "Should pass -Runtime docker and -ClaudeCode through to Install-WslDevStack" {
            Mock Install-WslDevStack { $true }

            Invoke-WslManager -Command "setup-dev-stack" -Name "Debian" -Runtime "docker" -ClaudeCode

            Should -Invoke Install-WslDevStack -Times 1 -Exactly -ParameterFilter {
                $DistroName -eq "Debian" -and $Runtime -eq "docker" -and $ClaudeCode
            }
        }

        It "Should display success message after the dev stack is applied" {
            Mock Write-Host {}
            Mock Install-WslDevStack { $true }

            Invoke-WslManager -Command "setup-dev-stack" -Name "Ubuntu"

            Should -Invoke Write-Host -ParameterFilter { $Object -like "*Successfully*dev stack*Ubuntu*" }
        }

        It "Should propagate the error '<Message>'" -ForEach @(
            @{ Message = "is using WSL1" }
            @{ Message = "does not support systemd" }
            @{ Message = "Docker is already installed" }
            @{ Message = "No default user configured" }
        ) {
            Mock Install-WslDevStack { throw "Distribution 'Debian': $Message" }

            { Invoke-WslManager -Command "setup-dev-stack" -Name "Debian" } | Should -Throw "*$Message*"
        }

        It "Should cancel when selection is cancelled" {
            Mock Test-RunningInCIorTestEnvironment { $false }
            Mock Write-Host {}
            Mock Read-SpectreSelection { $null }
            Mock Install-WslDevStack { $true }

            Invoke-WslManager -Command "setup-dev-stack"

            Should -Invoke Write-Host -ParameterFilter { $Object -like "*cancel*" }
            Should -Invoke Install-WslDevStack -Times 0
        }
    }

    Context "When called with a removed setup command" {
        It "Should reject '<Removed>'" -ForEach @(
            @{ Removed = "setup-docker" }
            @{ Removed = "setup-podman" }
            @{ Removed = "setup-devpod" }
        ) {
            { Invoke-WslManager -Command $Removed -Name "Debian" } | Should -Throw "*does not belong to the set*"
        }
    }

    Context "When called with 'sync-ssh-config' argument" {
        BeforeEach {
            Mock Get-WslDistroList {
                @(
                    [PSCustomObject]@{ Name = "Debian"; State = "Running"; Version = 2; IsDefault = $true },
                    [PSCustomObject]@{ Name = "Ubuntu"; State = "Stopped"; Version = 2; IsDefault = $false }
                )
            } -ParameterFilter { $Detailed }
        }

        It "Should call Invoke-WslSyncSshConfig when Name is provided" {
            Mock Invoke-WslSyncSshConfig { $true }

            Invoke-WslManager -Command "sync-ssh-config" -Name "Debian"

            Should -Invoke Invoke-WslSyncSshConfig -ParameterFilter {
                $DistroName -eq "Debian" -and
                $Confirm -eq $false
            }
        }

        It "Should display success message after SSH setup" {
            Mock Write-Host {}
            Mock Invoke-WslSyncSshConfig { $true }

            Invoke-WslManager -Command "sync-ssh-config" -Name "Ubuntu"

            Should -Invoke Write-Host -ParameterFilter { $Object -like "*Successfully synced SSH config*" }
        }

        It "Should prompt for distribution when Name is not provided" {
            Mock Test-RunningInCIorTestEnvironment { $false }
            Mock Write-Host {}
            Mock Read-SpectreSelection { "Debian" }
            Mock Invoke-WslSyncSshConfig { $true }

            Invoke-WslManager -Command "sync-ssh-config"

            Should -Invoke Read-SpectreSelection -Times 1
            Should -Invoke Invoke-WslSyncSshConfig -ParameterFilter { $DistroName -eq "Debian" }
        }

        It "Should cancel when selection is cancelled" {
            Mock Test-RunningInCIorTestEnvironment { $false }
            Mock Write-Host {}
            Mock Read-SpectreSelection { $null }
            Mock Invoke-WslSyncSshConfig { $true }

            Invoke-WslManager -Command "sync-ssh-config"

            Should -Invoke Write-Host -ParameterFilter { $Object -like "*cancel*" }
            Should -Invoke Invoke-WslSyncSshConfig -Times 0
        }
    }

    Context "When called with 'setup-proxy' argument" {
        BeforeEach {
            Mock Get-WslDistroList {
                @(
                    [PSCustomObject]@{ Name = "Debian"; State = "Running"; Version = 2; IsDefault = $true },
                    [PSCustomObject]@{ Name = "Ubuntu"; State = "Stopped"; Version = 2; IsDefault = $false }
                )
            } -ParameterFilter { $Detailed }
        }

        It "Should prompt for distribution when Name is not provided" {
            Mock Test-RunningInCIorTestEnvironment { $false }
            Mock Write-Host {}
            Mock Read-SpectreSelection { "Debian" }
            Mock Install-WslProxy { $true }

            Invoke-WslManager -Command "setup-proxy"

            Should -Invoke Read-SpectreSelection -Times 1
            Should -Invoke Install-WslProxy -ParameterFilter { $DistroName -eq "Debian" }
        }

        It "Should call Install-WslProxy when Name is provided" {
            Mock Write-Host {}
            Mock Install-WslProxy { $true }

            Invoke-WslManager -Command "setup-proxy" -Name "Debian"

            Should -Invoke Install-WslProxy -ParameterFilter {
                $DistroName -eq "Debian" -and
                $Confirm -eq $false
            }
        }

        It "Should display success message after proxy configuration" {
            Mock Write-Host {}
            Mock Install-WslProxy { $true }

            Invoke-WslManager -Command "setup-proxy" -Name "Ubuntu"

            Should -Invoke Write-Host -ParameterFilter { $Object -like "*Successfully configured proxy*" }
        }

        It "Should propagate errors from Install-WslProxy" {
            Mock Write-Host {}
            Mock Install-WslProxy { throw "Proxy configuration failed: Prerequisite check failed." }

            { Invoke-WslManager -Command "setup-proxy" -Name "Debian" } | Should -Throw "*Prerequisite check failed*"
        }

        It "Should cancel when selection is cancelled" {
            Mock Test-RunningInCIorTestEnvironment { $false }
            Mock Write-Host {}
            Mock Read-SpectreSelection { $null }
            Mock Install-WslProxy { $true }

            Invoke-WslManager -Command "setup-proxy"

            Should -Invoke Write-Host -ParameterFilter { $Object -like "*cancel*" }
            Should -Invoke Install-WslProxy -Times 0
        }
    }

    Context "When called with 'setup-ca' argument" {
        BeforeAll {
            . "$PSScriptRoot\..\..\test\bin\lib\TestCertificate.ps1"
            $script:caRoot = Get-TestRootCertificate -Subject "CN=Contoso Root CA"
        }

        BeforeEach {
            Mock Write-Host {}
            Mock Write-Success {}
            Mock Get-CorporateRootCertificate { @($script:caRoot) }
            Mock Install-WslCaCertificate {}
            Mock Remove-WslCaCertificate {}
        }

        It "Should install the certificates matching -Subject into the named distribution" {
            Invoke-WslManager -Command "setup-ca" -Name "Debian" -Subject "*Contoso*"

            Should -Invoke Get-CorporateRootCertificate -ParameterFilter { $Subject -eq "*Contoso*" }
            Should -Invoke Install-WslCaCertificate -ParameterFilter {
                $DistroName -eq "Debian" -and $Certificate[0].Thumbprint -eq $script:caRoot.Thumbprint
            }
        }

        It "Should install the roots found for -Url into the named distribution" {
            Mock Get-UrlRootCertificate { @($script:caRoot) }

            Invoke-WslManager -Command "setup-ca" -Name "Debian" -Url "https://www.google.com"

            Should -Invoke Get-UrlRootCertificate -ParameterFilter { $Url -eq "https://www.google.com" }
            Should -Invoke Install-WslCaCertificate -ParameterFilter { $DistroName -eq "Debian" }
        }

        It "Should remove the managed certificates with -Remove" {
            Invoke-WslManager -Command "setup-ca" -Name "Debian" -Remove

            Should -Invoke Remove-WslCaCertificate -ParameterFilter { $DistroName -eq "Debian" }
            Should -Invoke Install-WslCaCertificate -Times 0
        }
    }

    Context "When called with 'repair-interop' argument" {
        BeforeEach {
            Mock Get-WslDistroList {
                @(
                    [PSCustomObject]@{ Name = "Debian"; State = "Running"; Version = 2; IsDefault = $true },
                    [PSCustomObject]@{ Name = "Ubuntu"; State = "Stopped"; Version = 2; IsDefault = $false }
                )
            } -ParameterFilter { $Detailed }
            Mock Write-Host {}
            Mock Set-WslConf {}
            Mock Stop-WslDistro {}
        }

        It "Should prompt for distribution when Name is not provided" {
            Mock Test-RunningInCIorTestEnvironment { $false }
            Mock Read-SpectreSelection { "Debian" }
            Mock Test-WslInteropConfigured { $false }

            Invoke-WslManager -Command "repair-interop"

            Should -Invoke Read-SpectreSelection -Times 1
            Should -Invoke Set-WslConf -ParameterFilter { $DistroName -eq "Debian" }
        }

        It "Should call repair when Name is provided" {
            Mock Test-WslInteropConfigured { $false }

            Invoke-WslManager -Command "repair-interop" -Name "Debian"

            Should -Invoke Set-WslConf -ParameterFilter { $DistroName -eq "Debian" }
        }

        It "Should skip when interop is already configured" {
            Mock Test-WslInteropConfigured { $true }

            Invoke-WslManager -Command "repair-interop" -Name "Debian"

            Should -Invoke Test-WslInteropConfigured -ParameterFilter { $DistroName -eq "Debian" }
            Should -Invoke Set-WslConf -Times 0
        }

        It "Should cancel when selection is cancelled" {
            Mock Test-RunningInCIorTestEnvironment { $false }
            Mock Read-SpectreSelection { $null }
            Mock Test-WslInteropConfigured { $false }

            Invoke-WslManager -Command "repair-interop"

            Should -Invoke Write-Host -ParameterFilter { $Object -like "*cancel*" }
            Should -Invoke Set-WslConf -Times 0
        }
    }

    Context "When called with 'terminate' argument" {
        BeforeEach {
            Mock Test-RunningInCIorTestEnvironment { $false }
            Mock Test-WslDistroRunning { $true }
            Mock Get-WslDistroList {
                @(
                    [PSCustomObject]@{ Name = "Debian"; State = "Running"; Version = 2; IsDefault = $true },
                    [PSCustomObject]@{ Name = "Ubuntu"; State = "Running"; Version = 2; IsDefault = $false }
                )
            } -ParameterFilter { $Detailed }
            Mock Write-Host {}
            Mock Stop-WslDistro {}
            Mock Read-SpectreText { "y" }
        }

        It "Should prompt for distribution selection when Name is not provided" {
            Mock Read-SpectreSelection { "Debian" }

            Invoke-WslManager -Command "terminate"

            Should -Invoke Read-SpectreSelection -Times 1
            Should -Invoke Stop-WslDistro -ParameterFilter { $Name -eq "Debian" }
        }

        It "Should ask y/N with No as the Enter default before terminating" {
            Mock Read-SpectreSelection { "Debian" }

            Invoke-WslManager -Command "terminate"

            Should -Invoke Read-SpectreText -Times 1 -ParameterFilter {
                $Message -like "*Debian*" -and $DefaultAnswer -ceq "N" -and $Choices[1] -ceq "N"
            }
        }

        It "Should not terminate when confirmation is denied" {
            Mock Read-SpectreSelection { "Debian" }
            Mock Read-SpectreText { "n" }

            Invoke-WslManager -Command "terminate"

            Should -Invoke Stop-WslDistro -Times 0
            Should -Invoke Write-Host -ParameterFilter { $Object -like "*Cancelled*" }
        }

        It "Should not ask for confirmation when the name is given" {
            Invoke-WslManager -Command "terminate" -Name "Debian"

            Should -Invoke Read-SpectreText -Times 0
            Should -Invoke Stop-WslDistro -ParameterFilter { $Name -eq "Debian" }
        }

        It "Should display available distributions" {
            Mock Show-WslDistroTable {}
            Mock Read-SpectreSelection { "Debian" }

            Invoke-WslManager -Command "terminate"

            Should -Invoke Show-WslDistroTable -Times 1
        }

        It "Should call Stop-WslDistro when Name is provided" {
            Mock Read-SpectreSelection { "Ubuntu" }

            Invoke-WslManager -Command "terminate" -Name "Debian"

            Should -Invoke Read-SpectreSelection -Times 0
            Should -Invoke Stop-WslDistro -ParameterFilter {
                $Name -eq "Debian" -and $Confirm -eq $false
            }
        }

        It "Should cancel when selection is cancelled" {
            Mock Read-SpectreSelection { $null }

            Invoke-WslManager -Command "terminate"

            Should -Invoke Write-Host -ParameterFilter { $Object -like "*cancel*" }
            Should -Invoke Stop-WslDistro -Times 0
        }

        It "Should warn when no distributions exist" {
            Mock Get-WslDistroList { @() } -ParameterFilter { $Detailed }
            Mock Write-WarningMsg {}

            Invoke-WslManager -Command "terminate"

            Should -Invoke Write-WarningMsg -ParameterFilter { $Message -like "*No running * distributions*" }
            Should -Invoke Stop-WslDistro -Times 0
        }

        It "Should handle terminate errors gracefully" {
            Mock Read-SpectreSelection { "Debian" }
            Mock Stop-WslDistro { throw "Failed to terminate distribution" }

            { Invoke-WslManager -Command "terminate" } | Should -Throw "*Failed to terminate*"
        }
    }

    Context "When called with 'shell' argument" {
        BeforeEach {
            Mock Get-WslDistroList {
                @(
                    [PSCustomObject]@{ Name = "Debian"; State = "Running"; Version = 2; IsDefault = $true },
                    [PSCustomObject]@{ Name = "Ubuntu"; State = "Stopped"; Version = 2; IsDefault = $false }
                )
            } -ParameterFilter { $Detailed }
            Mock Write-Host {}
            Mock Open-WslDistroShell {}
            Mock Start-Sleep {}
        }

        It "Should open the named distribution without prompting" {
            Mock Test-RunningInCIorTestEnvironment { $false }
            Mock Read-SpectreSelection { "Ubuntu" }

            Invoke-WslManager -Command "shell" -Name "Debian"

            Should -Invoke Read-SpectreSelection -Times 0
            Should -Invoke Open-WslDistroShell -ParameterFilter { $Name -eq "Debian" }
        }

        It "Should prompt for a distribution and open it" {
            Mock Test-RunningInCIorTestEnvironment { $false }
            Mock Read-SpectreSelection { "Ubuntu" }

            Invoke-WslManager -Command "shell"

            Should -Invoke Read-SpectreSelection -Times 1
            Should -Invoke Open-WslDistroShell -ParameterFilter { $Name -eq "Ubuntu" }
            Should -Invoke Write-Host -ParameterFilter { $Object -like "*Opened terminal*Ubuntu*" }
        }

        <#
        @need test: Invoke-WslManager.When called with 'shell' argument.Should open nothing when the picker goes back
        :id: TEST_WSL_PICKER_BACK_RUNS_NOTHING
        :tests: REQ_WSL_PICKER
        @endneed
        #>
        It "Should open nothing when the picker goes back" {
            Mock Test-RunningInCIorTestEnvironment { $false }
            Mock Read-SpectreSelection { "Back to main menu" }

            Invoke-WslManager -Command "shell"

            Should -Invoke Open-WslDistroShell -Times 0
        }

        It "Should warn and open nothing in CI without a name" {
            Mock Test-RunningInCIorTestEnvironment { $true }
            Mock Read-SpectreSelection { "Ubuntu" }
            Mock Write-WarningMsg {}

            Invoke-WslManager -Command "shell"

            Should -Invoke Write-WarningMsg -ParameterFilter { $Message -like "*-Name*" }
            Should -Invoke Read-SpectreSelection -Times 0
            Should -Invoke Open-WslDistroShell -Times 0
        }
    }

    Context "When the TUI selects 'Refresh list'" {
        BeforeEach {
            Mock Test-RunningInCIorTestEnvironment { $false }
            Mock Get-WslDistroList {
                @([PSCustomObject]@{ Name = "Debian"; State = "Running"; Version = 2; IsDefault = $true })
            } -ParameterFilter { $Detailed }
            Mock Clear-Host {}
            Mock Read-Host {}
            Mock Show-WslDistroTable { "mocked-table" }
            Mock Get-WslManagerPanel {}
            $script:callCount = 0
            Mock Show-WslMenu {
                $script:callCount++
                if ($script:callCount -eq 1) { "refresh" }
                else { "quit" }
            }
        }

        <#
        @need test: Invoke-WslManager.When the TUI selects 'Refresh list'.Should redraw with a freshly fetched list and no continue pause
        :id: TEST_WSL_MENU_LOOP_REFRESH_NO_PAUSE
        :tests: REQ_WSL_MENU_LOOP
        @endneed
        #>
        It "Should redraw with a freshly fetched list and no continue pause" {
            Invoke-WslManager

            Should -Invoke Get-WslDistroList -Times 2 -Exactly
            Should -Invoke Get-WslManagerPanel -Times 2 -Exactly
            Should -Invoke Read-Host -Times 0
        }
    }

    Context "When called with 'compact' argument" {
        BeforeEach {
            Mock Get-WslDistroList {
                @(
                    [PSCustomObject]@{ Name = "Debian"; State = "Running"; Version = 2; IsDefault = $true }
                )
            } -ParameterFilter { $Detailed }
            Mock Write-Host {}
            Mock Invoke-CompactDistro {}
        }

        It "Should call Invoke-CompactDistro with the given name" {
            # Arrange
            Mock Read-SpectreSelection { "Ubuntu" }

            # Act
            Invoke-WslManager -Command "compact" -Name "Debian"

            # Assert
            Should -Invoke Invoke-CompactDistro -Times 1 -ParameterFilter { $Name -eq "Debian" }
            Should -Invoke Read-SpectreSelection -Times 0
        }
    }

    Context "When called with 'shutdown' argument" {
        BeforeEach {
            Mock Get-WslDistroList {
                @(
                    [PSCustomObject]@{ Name = "Debian"; State = "Running"; Version = 2; IsDefault = $true },
                    [PSCustomObject]@{ Name = "Ubuntu"; State = "Stopped"; Version = 2; IsDefault = $false }
                )
            } -ParameterFilter { $Detailed }
            Mock Write-Host {}
            Mock Stop-WslSubsystem {}
        }

        It "Should ask for confirmation naming the running distributions" {
            Mock Test-RunningInCIorTestEnvironment { $false }
            Mock Read-SpectreText { "y" }

            Invoke-WslManager -Command "shutdown"

            Should -Invoke Read-SpectreText -Times 1 -ParameterFilter {
                $Message -like "*Debian*" -and $Message -notlike "*Ubuntu*" -and $DefaultAnswer -ceq "N" -and $Choices[1] -ceq "N"
            }
            Should -Invoke Stop-WslSubsystem -Times 1
        }

        It "Should not shut down when confirmation is denied" {
            Mock Test-RunningInCIorTestEnvironment { $false }
            Mock Read-SpectreText { "n" }

            Invoke-WslManager -Command "shutdown"

            Should -Invoke Stop-WslSubsystem -Times 0
            Should -Invoke Write-Host -ParameterFilter { $Object -like "*Cancelled*" }
        }

        It "Should shut down without prompting in CI" {
            Mock Test-RunningInCIorTestEnvironment { $true }
            Mock Read-SpectreText { "n" }

            Invoke-WslManager -Command "shutdown"

            Should -Invoke Read-SpectreText -Times 0
            Should -Invoke Stop-WslSubsystem -Times 1
        }
    }
}
