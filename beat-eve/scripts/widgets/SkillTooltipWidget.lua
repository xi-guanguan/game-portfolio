-- ============================================================================
-- SkillTooltipWidget - 技能按钮多行详情浮层 (Global Singleton)
-- 使用 NanoVG overlay 渲染，支持多行彩色文本
-- 参考 ItemTooltip 的 RegisterGlobalComponent 模式
-- ============================================================================

local Theme = require("urhox-libs/UI/Core/Theme")
local GT = require("core.GameTheme")
local FSC = require("core.FontStyleConfig")
local SkillData = require("data.SkillData")

FSC.Register("battle.tooltip", "sans", 22)

local SkillTooltipWidget = {}

-- NanoVG 颜色常量（从主题系统取色）
local TIP_BG       = GT.panelBgDeep     -- 背景色
local TIP_BORDER   = GT.accentDim       -- 边框/连接线颜色
local TIP_BG_A     = 235                -- 背景透明度
local TIP_BORDER_A = 150                -- 边框透明度

-- 关键词热区（每帧 Render 时更新，HitTest 时读取）
local kwHitZones_ = {}  -- { {x, y, w, h, keyword}, ... }

local state_ = {
    visible = false,
    lines = nil,        -- { {text, color}, ... }
    bounds = nil,       -- { x, y, w, h } 锚定按钮的屏幕区域
    opacity = 0,
    targetOpacity = 0,
    registered = false,
}

-- 延迟显示（长按计时）
local pendingShow_ = nil  -- { timer, threshold, lines, bounds, onActivate }

-- ============================================================================
-- 关键词分段：将文本按关键词边界切分为 segments
-- 返回 { {text="普通文本"}, {text="基调", keyword="基调", kwColor={...}}, ... }
-- 如果文本中无关键词则返回 nil
-- ============================================================================

local KEYWORDS = {}  -- 缓存排序后的关键词列表（按长度降序，避免短词优先匹配）
do
    for kw, _ in pairs(SkillData.KeywordDict) do
        KEYWORDS[#KEYWORDS + 1] = kw
    end
    table.sort(KEYWORDS, function(a, b) return #a > #b end)
end

---@param text string
---@return table|nil segments  含关键词时返回分段列表，否则返回 nil
local function splitByKeywords(text)
    if not text or #text == 0 then return nil end

    -- 快速检测：文本中是否包含任何关键词
    local hasAny = false
    for _, kw in ipairs(KEYWORDS) do
        if string.find(text, kw, 1, true) then
            hasAny = true
            break
        end
    end
    if not hasAny then return nil end

    -- 找到所有关键词出现位置
    local marks = {}  -- { {startByte, endByte, keyword}, ... }
    for _, kw in ipairs(KEYWORDS) do
        local searchStart = 1
        while true do
            local s, e = string.find(text, kw, searchStart, true)
            if not s then break end
            -- 检查是否与已标记区间重叠
            local overlap = false
            for _, m in ipairs(marks) do
                if s < m[2] and e > m[1] then
                    overlap = true
                    break
                end
            end
            if not overlap then
                marks[#marks + 1] = { s, e, kw }
            end
            searchStart = e + 1
        end
    end

    if #marks == 0 then return nil end

    -- 按起始位置排序
    table.sort(marks, function(a, b) return a[1] < b[1] end)

    -- 构建分段
    local segments = {}
    local pos = 1
    for _, m in ipairs(marks) do
        if m[1] > pos then
            segments[#segments + 1] = { text = string.sub(text, pos, m[1] - 1) }
        end
        segments[#segments + 1] = {
            text = m[3],
            keyword = m[3],
            kwColor = SkillData.KeywordColors[m[3]] or { 200, 200, 200 },
        }
        pos = m[2] + 1
    end
    if pos <= #text then
        segments[#segments + 1] = { text = string.sub(text, pos) }
    end
    return segments
end

-- UI module (lazy loaded)
local UI_ = nil
local function getUI()
    if not UI_ then
        UI_ = require("urhox-libs/UI/Core/UI")
    end
    return UI_
end

-- ============================================================================
-- Registration
-- ============================================================================

local function ensureRegistered()
    if state_.registered then return end
    local UI = getUI()
    if UI and UI.RegisterGlobalComponent then
        UI.RegisterGlobalComponent("SkillTooltip", SkillTooltipWidget)
        state_.registered = true
    end
end

-- ============================================================================
-- Public API
-- ============================================================================

--- 显示技能浮层
---@param lines table 行数据 { {text="基础伤害: 7", color={255,255,255}}, ... }
---@param bounds table|nil {x, y, w, h} 锚定按钮的屏幕区域
function SkillTooltipWidget.Show(lines, bounds)
    if not lines or #lines == 0 then return end
    ensureRegistered()
    state_.visible = true
    state_.lines = lines
    state_.bounds = bounds
    state_.targetOpacity = 1
end

--- 延迟显示（手机长按场景）
---@param lines table 行数据
---@param bounds table|nil 锚定区域
---@param delay number 延迟秒数（默认 0.3）
---@param onActivate function|nil 触发时回调
function SkillTooltipWidget.ScheduleShow(lines, bounds, delay, onActivate)
    if not lines or #lines == 0 then return end
    pendingShow_ = {
        timer = 0,
        threshold = delay or 0.3,
        lines = lines,
        bounds = bounds,
        onActivate = onActivate,
    }
end

--- 取消延迟显示
function SkillTooltipWidget.CancelSchedule()
    pendingShow_ = nil
end

--- 隐藏技能浮层
function SkillTooltipWidget.Hide()
    state_.visible = false
    state_.targetOpacity = 0
    pendingShow_ = nil
end

--- 检查是否可见
---@return boolean
function SkillTooltipWidget.IsVisible()
    return state_.visible or state_.opacity > 0
end

-- ============================================================================
-- Update
-- ============================================================================

function SkillTooltipWidget:Update(dt)
    -- 驱动 KeywordTooltip 的淡入/自动关闭动画
    local kwOk, KeywordTooltip = pcall(require, "widgets.KeywordTooltip")
    if kwOk and KeywordTooltip and KeywordTooltip.Update then
        KeywordTooltip.Update(dt)
    end

    -- (SkillTermFloater 已自驱动 Update，不再需要外部调用)

    -- 长按延迟计时
    if pendingShow_ then
        pendingShow_.timer = pendingShow_.timer + dt
        if pendingShow_.timer >= pendingShow_.threshold then
            local ps = pendingShow_
            pendingShow_ = nil
            SkillTooltipWidget.Show(ps.lines, ps.bounds)
            if ps.onActivate then ps.onActivate() end
        end
    end

    -- 淡入/淡出动画
    local speed = 12
    if state_.opacity < state_.targetOpacity then
        state_.opacity = math.min(state_.targetOpacity, state_.opacity + dt * speed)
    elseif state_.opacity > state_.targetOpacity then
        state_.opacity = math.max(state_.targetOpacity, state_.opacity - dt * speed)
    end
    if state_.opacity <= 0 and not state_.visible then
        state_.lines = nil
        state_.bounds = nil
    end
end

-- ============================================================================
-- Render
-- ============================================================================

function SkillTooltipWidget:Render(nvg)
    if state_.opacity <= 0 or not state_.lines then return end

    local UI = getUI()
    local alpha = state_.opacity
    local lines = state_.lines

    -- 尺寸参数（2倍放大，便于手机阅读）
    local padding = 16
    local tipStyle = FSC.Get("battle.tooltip")
    local fontSize = tipStyle.size
    local lineHeight = fontSize + 6
    local borderRadius = 12
    local maxWidth = 420
    local innerWidth = maxWidth - padding * 2

    -- 第一遍：计算每行实际宽度和换行高度
    nvgFontFace(nvg, tipStyle.face)
    nvgFontSize(nvg, fontSize)
    nvgTextAlign(nvg, NVG_ALIGN_LEFT + NVG_ALIGN_TOP)

    local maxTextWidth = 0
    local totalTextHeight = 0
    local lineHeights = {}

    for i, line in ipairs(lines) do
        local text = line.text or ""
        local tw = nvgTextBounds(nvg, 0, 0, text) or (#text * fontSize * 0.5)
        if tw > innerWidth then
            -- 按文本总宽度 / 容器宽度估算换行行数（比 nvgTextBoxBounds 更可靠）
            local numLines = math.ceil(tw / innerWidth)
            local h = numLines * lineHeight
            lineHeights[i] = h
            totalTextHeight = totalTextHeight + h
            if innerWidth > maxTextWidth then maxTextWidth = innerWidth end
        else
            lineHeights[i] = lineHeight
            totalTextHeight = totalTextHeight + lineHeight
            if tw > maxTextWidth then maxTextWidth = tw end
        end
    end

    local tooltipWidth = maxTextWidth + padding * 2
    local tooltipHeight = padding * 2 + totalTextHeight

    -- 计算位置（偏移手指 40px，避免遮挡）
    local screenWidth = UI.GetWidth() or 800
    local screenHeight = UI.GetHeight() or 600
    local tipX, tipY
    local anchorCX, anchorCY  -- 图标中心点（用于连接线）
    local fingerOffset = 40  -- 手指偏移距离

    if state_.bounds then
        local b = state_.bounds
        anchorCX = b.x + b.w / 2
        anchorCY = b.y + b.h / 2

        -- 默认在按钮上方偏移 fingerOffset
        tipX = b.x + (b.w - tooltipWidth) / 2
        tipY = b.y - tooltipHeight - fingerOffset

        -- 边界检测
        if tipX + tooltipWidth > screenWidth - 8 then
            tipX = screenWidth - tooltipWidth - 8
        end
        if tipX < 8 then tipX = 8 end
        if tipY < 8 then
            tipY = b.y + b.h + fingerOffset  -- 改为下方偏移
        end
    else
        tipX = (screenWidth - tooltipWidth) / 2
        tipY = (screenHeight - tooltipHeight) / 2
        anchorCX = nil
        anchorCY = nil
    end

    nvgSave(nvg)
    nvgGlobalAlpha(nvg, alpha)

    -- 连接线（tooltip 到图标中心）
    if anchorCX and anchorCY then
        local lineSX = tipX + tooltipWidth / 2  -- tooltip 底边/顶边中点
        local lineSY
        if tipY + tooltipHeight < anchorCY then
            lineSY = tipY + tooltipHeight  -- tooltip 在上方，从底边出发
        else
            lineSY = tipY                  -- tooltip 在下方，从顶边出发
        end
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, lineSX, lineSY)
        nvgLineTo(nvg, anchorCX, anchorCY)
        nvgStrokeWidth(nvg, 1.5)
        nvgStrokeColor(nvg, nvgRGBA(TIP_BORDER[1], TIP_BORDER[2], TIP_BORDER[3], math.floor(140 * alpha)))
        nvgStroke(nvg)

        -- 图标端小圆点
        nvgBeginPath(nvg)
        nvgCircle(nvg, anchorCX, anchorCY, 3)
        nvgFillColor(nvg, nvgRGBA(TIP_BORDER[1], TIP_BORDER[2], TIP_BORDER[3], math.floor(180 * alpha)))
        nvgFill(nvg)
    end

    -- tooltip 背景
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, tipX, tipY, tooltipWidth, tooltipHeight, borderRadius)
    nvgFillColor(nvg, nvgRGBA(TIP_BG[1], TIP_BG[2], TIP_BG[3], TIP_BG_A))
    nvgFill(nvg)
    nvgStrokeWidth(nvg, 1.5)
    nvgStrokeColor(nvg, nvgRGBA(TIP_BORDER[1], TIP_BORDER[2], TIP_BORDER[3], TIP_BORDER_A))
    nvgStroke(nvg)

    nvgRestore(nvg)

    -- 绘制每行文本（支持关键词彩色分段 + 热区记录）
    nvgFontFace(nvg, tipStyle.face)
    nvgFontSize(nvg, fontSize)
    nvgTextAlign(nvg, NVG_ALIGN_LEFT + NVG_ALIGN_TOP)

    local contentX = tipX + padding
    local contentY = tipY + padding

    -- 清空关键词热区（每帧重建）
    kwHitZones_ = {}

    for i, line in ipairs(lines) do
        local c = line.color or {255, 255, 255}
        local text = line.text or ""

        -- 尝试对文本做关键词分段
        local segments = splitByKeywords(text)

        if segments and #segments > 1 then
            -- 有关键词 → 分段渲染
            local curX = contentX
            for _, seg in ipairs(segments) do
                local segColor = seg.kwColor or c
                nvgFillColor(nvg, nvgRGBA(segColor[1], segColor[2], segColor[3], math.floor(255 * alpha)))
                local segW = nvgTextBounds(nvg, 0, 0, seg.text) or 0

                -- 关键词加下划线
                if seg.keyword then
                    -- 绘制文本
                    nvgText(nvg, curX, contentY, seg.text)
                    -- 下划线
                    nvgBeginPath(nvg)
                    nvgMoveTo(nvg, curX, contentY + fontSize + 1)
                    nvgLineTo(nvg, curX + segW, contentY + fontSize + 1)
                    nvgStrokeWidth(nvg, 1)
                    nvgStrokeColor(nvg, nvgRGBA(segColor[1], segColor[2], segColor[3], math.floor(180 * alpha)))
                    nvgStroke(nvg)
                    -- 记录热区
                    kwHitZones_[#kwHitZones_ + 1] = {
                        x = curX, y = contentY,
                        w = segW, h = lineHeight,
                        keyword = seg.keyword,
                    }
                else
                    nvgText(nvg, curX, contentY, seg.text)
                end
                curX = curX + segW
            end
        else
            -- 无关键词 → 原始渲染
            nvgFillColor(nvg, nvgRGBA(c[1], c[2], c[3], math.floor(255 * alpha)))
            local tw = nvgTextBounds(nvg, 0, 0, text) or 0
            if tw > innerWidth then
                nvgTextBox(nvg, contentX, contentY, innerWidth, text)
            else
                nvgText(nvg, contentX, contentY, text)
            end
        end
        contentY = contentY + lineHeights[i]
    end
end

-- ============================================================================
-- HitTest — 检测关键词点击热区
-- ============================================================================

function SkillTooltipWidget:HitTest(x, y)
    if state_.opacity <= 0 or not state_.visible then return false end

    -- 检测是否点击了关键词热区
    for _, zone in ipairs(kwHitZones_) do
        if x >= zone.x and x <= zone.x + zone.w
            and y >= zone.y and y <= zone.y + zone.h then
            -- 命中关键词 → 弹出释义浮窗
            local KeywordTooltip = require("widgets.KeywordTooltip")
            local UI = getUI()
            local root = UI and UI.GetRoot and UI.GetRoot()
            if root then
                KeywordTooltip.Show(zone.keyword, {
                    x = zone.x, y = zone.y,
                    w = zone.w, h = zone.h,
                }, root)
            end
            return true  -- 拦截点击
        end
    end

    return false  -- 不拦截非关键词区域的点击
end

return SkillTooltipWidget

