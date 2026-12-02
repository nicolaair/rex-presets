local fake_rex = require("support.fake_rex")
local fake_server = require("support.fake_server")

local ACTION = "agent_worktree"

local function success(stdout)
  return { ok = true, code = 0, stdout = stdout or "", stderr = "", timed_out = false }
end

local function failure(stderr, code)
  return { ok = false, code = code or 1, stdout = "", stderr = stderr or "", timed_out = false }
end

describe(ACTION, function()
  local r, preset, session, model, ctx, git

  local function setup(opts)
    opts = opts or {}
    if opts.select_delay == nil then
      opts.select_delay = 0
    end
    preset.setup(opts)
  end

  local function assert_no_window()
    assert.same({ "window:1", "window:2" }, fake_server.window_ids(model, ctx.session_id))
    for _, call in ipairs(r.calls) do
      assert.not_equal("session.new_window", call.method)
    end
  end

  before_each(function()
    r = fake_rex.new()
    preset = require("rex_presets.agent_worktree")
    ctx = { session_id = "session:1", block_id = "block:2" }
    session = {
      session_id = ctx.session_id,
      active_window_id = "window:1",
      windows = {
        {
          window_id = "window:1",
          focused_block_id = "block:1",
          blocks = {
            { block_id = "block:1", pwd = "file:///tmp/app/focused" },
            { block_id = "block:2", pwd = "file:///tmp/app/sub" },
            { block_id = "block:3" },
          },
        },
        { window_id = "window:2", blocks = {} },
      },
    }
    model = { sessions = { session } }
    fake_server.install(r, model)
    git = {
      ["rev-parse"] = success("/tmp/app\n/tmp/app/.git\n"),
      list = success("worktree /tmp/app\nbranch refs/heads/main\n"),
      ["show-ref"] = failure(),
      ["for-each-ref"] = success(),
      add = success(),
    }
    r:on_exec(function(argv)
      if argv[1] == "sleep" then
        return success()
      end
      local command = argv[2] == "worktree" and argv[3] or argv[2]
      local reply = git[command]
      if not reply and command == "check-ref-format" then
        -- Git prints the accepted name so the caller can detect shorthand expansions.
        return success(argv[4] .. "\n")
      end
      return assert(reply, "unexpected command: " .. tostring(command))
    end)
  end)

  it("registers the action title, keywords and optional string arguments", function()
    setup()

    local action = r.actions[ACTION]
    assert.equal("New Agent in Git Worktree…", action.title)
    assert.equal("agent worktree git branch claude codex", action.keywords)
    assert.same({ branch = "string?", agent = "string?" }, action.args)
  end)

  it("prompts for both arguments when called with nil and types the chosen command", function()
    setup()
    r:answer("input", "  feat/x  ")
    r:answer("pick", "codex")

    local result = r.actions[ACTION].run(ctx, nil)

    local path = "/tmp/app.worktrees/feat-x"
    assert.same({
      path = path,
      branch = "feat/x",
      created = true,
      agent = "codex",
      window_id = "window:new1",
    }, result)
    assert.same({
      {
        kind = "input",
        spec = {
          title = "Agent worktree: branch",
          placeholder = "feature/name",
          confirm = "Create or Open Worktree",
        },
      },
      {
        kind = "pick",
        spec = {
          title = "Agent for feat/x",
          items = {
            { id = "claude", title = "Claude Code", subtitle = "claude", icon = "code" },
            { id = "codex", title = "Codex", subtitle = "codex", icon = "code" },
            { id = "shell", title = "Shell", subtitle = "No command", icon = "terminal" },
          },
        },
      },
    }, r.prompts)
    assert.equal(6, #r.execs)
    assert.same(
      { "git", "rev-parse", "--path-format=absolute", "--show-toplevel", "--git-common-dir" },
      r.execs[1].argv
    )
    assert.same({ cwd = "/tmp/app/sub", timeout = 5 }, r.execs[1].opts)
    assert.same({
      argv = { "git", "check-ref-format", "--branch", "feat/x" },
      opts = { cwd = "/tmp/app/sub", timeout = 5 },
    }, r.execs[2])
    assert.same({
      argv = { "git", "worktree", "add", "-b", "feat/x", path },
      opts = { cwd = "/tmp/app", timeout = 15 },
    }, r.execs[6])
    assert.same(
      { "window:1", "window:new1", "window:2" },
      fake_server.window_ids(model, ctx.session_id)
    )
    local window = session.windows[2]
    assert.equal(window.window_id, session.active_window_id)
    assert.equal("feat/x", window.label)
    assert.same({ cwd = path, initial_input = "codex\r" }, window.layout.options)
  end)

  it("reuses a locked worktree without adding one", function()
    setup()
    git.list = success([[worktree /srv/checkout/x
HEAD 012345
branch refs/heads/feat/x
locked on removable storage

]])

    local result = r:run(ACTION, ctx, { branch = "feat/x", agent = "codex" })

    assert.equal("/srv/checkout/x", result.path)
    assert.is_false(result.created)
    assert.equal(result.path, session.windows[2].layout.options.cwd)
    assert.equal(3, #r.execs)
    assert.same({ "git", "worktree", "list", "--porcelain" }, r.execs[3].argv)
  end)

  it("reports a prunable worktree without opening a window or adding a worktree", function()
    setup()
    git.list = success([[worktree /srv/checkout/x
HEAD 012345
branch refs/heads/feat/x
prunable gitdir file points to non-existent location

]])

    assert.has_error(function()
      r:run(ACTION, ctx, { branch = "feat/x", agent = "shell" })
    end, "agent_worktree: worktree for feat/x is missing on disk; run git worktree prune")
    assert.equal(3, #r.execs)
    assert_no_window()
  end)

  it("uses explicit arguments without prompts, even if rex.ui is absent", function()
    setup()
    r.rex.ui = nil

    local result = r:run(ACTION, ctx, { branch = "feat/x", agent = "claude" })

    assert.equal("claude", result.agent)
    assert.same({}, r.prompts)
  end)

  it("does not write or open a window if the branch prompt is cancelled", function()
    setup()
    r:answer("input", nil, "cancelled")

    assert.is_nil(r:run(ACTION, ctx))
    assert.equal(1, #r.prompts)
    assert.equal(1, #r.execs)
    assert.equal("rev-parse", r.execs[1].argv[2])
    assert_no_window()
  end)

  it("does not write or open a window if the agent pick is cancelled", function()
    setup()
    r:answer("input", "feat/x")
    r:answer("pick", nil, "cancelled")

    assert.is_nil(r:run(ACTION, ctx))
    assert.equal("pick", r.prompts[2].kind)
    assert.equal(2, #r.execs)
    assert.equal("check-ref-format", r.execs[2].argv[2])
    assert_no_window()
  end)

  it("returns nil for a whitespace-only branch", function()
    setup()
    r:answer("input", " \t ")

    assert.is_nil(r:run(ACTION, ctx))
    assert.equal(1, #r.execs)
    assert.equal(1, #r.prompts)
    assert_no_window()
  end)

  it("raises an invalid branch error before asking for the agent", function()
    setup()
    git["check-ref-format"] = failure("fatal: 'bad name' is not a valid branch name\n", 128)
    r:answer("input", "bad name")

    assert.has_error(function()
      r:run(ACTION, ctx)
    end, "agent_worktree: invalid branch name: bad name")
    assert.equal(1, #r.prompts)
    assert.equal(2, #r.execs)
    assert_no_window()
  end)

  local refusal = "fatal: detected dubious ownership in repository at '/tmp/app'"
  for _, case in ipairs({
    {
      name = "a directory outside a Git worktree",
      stderr = "fatal: not a git repository (or any of the parent directories): .git\n",
      message = "/tmp/app/sub is not inside a git work tree",
    },
    { name = "Git's ownership refusal", stderr = refusal .. "\n", message = refusal },
    { name = "a silent rev-parse failure", stderr = "", message = "git rev-parse failed" },
  }) do
    it("reports " .. case.name .. " before prompting", function()
      setup()
      git["rev-parse"] = failure(case.stderr, 128)

      assert.has_error(function()
        r:run(ACTION, ctx)
      end, "agent_worktree: " .. case.message)
      assert.same({}, r.prompts)
      assert.equal(1, #r.execs)
      assert_no_window()
    end)
  end

  it("raises when the pane has not reported its directory", function()
    setup()
    ctx.block_id = "block:3"

    assert.has_error(function()
      r:run(ACTION, ctx)
    end, "agent_worktree: the current pane has not reported its directory")
    assert.same({}, r.execs)
    assert.same({}, r.prompts)
    assert_no_window()
  end)

  it("raises if prompts are needed but rex.ui is absent", function()
    setup()
    r.rex.ui = nil

    assert.has_error(function()
      r:run(ACTION, ctx)
    end, "agent_worktree: this Rex has no prompts (rex.ui); pass branch= and agent= or update Rex")
    assert.equal(1, #r.execs)
    assert_no_window()
  end)

  it("requires rex.ui with an explicit branch and several agents", function()
    setup()
    r.rex.ui = nil

    assert.has_error(function()
      r:run(ACTION, ctx, { branch = "x" })
    end, "agent_worktree: this Rex has no prompts (rex.ui); pass branch= and agent= or update Rex")
    assert.same({}, r.prompts)
    assert.equal(1, #r.execs)
    assert_no_window()
  end)

  it("uses the only agent without rex.ui when given an explicit branch", function()
    setup({ agents = { { id = "custom", title = "Custom" } } })
    r.rex.ui = nil

    local result = r:run(ACTION, ctx, { branch = "x" })

    assert.equal("x", result.branch)
    assert.equal("custom", result.agent)
    assert.same({}, r.prompts)
  end)

  it("reports an unsupported branch prompt", function()
    setup()
    r:answer("input", nil, "unsupported")

    assert.has_error(function()
      r:run(ACTION, ctx)
    end, "agent_worktree: prompt failed: unsupported")
    assert.equal(1, #r.execs)
    assert_no_window()
  end)

  it("reports a failed agent pick", function()
    setup()
    r:answer("pick", nil, "timeout")

    assert.has_error(function()
      r:run(ACTION, ctx, { branch = "feat/x" })
    end, "agent_worktree: prompt failed: timeout")
    assert.equal(2, #r.execs)
    assert_no_window()
  end)

  it("skips the pick for a single configured agent", function()
    setup({ agents = { { id = "custom", title = "Custom", command = "custom --flag" } } })
    r:answer("input", "feat/x")

    local result = r:run(ACTION, ctx)

    assert.equal("custom", result.agent)
    assert.equal("custom --flag\r", session.windows[2].layout.options.initial_input)
    assert.equal(1, #r.prompts)
    assert.equal("input", r.prompts[1].kind)
  end)

  it("does not type anything for the Shell agent", function()
    setup()

    r:run(ACTION, ctx, { branch = "feat/x", agent = "shell" })

    assert.is_nil(session.windows[2].layout.options.initial_input)
  end)

  it("treats an empty command like the Shell agent in the picker and the new tab", function()
    setup({
      agents = {
        { id = "empty", title = "Empty", command = "" },
        { id = "shell", title = "Shell" },
      },
    })
    r:answer("pick", "empty")

    local result = r:run(ACTION, ctx, { branch = "x" })

    assert.equal("empty", result.agent)
    assert.same({
      { id = "empty", title = "Empty", subtitle = "No command", icon = "terminal" },
      { id = "shell", title = "Shell", subtitle = "No command", icon = "terminal" },
    }, r.prompts[1].spec.items)
    assert.is_nil(session.windows[2].layout.options.initial_input)
    assert.same({}, r.logs)
  end)

  it("lists configured IDs for an unknown explicit agent before prompting for a branch", function()
    setup()
    r:answer("input", "feat/x")

    assert.has_error(function()
      r:run(ACTION, ctx, { agent = "other" })
    end, "agent_worktree: unknown agent: other (available: claude, codex, shell)")
    assert.same({}, r.prompts)
    assert.equal(1, #r.execs)
    assert_no_window()
  end)

  it("trims a 200-character branch to 128 characters only in the window label", function()
    setup()
    local branch = string.rep("a", 200)

    local result = r:run(ACTION, ctx, { branch = branch, agent = "shell" })

    assert.equal(branch, result.branch)
    assert.equal(branch:sub(1, 128), session.windows[2].label)
  end)

  for _, case in ipairs({
    { name = "an incomplete lead byte", prefix = string.rep("a", 127), suffix = "é" },
    { name = "trailing continuation bytes", prefix = string.rep("a", 125), suffix = "🚀" },
    {
      name = "a complete character at byte 128",
      prefix = string.rep("a", 126) .. "é",
      suffix = "x",
    },
  }) do
    it("keeps the window label valid UTF-8 with " .. case.name, function()
      setup()
      local branch = case.prefix .. case.suffix

      local result = r:run(ACTION, ctx, { branch = branch, agent = "shell" })

      assert.equal(branch, result.branch)
      assert.equal(case.prefix, session.windows[2].label)
    end)
  end

  local custom = { id = "custom", title = "Custom" }
  local other = { id = "other", title = "Other" }
  for _, case in ipairs({
    { name = "a non-table list", agents = false },
    { name = "an empty list", agents = {} },
    { name = "a list with a named key", agents = { custom, other = other } },
    { name = "a list with a hole", agents = { custom, nil, other } },
    { name = "a non-table agent", agents = { false } },
    { name = "a missing ID", agents = { { title = "Custom" } } },
    { name = "a missing title", agents = { { id = "custom" } } },
    {
      name = "a non-string command",
      agents = { { id = "custom", title = "Custom", command = false } },
    },
    { name = "duplicate IDs", agents = { custom, { id = "custom", title = "Duplicate" } } },
  }) do
    it("warns and uses the default agents for " .. case.name, function()
      setup({ agents = case.agents })
      r:answer("pick", "codex")

      local result = r:run(ACTION, ctx, { branch = "feat/x" })

      assert.equal("codex", result.agent)
      assert.same({
        { id = "claude", title = "Claude Code", subtitle = "claude", icon = "code" },
        { id = "codex", title = "Codex", subtitle = "codex", icon = "code" },
        { id = "shell", title = "Shell", subtitle = "No command", icon = "terminal" },
      }, r.prompts[1].spec.items)
      assert.equal(1, #r.logs)
      assert.equal("warn", r.logs[1].level)
      assert.matches("agents", r.logs[1].msg)
    end)
  end

  it("uses the focused pane and forwards the configured Git options", function()
    ctx.block_id = nil
    setup({ git = "/custom/git", path = "{root}/{branch}", git_timeout = 15 })

    local result = r:run(ACTION, ctx, { branch = "feat/x", agent = "shell" })

    assert.equal("/tmp/app/feat-x", result.path)
    assert.equal("/tmp/app/focused", r.execs[1].opts.cwd)
    assert.same({
      argv = { "/custom/git", "worktree", "add", "-b", "feat/x", result.path },
      opts = { cwd = "/tmp/app", timeout = 15 },
    }, r.execs[6])
    assert.same({}, r.logs)
  end)

  it("warns and falls back for invalid Git options", function()
    setup({ git = false, path = "", git_timeout = 16 })

    local result = r:run(ACTION, ctx, { branch = "feat/x", agent = "shell" })

    assert.equal("/tmp/app.worktrees/feat-x", result.path)
    assert.equal("git", r.execs[6].argv[1])
    assert.equal(15, r.execs[6].opts.timeout)
    assert.equal(3, #r.logs)
    for _, log in ipairs(r.logs) do
      assert.equal("warn", log.level)
    end
    assert.matches("git_timeout must be positive and at most 15 seconds; using 15", r.logs[3].msg)
  end)

  it("warns and uses the default binding and delay for invalid option types", function()
    require("rex_presets.lib.client").SEP = "/"
    setup({ key = 123, select_delay = "soon" })

    r:run(ACTION, ctx, { branch = "feat/x", agent = "shell" })

    assert.same({ { key = "alt+cmd+g", action = ACTION } }, r.bindings)
    assert.same({ "sleep", "0.15" }, r.execs[7].argv)
    assert.equal(2, #r.logs)
    for _, log in ipairs(r.logs) do
      assert.equal("warn", log.level)
    end
  end)

  it("reports a failed worktree add without opening a window", function()
    setup()
    git.add = failure("could not create worktree\n")

    assert.has_error(function()
      r:run(ACTION, ctx, { branch = "feat/x", agent = "shell" })
    end, "agent_worktree: could not create worktree")
    assert_no_window()
  end)

  it("registers nothing and warns on a Windows server", function()
    local lib = require("rex_presets.lib.preset")
    local original = lib.WINDOWS
    lib.WINDOWS = true
    assert.equal(preset, preset.setup())
    lib.WINDOWS = original
    assert.same({}, r.actions)
    assert.same({}, r.bindings)
    assert.same({
      { level = "warn", msg = ACTION .. ": Windows is not supported yet" },
    }, r.logs)
  end)
end)
