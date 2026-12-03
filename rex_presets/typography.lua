local chars = require("rex_presets.lib.chars")
local preset = require("rex_presets.lib.preset")

local M = {}
local LABEL = "typography"
local ACTION = "com.superlogical.terminal.write"
local DEFAULTS = { ["alt+shift+-"] = "—" }

function M.setup(opts)
  if preset.unsupported(LABEL) then
    return M
  end
  if opts ~= nil and type(opts) ~= "table" then
    preset.warn(LABEL, "options must be a table; using defaults")
    opts = nil
  end
  opts = opts or {}

  local merged, warnings = chars.merge(DEFAULTS, opts.chars)
  for _, warning in ipairs(warnings) do
    preset.warn(LABEL, warning)
  end

  local keys = {}
  for key in pairs(merged) do
    keys[#keys + 1] = key
  end
  table.sort(keys)
  for _, key in ipairs(keys) do
    preset.bind(LABEL, nil, key, ACTION, { data = merged[key] })
  end
  return M
end

return M
