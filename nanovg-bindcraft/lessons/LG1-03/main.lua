-- ============================================================================
-- NanoVG BindCraft — LG1-03: 像素风图标 (R4)
-- 风格: Pixel Art / 8-bit
-- 纯 NanoVG 绘制，无 UI 库依赖，无图片资源
-- 目标: 心/星/箭头/钥匙/宝箱 — 5 种 8-bit 像素图标
-- 核心技法: 网格对齐绘制、有限色数(4-8色)、抖动渐变(dithering)、
--           亚像素禁止、像素轮廓、逐像素闪烁动画
-- R3 改进: idle浮动、dithering纹理、背景辉光+接触阴影、阶梯AA
-- ============================================================================

require "LuaScripts/Utilities/Sample"

local vg = nil
local fontNormal = -1
local logicalW, logicalH, dpr
local globalTime = 0

-- ============================================================================
-- Palette — 8-bit 复古配色（每图标限 4-8 色 + 黑色轮廓）
-- ============================================================================
local P = {
    -- 背景 — 深紫蓝 retro 感
    bgTop       = { 18, 14, 32 },
    bgBottom    = { 8, 6, 18 },
    gridLine    = { 38, 32, 58 },

    -- 心 Heart — 红系 5 色 + dither中间色
    heartMain    = { 232, 48, 58 },
    heartLight   = { 255, 108, 108 },
    heartDark    = { 168, 22, 32 },
    heartDeep    = { 108, 8, 18 },
    heartSpec    = { 255, 195, 195 },
    heartDither  = { 245, 78, 82 },   -- R3: dithering用 主红↔高光中间色

    -- 星 Star — 金黄系 5 色
    starMain     = { 255, 215, 48 },
    starLight    = { 255, 245, 148 },
    starDark     = { 198, 155, 18 },
    starDeep     = { 148, 108, 8 },
    starSpec     = { 255, 255, 220 },

    -- 箭头 Arrow — 棕+银 8 色
    arrowShaft   = { 158, 108, 58 },
    arrowShaftD  = { 108, 72, 32 },
    arrowShaftL  = { 192, 142, 82 },
    arrowHead    = { 195, 205, 218 },
    arrowHeadL   = { 228, 235, 245 },
    arrowHeadD   = { 135, 145, 158 },
    arrowFletch  = { 218, 58, 48 },
    arrowFletchL = { 248, 108, 88 },

    -- 钥匙 Key — 金属金 5 色 + 装饰色
    keyMain      = { 235, 198, 58 },
    keyLight     = { 255, 235, 128 },
    keyDark      = { 178, 138, 28 },
    keyDeep      = { 128, 95, 12 },
    keySpec      = { 255, 248, 195 },
    keyDecor     = { 195, 158, 38 },   -- R3: 环头装饰刻痕

    -- 宝箱 Chest — 棕+金 8 色
    chestWood    = { 148, 85, 38 },
    chestWoodD   = { 98, 55, 18 },
    chestWoodL   = { 185, 118, 58 },
    chestWoodHL  = { 212, 155, 85 },
    chestMetal   = { 215, 185, 58 },
    chestMetalD  = { 158, 128, 28 },
    chestMetalL  = { 245, 225, 108 },
    chestLock    = { 235, 205, 68 },

    -- 通用
    black        = { 0, 0, 0 },
    white        = { 255, 255, 255 },
    outline      = { 18, 12, 28 },
    shadow       = { 8, 4, 16 },
    cardBg       = { 28, 24, 45 },
    cardBgLit    = { 38, 32, 58 },
    cardBorder   = { 55, 48, 78 },
    titleGold    = { 255, 225, 88 },
    subtitleGray = { 128, 118, 148 },
    labelWhite   = { 225, 218, 238 },
}

-- ============================================================================
-- Forward declarations
-- ============================================================================
local drawBackground, drawTitle, drawIconGrid, drawIconCard
local drawHeartIcon, drawStarIcon, drawArrowIcon, drawKeyIcon, drawChestIcon
local drawFooter
local rgba, lerpVal, hash
local drawPixelGrid, drawPixelShadow
local drawStaircaseAA   -- R3: 阶梯转角AA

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
    { 232, 48, 58 },
    { 255, 215, 48 },
    { 195, 205, 218 },
    { 235, 198, 58 },
    { 148, 85, 38 },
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

hash = function(x, y, seed)
    seed = seed or 0
    local h = x * 374761393 + y * 668265263 + seed * 1274126177
    h = (h ~ (h >> 13)) * 1274126177
    h = h ~ (h >> 16)
    return (math.abs(h) % 10000) / 10000.0
end

-- ============================================================================
-- drawPixelGrid — 核心像素渲染器
-- ============================================================================
drawPixelGrid = function(grid, palette, ox, oy, pixelSize)
    local ps = pixelSize
    for row = 1, #grid do
        local line = grid[row]
        for col = 1, #line do
            local idx = line[col]
            if idx > 0 and palette[idx] then
                local c = palette[idx]
                nvgBeginPath(vg)
                nvgRect(vg, ox + (col - 1) * ps, oy + (row - 1) * ps, ps, ps)
                nvgFillColor(vg, nvgRGBA(c[1], c[2], c[3], c[4] or 255))
                nvgFill(vg)
            end
        end
    end
end

-- ============================================================================
-- drawPixelShadow — 像素投影（向右下偏移的半透明黑色剪影）
-- ============================================================================
drawPixelShadow = function(grid, ox, oy, pixelSize, offX, offY)
    local ps = pixelSize
    offX = offX or 2
    offY = offY or 2
    for row = 1, #grid do
        local line = grid[row]
        for col = 1, #line do
            if line[col] > 0 then
                nvgBeginPath(vg)
                nvgRect(vg, ox + (col - 1 + offX) * ps, oy + (row - 1 + offY) * ps, ps, ps)
                nvgFillColor(vg, nvgRGBA(0, 0, 0, 80))
                nvgFill(vg)
            end
        end
    end
end

-- ============================================================================
-- R4: drawStaircaseAA — 只对轮廓像素(idx==1)的外凸角生成AA点
-- 修复R3：不再对内部色彩边界生成AA，消除心形dithering区域的毛躁噪点
-- ============================================================================
drawStaircaseAA = function(grid, palette, ox, oy, pixelSize, aaColor, aaAlpha)
    local ps = pixelSize
    aaAlpha = aaAlpha or 80
    local rows = #grid
    local function getCell(r, c)
        if r < 1 or r > rows then return 0 end
        local line = grid[r]
        if c < 1 or c > #line then return 0 end
        return line[c]
    end

    for row = 1, rows do
        local line = grid[row]
        for col = 1, #line do
            -- R4: 只处理轮廓像素(idx==1)，跳过内部填充像素
            if line[col] == 1 then
                local dirs = {
                    { -1, -1, -1, 0, 0, -1 },
                    { -1,  1, -1, 0, 0,  1 },
                    {  1, -1,  1, 0, 0, -1 },
                    {  1,  1,  1, 0, 0,  1 },
                }
                for _, d in ipairs(dirs) do
                    local diagR, diagC = row + d[1], col + d[2]
                    local adjR1, adjC1 = row + d[3], col + d[4]
                    local adjR2, adjC2 = row + d[5], col + d[6]
                    if getCell(diagR, diagC) == 0
                       and getCell(adjR1, adjC1) == 0
                       and getCell(adjR2, adjC2) == 0 then
                        nvgBeginPath(vg)
                        nvgRect(vg, ox + (diagC - 1) * ps, oy + (diagR - 1) * ps, ps, ps)
                        nvgFillColor(vg, nvgRGBA(aaColor[1], aaColor[2], aaColor[3], aaAlpha))
                        nvgFill(vg)
                    end
                end
            end
        end
    end
end

-- ============================================================================
-- R3: idle浮动 — 像素级垂直弹跳（整数ps偏移）
-- 返回 y 偏移量（像素单位，是 ps 的整数倍）
-- ============================================================================
local function getIdleFloat(iconIndex, ps)
    -- 每个图标相位错开 0.4s
    local phase = (iconIndex - 1) * 0.4
    local t = globalTime + phase
    -- 0.8Hz 正弦波，量化为 -1, 0, +1 像素偏移
    local raw = math.sin(t * 0.8 * 2 * math.pi)
    local quantized
    if raw > 0.33 then quantized = -1
    elseif raw < -0.33 then quantized = 1
    else quantized = 0
    end
    return quantized * ps
end

-- ============================================================================
-- recalcLayout
-- ============================================================================
local function recalcLayout()
    local cols
    if logicalW < 500 then cols = 2
    elseif logicalW < 800 then cols = 3
    else cols = 5 end

    local marginX = 24
    local marginTop = 68
    local marginBot = 28
    local maxGap = 16

    local rows = math.ceil(5 / cols)
    local availW = logicalW - marginX * 2
    local availH = logicalH - marginTop - marginBot

    local maxCardW = math.floor((availW - (cols - 1) * maxGap) / cols)
    local maxCardH = math.floor((availH - (rows - 1) * maxGap) / rows)

    cardW = math.min(maxCardW, 220)
    cardH = math.min(cardW * 1.28 + 36, maxCardH)
    cardGap = math.min(maxGap, math.floor(cardW * 0.07))
    iconRadius = math.floor(math.min(cardW * 0.42, (cardH - 40) * 0.45))

    local totalW = cols * cardW + (cols - 1) * cardGap
    local totalH = rows * cardH + (rows - 1) * cardGap
    gridStartX = math.floor((logicalW - totalW) / 2)
    gridStartY = math.floor(marginTop + (availH - totalH) / 2)

    cards = {}
    local iconNames = { "HEART", "STAR", "ARROW", "KEY", "CHEST" }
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
        local target = c.hovered and 1.05 or 1.0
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
-- drawBackground
-- ============================================================================
drawBackground = function()
    nvgBeginPath(vg)
    nvgRect(vg, 0, 0, logicalW, logicalH)
    nvgFillPaint(vg, nvgLinearGradient(vg, 0, 0, 0, logicalH,
        rgba(P.bgTop), rgba(P.bgBottom)))
    nvgFill(vg)

    -- 像素网格
    local spacing = 16
    nvgStrokeWidth(vg, 0.5)
    nvgStrokeColor(vg, rgba(P.gridLine, 22))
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

    -- CRT 扫描线
    for sy = 0, logicalH, 3 do
        nvgBeginPath(vg)
        nvgRect(vg, 0, sy, logicalW, 1)
        nvgFillColor(vg, nvgRGBA(0, 0, 0, 12))
        nvgFill(vg)
    end

    -- 暗角
    local vR = logicalW * 0.7
    nvgBeginPath(vg)
    nvgRect(vg, 0, 0, logicalW, logicalH)
    nvgFillPaint(vg, nvgRadialGradient(vg,
        logicalW * 0.5, logicalH * 0.5,
        vR * 0.5, vR,
        nvgRGBA(0, 0, 0, 0), nvgRGBA(0, 0, 0, 55)))
    nvgFill(vg)
end

-- ============================================================================
-- drawTitle
-- ============================================================================
drawTitle = function()
    local cx = logicalW * 0.5
    local elapsed = globalTime - enterTime
    local titleA = math.floor(255 * math.min(1, elapsed / 0.6))

    nvgFontFace(vg, "misans")
    nvgFontSize(vg, 22)
    nvgTextAlign(vg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)

    -- 像素风阴影（2px偏移）
    nvgFillColor(vg, nvgRGBA(0, 0, 0, math.floor(titleA * 0.6)))
    nvgText(vg, cx + 2, 30 + 2, "PIXEL ART ICONS")
    nvgFillColor(vg, rgba(P.titleGold, titleA))
    nvgText(vg, cx, 30, "PIXEL ART ICONS")

    local subA = math.floor(200 * math.min(1, math.max(0, (elapsed - 0.3) / 0.5)))
    nvgFontSize(vg, 12)
    nvgFillColor(vg, rgba(P.subtitleGray, subA))
    nvgText(vg, cx, 50, "8-bit Style  ·  Limited Palette  ·  Grid Aligned")
end

-- ============================================================================
-- drawFooter
-- ============================================================================
drawFooter = function()
    nvgFontFace(vg, "misans")
    nvgFontSize(vg, 10)
    nvgTextAlign(vg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    nvgFillColor(vg, rgba(P.subtitleGray, 120))
    nvgText(vg, logicalW * 0.5, logicalH - 14, "NanoVG BindCraft · LG1-03 · Pixel Art Icons")
end

-- ============================================================================
-- drawIconGrid
-- ============================================================================
drawIconGrid = function()
    local elapsed = globalTime - enterTime
    local drawFns = { drawHeartIcon, drawStarIcon, drawArrowIcon, drawKeyIcon, drawChestIcon }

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
-- drawIconCard — R3: 背景辉光 + 接触阴影
-- ============================================================================
drawIconCard = function(x, y, w, h, name, idx, drawFn)
    local r = 6

    -- 卡片外阴影
    nvgBeginPath(vg)
    nvgRoundedRect(vg, x - 2, y + 2, w + 4, h + 4, r + 2)
    nvgFillColor(vg, nvgRGBA(0, 0, 0, 45))
    nvgFill(vg)

    -- 卡片背景
    local bg = hoveredCard == idx and P.cardBgLit or P.cardBg
    nvgBeginPath(vg)
    nvgRoundedRect(vg, x, y, w, h, r)
    nvgFillColor(vg, rgba(bg))
    nvgFill(vg)

    -- 边框
    nvgBeginPath(vg)
    nvgRoundedRect(vg, x + 0.5, y + 0.5, w - 1, h - 1, r)
    nvgStrokeWidth(vg, 1.0)
    nvgStrokeColor(vg, rgba(P.cardBorder, 120))
    nvgStroke(vg)

    -- 图标区域
    local iconAreaY = y + 12
    local iconAreaH = h - 48
    local bgR = math.min(w - 16, iconAreaH) * 0.48
    local bgCx = x + w * 0.5
    local bgCy = iconAreaY + iconAreaH * 0.5

    -- R3: 背景辉光 — 用图标主题色的淡光晕
    local accentC = cardAccents[idx]
    nvgBeginPath(vg)
    nvgCircle(vg, bgCx, bgCy, bgR * 1.15)
    nvgFillPaint(vg, nvgRadialGradient(vg, bgCx, bgCy,
        bgR * 0.3, bgR * 1.15,
        nvgRGBA(accentC[1], accentC[2], accentC[3], 25),
        nvgRGBA(accentC[1], accentC[2], accentC[3], 0)))
    nvgFill(vg)

    -- 背景圆
    nvgBeginPath(vg)
    nvgCircle(vg, bgCx, bgCy, bgR)
    nvgFillColor(vg, nvgRGBA(0, 0, 0, 35))
    nvgFill(vg)

    -- 图标
    if drawFn then
        nvgSave(vg)
        nvgIntersectScissor(vg, x + 4, iconAreaY, w - 8, iconAreaH)
        drawFn(bgCx, bgCy, bgR, idx)
        nvgRestore(vg)
    end

    -- 底部色带
    nvgBeginPath(vg)
    nvgRoundedRect(vg, x + 4, y + h - 8, w - 8, 3, 1.5)
    nvgFillColor(vg, nvgRGBA(accentC[1], accentC[2], accentC[3], 160))
    nvgFill(vg)

    -- 名称
    nvgFontFace(vg, "misans")
    nvgFontSize(vg, 11)
    nvgTextAlign(vg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    nvgFillColor(vg, rgba(P.labelWhite, 200))
    nvgText(vg, x + w * 0.5, y + h - 22, name)
end

-- ============================================================================
-- 像素图标数据 — R3 在 R2 基础上加入 dithering 纹理
-- ============================================================================

-- ============================================================================
-- Heart — R3: 14×12 + checkerboard dithering 在中部区域
-- Palette: 1=轮廓, 2=暗红, 3=主红, 4=高光, 5=specular白粉, 6=dither中间色
-- ============================================================================
local heartGrid = {
    --  1 2 3 4 5 6 7 8 9 0 1 2 3 4
    { 0,0,1,1,1,0,0,0,1,1,1,0,0,0 },  -- 1
    { 0,1,4,4,3,1,0,1,3,3,3,1,0,0 },  -- 2
    { 1,5,4,6,3,3,1,3,3,6,3,3,1,0 },  -- 3  R3: dither 6
    { 1,4,6,3,6,3,3,3,6,3,6,2,1,0 },  -- 4  R3: checkerboard
    { 1,4,3,6,3,3,3,3,3,6,2,2,1,0 },  -- 5  R3: checkerboard
    { 1,3,6,3,3,3,3,3,6,3,2,2,1,0 },  -- 6  R3: dither
    { 0,1,3,3,6,3,3,6,3,3,2,1,0,0 },  -- 7  R3: dither
    { 0,0,1,3,3,3,3,3,3,2,1,0,0,0 },  -- 8
    { 0,0,0,1,3,3,3,3,2,1,0,0,0,0 },  -- 9
    { 0,0,0,0,1,3,3,2,1,0,0,0,0,0 },  -- 10
    { 0,0,0,0,0,1,2,1,0,0,0,0,0,0 },  -- 11
    { 0,0,0,0,0,0,1,0,0,0,0,0,0,0 },  -- 12
}
local heartPalette = {
    [1] = P.outline,
    [2] = P.heartDark,
    [3] = P.heartMain,
    [4] = P.heartLight,
    [5] = P.heartSpec,
    [6] = P.heartDither,
}

-- ============================================================================
-- Star — R3: 15×14 + 面切割内线 (用暗金在内部做装饰线)
-- Palette: 1=轮廓, 2=暗金, 3=主金, 4=高光, 5=specular, 6=面切割线
-- ============================================================================
local starGrid = {
    --  1 2 3 4 5 6 7 8 9 0 1 2 3 4 5
    { 0,0,0,0,0,0,0,1,0,0,0,0,0,0,0 },  -- 1
    { 0,0,0,0,0,0,1,3,1,0,0,0,0,0,0 },  -- 2
    { 0,0,0,0,0,1,4,3,3,1,0,0,0,0,0 },  -- 3
    { 0,0,0,0,0,1,4,6,3,1,0,0,0,0,0 },  -- 4  R3: 面切割线6
    { 1,1,1,1,1,5,4,6,3,2,1,1,1,1,1 },  -- 5  横臂 + 切割线
    { 0,1,5,4,3,3,6,3,6,3,3,2,2,1,0 },  -- 6  R3: 内部切割
    { 0,0,1,4,3,6,3,3,3,6,3,2,1,0,0 },  -- 7  R3: 内部切割
    { 0,0,0,1,4,3,6,3,6,3,2,1,0,0,0 },  -- 8  R3: 面切割
    { 0,0,0,1,4,3,3,6,3,3,2,1,0,0,0 },  -- 9  R3: 中心线
    { 0,0,1,4,3,3,1,1,1,3,3,2,1,0,0 },  -- 10
    { 0,1,4,3,3,1,0,0,0,1,3,2,2,1,0 },  -- 11
    { 1,4,3,2,1,0,0,0,0,0,1,2,2,3,1 },  -- 12 下角
    { 1,3,2,1,0,0,0,0,0,0,0,1,2,3,1 },  -- 13
    { 1,1,1,0,0,0,0,0,0,0,0,0,1,1,1 },  -- 14
}
local starPalette = {
    [1] = P.outline,
    [2] = P.starDark,
    [3] = P.starMain,
    [4] = P.starLight,
    [5] = P.starSpec,
    [6] = P.starDeep,   -- R3: 面切割用深金色
}

-- ============================================================================
-- Arrow — R2 保持不变，R3仅增强动画
-- Palette: 1=轮廓, 2=木杆暗, 3=木杆, 4=箭头银, 5=尾羽红,
--          6=木杆亮, 7=箭头高光, 8=尾羽亮
-- ============================================================================
local arrowGrid = {
    --  1 2 3 4 5 6 7 8 9 0 1 2 3 4 5
    { 0,0,0,0,0,0,0,0,0,0,0,1,1,1,1 },  -- 1  箭尖
    { 0,0,0,0,0,0,0,0,0,0,1,7,4,4,1 },  -- 2
    { 0,0,0,0,0,0,0,0,0,1,7,4,1,1,0 },  -- 3
    { 0,0,0,0,0,0,0,0,1,4,4,1,0,0,0 },  -- 4
    { 0,0,0,0,0,0,0,1,6,3,1,0,0,0,0 },  -- 5  杆身
    { 0,0,0,0,0,0,1,6,3,1,0,0,0,0,0 },  -- 6
    { 0,0,0,0,0,1,6,3,2,1,0,0,0,0,0 },  -- 7
    { 0,0,0,0,1,6,3,2,1,0,0,0,0,0,0 },  -- 8
    { 0,0,0,1,6,3,2,1,0,0,0,0,0,0,0 },  -- 9
    { 0,0,1,6,3,2,1,0,0,0,0,0,0,0,0 },  -- 10
    { 0,1,6,3,2,1,0,0,0,0,0,0,0,0,0 },  -- 11
    { 1,8,5,2,1,0,0,0,0,0,0,0,0,0,0 },  -- 12 尾羽
    { 1,5,5,1,0,0,0,0,0,0,0,0,0,0,0 },  -- 13
    { 0,1,5,1,1,0,0,0,0,0,0,0,0,0,0 },  -- 14
    { 0,0,1,1,0,0,0,0,0,0,0,0,0,0,0 },  -- 15
}
local arrowPalette = {
    [1] = P.outline,
    [2] = P.arrowShaftD,
    [3] = P.arrowShaft,
    [4] = P.arrowHead,
    [5] = P.arrowFletch,
    [6] = P.arrowShaftL,
    [7] = P.arrowHeadL,
    [8] = P.arrowFletchL,
}

-- ============================================================================
-- Key — R3: 14×16 + 环头装饰刻痕
-- Palette: 1=轮廓, 2=暗金, 3=主金, 4=高光, 5=specular, 6=装饰刻痕
-- ============================================================================
local keyGrid = {
    --  1 2 3 4 5 6 7 8 9 0 1 2 3 4
    { 0,0,0,0,1,1,1,1,1,1,0,0,0,0 },  -- 1  环头
    { 0,0,0,1,4,4,3,3,3,3,1,0,0,0 },  -- 2
    { 0,0,1,5,4,6,3,3,6,3,3,1,0,0 },  -- 3  R3: 环装饰6
    { 0,0,1,4,6,3,1,1,3,6,3,1,0,0 },  -- 4  R3: 中空+装饰
    { 0,0,1,4,3,1,0,0,1,3,2,1,0,0 },  -- 5
    { 0,0,1,4,6,3,1,1,3,6,2,1,0,0 },  -- 6  R3: 装饰
    { 0,0,1,4,3,6,3,3,6,3,2,1,0,0 },  -- 7  R3: 装饰
    { 0,0,0,1,4,3,3,3,3,2,1,0,0,0 },  -- 8
    { 0,0,0,0,1,1,4,3,1,1,0,0,0,0 },  -- 9  杆身开始
    { 0,0,0,0,0,1,4,3,1,0,0,0,0,0 },  -- 10
    { 0,0,0,0,0,1,4,3,1,0,0,0,0,0 },  -- 11
    { 0,0,0,0,0,1,4,3,1,1,1,0,0,0 },  -- 12 齿1
    { 0,0,0,0,0,1,3,3,2,2,1,0,0,0 },  -- 13
    { 0,0,0,0,0,1,4,3,1,1,0,0,0,0 },  -- 14
    { 0,0,0,0,0,1,3,2,1,1,1,0,0,0 },  -- 15 齿2
    { 0,0,0,0,0,0,1,1,2,2,1,0,0,0 },  -- 16
}
local keyPalette = {
    [1] = P.outline,
    [2] = P.keyDark,
    [3] = P.keyMain,
    [4] = P.keyLight,
    [5] = P.keySpec,
    [6] = P.keyDecor,
}

-- ============================================================================
-- Chest — R2 数据保持，R3仅增强动画和阴影
-- Palette: 1=轮廓, 2=木暗, 3=木材, 4=木亮, 5=金属暗, 6=金属, 7=高亮木, 8=金属高亮
-- ============================================================================
local chestGrid = {
    --  1 2 3 4 5 6 7 8 9 0 1 2 3 4 5 6
    { 0,0,0,1,1,1,1,1,1,1,1,1,1,1,0,0 },  -- 1  盖顶弧
    { 0,0,1,7,4,4,3,3,3,3,3,3,4,7,1,0 },  -- 2
    { 0,1,7,4,3,3,3,3,3,3,3,3,3,4,7,1 },  -- 3
    { 0,1,4,3,3,5,5,6,6,5,5,3,3,3,2,1 },  -- 4  金属带
    { 0,1,3,2,3,5,8,6,6,8,5,3,2,3,2,1 },  -- 5  dithering木纹
    { 1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1 },  -- 6  分界线
    { 1,4,3,3,6,3,5,6,6,5,3,6,3,3,3,1 },  -- 7  箱身+铆钉(6)
    { 1,3,3,3,3,3,5,8,8,5,3,3,3,3,2,1 },  -- 8  锁孔高光
    { 1,3,2,3,3,3,5,6,6,5,3,3,3,2,2,1 },  -- 9  dithering
    { 1,3,3,2,3,3,5,5,5,5,3,3,2,3,2,1 },  -- 10
    { 1,2,2,3,2,6,2,2,2,2,6,2,3,2,2,1 },  -- 11 底部金属+铆钉
    { 1,2,2,2,2,2,2,2,2,2,2,2,2,2,2,1 },  -- 12
    { 0,1,1,1,1,1,1,1,1,1,1,1,1,1,1,0 },  -- 13
    { 0,0,0,1,1,1,1,1,1,1,1,1,1,0,0,0 },  -- 14 底座
}
local chestPalette = {
    [1] = P.outline,
    [2] = P.chestWoodD,
    [3] = P.chestWood,
    [4] = P.chestWoodL,
    [5] = P.chestMetalD,
    [6] = P.chestLock,
    [7] = P.chestWoodHL,
    [8] = P.chestMetalL,
}

-- ============================================================================
-- 辅助：计算像素图标的 origin 和 pixelSize
-- ============================================================================
local function calcIconLayout(grid, bgR)
    local gridH = #grid
    local gridW = 0
    for _, row in ipairs(grid) do
        if #row > gridW then gridW = #row end
    end
    local maxDim = math.max(gridW, gridH)
    local ps = math.floor(bgR * 1.7 / maxDim)
    if ps < 1 then ps = 1 end
    return gridW, gridH, ps
end

-- ============================================================================
-- drawHeartIcon — R3: idle浮动 + dithering + 阶梯AA + 接触阴影
-- ============================================================================
drawHeartIcon = function(cx, cy, bgR, idx)
    local gridW, gridH, ps = calcIconLayout(heartGrid, bgR)
    local totalW = gridW * ps
    local totalH = gridH * ps
    local floatY = getIdleFloat(idx or 1, ps)
    local ox = cx - totalW * 0.5
    local oy = cy - totalH * 0.5 + floatY

    -- 像素投影（不随浮动，固定在底部）
    local shadowOy = cy - totalH * 0.5
    drawPixelShadow(heartGrid, ox, shadowOy, ps, 2, 2)

    -- R3: 接触阴影 — 底部 1px 高的暗色条（不随浮动，固定底部再下移1ps）
    local contactY = shadowOy + gridH * ps + ps
    for col = 1, gridW do
        if heartGrid[gridH] and heartGrid[gridH][col] and heartGrid[gridH][col] > 0 then
            nvgBeginPath(vg)
            nvgRect(vg, ox + (col - 1) * ps, contactY, ps, math.max(1, math.floor(ps * 0.5)))
            nvgFillColor(vg, nvgRGBA(0, 0, 0, 40))
            nvgFill(vg)
        end
    end

    -- 主体
    drawPixelGrid(heartGrid, heartPalette, ox, oy, ps)

    -- R3: 阶梯 AA
    drawStaircaseAA(heartGrid, heartPalette, ox, oy, ps, P.heartDark, 55)

    -- 像素风闪烁 — 左上 specular 点在两个位置交替闪
    local frame = math.floor(globalTime * 4) % 2
    local spX = frame == 0 and 3 or 4
    local spY = frame == 0 and 2 or 3
    nvgBeginPath(vg)
    nvgRect(vg, ox + (spX - 1) * ps, oy + (spY - 1) * ps, ps, ps)
    nvgFillColor(vg, nvgRGBA(255, 235, 235, 220))
    nvgFill(vg)

    -- R4: 心跳脉搏 — 轮廓处 2-3 个像素周期性亮起（模拟心跳节奏）
    local beatFrame = math.floor(globalTime * 1.5) % 4  -- ~1.5Hz 心跳节奏
    if beatFrame == 0 then
        -- 心跳亮：左右两侧轮廓各亮 1 个像素
        local beatPixels = { {1, 5}, {13, 5}, {1, 6}, {13, 7} }
        for _, bp in ipairs(beatPixels) do
            if heartGrid[bp[2]] and heartGrid[bp[2]][bp[1]] and heartGrid[bp[2]][bp[1]] == 1 then
                nvgBeginPath(vg)
                nvgRect(vg, ox + (bp[1] - 1) * ps, oy + (bp[2] - 1) * ps, ps, ps)
                nvgFillColor(vg, nvgRGBA(255, 120, 120, 140))
                nvgFill(vg)
            end
        end
    elseif beatFrame == 1 then
        -- 心跳余韵：底部尖端亮
        local tipPixels = { {6, 11}, {7, 12} }
        for _, bp in ipairs(tipPixels) do
            if heartGrid[bp[2]] and heartGrid[bp[2]][bp[1]] and heartGrid[bp[2]][bp[1]] == 1 then
                nvgBeginPath(vg)
                nvgRect(vg, ox + (bp[1] - 1) * ps, oy + (bp[2] - 1) * ps, ps, ps)
                nvgFillColor(vg, nvgRGBA(255, 100, 100, 100))
                nvgFill(vg)
            end
        end
    end
end

-- ============================================================================
-- drawStarIcon — R3: idle浮动 + 面切割 + 阶梯AA
-- ============================================================================
drawStarIcon = function(cx, cy, bgR, idx)
    local gridW, gridH, ps = calcIconLayout(starGrid, bgR)
    local totalW = gridW * ps
    local totalH = gridH * ps
    local floatY = getIdleFloat(idx or 2, ps)
    local ox = cx - totalW * 0.5
    local oy = cy - totalH * 0.5 + floatY

    local shadowOy = cy - totalH * 0.5
    drawPixelShadow(starGrid, ox, shadowOy, ps, 2, 2)

    -- R3: 接触阴影
    local contactY = shadowOy + gridH * ps + ps
    for col = 1, gridW do
        if starGrid[gridH] and starGrid[gridH][col] and starGrid[gridH][col] > 0 then
            nvgBeginPath(vg)
            nvgRect(vg, ox + (col - 1) * ps, contactY, ps, math.max(1, math.floor(ps * 0.5)))
            nvgFillColor(vg, nvgRGBA(0, 0, 0, 40))
            nvgFill(vg)
        end
    end

    drawPixelGrid(starGrid, starPalette, ox, oy, ps)
    drawStaircaseAA(starGrid, starPalette, ox, oy, ps, P.starDark, 50)

    -- 像素风四角星闪光
    local frame = math.floor(globalTime * 3) % 4
    local sparkPositions = {
        { 8, 1 },   -- 正上
        { 15, 5 },  -- 右臂尖
        { 1, 5 },   -- 左臂尖
        { 8, 5 },   -- 中心
    }
    local sp = sparkPositions[frame + 1]
    if sp then
        nvgBeginPath(vg)
        nvgRect(vg, ox + (sp[1] - 1) * ps, oy + (sp[2] - 1) * ps, ps, ps)
        nvgFillColor(vg, nvgRGBA(255, 255, 220, 200))
        nvgFill(vg)
    end
end

-- ============================================================================
-- drawArrowIcon — R3: idle浮动 + 阶梯AA + 增强残影
-- ============================================================================
drawArrowIcon = function(cx, cy, bgR, idx)
    local gridW, gridH, ps = calcIconLayout(arrowGrid, bgR)
    local totalW = gridW * ps
    local totalH = gridH * ps
    local floatY = getIdleFloat(idx or 3, ps)
    local ox = cx - totalW * 0.5
    local oy = cy - totalH * 0.5 + floatY

    local shadowOy = cy - totalH * 0.5
    drawPixelShadow(arrowGrid, ox, shadowOy, ps, 2, 2)

    -- R3: 接触阴影
    local contactY = shadowOy + gridH * ps + ps
    for col = 1, gridW do
        if arrowGrid[gridH] and arrowGrid[gridH][col] and arrowGrid[gridH][col] > 0 then
            nvgBeginPath(vg)
            nvgRect(vg, ox + (col - 1) * ps, contactY, ps, math.max(1, math.floor(ps * 0.5)))
            nvgFillColor(vg, nvgRGBA(0, 0, 0, 40))
            nvgFill(vg)
        end
    end

    drawPixelGrid(arrowGrid, arrowPalette, ox, oy, ps)
    drawStaircaseAA(arrowGrid, arrowPalette, ox, oy, ps, P.arrowHeadD, 45)

    -- R3: 增强飞行残影 — 箭尖方向多个消散像素 + 速度线
    local frame = math.floor(globalTime * 5) % 4
    -- 箭尖右上方的消散像素（更多层次）
    local trails = {
        { { 15, 0, 140 }, { 14, 0, 80 } },              -- frame 0: 两个
        { { 15, 0, 100 } },                               -- frame 1: 一个
        { { 14, 0, 60 }, { 13, 1, 40 } },                -- frame 2: 淡
        {},                                                -- frame 3: 无（间隔）
    }
    local t = trails[frame + 1]
    for _, pos in ipairs(t) do
        nvgBeginPath(vg)
        nvgRect(vg, ox + (pos[1] - 1) * ps, oy + (pos[2] - 1) * ps, ps, ps)
        nvgFillColor(vg, nvgRGBA(195, 205, 218, pos[3]))
        nvgFill(vg)
    end

    -- R3: 速度线 — 杆身方向 2 条短线（像素风，1px宽）
    local speedFrame = math.floor(globalTime * 6) % 3
    if speedFrame < 2 then
        local lineCol = speedFrame == 0 and 5 or 8
        local lineRow = speedFrame == 0 and 6 or 9
        -- 画3个像素的短速度线
        for k = 0, 2 do
            local lc = lineCol - k - 2
            local lr = lineRow + k + 2
            if lc >= 1 and lr >= 1 and lr <= 15 then
                nvgBeginPath(vg)
                nvgRect(vg, ox + (lc - 1) * ps, oy + (lr - 1) * ps, ps, ps)
                nvgFillColor(vg, nvgRGBA(195, 205, 218, 50 - k * 15))
                nvgFill(vg)
            end
        end
    end
end

-- ============================================================================
-- drawKeyIcon — R3: idle浮动 + 环装饰 + 阶梯AA + 摆动
-- ============================================================================
drawKeyIcon = function(cx, cy, bgR, idx)
    local gridW, gridH, ps = calcIconLayout(keyGrid, bgR)
    local totalW = gridW * ps
    local totalH = gridH * ps
    local floatY = getIdleFloat(idx or 4, ps)
    local ox = cx - totalW * 0.5
    local oy = cy - totalH * 0.5 + floatY

    local shadowOy = cy - totalH * 0.5
    drawPixelShadow(keyGrid, ox, shadowOy, ps, 2, 2)

    -- R3: 接触阴影
    local contactY = shadowOy + gridH * ps + ps
    for col = 1, gridW do
        if keyGrid[gridH] and keyGrid[gridH][col] and keyGrid[gridH][col] > 0 then
            nvgBeginPath(vg)
            nvgRect(vg, ox + (col - 1) * ps, contactY, ps, math.max(1, math.floor(ps * 0.5)))
            nvgFillColor(vg, nvgRGBA(0, 0, 0, 40))
            nvgFill(vg)
        end
    end

    drawPixelGrid(keyGrid, keyPalette, ox, oy, ps)
    drawStaircaseAA(keyGrid, keyPalette, ox, oy, ps, P.keyDark, 50)

    -- 环头高光闪烁 + R3: 增加第三帧位置
    local frame = math.floor(globalTime * 2.5) % 3
    local hlPositions = {
        { 4, 3 },   -- 左上
        { 10, 3 },  -- 右上（R3: 新增对称位置）
        { 5, 2 },   -- 顶部
    }
    local hlPos = hlPositions[frame + 1]
    nvgBeginPath(vg)
    nvgRect(vg, ox + (hlPos[1] - 1) * ps, oy + (hlPos[2] - 1) * ps, ps, ps)
    nvgFillColor(vg, nvgRGBA(255, 248, 195, 210))
    nvgFill(vg)
end

-- ============================================================================
-- drawChestIcon — R3: idle浮动 + 阶梯AA + 增强宝光
-- ============================================================================
drawChestIcon = function(cx, cy, bgR, idx)
    local gridW, gridH, ps = calcIconLayout(chestGrid, bgR)
    local totalW = gridW * ps
    local totalH = gridH * ps
    local floatY = getIdleFloat(idx or 5, ps)
    local ox = cx - totalW * 0.5
    local oy = cy - totalH * 0.5 + floatY

    local shadowOy = cy - totalH * 0.5
    drawPixelShadow(chestGrid, ox, shadowOy, ps, 2, 2)

    -- R3: 接触阴影
    local contactY = shadowOy + gridH * ps + ps
    for col = 1, gridW do
        if chestGrid[gridH] and chestGrid[gridH][col] and chestGrid[gridH][col] > 0 then
            nvgBeginPath(vg)
            nvgRect(vg, ox + (col - 1) * ps, contactY, ps, math.max(1, math.floor(ps * 0.5)))
            nvgFillColor(vg, nvgRGBA(0, 0, 0, 40))
            nvgFill(vg)
        end
    end

    drawPixelGrid(chestGrid, chestPalette, ox, oy, ps)
    drawStaircaseAA(chestGrid, chestPalette, ox, oy, ps, P.chestWoodD, 45)

    -- 宝箱缝隙发光 — 分界线处逐像素闪亮（3帧轮转）+ R3: 更柔和的辉光
    local frame = math.floor(globalTime * 4) % 3
    for col = 2, 15 do
        if (col + frame) % 3 == 0 then
            nvgBeginPath(vg)
            nvgRect(vg, ox + (col - 1) * ps, oy + 5 * ps, ps, ps * 0.5)
            nvgFillColor(vg, nvgRGBA(255, 225, 88, 150))
            nvgFill(vg)
        end
        -- R3: 非亮起的缝隙也有微弱底光
        if (col + frame) % 3 == 1 then
            nvgBeginPath(vg)
            nvgRect(vg, ox + (col - 1) * ps, oy + 5 * ps, ps, ps * 0.5)
            nvgFillColor(vg, nvgRGBA(255, 225, 88, 45))
            nvgFill(vg)
        end
    end

    -- 锁头核心亮点 + R3: 2帧轮转，更丰富
    local lockFrame = math.floor(globalTime * 3) % 3
    if lockFrame == 0 then
        -- 大亮点
        nvgBeginPath(vg)
        nvgRect(vg, ox + 7 * ps, oy + 7 * ps, ps, ps)
        nvgFillColor(vg, nvgRGBA(255, 245, 148, 220))
        nvgFill(vg)
    elseif lockFrame == 1 then
        -- 小亮点偏移
        nvgBeginPath(vg)
        nvgRect(vg, ox + 8 * ps, oy + 7 * ps, ps, ps)
        nvgFillColor(vg, nvgRGBA(255, 245, 148, 150))
        nvgFill(vg)
    end
    -- lockFrame == 2 无亮点（呼吸感）
end
