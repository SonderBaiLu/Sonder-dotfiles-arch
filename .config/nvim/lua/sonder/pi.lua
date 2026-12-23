-- 找到已安装的 Pi 入口，交给终端以参数列表启动。
local M = {}

local function powershell_shim()
  -- Neovim 在 Windows 上不会把 .ps1 识别为原生可执行文件。
  for _, entry in ipairs(vim.split(vim.env.PATH or "", ";", { plain = true, trimempty = true })) do
    local dir = entry:gsub('^"(.*)"$', '%1')
    local path = vim.fs.joinpath(dir, "pi.ps1")
    if dir ~= "" and vim.fn.filereadable(path) == 1 then
      return vim.fs.abspath(path)
    end
  end
end

function M.command()
  local windows = vim.fn.has("win32") == 1
  local executable = vim.fn.exepath(windows and "pi.exe" or "pi")
  if executable ~= "" then return { executable } end
  if not windows then return nil, "PATH 中未找到 Pi（pi）。" end

  local batch = vim.fn.exepath("pi.cmd")
  local shim = batch ~= "" and batch or powershell_shim()
  if not shim then return nil, "PATH 中未找到 Pi（pi.exe、pi.cmd 或 pi.ps1）。" end

  -- Pi 官方安装器的 Windows shim 把参数直接交给同目录的 Node 启动器。
  local launcher = vim.fs.joinpath(vim.fs.dirname(shim), "pi-launcher.js")
  if vim.fn.filereadable(launcher) == 1 then
    local node = vim.fn.exepath("node.exe")
    if node == "" then return nil, "Pi 已安装，但 PATH 中未找到 Node.js（node.exe）。" end
    return { node, launcher }
  end

  local powershell = vim.fn.exepath("pwsh.exe")
  if powershell == "" then powershell = vim.fn.exepath("powershell.exe") end
  if powershell == "" then return nil, "Pi 需要 PowerShell 运行其 Windows 启动脚本。" end
  if batch == "" then
    return { powershell, "-NoLogo", "-NoProfile", "-File", shim }
  end

  -- 单引号字面量保留批处理入口路径中的空格与特殊字符。
  local command = "& '" .. shim:gsub("'", "''") .. "'; exit $LASTEXITCODE"
  return { powershell, "-NoLogo", "-NoProfile", "-Command", command }
end

return M
