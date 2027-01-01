local M = {}

-- bin/rex-presets reads these two tables. Keep each entry on one line.
local presets = {
  { "tab_after_current", "cmd+t" },
  { "attention_next", "alt+cmd+." },
  { "agent_worktree", "alt+cmd+g" },
  { "clear_screen", "cmd+l" },
  { "typography", "alt+shift+-" },
  { "tab_refresh", "alt+cmd+r" },
}

local groups = {
  agents = { "tab_after_current", "attention_next", "agent_worktree" },
  editing = { "clear_screen", "typography" },
}

M.groups = groups
M.names = {}
local known = {}
for index, entry in ipairs(presets) do
  local name = entry[1]
  M.names[index] = name
  known[name] = true
end

local function include(name, selected, warnings)
  if type(name) ~= "string" then
    return false
  end
  if groups[name] then
    for _, member in ipairs(groups[name]) do
      selected[member] = true
    end
  elseif known[name] then
    selected[name] = true
  else
    warnings[#warnings + 1] = string.format("unknown preset or group %q", name)
  end
  return true
end

local function set_options(name, value, options, warnings)
  if groups[name] then
    warnings[#warnings + 1] = string.format("group %q must be listed by name", name)
  elseif not known[name] then
    warnings[#warnings + 1] = string.format("unknown preset %q", name)
  elseif type(value) == "table" or type(value) == "boolean" then
    options[name] = value
  else
    warnings[#warnings + 1] = string.format("options for %q must be a table, true, or false", name)
  end
end

function M.resolve(spec)
  if spec == nil then
    return {}, { "no presets were named" }
  end
  if type(spec) ~= "table" then
    return {}, { "preset spec must be a table" }
  end
  if next(spec) == nil then
    return {}, { "no presets were named" }
  end

  local selected, options, warnings = {}, {}, {}
  for key, value in pairs(spec) do
    if type(key) == "string" then
      set_options(key, value, options, warnings)
    elseif type(key) == "number" and key >= 1 and key % 1 == 0 then
      if not include(value, selected, warnings) then
        warnings[#warnings + 1] = string.format("preset array entry %s must be a name", key)
      end
    else
      warnings[#warnings + 1] = "preset spec keys must be positive integers or preset names"
    end
  end

  local resolved = {}
  for _, name in ipairs(M.names) do
    local opts = options[name]
    if opts ~= false and (opts ~= nil or selected[name]) then
      resolved[#resolved + 1] = { name = name, opts = type(opts) == "table" and opts or nil }
    end
  end
  table.sort(warnings)
  return resolved, warnings
end

return M
