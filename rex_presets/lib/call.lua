local M = {}

function M.try(method, params)
  return rex.call(method, params)
end

function M.must(label, method, params)
  local result, err = M.try(method, params)
  if result == nil then
    error(label .. ": " .. method .. " failed: " .. tostring(err), 0)
  end
  return result
end

return M
