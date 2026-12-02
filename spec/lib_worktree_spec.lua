local fake_rex = require("support.fake_rex")

local git = "/custom/bin/git"
local root = "/Users/me/Projects/app"
local branch = "feat/x"
local path = "/Users/me/Projects/app.worktrees/feat-x"
local porcelain = [[worktree /Users/me/Projects/app
HEAD 012345
branch refs/heads/main

worktree /Users/me/Projects/app.worktrees/feat-x with spaces
HEAD 012345
branch refs/heads/feat/x
locked because this directory moves

worktree /Users/me/Projects/app.worktrees/missing
HEAD 012345
branch refs/heads/missing
prunable gitdir file points to non-existent location

worktree /Users/me/Projects/app.worktrees/detached
HEAD 012345
detached

worktree /Users/me/Projects/bare.git
bare]]

local function command(cwd, timeout, ...)
  return { argv = { git, ... }, opts = { cwd = cwd, timeout = timeout } }
end

local function result(code, stdout, stderr, timed_out)
  return {
    code = code,
    ok = code == 0,
    stdout = stdout or "",
    stderr = stderr or "",
    timed_out = timed_out or false,
  }
end

describe("worktree", function()
  local r, worktree

  before_each(function()
    r = fake_rex.new()
    worktree = require("rex_presets.lib.worktree")
  end)

  local function script(commands)
    r:on_exec(function(argv)
      local reply = assert(commands[argv[2]], "unexpected subcommand: " .. argv[2])
      return reply[1], reply[2]
    end)
  end

  it("trims surrounding whitespace and keeps interior whitespace", function()
    assert.equal("feat/x y", worktree.trim(" \tfeat/x y\r\n"))
    assert.equal("", worktree.trim(" \n\t"))
  end)

  it("replaces every slash in a branch slug", function()
    assert.equal("feat-x-y", worktree.slug("feat/x/y"))
  end)

  it("expands the default path and all four placeholders", function()
    assert.equal(path, worktree.expand(worktree.DEFAULT_TEMPLATE, root, branch))
    assert.equal(
      "/Users/me/Projects/100% app/feat-x/100% app",
      worktree.expand("{root}/{branch}/{repo}", "/Users/me/Projects/100% app", branch)
    )
    assert.equal(
      "C:/Projects/app.worktrees/feat-x",
      worktree.expand(worktree.DEFAULT_TEMPLATE, "C:/Projects/app", branch)
    )
  end)

  it("expands paths for repositories directly under a filesystem root", function()
    assert.equal("/", worktree.expand("{parent}", "/app", branch))
    assert.equal("C:/", worktree.expand("{parent}", "C:/app", branch))
    assert.equal(
      "/app.worktrees/feat-x",
      worktree.expand(worktree.DEFAULT_TEMPLATE, "/app", branch)
    )
    assert.equal(
      "C:/app.worktrees/feat-x",
      worktree.expand(worktree.DEFAULT_TEMPLATE, "C:/app", branch)
    )
  end)

  it("derives a repository root only from a trailing /.git", function()
    assert.equal(root, worktree.repo_root(root .. "/.git"))
    assert.equal("C:/Projects/app", worktree.repo_root("C:/Projects/app/.git"))
    assert.is_nil(worktree.repo_root("/Users/me/Projects/bare.git"))
    assert.is_nil(worktree.repo_root(root .. "/.git/modules/sub"))
  end)

  it("parses main, locked, prunable, detached, and bare records", function()
    assert.same({
      { path = root, branch = "main", bare = false, detached = false },
      {
        path = path .. " with spaces",
        branch = branch,
        bare = false,
        detached = false,
        locked = true,
      },
      {
        path = root .. ".worktrees/missing",
        branch = "missing",
        bare = false,
        detached = false,
        prunable = true,
      },
      { path = "/Users/me/Projects/app.worktrees/detached", bare = false, detached = true },
      { path = "/Users/me/Projects/bare.git", bare = true, detached = false },
    }, worktree.parse_porcelain(porcelain))
  end)

  it("parses locked and prunable flags without reasons", function()
    local entries =
      worktree.parse_porcelain("worktree /locked\nlocked\n\nworktree /missing\nprunable")
    assert.is_true(entries[1].locked)
    assert.is_true(entries[2].prunable)
  end)

  it("decodes Git's C-quoted worktree paths", function()
    local entries = worktree.parse_porcelain([[worktree "/tmp/caf\303\251\twith \"quotes\" and \\"
branch refs/heads/feat/x]])
    assert.equal('/tmp/café\twith "quotes" and \\', worktree.find(entries, branch))
  end)

  it("finds a worktree only for an exact branch name", function()
    local entries = worktree.parse_porcelain(porcelain)
    assert.equal(path .. " with spaces", worktree.find(entries, branch))
    assert.is_nil(worktree.find(entries, "x"))
  end)

  it("does not return a path for a prunable worktree", function()
    assert.is_nil((worktree.find(worktree.parse_porcelain(porcelain), "missing")))
  end)

  describe("locate", function()
    local cwd = root .. "/src"
    local rev_parse =
      command(cwd, 5, "rev-parse", "--path-format=absolute", "--show-toplevel", "--git-common-dir")

    after_each(function()
      assert.same({ rev_parse }, r.execs)
    end)

    it("locates a normal repository from a subdirectory", function()
      script({ ["rev-parse"] = { result(0, root .. "\n" .. root .. "/.git\n") } })
      assert.same({ toplevel = root, root = root }, worktree.locate(git, cwd))
    end)

    it("uses the main repository as root from a linked worktree", function()
      script({ ["rev-parse"] = { result(0, path .. "\n" .. root .. "/.git\n") } })
      assert.same({ toplevel = path, root = root }, worktree.locate(git, cwd))
    end)

    it("reports a directory outside a Git worktree", function()
      script({ ["rev-parse"] = { result(128, "", "fatal: not a git repository") } })
      assert.same({ nil, cwd .. " is not inside a git work tree" }, { worktree.locate(git, cwd) })
    end)

    it("reports a timeout before interpreting rev-parse stderr", function()
      script({ ["rev-parse"] = { result(1, "", "fatal: not a git repository", true) } })
      assert.same({ nil, "git rev-parse timed out after 5 s" }, { worktree.locate(git, cwd) })
    end)

    it("returns trimmed stderr for a dubious-ownership refusal", function()
      local refusal = "fatal: detected dubious ownership in repository at '" .. root .. "'"
      script({ ["rev-parse"] = { result(128, "", " \n" .. refusal .. "\r\n") } })
      assert.same({ nil, refusal }, { worktree.locate(git, cwd) })
    end)

    it("reports a rev-parse failure even when Git prints no stderr", function()
      script({ ["rev-parse"] = { result(128) } })
      assert.same({ nil, "git rev-parse failed" }, { worktree.locate(git, cwd) })
    end)

    it("rejects a submodule common directory", function()
      script({ ["rev-parse"] = { result(0, path .. "\n" .. root .. "/.git/modules/sub\n") } })
      assert.same(
        { nil, "bare repositories and submodules are not supported" },
        { worktree.locate(git, cwd) }
      )
    end)

    it("reports a missing Git binary and the option to replace it", function()
      script({ ["rev-parse"] = { nil, "file not found" } })
      assert.same(
        { nil, "cannot run " .. git .. ": file not found; set opts.git to the git binary" },
        { worktree.locate(git, cwd) }
      )
    end)
  end)

  describe("check_branch", function()
    it("accepts feat/x when Git accepts it", function()
      script({ ["check-ref-format"] = { result(0, branch .. "\n") } })
      assert.is_true(worktree.check_branch(git, path, branch))
      assert.same({ command(path, 5, "check-ref-format", "--branch", branch) }, r.execs)
    end)

    it("rejects @{-1} even when Git expands it to a valid branch", function()
      script({ ["check-ref-format"] = { result(0, branch .. "\n") } })
      assert.same(
        { nil, "invalid branch name: @{-1}" },
        { worktree.check_branch(git, path, "@{-1}") }
      )
      assert.same({ command(path, 5, "check-ref-format", "--branch", "@{-1}") }, r.execs)
    end)

    it("rejects empty names and names starting with a dash before calling Git", function()
      assert.same({ nil, "invalid branch name: " }, { worktree.check_branch(git, path, "") })
      assert.same({ nil, "invalid branch name: -x" }, { worktree.check_branch(git, path, "-x") })
      assert.same({}, r.execs)
    end)

    it("returns an invalid name error when Git rejects the branch", function()
      script({ ["check-ref-format"] = { result(128, "", "fatal: invalid branch name") } })
      assert.same(
        { nil, "invalid branch name: feat..x" },
        { worktree.check_branch(git, path, "feat..x") }
      )
      assert.same({ command(path, 5, "check-ref-format", "--branch", "feat..x") }, r.execs)
    end)
  end)

  describe("ensure", function()
    local cwd = "/Users/me/Projects/app.worktrees/current"
    local info = { toplevel = cwd, root = root }
    local list = command(cwd, 5, "worktree", "list", "--porcelain")
    local local_ref = command(cwd, 5, "show-ref", "--verify", "--quiet", "refs/heads/feat/x")
    local remote_ref =
      command(cwd, 5, "for-each-ref", "--format=%(refname)", "refs/remotes/*/feat/x")
    local add_branch = command(cwd, 20, "worktree", "add", path, branch)
    local add_new = command(cwd, 20, "worktree", "add", "-b", branch, path)
    local main = "worktree " .. root .. "\nHEAD 012345\nbranch refs/heads/main\n\n"

    local function serve(local_reply, remote_reply, add_reply)
      r:on_exec(function(argv)
        if argv[2] == "worktree" and argv[3] == "list" then
          return result(0, main)
        elseif argv[2] == "show-ref" then
          return local_reply
        elseif argv[2] == "for-each-ref" then
          return remote_reply
        elseif argv[2] == "worktree" and argv[3] == "add" then
          return add_reply
        end
        error("unexpected command: " .. table.concat(argv, " "))
      end)
    end

    local function ensure(timeout)
      return worktree.ensure(git, info, branch, worktree.DEFAULT_TEMPLATE, timeout)
    end

    it("reuses the listed path without running any add command", function()
      script({ worktree = { result(0, porcelain) } })
      assert.same({ path = path .. " with spaces", branch = branch, created = false }, ensure())
      assert.same({ list }, r.execs)
    end)

    it("reports the missing worktree and stops before checking refs", function()
      script({ worktree = { result(0, porcelain) } })
      assert.same({
        nil,
        "worktree for missing is missing on disk; run git worktree prune",
      }, { worktree.ensure(git, info, "missing", worktree.DEFAULT_TEMPLATE) })
      assert.same({ list }, r.execs)
    end)

    it("adds a worktree for an existing local branch", function()
      serve(result(0), nil, result(0))
      assert.same({ path = path, branch = branch, created = true }, ensure())
      assert.same({ list, local_ref, add_branch }, r.execs)
    end)

    it("asks Git to track a matching remote-only branch", function()
      serve(result(1), result(0, "refs/remotes/origin/feat/x\n"), result(0))
      assert.same({ path = path, branch = branch, created = true }, ensure())
      assert.same({ list, local_ref, remote_ref, add_branch }, r.execs)
    end)

    it("creates a new branch at the current worktree's HEAD", function()
      serve(result(1), result(0), result(0))
      assert.same({ path = path, branch = branch, created = true }, ensure())
      assert.same({ list, local_ref, remote_ref, add_new }, r.execs)
    end)

    it("gives recovery instructions if add reaches the supplied timeout", function()
      serve(result(0), nil, result(1, "", "", true))
      local expected = "git worktree add timed out after 24 s; check "
        .. path
        .. " and run git worktree prune if it is incomplete"
      assert.same({ nil, expected }, { ensure(24) })
      assert.same({ list, local_ref, command(cwd, 24, "worktree", "add", path, branch) }, r.execs)
    end)

    it("passes through trimmed Git stderr when add fails", function()
      serve(result(0), nil, result(128, "", " \nfatal: already exists\r\n"))
      assert.same({ nil, "fatal: already exists" }, { ensure() })
      assert.same({ list, local_ref, add_branch }, r.execs)
    end)

    it("returns the list error before checking refs or adding a worktree", function()
      script({ worktree = { result(128, "", "fatal: cannot list\n") } })
      assert.same({ nil, "fatal: cannot list" }, { ensure() })
      assert.same({ list }, r.execs)
    end)

    it("returns the remote lookup error without creating a branch", function()
      serve(result(1), result(128, "", "fatal: cannot read refs\n"), nil)
      assert.same({ nil, "fatal: cannot read refs" }, { ensure() })
      assert.same({ list, local_ref, remote_ref }, r.execs)
    end)

    it("returns a show-ref error without checking remotes or creating a branch", function()
      serve(result(128, "", " \nfatal: cannot read local refs\r\n"))
      assert.same({ nil, "fatal: cannot read local refs" }, { ensure() })
      assert.same({ list, local_ref }, r.execs)
    end)

    it("does not treat a show-ref timeout with code 1 as a missing ref", function()
      serve(result(1, "", "", true))
      assert.same({ nil, "git show-ref timed out after 5 s" }, { ensure() })
      assert.same({ list, local_ref }, r.execs)
    end)
  end)
end)
