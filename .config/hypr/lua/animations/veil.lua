-- 动效方案：veil（溶解）。
-- 五套里唯一「不滑动」的一套（0.3s 级）：工作区与图层用 fade 直接交叉淡化，
-- 窗口不能纯 fade，改用 popin 98%/99% 的极小缩放配合淡入淡出，几乎只剩透明度变化。
-- 观感最安静，适合不想看到任何位移的场合；与 snap/flow/drop 的滑动形成对比。

local M = {}

local WINDOWS = { "windows", "windowsIn" }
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
	-- 平缓的 ease-out quad：透明度变化均匀，不抢注意力。
	hl.curve("veilIn", { type = "bezier", points = { { 0.25, 0.46 }, { 0.45, 0.94 } } })
	hl.curve("veilOut", { type = "bezier", points = { { 0.25, 0.46 }, { 0.45, 0.94 } } })
	-- 直线：边框用。
	hl.curve("flat", { type = "bezier", points = { { 0, 0 }, { 1, 1 } } })

	-- 窗口：缩放幅度压到 1%～2%，视觉上接近纯淡入淡出。
	set(WINDOWS, 3, "veilIn", "popin 98%")
	set({ "windowsMove" }, 2, "veilIn", "slidefade")
	set({ "windowsOut" }, 2, "veilOut", "popin 99%")
	-- 工作区与图层：真正的纯 fade，没有位移。
	set(WORKSPACES, 3, "veilIn", "fade")
	set({ "workspacesOut", "specialWorkspaceOut" }, 3, "veilOut", "fade")
	set(LAYERS, 3, "veilIn", "fade")
	set({ "layersOut" }, 2, "veilOut", "fade")
	set(FADES, 3, "veilOut")
	set({ "fadeOut", "fadeLayersOut", "fadePopupsOut" }, 2, "veilOut")
	set(MISC, 3, "veilIn")
	set({ "border" }, 2, "flat")
	hl.animation({ leaf = "borderangle", enabled = false })
end

return M
