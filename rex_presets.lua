local preset = require("rex_presets.lib.preset")
local registry = require("rex_presets.lib.registry")

local M = {}

function M.setup(spec)
  local resolved, warnings = registry.resolve(spec)
  for _, warning in ipairs(warnings) do
    preset.warn("Presets", warning)
  end
  for _, entry in ipairs(resolved) do
    require("rex_presets." .. entry.name).setup(entry.opts)
  end
  return M
end

return M
