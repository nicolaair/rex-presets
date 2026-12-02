local fake_rex = require("support.fake_rex")
local fake_server = require("support.fake_server")

local ACTION = "attention_next"

local function terminal(id, state, at)
  return {
    block_id = id,
    creator_name = "com.superlogical.terminal",
    records = { { state = state, updated_at = at } },
  }
end

describe(ACTION, function()
  local r, model, preset, statefile, dir, tracker_path, visits_path, ctx

  local function setup(opts)
    opts = opts or {}
    opts.state_dir = dir
    opts.select_delay = 0
    preset.setup(opts)
  end

  local function write_tracker(heartbeat)
    assert.is_true(statefile.write(tracker_path, {
      version = 1,
      run_id = "run",
      heartbeat = heartbeat or os.time(),
      seq = 2,
      entries = {
        ["block:blocked#"] = { block_id = "block:blocked", seen = true, seq = 1 },
        ["block:done#"] = { block_id = "block:done", seen = false, seq = 2 },
      },
    }))
  end

  before_each(function()
    r = fake_rex.new()
    preset = require("rex_presets.attention_next")
    statefile = require("rex_presets.lib.statefile")
    dir = os.tmpname()
    os.remove(dir)
    assert.equal(0, os.execute('mkdir "' .. dir .. '"'))
    tracker_path = dir .. "/" .. statefile.TRACKER
    visits_path = dir .. "/" .. statefile.VISITS
    ctx = { session_id = "session:1", block_id = "block:current" }
    model = {
      sessions = {
        {
          session_id = "session:1",
          active_window_id = "window:current",
          windows = {
            {
              window_id = "window:current",
              focused_block_id = ctx.block_id,
              blocks = {
                terminal(ctx.block_id, "idle"),
                terminal("block:error", "error", "2026-12-01"),
              },
            },
            {
              window_id = "window:done",
              blocks = { terminal("block:done", "done", "2026-12-02") },
            },
          },
        },
        {
          session_id = "session:2",
          active_window_id = "window:blocked",
          windows = {
            {
              window_id = "window:blocked",
              blocks = { terminal("block:blocked", "blocked", "2026-11-30") },
            },
          },
        },
      },
    }
    fake_server.install(r, model)
  end)

  after_each(function()
    os.remove(tracker_path .. ".tmp")
    os.remove(tracker_path)
    os.remove(visits_path .. ".tmp")
    os.remove(visits_path)
    os.remove(dir)
  end)

  it("focuses the target in its own session before queuing the window selection", function()
    setup()
    local queue = r.rex.client.queue
    r.rex.client.queue = function(action, args)
      assert.equal("block:blocked", model.sessions[2].windows[1].focused_block_id)
      queue(action, args)
    end

    assert.same(
      { session_id = "session:2", block_id = "block:blocked", unseen = false },
      r:run(ACTION, ctx)
    )
    assert.same({
      {
        action = "session.select",
        args = { session_id = "session:2", window_id = "window:blocked" },
      },
    }, r.queued)
    assert.same({}, r.execs)
    assert.is_nil(statefile.read(visits_path))
  end)

  it("visits all three targets in order and wraps without a tracker", function()
    setup()
    for _, block_id in ipairs({ "block:blocked", "block:error", "block:done", "block:blocked" }) do
      local target = r:run(ACTION, ctx)
      assert.equal(block_id, target.block_id)
      ctx = target
    end
  end)

  it("filters out done and error when configured for blocked only", function()
    setup({ states = { "blocked" } })
    local target = r:run(ACTION, ctx)
    assert.equal("block:blocked", target.block_id)
    assert.is_nil(r:run(ACTION, target))
  end)

  it("warns and uses the default ranking when configured states contain duplicates", function()
    setup({ states = { "done", "blocked", "done" } })

    assert.same({
      {
        level = "warn",
        msg = "attention_next: duplicate attention state: done; using default states",
      },
    }, r.logs)
    local blocked = r:run(ACTION, ctx)
    assert.equal("block:blocked", blocked.block_id)
    assert.equal("block:error", r:run(ACTION, blocked).block_id)
  end)

  it("skips a session whose view cannot be read", function()
    local view = r.rex.call("session.view", { session_id = "session:1" })
    r:handle("session.view", function(params)
      if params.session_id == "session:1" then
        return view
      end
      return nil, "missing view"
    end)
    setup()

    assert.equal("block:error", r:run(ACTION, ctx).block_id)
  end)

  it("reports a failed session list as an action error", function()
    r:handle("session.list", function()
      return nil, "unavailable"
    end)
    setup()

    assert.has_error(function()
      r:run(ACTION, ctx)
    end, "attention_next: session.list failed: unavailable")
  end)

  it("returns nil without focusing or queuing when no targets remain", function()
    for _, id in ipairs({ "block:blocked", "block:error", "block:done" }) do
      fake_server.set_status(model, id, {})
    end
    setup()

    assert.is_nil(r:run(ACTION, ctx))
    for _, call in ipairs(r.calls) do
      assert.not_equal("session.focus_block", call.method)
    end
    assert.same({}, r.queued)
  end)

  it("prioritizes unseen done, marks both tabs visited, then cycles to seen blocked", function()
    write_tracker()
    setup()

    local target = r:run(ACTION, ctx)

    assert.same({ session_id = "session:1", block_id = "block:done", unseen = true }, target)
    assert.same({
      version = 1,
      run_id = "run",
      seen = { ["block:done"] = 2, ["block:error"] = 2 },
    }, statefile.read(visits_path))
    local next_target = r:run(ACTION, target)
    assert.same(
      { session_id = "session:2", block_id = "block:blocked", unseen = false },
      next_target
    )
    assert.equal("block:error", r:run(ACTION, next_target).block_id)
  end)

  it("treats done as unseen when the visits file is from another tracker run", function()
    write_tracker()
    assert.is_true(statefile.write(visits_path, {
      version = 1,
      run_id = "previous",
      seen = { ["block:done"] = 2 },
    }))
    setup()

    assert.same(
      { session_id = "session:1", block_id = "block:done", unseen = true },
      r:run(ACTION, ctx)
    )
  end)

  it("treats re-armed done as unseen when its sequence is newer than the visit", function()
    write_tracker()
    assert.is_true(statefile.write(visits_path, {
      version = 1,
      run_id = "run",
      seen = { ["block:done"] = 1 },
    }))
    setup()

    assert.same(
      { session_id = "session:1", block_id = "block:done", unseen = true },
      r:run(ACTION, ctx)
    )
  end)

  it("uses the plain cycle when the heartbeat is 100 seconds old", function()
    write_tracker(os.time() - 100)
    setup()

    assert.equal("block:blocked", r:run(ACTION, ctx).block_id)
    assert.is_nil(statefile.read(visits_path))
  end)

  it("uses the plain cycle when the tracker file is corrupt", function()
    local file = assert(io.open(tracker_path, "w"))
    assert(file:write("not JSON"))
    assert(file:close())
    setup()

    assert.equal("block:blocked", r:run(ACTION, ctx).block_id)
    assert.is_nil(statefile.read(visits_path))
  end)

  it(
    "still focuses an unseen target when the state directory cannot accept a visits write",
    function()
      write_tracker()
      assert.equal(0, os.execute('mkdir "' .. visits_path .. '.tmp"'))
      setup()

      assert.same(
        { session_id = "session:1", block_id = "block:done", unseen = true },
        r:run(ACTION, ctx)
      )
      assert.equal("block:done", model.sessions[1].windows[2].focused_block_id)
      assert.equal(1, #r.queued)
      assert.is_nil(statefile.read(visits_path))
    end
  )

  it(
    "cycles without touching files when the platform supplies no default state directory",
    function()
      function statefile.dir()
        return nil
      end
      local function unexpected_io()
        error("unexpected state file access")
      end
      statefile.read = unexpected_io
      statefile.write = unexpected_io
      preset.setup({ select_delay = 0 })

      assert.same(
        { session_id = "session:2", block_id = "block:blocked", unseen = false },
        r:run(ACTION, ctx)
      )
    end
  )

  it("warns and uses the default state ranking and directory for invalid options", function()
    function statefile.dir()
      return dir
    end
    write_tracker()
    preset.setup({ states = {}, state_dir = false, select_delay = 0 })

    assert.equal("block:done", r:run(ACTION, ctx).block_id)
    assert.equal(2, #r.logs)
    for _, log in ipairs(r.logs) do
      assert.equal("warn", log.level)
    end
  end)

  it("reports a failed focus without selecting a window or saving visits", function()
    write_tracker()
    r:handle("session.focus_block", function()
      return nil, "unavailable"
    end)
    setup()

    assert.has_error(function()
      r:run(ACTION, ctx)
    end, "attention_next: session.focus_block failed: unavailable")
    assert.same({}, r.queued)
    assert.is_nil(statefile.read(visits_path))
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
      { level = "warn", msg = ACTION .. ": Windows is not supported yet" },
    }, r.logs)
  end)
end)
