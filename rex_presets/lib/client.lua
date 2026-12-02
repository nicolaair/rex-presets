local M = { SEP = package.config:sub(1, 1) }

local logged_sleep_failure = false

-- Ask the client to show a window. The server-side focus change always works; the client's own
-- select sometimes ran before it had applied the new view and was skipped, so hold the action back
-- briefly (queued client actions start after run returns) to let the view events reach it first.
function M.show_window(session_id, window_id, delay)
  delay = delay or 0.15
  if M.SEP == "/" and delay > 0 then
    local result, err = rex.exec({ "sleep", tostring(delay) }, { timeout = delay + 2 })
    if result == nil and not logged_sleep_failure then
      logged_sleep_failure = true
      rex.log("debug", "session.select: sleep unavailable: " .. tostring(err))
    end
  end

  local queued, err =
    pcall(rex.client.queue, "session.select", { session_id = session_id, window_id = window_id })
  if not queued then
    rex.log("warn", "session.select: " .. tostring(err))
  end
  return queued
end

return M
