-- ============================================================================
-- TitleMenuItems — 标题菜单项工厂
-- 直角梯形选中态（左边竖直，右边内收）+ 图标+双行文字 + 等比缩放
-- ============================================================================

local UI = require("urhox-libs/UI")

local M = {}

-- 图标路径
M.ICONS = {
    continue = "image/icon_continue_v2_20260426001151.png",
    newgame  = "image/icon_newgame_v2_20260426001153.png",
    rules    = "image/icon_rules_v2_20260426001152.png",
    codex    = "image/icon_codex_v2_20260426001231.png",
    career   = "image/icon_career_v2_20260426001232.png",
    settings = "image/icon_settings_v2_20260426001229.png",
    quit     = "image/icon_quit_v2_20260426001230.png",
    abandon  = "image/icon_close_lg.png",
}

-- 默认布局常量（可被 cfg 覆盖）
local DEF_W = 260
local DEF_H = 50
local DEF_ICON = 36
local DEF_FS = 15
local DEF_SUB_FS = 9
local SKEW_RATIO = 0.25  -- 直角梯形：右边内收量 = h * SKEW_RATIO

-- 颜色常量
local CLR_LABEL_SEL      = { 255, 255, 255, 255 }
local CLR_LABEL_UNSEL    = { 230, 225, 240, 230 }
local CLR_SUB_SEL        = { 220, 210, 240, 200 }
local CLR_SUB_UNSEL      = { 180, 175, 200, 150 }
local ICON_OPC_SEL       = 1.0
local ICON_OPC_UNSEL     = 0.65

-- 直角梯形渐变色（紫色主题 hue≈278）
local FILL_R, FILL_G, FILL_B = 130, 80, 200
local HL_R, HL_G, HL_B       = 210, 180, 255  -- 高光
local EDGE_R, EDGE_G, EDGE_B = 180, 120, 255  -- 左边缘

-- 呼吸虚线边框参数
local BREATH_CLR_R, BREATH_CLR_G, BREATH_CLR_B = 200, 160, 255
local BREATH_BASE_ALPHA = 0.70  -- 提高基础可见度
local BREATH_LINE_W = 1.8       -- 加粗主线
local BREATH_GLOW_W = 5.0       -- 发光外圈宽度
-- 累计时间（模块级，所有项共享同一呼吸节奏）
local breathTime_ = 0

--- 沿线段绘制呼吸虚线（dash 长度和透明度随时间变化）
---@param nvg userdata
---@param ax number 起点x
---@param ay number 起点y
---@param bx number 终点x
---@param by number 终点y
---@param seed number 每条边不同的相位偏移
local function renderBreathDashes(nvg, ax, ay, bx, by, seed)
    local dx, dy = bx - ax, by - ay
    local len = math.sqrt(dx * dx + dy * dy)
    if len < 2 then return end

    local t = breathTime_
    local cursor = 0

    while cursor < len do
        -- 每段 dash 的长度：8~20px，随时间+位置波动
        local phase = t * 0.7 + cursor * 0.05 + seed
        local dashLen = 8 + 12 * (0.5 + 0.5 * math.sin(phase * 1.3))
        -- 间隔：6~14px
        local gapLen  = 6 + 8 * (0.5 + 0.5 * math.cos(phase * 0.9 + 1.7))

        -- 每段 dash 的透明度：波动呼吸
        local alphaWave = 0.5 + 0.5 * math.sin(phase * 1.1 + seed * 2.3)
        alphaWave = alphaWave * alphaWave  -- 平方让低值更多
        local alpha = math.floor(40 + 180 * alphaWave * BREATH_BASE_ALPHA)

        local dashEnd = math.min(cursor + dashLen, len)
        local frac0 = cursor / len
        local frac1 = dashEnd / len
        local x0 = ax + dx * frac0
        local y0 = ay + dy * frac0
        local x1 = ax + dx * frac1
        local y1 = ay + dy * frac1

        -- 发光外圈（宽模糊、低透明度）
        local glowAlpha = math.floor(alpha * 0.3)
        if glowAlpha > 2 then
            nvgBeginPath(nvg)
            nvgMoveTo(nvg, x0, y0)
            nvgLineTo(nvg, x1, y1)
            nvgStrokeColor(nvg, nvgRGBA(BREATH_CLR_R, BREATH_CLR_G, BREATH_CLR_B, glowAlpha))
            nvgStrokeWidth(nvg, BREATH_GLOW_W)
            nvgStroke(nvg)
        end

        -- 实线主体
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, x0, y0)
        nvgLineTo(nvg, x1, y1)
        nvgStrokeColor(nvg, nvgRGBA(BREATH_CLR_R, BREATH_CLR_G, BREATH_CLR_B, alpha))
        nvgStrokeWidth(nvg, BREATH_LINE_W)
        nvgStroke(nvg)

        cursor = dashEnd + gapLen
    end
end

local BREATH_EDGE_SHRINK = 50  -- 斜边整体平移内收量(px)

--- 渲染呼吸虚线边框（沿梯形四边）
---@param nvg userdata
---@param x number
---@param y number
---@param w number
---@param h number
local function renderBreathBorder(nvg, x, y, w, h)
    local shrinkW = w - BREATH_EDGE_SHRINK  -- 整体右侧内收，斜边角度不变
    local skew = h * SKEW_RATIO
    -- 四个顶点：左上、右上、右下、左下
    local p1x, p1y = x, y
    local p2x, p2y = x + shrinkW, y
    local p3x, p3y = x + shrinkW - skew, y + h
    local p4x, p4y = x, y + h

    -- 左直角边：常亮底线（确保始终可见）
    nvgBeginPath(nvg)
    nvgMoveTo(nvg, p1x + 0.5, p1y + 1)
    nvgLineTo(nvg, p4x + 0.5, p4y - 1)
    nvgStrokeColor(nvg, nvgRGBA(BREATH_CLR_R, BREATH_CLR_G, BREATH_CLR_B, math.floor(60 * BREATH_BASE_ALPHA)))
    nvgStrokeWidth(nvg, 1.2)
    nvgStroke(nvg)

    -- 四条边，各用不同 seed 让相位错开
    renderBreathDashes(nvg, p1x, p1y, p2x, p2y, 0.0)   -- 上边
    renderBreathDashes(nvg, p2x, p2y, p3x, p3y, 3.7)   -- 右斜边
    renderBreathDashes(nvg, p3x, p3y, p4x, p4y, 7.1)   -- 下边
    renderBreathDashes(nvg, p4x, p4y, p1x, p1y, 11.3)  -- 左直角边（叠加呼吸虚线）
end

--- 渲染直角梯形填充（hover 时的渐变背景 + 高光线）
---@param nvg userdata
---@param x number
---@param y number
---@param w number
---@param h number
local function renderTrapezoid(nvg, x, y, w, h)
    local skew = h * SKEW_RATIO

    -- 直角梯形路径：左边竖直（直角），右边内收
    nvgBeginPath(nvg)
    nvgMoveTo(nvg, x, y)
    nvgLineTo(nvg, x + w, y)
    nvgLineTo(nvg, x + w - skew, y + h)
    nvgLineTo(nvg, x, y + h)
    nvgClosePath(nvg)

    -- 从左到右线性渐变填充（左侧亮 → 右侧透明）
    local paint = nvgLinearGradient(nvg, x, y, x + w, y,
        nvgRGBA(FILL_R, FILL_G, FILL_B, 110),
        nvgRGBA(FILL_R, FILL_G, FILL_B, 0))
    nvgFillPaint(nvg, paint)
    nvgFill(nvg)

    -- 左边缘高光竖线（强调直角边）
    nvgBeginPath(nvg)
    nvgMoveTo(nvg, x + 0.5, y + 2)
    nvgLineTo(nvg, x + 0.5, y + h - 2)
    nvgStrokeColor(nvg, nvgRGBA(EDGE_R, EDGE_G, EDGE_B, 80))
    nvgStrokeWidth(nvg, 1.5)
    nvgStroke(nvg)

    -- 顶部高光线
    nvgBeginPath(nvg)
    nvgMoveTo(nvg, x + 4, y + 0.5)
    nvgLineTo(nvg, x + w - 4, y + 0.5)
    nvgStrokeColor(nvg, nvgRGBA(HL_R, HL_G, HL_B, 45))
    nvgStrokeWidth(nvg, 1)
    nvgStroke(nvg)
end

--- 创建菜单项
---@param cfg {id:string, icon:string?, label:string, sublabel:string, onClick:function?, visible:boolean?, abandonClick:function?, width:number?, height:number?, fontSize:number?, subFontSize:number?, iconSize:number?}
---@return Widget
function M.CreateItem(cfg)
    local iconPath = cfg.icon or M.ICONS[cfg.id] or ""
    local itemW   = cfg.width       or DEF_W
    local itemH   = cfg.height      or DEF_H
    local iconSz  = cfg.iconSize    or DEF_ICON
    local fontSize = cfg.fontSize   or DEF_FS
    local subFS   = cfg.subFontSize or DEF_SUB_FS

    -- 呼吸虚线边框（始终可见，30% 若隐若现）
    local borderBg = UI.Panel {
        id = cfg.id .. "_borderBg",
        position = "absolute", left = -8, top = 0,
        width = itemW + 16, height = itemH,
        pointerEvents = "none",
    }
    -- 呼吸虚线边框已去掉（保留 borderBg 占位，梯形形状由 paraBg 提供）

    -- 直角梯形背景（hover 时由事件控制显隐）
    local paraBg = UI.Panel {
        id = cfg.id .. "_paraBg",
        position = "absolute", left = -8, top = 0,
        width = itemW + 16, height = itemH,
        pointerEvents = "none",
        visibility = "hidden",
    }
    paraBg.Render = function(self, nvg)
        if self.visibility == "hidden" then return end
        local l = self:GetAbsoluteLayout()
        if not l or l.w <= 0 or l.h <= 0 then return end
        nvgSave(nvg)
        renderTrapezoid(nvg, l.x, l.y, l.w, l.h)
        nvgRestore(nvg)
    end

    -- 图标
    local iconWidget = UI.Panel {
        id = cfg.id .. "_icon",
        width = iconSz, height = iconSz,
        backgroundImage = iconPath,
        backgroundFit = "contain",
        opacity = ICON_OPC_UNSEL,
        transition = "opacity 0.15s easeOut",
        flexShrink = 0,
    }

    -- 文字
    local mainLabel = UI.Label {
        id = cfg.id .. "_mainLabel",
        text = cfg.label,
        fontSize = fontSize, fontColor = CLR_LABEL_UNSEL,
        fontFamily = "heiti", fontWeight = "bold",
        textStroke = { width = 1.5, color = { 0, 0, 0, 160 } },
    }
    local subLabel = UI.Label {
        id = cfg.id .. "_subLabel",
        text = cfg.sublabel,
        fontSize = subFS, fontColor = CLR_SUB_UNSEL,
        letterSpacing = 1.5,
    }

    local children = {
        borderBg,
        paraBg,
        iconWidget,
        UI.Panel {
            gap = 2, flexShrink = 1,
            children = { mainLabel, subLabel },
        },
    }

    -- 弃赛按钮（仅继续比赛项）
    if cfg.abandonClick then
        children[#children + 1] = UI.Panel {
            id = cfg.id .. "_abandonX",
            width = 26, height = 26,
            backgroundImage = M.ICONS.abandon,
            backgroundFit = "contain",
            imageTint = { 220, 60, 60, 255 },
            opacity = 0.35,
            marginLeft = 8,
            cursor = "pointer",
            transition = "opacity 0.15s easeOut, scale 0.1s easeOut",
            onPointerEnter = function(ev, self) self:SetStyle({ opacity = 0.8 }) end,
            onPointerLeave = function(ev, self) self:SetStyle({ opacity = 0.35 }) end,
            onPointerDown = function(ev, self) self:SetStyle({ scale = 0.85 }) end,
            onPointerUp = function(ev, self) self:SetStyle({ scale = 1.0 }) end,
            onClick = function()
                if cfg.abandonClick then cfg.abandonClick() end
            end,
        }
    end

    -- 容器
    local item = UI.Panel {
        id = cfg.id,
        flexDirection = "row", alignItems = "center",
        width = itemW, height = itemH,
        paddingLeft = 16, paddingRight = 8, gap = 12,
        overflow = "hidden",
        opacity = 0, translateY = 10,
        visible = cfg.visible ~= false,
        transition = "opacity 0.35s easeOut, translateY 0.35s easeOut, scale 0.1s easeOut",
        cursor = "pointer",
        onPointerEnter = function(ev, self)
            paraBg.visibility = "visible"
            iconWidget:SetStyle({ opacity = ICON_OPC_SEL })
            mainLabel:SetStyle({ fontColor = CLR_LABEL_SEL })
            subLabel:SetStyle({ fontColor = CLR_SUB_SEL })
        end,
        onPointerLeave = function(ev, self)
            paraBg.visibility = "hidden"
            iconWidget:SetStyle({ opacity = ICON_OPC_UNSEL })
            mainLabel:SetStyle({ fontColor = CLR_LABEL_UNSEL })
            subLabel:SetStyle({ fontColor = CLR_SUB_UNSEL })
            self:SetStyle({ scale = 1.0 })
        end,
        onPointerDown = function(ev, self) self:SetStyle({ scale = 0.97 }) end,
        onPointerUp = function(ev, self) self:SetStyle({ scale = 1.0 }) end,
        onClick = cfg.onClick,
        children = children,
    }

    return item
end

--- 更新呼吸时间（在 TitleScreen.Update 中调用）
---@param dt number
function M.Update(dt)
    breathTime_ = breathTime_ + dt
end

return M
