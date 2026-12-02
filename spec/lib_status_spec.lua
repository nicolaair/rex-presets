local fake_rex = require("support.fake_rex")
local fake_server = require("support.fake_server")

describe("status", function()
  local r, status, model, records
  local terminal = "com.superlogical.terminal"

  before_each(function()
    r = fake_rex.new()
    status = require("rex_presets.lib.status")
    records = { { id = "task", state = "blocked" } }
    model = {
      sessions = {
        {
          session_id = "s1",
          active_window_id = "w1",
          windows = {
            { window_id = "w1", blocks = { { block_id = "b1", creator_name = terminal } } },
            {
              window_id = "w2",
              blocks = {
                { block_id = "b2", creator_name = terminal },
                { block_id = "other", creator_name = "other" },
              },
            },
          },
        },
        {
          session_id = "s2",
          active_window_id = "w3",
          windows = {
            { window_id = "w3", blocks = { { block_id = "b3", creator_name = terminal } } },
          },
        },
      },
    }
    fake_server.install(r, model)
    fake_server.set_status(model, "b1", records)
  end)

  it("scans all terminal blocks across sessions, including blocks with no records", function()
    assert.same({
      { session_id = "s1", window_id = "w1", block_id = "b1", active = true, records = records },
      { session_id = "s1", window_id = "w2", block_id = "b2", active = false, records = {} },
      { session_id = "s2", window_id = "w3", block_id = "b3", active = true, records = {} },
    }, status.scan("test"))
  end)

  it("skips only the session whose view fails", function()
    local original_view = r.rex.call("session.view", { session_id = "s2" })
    r:handle("session.view", function(params)
      if params.session_id == "s2" then
        return original_view
      end
      return nil, "boom"
    end)

    assert.same({
      { session_id = "s2", window_id = "w3", block_id = "b3", active = true, records = {} },
    }, status.scan("test"))
  end)

  it("skips only the block whose status call fails", function()
    r:handle("block.method", function(params)
      assert.equal("program_status", params.method)
      if params.block_id == "b1" then
        return nil, "boom"
      end
      return { records = {} }
    end)

    local result = status.scan("test")
    assert.equal(2, #result)
    assert.equal("b2", result[1].block_id)
    assert.equal("b3", result[2].block_id)
  end)

  it("reports a failed session list with the caller label", function()
    r:handle("session.list", function(params)
      assert.same({}, params)
      return nil, "boom"
    end)
    assert.has_error(function()
      status.scan("test")
    end, "test: session.list failed: boom")
  end)

  it("finds blocks across layers, including nonterminal blocks", function()
    local view = {
      windows = {
        {
          window_id = "w1",
          layers = {
            { blocks = { { block_id = "b1", creator_name = terminal } } },
            { blocks = { { block_id = "b2", creator_name = "other" }, { block_id = "b3" } } },
          },
        },
        { window_id = "w2", layers = { { blocks = { { block_id = "b4" } } } } },
      },
    }

    assert.equal("w1", status.window_of(view, "b3"))
    assert.equal("w2", status.window_of(view, "b4"))
    assert.is_nil(status.window_of(view, "missing"))
    assert.same({ "b1", "b2", "b3" }, status.blocks_in(view, "w1"))
    assert.same({}, status.blocks_in(view, "missing"))
  end)
end)
