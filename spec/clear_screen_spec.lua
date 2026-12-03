local fake_rex = require("support.fake_rex")

describe("clear_screen", function()
  local r, clear_screen
  local action = "com.superlogical.terminal.clear"

  before_each(function()
    r = fake_rex.new()
    clear_screen = require("rex_presets.clear_screen")
  end)

  it("binds cmd+l to the built-in clear action", function()
    assert.equal(clear_screen, clear_screen.setup())
    assert.same({}, r.actions)
    assert.same({ { key = "cmd+l", action = action } }, r.bindings)
  end)

  it("binds a custom key", function()
    clear_screen.setup({ key = "ctrl+x" })
    assert.same({ { key = "ctrl+x", action = action } }, r.bindings)
  end)

  it("skips binding when the key is false", function()
    clear_screen.setup({ key = false })
    assert.same({}, r.bindings)
    assert.same({}, r.logs)
  end)

  it("warns and uses the default when options are not a table", function()
    clear_screen.setup(5)
    assert.same({ { key = "cmd+l", action = action } }, r.bindings)
    assert.same({
      { level = "warn", msg = "clear_screen: options must be a table; using defaults" },
    }, r.logs)
  end)

  it("warns and uses the default when the key is invalid", function()
    clear_screen.setup({ key = 5 })
    assert.same({ { key = "cmd+l", action = action } }, r.bindings)
    assert.same({
      { level = "warn", msg = "clear_screen: key must be a string or false; using cmd+l" },
    }, r.logs)
  end)

  it("registers nothing and warns before validating options on Windows", function()
    require("rex_presets.lib.preset").WINDOWS = true
    assert.equal(clear_screen, clear_screen.setup(5))
    assert.same({}, r.actions)
    assert.same({}, r.bindings)
    assert.same({
      { level = "warn", msg = "clear_screen: Windows is not supported yet" },
    }, r.logs)
  end)
end)
