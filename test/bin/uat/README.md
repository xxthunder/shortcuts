# UAT scripts for starting a script

Fixtures for a UAT of starting a script from Command Palette with the
[Shortcuts extension](https://github.com/xxthunder/CmdPal.Extension.Shortcuts). `%USERPROFILE%\shortcuts`
is one of its folders, so after an update typing `uat` in the main search lists them all.
`uat.Tests.ps1` runs each one and checks what this table says.

| Script | Kinds | Does | A UAT expects |
|---|---|---|---|
| `uat-ok` | `.ps1`, `.bat`, `.cmd` | prints `uat-ok: done`, exits 0 | the window closes at once |
| `uat-fail` | `.ps1`, `.bat`, `.cmd` | prints `uat-fail: failing with exit code 3`, exits 3 | the window stays open with `uat-fail.<ext> exited with code 3.` until a key is pressed |
| `uat-throw` | `.ps1` | throws `uat-throw: terminating error` | the window stays open with the error and `uat-throw.ps1 exited with code 1.` |
| `uat-args` | `.ps1`, `.bat`, `.cmd` | prints each argument in brackets, exits 0 | started with Ctrl+Enter and `one "two three"`: `[one]` and `[two three]`, then the window closes |

A `.ps1` here has no `.bat` wrapper: each kind of script is a test case of its own.
