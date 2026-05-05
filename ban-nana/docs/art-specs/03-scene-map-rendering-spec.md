# 搬nana 场景与地图渲染规范

> 等距 2.5D 地图、地面瓦片、建筑物、货架、种植槽、机器的 NanoVG 程序化渲染标准。

---

## 一、等距坐标系

### 1.1 等距投影参数

```lua
-- 等距投影：2:1 菱形瓦片
local ISO = {
    TILE_W = 64,     -- 瓦片宽度（像素）
    TILE_H = 32,     -- 瓦片高度（宽的一半）
    TILE_HALF_W = 32,
    TILE_HALF_H = 16,
}
```

### 1.2 世界坐标 ↔ 屏幕坐标转换

```lua
--- 网格坐标(col, row) → 屏幕像素坐标(sx, sy)
--- 瓦片中心点的屏幕位置
function gridToScreen(col, row)
    local sx = (col - row) * ISO.TILE_HALF_W
    local sy = (col + row) * ISO.TILE_HALF_H
    return sx, sy
end

--- 屏幕坐标(sx, sy) → 网格坐标(col, row)
--- 用于鼠标点击拾取
function screenToGrid(sx, sy)
    local col = (sx / ISO.TILE_HALF_W + sy / ISO.TILE_HALF_H) / 2
    local row = (sy / ISO.TILE_HALF_H - sx / ISO.TILE_HALF_W) / 2
    return col, row
end
```

### 1.3 深度排序

```lua
-- 等距视角深度排序：按 (row + col) 升序绘制
-- 相同深度时：地面 < 建筑 < 角色 < 特效
function depthSort(entities)
    table.sort(entities, function(a, b)
        local depthA = a.row + a.col
        local depthB = b.row + b.col
        if depthA == depthB then
            return a.layerPriority < b.layerPriority
        end
        return depthA < depthB
    end)
end

-- layerPriority 定义
local LAYER_GROUND   = 0
local LAYER_BUILDING = 1
local LAYER_ITEM     = 2
local LAYER_ANIMAL   = 3
local LAYER_NPC      = 4
local LAYER_PLAYER   = 5
local LAYER_EFFECT   = 6
```

---

## 二、地面瓦片渲染

### 2.1 瓦片类型与配色

```lua
local TileColors = {
    -- 商店区（米黄色系）
    shop_floor = {
        fill  = nvgRGBA(245, 230, 200, 255),  -- 暖沙米
        shade = nvgRGBA(230, 215, 185, 255),  -- 底部暗化
        edge  = nvgRGBA(210, 195, 165, 80),   -- 边缘线（极淡）
    },
    -- 农场区（绿色系）
    farm_grass = {
        fill  = nvgRGBA(126, 200, 80, 255),   -- 明快草绿
        shade = nvgRGBA(100, 170, 60, 255),   -- 暗化
        edge  = nvgRGBA(80, 140, 40, 60),
    },
    -- 道路/通道
    path = {
        fill  = nvgRGBA(235, 220, 190, 255),  -- 浅沙色
        shade = nvgRGBA(215, 200, 170, 255),
        edge  = nvgRGBA(195, 180, 150, 60),
    },
    -- 泥土/种植区
    soil = {
        fill  = nvgRGBA(160, 120, 70, 255),   -- 泥土棕
        shade = nvgRGBA(139, 111, 71, 255),
        edge  = nvgRGBA(110, 85, 50, 80),
    },
    -- 解锁区（暗化遮罩）
    locked = {
        fill  = nvgRGBA(80, 80, 80, 150),     -- 半透明灰
    },
}
```

### 2.2 菱形瓦片绘制

```lua
--- 绘制单个等距菱形瓦片
function drawIsoTile(vg, sx, sy, tileColor)
    local hw = ISO.TILE_HALF_W
    local hh = ISO.TILE_HALF_H

    -- 菱形路径
    nvgBeginPath(vg)
    nvgMoveTo(vg, sx, sy - hh)         -- 上顶点
    nvgLineTo(vg, sx + hw, sy)         -- 右顶点
    nvgLineTo(vg, sx, sy + hh)         -- 下顶点
    nvgLineTo(vg, sx - hw, sy)         -- 左顶点
    nvgClosePath(vg)

    -- 填充（带微渐变增加体积感）
    local paint = nvgLinearGradient(vg,
        sx, sy - hh,
        sx, sy + hh,
        tileColor.fill,
        tileColor.shade
    )
    nvgFillPaint(vg, paint)
    nvgFill(vg)

    -- 边缘线（极淡，仅分隔用）
    if tileColor.edge then
        nvgStrokeColor(vg, tileColor.edge)
        nvgStrokeWidth(vg, 0.5)
        nvgStroke(vg)
    end
end
```

### 2.3 区域过渡

```lua
--- 商店区与农场区之间的渐变过渡带
--- 不用硬线分割！用 2~3 行渐变瓦片
function drawTransitionRow(vg, startCol, endCol, row, fromColor, toColor)
    for col = startCol, endCol do
        local sx, sy = gridToScreen(col, row)
        local t = (col - startCol) / (endCol - startCol)  -- 0→1 插值

        local blended = {
            fill = lerpColor(fromColor.fill, toColor.fill, t),
            shade = lerpColor(fromColor.shade, toColor.shade, t),
        }
        drawIsoTile(vg, sx, sy, blended)
    end
end

function lerpColor(c1, c2, t)
    -- 颜色线性插值
    return nvgRGBA(
        c1.r + (c2.r - c1.r) * t,
        c1.g + (c2.g - c1.g) * t,
        c1.b + (c2.b - c1.b) * t,
        c1.a + (c2.a - c1.a) * t
    )
end
```

---

## 三、建筑物渲染规范

### 3.1 种植槽

```lua
--- 种植槽：泥土色菱形区域 + 粉紫边框
--- 4 格种植位，2×2 网格排列
function drawPlantingSlot(vg, sx, sy, slotData)
    local hw = ISO.TILE_HALF_W * 2  -- 占 2×2 瓦片
    local hh = ISO.TILE_HALF_H * 2

    -- 泥土底色
    nvgBeginPath(vg)
    nvgMoveTo(vg, sx, sy - hh)
    nvgLineTo(vg, sx + hw, sy)
    nvgLineTo(vg, sx, sy + hh)
    nvgLineTo(vg, sx - hw, sy)
    nvgClosePath(vg)
    nvgFillColor(vg, TileColors.soil.fill)
    nvgFill(vg)

    -- 粉紫边框（搬nana家具标志色）
    nvgStrokeColor(vg, nvgRGBA(200, 137, 154, 200))
    nvgStrokeWidth(vg, 2.0)
    nvgStroke(vg)

    -- 种植位内的作物
    for i, crop in ipairs(slotData.crops) do
        local cx, cy = getSubSlotPosition(sx, sy, i)
        drawCrop(vg, cx, cy, crop)
    end
end
```

### 3.2 作物生长阶段

```lua
-- 作物生长 4 阶段视觉
local CropStages = {
    -- Stage 0: 刚种下（小苗）
    seed = function(vg, cx, cy)
        -- 小绿点
        nvgBeginPath(vg)
        nvgCircle(vg, cx, cy, 3)
        nvgFillColor(vg, nvgRGBA(100, 180, 60, 255))
        nvgFill(vg)
    end,

    -- Stage 1: 生长中（中苗）
    growing = function(vg, cx, cy)
        -- 茎 + 小叶子
        nvgBeginPath(vg)
        nvgMoveTo(vg, cx, cy)
        nvgLineTo(vg, cx, cy - 10)
        nvgStrokeColor(vg, nvgRGBA(80, 160, 50, 255))
        nvgStrokeWidth(vg, 2)
        nvgStroke(vg)
        -- 小叶子
        nvgBeginPath(vg)
        nvgEllipse(vg, cx + 4, cy - 8, 5, 3)
        nvgFillColor(vg, nvgRGBA(100, 190, 60, 255))
        nvgFill(vg)
    end,

    -- Stage 2: 接近成熟
    almost = function(vg, cx, cy)
        -- 更大的茎 + 叶子 + 果实轮廓
        -- （类似 growing 但更大）
    end,

    -- Stage 3: 成熟可收割（带闪光提示）
    ready = function(vg, cx, cy, itemType)
        -- 完整作物 + 金色闪光粒子
        drawItemIcon(vg, cx, cy - 12, 10, itemType)
        -- 闪光效果
        drawReadySparkle(vg, cx, cy - 12)
    end,
}
```

### 3.3 货架

```lua
--- 木质货架：深棕三层阶梯矩形
--- 等距视角下呈现为梯形堆叠
function drawShelf(vg, sx, sy, shelfData)
    local w = 50  -- 货架宽度
    local h = 40  -- 货架高度
    local shelfColor = nvgRGBA(139, 111, 71, 255)    -- 泥土棕
    local shelfDark  = nvgRGBA(100, 75, 45, 255)     -- 暗部

    -- 底层（最宽）
    drawShelfLayer(vg, sx, sy, w, 12, shelfColor, shelfDark)
    -- 中层
    drawShelfLayer(vg, sx, sy - 14, w - 6, 12, shelfColor, shelfDark)
    -- 顶层
    drawShelfLayer(vg, sx, sy - 28, w - 12, 12, shelfColor, shelfDark)

    -- 货架上的商品
    for i, item in ipairs(shelfData.items) do
        local ix, iy = getShelfItemPos(sx, sy, i)
        drawItemIcon(vg, ix, iy, 8, item.type)
    end

    -- 价格标签（白底 + 数字）
    if shelfData.price then
        drawPriceTag(vg, sx, sy - h - 8, shelfData.price)
    end
end

function drawShelfLayer(vg, cx, y, w, h, col, darkCol)
    -- 顶面（等距平行四边形）
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx - w/2, y)
    nvgLineTo(vg, cx, y - h/2)
    nvgLineTo(vg, cx + w/2, y)
    nvgLineTo(vg, cx, y + h/2)
    nvgClosePath(vg)
    nvgFillColor(vg, col)
    nvgFill(vg)

    -- 前面（矩形）
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx - w/2, y)
    nvgLineTo(vg, cx, y + h/2)
    nvgLineTo(vg, cx, y + h/2 + 6)
    nvgLineTo(vg, cx - w/2, y + 6)
    nvgClosePath(vg)
    nvgFillColor(vg, darkCol)
    nvgFill(vg)
end
```

### 3.4 收银台

```lua
--- 收银台：砖墙底座 + 台面
function drawRegister(vg, sx, sy)
    -- 底座（砖色矩形，等距视角）
    local baseColor = nvgRGBA(180, 140, 100, 255)
    local topColor  = nvgRGBA(200, 160, 120, 255)

    -- 前面
    nvgBeginPath(vg)
    nvgRect(vg, sx - 20, sy - 10, 40, 20)
    nvgFillColor(vg, baseColor)
    nvgFill(vg)

    -- 台面
    nvgBeginPath(vg)
    nvgMoveTo(vg, sx - 22, sy - 10)
    nvgLineTo(vg, sx, sy - 18)
    nvgLineTo(vg, sx + 22, sy - 10)
    nvgLineTo(vg, sx, sy - 2)
    nvgClosePath(vg)
    nvgFillColor(vg, topColor)
    nvgFill(vg)

    -- 台面上的钞票堆（如有）
    -- 钞票用多个小矩形随机旋转散落
end
```

### 3.5 加工机器

```lua
--- 微波炉（玉米→爆米花）
function drawMicrowave(vg, sx, sy, state)
    local bodyColor = nvgRGBA(220, 220, 230, 255)  -- 银灰色
    local doorColor = nvgRGBA(180, 200, 220, 255)  -- 浅蓝玻璃门

    -- 机身（等距长方体）
    drawIsoBox(vg, sx, sy, 30, 20, 22, bodyColor)

    -- 玻璃门（前面中央圆角矩形）
    nvgBeginPath(vg)
    nvgRoundedRect(vg, sx - 10, sy - 16, 20, 14, 3)
    nvgFillColor(vg, doorColor)
    nvgFill(vg)

    -- 状态特效
    if state == "working" then
        -- 内部发光（橙黄色）
        nvgBeginPath(vg)
        nvgRoundedRect(vg, sx - 8, sy - 14, 16, 10, 2)
        nvgFillColor(vg, nvgRGBA(255, 200, 50, 100))
        nvgFill(vg)
    elseif state == "broken" then
        -- 冒烟（灰色圆上浮）
        drawSmoke(vg, sx, sy - 24)
    end
end

--- 酸奶机（香蕉→酸奶）
function drawYogurtMachine(vg, sx, sy, state)
    local bodyColor = nvgRGBA(255, 200, 210, 255)  -- 粉色机身

    -- 底座（矮胖等距长方体）
    drawIsoBox(vg, sx, sy, 26, 24, 18, bodyColor)

    -- 透明杯壁（上半部分椭圆）
    nvgBeginPath(vg)
    nvgEllipse(vg, sx, sy - 20, 10, 14)
    nvgFillColor(vg, nvgRGBA(255, 255, 255, 120))
    nvgFill(vg)
    nvgStrokeColor(vg, nvgRGBA(200, 200, 200, 150))
    nvgStrokeWidth(vg, 1.5)
    nvgStroke(vg)

    -- 内容物（搅拌中的酸奶）
    if state == "working" then
        nvgBeginPath(vg)
        nvgEllipse(vg, sx, sy - 18, 8, 10)
        nvgFillColor(vg, nvgRGBA(255, 230, 200, 200))
        nvgFill(vg)
    end
end
```

---

## 四、场景装饰元素

### 4.1 围栏

```lua
--- 木栅栏：沿瓦片边缘的一系列短竖桩
function drawFence(vg, startSX, startSY, endSX, endSY, posts)
    local fenceColor = nvgRGBA(160, 120, 70, 255)
    local darkColor  = nvgRGBA(120, 85, 45, 255)

    -- 横杆
    nvgBeginPath(vg)
    nvgMoveTo(vg, startSX, startSY - 8)
    nvgLineTo(vg, endSX, endSY - 8)
    nvgStrokeColor(vg, fenceColor)
    nvgStrokeWidth(vg, 3)
    nvgStroke(vg)

    nvgBeginPath(vg)
    nvgMoveTo(vg, startSX, startSY - 16)
    nvgLineTo(vg, endSX, endSY - 16)
    nvgStroke(vg)

    -- 竖桩
    for i = 0, posts do
        local t = i / posts
        local px = startSX + (endSX - startSX) * t
        local py = startSY + (endSY - startSY) * t
        nvgBeginPath(vg)
        nvgRoundedRect(vg, px - 2, py - 20, 4, 20, 1)
        nvgFillColor(vg, fenceColor)
        nvgFill(vg)
    end
end
```

### 4.2 香蕉树（完整树木渲染）

```lua
--- 香蕉树：棕色树干 + 绿色叶冠 + 黄色香蕉串
function drawBananaTree(vg, cx, groundY, growth)
    -- growth: 0.0 ~ 1.0

    local trunkH = 30 * growth
    local trunkW = 6
    local leafR = 20 * growth
    local topY = groundY - trunkH

    -- 投地阴影
    drawGroundShadow(vg, cx, groundY, 14 * growth, 5, 80)

    -- 树干（棕色矩形，微弯曲）
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx - trunkW/2, groundY)
    nvgLineTo(vg, cx - trunkW/2 - 1, topY)
    nvgLineTo(vg, cx + trunkW/2 + 1, topY)
    nvgLineTo(vg, cx + trunkW/2, groundY)
    nvgClosePath(vg)
    nvgFillColor(vg, nvgRGBA(139, 111, 71, 255))
    nvgFill(vg)

    -- 叶冠（多叶片贝塞尔）
    if growth > 0.3 then
        drawCanopy(vg, cx, topY, leafR)
    end

    -- 香蕉串（成熟时）
    if growth >= 1.0 then
        drawBananaBunch(vg, cx + 8, topY + 6)
    end
end

--- 叶冠：9 叶片贝塞尔拼合
function drawCanopy(vg, cx, cy, r)
    nvgBeginPath(vg)
    local lobes = 7
    for i = 0, lobes - 1 do
        local angle = (i / lobes) * math.pi * 2 - math.pi / 2
        local nextAngle = ((i + 1) / lobes) * math.pi * 2 - math.pi / 2
        local midAngle = (angle + nextAngle) / 2

        local px = cx + math.cos(angle) * r * 0.3
        local py = cy + math.sin(angle) * r * 0.3
        local cpx = cx + math.cos(midAngle) * r * 1.2
        local cpy = cy + math.sin(midAngle) * r * 1.2
        local nx = cx + math.cos(nextAngle) * r * 0.3
        local ny = cy + math.sin(nextAngle) * r * 0.3

        if i == 0 then
            nvgMoveTo(vg, px, py)
        end
        nvgQuadTo(vg, cpx, cpy, nx, ny)
    end
    nvgClosePath(vg)

    -- 渐变填充（顶亮底暗）
    local paint = nvgLinearGradient(vg,
        cx, cy - r, cx, cy + r,
        nvgRGBA(100, 200, 60, 255),
        nvgRGBA(60, 150, 35, 255)
    )
    nvgFillPaint(vg, paint)
    nvgFill(vg)

    -- 顶部高光
    drawTopHighlight(vg, cx, cy, r * 0.6, r * 0.4, 80)
end
```

### 4.3 草丛 & 花朵装饰

```lua
--- 小草丛（地面装饰 Layer 2）
function drawGrassTuft(vg, cx, cy, variant)
    local colors = {
        nvgRGBA(90, 180, 50, 200),
        nvgRGBA(110, 200, 70, 200),
        nvgRGBA(80, 160, 45, 200),
    }
    local col = colors[(variant % 3) + 1]

    nvgBeginPath(vg)
    nvgMoveTo(vg, cx - 4, cy)
    nvgQuadTo(vg, cx - 5, cy - 8, cx - 2, cy - 10)
    nvgQuadTo(vg, cx, cy - 6, cx, cy)
    nvgQuadTo(vg, cx, cy - 8, cx + 3, cy - 11)
    nvgQuadTo(vg, cx + 5, cy - 7, cx + 4, cy)
    nvgClosePath(vg)
    nvgFillColor(vg, col)
    nvgFill(vg)
end

--- 小花朵（地面装饰）
function drawFlower(vg, cx, cy, petalColor)
    -- 5 花瓣
    for i = 0, 4 do
        local angle = (i / 5) * math.pi * 2
        local px = cx + math.cos(angle) * 4
        local py = cy + math.sin(angle) * 4
        nvgBeginPath(vg)
        nvgCircle(vg, px, py, 2.5)
        nvgFillColor(vg, petalColor)
        nvgFill(vg)
    end
    -- 花心
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy, 2)
    nvgFillColor(vg, nvgRGBA(255, 220, 50, 255))
    nvgFill(vg)
end
```

---

## 五、摄像机系统

### 5.1 平滑跟随

```lua
-- 指数衰减插值 + 死区 + 边界限制
local camera = {
    x = 0, y = 0,
    smoothing = 5.0,    -- 跟随速度（越大越快）
    deadZone = 30,      -- 死区半径（像素）
}

function updateCamera(dt, targetX, targetY)
    local dx = targetX - camera.x
    local dy = targetY - camera.y
    local dist = math.sqrt(dx * dx + dy * dy)

    -- 死区内不移动
    if dist > camera.deadZone then
        local factor = 1 - math.exp(-camera.smoothing * dt)
        camera.x = camera.x + dx * factor
        camera.y = camera.y + dy * factor
    end

    -- 边界限制
    camera.x = math.max(MAP_LEFT + halfScreenW, math.min(MAP_RIGHT - halfScreenW, camera.x))
    camera.y = math.max(MAP_TOP + halfScreenH, math.min(MAP_BOTTOM - halfScreenH, camera.y))
end
```

### 5.2 世界空间 ↔ 屏幕空间

```lua
-- NanoVG 渲染时的坐标变换
-- 世界空间内容：nvgTranslate(-camera.x + halfScreenW, -camera.y + halfScreenH)
-- HUD/UI：在 nvgRestore 之后，使用屏幕坐标直接绘制
```

---

## 六、解锁区域遮罩

```lua
--- 未解锁区域：半透明灰色覆盖 + 锁图标 + 价格气泡
function drawLockedArea(vg, sx, sy, tilesW, tilesH, price)
    local hw = tilesW * ISO.TILE_HALF_W
    local hh = tilesH * ISO.TILE_HALF_H

    -- 半透明遮罩（菱形区域）
    nvgBeginPath(vg)
    nvgMoveTo(vg, sx, sy - hh)
    nvgLineTo(vg, sx + hw, sy)
    nvgLineTo(vg, sx, sy + hh)
    nvgLineTo(vg, sx - hw, sy)
    nvgClosePath(vg)
    nvgFillColor(vg, nvgRGBA(80, 80, 80, 120))
    nvgFill(vg)

    -- 虚线边框
    nvgStrokeColor(vg, nvgRGBA(255, 255, 255, 150))
    nvgStrokeWidth(vg, 1.5)
    nvgStroke(vg)

    -- 价格气泡（白底 + 金币图标 + 价格数字）
    drawPriceBubble(vg, sx, sy - 20, price)
end
```

---

*版本: v1.0*
*创建日期: 2026-04-09*
*依据: game-brief 地图架构 + art-plan 场景渲染分工 + nanovg-技法-04/05*
