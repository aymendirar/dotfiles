local exclude_patterns = { ".git", "node_modules", ".DS_Store" }
local search_opts = "--hidden "
  .. table.concat(
    vim.tbl_map(function(pattern)
      return ("-g '!%s'"):format(pattern)
    end, exclude_patterns),
    " "
  )

local function project_root()
  return vim.fs.root(0, ".git") or vim.fn.getcwd()
end

local grep_history = vim.fn.stdpath("data") .. "/fzf_grep_history"

local function live_grep(query, cwd)
  require("fzf-lua").live_grep({
    cwd = cwd,
    search = query,
    no_esc = true,
    fzf_opts = { ["--history"] = grep_history },
  })
end

local function search_history()
  if vim.fn.filereadable(grep_history) == 0 then
    vim.notify("No project search history yet.")
    return
  end

  local queries = {}
  local seen = {}
  for query in vim.iter(vim.fn.readfile(grep_history)):rev() do
    if query ~= "" and not seen[query] then
      queries[#queries + 1] = query
      seen[query] = true
    end
  end
  if #queries == 0 then
    vim.notify("No project search history yet.")
    return
  end

  local cwd = project_root()
  require("fzf-lua").fzf_exec(queries, {
    prompt = "Search history> ",
    fzf_opts = { ["--scheme"] = "history", ["--no-multi"] = true },
    actions = {
      enter = function(selected)
        live_grep(selected[1], cwd)
      end,
    },
  })
end

return {
  "ibhagwan/fzf-lua",
  dependencies = { "nvim-tree/nvim-web-devicons" },
  init = function()
    vim.api.nvim_create_user_command("GrepChanged", function(cmd_opts)
      local base = vim.trim(cmd_opts.args or "")
      local cwd, active_base = require("pr_review").grep_context()
      require("git_changed_grep").live_grep({
        cwd = cwd,
        base = base ~= "" and base or active_base,
        exclude = exclude_patterns,
        history = grep_history,
      })
    end, {
      nargs = "?",
      desc = "Live grep in files changed since merge base (optional base ref)",
      complete = function(arglead)
        return require("git_changed_grep").complete_refs(arglead)
      end,
    })
  end,
  keys = {
    {
      "<leader>p",
      function()
        local cwd = project_root()
        vim.cmd("Neotree close")
        require("fzf-lua").files({ cwd = cwd })
      end,
      desc = "Find project files",
    },
    {
      "<leader>sg",
      function()
        live_grep(nil, project_root())
      end,
      desc = "Grep project",
    },
    {
      "<leader>sc",
      function()
        local cwd, base = require("pr_review").grep_context()
        require("git_changed_grep").live_grep({
          cwd = cwd,
          base = base,
          exclude = exclude_patterns,
          history = grep_history,
        })
      end,
      desc = "Grep changed files against the review base",
    },
    {
      "<leader>sC",
      function()
        require("git_changed_grep").live_grep_prompt({
          exclude = exclude_patterns,
          history = grep_history,
        })
      end,
      desc = "Grep changed files since base ref",
    },
    {
      "<leader>sw",
      function()
        local query = require("fzf-lua.utils").rg_escape_cword(vim.fn.expand("<cword>"))
        live_grep(query, project_root())
      end,
      desc = "Search project for word under cursor",
    },
    {
      "<leader>sw",
      function()
        local utils = require("fzf-lua.utils")
        live_grep(utils.rg_escape(utils.get_visual_selection()), project_root())
      end,
      mode = "x",
      desc = "Search project for selection",
    },
    { "<leader>sh", search_history, desc = "Browse project search history" },
    {
      "<leader>sH",
      function()
        require("lsp_reference_history").pick()
      end,
      desc = "Browse LSP reference history",
    },
    { "<leader>sr", "<cmd>FzfLua resume<cr>", desc = "Resume last search" },
    { "<leader>sb", "<cmd>FzfLua buffers<cr>", desc = "Find open buffers" },
    { "<leader>ss", "<cmd>FzfLua lsp_document_symbols<cr>", desc = "Find document symbols" },
    {
      "<leader>sS",
      function()
        require("lsp_workspace_symbols").pick()
      end,
      desc = "Find workspace symbols",
    },
    {
      "<leader>ci",
      function()
        require("lsp_call_hierarchy").incoming()
      end,
      desc = "LSP incoming calls",
    },
    {
      "<leader>co",
      function()
        require("lsp_call_hierarchy").outgoing()
      end,
      desc = "LSP outgoing calls",
    },
    { "<leader>d", "<cmd>FzfLua diagnostics_workspace<cr>", desc = "Find diagnostics" },
    { "<leader>sq", "<cmd>FzfLua quickfix<cr>", desc = "Find quickfix entries" },
  },
  opts = {
    winopts = { backdrop = false },
    keymap = {
      fzf = { true, ["ctrl-n"] = "down", ["ctrl-p"] = "up" },
    },
    files = {
      cmd = "rg --files " .. search_opts,
      fzf_opts = {
        ["--history"] = vim.fn.stdpath("data") .. "/fzf_files_hist",
      },
    },
    grep = {
      rg_opts = "--column --line-number --no-heading --color=always --smart-case " .. search_opts,
    },
  },
}
