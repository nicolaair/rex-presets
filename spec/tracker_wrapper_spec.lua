local wrapper = "bin/rex-presets-tracker"
local script = "/rex_presets/scripts/attention_tracker.lua"

local function quote(value)
  return "'" .. value:gsub("'", "'\\''") .. "'"
end

local function output(command)
  local pipe = assert(io.popen(command))
  local result = pipe:read("*a")
  pipe:close()
  return result
end

local function mkdir(path)
  assert.equal(0, os.execute("mkdir -p " .. quote(path)))
end

local function executable(path, contents)
  mkdir(path:match("^(.+)/[^/]+$"))
  local file = assert(io.open(path, "w"))
  file:write("#!/bin/sh\n", contents)
  file:close()
  assert.equal(0, os.execute("chmod +x " .. quote(path)))
end

local function stub_cli(path, marker, code)
  executable(path, "printf '%s\\n' " .. quote(marker) .. ' "$@"\nexit ' .. (code or 0) .. "\n")
end

describe("tracker wrapper", function()
  local home, root, env
  local platform = output("uname -s"):match("^[^\n]+")
  local path = "/usr/bin:/bin"

  local function invoke(opts)
    local command = { "env", "-i" }
    for key, value in pairs(env) do
      table.insert(command, quote(key .. "=" .. value))
    end
    table.insert(command, quote(opts and opts.wrapper or "./" .. wrapper))
    if opts and opts.args then
      table.insert(command, opts.args)
    end
    -- Lua 5.1 does not portably expose the exit status from io.popen:close().
    local result = output(table.concat(command, " ") .. ' 2>&1; printf "exit=%s\\n" "$?"')
    return result:match("^(.*)exit=(%d+)\n$")
  end

  local function expected(marker, expected_root, dir)
    return table.concat({
      marker,
      "do",
      "--autostart=false",
      expected_root .. script,
      "--all",
      "root=" .. expected_root,
      "state_dir=" .. dir,
      "",
    }, "\n")
  end

  local function local_cli()
    if platform == "Darwin" then
      return home
        .. "/Library/Application Support/com.superlogical.rex/RexServer/Versions/"
        .. "Current/Rex Server.app/Contents/MacOS/rex"
    end
    return home .. "/.local/bin/rex"
  end

  before_each(function()
    home = os.tmpname()
    os.remove(home)
    mkdir(home)
    home = output("readlink -f " .. quote(home)):match("^[^\n]+")
    root = output("pwd -P"):match("^[^\n]+")
    env = { HOME = home, PATH = path, REX_PRESETS_TRACKER_ONCE = "1" }
  end)

  after_each(function()
    assert.equal(0, os.execute("rm -rf " .. quote(home)))
  end)

  it("uses REX_BIN with the prescribed arguments and propagates the once exit status", function()
    env.REX_BIN = home .. "/stub tools/rex"
    stub_cli(env.REX_BIN, "explicit", 7)
    local result, code = invoke()
    assert.equal(expected("explicit", root, home .. "/.local/state/rex-presets"), result)
    assert.equal("7", code)
  end)

  it("uses XDG_STATE_HOME unless REX_PRESETS_STATE_DIR overrides it", function()
    env.REX_BIN = home .. "/stub/rex"
    stub_cli(env.REX_BIN, "explicit")
    env.XDG_STATE_HOME = home .. "/xdg"
    assert.equal(expected("explicit", root, env.XDG_STATE_HOME .. "/rex-presets"), (invoke()))
    env.REX_PRESETS_STATE_DIR = home .. "/custom dir"
    assert.equal(expected("explicit", root, env.REX_PRESETS_STATE_DIR), (invoke()))
  end)

  it("resolves a symlink to the Homebrew layout", function()
    local cellar = home .. "/Cellar/rex-presets/0.1.0"
    local share = cellar .. "/share/rex-presets"
    mkdir(share .. "/rex_presets/scripts")
    assert(io.open(share .. script, "w")):close()
    mkdir(cellar .. "/bin")
    assert.equal(0, os.execute("cp " .. quote(wrapper) .. " " .. quote(cellar .. "/" .. wrapper)))
    assert.equal(
      0,
      os.execute("ln -s " .. quote(cellar .. "/" .. wrapper) .. " " .. quote(home .. "/link"))
    )
    env.REX_BIN = home .. "/stub/rex"
    stub_cli(env.REX_BIN, "explicit")
    local result, code = invoke({ wrapper = home .. "/link" })
    assert.equal(expected("explicit", share, home .. "/.local/state/rex-presets"), result)
    assert.equal("0", code)
  end)

  it("uses the platform's CLI candidate inside HOME when rex is absent from PATH", function()
    if output("PATH=" .. path .. " command -v rex") ~= "" then
      pending("a Rex CLI is already on the system PATH")
      return
    end
    stub_cli(local_cli(), "platform")
    local result, code = invoke()
    assert.equal(expected("platform", root, home .. "/.local/state/rex-presets"), result)
    assert.equal("0", code)
  end)

  it("prefers PATH over the CLI candidate inside HOME", function()
    local path_dir = home .. "/path-bin"
    stub_cli(path_dir .. "/rex", "PATH")
    stub_cli(local_cli(), "platform")
    env.PATH = path_dir .. ":" .. path
    local result, code = invoke()
    assert.equal(expected("PATH", root, home .. "/.local/state/rex-presets"), result)
    assert.equal("0", code)
  end)

  it("fails for invalid REX_BIN even with a working Rex on PATH", function()
    local path_dir = home .. "/path-bin"
    stub_cli(path_dir .. "/rex", "fallback")
    env.PATH = path_dir .. ":" .. path

    local non_executable = home .. "/non-executable rex"
    assert(io.open(non_executable, "w")):close()
    for _, invalid in ipairs({ "missing-rex", non_executable }) do
      env.REX_BIN = invalid
      local result, code = invoke()
      assert.equal("rex-presets-tracker: REX_BIN=" .. invalid .. " is not executable\n", result)
      assert.equal("1", code)
    end
  end)

  it("uses the not-found delay for invalid REX_BIN in loop mode", function()
    local path_dir = home .. "/path-bin"
    stub_cli(path_dir .. "/rex", "fallback", 1)
    stub_cli(path_dir .. "/sleep", "sleep", 42)
    env.PATH = path_dir .. ":" .. path
    env.REX_BIN = "missing-rex"
    env.REX_PRESETS_TRACKER_ONCE = "0"
    local result, code = invoke()
    assert.equal("rex-presets-tracker: REX_BIN=missing-rex is not executable\nsleep\n60\n", result)
    assert.equal("1", code)
  end)

  it("fails immediately when it cannot find rex in once mode", function()
    if
      output("PATH=" .. path .. " command -v rex") ~= ""
      or (platform == "Linux" and os.execute("test -x /usr/local/bin/rex") == 0)
    then
      pending("a Rex CLI is already installed in a system location")
      return
    end
    local result, code = invoke()
    assert.equal("rex-presets-tracker: rex CLI not found; set REX_BIN\n", result)
    assert.equal("1", code)
  end)

  it("refuses remote sockets and accepts empty and Unix sockets", function()
    env.REX_BIN = home .. "/stub/rex"
    stub_cli(env.REX_BIN, "explicit")
    env.REX_SERVER = "ssh://host"
    local result, code = invoke()
    assert.equal("1", code)
    assert.equal(
      "rex-presets-tracker: REX_SERVER=ssh://host is not a local socket; "
        .. "run the tracker on the server's host as the server's user\n",
      result
    )
    for _, socket in ipairs({ "", "unix:///tmp/x.sock", "/tmp/x.sock" }) do
      env.REX_SERVER = socket
      result, code = invoke()
      assert.equal(expected("explicit", root, home .. "/.local/state/rex-presets"), result)
      assert.equal("0", code)
    end
  end)

  for _, phase in ipairs({ "rex", "sleep" }) do
    for signal, code in pairs({ TERM = "143", INT = "130" }) do
      it("exits with " .. code .. " and reaps " .. phase .. " on SIG" .. signal, function()
        local path_dir = home .. "/path-bin"
        local sleeper = [[
printf '%s\n' "$$" > "$HOME/child.pid"
exec /bin/sleep 3
]]
        if phase == "rex" then
          executable(path_dir .. "/rex", sleeper)
          executable(path_dir .. "/sleep", "exit 42\n")
        else
          executable(path_dir .. "/rex", "exit 7\n")
          executable(path_dir .. "/sleep", '[ "$1" = 15 ] || exit 42\n' .. sleeper)
        end
        env.PATH = path_dir .. ":" .. path
        env.REX_PRESETS_TRACKER_ONCE = "0"
        env.SIGNAL = signal
        env.WRAPPER = root .. "/" .. wrapper

        -- Launch the wrapper in the foreground so the shell does not ignore SIGINT for it.
        -- The watcher waits up to 10 s for the child: under a parallel lint run the wrapper can
        -- take over 2 s to start it, and an early signal leaves no child.pid to check.
        local launcher = home .. "/launcher"
        executable(
          launcher,
          [[
wrapper_pid=$$
(
  attempts=0
  while [ ! -s "$HOME/child.pid" ] && [ "$attempts" -lt 500 ]; do
    /bin/sleep 0.02
    attempts=$((attempts + 1))
  done
  kill -s "$SIGNAL" "$wrapper_pid"
) </dev/null >/dev/null 2>&1 &
exec "$WRAPPER"
]]
        )
        local _, status = invoke({ wrapper = launcher })
        local child = assert(io.open(home .. "/child.pid"))
        local pid = child:read("*l")
        child:close()
        assert.matches("^%d+$", pid)
        local alive = os.execute("kill -0 " .. pid .. " 2>/dev/null") == 0
        if alive then
          os.execute("kill -KILL " .. pid .. " 2>/dev/null")
        end
        assert.is_false(alive)
        assert.equal(code, status)
      end)
    end
  end

  it("rejects extra arguments instead of forwarding a host selector", function()
    env.REX_BIN = home .. "/stub/rex"
    stub_cli(env.REX_BIN, "explicit")
    local result, code = invoke({ args = "-S ssh://host" })
    assert.equal("rex-presets-tracker: this wrapper takes no arguments\n", result)
    assert.equal("1", code)
  end)

  it("rejects unsupported operating systems before looking up Rex", function()
    local path_dir = home .. "/path-bin"
    mkdir(path_dir)
    local uname = assert(io.open(path_dir .. "/uname", "w"))
    uname:write("#!/bin/sh\nprintf '%s\\n' FreeBSD\n")
    uname:close()
    assert.equal(0, os.execute("chmod +x " .. quote(path_dir .. "/uname")))
    env.PATH = path_dir .. ":" .. path
    local result, code = invoke()
    assert.equal(
      "rex-presets-tracker: unsupported on FreeBSD; alt+cmd+. works without the tracker\n",
      result
    )
    assert.equal("1", code)
  end)
end)
