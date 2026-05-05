-- ============================================================================
-- SkillDetailModal — 技艺大卡悬浮浮窗（杀戮尖塔风格）
-- 全屏半透明遮罩 + 原始卡牌等比放大 + 左右术语释义面板
-- 点击遮罩任意位置关闭（无窗口边框、无标题栏）
--
-- API:
--   SkillDetailModal.Open(skill, { onClose })
--   SkillDetailModal.Close()
--   SkillDetailModal.IsOpen() → boolean
--
-- v2.0 — 2026-04-08
-- ============================================================================

local UI = require("urhox-libs/UI")
local SkillData = require("data.SkillData")
local FSC = require("core.FontStyleConfig")
local Settings = require("core.Settings")
local SkillCardWidget = require("widgets.SkillCardWidget")
local DMPanel = require("widgets.DMPanel")
local DMData = require("core.DrawingMachineData")
local AudioManager = require("core.AudioManager")

-- ── FSC 注册 ──────────────────────────────────────────────
FSC.RegisterBatch({
    ["detail.term_name"] = { "heiti", 13 },
    ["detail.term_desc"] = { "sans",  12 },
})

-- ── 颜色 ──────────────────────────────────────────────────
local COLORS = {
    textSecondary = { 170, 160, 190, 220 },
    overlayBg     = { 0, 0, 0, 160 },
}

--- RGB→Hue（0~360），用于术语标签根据颜色调整 DM 色相
---@param r number 0~255
---@param g number 0~255
---@param b number 0~255
---@return number hue 0~360
local function rgbToHue(r, g, b)
    r, g, b = r / 255, g / 255, b / 255
    local max = math.max(r, g, b)
    local min = math.min(r, g, b)
    local d = max - min
    if d < 0.001 then return 278 end  -- 灰色默认紫色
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

-- ── 缩放参数 ─────────────────────────────────────────────
local CARD_W = 210  -- reward 模式原始宽度
local CARD_H = 335  -- reward 模式原始高度
local SCALE_DESKTOP = 1.5
local SCALE_MOBILE  = 1.3
local TERM_PANEL_W  = 170

-- ── 全局状态 ─────────────────────────────────────────────
local overlay_ = nil
local onClose_ = nil
local root_    = nil  -- UI root, 用于挂载/卸载 overlay

local SkillDetailModal = {}

-- ============================================================================
-- 术语条目
-- ============================================================================

--- 创建关键词/术语释义条目（竖排：标签在上，释义在下）
---@param word string 词条名
---@param info table { text, color, category }
---@return Widget
local function createTermEntry(word, info)
    -- 根据术语颜色确定 DMPanel 色相
    local hue = rgbToHue(info.color[1], info.color[2], info.color[3])

    return DMPanel {
        dmParams = DMData.styled("panel_dark", "frosted", {
            hue = hue, brightness = 20, saturation = 50,
            cornerRadius = 10,
        }),
        dmAlpha = 230,
        gap = 4,
        paddingHorizontal = 10, paddingVertical = 8,
        width = "100%",
        pointerEvents = "none",
        children = {
            -- 词条名标签
            DMPanel {
                dmParams = DMData.styled("badge", "emboss", {
                    hue = hue, brightness = 35, saturation = 70,
                    cornerRadius = 6,
                }),
                dmAlpha = 210,
                paddingHorizontal = 7, paddingVertical = 3,
                alignSelf = "flex-start",
                children = {
                    FSC.Label("detail.term_name", {
                        text = word,
                        fontColor = info.color,
                        fontWeight = "bold",
                        whiteSpace = "nowrap",
                        pointerEvents = "none",
                    }),
                },
            },
            -- 释义文本
            FSC.Label("detail.term_desc", {
                text = info.text,
                fontColor = COLORS.textSecondary,
                pointerEvents = "none",
            }),
        },
    }
end

--- 从技艺描述中提取所有可释义的词条
---@param skill table 技艺定义
---@return Widget[] 词条释义条目列表
local function buildTermEntries(skill)
    local entries = {}
    local seen = {}

    -- 1) 技艺自身的关键词（基调、叠奏、钉选、永恒）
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

--- 将词条交替分配到左右两列
---@param entries Widget[]
---@return Widget[] left
---@return Widget[] right
local function splitTermsLR(entries)
    local left, right = {}, {}
    for i, entry in ipairs(entries) do
        if i % 2 == 1 then
            table.insert(left, entry)
        else
            table.insert(right, entry)
        end
    end
    return left, right
end

-- ============================================================================
-- Public API
-- ============================================================================

--- 打开技艺大卡悬浮浮窗
---@param skill table 技艺定义 { id, name, tier, description, detail, params, ... }
---@param opts? table { onClose?: function }
function SkillDetailModal.Open(skill, opts)
    opts = opts or {}
    if overlay_ then
        SkillDetailModal.Close()
    end

    onClose_ = opts.onClose

    local isMobile = Settings.IsSmallScreen()
    local scale = isMobile and SCALE_MOBILE or SCALE_DESKTOP

    -- 构建术语释义列表
    local termEntries = buildTermEntries(skill)

    -- 创建原始 reward 卡牌（无交互回调，纯展示）
    local card = SkillCardWidget.Create(skill, { mode = "reward" })
    card:SetStyle({ pointerEvents = "none", scale = scale })

    -- 卡牌容器（为缩放后的视觉尺寸预留布局空间）
    local scaledW = math.ceil(CARD_W * scale)
    local scaledH = math.ceil(CARD_H * scale)
    local cardContainer = UI.Panel {
        width = scaledW,
        height = scaledH,
        justifyContent = "center",
        alignItems = "center",
        pointerEvents = "none",
        children = { card },
    }

    -- 构建内容布局
    local contentWidget

    if isMobile or #termEntries == 0 then
        -- 手机端 / 无术语：纵向布局（卡牌 + 下方术语）
        local colChildren = { cardContainer }
        if #termEntries > 0 then
            table.insert(colChildren, UI.Panel {
                width = scaledW,
                gap = 6, marginTop = 12,
                pointerEvents = "none",
                children = termEntries,
            })
        end
        contentWidget = UI.ScrollView {
            maxHeight = "95%",
            scrollY = true,
            alignItems = "center",
            pointerEvents = "auto",
            children = {
                UI.Panel {
                    alignItems = "center",
                    paddingVertical = 16,
                    pointerEvents = "none",
                    children = colChildren,
                },
            },
        }
    else
        -- 桌面端：[左术语] [卡牌] [右术语] 横向三栏
        local leftTerms, rightTerms = splitTermsLR(termEntries)

        local leftPanel = DMPanel {
            dmParams = DMData.styled("panel_dark", "frosted", {
                cornerRadius = 12, brightness = 10, saturation = 30,
            }),
            dmAlpha = 180,
            width = TERM_PANEL_W,
            gap = 8, padding = 10,
            justifyContent = "center",
            pointerEvents = "none",
            children = leftTerms,
        }

        local rightChildren = #rightTerms > 0 and rightTerms or nil
        local rightPanel = DMPanel {
            dmParams = DMData.styled("panel_dark", "frosted", {
                cornerRadius = 12, brightness = 10, saturation = 30,
            }),
            dmAlpha = rightChildren and 180 or 0,
            width = TERM_PANEL_W,
            gap = 8, padding = 10,
            justifyContent = "center",
            pointerEvents = "none",
            children = rightChildren,
        }

        contentWidget = UI.Panel {
            flexDirection = "row",
            alignItems = "center",
            gap = 20,
            pointerEvents = "none",
            children = {
                leftPanel,
                cardContainer,
                rightPanel,
            },
        }
    end

    -- 全屏半透明遮罩（点击关闭）
    -- 入场动画使用逐帧手动插值，不用 transition（防止首帧闪烁）
    overlay_ = UI.Panel {
        position = "absolute",
        left = 0, top = 0,
        width = "100%", height = "100%",
        zIndex = 9999,
        backgroundColor = { 0, 0, 0, 0 },  -- 初始全透明，逐帧渐入
        justifyContent = "center",
        alignItems = "center",
        cursor = "pointer",
        onClick = function()
            SkillDetailModal.Close()
        end,
        children = { contentWidget },
    }

    -- 覆写 Render：通过 QueueOverlay 将整棵子树推迟到 overlay 渲染阶段，
    -- 确保视觉上在 Modal（也用 QueueOverlay）之后绘制，解决乐录等弹窗内打开时被遮挡的问题。
    local origRender = overlay_.Render
    overlay_.Render = function(self, nvg)
        if not self:IsVisible() then return end
        UI.QueueOverlay(function(overlayNvg)
            origRender(self, overlayNvg)
            local renderList = self:GetRenderChildren()
            for i = 1, #renderList do
                UI.RenderWidgetSubtree(renderList[i], overlayNvg)
            end
        end)
    end
    -- 阻止正常树遍历渲染子节点（已由 QueueOverlay 处理）
    overlay_.CustomRenderChildren = function(self, nvg, renderFn) end

    -- 挂载到 UI 树 + overlay 栈（PushOverlay 只管命中测试优先级，不渲染）
    root_ = UI.GetRoot()
    if root_ then
        root_:AddChild(overlay_)
    end
    UI.PushOverlay(overlay_)

    -- ── 逐帧入场动画（手动插值，不用 transition，防止首帧闪烁）──
    local ANIM_DUR = 0.22          -- 动画时长（秒）
    local OVERLAY_ALPHA_MAX = 160  -- 遮罩目标透明度
    local CONTENT_SCALE_FROM = 0.85
    local animTime = 0
    local animDone = false
    -- 内容初始状态：缩小 + 透明（首帧就用插值值，不会闪末态）
    contentWidget:SetStyle({ scale = CONTENT_SCALE_FROM, opacity = 0 })

    local origUpdate = overlay_.Update
    overlay_.Update = function(self, dt)
        if origUpdate then origUpdate(self, dt) end
        if animDone then return end

        animTime = animTime + dt
        local t = math.min(animTime / ANIM_DUR, 1.0)
        local ease = 1.0 - (1.0 - t) * (1.0 - t)  -- easeOutQuad

        -- 遮罩背景渐入
        local bgAlpha = math.floor(OVERLAY_ALPHA_MAX * ease + 0.5)
        self:SetStyle({ backgroundColor = { 0, 0, 0, bgAlpha } })

        -- 内容缩放 + 透明度
        local curScale = CONTENT_SCALE_FROM + (1.0 - CONTENT_SCALE_FROM) * ease
        contentWidget:SetStyle({ scale = curScale, opacity = ease })

        if t >= 1.0 then animDone = true end
    end

    -- 播放弹出音效
    AudioManager.PlaySFX("audio/screen_whoosh.ogg", 0.5)
end

--- 关闭悬浮浮窗
function SkillDetailModal.Close()
    if overlay_ then
        UI.PopOverlay(overlay_)
        if root_ then
            root_:RemoveChild(overlay_)
            root_ = nil
        end
        overlay_ = nil
        if onClose_ then
            local cb = onClose_
            onClose_ = nil
            cb()
        end
    end
end

--- 检查是否已打开
---@return boolean
function SkillDetailModal.IsOpen()
    return overlay_ ~= nil
end

return SkillDetailModal
