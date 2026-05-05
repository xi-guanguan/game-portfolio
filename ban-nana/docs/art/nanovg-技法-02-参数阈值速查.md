# NanoVG 绘制技法 — 参数阈值速查

> 从 50+ 轮迭代中提炼的硬数据。每条法则背后都有"参数不足 → 效果不可见"的踩坑经历。

---

## 一、可见性阈值（最重要的 10 条）

### 1. 深色背景上的阴影

```lua
-- ❌ 不可见：feather=6, alpha=80
-- ✅ 可见：feather ≥ 12, alpha ≥ 120
local shadowFeather = 12 + hoverT * 6
local shadowAlpha = 140
```

**包围盒**：四周至少留 **20px** 余量，否则阴影被裁切。

```lua
-- 包围盒要大于阴影扩散范围
nvgRect(ctx, x - 25, y - 8, w + 50, h + 40)
```

### 2. 白色高光

```lua
-- ❌ 不可见：alpha=25（彩色背景上完全消失）
-- ✅ 可见：alpha ≥ 50
local hlAlpha = math.floor(55 * (1 - activeT * 0.8))
```

### 3. 渐变色差

```lua
-- ❌ 看不出渐变：色差 ~25 RGB（按钮高度 42px 内无感知）
-- ✅ 明显立体感：色差 ≥ 40 RGB
topColor    = { 88, 152, 255 }   -- 明亮
bottomColor = { 42, 95, 200 }    -- 深色（差值 ~46）
```

### 4. 三级阴影的表面亮度差

```lua
-- 三级卡片的背景亮度必须拉开 ≥ 24 RGB
flat_bg     = base_rgb - 8    -- 暗（嵌入感）
raised_bg   = base_rgb + 3    -- 标准
floating_bg = base_rgb + 16   -- 高亮（浮起感）
-- 总差距 = 24 RGB
```

### 5. 呼吸脉动动画

```lua
-- 幅度太大显得卡顿，太小看不出来
local pulse = 0.92 + 0.08 * math.sin(globalTime * 2.8)
-- 幅度：8%（0.92 ~ 1.08）
-- 频率：2.8 rad/s（约 0.45Hz，舒适的呼吸节奏）
```

### 6. 聚焦光晕（输入框/选中态）

```lua
-- ❌ alpha=70 不可见
-- ✅ 主光晕 alpha=130, 外 halo alpha=40
local glowAlpha = math.floor(130 * focusT * pulse)
local haloAlpha = math.floor(40 * focusT * pulse)
```

### 7. Section 面板（分区背景）

```lua
-- ❌ fill=3, border=5 不可见
-- ✅ fill 5-10, border 8-15, strokeWidth 0.5
nvgFillColor(ctx, nvgRGBA(255, 255, 255, 7))
nvgStrokeColor(ctx, nvgRGBA(255, 255, 255, 12))
nvgStrokeWidth(ctx, 0.5)
```

### 8. 射线/暗角（明亮背景）

```lua
-- 明亮背景阈值比深色背景高得多！
-- ❌ 射线 alpha=22, width=10 → 不可见
-- ✅ 射线 alpha ≥ 50, width ≥ 16
-- ❌ 暗角 alpha=40, 带宽=8% → 不可见
-- ✅ 暗角 alpha ≥ 65, 带宽 ≥ 12%
```

### 9. CRT 扫描线

```lua
-- 存在感极低但增加"屏幕活感"
-- alpha=2 不可见, alpha=3 刚好可感知
local scanAlpha = 3
local scanSpeed = 0.08  -- 非常慢，避免分散注意力
```

### 10. 四边内阴影强度比

```lua
-- 四边强度从上到下递减（主光源在上方）
local topAlpha    = baseAlpha * 1.00  -- 最强
local leftAlpha   = baseAlpha * 0.55
local rightAlpha  = baseAlpha * 0.40
local bottomAlpha = baseAlpha * 0.30  -- 最弱 + 1px 亮线反射
```

---

## 二、状态动画参数

### Hover 上浮 + Active 下压

```lua
-- 位移量：上浮 2-3px，下压 1-2px
local floatY = -2.5 * hoverT + 1.5 * activeT

-- 阴影联动：Hover 扩散，Active 收缩
local shadowOff = 4 + hoverT * 4 - activeT * 4
local shadowFea = 14 + hoverT * 8 - activeT * 4
local shadowA   = baseAlpha * (1 + hoverT * 0.15 - activeT * 0.6)
```

### 光标闪烁

```lua
-- 闪烁频率 + bloom 辉光
local cursorAlpha = 128 + 127 * math.sin(globalTime * 4.0)  -- ~0.64Hz
local bloomAlpha  = math.floor(cursorAlpha * 0.35)           -- bloom = 35% 主体
local bloomWidth  = 16  -- px，光标两侧各 8px
```

### MISS 震动

```lua
-- 高频衰减水平抖动
local shakeX = math.sin(elapsed * 60) * 4 * (1 - elapsed / 0.3)
-- 频率 60 rad/s（约 10Hz），振幅 4px，0.3 秒衰减归零
```

### 判定文字缩放

```lua
-- 弹出后缩回，不同等级不同字号
local scale = 1.0 + 0.5 * (1 - elapsed / lifetime)  -- 从 1.5x 缩至 1.0x
-- PERFECT=34pt, GREAT=28pt, GOOD=24pt, MISS=22pt
```

---

## 三、颜色系统参数

### Combo 阶梯色系（5 级）

```lua
local COMBO_TIERS = {
    { threshold = 100, color = {255, 215, 0},   name = "LEGENDARY" },  -- 金
    { threshold = 50,  color = {255, 0, 200},    name = "EPIC" },      -- 品红
    { threshold = 20,  color = {0, 255, 100},    name = "GREAT" },     -- 绿
    { threshold = 5,   color = {0, 220, 255},    name = "GOOD" },      -- 青
    { threshold = 0,   color = {255, 255, 255},  name = "DEFAULT" },   -- 白
}
```

### 容量百分比颜色映射（绿→黄→红）

```lua
local pct = current / maximum
local r = math.floor(255 * math.min(1, pct * 2 - 0.6))
local g = math.floor(255 * math.min(1, (1 - pct) * 2))
-- 0%~30%=绿, 30%~60%=黄, 60%~100%=红
```

### 彩色投影（替代黑色投影）

```lua
-- 彩色投影品质感 >> 黑色投影
-- 投影颜色 = 按钮深色(bottom色)，alpha 90-110
local shadowColor = scheme.bottomColor  -- 如 {40, 90, 210}
nvgRGBA(shadowColor[1], shadowColor[2], shadowColor[3], 100)
```

---

## 四、几何参数

### 边框内缩

```lua
-- 边框 rect 内缩 0.5px，避免溢出
nvgRoundedRect(ctx, x + 0.5, y + 0.5, w - 1, h - 1, cr - 0.5)
```

### 双层玻璃高光

```lua
-- 层1: 宽范围柔光（55%高度, alpha 105）
-- 层2: 顶部锐光（25%高度, alpha 50）
-- 顶部 1px 边缘亮线（alpha 120）
```

### 3D 按钮底部暗条

```lua
local bottomH = 11  -- px，按压时缩短至 11 * 0.2
-- 主体上移量 = pressT * bottomH * 0.8
```

### 糖果文字描边距离

```lua
-- 外层（深色描边）：16方向, 距离 3.5px
-- 内层（白色描边）：8方向, 距离 1.5px
-- 比例 = 3.5 : 1.5 ≈ 2.3 : 1
```

---

## 五、速查表

| 场景 | 关键参数 | 安全值 |
|------|---------|--------|
| 深色背景阴影 | alpha | ≥ 120 |
| 深色背景阴影 | feather | ≥ 12 |
| 阴影包围盒 | 余量 | ≥ 20px/边 |
| 白色高光 | alpha | ≥ 50 |
| 渐变立体感 | 顶底色差 | ≥ 40 RGB |
| 三级阴影亮度差 | 总差距 | ≥ 24 RGB |
| 呼吸脉动 | 幅度/频率 | 8% / 2.8 rad/s |
| 聚焦光晕 | 主层 alpha | ≥ 130 |
| 聚焦光晕 | halo alpha | ≥ 40 |
| Section 面板 | fill alpha | 5-10 |
| Section 面板 | border alpha | 8-15 |
| 明亮背景射线 | alpha | ≥ 50 |
| 明亮背景射线 | strokeWidth | ≥ 16 |
| 暗角效果 | alpha | ≥ 65 |
| 暗角效果 | 带宽 | ≥ 12% 屏幕尺寸 |
| CRT 扫描线 | alpha | 3 |
| CRT 扫描线 | speed | 0.08 |
| 内阴影比例 | 上:左:右:下 | 100:55:40:30 |
| Hover 上浮 | Y 偏移 | -2.5px |
| Active 下压 | Y 偏移 | +1.5px |
| 光标闪烁 | 频率 | ~0.64Hz |
| MISS 震动 | 频率/振幅/衰减 | 10Hz / 4px / 0.3s |
