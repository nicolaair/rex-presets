# rex-presets

`rex-presets` helps you manage multiple coding agents in the Rex terminal multiplexer. Open a shell next to the current tab, jump to a pane that needs attention, or launch an agent in a separate Git worktree. Agents start only when you invoke the worktree action. The presets use your existing Rex sessions.

## Requirements

- Rex `0.1.0-preview.25` or newer (API revision 24). The Rex server reads `init.lua` and runs the presets on its host as its own user. Install and run the optional tracker there as the same user. If the Mac app connects to a Linux server, install `rex-presets` on the Linux host.
- macOS and Linux servers support the presets and the tracker. On Windows and FreeBSD servers the presets load and run, and `alt+cmd+.` cycles all attention panes without the tracker.
- `agent_worktree` requires Git 2.31 or newer on the server host, including Windows. Interactive use needs a Rex app that can show prompts.
- The tracker needs the Rex CLI on the server host. Use `REX_BIN` to override the [CLI lookup](#unseen-first-the-attention-tracker).

**Tested on** macOS with the Rex server and app at `0.1.0-preview.25`. Linux and Windows server behavior has unit-test coverage only. In particular, `agent_worktree` is untested on a live Windows server.

## Install with Homebrew

1. If Homebrew asks you to trust the tap, run `brew trust --tap nicolaair/tap`. Install with `brew install nicolaair/tap/rex-presets`.
2. Run `brew info rex-presets` and copy the `package.path` line from the caveats into the server's `init.lua` (usually `~/.config/rex/init.lua`, or `%AppData%\rex\init.lua` on Windows). Add one line per preset you want to enable, then run `rex config reload`.

   ```lua
   require("rex_presets.tab_after_current").setup()
   require("rex_presets.attention_next").setup()
   require("rex_presets.agent_worktree").setup()
   ```

## Install from a clone

1. Clone the [repository](https://github.com/nicolaair/rex-presets) onto the Rex server host.
2. Add the absolute path to the clone and the presets you want to the server's `init.lua`. Run `rex config reload`.

   ```lua
   package.path = "/path/to/rex-presets/?.lua;" .. package.path
   require("rex_presets.tab_after_current").setup()
   require("rex_presets.attention_next").setup()
   require("rex_presets.agent_worktree").setup()
   ```

## New tab after current

`tab_after_current` registers `tab_new_after_current` on `cmd+t`, replacing Rex's built-in binding. It opens a shell tab immediately after the current tab, using the current pane's working directory when the pane reports it. Otherwise Rex opens the shell in its default directory.

| Option | Default | Effect |
| --- | --- | --- |
| `key` | `"cmd+t"` | Bind a custom key or pass `false` to keep Rex's built-in binding. |
| `select_delay` | `0.15` | Seconds to wait before asking the app to show the tab. Use `0` to skip the wait. |

```lua
require("rex_presets.tab_after_current").setup({ key = "ctrl+shift+t" })
```

## Next pane needing attention

`attention_next` registers `attention_next` on `alt+cmd+.`. It cycles through panes across all sessions on the current Rex server. By default, blocked panes come first, followed by errors and then completed work, with the oldest report first within each group. A done record can remain in the cycle after the blue dot clears, until the program reports again or the record is removed.

| Option | Default | Effect |
| --- | --- | --- |
| `key` | `"alt+cmd+."` | Bind a custom key or pass `false` to skip binding. |
| `select_delay` | `0.15` | Seconds to wait before asking the app to show the pane's tab. Use `0` to skip the wait. |
| `states` | `{ "blocked", "error", "done" }` | Non-empty list of states in priority order. Also accepts `working` and `idle` for the cycle. |
| `state_dir` | `$XDG_STATE_HOME/rex-presets` or `~/.local/state/rex-presets` | Directory containing the tracker snapshot. |

Cycle through blocked panes only.

```lua
require("rex_presets.attention_next").setup({ states = { "blocked" } })
```

### Unseen first: the attention tracker

Rex shows a blue tab dot for an unseen blocked, error, or done status. Only the app knows which statuses it has shown, so the optional tracker uses server events to estimate which panes still have a dot. With the default state order, the key visits unseen blocked panes, then unseen errors, then unseen completed panes, oldest first within each group. Once no other pane is marked unseen, the key cycles through every attention pane, including ones you have seen. It also uses that full cycle if the snapshot is missing or invalid, or if the tracker's last heartbeat is more than 90 seconds old.

A tab switch marks that tab's statuses seen, and the tracker assumes you are watching the active tab in the session where you last switched tabs. A session switch without a tab switch can therefore mark a fresh status in the session you left as seen. A new status in the session you are watching can get one extra jump if you last switched tabs more recently in another session. The server tracks the active tab per session, so if you share a session between a Mac and an iPhone, a tab switch in either app marks statuses seen for both.

Start the tracker with `brew services start rex-presets` and stop it with `brew services stop rex-presets`. From a clone, run `bin/rex-presets-tracker` in a spare pane and press Ctrl+C to stop it. The tracker uses one `rex` process of about 40 MB. It reads statuses and writes one snapshot without creating, focusing, or closing tabs, panes, or sessions.

- **Location.** Run it on the Rex server host as the server's user so the action can read its snapshot. The wrapper rejects `REX_SERVER` values such as `ssh://…` and `tcp://…`. Supply only a local socket when setting `REX_SERVER`. Avoid Unix sockets forwarded over SSH, which the wrapper cannot detect. A shared Linux server running as the `rex` system account is unsupported in v0.1.
- **State and log.** The snapshot is `$XDG_STATE_HOME/rex-presets/attention.json`, or `~/.local/state/rex-presets/attention.json` when `XDG_STATE_HOME` is unset or empty. The tracker and server must see the same `XDG_STATE_HOME`. To use an explicit directory, set `REX_PRESETS_STATE_DIR` for the tracker and pass the same path as `state_dir` to `attention_next.setup`. The action writes its visits separately in `attention-visits.json`. The Homebrew service logs to `$(brew --prefix)/var/log/rex-presets-tracker.log`.
- **CLI lookup.** The wrapper tries `REX_BIN`, then `rex` on `PATH`. On macOS it then looks in the server app bundle installed by Rex at `~/Library/Application Support/com.superlogical.rex/RexServer/Versions/Current/Rex Server.app/Contents/MacOS/rex`. On Linux it tries `~/.local/bin/rex`, `/usr/local/bin/rex`, and `/usr/bin/rex` in that order.
- **Linux.** Homebrew creates the systemd user unit `~/.config/systemd/user/sh.brew.rex-presets.service`. It runs while you are logged in. To keep it running after logout, run `loginctl enable-linger "$USER"` once. Alpine and other hosts without systemd are untested. Run `rex-presets-tracker` from your own supervisor there.
- **Windows and FreeBSD.** The wrapper reports an unsupported platform and exits. The key uses the full attention cycle. On Windows servers, the presets skip the `select_delay` wait, so the app may occasionally fail to follow a tab switch.

## Agent in a Git worktree

`agent_worktree` registers `agent_worktree` on `alt+cmd+g`. From a pane in a Git worktree, enter a branch and pick an agent. The preset creates or reuses a worktree, opens a tab after the current one, and labels it with the branch. It types the agent command followed by Enter into your shell in the new tab. Pick Shell to leave the shell ready for input. Cancelling either prompt leaves worktrees and tabs untouched.

| Option | Default | Effect |
| --- | --- | --- |
| `key` | `"alt+cmd+g"` | Bind a custom key or pass `false` to skip binding. |
| `select_delay` | `0.15` | Seconds to wait before asking the app to show the tab. Use `0` to skip the wait. |
| `git` | `"git"` | Git executable. Pass an absolute path via `opts.git` if Git is missing from the server's `PATH`. |
| `path` | `"{parent}/{repo}.worktrees/{branch}"` | New worktree path. `{root}` is the main checkout, `{parent}` its parent directory, `{repo}` its directory name, and `{branch}` the branch name with slashes replaced by hyphens. |
| `git_timeout` | `20` | Timeout for `git worktree add` in seconds. Accepts positive values up to `25`. |
| `agents` | Claude Code (`claude`), Codex (`codex`), Shell (`shell`) | Non-empty list of entries with unique `id`, a `title`, and an optional `command`. By default, Claude Code runs `claude`, Codex runs `codex`, and Shell runs no command. With one entry the action skips the agent picker. |

The default path puts branch `feat/search` from `/projects/app` in `/projects/app.worktrees/feat-search`. To offer just Codex, configure a single entry.

```lua
require("rex_presets.agent_worktree").setup({
  agents = { { id = "codex", title = "Codex", command = "codex" } },
})
```

Bare repositories and submodules are unsupported. When there is no matching local or remote-tracking branch, the new branch starts from the current worktree's HEAD. Remove worktrees manually with `git worktree remove <path>`.

## Other clients and keys

`cmd` is the same modifier as `super` or `win`, so `cmd+t` means Win+T on Windows. The server's `init.lua` cannot bind keys per client. Pass `key = false` and choose a binding with `rex.bind`.

```lua
require("rex_presets.tab_after_current").setup({ key = false })
rex.bind("ctrl+shift+t", "tab_new_after_current")
```

## Troubleshooting

A failed `require` fails the whole config load. If you share your config with machines that lack the package, guard the import for each preset.

```lua
local ok, preset = pcall(require, "rex_presets.tab_after_current")
if ok then
  preset.setup()
end
```

Run `rex config check /path/to/init.lua` to check the configuration for diagnostics.

## Contributing

See [AGENTS.md](AGENTS.md) for the preset contract. Run `mise install && mise run setup` once per clone, then run `mise run check`.

## License

[MIT](LICENSE)
