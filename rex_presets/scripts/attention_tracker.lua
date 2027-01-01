-- A tab switch marks its panes seen and identifies the session most likely on screen. New
-- reports in that session's active tab start seen. See "Unseen first: the attention tracker"
-- in the README. A tab switch also runs the `tab_refresh` preset if the config enables it.
local root = rex.args.root
if not root then
  error("attention_tracker: pass root=<directory that holds rex_presets/>", 0)
end
package.path = root .. "/?.lua;" .. package.path

local call = require("rex_presets.lib.call")
local statefile = require("rex_presets.lib.statefile")
local status = require("rex_presets.lib.status")
local tracker = require("rex_presets.lib.tracker")

local dir = rex.args.state_dir or statefile.dir()
if not dir then
  error("attention_tracker: no state directory (HOME unset or Windows); pass state_dir=", 0)
end
rex.exec({ "mkdir", "-p", dir }, { timeout = 5 })

math.randomseed(os.time())
local run_id = os.time() .. "-" .. math.random(1, 1000000000)
local st = tracker.new(run_id, os.time())
local path = dir .. "/" .. statefile.TRACKER

local function write()
  local ok, err = statefile.write(path, st)
  if not ok then
    rex.log("warn", "attention_tracker: could not write state: " .. tostring(err))
  end
end

tracker.snapshot(st, status.scan("attention_tracker"))
write()

local pending
local function publish_if_changed(changed)
  if changed then
    if pending then
      pending:cancel()
    end
    pending = rex.after(0.2, function()
      pending = nil
      write()
    end)
  end
end

rex.on("terminal.program_status_changed", function(ctx, ev)
  local payload = ev.payload or {}
  local record = ev.record or payload.record
  if not record then
    return
  end

  local view = call.try("session.view", { session_id = ctx.session_id })
  local window_id = status.window_of(view, ctx.block_id)
  publish_if_changed(tracker.on_status(st, {
    session_id = ctx.session_id,
    block_id = ctx.block_id,
    record_id = ev.id or payload.id,
    state = record.state,
    updated_at = record.updated_at,
    in_active_window = window_id ~= nil and window_id == view.active_window_id,
  }))
end)

rex.on("terminal.program_status_removed", function(ctx, ev)
  local payload = ev.payload or {}
  publish_if_changed(tracker.on_removed(st, ctx.block_id, ev.ids or payload.ids or {}))
end)

rex.on("block_closed", function(ctx, ev)
  publish_if_changed(tracker.on_block_closed(st, ev.block_id or ctx.block_id))
end)

rex.on("session_destroyed", function(ctx)
  publish_if_changed(tracker.on_session_destroyed(st, ctx.session_id))
end)

-- Wait for the app to show the new tab, and refresh once when the user flips through several.
local REFRESH_DELAY = 0.3
local refreshes = {}
local last_refresh_error

local function refresh_tab(session_id)
  if not session_id then
    return
  end
  if refreshes[session_id] then
    refreshes[session_id]:cancel()
  end
  refreshes[session_id] = rex.after(REFRESH_DELAY, function()
    refreshes[session_id] = nil
    -- An action without a return value also yields nil, so only the message tells a failure.
    local _, err = rex.invoke("tab_refresh", { session_id = session_id })
    err = err and tostring(err)
    if err and err:find("defines no action", 1, true) then
      err = nil
    end
    if err and err ~= last_refresh_error then
      rex.log("warn", "attention_tracker: " .. err)
    end
    last_refresh_error = err
  end)
end

rex.on("active_window_changed", function(ctx, ev)
  local payload = ev.payload or {}
  local window_id = ev.window_id or payload.window_id
  local view = call.try("session.view", { session_id = ctx.session_id })
  publish_if_changed(
    tracker.on_active_window(st, ctx.session_id, status.blocks_in(view, window_id))
  )
  refresh_tab(ctx.session_id)
end)

rex.every(30, function()
  local connected, err = call.try("session.list", {})
  if not connected then
    rex.log("error", "attention_tracker: session.list failed: " .. tostring(err))
    rex.stop(1)
    return
  end
  st.heartbeat = os.time()
  write()
end)
