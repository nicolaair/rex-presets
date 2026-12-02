local call = require("rex_presets.lib.call")
local pane = require("rex_presets.lib.pane")
local preset = require("rex_presets.lib.preset")
local tabs = require("rex_presets.lib.tabs")
local worktree = require("rex_presets.lib.worktree")

local M = {}
local ACTION = "agent_worktree"
local DEFAULT_KEY = "alt+cmd+g"
-- Locate, branch validation, and three probes can take 5 * 5 s before add.
-- Capping add at 15 s reduces the sum from 50 s to 40 s against Rex's 30 s limit.
local MAX_TIMEOUT = 15
local DEFAULT_TIMEOUT = MAX_TIMEOUT
local DEFAULT_AGENTS = {
  { id = "claude", title = "Claude Code", command = "claude" },
  { id = "codex", title = "Codex", command = "codex" },
  { id = "shell", title = "Shell" },
}

local function nonempty_string(value)
  return type(value) == "string" and value ~= ""
end

local function string_option(name, value, default)
  if nonempty_string(value) then
    return value
  end
  if value ~= nil then
    preset.warn(ACTION, name .. " must be a non-empty string; using the default")
  end
  return default
end

local function git_timeout(value)
  if type(value) == "number" and value > 0 and value <= MAX_TIMEOUT then
    return value
  end
  if value ~= nil then
    preset.warn(
      ACTION,
      ("git_timeout must be positive and at most %d seconds; using %d"):format(
        MAX_TIMEOUT,
        DEFAULT_TIMEOUT
      )
    )
  end
  return DEFAULT_TIMEOUT
end

local function valid_agents(agents)
  if type(agents) ~= "table" or #agents == 0 then
    return false
  end
  local ids = {}
  local count = 0
  for index, agent in pairs(agents) do
    if type(index) ~= "number" or index < 1 or index > #agents or index % 1 ~= 0 then
      return false
    end
    if
      type(agent) ~= "table"
      or not nonempty_string(agent.id)
      or not nonempty_string(agent.title)
      or (agent.command ~= nil and type(agent.command) ~= "string")
      or ids[agent.id]
    then
      return false
    end
    ids[agent.id] = true
    count = count + 1
  end
  return count == #agents
end

local function agent_option(agents)
  if valid_agents(agents) then
    return agents
  end
  if agents ~= nil then
    preset.warn(ACTION, "agents must be a non-empty list with unique IDs; using defaults")
  end
  return DEFAULT_AGENTS
end

local function fail(message)
  error(ACTION .. ": " .. message, 0)
end

local function prompt_answer(value, reason)
  if value == nil and reason ~= "cancelled" then
    fail("prompt failed: " .. tostring(reason))
  end
  return value
end

local function find_agent(agents, id)
  local ids = {}
  for index, agent in ipairs(agents) do
    if agent.id == id then
      return agent
    end
    ids[index] = agent.id
  end
  fail("unknown agent: " .. id .. " (available: " .. table.concat(ids, ", ") .. ")")
end

local function choose_agent(agents, branch)
  if #agents == 1 then
    return agents[1]
  end
  local items = {}
  for index, agent in ipairs(agents) do
    local command = nonempty_string(agent.command) and agent.command
    items[index] = {
      id = agent.id,
      title = agent.title,
      subtitle = command or "No command",
      icon = command and "code" or "terminal",
    }
  end
  local id = prompt_answer(rex.ui.pick({ title = "Agent for " .. branch, items = items }))
  if id ~= nil then
    return find_agent(agents, id)
  end
end

local function window_label(branch)
  local limit = 128
  -- If the first excluded byte continues a UTF-8 character, exclude its lead byte too.
  local next_byte = branch:byte(limit + 1)
  while next_byte and next_byte >= 128 and next_byte < 192 do
    limit = limit - 1
    next_byte = branch:byte(limit + 1)
  end
  return branch:sub(1, limit)
end

local function run(ctx, args, opts)
  args = args or {}
  local block_id = ctx.block_id
  if not block_id then
    local view = call.must(ACTION, "session.view", { session_id = ctx.session_id })
    block_id = tabs.locate(view).focused
  end
  local cwd = pane.cwd(ctx.session_id, block_id)
  if not cwd then
    fail("the current pane has not reported its directory")
  end

  local info, locate_error = worktree.locate(opts.git, cwd)
  if not info then
    fail(locate_error)
  end

  local needs_prompt = args.branch == nil or (args.agent == nil and #opts.agents > 1)
  if needs_prompt and type(rex.ui) ~= "table" then
    fail("this Rex has no prompts (rex.ui); pass branch= and agent= or update Rex")
  end
  local agent = args.agent ~= nil and find_agent(opts.agents, args.agent)

  -- Rex prompts can only suspend the action when called outside pcall.
  local branch = args.branch
    or prompt_answer(rex.ui.input({
      title = "Agent worktree: branch",
      placeholder = "feature/name",
      confirm = "Create or Open Worktree",
    }))
  if branch == nil then
    return nil
  end
  branch = worktree.trim(branch)
  if branch == "" then
    return nil
  end
  local valid, branch_error = worktree.check_branch(opts.git, cwd, branch)
  if not valid then
    fail(branch_error)
  end

  agent = agent or choose_agent(opts.agents, branch)
  if not agent then
    return nil
  end
  local result, ensure_error = worktree.ensure(opts.git, info, branch, opts.path, opts.git_timeout)
  if not result then
    fail(ensure_error)
  end

  local window = tabs.open_after_current(ACTION, ctx, {
    cwd = result.path,
    window_label = window_label(branch),
    initial_input = nonempty_string(agent.command) and (agent.command .. "\r") or nil,
    select_delay = opts.select_delay,
  })
  return {
    path = result.path,
    branch = result.branch,
    created = result.created,
    agent = agent.id,
    window_id = window.window_id,
  }
end

function M.setup(opts)
  if preset.unsupported(ACTION) then
    return M
  end
  if opts ~= nil and type(opts) ~= "table" then
    preset.warn(ACTION, "options must be a table; using defaults")
    opts = nil
  end
  opts = opts or {}
  local settings = {
    select_delay = preset.delay(ACTION, opts.select_delay),
    git = string_option("git", opts.git, "git"),
    path = string_option("path", opts.path, worktree.DEFAULT_TEMPLATE),
    git_timeout = git_timeout(opts.git_timeout),
    agents = agent_option(opts.agents),
  }

  rex.action({
    name = ACTION,
    title = "New Agent in Git Worktree…",
    keywords = "agent worktree git branch claude codex",
    args = { branch = "string?", agent = "string?" },
    run = function(ctx, args)
      return run(ctx, args, settings)
    end,
  })
  preset.bind(ACTION, opts.key, DEFAULT_KEY, ACTION)
  return M
end

return M
