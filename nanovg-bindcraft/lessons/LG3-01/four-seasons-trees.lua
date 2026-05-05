-- ============================================================================
-- LG3-01: 四季树木 — 搬nana 风格 2.5D (R9)
-- 风格: Monkey Mart 式 2.5D 卡通 — 蓬松树冠 + 圆柱树干 + 平滑三区光影
-- 核心: 9瓣贝塞尔 × 平滑暗侧渐变(无暗斑) × rim light × 渐变叶簇 × 碎叶
-- R7: +中景装饰(灌木/蘑菇/南瓜/冰晶) +明暗交界带 +动画增强(摇摆/粒子翻转)
-- 分辨率: Mode B (系统逻辑分辨率)
-- ============================================================================

require "LuaScripts/Utilities/Sample"

-- ============================================================================
-- 全局变量
-- ============================================================================
local vg = nil
local fontNormal = -1
local globalTime = 0

-- Mode B 分辨率
local physW, physH = 0, 0
local dpr = 1.0
local logicalW, logicalH = 0, 0

-- ============================================================================
-- 2.5D 光照参数 (统一光源: 左上方)
-- ============================================================================
local LIGHT_DIR_X = -0.55   -- 光从左上来 (负=左)
local LIGHT_DIR_Y = -0.7    -- 光从上面来 (负=上)

-- ============================================================================
-- 搬nana 四季配色体系 (2.5D 增强)
-- ============================================================================
local C = {
    -- === 春 Spring ===
    spring = {
        skyTop      = {175, 210, 255},
        skyBottom   = {225, 238, 255},
        ground      = {120, 195, 82},
        groundFar   = {145, 215, 105},   -- 远处草地 (透视)
        groundNear  = {95, 170, 62},     -- 近处草地
        groundShade = {85, 155, 55},

        trunk       = {160, 115, 72},
        trunkDark   = {118, 80, 45},     -- 暗面
        trunkLight  = {195, 155, 108},   -- 亮面
        trunkHigh   = {220, 185, 140},   -- 高光
        bark        = {130, 90, 52},

        canopyBase  = {50, 128, 58},     -- 球体暗面底色
        canopyMid   = {80, 170, 80},     -- 中间色
        canopyLight = {125, 210, 115},   -- 受光面
        canopyHigh  = {175, 235, 160},   -- 高光区
        canopyRim   = {180, 240, 170},   -- 边缘光
        canopyAO    = {30, 85, 35},      -- 环境遮蔽

        blossom1    = {255, 185, 205},
        blossom2    = {255, 205, 220},
        blossom3    = {255, 225, 238},
        blossomCenter = {255, 155, 175},

        particle    = {255, 195, 215},
        shadowCol   = {40, 70, 30},      -- 地面阴影色 (偏绿)
        label       = "Spring",
    },

    -- === 夏 Summer ===
    summer = {
        skyTop      = {65, 158, 255},
        skyBottom   = {150, 210, 255},
        ground      = {72, 165, 48},
        groundFar   = {95, 190, 70},
        groundNear  = {55, 140, 35},
        groundShade = {45, 125, 28},

        trunk       = {145, 105, 62},
        trunkDark   = {105, 72, 38},
        trunkLight  = {180, 140, 92},
        trunkHigh   = {205, 170, 120},
        bark        = {115, 78, 42},

        canopyBase  = {28, 105, 40},
        canopyMid   = {48, 145, 55},
        canopyLight = {78, 180, 72},
        canopyHigh  = {120, 210, 105},
        canopyRim   = {130, 220, 115},
        canopyAO    = {18, 72, 25},

        particle    = {255, 255, 195},
        shadowCol   = {30, 60, 22},
        label       = "Summer",
    },

    -- === 秋 Autumn ===
    autumn = {
        skyTop      = {195, 165, 125},
        skyBottom   = {235, 210, 175},
        ground      = {165, 148, 85},
        groundFar   = {185, 170, 105},
        groundNear  = {142, 125, 68},
        groundShade = {128, 112, 58},

        trunk       = {135, 92, 55},
        trunkDark   = {95, 62, 32},
        trunkLight  = {172, 128, 82},
        trunkHigh   = {198, 158, 108},
        bark        = {108, 72, 40},

        canopyBase  = {165, 68, 25},
        canopyMid   = {210, 120, 35},
        canopyLight = {242, 170, 52},
        canopyHigh  = {255, 208, 85},
        canopyRim   = {255, 218, 100},
        canopyAO    = {120, 45, 15},

        leaf1       = {205, 65, 32},
        leaf2       = {238, 150, 38},
        leaf3       = {248, 198, 58},

        particle    = {228, 118, 38},
        shadowCol   = {80, 60, 25},
        label       = "Autumn",
    },

    -- === 冬 Winter ===
    winter = {
        skyTop      = {165, 185, 212},
        skyBottom   = {205, 215, 232},
        ground      = {225, 232, 242},
        groundFar   = {238, 242, 250},
        groundNear  = {210, 218, 232},
        groundShade = {195, 205, 222},

        trunk       = {115, 85, 62},
        trunkDark   = {82, 58, 40},
        trunkLight  = {148, 118, 88},
        trunkHigh   = {175, 148, 115},
        bark        = {95, 68, 45},

        canopyBase  = {95, 120, 102},
        canopyMid   = {128, 152, 135},
        canopyLight = {160, 185, 168},
        canopyHigh  = {192, 215, 198},
        canopyRim   = {200, 222, 208},
        canopyAO    = {65, 85, 72},

        snow1       = {238, 242, 255},
        snow2       = {220, 232, 248},
        snow3       = {255, 255, 255},
        snowShade   = {200, 215, 240},

        particle    = {228, 238, 255},
        shadowCol   = {150, 165, 185},
        label       = "Winter",
    },

    shadow    = {55, 40, 28},
    labelText = {255, 255, 255},
    labelBg   = {0, 0, 0},
}

-- ============================================================================
-- 粒子系统
-- ============================================================================
local MAX_PARTICLES = 35

local particles = { spring = {}, summer = {}, autumn = {}, winter = {} }

local function spawnParticle(season, cx, cy, cellW, cellH)
    local p = {}
    if season == "spring" then
        p.x = cx + (math.random() - 0.5) * cellW * 0.45
        p.y = cy - cellH * 0.12 + math.random() * cellH * 0.08
        p.vx = (math.random() - 0.25) * 14
        p.vy = math.random() * 11 + 7
        p.size = math.random() * 3 + 2
        p.rotation = math.random() * math.pi * 2
        p.rotSpeed = (math.random() - 0.5) * 3
        p.maxLife = math.random() * 2.5 + 1.5
    elseif season == "summer" then
        p.x = cx + (math.random() - 0.5) * cellW * 0.3
        p.y = cy - cellH * 0.18 + (math.random() - 0.5) * cellH * 0.18
        p.vx = 0
        p.vy = -math.random() * 4 - 2
        p.size = math.random() * 2.2 + 1
        p.rotation = 0
        p.rotSpeed = 0
        p.maxLife = math.random() * 1.4 + 0.7
    elseif season == "autumn" then
        p.x = cx + (math.random() - 0.5) * cellW * 0.5
        p.y = cy - cellH * 0.12 + math.random() * cellH * 0.04
        p.vx = (math.random() - 0.5) * 18
        p.vy = math.random() * 14 + 9
        p.size = math.random() * 3.5 + 2.5
        p.rotation = math.random() * math.pi * 2
        p.rotSpeed = (math.random() - 0.5) * 4
        p.maxLife = math.random() * 3.0 + 2.0
    elseif season == "winter" then
        p.x = cx + (math.random() - 0.5) * cellW * 0.65
        p.y = cy - cellH * 0.38 + math.random() * cellH * 0.04
        p.vx = (math.random() - 0.5) * 7
        p.vy = math.random() * 9 + 4
        p.size = math.random() * 2.2 + 1
        p.rotation = math.random() * math.pi * 2
        p.rotSpeed = (math.random() - 0.5) * 1.2
        p.maxLife = math.random() * 3.5 + 2.0
    end
    p.life = 0
    p.type = math.random(1, 3)
    return p
end

local function initParticles(season, cx, cy, cellW, cellH)
    particles[season] = {}
    for i = 1, MAX_PARTICLES do
        local p = spawnParticle(season, cx, cy, cellW, cellH)
        p.life = math.random() * p.maxLife
        particles[season][i] = p
    end
end

-- ============================================================================
-- 辅助绘图
-- ============================================================================
local function rgba(c, a)
    return nvgRGBA(c[1], c[2], c[3], a or 255)
end

local function drawCircle(cx, cy, r, col, a)
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy, r)
    nvgFillColor(vg, rgba(col, a or 255))
    nvgFill(vg)
end

local function drawEllipse(cx, cy, rx, ry, col, a)
    nvgBeginPath(vg)
    nvgEllipse(vg, cx, cy, rx, ry)
    nvgFillColor(vg, rgba(col, a or 255))
    nvgFill(vg)
end

local function lerpColor(c1, c2, t)
    t = math.max(0, math.min(1, t))
    return {
        c1[1] + (c2[1] - c1[1]) * t,
        c1[2] + (c2[2] - c1[2]) * t,
        c1[3] + (c2[3] - c1[3]) * t,
    }
end

-- ============================================================================
-- 2.5D 投射阴影 (偏移椭圆, 从光源对侧投射)
-- ============================================================================
local function drawCastShadow(cx, groundY, radius, season)
    local s = C[season]
    -- 阴影偏移方向: 与光源相反
    local offsetX = -LIGHT_DIR_X * radius * 0.4
    local shadowCx = cx + offsetX
    local shadowRx = radius * 0.75
    local shadowRy = radius * 0.18

    -- 多层模糊阴影 (由浅到深)
    for layer = 3, 1, -1 do
        local expand = layer * 0.15
        local alpha = math.floor(22 / layer)
        nvgBeginPath(vg)
        nvgEllipse(vg, shadowCx, groundY + shadowRy * 0.1,
                       shadowRx * (1 + expand), shadowRy * (1 + expand))
        nvgFillPaint(vg, nvgRadialGradient(vg,
            shadowCx, groundY + shadowRy * 0.1,
            shadowRx * 0.1, shadowRx * (1 + expand),
            rgba(s.shadowCol, alpha + 15),
            rgba(s.shadowCol, 0)))
        nvgFill(vg)
    end

    -- 接触阴影 (更深, 更小)
    nvgBeginPath(vg)
    nvgEllipse(vg, cx, groundY + 1, radius * 0.22, shadowRy * 0.4)
    nvgFillPaint(vg, nvgRadialGradient(vg,
        cx, groundY + 1, radius * 0.05, radius * 0.22,
        rgba(s.shadowCol, 55),
        rgba(s.shadowCol, 0)))
    nvgFill(vg)
end

-- ============================================================================
-- 2.5D 圆柱树干 (径向明暗 + 边缘暗收 + 高光条)
-- ============================================================================
local function drawTrunk25D(cx, baseY, trunkW, trunkH, season, swayAngle)
    local s = C[season]
    local halfW = trunkW * 0.5

    nvgSave(vg)
    nvgTranslate(vg, cx, baseY)
    nvgRotate(vg, swayAngle)

    local bottomW = halfW * 1.3
    local topW = halfW * 0.7

    -- === 圆柱主体 (径向渐变模拟: 中心亮, 两侧暗) ===
    -- 先画暗色底
    nvgBeginPath(vg)
    nvgMoveTo(vg, -bottomW, 0)
    nvgBezierTo(vg, -bottomW * 0.9, -trunkH * 0.3,
                     -topW * 1.1, -trunkH * 0.7,
                     -topW, -trunkH)
    nvgLineTo(vg, topW, -trunkH)
    nvgBezierTo(vg, topW * 1.1, -trunkH * 0.7,
                     bottomW * 0.9, -trunkH * 0.3,
                     bottomW, 0)
    nvgClosePath(vg)
    nvgFillColor(vg, rgba(s.trunkDark))
    nvgFill(vg)

    -- 中间亮面 (偏左, 受光侧)
    local lightShift = -halfW * 0.15  -- 光从左来, 亮面偏左
    nvgBeginPath(vg)
    nvgMoveTo(vg, -bottomW * 0.55 + lightShift, 0)
    nvgBezierTo(vg, -bottomW * 0.5 + lightShift, -trunkH * 0.3,
                     -topW * 0.5 + lightShift, -trunkH * 0.7,
                     -topW * 0.45 + lightShift, -trunkH)
    nvgLineTo(vg, topW * 0.5 + lightShift, -trunkH)
    nvgBezierTo(vg, topW * 0.55 + lightShift, -trunkH * 0.7,
                     bottomW * 0.55 + lightShift, -trunkH * 0.3,
                     bottomW * 0.5 + lightShift, 0)
    nvgClosePath(vg)
    nvgFillColor(vg, rgba(s.trunk))
    nvgFill(vg)

    -- 高光条 (窄, 偏左)
    nvgBeginPath(vg)
    local hlX = lightShift - halfW * 0.08
    local hlW = halfW * 0.22
    nvgMoveTo(vg, hlX - hlW * 0.5, -trunkH * 0.05)
    nvgBezierTo(vg, hlX - hlW * 0.4, -trunkH * 0.35,
                     hlX - hlW * 0.35, -trunkH * 0.65,
                     hlX - hlW * 0.3, -trunkH * 0.95)
    nvgLineTo(vg, hlX + hlW * 0.3, -trunkH * 0.95)
    nvgBezierTo(vg, hlX + hlW * 0.35, -trunkH * 0.65,
                     hlX + hlW * 0.4, -trunkH * 0.35,
                     hlX + hlW * 0.5, -trunkH * 0.05)
    nvgClosePath(vg)
    nvgFillColor(vg, rgba(s.trunkHigh, 70))
    nvgFill(vg)

    -- 右侧暗边 (边缘收暗 = 圆柱感)
    nvgBeginPath(vg)
    nvgMoveTo(vg, bottomW * 0.6, 0)
    nvgBezierTo(vg, bottomW * 0.65, -trunkH * 0.3,
                     topW * 0.7, -trunkH * 0.7,
                     topW * 0.65, -trunkH)
    nvgLineTo(vg, topW, -trunkH)
    nvgBezierTo(vg, topW * 1.1, -trunkH * 0.7,
                     bottomW * 0.9, -trunkH * 0.3,
                     bottomW, 0)
    nvgClosePath(vg)
    nvgFillColor(vg, rgba(s.trunkDark, 80))
    nvgFill(vg)

    -- 树皮纹理弧线 (R6: 加粗+更多条)
    for i = 1, 5 do
        local t = i * 0.17
        local bx = lightShift + (i - 3) * halfW * 0.14
        nvgBeginPath(vg)
        nvgMoveTo(vg, bx, -trunkH * (t - 0.04))
        nvgBezierTo(vg, bx + halfW * 0.12, -trunkH * (t + 0.05),
                         bx - halfW * 0.06, -trunkH * (t + 0.12),
                         bx + halfW * 0.08, -trunkH * (t + 0.18))
        nvgStrokeColor(vg, rgba(s.bark, 48))
        nvgStrokeWidth(vg, 1.1)
        nvgStroke(vg)
    end

    -- 树根
    nvgStrokeWidth(vg, 2.0)
    nvgStrokeColor(vg, rgba(s.trunkDark, 70))
    nvgBeginPath(vg)
    nvgMoveTo(vg, -bottomW * 1.35, 2)
    nvgQuadTo(vg, -bottomW * 1.1, -trunkH * 0.04, -bottomW * 0.6, 0)
    nvgStroke(vg)
    nvgBeginPath(vg)
    nvgMoveTo(vg, bottomW * 1.25, 2)
    nvgQuadTo(vg, bottomW * 1.0, -trunkH * 0.03, bottomW * 0.5, 0)
    nvgStroke(vg)

    nvgRestore(vg)
end

-- ============================================================================
-- 2.5D 树冠 (R6: 蓬松轮廓 + 平滑光影 + 渐变叶簇 + rim light)
-- ============================================================================

--- 画蓬松团状树冠轮廓 (连续三次贝塞尔封闭路径)
--- R5: 更多凸瓣(9个) + 更大幅度差异 + 底部宽平 + 子凸瓣微扰
local function buildCanopyPath(R, timeOffset)
    timeOffset = timeOffset or 0
    -- 9瓣团状轮廓: 顶部高凸、两侧宽展、底部平缓
    -- r值差异更大 → 蓬松自然; 底部r小 → 底平
    local lobes = {
        { angle = -2.35, r = 0.88 },  -- 左下肩 (底部平)
        { angle = -1.85, r = 1.08 },  -- 左侧凸
        { angle = -1.35, r = 0.98 },  -- 左上凹
        { angle = -0.70, r = 1.18 },  -- 顶偏左 (最高凸瓣)
        { angle = -0.05, r = 1.10 },  -- 正顶
        { angle =  0.55, r = 1.15 },  -- 顶偏右 (高凸)
        { angle =  1.15, r = 0.95 },  -- 右上凹
        { angle =  1.70, r = 1.05 },  -- 右侧凸
        { angle =  2.30, r = 0.85 },  -- 右下肩 (底部平)
    }

    -- 微扰: 每瓣 r 值加一点时间相关抖动 → 更活泛
    for i, lobe in ipairs(lobes) do
        lobe.r = lobe.r + math.sin(timeOffset * 0.7 + i * 1.7) * 0.02
    end

    -- 起点: 底部中间偏左
    local startAngle = -2.75
    local startR = 0.82  -- 底部收敛
    local sx = math.cos(startAngle) * R * startR
    local sy = math.sin(startAngle) * R * startR
    nvgMoveTo(vg, sx, sy)

    -- 用三次贝塞尔逐段连接 → 比二次更光滑、弧度可控
    for i, lobe in ipairs(lobes) do
        local lx = math.cos(lobe.angle) * R * lobe.r
        local ly = math.sin(lobe.angle) * R * lobe.r

        local prevAngle = (i == 1) and startAngle or lobes[i-1].angle
        local prevR = (i == 1) and startR or lobes[i-1].r
        -- 两个控制点: 一个贴近前点方向外凸, 一个贴近当前点方向外凸
        local span = lobe.angle - prevAngle
        local cp1Angle = prevAngle + span * 0.33
        local cp2Angle = prevAngle + span * 0.67
        -- 凸出量 = 两端r的平均 + 额外外鼓
        local bulge = (prevR + lobe.r) * 0.5 + 0.12
        local cp1R = R * bulge
        local cp2R = R * bulge
        nvgBezierTo(vg,
            math.cos(cp1Angle) * cp1R, math.sin(cp1Angle) * cp1R,
            math.cos(cp2Angle) * cp2R, math.sin(cp2Angle) * cp2R,
            lx, ly)
    end

    -- 闭合: 最后一瓣 → 起点, 底部走一条较平的弧
    local lastAngle = lobes[#lobes].angle
    local lastR = lobes[#lobes].r
    local span = (startAngle + math.pi * 2) - lastAngle
    local cp1Angle = lastAngle + span * 0.33
    local cp2Angle = lastAngle + span * 0.67
    local closeBulge = (lastR + startR) * 0.5 + 0.05  -- 底部少外鼓 → 平
    nvgBezierTo(vg,
        math.cos(cp1Angle) * R * closeBulge, math.sin(cp1Angle) * R * closeBulge,
        math.cos(cp2Angle) * R * closeBulge, math.sin(cp2Angle) * R * closeBulge,
        sx, sy)
end

local function drawCanopy25D(cx, cy, radius, season, swayAngle, time)
    local s = C[season]

    nvgSave(vg)
    nvgTranslate(vg, cx, cy)
    nvgRotate(vg, swayAngle * 0.5)

    local breathe = 1.0 + math.sin(time * 1.1) * 0.008
    local R = radius * breathe

    -- === 1. 暗色底层 (整体轮廓 — 最深色打底) ===
    nvgBeginPath(vg)
    buildCanopyPath(R, time)
    nvgFillColor(vg, rgba(s.canopyBase))
    nvgFill(vg)

    -- === 2. 主体立体渐变: 斜向线性 (R7: 加大对比, 暗端用AO色) ===
    nvgBeginPath(vg)
    buildCanopyPath(R * 0.97, time)
    nvgFillPaint(vg, nvgLinearGradient(vg,
        -R * 0.45, -R * 0.90,   -- 起点: 左上受光
         R * 0.45,  R * 0.70,   -- 终点: 右下背光
        rgba(s.canopyLight, 255),
        rgba(s.canopyBase, 210)))  -- R7: 终点用更深的canopyBase
    nvgFill(vg)

    -- === 3. 受光面柔光 (R7: 更亮更大, 推高明暗反差) ===
    local hlX = LIGHT_DIR_X * R * 0.32
    local hlY = LIGHT_DIR_Y * R * 0.38
    nvgBeginPath(vg)
    nvgEllipse(vg, hlX, hlY, R * 0.68, R * 0.58)
    nvgFillPaint(vg, nvgRadialGradient(vg,
        hlX, hlY, R * 0.05, R * 0.62,
        rgba(s.canopyHigh, 115),   -- R7: 95→115
        rgba(s.canopyHigh, 0)))
    nvgFill(vg)

    -- === 3.5. 受光面二级提亮 (集中亮斑) ===
    local hl2X = hlX * 0.55
    local hl2Y = hlY * 0.45 - R * 0.12
    nvgBeginPath(vg)
    nvgEllipse(vg, hl2X, hl2Y, R * 0.30, R * 0.22)
    nvgFillPaint(vg, nvgRadialGradient(vg,
        hl2X, hl2Y, R * 0.03, R * 0.28,
        rgba(s.canopyHigh, 80),    -- R7: 65→80
        rgba(s.canopyHigh, 0)))
    nvgFill(vg)

    -- === 4. 底部环境遮蔽 (R7: AO更深, 压住底部) ===
    nvgBeginPath(vg)
    nvgEllipse(vg, R * 0.08, R * 0.42, R * 0.80, R * 0.40)
    nvgFillPaint(vg, nvgRadialGradient(vg,
        R * 0.08, R * 0.65, R * 0.05, R * 0.52,
        rgba(s.canopyAO, 130),     -- R7: 110→130
        rgba(s.canopyAO, 0)))
    nvgFill(vg)

    -- === 4.5. 暗侧平滑阴影 (R7: 范围更大, 更深) ===
    nvgBeginPath(vg)
    nvgEllipse(vg, R * 0.32, R * 0.08, R * 0.62, R * 0.68)
    nvgFillPaint(vg, nvgRadialGradient(vg,
        R * 0.32, R * 0.08, R * 0.08, R * 0.58,
        rgba(s.canopyAO, 80),      -- R7: 65→80
        rgba(s.canopyAO, 0)))
    nvgFill(vg)
    -- 右肩暗带
    nvgBeginPath(vg)
    nvgEllipse(vg, R * 0.55, -R * 0.10, R * 0.38, R * 0.52)
    nvgFillPaint(vg, nvgRadialGradient(vg,
        R * 0.55, -R * 0.10, R * 0.05, R * 0.35,
        rgba(s.canopyBase, 60),    -- R7: 50→60
        rgba(s.canopyBase, 0)))
    nvgFill(vg)

    -- === 4.8. 明暗交界色温带 (R7新增: 暖光→冷暗的过渡带) ===
    -- 在明暗交界处叠一条微暖色带, 模拟次表面散射
    local sssCol = lerpColor(s.canopyLight, s.canopyHigh, 0.6)
    nvgBeginPath(vg)
    nvgEllipse(vg, R * 0.05, -R * 0.10, R * 0.25, R * 0.65)
    nvgFillPaint(vg, nvgRadialGradient(vg,
        R * 0.05, -R * 0.10, R * 0.03, R * 0.22,
        rgba(sssCol, 35),
        rgba(sssCol, 0)))
    nvgFill(vg)

    -- === 5. 叶簇纹理 (R8: 加大+呼吸动画+斑驳光斑) ===
    -- 受光侧: 叶形贝塞尔印章 (加大尺寸, 带微呼吸缩放)
    local leafStamps = {
        { x=-0.28, y=-0.52, sz=0.14, rot= 0.4 },
        { x= 0.08, y=-0.68, sz=0.13, rot=-0.3 },
        { x=-0.52, y=-0.22, sz=0.12, rot= 0.7 },
        { x= 0.32, y=-0.40, sz=0.13, rot=-0.5 },
        { x=-0.05, y=-0.82, sz=0.11, rot= 0.2 },
        { x=-0.40, y=-0.48, sz=0.11, rot= 1.1 },
        { x= 0.45, y=-0.18, sz=0.12, rot=-0.8 },
        { x=-0.15, y=-0.35, sz=0.10, rot= 0.6 },
        { x= 0.22, y=-0.58, sz=0.10, rot=-1.0 },
    }
    for idx, ls in ipairs(leafStamps) do
        -- R8: 呼吸微缩放 (按距中心距离做相位延迟)
        local dist = math.sqrt(ls.x * ls.x + ls.y * ls.y)
        local breathPhase = time * 1.3 + dist * 4.0 + idx * 0.9
        local breathScale = 1.0 + math.sin(breathPhase) * 0.06
        local lsz = ls.sz * R * breathScale
        nvgSave(vg)
        nvgTranslate(vg, ls.x * R, ls.y * R)
        nvgRotate(vg, ls.rot + math.sin(time * 0.8 + idx * 1.2) * 0.05)
        -- 叶形路径: 尖→宽→尖 (贝塞尔叶片)
        nvgBeginPath(vg)
        nvgMoveTo(vg, 0, -lsz)
        nvgBezierTo(vg, lsz * 0.7, -lsz * 0.3,
                         lsz * 0.7,  lsz * 0.3,
                         0, lsz)
        nvgBezierTo(vg, -lsz * 0.7,  lsz * 0.3,
                         -lsz * 0.7, -lsz * 0.3,
                         0, -lsz)
        -- R8: 提高 alpha 增强可见度
        nvgFillPaint(vg, nvgRadialGradient(vg,
            0, 0, lsz * 0.1, lsz * 0.75,
            rgba(s.canopyHigh, 70),
            rgba(s.canopyHigh, 0)))
        nvgFill(vg)
        -- R9: 叶形细描边 (让叶片轮廓可读)
        nvgStrokeWidth(vg, math.max(0.6, lsz * 0.08))
        nvgStrokeColor(vg, rgba(s.canopyLight, 45))
        nvgStroke(vg)
        -- R9: 叶脉中线
        nvgBeginPath(vg)
        nvgMoveTo(vg, 0, -lsz * 0.85)
        nvgBezierTo(vg, lsz * 0.05, -lsz * 0.3,
                        -lsz * 0.05, lsz * 0.3,
                         0, lsz * 0.85)
        nvgStrokeWidth(vg, math.max(0.4, lsz * 0.05))
        nvgStrokeColor(vg, rgba(s.canopyHigh, 38))
        nvgStroke(vg)
        nvgRestore(vg)
    end

    -- === 5.2. 斑驳光斑 (dappled sunlight on lit side) ===
    local dapples = {
        { x=-0.20, y=-0.65, rx=0.06, ry=0.04 },
        { x= 0.15, y=-0.50, rx=0.05, ry=0.035 },
        { x=-0.38, y=-0.38, rx=0.045, ry=0.03 },
        { x= 0.05, y=-0.78, rx=0.04, ry=0.03 },
    }
    for di, dp in ipairs(dapples) do
        local flicker = 0.7 + math.sin(time * 1.5 + di * 2.1) * 0.3
        nvgBeginPath(vg)
        nvgEllipse(vg, dp.x * R, dp.y * R, dp.rx * R, dp.ry * R)
        nvgFillPaint(vg, nvgRadialGradient(vg,
            dp.x * R, dp.y * R, 0, dp.rx * R * 0.9,
            rgba(s.canopyHigh, math.floor(45 * flicker)),
            rgba(s.canopyHigh, 0)))
        nvgFill(vg)
    end

    -- === 5.5. 边缘碎叶 (R8: 加大+呼吸+更多数量) ===
    local leaflets = {
        { angle=-1.6, dist=1.04, sz=0.08, rot= 0.3 },
        { angle=-0.5, dist=1.06, sz=0.07, rot=-0.6 },
        { angle= 0.3, dist=1.05, sz=0.09, rot= 0.8 },
        { angle= 1.4, dist=1.03, sz=0.07, rot=-0.2 },
        { angle=-0.9, dist=1.07, sz=0.07, rot= 1.0 },
        { angle= 0.8, dist=1.05, sz=0.08, rot=-0.9 },
        { angle=-2.0, dist=1.03, sz=0.06, rot= 0.5 },
        { angle= 1.9, dist=1.02, sz=0.06, rot=-0.4 },
        { angle=-1.2, dist=1.05, sz=0.06, rot= 0.7 },
        { angle= 0.0, dist=1.06, sz=0.07, rot=-1.1 },
    }
    for li, lf in ipairs(leaflets) do
        -- R9: 分层异步摇摆 (上部振幅大, 下部小) + 呼吸
        local isUpper = (lf.angle < 0 and lf.angle > -math.pi)
        local swayExtra = math.sin(time * 1.2 + li * 0.8) * (isUpper and 0.04 or 0.015)
        local lfBreath = 1.0 + math.sin(time * 1.6 + li * 1.4) * 0.10
        local effAngle = lf.angle + swayExtra
        local lfx = math.cos(effAngle) * R * lf.dist
        local lfy = math.sin(effAngle) * R * lf.dist
        local isLitSide = (lf.angle < 0 and lf.angle > -math.pi)
        local lfCol = isLitSide and s.canopyLight or s.canopyBase
        local lfAlpha = isLitSide and 75 or 55
        local lsz = lf.sz * R * lfBreath
        nvgSave(vg)
        nvgTranslate(vg, lfx, lfy)
        nvgRotate(vg, lf.rot + lf.angle + math.sin(time * 0.9 + li * 1.7) * 0.06)
        nvgBeginPath(vg)
        nvgMoveTo(vg, 0, -lsz)
        nvgBezierTo(vg, lsz*0.6, -lsz*0.2, lsz*0.6, lsz*0.2, 0, lsz)
        nvgBezierTo(vg, -lsz*0.6, lsz*0.2, -lsz*0.6, -lsz*0.2, 0, -lsz)
        nvgFillColor(vg, rgba(lfCol, lfAlpha))
        nvgFill(vg)
        nvgRestore(vg)
    end

    -- === 6. 边缘暗收 (轮廓描边) ===
    nvgBeginPath(vg)
    buildCanopyPath(R * 0.98, time)
    nvgStrokeWidth(vg, R * 0.035)
    nvgStrokeColor(vg, rgba(s.canopyAO, 38))
    nvgStroke(vg)

    -- === 6.5. 背光边缘光 Rim Light (R7: 加粗+提亮) ===
    nvgBeginPath(vg)
    nvgArc(vg, 0, 0, R * 0.93, 0.3, 1.9, NVG_CW)
    nvgStrokeWidth(vg, R * 0.03)        -- R7: 0.025→0.03
    nvgStrokeColor(vg, rgba(s.canopyRim, 52))  -- R7: 40→52
    nvgStroke(vg)

    -- === 7. 极微弱高光点 (磨砂哑光) ===
    drawCircle(hlX * 0.4, hlY * 0.4, R * 0.035, {255, 255, 255}, 28)

    nvgRestore(vg)
end

-- ============================================================================
-- 春季: 花朵 (2.5D — 带阴影和高光)
-- ============================================================================
local function drawSpringBlossoms25D(cx, cy, radius, time)
    local s = C.spring
    local breathe = 1.0 + math.sin(time * 1.1) * 0.01

    local positions = {
        {-0.28, -0.55, 0.17},
        { 0.38, -0.48, 0.19},
        {-0.52, -0.18, 0.14},
        { 0.48,  0.02, 0.15},
        { 0.02, -0.72, 0.20},
        {-0.18,  0.22, 0.13},
        { 0.28,  0.28, 0.12},
        {-0.48, -0.45, 0.11},
    }

    for i, bp in ipairs(positions) do
        local bx = cx + bp[1] * radius * breathe
        local by = cy + bp[2] * radius * breathe
        local br = bp[3] * radius

        -- 花瓣阴影 (略偏下)
        local petalR = br * 0.45
        for p = 0, 4 do
            local angle = p * math.pi * 2 / 5 + time * 0.25 + i
            local px = bx + math.cos(angle) * petalR * 0.5
            local py = by + math.sin(angle) * petalR * 0.5
            -- 阴影
            drawCircle(px + 1, py + 1, petalR * 0.45, s.blossomCenter, 40)
        end
        -- 花瓣
        local colors = {s.blossom1, s.blossom2, s.blossom3}
        local col = colors[(i % 3) + 1]
        for p = 0, 4 do
            local angle = p * math.pi * 2 / 5 + time * 0.25 + i
            local px = bx + math.cos(angle) * petalR * 0.5
            local py = by + math.sin(angle) * petalR * 0.5
            -- 花瓣带渐变 (内深外浅)
            nvgBeginPath(vg)
            nvgCircle(vg, px, py, petalR * 0.45)
            nvgFillPaint(vg, nvgRadialGradient(vg, px, py,
                petalR * 0.05, petalR * 0.45,
                rgba(s.blossomCenter, 180),
                rgba(col, 190)))
            nvgFill(vg)
        end
        -- 花芯
        drawCircle(bx, by, petalR * 0.25, s.blossomCenter, 220)
        drawCircle(bx - petalR * 0.06, by - petalR * 0.06, petalR * 0.1, {255, 255, 255}, 80)
    end
end

-- ============================================================================
-- 冬季积雪 (R4: 树冠顶部薄雪层, 不是半球包裹)
-- ============================================================================
local function drawWinterSnow25D(cx, cy, radius, time)
    local s = C.winter
    local breathe = 1.0 + math.sin(time * 1.1) * 0.008
    local R = radius * breathe

    nvgSave(vg)

    -- === 主雪层: 只覆盖树冠顶部约1/4, 轻薄积雪 ===
    nvgBeginPath(vg)
    -- 收窄左右范围, 只覆盖顶部冠幅
    local snowLeft = cx - R * 0.55
    local snowRight = cx + R * 0.58
    local snowTopY = cy - R * 0.96  -- 顶部贴近树冠顶

    -- 上沿: 贴合树冠弧度 (从左到右, 范围缩小)
    nvgMoveTo(vg, snowLeft, cy - R * 0.72)
    nvgQuadTo(vg, cx - R * 0.45, cy - R * 0.92, cx - R * 0.15, snowTopY)
    nvgQuadTo(vg, cx + R * 0.1, cy - R * 1.02, cx + R * 0.30, cy - R * 0.93)
    nvgQuadTo(vg, cx + R * 0.48, cy - R * 0.85, snowRight, cy - R * 0.70)

    -- 下沿: 不规则融雪波浪 (从右到左, 上移到~0.6R处)
    nvgBezierTo(vg, snowRight - R * 0.03, cy - R * 0.60,
                     cx + R * 0.35, cy - R * 0.58,
                     cx + R * 0.15, cy - R * 0.62)
    nvgBezierTo(vg, cx - R * 0.05, cy - R * 0.55,
                     cx - R * 0.20, cy - R * 0.63,
                     cx - R * 0.35, cy - R * 0.58)
    nvgBezierTo(vg, cx - R * 0.45, cy - R * 0.56,
                     snowLeft + R * 0.06, cy - R * 0.65,
                     snowLeft, cy - R * 0.72)
    nvgClosePath(vg)

    -- 雪面渐变: 上白下微蓝灰 (哑光)
    nvgFillPaint(vg, nvgLinearGradient(vg,
        cx, snowTopY, cx, cy - R * 0.55,
        rgba(s.snow3, 235),
        rgba(s.snow1, 215)))
    nvgFill(vg)

    -- === 雪面受光 (左上偏亮) ===
    nvgBeginPath(vg)
    nvgEllipse(vg, cx - R * 0.10, cy - R * 0.85, R * 0.28, R * 0.12)
    nvgFillColor(vg, rgba(s.snow3, 55))
    nvgFill(vg)

    -- === 下缘阴影线 (积雪与树冠交界的细微暗带) ===
    nvgBeginPath(vg)
    nvgMoveTo(vg, snowLeft + R * 0.04, cy - R * 0.70)
    nvgBezierTo(vg, cx - R * 0.2, cy - R * 0.56,
                     cx + R * 0.15, cy - R * 0.54,
                     snowRight - R * 0.04, cy - R * 0.68)
    nvgStrokeWidth(vg, 1.2)
    nvgStrokeColor(vg, rgba(s.snowShade, 45))
    nvgStroke(vg)

    -- === 边缘小雪堆 (融雪痕迹, 更小更少) ===
    drawCircle(cx + R * 0.25, cy - R * 0.60, R * 0.04, s.snow3, 180)
    drawCircle(cx - R * 0.30, cy - R * 0.62, R * 0.035, s.snow1, 165)

    nvgRestore(vg)
end

-- ============================================================================
-- 粒子更新 & 绘制
-- ============================================================================
local function updateAndDrawParticles(season, cx, cy, cellW, cellH, dt)
    local pool = particles[season]

    for i = 1, #pool do
        local p = pool[i]
        p.life = p.life + dt

        if p.life >= p.maxLife then
            pool[i] = spawnParticle(season, cx, cy, cellW, cellH)
            pool[i].life = 0
            p = pool[i]
        end

        if season == "autumn" then
            p.x = p.x + (p.vx + math.sin(p.life * 3 + i) * 7) * dt
        else
            p.x = p.x + p.vx * dt
        end
        p.y = p.y + p.vy * dt
        p.rotation = p.rotation + (p.rotSpeed or 0) * dt

        local lifeT = p.life / p.maxLife
        local alpha = 1.0
        if lifeT < 0.15 then alpha = lifeT / 0.15
        elseif lifeT > 0.7 then alpha = (1.0 - lifeT) / 0.3 end
        alpha = math.max(0, math.min(1, alpha))
        local a = math.floor(alpha * 175)

        nvgSave(vg)
        nvgTranslate(vg, p.x, p.y)
        nvgRotate(vg, p.rotation)

        if season == "spring" then
            local colors = {C.spring.blossom1, C.spring.blossom2, C.spring.blossom3}
            nvgBeginPath(vg)
            nvgEllipse(vg, 0, 0, p.size, p.size * 0.55)
            nvgFillColor(vg, rgba(colors[p.type], a))
            nvgFill(vg)
        elseif season == "summer" then
            nvgBeginPath(vg)
            nvgCircle(vg, 0, 0, p.size)
            nvgFillPaint(vg, nvgRadialGradient(vg, 0, 0, 0, p.size,
                nvgRGBA(255, 255, 215, a), nvgRGBA(255, 255, 195, 0)))
            nvgFill(vg)
        elseif season == "autumn" then
            local colors = {C.autumn.leaf1, C.autumn.leaf2, C.autumn.leaf3}
            local sz = p.size
            nvgBeginPath(vg)
            nvgMoveTo(vg, 0, -sz)
            nvgBezierTo(vg, sz * 0.8, -sz * 0.3, sz * 0.8, sz * 0.3, 0, sz)
            nvgBezierTo(vg, -sz * 0.8, sz * 0.3, -sz * 0.8, -sz * 0.3, 0, -sz)
            nvgFillColor(vg, rgba(colors[p.type], a))
            nvgFill(vg)
            nvgBeginPath(vg)
            nvgMoveTo(vg, 0, -sz * 0.6)
            nvgLineTo(vg, 0, sz * 0.6)
            nvgStrokeColor(vg, rgba(colors[p.type], math.floor(a * 0.4)))
            nvgStrokeWidth(vg, 0.5)
            nvgStroke(vg)
        elseif season == "winter" then
            nvgBeginPath(vg)
            nvgCircle(vg, 0, 0, p.size * 0.55)
            nvgFillColor(vg, rgba(C.winter.snow3, a))
            nvgFill(vg)
            nvgBeginPath(vg)
            nvgCircle(vg, 0, 0, p.size)
            nvgFillPaint(vg, nvgRadialGradient(vg, 0, 0, 0, p.size,
                nvgRGBA(228, 238, 255, math.floor(a * 0.25)),
                nvgRGBA(228, 238, 255, 0)))
            nvgFill(vg)
        end

        nvgRestore(vg)
    end
end

-- ============================================================================
-- 地面细节 (2.5D)
-- ============================================================================
local function drawGroundDetails(cx, groundY, cellW, season, time)
    local s = C[season]

    if season == "spring" then
        for i = 1, 6 do
            local fx = cx + (i / 7.0 - 0.5) * cellW * 0.75
            local fy = groundY - 2
            local fr = 2.2 + math.sin(time + i * 1.3) * 0.4
            -- 花影
            drawEllipse(fx + 1, fy + 2, fr * 0.7, fr * 0.3, s.shadowCol, 25)
            -- 花朵
            drawCircle(fx, fy, fr, s.blossom1, 185)
            drawCircle(fx - fr * 0.15, fy - fr * 0.15, fr * 0.35, {255, 220, 80}, 200)
            -- 茎
            nvgBeginPath(vg)
            nvgMoveTo(vg, fx, fy + fr)
            nvgLineTo(vg, fx + 0.5, fy + fr + 5)
            nvgStrokeColor(vg, rgba({75, 155, 55}, 140))
            nvgStrokeWidth(vg, 1.2)
            nvgStroke(vg)
        end
    elseif season == "summer" then
        for i = 1, 8 do
            local gx = cx + (i / 9.0 - 0.5) * cellW * 0.8
            local gy = groundY
            local gh = 5 + math.sin(time * 1.5 + i) * 1.5
            nvgBeginPath(vg)
            nvgMoveTo(vg, gx - 1.5, gy)
            nvgQuadTo(vg, gx - 0.5, gy - gh, gx, gy - gh - 2)
            nvgStrokeColor(vg, rgba(s.groundFar, 170))
            nvgStrokeWidth(vg, 1.5)
            nvgStroke(vg)
            nvgBeginPath(vg)
            nvgMoveTo(vg, gx + 1.5, gy)
            nvgQuadTo(vg, gx + 0.5, gy - gh, gx, gy - gh - 1)
            nvgStroke(vg)
        end
    elseif season == "autumn" then
        for i = 1, 5 do
            local lx = cx + (i / 6.0 - 0.5) * cellW * 0.65
            local ly = groundY - 1
            local lr = 2.8 + math.sin(i * 2.7) * 0.7
            local colors = {s.leaf1, s.leaf2, s.leaf3}
            local col = colors[(i % 3) + 1]
            -- 叶影
            drawEllipse(lx + 1, ly + 1.5, lr, lr * 0.35, s.shadowCol, 20)
            nvgSave(vg)
            nvgTranslate(vg, lx, ly)
            nvgRotate(vg, i * 0.8 + 0.3)
            nvgBeginPath(vg)
            nvgEllipse(vg, 0, 0, lr, lr * 0.45)
            nvgFillColor(vg, rgba(col, 155))
            nvgFill(vg)
            nvgRestore(vg)
        end
    elseif season == "winter" then
        for i = 1, 4 do
            local sx = cx + (i / 5.0 - 0.5) * cellW * 0.65
            local sy = groundY
            local sr = 6 + math.sin(i * 3.1) * 2
            -- 小雪堆 (2.5D: 径向渐变)
            nvgBeginPath(vg)
            nvgEllipse(vg, sx, sy - sr * 0.25, sr, sr * 0.45)
            nvgFillPaint(vg, nvgRadialGradient(vg,
                sx + LIGHT_DIR_X * sr * 0.2, sy - sr * 0.35,
                sr * 0.1, sr * 0.8,
                rgba(s.snow3, 210),
                rgba(s.snow2, 160)))
            nvgFill(vg)
        end
    end
end

-- ============================================================================
-- 2.5D 天空 (多层深度)
-- ============================================================================
local function drawSky(x, y, w, h, season)
    local s = C[season]

    -- 天空渐变
    nvgBeginPath(vg)
    nvgRect(vg, x, y, w, h)
    nvgFillPaint(vg, nvgLinearGradient(vg, x, y, x, y + h,
        rgba(s.skyTop), rgba(s.skyBottom)))
    nvgFill(vg)

    -- 太阳 / 冬日太阳
    if season == "summer" then
        local sunX = x + w * 0.78
        local sunY = y + h * 0.14
        local sunR = math.min(w, h) * 0.055

        -- 大光晕 (2层)
        nvgBeginPath(vg)
        nvgCircle(vg, sunX, sunY, sunR * 4)
        nvgFillPaint(vg, nvgRadialGradient(vg, sunX, sunY, sunR, sunR * 4,
            nvgRGBA(255, 240, 175, 25), nvgRGBA(255, 240, 175, 0)))
        nvgFill(vg)
        nvgBeginPath(vg)
        nvgCircle(vg, sunX, sunY, sunR * 2)
        nvgFillPaint(vg, nvgRadialGradient(vg, sunX, sunY, sunR * 0.5, sunR * 2,
            nvgRGBA(255, 245, 195, 50), nvgRGBA(255, 245, 195, 0)))
        nvgFill(vg)

        -- 太阳球体 (2.5D 径向渐变)
        nvgBeginPath(vg)
        nvgCircle(vg, sunX, sunY, sunR)
        nvgFillPaint(vg, nvgRadialGradient(vg,
            sunX + sunR * 0.2, sunY - sunR * 0.2,
            sunR * 0.1, sunR,
            nvgRGBA(255, 250, 220, 255),
            nvgRGBA(255, 225, 120, 230)))
        nvgFill(vg)
    elseif season == "winter" then
        local sunX = x + w * 0.72
        local sunY = y + h * 0.18
        local sunR = math.min(w, h) * 0.045
        nvgBeginPath(vg)
        nvgCircle(vg, sunX, sunY, sunR * 3)
        nvgFillPaint(vg, nvgRadialGradient(vg, sunX, sunY, sunR * 0.5, sunR * 3,
            nvgRGBA(255, 250, 238, 22), nvgRGBA(255, 250, 238, 0)))
        nvgFill(vg)
        nvgBeginPath(vg)
        nvgCircle(vg, sunX, sunY, sunR)
        nvgFillPaint(vg, nvgRadialGradient(vg,
            sunX + sunR * 0.15, sunY - sunR * 0.15,
            sunR * 0.1, sunR,
            nvgRGBA(255, 252, 242, 180),
            nvgRGBA(245, 240, 228, 140)))
        nvgFill(vg)
    end

    -- 云 (2.5D: 底部暗边)
    local cloudY = y + h * 0.12
    local cloudX = x + w * 0.22 + math.sin(globalTime * 0.12) * w * 0.03
    local cr = math.min(w, h) * 0.04

    if season == "winter" then
        -- 灰云
        local gc = {208, 216, 228}
        drawCircle(cloudX, cloudY, cr, gc, 75)
        drawCircle(cloudX - cr * 0.85, cloudY + cr * 0.12, cr * 0.68, gc, 65)
        drawCircle(cloudX + cr * 0.9, cloudY + cr * 0.08, cr * 0.72, gc, 70)
        -- 底部暗
        drawEllipse(cloudX, cloudY + cr * 0.4, cr * 1.2, cr * 0.2, {180, 190, 208}, 30)
    else
        drawCircle(cloudX, cloudY, cr, {255, 255, 255}, 95)
        drawCircle(cloudX - cr * 0.82, cloudY + cr * 0.12, cr * 0.65, {255, 255, 255}, 85)
        drawCircle(cloudX + cr * 0.88, cloudY + cr * 0.08, cr * 0.7, {255, 255, 255}, 90)
        -- 底部暗边 (2.5D 云体积感)
        drawEllipse(cloudX, cloudY + cr * 0.35, cr * 1.1, cr * 0.18, {200, 210, 225}, 25)
        -- 顶部亮
        drawCircle(cloudX - cr * 0.1, cloudY - cr * 0.2, cr * 0.35, {255, 255, 255}, 50)
    end
end

-- ============================================================================
-- 2.5D 地面 (透视渐变: 远浅近深 + 微弱横纹)
-- ============================================================================
local function drawGround(x, y, w, h, season)
    local s = C[season]

    -- 主渐变 (远→近: 亮→暗, 模拟透视)
    nvgBeginPath(vg)
    nvgRect(vg, x, y, w, h)
    nvgFillPaint(vg, nvgLinearGradient(vg, x, y, x, y + h,
        rgba(s.groundFar), rgba(s.groundNear)))
    nvgFill(vg)

    -- 顶部受光边
    nvgBeginPath(vg)
    nvgRect(vg, x, y, w, 2.5)
    nvgFillPaint(vg, nvgLinearGradient(vg, x, y, x, y + 2.5,
        rgba(s.groundFar, 180),
        rgba(s.groundFar, 0)))
    nvgFill(vg)

    -- 微弱横纹 (纹理感)
    for i = 1, 3 do
        local ly = y + h * (i * 0.25)
        nvgBeginPath(vg)
        nvgMoveTo(vg, x, ly)
        nvgLineTo(vg, x + w, ly)
        nvgStrokeColor(vg, rgba(s.groundShade, 15))
        nvgStrokeWidth(vg, 0.8)
        nvgStroke(vg)
    end
end

-- ============================================================================
-- 单棵完整 2.5D 树
-- ============================================================================
local function drawTree(cx, groundY, treeH, season, time, cellW, cellH)
    local s = C[season]

    local swayFreq = 0.8
    local swayAmp = 0.018  -- R9: 提高基础振幅 0.012→0.018
    if season == "autumn" then swayAmp = 0.028 end
    if season == "winter" then swayFreq = 0.5; swayAmp = 0.012 end
    local swayAngle = math.sin(time * swayFreq) * swayAmp

    local trunkH = treeH * 0.32
    local trunkW = treeH * 0.14
    -- 各季轮廓微分化: 夏最丰满, 冬最紧缩, 春/秋居中微差
    local seasonScale = { spring = 1.00, summer = 1.04, autumn = 0.98, winter = 0.95 }
    local canopyR = treeH * 0.38 * (seasonScale[season] or 1.0)

    -- 投射阴影
    drawCastShadow(cx, groundY, canopyR, season)

    -- 树干
    drawTrunk25D(cx, groundY, trunkW, trunkH, season, swayAngle)

    -- 树冠
    local canopyCy = groundY - trunkH - canopyR * 0.5
    drawCanopy25D(cx, canopyCy, canopyR, season, swayAngle, time)

    -- 季节装饰
    if season == "spring" then
        drawSpringBlossoms25D(cx, canopyCy, canopyR, time)
    elseif season == "winter" then
        drawWinterSnow25D(cx, canopyCy, canopyR, time)
    end

    -- 地面细节
    drawGroundDetails(cx, groundY, cellW, season, time)

    -- 粒子
    updateAndDrawParticles(season, cx, canopyCy, cellW, cellH, 0.016)
end

-- ============================================================================
-- 季节标签 (2.5D: 磨砂玻璃感)
-- ============================================================================
local function drawSeasonLabel(cx, y, label)
    nvgFontFace(vg, "sans")
    nvgFontSize(vg, 17)
    nvgTextAlign(vg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)

    local tw = 68
    local th = 23
    local lx = cx - tw / 2
    local ly = y - th / 2

    -- 磨砂背景
    nvgBeginPath(vg)
    nvgRoundedRect(vg, lx, ly, tw, th, 11)
    nvgFillColor(vg, nvgRGBA(0, 0, 0, 75))
    nvgFill(vg)

    -- 顶部亮边 (玻璃感)
    nvgBeginPath(vg)
    nvgRoundedRect(vg, lx + 1, ly + 1, tw - 2, th * 0.4, 10)
    nvgFillColor(vg, nvgRGBA(255, 255, 255, 15))
    nvgFill(vg)

    -- 文字
    nvgFillColor(vg, nvgRGBA(255, 255, 255, 215))
    nvgText(vg, cx, y, label, nil)
end

-- ============================================================================
-- 分割线
-- ============================================================================
local function drawDividers(w, h)
    nvgStrokeColor(vg, nvgRGBA(255, 255, 255, 50))
    nvgStrokeWidth(vg, 1.5)
    nvgBeginPath(vg)
    nvgMoveTo(vg, 0, h * 0.5)
    nvgLineTo(vg, w, h * 0.5)
    nvgStroke(vg)
    nvgBeginPath(vg)
    nvgMoveTo(vg, w * 0.5, 0)
    nvgLineTo(vg, w * 0.5, h)
    nvgStroke(vg)
end

-- ============================================================================
-- 主渲染
-- ============================================================================
local particlesInited = false

local function renderScene()
    local w = logicalW
    local h = logicalH
    local cellW = w * 0.5
    local cellH = h * 0.5

    local skyRatio = 0.62
    local groundRatio = 0.38

    local seasons = {
        { key = "spring", col = 0, row = 0 },
        { key = "summer", col = 1, row = 0 },
        { key = "autumn", col = 0, row = 1 },
        { key = "winter", col = 1, row = 1 },
    }

    if not particlesInited then
        for _, s in ipairs(seasons) do
            local cx = s.col * cellW + cellW * 0.5
            local cy = s.row * cellH + cellH * 0.5
            initParticles(s.key, cx, cy - cellH * 0.05, cellW, cellH)
        end
        particlesInited = true
    end

    for _, s in ipairs(seasons) do
        local x = s.col * cellW
        local y = s.row * cellH

        nvgSave(vg)
        nvgScissor(vg, x, y, cellW, cellH)

        drawSky(x, y, cellW, cellH * skyRatio, s.key)

        local groundTop = y + cellH * skyRatio
        drawGround(x, groundTop, cellW, cellH * groundRatio, s.key)

        local treeCx = x + cellW * 0.5
        local treeGroundY = groundTop + 3
        local treeH = cellH * 0.55
        drawTree(treeCx, treeGroundY, treeH, s.key, globalTime, cellW, cellH)

        drawSeasonLabel(x + cellW * 0.5, y + cellH - 17, C[s.key].label)

        nvgResetScissor(vg)
        nvgRestore(vg)
    end

    drawDividers(w, h)
end

-- ============================================================================
-- 引擎回调
-- ============================================================================
function Start()
    vg = nvgCreate(1)
    if not vg then
        log:Write(LOG_ERROR, "Failed to create NanoVG context")
        return
    end

    fontNormal = nvgCreateFont(vg, "sans", "Fonts/MiSans-Regular.ttf")
    if fontNormal < 0 then
        log:Write(LOG_ERROR, "Failed to load font")
    end

    SubscribeToEvent(vg, "NanoVGRender", "HandleNanoVGRender")
    SubscribeToEvent("Update", "HandleUpdate")

    log:Write(LOG_INFO, "[LG3-01] Four Seasons Trees 2.5D initialized (Mode B)")
end

function Stop()
    if vg then nvgDelete(vg); vg = nil end
end

---@param eventType string
---@param eventData UpdateEventData
function HandleUpdate(eventType, eventData)
    local dt = eventData["TimeStep"]:GetFloat()
    globalTime = globalTime + dt

    physW = graphics:GetWidth()
    physH = graphics:GetHeight()
    dpr = graphics:GetDPR()
    logicalW = physW / dpr
    logicalH = physH / dpr
end

function HandleNanoVGRender(eventType, eventData)
    if not vg or logicalW <= 0 or logicalH <= 0 then return end
    nvgBeginFrame(vg, logicalW, logicalH, dpr)
    renderScene()
    nvgEndFrame(vg)
end
