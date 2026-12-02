local fake_rex = require("support.fake_rex")

describe("preset", function()
  local r, preset

  before_each(function()
    r = fake_rex.new()
    preset = require("rex_presets.lib.preset")
  end)

  it("binds the default key for nil", function()
    preset.bind("test", nil, "cmd+t", "test_action")
    assert.same({ { key = "cmd+t", action = "test_action" } }, r.bindings)
    assert.same({}, r.logs)
  end)

  it("binds a custom key", function()
    preset.bind("test", "ctrl+x", "cmd+t", "test_action")
    assert.same({ { key = "ctrl+x", action = "test_action" } }, r.bindings)
    assert.same({}, r.logs)
  end)

  it("skips a binding for false", function()
    preset.bind("test", false, "cmd+t", "test_action")
    assert.same({}, r.bindings)
    assert.same({}, r.logs)
  end)

  it("warns and uses the default binding for an invalid key type", function()
    preset.bind("test", 5, "cmd+t", "test_action")
    assert.same({ { key = "cmd+t", action = "test_action" } }, r.bindings)
    assert.same(
      { { level = "warn", msg = "test: key must be a string or false; using cmd+t" } },
      r.logs
    )
  end)

  it("uses the default delay for nil", function()
    assert.equal(0.15, preset.delay("test", nil))
    assert.same({}, r.logs)
  end)

  it("accepts a zero delay", function()
    assert.equal(0, preset.delay("test", 0))
    assert.same({}, r.logs)
  end)

  it("accepts a positive delay", function()
    assert.equal(0.3, preset.delay("test", 0.3))
    assert.same({}, r.logs)
  end)

  for _, value in ipairs({ -1, "x" }) do
    it("warns and uses the default delay for " .. tostring(value), function()
      assert.equal(0.15, preset.delay("test", value))
      assert.equal(1, #r.logs)
      assert.equal("warn", r.logs[1].level)
    end)
  end
end)
