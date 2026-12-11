# Neovim feature guide

[written with AI]

Press Space for the leader key and comma for the local leader. Press `<leader>?`
to see the shortcuts available in the current buffer.

## Review a PR or stack

1. Press `<leader>pr` to list your open PRs grouped by stack, or `<leader>prs`
   to browse the current PR's parents and descendants. Pick one
   with Enter to review it in place of the current tab. The diff starts at the
   merge base with the PR's GitHub target branch. Run `:pwd` to see the
   Worktrunk checkout path.
2. Press `<leader>rd` to reopen the PR diff. Open the top
   PR and press `<leader>rD` to see the whole stack against the default branch.
3. Use `Ctrl+n` and `Ctrl+p` to move between changed files. From a diff, press
   `<leader>o` to open the file in the checkout and use LSP navigation there.

Use the mouse wheel over either diff pane to scroll both panes together.
Press `<leader>prt` to hide or restore test files in the diff tree and file
navigation.

Press `<leader>prg` to search open, merged, and closed PRs in the repository by
number, GitHub PR link, or search query. The picker can open a review worktree
from a closed PR's saved head after its branch is deleted.

Run `:ReviewPR` to refresh the current PR's GitHub revisions, or
`:ReviewPR 123` to review a specific PR. For a regular branch, run
`:ReviewBase origin/main` to choose a comparison.

Press `<leader>prq` or run `:ReviewExit` to leave the diff and return to
normal editing in the repository's default-branch worktree.

## Search your branch

1. Press `<leader>sc` to search changes against the active review base, or the
   default branch when no review is active. It starts by showing changed lines.
2. Type a query such as `retry -- *.go` to search the changed files and limit
   matches to Go files.
3. Press `<M-q>` to send the results to quickfix, then open them with `:copen`.

Use `Ctrl+n` and `Ctrl+p` to move down and up in search pickers.

The picker includes committed branch changes, staged and unstaged edits, and
untracked files Git does not ignore. It skips deleted files and entries such as
`node_modules` and `.DS_Store`.

Use `:GrepChanged origin/main` to choose a base explicitly, or press
`<leader>sC` to choose one from a prompt. For a whole-project search, press
`<leader>sg`. Use `<leader>sh` to reuse a query from search history.

## Trace a symbol

- Put the cursor on a symbol and press `gr` to preview its references. Press
  `<leader>sH` to replay a reference search from an earlier session.
- Press `<leader>ci` to find callers or `<leader>co` to find callees. The
  attached language server must support call hierarchy.
- Press `<leader>ss` to browse symbols in the current file. Press
  `<leader>sS` to search the workspace. The workspace picker can show document
  symbols when the initial workspace query is empty.
- Press `<leader>rn` to rename a symbol or `<leader>ca` to open code actions.
- Signature help appears while you type arguments. Press `<C-k>` in Normal mode
  to request it on demand. On Neovim 0.12 or later, press `<leader>res` to
  restart attached language servers.

## Edit a match, argument, or older revision

- To replace text across files, select the text in Visual mode and press
  `<leader>sW`. Enter the replacement, review the matches, then press `,r` in
  the search panel to apply. Press `<leader>sp` to start with an empty query.
- Use `vif` to select a function body, `cia` to change an argument, and
  `]m` or `[m` to move between functions where Tree-sitter supports the file.
- Use `saiw"` to quote the word under the cursor. Use `sr"'` to change double
  quotes to single quotes.
- On Neovim 0.12 or later, press `<leader>U` or run `:Undotree` to browse older
  revisions. Undo history survives across sessions for saved files.

## Format Ruby and Svelte

Press `<leader>fw` to format and save. Select text in Visual mode first to
format a range. Run `:ConformInfo` to see which formatters are available.

- In a Ruby project with `sorbet/config`, Neovim starts Sorbet through Bundler.
  Other Ruby projects use Ruby LSP when it is available. For formatting, the
  project's lockfile selects StandardRB or RuboCop, in that order.
- Open a `.svelte` file in a Svelte project to use Tree-sitter highlighting
  and the Svelte language server. For formatting, make Prettier and its Svelte
  plugin available in the project. Use `:checkhealth vim.lsp` to check the attached
  language server.

## Navigate files

Press `<leader>p` to find a file by name. To see the current file in Neo-tree,
press `<leader>tr`. With the cursor on a directory in the tree, press
`<leader>z` to expand or collapse its descendants.

Inside Neo-tree, press `c` or `m` to copy or move a file using a relative
path. On macOS, `o` opens the selected item and `d` sends it to Trash if the
`trash` command is installed.
