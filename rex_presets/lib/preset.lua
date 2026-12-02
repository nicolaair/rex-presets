local M = {}

local DEFAULT_DELAY = 0.15

function M.warn(label, msg)
  rex.log("warn", label .. ": " .. msg)
end

function M.bind(label, key, default_key, action)
  if key == false then
    return
  end
  if key ~= nil and type(key) ~= "string" then
    M.warn(label, "key must be a string or false; using " .. default_key)
    key = nil
  end
  rex.bind(key or default_key, action)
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
