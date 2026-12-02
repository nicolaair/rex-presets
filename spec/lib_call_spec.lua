local fake_rex = require("support.fake_rex")

describe("call", function()
  local r, call

  before_each(function()
    r = fake_rex.new()
    call = require("rex_presets.lib.call")
  end)

  it("returns the result from a required call", function()
    local result = {}
    r:handle("session.view", function(params)
      assert.same({ session_id = "session:1" }, params)
      return result
    end)

    assert.equal(
      result,
      call.must("tab_new_after_current", "session.view", { session_id = "session:1" })
    )
  end)

  it("reports the exact required call error without a position prefix", function()
    r:handle("session.view", function()
      return nil, "boom"
    end)

    assert.has_error(function()
      call.must("tab_new_after_current", "session.view", {})
    end, "tab_new_after_current: session.view failed: boom")
  end)

  it("returns the optional call error", function()
    r:handle("session.view", function()
      return nil, "boom"
    end)

    local result, err = call.try("session.view", {})
    assert.is_nil(result)
    assert.equal("boom", err)
  end)
end)
