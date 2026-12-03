#Requires -Version 7.4
#Requires -Modules @{ModuleName = 'Pester'; ModuleVersion = '5.7.1'}

<#
.DESCRIPTION
    Integration tests for lib/wsl/ca.ps1: the root CA detection reads a real certificate
    chain over the network (SC-060). The trust check against the machine store is covered
    by unit tests and the UAT; whether a public root sits in the runner's store is not
    guaranteed.
#>

Describe "Root CA detection against a real site" -Tag "Integration" {
    BeforeAll {
        . "$PSScriptRoot\..\..\test\bin\lib\TestIsolation.ps1"
        Start-SutIsolation
        . "$PSScriptRoot\wsl.ps1"
    }

    AfterAll {
        Stop-SutIsolation
    }

    It "Should read a self-signed root from the chain of https://www.google.com" {
        $root = Get-TlsChainRoot -Url 'https://www.google.com/'

        $root.Subject | Should -Be $root.Issuer
        $root.Thumbprint | Should -Match '^[0-9A-F]{40}$'
    }
}

Describe "Patched copy of a CA without critical Basic Constraints (SC-066a)" -Tag "Integration" {
    BeforeAll {
        . "$PSScriptRoot\..\..\test\bin\lib\TestIsolation.ps1"
        Start-SutIsolation
        . "$PSScriptRoot\manager.ps1"

        $script:baseDistroName = "Debian"
        $script:distroName = "debian-ca-patch-test"
        $script:systemBundle = "/etc/ssl/certs/ca-certificates.crt"
        $script:caDir = "/usr/local/share/ca-certificates"
        # printf turns the escapes into UTF-8 bytes, so the umlaut survives the quoting through wsl.exe
        $script:cnUmlaut = 'Test M\xc3\xbcller CA'
        $script:cnCritical = "wsl-manager patch test critical"
        $script:cnNameConstrained = "wsl-manager patch test name constrained"
        $script:cnKeyUsage = "wsl-manager patch test key usage"
        $script:cnRsa = "wsl-manager patch test rsa"

        # Runs a bash command in the test distribution and returns its output as one string
        function Invoke-PatchTestCommand {
            param([string]$Command)
            $lines = Invoke-WslDistroCommand -DistroName $script:distroName `
                -Command $Command -PrintCommand $false -PassThru
            return (@($lines) -join "`n")
        }

        # Generates a self-signed CA in the distribution (original at /tmp/<Name>.pem, key at /tmp/<Name>.key);
        # the config file carries no extensions of its own, so -addext alone decides the Basic Constraints
        function Get-PatchTestCa {
            param([string]$CommonName, [string]$BasicConstraints, [string]$Name, [string]$Extension = "",
                [string]$KeyArgument = "-newkey ec -pkeyopt ec_paramgen_curve:prime256v1")
            $template = @'
printf '[req]\ndistinguished_name=dn\nprompt=no\nutf8=yes\n[dn]\nCN=@CN@\n' > /tmp/@NAME@.cnf && openssl req -x509 -config /tmp/@NAME@.cnf @KEY@ -nodes -keyout /tmp/@NAME@.key -out /tmp/@NAME@.pem -days 3650 -addext basicConstraints=@BC@ -addext subjectKeyIdentifier=hash @EXT@ && cat /tmp/@NAME@.pem
'@
            $command = $template.Replace('@CN@', $CommonName).Replace('@NAME@', $Name).Replace('@BC@', $BasicConstraints).Replace('@EXT@', $Extension).Replace('@KEY@', $KeyArgument)
            $pem = Invoke-PatchTestCommand -Command $command
            return [System.Security.Cryptography.X509Certificates.X509Certificate2]::CreateFromPem($pem)
        }

        # The path of the file setup-ca.sh writes for a certificate
        function Get-ManagedPath {
            param($Certificate)
            return "$script:caDir/wsl-manager-$($Certificate.Thumbprint).crt"
        }

        # The SHA-1 thumbprint of the managed file, as the .NET Thumbprint spells it
        function Get-ManagedThumbprint {
            param($Certificate)
            $path = Get-ManagedPath -Certificate $Certificate
            $line = Invoke-PatchTestCommand -Command "openssl x509 -noout -fingerprint -sha1 -in $path"
            return ($line -replace '^.*=', '' -replace ':', '').Trim()
        }

        # Runs setup-ca.sh the way Install-WslCaCertificate does, and returns stdout and stderr together
        function Invoke-SetupCaDirect {
            param($Certificate)
            $arguments = ConvertTo-CaCertificateArgument -Certificate $Certificate
            $scriptPath = Join-Path $PSScriptRoot "scripts\setup-ca.sh"
            $wslPath = ($scriptPath -replace '^([A-Za-z]):', { "/mnt/$($_.Groups[1].Value.ToLower())" }).Replace('\', '/')
            $output = & wsl.exe --distribution $script:distroName --exec bash -l $wslPath @arguments 2>&1
            return [pscustomobject]@{ ExitCode = $LASTEXITCODE; Text = (@($output) -join "`n") }
        }

        if (-not (Get-Command wsl.exe -ErrorAction SilentlyContinue)) {
            throw "WSL is required for integration tests. wsl.exe not found."
        }

        # Use the existing Debian or install it, as manager.Integration.Tests.ps1 does: on a fresh runner no distribution exists
        if ($script:baseDistroName -notin (Get-WslDistroList)) {
            Invoke-WslManager -Command "install" -Name $script:baseDistroName
        }
        if ($script:distroName -in (Get-WslDistroList)) {
            Remove-WslDistro -Name $script:distroName -Confirm:$false
        }
        Invoke-WslManager -Command "clone" -Name $script:baseDistroName -TargetName $script:distroName

        $script:caUmlaut = Get-PatchTestCa -CommonName $script:cnUmlaut -BasicConstraints "CA:TRUE" -Name "patch-um"
        $script:caCritical = Get-PatchTestCa -CommonName $script:cnCritical -BasicConstraints "critical,CA:TRUE" -Name "patch-c"
        $script:caNameConstrained = Get-PatchTestCa -CommonName $script:cnNameConstrained -BasicConstraints "CA:TRUE" -Name "patch-nc" `
            -Extension "-addext 'nameConstraints=permitted;DNS:example.test'"
        $script:caKeyUsage = Get-PatchTestCa -CommonName $script:cnKeyUsage -BasicConstraints "CA:TRUE" -Name "patch-ku" `
            -Extension "-addext keyUsage=digitalSignature"
        # An RSA CA, like the CA of a TLS-inspecting proxy: a copy signed with a key of another type would not end a chain
        $script:caRsa = Get-PatchTestCa -CommonName $script:cnRsa -BasicConstraints "CA:TRUE" -Name "patch-rsa" `
            -KeyArgument "-newkey rsa:2048"
        $script:all = @($script:caUmlaut, $script:caCritical, $script:caNameConstrained, $script:caKeyUsage, $script:caRsa)

        Install-WslCaCertificate -DistroName $script:distroName -Certificate $script:all -Confirm:$false
        $script:umlautPath = Get-ManagedPath -Certificate $script:caUmlaut
    }

    AfterAll {
        try {
            if ($script:distroName -in (Get-WslDistroList)) {
                Remove-WslDistro -Name $script:distroName -Confirm:$false
            }
        }
        catch {
            Write-Warning "Could not remove $script:distroName : $_"
        }
        Stop-SutIsolation
    }

    It "Should write a copy with critical Basic Constraints for a CA without them" {
        $constraints = Invoke-PatchTestCommand -Command "openssl x509 -noout -ext basicConstraints -in $script:umlautPath"

        $constraints | Should -Match 'critical'
        $constraints | Should -Match 'CA:TRUE'
        (Get-ManagedThumbprint -Certificate $script:caUmlaut) | Should -Not -Be $script:caUmlaut.Thumbprint
    }

    It "Should keep the subject of the original on the copy, in UTF-8" {
        $copySubject = Invoke-PatchTestCommand -Command "openssl x509 -noout -subject -nameopt utf8 -in $script:umlautPath"
        $originalSubject = Invoke-PatchTestCommand -Command "openssl x509 -noout -subject -nameopt utf8 -in /tmp/patch-um.pem"

        $originalSubject | Should -Match 'M.ller'
        $copySubject | Should -Be $originalSubject
    }

    It "Should keep the Subject Key Identifier of the original on the copy" {
        $copySki = Invoke-PatchTestCommand -Command "openssl x509 -noout -ext subjectKeyIdentifier -in $script:umlautPath"
        $originalSki = Invoke-PatchTestCommand -Command "openssl x509 -noout -ext subjectKeyIdentifier -in /tmp/patch-um.pem"

        $originalSki | Should -Match 'Subject Key Identifier'
        $copySki | Should -Be $originalSki
    }

    It "Should carry no Authority Key Identifier on the copy" {
        $text = Invoke-PatchTestCommand -Command "openssl x509 -noout -text -in $script:umlautPath"

        $text | Should -Match 'X509v3 Subject Key Identifier'
        $text | Should -Not -Match 'X509v3 Authority Key Identifier'
    }

    It "Should verify a leaf of the original with -x509_strict against the system bundle, without -partial_chain" {
        $prepare = @'
printf 'basicConstraints=CA:FALSE\nsubjectAltName=DNS:leaf.test\nauthorityKeyIdentifier=keyid\n' > /tmp/patch-leaf.ext && openssl req -new -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes -keyout /tmp/patch-leaf.key -subj /CN=leaf.test -out /tmp/patch-leaf.csr 2>/dev/null && openssl x509 -req -in /tmp/patch-leaf.csr -CA /tmp/patch-um.pem -CAkey /tmp/patch-um.key -CAcreateserial -days 30 -extfile /tmp/patch-leaf.ext -out /tmp/patch-leaf.pem 2>/dev/null && echo prepared
'@
        (Invoke-PatchTestCommand -Command $prepare) | Should -Match 'prepared'

        $result = Invoke-PatchTestCommand -Command "openssl verify -x509_strict -CAfile $script:systemBundle /tmp/patch-leaf.pem 2>&1; echo rc=`$?"

        $result | Should -Match 'rc=0'
    }

    It "Should write for an RSA 2048 CA a copy with the same RSA public key, and verify a leaf of the original with -x509_strict against the system bundle, without -partial_chain" {
        $rsaPath = Get-ManagedPath -Certificate $script:caRsa
        $copyKey = Invoke-PatchTestCommand -Command "openssl x509 -noout -pubkey -in $rsaPath"
        $originalKey = Invoke-PatchTestCommand -Command "openssl x509 -noout -pubkey -in /tmp/patch-rsa.pem"
        $copyKey | Should -Match 'BEGIN PUBLIC KEY'
        $copyKey | Should -Be $originalKey
        (Invoke-PatchTestCommand -Command "openssl x509 -noout -text -in $rsaPath") | Should -Match 'rsaEncryption'
        (Get-ManagedThumbprint -Certificate $script:caRsa) | Should -Not -Be $script:caRsa.Thumbprint

        $prepare = @'
printf 'basicConstraints=CA:FALSE\nsubjectAltName=DNS:leaf-rsa.test\nauthorityKeyIdentifier=keyid\n' > /tmp/patch-rsa-leaf.ext && openssl req -new -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes -keyout /tmp/patch-rsa-leaf.key -subj /CN=leaf-rsa.test -out /tmp/patch-rsa-leaf.csr 2>/dev/null && openssl x509 -req -in /tmp/patch-rsa-leaf.csr -CA /tmp/patch-rsa.pem -CAkey /tmp/patch-rsa.key -CAcreateserial -days 30 -extfile /tmp/patch-rsa-leaf.ext -out /tmp/patch-rsa-leaf.pem 2>/dev/null && echo prepared
'@
        (Invoke-PatchTestCommand -Command $prepare) | Should -Match 'prepared'

        $result = Invoke-PatchTestCommand -Command "openssl verify -x509_strict -CAfile $script:systemBundle /tmp/patch-rsa-leaf.pem 2>&1; echo rc=`$?"

        $result | Should -Match 'rc=0'
    }

    It "Should install a CA with name constraints byte for byte" {
        (Get-ManagedThumbprint -Certificate $script:caNameConstrained) | Should -Be $script:caNameConstrained.Thumbprint
    }

    It "Should install a CA whose keyUsage lacks keyCertSign byte for byte" {
        (Get-ManagedThumbprint -Certificate $script:caKeyUsage) | Should -Be $script:caKeyUsage.Thumbprint
    }

    It "Should install a CA with critical Basic Constraints byte for byte" {
        (Get-ManagedThumbprint -Certificate $script:caCritical) | Should -Be $script:caCritical.Thumbprint
    }

    It "Should keep the original byte for byte in originals/ and the patched copy in the managed file (SC-066a)" {
        $originalPath = "/usr/local/share/wsl-manager/originals/$($script:caUmlaut.Thumbprint).crt"
        $line = Invoke-PatchTestCommand -Command "openssl x509 -noout -fingerprint -sha1 -in $originalPath"
        $originalThumbprint = ($line -replace '^.*=', '' -replace ':', '').Trim()

        $originalThumbprint | Should -Be $script:caUmlaut.Thumbprint
        (Invoke-PatchTestCommand -Command "cmp /tmp/patch-um.pem $originalPath && echo same") | Should -Match 'same'
        (Get-ManagedThumbprint -Certificate $script:caUmlaut) | Should -Not -Be $script:caUmlaut.Thumbprint
    }

    It "Should hold the original, not the patched copy, in ca-originals.crt (SC-066a)" {
        $flatten = @'
sed '/-----/d' {0} | tr -d '\n'
'@
        $originalBody = Invoke-PatchTestCommand -Command ($flatten.Trim() -f '/tmp/patch-um.pem')
        $copyBody = Invoke-PatchTestCommand -Command ($flatten.Trim() -f $script:umlautPath)
        $collected = Invoke-PatchTestCommand -Command "tr -d '\n' < /usr/local/share/wsl-manager/ca-originals.crt"

        $originalBody | Should -Not -BeNullOrEmpty
        $collected.Contains($originalBody) | Should -BeTrue
        $collected.Contains($copyBody) | Should -BeFalse
    }

    It "Should report Unchanged on a second install, and warn again for the two CAs it cannot patch" {
        $run = Invoke-SetupCaDirect -Certificate $script:all
        $run.ExitCode | Should -Be 0

        foreach ($certificate in $script:all) {
            $run.Text | Should -Match "Unchanged: $([regex]::Escape((Get-ManagedPath -Certificate $certificate)))"
        }
        $run.Text | Should -Match "(?i)warning.*$($script:caNameConstrained.Thumbprint).*nameConstraints.*not patched"
        $run.Text | Should -Match "(?i)warning.*$($script:caKeyUsage.Thumbprint).*keyCertSign.*not patched"
        $run.Text | Should -Not -Match "(?i)warning.*$($script:caCritical.Thumbprint)"
        $run.Text | Should -Not -Match "(?i)warning.*$($script:caUmlaut.Thumbprint)"
    }

    It "Should remove every managed file on remove" {
        Remove-WslCaCertificate -DistroName $script:distroName -Confirm:$false

        $left = Invoke-PatchTestCommand -Command "ls $script:caDir/wsl-manager-*.crt 2>/dev/null; true"
        $left.Trim() | Should -BeNullOrEmpty
    }

    It "Should remove originals/ and ca-originals.crt on remove (SC-066a)" {
        $result = Invoke-PatchTestCommand -Command "test ! -e /usr/local/share/wsl-manager/originals && test ! -e /usr/local/share/wsl-manager/ca-originals.crt && echo gone"

        $result | Should -Match 'gone'
    }

    It "Should add a managed file without an original to ca-originals.crt as its own original (SC-066a)" {
        $flatten = @'
sed '/-----/d' {0} | tr -d '\n'
'@
        # A CA installed before this change has a managed file and no original: install A, delete originals/, install B
        Install-WslCaCertificate -DistroName $script:distroName -Certificate $script:caCritical -Confirm:$false
        Invoke-PatchTestCommand -Command "rm -rf /usr/local/share/wsl-manager/originals" | Out-Null
        Install-WslCaCertificate -DistroName $script:distroName -Certificate $script:caRsa -Confirm:$false

        $managedBodyA = Invoke-PatchTestCommand -Command ($flatten.Trim() -f (Get-ManagedPath -Certificate $script:caCritical))
        $originalBodyB = Invoke-PatchTestCommand -Command ($flatten.Trim() -f '/tmp/patch-rsa.pem')
        $collected = Invoke-PatchTestCommand -Command "tr -d '\n' < /usr/local/share/wsl-manager/ca-originals.crt"

        $managedBodyA | Should -Not -BeNullOrEmpty
        $collected.Contains($managedBodyA) | Should -BeTrue
        $collected.Contains($originalBodyB) | Should -BeTrue
    }
}
