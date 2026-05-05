# NanoVG 绘制技法 — UI 组件渲染管线

> 深色科技风 UI 组件的多层渲染技法。覆盖按钮、卡片、输入框三大基础组件。
> 所有代码片段均为 NanoVG C API（Lua 绑定语法）。

---

## 一、圆角按钮（9 层管线）

### 1.1 渲染层序

```
从底到顶：
1. Colored Glow      — 彩色外发光（Hover 时显现 + 呼吸脉动）
2. Colored Shadow     — 彩色投影（空间运动联动）
3. Gradient Fill      — 渐变背景（顶亮底深）
4. Glass Highlight    — 双层玻璃高光
5. Inner Shadow       — 底部内阴影 + 反射亮线
6. Mid-Sheen          — 中段微光泽条
7. Gradient Border    — 渐变边框（顶亮底暗）
8. Text Shadow        — 文字阴影
9. Text               — 文字主体
```

### 1.2 彩色投影（替代黑色投影）

彩色投影品质感远超黑色投影。阴影颜色取按钮深色调：

```lua
local sc = scheme.shadow  -- 如 primary: {40, 90, 210}
local shadowOffset = 3 + hoverT * 3
local shadowFeather = 12 + hoverT * 6
local shadowAlpha = 140

local shadowPaint = nvgBoxGradient(ctx,
    x + 1, y + shadowOffset, w - 2, h,
    cr + 2, shadowFeather,
    nvgRGBA(sc[1], sc[2], sc[3], shadowAlpha),
    nvgRGBA(sc[1], sc[2], sc[3], 0))

nvgBeginPath(ctx)
nvgRect(ctx, x - 25, y - 8, w + 50, h + 40)  -- 大包围盒
nvgRoundedRect(ctx, x, y, w, h, cr)
nvgPathWinding(ctx, NVG_HOLE)                  -- 挖去按钮本体
nvgFillPaint(ctx, shadowPaint)
nvgFill(ctx)
```

### 1.3 呼吸外发光（Hover 态）

Hover 时显现的彩色外发光 + 呼吸脉动，增加活力感：

```lua
local breathe = 1.0 + math.sin(time * 2.5) * 0.12 * hoverT
local glowAlpha = math.floor(95 * hoverT * breathe)
local glowPaint = nvgBoxGradient(ctx,
    x - 2, y, w + 4, h + 2,
    cr + 4, 28 + hoverT * 18,
    nvgRGBA(sc[1], sc[2], sc[3], glowAlpha),
    nvgRGBA(sc[1], sc[2], sc[3], 0))
```

### 1.4 双层玻璃高光

单层高光 = 塑料感。双层高光 = 玻璃质感：

```lua
-- 层1: 宽范围柔光（覆盖上方 55%，alpha 105）
nvgSave(ctx)
nvgIntersectScissor(ctx, x, y, w, h * 0.55)
local glassPaint = nvgLinearGradient(ctx, x, y, x, y + h * 0.55,
    nvgRGBA(255, 255, 255, 105), nvgRGBA(255, 255, 255, 0))
nvgBeginPath(ctx)
nvgRoundedRect(ctx, x, y, w, h, cr)
nvgFillPaint(ctx, glassPaint)
nvgFill(ctx)
nvgRestore(ctx)

-- 层2: 顶部锐光（覆盖上方 25%，alpha 50）
nvgSave(ctx)
nvgIntersectScissor(ctx, x, y, w, h * 0.25)
local sharpPaint = nvgLinearGradient(ctx, x, y, x, y + h * 0.25,
    nvgRGBA(255, 255, 255, 50), nvgRGBA(255, 255, 255, 0))
nvgBeginPath(ctx)
nvgRoundedRect(ctx, x, y, w, h, cr)
nvgFillPaint(ctx, sharpPaint)
nvgFill(ctx)
nvgRestore(ctx)

-- 顶部 1px 边缘高亮线
nvgBeginPath(ctx)
nvgMoveTo(ctx, x + cr, y + 0.5)
nvgLineTo(ctx, x + w - cr, y + 0.5)
nvgStrokeColor(ctx, nvgRGBA(255, 255, 255, 120))
nvgStrokeWidth(ctx, 1.0)
nvgStroke(ctx)
```

### 1.5 Hover 上浮 + Active 下压

状态区分的关键 = 位置偏移 + 阴影联动（不仅仅是颜色变化）：

```lua
-- 位移
local floatY = -2.5 * hoverT + 1.5 * activeT
y = y + floatY

-- 阴影联动
local shadowOff = 4 + hoverT * 4 - activeT * 4    -- Hover 下移，Active 收回
local shadowFea = 14 + hoverT * 8 - activeT * 4    -- Hover 扩散，Active 收缩
local sa = shadowAlpha * (1 + hoverT * 0.15 - activeT * 0.6)
```

### 1.6 渐变边框

比纯色边框更精致。顶部亮（白色高光），底部暗（阴影边）：

```lua
local borderPaint = nvgLinearGradient(ctx,
    x, y, x, y + h,
    nvgRGBA(255, 255, 255, 50),
    nvgRGBA(0, 0, 0, 20))
nvgBeginPath(ctx)
nvgRoundedRect(ctx, x + 0.5, y + 0.5, w - 1, h - 1, cr - 0.5)  -- 内缩 0.5px
nvgStrokePaint(ctx, borderPaint)
nvgStrokeWidth(ctx, 1.0)
nvgStroke(ctx)
```

### 1.7 分隔线（中间亮、两端淡出）

必须拆成左右两段分别绘制，否则渐变方向错误：

```lua
-- 左半：透明 → 亮
nvgBeginPath(ctx)
nvgRect(ctx, centerX - halfW, y, halfW, 1)
nvgFillPaint(ctx, nvgLinearGradient(ctx,
    centerX - halfW, y, centerX, y,
    nvgRGBA(80, 90, 130, 0), nvgRGBA(80, 90, 130, 150)))
nvgFill(ctx)

-- 右半：亮 → 透明
nvgBeginPath(ctx)
nvgRect(ctx, centerX, y, halfW, 1)
nvgFillPaint(ctx, nvgLinearGradient(ctx,
    centerX, y, centerX + halfW, y,
    nvgRGBA(80, 90, 130, 150), nvgRGBA(80, 90, 130, 0)))
nvgFill(ctx)
```

---

## 二、卡片组件（6 层管线 + 3 级阴影）

### 2.1 渲染层序

```
从底到顶：
1. Glow        — 径向光晕背景（区域分组）
2. Shadow      — 外阴影（3 级参数化）
3. Background  — 背景填充（3 级亮度梯度）
4. InnerGlow   — 内部光效（内凹/光泽面/微光粒子）
5. Edge        — 边缘高光（顶+左+右三边）
6. Border      — 边框（3 级 alpha 递减）
```

### 2.2 三级阴影参数配置

五维度同时拉开差异（单一维度不够）：

```lua
local SHADOW_LEVELS = {
    flat = {
        offset = 0, feather = 0, alpha = 0,
        borderAlpha = 35,           -- 最强边框
        bgBrightnessBoost = -8,     -- 暗底色（嵌入感）
        innerShadow = true,         -- 四边内凹
    },
    raised = {
        offset = 10, feather = 28, alpha = 140,
        borderAlpha = 18,
        bgBrightnessBoost = 3,
    },
    floating = {
        offset = 30, feather = 70, alpha = 210,
        borderAlpha = 10,           -- 最弱边框
        bgBrightnessBoost = 16,     -- 高亮表面
        glassReflection = true,     -- 倾斜反射带
        coloredShadow = true,       -- 彩色阴影
    },
}
```

### 2.3 四边内阴影（Flat 嵌入感）

```lua
-- 强度比例：Top 100% > Left 55% > Right 40% > Bottom 30%
local isAlpha = 65

-- Top（最强，模拟顶部光照被遮挡）
nvgSave(ctx)
nvgIntersectScissor(ctx, x, y, w, 26)
nvgBeginPath(ctx)
nvgRoundedRect(ctx, x, y, w, h, cr)
nvgFillPaint(ctx, nvgLinearGradient(ctx, x, y, x, y + 26,
    nvgRGBA(0, 0, 0, isAlpha), nvgRGBA(0, 0, 0, 0)))
nvgFill(ctx)
nvgRestore(ctx)

-- Left（55%）
nvgSave(ctx)
nvgIntersectScissor(ctx, x, y, 18, h)
nvgBeginPath(ctx)
nvgRoundedRect(ctx, x, y, w, h, cr)
nvgFillPaint(ctx, nvgLinearGradient(ctx, x, y, x + 18, y,
    nvgRGBA(0, 0, 0, isAlpha * 0.55), nvgRGBA(0, 0, 0, 0)))
nvgFill(ctx)
nvgRestore(ctx)

-- Right（40%）、Bottom（30%）同理
-- Bottom 额外添加 1px 亮线反射
nvgBeginPath(ctx)
nvgMoveTo(ctx, x + cr, y + h - 0.5)
nvgLineTo(ctx, x + w - cr, y + h - 0.5)
nvgStrokeColor(ctx, nvgRGBA(255, 255, 255, 12))
nvgStrokeWidth(ctx, 1.0)
nvgStroke(ctx)
```

### 2.4 径向光晕背景（替代矩形面板）

椭圆光晕比矩形面板更自然，不像"多了一个 UI 元素"：

```lua
local cx, cy = region.x + region.w * 0.5, region.y + region.h * 0.5
local rx, ry = region.w * 0.65, region.h * 0.85
local radius = math.max(rx, ry)

nvgSave(ctx)
nvgTranslate(ctx, cx, cy)
nvgScale(ctx, rx / radius, ry / radius)  -- 圆→椭圆变形
nvgBeginPath(ctx)
nvgCircle(ctx, 0, 0, radius)
nvgFillPaint(ctx, nvgRadialGradient(ctx, 0, 0,
    radius * 0.1, radius,
    nvgRGBA(28, 34, 58, intensity),
    nvgRGBA(28, 34, 58, 0)))
nvgFill(ctx)
nvgRestore(ctx)
```

### 2.5 倾斜反射带（Floating 玻璃感）

斜向平行四边形反射条纹：

```lua
local refW = 42
local refAlpha = 26 + math.floor(hoverT * 14)
local skew = h * 0.25

nvgBeginPath(ctx)
nvgMoveTo(ctx, startX + skew, y)
nvgLineTo(ctx, startX + refW + skew, y)
nvgLineTo(ctx, startX + refW, y + h)
nvgLineTo(ctx, startX, y + h)
nvgClosePath(ctx)
nvgFillPaint(ctx, nvgLinearGradient(ctx,
    startX, y, startX + refW, y,
    nvgRGBA(255, 255, 255, 0),
    nvgRGBA(255, 255, 255, refAlpha)))
nvgFill(ctx)
```

### 2.6 漫反射光池

Floating 卡片底部的彩色椭圆，模拟光照穿透后的漫反射散射：

```lua
local poolAlpha = 20 + math.floor(hoverT * 15)
local poolY = y + h + shadowOffset * 0.6

nvgBeginPath(ctx)
nvgEllipse(ctx, cx, poolY, w * 0.3, 18)
nvgFillPaint(ctx, nvgRadialGradient(ctx, cx, poolY,
    2, w * 0.24,
    nvgRGBA(accent[1], accent[2], accent[3], poolAlpha),
    nvgRGBA(accent[1], accent[2], accent[3], 0)))
nvgFill(ctx)
```

---

## 三、输入框（10 层管线）

### 3.1 渲染层序

```
从底到顶：
1.  DropShadow     — 外阴影（聚焦时加深）
2.  FocusGlow      — 聚焦呼吸光晕（双层 BoxGradient + Hole）
3.  Background     — 背景填充（3 种变体）
4.  InnerShadow    — 内阴影
5.  BottomBorder   — 下划线（聚焦时从中心展开）
6.  AccentBar      — Filled 变体顶部强调色条（3px）
7.  Icon           — 前缀/后缀图标
8.  Text+Cursor    — 文本 + 光标 + bloom 辉光
9.  Border         — 外边框（渐变 + 聚焦加粗 2.2px）
10. FloatingLabel  — 浮动标签动画
```

### 3.2 呼吸脉动聚焦光晕

双层 BoxGradient + 呼吸动画，商业级聚焦效果：

```lua
local pulse = 0.92 + 0.08 * math.sin(globalTime * 2.8)
local glowAlpha = math.floor(130 * focusT * pulse)
local glowFeather = 22 + focusT * 20

-- 层1: 主光晕环
local glowPaint = nvgBoxGradient(ctx,
    x - 3, y - 2, w + 6, h + 4,
    cr + 4, glowFeather,
    nvgRGBA(accent[1], accent[2], accent[3], glowAlpha),
    nvgRGBA(accent[1], accent[2], accent[3], 0))

nvgBeginPath(ctx)
nvgRect(ctx, x - 35, y - 30, w + 70, h + 60)  -- 大包围盒
nvgRoundedRect(ctx, x, y, w, h, cr)
nvgPathWinding(ctx, NVG_HOLE)
nvgFillPaint(ctx, glowPaint)
nvgFill(ctx)

-- 层2: 外 halo（更大范围，alpha 40）
local haloAlpha = math.floor(40 * focusT * pulse)
-- 更大 feather、更大包围盒...
```

### 3.3 Filled 变体 Material Design 风格

顶圆角 + 底直角 + accent 顶栏 = Material Design 输入框：

```lua
-- 顶圆角 + 底直角
nvgRoundedRectVarying(ctx, x, y, w, h, cr, cr, 0, 0)

-- 3px accent 顶栏（对称发光，两遍渐变叠加）
local barH = 3
local barAlpha = math.floor(lerp(100, 220, focusT))

-- 第一遍：左→右渐变
nvgBeginPath(ctx)
nvgRoundedRectVarying(ctx, x, y, w, barH, cr, cr, 0, 0)
nvgFillPaint(ctx, nvgLinearGradient(ctx,
    x + 8, y, x + w - 8, y,
    nvgRGBA(ac[1], ac[2], ac[3], barAlpha * 0.3),
    nvgRGBA(ac[1], ac[2], ac[3], barAlpha)))
nvgFill(ctx)

-- 第二遍：右→左渐变（叠加形成对称辉光）
nvgBeginPath(ctx)
nvgRoundedRectVarying(ctx, x, y, w, barH, cr, cr, 0, 0)
nvgFillPaint(ctx, nvgLinearGradient(ctx,
    x + w - 8, y, x + 8, y,
    nvgRGBA(ac[1], ac[2], ac[3], barAlpha * 0.3),
    nvgRGBA(ac[1], ac[2], ac[3], barAlpha)))
nvgFill(ctx)
```

### 3.4 光标 Bloom 辉光

光标不仅是一条线——加 bloom 辉光更精致：

```lua
-- bloom 辉光（16px 宽渐变）
local bloomA = math.floor(cursorAlpha * 0.35)
nvgBeginPath(ctx)
nvgRect(ctx, cursorX - 8, cursorTop - 4, 16, cursorH + 8)
nvgFillPaint(ctx, nvgLinearGradient(ctx,
    cursorX - 6, cursorTop, cursorX + 6, cursorTop,
    nvgRGBA(accent[1], accent[2], accent[3], bloomA),
    nvgRGBA(accent[1], accent[2], accent[3], 0)))
nvgFill(ctx)

-- 光标线（加粗 1.8px）
nvgBeginPath(ctx)
nvgRect(ctx, cursorX - 0.9, cursorTop, 1.8, cursorH)
nvgFillColor(ctx, nvgRGBA(accent[1], accent[2], accent[3],
    math.floor(cursorAlpha)))
nvgFill(ctx)
```

### 3.5 背景点阵纹理

页面级的点阵网格 + 径向衰减，增加结构感：

```lua
local dotSpacing = 32
local dotR = 0.6
local cx, cy = logicalW * 0.5, logicalH * 0.5
local maxDist = math.sqrt(cx * cx + cy * cy)

for dy = startY, endY, dotSpacing do
    for dx = startX, endX, dotSpacing do
        local dist = math.sqrt((dx-cx)^2 + (dy-cy)^2) / maxDist
        local dotAlpha = math.max(0, math.floor(24 * (1 - dist * 0.7)))
        if dotAlpha > 1 then
            nvgBeginPath(ctx)
            nvgCircle(ctx, dx, dy, dotR)
            nvgFillColor(ctx, nvgRGBA(60, 80, 140, dotAlpha))
            nvgFill(ctx)
        end
    end
end
```

### 3.6 Section 面板（构图层次）

极低 alpha 的圆角矩形将同类控件分组：

```lua
nvgBeginPath(ctx)
nvgRoundedRect(ctx, px, py, pw, ph, 14)
nvgFillColor(ctx, nvgRGBA(255, 255, 255, 7))    -- 极低填充
nvgFill(ctx)

nvgBeginPath(ctx)
nvgRoundedRect(ctx, px, py, pw, ph, 14)
nvgStrokeColor(ctx, nvgRGBA(255, 255, 255, 12)) -- 极低边框
nvgStrokeWidth(ctx, 0.5)
nvgStroke(ctx)
```

---

## 四、玻璃按钮（卡片内部使用）

双层渐变底座 + 上半内光晕：

```lua
-- 层1: 暗底座
nvgFillPaint(ctx, nvgLinearGradient(ctx, btnX, btnY, btnX, btnY + btnH,
    nvgRGBA(ac[1]*0.5, ac[2]*0.5, ac[3]*0.5, 200),
    nvgRGBA(ac[1]*0.3, ac[2]*0.3, ac[3]*0.3, 220)))

-- 层2: 主色渐变
nvgFillPaint(ctx, nvgLinearGradient(ctx, btnX, btnY, btnX, btnY + btnH,
    nvgRGBA(ac[1], ac[2], ac[3], 200),
    nvgRGBA(ac[1]*0.7, ac[2]*0.7, ac[3]*0.7, 220)))

-- 层3: 上半玻璃内光晕
nvgBeginPath(ctx)
nvgRoundedRect(ctx, btnX, btnY, btnW, btnH * 0.5, btnCR)
nvgFillPaint(ctx, nvgLinearGradient(ctx, btnX, btnY, btnX, btnY + btnH * 0.5,
    nvgRGBA(255, 255, 255, 14), nvgRGBA(255, 255, 255, 0)))
nvgFill(ctx)
```

---

## 五、卡片质感增强

### 扫描线纹理

```lua
for sy = 0, h, 4 do  -- 间距 4px（太小则不可见）
    nvgBeginPath(ctx)
    nvgRect(ctx, x, y + sy, w, 1)
    nvgFillColor(ctx, nvgRGBA(255, 255, 255, 3))  -- alpha ≥ 3
    nvgFill(ctx)
end
```

### 表面光泽层（Floating 抛光感）

```lua
local sheenH = h * 0.45
local sheenAlpha = 18 + math.floor(hoverT * 8)
nvgBeginPath(ctx)
nvgRoundedRect(ctx, x, y, w, sheenH, cr)
nvgFillPaint(ctx, nvgLinearGradient(ctx, x, y, x, y + sheenH,
    nvgRGBA(255, 255, 255, sheenAlpha),
    nvgRGBA(255, 255, 255, 0)))
nvgFill(ctx)
```
