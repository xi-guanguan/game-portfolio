-- ============================================================================
-- CrossMapRenderer.lua — 十字形战场底图渲染
-- 绘制：十字地面瓦片(L0) + 臂通道(L1) + 围墙 + 方向木桩 + 视口管理
-- 瓦片集逐格铺设(v2纹理) + NanoVG叠加效果（双管齐下）
-- ============================================================================

local RC = require("rendering.RenderConfig")
local MA = require("rendering.MechanismAdapter")

local CMR = {}

-- ============================================================================
-- 纹理瓦片集资源 — 仅 v2 暖色调纹理，按类型分组
-- 每组第 1 张为基础纹理（高权重），其余为变体（低权重点缀）
-- ============================================================================

local TEX_POOLS = {
    center = {
        "image/tile_center_v2_20260413103537.png",   -- base: 暖灰三角
        "image/tile_center_v2_20260413103340.png",   -- variant: 灰色星形
        "image/tile_center_v2_20260413102309.png",   -- variant: 暖色几何
    },
    analysts = {
        "image/tile_analysts_v2_20260413103659.png",  -- base
        "image/tile_analysts_v2_20260413102653.png",  -- variant
        "image/tile_analysts_v2_20260413102819.png",  -- variant
    },
    diplomats = {
        "image/tile_diplomats_v2_20260413103731.png",  -- base
        "image/tile_diplomats_v2_20260413102322.png",  -- variant
    },
    explorers = {
        "image/tile_explorers_v2_20260413104400.png",  -- base
        "image/tile_explorers_v2_20260413104155.png",  -- variant
        "image/tile_explorers_v2_20260413102321.png",  -- variant
    },
    sentinels = {
        "image/tile_sentinels_v2_20260413103811.png",  -- base
        "image/tile_sentinels_v2_20260413102307.png",  -- variant
    },
}

--- 方向 → 纹理池key映射
local DIR_TO_TEX = {
    north = "analysts",
    south = "diplomats",
    west  = "sentinels",
    east  = "explorers",
}

---@type table<string, integer[]>  纹理句柄缓存（每组一个数组）
local texHandlePools_ = {}
local texLoaded_ = false

-- 美术素材句柄（雾气/围墙/火把/水晶/装饰）
local artHandles_ = {
    fog       = 0,   -- image/map/fog_cloud.png
    wallTile  = 0,   -- image/map/wall_tile.png
    wallTorch = 0,   -- image/map/wall_torch.png
    stakeGate = 0,   -- image/map/stake_gate.png
    crystal   = 0,   -- image/map/personality_crystal.png
    decor     = 0,   -- image/map/ground_decor.png
}
local artLoaded_ = false

--- 加载所有纹理（只调用一次）
---@param nvg NVGContextWrapper
local function ensureTextures(nvg)
    if texLoaded_ then return end
    texLoaded_ = true
    local total = 0
    for group, paths in pairs(TEX_POOLS) do
        texHandlePools_[group] = {}
        for _, path in ipairs(paths) do
            local handle = nvgCreateImage(nvg, path, 0)
            if handle and handle > 0 then
                table.insert(texHandlePools_[group], handle)
                total = total + 1
            else
                print(string.format("[CMR] WARNING: Failed to load texture: %s", path))
            end
        end
    end
    local groupCount = 0
    for _ in pairs(texHandlePools_) do groupCount = groupCount + 1 end
    print(string.format("[CMR] Tileset loaded: %d textures in %d groups", total, groupCount))

    -- 加载美术素材
    if not artLoaded_ then
        artLoaded_ = true
        local artFiles = {
            { key = "fog",       path = "image/map/fog_cloud.png" },
            { key = "wallTile",  path = "image/map/wall_tile.png" },
            { key = "wallTorch", path = "image/map/wall_torch.png" },
            { key = "stakeGate", path = "image/map/stake_gate.png" },
            { key = "crystal",   path = "image/map/personality_crystal.png" },
            { key = "decor",     path = "image/map/ground_decor.png" },
        }
        local loaded = 0
        for _, af in ipairs(artFiles) do
            local h = nvgCreateImage(nvg, af.path, 0)
            if h and h > 0 then
                artHandles_[af.key] = h
                loaded = loaded + 1
            else
                print(string.format("[CMR] WARNING: Failed to load art asset: %s", af.path))
            end
        end
        print(string.format("[CMR] Art assets loaded: %d/%d", loaded, #artFiles))
    end
end

local BASE_WEIGHT = 70  -- 基础纹理权重(百分比)

--- 加权确定性哈希：70%概率选基础纹理(index 1)，30%均分给变体
--- 避免相邻格子色差过大的斑点问题
---@param col number 列号
---@param row number 行号
---@param poolSize number 池大小
---@return number 1-based索引
local function tileHash(col, row, poolSize)
    if poolSize <= 1 then return 1 end
    -- 确定性散列 → 0..99
    local h = (col * 7 + row * 13 + col * row * 3 + 17) % 100
    if h < BASE_WEIGHT then
        return 1  -- 基础纹理（色调最稳定）
    else
        -- 变体纹理（index 2+）
        local variantCount = poolSize - 1
        local variantIdx = ((col * 11 + row * 23 + 7) % variantCount) + 2
        return variantIdx
    end
end

-- ============================================================================
-- 视口（Viewport）
-- ============================================================================
local ZOOM_DEFAULT = 1.5
local ZOOM_MIN    = 0.8
local ZOOM_MAX    = 3.0
local ZOOM_SPEED  = 8.0   -- 平滑插值速度（越大越快趋近目标）

local vp_ = {
    ox   = 0,             -- 视口偏移 X（地图坐标系，左上角）
    oy   = 0,             -- 视口偏移 Y
    zoom = ZOOM_DEFAULT,  -- 缩放倍率（当前实际值）
    targetZoom = ZOOM_DEFAULT,  -- 缩放目标值（平滑插值用）
}

--- 将视口居中到地图中央
---@param canvasW number 画布宽度（游戏区域）
---@param canvasH number 画布高度（游戏区域）
function CMR.centerViewport(canvasW, canvasH)
    local visW = canvasW / vp_.zoom
    local visH = canvasH / vp_.zoom
    vp_.ox = RC.MAP.TOTAL_W / 2 - visW / 2
    vp_.oy = RC.MAP.TOTAL_H / 2 - visH / 2
end

--- 平移视口（供触摸拖拽调用，dx/dy 是屏幕像素）
---@param dx number
---@param dy number
---@param canvasW number|nil 画布宽度
---@param canvasH number|nil 画布高度
function CMR.panViewport(dx, dy, canvasW, canvasH)
    vp_.ox = vp_.ox + dx / vp_.zoom
    vp_.oy = vp_.oy + dy / vp_.zoom
    CMR.clampViewport(canvasW, canvasH)
end

--- 设置缩放目标，保持 focusX/focusY（屏幕坐标）对应的地图位置不变
--- 实际缩放值通过 updateZoom(dt) 平滑插值趋近目标
---@param newZoom number
---@param focusX number 焦点屏幕 X（相对画布左上角）
---@param focusY number 焦点屏幕 Y（相对画布左上角）
---@param canvasW number
---@param canvasH number
function CMR.setZoom(newZoom, focusX, focusY, canvasW, canvasH)
    newZoom = math.max(ZOOM_MIN, math.min(ZOOM_MAX, newZoom))
    vp_.targetZoom = newZoom
    -- 记录焦点（每次输入都更新，供 updateZoom 使用）
    vp_.focusX = focusX
    vp_.focusY = focusY
    vp_.focusCanvasW = canvasW
    vp_.focusCanvasH = canvasH
end

--- 每帧更新缩放：平滑插值趋近 targetZoom
---@param dt number
function CMR.updateZoom(dt)
    local target = vp_.targetZoom
    local cur = vp_.zoom
    if math.abs(target - cur) < 0.001 then
        if cur ~= target then
            vp_.zoom = target
        end
        return
    end
    -- 指数衰减平滑
    local t = 1 - math.exp(-ZOOM_SPEED * dt)
    local newZoom = cur + (target - cur) * t

    -- 以焦点为中心缩放
    local fx = vp_.focusX or 0
    local fy = vp_.focusY or 0
    local mapFocusX = vp_.ox + fx / cur
    local mapFocusY = vp_.oy + fy / cur
    vp_.zoom = newZoom
    vp_.ox = mapFocusX - fx / newZoom
    vp_.oy = mapFocusY - fy / newZoom

    CMR.clampViewport(vp_.focusCanvasW, vp_.focusCanvasH)
end

--- 获取当前缩放值
---@return number zoom
function CMR.getZoom()
    return vp_.zoom
end

--- 钳制视口不超出地图范围
---@param canvasW number|nil 画布宽度
---@param canvasH number|nil 画布高度
function CMR.clampViewport(canvasW, canvasH)
    local padding = 60
    local maxOx = RC.MAP.TOTAL_W - padding
    local maxOy = RC.MAP.TOTAL_H - padding
    if canvasW and canvasW > 0 then
        local visW = canvasW / vp_.zoom
        local visH = canvasH / vp_.zoom
        maxOx = RC.MAP.TOTAL_W - visW + padding
        maxOy = RC.MAP.TOTAL_H - visH + padding
    end
    vp_.ox = math.max(-padding, math.min(maxOx, vp_.ox))
    vp_.oy = math.max(-padding, math.min(maxOy, vp_.oy))
end

--- 获取当前视口偏移
---@return number ox, number oy
function CMR.getViewportOffset()
    return vp_.ox, vp_.oy
end

--- 地图坐标 → 屏幕坐标（含 zoom）
---@param mapX number
---@param mapY number
---@param canvasX number 画布左上角屏幕 X
---@param canvasY number 画布左上角屏幕 Y
---@return number screenX, number screenY
function CMR.mapToScreen(mapX, mapY, canvasX, canvasY)
    return canvasX + (mapX - vp_.ox) * vp_.zoom,
           canvasY + (mapY - vp_.oy) * vp_.zoom
end

--- 屏幕坐标 → 地图坐标（含 zoom）
---@param screenX number
---@param screenY number
---@param canvasX number
---@param canvasY number
---@return number mapX, number mapY
function CMR.screenToMap(screenX, screenY, canvasX, canvasY)
    return vp_.ox + (screenX - canvasX) / vp_.zoom,
           vp_.oy + (screenY - canvasY) / vp_.zoom
end

-- ============================================================================
-- 十字形区域判定
-- ============================================================================

--- 判断地图坐标是否在十字形区域内
---@param mx number 地图 X
---@param my number 地图 Y
---@return boolean
local function isInCross(mx, my)
    local cs = RC.MAP.CENTER_SIZE
    local aw = RC.MAP.ARM_WIDTH
    local hw = RC.MAP.TOTAL_W / 2
    local hh = RC.MAP.TOTAL_H / 2

    -- 中央区域
    if mx >= hw - cs / 2 and mx <= hw + cs / 2
       and my >= hh - cs / 2 and my <= hh + cs / 2 then
        return true
    end
    -- 北臂
    if mx >= hw - aw / 2 and mx <= hw + aw / 2
       and my >= 0 and my <= hh - cs / 2 then
        return true
    end
    -- 南臂
    if mx >= hw - aw / 2 and mx <= hw + aw / 2
       and my >= hh + cs / 2 and my <= RC.MAP.TOTAL_H then
        return true
    end
    -- 西臂
    if mx >= 0 and mx <= hw - cs / 2
       and my >= hh - aw / 2 and my <= hh + aw / 2 then
        return true
    end
    -- 东臂
    if mx >= hw + cs / 2 and mx <= RC.MAP.TOTAL_W
       and my >= hh - aw / 2 and my <= hh + aw / 2 then
        return true
    end
    return false
end

CMR.isInCross = isInCross

-- ============================================================================
-- NanoVG 叠加效果（纹理之上的视觉增强层）
-- ============================================================================

--- 用瓦片集逐格填充矩形区域（每个 36×36 单元格独立贴图，加权选取）
---@param nvg NVGContextWrapper
---@param texKey string 纹理池key（center/analysts/...）
---@param x number 区域左上角X
---@param y number 区域左上角Y
---@param w number 区域宽度
---@param h number 区域高度
local function fillWithTiles(nvg, texKey, x, y, w, h)
    local pool = texHandlePools_[texKey]
    if not pool or #pool == 0 then
        -- fallback：纯色填充
        local col = RC.COLORS.TILE_CENTER
        nvgBeginPath(nvg)
        nvgRect(nvg, x, y, w, h)
        nvgFillColor(nvg, nvgRGBA(col[1], col[2], col[3], col[4]))
        nvgFill(nvg)
        return
    end

    local ts = RC.MAP.TILE_SIZE
    local poolSize = #pool

    local cols = math.ceil(w / ts)
    local rows = math.ceil(h / ts)

    -- 裁剪到区域内
    nvgSave(nvg)
    nvgIntersectScissor(nvg, x, y, w, h)

    for r = 0, rows - 1 do
        for c = 0, cols - 1 do
            local tx = x + c * ts
            local ty = y + r * ts
            local tw = math.min(ts, x + w - tx)
            local th = math.min(ts, y + h - ty)
            if tw > 0 and th > 0 then
                -- 加权选取：70%基础纹理 + 30%变体
                local idx = tileHash(c, r, poolSize)
                local handle = pool[idx]
                -- 每个瓦片独立填充（单格大小 = 纹理图案大小）
                local paint = nvgImagePattern(nvg, tx, ty, ts, ts, 0, handle, 1.0)
                nvgBeginPath(nvg)
                nvgRect(nvg, tx, ty, tw, th)
                nvgFillPaint(nvg, paint)
                nvgFill(nvg)
            end
        end
    end

    nvgRestore(nvg)
end

--- 在矩形区域上叠加微弱网格线（单次 batched 路径）
---@param nvg NVGContextWrapper
---@param x number
---@param y number
---@param w number
---@param h number
---@param ts number     网格间距
---@param color table   {r,g,b,a}
---@param lineW number  线宽
local function drawGridOverlay(nvg, x, y, w, h, ts, color, lineW)
    nvgBeginPath(nvg)
    local cols = math.ceil(w / ts)
    for i = 0, cols do
        local lx = x + i * ts
        if lx <= x + w + 0.5 then
            nvgMoveTo(nvg, lx, y)
            nvgLineTo(nvg, lx, y + h)
        end
    end
    local rows = math.ceil(h / ts)
    for j = 0, rows do
        local ly = y + j * ts
        if ly <= y + h + 0.5 then
            nvgMoveTo(nvg, x, ly)
            nvgLineTo(nvg, x + w, ly)
        end
    end
    nvgStrokeColor(nvg, nvgRGBA(color[1], color[2], color[3], color[4]))
    nvgStrokeWidth(nvg, lineW)
    nvgStroke(nvg)
end

--- 绘制区域内侧阴影（四边渐暗，产生凹陷立体感）
---@param nvg NVGContextWrapper
---@param x number
---@param y number
---@param w number
---@param h number
---@param depth number 阴影深度(px)
---@param alpha number 最深处透明度(0~255)
local function drawInnerShadow(nvg, x, y, w, h, depth, alpha)
    -- 上边阴影
    local paintT = nvgLinearGradient(nvg, x, y, x, y + depth,
        nvgRGBA(0, 0, 0, alpha), nvgRGBA(0, 0, 0, 0))
    nvgBeginPath(nvg)
    nvgRect(nvg, x, y, w, depth)
    nvgFillPaint(nvg, paintT)
    nvgFill(nvg)

    -- 下边阴影
    local paintB = nvgLinearGradient(nvg, x, y + h, x, y + h - depth,
        nvgRGBA(0, 0, 0, alpha), nvgRGBA(0, 0, 0, 0))
    nvgBeginPath(nvg)
    nvgRect(nvg, x, y + h - depth, w, depth)
    nvgFillPaint(nvg, paintB)
    nvgFill(nvg)

    -- 左边阴影
    local paintL = nvgLinearGradient(nvg, x, y, x + depth, y,
        nvgRGBA(0, 0, 0, alpha), nvgRGBA(0, 0, 0, 0))
    nvgBeginPath(nvg)
    nvgRect(nvg, x, y, depth, h)
    nvgFillPaint(nvg, paintL)
    nvgFill(nvg)

    -- 右边阴影
    local paintR = nvgLinearGradient(nvg, x + w, y, x + w - depth, y,
        nvgRGBA(0, 0, 0, alpha), nvgRGBA(0, 0, 0, 0))
    nvgBeginPath(nvg)
    nvgRect(nvg, x + w - depth, y, depth, h)
    nvgFillPaint(nvg, paintR)
    nvgFill(nvg)
end

--- 绘制走廊内侧厚墙（深色石基 + 色组色带 + 内侧高光）
--- 替代旧的 drawColorGroupEdge（3px 细边不可见）
---@param nvg NVGContextWrapper
---@param arm table {x,y,w,h}
---@param dir string "north"|"south"|"east"|"west"
---@param gc table {r,g,b} 色组颜色
local function drawCorridorWalls(nvg, arm, dir, gc)
    local wallW = 8            -- 墙壁总厚度
    local stripeW = 3          -- 色组色带宽度
    local sR, sG, sB = 50, 45, 38  -- 石墙深暖灰

    if dir == "north" or dir == "south" then
        -- ==== 左墙 ====
        -- 石墙底
        nvgBeginPath(nvg)
        nvgRect(nvg, arm.x, arm.y, wallW, arm.h)
        nvgFillColor(nvg, nvgRGBA(sR, sG, sB, 170))
        nvgFill(nvg)
        -- 色组色带（紧贴走廊内侧）
        nvgBeginPath(nvg)
        nvgRect(nvg, arm.x + wallW - stripeW, arm.y, stripeW, arm.h)
        nvgFillColor(nvg, nvgRGBA(gc[1], gc[2], gc[3], 140))
        nvgFill(nvg)
        -- 内侧高光线（1px 亮边，分隔墙与地面）
        nvgBeginPath(nvg)
        nvgRect(nvg, arm.x + wallW, arm.y, 1, arm.h)
        nvgFillColor(nvg, nvgRGBA(255, 255, 255, 35))
        nvgFill(nvg)

        -- ==== 右墙 ====
        nvgBeginPath(nvg)
        nvgRect(nvg, arm.x + arm.w - wallW, arm.y, wallW, arm.h)
        nvgFillColor(nvg, nvgRGBA(sR, sG, sB, 170))
        nvgFill(nvg)
        nvgBeginPath(nvg)
        nvgRect(nvg, arm.x + arm.w - wallW, arm.y, stripeW, arm.h)
        nvgFillColor(nvg, nvgRGBA(gc[1], gc[2], gc[3], 140))
        nvgFill(nvg)
        nvgBeginPath(nvg)
        nvgRect(nvg, arm.x + arm.w - wallW - 1, arm.y, 1, arm.h)
        nvgFillColor(nvg, nvgRGBA(255, 255, 255, 35))
        nvgFill(nvg)
    else
        -- ==== 上墙 ====
        nvgBeginPath(nvg)
        nvgRect(nvg, arm.x, arm.y, arm.w, wallW)
        nvgFillColor(nvg, nvgRGBA(sR, sG, sB, 170))
        nvgFill(nvg)
        nvgBeginPath(nvg)
        nvgRect(nvg, arm.x, arm.y + wallW - stripeW, arm.w, stripeW)
        nvgFillColor(nvg, nvgRGBA(gc[1], gc[2], gc[3], 140))
        nvgFill(nvg)
        nvgBeginPath(nvg)
        nvgRect(nvg, arm.x, arm.y + wallW, arm.w, 1)
        nvgFillColor(nvg, nvgRGBA(255, 255, 255, 35))
        nvgFill(nvg)

        -- ==== 下墙 ====
        nvgBeginPath(nvg)
        nvgRect(nvg, arm.x, arm.y + arm.h - wallW, arm.w, wallW)
        nvgFillColor(nvg, nvgRGBA(sR, sG, sB, 170))
        nvgFill(nvg)
        nvgBeginPath(nvg)
        nvgRect(nvg, arm.x, arm.y + arm.h - wallW, arm.w, stripeW)
        nvgFillColor(nvg, nvgRGBA(gc[1], gc[2], gc[3], 140))
        nvgFill(nvg)
        nvgBeginPath(nvg)
        nvgRect(nvg, arm.x, arm.y + arm.h - wallW - 1, arm.w, 1)
        nvgFillColor(nvg, nvgRGBA(255, 255, 255, 35))
        nvgFill(nvg)
    end
end

--- 绘制门框石柱 + 门楣横梁（在臂-中央交界处，Roguelike 城堡门风格）
--- 两根几何石柱 + 色组宝石装饰 + 连接横梁
---@param nvg NVGContextWrapper
---@param arm table {x,y,w,h}
---@param dir string "north"|"south"|"east"|"west"
---@param gc table {r,g,b} 色组颜色
local function drawDoorFrame(nvg, arm, dir, gc)
    local pillarW = 14   -- 石柱宽度（垂直于走廊方向）
    local pillarD = 10   -- 石柱深度（沿走廊方向）
    local pillarR = 3    -- 圆角半径
    local pR, pG, pB = 72, 65, 55  -- 石柱色（比墙壁稍亮）
    local lintelH = 4    -- 门楣横梁厚度

    -- 计算两个石柱的位置 + 门楣的位置
    -- 交界侧：north=底, south=顶, west=右, east=左
    local p1x, p1y, p2x, p2y  -- 两个柱子左上角坐标
    local pw, ph               -- 柱子宽高
    local lx, ly, lw, lh      -- 门楣矩形

    if dir == "north" then
        pw, ph = pillarW, pillarD
        p1x = arm.x - 3
        p1y = arm.y + arm.h - pillarD
        p2x = arm.x + arm.w - pillarW + 3
        p2y = p1y
        lx, ly = p1x + pw, p1y + 2
        lw, lh = p2x - (p1x + pw), lintelH
    elseif dir == "south" then
        pw, ph = pillarW, pillarD
        p1x = arm.x - 3
        p1y = arm.y
        p2x = arm.x + arm.w - pillarW + 3
        p2y = arm.y
        lx, ly = p1x + pw, p1y + pillarD - lintelH - 2
        lw, lh = p2x - (p1x + pw), lintelH
    elseif dir == "west" then
        pw, ph = pillarD, pillarW
        p1x = arm.x + arm.w - pillarD
        p1y = arm.y - 3
        p2x = p1x
        p2y = arm.y + arm.h - pillarW + 3
        lx, ly = p1x + 2, p1y + ph
        lw, lh = lintelH, p2y - (p1y + ph)
    else -- east
        pw, ph = pillarD, pillarW
        p1x = arm.x
        p1y = arm.y - 3
        p2x = arm.x
        p2y = arm.y + arm.h - pillarW + 3
        lx, ly = p1x + pillarD - lintelH - 2, p1y + ph
        lw, lh = lintelH, p2y - (p1y + ph)
    end

    -- 门楣横梁（两柱之间的色组色带）
    if lw > 0 and lh > 0 then
        nvgBeginPath(nvg)
        nvgRect(nvg, lx, ly, lw, lh)
        nvgFillColor(nvg, nvgRGBA(gc[1], gc[2], gc[3], 100))
        nvgFill(nvg)
    end

    -- 绘制两个石柱
    for _, pos in ipairs({{p1x, p1y}, {p2x, p2y}}) do
        local px, py = pos[1], pos[2]

        -- 石柱主体
        nvgBeginPath(nvg)
        nvgRoundedRect(nvg, px, py, pw, ph, pillarR)
        nvgFillColor(nvg, nvgRGBA(pR, pG, pB, 230))
        nvgFill(nvg)

        -- 3D 明暗渐变（上亮下暗）
        nvgBeginPath(nvg)
        nvgRoundedRect(nvg, px, py, pw, ph, pillarR)
        nvgFillPaint(nvg, nvgLinearGradient(nvg, px, py, px, py + ph,
            nvgRGBA(255, 255, 255, 45), nvgRGBA(0, 0, 0, 35)))
        nvgFill(nvg)

        -- 石柱描边（暗边框）
        nvgBeginPath(nvg)
        nvgRoundedRect(nvg, px, py, pw, ph, pillarR)
        nvgStrokeColor(nvg, nvgRGBA(30, 25, 20, 120))
        nvgStrokeWidth(nvg, 1.0)
        nvgStroke(nvg)

        -- 色组宝石装饰点（石柱中央小菱形）
        local gemS = 5
        local gemCX = px + pw / 2
        local gemCY = py + ph / 2
        nvgSave(nvg)
        nvgTranslate(nvg, gemCX, gemCY)
        nvgRotate(nvg, math.rad(45))
        nvgBeginPath(nvg)
        nvgRect(nvg, -gemS/2, -gemS/2, gemS, gemS)
        nvgFillColor(nvg, nvgRGBA(gc[1], gc[2], gc[3], 210))
        nvgFill(nvg)
        nvgRestore(nvg)
        -- 宝石发光光晕
        nvgBeginPath(nvg)
        nvgCircle(nvg, gemCX, gemCY, gemS + 3)
        nvgFillColor(nvg, nvgRGBA(gc[1], gc[2], gc[3], 35))
        nvgFill(nvg)
    end
end

--- 在臂通道入口绘制过渡渐变（从中央色过渡到臂色）
---@param nvg NVGContextWrapper
---@param arm table {x,y,w,h}
---@param dir string "north"|"south"|"east"|"west"
local function drawArmTransition(nvg, arm, dir)
    local transLen = 28  -- 过渡区域长度
    -- 从臂色半透明渐变到中央暖色调半透明（叠在纹理上方柔化接缝）
    local tc = RC.COLORS.TILE_CENTER

    if dir == "north" then
        local paint = nvgLinearGradient(nvg, arm.x, arm.y + arm.h - transLen, arm.x, arm.y + arm.h,
            nvgRGBA(0, 0, 0, 0),
            nvgRGBA(tc[1], tc[2], tc[3], 60))
        nvgBeginPath(nvg)
        nvgRect(nvg, arm.x, arm.y + arm.h - transLen, arm.w, transLen)
        nvgFillPaint(nvg, paint)
        nvgFill(nvg)
    elseif dir == "south" then
        local paint = nvgLinearGradient(nvg, arm.x, arm.y + transLen, arm.x, arm.y,
            nvgRGBA(0, 0, 0, 0),
            nvgRGBA(tc[1], tc[2], tc[3], 60))
        nvgBeginPath(nvg)
        nvgRect(nvg, arm.x, arm.y, arm.w, transLen)
        nvgFillPaint(nvg, paint)
        nvgFill(nvg)
    elseif dir == "west" then
        local paint = nvgLinearGradient(nvg, arm.x + arm.w - transLen, arm.y, arm.x + arm.w, arm.y,
            nvgRGBA(0, 0, 0, 0),
            nvgRGBA(tc[1], tc[2], tc[3], 60))
        nvgBeginPath(nvg)
        nvgRect(nvg, arm.x + arm.w - transLen, arm.y, transLen, arm.h)
        nvgFillPaint(nvg, paint)
        nvgFill(nvg)
    else -- east
        local paint = nvgLinearGradient(nvg, arm.x + transLen, arm.y, arm.x, arm.y,
            nvgRGBA(0, 0, 0, 0),
            nvgRGBA(tc[1], tc[2], tc[3], 60))
        nvgBeginPath(nvg)
        nvgRect(nvg, arm.x, arm.y, transLen, arm.h)
        nvgFillPaint(nvg, paint)
        nvgFill(nvg)
    end
end

-- ============================================================================
-- 围墙绘制 — 低多边形石墙沿十字形外轮廓
-- ============================================================================

--- 绘制一段围墙（纹理铺设 + 明暗面 + 顶面立体感）
---@param nvg NVGContextWrapper
---@param x1 number 起点X
---@param y1 number 起点Y
---@param x2 number 终点X
---@param y2 number 终点Y
---@param wallH number 墙高（视觉，向外突出）
---@param side string "top"|"bottom"|"left"|"right" 墙在区域的哪一侧
local function drawWallSegment(nvg, x1, y1, x2, y2, wallH, side)
    local br, bg, bb = 95, 88, 75  -- 墙体暖灰石色
    local lightR, lightG, lightB = br + 18, bg + 15, bb + 12
    local darkR, darkG, darkB = br - 12, bg - 12, bb - 8
    local topR, topG, topB = br + 30, bg + 25, bb + 18

    local wallTex = artHandles_.wallTile
    local hasWallTex = wallTex and wallTex > 0

    -- 辅助：绘制墙面矩形（纹理或纯色）
    local function fillWallRect(rx, ry, rw, rh, fr, fg, fb, fa)
        nvgBeginPath(nvg)
        nvgRect(nvg, rx, ry, rw, rh)
        if hasWallTex then
            -- 纹理平铺 + 颜色调制叠加
            local tileSz = 16  -- 小尺寸铺设，产生密集砖纹
            local paint = nvgImagePattern(nvg, rx, ry, tileSz, tileSz, 0, wallTex, fa / 255)
            nvgFillPaint(nvg, paint)
            nvgFill(nvg)
            -- 叠加明暗调色
            nvgBeginPath(nvg)
            nvgRect(nvg, rx, ry, rw, rh)
            nvgFillColor(nvg, nvgRGBA(fr, fg, fb, math.floor(fa * 0.35)))
            nvgFill(nvg)
        else
            nvgFillColor(nvg, nvgRGBA(fr, fg, fb, fa))
            nvgFill(nvg)
        end
    end

    if side == "top" then
        fillWallRect(x1, y1 - wallH, x2 - x1, wallH, lightR, lightG, lightB, 230)
        -- 顶面
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, x1, y1 - wallH)
        nvgLineTo(nvg, x1 + 3, y1 - wallH - 4)
        nvgLineTo(nvg, x2 - 3, y1 - wallH - 4)
        nvgLineTo(nvg, x2, y1 - wallH)
        nvgClosePath(nvg)
        nvgFillColor(nvg, nvgRGBA(topR, topG, topB, 220))
        nvgFill(nvg)
        -- 底部交线
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, x1, y1)
        nvgLineTo(nvg, x2, y1)
        nvgStrokeColor(nvg, nvgRGBA(60, 55, 45, 100))
        nvgStrokeWidth(nvg, 1.0)
        nvgStroke(nvg)

    elseif side == "bottom" then
        fillWallRect(x1, y2, x2 - x1, wallH, darkR, darkG, darkB, 230)
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, x1, y2 + wallH)
        nvgLineTo(nvg, x1 + 3, y2 + wallH + 4)
        nvgLineTo(nvg, x2 - 3, y2 + wallH + 4)
        nvgLineTo(nvg, x2, y2 + wallH)
        nvgClosePath(nvg)
        nvgFillColor(nvg, nvgRGBA(topR, topG, topB, 200))
        nvgFill(nvg)
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, x1, y2)
        nvgLineTo(nvg, x2, y2)
        nvgStrokeColor(nvg, nvgRGBA(60, 55, 45, 100))
        nvgStrokeWidth(nvg, 1.0)
        nvgStroke(nvg)

    elseif side == "left" then
        fillWallRect(x1 - wallH, y1, wallH, y2 - y1, darkR, darkG, darkB, 230)
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, x1 - wallH, y1)
        nvgLineTo(nvg, x1 - wallH - 4, y1 + 3)
        nvgLineTo(nvg, x1 - wallH - 4, y2 - 3)
        nvgLineTo(nvg, x1 - wallH, y2)
        nvgClosePath(nvg)
        nvgFillColor(nvg, nvgRGBA(topR, topG, topB, 200))
        nvgFill(nvg)
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, x1, y1)
        nvgLineTo(nvg, x1, y2)
        nvgStrokeColor(nvg, nvgRGBA(60, 55, 45, 100))
        nvgStrokeWidth(nvg, 1.0)
        nvgStroke(nvg)

    elseif side == "right" then
        fillWallRect(x2, y1, wallH, y2 - y1, lightR, lightG, lightB, 230)
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, x2 + wallH, y1)
        nvgLineTo(nvg, x2 + wallH + 4, y1 + 3)
        nvgLineTo(nvg, x2 + wallH + 4, y2 - 3)
        nvgLineTo(nvg, x2 + wallH, y2)
        nvgClosePath(nvg)
        nvgFillColor(nvg, nvgRGBA(topR, topG, topB, 220))
        nvgFill(nvg)
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, x2, y1)
        nvgLineTo(nvg, x2, y2)
        nvgStrokeColor(nvg, nvgRGBA(60, 55, 45, 100))
        nvgStrokeWidth(nvg, 1.0)
        nvgStroke(nvg)
    end

    -- 墙面砖缝纹理线（纹理模式下减弱，仅作点缀）
    local segLen = (side == "top" or side == "bottom") and (x2 - x1) or (y2 - y1)
    local numCracks = math.floor(segLen / 20)
    local crackAlpha = hasWallTex and 30 or 60  -- 有纹理时砖缝线更淡
    nvgBeginPath(nvg)
    for i = 1, numCracks do
        local t = i / (numCracks + 1)
        if side == "top" then
            local cx = x1 + t * (x2 - x1)
            nvgMoveTo(nvg, cx - 4, y1 - wallH * 0.3)
            nvgLineTo(nvg, cx + 4, y1 - wallH * 0.6)
        elseif side == "bottom" then
            local cx = x1 + t * (x2 - x1)
            nvgMoveTo(nvg, cx - 4, y2 + wallH * 0.3)
            nvgLineTo(nvg, cx + 4, y2 + wallH * 0.6)
        elseif side == "left" then
            local cy = y1 + t * (y2 - y1)
            nvgMoveTo(nvg, x1 - wallH * 0.3, cy - 4)
            nvgLineTo(nvg, x1 - wallH * 0.6, cy + 4)
        else
            local cy = y1 + t * (y2 - y1)
            nvgMoveTo(nvg, x2 + wallH * 0.3, cy - 4)
            nvgLineTo(nvg, x2 + wallH * 0.6, cy + 4)
        end
    end
    nvgStrokeColor(nvg, nvgRGBA(60, 55, 45, crackAlpha))
    nvgStrokeWidth(nvg, 0.6)
    nvgStroke(nvg)
end

--- 绘制十字形围墙（沿十字外轮廓的12段墙）
---@param nvg NVGContextWrapper
local function drawWalls(nvg)
    local wallH = 8  -- 墙高
    local hw = RC.MAP.TOTAL_W / 2
    local hh = RC.MAP.TOTAL_H / 2
    local cs = RC.MAP.CENTER_SIZE
    local aw = RC.MAP.ARM_WIDTH

    -- 十字形外轮廓12条边（从北臂左上角顺时针）
    -- 北臂
    local nL = hw - aw / 2    -- 北臂左边 x
    local nR = hw + aw / 2    -- 北臂右边 x
    local nT = 0              -- 北臂顶部 y
    local nB = hh - cs / 2    -- 北臂底部 y = 中央上边

    -- 中央
    local cL = hw - cs / 2
    local cR = hw + cs / 2
    local cT = hh - cs / 2
    local cB = hh + cs / 2

    -- 南臂
    local sL = hw - aw / 2
    local sR = hw + aw / 2
    local sT = hh + cs / 2
    local sB = RC.MAP.TOTAL_H

    -- 西臂
    local wL = 0
    local wR = hw - cs / 2
    local wT = hh - aw / 2
    local wB = hh + aw / 2

    -- 东臂
    local eL = hw + cs / 2
    local eR = RC.MAP.TOTAL_W
    local eT = hh - aw / 2
    local eB = hh + aw / 2

    -- === 北臂 ===
    drawWallSegment(nvg, nL, nT, nR, nT, wallH, "top")     -- 北臂顶边
    drawWallSegment(nvg, nL, nT, nL, nB, wallH, "left")     -- 北臂左边
    drawWallSegment(nvg, nR, nT, nR, nB, wallH, "right")    -- 北臂右边

    -- === 南臂 ===
    drawWallSegment(nvg, sL, sB, sR, sB, wallH, "bottom")  -- 南臂底边
    drawWallSegment(nvg, sL, sT, sL, sB, wallH, "left")     -- 南臂左边
    drawWallSegment(nvg, sR, sT, sR, sB, wallH, "right")    -- 南臂右边

    -- === 西臂 ===
    drawWallSegment(nvg, wL, wT, wL, wB, wallH, "left")     -- 西臂左边
    drawWallSegment(nvg, wL, wT, wR, wT, wallH, "top")     -- 西臂上边
    drawWallSegment(nvg, wL, wB, wR, wB, wallH, "bottom")  -- 西臂下边

    -- === 东臂 ===
    drawWallSegment(nvg, eR, eT, eR, eB, wallH, "right")    -- 东臂右边
    drawWallSegment(nvg, eL, eT, eR, eT, wallH, "top")     -- 东臂上边
    drawWallSegment(nvg, eL, eB, eR, eB, wallH, "bottom")  -- 东臂下边

    -- === 拐角连接（4个外角 + 4个内角）===
    -- 北臂→中央 拐角处的短横墙（填补左右凹角）
    -- 左凹角：北臂左边 → 中央左边
    if cL < nL then
        drawWallSegment(nvg, cL, cT, nL, cT, wallH, "top")      -- 凹角顶边
        drawWallSegment(nvg, cL, cT, cL, wT, wallH, "left")      -- 中央左上→西臂上
    end
    -- 右凹角
    if cR > nR then
        drawWallSegment(nvg, nR, cT, cR, cT, wallH, "top")
        drawWallSegment(nvg, cR, cT, cR, eT, wallH, "right")
    end
    -- 南臂→中央
    if cL < sL then
        drawWallSegment(nvg, cL, cB, sL, cB, wallH, "bottom")
        drawWallSegment(nvg, cL, wB, cL, cB, wallH, "left")
    end
    if cR > sR then
        drawWallSegment(nvg, sR, cB, cR, cB, wallH, "bottom")
        drawWallSegment(nvg, cR, eB, cR, cB, wallH, "right")
    end
end

-- ============================================================================
-- 地面装饰点缀 — 确定性散布裂纹/石子/符文等
-- ============================================================================

--- 装饰物确定性哈希：决定某瓦片格是否放装饰 + 装饰子类型
---@param col number
---@param row number
---@return boolean hasDecor, number subType (1-4), number rotation (弧度)
local function decorHash(col, row)
    -- 散列 → 0..99，约 15% 的格子有装饰
    local h = (col * 31 + row * 47 + col * row * 5 + 73) % 100
    if h >= 15 then return false, 0, 0 end
    -- 子类型：4 种（对应纹理四象限）
    local sub = (col * 13 + row * 7 + 3) % 4 + 1
    -- 旋转：0/90/180/270 度
    local rot = ((col * 5 + row * 11) % 4) * (math.pi * 0.5)
    return true, sub, rot
end

--- 绘制地面装饰物（在瓦片之上、迷雾之下）
---@param nvg NVGContextWrapper
---@param areaX number 区域左上角 X
---@param areaY number 区域左上角 Y
---@param areaW number 区域宽度
---@param areaH number 区域高度
---@param colOff number 列偏移（确保跨区域不重复）
---@param rowOff number 行偏移
local function drawGroundDecor(nvg, areaX, areaY, areaW, areaH, colOff, rowOff)
    local decorH = artHandles_.decor
    if not decorH or decorH <= 0 then return end

    local ts = RC.MAP.TILE_SIZE
    local cols = math.ceil(areaW / ts)
    local rows = math.ceil(areaH / ts)

    nvgSave(nvg)
    nvgIntersectScissor(nvg, areaX, areaY, areaW, areaH)

    for r = 0, rows - 1 do
        for c = 0, cols - 1 do
            local hasDecor, sub, rot = decorHash(c + colOff, r + rowOff)
            if hasDecor then
                local tx = areaX + c * ts
                local ty = areaY + r * ts
                local tw = math.min(ts, areaX + areaW - tx)
                local th = math.min(ts, areaY + areaH - ty)
                if tw > 6 and th > 6 then
                    -- sub 1-4 → 四象限偏移
                    local srcOffX = ((sub - 1) % 2) * 0.5   -- 0 or 0.5
                    local srcOffY = ((sub - 1) < 2) and 0 or 0.5  -- 0 or 0.5
                    -- 装饰尺寸：略小于瓦片，居中放置
                    local dSize = ts * 0.7
                    local dcx = tx + tw * 0.5
                    local dcy = ty + th * 0.5

                    nvgSave(nvg)
                    nvgTranslate(nvg, dcx, dcy)
                    nvgRotate(nvg, rot)

                    -- 从纹理四象限取子区域映射到装饰尺寸
                    -- nvgImagePattern: 用 -dSize/2 偏移让图案居中
                    -- 纹理映射：只显示 128px 子区域，所以 pattern 尺寸 = dSize*2
                    local patSize = dSize * 2
                    local patOx = -dSize * 0.5 - srcOffX * patSize
                    local patOy = -dSize * 0.5 - srcOffY * patSize
                    local paint = nvgImagePattern(nvg, patOx, patOy,
                        patSize, patSize, 0, decorH, 0.55)

                    nvgBeginPath(nvg)
                    nvgRect(nvg, -dSize * 0.5, -dSize * 0.5, dSize, dSize)
                    nvgFillPaint(nvg, paint)
                    nvgFill(nvg)

                    nvgRestore(nvg)
                end
            end
        end
    end

    nvgRestore(nvg)
end

--- 绘制围墙火把装饰（在墙段上方点缀火把纹理）
---@param nvg NVGContextWrapper
local function drawWallTorches(nvg)
    local torchH = artHandles_.wallTorch
    if not torchH or torchH <= 0 then return end

    local hw = RC.MAP.TOTAL_W / 2
    local hh = RC.MAP.TOTAL_H / 2
    local aw = RC.MAP.ARM_WIDTH

    -- 火把位置：每条臂两侧各放一个火把（共8个）
    local torchW, torchHt = 10, 16  -- 火把显示尺寸
    local torchPositions = {
        -- 北臂左右墙
        { x = hw - aw / 2 - torchW - 2, y = hh / 2 - torchHt / 2 },
        { x = hw + aw / 2 + 2,          y = hh / 2 - torchHt / 2 },
        -- 南臂左右墙
        { x = hw - aw / 2 - torchW - 2, y = hh + hh / 2 - torchHt / 2 },
        { x = hw + aw / 2 + 2,          y = hh + hh / 2 - torchHt / 2 },
        -- 西臂上下墙
        { x = hw / 2 - torchW / 2,      y = hh - aw / 2 - torchHt - 2 },
        { x = hw / 2 - torchW / 2,      y = hh + aw / 2 + 2 },
        -- 东臂上下墙
        { x = hw + hw / 2 - torchW / 2, y = hh - aw / 2 - torchHt - 2 },
        { x = hw + hw / 2 - torchW / 2, y = hh + aw / 2 + 2 },
    }

    for _, tp in ipairs(torchPositions) do
        -- 火光光晕
        local glowPaint = nvgRadialGradient(nvg,
            tp.x + torchW / 2, tp.y + torchHt * 0.3,
            2, 18,
            nvgRGBA(255, 180, 60, 50),
            nvgRGBA(255, 120, 20, 0))
        nvgBeginPath(nvg)
        nvgCircle(nvg, tp.x + torchW / 2, tp.y + torchHt * 0.3, 18)
        nvgFillPaint(nvg, glowPaint)
        nvgFill(nvg)

        -- 火把纹理
        local paint = nvgImagePattern(nvg, tp.x, tp.y, torchW, torchHt, 0, torchH, 0.9)
        nvgBeginPath(nvg)
        nvgRect(nvg, tp.x, tp.y, torchW, torchHt)
        nvgFillPaint(nvg, paint)
        nvgFill(nvg)
    end
end

-- ============================================================================
-- 绘制十字底图
-- ============================================================================

--- 绘制整个十字地图底图
---@param nvg NVGContextWrapper
---@param l table {x, y, w, h} 画布绝对布局
function CMR.draw(nvg, l)
    -- 确保纹理已加载
    ensureTextures(nvg)

    local crossMap = MA.getCrossMap()
    local dirs = MA.getActiveDirections()

    nvgSave(nvg)
    nvgIntersectScissor(nvg, l.x, l.y, l.w, l.h)
    nvgTranslate(nvg, l.x, l.y)
    nvgScale(nvg, vp_.zoom, vp_.zoom)
    nvgTranslate(nvg, -vp_.ox, -vp_.oy)

    -- L-1: 围墙（在地面之下先画，墙体向外突出不遮挡地面内容）
    drawWalls(nvg)
    drawWallTorches(nvg)

    -- L0: 中央区域地面
    CMR.drawCenter(nvg, crossMap.center)

    -- L1: 四条臂通道
    CMR.drawArm(nvg, crossMap.arms.north, dirs.north, "north")
    CMR.drawArm(nvg, crossMap.arms.south, dirs.south, "south")
    CMR.drawArm(nvg, crossMap.arms.west,  dirs.west,  "west")
    CMR.drawArm(nvg, crossMap.arms.east,  dirs.east,  "east")

    -- L1.5: 地面装饰点缀（瓦片之上、木桩/迷雾之下）
    local ts = RC.MAP.TILE_SIZE
    local c = crossMap.center
    drawGroundDecor(nvg, c.x, c.y, c.w, c.h,
        math.floor(c.x / ts), math.floor(c.y / ts))
    for _, d in ipairs({"north", "south", "east", "west"}) do
        local arm = crossMap.arms[d]
        drawGroundDecor(nvg, arm.x, arm.y, arm.w, arm.h,
            math.floor(arm.x / ts), math.floor(arm.y / ts))
    end

    -- 方向木桩
    CMR.drawStakes(nvg, crossMap, dirs)

    -- L2: 战争迷雾（锁定方向的云雾覆盖）
    CMR.drawFog(nvg, crossMap, dirs)

    nvgRestore(nvg)
end

--- 绘制中央区域（纹理填充 + NanoVG叠加效果）
---@param nvg NVGContextWrapper
---@param c table {x, y, w, h}
local function drawCenter(nvg, c)
    local ts = RC.MAP.TILE_SIZE

    -- 1. 瓦片集逐格填充（底层）
    fillWithTiles(nvg, "center", c.x, c.y, c.w, c.h)

    -- 2. 微弱网格线叠加（增加瓦片感）
    local cGrid = RC.COLORS.TILE_GRID
    drawGridOverlay(nvg, c.x, c.y, c.w, c.h, ts, cGrid, 0.4)

    -- 3. 内侧阴影（凹陷立体感）
    drawInnerShadow(nvg, c.x, c.y, c.w, c.h, 18, 55)
end
CMR.drawCenter = drawCenter

--- 绘制臂通道（纹理填充 + NanoVG叠加效果）
---@param nvg NVGContextWrapper
---@param arm table {x, y, w, h}
---@param active boolean 是否活跃
---@param dir string "north"|"south"|"east"|"west"
local function drawArm(nvg, arm, active, dir)
    local ts = RC.MAP.TILE_SIZE
    local cGrid = RC.COLORS.TILE_GRID

    -- 色组颜色（激活/锁定都需要）
    local group = RC.DIR_TO_GROUP[dir]
    local gc = RC.COLOR_GROUPS[group].color

    -- ===== 共通层（激活/锁定一致）=====

    -- 1. 地面：中心石材纹理铺底
    fillWithTiles(nvg, "center", arm.x, arm.y, arm.w, arm.h)

    -- 2. 网格线
    drawGridOverlay(nvg, arm.x, arm.y, arm.w, arm.h, ts, cGrid, 0.3)

    -- 3. 内侧阴影
    drawInnerShadow(nvg, arm.x, arm.y, arm.w, arm.h, 12, 40)

    -- 4. 臂→中央过渡渐变
    drawArmTransition(nvg, arm, dir)

    -- ===== 激活态专属（锁定臂由迷雾覆盖，不需要装饰）=====
    if active then
        -- 5. 走廊暗化（比中央区域更暗，营造纵深感）
        nvgBeginPath(nvg)
        nvgRect(nvg, arm.x, arm.y, arm.w, arm.h)
        nvgFillColor(nvg, nvgRGBA(0, 0, 0, 28))
        nvgFill(nvg)

        -- 6. 走廊内侧厚石墙 + 色组色带
        drawCorridorWalls(nvg, arm, dir, gc)

        -- 7. 门框石柱（在臂-中央交界处，城堡门风格）
        drawDoorFrame(nvg, arm, dir, gc)
    end
end
CMR.drawArm = drawArm

-- ============================================================================
-- 战争迷雾（脑雾）— 覆盖锁定方向臂
-- ============================================================================
local fog_ = {
    north = 1.0, south = 1.0, east = 1.0, west = 1.0,
    dissipating = {},
    time = 0,
}
local FOG_DISSIPATE_SPEED = 0.8

--- 更新迷雾状态（每帧调用）
---@param dt number
function CMR.updateFog(dt)
    fog_.time = fog_.time + dt
    for dir, _ in pairs(fog_.dissipating) do
        fog_[dir] = fog_[dir] - FOG_DISSIPATE_SPEED * dt
        if fog_[dir] <= 0 then
            fog_[dir] = 0
            fog_.dissipating[dir] = nil
        end
    end
end

--- 当方向解锁时触发消散
---@param dir string "north"|"south"|"east"|"west"
function CMR.dissipate(dir)
    fog_.dissipating[dir] = true
end

--- 重置迷雾（新游戏时调用）
function CMR.resetFog()
    fog_.north = 1.0
    fog_.south = 1.0
    fog_.east = 1.0
    fog_.west = 1.0
    fog_.dissipating = {}
    fog_.time = 0
end

--- 绘制单个云团（纹理 + 径向渐变遮罩）
---@param nvg NVGContextWrapper
---@param cx number 中心 X
---@param cy number 中心 Y
---@param rx number 半径 X
---@param ry number 半径 Y
---@param alpha number 整体透明度 (0-1)
---@param phase number 动画相位偏移
local function drawCloudBlob(nvg, cx, cy, rx, ry, alpha, phase)
    -- BUG-11: 大幅削减漂移，保持云团稳定覆盖
    local driftX = math.sin(fog_.time * 0.15 + phase) * 1.2
    local driftY = math.cos(fog_.time * 0.1 + phase * 1.3) * 0.8
    -- 呼吸振幅收窄：93%-100%（几乎恒定）
    local breathAlpha = alpha * (0.93 + 0.07 * math.sin(fog_.time * 0.25 + phase * 0.7))

    local RX = rx * 1.15
    local RY = ry * 1.15
    local drawCx = cx + driftX
    local drawCy = cy + driftY

    local fogH = artHandles_.fog
    if fogH and fogH > 0 then
        -- 纹理云团：用 fog_cloud.png 铺满椭圆区域
        local texSize = RX * 2  -- 纹理映射宽度
        local a = math.floor(breathAlpha * 220)
        nvgSave(nvg)
        nvgTranslate(nvg, drawCx, drawCy)
        nvgScale(nvg, 1.0, RY / math.max(RX, 1))

        -- 纹理层：极慢旋转保持微弱活性
        local rot = fog_.time * 0.008 + phase * 0.3
        local imgPaint = nvgImagePattern(nvg, -texSize * 0.5, -texSize * 0.5,
            texSize, texSize, rot, fogH, breathAlpha * 0.85)
        nvgBeginPath(nvg)
        nvgCircle(nvg, 0, 0, RX)
        nvgFillPaint(nvg, imgPaint)
        nvgFill(nvg)

        -- 径向渐变叠加：边缘柔化（中心不透明→边缘透明）
        local fadePaint = nvgRadialGradient(nvg, 0, 0, RX * 0.15, RX,
            nvgRGBA(160, 145, 185, math.floor(a * 0.3)),
            nvgRGBA(140, 125, 165, 0))
        nvgBeginPath(nvg)
        nvgCircle(nvg, 0, 0, RX)
        nvgFillPaint(nvg, fadePaint)
        nvgFill(nvg)

        nvgRestore(nvg)
    else
        -- fallback：纯渐变（素材加载失败时）
        local a = math.floor(breathAlpha * 200)
        nvgSave(nvg)
        nvgTranslate(nvg, drawCx, drawCy)
        nvgScale(nvg, 1.0, RY / math.max(RX, 1))

        local paintCore = nvgRadialGradient(nvg, 0, 0, RX * 0.02, RX * 0.45,
            nvgRGBA(175, 160, 195, a),
            nvgRGBA(160, 145, 180, math.floor(a * 0.45)))
        nvgBeginPath(nvg)
        nvgCircle(nvg, 0, 0, RX * 0.5)
        nvgFillPaint(nvg, paintCore)
        nvgFill(nvg)

        local paint = nvgRadialGradient(nvg, 0, 0, RX * 0.2, RX,
            nvgRGBA(150, 135, 175, math.floor(a * 0.5)),
            nvgRGBA(130, 115, 150, 0))
        nvgBeginPath(nvg)
        nvgCircle(nvg, 0, 0, RX)
        nvgFillPaint(nvg, paint)
        nvgFill(nvg)

        nvgRestore(nvg)
    end
end

--- 绘制一个方向臂上的迷雾（密集云团完整覆盖）
---@param nvg NVGContextWrapper
---@param arm table {x,y,w,h}
---@param dir string
---@param alpha number 0-1
local function drawArmFog(nvg, arm, dir, alpha)
    if alpha <= 0.01 then return end

    -- BUG-10: 裁剪区域在中心侧缩进，防止脑雾遮盖中心房间
    local FOG_CENTER_MARGIN = 25  -- 中心侧留白像素
    local clipX, clipY, clipW, clipH = arm.x, arm.y, arm.w, arm.h
    if dir == "north" then
        clipH = clipH - FOG_CENTER_MARGIN  -- 底部缩进（靠近中心）
    elseif dir == "south" then
        clipY = clipY + FOG_CENTER_MARGIN  -- 顶部缩进（靠近中心）
        clipH = clipH - FOG_CENTER_MARGIN
    elseif dir == "west" then
        clipW = clipW - FOG_CENTER_MARGIN  -- 右侧缩进（靠近中心）
    elseif dir == "east" then
        clipX = clipX + FOG_CENTER_MARGIN  -- 左侧缩进（靠近中心）
        clipW = clipW - FOG_CENTER_MARGIN
    end

    nvgSave(nvg)
    nvgIntersectScissor(nvg, clipX, clipY, clipW, clipH)

    -- 底色层：轻柔半透明遮盖（也用缩进后的区域）
    nvgBeginPath(nvg)
    nvgRect(nvg, clipX, clipY, clipW, clipH)
    nvgFillColor(nvg, nvgRGBA(158, 145, 175, math.floor(alpha * 110)))
    nvgFill(nvg)

    local cx = arm.x + arm.w * 0.5
    local cy = arm.y + arm.h * 0.5

    -- 主云团：覆盖臂区域
    drawCloudBlob(nvg, cx, cy, arm.w * 0.9, arm.h * 0.7, alpha, 0)

    if dir == "north" or dir == "south" then
        -- 上部云团
        drawCloudBlob(nvg, cx - arm.w * 0.1, cy - arm.h * 0.26,
            arm.w * 0.65, arm.h * 0.38, alpha * 0.9, 1.2)
        -- 下部云团
        drawCloudBlob(nvg, cx + arm.w * 0.07, cy + arm.h * 0.23,
            arm.w * 0.6, arm.h * 0.35, alpha * 0.85, 2.8)
        -- 刷怪口附近（较浓）
        local spawnY = (dir == "north") and arm.y + arm.h * 0.1 or arm.y + arm.h * 0.9
        drawCloudBlob(nvg, cx, spawnY, arm.w * 0.75, arm.h * 0.25, alpha * 0.95, 4.2)
        -- 中央补充
        drawCloudBlob(nvg, cx + arm.w * 0.13, cy - arm.h * 0.04,
            arm.w * 0.5, arm.h * 0.3, alpha * 0.7, 5.8)
        -- 入口处（从87%/13%收到80%/20%，远离中心）
        local entryY = (dir == "north") and arm.y + arm.h * 0.80 or arm.y + arm.h * 0.20
        drawCloudBlob(nvg, cx, entryY, arm.w * 0.55, arm.h * 0.18, alpha * 0.65, 7.0)
        -- 边缘补雾
        drawCloudBlob(nvg, arm.x + arm.w * 0.2, cy,
            arm.w * 0.35, arm.h * 0.4, alpha * 0.45, 8.5)
        drawCloudBlob(nvg, arm.x + arm.w * 0.8, cy,
            arm.w * 0.35, arm.h * 0.4, alpha * 0.45, 9.3)
    else
        -- 左部云团
        drawCloudBlob(nvg, cx - arm.w * 0.23, cy - arm.h * 0.08,
            arm.w * 0.4, arm.h * 0.65, alpha * 0.9, 1.2)
        -- 右部云团
        drawCloudBlob(nvg, cx + arm.w * 0.2, cy + arm.h * 0.07,
            arm.w * 0.35, arm.h * 0.6, alpha * 0.85, 2.8)
        -- 刷怪口附近（较浓）
        local spawnX = (dir == "west") and arm.x + arm.w * 0.1 or arm.x + arm.w * 0.9
        drawCloudBlob(nvg, spawnX, cy, arm.w * 0.25, arm.h * 0.75, alpha * 0.95, 4.2)
        -- 中央填充
        drawCloudBlob(nvg, cx - arm.w * 0.04, cy + arm.h * 0.13,
            arm.w * 0.3, arm.h * 0.5, alpha * 0.7, 5.8)
        -- 入口处（从87%/13%收到80%/20%，远离中心）
        local entryX = (dir == "west") and arm.x + arm.w * 0.80 or arm.x + arm.w * 0.20
        drawCloudBlob(nvg, entryX, cy, arm.w * 0.18, arm.h * 0.55, alpha * 0.65, 7.0)
        -- 边缘补雾
        drawCloudBlob(nvg, cx, arm.y + arm.h * 0.18,
            arm.w * 0.4, arm.h * 0.35, alpha * 0.45, 8.5)
        drawCloudBlob(nvg, cx, arm.y + arm.h * 0.82,
            arm.w * 0.4, arm.h * 0.35, alpha * 0.45, 9.3)
    end

    nvgRestore(nvg)  -- 恢复裁剪
end

--- 绘制所有方向的迷雾覆盖层
---@param nvg NVGContextWrapper
---@param crossMap table
---@param dirs table {north=bool, south=bool, east=bool, west=bool}
function CMR.drawFog(nvg, crossMap, dirs)
    for _, d in ipairs({"north", "south", "east", "west"}) do
        if dirs[d] and fog_[d] > 0 and not fog_.dissipating[d] then
            CMR.dissipate(d)
        end
        if fog_[d] > 0.01 then
            drawArmFog(nvg, crossMap.arms[d], d, fog_[d])
        end
    end
end

--- 绘制低多边形石柱（单根）/ 使用木桩门纹理
---@param nvg NVGContextWrapper
---@param cx number   桩中心 X
---@param cy number   桩中心 Y
---@param w number    桩宽度
---@param h number    桩高度（升起方向的长度）
---@param dir string  "north"|"south"|"east"|"west"
---@param active boolean 降下(true)=通道开放 / 升起(false)=挡路
local function drawSingleStake(nvg, cx, cy, w, h, dir, active)
    local baseR, baseG, baseB = 110, 100, 88
    if active then
        baseR, baseG, baseB = 85, 78, 68
    end

    local halfW = w / 2

    -- 底部阴影（椭圆）
    nvgBeginPath(nvg)
    if dir == "north" or dir == "south" then
        nvgEllipse(nvg, cx, cy + (dir == "south" and h or 0), halfW + 2, 3)
    else
        nvgEllipse(nvg, cx + (dir == "east" and h or 0), cy, 3, halfW + 2)
    end
    nvgFillColor(nvg, nvgRGBA(0, 0, 0, 50))
    nvgFill(nvg)

    local cutOffset = halfW * 0.4
    if dir == "north" then
        local top = cy - h
        local bot = cy
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, cx - halfW, bot)
        nvgLineTo(nvg, cx - halfW + 1, top + 2)
        nvgLineTo(nvg, cx - cutOffset, top)
        nvgLineTo(nvg, cx - cutOffset, bot)
        nvgClosePath(nvg)
        nvgFillColor(nvg, nvgRGBA(baseR - 15, baseG - 15, baseB - 10, 255))
        nvgFill(nvg)
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, cx - cutOffset, bot)
        nvgLineTo(nvg, cx - cutOffset, top)
        nvgLineTo(nvg, cx + halfW - 1, top + 2)
        nvgLineTo(nvg, cx + halfW, bot)
        nvgClosePath(nvg)
        nvgFillColor(nvg, nvgRGBA(baseR + 10, baseG + 8, baseB + 12, 255))
        nvgFill(nvg)
        if not active then
            nvgBeginPath(nvg)
            nvgMoveTo(nvg, cx - halfW + 1, top + 2)
            nvgLineTo(nvg, cx, top - 4)
            nvgLineTo(nvg, cx + halfW - 1, top + 2)
            nvgLineTo(nvg, cx, top + 5)
            nvgClosePath(nvg)
            nvgFillColor(nvg, nvgRGBA(baseR + 25, baseG + 20, baseB + 15, 240))
            nvgFill(nvg)
        end
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, cx - cutOffset, bot)
        nvgLineTo(nvg, cx - cutOffset, top)
        nvgStrokeColor(nvg, nvgRGBA(60, 55, 45, 100))
        nvgStrokeWidth(nvg, 0.8)
        nvgStroke(nvg)

    elseif dir == "south" then
        local top = cy
        local bot = cy + h
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, cx - halfW, top)
        nvgLineTo(nvg, cx - halfW + 1, bot - 2)
        nvgLineTo(nvg, cx - cutOffset, bot)
        nvgLineTo(nvg, cx - cutOffset, top)
        nvgClosePath(nvg)
        nvgFillColor(nvg, nvgRGBA(baseR - 15, baseG - 15, baseB - 10, 255))
        nvgFill(nvg)
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, cx - cutOffset, top)
        nvgLineTo(nvg, cx - cutOffset, bot)
        nvgLineTo(nvg, cx + halfW - 1, bot - 2)
        nvgLineTo(nvg, cx + halfW, top)
        nvgClosePath(nvg)
        nvgFillColor(nvg, nvgRGBA(baseR + 10, baseG + 8, baseB + 12, 255))
        nvgFill(nvg)
        if not active then
            nvgBeginPath(nvg)
            nvgMoveTo(nvg, cx - halfW + 1, bot - 2)
            nvgLineTo(nvg, cx, bot + 4)
            nvgLineTo(nvg, cx + halfW - 1, bot - 2)
            nvgLineTo(nvg, cx, bot - 5)
            nvgClosePath(nvg)
            nvgFillColor(nvg, nvgRGBA(baseR + 25, baseG + 20, baseB + 15, 240))
            nvgFill(nvg)
        end
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, cx - cutOffset, top)
        nvgLineTo(nvg, cx - cutOffset, bot)
        nvgStrokeColor(nvg, nvgRGBA(60, 55, 45, 100))
        nvgStrokeWidth(nvg, 0.8)
        nvgStroke(nvg)

    elseif dir == "west" then
        local lft = cx - h
        local rgt = cx
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, rgt, cy - halfW)
        nvgLineTo(nvg, lft + 2, cy - halfW + 1)
        nvgLineTo(nvg, lft, cy - cutOffset)
        nvgLineTo(nvg, rgt, cy - cutOffset)
        nvgClosePath(nvg)
        nvgFillColor(nvg, nvgRGBA(baseR - 15, baseG - 15, baseB - 10, 255))
        nvgFill(nvg)
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, rgt, cy - cutOffset)
        nvgLineTo(nvg, lft, cy - cutOffset)
        nvgLineTo(nvg, lft + 2, cy + halfW - 1)
        nvgLineTo(nvg, rgt, cy + halfW)
        nvgClosePath(nvg)
        nvgFillColor(nvg, nvgRGBA(baseR + 10, baseG + 8, baseB + 12, 255))
        nvgFill(nvg)
        if not active then
            nvgBeginPath(nvg)
            nvgMoveTo(nvg, lft + 2, cy - halfW + 1)
            nvgLineTo(nvg, lft - 4, cy)
            nvgLineTo(nvg, lft + 2, cy + halfW - 1)
            nvgLineTo(nvg, lft + 5, cy)
            nvgClosePath(nvg)
            nvgFillColor(nvg, nvgRGBA(baseR + 25, baseG + 20, baseB + 15, 240))
            nvgFill(nvg)
        end
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, rgt, cy - cutOffset)
        nvgLineTo(nvg, lft, cy - cutOffset)
        nvgStrokeColor(nvg, nvgRGBA(60, 55, 45, 100))
        nvgStrokeWidth(nvg, 0.8)
        nvgStroke(nvg)

    else  -- east
        local lft = cx
        local rgt = cx + h
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, lft, cy - halfW)
        nvgLineTo(nvg, rgt - 2, cy - halfW + 1)
        nvgLineTo(nvg, rgt, cy - cutOffset)
        nvgLineTo(nvg, lft, cy - cutOffset)
        nvgClosePath(nvg)
        nvgFillColor(nvg, nvgRGBA(baseR - 15, baseG - 15, baseB - 10, 255))
        nvgFill(nvg)
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, lft, cy - cutOffset)
        nvgLineTo(nvg, rgt, cy - cutOffset)
        nvgLineTo(nvg, rgt - 2, cy + halfW - 1)
        nvgLineTo(nvg, lft, cy + halfW)
        nvgClosePath(nvg)
        nvgFillColor(nvg, nvgRGBA(baseR + 10, baseG + 8, baseB + 12, 255))
        nvgFill(nvg)
        if not active then
            nvgBeginPath(nvg)
            nvgMoveTo(nvg, rgt - 2, cy - halfW + 1)
            nvgLineTo(nvg, rgt + 4, cy)
            nvgLineTo(nvg, rgt - 2, cy + halfW - 1)
            nvgLineTo(nvg, rgt - 5, cy)
            nvgClosePath(nvg)
            nvgFillColor(nvg, nvgRGBA(baseR + 25, baseG + 20, baseB + 15, 240))
            nvgFill(nvg)
        end
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, lft, cy - cutOffset)
        nvgLineTo(nvg, rgt, cy - cutOffset)
        nvgStrokeColor(nvg, nvgRGBA(60, 55, 45, 100))
        nvgStrokeWidth(nvg, 0.8)
        nvgStroke(nvg)
    end
end

--- 绘制方向木桩（纹理门 + 低多边形石柱风格）
---@param nvg NVGContextWrapper
---@param crossMap table
---@param dirs table {north=bool, ...}
local function drawStakes(nvg, crossMap, dirs)
    local sk = RC.STAKES
    local cs = RC.MAP.CENTER_SIZE
    local hw = RC.MAP.TOTAL_W / 2
    local hh = RC.MAP.TOTAL_H / 2

    local gateH = artHandles_.stakeGate
    local hasGate = gateH and gateH > 0

    local stakePositions = {
        north = { baseY = hh - cs / 2, horizontal = true,
                   cx = hw, spanW = RC.MAP.ARM_WIDTH },
        south = { baseY = hh + cs / 2, horizontal = true,
                   cx = hw, spanW = RC.MAP.ARM_WIDTH },
        west  = { baseX = hw - cs / 2, horizontal = false,
                   cy = hh, spanH = RC.MAP.ARM_WIDTH },
        east  = { baseX = hw + cs / 2, horizontal = false,
                   cy = hh, spanH = RC.MAP.ARM_WIDTH },
    }

    for dir, pos in pairs(stakePositions) do
        local active = dirs[dir]

        -- 统一逐根绘制（升起=完整高度挡路，降下=矮桩通道开放）
        local stakeH = active and sk.HEIGHT_DOWN or sk.HEIGHT_UP
        local stakeCount = sk.COUNT
        -- 收集桩位坐标（用于绘制横梁）
        local stakeCoords = {}

        for i = 1, stakeCount do
            local stakeCx, stakeCy
            if pos.horizontal then
                local spacing = pos.spanW / (stakeCount + 1)
                stakeCx = pos.cx - pos.spanW / 2 + spacing * i
                stakeCy = pos.baseY
            else
                local spacing = pos.spanH / (stakeCount + 1)
                stakeCx = pos.baseX
                stakeCy = pos.cy - pos.spanH / 2 + spacing * i
            end
            drawSingleStake(nvg, stakeCx, stakeCy, sk.WIDTH, stakeH, dir, active)
            stakeCoords[i] = { x = stakeCx, y = stakeCy }
        end

        -- 升起状态：绘制横梁连接木桩，形成栅栏门
        if not active and stakeCount >= 2 then
            local beamW = 4   -- 横梁粗细
            local beamR, beamG, beamB = 95, 85, 70  -- 横梁色（暖灰棕）
            local first = stakeCoords[1]
            local last  = stakeCoords[stakeCount]

            if pos.horizontal then
                -- 水平排列的桩：画一条水平横梁
                local beamY = first.y - stakeH * 0.6  -- 横梁在桩高60%处
                if dir == "south" then
                    beamY = first.y + stakeH * 0.6
                end
                -- 横梁主体
                nvgBeginPath(nvg)
                nvgRoundedRect(nvg, first.x - sk.WIDTH / 2, beamY - beamW / 2,
                    last.x - first.x + sk.WIDTH, beamW, 1.5)
                nvgFillColor(nvg, nvgRGBA(beamR, beamG, beamB, 220))
                nvgFill(nvg)
                -- 横梁高光（上边 1px）
                nvgBeginPath(nvg)
                nvgRect(nvg, first.x - sk.WIDTH / 2, beamY - beamW / 2,
                    last.x - first.x + sk.WIDTH, 1)
                nvgFillColor(nvg, nvgRGBA(255, 255, 255, 40))
                nvgFill(nvg)
            else
                -- 垂直排列的桩：画一条垂直横梁
                local beamX = first.x - stakeH * 0.6
                if dir == "east" then
                    beamX = first.x + stakeH * 0.6
                end
                nvgBeginPath(nvg)
                nvgRoundedRect(nvg, beamX - beamW / 2, first.y - sk.WIDTH / 2,
                    beamW, last.y - first.y + sk.WIDTH, 1.5)
                nvgFillColor(nvg, nvgRGBA(beamR, beamG, beamB, 220))
                nvgFill(nvg)
                nvgBeginPath(nvg)
                nvgRect(nvg, beamX - beamW / 2, first.y - sk.WIDTH / 2,
                    1, last.y - first.y + sk.WIDTH)
                nvgFillColor(nvg, nvgRGBA(255, 255, 255, 40))
                nvgFill(nvg)
            end
        end
    end
end
CMR.drawStakes = drawStakes

return CMR
