# rex-presets

`rex-presets` provides reusable Lua presets for the Rex terminal multiplexer. Enable the presets you want from `~/.config/rex/init.lua`.

## New tab after current

Opens a tab immediately after the current tab and inherits the working directory reported by the shell when available.

Load `rex_presets.tab_after_current` to register `tab_new_after_current`. The default key is `cmd+t`. Pass `setup({ key = "<key>" })` to override it or `setup({ key = false })` to register the action without binding a key.

## Next pane needing attention

Cycles through panes across all sessions on the current Rex server. Blocked panes come first, followed by errors and then completed work, with the oldest status first within each group.

Load `rex_presets.attention_next` to register `attention_next`. The default key is `alt+cmd+.`. Pass `setup({ key = "<key>" })` to override it or `setup({ key = false })` to register the action without binding a key.

## Install with Homebrew

```sh
brew install nicolaair/tap/rex-presets
```

Add this to `~/.config/rex/init.lua`:

```lua
for _, prefix in ipairs({ "/opt/homebrew", "/usr/local", "/home/linuxbrew/.linuxbrew" }) do
  local dir = prefix .. "/share/rex-presets"
  local probe = io.open(dir .. "/rex_presets/lib/client.lua")
  if probe then
    probe:close()
    package.path = dir .. "/?.lua;" .. package.path
    break
  end
end
require("rex_presets.tab_after_current").setup()
require("rex_presets.attention_next").setup({ key = "alt+cmd+." })
```

## Install from a clone

Clone `https://github.com/nicolaair/rex-presets.git` anywhere. In `~/.config/rex/init.lua`, replace the Homebrew path lookup with the absolute path to the clone and call `setup` for the presets you want.

```lua
package.path = "/path/to/rex-presets/?.lua;" .. package.path
require("rex_presets.tab_after_current").setup()
require("rex_presets.attention_next").setup()
```

## Contributing presets

Put Lua 5.1 modules in `rex_presets/` and return a module table with `setup(opts)`. `setup` registers the action and its default key, accepts a key override or `false` to skip binding, and returns the module table. Call runtime Rex APIs such as `rex.call`, `rex.exec` and `rex.client.queue` inside action callbacks.
