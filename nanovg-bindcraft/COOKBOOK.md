# NanoVG BindCraft — COOKBOOK 技法速查

> **一站式技法浓缩文件**，面向 AI Agent 在其他项目中复用 NanoVG 绘图能力。
> 所有技法均经过 8 维度评分验证（>= 4.50/5），配有关键参数和代码片段。
> 完整代码见 `lessons/` 目录，参数推导过程见 `docs/bindcraft.md`。

---

## 目录

1. [基础工具函数](#1-基础工具函数)
2. [光影系统](#2-光影系统)
3. [材质与纹理](#3-材质与纹理)
4. [文字效果](#4-文字效果)
5. [动画模式](#5-动画模式)
6. [UI 组件渲染管线](#6-ui-组件渲染管线)
7. [图标绘制](#7-图标绘制)
8. [水墨技法](#8-水墨技法)
9. [赛博朋克/霓虹](#9-赛博朋克霓虹)
10. [角色与场景](#10-角色与场景)
11. [参数阈值速查](#11-参数阈值速查)
12. [踩坑速查](#12-踩坑速查)

---

## 1. 基础工具函数

### 1.1 hash() — 确定性伪随机

**问题**: `math.random` 每帧结果不同，纹理会闪烁。
**方案**: 整数位运算散列，输入相同则输出相同，帧间一致。

```lua
local function hash(x)
    local h = x * 374761393
    h = ((h >> 16) ~ h) * 668265263
    h = ((h >> 16) ~ h)
    return (h % 1000) / 1000  -- 返回 [0, 1)
end
-- 用法: hash(i * 37) → 第i个元素的确定性随机值
-- 变化: hash(i * 37 + 3) 换种子得到不同序列
```

**来源**: L4-01, L4-02, LG1-02, LG1-05 等 6 门课反复使用
**用途**: 皮革褶皱位置、木纹节疤分布、划痕偏移、水墨花瓣角度抖动

---

## 2. 光影系统

### 2.1 彩色投影（替代黑色阴影）

**规则**: 彩色投影 >> 黑色投影，品质感差距巨大。

```lua
-- 按钮颜色 (r,g,b) 的彩色阴影
nvgBeginPath(vg)
nvgRoundedRect(vg, x, y + 4, w, h, cr)
nvgFillPaint(vg, nvgBoxGradient(vg, x, y + 4, w, h, cr, 12,
    nvgRGBA(r * 0.4, g * 0.4, b * 0.4, 120),  -- 色调保留
    nvgRGBA(0, 0, 0, 0)))
nvgFill(vg)
```

**来源**: L1-01 R3 引入，后续所有课程沿用
**关键参数**: shadow alpha >= 120, feather >= 10, 色调 = 主色 * 0.3~0.5

### 2.2 双层辉光（扩散+亮核）

**问题**: 单层辉光看起来平淡。
**方案**: 外层大范围低 alpha 扩散 + 内层小范围高亮白芯。

```lua
local pulse = 0.5 + 0.5 * math.sin(t * 2.0)

-- 外层：大范围扩散
local outerR = 65 + pulse * 25
nvgBeginPath(vg)
nvgCircle(vg, cx, cy, outerR)
nvgFillPaint(vg, nvgRadialGradient(vg, cx, cy, 0, outerR,
    nvgRGBA(r, g, b, 30), nvgRGBA(r, g, b, 0)))
nvgFill(vg)

-- 内层：小范围白芯
local innerR = 25 + pulse * 10
nvgBeginPath(vg)
nvgCircle(vg, cx, cy, innerR)
nvgFillPaint(vg, nvgRadialGradient(vg, cx, cy, 0, innerR,
    nvgRGBA(255, 255, 255, 50), nvgRGBA(r, g, b, 0)))
nvgFill(vg)
```

**来源**: L3-03, L4-02, LG1-04
**变体**: 三层辉光在外层外再加环境光层(r*5, alpha=12)，四层辉光见 LG1-04

### 2.3 四边内阴影（嵌入感）

```lua
-- 四边独立渐变，强度比例 顶:左:右:底 = 100:55:40:30
nvgSave(vg)
nvgIntersectScissor(vg, x, y, w, 8)  -- 顶部8px
nvgBeginPath(vg)
nvgRect(vg, x, y, w, 8)
nvgFillPaint(vg, nvgLinearGradient(vg, x, y, x, y + 8,
    nvgRGBA(0, 0, 0, 100), nvgRGBA(0, 0, 0, 0)))
nvgFill(vg)
nvgRestore(vg)
-- 类推左(alpha=55)、右(alpha=40)、底(alpha=30)
```

**来源**: L2-01 R5 引入四边内凹后 +0.24 跃升
**关键**: 不对称强度模拟定向光源

### 2.4 压边暗影（框嵌入面板）

极窄(5px)高对比渐变，模拟木框嵌入皮革的立体感：

```lua
nvgSave(vg)
nvgIntersectScissor(vg, x, y, w, 5)
nvgBeginPath(vg)
nvgRoundedRect(vg, x, y, w, h, cr)
nvgFillPaint(vg, nvgLinearGradient(vg, x, y, x, y + 5,
    nvgRGBA(0, 0, 0, 130), nvgRGBA(0, 0, 0, 0)))
nvgFill(vg)
nvgRestore(vg)
-- 顶(alpha=130) > 左(85) > 右(70) > 底(65)
```

**来源**: L4-01

### 2.5 暗角效果（聚焦视觉中心）

四边 LinearGradient 向内衰减：

```lua
-- 顶部暗角
nvgBeginPath(vg)
nvgRect(vg, 0, 0, W, H * 0.12)
nvgFillPaint(vg, nvgLinearGradient(vg, 0, 0, 0, H * 0.12,
    nvgRGBA(0, 0, 0, 65), nvgRGBA(0, 0, 0, 0)))
nvgFill(vg)
-- 类推其他三边
```

**关键参数**: alpha >= 65, 带宽 >= 12% 才能感知
**变体**: L5-01 使用色彩暗角（左蓝、右紫、上深蓝、下暗青）

### 2.6 漫反射光池

面板下方的椭圆散射光投影，增加光影深度：

```lua
nvgBeginPath(vg)
nvgEllipse(vg, panelCX, panelBottom + 10, panelW * 0.4, 20)
nvgFillPaint(vg, nvgRadialGradient(vg, panelCX, panelBottom + 10,
    5, panelW * 0.4,
    nvgRGBA(r, g, b, 25), nvgRGBA(r, g, b, 0)))
nvgFill(vg)
```

**来源**: L2-01, L5-01

---

## 3. 材质与纹理

### 3.1 皮革质感（四要素）

| 要素 | 实现方式 | 关键参数 |
|------|---------|---------|
| 颗粒噪点 | hash()分布小圆点 | 密度 >= bw*bh/60 |
| sin波纹起伏 | 双频sin叠加水平条带 | alpha 5~10, 极低存在感 |
| 褶皱暗纹 | 不规则水平线 | hash()控制位置 |
| 缝线 | 虚线描边+孔洞暗点 | strokeWidth >= 1.5, alpha >= 120 |

```lua
-- 颗粒噪点
for i = 1, math.floor(bw * bh / 60) do
    local gx = x + hash(i * 17) * bw
    local gy = y + hash(i * 31) * bh
    local ga = 18 + hash(i * 43) * 22
    nvgBeginPath(vg)
    nvgCircle(vg, gx, gy, 0.4 + hash(i * 59) * 0.3)
    nvgFillColor(vg, nvgRGBA(0, 0, 0, ga))
    nvgFill(vg)
end

-- sin波纹起伏（双频叠加）
for wy = 0, math.floor(h / 12) do
    local wy0 = y + wy * 12 + hash(wy * 23 + 7) * 6
    nvgBeginPath(vg)
    nvgMoveTo(vg, x, wy0)
    for wx = 0, w, 20 do
        local wv = math.sin(wx * 0.04 + wy * 1.7) * 1.5
                 + math.sin(wx * 0.09 + wy * 3.2) * 0.8
        nvgLineTo(vg, x + wx, wy0 + wv)
    end
    -- 闭合为条带, alpha 仅 5~10
    nvgFillColor(vg, nvgRGBA(0, 0, 0, 5 + math.floor(hash(wy * 41) * 5)))
    nvgFill(vg)
end
```

**来源**: L4-01

### 3.2 木纹质感（三要素）

| 要素 | 实现方式 |
|------|---------|
| 垂直条纹 | sin亮暗交替 |
| 水平年轮弧线 | 双频sin曲线 |
| 节疤 | RadialGradient暗斑 + 椭圆环线 + 高光环 |

```lua
-- 节疤三层渲染
-- 1. 暗斑：RadialGradient alpha 75->0
nvgBeginPath(vg)
nvgEllipse(vg, kx, ky, kr * 2.2, kr * 1.1)
nvgFillPaint(vg, nvgRadialGradient(vg, kx, ky, kr * 0.2, kr * 1.8,
    nvgRGBA(30, 16, 5, 75), nvgRGBA(30, 16, 5, 0)))
nvgFill(vg)
-- 2. 环线：椭圆Stroke alpha=40
nvgBeginPath(vg)
nvgEllipse(vg, kx, ky, kr * 1.5, kr * 0.8)
nvgStrokeWidth(vg, 0.6)
nvgStrokeColor(vg, nvgRGBA(45, 28, 10, 40))
nvgStroke(vg)
-- 3. 高光环：偏移向左上
nvgBeginPath(vg)
nvgEllipse(vg, kx - kr * 0.3, ky - kr * 0.2, kr * 0.8, kr * 0.4)
nvgStrokeColor(vg, nvgRGBA(200, 170, 110, 18))
nvgStroke(vg)
```

**来源**: L4-01

### 3.3 羊皮纸质感（三要素）

| 要素 | 关键参数 |
|------|---------|
| 纤维纹理线 | strokeWidth >= 1.0, alpha >= 45, 间距 2.8px |
| 老化狐斑 (foxing spots) | 双层椭圆: 外层RadialGradient(alpha 50->0) + 内层实心(alpha 65) |
| 边缘暗角 | BoxGradient vignette |

```lua
-- 纤维纹理线
nvgStrokeWidth(vg, 1.0)
for i = 1, math.floor(h / 3) do
    local fy = y + i * 2.8 + hash(i * 37 + 3) * 2.5
    local startX = x + hash(i * 53) * w * 0.08
    local endX = x + w * (0.35 + hash(i * 71) * 0.65)
    nvgBeginPath(vg)
    nvgMoveTo(vg, startX, fy)
    for dx = startX, endX, 6 do
        nvgLineTo(vg, dx, fy + (hash(math.floor(dx) * 11 + i) - 0.5) * 2.2)
    end
    nvgStrokeColor(vg, nvgRGBA(140, 118, 78, 45 + math.floor(hash(i * 91) * 25)))
    nvgStroke(vg)
end

-- 老化狐斑
for i = 1, 12 do
    local fx = x + w * 0.1 + hash(i * 401 + 7) * w * 0.8
    local fy = y + h * 0.1 + hash(i * 421 + 13) * h * 0.8
    local fr = 3 + hash(i * 443 + 19) * 8
    -- 外层模糊晕
    nvgBeginPath(vg)
    nvgEllipse(vg, fx, fy, fr * 2.0, fr * 1.4)
    nvgFillPaint(vg, nvgRadialGradient(vg, fx, fy, fr * 0.2, fr * 2.0,
        nvgRGBA(135, 95, 45, 50), nvgRGBA(135, 95, 45, 0)))
    nvgFill(vg)
    -- 内层实心暗核
    nvgBeginPath(vg)
    nvgEllipse(vg, fx, fy, fr * 0.7, fr * 0.5)
    nvgFillColor(vg, nvgRGBA(120, 80, 30, 65))
    nvgFill(vg)
end
```

**来源**: L4-02

### 3.4 金属质感（黄铜/钢铁）

```lua
-- 黄铜 LinearGradient
nvgFillPaint(vg, nvgLinearGradient(vg, x, y, x, y + h,
    nvgRGBA(185, 155, 85, 220),   -- 亮面
    nvgRGBA(140, 115, 55, 220)))  -- 暗面

-- 铆钉球体: RadialGradient 模拟球面高光
nvgBeginPath(vg)
nvgCircle(vg, cx, cy, r)
nvgFillPaint(vg, nvgRadialGradient(vg, cx - r * 0.3, cy - r * 0.3,
    r * 0.1, r,
    nvgRGBA(220, 195, 140, 255),  -- 高光
    nvgRGBA(100, 80, 45, 255)))   -- 暗部
nvgFill(vg)

-- 拉丝纹理: 等间距细线
for i = 0, w, 2 do
    nvgBeginPath(vg)
    nvgMoveTo(vg, x + i, y)
    nvgLineTo(vg, x + i, y + h)
    nvgStrokeWidth(vg, 0.3)
    nvgStrokeColor(vg, nvgRGBA(255, 255, 255, 10 + hash(i * 7) * 8))
    nvgStroke(vg)
end
```

**来源**: L4-01 (铆钉/护角), L4-03 (黄铜仪表盘)

### 3.5 玻璃质感（双层高光）

```lua
-- 上半部亮渐变
nvgBeginPath(vg)
nvgRoundedRect(vg, x, y, w, h * 0.5, cr)
nvgFillPaint(vg, nvgLinearGradient(vg, x, y, x, y + h * 0.5,
    nvgRGBA(255, 255, 255, 35),
    nvgRGBA(255, 255, 255, 8)))
nvgFill(vg)

-- 底部反射线（1px 高亮线）
nvgBeginPath(vg)
nvgMoveTo(vg, x + cr, y + h - 1)
nvgLineTo(vg, x + w - cr, y + h - 1)
nvgStrokeWidth(vg, 0.5)
nvgStrokeColor(vg, nvgRGBA(255, 255, 255, 20))
nvgStroke(vg)
```

**来源**: L1-01 双层高光 >> 单层高光（玻璃 vs 塑料）

---

## 4. 文字效果

### 4.1 糖果文字（多层描边渐变填充）

```lua
-- 层序: Shadow -> 16方向深色偏移 -> 8方向白色内层 -> 3段Scissor渐变填充
-- 1. Shadow
nvgFontBlur(vg, 4)
nvgFillColor(vg, nvgRGBA(0, 0, 0, 80))
nvgText(vg, tx + 2, ty + 3, title, nil)
nvgFontBlur(vg, 0)

-- 2. 16方向深色描边
for a = 0, 15 do
    local angle = a * math.pi / 8
    nvgFillColor(vg, nvgRGBA(darkR, darkG, darkB, 200))
    nvgText(vg, tx + math.cos(angle) * 2.5, ty + math.sin(angle) * 2.5, title, nil)
end

-- 3. 8方向白色内层
for a = 0, 7 do
    local angle = a * math.pi / 4
    nvgFillColor(vg, nvgRGBA(255, 255, 255, 220))
    nvgText(vg, tx + math.cos(angle) * 1.0, ty + math.sin(angle) * 1.0, title, nil)
end

-- 4. 3段Scissor渐变填充 (上1/3, 中1/3, 下1/3 不同颜色)
```

**来源**: L3-01

### 4.2 霓虹辉光文字

```lua
-- 3层文字: 外层扩散 -> 中层对角 -> 主体白混合
-- 外层 (nvgFontBlur 模糊)
nvgFontBlur(vg, 6)
nvgFillColor(vg, nvgRGBA(r, g, b, 12))
nvgText(vg, tx, ty, text, nil)

-- 中层
nvgFontBlur(vg, 3)
nvgFillColor(vg, nvgRGBA(r, g, b, 35))
nvgText(vg, tx + 1, ty + 1, text, nil)

-- 主体 (白色混合)
nvgFontBlur(vg, 0)
nvgFillColor(vg, nvgRGBA(
    math.min(255, r + 180),
    math.min(255, g + 180),
    math.min(255, b + 180), 245))
nvgText(vg, tx, ty, text, nil)
```

**来源**: L5-01

---

## 5. 动画模式

### 5.1 呼吸脉冲

```lua
local pulse = 0.92 + 0.08 * math.sin(t * 2.8)
-- 用于: alpha 缩放、尺寸缩放、辉光半径
-- 变体: 不同频率叠加 → 自然感
local pulse2 = 0.85 + 0.15 * math.sin(t * 1.5 + phase)
```

### 5.2 空间运动（Hover 上浮 / Active 下压）

```lua
-- Hover: 向上偏移 + 阴影扩大
local hoverY = isHover and -3 or 0
local shadowBlur = isHover and 16 or 10

-- Active: 向下偏移 + 阴影缩小
local activeY = isActive and 1 or 0
local activeShadow = isActive and 6 or 10

-- 位移+阴影联动 = 状态区分核心
```

**来源**: L1-01 R6 引入后 +0.25 跃升

### 5.3 旋转弧光（稀有度动效）

```lua
local rotAngle = math.fmod(t * 1.6 + i * 1.0, math.pi * 2)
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
        nvgRGBA(r, g, b, 120)))
    nvgStroke(vg)
    nvgRestore(vg)
end
```

**来源**: L3-02, L4-01

### 5.4 CRT 扫描线（微质感）

```lua
local scanPos = math.fmod(t * 0.08, 1.0)
local scanY = scanPos * (H + 80) - 40
local scanH = 60
nvgBeginPath(vg)
nvgRect(vg, 0, scanY, W, scanH / 2)
nvgFillPaint(vg, nvgLinearGradient(vg, 0, scanY, 0, scanY + scanH / 2,
    nvgRGBA(200, 220, 255, 0), nvgRGBA(200, 220, 255, 3)))
nvgFill(vg)
```

**来源**: L3-03
**关键**: alpha = 3，极低存在感但增加"屏幕活感"

### 5.5 故障效果（RGB偏移+噪点）

```lua
-- 周期脉冲触发 (每3~5秒一次，持续0.15秒)
local glitchCycle = math.fmod(t, 4.0)
local isGlitching = glitchCycle < 0.15

if isGlitching then
    -- RGB偏移条带 (3~5条水平条，红/蓝通道偏移)
    for i = 1, 4 do
        local gy = hash(math.floor(t * 10) * 7 + i) * H
        local gh = 2 + hash(i * 31) * 8
        local offset = (hash(i * 47) - 0.5) * 12
        -- 红色偏移
        nvgBeginPath(vg)
        nvgRect(vg, offset, gy, W, gh)
        nvgFillColor(vg, nvgRGBA(255, 0, 0, 25))
        nvgFill(vg)
        -- 蓝色反向偏移
        nvgBeginPath(vg)
        nvgRect(vg, -offset, gy + 1, W, gh)
        nvgFillColor(vg, nvgRGBA(0, 0, 255, 25))
        nvgFill(vg)
    end
end
```

**来源**: L5-01

### 5.6 闪光粒子（上升+十字闪烁）

```lua
for sp = 1, sparkCount do
    local seed = idx * 7 + sp * 13
    local spPhase = math.fmod(t * speed + seed * 0.37, 3.0)
    if spPhase < 1.5 then
        local prog = spPhase / 1.5
        local fade = math.sin(prog * math.pi)  -- 淡入淡出
        local spY = y + size * (0.85 - prog * 0.7)  -- 从底部上升
        nvgBeginPath(vg)
        nvgCircle(vg, spX, spY, 1.2 + 0.6 * fade)
        nvgFillColor(vg, nvgRGBA(r, g, b, math.floor(200 * fade)))
        nvgFill(vg)
        -- 高亮时叠加十字
        if fade > 0.5 then
            nvgBeginPath(vg)
            nvgMoveTo(vg, spX - 3, spY)
            nvgLineTo(vg, spX + 3, spY)
            nvgMoveTo(vg, spX, spY - 3)
            nvgLineTo(vg, spX, spY + 3)
            nvgStrokeWidth(vg, 0.5)
            nvgStrokeColor(vg, nvgRGBA(255, 255, 255, math.floor(150 * fade)))
            nvgStroke(vg)
        end
    end
end
```

**来源**: L3-02

### 5.7 MISS 震动

```lua
-- 高频衰减水平抖动
local shakeX = math.sin(t * 60) * 4 * (1 - t / 0.3)
-- t 从 0 到 0.3 秒, 频率=60Hz, 振幅 4px 衰减到 0
```

**来源**: L3-03

---

## 6. UI 组件渲染管线

### 6.1 按钮 9 层管线

```
1. Drop Shadow (彩色投影)
2. Background (渐变底色)
3. Inner Shadow (内阴影)
4. Gradient Highlight (上半部高光)
5. Border (渐变边框)
6. Shine Line (底部反射线)
7. Surface Gradient (表面微渐变)
8. Label (文字)
9. Hover/Active Overlay (交互态叠加)
```

**来源**: L1-01 (详见 `techniques/nanovg-技法-03-UI组件渲染管线.md`)

### 6.2 卡片 6 层管线

```
1. Drop Shadow (三级: Flat/Raised/Floating)
2. Background (亮度梯度)
3. Inner Shadow (四边内凹)
4. Content (Sparkline/Badge/文字)
5. Border (渐变边框)
6. Surface Effect (光泽面/反射带)
```

**来源**: L2-01

### 6.3 输入框 10 层管线

```
1. Drop Shadow
2. Glow (呼吸光晕, focus时)
3. Background
4. Inner Shadow
5. Bottom Border / Accent Bar
6. Icon
7. Text + Placeholder
8. Cursor + Bloom
9. Border
10. Floating Label + Status Icon
```

**来源**: L2-02

### 6.4 稀有度渐进体系（5级）

| 等级 | 边框 | 独有效果 |
|------|------|---------|
| Common | 0.7px 默认 | 无 |
| Uncommon | 1.2px 绿色 | 四角 RadialGradient 辉光 |
| Rare | 1.5px 蓝色 | 顶+底双向反射条 |
| Epic | 1.8px 紫色 | 旋转弧光(两段对角) |
| Legendary | 2.2px 金色 | 外辉光 + 内光晕 + 角星 + 脉冲 |

**来源**: L4-01

### 6.5 Combo 阶梯色系（5级反馈）

```lua
local COMBO_TIERS = {
    { threshold = 100, color = {255, 215, 0},   label = "LEGENDARY" },
    { threshold = 50,  color = {255, 0, 200},    label = "EPIC" },
    { threshold = 20,  color = {0, 255, 100},    label = "GREAT" },
    { threshold = 5,   color = {0, 220, 255},    label = "GOOD" },
    { threshold = 0,   color = {255, 255, 255},  label = "" },
}
```

**来源**: L3-03

---

## 7. 图标绘制

### 7.1 扁平图标三要素

| 要素 | 实现 |
|------|------|
| 长阴影 45° | 从图标轮廓向右下延伸的梯形，alpha渐变 |
| 双色 bevel | 上半部亮色+下半部暗色分割 |
| 内阴影+specular | BoxGradient 内阴影 + 小椭圆高光点 |

**来源**: LG1-01

### 7.2 像素图标模式

```lua
-- 网格对齐渲染器
local function drawPixelGrid(vg, data, x, y, ps, palette)
    for row = 1, #data do
        for col = 1, #data[row] do
            local colorIdx = data[row][col]
            if colorIdx > 0 then
                local c = palette[colorIdx]
                nvgBeginPath(vg)
                nvgRect(vg, x + (col - 1) * ps, y + (row - 1) * ps, ps, ps)
                nvgFillColor(vg, nvgRGBA(c[1], c[2], c[3], c[4] or 255))
                nvgFill(vg)
            end
        end
    end
end

-- 量化浮动 (整数像素倍数 + 投影固定 = 悬浮立体感)
local function getIdleFloat(t, ps, freq, amp)
    local raw = math.sin(t * freq) * amp
    return math.floor(raw / ps + 0.5) * ps  -- 量化到像素网格
end
```

**关键**: 4-8色限制、亚像素禁止、帧式动画 `math.floor(t * freq) % n`
**来源**: LG1-03

### 7.3 霓虹图标辉光体系

```lua
-- drawGlow: 4层径向渐变
-- 环境光(5x, alpha=12) -> 外晕(3x, alpha=30) -> 中层(1.8x, alpha=50) -> 白芯(0.9x, alpha=80)
local function drawGlow(vg, cx, cy, r, R, G, B)
    local layers = {
        { radius = r * 5.0, alpha = 12 },
        { radius = r * 3.0, alpha = 30 },
        { radius = r * 1.8, alpha = 50 },
        { radius = r * 0.9, alpha = 80, white = true },
    }
    for _, l in ipairs(layers) do
        nvgBeginPath(vg)
        nvgCircle(vg, cx, cy, l.radius)
        local cr, cg, cb = R, G, B
        if l.white then cr, cg, cb = 255, 255, 255 end
        nvgFillPaint(vg, nvgRadialGradient(vg, cx, cy, 0, l.radius,
            nvgRGBA(cr, cg, cb, l.alpha), nvgRGBA(cr, cg, cb, 0)))
        nvgFill(vg)
    end
end

-- drawLineGlow: 5遍描边
-- 6x/alpha=8 -> 3.5x/alpha=15 -> 2x/alpha=25 -> 1x/alpha=主色 -> 0.35x/alpha=白芯
```

**来源**: LG1-04
**补充**: 反射光池(3层椭圆模拟地面反射), 颜色渗透(低alpha大圆跨卡片)

---

## 8. 水墨技法

### 8.1 墨色五色系统

```lua
local INK = {
    jiao = { 30, 30, 30, 255 },    -- 焦墨：最深最浓
    nong = { 35, 35, 35, 235 },    -- 浓墨：主体用墨
    zhong = { 45, 45, 45, 210 },   -- 重墨：中间层次
    dan = { 60, 60, 60, 170 },     -- 淡墨：远景/细枝
    qing = { 80, 80, 80, 120 },    -- 清墨：最淡的晕染
}
```

**统一渐变手法**: 所有植物叶片均使用 root-nong → tip-qing 渐变
（兰叶、竹叶、菊叶统一风格，推动风格一致性维度到 4.62）

### 8.2 drawSwordLeaf — 填充轮廓剑叶

**问题**: 多段描边画叶子会导致交叉重叠（"Cthulhu 灾难"）。
**方案**: 沿中线贝塞尔构建左右轮廓闭合形状，用 fill 而非 stroke。

```lua
local function drawSwordLeaf(vg, sx, sy, cx, cy, ex, ey, maxW, inkFrom, inkTo, t, swayPhase)
    local N = 20  -- 采样点数
    -- 宽度曲线: 尖入(6%) → 快涨(20%) → 最宽腹(40%) → 长收(75%) → 尖出
    local function widthAt(prog)
        if prog < 0.06 then return prog / 0.06 * 0.3
        elseif prog < 0.20 then return 0.3 + (prog - 0.06) / 0.14 * 0.7
        elseif prog < 0.40 then return 1.0
        elseif prog < 0.75 then return 1.0 - (prog - 0.40) / 0.35 * 0.6
        else return 0.4 - (prog - 0.75) / 0.25 * 0.4 end
    end
    -- 沿贝塞尔采样 + 有限差分法线 → 左右轮廓点
    local pts = {}
    for i = 0, N do
        local prog = i / N
        local t1 = prog
        local mt = 1 - t1
        local px = mt*mt*sx + 2*mt*t1*cx + t1*t1*ex
        local py = mt*mt*sy + 2*mt*t1*cy + t1*t1*ey
        -- 叶尖微颤
        local sway = math.sin(t * 0.6 + swayPhase) * maxW * 0.014 * prog
        px = px + sway
        -- 有限差分法线
        local t2 = math.min(1, prog + 0.01)
        local mt2 = 1 - t2
        local nx = mt2*mt2*sx + 2*mt2*t2*cx + t2*t2*ex
        local ny = mt2*mt2*sy + 2*mt2*t2*cy + t2*t2*ey
        local dx, dy = nx - px, ny - py
        local len = math.sqrt(dx*dx + dy*dy) + 0.001
        local hw = maxW * widthAt(prog) * 0.5
        pts[i + 1] = {
            lx = px - dy/len * hw, ly = py + dx/len * hw,
            rx = px + dy/len * hw, ry = py - dx/len * hw,
            prog = prog
        }
    end
    -- 闭合轮廓: 左侧正序 + 右侧逆序
    nvgBeginPath(vg)
    nvgMoveTo(vg, pts[1].lx, pts[1].ly)
    for i = 2, #pts do nvgLineTo(vg, pts[i].lx, pts[i].ly) end
    for i = #pts, 1, -1 do nvgLineTo(vg, pts[i].rx, pts[i].ry) end
    nvgClosePath(vg)
    -- 墨韵渐变填充
    nvgFillPaint(vg, nvgLinearGradient(vg, sx, sy, ex, ey,
        nvgRGBA(inkFrom[1], inkFrom[2], inkFrom[3], inkFrom[4]),
        nvgRGBA(inkTo[1], inkTo[2], inkTo[3], inkTo[4])))
    nvgFill(vg)
end
```

**来源**: LG1-05
**关键学习**: 用 fill 替代 stroke 避免了交叉重叠伪影

### 8.3 菊花花瓣（5层匙状+S弯）

```lua
-- 5 层花瓣: 外层稀疏大瓣 → 内层密集小瓣
local layers = {
    { count = 12, rMin = 0.55, rMax = 0.85, wMin = 0.08, wMax = 0.12,
      curl = 0.15, droop = 0.1, alpha = 0.45, angleJitter = 0.15 },
    -- ... 渐进缩小
    { count = 8,  rMin = 0.10, rMax = 0.25, wMin = 0.04, wMax = 0.06,
      curl = 0.02, droop = 0, alpha = 0.85, angleJitter = 0.05 },
}

-- 每个花瓣: S弯贝塞尔
-- cp1 向外展开(curl), cp2 向内回收 = 匙状
-- 外层花瓣加 droop(下垂) 模拟花瓣自重

-- 呼吸动画: alpha 正弦脉动
local breathPhase = t * 1.2 + layerIdx * 0.7 + petalIdx * 0.4
local breathAlpha = math.sin(breathPhase) * 0.06
```

**来源**: LG1-05 R14-R19 六阶段改造

### 8.4 山水雾气

```lua
-- 线性渐变雾带 (远山与近山之间)
local fogY = cy + s * 0.02
local fogH = s * 0.18
nvgBeginPath(vg)
nvgRect(vg, cx - s * 0.72, fogY - fogH * 0.5, s * 1.44, fogH)
nvgFillPaint(vg, nvgLinearGradient(vg, cx, fogY - fogH * 0.5, cx, fogY + fogH * 0.5,
    nvgRGBA(245, 242, 235, 0),
    nvgRGBA(245, 242, 235, 45)))
nvgFill(vg)

-- 雾气微动 (宽幅低频水平漂移)
local fogDrift = math.sin(t * 0.3) * s * 0.04
nvgBeginPath(vg)
nvgRect(vg, cx - s * 0.50 + fogDrift, fogY - fogH * 0.25, s * 1.0, fogH * 0.6)
nvgFillPaint(vg, nvgRadialGradient(vg, cx + fogDrift, fogY,
    s * 0.10, s * 0.50,
    nvgRGBA(245, 242, 235, 32),
    nvgRGBA(245, 242, 235, 0)))
nvgFill(vg)
```

**来源**: LG1-05 R19

### 8.5 NanoVG 叠色技法

多层低 alpha 填充模拟水墨渲染效果（墨分五色的核心实现）：

```lua
-- 多层叠加: 每层 alpha 30~60, 叠加后自然形成浓淡变化
for layer = 1, 3 do
    nvgBeginPath(vg)
    nvgCircle(vg, cx + offset[layer], cy + offset[layer], r * scale[layer])
    nvgFillColor(vg, nvgRGBA(30, 30, 30, 40 + layer * 10))
    nvgFill(vg)
end
-- 重叠区自然变浓, 边缘自然变淡
```

**来源**: LG1-05

---

## 9. 赛博朋克/霓虹

### 9.1 全息面板

```lua
-- boxGradient外辉光 + linearGradient渐变底 + 六角网格暗纹 + 扫描线
-- 外辉光
nvgBeginPath(vg)
nvgRect(vg, x - 15, y - 15, w + 30, h + 30)
nvgFillPaint(vg, nvgBoxGradient(vg, x, y, w, h, cr, 20,
    nvgRGBA(r, g, b, 25), nvgRGBA(0, 0, 0, 0)))
nvgFill(vg)
-- 渐变底
nvgBeginPath(vg)
nvgRoundedRect(vg, x, y, w, h, cr)
nvgFillPaint(vg, nvgLinearGradient(vg, x, y, x, y + h,
    nvgRGBA(r * 0.1, g * 0.1, b * 0.1, 200),
    nvgRGBA(r * 0.05, g * 0.05, b * 0.05, 220)))
nvgFill(vg)
-- 六角网格暗纹 (0.3px描边, alpha=6)
-- 扫描线 (缓慢下移水平亮带)
```

**来源**: L5-01

### 9.2 雷达/小地图

```
4环同心圆 + N/E/S/W标注 + 30度径向刻度
+ 扫描扇面(旋转) + 前沿亮线
+ 菱形/圆形光点(目标) + 底部反射光晕
```

**来源**: L5-01

### 9.3 十字准星

```
脉冲十字线 + 末端横杠 + 中心点
+ 双层旋转菱形(CW/CCW)
+ 威胁检测弧(红色) + 脉冲呼吸环
```

**来源**: L5-01

### 9.4 电路板纹理

```lua
-- 18条随机路径电路线, 青/粉交替
-- 双层渲染: 底层辉光(strokeWidth=3, alpha=8) + 上层主线(strokeWidth=0.8)
-- 转折节点加辉光圆点
for i = 1, 18 do
    local px = hash(i * 47) * w
    local py = hash(i * 63) * h
    nvgBeginPath(vg)
    nvgMoveTo(vg, x + px, y + py)
    for seg = 1, 3 + math.floor(hash(i * 79) * 3) do
        -- 90度转折走线
        if hash(i * 100 + seg) > 0.5 then
            px = px + (hash(i * 110 + seg) - 0.5) * 60
        else
            py = py + (hash(i * 120 + seg) - 0.5) * 60
        end
        nvgLineTo(vg, x + px, y + py)
    end
    -- 辉光层
    nvgStrokeWidth(vg, 3)
    nvgStrokeColor(vg, nvgRGBA(r, g, b, 8))
    nvgStroke(vg)
    -- 主线层
    nvgStrokeWidth(vg, 0.8)
    nvgStrokeColor(vg, nvgRGBA(r, g, b, 35))
    nvgStroke(vg)
end
```

**来源**: L5-01

---

## 10. 角色与场景

### 10.1 Q版角色比例

- **2-3 头身**: 头部占身体 40-50%
- **圆形几何简化**: 所有部位用圆/椭圆近似
- **超短肉桩手臂**: 贴近身体，长度约为身体宽度 30%
- **大眼+小嘴**: 眼睛占脸部 30%+，嘴巴极小或省略
- **SAD 眼皮**: 用填充遮罩实现，不用 stroke（避免不自然的线条）
- **表情系统**: 通过眼睛形状(正常/开心/悲伤)切换情绪

**来源**: LG2-01

### 10.2 分层树冠

```lua
-- 3层: 暗色底层(最大) -> 中间层 -> 亮色顶层(最小)
for layer = 1, 3 do
    local scale = 1.0 - (layer - 1) * 0.15
    local brightness = baseColor + (layer - 1) * 20
    -- 多个重叠圆组成不规则轮廓
    for c = 1, circleCount do
        nvgBeginPath(vg)
        nvgCircle(vg, cx + offsets[c].x * scale, cy + offsets[c].y * scale, r * scale)
        nvgFillColor(vg, nvgRGBA(brightness * 0.3, brightness, brightness * 0.2, 255))
        nvgFill(vg)
    end
end
-- 叶子投影: 底部较暗
-- 落叶粒子: sin(t)水平漂移 + 重力下落 + alpha衰减
```

**来源**: LG3-01

---

## 11. 参数阈值速查

> 以下阈值经过截图验证，低于此值效果不可见或不可辨识。

| 参数 | 最小有效值 | 否则 | 来源 |
|------|-----------|------|------|
| 纹理 alpha | >= 45 | 完全不可见 | L4-02 R1 |
| 装饰 alpha | >= 50 | 几乎不可见 | L4-02 R8 |
| 描边 alpha | >= 120 | 看不清 | L4-01 |
| 文字阴影 alpha | >= 80 | 无效果 | L1-01 |
| 阴影 feather | >= 10 | 太硬 | L1-01 |
| 阴影 alpha (深色底) | >= 120 | 不可见 | L1-01 |
| 高光 alpha (深色底) | >= 50 | 不可见 | L1-01 |
| 渐变色差 | >= 40 RGB | 看不出渐变 | L1-01 |
| fontSize (标签) | >= 10 | 不可读 | L4-02 |
| 射线 alpha (亮底) | >= 50, strokeWidth >= 16 | 不可见 | L3-01 |
| 暗角带宽 | >= 12% 屏幕 | 不可感知 | L3-01 |
| 暗角 alpha | >= 65 | 不可感知 | L3-01 |
| 菱形分隔符 | >= 6px中心 + 4px两侧 | 截图中不可辨识 | L4-02 |

---

## 12. 踩坑速查

### 12.1 Alpha 乐观症

**症状**: 代码写了 alpha=15 的纹理，认为"有效果"，截图中完全不可见。
**规则**: alpha < 30 的细节一律视为不可见。至少一层 alpha >= 40。
**来源**: L4-02 R1 盲评 3.84 实际 3.51

### 12.2 math.random 帧闪烁

**症状**: 用 math.random 生成纹理坐标，每帧闪烁。
**修复**: 改用 `hash()` 确定性伪随机。
**来源**: L4-01

### 12.3 NanoVG 云朵描边交叉

**症状**: 多个圆形组合的云朵使用 stroke，交界处出现描边重叠。
**修复**: 云朵只用 fill，不用 stroke。
**来源**: L3-01

### 12.4 nvgTextBounds 返回值

**症状**: `nvgTextBounds(vg, 0, 0, text, nil, bounds)` 后 bounds 为空。
**原因**: UrhoX 的 nvgTextBounds 不填充 Lua table，返回值是 advance width。
**修复**: `local adv = nvgTextBounds(vg, 0, 0, text, nil, nil)`
**来源**: L4-03

### 12.5 叠加衰减导致透明

**症状**: `intensity * pulse * alpha` 三重衰减导致装饰物完全透明。
**规则**: 装饰物最终 alpha 应保证 >= 60。
**来源**: 通用

### 12.6 字号低估

**症状**: fontSize 8-9 在代码中看起来合理，实际屏幕不可读。
**规则**: 标签 fontSize >= 10，正文 >= 12。
**来源**: L4-02

### 12.7 状态区分只改颜色

**症状**: Hover/Active/Normal 只改颜色，看起来差异很小。
**修复**: 位移 + 阴影 + 颜色 三维联动。
**来源**: L1-01

### 12.8 赛璐璐阴影用 feather

**症状**: 卡通风格要硬边阴影，但用了 BoxGradient 的 feather 产生渐变。
**修复**: 用 `nvgIntersectScissor` 裁切实现硬边，不用 feather。
**来源**: L3-02

### 12.9 多段描边画叶子

**症状**: 多段 stroke 画叶子，交叉处产生"Cthulhu"重叠伪影。
**修复**: 沿中线贝塞尔构建左右轮廓闭合路径，用 fill 替代 stroke。
**来源**: LG1-05 R10

### 12.10 nvgCreateFont 每帧调用

**症状**: `nvgCreateFont` 放在渲染循环中，导致显存泄漏。
**修复**: 只在 Start() 中调用一次，句柄可复用。
**来源**: 通用

### 12.11 结构性改变 vs 参数微调

**经验**: 结构性重构的评分涨幅远大于参数微调。
**数据**: L3-03 R2(+0.59) >> R3(+0.24) >> R4(+0.02)
**策略**: 前期大幅重构，后期精准微调。
**来源**: L3-03, L4-01

---

## 完整资源索引

| 资源 | 路径 | 说明 |
|------|------|------|
| 技法详解 | `techniques/*.md` | 6篇详细文档，约2030行 |
| 毕业代码 | `lessons/*/` | 12个目录，约18752行 |
| 函数库 | `lib/textures.lua` | hash/纤维/狐斑等已提炼函数 |
| 迭代日志 | `docs/bindcraft.md` | 17门课完整评分+踩坑记录 |

---

*基于 17 门课程 / 约 120 轮迭代 / 18752 行代码提炼 | 最后更新: 2026-04-13*

## 13. 游戏技能特效色板速查

> 50+ 组经过分类的游戏特效 RGBA 配色，可直接用于 `nvgRGBA()` 调用。
> 每组提供**主色 + 辅色**，适用于核心层 + 光晕/拖尾/粒子层的双色搭配。

### 13.1 AOE 范围技能

| 效果 | 主色 RGBA | 辅色 RGBA | 色系 |
|------|----------|----------|------|
| 圣光法阵 | 255,255,255,220 | 255,220,100,200 | 白金 |
| 火焰冲击波 | 255,200,50,200 | 220,60,30,180 | 红黄 |
| 冰霜领域 | 100,200,255,160 | 220,240,255,140 | 蓝白 |
| 雷电结界 | 80,180,255,200 | 160,100,255,160 | 蓝紫 |
| 大地冲击 | 200,160,80,180 | 120,80,40,160 | 土棕 |
| 暗蚀领域 | 60,40,100,160 | 30,20,40,140 | 黑紫 |
| 毒雾区域 | 80,200,100,140 | 40,120,60,120 | 绿 |
| 风刃横扫 | 150,220,240,180 | 200,220,230,140 | 青白 |
| 熔岩灼烧 | 240,100,20,200 | 255,220,80,160 | 橙黄 |
| 神圣壁垒 | 255,255,255,200 | 255,210,80,180 | 白金 |
| 雷电爆发 | 100,210,255,210 | 150,100,255,170 | 蓝紫 |
| 治愈结界 | 120,240,140,160 | 220,255,220,140 | 绿白 |
| 暗影新星 | 50,40,60,180 | 100,60,140,140 | 灰紫 |
| 寒冰喷射 | 210,240,255,160 | 80,170,240,140 | 冰蓝 |
| 引力漩涡 | 60,80,140,160 | 120,80,180,140 | 深蓝紫 |
| 圣光审判 | 255,230,120,210 | 255,255,255,190 | 金白 |
| 荆棘结界 | 100,180,80,180 | 60,120,40,140 | 草绿 |
| 邪能爆发 | 100,200,80,180 | 40,100,30,150 | 邪绿 |

### 13.2 投射物

| 效果 | 主色 RGBA | 辅色 RGBA | 色系 |
|------|----------|----------|------|
| 火球 | 255,220,80,220 | 230,80,40,190 | 红黄 |
| 寒冰箭 | 100,200,255,210 | 230,245,255,180 | 冰蓝 |
| 神圣光矛 | 255,255,255,230 | 255,210,90,200 | 白金 |
| 闪电球 | 90,190,255,210 | 160,110,255,180 | 蓝紫 |
| 暗影飞弹 | 70,50,110,200 | 40,30,50,170 | 黑紫 |
| 风刃 | 160,230,250,190 | 220,240,250,150 | 青白 |
| 毒镖 | 80,200,100,200 | 40,130,60,160 | 绿 |
| 岩石投掷 | 190,150,90,220 | 120,90,50,180 | 土棕 |
| 灵魂飞弹 | 120,140,230,200 | 150,90,210,170 | 蓝紫 |
| 天使光弹 | 255,255,255,220 | 255,225,130,190 | 白金 |
| 螺旋火焰弹 | 250,160,40,210 | 220,70,30,180 | 橙红 |
| 冰锥 | 90,190,250,200 | 225,240,255,170 | 冰蓝 |
| 雷电飞矛 | 100,210,255,220 | 170,120,255,180 | 蓝紫 |
| 邪能球 | 100,210,90,200 | 30,60,20,160 | 邪绿 |
| 圣光飞弹 | 255,255,255,210 | 255,220,100,180 | 白金 |
| 暗影矛 | 60,40,90,200 | 30,20,40,170 | 黑紫 |
| 自然种子弹 | 120,220,130,200 | 70,150,60,160 | 嫩绿 |
| 星界投射物 | 150,180,255,200 | 180,140,255,170 | 蓝紫 |

### 13.3 DOT / 持续型 / Buff

| 效果 | 主色 RGBA | 辅色 RGBA | 色系 |
|------|----------|----------|------|
| 火焰灼烧 | 250,150,30,160 | 210,60,20,140 | 橙红 |
| 冰霜冻结 | 220,240,255,150 | 90,180,240,130 | 冰蓝 |
| 雷电感电 | 100,200,255,170 | 150,100,220,140 | 蓝紫 |
| 剧毒腐蚀 | 80,190,100,150 | 40,110,50,120 | 毒绿 |
| 暗影侵蚀 | 70,50,100,160 | 40,30,50,130 | 黑紫 |
| 神圣惩戒 | 255,220,100,180 | 255,255,255,150 | 金白 |
| 流血 | 200,40,60,160 | 120,20,30,130 | 血红 |
| 自然缠绕 | 100,190,90,160 | 150,230,140,130 | 草绿 |
| 灵魂灼烧 | 130,90,200,170 | 100,120,220,140 | 紫蓝 |
| 大地刺 | 180,140,80,170 | 100,70,40,140 | 土棕 |
| 风切 | 140,210,230,150 | 210,230,240,120 | 青白 |
| 邪能溃烂 | 90,200,80,160 | 30,50,20,130 | 邪绿 |
| 星界诅咒 | 160,140,255,160 | 120,150,255,130 | 浅紫 |
| 圣光净化 | 255,230,120,170 | 255,255,255,150 | 金白 |

### 13.4 色系归类速查

> AI 按元素/属性选色时直接查这里。

| 元素 | 推荐主色 | 推荐辅色 | 代表效果 |
|------|---------|---------|---------|
| 🔥 火 | 255,200,50,200 | 220,60,30,180 | 火球、火焰冲击波 |
| ❄️ 冰 | 100,200,255,200 | 220,240,255,160 | 寒冰箭、冰霜领域 |
| ⚡ 雷 | 80,180,255,200 | 160,100,255,160 | 闪电球、雷电结界 |
| ☠️ 毒 | 80,200,100,160 | 40,120,60,130 | 毒镖、毒雾区域 |
| ✨ 圣光 | 255,255,255,220 | 255,220,100,200 | 圣光法阵、天使光弹 |
| 🌑 暗影 | 60,40,100,180 | 30,20,40,150 | 暗影飞弹、暗蚀领域 |
| 🌿 自然 | 100,180,80,180 | 60,120,40,140 | 荆棘结界、自然种子弹 |
| 🌊 风 | 150,220,240,180 | 200,220,230,140 | 风刃、风切 |
| 🪨 大地 | 200,160,80,180 | 120,80,40,160 | 岩石投掷、大地冲击 |
| 💀 邪能 | 100,200,80,180 | 40,100,30,150 | 邪能球、邪能爆发 |
| 🩸 流血 | 200,40,60,160 | 120,20,30,130 | 流血 DOT |
| 💜 灵魂 | 130,90,200,170 | 100,120,220,140 | 灵魂飞弹、灵魂灼烧 |
| ⭐ 星界 | 150,180,255,200 | 180,140,255,170 | 星界投射物、星界诅咒 |
