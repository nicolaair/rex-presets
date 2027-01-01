local fake_rex = require("support.fake_rex")
local fake_server = require("support.fake_server")

describe("attention tracker script", function()
  local r, model, dir, path, statefile, old_package_path
  local script = "rex_presets/scripts/attention_tracker.lua"
  local changed = "terminal.program_status_changed"
  local ctx = { session_id = "s1", block_id = "b2" }

  local function read_state()
    local data, err = statefile.read(path)
    assert.is_nil(err)
    assert.is_table(data)
    return data
  end

  local function emit_status(event)
    r:emit(changed, ctx, event or { id = "job", record = { state = "blocked" } })
  end

  before_each(function()
    old_package_path = package.path
    r = fake_rex.new()
    statefile = require("rex_presets.lib.statefile")
    dir = os.tmpname()
    os.remove(dir)
    assert.equal(0, os.execute('mkdir "' .. dir .. '"'))
    path = dir .. "/" .. statefile.TRACKER
    r.rex.args = { root = ".", state_dir = dir }
    local terminal = "com.superlogical.terminal"
    model = {
      sessions = {
        {
          session_id = "s1",
          active_window_id = "w1",
          windows = {
            { window_id = "w1", blocks = { { block_id = "b1", creator_name = terminal } } },
            { window_id = "w2", blocks = { { block_id = "b2", creator_name = terminal } } },
          },
        },
      },
    }
    fake_server.install(r, model)
  end)

  after_each(function()
    package.path = old_package_path
    os.remove(path .. ".tmp")
    os.remove(path)
    os.remove(dir)
  end)

  it("creates the state directory and publishes a seen startup snapshot", function()
    fake_server.set_status(model, "b1", { { id = "", state = "done" } })
    fake_server.set_status(model, "b2", { { id = "job", state = "blocked" } })
    dofile(script)

    assert.same({ { argv = { "mkdir", "-p", dir }, opts = { timeout = 5 } } }, r.execs)
    local data = read_state()
    assert.equal(1, data.version)
    assert.matches("^%d+%-%d+$", data.run_id)
    assert.equal(2, data.seq)
    assert.is_true(data.entries["b1#"].seen)
    assert.is_true(data.entries["b2#job"].seen)
  end)

  it("debounces top-level and payload status events for a background tab", function()
    dofile(script)
    emit_status()
    emit_status({ payload = { id = "second", record = { state = "blocked" } } })
    emit_status({ payload = {} })

    assert.same({}, read_state().entries)
    local active_writes = 0
    for _, timer in ipairs(r.timers) do
      if timer.seconds == 0.2 and not timer.cancelled then
        active_writes = active_writes + 1
      end
    end
    assert.equal(1, active_writes)
    r:tick()
    local entries = read_state().entries
    assert.is_false(entries["b2#job"].seen)
    assert.is_false(entries["b2#second"].seen)
  end)

  it("marks an entry seen when its window is activated", function()
    dofile(script)
    emit_status()
    r:tick()
    model.sessions[1].active_window_id = "w2"
    r:emit("active_window_changed", ctx, { payload = { window_id = "w2" } })
    r:tick()

    local data = read_state()
    assert.equal("s1", data.focus_session)
    assert.is_true(data.entries["b2#job"].seen)
    emit_status({ id = "fresh", record = { state = "done" } })
    r:tick()
    assert.is_true(read_state().entries["b2#fresh"].seen)
  end)

  it("refreshes each session once after a run of tab switches", function()
    dofile(script)
    r:emit("active_window_changed", ctx, { window_id = "w2" })
    r:emit("active_window_changed", ctx, { window_id = "w1" })
    r:emit("active_window_changed", { session_id = "s2" }, { window_id = "w9" })
    assert.same({}, r.invoked)
    r:tick()
    assert.same({
      { name = "tab_refresh", args = { session_id = "s1" } },
      { name = "tab_refresh", args = { session_id = "s2" } },
    }, r.invoked)
    r:tick()
    assert.equal(2, #r.invoked)
  end)

  it("stays silent without the tab_refresh preset and logs a repeated failure once", function()
    dofile(script)
    local function switch_tab()
      r:emit("active_window_changed", ctx, { window_id = "w2" })
      r:tick()
    end
    r.invoke_error = 'the configuration file defines no action "tab_refresh"'
    switch_tab()
    assert.same({}, r.logs)
    r.invoke_error = "tab_refresh: cannot resize the window: busy"
    switch_tab()
    switch_tab()
    assert.same({
      {
        level = "warn",
        msg = "attention_tracker: tab_refresh: cannot resize the window: busy",
      },
    }, r.logs)
  end)

  it("uses empty window information when a view fails", function()
    dofile(script)
    r:handle("session.view", function()
      return nil, "view failed"
    end)
    r:emit("active_window_changed", ctx, { window_id = "w2" })
    emit_status()
    r:tick()

    local data = read_state()
    assert.equal("s1", data.focus_session)
    assert.is_false(data.entries["b2#job"].seen)
  end)

  it("removes entries on record removal, block close and session destruction", function()
    dofile(script)
    emit_status()
    r:emit("terminal.program_status_removed", ctx, { payload = { ids = { "job" } } })
    r:tick()
    assert.same({}, read_state().entries)

    emit_status()
    r:emit("block_closed", { session_id = "s1", block_id = "b1" }, { block_id = "b2" })
    r:tick()
    assert.same({}, read_state().entries)

    emit_status()
    r:emit("session_destroyed", { session_id = "s1" }, {})
    r:tick()
    assert.same({}, read_state().entries)
  end)

  it("refreshes the heartbeat only while the connection responds", function()
    local clock = stub(os, "time").returns(100)
    local ok, err = pcall(function()
      dofile(script)
      assert.equal(100, read_state().heartbeat)
      assert.equal(30, r.timers[1].seconds)
      clock.returns(130)
      r:tick()
      assert.equal(130, read_state().heartbeat)
      r:handle("session.list", function()
        return nil, "disconnected"
      end)
      clock.returns(160)
      r:tick()
      assert.equal(1, r.stopped)
      assert.equal("error", r.logs[1].level)
      assert.equal(130, read_state().heartbeat)
    end)
    clock:revert()
    assert(ok, err)
  end)

  it("warns and continues when it cannot write to the state directory", function()
    r.rex.args.state_dir = dir .. "/missing"
    dofile(script)
    assert.equal("warn", r.logs[1].level)
    assert.is_nil(r.stopped)
  end)

  it("requires a root argument", function()
    r.rex.args.root = nil
    assert.has_error(function()
      dofile(script)
    end, "attention_tracker: pass root=<directory that holds rex_presets/>")
  end)

  it("requires a state directory on a server with no default path", function()
    r.rex.args.state_dir = nil
    local default_dir = stub(statefile, "dir").returns(nil)
    local ok, err = pcall(dofile, script)
    default_dir:revert()
    assert.is_false(ok)
    assert.equal(
      "attention_tracker: no state directory (HOME unset or Windows); pass state_dir=",
      err
    )
  end)
end)
