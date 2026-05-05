-- ============================================================================
-- L5-01: 赛博朋克 HUD (Cyberpunk HUD) — R2
-- 霓虹描边 + RGB偏移故障 + 扫描线 + 全息半透明面板
-- 参考: Cyberpunk 2077, Watch Dogs, Deus Ex
-- ============================================================================

require "LuaScripts/Utilities/Sample"

local vg = nil
local fontNormal = -1
local fontBold = -1
local globalTime = 0.0

-- 确定性伪随机 (T-007a)
local function hash(x)
    local h = x * 374761393
    h = ((h >> 16) ~ h) * 668265263
    h = ((h >> 16) ~ h)
    return (h % 1000) / 1000
end

-- ============================================================================
-- 配色方案 — 赛博朋克
-- ============================================================================
local C = {
    bg         = {8, 10, 18},
    panel      = {12, 18, 32, 180},
    panelEdge  = {0, 220, 255},
    neonCyan   = {0, 240, 255},
    neonPink   = {255, 0, 128},
    neonYellow = {255, 220, 0},
    neonGreen  = {0, 255, 120},
    neonRed    = {255, 40, 60},
    neonOrange = {255, 140, 20},
    textMain   = {200, 230, 255},
    textDim    = {80, 120, 160},
    grid       = {0, 180, 220, 15},
}

-- ============================================================================
-- HUD 数据
-- ============================================================================
local PLAYER = {
    name = "V-7734", hp = 0.73, hpMax = 100,
    ram = 0.55, ramMax = 8, energy = 0.82,
    level = 42, eddies = 148520,
}

local WEAPON = {
    name = "MILITECH M-76e", ammo = 24, ammoMax = 30,
    fireMode = "AUTO", dmgType = "KINETIC",
}

local MINIMAP_BLIPS = {}
for i = 1, 12 do
    MINIMAP_BLIPS[i] = {
        angle = hash(i * 47) * math.pi * 2,
        dist  = 0.25 + hash(i * 73) * 0.65,
        kind  = (hash(i * 91) > 0.6) and "enemy" or "neutral",
    }
end

local MESSAGES = {
    { t = 0.0, txt = "[SYS] Neural interface connected",     col = C.neonGreen },
    { t = 1.2, txt = "[WARN] ICE detected \xE2\x80\x94 subnet 44.7",   col = C.neonYellow },
    { t = 2.8, txt = "[NET] Scanning local frequencies...",  col = C.neonCyan },
    { t = 4.0, txt = "[ERR] Trace route anomaly #0x7F2A",   col = C.neonRed },
    { t = 5.5, txt = "[SYS] Firewall status: ACTIVE",       col = C.neonGreen },
    { t = 7.0, txt = "[NET] Signal intercept \xE2\x80\x94 decrypting",  col = C.neonCyan },
    { t = 8.5, txt = "[WARN] Hostile netrunner proximity",   col = C.neonYellow },
    { t = 10., txt = "[SYS] ICE breaker v3.1 loaded",       col = C.neonGreen },
}

-- 故障系统
local glitchIntensity = 0.0
local glitchTimer = 0.0
local glitchInterval = 3.0
local glitchDuration = 0.25

-- 十六进制数据流
local HEX_STREAMS = {}
for i = 1, 6 do
    HEX_STREAMS[i] = {
        x = hash(i * 113) * 0.4 + 0.3,   -- 0.3~0.7 范围
        speed = 0.3 + hash(i * 137) * 0.5,
        chars = {},
    }
    for j = 1, 8 do
        HEX_STREAMS[i].chars[j] = string.format("%02X", math.floor(hash(i * 200 + j * 31) * 256))
    end
end

-- ============================================================================
-- 引擎生命周期
-- ============================================================================
function Start()
    SampleStart()
    graphics.windowTitle = "L5-01 Cyberpunk HUD"

    vg = nvgCreate(1)
    fontNormal = nvgCreateFont(vg, "sans", "Fonts/MiSans-Regular.ttf")
    fontBold   = nvgCreateFont(vg, "bold", "Fonts/MiSans-Bold.ttf")
    if fontBold == -1 then fontBold = fontNormal end

    SampleInitMouseMode(MM_FREE)
    SubscribeToEvent(vg, "NanoVGRender", "HandleRender")
    SubscribeToEvent("Update", "HandleUpdate")
end

function Stop()
    if vg then nvgDelete(vg); vg = nil end
end

-- ============================================================================
-- 更新
-- ============================================================================
---@param eventType string
---@param eventData UpdateEventData
function HandleUpdate(eventType, eventData)
    local dt = eventData["TimeStep"]:GetFloat()
    globalTime = globalTime + dt

    -- 故障脉冲
    glitchTimer = glitchTimer + dt
    if glitchTimer >= glitchInterval then
        glitchTimer = 0
        glitchIntensity = 1.0
        glitchInterval = 2.5 + hash(math.floor(globalTime * 10)) * 3.0
    end
    if glitchIntensity > 0 then
        glitchIntensity = math.max(0, glitchIntensity - dt / glitchDuration)
    end

    -- HP/RAM 微波动
    PLAYER.hp = math.max(0.05, math.min(1.0, 0.73 + math.sin(globalTime * 0.3) * 0.02))
    PLAYER.ram = math.max(0.05, math.min(1.0, 0.55 + math.sin(globalTime * 0.5 + 1.0) * 0.03))
    PLAYER.energy = math.max(0.05, math.min(1.0, 0.82 + math.sin(globalTime * 0.7 + 2.0) * 0.04))
end

-- ============================================================================
-- 渲染
-- ============================================================================
function HandleRender(eventType, eventData)
    if not vg then return end
    local pw = graphics:GetWidth()
    local ph = graphics:GetHeight()
    local dpr = graphics:GetDPR()
    local W = pw / dpr
    local H = ph / dpr

    nvgBeginFrame(vg, pw, ph, 1.0)
    nvgScale(vg, dpr, dpr)

    drawBackground(W, H)
    drawGrid(W, H)
    drawCircuitTraces(W, H)
    drawHexStreams(W, H)
    drawScanlines(W, H)
    drawPlayerPanel(22, 28, 270, 195)
    drawMinimap(W - 148, 34, 118)
    drawCommPanel(22, H - 185, 290, 165)
    drawWeaponPanel(W - 240, H - 145, 218, 125)
    drawCrosshair(W / 2, H / 2)
    -- D3增强：中心准星区域漫射光晕（光影深度）
    nvgBeginPath(vg)
    nvgCircle(vg, W / 2, H / 2, 80)
    nvgFillPaint(vg, nvgRadialGradient(vg, W / 2, H / 2, 0, 80,
        nvgRGBA(C.neonCyan[1], C.neonCyan[2], C.neonCyan[3], 5),
        nvgRGBA(0, 0, 0, 0)))
    nvgFill(vg)
    drawTopBar(W, H)
    drawTargetBox(W, H)
    drawWarningIndicators(W, H)
    drawGlitchOverlay(W, H)
    drawVignette(W, H)
    drawNoiseOverlay(W, H)

    nvgEndFrame(vg)
end

-- ============================================================================
-- 背景层
-- ============================================================================

function drawBackground(W, H)
    nvgBeginPath(vg)
    nvgRect(vg, 0, 0, W, H)
    nvgFillPaint(vg, nvgRadialGradient(vg, W * 0.5, H * 0.5, W * 0.05, W * 0.85,
        nvgRGBA(20, 26, 42, 255), nvgRGBA(5, 7, 12, 255)))
    nvgFill(vg)

    -- D3增强：底部偏色光晕（冷暖对比）
    nvgBeginPath(vg)
    nvgRect(vg, 0, H * 0.5, W * 0.5, H * 0.5)
    nvgFillPaint(vg, nvgRadialGradient(vg, W * 0.15, H * 0.85, 0, W * 0.45,
        nvgRGBA(0, 40, 80, 18), nvgRGBA(0, 0, 0, 0)))
    nvgFill(vg)
    nvgBeginPath(vg)
    nvgRect(vg, W * 0.5, 0, W * 0.5, H * 0.6)
    nvgFillPaint(vg, nvgRadialGradient(vg, W * 0.82, H * 0.2, 0, W * 0.4,
        nvgRGBA(60, 0, 50, 14), nvgRGBA(0, 0, 0, 0)))
    nvgFill(vg)
end

function drawGrid(W, H)
    local spacing = 40
    -- 主网格
    nvgBeginPath(vg)
    for x = 0, W, spacing do
        nvgMoveTo(vg, x, 0); nvgLineTo(vg, x, H)
    end
    for y = 0, H, spacing do
        nvgMoveTo(vg, 0, y); nvgLineTo(vg, W, y)
    end
    nvgStrokeColor(vg, nvgRGBA(0, 160, 210, 10))
    nvgStrokeWidth(vg, 0.5)
    nvgStroke(vg)

    -- 粗分格（每 4 格）
    nvgBeginPath(vg)
    for x = 0, W, spacing * 4 do
        nvgMoveTo(vg, x, 0); nvgLineTo(vg, x, H)
    end
    for y = 0, H, spacing * 4 do
        nvgMoveTo(vg, 0, y); nvgLineTo(vg, W, y)
    end
    nvgStrokeColor(vg, nvgRGBA(0, 180, 230, 18))
    nvgStrokeWidth(vg, 0.8)
    nvgStroke(vg)
end

-- 电路板纹理（D8 装饰，增强可见度）
function drawCircuitTraces(W, H)
    for i = 1, 18 do
        local startX = hash(i * 211) * W
        local startY = hash(i * 233) * H
        local segs = 3 + math.floor(hash(i * 257) * 5)
        local alpha = 22 + math.floor(hash(i * 271) * 18)
        -- 交替使用青/粉色
        local tCol = (i % 3 == 0) and C.neonPink or C.neonCyan

        -- 辉光线
        nvgBeginPath(vg)
        nvgMoveTo(vg, startX, startY)
        local cx, cy = startX, startY
        local points = {{cx, cy}}
        for s = 1, segs do
            local dir = math.floor(hash(i * 300 + s * 41) * 4)
            local len = 15 + hash(i * 320 + s * 53) * 50
            if dir == 0 then cy = cy - len
            elseif dir == 1 then cx = cx + len
            elseif dir == 2 then cy = cy + len
            else cx = cx - len end
            nvgLineTo(vg, cx, cy)
            points[#points + 1] = {cx, cy}
        end
        nvgStrokeWidth(vg, 2.0)
        nvgStrokeColor(vg, nvgRGBA(tCol[1], tCol[2], tCol[3], math.floor(alpha * 0.3)))
        nvgStroke(vg)

        -- 主线
        nvgBeginPath(vg)
        nvgMoveTo(vg, points[1][1], points[1][2])
        for pi = 2, #points do nvgLineTo(vg, points[pi][1], points[pi][2]) end
        nvgStrokeWidth(vg, 0.7)
        nvgStrokeColor(vg, nvgRGBA(tCol[1], tCol[2], tCol[3], alpha))
        nvgStroke(vg)

        -- 转折节点
        for pi = 2, #points do
            nvgBeginPath(vg)
            nvgCircle(vg, points[pi][1], points[pi][2], 1.8)
            nvgFillColor(vg, nvgRGBA(tCol[1], tCol[2], tCol[3], alpha + 15))
            nvgFill(vg)
            -- 节点辉光
            nvgBeginPath(vg)
            nvgCircle(vg, points[pi][1], points[pi][2], 4)
            nvgFillPaint(vg, nvgRadialGradient(vg, points[pi][1], points[pi][2], 0, 4,
                nvgRGBA(tCol[1], tCol[2], tCol[3], math.floor(alpha * 0.4)),
                nvgRGBA(tCol[1], tCol[2], tCol[3], 0)))
            nvgFill(vg)
        end
    end
end

-- 十六进制数据流（D8 装饰，增强可见度）
function drawHexStreams(W, H)
    if fontNormal < 0 then return end
    nvgFontFaceId(vg, fontNormal)
    nvgTextAlign(vg, NVG_ALIGN_LEFT + NVG_ALIGN_TOP)

    for si, stream in ipairs(HEX_STREAMS) do
        local sx = stream.x * W
        local baseY = math.fmod(globalTime * stream.speed * 60, H + 150) - 75
        local streamCol = (si % 2 == 0) and C.neonPink or C.neonCyan

        -- 竖线连接（淡色背景线）
        nvgBeginPath(vg)
        nvgMoveTo(vg, sx + 5, 0); nvgLineTo(vg, sx + 5, H)
        nvgStrokeWidth(vg, 0.3)
        nvgStrokeColor(vg, nvgRGBA(streamCol[1], streamCol[2], streamCol[3], 6))
        nvgStroke(vg)

        nvgFontSize(vg, 8)
        for j, hex in ipairs(stream.chars) do
            local ty = baseY + (j - 1) * 12
            if ty > -12 and ty < H + 12 then
                local fade = 1.0 - math.abs(ty - H * 0.5) / (H * 0.55)
                fade = math.max(0, math.min(1, fade))
                -- 头部字符更亮
                local brightness = (j == 1) and 1.5 or 1.0
                local a = math.floor(30 * fade * brightness)
                if a > 3 then
                    nvgFillColor(vg, nvgRGBA(streamCol[1], streamCol[2], streamCol[3], a))
                    nvgText(vg, sx, ty, hex, nil)
                end
            end
        end
    end
end

-- 扫描线
function drawScanlines(W, H)
    -- 静态扫描线
    nvgBeginPath(vg)
    for y = 0, H, 2.5 do
        nvgRect(vg, 0, y, W, 0.8)
    end
    nvgFillColor(vg, nvgRGBA(0, 0, 0, 18))
    nvgFill(vg)

    -- 移动扫描带（更宽更明显）
    local scanY = math.fmod(globalTime * 35, H + 80) - 40
    nvgBeginPath(vg)
    nvgRect(vg, 0, scanY - 30, W, 60)
    nvgFillPaint(vg, nvgLinearGradient(vg, 0, scanY - 30, 0, scanY + 30,
        nvgRGBA(C.neonCyan[1], C.neonCyan[2], C.neonCyan[3], 0),
        nvgRGBA(C.neonCyan[1], C.neonCyan[2], C.neonCyan[3], 10)))
    nvgFill(vg)
end

-- 噪点叠加层（D4 质感，D8 增强）
function drawNoiseOverlay(W, H)
    local t = math.floor(globalTime * 15)
    -- 主噪点
    for i = 1, 65 do
        local nx = hash(i * 131 + t) * W
        local ny = hash(i * 173 + t) * H
        local ns = 1 + hash(i * 197 + t) * 2
        local na = 6 + math.floor(hash(i * 211 + t) * 14)
        nvgBeginPath(vg)
        nvgRect(vg, nx, ny, ns, ns)
        nvgFillColor(vg, nvgRGBA(180, 200, 220, na))
        nvgFill(vg)
    end
    -- D8增强：偶尔出现的彩色噪点（赛博朋克坏像素）
    for i = 1, 8 do
        local nx = hash(i * 317 + t) * W
        local ny = hash(i * 337 + t) * H
        local cIdx = math.floor(hash(i * 357 + t) * 3)
        local pc = (cIdx == 0) and C.neonCyan or (cIdx == 1) and C.neonPink or C.neonGreen
        nvgBeginPath(vg)
        nvgRect(vg, nx, ny, 1.5, 1.5)
        nvgFillColor(vg, nvgRGBA(pc[1], pc[2], pc[3], 25 + math.floor(hash(i * 371 + t) * 30)))
        nvgFill(vg)
    end
end

-- ============================================================================
-- 工具函数
-- ============================================================================

--- 多层霓虹辉光文字（强化 D3）
local function drawNeonText(x, y, text, size, col, align)
    if fontNormal < 0 then return end
    align = align or (NVG_ALIGN_LEFT + NVG_ALIGN_TOP)
    col = col or C.neonCyan

    nvgFontFaceId(vg, fontBold)
    nvgFontSize(vg, size)
    nvgTextAlign(vg, align)

    -- 第3层辉光（最外层，模糊大）
    nvgFillColor(vg, nvgRGBA(col[1], col[2], col[3], 12))
    for dx = -2, 2 do
        for dy = -2, 2 do
            if dx ~= 0 or dy ~= 0 then
                nvgText(vg, x + dx, y + dy, text, nil)
            end
        end
    end

    -- 第2层辉光
    nvgFillColor(vg, nvgRGBA(col[1], col[2], col[3], 35))
    nvgText(vg, x - 1, y - 1, text, nil)
    nvgText(vg, x + 1, y + 1, text, nil)
    nvgText(vg, x + 1, y - 1, text, nil)
    nvgText(vg, x - 1, y + 1, text, nil)

    -- 主文字（高亮白混合）
    local wr = math.min(255, col[1] + 60)
    local wg = math.min(255, col[2] + 60)
    local wb = math.min(255, col[3] + 60)
    nvgFillColor(vg, nvgRGBA(wr, wg, wb, 245))
    nvgText(vg, x, y, text, nil)
end

--- 全息面板（增强版：渐变底+分层边框+角装饰+顶部高光带）
local function drawHoloPanel(x, y, w, h, col, alpha)
    col = col or C.panelEdge
    alpha = alpha or 180
    local cr = 2

    -- 外层辉光矩形
    nvgBeginPath(vg)
    nvgRoundedRect(vg, x - 3, y - 3, w + 6, h + 6, cr + 3)
    nvgFillPaint(vg, nvgBoxGradient(vg, x, y, w, h, cr, 8,
        nvgRGBA(col[1], col[2], col[3], 15), nvgRGBA(col[1], col[2], col[3], 0)))
    nvgFill(vg)

    -- 半透明底（带顶部渐变高光）
    nvgBeginPath(vg)
    nvgRoundedRect(vg, x, y, w, h, cr)
    nvgFillPaint(vg, nvgLinearGradient(vg, x, y, x, y + h,
        nvgRGBA(C.panel[1] + 6, C.panel[2] + 10, C.panel[3] + 20, alpha),
        nvgRGBA(C.panel[1], C.panel[2], C.panel[3], alpha - 30)))
    nvgFill(vg)

    -- D4增强：面板内六角网格暗纹（质感）
    nvgSave(vg)
    nvgIntersectScissor(vg, x, y, w, h)
    local hexSize = 12
    local hexH = hexSize * 1.732
    local row = 0
    local py = y
    while py < y + h + hexH do
        local offsetX = (row % 2 == 0) and 0 or (hexSize * 1.5)
        local px = x + offsetX
        while px < x + w + hexSize * 3 do
            nvgBeginPath(vg)
            for k = 0, 5 do
                local a = math.rad(k * 60)
                local hx = px + math.cos(a) * hexSize
                local hy = py + math.sin(a) * hexSize
                if k == 0 then nvgMoveTo(vg, hx, hy) else nvgLineTo(vg, hx, hy) end
            end
            nvgClosePath(vg)
            nvgStrokeWidth(vg, 0.3)
            nvgStrokeColor(vg, nvgRGBA(col[1], col[2], col[3], 6))
            nvgStroke(vg)
            px = px + hexSize * 3
        end
        py = py + hexH
        row = row + 1
    end

    -- 顶部高光条纹（全息扫描线效果）
    local hlY = y + math.fmod(globalTime * 20, h + 40) - 20
    nvgBeginPath(vg)
    nvgRect(vg, x, hlY, w, 1)
    nvgFillColor(vg, nvgRGBA(col[1], col[2], col[3], 20))
    nvgFill(vg)
    nvgRestore(vg)

    -- 外层宽辉光边框
    nvgBeginPath(vg)
    nvgRoundedRect(vg, x - 1.5, y - 1.5, w + 3, h + 3, cr + 1.5)
    nvgStrokeWidth(vg, 4)
    nvgStrokeColor(vg, nvgRGBA(col[1], col[2], col[3], 18))
    nvgStroke(vg)

    -- 中层边框
    nvgBeginPath(vg)
    nvgRoundedRect(vg, x - 0.5, y - 0.5, w + 1, h + 1, cr + 0.5)
    nvgStrokeWidth(vg, 2)
    nvgStrokeColor(vg, nvgRGBA(col[1], col[2], col[3], 50))
    nvgStroke(vg)

    -- 内层亮线
    nvgBeginPath(vg)
    nvgRoundedRect(vg, x, y, w, h, cr)
    nvgStrokeWidth(vg, 1.0)
    nvgStrokeColor(vg, nvgRGBA(col[1], col[2], col[3], 170))
    nvgStroke(vg)

    -- 四角装饰（加大、加粗、双层）
    local cm = 10
    local corners = {
        {x, y, x + cm, y, x, y + cm},
        {x + w, y, x + w - cm, y, x + w, y + cm},
        {x, y + h, x + cm, y + h, x, y + h - cm},
        {x + w, y + h, x + w - cm, y + h, x + w, y + h - cm},
    }
    -- 外层辉光角标
    nvgStrokeWidth(vg, 3)
    nvgStrokeColor(vg, nvgRGBA(col[1], col[2], col[3], 30))
    for _, c in ipairs(corners) do
        nvgBeginPath(vg)
        nvgMoveTo(vg, c[3], c[4]); nvgLineTo(vg, c[1], c[2]); nvgLineTo(vg, c[5], c[6])
        nvgStroke(vg)
    end
    -- 内层亮角标
    nvgStrokeWidth(vg, 1.5)
    nvgStrokeColor(vg, nvgRGBA(col[1], col[2], col[3], 220))
    for _, c in ipairs(corners) do
        nvgBeginPath(vg)
        nvgMoveTo(vg, c[3], c[4]); nvgLineTo(vg, c[1], c[2]); nvgLineTo(vg, c[5], c[6])
        nvgStroke(vg)
    end

    -- 角点发光圆
    for _, c in ipairs(corners) do
        nvgBeginPath(vg)
        nvgCircle(vg, c[1], c[2], 2)
        nvgFillColor(vg, nvgRGBA(col[1], col[2], col[3], 180))
        nvgFill(vg)
        -- 辉光
        nvgBeginPath(vg)
        nvgCircle(vg, c[1], c[2], 5)
        nvgFillPaint(vg, nvgRadialGradient(vg, c[1], c[2], 0, 5,
            nvgRGBA(col[1], col[2], col[3], 40), nvgRGBA(col[1], col[2], col[3], 0)))
        nvgFill(vg)
    end

    -- 顶部边缘高光线
    nvgBeginPath(vg)
    nvgMoveTo(vg, x + cm + 4, y)
    nvgLineTo(vg, x + w - cm - 4, y)
    nvgStrokeWidth(vg, 0.8)
    nvgStrokePaint(vg, nvgLinearGradient(vg, x + cm + 4, y, x + w - cm - 4, y,
        nvgRGBA(col[1], col[2], col[3], 0),
        nvgRGBA(col[1], col[2], col[3], 80)))
    nvgStroke(vg)
end

--- 霓虹进度条（增强版：分段刻度+呼吸辉光+数据标注）
local function drawNeonBar(x, y, w, h, pct, col, label)
    -- 背景槽
    nvgBeginPath(vg)
    nvgRoundedRect(vg, x, y, w, h, 2)
    nvgFillColor(vg, nvgRGBA(15, 20, 35, 220))
    nvgFill(vg)

    -- 刻度线
    local tickSpacing = w / 10
    nvgBeginPath(vg)
    for i = 1, 9 do
        local tx = x + tickSpacing * i
        nvgMoveTo(vg, tx, y + 1)
        nvgLineTo(vg, tx, y + h - 1)
    end
    nvgStrokeWidth(vg, 0.3)
    nvgStrokeColor(vg, nvgRGBA(col[1], col[2], col[3], 25))
    nvgStroke(vg)

    -- 填充
    local fillW = w * math.max(0, math.min(1, pct))
    if fillW > 1 then
        nvgBeginPath(vg)
        nvgRoundedRect(vg, x, y, fillW, h, 2)
        nvgFillPaint(vg, nvgLinearGradient(vg, x, y, x + fillW, y,
            nvgRGBA(col[1], col[2], col[3], 100),
            nvgRGBA(col[1], col[2], col[3], 230)))
        nvgFill(vg)

        -- 内部横向高光线
        nvgBeginPath(vg)
        nvgMoveTo(vg, x + 2, y + h * 0.3)
        nvgLineTo(vg, x + fillW - 2, y + h * 0.3)
        nvgStrokeWidth(vg, 0.5)
        nvgStrokeColor(vg, nvgRGBA(255, 255, 255, 35))
        nvgStroke(vg)

        -- 前端辉光（呼吸动画）
        local breath = 0.7 + math.sin(globalTime * 3 + pct * 10) * 0.3
        nvgBeginPath(vg)
        nvgCircle(vg, x + fillW, y + h / 2, h * 1.5 * breath)
        nvgFillPaint(vg, nvgRadialGradient(vg, x + fillW, y + h / 2, 0, h * 2.0,
            nvgRGBA(col[1], col[2], col[3], math.floor(50 * breath)),
            nvgRGBA(col[1], col[2], col[3], 0)))
        nvgFill(vg)

        -- 分段亮块效果
        nvgSave(vg)
        nvgIntersectScissor(vg, x, y, fillW, h)
        local segW = 3
        for sx = x, x + fillW, segW * 2 do
            nvgBeginPath(vg)
            nvgRect(vg, sx, y, segW, h)
            nvgFillColor(vg, nvgRGBA(255, 255, 255, 8))
            nvgFill(vg)
        end
        nvgRestore(vg)
    end

    -- 边框辉光
    nvgBeginPath(vg)
    nvgRoundedRect(vg, x - 1, y - 1, w + 2, h + 2, 3)
    nvgStrokeWidth(vg, 2)
    nvgStrokeColor(vg, nvgRGBA(col[1], col[2], col[3], 20))
    nvgStroke(vg)

    -- 边框
    nvgBeginPath(vg)
    nvgRoundedRect(vg, x, y, w, h, 2)
    nvgStrokeWidth(vg, 0.7)
    nvgStrokeColor(vg, nvgRGBA(col[1], col[2], col[3], 90))
    nvgStroke(vg)

    -- 标签
    if label and fontNormal >= 0 then
        nvgFontFaceId(vg, fontNormal)
        nvgFontSize(vg, 10)
        nvgTextAlign(vg, NVG_ALIGN_LEFT + NVG_ALIGN_MIDDLE)
        nvgFillColor(vg, nvgRGBA(col[1], col[2], col[3], 220))
        nvgText(vg, x + 4, y + h / 2, label, nil)
    end
end

--- 面板标签（增强：带下划线装饰）
function drawPanelLabel(x, y, text, col)
    if fontNormal < 0 then return end
    col = col or C.neonCyan
    nvgFontFaceId(vg, fontNormal)
    nvgFontSize(vg, 9)
    nvgTextAlign(vg, NVG_ALIGN_LEFT + NVG_ALIGN_TOP)
    nvgFillColor(vg, nvgRGBA(col[1], col[2], col[3], 160))
    nvgText(vg, x + 12, y + 3, text, nil)

    -- 标签下方短装饰线
    local tw = nvgTextBounds(vg, 0, 0, text, nil, nil)
    nvgBeginPath(vg)
    nvgMoveTo(vg, x + 12, y + 13)
    nvgLineTo(vg, x + 12 + tw, y + 13)
    nvgStrokeWidth(vg, 0.5)
    nvgStrokeColor(vg, nvgRGBA(col[1], col[2], col[3], 60))
    nvgStroke(vg)
end

--- 数字千分位格式化
function formatNumber(n)
    local s = tostring(math.floor(n))
    local result = ""
    local len = #s
    for i = 1, len do
        if i > 1 and (len - i + 1) % 3 == 0 then
            result = result .. ","
        end
        result = result .. s:sub(i, i)
    end
    return result
end

-- ============================================================================
-- 顶部状态栏（增强：分段指示灯+信号强度条）
-- ============================================================================
function drawTopBar(W, H)
    -- 背景
    nvgBeginPath(vg)
    nvgRect(vg, 0, 0, W, 24)
    nvgFillPaint(vg, nvgLinearGradient(vg, 0, 0, 0, 24,
        nvgRGBA(8, 12, 22, 230), nvgRGBA(5, 8, 15, 200)))
    nvgFill(vg)

    -- 底部霓虹线（渐变）
    nvgBeginPath(vg)
    nvgMoveTo(vg, 0, 24); nvgLineTo(vg, W, 24)
    nvgStrokeWidth(vg, 1.2)
    nvgStrokePaint(vg, nvgLinearGradient(vg, 0, 24, W, 24,
        nvgRGBA(C.neonCyan[1], C.neonCyan[2], C.neonCyan[3], 40),
        nvgRGBA(C.neonPink[1], C.neonPink[2], C.neonPink[3], 40)))
    nvgStroke(vg)

    if fontNormal < 0 then return end

    -- 左侧：系统标识 + 状态指示灯
    nvgFontFaceId(vg, fontBold)
    nvgFontSize(vg, 11)
    nvgTextAlign(vg, NVG_ALIGN_LEFT + NVG_ALIGN_MIDDLE)
    nvgFillColor(vg, nvgRGBA(C.neonCyan[1], C.neonCyan[2], C.neonCyan[3], 220))
    nvgText(vg, 10, 12, "NIGHT CITY OS v4.2.1", nil)

    -- 状态指示灯组
    local dotX = 155
    local indicators = {
        {C.neonGreen, true},  -- SYS OK
        {C.neonGreen, true},  -- NET OK
        {C.neonYellow, math.sin(globalTime * 2) > 0},  -- WARN 闪烁
        {C.neonRed, false},   -- ERR OFF
    }
    for _, ind in ipairs(indicators) do
        nvgBeginPath(vg)
        nvgCircle(vg, dotX, 12, 2.5)
        if ind[2] then
            nvgFillColor(vg, nvgRGBA(ind[1][1], ind[1][2], ind[1][3], 220))
            -- 小辉光
            nvgFill(vg)
            nvgBeginPath(vg)
            nvgCircle(vg, dotX, 12, 5)
            nvgFillPaint(vg, nvgRadialGradient(vg, dotX, 12, 0, 5,
                nvgRGBA(ind[1][1], ind[1][2], ind[1][3], 30),
                nvgRGBA(ind[1][1], ind[1][2], ind[1][3], 0)))
        else
            nvgFillColor(vg, nvgRGBA(ind[1][1], ind[1][2], ind[1][3], 40))
        end
        nvgFill(vg)
        dotX = dotX + 14
    end

    -- 中间：日期时间
    nvgFontFaceId(vg, fontNormal)
    nvgFontSize(vg, 11)
    nvgTextAlign(vg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    local sec = math.floor(globalTime) % 60
    local min = math.floor(globalTime / 60) % 60
    nvgFillColor(vg, nvgRGBA(C.textMain[1], C.textMain[2], C.textMain[3], 220))
    nvgText(vg, W / 2, 12, string.format("2077.11.15 // %02d:%02d:%02d", 23, min, sec), nil)

    -- 右侧：信号强度条 + 网络延迟
    nvgTextAlign(vg, NVG_ALIGN_RIGHT + NVG_ALIGN_MIDDLE)
    local netPulse = math.floor(80 + math.sin(globalTime * 2) * 15)
    local netCol = (netPulse < 90) and C.neonGreen or C.neonYellow
    nvgFillColor(vg, nvgRGBA(netCol[1], netCol[2], netCol[3], 200))
    nvgText(vg, W - 10, 12,
        string.format("NET: %d ms  //  RAM %d/%d", netPulse,
            math.floor(PLAYER.ram * PLAYER.ramMax), PLAYER.ramMax), nil)

    -- 信号强度条（5 格）
    local sigX = W - 195
    local sigStrength = 4  -- 5格中亮4格
    for i = 1, 5 do
        local bh = 3 + i * 2
        nvgBeginPath(vg)
        nvgRect(vg, sigX + (i - 1) * 5, 12 - bh / 2, 3, bh)
        if i <= sigStrength then
            nvgFillColor(vg, nvgRGBA(C.neonGreen[1], C.neonGreen[2], C.neonGreen[3], 200))
        else
            nvgFillColor(vg, nvgRGBA(C.neonGreen[1], C.neonGreen[2], C.neonGreen[3], 30))
        end
        nvgFill(vg)
    end
end

-- ============================================================================
-- 角色状态面板（增强：头像扫描动画+植入体图标+更多装饰）
-- ============================================================================
function drawPlayerPanel(x, y, w, h)
    drawHoloPanel(x, y, w, h, C.neonCyan)
    -- D3增强：面板底部散射光
    nvgBeginPath(vg)
    nvgEllipse(vg, x + w / 2, y + h + 8, w * 0.4, 5)
    nvgFillPaint(vg, nvgRadialGradient(vg, x + w / 2, y + h + 8, 0, w * 0.4,
        nvgRGBA(C.neonCyan[1], C.neonCyan[2], C.neonCyan[3], 8),
        nvgRGBA(C.neonCyan[1], C.neonCyan[2], C.neonCyan[3], 0)))
    nvgFill(vg)
    drawPanelLabel(x, y, "STATUS")

    local px = x + 12
    local py = y + 16

    -- 头像框（增强：扫描线+呼吸辉光）
    local avatarSize = 50
    local ax, ay = px, py
    -- 底框
    nvgBeginPath(vg)
    nvgRoundedRect(vg, ax, ay, avatarSize, avatarSize, 4)
    nvgFillColor(vg, nvgRGBA(10, 16, 28, 240))
    nvgFill(vg)

    -- 头像内容：几何赛博脸
    local acx, acy = ax + avatarSize / 2, ay + avatarSize / 2
    -- 面部轮廓（六角形）
    nvgBeginPath(vg)
    for i = 0, 5 do
        local a = math.rad(i * 60 - 90)
        local fx = acx + math.cos(a) * 14
        local fy = acy - 2 + math.sin(a) * 16
        if i == 0 then nvgMoveTo(vg, fx, fy)
        else nvgLineTo(vg, fx, fy) end
    end
    nvgClosePath(vg)
    nvgFillColor(vg, nvgRGBA(C.neonCyan[1], C.neonCyan[2], C.neonCyan[3], 20))
    nvgFill(vg)
    nvgStrokeWidth(vg, 0.8)
    nvgStrokeColor(vg, nvgRGBA(C.neonCyan[1], C.neonCyan[2], C.neonCyan[3], 100))
    nvgStroke(vg)

    -- 眼睛（发光矩形 + 瞳孔点）
    for side = -1, 1, 2 do
        local ex = acx + side * 6
        local ey = acy - 5
        -- 眼框
        nvgBeginPath(vg)
        nvgRect(vg, ex - 4, ey - 1.5, 8, 3)
        nvgFillColor(vg, nvgRGBA(C.neonCyan[1], C.neonCyan[2], C.neonCyan[3], 60))
        nvgFill(vg)
        nvgStrokeWidth(vg, 0.6)
        nvgStrokeColor(vg, nvgRGBA(C.neonCyan[1], C.neonCyan[2], C.neonCyan[3], 180))
        nvgStroke(vg)
        -- 瞳孔
        nvgBeginPath(vg)
        nvgCircle(vg, ex, ey, 1.2)
        nvgFillColor(vg, nvgRGBA(255, 255, 255, 230))
        nvgFill(vg)
    end

    -- 嘴（水平短线）
    nvgBeginPath(vg)
    nvgMoveTo(vg, acx - 4, acy + 5)
    nvgLineTo(vg, acx + 4, acy + 5)
    nvgStrokeWidth(vg, 0.7)
    nvgStrokeColor(vg, nvgRGBA(C.neonCyan[1], C.neonCyan[2], C.neonCyan[3], 80))
    nvgStroke(vg)

    -- 植入体标记（额头三角）
    nvgBeginPath(vg)
    nvgMoveTo(vg, acx, acy - 16)
    nvgLineTo(vg, acx - 3, acy - 12)
    nvgLineTo(vg, acx + 3, acy - 12)
    nvgClosePath(vg)
    nvgFillColor(vg, nvgRGBA(C.neonPink[1], C.neonPink[2], C.neonPink[3], 180))
    nvgFill(vg)

    -- 头像扫描线动画
    nvgSave(vg)
    nvgIntersectScissor(vg, ax, ay, avatarSize, avatarSize)
    local scanLineY = ay + math.fmod(globalTime * 15, avatarSize)
    nvgBeginPath(vg)
    nvgRect(vg, ax, scanLineY, avatarSize, 1)
    nvgFillColor(vg, nvgRGBA(C.neonCyan[1], C.neonCyan[2], C.neonCyan[3], 40))
    nvgFill(vg)
    nvgRestore(vg)

    -- 头像边框（霓虹辉光）
    nvgBeginPath(vg)
    nvgRoundedRect(vg, ax - 1, ay - 1, avatarSize + 2, avatarSize + 2, 5)
    nvgStrokeWidth(vg, 2.5)
    nvgStrokeColor(vg, nvgRGBA(C.neonCyan[1], C.neonCyan[2], C.neonCyan[3], 25))
    nvgStroke(vg)
    nvgBeginPath(vg)
    nvgRoundedRect(vg, ax, ay, avatarSize, avatarSize, 4)
    nvgStrokeWidth(vg, 1.0)
    nvgStrokeColor(vg, nvgRGBA(C.neonCyan[1], C.neonCyan[2], C.neonCyan[3], 160))
    nvgStroke(vg)

    -- 名称和信息
    local infoX = ax + avatarSize + 10
    drawNeonText(infoX, py + 2, PLAYER.name, 16, C.neonCyan)

    nvgFontFaceId(vg, fontNormal)
    nvgFontSize(vg, 10)
    nvgTextAlign(vg, NVG_ALIGN_LEFT + NVG_ALIGN_TOP)
    nvgFillColor(vg, nvgRGBA(C.textDim[1], C.textDim[2], C.textDim[3], 200))
    nvgText(vg, infoX, py + 22, string.format("LVL %d  //  STREETKID", PLAYER.level), nil)

    -- Eddies
    nvgFontFaceId(vg, fontBold)
    nvgFontSize(vg, 12)
    nvgFillColor(vg, nvgRGBA(C.neonYellow[1], C.neonYellow[2], C.neonYellow[3], 230))
    nvgText(vg, infoX, py + 36, string.format("$%s ED", formatNumber(PLAYER.eddies)), nil)

    -- 植入体图标行
    local iconX = infoX
    local iconY = py + 50
    local implants = {
        {"\xE2\x97\x86", C.neonCyan},    -- 菱形 ◆ 光学
        {"\xE2\x96\xB2", C.neonPink},    -- 三角 ▲ 神经
        {"\xE2\x96\xA0", C.neonGreen},   -- 方块 ■ 骨骼
        {"\xE2\x97\x8B", C.neonYellow},  -- 圆 ○ 循环
    }
    nvgFontSize(vg, 9)
    for _, imp in ipairs(implants) do
        nvgFillColor(vg, nvgRGBA(imp[2][1], imp[2][2], imp[2][3], 180))
        nvgText(vg, iconX, iconY, imp[1], nil)
        iconX = iconX + 16
    end

    -- 进度条区域
    local barX = px
    local barY = py + avatarSize + 20
    local barW = w - 24
    local barH = 11

    drawNeonBar(barX, barY, barW, barH, PLAYER.hp, C.neonRed,
        string.format("HP  %d/%d", math.floor(PLAYER.hp * PLAYER.hpMax), PLAYER.hpMax))

    drawNeonBar(barX, barY + barH + 7, barW, barH, PLAYER.ram, C.neonCyan,
        string.format("RAM  %d/%d", math.floor(PLAYER.ram * PLAYER.ramMax), PLAYER.ramMax))

    drawNeonBar(barX, barY + (barH + 7) * 2, barW, barH, PLAYER.energy, C.neonYellow,
        string.format("ENERGY  %d%%", math.floor(PLAYER.energy * 100)))
end

-- ============================================================================
-- 小地图/雷达（增强：刻度标记+方向指示+更丰富的辉光）
-- ============================================================================
function drawMinimap(cx, cy, radius)
    cy = cy + radius

    -- 外层大辉光
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy, radius + 10)
    nvgFillPaint(vg, nvgRadialGradient(vg, cx, cy, radius - 5, radius + 12,
        nvgRGBA(C.neonCyan[1], C.neonCyan[2], C.neonCyan[3], 12),
        nvgRGBA(C.neonCyan[1], C.neonCyan[2], C.neonCyan[3], 0)))
    nvgFill(vg)

    -- 底盘
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy, radius)
    nvgFillPaint(vg, nvgRadialGradient(vg, cx, cy, 0, radius,
        nvgRGBA(12, 18, 30, 220), nvgRGBA(6, 10, 18, 240)))
    nvgFill(vg)

    nvgSave(vg)
    nvgIntersectScissor(vg, cx - radius, cy - radius, radius * 2, radius * 2)

    -- 网格环（4环 + 径向刻度线）
    for i = 1, 4 do
        nvgBeginPath(vg)
        nvgCircle(vg, cx, cy, radius * i / 4)
        nvgStrokeWidth(vg, 0.5)
        nvgStrokeColor(vg, nvgRGBA(C.neonCyan[1], C.neonCyan[2], C.neonCyan[3], 20 + i * 3))
        nvgStroke(vg)
    end

    -- 十字线
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx - radius, cy); nvgLineTo(vg, cx + radius, cy)
    nvgMoveTo(vg, cx, cy - radius); nvgLineTo(vg, cx, cy + radius)
    nvgStrokeWidth(vg, 0.5)
    nvgStrokeColor(vg, nvgRGBA(C.neonCyan[1], C.neonCyan[2], C.neonCyan[3], 18))
    nvgStroke(vg)

    -- 径向刻度线（每30度）
    for deg = 0, 330, 30 do
        local a = math.rad(deg)
        local inner = radius * 0.9
        local outer = radius * 0.97
        nvgBeginPath(vg)
        nvgMoveTo(vg, cx + math.cos(a) * inner, cy + math.sin(a) * inner)
        nvgLineTo(vg, cx + math.cos(a) * outer, cy + math.sin(a) * outer)
        nvgStrokeWidth(vg, (deg % 90 == 0) and 1.0 or 0.5)
        nvgStrokeColor(vg, nvgRGBA(C.neonCyan[1], C.neonCyan[2], C.neonCyan[3], 50))
        nvgStroke(vg)
    end

    -- 方向标注 N/E/S/W
    if fontNormal >= 0 then
        nvgFontFaceId(vg, fontNormal)
        nvgFontSize(vg, 7)
        nvgTextAlign(vg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
        local dirs = {
            {"N", 0, -1}, {"E", 1, 0}, {"S", 0, 1}, {"W", -1, 0}
        }
        for _, d in ipairs(dirs) do
            nvgFillColor(vg, nvgRGBA(C.neonCyan[1], C.neonCyan[2], C.neonCyan[3],
                d[1] == "N" and 160 or 80))
            nvgText(vg, cx + d[2] * (radius * 0.82), cy + d[3] * (radius * 0.82), d[1], nil)
        end
    end

    -- 扫描扇面（更宽、渐变更强）
    local scanAngle = math.fmod(globalTime * 1.2, math.pi * 2)
    local sweepArc = math.rad(70)
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx, cy)
    nvgArc(vg, cx, cy, radius * 0.95, scanAngle - sweepArc, scanAngle, 2)
    nvgClosePath(vg)
    nvgFillPaint(vg, nvgRadialGradient(vg, cx, cy, 0, radius,
        nvgRGBA(C.neonCyan[1], C.neonCyan[2], C.neonCyan[3], 35),
        nvgRGBA(C.neonCyan[1], C.neonCyan[2], C.neonCyan[3], 3)))
    nvgFill(vg)

    -- 扫描线前沿亮线
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx, cy)
    nvgLineTo(vg, cx + math.cos(scanAngle) * radius * 0.95,
              cy + math.sin(scanAngle) * radius * 0.95)
    nvgStrokeWidth(vg, 1.0)
    nvgStrokeColor(vg, nvgRGBA(C.neonCyan[1], C.neonCyan[2], C.neonCyan[3], 80))
    nvgStroke(vg)

    -- 光点（增强：菱形敌人 + 圆形友方 + 拖尾）
    for _, b in ipairs(MINIMAP_BLIPS) do
        local bx = cx + math.cos(b.angle + globalTime * 0.08) * radius * b.dist
        local by = cy + math.sin(b.angle + globalTime * 0.08) * radius * b.dist
        local bc = (b.kind == "enemy") and C.neonRed or C.neonGreen

        -- 外辉光
        nvgBeginPath(vg)
        nvgCircle(vg, bx, by, 6)
        nvgFillPaint(vg, nvgRadialGradient(vg, bx, by, 0, 6,
            nvgRGBA(bc[1], bc[2], bc[3], 35),
            nvgRGBA(bc[1], bc[2], bc[3], 0)))
        nvgFill(vg)

        if b.kind == "enemy" then
            -- 菱形
            nvgBeginPath(vg)
            nvgMoveTo(vg, bx, by - 3)
            nvgLineTo(vg, bx + 3, by)
            nvgLineTo(vg, bx, by + 3)
            nvgLineTo(vg, bx - 3, by)
            nvgClosePath(vg)
            nvgFillColor(vg, nvgRGBA(bc[1], bc[2], bc[3], 230))
            nvgFill(vg)
        else
            nvgBeginPath(vg)
            nvgCircle(vg, bx, by, 2.5)
            nvgFillColor(vg, nvgRGBA(bc[1], bc[2], bc[3], 220))
            nvgFill(vg)
        end
    end

    nvgRestore(vg)

    -- 外圈边框（双层）
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy, radius + 1)
    nvgStrokeWidth(vg, 2.5)
    nvgStrokeColor(vg, nvgRGBA(C.neonCyan[1], C.neonCyan[2], C.neonCyan[3], 25))
    nvgStroke(vg)
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy, radius)
    nvgStrokeWidth(vg, 1.2)
    nvgStrokeColor(vg, nvgRGBA(C.neonCyan[1], C.neonCyan[2], C.neonCyan[3], 160))
    nvgStroke(vg)

    -- 中心点（十字 + 圆）
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy, 3)
    nvgFillColor(vg, nvgRGBA(255, 255, 255, 200))
    nvgFill(vg)
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy, 5)
    nvgStrokeWidth(vg, 0.5)
    nvgStrokeColor(vg, nvgRGBA(255, 255, 255, 80))
    nvgStroke(vg)

    -- 标签
    if fontNormal >= 0 then
        nvgFontFaceId(vg, fontNormal)
        nvgFontSize(vg, 8)
        nvgTextAlign(vg, NVG_ALIGN_CENTER + NVG_ALIGN_TOP)
        nvgFillColor(vg, nvgRGBA(C.neonCyan[1], C.neonCyan[2], C.neonCyan[3], 120))
        nvgText(vg, cx, cy + radius + 6, "SCAN RADIUS: 250m", nil)
    end

    -- D3增强：底部环境反射光晕
    nvgBeginPath(vg)
    nvgEllipse(vg, cx, cy + radius + 18, radius * 0.7, 6)
    nvgFillPaint(vg, nvgRadialGradient(vg, cx, cy + radius + 18, 0, radius * 0.7,
        nvgRGBA(C.neonCyan[1], C.neonCyan[2], C.neonCyan[3], 10),
        nvgRGBA(C.neonCyan[1], C.neonCyan[2], C.neonCyan[3], 0)))
    nvgFill(vg)
end

-- ============================================================================
-- 通讯面板（增强：消息前缀图标+时间戳+分隔线）
-- ============================================================================
function drawCommPanel(x, y, w, h)
    drawHoloPanel(x, y, w, h, C.neonGreen, 160)
    drawPanelLabel(x, y, "COMMS", C.neonGreen)

    if fontNormal < 0 then return end

    nvgSave(vg)
    nvgIntersectScissor(vg, x + 4, y + 18, w - 8, h - 22)

    nvgFontFaceId(vg, fontNormal)
    nvgFontSize(vg, 10)
    nvgTextAlign(vg, NVG_ALIGN_LEFT + NVG_ALIGN_TOP)

    local scrollOffset = math.fmod(globalTime * 0.4, #MESSAGES * 2.5)
    for i, msg in ipairs(MESSAGES) do
        local msgY = y + 22 + (i - 1) * 18 - scrollOffset * 7
        if msgY < y + 12 then msgY = msgY + #MESSAGES * 18 end
        if msgY > y + 14 and msgY < y + h - 8 then
            local age = globalTime - msg.t
            local alpha = math.min(1, age * 0.5) * 200

            -- 故障偏移
            local gOff = 0
            if glitchIntensity > 0.5 and hash(i * 31 + math.floor(globalTime * 10)) > 0.7 then
                gOff = (hash(i * 47 + math.floor(globalTime * 30)) - 0.5) * 8
            end

            -- 消息前缀发光点
            local dotCol = msg.col
            nvgBeginPath(vg)
            nvgCircle(vg, x + 12 + gOff, msgY + 5, 2)
            nvgFillColor(vg, nvgRGBA(dotCol[1], dotCol[2], dotCol[3], math.floor(alpha)))
            nvgFill(vg)
            -- 点辉光
            nvgBeginPath(vg)
            nvgCircle(vg, x + 12 + gOff, msgY + 5, 4)
            nvgFillPaint(vg, nvgRadialGradient(vg, x + 12 + gOff, msgY + 5, 0, 4,
                nvgRGBA(dotCol[1], dotCol[2], dotCol[3], math.floor(alpha * 0.15)),
                nvgRGBA(dotCol[1], dotCol[2], dotCol[3], 0)))
            nvgFill(vg)

            -- 消息文字
            nvgFillColor(vg, nvgRGBA(msg.col[1], msg.col[2], msg.col[3], math.floor(alpha)))
            nvgText(vg, x + 20 + gOff, msgY, msg.txt, nil)
        end
    end

    nvgRestore(vg)

    -- D4增强：水平信号干扰纹（质感）
    nvgSave(vg)
    nvgIntersectScissor(vg, x + 2, y + 18, w - 4, h - 22)
    local intT = math.floor(globalTime * 8)
    for li = 1, 5 do
        local ly = y + 18 + hash(li * 419 + intT) * (h - 26)
        local lw = 20 + hash(li * 431 + intT) * 60
        local lx = x + hash(li * 443 + intT) * (w - lw)
        nvgBeginPath(vg)
        nvgRect(vg, lx, ly, lw, 0.5)
        nvgFillColor(vg, nvgRGBA(C.neonGreen[1], C.neonGreen[2], C.neonGreen[3],
            4 + math.floor(hash(li * 457 + intT) * 8)))
        nvgFill(vg)
    end
    nvgRestore(vg)

    -- 底部分隔装饰线（电路风格）
    nvgBeginPath(vg)
    nvgMoveTo(vg, x + 10, y + h - 6)
    nvgLineTo(vg, x + 30, y + h - 6)
    nvgLineTo(vg, x + 35, y + h - 10)
    nvgLineTo(vg, x + 55, y + h - 10)
    nvgStrokeWidth(vg, 0.5)
    nvgStrokeColor(vg, nvgRGBA(C.neonGreen[1], C.neonGreen[2], C.neonGreen[3], 40))
    nvgStroke(vg)
end

-- ============================================================================
-- 武器面板（增强：武器轮廓图标+弹药分段+射击模式指示）
-- ============================================================================
function drawWeaponPanel(x, y, w, h)
    drawHoloPanel(x, y, w, h, C.neonPink)
    -- D3增强：面板底部散射光
    nvgBeginPath(vg)
    nvgEllipse(vg, x + w / 2, y + h + 8, w * 0.35, 5)
    nvgFillPaint(vg, nvgRadialGradient(vg, x + w / 2, y + h + 8, 0, w * 0.35,
        nvgRGBA(C.neonPink[1], C.neonPink[2], C.neonPink[3], 8),
        nvgRGBA(C.neonPink[1], C.neonPink[2], C.neonPink[3], 0)))
    nvgFill(vg)
    drawPanelLabel(x, y, "WEAPON", C.neonPink)

    if fontNormal < 0 then return end

    local px = x + 12
    local py = y + 20

    -- 武器名（增强辉光）
    drawNeonText(px, py, WEAPON.name, 14, C.neonPink)

    -- 射击模式 + 伤害类型
    nvgFontFaceId(vg, fontNormal)
    nvgFontSize(vg, 10)
    nvgTextAlign(vg, NVG_ALIGN_LEFT + NVG_ALIGN_TOP)
    nvgFillColor(vg, nvgRGBA(C.textDim[1], C.textDim[2], C.textDim[3], 180))
    nvgText(vg, px, py + 18, string.format("MODE: %s  //  %s", WEAPON.fireMode, WEAPON.dmgType), nil)

    -- 射击模式指示器（三个点）
    local modes = {"SEMI", "BURST", "AUTO"}
    local modeX = px + 140
    for mi, m in ipairs(modes) do
        nvgBeginPath(vg)
        nvgCircle(vg, modeX + (mi - 1) * 10, py + 24, 2.5)
        if m == WEAPON.fireMode then
            nvgFillColor(vg, nvgRGBA(C.neonPink[1], C.neonPink[2], C.neonPink[3], 230))
        else
            nvgFillColor(vg, nvgRGBA(C.neonPink[1], C.neonPink[2], C.neonPink[3], 40))
        end
        nvgFill(vg)
    end

    -- 弹药大数字（增强多层辉光）
    local ammoY = py + 38
    local ammoCol = (WEAPON.ammo <= 5) and C.neonRed or C.neonPink

    -- 第3层超大辉光
    nvgFontFaceId(vg, fontBold)
    nvgFontSize(vg, 40)
    nvgTextAlign(vg, NVG_ALIGN_LEFT + NVG_ALIGN_TOP)
    nvgFillColor(vg, nvgRGBA(ammoCol[1], ammoCol[2], ammoCol[3], 8))
    for dx = -3, 3 do
        for dy = -3, 3 do
            if math.abs(dx) + math.abs(dy) >= 3 then
                nvgText(vg, px + dx, ammoY + dy, tostring(WEAPON.ammo), nil)
            end
        end
    end
    -- 第2层辉光
    nvgFillColor(vg, nvgRGBA(ammoCol[1], ammoCol[2], ammoCol[3], 30))
    nvgText(vg, px - 1, ammoY - 1, tostring(WEAPON.ammo), nil)
    nvgText(vg, px + 1, ammoY + 1, tostring(WEAPON.ammo), nil)
    -- 主文字
    local awr = math.min(255, ammoCol[1] + 80)
    local awg = math.min(255, ammoCol[2] + 80)
    local awb = math.min(255, ammoCol[3] + 80)
    nvgFillColor(vg, nvgRGBA(awr, awg, awb, 250))
    nvgText(vg, px, ammoY, tostring(WEAPON.ammo), nil)

    -- /max
    nvgFontSize(vg, 14)
    nvgFillColor(vg, nvgRGBA(C.textDim[1], C.textDim[2], C.textDim[3], 160))
    nvgText(vg, px + 55, ammoY + 18, string.format("/ %d", WEAPON.ammoMax), nil)

    -- 弹药分段条（每颗子弹一个小段）
    local segTotal = WEAPON.ammoMax
    local segW = (w - 24) / segTotal
    local segY = ammoY + 55
    for i = 1, segTotal do
        nvgBeginPath(vg)
        nvgRect(vg, px + (i - 1) * segW + 0.5, segY, segW - 1, 5)
        if i <= WEAPON.ammo then
            nvgFillColor(vg, nvgRGBA(ammoCol[1], ammoCol[2], ammoCol[3], 200))
        else
            nvgFillColor(vg, nvgRGBA(ammoCol[1], ammoCol[2], ammoCol[3], 20))
        end
        nvgFill(vg)
    end
    -- 分段条辉光
    local ammoFillW = px + WEAPON.ammo * segW
    nvgBeginPath(vg)
    nvgRect(vg, px, segY - 3, WEAPON.ammo * segW, 11)
    nvgFillPaint(vg, nvgLinearGradient(vg, px, segY, ammoFillW, segY,
        nvgRGBA(ammoCol[1], ammoCol[2], ammoCol[3], 0),
        nvgRGBA(ammoCol[1], ammoCol[2], ammoCol[3], 15)))
    nvgFill(vg)

    -- 武器简笔轮廓（右上角，增强可见度）
    local gunX = x + w - 50
    local gunY = py
    -- 辉光层
    nvgStrokeWidth(vg, 2.5)
    nvgStrokeColor(vg, nvgRGBA(C.neonPink[1], C.neonPink[2], C.neonPink[3], 15))
    nvgBeginPath(vg)
    nvgMoveTo(vg, gunX, gunY + 7)
    nvgLineTo(vg, gunX + 30, gunY + 7)
    nvgLineTo(vg, gunX + 33, gunY + 5)
    nvgMoveTo(vg, gunX + 30, gunY + 7)
    nvgLineTo(vg, gunX + 33, gunY + 9)
    nvgStroke(vg)
    -- 主线
    nvgStrokeWidth(vg, 1.0)
    nvgStrokeColor(vg, nvgRGBA(C.neonPink[1], C.neonPink[2], C.neonPink[3], 80))
    -- 枪身
    nvgBeginPath(vg)
    nvgMoveTo(vg, gunX, gunY + 7)
    nvgLineTo(vg, gunX + 30, gunY + 7)
    nvgLineTo(vg, gunX + 33, gunY + 5)
    nvgMoveTo(vg, gunX + 30, gunY + 7)
    nvgLineTo(vg, gunX + 33, gunY + 9)
    -- 上护木
    nvgMoveTo(vg, gunX + 4, gunY + 5)
    nvgLineTo(vg, gunX + 22, gunY + 5)
    nvgStroke(vg)
    -- 握把
    nvgBeginPath(vg)
    nvgMoveTo(vg, gunX + 9, gunY + 7)
    nvgLineTo(vg, gunX + 7, gunY + 16)
    nvgLineTo(vg, gunX + 13, gunY + 16)
    nvgLineTo(vg, gunX + 11, gunY + 7)
    nvgStrokeWidth(vg, 0.8)
    nvgStroke(vg)
    -- 弹匣
    nvgBeginPath(vg)
    nvgRect(vg, gunX + 15, gunY + 9, 5, 6)
    nvgStroke(vg)
    -- 瞄准镜
    nvgBeginPath(vg)
    nvgRect(vg, gunX + 18, gunY + 2, 8, 3)
    nvgStrokeWidth(vg, 0.6)
    nvgStroke(vg)
end

-- ============================================================================
-- 准星（增强：多层旋转环+距离标记+威胁检测弧）
-- ============================================================================
function drawCrosshair(cx, cy)
    local size = 16
    local gap = 5
    local pulse = 1.0 + math.sin(globalTime * 3) * 0.12

    -- 最外层威胁检测弧
    local arcR = size * 2.5
    nvgBeginPath(vg)
    nvgArc(vg, cx, cy, arcR, math.rad(-30) + globalTime * 0.3, math.rad(30) + globalTime * 0.3, 2)
    nvgStrokeWidth(vg, 0.5)
    nvgStrokeColor(vg, nvgRGBA(C.neonCyan[1], C.neonCyan[2], C.neonCyan[3], 40))
    nvgStroke(vg)
    nvgBeginPath(vg)
    nvgArc(vg, cx, cy, arcR, math.rad(150) + globalTime * 0.3, math.rad(210) + globalTime * 0.3, 2)
    nvgStrokeWidth(vg, 0.5)
    nvgStrokeColor(vg, nvgRGBA(C.neonCyan[1], C.neonCyan[2], C.neonCyan[3], 40))
    nvgStroke(vg)

    -- 外圈辉光
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy, size * 2.2)
    nvgFillPaint(vg, nvgRadialGradient(vg, cx, cy, 0, size * 2.2,
        nvgRGBA(C.neonCyan[1], C.neonCyan[2], C.neonCyan[3], 6),
        nvgRGBA(C.neonCyan[1], C.neonCyan[2], C.neonCyan[3], 0)))
    nvgFill(vg)

    -- 十字线
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx - size * pulse, cy); nvgLineTo(vg, cx - gap, cy)
    nvgMoveTo(vg, cx + gap, cy); nvgLineTo(vg, cx + size * pulse, cy)
    nvgMoveTo(vg, cx, cy - size * pulse); nvgLineTo(vg, cx, cy - gap)
    nvgMoveTo(vg, cx, cy + gap); nvgLineTo(vg, cx, cy + size * pulse)
    nvgStrokeWidth(vg, 1.5)
    nvgStrokeColor(vg, nvgRGBA(C.neonCyan[1], C.neonCyan[2], C.neonCyan[3], 210))
    nvgStroke(vg)

    -- 十字线末端小横杠
    local tickLen = 3
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx - size * pulse, cy - tickLen); nvgLineTo(vg, cx - size * pulse, cy + tickLen)
    nvgMoveTo(vg, cx + size * pulse, cy - tickLen); nvgLineTo(vg, cx + size * pulse, cy + tickLen)
    nvgMoveTo(vg, cx - tickLen, cy - size * pulse); nvgLineTo(vg, cx + tickLen, cy - size * pulse)
    nvgMoveTo(vg, cx - tickLen, cy + size * pulse); nvgLineTo(vg, cx + tickLen, cy + size * pulse)
    nvgStrokeWidth(vg, 1.0)
    nvgStrokeColor(vg, nvgRGBA(C.neonCyan[1], C.neonCyan[2], C.neonCyan[3], 160))
    nvgStroke(vg)

    -- 中心点
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy, 1.8)
    nvgFillColor(vg, nvgRGBA(255, 255, 255, 230))
    nvgFill(vg)

    -- 旋转菱形（内层）
    nvgSave(vg)
    nvgTranslate(vg, cx, cy)
    nvgRotate(vg, globalTime * 0.6)
    local d1 = size + 4
    nvgBeginPath(vg)
    nvgMoveTo(vg, 0, -d1); nvgLineTo(vg, d1, 0); nvgLineTo(vg, 0, d1); nvgLineTo(vg, -d1, 0)
    nvgClosePath(vg)
    nvgStrokeWidth(vg, 0.8)
    nvgStrokeColor(vg, nvgRGBA(C.neonCyan[1], C.neonCyan[2], C.neonCyan[3], 70))
    nvgStroke(vg)
    nvgRestore(vg)

    -- 反向旋转外层菱形
    nvgSave(vg)
    nvgTranslate(vg, cx, cy)
    nvgRotate(vg, -globalTime * 0.35)
    local d2 = size + 10
    nvgBeginPath(vg)
    nvgMoveTo(vg, 0, -d2); nvgLineTo(vg, d2, 0); nvgLineTo(vg, 0, d2); nvgLineTo(vg, -d2, 0)
    nvgClosePath(vg)
    nvgStrokeWidth(vg, 0.4)
    nvgStrokeColor(vg, nvgRGBA(C.neonCyan[1], C.neonCyan[2], C.neonCyan[3], 35))
    nvgStroke(vg)
    nvgRestore(vg)

    -- D7增强：脉冲呼吸环（扩散-消隐循环）
    local pulseT = math.fmod(globalTime * 0.8, 1.0)
    local pulseR = size * (1.5 + pulseT * 1.5)
    local pulseA = math.floor(40 * (1 - pulseT))
    if pulseA > 2 then
        nvgBeginPath(vg)
        nvgCircle(vg, cx, cy, pulseR)
        nvgStrokeWidth(vg, 0.6)
        nvgStrokeColor(vg, nvgRGBA(C.neonCyan[1], C.neonCyan[2], C.neonCyan[3], pulseA))
        nvgStroke(vg)
    end
end

-- ============================================================================
-- 目标检测框（修复标签+增强视觉）
-- ============================================================================
function drawTargetBox(W, H)
    local tx = W * 0.52 + math.sin(globalTime * 0.4) * 35
    local ty = H * 0.3 + math.cos(globalTime * 0.3) * 25
    local tw, th = 90, 70

    local blink = math.sin(globalTime * 4) > 0

    -- 目标框内半透明填充
    nvgBeginPath(vg)
    nvgRect(vg, tx, ty, tw, th)
    nvgFillColor(vg, nvgRGBA(C.neonRed[1], C.neonRed[2], C.neonRed[3], 5))
    nvgFill(vg)

    -- 角标记
    local cm = 14
    nvgStrokeWidth(vg, 1.8)
    local tCol = blink and C.neonRed or C.neonYellow
    nvgStrokeColor(vg, nvgRGBA(tCol[1], tCol[2], tCol[3], 200))

    local corners = {
        {tx, ty, tx + cm, ty, tx, ty + cm},
        {tx + tw, ty, tx + tw - cm, ty, tx + tw, ty + cm},
        {tx, ty + th, tx + cm, ty + th, tx, ty + th - cm},
        {tx + tw, ty + th, tx + tw - cm, ty + th, tx + tw, ty + th - cm},
    }
    for _, c in ipairs(corners) do
        nvgBeginPath(vg)
        nvgMoveTo(vg, c[3], c[4]); nvgLineTo(vg, c[1], c[2]); nvgLineTo(vg, c[5], c[6])
        nvgStroke(vg)
    end

    -- 角点辉光
    for _, c in ipairs(corners) do
        nvgBeginPath(vg)
        nvgCircle(vg, c[1], c[2], 4)
        nvgFillPaint(vg, nvgRadialGradient(vg, c[1], c[2], 0, 4,
            nvgRGBA(tCol[1], tCol[2], tCol[3], 25),
            nvgRGBA(tCol[1], tCol[2], tCol[3], 0)))
        nvgFill(vg)
    end

    -- 目标标签（上方两行，避免重叠）
    if fontNormal >= 0 then
        -- 第一行：类型 + 等级
        nvgFontFaceId(vg, fontBold)
        nvgFontSize(vg, 9)
        nvgTextAlign(vg, NVG_ALIGN_LEFT + NVG_ALIGN_BOTTOM)
        nvgFillColor(vg, nvgRGBA(tCol[1], tCol[2], tCol[3], 220))
        nvgText(vg, tx, ty - 14, "HOSTILE // LVL 38", nil)

        -- 第二行：距离 + 威胁等级
        local dist = 42 + math.floor(math.sin(globalTime * 0.2) * 5)
        nvgFontFaceId(vg, fontNormal)
        nvgFontSize(vg, 8)
        nvgTextAlign(vg, NVG_ALIGN_LEFT + NVG_ALIGN_BOTTOM)
        nvgFillColor(vg, nvgRGBA(C.neonYellow[1], C.neonYellow[2], C.neonYellow[3], 200))
        nvgText(vg, tx, ty - 3, string.format("DIST: %dm  //  THREAT: HIGH", dist), nil)

        -- 右侧HP条（目标血量）
        local thpW = tw * 0.5
        local thpH = 3
        local thpX = tx + tw - thpW
        local thpY = ty - 6
        local thpPct = 0.65 + math.sin(globalTime * 0.8) * 0.05
        nvgBeginPath(vg)
        nvgRect(vg, thpX, thpY, thpW, thpH)
        nvgFillColor(vg, nvgRGBA(30, 15, 20, 180))
        nvgFill(vg)
        nvgBeginPath(vg)
        nvgRect(vg, thpX, thpY, thpW * thpPct, thpH)
        nvgFillColor(vg, nvgRGBA(tCol[1], tCol[2], tCol[3], 200))
        nvgFill(vg)
    end

    -- 水平扫描线
    if blink then
        local scanY2 = ty + math.fmod(globalTime * 80, th)
        nvgBeginPath(vg)
        nvgMoveTo(vg, tx, scanY2); nvgLineTo(vg, tx + tw, scanY2)
        nvgStrokeWidth(vg, 0.5)
        nvgStrokeColor(vg, nvgRGBA(tCol[1], tCol[2], tCol[3], 60))
        nvgStroke(vg)
    end

    -- 中心十字
    local tcx, tcy = tx + tw / 2, ty + th / 2
    nvgBeginPath(vg)
    nvgMoveTo(vg, tcx - 5, tcy); nvgLineTo(vg, tcx + 5, tcy)
    nvgMoveTo(vg, tcx, tcy - 5); nvgLineTo(vg, tcx, tcy + 5)
    nvgStrokeWidth(vg, 0.5)
    nvgStrokeColor(vg, nvgRGBA(tCol[1], tCol[2], tCol[3], 80))
    nvgStroke(vg)
end

-- ============================================================================
-- 警告指示器（D5 补充：左右屏幕边缘三角警告）
-- ============================================================================
function drawWarningIndicators(W, H)
    -- 左下角警告三角图标
    local wx, wy = 24, H - 14
    local flash = math.sin(globalTime * 5) > 0.3

    if flash then
        -- 三角形
        nvgBeginPath(vg)
        nvgMoveTo(vg, wx, wy - 7)
        nvgLineTo(vg, wx + 7, wy + 3)
        nvgLineTo(vg, wx - 7, wy + 3)
        nvgClosePath(vg)
        nvgStrokeWidth(vg, 1.0)
        nvgStrokeColor(vg, nvgRGBA(C.neonYellow[1], C.neonYellow[2], C.neonYellow[3], 180))
        nvgStroke(vg)
        -- 感叹号
        nvgBeginPath(vg)
        nvgMoveTo(vg, wx, wy - 4); nvgLineTo(vg, wx, wy)
        nvgStrokeWidth(vg, 1.5)
        nvgStrokeColor(vg, nvgRGBA(C.neonYellow[1], C.neonYellow[2], C.neonYellow[3], 200))
        nvgStroke(vg)
        nvgBeginPath(vg)
        nvgCircle(vg, wx, wy + 2, 0.8)
        nvgFillColor(vg, nvgRGBA(C.neonYellow[1], C.neonYellow[2], C.neonYellow[3], 200))
        nvgFill(vg)
    end

    -- 右上角小十字准星图标
    local rx, ry = W - 24, 36
    nvgBeginPath(vg)
    nvgMoveTo(vg, rx - 4, ry); nvgLineTo(vg, rx + 4, ry)
    nvgMoveTo(vg, rx, ry - 4); nvgLineTo(vg, rx, ry + 4)
    nvgStrokeWidth(vg, 0.6)
    nvgStrokeColor(vg, nvgRGBA(C.neonPink[1], C.neonPink[2], C.neonPink[3], 60))
    nvgStroke(vg)
    nvgBeginPath(vg)
    nvgCircle(vg, rx, ry, 6)
    nvgStrokeColor(vg, nvgRGBA(C.neonPink[1], C.neonPink[2], C.neonPink[3], 30))
    nvgStroke(vg)

    -- D8增强：右下角数据读数
    if fontNormal >= 0 then
        nvgFontFaceId(vg, fontNormal)
        nvgFontSize(vg, 7)
        nvgTextAlign(vg, NVG_ALIGN_RIGHT + NVG_ALIGN_BOTTOM)
        nvgFillColor(vg, nvgRGBA(C.textDim[1], C.textDim[2], C.textDim[3], 80))
        local fps = math.floor(55 + math.sin(globalTime * 1.5) * 5)
        nvgText(vg, W - 8, H - 4, string.format("FPS:%d  GPU:42%%  VRAM:6.2G", fps), nil)
    end

    -- D8增强：左侧中段竖向装饰刻度尺
    local rulerX = 8
    local rulerY0 = H * 0.35
    local rulerH = H * 0.3
    nvgBeginPath(vg)
    nvgMoveTo(vg, rulerX, rulerY0); nvgLineTo(vg, rulerX, rulerY0 + rulerH)
    nvgStrokeWidth(vg, 0.4)
    nvgStrokeColor(vg, nvgRGBA(C.neonCyan[1], C.neonCyan[2], C.neonCyan[3], 25))
    nvgStroke(vg)
    for i = 0, 10 do
        local rty = rulerY0 + rulerH * i / 10
        local tickW = (i % 5 == 0) and 5 or 2.5
        nvgBeginPath(vg)
        nvgMoveTo(vg, rulerX, rty); nvgLineTo(vg, rulerX + tickW, rty)
        nvgStrokeWidth(vg, (i % 5 == 0) and 0.6 or 0.3)
        nvgStrokeColor(vg, nvgRGBA(C.neonCyan[1], C.neonCyan[2], C.neonCyan[3], 35))
        nvgStroke(vg)
    end

    -- D7增强：右侧中段呼吸脉冲点（3个垂直排列）
    for i = 1, 3 do
        local pdy = H * 0.35 + (i - 1) * 25
        local pdx = W - 10
        local pAlpha = math.floor(30 + 50 * math.abs(math.sin(globalTime * 2 + i * 1.2)))
        nvgBeginPath(vg)
        nvgCircle(vg, pdx, pdy, 2)
        nvgFillColor(vg, nvgRGBA(C.neonPink[1], C.neonPink[2], C.neonPink[3], pAlpha))
        nvgFill(vg)
        nvgBeginPath(vg)
        nvgCircle(vg, pdx, pdy, 5)
        nvgFillPaint(vg, nvgRadialGradient(vg, pdx, pdy, 0, 5,
            nvgRGBA(C.neonPink[1], C.neonPink[2], C.neonPink[3], math.floor(pAlpha * 0.25)),
            nvgRGBA(C.neonPink[1], C.neonPink[2], C.neonPink[3], 0)))
        nvgFill(vg)
    end
end

-- ============================================================================
-- 故障覆盖层
-- ============================================================================
function drawGlitchOverlay(W, H)
    if glitchIntensity <= 0.01 then return end
    local gi = glitchIntensity

    -- RGB 偏移条带
    local bandCount = math.floor(4 + gi * 10)
    for i = 1, bandCount do
        local by = hash(i * 17 + math.floor(globalTime * 50)) * H
        local bh = 1 + hash(i * 31 + math.floor(globalTime * 30)) * 5
        local offsetX = (hash(i * 53 + math.floor(globalTime * 40)) - 0.5) * 16 * gi

        nvgBeginPath(vg)
        nvgRect(vg, offsetX, by, W, bh)
        nvgFillColor(vg, nvgRGBA(255, 0, 0, math.floor(35 * gi)))
        nvgFill(vg)

        nvgBeginPath(vg)
        nvgRect(vg, -offsetX, by + 1, W, bh)
        nvgFillColor(vg, nvgRGBA(0, 255, 255, math.floor(30 * gi)))
        nvgFill(vg)
    end

    -- 噪点行
    for i = 1, math.floor(gi * 8) do
        local ny = hash(i * 77 + math.floor(globalTime * 60)) * H
        local nw = 30 + hash(i * 89 + math.floor(globalTime * 45)) * 120
        local nx = hash(i * 101 + math.floor(globalTime * 55)) * (W - nw)
        nvgBeginPath(vg)
        nvgRect(vg, nx, ny, nw, 1)
        nvgFillColor(vg, nvgRGBA(200, 220, 255, math.floor(55 * gi)))
        nvgFill(vg)
    end

    -- 全屏闪烁
    if gi > 0.7 then
        nvgBeginPath(vg)
        nvgRect(vg, 0, 0, W, H)
        nvgFillColor(vg, nvgRGBA(200, 220, 255, math.floor(12 * gi)))
        nvgFill(vg)
    end
end

-- ============================================================================
-- 暗角（增强：色彩暗角）
-- ============================================================================
function drawVignette(W, H)
    local vw = W * 0.3
    local vh = H * 0.3
    local va = 130

    -- 左（偏蓝）
    nvgBeginPath(vg)
    nvgRect(vg, 0, 0, vw, H)
    nvgFillPaint(vg, nvgLinearGradient(vg, 0, 0, vw, 0,
        nvgRGBA(0, 5, 15, va), nvgRGBA(0, 0, 0, 0)))
    nvgFill(vg)
    -- 右（偏紫）
    nvgBeginPath(vg)
    nvgRect(vg, W - vw, 0, vw, H)
    nvgFillPaint(vg, nvgLinearGradient(vg, W - vw, 0, W, 0,
        nvgRGBA(0, 0, 0, 0), nvgRGBA(10, 0, 15, va)))
    nvgFill(vg)
    -- 上
    nvgBeginPath(vg)
    nvgRect(vg, 0, 0, W, vh)
    nvgFillPaint(vg, nvgLinearGradient(vg, 0, 0, 0, vh,
        nvgRGBA(0, 0, 5, va), nvgRGBA(0, 0, 0, 0)))
    nvgFill(vg)
    -- 下
    nvgBeginPath(vg)
    nvgRect(vg, 0, H - vh, W, vh)
    nvgFillPaint(vg, nvgLinearGradient(vg, 0, H - vh, 0, H,
        nvgRGBA(0, 0, 0, 0), nvgRGBA(0, 3, 10, va)))
    nvgFill(vg)
end
