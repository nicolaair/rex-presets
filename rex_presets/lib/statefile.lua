local M = {
  TRACKER = "attention.json",
  VISITS = "attention-visits.json",
}

function M.dir(getenv, sep)
  sep = sep or package.config:sub(1, 1)
  if sep == "\\" then
    return nil
  end

  getenv = getenv or os.getenv
  local xdg = getenv("XDG_STATE_HOME")
  if xdg and xdg ~= "" then
    return xdg .. "/rex-presets"
  end
  local home = getenv("HOME")
  if home and home ~= "" then
    return home .. "/.local/state/rex-presets"
  end
end

local function try(fn, ...)
  local ok, value, err = pcall(fn, ...)
  if not ok then
    return nil, tostring(value)
  end
  return value, err
end

function M.read(path)
  if not io then
    return nil, "io is unavailable"
  end

  return try(function()
    local file, err = io.open(path, "r")
    if not file then
      return nil, err
    end
    local content, read_err = try(file.read, file, "*a")
    file:close()
    if not content or content == "" then
      return nil, read_err or "empty state file"
    end
    local value, decode_err = rex.json.decode(content)
    if type(value) ~= "table" then
      return nil, decode_err or "state file does not contain a table"
    end
    return value
  end)
end

function M.write(path, tbl)
  if not io then
    return nil, "io is unavailable"
  end

  return try(function()
    local content, encode_err = rex.json.encode(tbl)
    if type(content) ~= "string" then
      return nil, encode_err or "could not encode state"
    end

    local temp_path = path .. ".tmp"
    local file, err = io.open(temp_path, "w")
    if not file then
      return nil, err
    end
    local written, write_err = try(file.write, file, content)
    local closed, close_err = try(file.close, file)
    if written and closed then
      local renamed, rename_err = try(os.rename, temp_path, path)
      if renamed then
        return true
      end
      err = rename_err
    else
      err = write_err or close_err
    end
    os.remove(temp_path)
    return nil, err
  end)
end

return M
