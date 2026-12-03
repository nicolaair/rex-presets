local preset = require("rex_presets.lib.preset")

local M = {}
local LABEL = "clear_screen"
local ACTION = "com.superlogical.terminal.clear"

function M.setup(opts)
  if preset.unsupported(LABEL) then
    return M
  end
  if opts ~= nil and type(opts) ~= "table" then
    preset.warn(LABEL, "options must be a table; using defaults")
    opts = nil
  end
  opts = opts or {}
  preset.bind(LABEL, opts.key, "cmd+l", ACTION)
  return M
end

return M
