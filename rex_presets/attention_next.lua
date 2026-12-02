local client = require("rex_presets.lib.client")

local M = {}

-- Jump to the next pane that needs attention across all sessions on this server. Sort blocked
-- first (a blocked question shows a blue dot on its tab), then error, then done (finished work
-- not yet looked at), with the oldest report first within each state. Keep the current pane on
-- the list so repeated presses cycle through all entries instead of bouncing between the first two.
local attention_rank = { blocked = 1, error = 2, done = 3 }

local function attention_targets()
  local found = {}
  local sessions = rex.call("session.list") or {}
  for _, s in ipairs(sessions.sessions or {}) do
    local view = rex.call("session.view", { session_id = s.session_id }) or {}
    for _, w in ipairs(view.windows or {}) do
      for _, layer in ipairs(w.layers or {}) do
        for _, b in ipairs(layer.blocks or {}) do
          if b.creator_name == "com.superlogical.terminal" then
            local st = rex.call("block.method", {
              session_id = s.session_id,
              block_id = b.block_id,
              method = "program_status",
            }) or {}
            local best
            for _, r in ipairs(st.records or {}) do
              local rank = attention_rank[r.state]
              local earlier = best and rank == best.rank and r.updated_at < best.at
              if rank and (not best or rank < best.rank or earlier) then
                best = { rank = rank, at = r.updated_at or "" }
              end
            end
            if best then
              table.insert(found, {
                rank = best.rank,
                at = best.at,
                session_id = s.session_id,
                window_id = w.window_id,
                block_id = b.block_id,
              })
            end
          end
        end
      end
    end
  end
  table.sort(found, function(a, b)
    if a.rank ~= b.rank then
      return a.rank < b.rank
    end
    return a.at < b.at
  end)
  return found
end

function M.setup(opts)
  opts = opts or {}
  rex.action({
    name = "attention_next",
    title = "Go to Pane Needing Attention",
    keywords = "attention blocked question agent activity",
    run = function(ctx)
      local found = attention_targets()
      local at = 0
      for i, t in ipairs(found) do
        if t.block_id == ctx.block_id then
          at = i
          break
        end
      end
      -- Next entry after the current pane, wrapping; from a pane not on the list, the first entry.
      local target = found[at % #found + 1]
      if not target or target.block_id == ctx.block_id then
        return nil
      end
      rex.call("session.focus_block", {
        session_id = target.session_id,
        block_id = target.block_id,
      })
      client.show_window(target.session_id, target.window_id)
      return { session_id = target.session_id, block_id = target.block_id }
    end,
  })
  if opts.key ~= false then
    rex.bind(opts.key or "alt+cmd+.", "attention_next")
  end
  return M
end

return M
