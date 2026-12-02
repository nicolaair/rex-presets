local fake_rex = require("support.fake_rex")

describe("client.show_window", function()
  local r, client
  local selection = {
    action = "session.select",
    args = { session_id = "session:1", window_id = "window:1" },
  }

  before_each(function()
    r = fake_rex.new()
    client = require("rex_presets.lib.client")
    client.SEP = "/"
  end)

  it("waits for the default delay before queuing the selection", function()
    r:on_exec(function()
      assert.same({}, r.queued)
      return { ok = true }
    end)

    assert.is_true(client.show_window("session:1", "window:1"))
    assert.same({ { argv = { "sleep", "0.15" }, opts = { timeout = 2.15 } } }, r.execs)
    assert.same({ selection }, r.queued)
  end)

  it("queues the selection without waiting when the delay is zero", function()
    assert.is_true(client.show_window("session:1", "window:1", 0))
    assert.same({}, r.execs)
    assert.same({ selection }, r.queued)
  end)

  it("queues the selection without waiting on Windows", function()
    client.SEP = "\\"
    assert.is_true(client.show_window("session:1", "window:1"))
    assert.same({}, r.execs)
    assert.same({ selection }, r.queued)
  end)

  it("queues even without sleep and logs at debug level once per module load", function()
    r:on_exec(function()
      return nil, "not found"
    end)

    for _ = 1, 2 do
      assert.is_true(client.show_window("session:1", "window:1", 0.3))
    end
    assert.same({ selection, selection }, r.queued)
    assert.equal(1, #r.logs)
    assert.equal("debug", r.logs[1].level)
  end)

  it("returns false and logs a warning when there is no client", function()
    r.no_client = true
    assert.is_false(client.show_window("session:1", "window:1", 0))
    assert.same({}, r.queued)
    assert.equal(1, #r.logs)
    assert.equal("warn", r.logs[1].level)
  end)
end)
