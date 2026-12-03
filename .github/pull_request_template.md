For a new preset, follow [CONTRIBUTING.md](https://github.com/nicolaair/rex-presets/blob/main/CONTRIBUTING.md) and check each item before requesting review.

Delete this checklist if your PR does not add a preset.

- [ ] This PR adds one Lua preset. `setup(opts)` starts with the Windows guard and returns the module.
- [ ] The action and default key are unique. A custom key works and `key = false` skips the binding.
- [ ] Strings shown in Rex use the feature name or “Presets”. Pure logic lives in `rex_presets/lib/`.
- [ ] The preset has a spec using `fake_rex` and an entry in the shared preset list.
- [ ] The README has a table row linked to a short usage section. The changelog has an `Unreleased` entry.
- [ ] `mise run check` and `mise run rex-check` pass.
