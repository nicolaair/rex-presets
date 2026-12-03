# rex-presets

This repository ships reusable Lua 5.1 presets for the Rex terminal multiplexer. Users load a preset from their own `init.lua` and call `setup` to configure its bindings.

## Layout

- `rex_presets/` contains the preset modules.
- `rex_presets/scripts/` contains the tracker script.
- `bin/` contains the preset installer and tracker wrapper.
- `scripts/` contains the release scripts.
- `spec/` contains busted specs. Shared fakes live in `spec/support/`.
- `.github/workflows/` runs `mise run check` and updates the Homebrew tap for release tags.

## Preset contract

- Return a module table that exports `setup(opts)`. In `setup`, register zero or more own actions, bind one or more keys by default, and return the module table. A binding may target a built-in Rex action. Preserve action names so existing user bindings keep working.
- Single-key presets take `opts.key`, which defaults to the preset's key and can be set to a custom key or `false` to skip the binding. Multi-key presets take a table of keys and their values, where `false` drops a key.
- Call `rex.call`, `rex.exec` and `rex.client.queue` only inside action callbacks. Rex adds the global `rex` table to Lua 5.1.
- Put preset logic in pure functions in `rex_presets/lib/` and test them in `spec/`.
- Use `lib/call.lua` for server API calls. Use `must` for required calls and `try` for optional data.
- Keep `setup` non-throwing. Warn through `lib/preset.lua` on invalid options and use the defaults.
- Keep `pcall` off any code path that reaches `rex.ui` so prompts can suspend the action.
- Follow [CONTRIBUTING.md](CONTRIBUTING.md) to add a preset. List its own actions and map each default key to its target action in [spec/support/presets.lua](spec/support/presets.lua).
- Add a line to `CHANGELOG.md` for every user-visible change.

## Checks

- Tools and tasks are in `mise.toml`. Once per clone: `mise install && mise run setup` (luacheck and busted go to `.luarocks/`).
- `mise run check` runs the CI checks (StyLua, luacheck, actionlint, busted specs and release script tests). `mise run fmt` formats Lua.
- `mise run rex-check` loads every preset into a scratch config and checks the action and binding counts from `spec/support/presets.lua` and zero diagnostics. The check runs with the `rex` CLI and `jq` without a running Rex server.

## Conventions

- Indent Lua with two spaces, use Unix line endings and keep lines within 100 columns. Write comments in English and explain why the code works that way.
- Strings a Rex user sees inside the app (action titles, prompt titles and placeholders, toasts, action error messages) say "Presets" or name the feature, never "rex-presets". Keep "rex-presets" for the package, repo, formula, paths, service and log names.
- Write docs and commits in English. Use `area: change` for commit subjects, for example `attention_next: skip idle panes`.
- Keep commits and PRs free of agent co-authorship and generated-with footers.
