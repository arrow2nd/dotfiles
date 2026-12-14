local h = require("util.helper")

-- 上流の移行まで、ToggleTerm 内だけ vim.F.if_nil を vim.nonnil に委譲する。
if vim.nonnil then
  local functions = setmetatable({ if_nil = vim.nonnil }, { __index = vim.F })
  local api = setmetatable({ F = functions }, { __index = vim })
  local env = setmetatable({ vim = api }, { __index = _G })
  for _, name in ipairs({ "config", "terminal", "ui" }) do
    local path = vim.api.nvim_get_runtime_file("lua/toggleterm/" .. name .. ".lua", false)[1]
    if path then
      package.preload["toggleterm." .. name] = setfenv(assert(loadfile(path)), env)
    end
  end
end

require("toggleterm").setup()

-- keymaps
h.nmap("<Leader><Space>", "<CMD>ToggleTerm<CR>")
h.nmap("<Leader>n", "<CMD>TermNew<CR>")
h.nmap(";t", "<CMD>TermSelect<CR>")

function _G.set_terminal_keymaps()
  local opts = { buffer = 0 }
  vim.keymap.set("t", "<esc>", [[<C-\><C-n>]], opts)
end

-- fzfやAI CLIの操作キーを上書きしないよう、ToggleTermだけに適用する。
vim.cmd("autocmd! TermOpen term://*toggleterm#* lua set_terminal_keymaps()")
