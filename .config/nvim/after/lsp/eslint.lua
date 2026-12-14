local lsp = require("util.lsp")

return {
  -- @see https://github.com/kyoh86/dotfiles/blob/0fafb25ec68ea9027b5373fbf82f66ed5d3b5fd1/nvim/lsp/denols.lua#L27-L34
  root_dir = function(bufnr, callback)
    local found_dirs = vim.fs.find({
      "eslint.config.js",
      "eslint.config.cjs",
      "eslint.config.mjs",
      "eslint.config.ts",
      "eslint.config.mts",
      "eslint.config.cts",
      ".eslintrc",
      ".eslintrc.js",
      ".eslintrc.cjs",
      ".eslintrc.mjs",
      ".eslintrc.json",
      ".eslintrc.yml",
      ".eslintrc.yaml",
    }, {
      upward = true,
      path = vim.fs.dirname(vim.fs.normalize(vim.api.nvim_buf_get_name(bufnr))),
    })
    if #found_dirs > 0 then
      return callback(vim.fs.dirname(found_dirs[1]))
    end
  end,
  -- nvim-lspconfig が vim.uri_from_fname から移行するまで、初期化時の URI を再利用する。
  before_init = function(params, config)
    if config.root_dir then
      config.settings.workspaceFolder = {
        uri = params.rootUri,
        name = vim.fn.fnamemodify(config.root_dir, ":t"),
      }
    end
  end,
  on_attach = lsp.on_attach_with_enable_format,
}
