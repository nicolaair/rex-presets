local M = {}

function M.new()
  local r = {
    actions = {},
    bindings = {},
    logs = {},
    calls = {},
    execs = {},
    queued = {},
    prompts = {},
  }
  local call_handlers = {}
  local exec_handler
  local answers = { input = {}, pick = {} }

  function r.handle(_, method, fn)
    call_handlers[method] = fn
  end

  function r.on_exec(_, fn)
    exec_handler = fn
  end

  function r.answer(_, kind, value, reason)
    table.insert(answers[kind], { value = value, reason = reason })
  end

  function r:run(name, ctx, args)
    ctx = ctx
      or {
        session_id = "session:1",
        block_id = "block:1",
        client_id = "client:1",
        origin = "key",
      }
    return self.actions[name].run(ctx, args or {})
  end

  local function call(method, params)
    table.insert(r.calls, { method = method, params = params })
    local handler = call_handlers[method]
    if handler then
      return handler(params)
    end
    return nil, "fake: no handler for " .. method
  end

  local function prompt(kind, spec)
    table.insert(r.prompts, { kind = kind, spec = spec })
    local answer = table.remove(answers[kind], 1)
    if not answer then
      return nil, "cancelled"
    end
    if answer.value == nil then
      return nil, answer.reason
    end
    return answer.value
  end

  r.rex = {
    action = function(def)
      r.actions[def.name] = def
    end,
    bind = function(key, action, args)
      table.insert(r.bindings, { key = key, action = action, args = args })
    end,
    log = function(level, msg)
      table.insert(r.logs, { level = level, msg = msg })
    end,
    call = call,
    session = setmetatable({}, {
      __index = function(_, name)
        return function(params)
          return call("session." .. name, params)
        end
      end,
    }),
    exec = setmetatable({
      start = function()
        error("fake: exec.start not supported", 0)
      end,
    }, {
      __call = function(_, argv, opts)
        table.insert(r.execs, { argv = argv, opts = opts })
        if exec_handler then
          return exec_handler(argv, opts)
        end
        return { ok = true, code = 0, stdout = "", stderr = "", timed_out = false }
      end,
    }),
    client = {
      queue = function(action, args)
        if r.no_client then
          error("no client", 0)
        end
        table.insert(r.queued, { action = action, args = args })
      end,
    },
    ui = {
      input = function(spec)
        return prompt("input", spec)
      end,
      pick = function(spec)
        return prompt("pick", spec)
      end,
    },
    layout = {
      block = function(spec)
        return { kind = "block", flavor = spec.flavor, options = spec.options }
      end,
    },
  }

  _G.rex = r.rex
  for name in pairs(package.loaded) do
    if type(name) == "string" and name:match("^rex_presets") then
      package.loaded[name] = nil
    end
  end
  return r
end

return M
