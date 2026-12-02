local call = require("rex_presets.lib.call")

local M = {}

local function scan_window(found, session_id, view, window)
  for _, layer in ipairs(window.layers or {}) do
    for _, block in ipairs(layer.blocks or {}) do
      if block.creator_name == "com.superlogical.terminal" then
        local status = call.try("block.method", {
          session_id = session_id,
          block_id = block.block_id,
          method = "program_status",
        })
        if status then
          found[#found + 1] = {
            session_id = session_id,
            window_id = window.window_id,
            active = window.window_id == view.active_window_id,
            block_id = block.block_id,
            records = status.records or {},
          }
        end
      end
    end
  end
end

function M.scan(label)
  local found = {}
  local sessions = call.must(label, "session.list", {})
  for _, session in ipairs(sessions.sessions or {}) do
    local view = call.try("session.view", { session_id = session.session_id })
    for _, window in ipairs(view and view.windows or {}) do
      scan_window(found, session.session_id, view, window)
    end
  end
  return found
end

function M.window_of(view, block_id)
  for _, window in ipairs(view and view.windows or {}) do
    for _, layer in ipairs(window.layers or {}) do
      for _, block in ipairs(layer.blocks or {}) do
        if block.block_id == block_id then
          return window.window_id
        end
      end
    end
  end
end

function M.blocks_in(view, window_id)
  local ids = {}
  for _, window in ipairs(view and view.windows or {}) do
    if window.window_id == window_id then
      for _, layer in ipairs(window.layers or {}) do
        for _, block in ipairs(layer.blocks or {}) do
          ids[#ids + 1] = block.block_id
        end
      end
      break
    end
  end
  return ids
end

return M
