local registry = require("rex_presets.lib.registry")
local presets = require("support.presets")
local wrapper = "./bin/rex-presets"
local marker =
  "-- rex-presets: begin (managed by `rex-presets add`; edit names here or rerun the command)"
local closing = "-- rex-presets: end"
local system_path = "/usr/bin:/bin"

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

local function write(path, contents)
  local file = assert(io.open(path, "wb"))
  assert(file:write(contents))
  assert(file:close())
end

local function read(path)
  local file = assert(io.open(path, "rb"))
  local contents = file:read("*a")
  file:close()
  return contents
end

describe("rex-presets CLI", function()
  local home, config, env, root

  local function invoke(args, command)
    local argv = { "env", "-i" }
    for key, value in pairs(env) do
      argv[#argv + 1] = quote(key .. "=" .. value)
    end
    argv[#argv + 1] = quote(command or wrapper)
    for _, arg in ipairs(args) do
      argv[#argv + 1] = quote(arg)
    end
    local result = output(table.concat(argv, " ") .. ' 2>&1; printf "exit=%s\\n" "$?"')
    return result:match("^(.*)exit=(%d+)\n$")
  end

  local function edit(args, expected_code, command)
    local argv = { "--config", config, "--no-reload" }
    for _, arg in ipairs(args) do
      argv[#argv + 1] = arg
    end
    local result, code = invoke(argv, command)
    assert.equal(expected_code or "0", code, result)
    return result
  end

  local function block(names, share)
    return table.concat({
      marker,
      'package.path = "' .. (share or root) .. '/?.lua;" .. package.path',
      'require("rex_presets").setup({ "' .. table.concat(names, '", "') .. '" })',
      closing,
      "",
    }, "\n")
  end

  before_each(function()
    home = os.tmpname()
    os.remove(home)
    mkdir(home)
    home = output("readlink -f " .. quote(home)):match("^[^\n]+")
    env = { HOME = home, PATH = system_path }
    config = home .. "/nested dir/rex/init.lua"
    root = output("pwd -P"):match("^[^\n]+")
  end)

  after_each(function()
    assert.equal(0, os.execute("rm -rf " .. quote(home)))
  end)

  it(
    "creates the config and preserves insertion order while adding and deduplicating names",
    function()
      edit({ "add", "typography", "agents", "agents" })
      assert.equal(block({ "typography", "agents" }), read(config))
      edit({ "add", "clear_screen", "agents", "editing" })
      assert.equal(block({ "typography", "agents", "clear_screen", "editing" }), read(config))
    end
  )

  it("removes names and drops the last block while preserving the surrounding bytes", function()
    edit({ "add", "agents", "typography" })
    local before, after = "-- heading\r\n\n", "-- no final newline\t"
    write(config, before .. block({ "typography", "agents" }) .. after)
    edit({ "remove", "agents" })
    assert.equal(before .. block({ "typography" }) .. after, read(config))
    edit({ "remove", "typography" })
    assert.equal(before .. after, read(config))
  end)

  it("round-trips an existing config with no final newline", function()
    local contents = "-- no final newline"
    mkdir(config:match("^(.+)/"))
    write(config, contents)
    edit({ "add", "editing" })
    assert.equal(block({ "editing" }) .. contents, read(config))
    edit({ "remove", "editing" })
    assert.equal(contents, read(config))
  end)

  it("writes through a relative symlink and preserves it when the target is missing", function()
    local parent = config:match("^(.+)/")
    mkdir(parent)
    local target = parent .. "/configs/local.lua"
    assert.equal(0, os.execute("ln -s configs/local.lua " .. quote(config)))
    edit({ "add", "agents" })
    assert.equal(block({ "agents" }), read(target))
    edit({ "add", "editing" })
    assert.equal(block({ "agents", "editing" }), read(target))
    assert.equal("configs/local.lua\n", output("readlink " .. quote(config)))
  end)

  it("refuses options, repeated begin markers, and a begin marker without an end", function()
    mkdir(config:match("^(.+)/"))
    local plain = block({ "agents" })
    local options = plain:gsub('"agents"', "typography = { chars = {} }")
    local unclosed = plain:sub(1, #plain - #closing - 1)
    for _, contents in ipairs({ options, plain .. plain, unclosed }) do
      write(config, contents)
      assert.matches("edit it by hand", edit({ "add", "editing" }, "1"), 1, true)
      assert.equal(contents, read(config))
    end
  end)

  it("rejects unknown names before writing and prints valid presets and groups", function()
    edit({ "add", "agents" })
    local original = read(config)
    local result = edit({ "add", "editing", "missing" }, "1")
    assert.matches("unknown preset or group: missing", result, 1, true)
    assert.matches("agents", result, 1, true)
    assert.matches("typography", result, 1, true)
    assert.equal(original, read(config))
    os.remove(config)
    edit({ "remove", "all" }, "1")
    assert.is_nil(io.open(config, "r"))
  end)

  it("omits a reload for no-op changes and honors --no-reload", function()
    local path = home .. "/tools"
    mkdir(path)
    local stub = path .. "/rex"
    write(stub, '#!/bin/sh\nprintf "%s\\n" "$@" >> "$HOME/reload.log"\nexit 4\n')
    assert.equal(0, os.execute("chmod +x " .. quote(stub)))
    env.PATH = path .. ":" .. env.PATH
    edit({ "add", "agents" })
    local result, code = invoke({ "add", "agents", "--config", config })
    assert.equal("0", code)
    assert.matches("^Nothing changed in [^\n]+\n$", result)
    assert.is_nil(io.open(home .. "/reload.log", "r"))
    result, code = invoke({ "add", "editing", "--config", config })
    assert.equal("0", code)
    assert.matches(
      "^Enabled editing in [^\n]+\nrex%-presets: run rex config reload later\n$",
      result
    )
    assert.equal("config\nreload\n", read(home .. "/reload.log"))
    write(stub, "#!/bin/sh\nexit 0\n")
    result, code = invoke({ "remove", "editing", "--config", config })
    assert.equal("0", code)
    assert.matches("^Removed editing from [^\n]+\nReloaded the Rex config\n$", result)
  end)

  it("exits successfully with a reload hint when rex is missing", function()
    if output("PATH=" .. system_path .. " command -v rex") ~= "" then
      pending("a Rex CLI is already on the system PATH")
      return
    end
    local result, code = invoke({ "add", "agents", "--config", config })
    assert.equal("0", code)
    assert.matches(
      "^Enabled agents in [^\n]+\nrex%-presets: run rex config reload later\n$",
      result
    )
    assert.equal(block({ "agents" }), read(config))
  end)

  it("uses the XDG config directory and falls back to HOME", function()
    env.XDG_CONFIG_HOME = home .. "/xdg"
    local result, code = invoke({ "add", "editing", "--no-reload" })
    assert.equal("0", code, result)
    assert.equal(block({ "editing" }), read(env.XDG_CONFIG_HOME .. "/rex/init.lua"))
    env.XDG_CONFIG_HOME = nil
    result, code = invoke({ "add", "agents", "--no-reload" })
    assert.equal("0", code, result)
    assert.equal(block({ "agents" }), read(home .. "/.config/rex/init.lua"))
  end)

  local function homebrew_install(with_opt)
    local brew = home .. "/Homebrew with spaces"
    local cellar = brew .. "/Cellar/rex-presets/0.1.0"
    local share = cellar .. "/share/rex-presets"
    mkdir(cellar .. "/bin")
    mkdir(share .. "/rex_presets/lib")
    for source, target in pairs({
      [wrapper] = cellar .. "/bin/rex-presets",
      ["rex_presets.lua"] = share .. "/rex_presets.lua",
      ["rex_presets/lib/registry.lua"] = share .. "/rex_presets/lib/registry.lua",
    }) do
      assert.equal(0, os.execute("cp " .. quote(source) .. " " .. quote(target)))
    end
    mkdir(brew .. "/bin")
    local link = brew .. "/bin/rex-presets"
    assert.equal(
      0,
      os.execute("ln -s " .. quote(cellar .. "/bin/rex-presets") .. " " .. quote(link))
    )
    local opt = brew .. "/opt/rex-presets"
    if with_opt then
      mkdir(brew .. "/opt")
      assert.equal(0, os.execute("ln -s " .. quote(cellar) .. " " .. quote(opt)))
    end
    return link, share, opt .. "/share/rex-presets"
  end

  it("uses the keg's Lua root when the Homebrew opt path is absent", function()
    local link, share = homebrew_install(false)
    edit({ "add", "agents" }, "0", link)
    assert.equal(block({ "agents" }, share), read(config))
  end)

  it("writes the stable opt path when installed in a Homebrew keg with an opt link", function()
    local link, _, opt_share = homebrew_install(true)
    edit({ "add", "agents" }, "0", link)
    assert.equal(block({ "agents" }, opt_share), read(config))
  end)

  it("rewrites an existing Cellar path on both add and remove", function()
    local link, share, opt_share = homebrew_install(true)
    local names = { "agents", "editing" }
    mkdir(config:match("^(.+)/"))
    for _, args in ipairs({ { "add", "agents" }, { "remove", "typography" } }) do
      write(config, block(names, share))
      edit(args, "0", link)
      assert.equal(block(names, opt_share), read(config))
    end
  end)

  it("uses the repository root when run from a clone", function()
    edit({ "add", "agents" })
    assert.equal(block({ "agents" }, root), read(config))
  end)

  it("lists the same preset names and groups as Lua and keys as the shared fixture", function()
    local result, code = invoke({ "list" })
    assert.equal("0", code)
    local group_lines, preset_lines = result:match("^Groups:\n(.-)Presets:\n(.*)$")
    assert.is_string(group_lines)
    local groups = {}
    for name, members in group_lines:gmatch("  (%w+): ([^\n]+)\n") do
      assert.is_nil(groups[name])
      groups[name] = table.concat(registry.groups[name], " ")
      assert.equal(groups[name], members)
    end
    for group in pairs(registry.groups) do
      assert.is_string(groups[group])
    end

    local names = {}
    for name, bindings in preset_lines:gmatch("  ([%w_]+): ([^\n]+)\n") do
      names[#names + 1] = name
      local keys = {}
      for key in pairs(presets[name].keys) do
        keys[#keys + 1] = key
      end
      table.sort(keys)
      assert.equal(table.concat(keys, " "), bindings)
    end
    assert.same(registry.names, names)
  end)

  it("shows help without editing the config", function()
    local result, code = invoke({ "--help" })
    assert.equal("0", code)
    assert.matches("rex-presets add", result, 1, true)
    assert.matches("--no-reload", result, 1, true)
    assert.is_nil(io.open(config, "r"))
  end)
end)
