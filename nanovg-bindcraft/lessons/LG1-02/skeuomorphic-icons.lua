-- ============================================================================
-- NanoVG BindCraft — LG1-02: 拟物质感图标 (R4)
-- 风格: Skeuomorphic / Realistic
-- 纯 NanoVG 绘制，无 UI 库依赖，无图片资源
-- 目标: 金属剑、皮革背包、水晶球、魔法卷轴 — 4 种拟物图标
-- 核心技法: 金属高光带、皮革纹理噪点、透明折射、纸卷曲边
-- ============================================================================

require "LuaScripts/Utilities/Sample"

local vg = nil
local fontNormal = -1
local logicalW, logicalH, dpr
local globalTime = 0

-- ============================================================================
-- Palette — 拟物质感配色（高饱和度、暖色系为主）
-- ============================================================================
local P = {
    -- 背景
    bgTop       = { 38, 32, 28 },
    bgBottom    = { 22, 18, 16 },

    -- 金属剑（R2: 加大亮暗对比）
    swordBlade   = { 185, 195, 212 },
    swordBladeL  = { 235, 240, 252 },
    swordBladeD  = { 120, 135, 158 },
    swordGuard   = { 198, 165, 58 },
    swordGuardD  = { 155, 125, 32 },
    swordGuardL  = { 235, 205, 98 },
    swordGrip    = { 92, 52, 28 },
    swordGripD   = { 62, 35, 18 },
    swordGripL   = { 128, 78, 42 },
    swordPommel  = { 198, 165, 58 },
    swordEdge    = { 240, 244, 252 },

    -- 皮革背包
    leather      = { 158, 98, 48 },
    leatherD     = { 108, 65, 28 },
    leatherL     = { 195, 135, 72 },
    leatherHL    = { 218, 168, 98 },
    buckle       = { 198, 175, 68 },
    buckleD      = { 148, 128, 42 },
    buckleL      = { 235, 215, 108 },
    strap        = { 128, 78, 38 },
    strapD       = { 88, 52, 22 },
    stitch       = { 218, 185, 128 },

    -- 水晶球 (R3: 底座提亮)
    crystalOuter = { 168, 195, 232 },
    crystalInner = { 118, 155, 215 },
    crystalDeep  = { 58, 82, 148 },
    crystalGlow  = { 148, 195, 255 },
    crystalBase  = { 105, 88, 72 },
    crystalBaseD = { 72, 58, 45 },
    crystalBaseL = { 148, 128, 105 },
    crystalMist  = { 185, 215, 255 },

    -- 魔法卷轴
    parchment    = { 235, 218, 185 },
    parchmentD   = { 198, 178, 142 },
    parchmentL   = { 248, 238, 218 },
    parchmentEdge= { 178, 155, 118 },
    scrollRod    = { 142, 98, 55 },
    scrollRodD   = { 98, 65, 32 },
    scrollRodL   = { 185, 138, 82 },
    scrollRodCap = { 198, 165, 58 },
    scrollSeal   = { 185, 42, 38 },
    scrollSealD  = { 142, 28, 25 },
    scrollInk    = { 42, 35, 28 },

    -- 通用
    white        = { 255, 255, 255 },
    cardBg       = { 52, 46, 42 },
    cardBgLit    = { 62, 55, 50 },
    cardBorder   = { 78, 68, 62 },
    titleGold    = { 235, 198, 98 },
    subtitleGray = { 148, 138, 128 },
    labelWhite   = { 235, 228, 218 },
}

-- ============================================================================
-- Forward declarations
-- ============================================================================
local drawBackground, drawTitle, drawIconGrid, drawIconCard
local drawSwordIcon, drawBackpackIcon, drawCrystalBallIcon, drawScrollIcon
local drawFooter
local rgba, lerpVal, hash

-- ============================================================================
-- Layout state
-- ============================================================================
local iconRadius = 0
local cardW, cardH = 0, 0
local gridStartX, gridStartY = 0, 0
local cardGap = 0
local cards = {}
local hoveredCard = nil
local enterTime = 0

local cardAccents = {
    { 195, 205, 220 },   -- sword steel
    { 158, 98, 48 },     -- leather brown
    { 118, 155, 215 },   -- crystal blue
    { 235, 218, 185 },   -- parchment
}

-- ============================================================================
-- Utility
-- ============================================================================
rgba = function(c, a)
    return nvgRGBA(c[1], c[2], c[3], a or 255)
end

lerpVal = function(a, b, t)
    return a + (b - a) * math.min(1, math.max(0, t))
end

--- Deterministic pseudo-random hash → [0,1)
hash = function(x, y, seed)
    seed = seed or 0
    local h = x * 374761393 + y * 668265263 + seed * 1274126177
    h = (h ~ (h >> 13)) * 1274126177
    h = h ~ (h >> 16)
    return (math.abs(h) % 10000) / 10000.0
end

-- ============================================================================
-- recalcLayout
-- ============================================================================
local function recalcLayout()
    local cols
    if logicalW < 400 then cols = 2
    elseif logicalW < 700 then cols = 2
    else cols = 4 end

    local marginX = 28
    local marginTop = 72
    local marginBot = 32
    local maxGap = 18

    local rows = math.ceil(4 / cols)
    local availW = logicalW - marginX * 2
    local availH = logicalH - marginTop - marginBot

    local maxCardW = math.floor((availW - (cols - 1) * maxGap) / cols)
    local maxCardH = math.floor((availH - (rows - 1) * maxGap) / rows)

    cardW = math.min(maxCardW, 260)
    cardH = math.min(cardW * 1.28 + 38, maxCardH)
    cardGap = math.min(maxGap, math.floor(cardW * 0.08))
    iconRadius = math.floor(math.min(cardW * 0.44, (cardH - 42) * 0.47))

    local totalW = cols * cardW + (cols - 1) * cardGap
    local totalH = rows * cardH + (rows - 1) * cardGap
    gridStartX = math.floor((logicalW - totalW) / 2)
    gridStartY = math.floor(marginTop + (availH - totalH) / 2)

    cards = {}
    local iconNames = { "SWORD", "BACKPACK", "CRYSTAL", "SCROLL" }
    for i = 1, 4 do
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
    if vg == nil then
        print("ERROR: Failed to create NanoVG context")
        return
    end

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

    -- 更新 hover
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
-- drawBackground — 暖色深褐渐变 + 皮革纹理 + 中央暖光
-- ============================================================================
drawBackground = function()
    nvgBeginPath(vg)
    nvgRect(vg, 0, 0, logicalW, logicalH)
    nvgFillPaint(vg, nvgLinearGradient(vg, 0, 0, 0, logicalH,
        rgba(P.bgTop), rgba(P.bgBottom)))
    nvgFill(vg)

    -- 皮革纹理噪点
    local spacing = 8
    for dy = 0, logicalH, spacing do
        for dx = 0, logicalW, spacing do
            local n = hash(dx, dy, 42)
            if n > 0.55 then
                local a = math.floor(12 + n * 10)
                nvgBeginPath(vg)
                nvgCircle(vg, dx + n * 3, dy + hash(dx, dy, 99) * 3, 0.6 + n * 0.4)
                nvgFillColor(vg, nvgRGBA(0, 0, 0, a))
                nvgFill(vg)
            end
        end
    end

    -- 中央暖光
    nvgBeginPath(vg)
    nvgRect(vg, 0, 0, logicalW, logicalH)
    nvgFillPaint(vg, nvgRadialGradient(vg,
        logicalW * 0.5, logicalH * 0.42,
        logicalW * 0.05, logicalW * 0.5,
        nvgRGBA(120, 85, 45, 18), nvgRGBA(120, 85, 45, 0)))
    nvgFill(vg)
end

-- ============================================================================
-- drawTitle
-- ============================================================================
drawTitle = function()
    local cx = logicalW * 0.5
    local ty = gridStartY - 34

    local elapsed = globalTime - enterTime
    local titleAlpha = math.floor(255 * math.min(1, elapsed / 0.5))

    nvgFontFaceId(vg, fontNormal)
    nvgTextAlign(vg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)

    -- 阴影
    nvgFontSize(vg, 28)
    nvgFillColor(vg, nvgRGBA(0, 0, 0, math.floor(120 * titleAlpha / 255)))
    nvgText(vg, cx + 1, ty + 2, "SKEUOMORPHIC ICONS", nil)

    -- 主文字
    nvgFillColor(vg, nvgRGBA(P.titleGold[1], P.titleGold[2], P.titleGold[3], titleAlpha))
    nvgText(vg, cx, ty, "SKEUOMORPHIC ICONS", nil)

    -- 副标题
    nvgFontSize(vg, 12)
    nvgFillColor(vg, nvgRGBA(P.subtitleGray[1], P.subtitleGray[2], P.subtitleGray[3],
        math.floor(180 * titleAlpha / 255)))
    nvgText(vg, cx, ty + 22, "Realistic Texture · Metal · Leather · Glass · Parchment", nil)
end

-- ============================================================================
-- drawIconGrid
-- ============================================================================
drawIconGrid = function()
    local drawFuncs = { drawSwordIcon, drawBackpackIcon, drawCrystalBallIcon, drawScrollIcon }
    local labels = { "Metal Sword", "Leather Pack", "Crystal Ball", "Magic Scroll" }
    for i, c in ipairs(cards) do
        drawIconCard(i, c, drawFuncs[i], labels[i])
    end
end

-- ============================================================================
-- drawIconCard — 卡片（暖色皮质边框 + 暗角）
-- ============================================================================
drawIconCard = function(idx, card, drawFunc, label)
    local elapsed = globalTime - enterTime
    local delay = 0.08 * (idx - 1) + 0.15
    local t = math.min(1, math.max(0, (elapsed - delay) / 0.45))
    local eased = 1 - (1 - t) ^ 3
    local slideY = (1 - eased) * 45
    local fadeAlpha = math.floor(255 * math.min(1, t * 2.2))

    if fadeAlpha <= 0 then return end

    local s = card.scaleT
    local cx = card.x + card.w * 0.5
    local cy = card.y + card.h * 0.5 + slideY
    local w = card.w * s
    local h = card.h * s
    local x = cx - w * 0.5
    local y = cy - h * 0.5
    local cr = 14

    nvgSave(vg)
    nvgGlobalAlpha(vg, fadeAlpha / 255.0)

    -- 卡片阴影
    local shOff = card.hovered and 8 or 4
    local shFea = card.hovered and 22 or 12
    nvgBeginPath(vg)
    nvgRect(vg, x - 24, y - 12, w + 48, h + 38)
    nvgRoundedRect(vg, x, y, w, h, cr)
    nvgPathWinding(vg, NVG_HOLE)
    nvgFillPaint(vg, nvgBoxGradient(vg,
        x + 1, y + shOff, w - 2, h,
        cr + 2, shFea,
        nvgRGBA(0, 0, 0, card.hovered and 150 or 95),
        nvgRGBA(0, 0, 0, 0)))
    nvgFill(vg)

    -- 卡片背景
    nvgBeginPath(vg)
    nvgRoundedRect(vg, x, y, w, h, cr)
    nvgFillPaint(vg, nvgLinearGradient(vg, x, y, x, y + h,
        rgba(P.cardBgLit), rgba(P.cardBg)))
    nvgFill(vg)

    -- 卡片顶部微光
    nvgBeginPath(vg)
    nvgRoundedRect(vg, x, y, w, h * 0.22, cr)
    nvgFillPaint(vg, nvgLinearGradient(vg, x, y, x, y + h * 0.22,
        nvgRGBA(255, 255, 255, 10), nvgRGBA(255, 255, 255, 0)))
    nvgFill(vg)

    -- 底部彩色条纹
    local accent = cardAccents[idx]
    nvgSave(vg)
    nvgIntersectScissor(vg, x, y + h - cr, w, cr)
    nvgBeginPath(vg)
    nvgRoundedRect(vg, x, y, w, h, cr)
    nvgFillColor(vg, nvgRGBA(accent[1], accent[2], accent[3], card.hovered and 100 or 50))
    nvgFill(vg)
    nvgRestore(vg)

    -- 卡片边框
    nvgBeginPath(vg)
    nvgRoundedRect(vg, x + 0.5, y + 0.5, w - 1, h - 1, cr - 0.5)
    nvgStrokeColor(vg, nvgRGBA(P.cardBorder[1], P.cardBorder[2], P.cardBorder[3],
        card.hovered and 120 or 45))
    nvgStrokeWidth(vg, 1)
    nvgStroke(vg)

    -- 图标区域
    local iconCx = x + w * 0.5
    local floatPhase = (idx - 1) * 1.5
    local floatAmt = math.sin(globalTime * 1.4 + floatPhase) * 2.2
    local iconCy = y + (h - 38) * 0.46 + floatAmt
    local iconR = iconRadius

    nvgSave(vg)
    nvgIntersectScissor(vg, x + 2, y + 2, w - 4, h - 42)
    drawFunc(iconCx, iconCy, iconR)
    nvgRestore(vg)

    -- 标签
    nvgFontFaceId(vg, fontNormal)
    nvgFontSize(vg, 13)
    nvgTextAlign(vg, NVG_ALIGN_CENTER + NVG_ALIGN_BOTTOM)
    nvgFillColor(vg, nvgRGBA(0, 0, 0, 80))
    nvgText(vg, x + w * 0.5, y + h - 9 + 1, label, nil)
    nvgFillColor(vg, rgba(P.labelWhite))
    nvgText(vg, x + w * 0.5, y + h - 9, label, nil)

    nvgRestore(vg) -- globalAlpha
end

-- ============================================================================
-- drawSwordIcon — 金属剑（多层金属高光带、磨损纹理、宝石护手）
-- ============================================================================
drawSwordIcon = function(cx, cy, r)
    local bgR = r

    -- 背景圆
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy, bgR)
    nvgFillPaint(vg, nvgRadialGradient(vg,
        cx - bgR * 0.2, cy - bgR * 0.3, bgR * 0.1, bgR,
        nvgRGBA(72, 78, 98, 255), nvgRGBA(42, 48, 62, 255)))
    nvgFill(vg)

    -- 背景内阴影
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy, bgR)
    nvgFillPaint(vg, nvgLinearGradient(vg,
        cx, cy - bgR, cx, cy - bgR * 0.2,
        nvgRGBA(0, 0, 0, 50), nvgRGBA(0, 0, 0, 0)))
    nvgFill(vg)

    -- R3: 底部弧形投影（图标"放在"基座上的质感）
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy, bgR)
    nvgFillPaint(vg, nvgLinearGradient(vg,
        cx, cy + bgR * 0.5, cx, cy + bgR,
        nvgRGBA(0, 0, 0, 0), nvgRGBA(0, 0, 0, 70)))
    nvgFill(vg)

    -- 尺寸参数 (R2: 剑身加宽 0.38→0.50)
    local bladeW = bgR * 0.50
    local bladeH = bgR * 1.22
    local guardW = bgR * 0.82
    local guardH = bgR * 0.14
    local gripW = bgR * 0.18
    local gripH = bgR * 0.28
    local pommelR = bgR * 0.11

    local swordTop = cy - bgR * 0.68
    local guardY = swordTop + bladeH
    local gripTop = guardY + guardH
    local pommelY = gripTop + gripH

    -- 刀身底色（中灰金属）
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx, swordTop)
    nvgLineTo(vg, cx - bladeW * 0.5, swordTop + bladeW * 0.7)
    nvgLineTo(vg, cx - bladeW * 0.5, guardY)
    nvgLineTo(vg, cx + bladeW * 0.5, guardY)
    nvgLineTo(vg, cx + bladeW * 0.5, swordTop + bladeW * 0.7)
    nvgClosePath(vg)
    nvgFillPaint(vg, nvgLinearGradient(vg,
        cx - bladeW * 0.5, cy, cx + bladeW * 0.5, cy,
        rgba(P.swordBladeL), rgba(P.swordBladeD)))
    nvgFill(vg)

    -- 金属高光带（R2: alpha 45→110, 双侧明暗对比, 更多条数）
    local highlightCount = 8
    for hi = 0, highlightCount - 1 do
        local ht = hi / highlightCount
        local hy = swordTop + bladeW * 0.7 + (bladeH - bladeW * 0.7) * ht
        local hh = (bladeH - bladeW * 0.7) / highlightCount
        local intensity = math.abs(math.sin(ht * math.pi * 3.0 + 0.8))
        local a = math.floor(110 * intensity)
        if a > 8 then
            nvgSave(vg)
            nvgIntersectScissor(vg, cx - bladeW * 0.5, hy, bladeW, hh)
            -- 左侧高光（亮面）
            nvgBeginPath(vg)
            nvgRect(vg, cx - bladeW * 0.5, hy, bladeW * 0.5, hh)
            nvgFillPaint(vg, nvgLinearGradient(vg,
                cx - bladeW * 0.5, hy, cx, hy,
                nvgRGBA(255, 255, 255, a),
                nvgRGBA(255, 255, 255, math.floor(a * 0.3))))
            nvgFill(vg)
            -- 右侧暗面
            nvgBeginPath(vg)
            nvgRect(vg, cx, hy, bladeW * 0.5, hh)
            nvgFillPaint(vg, nvgLinearGradient(vg,
                cx, hy, cx + bladeW * 0.5, hy,
                nvgRGBA(255, 255, 255, math.floor(a * 0.2)),
                nvgRGBA(0, 0, 0, math.floor(a * 0.25))))
            nvgFill(vg)
            nvgRestore(vg)
        end
    end

    -- R2: 剑身左右整体明暗分面（左亮右暗，核心金属质感）— 用剑身轮廓路径而非矩形
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx, swordTop)
    nvgLineTo(vg, cx - bladeW * 0.5, swordTop + bladeW * 0.7)
    nvgLineTo(vg, cx - bladeW * 0.5, guardY)
    nvgLineTo(vg, cx + bladeW * 0.5, guardY)
    nvgLineTo(vg, cx + bladeW * 0.5, swordTop + bladeW * 0.7)
    nvgClosePath(vg)
    nvgFillPaint(vg, nvgLinearGradient(vg,
        cx - bladeW * 0.5, cy, cx + bladeW * 0.5, cy,
        nvgRGBA(255, 255, 255, 55),
        nvgRGBA(0, 0, 0, 45)))
    nvgFill(vg)

    -- R3: 中心纵向 specular 亮线（抛光金属核心高光，居中、双侧对称渐隐）
    nvgSave(vg)
    nvgIntersectScissor(vg, cx - bladeW * 0.5, swordTop, bladeW, bladeH)
    -- 柔和辉光：居中位置偏左一点点，径向渐变模拟
    local specCx = cx - bladeW * 0.06
    local specTop = swordTop + bladeW * 0.7
    local specBot = swordTop + bladeH * 0.92
    -- 宽辉光层（从中心向两侧渐隐）
    local glowW = bladeW * 0.12
    nvgBeginPath(vg)
    nvgRect(vg, specCx - glowW, specTop, glowW * 2, specBot - specTop)
    nvgFillPaint(vg, nvgLinearGradient(vg,
        specCx - glowW, specTop, specCx, specTop,
        nvgRGBA(255, 255, 255, 0), nvgRGBA(255, 255, 255, 45)))
    nvgFill(vg)
    nvgBeginPath(vg)
    nvgRect(vg, specCx, specTop, glowW, specBot - specTop)
    nvgFillPaint(vg, nvgLinearGradient(vg,
        specCx, specTop, specCx + glowW, specTop,
        nvgRGBA(255, 255, 255, 45), nvgRGBA(255, 255, 255, 0)))
    nvgFill(vg)
    -- 窄核心亮线（1px 锐利线条）
    nvgBeginPath(vg)
    nvgMoveTo(vg, specCx, specTop + 4)
    nvgLineTo(vg, specCx, specBot - 4)
    nvgStrokeColor(vg, nvgRGBA(255, 255, 255, 95))
    nvgStrokeWidth(vg, 1.0)
    nvgStroke(vg)
    nvgRestore(vg)

    -- 中心 fuller（血槽）
    local fullerW = bladeW * 0.1
    nvgBeginPath(vg)
    nvgRect(vg, cx - fullerW * 0.5, swordTop + bladeW * 0.9, fullerW, bladeH * 0.55)
    nvgFillColor(vg, nvgRGBA(P.swordBladeD[1], P.swordBladeD[2], P.swordBladeD[3], 120))
    nvgFill(vg)
    -- fuller 高光内线 (R2: alpha 45→80)
    nvgBeginPath(vg)
    nvgRect(vg, cx - fullerW * 0.15, swordTop + bladeW * 0.95, fullerW * 0.3, bladeH * 0.50)
    nvgFillColor(vg, nvgRGBA(255, 255, 255, 80))
    nvgFill(vg)

    -- 刀刃边缘高光 (R2: 左边更亮 130→200, 右边更暗)
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx - bladeW * 0.5, swordTop + bladeW * 0.7)
    nvgLineTo(vg, cx - bladeW * 0.5, guardY)
    nvgStrokeColor(vg, nvgRGBA(P.swordEdge[1], P.swordEdge[2], P.swordEdge[3], 200))
    nvgStrokeWidth(vg, 2.0)
    nvgStroke(vg)

    nvgBeginPath(vg)
    nvgMoveTo(vg, cx + bladeW * 0.5, swordTop + bladeW * 0.7)
    nvgLineTo(vg, cx + bladeW * 0.5, guardY)
    nvgStrokeColor(vg, nvgRGBA(P.swordBladeD[1], P.swordBladeD[2], P.swordBladeD[3], 140))
    nvgStrokeWidth(vg, 1.5)
    nvgStroke(vg)

    -- 刀尖
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx, swordTop)
    nvgLineTo(vg, cx - bladeW * 0.5, swordTop + bladeW * 0.7)
    nvgLineTo(vg, cx + bladeW * 0.5, swordTop + bladeW * 0.7)
    nvgClosePath(vg)
    nvgFillPaint(vg, nvgLinearGradient(vg,
        cx - bladeW * 0.3, swordTop, cx + bladeW * 0.3, swordTop + bladeW * 0.7,
        rgba(P.swordEdge), rgba(P.swordBlade)))
    nvgFill(vg)

    -- 刀尖高光 (R2: alpha 90→160, 更粗)
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx - 1, swordTop + 2)
    nvgLineTo(vg, cx - bladeW * 0.18, swordTop + bladeW * 0.55)
    nvgStrokeColor(vg, nvgRGBA(255, 255, 255, 160))
    nvgStrokeWidth(vg, 1.8)
    nvgLineCap(vg, NVG_ROUND)
    nvgStroke(vg)

    -- 金属磨损纹理（R2: 更密更明显）
    for mi = 0, 12 do
        local my = swordTop + bladeW * 0.75 + mi * (bladeH * 0.045)
        local ma = math.floor(30 + hash(mi, 7, 3) * 35)
        nvgBeginPath(vg)
        nvgMoveTo(vg, cx - bladeW * 0.44, my)
        nvgLineTo(vg, cx + bladeW * 0.44, my)
        nvgStrokeColor(vg, nvgRGBA(255, 255, 255, ma))
        nvgStrokeWidth(vg, 0.5)
        nvgStroke(vg)
    end

    -- 护手（金色横档 + 弧形装饰）
    nvgBeginPath(vg)
    nvgRoundedRect(vg, cx - guardW * 0.5, guardY, guardW, guardH, 4)
    nvgFillPaint(vg, nvgLinearGradient(vg,
        cx, guardY, cx, guardY + guardH,
        rgba(P.swordGuardL), rgba(P.swordGuardD)))
    nvgFill(vg)

    -- 护手高光 (R2: 75→130)
    nvgBeginPath(vg)
    nvgRoundedRect(vg, cx - guardW * 0.48, guardY + 1.5, guardW * 0.96, guardH * 0.30, 2)
    nvgFillColor(vg, nvgRGBA(255, 255, 255, 130))
    nvgFill(vg)

    -- 护手末端卷曲
    for side = -1, 1, 2 do
        local ex = cx + side * guardW * 0.5
        local ey = guardY + guardH * 0.5
        nvgBeginPath(vg)
        nvgCircle(vg, ex, ey, guardH * 0.42)
        nvgFillPaint(vg, nvgRadialGradient(vg,
            ex - side * 1, ey - 1, guardH * 0.05, guardH * 0.42,
            rgba(P.swordGuardL), rgba(P.swordGuardD)))
        nvgFill(vg)
        nvgBeginPath(vg)
        nvgCircle(vg, ex, ey, guardH * 0.42)
        nvgStrokeColor(vg, rgba(P.swordGuardD))
        nvgStrokeWidth(vg, 0.8)
        nvgStroke(vg)
    end

    -- 中心宝石
    local gemR = guardH * 0.35
    nvgBeginPath(vg)
    nvgCircle(vg, cx, guardY + guardH * 0.5, gemR)
    nvgFillPaint(vg, nvgRadialGradient(vg,
        cx - gemR * 0.3, guardY + guardH * 0.3, gemR * 0.1, gemR,
        nvgRGBA(180, 40, 40, 255), nvgRGBA(120, 18, 18, 255)))
    nvgFill(vg)
    nvgBeginPath(vg)
    nvgCircle(vg, cx - gemR * 0.25, guardY + guardH * 0.35, gemR * 0.3)
    nvgFillColor(vg, nvgRGBA(255, 255, 255, 100))
    nvgFill(vg)

    -- 握柄（皮革缠绕）
    local wrapCount = 6
    local wrapH = gripH / wrapCount
    for wi = 0, wrapCount - 1 do
        local wy = gripTop + wi * wrapH
        local isEven = (wi % 2 == 0)
        nvgBeginPath(vg)
        nvgRect(vg, cx - gripW * 0.5, wy, gripW, wrapH)
        nvgFillColor(vg, isEven and rgba(P.swordGrip) or rgba(P.swordGripD))
        nvgFill(vg)
        -- 左侧皮革高光
        if isEven then
            nvgBeginPath(vg)
            nvgRect(vg, cx - gripW * 0.5, wy, gripW * 0.18, wrapH)
            nvgFillColor(vg, nvgRGBA(255, 255, 255, 22))
            nvgFill(vg)
        end
    end

    -- 握柄描边
    nvgBeginPath(vg)
    nvgRect(vg, cx - gripW * 0.5, gripTop, gripW, gripH)
    nvgStrokeColor(vg, nvgRGBA(P.swordGripD[1], P.swordGripD[2], P.swordGripD[3], 100))
    nvgStrokeWidth(vg, 0.8)
    nvgStroke(vg)

    -- 剑首
    nvgBeginPath(vg)
    nvgCircle(vg, cx, pommelY + pommelR, pommelR)
    nvgFillPaint(vg, nvgRadialGradient(vg,
        cx - pommelR * 0.3, pommelY + pommelR - pommelR * 0.3,
        pommelR * 0.1, pommelR,
        rgba(P.swordGuardL), rgba(P.swordGuardD)))
    nvgFill(vg)

    -- 扫光动画 + R4: 余晖残影效果
    local sweepPeriod = 5.0
    local sweepT = math.fmod(globalTime, sweepPeriod) / sweepPeriod
    if sweepT < 0.5 then
        local st = sweepT / 0.4  -- 主光 0~0.4
        nvgSave(vg)
        nvgIntersectScissor(vg, cx - bladeW * 0.5, swordTop, bladeW, bladeH)
        if st <= 1.0 then
            -- 主扫光
            local sweepY = swordTop + st * bladeH * 1.2
            nvgBeginPath(vg)
            nvgRect(vg, cx - bladeW * 0.5, sweepY - 14, bladeW, 28)
            nvgFillPaint(vg, nvgLinearGradient(vg,
                cx, sweepY - 14, cx, sweepY + 14,
                nvgRGBA(255, 255, 255, 0),
                nvgRGBA(255, 255, 255, math.floor(100 * math.sin(st * math.pi)))))
            nvgFill(vg)
            -- 拖尾残影（比主光慢、更宽、更弱）
            if st > 0.12 then
                local trailSt = (st - 0.12) / 0.88
                local trailY = swordTop + trailSt * bladeH * 1.2
                nvgBeginPath(vg)
                nvgRect(vg, cx - bladeW * 0.45, trailY - 20, bladeW * 0.9, 40)
                nvgFillPaint(vg, nvgLinearGradient(vg,
                    cx, trailY - 20, cx, trailY + 20,
                    nvgRGBA(255, 255, 255, 0),
                    nvgRGBA(255, 255, 255, math.floor(40 * math.sin(trailSt * math.pi)))))
                nvgFill(vg)
            end
        else
            -- 0.4~0.5 区间：余晖淡出
            local fadeT = (sweepT - 0.4) / 0.1
            local fadeA = math.floor(25 * (1 - fadeT))
            if fadeA > 0 then
                nvgBeginPath(vg)
                nvgRect(vg, cx - bladeW * 0.4, swordTop + bladeH * 0.7, bladeW * 0.8, bladeH * 0.3)
                nvgFillColor(vg, nvgRGBA(255, 255, 255, fadeA))
                nvgFill(vg)
            end
        end
        nvgRestore(vg)
    end

    -- 背景圆边框
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy, bgR)
    nvgStrokeColor(vg, nvgRGBA(32, 38, 52, 120))
    nvgStrokeWidth(vg, 1.5)
    nvgStroke(vg)
end

-- ============================================================================
-- drawBackpackIcon — 皮革背包（缝线、铆钉、带扣、皮革纹理噪点）
-- ============================================================================
drawBackpackIcon = function(cx, cy, r)
    local bgR = r

    -- 背景圆
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy, bgR)
    nvgFillPaint(vg, nvgRadialGradient(vg,
        cx - bgR * 0.2, cy - bgR * 0.3, bgR * 0.1, bgR,
        nvgRGBA(92, 58, 32, 255), nvgRGBA(55, 35, 18, 255)))
    nvgFill(vg)

    -- 背景内阴影
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy, bgR)
    nvgFillPaint(vg, nvgLinearGradient(vg,
        cx, cy - bgR, cx, cy - bgR * 0.2,
        nvgRGBA(0, 0, 0, 55), nvgRGBA(0, 0, 0, 0)))
    nvgFill(vg)

    -- R3: 底部弧形投影
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy, bgR)
    nvgFillPaint(vg, nvgLinearGradient(vg,
        cx, cy + bgR * 0.5, cx, cy + bgR,
        nvgRGBA(0, 0, 0, 0), nvgRGBA(0, 0, 0, 70)))
    nvgFill(vg)

    -- 背包尺寸
    local bw = bgR * 1.15
    local bh = bgR * 1.22
    local bagTop = cy - bh * 0.38
    local flapH = bh * 0.32

    -- 背包主体
    nvgBeginPath(vg)
    nvgRoundedRect(vg, cx - bw * 0.5, bagTop, bw, bh, bw * 0.12)
    nvgFillPaint(vg, nvgLinearGradient(vg,
        cx - bw * 0.3, bagTop, cx + bw * 0.4, bagTop + bh,
        rgba(P.leatherL), rgba(P.leatherD)))
    nvgFill(vg)

    -- 皮革纹理噪点（R2: 间距 4→3, alpha 18+n*18→35+n*30, 更密更深）
    nvgSave(vg)
    nvgIntersectScissor(vg, cx - bw * 0.5, bagTop, bw, bh)
    local texSpacing = 3
    for dy = bagTop, bagTop + bh, texSpacing do
        for dx = cx - bw * 0.5, cx + bw * 0.5, texSpacing do
            local n = hash(math.floor(dx), math.floor(dy), 77)
            if n > 0.35 then
                local a = math.floor(35 + n * 30)
                local dotR = 0.4 + n * 0.6
                nvgBeginPath(vg)
                nvgCircle(vg, dx + n * 2, dy + hash(math.floor(dx), math.floor(dy), 55) * 2, dotR)
                nvgFillColor(vg, nvgRGBA(0, 0, 0, a))
                nvgFill(vg)
            end
        end
    end
    nvgRestore(vg)

    -- R2: 皮革纹理额外层 — 竖向纤维线
    nvgSave(vg)
    nvgIntersectScissor(vg, cx - bw * 0.5, bagTop, bw, bh)
    for fi = 0, 18 do
        local fx = cx - bw * 0.45 + fi * (bw * 0.9 / 18)
        local fa = math.floor(15 + hash(fi, 99, 13) * 20)
        nvgBeginPath(vg)
        nvgMoveTo(vg, fx, bagTop + 2)
        nvgLineTo(vg, fx + hash(fi, 11, 22) * 1.5, bagTop + bh - 2)
        nvgStrokeColor(vg, nvgRGBA(0, 0, 0, fa))
        nvgStrokeWidth(vg, 0.3)
        nvgStroke(vg)
    end
    nvgRestore(vg)

    -- 左侧高光带（R2: alpha 45→85, 更宽）
    nvgSave(vg)
    nvgIntersectScissor(vg, cx - bw * 0.5, bagTop, bw, bh)
    nvgBeginPath(vg)
    nvgRect(vg, cx - bw * 0.48, bagTop, bw * 0.18, bh)
    nvgFillPaint(vg, nvgLinearGradient(vg,
        cx - bw * 0.48, bagTop, cx - bw * 0.30, bagTop,
        nvgRGBA(255, 255, 255, 85), nvgRGBA(255, 255, 255, 0)))
    nvgFill(vg)
    nvgRestore(vg)

    -- R2: 右侧暗面
    nvgSave(vg)
    nvgIntersectScissor(vg, cx - bw * 0.5, bagTop, bw, bh)
    nvgBeginPath(vg)
    nvgRect(vg, cx + bw * 0.30, bagTop, bw * 0.20, bh)
    nvgFillPaint(vg, nvgLinearGradient(vg,
        cx + bw * 0.30, bagTop, cx + bw * 0.50, bagTop,
        nvgRGBA(0, 0, 0, 0), nvgRGBA(0, 0, 0, 55)))
    nvgFill(vg)
    nvgRestore(vg)

    -- 翻盖
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx - bw * 0.5, bagTop)
    nvgLineTo(vg, cx + bw * 0.5, bagTop)
    nvgLineTo(vg, cx + bw * 0.48, bagTop + flapH)
    nvgBezierTo(vg,
        cx + bw * 0.35, bagTop + flapH + bw * 0.08,
        cx - bw * 0.35, bagTop + flapH + bw * 0.08,
        cx - bw * 0.48, bagTop + flapH)
    nvgClosePath(vg)
    nvgFillPaint(vg, nvgLinearGradient(vg,
        cx, bagTop, cx, bagTop + flapH,
        rgba(P.leather), rgba(P.leatherD)))
    nvgFill(vg)

    -- 翻盖底部阴影
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx - bw * 0.48, bagTop + flapH)
    nvgBezierTo(vg,
        cx - bw * 0.35, bagTop + flapH + bw * 0.08,
        cx + bw * 0.35, bagTop + flapH + bw * 0.08,
        cx + bw * 0.48, bagTop + flapH)
    nvgLineTo(vg, cx + bw * 0.48, bagTop + flapH + 6)
    nvgBezierTo(vg,
        cx + bw * 0.35, bagTop + flapH + bw * 0.08 + 6,
        cx - bw * 0.35, bagTop + flapH + bw * 0.08 + 6,
        cx - bw * 0.48, bagTop + flapH + 6)
    nvgClosePath(vg)
    nvgFillColor(vg, nvgRGBA(0, 0, 0, 42))
    nvgFill(vg)

    -- 翻盖缝线（R2: 双排缝线, alpha 140→180）
    local dashLen = 4
    local gapLen = 3
    for _, stitchRow in ipairs({
        { y = bagTop + flapH * 0.65, len = bw * 0.40 },
        { y = bagTop + flapH * 0.82, len = bw * 0.35 },
    }) do
        local stitchStartX = cx - stitchRow.len
        local stitchEndX = cx + stitchRow.len
        local dxTotal = stitchEndX - stitchStartX
        local numDashes = math.floor(dxTotal / (dashLen + gapLen))
        for di = 0, numDashes - 1 do
            local sx = stitchStartX + di * (dashLen + gapLen)
            nvgBeginPath(vg)
            nvgMoveTo(vg, sx, stitchRow.y)
            nvgLineTo(vg, sx + dashLen, stitchRow.y)
            nvgStrokeColor(vg, rgba(P.stitch, 180))
            nvgStrokeWidth(vg, 1.0)
            nvgStroke(vg)
        end
    end

    -- R2: 主体边缘缝线
    local edgeStitchOffset = bw * 0.44
    for _, side in ipairs({-1, 1}) do
        local sx = cx + side * edgeStitchOffset
        local sy1 = bagTop + flapH + 4
        local sy2 = bagTop + bh - 8
        local segLen = sy2 - sy1
        local numSegs = math.floor(segLen / (dashLen + gapLen))
        for di = 0, numSegs - 1 do
            local dy = sy1 + di * (dashLen + gapLen)
            nvgBeginPath(vg)
            nvgMoveTo(vg, sx, dy)
            nvgLineTo(vg, sx, dy + dashLen)
            nvgStrokeColor(vg, rgba(P.stitch, 120))
            nvgStrokeWidth(vg, 0.8)
            nvgStroke(vg)
        end
    end

    -- 带扣（金属扣环）
    local buckleW = bw * 0.18
    local buckleH = bw * 0.14
    local buckleY = bagTop + flapH - buckleH * 0.2

    -- 带子（从翻盖延伸到扣环）
    nvgBeginPath(vg)
    nvgRect(vg, cx - buckleW * 0.35, bagTop + flapH * 0.5, buckleW * 0.7, buckleH * 1.5)
    nvgFillColor(vg, rgba(P.strap))
    nvgFill(vg)
    nvgBeginPath(vg)
    nvgRect(vg, cx - buckleW * 0.35, bagTop + flapH * 0.5, buckleW * 0.15, buckleH * 1.5)
    nvgFillColor(vg, nvgRGBA(255, 255, 255, 18))
    nvgFill(vg)

    -- 扣环
    nvgBeginPath(vg)
    nvgRoundedRect(vg, cx - buckleW * 0.5, buckleY, buckleW, buckleH, 3)
    nvgFillPaint(vg, nvgLinearGradient(vg,
        cx, buckleY, cx, buckleY + buckleH,
        rgba(P.buckleL), rgba(P.buckleD)))
    nvgFill(vg)

    -- 扣环高光 (R2: 85→145)
    nvgBeginPath(vg)
    nvgRoundedRect(vg, cx - buckleW * 0.42, buckleY + 1.5, buckleW * 0.84, buckleH * 0.25, 1.5)
    nvgFillColor(vg, nvgRGBA(255, 255, 255, 145))
    nvgFill(vg)

    -- 扣环中心横杆
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx - buckleW * 0.35, buckleY + buckleH * 0.5)
    nvgLineTo(vg, cx + buckleW * 0.35, buckleY + buckleH * 0.5)
    nvgStrokeColor(vg, rgba(P.buckleD))
    nvgStrokeWidth(vg, 1.5)
    nvgStroke(vg)

    -- 扣环描边
    nvgBeginPath(vg)
    nvgRoundedRect(vg, cx - buckleW * 0.5, buckleY, buckleW, buckleH, 3)
    nvgStrokeColor(vg, rgba(P.buckleD, 150))
    nvgStrokeWidth(vg, 1)
    nvgStroke(vg)

    -- 侧面口袋
    local pocketW = bw * 0.32
    local pocketH = bh * 0.22
    local pocketY = bagTop + bh * 0.55
    nvgBeginPath(vg)
    nvgRoundedRect(vg, cx - pocketW * 0.5, pocketY, pocketW, pocketH, 4)
    nvgFillColor(vg, rgba(P.leatherD, 120))
    nvgFill(vg)
    nvgBeginPath(vg)
    nvgRoundedRect(vg, cx - pocketW * 0.5, pocketY, pocketW, pocketH, 4)
    nvgStrokeColor(vg, rgba(P.stitch, 80))
    nvgStrokeWidth(vg, 0.8)
    nvgStroke(vg)

    -- 口袋翻盖
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx - pocketW * 0.5, pocketY)
    nvgLineTo(vg, cx + pocketW * 0.5, pocketY)
    nvgLineTo(vg, cx + pocketW * 0.42, pocketY + pocketH * 0.28)
    nvgBezierTo(vg,
        cx + pocketW * 0.2, pocketY + pocketH * 0.38,
        cx - pocketW * 0.2, pocketY + pocketH * 0.38,
        cx - pocketW * 0.42, pocketY + pocketH * 0.28)
    nvgClosePath(vg)
    nvgFillColor(vg, rgba(P.leather, 200))
    nvgFill(vg)

    -- 口袋小铆钉
    local rivetR = 2.2
    for _, rp in ipairs({
        { cx - pocketW * 0.38, pocketY + 5 },
        { cx + pocketW * 0.38, pocketY + 5 },
    }) do
        nvgBeginPath(vg)
        nvgCircle(vg, rp[1] + 0.5, rp[2] + 0.8, rivetR)
        nvgFillColor(vg, nvgRGBA(0, 0, 0, 40))
        nvgFill(vg)
        nvgBeginPath(vg)
        nvgCircle(vg, rp[1], rp[2], rivetR)
        nvgFillPaint(vg, nvgRadialGradient(vg,
            rp[1] - 0.5, rp[2] - 0.5, rivetR * 0.1, rivetR,
            rgba(P.buckleL), rgba(P.buckleD)))
        nvgFill(vg)
    end

    -- 顶部提手
    local handleW = bw * 0.22
    local handleH = bw * 0.12
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx - handleW * 0.5, bagTop)
    nvgBezierTo(vg,
        cx - handleW * 0.5, bagTop - handleH,
        cx + handleW * 0.5, bagTop - handleH,
        cx + handleW * 0.5, bagTop)
    nvgStrokeColor(vg, rgba(P.strap))
    nvgStrokeWidth(vg, 3.5)
    nvgLineCap(vg, NVG_ROUND)
    nvgStroke(vg)

    -- 提手高光
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx - handleW * 0.35, bagTop - 1)
    nvgBezierTo(vg,
        cx - handleW * 0.35, bagTop - handleH + 1,
        cx + handleW * 0.35, bagTop - handleH + 1,
        cx + handleW * 0.35, bagTop - 1)
    nvgStrokeColor(vg, nvgRGBA(255, 255, 255, 35))
    nvgStrokeWidth(vg, 1.2)
    nvgStroke(vg)

    -- 主体描边
    nvgBeginPath(vg)
    nvgRoundedRect(vg, cx - bw * 0.5, bagTop, bw, bh, bw * 0.12)
    nvgStrokeColor(vg, nvgRGBA(P.leatherD[1], P.leatherD[2], P.leatherD[3], 120))
    nvgStrokeWidth(vg, 1.2)
    nvgStroke(vg)

    -- 背景圆边框
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy, bgR)
    nvgStrokeColor(vg, nvgRGBA(42, 28, 15, 120))
    nvgStrokeWidth(vg, 1.5)
    nvgStroke(vg)
end

-- ============================================================================
-- drawCrystalBallIcon — 水晶球（透明折射、内部雾气、底座、星光闪烁）
-- ============================================================================
drawCrystalBallIcon = function(cx, cy, r)
    local bgR = r

    -- 背景圆
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy, bgR)
    nvgFillPaint(vg, nvgRadialGradient(vg,
        cx, cy - bgR * 0.2, bgR * 0.1, bgR,
        nvgRGBA(42, 52, 82, 255), nvgRGBA(22, 28, 48, 255)))
    nvgFill(vg)

    -- R3: 底部弧形投影
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy, bgR)
    nvgFillPaint(vg, nvgLinearGradient(vg,
        cx, cy + bgR * 0.5, cx, cy + bgR,
        nvgRGBA(0, 0, 0, 0), nvgRGBA(0, 0, 0, 70)))
    nvgFill(vg)

    -- 底座尺寸 (R2: 加大 0.72→0.90, 0.18→0.26)
    local baseW = bgR * 0.90
    local baseH = bgR * 0.26
    local baseTop = cy + bgR * 0.24
    local ballR = bgR * 0.52

    -- R2: 底座装饰支撑腿（3个弧形腿）
    for li = 0, 2 do
        local legAngle = (li / 3) * math.pi * 2 - math.pi * 0.5
        local legX = cx + math.cos(legAngle) * baseW * 0.38
        local legBot = baseTop + baseH + bgR * 0.06
        local legTopY = baseTop + baseH * 0.3
        nvgBeginPath(vg)
        nvgMoveTo(vg, legX - 2.5, legTopY)
        nvgBezierTo(vg,
            legX - 3.5, legBot - 2,
            legX - 1, legBot,
            legX, legBot)
        nvgBezierTo(vg,
            legX + 1, legBot,
            legX + 3.5, legBot - 2,
            legX + 2.5, legTopY)
        nvgClosePath(vg)
        nvgFillPaint(vg, nvgLinearGradient(vg,
            legX, legTopY, legX, legBot,
            rgba(P.crystalBaseL), rgba(P.crystalBaseD)))
        nvgFill(vg)
        -- 腿高光
        nvgBeginPath(vg)
        nvgMoveTo(vg, legX - 1.2, legTopY + 1)
        nvgLineTo(vg, legX - 0.5, legBot - 2)
        nvgStrokeColor(vg, nvgRGBA(255, 255, 255, 55))
        nvgStrokeWidth(vg, 0.8)
        nvgStroke(vg)
    end

    -- 底座主体（深木色梯形，更厚实）
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx - baseW * 0.5, baseTop + baseH)
    nvgLineTo(vg, cx + baseW * 0.5, baseTop + baseH)
    nvgLineTo(vg, cx + baseW * 0.35, baseTop)
    nvgLineTo(vg, cx - baseW * 0.35, baseTop)
    nvgClosePath(vg)
    nvgFillPaint(vg, nvgLinearGradient(vg,
        cx, baseTop, cx, baseTop + baseH,
        rgba(P.crystalBaseL), rgba(P.crystalBaseD)))
    nvgFill(vg)

    -- R2: 底座中间装饰条纹
    local bandY = baseTop + baseH * 0.45
    nvgBeginPath(vg)
    local bandW1 = baseW * 0.44
    local bandW2 = baseW * 0.42
    nvgMoveTo(vg, cx - bandW1, bandY)
    nvgLineTo(vg, cx + bandW1, bandY)
    nvgLineTo(vg, cx + bandW2, bandY + baseH * 0.18)
    nvgLineTo(vg, cx - bandW2, bandY + baseH * 0.18)
    nvgClosePath(vg)
    nvgFillColor(vg, nvgRGBA(P.crystalBaseD[1] + 20, P.crystalBaseD[2] + 15, P.crystalBaseD[3] + 10, 200))
    nvgFill(vg)

    -- 底座高光 (R2: alpha 40→80)
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx - baseW * 0.32, baseTop + 2)
    nvgLineTo(vg, cx + baseW * 0.32, baseTop + 2)
    nvgStrokeColor(vg, nvgRGBA(255, 255, 255, 80))
    nvgStrokeWidth(vg, 1.2)
    nvgStroke(vg)

    -- 底座描边 (R3: 金色边框提高对比度)
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx - baseW * 0.5, baseTop + baseH)
    nvgLineTo(vg, cx + baseW * 0.5, baseTop + baseH)
    nvgLineTo(vg, cx + baseW * 0.35, baseTop)
    nvgLineTo(vg, cx - baseW * 0.35, baseTop)
    nvgClosePath(vg)
    nvgStrokeColor(vg, nvgRGBA(185, 155, 85, 180))
    nvgStrokeWidth(vg, 1.2)
    nvgStroke(vg)

    -- R3: 底座底部高光线
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx - baseW * 0.46, baseTop + baseH - 1.5)
    nvgLineTo(vg, cx + baseW * 0.46, baseTop + baseH - 1.5)
    nvgStrokeColor(vg, nvgRGBA(255, 255, 255, 50))
    nvgStrokeWidth(vg, 0.8)
    nvgStroke(vg)

    -- 底座金属环（R2: 更大更亮）
    nvgBeginPath(vg)
    nvgEllipse(vg, cx, baseTop, baseW * 0.38, baseH * 0.30)
    nvgFillPaint(vg, nvgLinearGradient(vg,
        cx - baseW * 0.4, baseTop, cx + baseW * 0.4, baseTop,
        nvgRGBA(P.crystalBaseL[1] + 30, P.crystalBaseL[2] + 25, P.crystalBaseL[3] + 20, 220),
        nvgRGBA(P.crystalBaseD[1], P.crystalBaseD[2], P.crystalBaseD[3], 220)))
    nvgFill(vg)
    -- 金属环高光
    nvgBeginPath(vg)
    nvgEllipse(vg, cx, baseTop - 1, baseW * 0.32, baseH * 0.15)
    nvgFillColor(vg, nvgRGBA(255, 255, 255, 60))
    nvgFill(vg)

    -- 水晶球主体（多层渐变模拟透明折射）
    local ballCy = baseTop - ballR * 0.1

    -- 球体底色
    nvgBeginPath(vg)
    nvgCircle(vg, cx, ballCy, ballR)
    nvgFillPaint(vg, nvgRadialGradient(vg,
        cx - ballR * 0.15, ballCy - ballR * 0.2, ballR * 0.05, ballR,
        rgba(P.crystalOuter), rgba(P.crystalDeep)))
    nvgFill(vg)

    -- 球体内部雾气（动态旋转）
    local mistAngle = globalTime * 0.5
    for mi = 0, 2 do
        local mx = cx + math.cos(mistAngle + mi * 2.1) * ballR * 0.28
        local my = ballCy + math.sin(mistAngle + mi * 2.1) * ballR * 0.22
        local mr = ballR * (0.28 + mi * 0.05)
        local ma = math.floor(25 + 15 * math.sin(globalTime * 1.2 + mi))
        nvgBeginPath(vg)
        nvgCircle(vg, mx, my, mr)
        nvgFillPaint(vg, nvgRadialGradient(vg,
            mx, my, mr * 0.1, mr,
            nvgRGBA(P.crystalMist[1], P.crystalMist[2], P.crystalMist[3], ma),
            nvgRGBA(P.crystalMist[1], P.crystalMist[2], P.crystalMist[3], 0)))
        nvgFill(vg)
    end

    -- 内部星光点（小闪烁粒子）
    for si = 0, 5 do
        local sx = cx + math.cos(si * 1.2 + globalTime * 0.8) * ballR * (0.15 + si * 0.08)
        local sy = ballCy + math.sin(si * 1.7 + globalTime * 0.6) * ballR * (0.12 + si * 0.06)
        local sa = math.floor(80 + 70 * math.sin(globalTime * 2.5 + si * 1.3))
        local sr = 0.8 + hash(si, 3, 5) * 1.2
        nvgBeginPath(vg)
        nvgCircle(vg, sx, sy, sr)
        nvgFillColor(vg, nvgRGBA(255, 255, 255, sa))
        nvgFill(vg)
    end

    -- 球体边缘暗环（折射边界）
    nvgBeginPath(vg)
    nvgCircle(vg, cx, ballCy, ballR)
    nvgStrokeColor(vg, nvgRGBA(P.crystalDeep[1], P.crystalDeep[2], P.crystalDeep[3], 100))
    nvgStrokeWidth(vg, 2)
    nvgStroke(vg)

    -- 左上高光（R2: alpha 120→180, 更粗）
    nvgBeginPath(vg)
    nvgArc(vg, cx, ballCy, ballR * 0.88,
        -math.pi * 0.85, -math.pi * 0.35, NVG_CW)
    nvgStrokeColor(vg, nvgRGBA(255, 255, 255, 180))
    nvgStrokeWidth(vg, 3.0)
    nvgLineCap(vg, NVG_ROUND)
    nvgStroke(vg)

    -- 左上 specular 高光点 (R2: 140→200, 更大)
    local hlX = cx - ballR * 0.30
    local hlY = ballCy - ballR * 0.33
    local hlR = ballR * 0.22
    nvgBeginPath(vg)
    nvgCircle(vg, hlX, hlY, hlR)
    nvgFillPaint(vg, nvgRadialGradient(vg,
        hlX, hlY, hlR * 0.1, hlR,
        nvgRGBA(255, 255, 255, 200), nvgRGBA(255, 255, 255, 0)))
    nvgFill(vg)

    -- R2: 次级 specular 点（右上方小高光）
    local hl2X = cx + ballR * 0.15
    local hl2Y = ballCy - ballR * 0.42
    nvgBeginPath(vg)
    nvgCircle(vg, hl2X, hl2Y, ballR * 0.08)
    nvgFillColor(vg, nvgRGBA(255, 255, 255, 150))
    nvgFill(vg)

    -- 右下反射（R2: alpha 45→80）
    nvgBeginPath(vg)
    nvgArc(vg, cx, ballCy, ballR * 0.82,
        math.pi * 0.15, math.pi * 0.45, NVG_CW)
    nvgStrokeColor(vg, nvgRGBA(255, 255, 255, 80))
    nvgStrokeWidth(vg, 1.8)
    nvgStroke(vg)

    -- 球体外发光 (R2: alpha 25→45)
    nvgBeginPath(vg)
    nvgCircle(vg, cx, ballCy, ballR * 1.25)
    nvgFillPaint(vg, nvgRadialGradient(vg,
        cx, ballCy, ballR * 0.85, ballR * 1.25,
        nvgRGBA(P.crystalGlow[1], P.crystalGlow[2], P.crystalGlow[3], 45),
        nvgRGBA(P.crystalGlow[1], P.crystalGlow[2], P.crystalGlow[3], 0)))
    nvgFill(vg)

    -- 脉冲辉光 (R2: alpha 15+10→25+18)
    local pulseA = math.floor(25 + 18 * math.sin(globalTime * 2.0))
    nvgBeginPath(vg)
    nvgCircle(vg, cx, ballCy, ballR * 1.15)
    nvgFillPaint(vg, nvgRadialGradient(vg,
        cx, ballCy, ballR * 0.7, ballR * 1.15,
        nvgRGBA(P.crystalGlow[1], P.crystalGlow[2], P.crystalGlow[3], pulseA),
        nvgRGBA(P.crystalGlow[1], P.crystalGlow[2], P.crystalGlow[3], 0)))
    nvgFill(vg)

    -- 背景圆边框
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy, bgR)
    nvgStrokeColor(vg, nvgRGBA(18, 22, 38, 120))
    nvgStrokeWidth(vg, 1.5)
    nvgStroke(vg)
end

-- ============================================================================
-- drawScrollIcon — 魔法卷轴（纸卷曲边、蜡封、墨迹文字、木杆）
-- ============================================================================
drawScrollIcon = function(cx, cy, r)
    local bgR = r

    -- 背景圆 (R2: 偏绿→暖棕 68,58,42→78,55,35)
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy, bgR)
    nvgFillPaint(vg, nvgRadialGradient(vg,
        cx, cy - bgR * 0.2, bgR * 0.1, bgR,
        nvgRGBA(78, 55, 35, 255), nvgRGBA(42, 30, 18, 255)))
    nvgFill(vg)

    -- R2: 卷轴背景内阴影
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy, bgR)
    nvgFillPaint(vg, nvgLinearGradient(vg,
        cx, cy - bgR, cx, cy - bgR * 0.2,
        nvgRGBA(0, 0, 0, 55), nvgRGBA(0, 0, 0, 0)))
    nvgFill(vg)

    -- R3: 底部弧形投影
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy, bgR)
    nvgFillPaint(vg, nvgLinearGradient(vg,
        cx, cy + bgR * 0.5, cx, cy + bgR,
        nvgRGBA(0, 0, 0, 0), nvgRGBA(0, 0, 0, 70)))
    nvgFill(vg)

    -- 尺寸参数
    local scrollW = bgR * 1.15
    local scrollH = bgR * 1.18
    local rodR = bgR * 0.065
    local rodOverhang = bgR * 0.14
    local scrollTop = cy - scrollH * 0.38

    -- 卷轴主体（展开的羊皮纸）
    nvgBeginPath(vg)
    nvgRoundedRect(vg, cx - scrollW * 0.42, scrollTop, scrollW * 0.84, scrollH, 3)
    nvgFillPaint(vg, nvgLinearGradient(vg,
        cx - scrollW * 0.42, scrollTop, cx + scrollW * 0.42, scrollTop + scrollH,
        rgba(P.parchmentL), rgba(P.parchmentD)))
    nvgFill(vg)

    -- R3: 纸面边缘老化渐变（做旧感 — 四边内阴影）
    nvgSave(vg)
    nvgIntersectScissor(vg, cx - scrollW * 0.42, scrollTop, scrollW * 0.84, scrollH)
    -- 上边老化
    nvgBeginPath(vg)
    nvgRect(vg, cx - scrollW * 0.42, scrollTop, scrollW * 0.84, scrollH * 0.18)
    nvgFillPaint(vg, nvgLinearGradient(vg,
        cx, scrollTop, cx, scrollTop + scrollH * 0.18,
        nvgRGBA(120, 90, 50, 65), nvgRGBA(120, 90, 50, 0)))
    nvgFill(vg)
    -- 下边老化
    nvgBeginPath(vg)
    nvgRect(vg, cx - scrollW * 0.42, scrollTop + scrollH * 0.82, scrollW * 0.84, scrollH * 0.18)
    nvgFillPaint(vg, nvgLinearGradient(vg,
        cx, scrollTop + scrollH, cx, scrollTop + scrollH * 0.82,
        nvgRGBA(120, 90, 50, 65), nvgRGBA(120, 90, 50, 0)))
    nvgFill(vg)
    -- 左边老化
    nvgBeginPath(vg)
    nvgRect(vg, cx - scrollW * 0.42, scrollTop, scrollW * 0.15, scrollH)
    nvgFillPaint(vg, nvgLinearGradient(vg,
        cx - scrollW * 0.42, cy, cx - scrollW * 0.27, cy,
        nvgRGBA(100, 75, 40, 55), nvgRGBA(100, 75, 40, 0)))
    nvgFill(vg)
    -- 右边老化
    nvgBeginPath(vg)
    nvgRect(vg, cx + scrollW * 0.27, scrollTop, scrollW * 0.15, scrollH)
    nvgFillPaint(vg, nvgLinearGradient(vg,
        cx + scrollW * 0.42, cy, cx + scrollW * 0.27, cy,
        nvgRGBA(100, 75, 40, 55), nvgRGBA(100, 75, 40, 0)))
    nvgFill(vg)
    nvgRestore(vg)

    -- 纸张纹理（微弱纤维线）
    nvgSave(vg)
    nvgIntersectScissor(vg, cx - scrollW * 0.42, scrollTop, scrollW * 0.84, scrollH)
    for fi = 0, 15 do
        local fy = scrollTop + fi * (scrollH / 15)
        local fa = math.floor(12 + hash(fi, 0, 88) * 15)
        nvgBeginPath(vg)
        nvgMoveTo(vg, cx - scrollW * 0.4, fy)
        nvgLineTo(vg, cx + scrollW * 0.4, fy)
        nvgStrokeColor(vg, nvgRGBA(P.parchmentEdge[1], P.parchmentEdge[2], P.parchmentEdge[3], fa))
        nvgStrokeWidth(vg, 0.3)
        nvgStroke(vg)
    end
    nvgRestore(vg)

    -- 墨迹文字行（R4: 分段断笔 + 粗细变化，模拟手写文字）
    local textAreaTop = scrollTop + scrollH * 0.18
    local textAreaH = scrollH * 0.52
    local lineCount = 7
    for li = 0, lineCount - 1 do
        local ly = textAreaTop + li * (textAreaH / lineCount)
        local lw = scrollW * (0.48 + hash(li, 1, 33) * 0.18)
        local lx = cx - lw * 0.5
        local lineAlpha = math.floor(55 + hash(li, 2, 44) * 40)

        -- 将每行拆成 3~5 个"词段"，模拟断笔
        local segCount = 3 + math.floor(hash(li, 8, 66) * 3)
        local segTotal = 0
        local segs = {}
        for si = 1, segCount do
            local sw = 0.12 + hash(li, si, 77) * 0.22
            segs[si] = sw
            segTotal = segTotal + sw
        end
        -- gap 占比
        local gapRatio = 0.06
        local totalGap = gapRatio * (segCount - 1)
        local scaleF = (1.0 - totalGap) / segTotal

        local curX = lx
        for si = 1, segCount do
            local sw = segs[si] * scaleF * lw
            local strokeW = 0.8 + hash(li, si + 20, 88) * 0.8
            nvgBeginPath(vg)
            nvgMoveTo(vg, curX, ly)
            nvgLineTo(vg, curX + sw, ly)
            nvgStrokeColor(vg, rgba(P.scrollInk, lineAlpha))
            nvgStrokeWidth(vg, strokeW)
            nvgLineCap(vg, NVG_ROUND)
            nvgStroke(vg)
            curX = curX + sw + lw * gapRatio
        end
    end

    -- 纸卷曲边 — 上方卷筒（核心技法：渐变模拟卷曲 3D 效果）
    local curlH = bgR * 0.12
    local curlTop = scrollTop - curlH * 0.3

    -- 卷筒阴影
    nvgBeginPath(vg)
    nvgRect(vg, cx - scrollW * 0.42, scrollTop, scrollW * 0.84, curlH * 0.6)
    nvgFillPaint(vg, nvgLinearGradient(vg,
        cx, scrollTop, cx, scrollTop + curlH * 0.6,
        nvgRGBA(0, 0, 0, 45), nvgRGBA(0, 0, 0, 0)))
    nvgFill(vg)

    -- 上卷筒
    nvgBeginPath(vg)
    nvgEllipse(vg, cx, curlTop + curlH * 0.5, scrollW * 0.44, curlH * 0.5)
    nvgFillPaint(vg, nvgLinearGradient(vg,
        cx, curlTop, cx, curlTop + curlH,
        rgba(P.parchmentL), rgba(P.parchmentD)))
    nvgFill(vg)

    -- 卷筒高光 (R2: alpha 55→100)
    nvgBeginPath(vg)
    nvgEllipse(vg, cx, curlTop + curlH * 0.3, scrollW * 0.40, curlH * 0.2)
    nvgFillColor(vg, nvgRGBA(255, 255, 255, 100))
    nvgFill(vg)

    -- 下方卷筒
    local curlBotY = scrollTop + scrollH
    nvgBeginPath(vg)
    nvgEllipse(vg, cx, curlBotY + curlH * 0.2, scrollW * 0.44, curlH * 0.5)
    nvgFillPaint(vg, nvgLinearGradient(vg,
        cx, curlBotY, cx, curlBotY + curlH,
        rgba(P.parchmentD), rgba(P.parchment)))
    nvgFill(vg)

    -- 下方卷筒上阴影
    nvgBeginPath(vg)
    nvgRect(vg, cx - scrollW * 0.42, curlBotY - curlH * 0.4, scrollW * 0.84, curlH * 0.5)
    nvgFillPaint(vg, nvgLinearGradient(vg,
        cx, curlBotY - curlH * 0.4, cx, curlBotY,
        nvgRGBA(0, 0, 0, 0), nvgRGBA(0, 0, 0, 35)))
    nvgFill(vg)

    -- 木杆（上）
    local rodTop = curlTop + curlH * 0.2
    for side = -1, 1, 2 do
        local rx = cx + side * (scrollW * 0.44 + rodOverhang * 0.3)
        -- 木杆身体
        nvgBeginPath(vg)
        nvgRect(vg, rx - rodR, rodTop, rodR * 2, curlH * 0.6)
        nvgFillPaint(vg, nvgLinearGradient(vg,
            rx - rodR, rodTop, rx + rodR, rodTop,
            rgba(P.scrollRodL), rgba(P.scrollRodD)))
        nvgFill(vg)
        -- 木杆帽
        nvgBeginPath(vg)
        nvgCircle(vg, rx, rodTop, rodR * 1.3)
        nvgFillPaint(vg, nvgRadialGradient(vg,
            rx - rodR * 0.3, rodTop - rodR * 0.3, rodR * 0.1, rodR * 1.3,
            rgba(P.scrollRodCap), rgba(P.scrollRodD)))
        nvgFill(vg)
        -- 帽高光
        nvgBeginPath(vg)
        nvgCircle(vg, rx - rodR * 0.3, rodTop - rodR * 0.3, rodR * 0.45)
        nvgFillColor(vg, nvgRGBA(255, 255, 255, 65))
        nvgFill(vg)
    end

    -- 木杆（下）
    local rodBotY = curlBotY - curlH * 0.1
    for side = -1, 1, 2 do
        local rx = cx + side * (scrollW * 0.44 + rodOverhang * 0.3)
        nvgBeginPath(vg)
        nvgRect(vg, rx - rodR, rodBotY, rodR * 2, curlH * 0.6)
        nvgFillPaint(vg, nvgLinearGradient(vg,
            rx - rodR, rodBotY, rx + rodR, rodBotY,
            rgba(P.scrollRodL), rgba(P.scrollRodD)))
        nvgFill(vg)
        nvgBeginPath(vg)
        nvgCircle(vg, rx, rodBotY + curlH * 0.6, rodR * 1.3)
        nvgFillPaint(vg, nvgRadialGradient(vg,
            rx - rodR * 0.3, rodBotY + curlH * 0.6 - rodR * 0.3, rodR * 0.1, rodR * 1.3,
            rgba(P.scrollRodCap), rgba(P.scrollRodD)))
        nvgFill(vg)
        nvgBeginPath(vg)
        nvgCircle(vg, rx - rodR * 0.3, rodBotY + curlH * 0.6 - rodR * 0.3, rodR * 0.45)
        nvgFillColor(vg, nvgRGBA(255, 255, 255, 55))
        nvgFill(vg)
    end

    -- 蜡封（红色圆形封印）
    local sealR = bgR * 0.12
    local sealX = cx + scrollW * 0.15
    local sealY = scrollTop + scrollH * 0.72

    -- 蜡封阴影
    nvgBeginPath(vg)
    nvgCircle(vg, sealX + 1, sealY + 2, sealR)
    nvgFillColor(vg, nvgRGBA(0, 0, 0, 45))
    nvgFill(vg)

    -- 蜡封主体
    nvgBeginPath(vg)
    nvgCircle(vg, sealX, sealY, sealR)
    nvgFillPaint(vg, nvgRadialGradient(vg,
        sealX - sealR * 0.25, sealY - sealR * 0.25,
        sealR * 0.1, sealR,
        rgba(P.scrollSeal), rgba(P.scrollSealD)))
    nvgFill(vg)

    -- 蜡封纹理（凹凸边缘）
    local sealBumps = 12
    for bi = 0, sealBumps - 1 do
        local angle = (bi / sealBumps) * math.pi * 2
        local bx = sealX + math.cos(angle) * sealR * 0.95
        local by = sealY + math.sin(angle) * sealR * 0.95
        nvgBeginPath(vg)
        nvgCircle(vg, bx, by, sealR * 0.15)
        nvgFillColor(vg, nvgRGBA(P.scrollSealD[1], P.scrollSealD[2], P.scrollSealD[3], 65))
        nvgFill(vg)
    end

    -- R4: 蜡封凹陷内阴影（按压感）
    nvgBeginPath(vg)
    nvgCircle(vg, sealX, sealY, sealR * 0.72)
    nvgFillPaint(vg, nvgRadialGradient(vg,
        sealX + sealR * 0.1, sealY + sealR * 0.15,
        sealR * 0.3, sealR * 0.72,
        nvgRGBA(0, 0, 0, 0), nvgRGBA(0, 0, 0, 65)))
    nvgFill(vg)

    -- 蜡封高光 (R2: alpha 80→140)
    nvgBeginPath(vg)
    nvgCircle(vg, sealX - sealR * 0.2, sealY - sealR * 0.2, sealR * 0.35)
    nvgFillPaint(vg, nvgRadialGradient(vg,
        sealX - sealR * 0.2, sealY - sealR * 0.2,
        sealR * 0.05, sealR * 0.35,
        nvgRGBA(255, 255, 255, 140), nvgRGBA(255, 255, 255, 0)))
    nvgFill(vg)

    -- 蜡封星形标记
    local starR = sealR * 0.5
    local starInR = starR * 0.4
    nvgBeginPath(vg)
    for si = 0, 9 do
        local angle = -math.pi / 2 + (si / 10) * math.pi * 2
        local rad = (si % 2 == 0) and starR or starInR
        local sx = sealX + math.cos(angle) * rad
        local sy = sealY + math.sin(angle) * rad
        if si == 0 then nvgMoveTo(vg, sx, sy) else nvgLineTo(vg, sx, sy) end
    end
    nvgClosePath(vg)
    nvgFillColor(vg, nvgRGBA(255, 235, 180, 100))
    nvgFill(vg)

    -- 蜡封缎带
    nvgBeginPath(vg)
    nvgMoveTo(vg, sealX - sealR * 0.3, sealY + sealR * 0.8)
    nvgBezierTo(vg,
        sealX - sealR * 1.2, sealY + sealR * 1.8,
        sealX - sealR * 0.6, sealY + sealR * 2.2,
        sealX - sealR * 0.8, sealY + sealR * 2.5)
    nvgStrokeColor(vg, rgba(P.scrollSeal, 160))
    nvgStrokeWidth(vg, 2.5)
    nvgLineCap(vg, NVG_ROUND)
    nvgStroke(vg)

    nvgBeginPath(vg)
    nvgMoveTo(vg, sealX + sealR * 0.3, sealY + sealR * 0.8)
    nvgBezierTo(vg,
        sealX + sealR * 1.0, sealY + sealR * 1.5,
        sealX + sealR * 0.5, sealY + sealR * 2.0,
        sealX + sealR * 0.9, sealY + sealR * 2.3)
    nvgStrokeColor(vg, rgba(P.scrollSealD, 140))
    nvgStrokeWidth(vg, 2)
    nvgLineCap(vg, NVG_ROUND)
    nvgStroke(vg)

    -- 边缘老化效果（角落暗黄斑点）
    for ci = 0, 3 do
        local cAngle = ci * math.pi * 0.5 + 0.4
        local cDist = bgR * 0.72
        local cpx = cx + math.cos(cAngle) * cDist
        local cpy = cy + math.sin(cAngle) * cDist
        local cpr = bgR * 0.18
        nvgBeginPath(vg)
        nvgCircle(vg, cpx, cpy, cpr)
        nvgFillPaint(vg, nvgRadialGradient(vg,
            cpx, cpy, cpr * 0.1, cpr,
            nvgRGBA(80, 60, 30, 22), nvgRGBA(80, 60, 30, 0)))
        nvgFill(vg)
    end

    -- 背景圆边框
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy, bgR)
    nvgStrokeColor(vg, nvgRGBA(28, 25, 18, 120))
    nvgStrokeWidth(vg, 1.5)
    nvgStroke(vg)
end

-- ============================================================================
-- drawFooter
-- ============================================================================
drawFooter = function()
    nvgFontFaceId(vg, fontNormal)
    nvgFontSize(vg, 11)
    nvgTextAlign(vg, NVG_ALIGN_CENTER + NVG_ALIGN_BOTTOM)
    nvgFillColor(vg, nvgRGBA(108, 95, 82, 105))
    nvgText(vg, logicalW * 0.5, logicalH - 10,
        "LG1-02 · Skeuomorphic · NanoVG BindCraft", nil)
end

-- ============================================================================
-- GetScreenJoystickPatchString (Sample 框架要求)
-- ============================================================================
function GetScreenJoystickPatchString()
    return "<patch>" ..
        "<add sel=\"/element/element[./attribute[@name='Name' and @value='Hat0']]\">" ..
        "<attribute name=\"Is Visible\" value=\"false\" />" ..
        "</add></patch>"
end
