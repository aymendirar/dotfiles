local parsers = {
  "c",
  "cpp",
  "lua",
  "vim",
  "markdown",
  "markdown_inline",
  "typescript",
  "javascript",
  "svelte",
  "css",
  "python",
  "yaml",
  "sql",
  "racket",
  "proto",
  "nginx",
  "ruby",
  "go",
  "rust",
  "terraform",
  "json",
  "java",
}

local max_filesize = 100 * 1024
local max_review_highlight_size = 1024 * 1024

local function buffer_size(bufnr)
  -- diff snapshots have virtual names and cannot be measured with fs_stat.
  return vim.api.nvim_buf_get_offset(bufnr, vim.api.nvim_buf_line_count(bufnr))
end

local function small_buffer(bufnr)
  local size = buffer_size(bufnr)
  return size >= 0 and size <= max_filesize
end

local function set_folding(bufnr)
  for _, win in ipairs(vim.fn.win_findbuf(bufnr)) do
    if vim.b[bufnr].treesitter_folds then
      vim.wo[win][0].foldexpr = "v:lua.vim.treesitter.foldexpr()"
      vim.wo[win][0].foldmethod = "expr"
    end
  end
end

return {
  {
    "nvim-treesitter/nvim-treesitter",
    branch = "main",
    build = ":TSUpdate",
    lazy = false,
    config = function()
      require("nvim-treesitter").install(parsers)

      local group = vim.api.nvim_create_augroup("TreesitterHighlight", { clear = true })
      vim.api.nvim_create_autocmd("FileType", {
        group = group,
        callback = function(args)
          local review = vim.startswith(vim.api.nvim_buf_get_name(args.buf), "gitsigns://")
          local size = buffer_size(args.buf)
          local limit = review and max_review_highlight_size or max_filesize
          if size >= 0 and size <= limit then
            local started = pcall(vim.treesitter.start, args.buf)
            vim.b[args.buf].treesitter_folds = started and size <= max_filesize
            set_folding(args.buf)
          elseif review and size > limit then
            -- some bundled filetype plugins start Tree-sitter automatically
            vim.treesitter.stop(args.buf)
            -- FileType can still enable fallback syntax later in the event.
            vim.schedule(function()
              if vim.api.nvim_buf_is_loaded(args.buf) then
                vim.bo[args.buf].syntax = "OFF"
              end
            end)
          end
        end,
      })
      vim.api.nvim_create_autocmd("BufWinEnter", {
        group = group,
        callback = function(args)
          set_folding(args.buf)
        end,
      })
    end,
  },
  {
    "nvim-treesitter/nvim-treesitter-textobjects",
    branch = "main",
    dependencies = { "nvim-treesitter/nvim-treesitter" },
    opts = {
      select = { lookahead = true },
      move = { set_jumps = true },
    },
    keys = {
      {
        "af",
        function()
          require("nvim-treesitter-textobjects.select").select_textobject("@function.outer", "textobjects")
        end,
        mode = { "x", "o" },
        desc = "Around function",
      },
      {
        "if",
        function()
          require("nvim-treesitter-textobjects.select").select_textobject("@function.inner", "textobjects")
        end,
        mode = { "x", "o" },
        desc = "Inside function",
      },
      {
        "aa",
        function()
          require("nvim-treesitter-textobjects.select").select_textobject("@parameter.outer", "textobjects")
        end,
        mode = { "x", "o" },
        desc = "Around argument",
      },
      {
        "ia",
        function()
          require("nvim-treesitter-textobjects.select").select_textobject("@parameter.inner", "textobjects")
        end,
        mode = { "x", "o" },
        desc = "Inside argument",
      },
      {
        "]m",
        function()
          require("nvim-treesitter-textobjects.move").goto_next_start("@function.outer", "textobjects")
        end,
        mode = { "n", "x", "o" },
        desc = "Next function",
      },
      {
        "[m",
        function()
          require("nvim-treesitter-textobjects.move").goto_previous_start("@function.outer", "textobjects")
        end,
        mode = { "n", "x", "o" },
        desc = "Previous function",
      },
    },
  },
  {
    "nvim-treesitter/nvim-treesitter-context",
    event = "VeryLazy",
    opts = {
      on_attach = small_buffer,
      enable = true, -- Enable this plugin (Can be enabled/disabled later via commands)
      -- context is recomputed on every cursor move, so cap how much of it can be
      -- rendered; unlimited means deeply nested code repaints a lot of lines
      max_lines = 3, -- How many lines the window should span. Values <= 0 mean no limit.
      trim_scope = "outer", -- Which context lines to discard if `max_lines` is exceeded. Choices: 'inner', 'outer'
      patterns = { -- Match patterns for TS nodes. These get wrapped to match at word boundaries.
        -- For all filetypes
        -- Note that setting an entry here replaces all other patterns for this entry.
        -- By setting the 'default' entry below, you can control which nodes you want to
        -- appear in the context window.
        default = {
          "class",
          "function",
          "method",
          -- 'for', -- These won't appear in the context
          -- 'while',
          -- 'if',
          -- 'switch',
          -- 'case',
        },
        -- Example for a specific filetype.
        -- If a pattern is missing, *open a PR* so everyone can benefit.
        --   rust = {
        --       'impl_item',
        --   },
      },
      exact_patterns = {
        -- Example for a specific filetype with Lua patterns
        -- Treat patterns.rust as a Lua pattern (i.e "^impl_item$" will
        -- exactly match "impl_item" only)
        -- rust = true,
      },

      -- [!] The options below are exposed but shouldn't require your attention,
      --     you can safely ignore them.

      zindex = 20, -- The Z-index of the context window
      mode = "cursor", -- Line used to calculate context. Choices: 'cursor', 'topline'
      separator = nil, -- Separator between context and content. Should be a single character string, like '-'.
    },
  },
}
