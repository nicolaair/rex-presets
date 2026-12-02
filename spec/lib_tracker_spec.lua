local tracker = require("rex_presets.lib.tracker")

describe("tracker", function()
  local st

  local function report(block_id, fields)
    local event = {
      session_id = "s1",
      block_id = block_id,
      record_id = "",
      state = "blocked",
      updated_at = "first",
      in_active_window = false,
    }
    for k, v in pairs(fields or {}) do
      event[k] = v
    end
    return tracker.on_status(st, event)
  end

  before_each(function()
    st = tracker.new("run-1", 100)
  end)

  it("creates an unseen record for a blocked pane outside the active window", function()
    assert.same({ version = 1, run_id = "run-1", heartbeat = 100, seq = 0, entries = {} }, st)
    assert.equal("b1#", tracker.key("b1"))
    assert.is_true(report("b1"))
    assert.same({
      block_id = "b1",
      record_id = "",
      session_id = "s1",
      state = "blocked",
      updated_at = "first",
      seq = 1,
      seen = false,
    }, st.entries["b1#"])
  end)

  it("makes an active done report seen only in the focus session", function()
    tracker.on_active_window(st, "s1", {})
    report("b1", { state = "done", in_active_window = true })
    report("b2", { state = "done", in_active_window = true, session_id = "s2" })
    assert.is_true(st.entries["b1#"].seen)
    assert.is_false(st.entries["b2#"].seen)
  end)

  it("keeps a report without active-window information unseen in the focus session", function()
    tracker.on_active_window(st, "s1", {})
    assert.is_true(tracker.on_status(st, {
      session_id = "s1",
      block_id = "b1",
      state = "done",
    }))
    assert.is_false(st.entries["b1#"].seen)
    assert.same({ b1 = true }, tracker.unseen_blocks(st))
  end)

  it("keeps identical reports seen and re-arms when their time or state changes", function()
    report("b1")
    tracker.on_active_window(st, "s1", { "b1" })
    assert.is_false(report("b1"))
    assert.is_true(st.entries["b1#"].seen)
    assert.equal(1, st.seq)
    assert.is_true(report("b1", { updated_at = "second" }))
    assert.equal(2, st.entries["b1#"].seq)
    assert.is_false(st.entries["b1#"].seen)
    assert.is_true(report("b1", { updated_at = "second", state = "error" }))
    assert.equal(3, st.entries["b1#"].seq)
  end)

  it("removes a tracked entry on working or idle", function()
    for _, state in ipairs({ "working", "idle" }) do
      report("b1")
      assert.is_true(report("b1", { state = state }))
      assert.is_nil(st.entries["b1#"])
      assert.is_false(report("b1", { state = state }))
    end
  end)

  it("removes specified records, closed blocks and destroyed sessions", function()
    report("b1")
    report("b1", { record_id = "job" })
    report("b1", { record_id = "other" })
    report("b2")
    report("b3", { session_id = "s2" })
    assert.is_true(tracker.on_removed(st, "b1", { "", "job" }))
    assert.is_false(tracker.on_removed(st, "b1", { "", "job" }))
    assert.is_nil(st.entries["b1#"])
    assert.is_nil(st.entries["b1#job"])
    assert.is_table(st.entries["b1#other"])
    report("b1")
    assert.is_true(tracker.on_block_closed(st, "b1"))
    assert.is_false(tracker.on_block_closed(st, "b1"))
    assert.is_nil(st.entries["b1#other"])
    assert.is_nil(st.entries["b1#"])
    assert.is_true(tracker.on_session_destroyed(st, "s1"))
    assert.is_false(tracker.on_session_destroyed(st, "s1"))
    assert.is_nil(st.entries["b2#"])
    assert.is_table(st.entries["b3#"])
  end)

  it("changes the focus session and marks only switched-to blocks seen", function()
    report("b1")
    report("b1", { record_id = "second" })
    report("b2")
    assert.is_true(tracker.on_active_window(st, "s1", { "b1" }))
    assert.is_false(tracker.on_active_window(st, "s1", { "b1" }))
    assert.is_true(st.entries["b1#"].seen)
    assert.is_true(st.entries["b1#second"].seen)
    assert.is_false(st.entries["b2#"].seen)
    assert.equal("s1", st.focus_session)
    assert.is_true(tracker.on_active_window(st, "s2", {}))
    assert.equal("s2", st.focus_session)
  end)

  it("snapshots every tracked record as seen and advances seq for each", function()
    assert.is_false(tracker.snapshot(st, {}))
    assert.is_true(tracker.snapshot(st, {
      {
        session_id = "s1",
        block_id = "b1",
        records = {
          { id = "", state = "blocked", updated_at = "first" },
          { id = "job", state = "done" },
          { id = "skip", state = "working" },
        },
      },
      { session_id = "s2", block_id = "b2", records = { { id = "job", state = "error" } } },
    }))
    assert.equal(3, st.seq)
    assert.is_nil(st.entries["b1#skip"])
    for seq, key in ipairs({ "b1#", "b1#job", "b2#job" }) do
      assert.is_true(st.entries[key].seen)
      assert.equal(seq, st.entries[key].seq)
    end
    assert.is_false(report("b1"))
  end)

  it("requires a version 1 table and a heartbeat at most 90 seconds old", function()
    assert.is_true(tracker.valid(st, 100))
    assert.is_true(tracker.valid(st, 190))
    assert.is_false(tracker.valid(st, 191))
    assert.is_false(tracker.valid({ version = 2, heartbeat = 100 }, 100))
    assert.is_false(tracker.valid({ version = 1, heartbeat = "100" }, 100))
    assert.is_false(tracker.valid("invalid", 100))
  end)

  it("keeps a block unseen if any unseen record is newer than its same-run visit", function()
    report("b1")
    report("b1", { record_id = "job" })
    report("b2")
    tracker.on_active_window(st, "s1", { "b2" })
    assert.same({ b1 = true }, tracker.unseen_blocks(st))
    assert.same({}, tracker.unseen_blocks(st, { run_id = "run-1", seen = { b1 = 2 } }))
    assert.same({}, tracker.unseen_blocks(st, { run_id = "run-1", seen = { b1 = 3 } }))
    assert.same({ b1 = true }, tracker.unseen_blocks(st, { run_id = "run-1", seen = { b1 = 1 } }))
    assert.same({ b1 = true }, tracker.unseen_blocks(st, { run_id = "prev", seen = { b1 = 3 } }))
  end)
end)
