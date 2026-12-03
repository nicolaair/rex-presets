local M = {}

function M.merge(defaults, overrides)
  local merged = {}
  for key, value in pairs(defaults) do
    merged[key] = value
  end

  local warnings = {}
  if overrides == nil then
    return merged, warnings
  end
  if type(overrides) ~= "table" then
    return merged, { "chars must be a table; using defaults" }
  end

  for key, value in pairs(overrides) do
    if type(key) ~= "string" then
      warnings[#warnings + 1] = string.format("chars keys must be strings; got %q", tostring(key))
    elseif value == false then
      merged[key] = nil
    elseif type(value) == "string" and value ~= "" then
      merged[key] = value
    else
      warnings[#warnings + 1] = string.format("chars[%q] must be a non-empty string or false", key)
    end
  end
  table.sort(warnings)
  return merged, warnings
end

return M
