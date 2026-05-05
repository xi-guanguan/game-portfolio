-- ============================================================================
-- 字体预览工具 — 方格屋字体库审查
-- 展示 4 个字体家族 × 7 个字重，多字号对比
-- ============================================================================

require "LuaScripts/Utilities/Sample"

local vg = nil

-- 字体 ID
local fonts = {}

-- 字体配置表
local FONT_LIST = {
    { id = "chill_regular",  file = "ui/fonts/chill_round_regular.otf",  label = "寒蝉半圆体 Regular",  role = "正文/对话" },
    { id = "chill_bold",     file = "ui/fonts/chill_round_bold.otf",     label = "寒蝉半圆体 Bold",     role = "按钮/强调" },
    { id = "maiyuan",        file = "ui/fonts/kn_maiyuan_regular.ttf",   label = "荆南麦圆体",            role = "可爱/手写场景" },
    { id = "smiley",         file = "ui/fonts/smiley_sans_oblique.ttf",  label = "得意黑 Oblique",        role = "标题/冲击力" },
}

-- 示例文本
local SAMPLE_CN = "方格屋 — 你的故事，我来守护"
local SAMPLE_NUM = "0123456789 ABCDEF"
local SAMPLE_DIALOGUE = "「爷爷，你还记得这些数字吗？」"
local SAMPLE_TITLE = "第一章 · 遗忘的棋盘"

-- 配色（匹配游戏暖色调）
local BG_COLOR = { 245, 240, 230 }
local TEXT_COLOR = { 60, 50, 40 }
local LABEL_COLOR = { 160, 130, 80 }
local ROLE_COLOR = { 180, 160, 120 }
local DIVIDER_COLOR = { 220, 210, 195 }
local ACCENT_COLOR = { 210, 160, 60 }

-- 滚动
local scrollY = 0
local contentHeight = 0

function Start()
    SampleStart()
    SampleInitMouseMode(MM_FREE)

    vg = nvgCreate(1)
    if not vg then
        print("ERROR: Failed to create NanoVG context")
        return
    end

    -- 加载所有字体
    for _, f in ipairs(FONT_LIST) do
        local fid = nvgCreateFont(vg, f.id, f.file)
        if fid == -1 then
            print("WARNING: Failed to load font: " .. f.file)
        else
            print("Font loaded: " .. f.label .. " (id=" .. fid .. ")")
        end
        fonts[f.id] = fid
    end

    SubscribeToEvent(vg, "NanoVGRender", "HandleRender")
    SubscribeToEvent("MouseWheel", "HandleMouseWheel")
    print("=== 字体预览工具已启动 ===")
end

function Stop()
    if vg then
        nvgDelete(vg)
        vg = nil
    end
end

---@param eventType string
---@param eventData MouseWheelEventData
function HandleMouseWheel(eventType, eventData)
    local wheel = eventData:GetInt("Wheel")
    scrollY = scrollY + wheel * 60
    if scrollY > 0 then scrollY = 0 end
    local minScroll = -(contentHeight - graphics:GetHeight() / graphics:GetDPR() + 40)
    if minScroll < 0 and scrollY < minScroll then
        scrollY = minScroll
    end
end

function HandleRender(eventType, eventData)
    if not vg then return end

    local physW = graphics:GetWidth()
    local physH = graphics:GetHeight()
    local dpr = graphics:GetDPR()
    local w = physW / dpr
    local h = physH / dpr

    nvgBeginFrame(vg, physW, physH, dpr)

    -- 背景
    nvgBeginPath(vg)
    nvgRect(vg, 0, 0, w, h)
    nvgFillColor(vg, nvgRGBA(BG_COLOR[1], BG_COLOR[2], BG_COLOR[3], 255))
    nvgFill(vg)

    local marginX = 30
    local y = 30 + scrollY

    -- 页面标题（用得意黑）
    if fonts["smiley"] and fonts["smiley"] ~= -1 then
        nvgFontFaceId(vg, fonts["smiley"])
    end
    nvgFontSize(vg, 36)
    nvgTextAlign(vg, NVG_ALIGN_LEFT + NVG_ALIGN_TOP)
    nvgFillColor(vg, nvgRGBA(ACCENT_COLOR[1], ACCENT_COLOR[2], ACCENT_COLOR[3], 255))
    nvgText(vg, marginX, y, "字体预览 — 方格屋", nil)
    y = y + 50

    -- 副标题
    if fonts["chill_regular"] and fonts["chill_regular"] ~= -1 then
        nvgFontFaceId(vg, fonts["chill_regular"])
    end
    nvgFontSize(vg, 16)
    nvgFillColor(vg, nvgRGBA(ROLE_COLOR[1], ROLE_COLOR[2], ROLE_COLOR[3], 255))
    nvgText(vg, marginX, y, "4 个字体家族 · 7 个字重 · 全部 OFL 免费商用 · 滚轮翻页", nil)
    y = y + 40

    -- 逐字体渲染预览
    for i, f in ipairs(FONT_LIST) do
        local fid = fonts[f.id]
        if fid and fid ~= -1 then
            y = DrawFontPreview(w, marginX, y, f, fid)
        end
    end

    -- 底部对比区
    y = y + 10
    y = DrawComparisonSection(w, marginX, y)

    contentHeight = y - scrollY

    nvgEndFrame(vg)
end

function DrawFontPreview(canvasW, mx, startY, fontInfo, fid)
    local y = startY

    -- 分隔线
    nvgBeginPath(vg)
    nvgMoveTo(vg, mx, y)
    nvgLineTo(vg, canvasW - mx, y)
    nvgStrokeColor(vg, nvgRGBA(DIVIDER_COLOR[1], DIVIDER_COLOR[2], DIVIDER_COLOR[3], 255))
    nvgStrokeWidth(vg, 1)
    nvgStroke(vg)
    y = y + 12

    -- 字体名 + 角色标签
    if fonts["chill_regular"] and fonts["chill_regular"] ~= -1 then
        nvgFontFaceId(vg, fonts["chill_regular"])
    end
    nvgFontSize(vg, 14)
    nvgTextAlign(vg, NVG_ALIGN_LEFT + NVG_ALIGN_TOP)
    nvgFillColor(vg, nvgRGBA(LABEL_COLOR[1], LABEL_COLOR[2], LABEL_COLOR[3], 255))
    nvgText(vg, mx, y, fontInfo.label .. "  ·  " .. fontInfo.role, nil)
    y = y + 24

    -- 切换到目标字体
    nvgFontFaceId(vg, fid)
    nvgFillColor(vg, nvgRGBA(TEXT_COLOR[1], TEXT_COLOR[2], TEXT_COLOR[3], 255))

    -- 多字号对比
    local sizes = { 18, 24, 32, 44 }
    for _, sz in ipairs(sizes) do
        nvgFontSize(vg, sz)

        -- 根据字号选择不同示例文本
        local text
        if sz == 44 then
            text = SAMPLE_TITLE
        elseif sz == 32 then
            text = SAMPLE_CN
        elseif sz == 24 then
            text = SAMPLE_DIALOGUE
        else
            text = SAMPLE_NUM
        end

        -- 字号标注
        if fonts["chill_light"] and fonts["chill_light"] ~= -1 then
            nvgFontFaceId(vg, fonts["chill_light"])
        end
        nvgFontSize(vg, 11)
        nvgFillColor(vg, nvgRGBA(ROLE_COLOR[1], ROLE_COLOR[2], ROLE_COLOR[3], 180))
        nvgText(vg, mx, y + 2, sz .. "px", nil)

        -- 示例文本
        nvgFontFaceId(vg, fid)
        nvgFontSize(vg, sz)
        nvgFillColor(vg, nvgRGBA(TEXT_COLOR[1], TEXT_COLOR[2], TEXT_COLOR[3], 255))
        nvgText(vg, mx + 42, y, text, nil)

        y = y + sz + 10
    end

    y = y + 8
    return y
end

function DrawComparisonSection(canvasW, mx, startY)
    local y = startY

    -- 大分隔线
    nvgBeginPath(vg)
    nvgMoveTo(vg, mx, y)
    nvgLineTo(vg, canvasW - mx, y)
    nvgStrokeColor(vg, nvgRGBA(ACCENT_COLOR[1], ACCENT_COLOR[2], ACCENT_COLOR[3], 200))
    nvgStrokeWidth(vg, 2)
    nvgStroke(vg)
    y = y + 20

    -- 对比标题
    if fonts["smiley"] and fonts["smiley"] ~= -1 then
        nvgFontFaceId(vg, fonts["smiley"])
    end
    nvgFontSize(vg, 28)
    nvgFillColor(vg, nvgRGBA(ACCENT_COLOR[1], ACCENT_COLOR[2], ACCENT_COLOR[3], 255))
    nvgTextAlign(vg, NVG_ALIGN_LEFT + NVG_ALIGN_TOP)
    nvgText(vg, mx, y, "同一句话 · 不同字体对比", nil)
    y = y + 44

    local compareText = "你的记忆，值得被温柔守护。"
    local compareSize = 28

    for _, f in ipairs(FONT_LIST) do
        local fid = fonts[f.id]
        if fid and fid ~= -1 then
            -- 标签
            if fonts["chill_light"] and fonts["chill_light"] ~= -1 then
                nvgFontFaceId(vg, fonts["chill_light"])
            end
            nvgFontSize(vg, 12)
            nvgFillColor(vg, nvgRGBA(ROLE_COLOR[1], ROLE_COLOR[2], ROLE_COLOR[3], 200))
            nvgText(vg, mx, y + 2, f.label, nil)

            -- 对比文本
            nvgFontFaceId(vg, fid)
            nvgFontSize(vg, compareSize)
            nvgFillColor(vg, nvgRGBA(TEXT_COLOR[1], TEXT_COLOR[2], TEXT_COLOR[3], 255))
            nvgText(vg, mx + 200, y, compareText, nil)

            y = y + compareSize + 14
        end
    end

    y = y + 40
    return y
end
