-- Pi 和 Shell 共用 Neovim 的终端分屏，各自在项目目录保留会话。
local M = {}

local function visible(kind)
  local tab = vim.api.nvim_get_current_tabpage()
  for _, terminal in pairs(Snacks.terminal.list()) do
    if terminal:valid() and vim.b[terminal.buf].sonder_dock == kind
        and vim.api.nvim_win_get_tabpage(terminal.win) == tab then
      return terminal
    end
  end
end

local function window_for(filetype)
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if vim.bo[vim.api.nvim_win_get_buf(win)].filetype == filetype then return win end
  end
end

function M.close_right_pi()
  local pi = visible("pi")
  if pi and pi.opts.position == "right" then pi:hide() end
end

function M.close_database()
  if window_for("dbui") then vim.cmd.DBUIClose() end
end

function M.close_explorer()
  local explorer = Snacks.picker.get({ source = "explorer" })[1]
  if explorer then explorer:close() end
end

function M.database()
  if window_for("dbui") then
    vim.cmd.DBUIClose()
  else
    M.close_explorer()
    vim.cmd.DBUI()
  end
end

local function pi_width()
  return math.min(58, math.floor(vim.o.columns * 0.36))
end

local function pi_position()
  if vim.o.columns < 88 then return "bottom" end
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    local buffer = vim.api.nvim_win_get_buf(win)
    if vim.bo[buffer].buftype == "" and vim.api.nvim_win_get_config(win).relative == ""
        and vim.api.nvim_win_get_width(win) - pi_width() < 48 then
      return "bottom"
    end
  end
  return "right"
end

local function shell()
  if vim.fn.has("win32") == 0 or not vim.o.shell:lower():match("cmd%.exe$") then return end
  local pwsh = vim.fn.exepath("pwsh.exe")
  if pwsh == "" then pwsh = vim.fn.exepath("powershell.exe") end
  if pwsh ~= "" then return { pwsh, "-NoLogo" } end
end

function M.toggle(kind, cwd)
  local terminal = visible(kind)
  if terminal then
    terminal:hide()
    return
  end

  local is_pi = kind == "pi"
  local command
  if is_pi then
    local message
    command, message = require("sonder.pi").command()
    if not command then
      vim.notify(message, vim.log.levels.WARN)
      return
    end
    local outline = window_for("aerial")
    if outline then vim.api.nvim_win_close(outline, false) end
  end

  local title = is_pi and "Pi" or "终端"
  local position = is_pi and pi_position() or "bottom"
  if position == "bottom" then
    local other = visible(is_pi and "shell" or "pi")
    if other and other.opts.position == "bottom" then other:hide() end
  end
  local opts = {
    cwd = cwd,
    count = 1,
    shell = not is_pi and shell() or nil,
    win = {
      position = position,
      enter = true,
      stack = false,
      width = pi_width,
      height = function()
        if is_pi then return math.min(12, math.max(7, math.floor(vim.o.lines * 0.26))) end
        return math.min(7, math.max(4, math.floor(vim.o.lines * 0.16)))
      end,
      bo = { buflisted = false },
      wo = {
        winbar = "%#SonderPanelHeading#  " .. title .. "%=",
        winhl = "Normal:SonderPanel,EndOfBuffer:SonderPanelEnd",
      },
      keys = is_pi and { term_normal = false } or nil,
      on_buf = function(win)
        vim.b[win.buf].sonder_dock = kind
        vim.b[win.buf].sonder_dock_cwd = cwd
      end,
    },
  }

  terminal = Snacks.terminal.get(command, { cwd = cwd, count = 1, create = false })
  if terminal then
    local job = vim.bo[terminal.buf].channel
    if job == 0 or vim.fn.jobwait({ job }, 0)[1] ~= -1 then
      terminal:close()
    else
      if terminal:valid() then terminal:hide() end -- 同一项目从另一个标签页接续会话。
      terminal.opts.position = position
      terminal.opts.wo.winfixwidth = position == "right"
      terminal.opts.wo.winfixheight = position == "bottom"
      terminal:show():focus()
      return
    end
  end
  Snacks.terminal.open(command, opts)
end

return M
