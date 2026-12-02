local call = require("rex_presets.lib.call")
local pane = require("rex_presets.lib.pane")
local preset = require("rex_presets.lib.preset")
local tabs = require("rex_presets.lib.tabs")

local M = {}
local ACTION = "tab_new_after_current"

function M.setup(opts)
  if preset.unsupported(ACTION) then
    return M
  end
  if opts ~= nil and type(opts) ~= "table" then
    preset.warn(ACTION, "options must be a table; using defaults")
    opts = nil
  end
  opts = opts or {}
  local select_delay = preset.delay(ACTION, opts.select_delay)

  rex.action({
    name = ACTION,
    title = "New Tab After Current",
    keywords = "tab window new next current cwd",
    run = function(ctx)
      local view = call.must(ACTION, "session.view", { session_id = ctx.session_id })
      local focused = tabs.locate(view).focused
      local cwd = pane.cwd(ctx.session_id, ctx.block_id or focused)
      return tabs.open_after_current(ACTION, ctx, { cwd = cwd, select_delay = select_delay })
    end,
  })
  preset.bind(ACTION, opts.key, "cmd+t", ACTION)
  return M
end

return M
