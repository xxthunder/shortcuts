#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }

<#
.SYNOPSIS
    Unit tests for the wsl-manager.bat wrapper.

.DESCRIPTION
    A .bat runs only on Windows, so these tests read the wrapper's command line
    and check how it starts the tool: with pwsh, every argument passed on, and
    exit code 1 when the tool fails.
#>

BeforeAll {
    # The wrapper's commands, without the echo switch and the REM comments.
    $script:commandLines = @(
        Get-Content -LiteralPath (Join-Path $PSScriptRoot 'wsl-manager.bat') |
            Where-Object { $_ -notmatch '^\s*(@echo\s+off|REM\b|$)' }
    )
    $script:commandLine = $script:commandLines -join "`n"
}

Describe 'wsl-manager.bat' {
    <#
    @need test: wsl-manager.bat.runs a single command
    :id: TEST_WSL_WRAPPER_SINGLE_COMMAND
    :tests: REQ_WSL_WRAPPER
    @endneed
    #>
    It 'runs a single command' {
        # Act and Assert
        $script:commandLines.Count | Should -Be 1
    }

    <#
    @need test: wsl-manager.bat.starts the tool with pwsh
    :id: TEST_WSL_WRAPPER_STARTS_PWSH
    :tests: REQ_WSL_WRAPPER
    @endneed
    #>
    It 'starts the tool with pwsh' {
        # Act and Assert
        $script:commandLine | Should -Match '^pwsh(\.exe)?\s'
    }

    <#
    @need test: wsl-manager.bat.runs wsl-manager.ps1 from its own directory with -File and passes every argument
    :id: TEST_WSL_WRAPPER_PASSES_ARGUMENTS
    :tests: REQ_WSL_WRAPPER
    @endneed
    #>
    It 'runs wsl-manager.ps1 from its own directory with -File and passes every argument' {
        # Act and Assert
        $script:commandLine | Should -Match '\s-File\s+"?%~dp0wsl-manager\.ps1"?\s+%\*\s'
    }

    <#
    @need test: wsl-manager.bat.exits with 1 when the tool fails
    :id: TEST_WSL_WRAPPER_EXITS_1_ON_FAILURE
    :tests: REQ_WSL_WRAPPER
    @endneed
    #>
    It 'exits with 1 when the tool fails' {
        # Act and Assert
        $script:commandLine | Should -Match '\|\|\s*exit\s+/b\s+1\s*$'
    }
}
