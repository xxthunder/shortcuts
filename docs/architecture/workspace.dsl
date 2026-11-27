workspace "Shortcuts" "Keyboard-driven launcher and automation toolkit for Windows. Single source of the architecture diagrams (SC-062)." {

    !identifiers flat

    model {
        developer = person "Developer" "Works on a Windows machine and starts tools and links from the keyboard."

        shortcuts = softwareSystem "Shortcuts" "Installs a keyboard-driven toolset on Windows and manages WSL distributions for development." {
            installer = container "Installer and updater" "Bootstraps Scoop and git, clones the repository, installs the mandatory and optional tools and PwshSpectreConsole, installs PowerToys and the Shortcuts extension, sets the Command Palette hotkey to Alt+Space, or to Win+Alt+Space when a kept Keypirinha has Alt+Space, removes an existing Keypirinha or splits the two hotkeys with it, sets the extension's folders, starts PowerToys or restarts it when a setting changed, creates the hotkeys startup shortcut. bin/install.ps1, bin/update.bat." "Windows PowerShell 5.1"
            launcherCatalog = container "Launcher catalog" "Internet shortcuts to web apps and tools, listed in Command Palette by the Shortcuts extension. links/*.url." "Internet shortcut files" "Data store"
            helperCommands = container "Helper commands" "Small commands launched by name: rdp.cmd opens a Remote Desktop session, getUserInfo.ps1 shows a domain user's details. bin/." "cmd, PowerShell"
            hotkeys = container "Hotkeys" "Global hotkeys, started at login through a startup shortcut. tools/AutoHotKey." "AutoHotkey script"
            scoopHelper = container "Scoop update helper" "Lists the Scoop apps with updates and updates the selected ones; runs in a classic console so pwsh and Windows Terminal can be updated. tools/scoop, lib/scoop/scoop.ps1." "Windows PowerShell 5.1"
            npmInstaller = container "npm package installer" "Installs or updates Node.js through Scoop and a global npm package. lib/install/install-npm-global.ps1." "PowerShell 7"
            proxyTools = container "Proxy tools" "px-proxy.ps1 installs, configures, starts and tests px and registers it to start at logon; setProxy.ps1 sets the session proxy from the PAC file. tools/proxy." "PowerShell 7"
            wslManager = container "WSL Manager" "Installs, clones, updates and removes WSL distributions and prepares them for dev containers, as a TUI and a CLI. tools/wsl-manager, lib/wsl loaded through wsl.ps1." "PowerShell 7, PwshSpectreConsole" {
                menu = component "Menu and entry point" "Parses the CLI command or runs the interactive menu above the distribution table. wsl-manager.ps1, manager.ps1: Invoke-WslManager, Start-InteractiveMode, Show-WslMenu." "PowerShell"
                spectre = component "Spectre loader" "Imports PwshSpectreConsole and offers to install it when it is missing. spectre.ps1." "PowerShell"
                table = component "Distribution table" "Renders the distributions with their state. commands.ps1: Show-WslDistroTable." "PowerShell"
                picker = component "Distribution picker" "Arrow-key picker with a Back entry; resolves names and numbers for the CLI. commands.ps1: Select-WslDistro." "PowerShell"
                confirm = component "Confirmation" "[y/N] prompt before destructive actions; skipped for CLI arguments and in CI. commands.ps1: Confirm-DestructiveAction." "PowerShell"
                dispatcher = component "Command dispatcher" "Routes a command to its handler for TUI and CLI alike. commands.ps1: Invoke-WslCommand." "PowerShell"
                lifecycleHandlers = component "Lifecycle handlers" "Install, start, stop, clone, update and remove a distribution. commands.ps1: Invoke-CreateDistro, Invoke-OpenDistroShell, Invoke-TerminateDistro, Invoke-CloneDistro, Invoke-UpdateDistro, Invoke-RemoveDistro." "PowerShell"
                setupHandlers = component "Setup handlers" "Prepare a distribution for dev containers. commands.ps1: Invoke-SetupUser, Invoke-SetupCa, Invoke-SetupProxy, Invoke-SetupDevStack, Invoke-SyncSshConfig." "PowerShell"
                wslWideHandlers = component "WSL-wide handlers" "Configure WSL as a whole and repair interop. commands.ps1: Invoke-ConfigureWslDefault, Invoke-ShutdownWsl, Invoke-RepairInterop." "PowerShell"
                core = component "Status checks" "Lists distributions and their state, checks WSL 2 and systemd, stops a distribution. core.ps1." "PowerShell"
                install = component "Provisioning" "Lists the online catalog and installs a distribution. install.ps1." "PowerShell"
                ops = component "Operations" "Removes, clones and updates a distribution, opens a shell, shuts WSL down, merges the .wslconfig defaults. ops.ps1." "PowerShell"
                wslConf = component "wsl.conf" "Reads, merges and checks a distribution's /etc/wsl.conf. wsl-conf.ps1." "PowerShell"
                userMgmt = component "Users" "Creates the default user with sudo. user.ps1." "PowerShell"
                exec = component "Execution bridge" "Runs commands and Bash scripts inside a distribution through wsl.exe. exec.ps1." "PowerShell"
                docker = component "Docker setup" "Checks whether Docker Engine is installed in a distribution. docker.ps1: Test-WslDockerInstalled." "PowerShell"
                podman = component "Podman setup" "Checks whether Podman is installed in a distribution. podman.ps1: Test-WslPodmanInstalled." "PowerShell"
                devStack = component "Dev-stack setup" "Prepares wsl.conf and applies the dev-stack Ansible role to a distribution. dev-stack.ps1: Install-WslDevStack." "PowerShell"
                ssh = component "SSH sync" "Syncs SSH keys and config between Windows and a distribution. ssh.ps1: Invoke-WslSyncSshConfig." "PowerShell"
                proxy = component "Proxy setup" "Detects px or the PAC proxy and configures a distribution for it. proxy.ps1: Install-WslProxy." "PowerShell"
                ca = component "Root CA setup" "Selects the corporate root CAs from the Windows root store, by subject pattern or as the root of an HTTPS site's certificate chain, and installs or removes them in a distribution. ca.ps1: Get-CorporateRootCertificate, Get-UrlRootCertificate, Install-WslCaCertificate, Remove-WslCaCertificate." "PowerShell"
                utils = component "Utilities" "Shared helpers: Invoke-CommandLine, console output, CI detection. lib/utils/utils.ps1." "PowerShell"
            }
            distroScripts = container "Distribution scripts" "Bash scripts that WSL Manager runs inside a distribution; they escalate with sudo themselves. lib/wsl/scripts." "Bash inside a WSL distribution" {
                setupProxySh = component "setup-proxy.sh" "Writes the proxy settings for shells, apt, Docker and Podman." "Bash"
                setupCaSh = component "setup-ca.sh" "Writes wsl-manager-*.crt to /usr/local/share/ca-certificates and runs update-ca-certificates." "Bash"
                setupDevStackSh = component "setup-dev-stack.sh" "Installs ansible-core and git, fetches the pinned dev-stack role and runs the playbook in lib/wsl/ansible." "Bash"
                setupBinfmtInteropSh = component "setup-binfmt-interop.sh" "Registers the WSLInterop binfmt format so Windows executables run in the distribution." "Bash"
                syncSshConfigSh = component "sync-ssh-config.sh" "Copies SSH keys into the distribution and syncs DevPod entries back to Windows." "Bash"
            }
            claudeCodeInstaller = container "Claude Code installer" "Installs or updates the Claude Code CLI with the native installer. tools/claude-code." "PowerShell"
            windowsTweaks = container "Windows tweaks" "Disables Caps Lock, the screen saver and more through registry files. tools/windows." "cmd, registry files"
            gitHooks = container "Git hooks" "pre-commit checks BOM and PSScriptAnalyzer on staged .ps1 files, commit-msg checks the conventional-commit subject with its backlog item; installed by install-hooks.ps1. tools/githooks." "POSIX shell, run by Git"
            architectureViewer = container "Architecture viewer" "Starts Structurizr local on this model. tools/structurizr." "Bash, PowerShell"
        }

        commandPalette = softwareSystem "PowerToys Command Palette" "Keyboard launcher on Alt+Space; installed with PowerToys, hotkey set by the installer." "External"
        keypirinha = softwareSystem "Keypirinha" "The launcher before Command Palette (ADR-0009); no longer installed, and an existing one is removed or kept on the other hotkey by the installer." "External"
        shortcutsExtension = softwareSystem "Shortcuts for Command Palette" "Command Palette extension that lists the files of the shortcuts folders in the main search; the Store-signed package of its GitHub release, installed through scoop (CmdPal.Extension.Shortcuts)." "External"
        scoop = softwareSystem "Scoop" "Command-line installer for Windows with its buckets." "External"
        github = softwareSystem "GitHub" "Hosts the shortcuts repository." "External"
        psGallery = softwareSystem "PowerShell Gallery" "Source of the PwshSpectreConsole module." "External"
        windows = softwareSystem "Windows" "Registry, Internet Settings including the PAC URL, and the certificate store." "External"
        wsl = softwareSystem "Windows Subsystem for Linux" "wsl.exe and the WSL 2 distributions." "External"
        px = softwareSystem "px" "Local authenticating proxy on localhost:3128, installed through Scoop." "External"
        corpProxy = softwareSystem "Corporate proxy" "Windows names it per request from its proxy settings; px authenticates to it." "External"
        packageRepos = softwareSystem "Docker and Podman package repositories" "APT repositories for the container engines." "External"
        devpodReleases = softwareSystem "DevPod releases" "Download location of the DevPod CLI." "External"
        devStackRole = softwareSystem "dev-stack role repository" "GitHub repository xxthunder/ansible-role-dev-stack; the pinned tag is cloned into the distribution." "External"
        claudeInstall = softwareSystem "Claude Code installer script" "Native installer at claude.ai." "External"
        structurizrLocal = softwareSystem "Structurizr local" "The structurizr/structurizr container image, run with docker or podman." "External"

        developer -> commandPalette "Launches apps, tools and links by name"
        developer -> hotkeys "Presses global hotkeys"
        developer -> installer "Installs and updates Shortcuts"
        developer -> menu "Runs commands or uses the menu"
        developer -> gitHooks "Commits changes; Git runs the hooks"

        installer -> github "Clones and pulls the repository"
        installer -> scoop "Installs Scoop, git and the tool sets"
        installer -> psGallery "Installs PwshSpectreConsole"
        installer -> commandPalette "Installs PowerToys, sets the hotkey and starts it"
        installer -> shortcutsExtension "Installs it through scoop and sets its folders"
        commandPalette -> shortcutsExtension "Loads it as an extension"
        shortcutsExtension -> launcherCatalog "Lists the files of shortcuts and shortcuts_private"
        shortcutsExtension -> helperCommands "Launches"
        shortcutsExtension -> wslManager "Launches wsl-manager.bat"
        shortcutsExtension -> scoopHelper "Launches update-scoop.bat"
        shortcutsExtension -> proxyTools "Launches px-proxy.bat"
        shortcutsExtension -> installer "Launches update.bat"
        shortcutsExtension -> architectureViewer "Launches structurizr-local.bat"
        installer -> keypirinha "Removes it, or splits Alt+Space and Win+Alt+Space with it"
        installer -> hotkeys "Creates the startup shortcut"
        scoopHelper -> scoop "Updates apps and buckets"
        npmInstaller -> scoop "Installs Node.js"
        proxyTools -> scoop "Installs px"
        proxyTools -> px "Configures, starts, stops and tests"
        proxyTools -> windows "Reads the PAC URL from Internet Settings"
        px -> corpProxy "Authenticates upstream"
        claudeCodeInstaller -> claudeInstall "Downloads and runs"
        windowsTweaks -> windows "Imports registry settings"
        architectureViewer -> structurizrLocal "Runs on docs/architecture"

        menu -> spectre "Loads PwshSpectreConsole"
        menu -> table "Shows the distributions"
        menu -> dispatcher "Runs the selected command"
        spectre -> psGallery "Installs PwshSpectreConsole when missing"
        table -> core "Get-WslDistroList -Detailed"
        picker -> core "Get-WslDistroList -Detailed"
        dispatcher -> lifecycleHandlers "install, shell, terminate, clone, update, remove"
        dispatcher -> setupHandlers "setup-user, setup-ca, setup-proxy, setup-dev-stack, sync-ssh-config"
        dispatcher -> wslWideHandlers "configure-wsl, shutdown, repair-interop"
        lifecycleHandlers -> picker "Selects a distribution"
        lifecycleHandlers -> confirm "Confirms remove and stop"
        lifecycleHandlers -> install "New-WslDistro"
        lifecycleHandlers -> ops "Copy-, Update-, Remove-WslDistro, Open-WslDistroShell"
        lifecycleHandlers -> core "Stop-WslDistro"
        setupHandlers -> picker "Selects a distribution"
        setupHandlers -> userMgmt "New-WslUser"
        setupHandlers -> devStack "Install-WslDevStack"
        setupHandlers -> ca "Install-WslCaCertificate, Remove-WslCaCertificate"
        setupHandlers -> proxy "Install-WslProxy"
        setupHandlers -> ssh "Invoke-WslSyncSshConfig"
        wslWideHandlers -> confirm "Confirms shutdown"
        wslWideHandlers -> ops "Invoke-ConfigureWsl, Stop-WslSubsystem"
        wslWideHandlers -> wslConf "Set-WslConf for interop"
        docker -> exec "Invoke-WslDistroCommand"
        podman -> exec "Invoke-WslDistroCommand"
        devStack -> exec "Invoke-WslDistroScript"
        devStack -> docker "Test-WslDockerInstalled"
        devStack -> podman "Test-WslPodmanInstalled"
        devStack -> wslConf "Get-WslConf, Set-WslConf, Test-WslSystemdConfigured"
        ca -> exec "Invoke-WslDistroScript"
        ca -> windows "Reads the root certificate store"
        proxy -> exec "Invoke-WslDistroScript"
        proxy -> proxyTools "Uses the PAC and px detection of setProxy.ps1"
        ssh -> exec "Invoke-WslDistroScript"
        userMgmt -> exec "Invoke-WslDistroCommand"
        userMgmt -> wslConf "Set-WslConf"
        ops -> exec "Invoke-WslDistroCommand"
        core -> exec "Invoke-WslDistroCommand"
        exec -> utils "Invoke-CommandLine"
        core -> wsl "Lists and stops distributions"
        install -> wsl "Installs from the online catalog"
        ops -> wsl "Exports, imports, unregisters, shuts down"
        exec -> wsl "Runs commands inside a distribution"
        exec -> setupCaSh "Runs"
        exec -> setupDevStackSh "Runs"
        exec -> setupBinfmtInteropSh "Runs"
        exec -> setupProxySh "Runs"
        exec -> syncSshConfigSh "Runs"
        setupDevStackSh -> packageRepos "Installs the container runtime through the dev-stack role"
        setupDevStackSh -> devStackRole "Clones the pinned role"
        setupDevStackSh -> devpodReleases "Downloads the DevPod CLI through the dev-stack role"
    }

    views {
        systemContext shortcuts "SystemContext" {
            include *
        }

        container shortcuts "Containers" {
            include *
        }

        component wslManager "WslManager-Overview" "All components of WSL Manager." {
            include *
        }

        component wslManager "WslManager-ManageDistributions" "User goal: manage distributions (install, start, stop, clone, update, remove)." {
            include developer menu table dispatcher lifecycleHandlers picker confirm core install ops exec wsl
        }

        component wslManager "WslManager-PrepareDistribution" "User goal: prepare a distribution for dev containers." {
            include developer menu dispatcher setupHandlers picker userMgmt docker podman devStack ca proxy ssh wslConf exec distroScripts proxyTools windows packageRepos devpodReleases devStackRole
        }

        component wslManager "WslManager-ConfigureWsl" "User goal: configure WSL as a whole." {
            include developer menu dispatcher wslWideHandlers confirm ops wslConf wsl
        }

        component distroScripts "DistributionScripts" "The Bash scripts WSL Manager runs inside a distribution." {
            include *
        }

        styles {
            element "Person" {
                shape Person
                background #08427b
                color #ffffff
            }
            element "Software System" {
                background #1168bd
                color #ffffff
            }
            element "Container" {
                background #438dd5
                color #ffffff
            }
            element "Component" {
                background #85bbf0
                color #000000
            }
            element "External" {
                background #999999
                color #ffffff
            }
            element "Data store" {
                shape Folder
            }
        }
    }
}
