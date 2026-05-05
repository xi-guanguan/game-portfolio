-- ============================================================================
-- LG2-01: Q版角色集合 — 搬nana 风格  (R3: 动画+造型+配件)
-- 风格: Monkey Mart 式「3D预渲染→2D输出」卡通 — 圆润、饱满、高饱和、磨砂哑光
-- 核心: 5个Q版角色 + 表情过渡 + 瞳孔注视 + 配件 + idle差异化动画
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

-- 表情系统
local EXPR_HAPPY     = 1
local EXPR_SURPRISED = 2
local EXPR_SAD       = 3
local EXPR_ANGRY     = 4
local EXPR_NAMES = { "HAPPY 😊", "SURPRISED 😮", "SAD 😢", "ANGRY 😠" }

local currentExpr = EXPR_HAPPY
local prevExpr = EXPR_HAPPY
local exprCycleTimer = 0
local EXPR_CYCLE_INTERVAL = 3.0

-- 表情过渡 (R2新增)
local exprTransition = 0   -- 0=完全旧表情, 1=完全新表情
local EXPR_TRANSITION_SPEED = 5.0  -- 过渡速度

-- 眨眼系统
local blinkTimer = 0
local nextBlinkTime = 2.5
local isBlinking = false
local BLINK_DURATION = 0.12

-- R3: 瞳孔注视微动
local gazeX = 0  -- -1 ~ +1
local gazeTimer = 0
local nextGazeTime = 1.5

-- R3: 小鸡跳跃
local chickHopPhase = 0

-- R3: 随机歪头 (全角色)
local headTiltAngle = 0
local headTiltTimer = 0
local nextHeadTiltTime = 4.0

-- ============================================================================
-- 搬nana 配色体系 (暖底色系 + 磨砂哑光)
-- ============================================================================
local C = {
    -- 背景 & 环境
    skyTop       = {200, 220, 245},
    skyBottom    = {245, 235, 220},
    grassTop     = {140, 210, 90},
    grassMid     = {120, 195, 75},
    grassBottom  = {100, 175, 60},
    cloud        = {255, 255, 255},
    dirtEdge     = {210, 190, 155},

    -- 小猴 (主角)
    monkey       = {195, 135, 80},
    monkeyShade  = {165, 105, 55},
    monkeyFace   = {245, 215, 175},
    monkeyBelly  = {255, 228, 180},
    monkeyEar    = {230, 190, 140},
    monkeyHairDark = {145, 95, 50},  -- R2: 毛发暗线

    -- 小兔
    bunny        = {255, 240, 245},
    bunnyShade   = {240, 215, 225},
    bunnyPink    = {255, 175, 195},
    bunnyInner   = {255, 200, 215},
    bunnyBlush   = {255, 155, 165},
    bunnyFluff   = {255, 250, 252},  -- R2: 绒毛高光

    -- 小熊
    bear         = {175, 125, 80},
    bearShade    = {145, 100, 60},
    bearBelly    = {230, 200, 165},
    bearSnout    = {220, 195, 160},
    bearNose     = {50, 35, 25},
    apron        = {255, 250, 242},
    apronShade   = {235, 228, 218},
    apronStitch  = {215, 205, 192},  -- R2: 针线色

    -- 小猫
    cat          = {215, 215, 225},
    catShade     = {185, 185, 200},
    catWhite     = {245, 245, 250},
    catStripe    = {170, 170, 188},
    catNose      = {235, 160, 155},
    catIris      = {95, 160, 85},    -- R2: 虹膜绿

    -- 小鸡
    chick        = {255, 218, 70},
    chickShade   = {240, 195, 45},
    chickWing    = {255, 200, 50},
    chickBeak    = {255, 150, 35},
    chickComb    = {235, 80, 65},
    chickFeet    = {240, 155, 40},
    chickFluff   = {255, 230, 110},  -- R2: 羽绒高光

    -- 通用
    eyeWhite     = {255, 255, 255},
    eyeBlack     = {35, 25, 20},
    eyeShine     = {255, 255, 255},
    mouthDark    = {130, 65, 50},
    cheekBlush   = {255, 160, 140},
    shadow       = {80, 55, 35},

    -- R2: 环境反射色
    envReflect   = {130, 195, 80},

    -- R3: 配件色
    banana       = {255, 220, 50},
    bananaShade  = {230, 185, 30},
    bananaTip    = {145, 115, 45},
    carrot       = {245, 140, 40},
    carrotShade  = {215, 110, 25},
    carrotGreen  = {90, 180, 65},
}

-- ============================================================================
-- 辅助函数
-- ============================================================================

--- RGBA 快捷
local function rgba(c, a)
    return nvgRGBA(c[1], c[2], c[3], a or 255)
end

--- 带柔和渐变的椭圆 (磨砂感: 微弱top→bottom明暗)
local function drawSoftEllipse(cx, cy, rx, ry, col, shadeCol, shadeRatio)
    shadeRatio = shadeRatio or 0.55
    nvgBeginPath(vg)
    nvgEllipse(vg, cx, cy, rx, ry)
    nvgFillPaint(vg, nvgLinearGradient(vg, cx, cy - ry, cx, cy + ry * shadeRatio,
        rgba(col), rgba(shadeCol or col)))
    nvgFill(vg)
end

--- 带柔和渐变的圆
local function drawSoftCircle(cx, cy, r, col, shadeCol)
    drawSoftEllipse(cx, cy, r, r, col, shadeCol)
end

--- 纯色椭圆
local function drawEllipse(cx, cy, rx, ry, col, a)
    nvgBeginPath(vg)
    nvgEllipse(vg, cx, cy, rx, ry)
    nvgFillColor(vg, rgba(col, a or 255))
    nvgFill(vg)
end

--- 纯色圆
local function drawCircle(cx, cy, r, col, a)
    drawEllipse(cx, cy, r, r, col, a)
end

--- 2.5D 地面投影阴影 (软椭圆)
local function drawGroundShadow(cx, groundY, rx, ry, alpha)
    alpha = alpha or 30
    ry = ry or rx * 0.3
    nvgBeginPath(vg)
    nvgEllipse(vg, cx, groundY + ry * 0.2, rx, ry)
    nvgFillPaint(vg, nvgRadialGradient(vg, cx, groundY + ry * 0.2, rx * 0.2, rx,
        nvgRGBA(C.shadow[1], C.shadow[2], C.shadow[3], alpha),
        nvgRGBA(C.shadow[1], C.shadow[2], C.shadow[3], 0)))
    nvgFill(vg)
end

--- R2新增: 接触阴影 (脚底紧贴的深色小阴影)
local function drawContactShadow(cx, groundY, rx, alpha)
    alpha = alpha or 50
    local ry = rx * 0.15
    nvgBeginPath(vg)
    nvgEllipse(vg, cx, groundY + ry * 0.3, rx * 0.7, ry)
    nvgFillPaint(vg, nvgRadialGradient(vg, cx, groundY + ry * 0.3, rx * 0.1, rx * 0.7,
        nvgRGBA(C.shadow[1], C.shadow[2], C.shadow[3], alpha),
        nvgRGBA(C.shadow[1], C.shadow[2], C.shadow[3], 0)))
    nvgFill(vg)
end

--- R2新增: 顶部高光弧 (模拟漫反射顶光)
local function drawTopHighlight(cx, cy, rx, ry, alpha)
    alpha = alpha or 35
    nvgBeginPath(vg)
    nvgEllipse(vg, cx, cy - ry * 0.5, rx * 0.75, ry * 0.35)
    nvgFillPaint(vg, nvgRadialGradient(vg, cx, cy - ry * 0.6, rx * 0.1, rx * 0.7,
        nvgRGBA(255, 255, 255, alpha),
        nvgRGBA(255, 255, 255, 0)))
    nvgFill(vg)
end

--- R2新增: 底部环境反射 (草地绿映射)
local function drawEnvReflection(cx, cy, rx, ry, alpha)
    alpha = alpha or 18
    nvgBeginPath(vg)
    nvgEllipse(vg, cx, cy + ry * 0.55, rx * 0.8, ry * 0.3)
    nvgFillPaint(vg, nvgRadialGradient(vg, cx, cy + ry * 0.6, rx * 0.1, rx * 0.7,
        nvgRGBA(C.envReflect[1], C.envReflect[2], C.envReflect[3], alpha),
        nvgRGBA(C.envReflect[1], C.envReflect[2], C.envReflect[3], 0)))
    nvgFill(vg)
end

--- R2新增: 边缘轮廓暗线 (柔和, 非硬线)
local function drawEdgeContour(cx, cy, rx, ry, col, alpha)
    alpha = alpha or 30
    nvgBeginPath(vg)
    nvgEllipse(vg, cx, cy, rx, ry)
    nvgStrokeWidth(vg, math.max(1, rx * 0.03))
    nvgStrokeColor(vg, rgba(col, alpha))
    nvgStroke(vg)
end

--- R2新增: 腮红径向渐变 (替代纯色圆)
local function drawBlushGradient(cx, cy, r, alpha)
    alpha = alpha or 70
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy, r)
    nvgFillPaint(vg, nvgRadialGradient(vg, cx, cy, r * 0.15, r,
        nvgRGBA(C.cheekBlush[1], C.cheekBlush[2], C.cheekBlush[3], alpha),
        nvgRGBA(C.cheekBlush[1], C.cheekBlush[2], C.cheekBlush[3], 0)))
    nvgFill(vg)
end

--- 圆角线段 (用于四肢)
local function drawLimb(x1, y1, x2, y2, width, col)
    nvgBeginPath(vg)
    nvgMoveTo(vg, x1, y1)
    nvgLineTo(vg, x2, y2)
    nvgStrokeWidth(vg, width)
    nvgLineCap(vg, NVG_ROUND)
    nvgStrokeColor(vg, rgba(col))
    nvgStroke(vg)
end

--- 贝塞尔曲线段 (用于尾巴等)
local function drawCurve(x1, y1, cx1, cy1, cx2, cy2, x2, y2, width, col)
    nvgBeginPath(vg)
    nvgMoveTo(vg, x1, y1)
    nvgBezierTo(vg, cx1, cy1, cx2, cy2, x2, y2)
    nvgStrokeWidth(vg, width)
    nvgLineCap(vg, NVG_ROUND)
    nvgStrokeColor(vg, rgba(col))
    nvgStroke(vg)
end

-- ============================================================================
-- 表情系统: 眼睛
-- ============================================================================
local function drawEyes(cx, ey, spacing, eyeR, expr, skinCol, isCat)
    local positions = { cx - spacing, cx + spacing }

    -- 眨眼 → 闭眼线
    if isBlinking then
        for _, ex in ipairs(positions) do
            nvgBeginPath(vg)
            nvgMoveTo(vg, ex - eyeR * 0.7, ey)
            nvgLineTo(vg, ex + eyeR * 0.7, ey)
            nvgStrokeWidth(vg, eyeR * 0.3)
            nvgLineCap(vg, NVG_ROUND)
            nvgStrokeColor(vg, rgba(C.eyeBlack))
            nvgStroke(vg)
        end
        return
    end

    for i, ex in ipairs(positions) do
        local isLeft = (i == 1)

        -- 眼白 (SURPRISED 时更大)
        local whiteR = eyeR
        if expr == EXPR_SURPRISED then whiteR = eyeR * 1.15 end

        drawCircle(ex, ey, whiteR, C.eyeWhite)

        -- R3: 瞳孔注视偏移
        local gazeOffX = gazeX * eyeR * 0.12

        -- R2: 猫咪虹膜细节
        if isCat then
            local irisR = eyeR * 0.65
            if expr == EXPR_SURPRISED then irisR = eyeR * 0.55 end

            drawCircle(ex + gazeOffX, ey, irisR, C.catIris)

            nvgBeginPath(vg)
            nvgCircle(vg, ex + gazeOffX, ey, irisR)
            nvgFillPaint(vg, nvgRadialGradient(vg, ex + gazeOffX, ey, irisR * 0.3, irisR,
                nvgRGBA(C.catIris[1] + 30, C.catIris[2] + 30, C.catIris[3] + 15, 120),
                nvgRGBA(C.catIris[1] - 20, C.catIris[2] - 20, C.catIris[3] - 10, 80)))
            nvgFill(vg)

            local pupilW = eyeR * 0.16
            local pupilH = eyeR * 0.48
            if expr == EXPR_SURPRISED then pupilW = eyeR * 0.22 end
            if expr == EXPR_ANGRY then pupilW = eyeR * 0.12 end
            drawEllipse(ex + gazeOffX, ey, pupilW, pupilH, C.eyeBlack)
        else
            local pupilR = eyeR * 0.55
            local pupilOff = 0
            if expr == EXPR_SURPRISED then pupilR = eyeR * 0.4 end
            if expr == EXPR_SAD then pupilR = eyeR * 0.48; pupilOff = eyeR * 0.08 end
            if expr == EXPR_ANGRY then pupilR = eyeR * 0.50 end

            drawCircle(ex + gazeOffX, ey + pupilOff, pupilR, C.eyeBlack)
        end

        -- 高光点 (双层: 大+小, 搬nana标志性大高光)
        drawCircle(ex + eyeR * 0.22, ey - eyeR * 0.22, eyeR * 0.22, C.eyeShine, 210)
        drawCircle(ex - eyeR * 0.12, ey + eyeR * 0.18, eyeR * 0.10, C.eyeShine, 150)

        -- SAD: 下垂眼皮 (R7: 改为填充遮罩, 盖住眼睛上部)
        if expr == EXPR_SAD then
            local tiltDir = isLeft and 1 or -1
            -- 眼皮底边 (倾斜弧线, 内侧高外侧低 → 委屈感)
            local lidBaseY = ey - whiteR * 0.15
            local tiltAmt = eyeR * 0.22
            nvgBeginPath(vg)
            nvgMoveTo(vg, ex - whiteR * 1.15, lidBaseY - tiltDir * tiltAmt)
            nvgQuadTo(vg, ex, lidBaseY + whiteR * 0.08,
                         ex + whiteR * 1.15, lidBaseY + tiltDir * tiltAmt)
            -- 向上封闭 (盖住眼睛上半区域)
            nvgLineTo(vg, ex + whiteR * 1.15, ey - whiteR * 1.4)
            nvgLineTo(vg, ex - whiteR * 1.15, ey - whiteR * 1.4)
            nvgClosePath(vg)
            nvgFillColor(vg, rgba(skinCol or C.monkeyFace))
            nvgFill(vg)
        end

        -- ANGRY: V字眉毛
        if expr == EXPR_ANGRY then
            local browY = ey - eyeR * 1.4
            nvgBeginPath(vg)
            if isLeft then
                nvgMoveTo(vg, ex - eyeR * 0.9, browY - eyeR * 0.25)
                nvgLineTo(vg, ex + eyeR * 0.5, browY + eyeR * 0.25)
            else
                nvgMoveTo(vg, ex + eyeR * 0.9, browY - eyeR * 0.25)
                nvgLineTo(vg, ex - eyeR * 0.5, browY + eyeR * 0.25)
            end
            nvgStrokeWidth(vg, eyeR * 0.28)
            nvgLineCap(vg, NVG_ROUND)
            nvgStrokeColor(vg, rgba(C.eyeBlack))
            nvgStroke(vg)
        end
    end
end

-- ============================================================================
-- 表情系统: 嘴巴
-- ============================================================================
local function drawMouth(cx, my, size, expr)
    if expr == EXPR_HAPPY then
        nvgBeginPath(vg)
        nvgMoveTo(vg, cx - size * 0.5, my)
        nvgQuadTo(vg, cx, my + size * 0.6, cx + size * 0.5, my)
        nvgStrokeWidth(vg, size * 0.15)
        nvgLineCap(vg, NVG_ROUND)
        nvgStrokeColor(vg, rgba(C.mouthDark))
        nvgStroke(vg)

    elseif expr == EXPR_SURPRISED then
        drawEllipse(cx, my + size * 0.15, size * 0.22, size * 0.28, C.mouthDark)
        drawEllipse(cx, my + size * 0.12, size * 0.14, size * 0.18, {80, 30, 30})

    elseif expr == EXPR_SAD then
        nvgBeginPath(vg)
        nvgMoveTo(vg, cx - size * 0.35, my + size * 0.15)
        nvgQuadTo(vg, cx, my - size * 0.2, cx + size * 0.35, my + size * 0.15)
        nvgStrokeWidth(vg, size * 0.13)
        nvgLineCap(vg, NVG_ROUND)
        nvgStrokeColor(vg, rgba(C.mouthDark))
        nvgStroke(vg)

    elseif expr == EXPR_ANGRY then
        nvgBeginPath(vg)
        nvgMoveTo(vg, cx - size * 0.35, my + size * 0.05)
        nvgQuadTo(vg, cx, my + size * 0.18, cx + size * 0.35, my + size * 0.05)
        nvgStrokeWidth(vg, size * 0.18)
        nvgLineCap(vg, NVG_ROUND)
        nvgStrokeColor(vg, rgba(C.mouthDark))
        nvgStroke(vg)
    end
end

-- ============================================================================
-- R3: 配件绘制
-- ============================================================================

--- 小香蕉 (猴子头顶/手持)
local function drawBanana(cx, cy, size, angle)
    nvgSave(vg)
    nvgTranslate(vg, cx, cy)
    nvgRotate(vg, angle or -0.3)

    -- 香蕉弯身 (用粗曲线)
    nvgBeginPath(vg)
    nvgMoveTo(vg, -size * 0.5, size * 0.1)
    nvgQuadTo(vg, 0, -size * 0.5, size * 0.5, size * 0.05)
    nvgStrokeWidth(vg, size * 0.35)
    nvgLineCap(vg, NVG_ROUND)
    nvgStrokeColor(vg, rgba(C.banana))
    nvgStroke(vg)

    -- 阴影侧 (更细的暗色弧)
    nvgBeginPath(vg)
    nvgMoveTo(vg, -size * 0.4, size * 0.18)
    nvgQuadTo(vg, 0, -size * 0.3, size * 0.4, size * 0.12)
    nvgStrokeWidth(vg, size * 0.12)
    nvgLineCap(vg, NVG_ROUND)
    nvgStrokeColor(vg, rgba(C.bananaShade, 120))
    nvgStroke(vg)

    -- 顶部蒂 (小圆点)
    drawCircle(-size * 0.48, size * 0.15, size * 0.08, C.bananaTip)
    -- 底部尖 (小圆点)
    drawCircle(size * 0.48, size * 0.08, size * 0.06, C.bananaTip)

    nvgRestore(vg)
end

--- 小胡萝卜 (兔子手持)
local function drawCarrot(cx, cy, size, angle)
    nvgSave(vg)
    nvgTranslate(vg, cx, cy)
    nvgRotate(vg, angle or 0.2)

    -- 胡萝卜身体 (上粗下尖的梯形 → 用圆角线模拟)
    nvgBeginPath(vg)
    nvgMoveTo(vg, 0, -size * 0.45)
    nvgLineTo(vg, 0, size * 0.45)
    nvgStrokeWidth(vg, size * 0.28)
    nvgLineCap(vg, NVG_ROUND)
    nvgStrokeColor(vg, rgba(C.carrot))
    nvgStroke(vg)

    -- 暗色纹路 (2条横线)
    for i = 1, 2 do
        local ly = -size * 0.15 + i * size * 0.2
        nvgBeginPath(vg)
        nvgMoveTo(vg, -size * 0.1, ly)
        nvgLineTo(vg, size * 0.1, ly)
        nvgStrokeWidth(vg, size * 0.03)
        nvgLineCap(vg, NVG_ROUND)
        nvgStrokeColor(vg, rgba(C.carrotShade, 90))
        nvgStroke(vg)
    end

    -- 叶子 (3条小弧线从顶部)
    for j = -1, 1 do
        nvgBeginPath(vg)
        nvgMoveTo(vg, 0, -size * 0.45)
        nvgQuadTo(vg, size * 0.15 * j, -size * 0.75, size * 0.08 * j, -size * 0.85)
        nvgStrokeWidth(vg, size * 0.06)
        nvgLineCap(vg, NVG_ROUND)
        nvgStrokeColor(vg, rgba(C.carrotGreen))
        nvgStroke(vg)
    end

    nvgRestore(vg)
end

-- ============================================================================
-- 角色 #1: 小猴 — 棕色圆体、卷尾、大眼、香蕉黄肚皮
-- R3: +头顶香蕉 +歪头 +差异化呼吸
-- ============================================================================
local function DrawMonkey(cx, groundY, h, expr, t)
    -- R6: 猴子体型 — 参考原版: 身体更圆润饱满, 四肢紧贴
    local headR  = h * 0.26   -- 头更大
    local bodyRx = h * 0.18   -- 宽度保持
    local bodyRy = h * 0.17   -- 接近圆形 (缩小Rx/Ry差)
    local legR   = h * 0.048  -- 腿更短小

    local breathe = math.sin(t * 2.0) * h * 0.006
    local bob     = math.sin(t * 1.5) * h * 0.008

    local feetY = groundY + bob
    local bodyY = feetY - h * 0.26
    local headY = feetY - h * 0.56   -- R7: 头身紧凑 (0.65→0.56)

    -- R2: 双层阴影 (投影 + 接触)
    drawGroundShadow(cx, groundY, headR * 1.3, nil, 30)
    drawContactShadow(cx, groundY, headR * 0.8, 45)

    -- 尾巴 (卷曲贝塞尔)
    local tailPhase = math.sin(t * 1.8) * 0.08
    drawCurve(
        cx + bodyRx * 0.6, bodyY + bodyRy * 0.3,
        cx + h * 0.32, bodyY + h * 0.05,
        cx + h * 0.38 + tailPhase * h, bodyY - h * 0.25,
        cx + h * 0.25, bodyY - h * 0.32,
        h * 0.045, C.monkey
    )

    -- 腿
    drawSoftEllipse(cx - bodyRx * 0.45, feetY - legR, legR * 0.9, legR, C.monkey, C.monkeyShade)
    drawSoftEllipse(cx + bodyRx * 0.45, feetY - legR, legR * 0.9, legR, C.monkey, C.monkeyShade)

    -- 身体
    drawSoftEllipse(cx, bodyY, bodyRx + breathe, bodyRy, C.monkey, C.monkeyShade)

    -- R2: 身体顶部高光
    drawTopHighlight(cx, bodyY, bodyRx, bodyRy, 30)
    -- R2: 身体底部环境反射
    drawEnvReflection(cx, bodyY, bodyRx, bodyRy, 18)
    -- R2: 身体边缘轮廓
    drawEdgeContour(cx, bodyY, bodyRx + breathe, bodyRy, C.monkeyShade, 25)

    -- 肚皮
    drawEllipse(cx, bodyY + bodyRy * 0.1, bodyRx * 0.65, bodyRy * 0.7, C.monkeyBelly)

    -- R7: 极短肉桩手臂 + 大香蕉贴胸 (参考原版 Monkey Mart)
    local armW = h * 0.055
    local armPhase = math.sin(t * 2.2) * h * 0.003
    local bananaHoldY = bodyY - bodyRy * 0.05 + armPhase
    -- 大香蕉 (比之前大很多, 贴紧身体)
    local bananaAngle = -0.10 + math.sin(t * 1.8) * 0.03
    drawBanana(cx, bananaHoldY, headR * 0.75, bananaAngle)
    -- 左右短肉桩 (从身体侧面伸出一小截, 像是抱着香蕉)
    local stubLen = bodyRx * 0.35  -- 极短
    drawLimb(cx - bodyRx * 0.8, bodyY - bodyRy * 0.05,
             cx - bodyRx * 0.8 - stubLen * 0.1, bodyY + bodyRy * 0.15 + armPhase,
             armW, C.monkey)
    drawLimb(cx + bodyRx * 0.8, bodyY - bodyRy * 0.05,
             cx + bodyRx * 0.8 + stubLen * 0.1, bodyY + bodyRy * 0.15 - armPhase,
             armW, C.monkey)
    -- 小圆手 (贴在香蕉两侧)
    drawSoftCircle(cx - headR * 0.25, bananaHoldY + headR * 0.05, armW * 0.45, C.monkey, C.monkeyShade)
    drawSoftCircle(cx + headR * 0.25, bananaHoldY + headR * 0.05, armW * 0.45, C.monkey, C.monkeyShade)

    -- 头
    drawSoftCircle(cx, headY, headR, C.monkey, C.monkeyShade)
    -- R2: 头部高光
    drawTopHighlight(cx, headY, headR, headR, 35)
    -- R2: 头部边缘轮廓
    drawEdgeContour(cx, headY, headR, headR, C.monkeyShade, 22)

    -- 耳朵
    local earOff = headR * 0.85
    for _, side in ipairs({-1, 1}) do
        drawSoftCircle(cx + earOff * side, headY - headR * 0.5, headR * 0.32, C.monkey, C.monkeyShade)
        drawCircle(cx + earOff * side, headY - headR * 0.5, headR * 0.18, C.monkeyEar)
    end

    -- 脸部亮区 R4: 更大 (向原版靠拢)
    drawEllipse(cx, headY + headR * 0.08, headR * 0.82, headR * 0.72, C.monkeyFace)

    -- R2: 头顶毛发纹理 (3条弧线暗示毛发方向)
    for i = -1, 1 do
        local hairAngle = i * 0.3
        local hx = cx + headR * 0.12 * i
        local hy = headY - headR * 0.65
        nvgBeginPath(vg)
        nvgMoveTo(vg, hx - headR * 0.15, hy + headR * 0.1)
        nvgQuadTo(vg, hx + hairAngle * headR * 0.2, hy - headR * 0.12,
                     hx + headR * 0.18, hy + headR * 0.05)
        nvgStrokeWidth(vg, headR * 0.025)
        nvgLineCap(vg, NVG_ROUND)
        nvgStrokeColor(vg, rgba(C.monkeyHairDark, 45))
        nvgStroke(vg)
    end

    -- 眼睛 R4: 放大30%
    local eyeY = headY - headR * 0.02
    drawEyes(cx, eyeY, headR * 0.32, headR * 0.23, expr, C.monkeyFace, false)

    -- 鼻子
    drawEllipse(cx, headY + headR * 0.30, headR * 0.09, headR * 0.06, C.monkeyShade)

    -- 嘴巴
    drawMouth(cx, headY + headR * 0.42, headR * 0.5, expr)

    -- R2: 腮红改为径向渐变
    drawBlushGradient(cx - headR * 0.48, headY + headR * 0.22, headR * 0.16, 75)
    drawBlushGradient(cx + headR * 0.48, headY + headR * 0.22, headR * 0.16, 75)

    -- R5: 草帽 (搬nana标志性配件)
    local hatCx = cx
    local hatCy = headY - headR * 0.72
    local hatBrimRx = headR * 0.85
    local hatBrimRy = headR * 0.18
    local hatTopRx  = headR * 0.50
    local hatTopH   = headR * 0.40
    -- 帽檐 (宽扁椭圆)
    drawSoftEllipse(hatCx, hatCy, hatBrimRx, hatBrimRy, {225, 195, 130}, {200, 170, 105})
    -- 帽身 (圆角矩形模拟)
    nvgBeginPath(vg)
    nvgRoundedRect(vg, hatCx - hatTopRx, hatCy - hatTopH, hatTopRx * 2, hatTopH, headR * 0.15)
    nvgFillPaint(vg, nvgLinearGradient(vg, hatCx, hatCy - hatTopH, hatCx, hatCy,
        nvgRGBA(235, 210, 150, 255), nvgRGBA(215, 185, 125, 255)))
    nvgFill(vg)
    -- 帽带 (蓝色条纹)
    nvgBeginPath(vg)
    nvgRect(vg, hatCx - hatTopRx + headR * 0.03, hatCy - hatTopH * 0.25, hatTopRx * 2 - headR * 0.06, hatTopH * 0.18)
    nvgFillColor(vg, nvgRGBA(80, 140, 200, 200))
    nvgFill(vg)
    -- 帽顶高光
    nvgBeginPath(vg)
    nvgEllipse(vg, hatCx, hatCy - hatTopH * 0.7, hatTopRx * 0.5, hatTopH * 0.12)
    nvgFillColor(vg, nvgRGBA(255, 255, 255, 45))
    nvgFill(vg)

    -- R6: 香蕉已移到手中环抱, 帽子保持干净
end

-- ============================================================================
-- 角色 #2: 小兔 — 粉白长耳、腮红、毛绒感
-- R2: +绒毛边缘纹理 +多层光影 +大号腮红渐变
-- ============================================================================
local function DrawBunny(cx, groundY, h, expr, t)
    -- R6: 兔子体型 — 参考原版: 身体偏圆但保持纤细感, 耳朵强化识别
    local headR  = h * 0.24
    local bodyRx = h * 0.14   -- 略宽一点 (不要过窄, 原版也是圆的)
    local bodyRy = h * 0.16   -- 缩短, 更接近圆
    local earH   = h * 0.30
    local earW   = h * 0.07
    local legR   = h * 0.042  -- 更小的腿

    local breathe = math.sin(t * 2.3 + 1.0) * h * 0.005
    local bob     = math.sin(t * 1.7 + 0.5) * h * 0.007

    local feetY = groundY + bob
    local bodyY = feetY - h * 0.24
    local headY = feetY - h * 0.52   -- R7: 头身紧凑 (0.62→0.52)

    -- R2: 双层阴影
    drawGroundShadow(cx, groundY, headR * 1.1, nil, 25)
    drawContactShadow(cx, groundY, headR * 0.7, 40)

    -- 小毛球尾巴
    drawCircle(cx - bodyRx * 0.3, bodyY + bodyRy * 0.6, h * 0.04, C.bunny)
    -- R2: 尾巴绒毛高光
    drawCircle(cx - bodyRx * 0.33, bodyY + bodyRy * 0.55, h * 0.018, C.bunnyFluff, 140)

    -- 腿
    drawSoftEllipse(cx - bodyRx * 0.4, feetY - legR, legR * 0.85, legR, C.bunny, C.bunnyShade)
    drawSoftEllipse(cx + bodyRx * 0.4, feetY - legR, legR * 0.85, legR, C.bunny, C.bunnyShade)

    -- 身体
    drawSoftEllipse(cx, bodyY, bodyRx + breathe, bodyRy, C.bunny, C.bunnyShade)
    -- R2: 多层光影
    drawTopHighlight(cx, bodyY, bodyRx, bodyRy, 40)
    drawEnvReflection(cx, bodyY, bodyRx, bodyRy, 15)
    drawEdgeContour(cx, bodyY, bodyRx + breathe, bodyRy, C.bunnyShade, 20)

    -- R2: 身体绒毛边缘散点 (模拟毛绒质感)
    math.randomseed(42)  -- 固定种子保证一致
    for i = 1, 12 do
        local angle = (i / 12) * math.pi * 2
        local dist = 0.92 + (math.random() * 0.12)
        local fx = cx + bodyRx * dist * math.cos(angle)
        local fy = bodyY + bodyRy * dist * math.sin(angle)
        local fr = h * (0.005 + math.random() * 0.004)
        drawCircle(fx, fy, fr, C.bunnyFluff, 80 + math.random(40))
    end

    -- R7: 极短肉桩手臂 (参考原版)
    local armPhase = math.sin(t * 2.0 + 1.5) * h * 0.004
    drawLimb(cx - bodyRx * 0.85, bodyY, cx - bodyRx * 0.95, bodyY + bodyRy * 0.15 + armPhase, h * 0.048, C.bunny)
    drawLimb(cx + bodyRx * 0.85, bodyY, cx + bodyRx * 0.95, bodyY + bodyRy * 0.15 - armPhase, h * 0.048, C.bunny)

    -- R3: 右手持胡萝卜 (跟随手臂摆动, 贴近身体)
    local carrotAngle = 0.15 + math.sin(t * 2.0 + 1.5) * 0.04
    drawCarrot(cx + bodyRx * 0.98, bodyY + bodyRy * 0.18 - armPhase, headR * 0.45, carrotAngle)

    -- 头
    drawSoftCircle(cx, headY, headR, C.bunny, C.bunnyShade)
    drawTopHighlight(cx, headY, headR, headR, 42)
    drawEdgeContour(cx, headY, headR, headR, C.bunnyShade, 18)

    -- R2: 头部绒毛散点
    for i = 1, 8 do
        local angle = (i / 8) * math.pi * 2
        local dist = 0.88 + (math.random() * 0.15)
        local fx = cx + headR * dist * math.cos(angle)
        local fy = headY + headR * dist * math.sin(angle)
        local fr = h * (0.004 + math.random() * 0.003)
        drawCircle(fx, fy, fr, C.bunnyFluff, 70 + math.random(40))
    end

    -- 长耳朵 (带摆动)
    local earSway = math.sin(t * 1.2) * 0.06
    for _, side in ipairs({-1, 1}) do
        local earCx = cx + headR * 0.4 * side
        local earBot = headY - headR * 0.6
        local earTop = earBot - earH
        local sway = earSway * side * earH

        nvgBeginPath(vg)
        nvgEllipse(vg, earCx + sway * 0.5, (earTop + earBot) / 2, earW, earH / 2)
        nvgFillPaint(vg, nvgLinearGradient(vg, earCx, earTop, earCx, earBot,
            rgba(C.bunny), rgba(C.bunnyShade)))
        nvgFill(vg)

        -- 内耳 (粉色)
        nvgBeginPath(vg)
        nvgEllipse(vg, earCx + sway * 0.5, (earTop + earBot) / 2 + earH * 0.05, earW * 0.55, earH * 0.4)
        nvgFillColor(vg, rgba(C.bunnyInner))
        nvgFill(vg)

        -- R2: 耳朵顶部高光
        nvgBeginPath(vg)
        nvgEllipse(vg, earCx + sway * 0.5, earTop + earH * 0.15, earW * 0.4, earH * 0.12)
        nvgFillColor(vg, nvgRGBA(255, 255, 255, 40))
        nvgFill(vg)
    end

    -- 眼睛 R4: 放大
    local eyeY = headY - headR * 0.02
    drawEyes(cx, eyeY, headR * 0.30, headR * 0.22, expr, C.bunny, false)

    -- 鼻子
    drawCircle(cx, headY + headR * 0.24, headR * 0.08, C.bunnyPink)

    -- 嘴巴
    drawMouth(cx, headY + headR * 0.40, headR * 0.4, expr)

    -- R2: 大号腮红径向渐变
    drawBlushGradient(cx - headR * 0.50, headY + headR * 0.20, headR * 0.19, 90)
    drawBlushGradient(cx + headR * 0.50, headY + headR * 0.20, headR * 0.19, 90)

    -- 胡须
    for _, side in ipairs({-1, 1}) do
        for j = -1, 1 do
            local wy = headY + headR * 0.28 + j * headR * 0.08
            local wx1 = cx + headR * 0.25 * side
            local wx2 = cx + headR * 0.65 * side
            nvgBeginPath(vg)
            nvgMoveTo(vg, wx1, wy)
            nvgLineTo(vg, wx2, wy + j * headR * 0.03)
            nvgStrokeWidth(vg, 0.8)
            nvgStrokeColor(vg, rgba(C.bunnyShade, 100))
            nvgStroke(vg)
        end
    end
end

-- ============================================================================
-- 角色 #3: 小熊 — 暖棕、围裙、圆鼻头、憨厚
-- R2: +围裙针线细节 +口袋增强 +多层光影
-- ============================================================================
local function DrawBear(cx, groundY, h, expr, t)
    -- R6: 熊体型 — 参考原版: 最圆最敦实, 球状身体
    local headR  = h * 0.27   -- 头更大
    local bodyRx = h * 0.20   -- 略收窄，更接近球形
    local bodyRy = h * 0.19   -- 加高，Rx≈Ry → 接近正圆
    local legR   = h * 0.055  -- 短粗腿

    -- R3: 熊呼吸更慢更沉稳
    local breathe = math.sin(t * 1.4 + 2.0) * h * 0.007
    local bob     = math.sin(t * 1.0 + 1.0) * h * 0.005

    local feetY = groundY + bob
    local bodyY = feetY - h * 0.27
    local headY = feetY - h * 0.58   -- R7: 头身紧凑 (0.65→0.58)

    -- R2: 双层阴影
    drawGroundShadow(cx, groundY, headR * 1.4, nil, 32)
    drawContactShadow(cx, groundY, headR * 0.9, 48)

    -- 腿
    drawSoftEllipse(cx - bodyRx * 0.4, feetY - legR, legR * 0.95, legR, C.bear, C.bearShade)
    drawSoftEllipse(cx + bodyRx * 0.4, feetY - legR, legR * 0.95, legR, C.bear, C.bearShade)

    -- 身体
    drawSoftEllipse(cx, bodyY, bodyRx + breathe, bodyRy, C.bear, C.bearShade)
    -- R2: 多层光影
    drawTopHighlight(cx, bodyY, bodyRx, bodyRy, 25)
    drawEnvReflection(cx, bodyY, bodyRx, bodyRy, 16)
    drawEdgeContour(cx, bodyY, bodyRx + breathe, bodyRy, C.bearShade, 22)

    -- 围裙 R4: 更圆润 (用圆角矩形+底部弧线)
    local apronTop = bodyY - bodyRy * 0.35
    local apronBot = bodyY + bodyRy * 0.75
    local apronW1  = bodyRx * 0.65
    local apronW2  = bodyRx * 0.85
    local apronMid = (apronTop + apronBot) / 2

    nvgBeginPath(vg)
    nvgMoveTo(vg, cx - apronW1, apronTop)
    nvgLineTo(vg, cx + apronW1, apronTop)
    -- 侧边微弧
    nvgQuadTo(vg, cx + apronW2 * 1.05, apronMid, cx + apronW2, apronBot)
    -- 底部圆弧 (关键: 让围裙底部呈圆弧而非直线)
    nvgQuadTo(vg, cx, apronBot + bodyRy * 0.15, cx - apronW2, apronBot)
    -- 另一侧微弧
    nvgQuadTo(vg, cx - apronW2 * 1.05, apronMid, cx - apronW1, apronTop)
    nvgClosePath(vg)
    nvgFillPaint(vg, nvgLinearGradient(vg, cx, apronTop, cx, apronBot,
        rgba(C.apron), rgba(C.apronShade)))
    nvgFill(vg)

    -- 围裙带子
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx - apronW1 * 0.3, apronTop)
    nvgLineTo(vg, cx, apronTop - bodyRy * 0.25)
    nvgLineTo(vg, cx + apronW1 * 0.3, apronTop)
    nvgClosePath(vg)
    nvgFillColor(vg, rgba(C.apron))
    nvgFill(vg)

    -- R2/R4: 围裙边缘针线 (跟随圆弧形状)
    local inset = h * 0.01
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx - apronW1 + inset, apronTop + inset)
    nvgLineTo(vg, cx + apronW1 - inset, apronTop + inset)
    nvgQuadTo(vg, cx + apronW2 * 1.02, apronMid, cx + apronW2 - inset, apronBot - inset)
    nvgQuadTo(vg, cx, apronBot + bodyRy * 0.1, cx - apronW2 + inset, apronBot - inset)
    nvgQuadTo(vg, cx - apronW2 * 1.02, apronMid, cx - apronW1 + inset, apronTop + inset)
    nvgStrokeWidth(vg, math.max(0.8, h * 0.004))
    nvgStrokeColor(vg, rgba(C.apronStitch, 100))
    nvgStroke(vg)

    -- R2: 增强口袋 (带缝线和小花/爱心装饰)
    local pocketY = bodyY + bodyRy * 0.12
    local pocketW = bodyRx * 0.46
    local pocketH = bodyRy * 0.28

    nvgBeginPath(vg)
    nvgRoundedRect(vg, cx - pocketW / 2, pocketY, pocketW, pocketH, h * 0.025)
    nvgStrokeWidth(vg, math.max(0.8, h * 0.004))
    nvgStrokeColor(vg, rgba(C.apronStitch, 110))
    nvgStroke(vg)

    -- 口袋里露出的小花装饰 (3个小圆点)
    local flowerY = pocketY + pocketH * 0.15
    drawCircle(cx, flowerY, h * 0.008, C.chickBeak, 120)
    drawCircle(cx - h * 0.015, flowerY + h * 0.006, h * 0.006, C.bunnyPink, 100)
    drawCircle(cx + h * 0.015, flowerY + h * 0.006, h * 0.006, C.bunnyPink, 100)

    -- R7: 极短肉桩手臂 (参考原版)
    drawLimb(cx - bodyRx * 0.85, bodyY, cx - bodyRx * 0.95, bodyY + bodyRy * 0.12, h * 0.058, C.bear)
    drawLimb(cx + bodyRx * 0.85, bodyY, cx + bodyRx * 0.95, bodyY + bodyRy * 0.12, h * 0.058, C.bear)

    -- 头
    drawSoftCircle(cx, headY, headR, C.bear, C.bearShade)
    drawTopHighlight(cx, headY, headR, headR, 28)
    drawEdgeContour(cx, headY, headR, headR, C.bearShade, 20)

    -- 耳朵
    for _, side in ipairs({-1, 1}) do
        drawSoftCircle(cx + headR * 0.75 * side, headY - headR * 0.7, headR * 0.25, C.bear, C.bearShade)
        drawCircle(cx + headR * 0.75 * side, headY - headR * 0.7, headR * 0.14, C.bearBelly)
    end

    -- 嘴部突出区域 R4: 放大
    drawEllipse(cx, headY + headR * 0.18, headR * 0.48, headR * 0.36, C.bearSnout)

    -- 眼睛 R4: 放大
    drawEyes(cx, headY - headR * 0.06, headR * 0.30, headR * 0.18, expr, C.bear, false)

    -- 鼻子
    drawEllipse(cx, headY + headR * 0.13, headR * 0.12, headR * 0.09, C.bearNose)
    drawCircle(cx + headR * 0.03, headY + headR * 0.10, headR * 0.035, C.eyeShine, 100)

    -- 嘴巴
    drawMouth(cx, headY + headR * 0.32, headR * 0.45, expr)

    -- R2: 腮红径向渐变
    drawBlushGradient(cx - headR * 0.46, headY + headR * 0.18, headR * 0.15, 60)
    drawBlushGradient(cx + headR * 0.46, headY + headR * 0.18, headR * 0.15, 60)
end

-- ============================================================================
-- 角色 #4: 小猫 — 灰白、圆润三角耳、胡须、条纹
-- R2: +虹膜细节(竖瞳+虹膜环) +多层光影 +增强条纹
-- ============================================================================
local function DrawCat(cx, groundY, h, expr, t)
    -- R6: 猫体型 — 参考原版: 中等圆润, 灵巧感
    local headR  = h * 0.25   -- 头稍大
    local bodyRx = h * 0.15
    local bodyRy = h * 0.15   -- Rx=Ry → 正圆身体
    local legR   = h * 0.044  -- 小腿

    local breathe = math.sin(t * 2.5 + 3.0) * h * 0.005
    local bob     = math.sin(t * 1.6 + 2.0) * h * 0.007

    local feetY = groundY + bob
    local bodyY = feetY - h * 0.24
    local headY = feetY - h * 0.53   -- R7: 头身紧凑 (0.62→0.53)

    -- R2: 双层阴影
    drawGroundShadow(cx, groundY, headR * 1.15, nil, 25)
    drawContactShadow(cx, groundY, headR * 0.7, 38)

    -- 尾巴 (S形曲线)
    local tailSway = math.sin(t * 1.5 + 1.0) * h * 0.03
    drawCurve(
        cx + bodyRx * 0.5, bodyY + bodyRy * 0.5,
        cx + h * 0.22, bodyY + h * 0.15,
        cx + h * 0.28 + tailSway, bodyY - h * 0.1,
        cx + h * 0.15 + tailSway, bodyY - h * 0.2,
        h * 0.04, C.cat
    )
    -- R2: 尾巴条纹
    for j = 1, 3 do
        local tt = j * 0.25
        local tx = cx + bodyRx * 0.5 + (h * 0.15 + tailSway - bodyRx * 0.5) * tt + h * 0.04 * tt
        local ty = bodyY + bodyRy * 0.5 + (bodyY - h * 0.2 - bodyY - bodyRy * 0.5) * tt * tt
        drawCircle(tx, ty, h * 0.012, C.catStripe, 70)
    end

    -- 腿
    drawSoftEllipse(cx - bodyRx * 0.45, feetY - legR, legR * 0.8, legR, C.cat, C.catShade)
    drawSoftEllipse(cx + bodyRx * 0.45, feetY - legR, legR * 0.8, legR, C.cat, C.catShade)

    -- 身体
    drawSoftEllipse(cx, bodyY, bodyRx + breathe, bodyRy, C.cat, C.catShade)
    drawTopHighlight(cx, bodyY, bodyRx, bodyRy, 35)
    drawEnvReflection(cx, bodyY, bodyRx, bodyRy, 14)
    drawEdgeContour(cx, bodyY, bodyRx + breathe, bodyRy, C.catShade, 20)

    -- 身体条纹
    for j = -1, 1 do
        local stripeY = bodyY + j * bodyRy * 0.3
        nvgBeginPath(vg)
        nvgMoveTo(vg, cx - bodyRx * 0.5, stripeY)
        nvgQuadTo(vg, cx, stripeY - bodyRy * 0.08, cx + bodyRx * 0.5, stripeY)
        nvgStrokeWidth(vg, h * 0.012)
        nvgLineCap(vg, NVG_ROUND)
        nvgStrokeColor(vg, rgba(C.catStripe, 80))
        nvgStroke(vg)
    end

    -- 白肚皮
    drawEllipse(cx, bodyY + bodyRy * 0.1, bodyRx * 0.55, bodyRy * 0.6, C.catWhite)

    -- R7: 极短肉桩手臂 (参考原版)
    drawLimb(cx - bodyRx * 0.85, bodyY, cx - bodyRx * 0.95, bodyY + bodyRy * 0.12, h * 0.048, C.cat)
    drawLimb(cx + bodyRx * 0.85, bodyY, cx + bodyRx * 0.95, bodyY + bodyRy * 0.12, h * 0.048, C.cat)

    -- 头
    drawSoftCircle(cx, headY, headR, C.cat, C.catShade)
    drawTopHighlight(cx, headY, headR, headR, 38)
    drawEdgeContour(cx, headY, headR, headR, C.catShade, 18)

    -- 耳朵
    for _, side in ipairs({-1, 1}) do
        local earCx = cx + headR * 0.6 * side
        local earCy = headY - headR * 0.8

        nvgSave(vg)
        nvgTranslate(vg, earCx, earCy)
        nvgRotate(vg, side * 0.25)
        nvgBeginPath(vg)
        nvgEllipse(vg, 0, 0, headR * 0.18, headR * 0.28)
        nvgFillColor(vg, rgba(C.cat))
        nvgFill(vg)

        nvgBeginPath(vg)
        nvgEllipse(vg, 0, headR * 0.03, headR * 0.10, headR * 0.18)
        nvgFillColor(vg, rgba(C.catNose, 120))
        nvgFill(vg)
        nvgRestore(vg)
    end

    -- 头部M字条纹
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx - headR * 0.35, headY - headR * 0.45)
    nvgQuadTo(vg, cx - headR * 0.15, headY - headR * 0.65, cx, headY - headR * 0.5)
    nvgQuadTo(vg, cx + headR * 0.15, headY - headR * 0.65, cx + headR * 0.35, headY - headR * 0.45)
    nvgStrokeWidth(vg, h * 0.012)
    nvgLineCap(vg, NVG_ROUND)
    nvgStrokeColor(vg, rgba(C.catStripe, 100))
    nvgStroke(vg)

    -- R2: 额头侧面条纹 (左右各一条短弧)
    for _, side in ipairs({-1, 1}) do
        nvgBeginPath(vg)
        nvgMoveTo(vg, cx + headR * 0.35 * side, headY - headR * 0.35)
        nvgQuadTo(vg, cx + headR * 0.5 * side, headY - headR * 0.5,
                     cx + headR * 0.55 * side, headY - headR * 0.3)
        nvgStrokeWidth(vg, h * 0.009)
        nvgLineCap(vg, NVG_ROUND)
        nvgStrokeColor(vg, rgba(C.catStripe, 70))
        nvgStroke(vg)
    end

    -- R5: 铃铛领结 (猫咪标志性配件)
    local collarY = headY + headR * 0.85
    -- 领带/领巾 (红色蝴蝶结)
    local bowSize = headR * 0.22
    -- 左翼
    drawSoftEllipse(cx - bowSize * 1.2, collarY, bowSize * 0.9, bowSize * 0.55, {220, 70, 70}, {185, 50, 50})
    -- 右翼
    drawSoftEllipse(cx + bowSize * 1.2, collarY, bowSize * 0.9, bowSize * 0.55, {220, 70, 70}, {185, 50, 50})
    -- 中心结
    drawCircle(cx, collarY, bowSize * 0.35, {200, 55, 55})
    -- 铃铛 (金色圆球)
    local bellY = collarY + bowSize * 0.8
    drawSoftCircle(cx, bellY, bowSize * 0.4, {255, 215, 60}, {230, 185, 30})
    -- 铃铛高光
    drawCircle(cx - bowSize * 0.08, bellY - bowSize * 0.12, bowSize * 0.1, C.eyeShine, 140)
    -- 铃铛底缝
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx - bowSize * 0.2, bellY + bowSize * 0.05)
    nvgLineTo(vg, cx + bowSize * 0.2, bellY + bowSize * 0.05)
    nvgStrokeWidth(vg, bowSize * 0.06)
    nvgLineCap(vg, NVG_ROUND)
    nvgStrokeColor(vg, nvgRGBA(180, 150, 20, 150))
    nvgStroke(vg)

    -- 眼睛 R4: 放大 (R2: 传入 isCat=true 启用虹膜细节)
    drawEyes(cx, headY - headR * 0.02, headR * 0.30, headR * 0.21, expr, C.cat, true)

    -- 鼻子
    drawCircle(cx, headY + headR * 0.22, headR * 0.07, C.catNose)

    -- 嘴巴
    drawMouth(cx, headY + headR * 0.38, headR * 0.4, expr)

    -- 胡须
    for _, side in ipairs({-1, 1}) do
        for j = -1, 1 do
            local wy = headY + headR * 0.3 + j * headR * 0.09
            nvgBeginPath(vg)
            nvgMoveTo(vg, cx + headR * 0.2 * side, wy)
            nvgLineTo(vg, cx + headR * 0.6 * side, wy + j * headR * 0.04)
            nvgStrokeWidth(vg, 0.8)
            nvgStrokeColor(vg, rgba(C.catShade, 100))
            nvgStroke(vg)
        end
    end

    -- R2: 腮红径向渐变
    drawBlushGradient(cx - headR * 0.48, headY + headR * 0.22, headR * 0.14, 65)
    drawBlushGradient(cx + headR * 0.48, headY + headR * 0.22, headR * 0.14, 65)
end

-- ============================================================================
-- 角色 #5: 小鸡 — 金黄圆球、红冠、小翅膀、极简
-- R2: +羽绒层叠纹理 +多层光影 +增强鸡冠
-- ============================================================================
local function DrawChick(cx, groundY, h, expr, t)
    -- R6: 参考原版: 更圆更紧凑
    local bodyR   = h * 0.29   -- 略大的球体
    local legLen  = h * 0.06   -- 更短的腿

    -- R3: 小鸡呼吸更快更活跃
    local breathe = math.sin(t * 3.5 + 4.0) * h * 0.006
    local bob     = math.sin(t * 2.5 + 3.0) * h * 0.012
    local wobble  = math.sin(t * 3.0 + 1.0) * 0.05

    -- R3: 周期性小跳跃 (chickHopPhase 由 HandleUpdate 驱动)
    local hopOffset = 0
    local hopSquash = 1.0
    if chickHopPhase > 0 then
        -- 跳跃弧线: sin 半周期
        hopOffset = -math.sin(chickHopPhase * math.pi) * h * 0.06
        -- 起跳时压扁, 腾空时拉伸
        if chickHopPhase < 0.15 then
            hopSquash = 1.0 + (0.15 - chickHopPhase) * 1.2  -- 压扁
        elseif chickHopPhase < 0.7 then
            hopSquash = 0.92  -- 微拉伸
        else
            hopSquash = 1.0 + (chickHopPhase - 0.7) * 0.5  -- 落地压扁
        end
    end

    local feetY = groundY + bob + hopOffset
    local bodyY = feetY - legLen - bodyR * 0.8

    -- R2: 双层阴影
    drawGroundShadow(cx, groundY, bodyR * 0.9, nil, 25)
    drawContactShadow(cx, groundY, bodyR * 0.55, 42)

    -- 小脚丫
    for _, side in ipairs({-1, 1}) do
        drawLimb(cx + bodyR * 0.2 * side, feetY - legLen * 0.3, cx + bodyR * 0.2 * side, feetY, h * 0.025, C.chickFeet)
        drawCircle(cx + bodyR * 0.2 * side - h * 0.015, feetY, h * 0.012, C.chickFeet)
        drawCircle(cx + bodyR * 0.2 * side + h * 0.015, feetY, h * 0.012, C.chickFeet)
    end

    -- 身体 (大圆球) R3: 加入 hopSquash 拉伸压扁
    nvgSave(vg)
    nvgTranslate(vg, cx, bodyY)
    nvgRotate(vg, wobble)
    nvgScale(vg, 1.0 / hopSquash, hopSquash)  -- 跳跃时竖向拉伸/压扁
    nvgTranslate(vg, -cx, -bodyY)

    drawSoftCircle(cx, bodyY, bodyR + breathe, C.chick, C.chickShade)
    -- R2: 多层光影
    drawTopHighlight(cx, bodyY, bodyR, bodyR, 38)
    drawEnvReflection(cx, bodyY, bodyR, bodyR, 16)
    drawEdgeContour(cx, bodyY, bodyR + breathe, bodyR, C.chickShade, 18)

    -- R2: 羽绒层叠弧线 (3条柔和弧线暗示羽毛层次)
    for i = 1, 3 do
        local arcY = bodyY + bodyR * (0.05 + i * 0.2)
        local arcRx = bodyR * (0.7 - i * 0.08)
        nvgBeginPath(vg)
        nvgMoveTo(vg, cx - arcRx, arcY)
        nvgQuadTo(vg, cx, arcY - bodyR * 0.06, cx + arcRx, arcY)
        nvgStrokeWidth(vg, bodyR * 0.02)
        nvgLineCap(vg, NVG_ROUND)
        nvgStrokeColor(vg, rgba(C.chickFluff, 50 + i * 10))
        nvgStroke(vg)
    end

    -- R6: 翅膀 — 参考原版: 更小更贴身, 像小翅尖
    local wingFlap = math.sin(t * 3.5 + 2.0) * 0.08  -- 摆动幅度减小
    for _, side in ipairs({-1, 1}) do
        nvgSave(vg)
        nvgTranslate(vg, cx + bodyR * 0.68 * side, bodyY + bodyR * 0.1)
        nvgRotate(vg, side * (0.25 + wingFlap * side))
        nvgBeginPath(vg)
        nvgEllipse(vg, 0, 0, bodyR * 0.18, bodyR * 0.28)  -- 更小
        nvgFillColor(vg, rgba(C.chickWing))
        nvgFill(vg)
        -- 翅膀纹路
        nvgBeginPath(vg)
        nvgMoveTo(vg, -bodyR * 0.05, -bodyR * 0.1)
        nvgQuadTo(vg, 0, bodyR * 0.03, bodyR * 0.04, bodyR * 0.12)
        nvgStrokeWidth(vg, bodyR * 0.015)
        nvgLineCap(vg, NVG_ROUND)
        nvgStrokeColor(vg, rgba(C.chickShade, 45))
        nvgStroke(vg)
        nvgRestore(vg)
    end

    -- 鸡冠 (R2: 增强为4个圆, 更丰满)
    local combY = bodyY - bodyR * 0.85
    drawCircle(cx - bodyR * 0.12, combY + bodyR * 0.02, bodyR * 0.09, C.chickComb)
    drawCircle(cx + bodyR * 0.08, combY - bodyR * 0.05, bodyR * 0.12, C.chickComb)
    drawCircle(cx - bodyR * 0.02, combY - bodyR * 0.01, bodyR * 0.10, C.chickComb)
    drawCircle(cx + bodyR * 0.0, combY + bodyR * 0.04, bodyR * 0.08, C.chickComb)
    -- R2: 鸡冠高光
    drawCircle(cx + bodyR * 0.06, combY - bodyR * 0.07, bodyR * 0.04, C.eyeShine, 60)

    -- 眼睛 R4: 放大
    local eyeY = bodyY - bodyR * 0.15
    drawEyes(cx, eyeY, bodyR * 0.24, bodyR * 0.16, expr, C.chick, false)

    -- 喙
    local beakCx = cx
    local beakCy = bodyY + bodyR * 0.1
    local beakW  = bodyR * 0.18
    local beakH  = bodyR * 0.12

    nvgBeginPath(vg)
    nvgMoveTo(vg, beakCx - beakW, beakCy)
    nvgQuadTo(vg, beakCx, beakCy - beakH * 1.2, beakCx + beakW, beakCy)
    nvgQuadTo(vg, beakCx, beakCy + beakH * 0.3, beakCx - beakW, beakCy)
    nvgFillColor(vg, rgba(C.chickBeak))
    nvgFill(vg)

    if expr == EXPR_SURPRISED or expr == EXPR_HAPPY then
        nvgBeginPath(vg)
        nvgMoveTo(vg, beakCx - beakW * 0.7, beakCy + beakH * 0.1)
        nvgQuadTo(vg, beakCx, beakCy + beakH * 0.8, beakCx + beakW * 0.7, beakCy + beakH * 0.1)
        nvgFillColor(vg, rgba(C.chickBeak, 200))
        nvgFill(vg)
    end

    -- R2: 腮红径向渐变
    drawBlushGradient(cx - bodyR * 0.4, bodyY + bodyR * 0.0, bodyR * 0.13, 65)
    drawBlushGradient(cx + bodyR * 0.4, bodyY + bodyR * 0.0, bodyR * 0.13, 65)

    nvgRestore(vg)
end

-- ============================================================================
-- 背景 & 场景
-- ============================================================================
local function DrawBackground()
    -- 天空渐变
    nvgBeginPath(vg)
    nvgRect(vg, 0, 0, logicalW, logicalH)
    nvgFillPaint(vg, nvgLinearGradient(vg, 0, 0, 0, logicalH * 0.7,
        rgba(C.skyTop), rgba(C.skyBottom)))
    nvgFill(vg)

    -- 云朵
    local function drawCloud(baseX, baseY, scale)
        local x = math.fmod(baseX + globalTime * 8 * scale, logicalW + 200) - 100
        local s = scale * logicalH * 0.06
        drawCircle(x, baseY, s * 1.0, C.cloud, 160)
        drawCircle(x - s * 0.9, baseY + s * 0.15, s * 0.7, C.cloud, 140)
        drawCircle(x + s * 0.85, baseY + s * 0.1, s * 0.75, C.cloud, 150)
        drawCircle(x + s * 0.3, baseY - s * 0.35, s * 0.65, C.cloud, 130)
    end

    drawCloud(logicalW * 0.15, logicalH * 0.12, 1.0)
    drawCloud(logicalW * 0.55, logicalH * 0.18, 0.7)
    drawCloud(logicalW * 0.85, logicalH * 0.08, 0.85)
    drawCloud(logicalW * 0.35, logicalH * 0.25, 0.5)
end

local function DrawGround(groundY)
    -- 草地渐变
    nvgBeginPath(vg)
    nvgRect(vg, 0, groundY, logicalW, logicalH - groundY)
    nvgFillPaint(vg, nvgLinearGradient(vg, 0, groundY, 0, logicalH,
        rgba(C.grassTop), rgba(C.grassBottom)))
    nvgFill(vg)

    -- 泥土边缘线
    nvgBeginPath(vg)
    nvgRect(vg, 0, groundY - 2, logicalW, 4)
    nvgFillColor(vg, rgba(C.dirtEdge, 120))
    nvgFill(vg)

    -- 小草装饰
    for i = 1, 20 do
        local seed = i * 37
        local gx = math.fmod(seed * 13.7, logicalW)
        local gh = logicalH * 0.012 + math.fmod(seed * 7.3, logicalH * 0.015)
        local gw = gh * 0.3
        nvgBeginPath(vg)
        nvgMoveTo(vg, gx, groundY)
        nvgQuadTo(vg, gx - gw + math.sin(globalTime * 1.5 + seed) * 2, groundY - gh * 0.6, gx - gw * 0.5, groundY - gh)
        nvgStrokeWidth(vg, 1.5)
        nvgLineCap(vg, NVG_ROUND)
        nvgStrokeColor(vg, rgba(C.grassMid, 150))
        nvgStroke(vg)
    end
end

-- ============================================================================
-- UI: 表情标签 & 角色名称
-- ============================================================================
local function DrawExprLabel()
    if fontNormal < 0 then return end

    local cardW = logicalW * 0.35
    local cardH = logicalH * 0.08
    local cardX = (logicalW - cardW) / 2
    local cardY = logicalH * 0.03

    nvgBeginPath(vg)
    nvgRoundedRect(vg, cardX, cardY, cardW, cardH, cardH * 0.35)
    nvgFillColor(vg, nvgRGBA(255, 255, 255, 200))
    nvgFill(vg)

    nvgFontFaceId(vg, fontNormal)
    nvgFontSize(vg, cardH * 0.42)
    nvgTextAlign(vg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    nvgFillColor(vg, nvgRGBA(80, 60, 40, 255))
    nvgText(vg, logicalW / 2, cardY + cardH / 2, EXPR_NAMES[currentExpr], nil)
end

local function DrawCharacterNames(positions, rowYs, charH)
    if fontNormal < 0 then return end

    local names = { "小猴", "小兔", "小熊", "小猫", "小鸡" }
    local nameColors = {
        C.monkey, C.bunnyPink, C.bear, C.catShade, C.chick
    }

    nvgFontFaceId(vg, fontNormal)
    nvgFontSize(vg, charH * 0.085)
    nvgTextAlign(vg, NVG_ALIGN_CENTER + NVG_ALIGN_TOP)

    for i, pos in ipairs(positions) do
        local nameW = charH * 0.4
        local nameH = charH * 0.1
        local nameX = pos - nameW / 2
        local nameY = (rowYs[i] or rowYs[1]) + charH * 0.06

        nvgBeginPath(vg)
        nvgRoundedRect(vg, nameX, nameY, nameW, nameH, nameH / 2)
        nvgFillColor(vg, nvgRGBA(nameColors[i][1], nameColors[i][2], nameColors[i][3], 50))
        nvgFill(vg)

        nvgFillColor(vg, nvgRGBA(80, 60, 40, 230))
        nvgText(vg, pos, nameY + nameH * 0.15, names[i], nil)
    end
end

-- ============================================================================
-- 主渲染管线
-- ============================================================================
local function DrawScene()
    local groundY = logicalH * 0.74

    -- R4: 根据屏幕宽高比自适应角色大小和间距
    local aspect = logicalW / logicalH
    local charH
    if aspect < 0.7 then
        -- 竖屏 (手机): 角色缩小, 排成两排
        charH = logicalH * 0.28
    elseif aspect < 1.0 then
        -- 近方屏: 中等大小
        charH = logicalH * 0.36
    else
        -- R7: 横屏进一步缩小，确保无重叠
        charH = logicalH * 0.40
    end

    local positions = {}
    local rowY = {}  -- 每个角色的地面Y

    if aspect < 0.7 then
        -- 竖屏: 前排3个 + 后排2个 (错落排列)
        local frontY = groundY
        local backY  = groundY - charH * 0.35
        local spacing = logicalW / 4

        positions[1] = spacing * 1.0;   rowY[1] = backY    -- 猴
        positions[3] = spacing * 3.0;   rowY[3] = backY    -- 熊
        positions[2] = spacing * 0.8;   rowY[2] = frontY   -- 兔
        positions[4] = spacing * 2.2;   rowY[4] = frontY   -- 猫
        positions[5] = spacing * 3.4;   rowY[5] = frontY   -- 鸡
    else
        -- R7: 横屏/方屏 — 更大留白
        local margin = logicalW * 0.10  -- 两侧留白加大
        local usable = logicalW - margin * 2
        for i = 1, 5 do
            positions[i] = margin + usable * ((i - 0.5) / 5)
            rowY[i] = groundY
        end
    end

    -- 后排缩放比 (模拟远近透视)
    local backScale = (aspect < 0.7) and 0.85 or 1.0

    DrawBackground()
    DrawGround(groundY)

    -- R4: 先画后排 (被前排遮挡), 再画前排
    if aspect < 0.7 then
        -- 后排先画
        DrawMonkey(positions[1], rowY[1], charH * backScale, currentExpr, globalTime)
        DrawBear(positions[3], rowY[3], charH * backScale * 1.05, currentExpr, globalTime)
        -- 前排后画
        DrawBunny(positions[2], rowY[2], charH * 0.92, currentExpr, globalTime)
        DrawCat(positions[4], rowY[4], charH * 0.95, currentExpr, globalTime)
        DrawChick(positions[5], rowY[5], charH * 0.75, currentExpr, globalTime)
    else
        DrawMonkey(positions[1], rowY[1], charH, currentExpr, globalTime)
        DrawBunny(positions[2], rowY[2], charH * 0.92, currentExpr, globalTime)
        DrawBear(positions[3], rowY[3], charH * 1.05, currentExpr, globalTime)
        DrawCat(positions[4], rowY[4], charH * 0.95, currentExpr, globalTime)
        DrawChick(positions[5], rowY[5], charH * 0.75, currentExpr, globalTime)
    end

    DrawExprLabel()
    DrawCharacterNames(positions, rowY, charH)
end

-- ============================================================================
-- 事件处理
-- ============================================================================

---@param eventType string
---@param eventData VariantMap
function HandleNanoVGRender(eventType, eventData)
    if not vg then return end

    physW, physH = graphics:GetWidth(), graphics:GetHeight()
    dpr = graphics:GetDPR()
    logicalW, logicalH = physW / dpr, physH / dpr

    nvgBeginFrame(vg, logicalW, logicalH, dpr)
    DrawScene()
    nvgEndFrame(vg)
end

---@param eventType string
---@param eventData UpdateEventData
function HandleUpdate(eventType, eventData)
    local dt = eventData["TimeStep"]:GetFloat()
    globalTime = globalTime + dt

    -- 表情循环
    exprCycleTimer = exprCycleTimer + dt
    if exprCycleTimer >= EXPR_CYCLE_INTERVAL then
        exprCycleTimer = 0
        prevExpr = currentExpr
        currentExpr = currentExpr % 4 + 1
        exprTransition = 0  -- R2: 重置过渡
    end

    -- R2: 表情过渡推进
    if exprTransition < 1 then
        exprTransition = math.min(1, exprTransition + dt * EXPR_TRANSITION_SPEED)
    end

    -- 眨眼系统
    blinkTimer = blinkTimer + dt
    if isBlinking then
        if blinkTimer >= BLINK_DURATION then
            isBlinking = false
            blinkTimer = 0
            nextBlinkTime = 2.0 + math.random() * 3.0
        end
    else
        if blinkTimer >= nextBlinkTime then
            isBlinking = true
            blinkTimer = 0
        end
    end

    -- R3: 瞳孔注视微动
    gazeTimer = gazeTimer + dt
    if gazeTimer >= nextGazeTime then
        gazeTimer = 0
        nextGazeTime = 1.0 + math.random() * 2.5
        gazeX = (math.random() * 2 - 1) * 0.8  -- 随机方向 -0.8 ~ +0.8
    end
    -- 注视平滑回中 (缓慢衰减)
    if gazeTimer > nextGazeTime * 0.6 then
        gazeX = gazeX * (1 - dt * 2.0)
    end

    -- R3: 小鸡周期性跳跃
    if chickHopPhase > 0 then
        chickHopPhase = chickHopPhase + dt * 2.5  -- 跳跃速度
        if chickHopPhase >= 1.0 then
            chickHopPhase = 0  -- 落地
        end
    else
        -- 每 2.5~4.5 秒跳一次
        if math.fmod(globalTime, 3.5 + math.sin(globalTime * 0.3) * 1.0) < dt then
            chickHopPhase = 0.01  -- 起跳
        end
    end
end

---@param eventType string
---@param eventData KeyDownEventData
function HandleKeyDown(eventType, eventData)
    local key = eventData["Key"]:GetInt()
    if key == KEY_ESCAPE then
        engine:Exit()
    elseif key == KEY_SPACE then
        prevExpr = currentExpr
        currentExpr = currentExpr % 4 + 1
        exprCycleTimer = 0
        exprTransition = 0
    end
end

-- ============================================================================
-- 生命周期
-- ============================================================================

function Start()
    SampleStart()
    SampleInitMouseMode(MM_FREE)

    vg = nvgCreate(1)
    if not vg then
        print("ERROR: Failed to create NanoVG context")
        return
    end

    fontNormal = nvgCreateFont(vg, "sans", "Fonts/MiSans-Regular.ttf")
    if fontNormal < 0 then
        print("WARNING: Failed to load font")
    end

    print("=== LG2-01: Q版角色 — 搬nana 风格 (R3) ===")
    print("Space: 切换表情 | 自动循环 " .. EXPR_CYCLE_INTERVAL .. "s")

    SubscribeToEvent(vg, "NanoVGRender", "HandleNanoVGRender")
    SubscribeToEvent("Update", "HandleUpdate")
    SubscribeToEvent("KeyDown", "HandleKeyDown")
end

function Stop()
    if vg then
        nvgDelete(vg)
        vg = nil
    end
end
