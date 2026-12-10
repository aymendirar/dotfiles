return {
  "catppuccin/nvim",
  name = "catppuccin",
  tag = "v1.10.0",
  priority = 1000,
  config = function()
    local theme = require("theme")
    if theme.family ~= "catppuccin" then
      return
    end
    vim.o.background = theme.background
    require("catppuccin").setup({
      flavour = theme.flavour,
      transparent_background = true,
      term_colors = true,
      styles = {
        comments = { "italic" },
        conditionals = {},
        loops = {},
        functions = {},
        keywords = {},
        strings = {},
        variables = {},
        numbers = {},
        booleans = {},
        properties = {},
        types = {},
        operators = {},
      },
      dim_inactive = {
        enabled = false,
        shade = "dark",
        percentage = 0.15,
      },
      color_overrides = {
        latte = {
          base = "#EDEFF3",
        },
      },
      integrations = {
        treesitter = true,
        treesitter_context = true,
        gitsigns = true,
        neotree = {
          enabled = true,
          show_root = true,
          transparent_panel = true,
        },
        native_lsp = {
          enabled = true,
          virtual_text = {
            errors = { "italic" },
            hints = { "italic" },
            warnings = { "italic" },
            information = { "italic" },
          },
          underlines = {
            errors = { "underline" },
            hints = { "underline" },
            warnings = { "underline" },
            information = { "underline" },
          },
        },
        telescope = {
          enabled = true,
        },
        rainbow_delimiters = true,
        mason = true,
      },
    })
    vim.cmd.colorscheme("catppuccin")
  end,
}
