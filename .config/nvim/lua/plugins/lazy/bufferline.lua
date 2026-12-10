return {
  "akinsho/bufferline.nvim",
  -- version = "v3.*",
  event = "VeryLazy",
  dependencies = { "nvim-tree/nvim-web-devicons" },
  config = function()
    local highlights = {}
    if require("theme").family == "catppuccin" then
      highlights = require("catppuccin.groups.integrations.bufferline").get()()
    end

    require("bufferline").setup({
      options = {
        mode = "buffers",
      },
      highlights = highlights,
    })
    require("theme").apply_bufferline()
  end,
}
