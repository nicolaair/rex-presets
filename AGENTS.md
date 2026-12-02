# rex-presets

This repository ships reusable Lua 5.1 presets for the Rex terminal multiplexer. Users load a preset from their own `init.lua` and call `setup` to register its action and configure its key.

## Layout

- `rex_presets/` contains the preset modules. Shared Rex client helpers live in `rex_presets/lib/`.
- `.github/workflows/` checks Lua formatting and linting and updates the Homebrew tap for release tags.

## Preset contract

- Return a module table that exports `setup(opts)`. Register actions and bindings in `setup` and return the module table.
- Use the default key if `opts.key` is absent, use a custom key if supplied, and skip the binding if `opts.key` is `false`. Preserve action names so existing user bindings keep working.
- Call `rex.call`, `rex.exec` and `rex.client.queue` only inside action callbacks. Rex adds the global `rex` table to Lua 5.1.

## Checks

- Run `stylua --check rex_presets/` and `luacheck rex_presets/`.
- Run `actionlint` when editing the workflows, if installed.
- Run `REX_CONFIG=<tmp>/init.lua rex config check` with a temporary config that adds the worktree to `package.path` and calls both presets' `setup()`. Expect two actions, two bindings and no warnings.

## Conventions

- Indent Lua with two spaces, use Unix line endings and keep lines within 100 columns. Write comments in English and explain why the code works that way.
- Write docs and commits in English. Use `area: change` for commit subjects, for example `attention_next: skip idle panes`.
- Keep commits and PRs free of agent co-authorship and generated-with footers.
