<#
.DESCRIPTION
    Pester tests for commands.ps1
#>

param()

BeforeAll {
    . "$PSScriptRoot\..\..\test\bin\lib\TestIsolation.ps1"
    Start-SutIsolation

    # Stub PwshSpectreConsole commands used by commands.ps1
    function Format-SpectreTable { param($Border, $Color, $Title, [switch]$AllowMarkup, [switch]$Expand) process { $null = $Border, $Color, $Title, $AllowMarkup, $Expand; $_ } }
    function Read-SpectreSelection { param($Message, $Choices, $PageSize, [switch]$EnableSearch) $null = $Message, $Choices, $PageSize, $EnableSearch }
    function Read-SpectreText { param($Message, $DefaultAnswer, $Choices) $null = $Message, $DefaultAnswer, $Choices }
    function Get-SpectreEscapedText { param($Text) $Text }

    . "$PSScriptRoot\commands.ps1"

    # Every drawn distribution table reads the WSL version for its title (SC-068).
    Mock Get-WslPlatformVersion { "3.0.1.0" }
}

AfterAll {
    Stop-SutIsolation
}

Describe "Show-WslDistroTable" {
    BeforeEach {
        Mock Get-WslPlatformVersion { "3.0.1.0" }
    }

    Context "Arch column" {
        <#
        @need test: Show-WslDistroTable.Arch column.Should show architecture 1 as the plain number in the Arch column
        :id: TEST_WSL_TABLE_ARCH_1
        :tests: REQ_WSL_TABLE
        @endneed
        #>
        <#
        @need test: Show-WslDistroTable.Arch column.Should show architecture 2 as the plain number in the Arch column
        :id: TEST_WSL_TABLE_ARCH_2
        :tests: REQ_WSL_TABLE
        @endneed
        #>
        It "Should show architecture <Version> as the plain number in the Arch column" -ForEach @(
            @{ Version = 1 }
            @{ Version = 2 }
        ) {
            $distros = @(
                [PSCustomObject]@{ Name = "Debian"; State = "Running"; Version = $Version; IsDefault = $true }
            )

            $rows = @(Show-WslDistroTable -Distros $distros)

            $rows[0].Arch | Should -Be "$Version"
            $rows[0].PSObject.Properties.Name | Should -Not -Contain "Version"
        }
    }

    Context "Columns" {
        <#
        @need test: Show-WslDistroTable.Columns.Should show number name state and default marker of each distribution
        :id: TEST_WSL_TABLE_COLUMNS
        :tests: REQ_WSL_TABLE
        @endneed
        #>
        It "Should show number name state and default marker of each distribution" {
            # Arrange
            $distros = @(
                [PSCustomObject]@{ Name = "Debian"; State = "Running"; Version = 2; IsDefault = $true }
                [PSCustomObject]@{ Name = "Ubuntu"; State = "Stopped"; Version = 2; IsDefault = $false }
            )

            # Act
            $rows = @(Show-WslDistroTable -Distros $distros)

            # Assert
            $rows[0].'#' | Should -Be 1
            $rows[0].Name | Should -Be "Debian"
            $rows[0].State | Should -BeLike "*Running*"
            $rows[0].Default | Should -BeLike "*[*]*"
            $rows[1].'#' | Should -Be 2
            $rows[1].Name | Should -Be "Ubuntu"
            $rows[1].State | Should -BeLike "*Stopped*"
            $rows[1].Default | Should -BeNullOrEmpty
        }
    }

    Context "Title" {
        BeforeEach {
            Mock Format-SpectreTable { "mocked-table" }
            $script:oneDistro = @(
                [PSCustomObject]@{ Name = "Debian"; State = "Running"; Version = 2; IsDefault = $true }
            )
        }

        <#
        @need test: Show-WslDistroTable.Title.Should title the table with the WSL version
        :id: TEST_WSL_TABLE_TITLE_WSL_VERSION
        :tests: REQ_WSL_TABLE
        @endneed
        #>
        It "Should title the table with the WSL version" {
            Show-WslDistroTable -Distros $script:oneDistro

            Should -Invoke Format-SpectreTable -Times 1 -ParameterFilter { $Title -eq "WSL 3.0.1.0" }
        }

        <#
        @need test: Show-WslDistroTable.Title.Should title the table 'WSL (version unknown)' when the version cannot be read
        :id: TEST_WSL_TABLE_TITLE_VERSION_UNKNOWN
        :tests: REQ_WSL_TABLE
        @endneed
        #>
        It "Should title the table 'WSL (version unknown)' when the version cannot be read" {
            Mock Get-WslPlatformVersion { $null }

            Show-WslDistroTable -Distros $script:oneDistro

            Should -Invoke Format-SpectreTable -Times 1 -ParameterFilter { $Title -eq "WSL (version unknown)" }
        }

        It "Should not read the WSL version when there are no distributions" {
            Show-WslDistroTable -Distros @()

            Should -Invoke Get-WslPlatformVersion -Times 0
        }
    }

    Context "When distributions exist" {
        BeforeEach {
            Mock Format-SpectreTable { "mocked-table" }
        }

        It "Should call Format-SpectreTable with Rounded border, AllowMarkup and Expand" {
            $distros = @(
                [PSCustomObject]@{ Name = "Debian"; State = "Running"; Version = 2; IsDefault = $true }
            )

            Show-WslDistroTable -Distros $distros

            Should -Invoke Format-SpectreTable -ParameterFilter {
                $Border -eq "Rounded" -and $Color -eq "Cyan" -and $AllowMarkup -eq $true -and $Expand -eq $true
            }
        }

        It "Should fetch distros when not provided" {
            Mock Get-WslDistroList {
                @([PSCustomObject]@{ Name = "Debian"; State = "Running"; Version = 2; IsDefault = $true })
            } -ParameterFilter { $Detailed }

            Show-WslDistroTable

            Should -Invoke Get-WslDistroList -ParameterFilter { $Detailed -eq $true } -Times 1
            Should -Invoke Format-SpectreTable -Times 1
        }

        It "Should use provided distros without fetching" {
            Mock Get-WslDistroList {}
            $distros = @(
                [PSCustomObject]@{ Name = "Ubuntu"; State = "Stopped"; Version = 2; IsDefault = $false }
            )

            Show-WslDistroTable -Distros $distros

            Should -Invoke Get-WslDistroList -Times 0
            Should -Invoke Format-SpectreTable -Times 1
        }
    }

    Context "When no distributions exist" {
        <#
        @need test: Show-WslDistroTable.When no distributions exist.Should return no-distributions message when empty
        :id: TEST_WSL_TABLE_NO_DISTROS
        :tests: REQ_WSL_TABLE
        @endneed
        #>
        It "Should return no-distributions message when empty" {
            $result = Show-WslDistroTable -Distros @()

            $result | Should -BeLike "*No WSL distributions*"
        }

        <#
        @need test: Show-WslDistroTable.When no distributions exist.Should return no-distributions message when fetched list is empty
        :id: TEST_WSL_TABLE_NO_DISTROS_FETCHED
        :tests: REQ_WSL_TABLE
        @endneed
        #>
        It "Should return no-distributions message when fetched list is empty" {
            Mock Get-WslDistroList { @() } -ParameterFilter { $Detailed }

            $result = Show-WslDistroTable

            $result | Should -BeLike "*No WSL distributions*"
        }

        It "Should not call Format-SpectreTable when empty" {
            Mock Format-SpectreTable {}

            Show-WslDistroTable -Distros @()

            Should -Invoke Format-SpectreTable -Times 0
        }
    }
}

Describe "Select-WslDistro" {
    BeforeAll {
        $script:twoDistros = @(
            [PSCustomObject]@{ Name = "Debian"; State = "Running"; Version = 2; IsDefault = $true },
            [PSCustomObject]@{ Name = "Ubuntu"; State = "Stopped"; Version = 2; IsDefault = $false }
        )
    }

    Context "When prompting interactively" {
        BeforeEach {
            Mock Test-RunningInCIorTestEnvironment { $false }
            Mock Write-Host {}
            Mock Write-WarningMsg {}
        }

        <#
        @need test: Select-WslDistro.When prompting interactively.Should offer the distro names as searchable choices
        :id: TEST_WSL_PICKER_SEARCHABLE_NAMES
        :tests: REQ_WSL_PICKER
        @endneed
        #>
        It "Should offer the distro names as searchable choices" {
            Mock Read-SpectreSelection { "Debian" }

            Select-WslDistro -Distros $script:twoDistros

            Should -Invoke Read-SpectreSelection -Times 1 -ParameterFilter {
                $Choices.Count -eq 3 -and $Choices[0] -eq "Debian" -and $Choices[1] -eq "Ubuntu" -and $EnableSearch -eq $true
            }
        }

        <#
        @need test: Select-WslDistro.When prompting interactively.Should offer 'Back to main menu' as the last choice
        :id: TEST_WSL_PICKER_BACK_LAST
        :tests: REQ_WSL_PICKER
        @endneed
        #>
        It "Should offer 'Back to main menu' as the last choice" {
            Mock Read-SpectreSelection { "Debian" }

            Select-WslDistro -Distros $script:twoDistros

            Should -Invoke Read-SpectreSelection -Times 1 -ParameterFilter {
                $Choices[-1] -eq "Back to main menu"
            }
        }

        <#
        @need test: Select-WslDistro.When prompting interactively.Should return null without echoing when 'Back to main menu' is chosen
        :id: TEST_WSL_PICKER_BACK_RETURNS_NOTHING
        :tests: REQ_WSL_PICKER
        @endneed
        #>
        It "Should return null without echoing when 'Back to main menu' is chosen" {
            Mock Write-Status {}
            Mock Read-SpectreSelection { "Back to main menu" }

            $result = Select-WslDistro -Distros $script:twoDistros

            $result | Should -BeNullOrEmpty
            Should -Invoke Write-Status -Times 0
        }

        <#
        @need test: Select-WslDistro.When prompting interactively.Should raise the went-back flag when 'Back to main menu' is chosen
        :id: TEST_WSL_MENU_LOOP_NO_PAUSE_AFTER_BACK
        :tests: REQ_WSL_MENU_LOOP, REQ_WSL_PICKER
        @endneed
        #>
        It "Should raise the went-back flag when 'Back to main menu' is chosen" {
            $script:WslSkipContinuePause = $false
            Mock Read-SpectreSelection { "Back to main menu" }

            Select-WslDistro -Distros $script:twoDistros

            $script:WslSkipContinuePause | Should -BeTrue
        }

        <#
        @need test: Select-WslDistro.When prompting interactively.Should leave the went-back flag down on a normal selection
        :id: TEST_WSL_MENU_LOOP_PAUSE_AFTER_SELECTION
        :tests: REQ_WSL_MENU_LOOP
        @endneed
        #>
        It "Should leave the went-back flag down on a normal selection" {
            $script:WslSkipContinuePause = $false
            Mock Write-Status {}
            Mock Read-SpectreSelection { "Debian" }

            Select-WslDistro -Distros $script:twoDistros

            $script:WslSkipContinuePause | Should -BeFalse
        }

        <#
        @need test: Select-WslDistro.When prompting interactively.Should return the selected distro name
        :id: TEST_WSL_PICKER_RETURNS_CHOICE
        :tests: REQ_WSL_PICKER
        @endneed
        #>
        It "Should return the selected distro name" {
            Mock Read-SpectreSelection { "Ubuntu" }

            $result = Select-WslDistro -Distros $script:twoDistros

            $result | Should -Be "Ubuntu"
        }

        <#
        @need test: Select-WslDistro.When prompting interactively.Should echo the selected distro name after the prompt closes
        :id: TEST_WSL_PICKER_ECHOES_CHOICE
        :tests: REQ_WSL_PICKER
        @endneed
        #>
        It "Should echo the selected distro name after the prompt closes" {
            Mock Write-Status {}
            Mock Read-SpectreSelection { "Ubuntu" }

            Select-WslDistro -Distros $script:twoDistros

            Should -Invoke Write-Status -Times 1 -ParameterFilter { $Message -like "*Selected*Ubuntu*" }
        }

        <#
        @need test: Select-WslDistro.When prompting interactively.Should echo exactly 'Selected distribution: Ubuntu'
        :id: TEST_WSL_PICKER_ECHO_TEXT
        :tests: REQ_WSL_PICKER
        @endneed
        #>
        It "Should echo exactly 'Selected distribution: Ubuntu'" {
            # Arrange
            Mock Write-Status {}
            Mock Read-SpectreSelection { "Ubuntu" }

            # Act
            Select-WslDistro -Distros $script:twoDistros

            # Assert
            Should -Invoke Write-Status -Times 1 -Exactly -ParameterFilter { $Message -ceq "Selected distribution: Ubuntu" }
        }

        It "Should return null and warn when the prompt is cancelled" {
            Mock Read-SpectreSelection { $null }

            $result = Select-WslDistro -Distros $script:twoDistros

            $result | Should -BeNullOrEmpty
            Should -Invoke Write-WarningMsg -ParameterFilter { $Message -like "*Cancelling*" }
        }

        It "Should not call Read-Host" {
            Mock Read-Host {}
            Mock Read-SpectreSelection { "Debian" }

            Select-WslDistro -Distros $script:twoDistros

            Should -Invoke Read-Host -Times 0
        }
    }

    Context "When in CI without a pre-provided selection" {
        BeforeEach {
            Mock Test-RunningInCIorTestEnvironment { $true }
            Mock Write-WarningMsg {}
            Mock Read-SpectreSelection { "Debian" }
        }

        <#
        @need test: Select-WslDistro.When in CI without a pre-provided selection.Should return null without prompting
        :id: TEST_WSL_NO_PROMPT_NO_PICKER
        :tests: REQ_WSL_NO_PROMPT
        @endneed
        #>
        It "Should return null without prompting" {
            $result = Select-WslDistro -Distros $script:twoDistros

            $result | Should -BeNullOrEmpty
            Should -Invoke Read-SpectreSelection -Times 0
        }

        <#
        @need test: Select-WslDistro.When in CI without a pre-provided selection.Should warn that -Name must be provided
        :id: TEST_WSL_NO_PROMPT_WARNS_PROVIDE_NAME
        :tests: REQ_WSL_NO_PROMPT
        @endneed
        #>
        It "Should warn that -Name must be provided" {
            Select-WslDistro -Distros $script:twoDistros

            Should -Invoke Write-WarningMsg -ParameterFilter { $Message -like "*CI*" -and $Message -like "*-Name*" }
        }
    }

    Context "When selection is pre-provided" {
        BeforeEach {
            Mock Read-SpectreSelection { "Debian" }
            Mock Write-Host {}
        }

        <#
        @need test: Select-WslDistro.When selection is pre-provided.Should resolve a number without prompting
        :id: TEST_WSL_CLI_DISTRO_BY_NUMBER
        :tests: REQ_WSL_CLI_DISTRO
        @endneed
        #>
        It "Should resolve a number without prompting" {
            $result = Select-WslDistro -Selection "2" -Distros $script:twoDistros

            $result | Should -Be "Ubuntu"
            Should -Invoke Read-SpectreSelection -Times 0
        }

        <#
        @need test: Select-WslDistro.When selection is pre-provided.Should return a name without prompting
        :id: TEST_WSL_CLI_DISTRO_BY_NAME
        :tests: REQ_WSL_CLI_DISTRO
        @endneed
        #>
        It "Should return a name without prompting" {
            $result = Select-WslDistro -Selection "Debian" -Distros $script:twoDistros

            $result | Should -Be "Debian"
            Should -Invoke Read-SpectreSelection -Times 0
        }

        <#
        @need test: Select-WslDistro.When selection is pre-provided.Should return null for an out-of-range number
        :id: TEST_WSL_CLI_DISTRO_NUMBER_OUT_OF_RANGE
        :tests: REQ_WSL_CLI_DISTRO
        @endneed
        #>
        It "Should return null for an out-of-range number" {
            $result = Select-WslDistro -Selection "99" -Distros $script:twoDistros

            $result | Should -BeNullOrEmpty
            Should -Invoke Write-Host -ParameterFilter { $Object -like "*Invalid selection*" }
        }

        <#
        @need test: Select-WslDistro.When selection is pre-provided.Should return null for a name not in the list
        :id: TEST_WSL_CLI_DISTRO_UNKNOWN_NAME
        :tests: REQ_WSL_CLI_DISTRO
        @endneed
        #>
        It "Should return null for a name not in the list" {
            $result = Select-WslDistro -Selection "NonExistent" -Distros $script:twoDistros

            $result | Should -BeNullOrEmpty
            Should -Invoke Write-Host -ParameterFilter { $Object -like "*not found*" }
        }

        <#
        @need test: Select-WslDistro.When selection is pre-provided.Should refuse the number 0 and name the valid range
        :id: TEST_WSL_CLI_DISTRO_NAMES_VALID_RANGE
        :tests: REQ_WSL_CLI_DISTRO
        @endneed
        #>
        It "Should refuse the number 0 and name the valid range" {
            # Arrange
            Mock Write-ErrorMsg {}

            # Act
            $result = Select-WslDistro -Selection "0" -Distros $script:twoDistros

            # Assert
            $result | Should -BeNullOrEmpty
            Should -Invoke Write-ErrorMsg -Times 1 -Exactly -ParameterFilter { $Message -ceq "Invalid selection number. Must be between 1 and 2." }
        }

        <#
        @need test: Select-WslDistro.When selection is pre-provided.Should refuse an unknown name with the exact not-found message
        :id: TEST_WSL_CLI_DISTRO_NOT_FOUND_TEXT
        :tests: REQ_WSL_CLI_DISTRO
        @endneed
        #>
        It "Should refuse an unknown name with the exact not-found message" {
            # Arrange
            Mock Write-ErrorMsg {}

            # Act
            $result = Select-WslDistro -Selection "NonExistent" -Distros $script:twoDistros

            # Assert
            $result | Should -BeNullOrEmpty
            Should -Invoke Write-ErrorMsg -Times 1 -Exactly -ParameterFilter { $Message -ceq "Distribution 'NonExistent' not found." }
        }

        <#
        @need test: Select-WslDistro.When selection is pre-provided.Should resolve a number against a fetched list
        :id: TEST_WSL_CLI_DISTRO_NUMBER_IN_FETCHED_LIST
        :tests: REQ_WSL_CLI_DISTRO
        @endneed
        #>
        It "Should resolve a number against a fetched list" {
            Mock Get-WslDistroList { $script:twoDistros } -ParameterFilter { $Detailed }

            $result = Select-WslDistro -Selection "2"

            $result | Should -Be "Ubuntu"
        }
    }

    Context "When no distributions exist" {
        BeforeEach {
            Mock Write-WarningMsg {}
        }

        It "Should return null and warn" {
            Mock Get-WslDistroList { @() } -ParameterFilter { $Detailed }

            $result = Select-WslDistro

            $result | Should -BeNullOrEmpty
            Should -Invoke Write-WarningMsg -ParameterFilter { $Message -like "*No WSL distributions*" }
        }

        It "Should return null when pre-fetched list is empty" {
            $result = Select-WslDistro -Distros @()

            $result | Should -BeNullOrEmpty
            Should -Invoke Write-WarningMsg -ParameterFilter { $Message -like "*No WSL distributions*" }
        }
    }

    Context "Table display logic" {
        BeforeEach {
            Mock Test-RunningInCIorTestEnvironment { $false }
            Mock Format-SpectreTable { "mocked-table" }
            Mock Read-SpectreSelection { "Debian" }
        }

        It "Should show the table when Distros are not pre-fetched" {
            Mock Get-WslDistroList { $script:twoDistros } -ParameterFilter { $Detailed }

            Select-WslDistro

            Should -Invoke Format-SpectreTable -Times 1
        }

        It "Should not show the table when Distros are pre-fetched" {
            Select-WslDistro -Distros $script:twoDistros

            Should -Invoke Format-SpectreTable -Times 0
        }

        It "Should not call Get-WslDistroList when Distros are pre-fetched" {
            Mock Get-WslDistroList {}

            Select-WslDistro -Distros $script:twoDistros

            Should -Invoke Get-WslDistroList -Times 0
        }
    }
}

Describe "Confirm-DestructiveAction" {
    Context "When prompting interactively" {
        BeforeEach {
            Mock Test-RunningInCIorTestEnvironment { $false }
        }

        <#
        @need test: Confirm-DestructiveAction.When prompting interactively.Should ask with the action text and offer y/N with No as the Enter default
        :id: TEST_WSL_CONFIRM_ASKS_Y_N
        :tests: REQ_WSL_CONFIRM
        @endneed
        #>
        It "Should ask with the action text and offer y/N with No as the Enter default" {
            Mock Read-SpectreText { "y" }

            Confirm-DestructiveAction -Action "Remove distribution Ubuntu."

            Should -Invoke Read-SpectreText -Times 1 -ParameterFilter {
                $Message -like "Remove distribution Ubuntu.*" -and
                $Choices.Count -eq 2 -and $Choices[0] -ceq "y" -and $Choices[1] -ceq "N" -and
                $DefaultAnswer -ceq "N"
            }
        }

        <#
        @need test: Confirm-DestructiveAction.When prompting interactively.Should escape Spectre markup in the action text
        :id: TEST_WSL_CONFIRM_ESCAPES_BRACKETS
        :tests: REQ_WSL_CONFIRM
        @endneed
        #>
        It "Should escape Spectre markup in the action text" {
            Mock Get-SpectreEscapedText { "ESCAPED" }
            Mock Read-SpectreText { "y" }

            Confirm-DestructiveAction -Action "Remove distribution x[red]y[/]."

            Should -Invoke Get-SpectreEscapedText -Times 1 -ParameterFilter { $Text -like "*x[[]red[]]y*" }
            Should -Invoke Read-SpectreText -Times 1 -ParameterFilter { $Message -eq "ESCAPED" }
        }

        <#
        @need test: Confirm-DestructiveAction.When prompting interactively.Should return true on 'y'
        :id: TEST_WSL_CONFIRM_YES_LOWER
        :tests: REQ_WSL_CONFIRM
        @endneed
        #>
        <#
        @need test: Confirm-DestructiveAction.When prompting interactively.Should return true on 'Y'
        :id: TEST_WSL_CONFIRM_YES_UPPER
        :tests: REQ_WSL_CONFIRM
        @endneed
        #>
        It "Should return true on '<_>'" -ForEach @("y", "Y") {
            $script:typedAnswer = $_
            Mock Read-SpectreText { $script:typedAnswer }

            Confirm-DestructiveAction -Action "Shut down WSL." | Should -BeTrue
        }

        <#
        @need test: Confirm-DestructiveAction.When prompting interactively.Should return false on 'n'
        :id: TEST_WSL_CONFIRM_NO_LOWER
        :tests: REQ_WSL_CONFIRM
        @endneed
        #>
        <#
        @need test: Confirm-DestructiveAction.When prompting interactively.Should return false on 'N'
        :id: TEST_WSL_CONFIRM_NO_UPPER
        :tests: REQ_WSL_CONFIRM
        @endneed
        #>
        It "Should return false on '<_>'" -ForEach @("n", "N") {
            $script:typedAnswer = $_
            Mock Read-SpectreText { $script:typedAnswer }

            Confirm-DestructiveAction -Action "Shut down WSL." | Should -BeFalse
        }

        <#
        @need test: Confirm-DestructiveAction.When prompting interactively.Should return false when the prompt is cancelled
        :id: TEST_WSL_CONFIRM_CANCEL_IS_NO
        :tests: REQ_WSL_CONFIRM
        @endneed
        #>
        It "Should return false when the prompt is cancelled" {
            Mock Read-SpectreText { $null }

            Confirm-DestructiveAction -Action "Shut down WSL." | Should -BeFalse
        }

        <#
        @need test: Confirm-DestructiveAction.When prompting interactively.Should return false on any answer other than y
        :id: TEST_WSL_CONFIRM_OTHER_ANSWER_IS_NO
        :tests: REQ_WSL_CONFIRM
        @endneed
        #>
        It "Should return false on any answer other than y" {
            # Arrange
            Mock Read-SpectreText { "yes" }

            # Act
            $result = Confirm-DestructiveAction -Action "Shut down WSL."

            # Assert
            $result | Should -BeFalse
        }
    }

    Context "When in CI" {
        <#
        @need test: Confirm-DestructiveAction.When in CI.Should return true without prompting
        :id: TEST_WSL_NO_PROMPT_CONFIRM_IS_YES
        :tests: REQ_WSL_NO_PROMPT
        @endneed
        #>
        It "Should return true without prompting" {
            Mock Test-RunningInCIorTestEnvironment { $true }
            Mock Read-SpectreText { "n" }

            Confirm-DestructiveAction -Action "Shut down WSL." | Should -BeTrue
            Should -Invoke Read-SpectreText -Times 0
        }
    }
}

Describe "Invoke-WslCommand" {
    Context "When dispatching commands" {
        <#
        @need test: Invoke-WslCommand.When dispatching commands.Should dispatch 'list' to Show-WslDistroTable
        :id: TEST_WSL_CLI_COMMAND_DISPATCH_LIST
        :tests: REQ_WSL_CLI_COMMAND
        @endneed
        #>
        It "Should dispatch 'list' to Show-WslDistroTable" {
            Mock Show-WslDistroTable {}

            Invoke-WslCommand -Command "list"

            Should -Invoke Show-WslDistroTable -Times 1
        }

        <#
        @need test: Invoke-WslCommand.When dispatching commands.Should dispatch 'install' with Name parameter
        :id: TEST_WSL_CLI_COMMAND_DISPATCH_INSTALL
        :tests: REQ_WSL_CLI_COMMAND
        @endneed
        #>
        It "Should dispatch 'install' with Name parameter" {
            Mock Invoke-CreateDistro {}

            Invoke-WslCommand -Command "install" -Name "Debian"

            Should -Invoke Invoke-CreateDistro -ParameterFilter { $Name -eq "Debian" }
        }

        <#
        @need test: Invoke-WslCommand.When dispatching commands.Should dispatch 'clone' with SourceName and TargetName
        :id: TEST_WSL_CLI_COMMAND_DISPATCH_CLONE
        :tests: REQ_WSL_CLI_COMMAND
        @endneed
        #>
        It "Should dispatch 'clone' with SourceName and TargetName" {
            Mock Invoke-CloneDistro {}

            Invoke-WslCommand -Command "clone" -Name "Debian" -TargetName "Debian-Clone"

            Should -Invoke Invoke-CloneDistro -ParameterFilter { $SourceName -eq "Debian" -and $TargetName -eq "Debian-Clone" }
        }

        <#
        @need test: Invoke-WslCommand.When dispatching commands.Should dispatch 'remove' with Name
        :id: TEST_WSL_CLI_COMMAND_DISPATCH_REMOVE
        :tests: REQ_WSL_CLI_COMMAND
        @endneed
        #>
        It "Should dispatch 'remove' with Name" {
            Mock Invoke-RemoveDistro {}

            Invoke-WslCommand -Command "remove" -Name "Debian"

            Should -Invoke Invoke-RemoveDistro -ParameterFilter { $Name -eq "Debian" }
        }

        <#
        @need test: Invoke-WslCommand.When dispatching commands.Should dispatch 'update' with Name
        :id: TEST_WSL_CLI_COMMAND_DISPATCH_UPDATE
        :tests: REQ_WSL_CLI_COMMAND
        @endneed
        #>
        It "Should dispatch 'update' with Name" {
            Mock Invoke-UpdateDistro {}

            Invoke-WslCommand -Command "update" -Name "Debian"

            Should -Invoke Invoke-UpdateDistro -ParameterFilter { $Name -eq "Debian" }
        }

        <#
        @need test: Invoke-WslCommand.When dispatching commands.Should dispatch 'compact' with Name and Distros
        :id: TEST_WSL_CLI_COMMAND_DISPATCH_COMPACT
        :tests: REQ_WSL_CLI_COMMAND
        @endneed
        #>
        It "Should dispatch 'compact' with Name and Distros" {
            # Arrange
            Mock Invoke-CompactDistro {}
            $distros = @([PSCustomObject]@{ Name = "Debian"; State = "Running"; Version = 2; IsDefault = $true })

            # Act
            Invoke-WslCommand -Command "compact" -Name "Debian" -Distros $distros

            # Assert
            Should -Invoke Invoke-CompactDistro -Times 1 -ParameterFilter { $Name -eq "Debian" -and $null -ne $Distros }
        }

        <#
        @need test: Invoke-WslCommand.When dispatching commands.Should dispatch 'setup-user' with DistroName Username and Password
        :id: TEST_WSL_CLI_COMMAND_DISPATCH_SETUP_USER
        :tests: REQ_WSL_CLI_COMMAND
        @endneed
        #>
        It "Should dispatch 'setup-user' with DistroName Username and Password" {
            Mock Invoke-SetupUser {}

            Invoke-WslCommand -Command "setup-user" -Name "Debian" -Username "testuser" -Password "pass123"

            Should -Invoke Invoke-SetupUser -ParameterFilter { $DistroName -eq "Debian" -and $Username -eq "testuser" -and $Password -eq "pass123" }
        }

        <#
        @need test: Invoke-WslCommand.When dispatching commands.Should dispatch 'configure-wsl'
        :id: TEST_WSL_CLI_COMMAND_DISPATCH_CONFIGURE_WSL
        :tests: REQ_WSL_CLI_COMMAND
        @endneed
        #>
        It "Should dispatch 'configure-wsl'" {
            # Arrange
            Mock Invoke-ConfigureWslDefault {}

            # Act
            Invoke-WslCommand -Command "configure-wsl"

            # Assert
            Should -Invoke Invoke-ConfigureWslDefault -Times 1 -Exactly
        }

        <#
        @need test: Invoke-WslCommand.When dispatching commands.Should dispatch 'setup-proxy' with DistroName
        :id: TEST_WSL_CLI_COMMAND_DISPATCH_SETUP_PROXY
        :tests: REQ_WSL_CLI_COMMAND
        @endneed
        #>
        It "Should dispatch 'setup-proxy' with DistroName" {
            Mock Invoke-SetupProxy {}

            Invoke-WslCommand -Command "setup-proxy" -Name "Debian"

            Should -Invoke Invoke-SetupProxy -ParameterFilter { $DistroName -eq "Debian" }
        }

        <#
        @need test: Invoke-WslCommand.When dispatching commands.Should dispatch 'setup-ca' with DistroName and Subject
        :id: TEST_WSL_CLI_COMMAND_DISPATCH_SETUP_CA
        :tests: REQ_WSL_CLI_COMMAND
        @endneed
        #>
        It "Should dispatch 'setup-ca' with DistroName and Subject" {
            Mock Invoke-SetupCa {}

            Invoke-WslCommand -Command "setup-ca" -Name "Debian" -Subject "*Contoso*"

            Should -Invoke Invoke-SetupCa -ParameterFilter { $DistroName -eq "Debian" -and $Subject -eq "*Contoso*" -and -not $Remove }
        }

        It "Should dispatch 'setup-ca' with -Url" {
            Mock Invoke-SetupCa {}

            Invoke-WslCommand -Command "setup-ca" -Name "Debian" -Url "https://a.example.corp", "https://b.example.corp"

            Should -Invoke Invoke-SetupCa -ParameterFilter { $DistroName -eq "Debian" -and @($Url).Count -eq 2 }
        }

        It "Should dispatch 'setup-ca' with -Remove" {
            Mock Invoke-SetupCa {}

            Invoke-WslCommand -Command "setup-ca" -Name "Debian" -Remove

            Should -Invoke Invoke-SetupCa -ParameterFilter { $DistroName -eq "Debian" -and $Remove }
        }

        <#
        @need test: Invoke-WslCommand.When dispatching commands.Should dispatch 'setup-dev-stack' with DistroName
        :id: TEST_WSL_CLI_COMMAND_DISPATCH_SETUP_DEV_STACK
        :tests: REQ_WSL_CLI_COMMAND
        @endneed
        #>
        It "Should dispatch 'setup-dev-stack' with DistroName" {
            # Arrange
            Mock Write-Host {}
            Mock Install-WslDevStack { $true }

            # Act
            Invoke-WslCommand -Command "setup-dev-stack" -Name "d"

            # Assert
            Should -Invoke Install-WslDevStack -Times 1 -Exactly -ParameterFilter { $DistroName -eq "d" }
        }

        It "Should dispatch 'setup-dev-stack' with the default runtime podman and no Claude Code" {
            Mock Write-Host {}
            Mock Install-WslDevStack { $true }

            Invoke-WslCommand -Command "setup-dev-stack" -Name "d"

            Should -Invoke Install-WslDevStack -Times 1 -Exactly -ParameterFilter {
                $DistroName -eq "d" -and $Runtime -eq "podman" -and -not $ClaudeCode
            }
        }

        It "Should pass -Runtime docker and -ClaudeCode through 'setup-dev-stack'" {
            Mock Write-Host {}
            Mock Install-WslDevStack { $true }

            Invoke-WslCommand -Command "setup-dev-stack" -Name "d" -Runtime "docker" -ClaudeCode

            Should -Invoke Install-WslDevStack -Times 1 -Exactly -ParameterFilter {
                $DistroName -eq "d" -and $Runtime -eq "docker" -and $ClaudeCode
            }
        }

        It "Should pass -Username through 'setup-dev-stack'" {
            Mock Write-Host {}
            Mock Install-WslDevStack { $true }

            Invoke-WslCommand -Command "setup-dev-stack" -Name "d" -Username "alice"

            Should -Invoke Install-WslDevStack -Times 1 -Exactly -ParameterFilter {
                $DistroName -eq "d" -and $Username -eq "alice"
            }
        }

        It "Should pass -VarsFile through 'setup-dev-stack'" {
            # Arrange
            Mock Write-Host {}
            Mock Install-WslDevStack { $true }

            # Act
            Invoke-WslCommand -Command "setup-dev-stack" -Name "d" -VarsFile "C:\v.yml"

            # Assert
            Should -Invoke Install-WslDevStack -Times 1 -Exactly -ParameterFilter {
                $VarsFile -eq "C:\v.yml"
            }
        }

        It "Should pass no VarsFile without -VarsFile" {
            # Arrange
            Mock Write-Host {}
            Mock Install-WslDevStack { $true }

            # Act
            Invoke-WslCommand -Command "setup-dev-stack" -Name "d"

            # Assert
            Should -Invoke Install-WslDevStack -Times 1 -Exactly -ParameterFilter {
                -not $VarsFile
            }
        }

        It "Should reject the removed command '<Removed>'" -ForEach @(
            @{ Removed = "setup-docker" }
            @{ Removed = "setup-podman" }
            @{ Removed = "setup-devpod" }
        ) {
            $act = { Invoke-WslCommand -Command $Removed -Name "d" }

            $act | Should -Throw "*does not belong to the set*"
        }

        <#
        @need test: Invoke-WslCommand.When dispatching commands.Should reject a runtime other than podman or docker
        :id: TEST_WSL_CLI_COMMAND_DISPATCH_REFUSES_RUNTIME
        :tests: REQ_WSL_CLI_COMMAND
        @endneed
        #>
        It "Should reject a runtime other than podman or docker" {
            Mock Install-WslDevStack { $true }

            $act = { Invoke-WslCommand -Command "setup-dev-stack" -Name "d" -Runtime "containerd" }

            $act | Should -Throw "*does not belong to the set*"
            Should -Invoke Install-WslDevStack -Times 0
        }

        <#
        @need test: Invoke-WslCommand.When dispatching commands.Should dispatch 'sync-ssh-config' with DistroName
        :id: TEST_WSL_CLI_COMMAND_DISPATCH_SYNC_SSH_CONFIG
        :tests: REQ_WSL_CLI_COMMAND
        @endneed
        #>
        It "Should dispatch 'sync-ssh-config' with DistroName" {
            Mock Invoke-SyncSshConfig {}

            Invoke-WslCommand -Command "sync-ssh-config" -Name "Debian"

            Should -Invoke Invoke-SyncSshConfig -ParameterFilter { $DistroName -eq "Debian" }
        }

        <#
        @need test: Invoke-WslCommand.When dispatching commands.Should dispatch 'repair-interop' with DistroName
        :id: TEST_WSL_CLI_COMMAND_DISPATCH_REPAIR_INTEROP
        :tests: REQ_WSL_CLI_COMMAND
        @endneed
        #>
        It "Should dispatch 'repair-interop' with DistroName" {
            Mock Invoke-RepairInterop {}

            Invoke-WslCommand -Command "repair-interop" -Name "Debian"

            Should -Invoke Invoke-RepairInterop -ParameterFilter { $DistroName -eq "Debian" }
        }

        <#
        @need test: Invoke-WslCommand.When dispatching commands.Should dispatch 'terminate' with Name
        :id: TEST_WSL_CLI_COMMAND_DISPATCH_TERMINATE
        :tests: REQ_WSL_CLI_COMMAND
        @endneed
        #>
        It "Should dispatch 'terminate' with Name" {
            Mock Invoke-TerminateDistro {}

            Invoke-WslCommand -Command "terminate" -Name "Debian"

            Should -Invoke Invoke-TerminateDistro -ParameterFilter { $Name -eq "Debian" }
        }

        <#
        @need test: Invoke-WslCommand.When dispatching commands.Should dispatch 'shell' with Name
        :id: TEST_WSL_CLI_COMMAND_DISPATCH_SHELL
        :tests: REQ_WSL_CLI_COMMAND
        @endneed
        #>
        It "Should dispatch 'shell' with Name" {
            Mock Invoke-OpenDistroShell {}

            Invoke-WslCommand -Command "shell" -Name "Debian"

            Should -Invoke Invoke-OpenDistroShell -ParameterFilter { $Name -eq "Debian" }
        }

        <#
        @need test: Invoke-WslCommand.When dispatching commands.Should accept 'refresh' and skip the continue pause and fetch nothing
        :id: TEST_WSL_MENU_LOOP_REFRESH_SKIPS_PAUSE
        :tests: REQ_WSL_MENU_LOOP
        @endneed
        #>
        It "Should accept 'refresh' and skip the continue pause and fetch nothing" {
            $script:WslSkipContinuePause = $false
            Mock Get-WslDistroList {}

            Invoke-WslCommand -Command "refresh"

            $script:WslSkipContinuePause | Should -BeTrue
            Should -Invoke Get-WslDistroList -Times 0
        }

        <#
        @need test: Invoke-WslCommand.When dispatching commands.Should dispatch 'shutdown'
        :id: TEST_WSL_CLI_COMMAND_DISPATCH_SHUTDOWN
        :tests: REQ_WSL_CLI_COMMAND
        @endneed
        #>
        It "Should dispatch 'shutdown'" {
            Mock Invoke-ShutdownWsl {}

            Invoke-WslCommand -Command "shutdown"

            Should -Invoke Invoke-ShutdownWsl -Times 1
        }

        <#
        @need test: Invoke-WslCommand.When dispatching commands.Should dispatch 'update-wsl'
        :id: TEST_WSL_CLI_COMMAND_DISPATCH_UPDATE_WSL
        :tests: REQ_WSL_CLI_COMMAND
        @endneed
        #>
        It "Should dispatch 'update-wsl'" {
            Mock Invoke-UpdateWsl {}

            Invoke-WslCommand -Command "update-wsl"

            Should -Invoke Invoke-UpdateWsl -Times 1
        }
    }

    Context "When Distros parameter is provided" {
        It "Should pass Distros to action functions" {
            $testDistros = @([PSCustomObject]@{ Name = "Debian"; State = "Running"; Version = 2; IsDefault = $true })
            Mock Invoke-TerminateDistro {}

            Invoke-WslCommand -Command "terminate" -Distros $testDistros

            Should -Invoke Invoke-TerminateDistro -ParameterFilter { $null -ne $Distros }
        }

        It "Should pass Distros to Show-WslDistroTable for list command" {
            $testDistros = @([PSCustomObject]@{ Name = "Debian"; State = "Running"; Version = 2; IsDefault = $true })
            Mock Show-WslDistroTable {}

            Invoke-WslCommand -Command "list" -Distros $testDistros

            Should -Invoke Show-WslDistroTable -ParameterFilter { $null -ne $Distros }
        }
    }
}

Describe "Invoke-CreateDistro" {
    Context "When Name is provided" {
        BeforeEach {
            Mock Write-Host {}
            Mock New-WslDistro {}
            Mock Read-SpectreSelection { "Ubuntu" }
        }

        It "Should install the named distribution without prompting" {
            Mock Get-WslAvailableDistro { @("Debian", "Ubuntu", "kali-linux") }

            Invoke-CreateDistro -Name "Debian"

            Should -Invoke New-WslDistro -ParameterFilter { $Name -eq "Debian" -and $Confirm -eq $false }
            Should -Invoke Read-SpectreSelection -Times 0
        }

        It "Should reject an unavailable distribution name" {
            Mock Get-WslAvailableDistro { @("Debian", "Ubuntu") }

            Invoke-CreateDistro -Name "NonExistent"

            Should -Invoke Write-Host -ParameterFilter { $Object -like "*not available*" }
            Should -Invoke New-WslDistro -Times 0
        }

        It "Should point to 'wsl-manager install' for the picker, not wsl.exe" {
            Mock Get-WslAvailableDistro { @("Debian", "Ubuntu") }

            Invoke-CreateDistro -Name "NonExistent"

            Should -Invoke Write-Host -ParameterFilter { $Object -like "*wsl-manager install*" }
            Should -Invoke Write-Host -Times 0 -ParameterFilter { $Object -like "*wsl.exe*" }
        }
    }

    Context "When Name is not provided" {
        BeforeEach {
            Mock Test-RunningInCIorTestEnvironment { $false }
            Mock Get-WslAvailableDistro { @("Debian", "Ubuntu") }
            Mock Write-Host {}
            Mock Write-WarningMsg {}
            Mock New-WslDistro {}
        }

        It "Should offer the available distributions as searchable choices" {
            Mock Read-SpectreSelection { "Debian" }

            Invoke-CreateDistro

            Should -Invoke Read-SpectreSelection -Times 1 -ParameterFilter {
                $Choices.Count -eq 3 -and $Choices[0] -eq "Debian" -and $Choices[1] -eq "Ubuntu" -and $EnableSearch -eq $true
            }
        }

        It "Should offer 'Back to main menu' as the last choice" {
            Mock Read-SpectreSelection { "Debian" }

            Invoke-CreateDistro

            Should -Invoke Read-SpectreSelection -Times 1 -ParameterFilter {
                $Choices[-1] -eq "Back to main menu"
            }
        }

        It "Should not install when 'Back to main menu' is chosen" {
            Mock Write-Status {}
            Mock Read-SpectreSelection { "Back to main menu" }

            Invoke-CreateDistro

            Should -Invoke New-WslDistro -Times 0
            Should -Invoke Write-Status -Times 0
            Should -Invoke Write-Host -ParameterFilter { $Object -like "*not available*" } -Times 0
        }

        It "Should raise the went-back flag when 'Back to main menu' is chosen" {
            $script:WslSkipContinuePause = $false
            Mock Read-SpectreSelection { "Back to main menu" }

            Invoke-CreateDistro

            $script:WslSkipContinuePause | Should -BeTrue
        }

        It "Should install the selected distribution" {
            Mock Read-SpectreSelection { "Ubuntu" }

            Invoke-CreateDistro

            Should -Invoke New-WslDistro -ParameterFilter { $Name -eq "Ubuntu" -and $Confirm -eq $false }
        }

        It "Should echo the selected distribution after the prompt closes" {
            Mock Write-Status {}
            Mock Read-SpectreSelection { "Ubuntu" }

            Invoke-CreateDistro

            Should -Invoke Write-Status -Times 1 -ParameterFilter { $Message -like "*Selected*Ubuntu*" }
        }

        It "Should cancel when the prompt is cancelled" {
            Mock Read-SpectreSelection { $null }

            Invoke-CreateDistro

            Should -Invoke Write-WarningMsg -ParameterFilter { $Message -like "*Cancelling*" }
            Should -Invoke New-WslDistro -Times 0
        }

        It "Should not call Read-Host" {
            Mock Read-Host {}
            Mock Read-SpectreSelection { "Debian" }

            Invoke-CreateDistro

            Should -Invoke Read-Host -Times 0
        }
    }

    Context "When in CI without Name" {
        BeforeEach {
            Mock Test-RunningInCIorTestEnvironment { $true }
            Mock Get-WslAvailableDistro { @("Debian", "Ubuntu") }
            Mock Write-WarningMsg {}
            Mock New-WslDistro {}
            Mock Read-SpectreSelection { "Debian" }
        }

        It "Should warn and skip without prompting" {
            Invoke-CreateDistro

            Should -Invoke Write-WarningMsg -ParameterFilter { $Message -like "*CI*" -and $Message -like "*-Name*" }
            Should -Invoke Read-SpectreSelection -Times 0
            Should -Invoke New-WslDistro -Times 0
        }
    }
}

Describe "Invoke-RemoveDistro" {
    Context "When Name is provided" {
        BeforeEach {
            Mock Confirm-DestructiveAction { $false }
        }

        It "Should dispatch to Remove-WslDistro with selected name" {
            Mock Select-WslDistro { "Debian" }
            Mock Remove-WslDistro {}

            Invoke-RemoveDistro -Name "Debian"

            Should -Invoke Select-WslDistro -ParameterFilter { $Selection -eq "Debian" }
            Should -Invoke Remove-WslDistro -ParameterFilter { $Name -eq "Debian" -and $Confirm -eq $false }
        }

        It "Should not ask for confirmation" {
            Mock Select-WslDistro { "Debian" }
            Mock Remove-WslDistro {}

            Invoke-RemoveDistro -Name "Debian"

            Should -Invoke Confirm-DestructiveAction -Times 0
        }
    }

    Context "When Name is not provided" {
        BeforeEach {
            Mock Confirm-DestructiveAction { $true }
        }

        It "Should prompt via Select-WslDistro and remove selected distro" {
            Mock Select-WslDistro { "Ubuntu" }
            Mock Remove-WslDistro {}

            Invoke-RemoveDistro

            Should -Invoke Select-WslDistro -Times 1
            Should -Invoke Remove-WslDistro -ParameterFilter { $Name -eq "Ubuntu" }
        }

        It "Should ask for confirmation naming the distribution" {
            Mock Select-WslDistro { "Ubuntu" }
            Mock Remove-WslDistro {}

            Invoke-RemoveDistro

            Should -Invoke Confirm-DestructiveAction -Times 1 -ParameterFilter { $Action -like "*Remove*'Ubuntu'*" }
        }

        It "Should return early when selection is cancelled" {
            Mock Select-WslDistro { $null }
            Mock Remove-WslDistro {}

            Invoke-RemoveDistro

            Should -Invoke Confirm-DestructiveAction -Times 0
            Should -Invoke Remove-WslDistro -Times 0
        }
    }

    Context "When confirmation is denied" {
        BeforeEach {
            Mock Select-WslDistro { "Ubuntu" }
            Mock Remove-WslDistro {}
            Mock Confirm-DestructiveAction { $false }
            Mock Write-Status {}
        }

        It "Should not remove" {
            Invoke-RemoveDistro

            Should -Invoke Remove-WslDistro -Times 0
        }

        <#
        @need test: Invoke-RemoveDistro.When confirmation is denied.Should report the cancellation and skip the continue pause
        :id: TEST_WSL_MENU_LOOP_NO_PAUSE_AFTER_NO
        :tests: REQ_WSL_MENU_LOOP
        @endneed
        #>
        It "Should report the cancellation and skip the continue pause" {
            $script:WslSkipContinuePause = $false

            Invoke-RemoveDistro

            Should -Invoke Write-Status -ParameterFilter { $Message -like "Cancelled*" }
            $script:WslSkipContinuePause | Should -BeTrue
        }
    }

    Context "When Distros are pre-fetched" {
        It "Should pass Distros to Select-WslDistro" {
            $distros = @(
                [PSCustomObject]@{ Name = "Debian"; State = "Running"; Version = 2; IsDefault = $true }
            )
            Mock Select-WslDistro { "Debian" }
            Mock Confirm-DestructiveAction { $true }
            Mock Remove-WslDistro {}

            Invoke-RemoveDistro -Distros $distros

            Should -Invoke Select-WslDistro -ParameterFilter { $null -ne $Distros }
        }
    }
}

Describe "Invoke-OpenDistroShell" {
    BeforeEach {
        Mock Open-WslDistroShell {}
        Mock Write-Status {}
        Mock Start-Sleep {}
    }

    Context "When Name is provided" {
        It "Should pass the name to Select-WslDistro and open the resolved distribution" {
            Mock Select-WslDistro { "Debian" }

            Invoke-OpenDistroShell -Name "Debian"

            Should -Invoke Select-WslDistro -ParameterFilter { $Selection -eq "Debian" }
            Should -Invoke Open-WslDistroShell -ParameterFilter { $Name -eq "Debian" }
        }
    }

    Context "When Name is not provided" {
        It "Should open the picked distribution" {
            Mock Select-WslDistro { "Ubuntu" }

            Invoke-OpenDistroShell

            Should -Invoke Open-WslDistroShell -ParameterFilter { $Name -eq "Ubuntu" }
        }

        It "Should pass pre-fetched Distros to the picker" {
            $distros = @([PSCustomObject]@{ Name = "Debian"; State = "Running"; Version = 2; IsDefault = $true })
            Mock Select-WslDistro { "Debian" }

            Invoke-OpenDistroShell -Distros $distros

            Should -Invoke Select-WslDistro -ParameterFilter { $null -ne $Distros }
        }

        It "Should do nothing when the picker returns null" {
            $script:WslSkipContinuePause = $false
            Mock Select-WslDistro { $null }

            Invoke-OpenDistroShell

            Should -Invoke Open-WslDistroShell -Times 0
            Should -Invoke Write-Status -Times 0
            Should -Invoke Start-Sleep -Times 0
            $script:WslSkipContinuePause | Should -BeFalse
        }
    }

    Context "After a successful launch" {
        BeforeEach {
            Mock Select-WslDistro { "Debian" }
        }

        It "Should report which terminal was opened" {
            Invoke-OpenDistroShell

            Should -Invoke Write-Status -ParameterFilter { $Message -like "*Opened terminal*Debian*" }
        }

        It "Should skip the continue pause" {
            $script:WslSkipContinuePause = $false

            Invoke-OpenDistroShell

            $script:WslSkipContinuePause | Should -BeTrue
        }

        It "Should wait briefly for the distribution to come up before returning" {
            Invoke-OpenDistroShell

            Should -Invoke Start-Sleep -Times 1 -Exactly -ParameterFilter { $Seconds -gt 0 }
        }
    }
}

Describe "Invoke-UpdateDistro" {
    Context "When Name is provided" {
        It "Should dispatch to Update-WslDistro with selected name" {
            Mock Select-WslDistro { "Debian" }
            Mock Update-WslDistro {}

            Invoke-UpdateDistro -Name "Debian"

            Should -Invoke Select-WslDistro -ParameterFilter { $Selection -eq "Debian" }
            Should -Invoke Update-WslDistro -ParameterFilter { $Name -eq "Debian" -and $Confirm -eq $false }
        }
    }

    Context "When Name is not provided" {
        It "Should prompt via Select-WslDistro and update selected distro" {
            Mock Select-WslDistro { "Ubuntu" }
            Mock Update-WslDistro {}

            Invoke-UpdateDistro

            Should -Invoke Select-WslDistro -Times 1
            Should -Invoke Update-WslDistro -ParameterFilter { $Name -eq "Ubuntu" }
        }

        It "Should return early when selection is cancelled" {
            Mock Select-WslDistro { $null }
            Mock Update-WslDistro {}

            Invoke-UpdateDistro

            Should -Invoke Update-WslDistro -Times 0
        }
    }

    Context "When Distros are pre-fetched" {
        It "Should pass Distros to Select-WslDistro" {
            $distros = @(
                [PSCustomObject]@{ Name = "Debian"; State = "Running"; Version = 2; IsDefault = $true }
            )
            Mock Select-WslDistro { "Debian" }
            Mock Update-WslDistro {}

            Invoke-UpdateDistro -Distros $distros

            Should -Invoke Select-WslDistro -ParameterFilter { $null -ne $Distros }
        }
    }
}

Describe "Confirm-WslShutdown" {
    BeforeEach {
        # Arrange (shared): Debian runs, Ubuntu is stopped
        Mock Get-WslDistroList {
            @(
                [PSCustomObject]@{ Name = "Debian"; State = "Running"; Version = 2; IsDefault = $true },
                [PSCustomObject]@{ Name = "Ubuntu"; State = "Stopped"; Version = 2; IsDefault = $false }
            )
        } -ParameterFilter { $Detailed }
        Mock Confirm-DestructiveAction { $true }
    }

    It "Should name the running distributions after the purpose and not the stopped ones" {
        # Arrange
        $purpose = "Shut down WSL to compact 'Debian'."

        # Act
        $null = Confirm-WslShutdown -Purpose $purpose

        # Assert
        Should -Invoke Confirm-DestructiveAction -Times 1 -ParameterFilter {
            $Action -eq "Shut down WSL to compact 'Debian'. Running distributions that will be stopped: Debian."
        }
    }

    It "Should say that no distributions are running when none run" {
        # Arrange
        Mock Get-WslDistroList {
            @([PSCustomObject]@{ Name = "Debian"; State = "Stopped"; Version = 2; IsDefault = $true })
        } -ParameterFilter { $Detailed }

        # Act
        $null = Confirm-WslShutdown -Purpose "Shut down WSL."

        # Assert
        Should -Invoke Confirm-DestructiveAction -Times 1 -ParameterFilter {
            $Action -eq "Shut down WSL. No distributions are running."
        }
    }

    It "Should return false when the user declines" {
        # Arrange
        Mock Confirm-DestructiveAction { $false }

        # Act
        $result = Confirm-WslShutdown -Purpose "Shut down WSL."

        # Assert
        $result | Should -BeFalse
    }

    It "Should return true when the user agrees" {
        # Arrange
        Mock Confirm-DestructiveAction { $true }

        # Act
        $result = Confirm-WslShutdown -Purpose "Shut down WSL."

        # Assert
        $result | Should -BeTrue
    }
}

Describe "Invoke-CompactDistro" {
    BeforeEach {
        # Arrange (shared): a WSL 2 distribution whose image is 2 GiB, then 1 GiB; the user agrees to the shutdown
        $script:sizeReads = 0
        $script:calls = [System.Collections.Generic.List[string]]::new()
        Mock Select-WslDistro { "Debian" }
        Mock Test-Wsl2Version { $true }
        Mock Get-WslDistroImageSize { $script:sizeReads++; if ($script:sizeReads -eq 1) { 2GB } else { 1GB } }
        Mock Confirm-WslShutdown { $script:calls.Add("confirm"); $true }
        Mock Stop-WslSubsystem { $script:calls.Add("shutdown") }
        Mock Set-WslDistroSparse { $script:calls.Add("sparse"); $true }
        Mock Invoke-WslDistroTrim { $script:calls.Add("trim") }
        Mock Stop-WslDistro {}
        Mock Start-Sleep {}
        Mock Write-Status {}
        Mock Write-ErrorMsg {}
    }

    It "Should shut WSL down once, make the image sparse, trim it and print both sizes in GiB" {
        # Arrange (shared setup)

        # Act
        Invoke-CompactDistro -Name "Debian"

        # Assert
        Should -Invoke Select-WslDistro -Times 1 -ParameterFilter { $Selection -eq "Debian" }
        Should -Invoke Confirm-WslShutdown -Times 1 -ParameterFilter { $Purpose -eq "Shut down WSL to compact 'Debian'." }
        Should -Invoke Stop-WslSubsystem -Times 1
        Should -Invoke Set-WslDistroSparse -Times 1 -ParameterFilter { $Name -eq "Debian" }
        Should -Invoke Invoke-WslDistroTrim -Times 1 -ParameterFilter { $Name -eq "Debian" }
        Should -Invoke Write-Status -Times 1 -ParameterFilter { $Message -eq "Disk image before: 2.00 GiB" }
        Should -Invoke Write-Status -Times 1 -ParameterFilter { $Message -eq "Disk image after: 1.00 GiB" }
    }

    It "Should confirm, then shut WSL down, then make the image sparse, then trim" {
        # Arrange (shared setup)

        # Act
        Invoke-CompactDistro -Name "Debian"

        # Assert
        ($script:calls -join ",") | Should -Be "confirm,shutdown,sparse,trim"
    }

    It "Should cancel without shutting WSL down or touching the image when the user says No" {
        # Arrange
        $script:WslSkipContinuePause = $false
        Mock Confirm-WslShutdown { $false }

        # Act
        Invoke-CompactDistro -Name "Debian"

        # Assert
        Should -Invoke Write-Status -Times 1 -ParameterFilter { $Message -eq "Cancelled." }
        $script:WslSkipContinuePause | Should -BeTrue
        Should -Invoke Stop-WslSubsystem -Times 0
        Should -Invoke Set-WslDistroSparse -Times 0
        Should -Invoke Invoke-WslDistroTrim -Times 0
    }

    It "Should throw without trimming or retrying when the image is still not sparse after the shutdown" {
        # Arrange
        Mock Set-WslDistroSparse { $script:calls.Add("sparse"); $false }

        # Act
        $act = { Invoke-CompactDistro -Name "Debian" }

        # Assert
        $act | Should -Throw -ExpectedMessage "Could not make the disk image of 'Debian' sparse."
        Should -Invoke Stop-WslSubsystem -Times 1
        Should -Invoke Set-WslDistroSparse -Times 1
        Should -Invoke Invoke-WslDistroTrim -Times 0
        Should -Invoke Start-Sleep -Times 0
    }

    It "Should never stop a single distribution" {
        # Arrange (shared setup)

        # Act
        Invoke-CompactDistro -Name "Debian"

        # Assert
        Should -Invoke Stop-WslDistro -Times 0
    }

    It "Should not compact a WSL 1 distribution and not ask for a shutdown" {
        # Arrange
        Mock Test-Wsl2Version { $false }

        # Act
        Invoke-CompactDistro -Name "Debian"

        # Assert
        Should -Invoke Write-ErrorMsg -Times 1 -ParameterFilter { $Message -like "*not a WSL 2 distribution*" }
        Should -Invoke Get-WslDistroImageSize -Times 0
        Should -Invoke Confirm-WslShutdown -Times 0
        Should -Invoke Stop-WslSubsystem -Times 0
        Should -Invoke Set-WslDistroSparse -Times 0
        Should -Invoke Invoke-WslDistroTrim -Times 0
    }

    It "Should do nothing when the selection is cancelled" {
        # Arrange
        Mock Select-WslDistro { $null }

        # Act
        Invoke-CompactDistro

        # Assert
        Should -Invoke Get-WslDistroImageSize -Times 0
        Should -Invoke Confirm-WslShutdown -Times 0
        Should -Invoke Stop-WslSubsystem -Times 0
        Should -Invoke Set-WslDistroSparse -Times 0
    }
}

Describe "Invoke-TerminateDistro" {
    Context "When no distributions are running" {
        It "Should display informational message and return" {
            Mock Get-WslDistroList {
                @(
                    [PSCustomObject]@{ Name = "Debian"; State = "Stopped"; Version = 2; IsDefault = $true },
                    [PSCustomObject]@{ Name = "Ubuntu"; State = "Stopped"; Version = 2; IsDefault = $false }
                )
            } -ParameterFilter { $Detailed }
            Mock Test-WslDistroRunning { $false }
            Mock Write-Host {}
            Mock Write-WarningMsg {}

            Invoke-TerminateDistro

            Should -Invoke Write-WarningMsg -ParameterFilter { $Message -like "*No running * distributions*" }
        }
    }

    Context "When running in CI environment" {
        BeforeEach {
            Mock Test-RunningInCIorTestEnvironment { $true }
            Mock Get-WslDistroList {
                @([PSCustomObject]@{ Name = "Debian"; State = "Running"; Version = 2; IsDefault = $true })
            } -ParameterFilter { $Detailed }
            Mock Test-WslDistroRunning { $true }
        }

        It "Should throw error if Name is not provided" {
            $act = { Invoke-TerminateDistro }

            $act | Should -Throw "*Cannot run interactive*"
        }

        It "Should proceed if Name is provided" {
            Mock Stop-WslDistro { }

            Invoke-TerminateDistro -Name "Debian"

            Should -Invoke Stop-WslDistro -ParameterFilter { $Name -eq "Debian" -and $Confirm -eq $false }
        }
    }

    Context "When Name is provided interactively" {
        It "Should not ask for confirmation" {
            Mock Test-RunningInCIorTestEnvironment { $false }
            Mock Get-WslDistroList {
                @([PSCustomObject]@{ Name = "Debian"; State = "Running"; Version = 2; IsDefault = $true })
            } -ParameterFilter { $Detailed }
            Mock Confirm-DestructiveAction { $false }
            Mock Stop-WslDistro { }

            Invoke-TerminateDistro -Name "Debian"

            Should -Invoke Confirm-DestructiveAction -Times 0
            Should -Invoke Stop-WslDistro -ParameterFilter { $Name -eq "Debian" }
        }
    }

    Context "When confirmation is denied" {
        BeforeEach {
            Mock Test-RunningInCIorTestEnvironment { $false }
            Mock Get-WslDistroList {
                @([PSCustomObject]@{ Name = "Debian"; State = "Running"; Version = 2; IsDefault = $true })
            } -ParameterFilter { $Detailed }
            Mock Read-SpectreSelection { "Debian" }
            Mock Confirm-DestructiveAction { $false }
            Mock Write-Host {}
            Mock Write-Status {}
            Mock Stop-WslDistro {}
        }

        It "Should ask after the running-state check, naming the distribution" {
            Invoke-TerminateDistro

            Should -Invoke Confirm-DestructiveAction -Times 1 -ParameterFilter { $Action -like "*Terminate*'Debian'*" }
        }

        It "Should not terminate" {
            Invoke-TerminateDistro

            Should -Invoke Stop-WslDistro -Times 0
        }

        It "Should report the cancellation and skip the continue pause" {
            $script:WslSkipContinuePause = $false

            Invoke-TerminateDistro

            Should -Invoke Write-Status -ParameterFilter { $Message -like "Cancelled*" }
            $script:WslSkipContinuePause | Should -BeTrue
        }
    }

    Context "When distributions are running" {
        BeforeEach {
            Mock Confirm-DestructiveAction { $true }
            Mock Test-RunningInCIorTestEnvironment { $false }
            Mock Get-WslDistroList {
                @(
                    [PSCustomObject]@{ Name = "Debian"; State = "Running"; Version = 2; IsDefault = $true },
                    [PSCustomObject]@{ Name = "Ubuntu"; State = "Running"; Version = 2; IsDefault = $false },
                    [PSCustomObject]@{ Name = "Alpine"; State = "Stopped"; Version = 2; IsDefault = $false }
                )
            } -ParameterFilter { $Detailed }
            Mock Test-WslDistroRunning {
                param($DistroName)
                if ($DistroName -eq "Debian") { return $true }
                if ($DistroName -eq "Ubuntu") { return $true }
                return $false
            }
            Mock Write-Host {}
            Mock Stop-WslDistro {}
        }

        It "Should not ask for confirmation when the picked distribution is not running" {
            Mock Read-SpectreSelection { "Alpine" }

            Invoke-TerminateDistro

            Should -Invoke Confirm-DestructiveAction -Times 0
            Should -Invoke Stop-WslDistro -Times 0
        }

        It "Should list all distributions (not just running)" {
            Mock Read-SpectreSelection { "Debian" }
            Mock Show-WslDistroTable {}

            Invoke-TerminateDistro

            Should -Invoke Show-WslDistroTable -Times 1
        }

        It "Should offer all distributions as choices" {
            Mock Read-SpectreSelection { "Debian" }

            Invoke-TerminateDistro

            Should -Invoke Read-SpectreSelection -Times 1 -ParameterFilter { $Choices.Count -eq 4 }
        }

        It "Should terminate the selected running distribution" {
            Mock Read-SpectreSelection { "Ubuntu" }

            Invoke-TerminateDistro

            Should -Invoke Stop-WslDistro -ParameterFilter { $Name -eq "Ubuntu" }
        }

        It "Should handle cancellation" {
            Mock Read-SpectreSelection { $null }

            Invoke-TerminateDistro

            Should -Invoke Stop-WslDistro -Times 0
            Should -Invoke Write-Host -ParameterFilter { $Object -like "*Cancelling*" }
        }

        It "Should error when selecting a stopped distribution" {
            Mock Read-SpectreSelection { "Alpine" }

            Invoke-TerminateDistro

            Should -Invoke Stop-WslDistro -Times 0
            Should -Invoke Write-Host -ParameterFilter { $Object -like "*not in the list of running*" }
        }
    }

    Context "When called with pre-fetched Distros" {
        BeforeEach {
            Mock Confirm-DestructiveAction { $true }
            Mock Test-RunningInCIorTestEnvironment { $false }
            Mock Write-Host {}
            Mock Stop-WslDistro {}
            Mock Get-WslDistroList {}
        }

        It "Should not call Get-WslDistroList when Distros are provided" {
            Mock Read-SpectreSelection { "Debian" }
            $distros = @(
                [PSCustomObject]@{ Name = "Debian"; State = "Running"; Version = 2; IsDefault = $true },
                [PSCustomObject]@{ Name = "Ubuntu"; State = "Running"; Version = 2; IsDefault = $false }
            )

            Invoke-TerminateDistro -Distros $distros

            Should -Invoke Get-WslDistroList -Times 0
            Should -Invoke Stop-WslDistro -ParameterFilter { $Name -eq "Debian" }
        }

        It "Should offer the full pre-fetched list consistent with the menu" {
            Mock Read-SpectreSelection { "Fedora" }
            $distros = @(
                [PSCustomObject]@{ Name = "Debian"; State = "Stopped"; Version = 2; IsDefault = $true },
                [PSCustomObject]@{ Name = "Ubuntu"; State = "Stopped"; Version = 2; IsDefault = $false },
                [PSCustomObject]@{ Name = "Fedora"; State = "Running"; Version = 2; IsDefault = $false }
            )

            Invoke-TerminateDistro -Distros $distros

            Should -Invoke Read-SpectreSelection -ParameterFilter { $Choices.Count -eq 4 }
            Should -Invoke Stop-WslDistro -ParameterFilter { $Name -eq "Fedora" }
        }

        It "Should error when stopped distro selected from full list" {
            Mock Read-SpectreSelection { "Debian" }
            $distros = @(
                [PSCustomObject]@{ Name = "Debian"; State = "Stopped"; Version = 2; IsDefault = $true },
                [PSCustomObject]@{ Name = "Ubuntu"; State = "Running"; Version = 2; IsDefault = $false }
            )

            Invoke-TerminateDistro -Distros $distros

            Should -Invoke Stop-WslDistro -Times 0
            Should -Invoke Write-Host -ParameterFilter { $Object -like "*not in the list of running*" }
        }

        It "Should not reprint the distro table when Distros are provided" {
            Mock Read-SpectreSelection { "Ubuntu" }
            Mock Show-WslDistroTable {}
            $distros = @(
                [PSCustomObject]@{ Name = "Debian"; State = "Running"; Version = 2; IsDefault = $true },
                [PSCustomObject]@{ Name = "Ubuntu"; State = "Running"; Version = 2; IsDefault = $false }
            )

            Invoke-TerminateDistro -Distros $distros

            Should -Invoke Show-WslDistroTable -Times 0
            Should -Invoke Stop-WslDistro -ParameterFilter { $Name -eq "Ubuntu" }
        }
    }
}

Describe "Invoke-SetupUser" {
    Context "When DistroName is provided with credentials" {
        BeforeEach {
            Mock Write-Host {}
            Mock New-WslUser {}
        }

        It "Should call New-WslUser directly without prompting" {
            Invoke-SetupUser -DistroName "Debian" -Username "testuser" -Password "pass"

            Should -Invoke New-WslUser -ParameterFilter {
                $DistroName -eq "Debian" -and $Username -eq "testuser" -and $Confirm -eq $false
            }
        }

        It "Should display success message after user creation" {
            Invoke-SetupUser -DistroName "Ubuntu" -Username "developer" -Password "pass"

            Should -Invoke Write-Host -ParameterFilter { $Object -like "*Successfully created user*" }
        }
    }

    Context "When DistroName is not provided" {
        BeforeEach {
            Mock Test-RunningInCIorTestEnvironment { $false }
            Mock Get-WslDistroList {
                @(
                    [PSCustomObject]@{ Name = "Debian"; State = "Running"; Version = 2; IsDefault = $true },
                    [PSCustomObject]@{ Name = "Ubuntu"; State = "Stopped"; Version = 2; IsDefault = $false }
                )
            } -ParameterFilter { $Detailed }
            Mock Write-Host {}
            Mock New-WslUser {}
        }

        It "Should prompt for distribution selection" {
            Mock Read-SpectreSelection { "Debian" }

            Invoke-SetupUser -Username "testuser" -Password "pass"

            Should -Invoke Read-SpectreSelection -Times 1
            Should -Invoke New-WslUser -ParameterFilter { $DistroName -eq "Debian" }
        }

        It "Should cancel when selection is cancelled" {
            Mock Read-SpectreSelection { $null }

            Invoke-SetupUser -Username "testuser" -Password "pass"

            Should -Invoke Write-Host -ParameterFilter { $Object -like "*cancel*" }
            Should -Invoke New-WslUser -Times 0
        }

        It "Should warn when no distributions exist" {
            Mock Get-WslDistroList { @() } -ParameterFilter { $Detailed }
            Mock Write-WarningMsg {}

            Invoke-SetupUser -Username "testuser" -Password "pass"

            Should -Invoke Write-WarningMsg -ParameterFilter { $Message -like "*No WSL distributions*" }
            Should -Invoke New-WslUser -Times 0
        }
    }

    Context "When called with pre-fetched Distros" {
        It "Should not call Get-WslDistroList when Distros are provided" {
            Mock Get-WslDistroList {}
            Mock Write-Host {}
            Mock Read-SpectreSelection { "Debian" }
            Mock Test-RunningInCIorTestEnvironment { $false }
            Mock New-WslUser {}
            $distros = @(
                [PSCustomObject]@{ Name = "Debian"; State = "Running"; Version = 2; IsDefault = $true },
                [PSCustomObject]@{ Name = "Ubuntu"; State = "Running"; Version = 2; IsDefault = $false }
            )

            Invoke-SetupUser -Distros $distros -Username "testuser" -Password "pass"

            Should -Invoke Get-WslDistroList -Times 0
            Should -Invoke New-WslUser -ParameterFilter { $DistroName -eq "Debian" }
        }
    }

    Context "When credentials are missing in CI environment" {
        It "Should skip user setup in CI" {
            Mock Write-Host {}
            Mock Test-RunningInCIorTestEnvironment { $true }
            Mock New-WslUser {}

            Invoke-SetupUser -DistroName "Debian"

            Should -Invoke Write-Host -ParameterFilter { $Object -like "*Skipping user setup in CI*" }
            Should -Invoke New-WslUser -Times 0
        }
    }
}

Describe "Invoke-SetupDevStack" {
    Context "When DistroName is provided" {
        BeforeEach {
            Mock Write-Host {}
            Mock Install-WslDevStack { $true }
            Mock Read-SpectreSelection { throw "Must not prompt for the runtime when the name is given" }
            Mock Get-UserConfirmation { throw "Must not ask about Claude Code when the name is given" }
        }

        It "Should call Install-WslDevStack with podman and without Claude Code by default" {
            Invoke-SetupDevStack -DistroName "Debian"

            Should -Invoke Install-WslDevStack -Times 1 -Exactly -ParameterFilter {
                $DistroName -eq "Debian" -and $Runtime -eq "podman" -and -not $ClaudeCode -and $Confirm -eq $false
            }
        }

        It "Should pass runtime '<Runtime>' and Claude Code '<ClaudeCode>' through" -ForEach @(
            @{ Runtime = "podman"; ClaudeCode = $true }
            @{ Runtime = "docker"; ClaudeCode = $false }
            @{ Runtime = "docker"; ClaudeCode = $true }
        ) {
            $wantRuntime = $Runtime
            $wantClaudeCode = $ClaudeCode

            Invoke-SetupDevStack -DistroName "Debian" -Runtime $Runtime -ClaudeCode:$ClaudeCode

            Should -Invoke Install-WslDevStack -Times 1 -Exactly -ParameterFilter {
                $DistroName -eq "Debian" -and $Runtime -eq $wantRuntime -and ([bool]$ClaudeCode) -eq $wantClaudeCode
            }
        }

        It "Should display a success message naming the dev stack and the distribution" {
            Invoke-SetupDevStack -DistroName "Ubuntu"

            Should -Invoke Write-Host -ParameterFilter { $Object -like "*Successfully*dev stack*Ubuntu*" }
        }

        It "Should not display a success message when Install-WslDevStack returns false" {
            Mock Install-WslDevStack { $false }

            Invoke-SetupDevStack -DistroName "Debian"

            Should -Invoke Write-Host -Times 0 -ParameterFilter { $Object -like "*Successfully*" }
        }

        It "Should propagate errors" {
            Mock Install-WslDevStack { throw "dev stack failed" }

            $act = { Invoke-SetupDevStack -DistroName "Debian" }

            $act | Should -Throw "*dev stack failed*"
        }
    }

    Context "When DistroName is not provided" {
        It "Should warn when no distributions exist" {
            Mock Get-WslDistroList { @() } -ParameterFilter { $Detailed }
            Mock Write-Host {}
            Mock Write-WarningMsg {}
            Mock Install-WslDevStack {}

            Invoke-SetupDevStack

            Should -Invoke Write-WarningMsg -ParameterFilter { $Message -like "*No WSL distributions*" }
            Should -Invoke Install-WslDevStack -Times 0
        }

        It "Should not install when the distribution selection is cancelled" {
            Mock Select-WslDistro { $null }
            Mock Write-Host {}
            Mock Install-WslDevStack {}

            Invoke-SetupDevStack

            Should -Invoke Install-WslDevStack -Times 0
        }
    }

    Context "When asked in the TUI (empty name)" {
        BeforeEach {
            Mock Write-Host {}
            Mock Test-RunningInCIorTestEnvironment { $false }
            Mock Select-WslDistro { "Debian" }
            Mock Install-WslDevStack { $true }
            Mock Read-SpectreSelection { "podman" } -ParameterFilter { $Message -like "*runtime*" }
            Mock Get-UserConfirmation { $false } -ParameterFilter { $message -like "*Claude Code*" }
        }

        It "Should ask for the runtime with podman listed first as the default" {
            Invoke-SetupDevStack

            Should -Invoke Read-SpectreSelection -Times 1 -Exactly -ParameterFilter {
                $Message -like "*runtime*" -and @($Choices)[0] -eq "podman" -and @($Choices) -contains "docker"
            }
        }

        It "Should ask yes or no for Claude Code" {
            Invoke-SetupDevStack

            Should -Invoke Get-UserConfirmation -Times 1 -Exactly -ParameterFilter { $message -like "*Claude Code*" }
        }

        It "Should ask for Claude Code with No as the default, like the CLI" {
            Invoke-SetupDevStack

            Should -Invoke Get-UserConfirmation -Times 1 -Exactly -ParameterFilter {
                $message -like "*Claude Code*" -and $defaultValueForUser -eq $false
            }
        }

        It "Should offer the back choice last in the runtime picker" {
            Invoke-SetupDevStack

            Should -Invoke Read-SpectreSelection -Times 1 -Exactly -ParameterFilter {
                $Message -like "*runtime*" -and @($Choices)[-1] -eq $WslPickerBackChoice
            }
        }

        It "Should install nothing and skip the pause when the runtime answer is <Answer>" -ForEach @(
            @{ Answer = "the back choice" }
            @{ Answer = "null" }
        ) {
            $picked = if ($Answer -eq "null") { $null } else { $WslPickerBackChoice }
            Mock Read-SpectreSelection { $picked } -ParameterFilter { $Message -like "*runtime*" }
            $script:WslSkipContinuePause = $false

            Invoke-SetupDevStack

            Should -Invoke Install-WslDevStack -Times 0
            Should -Invoke Get-UserConfirmation -Times 0
            $script:WslSkipContinuePause | Should -BeTrue
        }

        It "Should install with the chosen runtime '<Runtime>' and Claude Code '<ClaudeCode>'" -ForEach @(
            @{ Runtime = "podman"; ClaudeCode = $false }
            @{ Runtime = "podman"; ClaudeCode = $true }
            @{ Runtime = "docker"; ClaudeCode = $false }
            @{ Runtime = "docker"; ClaudeCode = $true }
        ) {
            Mock Read-SpectreSelection { $Runtime } -ParameterFilter { $Message -like "*runtime*" }
            Mock Get-UserConfirmation { $ClaudeCode } -ParameterFilter { $message -like "*Claude Code*" }
            $wantRuntime = $Runtime
            $wantClaudeCode = $ClaudeCode

            Invoke-SetupDevStack

            Should -Invoke Install-WslDevStack -Times 1 -Exactly -ParameterFilter {
                $DistroName -eq "Debian" -and $Runtime -eq $wantRuntime -and ([bool]$ClaudeCode) -eq $wantClaudeCode
            }
        }

        It "Should not install when the runtime selection is cancelled" {
            Mock Read-SpectreSelection { $null } -ParameterFilter { $Message -like "*runtime*" }

            Invoke-SetupDevStack

            Should -Invoke Install-WslDevStack -Times 0
        }
    }
}

Describe "Invoke-SyncSshConfig" {
    Context "When DistroName is provided" {
        BeforeEach {
            Mock Write-Host {}
            Mock Invoke-WslSyncSshConfig { $true }
        }

        It "Should call Invoke-WslSyncSshConfig directly" {
            Invoke-SyncSshConfig -DistroName "Debian"

            Should -Invoke Invoke-WslSyncSshConfig -ParameterFilter { $DistroName -eq "Debian" -and $Confirm -eq $false }
        }

        It "Should display success message" {
            Invoke-SyncSshConfig -DistroName "Ubuntu"

            Should -Invoke Write-Host -ParameterFilter { $Object -like "*Successfully synced SSH config*" }
        }

        It "Should propagate errors" {
            Mock Invoke-WslSyncSshConfig { throw "SSH setup failed" }

            $act = { Invoke-SyncSshConfig -DistroName "Debian" }

            $act | Should -Throw "*SSH setup failed*"
        }
    }

    Context "When DistroName is not provided" {
        It "Should warn when no distributions exist" {
            Mock Get-WslDistroList { @() } -ParameterFilter { $Detailed }
            Mock Write-Host {}
            Mock Write-WarningMsg {}
            Mock Invoke-WslSyncSshConfig {}

            Invoke-SyncSshConfig

            Should -Invoke Write-WarningMsg -ParameterFilter { $Message -like "*No WSL distributions*" }
            Should -Invoke Invoke-WslSyncSshConfig -Times 0
        }
    }
}

Describe "Invoke-SetupProxy" {
    Context "When DistroName is provided" {
        BeforeEach {
            Mock Write-Host {}
            Mock Install-WslProxy { $true }
        }

        It "Should call Install-WslProxy directly" {
            Invoke-SetupProxy -DistroName "Debian"

            Should -Invoke Install-WslProxy -ParameterFilter { $DistroName -eq "Debian" -and $Confirm -eq $false }
        }

        It "Should display success message" {
            Invoke-SetupProxy -DistroName "Ubuntu"

            Should -Invoke Write-Host -ParameterFilter { $Object -like "*Successfully configured proxy*" }
        }

        It "Should propagate errors" {
            Mock Install-WslProxy { throw "Proxy config failed" }

            $act = { Invoke-SetupProxy -DistroName "Debian" }

            $act | Should -Throw "*Proxy config failed*"
        }
    }

    Context "When DistroName is not provided" {
        It "Should warn when no distributions exist" {
            Mock Get-WslDistroList { @() } -ParameterFilter { $Detailed }
            Mock Write-Host {}
            Mock Write-WarningMsg {}
            Mock Install-WslProxy {}

            Invoke-SetupProxy

            Should -Invoke Write-WarningMsg -ParameterFilter { $Message -like "*No WSL distributions*" }
            Should -Invoke Install-WslProxy -Times 0
        }
    }
}

Describe "Invoke-SetupCa" {
    BeforeAll {
        . "$PSScriptRoot\..\..\test\bin\lib\TestCertificate.ps1"
        $script:rootA = Get-TestRootCertificate -Subject "CN=Contoso Root CA A, O=Contoso"
        $script:rootB = Get-TestRootCertificate -Subject "CN=Contoso Root CA B, O=Contoso"
    }

    BeforeEach {
        Mock Write-Host {}
        Mock Write-Status {}
        Mock Write-Success {}
        Mock Write-WarningMsg {}
        Mock Write-ErrorMsg {}
        Mock Get-CorporateRootCertificate { @($script:rootA, $script:rootB) }
        Mock Get-UrlRootCertificate { @($script:rootA) }
        Mock Install-WslCaCertificate {}
        Mock Remove-WslCaCertificate {}
        Mock Confirm-DestructiveAction { $true }
        Mock Get-UserConfirmation { $true }
        $script:WslSkipContinuePause = $false
    }

    Context "When the pattern is given on the command line" {
        It "Should install the matching certificates into the distribution" {
            Invoke-SetupCa -DistroName "Debian" -Subject "*Contoso*"

            Should -Invoke Get-CorporateRootCertificate -Times 1 -ParameterFilter { $Subject -eq "*Contoso*" }
            Should -Invoke Install-WslCaCertificate -Times 1 -ParameterFilter {
                $DistroName -eq "Debian" -and @($Certificate).Count -eq 2 -and $Confirm -eq $false
            }
        }

        It "Should not ask for confirmation" {
            Invoke-SetupCa -DistroName "Debian" -Subject "*Contoso*"

            Should -Invoke Get-UserConfirmation -Times 0
            Should -Invoke Confirm-DestructiveAction -Times 0
        }

        It "Should list each matching certificate with its thumbprint" {
            Invoke-SetupCa -DistroName "Debian" -Subject "*Contoso*"

            Should -Invoke Write-Host -ParameterFilter { $Object -like "*CN=Contoso Root CA A*$($script:rootA.Thumbprint)*" }
            Should -Invoke Write-Host -ParameterFilter { $Object -like "*CN=Contoso Root CA B*$($script:rootB.Thumbprint)*" }
        }

        It "Should fail without installing when no certificate matches, suggesting wildcards" {
            Mock Get-CorporateRootCertificate { @() }

            { Invoke-SetupCa -DistroName "Debian" -Subject "Contoso" } | Should -Throw "*matches 'Contoso'*e.g. '[*]Contoso[*]'*"

            Should -Invoke Install-WslCaCertificate -Times 0
        }
    }

    Context "When URLs are given on the command line" {
        It "Should install the roots of all URLs without asking" {
            Mock Get-UrlRootCertificate { @($script:rootA, $script:rootB) }

            Invoke-SetupCa -DistroName "Debian" -Url "https://www.google.com", "https://jira.example.corp"

            Should -Invoke Get-UrlRootCertificate -Times 1 -ParameterFilter {
                @($Url).Count -eq 2 -and $Url[1] -eq "https://jira.example.corp"
            }
            Should -Invoke Install-WslCaCertificate -Times 1 -ParameterFilter {
                $DistroName -eq "Debian" -and @($Certificate).Count -eq 2 -and $Confirm -eq $false
            }
            Should -Invoke Get-UserConfirmation -Times 0
        }

        It "Should split a comma-separated -Url, as pwsh -File passes it through the .bat wrapper" {
            Invoke-SetupCa -DistroName "Debian" -Url "https://www.google.com,https://jira.example.corp"

            Should -Invoke Get-UrlRootCertificate -Times 1 -ParameterFilter {
                @($Url).Count -eq 2 -and $Url[0] -eq "https://www.google.com" -and $Url[1] -eq "https://jira.example.corp"
            }
        }

        It "Should install nothing when a URL fails" {
            Mock Get-UrlRootCertificate { throw "The root 'CN=Public Root' of https://www.google.com/ is not in Cert:\LocalMachine\Root, so it is not installed." }

            { Invoke-SetupCa -DistroName "Debian" -Url "https://www.google.com" } | Should -Throw "*not in Cert:\LocalMachine\Root*"

            Should -Invoke Install-WslCaCertificate -Times 0
        }
    }

    Context "When -Remove is given on the command line" {
        It "Should remove the managed certificates without reading the store or asking" {
            Invoke-SetupCa -DistroName "Debian" -Remove

            Should -Invoke Remove-WslCaCertificate -Times 1 -ParameterFilter { $DistroName -eq "Debian" -and $Confirm -eq $false }
            Should -Invoke Get-CorporateRootCertificate -Times 0
            Should -Invoke Get-UrlRootCertificate -Times 0
            Should -Invoke Confirm-DestructiveAction -Times 0
        }
    }

    Context "When more than one of -Url, -Subject and -Remove is given" {
        It "Should refuse <Name> before touching anything" -ForEach @(
            @{ Name = "-Url with -Subject"; Arguments = @{ Url = @("https://www.google.com"); Subject = "*Contoso*" } }
            @{ Name = "-Url with -Remove"; Arguments = @{ Url = @("https://www.google.com"); Remove = $true } }
            @{ Name = "-Subject with -Remove"; Arguments = @{ Subject = "*Contoso*"; Remove = $true } }
        ) {
            Mock Select-WslDistro { "Debian" }

            { Invoke-SetupCa @Arguments } | Should -Throw "*only one of -Url, -Subject or -Remove*"

            Should -Invoke Select-WslDistro -Times 0
            Should -Invoke Install-WslCaCertificate -Times 0
            Should -Invoke Remove-WslCaCertificate -Times 0
        }
    }

    Context "When neither URLs, a pattern nor -Remove is given in CI" {
        It "Should warn and change nothing" {
            Invoke-SetupCa -DistroName "Debian"

            Should -Invoke Write-WarningMsg -ParameterFilter { $Message -like "*Provide -Url, -Subject or -Remove*" }
            Should -Invoke Install-WslCaCertificate -Times 0
            Should -Invoke Remove-WslCaCertificate -Times 0
        }
    }

    Context "When run interactively" {
        BeforeEach {
            Mock Test-RunningInCIorTestEnvironment { $false }
            Mock Read-SpectreSelection { "Install" } -ParameterFilter { $Message -eq "Root CA setup" }
            Mock Read-SpectreSelection { "Manual" } -ParameterFilter { $Message -eq "Find the root certificates" }
            Mock Read-SpectreText { "*Contoso*" } -ParameterFilter { $Message -like "Certificate subject pattern*" }
            Mock Read-SpectreText { "https://www.google.com" } -ParameterFilter { $Message -like "HTTPS URL*" }
            Mock Read-SpectreText { "N" } -ParameterFilter { $Message -eq "Check another URL?" }
        }

        It "Should install after the user picks Install, Manual, enters a pattern and confirms" {
            Invoke-SetupCa -DistroName "Debian"

            Should -Invoke Get-CorporateRootCertificate -Times 1 -ParameterFilter { $Subject -eq "*Contoso*" }
            Should -Invoke Get-UserConfirmation -Times 1 -ParameterFilter { $message -like "*Install 2 root certificate*'Debian'*" -and $defaultValueForUser -eq $true }
            Should -Invoke Install-WslCaCertificate -Times 1 -ParameterFilter { $DistroName -eq "Debian" }
        }

        It "Should not install and skip the pause when the user declines" {
            Mock Get-UserConfirmation { $false }

            Invoke-SetupCa -DistroName "Debian"

            Should -Invoke Install-WslCaCertificate -Times 0
            $script:WslSkipContinuePause | Should -BeTrue
        }

        It "Should do nothing and skip the pause when the user goes back" {
            Mock Read-SpectreSelection { $WslPickerBackChoice } -ParameterFilter { $Message -eq "Root CA setup" }

            Invoke-SetupCa -DistroName "Debian"

            Should -Invoke Read-SpectreText -Times 0
            Should -Invoke Install-WslCaCertificate -Times 0
            Should -Invoke Remove-WslCaCertificate -Times 0
            $script:WslSkipContinuePause | Should -BeTrue
        }

        It "Should do nothing and skip the pause when the user goes back from Auto or Manual" {
            Mock Read-SpectreSelection { $WslPickerBackChoice } -ParameterFilter { $Message -eq "Find the root certificates" }

            Invoke-SetupCa -DistroName "Debian"

            Should -Invoke Get-CorporateRootCertificate -Times 0
            Should -Invoke Get-UrlRootCertificate -Times 0
            Should -Invoke Install-WslCaCertificate -Times 0
            $script:WslSkipContinuePause | Should -BeTrue
        }

        It "Should cancel without reading the store when the pattern is empty" {
            Mock Read-SpectreText { "" } -ParameterFilter { $Message -like "Certificate subject pattern*" }

            Invoke-SetupCa -DistroName "Debian"

            Should -Invoke Get-CorporateRootCertificate -Times 0
            Should -Invoke Install-WslCaCertificate -Times 0
        }

        It "Should offer https://www.google.com as the default URL and install its root after confirmation" {
            Mock Read-SpectreSelection { "Auto" } -ParameterFilter { $Message -eq "Find the root certificates" }

            Invoke-SetupCa -DistroName "Debian"

            Should -Invoke Read-SpectreText -Times 1 -ParameterFilter { $Message -like "HTTPS URL*" -and $DefaultAnswer -eq "https://www.google.com" }
            Should -Invoke Get-UrlRootCertificate -Times 1 -ParameterFilter { $Url -eq "https://www.google.com" }
            Should -Invoke Get-UserConfirmation -Times 1 -ParameterFilter { $message -like "*Install 1 root certificate*'Debian'*" -and $defaultValueForUser -eq $true }
            Should -Invoke Install-WslCaCertificate -Times 1 -ParameterFilter { $DistroName -eq "Debian" -and @($Certificate).Count -eq 1 }
        }

        It "Should ask for further URLs and install a root they share once" {
            Mock Read-SpectreSelection { "Auto" } -ParameterFilter { $Message -eq "Find the root certificates" }
            $script:urlAnswers = [System.Collections.Queue]::new(@("https://www.google.com", "https://github.com"))
            $script:anotherAnswers = [System.Collections.Queue]::new(@("y", "N"))
            Mock Read-SpectreText { $script:urlAnswers.Dequeue() } -ParameterFilter { $Message -like "HTTPS URL*" }
            Mock Read-SpectreText { $script:anotherAnswers.Dequeue() } -ParameterFilter { $Message -eq "Check another URL?" }

            Invoke-SetupCa -DistroName "Debian"

            Should -Invoke Get-UrlRootCertificate -Times 2
            Should -Invoke Install-WslCaCertificate -Times 1 -ParameterFilter { @($Certificate).Count -eq 1 }
        }

        It "Should report a failing URL and go on with the next one" {
            Mock Read-SpectreSelection { "Auto" } -ParameterFilter { $Message -eq "Find the root certificates" }
            $script:urlAnswers = [System.Collections.Queue]::new(@("https://bad.example.corp", "https://www.google.com"))
            $script:anotherAnswers = [System.Collections.Queue]::new(@("y", "N"))
            Mock Read-SpectreText { $script:urlAnswers.Dequeue() } -ParameterFilter { $Message -like "HTTPS URL*" }
            Mock Read-SpectreText { $script:anotherAnswers.Dequeue() } -ParameterFilter { $Message -eq "Check another URL?" }
            Mock Get-UrlRootCertificate { throw "Could not read the certificate chain of https://bad.example.corp/" } -ParameterFilter { $Url -eq "https://bad.example.corp" }

            Invoke-SetupCa -DistroName "Debian"

            Should -Invoke Write-ErrorMsg -Times 1 -ParameterFilter { $Message -like "*bad.example.corp*" }
            Should -Invoke Install-WslCaCertificate -Times 1 -ParameterFilter { @($Certificate).Count -eq 1 }
        }

        It "Should install nothing when no URL yields a root" {
            Mock Read-SpectreSelection { "Auto" } -ParameterFilter { $Message -eq "Find the root certificates" }
            Mock Get-UrlRootCertificate { throw "Could not read the certificate chain of https://www.google.com/" }

            Invoke-SetupCa -DistroName "Debian"

            Should -Invoke Write-WarningMsg -ParameterFilter { $Message -like "*No root certificate found*" }
            Should -Invoke Install-WslCaCertificate -Times 0
        }

        It "Should remove after the user picks Remove and confirms" {
            Mock Read-SpectreSelection { "Remove" } -ParameterFilter { $Message -eq "Root CA setup" }

            Invoke-SetupCa -DistroName "Debian"

            Should -Invoke Confirm-DestructiveAction -Times 1 -ParameterFilter { $Action -like "*Remove*'Debian'*" }
            Should -Invoke Remove-WslCaCertificate -Times 1 -ParameterFilter { $DistroName -eq "Debian" }
        }

        It "Should not remove when the user declines" {
            Mock Read-SpectreSelection { "Remove" } -ParameterFilter { $Message -eq "Root CA setup" }
            Mock Confirm-DestructiveAction { $false }

            Invoke-SetupCa -DistroName "Debian"

            Should -Invoke Remove-WslCaCertificate -Times 0
            $script:WslSkipContinuePause | Should -BeTrue
        }
    }

    Context "When DistroName is not provided" {
        It "Should stop when no distribution is chosen" {
            Mock Select-WslDistro { $null }

            Invoke-SetupCa -Subject "*Contoso*"

            Should -Invoke Select-WslDistro -Times 1
            Should -Invoke Install-WslCaCertificate -Times 0
        }

        It "Should install into the chosen distribution" {
            Mock Select-WslDistro { "Ubuntu" }

            Invoke-SetupCa -Subject "*Contoso*"

            Should -Invoke Install-WslCaCertificate -Times 1 -ParameterFilter { $DistroName -eq "Ubuntu" }
        }
    }
}

Describe "Invoke-RepairInterop" {
    Context "When DistroName is provided" {
        BeforeEach {
            Mock Write-Host {}
        }

        It "Should check interop configuration and repair if needed" {
            Mock Test-WslInteropConfigured { $false }
            Mock Set-WslConf {}
            Mock Stop-WslDistro {}

            Invoke-RepairInterop -DistroName "Debian"

            Should -Invoke Test-WslInteropConfigured -ParameterFilter { $DistroName -eq "Debian" }
            Should -Invoke Set-WslConf -ParameterFilter {
                $DistroName -eq "Debian" -and
                $Sections.interop.enabled -eq "true" -and
                $Sections.interop.appendWindowsPath -eq "true"
            }
        }

        It "Should auto-terminate the distribution after configuring wsl.conf" {
            Mock Test-WslInteropConfigured { $false }
            Mock Set-WslConf {}
            Mock Stop-WslDistro {}

            Invoke-RepairInterop -DistroName "Debian"

            Should -Invoke Stop-WslDistro -ParameterFilter { $Name -eq "Debian" }
        }

        It "Should skip repair when interop is already configured" {
            Mock Test-WslInteropConfigured { $true }
            Mock Set-WslConf {}
            Mock Stop-WslDistro {}

            Invoke-RepairInterop -DistroName "Debian"

            Should -Invoke Test-WslInteropConfigured -ParameterFilter { $DistroName -eq "Debian" }
            Should -Invoke Set-WslConf -Times 0
            Should -Invoke Stop-WslDistro -Times 0
            Should -Invoke Write-Host -ParameterFilter { $Object -like "*already configured*" }
        }
    }

    Context "When DistroName is not provided" {
        BeforeEach {
            Mock Test-RunningInCIorTestEnvironment { $false }
            Mock Get-WslDistroList {
                @(
                    [PSCustomObject]@{ Name = "Debian"; State = "Running"; Version = 2; IsDefault = $true },
                    [PSCustomObject]@{ Name = "Ubuntu"; State = "Stopped"; Version = 2; IsDefault = $false }
                )
            } -ParameterFilter { $Detailed }
            Mock Write-Host {}
            Mock Test-WslInteropConfigured { $false }
            Mock Set-WslConf {}
            Mock Stop-WslDistro {}
        }

        It "Should prompt for distribution selection" {
            Mock Read-SpectreSelection { "Debian" }

            Invoke-RepairInterop

            Should -Invoke Read-SpectreSelection -Times 1
            Should -Invoke Set-WslConf -ParameterFilter { $DistroName -eq "Debian" }
        }

        It "Should cancel when selection is cancelled" {
            Mock Read-SpectreSelection { $null }

            Invoke-RepairInterop

            Should -Invoke Write-Host -ParameterFilter { $Object -like "*cancel*" }
            Should -Invoke Set-WslConf -Times 0
        }

        It "Should warn when no distributions exist" {
            Mock Get-WslDistroList { @() } -ParameterFilter { $Detailed }
            Mock Write-WarningMsg {}

            Invoke-RepairInterop

            Should -Invoke Write-WarningMsg -ParameterFilter { $Message -like "*No WSL distributions*" }
            Should -Invoke Set-WslConf -Times 0
        }
    }

    Context "When called with pre-fetched Distros" {
        It "Should not call Get-WslDistroList when Distros are provided" {
            Mock Test-RunningInCIorTestEnvironment { $false }
            Mock Get-WslDistroList {}
            Mock Write-Host {}
            Mock Read-SpectreSelection { "Debian" }
            Mock Test-WslInteropConfigured { $false }
            Mock Set-WslConf {}
            Mock Stop-WslDistro {}
            $distros = @(
                [PSCustomObject]@{ Name = "Debian"; State = "Running"; Version = 2; IsDefault = $true },
                [PSCustomObject]@{ Name = "Ubuntu"; State = "Running"; Version = 2; IsDefault = $false }
            )

            Invoke-RepairInterop -Distros $distros

            Should -Invoke Get-WslDistroList -Times 0
            Should -Invoke Set-WslConf -ParameterFilter { $DistroName -eq "Debian" }
        }
    }
}

Describe "Invoke-CloneDistro" {
    Context "When SourceName and TargetName are provided" {
        It "Should clone the distribution directly" {
            Mock Copy-WslDistro {}

            Invoke-CloneDistro -SourceName "Debian" -TargetName "Debian-Clone"

            Should -Invoke Copy-WslDistro -ParameterFilter { $SourceName -eq "Debian" -and $TargetName -eq "Debian-Clone" -and $Confirm -eq $false }
        }
    }

    Context "When SourceName is not provided" {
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

        It "Should prompt for source distribution" {
            Mock Read-SpectreSelection { "Debian" }

            Invoke-CloneDistro -TargetName "MyClone"

            Should -Invoke Read-SpectreSelection -Times 1
            Should -Invoke Copy-WslDistro -ParameterFilter { $SourceName -eq "Debian" -and $TargetName -eq "MyClone" }
        }

        It "Should cancel when source selection is cancelled" {
            Mock Read-SpectreSelection { $null }

            Invoke-CloneDistro -TargetName "MyClone"

            Should -Invoke Copy-WslDistro -Times 0
        }
    }

    Context "When TargetName is not provided" {
        BeforeEach {
            Mock Write-Host {}
            Mock Copy-WslDistro {}
        }

        It "Should prompt for target name" {
            Mock Read-Host { "MyClone" }
            $distros = @(
                [PSCustomObject]@{ Name = "Debian"; State = "Running"; Version = 2; IsDefault = $true }
            )

            Invoke-CloneDistro -SourceName "Debian" -Distros $distros

            Should -Invoke Copy-WslDistro -ParameterFilter { $SourceName -eq "Debian" -and $TargetName -eq "MyClone" }
        }

        It "Should cancel when no target name provided" {
            Mock Read-Host { "" }
            Mock Write-WarningMsg {}

            Invoke-CloneDistro -SourceName "Debian"

            Should -Invoke Write-WarningMsg -ParameterFilter { $Message -like "*No target name*" }
            Should -Invoke Copy-WslDistro -Times 0
        }
    }
}

Describe "Invoke-ShutdownWsl" {
    Context "When distributions are running" {
        BeforeEach {
            Mock Get-WslDistroList {
                @(
                    [PSCustomObject]@{ Name = "Debian"; State = "Running"; Version = 2; IsDefault = $true },
                    [PSCustomObject]@{ Name = "Ubuntu"; State = "Stopped"; Version = 2; IsDefault = $false }
                )
            } -ParameterFilter { $Detailed }
            Mock Stop-WslSubsystem { }
            Mock Write-Host { }
        }

        It "Should ask for confirmation naming the running distributions" {
            Mock Confirm-DestructiveAction { $true }

            Invoke-ShutdownWsl

            Should -Invoke Confirm-DestructiveAction -Times 1 -ParameterFilter {
                $Action -like "*Debian*" -and $Action -notlike "*Ubuntu*"
            }
        }

        It "Should call Stop-WslSubsystem when confirmed" {
            Mock Confirm-DestructiveAction { $true }

            Invoke-ShutdownWsl

            Should -Invoke Stop-WslSubsystem -Times 1
        }

        It "Should not shut down when denied" {
            Mock Confirm-DestructiveAction { $false }

            Invoke-ShutdownWsl

            Should -Invoke Stop-WslSubsystem -Times 0
        }

        It "Should report the cancellation and skip the continue pause when denied" {
            $script:WslSkipContinuePause = $false
            Mock Confirm-DestructiveAction { $false }
            Mock Write-Status { }

            Invoke-ShutdownWsl

            Should -Invoke Write-Status -ParameterFilter { $Message -like "Cancelled*" }
            $script:WslSkipContinuePause | Should -BeTrue
        }
    }

    Context "When no distributions are running" {
        BeforeEach {
            Mock Get-WslDistroList {
                @([PSCustomObject]@{ Name = "Debian"; State = "Stopped"; Version = 2; IsDefault = $true })
            } -ParameterFilter { $Detailed }
            Mock Stop-WslSubsystem { }
            Mock Write-Host { }
        }

        It "Should ask for confirmation stating that nothing is running" {
            Mock Confirm-DestructiveAction { $true }

            Invoke-ShutdownWsl

            Should -Invoke Confirm-DestructiveAction -Times 1 -ParameterFilter {
                $Action -like "*No distributions are running*" -and $Action -notlike "*Debian*"
            }
        }

        It "Should still call Stop-WslSubsystem when confirmed" {
            Mock Confirm-DestructiveAction { $true }

            Invoke-ShutdownWsl

            Should -Invoke Stop-WslSubsystem -Times 1
        }
    }

    Context "When no distributions are installed" {
        BeforeEach {
            Mock Get-WslDistroList { @() } -ParameterFilter { $Detailed }
            Mock Stop-WslSubsystem { }
            Mock Write-Host { }
        }

        It "Should call Stop-WslSubsystem when confirmed" {
            Mock Confirm-DestructiveAction { $true }

            Invoke-ShutdownWsl

            Should -Invoke Stop-WslSubsystem -Times 1
        }
    }
}

Describe "Invoke-ConfigureWslDefault" {
    BeforeEach {
        Mock Write-Host { }
        Mock Invoke-ConfigureWsl { }
    }

    It "Should call Invoke-ConfigureWsl" {
        Invoke-ConfigureWslDefault

        Should -Invoke Invoke-ConfigureWsl -Times 1
    }

    It "Should pass -Confirm:false to Invoke-ConfigureWsl" {
        Invoke-ConfigureWslDefault

        Should -Invoke Invoke-ConfigureWsl -ParameterFilter { $Confirm -eq $false }
    }

    It "Should display a status message before calling Invoke-ConfigureWsl" {
        Invoke-ConfigureWslDefault

        Should -Invoke Write-Host -ParameterFilter {
            $Object -like "*Applying default WSL global settings*"
        }
    }

    It "Should call Write-Success when done" {
        Invoke-ConfigureWslDefault

        Should -Invoke Write-Host -ParameterFilter {
            $Object -like "*Done*" -and $ForegroundColor -eq "Green"
        }
    }
}

Describe "Invoke-UpdateWsl" {
    BeforeEach {
        Mock Update-WslPlatform { }
        Mock Write-Success { }
        Mock Write-Status { }
        Mock Write-WarningMsg { }
    }

    Context "When a newer version is installed" {
        BeforeEach {
            $script:versions = [System.Collections.Generic.Queue[string]]::new([string[]]@("2.7.14.0", "3.0.1.0"))
            Mock Get-WslPlatformVersion { $script:versions.Dequeue() }
        }

        It "Should ask for confirmation naming the current version" {
            Mock Confirm-DestructiveAction { $true }

            Invoke-UpdateWsl

            Should -Invoke Confirm-DestructiveAction -Times 1 -ParameterFilter { $Action -like "*Update WSL 2.7.14.0*" }
        }

        It "Should update and report the version before and after" {
            Mock Confirm-DestructiveAction { $true }

            Invoke-UpdateWsl

            Should -Invoke Update-WslPlatform -Times 1
            Should -Invoke Write-Success -Times 1 -ParameterFilter { $Message -like "*2.7.14.0 -> 3.0.1.0*" }
        }

        It "Should point to Shutdown WSL instead of shutting down" {
            Mock Confirm-DestructiveAction { $true }
            Mock Stop-WslSubsystem { }

            Invoke-UpdateWsl

            Should -Invoke Write-Status -Times 1 -ParameterFilter { $Message -like "*Shutdown WSL*" }
            Should -Invoke Stop-WslSubsystem -Times 0
        }
    }

    Context "When WSL is already up to date" {
        It "Should say so and not point to a shutdown" {
            Mock Get-WslPlatformVersion { "3.0.1.0" }
            Mock Confirm-DestructiveAction { $true }

            Invoke-UpdateWsl

            Should -Invoke Write-Success -Times 1 -ParameterFilter { $Message -like "*already up to date*3.0.1.0*" }
            Should -Invoke Write-Status -Times 0 -ParameterFilter { $Message -like "*Shutdown WSL*" }
        }
    }

    Context "When the version cannot be read" {
        It "Should still update and warn that the version is unknown" {
            Mock Get-WslPlatformVersion { $null }
            Mock Confirm-DestructiveAction { $true }

            Invoke-UpdateWsl

            Should -Invoke Confirm-DestructiveAction -Times 1 -ParameterFilter { $Action -like "*version unknown*" }
            Should -Invoke Update-WslPlatform -Times 1
            Should -Invoke Write-WarningMsg -Times 1 -ParameterFilter { $Message -like "*Could not read the WSL version*" }
        }
    }

    Context "When the user declines" {
        It "Should not update, report the cancellation and skip the continue pause" {
            Mock Get-WslPlatformVersion { "2.7.14.0" }
            Mock Confirm-DestructiveAction { $false }
            $script:WslSkipContinuePause = $false

            Invoke-UpdateWsl

            Should -Invoke Update-WslPlatform -Times 0
            Should -Invoke Write-Status -Times 1 -ParameterFilter { $Message -eq "Cancelled." }
            $script:WslSkipContinuePause | Should -BeTrue
        }
    }

    Context "When the update fails" {
        It "Should let the error through and report no version change" {
            Mock Get-WslPlatformVersion { "2.7.14.0" }
            Mock Confirm-DestructiveAction { $true }
            Mock Update-WslPlatform { throw "wsl --update failed: exit code 1" }

            { Invoke-UpdateWsl } | Should -Throw "*wsl --update failed*"
            Should -Invoke Write-Success -Times 0
        }
    }
}
