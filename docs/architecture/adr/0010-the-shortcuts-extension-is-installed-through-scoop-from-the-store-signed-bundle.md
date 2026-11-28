# ADR-0010: The Shortcuts extension is installed through scoop from the Store-signed bundle

```{decision} The Shortcuts extension is installed through scoop from the Store-signed bundle
:id: ADR-0010
:status: Accepted
```

**Status**: Accepted
**Date**: 2026-11-29
**Related**: [SC-089](../../backlog/sc-089.md)

## Context

The install has to set up the extension CmdPal.Extension.Shortcuts, an MSIX package, on every machine it runs on. Managed work machines are among them, and group policy there often removes the Microsoft Store, turns off the winget command line and blocks Developer Mode, while it still allows packages signed by a trusted certificate. The author's work machine shows exactly this (read on 2026-11-19).

The Store re-signs a package with a Microsoft certificate that every Windows trusts, and the signature stays valid outside the Store. CmdPal.Extension.Shortcuts puts that Store-signed bundle on its GitHub releases (CPS-019), the way other Command Palette extensions do for their WinGet manifests.

## Decision

- The install takes the extension from scoop: the app `cmdpal-shortcuts` of the bucket `xxthunder-scoop-apps` downloads the Store-signed `.msixbundle` of the extension's GitHub release and installs it with `Add-AppxPackage`. `scoop update` updates it in place.
- The install needs no administrator rights, no Developer Mode, no Store, no winget command line and no certificate of its own.
- The package identity is the Store's, so a machine that has the Store gets the same package and its updates.

## Alternatives considered

- **`winget install`.** It was rejected because it runs `winget.exe`, which managed machines can turn off by policy; the WinGet COM API that Command Palette's Extension Gallery calls is no script interface.
- **The Microsoft Store.** It was rejected for the install because policy can remove the Store; it stays the way for everyone outside the install.
- **The unpacked layout, registered with `Add-AppxPackage -Register`.** It was rejected because Windows allows it only with Developer Mode, which policy can block and which users cannot be asked to turn on.
- **A certificate of its own.** It was rejected because a self-signed certificate needs an administrator to import it on every machine, and a public or an organisation's certificate costs money or an approval and gives a second package identity.

## Consequences

- A new version reaches the install only through the bucket: the extension's `publish-store-bundle.ps1` writes each release with its Store-signed bundle into `xxthunder-scoop-apps`, so a release that skips that step is never installed or updated.
- A new version reaches GitHub only after the Store has signed it, so the install follows the Store's certification delay.
- Under PowerShell 7 the manifest loads the Appx module through Windows PowerShell compatibility; under Windows PowerShell 5.1, which runs the install, the module is native.
