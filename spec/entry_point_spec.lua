local fake_rex = require("support.fake_rex")
local presets = require("rex_presets")
local registry = require("rex_presets.lib.registry")

local function action_names(actions)
  local names = {}
  for name in pairs(actions) do
    names[#names + 1] = name
  end
  table.sort(names)
  return names
end

describe("rex_presets.setup", function()
  it("returns the module and matches individual setup calls in registry order", function()
    local individual = fake_rex.new()
    for _, name in ipairs(registry.names) do
      require("rex_presets." .. name).setup()
    end

    local combined = fake_rex.new()
    assert.equal(presets, presets.setup(registry.names))
    assert.same(action_names(individual.actions), action_names(combined.actions))
    assert.same(individual.bindings, combined.bindings)
    assert.same({}, combined.logs)
  end)

  it("respects exclusions and forwards preset options", function()
    local runtime = fake_rex.new()
    presets.setup({ "agents", tab_after_current = false, attention_next = { key = "ctrl+x" } })
    assert.same({ "agent_worktree", "attention_next" }, action_names(runtime.actions))
    assert.same({
      { key = "ctrl+x", action = "attention_next" },
      { key = "alt+cmd+g", action = "agent_worktree" },
    }, runtime.bindings)
  end)

  it("logs an unknown name and continues setting up valid presets", function()
    local runtime = fake_rex.new()
    assert.equal(presets, presets.setup({ "missing", "clear_screen" }))
    assert.same(
      { { level = "warn", msg = 'Presets: unknown preset or group "missing"' } },
      runtime.logs
    )
    assert.same({
      { key = "cmd+l", action = "com.superlogical.terminal.clear" },
    }, runtime.bindings)
  end)
end)
