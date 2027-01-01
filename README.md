# rex-presets

Presets for [Rex](https://www.superlogical.com/rex) by Superlogical: actions and keys for the Rex apps, run by the Rex server.

Rex is in beta. This repository has no Rex code; you need your own Rex install.

![Installing rex-presets, then agent_worktree, tab_after_current and attention_next in Rex](docs/demo.gif)

| Preset | Default key | What it does |
| --- | --- | --- |
| [`tab_after_current`](#new-tab-after-current) | `cmd+t` | Opens a shell tab after the current tab. |
| [`attention_next`](#next-pane-needing-attention) | `alt+cmd+.` | Cycles through panes that need attention. |
| [`agent_worktree`](#agent-in-a-git-worktree) | `alt+cmd+g` | Starts an agent in a Git worktree. |
| [`clear_screen`](#clear-screen) | `cmd+l` | Clears the screen and scrollback of the focused pane. |
| [`typography`](#typography) | `alt+shift+-` | Types characters that Option-as-Alt swallows, “—” by default. |
| [`tab_refresh`](#tab-refresh) | `alt+cmd+r` | Redraws Rex for Mac when it shows the previous tab's content. |

## Requirements

- Rex `0.1.0-preview.25` or newer. The Rex server loads `init.lua` and runs the presets. Install `rex-presets` and run the tracker on the server host, as the server's user.
- A macOS or Linux server. The keys work in the Rex apps connected to it. Only a macOS server with the Mac app is tested live.
- Windows is not supported yet; support may come later. On a Windows server each preset logs a warning and registers nothing.
- `agent_worktree` needs Git 2.31 or newer. Its prompts need a Rex app that can show them; otherwise [pass the arguments](#agent-in-a-git-worktree).

## Install

### Homebrew

```sh
brew install nicolaair/tap/rex-presets
rex-presets add agents typography
```

`rex-presets list` shows the available presets, groups, and default keys. Use `rex-presets remove` with the names you want to remove.

Use `--config <path>` to select the config file. Without that option, the command uses a non-empty `REX_CONFIG` or defaults to `${XDG_CONFIG_HOME:-$HOME/.config}/rex/init.lua`. If a preset is enabled through a group, remove the group or set `name = false` by hand in the `setup` call.

### Manual setup

Add these lines to the server's `init.lua` (usually `~/.config/rex/init.lua`). Use the clone's root or the `share/rex-presets` directory under the path printed by `brew --prefix rex-presets`.

```lua
package.path = "/path/to/rex-presets/?.lua;" .. package.path
require("rex_presets").setup({ "agents", typography = { chars = { ["alt+-"] = "–" } }, tab_after_current = false })
```

List group or preset names as strings. Use `name = { ... }` to pass preset options or `name = false` to exclude a preset from the selection. Run `rex config reload` after editing. Per-preset `require("rex_presets.<name>").setup()` lines still work.

| Group | Presets |
| --- | --- |
| `agents` | `tab_after_current`, `attention_next`, `agent_worktree` |
| `editing` | `clear_screen`, `typography` |

Single-key presets take `key` (a key string, or `false` for no binding). `tab_after_current`, `attention_next` and `agent_worktree` take `select_delay` (seconds to wait before the app shows the tab, default `0.15`, `0` to skip).

## New tab after current

`tab_after_current` binds `cmd+t` to open a shell tab after the current one, in the current pane's directory. It replaces Rex's built-in `cmd+t`; pass `key = false` to keep that.

## Next pane needing attention

`attention_next` binds `alt+cmd+.` to cycle through panes that need attention in all sessions, oldest report first within each state.

| Option | Default | Effect |
| --- | --- | --- |
| `states` | `{ "blocked", "error", "done" }` | States to visit, in priority order. `working` and `idle` also work. |
| `state_dir` | `$XDG_STATE_HOME/rex-presets`, else `~/.local/state/rex-presets` | Tracker snapshot directory. No default when `HOME` is unset. |

### Unseen first: the tracker

The optional tracker guesses from server events which tabs still show a blue dot. The key visits those panes first. If the snapshot is missing or over 90 seconds old, or no unseen pane is left, the key cycles through all attention panes. Statuses that exist when the tracker starts count as seen.

- Start it with `brew services start rex-presets`, or from a clone with `bin/rex-presets-tracker` in a spare pane. Stop it with `brew services stop rex-presets` or Ctrl+C; its `rex do` child stops with it.
- With the Rex server down, it retries every 15 seconds instead of starting the server.
- A non-empty `REX_SERVER` must be a local socket.
- For another snapshot directory, set `REX_PRESETS_STATE_DIR` for the tracker and the same `state_dir` for `attention_next`.
- It finds the `rex` CLI via `REX_BIN` (an error if set but not executable), then `PATH`, then the Rex install location.
- The Homebrew service logs to `$(brew --prefix)/var/log/rex-presets-tracker.log`. On Linux, run `loginctl enable-linger "$USER"` once to keep it after logout.

## Agent in a Git worktree

`agent_worktree` binds `alt+cmd+g`. From a pane in a Git worktree, it asks for a branch and an agent, creates or reuses the branch's worktree, opens a tab after the current one in it, and types the agent's command. The current pane must have reported its directory, or the action fails with "the current pane has not reported its directory".

Pass `branch` and `agent` (an `id` from `agents`) to skip the prompts; an unknown `agent` is an error.

```sh
rex do agent_worktree branch=feat/x agent=codex
```

| Option | Default | Effect |
| --- | --- | --- |
| `git` | `"git"` | Git executable. Set it to an absolute path if `git` is not on the server's `PATH`. |
| `path` | `"{parent}/{repo}.worktrees/{branch}"` | Worktree path. `{root}` is the main checkout, `{parent}` its parent, `{repo}` its name, `{branch}` the branch with `/` replaced by `-`. |
| `git_timeout` | `15` | Seconds for `git worktree add`, up to `15`. |
| `agents` | ids `claude`, `codex`, `shell` | List of `{ id, title, command }` with unique `id`. No or empty `command` types nothing. One entry skips the picker. |

A new branch starts from the current HEAD when no local or remote branch matches. If a worktree's directory was deleted, run `git worktree prune`.

## Clear screen

`clear_screen` binds `cmd+l` to clear the screen and scrollback of the focused pane.

## Typography

`typography` binds `alt+shift+-` to type an em dash (`—`) when Rex uses Option as Alt. Entries in `chars` add or replace bindings. Set a key's value to `false` to drop that binding.

```lua
require("rex_presets.typography").setup({ chars = { ["alt+-"] = "–", ["alt+;"] = "…" } })
```

## Tab refresh

After a tab switch, Rex for Mac 1.0.2 sometimes keeps showing the previous tab's content until the new tab prints something. `tab_refresh` makes the app redraw: it makes the main window one point taller and puts the height back. `alt+cmd+r` does this on demand. With [the tracker](#unseen-first-the-tracker) running, it also happens 0.3 seconds after each tab switch, by click or by key. The preset belongs to no group; enable it by name.

The Rex server must run on the same Mac as the app, and Rex needs access in System Settings → Privacy & Security → Accessibility. The preset leaves a full-screen window alone.

## Other keys

`cmd` is the same as `super`. To bind a second key for a preset in the table above, pass the action it binds and any required arguments to `rex.bind`.

```lua
rex.bind("ctrl+shift+t", "tab_new_after_current")
```

## Contributing

Add your own preset by following [CONTRIBUTING.md](CONTRIBUTING.md).

## License

[MIT](LICENSE)
