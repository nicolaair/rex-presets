local fake_rex = require("support.fake_rex")
local fake_server = require("support.fake_server")

describe("tabs", function()
  local r, tabs, model, session
  local ctx = { session_id = "session:1" }

  before_each(function()
    r = fake_rex.new()
    tabs = require("rex_presets.lib.tabs")
    session = {
      session_id = ctx.session_id,
      active_window_id = "window:2",
      windows = {
        { window_id = "window:1", focused_block_id = "block:1", blocks = {} },
        { window_id = "window:2", focused_block_id = "block:2", blocks = {} },
        { window_id = "window:3", focused_block_id = "block:3", blocks = {} },
      },
    }
    model = { sessions = { session } }
    fake_server.install(r, model)
  end)

  it("locates the focused block and follower when the active window is first", function()
    session.active_window_id = "window:1"
    assert.same({ focused = "block:1", follower = "window:2" }, tabs.locate(session))
  end)

  it("locates the focused block and follower when the active window is in the middle", function()
    assert.same({ focused = "block:2", follower = "window:3" }, tabs.locate(session))
  end)

  it("locates the focused block without a follower when the active window is last", function()
    session.active_window_id = "window:3"
    assert.same({ focused = "block:3" }, tabs.locate(session))
  end)

  it("returns neither a follower nor a focused block when the active window is missing", function()
    session.active_window_id = "window:missing"
    assert.same({}, tabs.locate(session))
  end)

  it("creates an unfocused window, moves it after the active window and then focuses it", function()
    local created = tabs.open_after_current("test", ctx, {
      cwd = "/tmp/work",
      initial_input = "codex\n",
      window_label = "work",
      select_delay = 0,
    })

    assert.same({ window_id = "window:new1", block_ids = { "block:new1" } }, created)
    assert.same(
      { "window:1", "window:2", "window:new1", "window:3" },
      fake_server.window_ids(model, ctx.session_id)
    )
    assert.equal("window:new1", session.active_window_id)
    local new_window = session.windows[3]
    assert.equal("work", new_window.label)
    assert.same({
      kind = "block",
      flavor = "com.superlogical.terminal.shell",
      options = { cwd = "/tmp/work", initial_input = "codex\n" },
    }, new_window.layout)
    assert.equal(false, r.calls[2].params.focus)
    assert.same(
      { "session.view", "session.new_window", "session.move_window", "session.focus_window" },
      {
        r.calls[1].method,
        r.calls[2].method,
        r.calls[3].method,
        r.calls[4].method,
      }
    )
    assert.same({
      {
        action = "session.select",
        args = { session_id = ctx.session_id, window_id = "window:new1" },
      },
    }, r.queued)
  end)

  it("appends and focuses a window without a move when the active window is last", function()
    session.active_window_id = "window:3"
    tabs.open_after_current("test", ctx, { select_delay = 0 })

    assert.same(
      { "window:1", "window:2", "window:3", "window:new1" },
      fake_server.window_ids(model, ctx.session_id)
    )
    assert.equal("window:new1", session.active_window_id)
    assert.equal(3, #r.calls)
    assert.equal("session.focus_window", r.calls[3].method)
  end)

  it("reports a new_window failure and stops before moving, focusing or selecting", function()
    r:handle("session.new_window", function()
      return nil, "boom"
    end)

    assert.has_error(function()
      tabs.open_after_current("test", ctx, {})
    end, "test: session.new_window failed: boom")
    assert.equal(2, #r.calls)
    assert.same({}, r.execs)
    assert.same({}, r.queued)
  end)
end)
