# auto-yazi

Herdr plugin. Splits the focused pane: shell or Claude Code on the left, yazi on the right.
Runs only when you press the key. It never runs on workspace or pane creation.

| Key | Left pane | Right pane |
|---|---|---|
| `` ` `` `y` (`prefix+y`) | empty shell | `yazi` |
| `` ` `` `Y` (`prefix+shift+y`) | `claude` | `yazi` |

Both panes start in the focused pane's **current** directory (after `zi`/`cd`),
not the workspace's starting directory. Focus stays on the left pane.

## Configure

Edit `config.toml` (linked to `~/.config/herdr/plugins/config/auto-yazi/config.toml`).
Changes apply on the next key press. No reload needed.

- `layout.left_ratio`: left pane share, `0.2`-`0.8`. `0.70` gives 70/30.
- `layout.direction`: `"right"` (side by side) or `"down"` (stacked).
- `layout.enabled`: `false` makes both keys do nothing.
- `[terminal_yazi]` / `[claude_yazi]`: `left_command` (empty = plain shell), `right_command`.
- `behavior.focus_left`: `false` moves focus to the new right pane.

Bad values fall back to the default and show a Herdr toast.
Keys are bound in `herdr/config.toml` (`[[keys.command]]`, `type = "plugin_action"`).

## Safety

- Does nothing (shows a toast) if a command is not in `PATH`.
- Does nothing if the right-hand tool already runs in the neighbour pane (no duplicates).
- Does not type `left_command` into a pane that runs something other than its shell.
- A lock file stops a double key press from splitting twice.

## Requirements

`uv` (runs `setup.py` with Python 3.11+ for `tomllib`; system Python is 3.10). No other dependencies.

## Install / uninstall

```sh
herdr plugin link ~/.dotfiles/herdr/plugins/auto-yazi
./install   # links config.toml into the plugin config dir
herdr server reload-config
```

```sh
herdr plugin unlink auto-yazi
rm ~/.config/herdr/plugins/config/auto-yazi/config.toml
# then remove the two auto-yazi [[keys.command]] blocks from herdr/config.toml
herdr server reload-config
```
