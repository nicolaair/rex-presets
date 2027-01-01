local fake_rex = require("support.fake_rex")

describe("tab_refresh", function()
  local r, tab_refresh, clients
  local ctx = { session_id = "session:1", client_id = "client:phone" }

  local function app(id, fields)
    local item = {
      client_id = id,
      info = { kind = "app", platform = "macos" },
      connection_state = "connected",
      session_ids = { "session:1" },
    }
    for key, value in pairs(fields or {}) do
      item[key] = value
    end
    return item
  end

  local function resized()
    for _, exec in ipairs(r.execs) do
      assert.same({ "osascript", "-l", "JavaScript", "-e" }, { unpack(exec.argv, 1, 4) })
      assert.equal(require("rex_presets.lib.window_nudge"), exec.argv[5])
      assert.same({ timeout = 5 }, exec.opts)
    end
    return #r.execs
  end

  before_each(function()
    r = fake_rex.new()
    tab_refresh = require("rex_presets.tab_refresh")
    clients = { app("client:mac") }
    r:handle("client.list", function()
      return { clients = clients }
    end)
  end)

  it("registers the action and binds the default key", function()
    assert.equal(tab_refresh, tab_refresh.setup())
    assert.is_table(r.actions.tab_refresh)
    assert.same({ { key = "alt+cmd+r", action = "tab_refresh" } }, r.bindings)
  end)

  it("resizes the window once for all Mac apps attached to the session", function()
    clients =
      { app("client:mac1"), app("client:mac2", { session_ids = { "session:2", "session:1" } }) }
    tab_refresh.setup()
    r:run("tab_refresh", ctx)
    assert.equal(1, resized())
  end)

  it("does nothing without a connected Mac app in the session", function()
    clients = {
      { client_id = "client:unnamed", connection_state = "connected" },
      app("client:cli", { info = { kind = "cli", platform = "macos" } }),
      app("client:phone", { info = { kind = "app", platform = "ios" } }),
      app("client:elsewhere", { session_ids = { "session:2" } }),
      app("client:lost", { connection_state = "disconnected" }),
    }
    tab_refresh.setup()
    r:run("tab_refresh", ctx)
    assert.equal(0, resized())
  end)

  it("prefers the session passed as an argument", function()
    clients = { app("client:mac", { session_ids = { "session:2" } }) }
    tab_refresh.setup({ key = false })
    r:run("tab_refresh", ctx)
    assert.equal(0, resized())
    r:run("tab_refresh", ctx, { session_id = "session:2" })
    assert.equal(1, resized())
    assert.same({}, r.bindings)
  end)

  it("does not start a second resize during the first", function()
    tab_refresh.setup()
    r:on_exec(function()
      r:run("tab_refresh", ctx)
      return { ok = true, code = 0, stdout = "", stderr = "", timed_out = false }
    end)
    r:run("tab_refresh", ctx)
    assert.equal(1, resized())
    r:run("tab_refresh", ctx)
    assert.equal(2, resized())
  end)

  it("reports why the window was not resized and works again after that", function()
    local result, err
    tab_refresh.setup()
    r:on_exec(function()
      return result, err
    end)
    local function fails(message)
      assert.has_error(function()
        r:run("tab_refresh", ctx)
      end, "tab_refresh: cannot resize the window: " .. message)
    end
    err = "osascript: not found"
    fails("osascript: not found")
    result, err = { ok = false, code = 1, stderr = "no access\n", timed_out = false }, nil
    fails("no access")
    result = { ok = false, stderr = "", timed_out = true }
    fails("timed out")
    assert.equal(3, resized())
  end)

  it("warns and uses the defaults when options are invalid", function()
    tab_refresh.setup(5)
    r:run("tab_refresh", ctx)
    assert.equal(1, resized())
    assert.same(
      { { level = "warn", msg = "tab_refresh: options must be a table; using defaults" } },
      r.logs
    )
  end)

  it("registers nothing on Windows", function()
    require("rex_presets.lib.preset").WINDOWS = true
    assert.equal(tab_refresh, tab_refresh.setup())
    assert.same({}, r.actions)
    assert.same({}, r.bindings)
  end)
end)
