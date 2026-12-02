local fake_rex = require("support.fake_rex")

local PRESETS = {
  tab_after_current = { action = "tab_new_after_current", key = "cmd+t" },
  attention_next = { action = "attention_next", key = "alt+cmd+." },
  agent_worktree = { action = "agent_worktree", key = "alt+cmd+g" },
}

for name, preset in pairs(PRESETS) do
  describe(name, function()
    local r, module

    before_each(function()
      r = fake_rex.new()
      module = require("rex_presets." .. name)
    end)

    it("registers exactly the expected action", function()
      module.setup()
      local action = r.actions[preset.action]
      assert.is_table(action)
      assert.same({ [preset.action] = action }, r.actions)
    end)

    it("registers exactly one binding with the default key", function()
      module.setup()
      assert.same({ { key = preset.key, action = preset.action } }, r.bindings)
    end)

    it("binds a custom key", function()
      module.setup({ key = "ctrl+x" })
      assert.same({ { key = "ctrl+x", action = preset.action } }, r.bindings)
    end)

    it("skips binding when the key is false", function()
      module.setup({ key = false })
      assert.same({}, r.bindings)
    end)

    it("returns the module from setup", function()
      assert.equal(module, module.setup())
    end)

    it("does not call, exec or queue during load or setup", function()
      module.setup()
      assert.same({}, r.calls)
      assert.same({}, r.execs)
      assert.same({}, r.queued)
    end)
  end)
end
