local registry = require("rex_presets.lib.registry")

describe("preset resolver", function()
  it("expands groups and returns each preset once in registry order", function()
    local resolved, warnings = registry.resolve({
      "editing",
      "typography",
      "agents",
      "attention_next",
      "agents",
    })
    assert.same({
      { name = "tab_after_current" },
      { name = "attention_next" },
      { name = "agent_worktree" },
      { name = "clear_screen" },
      { name = "typography" },
    }, resolved)
    assert.same({}, warnings)
  end)

  it("applies explicit options and exclusions over groups and individual names", function()
    local opts = { chars = { ["alt+-"] = "–" } }
    local resolved, warnings = registry.resolve({
      "editing",
      "typography",
      "clear_screen",
      typography = opts,
      clear_screen = false,
      attention_next = true,
    })
    assert.same({ { name = "attention_next" }, { name = "typography", opts = opts } }, resolved)
    assert.equal(opts, resolved[2].opts)
    assert.same({}, warnings)
  end)

  it("warns about invalid entries while keeping valid ones", function()
    local resolved, warnings = registry.resolve({
      "missing",
      false,
      [4] = "attention_next",
      [0] = "editing",
      [false] = "agents",
      agents = true,
      typography = "wrong",
      other = false,
    })
    assert.same({ { name = "attention_next" } }, resolved)
    assert.same({
      'group "agents" must be listed by name',
      'options for "typography" must be a table, true, or false',
      "preset array entry 2 must be a name",
      "preset spec keys must be positive integers or preset names",
      "preset spec keys must be positive integers or preset names",
      'unknown preset "other"',
      'unknown preset or group "missing"',
    }, warnings)
  end)

  it("warns once for an empty, missing, or invalid spec", function()
    local function expect_warning(spec, warning)
      local resolved, warnings = registry.resolve(spec)
      assert.same({}, resolved)
      assert.same({ warning }, warnings)
    end
    expect_warning(nil, "no presets were named")
    expect_warning({}, "no presets were named")
    expect_warning(false, "preset spec must be a table")
    expect_warning("agents", "preset spec must be a table")
  end)

  it("accepts a spec that explicitly excludes a preset", function()
    local resolved, warnings = registry.resolve({ typography = false })
    assert.same({}, resolved)
    assert.same({}, warnings)
  end)
end)
