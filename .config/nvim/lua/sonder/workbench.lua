local api = vim.api
local M = {}

local function is_editor(win)
  if win == 0 or not api.nvim_win_is_valid(win) or api.nvim_win_get_config(win).relative ~= "" then return false end
  local buffer = vim.bo[api.nvim_win_get_buf(win)]
  return buffer.buftype == "" or buffer.filetype == "snacks_dashboard"
end

-- 状态取自当前标签页。用户单独开关面板后，工作台仍会复用已有窗口。
local function current_layout()
  local layout = { explorer = Snacks.picker.get({ source = "explorer" })[1] }
  local windows = api.nvim_tabpage_list_wins(0)
  for _, win in ipairs(windows) do
    if vim.bo[api.nvim_win_get_buf(win)].filetype == "aerial" then
      layout.outline = win
      break
    end
  end

  local current = api.nvim_get_current_win()
  local previous = vim.fn.win_getid(vim.fn.winnr("#"))
  if is_editor(current) then
    layout.editor = current
  elseif is_editor(previous) then
    layout.editor = previous
  else
    for _, win in ipairs(windows) do
      if is_editor(win) then
        layout.editor = win
        break
      end
    end
  end
  return layout
end

local function in_editor(win, action)
  if api.nvim_get_current_win() ~= win then api.nvim_set_current_win(win) end
  local view = vim.fn.winsaveview()
  local ok, err = xpcall(action, debug.traceback)
  if api.nvim_win_is_valid(win) then
    if api.nvim_get_current_win() ~= win then api.nvim_set_current_win(win) end
    vim.fn.winrestview(view)
  end
  if not ok then error(err, 0) end
end

local function outline_plugin(win)
  if vim.o.columns < 120 then return end
  for _, other in ipairs(api.nvim_tabpage_list_wins(0)) do
    if vim.b[api.nvim_win_get_buf(other)].sonder_dock == "pi" then return end
  end
  local buf = api.nvim_win_get_buf(win)
  if vim.bo[buf].buftype ~= "" or vim.bo[buf].filetype == "" or api.nvim_buf_get_name(buf) == ""
      or vim.b[buf].snacks_bigfile then return end

  -- 仅在当前缓冲区有符号来源时打开，普通文本和大文件仍可使用文件树。
  local aerial = require("aerial")
  aerial.sync_load()
  for _, backend in ipairs(require("aerial.backends").get_status(buf)) do
    if backend.supported then return aerial end
  end
end

local function show(layout, cwd, aerial)
  if not layout.explorer then
    require("sonder.docks").close_database()
    Snacks.explorer({ cwd = cwd, focus = false })
  end
  if not aerial then return end
  if not layout.outline then
    aerial.open({ direction = "right", focus = false })
  elseif not aerial.is_open({ winid = layout.editor }) then
    aerial.open_in_win(layout.outline, layout.editor)
  end
end

function M.open(cwd)
  local layout = current_layout()
  if not layout.editor then return end
  in_editor(layout.editor, function()
    show(layout, cwd, outline_plugin(layout.editor))
  end)
end

function M.toggle(cwd)
  local layout = current_layout()
  if not layout.editor then return end
  in_editor(layout.editor, function()
    local aerial
    if not (layout.explorer and layout.outline) then aerial = outline_plugin(layout.editor) end
    if layout.explorer and (layout.outline or not aerial) then
      layout.explorer:close()
      if layout.outline and api.nvim_win_is_valid(layout.outline) then api.nvim_win_close(layout.outline, false) end
      return
    end
    show(layout, cwd, aerial)
  end)
end

return M
