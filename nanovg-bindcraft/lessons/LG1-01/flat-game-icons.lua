-- ============================================================================
-- NanoVG BindCraft — LG1-01: 扁平游戏图标 (R3)
-- 风格: Material / Flat Design
-- 纯 NanoVG 绘制，无 UI 库依赖，无图片资源
-- 目标: 金币、宝石、药水、剑、盾牌 — 5 种游戏图标
-- 核心技法: 几何简化、长阴影 45°、有限调色板、大胆色块
-- ============================================================================

local M = {}

M.id = "LG1_01"
M.title = "Flat Game Icons"
M.description = "扁平游戏图标"
M.level = "LG1"
M.revision = "R7"

-- ============================================================================
-- Module-level aliases
-- ============================================================================
local vg, logicalW, logicalH, dpr, globalTime, fontNormal

-- ============================================================================
-- Flat Design Palette — 大胆、饱和
-- ============================================================================
local P = {
    -- 背景
    bgTop        = { 32, 36, 52 },
    bgBottom     = { 18, 22, 36 },

    -- 金币
    coinBg       = { 255, 183, 40 },
    coinBgDark   = { 218, 145, 8 },
    coinMain     = { 255, 218, 68 },
    coinDark     = { 195, 150, 12 },
    coinLight    = { 255, 238, 140 },
    coinInner    = { 225, 170, 20 },
    coinRidge    = { 210, 160, 15 },

    -- 宝石（翡翠绿）
    gemBg        = { 38, 194, 129 },
    gemBgDark    = { 18, 148, 92 },
    gemMain      = { 46, 213, 145 },
    gemDark      = { 25, 155, 100 },
    gemLight     = { 120, 238, 192 },
    gemFacet     = { 32, 175, 112 },

    -- 药水（紫色）
    potionBg     = { 155, 89, 232 },
    potionBgDark = { 115, 50, 185 },
    potionMain   = { 178, 115, 255 },
    potionDark   = { 128, 62, 198 },
    potionLight  = { 212, 168, 255 },
    potionGlass  = { 218, 228, 242 },
    potionGlassD = { 185, 198, 218 },
    potionCork   = { 192, 152, 92 },
    potionCorkD  = { 152, 112, 58 },
    potionLabel  = { 255, 230, 100 },

    -- 剑
    swordBg      = { 78, 88, 118 },
    swordBgDark  = { 48, 55, 78 },
    swordBlade   = { 210, 220, 238 },
    swordBladeD  = { 165, 178, 200 },
    swordBladeL  = { 240, 244, 252 },
    swordGuard   = { 225, 185, 55 },
    swordGuardD  = { 178, 142, 22 },
    swordGrip    = { 128, 72, 38 },
    swordGripD   = { 92, 52, 25 },
    swordPommel  = { 225, 185, 55 },
    swordRune    = { 120, 180, 255 },

    -- 盾牌
    shieldBg     = { 48, 128, 232 },
    shieldBgDark = { 28, 88, 185 },
    shieldMain   = { 68, 155, 252 },
    shieldDark   = { 38, 108, 198 },
    shieldLight  = { 128, 195, 255 },
    shieldRim    = { 215, 185, 72 },
    shieldRimD   = { 168, 138, 38 },
    shieldStar   = { 255, 232, 105 },
    shieldRivet  = { 195, 165, 55 },

    -- 通用
    white        = { 255, 255, 255 },
    cardBg       = { 45, 52, 72 },
    cardBgLit    = { 55, 62, 85 },
    cardBorder   = { 65, 72, 98 },
    titleGold    = { 255, 215, 80 },
    subtitleGray = { 138, 150, 172 },
    labelWhite   = { 228, 232, 245 },
}

-- ============================================================================
-- Forward declarations
-- ============================================================================
local drawBackground
local drawTitle
local drawIconGrid
local drawIconCard
local drawCoinIcon
local drawGemIcon
local drawPotionIcon
local drawSwordIcon
local drawShieldIcon
local drawLongShadow45
local drawBgInnerShadow
local drawFooter
local rgba
local lerpVal

-- ============================================================================
-- Layout state
-- ============================================================================
local iconRadius = 0
local cardW = 0
local cardH = 0
local gridStartX = 0
local gridStartY = 0
local cardGap = 0
local cards = {}
local hoveredCard = nil
local pressedCard = nil
local enterTime = 0

-- Card accent colors (bottom stripe color matching each icon)
local cardAccents = {
    { 255, 183, 40 },   -- coin gold
    { 38, 194, 129 },   -- gem green
    { 155, 89, 232 },   -- potion purple
    { 120, 140, 180 },  -- sword steel blue
    { 48, 128, 232 },   -- shield blue
}

-- ============================================================================
-- Utility
-- ============================================================================
lerpVal = function(a, b, t)
    return a + (b - a) * math.min(1, math.max(0, t))
end

rgba = function(c, a)
    return nvgRGBA(c[1], c[2], c[3], a or 255)
end

-- ============================================================================
-- drawBgInnerShadow — 背景圆顶部内阴影（增加 3D 深度）
-- ============================================================================
drawBgInnerShadow = function(cx, cy, bgR)
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy, bgR)
    nvgFillPaint(vg, nvgLinearGradient(vg,
        cx, cy - bgR, cx, cy - bgR * 0.2,
        nvgRGBA(0, 0, 0, 42), nvgRGBA(0, 0, 0, 0)))
    nvgFill(vg)

    -- 底部微亮（反光）
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy, bgR)
    nvgFillPaint(vg, nvgLinearGradient(vg,
        cx, cy + bgR * 0.5, cx, cy + bgR,
        nvgRGBA(255, 255, 255, 0), nvgRGBA(255, 255, 255, 12)))
    nvgFill(vg)

    -- 左上 specular 高光点（徽章光泽感）
    local hlX = cx - bgR * 0.38
    local hlY = cy - bgR * 0.38
    local hlR = bgR * 0.22
    nvgBeginPath(vg)
    nvgCircle(vg, hlX, hlY, hlR)
    nvgFillPaint(vg, nvgRadialGradient(vg,
        hlX, hlY, hlR * 0.1, hlR,
        nvgRGBA(255, 255, 255, 55), nvgRGBA(255, 255, 255, 0)))
    nvgFill(vg)
end

-- ============================================================================
-- drawLongShadow45 — 通用 45° 长阴影
-- ============================================================================
drawLongShadow45 = function(cx, cy, clipR, drawFn)
    local steps = math.floor(clipR * 0.85)
    local maxAlpha = 52

    nvgSave(vg)
    nvgIntersectScissor(vg, cx - clipR, cy - clipR, clipR * 2, clipR * 2)

    for i = steps, 1, -1 do
        local t = i / steps
        local a = math.max(1, math.floor(maxAlpha * (1 - t ^ 0.5)))
        local off = i * 0.58
        nvgSave(vg)
        nvgTranslate(vg, off, off)
        drawFn()
        nvgFillColor(vg, nvgRGBA(0, 0, 0, a))
        nvgFill(vg)
        nvgRestore(vg)
    end

    nvgRestore(vg)
end

-- ============================================================================
-- recalcLayout — 尽量填满屏幕
-- ============================================================================
local function recalcLayout()
    local cols
    if logicalW < 480 then cols = 2
    elseif logicalW < 700 then cols = 3
    else cols = 5 end

    local marginX = 24
    local marginTop = 68   -- 标题区域
    local marginBot = 28   -- 页脚
    local maxGap = 16

    local rows = math.ceil(5 / cols)
    local availW = logicalW - marginX * 2
    local availH = logicalH - marginTop - marginBot

    -- 卡片大小：尽量填满
    local maxCardW = math.floor((availW - (cols - 1) * maxGap) / cols)
    local maxCardH = math.floor((availH - (rows - 1) * maxGap) / rows)

    -- 宽高比约束：卡片不要太窄也不要太宽
    cardW = math.min(maxCardW, 240)
    cardH = math.min(cardW * 1.22 + 34, maxCardH)
    cardGap = math.min(maxGap, math.floor(cardW * 0.08))
    iconRadius = math.floor(math.min(cardW * 0.44, (cardH - 38) * 0.47))

    local totalW = cols * cardW + (cols - 1) * cardGap
    local totalH = rows * cardH + (rows - 1) * cardGap
    gridStartX = math.floor((logicalW - totalW) / 2)
    gridStartY = math.floor(marginTop + (availH - totalH) / 2)

    cards = {}
    local iconNames = { "COIN", "GEM", "POTION", "SWORD", "SHIELD" }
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
-- Lifecycle
-- ============================================================================
function M.Init(shared)
    vg = shared.vg
    fontNormal = shared.fontNormal
    logicalW = shared.logicalW
    logicalH = shared.logicalH
    dpr = shared.dpr
    globalTime = shared.globalTime or 0
    enterTime = globalTime
    recalcLayout()
end

function M.Enter(shared)
    vg = shared.vg
    fontNormal = shared.fontNormal
    logicalW = shared.logicalW
    logicalH = shared.logicalH
    dpr = shared.dpr
    globalTime = shared.globalTime or 0
    enterTime = globalTime
    hoveredCard = nil
    pressedCard = nil
    recalcLayout()
end

function M.Leave(shared) hoveredCard = nil; pressedCard = nil end

function M.OnResize(shared)
    logicalW = shared.logicalW
    logicalH = shared.logicalH
    dpr = shared.dpr
    recalcLayout()
end

function M.Update(shared, dt)
    vg = shared.vg
    logicalW = shared.logicalW
    logicalH = shared.logicalH
    dpr = shared.dpr
    globalTime = shared.globalTime or 0

    local mousePos = input:GetMousePosition()
    local mx, my = mousePos.x / dpr, mousePos.y / dpr

    hoveredCard = nil
    for i, c in ipairs(cards) do
        c.hovered = mx >= c.x and mx <= c.x + c.w and my >= c.y and my <= c.y + c.h
        if c.hovered then hoveredCard = i end
        local target = c.hovered and 1.05 or 1.0
        if pressedCard == i then target = 0.96 end
        c.scaleT = c.scaleT + (target - c.scaleT) * dt * 14
    end
end

function M.OnMouseDown(shared, mx, my, button)
    if button ~= MOUSEB_LEFT then return end
    if hoveredCard then pressedCard = hoveredCard end
end

function M.OnMouseUp(shared, mx, my, button)
    if button ~= MOUSEB_LEFT then return end
    pressedCard = nil
end

-- ============================================================================
-- Render
-- ============================================================================
function M.Render(shared)
    globalTime = shared.globalTime or 0
    drawBackground()
    drawTitle()
    drawIconGrid()
    drawFooter()
end

-- ============================================================================
-- drawBackground — 深暗渐变 + 微点阵 + 辉光
-- ============================================================================
drawBackground = function()
    nvgBeginPath(vg)
    nvgRect(vg, 0, 0, logicalW, logicalH)
    nvgFillPaint(vg, nvgLinearGradient(vg, 0, 0, 0, logicalH,
        rgba(P.bgTop), rgba(P.bgBottom)))
    nvgFill(vg)

    -- 微点阵
    local spacing = 32
    local dotR = 0.7
    local cxS, cyS = logicalW * 0.5, logicalH * 0.5
    local maxD = math.sqrt(cxS * cxS + cyS * cyS)
    for dy = spacing * 0.5, logicalH, spacing do
        for dx = spacing * 0.5, logicalW, spacing do
            local dist = math.sqrt((dx - cxS)^2 + (dy - cyS)^2)
            local a = math.max(0, math.floor(20 * (1 - dist / maxD * 0.65)))
            if a > 1 then
                nvgBeginPath(vg)
                nvgCircle(vg, dx, dy, dotR)
                nvgFillColor(vg, nvgRGBA(85, 100, 140, a))
                nvgFill(vg)
            end
        end
    end

    -- 中央辉光
    nvgBeginPath(vg)
    nvgRect(vg, 0, logicalH * 0.15, logicalW, logicalH * 0.5)
    nvgFillPaint(vg, nvgRadialGradient(vg,
        logicalW * 0.5, logicalH * 0.45,
        logicalW * 0.05, logicalW * 0.55,
        nvgRGBA(60, 80, 140, 15), nvgRGBA(60, 80, 140, 0)))
    nvgFill(vg)
end

-- ============================================================================
-- drawTitle
-- ============================================================================
drawTitle = function()
    local cx = logicalW * 0.5
    local ty = gridStartY - 32

    local elapsed = globalTime - enterTime
    local titleAlpha = math.floor(255 * math.min(1, elapsed / 0.4))

    -- 辉光
    nvgBeginPath(vg)
    nvgCircle(vg, cx, ty - 2, 110)
    nvgFillPaint(vg, nvgRadialGradient(vg, cx, ty - 2, 8, 110,
        nvgRGBA(255, 215, 80, math.floor(28 * titleAlpha / 255)),
        nvgRGBA(255, 215, 80, 0)))
    nvgFill(vg)

    nvgFontFaceId(vg, fontNormal)
    nvgTextAlign(vg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)

    -- 阴影
    nvgFontSize(vg, 30)
    nvgFillColor(vg, nvgRGBA(0, 0, 0, math.floor(100 * titleAlpha / 255)))
    nvgText(vg, cx + 1, ty + 2, "FLAT GAME ICONS", nil)

    -- 主文字
    nvgFillColor(vg, nvgRGBA(P.titleGold[1], P.titleGold[2], P.titleGold[3], titleAlpha))
    nvgText(vg, cx, ty, "FLAT GAME ICONS", nil)

    -- 副标题
    nvgFontSize(vg, 13)
    nvgFillColor(vg, nvgRGBA(P.subtitleGray[1], P.subtitleGray[2], P.subtitleGray[3],
        math.floor(200 * titleAlpha / 255)))
    nvgText(vg, cx, ty + 22, "Material Design · 5 Icons · Long Shadow", nil)
end

-- ============================================================================
-- drawIconGrid
-- ============================================================================
drawIconGrid = function()
    local drawFuncs = { drawCoinIcon, drawGemIcon, drawPotionIcon, drawSwordIcon, drawShieldIcon }
    local labels = { "Gold Coin", "Emerald", "Potion", "Sword", "Shield" }
    for i, c in ipairs(cards) do
        drawIconCard(i, c, drawFuncs[i], labels[i])
    end
end

-- ============================================================================
-- drawIconCard — 卡片 + 入场动画 + 底部彩色条纹
-- ============================================================================
drawIconCard = function(idx, card, drawFunc, label)
    local elapsed = globalTime - enterTime
    local delay = 0.07 * (idx - 1) + 0.15
    local t = math.min(1, math.max(0, (elapsed - delay) / 0.4))
    local c1 = 1.5
    local eased = 1 + (c1 + 1) * ((t - 1) ^ 3) + c1 * ((t - 1) ^ 2)
    local slideY = (1 - eased) * 50
    local fadeAlpha = math.floor(255 * math.min(1, t * 2.5))

    if fadeAlpha <= 0 then return end

    local s = card.scaleT
    local cx = card.x + card.w * 0.5
    local cy = card.y + card.h * 0.5 + slideY
    local w = card.w * s
    local h = card.h * s
    local x = cx - w * 0.5
    local y = cy - h * 0.5
    local cr = 16

    nvgSave(vg)
    nvgGlobalAlpha(vg, fadeAlpha / 255.0)

    -- 卡片阴影
    local shOff = card.hovered and 10 or 5
    local shFea = card.hovered and 24 or 14
    nvgBeginPath(vg)
    nvgRect(vg, x - 28, y - 14, w + 56, h + 42)
    nvgRoundedRect(vg, x, y, w, h, cr)
    nvgPathWinding(vg, NVG_HOLE)
    nvgFillPaint(vg, nvgBoxGradient(vg,
        x + 1, y + shOff, w - 2, h,
        cr + 2, shFea,
        nvgRGBA(0, 0, 0, card.hovered and 160 or 105),
        nvgRGBA(0, 0, 0, 0)))
    nvgFill(vg)

    -- 卡片背景渐变
    nvgBeginPath(vg)
    nvgRoundedRect(vg, x, y, w, h, cr)
    nvgFillPaint(vg, nvgLinearGradient(vg, x, y, x, y + h,
        rgba(P.cardBgLit), rgba(P.cardBg)))
    nvgFill(vg)

    -- 卡片顶部微光
    nvgBeginPath(vg)
    nvgRoundedRect(vg, x, y, w, h * 0.25, cr)
    nvgFillPaint(vg, nvgLinearGradient(vg, x, y, x, y + h * 0.25,
        nvgRGBA(255, 255, 255, 12), nvgRGBA(255, 255, 255, 0)))
    nvgFill(vg)

    -- 卡片光泽带（中部横向微光）
    local glossY = y + h * 0.38
    local glossH = h * 0.08
    nvgSave(vg)
    nvgIntersectScissor(vg, x, y, w, h)
    nvgBeginPath(vg)
    nvgRect(vg, x, glossY, w, glossH)
    nvgFillPaint(vg, nvgLinearGradient(vg, x, glossY, x, glossY + glossH,
        nvgRGBA(255, 255, 255, 0),
        nvgRGBA(255, 255, 255, 8)))
    nvgFill(vg)
    nvgBeginPath(vg)
    nvgRect(vg, x, glossY + glossH, w, glossH)
    nvgFillPaint(vg, nvgLinearGradient(vg, x, glossY + glossH, x, glossY + glossH * 2,
        nvgRGBA(255, 255, 255, 8),
        nvgRGBA(255, 255, 255, 0)))
    nvgFill(vg)
    nvgRestore(vg)

    -- 底部彩色条纹（对应图标主色）
    local stripeH = 4
    local accent = cardAccents[idx]
    nvgSave(vg)
    nvgIntersectScissor(vg, x, y + h - cr, w, cr)
    nvgBeginPath(vg)
    nvgRoundedRect(vg, x, y, w, h, cr)
    nvgFillColor(vg, nvgRGBA(accent[1], accent[2], accent[3], card.hovered and 120 or 60))
    nvgFill(vg)
    nvgRestore(vg)

    -- 卡片边框
    nvgBeginPath(vg)
    nvgRoundedRect(vg, x + 0.5, y + 0.5, w - 1, h - 1, cr - 0.5)
    nvgStrokeColor(vg, nvgRGBA(P.cardBorder[1], P.cardBorder[2], P.cardBorder[3],
        card.hovered and 140 or 50))
    nvgStrokeWidth(vg, 1)
    nvgStroke(vg)

    -- 图标绘制区域 + 浮动微动画
    local iconCx = x + w * 0.5
    local floatPhase = (idx - 1) * 1.25
    local floatAmt = math.sin(globalTime * 1.6 + floatPhase) * 2.5
    local iconCy = y + (h - 36) * 0.47 + floatAmt
    local iconR = iconRadius

    nvgSave(vg)
    nvgIntersectScissor(vg, x + 2, y + 2, w - 4, h - 40)
    drawFunc(iconCx, iconCy, iconR)
    nvgRestore(vg)

    -- 标签
    nvgFontFaceId(vg, fontNormal)
    nvgFontSize(vg, 14)
    nvgTextAlign(vg, NVG_ALIGN_CENTER + NVG_ALIGN_BOTTOM)
    nvgFillColor(vg, nvgRGBA(0, 0, 0, 90))
    nvgText(vg, x + w * 0.5, y + h - 9 + 1, label, nil)
    nvgFillColor(vg, rgba(P.labelWhite))
    nvgText(vg, x + w * 0.5, y + h - 9, label, nil)

    nvgRestore(vg) -- globalAlpha
end

-- ============================================================================
-- drawCoinIcon — 金币（边缘锯齿纹、内外圈、大号$）
-- ============================================================================
drawCoinIcon = function(cx, cy, r)
    local bgR = r

    -- 彩色辉光（背景圆外围）
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy, bgR * 1.22)
    nvgFillPaint(vg, nvgRadialGradient(vg, cx, cy, bgR * 0.85, bgR * 1.22,
        nvgRGBA(P.coinBg[1], P.coinBg[2], P.coinBg[3], 35),
        nvgRGBA(P.coinBg[1], P.coinBg[2], P.coinBg[3], 0)))
    nvgFill(vg)

    -- 圆形背景
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy, bgR)
    nvgFillPaint(vg, nvgLinearGradient(vg, cx - bgR, cy - bgR, cx + bgR, cy + bgR,
        rgba(P.coinBg), rgba(P.coinBgDark)))
    nvgFill(vg)

    drawBgInnerShadow(cx, cy, bgR)

    local coinR = bgR * 0.74

    -- 长阴影
    drawLongShadow45(cx, cy, bgR, function()
        nvgBeginPath(vg)
        nvgCircle(vg, cx, cy, coinR)
    end)

    -- 金币外圈
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy, coinR)
    nvgFillPaint(vg, nvgLinearGradient(vg, cx - coinR, cy - coinR, cx + coinR * 0.5, cy + coinR,
        rgba(P.coinLight), rgba(P.coinMain)))
    nvgFill(vg)

    -- 边缘锯齿纹（coin ridges — 小凹痕）
    local ridgeCount = 24
    for ri = 0, ridgeCount - 1 do
        local angle = (ri / ridgeCount) * math.pi * 2
        local rx1 = cx + math.cos(angle) * coinR
        local ry1 = cy + math.sin(angle) * coinR
        local rx2 = cx + math.cos(angle) * (coinR - 2.5)
        local ry2 = cy + math.sin(angle) * (coinR - 2.5)
        nvgBeginPath(vg)
        nvgMoveTo(vg, rx1, ry1)
        nvgLineTo(vg, rx2, ry2)
        nvgStrokeColor(vg, nvgRGBA(P.coinDark[1], P.coinDark[2], P.coinDark[3], 55))
        nvgStrokeWidth(vg, 1.2)
        nvgStroke(vg)
    end

    -- 内圈凹槽
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy, coinR * 0.80)
    nvgStrokeColor(vg, nvgRGBA(P.coinDark[1], P.coinDark[2], P.coinDark[3], 130))
    nvgStrokeWidth(vg, 2.2)
    nvgStroke(vg)

    -- 内圈亮边
    nvgBeginPath(vg)
    nvgArc(vg, cx, cy, coinR * 0.80, -math.pi * 0.95, -math.pi * 0.15, NVG_CW)
    nvgStrokeColor(vg, nvgRGBA(255, 255, 255, 55))
    nvgStrokeWidth(vg, 1.5)
    nvgStroke(vg)

    -- "$" 符号（浮雕效果：暗底 + 亮顶 + 主色）
    nvgFontFaceId(vg, fontNormal)
    nvgFontSize(vg, coinR * 1.35)
    nvgTextAlign(vg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    -- 暗色底层（下偏移 — 凹刻阴影）
    nvgFillColor(vg, nvgRGBA(P.coinDark[1], P.coinDark[2], P.coinDark[3], 130))
    nvgText(vg, cx + 1, cy + 2, "$", nil)
    -- 亮色顶层（上偏移 — 浮雕高光）
    nvgFillColor(vg, nvgRGBA(255, 245, 180, 60))
    nvgText(vg, cx - 0.5, cy - 1, "$", nil)
    -- 主色层
    nvgFillColor(vg, rgba(P.coinInner))
    nvgText(vg, cx, cy, "$", nil)

    -- 左上高光弧
    nvgBeginPath(vg)
    nvgArc(vg, cx, cy, coinR - 2, -math.pi * 0.85, -math.pi * 0.38, NVG_CW)
    nvgStrokeColor(vg, nvgRGBA(255, 255, 255, 110))
    nvgStrokeWidth(vg, 2.5)
    nvgStroke(vg)

    -- 右下暗弧
    nvgBeginPath(vg)
    nvgArc(vg, cx, cy, coinR - 2, math.pi * 0.1, math.pi * 0.58, NVG_CW)
    nvgStrokeColor(vg, nvgRGBA(0, 0, 0, 45))
    nvgStrokeWidth(vg, 2)
    nvgStroke(vg)

    -- 扫光动画（对角高光带周期性扫过金币）
    local sweepPeriod = 3.5
    local sweepT = math.fmod(globalTime, sweepPeriod) / sweepPeriod
    if sweepT < 0.4 then
        local st = sweepT / 0.4
        local sweepX = cx - coinR * 1.5 + st * coinR * 3
        nvgSave(vg)
        nvgIntersectScissor(vg, cx - coinR, cy - coinR, coinR * 2, coinR * 2)
        nvgBeginPath(vg)
        nvgRect(vg, sweepX - coinR * 0.12, cy - coinR * 1.2, coinR * 0.24, coinR * 2.4)
        nvgFillPaint(vg, nvgLinearGradient(vg,
            sweepX - coinR * 0.12, cy, sweepX + coinR * 0.12, cy,
            nvgRGBA(255, 255, 255, 0),
            nvgRGBA(255, 255, 255, math.floor(75 * math.sin(st * math.pi)))))
        nvgSave(vg)
        nvgRotate(vg, -0.35)  -- 微倾斜
        nvgRestore(vg)
        nvgFill(vg)
        nvgRestore(vg)
    end

    -- 背景圆边框
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy, bgR)
    nvgStrokeColor(vg, nvgRGBA(P.coinBgDark[1], P.coinBgDark[2], P.coinBgDark[3], 100))
    nvgStrokeWidth(vg, 1.5)
    nvgStroke(vg)
end

-- ============================================================================
-- drawGemIcon — 宝石（大切面 + 内折射光 + 双闪光）
-- ============================================================================
drawGemIcon = function(cx, cy, r)
    local bgR = r

    -- 彩色辉光
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy, bgR * 1.22)
    nvgFillPaint(vg, nvgRadialGradient(vg, cx, cy, bgR * 0.85, bgR * 1.22,
        nvgRGBA(P.gemBg[1], P.gemBg[2], P.gemBg[3], 35),
        nvgRGBA(P.gemBg[1], P.gemBg[2], P.gemBg[3], 0)))
    nvgFill(vg)

    -- 背景
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy, bgR)
    nvgFillPaint(vg, nvgLinearGradient(vg, cx, cy - bgR, cx, cy + bgR,
        rgba(P.gemBg), rgba(P.gemBgDark)))
    nvgFill(vg)

    drawBgInnerShadow(cx, cy, bgR)

    local gw = bgR * 1.28
    local gh = bgR * 1.42
    local topH = gh * 0.28
    local gemTop = cy - gh * 0.44

    local function gemOutline()
        nvgBeginPath(vg)
        nvgMoveTo(vg, cx - gw * 0.5, gemTop + topH)
        nvgLineTo(vg, cx - gw * 0.32, gemTop)
        nvgLineTo(vg, cx + gw * 0.32, gemTop)
        nvgLineTo(vg, cx + gw * 0.5, gemTop + topH)
        nvgLineTo(vg, cx, gemTop + gh)
        nvgClosePath(vg)
    end

    -- 长阴影
    drawLongShadow45(cx, cy, bgR, gemOutline)

    -- 底部大三角（深色）
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx - gw * 0.5, gemTop + topH)
    nvgLineTo(vg, cx + gw * 0.5, gemTop + topH)
    nvgLineTo(vg, cx, gemTop + gh)
    nvgClosePath(vg)
    nvgFillColor(vg, rgba(P.gemDark))
    nvgFill(vg)

    -- 底部中央切面（亮光折射）
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx - gw * 0.06, gemTop + topH)
    nvgLineTo(vg, cx + gw * 0.06, gemTop + topH)
    nvgLineTo(vg, cx, gemTop + gh)
    nvgClosePath(vg)
    nvgFillColor(vg, nvgRGBA(P.gemLight[1], P.gemLight[2], P.gemLight[3], 80))
    nvgFill(vg)

    -- 底部左面
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx - gw * 0.5, gemTop + topH)
    nvgLineTo(vg, cx - gw * 0.06, gemTop + topH)
    nvgLineTo(vg, cx, gemTop + gh)
    nvgClosePath(vg)
    nvgFillPaint(vg, nvgLinearGradient(vg,
        cx - gw * 0.5, gemTop + topH, cx, gemTop + gh,
        rgba(P.gemMain), rgba(P.gemFacet)))
    nvgFill(vg)

    -- 底部右面（反光）
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx + gw * 0.5, gemTop + topH)
    nvgLineTo(vg, cx + gw * 0.06, gemTop + topH)
    nvgLineTo(vg, cx, gemTop + gh)
    nvgClosePath(vg)
    nvgFillPaint(vg, nvgLinearGradient(vg,
        cx + gw * 0.5, gemTop + topH, cx, gemTop + gh,
        nvgRGBA(P.gemLight[1], P.gemLight[2], P.gemLight[3], 150),
        rgba(P.gemFacet)))
    nvgFill(vg)

    -- 顶部梯形
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx - gw * 0.32, gemTop)
    nvgLineTo(vg, cx + gw * 0.32, gemTop)
    nvgLineTo(vg, cx + gw * 0.5, gemTop + topH)
    nvgLineTo(vg, cx - gw * 0.5, gemTop + topH)
    nvgClosePath(vg)
    nvgFillPaint(vg, nvgLinearGradient(vg, cx, gemTop, cx, gemTop + topH,
        rgba(P.gemLight), rgba(P.gemMain)))
    nvgFill(vg)

    -- 顶部左三角高光
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx - gw * 0.32, gemTop)
    nvgLineTo(vg, cx - gw * 0.12, gemTop)
    nvgLineTo(vg, cx - gw * 0.5, gemTop + topH)
    nvgClosePath(vg)
    nvgFillColor(vg, nvgRGBA(255, 255, 255, 60))
    nvgFill(vg)

    -- 顶部右三角暗面
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx + gw * 0.32, gemTop)
    nvgLineTo(vg, cx + gw * 0.15, gemTop)
    nvgLineTo(vg, cx + gw * 0.5, gemTop + topH)
    nvgClosePath(vg)
    nvgFillColor(vg, nvgRGBA(0, 0, 0, 30))
    nvgFill(vg)

    -- 切面分割线（从顶部中心到底部各点）
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx - gw * 0.06, gemTop + topH)
    nvgLineTo(vg, cx - gw * 0.15, gemTop)
    nvgStrokeColor(vg, nvgRGBA(P.gemBgDark[1], P.gemBgDark[2], P.gemBgDark[3], 60))
    nvgStrokeWidth(vg, 0.8)
    nvgStroke(vg)

    nvgBeginPath(vg)
    nvgMoveTo(vg, cx + gw * 0.06, gemTop + topH)
    nvgLineTo(vg, cx + gw * 0.15, gemTop)
    nvgStrokeColor(vg, nvgRGBA(P.gemBgDark[1], P.gemBgDark[2], P.gemBgDark[3], 60))
    nvgStrokeWidth(vg, 0.8)
    nvgStroke(vg)

    -- 顶面高光弧（切面钻石光泽）
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx - gw * 0.30, gemTop + 2)
    nvgLineTo(vg, cx + gw * 0.10, gemTop + 2)
    nvgStrokeColor(vg, nvgRGBA(255, 255, 255, 90))
    nvgStrokeWidth(vg, 1.8)
    nvgLineCap(vg, NVG_ROUND)
    nvgStroke(vg)

    -- 宝石轮廓
    gemOutline()
    nvgStrokeColor(vg, nvgRGBA(P.gemBgDark[1], P.gemBgDark[2], P.gemBgDark[3], 110))
    nvgStrokeWidth(vg, 1.2)
    nvgStroke(vg)

    -- 大闪光十字
    local sparkX = cx + gw * 0.18
    local sparkY = gemTop + topH * 0.35
    local sparkS = bgR * 0.16
    local sparkA = math.floor(200 + 55 * math.sin(globalTime * 3.5))
    nvgBeginPath(vg)
    nvgMoveTo(vg, sparkX - sparkS, sparkY)
    nvgLineTo(vg, sparkX + sparkS, sparkY)
    nvgMoveTo(vg, sparkX, sparkY - sparkS)
    nvgLineTo(vg, sparkX, sparkY + sparkS)
    nvgStrokeColor(vg, nvgRGBA(255, 255, 255, sparkA))
    nvgStrokeWidth(vg, 2.2)
    nvgStroke(vg)

    -- 小闪光点
    local sp2x = cx - gw * 0.25
    local sp2y = gemTop + topH + gh * 0.22
    local sp2a = math.floor(130 + 65 * math.sin(globalTime * 2.5 + 1.5))
    nvgBeginPath(vg)
    nvgCircle(vg, sp2x, sp2y, bgR * 0.04)
    nvgFillColor(vg, nvgRGBA(255, 255, 255, sp2a))
    nvgFill(vg)

    -- 第二小闪光
    local sp3x = cx + gw * 0.08
    local sp3y = gemTop + topH + gh * 0.50
    local sp3a = math.floor(100 + 55 * math.sin(globalTime * 4.0 + 3.0))
    nvgBeginPath(vg)
    nvgCircle(vg, sp3x, sp3y, bgR * 0.03)
    nvgFillColor(vg, nvgRGBA(255, 255, 255, sp3a))
    nvgFill(vg)

    -- 背景圆边框
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy, bgR)
    nvgStrokeColor(vg, nvgRGBA(P.gemBgDark[1], P.gemBgDark[2], P.gemBgDark[3], 95))
    nvgStrokeWidth(vg, 1.5)
    nvgStroke(vg)
end

-- ============================================================================
-- drawPotionIcon — 药水瓶（标签星标 + 增强瓶身）
-- ============================================================================
drawPotionIcon = function(cx, cy, r)
    local bgR = r

    -- 彩色辉光
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy, bgR * 1.22)
    nvgFillPaint(vg, nvgRadialGradient(vg, cx, cy, bgR * 0.85, bgR * 1.22,
        nvgRGBA(P.potionBg[1], P.potionBg[2], P.potionBg[3], 35),
        nvgRGBA(P.potionBg[1], P.potionBg[2], P.potionBg[3], 0)))
    nvgFill(vg)

    -- 背景
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy, bgR)
    nvgFillPaint(vg, nvgLinearGradient(vg, cx, cy - bgR, cx, cy + bgR,
        rgba(P.potionBg), rgba(P.potionBgDark)))
    nvgFill(vg)

    drawBgInnerShadow(cx, cy, bgR)

    -- 尺寸
    local bw = bgR * 0.88
    local bh = bgR * 0.84
    local nw = bgR * 0.34
    local nh = bgR * 0.38
    local baseY = cy + bgR * 0.18
    local bodyTop = baseY - bh
    local neckTop = bodyTop - nh

    -- 长阴影
    drawLongShadow45(cx, cy, bgR, function()
        nvgBeginPath(vg)
        nvgRoundedRect(vg, cx - bw * 0.5, bodyTop, bw, bh, bw * 0.22)
        nvgRect(vg, cx - nw * 0.5, neckTop, nw, nh + 3)
        nvgRoundedRect(vg, cx - nw * 0.72, neckTop - 6, nw * 1.44, 9, 3)
    end)

    -- 瓶身
    nvgBeginPath(vg)
    nvgRoundedRect(vg, cx - bw * 0.5, bodyTop, bw, bh, bw * 0.22)
    nvgFillPaint(vg, nvgLinearGradient(vg,
        cx - bw * 0.5, bodyTop, cx + bw * 0.4, baseY,
        rgba(P.potionLight), rgba(P.potionMain)))
    nvgFill(vg)

    -- 液体深色层 + 液面波浪
    local liquidBaseY = bodyTop + bh * 0.42
    local waveAmp = 2.0
    local waveFreq = 2.5
    nvgSave(vg)
    nvgIntersectScissor(vg, cx - bw * 0.5, liquidBaseY - waveAmp - 1, bw, baseY - liquidBaseY + waveAmp + 2)
    nvgBeginPath(vg)
    -- 波浪顶边
    local waveSteps = 12
    local halfBw = bw * 0.40
    for ws = 0, waveSteps do
        local wt = ws / waveSteps
        local wx = cx - halfBw + wt * halfBw * 2
        local wy = liquidBaseY + math.sin(globalTime * waveFreq + wt * math.pi * 2.5) * waveAmp
        if ws == 0 then nvgMoveTo(vg, wx, wy) else nvgLineTo(vg, wx, wy) end
    end
    -- 封闭底部
    nvgLineTo(vg, cx + halfBw, baseY + 5)
    nvgLineTo(vg, cx - halfBw, baseY + 5)
    nvgClosePath(vg)
    nvgFillColor(vg, nvgRGBA(P.potionDark[1], P.potionDark[2], P.potionDark[3], 115))
    nvgFill(vg)
    nvgRestore(vg)

    -- 瓶身高光
    nvgBeginPath(vg)
    nvgRoundedRect(vg, cx - bw * 0.37, bodyTop + bh * 0.10,
        bw * 0.14, bh * 0.58, 4)
    nvgFillColor(vg, nvgRGBA(255, 255, 255, 85))
    nvgFill(vg)

    -- 标签（中间横带 + 星形）
    local labelY = bodyTop + bh * 0.30
    local labelH = bh * 0.24
    nvgBeginPath(vg)
    nvgRect(vg, cx - bw * 0.38, labelY, bw * 0.76, labelH)
    nvgFillColor(vg, nvgRGBA(255, 255, 255, 35))
    nvgFill(vg)

    -- 标签上的小星星
    local starCx = cx + bw * 0.02
    local starCy = labelY + labelH * 0.5
    local starR = labelH * 0.28
    local starInR = starR * 0.42
    nvgBeginPath(vg)
    for si = 0, 9 do
        local angle = -math.pi / 2 + (si / 10) * math.pi * 2
        local rad = (si % 2 == 0) and starR or starInR
        local sx = starCx + math.cos(angle) * rad
        local sy = starCy + math.sin(angle) * rad
        if si == 0 then nvgMoveTo(vg, sx, sy) else nvgLineTo(vg, sx, sy) end
    end
    nvgClosePath(vg)
    nvgFillColor(vg, nvgRGBA(P.potionLabel[1], P.potionLabel[2], P.potionLabel[3], 180))
    nvgFill(vg)

    -- 气泡
    local bubT = globalTime * 1.4
    for b = 1, 4 do
        local bphase = math.fmod(bubT + b * 0.95, 3.0)
        if bphase < 2.2 then
            local bt = bphase / 2.2
            local bx = cx + (b - 2.5) * bw * 0.14
            local by = baseY - bh * 0.08 - bt * bh * 0.52
            local br = 2.2 + (1 - bt) * 1.5
            local ba = math.floor(145 * math.sin(bt * math.pi))
            nvgBeginPath(vg)
            nvgCircle(vg, bx, by, br)
            nvgFillColor(vg, nvgRGBA(255, 255, 255, ba))
            nvgFill(vg)
        end
    end

    -- 瓶身描边
    nvgBeginPath(vg)
    nvgRoundedRect(vg, cx - bw * 0.5, bodyTop, bw, bh, bw * 0.22)
    nvgStrokeColor(vg, nvgRGBA(P.potionBgDark[1], P.potionBgDark[2], P.potionBgDark[3], 85))
    nvgStrokeWidth(vg, 1.2)
    nvgStroke(vg)

    -- 瓶颈
    nvgBeginPath(vg)
    nvgRect(vg, cx - nw * 0.5, neckTop, nw, nh + 3)
    nvgFillPaint(vg, nvgLinearGradient(vg,
        cx - nw * 0.5, neckTop, cx + nw * 0.5, neckTop,
        rgba(P.potionGlass), rgba(P.potionGlassD)))
    nvgFill(vg)

    -- 瓶颈高光
    nvgBeginPath(vg)
    nvgRect(vg, cx - nw * 0.36, neckTop + 2, nw * 0.18, nh * 0.68)
    nvgFillColor(vg, nvgRGBA(255, 255, 255, 55))
    nvgFill(vg)

    -- 软木塞
    nvgBeginPath(vg)
    nvgRoundedRect(vg, cx - nw * 0.70, neckTop - 7, nw * 1.40, 10, 3)
    nvgFillPaint(vg, nvgLinearGradient(vg,
        cx, neckTop - 7, cx, neckTop + 3,
        rgba(P.potionCork), rgba(P.potionCorkD)))
    nvgFill(vg)

    -- 软木塞纹理线
    for li = 1, 2 do
        local ly = neckTop - 7 + li * 3.2
        nvgBeginPath(vg)
        nvgMoveTo(vg, cx - nw * 0.52, ly)
        nvgLineTo(vg, cx + nw * 0.52, ly)
        nvgStrokeColor(vg, nvgRGBA(0, 0, 0, 35))
        nvgStrokeWidth(vg, 0.8)
        nvgStroke(vg)
    end

    -- 背景圆
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy, bgR)
    nvgStrokeColor(vg, nvgRGBA(P.potionBgDark[1], P.potionBgDark[2], P.potionBgDark[3], 95))
    nvgStrokeWidth(vg, 1.5)
    nvgStroke(vg)
end

-- ============================================================================
-- drawSwordIcon — 剑（宽刀刃 + 符文 + 护手装饰）
-- ============================================================================
drawSwordIcon = function(cx, cy, r)
    local bgR = r

    -- 彩色辉光
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy, bgR * 1.22)
    nvgFillPaint(vg, nvgRadialGradient(vg, cx, cy, bgR * 0.85, bgR * 1.22,
        nvgRGBA(P.swordBg[1], P.swordBg[2], P.swordBg[3], 35),
        nvgRGBA(P.swordBg[1], P.swordBg[2], P.swordBg[3], 0)))
    nvgFill(vg)

    -- 背景
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy, bgR)
    nvgFillPaint(vg, nvgLinearGradient(vg, cx, cy - bgR, cx, cy + bgR,
        rgba(P.swordBg), rgba(P.swordBgDark)))
    nvgFill(vg)

    drawBgInnerShadow(cx, cy, bgR)

    -- 剑的尺寸（R5加大）
    local bladeW = bgR * 0.50
    local bladeH = bgR * 1.26
    local guardW = bgR * 0.92
    local guardH = bgR * 0.15
    local gripW = bgR * 0.22
    local gripH = bgR * 0.30
    local pommelR = bgR * 0.13

    local swordTop = cy - bgR * 0.72
    local guardY = swordTop + bladeH
    local gripTop = guardY + guardH
    local pommelY = gripTop + gripH

    -- 长阴影
    drawLongShadow45(cx, cy, bgR, function()
        nvgBeginPath(vg)
        nvgMoveTo(vg, cx, swordTop)
        nvgLineTo(vg, cx - bladeW * 0.5, swordTop + bladeW * 0.65)
        nvgLineTo(vg, cx + bladeW * 0.5, swordTop + bladeW * 0.65)
        nvgClosePath(vg)
        nvgRect(vg, cx - bladeW * 0.5, swordTop + bladeW * 0.45, bladeW, bladeH - bladeW * 0.45)
        nvgRoundedRect(vg, cx - guardW * 0.5, guardY, guardW, guardH, 3)
        nvgRect(vg, cx - gripW * 0.5, gripTop, gripW, gripH)
        nvgCircle(vg, cx, pommelY + pommelR, pommelR)
    end)

    -- 刀身 — 左半亮、右半暗（双色斜切 bevel 效果）
    nvgBeginPath(vg)
    nvgRect(vg, cx - bladeW * 0.5, swordTop + bladeW * 0.45, bladeW, bladeH - bladeW * 0.45)
    nvgFillColor(vg, rgba(P.swordBlade))
    nvgFill(vg)

    -- 左侧亮面
    nvgSave(vg)
    nvgIntersectScissor(vg, cx - bladeW * 0.5, swordTop, bladeW * 0.5, bladeH)
    nvgBeginPath(vg)
    nvgRect(vg, cx - bladeW * 0.5, swordTop + bladeW * 0.45, bladeW, bladeH - bladeW * 0.45)
    nvgFillColor(vg, rgba(P.swordBladeL))
    nvgFill(vg)
    nvgRestore(vg)

    -- 右侧暗面
    nvgSave(vg)
    nvgIntersectScissor(vg, cx, swordTop, bladeW * 0.5, bladeH)
    nvgBeginPath(vg)
    nvgRect(vg, cx - bladeW * 0.5, swordTop + bladeW * 0.45, bladeW, bladeH - bladeW * 0.45)
    nvgFillColor(vg, rgba(P.swordBladeD))
    nvgFill(vg)
    nvgRestore(vg)

    -- 中心 fuller（血槽高光线）
    local fullerW = bladeW * 0.08
    nvgBeginPath(vg)
    nvgRect(vg, cx - fullerW * 0.5, swordTop + bladeW * 0.9,
        fullerW, bladeH * 0.58)
    nvgFillColor(vg, nvgRGBA(255, 255, 255, 55))
    nvgFill(vg)

    -- 刀刃左边缘高光
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx - bladeW * 0.5, swordTop + bladeW * 0.65)
    nvgLineTo(vg, cx - bladeW * 0.5, guardY)
    nvgStrokeColor(vg, nvgRGBA(255, 255, 255, 80))
    nvgStrokeWidth(vg, 1.5)
    nvgStroke(vg)

    -- 刀身符文（小菱形标记 + 脉冲发光动画）
    local runeY = swordTop + bladeH * 0.40
    local runeS = bladeW * 0.14
    local runeGlow = math.floor(45 + 40 * math.sin(globalTime * 2.8))
    for ri = 0, 2 do
        local ry = runeY + ri * (runeS * 2.8)
        -- 符文辉光
        nvgBeginPath(vg)
        nvgCircle(vg, cx, ry, runeS * 1.5)
        nvgFillPaint(vg, nvgRadialGradient(vg, cx, ry, runeS * 0.3, runeS * 1.5,
            nvgRGBA(P.swordRune[1], P.swordRune[2], P.swordRune[3], runeGlow),
            nvgRGBA(P.swordRune[1], P.swordRune[2], P.swordRune[3], 0)))
        nvgFill(vg)
        -- 符文菱形
        nvgBeginPath(vg)
        nvgMoveTo(vg, cx, ry - runeS)
        nvgLineTo(vg, cx + runeS * 0.6, ry)
        nvgLineTo(vg, cx, ry + runeS)
        nvgLineTo(vg, cx - runeS * 0.6, ry)
        nvgClosePath(vg)
        nvgFillColor(vg, nvgRGBA(P.swordRune[1], P.swordRune[2], P.swordRune[3],
            math.floor(70 + 40 * math.sin(globalTime * 2.8 + ri * 0.8))))
        nvgFill(vg)
    end

    -- 暗侧线
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx + bladeW * 0.5, swordTop + bladeW * 0.65)
    nvgLineTo(vg, cx + bladeW * 0.5, guardY)
    nvgStrokeColor(vg, nvgRGBA(0, 0, 0, 35))
    nvgStrokeWidth(vg, 1.5)
    nvgStroke(vg)

    -- 刀尖
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx, swordTop)
    nvgLineTo(vg, cx - bladeW * 0.5, swordTop + bladeW * 0.65)
    nvgLineTo(vg, cx + bladeW * 0.5, swordTop + bladeW * 0.65)
    nvgClosePath(vg)
    nvgFillPaint(vg, nvgLinearGradient(vg,
        cx, swordTop, cx, swordTop + bladeW * 0.65,
        rgba(P.swordBladeL), rgba(P.swordBlade)))
    nvgFill(vg)

    -- 刀尖高光线
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx, swordTop + 2)
    nvgLineTo(vg, cx, swordTop + bladeW * 0.5)
    nvgStrokeColor(vg, nvgRGBA(255, 255, 255, 70))
    nvgStrokeWidth(vg, 1)
    nvgStroke(vg)

    -- 护手
    nvgBeginPath(vg)
    nvgRoundedRect(vg, cx - guardW * 0.5, guardY, guardW, guardH, 4)
    nvgFillPaint(vg, nvgLinearGradient(vg,
        cx, guardY, cx, guardY + guardH,
        rgba(P.swordGuard), rgba(P.swordGuardD)))
    nvgFill(vg)

    -- 护手高光
    nvgBeginPath(vg)
    nvgRoundedRect(vg, cx - guardW * 0.5 + 3, guardY + 2,
        guardW - 6, guardH * 0.35, 2)
    nvgFillColor(vg, nvgRGBA(255, 255, 255, 65))
    nvgFill(vg)

    -- 护手末端宝石装饰
    for side = -1, 1, 2 do
        local gex = cx + side * guardW * 0.48
        local gey = guardY + guardH * 0.5
        local gemR = guardH * 0.38
        -- 宝石底色
        nvgBeginPath(vg)
        nvgCircle(vg, gex, gey, gemR)
        nvgFillPaint(vg, nvgRadialGradient(vg,
            gex - gemR * 0.3, gey - gemR * 0.3, gemR * 0.1, gemR,
            nvgRGBA(P.swordRune[1], P.swordRune[2], P.swordRune[3], 200),
            nvgRGBA(60, 100, 180, 200)))
        nvgFill(vg)
        -- 宝石高光
        nvgBeginPath(vg)
        nvgCircle(vg, gex - gemR * 0.25, gey - gemR * 0.25, gemR * 0.35)
        nvgFillColor(vg, nvgRGBA(255, 255, 255, 90))
        nvgFill(vg)
        -- 宝石边框
        nvgBeginPath(vg)
        nvgCircle(vg, gex, gey, gemR)
        nvgStrokeColor(vg, rgba(P.swordGuardD))
        nvgStrokeWidth(vg, 1)
        nvgStroke(vg)
    end

    -- 握柄条纹
    local stripeCount = 5
    local stripeH = gripH / stripeCount
    for s = 0, stripeCount - 1 do
        nvgBeginPath(vg)
        nvgRect(vg, cx - gripW * 0.5, gripTop + s * stripeH, gripW, stripeH)
        nvgFillColor(vg, (s % 2 == 0) and rgba(P.swordGrip) or rgba(P.swordGripD))
        nvgFill(vg)
    end

    -- 握柄高光
    nvgBeginPath(vg)
    nvgRect(vg, cx - gripW * 0.5, gripTop, gripW * 0.22, gripH)
    nvgFillColor(vg, nvgRGBA(255, 255, 255, 28))
    nvgFill(vg)

    -- 剑首
    nvgBeginPath(vg)
    nvgCircle(vg, cx, pommelY + pommelR, pommelR)
    nvgFillPaint(vg, nvgRadialGradient(vg,
        cx - pommelR * 0.3, pommelY + pommelR - pommelR * 0.3,
        pommelR * 0.15, pommelR,
        rgba(P.swordPommel), rgba(P.swordGuardD)))
    nvgFill(vg)

    -- 剑首高光
    nvgBeginPath(vg)
    nvgArc(vg, cx, pommelY + pommelR, pommelR * 0.7,
        -math.pi * 0.8, -math.pi * 0.2, NVG_CW)
    nvgStrokeColor(vg, nvgRGBA(255, 255, 255, 50))
    nvgStrokeWidth(vg, 1)
    nvgStroke(vg)

    -- 刀刃能量光环（动态蓝色光芒沿刀身散射）
    local auraAlpha = math.floor(18 + 12 * math.sin(globalTime * 3.0))
    nvgSave(vg)
    nvgIntersectScissor(vg, cx - bgR, cy - bgR, bgR * 2, bgR * 2)
    -- 左侧光芒
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx - bladeW * 0.5, swordTop + bladeW * 0.7)
    nvgLineTo(vg, cx - bladeW * 0.5, guardY)
    nvgLineTo(vg, cx - bladeW * 1.1, guardY * 0.5 + swordTop * 0.5)
    nvgClosePath(vg)
    nvgFillPaint(vg, nvgLinearGradient(vg,
        cx - bladeW * 0.5, cy, cx - bladeW * 1.1, cy,
        nvgRGBA(P.swordRune[1], P.swordRune[2], P.swordRune[3], auraAlpha),
        nvgRGBA(P.swordRune[1], P.swordRune[2], P.swordRune[3], 0)))
    nvgFill(vg)
    -- 右侧光芒
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx + bladeW * 0.5, swordTop + bladeW * 0.7)
    nvgLineTo(vg, cx + bladeW * 0.5, guardY)
    nvgLineTo(vg, cx + bladeW * 1.1, guardY * 0.5 + swordTop * 0.5)
    nvgClosePath(vg)
    nvgFillPaint(vg, nvgLinearGradient(vg,
        cx + bladeW * 0.5, cy, cx + bladeW * 1.1, cy,
        nvgRGBA(P.swordRune[1], P.swordRune[2], P.swordRune[3], auraAlpha),
        nvgRGBA(P.swordRune[1], P.swordRune[2], P.swordRune[3], 0)))
    nvgFill(vg)
    nvgRestore(vg)

    -- 背景圆边框
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy, bgR)
    nvgStrokeColor(vg, nvgRGBA(P.swordBgDark[1], P.swordBgDark[2], P.swordBgDark[3], 105))
    nvgStrokeWidth(vg, 1.5)
    nvgStroke(vg)
end

-- ============================================================================
-- drawShieldIcon — 盾牌（铆钉 + 加大星形 + 强化金边）
-- ============================================================================
drawShieldIcon = function(cx, cy, r)
    local bgR = r

    -- 彩色辉光
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy, bgR * 1.22)
    nvgFillPaint(vg, nvgRadialGradient(vg, cx, cy, bgR * 0.85, bgR * 1.22,
        nvgRGBA(P.shieldBg[1], P.shieldBg[2], P.shieldBg[3], 35),
        nvgRGBA(P.shieldBg[1], P.shieldBg[2], P.shieldBg[3], 0)))
    nvgFill(vg)

    -- 背景
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy, bgR)
    nvgFillPaint(vg, nvgLinearGradient(vg, cx, cy - bgR, cx, cy + bgR,
        rgba(P.shieldBg), rgba(P.shieldBgDark)))
    nvgFill(vg)

    drawBgInnerShadow(cx, cy, bgR)

    local sw = bgR * 1.38
    local sh = bgR * 1.52
    local shieldTop = cy - sh * 0.42

    local function shieldPath(ox, oy)
        ox = ox or 0; oy = oy or 0
        nvgMoveTo(vg, cx - sw * 0.46 + ox, shieldTop + oy)
        nvgLineTo(vg, cx + sw * 0.46 + ox, shieldTop + oy)
        nvgBezierTo(vg,
            cx + sw * 0.50 + ox, shieldTop + sh * 0.22 + oy,
            cx + sw * 0.42 + ox, shieldTop + sh * 0.60 + oy,
            cx + ox, shieldTop + sh + oy)
        nvgBezierTo(vg,
            cx - sw * 0.42 + ox, shieldTop + sh * 0.60 + oy,
            cx - sw * 0.50 + ox, shieldTop + sh * 0.22 + oy,
            cx - sw * 0.46 + ox, shieldTop + oy)
    end

    -- 长阴影
    drawLongShadow45(cx, cy, bgR, function()
        nvgBeginPath(vg)
        shieldPath()
        nvgClosePath(vg)
    end)

    -- 盾牌主体
    nvgBeginPath(vg)
    shieldPath()
    nvgClosePath(vg)
    nvgFillPaint(vg, nvgLinearGradient(vg, cx, shieldTop, cx, shieldTop + sh,
        rgba(P.shieldLight), rgba(P.shieldMain)))
    nvgFill(vg)

    -- 右半暗面
    nvgSave(vg)
    nvgIntersectScissor(vg, cx, shieldTop - 2, sw, sh + 4)
    nvgBeginPath(vg)
    shieldPath()
    nvgClosePath(vg)
    nvgFillColor(vg, nvgRGBA(0, 0, 0, 28))
    nvgFill(vg)
    nvgRestore(vg)

    -- 金边（双层效果）
    nvgBeginPath(vg)
    shieldPath()
    nvgClosePath(vg)
    nvgStrokeColor(vg, rgba(P.shieldRim))
    nvgStrokeWidth(vg, 3.5)
    nvgStroke(vg)

    -- 内金边
    nvgBeginPath(vg)
    shieldPath()
    nvgClosePath(vg)
    nvgStrokeColor(vg, nvgRGBA(P.shieldRimD[1], P.shieldRimD[2], P.shieldRimD[3], 80))
    nvgStrokeWidth(vg, 1)
    nvgStroke(vg)

    -- 中心竖线
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx, shieldTop + 7)
    nvgLineTo(vg, cx, shieldTop + sh - 10)
    nvgStrokeColor(vg, nvgRGBA(P.shieldRimD[1], P.shieldRimD[2], P.shieldRimD[3], 130))
    nvgStrokeWidth(vg, 2.2)
    nvgStroke(vg)

    -- 中心横线
    local hlineY = shieldTop + sh * 0.36
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx - sw * 0.40, hlineY)
    nvgLineTo(vg, cx + sw * 0.40, hlineY)
    nvgStrokeColor(vg, nvgRGBA(P.shieldRimD[1], P.shieldRimD[2], P.shieldRimD[3], 130))
    nvgStrokeWidth(vg, 2.2)
    nvgStroke(vg)

    -- 中心星形（大号 + 脉冲辉光）
    local starCx = cx
    local starCy = shieldTop + sh * 0.30
    local starOuter = bgR * 0.30
    local starInner = starOuter * 0.40
    local starPoints = 5

    -- 星形脉冲辉光
    local starPulse = math.floor(30 + 25 * math.sin(globalTime * 2.2))
    nvgBeginPath(vg)
    nvgCircle(vg, starCx, starCy, starOuter * 1.6)
    nvgFillPaint(vg, nvgRadialGradient(vg,
        starCx, starCy, starOuter * 0.4, starOuter * 1.6,
        nvgRGBA(P.shieldStar[1], P.shieldStar[2], P.shieldStar[3], starPulse),
        nvgRGBA(P.shieldStar[1], P.shieldStar[2], P.shieldStar[3], 0)))
    nvgFill(vg)

    nvgBeginPath(vg)
    for si = 0, starPoints * 2 - 1 do
        local angle = -math.pi / 2 + (si / (starPoints * 2)) * math.pi * 2
        local rad = (si % 2 == 0) and starOuter or starInner
        local sx = starCx + math.cos(angle) * rad
        local sy = starCy + math.sin(angle) * rad
        if si == 0 then nvgMoveTo(vg, sx, sy) else nvgLineTo(vg, sx, sy) end
    end
    nvgClosePath(vg)
    nvgFillColor(vg, rgba(P.shieldStar))
    nvgFill(vg)

    -- 星形描边
    nvgStrokeColor(vg, nvgRGBA(P.shieldRimD[1], P.shieldRimD[2], P.shieldRimD[3], 100))
    nvgStrokeWidth(vg, 1.2)
    nvgStroke(vg)

    -- 星形高光
    nvgBeginPath(vg)
    for si = 0, starPoints * 2 - 1 do
        local angle = -math.pi / 2 + (si / (starPoints * 2)) * math.pi * 2
        local rad = ((si % 2 == 0) and starOuter or starInner) * 0.7
        local sx = starCx + math.cos(angle) * rad
        local sy = starCy + math.sin(angle) * rad
        if si == 0 then nvgMoveTo(vg, sx, sy) else nvgLineTo(vg, sx, sy) end
    end
    nvgClosePath(vg)
    nvgFillColor(vg, nvgRGBA(255, 255, 255, 40))
    nvgFill(vg)

    -- 铆钉（4个角落）
    local rivetPositions = {
        { cx - sw * 0.32, shieldTop + sh * 0.12 },
        { cx + sw * 0.32, shieldTop + sh * 0.12 },
        { cx - sw * 0.28, shieldTop + sh * 0.55 },
        { cx + sw * 0.28, shieldTop + sh * 0.55 },
    }
    for _, rp in ipairs(rivetPositions) do
        -- 铆钉阴影
        nvgBeginPath(vg)
        nvgCircle(vg, rp[1] + 0.5, rp[2] + 1, bgR * 0.04)
        nvgFillColor(vg, nvgRGBA(0, 0, 0, 50))
        nvgFill(vg)
        -- 铆钉
        nvgBeginPath(vg)
        nvgCircle(vg, rp[1], rp[2], bgR * 0.04)
        nvgFillPaint(vg, nvgRadialGradient(vg,
            rp[1] - 1, rp[2] - 1, bgR * 0.01, bgR * 0.04,
            nvgRGBA(P.shieldRivet[1], P.shieldRivet[2], P.shieldRivet[3], 255),
            nvgRGBA(P.shieldRimD[1], P.shieldRimD[2], P.shieldRimD[3], 255)))
        nvgFill(vg)
    end

    -- 左半斜面高光（与右半暗面形成完整 bevel）
    nvgSave(vg)
    nvgIntersectScissor(vg, cx - sw * 0.52, shieldTop - 2, sw * 0.52, sh * 0.65)
    nvgBeginPath(vg)
    shieldPath()
    nvgClosePath(vg)
    nvgFillPaint(vg, nvgLinearGradient(vg,
        cx - sw * 0.52, shieldTop, cx, shieldTop + sh * 0.6,
        nvgRGBA(255, 255, 255, 42), nvgRGBA(255, 255, 255, 0)))
    nvgFill(vg)
    nvgRestore(vg)

    -- 背景圆
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy, bgR)
    nvgStrokeColor(vg, nvgRGBA(P.shieldBgDark[1], P.shieldBgDark[2], P.shieldBgDark[3], 95))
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
    nvgFillColor(vg, nvgRGBA(88, 98, 130, 105))
    nvgText(vg, logicalW * 0.5, logicalH - 10, "LG1-01 · Flat Design · NanoVG BindCraft", nil)
end

return M
