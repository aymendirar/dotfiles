local M = {
  name = "gruvbox-dark",
  border = "#458588",
}

M.family = M.name:match("^(%w+)%-")
M.flavour = M.name:gsub("^catppuccin%-", "")
M.background = (M.name == "catppuccin-latte" or M.name:match("^gruvbox%-light")) and "light" or "dark"
M.contrast = M.name:match("^gruvbox%-%w+%-(%w+)$") or ""

function M.apply_bufferline()
  for name in pairs(vim.api.nvim_get_hl(0, {})) do
    if name:match("^BufferLine") then
      local highlight = vim.api.nvim_get_hl(0, { name = name, link = false })
      highlight.bg = nil
      highlight.ctermbg = nil
      highlight.reverse = nil
      vim.api.nvim_set_hl(0, name, highlight)
    end
  end
end

function M.apply()
  local blue = vim.api.nvim_get_hl(0, { name = "Directory", link = false }).fg
  local comment = vim.api.nvim_get_hl(0, { name = "Comment", link = false }).fg
  local highlights = {
    FloatBorder = { fg = M.border },
    WinSeparator = { link = "FloatBorder" },
    VertSplit = { link = "FloatBorder" },
    NormalFloat = { link = "Normal" },
    StatusLine = { link = "Normal" },
    StatusLineNC = { fg = comment, bg = "NONE" },
    WinBar = { link = "Normal" },
    WinBarNC = { link = "Normal" },
    TabLine = { bg = "NONE" },
    TabLineFill = { bg = "NONE" },
    TabLineSel = { link = "Normal" },
    NeoTreeNormal = { link = "Normal" },
    NeoTreeNormalNC = { link = "Normal" },
    NeoTreeTitleBar = { fg = blue, bg = "NONE" },
    NeoTreeStatusLineNC = { link = "StatusLineNC" },
    BlinkCmpDocBorder = { link = "FloatBorder" },
    BlinkCmpMenuBorder = { link = "FloatBorder" },
    BlinkCmpSignatureHelpBorder = { link = "FloatBorder" },
    BlinkCmpMenu = { link = "Normal" },
    BlinkCmpDoc = { link = "Normal" },
    BlinkCmpSignatureHelp = { link = "Normal" },
    Pmenu = { link = "Normal" },
    FzfLuaNormal = { link = "Normal" },
    FzfLuaPreviewNormal = { link = "Normal" },
    FzfLuaBorder = { link = "FloatBorder" },
    LazyGitBorder = { link = "FloatBorder" },
    NeoTreeFloatBorder = { link = "FloatBorder" },
    TelescopeNormal = { link = "Normal" },
    TelescopePromptNormal = { link = "Normal" },
    TelescopePreviewNormal = { link = "Normal" },
    TelescopeResultsNormal = { link = "Normal" },
    TelescopeBorder = { link = "FloatBorder" },
    LineNr = { fg = comment },
    GitSignsCurrentLineBlame = { fg = comment, italic = true },
  }
  for name, highlight in pairs(highlights) do
    vim.api.nvim_set_hl(0, name, highlight)
  end
  for _, name in ipairs({ "Type", "Function", "@type.builtin", "@parameter" }) do
    local highlight = vim.api.nvim_get_hl(0, { name = name, link = false })
    highlight.bold = true
    highlight.italic = true
    vim.api.nvim_set_hl(0, name, highlight)
  end
  M.apply_bufferline()
end

function M.reload()
  package.loaded.theme = nil
  local selected = require("theme")
  local config = vim.fn.stdpath("config") .. "/lua/plugins/lazy/"
  local plugin = selected.family == "catppuccin" and "catppuccin" or "gruvbox.nvim"
  vim.opt.rtp:prepend(vim.fn.stdpath("data") .. "/lazy/" .. plugin)
  dofile(config .. selected.family .. ".lua").config()
  if package.loaded.barbecue then
    require("barbecue").setup(dofile(config .. "barbecue.lua").opts())
  end
  if package.loaded.lualine then
    local statusline = dofile(config .. "lualine.lua")
    statusline.config(nil, statusline.opts)
  end
  if package.loaded.bufferline then
    dofile(config .. "bufferline.lua").config()
  end
  return selected.name
end

vim.api.nvim_create_autocmd("ColorScheme", {
  group = vim.api.nvim_create_augroup("PersonalTheme", { clear = true }),
  callback = M.apply,
})

return M
