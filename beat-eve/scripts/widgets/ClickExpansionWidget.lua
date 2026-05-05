-- ============================================================================
-- ClickExpansionWidget - 节点点击扩散霓虹效果 (NanoVG 控件)
-- 从 MapScreen.lua 提取的独立 NanoVG 自定义控件
-- ============================================================================

local UI = require("urhox-libs/UI")

-- ============================================================================
-- 形状生成（与 MapGraphWidget 相同逻辑，精简复用）
-- ============================================================================

local function _genPolygon(sides, radius, offset)
    offset = offset or (-math.pi / 2)
    local v = {}
    for i = 0, sides - 1 do
        local a = offset + (2 * math.pi * i / sides)
        v[i + 1] = { radius * math.cos(a), radius * math.sin(a) }
    end
    return v
end
local function _genStar(pts, outerR, innerR, offset)
    offset = offset or (-math.pi / 2)
    local v = {}
    for i = 0, pts * 2 - 1 do
        local r = (i % 2 == 0) and outerR or innerR
        local a = offset + (math.pi * i / pts)
        v[i + 1] = { r * math.cos(a), r * math.sin(a) }
    end
    return v
end

local EXPAND_SHAPES = {
    battle    = function(r) return _genPolygon(6, r) end,
    elite     = function(r) return _genStar(8, r, r * 0.6) end,
    rest      = function(r) return _genStar(6, r, r * 0.75) end,
    shop      = function(r) return _genPolygon(4, r) end,
    encounter = function(r) return _genStar(5, r, r * 0.45) end,
    boss      = function(r) return _genStar(8, r * 1.2, r * 0.55) end,
}
local EXPAND_DIR = {
    battle = 1, elite = -1, rest = 1, shop = -1, encounter = 1, boss = -1,
}
local EXPAND_DURATION = 0.55  -- 秒

-- ============================================================================
-- ClickExpansionWidget
-- ============================================================================

local ClickExpansionWidget = UI.Widget:Extend("ClickExpansionWidget")

ClickExpansionWidget.DURATION = EXPAND_DURATION

function ClickExpansionWidget:Init(props)
    props = props or {}
    props.pointerEvents = "none"
    UI.Widget.Init(self, props)
    self.active_ = false
    self.elapsed_ = 0
    self.cx_ = 0
    self.cy_ = 0
    self.nodeType_ = "battle"
    self.color_ = { 200, 180, 255 }
end

function ClickExpansionWidget:Start(cx, cy, nodeType, typeColor)
    self.active_ = true
    self.elapsed_ = 0
    self.cx_ = cx
    self.cy_ = cy
    self.nodeType_ = nodeType
    self.color_ = { typeColor[1], typeColor[2], typeColor[3] }
end

function ClickExpansionWidget:OnUpdate(dt)
    if not self.active_ then return end
    self.elapsed_ = self.elapsed_ + dt
    if self.elapsed_ >= EXPAND_DURATION then
        self.active_ = false
    end
end

function ClickExpansionWidget:Render(nvg)
    if not self.active_ then return end
    local l = self:GetAbsoluteLayout()
    if not l then return end

    local t = self.elapsed_ / EXPAND_DURATION
    local cx, cy = self.cx_, self.cy_
    local c = self.color_
    local genFunc = EXPAND_SHAPES[self.nodeType_] or EXPAND_SHAPES.battle
    local dir = EXPAND_DIR[self.nodeType_] or 1

    -- 不再画自己的暗幕——由 ScreenTransition 的 corner wipe 黑幕接管

    -- 扩散缓动 ease-in quadratic（加速扩散）
    local scaleT = t * t
    local maxRadius = math.max(l.w, l.h) * 0.9
    local baseRadius = 40

    -- 三层同心扩散环（有时间差，制造霓虹拖尾）
    for ring = 1, 3 do
        local ringDelay = (ring - 1) * 0.06
        local ringT = math.max(0, t - ringDelay)
        if ringT <= 0 then goto nextRing end
        local rt = ringT / (EXPAND_DURATION - ringDelay)
        rt = math.min(1, rt)
        local rScaleT = rt * rt

        local radius = baseRadius + (maxRadius - baseRadius) * rScaleT

        -- Alpha：先亮后暗
        local alpha
        if rt < 0.25 then
            alpha = rt / 0.25
        else
            alpha = 1.0 - (rt - 0.25) / 0.75
        end
        alpha = alpha * (1.0 - (ring - 1) * 0.25)  -- 外圈更暗

        -- 旋转加速
        local rotSpeed = 15 * dir * (1 + rt * 4)
        local angle = math.rad(self.elapsed_ * rotSpeed)

        local verts = genFunc(radius)

        nvgSave(nvg)
        nvgTranslate(nvg, cx, cy)
        nvgRotate(nvg, angle)

        -- 霓虹光晕层（宽描边）
        local ga = math.floor(alpha * 80)
        if ga > 0 then
            -- 颜色向白色偏移（霓虹感）
            local nr = math.min(255, c[1] + math.floor(60 * rt))
            local ng = math.min(255, c[2] + math.floor(60 * rt))
            local nb = math.min(255, c[3] + math.floor(60 * rt))
            nvgBeginPath(nvg)
            for vi, v in ipairs(verts) do
                if vi == 1 then nvgMoveTo(nvg, v[1], v[2])
                else nvgLineTo(nvg, v[1], v[2]) end
            end
            nvgClosePath(nvg)
            nvgStrokeColor(nvg, nvgRGBA(nr, ng, nb, ga))
            nvgStrokeWidth(nvg, 6 + ring * 2)
            nvgStroke(nvg)
        end

        -- 核心线条
        local ca = math.floor(alpha * 180)
        if ca > 0 then
            nvgBeginPath(nvg)
            for vi, v in ipairs(verts) do
                if vi == 1 then nvgMoveTo(nvg, v[1], v[2])
                else nvgLineTo(nvg, v[1], v[2]) end
            end
            nvgClosePath(nvg)
            nvgStrokeColor(nvg, nvgRGBA(c[1], c[2], c[3], ca))
            nvgStrokeWidth(nvg, 2)
            nvgStroke(nvg)
        end

        nvgRestore(nvg)
        ::nextRing::
    end
end

return ClickExpansionWidget
