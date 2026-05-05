-- ============================================================================
-- FancySlider.lua — 艺术风格滑块（继承 UI.Slider，覆盖 Render）
-- 金色渐变轨道 + 金属质感圆形滑块头 + 内阴影 + 发光效果
-- 保留 Slider 的全部交互逻辑（拖拽、触摸、step snap）
-- ============================================================================

local Slider = require("urhox-libs/UI/Widgets/Slider")

---@class FancySlider : Slider
local FancySlider = Slider:Extend("FancySlider")

-- ============================================================================
-- 配色常量
-- ============================================================================
local TRACK_BG         = { 30, 20, 45 }      -- 深紫暗色轨道背景
local TRACK_BG_ALPHA   = 180
local THUMB_SHADOW     = { 0, 0, 0, 80 }     -- 滑块阴影
local TICK_COLOR       = { 255, 255, 255, 30 }-- 刻度线颜色

-- 色谱：左蓝 → 中紫 → 右红
local COLOR_LEFT   = { 60, 120, 255 }   -- 蓝色（负值极端）
local COLOR_CENTER = { 180, 100, 255 }  -- 紫色（零点）
local COLOR_RIGHT  = { 255, 80, 100 }   -- 红色（正值极端）

--- 根据归一化位置 t(0~1) 插值颜色：蓝(0) → 紫(0.5) → 红(1)
local function lerpColor(t)
    t = math.max(0, math.min(1, t))
    local r, g, b
    if t < 0.5 then
        local s = t * 2  -- 0~1 within left half
        r = COLOR_LEFT[1] + (COLOR_CENTER[1] - COLOR_LEFT[1]) * s
        g = COLOR_LEFT[2] + (COLOR_CENTER[2] - COLOR_LEFT[2]) * s
        b = COLOR_LEFT[3] + (COLOR_CENTER[3] - COLOR_LEFT[3]) * s
    else
        local s = (t - 0.5) * 2  -- 0~1 within right half
        r = COLOR_CENTER[1] + (COLOR_RIGHT[1] - COLOR_CENTER[1]) * s
        g = COLOR_CENTER[2] + (COLOR_RIGHT[2] - COLOR_CENTER[2]) * s
        b = COLOR_CENTER[3] + (COLOR_RIGHT[3] - COLOR_CENTER[3]) * s
    end
    return math.floor(r), math.floor(g), math.floor(b)
end

-- ============================================================================
-- Render Override — 华丽 NanoVG 渲染
-- ============================================================================
function FancySlider:Render(nvg)
    local l = self:GetAbsoluteLayout()
    local props = self.props
    local state = self.state

    local value = props.value
    local min = props.min
    local max = props.max
    local trackHeight = props.trackHeight or 6
    local thumbSize = props.thumbSize or 20

    -- 归一化值
    local t = (value - min) / (max - min)
    t = math.max(0, math.min(1, t))

    -- 轨道尺寸
    local trackX = l.x + thumbSize / 2
    local trackW = l.w - thumbSize
    local trackY = l.y + (l.h - trackHeight) / 2
    local trackR = trackHeight / 2

    -- 滑块头位置
    local thumbCx = trackX + t * trackW
    local thumbCy = l.y + l.h / 2
    local thumbR = thumbSize / 2

    -- ════════════════════════════════════════════════════════════
    -- 1. 轨道背景（深色圆角矩形 + 内阴影）
    -- ════════════════════════════════════════════════════════════
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, trackX, trackY, trackW, trackHeight, trackR)
    nvgFillColor(nvg, nvgRGBA(TRACK_BG[1], TRACK_BG[2], TRACK_BG[3], TRACK_BG_ALPHA))
    nvgFill(nvg)

    -- 轨道底色渐变（淡蓝→淡紫→淡红，提示色域）
    local trackGrad = nvgLinearGradient(nvg,
        trackX, trackY,
        trackX + trackW, trackY,
        nvgRGBA(COLOR_LEFT[1], COLOR_LEFT[2], COLOR_LEFT[3], 35),
        nvgRGBA(COLOR_RIGHT[1], COLOR_RIGHT[2], COLOR_RIGHT[3], 35))
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, trackX, trackY, trackW, trackHeight, trackR)
    nvgFillPaint(nvg, trackGrad)
    nvgFill(nvg)

    -- 内阴影（顶部暗边）
    local innerShadow = nvgLinearGradient(nvg,
        trackX, trackY,
        trackX, trackY + trackHeight * 0.5,
        nvgRGBA(0, 0, 0, 60),
        nvgRGBA(0, 0, 0, 0))
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, trackX, trackY, trackW, trackHeight, trackR)
    nvgFillPaint(nvg, innerShadow)
    nvgFill(nvg)

    -- ════════════════════════════════════════════════════════════
    -- 2. 刻度线（每 50ms 一个小标记）
    -- ════════════════════════════════════════════════════════════
    local step = props.step or 10
    local majorStep = 50  -- 每 50ms 画一个小刻度
    if max > min then
        local i = min
        while i <= max do
            if math.abs(i) > 1 then  -- 跳过 0 位置
                local tickT = (i - min) / (max - min)
                local tickX = trackX + tickT * trackW
                nvgBeginPath(nvg)
                nvgRect(nvg, tickX - 0.5, trackY + 1, 1, trackHeight - 2)
                nvgFillColor(nvg, nvgRGBA(TICK_COLOR[1], TICK_COLOR[2], TICK_COLOR[3], TICK_COLOR[4]))
                nvgFill(nvg)
            end
            i = i + majorStep
        end
    end

    -- ════════════════════════════════════════════════════════════
    -- 3. 填充条（金色渐变）
    -- ════════════════════════════════════════════════════════════
    -- 从中间(value=0)开始填充，支持负数
    local zeroT = (0 - min) / (max - min)
    zeroT = math.max(0, math.min(1, zeroT))
    local zeroX = trackX + zeroT * trackW

    local fillLeft, fillRight, fillW
    if t >= zeroT then
        fillLeft = zeroX
        fillW = (t - zeroT) * trackW
    else
        fillLeft = trackX + t * trackW
        fillW = (zeroT - t) * trackW
    end

    if fillW > 1 then
        -- 计算填充条两端的颜色（基于在轨道上的位置）
        local fillStartT = (fillLeft - trackX) / trackW   -- 填充起点的归一化位置
        local fillEndT   = (fillLeft + fillW - trackX) / trackW  -- 填充终点
        local sr, sg, sb = lerpColor(fillStartT)
        local er, eg, eb = lerpColor(fillEndT)

        -- 发光层（更宽更透明）
        local mr, mg, mb = lerpColor((fillStartT + fillEndT) * 0.5)
        nvgBeginPath(nvg)
        nvgRoundedRect(nvg, fillLeft - 1, trackY - 2, fillW + 2, trackHeight + 4, trackR + 1)
        nvgFillColor(nvg, nvgRGBA(mr, mg, mb, 50))
        nvgFill(nvg)

        -- 渐变填充（蓝→紫→红，根据位置）
        local fillGrad = nvgLinearGradient(nvg,
            fillLeft, trackY,
            fillLeft + fillW, trackY,
            nvgRGBA(sr, sg, sb, 230),
            nvgRGBA(er, eg, eb, 255))
        nvgBeginPath(nvg)
        nvgRoundedRect(nvg, fillLeft, trackY, fillW, trackHeight, trackR)
        nvgFillPaint(nvg, fillGrad)
        nvgFill(nvg)

        -- 顶部高光线
        nvgBeginPath(nvg)
        nvgRoundedRect(nvg, fillLeft + 1, trackY + 0.5, fillW - 2, trackHeight * 0.35, trackR * 0.5)
        nvgFillColor(nvg, nvgRGBA(255, 255, 255, 40))
        nvgFill(nvg)
    end

    -- ════════════════════════════════════════════════════════════
    -- 4. 零点标记（白色细线）
    -- ════════════════════════════════════════════════════════════
    nvgBeginPath(nvg)
    nvgRect(nvg, zeroX - 0.5, trackY - 2, 1, trackHeight + 4)
    nvgFillColor(nvg, nvgRGBA(255, 255, 255, 80))
    nvgFill(nvg)

    -- ════════════════════════════════════════════════════════════
    -- 5. 滑块头（金属质感圆形，颜色跟随位置）
    -- ════════════════════════════════════════════════════════════
    local isActive = state.dragging or state.hovered
    local tr, tg, tb = lerpColor(t)  -- 当前位置对应的颜色
    -- 亮色版本（中心高光）
    local trL = math.min(255, tr + 80)
    local tgL = math.min(255, tg + 80)
    local tbL = math.min(255, tb + 80)

    -- 外发光
    if isActive then
        nvgBeginPath(nvg)
        nvgCircle(nvg, thumbCx, thumbCy, thumbR + 6)
        nvgFillColor(nvg, nvgRGBA(tr, tg, tb, 50))
        nvgFill(nvg)
    end

    -- 阴影
    nvgBeginPath(nvg)
    nvgCircle(nvg, thumbCx, thumbCy + 2, thumbR + 1)
    nvgFillColor(nvg, nvgRGBA(THUMB_SHADOW[1], THUMB_SHADOW[2], THUMB_SHADOW[3], THUMB_SHADOW[4]))
    nvgFill(nvg)

    -- 主体（径向渐变：亮色中心 → 原色边缘）
    local thumbGrad = nvgRadialGradient(nvg,
        thumbCx - thumbR * 0.2, thumbCy - thumbR * 0.3,
        thumbR * 0.2, thumbR,
        nvgRGBA(trL, tgL, tbL, 255),
        nvgRGBA(tr, tg, tb, 255))
    nvgBeginPath(nvg)
    nvgCircle(nvg, thumbCx, thumbCy, thumbR)
    nvgFillPaint(nvg, thumbGrad)
    nvgFill(nvg)

    -- 描边
    nvgBeginPath(nvg)
    nvgCircle(nvg, thumbCx, thumbCy, thumbR)
    nvgStrokeColor(nvg, nvgRGBA(trL, tgL, tbL, isActive and 200 or 120))
    nvgStrokeWidth(nvg, isActive and 1.5 or 1)
    nvgStroke(nvg)

    -- 高光点（左上角）
    nvgBeginPath(nvg)
    nvgCircle(nvg, thumbCx - thumbR * 0.25, thumbCy - thumbR * 0.25, thumbR * 0.25)
    nvgFillColor(nvg, nvgRGBA(255, 255, 255, isActive and 80 or 50))
    nvgFill(nvg)

    -- 按压态暗色覆盖
    if state.dragging then
        nvgBeginPath(nvg)
        nvgCircle(nvg, thumbCx, thumbCy, thumbR)
        nvgFillColor(nvg, nvgRGBA(0, 0, 0, 25))
        nvgFill(nvg)
    end
end

return FancySlider
