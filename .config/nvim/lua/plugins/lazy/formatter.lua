local project = require("ruby_project")

local function ruby_formatters(bufnr)
  local root = project.root(bufnr)
  if root and vim.fn.executable("bundle") == 1 then
    if project.bundle_has(root, "standard") then
      return { "standardrb" }
    end
    if project.bundle_has(root, "rubocop") then
      return { "rubocop" }
    end
  end
  return {}
end

local function bundle_formatter(name)
  return {
    command = "bundle",
    prepend_args = { "exec", name },
    cwd = function(_, ctx)
      return project.root(ctx.buf)
    end,
    require_cwd = true,
  }
end

return {
  "stevearc/conform.nvim",
  cmd = "ConformInfo",
  keys = {
    {
      "<leader>fw",
      function()
        require("conform").format({ timeout_ms = 3000 }, function(err)
          if not err then
            vim.cmd.update()
          end
        end)
      end,
      mode = { "n", "x" },
      desc = "Format and write",
    },
  },
  opts = {
    formatters_by_ft = {
      lua = { "stylua" },
      c = { "clang-format" },
      cpp = { "clang-format" },
      python = { "black" },
      html = { "prettier" },
      css = { "prettier" },
      svelte = { "prettier" },
      javascript = { "prettier" },
      javascriptreact = { "prettier" },
      json = { "prettier" },
      typescript = { "prettier" },
      typescriptreact = { "prettier" },
      rust = { "rustfmt" },
      markdown = { "prettier" },
      haskell = { "stylish-haskell" },
      go = { "gofmt" },
      ruby = ruby_formatters,
      yaml = { "prettier" },
      ["*"] = { "trim_whitespace" },
    },
    formatters = {
      trim_whitespace = {
        format = function(_, ctx, lines, callback)
          local first = ctx.range and ctx.range.start[1] or 1
          lines = vim.list_extend({}, lines)
          local last = ctx.range and ctx.range["end"][1] or #lines
          for index = first, last do
            lines[index] = lines[index]:gsub("%s+$", "")
          end
          callback(nil, lines)
        end,
      },
      rubocop = bundle_formatter("rubocop"),
      standardrb = bundle_formatter("standardrb"),
    },
  },
}
