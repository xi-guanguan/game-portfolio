-- ============================================================================
-- LG1-05: 水墨风图标 (Ink Wash Style Icons) — R4
-- 风格: 中国传统水墨画 / Ink Wash Painting
-- R4: 竹竿去飞白改高光、菊花有机随机、梅花浅色渐变、动画增强
-- ============================================================================

require "LuaScripts/Utilities/Sample"

local vg = nil
local fontNormal = -1
local globalTime = 0.0

local function hash(x)
    local h = x * 374761393
    h = ((h >> 16) ~ h) * 668265263
    h = ((h >> 16) ~ h)
    return (h % 10000) / 10000
end

-- ============================================================================
-- 墨色系统 — R3：alpha 进一步加深
-- ============================================================================
local INK = {
    jiao  = function(a) return nvgRGBA(8, 6, 3,     math.floor((a or 1.0) * 255)) end,
    nong  = function(a) return nvgRGBA(22, 18, 12,   math.floor((a or 1.0) * 235)) end,
    zhong = function(a) return nvgRGBA(45, 38, 28,   math.floor((a or 1.0) * 210)) end,
    dan   = function(a) return nvgRGBA(80, 68, 50,   math.floor((a or 1.0) * 170)) end,
    qing  = function(a) return nvgRGBA(115, 100, 78, math.floor((a or 1.0) * 120)) end,
}

local XUAN = { 245, 238, 225 }
local ZHUSHA = { 185, 42, 28 }

-- R4c：国画淡彩色板（设色水墨）
local COLOR = {
    -- 梅花：淡胭脂/洋红（传统用曙红/胭脂点梅）
    meiHong  = function(a) return nvgRGBA(195, 72, 85, math.floor((a or 1.0) * 255)) end,
    meiDan   = function(a) return nvgRGBA(210, 120, 125, math.floor((a or 1.0) * 255)) end,
    -- 兰花：淡花青/紫（幽兰偏紫调）
    lanQing  = function(a) return nvgRGBA(95, 115, 140, math.floor((a or 1.0) * 255)) end,
    lanZi    = function(a) return nvgRGBA(128, 98, 138, math.floor((a or 1.0) * 255)) end,
    -- 竹：汁绿/花青（竹叶青翠）
    zhuLv    = function(a) return nvgRGBA(68, 108, 72, math.floor((a or 1.0) * 255)) end,
    zhuQing  = function(a) return nvgRGBA(55, 92, 82, math.floor((a or 1.0) * 255)) end,
    -- 菊花：藤黄/雌黄（菊以黄为正色）
    juHuang  = function(a) return nvgRGBA(198, 165, 58, math.floor((a or 1.0) * 255)) end,
    juDan    = function(a) return nvgRGBA(210, 180, 95, math.floor((a or 1.0) * 255)) end,
    -- 山水：花青远山
    shanQing = function(a) return nvgRGBA(72, 95, 118, math.floor((a or 1.0) * 255)) end,
}

-- ============================================================================
-- 通用绘制工具 — R3 增强
-- ============================================================================

--- 墨韵晕染 — R3：alpha 大幅增强
local function drawInkWash(cx, cy, r, intensity)
    intensity = intensity or 0.6
    local ox = (hash(math.floor(cx * 7 + cy * 13)) - 0.5) * r * 0.35
    local oy = (hash(math.floor(cx * 11 + cy * 7)) - 0.5) * r * 0.25

    -- 外层
    nvgBeginPath(vg)
    nvgEllipse(vg, cx + ox, cy + oy, r * 2.0, r * 1.5)
    nvgFillPaint(vg, nvgRadialGradient(vg, cx + ox, cy + oy, r * 0.15, r * 1.8,
        nvgRGBA(40, 34, 24, math.floor(55 * intensity)),
        nvgRGBA(40, 34, 24, 0)))
    nvgFill(vg)
    -- 中层
    nvgBeginPath(vg)
    nvgEllipse(vg, cx, cy, r * 1.2, r * 1.0)
    nvgFillPaint(vg, nvgRadialGradient(vg, cx, cy, r * 0.08, r * 1.0,
        nvgRGBA(28, 22, 14, math.floor(95 * intensity)),
        nvgRGBA(28, 22, 14, 0)))
    nvgFill(vg)
    -- 内核
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy, r * 0.5)
    nvgFillPaint(vg, nvgRadialGradient(vg, cx, cy, 0, r * 0.5,
        nvgRGBA(12, 10, 5, math.floor(160 * intensity)),
        nvgRGBA(12, 10, 5, 0)))
    nvgFill(vg)
end

--- 墨渍飞溅
local function drawInkSplatter(cx, cy, radius, count, seed)
    for i = 1, count do
        local angle = hash(seed + i * 37) * math.pi * 2
        local dist = radius * (0.2 + hash(seed + i * 53) * 0.8)
        local px = cx + math.cos(angle) * dist
        local py = cy + math.sin(angle) * dist
        local pr = 0.8 + hash(seed + i * 71) * 2.5
        local pa = 80 + math.floor(hash(seed + i * 91) * 140)
        nvgBeginPath(vg)
        nvgCircle(vg, px, py, pr)
        nvgFillColor(vg, nvgRGBA(18, 14, 8, pa))
        nvgFill(vg)
    end
end

--- 飞白效果 — R3：更密、更明显
local function drawFeibai(x, y, ex, ey, strokeW, seed)
    local dx = ex - x
    local dy = ey - y
    local len = math.sqrt(dx * dx + dy * dy)
    if len < 1 then return end
    local nx = -dy / len
    local ny = dx / len
    local count = math.floor(len / 2.0)
    for i = 1, count do
        local t = i / count
        local h = hash(seed * 1000 + i * 37)
        if h > 0.4 then
            local spread = (hash(seed * 500 + i * 13) - 0.5) * strokeW * 0.8
            local px = x + dx * t + nx * spread
            local py = y + dy * t + ny * spread
            local gapW = 2.0 + hash(seed * 700 + i * 19) * 3.5
            local gapH = 1.0 + hash(seed * 800 + i * 23) * 2.5
            nvgBeginPath(vg)
            nvgEllipse(vg, px, py, gapW, gapH)
            nvgFillColor(vg, nvgRGBA(XUAN[1], XUAN[2], XUAN[3],
                math.floor(200 + hash(seed * 900 + i * 31) * 55)))
            nvgFill(vg)
        end
    end
end

--- 毛笔压力线段 — R3：更粗、更有力
local function drawBrushLine(x1, y1, x2, y2, maxW, color, alpha)
    local segments = 10
    for i = 0, segments - 1 do
        local t1 = i / segments
        local t2 = (i + 1) / segments
        local px1 = x1 + (x2 - x1) * t1
        local py1 = y1 + (y2 - y1) * t1
        local px2 = x1 + (x2 - x1) * t2
        local py2 = y1 + (y2 - y1) * t2
        local pressure = math.sin(t1 * math.pi) * 0.55 + 0.45
        if t1 < 0.12 then pressure = 0.5 + t1 / 0.12 * 0.5 end
        if t1 > 0.82 then pressure = 1.0 - (t1 - 0.82) / 0.18 * 0.7 end

        nvgBeginPath(vg)
        nvgMoveTo(vg, px1, py1)
        nvgLineTo(vg, px2, py2)
        nvgStrokeWidth(vg, maxW * pressure)
        nvgLineCap(vg, NVG_ROUND)
        nvgStrokeColor(vg, color(alpha))
        nvgStroke(vg)
    end
end

-- ============================================================================
-- 布局 — R3：卡片高度减少标签区域，iconS大幅增大
-- ============================================================================

local cards = {}
local cardW, cardH = 0, 0

local function recalcLayout()
    local dpr = graphics:GetDPR()
    local W = graphics:GetWidth() / dpr
    local H = graphics:GetHeight() / dpr

    local margin = 14
    local gap = 10
    local totalGap = margin * 2 + gap * 4
    cardW = math.min(160, (W - totalGap) / 5)
    cardH = cardW * 1.45

    local totalW = cardW * 5 + gap * 4
    local startX = (W - totalW) / 2
    local startY = (H - cardH) / 2

    local labels = { "梅", "兰", "竹", "菊", "印" }
    local subLabels = { "Plum", "Orchid", "Bamboo", "Chrysanthemum", "Seal" }

    cards = {}
    for i = 1, 5 do
        cards[i] = {
            x = startX + (i - 1) * (cardW + gap),
            y = startY,
            w = cardW,
            h = cardH,
            label = labels[i],
            subLabel = subLabels[i],
        }
    end
    return W, H, dpr
end

-- ============================================================================
-- 宣纸背景
-- ============================================================================

local function drawXuanPaperBg(W, H)
    nvgBeginPath(vg)
    nvgRect(vg, 0, 0, W, H)
    nvgFillColor(vg, nvgRGBA(XUAN[1], XUAN[2], XUAN[3], 255))
    nvgFill(vg)

    -- 纤维
    for i = 1, math.floor(H / 5) do
        local fy = i * 5 + hash(i * 37 + 3) * 3
        local sx = hash(i * 53) * W * 0.05
        local ex = W * (0.25 + hash(i * 71) * 0.75)
        nvgBeginPath(vg)
        nvgMoveTo(vg, sx, fy)
        for dx = sx, ex, 12 do
            nvgLineTo(vg, dx, fy + (hash(math.floor(dx) * 11 + i) - 0.5) * 1.5)
        end
        nvgStrokeWidth(vg, 0.35)
        nvgStrokeColor(vg, nvgRGBA(180, 165, 140, 10 + math.floor(hash(i * 91) * 8)))
        nvgStroke(vg)
    end

    -- 水渍
    for i = 1, 5 do
        local wx = hash(i * 401 + 7) * W
        local wy = hash(i * 421 + 13) * H
        local wr = 40 + hash(i * 443 + 19) * 80
        nvgBeginPath(vg)
        nvgEllipse(vg, wx, wy, wr, wr * 0.65)
        nvgFillPaint(vg, nvgRadialGradient(vg, wx, wy, wr * 0.15, wr,
            nvgRGBA(208, 196, 172, 20),
            nvgRGBA(208, 196, 172, 0)))
        nvgFill(vg)
    end

    -- 微妙氛围渐变
    nvgBeginPath(vg)
    nvgRect(vg, 0, 0, W, H)
    nvgFillPaint(vg, nvgLinearGradient(vg, 0, 0, 0, H,
        nvgRGBA(255, 252, 245, 12),
        nvgRGBA(200, 190, 170, 8)))
    nvgFill(vg)
end

-- ============================================================================
-- 卡片
-- ============================================================================

local function drawCard(c, idx)
    local x, y, w, h = c.x, c.y, c.w, c.h

    -- R18：卡片微阴影（底部偏移投影，增加浮起感）
    nvgBeginPath(vg)
    nvgRoundedRect(vg, x + 1, y + 2, w, h, 5)
    nvgFillPaint(vg, nvgBoxGradient(vg, x + 1, y + 2, w, h, 5, 8,
        nvgRGBA(60, 50, 35, 18),
        nvgRGBA(60, 50, 35, 0)))
    nvgFill(vg)

    nvgBeginPath(vg)
    nvgRoundedRect(vg, x, y, w, h, 5)
    nvgFillColor(vg, nvgRGBA(248, 242, 232, 250))
    nvgFill(vg)

    -- 暗角
    nvgBeginPath(vg)
    nvgRoundedRect(vg, x, y, w, h, 5)
    nvgFillPaint(vg, nvgBoxGradient(vg, x, y, w, h, 5, w * 0.3,
        nvgRGBA(0, 0, 0, 0),
        nvgRGBA(170, 155, 130, 22)))
    nvgFill(vg)

    -- 外边框
    nvgBeginPath(vg)
    nvgRoundedRect(vg, x + 0.5, y + 0.5, w - 1, h - 1, 4.5)
    nvgStrokeWidth(vg, 0.7)
    nvgStrokeColor(vg, nvgRGBA(55, 48, 38, 50))
    nvgStroke(vg)

    -- 装裱内框
    local inset = 4
    nvgBeginPath(vg)
    nvgRoundedRect(vg, x + inset, y + inset, w - inset * 2, h - inset * 2, 1.5)
    nvgStrokeWidth(vg, 0.4)
    nvgStrokeColor(vg, nvgRGBA(70, 62, 48, 30))
    nvgStroke(vg)

    -- R16：留白晕染 — 卡片内容区底部渐隐，制造"画面呼吸感"
    local fadeH = h * 0.18
    local labelH = 38
    nvgBeginPath(vg)
    nvgRect(vg, x + inset, y + h - labelH - fadeH, w - inset * 2, fadeH)
    nvgFillPaint(vg, nvgLinearGradient(vg,
        x, y + h - labelH - fadeH,
        x, y + h - labelH,
        nvgRGBA(0, 0, 0, 0),
        nvgRGBA(245, 238, 225, 35)))
    nvgFill(vg)

    -- 纤维
    nvgSave(vg)
    nvgIntersectScissor(vg, x, y, w, h)
    for fi = 1, 8 do
        local fy = y + hash(idx * 1000 + fi * 37) * h
        local fsx = x + hash(idx * 1000 + fi * 53) * w * 0.2
        local fex = x + w * (0.35 + hash(idx * 1000 + fi * 71) * 0.55)
        nvgBeginPath(vg)
        nvgMoveTo(vg, fsx, fy)
        nvgLineTo(vg, fex, fy + (hash(idx * 1000 + fi * 91) - 0.5) * 1.5)
        nvgStrokeWidth(vg, 0.25)
        nvgStrokeColor(vg, nvgRGBA(170, 155, 130, 12))
        nvgStroke(vg)
    end
    nvgRestore(vg)
end

-- ============================================================================
-- 梅花 (Plum Blossom) — R3：花朵大幅放大，枝干更粗
-- ============================================================================

local function drawPlumBlossom(cx, cy, s)
    local t = globalTime

    -- R5：主枝干 — 虬曲弯折的老梅（两段贝塞尔，中间有转折）
    local knotX, knotY = cx - s * 0.15, cy + s * 0.10  -- 弯折点
    -- 第一段：根→弯折（粗壮，向上伸）
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx - s * 0.65, cy + s * 0.58)
    nvgBezierTo(vg,
        cx - s * 0.55, cy + s * 0.35,
        cx - s * 0.30, cy + s * 0.18,
        knotX, knotY)
    nvgStrokeWidth(vg, s * 0.12)
    nvgLineCap(vg, NVG_ROUND)
    nvgStrokeColor(vg, INK.jiao(0.94))
    nvgStroke(vg)
    -- 第二段：弯折→梢（向右上甩出，更细）
    nvgBeginPath(vg)
    nvgMoveTo(vg, knotX, knotY)
    nvgBezierTo(vg,
        cx + s * 0.05, cy - s * 0.12,
        cx + s * 0.25, cy - s * 0.42,
        cx + s * 0.42, cy - s * 0.52)
    nvgStrokeWidth(vg, s * 0.08)
    nvgLineCap(vg, NVG_ROUND)
    nvgStrokeColor(vg, INK.nong(0.90))
    nvgStroke(vg)

    -- 弯折处墨疙瘩（老干特征）
    drawInkWash(knotX, knotY, s * 0.08, 0.85)
    -- 主枝墨韵
    drawInkWash(cx - s * 0.4, cy + s * 0.35, s * 0.15, 0.45)

    -- 主枝飞白（分两段）
    drawFeibai(cx - s * 0.65, cy + s * 0.58, knotX, knotY, s * 0.12, 101)
    drawFeibai(knotX, knotY, cx + s * 0.42, cy - s * 0.52, s * 0.08, 102)

    -- 副枝（从弯折处斜出）
    nvgBeginPath(vg)
    nvgMoveTo(vg, knotX + s * 0.02, knotY - s * 0.02)
    nvgBezierTo(vg,
        cx + s * 0.15, cy + s * 0.05,
        cx + s * 0.40, cy + s * 0.08,
        cx + s * 0.62, cy + s * 0.22)
    nvgStrokeWidth(vg, s * 0.045)
    nvgStrokeColor(vg, INK.nong(0.78))
    nvgStroke(vg)

    -- 小分支（从主枝上端伸出）
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx + s * 0.15, cy - s * 0.28)
    nvgBezierTo(vg,
        cx + s * 0.28, cy - s * 0.50,
        cx + s * 0.45, cy - s * 0.55,
        cx + s * 0.55, cy - s * 0.48)
    nvgStrokeWidth(vg, s * 0.025)
    nvgStrokeColor(vg, INK.zhong(0.68))
    nvgStroke(vg)

    -- 梅花 — R3：更大、更饱满（5朵）
    local flowers = {
        { cx + s * 0.3,  cy - s * 0.44, s * 0.22, 0.95 },
        { cx - s * 0.2,  cy - s * 0.06, s * 0.18, 0.88 },
        { cx + s * 0.55, cy + s * 0.12, s * 0.19, 0.92 },
        { cx + s * 0.05, cy - s * 0.26, s * 0.16, 0.82 },
        { cx - s * 0.45, cy + s * 0.3,  s * 0.14, 0.78 },
    }

    for fi, f in ipairs(flowers) do
        local fx, fy, fr, fa = f[1], f[2], f[3], f[4]
        -- R4：更明显的脉动 + 花朵微晃
        local pulse = 1.0 + math.sin(t * 1.5 + fi * 1.1) * 0.06
        fr = fr * pulse
        local fxOff = math.sin(t * 0.8 + fi * 2.3) * s * 0.008
        local fyOff = math.cos(t * 0.6 + fi * 1.7) * s * 0.006
        fx = fx + fxOff
        fy = fy + fyOff

        -- 花瓣底晕
        drawInkWash(fx, fy, fr * 1.3, 0.25)

        -- 5片花瓣（更大、更饱满）
        for p = 0, 4 do
            local angle = p * math.pi * 2 / 5 + fi * 0.4
            local px = fx + math.cos(angle) * fr * 0.45
            local py = fy + math.sin(angle) * fr * 0.45

            -- R5：花瓣主体 — 胭脂渐变（边缘深→中心浅，立体感）
            nvgBeginPath(vg)
            nvgEllipse(vg, px, py, fr * 0.48, fr * 0.36)
            nvgFillPaint(vg, nvgRadialGradient(vg, px, py, fr * 0.06, fr * 0.42,
                COLOR.meiDan(0.42 * fa),
                COLOR.meiHong(0.30 * fa)))
            nvgFill(vg)
            -- 花瓣近心侧加深（方向渐变，从花心指向外）
            local dirX = px - fx
            local dirY = py - fy
            nvgBeginPath(vg)
            nvgEllipse(vg, px, py, fr * 0.48, fr * 0.36)
            nvgFillPaint(vg, nvgLinearGradient(vg,
                px - dirX * 0.5, py - dirY * 0.5,
                px + dirX * 0.8, py + dirY * 0.8,
                COLOR.meiHong(0.25 * fa),
                nvgRGBA(0, 0, 0, 0)))
            nvgFill(vg)
            -- R16：花瓣墨骨轮廓加强（更粗、胭脂墨色调）
            nvgBeginPath(vg)
            nvgEllipse(vg, px, py, fr * 0.48, fr * 0.36)
            nvgStrokeWidth(vg, 1.0)
            nvgStrokeColor(vg, nvgRGBA(125, 45, 50, math.floor(65 * fa)))
            nvgStroke(vg)
        end

        -- 花心浅色圆
        nvgBeginPath(vg)
        nvgCircle(vg, fx, fy, fr * 0.18)
        nvgFillColor(vg, nvgRGBA(XUAN[1], XUAN[2], XUAN[3], math.floor(90 * fa)))
        nvgFill(vg)

        -- R7：花蕊（7根，弯曲丝线+花粉点）
        for p = 0, 6 do
            local angle = p * math.pi * 2 / 7 + fi * 0.5 + math.pi / 7
            local stLen = fr * 0.35
            local curveBias = (hash(fi * 100 + p * 31) - 0.5) * fr * 0.12
            local sx = fx + math.cos(angle) * fr * 0.05
            local sy = fy + math.sin(angle) * fr * 0.05
            local sex = fx + math.cos(angle) * stLen
            local sey = fy + math.sin(angle) * stLen
            -- 中间控制点偏移（弯曲）
            local midX = (sx + sex) * 0.5 + math.sin(angle) * curveBias
            local midY = (sy + sey) * 0.5 - math.cos(angle) * curveBias
            nvgBeginPath(vg)
            nvgMoveTo(vg, sx, sy)
            nvgQuadTo(vg, midX, midY, sex, sey)
            nvgStrokeWidth(vg, 0.6)
            nvgStrokeColor(vg, INK.nong(0.65))
            nvgStroke(vg)
            -- 花粉点（胭脂色，更小更精致）
            nvgBeginPath(vg)
            nvgCircle(vg, sex, sey, fr * 0.04)
            nvgFillColor(vg, COLOR.meiHong(0.78))
            nvgFill(vg)
        end

        -- R17：整朵花半透叠色 — 模拟水墨中花瓣交叠处颜色加深的渲染效果
        nvgBeginPath(vg)
        nvgCircle(vg, fx, fy, fr * 0.52)
        nvgFillPaint(vg, nvgRadialGradient(vg, fx, fy, fr * 0.10, fr * 0.50,
            COLOR.meiHong(0.12 * fa),
            nvgRGBA(0, 0, 0, 0)))
        nvgFill(vg)
    end

    -- 墨渍
    drawInkSplatter(cx - s * 0.35, cy + s * 0.45, s * 0.18, 8, 1010)
    drawInkSplatter(cx + s * 0.45, cy - s * 0.35, s * 0.12, 5, 1020)

    -- R13：枝干苔点（国画老枝特征，用浓墨小点表现苔藓/树皮粗糙）
    local mossPoints = {
        { cx - s*0.42, cy + s*0.38, 1.8 },
        { cx - s*0.30, cy + s*0.22, 1.5 },
        { cx - s*0.10, cy + s*0.08, 2.0 },
        { cx + s*0.08, cy - s*0.15, 1.3 },
        { cx + s*0.22, cy - s*0.35, 1.1 },
        { cx + s*0.35, cy - s*0.46, 0.9 },
    }
    for mi, mp in ipairs(mossPoints) do
        nvgBeginPath(vg)
        nvgCircle(vg, mp[1], mp[2], mp[3])
        nvgFillColor(vg, INK.jiao(0.55 + hash(mi * 137) * 0.25))
        nvgFill(vg)
    end
end

-- ============================================================================
-- 兰花 (Orchid) — R5：细叶飘逸重设计
-- 国画兰叶：细长弧线，一笔成形，叶尖收锋（起笔粗→中段细→收笔尖）
-- ============================================================================

local function drawOrchid(cx, cy, s)
    local t = globalTime
    local rootX, rootY = cx + s * 0.05, cy + s * 0.50  -- 兰根稍偏右

    -- R6：兰叶用多段贝塞尔实现经典"撇兰叶"S弧线
    -- 每片叶数据：{ 段数points列表 }，每段 = {x, y}（相对s），最后自动连根部
    -- 用分段贝塞尔模拟优雅弧线：起笔粗→行笔细→收笔尖

    -- R11：兰叶用填充贝塞尔"剑叶"形（中间宽两头尖），模拟国画撇兰叶
    -- 沿中线计算法线，构建左右轮廓，合并为填充路径
    local function drawSwordLeaf(startX, startY, c1x, c1y, c2x, c2y, endX, endY,
                                  maxHalfW, alpha, swayPhase)
        -- R19：叶尖微颤加强（0.010→0.014），增强飘逸感
        local sway = math.sin(t * 0.6 + swayPhase) * s * 0.014

        -- 中线贝塞尔求值
        local function bezPt(tt)
            local u = 1 - tt
            local x = u*u*u*startX + 3*u*u*tt*c1x + 3*u*tt*tt*c2x + tt*tt*tt*endX
            local y = u*u*u*startY + 3*u*u*tt*c1y + 3*u*tt*tt*c2y + tt*tt*tt*endY
            x = x + sway * tt
            return x, y
        end

        -- R13：宽度曲线 — 腹部缩短，整体更纤细，真正的草叶形态
        local function widthAt(tt)
            if tt < 0.06 then return maxHalfW * (tt / 0.06) * 0.4 end       -- 起笔尖锋（更窄入笔）
            if tt < 0.20 then return maxHalfW * (0.4 + (tt - 0.06) / 0.14 * 0.6) end -- 快速加宽
            if tt < 0.40 then return maxHalfW end                             -- 最宽段（腹部缩短）
            if tt < 0.75 then return maxHalfW * (1.0 - (tt - 0.40) / 0.35 * 0.55) end -- 长缓收
            return maxHalfW * 0.45 * (1.0 - (tt - 0.75) / 0.25)              -- 收笔尖
        end

        -- 采样中线点 + 法线
        local N = 20
        local pts = {}
        for i = 0, N do
            local tt = i / N
            local x, y = bezPt(tt)
            pts[i] = { x = x, y = y }
        end

        -- 构建左右轮廓
        local left = {}
        local right = {}
        for i = 0, N do
            local tt = i / N
            local w = widthAt(tt)
            -- 切线方向（有限差分）
            local px, py, nx, ny
            if i == 0 then
                px = pts[1].x - pts[0].x
                py = pts[1].y - pts[0].y
            elseif i == N then
                px = pts[N].x - pts[N-1].x
                py = pts[N].y - pts[N-1].y
            else
                px = pts[i+1].x - pts[i-1].x
                py = pts[i+1].y - pts[i-1].y
            end
            local pLen = math.sqrt(px * px + py * py)
            if pLen < 0.01 then pLen = 0.01 end
            nx = -py / pLen
            ny = px / pLen

            left[i] = { x = pts[i].x + nx * w, y = pts[i].y + ny * w }
            right[i] = { x = pts[i].x - nx * w, y = pts[i].y - ny * w }
        end

        -- 填充路径：左侧正序 → 叶尖 → 右侧逆序
        nvgBeginPath(vg)
        nvgMoveTo(vg, left[0].x, left[0].y)
        for i = 1, N do
            nvgLineTo(vg, left[i].x, left[i].y)
        end
        for i = N, 0, -1 do
            nvgLineTo(vg, right[i].x, right[i].y)
        end
        nvgClosePath(vg)

        -- R14：墨韵渐变填充（根部浓→叶尖淡，模拟毛笔墨量变化）
        nvgFillPaint(vg, nvgLinearGradient(vg,
            startX, startY, endX, endY,
            INK.nong(alpha * 0.85),     -- 根部浓墨
            INK.qing(alpha * 0.45)))    -- 叶尖淡墨
        nvgFill(vg)

        -- 叠加汁绿色调（让叶子有植物感）
        nvgFillColor(vg, COLOR.zhuQing(alpha * 0.18))
        nvgFill(vg)

        -- 中脉线（淡墨细线）
        nvgBeginPath(vg)
        nvgMoveTo(vg, pts[1].x, pts[1].y)
        for i = 2, N - 1 do
            nvgLineTo(vg, pts[i].x, pts[i].y)
        end
        nvgStrokeWidth(vg, 0.6)
        nvgLineCap(vg, NVG_ROUND)
        nvgStrokeColor(vg, INK.nong(alpha * 0.3))
        nvgStroke(vg)
    end

    -- R13：5片兰叶 — maxHalfW 砍半，真正纤细的草叶
    -- 控制点进一步外拉，弧线更飘逸；宽度大幅降低让叶子像细草而非多肉

    -- 叶1：主叶，向左上大S弧（最长）
    drawSwordLeaf(
        cx + s*0.02, cy + s*0.46,
        cx - s*0.32, cy + s*0.15,
        cx - s*0.62, cy - s*0.12,
        cx - s*0.40, cy - s*0.58,
        s * 0.024, 0.92, 0.0)

    -- 叶2：向右上大弧（与叶1交叉成凤眼）
    drawSwordLeaf(
        cx + s*0.05, cy + s*0.44,
        cx + s*0.30, cy + s*0.02,
        cx + s*0.55, cy - s*0.25,
        cx + s*0.32, cy - s*0.55,
        s * 0.022, 0.88, 1.2)

    -- 叶3：中长叶向左平展，优雅S弯
    drawSwordLeaf(
        cx + s*0.00, cy + s*0.42,
        cx + s*0.10, cy + s*0.12,
        cx - s*0.32, cy - s*0.02,
        cx - s*0.58, cy + s*0.08,
        s * 0.018, 0.74, 2.5)

    -- 叶4：短叶右上，窄而挺拔
    drawSwordLeaf(
        cx + s*0.07, cy + s*0.43,
        cx + s*0.14, cy + s*0.16,
        cx + s*0.16, cy - s*0.08,
        cx + s*0.10, cy - s*0.28,
        s * 0.015, 0.68, 3.8)

    -- 叶5：向正上方微S弯（填补中间空间）
    drawSwordLeaf(
        cx + s*0.03, cy + s*0.45,
        cx - s*0.05, cy + s*0.10,
        cx + s*0.08, cy - s*0.20,
        cx - s*0.06, cy - s*0.53,
        s * 0.018, 0.80, 5.0)

    -- R8：兰花2朵 — 位于叶丛之间（而非顶部），仿佛从叶间探出
    local flowerDefs = {
        { cx - s * 0.18, cy + s * 0.05,  s * 0.20, -0.3,  0.92 },  -- 左花，叶丛中段偏左
        { cx + s * 0.20, cy - s * 0.15,  s * 0.17, 0.35,  0.85 },  -- 右花，叶丛中段偏右上
    }

    for fi, fp in ipairs(flowerDefs) do
        local fx, fy, fr, baseAngle, fa = fp[1], fp[2], fp[3], fp[4], fp[5]
        local fSway = math.sin(t * 0.9 + fi * 1.5) * s * 0.005
        fx = fx + fSway

        drawInkWash(fx, fy, fr * 0.6, 0.15)

        -- 外3瓣（萼瓣，细长，兰花特征）
        for p = 0, 2 do
            local angle = baseAngle + (p - 1) * 0.75 - math.pi / 2
            local petalLen = fr * 1.8
            local petalW = fr * 0.14

            local cosA = math.cos(angle)
            local sinA = math.sin(angle)
            local bx = fx + cosA * fr * 0.08
            local by = fy + sinA * fr * 0.08
            local tipPx = fx + cosA * petalLen
            local tipPy = fy + sinA * petalLen

            local pdx = tipPx - bx
            local pdy = tipPy - by
            local pdLen = math.sqrt(pdx * pdx + pdy * pdy)
            if pdLen < 0.1 then pdLen = 0.1 end
            local pnx = -pdy / pdLen * petalW
            local pny = pdx / pdLen * petalW

            nvgBeginPath(vg)
            nvgMoveTo(vg, bx, by)
            nvgBezierTo(vg,
                bx + pdx * 0.3 + pnx * 0.7, by + pdy * 0.3 + pny * 0.7,
                bx + pdx * 0.7 + pnx * 0.35, by + pdy * 0.7 + pny * 0.35,
                tipPx, tipPy)
            nvgBezierTo(vg,
                bx + pdx * 0.7 - pnx * 0.35, by + pdy * 0.7 - pny * 0.35,
                bx + pdx * 0.3 - pnx * 0.7, by + pdy * 0.3 - pny * 0.7,
                bx, by)
            nvgClosePath(vg)
            nvgFillPaint(vg, nvgLinearGradient(vg, bx, by, tipPx, tipPy,
                COLOR.lanZi(0.42 * fa),
                COLOR.lanQing(0.15 * fa)))
            nvgFill(vg)

            -- 瓣脉
            nvgBeginPath(vg)
            nvgMoveTo(vg, bx + pdx * 0.15, by + pdy * 0.15)
            nvgLineTo(vg, tipPx, tipPy)
            nvgStrokeWidth(vg, 0.5)
            nvgStrokeColor(vg, nvgRGBA(95, 70, 105, math.floor(45 * fa)))
            nvgStroke(vg)
        end

        -- 内2瓣（捧瓣，较短较圆）
        for p = 0, 1 do
            local angle = baseAngle + (p - 0.5) * 0.45 - math.pi / 2
            local cosA = math.cos(angle)
            local sinA = math.sin(angle)
            local px = fx + cosA * fr * 0.25
            local py = fy + sinA * fr * 0.25
            nvgBeginPath(vg)
            nvgEllipse(vg, px, py, fr * 0.20, fr * 0.11)
            nvgFillColor(vg, COLOR.lanZi(0.48 * fa))
            nvgFill(vg)
        end

        -- 唇瓣（舌状瓣，兰花标志）
        local lipY = fy + fr * 0.20
        nvgBeginPath(vg)
        nvgMoveTo(vg, fx - fr * 0.13, lipY - fr * 0.06)
        nvgBezierTo(vg,
            fx - fr * 0.16, lipY + fr * 0.12,
            fx + fr * 0.16, lipY + fr * 0.12,
            fx + fr * 0.13, lipY - fr * 0.06)
        nvgClosePath(vg)
        nvgFillPaint(vg, nvgLinearGradient(vg,
            fx, lipY - fr * 0.06,
            fx, lipY + fr * 0.12,
            COLOR.lanZi(0.60 * fa),
            COLOR.lanQing(0.30 * fa)))
        nvgFill(vg)
        -- 唇瓣斑点
        for dp = 1, 4 do
            nvgBeginPath(vg)
            local spotX = fx + (dp - 2.5) * fr * 0.055
            local spotY = lipY + fr * 0.02 + (dp % 2) * fr * 0.03
            nvgCircle(vg, spotX, spotY, fr * 0.018)
            nvgFillColor(vg, INK.nong(0.72 * fa))
            nvgFill(vg)
        end

        -- 花蕊
        nvgBeginPath(vg)
        nvgCircle(vg, fx, fy, fr * 0.045)
        nvgFillColor(vg, INK.jiao(0.85 * fa))
        nvgFill(vg)
        -- 蕊点高光
        nvgBeginPath(vg)
        nvgCircle(vg, fx - fr * 0.015, fy - fr * 0.015, fr * 0.015)
        nvgFillColor(vg, nvgRGBA(255, 255, 240, math.floor(50 * fa)))
        nvgFill(vg)

        -- R9：花柄（适配新花朵位置，短弧线连根部）
        nvgBeginPath(vg)
        nvgMoveTo(vg, fx, fy + fr * 0.25)
        nvgBezierTo(vg,
            fx + (fi == 1 and s * 0.04 or -s * 0.03), fy + fr * 0.6,
            rootX + (fi == 1 and -s * 0.05 or s * 0.03), rootY - s * 0.06,
            rootX, rootY - s * 0.02)
        nvgStrokeWidth(vg, s * 0.008)
        nvgLineCap(vg, NVG_ROUND)
        nvgStrokeColor(vg, INK.dan(0.45))
        nvgStroke(vg)
    end

    -- 叶根墨点
    drawInkWash(rootX, rootY, s * 0.08, 0.55)
    drawInkSplatter(rootX, rootY - s * 0.02, s * 0.06, 4, 2010)
end

-- ============================================================================
-- 竹 (Bamboo) — R3：竹竿更粗，叶片更大更密
-- ============================================================================

local function drawBamboo(cx, cy, s)
    local t = globalTime

    -- 竹竿 — R3：更粗
    local stalks = {
        { cx - s * 0.14, cy + s * 0.65, cx - s * 0.2,  cy - s * 0.65, s * 0.065, 0.88 },
        { cx + s * 0.2,  cy + s * 0.6,  cx + s * 0.14, cy - s * 0.6,  s * 0.055, 0.78 },
    }

    for si, stalk in ipairs(stalks) do
        local sx, sy, ex, ey, sw, sa = stalk[1], stalk[2], stalk[3], stalk[4], stalk[5], stalk[6]

        -- R6：竹竿主体（圆柱光影效果）
        -- 底层：浓墨
        nvgBeginPath(vg)
        nvgMoveTo(vg, sx, sy)
        nvgLineTo(vg, ex, ey)
        nvgStrokeWidth(vg, sw)
        nvgLineCap(vg, NVG_BUTT)
        nvgStrokeColor(vg, INK.zhong(sa))
        nvgStroke(vg)

        -- 右侧亮面（圆柱高光）
        local hlOff2 = sw * 0.18
        nvgBeginPath(vg)
        nvgMoveTo(vg, sx + hlOff2, sy)
        nvgLineTo(vg, ex + hlOff2, ey)
        nvgStrokeWidth(vg, sw * 0.35)
        nvgLineCap(vg, NVG_BUTT)
        nvgStrokeColor(vg, nvgRGBA(XUAN[1], XUAN[2], XUAN[3], math.floor(28 * sa)))
        nvgStroke(vg)

        -- 左侧暗面
        nvgBeginPath(vg)
        nvgMoveTo(vg, sx - hlOff2, sy)
        nvgLineTo(vg, ex - hlOff2, ey)
        nvgStrokeWidth(vg, sw * 0.25)
        nvgLineCap(vg, NVG_BUTT)
        nvgStrokeColor(vg, INK.nong(sa * 0.20))
        nvgStroke(vg)

        -- 竹节
        local segments = 6
        for j = 1, segments do
            local t_seg = j / (segments + 1)
            local nx = sx + (ex - sx) * t_seg
            local ny = sy + (ey - sy) * t_seg

            nvgBeginPath(vg)
            nvgRoundedRect(vg, nx - sw * 0.9, ny - sw * 0.2, sw * 1.8, sw * 0.4, 1)
            nvgFillColor(vg, INK.nong(sa * 0.65))
            nvgFill(vg)

            -- 高光
            nvgBeginPath(vg)
            nvgMoveTo(vg, nx - sw * 0.7, ny - sw * 0.1)
            nvgLineTo(vg, nx + sw * 0.7, ny - sw * 0.1)
            nvgStrokeWidth(vg, 0.5)
            nvgStrokeColor(vg, nvgRGBA(XUAN[1], XUAN[2], XUAN[3], 40))
            nvgStroke(vg)
        end

        -- R4c：竹竿叠加淡青绿色调
        nvgBeginPath(vg)
        nvgMoveTo(vg, sx, sy)
        nvgLineTo(vg, ex, ey)
        nvgStrokeWidth(vg, sw * 0.7)
        nvgLineCap(vg, NVG_BUTT)
        nvgStrokeColor(vg, COLOR.zhuQing(0.12 * sa))
        nvgStroke(vg)

        -- 竹竿侧面淡高光
        local hlOff = sw * 0.25
        nvgBeginPath(vg)
        nvgMoveTo(vg, sx + hlOff, sy + (ey - sy) * 0.08)
        nvgLineTo(vg, ex + hlOff, ey - (ey - sy) * 0.05)
        nvgStrokeWidth(vg, sw * 0.12)
        nvgStrokeColor(vg, nvgRGBA(XUAN[1], XUAN[2], XUAN[3], 32))
        nvgStroke(vg)
    end

    -- 竹叶 — R3：更大、更密集
    -- R10：叶簇位置更贴近竹竿节点
    local leafClusters = {
        { -0.22, -0.42, 5 },   -- 左竿上段
        {  0.22, -0.30, 4 },   -- 右竿上段
        { -0.18, -0.58, 4 },   -- 左竿顶端
        {  0.28, -0.10, 3 },   -- 右竿中段
        { -0.28, -0.15, 3 },   -- 左竿中段
    }

    for ci, cluster in ipairs(leafClusters) do
        local clx = cx + cluster[1] * s
        local cly = cy + cluster[2] * s
        local leafCount = cluster[3]

        for li = 1, leafCount do
            local baseAngle = (li / leafCount) * math.pi * 0.85 - math.pi * 0.42
                + hash(ci * 100 + li * 37) * 0.3
            -- R4：竹叶摇曳更明显
            local sway = math.sin(t * 1.0 + ci * 0.7 + li * 0.5) * 0.08

            -- R3：更大的叶片
            local leafLen = s * (0.2 + hash(ci * 100 + li * 53) * 0.12)
            local leafW = s * (0.035 + hash(ci * 100 + li * 71) * 0.02)
            local leafAlpha = 0.72 + hash(ci * 100 + li * 91) * 0.2

            nvgSave(vg)
            nvgTranslate(vg, clx, cly)
            nvgRotate(vg, baseAngle + sway)

            -- 竹叶贝塞尔形状
            nvgBeginPath(vg)
            nvgMoveTo(vg, 0, 0)
            nvgBezierTo(vg, leafLen * 0.3, -leafW, leafLen * 0.7, -leafW * 0.65, leafLen, 0)
            nvgBezierTo(vg, leafLen * 0.7, leafW * 0.65, leafLen * 0.3, leafW, 0, 0)
            nvgClosePath(vg)
            -- R15：墨韵渐变（根浓→尖淡，与兰叶统一手法）
            nvgFillPaint(vg, nvgLinearGradient(vg,
                0, 0, leafLen, 0,
                INK.nong(leafAlpha * 0.72),
                INK.qing(leafAlpha * 0.38)))
            nvgFill(vg)
            -- 叠加汁绿
            nvgFillPaint(vg, nvgLinearGradient(vg,
                0, -leafW, leafLen, leafW * 0.3,
                COLOR.zhuLv(0.30 * leafAlpha),
                COLOR.zhuQing(0.12 * leafAlpha)))
            nvgFill(vg)
            -- 上半明暗深度（叶面微光）
            nvgFillPaint(vg, nvgLinearGradient(vg,
                leafLen * 0.3, -leafW * 1.2,
                leafLen * 0.5, leafW * 0.8,
                nvgRGBA(XUAN[1], XUAN[2], XUAN[3], math.floor(18 * leafAlpha)),
                nvgRGBA(0, 0, 0, 0)))
            nvgFill(vg)

            -- 叶脉
            nvgBeginPath(vg)
            nvgMoveTo(vg, leafLen * 0.08, 0)
            nvgLineTo(vg, leafLen * 0.92, 0)
            nvgStrokeWidth(vg, 0.5)
            nvgStrokeColor(vg, INK.nong(leafAlpha * 0.4))
            nvgStroke(vg)

            nvgRestore(vg)
        end
    end

    -- 竹根墨韵
    drawInkWash(cx, cy + s * 0.6, s * 0.14, 0.55)
    drawInkSplatter(cx - s * 0.1, cy + s * 0.55, s * 0.12, 5, 3010)
end

-- ============================================================================
-- 菊花 (Chrysanthemum) — R3：完全重设计
-- 改用宽弧形花瓣，减少数量增大宽度，层次更分明
-- ============================================================================

local function drawChrysanthemum(cx, cy, s)
    local t = globalTime
    -- R4：菊花整体微浮动画
    local floatY = math.sin(t * 0.9) * s * 0.015
    local flowerCy = cy - s * 0.12 + floatY

    -- 花底晕染（大面积）
    drawInkWash(cx, flowerCy, s * 0.35, 0.35)

    -- R12：菊花结构重做 — 外层下垂散落，中层平展，内层向上内卷成"穹顶"
    -- 关键变化：droop 正值=下垂，负值=上翘；curl 增强内层内卷
    -- R15：菊花层参数 — 外层重力下垂加剧，内层穹顶包拢感强化
    local petalLayers = {
        -- R16：外层收敛 — 减少花瓣数但每瓣更饱满（避免草丝感）
        { count = 11, rOffset = 0.09, len = 0.44, w = 0.020, tipW = 0.012, curl = 0.16, droop = 0.42, alpha = 0.27, angleJitter = 0.75 },
        { count = 10, rOffset = 0.08, len = 0.37, w = 0.022, tipW = 0.014, curl = 0.13, droop = 0.30, alpha = 0.34, angleJitter = 0.60 },
        -- 中层：轻微下垂，过渡带
        { count = 13, rOffset = 0.06, len = 0.26, w = 0.026, tipW = 0.018, curl = 0.10, droop = 0.08, alpha = 0.48, angleJitter = 0.38 },
        -- R18：内层穹顶加厚 — 每瓣更饱满，包拢感更强
        { count = 11, rOffset = 0.04, len = 0.16, w = 0.038, tipW = 0.026, curl = 0.18, droop = -0.20, alpha = 0.72, angleJitter = 0.22 },
        { count = 9,  rOffset = 0.025, len = 0.11, w = 0.034, tipW = 0.022, curl = 0.22, droop = -0.28, alpha = 0.88, angleJitter = 0.15 },
    }

    for layerIdx, layer in ipairs(petalLayers) do
        for p = 1, layer.count do
            local hSeed = layerIdx * 1000 + p * 73
            -- R9：使用 layer-specific angleJitter，外层更不均匀
            local aJitter = (hash(hSeed + 1) - 0.5) * (layer.angleJitter or 0.30)
            local lenScale = 0.70 + hash(hSeed + 2) * 0.55  -- R14：长度差异更大
            local wScale = 0.72 + hash(hSeed + 3) * 0.56    -- R16：下限提高避免过细草丝
            local alphaJitter = 0.80 + hash(hSeed + 4) * 0.40

            -- R14：不对称分布 — 花瓣集中在 270° 范围（上方留缺口）
            -- 基准角范围：从 -45° 到 225°（即 315° 到 225°），上方 ~90° 为稀疏区
            local baseAngleOffset = layerIdx * 0.42 + t * 0.06
            local spreadRange = math.pi * 1.5 + (layerIdx - 1) * math.pi * 0.12 -- 外层 270°，内层逐渐接近 360°
            local startAngle = math.pi * 0.25  -- 从右下方开始
            local angle = startAngle + (p / layer.count) * spreadRange + baseAngleOffset + aJitter
            local startR = layer.rOffset * s
            local petalLen = layer.len * s * lenScale
            local baseW = layer.w * s * wScale
            local tipW = layer.tipW * s * wScale

            local cosA = math.cos(angle)
            local sinA = math.sin(angle)
            local bx = cx + cosA * startR
            local by = flowerCy + sinA * startR

            -- R7：花瓣卷曲+下垂
            local curlDir = (hash(hSeed + 8) > 0.5) and 1 or -1
            local curlAmt = layer.curl * s * (0.7 + hash(hSeed + 9) * 0.6) * curlDir

            -- 下垂：外层花瓣尖端向下偏移（模拟重力）
            local droopAmt = (layer.droop or 0) * s * (0.8 + hash(hSeed + 10) * 0.4)

            -- 花瓣中线终点（直线方向）+ 下垂偏移
            local straightTipX = cx + cosA * (startR + petalLen)
            local straightTipY = flowerCy + sinA * (startR + petalLen) + droopAmt

            -- 法线方向
            local dx = straightTipX - bx
            local dy = straightTipY - by
            local dLen = math.sqrt(dx * dx + dy * dy)
            if dLen > 0.1 then
                local nnx = -dy / dLen
                local nny = dx / dLen

                -- 卷曲后的实际尖端位置（沿法线偏移）
                local tipX = straightTipX + nnx * curlAmt
                local tipY = straightTipY + nny * curlAmt

                -- 中间控制点（花瓣弯曲的过渡）
                local midX = bx + dx * 0.65
                local midY = by + dy * 0.65
                -- R17：外层花瓣S弯 — 中段沿法线方向添加正弦偏移，打破直线辐射
                local sBend = 0
                if layerIdx <= 2 then
                    sBend = math.sin(angle * 2.3 + layerIdx * 1.1) * s * 0.025 * (0.6 + hash(hSeed + 15) * 0.8)
                end
                local curlMidX = midX + nnx * (curlAmt * 0.3 + sBend)
                local curlMidY = midY + nny * (curlAmt * 0.3 + sBend)

                -- 匙状花瓣路径
                nvgBeginPath(vg)
                nvgMoveTo(vg, bx + nnx * baseW * 0.35, by + nny * baseW * 0.35)
                -- 左侧：根→中段鼓出→尖端
                nvgBezierTo(vg,
                    bx + dx * 0.25 + nnx * baseW * 1.0, by + dy * 0.25 + nny * baseW * 1.0,
                    curlMidX + nnx * baseW * 0.7, curlMidY + nny * baseW * 0.7,
                    tipX + nnx * tipW, tipY + nny * tipW)
                -- 尖端圆弧
                nvgBezierTo(vg,
                    tipX + nnx * tipW * 0.2 + dx / dLen * tipW * 0.4,
                    tipY + nny * tipW * 0.2 + dy / dLen * tipW * 0.4,
                    tipX - nnx * tipW * 0.2 + dx / dLen * tipW * 0.4,
                    tipY - nny * tipW * 0.2 + dy / dLen * tipW * 0.4,
                    tipX - nnx * tipW, tipY - nny * tipW)
                -- 右侧回来
                nvgBezierTo(vg,
                    curlMidX - nnx * baseW * 0.7, curlMidY - nny * baseW * 0.7,
                    bx + dx * 0.25 - nnx * baseW * 1.0, by + dy * 0.25 - nny * baseW * 1.0,
                    bx - nnx * baseW * 0.35, by - nny * baseW * 0.35)
                nvgClosePath(vg)

                -- 藤黄渐变：内层更暖更浓，外层更淡
                -- R19：花瓣呼吸动画 — alpha 正弦脉动，模拟微风中花瓣透光变化
                local breathPhase = t * 1.2 + layerIdx * 0.7 + p * 0.4
                local breathAlpha = math.sin(breathPhase) * 0.06
                local yAlpha = layer.alpha * alphaJitter + breathAlpha
                local warmShift = (5 - layerIdx) * 0.05  -- 内层偏暖
                nvgFillPaint(vg, nvgLinearGradient(vg, bx, by, tipX, tipY,
                    COLOR.juHuang(math.min(1.0, yAlpha * 0.90 + warmShift)),
                    COLOR.juDan(yAlpha * 0.45)))
                nvgFill(vg)

                -- 外层叠加轻微阴影（增加层叠感）
                if layerIdx <= 2 then
                    nvgFillColor(vg, nvgRGBA(160, 120, 40, math.floor(yAlpha * 18)))
                    nvgFill(vg)
                end

                -- R13：墨骨描边 — 花瓣轮廓线（淡墨，增强层次分离）
                nvgBeginPath(vg)
                nvgMoveTo(vg, bx + nnx * baseW * 0.35, by + nny * baseW * 0.35)
                nvgBezierTo(vg,
                    bx + dx * 0.25 + nnx * baseW * 1.0, by + dy * 0.25 + nny * baseW * 1.0,
                    curlMidX + nnx * baseW * 0.7, curlMidY + nny * baseW * 0.7,
                    tipX + nnx * tipW, tipY + nny * tipW)
                nvgBezierTo(vg,
                    tipX + nnx * tipW * 0.2 + dx / dLen * tipW * 0.4,
                    tipY + nny * tipW * 0.2 + dy / dLen * tipW * 0.4,
                    tipX - nnx * tipW * 0.2 + dx / dLen * tipW * 0.4,
                    tipY - nny * tipW * 0.2 + dy / dLen * tipW * 0.4,
                    tipX - nnx * tipW, tipY - nny * tipW)
                nvgBezierTo(vg,
                    curlMidX - nnx * baseW * 0.7, curlMidY - nny * baseW * 0.7,
                    bx + dx * 0.25 - nnx * baseW * 1.0, by + dy * 0.25 - nny * baseW * 1.0,
                    bx - nnx * baseW * 0.35, by - nny * baseW * 0.35)
                nvgClosePath(vg)
                local outlineAlpha = yAlpha * (layerIdx <= 2 and 0.22 or 0.15)
                nvgStrokeWidth(vg, 0.6)
                nvgStrokeColor(vg, INK.dan(outlineAlpha))
                nvgStroke(vg)

                -- 花瓣中脉
                nvgBeginPath(vg)
                nvgMoveTo(vg, bx + dx * 0.15, by + dy * 0.15)
                nvgBezierTo(vg,
                    curlMidX, curlMidY,
                    tipX, tipY,
                    tipX, tipY)
                nvgStrokeWidth(vg, 0.35)
                nvgStrokeColor(vg, INK.dan(yAlpha * 0.20))
                nvgStroke(vg)
            end
        end
    end

    -- R8：花心周围暖色径向光晕（藤黄→透明，增加纵深感）
    nvgBeginPath(vg)
    nvgCircle(vg, cx, flowerCy, s * 0.18)
    nvgFillPaint(vg, nvgRadialGradient(vg, cx, flowerCy, s * 0.03, s * 0.16,
        nvgRGBA(210, 175, 65, 55),   -- 暖黄核心
        nvgRGBA(210, 175, 65, 0)))   -- 淡出
    nvgFill(vg)

    -- R17：花心柔化 — 缩小主圆 + 点簇模拟被内瓣半遮的花蕊
    drawInkWash(cx, flowerCy, s * 0.06, 0.90)
    -- 花蕊点簇（6个小浓墨点围绕中心，代替单一大黑圆）
    for ri = 1, 6 do
        local rAngle = ri * math.pi * 2 / 6 + 0.3
        local rDist = s * (0.015 + hash(ri * 521) * 0.012)
        local rSize = s * (0.010 + hash(ri * 541) * 0.008)
        nvgBeginPath(vg)
        nvgCircle(vg, cx + math.cos(rAngle) * rDist, flowerCy + math.sin(rAngle) * rDist, rSize)
        nvgFillColor(vg, INK.jiao(0.70 + hash(ri * 561) * 0.22))
        nvgFill(vg)
    end
    -- 中央小核（缩小的核心点）
    nvgBeginPath(vg)
    nvgCircle(vg, cx, flowerCy, s * 0.018)
    nvgFillColor(vg, INK.jiao(0.88))
    nvgFill(vg)
    -- 暖色径向光晕覆盖花蕊区域
    nvgBeginPath(vg)
    nvgCircle(vg, cx, flowerCy, s * 0.045)
    nvgFillPaint(vg, nvgRadialGradient(vg, cx, flowerCy,
        s * 0.008, s * 0.042,
        nvgRGBA(215, 175, 60, 50),
        nvgRGBA(200, 160, 45, 0)))
    nvgFill(vg)

    -- 花茎（更粗壮）
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx, flowerCy + s * 0.22)
    nvgBezierTo(vg,
        cx + s * 0.04, cy + s * 0.28,
        cx - s * 0.05, cy + s * 0.42,
        cx - s * 0.02, cy + s * 0.62)
    nvgStrokeWidth(vg, s * 0.038)
    nvgLineCap(vg, NVG_ROUND)
    nvgStrokeColor(vg, INK.zhong(0.72))
    nvgStroke(vg)

    -- R10：去掉花茎飞白（消除底部白斑）

    -- R7：三片叶（更大更饱满，掌状裂叶特征）
    local leafDefs = {
        { dir = -1, ox = -0.10, oy = 0.24, lenX = 0.42, lenY = -0.12, w = 0.15 },
        { dir =  1, ox = 0.06,  oy = 0.36, lenX = 0.38, lenY = -0.08, w = 0.13 },
        { dir = -1, ox = -0.02, oy = 0.45, lenX = 0.30, lenY = 0.05,  w = 0.11 },
    }

    for li, ld in ipairs(leafDefs) do
        local lx = cx + ld.ox * s
        local ly = cy + ld.oy * s
        local sway = math.sin(t * 0.5 + li * 2.0) * s * 0.008
        local tipX = lx + ld.dir * ld.lenX * s + sway
        local tipY = ly + ld.lenY * s

        nvgBeginPath(vg)
        nvgMoveTo(vg, lx, ly)
        nvgBezierTo(vg,
            lx + ld.dir * ld.lenX * s * 0.5 + sway, ly - ld.w * s * 0.6,
            tipX - ld.dir * ld.lenX * s * 0.1, tipY - ld.w * s * 0.2,
            tipX, tipY)
        nvgBezierTo(vg,
            tipX - ld.dir * ld.lenX * s * 0.1, tipY + ld.w * s * 0.3,
            lx + ld.dir * ld.lenX * s * 0.4 + sway, ly + ld.w * s * 0.7,
            lx, ly + ld.w * s * 0.15)
        nvgClosePath(vg)
        -- R18：菊叶墨韵渐变（与兰叶/竹叶统一手法：根浓→尖淡）
        nvgFillPaint(vg, nvgLinearGradient(vg,
            lx, ly, tipX, tipY,
            INK.nong(0.38),
            INK.qing(0.18)))
        nvgFill(vg)
        -- 叠加汁绿
        nvgFillPaint(vg, nvgLinearGradient(vg,
            lx, ly, tipX, tipY,
            COLOR.zhuLv(0.22),
            COLOR.zhuQing(0.08)))
        nvgFill(vg)

        -- 叶脉
        nvgBeginPath(vg)
        nvgMoveTo(vg, lx, ly + ld.w * s * 0.05)
        nvgBezierTo(vg,
            lx + ld.dir * ld.lenX * s * 0.4 + sway, ly + ld.lenY * s * 0.3,
            tipX - ld.dir * ld.lenX * s * 0.15, tipY + ld.w * s * 0.05,
            tipX, tipY)
        nvgStrokeWidth(vg, 0.6)
        nvgStrokeColor(vg, INK.zhong(0.45))
        nvgStroke(vg)
    end

    -- R10：移除底部墨渍飞溅（消除底部杂斑）
end

-- ============================================================================
-- 印章/山水 (Seal & Landscape) — R3：更大更饱满
-- ============================================================================

local function drawSeal(cx, cy, s)
    local t = globalTime

    -- R10：整体构图重排 — 山水居中偏上，印章右下角小巧
    -- 远山（整体上移，更舒展的山势）
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx - s * 0.72, cy + s * 0.05)
    nvgBezierTo(vg, cx - s * 0.42, cy - s * 0.28,
                    cx - s * 0.14, cy - s * 0.45,
                    cx + s * 0.06, cy - s * 0.22)
    nvgBezierTo(vg, cx + s * 0.16, cy - s * 0.12,
                    cx + s * 0.38, cy - s * 0.35,
                    cx + s * 0.72, cy + s * 0.05)
    nvgLineTo(vg, cx - s * 0.72, cy + s * 0.05)
    nvgClosePath(vg)
    nvgFillColor(vg, COLOR.shanQing(0.32))
    nvgFill(vg)

    drawInkWash(cx - s * 0.1, cy - s * 0.30, s * 0.16, 0.25)

    -- R13：远山皴法纹理（短斜线模拟披麻皴）
    for ci = 1, 8 do
        local cunX = cx + (hash(ci * 311) - 0.5) * s * 0.8
        local cunY = cy - s * 0.10 - hash(ci * 331) * s * 0.28
        local cunLen = s * (0.03 + hash(ci * 351) * 0.04)
        local cunAngle = 0.3 + hash(ci * 371) * 0.8
        nvgBeginPath(vg)
        nvgMoveTo(vg, cunX, cunY)
        nvgLineTo(vg, cunX + math.cos(cunAngle) * cunLen, cunY + math.sin(cunAngle) * cunLen)
        nvgStrokeWidth(vg, 0.5 + hash(ci * 391) * 0.4)
        nvgStrokeColor(vg, COLOR.shanQing(0.18 + hash(ci * 411) * 0.10))
        nvgStroke(vg)
    end

    -- R19：山间雾气 — 远山与近山之间的空气透视（白→透明水平渐变带）
    local fogY = cy + s * 0.02
    local fogH = s * 0.18
    nvgBeginPath(vg)
    nvgRect(vg, cx - s * 0.72, fogY - fogH * 0.5, s * 1.44, fogH)
    nvgFillPaint(vg, nvgLinearGradient(vg,
        cx, fogY - fogH * 0.5,
        cx, fogY + fogH * 0.5,
        nvgRGBA(XUAN[1], XUAN[2], XUAN[3], 0),
        nvgRGBA(XUAN[1], XUAN[2], XUAN[3], 45)))
    nvgFill(vg)
    -- 雾气微动（宽幅低频水平漂移）
    local fogDrift = math.sin(t * 0.3) * s * 0.04
    nvgBeginPath(vg)
    nvgRect(vg, cx - s * 0.50 + fogDrift, fogY - fogH * 0.25, s * 1.0, fogH * 0.6)
    nvgFillPaint(vg, nvgRadialGradient(vg,
        cx + fogDrift, fogY,
        s * 0.10, s * 0.50,
        nvgRGBA(XUAN[1], XUAN[2], XUAN[3], 32),
        nvgRGBA(XUAN[1], XUAN[2], XUAN[3], 0)))
    nvgFill(vg)

    -- 近山（浓墨，略低于远山）
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx - s * 0.62, cy + s * 0.18)
    nvgBezierTo(vg, cx - s * 0.38, cy - s * 0.02,
                    cx - s * 0.14, cy - s * 0.12,
                    cx + s * 0.10, cy + s * 0.02)
    nvgBezierTo(vg, cx + s * 0.22, cy + s * 0.10,
                    cx + s * 0.40, cy - s * 0.02,
                    cx + s * 0.62, cy + s * 0.18)
    nvgLineTo(vg, cx - s * 0.62, cy + s * 0.18)
    nvgClosePath(vg)
    nvgFillColor(vg, INK.dan(0.68))
    nvgFill(vg)

    -- 近山纹理
    drawInkWash(cx - s * 0.12, cy + s * 0.02, s * 0.08, 0.25)

    -- 树木剪影（精简到3棵，间距更均匀）
    local trees = {
        { cx - s * 0.28, cy - s * 0.02, 0.10 },
        { cx - s * 0.08, cy + s * 0.0,  0.08 },
        { cx + s * 0.35, cy + s * 0.04, 0.09 },
    }
    for ti, tree in ipairs(trees) do
        local tx, ty, th = tree[1], tree[2], tree[3]
        nvgBeginPath(vg)
        nvgMoveTo(vg, tx, ty)
        nvgLineTo(vg, tx, ty - s * th)
        nvgStrokeWidth(vg, 0.9)
        nvgStrokeColor(vg, INK.nong(0.58))
        nvgStroke(vg)
        nvgBeginPath(vg)
        nvgCircle(vg, tx, ty - s * th - s * 0.018, s * 0.030)
        nvgFillColor(vg, INK.zhong(0.50))
        nvgFill(vg)
    end

    -- 水面（减少层数到4层，更精致）
    for wi = 1, 4 do
        local wy = cy + s * (0.22 + wi * 0.08)
        local wLen = s * (0.55 - wi * 0.05)
        local sway = math.sin(t * 0.5 + wi * 0.7) * s * 0.028
        local wAlpha = 0.35 - wi * 0.05

        nvgBeginPath(vg)
        nvgMoveTo(vg, cx - wLen + sway, wy)
        for wx = -wLen, wLen, s * 0.06 do
            local waveY = wy + math.sin(wx / s * 9 + t * 0.8 + wi) * s * 0.014
            nvgLineTo(vg, cx + wx + sway, waveY)
        end
        nvgStrokeWidth(vg, 0.8 + (4 - wi) * 0.2)
        nvgStrokeColor(vg, INK.qing(wAlpha))
        nvgStroke(vg)
    end

    -- R10：印章缩小并移到右下角（不再喧宾夺主）
    local sealSize = s * 0.22
    local sealX = cx + s * 0.32
    local sealY = cy + s * 0.38

    -- 印泥晕染
    nvgBeginPath(vg)
    nvgRect(vg, sealX - sealSize, sealY - sealSize,
               sealSize * 2, sealSize * 2)
    nvgFillPaint(vg, nvgBoxGradient(vg,
        sealX - sealSize * 0.55, sealY - sealSize * 0.55,
        sealSize * 1.1, sealSize * 1.1, 1, sealSize * 0.4,
        nvgRGBA(ZHUSHA[1], ZHUSHA[2], ZHUSHA[3], 40),
        nvgRGBA(ZHUSHA[1], ZHUSHA[2], ZHUSHA[3], 0)))
    nvgFill(vg)

    -- 印章主体
    nvgBeginPath(vg)
    nvgRect(vg, sealX - sealSize * 0.5, sealY - sealSize * 0.5,
               sealSize, sealSize)
    nvgFillColor(vg, nvgRGBA(ZHUSHA[1], ZHUSHA[2], ZHUSHA[3], 195))
    nvgFill(vg)

    -- 印章边框
    nvgBeginPath(vg)
    nvgRect(vg, sealX - sealSize * 0.5, sealY - sealSize * 0.5,
               sealSize, sealSize)
    nvgStrokeWidth(vg, 1.8)
    nvgStrokeColor(vg, nvgRGBA(ZHUSHA[1] - 35, ZHUSHA[2] - 12, ZHUSHA[3] - 8, 215))
    nvgStroke(vg)

    -- 印文（"画" 字的简化篆刻）
    local ls = sealSize * 0.35
    local lc = nvgRGBA(248, 238, 222, 215)
    -- 外框
    nvgBeginPath(vg)
    nvgRect(vg, sealX - ls * 0.9, sealY - ls * 0.9, ls * 1.8, ls * 1.8)
    nvgStrokeWidth(vg, 1.0)
    nvgStrokeColor(vg, lc)
    nvgStroke(vg)
    -- 横划
    nvgBeginPath(vg)
    nvgMoveTo(vg, sealX - ls * 0.65, sealY - ls * 0.3)
    nvgLineTo(vg, sealX + ls * 0.65, sealY - ls * 0.3)
    nvgStrokeWidth(vg, 1.0)
    nvgStrokeColor(vg, lc)
    nvgStroke(vg)
    -- 横划
    nvgBeginPath(vg)
    nvgMoveTo(vg, sealX - ls * 0.65, sealY + ls * 0.3)
    nvgLineTo(vg, sealX + ls * 0.65, sealY + ls * 0.3)
    nvgStroke(vg)
    -- 竖划
    nvgBeginPath(vg)
    nvgMoveTo(vg, sealX, sealY - ls * 0.7)
    nvgLineTo(vg, sealX, sealY + ls * 0.7)
    nvgStroke(vg)
    -- 短横
    nvgBeginPath(vg)
    nvgMoveTo(vg, sealX - ls * 0.4, sealY)
    nvgLineTo(vg, sealX + ls * 0.4, sealY)
    nvgStrokeWidth(vg, 0.8)
    nvgStroke(vg)

    -- 磨损痕迹
    for mi = 1, 12 do
        local mx = sealX - sealSize * 0.5 + hash(mi * 601) * sealSize
        local my = sealY - sealSize * 0.5 + hash(mi * 701) * sealSize
        local mr = 0.8 + hash(mi * 801) * 3.0
        nvgBeginPath(vg)
        nvgCircle(vg, mx, my, mr)
        nvgFillColor(vg, nvgRGBA(XUAN[1], XUAN[2], XUAN[3],
            math.floor(130 + hash(mi * 901) * 100)))
        nvgFill(vg)
    end
end

-- ============================================================================
-- 标题与标注
-- ============================================================================

local function drawTitle(W, H)
    nvgFontFaceId(vg, fontNormal)
    nvgTextAlign(vg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)

    local titleY = cards[1].y - 42

    -- 多层墨晕
    nvgFontSize(vg, 32)
    nvgFontBlur(vg, 8)
    nvgFillColor(vg, nvgRGBA(35, 28, 18, 30))
    nvgText(vg, W / 2, titleY, "水墨丹青", nil)

    nvgFontBlur(vg, 4)
    nvgFillColor(vg, nvgRGBA(30, 25, 16, 55))
    nvgText(vg, W / 2, titleY, "水墨丹青", nil)

    nvgFontBlur(vg, 1.5)
    nvgFillColor(vg, nvgRGBA(25, 20, 12, 90))
    nvgText(vg, W / 2, titleY, "水墨丹青", nil)

    nvgFontBlur(vg, 0)
    nvgFillColor(vg, INK.jiao(0.94))
    nvgText(vg, W / 2, titleY, "水墨丹青", nil)

    -- 副标题
    nvgFontSize(vg, 11)
    nvgFillColor(vg, INK.dan(0.55))
    nvgText(vg, W / 2, titleY + 21, "Ink Wash Icons — 梅兰竹菊", nil)

    -- 水墨横线
    local lineY = titleY + 34
    drawBrushLine(W / 2 - 85, lineY, W / 2 + 85, lineY, 1.8, INK.qing, 0.38)
end

local function drawCardLabels(c, idx)
    local x, y, w, h = c.x, c.y, c.w, c.h

    nvgFontFaceId(vg, fontNormal)
    nvgTextAlign(vg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)

    -- 分隔线
    nvgBeginPath(vg)
    nvgMoveTo(vg, x + w * 0.2, y + h - 34)
    nvgLineTo(vg, x + w * 0.8, y + h - 34)
    nvgStrokeWidth(vg, 0.4)
    nvgStrokeColor(vg, INK.qing(0.3))
    nvgStroke(vg)

    -- 中文名
    nvgFontSize(vg, 18)
    nvgFillColor(vg, INK.nong(0.9))
    nvgText(vg, x + w / 2, y + h - 22, c.label, nil)

    -- 英文名
    nvgFontSize(vg, 7.5)
    nvgFillColor(vg, INK.dan(0.42))
    nvgText(vg, x + w / 2, y + h - 10, c.subLabel, nil)
end

-- ============================================================================
-- 底部装饰
-- ============================================================================

local function drawBottomDecor(W, H)
    local y = cards[1].y + cardH + 20

    nvgBeginPath(vg)
    nvgMoveTo(vg, W * 0.15, y)
    nvgBezierTo(vg, W * 0.3, y - 3, W * 0.7, y + 3, W * 0.85, y)
    nvgStrokeWidth(vg, 1.3)
    nvgStrokeColor(vg, INK.dan(0.3))
    nvgStroke(vg)

    for _, px in ipairs({ W * 0.15, W * 0.85 }) do
        nvgBeginPath(vg)
        nvgCircle(vg, px, y, 2.8)
        nvgFillColor(vg, INK.zhong(0.48))
        nvgFill(vg)
    end

    -- 底部小印章
    local sealX = W / 2
    local sealY = y + 20
    local ss = 9
    nvgBeginPath(vg)
    nvgRoundedRect(vg, sealX - ss, sealY - ss, ss * 2, ss * 2, 1)
    nvgFillColor(vg, nvgRGBA(ZHUSHA[1], ZHUSHA[2], ZHUSHA[3], 135))
    nvgFill(vg)
    nvgBeginPath(vg)
    nvgMoveTo(vg, sealX - ss * 0.5, sealY)
    nvgLineTo(vg, sealX + ss * 0.5, sealY)
    nvgMoveTo(vg, sealX, sealY - ss * 0.5)
    nvgLineTo(vg, sealX, sealY + ss * 0.5)
    nvgStrokeWidth(vg, 0.9)
    nvgStrokeColor(vg, nvgRGBA(248, 238, 222, 165))
    nvgStroke(vg)
end

-- ============================================================================
-- 主渲染
-- ============================================================================

local drawFns = {}

function Start()
    SampleStart()
    vg = nvgCreate(1)
    if not vg then
        print("ERROR: Failed to create NanoVG context")
        return
    end
    fontNormal = nvgCreateFont(vg, "sans", "Fonts/MiSans-Regular.ttf")

    drawFns = { drawPlumBlossom, drawOrchid, drawBamboo, drawChrysanthemum, drawSeal }

    SampleInitMouseMode(MM_FREE)
    SubscribeToEvent(vg, "NanoVGRender", "HandleRender")
    print("=== LG1-05 R4: Ink Wash Icons Started ===")
end

function Stop()
    if vg then
        nvgDelete(vg)
        vg = nil
    end
end

function HandleRender(eventType, eventData)
    if not vg then return end

    local dpr = graphics:GetDPR()
    local physW = graphics:GetWidth()
    local physH = graphics:GetHeight()

    nvgBeginFrame(vg, physW, physH, 1.0)
    nvgScale(vg, dpr, dpr)

    local W, H = recalcLayout()
    globalTime = GetTime():GetElapsedTime()

    drawXuanPaperBg(W, H)
    drawTitle(W, H)

    for i = 1, 5 do
        local c = cards[i]
        drawCard(c, i)

        nvgSave(vg)
        -- R3：更小的 inset(3)，更大的 iconS(0.82)
        local iconInset = 3
        local labelHeight = 38
        nvgIntersectScissor(vg, c.x + iconInset, c.y + iconInset,
            c.w - iconInset * 2, c.h - labelHeight)
        local iconCx = c.x + c.w / 2
        local iconCy = c.y + (c.h - labelHeight) / 2
        local iconS = math.min(c.w - iconInset * 2, c.h - labelHeight - 4) * 0.82
        drawFns[i](iconCx, iconCy, iconS)
        nvgRestore(vg)

        drawCardLabels(c, i)
    end

    drawBottomDecor(W, H)

    nvgEndFrame(vg)
end
