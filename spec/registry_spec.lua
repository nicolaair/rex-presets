local lfs = require("lfs")
local PRESETS = require("support.presets")

-- Rex treats cmd, super and win as one modifier, so "super+t" clashes with "cmd+t". Parts are
-- also sorted, so a key written in another order counts as the same key.
local ALIASES = { super = "cmd", win = "cmd" }

local function canonical_key(key)
  local parts = {}
  for part in key:lower():gmatch("[^+]+") do
    parts[#parts + 1] = ALIASES[part] or part
  end
  table.sort(parts)
  return table.concat(parts, "+")
end

local function assert_unique(field, label, normalize)
  local owners = {}
  for name, preset in pairs(PRESETS) do
    for _, value in ipairs(preset[field]) do
      if normalize then
        value = normalize(value)
      end
      local owner = owners[value]
      assert(
        not owner,
        owner and string.format("Duplicate %s %q for %s and %s", label, value, owner, name)
      )
      owners[value] = name
    end
  end
end

local function readme_presets()
  local readme = assert(io.open("README.md", "r"))
  local names = {}
  local in_table = false
  for line in readme:lines() do
    if in_table then
      if not line:match("^%s*|") then
        break
      end
      local name = line:match("^%s*|%s*%[`([^`]+)`%]%(#[^)]+%)%s*|")
      if name then
        names[name] = true
      end
    elseif line:match("^%s*|%s*Preset%s*|%s*Default key%s*|%s*What it does%s*|%s*$") then
      in_table = true
    end
  end
  readme:close()
  return names
end

describe("preset registry", function()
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

  it("has unique action names", function()
    assert_unique("actions", "action name")
  end)

  it("has at least one default key per preset and no duplicate keys", function()
    for name, preset in pairs(PRESETS) do
      assert(#preset.keys > 0, "Missing default keys for " .. name)
    end
    assert_unique("keys", "default key", canonical_key)
  end)

  it("lists each preset in the README table", function()
    local documented = readme_presets()
    for name in pairs(PRESETS) do
      assert(documented[name], "Missing README table row for " .. name)
    end
  end)
end)
