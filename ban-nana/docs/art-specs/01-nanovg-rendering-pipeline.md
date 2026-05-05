# 搬nana NanoVG 渲染管线规范

> 基于 Flat Cartoon 12 层管线模板，为搬nana等距农场经营游戏定制。
> 所有场景元素（地面、作物、货架、机器等）均用 NanoVG 程序化绘制。

---

## 一、渲染管线总览

### 1.1 搬nana 采用 Flat Cartoon 管线

从四种管线模板中选定 **Flat Cartoon（12 层）**：
- 高饱和度、厚描边、圆润造型
- 与搬nana"圆角+胖墩墩+暖色调"风格完全匹配
- 适合卡通农场的治愈氛围

### 1.2 搬nana 12 层渲染顺序

```
Layer 0  — 天空背景（纯色渐变或图片）
Layer 1  — 地面瓦片（等距菱形，按区域着色）
Layer 2  — 地面装饰（草丛、花朵、小石子）
Layer 3  — 地面阴影（所有实体的投地阴影，统一绘制）
Layer 4  — 建筑底层（围栏、种植槽边框、货架底座）
Layer 5  — 建筑主体（种植槽内容、货架层板、机器外壳）
Layer 6  — 实体-后层（角色后方肢体、动物尾巴）
Layer 7  — 实体-主体（角色躯干、动物躯体、作物主体）
Layer 8  — 实体-前层（角色前方肢体、手持物品、头顶气泡）
Layer 9  — 粒子/特效（收获星星、金币飘字、睡眠 Zzz）
Layer 10 — HUD 底层（摇杆区域、HUD 药丸底板）
Layer 11 — HUD 顶层（文字、图标、弹窗）
```

### 1.3 渲染帧结构伪代码

```lua
function HandleNanoVGRender(eventType, eventData)
    nvgBeginFrame(vg, logicalW, logicalH, dpr)

    -- ===== 世界空间（跟随摄像机）=====
    nvgSave(vg)
    nvgTranslate(vg, -cameraX, -cameraY)

    renderSky(vg)                 -- Layer 0
    renderGroundTiles(vg)         -- Layer 1
    renderGroundDecor(vg)         -- Layer 2
    renderGroundShadows(vg)       -- Layer 3

    -- Layer 4~8: 按 Y 坐标深度排序
    local sortedEntities = depthSort(allEntities)
    for _, entity in ipairs(sortedEntities) do
        entity:render(vg)         -- Layer 4~8 内部自行处理
    end

    renderParticles(vg)           -- Layer 9

    nvgRestore(vg)

    -- ===== 屏幕空间（固定位置）=====
    renderHUD(vg)                 -- Layer 10~11

    nvgEndFrame(vg)
end
```

---

## 二、Flat Cartoon 风格参数规范

### 2.1 Alpha 参数范围（Flat Cartoon 专用）

| 用途 | Alpha 范围 | 说明 |
|------|-----------|------|
| 投地阴影 | 80~150 | 比暗系风格(10-50)高很多，卡通阴影要可见 |
| 物体边缘描边 | 200~255 | 粗描边是卡通标志 |
| 高光/反射 | 100~200 | 明显可见的高光点 |
| 渐变过渡 | 50~150 | 柔和的体积感 |
| 暗角 | 65~120 | 亮背景需要 alpha ≥ 65 |
| 气泡/对话框 | 220~255 | 近乎不透明 |
| HUD 容器 | 200~230 | 半透明白底 |

### 2.2 描边规范

```lua
-- 搬nana 描边三档
STROKE_THIN   = 1.0   -- 地面分隔线、辅助线
STROKE_NORMAL = 2.0   -- 货架、种植槽、机器轮廓
STROKE_THICK  = 3.0   -- 角色轮廓、重要物品外描边

-- 描边颜色规则：同色系暗化，不用纯黑
-- 例：绿色物体 → 深绿描边，棕色物体 → 深棕描边
function strokeColorOf(baseR, baseG, baseB)
    return baseR * 0.5, baseG * 0.5, baseB * 0.5
end
```

### 2.3 圆角规范

| 元素类别 | 圆角半径 | 说明 |
|---------|---------|------|
| 按钮 | 12px | 统一 |
| 面板/弹窗 | 16px | 略大 |
| 卡片 | 20px | 更大 |
| 头像/圆形按钮 | 50% | 正圆 |
| 等距瓦片 | 0px | 菱形，无圆角 |
| 种植槽内部 | 4px | 微圆角泥土 |
| HUD 药丸 | 20px | 大圆角容器 |

### 2.4 阴影规范

```lua
-- 搬nana 阴影系统：使用彩色阴影（colored shadow > 黑色阴影）
-- 彩色阴影 = 物体主色 * 0.3 暗化 + alpha 80~120

-- 投地阴影（所有实体共用）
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

-- 物体阴影（浮起感）
-- offset: (2, 3)  blur: 6  color: 物体色暗化 alpha 80
-- 搬nana 不用 box-shadow 的重阴影，保持轻盈

-- HUD 阴影
-- offset: (0, 1)  blur: 4  alpha: 20  极淡
```

---

## 三、关键渲染技法（从美术文档提炼）

### 3.1 云朵渲染 — 只用 Fill，不用 Stroke ⚠️

```lua
-- ⚠️ 踩坑：多圆组合的云朵禁止 Stroke！
-- Stroke 会在圆的交界处产生可见分割线

function drawCloud(vg, x, y, scale)
    scale = scale or 1.0
    nvgBeginPath(vg)
    -- 多个圆组成云朵形状（只 Fill，不 Stroke）
    nvgCircle(vg, x, y, 20 * scale)
    nvgCircle(vg, x - 15 * scale, y + 5 * scale, 15 * scale)
    nvgCircle(vg, x + 18 * scale, y + 3 * scale, 16 * scale)
    nvgCircle(vg, x + 8 * scale, y - 8 * scale, 14 * scale)

    -- ✅ 只 Fill
    nvgFillColor(vg, nvgRGBA(255, 255, 255, 240))
    nvgFill(vg)

    -- ❌ 不要 nvgStroke！
end
```

### 3.2 渐变地面过渡 — 渐变条取代硬边界 ⚠️

```lua
-- 商店区（米黄）和农场区（绿色）之间的过渡
-- 不要用描边分割！用渐变条柔和过渡

function drawGroundTransition(vg, x, y, w, h, colorA, colorB)
    local paint = nvgLinearGradient(vg,
        x, y,              -- 起点
        x, y + h,          -- 终点
        colorA,            -- 米黄
        colorB             -- 绿色
    )
    nvgBeginPath(vg)
    nvgRect(vg, x, y, w, h)
    nvgFillPaint(vg, paint)
    nvgFill(vg)
    -- ❌ 无描边
end
```

### 3.3 糖果多层文字 — 大标题/关卡名专用

```lua
-- 4 层渲染：阴影 → 暗色外描边 → 白色内描边 → 渐变填充
-- 用于"搬nana"Logo、关卡名、奖励数字等

function drawCandyText(vg, text, cx, cy, fontSize)
    nvgFontSize(vg, fontSize)
    nvgFontFace(vg, "fun")  -- 快乐体
    nvgTextAlign(vg, NVG_ALIGN_CENTER | NVG_ALIGN_MIDDLE)

    -- Layer 1: 阴影（偏移 3px，alpha 100）
    nvgFillColor(vg, nvgRGBA(80, 50, 30, 100))
    nvgText(vg, cx + 3, cy + 3, text)

    -- Layer 2: 16方向暗色外描边
    local outlineColor = nvgRGBA(139, 69, 19, 255)  -- 深棕
    for angle = 0, 15 do
        local rad = angle * math.pi / 8
        local ox = math.cos(rad) * 2.5
        local oy = math.sin(rad) * 2.5
        nvgFillColor(vg, outlineColor)
        nvgText(vg, cx + ox, cy + oy, text)
    end

    -- Layer 3: 8方向白色内描边
    local innerColor = nvgRGBA(255, 255, 255, 255)
    for angle = 0, 7 do
        local rad = angle * math.pi / 4
        local ox = math.cos(rad) * 1.2
        local oy = math.sin(rad) * 1.2
        nvgFillColor(vg, innerColor)
        nvgText(vg, cx + ox, cy + oy, text)
    end

    -- Layer 4: 渐变填充主体（用 scissor 分3段模拟渐变）
    local halfH = fontSize * 0.5
    local colors = {
        nvgRGBA(255, 230, 50, 255),   -- 顶部亮黄
        nvgRGBA(255, 180, 0, 255),    -- 中间橙黄
        nvgRGBA(255, 140, 0, 255),    -- 底部深橙
    }
    local segH = halfH * 2 / 3
    for i = 1, 3 do
        nvgSave(vg)
        nvgScissor(vg, cx - fontSize * 4, cy - halfH + (i-1) * segH,
                   fontSize * 8, segH)
        nvgFillColor(vg, colors[i])
        nvgText(vg, cx, cy, text)
        nvgRestore(vg)
    end
end
```

### 3.4 3D 胶囊按钮 — 购买/升级按钮专用

```lua
-- 三层结构：底部深色条 + 偏移主体 + 玻璃高光
function draw3DButton(vg, x, y, w, h, baseColor, darkColor)
    local r = 12  -- 圆角

    -- Layer 1: 底部深色条（y偏移 +3）
    nvgBeginPath(vg)
    nvgRoundedRect(vg, x, y + 3, w, h, r)
    nvgFillColor(vg, darkColor)
    nvgFill(vg)

    -- Layer 2: 主体（正常位置）
    nvgBeginPath(vg)
    nvgRoundedRect(vg, x, y, w, h, r)
    nvgFillColor(vg, baseColor)
    nvgFill(vg)

    -- Layer 3: 顶部玻璃高光（上半部分渐变）
    local glossPaint = nvgLinearGradient(vg,
        x, y,
        x, y + h * 0.5,
        nvgRGBA(255, 255, 255, 80),
        nvgRGBA(255, 255, 255, 0)
    )
    nvgBeginPath(vg)
    nvgRoundedRect(vg, x + 2, y + 2, w - 4, h * 0.45, r - 2)
    nvgFillPaint(vg, glossPaint)
    nvgFill(vg)
end
```

### 3.5 气泡径向渐变 — 需求气泡/对话气泡

```lua
-- 偏心径向渐变产生高光反射感
function drawBubble(vg, cx, cy, rx, ry)
    -- 偏心高光点在左上方
    local hlX = cx - rx * 0.3
    local hlY = cy - ry * 0.3
    local paint = nvgRadialGradient(vg,
        hlX, hlY,       -- 高光中心（偏左上）
        rx * 0.1,        -- 内径（极小）
        rx * 1.2,        -- 外径
        nvgRGBA(255, 255, 255, 230),  -- 高光白
        nvgRGBA(255, 255, 255, 200)   -- 主体白
    )
    nvgBeginPath(vg)
    nvgEllipse(vg, cx, cy, rx, ry)
    nvgFillPaint(vg, paint)
    nvgFill(vg)

    -- 细描边（浅绿，参考 Monkey Mart）
    nvgStrokeColor(vg, nvgRGBA(139, 195, 74, 200))
    nvgStrokeWidth(vg, 1.5)
    nvgStroke(vg)
end
```

---

## 四、可见性阈值速查（硬门槛）

> 来自 50+ 次迭代总结，低于阈值 = 人眼不可见 = 白画了

| # | 场景 | 阈值 | 说明 |
|---|------|------|------|
| 1 | 暗底阴影 alpha | ≥ 120 | 亮底(搬nana)可降至 80 |
| 2 | 阴影 feather/blur | ≥ 12px | 低于=硬边无质感 |
| 3 | 白色高光 alpha | ≥ 50 | 低于=完全透明 |
| 4 | 渐变 RGB 差值 | ≥ 40 | 两端色差 < 40 = 看不出渐变 |
| 5 | 元素间距/边界 | ≥ 20px | 视觉拥挤红线 |
| 6 | 描边可见宽度 | ≥ 1.0px | 0.5px 在标准屏不可见 |
| 7 | 动画位移 | ≥ 2px | hover 浮起 < 2px 无感知 |
| 8 | 透明渐隐持续 | ≥ 150ms | 低于无感知 |
| 9 | 字号可读性 | ≥ 20px | 搬nana 设计底线 |
| 10 | 暗角 alpha | ≥ 65 | 亮背景暗角需要足够 alpha |

---

## 五、踩坑速查（必须避免）

### 5.1 Alpha / 可见性

| 症状 | 原因 | 修复 |
|------|------|------|
| 阴影画了但看不见 | alpha 太低 | 卡通风格提至 80+ |
| 高光画了但没效果 | alpha < 50 | 提至 100+ |
| 渐变看起来纯色 | 两端色差 < 40 RGB | 加大色差 |

### 5.2 路径 / 描边

| 症状 | 原因 | 修复 |
|------|------|------|
| 云朵出现内部分割线 | 多圆 + Stroke | 去掉 Stroke，只用 Fill |
| 圆角矩形描边溢出 | 描边宽度未被圆角包含 | 缩小矩形尺寸，或内描边 |
| 描边闪烁/锯齿 | 非整数坐标 | 坐标对齐像素 +0.5 |

### 5.3 合成 / 间距

| 症状 | 原因 | 修复 |
|------|------|------|
| 元素贴太紧视觉拥挤 | 间距 < 20px | 增加边距 |
| 文字超出容器 | 未预留 padding | 加 12~16px padding |
| 等距瓦片缝隙 | 浮点精度 | 瓦片尺寸用偶数，+0.5 overlap |

### 5.4 渐变方向

| 症状 | 原因 | 修复 |
|------|------|------|
| 渐变方向反了 | 起点/终点坐标颠倒 | 检查 nvgLinearGradient 的 x1,y1→x2,y2 |
| 径向渐变没层次 | 内外径差太小 | 内径 < 外径的 30% |
| 地面过渡区有硬边 | 用了描边而非渐变 | 改为 linearGradient 过渡条 |

---

## 六、性能规范

### 6.1 视口裁剪（必须实现）

```lua
-- 只渲染摄像机可见区域内的瓦片和实体
-- 可见区域 = [cameraX - halfScreenW - margin, cameraX + halfScreenW + margin]
local CULL_MARGIN = 64  -- 额外裁剪边距，避免边缘闪烁

function isVisible(entityX, entityY, entityW, entityH)
    local left = cameraX - halfScreenW - CULL_MARGIN
    local right = cameraX + halfScreenW + CULL_MARGIN
    local top = cameraY - halfScreenH - CULL_MARGIN
    local bottom = cameraY + halfScreenH + CULL_MARGIN

    return entityX + entityW > left
       and entityX < right
       and entityY + entityH > top
       and entityY < bottom
end
```

### 6.2 渲染预算

| 类别 | 每帧上限 | 说明 |
|------|---------|------|
| 可见瓦片 | ~200 个 | 等距网格中可见区域 |
| 可见实体 | ~50 个 | 角色+动物+货架+机器+作物 |
| 粒子 | ~100 个 | 收获星星、金币飘字等 |
| NanoVG 路径 | ~500 条 | 总路径数 |
| 字体绘制 | ~50 次 | 文字渲染调用 |

### 6.3 优化策略

- **静态元素缓存**：地面瓦片、围栏等不变元素可渲染到 Image（`nvgCreateImageRGBA` + `nvgImagePattern`）
- **深度排序优化**：只对动态实体排序，静态建筑按预设顺序绘制
- **帧率稳定**：目标 60fps，瓦片绘制使用批量 path

---

*版本: v1.0*
*创建日期: 2026-04-09*
*依据: nanovg-技法-01~06 + design-language.md + 搬nana game-brief*
