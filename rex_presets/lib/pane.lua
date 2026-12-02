local call = require("rex_presets.lib.call")

local M = {}

function M.file_url_path(url)
  local path = type(url) == "string" and url:match("^file://[^/]*(/.*)$")
  if not path then
    return nil
  end
  path = path:gsub("%%(%x%x)", function(hex)
    return string.char(tonumber(hex, 16))
  end)
  return (path:gsub("^/([A-Za-z]:/)", "%1"))
end

-- Inherit the directory the shell last reported, if there is one.
function M.cwd(session_id, block_id)
  if not block_id then
    return nil
  end
  local result = call.try("block.method", {
    session_id = session_id,
    block_id = block_id,
    method = "pwd",
  })
  if type(result) == "table" then
    return M.file_url_path(result.pwd)
  end
  return nil
end

return M
