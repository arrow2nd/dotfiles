return {
  {
    "arrow2nd/minai",
    priority = 1000,
    config = function()
      vim.cmd.colorscheme("minai")
    end,
  },
  {
    "nvim-treesitter/nvim-treesitter",
    branch = "main",
    build = ":TSUpdate",
    config = function()
      require("config.treesitter")
    end,
  },
  "vim-jp/vimdoc-ja",
  {
    "echasnovski/mini.nvim",
    config = function()
      require("config.mini")
    end,
  },
  {
    "ibhagwan/fzf-lua",
    config = function()
      require("config.fzf")
    end,
  },
  {
    "WataruNishimura/git-wt.nvim",
    dependencies = { "ibhagwan/fzf-lua" },
    opts = {},
  },
  {
    "akinsho/toggleterm.nvim",
    config = function()
      require("config.toggleterm")
    end,
  },
  {
    "tkmpypy/chowcho.nvim",
    config = function()
      require("config.chowcho")
    end,
  },
  { "windwp/nvim-ts-autotag", opts = {} },
  {
    "JoosepAlviste/nvim-ts-context-commentstring",
    main = "ts_context_commentstring",
    opts = { enable_autocmd = false },
  },
  {
    "numToStr/Comment.nvim",
    dependencies = { "JoosepAlviste/nvim-ts-context-commentstring" },
    config = function()
      require("Comment").setup({
        pre_hook = require("ts_context_commentstring.integrations.comment_nvim").create_pre_hook(),
      })
    end,
  },
  {
    "monaqa/dial.nvim",
    config = function()
      require("config.dial")
    end,
  },
  {
    "iamcco/markdown-preview.nvim",
    cmd = { "MarkdownPreview", "MarkdownPreviewStop", "MarkdownPreviewToggle" },
    ft = { "markdown" },
    -- XXX: 上流の lockfile を書き換えると、次回のプラグイン更新を妨げるため保存しない。
    build = "cd app && npm install --no-save --package-lock=false",
  },
  {
    "folke/sidekick.nvim",
    keys = {
      { "<c-.>", mode = { "n", "x", "i", "t" } },
      { "<leader>aa", mode = { "n", "v" } },
      { "<leader>ac", mode = { "n", "v" } },
      { "<leader>aC", mode = { "n", "v" } },
      { "<leader>ap", mode = { "n", "v" } },
      { "<leader>ab", mode = { "n", "v" } },
      { "<leader>ar", mode = { "n", "x" } },
    },
    config = function()
      require("config.sidekick")
    end,
  },
  { "esmuellert/codediff.nvim", cmd = { "CodeDiff" } },
  { "thinca/vim-qfreplace", cmd = { "Qfreplace" } },
  {
    "rhysd/git-messenger.vim",
    cmd = { "GitMessenger" },
    init = function()
      vim.g.git_messenger_floating_win_opts = { border = "single" }
    end,
  },
  {
    "mason-org/mason-lspconfig.nvim",
    dependencies = { "mason-org/mason.nvim", "neovim/nvim-lspconfig", "saghen/blink.cmp" },
    config = function()
      require("config.lsp")
    end,
  },
  {
    "saghen/blink.cmp",
    version = "1.*",
    config = function()
      require("config.blink")
    end,
  },
  {
    dir = require("util.rinze").dir,
    name = "rinze",
    cond = require("util.rinze").available,
    config = function()
      require("config.rinze")
    end,
  },
  {
    "ray-x/lsp_signature.nvim",
    opts = {
      floating_window = false,
      hint_enable = true,
      hint_prefix = "",
    },
  },
}
