-- ============================================================================
-- KeywordTooltip — 关键词释义浮窗（全局单例）
-- 点击技艺卡牌中的彩色关键词后，弹出轻量浮窗显示释义
--
-- 用法:
--   local KeywordTooltip = require("widgets.KeywordTooltip")
--   KeywordTooltip.Show("基调", anchorWidget, root)
--   KeywordTooltip.Hide()
--
-- v1.0 — 2026-04-02
-- ============================================================================

local UI = require("urhox-libs/UI")
local SkillData = require("data.SkillData")
local GT = require("core.GameTheme")
local DMPanel = require("widgets.DMPanel")
local FSC = require("core.FontStyleConfig")
local AudioManager = require("core.AudioManager")

-- ── FSC 注册 ──────────────────────────────────────────────────
FSC.RegisterBatch({
    ["kw.title"]   = { "heiti", 14 },
    ["kw.explain"] = { "serif", 12 },
})

local SFX = AudioManager.SFX

-- ── 内部状态 ──────────────────────────────────────────────────
local state_ = {
    visible = false,
    keyword = nil,      -- 当前显示的关键词
    panel = nil,        -- 浮窗 Widget
    backdrop = nil,     -- 全屏透明点击拦截层
    root = nil,         -- 挂载的根容器
    autoHideTimer = 0,  -- 自动关闭计时
}

local AUTO_HIDE_DELAY = 3.5  -- 秒后自动关闭
local TOOLTIP_WIDTH = 180
local TOOLTIP_HEIGHT = 80

local KeywordTooltip = {}

-- ============================================================================
-- 创建浮窗面板
-- ============================================================================

---@param keyword string
---@param kwColor table {r,g,b}
---@param explain string
---@param x number 屏幕 x 坐标
---@param y number 屏幕 y 坐标
---@return Widget panel
local function createPanel(keyword, kwColor, explain, x, y)
    return UI.Panel {
        position = "absolute",
        left = x, top = y,
        width = TOOLTIP_WIDTH,
        backgroundColor = { 0, 0, 0, 0 },
        borderRadius = 10,
        borderWidth = 1,
        borderColor = { kwColor[1], kwColor[2], kwColor[3], 100 },
        boxShadow = "0 4 16 rgba(0,0,0,0.5)",
        overflow = "hidden",
        opacity = 0,
        scale = 0.92,
        transition = "opacity 0.2s easeOut, scale 0.2s easeOut",
        zIndex = 9000,
        children = {
            -- DMPanel 背景
            DMPanel {
                configKey = "keyword.tooltip",
                position = "absolute", left = 0, top = 0,
                width = "100%", height = "100%",
                pointerEvents = "none",
            },
            -- 内容
            UI.Panel {
                width = "100%",
                padding = 12,
                gap = 4,
                alignItems = "center",
                pointerEvents = "none",
                children = {
                    -- 关键词名称（彩色）
                    FSC.Label("kw.title", {
                        text = keyword,
                        fontColor = { kwColor[1], kwColor[2], kwColor[3], 255 },
                        fontWeight = "bold",
                        textAlign = "center",
                        pointerEvents = "none",
                    }),
                    -- 分隔线
                    UI.Panel {
                        width = "60%", height = 1,
                        backgroundColor = { kwColor[1], kwColor[2], kwColor[3], 60 },
                        pointerEvents = "none",
                    },
                    -- 释义
                    FSC.Label("kw.explain", {
                        text = explain,
                        fontColor = { 210, 200, 230, 220 },
                        textAlign = "center",
                        whiteSpace = "normal",
                        pointerEvents = "none",
                    }),
                },
            },
        },
    }
end

-- ============================================================================
-- Public API
-- ============================================================================

--- 显示关键词释义浮窗
---@param keyword string 关键词（如"基调"）
---@param anchorOrBounds Widget|table|nil 锚定Widget 或 {x,y,w,h} 屏幕坐标
---@param root Widget 挂载的根容器
function KeywordTooltip.Show(keyword, anchorOrBounds, root)
    if not keyword then return end

    -- 获取释义
    local explain = SkillData.KeywordDict[keyword]
    if not explain then
        print("[KeywordTooltip] Unknown keyword: " .. tostring(keyword))
        return
    end

    -- 获取颜色
    local kwColor = SkillData.KeywordColors[keyword] or { 200, 200, 200 }

    -- 先关闭已有浮窗
    KeywordTooltip.Hide()

    state_.root = root
    state_.keyword = keyword
    state_.visible = true
    state_.autoHideTimer = 0

    -- 计算定位：支持 Widget 或 {x,y,w,h} bounds
    local tipX, tipY = 100, 100
    local bl = nil
    if anchorOrBounds then
        if anchorOrBounds.GetAbsoluteLayout then
            -- Widget：获取其绝对布局
            bl = anchorOrBounds:GetAbsoluteLayout()
        elseif anchorOrBounds.x and anchorOrBounds.y then
            -- 直接传入的 {x,y,w,h} bounds（来自 NanoVG 热区）
            bl = anchorOrBounds
        end
    end
    if bl then
        local bw = bl.w or 0
        local bh = bl.h or 0
        -- 默认在锚定元素上方
        tipX = bl.x + (bw - TOOLTIP_WIDTH) / 2
        tipY = bl.y - TOOLTIP_HEIGHT - 8

        -- 边界检测：超出上边界则放到下方
        if tipY < 8 then
            tipY = bl.y + bh + 8
        end
        -- 超出左右边界
        if tipX < 8 then tipX = 8 end
        local screenW = 800
        pcall(function()
            screenW = UI.GetWidth() or 800
        end)
        if tipX + TOOLTIP_WIDTH > screenW - 8 then
            tipX = screenW - TOOLTIP_WIDTH - 8
        end
    end

    -- 全屏透明背景（点击任意位置关闭）
    state_.backdrop = UI.Panel {
        position = "absolute",
        left = 0, top = 0,
        width = "100%", height = "100%",
        backgroundColor = { 0, 0, 0, 0 },
        zIndex = 8999,
        onClick = function()
            KeywordTooltip.Hide()
        end,
    }
    root:AddChild(state_.backdrop)

    -- 浮窗面板
    state_.panel = createPanel(keyword, kwColor, explain, tipX, tipY)
    root:AddChild(state_.panel)

    -- 播放音效
    AudioManager.PlaySFX(SFX.UI_CLICK, 0.3)

    -- 淡入动画（下一帧触发 transition）
    -- 使用 timer 延迟设置目标样式
    state_._fadeInPending = true
end

--- 隐藏关键词释义浮窗
function KeywordTooltip.Hide()
    if state_.panel then
        -- 直接移除（transition 0.2s 不需要等待，体验已足够流畅）
        if state_.root then
            pcall(function() state_.root:RemoveChild(state_.panel) end)
            pcall(function() state_.root:RemoveChild(state_.backdrop) end)
        end
        state_.panel = nil
        state_.backdrop = nil
    end
    state_.visible = false
    state_.keyword = nil
    state_._fadeInPending = false
end

--- 检查是否可见
---@return boolean
function KeywordTooltip.IsVisible()
    return state_.visible
end

--- 每帧更新（由外部调用或注册到 UI 系统）
---@param dt number
function KeywordTooltip.Update(dt)
    if not state_.visible then return end

    -- 淡入（首帧延迟设置样式触发 transition）
    if state_._fadeInPending and state_.panel then
        state_.panel:SetStyle({ opacity = 1, scale = 1.0 })
        state_._fadeInPending = false
    end

    -- 自动关闭计时
    state_.autoHideTimer = state_.autoHideTimer + dt
    if state_.autoHideTimer >= AUTO_HIDE_DELAY then
        KeywordTooltip.Hide()
    end
end

--- 获取当前关键词
---@return string|nil
function KeywordTooltip.GetKeyword()
    return state_.keyword
end

return KeywordTooltip
