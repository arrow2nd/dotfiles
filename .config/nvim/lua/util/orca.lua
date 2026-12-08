-- Orca CLI 経由で稼働中のエージェント端末へテキストを送る
local M = {}

--- 利用する Orca CLI の実行ファイル名を解決する
---@return string?
local function resolve_cli()
  if vim.env.ORCA_CLI_COMMAND and vim.env.ORCA_CLI_COMMAND ~= "" then
    return vim.env.ORCA_CLI_COMMAND
  end
  if vim.env.ORCA_DEV_REPO_ROOT and vim.env.ORCA_DEV_REPO_ROOT ~= "" then
    if vim.fn.executable("orca-dev") == 1 then
      return "orca-dev"
    end
  end

  if vim.fn.has("linux") == 1 then
    -- Linux では Orca 管理外ターミナルの `orca` が GNOME Orca (/usr/bin/orca) を指すため回避する
    local orca_path = vim.fn.exepath("orca")
    if orca_path ~= "" and orca_path ~= "/usr/bin/orca" then
      return "orca"
    end
    if vim.fn.executable("orca-ide") == 1 then
      return "orca-ide"
    end
    return nil
  end

  if vim.fn.executable("orca") == 1 then
    return "orca"
  end
  return nil
end

---@param path string?
---@return string?
local function normalize_path(path)
  if not path or path == "" then
    return nil
  end
  local real = vim.uv.fs_realpath(path) or path
  return (real:gsub("/+$", ""))
end

--- `orca terminal list --json` の出力から端末一覧を取り出す
---@param decoded any
---@return table[]
local function extract_terminals(decoded)
  if type(decoded) ~= "table" then
    return {}
  end
  if type(decoded.result) == "table" and type(decoded.result.terminals) == "table" then
    return decoded.result.terminals
  end
  if type(decoded.terminals) == "table" then
    return decoded.terminals
  end
  if vim.islist(decoded) then
    return decoded
  end
  return {}
end

---@param term table
---@return boolean
local function is_self_terminal(term)
  local self_id = vim.env.ORCA_TERMINAL_HANDLE or vim.env.ORCA_TERMINAL_ID
  if self_id and self_id ~= "" and term.handle == self_id then
    return true
  end
  local title = tostring(term.title or ""):lower()
  return title:find("nvim", 1, true) ~= nil or title:find("neovim", 1, true) ~= nil
end

---@param term table
---@return boolean
local function has_agent(term)
  return type(term.agentIdentity) == "string" and term.agentIdentity ~= ""
end

---@param term table
---@return string
local function format_terminal(term)
  local parts = {}
  if has_agent(term) then
    table.insert(parts, "[" .. term.agentIdentity .. "]")
  end
  if term.title and term.title ~= "" then
    table.insert(parts, term.title)
  else
    table.insert(parts, term.handle or "(unknown)")
  end
  if term.worktreePath and term.worktreePath ~= "" then
    table.insert(parts, "(" .. vim.fn.fnamemodify(term.worktreePath, ":t") .. ")")
  end
  return table.concat(parts, " ")
end

--- 指定した端末ハンドルへメッセージを送信する
---@param cli string
---@param term table
---@param msg string
local function send_to_terminal(cli, term, msg)
  vim.system({
    cli,
    "terminal",
    "send",
    "--terminal",
    term.handle,
    "--text",
    msg,
    "--enter",
    "--json",
  }, { text = true }, function(res)
    vim.schedule(function()
      if res.code ~= 0 then
        local err = vim.trim(res.stderr ~= "" and res.stderr or (res.stdout or ""))
        vim.notify("Orca send failed: " .. err, vim.log.levels.ERROR)
        return
      end
      vim.notify("Sent to Orca: " .. format_terminal(term), vim.log.levels.INFO)
    end)
  end)
end

--- 現在の worktree に紐づく Orca 端末を探してメッセージを送信する
---@param msg string
function M.send(msg)
  local cli = resolve_cli()
  if not cli then
    vim.notify("Orca CLI not found", vim.log.levels.ERROR)
    return
  end

  local cwd = normalize_path(vim.fn.getcwd())

  vim.system({ cli, "terminal", "list", "--json" }, { text = true }, function(res)
    vim.schedule(function()
      if res.code ~= 0 then
        local err = vim.trim(res.stderr ~= "" and res.stderr or (res.stdout or ""))
        vim.notify("Orca terminal list failed: " .. err, vim.log.levels.ERROR)
        return
      end

      local ok, decoded = pcall(vim.json.decode, res.stdout or "")
      if not ok then
        vim.notify("Failed to parse Orca terminal list JSON", vim.log.levels.ERROR)
        return
      end

      local all = vim.tbl_filter(function(t)
        return type(t) == "table" and type(t.handle) == "string" and t.handle ~= ""
      end, extract_terminals(decoded))

      if #all == 0 then
        vim.notify("No active Orca terminals found", vim.log.levels.WARN)
        return
      end

      -- 現在の worktree に一致する端末を優先
      local in_worktree = vim.tbl_filter(function(t)
        local wt = normalize_path(t.worktreePath)
        if not cwd or not wt then
          return false
        end
        return cwd == wt or vim.startswith(cwd, wt .. "/")
      end, all)

      local candidates = #in_worktree > 0 and in_worktree or all

      -- 自分自身 (nvim) の端末を除外（除外後に空ならそのまま残す）
      local without_self = vim.tbl_filter(function(t)
        return not is_self_terminal(t)
      end, candidates)
      if #without_self > 0 then
        candidates = without_self
      end

      -- 同じ worktree 内にエージェント端末がある場合はエージェントのみに絞る
      local agents = vim.tbl_filter(has_agent, candidates)
      if #agents > 0 then
        candidates = agents
      end

      if #candidates == 1 then
        send_to_terminal(cli, candidates[1], msg)
        return
      end

      vim.ui.select(candidates, {
        prompt = "Orca terminal:",
        format_item = format_terminal,
      }, function(choice)
        if choice then
          send_to_terminal(cli, choice, msg)
        end
      end)
    end)
  end)
end

return M
