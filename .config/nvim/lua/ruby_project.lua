local M = {}

function M.root(bufnr)
  return vim.fs.root(bufnr, { "Gemfile", "gems.rb", ".git" })
end

function M.uses_sorbet(root)
  return vim.fn.filereadable(vim.fs.joinpath(root, "sorbet/config")) == 1
end

function M.bundle_has(root, gem)
  for _, lockfile in ipairs({ "Gemfile.lock", "gems.locked" }) do
    local path = vim.fs.joinpath(root, lockfile)
    if vim.fn.filereadable(path) == 1 then
      for _, line in ipairs(vim.fn.readfile(path)) do
        if vim.startswith(line, "    " .. gem .. " (") then
          return true
        end
      end
    end
  end
  return false
end

return M
