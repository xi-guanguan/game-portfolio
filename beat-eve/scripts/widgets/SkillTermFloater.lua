-- ============================================================================
-- SkillTermFloater — 技艺卡悬停关键词释义浮窗（全局单例 Widget）
--
-- 鼠标悬停在技艺卡上时，在卡片旁边显示关键词/术语释义面板。
-- 复用 SkillDetailModal 的 DMPanel 磨砂玻璃样式。
--
-- 用法（由 SkillCardWidget 内部调用）:
--   local SkillTermFloater = require("widgets.SkillTermFloater")
--   SkillTermFloater.Show(skill, cardBounds)
--   SkillTermFloater.Hide()
--
-- v1.0 — 2026-04-14
-- ============================================================================

local UI = require("urhox-libs/UI")
local SkillData = require("data.SkillData")
local FSC = require("core.FontStyleConfig")
local DMPanel = require("widgets.DMPanel")
local DMData = require("core.DrawingMachineData")

-- ── FSC 注册（复用 SkillDetailModal 的术语面板字号）──────────
FSC.RegisterBatch({
    ["hover.term_name"] = { "heiti", 12 },
    ["hover.term_desc"] = { "sans",  11 },
})

-- ── 颜色 ──────────────────────────────────────────────────
local COLORS = {
    textSecondary = { 170, 160, 190, 220 },
}

-- ── 常量 ──────────────────────────────────────────────────
local PANEL_W = 160       -- 术语面板宽度
local PANEL_GAP = 10      -- 面板与卡片的间距

--- RGB→Hue（0~360）
---@param r number 0~255
---@param g number 0~255
---@param b number 0~255
---@return number hue 0~360
local function rgbToHue(r, g, b)
    r, g, b = r / 255, g / 255, b / 255
    local max = math.max(r, g, b)
    local min = math.min(r, g, b)
    local d = max - min
    if d < 0.001 then return 278 end
    local h
    if max == r then
        h = ((g - b) / d) % 6
    elseif max == g then
        h = (b - r) / d + 2
    else
        h = (r - g) / d + 4
    end
    h = h * 60
    if h < 0 then h = h + 360 end
    return math.floor(h + 0.5)
end

-- ── 内部状态 ──────────────────────────────────────────────
local state_ = {
    visible = false,
    skillId = nil,
    panel = nil,       -- 挂载到 root 上的容器 Widget
    root = nil,        -- UI root
    cardWidget = nil,  -- 关联的卡片 Widget（用于每帧跟踪位置）
}

local SkillTermFloater = {}

-- ============================================================================
-- 术语条目构建（复用 SkillDetailModal 的视觉样式）
-- ============================================================================

--- 创建单个术语释义条目
---@param word string 词条名
---@param info table { text, color, category }
---@return Widget
local function createTermEntry(word, info)
    local hue = rgbToHue(info.color[1], info.color[2], info.color[3])

    return DMPanel {
        dmParams = DMData.styled("panel_dark", "frosted", {
            hue = hue, brightness = 20, saturation = 50,
            cornerRadius = 8,
        }),
        dmAlpha = 230,
        gap = 3,
        paddingHorizontal = 8, paddingVertical = 6,
        width = "100%",
        pointerEvents = "none",
        children = {
            -- 词条名标签
            DMPanel {
                dmParams = DMData.styled("badge", "emboss", {
                    hue = hue, brightness = 35, saturation = 70,
                    cornerRadius = 5,
                }),
                dmAlpha = 210,
                paddingHorizontal = 6, paddingVertical = 2,
                alignSelf = "flex-start",
                children = {
                    FSC.Label("hover.term_name", {
                        text = word,
                        fontColor = info.color,
                        fontWeight = "bold",
                        whiteSpace = "nowrap",
                        pointerEvents = "none",
                    }),
                },
            },
            -- 释义文本
            FSC.Label("hover.term_desc", {
                text = info.text,
                fontColor = COLORS.textSecondary,
                pointerEvents = "none",
            }),
        },
    }
end

--- 从技艺中提取所有可释义的词条
---@param skill table 技艺定义
---@return Widget[] 词条释义条目列表
local function buildTermEntries(skill)
    local entries = {}
    local seen = {}

    -- 1) 技艺自身的关键词
    local keywords = SkillData.GetKeywords(skill.id)
    for _, kw in ipairs(keywords) do
        if not seen[kw] then
            seen[kw] = true
            local info = SkillData.LookupTerm(kw)
            if info then
                table.insert(entries, createTermEntry(kw, info))
            end
        end
    end

    -- 2) 描述 + 详情文本中出现的游戏术语
    local textPool = (skill.description or "") .. (skill.detail or "")
    for term, desc in pairs(SkillData.GameTermDict) do
        if not seen[term] and string.find(textPool, term, 1, true) then
            seen[term] = true
            table.insert(entries, createTermEntry(term, {
                text = desc,
                color = SkillData.GAME_TERM_COLOR,
                category = "term",
            }))
        end
    end

    -- 3) 描述中出现的属性关键词
    for kw, _ in pairs(SkillData.KeywordDict) do
        if not seen[kw] and string.find(textPool, kw, 1, true) then
            seen[kw] = true
            local info = SkillData.LookupTerm(kw)
            if info then
                table.insert(entries, createTermEntry(kw, info))
            end
        end
    end

    return entries
end

-- ============================================================================
-- 面板构建与定位
-- ============================================================================

--- 根据卡片 bounds 计算浮窗的 left/top
---@param bounds table { x, y, w, h }
---@return number panelX, number panelY
local function calcPanelPosition(bounds)
    local screenW = UI.GetWidth() or 800

    local panelX = bounds.x + bounds.w + PANEL_GAP
    -- 超出右边界 → 尝试左侧
    if panelX + PANEL_W > screenW - 8 then
        panelX = bounds.x - PANEL_W - PANEL_GAP
    end
    -- 仍然超出 → 钳制
    panelX = math.max(8, math.min(screenW - PANEL_W - 8, panelX))

    local panelY = bounds.y
    return panelX, panelY
end

--- 构建并挂载浮窗面板
---@param skill table
---@param bounds table { x, y, w, h }
local function mountPanel(skill, bounds)
    local root = UI.GetRoot()
    if not root then return end

    local entries = buildTermEntries(skill)
    if #entries == 0 then return end

    local panelX, panelY = calcPanelPosition(bounds)

    local container = UI.Panel {
        position = "absolute",
        left = panelX, top = panelY,
        width = PANEL_W,
        gap = 6,
        pointerEvents = "none",
        zIndex = 8000,
        children = entries,
    }

    root:AddChild(container)

    state_.panel = container
    state_.root = root
end

-- ============================================================================
-- 内部工具函数
-- ============================================================================

--- 检测卡片是否仍然挂载在可见的 widget 树中
--- 沿 parent 链向上检查：任何祖先的 visible==false 或 opacity==0 即视为不可见
---@param widget Widget
---@return boolean
local function isWidgetTreeVisible(widget)
    local w = widget
    while w do
        local p = w.props
        if p then
            if p.visible == false then return false end
            local po = p.opacity
            if po and po <= 0 then return false end
            if not po then
                local rp = w.renderProps_
                if rp and rp.opacity and rp.opacity <= 0 then return false end
            end
        end
        w = w.parent
    end
    return true
end

-- ============================================================================
-- Public API
-- ============================================================================

--- 显示关键词释义浮窗
---@param skill table 技艺定义
---@param bounds table { x, y, w, h } 卡片的屏幕坐标
---@param cardWidget Widget? 卡片 Widget 引用（用于滚动时实时跟踪位置）
function SkillTermFloater.Show(skill, bounds, cardWidget)
    if not skill or not bounds then return end

    -- suppress 期间阻止重新显示（时间戳对比，不依赖 onUpdate）
    if state_.suppressUntil then
        local now = time:GetElapsedTime()
        if now < state_.suppressUntil then return end
        state_.suppressUntil = nil  -- 已过期，清除
    end

    -- 拒绝为不可见卡片显示浮窗（opacity=0 的 widget 仍响应 hit test）
    if cardWidget and not isWidgetTreeVisible(cardWidget) then
        return
    end

    -- 同一技艺不重复构建
    if state_.visible and state_.skillId == skill.id then return end

    -- 先清理旧面板
    SkillTermFloater.Hide()

    state_.visible = true
    state_.skillId = skill.id
    state_.cardWidget = cardWidget or nil

    mountPanel(skill, bounds)
end

--- 隐藏浮窗
function SkillTermFloater.Hide()
    if state_.panel and state_.root then
        pcall(function() state_.root:RemoveChild(state_.panel) end)
    end
    state_.panel = nil
    state_.root = nil
    state_.visible = false
    state_.skillId = nil
    state_.cardWidget = nil
end

--- 立即隐藏并短时间阻止重新显示（用于购买动画等场景）
--- 解决竞争：click 时 onPointerLeave→Hide，随后 onPointerEnter 又 Show
--- 使用绝对时间戳，不依赖 onUpdate 倒计时
---@param suppressDuration number 阻止 Show() 的秒数
function SkillTermFloater.HideAndSuppress(suppressDuration)
    SkillTermFloater.Hide()
    state_.suppressUntil = time:GetElapsedTime() + (suppressDuration or 0.2)
end

--- 是否可见
---@return boolean
function SkillTermFloater.IsVisible()
    return state_.visible
end

--- 每帧位置跟踪（由 main.lua HandleUpdate 驱动）
--- 跟踪卡片的实时屏幕位置，滚动时同步更新浮窗坐标
--- 同时检测卡片是否已从 DOM 移除或被隐藏，自动清理浮窗
--- 额外：检测鼠标是否仍在卡片区域内（处理滚动导致卡片离开鼠标的情况）
--- ⚠️ 不能用 SubscribeToEvent("Update", ...) —— 会覆盖 main.lua 的 HandleUpdate
function SkillTermFloater.Update()
    if not state_.visible or not state_.panel then return end

    -- 安全检查：卡片已从 DOM 移除或祖先链不可见 → 自动隐藏
    local cw = state_.cardWidget
    if not cw or not cw.parent or not isWidgetTreeVisible(cw) then
        SkillTermFloater.Hide()
        return
    end

    local bl = cw:GetAbsoluteLayoutForHitTest()
    if not bl or not bl.w or bl.w <= 0 then return end

    -- 鼠标位置检测：卡片因滚动离开鼠标 → 隐藏（补偿 onPointerLeave 不触发的情况）
    local mousePos = input:GetMousePosition()
    local dpr = graphics:GetDPR()
    local mx, my = mousePos.x / dpr, mousePos.y / dpr
    if mx < bl.x or mx > bl.x + bl.w or my < bl.y or my > bl.y + bl.h then
        SkillTermFloater.Hide()
        return
    end

    local panelX, panelY = calcPanelPosition(bl)
    state_.panel:SetStyle({ left = panelX, top = panelY })
end

return SkillTermFloater
