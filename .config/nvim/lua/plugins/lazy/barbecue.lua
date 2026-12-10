-- navic can't support multiple LSPs on the same buffer, so silence the errors
vim.g.navic_silence = true

return {
  "utilyre/barbecue.nvim",
  event = "VeryLazy",
  name = "barbecue",
  version = "*",
  dependencies = {
    "SmiteshP/nvim-navic",
    "nvim-tree/nvim-web-devicons", -- optional dependency
  },
  opts = function()
    local normal = vim.api.nvim_get_hl(0, { name = "Normal", link = false })
    return {
      theme = {
        normal = { fg = normal.fg, bg = normal.bg or "NONE" },
      },
    }
  end,
}
