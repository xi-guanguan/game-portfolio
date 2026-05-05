# NanoVG 绘制技法 — 游戏风格渲染管线

> 覆盖三种游戏 UI 风格：扁平卡通风、赛璐璞 RPG 风、极简几何风。
> 每种风格含完整管线 + 核心技巧代码片段。

---

## 一、扁平卡通风（12 层管线）

适用：Candy Crush、Among Us、Fall Guys 类休闲游戏

### 1.1 糖果多层文字（4 层渲染）

卡通风标题的核心技法。4 层叠加实现糖果文字：

```lua
-- 层1: 阴影（偏移 4px）
nvgFillColor(vg, nvgRGBA(30, 10, 45, 180))
nvgText(vg, cx + 4, y + 7, text, nil)

-- 层2: 深色描边（16方向，距离 3.5px）
for i = 0, 15 do
    local angle = (i / 16) * math.pi * 2
    nvgFillColor(vg, nvgRGBA(40, 18, 55, 235))
    nvgText(vg, cx + math.cos(angle) * 3.5,
                y + math.sin(angle) * 3.5, text, nil)
end

-- 层3: 白色内层（8方向，距离 1.5px）
for i = 0, 7 do
    local angle = (i / 8) * math.pi * 2
    nvgFillColor(vg, nvgRGBA(255, 255, 255, 190))
    nvgText(vg, cx + math.cos(angle) * 1.5,
                y + math.sin(angle) * 1.5, text, nil)
end

-- 层4: 3段 Scissor 渐变填充（上:亮黄 / 中:金色 / 下:橙色）
nvgSave(vg)
nvgIntersectScissor(vg, 0, y - 38, screenW, bandH)
nvgFillColor(vg, nvgRGBA(255, 245, 90, 255))
nvgText(vg, cx, y, text, nil)
nvgRestore(vg)
-- 中段、下段同理，用不同颜色
```

**经验**：16 方向 = 平滑描边，8 方向 = 略粗但足够。距离比 = 外 3.5 : 内 1.5。

### 1.2 3D 胶囊按钮

底部暗条 + 主体偏移 = 物理深度感：

```lua
-- 1. 底部暗色条（先画）
local bottomH = 11 * scaleT * (1 - pressT * 0.8)
nvgBeginPath(vg)
nvgRoundedRect(vg, x, y + bottomH, w, h, cornerR)
nvgFillColor(vg, nvgRGBA(colDark[1], colDark[2], colDark[3], 255))
nvgFill(vg)

-- 2. 主体（按下时向下偏移）
local bodyY = y + pressT * (bottomH * 0.8)
nvgBeginPath(vg)
nvgRoundedRect(vg, x, bodyY, w, h, cornerR)
nvgFillPaint(vg, nvgLinearGradient(vg, x, bodyY, x, bodyY + h,
    nvgRGBA(col[1]+50, col[2]+50, col[3]+50, 255),
    nvgRGBA(col[1], col[2], col[3], 255)))
nvgFill(vg)

-- 3. 光泽高光条（上部 32%）
nvgBeginPath(vg)
nvgRoundedRect(vg, x + 5, bodyY + 4, w - 10, h * 0.32, cornerR - 5)
nvgFillColor(vg, nvgRGBA(255, 255, 255, 105))
nvgFill(vg)
```

### 1.3 云朵渲染（只 Fill，不 Stroke）

多圆叠加组合。**绝对不画描边**，否则圆交界处出现线段伪影：

```lua
nvgBeginPath(vg)
nvgCircle(vg, cx, cy, s * 1.5)                -- 主圆
nvgCircle(vg, cx - s * 1.4, cy + s * 0.3, s * 1.1)  -- 左圆
nvgCircle(vg, cx + s * 1.4, cy + s * 0.2, s * 1.2)  -- 右圆
nvgRect(vg, cx - s * 2.8, cy + s * 0.1, s * 5.6, s * 1.0)  -- 底部填平

-- 渐变体积感：顶白 → 底灰蓝
nvgFillPaint(vg, nvgLinearGradient(vg,
    cx, cy - s * 1.5, cx, cy + s * 1.2,
    nvgRGBA(255, 255, 255, 252),
    nvgRGBA(218, 228, 245, 242)))
nvgFill(vg)  -- 只 Fill！不 Stroke！
```

### 1.4 气泡径向渐变

偏心径向渐变模拟高光反射：

```lua
local bubGrad = nvgRadialGradient(vg,
    bx - br * 0.3, by - br * 0.3,  -- 中心偏左上
    br * 0.1, br,
    nvgRGBA(col[1]+60, col[2]+60, col[3]+60, 100),
    nvgRGBA(col[1], col[2], col[3], 70))

-- 椭圆高光斑
nvgBeginPath(vg)
nvgEllipse(vg, bx - br * 0.25, by - br * 0.30, br * 0.25, br * 0.15)
nvgFillColor(vg, nvgRGBA(255, 255, 255, 160))
nvgFill(vg)
```

### 1.5 草地天地分界（渐变过渡，不画轮廓线）

```lua
-- ✅ 正确：渐变过渡条（草地上方 30px，透明→绿色）
nvgBeginPath(vg)
nvgRect(vg, 0, groundY - 30, screenW, 35)
nvgFillPaint(vg, nvgLinearGradient(vg, 0, groundY - 30, 0, groundY + 5,
    nvgRGBA(grassR, grassG, grassB, 0),
    nvgRGBA(grassR, grassG, grassB, 60)))
nvgFill(vg)

-- ❌ 错误：不要在草地路径上画 nvgStroke（会与渐变叠加成双线）
```

### 1.6 暗角效果（Vignette）

四边 LinearGradient。明亮背景阈值更高：

```lua
-- alpha ≥ 65, 带宽 ≥ 12% 才能感知
local edgeW = screenW * 0.12
nvgBeginPath(vg)
nvgRect(vg, 0, 0, edgeW, screenH)
nvgFillPaint(vg, nvgLinearGradient(vg, 0, 0, edgeW, 0,
    nvgRGBA(0, 0, 30, 65),
    nvgRGBA(0, 0, 30, 0)))
nvgFill(vg)
-- 右/上/下三边同理
```

---

## 二、赛璐璐 RPG 风

适用：塞尔达 Wind Waker、原神、堡垒之夜类 RPG UI

### 2.1 赛璐璐硬边阴影

用 `nvgIntersectScissor` 裁切，产生无渐变的硬边阴影（赛璐璐特征）：

```lua
nvgSave(vg)
nvgIntersectScissor(vg, x, y + h * 0.55, w, h * 0.45)
nvgBeginPath(vg)
nvgRoundedRect(vg, x, y, w, h, cr)
nvgFillColor(vg, nvgRGBA(0, 0, 0, 35))
nvgFill(vg)
nvgRestore(vg)
```

### 2.2 稀有度视觉系统

颜色 + 边框厚度 + 角标 + 旋转弧光 + 闪光粒子，5 维度区分稀有度：

```lua
local RARITY = {
    common    = { color = {180, 180, 180}, border = 1.0 },
    uncommon  = { color = {80, 200, 80},   border = 1.5 },
    rare      = { color = {60, 120, 255},  border = 2.0 },
    epic      = { color = {180, 60, 255},  border = 2.5, sparkles = 3 },
    legendary = { color = {255, 180, 0},   border = 3.0, sparkles = 4 },
}
```

### 2.3 旋转边框高光弧线

4 段渐变弧线绕边框旋转，制造"稀有品发光"：

```lua
local rotAngle = math.fmod(globalTime * 1.6 + idx * 1.0, math.pi * 2)

for a = 0, 3 do
    local baseA = rotAngle + a * math.pi / 2
    local ax1 = cx + math.cos(baseA) * arcR
    local ay1 = cy + math.sin(baseA) * arcR
    local ax2 = cx + math.cos(baseA + arcLen) * arcR
    local ay2 = cy + math.sin(baseA + arcLen) * arcR

    nvgSave(vg)
    nvgIntersectScissor(vg, x - 1, y - 1, size + 2, size + 2)
    nvgBeginPath(vg)
    nvgRoundedRect(vg, x - 0.5, y - 0.5, size + 1, size + 1, cr + 0.5)
    nvgStrokeWidth(vg, 2.5)
    nvgStrokePaint(vg, nvgLinearGradient(vg, ax1, ay1, ax2, ay2,
        nvgRGBA(255, 255, 255, 0),
        nvgRGBA(rarCol[1], rarCol[2], rarCol[3], 120)))
    nvgStroke(vg)
    nvgRestore(vg)
end
```

### 2.4 闪光粒子（上升 + 十字闪烁）

```lua
for sp = 1, sparkCount do
    local seed = idx * 7 + sp * 13
    local spPhase = math.fmod(globalTime * speed + seed * 0.37, 3.0)

    if spPhase < 1.5 then
        local t = spPhase / 1.5
        local fade = math.sin(t * math.pi)  -- 淡入淡出
        local spY = y + size * (0.85 - t * 0.7)  -- 底部上升
        local spX = x + size * (0.2 + (seed % 7) * 0.1)

        -- 圆点
        nvgBeginPath(vg)
        nvgCircle(vg, spX, spY, 1.2 + 0.6 * fade)
        nvgFillColor(vg, nvgRGBA(col[1], col[2], col[3],
            math.floor(200 * fade)))
        nvgFill(vg)

        -- 十字闪光（仅高亮阶段）
        if fade > 0.5 then
            local r = 1.2 + 0.6 * fade
            nvgBeginPath(vg)
            nvgMoveTo(vg, spX - r*1.5, spY)
            nvgLineTo(vg, spX + r*1.5, spY)
            nvgMoveTo(vg, spX, spY - r*1.5)
            nvgLineTo(vg, spX, spY + r*1.5)
            nvgStrokeWidth(vg, 0.5)
            nvgStrokeColor(vg, nvgRGBA(255, 255, 255,
                math.floor(160 * fade)))
            nvgStroke(vg)
        end
    end
end
```

### 2.5 羊皮纸质感

暖色底 + 随机噪点 + 暗角 + 纹理线：

```lua
-- 底色
nvgFillColor(vg, nvgRGBA(245, 235, 220, 255))

-- 噪点（小随机圆点）
for i = 1, 80 do
    local nx = x + math.random() * w
    local ny = y + math.random() * h
    nvgCircle(vg, nx, ny, 0.5 + math.random() * 0.5)
    nvgFillColor(vg, nvgRGBA(180, 160, 130, 15 + math.random(10)))
end
```

### 2.6 钻石空槽占位符

比十字标记更精致：

```lua
local ds = slotSize * 0.16
nvgBeginPath(vg)
nvgMoveTo(vg, cx, cy - ds)
nvgLineTo(vg, cx + ds, cy)
nvgLineTo(vg, cx, cy + ds)
nvgLineTo(vg, cx - ds, cy)
nvgClosePath(vg)
nvgStrokeWidth(vg, 0.8)
nvgStrokeColor(vg, nvgRGBA(255, 255, 255, 20))
nvgStroke(vg)
```

---

## 三、极简几何风（18 层管线）

适用：Beat Saber、Monument Valley、Geometry Dash 类游戏

### 3.1 Combo 阶梯色系

5 级颜色即时传达连击等级：

```lua
local COMBO_TIERS = {
    { threshold = 100, color = {255, 215, 0},   label = "LEGENDARY" },
    { threshold = 50,  color = {255, 0, 200},    label = "EPIC" },
    { threshold = 20,  color = {0, 255, 100},    label = "GREAT" },
    { threshold = 5,   color = {0, 220, 255},    label = "GOOD" },
    { threshold = 0,   color = {255, 255, 255},  label = "" },
}

local function getComboTier(combo)
    for _, tier in ipairs(COMBO_TIERS) do
        if combo >= tier.threshold then return tier end
    end
    return COMBO_TIERS[#COMBO_TIERS]
end
```

### 3.2 双层辉光（扩散 + 亮核）

单层辉光平淡，双层制造"发光体"质感：

```lua
-- 外层：大范围低透明度扩散
local outerR = 65 + pulse * 25
nvgBeginPath(vg)
nvgCircle(vg, cx, cy, outerR)
nvgFillPaint(vg, nvgRadialGradient(vg, cx, cy, 0, outerR,
    nvgRGBA(r, g, b, 30), nvgRGBA(r, g, b, 0)))
nvgFill(vg)

-- 内层：小范围高亮白芯
local innerR = 25 + pulse * 10
nvgBeginPath(vg)
nvgCircle(vg, cx, cy, innerR)
nvgFillPaint(vg, nvgRadialGradient(vg, cx, cy, 0, innerR,
    nvgRGBA(255, 255, 255, 50), nvgRGBA(r, g, b, 0)))
nvgFill(vg)
```

### 3.3 PERFECT 十字闪

+线和×线双层叠加扩展：

```lua
local life = 0.25  -- 秒
local t = elapsed / life
local len = 15 + t * 35  -- 从 15px 扩展到 50px
local alpha = math.floor(255 * (1 - t))

-- + 线（白色）
nvgBeginPath(vg)
nvgMoveTo(vg, cx - len, cy); nvgLineTo(vg, cx + len, cy)
nvgMoveTo(vg, cx, cy - len); nvgLineTo(vg, cx, cy + len)
nvgStrokeColor(vg, nvgRGBA(255, 255, 255, alpha))
nvgStrokeWidth(vg, 2.0)
nvgStroke(vg)

-- × 线（轨道色，旋转 45°）
nvgBeginPath(vg)
nvgMoveTo(vg, cx - len*0.7, cy - len*0.7)
nvgLineTo(vg, cx + len*0.7, cy + len*0.7)
nvgMoveTo(vg, cx + len*0.7, cy - len*0.7)
nvgLineTo(vg, cx - len*0.7, cy + len*0.7)
nvgStrokeColor(vg, nvgRGBA(laneR, laneG, laneB, math.floor(alpha * 0.7)))
nvgStroke(vg)
```

### 3.4 EQ 频谱 + 倒影

柱状频谱 + 基线下方镜像渐变倒影：

```lua
-- 主频谱柱
for i = 1, barCount do
    local barH = heights[i]
    nvgBeginPath(vg)
    nvgRect(vg, barX, baseY - barH, barW, barH)
    nvgFillPaint(vg, nvgLinearGradient(vg,
        barX, baseY, barX, baseY - barH,
        nvgRGBA(r, g, b, 200),
        nvgRGBA(r, g, b, 100)))
    nvgFill(vg)

    -- 倒影（基线下方 45% 高度，渐变透明）
    local refH = barH * 0.45
    nvgBeginPath(vg)
    nvgRect(vg, barX, baseY, barW, refH)
    nvgFillPaint(vg, nvgLinearGradient(vg,
        barX, baseY, barX, baseY + refH,
        nvgRGBA(r, g, b, 50),
        nvgRGBA(r, g, b, 0)))
    nvgFill(vg)
end
```

### 3.5 CRT 扫描线

极低存在感但增加"屏幕活感"：

```lua
local scanPos = math.fmod(globalTime * 0.08, 1.0)
local scanY = scanPos * (screenH + 80) - 40
local scanH = 60

-- 上半：透明→alpha=3
nvgBeginPath(vg)
nvgRect(vg, 0, scanY, screenW, scanH / 2)
nvgFillPaint(vg, nvgLinearGradient(vg,
    0, scanY, 0, scanY + scanH / 2,
    nvgRGBA(200, 220, 255, 0),
    nvgRGBA(200, 220, 255, 3)))
nvgFill(vg)

-- 下半：alpha=3→透明（对称）
nvgBeginPath(vg)
nvgRect(vg, 0, scanY + scanH / 2, screenW, scanH / 2)
nvgFillPaint(vg, nvgLinearGradient(vg,
    0, scanY + scanH / 2, 0, scanY + scanH,
    nvgRGBA(200, 220, 255, 3),
    nvgRGBA(200, 220, 255, 0)))
nvgFill(vg)
```

### 3.6 渐变淡出边缘（替代硬截断 stroke）

3 段式 fill 渐变替代硬截断线条：

```lua
local fadeLen = 40

-- 左段：alpha 0→35
nvgBeginPath(vg)
nvgRect(vg, x, y, fadeLen, lineH)
nvgFillPaint(vg, nvgLinearGradient(vg,
    x, y, x + fadeLen, y,
    nvgRGBA(r, g, b, 0),
    nvgRGBA(r, g, b, 35)))
nvgFill(vg)

-- 中段：alpha 35 实体
nvgBeginPath(vg)
nvgRect(vg, x + fadeLen, y, middleW, lineH)
nvgFillColor(vg, nvgRGBA(r, g, b, 35))
nvgFill(vg)

-- 右段：alpha 35→0
nvgBeginPath(vg)
nvgRect(vg, x + fadeLen + middleW, y, fadeLen, lineH)
nvgFillPaint(vg, nvgLinearGradient(vg,
    x + fadeLen + middleW, y, x + fadeLen + middleW + fadeLen, y,
    nvgRGBA(r, g, b, 35),
    nvgRGBA(r, g, b, 0)))
nvgFill(vg)
```

### 3.7 BPM 同步脉动

任何元素都可以与 BPM 同步呼吸：

```lua
local BPM = 128
local beatPhase = math.fmod(globalTime * BPM / 60, 1.0)
local pulse = 1.0 + 0.08 * math.exp(-beatPhase * 4)
-- exp 衰减：拍点瞬间放大，快速回落
-- 用于缩放文字/图标/光晕半径
```

### 3.8 MISS 水平震动

高频衰减抖动，0.3 秒归零：

```lua
local elapsed = globalTime - missTime
if elapsed < 0.3 then
    local shakeX = math.sin(elapsed * 60) * 4 * (1 - elapsed / 0.3)
    -- 60 rad/s ≈ 10Hz 抖动，振幅 4px，线性衰减
end
```
