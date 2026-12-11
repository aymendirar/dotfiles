local M = {}
local grep = require("git_changed_grep")
local contexts = {}
local editor_positions = {}
local authored_pr_cache = {}
local authored_pr_lifetime = 15 * 1e9
local pull_request_fields =
  "number,title,isDraft,state,isCrossRepository,headRefName,headRefOid,baseRefName,baseRefOid,url"
local timeouts = { gh = 30000, git = 60000, wt = 120000 }
local test_exclusions = {
  ":(top,exclude,glob,icase)**/test/**",
  ":(top,exclude,glob,icase)**/tests/**",
  ":(top,exclude,glob,icase)**/__tests__/**",
  ":(top,exclude,glob,icase)**/spec/**",
  ":(top,exclude,glob,icase)**/specs/**",
  ":(top,exclude,glob)**/*_test.*",
  ":(top,exclude,glob)**/*_spec.*",
  ":(top,exclude,glob)**/*_unittest.*",
  ":(top,exclude,glob)**/*.test.*",
  ":(top,exclude,glob)**/*.spec.*",
  ":(top,exclude,glob)**/test_*.py",
}
local phase, progress_win, progress_timer
local spinner = { "|", "/", "-", "\\" }
local frame = 1
local opening_diff, queued_picker

local function notify(message, level)
  vim.notify(message, level or vim.log.levels.INFO, { title = "PR review" })
end

local function draw_progress()
  if phase and progress_win and vim.api.nvim_win_is_valid(progress_win) then
    local buffer = vim.api.nvim_win_get_buf(progress_win)
    vim.api.nvim_buf_set_lines(buffer, 0, -1, false, { (" %s  %s"):format(spinner[frame], phase) })
  end
end

local function progress(message)
  phase = message
  if not message then
    if progress_timer then
      progress_timer:stop()
      progress_timer:close()
      progress_timer = nil
    end
    frame = 1
    if progress_win and vim.api.nvim_win_is_valid(progress_win) then
      vim.api.nvim_win_close(progress_win, true)
    end
    progress_win = nil
    return
  end
  if not progress_win or not vim.api.nvim_win_is_valid(progress_win) then
    local buffer = vim.api.nvim_create_buf(false, true)
    vim.bo[buffer].bufhidden = "wipe"
    progress_win = vim.api.nvim_open_win(buffer, false, {
      relative = "editor",
      anchor = "NE",
      row = 1,
      col = vim.o.columns,
      width = math.min(42, math.max(1, vim.o.columns - 2)),
      height = 1,
      border = "rounded",
      style = "minimal",
      focusable = false,
    })
  end
  draw_progress()
  if not progress_timer then
    local timer = vim.uv.new_timer()
    if timer then
      progress_timer = timer
      timer:start(
        120,
        120,
        vim.schedule_wrap(function()
          if progress_timer == timer then
            frame = frame % #spinner + 1
            draw_progress()
          end
        end)
      )
    end
  end
end

local function start(message)
  if phase then
    notify(phase)
    return false
  end
  progress(message)
  return true
end

local function root()
  if vim.bo.buftype ~= "" and vim.t.review_root then
    return vim.t.review_root
  end
  return grep.repo_root()
end

local function run(cwd, command, on_success, options)
  if vim.fn.executable(command[1]) == 0 then
    progress(nil)
    notify(command[1] .. " is required for this action.", vim.log.levels.ERROR)
    return
  end
  vim.system(
    command,
    vim.tbl_deep_extend("force", {
      cwd = cwd,
      text = true,
      timeout = timeouts[command[1]],
      env = { GIT_TERMINAL_PROMPT = "0", GH_PROMPT_DISABLED = "1" },
    }, options or {}),
    vim.schedule_wrap(function(result)
      if result.code ~= 0 then
        local error_text = vim.trim(result.stderr or "")
        if result.code == 124 then
          error_text = "Timed out: " .. (phase or command[1])
        end
        progress(nil)
        notify(
          error_text ~= "" and error_text or (command[1] .. " exited with status " .. result.code),
          vim.log.levels.ERROR
        )
        return
      end
      on_success(result.stdout)
    end)
  )
end

local function json(cwd, command, on_success)
  run(cwd, command, function(output)
    local ok, data = pcall(vim.json.decode, output)
    if not ok or type(data) ~= "table" then
      progress(nil)
      notify("Could not read " .. command[1] .. " output.", vim.log.levels.ERROR)
      return
    end
    on_success(data)
  end)
end

local function commit(cwd, ref)
  local result = vim
    .system(
      { "git", "rev-parse", "--verify", "--quiet", "--end-of-options", ref .. "^{commit}" },
      { cwd = cwd, text = true, timeout = 1000, env = { GIT_NO_LAZY_FETCH = "1", GIT_TERMINAL_PROMPT = "0" } }
    )
    :wait()
  return result.code == 0 and vim.trim(result.stdout) or nil
end

local function use_tab(cwd)
  for _, tab in ipairs(vim.api.nvim_list_tabpages()) do
    if vim.t[tab].review_checkout == cwd and not vim.t[tab].review_root then
      vim.api.nvim_set_current_tabpage(tab)
      vim.cmd.tcd(vim.fn.fnameescape(cwd))
      return
    end
  end
  if vim.bo.buftype ~= "" or grep.repo_root(vim.fn.getcwd()) ~= cwd or vim.t.review_root then
    vim.cmd.tabnew()
  end
  vim.cmd.tcd(vim.fn.fnameescape(cwd))
  vim.t.review_checkout = cwd
end

local function remember_editor(cwd)
  local file = vim.api.nvim_buf_get_name(0)
  if vim.t.review_root or vim.bo.buftype ~= "" or file == "" then
    return
  end
  editor_positions[cwd] = { buffer = vim.api.nvim_get_current_buf(), file = file, view = vim.fn.winsaveview() }
  vim.t.review_checkout = cwd
end

local function restore_editor(cwd)
  local saved = editor_positions[cwd]
  if not saved then
    return
  end
  if vim.api.nvim_buf_is_valid(saved.buffer) and vim.api.nvim_buf_get_name(saved.buffer) == saved.file then
    vim.cmd.buffer({ args = { tostring(saved.buffer) }, mods = { hide = true } })
  elseif vim.fn.filereadable(saved.file) == 1 then
    vim.cmd.edit({ args = { saved.file }, mods = { hide = true } })
  else
    return
  end
  vim.fn.winrestview(saved.view)
end

local function close_previous_tab(tab)
  if not tab or not vim.api.nvim_tabpage_is_valid(tab) or tab == vim.api.nvim_get_current_tabpage() then
    return
  end
  local ok, message = pcall(vim.cmd.tabclose, {
    args = { tostring(vim.api.nvim_tabpage_get_number(tab)) },
    mods = { hide = true },
  })
  if not ok then
    notify(message, vim.log.levels.WARN)
  end
end

local function set_pr(cwd, pr, on_ready)
  for _, field in ipairs({ "baseRefOid", "headRefOid" }) do
    local oid = pr[field]
    if type(oid) ~= "string" or not oid:match("^%x+$") or (#oid ~= 40 and #oid ~= 64) then
      progress(nil)
      notify("GitHub did not return valid revisions for this PR.", vim.log.levels.ERROR)
      return
    end
  end
  local refs = { pr.baseRefOid, pr.headRefOid, "HEAD" }
  run(cwd, { "git", "cat-file", "--batch-check=%(objectname) %(objecttype)" }, function(output)
    local lines = vim.split(output, "\n", { plain = true, trimempty = true })
    local fetch = { "git", "fetch", "--no-tags", "--no-recurse-submodules", "origin" }
    for index = 1, 2 do
      if not (lines[index] or ""):match(" commit$") then
        fetch[#fetch + 1] = refs[index]
      end
    end

    local function finish()
      local context = {
        base = pr.baseRefOid,
        base_name = pr.baseRefName,
        head = pr.headRefOid,
        pr = pr.number,
        url = pr.url,
      }
      contexts[cwd] = context
      on_ready(context, (lines[3] or ""):match("^(%x+) commit$"))
    end
    if #fetch > 5 then
      progress("Fetching PR revisions")
      run(cwd, fetch, finish)
    else
      finish()
    end
  end, {
    stdin = table.concat(refs, "\n") .. "\n",
    env = { GIT_NO_LAZY_FETCH = "1" },
  })
end

local function review_navigation(buffer)
  local name = vim.api.nvim_buf_get_name(buffer)
  if vim.bo[buffer].filetype == "gitsigns-diff" or vim.startswith(name, "gitsigns://") then
    vim.keymap.set("n", "<C-n>", "]f", { buffer = buffer, remap = true, desc = "Next review file" })
    vim.keymap.set("n", "<C-p>", "[f", { buffer = buffer, remap = true, desc = "Previous review file" })
    for _, key in ipairs({ "<ScrollWheelUp>", "<ScrollWheelDown>" }) do
      vim.keymap.set("n", key, function()
        local hovered = vim.fn.getmousepos().winid
        -- Neovim only follows scrollbind when the scrolled window has focus.
        if hovered ~= 0 and vim.api.nvim_win_is_valid(hovered) and vim.wo[hovered].diff then
          vim.api.nvim_set_current_win(hovered)
        end
        vim.api.nvim_feedkeys(vim.keycode(key), "n", false)
      end, { buffer = buffer, desc = "Scroll review panes together" })
    end
  end
end

vim.api.nvim_create_autocmd({ "BufWinEnter", "WinEnter" }, {
  group = vim.api.nvim_create_augroup("PrReviewFiles", { clear = true }),
  pattern = { "gitsigns://*", "gitsigns-diff://*" },
  callback = function(args)
    if vim.t.review_root then
      review_navigation(args.buf)
    end
  end,
})

local function show(cwd, context, stack, replace_tab)
  local base = context.base
  local label = context.pr and ("PR #%d vs %s"):format(context.pr, context.base_name) or context.base_name
  if stack then
    base = grep.resolve_default_branch(cwd)
    if not base then
      progress(nil)
      notify("Could not find the default branch.", vim.log.levels.WARN)
      return
    end
    label = "Stack vs " .. base
  end
  if context.hide_tests then
    label = "[tests hidden] " .. label
  end
  progress("Loading PR diff")
  remember_editor(cwd)
  context.active_base = base
  contexts[cwd] = context
  local existing_tabs = replace_tab and vim.api.nvim_list_tabpages()
  if not replace_tab and (vim.bo.buftype ~= "" or grep.repo_root(vim.fn.getcwd()) ~= cwd) then
    use_tab(cwd)
  end
  local review = base .. "..." .. (context.head or "HEAD")
  local paths = context.hide_tests and test_exclusions or nil
  opening_diff = true
  require("gitsigns").diff(review, paths, nil, function(err)
    opening_diff = false
    progress(nil)
    if queued_picker then
      local mode = queued_picker
      queued_picker = nil
      vim.schedule(function()
        M.pick(mode)
      end)
    end
    if err then
      notify(err, vim.log.levels.ERROR)
      return
    end
    local tab = vim.api.nvim_get_current_tabpage()
    if existing_tabs and tab ~= replace_tab and vim.tbl_contains(existing_tabs, tab) then
      return
    end
    for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
      if vim.bo[vim.api.nvim_win_get_buf(win)].filetype == "gitsigns-diff" then
        vim.t.review_root = cwd
        vim.t.review_context = context
        vim.t.review_stack = not not stack
        vim.cmd.tcd(vim.fn.fnameescape(cwd))
        vim.api.nvim_set_option_value("winbar", label:gsub("%%", "%%%%"), { win = win, scope = "local" })
        for _, review_win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
          review_navigation(vim.api.nvim_win_get_buf(review_win))
        end
        if context.url then
          require("pr_review_state").attach({
            tab = tab,
            panel = win,
            cwd = cwd,
            revision = review,
            paths = paths,
            label = label,
            identity = context.url .. (stack and "#stack" or ""),
          })
        end
        close_previous_tab(replace_tab)
        break
      end
    end
  end)
end

function M.toggle_test_files()
  if phase then
    notify(phase)
    return
  end
  local cwd, context = vim.t.review_root, vim.t.review_context
  if not cwd or not context then
    notify("Open a PR or branch diff first.", vim.log.levels.WARN)
    return
  end
  context.hide_tests = not context.hide_tests
  show(cwd, context, vim.t.review_stack, vim.api.nvim_get_current_tabpage())
end

local function get_pr(cwd, selector, on_ready)
  local command = { "gh", "pr", "view", "--json", pull_request_fields }
  if selector then
    command[#command + 1] = tostring(selector)
  end
  json(cwd, command, on_ready)
end

function M.review_pr(number)
  local cwd = root()
  if not cwd then
    notify("Open a Git worktree first.", vim.log.levels.WARN)
    return
  end
  local value = number:match("^#?(%d+)$")
  if number ~= "" and not value then
    notify("Pass a pull request number to :ReviewPR.", vim.log.levels.WARN)
    return
  end
  if not start("Fetching PR details") then
    return
  end
  local source_tab = vim.api.nvim_get_current_tabpage()
  get_pr(cwd, value, function(pr)
    set_pr(cwd, pr, function(context)
      if vim.api.nvim_get_current_tabpage() == source_tab and root() == cwd then
        show(cwd, context, false)
      else
        progress(nil)
      end
    end)
  end)
end

function M.review_base(ref)
  if phase then
    return
  end
  local cwd = root()
  local base = cwd and commit(cwd, ref)
  if not base then
    notify("Could not resolve " .. ref .. " in this worktree.", vim.log.levels.WARN)
    return
  end
  show(cwd, { base = base, base_name = ref }, false)
end

function M.diff(stack)
  if phase then
    return
  end
  local cwd = root()
  if not cwd then
    notify("Open a Git worktree first.", vim.log.levels.WARN)
    return
  end
  local context = contexts[cwd]
  if stack or context then
    show(cwd, context or {}, stack)
  else
    M.review_pr("")
  end
end

function M.grep_context()
  local cwd = root()
  local context = cwd and contexts[cwd]
  if context and context.head and commit(cwd, "HEAD") ~= context.head then
    notify("This checkout differs from the published PR. Searching your local files.", vim.log.levels.WARN)
  end
  return cwd, context and (context.active_base or context.base)
end

local function open_checkout_file(cwd, file, line, remember_diff)
  if not file or vim.fn.filereadable(file) == 0 then
    notify("This file isn't available in the checkout.", vim.log.levels.WARN)
    return
  end
  local origin = { tab = vim.api.nvim_get_current_tabpage(), win = vim.api.nvim_get_current_win() }
  use_tab(cwd)
  if remember_diff then
    vim.t.review_origin = origin
  end
  vim.cmd.edit({ args = { file }, mods = { hide = true } })
  vim.api.nvim_win_set_cursor(0, { math.min(line, vim.api.nvim_buf_line_count(0)), 0 })
end

function M.open_file()
  local name = vim.api.nvim_buf_get_name(0)
  local relative = name:match("^gitsigns://.+//:?[^:]+:(.+)$")
  local origin = vim.t.review_origin
  if not relative and vim.bo.buftype == "" and origin then
    if not vim.api.nvim_tabpage_is_valid(origin.tab) then
      vim.t.review_origin = nil
      notify("The diff tab is closed. Use <leader>rd to reopen the review.", vim.log.levels.WARN)
      return
    end
    vim.api.nvim_set_current_tabpage(origin.tab)
    if vim.api.nvim_win_is_valid(origin.win) and vim.api.nvim_win_get_tabpage(origin.win) == origin.tab then
      vim.api.nvim_set_current_win(origin.win)
    end
    return
  end

  local cwd = root()
  if not cwd or not relative then
    notify("Open a diff for a file that exists in this checkout.", vim.log.levels.WARN)
    return
  end
  open_checkout_file(cwd, vim.fs.joinpath(cwd, relative), vim.api.nvim_win_get_cursor(0)[1], true)
end

function M.git_status()
  local cwd = root()
  local context = vim.t.review_context or (cwd and contexts[cwd])
  local base = context and (context.active_base or context.base)
  local fzf = require("fzf-lua")
  if not base then
    fzf.git_status()
    return
  end
  if not start("Finding review changes") then
    return
  end
  local source_tab = vim.api.nvim_get_current_tabpage()
  local head = context.head or "HEAD"
  run(cwd, { "git", "merge-base", base, head }, function(output)
    progress(nil)
    if vim.api.nvim_get_current_tabpage() ~= source_tab or root() ~= cwd then
      return
    end
    local cmd = "git --no-pager diff --name-only {ref} {ref1} --"
    if context.hide_tests then
      cmd = cmd .. " " .. table.concat(vim.tbl_map(vim.fn.shellescape, test_exclusions), " ")
    end
    fzf.git_diff({
      cwd = cwd,
      prompt = "Review changed files> ",
      ref = vim.trim(output),
      ref1 = head,
      cmd = cmd,
      preview = "git --no-pager diff --color=always {ref} {ref1} -- {file}",
      actions = {
        enter = function(selected, opts)
          local file = require("fzf-lua.path").entry_to_file(selected[1], opts)
          open_checkout_file(cwd, file.path, math.max(1, file.line or 0), vim.t.review_root ~= nil)
        end,
      },
    })
  end)
end

local function find_checkout(cwd, branch, found)
  run(cwd, { "git", "worktree", "list", "--porcelain", "-z" }, function(output)
    local path
    for field in output:gmatch("([^%z]*)%z") do
      if field:sub(1, 9) == "worktree " then
        path = field:sub(10)
      elseif field == "" then
        path = nil
      elseif field == "branch refs/heads/" .. branch and path and vim.fn.isdirectory(path) == 1 then
        found(path)
        return
      end
    end
    found(nil)
  end)
end

function M.exit()
  local cwd = root()
  if not cwd then
    notify("Open a Git worktree first.", vim.log.levels.WARN)
    return
  end
  if not start("Finding the default checkout") then
    return
  end
  local source_tab = vim.api.nvim_get_current_tabpage()
  local function edit(directory)
    progress(nil)
    if vim.api.nvim_get_current_tabpage() ~= source_tab then
      return
    end
    local path = type(directory) == "string" and vim.uv.fs_realpath(directory)
    if not path or vim.fn.isdirectory(path) ~= 1 then
      notify("Could not find the default worktree.", vim.log.levels.ERROR)
      return
    end
    contexts[path] = nil
    use_tab(path)
    restore_editor(path)
    close_previous_tab(source_tab)
  end
  local function open()
    progress("Opening the default checkout")
    json(cwd, { "wt", "switch", "^", "--no-cd", "--format", "json" }, function(result)
      edit(result.path)
    end)
  end
  local default = grep.resolve_default_branch(cwd)
  if not default then
    open()
    return
  end
  run(cwd, { "git", "rev-parse", "--symbolic-full-name", "--verify", "--end-of-options", default }, function(output)
    local ref = vim.trim(output)
    local branch = ref:match("^refs/remotes/[^/]+/(.+)$") or ref:match("^refs/heads/(.+)$")
    if not branch then
      open()
      return
    end
    find_checkout(cwd, branch, function(path)
      if path then
        edit(path)
      else
        open()
      end
    end)
  end)
end

local function checkout(cwd, pr, ready)
  local historical = pr.state and pr.state ~= "OPEN"
  local branch = historical and ("review/pr-%d-%s"):format(pr.number, pr.headRefOid:sub(1, 8)) or pr.headRefName

  local function open_worktree()
    progress("Opening checkout for PR #" .. pr.number)
    local command = { "wt", "switch", historical and branch or pr.url, "--no-cd", "--format", "json" }
    if historical and not commit(cwd, "refs/heads/" .. branch) then
      vim.list_extend(command, { "--create", "--base", pr.headRefOid })
    end
    json(cwd, command, function(result)
      ready(result.path)
    end)
  end

  local function open()
    if historical and not commit(cwd, pr.headRefOid) then
      progress("Fetching the saved PR head")
      run(cwd, { "git", "fetch", "--no-tags", "origin", "refs/pull/" .. pr.number .. "/head" }, open_worktree)
    else
      open_worktree()
    end
  end

  if pr.isCrossRepository and not historical then
    open()
    return
  end
  find_checkout(cwd, branch, function(path)
    if path then
      ready(path)
    else
      open()
    end
  end)
end

local function select_pr(cwd, pr, source_tab)
  if not start("Finding checkout for PR #" .. pr.number) then
    return
  end
  checkout(cwd, pr, function(directory)
    local path = type(directory) == "string" and vim.uv.fs_realpath(directory)
    if not path or vim.fn.isdirectory(path) ~= 1 then
      progress(nil)
      notify("Worktrunk did not return a checkout directory.", vim.log.levels.ERROR)
      return
    end
    if vim.api.nvim_get_current_tabpage() ~= source_tab then
      progress(nil)
      return
    end
    remember_editor(cwd)
    vim.cmd.tabnew()
    local checkout_tab = vim.api.nvim_get_current_tabpage()
    vim.cmd.tcd(vim.fn.fnameescape(path))
    vim.t.review_checkout = path
    close_previous_tab(source_tab)
    notify(("PR #%d checkout: %s"):format(pr.number, path))
    progress("Preparing PR diff")
    set_pr(path, pr, function(context, head)
      if vim.api.nvim_get_current_tabpage() ~= checkout_tab or root() ~= path then
        progress(nil)
        return
      end
      if head ~= context.head then
        notify("Local HEAD differs from the PR head. The diff uses the published revisions.", vim.log.levels.WARN)
      end
      show(path, context, false, checkout_tab)
    end)
  end)
end

local prompts = {
  mine = "My PRs> ",
  grouped = "My PR stacks> ",
  stack = "Current PR stack> ",
  search = "GitHub PRs> ",
}

local function picker(cwd, prs, mode, source_tab)
  progress(nil)
  if vim.api.nvim_get_current_tabpage() ~= source_tab or root() ~= cwd then
    return
  end
  if #prs == 0 then
    notify(mode == "search" and "No matching PRs in this repository." or "You have no open PRs in this repository.")
    return
  end

  local grouped = mode == "grouped" or mode == "stack"
  local items = grouped and require("pr_stacks").group(prs)
    or vim.tbl_map(function(pr)
      return { pr = pr, depth = 0 }
    end, prs)
  local entries, choices = {}, {}
  for _, item in ipairs(items) do
    local pr = item.pr
    local status = pr.isDraft and "[draft] " or ""
    if pr.state and pr.state ~= "OPEN" then
      status = "[" .. pr.state:lower() .. "] "
    end
    local ref = grouped and (pr.headRefName .. " -> " .. pr.baseRefName) or pr.headRefName
    local entry = ("%s#%d  %s%s  [%s]"):format(
      string.rep("  ", item.depth),
      pr.number,
      status,
      pr.title:gsub("%c", " "),
      ref
    )
    entries[#entries + 1] = entry
    choices[entry] = pr
  end
  require("fzf-lua").fzf_exec(entries, {
    prompt = prompts[mode],
    fzf_opts = { ["--no-multi"] = true, ["--no-sort"] = grouped or nil },
    actions = {
      enter = function(selected)
        local pr = choices[selected[1]]
        if pr then
          select_pr(cwd, pr, source_tab)
        end
      end,
    },
  })
end

local function list_prs(cwd, state, filter, value, on_ready)
  json(cwd, {
    "gh",
    "pr",
    "list",
    "--state",
    state,
    "--limit",
    "200",
    "--json",
    pull_request_fields,
    filter,
    value,
  }, on_ready)
end

function M.stack_step(parent)
  local cwd = root()
  if not cwd then
    notify("Open a Git worktree first.", vim.log.levels.WARN)
    return
  end
  if not start(parent and "Finding the parent PR" or "Finding the next PR") then
    return
  end
  local source_tab = vim.api.nvim_get_current_tabpage()
  local context = vim.t.review_context or contexts[cwd]
  get_pr(cwd, context and context.pr, function(pr)
    if not parent and pr.isCrossRepository then
      progress(nil)
      notify("This fork PR has no children in the base repository.")
      return
    end
    local filter = parent and "--head" or "--base"
    local value = parent and pr.baseRefName or pr.headRefName
    list_prs(cwd, "open", filter, value, function(candidates)
      progress(nil)
      if vim.api.nvim_get_current_tabpage() ~= source_tab or root() ~= cwd then
        return
      end
      local matches = vim.tbl_filter(function(candidate)
        return candidate.number ~= pr.number
          and (
            parent and not candidate.isCrossRepository and candidate.headRefName == value
            or not parent and candidate.baseRefName == value
          )
      end, candidates)
      if #matches == 1 then
        select_pr(cwd, matches[1], source_tab)
      elseif #matches > 1 then
        picker(cwd, vim.list_extend({ pr }, matches), "stack", source_tab)
      else
        notify(parent and "No open parent PR in this stack." or "No open child PR in this stack.")
      end
    end)
  end)
end

local function find_pr_link(cwd, query, on_ready)
  local repo, number, suffix = query:match("^https?://github%.com/([%w_.%-]+/[%w_.%-]+)/pull/(%d+)(.*)$")
  if not repo or (suffix ~= "" and not suffix:match("^[/#?]")) then
    progress(nil)
    notify("Paste a GitHub pull request link.", vim.log.levels.WARN)
    return
  end

  run(cwd, { "git", "remote", "get-url", "origin" }, function(output)
    local remote = vim.trim(output)
    local origin = remote:match("^https?://github%.com/(.+)$")
      or remote:match("^git@github%.com:(.+)$")
      or remote:match("^ssh://git@github%.com/(.+)$")
    if not origin or origin:gsub("/$", ""):gsub("%.git$", ""):lower() ~= repo:lower() then
      progress(nil)
      notify("Open a worktree for " .. repo .. " to review this PR.", vim.log.levels.WARN)
      return
    end
    get_pr(cwd, ("https://github.com/%s/pull/%s"):format(repo, number), on_ready)
  end)
end

local function list_authored_prs(cwd, on_ready)
  run(cwd, { "git", "rev-parse", "--path-format=absolute", "--git-common-dir" }, function(output)
    local git_dir = vim.trim(output)
    local cached = authored_pr_cache[git_dir]
    if cached and vim.uv.hrtime() - cached.fetched_at < authored_pr_lifetime then
      on_ready(cached.prs)
      return
    end
    list_prs(cwd, "open", "--author", "@me", function(prs)
      authored_pr_cache[git_dir] = { prs = prs, fetched_at = vim.uv.hrtime() }
      on_ready(prs)
    end)
  end)
end

function M.pick(mode)
  if opening_diff then
    queued_picker = mode or "mine"
    progress("Loading diff (picker queued)")
    return
  end
  local cwd = root()
  if not cwd then
    notify("Open a Git worktree first.", vim.log.levels.WARN)
    return
  end
  mode = mode or "mine"
  local source_tab = vim.api.nvim_get_current_tabpage()
  local function open_picker(prs)
    picker(cwd, prs, mode, source_tab)
  end

  if mode == "search" then
    vim.ui.input({ prompt = "Search PRs (number, GitHub PR link, or query): " }, function(input)
      if not input or vim.trim(input) == "" or not start("Searching GitHub PRs") then
        return
      end
      local query = vim.trim(input)
      local number = query:match("^#?(%d+)$")
      local function open_result(pr)
        open_picker({ pr })
      end
      if number then
        get_pr(cwd, number, open_result)
      elseif query:match("^https?://github%.com/") then
        find_pr_link(cwd, query, open_result)
      else
        list_prs(cwd, "all", "--search", query, open_picker)
      end
    end)
    return
  end

  if mode == "stack" then
    if not start("Finding the current PR stack") then
      return
    end
    local context = contexts[cwd]
    get_pr(cwd, context and context.pr, function(pr)
      local default = grep.resolve_default_branch(cwd)
      local trunk = default and (default:gsub("^refs/remotes/[^/]+/", ""):gsub("^origin/", ""))
      require("pr_stacks").current(pr, trunk, function(filter, value, callback)
        list_prs(cwd, "open", filter, value, callback)
      end, open_picker)
    end)
    return
  end

  if start("Fetching your open PRs") then
    list_authored_prs(cwd, open_picker)
  end
end

return M
