-- 动效方案：flow（流畅）。
-- 五套里节奏最从容的一套，但时长已压到 0.5s 级（不再是旧版的 1.2s）：
-- 窗口与工作区走 slidefade，先滑到位、同时淡入，收尾干净。
-- 曲线用标准 ease-in-out cubic：起步与收尾都慢、中段才加速，是「柔」的主要来源。

local M = {}

-- 按用途分组的 leaf，避免逐条手写遗漏。
local WINDOWS = { "windows", "windowsIn", "windowsMove" }
local WORKSPACES = { "workspaces", "workspacesIn", "specialWorkspace", "specialWorkspaceIn" }
local LAYERS = { "layers", "layersIn" }
-- 淡变家族：窗口淡入淡出、暗化、阴影、切换、DPMS、发光、图层、弹窗。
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
-- 全局类：缩放因子、总开关曲线、发光角、阴影角、显示器接入。
local MISC = { "zoomFactor", "global", "glowangle", "shadowangle", "monitorAdded" }

-- 批量给一组 leaf 应用同一组参数；每个 leaf 单独建表，避免共享同一份 spec。
local function set(leaves, speed, curve, style)
	for _, leaf in ipairs(leaves) do
		local spec = { leaf = leaf, enabled = true, speed = speed, bezier = curve }
		if style then spec.style = style end
		hl.animation(spec)
	end
end

function M.apply()
	-- 缓入缓出（cubic）：起步与收尾都慢，中段才加速，过渡最顺。
	hl.curve("flowInOut", { type = "bezier", points = { { 0.645, 0.045 }, { 0.355, 1 } } })
	-- 柔和收尾（cubic ease-out）：用于关窗/淡出，渐隐让位而不突兀。
	hl.curve("flowOut", { type = "bezier", points = { { 0.215, 0.61 }, { 0.355, 1 } } })
	-- 直线：边框用，无感。
	hl.curve("flat", { type = "bezier", points = { { 0, 0 }, { 1, 1 } } })

	set(WINDOWS, 5, "flowInOut", "slidefade")
	set({ "windowsOut" }, 4, "flowOut", "slidefade")
	set(WORKSPACES, 5, "flowInOut", "slidefade")
	set({ "workspacesOut", "specialWorkspaceOut" }, 4, "flowOut", "slidefade")
	set(LAYERS, 4, "flowInOut", "slidefade")
	set({ "layersOut" }, 3, "flowOut", "slidefade")
	set(FADES, 4, "flowOut")
	set({ "fadeOut", "fadeLayersOut", "fadePopupsOut" }, 3, "flowOut")
	set(MISC, 4, "flowInOut")
	set({ "border" }, 3, "flat")
	hl.animation({ leaf = "borderangle", enabled = false })
end

return M
