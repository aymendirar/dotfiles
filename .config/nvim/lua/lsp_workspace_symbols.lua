local M = {}

local function format_symbol_items(items, opts)
  local make_entry = require("fzf-lua.make_entry")
  local utils = require("fzf-lua.utils")
  local entries = {}

  for _, item in ipairs(items) do
    local symbol = item.text or ""
    local entry_item = {
      filename = item.filename,
      lnum = item.lnum,
      col = item.col,
    }
    local entry0 = make_entry.lcol(entry_item, opts)
    local entry1 = make_entry.file(entry0, opts)
    if entry1 then
      local align = 48 + utils.ansi_escseq_len(symbol)
      if align > #symbol then
        symbol = symbol .. string.rep(" ", align - #symbol)
      end
      entries[#entries + 1] = symbol .. utils.nbsp .. entry1
    end
  end

  return entries
end

local function fetch_workspace_symbols(bufnr, query, opts)
  local results = vim.lsp.buf_request_sync(bufnr, "workspace/symbol", { query = query }, 2000)
  if not results then
    return {}
  end

  local entries = {}
  for client_id, response in pairs(results) do
    if response.result and #response.result > 0 then
      local client = vim.lsp.get_client_by_id(client_id)
      local encoding = client and client.offset_encoding or "utf-16"
      local items = vim.lsp.util.symbols_to_items(response.result, bufnr, encoding)
      vim.list_extend(entries, format_symbol_items(items, opts))
    end
  end
  return entries
end

local function fetch_document_symbols(bufnr, winid, opts)
  local results = vim.lsp.buf_request_sync(bufnr, "textDocument/documentSymbol", function(client)
    return vim.lsp.util.make_position_params(winid, client.offset_encoding)
  end, 2000)
  if not results then
    return {}
  end

  local entries = {}
  for client_id, response in pairs(results) do
    if response.result and #response.result > 0 then
      local client = vim.lsp.get_client_by_id(client_id)
      local encoding = client and client.offset_encoding or "utf-16"
      local items = vim.lsp.util.symbols_to_items(response.result, bufnr, encoding)
      vim.list_extend(entries, format_symbol_items(items, opts))
    end
  end
  return entries
end

function M.pick(user_opts)
  local bufnr = vim.api.nvim_get_current_buf()
  local winid = vim.api.nvim_get_current_win()
  local clients = vim.lsp.get_clients({ bufnr = bufnr })
  if #clients == 0 then
    vim.notify("No LSP client attached to this buffer.", vim.log.levels.WARN)
    return
  end

  local ws_clients = vim.lsp.get_clients({ bufnr = bufnr, method = "workspace/symbol" })
  local doc_clients = vim.lsp.get_clients({ bufnr = bufnr, method = "textDocument/documentSymbol" })
  if #ws_clients == 0 and #doc_clients == 0 then
    vim.notify("Attached LSP does not support workspace or document symbols.", vim.log.levels.WARN)
    return
  end

  local config = require("fzf-lua.config")
  local core = require("fzf-lua.core")
  local utils = require("fzf-lua.utils")

  local opts = config.normalize_opts(
    vim.tbl_deep_extend("force", {
      prompt = "Workspace Symbols> ",
      exec_empty_query = true,
      cwd = utils.cwd(),
    }, user_opts or {}),
    "lsp.workspace_symbols"
  )
  if not opts then
    return
  end
  opts = core.set_fzf_field_index(opts)

  return core.fzf_live(function(args)
    local query = (args and args[1]) or ""
    if query == "" then
      local entries = #ws_clients > 0 and fetch_workspace_symbols(bufnr, "", opts) or {}
      if #entries == 0 and #doc_clients > 0 then
        entries = fetch_document_symbols(bufnr, winid, opts)
      end
      return entries
    end
    if #ws_clients > 0 then
      return fetch_workspace_symbols(bufnr, query, opts)
    end
    return fetch_document_symbols(bufnr, winid, opts)
  end, opts)
end

return M
