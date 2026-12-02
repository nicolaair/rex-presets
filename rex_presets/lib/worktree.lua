local M = {
  DEFAULT_TEMPLATE = "{parent}/{repo}.worktrees/{branch}",
}

local fast_timeout = 5

function M.trim(s)
  return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

function M.slug(branch)
  return (branch:gsub("/", "-"))
end

function M.expand(template, root, branch)
  local parent, repo = root:match("^(.*)/([^/]+)$")
  if parent == "" or (parent and parent:match("^%a:$")) then
    parent = parent .. "/"
    template = template:gsub("{parent}/", "{parent}")
  end
  return (
    template:gsub("{(%a+)}", {
      parent = parent or ".",
      repo = repo or root,
      root = root,
      branch = M.slug(branch),
    })
  )
end

function M.repo_root(common_dir)
  return common_dir:match("^(.*)/%.git$")
end

local quoted_bytes = {
  a = "\a",
  b = "\b",
  f = "\f",
  n = "\n",
  r = "\r",
  t = "\t",
  v = "\v",
  ['"'] = '"',
  ["\\"] = "\\",
}

local function unquote(path)
  local quoted = path:match('^"(.*)"$')
  if not quoted then
    return path
  end
  -- Git uses C escapes and octal bytes in line-based porcelain output.
  return (
    quoted:gsub("\\([0-7]?[0-7]?.)", function(byte)
      if #byte == 3 then
        local value = tonumber(byte, 8)
        return value and value <= 255 and string.char(value) or nil
      end
      return quoted_bytes[byte]
    end)
  )
end

function M.parse_porcelain(text)
  local list = {}
  local entry
  for line in (text .. "\n"):gmatch("([^\n]*)\n") do
    line = line:gsub("\r$", "")
    local path = line:match("^worktree (.+)$")
    if path then
      entry = { path = unquote(path), bare = false, detached = false }
      table.insert(list, entry)
    elseif line == "" then
      entry = nil
    elseif entry then
      if line == "bare" then
        entry.bare = true
      elseif line == "detached" then
        entry.detached = true
      elseif line == "prunable" or line:match("^prunable ") then
        entry.prunable = true
      elseif line == "locked" or line:match("^locked ") then
        entry.locked = true
      else
        entry.branch = entry.branch or line:match("^branch refs/heads/(.+)$")
      end
    end
  end
  return list
end

function M.find(list, branch)
  for _, entry in ipairs(list) do
    if entry.branch and entry.branch == branch then
      if entry.prunable then
        return nil, "worktree for " .. branch .. " is missing on disk; run git worktree prune"
      end
      return entry.path
    end
  end
end

local function exec(git, cwd, args, timeout)
  table.insert(args, 1, git)
  local result, err = rex.exec(args, { cwd = cwd, timeout = timeout or fast_timeout })
  if result then
    return result
  end
  return nil,
    "cannot run " .. git .. ": " .. (err or "unknown error") .. "; set opts.git to the git binary"
end

local function probe_error(result, command)
  if result.timed_out then
    return ("git %s timed out after %s s"):format(command, fast_timeout)
  end
  local stderr = M.trim(result.stderr)
  if stderr ~= "" then
    return stderr
  end
  return "git " .. command .. " failed"
end

function M.locate(git, cwd)
  local result, err = exec(git, cwd, {
    "rev-parse",
    "--path-format=absolute",
    "--show-toplevel",
    "--git-common-dir",
  })
  if not result then
    return nil, err
  end
  if not result.ok or result.timed_out then
    if not result.timed_out and result.stderr:find("not a git repository", 1, true) then
      return nil, cwd .. " is not inside a git work tree"
    end
    return nil, probe_error(result, "rev-parse")
  end
  local toplevel, common_dir = result.stdout:match("^([^\r\n]+)\r?\n([^\r\n]+)\r?\n?$")
  local root = common_dir and M.repo_root(common_dir)
  if not root then
    return nil, "bare repositories and submodules are not supported"
  end
  return { toplevel = toplevel, root = root }
end

function M.check_branch(git, cwd, branch)
  if branch ~= "" and branch:sub(1, 1) ~= "-" then
    local result = exec(git, cwd, { "check-ref-format", "--branch", branch })
    if result and result.ok and not result.timed_out and M.trim(result.stdout) == branch then
      return true
    end
  end
  return nil, "invalid branch name: " .. branch
end

function M.ensure(git, info, branch, template, timeout)
  local cwd = info.toplevel
  local listed, err = exec(git, cwd, { "worktree", "list", "--porcelain" })
  if not listed then
    return nil, err
  end
  if not listed.ok or listed.timed_out then
    return nil, probe_error(listed, "worktree list")
  end
  local path, find_err = M.find(M.parse_porcelain(listed.stdout), branch)
  if find_err then
    return nil, find_err
  end
  if path then
    return { path = path, branch = branch, created = false }
  end

  path = M.expand(template, info.root, branch)
  local local_ref, local_err =
    exec(git, cwd, { "show-ref", "--verify", "--quiet", "refs/heads/" .. branch })
  if not local_ref then
    return nil, local_err
  end
  if local_ref.timed_out or (local_ref.code ~= 0 and local_ref.code ~= 1) then
    return nil, probe_error(local_ref, "show-ref")
  end
  local existing = local_ref.code == 0
  if not existing then
    local remote, remote_err = exec(git, cwd, {
      "for-each-ref",
      "--format=%(refname)",
      "refs/remotes/*/" .. branch,
    })
    if not remote then
      return nil, remote_err
    end
    if not remote.ok or remote.timed_out then
      return nil, probe_error(remote, "for-each-ref")
    end
    existing = M.trim(remote.stdout) ~= ""
  end

  timeout = timeout or 20
  local args = existing and { "worktree", "add", path, branch }
    or { "worktree", "add", "-b", branch, path }
  local added, add_err = exec(git, cwd, args, timeout)
  if not added then
    return nil, add_err
  end
  if added.timed_out then
    local msg = "git worktree add timed out after %s s; check %s"
      .. " and run git worktree prune if it is incomplete"
    return nil, msg:format(timeout, path)
  end
  if not added.ok then
    return nil, M.trim(added.stderr)
  end
  return { path = path, branch = branch, created = true }
end

return M
