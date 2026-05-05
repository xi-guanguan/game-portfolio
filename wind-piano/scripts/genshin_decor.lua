-- ============================================================================
-- genshin_decor.lua — Genshin-music 罗盘玫瑰边框 + 音符符文 + 标签文字
--
-- 来源: genshin-music 项目 genshinBorder.svg + SvgNotes/genshin/do~ti.tsx
-- 用 NanoVG 路径命令重建, 标签文字也在 NanoVG 中绘制以解决层级冲突
-- ============================================================================

local M = {}

-- NanoVG 常量
local NVG_CW    = 2   -- clockwise (arc direction)
local NVG_HOLE  = 2   -- nvgPathWinding: mark sub-path as hole
local NVG_ROUND = 1   -- nvgLineCap: rounded ends

-- NanoVG 文字对齐
local NVG_ALIGN_CENTER = 2    -- NVG_ALIGN_CENTER (水平)
local NVG_ALIGN_MIDDLE = 8    -- NVG_ALIGN_MIDDLE (垂直)
local NVG_ALIGN_TOP    = 4    -- NVG_ALIGN_TOP (垂直)

-- ============================================================================
-- 罗盘玫瑰 (Compass Rosette) 边框
-- ============================================================================
-- 原始 SVG: genshinBorder.svg, viewBox 156×156
-- 4个菱形尖角 (N/E/S/W) + 圆弧段, 环形结构

local CIRCLE_RATIO    = 0.844       -- circleR / tipR = 56.8 / 67.3
local TIP_HALF_ANGLE  = math.rad(7.83)

--- 绘制罗盘玫瑰环形边框
---@param vg userdata NanoVG 上下文
---@param cx number 中心 X (base pixels)
---@param cy number 中心 Y (base pixels)
---@param outerR number 外径 (尖角顶点距中心)
---@param innerR number 内孔半径 (让琴键背景透出)
---@param color userdata nvgRGBA 填充色
function M.DrawRosetteBorder(vg, cx, cy, outerR, innerR, color)
    local circleR = outerR * CIRCLE_RATIO

    nvgBeginPath(vg)

    -- 从顶部尖角 (12点钟) 开始, 顺时针
    nvgMoveTo(vg, cx, cy - outerR)

    for q = 0, 3 do
        local tipAngle = -math.pi / 2 + q * math.pi / 2
        local j1 = tipAngle + TIP_HALF_ANGLE
        local j2 = tipAngle + math.pi / 2 - TIP_HALF_ANGLE

        -- 尖角 → 圆弧交界
        nvgLineTo(vg,
            cx + circleR * math.cos(j1),
            cy + circleR * math.sin(j1))

        -- 圆弧段
        nvgArc(vg, cx, cy, circleR, j1, j2, NVG_CW)

        -- → 下一个尖角
        local nextTip = tipAngle + math.pi / 2
        nvgLineTo(vg,
            cx + outerR * math.cos(nextTip),
            cy + outerR * math.sin(nextTip))
    end

    nvgClosePath(vg)

    -- 内孔
    nvgCircle(vg, cx, cy, innerR)
    nvgPathWinding(vg, NVG_HOLE)

    nvgFillColor(vg, color)
    nvgFill(vg)
end

-- ============================================================================
-- 音符符文 (Note Glyphs) — 倾斜椭圆 + 水平横线
-- ============================================================================

local NOTE_GLYPHS = {
    { bars = { 0 } },                                      -- do
    { bars = { 0.75 } },                                   -- re
    { bars = { -0.55, 0.55 } },                            -- mi
    { bars = { -0.75 } },                                  -- fa
    { bars = { -0.55, -0.18, 0.18, 0.55 } },              -- so
    { bars = { -0.75 }, extra = 1.3 },                     -- la
    { bars = { -0.55, -0.18, 0.18, 0.55 }, extra = 1.3 }, -- ti
}

--- 绘制音符符文
---@param vg userdata NanoVG 上下文
---@param cx number 中心 X
---@param cy number 中心 Y
---@param size number 琴键直径
---@param noteIdx number 音符索引 1=do .. 7=ti
---@param color userdata nvgRGBA 描边色
function M.DrawNoteGlyph(vg, cx, cy, size, noteIdx, color)
    local def = NOTE_GLYPHS[noteIdx]
    if not def then return end

    -- 符文向上偏移, 给下方标签让出空间
    local glyphCY = cy - size * 0.08

    local r   = size * 0.24           -- 椭圆长半轴 (稍小, 给标签让位)
    local ry  = r * 0.55              -- 短半轴
    local sw  = math.max(1.2, size * 0.030)
    local barHW = r * 1.05            -- 横线半宽

    nvgStrokeColor(vg, color)
    nvgStrokeWidth(vg, sw)
    nvgLineCap(vg, NVG_ROUND)

    -- 倾斜椭圆 (逆时针 22°)
    nvgSave(vg)
    nvgTranslate(vg, cx, glyphCY)
    nvgRotate(vg, math.rad(-22))
    nvgBeginPath(vg)
    nvgEllipse(vg, 0, 0, r, ry)
    nvgStroke(vg)
    nvgRestore(vg)

    -- 水平横线
    for _, barPos in ipairs(def.bars) do
        local barY = glyphCY + barPos * ry
        nvgBeginPath(vg)
        nvgMoveTo(vg, cx - barHW, barY)
        nvgLineTo(vg, cx + barHW, barY)
        nvgStroke(vg)
    end

    -- 额外独立线 (la, ti)
    if def.extra then
        local barY = glyphCY + def.extra * ry
        nvgBeginPath(vg)
        nvgMoveTo(vg, cx - barHW, barY)
        nvgLineTo(vg, cx + barHW, barY)
        nvgStroke(vg)
    end
end

--- 绘制标签文字 (在琴键下半部)
---@param vg userdata NanoVG 上下文
---@param cx number 中心 X
---@param cy number 中心 Y
---@param keyR number 琴键半径
---@param text string 标签内容 ("do", "C", "1" 等)
---@param color userdata nvgRGBA 文字颜色
---@param fontSize number 字号
function M.DrawNoteLabel(vg, cx, cy, keyR, text, color, fontSize)
    if not text or text == "" then return end

    nvgFontFace(vg, "kuaile")
    nvgFontSize(vg, fontSize)
    nvgFillColor(vg, color)
    nvgTextAlign(vg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)

    -- 文字位于琴键下半部 (中心偏下 35% 半径)
    local textY = cy + keyR * 0.35
    nvgText(vg, cx, textY, text)
end

return M
