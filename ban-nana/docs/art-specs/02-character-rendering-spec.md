# 搬nana 角色渲染规范

> 所有角色（猴子、动物）的 NanoVG 程序化渲染标准。
> 角色在原型阶段使用 NanoVG 程序化绘制，后续可替换为 AI 生图贴图。

---

## 一、角色渲染顺序（铁律）

所有角色遵循统一渲染顺序，从后到前：

```
1. 投地阴影    — drawGroundShadow()
2. 后方肢体    — drawLimb()（远离观察者的手脚）
3. 躯干主体    — drawSoftEllipse()
4. 头部        — drawSoftCircle()
5. 面部特征    — 眼睛、嘴巴、腮红
6. 前方肢体    — drawLimb()（靠近观察者的手脚）
7. 装饰/手持物 — 帽子、围裙、搬运物品
8. 边缘轮廓    — drawEdgeContour()（可选，增加辨识度）
```

---

## 二、通用渲染函数库

### 2.1 柔和椭圆（躯体用）

```lua
--- 带底部暗化的柔和椭圆，用于身体/头部
function drawSoftEllipse(vg, cx, cy, rx, ry, col, shadeCol, shadeRatio)
    shadeRatio = shadeRatio or 0.6
    local paint = nvgLinearGradient(vg,
        cx, cy - ry,        -- 顶部
        cx, cy + ry,        -- 底部
        col,                -- 主色（亮）
        shadeCol            -- 暗化色
    )
    nvgBeginPath(vg)
    nvgEllipse(vg, cx, cy, rx, ry)
    nvgFillPaint(vg, paint)
    nvgFill(vg)
end
```

### 2.2 柔和圆形（头部用）

```lua
function drawSoftCircle(vg, cx, cy, r, col, shadeCol)
    drawSoftEllipse(vg, cx, cy, r, r, col, shadeCol)
end
```

### 2.3 投地阴影

```lua
--- 所有实体的地面阴影：椭圆径向渐变
function drawGroundShadow(vg, cx, groundY, rx, ry, alpha)
    alpha = alpha or 100
    local paint = nvgRadialGradient(vg,
        cx, groundY,
        rx * 0.3, rx,
        nvgRGBA(0, 0, 0, alpha),
        nvgRGBA(0, 0, 0, 0)
    )
    nvgBeginPath(vg)
    nvgEllipse(vg, cx, groundY, rx, ry)
    nvgFillPaint(vg, paint)
    nvgFill(vg)
end
```

### 2.4 接触阴影（脚底）

```lua
--- 更浓缩的接触阴影，表示物体与地面接触
function drawContactShadow(vg, cx, groundY, rx, alpha)
    alpha = alpha or 60
    local ry = rx * 0.25
    local paint = nvgRadialGradient(vg,
        cx, groundY,
        rx * 0.2, rx,
        nvgRGBA(0, 0, 0, alpha),
        nvgRGBA(0, 0, 0, 0)
    )
    nvgBeginPath(vg)
    nvgEllipse(vg, cx, groundY, rx, ry)
    nvgFillPaint(vg, paint)
    nvgFill(vg)
end
```

### 2.5 顶部高光

```lua
--- 头顶/身体顶部的环境高光
function drawTopHighlight(vg, cx, cy, rx, ry, alpha)
    alpha = alpha or 120
    local paint = nvgRadialGradient(vg,
        cx, cy - ry * 0.3,  -- 偏上
        rx * 0.3, rx * 0.8,
        nvgRGBA(255, 255, 255, alpha),
        nvgRGBA(255, 255, 255, 0)
    )
    nvgBeginPath(vg)
    nvgEllipse(vg, cx, cy - ry * 0.2, rx * 0.7, ry * 0.5)
    nvgFillPaint(vg, paint)
    nvgFill(vg)
end
```

### 2.6 边缘轮廓

```lua
--- 同色系加深的外轮廓，增加辨识度
function drawEdgeContour(vg, cx, cy, rx, ry, col, alpha)
    alpha = alpha or 80
    nvgBeginPath(vg)
    nvgEllipse(vg, cx, cy, rx, ry)
    nvgStrokeColor(vg, nvgRGBA(col[1] * 0.4, col[2] * 0.4, col[3] * 0.4, alpha))
    nvgStrokeWidth(vg, 2.0)
    nvgStroke(vg)
end
```

### 2.7 腮红

```lua
--- 脸颊腮红圆点
function drawBlush(vg, cx, cy, r, alpha)
    alpha = alpha or 60
    local paint = nvgRadialGradient(vg,
        cx, cy, r * 0.2, r,
        nvgRGBA(255, 150, 150, alpha),
        nvgRGBA(255, 150, 150, 0)
    )
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy, r)
    nvgFillPaint(vg, paint)
    nvgFill(vg)
end
```

### 2.8 肢体线段

```lua
--- 圆角线段表示手臂/腿部
function drawLimb(vg, x1, y1, x2, y2, width, col)
    nvgBeginPath(vg)
    nvgMoveTo(vg, x1, y1)
    nvgLineTo(vg, x2, y2)
    nvgStrokeColor(vg, col)
    nvgStrokeWidth(vg, width)
    nvgLineCap(vg, NVG_ROUND)
    nvgStroke(vg)
end
```

### 2.9 曲线肢体（更自然）

```lua
--- 贝塞尔曲线肢体，用于弯曲手臂/尾巴
function drawCurve(vg, x1, y1, cx1, cy1, cx2, cy2, x2, y2, width, col)
    nvgBeginPath(vg)
    nvgMoveTo(vg, x1, y1)
    nvgBezierTo(vg, cx1, cy1, cx2, cy2, x2, y2)
    nvgStrokeColor(vg, col)
    nvgStrokeWidth(vg, width)
    nvgLineCap(vg, NVG_ROUND)
    nvgStroke(vg)
end
```

---

## 三、主角猴子渲染规范

### 3.1 猴子尺寸定义

```lua
-- 等距世界中猴子的渲染尺寸（像素，基于逻辑分辨率）
local MONKEY = {
    -- 整体约 40x60 像素
    bodyRX = 14,     -- 躯干横半径
    bodyRY = 16,     -- 躯干纵半径
    headR  = 12,     -- 头部半径
    faceR  = 8,      -- 脸部（浅色圆）半径
    eyeR   = 2.5,    -- 眼睛半径
    earR   = 5,      -- 耳朵半径
    limbW  = 5,      -- 肢体线宽
    shadowRX = 16,   -- 投地阴影横半径
    shadowRY = 6,    -- 投地阴影纵半径
}
```

### 3.2 猴子配色

```lua
local MonkeyColors = {
    fur      = nvgRGBA(160, 100, 50, 255),   -- 棕色毛发
    furShade = nvgRGBA(120, 70, 30, 255),     -- 毛发暗部
    face     = nvgRGBA(240, 200, 160, 255),   -- 浅肤色脸部
    faceShade= nvgRGBA(220, 175, 130, 255),   -- 脸部暗部
    eye      = nvgRGBA(40, 30, 20, 255),      -- 深棕眼睛
    eyeWhite = nvgRGBA(255, 255, 255, 255),   -- 眼白
    nose     = nvgRGBA(100, 60, 30, 255),     -- 鼻子
    mouth    = nvgRGBA(180, 80, 60, 255),     -- 嘴巴
    apron    = nvgRGBA(108, 198, 68, 255),    -- 绿色围裙
}
```

### 3.3 猴子完整渲染流程

```lua
function drawMonkey(vg, x, y, dir, state, carrying)
    -- dir: "down"/"up"/"left"/"right"
    -- state: "idle"/"walk"/"carry"/"sleep"
    -- carrying: 搬运物品列表（可为nil）

    local M = MONKEY
    local bodyY = y - M.bodyRY - 4  -- 身体中心
    local headY = bodyY - M.bodyRY - M.headR + 4  -- 头部中心

    -- 1. 投地阴影
    drawGroundShadow(vg, x, y, M.shadowRX, M.shadowRY, 100)

    -- 2. 后方肢体（根据朝向决定哪只在后）
    drawBackLimbs(vg, x, bodyY, y, dir, state)

    -- 3. 躯干
    drawSoftEllipse(vg, x, bodyY, M.bodyRX, M.bodyRY,
        MonkeyColors.fur, MonkeyColors.furShade)

    -- 4. 围裙（覆盖在躯干前面）
    drawApron(vg, x, bodyY, M.bodyRX)

    -- 5. 头部
    drawSoftCircle(vg, x, headY, M.headR,
        MonkeyColors.fur, MonkeyColors.furShade)

    -- 6. 耳朵（两侧圆形）
    drawEar(vg, x - M.headR - 2, headY - 2, M.earR)
    drawEar(vg, x + M.headR + 2, headY - 2, M.earR)

    -- 7. 脸部（浅色圆）
    drawSoftCircle(vg, x, headY + 2, M.faceR,
        MonkeyColors.face, MonkeyColors.faceShade)

    -- 8. 表情
    drawFace(vg, x, headY, state)

    -- 9. 前方肢体
    drawFrontLimbs(vg, x, bodyY, y, dir, state)

    -- 10. 搬运物品（头顶堆叠）
    if carrying and #carrying > 0 then
        drawCarryStack(vg, x, headY - M.headR, carrying)
    end

    -- 11. 状态特效（睡眠 Zzz 等）
    if state == "sleep" then
        drawSleepZzz(vg, x + 15, headY - 15)
    end
end
```

### 3.4 表情系统

```lua
-- 四种表情状态
local EXPRESSIONS = {
    normal = {
        eyeType = "round",    -- 圆形眼睛
        mouthType = "smile",  -- 微笑弧线
    },
    happy = {
        eyeType = "squint",   -- 眯眼（倒U弧线）
        mouthType = "grin",   -- 咧嘴笑
    },
    tired = {
        eyeType = "half",     -- 半闭眼
        mouthType = "flat",   -- 一字嘴
    },
    sleep = {
        eyeType = "closed",   -- 闭眼（弧线）
        mouthType = "flat",   -- 一字嘴
    },
}

function drawFace(vg, cx, cy, state)
    local expr = EXPRESSIONS[state] or EXPRESSIONS.normal

    -- 眼睛
    local eyeSpacing = 6
    drawEye(vg, cx - eyeSpacing, cy - 1, expr.eyeType)
    drawEye(vg, cx + eyeSpacing, cy - 1, expr.eyeType)

    -- 鼻子（小椭圆）
    nvgBeginPath(vg)
    nvgEllipse(vg, cx, cy + 2, 2, 1.5)
    nvgFillColor(vg, MonkeyColors.nose)
    nvgFill(vg)

    -- 嘴巴
    drawMouth(vg, cx, cy + 5, expr.mouthType)

    -- 腮红
    drawBlush(vg, cx - 9, cy + 3, 4, 50)
    drawBlush(vg, cx + 9, cy + 3, 4, 50)
end
```

### 3.5 眨眼系统

```lua
-- 随机 3~5 秒触发一次眨眼
local blinkTimer = 0
local blinkDuration = 0.15  -- 眨眼持续时间
local isBlinking = false
local nextBlinkTime = 3 + math.random() * 2

function updateBlink(dt)
    blinkTimer = blinkTimer + dt
    if not isBlinking then
        if blinkTimer >= nextBlinkTime then
            isBlinking = true
            blinkTimer = 0
        end
    else
        if blinkTimer >= blinkDuration then
            isBlinking = false
            blinkTimer = 0
            nextBlinkTime = 3 + math.random() * 2
        end
    end
end

-- 在 drawEye 中检查 isBlinking，闭眼时画弧线代替圆
```

---

## 四、动物渲染规范

### 4.1 鸡（Chicken）

```lua
local ChickenColors = {
    body     = nvgRGBA(245, 240, 220, 255),   -- 米白羽毛
    bodyShade= nvgRGBA(220, 210, 185, 255),
    comb     = nvgRGBA(220, 50, 30, 255),     -- 红色鸡冠
    beak     = nvgRGBA(255, 180, 50, 255),    -- 橙黄色喙
    wattle   = nvgRGBA(200, 40, 30, 255),     -- 肉髯
    eye      = nvgRGBA(20, 20, 20, 255),
    leg      = nvgRGBA(230, 170, 60, 255),    -- 黄色脚
}

local CHICKEN = {
    bodyRX = 14, bodyRY = 12,  -- 圆胖身体
    headR = 8,
    combH = 6,
    tailRX = 8, tailRY = 5,
}

-- 渲染顺序：阴影 → 尾巴 → 身体 → 头 → 鸡冠 → 面部 → 脚
-- 状态：idle / eating / producing / sleep
```

### 4.2 牛（Cow）

```lua
local CowColors = {
    body      = nvgRGBA(245, 245, 245, 255),   -- 白色身体
    spots     = nvgRGBA(50, 50, 50, 255),      -- 黑色斑点
    bodyShade = nvgRGBA(220, 220, 220, 255),
    nose      = nvgRGBA(255, 200, 180, 255),   -- 粉色鼻子
    horn      = nvgRGBA(240, 220, 180, 255),   -- 角
    bell      = nvgRGBA(255, 215, 0, 255),     -- 铃铛（金色）
    eye       = nvgRGBA(30, 30, 30, 255),
    hoof      = nvgRGBA(80, 60, 40, 255),      -- 蹄子
}

local COW = {
    bodyRX = 20, bodyRY = 14,  -- 横宽身体
    headR = 10,
    hornH = 6,
    legW = 5, legH = 12,
}

-- 渲染顺序：阴影 → 后腿 → 身体 → 斑点 → 头 → 角 → 面部 → 铃铛 → 前腿
-- 牛的斑点用 2~3 个不规则椭圆
-- 状态：idle / eating / producing / sleep
```

### 4.3 顾客猴子（Customer Monkey）

```lua
-- 与主角猴子相同的渲染结构，通过以下方式区分：
-- 1. 毛色变体（灰棕、深棕、红棕、金棕）
-- 2. 帽子/头饰（不同颜色和形状）
-- 3. 无围裙

local CustomerVariants = {
    { fur = nvgRGBA(140, 90, 50, 255), hat = "cap_red" },
    { fur = nvgRGBA(100, 80, 60, 255), hat = "cap_blue" },
    { fur = nvgRGBA(180, 120, 70, 255), hat = "bow_pink" },
    { fur = nvgRGBA(130, 100, 80, 255), hat = "none" },
}
```

---

## 五、搬运物品渲染

### 5.1 头顶堆叠显示

```lua
-- 物品在猴子头顶垂直堆叠
-- 每个物品间距 12px，从底部开始
function drawCarryStack(vg, cx, topY, items)
    local ITEM_SIZE = 16     -- 物品图标半径
    local STACK_GAP = 14     -- 堆叠间距
    local startY = topY - 4  -- 头顶起始位置

    for i = #items, 1, -1 do
        local itemY = startY - (i - 1) * STACK_GAP
        drawItemIcon(vg, cx, itemY, ITEM_SIZE, items[i])
    end
end
```

### 5.2 物品图标速绘（原型阶段）

```lua
-- 原型阶段用简单几何+色块表示物品
local ItemDrawers = {
    banana = function(vg, cx, cy, r)
        -- 黄色弧形
        nvgBeginPath(vg)
        nvgArc(vg, cx, cy, r, math.rad(-30), math.rad(210), NVG_CW)
        nvgStrokeColor(vg, nvgRGBA(255, 215, 0, 255))
        nvgStrokeWidth(vg, r * 0.6)
        nvgLineCap(vg, NVG_ROUND)
        nvgStroke(vg)
    end,
    corn = function(vg, cx, cy, r)
        -- 黄色椭圆 + 绿叶
        nvgBeginPath(vg)
        nvgEllipse(vg, cx, cy, r * 0.5, r)
        nvgFillColor(vg, nvgRGBA(255, 220, 50, 255))
        nvgFill(vg)
        -- 绿叶尖
        nvgBeginPath(vg)
        nvgMoveTo(vg, cx, cy - r)
        nvgLineTo(vg, cx - 4, cy - r - 5)
        nvgLineTo(vg, cx + 4, cy - r - 5)
        nvgFillColor(vg, nvgRGBA(100, 180, 50, 255))
        nvgFill(vg)
    end,
    egg = function(vg, cx, cy, r)
        -- 白色椭圆
        nvgBeginPath(vg)
        nvgEllipse(vg, cx, cy, r * 0.7, r)
        nvgFillColor(vg, nvgRGBA(250, 245, 235, 255))
        nvgFill(vg)
        nvgStrokeColor(vg, nvgRGBA(220, 210, 195, 255))
        nvgStrokeWidth(vg, 1.0)
        nvgStroke(vg)
    end,
    milk = function(vg, cx, cy, r)
        -- 白色瓶子形状
        nvgBeginPath(vg)
        nvgRoundedRect(vg, cx - r * 0.5, cy - r, r, r * 2, 3)
        nvgFillColor(vg, nvgRGBA(240, 245, 255, 255))
        nvgFill(vg)
        nvgStrokeColor(vg, nvgRGBA(100, 150, 220, 255))
        nvgStrokeWidth(vg, 1.0)
        nvgStroke(vg)
    end,
    popcorn = function(vg, cx, cy, r)
        -- 红白条纹桶 + 顶部爆米花
        nvgBeginPath(vg)
        nvgRoundedRect(vg, cx - r * 0.6, cy - r * 0.3, r * 1.2, r * 1.3, 2)
        nvgFillColor(vg, nvgRGBA(220, 40, 40, 255))
        nvgFill(vg)
        -- 顶部白色爆米花球
        nvgBeginPath(vg)
        nvgCircle(vg, cx - 3, cy - r * 0.5, 4)
        nvgCircle(vg, cx + 3, cy - r * 0.5, 4)
        nvgCircle(vg, cx, cy - r * 0.7, 4)
        nvgFillColor(vg, nvgRGBA(255, 250, 220, 255))
        nvgFill(vg)
    end,
    yogurt = function(vg, cx, cy, r)
        -- 粉色杯子 + 顶部螺旋
        nvgBeginPath(vg)
        nvgRoundedRect(vg, cx - r * 0.5, cy - r * 0.2, r, r * 1.2, 3)
        nvgFillColor(vg, nvgRGBA(255, 200, 210, 255))
        nvgFill(vg)
        -- 顶部白色奶油
        nvgBeginPath(vg)
        nvgEllipse(vg, cx, cy - r * 0.3, r * 0.5, r * 0.3)
        nvgFillColor(vg, nvgRGBA(255, 255, 255, 255))
        nvgFill(vg)
    end,
}
```

---

## 六、走路动画规范

### 6.1 肢体摆动（简易双帧）

```lua
-- 走路时手脚交替摆动
-- 使用 sin 函数驱动，周期 0.4s（每步 0.2s）
local walkCycle = 0
local WALK_SPEED = math.pi * 5  -- 每秒 2.5 周期

function updateWalkCycle(dt, isWalking)
    if isWalking then
        walkCycle = walkCycle + dt * WALK_SPEED
    else
        -- 回归自然站姿
        walkCycle = walkCycle * 0.85
    end
end

-- 肢体偏移量
function getLimbOffset()
    local swing = math.sin(walkCycle) * 6  -- ±6 像素摆幅
    return swing
end
```

### 6.2 身体微弹

```lua
-- 走路时身体上下微弹
function getBodyBounce()
    return math.abs(math.sin(walkCycle * 2)) * 2  -- 0~2 像素弹跳
end
```

---

## 七、状态视觉规范

| 状态 | 表现 | 渲染细节 |
|------|------|---------|
| idle | 站立，偶尔眨眼 | 呼吸微动：body scale 1.0 ↔ 1.02，周期 2s |
| walk | 走动，手脚摆动 | 肢体 sin 摆动 + 身体微弹 |
| carry | 走动+头顶物品 | 同 walk + drawCarryStack |
| sleep | 闭眼+Zzz | 闭眼弧线 + 浮动 Z 字母 + 身体微降 |
| eat | 张嘴+食物消失 | 嘴巴张开弧线 + 食物 scale→0 动画 |
| produce | 身体抖动 | 快速左右微移 ±2px，周期 0.1s |

---

*版本: v1.0*
*创建日期: 2026-04-09*
*依据: nanovg-技法-05(2.5D工具库) + 搬nana game-brief + art-plan*
