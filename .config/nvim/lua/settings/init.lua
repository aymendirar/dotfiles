local set = vim.opt
local raw_set = vim.api.nvim_command

-- lua settings
set.guicursor = ""
set.termguicolors = true
-- give floating windows a border unless a plugin explicitly chooses another style
set.winborder = "rounded"
set.hidden = true
set.number = true
set.tabstop = 2
set.shiftwidth = 2
set.autoindent = true
set.expandtab = true

set.hlsearch = true
set.incsearch = true
set.ignorecase = true
set.smartcase = true

set.splitbelow = true
set.splitright = true
set.wrap = true
set.mouse = "a"

set.scrolloff = 12
set.scrollbind = false
set.fileencoding = "utf-8"
set.undofile = true
set.updatetime = 250
set.confirm = true

set.cursorline = false

-- raw settings

raw_set("set clipboard=unnamedplus")
raw_set("set foldlevel=99")
raw_set("set signcolumn=yes")
raw_set("set laststatus=3")

vim.cmd.packadd("nvim.undotree")

vim.g.maplocalleader = ","

vim.cmd(":set fillchars+=vert:┃")
vim.api.nvim_set_hl(0, "LineNr", { fg = "#737994" })
vim.api.nvim_set_hl(0, "GitSignsCurrentLineBlame", { fg = "#737994" })

-- remote linux sessions may omit SSH_TTY, but their clipboard belongs to the
-- attached terminal rather than a clipboard tool on the remote host.
-- paste stays on the unnamed register because osc52 reads require the terminal
-- to allow clipboard queries, and nvim blocks waiting on ones that never answer
if vim.env.SSH_TTY or vim.uv.os_uname().sysname == "Linux" then
  local osc52 = require("vim.ui.clipboard.osc52")
  local function paste()
    return vim.split(vim.fn.getreg("") or "", "\n")
  end

  vim.g.clipboard = {
    name = "OSC 52",
    copy = { ["+"] = osc52.copy("+"), ["*"] = osc52.copy("*") },
    paste = { ["+"] = paste, ["*"] = paste },
  }
end
