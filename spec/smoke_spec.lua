local fake_rex = require("support.fake_rex")
local PRESETS = require("support.presets")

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
      local bindings = {}
      for _, binding in ipairs(r.bindings) do
        assert.is_nil(bindings[binding.key], "Duplicate binding for " .. binding.key)
        assert.is_string(binding.action)
        bindings[binding.key] = binding.action
      end
      assert.same(preset.keys, bindings)
    end)

    local default_key, default_action = next(preset.keys)
    if #preset.actions == 1 and default_key and next(preset.keys, default_key) == nil then
      it("binds a custom key", function()
        module.setup({ key = "ctrl+x" })
        assert.same({ { key = "ctrl+x", action = default_action } }, r.bindings)
      end)

      it("skips binding when the key is false", function()
        module.setup({ key = false })
        assert.same({}, r.bindings)
      end)
    end

    it("registers no action or binding on Windows", function()
      local lib = require("rex_presets.lib.preset")
      local original = lib.WINDOWS
      lib.WINDOWS = true
      module.setup()
      lib.WINDOWS = original
      assert.same({}, r.actions)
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
