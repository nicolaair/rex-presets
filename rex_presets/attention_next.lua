local attention = require("rex_presets.lib.attention")
local call = require("rex_presets.lib.call")
local client = require("rex_presets.lib.client")
local preset = require("rex_presets.lib.preset")
local statefile = require("rex_presets.lib.statefile")
local tracker = require("rex_presets.lib.tracker")

local M = {}
local ACTION = "attention_next"

-- Jump across all sessions on this server. By default, blocked panes (questions can show a blue
-- dot on their tabs) come first, then error, then done (finished work the user has yet to see),
-- with the oldest report first in each state. attention.next_after keeps the current pane on the
-- list so repeated presses cycle through all entries.
local DEFAULT_RANK = attention.rank({ "blocked", "error", "done" })

local function save_visits(path, visits, data, targets, target, ctx)
  local ids = { target.block_id }
  local live = {}
  for _, candidate in ipairs(targets) do
    live[candidate.block_id] = true
    if candidate.session_id == ctx.session_id and candidate.active then
      ids[#ids + 1] = candidate.block_id
    end
  end
  -- The jump succeeds even if saving visits fails.
  statefile.write(path, attention.visit(visits, data, ids, live))
end

function M.setup(opts)
  if preset.unsupported(ACTION) then
    return M
  end
  if opts ~= nil and type(opts) ~= "table" then
    preset.warn(ACTION, "options must be a table; using defaults")
    opts = nil
  end
  opts = opts or {}

  local rank = DEFAULT_RANK
  if opts.states ~= nil then
    local configured_rank, err = attention.rank(opts.states)
    if configured_rank then
      rank = configured_rank
    else
      preset.warn(ACTION, err .. "; using default states")
    end
  end
  local dir = opts.state_dir
  if dir ~= nil and type(dir) ~= "string" then
    preset.warn(ACTION, "state_dir must be a string; using the default directory")
    dir = nil
  end
  dir = dir or statefile.dir()
  local delay = preset.delay(ACTION, opts.select_delay)

  rex.action({
    name = ACTION,
    title = "Go to Pane Needing Attention",
    keywords = "attention blocked question agent activity",
    run = function(ctx)
      local targets = attention.collect(ACTION, rank)

      -- Live statuses suffice for the plain cycle. A fresh tracker snapshot lets us prioritize
      -- panes whose tabs likely still show a blue dot, so the tracker stays optional.
      local data, visits, unseen, visits_path
      if dir then
        data = statefile.read(dir .. "/" .. statefile.TRACKER)
        if tracker.valid(data, os.time()) then
          visits_path = dir .. "/" .. statefile.VISITS
          visits = statefile.read(visits_path)
          unseen = tracker.unseen_blocks(data, visits)
        end
      end

      local target = attention.choose(targets, unseen, ctx.block_id)
      if not target then
        return nil
      end
      call.must(ACTION, "session.focus_block", {
        session_id = target.session_id,
        block_id = target.block_id,
      })
      client.show_window(target.session_id, target.window_id, delay)
      if unseen then
        save_visits(visits_path, visits, data, targets, target, ctx)
      end
      return {
        session_id = target.session_id,
        block_id = target.block_id,
        unseen = unseen ~= nil and unseen[target.block_id] == true,
      }
    end,
  })
  preset.bind(ACTION, opts.key, "alt+cmd+.", ACTION)
  return M
end

return M
