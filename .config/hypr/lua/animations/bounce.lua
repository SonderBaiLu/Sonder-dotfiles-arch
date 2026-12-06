-- 动效方案：bounce（弹跳）。
-- 五套里唯一用弹簧曲线的一套：开窗/开图层用 popin 缩放，弹簧欠阻尼会冲过终点再回弹一次。
-- 弹簧参数 mass=1 / stiffness=600 / dampening=26（阻尼比约 0.53），回弹幅度约 14%，明显但不晃眼。
-- 关闭与淡出走 ease-out 收住，避免收尾也来回弹；时长 0.4s 级。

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

-- 弹簧版批量设置：用于「开」的动作，保留回弹手感。
local function spring(leaves, speed, style)
	for _, leaf in ipairs(leaves) do
		local spec = { leaf = leaf, enabled = true, speed = speed, spring = "boing" }
		if style then spec.style = style end
		hl.animation(spec)
	end
end

-- 贝塞尔版批量设置：用于「收」的动作，平滑落定不反弹。
local function bez(leaves, speed, curve, style)
	for _, leaf in ipairs(leaves) do
		local spec = { leaf = leaf, enabled = true, speed = speed, bezier = curve }
		if style then spec.style = style end
		hl.animation(spec)
	end
end

function M.apply()
	-- 欠阻尼弹簧：一次可见回弹，约 0.3s 内收住。
	hl.curve("boing", { type = "spring", mass = 1, stiffness = 600, dampening = 26 })
	-- 沉降曲线（ease-out cubic）：关闭与淡出时柔和收住。
	hl.curve("settle", { type = "bezier", points = { { 0.215, 0.61 }, { 0.355, 1 } } })
	-- 直线：边框用。
	hl.curve("flat", { type = "bezier", points = { { 0, 0 }, { 1, 1 } } })

	-- 开：弹簧 + 明显缩放弹入。
	spring({ "windows" }, 4, "popin 86%")
	spring({ "windowsIn" }, 4, "popin 80%")
	-- 移动不缩放，只走位。
	spring({ "windowsMove" }, 4, "slidefade")
	-- 收：沉降曲线收住，不用弹簧避免回弹。
	bez({ "windowsOut" }, 3, "settle", "popin 92%")
	spring(WORKSPACES, 4, "slidefade")
	bez({ "workspacesOut", "specialWorkspaceOut" }, 3, "settle", "slidefade")
	spring(LAYERS, 4, "slidefade")
	bez({ "layersOut" }, 3, "settle", "slidefade")
	bez(FADES, 4, "settle")
	bez({ "fadeOut", "fadeLayersOut", "fadePopupsOut" }, 3, "settle")
	spring(MISC, 4)
	bez({ "border" }, 2, "flat")
	hl.animation({ leaf = "borderangle", enabled = false })
end

return M
