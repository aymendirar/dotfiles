return {
  "nvim-lualine/lualine.nvim",
  dependencies = { "nvim-tree/nvim-web-devicons" },
  config = function(_, opts)
    local name = "lualine.themes." .. require("theme").family
    package.loaded[name] = nil
    local theme = require(name)
    for _, mode in pairs(theme) do
      if mode.a.bg ~= "NONE" then
        mode.a.fg = mode.a.bg
      end
      for _, section in pairs(mode) do
        section.bg = "NONE"
      end
    end
    opts.options.theme = theme
    require("lualine").setup(opts)
  end,
  opts = {
    options = {
      icons_enabled = true,
      component_separators = "|",
      section_separators = { left = "", right = "" },
      disabled_filetypes = {
        statusline = {},
        winbar = {},
      },
      ignore_focus = {},
      always_divide_middle = true,
      globalstatus = false,
      refresh = {
        statusline = 1000,
        tabline = 1000,
        winbar = 1000,
      },
    },
    sections = {
      lualine_a = {
        { "mode", right_padding = 0 },
      },
      lualine_b = { "branch", "diff", "diagnostics" },
      lualine_c = { { "filename", path = 1 } },
      lualine_x = { "encoding", "filetype" },
      lualine_y = { "progress" },
      lualine_z = {
        { "location", left_padding = 0 },
      },
    },
    inactive_sections = {
      lualine_a = {},
      lualine_b = {},
      lualine_c = { "filename" },
      lualine_x = { "location" },
      lualine_y = {},
      lualine_z = {},
    },
    tabline = {},
    winbar = {},
    inactive_winbar = {},
    extensions = {
      "neo-tree"
    },

  },
}
