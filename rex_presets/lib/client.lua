local M = {}

-- Ask the client to show a window. The server-side focus change always works; the client's own
-- select sometimes ran before it had applied the new view and was skipped, so hold the action back
-- briefly (queued client actions start after run returns) to let the view events reach it first.
function M.show_window(session_id, window_id)
  rex.exec({ "sleep", "0.15" })
  rex.client.queue("session.select", { session_id = session_id, window_id = window_id })
end

return M
