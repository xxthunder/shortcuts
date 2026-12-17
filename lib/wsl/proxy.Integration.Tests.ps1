#Requires -Version 7.4
#Requires -Modules @{ModuleName = 'Pester'; ModuleVersion = '5.7.1'}

<#
.DESCRIPTION
    Integration tests for Get-PacProxyInNewProcess in lib/wsl/proxy.ps1 (SC-102).
    .NET decides once per process where its system proxy comes from: the proxy variables
    when they are set, otherwise Windows with its PAC file. These tests start real pwsh
    processes, make .NET keep the proxy from the variables first, and check that the PAC
    lookup does not return it. They touch neither WSL nor the machine's settings.
#>

Describe "PAC lookup after .NET kept the proxy from the proxy variables" -Tag "Integration" {
    BeforeAll {
        $script:marker = 'http://127.0.0.1:65001'
        $script:repoRoot = (Resolve-Path "$PSScriptRoot\..\..").Path

        # One process: the variables point to the marker, .NET keeps it, then the lookup runs.
        $script:session = pwsh -NoProfile -NonInteractive -Command {
            param($RepoRoot, $Marker)

            $env:HTTP_PROXY = $Marker
            $env:HTTPS_PROXY = $Marker
            $names = 'HTTP_PROXY', 'HTTPS_PROXY', 'SETPROXY_LIBRARY_MODE'
            $before = $names | ForEach-Object { [Environment]::GetEnvironmentVariable($_) }

            # The first system-proxy lookup of the process: .NET keeps the marker from here on.
            $kept = [System.Net.WebRequest]::GetSystemWebProxy().GetProxy([Uri]'https://www.microsoft.com')

            . "$RepoRoot\lib\wsl\proxy.ps1"
            # Windows resolves with its own settings; the value only passes the "is there a PAC" check.
            $settings = [PSCustomObject]@{ AutoConfigURL = 'http://pac.invalid/proxy.pac' }
            $result = Get-PacProxyInNewProcess -InternetSettings $settings -ProbeUrl 'https://www.microsoft.com'

            $after = $names | ForEach-Object { [Environment]::GetEnvironmentVariable($_) }
            [PSCustomObject]@{
                KeptAuthority = $kept.Authority
                Result        = $result
                Before        = @($before)
                After         = @($after)
            }
        } -args $script:repoRoot, $script:marker
    }

    It "Should not return the proxy .NET kept from the proxy variables" {
        # Arrange
        # The session of BeforeAll is the Act: one process serves both tests.

        # Assert
        $script:session.KeptAuthority | Should -Be '127.0.0.1:65001' -Because 'the precondition is that .NET kept the marker'
        $script:session.Result | Should -Not -BeNullOrEmpty
        $script:session.Result.ProxyUrl | Should -Not -Match '127\.0\.0\.1:65001'
    }

    It "Should leave the proxy variables of the session unchanged" {
        # Arrange
        # The session of BeforeAll is the Act: one process serves both tests.

        # Assert
        $script:session.After | Should -HaveCount 3
        $script:session.After | Should -Be $script:session.Before
    }
}
