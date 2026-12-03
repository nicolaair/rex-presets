local fake_rex = require("support.fake_rex")
local PRESETS = require("support.presets")

local BUILTIN_TARGETS = {
  clear_screen = { ["cmd+l"] = "com.superlogical.terminal.clear" },
  typography = { ["alt+shift+-"] = "com.superlogical.terminal.write" },
}

for name, preset in pairs(PRESETS) do
  describe(name, function()
    local r, module

    before_each(function()
      r = fake_rex.new()
      module = require("rex_presets." .. name)
    end)

    it("registers exactly the expected actions", function()
      module.setup()
      local expected = {}
      for _, action_name in ipairs(preset.actions) do
        local action = r.actions[action_name]
        assert.is_table(action)
        expected[action_name] = action
      end
      assert.same(expected, r.actions)
    end)

    it("binds exactly the default keys to the expected actions", function()
      module.setup()
      local keys = {}
      local targets = BUILTIN_TARGETS[name] or {}
      for _, binding in ipairs(r.bindings) do
        keys[#keys + 1] = binding.key
        if targets[binding.key] then
          assert.equal(targets[binding.key], binding.action)
        else
          assert.is_table(r.actions[binding.action])
        end
      end
      local expected = { unpack(preset.keys) }
      table.sort(expected)
      table.sort(keys)
      assert.same(expected, keys)
    end)

    if #preset.actions == 1 and #preset.keys == 1 then
      it("binds a custom key", function()
        module.setup({ key = "ctrl+x" })
        assert.same({ { key = "ctrl+x", action = preset.actions[1] } }, r.bindings)
      end)

      it("skips binding when the key is false", function()
        module.setup({ key = false })
        assert.same({}, r.bindings)
      end)
    end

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
