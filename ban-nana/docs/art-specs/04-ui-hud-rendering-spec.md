# 搬nana UI/HUD 渲染规范

> HUD、弹窗、气泡、价格标签等 UI 元素的 NanoVG 程序化渲染标准。
> 遵循"极简 UI + 丰富游戏内容"原则（参考 Monkey Mart）。

---

## 一、UI 设计原则

### 1.1 Monkey Mart UI 风格提炼

- HUD 是**纯白圆角药丸 + 极淡投影**，无边框、无纹理、无渐变
- 奖励气泡是**纯黄底 + 粗体文字**，无装饰
- 价格标签是**白底 + 图标 + 数字**，无花边
- 对话气泡是**白底 + 1px 浅绿细边框**
- 弹窗面板是**暖奶油底 + 紫色厚描边**（唯一稍复杂的 UI 元素）
- **视觉丰富度全部集中在游戏物体上，UI 本身极度克制**

### 1.2 层数预算

| UI 类型 | 层数 | 说明 |
|---------|------|------|
| HUD 药丸容器 | 2 层 | 白底 + 投影 |
| 价格/奖励气泡 | 2-3 层 | 纯色底 + 圆角 + 可选阴影 |
| 游戏内功能按钮 | 2-3 层 | 底色 + 细边框 |
| 弹窗面板 | 3-5 层 | 暖奶油底 + 紫描边 + 水印 + 阴影 |
| 弹窗内按钮 | 2-3 层 | 亮绿/金黄圆角 + 文字 |
| 弹窗关闭按钮 | 2 层 | 粉红圆形 + 白X |

---

## 二、HUD 系统

### 2.1 HUD 布局锚点

```
┌────────────────────────────────────────────────┐
│ [💰 12,450]  [💎 38]                [⚙] [🎯] │  ← 顶部 HUD
│                                                │
│                                                │
│               （游戏世界）                       │
│                                                │
│                                                │
│  🕹️                                           │  ← 底部摇杆区
│ (摇杆)                                         │
└────────────────────────────────────────────────┘
```

| 元素 | 锚定 | 偏移 | 说明 |
|------|------|------|------|
| 纸币 HUD | 左上 | (16, 16) | 白色药丸 + 钞票图标 + 数字 |
| 钻石 HUD | 左上 | (纸币右侧 +12, 16) | 白色药丸 + 钻石图标 + 数字 |
| 功能按钮组 | 右上 | (距右 80, 16) | 齿轮/任务按钮（安全区外） |
| 摇杆 | 左下 | (32, 距底 32) | 虚拟摇杆 |

### 2.2 HUD 药丸容器

```lua
--- 白色药丸容器（金币/钻石显示）
--- 2 层极简：阴影 + 白底
function drawHUDPill(vg, x, y, w, h, iconDrawFn, value)
    local r = h / 2  -- 药丸圆角 = 高度一半

    -- Layer 1: 极淡投影
    local shadowPaint = nvgBoxGradient(vg,
        x, y + 1,
        w, h, r,
        4,  -- blur
        nvgRGBA(0, 0, 0, 20),
        nvgRGBA(0, 0, 0, 0)
    )
    nvgBeginPath(vg)
    nvgRoundedRect(vg, x - 2, y - 1, w + 4, h + 4, r + 2)
    nvgFillPaint(vg, shadowPaint)
    nvgFill(vg)

    -- Layer 2: 白底药丸
    nvgBeginPath(vg)
    nvgRoundedRect(vg, x, y, w, h, r)
    nvgFillColor(vg, nvgRGBA(255, 255, 255, 230))
    nvgFill(vg)

    -- 图标（左侧）
    local iconCX = x + h/2 + 2
    local iconCY = y + h/2
    iconDrawFn(vg, iconCX, iconCY, h * 0.35)

    -- 数值文字（右侧）
    nvgFontFace(vg, "impact")
    nvgFontSize(vg, 28)
    nvgTextAlign(vg, NVG_ALIGN_LEFT | NVG_ALIGN_MIDDLE)
    nvgFillColor(vg, nvgRGBA(74, 53, 88, 255))  -- 紫棕色文字
    nvgText(vg, iconCX + h * 0.4, iconCY, tostring(value))
end
```

### 2.3 纸币图标速绘

```lua
function drawBillIcon(vg, cx, cy, r)
    -- 绿色小纸钞
    nvgBeginPath(vg)
    nvgRoundedRect(vg, cx - r, cy - r * 0.65, r * 2, r * 1.3, 2)
    nvgFillColor(vg, nvgRGBA(100, 180, 60, 255))
    nvgFill(vg)
    -- 中央 $ 符号
    nvgFontFace(vg, "sans")
    nvgFontSize(vg, r * 1.2)
    nvgTextAlign(vg, NVG_ALIGN_CENTER | NVG_ALIGN_MIDDLE)
    nvgFillColor(vg, nvgRGBA(255, 255, 255, 200))
    nvgText(vg, cx, cy, "$")
end

function drawDiamondIcon(vg, cx, cy, r)
    -- 蓝色菱形钻石
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx, cy - r)       -- 上顶
    nvgLineTo(vg, cx + r * 0.7, cy) -- 右
    nvgLineTo(vg, cx, cy + r * 0.6) -- 下
    nvgLineTo(vg, cx - r * 0.7, cy) -- 左
    nvgClosePath(vg)
    nvgFillColor(vg, nvgRGBA(80, 180, 255, 255))
    nvgFill(vg)
    -- 高光条
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx - r * 0.3, cy - r * 0.3)
    nvgLineTo(vg, cx + r * 0.1, cy - r * 0.5)
    nvgLineTo(vg, cx + r * 0.3, cy - r * 0.1)
    nvgFillColor(vg, nvgRGBA(255, 255, 255, 150))
    nvgFill(vg)
end
```

---

## 三、气泡系统

### 3.1 需求气泡（顾客头顶）

```lua
--- 顾客需求气泡：白底圆角 + 浅绿边框 + 商品图标 + 数量
function drawNeedBubble(vg, cx, cy, needs)
    -- needs = { {type="banana", current=1, total=2}, {type="corn", current=0, total=3} }
    local itemW = 28   -- 每个需求项宽度
    local padding = 8
    local totalW = #needs * itemW + padding * 2
    local h = 36
    local r = 10
    local x = cx - totalW / 2
    local y = cy - h

    -- 底部尖角（三角形，连接到角色头顶）
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx - 5, y + h)
    nvgLineTo(vg, cx, y + h + 8)
    nvgLineTo(vg, cx + 5, y + h)
    nvgFillColor(vg, nvgRGBA(255, 255, 255, 240))
    nvgFill(vg)

    -- 气泡主体（白底 + 浅绿边框）
    nvgBeginPath(vg)
    nvgRoundedRect(vg, x, y, totalW, h, r)
    nvgFillColor(vg, nvgRGBA(255, 255, 255, 240))
    nvgFill(vg)
    nvgStrokeColor(vg, nvgRGBA(139, 195, 74, 200))
    nvgStrokeWidth(vg, 1.5)
    nvgStroke(vg)

    -- 需求项（图标 + 数量）
    for i, need in ipairs(needs) do
        local itemX = x + padding + (i - 1) * itemW + itemW / 2
        local itemY = y + h / 2

        -- 物品小图标
        drawItemIcon(vg, itemX, itemY - 4, 8, need.type)

        -- 数量文字 "1/2"
        nvgFontFace(vg, "sans")
        nvgFontSize(vg, 12)
        nvgTextAlign(vg, NVG_ALIGN_CENTER | NVG_ALIGN_TOP)
        local textColor = need.current >= need.total
            and nvgRGBA(100, 180, 60, 255)  -- 满足=绿色
            or nvgRGBA(74, 53, 88, 255)     -- 未满足=紫棕
        nvgFillColor(vg, textColor)
        nvgText(vg, itemX, itemY + 6, need.current .. "/" .. need.total)
    end
end
```

### 3.2 价格气泡（解锁区域）

```lua
--- 解锁价格气泡：白底 + 钞票图标 + 价格
function drawPriceBubble(vg, cx, cy, price)
    local text = "$" .. price
    local textW = 60  -- 估算文字宽度
    local w = textW + 40
    local h = 32
    local r = h / 2

    -- 白底药丸
    nvgBeginPath(vg)
    nvgRoundedRect(vg, cx - w/2, cy - h/2, w, h, r)
    nvgFillColor(vg, nvgRGBA(255, 255, 255, 240))
    nvgFill(vg)

    -- 极淡阴影
    nvgStrokeColor(vg, nvgRGBA(0, 0, 0, 30))
    nvgStrokeWidth(vg, 1)
    nvgStroke(vg)

    -- 钞票图标（左）
    drawBillIcon(vg, cx - w/2 + 18, cy, 10)

    -- 价格数字
    nvgFontFace(vg, "impact")
    nvgFontSize(vg, 22)
    nvgTextAlign(vg, NVG_ALIGN_CENTER | NVG_ALIGN_MIDDLE)
    nvgFillColor(vg, nvgRGBA(74, 53, 88, 255))
    nvgText(vg, cx + 6, cy, text)
end
```

### 3.3 奖励气泡（广告点）

```lua
--- 奖励气泡：黄底 + 奖励文字
function drawRewardBubble(vg, cx, cy, rewardText)
    local w = 80
    local h = 32
    local r = 12

    -- 黄底
    nvgBeginPath(vg)
    nvgRoundedRect(vg, cx - w/2, cy - h/2, w, h, r)
    nvgFillColor(vg, nvgRGBA(255, 215, 0, 255))
    nvgFill(vg)

    -- 轻微阴影
    local shadowPaint = nvgBoxGradient(vg,
        cx - w/2, cy - h/2 + 2, w, h, r, 4,
        nvgRGBA(0, 0, 0, 30), nvgRGBA(0, 0, 0, 0))
    nvgBeginPath(vg)
    nvgRoundedRect(vg, cx - w/2 - 2, cy - h/2, w + 4, h + 4, r + 2)
    nvgFillPaint(vg, shadowPaint)
    nvgFill(vg)

    -- 文字（深棕粗体）
    nvgFontFace(vg, "impact")
    nvgFontSize(vg, 22)
    nvgTextAlign(vg, NVG_ALIGN_CENTER | NVG_ALIGN_MIDDLE)
    nvgFillColor(vg, nvgRGBA(100, 60, 20, 255))
    nvgText(vg, cx, cy, rewardText)
end
```

---

## 四、弹窗面板

### 4.1 主弹窗（升级/商店面板）

```lua
--- 弹窗面板：暖奶油底 + 紫色厚描边 + 香蕉纹水印
--- 这是 UI 中最复杂的元素（3-5 层）
function drawPopupPanel(vg, cx, cy, w, h, title)
    local r = 16
    local x = cx - w/2
    local y = cy - h/2
    local borderW = 3.5
    local GT = GameTheme

    -- Layer 1: 柔阴影
    local shadowPaint = nvgBoxGradient(vg,
        x, y + 4, w, h, r, 12,
        nvgRGBA(0, 0, 0, 60), nvgRGBA(0, 0, 0, 0))
    nvgBeginPath(vg)
    nvgRoundedRect(vg, x - 8, y - 4, w + 16, h + 16, r + 4)
    nvgFillPaint(vg, shadowPaint)
    nvgFill(vg)

    -- Layer 2: 暖奶油底
    nvgBeginPath(vg)
    nvgRoundedRect(vg, x, y, w, h, r)
    nvgFillColor(vg, nvgRGBA(250, 240, 214, 255))  -- panelBg
    nvgFill(vg)

    -- Layer 3: 紫色厚描边
    nvgStrokeColor(vg, nvgRGBA(139, 107, 138, 255))  -- panelBorder
    nvgStrokeWidth(vg, borderW)
    nvgStroke(vg)

    -- Layer 4: 香蕉纹水印（低透明度装饰，可选）
    -- 用几个淡黄色弧形表示抽象香蕉纹
    for i = 1, 3 do
        local bx = x + w * 0.2 * i + 20
        local by = y + h * 0.6
        nvgBeginPath(vg)
        nvgArc(vg, bx, by, 30, math.rad(-40), math.rad(220), NVG_CW)
        nvgStrokeColor(vg, nvgRGBA(255, 230, 150, 25))  -- 极淡黄
        nvgStrokeWidth(vg, 8)
        nvgLineCap(vg, NVG_ROUND)
        nvgStroke(vg)
    end

    -- 标题
    nvgFontFace(vg, "display")
    nvgFontSize(vg, 28)
    nvgTextAlign(vg, NVG_ALIGN_CENTER | NVG_ALIGN_TOP)
    nvgFillColor(vg, nvgRGBA(74, 53, 88, 255))  -- textPrimary
    nvgText(vg, cx, y + 16, title)

    -- 关闭按钮（右上角粉红圆形 + 白X）
    drawCloseButton(vg, x + w - 20, y + 20)
end
```

### 4.2 弹窗关闭按钮

```lua
function drawCloseButton(vg, cx, cy)
    local r = 14
    -- 粉红圆底
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy, r)
    nvgFillColor(vg, nvgRGBA(232, 93, 117, 255))
    nvgFill(vg)

    -- 白色 X
    local s = 6
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx - s, cy - s)
    nvgLineTo(vg, cx + s, cy + s)
    nvgMoveTo(vg, cx + s, cy - s)
    nvgLineTo(vg, cx - s, cy + s)
    nvgStrokeColor(vg, nvgRGBA(255, 255, 255, 255))
    nvgStrokeWidth(vg, 2.5)
    nvgLineCap(vg, NVG_ROUND)
    nvgStroke(vg)
end
```

### 4.3 弹窗内按钮（亮绿/金黄）

```lua
--- 弹窗购买/确认按钮（3D 胶囊风格）
function drawPopupButton(vg, x, y, w, h, text, style)
    local baseColor, darkColor
    if style == "green" then
        baseColor = nvgRGBA(108, 198, 68, 255)   -- 亮绿
        darkColor = nvgRGBA(75, 150, 40, 255)
    elseif style == "gold" then
        baseColor = nvgRGBA(255, 215, 0, 255)     -- 金黄
        darkColor = nvgRGBA(200, 165, 0, 255)
    else
        baseColor = nvgRGBA(200, 200, 200, 255)   -- 灰色（禁用）
        darkColor = nvgRGBA(150, 150, 150, 255)
    end

    -- 3D 胶囊按钮（见渲染管线规范 §3.4）
    draw3DButton(vg, x, y, w, h, baseColor, darkColor)

    -- 按钮文字（白色粗体）
    nvgFontFace(vg, "sans")
    nvgFontSize(vg, 20)
    nvgTextAlign(vg, NVG_ALIGN_CENTER | NVG_ALIGN_MIDDLE)
    nvgFillColor(vg, nvgRGBA(255, 255, 255, 255))
    nvgText(vg, x + w/2, y + h/2, text)
end
```

---

## 五、虚拟摇杆

### 5.1 摇杆渲染

```lua
--- 虚拟摇杆（左下角）
--- 外圈：半透明白色大圆
--- 内圈：半透明白色小圆（跟随触摸位移）
function drawJoystick(vg, baseCX, baseCY, stickCX, stickCY, isActive)
    local outerR = 50   -- 外圈半径
    local innerR = 22   -- 内圈半径

    -- 外圈
    nvgBeginPath(vg)
    nvgCircle(vg, baseCX, baseCY, outerR)
    nvgFillColor(vg, nvgRGBA(255, 255, 255, isActive and 50 or 30))
    nvgFill(vg)
    nvgStrokeColor(vg, nvgRGBA(255, 255, 255, isActive and 100 or 50))
    nvgStrokeWidth(vg, 2)
    nvgStroke(vg)

    -- 内圈（跟随手指位移，但限制在外圈内）
    nvgBeginPath(vg)
    nvgCircle(vg, stickCX, stickCY, innerR)
    nvgFillColor(vg, nvgRGBA(255, 255, 255, isActive and 120 or 60))
    nvgFill(vg)
end
```

### 5.2 摇杆输入处理

```lua
-- 摇杆逻辑（在 HandleUpdate 中处理）
local joystick = {
    baseX = 0, baseY = 0,
    stickX = 0, stickY = 0,
    dx = 0, dy = 0,          -- 归一化方向 (-1~1)
    active = false,
    radius = 50,
    touchID = nil,
}

function updateJoystick(touchID, state, screenX, screenY)
    if state == "begin" and screenX < logicalW * 0.4 and screenY > logicalH * 0.5 then
        -- 左下半屏触摸 → 激活摇杆
        joystick.active = true
        joystick.touchID = touchID
        joystick.baseX = screenX
        joystick.baseY = screenY
        joystick.stickX = screenX
        joystick.stickY = screenY
    elseif state == "move" and touchID == joystick.touchID then
        local dx = screenX - joystick.baseX
        local dy = screenY - joystick.baseY
        local dist = math.sqrt(dx * dx + dy * dy)
        if dist > joystick.radius then
            dx = dx / dist * joystick.radius
            dy = dy / dist * joystick.radius
        end
        joystick.stickX = joystick.baseX + dx
        joystick.stickY = joystick.baseY + dy
        joystick.dx = dx / joystick.radius
        joystick.dy = dy / joystick.radius
    elseif state == "end" and touchID == joystick.touchID then
        joystick.active = false
        joystick.touchID = nil
        joystick.dx = 0
        joystick.dy = 0
    end
end
```

---

## 六、文字规范

### 6.1 字号层级

| 层级 | 字号 | 字体 | 用途 |
|------|------|------|------|
| H1 大标题 | 36px | fun（快乐体） | Logo、关卡名、结算标题 |
| H2 标题 | 28px | display（得意黑） | 弹窗标题、功能区标题 |
| H3 副标题 | 22px | sans（普惠体） | 卡片标题、分类名 |
| 正文 | 20px | sans | 说明文字、对话内容 |
| HUD 数字 | 28~32px | impact（标题黑） | 金币、钻石、价格 |
| 按钮文字 | 20px | sans | 按钮内文字 |
| **底线** | **≥ 20px** | — | 任何功能性文字不低于此 |
| 例外 | 14px | sans | 版本号等非交互信息 |

### 6.2 文字颜色

```lua
local TextColors = {
    primary   = nvgRGBA(74, 53, 88, 255),     -- 紫棕色（标题/正文）
    secondary = nvgRGBA(160, 150, 140, 255),   -- 暖灰（次要文字）
    onDark    = nvgRGBA(255, 255, 255, 255),   -- 白色（深色底上）
    accent    = nvgRGBA(255, 215, 0, 255),     -- 金色（奖励数字）
    success   = nvgRGBA(100, 180, 60, 255),    -- 绿色（满足/成功）
    danger    = nvgRGBA(255, 107, 74, 255),    -- 红色（警告）
}
```

---

## 七、交互反馈

### 7.1 按钮三态

| 状态 | 视觉变化 | 参数 |
|------|---------|------|
| normal | 默认样式 | — |
| pressed | 下沉 +1.5px，3D底部条消失 | y += 3, 去掉底色层 |
| disabled | 灰色，alpha 降低 | fillColor=灰, alpha=150 |

```lua
-- pressed 态：主体下移，底部深色条与主体重合
function draw3DButtonPressed(vg, x, y, w, h, baseColor)
    local r = 12
    local darkerColor = darken(baseColor, 0.15)

    -- 只画主体（下移 3px，无底部深色条）
    nvgBeginPath(vg)
    nvgRoundedRect(vg, x, y + 3, w, h, r)
    nvgFillColor(vg, darkerColor)
    nvgFill(vg)
end
```

### 7.2 收集反馈

```lua
-- 金币/物品收集时的飘字反馈
-- "+5" 从收集点向 HUD 飘动
function createCollectFeedback(startX, startY, text, color)
    return {
        x = startX,
        y = startY,
        targetX = hudCoinX,  -- HUD 金币位置
        targetY = hudCoinY,
        text = text,
        color = color,
        alpha = 255,
        timer = 0,
        duration = 0.8,
    }
end
```

---

## 八、安全区域与适配

### 8.1 安全区域

```lua
-- 右上角预留 64x64 空白
local SAFE_TOP = 16
local SAFE_RIGHT = 80     -- 距右侧（大于64安全区）
local SAFE_BOTTOM = 24
local SAFE_LEFT = 16

-- HUD 定位
local hudX = SAFE_LEFT
local hudY = SAFE_TOP
local btnGroupX = logicalW - SAFE_RIGHT
local btnGroupY = SAFE_TOP

-- 摇杆定位
local joystickBaseX = SAFE_LEFT + 70
local joystickBaseY = logicalH - SAFE_BOTTOM - 70
```

### 8.2 弹窗居中

```lua
-- 弹窗基于屏幕中心定位
local screenW = graphics:GetWidth() / graphics:GetDPR()
local screenH = graphics:GetHeight() / graphics:GetDPR()
local panelW = math.min(400, screenW * 0.85)
local panelH = math.min(500, screenH * 0.8)
local panelX = screenW / 2
local panelY = screenH / 2
```

---

*版本: v1.0*
*创建日期: 2026-04-09*
*依据: art-plan UI风格 + design-language + nanovg-技法-03(UI组件) + nanovg-技法-04(游戏风格)*
