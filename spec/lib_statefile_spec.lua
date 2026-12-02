local fake_rex = require("support.fake_rex")

describe("statefile", function()
  local statefile, dir, path

  before_each(function()
    fake_rex.new()
    statefile = require("rex_presets.lib.statefile")
    dir = os.tmpname()
    os.remove(dir)
    assert.equal(0, os.execute('mkdir "' .. dir .. '"'))
    path = dir .. "/" .. statefile.TRACKER
  end)

  after_each(function()
    os.remove(path .. ".tmp")
    os.remove(path)
    os.remove(dir)
  end)

  it("resolves the state directory from XDG_STATE_HOME or HOME", function()
    local env = { HOME = "/home/me", XDG_STATE_HOME = "/xdg/state" }
    local function getenv(name)
      return env[name]
    end

    assert.equal("/xdg/state/rex-presets", statefile.dir(getenv, "/"))
    env.HOME = nil
    assert.equal("/xdg/state/rex-presets", statefile.dir(getenv, "/"))
    env.HOME = "/home/me"
    env.XDG_STATE_HOME = ""
    assert.equal("/home/me/.local/state/rex-presets", statefile.dir(getenv, "/"))
    env.XDG_STATE_HOME = nil
    assert.equal("/home/me/.local/state/rex-presets", statefile.dir(getenv, "/"))
    env.HOME = nil
    assert.is_nil(statefile.dir(getenv, "/"))
    env.XDG_STATE_HOME = "/xdg/state"
    assert.is_nil(statefile.dir(getenv, "\\"))
    assert.equal("attention.json", statefile.TRACKER)
    assert.equal("attention-visits.json", statefile.VISITS)
  end)

  it("round-trips an atomic replacement without leaving a temporary file", function()
    assert.is_true(statefile.write(path, { version = 1, seq = 0 }))
    local value = { version = 1, entries = { ["block:1#main"] = { seen = false } } }
    assert.is_true(statefile.write(path, value))
    assert.same(value, statefile.read(path))
    assert.is_nil(io.open(path .. ".tmp"))
  end)

  it("returns an error for missing, empty and invalid files", function()
    local function check_error()
      local result, err = statefile.read(path)
      assert.is_nil(result)
      assert.is_string(err)
    end

    check_error()
    assert(io.open(path, "w")):close()
    check_error()
    local file = assert(io.open(path, "w"))
    file:write("not JSON")
    file:close()
    check_error()
    assert.is_true(statefile.write(path, "a non-table value"))
    check_error()
  end)

  it("returns errors without io", function()
    local original_io = io
    rawset(_G, "io", nil)
    local read = { pcall(statefile.read, path) }
    local written = { pcall(statefile.write, path, {}) }
    rawset(_G, "io", original_io)

    for _, result in ipairs({ read, written }) do
      assert.is_true(result[1])
      assert.is_nil(result[2])
      assert.is_string(result[3])
    end
  end)

  it("returns a rename failure and removes the failed replacement", function()
    assert.equal(0, os.execute('mkdir "' .. path .. '"'))
    local result, err = statefile.write(path, {})
    assert.is_nil(result)
    assert.is_string(err)
    assert.is_nil(io.open(path .. ".tmp"))
  end)
end)
