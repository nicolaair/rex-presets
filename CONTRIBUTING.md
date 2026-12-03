# Contributing

A preset is a Lua 5.1 module that registers zero or more own actions and binds one or more keys by default. A binding can target a built-in Rex action. Submit one preset per pull request.

1. Add `rex_presets/<name>.lua` and export `setup(opts)` on the module table. Start `setup` with `if preset.unsupported(LABEL) then return M end`, register any own actions, bind keys with `preset.bind` and return the module. Warn with `preset.warn` and call the server through `call.must` or `call.try`. See [AGENTS.md](AGENTS.md) for the full contract and [`tab_after_current.lua`](rex_presets/tab_after_current.lua) for an example.
2. Choose unique names for any own actions and default keys that no other preset uses. Prefer keys that Rex leaves free. `tab_after_current` deliberately replaces Rex's built-in `cmd+t`. Single-key presets take `opts.key` and skip the binding when it is `false`. Multi-key presets take a table of keys and their values, where `false` drops a key.
3. Use the feature name or “Presets” in strings shown in Rex. Put pure logic in `rex_presets/lib/`.
4. Add the preset name and default keys to [the runtime registry](rex_presets/lib/registry.lua). Keep each entry on one line for the CLI and add the preset to a group if appropriate.
5. Add `spec/<name>_spec.lua` using [the fake Rex runtime](spec/support/fake_rex.lua). In [the preset test fixture](spec/support/presets.lua), list the preset's own action names in `actions` and map each default key to its target action in `keys`.
6. Add a row to the preset table in [README.md](README.md) with the module name, default keys and a short description. Link the module name in backticks to its usage section. Put each key in backticks and join multiple keys with a comma and space in ascending order.
7. Add a line under `### Added` in `## [Unreleased]` in [CHANGELOG.md](CHANGELOG.md). Create the section above the latest release if needed.

Run `mise install` and `mise run setup` once per clone. Run `mise run check` and, with `rex` and `jq` available, `mise run rex-check` before opening the pull request. `rex-check` checks the action and binding counts from `spec/support/presets.lua` and requires zero diagnostics.

The maintainer tags releases.
