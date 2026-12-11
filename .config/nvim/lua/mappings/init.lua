local map = vim.api.nvim_set_keymap
local options = { noremap = true, silent = true }

vim.g.mapleader = " "

-- visual mode remappings
map("v", "<S-Tab>", "<", options)
vim.keymap.set("v", "J", ":m '>+1<CR>gv=gv")
vim.keymap.set("v", "K", ":m '<-2<CR>gv=gv")

vim.keymap.set("v", "<C-u>", ":Gitsigns reset_hunk<CR>")

-- insert mode remappings
map("i", "jj", "<Esc>", options)
map("i", "JJ", "<Esc>", options)

-- vim.keymap.set("i", "<Tab>", function()
--   if vim.fn.pumvisible() == 1 then
--     return "<C-n>"
--   end
-- end, { expr = true })
-- vim.keymap.set("i", "<S-Tab>", function()
--   if vim.fn.pumvisible() == 1 then
--     return "<C-p>"
--   end
-- end, { expr = true })

-- normal mode remappings
-- movement
-- map("n", "<S-tab>", "<<", options)
-- map("n", "<tab>", ">>", options) this messes w <C-I>, <C-O> :(

map("n", "j", "jzz", options)
map("n", "k", "kzz", options)
map("n", "<C-d>", "<C-d>zz", options)
map("n", "<C-u>", "<C-u>zz", options)
map("n", "gg", "ggzz", options)
map("n", "G", "Gzz", options)
map("n", "<C-n>", ":cnext<CR>", options)
map("n", "<C-p>", ":cprev<CR>", options)
map("n", "<C-o>", "<C-o>zz", options)
map("n", "<C-i>", "<C-i>zz", options)
vim.keymap.set("n", "n", "nzzzv")
vim.keymap.set("n", "N", "Nzzzv")

vim.keymap.set("n", "-", "<CMD>Oil<CR>", { desc = "Open parent directory" })

map("n", "<leader>h", "<C-w>h", options)
map("n", "<leader>l", "<C-w>l", options)
map("n", "<leader>j", "<C-w>j", options)
map("n", "<leader>k", "<C-w>k", options)

map("n", "<leader>qt", ":tabclose<CR>", options)

map("n", "<leader>n", "^", options)
map("n", "<leader>w", ":w<CR>", options)
map("n", "<leader>a", ":wa<CR>", options)
map("n", "<leader>q", ":q<CR>", options)
map("n", "Y", "y$", options)
map("n", "<leader>cp", ":let @+ = expand('%:.')<CR>", options) -- copy relative file path
map("n", "<leader>cf", ":let @+ = expand('%:p')<CR>", options) -- copy full file path

vim.keymap.set("n", "J", "mzJ`z")

vim.keymap.set("n", "<leader>res", "<cmd>lsp restart<CR>", { desc = "Restart LSP" })

-- plugin remappings
map("n", "<C-t>", "<cmd>ToggleTerm direction=float<CR>", options)
map("t", "<C-t>", "<cmd>ToggleTerm<CR>", options)
map("t", "<esc>", [[<C-\><C-n>]], options)
map("n", "<leader>u", ":BufferLineCyclePrev<CR>", options)
map("n", "<leader>i", ":BufferLineCycleNext<CR>", options)
map("n", "<leader>ql", ":BufferLineCloseRight<CR>:e<CR>", options)
map("n", "<leader>qh", ":BufferLineCloseLeft<CR>:e<CR>", options)
map("n", "<leader>qx", ":BufferLineCloseLeft<CR>:e<CR>:BufferLineCloseRight<CR>:e<CR>", options)
map("n", "<C-h>", ":BufferLineMovePrev<CR>", options)
map("n", "<C-l>", ":BufferLineMoveNext<CR>", options)

map("n", "<leader>ts", ":Neotree toggle reveal<CR>", options)
map("n", "<leader>tr", ":Neotree reveal<CR>", options)

vim.keymap.set("n", "<leader>gs", function()
  require("pr_review").git_status()
end, { desc = "Browse Git status or review changes" })
vim.keymap.set("n", "<leader>rp", function()
  require("pr_review").pick()
end, { desc = "Pick one of my pull requests" })
vim.keymap.set("n", "<leader>pr", function()
  require("pr_review").pick("grouped")
end, { desc = "Pick one of my PRs by stack" })
vim.keymap.set("n", "<leader>prs", function()
  require("pr_review").pick("stack")
end, { desc = "Pick a PR in the current stack" })
vim.keymap.set("n", "<leader>prg", function()
  require("pr_review").pick("search")
end, { desc = "Search GitHub pull requests" })
vim.keymap.set("n", "<leader>prq", "<cmd>ReviewExit<CR>", { desc = "Leave review for the default worktree" })
vim.keymap.set("n", "<leader>prt", function()
  require("pr_review").toggle_test_files()
end, { desc = "Toggle test files in the review" })
vim.keymap.set("n", "<leader>prm", function()
  require("pr_review_state").mark()
end, { desc = "Toggle the current file's review mark" })
vim.keymap.set("n", "<leader>prn", function()
  require("pr_review_state").next_unread()
end, { desc = "Jump to the next unread review file" })
vim.keymap.set("n", "<leader>pr[", function()
  require("pr_review").stack_step(true)
end, { desc = "Open the parent PR in the stack" })
vim.keymap.set("n", "<leader>pr]", function()
  require("pr_review").stack_step(false)
end, { desc = "Open the next PR in the stack" })
vim.keymap.set("n", "<leader>rd", function()
  require("pr_review").diff(false)
end, { desc = "Review pull request diff" })
vim.keymap.set("n", "<leader>rD", function()
  require("pr_review").diff(true)
end, { desc = "Review stack diff" })
vim.keymap.set("n", "<leader>o", function()
  require("pr_review").open_file()
end, { desc = "Open review file or return to its diff pane" })

vim.api.nvim_create_user_command("ReviewPR", function(opts)
  require("pr_review").review_pr(opts.args)
end, { nargs = "?", desc = "Review a GitHub pull request" })
vim.api.nvim_create_user_command("ReviewExit", function()
  require("pr_review").exit()
end, { desc = "Leave review and open the default worktree" })
vim.api.nvim_create_user_command("ReviewBase", function(opts)
  require("pr_review").review_base(opts.args)
end, {
  nargs = 1,
  desc = "Review changes against a Git ref",
  complete = function(arglead)
    return require("git_changed_grep").complete_refs(arglead)
  end,
})

map("n", "<leader>e", ":lua vim.diagnostic.open_float(nil, {focus=false})<CR>", options)

map("n", "<leader>gl", ":GitConflictListQf<CR>", options)
map("n", "<leader>gt", ":GitConflictChooseTheirs<CR>", options)
map("n", "<leader>go", ":GitConflictChooseOurs<CR>", options)
map("n", "<leader>gm", ":GitConflictChooseBoth<CR>", options)

map("n", "<leader>sf", ":set filetype=", {})

map("n", "<leader>za", "zR", {})
map("n", "<leader>zc", "zM", {})
if vim.fn.has("nvim-0.12") == 1 then
  vim.keymap.set("n", "<leader>U", "<cmd>Undotree<cr>", { desc = "Toggle undo tree" })
end
