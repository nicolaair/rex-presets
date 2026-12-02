local M = {}

local function find(items, field, id)
  for index, item in ipairs(items) do
    if item[field] == id then
      return item, index
    end
  end
end

local function find_block(session, block_id)
  if session then
    for _, window in ipairs(session.windows) do
      local block = find(window.blocks, "block_id", block_id)
      if block then
        return block, window
      end
    end
  end
end

function M.set_status(model, block_id, records)
  for _, session in ipairs(model.sessions) do
    local block = find_block(session, block_id)
    if block then
      block.records = records
      return
    end
  end
end

function M.window_ids(model, session_id)
  local session = find(model.sessions, "session_id", session_id)
  if not session then
    return nil, "not found"
  end
  local ids = {}
  for index, window in ipairs(session.windows) do
    ids[index] = window.window_id
  end
  return ids
end

function M.install(r, model)
  local next_window = 0

  local function session_for(params)
    return find(model.sessions, "session_id", params.session_id)
  end

  r:handle("session.list", function()
    local sessions = {}
    for index, session in ipairs(model.sessions) do
      sessions[index] = { session_id = session.session_id }
    end
    return { sessions = sessions }
  end)

  r:handle("session.view", function(params)
    local session = session_for(params)
    if not session then
      return nil, "not found"
    end
    local windows = {}
    for index, window in ipairs(session.windows) do
      local blocks = {}
      for block_index, block in ipairs(window.blocks) do
        blocks[block_index] = { block_id = block.block_id, creator_name = block.creator_name }
      end
      windows[index] = {
        window_id = window.window_id,
        label = window.label,
        focused_block_id = window.focused_block_id,
        layers = { { blocks = blocks } },
      }
    end
    return {
      session_id = session.session_id,
      active_window_id = session.active_window_id,
      windows = windows,
    }
  end)

  r:handle("session.new_window", function(params)
    local session = session_for(params)
    if not session then
      return nil, "not found"
    end
    next_window = next_window + 1
    local window_id = "window:new" .. next_window
    local block_id = "block:new" .. next_window
    table.insert(session.windows, {
      window_id = window_id,
      label = params.window_label,
      layout = params.layout,
      focused_block_id = block_id,
      blocks = { { block_id = block_id, creator_name = "com.superlogical.terminal" } },
    })
    if params.focus ~= false then
      session.active_window_id = window_id
    end
    return { window_id = window_id, block_ids = { block_id } }
  end)

  r:handle("session.move_window", function(params)
    local session = session_for(params)
    if not session then
      return nil, "not found"
    end
    local window, from = find(session.windows, "window_id", params.window_id)
    local before, to = find(session.windows, "window_id", params.before_window_id)
    if not window or not before then
      return nil, "not found"
    end
    if from ~= to then
      table.remove(session.windows, from)
      table.insert(session.windows, from < to and to - 1 or to, window)
    end
    return {}
  end)

  r:handle("session.focus_window", function(params)
    local session = session_for(params)
    if not session or not find(session.windows, "window_id", params.window_id) then
      return nil, "not found"
    end
    session.active_window_id = params.window_id
    return {}
  end)

  r:handle("session.focus_block", function(params)
    local session = session_for(params)
    local block, window = find_block(session, params.block_id)
    if not block then
      return nil, "not found"
    end
    session.active_window_id = window.window_id
    window.focused_block_id = block.block_id
    return {}
  end)

  r:handle("block.method", function(params)
    local block = find_block(session_for(params), params.block_id)
    if block then
      if params.method == "pwd" then
        return { pwd = block.pwd }
      end
      if params.method == "program_status" then
        return { records = block.records or {} }
      end
    end
    return nil, "not found"
  end)
end

return M
