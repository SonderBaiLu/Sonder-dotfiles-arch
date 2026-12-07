-- Hyprland 原生 Lua 配置入口。
-- Hyprland 0.56+ 会优先读取本文件；模块通过 require() 加载。
-- 所有模块均只注册配置，不在回调中执行阻塞操作。

require("lua.defaults")
require("lua.environment")
require("lua.layout")
require("lua.appearance")
require("lua.rules")
require("lua.behavior")
require("lua.binds")
require("lua.plugins")
require("lua.startup")



-- For Noctalia Color templates
require("noctalia").apply_theme()


-- WeTypeX：设置 / 隔空传送 / 问 AI 窗口浮动居中
-- 用 dofile 按路径执行：require 只接受模块名，不会加载绝对路径
dofile("/usr/share/fcitx5-wetypex/hyprland.lua")

-- HVE overlay 已移除：插件未启用时它会留下「禁用全部动画」的重置覆盖，
-- 把上面五套动效里的开窗/关窗等叶子全部覆盖成 enabled=false。
-- 以后真要使用 HVE，在面板里应用预设时插件会自动重新追加加载行。

-- >>> HYPRLAND VISUAL EDITOR (HVE) <<<
pcall(function() dofile(os.getenv("HOME") .. "/.cache/noctalia/HVE/overlay.lua") end)
-- <<< HYPRLAND VISUAL EDITOR (HVE) <<<
