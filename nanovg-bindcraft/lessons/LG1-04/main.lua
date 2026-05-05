-- ============================================================================
-- NanoVG BindCraft — LG1-04: 霓虹发光图标 (R3)
-- 风格: Neon / Cyberpunk
-- R3 改进: 图标下方反射光池 / 卡片间颜色渗透 / 光影立体感强化
-- ============================================================================

require "LuaScripts/Utilities/Sample"

local vg = nil
local fontNormal = -1
local logicalW, logicalH, dpr
local globalTime = 0

-- ============================================================================
-- Neon Palette
-- ============================================================================
local P = {
    bgTop       = { 6, 6, 16 },
    bgBottom    = { 2, 2, 8 },
    gridLine    = { 20, 28, 50 },

    noteCore     = { 255, 50, 180 },
    circuitCore  = { 0, 255, 220 },
    dataCore     = { 0, 255, 100 },
    wifiCore     = { 120, 130, 255 },
    powerCore    = { 255, 140, 30 },

    white        = { 255, 255, 255 },
    cardBg       = { 10, 12, 24 },
    cardBgLit    = { 16, 18, 34 },
    titleColor   = { 0, 255, 220 },
    subtitleGray = { 80, 90, 120 },
}

-- ============================================================================
-- Forward declarations
-- ============================================================================
local drawBackground, drawTitle, drawIconGrid, drawIconCard
local drawNoteIcon, drawCircuitIcon, drawDataIcon, drawWifiIcon, drawPowerIcon
local drawFooter
local rgba
local drawGlow, drawLineGlow, drawColorBleed

-- ============================================================================
-- Layout state
-- ============================================================================
local cardW, cardH = 0, 0
local gridStartX, gridStartY = 0, 0
local cardGap = 0
local cards = {}
local hoveredCard = nil
local enterTime = 0

local cardAccents = {
    { 255, 50, 180 },
    { 0, 255, 220 },
    { 0, 255, 100 },
    { 120, 130, 255 },
    { 255, 140, 30 },
}

-- ============================================================================
-- Utility
-- ============================================================================
rgba = function(c, a)
    return nvgRGBA(c[1], c[2], c[3], a or 255)
end

-- 伪随机（确定性）
local function hash(x, y, seed)
    local n = (x * 374761393 + y * 668265263 + (seed or 0) * 1274126177)
    n = (n ~ (n >> 13)) * 1103515245
    return ((n ~ (n >> 16)) & 0x7FFFFFFF) / 2147483647.0
end

-- ============================================================================
-- drawGlow — 4 层径向辉光（R2 增强）
-- ============================================================================
drawGlow = function(cx, cy, radius, color, intensity)
    intensity = intensity or 1.0

    -- 第 4 层（最外）：超大范围环境光染色
    local envR = radius * 5.0
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy, envR)
    nvgFillPaint(vg, nvgRadialGradient(vg, cx, cy,
        radius * 0.5, envR,
        nvgRGBA(color[1], color[2], color[3], math.floor(15 * intensity)),
        nvgRGBA(color[1], color[2], color[3], 0)))
    nvgFill(vg)

    -- 第 3 层：大范围辉光晕
    local outerR = radius * 3.0
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy, outerR)
    nvgFillPaint(vg, nvgRadialGradient(vg, cx, cy,
        radius * 0.2, outerR,
        nvgRGBA(color[1], color[2], color[3], math.floor(45 * intensity)),
        nvgRGBA(color[1], color[2], color[3], 0)))
    nvgFill(vg)

    -- 第 2 层：中层明显辉光
    local midR = radius * 1.8
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy, midR)
    nvgFillPaint(vg, nvgRadialGradient(vg, cx, cy,
        radius * 0.2, midR,
        nvgRGBA(color[1], color[2], color[3], math.floor(100 * intensity)),
        nvgRGBA(color[1], color[2], color[3], 0)))
    nvgFill(vg)

    -- 第 1 层：白芯高亮
    local innerR = radius * 0.9
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy, innerR)
    nvgFillPaint(vg, nvgRadialGradient(vg, cx, cy,
        0, innerR,
        nvgRGBA(255, 255, 255, math.floor(120 * intensity)),
        nvgRGBA(color[1], color[2], color[3], math.floor(50 * intensity))))
    nvgFill(vg)
end

-- ============================================================================
-- drawLineGlow — 5 遍线条辉光（R2 增强）
-- ============================================================================
drawLineGlow = function(drawPathFn, color, lineW, intensity)
    intensity = intensity or 1.0

    -- 最外辉光（极粗模糊线）
    drawPathFn()
    nvgStrokeWidth(vg, lineW * 6.0)
    nvgStrokeColor(vg, nvgRGBA(color[1], color[2], color[3], math.floor(12 * intensity)))
    nvgStroke(vg)

    -- 外层辉光
    drawPathFn()
    nvgStrokeWidth(vg, lineW * 3.5)
    nvgStrokeColor(vg, nvgRGBA(color[1], color[2], color[3], math.floor(30 * intensity)))
    nvgStroke(vg)

    -- 中层辉光
    drawPathFn()
    nvgStrokeWidth(vg, lineW * 2.0)
    nvgStrokeColor(vg, nvgRGBA(color[1], color[2], color[3], math.floor(70 * intensity)))
    nvgStroke(vg)

    -- 核心线
    drawPathFn()
    nvgStrokeWidth(vg, lineW)
    nvgStrokeColor(vg, nvgRGBA(color[1], color[2], color[3], math.floor(240 * intensity)))
    nvgStroke(vg)

    -- 内核白线
    drawPathFn()
    nvgStrokeWidth(vg, lineW * 0.35)
    nvgStrokeColor(vg, nvgRGBA(255, 255, 255, math.floor(160 * intensity)))
    nvgStroke(vg)
end

-- ============================================================================
-- drawColorBleed — 颜色向卡片底部溢出
-- ============================================================================
drawColorBleed = function(cx, cy, radius, color, intensity)
    -- 向下方延伸的椭圆染色（R3: alpha 增强）
    local bleedW = radius * 2.8
    local bleedH = radius * 2.0
    nvgBeginPath(vg)
    nvgEllipse(vg, cx, cy + radius * 0.5, bleedW, bleedH)
    nvgFillPaint(vg, nvgRadialGradient(vg, cx, cy + radius * 0.3,
        radius * 0.2, radius * 2.2,
        nvgRGBA(color[1], color[2], color[3], math.floor(28 * intensity)),
        nvgRGBA(color[1], color[2], color[3], 0)))
    nvgFill(vg)
end

-- ============================================================================
-- recalcLayout
-- ============================================================================
local function recalcLayout()
    local cols
    if logicalW < 500 then cols = 2
    elseif logicalW < 800 then cols = 3
    else cols = 5 end

    local marginX = 20
    local marginTop = 72
    local marginBot = 28
    local maxGap = 14

    local rows = math.ceil(5 / cols)
    local availW = logicalW - marginX * 2
    local availH = logicalH - marginTop - marginBot

    local maxCardW = math.floor((availW - (cols - 1) * maxGap) / cols)
    local maxCardH = math.floor((availH - (rows - 1) * maxGap) / rows)

    cardW = math.min(maxCardW, 210)
    cardH = math.min(cardW * 1.35 + 36, maxCardH)
    cardGap = math.min(maxGap, math.floor(cardW * 0.06))

    local totalW = cols * cardW + (cols - 1) * cardGap
    local totalH = rows * cardH + (rows - 1) * cardGap
    gridStartX = math.floor((logicalW - totalW) / 2)
    gridStartY = math.floor(marginTop + (availH - totalH) / 2)

    cards = {}
    local iconNames = { "NOTE", "CIRCUIT", "DATA", "WIFI", "POWER" }
    for i = 1, 5 do
        local col = (i - 1) % cols
        local row = math.floor((i - 1) / cols)
        cards[i] = {
            x = gridStartX + col * (cardW + cardGap),
            y = gridStartY + row * (cardH + cardGap),
            w = cardW,
            h = cardH,
            name = iconNames[i],
            hovered = false,
            scaleT = 1.0,
        }
    end
end

-- ============================================================================
-- Start / Stop / HandleRender
-- ============================================================================
function Start()
    SampleStart()
    vg = nvgCreate(1)
    if vg == nil then return end

    fontNormal = nvgCreateFont(vg, "misans", "Fonts/MiSans-Regular.ttf")

    local g = GetGraphics()
    dpr = g:GetDPR()
    logicalW = g:GetWidth() / dpr
    logicalH = g:GetHeight() / dpr

    recalcLayout()
    SampleInitMouseMode(MM_FREE)
    SubscribeToEvent(vg, "NanoVGRender", "HandleRender")
end

function Stop()
    if vg then nvgDelete(vg); vg = nil end
end

function HandleRender(eventType, eventData)
    if vg == nil then return end

    local g = GetGraphics()
    local pw, ph = g:GetWidth(), g:GetHeight()
    dpr = g:GetDPR()
    logicalW = pw / dpr
    logicalH = ph / dpr
    globalTime = GetTime():GetElapsedTime()

    if enterTime == 0 then enterTime = globalTime end

    local mousePos = input:GetMousePosition()
    local mx, my = mousePos.x / dpr, mousePos.y / dpr
    hoveredCard = nil
    for i, c in ipairs(cards) do
        c.hovered = mx >= c.x and mx <= c.x + c.w and my >= c.y and my <= c.y + c.h
        if c.hovered then hoveredCard = i end
        local target = c.hovered and 1.04 or 1.0
        c.scaleT = c.scaleT + (target - c.scaleT) * 0.016 * 12
    end

    nvgBeginFrame(vg, pw, ph, 1.0)
    nvgSave(vg)
    nvgScale(vg, dpr, dpr)

    drawBackground()
    drawTitle()
    drawIconGrid()
    drawFooter()

    nvgRestore(vg)
    nvgEndFrame(vg)
end

-- ============================================================================
-- drawBackground — 深色赛博背景 (R2: 更可见的网格 + 交叉点亮点)
-- ============================================================================
drawBackground = function()
    -- 渐变底色
    nvgBeginPath(vg)
    nvgRect(vg, 0, 0, logicalW, logicalH)
    nvgFillPaint(vg, nvgLinearGradient(vg, 0, 0, 0, logicalH,
        rgba(P.bgTop), rgba(P.bgBottom)))
    nvgFill(vg)

    -- 赛博网格（R2: 更亮）
    local spacing = 32
    nvgStrokeWidth(vg, 0.5)
    nvgStrokeColor(vg, rgba(P.gridLine, 30))
    for x = 0, logicalW, spacing do
        nvgBeginPath(vg)
        nvgMoveTo(vg, x, 0)
        nvgLineTo(vg, x, logicalH)
        nvgStroke(vg)
    end
    for y = 0, logicalH, spacing do
        nvgBeginPath(vg)
        nvgMoveTo(vg, 0, y)
        nvgLineTo(vg, logicalW, y)
        nvgStroke(vg)
    end

    -- 网格交叉点亮点（稀疏分布）
    for gx = 0, logicalW, spacing do
        for gy = 0, logicalH, spacing do
            local h = hash(gx, gy, 42)
            if h < 0.08 then
                local flicker = 0.5 + 0.5 * math.sin(globalTime * (1.5 + h * 3) + h * 20)
                local a = math.floor(25 * flicker)
                nvgBeginPath(vg)
                nvgCircle(vg, gx, gy, 1.5)
                nvgFillColor(vg, nvgRGBA(0, 255, 220, a))
                nvgFill(vg)
            end
        end
    end

    -- 扫描线
    for sy = 0, logicalH, 3 do
        nvgBeginPath(vg)
        nvgRect(vg, 0, sy, logicalW, 1)
        nvgFillColor(vg, nvgRGBA(0, 0, 0, 10))
        nvgFill(vg)
    end

    -- 暗角
    local vR = logicalW * 0.8
    nvgBeginPath(vg)
    nvgRect(vg, 0, 0, logicalW, logicalH)
    nvgFillPaint(vg, nvgRadialGradient(vg,
        logicalW * 0.5, logicalH * 0.5,
        vR * 0.35, vR,
        nvgRGBA(0, 0, 0, 0), nvgRGBA(0, 0, 0, 80)))
    nvgFill(vg)
end

-- ============================================================================
-- drawTitle — 霓虹标题 (R2: 更强辉光 + 下划线)
-- ============================================================================
drawTitle = function()
    local cx = logicalW * 0.5
    local elapsed = globalTime - enterTime
    local titleA = math.floor(255 * math.min(1, elapsed / 0.6))
    local pulse = 0.85 + 0.15 * math.sin(globalTime * 2.5)
    local tc = P.titleColor

    nvgFontFace(vg, "misans")
    nvgFontSize(vg, 24)
    nvgTextAlign(vg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)

    -- 超外层辉光
    nvgFillColor(vg, nvgRGBA(tc[1], tc[2], tc[3], math.floor(15 * pulse * titleA / 255)))
    nvgFontBlur(vg, 14)
    nvgText(vg, cx, 32, "NEON GLOW ICONS")

    -- 外层辉光
    nvgFillColor(vg, nvgRGBA(tc[1], tc[2], tc[3], math.floor(40 * pulse * titleA / 255)))
    nvgFontBlur(vg, 8)
    nvgText(vg, cx, 32, "NEON GLOW ICONS")

    -- 中层辉光
    nvgFillColor(vg, nvgRGBA(tc[1], tc[2], tc[3], math.floor(80 * pulse * titleA / 255)))
    nvgFontBlur(vg, 3)
    nvgText(vg, cx, 32, "NEON GLOW ICONS")

    -- 核心文字
    nvgFontBlur(vg, 0)
    nvgFillColor(vg, nvgRGBA(tc[1], tc[2], tc[3], titleA))
    nvgText(vg, cx, 32, "NEON GLOW ICONS")

    -- 标题下划线辉光
    local lineW = 100
    drawLineGlow(function()
        nvgBeginPath(vg)
        nvgMoveTo(vg, cx - lineW, 46)
        nvgLineTo(vg, cx + lineW, 46)
    end, tc, 1.0, pulse * 0.5 * titleA / 255)

    -- 副标题
    local subA = math.floor(180 * math.min(1, math.max(0, (elapsed - 0.3) / 0.5)))
    nvgFontSize(vg, 11)
    nvgFillColor(vg, rgba(P.subtitleGray, subA))
    nvgText(vg, cx, 58, "Multi-Layer Glow  ·  Color Bleed  ·  Line Breathing")
end

-- ============================================================================
-- drawFooter
-- ============================================================================
drawFooter = function()
    nvgFontFace(vg, "misans")
    nvgFontSize(vg, 10)
    nvgTextAlign(vg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    nvgFillColor(vg, rgba(P.subtitleGray, 120))
    nvgText(vg, logicalW * 0.5, logicalH - 14, "NanoVG BindCraft · LG1-04 · Neon Glow Icons")
end

-- ============================================================================
-- drawIconGrid
-- ============================================================================
drawIconGrid = function()
    local elapsed = globalTime - enterTime
    local drawFns = { drawNoteIcon, drawCircuitIcon, drawDataIcon, drawWifiIcon, drawPowerIcon }

    -- R3: 卡片间颜色渗透 — 相邻卡片的辉光互相影响
    for i, c in ipairs(cards) do
        local delay = (i - 1) * 0.12
        local cardT = math.min(1, math.max(0, (elapsed - delay) / 0.4))
        if cardT > 0 then
            local accentC = cardAccents[i]
            local bleedCx = c.x + c.w * 0.5
            local bleedCy = c.y + c.h * 0.5
            local bleedR = c.w * 0.9
            local bleedA = math.floor(8 * cardT)

            nvgBeginPath(vg)
            nvgCircle(vg, bleedCx, bleedCy, bleedR)
            nvgFillPaint(vg, nvgRadialGradient(vg, bleedCx, bleedCy,
                bleedR * 0.3, bleedR,
                nvgRGBA(accentC[1], accentC[2], accentC[3], bleedA),
                nvgRGBA(accentC[1], accentC[2], accentC[3], 0)))
            nvgFill(vg)
        end
    end

    for i, c in ipairs(cards) do
        local delay = (i - 1) * 0.12
        local cardT = math.min(1, math.max(0, (elapsed - delay) / 0.4))
        if cardT <= 0 then goto continue end

        local easeT = 1 - (1 - cardT) ^ 3
        local offsetY = (1 - easeT) * 30
        local alpha = math.floor(255 * easeT)

        nvgSave(vg)
        nvgGlobalAlpha(vg, alpha / 255)

        local cx = c.x + c.w * 0.5
        local cy = c.y + c.h * 0.5 + offsetY
        nvgTranslate(vg, cx, cy)
        nvgScale(vg, c.scaleT, c.scaleT)
        nvgTranslate(vg, -cx, -cy)

        drawIconCard(c.x, c.y + offsetY, c.w, c.h, c.name, i, drawFns[i])

        nvgRestore(vg)
        ::continue::
    end
end

-- ============================================================================
-- drawIconCard — 卡片 + 颜色溢出 (R2: 加强底部色带 + 颜色溢出到卡片)
-- ============================================================================
drawIconCard = function(x, y, w, h, name, idx, drawFn)
    local r = 8
    local accentC = cardAccents[idx]
    local isHover = hoveredCard == idx

    -- 卡片外围颜色染色（color bleed 到卡片外）
    nvgBeginPath(vg)
    nvgRoundedRect(vg, x - 8, y - 8, w + 16, h + 16, r + 4)
    nvgFillPaint(vg, nvgBoxGradient(vg, x, y, w, h, r, 20,
        nvgRGBA(accentC[1], accentC[2], accentC[3], isHover and 12 or 6),
        nvgRGBA(accentC[1], accentC[2], accentC[3], 0)))
    nvgFill(vg)

    -- 卡片背景
    local bg = isHover and P.cardBgLit or P.cardBg
    nvgBeginPath(vg)
    nvgRoundedRect(vg, x, y, w, h, r)
    nvgFillColor(vg, rgba(bg))
    nvgFill(vg)

    -- 卡片内部底色 — 微弱霓虹色调（color bleed inside）
    nvgBeginPath(vg)
    nvgRoundedRect(vg, x, y, w, h, r)
    nvgFillPaint(vg, nvgLinearGradient(vg, x, y + h * 0.4, x, y + h,
        nvgRGBA(accentC[1], accentC[2], accentC[3], 0),
        nvgRGBA(accentC[1], accentC[2], accentC[3], isHover and 18 or 8)))
    nvgFill(vg)

    -- 边框
    local borderA = isHover and 70 or 30
    nvgBeginPath(vg)
    nvgRoundedRect(vg, x + 0.5, y + 0.5, w - 1, h - 1, r)
    nvgStrokeWidth(vg, 1.0)
    nvgStrokeColor(vg, nvgRGBA(accentC[1], accentC[2], accentC[3], borderA))
    nvgStroke(vg)

    -- 图标区域
    local iconAreaY = y + 8
    local iconAreaH = h - 44
    local bgR = math.min(w - 12, iconAreaH) * 0.48  -- R2: 放大图标
    local bgCx = x + w * 0.5
    local bgCy = iconAreaY + iconAreaH * 0.48

    -- 绘制图标
    if drawFn then
        nvgSave(vg)
        nvgIntersectScissor(vg, x + 1, y + 1, w - 2, h - 2)
        drawFn(bgCx, bgCy, bgR, idx)
        nvgRestore(vg)
    end

    -- R3: 图标下方反射光池 — 模拟霓虹灯照在桌面的明亮反射
    local reflPoolY = bgCy + bgR * 0.85
    local reflPoolW = bgR * 1.6
    local reflPoolH = bgR * 0.5
    local reflBreath = 0.7 + 0.3 * math.sin(globalTime * 1.8 + idx * 0.9)

    -- 反射层 1: 大范围淡色
    nvgSave(vg)
    nvgIntersectScissor(vg, x + 1, y + 1, w - 2, h - 2)
    nvgBeginPath(vg)
    nvgEllipse(vg, bgCx, reflPoolY, reflPoolW, reflPoolH)
    nvgFillPaint(vg, nvgRadialGradient(vg, bgCx, reflPoolY,
        reflPoolW * 0.1, reflPoolW * 0.8,
        nvgRGBA(accentC[1], accentC[2], accentC[3], math.floor(30 * reflBreath)),
        nvgRGBA(accentC[1], accentC[2], accentC[3], 0)))
    nvgFill(vg)

    -- 反射层 2: 核心亮斑（更窄更亮）
    nvgBeginPath(vg)
    nvgEllipse(vg, bgCx, reflPoolY, reflPoolW * 0.5, reflPoolH * 0.4)
    nvgFillPaint(vg, nvgRadialGradient(vg, bgCx, reflPoolY,
        0, reflPoolW * 0.4,
        nvgRGBA(accentC[1], accentC[2], accentC[3], math.floor(45 * reflBreath)),
        nvgRGBA(accentC[1], accentC[2], accentC[3], 0)))
    nvgFill(vg)

    -- 反射层 3: 白色高光核心（最亮最窄）
    nvgBeginPath(vg)
    nvgEllipse(vg, bgCx, reflPoolY, reflPoolW * 0.2, reflPoolH * 0.2)
    nvgFillPaint(vg, nvgRadialGradient(vg, bgCx, reflPoolY,
        0, reflPoolW * 0.15,
        nvgRGBA(255, 255, 255, math.floor(20 * reflBreath)),
        nvgRGBA(accentC[1], accentC[2], accentC[3], 0)))
    nvgFill(vg)
    nvgRestore(vg)

    -- 底部霓虹色带 — 更亮 + 向上辉光溢出
    local barY = y + h - 6
    local barH = 3

    -- 色带向上辉光
    nvgBeginPath(vg)
    nvgRoundedRect(vg, x + 2, barY - 18, w - 4, 22, 3)
    nvgFillPaint(vg, nvgLinearGradient(vg, x, barY - 18, x, barY + barH,
        nvgRGBA(accentC[1], accentC[2], accentC[3], 0),
        nvgRGBA(accentC[1], accentC[2], accentC[3], 35)))
    nvgFill(vg)

    -- 实心色带
    nvgBeginPath(vg)
    nvgRoundedRect(vg, x + 6, barY, w - 12, barH, 1.5)
    nvgFillColor(vg, nvgRGBA(accentC[1], accentC[2], accentC[3], 200))
    nvgFill(vg)

    -- 色带外辉光（boxGradient）
    nvgBeginPath(vg)
    nvgRoundedRect(vg, x, barY - 6, w, barH + 12, 3)
    nvgFillPaint(vg, nvgBoxGradient(vg, x + 6, barY, w - 12, barH, 1.5, 8,
        nvgRGBA(accentC[1], accentC[2], accentC[3], 50),
        nvgRGBA(accentC[1], accentC[2], accentC[3], 0)))
    nvgFill(vg)

    -- 名称标签 — 霓虹色 + 微辉光
    nvgFontFace(vg, "misans")
    nvgFontSize(vg, 11)
    nvgTextAlign(vg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)

    -- 名称辉光
    nvgFontBlur(vg, 4)
    nvgFillColor(vg, nvgRGBA(accentC[1], accentC[2], accentC[3], 50))
    nvgText(vg, x + w * 0.5, y + h - 20, name)

    nvgFontBlur(vg, 0)
    nvgFillColor(vg, nvgRGBA(accentC[1], accentC[2], accentC[3], 220))
    nvgText(vg, x + w * 0.5, y + h - 20, name)
end

-- ============================================================================
-- 音符图标 — 洋红霓虹 ♪ (R2: 放大 + 更强辉光 + 更多粒子)
-- ============================================================================
drawNoteIcon = function(cx, cy, bgR, idx)
    local color = P.noteCore
    local s = bgR * 0.75   -- R2: 放大
    local breath = 0.8 + 0.2 * math.sin(globalTime * 2.0)

    -- 颜色溢出
    drawColorBleed(cx, cy, bgR, color, breath * 0.6)

    -- 底光
    drawGlow(cx, cy, bgR * 0.5, color, breath * 0.6)

    local lw = math.max(2.0, s * 0.09)

    -- 音符尺寸
    local headCx = cx - s * 0.25
    local headCy = cy + s * 0.45
    local headRx = s * 0.38
    local headRy = s * 0.26

    local stemX = headCx + headRx * 0.85
    local stemBot = headCy - headRy * 0.3
    local stemTop = cy - s * 0.75

    -- 杆
    drawLineGlow(function()
        nvgBeginPath(vg)
        nvgMoveTo(vg, stemX, stemBot)
        nvgLineTo(vg, stemX, stemTop)
    end, color, lw, breath)

    -- 旗
    drawLineGlow(function()
        nvgBeginPath(vg)
        nvgMoveTo(vg, stemX, stemTop)
        nvgBezierTo(vg,
            stemX + s * 0.55, stemTop + s * 0.08,
            stemX + s * 0.45, stemTop + s * 0.4,
            stemX + s * 0.12, stemTop + s * 0.5)
    end, color, lw, breath)

    -- 音符头辉光层
    nvgBeginPath(vg)
    nvgEllipse(vg, headCx, headCy, headRx * 3.0, headRy * 3.0)
    nvgFillPaint(vg, nvgRadialGradient(vg, headCx, headCy,
        headRx * 0.3, headRx * 3.0,
        nvgRGBA(color[1], color[2], color[3], math.floor(35 * breath)),
        nvgRGBA(color[1], color[2], color[3], 0)))
    nvgFill(vg)

    nvgBeginPath(vg)
    nvgEllipse(vg, headCx, headCy, headRx * 1.8, headRy * 1.8)
    nvgFillPaint(vg, nvgRadialGradient(vg, headCx, headCy,
        headRx * 0.2, headRx * 1.8,
        nvgRGBA(color[1], color[2], color[3], math.floor(80 * breath)),
        nvgRGBA(color[1], color[2], color[3], 0)))
    nvgFill(vg)

    -- 实心头
    nvgBeginPath(vg)
    nvgEllipse(vg, headCx, headCy, headRx, headRy)
    nvgFillColor(vg, nvgRGBA(color[1], color[2], color[3], math.floor(240 * breath)))
    nvgFill(vg)

    -- 头高光
    nvgBeginPath(vg)
    nvgEllipse(vg, headCx - headRx * 0.15, headCy - headRy * 0.2, headRx * 0.45, headRy * 0.35)
    nvgFillColor(vg, nvgRGBA(255, 255, 255, math.floor(100 * breath)))
    nvgFill(vg)

    -- 旗端辉光点
    local flagEndX = stemX + s * 0.12
    local flagEndY = stemTop + s * 0.5
    drawGlow(flagEndX, flagEndY, s * 0.08, color, breath * 0.8)

    -- 浮动粒子 — 3 个循环轨道
    for pi = 0, 2 do
        local angle = globalTime * (1.2 + pi * 0.3) + pi * 2.09
        local dist = s * (0.6 + 0.15 * math.sin(globalTime * 0.7 + pi))
        local px = cx + math.cos(angle) * dist * 0.8
        local py = cy + math.sin(angle) * dist * 0.6
        local pa = math.floor(140 * (0.5 + 0.5 * math.sin(globalTime * 3 + pi * 1.5)) * breath)
        local pr = 1.5 + 0.5 * math.sin(globalTime * 4 + pi)

        -- 粒子辉光
        nvgBeginPath(vg)
        nvgCircle(vg, px, py, pr * 4)
        nvgFillPaint(vg, nvgRadialGradient(vg, px, py, 0, pr * 4,
            nvgRGBA(color[1], color[2], color[3], math.floor(pa * 0.3)),
            nvgRGBA(color[1], color[2], color[3], 0)))
        nvgFill(vg)

        nvgBeginPath(vg)
        nvgCircle(vg, px, py, pr)
        nvgFillColor(vg, nvgRGBA(255, 255, 255, pa))
        nvgFill(vg)
    end
end

-- ============================================================================
-- 电路板图标 — 青色霓虹 (R2: 更大 + 更亮节点 + 电流粒子)
-- ============================================================================
drawCircuitIcon = function(cx, cy, bgR, idx)
    local color = P.circuitCore
    local s = bgR * 0.7  -- R2: 放大
    local breath = 0.8 + 0.2 * math.sin(globalTime * 1.8 + 0.5)

    -- 颜色溢出
    drawColorBleed(cx, cy, bgR, color, breath * 0.5)

    -- 底光
    drawGlow(cx, cy, bgR * 0.45, color, breath * 0.5)

    local lw = math.max(1.8, s * 0.07)
    local chipS = s * 0.32

    -- 芯片辉光
    nvgBeginPath(vg)
    nvgRect(vg, cx - chipS * 2.5, cy - chipS * 2.5, chipS * 5, chipS * 5)
    nvgFillPaint(vg, nvgBoxGradient(vg, cx - chipS, cy - chipS, chipS * 2, chipS * 2,
        3, chipS * 2,
        nvgRGBA(color[1], color[2], color[3], math.floor(40 * breath)),
        nvgRGBA(color[1], color[2], color[3], 0)))
    nvgFill(vg)

    -- 芯片核心框
    drawLineGlow(function()
        nvgBeginPath(vg)
        nvgRect(vg, cx - chipS, cy - chipS, chipS * 2, chipS * 2)
    end, color, lw, breath)

    -- 引脚 — 上下左右各 2 条
    local pins = {
        { cx - chipS * 0.5, cy - chipS, cx - chipS * 0.5, cy - s * 0.85 },
        { cx + chipS * 0.5, cy - chipS, cx + chipS * 0.5, cy - s * 0.65,
          cx + s * 0.65, cy - s * 0.65 },
        { cx - chipS * 0.5, cy + chipS, cx - chipS * 0.5, cy + s * 0.65,
          cx - s * 0.55, cy + s * 0.65 },
        { cx + chipS * 0.5, cy + chipS, cx + chipS * 0.5, cy + s * 0.85 },
        { cx - chipS, cy - chipS * 0.5, cx - s * 0.8, cy - chipS * 0.5 },
        { cx - chipS, cy + chipS * 0.5, cx - s * 0.6, cy + chipS * 0.5,
          cx - s * 0.6, cy + s * 0.5 },
        { cx + chipS, cy - chipS * 0.5, cx + s * 0.7, cy - chipS * 0.5,
          cx + s * 0.7, cy - s * 0.55 },
        { cx + chipS, cy + chipS * 0.5, cx + s * 0.9, cy + chipS * 0.5 },
    }

    for pi, pin in ipairs(pins) do
        local pinBreath = 0.7 + 0.3 * math.sin(globalTime * 2.0 + pi * 0.8)

        drawLineGlow(function()
            nvgBeginPath(vg)
            nvgMoveTo(vg, pin[1], pin[2])
            nvgLineTo(vg, pin[3], pin[4])
            if pin[5] then nvgLineTo(vg, pin[5], pin[6]) end
        end, color, lw * 0.8, pinBreath * 0.8)

        -- 端点节点 — 更大辉光
        local ex = pin[5] or pin[3]
        local ey = pin[6] or pin[4]
        local nodeR = lw * 1.5

        -- 节点辉光
        drawGlow(ex, ey, nodeR * 1.2, color, pinBreath * 0.7)

        -- 节点核心
        nvgBeginPath(vg)
        nvgCircle(vg, ex, ey, nodeR)
        nvgFillColor(vg, nvgRGBA(color[1], color[2], color[3], math.floor(220 * pinBreath)))
        nvgFill(vg)
        nvgBeginPath(vg)
        nvgCircle(vg, ex, ey, nodeR * 0.4)
        nvgFillColor(vg, nvgRGBA(255, 255, 255, math.floor(130 * pinBreath)))
        nvgFill(vg)

        -- 电流粒子 — 沿线路流动
        local flowT = (globalTime * 1.5 + pi * 0.4) % 1.0
        local fx, fy
        if pin[5] then
            -- 折线：先到中间点再到终点
            local halfT = flowT * 2
            if halfT < 1 then
                fx = pin[1] + (pin[3] - pin[1]) * halfT
                fy = pin[2] + (pin[4] - pin[2]) * halfT
            else
                local t2 = halfT - 1
                fx = pin[3] + (pin[5] - pin[3]) * t2
                fy = pin[4] + (pin[6] - pin[4]) * t2
            end
        else
            fx = pin[1] + (pin[3] - pin[1]) * flowT
            fy = pin[2] + (pin[4] - pin[2]) * flowT
        end
        local flowA = math.floor(180 * (1 - math.abs(flowT - 0.5) * 2))
        nvgBeginPath(vg)
        nvgCircle(vg, fx, fy, lw * 0.8)
        nvgFillColor(vg, nvgRGBA(255, 255, 255, flowA))
        nvgFill(vg)
    end

    -- 中心 LED
    local ledFrame = math.floor(globalTime * 4) % 3
    if ledFrame < 2 then
        local ledA = ledFrame == 0 and 220 or 140
        drawGlow(cx, cy, chipS * 0.3, color, breath * (ledA / 220))
        nvgBeginPath(vg)
        nvgCircle(vg, cx, cy, chipS * 0.2)
        nvgFillColor(vg, nvgRGBA(255, 255, 255, math.floor(ledA * breath * 0.6)))
        nvgFill(vg)
    end
end

-- ============================================================================
-- 数据流图标 — 绿色霓虹 Matrix 风 (R2: 更大 + 更密 + 反射)
-- ============================================================================
drawDataIcon = function(cx, cy, bgR, idx)
    local color = P.dataCore
    local s = bgR * 0.75  -- R2: 放大
    local breath = 0.85 + 0.15 * math.sin(globalTime * 2.2 + 1.0)

    -- 颜色溢出
    drawColorBleed(cx, cy, bgR, color, breath * 0.5)

    -- 底光
    drawGlow(cx, cy, bgR * 0.4, color, breath * 0.4)

    -- 7 列数据柱（R2: 更密）
    local cols = 7
    local colSpacing = s * 1.8 / (cols + 1)
    local blockH = math.max(2.5, s * 0.07)
    local blockGap = blockH * 0.35

    for c = 1, cols do
        local colX = cx - s * 0.9 + c * colSpacing
        local phase = c * 1.3 + globalTime * 2.8
        local maxH = s * (0.4 + 0.55 * math.abs(math.sin(phase)))

        local numBlocks = math.floor(maxH / (blockH + blockGap))
        local groundY = cy + s * 0.65

        -- 柱底辉光
        nvgBeginPath(vg)
        nvgCircle(vg, colX, groundY, blockH * 2.5)
        nvgFillPaint(vg, nvgRadialGradient(vg, colX, groundY, 0, blockH * 2.5,
            nvgRGBA(color[1], color[2], color[3], math.floor(25 * breath)),
            nvgRGBA(color[1], color[2], color[3], 0)))
        nvgFill(vg)

        for b = 1, numBlocks do
            local by = groundY - (b - 1) * (blockH + blockGap)
            local ratio = b / numBlocks
            local blockA = math.floor((40 + 200 * ratio) * breath)
            local blockW = blockH * 0.75

            -- 方块辉光
            if ratio > 0.6 then
                nvgBeginPath(vg)
                nvgCircle(vg, colX, by - blockH * 0.5, blockH * 2)
                nvgFillPaint(vg, nvgRadialGradient(vg, colX, by - blockH * 0.5, 0, blockH * 2,
                    nvgRGBA(color[1], color[2], color[3], math.floor(20 * ratio * breath)),
                    nvgRGBA(color[1], color[2], color[3], 0)))
                nvgFill(vg)
            end

            nvgBeginPath(vg)
            nvgRoundedRect(vg, colX - blockW * 0.5, by - blockH, blockW, blockH, 0.5)
            nvgFillColor(vg, nvgRGBA(color[1], color[2], color[3], blockA))
            nvgFill(vg)
        end

        -- 顶部白色亮头
        if numBlocks > 0 then
            local topY = groundY - (numBlocks - 1) * (blockH + blockGap) - blockH
            drawGlow(colX, topY, blockH * 0.8, color, breath * 0.8)
            nvgBeginPath(vg)
            nvgCircle(vg, colX, topY, blockH * 0.5)
            nvgFillColor(vg, nvgRGBA(255, 255, 255, math.floor(200 * breath)))
            nvgFill(vg)
        end

        -- 地面反射（镜像淡化）
        local reflectBlocks = math.min(3, numBlocks)
        for rb = 1, reflectBlocks do
            local ry = groundY + rb * (blockH + blockGap) * 0.8
            local ra = math.floor(30 * (1 - rb / (reflectBlocks + 1)) * breath)
            local rw = blockH * 0.6
            nvgBeginPath(vg)
            nvgRoundedRect(vg, colX - rw * 0.5, ry, rw, blockH * 0.7, 0.3)
            nvgFillColor(vg, nvgRGBA(color[1], color[2], color[3], ra))
            nvgFill(vg)
        end
    end

    -- 底部水平辉光线
    local groundY = cy + s * 0.65
    drawLineGlow(function()
        nvgBeginPath(vg)
        nvgMoveTo(vg, cx - s * 0.95, groundY)
        nvgLineTo(vg, cx + s * 0.95, groundY)
    end, color, 0.8, breath * 0.5)
end

-- ============================================================================
-- WiFi 图标 — 蓝紫霓虹同心弧 (R2: 更强弧光 + 信号粒子)
-- ============================================================================
drawWifiIcon = function(cx, cy, bgR, idx)
    local color = P.wifiCore
    local s = bgR * 0.72  -- R2: 放大
    local breath = 0.8 + 0.2 * math.sin(globalTime * 1.5 + 2.0)

    -- 颜色溢出
    drawColorBleed(cx, cy + s * 0.15, bgR, color, breath * 0.5)

    -- 底光
    drawGlow(cx, cy + s * 0.15, bgR * 0.4, color, breath * 0.4)

    -- 发射点
    local dotCx = cx
    local dotCy = cy + s * 0.4
    local dotR = s * 0.14

    -- 发射点辉光
    drawGlow(dotCx, dotCy, dotR * 2.0, color, breath)

    -- 发射点核心
    nvgBeginPath(vg)
    nvgCircle(vg, dotCx, dotCy, dotR)
    nvgFillColor(vg, nvgRGBA(color[1], color[2], color[3], math.floor(250 * breath)))
    nvgFill(vg)
    nvgBeginPath(vg)
    nvgCircle(vg, dotCx, dotCy, dotR * 0.45)
    nvgFillColor(vg, nvgRGBA(255, 255, 255, math.floor(180 * breath)))
    nvgFill(vg)

    -- 3 层同心弧
    local arcRadii = { s * 0.38, s * 0.62, s * 0.88 }
    local arcAngles = { 48, 54, 60 }
    local arcLW = { 2.5, 2.2, 2.0 }

    for ai, arcR in ipairs(arcRadii) do
        local waveT = (globalTime * 1.0 + ai * 0.5) % 2.5
        local arcA
        if waveT < 1.0 then
            arcA = math.sin(waveT * math.pi) * 1.0
        elseif waveT < 1.5 then
            arcA = 0.3
        else
            arcA = 0.3 * (1 - (waveT - 1.5) / 1.0)
        end
        arcA = math.max(0.15, arcA)

        local halfAngle = math.rad(arcAngles[ai])
        local startAngle = -math.pi / 2 - halfAngle
        local endAngle = -math.pi / 2 + halfAngle

        drawLineGlow(function()
            nvgBeginPath(vg)
            nvgArc(vg, dotCx, dotCy, arcR, startAngle, endAngle, 1)
        end, color, arcLW[ai], arcA * breath)

        -- 弧端点辉光
        for _, ea in ipairs({ startAngle, endAngle }) do
            local epx = dotCx + math.cos(ea) * arcR
            local epy = dotCy + math.sin(ea) * arcR
            local epA = math.floor(80 * arcA * breath)
            nvgBeginPath(vg)
            nvgCircle(vg, epx, epy, arcLW[ai] * 1.5)
            nvgFillPaint(vg, nvgRadialGradient(vg, epx, epy, 0, arcLW[ai] * 3,
                nvgRGBA(color[1], color[2], color[3], epA),
                nvgRGBA(color[1], color[2], color[3], 0)))
            nvgFill(vg)
        end
    end

    -- 信号发射粒子 — 向上飞散
    for pi = 0, 3 do
        local pt = (globalTime * 0.6 + pi * 0.25) % 1.0
        local angle = -math.pi / 2 + math.sin(pi * 2.5 + globalTime * 0.3) * math.rad(40)
        local dist = s * 0.3 + s * 0.8 * pt
        local px = dotCx + math.cos(angle) * dist
        local py = dotCy + math.sin(angle) * dist
        local pa = math.floor(140 * (1 - pt) * breath)
        local pr = 1.2 * (1 - pt * 0.5)

        nvgBeginPath(vg)
        nvgCircle(vg, px, py, pr * 3)
        nvgFillPaint(vg, nvgRadialGradient(vg, px, py, 0, pr * 3,
            nvgRGBA(color[1], color[2], color[3], math.floor(pa * 0.3)),
            nvgRGBA(color[1], color[2], color[3], 0)))
        nvgFill(vg)
        nvgBeginPath(vg)
        nvgCircle(vg, px, py, pr)
        nvgFillColor(vg, nvgRGBA(255, 255, 255, pa))
        nvgFill(vg)
    end
end

-- ============================================================================
-- 电源按钮图标 — 橙红霓虹 (R2: 移除暗盘 + 更强辉光 + 火花)
-- ============================================================================
drawPowerIcon = function(cx, cy, bgR, idx)
    local color = P.powerCore
    local s = bgR * 0.7  -- R2: 放大
    local breath = 0.75 + 0.25 * math.sin(globalTime * 1.0 + 3.0)

    -- 颜色溢出
    drawColorBleed(cx, cy, bgR, color, breath * 0.5)

    -- 底光
    drawGlow(cx, cy, bgR * 0.5, color, breath * 0.5)

    local lw = math.max(2.5, s * 0.1)
    local ringR = s * 0.7

    -- 电源环（上方缺口约 60°）
    local gapAngle = math.rad(30)
    local startAngle = -math.pi / 2 + gapAngle
    local endAngle = -math.pi / 2 - gapAngle + math.pi * 2

    drawLineGlow(function()
        nvgBeginPath(vg)
        nvgArc(vg, cx, cy, ringR, startAngle, endAngle, 1)
    end, color, lw, breath)

    -- 环端点辉光
    for _, ea in ipairs({ startAngle, -math.pi / 2 - gapAngle + math.pi * 2 }) do
        local epx = cx + math.cos(ea) * ringR
        local epy = cy + math.sin(ea) * ringR
        drawGlow(epx, epy, lw * 1.0, color, breath * 0.6)
    end

    -- 中间竖线
    local lineTop = cy - ringR - s * 0.18
    local lineBot = cy + s * 0.08

    drawLineGlow(function()
        nvgBeginPath(vg)
        nvgMoveTo(vg, cx, lineTop)
        nvgLineTo(vg, cx, lineBot)
    end, color, lw, breath)

    -- 竖线顶端亮点
    drawGlow(cx, lineTop, lw * 1.2, color, breath)
    nvgBeginPath(vg)
    nvgCircle(vg, cx, lineTop, lw * 0.8)
    nvgFillColor(vg, nvgRGBA(255, 255, 255, math.floor(200 * breath)))
    nvgFill(vg)

    -- 环上流动光点
    local flowAngle = startAngle + (endAngle - startAngle) * ((globalTime * 0.3) % 1.0)
    local fpx = cx + math.cos(flowAngle) * ringR
    local fpy = cy + math.sin(flowAngle) * ringR
    nvgBeginPath(vg)
    nvgCircle(vg, fpx, fpy, lw * 1.5)
    nvgFillPaint(vg, nvgRadialGradient(vg, fpx, fpy, 0, lw * 3,
        nvgRGBA(255, 255, 255, math.floor(120 * breath)),
        nvgRGBA(color[1], color[2], color[3], 0)))
    nvgFill(vg)

    -- 闪烁效果
    local flickerFrame = math.floor(globalTime * 8) % 20
    if flickerFrame == 0 or flickerFrame == 2 then
        nvgBeginPath(vg)
        nvgCircle(vg, cx, cy, ringR * 1.5)
        nvgFillPaint(vg, nvgRadialGradient(vg, cx, cy,
            ringR * 0.3, ringR * 1.5,
            nvgRGBA(255, 255, 255, 20),
            nvgRGBA(255, 255, 255, 0)))
        nvgFill(vg)
    end

    -- 火花粒子 — 围绕环飘散
    for pi = 0, 2 do
        local sparkAngle = globalTime * (0.8 + pi * 0.2) + pi * 2.1
        local sparkDist = ringR * (1.1 + 0.2 * math.sin(globalTime * 2.5 + pi))
        local spx = cx + math.cos(sparkAngle) * sparkDist
        local spy = cy + math.sin(sparkAngle) * sparkDist
        local spa = math.floor(100 * (0.5 + 0.5 * math.sin(globalTime * 4 + pi * 2)) * breath)

        nvgBeginPath(vg)
        nvgCircle(vg, spx, spy, 1.2)
        nvgFillColor(vg, nvgRGBA(255, 200, 80, spa))
        nvgFill(vg)
        nvgBeginPath(vg)
        nvgCircle(vg, spx, spy, 4)
        nvgFillPaint(vg, nvgRadialGradient(vg, spx, spy, 0, 4,
            nvgRGBA(color[1], color[2], color[3], math.floor(spa * 0.3)),
            nvgRGBA(color[1], color[2], color[3], 0)))
        nvgFill(vg)
    end

    -- 底部反光弧
    local reflectA = 0.4 + 0.3 * math.sin(globalTime * 3.0)
    nvgBeginPath(vg)
    nvgArc(vg, cx, cy, ringR + lw, math.rad(155), math.rad(205), 1)
    nvgStrokeWidth(vg, lw * 0.4)
    nvgStrokeColor(vg, nvgRGBA(255, 255, 255, math.floor(45 * reflectA)))
    nvgStroke(vg)
end
