local M = {}

local stack = {}
local index = 0

local function open_entry(entry)
  local bufnr = vim.fn.bufadd(entry.path)
  if vim.fn.filereadable(entry.path) == 0 and not vim.api.nvim_buf_is_loaded(bufnr) then
    vim.notify("LSP lookup source is unavailable: " .. entry.path, vim.log.levels.WARN)
    return false
  end

  local win = vim.api.nvim_get_current_win()
  vim.api.nvim_win_set_buf(win, bufnr)
  local line_count = vim.api.nvim_buf_line_count(bufnr)
  local line = math.min(math.max(entry.line, 1), math.max(line_count, 1))
  vim.api.nvim_win_set_cursor(win, { line, math.max(entry.col, 0) })

  if entry.kind == "references" then
    require("lsp_reference_history").find({ record = false })
  elseif entry.kind == "incoming" then
    require("lsp_call_hierarchy").incoming({ record = false })
  elseif entry.kind == "outgoing" then
    require("lsp_call_hierarchy").outgoing({ record = false })
  end
  return true
end

function M.record(kind)
  local path = vim.api.nvim_buf_get_name(0)
  if path == "" or vim.bo.buftype ~= "" then
    return
  end

  local cursor = vim.api.nvim_win_get_cursor(0)
  local entry = {
    kind = kind,
    path = path,
    line = cursor[1],
    col = cursor[2],
    symbol = vim.fn.expand("<cword>"),
  }

  local current = stack[index]
  if
    current
    and current.kind == entry.kind
    and current.path == entry.path
    and current.line == entry.line
    and current.col == entry.col
  then
    return
  end

  for i = #stack, index + 1, -1 do
    stack[i] = nil
  end
  stack[#stack + 1] = entry
  index = #stack
end

function M.step(delta)
  local target = index + delta
  if target < 1 then
    vim.notify("Already at oldest LSP lookup.", vim.log.levels.INFO)
    return false
  end
  if target > #stack then
    vim.notify("Already at newest LSP lookup.", vim.log.levels.INFO)
    return false
  end

  index = target
  return open_entry(stack[index])
end

function M.actions()
  return {
    left = function()
      vim.schedule(function()
        M.step(-1)
      end)
    end,
    right = function()
      vim.schedule(function()
        M.step(1)
      end)
    end,
  }
end

function M.state()
  return { entries = vim.deepcopy(stack), index = index }
end

function M.reset()
  stack = {}
  index = 0
end

return M
