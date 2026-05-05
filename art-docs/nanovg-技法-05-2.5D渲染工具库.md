# NanoVG 绘制技法 — 2.5D 渲染工具库

> 纯 NanoVG 实现 2.5D 角色和自然场景的核心工具函数与技法。
> 适用于 Q 版角色、植被、物体等需要立体感的矢量绘制。

---

## 一、通用 Helper 函数库（10 个）

以下函数可直接复制到任何 NanoVG 项目中使用。

### 1.1 渐变填充椭圆

模拟球面光照的基础函数，用于身体、头部等圆润形体：

```lua
--- 渐变填充椭圆（顶部亮色 → 底部暗色）
---@param vg userdata NanoVG 上下文
---@param cx number 中心 X
---@param cy number 中心 Y
---@param rx number X 半径
---@param ry number Y 半径
---@param col table 主色 {r, g, b, a}
---@param shadeCol table 暗部色 {r, g, b, a}
---@param shadeRatio number 暗部起始比例（0.0-1.0，默认 0.55）
function drawSoftEllipse(vg, cx, cy, rx, ry, col, shadeCol, shadeRatio)
    shadeRatio = shadeRatio or 0.55
    nvgBeginPath(vg)
    nvgEllipse(vg, cx, cy, rx, ry)
    nvgFillPaint(vg, nvgLinearGradient(vg,
        cx, cy - ry,
        cx, cy + ry * shadeRatio,
        nvgRGBA(col[1], col[2], col[3], col[4] or 255),
        nvgRGBA(shadeCol[1], shadeCol[2], shadeCol[3], shadeCol[4] or 255)))
    nvgFill(vg)
end
```

### 1.2 渐变填充圆

椭圆的简化版本，用于眼睛、关节、装饰物：

```lua
function drawSoftCircle(vg, cx, cy, r, col, shadeCol)
    drawSoftEllipse(vg, cx, cy, r, r, col, shadeCol)
end
```

### 1.3 地面阴影（径向渐变）

任何站立物体都需要的接地感：

```lua
--- 地面阴影（椭圆径向渐变）
function drawGroundShadow(vg, cx, groundY, rx, ry, alpha)
    alpha = alpha or 40
    nvgBeginPath(vg)
    nvgEllipse(vg, cx, groundY, rx, ry)
    nvgFillPaint(vg, nvgRadialGradient(vg, cx, groundY,
        rx * 0.1, rx,
        nvgRGBA(0, 0, 0, alpha),
        nvgRGBA(0, 0, 0, 0)))
    nvgFill(vg)
end
```

### 1.4 紧密接触阴影

物体底部最暗的近距离暗影，增强"站在地面上"的感觉：

```lua
--- 接触阴影（更小、更暗、更紧凑）
function drawContactShadow(vg, cx, groundY, rx, alpha)
    alpha = alpha or 60
    nvgBeginPath(vg)
    nvgEllipse(vg, cx, groundY, rx * 0.5, rx * 0.1)
    nvgFillPaint(vg, nvgRadialGradient(vg, cx, groundY,
        0, rx * 0.5,
        nvgRGBA(0, 0, 0, alpha),
        nvgRGBA(0, 0, 0, 0)))
    nvgFill(vg)
end
```

### 1.5 顶部环境光

模拟 AO（环境光遮蔽），物体顶部微微提亮：

```lua
--- 顶部白色高光（模拟环境光从上方照射）
function drawTopHighlight(vg, cx, cy, rx, ry, alpha)
    alpha = alpha or 25
    nvgBeginPath(vg)
    nvgEllipse(vg, cx, cy - ry * 0.3, rx * 0.6, ry * 0.4)
    nvgFillPaint(vg, nvgRadialGradient(vg,
        cx, cy - ry * 0.3,
        0, rx * 0.5,
        nvgRGBA(255, 255, 255, alpha),
        nvgRGBA(255, 255, 255, 0)))
    nvgFill(vg)
end
```

### 1.6 环境色反射

物体底部反弹的环境光色，增加色彩丰富度：

```lua
--- 环境色反射（底部暖色光反弹）
function drawEnvReflection(vg, cx, cy, rx, ry, alpha)
    alpha = alpha or 15
    nvgBeginPath(vg)
    nvgEllipse(vg, cx, cy + ry * 0.4, rx * 0.5, ry * 0.3)
    nvgFillPaint(vg, nvgRadialGradient(vg,
        cx, cy + ry * 0.4,
        0, rx * 0.4,
        nvgRGBA(255, 220, 180, alpha),  -- 暖色调
        nvgRGBA(255, 220, 180, 0)))
    nvgFill(vg)
end
```

### 1.7 柔边轮廓线

比硬描边更柔和的轮廓效果，用 2 层渐变椭圆实现：

```lua
--- 柔边轮廓线（外圈暗色描边 + 内圈遮盖 = 柔边效果）
function drawEdgeContour(vg, cx, cy, rx, ry, col, alpha)
    alpha = alpha or 20
    -- 外圈（略大）
    nvgBeginPath(vg)
    nvgEllipse(vg, cx, cy, rx + 1.5, ry + 1.5)
    nvgFillColor(vg, nvgRGBA(col[1], col[2], col[3], alpha))
    nvgFill(vg)
end
```

### 1.8 腮红渐变

角色脸颊红晕，用于可爱风角色：

```lua
--- 径向腮红（粉色渐变圆）
function drawBlushGradient(vg, cx, cy, r, alpha)
    alpha = alpha or 50
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy, r)
    nvgFillPaint(vg, nvgRadialGradient(vg, cx, cy,
        r * 0.2, r,
        nvgRGBA(255, 120, 120, alpha),
        nvgRGBA(255, 120, 120, 0)))
    nvgFill(vg)
end
```

### 1.9 圆端肢体段

Q 版角色的手臂、腿部等短肢体：

```lua
--- 圆端肢体段（lineCap=round 的粗线条）
function drawLimb(vg, x1, y1, x2, y2, width, col)
    nvgBeginPath(vg)
    nvgMoveTo(vg, x1, y1)
    nvgLineTo(vg, x2, y2)
    nvgStrokeWidth(vg, width)
    nvgLineCap(vg, NVG_ROUND)
    nvgStrokeColor(vg, nvgRGBA(col[1], col[2], col[3], col[4] or 255))
    nvgStroke(vg)
end
```

### 1.10 Bézier 曲线段

尾巴、触手、藤蔓等弯曲肢体：

```lua
--- 三次 Bézier 曲线段
function drawCurve(vg, x1, y1, cx1, cy1, cx2, cy2, x2, y2, width, col)
    nvgBeginPath(vg)
    nvgMoveTo(vg, x1, y1)
    nvgBezierTo(vg, cx1, cy1, cx2, cy2, x2, y2)
    nvgStrokeWidth(vg, width)
    nvgLineCap(vg, NVG_ROUND)
    nvgStrokeColor(vg, nvgRGBA(col[1], col[2], col[3], col[4] or 255))
    nvgStroke(vg)
end
```

---

## 二、角色渲染技法

### 2.1 Q 版角色绘制顺序

```
从底到顶：
1. 地面阴影（drawGroundShadow + drawContactShadow）
2. 后层肢体（后方手臂/尾巴）
3. 身体（drawSoftEllipse + 腹部亮区）
4. 头部（drawSoftCircle + 环境反射 + 顶部高光）
5. 五官（眼睛/嘴巴/鼻子 + 腮红）
6. 前层肢体（前方手臂/腿）
7. 配饰（帽子/蝴蝶结/道具）
8. 边缘轮廓（drawEdgeContour）
```

### 2.2 表情系统

4 种表情状态 + 平滑过渡：

```lua
local EXPRESSIONS = { HAPPY = 1, SURPRISED = 2, SAD = 3, ANGRY = 4 }

-- 平滑过渡
local exprTransition = 0  -- 0→1 过渡进度
local TRANSITION_SPEED = 3.0

function updateExpression(dt)
    if exprTransition < 1.0 then
        exprTransition = math.min(1.0, exprTransition + dt * TRANSITION_SPEED)
    end
end

-- 在绘制时用 exprTransition 插值
-- 例如：眼睛大小在 HAPPY(正常) 和 SURPRISED(放大) 之间插值
local eyeScale = lerp(normalScale, surprisedScale, exprTransition)
```

### 2.3 眨眼系统

随机定时器触发，闭合→恢复过渡：

```lua
local blinkTimer = 0
local blinkState = 0      -- 0=睁眼, 1=闭合中, 2=恢复中
local blinkProgress = 0
local BLINK_INTERVAL = 3.0 + math.random() * 2.0  -- 3-5 秒随机
local BLINK_SPEED = 8.0    -- 闭合速度

function updateBlink(dt)
    blinkTimer = blinkTimer + dt
    if blinkState == 0 and blinkTimer >= BLINK_INTERVAL then
        blinkState = 1
        blinkProgress = 0
        blinkTimer = 0
        BLINK_INTERVAL = 3.0 + math.random() * 2.0  -- 重新随机
    end
    if blinkState == 1 then
        blinkProgress = blinkProgress + dt * BLINK_SPEED
        if blinkProgress >= 1.0 then blinkState = 2 end
    elseif blinkState == 2 then
        blinkProgress = blinkProgress - dt * BLINK_SPEED
        if blinkProgress <= 0 then blinkState = 0; blinkProgress = 0 end
    end
end

-- 绘制时：眼睛高度 *= (1 - blinkProgress)
-- blinkProgress=0 全睁，blinkProgress=1 全闭
```

### 2.4 注视追踪

鼠标位置驱动的微小偏移 + 平滑回中：

```lua
local gazeX, gazeY = 0, 0
local GAZE_SPEED = 3.0
local GAZE_AMOUNT = 2.0  -- 最大偏移像素

function updateGaze(dt, mouseX, mouseY, characterX, characterY)
    local dx = (mouseX - characterX) / screenW
    local dy = (mouseY - characterY) / screenH
    local targetX = math.max(-1, math.min(1, dx)) * GAZE_AMOUNT
    local targetY = math.max(-1, math.min(1, dy)) * GAZE_AMOUNT
    gazeX = gazeX + (targetX - gazeX) * dt * GAZE_SPEED
    gazeY = gazeY + (targetY - gazeY) * dt * GAZE_SPEED
end

-- 绘制眼睛时：瞳孔位置 += (gazeX, gazeY)
```

### 2.5 SAD 表情眼皮技巧

悲伤眼睛 = 上方用填充色矩形遮盖瞳孔上半部（不用 stroke 画线）：

```lua
-- ✅ 用填充遮罩
nvgSave(vg)
nvgIntersectScissor(vg, eyeX - eyeR, eyeY - eyeR, eyeR * 2, eyeR * 0.7)
nvgBeginPath(vg)
nvgCircle(vg, eyeX, eyeY, eyeR)
nvgFillColor(vg, skinColor)  -- 用皮肤色遮盖
nvgFill(vg)
nvgRestore(vg)
```

---

## 三、自然场景技法

### 3.1 多瓣 Bézier 树冠轮廓

9 瓣 Bézier 曲线生成有机感树冠：

```lua
function buildCanopyPath(vg, cx, cy, baseR, lobeCount, time)
    lobeCount = lobeCount or 9
    nvgBeginPath(vg)
    for i = 0, lobeCount - 1 do
        local angle = (i / lobeCount) * math.pi * 2 - math.pi / 2
        local nextAngle = ((i + 1) / lobeCount) * math.pi * 2 - math.pi / 2

        -- 每瓣有独立的半径波动（呼吸动画）
        local breathe = 1.0 + 0.02 * math.sin(time * 1.5 + i * 0.7)
        local r = baseR * breathe

        local px = cx + math.cos(angle) * r
        local py = cy + math.sin(angle) * r
        local nx = cx + math.cos(nextAngle) * r
        local ny = cy + math.sin(nextAngle) * r

        -- 控制点向外凸出
        local midAngle = (angle + nextAngle) / 2
        local bulge = r * 0.35
        local cpx = cx + math.cos(midAngle) * (r + bulge)
        local cpy = cy + math.sin(midAngle) * (r + bulge)

        if i == 0 then
            nvgMoveTo(vg, px, py)
        end
        nvgQuadTo(vg, cpx, cpy, nx, ny)
    end
    nvgClosePath(vg)
end
```

### 3.2 2.5D 树冠分层渲染

```
绘制顺序（从底到顶）：
1. 暗部基底（整体暗色填充，带渐变）
2. AO 阴影（底部 1/3 区域加暗）
3. 明暗分界线（Terminator band，水平渐变条）
4. Rim light（边缘高光，上半圈弧线）
5. 叶片印章（小椭圆随机分布在轮廓上）
6. 斑驳光影（随机圆形亮斑）
```

### 3.3 圆柱形树干

径向明暗模拟圆柱体：

```lua
-- 整体渐变（左暗→中亮→右暗）
nvgFillPaint(vg, nvgLinearGradient(vg,
    x - trunkW/2, y,
    x + trunkW/2, y,
    nvgRGBA(darkBark[1], darkBark[2], darkBark[3], 255),
    nvgRGBA(lightBark[1], lightBark[2], lightBark[3], 255)))

-- 中央亮带（高光反射）
nvgBeginPath(vg)
nvgRect(vg, x - trunkW * 0.1, y, trunkW * 0.2, trunkH)
nvgFillColor(vg, nvgRGBA(255, 255, 255, 20))
nvgFill(vg)
```

### 3.4 粒子系统通用框架

4 种粒子（花瓣/萤火虫/落叶/雪花）共用结构：

```lua
local particles = {}

function spawnParticle(type)
    table.insert(particles, {
        x = startX, y = startY,
        vx = velX, vy = velY,
        life = maxLife,
        age = 0,
        size = baseSize,
        rotation = 0,
        type = type,
    })
end

function updateParticles(dt)
    for i = #particles, 1, -1 do
        local p = particles[i]
        p.age = p.age + dt
        if p.age >= p.life then
            table.remove(particles, i)
        else
            local t = p.age / p.life
            p.x = p.x + p.vx * dt
            p.y = p.y + p.vy * dt
            p.alpha = 1 - t  -- 渐隐

            -- 类型特化行为
            if p.type == "petal" then
                p.x = p.x + math.sin(p.age * 3) * 0.5  -- 飘摆
            elseif p.type == "firefly" then
                p.alpha = 0.5 + 0.5 * math.sin(p.age * 5)  -- 闪烁
            elseif p.type == "leaf" then
                p.rotation = p.rotation + dt * 2  -- 旋转
            elseif p.type == "snow" then
                p.x = p.x + math.sin(p.age * 1.5) * 0.3  -- 缓飘
            end
        end
    end
end
```

### 3.5 投射阴影

多层叠加制造柔和边缘：

```lua
function drawCastShadow(vg, cx, groundY, width, layers)
    layers = layers or 3
    for i = 1, layers do
        local ratio = i / layers
        local alpha = math.floor(30 * (1 - ratio * 0.6))
        local rx = width * (0.8 + ratio * 0.3)
        local ry = width * 0.08 * (0.5 + ratio * 0.5)

        nvgBeginPath(vg)
        nvgEllipse(vg, cx, groundY, rx, ry)
        nvgFillPaint(vg, nvgRadialGradient(vg, cx, groundY,
            rx * 0.1, rx,
            nvgRGBA(0, 0, 0, alpha),
            nvgRGBA(0, 0, 0, 0)))
        nvgFill(vg)
    end
end
```

---

## 四、配色参考

### 4.1 Q 版角色常用色

```lua
-- 皮肤色系
local SKIN_LIGHT  = {255, 220, 190}
local SKIN_MEDIUM = {240, 200, 170}
local SKIN_SHADE  = {220, 175, 145}

-- 腮红
local BLUSH = {255, 120, 120}

-- 眼白 / 瞳孔
local EYE_WHITE = {255, 255, 255}
local PUPIL_DARK = {40, 30, 30}
local PUPIL_HIGHLIGHT = {255, 255, 255}  -- 高光点
```

### 4.2 四季配色要点

| 季节 | 树冠主色 | 树冠暗部 | 装饰粒子 | 氛围色 |
|------|---------|---------|---------|--------|
| 春 | 粉绿 (150,210,130) | 深绿 (80,150,70) | 粉色花瓣 | 暖黄 |
| 夏 | 翠绿 (60,180,80) | 墨绿 (30,120,50) | 萤火虫 | 金黄 |
| 秋 | 橙红 (230,150,50) | 深棕 (160,90,30) | 枯叶 | 暖橙 |
| 冬 | 灰蓝 (170,180,195) | 深灰 (120,130,145) | 雪花 | 冷蓝 |
