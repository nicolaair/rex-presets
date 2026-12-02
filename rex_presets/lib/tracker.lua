local M = {
  TRACKED = { blocked = true, error = true, done = true },
  STALE_AFTER = 90,
}

function M.key(block_id, record_id)
  return block_id .. "#" .. (record_id or "")
end

function M.new(run_id, now)
  return { version = 1, run_id = run_id, heartbeat = now, seq = 0, entries = {} }
end

local function arm(st, key, status, seen)
  st.seq = st.seq + 1
  st.entries[key] = {
    block_id = status.block_id,
    record_id = status.record_id or "",
    session_id = status.session_id,
    state = status.state,
    updated_at = status.updated_at,
    seq = st.seq,
    seen = seen,
  }
end

function M.on_status(st, status)
  local key = M.key(status.block_id, status.record_id)
  local entry = st.entries[key]
  if not M.TRACKED[status.state] then
    st.entries[key] = nil
    return entry ~= nil
  end
  if entry and entry.state == status.state and entry.updated_at == status.updated_at then
    return false
  end
  local seen = status.in_active_window == true and status.session_id == st.focus_session
  arm(st, key, status, seen)
  return true
end

function M.on_removed(st, block_id, ids)
  local changed = false
  for _, id in ipairs(ids) do
    local key = M.key(block_id, id)
    if st.entries[key] then
      st.entries[key] = nil
      changed = true
    end
  end
  return changed
end

local function remove_by(st, field, id)
  local changed = false
  for key, entry in pairs(st.entries) do
    if entry[field] == id then
      st.entries[key] = nil
      changed = true
    end
  end
  return changed
end

function M.on_block_closed(st, block_id)
  return remove_by(st, "block_id", block_id)
end

function M.on_session_destroyed(st, session_id)
  return remove_by(st, "session_id", session_id)
end

function M.on_active_window(st, session_id, block_ids)
  local changed = st.focus_session ~= session_id
  st.focus_session = session_id
  local active = {}
  for _, block_id in ipairs(block_ids) do
    active[block_id] = true
  end
  for _, entry in pairs(st.entries) do
    if active[entry.block_id] and not entry.seen then
      entry.seen = true
      changed = true
    end
  end
  return changed
end

function M.snapshot(st, scan)
  local previous_seq = st.seq
  for _, block in ipairs(scan) do
    for _, record in ipairs(block.records) do
      if M.TRACKED[record.state] then
        arm(st, M.key(block.block_id, record.id), {
          session_id = block.session_id,
          block_id = block.block_id,
          record_id = record.id,
          state = record.state,
          updated_at = record.updated_at,
        }, true)
      end
    end
  end
  return st.seq ~= previous_seq
end

function M.valid(data, now)
  return type(data) == "table"
    and data.version == 1
    and type(data.heartbeat) == "number"
    and data.heartbeat >= now - M.STALE_AFTER
end

function M.unseen_blocks(data, visits)
  local blocks = {}
  if type(data.entries) ~= "table" then
    return blocks
  end

  local seen = {}
  if type(visits) == "table" and visits.run_id == data.run_id and type(visits.seen) == "table" then
    seen = visits.seen
  end
  for _, entry in pairs(data.entries) do
    if type(entry) == "table" and entry.seen == false and type(entry.block_id) == "string" then
      local visit = seen[entry.block_id]
      if type(entry.seq) == "number" and entry.seq > (type(visit) == "number" and visit or 0) then
        blocks[entry.block_id] = true
      end
    end
  end
  return blocks
end

return M
