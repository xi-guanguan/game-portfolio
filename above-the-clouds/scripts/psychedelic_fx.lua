-- ============================================================================
-- psychedelic_fx.lua  —  渐进式超现实视觉特效系统
-- 3100万分起，佛光逐渐变得光怪陆离 → 抽象 → 诡异 → 超现实（3300万达到极限）
-- 安全：所有动画频率 ≤ 2Hz，无闪烁，无快速交替高对比，避免光敏癫痫
-- ============================================================================

local M = {}

-- ── 配置 ──────────────────────────────────────────────────────────────────
local SCORE_START    = 31000000  -- 3100万：佛光开始
local SCORE_PHASE2   = 31300000  -- 3130万：+呼吸暗角
local SCORE_PHASE3   = 31600000  -- 3160万：+3方案轮换
local SCORE_PHASE4   = 32000000  -- 3200万：+7方案
local SCORE_PHASE5   = 32400000  -- 3240万：+双叠加
local SCORE_PHASE6   = 32700000  -- 3270万：+三叠混沌
local SCORE_MAX      = 33000000  -- 3300万：极限强度

-- 全局状态
local fxTime = 0

-- 方案轮换
local schemeCycleDur = 30  -- 每个方案持续30秒（比之前18秒更持久）

-- ── 辅助 ──────────────────────────────────────────────────────────────────

--- HSV → RGB (h:0~360, s:0~1, v:0~1)  →  r,g,b: 0~255
local function HSV(h, s, v)
    h = h % 360
    local c = v * s
    local x = c * (1 - math.abs((h / 60) % 2 - 1))
    local m = v - c
    local r, g, b
    if h < 60 then r,g,b = c,x,0
    elseif h < 120 then r,g,b = x,c,0
    elseif h < 180 then r,g,b = 0,c,x
    elseif h < 240 then r,g,b = 0,x,c
    elseif h < 300 then r,g,b = x,0,c
    else r,g,b = c,0,x end
    return math.floor((r+m)*255), math.floor((g+m)*255), math.floor((b+m)*255)
end

local function smoothstep(t)
    t = math.max(0, math.min(1, t))
    return t * t * (3 - 2 * t)
end

local function getPhase(score)
    if score < SCORE_START then return 0 end
    if score < SCORE_PHASE2 then return 1 end
    if score < SCORE_PHASE3 then return 2 end
    if score < SCORE_PHASE4 then return 3 end
    if score < SCORE_PHASE5 then return 4 end
    if score < SCORE_PHASE6 then return 5 end
    return 6
end

local function phaseProgress(score, phase)
    local thresholds = { SCORE_START, SCORE_PHASE2, SCORE_PHASE3, SCORE_PHASE4, SCORE_PHASE5, SCORE_PHASE6, SCORE_MAX }
    local lo = thresholds[phase] or SCORE_START
    local hi = thresholds[phase + 1] or SCORE_MAX
    return math.min(1.0, math.max(0, (score - lo) / (hi - lo)))
end

local function globalIntensity(score)
    if score < SCORE_START then return 0 end
    return math.min(1.0, (score - SCORE_START) / (SCORE_MAX - SCORE_START))
end

-- ============================================================================
-- 基础特效（始终叠加，不参与轮换）
-- ============================================================================

-- ── Phase 1: 色相漂移 ─────────────────────────────────────────────────────
local function drawBase_HueShift(ctx, w, h, score, t)
    local prog = phaseProgress(score, 1)
    local intensity = smoothstep(prog) * 0.15

    local hue = (t * 20) % 360
    local r, g, b = HSV(hue, 0.6, 1.0)

    nvgBeginPath(ctx)
    nvgRect(ctx, 0, 0, w, h)
    nvgFillColor(ctx, nvgRGBA(r, g, b, math.floor(255 * intensity)))
    nvgFill(ctx)
end

-- ── Phase 2: 呼吸暗角 ────────────────────────────────────────────────────
local function drawBase_BreathingVignette(ctx, w, h, score, t)
    local prog = phaseProgress(score, 2)
    local intensity = smoothstep(prog)

    local breathe = math.sin(t * 0.8 * math.pi) * 0.5 + 0.5
    local vigAlpha = math.floor((0.3 + 0.25 * breathe) * intensity * 255)

    local cx, cy = w / 2, h / 2
    local outerR = math.sqrt(cx * cx + cy * cy)
    local innerR = outerR * (0.4 - 0.1 * breathe)

    local hue = (t * 15 + 180) % 360
    local vr, vg, vb = HSV(hue, 0.7, 0.15)

    local grad = nvgRadialGradient(ctx, cx, cy, innerR, outerR,
        nvgRGBA(vr, vg, vb, 0),
        nvgRGBA(vr, vg, vb, vigAlpha))
    nvgBeginPath(ctx)
    nvgRect(ctx, 0, 0, w, h)
    nvgFillPaint(ctx, grad)
    nvgFill(ctx)
end

-- ============================================================================
-- 轮换方案库（Phase 3+ 从中抽取）
-- ============================================================================

-- ── S1: 万花筒光芒 ──────────────────────────────────────────────────────
local function drawScheme_Kaleidoscope(ctx, w, h, score, t, gi)
    local cx, cy = w / 2, h * 0.12

    local numRays = 8 + math.floor(gi * 8)
    local rayLen = math.max(w, h) * (0.6 + 0.4 * gi)
    local baseAngle = t * 0.3

    nvgSave(ctx)
    nvgTranslate(ctx, cx, cy)

    for i = 1, numRays do
        local angle = baseAngle + (i / numRays) * math.pi * 2
        local hue = ((i / numRays) * 360 + t * 25) % 360
        local r, g, b = HSV(hue, 0.5 + 0.3 * gi, 1.0)
        local alpha = math.floor(30 * gi * (0.5 + 0.5 * math.sin(t * 0.6 + i)))

        local halfWidth = (6 + 10 * gi) * (0.5 + 0.5 * math.sin(t * 0.4 + i * 0.7))
        local cosA, sinA = math.cos(angle), math.sin(angle)
        local perpX, perpY = -sinA, cosA

        nvgBeginPath(ctx)
        nvgMoveTo(ctx, 0, 0)
        nvgLineTo(ctx, cosA * rayLen + perpX * halfWidth, sinA * rayLen + perpY * halfWidth)
        nvgLineTo(ctx, cosA * rayLen - perpX * halfWidth, sinA * rayLen - perpY * halfWidth)
        nvgClosePath(ctx)
        nvgFillColor(ctx, nvgRGBA(r, g, b, alpha))
        nvgFill(ctx)
    end

    nvgRestore(ctx)
end

-- ── S2: 同心波纹 ────────────────────────────────────────────────────────
local function drawScheme_Ripples(ctx, w, h, score, t, gi)
    local cx, cy = w / 2, h / 2

    local numRings = 3 + math.floor(gi * 4)
    local maxR = math.max(w, h) * 0.8

    for i = 1, numRings do
        local phase = (t * 0.15 + (i - 1) / numRings) % 1.0
        local ringR = phase * maxR
        local ringAlpha = math.floor(50 * gi * (1 - phase))

        local hue = ((i * 60) + t * 20) % 360
        local r, g, b = HSV(hue, 0.6, 0.9)

        nvgBeginPath(ctx)
        nvgCircle(ctx, cx, cy, ringR)
        nvgStrokeColor(ctx, nvgRGBA(r, g, b, ringAlpha))
        nvgStrokeWidth(ctx, 2 + 4 * gi * (1 - phase))
        nvgStroke(ctx)
    end

    -- 色差偏移
    if gi > 0.3 then
        local shiftAmt = 2 + 3 * gi
        local shiftAlpha = math.floor(20 * gi)

        nvgBeginPath(ctx)
        nvgRect(ctx, shiftAmt, 0, w, h)
        nvgFillColor(ctx, nvgRGBA(255, 0, 0, shiftAlpha))
        nvgFill(ctx)

        nvgBeginPath(ctx)
        nvgRect(ctx, -shiftAmt, 0, w, h)
        nvgFillColor(ctx, nvgRGBA(0, 0, 255, shiftAlpha))
        nvgFill(ctx)
    end
end

-- ── S3: 螺旋星云 ────────────────────────────────────────────────────────
-- 从中心向外展开的对数螺旋线，像银河旋臂
local function drawScheme_SpiralNebula(ctx, w, h, score, t, gi)
    local cx, cy = w / 2, h * 0.15
    local numArms = 3 + math.floor(gi * 3)  -- 3~6条旋臂
    local maxR = math.max(w, h) * 0.9
    local rotSpeed = t * 0.15  -- 极慢旋转

    nvgSave(ctx)
    nvgTranslate(ctx, cx, cy)

    for arm = 1, numArms do
        local armOffset = (arm / numArms) * math.pi * 2
        local armHue = (arm * 60 + t * 12) % 360

        -- 每条旋臂由一串圆点组成
        local dots = 20 + math.floor(gi * 20)
        for d = 1, dots do
            local progress = d / dots  -- 0~1 从中心到外
            local angle = armOffset + rotSpeed + progress * math.pi * 3  -- 螺旋3圈
            local radius = progress * maxR
            local dotR = (2 + 6 * (1 - progress)) * gi  -- 内大外小

            local dx = math.cos(angle) * radius
            local dy = math.sin(angle) * radius

            local hue = (armHue + progress * 120) % 360
            local r, g, b = HSV(hue, 0.6, 0.9)
            local alpha = math.floor(40 * gi * (1 - progress * 0.7))

            -- 带 glow 的点
            local glow = nvgRadialGradient(ctx, dx, dy, dotR * 0.2, dotR * 2.5,
                nvgRGBA(r, g, b, alpha),
                nvgRGBA(r, g, b, 0))
            nvgBeginPath(ctx)
            nvgRect(ctx, dx - dotR * 2.5, dy - dotR * 2.5, dotR * 5, dotR * 5)
            nvgFillPaint(ctx, glow)
            nvgFill(ctx)
        end
    end

    nvgRestore(ctx)
end

-- ── S4: 莫比乌斯环 ──────────────────────────────────────────────────────
-- 交错的椭圆弧线编织成莫比乌斯式的循环
local function drawScheme_MoebiusRings(ctx, w, h, score, t, gi)
    local cx, cy = w / 2, h / 2
    local numRings = 4 + math.floor(gi * 4)
    local baseR = math.min(w, h) * 0.3

    nvgSave(ctx)
    nvgTranslate(ctx, cx, cy)

    for i = 1, numRings do
        local ringPhase = (i / numRings) * math.pi + t * 0.2
        local tiltX = math.sin(ringPhase) * 0.6  -- 模拟3D倾斜
        local tiltY = math.cos(ringPhase * 0.7 + 0.5)
        local ringR = baseR * (0.5 + 0.5 * math.abs(tiltY))

        local hue = (i * 45 + t * 18) % 360
        local r, g, b = HSV(hue, 0.5, 0.85)
        local alpha = math.floor(35 * gi * (0.4 + 0.6 * math.abs(tiltY)))

        nvgSave(ctx)
        nvgScale(ctx, 1.0, 0.4 + 0.6 * math.abs(tiltY))  -- 挤压成椭圆
        nvgRotate(ctx, ringPhase * 0.5)

        nvgBeginPath(ctx)
        nvgCircle(ctx, 0, 0, ringR)
        nvgStrokeColor(ctx, nvgRGBA(r, g, b, alpha))
        nvgStrokeWidth(ctx, 2 + 2 * gi)
        nvgStroke(ctx)

        nvgRestore(ctx)
    end

    nvgRestore(ctx)
end

-- ── S5: 棱镜折射 ────────────────────────────────────────────────────────
-- 光束穿过棱镜后分裂成彩虹色的扇形
local function drawScheme_PrismRefraction(ctx, w, h, score, t, gi)
    local px, py = w * 0.5, h * 0.08  -- 棱镜位置（佛光处）

    -- 入射光束（白色渐淡）
    local beamAlpha = math.floor(20 * gi)
    nvgBeginPath(ctx)
    nvgMoveTo(ctx, px, 0)
    nvgLineTo(ctx, px - 15, py)
    nvgLineTo(ctx, px + 15, py)
    nvgClosePath(ctx)
    nvgFillColor(ctx, nvgRGBA(255, 255, 230, beamAlpha))
    nvgFill(ctx)

    -- 棱镜三角形
    local prismSize = 20 + 10 * gi
    nvgBeginPath(ctx)
    nvgMoveTo(ctx, px, py - prismSize * 0.5)
    nvgLineTo(ctx, px + prismSize * 0.5, py + prismSize * 0.5)
    nvgLineTo(ctx, px - prismSize * 0.5, py + prismSize * 0.5)
    nvgClosePath(ctx)
    nvgFillColor(ctx, nvgRGBA(200, 220, 255, math.floor(25 * gi)))
    nvgFill(ctx)
    nvgStrokeColor(ctx, nvgRGBA(220, 230, 255, math.floor(40 * gi)))
    nvgStrokeWidth(ctx, 1.5)
    nvgStroke(ctx)

    -- 折射后的彩虹光束扇形
    local numBands = 7
    local spread = math.pi * (0.3 + 0.2 * gi)  -- 扇形展开角度
    local startAngle = math.pi * 0.5 - spread * 0.5  -- 居中向下
    local rayLen = math.max(w, h) * (0.7 + 0.3 * gi)

    -- 动态摆动
    local swing = math.sin(t * 0.3) * 0.15 * gi

    nvgSave(ctx)
    nvgTranslate(ctx, px, py + prismSize * 0.5)

    for i = 1, numBands do
        local bandT = (i - 1) / (numBands - 1)  -- 0~1
        local angle = startAngle + bandT * spread + swing
        local hue = bandT * 300  -- 红→紫
        local r, g, b = HSV(hue, 0.8, 1.0)
        local alpha = math.floor(25 * gi * (0.6 + 0.4 * math.sin(t * 0.5 + i)))

        local halfW = 4 + 3 * gi
        local cosA, sinA = math.cos(angle), math.sin(angle)
        local perpX, perpY = -sinA, cosA

        nvgBeginPath(ctx)
        nvgMoveTo(ctx, 0, 0)
        nvgLineTo(ctx, cosA * rayLen + perpX * halfW, sinA * rayLen + perpY * halfW)
        nvgLineTo(ctx, cosA * rayLen - perpX * halfW, sinA * rayLen - perpY * halfW)
        nvgClosePath(ctx)
        nvgFillColor(ctx, nvgRGBA(r, g, b, alpha))
        nvgFill(ctx)
    end

    nvgRestore(ctx)
end

-- ── S6: 量子涟漪 ────────────────────────────────────────────────────────
-- 多个中心的同心圆彼此干涉，产生复杂的波纹图案
local function drawScheme_QuantumRipples(ctx, w, h, score, t, gi)
    -- 2~4个波源，缓慢移动
    local numSources = 2 + math.floor(gi * 2)

    for src = 1, numSources do
        local seed = src * 2.618  -- 黄金比
        local sx = w * (0.2 + 0.6 * (math.sin(t * 0.07 * src + seed) * 0.5 + 0.5))
        local sy = h * (0.15 + 0.5 * (math.cos(t * 0.06 * src + seed * 1.3) * 0.5 + 0.5))

        local numRings = 4 + math.floor(gi * 3)
        local maxR = math.min(w, h) * 0.6

        for i = 1, numRings do
            local phase = (t * 0.12 + (i - 1) / numRings + src * 0.17) % 1.0
            local ringR = phase * maxR
            local ringAlpha = math.floor(30 * gi * (1 - phase))

            local hue = (src * 90 + i * 40 + t * 15) % 360
            local r, g, b = HSV(hue, 0.5, 0.85)

            nvgBeginPath(ctx)
            nvgCircle(ctx, sx, sy, ringR)
            nvgStrokeColor(ctx, nvgRGBA(r, g, b, ringAlpha))
            nvgStrokeWidth(ctx, 1.5 + 2 * gi * (1 - phase))
            nvgStroke(ctx)
        end
    end
end

-- ── S7: 极光帷幕 ────────────────────────────────────────────────────────
-- 垂直的彩色光帘从上方垂落，像北极光
local function drawScheme_Aurora(ctx, w, h, score, t, gi)
    local numCurtains = 5 + math.floor(gi * 5)

    for i = 1, numCurtains do
        local seed = i * 97.3
        local baseX = (math.sin(t * 0.05 + seed) * 0.5 + 0.5) * w
        local waveAmp = 15 + 25 * gi
        local curtainH = h * (0.3 + 0.4 * gi)

        local hue = (seed * 3.7 + t * 8) % 360
        local r, g, b = HSV(hue, 0.6, 0.8)
        local alpha = math.floor(20 * gi * (0.5 + 0.5 * math.sin(t * 0.4 + seed)))

        -- 极光是一条弯曲的半透明带
        local segments = 12
        nvgBeginPath(ctx)
        for s = 0, segments do
            local sy = (s / segments) * curtainH
            local wave = math.sin(sy / curtainH * math.pi * 2 + t * 0.3 + seed) * waveAmp
            local px = baseX + wave
            if s == 0 then
                nvgMoveTo(ctx, px - 8, sy)
            else
                nvgLineTo(ctx, px - 8, sy)
            end
        end
        -- 回程（右侧）
        for s = segments, 0, -1 do
            local sy = (s / segments) * curtainH
            local wave = math.sin(sy / curtainH * math.pi * 2 + t * 0.3 + seed) * waveAmp
            local px = baseX + wave
            nvgLineTo(ctx, px + 8 + 4 * gi, sy)
        end
        nvgClosePath(ctx)

        -- 渐变填充（上亮下暗）
        local curtGrad = nvgLinearGradient(ctx, 0, 0, 0, curtainH,
            nvgRGBA(r, g, b, alpha),
            nvgRGBA(r, g, b, 0))
        nvgFillPaint(ctx, curtGrad)
        nvgFill(ctx)
    end
end

-- ── S8: 漂浮几何体 ──────────────────────────────────────────────────────
local function drawScheme_FloatingGeo(ctx, w, h, score, t, gi)
    local numShapes = 6 + math.floor(gi * 10)

    for i = 1, numShapes do
        local seed = i * 137.508
        local sx = (math.sin(t * 0.1 + seed) * 0.5 + 0.5) * w
        local sy = (math.cos(t * 0.08 + seed * 0.7) * 0.5 + 0.5) * h
        local sz = 15 + 30 * math.sin(seed * 0.3)
        local rot = t * 0.2 + seed

        local hue = (seed * 2.3 + t * 10) % 360
        local r, g, b = HSV(hue, 0.5, 0.8)
        local alpha = math.floor(40 * gi * (0.5 + 0.3 * math.sin(t * 0.5 + seed)))

        nvgSave(ctx)
        nvgTranslate(ctx, sx, sy)
        nvgRotate(ctx, rot)

        local shapeType = math.floor(seed) % 3
        nvgBeginPath(ctx)
        if shapeType == 0 then
            nvgMoveTo(ctx, 0, -sz)
            nvgLineTo(ctx, sz * 0.866, sz * 0.5)
            nvgLineTo(ctx, -sz * 0.866, sz * 0.5)
            nvgClosePath(ctx)
        elseif shapeType == 1 then
            nvgMoveTo(ctx, 0, -sz)
            nvgLineTo(ctx, sz * 0.6, 0)
            nvgLineTo(ctx, 0, sz)
            nvgLineTo(ctx, -sz * 0.6, 0)
            nvgClosePath(ctx)
        else
            nvgCircle(ctx, 0, 0, sz * 0.7)
        end

        if shapeType == 2 then
            nvgStrokeColor(ctx, nvgRGBA(r, g, b, alpha))
            nvgStrokeWidth(ctx, 1.5)
            nvgStroke(ctx)
        else
            nvgFillColor(ctx, nvgRGBA(r, g, b, alpha))
            nvgFill(ctx)
        end

        nvgRestore(ctx)
    end
end

-- ── S9: 空间扭曲网格 ───────────────────────────────────────────────────
local function drawScheme_WarpGrid(ctx, w, h, score, t, gi)
    local cols = 12
    local rows = 18
    local cellW = w / cols
    local cellH = h / rows
    local warpAmt = 8 + 12 * gi

    local lineAlpha = math.floor(25 * gi)

    for c = 0, cols do
        local baseX = c * cellW
        nvgBeginPath(ctx)
        for r = 0, rows do
            local baseY = r * cellH
            local warpX = math.sin(baseY / h * math.pi * 2 + t * 0.3 + c * 0.5) * warpAmt
            if r == 0 then
                nvgMoveTo(ctx, baseX + warpX, baseY)
            else
                nvgLineTo(ctx, baseX + warpX, baseY)
            end
        end
        local hue = (c / cols * 120 + t * 15) % 360
        local r, g, b = HSV(hue, 0.3, 0.7)
        nvgStrokeColor(ctx, nvgRGBA(r, g, b, lineAlpha))
        nvgStrokeWidth(ctx, 1)
        nvgStroke(ctx)
    end

    for r = 0, rows do
        local baseY = r * cellH
        nvgBeginPath(ctx)
        for c = 0, cols do
            local baseX = c * cellW
            local warpY = math.sin(baseX / w * math.pi * 2 + t * 0.25 + r * 0.4) * warpAmt
            if c == 0 then
                nvgMoveTo(ctx, baseX, baseY + warpY)
            else
                nvgLineTo(ctx, baseX, baseY + warpY)
            end
        end
        local hue = (r / rows * 120 + 60 + t * 15) % 360
        local lr, lg, lb = HSV(hue, 0.3, 0.7)
        nvgStrokeColor(ctx, nvgRGBA(lr, lg, lb, lineAlpha))
        nvgStrokeWidth(ctx, 1)
        nvgStroke(ctx)
    end
end

-- ── S10: 虚空之眼 ───────────────────────────────────────────────────────
local function drawScheme_VoidEye(ctx, w, h, score, t, gi)
    local cycleT = (t * 0.08) % 1.0
    local eyeVis = 0
    if cycleT > 0.35 and cycleT < 0.65 then
        eyeVis = smoothstep((cycleT - 0.35) / 0.15)
        if cycleT > 0.5 then
            eyeVis = smoothstep((0.65 - cycleT) / 0.15)
        end
    end

    if eyeVis < 0.01 then return end

    local alpha = math.floor(50 * gi * eyeVis)
    local cx = w * (0.3 + 0.4 * math.sin(t * 0.05))
    local cy = h * (0.3 + 0.2 * math.sin(t * 0.07 + 1.0))

    local eyeW = w * 0.35
    local eyeH = eyeW * 0.4

    nvgSave(ctx)
    nvgTranslate(ctx, cx, cy)
    nvgRotate(ctx, math.sin(t * 0.06) * 0.1)

    nvgBeginPath(ctx)
    nvgEllipse(ctx, 0, 0, eyeW, eyeH)
    local eyeGrad = nvgRadialGradient(ctx, 0, 0, eyeH * 0.3, eyeW,
        nvgRGBA(240, 230, 255, alpha),
        nvgRGBA(200, 180, 240, 0))
    nvgFillPaint(ctx, eyeGrad)
    nvgFill(ctx)

    local irisR = eyeH * 0.65
    local irisHue = (t * 30) % 360
    local ir, ig, ib = HSV(irisHue, 0.7, 0.8)
    nvgBeginPath(ctx)
    nvgCircle(ctx, 0, 0, irisR)
    local irisGrad = nvgRadialGradient(ctx, 0, 0, irisR * 0.3, irisR,
        nvgRGBA(ir, ig, ib, math.floor(alpha * 0.8)),
        nvgRGBA(ir, ig, ib, 0))
    nvgFillPaint(ctx, irisGrad)
    nvgFill(ctx)

    local pupilR = irisR * (0.3 + 0.1 * math.sin(t * 0.5))
    nvgBeginPath(ctx)
    nvgCircle(ctx, 0, 0, pupilR)
    nvgFillColor(ctx, nvgRGBA(10, 5, 20, math.floor(alpha * 1.2)))
    nvgFill(ctx)

    nvgBeginPath(ctx)
    nvgCircle(ctx, -irisR * 0.3, -irisR * 0.25, pupilR * 0.25)
    nvgFillColor(ctx, nvgRGBA(255, 255, 255, math.floor(alpha * 0.6)))
    nvgFill(ctx)

    nvgRestore(ctx)
end

-- ── S11: 蜂巢分形 ──────────────────────────────────────────────────────
local function drawScheme_Honeycomb(ctx, w, h, score, t, gi)
    local hexR = 25 + 10 * math.sin(t * 0.2)
    local hexH = hexR * math.sqrt(3)
    local cols = math.ceil(w / (hexR * 1.5)) + 2
    local rows = math.ceil(h / hexH) + 2

    nvgSave(ctx)
    nvgTranslate(ctx, w / 2, h / 2)
    nvgRotate(ctx, t * 0.04)
    nvgTranslate(ctx, -w / 2, -h / 2)

    for row = -1, rows do
        for col = -1, cols do
            local cx = col * hexR * 1.5
            local cy = row * hexH + (col % 2) * hexH * 0.5
            local distFromCenter = math.sqrt((cx - w/2)^2 + (cy - h/2)^2) / (w * 0.5)

            local cellHue = (distFromCenter * 180 + t * 12 + row * 10 + col * 15) % 360
            local cr, cg, cb = HSV(cellHue, 0.6 + 0.3 * gi, 0.8)
            local cellAlpha = math.floor(20 * gi * (0.3 + 0.7 * (1 - math.min(1, distFromCenter))))

            if cellAlpha < 2 then goto continue end

            nvgBeginPath(ctx)
            for v = 0, 5 do
                local angle = math.pi / 3 * v + math.pi / 6
                local vx = cx + hexR * 0.9 * math.cos(angle)
                local vy = cy + hexR * 0.9 * math.sin(angle)
                if v == 0 then
                    nvgMoveTo(ctx, vx, vy)
                else
                    nvgLineTo(ctx, vx, vy)
                end
            end
            nvgClosePath(ctx)

            nvgFillColor(ctx, nvgRGBA(cr, cg, cb, cellAlpha))
            nvgFill(ctx)

            nvgStrokeColor(ctx, nvgRGBA(cr, cg, cb, math.floor(cellAlpha * 0.6)))
            nvgStrokeWidth(ctx, 1)
            nvgStroke(ctx)

            ::continue::
        end
    end

    nvgRestore(ctx)
end

-- ── S12: 彭罗斯三角（不可能图形）────────────────────────────────────────
-- 在画面上缓缓漂浮的不可能三角形轮廓
local function drawScheme_PenroseTriangle(ctx, w, h, score, t, gi)
    local numTris = 2 + math.floor(gi * 2)

    for tri = 1, numTris do
        local seed = tri * 83.7
        local cx = w * (0.2 + 0.6 * math.sin(t * 0.04 + seed))
        local cy = h * (0.2 + 0.5 * math.cos(t * 0.05 + seed * 0.8))
        local size = 40 + 30 * gi
        local rot = t * 0.1 + seed

        local hue = (seed * 4 + t * 14) % 360

        nvgSave(ctx)
        nvgTranslate(ctx, cx, cy)
        nvgRotate(ctx, rot)

        -- 画三层嵌套三角形（模拟彭罗斯效果）
        for layer = 1, 3 do
            local layerOff = (layer - 1) * 6
            local lSize = size - layerOff
            local lr, lg, lb = HSV((hue + layer * 40) % 360, 0.5, 0.85)
            local alpha = math.floor(30 * gi * (1.1 - layer * 0.25))

            nvgBeginPath(ctx)
            for v = 0, 2 do
                local angle = math.pi * 2 / 3 * v - math.pi / 2
                local vx = math.cos(angle) * lSize
                local vy = math.sin(angle) * lSize
                if v == 0 then nvgMoveTo(ctx, vx, vy)
                else nvgLineTo(ctx, vx, vy) end
            end
            nvgClosePath(ctx)
            nvgStrokeColor(ctx, nvgRGBA(lr, lg, lb, alpha))
            nvgStrokeWidth(ctx, 2.5 - layer * 0.5)
            nvgStroke(ctx)
        end

        nvgRestore(ctx)
    end
end

-- ============================================================================
-- 方案注册表 & 轮换逻辑
-- ============================================================================

local SCHEMES = {
    { name = "kaleidoscope",   fn = drawScheme_Kaleidoscope },
    { name = "ripples",        fn = drawScheme_Ripples },
    { name = "spiral_nebula",  fn = drawScheme_SpiralNebula },
    { name = "moebius_rings",  fn = drawScheme_MoebiusRings },
    { name = "prism",          fn = drawScheme_PrismRefraction },
    { name = "quantum",        fn = drawScheme_QuantumRipples },
    { name = "aurora",         fn = drawScheme_Aurora },
    { name = "floating_geo",   fn = drawScheme_FloatingGeo },
    { name = "warp_grid",      fn = drawScheme_WarpGrid },
    { name = "void_eye",       fn = drawScheme_VoidEye },
    { name = "honeycomb",      fn = drawScheme_Honeycomb },
    { name = "penrose",        fn = drawScheme_PenroseTriangle },
}
local NUM_SCHEMES = #SCHEMES

--- 获取方案淡入淡出系数（含 3 秒回归正常的过渡）
local function getSchemeFade(t)
    local cyclePos = t % schemeCycleDur
    -- 前 3s 淡入，中间稳定（24s），后 3s 淡出
    local fadeIn = smoothstep(math.min(1, cyclePos / 3.0))
    local fadeOut = smoothstep(math.min(1, (schemeCycleDur - cyclePos) / 3.0))
    return fadeIn * fadeOut
end

local function getSchemeIndex(t)
    return math.floor(t / schemeCycleDur) % NUM_SCHEMES + 1
end

-- ============================================================================
-- 公共接口
-- ============================================================================

function M.Update(dt)
    fxTime = fxTime + dt
end

function M.Reset()
    fxTime = 0
end

--- 绘制特效叠加层
---@param ctx userdata  NanoVG 上下文
---@param w number  游戏区域宽度
---@param h number  游戏区域高度
---@param score number  当前分数
function M.Draw(ctx, w, h, score)
    local phase = getPhase(score)
    if phase == 0 then return end

    local gi = globalIntensity(score)
    local t = fxTime

    -- ── 始终叠加的基础特效 ──
    drawBase_HueShift(ctx, w, h, score, t)

    if phase >= 2 then
        drawBase_BreathingVignette(ctx, w, h, score, t)
    end

    -- ── Phase 3+: 方案轮换 ──
    if phase >= 3 then
        local schemeFade = getSchemeFade(t)
        local idx = getSchemeIndex(t)

        -- 根据阶段决定可用方案数
        local maxScheme
        if phase == 3 then
            maxScheme = 3   -- 万花筒、波纹、螺旋星云
        elseif phase == 4 then
            maxScheme = 7   -- +莫比乌斯、棱镜、量子涟漪、极光
        elseif phase == 5 then
            maxScheme = 10  -- +漂浮几何、扭曲网格、虚空之眼
        else
            maxScheme = NUM_SCHEMES  -- 全部12个
        end

        local schIdx = ((idx - 1) % maxScheme) + 1

        -- 绘制当前方案（带淡入淡出）
        if schemeFade > 0.01 then
            nvgSave(ctx)
            nvgGlobalAlpha(ctx, schemeFade)
            SCHEMES[schIdx].fn(ctx, w, h, score, t, gi)
            nvgRestore(ctx)
        end

        -- Phase 5+: 叠加第二方案（交替显示）
        if phase >= 5 and gi > 0.5 then
            local secondIdx = ((schIdx) % maxScheme) + 1
            local secondFade = (gi - 0.5) * 2.0
            local secondPhase = 1 - schemeFade
            local finalAlpha = secondFade * secondPhase * 0.6

            if finalAlpha > 0.01 then
                nvgSave(ctx)
                nvgGlobalAlpha(ctx, finalAlpha)
                SCHEMES[secondIdx].fn(ctx, w, h, score, t, gi)
                nvgRestore(ctx)
            end
        end

        -- Phase 6: 叠加第三方案（极限混沌）
        if phase >= 6 then
            local thirdIdx = ((schIdx + 1) % maxScheme) + 1
            local thirdFade = smoothstep(phaseProgress(score, 6)) * 0.4
            local thirdPhase = smoothstep(math.sin(t * 0.15) * 0.5 + 0.5)

            if thirdFade * thirdPhase > 0.01 then
                nvgSave(ctx)
                nvgGlobalAlpha(ctx, thirdFade * thirdPhase)
                SCHEMES[thirdIdx].fn(ctx, w, h, score, t, gi)
                nvgRestore(ctx)
            end
        end
    end
end

return M
