local M = {}

local prepare_method = "textDocument/prepareCallHierarchy"

local function open(direction, opts)
  local clients = vim.lsp.get_clients({ bufnr = 0 })
  if #clients == 0 then
    vim.notify("No LSP client attached to this buffer.", vim.log.levels.WARN)
    return
  end

  local supported = vim.lsp.get_clients({ bufnr = 0, method = prepare_method })
  if #supported == 0 then
    local names = vim.tbl_map(function(client)
      return client.name
    end, clients)
    vim.notify(
      ("Attached LSP (%s) does not support call hierarchy."):format(table.concat(names, ", ")),
      vim.log.levels.WARN
    )
    return
  end

  local picker_history = require("lsp_picker_history")
  if not opts or opts.record ~= false then
    picker_history.record(direction)
  end

  local fzf = require("fzf-lua")
  local call_opts = vim.tbl_deep_extend("force", {
    jump1 = false,
    actions = picker_history.actions(),
  }, opts or {})
  call_opts.record = nil
  if direction == "incoming" then
    return fzf.lsp_incoming_calls(call_opts)
  end
  return fzf.lsp_outgoing_calls(call_opts)
end

function M.incoming(opts)
  return open("incoming", opts)
end

function M.outgoing(opts)
  return open("outgoing", opts)
end

return M
