# ADR-0011: The install settles the launcher hotkeys from their settings and asks only on a conflict

```{decision} The install settles the launcher hotkeys from their settings and asks only on a conflict
:id: ADR-0011
:status: Accepted
```

**Status**: Accepted
**Date**: 2026-11-29
**Related**: [SC-097](../../backlog/sc-097.md), [SC-086](../../backlog/sc-086.md)

## Context

The install also runs on every update (`update.bat`, or the install command again). Before SC-097 it set Command Palette to `Alt+Space` on every run, and a machine that still had Keypirinha kept it on the same key: two launchers fought over one hotkey, and the user guide asked the user to uninstall Keypirinha by hand.

A migration has to ask the user what to do with Keypirinha, but a question on every update is noise, and an install that resets a hotkey on every run overrides what the user settled.

## Decision

- The install reads the launchers' state from their own settings: whether Keypirinha is installed through scoop, `hotkey_run` in Keypirinha's user `Keypirinha.ini`, and `Hotkey` in Command Palette's `settings.json`. It stores no state of its own.
- When Command Palette and Keypirinha already split `Alt+Space` and `Win+Alt+Space` between them, the install asks nothing and changes neither key.
- Otherwise, with Keypirinha installed, it asks once: remove Keypirinha (the default) or keep it; kept, which launcher gets `Alt+Space`. The other one gets `Win+Alt+Space`.
- Without Keypirinha, Command Palette gets `Alt+Space`, as SC-086 decided.
- Every settings file is changed by one key, with every other setting kept, and only when the value differs.
- When Command Palette's hotkey or the extension's folders changed and PowerToys runs, the install restarts PowerToys, so the change takes effect at once and no two launchers sit on one key until a manual restart.

## Alternatives considered

- **Ask on every run.** It was rejected because the install runs on every update, and the answer does not change between updates.
- **Free input of each launcher's hotkey.** It was rejected by the author: the only conflict is two launchers on one key, and a choice between two keys needs no hotkey parser.
- **Leave Keypirinha to the user** (the state SC-086 left). It was rejected because the two launchers then fight over `Alt+Space` until the user finds the manual step.

## Consequences

- A launcher split that the user sets by hand to other keys than `Alt+Space` and `Win+Alt+Space` is not recognised; the next install asks again.
- Without Keypirinha, the install still sets Command Palette to `Alt+Space` on every run; a user who changes Command Palette's hotkey by hand gets it reset by the next update.
- Removing Keypirinha keeps its persisted profile, so `scoop install keypirinha` brings it back as it was.
