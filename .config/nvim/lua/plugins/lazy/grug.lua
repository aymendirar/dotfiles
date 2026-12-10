local function read_grug_history_entries(context)
  local history = require("grug-far.history")
  local filename = history.getHistoryFilename(context)
  if vim.fn.filereadable(filename) == 0 then
    return {}
  end

  local lines = vim.fn.readfile(filename)
  local entries = {}
  local block = {}
  local function flush()
    if #block > 0 then
      local ok, entry = pcall(history.getHistoryEntryFromLines, block)
      if ok and entry and entry.engine and entry.engine ~= "" then
        entries[#entries + 1] = entry
      end
      block = {}
    end
  end

  for _, line in ipairs(lines) do
    if line == "" then
      flush()
    else
      block[#block + 1] = line
    end
  end
  flush()
  return entries
end

local function step_grug_history(bufnr, delta)
  local instances = require("grug-far.instances")
  local instance = instances.get_instance(bufnr)
  if not instance or not instance._is_ready or not instance._context then
    return
  end

  local context = instance._context
  if context.state.searchDisabled then
    return
  end
  local history = require("grug-far.history")
  local inputs = require("grug-far.inputs")
  local state = vim.b[bufnr].grug_history_nav or { index = 0, draft = nil }
  local entries = read_grug_history_entries(context)

  if #entries == 0 then
    vim.notify("No grug-far search history yet.", vim.log.levels.INFO)
    return
  end

  -- delta = -1 (<Left>): step back to older history (higher 1-based index)
  -- delta =  1 (<Right>): step forward to newer history (lower index, or 0 for draft)
  local target = state.index - delta
  if target > #entries then
    vim.notify("Already at oldest search history entry.", vim.log.levels.INFO)
    return
  end
  if target < 0 then
    vim.notify("Already at newest search.", vim.log.levels.INFO)
    return
  end

  if state.index == 0 and target >= 1 then
    local current = inputs.getValues(context, bufnr)
    current.engine = context.engine.type
    current.replacementInterpreter = context.replacementInterpreter and context.replacementInterpreter.type or nil
    state.draft = current
  end

  local entry = target == 0 and state.draft or entries[target]
  if not entry then
    vim.notify("Already at newest search.", vim.log.levels.INFO)
    return
  end

  state.index = target
  vim.b[bufnr].grug_history_nav = state
  history.fillInputsFromEntry(context, bufnr, entry)
end

return {
  "MagicDuck/grug-far.nvim",
  keys = {
    {
      "<leader>sp",
      function()
        vim.cmd("Neotree close")
        require("grug-far").toggle_instance({
          instanceName = "search",
          engine = "ripgrep",
          prefills = { flags = "-i" },
          transient = true,
        })
        vim.cmd("vertical resize 100")
      end,
      desc = "Search and replace in files",
    },
    {
      "<leader>sW",
      function()
        require("grug-far").with_visual_selection({ transient = true })
      end,
      mode = "x",
      desc = "Search and replace selection",
    },
  },
  config = function()
    require("grug-far").setup({
      normalModeSearch = true,
      maxSearchMatches = 500,
      -- highlight the results with TreeSitter, if available
      resultsHighlight = false,

      -- highlight the inputs with TreeSitter, if available
      inputsHighlight = false,

      startInInsertMode = false,
      folding = {
        -- whether to enable folding
        enabled = true,

        -- sets foldlevel, folds with higher level will be closed.
        -- result matche lines for each file have fold level 1
        -- set it to 0 if you would like to have the results initially collapsed
        -- See :h foldlevel
        foldlevel = 0,

        -- visual indicator of folds, see :h foldcolumn
        -- set to '0' to disable
        foldcolumn = "1",
      },
    })

    vim.api.nvim_create_autocmd("FileType", {
      group = vim.api.nvim_create_augroup("GrugFarHistoryArrows", { clear = true }),
      pattern = "grug-far",
      callback = function(ev)
        vim.keymap.set("n", "<Left>", function()
          step_grug_history(ev.buf, -1)
        end, { buffer = ev.buf, silent = true, desc = "Previous grug-far search history" })
        vim.keymap.set("n", "<Right>", function()
          step_grug_history(ev.buf, 1)
        end, { buffer = ev.buf, silent = true, desc = "Next grug-far search history" })
      end,
    })
  end,
}
