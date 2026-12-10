local M = {}

local function git(cwd, args, opts)
  opts = opts or {}
  local cmd = vim.list_extend({ "git" }, args)
  local result = vim.system(cmd, { cwd = cwd, text = opts.text }):wait()
  return result.code == 0, result.stdout or "", result.stderr or ""
end

local function split_nul(raw)
  local items = {}
  if not raw or raw == "" then
    return items
  end
  for _, item in ipairs(vim.split(raw, "\0", { plain = true })) do
    if item ~= "" then
      items[#items + 1] = item
    end
  end
  return items
end

local function ref_is_commit(repo_root, ref)
  if type(ref) ~= "string" then
    return false
  end
  ref = vim.trim(ref)
  if ref == "" or ref:sub(1, 1) == "-" then
    return false
  end
  local ok = git(repo_root, { "rev-parse", "--verify", "--quiet", ref .. "^{commit}" }, { text = true })
  return ok
end

function M.repo_root(start_dir)
  if not start_dir or start_dir == "" then
    local bufname = vim.api.nvim_buf_get_name(0)
    if bufname ~= "" and vim.bo.buftype == "" then
      local dir = vim.fs.dirname(bufname)
      if dir and vim.fn.isdirectory(dir) == 1 then
        start_dir = dir
      end
    end
  end
  start_dir = start_dir or vim.fn.getcwd()
  local ok, stdout = git(start_dir, { "rev-parse", "--show-toplevel" }, { text = true })
  if not ok then
    return nil, "Not inside a Git repository."
  end
  local root = vim.trim(stdout)
  if root == "" then
    return nil, "Not inside a Git repository."
  end
  return root, nil
end

function M.resolve_default_branch(repo_root)
  local ok, stdout = git(repo_root, { "symbolic-ref", "--quiet", "--short", "refs/remotes/origin/HEAD" }, {
    text = true,
  })
  if ok then
    local ref = vim.trim(stdout)
    if ref ~= "" and ref_is_commit(repo_root, ref) then
      return ref
    end
  end

  local ok_remotes, remote_heads = git(
    repo_root,
    { "for-each-ref", "--format=%(symref:short)", "refs/remotes/*/HEAD" },
    { text = true }
  )
  if ok_remotes then
    local candidates = {}
    for _, line in ipairs(vim.split(remote_heads, "\n", { plain = true, trimempty = true })) do
      local ref = vim.trim(line)
      if ref ~= "" and ref_is_commit(repo_root, ref) then
        candidates[#candidates + 1] = ref
      end
    end
    if #candidates == 1 then
      return candidates[1]
    end
  end

  for _, ref in ipairs({ "origin/main", "origin/master" }) do
    if ref_is_commit(repo_root, ref) then
      return ref
    end
  end

  local ok_cfg, init_branch = git(repo_root, { "config", "--get", "init.defaultBranch" }, { text = true })
  if ok_cfg then
    local branch = vim.trim(init_branch)
    if branch ~= "" and ref_is_commit(repo_root, "refs/heads/" .. branch) then
      return branch
    end
  end

  for _, branch in ipairs({ "main", "master" }) do
    if ref_is_commit(repo_root, "refs/heads/" .. branch) then
      return branch
    end
  end

  return nil
end

function M.resolve_base(repo_root, explicit_base)
  local base_ref
  if type(explicit_base) == "string" and vim.trim(explicit_base) ~= "" then
    base_ref = vim.trim(explicit_base)
    if not ref_is_commit(repo_root, base_ref) then
      return nil, nil, ("Could not resolve base ref '%s'."):format(base_ref)
    end
  else
    base_ref = M.resolve_default_branch(repo_root)
    if not base_ref then
      return nil, nil, "Could not resolve default branch. Pass an explicit base ref (e.g. :GrepChanged <ref>)."
    end
  end

  local ok, stdout = git(repo_root, { "merge-base", base_ref, "HEAD" }, { text = true })
  if not ok then
    return nil, nil, ("Could not resolve merge base against '%s'."):format(base_ref)
  end

  local merge_base = vim.trim(stdout)
  if merge_base == "" then
    return nil, nil, ("Could not resolve merge base against '%s'."):format(base_ref)
  end

  return base_ref, merge_base, nil
end

local function compile_exclude_matchers(exclude_patterns)
  local compiled = {}
  for _, pattern in ipairs(exclude_patterns or {}) do
    if type(pattern) == "string" and pattern ~= "" then
      local ok, lpeg = pcall(vim.glob.to_lpeg, pattern)
      compiled[#compiled + 1] = {
        pattern = pattern,
        has_slash = pattern:find("/", 1, true) ~= nil,
        matcher = ok and lpeg or nil,
      }
    end
  end
  return compiled
end

local function is_excluded(rel_path, compiled_excludes)
  if #compiled_excludes == 0 then
    return false
  end
  local parts = vim.split(rel_path, "/", { plain = true })
  for _, entry in ipairs(compiled_excludes) do
    if entry.has_slash then
      if entry.matcher and entry.matcher:match(rel_path) then
        return true
      end
    else
      for _, part in ipairs(parts) do
        if part == entry.pattern or (entry.matcher and entry.matcher:match(part)) then
          return true
        end
      end
    end
  end
  return false
end

function M.changed_files(repo_root, merge_base, exclude_patterns)
  local ok_wt, wt_out = git(repo_root, { "diff", "--name-only", "--diff-filter=d", "-z", merge_base })
  if not ok_wt then
    return nil, "Failed to list working tree changes from Git."
  end

  local ok_staged, staged_out =
    git(repo_root, { "diff", "--cached", "--name-only", "--diff-filter=d", "-z", merge_base })
  if not ok_staged then
    return nil, "Failed to list staged changes from Git."
  end

  local ok_untracked, untracked_out = git(repo_root, { "ls-files", "--others", "--exclude-standard", "-z" })
  if not ok_untracked then
    return nil, "Failed to list untracked files from Git."
  end

  local compiled_excludes = compile_exclude_matchers(exclude_patterns)
  local seen = {}
  local files = {}

  for _, list in ipairs({ split_nul(wt_out), split_nul(staged_out), split_nul(untracked_out) }) do
    for _, rel in ipairs(list) do
      if not seen[rel] then
        seen[rel] = true
        if not is_excluded(rel, compiled_excludes) then
          local st = vim.uv.fs_stat(repo_root .. "/" .. rel)
          if st and st.type == "file" then
            files[#files + 1] = rel
          end
        end
      end
    end
  end

  table.sort(files)
  return files, nil
end

-- Self-contained (zero upvalues) so fzf-lua can safely serialize/resume it
function M.transform_cmd(query, cmd, opts)
  local make_entry = require("fzf-lua.make_entry")
  local core = require("fzf-lua.core")
  local libuv = require("fzf-lua.libuv")
  local utils = require("fzf-lua.utils")

  local search_query = query or ""
  local globs
  if opts and opts.rg_glob and opts.glob_separator and search_query:find(opts.glob_separator) then
    search_query, _, globs = make_entry.glob_parse(search_query, opts)
  end

  -- Previewer calls fn_transform_cmd with cmd == nil to extract the highlight regex
  if not cmd or #cmd == 0 then
    return nil, search_query
  end

  -- Let fzf-lua build its placeholder command during live_grep initialization
  if search_query == core.fzf_query_placeholder or not cmd:match("^rg%s") then
    return nil
  end

  local paths = opts and opts.search_paths or {}
  if globs and #globs > 0 then
    local positive = {}
    local negative = {}
    local case_insensitive = not (opts.glob_flag == "--glob" or opts.glob_flag == "-g")

    local function compile_glob(raw)
      local pattern = case_insensitive and raw:lower() or raw
      local has_slash = pattern:find("/", 1, true) ~= nil
      pattern = pattern:gsub("^/", "")
      local ok_direct, direct = pcall(vim.glob.to_lpeg, pattern)
      local nested
      if not has_slash then
        local ok_nested, compiled = pcall(vim.glob.to_lpeg, "**/" .. pattern)
        if ok_nested then
          nested = compiled
        end
      end
      return {
        direct = ok_direct and direct or nil,
        nested = nested,
      }
    end

    local function matches_glob(path_str, compiled)
      if compiled.direct and compiled.direct:match(path_str) then
        return true
      end
      if compiled.nested and compiled.nested:match(path_str) then
        return true
      end
      return false
    end

    for _, g in ipairs(globs) do
      if g:sub(1, 1) == "!" then
        local inner = g:sub(2)
        if inner ~= "" then
          negative[#negative + 1] = compile_glob(inner)
        end
      elseif g ~= "" then
        positive[#positive + 1] = compile_glob(g)
      end
    end

    local filtered = {}
    for _, p in ipairs(paths) do
      local target = case_insensitive and p:lower() or p
      local matched = true
      if #positive > 0 then
        matched = false
        for _, matcher in ipairs(positive) do
          if matches_glob(target, matcher) then
            matched = true
            break
          end
        end
      end
      if matched and #negative > 0 then
        for _, matcher in ipairs(negative) do
          if matches_glob(target, matcher) then
            matched = false
            break
          end
        end
      end
      if matched then
        filtered[#filtered + 1] = p
      end
    end
    paths = filtered
  end

  if #paths == 0 then
    return utils.shell_nop(), search_query
  end

  local base_cmd = cmd:gsub("%s+%-e$", "")
  if not opts.no_column_hide and #search_query == 0 then
    base_cmd = base_cmd:gsub("%s%-%-column", "")
  end
  if #paths == 1 then
    base_cmd = base_cmd .. " --with-filename --no-heading"
  end

  local escaped_paths = {}
  for i, p in ipairs(paths) do
    escaped_paths[i] = libuv.shellescape(p)
  end

  local final_cmd = ("%s -e %s -- %s"):format(
    base_cmd,
    libuv.shellescape(search_query),
    table.concat(escaped_paths, " ")
  )
  return final_cmd, search_query
end

function M.live_grep(opts)
  opts = opts or {}

  local root, root_err = M.repo_root(opts.cwd)
  if not root then
    vim.notify(root_err, vim.log.levels.WARN)
    return false
  end

  local base_ref, merge_base, base_err = M.resolve_base(root, opts.base)
  if not merge_base then
    vim.notify(base_err, vim.log.levels.WARN)
    return false
  end

  local files, files_err = M.changed_files(root, merge_base, opts.exclude)
  if not files then
    vim.notify(files_err, vim.log.levels.WARN)
    return false
  end

  if #files == 0 then
    vim.notify(("No changed files since merge base with '%s'."):format(base_ref), vim.log.levels.INFO)
    return false
  end

  local fzf_opts = opts.history and { ["--history"] = opts.history } or nil
  require("fzf-lua").live_grep({
    cwd = root,
    search = opts.search,
    no_esc = opts.search ~= nil and true or nil,
    prompt = ("Changed (%s)> "):format(base_ref),
    search_paths = files,
    fn_transform_cmd = M.transform_cmd,
    fzf_opts = fzf_opts,
  })
  return true
end

function M.live_grep_prompt(opts)
  opts = opts or {}

  local root, root_err = M.repo_root(opts.cwd)
  if not root then
    vim.notify(root_err, vim.log.levels.WARN)
    return
  end

  local default_ref = M.resolve_default_branch(root) or ""
  vim.ui.input({ prompt = "Base ref for changed-files grep: ", default = default_ref }, function(input)
    if input == nil then
      return
    end
    local call_opts = vim.tbl_extend("force", opts, {
      cwd = root,
      base = vim.trim(input),
    })
    M.live_grep(call_opts)
  end)
end

function M.complete_refs(arglead)
  local root = M.repo_root()
  if not root then
    return {}
  end
  local ok, stdout = git(
    root,
    { "for-each-ref", "--format=%(refname:short)", "refs/heads", "refs/remotes", "refs/tags" },
    {
      text = true,
    }
  )
  if not ok then
    return {}
  end
  local lead = (arglead or ""):lower()
  local matches = {}
  for _, ref in ipairs(vim.split(stdout, "\n", { plain = true, trimempty = true })) do
    if lead == "" or ref:lower():find(lead, 1, true) == 1 then
      matches[#matches + 1] = ref
    end
  end
  table.sort(matches)
  return matches
end

return M
