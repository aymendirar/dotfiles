local M = {}
local views = {}

local function notify(message, level)
  vim.notify(message, level or vim.log.levels.INFO, { title = "PR review" })
end

local function read_json(path)
  local file = io.open(path, "r")
  if not file then
    return
  end
  local contents = file:read("*a")
  file:close()
  local ok, data = pcall(vim.json.decode, contents)
  if ok and type(data) == "table" then
    return data
  end
end

local function write_json(path, data)
  vim.fn.mkdir(vim.fs.dirname(path), "p", 448)
  local temporary = path .. "." .. vim.fn.getpid() .. "." .. vim.uv.hrtime() .. ".tmp"
  if vim.fn.writefile({ vim.json.encode(data) }, temporary) ~= 0 then
    return false
  end
  if not vim.uv.fs_rename(temporary, path) then
    vim.uv.fs_unlink(temporary)
    return false
  end
  return true
end

local function git(view, arguments, callback)
  vim.system(
    vim.list_extend({ "git" }, arguments),
    {
      cwd = view.cwd,
      text = false,
      timeout = 60000,
      env = { GIT_TERMINAL_PROMPT = "0" },
    },
    vim.schedule_wrap(function(result)
      if views[view.tab] == view then
        callback(result.code == 0 and result.stdout or nil)
      end
    end)
  )
end

local function compare_entries(a, b)
  for i = 1, math.min(#a.parts, #b.parts) do
    local a_directory, b_directory = i < #a.parts, i < #b.parts
    if a_directory ~= b_directory then
      return a_directory
    end
    if a.parts[i] ~= b.parts[i] then
      return a.parts[i] < b.parts[i]
    end
  end
  return a.path < b.path
end

local function changes(view, paths, callback)
  local args = {
    "diff",
    "--raw",
    "--no-abbrev",
    "-z",
    "--find-renames",
    "--no-ext-diff",
    view.revision,
    "--",
  }
  git(view, vim.list_extend(args, paths or {}), function(output)
    if not output then
      callback(nil)
      return
    end
    local entries = {}
    local fields = vim.split(output, "\0", { plain = true, trimempty = true })
    local index = 1
    while index < #fields do
      local header, path = fields[index], fields[index + 1]
      local previous
      if header:match(" [RC]%d+$") then
        previous, path = path, fields[index + 2]
        index = index + 1
      end
      entries[#entries + 1] = {
        path = path,
        previous = previous,
        raw = header .. (previous or ""),
        parts = vim.split(path, "/", { plain = true }),
      }
      index = index + 2
    end
    callback(entries)
  end)
end

local function fingerprint(view, entry, callback)
  local args = {
    "diff",
    "--binary",
    "--no-color",
    "--no-ext-diff",
    "--no-textconv",
    "--find-renames",
    "--unified=3",
    view.revision,
    "--",
  }
  if entry.previous then
    args[#args + 1] = entry.previous
  end
  args[#args + 1] = entry.path
  git(view, args, function(patch)
    if patch then
      -- Rebased blob IDs and hunk offsets do not change the reviewed text.
      patch = patch:gsub("\nindex [^\n]+", ""):gsub("\n@@ [%d,+%- ]+ @@", "\n@@ @@")
    end
    callback(patch and vim.fn.sha256(patch))
  end)
end

local function mark_path(view, path)
  return view.dir .. "/marks/" .. vim.fn.sha256(path) .. ".json"
end

local function current_file(view)
  local namespace = vim.api.nvim_get_namespaces().gitsigns_diff_selection
  if not namespace or not vim.api.nvim_buf_is_valid(view.panel_buf) then
    return
  end
  local marks = vim.api.nvim_buf_get_extmarks(view.panel_buf, namespace, 0, -1, { limit = 1 })
  return marks[1] and view.rows[marks[1][2] + 1] or nil
end

local function draw(view)
  if not vim.api.nvim_win_is_valid(view.panel) then
    return
  end
  local count = 0
  for _, entry in ipairs(view.files) do
    if view.checked[entry.path] then
      count = count + 1
    end
  end
  local text = ("%d/%d reviewed | %s"):format(count, #view.files, view.label)
  vim.api.nvim_set_option_value("winbar", text:gsub("%%", "%%%%"), { win = view.panel, scope = "local" })
end

local function open_entry(view, entry)
  local previous = vim.api.nvim_get_current_win()
  vim.api.nvim_set_current_win(view.panel)
  vim.api.nvim_win_set_cursor(view.panel, { entry.row, 0 })
  vim.cmd("normal! zv")
  vim.api.nvim_feedkeys(vim.keycode("<S-CR>"), "mx", false)
  if vim.api.nvim_win_is_valid(previous) then
    vim.api.nvim_set_current_win(previous)
  end
end

local function diff_window(view, side)
  local current = vim.api.nvim_get_current_win()
  local left, right, left_col, right_col = nil, nil, math.huge, 0
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(view.tab)) do
    local col = vim.fn.win_screenpos(win)[2]
    if vim.wo[win].diff then
      if col < left_col then
        left, left_col = win, col
      end
      if col >= right_col then
        right, right_col = win, col
      end
    end
  end
  if side == "left" or (not side and current == left) then
    return left, "left"
  end
  return right, "right"
end

local function remember()
  local view = views[vim.api.nvim_get_current_tabpage()]
  if not view or view.restoring then
    return
  end
  local entry = current_file(view)
  local win, side = diff_window(view)
  if not entry or not win then
    return
  end
  local position = vim.api.nvim_win_call(win, vim.fn.winsaveview)
  write_json(view.dir .. "/position.json", { path = entry.path, position = position, side = side })
end

vim.api.nvim_create_autocmd({ "TabLeave", "VimLeavePre" }, {
  group = vim.api.nvim_create_augroup("PrReviewPosition", { clear = true }),
  callback = remember,
})

local function resume(view)
  local saved = read_json(view.dir .. "/position.json")
  local target = saved and view.by_path[saved.path]
  if not target or not saved.position then
    view.restoring = false
    return
  end
  local token = {}
  view.resume_token = token
  local jumped = false
  local deadline = vim.uv.hrtime() + 10 * 1e9
  local function restore()
    if views[view.tab] ~= view or view.resume_token ~= token or vim.api.nvim_get_current_tabpage() ~= view.tab then
      return
    end
    if vim.uv.hrtime() > deadline then
      view.restoring = false
      return
    end
    local current = current_file(view)
    if current == target then
      local win = diff_window(view, saved.side)
      if win then
        vim.api.nvim_set_current_win(win)
        vim.fn.winrestview(saved.position)
      end
      view.restoring = false
      return
    elseif current and not jumped then
      jumped = true
      open_entry(view, target)
    end
    vim.defer_fn(restore, 40)
  end
  restore()
end

vim.api.nvim_create_autocmd("TabEnter", {
  group = "PrReviewPosition",
  callback = function()
    local view = views[vim.api.nvim_get_current_tabpage()]
    if view and view.files and view.restoring then
      resume(view)
    end
  end,
})

local function latest_comparison(view)
  local state = read_json(view.dir .. "/comparison.json")
  return state and state.revision == view.revision
end

local function load_marks(view, all_paths)
  local dir = view.dir .. "/marks"
  local iterator = vim.uv.fs_scandir(dir)
  local pending = {}
  if iterator then
    repeat
      local name = vim.uv.fs_scandir_next(iterator)
      if name and name:match("%.json$") then
        local path = dir .. "/" .. name
        local record = read_json(path)
        local entry = record and all_paths[record.path]
        if record then
          if not entry then
            if latest_comparison(view) then
              vim.uv.fs_unlink(path)
            end
          elseif record.raw == entry.raw then
            view.checked[entry.path] = true
          else
            pending[#pending + 1] = { entry = entry, record = record, path = path }
          end
        end
      end
    until not name
  end
  draw(view)

  local index = 0
  local function refresh()
    index = index + 1
    local item = pending[index]
    if not item then
      return
    end
    fingerprint(view, item.entry, function(hash)
      local latest = read_json(item.path)
      if hash and latest and latest.raw == item.record.raw and latest.hash == item.record.hash then
        if hash == item.record.hash then
          item.record.raw = item.entry.raw
          view.checked[item.entry.path] = true
          if latest_comparison(view) then
            write_json(item.path, item.record)
          end
        else
          if latest_comparison(view) then
            vim.uv.fs_unlink(item.path)
          end
          view.checked[item.entry.path] = nil
        end
        draw(view)
      end
      refresh()
    end)
  end
  refresh()
end

function M.attach(options)
  local panel_buf = vim.api.nvim_win_get_buf(options.panel)
  local view = vim.tbl_extend("force", options, {
    panel_buf = panel_buf,
    checked = {},
    rows = {},
    by_path = {},
    dir = vim.fn.stdpath("state") .. "/pr-review/" .. vim.fn.sha256(options.identity),
  })
  view.restoring = read_json(view.dir .. "/position.json") ~= nil
  views[view.tab] = view
  write_json(view.dir .. "/comparison.json", { revision = view.revision })
  vim.api.nvim_create_autocmd("BufWipeout", {
    buffer = panel_buf,
    once = true,
    callback = function()
      if views[view.tab] == view then
        views[view.tab] = nil
      end
    end,
  })

  changes(view, nil, function(all)
    if not all then
      return
    end
    local all_paths = {}
    for _, entry in ipairs(all) do
      all_paths[entry.path] = entry
    end
    local function display(files)
      if not files then
        return
      end
      view.files = files
      table.sort(files, compare_entries)
      local dirs = {}
      local row = 1 -- Gitsigns comparison header
      for index, entry in ipairs(files) do
        local directory = ""
        for i = 1, #entry.parts - 1 do
          directory = directory .. entry.parts[i] .. "/"
          if not dirs[directory] then
            row = row + 1
            dirs[directory] = true
          end
        end
        row = row + 1
        entry.row, entry.index = row, index
        view.rows[row] = entry
        view.by_path[entry.path] = entry
      end
      load_marks(view, all_paths)
      resume(view)
    end
    if view.paths then
      changes(view, view.paths, display)
    else
      display(all)
    end
  end)
end

function M.mark()
  local view = views[vim.api.nvim_get_current_tabpage()]
  local entry = view and current_file(view)
  if not entry then
    notify("Open a file in a PR diff first.", vim.log.levels.WARN)
    return
  end
  if not latest_comparison(view) then
    notify("Reopen the latest comparison before marking files.", vim.log.levels.WARN)
    return
  end
  local path = mark_path(view, entry.path)
  if view.checked[entry.path] then
    vim.uv.fs_unlink(path)
    view.checked[entry.path] = nil
    draw(view)
    return
  end
  fingerprint(view, entry, function(hash)
    if not latest_comparison(view) then
      return
    end
    if not hash or not write_json(path, { path = entry.path, raw = entry.raw, hash = hash }) then
      notify("Could not save the review mark.", vim.log.levels.ERROR)
      return
    end
    view.checked[entry.path] = true
    draw(view)
  end)
end

function M.next_unread()
  local view = views[vim.api.nvim_get_current_tabpage()]
  if not view or not view.files then
    notify("Open a PR diff first.", vim.log.levels.WARN)
    return
  end
  local current = current_file(view)
  local start = current and current.index or 0
  for offset = 1, #view.files do
    local entry = view.files[(start + offset - 1) % #view.files + 1]
    if entry ~= current and not view.checked[entry.path] then
      open_entry(view, entry)
      return
    end
  end
  notify("No other unread files in this diff.")
end

return M
