# Neovim Workflow Keybindings & Features

Leader key: `<Space>` · Local leader: `,`

---

## 1. Back / Forward (`<Left>` & `<Right>`) Across Panels

Arrow keys act as context-aware Back / Forward buttons in every panel:

| Context | `<Left>` (Back) | `<Right>` (Forward) |
| --- | --- | --- |
| `fzf-lua` file & grep pickers (`<leader>p`, `<leader>sg`, `<leader>sc`, `<leader>sC`, `<leader>sw`) | Previous query (`prev-history`) | Next query (`next-history`) |
| `fzf-lua` LSP pickers (`gr`, `<leader>ci`, `<leader>co`) | Previous LSP lookup in session | Next LSP lookup in session |
| `grug-far` search & replace panel (normal mode) | Older saved search entry | Newer saved search / restore live draft |
| Normal windows & panels (editor, Neo-tree, Trouble, quickfix) | Focus left pane (`<C-w>h`) | Focus right pane (`<C-w>l`) |

**Example:** Press `gr` on `Foo`, then `<leader>ci` on `Bar`, then `<leader>co` on `Baz`. Inside the picker, press `<Left>` twice to jump back to `Foo`'s references, then `<Right>` to step forward again.

---

## 2. Search & Files (`fzf-lua`)

All searches run from the Git project root, include hidden files, and exclude `.git`, `node_modules`, and `.DS_Store`.

| Shortcut / Command | Mode | Action |
| --- | --- | --- |
| `<leader>p` | Normal | Find project files (closes Neo-tree) |
| `<leader>sg` | Normal | Live grep across project |
| `<leader>sc` | Normal | Live grep in files changed since default branch merge base |
| `<leader>sC` | Normal | Prompt for a base ref, then live grep changed files since its merge base |
| `:GrepChanged [base_ref]` | Command | Live grep changed files (optional explicit base ref with tab-completion) |
| `<leader>sw` | Normal / Visual | Search project for word under cursor or visual selection |
| `<leader>sh` | Normal | Browse project grep history |
| `<leader>sH` | Normal | Browse persisted LSP reference (`gr`) history |
| `<leader>sr` | Normal | Resume last `fzf-lua` picker |
| `<leader>sb` | Normal | Find open buffers |
| `<leader>ss` / `<leader>sS` | Normal | Find document symbols / live workspace symbols |
| `<leader>d` | Normal | Find workspace diagnostics |
| `<leader>sq` | Normal | Find quickfix entries |

### Inside `fzf-lua` Grep Pickers
- **Glob filtering**: Append `-- <glob>` to any query (e.g. `timeout -- *.lua`, `timeout -- !*.md`, `timeout -- *.lua *.rb`).
- **Quickfix handoff**: Press `<M-q>` to send results to the quickfix list, or `<Tab>` to select multiple items and press `<CR>`.
- **Toggle fuzzy/live**: Press `<C-g>` to switch between live ripgrep and fuzzy filtering.

### Changed-Files Grep Notes & Examples
- Includes committed branch changes, staged edits, unstaged edits, and non-ignored untracked files; excludes deleted files and `.git`/`node_modules`/`.DS_Store`.
- Handles filenames with spaces and leading dashes.
- Examples:
  - Press `<leader>sc` → type `retry -- *.go` → press `<M-q>` to send matches to quickfix.
  - Run `:GrepChanged origin/main` or `:GrepChanged HEAD~3` to search changes against a specific ref.

---

## 3. LSP & Call Hierarchy

| Shortcut | Mode | Action |
| --- | --- | --- |
| `gr` | Normal | Preview LSP references (saved to `<leader>sH` history + `<Left>`/`<Right>` stack) |
| `<leader>ci` | Normal | Incoming calls picker for symbol under cursor |
| `<leader>co` | Normal | Outgoing calls picker for symbol under cursor |
| `gd` / `gD` / `gy` / `gi` | Normal | Definition / declaration / type definition / implementation |
| `K` / `<C-k>` | Normal | Hover docs / signature help |
| `gra` / `grn` | Normal | Neovim built-in LSP code action / rename |
| `<leader>res` | Normal | Restart attached LSP servers |

**Example:** Place the cursor on a function name and press `<leader>ci` to see every caller (`file:line:col: caller_name`) with a live source preview; press `<CR>` to jump to the call site. On buffers whose LSP does not support call hierarchy (e.g. `marksman`), Neovim notifies you cleanly.

---

## 4. Search & Replace (`grug-far`)

| Shortcut | Mode | Action |
| --- | --- | --- |
| `<leader>sp` | Normal | Toggle `grug-far` search & replace panel (case-insensitive `-i` prefill) |
| `<leader>sW` | Visual | Open `grug-far` prefilled with the current visual selection |
| `<Left>` / `<Right>` | Normal (in panel) | Cycle older / newer search history entries |
| `,a` / `,t` | Normal (in panel) | Save current search to history / open history window |

**Example:** Visually select an identifier, press `<leader>sW`, type a replacement, and apply. Press `<Left>` in normal mode inside the panel to recall an earlier search/replace pair.

---

## 5. Formatting, Textobjects & Surround

### Formatting (`conform.nvim`)
| Shortcut | Mode | Action |
| --- | --- | --- |
| `<leader>fw` | Normal / Visual | Format buffer or selection and save |

Automatically trims trailing whitespace and uses project-local Ruby formatters (`bundle exec standardrb` / `rubocop`) when present, alongside `stylua`, `prettier`, `gofmt`, `rustfmt`, `black`, and `clang-format`.

### Treesitter Textobjects & Motion
| Shortcut | Mode | Action |
| --- | --- | --- |
| `af` / `if` | Visual / Operator | Around / inside function (e.g. `daf`, `vif`, `yif`) |
| `aa` / `ia` | Visual / Operator | Around / inside argument (e.g. `cia`, `daa`) |
| `]m` / `[m` | Normal / Visual / Operator | Jump to next / previous function start |

### Surround (`mini.surround`)
| Shortcut | Action | Example |
| --- | --- | --- |
| `sa{motion}{char}` | Add surrounding | `saiw"` wraps word under cursor in `"..."` |
| `sd{char}` | Delete surrounding | `sd"` removes surrounding `"..."` |
| `sr{old}{new}` | Replace surrounding | `sr"'` changes `"..."` to `'...'` |

---

## 6. Neo-tree File Explorer

| Shortcut | Context | Action |
| --- | --- | --- |
| `<leader>ts` / `<leader>tr` | Global | Toggle Neo-tree / reveal current file |
| `<leader>z` | Inside Neo-tree | Recursively expand or collapse directory under cursor |
| `d` | Inside Neo-tree | Move item to macOS Trash (`trash`) |
| `o` | Inside Neo-tree | Open item with macOS `open` |
| `c` / `m` | Inside Neo-tree | Copy / move using relative paths |
