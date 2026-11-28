# ADR-0009: Command Palette replaces Keypirinha as the launcher

```{decision} Command Palette replaces Keypirinha as the launcher
:id: ADR-0009
:status: Accepted
```

**Status**: Accepted
**Date**: 2026-11-29
**Related**: [SC-070](../../backlog/sc-070.md), [SC-086](../../backlog/sc-086.md)

## Context

Keypirinha was the launcher this repository installed on `Alt+Space`. It is dormant: its last release is 2.26 from 2020-11-08, its core is closed source, and new issues such as a broken hotkey on Windows 11 get no answer. A launcher that nobody maintains is a risk for a toolkit whose whole entry point is the launcher.

SC-070 tried PowerToys Command Palette in daily use against Keypirinha as the yardstick. It found apps, web search and history ranking covered, and one gap for this repository: Command Palette has no catalog for an own folder, so the scripts and links of `~\shortcuts` and `~\shortcuts_private` did not show up. The author's verdict on 2026-11-08 was to replace Keypirinha.

## Decision

- PowerToys Command Palette is the launcher of this repository, on `Alt+Space`. The install installs PowerToys and no longer installs Keypirinha.
- The gap of the trial, the shortcuts folders, is closed by an own Command Palette extension, CmdPal.Extension.Shortcuts, not by links in the Start menu.
- A machine that still has Keypirinha is moved by the install, not by hand (SC-097).

## Alternatives considered

- **Keep Keypirinha.** It was rejected because it is dormant and closed source (see Context).
- **Flow Launcher.** The author used it for about a year and rejected it as not coming close to Keypirinha; SC-069 removed it from the repository.
- **Wox.** It is open source and developed again, and SC-071 is the item to try it. It was not tried before this decision; SC-071 stays open.
- **Command Palette without an own extension**, with generated `.lnk` files in the Start menu for the scripts. The trial showed that Command Palette skips junctions and picks up a new `.lnk` only after a restart, so the folders would never be current.

## Consequences

- The repository depends on PowerToys and on the extension it builds for Command Palette; the folder catalog is code to maintain.
- After PowerToys starts, the hotkey works only once its tray icon is there, which takes a while; Keypirinha was ready almost at once. The trial accepted this.
- Command Palette has no PowerShell parameter completion; it would take another extension.
- The way back is cheap: `scoop install keypirinha` restores it with its persisted profile, and the install can give it a hotkey of its own next to Command Palette (SC-097).
