-- ============================================================================
-- MapGraphWidget - 地图网状图 NanoVG 渲染控件
-- 绘制节点之间的连线、节点圆形图标、状态高亮
-- ============================================================================

local UI = require("urhox-libs/UI")
local MapData = require("data.MapData")
local FSC = require("core.FontStyleConfig")

local MapGraphWidget = UI.Widget:Extend("MapGraphWidget")
FSC.Register("map.node_icon", "sans", 27)
FSC.Register("map.node_label", "sans", 14)
FSC.Register("map.layer", "sans", 12)

-- ============================================================================
-- 常量
-- ============================================================================

local NODE_RADIUS = 30

-- 节点状态颜色（紫色系）
local STATE_COLORS_CLASSIC = {
    completed = {
        fill = { 50, 140, 70, 220 },
        border = { 68, 255, 68, 200 },
        icon = { 200, 255, 200, 255 },
    },
    current = {
        fill = { 90, 50, 160, 240 },
        border = { 212, 165, 255, 255 },
        icon = { 255, 255, 255, 255 },
    },
    locked = {
        fill = { 60, 58, 66, 210 },
        border = { 140, 135, 150, 200 },
        icon = { 180, 175, 190, 220 },
    },
    boss = {
        fill = { 140, 40, 40, 220 },
        border = { 255, 180, 60, 255 },
        icon = { 255, 255, 255, 255 },
    },
}

-- 连线颜色
local EDGE_COLORS_CLASSIC = {
    completed = { 68, 255, 68, 200 },
    available = { 212, 165, 255, 180 },
    locked    = { 120, 100, 160, 140 },
}

--- 获取当前主题的颜色集
local function GetStateColors()
    return STATE_COLORS_CLASSIC
end

local function GetEdgeColors()
    return EDGE_COLORS_CLASSIC
end

--- 辅助：从 {r,g,b,a} 表创建 NVG 颜色
local function rgba(c)
    return nvgRGBA(c[1], c[2], c[3], c[4])
end

-- ============================================================================
-- 装饰花纹：多边形形状生成
-- ============================================================================

--- 正多边形顶点（默认顶点朝上）
local function genPolygonVerts(sides, radius, offset)
    offset = offset or (-math.pi / 2)
    local verts = {}
    for i = 0, sides - 1 do
        local a = offset + (2 * math.pi * i / sides)
        verts[i + 1] = { radius * math.cos(a), radius * math.sin(a) }
    end
    return verts
end

--- 星形顶点（外圈/内圈交替）
local function genStarVerts(points, outerR, innerR, offset)
    offset = offset or (-math.pi / 2)
    local verts = {}
    for i = 0, points * 2 - 1 do
        local r = (i % 2 == 0) and outerR or innerR
        local a = offset + (math.pi * i / points)
        verts[i + 1] = { r * math.cos(a), r * math.sin(a) }
    end
    return verts
end

--- 各节点类型的花纹配置
local PATTERN_CONFIG = {
    battle = {
        gen = function(r) return genPolygonVerts(6, r) end,
        speed = 12,        -- °/s（基础速度，解锁×2）
        strokeW = 1.2, glowW = 4,
    },
    elite = {
        gen = function(r) return genStarVerts(8, r, r * 0.6) end,
        speed = 10,
        strokeW = 1.2, glowW = 5,
    },
    rest = {
        gen = function(r) return genStarVerts(6, r, r * 0.75) end,
        speed = 15,
        strokeW = 1.2, glowW = 4,
    },
    shop = {
        gen = function(r) return genPolygonVerts(4, r) end,
        speed = 8,
        strokeW = 1.2, glowW = 4,
    },
    encounter = {
        gen = function(r) return genStarVerts(5, r, r * 0.45) end,
        speed = 12,
        strokeW = 1.2, glowW = 4,
    },
    boss = {
        gen = function(r) return genStarVerts(8, r * 1.2, r * 0.55) end,
        speed = 6,
        strokeW = 1.5, glowW = 6,
    },
}

--- 花纹颜色（取自节点类型色，不同状态不同亮度）
local PATTERN_ALPHA = {
    locked    = 60,   -- 解锁亮度的 ~80%
    completed = 75,
    current   = 90,   -- 会叠加脉冲
    boss      = 100,
}

--- 花纹半径 = 节点半径 + 额外偏移
local PATTERN_RADIUS_OFFSET = 10   -- 30 + 10 = 40

--- 绘制实线闭合多边形（单次 stroke）
local function drawSolidShape(nvg, verts)
    nvgBeginPath(nvg)
    for i, v in ipairs(verts) do
        if i == 1 then nvgMoveTo(nvg, v[1], v[2])
        else nvgLineTo(nvg, v[1], v[2]) end
    end
    nvgClosePath(nvg)
    nvgStroke(nvg)
end

-- ============================================================================
-- Init
-- ============================================================================

function MapGraphWidget:Init(props)
    props = props or {}
    props.pointerEvents = "none"
    UI.Widget.Init(self, props)

    self.enabled_ = true
    self.mapData_ = props.mapData
    self.nodeStates_ = props.nodeStates or {}
    self.completedEdges_ = props.completedEdges or {}
    self.currentPath_ = props.currentPath or {}
    self.pulseTimer_ = 0
    self.nodeMap_ = nil  -- 缓存节点ID→节点映射
    self.nodeMapDirty_ = true  -- 脏标志

    -- I-5: 灯串入场动画
    self.entranceElapsed_ = nil   -- nil=无动画, 数字=正在播放
    self.entranceDone_ = true     -- true=全部可见
end

function MapGraphWidget:SetEnabled(enabled)
    self.enabled_ = enabled
end

function MapGraphWidget:UpdateStates(nodeStates, completedEdges, currentPath)
    self.nodeStates_ = nodeStates or self.nodeStates_
    self.completedEdges_ = completedEdges or self.completedEdges_
    self.currentPath_ = currentPath or self.currentPath_
end

--- 设置地图数据（更新时标记 nodeMap 需要重建）
function MapGraphWidget:SetMapData(mapData)
    self.mapData_ = mapData
    self.nodeMapDirty_ = true
end

--- 获取或重建 nodeMap 缓存
function MapGraphWidget:_GetNodeMap()
    if not self.nodeMapDirty_ and self.nodeMap_ then
        return self.nodeMap_
    end
    local map = self.mapData_
    if not map then return {} end
    local nodeMap = {}
    for layer = 1, map.totalLayers do
        for _, node in ipairs(map.layers[layer].nodes) do
            nodeMap[node.id] = node
        end
    end
    self.nodeMap_ = nodeMap
    self.nodeMapDirty_ = false
    return nodeMap
end

--- I-5: 启动灯串入场动画
function MapGraphWidget:StartEntrance()
    self.entranceElapsed_ = 0
    self.entranceDone_ = false
end

--- I-5: 获取某层节点的显示 alpha（0~1）
--- 层1在底部先亮，逐层向上，每层间隔 30ms
function MapGraphWidget:_GetLayerAlpha(layer)
    if self.entranceDone_ then return 1.0 end
    if self.entranceElapsed_ == nil then return 1.0 end
    local totalLayers = self.mapData_ and self.mapData_.totalLayers or 15
    -- 层1最先亮（底部），层N最后亮（顶部）
    local revealTime = (layer - 1) * 0.03
    local fadeIn = 0.18  -- 每个节点 0.18s 渐入
    local elapsed = self.entranceElapsed_ - revealTime
    if elapsed < 0 then return 0.0 end
    if elapsed >= fadeIn then return 1.0 end
    return elapsed / fadeIn
end

--- I-5+: 花纹渐入进度（0~1），在灯串亮完后延迟启动
function MapGraphWidget:_GetPatternProgress(layer)
    if self.entranceDone_ then return 1.0 end
    if self.entranceElapsed_ == nil then return 1.0 end
    local lanternDone = (layer - 1) * 0.03 + 0.18
    local patternStart = lanternDone + 0.10   -- 灯串亮完后 100ms
    local patternDur = 0.30                    -- 300ms 旋转放大渐入
    local elapsed = self.entranceElapsed_ - patternStart
    if elapsed < 0 then return 0.0 end
    if elapsed >= patternDur then return 1.0 end
    return elapsed / patternDur
end

function MapGraphWidget:OnUpdate(dt)
    if not self.enabled_ then return end
    self.pulseTimer_ = self.pulseTimer_ + dt

    -- I-5: 灯串 + 花纹入场计时
    if self.entranceElapsed_ ~= nil and not self.entranceDone_ then
        self.entranceElapsed_ = self.entranceElapsed_ + dt
        -- 包含花纹渐入时间：灯串 + 延迟100ms + 花纹300ms
        local totalLayers = self.mapData_ and self.mapData_.totalLayers or 15
        local totalDur = (totalLayers - 1) * 0.03 + 0.18 + 0.10 + 0.30
        if self.entranceElapsed_ >= totalDur then
            self.entranceDone_ = true
        end
    end
end

-- ============================================================================
-- 坐标计算（层1在顶部，层15在底部，方便滚动）
-- ============================================================================

local TOP_PAD = 30
local BOTTOM_PAD = 30

--- 获取节点在控件内的像素坐标
function MapGraphWidget:GetNodePixelPos(node, layoutW, layoutH)
    local px = node.x * layoutW
    local usableH = layoutH - TOP_PAD - BOTTOM_PAD
    local t = (node.layer - 1) / (self.mapData_.totalLayers - 1)
    -- 层1在底部，层15(Boss)在顶部
    local py = TOP_PAD + (1 - t) * usableH
    return px, py
end

-- ============================================================================
-- 渲染
-- ============================================================================

function MapGraphWidget:Render(nvg)
    local l = self:GetAbsoluteLayout()
    if not l then return end
    local x, y, w, h = l.x or 0, l.y or 0, l.w or 0, l.h or 0
    if w <= 0 or h <= 0 then return end
    if not self.enabled_ or not self.mapData_ then return end

    nvgSave(nvg)
    nvgIntersectScissor(nvg, x, y, w, h)

    -- 暗色遮罩已移到 MapScreen root 层全屏覆盖，此处不再重复绘制

    self:_DrawEdges(nvg, x, y, w, h)
    self:_DrawNodes(nvg, x, y, w, h)

    nvgRestore(nvg)
end

-- ============================================================================
-- 贝塞尔曲线辅助：采样点用于虚线绘制
-- ============================================================================

--- 三次贝塞尔曲线插值
local function bezierPoint(t, p0, p1, p2, p3)
    local u = 1 - t
    return u*u*u*p0 + 3*u*u*t*p1 + 3*u*t*t*p2 + t*t*t*p3
end

--- 沿贝塞尔曲线绘制虚线
--- dashLen: 线段长度, gapLen: 间隔长度
--- 优化：预分配复用数组，消除 ptIdx 重置的 O(n²) 问题

-- 预分配采样点和累积弧长数组（模块级复用，避免每次调用分配）
local DASHED_STEPS = 48
local dashedPtsX_ = {}
local dashedPtsY_ = {}
local dashedCumLen_ = { [1] = 0 }
for i = 1, DASHED_STEPS + 1 do
    dashedPtsX_[i] = 0
    dashedPtsY_[i] = 0
    dashedCumLen_[i] = 0
end

local function drawDashedBezier(nvg, x1, y1, cx1, cy1, cx2, cy2, x2, y2, color, lineWidth, dashLen, gapLen)
    -- 采样点并计算累积弧长（复用预分配数组）
    for i = 0, DASHED_STEPS do
        local t = i / DASHED_STEPS
        local px = bezierPoint(t, x1, cx1, cx2, x2)
        local py = bezierPoint(t, y1, cy1, cy2, y2)
        local idx = i + 1
        dashedPtsX_[idx] = px
        dashedPtsY_[idx] = py
        if i > 0 then
            local dx = px - dashedPtsX_[i]
            local dy = py - dashedPtsY_[i]
            dashedCumLen_[idx] = dashedCumLen_[i] + math.sqrt(dx * dx + dy * dy)
        end
    end
    dashedCumLen_[1] = 0

    local totalLen = dashedCumLen_[DASHED_STEPS + 1]
    local segLen = dashLen + gapLen
    local dist = 0
    -- ptIdx 保持单调递增，不再在每段 dash 内重置（O(n) 总计）
    local ptIdx = 1

    --- 在累积弧长数组中查找 dist 对应的插值点（单调前进）
    local function getPointAtDist(d)
        while ptIdx < DASHED_STEPS + 1 and dashedCumLen_[ptIdx + 1] < d do
            ptIdx = ptIdx + 1
        end
        if ptIdx >= DASHED_STEPS + 1 then return dashedPtsX_[DASHED_STEPS + 1], dashedPtsY_[DASHED_STEPS + 1] end
        local segStart = dashedCumLen_[ptIdx]
        local segEnd = dashedCumLen_[ptIdx + 1]
        local frac = 0
        if segEnd > segStart then frac = (d - segStart) / (segEnd - segStart) end
        local ax = dashedPtsX_[ptIdx] + (dashedPtsX_[ptIdx + 1] - dashedPtsX_[ptIdx]) * frac
        local ay = dashedPtsY_[ptIdx] + (dashedPtsY_[ptIdx + 1] - dashedPtsY_[ptIdx]) * frac
        return ax, ay
    end

    -- 砂岩渐变风格：状态色混合暖米色基底，圆角线帽
    local stoneBase = { 215, 200, 175 }  -- 暖米色/砂岩基底
    local blend = 0.45  -- 状态色混合比例
    local sr = math.floor(stoneBase[1] * (1 - blend) + color[1] * blend)
    local sg = math.floor(stoneBase[2] * (1 - blend) + color[2] * blend)
    local sb = math.floor(stoneBase[3] * (1 - blend) + color[3] * blend)
    -- 亮端 / 暗端（模拟石块光影）
    local lightColor = nvgRGBA(
        math.min(255, sr + 20), math.min(255, sg + 20), math.min(255, sb + 20), color[4])
    local darkColor = nvgRGBA(
        math.max(0, sr - 25), math.max(0, sg - 25), math.max(0, sb - 25), color[4])

    nvgLineCap(nvg, NVG_ROUND)
    nvgStrokeWidth(nvg, lineWidth)

    while dist < totalLen do
        local dashEnd = math.min(dist + dashLen, totalLen)
        local sx, sy = getPointAtDist(dist)
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, sx, sy)
        local step = 2
        local d = dist + step
        while d < dashEnd do
            local mx, my = getPointAtDist(d)
            nvgLineTo(nvg, mx, my)
            d = d + step
        end
        local ex, ey = getPointAtDist(dashEnd)
        nvgLineTo(nvg, ex, ey)

        -- 沿 dash 方向的渐变（亮→暗，模拟石块光影）
        local grad = nvgLinearGradient(nvg, sx, sy, ex, ey, lightColor, darkColor)
        nvgStrokePaint(nvg, grad)
        nvgStroke(nvg)

        dist = dist + segLen
    end

    -- 恢复默认线帽
    nvgLineCap(nvg, NVG_BUTT)
end

-- ============================================================================
-- 绘制连线（虚线）
-- ============================================================================

function MapGraphWidget:_DrawEdges(nvg, ox, oy, w, h)
    local map = self.mapData_

    -- 使用缓存的 nodeMap（仅在 mapData 变化时重建）
    local nodeMap = self:_GetNodeMap()

    for _, edge in ipairs(map.edges) do
        local fromNode = nodeMap[edge.from]
        local toNode = nodeMap[edge.to]
        if not fromNode or not toNode then goto nextEdge end

        -- I-5: 连线 alpha 取两端较晚亮的层
        local edgeAlpha = math.min(
            self:_GetLayerAlpha(fromNode.layer),
            self:_GetLayerAlpha(toNode.layer))
        if edgeAlpha <= 0 then goto nextEdge end

        local x1, y1 = self:GetNodePixelPos(fromNode, w, h)
        local x2, y2 = self:GetNodePixelPos(toNode, w, h)
        x1, y1 = x1 + ox, y1 + oy
        x2, y2 = x2 + ox, y2 + oy

        nvgSave(nvg)
        nvgGlobalAlpha(nvg, edgeAlpha)

        local edgeKey = edge.from .. "->" .. edge.to
        local color
        local lineWidth = 3
        local isCompleted = self.completedEdges_[edgeKey]
        local isAvailable = self.currentPath_[edgeKey]
        local edgeColors = GetEdgeColors()

        if isCompleted then
            color = edgeColors.completed
            lineWidth = 4
        elseif isAvailable then
            color = edgeColors.available
            lineWidth = 3.5
        else
            color = edgeColors.locked
            lineWidth = 3
        end

        local cy = (y1 + y2) / 2

        if isCompleted then
            -- 已完成的路径：砂岩渐变实线 + 发光
            local stoneBase = { 215, 200, 175 }
            local bl = 0.45
            local sr = math.floor(stoneBase[1] * (1 - bl) + color[1] * bl)
            local sg = math.floor(stoneBase[2] * (1 - bl) + color[2] * bl)
            local sbb = math.floor(stoneBase[3] * (1 - bl) + color[3] * bl)
            local grad = nvgLinearGradient(nvg, x1, y1, x2, y2,
                nvgRGBA(math.min(255, sr + 20), math.min(255, sg + 20), math.min(255, sbb + 20), color[4]),
                nvgRGBA(math.max(0, sr - 25), math.max(0, sg - 25), math.max(0, sbb - 25), color[4]))

            nvgBeginPath(nvg)
            nvgMoveTo(nvg, x1, y1)
            nvgBezierTo(nvg, x1, cy, x2, cy, x2, y2)
            nvgLineCap(nvg, NVG_ROUND)
            nvgStrokeWidth(nvg, lineWidth)
            nvgStrokePaint(nvg, grad)
            nvgStroke(nvg)
            nvgLineCap(nvg, NVG_BUTT)

            -- 发光
            nvgBeginPath(nvg)
            nvgMoveTo(nvg, x1, y1)
            nvgBezierTo(nvg, x1, cy, x2, cy, x2, y2)
            local glowC = edgeColors.completed
            nvgStrokeColor(nvg, nvgRGBA(glowC[1], glowC[2], glowC[3], 50))
            nvgStrokeWidth(nvg, 8)
            nvgStroke(nvg)
        else
            -- 未完成的路径：虚线
            local dashLen = isAvailable and 24 or 18
            local gapLen = isAvailable and 18 or 14
            drawDashedBezier(nvg, x1, y1, x1, cy, x2, cy, x2, y2,
                color, lineWidth, dashLen, gapLen)
        end

        nvgRestore(nvg)
        ::nextEdge::
    end
end

-- ============================================================================
-- 绘制装饰花纹
-- ============================================================================

--- 绘制单个节点的装饰花纹多边形
---@param nvg userdata
---@param px number 节点屏幕 X
---@param py number 节点屏幕 Y
---@param nodeType string 节点类型
---@param state string 节点状态
---@param progress number 渐入进度 0~1
---@param pulse number 脉冲值 0~1
function MapGraphWidget:_DrawNodePattern(nvg, px, py, nodeType, state, progress, pulse)
    if progress <= 0 then return end
    local cfg = PATTERN_CONFIG[nodeType]
    if not cfg then return end

    -- 渐入缓动 ease-out quadratic
    local eased = 1 - (1 - progress) * (1 - progress)

    -- 花纹半径：节点半径 + 偏移，×1.15 增大，乘以渐入 scale
    local baseR = (NODE_RADIUS + PATTERN_RADIUS_OFFSET) * 1.15
    local r = baseR * eased

    -- 旋转方向：locked=逆时针(-1)，解锁=顺时针(+1)
    -- 旋转速度：解锁=locked 的 2 倍
    local dir = (state == "locked") and -1 or 1
    local speedMult = (state == "locked") and 1 or 2
    local speed = cfg.speed * dir * speedMult
    local entranceBoost = (1 - eased) * 2  -- 渐入时快 3x，稳定后 1x
    local angle = math.rad(self.pulseTimer_ * speed * (1 + entranceBoost))

    -- 花纹颜色：取节点类型定义色
    local typeDef = MapData.NodeTypes[nodeType]
    local tc = typeDef and typeDef.color or { 200, 180, 255, 255 }

    -- alpha 根据状态 + 渐入进度
    local baseAlpha = PATTERN_ALPHA[state] or PATTERN_ALPHA.locked
    if state == "current" then
        baseAlpha = baseAlpha + math.floor(pulse * 25)   -- 脉冲增亮
    end
    local alpha = math.floor(baseAlpha * eased)
    if alpha <= 0 then return end

    -- 生成顶点
    local verts = cfg.gen(r)

    nvgSave(nvg)
    nvgTranslate(nvg, px, py)
    nvgRotate(nvg, angle)

    -- 层 1: 光晕（宽描边低透明度，发光效果）
    local glowAlpha = math.floor(alpha * 0.4)
    if glowAlpha > 0 then
        nvgStrokeColor(nvg, nvgRGBA(tc[1], tc[2], tc[3], glowAlpha))
        nvgStrokeWidth(nvg, cfg.glowW)
        drawSolidShape(nvg, verts)
    end

    -- 层 2: 核心细实线
    nvgStrokeColor(nvg, nvgRGBA(tc[1], tc[2], tc[3], alpha))
    nvgStrokeWidth(nvg, cfg.strokeW)
    drawSolidShape(nvg, verts)

    -- Boss 额外：第二圈更大的花纹
    if nodeType == "boss" then
        local outerR = r * 1.35
        local outerVerts = cfg.gen(outerR)
        local outerAlpha = math.floor(alpha * 0.4)
        nvgStrokeColor(nvg, nvgRGBA(255, 180, 60, outerAlpha))
        nvgStrokeWidth(nvg, 0.8)
        drawSolidShape(nvg, outerVerts)
    end

    nvgRestore(nvg)
end

-- ============================================================================
-- 绘制节点
-- ============================================================================

function MapGraphWidget:_DrawNodes(nvg, ox, oy, w, h)
    local map = self.mapData_
    local pulse = math.sin(self.pulseTimer_ * 2.8) * 0.5 + 0.5
    local stateColors = GetStateColors()

    for layer = 1, map.totalLayers do
        -- I-5: 灯串入场 alpha
        local layerAlpha = self:_GetLayerAlpha(layer)
        if layerAlpha <= 0 then goto nextLayer end

        -- 花纹渐入进度（灯串亮完后延迟启动）
        local patternProgress = self:_GetPatternProgress(layer)

        nvgSave(nvg)
        nvgGlobalAlpha(nvg, layerAlpha)

        for _, node in ipairs(map.layers[layer].nodes) do
            local px, py = self:GetNodePixelPos(node, w, h)
            px, py = px + ox, py + oy

            local state = self.nodeStates_[node.id] or "locked"
            local typeDef = MapData.NodeTypes[node.type]

            local colorSet
            if node.type == "boss" then
                colorSet = stateColors.boss
            else
                colorSet = stateColors[state] or stateColors.locked
            end

            -- ★ 装饰花纹（底层，在节点圆之前绘制，承担发光效果）
            self:_DrawNodePattern(nvg, px, py, node.type, state, patternProgress, pulse)

            local radius = NODE_RADIUS

            -- 当前可选节点：微小脉冲放大（不再画外圈光晕）
            if state == "current" then
                radius = radius + pulse * 2
            end

            -- 节点底色圆
            nvgBeginPath(nvg)
            nvgCircle(nvg, px, py, radius)
            nvgFillColor(nvg, rgba(colorSet.fill))
            nvgFill(nvg)

            -- 边框
            local borderAlpha = colorSet.border[4]
            if state == "current" then
                borderAlpha = math.floor(180 + pulse * 75)
            end
            nvgBeginPath(nvg)
            nvgCircle(nvg, px, py, radius)
            nvgStrokeColor(nvg, nvgRGBA(colorSet.border[1], colorSet.border[2], colorSet.border[3], borderAlpha))
            nvgStrokeWidth(nvg, state == "current" and 3 or 2)
            nvgStroke(nvg)

            -- 图标
            if typeDef then
                nvgFontFace(nvg, FSC.Get("map.node_icon").face)
                nvgFontSize(nvg, FSC.Get("map.node_icon").size)
                nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
                nvgFillColor(nvg, rgba(colorSet.icon))

                if state == "completed" then
                    nvgText(nvg, px, py, "\u{2714}")
                else
                    nvgText(nvg, px, py, typeDef.icon)
                end
            end

            -- 节点类型标签（当前可选节点显示）
            if state == "current" and typeDef then
                nvgFontFace(nvg, FSC.Get("map.node_label").face)
                nvgFontSize(nvg, FSC.Get("map.node_label").size)
                nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_TOP)
                nvgFillColor(nvg, nvgRGBA(220, 200, 255, 230))
                nvgText(nvg, px, py + radius + 4, typeDef.label)
            end

            -- 层号标记（每层最左节点旁边显示）
            if node.index == 1 then
                local dayNum = MapData.GetCountdownDay(layer)
                nvgFontFace(nvg, FSC.Get("map.layer").face)
                nvgFontSize(nvg, FSC.Get("map.layer").size)
                nvgTextAlign(nvg, NVG_ALIGN_RIGHT + NVG_ALIGN_MIDDLE)
                nvgFillColor(nvg, nvgRGBA(150, 130, 180, 160))
                nvgText(nvg, px - radius - 8, py, "D-" .. dayNum)
            end
        end

        nvgRestore(nvg)
        ::nextLayer::
    end
end

return MapGraphWidget

