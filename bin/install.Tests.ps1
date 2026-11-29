#Requires -Version 7.4

<#
.SYNOPSIS
    Tests for bin/install.ps1 — self-contained installer (FEAT-004).
#>

BeforeAll {
    . "$PSScriptRoot\..\test\bin\lib\TestIsolation.ps1"
    Start-SutIsolation
    $script:installScript = Join-Path $PSScriptRoot 'install.ps1'
}

AfterAll {
    Stop-SutIsolation
}

Describe 'Install-Scoop' {
    BeforeAll {
        . $script:installScript -InPlace
    }

    Context 'when Scoop is already installed' {
        BeforeAll {
            Mock Get-Command { return @{ Name = 'scoop' } } -ParameterFilter { $Name -eq 'scoop' }
            Mock Invoke-CommandLine {}
            Mock Invoke-Expression {}
            Mock Invoke-RestMethod {}
        }

        It 'skips installation' {
            Install-Scoop
            Should -Not -Invoke Invoke-RestMethod
            Should -Not -Invoke Invoke-Expression
        }
    }

    Context 'when Scoop is not installed' {
        BeforeAll {
            Mock Get-Command { $null } -ParameterFilter { $Name -eq 'scoop' }
            Mock Invoke-RestMethod { 'echo "scoop installer"' }
            Mock Invoke-Expression {}
            Mock Initialize-EnvPath {}
        }

        It 'downloads and runs Scoop installer' {
            Install-Scoop
            Should -Invoke Invoke-RestMethod -Times 1
            Should -Invoke Invoke-Expression -Times 1
        }

        It 'refreshes PATH after installation' {
            Install-Scoop
            Should -Invoke Initialize-EnvPath -Times 1
        }
    }
}

Describe 'Install-ScoopDependency' {
    BeforeAll {
        . $script:installScript -InPlace
    }

    BeforeEach {
        Mock Invoke-CommandLine {}
    }

    It 'installs dependencies in the correct order: lessmsi, 7zip, innounp, dark' {
        $script:order = @()
        Mock Invoke-CommandLine {
            $script:order += $CommandLine
        }

        Install-ScoopDependency

        $script:order.Count | Should -Be 4
        $script:order[0] | Should -Match 'lessmsi'
        $script:order[1] | Should -Match '7zip'
        $script:order[2] | Should -Match 'innounp'
        $script:order[3] | Should -Match 'dark'
    }

    It 'uses StopAtError false so missing deps do not abort' {
        Mock Invoke-CommandLine {} -ParameterFilter { $StopAtError -eq $false }

        Install-ScoopDependency

        Should -Invoke Invoke-CommandLine -Times 4 -ParameterFilter { $StopAtError -eq $false }
    }
}

Describe 'Install-Git' {
    BeforeAll {
        . $script:installScript -InPlace
    }

    Context 'when git is already in PATH' {
        BeforeAll {
            Mock Get-Command { return @{ Name = 'git' } } -ParameterFilter { $Name -eq 'git' }
            Mock Invoke-CommandLine {}
        }

        It 'skips installation' {
            Install-Git
            Should -Not -Invoke Invoke-CommandLine
        }
    }

    Context 'when git is not in PATH' {
        BeforeAll {
            Mock Get-Command { $null } -ParameterFilter { $Name -eq 'git' }
            Mock Invoke-CommandLine {}
            Mock Initialize-EnvPath {}
        }

        It 'installs git via scoop' {
            Install-Git
            Should -Invoke Invoke-CommandLine -Times 1 -ParameterFilter {
                $CommandLine -like '*scoop install git*'
            }
        }

        It 'refreshes PATH after installation' {
            Install-Git
            Should -Invoke Initialize-EnvPath -Times 1
        }
    }
}

Describe 'Install-MandatoryToolset' {
    BeforeAll {
        . $script:installScript -InPlace
    }

    BeforeEach {
        Mock Invoke-CommandLine {}
    }

    It 'imports scoop_mandatory.json' {
        Install-MandatoryToolset
        Should -Invoke Invoke-CommandLine -Times 1 -ParameterFilter {
            $CommandLine -like '*scoop import*scoop_mandatory.json*'
        }
    }
}

Describe 'Install-OptionalToolset' {
    BeforeAll {
        . $script:installScript -InPlace
    }

    BeforeEach {
        Mock Invoke-CommandLine {}
    }

    Context 'in CI environment' {
        BeforeAll {
            Mock Test-RunningInCIorTestEnvironment { return $true }
        }

        It 'skips optional tools without prompting' {
            Install-OptionalToolset
            Should -Not -Invoke Invoke-CommandLine
        }
    }

    Context 'in interactive environment without -Force' {
        BeforeAll {
            Mock Test-RunningInCIorTestEnvironment { return $false }
            Mock Get-UserConfirmation { return $true }
        }

        It 'prompts user and installs when confirmed' {
            Install-OptionalToolset
            Should -Invoke Get-UserConfirmation -Times 1
            Should -Invoke Invoke-CommandLine -Times 1 -ParameterFilter {
                $CommandLine -like '*scoop import*scoop_optional.json*'
            }
        }
    }

    Context 'in interactive environment when user declines' {
        BeforeAll {
            Mock Test-RunningInCIorTestEnvironment { return $false }
            Mock Get-UserConfirmation { return $false }
        }

        It 'does not install optional tools' {
            Install-OptionalToolset
            Should -Not -Invoke Invoke-CommandLine
        }
    }

    Context 'with -Force switch' {
        BeforeAll {
            Mock Test-RunningInCIorTestEnvironment { return $false }
            Mock Get-UserConfirmation {}
        }

        It 'installs without prompting' {
            Install-OptionalToolset -Force
            Should -Not -Invoke Get-UserConfirmation
            Should -Invoke Invoke-CommandLine -Times 1 -ParameterFilter {
                $CommandLine -like '*scoop import*scoop_optional.json*'
            }
        }
    }
}

Describe 'Install-PwshSpectreDependency' {
    BeforeAll {
        . $script:installScript -InPlace
    }

    Context 'when PwshSpectreConsole is already installed' {
        BeforeAll {
            Mock Get-InstalledModule { return @{ Name = 'PwshSpectreConsole'; Version = '2.1.0' } } -ParameterFilter { $Name -eq 'PwshSpectreConsole' }
            Mock Install-Module {}
            Mock Write-Host {}
        }

        It 'skips installation' {
            Install-PwshSpectreDependency
            Should -Not -Invoke Install-Module
        }
    }

    Context 'when PwshSpectreConsole is not installed' {
        BeforeAll {
            Mock Get-InstalledModule { $null } -ParameterFilter { $Name -eq 'PwshSpectreConsole' }
            Mock Get-PackageProvider { return @{ Name = 'NuGet' } } -ParameterFilter { $Name -eq 'NuGet' }
            Mock Install-Module {}
            Mock Write-Host {}
        }

        It 'installs PwshSpectreConsole from PSGallery' {
            Install-PwshSpectreDependency
            Should -Invoke Install-Module -Times 1 -ParameterFilter {
                $Name -eq 'PwshSpectreConsole' -and
                $Repository -eq 'PSGallery' -and
                $Scope -eq 'CurrentUser'
            }
        }
    }

    Context 'when NuGet provider is missing' {
        BeforeAll {
            Mock Get-InstalledModule { $null } -ParameterFilter { $Name -eq 'PwshSpectreConsole' }
            Mock Get-PackageProvider { $null } -ParameterFilter { $Name -eq 'NuGet' }
            Mock Install-PackageProvider {}
            Mock Install-Module {}
            Mock Write-Host {}
        }

        It 'installs NuGet provider before the module' {
            Install-PwshSpectreDependency
            Should -Invoke Install-PackageProvider -Times 1 -ParameterFilter {
                $Name -eq 'NuGet' -and
                $Scope -eq 'CurrentUser'
            }
            Should -Invoke Install-Module -Times 1
        }
    }
}

Describe 'New-Shortcut' {
    BeforeAll {
        . $script:installScript -InPlace
    }

    It 'creates a .lnk shortcut with the correct target path' {
        $script:savedPath = $null
        $mockShortcut = [PSCustomObject]@{ TargetPath = '' }
        $mockShortcut | Add-Member -MemberType ScriptMethod -Name Save -Value { $script:savedPath = $this.TargetPath }
        $mockShell = [PSCustomObject]@{}
        $mockShell | Add-Member -MemberType ScriptMethod -Name CreateShortcut -Value { param([string]$lnkPath) $script:createdLnk = $lnkPath; $mockShortcut } -Force
        Mock New-Object { $mockShell } -ParameterFilter { $ComObject -eq 'WScript.Shell' }

        New-Shortcut -target 'C:\test.lnk' -path 'C:\target.exe'

        $mockShortcut.TargetPath | Should -Be 'C:\target.exe'
    }

    It 'supports -WhatIf and does not create shortcut' {
        Mock New-Object {}

        New-Shortcut -target 'C:\test.lnk' -path 'C:\target.exe' -WhatIf

        Should -Not -Invoke New-Object
    }
}

Describe 'New-StartupShortcut' {
    BeforeAll {
        . $script:installScript -InPlace
    }

    It 'delegates to New-Shortcut with the startup folder path' {
        Mock New-Shortcut {}

        New-StartupShortcut -Name 'myapp' -path 'C:\myapp.exe'

        $expectedDir = Join-Path $env:APPDATA "Microsoft\Windows\Start Menu\Programs\Startup"
        $expectedLnk = Join-Path $expectedDir 'myapp.lnk'
        Should -Invoke New-Shortcut -Times 1 -ParameterFilter {
            $target -eq $expectedLnk -and $path -eq 'C:\myapp.exe'
        }
    }

    It 'supports -WhatIf and does not delegate' {
        Mock New-Shortcut {}

        New-StartupShortcut -Name 'myapp' -path 'C:\myapp.exe' -WhatIf

        Should -Not -Invoke New-Shortcut
    }
}

Describe 'Start-Launcher' {
    BeforeAll {
        . $script:installScript -InPlace
        $script:originalUserProfile = $Env:USERPROFILE
    }

    BeforeEach {
        $Env:USERPROFILE = Join-Path $TestDrive 'home'
        Mock Start-Process {}
    }

    AfterEach {
        $Env:USERPROFILE = $script:originalUserProfile
    }

    AfterAll {
        $Env:USERPROFILE = $script:originalUserProfile
    }

    It 'starts PowerToys only outside CI' {
        Mock Test-RunningInCIorTestEnvironment { $false }
        Mock Get-Process { $null } -ParameterFilter { $Name -contains 'PowerToys' }

        Start-Launcher

        Should -Invoke Start-Process -Times 1 -Exactly
        Should -Invoke Start-Process -Times 1 -Exactly -ParameterFilter {
            $FilePath -eq (Join-Path $Env:USERPROFILE 'scoop\apps\powertoys\current\PowerToys.exe')
        }
        Should -Invoke Start-Process -Times 0 -Exactly -ParameterFilter {
            $FilePath -like '*keypirinha*'
        }
    }

    It 'starts no launcher in CI' {
        Mock Test-RunningInCIorTestEnvironment { $true }

        Start-Launcher -Restart

        Should -Invoke Start-Process -Times 0
    }

    Context 'with PowerToys running' {
        BeforeEach {
            Mock Test-RunningInCIorTestEnvironment { $false }
            Mock Get-Process { @([pscustomobject]@{ Name = 'PowerToys'; Id = 42 }) } -ParameterFilter { $Name -contains 'PowerToys' }
            Mock Stop-Process {}
            Mock Wait-Process {}
        }

        It 'starts no second PowerToys when nothing has to be restarted' {
            Start-Launcher

            Should -Invoke Start-Process -Times 0 -Exactly
            Should -Invoke Stop-Process -Times 0 -Exactly
        }

        It 'stops PowerToys, Command Palette and the extension and starts PowerToys again with -Restart' {
            Start-Launcher -Restart

            Should -Invoke Get-Process -Times 1 -Exactly -ParameterFilter {
                ($Name -contains 'PowerToys') -and ($Name -contains 'Microsoft.CmdPal.UI') -and ($Name -contains 'CmdPal.Extension.Shortcuts')
            }
            Should -Invoke Stop-Process -Times 1 -Exactly
            Should -Invoke Start-Process -Times 1 -Exactly -ParameterFilter {
                $FilePath -eq (Join-Path $Env:USERPROFILE 'scoop\apps\powertoys\current\PowerToys.exe')
            }
        }
    }

    It 'warns and starts nothing when PowerToys cannot be stopped' {
        Mock Test-RunningInCIorTestEnvironment { $false }
        Mock Get-Process { @([pscustomobject]@{ Name = 'PowerToys'; Id = 42 }) } -ParameterFilter { $Name -contains 'PowerToys' }
        Mock Stop-Process { throw 'Access is denied' }
        Mock Wait-Process {}

        # Called directly (not in a scriptblock) so $w lands in this scope; a throw still fails the It.
        Start-Launcher -Restart -WarningVariable w -WarningAction SilentlyContinue

        Should -Invoke Start-Process -Times 0 -Exactly
        $w | Should -Match 'restart PowerToys'
    }

    It 'just starts PowerToys with -Restart when it is not running' {
        Mock Test-RunningInCIorTestEnvironment { $false }
        Mock Get-Process { $null } -ParameterFilter { $Name -contains 'PowerToys' }
        Mock Stop-Process {}

        Start-Launcher -Restart

        Should -Invoke Stop-Process -Times 0 -Exactly
        Should -Invoke Start-Process -Times 1 -Exactly
    }
}

Describe 'scoop_mandatory.json' {
    BeforeAll {
        $script:manifest = Get-Content (Join-Path $PSScriptRoot '..\scoop_mandatory.json') -Raw | ConvertFrom-Json
    }

    It 'lists powertoys from the extras bucket' {
        $entries = @($script:manifest.apps | Where-Object { $_.Name -eq 'powertoys' })

        $entries | Should -HaveCount 1
        $entries[0].Source | Should -Be 'extras'
    }

    It 'lists no keypirinha entry' {
        @($script:manifest.apps | Where-Object { $_.Name -eq 'keypirinha' }) | Should -HaveCount 0
    }

    It 'adds the bucket xxthunder-scoop-apps' {
        $entries = @($script:manifest.buckets | Where-Object { $_.Name -eq 'xxthunder-scoop-apps' })

        $entries | Should -HaveCount 1
        $entries[0].Source | Should -Be 'https://github.com/xxthunder/xxthunder-scoop-apps'
    }

    It 'lists cmdpal-shortcuts from xxthunder-scoop-apps after powertoys' {
        $names = @($script:manifest.apps | ForEach-Object Name)
        $entries = @($script:manifest.apps | Where-Object { $_.Name -eq 'cmdpal-shortcuts' })

        $entries | Should -HaveCount 1
        $entries[0].Source | Should -Be 'xxthunder-scoop-apps'
        [array]::IndexOf($names, 'cmdpal-shortcuts') | Should -BeGreaterThan ([array]::IndexOf($names, 'powertoys'))
    }
}

Describe 'Set-CommandPaletteHotkey' {
    BeforeAll {
        . $script:installScript -InPlace
        $script:originalLocalAppData = $Env:LOCALAPPDATA
    }

    BeforeEach {
        $script:settings = Join-Path $TestDrive 'cp\LocalState\settings.json'
        Remove-Item (Split-Path $script:settings -Parent) -Recurse -Force -ErrorAction SilentlyContinue
    }

    AfterEach {
        $Env:LOCALAPPDATA = $script:originalLocalAppData
    }

    AfterAll {
        $Env:LOCALAPPDATA = $script:originalLocalAppData
    }

    It 'creates the directory and a file holding only Hotkey when there is none' {
        Set-CommandPaletteHotkey -SettingsPath $script:settings

        $json = Get-Content $script:settings -Raw | ConvertFrom-Json
        @($json.PSObject.Properties.Name) | Should -Be @('Hotkey')
        $json.Hotkey.win | Should -BeFalse
        $json.Hotkey.ctrl | Should -BeFalse
        $json.Hotkey.alt | Should -BeTrue
        $json.Hotkey.shift | Should -BeFalse
        $json.Hotkey.code | Should -Be 32
        $json.Hotkey.key | Should -Be ''
    }

    It 'sets Alt+Space and keeps every other key of an existing file' {
        New-Item -ItemType Directory -Path (Split-Path $script:settings -Parent) -Force | Out-Null
        Set-Content -Path $script:settings -Value '{"Hotkey":{"win":true,"ctrl":false,"alt":true,"shift":false,"code":32,"key":""},"ShowAppDetails":true,"Dock":{"Enabled":true}}'

        Set-CommandPaletteHotkey -SettingsPath $script:settings

        $json = Get-Content $script:settings -Raw | ConvertFrom-Json
        $json.Hotkey.win | Should -BeFalse
        $json.Hotkey.ctrl | Should -BeFalse
        $json.Hotkey.alt | Should -BeTrue
        $json.Hotkey.shift | Should -BeFalse
        $json.Hotkey.code | Should -Be 32
        $json.Hotkey.key | Should -Be ''
        $json.ShowAppDetails | Should -BeTrue
        $json.Dock.Enabled | Should -BeTrue
    }

    It 'writes nothing with -WhatIf' {
        Set-CommandPaletteHotkey -SettingsPath $script:settings -WhatIf

        Test-Path $script:settings | Should -BeFalse
    }

    It 'leaves an existing file unchanged with -WhatIf' {
        New-Item -ItemType Directory -Path (Split-Path $script:settings -Parent) -Force | Out-Null
        $original = '{"Hotkey":{"win":true,"ctrl":false,"alt":true,"shift":false,"code":32,"key":""}}'
        Set-Content -Path $script:settings -Value $original

        Set-CommandPaletteHotkey -SettingsPath $script:settings -WhatIf

        (Get-Content $script:settings -Raw).Trim() | Should -Be $original
    }

    It 'treats an empty file as no file' {
        New-Item -ItemType Directory -Path (Split-Path $script:settings -Parent) -Force | Out-Null
        [System.IO.File]::WriteAllBytes($script:settings, [byte[]]@())

        Set-CommandPaletteHotkey -SettingsPath $script:settings

        $json = Get-Content $script:settings -Raw | ConvertFrom-Json
        $json.Hotkey.alt | Should -BeTrue
        $json.Hotkey.code | Should -Be 32
    }

    It 'treats a whitespace-only file as no file' {
        New-Item -ItemType Directory -Path (Split-Path $script:settings -Parent) -Force | Out-Null
        [System.IO.File]::WriteAllText($script:settings, "  `r`n ")

        Set-CommandPaletteHotkey -SettingsPath $script:settings

        $json = Get-Content $script:settings -Raw | ConvertFrom-Json
        $json.Hotkey.alt | Should -BeTrue
        $json.Hotkey.code | Should -Be 32
    }

    It 'leaves a malformed file untouched and warns' {
        New-Item -ItemType Directory -Path (Split-Path $script:settings -Parent) -Force | Out-Null
        [System.IO.File]::WriteAllText($script:settings, '{ not json')
        $before = [System.IO.File]::ReadAllBytes($script:settings)

        # Called directly (not in a scriptblock) so $w lands in this scope; a throw still fails the It.
        Set-CommandPaletteHotkey -SettingsPath $script:settings -WarningVariable w -WarningAction SilentlyContinue

        [System.IO.File]::ReadAllBytes($script:settings) | Should -Be $before
        $w | Should -Not -BeNullOrEmpty
    }

    It 'leaves a file whose root is not an object untouched and warns' {
        New-Item -ItemType Directory -Path (Split-Path $script:settings -Parent) -Force | Out-Null
        [System.IO.File]::WriteAllText($script:settings, '[1,2]')
        $before = [System.IO.File]::ReadAllBytes($script:settings)

        # Called directly (not in a scriptblock) so $w lands in this scope; a throw still fails the It.
        Set-CommandPaletteHotkey -SettingsPath $script:settings -WarningVariable w -WarningAction SilentlyContinue

        [System.IO.File]::ReadAllBytes($script:settings) | Should -Be $before
        $w | Should -Not -BeNullOrEmpty
    }

    It 'writes UTF-8 without a byte order mark' {
        Set-CommandPaletteHotkey -SettingsPath $script:settings

        $bytes = [System.IO.File]::ReadAllBytes($script:settings)
        ($bytes[0..2] -join ',') | Should -Not -Be '239,187,191'
    }

    It 'keeps non-ASCII settings intact' {
        $alias = 'M' + [char]0xFC + 'ller ' + [char]0x2713 + ' ' + [char]0x65E5 + [char]0x672C
        New-Item -ItemType Directory -Path (Split-Path $script:settings -Parent) -Force | Out-Null
        $text = '{"Alias":"' + $alias + '","Hotkey":{"win":true,"ctrl":false,"alt":true,"shift":false,"code":32,"key":""}}'
        [System.IO.File]::WriteAllText($script:settings, $text, (New-Object System.Text.UTF8Encoding $false))

        Set-CommandPaletteHotkey -SettingsPath $script:settings

        $json = [System.IO.File]::ReadAllText($script:settings, (New-Object System.Text.UTF8Encoding $false)) | ConvertFrom-Json
        $json.Alias | Should -BeExactly $alias
        $json.Hotkey.alt | Should -BeTrue
        $json.Hotkey.win | Should -BeFalse
    }

    It 'reports a change once and leaves an unchanged file untouched' {
        Set-CommandPaletteHotkey -SettingsPath $script:settings | Should -BeTrue
        $before = (Get-Item $script:settings).LastWriteTimeUtc
        $bytes = [System.IO.File]::ReadAllBytes($script:settings)

        Set-CommandPaletteHotkey -SettingsPath $script:settings | Should -BeFalse

        [System.IO.File]::ReadAllBytes($script:settings) | Should -Be $bytes
        (Get-Item $script:settings).LastWriteTimeUtc | Should -Be $before
    }

    It 'reports no change when the file holds the same hotkey with its keys in another order' {
        New-Item -ItemType Directory -Path (Split-Path $script:settings -Parent) -Force | Out-Null
        Set-Content -Path $script:settings -Value '{"Hotkey":{"key":"","code":32,"shift":false,"alt":true,"ctrl":false,"win":false},"ShowAppDetails":true}'

        Set-CommandPaletteHotkey -SettingsPath $script:settings | Should -BeFalse
    }

    It 'sets Win+Alt+Space with -Hotkey Win+Alt+Space' {
        Set-CommandPaletteHotkey -Hotkey 'Win+Alt+Space' -SettingsPath $script:settings

        $json = Get-Content $script:settings -Raw | ConvertFrom-Json
        $json.Hotkey.win | Should -BeTrue
        $json.Hotkey.alt | Should -BeTrue
        $json.Hotkey.ctrl | Should -BeFalse
        $json.Hotkey.shift | Should -BeFalse
        $json.Hotkey.code | Should -Be 32
    }

    It 'defaults to the Command Palette package settings under LOCALAPPDATA' {
        $Env:LOCALAPPDATA = Join-Path $TestDrive 'local'

        Set-CommandPaletteHotkey

        $expected = Join-Path $Env:LOCALAPPDATA 'Packages\Microsoft.CommandPalette_8wekyb3d8bbwe\LocalState\settings.json'
        Test-Path $expected | Should -BeTrue
        (Get-Content $expected -Raw | ConvertFrom-Json).Hotkey.alt | Should -BeTrue
    }
}

Describe 'Set-ShortcutsExtensionPattern' {
    BeforeAll {
        . $script:installScript -InPlace
        $script:originalLocalAppData = $Env:LOCALAPPDATA
        $script:patternsKey = 'CmdPal.Extension.Shortcuts.Patterns'
    }

    BeforeEach {
        $script:settings = Join-Path $TestDrive 'ext\LocalState\settings.json'
        Remove-Item (Split-Path $script:settings -Parent) -Recurse -Force -ErrorAction SilentlyContinue
    }

    AfterEach {
        $Env:LOCALAPPDATA = $script:originalLocalAppData
    }

    AfterAll {
        $Env:LOCALAPPDATA = $script:originalLocalAppData
    }

    It 'writes both shortcuts folders, one per line, with %USERPROFILE% unexpanded' {
        Set-ShortcutsExtensionPattern -SettingsPath $script:settings

        $json = Get-Content $script:settings -Raw | ConvertFrom-Json
        @($json.PSObject.Properties.Name) | Should -Be @($script:patternsKey)
        $json.$script:patternsKey -split "`r?`n" | Should -Be @(
            '%USERPROFILE%\shortcuts\**',
            '%USERPROFILE%\shortcuts_private\**')
    }

    It 'reports a change only when the folders change' {
        Set-ShortcutsExtensionPattern -SettingsPath $script:settings | Should -BeTrue
        Set-ShortcutsExtensionPattern -SettingsPath $script:settings | Should -BeFalse
    }

    It 'replaces the patterns and keeps every other setting' {
        New-Item -ItemType Directory -Path (Split-Path $script:settings -Parent) -Force | Out-Null
        Set-Content -Path $script:settings -Value '{"CmdPal.Extension.Shortcuts.Patterns":"C:\\old\\**","CmdPal.Extension.Shortcuts.Extensions":".url .lnk"}'

        Set-ShortcutsExtensionPattern -SettingsPath $script:settings

        $json = Get-Content $script:settings -Raw | ConvertFrom-Json
        $json.$script:patternsKey | Should -Not -Match 'old'
        $json.'CmdPal.Extension.Shortcuts.Extensions' | Should -Be '.url .lnk'
    }

    It 'writes nothing with -WhatIf' {
        Set-ShortcutsExtensionPattern -SettingsPath $script:settings -WhatIf

        Test-Path $script:settings | Should -BeFalse
    }

    It 'leaves a malformed file untouched and warns' {
        New-Item -ItemType Directory -Path (Split-Path $script:settings -Parent) -Force | Out-Null
        [System.IO.File]::WriteAllText($script:settings, '{ not json')
        $before = [System.IO.File]::ReadAllBytes($script:settings)

        # Called directly (not in a scriptblock) so $w lands in this scope; a throw still fails the It.
        Set-ShortcutsExtensionPattern -SettingsPath $script:settings -WarningVariable w -WarningAction SilentlyContinue

        [System.IO.File]::ReadAllBytes($script:settings) | Should -Be $before
        $w | Should -Not -BeNullOrEmpty
    }

    It 'defaults to the settings of the Store package under LOCALAPPDATA' {
        $Env:LOCALAPPDATA = Join-Path $TestDrive 'local'

        Set-ShortcutsExtensionPattern

        $expected = Join-Path $Env:LOCALAPPDATA 'Packages\karnomag.ShortcutsforCommandPalette_nsydvkza7yaey\LocalState\settings.json'
        Test-Path $expected | Should -BeTrue
        (Get-Content $expected -Raw | ConvertFrom-Json).$script:patternsKey | Should -Match 'shortcuts_private'
    }
}

Describe 'ConvertTo-CanonicalHotkey' {
    BeforeAll {
        . $script:installScript -InPlace
    }

    It 'writes <Text> as <Expected>' -ForEach @(
        @{ Text = 'Alt+Space'; Expected = 'Alt+Space' }
        @{ Text = ' alt + space '; Expected = 'Alt+Space' }
        @{ Text = 'Alt+Win+Space'; Expected = 'Win+Alt+Space' }
        @{ Text = 'win+alt+SPACE'; Expected = 'Win+Alt+Space' }
        @{ Text = 'Ctrl+Win+K'; Expected = 'Win+Ctrl+K' }
        @{ Text = 'Shift+Alt+Return'; Expected = 'Alt+Shift+Return' }
        @{ Text = 'F12'; Expected = 'F12' }
        @{ Text = ' LWin+Alt+Space '; Expected = 'LWin+Alt+Space' }
        @{ Text = 'Control+Alt+Space'; Expected = 'Control+Alt+Space' }
    ) {
        ConvertTo-CanonicalHotkey $Text | Should -BeExactly $Expected
    }

    It 'returns nothing for an empty value' {
        ConvertTo-CanonicalHotkey '  ' | Should -BeNullOrEmpty
    }
}

Describe 'Keypirinha hotkey in Keypirinha.ini' {
    BeforeAll {
        . $script:installScript -InPlace
    }

    BeforeEach {
        $script:ini = Join-Path $TestDrive 'kp\portable\Profile\User\Keypirinha.ini'
        Remove-Item (Join-Path $TestDrive 'kp') -Recurse -Force -ErrorAction SilentlyContinue
    }

    It 'reads hotkey_run of [app] in canonical form' {
        New-Item -ItemType Directory -Path (Split-Path $script:ini -Parent) -Force | Out-Null
        [System.IO.File]::WriteAllText($script:ini, "[app]`r`nlaunch_at_startup = yes`r`nhotkey_run = alt+space`r`n`r`n[gui]`r`ntheme = Anthracite`r`n")

        Get-KeypirinhaHotkey -IniPath $script:ini | Should -BeExactly 'Alt+Space'
    }

    It 'reads nothing when hotkey_run is only commented out or in another section' {
        New-Item -ItemType Directory -Path (Split-Path $script:ini -Parent) -Force | Out-Null
        [System.IO.File]::WriteAllText($script:ini, "[app]`r`n#hotkey_run = Alt+Space`r`n[gui]`r`nhotkey_run = Alt+Space`r`n")

        Get-KeypirinhaHotkey -IniPath $script:ini | Should -BeNullOrEmpty
    }

    It 'reads nothing when there is no file' {
        Get-KeypirinhaHotkey -IniPath $script:ini | Should -BeNullOrEmpty
    }

    It 'replaces hotkey_run in [app] and keeps every other line' {
        New-Item -ItemType Directory -Path (Split-Path $script:ini -Parent) -Force | Out-Null
        [System.IO.File]::WriteAllText($script:ini, "[app]`r`nlaunch_at_startup = yes`r`nhotkey_run = Alt+Space`r`n`r`n[gui]`r`ntheme = Anthracite`r`n")

        Set-KeypirinhaHotkey -Hotkey 'Win+Alt+Space' -IniPath $script:ini

        [System.IO.File]::ReadAllText($script:ini) | Should -BeExactly "[app]`r`nlaunch_at_startup = yes`r`nhotkey_run = Win+Alt+Space`r`n`r`n[gui]`r`ntheme = Anthracite`r`n"
    }

    It 'keeps LF line endings and no byte order mark' {
        New-Item -ItemType Directory -Path (Split-Path $script:ini -Parent) -Force | Out-Null
        [System.IO.File]::WriteAllText($script:ini, "[app]`nhotkey_run = Alt+Space`n[gui]`ntheme = Anthracite`n")

        Set-KeypirinhaHotkey -Hotkey 'Win+Alt+Space' -IniPath $script:ini

        [System.IO.File]::ReadAllText($script:ini) | Should -BeExactly "[app]`nhotkey_run = Win+Alt+Space`n[gui]`ntheme = Anthracite`n"
    }

    It 'keeps a UTF-8 byte order mark' {
        New-Item -ItemType Directory -Path (Split-Path $script:ini -Parent) -Force | Out-Null
        [System.IO.File]::WriteAllText($script:ini, "[app]`r`nhotkey_run = Alt+Space`r`n", (New-Object System.Text.UTF8Encoding $true))

        Set-KeypirinhaHotkey -Hotkey 'Win+Alt+Space' -IniPath $script:ini

        $bytes = [System.IO.File]::ReadAllBytes($script:ini)
        ($bytes[0..2] -join ',') | Should -Be '239,187,191'
        Get-KeypirinhaHotkey -IniPath $script:ini | Should -BeExactly 'Win+Alt+Space'
    }

    It 'adds hotkey_run right below [app] when the section has none' {
        New-Item -ItemType Directory -Path (Split-Path $script:ini -Parent) -Force | Out-Null
        [System.IO.File]::WriteAllText($script:ini, "[app]`r`n#hotkey_run = Ctrl+Win+K`r`n[gui]`r`ntheme = Anthracite`r`n")

        Set-KeypirinhaHotkey -Hotkey 'Win+Alt+Space' -IniPath $script:ini

        [System.IO.File]::ReadAllText($script:ini) | Should -BeExactly "[app]`r`nhotkey_run = Win+Alt+Space`r`n#hotkey_run = Ctrl+Win+K`r`n[gui]`r`ntheme = Anthracite`r`n"
    }

    It 'adds an [app] section when the file has none' {
        New-Item -ItemType Directory -Path (Split-Path $script:ini -Parent) -Force | Out-Null
        [System.IO.File]::WriteAllText($script:ini, "[gui]`r`ntheme = Anthracite`r`n")

        Set-KeypirinhaHotkey -Hotkey 'Alt+Space' -IniPath $script:ini

        Get-KeypirinhaHotkey -IniPath $script:ini | Should -BeExactly 'Alt+Space'
        [System.IO.File]::ReadAllText($script:ini) | Should -Match 'theme = Anthracite'
    }

    It 'creates the file and its directory when there is none' {
        Set-KeypirinhaHotkey -Hotkey 'Win+Alt+Space' -IniPath $script:ini

        Get-KeypirinhaHotkey -IniPath $script:ini | Should -BeExactly 'Win+Alt+Space'
    }

    It 'writes nothing with -WhatIf' {
        Set-KeypirinhaHotkey -Hotkey 'Win+Alt+Space' -IniPath $script:ini -WhatIf

        Test-Path $script:ini | Should -BeFalse
    }
}

Describe 'Get-CommandPaletteHotkey' {
    BeforeAll {
        . $script:installScript -InPlace
    }

    BeforeEach {
        $script:settings = Join-Path $TestDrive 'cpget\settings.json'
        New-Item -ItemType Directory -Path (Split-Path $script:settings -Parent) -Force | Out-Null
        Remove-Item $script:settings -Force -ErrorAction SilentlyContinue
    }

    It 'reads <Expected> from <Json>' -ForEach @(
        @{ Json = '{"Hotkey":{"win":false,"ctrl":false,"alt":true,"shift":false,"code":32,"key":""}}'; Expected = 'Alt+Space' }
        @{ Json = '{"Hotkey":{"win":true,"ctrl":false,"alt":true,"shift":false,"code":32,"key":""}}'; Expected = 'Win+Alt+Space' }
        @{ Json = '{"Hotkey":{"win":false,"ctrl":true,"alt":false,"shift":false,"code":75,"key":""}}'; Expected = 'Other' }
    ) {
        [System.IO.File]::WriteAllText($script:settings, $Json)

        Get-CommandPaletteHotkey -SettingsPath $script:settings | Should -BeExactly $Expected
    }

    It 'reads Other, under strict mode, when Hotkey is <Case>' -ForEach @(
        @{ Case = 'null'; Json = '{"Hotkey":null}' }
        @{ Case = 'a partial object'; Json = '{"Hotkey":{"win":false,"code":32}}' }
        @{ Case = 'a string'; Json = '{"Hotkey":"Alt+Space"}' }
    ) {
        [System.IO.File]::WriteAllText($script:settings, $Json)
        Set-StrictMode -Version Latest

        Get-CommandPaletteHotkey -SettingsPath $script:settings | Should -BeExactly 'Other'
    }

    It 'reads nothing when the file has no Hotkey' {
        [System.IO.File]::WriteAllText($script:settings, '{"ShowAppDetails":true}')

        Get-CommandPaletteHotkey -SettingsPath $script:settings | Should -BeNullOrEmpty
    }

    It 'reads nothing when there is no file or it is no JSON' {
        Get-CommandPaletteHotkey -SettingsPath $script:settings | Should -BeNullOrEmpty
        [System.IO.File]::WriteAllText($script:settings, '{ not json')
        Get-CommandPaletteHotkey -SettingsPath $script:settings | Should -BeNullOrEmpty
    }
}

Describe 'Remove-Keypirinha' {
    BeforeAll {
        . $script:installScript -InPlace
    }

    BeforeEach {
        Mock Get-Process { @([pscustomobject]@{ Name = 'keypirinha-x64'; Id = 4711 }) } -ParameterFilter { $Name -contains 'keypirinha' }
        Mock Stop-Process {}
        Mock Invoke-CommandLine {}
        Mock Remove-ItemProperty {}
    }

    It 'stops Keypirinha, uninstalls it through scoop and removes its Run entry' {
        Remove-Keypirinha

        Should -Invoke Stop-Process -Times 1 -Exactly
        Should -Invoke Invoke-CommandLine -Times 1 -Exactly -ParameterFilter { $CommandLine -eq 'scoop uninstall keypirinha' -and $StopAtError -eq $true }
        Should -Invoke Remove-ItemProperty -Times 1 -Exactly -ParameterFilter {
            $Path -eq 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' -and $Name -eq 'Keypirinha'
        }
    }

    It 'keeps the persisted profile: no purge' {
        Remove-Keypirinha

        Should -Invoke Invoke-CommandLine -Times 0 -Exactly -ParameterFilter { $CommandLine -match '-p|--purge' }
    }

    It 'changes nothing with -WhatIf' {
        Remove-Keypirinha -WhatIf

        Should -Invoke Stop-Process -Times 0 -Exactly
        Should -Invoke Invoke-CommandLine -Times 0 -Exactly
        Should -Invoke Remove-ItemProperty -Times 0 -Exactly
    }
}

Describe 'Invoke-LauncherMigration' {
    BeforeAll {
        . $script:installScript -InPlace
    }

    BeforeEach {
        $script:kpRoot = Join-Path $TestDrive 'scoop\apps\keypirinha'
        Remove-Item $script:kpRoot -Recurse -Force -ErrorAction SilentlyContinue
        Mock Set-CommandPaletteHotkey {}
        Mock Set-KeypirinhaHotkey {}
        Mock Remove-Keypirinha {}
        Mock Get-Process { $null } -ParameterFilter { $Name -contains 'keypirinha' }
        Mock Get-KeypirinhaHotkey { 'Alt+Space' }
        Mock Get-CommandPaletteHotkey { $null }
    }

    Context 'without Keypirinha' {
        It 'gives Alt+Space to Command Palette and asks nothing' {
            Mock Get-UserChoice { throw 'asked' }

            Invoke-LauncherMigration -KeypirinhaRoot $script:kpRoot

            Should -Invoke Set-CommandPaletteHotkey -Times 1 -Exactly -ParameterFilter { $Hotkey -eq 'Alt+Space' }
            Should -Invoke Set-KeypirinhaHotkey -Times 0 -Exactly
            Should -Invoke Remove-Keypirinha -Times 0 -Exactly
        }
    }

    It 'counts a Keypirinha folder without current as no Keypirinha' {
        New-Item -ItemType Directory -Path $script:kpRoot -Force | Out-Null
        Mock Get-UserChoice { throw 'asked' }

        Invoke-LauncherMigration -KeypirinhaRoot $script:kpRoot

        Should -Invoke Set-CommandPaletteHotkey -Times 1 -Exactly -ParameterFilter { $Hotkey -eq 'Alt+Space' }
    }

    It 'returns whether the Command Palette hotkey changed' {
        Mock Set-CommandPaletteHotkey { $true }

        Invoke-LauncherMigration -KeypirinhaRoot $script:kpRoot | Should -BeTrue
    }

    Context 'with Keypirinha' {
        BeforeEach {
            New-Item -ItemType Directory -Path (Join-Path $script:kpRoot 'current') -Force | Out-Null
        }

        It 'returns no change, under strict mode, when the launchers are already split' {
            Set-StrictMode -Version Latest
            Mock Get-CommandPaletteHotkey { 'Alt+Space' }
            Mock Get-KeypirinhaHotkey { 'Win+Alt+Space' } -ParameterFilter { $IniPath -like '*keypirinha?current?portable?Profile?User?Keypirinha.ini' }

            Invoke-LauncherMigration -KeypirinhaRoot $script:kpRoot | Should -BeFalse

            Should -Invoke Get-KeypirinhaHotkey -Times 1 -Exactly -ParameterFilter { $IniPath -like '*keypirinha?current?portable?Profile?User?Keypirinha.ini' }
        }

        It 'keeps Keypirinha in CI: the first question answers Keep' {
            Mock Get-UserChoice { 'Keep' } -ParameterFilter { $options -contains 'Remove' }
            Mock Get-UserChoice { 'Command Palette' } -ParameterFilter { $options -contains 'Keypirinha' }

            Invoke-LauncherMigration -KeypirinhaRoot $script:kpRoot

            Should -Invoke Get-UserChoice -Times 1 -Exactly -ParameterFilter { $options -contains 'Remove' -and $valueForCi -eq 'Keep' }
        }

        It 'returns the change of the Command Palette hotkey on Keep, not the output of the other steps' {
            Mock Set-CommandPaletteHotkey { $true }
            Mock Set-KeypirinhaHotkey { 'noise' }
            Mock Get-UserChoice { 'Keep' } -ParameterFilter { $options -contains 'Remove' }
            Mock Get-UserChoice { 'Command Palette' } -ParameterFilter { $options -contains 'Keypirinha' }

            $result = @(Invoke-LauncherMigration -KeypirinhaRoot $script:kpRoot)

            $result | Should -HaveCount 1
            $result[0] | Should -BeTrue
        }

        It 'returns the change of the Command Palette hotkey on Remove, not the output of the removal' {
            Mock Set-CommandPaletteHotkey { $true }
            Mock Remove-Keypirinha { 'scoop output' }
            Mock Get-UserChoice { 'Remove' }

            $result = @(Invoke-LauncherMigration -KeypirinhaRoot $script:kpRoot)

            $result | Should -HaveCount 1
            $result[0] | Should -BeTrue
        }

        It 'asks nothing and changes no key when the launchers already split <Cp> and <Kp>' -ForEach @(
            @{ Cp = 'Alt+Space'; Kp = 'Win+Alt+Space' }
            @{ Cp = 'Win+Alt+Space'; Kp = 'Alt+Space' }
        ) {
            $cp = $Cp; $kp = $Kp
            Mock Get-CommandPaletteHotkey { $cp }.GetNewClosure()
            Mock Get-KeypirinhaHotkey { $kp }.GetNewClosure()
            Mock Get-UserChoice { throw 'asked' }

            Invoke-LauncherMigration -KeypirinhaRoot $script:kpRoot

            Should -Invoke Set-CommandPaletteHotkey -Times 0 -Exactly
            Should -Invoke Set-KeypirinhaHotkey -Times 0 -Exactly
            Should -Invoke Remove-Keypirinha -Times 0 -Exactly
        }

        It 'offers removal as the default and says whether Keypirinha is running' {
            Mock Get-Process { @([pscustomobject]@{ Name = 'keypirinha-x64' }) } -ParameterFilter { $Name -contains 'keypirinha' }
            Mock Get-UserChoice { 'Remove' }

            Invoke-LauncherMigration -KeypirinhaRoot $script:kpRoot

            Should -Invoke Get-UserChoice -Times 1 -Exactly -ParameterFilter {
                $defaultOption -eq 'Remove' -and ($options -join ',') -eq 'Remove,Keep' -and $message -match '\(running\)'
            }
        }

        It 'says when Keypirinha is not running' {
            Mock Get-UserChoice { 'Remove' }

            Invoke-LauncherMigration -KeypirinhaRoot $script:kpRoot

            Should -Invoke Get-UserChoice -Times 1 -Exactly -ParameterFilter { $message -match '\(not running\)' }
        }

        It 'removes Keypirinha and gives Alt+Space to Command Palette on Remove' {
            Mock Get-UserChoice { 'Remove' }

            Invoke-LauncherMigration -KeypirinhaRoot $script:kpRoot

            Should -Invoke Remove-Keypirinha -Times 1 -Exactly
            Should -Invoke Set-CommandPaletteHotkey -Times 1 -Exactly -ParameterFilter { $Hotkey -eq 'Alt+Space' }
            Should -Invoke Set-KeypirinhaHotkey -Times 0 -Exactly
            Should -Invoke Get-UserChoice -Times 1 -Exactly
        }

        It 'on Keep gives Alt+Space to <Winner> and Win+Alt+Space to the other' -ForEach @(
            @{ Winner = 'Command Palette'; Cp = 'Alt+Space'; Kp = 'Win+Alt+Space' }
            @{ Winner = 'Keypirinha'; Cp = 'Win+Alt+Space'; Kp = 'Alt+Space' }
        ) {
            $winner = $Winner
            Mock Get-UserChoice { 'Keep' } -ParameterFilter { $options -contains 'Remove' }
            Mock Get-UserChoice { $winner }.GetNewClosure() -ParameterFilter { $options -contains 'Keypirinha' }

            Invoke-LauncherMigration -KeypirinhaRoot $script:kpRoot

            $cp = $Cp; $kp = $Kp
            Should -Invoke Set-CommandPaletteHotkey -Times 1 -Exactly -ParameterFilter { $Hotkey -eq $cp }
            Should -Invoke Set-KeypirinhaHotkey -Times 1 -Exactly -ParameterFilter {
                $Hotkey -eq $kp -and $IniPath -like '*keypirinha?current?portable?Profile?User?Keypirinha.ini'
            }
            Should -Invoke Remove-Keypirinha -Times 0 -Exactly
            Should -Invoke Get-UserChoice -Times 1 -Exactly -ParameterFilter {
                $options -contains 'Keypirinha' -and $defaultOption -eq 'Command Palette'
            }
        }
    }
}

Describe 'Invoke-Install' {
    BeforeAll {
        . $script:installScript -InPlace
        $script:originalUserProfile = $Env:USERPROFILE
    }

    BeforeEach {
        $Env:USERPROFILE = Join-Path $TestDrive 'home'
        $script:calls = [System.Collections.Generic.List[string]]::new()
        foreach ($step in 'Install-Scoop', 'Install-ScoopDependency', 'Install-Git', 'Install-MandatoryToolset',
            'Install-PwshSpectreDependency', 'Install-OptionalToolset', 'Invoke-LauncherMigration',
            'Set-ShortcutsExtensionPattern', 'Start-Launcher') {
            $name = $step
            $calls = $script:calls
            Mock $name { $calls.Add($name) }.GetNewClosure()
        }
        Mock New-Directory { $script:calls.Add('New-Directory') }
        Mock New-StartupShortcut { $script:calls.Add('New-StartupShortcut') }
    }

    AfterEach {
        $Env:USERPROFILE = $script:originalUserProfile
    }

    AfterAll {
        $Env:USERPROFILE = $script:originalUserProfile
    }

    Context 'with autohotkey installed' {
        BeforeEach {
            Mock Get-Command { @{ Name = 'autohotkey' } } -ParameterFilter { $Name -eq 'autohotkey' }
        }

        It 'runs the steps in order' {
            Invoke-Install -ShortcutsDir 'C:\sc'

            $script:calls | Should -Be @(
                'Install-Scoop', 'Install-ScoopDependency', 'Install-Git', 'Install-MandatoryToolset',
                'Install-PwshSpectreDependency', 'Install-OptionalToolset', 'New-Directory',
                'New-StartupShortcut', 'Invoke-LauncherMigration', 'Set-ShortcutsExtensionPattern', 'Start-Launcher')
        }

        It 'creates the private shortcuts directory' {
            Invoke-Install -ShortcutsDir 'C:\sc'

            Should -Invoke New-Directory -Times 1 -Exactly -ParameterFilter {
                $Path -eq "$Env:USERPROFILE\shortcuts_private"
            }
        }

        It 'creates the AutoHotkey startup shortcut once' {
            Invoke-Install -ShortcutsDir 'C:\sc'

            Should -Invoke New-StartupShortcut -Times 1 -Exactly -ParameterFilter {
                $name -eq 'shortcuts_hotkeys' -and $path -eq 'C:\sc\tools\AutoHotKey\hotkeys.cmd'
            }
        }

        It 'no longer has Copy-Config' {
            Get-Command Copy-Config -ErrorAction SilentlyContinue | Should -BeNullOrEmpty
        }
    }

    Context 'without autohotkey' {
        BeforeEach {
            Mock Get-Command { $null } -ParameterFilter { $Name -eq 'autohotkey' }
        }

        It 'creates no startup shortcut' {
            Invoke-Install -ShortcutsDir 'C:\sc'

            Should -Invoke New-StartupShortcut -Times 0 -Exactly
        }

        It 'restarts the launcher when <Changed> changed' -ForEach @(
            @{ Changed = 'the hotkey'; Hotkey = $true; Folders = $false }
            @{ Changed = 'the folders'; Hotkey = $false; Folders = $true }
        ) {
            $h = $Hotkey; $f = $Folders
            Mock Invoke-LauncherMigration { $h }.GetNewClosure()
            Mock Set-ShortcutsExtensionPattern { $f }.GetNewClosure()
            Mock Start-Launcher {}

            Invoke-Install -ShortcutsDir 'C:\sc'

            Should -Invoke Start-Launcher -Times 1 -Exactly -ParameterFilter { $Restart -eq $true }
        }

        It 'starts the launcher without a restart when nothing changed' {
            Mock Invoke-LauncherMigration { $false }
            Mock Set-ShortcutsExtensionPattern { $false }
            Mock Start-Launcher {}

            Invoke-Install -ShortcutsDir 'C:\sc'

            Should -Invoke Start-Launcher -Times 1 -Exactly -ParameterFilter { -not $Restart }
        }

        It 'still settles the hotkeys and the folders and starts the launcher last' {
            Invoke-Install -ShortcutsDir 'C:\sc'

            $script:calls[-3..-1] | Should -Be @('Invoke-LauncherMigration', 'Set-ShortcutsExtensionPattern', 'Start-Launcher')
        }
    }
}
