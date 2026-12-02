local client = require("rex_presets.lib.client")

local M = {}

-- The new tab inherits the working directory the shell last reported (pwd is a file://host/path
-- URL: drop the scheme and host, decode %XX). No report, or a path that is not a local directory,
-- means the default directory.
local function pane_cwd(session_id, block_id)
  if not block_id then
    return nil
  end
  local r = rex.call("block.method", {
    session_id = session_id,
    block_id = block_id,
    method = "pwd",
  })
  local path = r and r.pwd and r.pwd:match("^file://[^/]*(/.*)$")
  if not path then
    return nil
  end
  return (path:gsub("%%(%x%x)", function(h)
    return string.char(tonumber(h, 16))
  end))
end

function M.setup(opts)
  opts = opts or {}
  rex.action({
    name = "tab_new_after_current",
    title = "New Tab After Current",
    keywords = "tab window new next current cwd",
    run = function(ctx)
      local view = rex.call("session.view", { session_id = ctx.session_id }) or {}
      -- Moving after the active window means inserting before its follower, when one exists.
      local follower, focused
      for i, w in ipairs(view.windows or {}) do
        if w.window_id == view.active_window_id then
          follower = (view.windows[i + 1] or {}).window_id
          focused = w.focused_block_id
          break
        end
      end
      -- Create unfocused and move into place first, so no client sees the new tab at the end of
      -- the list and keeps a selection by position that the move then shifts; focus it afterwards.
      local created = rex.call("session.new_window", {
        session_id = ctx.session_id,
        focus = false,
        layout = rex.layout.block({
          flavor = "com.superlogical.terminal.shell",
          options = { cwd = pane_cwd(ctx.session_id, ctx.block_id or focused) },
        }),
      })
      if not created then
        return nil
      end
      if follower then
        rex.call("session.move_window", {
          session_id = ctx.session_id,
          window_id = created.window_id,
          before_window_id = follower,
        })
      end
      rex.call("session.focus_window", {
        session_id = ctx.session_id,
        window_id = created.window_id,
      })
      client.show_window(ctx.session_id, created.window_id)
      return created
    end,
  })
  if opts.key ~= false then
    rex.bind(opts.key or "cmd+t", "tab_new_after_current")
  end
  return M
end

return M
