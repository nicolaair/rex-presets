local attention = require("rex_presets.lib.attention")

local default_rank = attention.rank({ "blocked", "error", "done" })

describe("attention.rank", function()
  it("maps the five valid states to their configured positions", function()
    assert.same(
      { idle = 1, working = 2, done = 3, blocked = 4, error = 5 },
      attention.rank({ "idle", "working", "done", "blocked", "error" })
    )
  end)

  it("rejects empty lists, unknown or duplicate states and non-lists", function()
    for _, states in ipairs({
      {},
      { "unknown" },
      { false },
      "blocked",
      { blocked = true },
      {
        [1] = "blocked",
        [3] = "done",
      },
    }) do
      local rank, msg = attention.rank(states)
      assert.is_nil(rank)
      assert.is_string(msg)
    end

    local rank, msg = attention.rank({ "done", "blocked", "done" })
    assert.is_nil(rank)
    assert.equal("duplicate attention state: done", msg)
  end)
end)

describe("attention.best", function()
  it("picks the oldest record of the highest ranked state", function()
    assert.same(
      { rank = 1, at = "2026-12-01", state = "blocked", msg = "question" },
      attention.best({
        { state = "done", updated_at = "2026-11-30" },
        { state = "blocked", updated_at = "2026-12-02" },
        { state = "blocked", updated_at = "2026-12-01", msg = "question" },
      }, default_rank)
    )
  end)

  it("ignores idle and working with the default ranking", function()
    assert.is_nil(attention.best({ { state = "idle" }, { state = "working" } }, default_rank))
  end)

  it("sorts a missing updated_at before a timestamp of the same rank", function()
    assert.same(
      { rank = 2, at = "", state = "error" },
      attention.best({
        { state = "error", updated_at = "2026-12-02" },
        { state = "error" },
      }, default_rank)
    )
  end)
end)

describe("attention target order", function()
  local oldest = { block_id = "oldest", rank = 1, at = "2026-12-01" }
  local newer = { block_id = "newer", rank = 1, at = "2026-12-02" }
  local done = { block_id = "done", rank = 3, at = "2026-11-30" }
  local targets = { oldest, newer, done }

  it("sorts in place by rank, timestamp and block id", function()
    local tied = { block_id = "other", rank = 1, at = newer.at }
    local list = { done, tied, newer, oldest }

    attention.sort(list)

    assert.same({ oldest, newer, tied, done }, list)
  end)

  it("advances from the first, middle or last entry and starts at the first when absent", function()
    assert.equal(newer, attention.next_after(targets, "oldest"))
    assert.equal(done, attention.next_after(targets, "newer"))
    assert.equal(oldest, attention.next_after(targets, "done"))
    assert.equal(oldest, attention.next_after(targets, "absent"))
  end)

  it("has no next entry for an empty list or a list containing only the current pane", function()
    assert.is_nil(attention.next_after({}, "oldest"))
    assert.is_nil(attention.next_after({ oldest }, "oldest"))
    assert.equal(oldest, attention.next_after({ oldest }, "absent"))
  end)

  it("uses the next entry when there is no tracker or all targets are seen", function()
    assert.equal(newer, attention.choose(targets, nil, "oldest"))
    assert.equal(newer, attention.choose(targets, {}, "oldest"))
  end)

  it("chooses unseen done ahead of seen blocked", function()
    assert.equal(done, attention.choose(targets, { done = true }, "absent"))
  end)

  it("chooses the highest ranked unseen pane and then the oldest of equal rank", function()
    assert.equal(newer, attention.choose(targets, { newer = true, done = true }, "absent"))
    assert.equal(oldest, attention.choose(targets, { newer = true, oldest = true }, "absent"))
  end)

  it("skips the current pane even when it is marked unseen", function()
    assert.equal(done, attention.choose(targets, { oldest = true, done = true }, "oldest"))
  end)
end)

describe("attention.visit", function()
  local data = { run_id = "run", seq = 5 }

  it(
    "preserves live visits in the same run, updates the visited blocks and prunes dead blocks",
    function()
      local visits = { version = 1, run_id = "run", seen = { kept = 2, target = 3, gone = 4 } }
      local updated = attention.visit(visits, data, { "target", "active" }, {
        kept = true,
        target = true,
        active = true,
      })

      assert.same(
        { version = 1, run_id = "run", seen = { kept = 2, target = 5, active = 5 } },
        updated
      )
      assert.same({ kept = 2, target = 3, gone = 4 }, visits.seen)
    end
  )

  it("discards visits from a previous run", function()
    local visits = { run_id = "previous", seen = { kept = 20 } }

    assert.same(
      { version = 1, run_id = "run", seen = { target = 5 } },
      attention.visit(visits, data, { "target" }, { kept = true, target = true })
    )
  end)
end)
