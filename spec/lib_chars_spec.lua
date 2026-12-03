local chars = require("rex_presets.lib.chars")

describe("character overrides", function()
  local defaults = { a = "—", b = "–" }

  it("warns and uses the defaults when overrides are not a table", function()
    local merged, warnings = chars.merge(defaults, false)
    assert.same(defaults, merged)
    assert.same({ "chars must be a table; using defaults" }, warnings)
  end)

  it("warns with the value of a non-string key", function()
    local merged, warnings = chars.merge(defaults, { [5] = "…" })
    assert.same(defaults, merged)
    assert.same({ 'chars keys must be strings; got "5"' }, warnings)
  end)

  it("warns and preserves the default for an empty string", function()
    local merged, warnings = chars.merge(defaults, { a = "" })
    assert.same(defaults, merged)
    assert.same({ 'chars["a"] must be a non-empty string or false' }, warnings)
  end)

  it("warns and skips a value of the wrong type", function()
    local merged, warnings = chars.merge(defaults, { c = true })
    assert.same(defaults, merged)
    assert.same({ 'chars["c"] must be a non-empty string or false' }, warnings)
  end)

  it("drops keys mapped to false without warning", function()
    local merged, warnings = chars.merge(defaults, { a = false, c = false })
    assert.same({ b = "–" }, merged)
    assert.same({}, warnings)
  end)

  it("sorts the warning texts", function()
    local _, warnings = chars.merge(defaults, { z = true, a = "", [5] = "…" })
    assert.same({
      'chars keys must be strings; got "5"',
      'chars["a"] must be a non-empty string or false',
      'chars["z"] must be a non-empty string or false',
    }, warnings)
  end)
end)
