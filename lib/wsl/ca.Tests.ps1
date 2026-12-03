<#
.DESCRIPTION
    Pester tests for lib/wsl/ca.ps1 - corporate root CA installation into WSL distributions
#>

param()

BeforeAll {
    . "$PSScriptRoot\..\..\test\bin\lib\TestIsolation.ps1"
    Start-SutIsolation
    . "$PSScriptRoot\wsl.ps1"
    . "$PSScriptRoot\..\..\test\bin\lib\TestCertificate.ps1"
}

AfterAll {
    Stop-SutIsolation
}

Describe "Get-CorporateRootCertificate" {
    BeforeAll {
        $script:rootA = Get-TestRootCertificate -Subject "CN=Contoso Root CA A, O=Contoso"
        $script:rootB = Get-TestRootCertificate -Subject "CN=Contoso Root CA B, O=Contoso"
        $script:other = Get-TestRootCertificate -Subject "CN=Public Root, O=Somebody"
        $script:expired = Get-TestRootCertificate -Subject "CN=Contoso Old Root, O=Contoso" -NotAfter (Get-Date).AddDays(-1)
    }

    BeforeEach {
        Mock Get-ChildItem { @($script:rootB, $script:other, $script:expired, $script:rootA) } -ParameterFilter { $Path -eq 'Cert:\LocalMachine\Root' }
    }

    It "Should read the local machine root store" {
        Get-CorporateRootCertificate -Subject "*Contoso*" | Out-Null

        Should -Invoke Get-ChildItem -Times 1 -ParameterFilter { $Path -eq 'Cert:\LocalMachine\Root' }
    }

    It "Should return every valid certificate whose subject matches, sorted by subject" {
        $result = @(Get-CorporateRootCertificate -Subject "*Contoso Root*")

        $result.Thumbprint | Should -Be @($script:rootA.Thumbprint, $script:rootB.Thumbprint)
    }

    It "Should skip expired certificates" {
        $result = @(Get-CorporateRootCertificate -Subject "*Old Root*")

        $result.Count | Should -Be 0
    }

    It "Should match the whole subject when the pattern has no wildcard" {
        $result = @(Get-CorporateRootCertificate -Subject "Contoso")

        $result.Count | Should -Be 0
    }
}

Describe "ConvertTo-CaCertificateArgument" {
    BeforeAll {
        $script:certA = Get-TestRootCertificate -Subject "CN=A"
        $script:certB = Get-TestRootCertificate -Subject "CN=B"
    }

    It "Should build one --cert argument per certificate from thumbprint and DER" {
        $result = @(ConvertTo-CaCertificateArgument -Certificate @($script:certA, $script:certB))

        $result | Should -Be @(
            "--cert=$($script:certA.Thumbprint):$([Convert]::ToBase64String($script:certA.RawData))",
            "--cert=$($script:certB.Thumbprint):$([Convert]::ToBase64String($script:certB.RawData))"
        )
    }

    It "Should build identical arguments on a repeated run" {
        $first = ConvertTo-CaCertificateArgument -Certificate $script:certA
        $second = ConvertTo-CaCertificateArgument -Certificate $script:certA

        $first | Should -Be $second
    }

    It "Should pass only the selected certificates, so the script drops the others" {
        $result = @(ConvertTo-CaCertificateArgument -Certificate $script:certB)

        $result.Count | Should -Be 1
        $result[0] | Should -Not -BeLike "*$($script:certA.Thumbprint)*"
    }

    It "Should refuse a selection that exceeds the command-line limit" {
        $many = 1..80 | ForEach-Object { Get-TestRootCertificate -Subject "CN=Root $_" }

        { ConvertTo-CaCertificateArgument -Certificate $many } | Should -Throw "*Narrow the subject pattern*"
    }
}

Describe "Install-WslCaCertificate" {
    BeforeAll {
        $script:cert = Get-TestRootCertificate -Subject "CN=Contoso Root CA"
    }

    BeforeEach {
        Mock Assert-WslDistroExists { }
        Mock Invoke-WslDistroScript { $global:LASTEXITCODE = 0; return 0 }
    }

    It "Should run setup-ca.sh with the certificate argument" {
        Install-WslCaCertificate -DistroName "Debian" -Certificate $script:cert -Confirm:$false

        Should -Invoke Invoke-WslDistroScript -Times 1 -ParameterFilter {
            $ScriptPath -like "*scripts?setup-ca.sh" -and
            $DistroName -eq "Debian" -and
            @($Arguments).Count -eq 1 -and
            $Arguments[0] -like "--cert=$($script:cert.Thumbprint):*"
        }
    }

    It "Should throw '<Message>' when the script exits with <Code>" -ForEach @(
        @{ Code = 1; Message = "*Prerequisite check failed*ca-certificates*" }
        @{ Code = 2; Message = "*Configuration failed*" }
        @{ Code = 3; Message = "*Verification failed*" }
        @{ Code = 4; Message = "*Argument error*" }
        @{ Code = 9; Message = "*exit code: 9*" }
    ) {
        $exitCode = $Code
        Mock Invoke-WslDistroScript { $global:LASTEXITCODE = $exitCode; return $exitCode }

        { Install-WslCaCertificate -DistroName "Debian" -Certificate $script:cert -Confirm:$false } | Should -Throw $Message
    }

    It "Should not run the script when the distribution does not exist" {
        Mock Assert-WslDistroExists { throw "Distribution 'Nope' not found" }

        { Install-WslCaCertificate -DistroName "Nope" -Certificate $script:cert -Confirm:$false } | Should -Throw "*not found*"

        Should -Invoke Invoke-WslDistroScript -Times 0
    }

    It "Should not run the script with -WhatIf" {
        Install-WslCaCertificate -DistroName "Debian" -Certificate $script:cert -WhatIf

        Should -Invoke Invoke-WslDistroScript -Times 0
    }
}

Describe "Remove-WslCaCertificate" {
    BeforeEach {
        Mock Assert-WslDistroExists { }
        Mock Invoke-WslDistroScript { $global:LASTEXITCODE = 0; return 0 }
    }

    It "Should run setup-ca.sh with --remove only" {
        Remove-WslCaCertificate -DistroName "Debian" -Confirm:$false

        Should -Invoke Invoke-WslDistroScript -Times 1 -ParameterFilter {
            $ScriptPath -like "*scripts?setup-ca.sh" -and (@($Arguments) -join ' ') -eq '--remove'
        }
    }

    It "Should throw when the script fails" {
        Mock Invoke-WslDistroScript { $global:LASTEXITCODE = 2; return 2 }

        { Remove-WslCaCertificate -DistroName "Debian" -Confirm:$false } | Should -Throw "*Configuration failed*"
    }

    It "Should not run the script with -WhatIf" {
        Remove-WslCaCertificate -DistroName "Debian" -WhatIf

        Should -Invoke Invoke-WslDistroScript -Times 0
    }
}

Describe "ConvertTo-HttpsUrl" {
    It "Should turn '<Given>' into '<Expected>'" -ForEach @(
        @{ Given = 'www.google.com'; Expected = 'https://www.google.com/' }
        @{ Given = ' https://jira.example.corp/browse '; Expected = 'https://jira.example.corp/browse' }
        @{ Given = 'git.example.corp:8443'; Expected = 'https://git.example.corp:8443/' }
    ) {
        ConvertTo-HttpsUrl -Url $Given | Should -Be $Expected
    }

    It "Should reject '<Given>'" -ForEach @(
        @{ Given = 'http://jira.example.corp' }
        @{ Given = 'ftp://files.example.corp' }
        @{ Given = 'https://' }
    ) {
        { ConvertTo-HttpsUrl -Url $Given } | Should -Throw "*is not an HTTPS URL*"
    }
}

Describe "Get-TlsChainRoot" {
    It "Should name the URL when the host cannot be reached" {
        { Get-TlsChainRoot -Url 'https://localhost:1/' -TimeoutSeconds 5 } | Should -Throw "*Could not read the certificate chain of https://localhost:1/*"
    }
}

Describe "Resolve-TrustedRootCertificate" {
    BeforeAll {
        $script:trustedRoot = Get-TestRootCertificate -Subject "CN=Contoso Root CA"
        $script:expiredRoot = Get-TestRootCertificate -Subject "CN=Contoso Old Root" -NotAfter (Get-Date).AddDays(-1)
        $script:publicRoot = Get-TestRootCertificate -Subject "CN=Public Root"
    }

    BeforeEach {
        Mock Get-ChildItem { @($script:trustedRoot, $script:expiredRoot) } -ParameterFilter { $Path -eq 'Cert:\LocalMachine\Root' }
    }

    It "Should return the certificate from the machine root store" {
        $result = Resolve-TrustedRootCertificate -Certificate $script:trustedRoot -Url 'https://www.google.com/'
        $result.Thumbprint | Should -Be $script:trustedRoot.Thumbprint
    }

    It "Should refuse a root that is not in the machine root store, and say that a public root needs no install" {
        { Resolve-TrustedRootCertificate -Certificate $script:publicRoot -Url 'https://www.google.com/' } |
            Should -Throw "*CN=Public Root*not in Cert:\LocalMachine\Root*public*"
    }

    It "Should refuse an expired root" {
        { Resolve-TrustedRootCertificate -Certificate $script:expiredRoot -Url 'https://www.google.com/' } |
            Should -Throw "*expired*"
    }
}

Describe "Get-UrlRootCertificate" {
    BeforeAll {
        $script:rootA = Get-TestRootCertificate -Subject "CN=Contoso Inspection Root"
        $script:rootB = Get-TestRootCertificate -Subject "CN=Contoso PKI Root"
    }

    BeforeEach {
        Mock Get-ChildItem { @($script:rootA, $script:rootB) } -ParameterFilter { $Path -eq 'Cert:\LocalMachine\Root' }
        Mock Get-TlsChainRoot { if ($Url -like '*jira*') { $script:rootB } else { $script:rootA } }
    }

    It "Should normalise each URL and return its trusted root" {
        $result = @(Get-UrlRootCertificate -Url 'www.google.com')

        $result.Thumbprint | Should -Be @($script:rootA.Thumbprint)
        Should -Invoke Get-TlsChainRoot -Times 1 -ParameterFilter { $Url -eq 'https://www.google.com/' }
    }

    It "Should return each root once when several URLs share it" {
        $result = @(Get-UrlRootCertificate -Url 'https://www.google.com', 'https://github.com', 'https://jira.example.corp')

        $result.Thumbprint | Should -Be @($script:rootA.Thumbprint, $script:rootB.Thumbprint)
    }

    It "Should fail on the first URL whose root is not trusted" {
        Mock Get-ChildItem { @($script:rootA) } -ParameterFilter { $Path -eq 'Cert:\LocalMachine\Root' }

        { Get-UrlRootCertificate -Url 'https://www.google.com', 'https://jira.example.corp' } | Should -Throw "*jira.example.corp*"
    }
}

Describe "setup-ca.sh" {
    BeforeAll { $script:caScript = Get-Content (Join-Path $PSScriptRoot "scripts\setup-ca.sh") -Raw }

    It "mounts the bundle into every Podman container and points tools at it (SC-079)" {
        $script:caScript | Should -Match 'PODMAN_CA_DROPIN="/etc/containers/containers\.conf\.d/wsl-manager-ca\.conf"'
        $script:caScript | Should -Match 'CONTAINER_BUNDLE="/etc/wsl-manager/ca-certificates\.crt"'
        $script:caScript | Should -Match 'volumes = \[[^\n]*"\$BUNDLE:\$CONTAINER_BUNDLE:ro"[^\n]*\{append=true\}\]'
        $script:caScript | Should -Match '(?m)^env = \[[^\n]*"SSL_CERT_FILE=\$CONTAINER_BUNDLE"[^\n]*"REQUESTS_CA_BUNDLE=\$CONTAINER_BUNDLE"[^\n]*"PIP_CERT=\$CONTAINER_BUNDLE"[^\n]*\{append=true\}\]'
    }

    It "deletes the Podman drop-in on --remove and checks it is gone (SC-079)" {
        $script:caScript | Should -Match 'rm -f "\$PODMAN_CA_DROPIN"'
        $script:caScript | Should -Match '\[ -e "\$PODMAN_CA_DROPIN" \]'
    }

    It "writes the patched copy with openssl x509 -in the original -key -force_pubkey -clrext -extfile -days (SC-066a)" {
        $script:caScript | Should -Match '(?s)openssl x509 -in "[^"]+"(?:[^\n]|\\\n)*-key "[^"]+"(?:[^\n]|\\\n)*-force_pubkey "[^"]+"(?:[^\n]|\\\n)*-clrext(?:[^\n]|\\\n)*-extfile "[^"]+"(?:[^\n]|\\\n)*-days "?\$\{?days\}?"?'
    }

    It "signs the copy with a throwaway EC P-256 key (SC-066a)" {
        $script:caScript | Should -Match 'openssl genpkey -algorithm EC -pkeyopt ec_paramgen_curve:P-256'
    }

    It "signs the copy of an RSA CA with a throwaway RSA key, so the copy ends a chain (SC-066a)" {
        $script:caScript | Should -Match '(?s)=\s*rsaEncryption\s*\].*genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:2048.*genpkey -algorithm EC'
    }

    It "installs the original with a warning when the key is neither RSA nor EC (SC-066a)" {
        $script:caScript | Should -Match '(?s)case "\$\(key_type_of "\$original"\)" in\s*rsaEncryption\|id-ecPublicKey\)'
        $script:caScript | Should -Match 'PATCH_REASON="a key type other than RSA or EC"'
    }

    It "installs the original with a warning when the copy fails openssl verify -x509_strict as its own trust anchor (SC-066a)" {
        $script:caScript | Should -Match 'openssl verify -x509_strict -no-CApath -CAfile "\$copy" "\$copy"'
        $script:caScript | Should -Match '(?s)openssl verify -x509_strict[^\n]*\n\s*PATCH_REASON="[^"]*x509_strict[^"]*"\s*\n\s*return 1'
    }

    It "builds the copy from the original, not from a rebuilt subject with -subj (SC-066a)" {
        $script:caScript | Should -Not -Match '(?m)^[^#\n]*-subj'
    }

    It "sets critical Basic Constraints, critical keyUsage, a Subject Key Identifier and no Authority Key Identifier in the copy (SC-066a)" {
        $script:caScript | Should -Match 'basicConstraints=critical,CA:TRUE'
        $script:caScript | Should -Match 'keyUsage=critical,keyCertSign,cRLSign'
        $script:caScript | Should -Match 'subjectKeyIdentifier='
        $script:caScript | Should -Match '(?m)^\s*echo "authorityKeyIdentifier=none"\s*$'
    }

    It "keeps the path length of the original on the copy (SC-066a)" {
        $script:caScript | Should -Match 'pathlen:'
    }

    It "patches only a CA with non-critical Basic Constraints: a critical one and a non-CA are written unchanged (SC-066a)" {
        $script:caScript | Should -Match '\*critical\*\)'
        $script:caScript | Should -Match 'CA:TRUE'
    }

    It "checks <Name> before it patches, so a CA with that restriction stays unchanged (SC-066a)" -ForEach @(
        @{ Name = 'nameConstraints' }
        @{ Name = 'extendedKeyUsage' }
        @{ Name = 'policyConstraints' }
        @{ Name = 'certificatePolicies' }
        @{ Name = 'inhibitAnyPolicy' }
    ) {
        $script:caScript | Should -Match $Name
    }

    It "leaves a CA whose keyUsage lacks keyCertSign unchanged (SC-066a)" {
        $script:caScript | Should -Match '(?s)keyUsage.*keyCertSign'
        $script:caScript | Should -Match '(?i)Key Usage without keyCertSign'
    }

    It "patches only when at least one whole day is left, and never rounds the day count up (SC-066a)" {
        $script:caScript | Should -Match '/ 86400'
        $script:caScript | Should -Match '\[ "\$days" -gt 0 \]'
        $script:caScript | Should -Not -Match '\bdays=1\b'
        $script:caScript | Should -Not -Match '-ge 1 \]\s*\|\|\s*days='
    }

    It "warns on stderr that a CA is not patched, and names the thumbprint and the reason (SC-066a)" {
        $line = @($script:caScript -split "`n" | Where-Object { $_ -match 'not patched' })
        $line.Count | Should -BeGreaterThan 0
        ($line -join "`n") | Should -Match '\$\{?thumbprint\}?'
        ($line -join "`n") | Should -Match '\$\{?reason\}?'
        ($line -join "`n") | Should -Match '>&2'
    }

    It "names the reasons: a restriction, less than a day left, a copy that differs from the original (SC-066a)" {
        $script:caScript | Should -Match '(?i)less than (one|a) (whole )?day'
        $script:caScript | Should -Match '(?i)(subject|Subject Key Identifier)[^\n]*differ'
    }

    It "checks the subject and the Subject Key Identifier of the copy, and writes the original on a mismatch (SC-066a)" {
        $script:caScript | Should -Match '(?i)subject_of'
        $script:caScript | Should -Match '(?i)ski_of|subjectKeyIdentifier -in'
        $script:caScript | Should -Match '(?s)differs.*not patched|not patched.*differs'
    }

    It "reports Unchanged and does not rewrite a file that holds a patched copy of the same original (SC-066a)" {
        $script:caScript | Should -Match 'log_info "Unchanged: '
        $script:caScript | Should -Match '(?s)Unchanged.*pubkey|pubkey.*Unchanged'
        $script:caScript | Should -Match '(?i)critical'
    }

    It "keeps its temporary files in mktemp -d and removes them on exit (SC-066a)" {
        $script:caScript | Should -Match 'mktemp -d'
        $script:caScript | Should -Match "trap 'rm -rf [^\n]*' EXIT"
    }

    It "leaves out the second bundle, the update.d hook, the exports file and the zshenv line (SC-066a)" {
        $script:caScript | Should -Not -Match 'ca-certificates-strict'
        $script:caScript | Should -Not -Match 'strict-ca-bundle'
        $script:caScript | Should -Not -Match 'update\.d'
        $script:caScript | Should -Not -Match '/etc/profile\.d/wsl-manager-ca\.sh'
        $script:caScript | Should -Not -Match 'zshenv'
        $script:caScript | Should -Not -Match 'STRICT_'
    }

    It "has no strict-ca-bundle.sh next to it (SC-066a)" {
        (Join-Path $PSScriptRoot "scripts\strict-ca-bundle.sh") | Should -Not -Exist
    }

    It "keeps the original of every certificate in /usr/local/share/wsl-manager/originals/THUMBPRINT.crt, with the Unchanged/Installed check (SC-066a)" {
        $script:caScript | Should -Match '="/usr/local/share/wsl-manager/originals"'
        $script:caScript | Should -Match '(?is)install_certs\(\) \{.*?write_managed "[^"]*ORIGINALS[^"]*\$\{?thumbprint\}?\.crt" "\$original"'
    }

    It "writes the original before the patch decision, so no branch skips it (SC-066a)" {
        $body = [regex]::Match($script:caScript, '(?s)install_certs\(\) \{.*?\n\}').Value
        $first = $body.IndexOf('ORIGINALS')
        $first | Should -BeGreaterOrEqual 0
        $first | Should -BeLessThan $body.IndexOf('patch_decision')
    }

    It "rebuilds /usr/local/share/wsl-manager/ca-originals.crt from the originals whose managed file exists (SC-066a)" {
        $script:caScript | Should -Match '="/usr/local/share/wsl-manager/ca-originals\.crt"'
        $script:caScript | Should -Match '(?s)for \w+ in "?\$\{?[A-Z_]*ORIGINALS[A-Z_]*\}?"?/\*\.crt'
        $script:caScript | Should -Match '\[ -[ef] "\$CA_DIR/\$\{PREFIX\}[^"]*" \]'
    }

    It "deletes an original whose managed file is gone (SC-066a)" {
        $script:caScript | Should -Match '(?s)(-[ef] "\$CA_DIR/\$\{PREFIX\}[^"]*" \][^\n]*\n.*?rm -f|rm -f[^\n]*\n[^\n]*-[ef] "\$CA_DIR/\$\{PREFIX\})'
        $script:caScript | Should -Match 'rm -f[^\n]*(ORIGINALS|original)'
    }

    It "appends the managed file itself to ca-originals.crt when it has no original, a file installed before SC-066a (SC-066a)" {
        $body = [regex]::Match($script:caScript, '(?s)rebuild_originals\(\) \{.*?\n\}').Value
        $body | Should -Match '(?s)for \w+ in [^\n]*\$\{?PREFIX\}?\*\.crt'
        [regex]::Matches($body, 'cat "\$\w+" >> "\$WORK_DIR/ca-originals\.crt"').Count | Should -BeGreaterOrEqual 2
    }

    It "rewrites the originals file after install and after remove (SC-066a)" {
        $install = [regex]::Match($script:caScript, '(?s)install_certs\(\) \{.*?\n\}').Value
        $remove = [regex]::Match($script:caScript, '(?s)remove_certs\(\) \{.*?\n\}').Value
        $install | Should -Match 'rebuild|collect'
        $install.IndexOf('prune_expired') | Should -BeLessThan ([regex]::Match($install, 'rebuild|collect').Index)
        $remove | Should -Match '(?i)originals'
    }

    It "mounts ca-originals.crt read-only at /etc/wsl-manager/ca-originals.crt (SC-066a)" {
        $script:caScript | Should -Match '="/etc/wsl-manager/ca-originals\.crt"'
        $script:caScript | Should -Match '(?m)^volumes = \[[^\n]*ORIGINALS[^\n]*:ro"[^\n]*\{append=true\}\]'
    }

    It "points NODE_EXTRA_CA_CERTS in the Podman drop-in at the originals, the other variables at the bundle (SC-066a)" {
        $script:caScript | Should -Match '"NODE_EXTRA_CA_CERTS=\$\{?[A-Z_]*ORIGINALS[A-Z_]*\}?"'
        $script:caScript | Should -Not -Match 'NODE_EXTRA_CA_CERTS=\$CONTAINER_BUNDLE'
        $script:caScript | Should -Match '"SSL_CERT_FILE=\$CONTAINER_BUNDLE"'
        $script:caScript | Should -Match '"REQUESTS_CA_BUNDLE=\$CONTAINER_BUNDLE"'
        $script:caScript | Should -Match '"PIP_CERT=\$CONTAINER_BUNDLE"'
    }

    It "deletes originals/ and ca-originals.crt on --remove and checks both are gone (SC-066a)" {
        $removeFn = [regex]::Match($script:caScript, '(?s)remove_certs\(\) \{.*?\n\}').Value
        $removeFn | Should -Match 'rm -rf[^\n]*ORIGINALS_DIR'
        $removeFn | Should -Match 'rm -f[^\n]*ORIGINALS_FILE'
        $verify = $script:caScript.Substring($script:caScript.IndexOf('# 3. Apply and verify'))
        $verify = $verify.Substring(0, $verify.IndexOf('exit 0'))
        $verify | Should -Match '(?s)\[ -e "\$\{?ORIGINALS_DIR\}?" \].*exit 3'
        $verify | Should -Match '(?s)\[ -e "\$\{?ORIGINALS_FILE\}?" \].*exit 3'
    }
}

Describe "ca.ps1 text" {
    It "does not describe a second CA bundle, a hook or an exports file (SC-066a)" {
        $text = Get-Content (Join-Path $PSScriptRoot "ca.ps1") -Raw
        $text | Should -Not -Match 'ca-certificates-strict'
        $text | Should -Not -Match 'update\.d'
        $text | Should -Not -Match 'wsl-manager-ca\.sh'
        $text | Should -Not -Match '(?i)strict CA bundle'
    }
}
