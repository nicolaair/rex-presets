local call = require("rex_presets.lib.call")
local client = require("rex_presets.lib.client")

local M = {}

function M.locate(view)
  local windows = view.windows or {}
  for index, window in ipairs(windows) do
    if window.window_id == view.active_window_id then
      return {
        follower = (windows[index + 1] or {}).window_id,
        focused = window.focused_block_id,
      }
    end
  end
  return {}
end

function M.open_after_current(label, ctx, spec)
  local session_id = ctx.session_id
  local view = call.must(label, "session.view", { session_id = session_id })
  local follower = M.locate(view).follower

  -- Create unfocused and move into place first, so no client sees the new tab at the end of
  -- the list and keeps a selection by position that the move then shifts; focus it afterwards.
  local created = call.must(label, "session.new_window", {
    session_id = session_id,
    focus = false,
    window_label = spec.window_label,
    layout = rex.layout.block({
      flavor = "com.superlogical.terminal.shell",
      options = { cwd = spec.cwd, initial_input = spec.initial_input },
    }),
  })
  if follower then
    call.must(label, "session.move_window", {
      session_id = session_id,
      window_id = created.window_id,
      before_window_id = follower,
    })
  end
  call.must(label, "session.focus_window", {
    session_id = session_id,
    window_id = created.window_id,
  })
  client.show_window(session_id, created.window_id, spec.select_delay)
  return created
end

return M
