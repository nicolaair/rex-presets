local lfs = require("lfs")
local registry = require("rex_presets.lib.registry")
local PRESETS = require("support.presets")

local MODIFIERS =
  { cmd = "cmd", super = "cmd", win = "cmd", alt = "alt", ctrl = "ctrl", shift = "shift" }

local function trim(value)
  return value:match("^%s*(.-)%s*$")
end

local function canonical_key(binding, name)
  binding = trim(binding:lower())
  local modifiers, key = binding:match("^(.*)%+([^+]*)$")
  -- A trailing plus is itself the key, as in cmd++.
  if key == "" then
    key = "+"
    modifiers = modifiers:gsub("%+%s*$", "")
  end
  key = trim(key or binding)
  local parts = { key }
  local seen = { [key] = true }
  for part in (modifiers or ""):gmatch("[^+]+") do
    local modifier = trim(part)
    local canonical = MODIFIERS[modifier]
    if not canonical then
      error(string.format("Invalid modifier %q in default key for %s", modifier, name), 0)
    end
    if not seen[canonical] then
      seen[canonical] = true
      parts[#parts + 1] = canonical
    end
  end
  table.sort(parts)
  return table.concat(parts, "+")
end

local function non_empty_string(value)
  return type(value) == "string" and value ~= ""
end

local function assert_unique(owners, label, value, name)
  local owner = owners[value]
  assert(
    not owner,
    owner and string.format("Duplicate %s %q for %s and %s", label, value, owner, name)
  )
  owners[value] = name
end

local function heading_slug(heading)
  return heading
    :gsub("%s+#+%s*$", "")
    :gsub("%s+$", "")
    :lower()
    :gsub("%p", function(mark)
      return (mark == "-" or mark == "_") and mark or ""
    end)
    :gsub("%s", "-")
end

local function readme_presets()
  local readme = assert(io.open("README.md", "r"))
  local rows, headings = {}, {}
  local in_table = false
  for line in readme:lines() do
    local heading = line:match("^%s*#+%s+(.+)$")
    if heading then
      headings[heading_slug(heading)] = true
    end

    if in_table and line:match("^%s*|") then
      local name, anchor, key = line:match("^%s*|%s*%[`([^`]+)`%]%(#([^)]+)%)%s*|%s*([^|]-)%s*|")
      if name then
        rows[name] = { anchor = anchor, key = key }
      end
    else
      in_table = line:match("^%s*|%s*Preset%s*|%s*Default key%s*|%s*What it does%s*|%s*$") ~= nil
    end
  end
  readme:close()
  return rows, headings
end

describe("canonical_key", function()
  it("keeps a trailing plus as the key", function()
    assert.equal("++cmd", canonical_key("cmd++"))
    assert.equal("+", canonical_key("+"))
  end)

  it("trims parts, folds modifier aliases and removes repeats", function()
    assert.equal(
      "alt+cmd+ctrl+shift+t",
      canonical_key(" WIN + shift + Super + ctrl + alt + CMD + T ")
    )
    assert.equal("++cmd", canonical_key(" cmd + super + + "))
  end)

  it("reports unsupported modifiers with the preset name", function()
    for _, modifier in ipairs({ "option", "control", "opt", "meta" }) do
      assert.has_error(function()
        canonical_key(modifier .. "+t", "example")
      end, string.format("Invalid modifier %q in default key for example", modifier))
    end
  end)
end)

describe("preset registry", function()
  it("lists each fixture preset exactly once", function()
    local expected, names = {}, {}
    for name in pairs(PRESETS) do
      expected[name] = true
    end
    for _, name in ipairs(registry.names) do
      assert.is_nil(names[name], "Duplicate registry name " .. name)
      names[name] = true
    end
    assert.same(expected, names)
  end)

  it("uses distinct group names and only known preset members", function()
    for group, members in pairs(registry.groups) do
      assert.is_nil(PRESETS[group], "Group name clashes with preset " .. group)
      for _, name in ipairs(members) do
        assert.is_table(PRESETS[name], "Unknown member " .. name .. " in " .. group)
      end
    end
  end)

  it("matches the top-level preset modules", function()
    local modules = {}
    for file in lfs.dir("rex_presets") do
      local name = file:match("^(.+)%.lua$")
      if name and lfs.attributes("rex_presets/" .. file, "mode") == "file" then
        modules[name] = true
        assert(PRESETS[name], "Missing registry entry for rex_presets/" .. file)
      end
    end
    for name in pairs(PRESETS) do
      assert(modules[name], "Missing module rex_presets/" .. name .. ".lua")
    end
  end)

  it("has a spec file for each preset", function()
    for name in pairs(PRESETS) do
      local path = "spec/" .. name .. "_spec.lua"
      assert(lfs.attributes(path, "mode") == "file", "Missing preset spec " .. path)
    end
  end)

  it("lists own actions and maps at least one default key to a target", function()
    for name, preset in pairs(PRESETS) do
      local actions = preset.actions
      local action_list_error = name .. " needs an actions list of non-empty strings"
      assert(type(actions) == "table", action_list_error)
      local count, last = 0, 0
      for index, action in pairs(actions) do
        assert(type(index) == "number" and index >= 1 and index % 1 == 0, action_list_error)
        assert(non_empty_string(action), action_list_error)
        count = count + 1
        last = math.max(last, index)
      end
      assert(count == last, action_list_error)

      local keys = preset.keys
      local key_map_error = name
        .. " needs a non-empty keys map from non-empty strings to non-empty strings"
      assert(type(keys) == "table" and next(keys), key_map_error)
      for key, target in pairs(keys) do
        assert(non_empty_string(key) and non_empty_string(target), key_map_error)
      end
    end
  end)

  it("has unique action names", function()
    local owners = {}
    for name, preset in pairs(PRESETS) do
      for _, action in ipairs(preset.actions) do
        assert_unique(owners, "action name", action, name)
      end
    end
  end)

  it("has unique canonical default keys", function()
    local owners = {}
    for name, preset in pairs(PRESETS) do
      for key in pairs(preset.keys) do
        assert_unique(owners, "default key", canonical_key(key, name), name)
      end
    end
  end)

  it("binds default keys to built-in actions or the preset's own actions", function()
    for name, preset in pairs(PRESETS) do
      local actions = {}
      for _, action in ipairs(preset.actions) do
        actions[action] = true
      end
      for key, target in pairs(preset.keys) do
        local known = type(target) == "string"
          and (actions[target] or target:match("^com%.superlogical%..+$"))
        assert(known, string.format("Unknown action %s for %s in %s", tostring(target), key, name))
      end
    end
  end)

  it("lists each preset's default keys and links to its heading in the README table", function()
    local rows, headings = readme_presets()
    for name, preset in pairs(PRESETS) do
      local row = rows[name]
      assert(row, "README table needs a row with a [`" .. name .. "`](#anchor) link")
      local keys = {}
      for key in pairs(preset.keys) do
        keys[#keys + 1] = key
      end
      table.sort(keys)
      local key_cell = "`" .. table.concat(keys, "`, `") .. "`"
      assert(
        row.key == key_cell,
        "README table default keys for " .. name .. " must be " .. key_cell
      )
      assert(headings[row.anchor], "Missing README heading for " .. name .. " link #" .. row.anchor)
    end
  end)
end)
