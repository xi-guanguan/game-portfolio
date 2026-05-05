-- ============================================================================
-- CodexScreen - 图鉴系统
-- 展示所有技艺 + 乐器的完整信息
-- GM 模式: 显示全部内容
-- 玩家模式: 根据 CodexUnlock 持久化数据判断解锁
-- ============================================================================

local UI = require("urhox-libs/UI")
local ScreenManager = require("core.ScreenManager")
local AudioManager = require("core.AudioManager")
local SkillData = require("data.SkillData")
local InstrumentData = require("data.InstrumentData")
local CodexUnlock = require("core.CodexUnlock")

local RarityStyle = require("ui.RarityStyle")
local ButtonGlow = require("ui.ButtonGlow")
local GT = require("core.GameTheme")
local DMPanel = require("widgets.DMPanel")
local MaterialEditOverlay = require("widgets.MaterialEditOverlay")
local MusicNotationDecor = require("ui.MusicNotationDecor")
local FSC = require("core.FontStyleConfig")
local SkillCardWidget = require("widgets.SkillCardWidget")
local KeywordTooltip = require("widgets.KeywordTooltip")
local SkillDetailModal = require("widgets.SkillDetailModal")

-- codex.card_name/tier/desc 已由 SkillCardWidget 统一按卡宽比例注册
FSC.RegisterBatch({
    ["codex.title"]       = { "display", 20 },
    ["codex.tab"]         = { "sans", 14 },
    ["codex.card_detail"] = { "serif", 11 },
    ["codex.tier_count"]  = { "sans", 15 },
    ["codex.empty"]       = { "sans", 13 },
})

local SFX = AudioManager.SFX

local CodexScreen = {}

---@type Widget|nil
local root_ = nil
local currentTab_ = "skills"  -- "skills" | "instruments"

-- 颜色（来自 GameTheme 统一管理）
local COLORS = GT.screenColors("codex")
local TC = COLORS  -- codex 的 TC 字段全部合并到 COLORS

--- 将亮色加深以适配浅色纸张背景
---@param c table {r,g,b,a}
---@param factor? number 0~1，越小越深（默认0.55）
---@return table
local function darkenColor(c, factor)
    factor = factor or 0.55
    return {
        math.floor(c[1] * factor),
        math.floor(c[2] * factor),
        math.floor(c[3] * factor),
        c[4] or 255,
    }
end

-- ============================================================================
-- 构建技艺卡片（委托统一 SkillCardWidget）
-- ============================================================================
local function CreateSkillCard(skill, isUnlocked)
    -- 叠加信息（codex 展示设计数据中的叠加上限）
    local stackText = ""
    if skill.stackable then
        if skill.stackable == 0 then
            stackText = " (无限叠加)"
        else
            stackText = " (最多\u{00D7}" .. skill.stackable .. ")"
        end
    end

    local bgColor = isUnlocked and TC.skillCardBgUnlocked or TC.skillCardBgLocked

    return SkillCardWidget.Create(skill, {
        mode = "codex",
        isUnlocked = isUnlocked,
        backgroundColor = bgColor,
        stackableText = stackText,
        detailTextColor = TC.skillDetailText,
        onKeywordClick = function(keyword, widget)
            if root_ then
                KeywordTooltip.Show(keyword, widget, root_)
            end
        end,
    })
end

-- ============================================================================
-- 构建乐器卡片
-- ============================================================================
local function CreateInstrumentCard(instrument, isUnlocked)
    local tierColor = darkenColor(RarityStyle.getColor(instrument.tier))
    local rarityStyle = RarityStyle.getStyle(instrument.tier, "medium")
    local tierLabel = InstrumentData.TIER_LABEL[instrument.tier] or instrument.tier
    local nameColor = isUnlocked and COLORS.gold or COLORS.lockedName
    local descColor = isUnlocked and COLORS.textSecondary or COLORS.lockedDesc
    local bgColor = isUnlocked and TC.instCardBgUnlocked or TC.instCardBgLocked

    -- 图标区域（花边框覆盖层）
    local hasIcon = isUnlocked and instrument.icon and #instrument.icon > 0
    local iconPanel = RarityStyle.wrapWithFrame(
        UI.Panel {
            width = 56, height = 56,
            backgroundColor = rarityStyle.base.backgroundColor,
            justifyContent = "center", alignItems = "center",
            backgroundImage = hasIcon and instrument.icon or nil,
            backgroundFit = "contain",
            children = not hasIcon and {
                UI.Label {
                    text = isUnlocked and string.sub(instrument.name, 1, 3) or "?",
                    fontSize = 18, fontColor = tierColor, fontWeight = "bold",
                },
            } or nil,
        },
        "instrument", instrument.tier, 56
    )

    -- 右侧文字内容
    local textChildren = {
        -- 标题行: 名称 + 稀有度
        UI.Panel {
            flexDirection = "row", alignItems = "center", gap = 8, width = "100%",
            flexWrap = "wrap",
            children = {
                FSC.Label("codex.card_name", {
                    text = isUnlocked and instrument.name or "???",
                    fontColor = nameColor, fontWeight = "bold",
                    flexShrink = 1,
                }),
                UI.Panel {
                    paddingHorizontal = 6, paddingVertical = 2,
                    backgroundColor = { tierColor[1], tierColor[2], tierColor[3], 40 },
                    borderRadius = 4,
                    flexShrink = 0,
                    children = {
                        FSC.Label("codex.card_tier", { text = tierLabel, fontColor = tierColor }),
                    },
                },
            },
        },
        -- 描述
        FSC.Label("codex.card_desc", {
            text = isUnlocked and instrument.description or "尚未发现",
            fontColor = descColor,
        }),
    }

    -- 详细说明 (仅解锁时显示)
    if isUnlocked and instrument.detail then
        table.insert(textChildren, UI.Panel {
            width = "100%", marginTop = 2,
            paddingHorizontal = 8, paddingVertical = 6,
            backgroundColor = COLORS.detailBg,
            borderRadius = 4,
            children = {
                FSC.Label("codex.card_detail", {
                    text = instrument.detail,
                    fontColor = TC.instDetailText,
                }),
            },
        })
    end

    local card = UI.Panel {
        width = "100%", padding = 10,
        backgroundColor = bgColor, borderRadius = 8,
        borderWidth = rarityStyle.base.borderWidth,
        borderColor = rarityStyle.base.borderColor,
        boxShadow = isUnlocked and rarityStyle.base.boxShadow or nil,
        flexDirection = "row", alignItems = "flex-start", gap = 10,
        children = {
            iconPanel,
            UI.Panel {
                flexGrow = 1, flexShrink = 1, gap = 4,
                children = textChildren,
            },
        },
    }

    -- 传奇呼吸动画（仅解锁时）
    if isUnlocked then
        RarityStyle.applyAnimation(card, instrument.tier, "medium")
    end

    return card
end

-- ============================================================================
-- 构建技艺列表 (按稀有度分组)
-- ============================================================================
local function BuildSkillList(devMode)
    local children = {}
    local tiers = { "beginner", "advanced", "expert" }

    for _, tier in ipairs(tiers) do
        local skills = SkillData.GetByTier(tier)
        if #skills > 0 then
            local tierColor = darkenColor(RarityStyle.getColor(tier))
            local tierLabel = SkillData.TIER_LABEL[tier] or tier
            -- 品阶标题
            table.insert(children, FSC.Label("codex.tier_count", {
                text = tierLabel .. " (" .. #skills .. ")",
                fontColor = tierColor, fontWeight = "bold",
                marginTop = 8, marginBottom = 4,
            }))
            -- 卡牌网格容器（杀戮尖塔式排列）
            local cardGrid = {}
            for _, skill in ipairs(skills) do
                local isUnlocked = devMode or CodexUnlock.IsSkillUnlocked(skill.id)
                -- 叠加信息
                local stackText = ""
                if skill.stackable then
                    if skill.stackable == 0 then
                        stackText = " (\u{221E})"
                    else
                        stackText = " (\u{00D7}" .. skill.stackable .. ")"
                    end
                end
                local bgColor = isUnlocked and TC.skillCardBgUnlocked or TC.skillCardBgLocked
                local card = SkillCardWidget.Create(skill, {
                    mode = "codex_card",
                    isUnlocked = isUnlocked,
                    backgroundColor = bgColor,
                    stackableText = stackText,
                    detailTextColor = TC.skillDetailText,
                    onKeywordClick = function(keyword, widget)
                        if root_ then
                            KeywordTooltip.Show(keyword, widget, root_)
                        end
                    end,
                    onClick = isUnlocked and function()
                        SkillDetailModal.Open(skill)
                    end or nil,
                })
                table.insert(cardGrid, card)
            end
            table.insert(children, UI.Panel {
                width = "100%",
                flexDirection = "row",
                flexWrap = "wrap",
                justifyContent = "center",
                gap = 8,
                paddingVertical = 4,
                children = cardGrid,
            })
        end
    end

    return children
end

-- ============================================================================
-- 构建乐器列表 (按稀有度分组)
-- ============================================================================
local function BuildInstrumentList(devMode)
    local children = {}
    local tiers = { "starter", "common", "tuned", "custom", "legendary" }

    for _, tier in ipairs(tiers) do
        local instruments = InstrumentData.GetByTier(tier)
        if #instruments > 0 then
            local tierColor = darkenColor(RarityStyle.getColor(tier))
            local tierLabel = InstrumentData.TIER_LABEL[tier] or tier
            table.insert(children, FSC.Label("codex.tier_count", {
                text = tierLabel .. " (" .. #instruments .. ")",
                fontColor = tierColor, fontWeight = "bold",
                marginTop = 8, marginBottom = 4,
            }))
            for _, inst in ipairs(instruments) do
                local isUnlocked = devMode or CodexUnlock.IsInstrumentUnlocked(inst.id)
                table.insert(children, CreateInstrumentCard(inst, isUnlocked))
            end
        end
    end

    return children
end

-- ============================================================================
-- Create
-- ============================================================================

function CodexScreen.Create(params)
    print("[CodexScreen] Create")
    params = params or {}
    local devMode = params.devMode or false
    local returnTo = params.returnTo or "title"
    local returnParams = params.returnParams or nil
    currentTab_ = "skills"

    -- Tab 内容容器 (会被替换)
    local contentContainer = UI.ScrollView {
        id = "codexContent",
        width = "100%", flexGrow = 1, flexBasis = 0,
        gap = 6, paddingHorizontal = 16, paddingVertical = 8,
        children = BuildSkillList(devMode),
    }

    -- Tab 按钮引用
    local skillTabBtn, instrumentTabBtn

    local function SwitchTab(tab)
        if tab == currentTab_ then return end
        currentTab_ = tab
        AudioManager.PlaySFX(SFX.UI_CLICK, 0.5)

        -- 更新 Tab 按钮样式
        if tab == "skills" then
            if skillTabBtn then
                skillTabBtn:SetStyle({
                    backgroundColor = TC.skillTabActiveBg,
                    textColor = { 255, 245, 230, 255 },
                    borderColor = COLORS.accent,
                })
            end
            if instrumentTabBtn then
                instrumentTabBtn:SetStyle({
                    backgroundColor = TC.tabInactiveBg,
                    textColor = COLORS.accentDim,
                    borderColor = TC.tabInactiveBdr,
                })
            end
        else
            if skillTabBtn then
                skillTabBtn:SetStyle({
                    backgroundColor = TC.tabInactiveBg,
                    textColor = COLORS.accentDim,
                    borderColor = TC.tabInactiveBdr,
                })
            end
            if instrumentTabBtn then
                instrumentTabBtn:SetStyle({
                    backgroundColor = TC.instTabActiveBg,
                    textColor = { 255, 240, 200, 255 },
                    borderColor = COLORS.gold,
                })
            end
        end

        -- 替换内容
        contentContainer:ClearChildren()
        local newChildren = tab == "skills" and BuildSkillList(devMode) or BuildInstrumentList(devMode)
        for _, child in ipairs(newChildren) do
            contentContainer:AddChild(child)
        end
    end

    skillTabBtn = FSC.Button("codex.tab", {
        id = "tabSkills",
        text = "技艺乐录 (" .. #SkillData.ALL .. ")",
        width = 140, height = 38, fontWeight = "bold",
        backgroundColor = TC.skillTabActiveBg,
        textColor = { 255, 245, 230, 255 },  -- 暖白色，在深棕bg上可读
        borderWidth = 2, borderColor = COLORS.accent, borderRadius = 19,
        transition = "backgroundColor 0.15s easeOut, borderColor 0.15s easeOut",
        onClick = function() SwitchTab("skills") end,
    })

    instrumentTabBtn = FSC.Button("codex.tab", {
        id = "tabInstruments",
        text = "乐器乐录 (" .. #InstrumentData.ALL .. ")",
        width = 140, height = 38, fontWeight = "bold",
        backgroundColor = TC.tabInactiveBg,
        textColor = COLORS.accentDim,
        borderWidth = 2, borderColor = TC.tabInactiveBdr, borderRadius = 19,
        transition = "backgroundColor 0.15s easeOut, borderColor 0.15s easeOut",
        onClick = function() SwitchTab("instruments") end,
    })

    -- 灯光脉冲入场
    ButtonGlow.flashCascade({
        { skillTabBtn, COLORS.accent },
        { instrumentTabBtn, TC.tabInactiveBdr },
    }, 0.2, 0.1)

    -- ========================================================================
    -- 全屏九宫格乐谱纸背景
    -- ========================================================================
    local bgPanel = DMPanel {
        configKey = "codex.background",
        position = "absolute", left = 0, top = 0,
        width = "100%", height = "100%",
        pointerEvents = "none",
        zIndex = 0,
    }

    -- ========================================================================
    -- NanoVG 五线谱 / 音符装饰层（比 EncyclopediaModal 更丰富）
    -- ========================================================================
    local decorPanel = UI.Panel {
        position = "absolute", left = 0, top = 0,
        width = "100%", height = "100%",
        pointerEvents = "none",
        zIndex = 1,
    }
    local origDecorRender = decorPanel.Render
    decorPanel.Render = function(self, nvg)
        origDecorRender(self, nvg)
        local l = self:GetAbsoluteLayout()
        if not l or l.w ~= l.w then return end
        MusicNotationDecor.renderFullscreenDecor(nvg, l.x, l.y, l.w, l.h)
    end

    root_ = UI.Panel {
        id = "codexRoot",
        width = "100%", height = "100%",
        backgroundColor = COLORS.bg,
        flexDirection = "column",
        children = {
            -- 全屏乐谱纸背景
            bgPanel,
            -- 五线谱装饰层
            decorPanel,
            -- 顶部栏
            UI.Panel {
                flexDirection = "row", alignItems = "center",
                justifyContent = "space-between",
                paddingHorizontal = 16, paddingVertical = 10,
                height = 56,
                backgroundColor = { 0, 0, 0, 0 },
                borderWidth = { 0, 0, 1, 0 },
                borderColor = GT.withAlpha(COLORS.accent, 40),
                overflow = "hidden",
                boxShadow = {
                    { x = 0, y = 2, blur = 12, spread = 0, color = COLORS.topBarGlow },
                },
                children = {
                    DMPanel {
                        configKey = "codex.topBar",
                        position = "absolute", left = 0, top = 0,
                        width = "100%", height = "100%",
                        pointerEvents = "none",
                    },
                    -- 返回按钮
                    UI.Button {
                        text = "返回",
                        width = 70, height = 36, fontSize = 14,
                        backgroundColor = TC.returnBtnBg,
                        textColor = COLORS.accent,
                        borderRadius = 6, borderWidth = 0,
                        backgroundImage = "image/btn_rect_frame.png", backgroundFit = "fill",
                        imageTint = { TC.returnBtnBdr[1] or 150, TC.returnBtnBdr[2] or 150, TC.returnBtnBdr[3] or 150, 200 },
                        transition = "scale 0.1s easeOut",
                        onPointerDown = function(ev, self) self:SetStyle({ scale = 0.95 }) end,
                        onPointerUp = function(ev, self) self:SetStyle({ scale = 1.0 }) end,
                        onClick = function()
                            AudioManager.PlaySFX(SFX.UI_CLICK, 0.6)
                            ScreenManager.Switch(returnTo, returnParams)
                        end,
                    },
                    -- 标题
                    FSC.Label("codex.title", {
                        text = "乐录",
                        fontColor = COLORS.accent, fontWeight = "bold",
                    }),
                    -- 占位 (右对齐平衡)
                    UI.Panel { width = 70 },
                },
            },

            -- Tab 切换栏
            UI.Panel {
                flexDirection = "row", justifyContent = "center",
                gap = 12, paddingVertical = 10,
                children = {
                    skillTabBtn,
                    instrumentTabBtn,
                },
            },

            -- 内容区
            contentContainer,
        },
    }

    -- 编辑材质按钮（仅GM模式）
    local matEditBtn = MaterialEditOverlay.CreateEditButton("Codex", root_)
    if matEditBtn then root_:AddChild(matEditBtn) end

    return root_
end

-- ============================================================================
-- Update / Destroy
-- ============================================================================

function CodexScreen.Update(dt)
    KeywordTooltip.Update(dt)
end

function CodexScreen.Destroy()
    print("[CodexScreen] Destroy")
    root_ = nil
end

return CodexScreen

