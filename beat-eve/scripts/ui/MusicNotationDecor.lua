-- ============================================================================
-- MusicNotationDecor — 乐谱纸五线谱 / 音符 / 谱号装饰绘制
-- 被 EncyclopediaModal 和 CodexScreen 共用
-- ============================================================================

local M = {}

-- ── 颜色常量 ──
local LINE_RGB  = { 120, 90, 50 }
local NOTE_RGB  = { 110, 80, 40 }
local CLEF_RGB  = { 100, 70, 35 }
local FAINT_RGB = { 130, 100, 55 }

-- ========================================================================
-- 基础绘制元件
-- ========================================================================

--- 绘制一组五线谱（带微曲线）
function M.drawStaff(nvg, sx, sy, sw, gap, tilt, strokeW, lineColor)
    nvgSave(nvg)
    nvgTranslate(nvg, sx, sy)
    nvgRotate(nvg, tilt or 0)
    nvgStrokeColor(nvg, lineColor)
    nvgStrokeWidth(nvg, strokeW or 0.8)
    -- 微弧线代替纯直线，更有手绘感
    local waveMag = sw * 0.003  -- 波动幅度
    for i = 0, 4 do
        local ly = i * gap
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, 0, ly)
        -- 三段贝塞尔模拟自然弯曲
        nvgBezierTo(nvg,
            sw * 0.25, ly - waveMag,
            sw * 0.5,  ly + waveMag * 1.2,
            sw * 0.75, ly - waveMag * 0.8)
        nvgBezierTo(nvg,
            sw * 0.88, ly + waveMag * 0.5,
            sw * 0.95, ly - waveMag * 0.3,
            sw, ly + waveMag * 0.2)
        nvgStroke(nvg)
    end
    nvgRestore(nvg)
end

--- 绘制小节线
function M.drawBarLine(nvg, bx, by, gap, lineColor, strokeW)
    nvgSave(nvg)
    nvgStrokeColor(nvg, lineColor)
    nvgStrokeWidth(nvg, strokeW or 0.7)
    nvgBeginPath(nvg)
    nvgMoveTo(nvg, bx, by)
    nvgLineTo(nvg, bx, by + gap * 4)
    nvgStroke(nvg)
    nvgRestore(nvg)
end

--- 绘制实心音符（符头 + 符杆 + 可选符尾）
function M.drawNote(nvg, nx, ny, headRx, headRy, stemLen, rot, noteColor, flag)
    nvgSave(nvg)
    nvgTranslate(nvg, nx, ny)
    nvgRotate(nvg, rot or -0.3)
    -- 符头
    nvgFillColor(nvg, noteColor)
    nvgBeginPath(nvg)
    nvgEllipse(nvg, 0, 0, headRx or 3.5, headRy or 2.5)
    nvgFill(nvg)
    -- 符杆
    if stemLen and stemLen ~= 0 then
        local sx = (headRx or 3.5) - 0.3
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, sx, 0)
        nvgLineTo(nvg, sx, -stemLen)
        nvgStrokeColor(nvg, noteColor)
        nvgStrokeWidth(nvg, 0.8)
        nvgStroke(nvg)
        -- 符尾（八分音符风格弧线）
        if flag then
            nvgBeginPath(nvg)
            nvgMoveTo(nvg, sx, -stemLen)
            nvgBezierTo(nvg,
                sx + 5, -stemLen + 3,
                sx + 4, -stemLen + 8,
                sx + 1, -stemLen + 11)
            nvgStrokeWidth(nvg, 1.0)
            nvgStroke(nvg)
        end
    end
    nvgRestore(nvg)
end

--- 绘制空心音符（全音符/二分音符）
function M.drawHollowNote(nvg, nx, ny, rx, ry, rot, noteColor, stemLen)
    nvgSave(nvg)
    nvgTranslate(nvg, nx, ny)
    nvgRotate(nvg, rot or -0.25)
    nvgStrokeColor(nvg, noteColor)
    nvgStrokeWidth(nvg, 1.0)
    nvgBeginPath(nvg)
    nvgEllipse(nvg, 0, 0, rx or 5, ry or 3.5)
    nvgStroke(nvg)
    -- 可选符杆（二分音符）
    if stemLen and stemLen ~= 0 then
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, (rx or 5) - 0.5, 0)
        nvgLineTo(nvg, (rx or 5) - 0.5, -stemLen)
        nvgStrokeWidth(nvg, 0.8)
        nvgStroke(nvg)
    end
    nvgRestore(nvg)
end

--- 绘制高音谱号（手绘 S 曲线）
function M.drawTrebleClef(nvg, cx, cy, gap, clefColor)
    nvgSave(nvg)
    nvgStrokeColor(nvg, clefColor)
    nvgStrokeWidth(nvg, 1.3)
    nvgBeginPath(nvg)
    -- 主体 S 形（从上到下）
    nvgMoveTo(nvg, cx + 1, cy - gap * 2.2)
    nvgBezierTo(nvg, cx + 8, cy - gap * 2.0, cx + 7, cy - gap * 1.0, cx - 1, cy - gap * 0.2)
    nvgBezierTo(nvg, cx - 7, cy + gap * 0.5, cx - 5, cy + gap * 1.5, cx + 2, cy + gap * 1.8)
    nvgBezierTo(nvg, cx + 9, cy + gap * 1.4, cx + 7, cy + gap * 0.2, cx + 1, cy - gap * 0.5)
    nvgStroke(nvg)
    -- 顶部卷曲
    nvgBeginPath(nvg)
    nvgMoveTo(nvg, cx + 1, cy - gap * 2.2)
    nvgBezierTo(nvg, cx - 2, cy - gap * 2.6, cx + 3, cy - gap * 2.8, cx + 2, cy - gap * 2.2)
    nvgStroke(nvg)
    -- 底部小圈
    nvgBeginPath(nvg)
    nvgCircle(nvg, cx + 1, cy + gap * 2.0, 2.0)
    nvgFillColor(nvg, clefColor)
    nvgFill(nvg)
    nvgRestore(nvg)
end

--- 绘制低音谱号
function M.drawBassClef(nvg, cx, cy, gap, clefColor)
    nvgSave(nvg)
    nvgStrokeColor(nvg, clefColor)
    nvgStrokeWidth(nvg, 1.3)
    -- 主体弧线
    nvgBeginPath(nvg)
    nvgMoveTo(nvg, cx, cy - gap * 0.8)
    nvgBezierTo(nvg, cx + 8, cy - gap * 0.5, cx + 9, cy + gap * 0.4, cx + 4, cy + gap * 1.0)
    nvgBezierTo(nvg, cx, cy + gap * 1.3, cx - 4, cy + gap * 0.8, cx - 2, cy + gap * 0.1)
    nvgStroke(nvg)
    -- 起始圆点
    nvgFillColor(nvg, clefColor)
    nvgBeginPath(nvg)
    nvgCircle(nvg, cx, cy - gap * 0.8, 2.2)
    nvgFill(nvg)
    -- 两个点
    nvgBeginPath(nvg)
    nvgCircle(nvg, cx + 11, cy - gap * 0.1, 1.5)
    nvgFill(nvg)
    nvgBeginPath(nvg)
    nvgCircle(nvg, cx + 11, cy + gap * 0.5, 1.5)
    nvgFill(nvg)
    nvgRestore(nvg)
end

--- 绘制连杠音符组（连续 n 个八分音符 + 连杠）
function M.drawBeamedGroup(nvg, gx, gy, count, spacing, headRx, headRy, stemLen, rot, noteColor)
    nvgSave(nvg)
    nvgTranslate(nvg, gx, gy)
    local stemTops = {}
    for i = 0, count - 1 do
        local ox = i * spacing
        M.drawNote(nvg, ox, 0, headRx, headRy, stemLen, rot, noteColor, false)
        -- 记录符杆顶端位置（近似）
        local cosR = math.cos(rot or -0.3)
        local sinR = math.sin(rot or -0.3)
        local stx = ox + ((headRx or 3.5) - 0.3) * cosR
        local sty = -stemLen * cosR
        table.insert(stemTops, { stx, sty })
    end
    -- 连杠
    if #stemTops >= 2 then
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, stemTops[1][1], stemTops[1][2])
        for i = 2, #stemTops do
            nvgLineTo(nvg, stemTops[i][1], stemTops[i][2])
        end
        nvgStrokeColor(nvg, noteColor)
        nvgStrokeWidth(nvg, 1.5)
        nvgStroke(nvg)
    end
    nvgRestore(nvg)
end

--- 绘制四分休止符
function M.drawQuarterRest(nvg, rx, ry, scale, clefColor)
    nvgSave(nvg)
    nvgTranslate(nvg, rx, ry)
    nvgScale(nvg, scale or 1.0, scale or 1.0)
    nvgStrokeColor(nvg, clefColor)
    nvgStrokeWidth(nvg, 1.1)
    nvgBeginPath(nvg)
    nvgMoveTo(nvg, 0, -10)
    nvgBezierTo(nvg, 3, -7, 5, -4, 2, -1)
    nvgBezierTo(nvg, -1, 2, -3, 5, 1, 8)
    nvgBezierTo(nvg, 3, 10, 5, 12, 2, 14)
    nvgStroke(nvg)
    nvgRestore(nvg)
end

--- 绘制渐强/减弱记号
function M.drawHairpin(nvg, hx, hy, hw, hh, crescendo, color)
    nvgSave(nvg)
    nvgTranslate(nvg, hx, hy)
    nvgStrokeColor(nvg, color)
    nvgStrokeWidth(nvg, 0.9)
    nvgBeginPath(nvg)
    if crescendo then
        -- < 形
        nvgMoveTo(nvg, hw, -hh)
        nvgLineTo(nvg, 0, 0)
        nvgLineTo(nvg, hw, hh)
    else
        -- > 形
        nvgMoveTo(nvg, 0, -hh)
        nvgLineTo(nvg, hw, 0)
        nvgLineTo(nvg, 0, hh)
    end
    nvgStroke(nvg)
    nvgRestore(nvg)
end

--- 绘制连音线/圆弧 (slur)
function M.drawSlur(nvg, sx, sy, sw, sh, color)
    nvgSave(nvg)
    nvgStrokeColor(nvg, color)
    nvgStrokeWidth(nvg, 1.0)
    nvgBeginPath(nvg)
    nvgMoveTo(nvg, sx, sy)
    nvgBezierTo(nvg, sx + sw * 0.3, sy - sh, sx + sw * 0.7, sy - sh, sx + sw, sy)
    nvgStroke(nvg)
    nvgRestore(nvg)
end

--- 绘制升号 (#)
function M.drawSharp(nvg, px, py, size, color)
    nvgSave(nvg)
    nvgTranslate(nvg, px, py)
    nvgStrokeColor(nvg, color)
    nvgStrokeWidth(nvg, 0.8)
    local s = size or 5
    -- 两条竖线
    nvgBeginPath(nvg)
    nvgMoveTo(nvg, -s*0.2, -s)
    nvgLineTo(nvg, -s*0.2, s)
    nvgStroke(nvg)
    nvgBeginPath(nvg)
    nvgMoveTo(nvg, s*0.2, -s)
    nvgLineTo(nvg, s*0.2, s)
    nvgStroke(nvg)
    -- 两条斜横线
    nvgBeginPath(nvg)
    nvgMoveTo(nvg, -s*0.6, -s*0.25)
    nvgLineTo(nvg, s*0.6, -s*0.45)
    nvgStroke(nvg)
    nvgBeginPath(nvg)
    nvgMoveTo(nvg, -s*0.6, s*0.25)
    nvgLineTo(nvg, s*0.6, s*0.05)
    nvgStroke(nvg)
    nvgRestore(nvg)
end

--- 绘制降号 (b)
function M.drawFlat(nvg, px, py, size, color)
    nvgSave(nvg)
    nvgTranslate(nvg, px, py)
    nvgStrokeColor(nvg, color)
    nvgStrokeWidth(nvg, 0.9)
    local s = size or 5
    -- 竖线
    nvgBeginPath(nvg)
    nvgMoveTo(nvg, 0, -s * 1.2)
    nvgLineTo(nvg, 0, s * 0.5)
    nvgStroke(nvg)
    -- 弧形肚子
    nvgBeginPath(nvg)
    nvgMoveTo(nvg, 0, s * 0.5)
    nvgBezierTo(nvg, s * 0.8, s * 0.3, s * 0.8, -s * 0.4, 0, -s * 0.3)
    nvgStroke(nvg)
    nvgRestore(nvg)
end

-- ========================================================================
-- 场景级绘制（组合上面的基础元件）
-- ========================================================================

--- 为弹窗绘制装饰（EncyclopediaModal 用）——较小面积，适度装饰
function M.renderModalDecor(nvg, x, y, w, h, alpha)
    local la = math.floor(90 * alpha)
    local na = math.floor(75 * alpha)
    local fa = math.floor(50 * alpha)
    local lineColor = nvgRGBA(LINE_RGB[1], LINE_RGB[2], LINE_RGB[3], la)
    local noteColor = nvgRGBA(NOTE_RGB[1], NOTE_RGB[2], NOTE_RGB[3], na)
    local clefColor = nvgRGBA(CLEF_RGB[1], CLEF_RGB[2], CLEF_RGB[3], na)
    local faintColor = nvgRGBA(FAINT_RGB[1], FAINT_RGB[2], FAINT_RGB[3], fa)

    -- ── 五线谱组 1：左上（高音谱号 + 6 音符 + 小节线 + 连音线） ──
    local gap1 = 7
    local sw1 = w * 0.52
    M.drawStaff(nvg, x + w * 0.04, y + h * 0.10, sw1, gap1, -0.018, 0.8, lineColor)
    -- 高音谱号
    nvgSave(nvg)
    nvgTranslate(nvg, x + w * 0.04, y + h * 0.10)
    nvgRotate(nvg, -0.018)
    M.drawTrebleClef(nvg, 14, gap1 * 2, gap1, clefColor)
    nvgRestore(nvg)
    -- 小节线
    nvgSave(nvg)
    nvgTranslate(nvg, x + w * 0.04, y + h * 0.10)
    nvgRotate(nvg, -0.018)
    M.drawBarLine(nvg, sw1 * 0.45, 0, gap1, lineColor, 0.6)
    nvgRestore(nvg)
    -- 音符
    local notes1 = {
        { 0.18, 1.0, true },  { 0.28, 3.0, false }, { 0.38, 0.5, true },
        { 0.55, 2.5, false }, { 0.68, 1.5, true },  { 0.82, 3.5, false },
    }
    for _, np in ipairs(notes1) do
        M.drawNote(nvg, x + w * 0.04 + sw1 * np[1], y + h * 0.10 + gap1 * np[2],
            3.5, 2.5, 14, -0.3, noteColor, np[3])
    end
    -- 连音线
    M.drawSlur(nvg, x + w * 0.04 + sw1 * 0.18, y + h * 0.10 + gap1 * 0.5, sw1 * 0.20, 8, faintColor)

    -- ── 五线谱组 2：右下（低音谱号 + 5 音符 + 小节线） ──
    local gap2 = 6.5
    local sw2 = w * 0.48
    M.drawStaff(nvg, x + w * 0.46, y + h * 0.80, sw2, gap2, 0.015, 0.7, lineColor)
    nvgSave(nvg)
    nvgTranslate(nvg, x + w * 0.46, y + h * 0.80)
    nvgRotate(nvg, 0.015)
    M.drawBassClef(nvg, 12, gap2 * 1.5, gap2, clefColor)
    M.drawBarLine(nvg, sw2 * 0.5, 0, gap2, lineColor, 0.6)
    nvgRestore(nvg)
    local notes2 = {
        { 0.20, 2.5, true }, { 0.35, 0.5, false }, { 0.55, 3.5, true },
        { 0.70, 1.0, false }, { 0.85, 2.0, true },
    }
    for _, np in ipairs(notes2) do
        M.drawNote(nvg, x + w * 0.46 + sw2 * np[1], y + h * 0.80 + gap2 * np[2],
            3, 2.2, 12, -0.28, noteColor, np[3])
    end

    -- ── 右上角：连杠三音符 + 升号 ──
    M.drawBeamedGroup(nvg, x + w * 0.76, y + h * 0.06, 3, 14, 3.2, 2.3, 15, -0.3, noteColor)
    M.drawSharp(nvg, x + w * 0.75, y + h * 0.04, 5, faintColor)

    -- ── 左下角：全音符 + 降号 ──
    M.drawHollowNote(nvg, x + w * 0.08, y + h * 0.90, 5, 3.5, -0.25, noteColor, nil)
    M.drawFlat(nvg, x + w * 0.05, y + h * 0.89, 5, faintColor)

    -- ── 中右：二分音符 + 四分休止符 ──
    M.drawHollowNote(nvg, x + w * 0.88, y + h * 0.45, 4.5, 3, -0.2, noteColor, 16)
    M.drawQuarterRest(nvg, x + w * 0.92, y + h * 0.55, 1.0, faintColor)

    -- ── 底部中央：渐强记号 ──
    M.drawHairpin(nvg, x + w * 0.35, y + h * 0.94, 35, 4, true, faintColor)

    -- ── 左中：散落升号 ──
    M.drawSharp(nvg, x + w * 0.03, y + h * 0.50, 4, faintColor)
end

--- 为全屏页面绘制装饰（CodexScreen 用）——大面积，丰富装饰
function M.renderFullscreenDecor(nvg, x, y, w, h)
    local la = 75
    local na = 60
    local fa = 45
    local lineColor = nvgRGBA(LINE_RGB[1], LINE_RGB[2], LINE_RGB[3], la)
    local noteColor = nvgRGBA(NOTE_RGB[1], NOTE_RGB[2], NOTE_RGB[3], na)
    local clefColor = nvgRGBA(CLEF_RGB[1], CLEF_RGB[2], CLEF_RGB[3], na)
    local faintColor = nvgRGBA(FAINT_RGB[1], FAINT_RGB[2], FAINT_RGB[3], fa)

    -- ══════════════════════════════════════════════════════════
    -- 五线谱组 1：左上（高音谱号 + 8 音符 + 小节线 + 连音线）
    -- ══════════════════════════════════════════════════════════
    local gap1 = 7
    local sw1 = w * 0.52
    M.drawStaff(nvg, x + w * 0.03, y + h * 0.07, sw1, gap1, -0.02, 0.8, lineColor)
    nvgSave(nvg)
    nvgTranslate(nvg, x + w * 0.03, y + h * 0.07)
    nvgRotate(nvg, -0.02)
    M.drawTrebleClef(nvg, 14, gap1 * 2, gap1, clefColor)
    M.drawBarLine(nvg, sw1 * 0.35, 0, gap1, lineColor, 0.6)
    M.drawBarLine(nvg, sw1 * 0.68, 0, gap1, lineColor, 0.6)
    nvgRestore(nvg)
    local notes1 = {
        {0.14, 1.0, true},  {0.22, 3.0, false}, {0.30, 0.5, true},
        {0.42, 2.5, false}, {0.50, 1.5, true},  {0.58, 3.5, false},
        {0.72, 0.5, true},  {0.82, 2.0, false},
    }
    for _, np in ipairs(notes1) do
        M.drawNote(nvg, x + w * 0.03 + sw1 * np[1], y + h * 0.07 + gap1 * np[2],
            3.5, 2.5, 14, -0.3, noteColor, np[3])
    end
    M.drawSlur(nvg, x + w * 0.03 + sw1 * 0.14, y + h * 0.07 + gap1 * 0.3, sw1 * 0.16, 9, faintColor)
    M.drawSlur(nvg, x + w * 0.03 + sw1 * 0.50, y + h * 0.07 + gap1 * 0.8, sw1 * 0.12, 7, faintColor)

    -- ══════════════════════════════════════════════════════════
    -- 五线谱组 2：右下（低音谱号 + 7 音符 + 小节线）
    -- ══════════════════════════════════════════════════════════
    local gap2 = 6.5
    local sw2 = w * 0.50
    M.drawStaff(nvg, x + w * 0.44, y + h * 0.84, sw2, gap2, 0.015, 0.7, lineColor)
    nvgSave(nvg)
    nvgTranslate(nvg, x + w * 0.44, y + h * 0.84)
    nvgRotate(nvg, 0.015)
    M.drawBassClef(nvg, 12, gap2 * 1.5, gap2, clefColor)
    M.drawBarLine(nvg, sw2 * 0.4, 0, gap2, lineColor, 0.6)
    M.drawBarLine(nvg, sw2 * 0.75, 0, gap2, lineColor, 0.6)
    nvgRestore(nvg)
    local notes2 = {
        {0.18, 2.5, true},  {0.28, 0.5, false}, {0.38, 3.5, true},
        {0.48, 1.0, false}, {0.60, 2.0, true},  {0.72, 3.0, false},
        {0.85, 1.5, true},
    }
    for _, np in ipairs(notes2) do
        M.drawNote(nvg, x + w * 0.44 + sw2 * np[1], y + h * 0.84 + gap2 * np[2],
            3, 2.2, 12, -0.28, noteColor, np[3])
    end

    -- ══════════════════════════════════════════════════════════
    -- 五线谱组 3：右中偏上（短片段，4 音符 + 小节线）
    -- ══════════════════════════════════════════════════════════
    local gap3 = 6
    local sw3 = w * 0.30
    M.drawStaff(nvg, x + w * 0.64, y + h * 0.32, sw3, gap3, 0.01, 0.6, lineColor)
    nvgSave(nvg)
    nvgTranslate(nvg, x + w * 0.64, y + h * 0.32)
    nvgRotate(nvg, 0.01)
    M.drawBarLine(nvg, sw3 * 0.55, 0, gap3, lineColor, 0.5)
    nvgRestore(nvg)
    local notes3 = {
        {0.15, 1.0, true}, {0.35, 2.5, false},
        {0.65, 0.5, true}, {0.85, 3.0, false},
    }
    for _, np in ipairs(notes3) do
        M.drawNote(nvg, x + w * 0.64 + sw3 * np[1], y + h * 0.32 + gap3 * np[2],
            2.8, 2, 11, -0.3, noteColor, np[3])
    end
    M.drawSharp(nvg, x + w * 0.64 + sw3 * 0.12, y + h * 0.32 + gap3 * 0.5, 4, faintColor)

    -- ══════════════════════════════════════════════════════════
    -- 五线谱组 4：左下（高音谱号 + 5 音符 + 连音线）
    -- ══════════════════════════════════════════════════════════
    local gap4 = 6.5
    local sw4 = w * 0.38
    M.drawStaff(nvg, x + w * 0.05, y + h * 0.62, sw4, gap4, -0.012, 0.7, lineColor)
    nvgSave(nvg)
    nvgTranslate(nvg, x + w * 0.05, y + h * 0.62)
    nvgRotate(nvg, -0.012)
    M.drawTrebleClef(nvg, 12, gap4 * 2, gap4, clefColor)
    M.drawBarLine(nvg, sw4 * 0.55, 0, gap4, lineColor, 0.6)
    nvgRestore(nvg)
    local notes4 = {
        {0.20, 0.5, false}, {0.35, 2.0, true},
        {0.50, 3.5, false}, {0.70, 1.5, true}, {0.85, 2.5, false},
    }
    for _, np in ipairs(notes4) do
        M.drawNote(nvg, x + w * 0.05 + sw4 * np[1], y + h * 0.62 + gap4 * np[2],
            3.2, 2.3, 13, -0.3, noteColor, np[3])
    end
    M.drawSlur(nvg, x + w * 0.05 + sw4 * 0.20, y + h * 0.62 + gap4 * 0.0, sw4 * 0.30, 8, faintColor)

    -- ══════════════════════════════════════════════════════════
    -- 五线谱组 5：中上偏左（短片段，增加层次）
    -- ══════════════════════════════════════════════════════════
    local gap5 = 5.5
    local sw5 = w * 0.22
    M.drawStaff(nvg, x + w * 0.25, y + h * 0.25, sw5, gap5, 0.008, 0.5, lineColor)
    local notes5 = {
        {0.25, 1.5, true}, {0.55, 3.0, false}, {0.80, 0.5, true},
    }
    for _, np in ipairs(notes5) do
        M.drawNote(nvg, x + w * 0.25 + sw5 * np[1], y + h * 0.25 + gap5 * np[2],
            2.5, 1.8, 10, -0.3, noteColor, np[3])
    end

    -- ══════════════════════════════════════════════════════════
    -- 装饰元素
    -- ══════════════════════════════════════════════════════════

    -- 右上角：连杠三音符组
    M.drawBeamedGroup(nvg, x + w * 0.82, y + h * 0.05, 3, 14, 3.2, 2.3, 16, -0.3, noteColor)
    -- 右上角旁升号
    M.drawSharp(nvg, x + w * 0.80, y + h * 0.03, 5, faintColor)

    -- 中上：三连音组 + "3" 标记
    nvgSave(nvg)
    nvgTranslate(nvg, x + w * 0.40, y + h * 0.03)
    M.drawBeamedGroup(nvg, 0, 0, 3, 13, 2.8, 2, 14, -0.3, noteColor)
    nvgFontSize(nvg, 9)
    nvgFillColor(nvg, faintColor)
    nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_BOTTOM)
    nvgText(nvg, 13, -16, "3")
    nvgRestore(nvg)

    -- 左中：四分休止符
    M.drawQuarterRest(nvg, x + w * 0.10, y + h * 0.43, 1.1, faintColor)

    -- 右中偏下：二分音符
    M.drawHollowNote(nvg, x + w * 0.92, y + h * 0.22, 4.5, 3, -0.2, noteColor, 18)

    -- 右下角：散落双音符
    M.drawNote(nvg, x + w * 0.90, y + h * 0.68, 3, 2.2, 13, -0.3, noteColor, true)
    M.drawHollowNote(nvg, x + w * 0.80, y + h * 0.74, 4, 3, -0.2, noteColor, nil)

    -- 左下角：全音符 + 降号
    M.drawHollowNote(nvg, x + w * 0.06, y + h * 0.92, 5, 3.5, -0.25, noteColor, nil)
    M.drawFlat(nvg, x + w * 0.03, y + h * 0.91, 5, faintColor)

    -- 底部中央：渐强记号
    M.drawHairpin(nvg, x + w * 0.35, y + h * 0.95, 35, 4, true, faintColor)
    -- 底部偏右：减弱记号
    M.drawHairpin(nvg, x + w * 0.55, y + h * 0.93, 30, 3.5, false, faintColor)

    -- 左上散落：降号
    M.drawFlat(nvg, x + w * 0.02, y + h * 0.25, 4, faintColor)

    -- 右中：升号
    M.drawSharp(nvg, x + w * 0.95, y + h * 0.45, 4.5, faintColor)

    -- 中下偏左：连音线弧形
    M.drawSlur(nvg, x + w * 0.20, y + h * 0.88, w * 0.12, 6, faintColor)
end

return M
