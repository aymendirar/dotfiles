local M = {}

local method = "textDocument/references"
local state_dir = vim.fn.stdpath("state")
local history_file = state_dir .. "/lsp-reference-history.jsonl"

local function has_references_client(bufnr)
  return #vim.lsp.get_clients({ bufnr = bufnr, method = method }) > 0
end

function M.find(opts)
  opts = opts or {}
  local path = vim.api.nvim_buf_get_name(0)
  local cursor = vim.api.nvim_win_get_cursor(0)
  local symbol = vim.fn.expand("<cword>")
  if opts.record ~= false and path ~= "" and symbol ~= "" and vim.bo.buftype == "" and has_references_client(0) then
    local entry = { path = path, line = cursor[1], col = cursor[2], symbol = symbol }
    local ok, status = pcall(function()
      vim.fn.mkdir(state_dir, "p")
      return vim.fn.writefile({ vim.json.encode(entry) }, history_file, "a")
    end)
    if not ok or status ~= 0 then
      vim.notify("Could not save LSP reference history.", vim.log.levels.WARN)
    end
    require("lsp_picker_history").record("references")
  end
  local picker_opts = vim.tbl_deep_extend("force", {
    actions = require("lsp_picker_history").actions(),
  }, opts)
  picker_opts.record = nil
  require("fzf-lua").lsp_references(picker_opts)
end

local function replay(entry)
  local bufnr = vim.fn.bufadd(entry.path)
  if vim.fn.filereadable(entry.path) == 0 and not vim.api.nvim_buf_is_loaded(bufnr) then
    vim.notify("LSP reference source is unavailable: " .. entry.path, vim.log.levels.WARN)
    return
  end

  local win = vim.api.nvim_get_current_win()
  vim.api.nvim_win_set_buf(win, bufnr)
  if entry.line > vim.api.nvim_buf_line_count(bufnr) then
    vim.notify("The recorded symbol location has changed.", vim.log.levels.WARN)
    return
  end
  vim.api.nvim_win_set_cursor(win, { entry.line, entry.col })
  if vim.fn.expand("<cword>") ~= entry.symbol then
    vim.notify("The recorded symbol location has changed.", vim.log.levels.WARN)
    return
  end

  local cursor = vim.api.nvim_win_get_cursor(win)
  local deadline = vim.uv.now() + 10000
  local function open_when_ready()
    if
      vim.api.nvim_get_current_win() ~= win
      or vim.api.nvim_get_current_buf() ~= bufnr
      or not vim.deep_equal(vim.api.nvim_win_get_cursor(win), cursor)
    then
      return
    end
    if has_references_client(bufnr) then
      M.find()
    elseif vim.uv.now() < deadline then
      vim.defer_fn(open_when_ready, 100)
    else
      vim.notify("No LSP client providing references attached to " .. entry.path, vim.log.levels.WARN)
    end
  end
  open_when_ready()
end

function M.pick()
  local lines = vim.fn.filereadable(history_file) == 1 and vim.fn.readfile(history_file, "", -1000) or {}
  local labels = {}
  local entries = {}
  for line in vim.iter(lines):rev() do
    local ok, entry = pcall(vim.json.decode, line)
    if
      ok
      and type(entry) == "table"
      and type(entry.path) == "string"
      and type(entry.symbol) == "string"
      and type(entry.line) == "number"
      and entry.line >= 1
      and type(entry.col) == "number"
      and entry.col >= 0
    then
      local path = vim.fn.fnamemodify(entry.path, ":~:.")
      local label = vim.fn.strtrans(("%s  %s:%d:%d"):format(entry.symbol, path, entry.line, entry.col + 1))
      if not entries[label] then
        labels[#labels + 1] = label
        entries[label] = entry
      end
    end
  end
  if #labels == 0 then
    vim.notify("No LSP reference history yet.")
    return
  end

  require("fzf-lua").fzf_exec(labels, {
    prompt = "Reference history> ",
    fzf_opts = { ["--scheme"] = "history", ["--no-multi"] = true },
    actions = {
      enter = function(selected)
        replay(entries[selected[1]])
      end,
    },
  })
end

return M
