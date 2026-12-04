# WSL Manager requirements

What [WSL Manager](../wsl-manager.md) does now, for its frame and interface: the start, the CLI dispatch, the menu, the selection of a distribution, the confirmation of a destructive action and the commands run in a distribution. A requirement changes when the tool's behaviour changes, in the commit that closes the backlog item that changed it; no item links to it.

## Frame and interface

### Start

~~~{req} wsl-manager runs only from a Windows drive
:id: REQ_WSL_DRIVE_PATH

wsl-manager runs only from a Windows drive. Started from any other path, such as `\\wsl.localhost\...`, it stops before any command with a message that names a Windows drive.
~~~

~~~{req} wsl-manager needs WSL 2
:id: REQ_WSL_WSL2

wsl-manager needs WSL 2. Without `wsl`, it stops with "WSL is not installed". If `wsl --version` fails (WSL 1), it stops and points to `update-wsl`.
~~~

~~~{req} the batch wrapper starts the tool and passes on its failure
:id: REQ_WSL_WRAPPER
:implemented_in: tools/wsl-manager/wsl-manager.bat

`wsl-manager.bat` starts the tool with `pwsh`, passes every argument on, and exits with 1 when the tool fails.
~~~

### CLI

~~~{req} a command as the first argument runs without the menu
:id: REQ_WSL_CLI_COMMAND

A command as the first argument runs without the menu. Only the 17 commands are accepted: `list`, `install`, `shell`, `clone`, `remove`, `update`, `compact`, `setup-user`, `setup-proxy`, `setup-ca`, `setup-dev-stack`, `sync-ssh-config`, `repair-interop`, `terminate`, `shutdown`, `update-wsl`, `configure-wsl`. Any other command, or a `-Runtime` other than `podman` or `docker`, is refused before anything runs. `list` prints the distribution table.
~~~

~~~{req} a distribution is given by name or by number
:id: REQ_WSL_CLI_DISTRO

A distribution can be given by name or by its number in the table, counting from 1. A number out of range is refused with a message that names the valid range. An unknown name is refused with `Distribution '<name>' not found.` Either way, the command does nothing.
~~~

```{req} in CI and tests the tool never prompts
:id: REQ_WSL_NO_PROMPT

In CI and tests, wsl-manager never prompts. The menu is refused, with a hint to use command arguments. A command that needs a distribution and has none warns "Provide -Name" and does nothing. A destructive confirmation counts as yes.
```

### Menu

```{req} the menu lists the commands next to the distribution table
:id: REQ_WSL_MENU

Without a command, the menu starts. It is a "WSL Manager" panel with the distribution table, then the 17 menu entries in the documented order. The whole menu fits without scrolling, and typing searches it.
```

~~~{req} the table shows each distribution with its state
:id: REQ_WSL_TABLE

The table shows number, name, state (Running or Stopped), architecture (1 or 2) and a default marker. Its title is the version of WSL itself, not the architecture. With no distributions, it shows "No WSL distributions found.". If the list cannot be read, the panel shows "Could not load distributions." and the menu still works. The state is read from English, German and French `wsl` output.
~~~

```{req} the menu waits after a command and redraws
:id: REQ_WSL_MENU_LOOP

After a command, the menu waits for Enter, then redraws with a fresh list. If a command fails, its error is shown and the menu stays. Quit or Ctrl+C ends the menu. There is no pause after "Back to main menu", after a No at a confirmation, or after "Refresh list".
```

~~~{req} wsl-manager offers a picker when a command needs a distribution
:id: REQ_WSL_PICKER

When a command needs a distribution and none was given, wsl-manager shows a searchable picker of the names, with "Back to main menu" as the last entry. Back runs nothing; from the menu, it returns to the menu. A chosen name is echoed as `Selected distribution: <name>`.
~~~

~~~{req} a step that takes something away asks first
:id: REQ_WSL_CONFIRM

A step that takes something away asks `[y/N]`: only `y`, in either case, goes ahead, and Enter or anything else means No. A distribution name in the prompt is shown as typed, with brackets escaped.
~~~

### Running in a distribution

~~~{req} a command runs inside a distribution through bash
:id: REQ_WSL_DISTRO_COMMAND

A command runs inside a distribution through `bash`, after a check that the distribution exists. A non-zero exit stops the command with an error, unless that step is allowed to fail.
~~~
