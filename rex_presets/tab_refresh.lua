local call = require("rex_presets.lib.call")
local client = require("rex_presets.lib.client")
local nudge = require("rex_presets.lib.window_nudge")
local preset = require("rex_presets.lib.preset")

local M = {}
local ACTION = "tab_refresh"

function M.setup(opts)
  if preset.unsupported(ACTION) then
    return M
  end
  if opts ~= nil and type(opts) ~= "table" then
    preset.warn(ACTION, "options must be a table; using defaults")
    opts = nil
  end
  opts = opts or {}
  local running = false

  rex.action({
    name = ACTION,
    title = "Refresh Tab in Rex for Mac",
    keywords = "tab refresh redraw stale screen",
    args = { session_id = "string?" },
    run = function(ctx, args)
      -- The tracker runs outside any session and names the one whose tab changed.
      local session_id = args and args.session_id or ctx.session_id
      local list = call.must(ACTION, "client.list", {})
      -- Two overlapping resizes would leave the window one point taller.
      if running or #client.mac_apps(list, session_id) == 0 then
        return
      end
      running = true
      local result, err = rex.exec(
        { "osascript", "-l", "JavaScript", "-e", nudge },
        { timeout = 5 }
      )
      running = false
      if result == nil or not result.ok then
        local reason = err or (result and result.timed_out and "timed out")
        reason = reason or (result and result.stderr) or "unknown error"
        error(ACTION .. ": cannot resize the window: " .. tostring(reason):gsub("%s+$", ""), 0)
      end
    end,
  })
  preset.bind(ACTION, opts.key, "alt+cmd+r", ACTION)
  return M
end

return M
