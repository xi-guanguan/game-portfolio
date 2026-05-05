-- ============================================================================
-- ArrowIcon.lua — NanoVG 矢量箭头图标组件
-- 绘制干净的 chevron 箭头，带渐变描边和发光效果
-- ============================================================================

local Widget = require("urhox-libs/UI/Core/Widget")

---@class ArrowIconProps : WidgetProps
---@field direction "left"|"right" Arrow direction
---@field color? number[] Base color {r,g,b} (default: white)
---@field glowColor? number[] Glow color {r,g,b,a} (default: from color)
---@field strokeWidth? number Line width (default: 2.5)

---@class ArrowIcon : Widget
local ArrowIcon = Widget:Extend("ArrowIcon")

function ArrowIcon:Init(props)
    props = props or {}
    props.direction = props.direction or "right"
    props.color = props.color or { 255, 255, 255 }
    props.strokeWidth = props.strokeWidth or 2.5
    Widget.Init(self, props)
end

function ArrowIcon:Render(nvg)
    local l = self:GetAbsoluteLayout()
    local props = self.props
    local cx, cy = l.x + l.w / 2, l.y + l.h / 2
    local isRight = props.direction == "right"

    -- 箭头尺寸（相对于容器，留边距）
    local hw = l.w * 0.28  -- 半宽
    local hh = l.h * 0.32  -- 半高

    -- chevron 三个点
    local x1, x2, x3
    if isRight then
        x1 = cx - hw
        x2 = cx + hw
        x3 = cx - hw
    else
        x1 = cx + hw
        x2 = cx - hw
        x3 = cx + hw
    end
    local y1 = cy - hh
    local y2 = cy
    local y3 = cy + hh

    local c = props.color
    local sw = props.strokeWidth

    -- 发光层（更粗更透明）
    nvgBeginPath(nvg)
    nvgMoveTo(nvg, x1, y1)
    nvgLineTo(nvg, x2, y2)
    nvgLineTo(nvg, x3, y3)
    nvgStrokeColor(nvg, nvgRGBA(c[1], c[2], c[3], 40))
    nvgStrokeWidth(nvg, sw + 4)
    nvgLineCap(nvg, NVG_ROUND)
    nvgLineJoin(nvg, NVG_ROUND)
    nvgStroke(nvg)

    -- 主描边（渐变效果用实色模拟）
    nvgBeginPath(nvg)
    nvgMoveTo(nvg, x1, y1)
    nvgLineTo(nvg, x2, y2)
    nvgLineTo(nvg, x3, y3)
    nvgStrokeColor(nvg, nvgRGBA(c[1], c[2], c[3], 220))
    nvgStrokeWidth(nvg, sw)
    nvgLineCap(nvg, NVG_ROUND)
    nvgLineJoin(nvg, NVG_ROUND)
    nvgStroke(nvg)

    -- 高光层（细线偏上，增加立体感）
    nvgBeginPath(nvg)
    nvgMoveTo(nvg, x1, y1)
    nvgLineTo(nvg, x2, y2)
    nvgLineTo(nvg, x3, y3)
    nvgStrokeColor(nvg, nvgRGBA(255, 255, 255, 60))
    nvgStrokeWidth(nvg, sw * 0.4)
    nvgLineCap(nvg, NVG_ROUND)
    nvgLineJoin(nvg, NVG_ROUND)
    nvgStroke(nvg)
end

return ArrowIcon
