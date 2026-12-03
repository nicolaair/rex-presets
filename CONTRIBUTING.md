# Contributing

A preset is a Lua 5.1 module that adds an action and a configurable key binding to Rex. Submit one preset per pull request.

1. Add `rex_presets/<name>.lua`. Export `setup(opts)` on the module table. Start `setup` with `if preset.unsupported(ACTION) then return M end`, then register the action and binding and return the module. See [`tab_after_current.lua`](rex_presets/tab_after_current.lua) for an example and [AGENTS.md](AGENTS.md) for the full preset contract and code conventions.
2. Choose a unique action name and a default key that no other preset uses. Prefer a key that Rex leaves free. `tab_after_current` deliberately replaces Rex's built-in `cmd+t`. Honor a custom `opts.key` and skip the binding when `opts.key` is `false`.
3. Use the feature name or “Presets” in strings shown in Rex. Put pure logic in `rex_presets/lib/`.
4. Add `spec/<name>_spec.lua` using [the fake Rex runtime](spec/support/fake_rex.lua). Register the module name, action name and default key in [the shared preset list](spec/support/presets.lua).
5. Add a row to the preset table in [README.md](README.md) with the module name in backticks, default key and a short description. Link the name to a short README section that explains how to use the preset.
6. Add a line under `## [Unreleased]` in [CHANGELOG.md](CHANGELOG.md). Create the section above the latest release if needed.

Run `mise install` and `mise run setup` once per clone. Run `mise run check` and, with `rex` and `jq` available, `mise run rex-check` before opening the pull request.

The maintainer tags releases.
