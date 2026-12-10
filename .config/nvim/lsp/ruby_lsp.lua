local project = require("ruby_project")

return {
  cmd = function(dispatchers, config)
    return vim.lsp.rpc.start({ "ruby-lsp" }, dispatchers, { cwd = config.root_dir })
  end,
  filetypes = { "ruby" },
  root_dir = function(bufnr, on_dir)
    local root = project.root(bufnr)
    if root and not project.uses_sorbet(root) and vim.fn.executable("ruby-lsp") == 1 then
      on_dir(root)
    end
  end,
}
