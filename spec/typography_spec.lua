local fake_rex = require("support.fake_rex")

describe("typography", function()
  local r, typography
  local action = "com.superlogical.terminal.write"
  local default = { key = "alt+shift+-", action = action, args = { data = "—" } }

  before_each(function()
    r = fake_rex.new()
    typography = require("rex_presets.typography")
  end)

  it("binds only the em dash by default", function()
    assert.equal(typography, typography.setup())
    assert.same({}, r.actions)
    assert.same({ default }, r.bindings)
  end)

  it("merges custom keys and a replacement in sorted key order", function()
    typography.setup({ chars = { ["alt+shift+-"] = "−", ["alt+;"] = "…", ["alt+-"] = "–" } })
    assert.same({
      { key = "alt+-", action = action, args = { data = "–" } },
      { key = "alt+;", action = action, args = { data = "…" } },
      { key = "alt+shift+-", action = action, args = { data = "−" } },
    }, r.bindings)
  end)

  it("drops keys mapped to false without warning", function()
    typography.setup({ chars = { ["alt+shift+-"] = false, ["alt+-"] = false } })
    assert.same({}, r.bindings)
    assert.same({}, r.logs)
  end)

  it("warns and uses the default when options are not a table", function()
    typography.setup(5)
    assert.same({ default }, r.bindings)
    assert.same({
      { level = "warn", msg = "typography: options must be a table; using defaults" },
    }, r.logs)
  end)

  it("warns and uses the default when chars is not a table", function()
    typography.setup({ chars = false })
    assert.same({ default }, r.bindings)
    assert.same({
      { level = "warn", msg = "typography: chars must be a table; using defaults" },
    }, r.logs)
  end)

  it("warns for each invalid entry and binds the remaining characters", function()
    typography.setup({
      chars = { ["alt+shift+-"] = "", ["alt+x"] = true, [5] = "…", ["alt+;"] = "…" },
    })
    assert.same(
      { { key = "alt+;", action = action, args = { data = "…" } }, default },
      r.bindings
    )
    assert.equal(3, #r.logs)
    for _, log in ipairs(r.logs) do
      assert.equal("warn", log.level)
      assert.matches("^typography: ", log.msg)
    end
  end)

  it("registers nothing and warns before validating options on Windows", function()
    require("rex_presets.lib.preset").WINDOWS = true
    assert.equal(typography, typography.setup(5))
    assert.same({}, r.actions)
    assert.same({}, r.bindings)
    assert.same({
      { level = "warn", msg = "typography: Windows is not supported yet" },
    }, r.logs)
  end)
end)

describe("character overrides", function()
  it("merges into a fresh table without modifying either input", function()
    local chars = require("rex_presets.lib.chars")
    local defaults = { a = "—", b = "–", c = "…" }
    local overrides = { a = "−", b = false, d = "«" }
    local merged, warnings = chars.merge(defaults, overrides)
    assert.same({ a = "−", c = "…", d = "«" }, merged)
    assert.same({}, warnings)
    assert.same({ a = "—", b = "–", c = "…" }, defaults)
    assert.same({ a = "−", b = false, d = "«" }, overrides)
  end)
end)
