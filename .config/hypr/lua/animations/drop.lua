-- 动效方案：drop（竖向）。
-- 五套里唯一强调「竖向」的一套（0.3s 级）：窗口、工作区、图层全部用 slidevert 上下滑动，
-- 与 snap/flow 的水平滑动、veil 的纯淡化、bounce 的缩放一眼可辨。
-- 曲线走 ease-out cubic：起步有推进感、末段自然落定。

local M = {}

local WINDOWS = { "windows", "windowsIn", "windowsMove" }
local WORKSPACES = { "workspaces", "workspacesIn", "specialWorkspace", "specialWorkspaceIn" }
local LAYERS = { "layers", "layersIn" }
local FADES = {
	"fade",
	"fadeIn",
	"fadeDim",
	"fadeShadow",
	"fadeSwitch",
	"fadeDpms",
	"fadeGlow",
	"fadeLayers",
	"fadeLayersIn",
	"fadePopups",
	"fadePopupsIn",
}
local MISC = { "zoomFactor", "global", "glowangle", "shadowangle", "monitorAdded" }

local function set(leaves, speed, curve, style)
	for _, leaf in ipairs(leaves) do
		local spec = { leaf = leaf, enabled = true, speed = speed, bezier = curve }
		if style then spec.style = style end
		hl.animation(spec)
	end
end

function M.apply()
	-- 落下曲线（ease-out cubic）：起步明确、末段自然减速，像物体落定。
	hl.curve("dropIn", { type = "bezier", points = { { 0.215, 0.61 }, { 0.355, 1 } } })
	-- 收回曲线（ease-out quad）：向上收回时柔和收住。
	hl.curve("dropOut", { type = "bezier", points = { { 0.25, 0.46 }, { 0.45, 0.94 } } })
	-- 直线：边框用。
	hl.curve("flat", { type = "bezier", points = { { 0, 0 }, { 1, 1 } } })

	set(WINDOWS, 3, "dropIn", "slidevert")
	set({ "windowsOut" }, 2, "dropOut", "slidevert")
	-- 工作区与特殊工作区：竖向滑动，强化方向感。
	set(WORKSPACES, 3, "dropIn", "slidevert")
	set({ "workspacesOut", "specialWorkspaceOut" }, 2, "dropOut", "slidevert")
	set(LAYERS, 3, "dropIn", "slidevert")
	set({ "layersOut" }, 2, "dropOut", "slidevert")
	set(FADES, 3, "dropOut")
	set({ "fadeOut", "fadeLayersOut", "fadePopupsOut" }, 2, "dropOut")
	set(MISC, 3, "dropIn")
	set({ "border" }, 2, "flat")
	hl.animation({ leaf = "borderangle", enabled = false })
end

return M
