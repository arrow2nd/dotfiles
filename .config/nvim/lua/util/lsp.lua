local M = {}

local augroup = vim.api.nvim_create_augroup("LspFormatting", {})

-- ESLint は接続後に整形機能を登録するため、保存時に対応状況を確認する
M.on_attach_with_enable_format = function(_, bufnr)
  if #vim.api.nvim_get_autocmds({ group = augroup, buffer = bufnr }) > 0 then
    return
  end

  vim.api.nvim_create_autocmd("BufWritePre", {
    group = augroup,
    buffer = bufnr,
    callback = function()
      for _, name in ipairs({ "biome", "eslint" }) do
        local client = vim.lsp.get_clients({
          bufnr = bufnr,
          name = name,
          method = "textDocument/formatting",
        })[1]
        if client then
          vim.lsp.buf.format({ bufnr = bufnr, id = client.id, async = false, timeout_ms = 5000 })
          return
        end
      end
    end,
  })
end

-- 共通のon_init
M.on_init = function(client, _)
  if client.server_capabilities then
    -- Semantic token を有効にすると色がいっぱいになるので切る
    client.server_capabilities.semanticTokensProvider = false
  end
end

-- フォーマットを無効
M.on_init_with_disable_format = function(client, _)
  M.on_init(client, _)
  client.server_capabilities.documentFormattingProvider = false
end

return M
