return {
  "ellisonleao/gruvbox.nvim",
  priority = 1000,
  config = function()
    local theme = require("theme")
    if theme.family ~= "gruvbox" then
      return
    end
    vim.o.background = theme.background
    require("gruvbox").setup({
      contrast = theme.contrast,
      transparent_mode = true,
      invert_tabline = false,
      terminal_colors = true,
    })
    vim.cmd.colorscheme("gruvbox")
  end,
}
