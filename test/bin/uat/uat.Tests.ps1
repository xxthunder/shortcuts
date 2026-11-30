#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }

<#
.SYNOPSIS
    Tests for the UAT fixture scripts in test/bin/uat.

.DESCRIPTION
    Runs each fixture as Command Palette would start it, a .ps1 through pwsh
    -File and a .bat or .cmd through cmd.exe /c, and checks its exit code and
    output. The .bat and .cmd cases need cmd.exe and run on Windows only.
#>

BeforeDiscovery {
    $script:ps1Cases = @(
        @{ Name = 'uat-ok.ps1'; Arguments = @(); ExitCode = 0; Output = 'uat-ok: done' }
        @{ Name = 'uat-fail.ps1'; Arguments = @(); ExitCode = 3; Output = 'uat-fail: failing with exit code 3' }
        @{ Name = 'uat-throw.ps1'; Arguments = @(); ExitCode = 1; Output = 'uat-throw: terminating error' }
        @{ Name = 'uat-args.ps1'; Arguments = @('one', 'two three'); ExitCode = 0; Output = "[one]`n[two three]" }
    )
    $script:batchCases = foreach ($extension in '.bat', '.cmd') {
        @{ Name = "uat-ok$extension"; Arguments = ''; ExitCode = 0; Output = 'uat-ok: done' }
        @{ Name = "uat-fail$extension"; Arguments = ''; ExitCode = 3; Output = 'uat-fail: failing with exit code 3' }
        @{ Name = "uat-args$extension"; Arguments = 'one "two three"'; ExitCode = 0; Output = "[one]`n[two three]" }
    }
}

Describe 'UAT fixture <Name>' -ForEach $script:ps1Cases {
    It 'exits <ExitCode> and prints the expected output' {
        $path = Join-Path $PSScriptRoot $Name

        $printed = & pwsh -NoProfile -ExecutionPolicy Bypass -File $path @Arguments 2>&1
        $exitCode = $LASTEXITCODE

        $exitCode | Should -Be $ExitCode
        ($printed -join "`n") | Should -Match ([regex]::Escape($Output))
    }
}

# cmd.exe exists on Windows only; the repo runs on pwsh 7.4+, where $IsWindows is defined.
Describe 'UAT fixture <Name>' -ForEach $script:batchCases -Skip:(-not $IsWindows) {
    It 'exits <ExitCode> and prints the expected output' {
        $path = Join-Path $PSScriptRoot $Name
        # ProcessStartInfo hands the command line to cmd.exe untouched, as Command Palette does;
        # PowerShell's native argument passing would quote it again.
        $startInfo = [System.Diagnostics.ProcessStartInfo]::new('cmd.exe', "/d /s /c `"`"$path`" $Arguments`"")
        $startInfo.UseShellExecute = $false
        $startInfo.RedirectStandardOutput = $true
        $startInfo.RedirectStandardError = $true
        $process = [System.Diagnostics.Process]::Start($startInfo)
        $printed = ($process.StandardOutput.ReadToEnd() + $process.StandardError.ReadToEnd()) -split "`r?`n"
        $process.WaitForExit()
        $exitCode = $process.ExitCode

        $exitCode | Should -Be $ExitCode
        ($printed -join "`n") | Should -Match ([regex]::Escape($Output))
    }
}
