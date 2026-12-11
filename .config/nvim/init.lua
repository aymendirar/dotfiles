require("settings")
require("autocmds")
require("mappings")
require("plugins")

if vim.fn.has("nvim-0.12") == 1 then
  vim.cmd.packadd("nvim.undotree")
end

require("lsp")
