-- ============================================================================
-- NanoVG BindCraft — L3-01: 休闲游戏主界面 (R6)
-- 风格: 扁平卡通 / Flat & Cartoon — 糖果色休闲游戏
-- 纯 NanoVG 绘制，无 UI 库依赖
-- 模块化版本 — 由 portfolio 系统加载
-- ============================================================================

local M = {}

M.id = "L3_01"
M.title = "Candy Pop!"
M.description = "休闲游戏主界面"
M.level = "L3"
M.revision = "R6"

-- ============================================================================
-- Module-level aliases (synced from Shared in Update)
-- ============================================================================
local vg, logicalW, logicalH, dpr, globalTime, fontNormal
local physW, physH

-- ============================================================================
-- Candy Color Palette
-- ============================================================================
local C = {
    bgTop        = { 60, 170, 255 },
    bgMid        = { 140, 160, 255 },
    bgBottom     = { 255, 130, 180 },
    pink         = { 255, 70, 130 },
    orange       = { 255, 140, 30 },
    yellow       = { 255, 215, 30 },
    green        = { 70, 210, 90 },
    purple       = { 170, 90, 255 },
    blue         = { 50, 155, 255 },
    red          = { 255, 60, 70 },
    white        = { 255, 255, 255 },
    outline      = { 40, 18, 55 },
    shadow       = { 30, 10, 45 },
    playBtn      = { 255, 65, 85 },
    playBtnDark  = { 180, 30, 50 },
    shopBtn      = { 45, 180, 255 },
    shopBtnDark  = { 20, 120, 190 },
    settBtn      = { 165, 85, 255 },
    settBtnDark  = { 105, 45, 190 },
    leaderBtn    = { 255, 200, 20 },
    leaderBtnDark= { 190, 140, 5 },
    titleTop     = { 255, 245, 90 },
    titleMid     = { 255, 200, 55 },
    titleBottom  = { 255, 140, 45 },
    grassTop     = { 95, 215, 55 },
    grassBottom  = { 50, 160, 30 },
    grassOutline = { 28, 100, 18 },
    grassDark    = { 40, 150, 28 },
    ribbon       = { 220, 50, 80 },
    ribbonLight  = { 255, 100, 120 },
    ribbonDark   = { 160, 30, 55 },
}

local colorMap = { C.pink, C.orange, C.yellow, C.green, C.purple, C.blue }

-- ============================================================================
-- Button State
-- ============================================================================
local buttons = {}
local hoveredBtn = nil
local pressedBtn = nil

local function makeButton(id, label, x, y, w, h, col, colDark)
    return {
        id = id, label = label,
        x = x, y = y, w = w, h = h,
        col = col, colDark = colDark,
        cornerR = h / 2,
        scaleT = 1.0, pressT = 0, bounceT = 0,
    }
end

-- ============================================================================
-- Decorations Data
-- ============================================================================
local bubbles = {}
local stars = {}
local candies = {}
local flowers = {}

local function initDecorations()
    math.randomseed(42)
    for i = 1, 22 do
        bubbles[i] = {
            x = math.random() * 1.2 - 0.1,
            y = math.random() * 1.2 - 0.1,
            r = math.random() * 22 + 14,
            speed = math.random() * 0.25 + 0.08,
            phase = math.random() * 6.28,
            color = math.random(1, 6),
        }
    end
    for i = 1, 18 do
        stars[i] = {
            x = math.random() * 1.0,
            y = math.random() * 0.65,
            size = math.random() * 12 + 7,
            phase = math.random() * 6.28,
            rotSpeed = (math.random() - 0.5) * 2,
        }
    end
    for i = 1, 16 do
        candies[i] = {
            x = math.random() * 1.0,
            y = math.random() * 0.60 + 0.10,
            size = math.random() * 20 + 16,
            shape = math.random(1, 4),
            color = math.random(1, 6),
            phase = math.random() * 6.28,
            rotSpeed = (math.random() - 0.5) * 1.2,
        }
    end
    for i = 1, 12 do
        flowers[i] = {
            x = math.random() * 1.0,
            size = math.random() * 7 + 5,
            color = math.random(1, 6),
            petals = math.random(4, 6),
            phase = math.random() * 6.28,
        }
    end
end

-- ============================================================================
-- Button Layout
-- ============================================================================
local function initButtons()
    buttons = {}
    local cx = logicalW / 2
    local baseY = logicalH * 0.52

    local playW = math.min(300, logicalW * 0.58)
    local playH = 78
    buttons[1] = makeButton("play", "PLAY!",
        cx - playW / 2, baseY, playW, playH,
        C.playBtn, C.playBtnDark)

    local smallW = math.min(150, logicalW * 0.29)
    local smallH = 52
    local gap = 14
    local totalW = smallW * 3 + gap * 2
    local startX = cx - totalW / 2
    local rowY = baseY + playH + 20

    buttons[2] = makeButton("shop", "Shop",
        startX, rowY, smallW, smallH, C.shopBtn, C.shopBtnDark)
    buttons[3] = makeButton("settings", "Settings",
        startX + smallW + gap, rowY, smallW, smallH, C.settBtn, C.settBtnDark)
    buttons[4] = makeButton("leader", "Rank",
        startX + (smallW + gap) * 2, rowY, smallW, smallH, C.leaderBtn, C.leaderBtnDark)
end

-- ============================================================================
-- Module Interface
-- ============================================================================
local inited = false

function M.Init(shared)
    vg = shared.vg
    fontNormal = shared.fontNormal
    logicalW = shared.logicalW
    logicalH = shared.logicalH
    dpr = shared.dpr
    globalTime = shared.globalTime
    initDecorations()
    initButtons()
    inited = true
end

function M.Enter(shared)
    if not inited then M.Init(shared) end
    -- Sync on enter
    vg = shared.vg
    fontNormal = shared.fontNormal
    logicalW = shared.logicalW
    logicalH = shared.logicalH
    dpr = shared.dpr
    globalTime = shared.globalTime
    hoveredBtn = nil
    pressedBtn = nil
end

function M.Leave(shared)
    hoveredBtn = nil
    pressedBtn = nil
end

function M.OnResize(shared)
    logicalW = shared.logicalW
    logicalH = shared.logicalH
    dpr = shared.dpr
    initButtons()
end

function M.Update(shared, dt)
    vg = shared.vg
    fontNormal = shared.fontNormal
    logicalW = shared.logicalW
    logicalH = shared.logicalH
    dpr = shared.dpr
    globalTime = shared.globalTime

    local mousePos = input:GetMousePosition()
    local mx, my = mousePos.x / dpr, mousePos.y / dpr

    hoveredBtn = nil
    for _, btn in ipairs(buttons) do
        if mx >= btn.x and mx <= btn.x + btn.w and
           my >= btn.y and my <= btn.y + btn.h then
            hoveredBtn = btn.id
        end
    end

    for _, btn in ipairs(buttons) do
        local ts = 1.0
        if pressedBtn == btn.id then ts = 0.90
        elseif hoveredBtn == btn.id then ts = 1.08 end
        btn.scaleT = btn.scaleT + (ts - btn.scaleT) * math.min(1, dt * 12)
        local pt = (pressedBtn == btn.id) and 1 or 0
        btn.pressT = btn.pressT + (pt - btn.pressT) * math.min(1, dt * 14)
        btn.bounceT = math.sin(globalTime * 2.0 + btn.y * 0.01) * 2.5
    end

    for _, b in ipairs(bubbles) do
        b.y = b.y - b.speed * dt * 0.04
        if b.y < -0.15 then b.y = 1.15; b.x = math.random() * 1.2 - 0.1 end
    end
end

function M.OnMouseDown(shared, mx, my, button)
    if button ~= MOUSEB_LEFT then return end
    if hoveredBtn then pressedBtn = hoveredBtn end
end

function M.OnMouseUp(shared, mx, my, button)
    if button ~= MOUSEB_LEFT then return end
    if pressedBtn and pressedBtn == hoveredBtn then
        print("[L3-01] Clicked: " .. pressedBtn)
    end
    pressedBtn = nil
end

-- ============================================================================
-- Rendering (all draw functions are local to avoid global namespace collision)
-- ============================================================================
local drawBackground, drawGround, drawClouds, drawCartoonCloud
local drawDecorations, drawStar, drawHeart, drawDiamond, drawCandyCircle, drawLollipop
local drawTitleGlow, drawTitleBanner, drawTitle
local drawMascotGlow, drawMascot
local drawButtons, drawCandyButton
local drawCoinCounter, drawVignette, drawVersionBadge

function M.Render(shared)
    drawBackground()
    drawClouds()
    drawDecorations()
    drawTitleGlow()
    drawTitleBanner()
    drawTitle()
    drawMascotGlow()
    drawMascot()
    drawButtons()
    drawCoinCounter()
    drawVignette()
    drawVersionBadge()
end

-- ============================================================================
-- Background — 3-stop gradient
-- ============================================================================
drawBackground = function()
    nvgBeginPath(vg)
    nvgRect(vg, 0, 0, logicalW, logicalH * 0.55)
    local g1 = nvgLinearGradient(vg, 0, 0, 0, logicalH * 0.55,
        nvgRGBA(C.bgTop[1], C.bgTop[2], C.bgTop[3], 255),
        nvgRGBA(C.bgMid[1], C.bgMid[2], C.bgMid[3], 255))
    nvgFillPaint(vg, g1)
    nvgFill(vg)

    nvgBeginPath(vg)
    nvgRect(vg, 0, logicalH * 0.55, logicalW, logicalH * 0.45)
    local g2 = nvgLinearGradient(vg, 0, logicalH * 0.55, 0, logicalH,
        nvgRGBA(C.bgMid[1], C.bgMid[2], C.bgMid[3], 255),
        nvgRGBA(C.bgBottom[1], C.bgBottom[2], C.bgBottom[3], 255))
    nvgFillPaint(vg, g2)
    nvgFill(vg)

    drawGround()
end

drawGround = function()
    local gy = logicalH * 0.82
    local segs = 30

    nvgBeginPath(vg)
    nvgRect(vg, 0, gy - 30, logicalW, 35)
    local softGrad = nvgLinearGradient(vg, 0, gy - 30, 0, gy + 5,
        nvgRGBA(C.grassTop[1], C.grassTop[2], C.grassTop[3], 0),
        nvgRGBA(C.grassTop[1], C.grassTop[2], C.grassTop[3], 60))
    nvgFillPaint(vg, softGrad)
    nvgFill(vg)

    nvgBeginPath(vg)
    nvgMoveTo(vg, -10, logicalH + 5)
    nvgLineTo(vg, -10, gy + 12)
    for i = 1, segs do
        local px = (i / segs) * (logicalW + 20) - 10
        local wy = gy + 12 + math.sin(i * 0.7 + globalTime * 0.8) * 5
        nvgLineTo(vg, px, wy)
    end
    nvgLineTo(vg, logicalW + 10, logicalH + 5)
    nvgClosePath(vg)
    nvgFillColor(vg, nvgRGBA(C.grassDark[1], C.grassDark[2], C.grassDark[3], 255))
    nvgFill(vg)

    nvgBeginPath(vg)
    nvgMoveTo(vg, -10, logicalH + 5)
    nvgLineTo(vg, -10, gy)
    for i = 1, segs do
        local px = (i / segs) * (logicalW + 20) - 10
        local wy = gy + math.sin(i * 0.8 + globalTime * 1.2) * 6
                      + math.sin(i * 1.5 + globalTime * 0.7) * 4
        nvgLineTo(vg, px, wy)
    end
    nvgLineTo(vg, logicalW + 10, logicalH + 5)
    nvgClosePath(vg)
    local gGrad = nvgLinearGradient(vg, 0, gy, 0, logicalH,
        nvgRGBA(C.grassTop[1], C.grassTop[2], C.grassTop[3], 255),
        nvgRGBA(C.grassBottom[1], C.grassBottom[2], C.grassBottom[3], 255))
    nvgFillPaint(vg, gGrad)
    nvgFill(vg)

    for i = 0, 40 do
        local bx = (i / 40) * logicalW + math.sin(i * 2.3) * 12
        local by = gy + math.sin(i * 0.8 + globalTime * 1.2) * 6
                      + math.sin(i * 1.5 + globalTime * 0.7) * 4
        local bh = 12 + math.sin(i * 1.7) * 6
        local sway = math.sin(globalTime * 2 + i * 0.5) * 3
        nvgBeginPath(vg)
        nvgMoveTo(vg, bx - 3, by)
        nvgLineTo(vg, bx + sway, by - bh)
        nvgLineTo(vg, bx + 3, by)
        nvgClosePath(vg)
        nvgFillColor(vg, nvgRGBA(60, 190, 40, 200))
        nvgFill(vg)
    end

    for j = 1, 4 do
        local sy = gy + 18 + j * 20
        if sy < logicalH then
            nvgBeginPath(vg)
            nvgRect(vg, 0, sy, logicalW, 3)
            nvgFillColor(vg, nvgRGBA(C.grassDark[1], C.grassDark[2], C.grassDark[3], 50))
            nvgFill(vg)
        end
    end

    for _, f in ipairs(flowers) do
        local fx = f.x * logicalW
        local fy = gy + math.sin(f.x * 25 + globalTime * 1.2) * 6
                      + math.sin(f.x * 37 + globalTime * 0.7) * 4 - 2
        local col = colorMap[f.color]
        local sway = math.sin(globalTime * 1.5 + f.phase) * 3

        nvgBeginPath(vg)
        nvgMoveTo(vg, fx, fy)
        nvgLineTo(vg, fx + sway, fy - f.size * 2.5)
        nvgStrokeColor(vg, nvgRGBA(50, 170, 35, 200))
        nvgStrokeWidth(vg, 2)
        nvgStroke(vg)

        local fcx = fx + sway
        local fcy = fy - f.size * 2.5
        for p = 1, f.petals do
            local angle = (p / f.petals) * math.pi * 2 + globalTime * 0.3 + f.phase
            local px = fcx + math.cos(angle) * f.size
            local py = fcy + math.sin(angle) * f.size
            nvgBeginPath(vg)
            nvgCircle(vg, px, py, f.size * 0.55)
            nvgFillColor(vg, nvgRGBA(col[1], col[2], col[3], 220))
            nvgFill(vg)
        end
        nvgBeginPath(vg)
        nvgCircle(vg, fcx, fcy, f.size * 0.35)
        nvgFillColor(vg, nvgRGBA(255, 230, 80, 255))
        nvgFill(vg)
    end
end

-- ============================================================================
-- Clouds
-- ============================================================================
drawClouds = function()
    local clouds = {
        { x = 0.08, y = 0.06, scale = 1.5 },
        { x = 0.38, y = 0.12, scale = 1.1 },
        { x = 0.70, y = 0.04, scale = 1.3 },
        { x = 0.92, y = 0.14, scale = 0.8 },
    }
    for _, c in ipairs(clouds) do
        local cx = c.x * logicalW + math.sin(globalTime * 0.25 + c.x * 8) * 14
        local cy = c.y * logicalH
        drawCartoonCloud(cx, cy, c.scale)
    end
end

drawCartoonCloud = function(cx, cy, scale)
    local s = scale * 26

    nvgBeginPath(vg)
    nvgCircle(vg, cx + 4, cy + s * 0.8 + 6, s * 1.5)
    nvgCircle(vg, cx - s * 1.4 + 4, cy + s * 0.8 + 6, s * 1.1)
    nvgCircle(vg, cx + s * 1.4 + 4, cy + s * 0.8 + 6, s * 1.2)
    nvgRect(vg, cx - s * 2.8, cy + s * 0.8 + 2, s * 5.6, s * 0.6)
    nvgFillColor(vg, nvgRGBA(0, 15, 50, 22))
    nvgFill(vg)

    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy, s * 1.5)
    nvgCircle(vg, cx - s * 1.4, cy + s * 0.3, s * 1.1)
    nvgCircle(vg, cx + s * 1.4, cy + s * 0.2, s * 1.2)
    nvgCircle(vg, cx - s * 0.8, cy - s * 0.5, s * 1.1)
    nvgCircle(vg, cx + s * 0.8, cy - s * 0.4, s * 1.0)
    nvgRect(vg, cx - s * 2.8, cy + s * 0.1, s * 5.6, s * 1.0)
    local cloudGrad = nvgLinearGradient(vg,
        cx, cy - s * 1.5, cx, cy + s * 1.2,
        nvgRGBA(255, 255, 255, 252),
        nvgRGBA(218, 228, 245, 242))
    nvgFillPaint(vg, cloudGrad)
    nvgFill(vg)

    nvgBeginPath(vg)
    nvgCircle(vg, cx - s * 0.3, cy - s * 0.7, s * 0.6)
    nvgFillColor(vg, nvgRGBA(255, 255, 255, 90))
    nvgFill(vg)
end

-- ============================================================================
-- Decorations
-- ============================================================================
drawDecorations = function()
    for _, b in ipairs(bubbles) do
        local bx = b.x * logicalW
        local by = b.y * logicalH
        local pulse = 1 + math.sin(globalTime * 2 + b.phase) * 0.15
        local br = b.r * pulse
        local col = colorMap[b.color]

        nvgBeginPath(vg)
        nvgCircle(vg, bx, by, br + 4)
        nvgFillColor(vg, nvgRGBA(col[1], col[2], col[3], 25))
        nvgFill(vg)

        nvgBeginPath(vg)
        nvgCircle(vg, bx, by, br)
        local bubGrad = nvgRadialGradient(vg, bx - br * 0.3, by - br * 0.3, br * 0.1, br,
            nvgRGBA(math.min(255, col[1] + 60), math.min(255, col[2] + 60), math.min(255, col[3] + 60), 100),
            nvgRGBA(col[1], col[2], col[3], 70))
        nvgFillPaint(vg, bubGrad)
        nvgFill(vg)
        nvgStrokeColor(vg, nvgRGBA(
            math.max(0, col[1] - 20),
            math.max(0, col[2] - 20),
            math.max(0, col[3] - 20), 130))
        nvgStrokeWidth(vg, 2.5)
        nvgStroke(vg)

        nvgBeginPath(vg)
        nvgEllipse(vg, bx - br * 0.25, by - br * 0.30, br * 0.25, br * 0.15)
        nvgFillColor(vg, nvgRGBA(255, 255, 255, 160))
        nvgFill(vg)
    end

    for _, s in ipairs(stars) do
        local sx = s.x * logicalW
        local sy = s.y * logicalH
        local twinkle = 0.5 + 0.5 * math.sin(globalTime * 3 + s.phase)
        local a = math.floor(200 * twinkle + 55)
        nvgSave(vg)
        nvgTranslate(vg, sx, sy)
        nvgRotate(vg, globalTime * s.rotSpeed * 0.3)
        drawStar(s.size, a)
        nvgRestore(vg)
    end

    for _, cd in ipairs(candies) do
        local cx = cd.x * logicalW
        local cy = cd.y * logicalH
        local wobble = math.sin(globalTime * 1.5 + cd.phase) * 7
        local col = colorMap[cd.color]
        local a = math.floor(160 + 70 * math.sin(globalTime * 2 + cd.phase))

        nvgSave(vg)
        nvgTranslate(vg, cx, cy + wobble)
        nvgRotate(vg, math.sin(globalTime * cd.rotSpeed + cd.phase) * 0.35)

        if cd.shape == 1 then drawHeart(cd.size, col, a)
        elseif cd.shape == 2 then drawDiamond(cd.size, col, a)
        elseif cd.shape == 3 then drawCandyCircle(cd.size, col, a)
        else drawLollipop(cd.size, col, a)
        end
        nvgRestore(vg)
    end
end

drawStar = function(size, alpha)
    nvgBeginPath(vg)
    nvgMoveTo(vg, 0, -size)
    nvgLineTo(vg, size * 0.3, -size * 0.3)
    nvgLineTo(vg, size, 0)
    nvgLineTo(vg, size * 0.3, size * 0.3)
    nvgLineTo(vg, 0, size)
    nvgLineTo(vg, -size * 0.3, size * 0.3)
    nvgLineTo(vg, -size, 0)
    nvgLineTo(vg, -size * 0.3, -size * 0.3)
    nvgClosePath(vg)
    nvgFillColor(vg, nvgRGBA(255, 255, 180, alpha))
    nvgFill(vg)
end

drawHeart = function(size, col, alpha)
    local s = size * 0.65
    nvgBeginPath(vg)
    nvgMoveTo(vg, 0, s * 0.8)
    nvgBezierTo(vg, -s * 0.3, s * 0.3, -s, -s * 0.2, -s * 0.5, -s * 0.7)
    nvgBezierTo(vg, -s * 0.15, -s * 1.0, 0, -s * 0.5, 0, -s * 0.2)
    nvgBezierTo(vg, 0, -s * 0.5, s * 0.15, -s * 1.0, s * 0.5, -s * 0.7)
    nvgBezierTo(vg, s, -s * 0.2, s * 0.3, s * 0.3, 0, s * 0.8)
    nvgClosePath(vg)
    nvgFillColor(vg, nvgRGBA(col[1], col[2], col[3], alpha))
    nvgFill(vg)
    nvgStrokeColor(vg, nvgRGBA(
        math.max(0, col[1] - 50), math.max(0, col[2] - 50), math.max(0, col[3] - 50),
        math.floor(alpha * 0.7)))
    nvgStrokeWidth(vg, 2)
    nvgStroke(vg)
end

drawDiamond = function(size, col, alpha)
    local s = size * 0.65
    nvgBeginPath(vg)
    nvgMoveTo(vg, 0, -s)
    nvgLineTo(vg, s * 0.65, 0)
    nvgLineTo(vg, 0, s)
    nvgLineTo(vg, -s * 0.65, 0)
    nvgClosePath(vg)
    nvgFillColor(vg, nvgRGBA(col[1], col[2], col[3], alpha))
    nvgFill(vg)
    nvgStrokeColor(vg, nvgRGBA(
        math.max(0, col[1] - 50), math.max(0, col[2] - 50), math.max(0, col[3] - 50),
        math.floor(alpha * 0.7)))
    nvgStrokeWidth(vg, 2)
    nvgStroke(vg)
end

drawCandyCircle = function(size, col, alpha)
    local r = size * 0.5
    nvgBeginPath(vg)
    nvgCircle(vg, 0, 0, r)
    nvgFillColor(vg, nvgRGBA(col[1], col[2], col[3], alpha))
    nvgFill(vg)
    nvgStrokeColor(vg, nvgRGBA(
        math.max(0, col[1] - 50), math.max(0, col[2] - 50), math.max(0, col[3] - 50),
        math.floor(alpha * 0.7)))
    nvgStrokeWidth(vg, 2.5)
    nvgStroke(vg)
    for si = -1, 1 do
        nvgBeginPath(vg)
        nvgMoveTo(vg, -r * 0.6, si * r * 0.3)
        nvgLineTo(vg, r * 0.6, si * r * 0.3)
        nvgStrokeColor(vg, nvgRGBA(255, 255, 255, math.floor(alpha * 0.35)))
        nvgStrokeWidth(vg, 2)
        nvgStroke(vg)
    end
end

drawLollipop = function(size, col, alpha)
    local r = size * 0.45
    nvgBeginPath(vg)
    nvgMoveTo(vg, 0, r + 2)
    nvgLineTo(vg, 0, r + size)
    nvgStrokeColor(vg, nvgRGBA(200, 180, 150, alpha))
    nvgStrokeWidth(vg, 3)
    nvgStroke(vg)

    nvgBeginPath(vg)
    nvgCircle(vg, 0, 0, r)
    local lpGrad = nvgRadialGradient(vg, -r * 0.2, -r * 0.2, 0, r,
        nvgRGBA(math.min(255, col[1] + 40), math.min(255, col[2] + 40), math.min(255, col[3] + 40), alpha),
        nvgRGBA(col[1], col[2], col[3], alpha))
    nvgFillPaint(vg, lpGrad)
    nvgFill(vg)
    nvgStrokeColor(vg, nvgRGBA(
        math.max(0, col[1] - 40), math.max(0, col[2] - 40), math.max(0, col[3] - 40),
        math.floor(alpha * 0.8)))
    nvgStrokeWidth(vg, 2)
    nvgStroke(vg)

    nvgBeginPath(vg)
    nvgArc(vg, 0, 0, r * 0.55, 0, math.pi, NVG_CW)
    nvgStrokeColor(vg, nvgRGBA(255, 255, 255, math.floor(alpha * 0.4)))
    nvgStrokeWidth(vg, 2)
    nvgStroke(vg)
end

-- ============================================================================
-- Title Glow
-- ============================================================================
drawTitleGlow = function()
    local cx = logicalW / 2
    local titleY = logicalH * 0.155

    local glowR = 280
    local pulse = 1 + math.sin(globalTime * 1.5) * 0.08
    nvgBeginPath(vg)
    nvgCircle(vg, cx, titleY, glowR * pulse)
    local glow = nvgRadialGradient(vg, cx, titleY, 0, glowR * pulse,
        nvgRGBA(255, 255, 200, 90), nvgRGBA(255, 255, 200, 0))
    nvgFillPaint(vg, glow)
    nvgFill(vg)

    local rayCount = 16
    for i = 1, rayCount do
        local angle = (i / rayCount) * math.pi * 2 + globalTime * 0.12
        local rayLen = 190 + math.sin(globalTime * 2 + i * 1.3) * 40
        local x2 = cx + math.cos(angle) * rayLen
        local y2 = titleY + math.sin(angle) * rayLen

        nvgBeginPath(vg)
        nvgMoveTo(vg, cx, titleY)
        nvgLineTo(vg, x2, y2)
        nvgStrokeColor(vg, nvgRGBA(255, 255, 220, 60))
        nvgStrokeWidth(vg, 18 + math.sin(globalTime * 3 + i) * 6)
        nvgStroke(vg)
    end
end

-- ============================================================================
-- Title Banner Ribbon
-- ============================================================================
drawTitleBanner = function()
    local cx = logicalW / 2
    local titleY = logicalH * 0.155
    local bannerW = math.min(440, logicalW * 0.72)
    local bannerH = 75
    local tailW = 35

    nvgBeginPath(vg)
    nvgMoveTo(vg, cx - bannerW / 2 - tailW, titleY - bannerH / 2 + 10)
    nvgLineTo(vg, cx - bannerW / 2 + 12, titleY - bannerH / 2 + 10)
    nvgLineTo(vg, cx - bannerW / 2 + 12, titleY + bannerH / 2 + 10)
    nvgLineTo(vg, cx - bannerW / 2 - tailW, titleY + bannerH / 2 + 10)
    nvgLineTo(vg, cx - bannerW / 2 - tailW + 18, titleY + 10)
    nvgClosePath(vg)
    nvgFillColor(vg, nvgRGBA(C.ribbonDark[1], C.ribbonDark[2], C.ribbonDark[3], 255))
    nvgFill(vg)

    nvgBeginPath(vg)
    nvgMoveTo(vg, cx + bannerW / 2 + tailW, titleY - bannerH / 2 + 10)
    nvgLineTo(vg, cx + bannerW / 2 - 12, titleY - bannerH / 2 + 10)
    nvgLineTo(vg, cx + bannerW / 2 - 12, titleY + bannerH / 2 + 10)
    nvgLineTo(vg, cx + bannerW / 2 + tailW, titleY + bannerH / 2 + 10)
    nvgLineTo(vg, cx + bannerW / 2 + tailW - 18, titleY + 10)
    nvgClosePath(vg)
    nvgFillColor(vg, nvgRGBA(C.ribbonDark[1], C.ribbonDark[2], C.ribbonDark[3], 255))
    nvgFill(vg)

    nvgBeginPath(vg)
    nvgRoundedRect(vg, cx - bannerW / 2 + 5, titleY - bannerH / 2 + 7, bannerW, bannerH, 10)
    nvgFillColor(vg, nvgRGBA(0, 0, 0, 40))
    nvgFill(vg)

    nvgBeginPath(vg)
    nvgRoundedRect(vg, cx - bannerW / 2, titleY - bannerH / 2, bannerW, bannerH, 10)
    local ribbonGrad = nvgLinearGradient(vg,
        cx, titleY - bannerH / 2, cx, titleY + bannerH / 2,
        nvgRGBA(C.ribbonLight[1], C.ribbonLight[2], C.ribbonLight[3], 255),
        nvgRGBA(C.ribbon[1], C.ribbon[2], C.ribbon[3], 255))
    nvgFillPaint(vg, ribbonGrad)
    nvgFill(vg)

    nvgStrokeColor(vg, nvgRGBA(C.outline[1], C.outline[2], C.outline[3], 200))
    nvgStrokeWidth(vg, 3.5)
    nvgStroke(vg)

    nvgBeginPath(vg)
    nvgRoundedRect(vg, cx - bannerW / 2 + 8, titleY - bannerH / 2 + 5, bannerW - 16, bannerH * 0.3, 6)
    nvgFillColor(vg, nvgRGBA(255, 255, 255, 70))
    nvgFill(vg)

    for _, dx in ipairs({-1, 1}) do
        nvgBeginPath(vg)
        nvgCircle(vg, cx + dx * (bannerW / 2 - 22), titleY - bannerH / 2 + 12, 8)
        nvgFillColor(vg, nvgRGBA(255, 200, 210, 190))
        nvgFill(vg)
        nvgBeginPath(vg)
        nvgCircle(vg, cx + dx * (bannerW / 2 - 22), titleY - bannerH / 2 + 12, 5)
        nvgFillColor(vg, nvgRGBA(255, 240, 100, 210))
        nvgFill(vg)
    end
end

-- ============================================================================
-- Title
-- ============================================================================
drawTitle = function()
    local cx = logicalW / 2
    local titleY = logicalH * 0.155
    local titleText = "Candy Pop!"

    nvgFontFaceId(vg, fontNormal)
    nvgTextAlign(vg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    nvgFontSize(vg, 70)

    nvgFillColor(vg, nvgRGBA(C.shadow[1], C.shadow[2], C.shadow[3], 180))
    nvgText(vg, cx + 4, titleY + 7, titleText, nil)

    local outR, outG, outB = C.outline[1], C.outline[2], C.outline[3]
    local dist = 3.5
    for i = 0, 15 do
        local angle = (i / 16) * math.pi * 2
        nvgFillColor(vg, nvgRGBA(outR, outG, outB, 235))
        nvgText(vg, cx + math.cos(angle) * dist, titleY + math.sin(angle) * dist, titleText, nil)
    end

    for i = 0, 7 do
        local angle = (i / 8) * math.pi * 2
        nvgFillColor(vg, nvgRGBA(255, 255, 255, 190))
        nvgText(vg, cx + math.cos(angle) * 1.5, titleY + math.sin(angle) * 1.5, titleText, nil)
    end

    local bandH = 24
    nvgSave(vg)
    nvgIntersectScissor(vg, 0, titleY - 38, logicalW, bandH)
    nvgFillColor(vg, nvgRGBA(C.titleTop[1], C.titleTop[2], C.titleTop[3], 255))
    nvgText(vg, cx, titleY, titleText, nil)
    nvgRestore(vg)

    nvgSave(vg)
    nvgIntersectScissor(vg, 0, titleY - 38 + bandH, logicalW, bandH)
    nvgFillColor(vg, nvgRGBA(C.titleMid[1], C.titleMid[2], C.titleMid[3], 255))
    nvgText(vg, cx, titleY, titleText, nil)
    nvgRestore(vg)

    nvgSave(vg)
    nvgIntersectScissor(vg, 0, titleY - 38 + bandH * 2, logicalW, bandH + 30)
    nvgFillColor(vg, nvgRGBA(C.titleBottom[1], C.titleBottom[2], C.titleBottom[3], 255))
    nvgText(vg, cx, titleY, titleText, nil)
    nvgRestore(vg)

    local bounce = math.sin(globalTime * 2.2) * 3
    nvgFontSize(vg, 23)
    local subY = titleY + 52 + bounce
    for i = 0, 7 do
        local angle = (i / 8) * math.pi * 2
        nvgFillColor(vg, nvgRGBA(outR, outG, outB, 180))
        nvgText(vg, cx + math.cos(angle) * 1.5, subY + math.sin(angle) * 1.5, "Match, Pop & Win!", nil)
    end
    nvgFillColor(vg, nvgRGBA(255, 255, 255, 250))
    nvgText(vg, cx, subY, "Match, Pop & Win!", nil)

    local sp = {
        {-185,-32,14},{185,-28,12},{-160,38,10},{170,42,11},{-210,5,9},{210,14,9},
        {-130,-40,8},{140,-38,8},
    }
    for _, s in ipairs(sp) do
        nvgSave(vg)
        nvgTranslate(vg, cx + s[1], titleY + s[2])
        nvgRotate(vg, globalTime * 1.5 + s[1] * 0.1)
        local tw = 0.6 + 0.4 * math.sin(globalTime * 3 + s[1])
        drawStar(s[3], math.floor(240 * tw))
        nvgRestore(vg)
    end
end

-- ============================================================================
-- Mascot Glow
-- ============================================================================
drawMascotGlow = function()
    local cx = logicalW / 2
    local my = logicalH * 0.37
    local bounce = math.sin(globalTime * 2.5) * 7

    nvgBeginPath(vg)
    nvgCircle(vg, cx, my + bounce + 50, 220)
    local centerGlow = nvgRadialGradient(vg, cx, my + bounce + 50, 0, 220,
        nvgRGBA(255, 255, 230, 50), nvgRGBA(255, 255, 230, 0))
    nvgFillPaint(vg, centerGlow)
    nvgFill(vg)
end

-- ============================================================================
-- Mascot
-- ============================================================================
drawMascot = function()
    local cx = logicalW / 2
    local my = logicalH * 0.37
    local bounce = math.sin(globalTime * 2.5) * 7
    my = my + bounce
    local bodyR = 70

    nvgBeginPath(vg)
    nvgEllipse(vg, cx, my + bodyR + 20, bodyR * 0.85, 12)
    nvgFillColor(vg, nvgRGBA(0, 0, 0, 32))
    nvgFill(vg)

    local legSpread = 24
    local legY = my + bodyR - 8
    for _, lx in ipairs({cx - legSpread, cx + legSpread}) do
        nvgBeginPath(vg)
        nvgEllipse(vg, lx, legY + 18, 14, 20)
        nvgFillColor(vg, nvgRGBA(240, 170, 50, 255))
        nvgFill(vg)
        nvgStrokeColor(vg, nvgRGBA(C.outline[1], C.outline[2], C.outline[3], 190))
        nvgStrokeWidth(vg, 3)
        nvgStroke(vg)
        nvgBeginPath(vg)
        nvgRoundedRect(vg, lx - 15, legY + 30, 30, 12, 6)
        nvgFillColor(vg, nvgRGBA(C.outline[1], C.outline[2], C.outline[3], 210))
        nvgFill(vg)
        nvgBeginPath(vg)
        nvgRoundedRect(vg, lx - 10, legY + 32, 15, 4, 2)
        nvgFillColor(vg, nvgRGBA(100, 80, 120, 180))
        nvgFill(vg)
    end

    local armWave = math.sin(globalTime * 3) * 15

    local lArmX = cx - bodyR - 12
    local lArmY = my + 8 + armWave
    nvgBeginPath(vg)
    nvgEllipse(vg, cx - bodyR + 2, (my + 8 + lArmY) / 2, 14, 10)
    nvgFillColor(vg, nvgRGBA(252, 200, 65, 255))
    nvgFill(vg)
    nvgBeginPath(vg)
    nvgCircle(vg, lArmX, lArmY, 16)
    nvgFillColor(vg, nvgRGBA(255, 190, 60, 255))
    nvgFill(vg)
    nvgStrokeColor(vg, nvgRGBA(C.outline[1], C.outline[2], C.outline[3], 190))
    nvgStrokeWidth(vg, 3)
    nvgStroke(vg)

    local rArmX = cx + bodyR + 12
    local rArmY = my + 8 - armWave
    nvgBeginPath(vg)
    nvgEllipse(vg, cx + bodyR - 2, (my + 8 + rArmY) / 2, 14, 10)
    nvgFillColor(vg, nvgRGBA(252, 200, 65, 255))
    nvgFill(vg)
    nvgBeginPath(vg)
    nvgCircle(vg, rArmX, rArmY, 16)
    nvgFillColor(vg, nvgRGBA(255, 190, 60, 255))
    nvgFill(vg)
    nvgStrokeColor(vg, nvgRGBA(C.outline[1], C.outline[2], C.outline[3], 190))
    nvgStrokeWidth(vg, 3)
    nvgStroke(vg)

    nvgBeginPath(vg)
    nvgCircle(vg, cx, my, bodyR)
    local bodyGrad = nvgLinearGradient(vg, cx, my - bodyR, cx, my + bodyR,
        nvgRGBA(255, 220, 95, 255), nvgRGBA(255, 170, 40, 255))
    nvgFillPaint(vg, bodyGrad)
    nvgFill(vg)
    nvgStrokeColor(vg, nvgRGBA(C.outline[1], C.outline[2], C.outline[3], 220))
    nvgStrokeWidth(vg, 4)
    nvgStroke(vg)

    nvgBeginPath(vg)
    nvgEllipse(vg, cx - 22, my - 28, 20, 14)
    nvgFillColor(vg, nvgRGBA(255, 255, 255, 70))
    nvgFill(vg)

    for _, bx in ipairs({cx - 40, cx + 40}) do
        nvgBeginPath(vg)
        nvgEllipse(vg, bx, my + 16, 16, 10)
        nvgFillColor(vg, nvgRGBA(255, 100, 100, 100))
        nvgFill(vg)
    end

    local eyeY = my - 8
    local blink = math.abs(math.sin(globalTime * 0.7)) > 0.05
    for _, ex in ipairs({cx - 24, cx + 24}) do
        if blink then
            nvgBeginPath(vg)
            nvgCircle(vg, ex, eyeY, 13)
            nvgFillColor(vg, nvgRGBA(255, 255, 255, 255))
            nvgFill(vg)
            nvgStrokeColor(vg, nvgRGBA(C.outline[1], C.outline[2], C.outline[3], 120))
            nvgStrokeWidth(vg, 1.5)
            nvgStroke(vg)

            nvgBeginPath(vg)
            nvgCircle(vg, ex, eyeY, 8)
            nvgFillColor(vg, nvgRGBA(C.outline[1], C.outline[2], C.outline[3], 255))
            nvgFill(vg)

            nvgBeginPath(vg)
            nvgCircle(vg, ex + 3, eyeY - 3.5, 4)
            nvgFillColor(vg, nvgRGBA(255, 255, 255, 240))
            nvgFill(vg)

            nvgBeginPath(vg)
            nvgCircle(vg, ex - 2, eyeY + 2, 2)
            nvgFillColor(vg, nvgRGBA(255, 255, 255, 150))
            nvgFill(vg)
        else
            nvgBeginPath(vg)
            nvgMoveTo(vg, ex - 10, eyeY)
            nvgLineTo(vg, ex + 10, eyeY)
            nvgStrokeColor(vg, nvgRGBA(C.outline[1], C.outline[2], C.outline[3], 255))
            nvgStrokeWidth(vg, 3)
            nvgStroke(vg)
        end
    end

    nvgBeginPath(vg)
    nvgArc(vg, cx, my + 8, 20, 0.15, math.pi - 0.15, NVG_CW)
    nvgStrokeColor(vg, nvgRGBA(C.outline[1], C.outline[2], C.outline[3], 235))
    nvgStrokeWidth(vg, 3)
    nvgStroke(vg)

    local hatY = my - bodyR - 5
    local crownW = 30
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx - crownW, hatY + 20)
    nvgLineTo(vg, cx - crownW + 6, hatY - 10)
    nvgLineTo(vg, cx - 8, hatY + 6)
    nvgLineTo(vg, cx, hatY - 14)
    nvgLineTo(vg, cx + 8, hatY + 6)
    nvgLineTo(vg, cx + crownW - 6, hatY - 10)
    nvgLineTo(vg, cx + crownW, hatY + 20)
    nvgClosePath(vg)
    local crownGrad = nvgLinearGradient(vg, cx, hatY - 14, cx, hatY + 20,
        nvgRGBA(255, 235, 80, 255), nvgRGBA(255, 200, 30, 255))
    nvgFillPaint(vg, crownGrad)
    nvgFill(vg)
    nvgStrokeColor(vg, nvgRGBA(C.outline[1], C.outline[2], C.outline[3], 200))
    nvgStrokeWidth(vg, 3)
    nvgStroke(vg)

    nvgBeginPath(vg)
    nvgCircle(vg, cx - 17, hatY, 5)
    nvgFillColor(vg, nvgRGBA(255, 60, 80, 255))
    nvgFill(vg)
    nvgStrokeColor(vg, nvgRGBA(180, 30, 50, 200))
    nvgStrokeWidth(vg, 1.5)
    nvgStroke(vg)

    nvgBeginPath(vg)
    nvgCircle(vg, cx, hatY - 6, 5)
    nvgFillColor(vg, nvgRGBA(90, 220, 90, 255))
    nvgFill(vg)
    nvgStrokeColor(vg, nvgRGBA(40, 150, 40, 200))
    nvgStrokeWidth(vg, 1.5)
    nvgStroke(vg)

    nvgBeginPath(vg)
    nvgCircle(vg, cx + 17, hatY, 5)
    nvgFillColor(vg, nvgRGBA(60, 160, 255, 255))
    nvgFill(vg)
    nvgStrokeColor(vg, nvgRGBA(30, 100, 200, 200))
    nvgStrokeWidth(vg, 1.5)
    nvgStroke(vg)

    local footY = my + bodyR + 36
    local grassCols = {
        {80, 200, 50}, {60, 185, 40}, {100, 220, 65},
    }
    for gi = -3, 3 do
        local gx = cx + gi * 14 + math.sin(gi * 2.1) * 5
        local gh = 10 + math.sin(gi * 1.7 + 2) * 4
        local sway = math.sin(globalTime * 2.5 + gi * 0.8) * 2
        local gc = grassCols[(gi + 4) % 3 + 1]
        nvgBeginPath(vg)
        nvgMoveTo(vg, gx - 3, footY)
        nvgLineTo(vg, gx + sway, footY - gh)
        nvgLineTo(vg, gx + 3, footY)
        nvgClosePath(vg)
        nvgFillColor(vg, nvgRGBA(gc[1], gc[2], gc[3], 180))
        nvgFill(vg)
    end
end

-- ============================================================================
-- Buttons
-- ============================================================================
drawButtons = function()
    for _, btn in ipairs(buttons) do
        drawCandyButton(btn)
    end
end

drawCandyButton = function(btn)
    local bcx = btn.x + btn.w / 2
    local bcy = btn.y + btn.h / 2 + btn.bounceT
    local w = btn.w * btn.scaleT
    local h = btn.h * btn.scaleT
    local x = bcx - w / 2
    local y = bcy - h / 2
    local r = btn.cornerR * btn.scaleT
    local col = btn.col
    local colDark = btn.colDark

    nvgBeginPath(vg)
    nvgRoundedRect(vg, x + 4, y + 8, w, h, r)
    nvgFillColor(vg, nvgRGBA(0, 0, 0, 22))
    nvgFill(vg)
    nvgBeginPath(vg)
    nvgRoundedRect(vg, x + 2, y + 5, w, h, r)
    nvgFillColor(vg, nvgRGBA(0, 0, 0, 35))
    nvgFill(vg)

    local bottomH = 11 * btn.scaleT * (1 - btn.pressT * 0.8)
    if bottomH > 0.5 then
        nvgBeginPath(vg)
        nvgRoundedRect(vg, x, y + bottomH, w, h, r)
        nvgFillColor(vg, nvgRGBA(colDark[1], colDark[2], colDark[3], 255))
        nvgFill(vg)
        nvgStrokeColor(vg, nvgRGBA(C.outline[1], C.outline[2], C.outline[3], 150))
        nvgStrokeWidth(vg, 3.5)
        nvgStroke(vg)
    end

    local bodyY = y + btn.pressT * (bottomH * 0.8)
    nvgBeginPath(vg)
    nvgRoundedRect(vg, x, bodyY, w, h, r)
    local grad = nvgLinearGradient(vg, x, bodyY, x, bodyY + h,
        nvgRGBA(math.min(255, col[1] + 50), math.min(255, col[2] + 50), math.min(255, col[3] + 50), 255),
        nvgRGBA(col[1], col[2], col[3], 255))
    nvgFillPaint(vg, grad)
    nvgFill(vg)

    nvgBeginPath(vg)
    nvgRoundedRect(vg, x + 5, bodyY + 4, w - 10, h * 0.32, math.max(1, r - 5))
    nvgFillColor(vg, nvgRGBA(255, 255, 255, 105))
    nvgFill(vg)

    nvgBeginPath(vg)
    nvgRoundedRect(vg, x, bodyY, w, h, r)
    nvgStrokeColor(vg, nvgRGBA(C.outline[1], C.outline[2], C.outline[3], 230))
    nvgStrokeWidth(vg, 4)
    nvgStroke(vg)

    if hoveredBtn == btn.id and pressedBtn ~= btn.id then
        nvgBeginPath(vg)
        nvgRoundedRect(vg, x - 6, bodyY - 6, w + 12, h + 12, r + 6)
        nvgStrokeColor(vg, nvgRGBA(255, 255, 255, 80))
        nvgStrokeWidth(vg, 5)
        nvgStroke(vg)
    end

    nvgFontFaceId(vg, fontNormal)
    nvgTextAlign(vg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    local textCy = bodyY + h / 2
    local fontSize = btn.id == "play" and 36 or 21

    nvgFontSize(vg, fontSize)
    nvgFillColor(vg, nvgRGBA(C.outline[1], C.outline[2], C.outline[3], 170))
    nvgText(vg, bcx + 1.5, textCy + 2.5, btn.label, nil)
    nvgFillColor(vg, nvgRGBA(255, 255, 255, 255))
    nvgText(vg, bcx, textCy, btn.label, nil)

    if btn.id == "play" then
        local sparkles = {
            { dx = -w * 0.38, dy = -h * 0.1, sz = 7 },
            { dx = w * 0.40, dy = h * 0.05, sz = 6 },
            { dx = w * 0.25, dy = -h * 0.22, sz = 5 },
        }
        for _, sp in ipairs(sparkles) do
            local tw = 0.4 + 0.6 * math.sin(globalTime * 3.5 + sp.dx * 0.2)
            local alpha = math.floor(220 * tw)
            nvgSave(vg)
            nvgTranslate(vg, bcx + sp.dx, bodyY + h / 2 + sp.dy)
            nvgRotate(vg, globalTime * 2 + sp.dx)
            drawStar(sp.sz, alpha)
            nvgRestore(vg)
        end
    end
end

-- ============================================================================
-- Coin Counter
-- ============================================================================
drawCoinCounter = function()
    local px = logicalW - 16
    local py = 16
    local pillW = 115
    local pillH = 38

    nvgBeginPath(vg)
    nvgRoundedRect(vg, px - pillW + 3, py + 3, pillW, pillH, pillH / 2)
    nvgFillColor(vg, nvgRGBA(0, 0, 0, 25))
    nvgFill(vg)

    nvgBeginPath(vg)
    nvgRoundedRect(vg, px - pillW, py, pillW, pillH, pillH / 2)
    nvgFillColor(vg, nvgRGBA(0, 0, 0, 100))
    nvgFill(vg)
    nvgStrokeColor(vg, nvgRGBA(255, 215, 40, 210))
    nvgStrokeWidth(vg, 2.5)
    nvgStroke(vg)

    local coinX = px - pillW + 19
    local coinY = py + pillH / 2
    nvgBeginPath(vg)
    nvgCircle(vg, coinX, coinY, 12)
    local cg = nvgLinearGradient(vg, coinX, coinY - 12, coinX, coinY + 12,
        nvgRGBA(255, 240, 90, 255), nvgRGBA(255, 190, 25, 255))
    nvgFillPaint(vg, cg)
    nvgFill(vg)
    nvgStrokeColor(vg, nvgRGBA(C.outline[1], C.outline[2], C.outline[3], 200))
    nvgStrokeWidth(vg, 2.5)
    nvgStroke(vg)

    nvgFontFaceId(vg, fontNormal)
    nvgFontSize(vg, 14)
    nvgTextAlign(vg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    nvgFillColor(vg, nvgRGBA(C.outline[1], C.outline[2], C.outline[3], 220))
    nvgText(vg, coinX, coinY, "$", nil)

    nvgFontSize(vg, 18)
    nvgTextAlign(vg, NVG_ALIGN_RIGHT + NVG_ALIGN_MIDDLE)
    nvgFillColor(vg, nvgRGBA(255, 255, 255, 250))
    nvgText(vg, px - 10, coinY, "1,280", nil)
end

-- ============================================================================
-- Vignette
-- ============================================================================
drawVignette = function()
    nvgBeginPath(vg)
    nvgRect(vg, 0, 0, logicalW, logicalH * 0.15)
    local vTop = nvgLinearGradient(vg, 0, 0, 0, logicalH * 0.15,
        nvgRGBA(0, 0, 30, 75), nvgRGBA(0, 0, 30, 0))
    nvgFillPaint(vg, vTop)
    nvgFill(vg)

    nvgBeginPath(vg)
    nvgRect(vg, 0, logicalH * 0.88, logicalW, logicalH * 0.12)
    local vBot = nvgLinearGradient(vg, 0, logicalH * 0.88, 0, logicalH,
        nvgRGBA(0, 0, 30, 0), nvgRGBA(0, 0, 30, 70))
    nvgFillPaint(vg, vBot)
    nvgFill(vg)

    nvgBeginPath(vg)
    nvgRect(vg, 0, 0, logicalW * 0.12, logicalH)
    local vLeft = nvgLinearGradient(vg, 0, 0, logicalW * 0.12, 0,
        nvgRGBA(0, 0, 30, 65), nvgRGBA(0, 0, 30, 0))
    nvgFillPaint(vg, vLeft)
    nvgFill(vg)

    nvgBeginPath(vg)
    nvgRect(vg, logicalW * 0.88, 0, logicalW * 0.12, logicalH)
    local vRight = nvgLinearGradient(vg, logicalW * 0.88, 0, logicalW, 0,
        nvgRGBA(0, 0, 30, 0), nvgRGBA(0, 0, 30, 65))
    nvgFillPaint(vg, vRight)
    nvgFill(vg)
end

-- ============================================================================
-- Version Badge
-- ============================================================================
drawVersionBadge = function()
    nvgFontFaceId(vg, fontNormal)
    nvgFontSize(vg, 11)
    nvgTextAlign(vg, NVG_ALIGN_RIGHT + NVG_ALIGN_BOTTOM)
    nvgFillColor(vg, nvgRGBA(255, 255, 255, 80))
    nvgText(vg, logicalW - 8, logicalH - 6, "L3-01 R6", nil)
end

return M
