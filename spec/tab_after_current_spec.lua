local fake_rex = require("support.fake_rex")
local fake_server = require("support.fake_server")

describe("tab_new_after_current", function()
  local r, preset, session, ctx
  local action = "tab_new_after_current"

  before_each(function()
    r = fake_rex.new()
    preset = require("rex_presets.tab_after_current")
    ctx = { session_id = "session:1" }
    session = {
      session_id = ctx.session_id,
      active_window_id = "window:1",
      windows = {
        {
          window_id = "window:1",
          focused_block_id = "block:1",
          blocks = {
            { block_id = "block:1", pwd = "file:///tmp/focused" },
            { block_id = "block:2", pwd = "file:///tmp/context" },
            { block_id = "block:3" },
          },
        },
      },
    }
    fake_server.install(r, { sessions = { session } })
  end)

  it("uses the context block's pwd and returns the created window", function()
    preset.setup()
    ctx.block_id = "block:2"

    local created = r:run(action, ctx)

    assert.same({ window_id = "window:new1", block_ids = { "block:new1" } }, created)
    assert.equal("/tmp/context", session.windows[2].layout.options.cwd)
  end)

  it("uses the focused block's pwd when the context has no block", function()
    preset.setup()
    r:run(action, ctx)

    assert.equal("/tmp/focused", session.windows[2].layout.options.cwd)
  end)

  it("opens a tab without a cwd when the context block has no pwd report", function()
    preset.setup()
    ctx.block_id = "block:3"
    r:run(action, ctx)

    assert.is_nil(session.windows[2].layout.options.cwd)
  end)

  it("skips sleep when select_delay is zero", function()
    require("rex_presets.lib.client").SEP = "/"
    preset.setup({ select_delay = 0 })
    r:run(action, ctx)

    assert.same({}, r.execs)
    assert.equal(1, #r.queued)
  end)

  it("warns and binds cmd+t when the configured key is a number", function()
    preset.setup({ key = 5 })
    assert.same({ { key = "cmd+t", action = action } }, r.bindings)
    assert.same({
      { level = "warn", msg = action .. ": key must be a string or false; using cmd+t" },
    }, r.logs)
  end)

  it("warns and uses defaults when options are not a table", function()
    assert.equal(preset, preset.setup(5))
    assert.same({ { key = "cmd+t", action = action } }, r.bindings)
    assert.equal(1, #r.logs)
    assert.equal("warn", r.logs[1].level)
  end)

  it("registers nothing and warns on a Windows server", function()
    local lib = require("rex_presets.lib.preset")
    local original = lib.WINDOWS
    lib.WINDOWS = true
    assert.equal(preset, preset.setup())
    lib.WINDOWS = original
    assert.same({}, r.actions)
    assert.same({}, r.bindings)
    assert.same({
      { level = "warn", msg = action .. ": Windows is not supported yet" },
    }, r.logs)
  end)
end)
