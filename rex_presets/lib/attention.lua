local status = require("rex_presets.lib.status")

local M = {}

local valid_states = { blocked = true, error = true, done = true, working = true, idle = true }

function M.rank(states)
  if type(states) ~= "table" then
    return nil, "states must be a list"
  end

  local length = #states
  local count = 0
  for index in pairs(states) do
    if type(index) ~= "number" or index < 1 or index > length or index % 1 ~= 0 then
      return nil, "states must be a list"
    end
    count = count + 1
  end
  if count ~= length then
    return nil, "states must be a list"
  end
  if length == 0 then
    return nil, "states must not be empty"
  end

  local rank = {}
  for position, state in ipairs(states) do
    if type(state) ~= "string" then
      return nil, "states must contain state names"
    end
    if not valid_states[state] then
      return nil, "unknown attention state: " .. state
    end
    if rank[state] then
      return nil, "duplicate attention state: " .. state
    end
    rank[state] = position
  end
  return rank
end

function M.best(records, rank)
  local best
  for _, record in ipairs(records) do
    local priority = rank[record.state]
    if priority then
      local at = record.updated_at or ""
      if not best or priority < best.rank or (priority == best.rank and at < best.at) then
        best = { rank = priority, at = at, state = record.state, msg = record.msg }
      end
    end
  end
  return best
end

function M.sort(list)
  table.sort(list, function(a, b)
    if a.rank ~= b.rank then
      return a.rank < b.rank
    end
    if a.at ~= b.at then
      return a.at < b.at
    end
    return a.block_id < b.block_id
  end)
end

function M.next_after(list, block_id)
  -- Keep the current pane on the list so repeated presses cycle through all entries instead of
  -- bouncing between the first two. Wrap after it or start at the first entry if it is absent.
  for index, target in ipairs(list) do
    if target.block_id == block_id then
      if #list == 1 then
        return nil
      end
      return list[index + 1] or list[1]
    end
  end
  return list[1]
end

function M.collect(label, rank)
  local list = {}
  for _, block in ipairs(status.scan(label)) do
    local target = M.best(block.records, rank)
    if target then
      target.session_id = block.session_id
      target.window_id = block.window_id
      target.active = block.active
      target.block_id = block.block_id
      list[#list + 1] = target
    end
  end
  M.sort(list)
  return list
end

function M.choose(targets, unseen, current_block)
  if unseen then
    for _, target in ipairs(targets) do
      if target.block_id ~= current_block and unseen[target.block_id] then
        return target
      end
    end
  end
  return M.next_after(targets, current_block)
end

function M.visit(visits, data, block_ids, live)
  local seen = {}
  if type(visits) == "table" and visits.run_id == data.run_id and type(visits.seen) == "table" then
    for block_id, seq in pairs(visits.seen) do
      if live[block_id] then
        seen[block_id] = seq
      end
    end
  end
  for _, block_id in ipairs(block_ids) do
    if live[block_id] then
      seen[block_id] = data.seq
    end
  end
  return { version = 1, run_id = data.run_id, seen = seen }
end

return M
