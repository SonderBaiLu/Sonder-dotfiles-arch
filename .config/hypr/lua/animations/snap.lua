-- 动效方案：snap（干脆）。
-- 五套里最快（0.2s 级）：窗口、工作区、图层全部用 slide 直线滑动，不做淡变；
-- 曲线取 ease-out expo，前段几乎瞬间完成位移、末段只留极短收尾，快而不拖。
-- 和 flow 的滑动+淡变、bounce 的弹簧缩放、drop 的竖向滑动区分明确。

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
	-- ease-out expo：起步即完成大部分位移，末段自然收住，0.2s 内干净到位。
	hl.curve("snapOut", { type = "bezier", points = { { 0.16, 1 }, { 0.3, 1 } } })
	-- 直线：边框用。
	hl.curve("flat", { type = "bezier", points = { { 0, 0 }, { 1, 1 } } })

	set(WINDOWS, 2, "snapOut", "slide")
	set({ "windowsOut" }, 2, "snapOut", "slide")
	set(WORKSPACES, 2, "snapOut", "slide")
	set({ "workspacesOut", "specialWorkspaceOut" }, 2, "snapOut", "slide")
	set(LAYERS, 2, "snapOut", "slide")
	set({ "layersOut" }, 2, "snapOut", "slide")
	set(FADES, 2, "snapOut")
	set({ "fadeOut", "fadeLayersOut", "fadePopupsOut" }, 2, "snapOut")
	set(MISC, 2, "snapOut")
	set({ "border" }, 1, "flat")
	hl.animation({ leaf = "borderangle", enabled = false })
end

return M
