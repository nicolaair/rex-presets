local M = {}

local DEFAULT_DELAY = 0.15

function M.warn(label, msg)
  rex.log("warn", label .. ": " .. msg)
end

-- setup runs on the server host and package.config names that host's path separator, so this
-- detects a Windows server even though the client may be elsewhere. A field so specs can override.
M.WINDOWS = package.config:sub(1, 1) == "\\"

function M.unsupported(label)
  if M.WINDOWS then
    M.warn(label, "Windows is not supported yet")
    return true
  end
  return false
end

function M.bind(label, key, default_key, action, args)
  if key == false then
    return
  end
  if key ~= nil and type(key) ~= "string" then
    M.warn(label, "key must be a string or false; using " .. default_key)
    key = nil
  end
  if args == nil then
    rex.bind(key or default_key, action)
  else
    rex.bind(key or default_key, action, args)
  end
end

function M.delay(label, value)
  if type(value) == "number" and value >= 0 then
    return value
  end
  if value ~= nil then
    M.warn(label, "select_delay must be a non-negative number; using " .. DEFAULT_DELAY)
  end
  return DEFAULT_DELAY
end

return M
