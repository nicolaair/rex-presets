local M = {}

local function copy(value)
  if type(value) ~= "table" then
    return value
  end
  local result = {}
  for key, item in pairs(value) do
    result[copy(key)] = copy(item)
  end
  return result
end

function M.new()
  local r = {
    actions = {},
    bindings = {},
    logs = {},
    calls = {},
    execs = {},
    queued = {},
    prompts = {},
    handlers = {},
    timers = {},
    invoked = {},
  }
  local call_handlers = {}
  local exec_handler
  local answers = { input = {}, pick = {} }
  local json_values = {}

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

  function r:emit(event, ctx, ev)
    for _, handler in ipairs(self.handlers[event] or {}) do
      handler(ctx, ev)
    end
  end

  local function add_timer(seconds, fn, repeating)
    local timer = { seconds = seconds, fn = fn, repeating = repeating }
    function timer.cancel()
      timer.cancelled = true
    end
    table.insert(r.timers, timer)
    return timer
  end

  function r:tick()
    local scheduled = self.timers
    self.timers = {}
    for _, timer in ipairs(scheduled) do
      if not timer.cancelled then
        if timer.repeating then
          table.insert(self.timers, timer)
        end
        timer.fn()
      end
    end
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
    args = {},
    on = function(event, fn)
      r.handlers[event] = r.handlers[event] or {}
      table.insert(r.handlers[event], fn)
    end,
    after = function(seconds, fn)
      return add_timer(seconds, fn, false)
    end,
    every = function(seconds, fn)
      return add_timer(seconds, fn, true)
    end,
    stop = function(code)
      r.stopped = code
    end,
    json = {
      encode = function(value)
        table.insert(json_values, { value = copy(value) })
        return "fakejson:" .. #json_values
      end,
      decode = function(token)
        local index = type(token) == "string" and token:match("^fakejson:(%d+)$")
        local stored = json_values[tonumber(index)]
        if stored then
          return copy(stored.value)
        end
        return nil, "fake: invalid json"
      end,
    },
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
    invoke = function(name, args)
      table.insert(r.invoked, { name = name, args = args })
      return nil, r.invoke_error
    end,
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
