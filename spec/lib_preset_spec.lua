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

  it("passes binding arguments only when provided", function()
    local calls = {}
    r.rex.bind = function(...)
      calls[#calls + 1] = { n = select("#", ...), ... }
    end

    preset.bind("test", nil, "cmd+t", "test_action", { data = "—" })
    preset.bind("test", nil, "cmd+t", "test_action", nil)

    assert.same({
      { "cmd+t", "test_action", { data = "—" }, n = 3 },
      { "cmd+t", "test_action", n = 2 },
    }, calls)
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

  describe("unsupported", function()
    local original

    before_each(function()
      original = preset.WINDOWS
    end)

    after_each(function()
      preset.WINDOWS = original
    end)

    it("returns false without logging off Windows", function()
      preset.WINDOWS = false
      assert.is_false(preset.unsupported("test"))
      assert.same({}, r.logs)
    end)

    it("warns and returns true on Windows", function()
      preset.WINDOWS = true
      assert.is_true(preset.unsupported("test"))
      assert.same({ { level = "warn", msg = "test: Windows is not supported yet" } }, r.logs)
    end)
  end)
end)
