-- ============================================================================
-- RewardScreen - 战斗奖励界面
-- 战斗胜利后: 显示金币 → 技艺3选1(可跳过) → 精英额外乐器
-- ============================================================================

local UI = require("urhox-libs/UI")
local ScreenManager = require("core.ScreenManager")
local GameRun = require("core.GameRun")
local AudioManager = require("core.AudioManager")
local LootUtils = require("utils.LootUtils")
local SkillData = require("data.SkillData")
local InstrumentData = require("data.InstrumentData")
local MapData = require("data.MapData")
local PauseMenu = require("widgets.PauseMenu")
local NavigationOverlay = require("widgets.NavigationOverlay")
local EncyclopediaModal = require("widgets.EncyclopediaModal")
local Settings = require("core.Settings")
local SeedManager = require("core.SeedManager")
local DialogueModal = require("widgets.DialogueModal")
local TutorialDialogues = require("data.TutorialDialogues")

local RarityStyle = require("ui.RarityStyle")
local ButtonGlow = require("ui.ButtonGlow")
local LootBeam = require("ui.LootBeam")
local GT = require("core.GameTheme")
local DMPanel = require("widgets.DMPanel")
local MaterialEditOverlay = require("widgets.MaterialEditOverlay")
local FSC = require("core.FontStyleConfig")
local SkillCardWidget = require("widgets.SkillCardWidget")
local KeywordTooltip = require("widgets.KeywordTooltip")
local SkillTermFloater = require("widgets.SkillTermFloater")
local SkillDetailModal = require("widgets.SkillDetailModal")

FSC.RegisterBatch({
    ["reward.victory_title"] = { "fun", 24 },
    ["reward.subtitle"]      = { "sans", 14 },
    ["reward.gold"]          = { "impact", 16 },
    ["reward.heal"]          = { "impact", 13 },
    ["reward.inst_title"]    = { "fun", 14 },
    ["reward.inst_name"]     = { "heiti", 18 },
    ["reward.inst_tier"]     = { "sans", 10 },
    ["reward.inst_desc"]     = { "serif", 11 },
    ["reward.discard_btn"]   = { "sans", 13 },
    ["reward.pick_title"]    = { "display", 15 },
    ["reward.skill_name"]    = { "fun", 18 },
    ["reward.skill_desc"]    = { "serif", 12 },
    ["reward.skill_maxed"]   = { "sans", 16 },
    ["reward.skip_btn"]      = { "sans", 13 },
    ["reward.no_skills"]     = { "sans", 14 },
    ["reward.continue_btn"]  = { "sans", 14 },
    -- reward.card_name/tier/desc 已由 SkillCardWidget 统一按卡宽比例注册
})

local SFX = AudioManager.SFX

local RewardScreen = {}

local encBtn_ = nil  -- 乐录按钮引用（流光吸收目标）

---@type Widget|nil
local root_ = nil
local params_ = nil
local chosen_ = false

-- 颜色常量
local COLORS = GT.screenColors("reward")

-- ============================================================================
-- 构建技艺卡片
-- ============================================================================

-- 乐器品质 → DM hue/saturation + 花纹边框染色 映射
local INST_TIER_HUE = {
    starter   = { hue = 120, sat = 27, borderHue = 120, borderSat = 60, borderBright = 65 },  -- 绿色
    common    = { hue = 0,   sat = 0,  borderHue = 0,   borderSat = 0,  borderBright = 80 },  -- 白/灰
    tuned     = { hue = 209, sat = 55, borderHue = 209, borderSat = 70, borderBright = 70 },  -- 蓝色
    custom    = { hue = 271, sat = 44, borderHue = 271, borderSat = 60, borderBright = 65 },  -- 紫色
    legendary = { hue = 51,  sat = 90, borderHue = 51,  borderSat = 85, borderBright = 75 },  -- 金色
}

--- 获取乐器品质对应的 dmOpts（克隆 UIMaterialConfig 默认值 + 覆盖材质色相和花纹边框色相）
local function getInstCardDmOpts(tier)
    local UMC = require("core.UIMaterialConfig")
    local cfg = UMC.get("reward.instrumentCard")
    local opts = {}
    if cfg and cfg.dmOpts then
        for k, v in pairs(cfg.dmOpts) do opts[k] = v end
    end
    local t = INST_TIER_HUE[tier]
    if t then
        -- 材质底色
        opts.hue = t.hue
        opts.saturation = t.sat
        -- 花纹边框染色
        opts.tpBorderTexTintEnable = true
        opts.tpBorderTexTintHue    = t.borderHue
        opts.tpBorderTexTintSat    = t.borderSat
        opts.tpBorderTexTintBright = t.borderBright
    end
    return opts
end

local function CreateSkillCard(skill, onSelect)
    ---@type Widget
    local card = nil
    card = SkillCardWidget.Create(skill, {
        mode = "reward",
        onClick = function()
            if chosen_ then return end
            chosen_ = true
            -- I-4: 确认冲击波
            if RewardScreen._particleWidget and card then
                local bl = card:GetAbsoluteLayout()
                if bl then
                    RewardScreen._particleWidget:SpawnShockwave(
                        bl.x + bl.w * 0.5, bl.y + bl.h * 0.5,
                        GT.withAlpha(GT.accent, 120))
                end
            end
            onSelect(skill)
        end,
        onInspect = function()
            if chosen_ then return end
            SkillDetailModal.Open(skill)
        end,
        onKeywordClick = function(keyword, widget)
            if root_ then
                KeywordTooltip.Show(keyword, widget, root_)
            end
        end,
    })

    -- 翻牌初始态：隐藏，由 _revealTimers 逐张翻开
    card:SetStyle({ opacity = 0, scale = 0.88, translateY = 16 })

    return card
end

-- ============================================================================
-- Create
-- ============================================================================

function RewardScreen.Create(params)
    print("[RewardScreen] Create")
    params_ = params or {}
    chosen_ = false

    local layer = params_.mapLayer or 1
    local nodeType = params_.nodeType or "battle"
    local enemyName = params_.enemyName or "敌人"
    local hasHighTier = false  -- 是否有专家/传奇级（用于闪白遮罩）

    -- ── 教学模式：跳过金币/技艺，展示电吉他说明 + 对话 ───────
    if params_.isTutorial or nodeType == "tutorial" then
        return RewardScreen._CreateTutorialReward()
    end

    -- 金币奖励（层数缩放）
    local diff = MapData.GetDifficulty(layer)
    local goldMin, goldMax
    if nodeType == "elite" then
        -- 精英基础 30-50，按层数缩放（hpScale 作为乘数）
        local scale = diff and diff.hpScale or 1.0
        goldMin = math.floor(30 * scale)
        goldMax = math.floor(50 * scale)
    elseif nodeType == "boss" then
        -- Boss 金币固定不缩放
        goldMin = 50
        goldMax = 80
    elseif nodeType == "event_battle" then
        -- 事件战基础 30-50，按层数缩放
        local scale = diff and diff.hpScale or 1.0
        goldMin = math.floor(30 * scale)
        goldMax = math.floor(50 * scale)
    else
        -- 普通战斗：直接用 DifficultyScale 表中的金币范围
        goldMin = diff and diff.goldMin or 10
        goldMax = diff and diff.goldMax or 15
    end
    local goldReward = SeedManager.Random("loot", goldMin, goldMax)

    -- 安可技艺回血 (实际回血已在 BattleResolver.OnBattleWin 中执行, 这里仅用于显示)
    local encoreStack = GameRun.GetSkillStack("encore")
    local encoreData = SkillData.Get("encore")
    local encorePerStack = (encoreData and encoreData.params and encoreData.params.healPerStack and encoreData.params.healPerStack.value) or 14
    local encoreHeal = encoreStack * encorePerStack

    -- 竖笛金币加成（统一在此处结算，不再在 BattleResolver/SIEngine 重复发放）
    local extraGold = 0
    local recorderBonusPct = 0
    if GameRun.HasRelic("recorder") then
        local recDef = InstrumentData.Get("recorder")
        -- 效果1: 基础金币+N% (默认10%)
        local pct = (recDef and recDef.params and recDef.params.goldBonusPct)
            and recDef.params.goldBonusPct.value or 0.10
        recorderBonusPct = math.floor(goldReward * pct)
        -- 效果2: M%概率额外+K金币 (默认25%概率+15金币)
        local chance = (recDef and recDef.params and recDef.params.goldChance)
            and recDef.params.goldChance.value or 0.25
        local amount = (recDef and recDef.params and recDef.params.goldAmount)
            and recDef.params.goldAmount.value or 15
        ---@diagnostic disable-next-line: missing-parameter
        if SeedManager.Random("loot") < chance then
            extraGold = amount
        end
    end

    GameRun.ChangeGold(goldReward + recorderBonusPct + extraGold)

    -- 抽取技艺 (3个)
    local skills = LootUtils.RollSkills(layer, 3)

    -- 额外乐器奖励（精英/Boss/事件战斗）
    local bonusInstrument = nil
    local eventBattleFallbackGold = 0
    if nodeType == "event_battle" then
        -- 事件战斗：给调校乐器，若全部拥有则补偿金币
        bonusInstrument = LootUtils.PickInstrumentByTier("tuned")
        if not bonusInstrument then
            eventBattleFallbackGold = 30
            GameRun.ChangeGold(eventBattleFallbackGold)
        end
    elseif nodeType == "elite" or nodeType == "boss" then
        bonusInstrument = LootUtils.RollInstrument(layer)
    end

    -- 构建 UI
    local contentChildren = {}

    -- 胜利标题（带音符装饰）
    local isEventBattle = nodeType == "event_battle"
    table.insert(contentChildren, FSC.Label("reward.victory_title", {
        text = isEventBattle and T("reward.victory_spar") or T("reward.victory"),
        fontColor = COLORS.gold, fontWeight = "bold",
        whiteSpace = "nowrap",
    }))
    table.insert(contentChildren, FSC.Label("reward.subtitle", {
        text = isEventBattle and T("reward.subtitle_spar", { name = enemyName }) or T("reward.subtitle_defeat", { name = enemyName }),
        fontColor = COLORS.textSecondary,
        whiteSpace = "nowrap",
    }))

    -- 金币显示
    local goldText = T("reward.gold", { gold = goldReward })
    if recorderBonusPct > 0 then
        goldText = goldText .. " " .. T("reward.recorder_bonus", { amount = recorderBonusPct })
    end
    if extraGold > 0 then
        goldText = goldText .. " " .. T("reward.recorder_extra", { amount = extraGold })
    end
    if eventBattleFallbackGold > 0 then
        goldText = goldText .. " " .. T("reward.spar_bonus", { amount = eventBattleFallbackGold })
    end
    table.insert(contentChildren, FSC.Label("reward.gold", {
        text = "\u{1FA99} " .. goldText,
        fontColor = COLORS.gold, fontWeight = "bold",
        marginTop = 8,
        whiteSpace = "nowrap",
    }))

    -- 安可回血显示
    if encoreHeal > 0 then
        table.insert(contentChildren, FSC.Label("reward.heal", {
            text = T("reward.encore_heal", { heal = encoreHeal }),
            fontColor = COLORS.healGreen,
            whiteSpace = "nowrap",
        }))
    end

    -- 精英额外乐器（自动装备，面板粉尘飘散淡出）
    if bonusInstrument then
        local instTierColor = RarityStyle.getColor(bonusInstrument.tier)
        local instRarityStyle = RarityStyle.getStyle(bonusInstrument.tier, "large")
        local instTierLabel = InstrumentData.TIER_LABEL[bonusInstrument.tier] or bonusInstrument.tier

        -- 待定装备（不点舍弃则离开时静默装备）
        RewardScreen._pendingInstrument = bonusInstrument
        if RarityStyle.getGlowLevel(bonusInstrument.tier) >= 2 then
            hasHighTier = true
        end
        if bonusInstrument.tier == "legendary" then
            AudioManager.PlaySFX(SFX.LEGENDARY_SHINE, 0.7)
        else
            AudioManager.PlaySFX(SFX.INSTRUMENT_EQUIP, 0.65)
        end

        -- 乐器信息面板（含舍弃按钮）
        local instHasIcon = bonusInstrument.icon and #bonusInstrument.icon > 0
        local instDmOpts = getInstCardDmOpts(bonusInstrument.tier)
        ---@type Widget
        local instPanel
        instPanel = UI.Panel {
            width = "85%", marginTop = 10,
            padding = 10,
            backgroundColor = { 0, 0, 0, 0 },  -- 透明，由 DMPanel 绘制背景
            borderRadius = 10,
            overflow = "hidden",
            alignItems = "center",
            gap = 4,
            -- 乐器面板延迟入场
            opacity = 0,
            scale = 0.9,
            transition = "opacity 0.5s easeOut, scale 0.5s easeOutBack",
            children = {
                -- DM 纹理背景层（hue/saturation 按乐器品质动态变化）
                DMPanel {
                    configKey = "reward.instrumentCard",
                    dmOpts = instDmOpts,
                    position = "absolute", left = 0, top = 0,
                    width = "100%", height = "100%",
                    pointerEvents = "none",
                },
                FSC.Label("reward.inst_title", {
                    text = T("reward.instrument_found"),
                    fontColor = COLORS.gold, fontWeight = "bold",
                }),
                -- 乐器图标（花边框覆盖层）
                RarityStyle.wrapWithFrame(
                    UI.Panel {
                        width = 48, height = 48,
                        backgroundColor = { instTierColor[1], instTierColor[2], instTierColor[3], 30 },
                        justifyContent = "center", alignItems = "center",
                        backgroundImage = instHasIcon and bonusInstrument.icon or nil,
                        backgroundFit = "contain",
                        children = not instHasIcon and {
                            UI.Label { text = "\u{1F3B8}", fontSize = 22 },
                        } or nil,
                    },
                    "instrument", bonusInstrument.tier, 48
                ),
                FSC.Label("reward.inst_name", {
                    text = bonusInstrument.name,
                    fontColor = instTierColor, fontWeight = "bold",
                }),
                UI.Panel {
                    paddingHorizontal = 6, paddingVertical = 2,
                    backgroundColor = { instTierColor[1], instTierColor[2], instTierColor[3], 40 },
                    borderRadius = 4,
                    children = {
                        FSC.Label("reward.inst_tier", { text = instTierLabel, fontColor = instTierColor }),
                    },
                },
                FSC.Label("reward.inst_desc", {
                    text = bonusInstrument.description,
                    fontColor = COLORS.textSecondary, textAlign = "center",
                    whiteSpace = "normal", width = "90%",
                }),
                FSC.Button("reward.discard_btn", {
                    text = T("reward.discard"),
                    width = 100, height = 32,
                    backgroundColor = GT.btnDangerBg,
                    textColor = GT.withAlpha(GT.dangerRed, 220),
                    borderWidth = 1,
                    borderColor = GT.btnDangerBorder,
                    borderRadius = 16,
                    marginTop = 6,
                    onClick = function()
                        RewardScreen._pendingInstrument = nil
                        -- 生成粉碎粒子
                        if root_ then
                            local pColors = {
                                { instTierColor[1], instTierColor[2], instTierColor[3], 220 },
                                { 255, 220, 150, 200 },
                                { 200, 160, 80, 180 },
                            }
                            for i = 1, 12 do
                                local sz = math.random(4, 9)
                                local c = pColors[math.random(1, #pColors)]
                                local angle = (i - 1) * (math.pi * 2 / 12) + math.random() * 0.5
                                local dist = math.random(90, 200)
                                local dur = string.format("%.1fs", 0.7 + math.random() * 0.5)
                                local p = UI.Panel {
                                    position = "absolute",
                                    width = sz, height = sz,
                                    backgroundColor = c,
                                    borderRadius = sz,
                                    left = "50%", top = "42%",
                                    translateX = math.random(-30, 30),
                                    translateY = math.random(-10, 10),
                                    opacity = 1,
                                    transition = "opacity " .. dur .. " easeIn, translateX " .. dur .. " easeOut, translateY " .. dur .. " easeOut",
                                    zIndex = 100,
                                }
                                root_:AddChild(p)
                                p:SetStyle({
                                    opacity = 0,
                                    translateX = math.cos(angle) * dist,
                                    translateY = math.sin(angle) * dist,
                                })
                            end
                        end
                        -- 淡出面板
                        instPanel:SetStyle({ opacity = 0 })
                    end,
                }),
            },
        }
        table.insert(contentChildren, instPanel)
        -- 保存引用用于延迟入场
        RewardScreen._instPanel = instPanel
        RewardScreen._instTier = bonusInstrument.tier
    end

    -- 是否需要首次选卡教学对话（仅完成过教学战 + 第1关才显示）
    local needSkillPickTutorial = (#skills > 0)
        and Settings.DidTutorialBattle()
        and (params_.tutorialLayer and params_.tutorialLayer == 1)

    -- 技艺选择标题
    if #skills > 0 then
        table.insert(contentChildren, FSC.Label("reward.pick_title", {
            text = T("reward.skill_pick_title"),
            fontColor = COLORS.accent,
            marginTop = 12,
        }))

        -- 技艺卡片行
        local skillCards = UI.Panel {
            flexDirection = "row",
            justifyContent = "center",
            gap = 16,
            flexWrap = "wrap",
            width = "100%",
            paddingHorizontal = 8,
            transition = "opacity 0.25s easeOut",
        }

        ---@type Widget
        local skipBtn = nil

        local resultPanel = UI.Panel {
            id = "rewardResult",
            width = "100%",
            alignItems = "center",
            gap = 6,
            opacity = 0,
            transition = "opacity 0.4s easeOut",
            marginTop = 8,
        }

        -- 收集卡片引用以便实现逐张翻牌
        local cardWidgets = {}

        for i, skill in ipairs(skills) do
            local glowLevel = RarityStyle.getGlowLevel(skill.tier)
            if glowLevel >= 2 then hasHighTier = true end

            local card = CreateSkillCard(skill, function(selected)
                AudioManager.PlaySFX(SFX.UI_CLICK, 0.5)
                SkillTermFloater.Hide()
                local ok, _ = GameRun.AddSkill(selected.id)
                skillCards:SetStyle({ opacity = 0 })
                skipBtn:SetStyle({ opacity = 0, height = 0, marginTop = 0 })

                if ok then
                    AudioManager.PlaySFX(SFX.SKILL_ACQUIRE, 0.65)
                    -- 流光吸收效果
                    if root_ and encBtn_ then
                        local cl = skillCards:GetAbsoluteLayout()
                        if cl then
                            local tc = RarityStyle.getColor(selected.tier)
                            LootBeam.play(root_, cl.x + cl.w * 0.5, cl.y + cl.h * 0.5,
                                encBtn_, { color = tc })
                        end
                    end
                    resultPanel:AddChild(FSC.Label("reward.skill_name", {
                        text = T("reward.skill_acquired", { name = selected.name }),
                        fontColor = COLORS.textPrimary, fontWeight = "bold",
                        whiteSpace = "nowrap",
                    }))
                    resultPanel:AddChild(FSC.Label("reward.skill_desc", {
                        text = selected.description,
                        fontColor = COLORS.textSecondary,
                        whiteSpace = "normal", textAlign = "center",
                    }))
                else
                    resultPanel:AddChild(FSC.Label("reward.skill_maxed", {
                        text = T("reward.skill_maxed", { name = selected.name }),
                        fontColor = COLORS.textSecondary,
                    }))
                end
                resultPanel:SetStyle({ opacity = 1 })

                -- 延迟返回地图
                RewardScreen._returnTimer = 1.8
            end)
            skillCards:AddChild(card)
            cardWidgets[i] = { widget = card, tier = skill.tier }
        end

        table.insert(contentChildren, skillCards)

        -- 翻牌揭示时序（I-1）：逐张翻开，高品阶额外停顿（累积式）
        RewardScreen._revealTimers = {}
        local accDelay = 0.25  -- 第1张翻开延迟
        for i, entry in ipairs(cardWidgets) do
            RewardScreen._revealTimers[i] = {
                delay = accDelay,
                widget = entry.widget,
                tier = entry.tier,
                revealed = false,
            }
            -- 当前卡翻开后，累积下一张的间隔
            local glowLevel = RarityStyle.getGlowLevel(entry.tier)
            local extraPause = (glowLevel >= 2) and 0.2 or 0
            accDelay = accDelay + 0.3 + extraPause
        end

        -- 跳过按钮
        skipBtn = FSC.Button("reward.skip_btn", {
            text = T("reward.skip"),
            width = 140, height = 36,
            backgroundColor = GT.btnSecondaryBg,
            textColor = COLORS.textSecondary,
            borderWidth = 0,
            backgroundImage = "image/btn_rect_frame.png", backgroundFit = "fill",
            imageTint = { GT.borderFaint[1] or 150, GT.borderFaint[2] or 150, GT.borderFaint[3] or 150, 180 },
            borderRadius = 6,
            marginTop = 4,
            transition = "opacity 0.2s easeOut",
            onClick = function()
                if chosen_ then return end
                chosen_ = true
                AudioManager.PlaySFX(SFX.UI_CLICK, 0.5)
                RewardScreen._returnTimer = 0.5
            end,
        })
        table.insert(contentChildren, skipBtn)
        ButtonGlow.flashEntrance(skipBtn, GT.borderFaint, 0.5)

        table.insert(contentChildren, resultPanel)
    else
        -- 没有可选技艺
        table.insert(contentChildren, FSC.Label("reward.no_skills", {
            text = T("reward.no_skills"),
            fontColor = COLORS.textSecondary,
            marginTop = 12,
        }))
        -- 自动跳过
        local contBtn = FSC.Button("reward.continue_btn", {
            text = T("ui.continue"),
            width = 120, height = 38,
            variant = "primary",
            marginTop = 8,
            onClick = function()
                if chosen_ then return end
                chosen_ = true
                AudioManager.PlaySFX(SFX.UI_CLICK, 0.5)
                RewardScreen._returnTimer = 0.3
            end,
        })
        table.insert(contentChildren, contBtn)
        ButtonGlow.flashEntrance(contBtn, COLORS.accent, 0.3)
    end

    root_ = UI.Panel {
        id = "rewardRoot",
        width = "100%",
        height = "100%",
        backgroundColor = { 0, 0, 0, 0 },
        justifyContent = "center",
        alignItems = "center",
        children = {
            -- DM 程序化背景（铺满整屏）
            DMPanel {
                configKey = "reward.selectionBg",
                position = "absolute", left = 0, top = 0,
                width = "100%", height = "100%",
                pointerEvents = "none",
            },
            -- 暗幕遮罩（降低亮度突出前景卡片）
            UI.Panel {
                position = "absolute", left = 0, top = 0,
                width = "100%", height = "100%",
                backgroundColor = { 0, 0, 0, 120 },
                pointerEvents = "none",
            },
            UI.Panel {
                width = "100%",
                alignItems = "center",
                gap = 6,
                paddingVertical = 16,
                paddingHorizontal = 16,
                children = contentChildren,
            },
        },
    }

    -- 按钮组（暂停/乐录/导航）— 手机端左上角，电脑端右上角
    local sm_ = Settings.GetSafeMargin()
    local isMobile_ = Settings.IsSmallScreen()
    local navOverlay_ = nil
    local btnSize_ = isMobile_ and 44 or 36
    local btnRadius_ = isMobile_ and 22 or 18
    local btnTint_ = { GT.border[1] or 180, GT.border[2] or 180, GT.border[3] or 180, 255 }
    local navBtn_ = UI.Button {
        text = "\u{1F9ED}",
        width = btnSize_, height = btnSize_,
        fontSize = isMobile_ and 18 or 16,
        backgroundColor = GT.btnBg,
        backgroundImage = "image/btn_lace_frame.png", backgroundFit = "fill",
        imageTint = btnTint_,
        textColor = GT.btnText,
        borderWidth = 0,
        borderRadius = btnRadius_,
        onClick = function()
            if navOverlay_ then return end
            navOverlay_ = NavigationOverlay.Show(
                root_,
                params_ and params_.mapNodeId or nil,
                function() navOverlay_ = nil end
            )
        end,
    }
    encBtn_ = UI.Button {
        text = "\u{1F4D6}",
        width = btnSize_, height = btnSize_,
        fontSize = isMobile_ and 18 or 16,
        backgroundColor = GT.btnBg,
        backgroundImage = "image/btn_lace_frame.png", backgroundFit = "fill",
        imageTint = btnTint_,
        textColor = GT.btnText,
        borderWidth = 0,
        borderRadius = btnRadius_,
        onClick = function()
            AudioManager.PlaySFX(SFX.UI_CLICK, 0.5)
            local modal = EncyclopediaModal.Create(function() end, root_)
            root_:AddChild(modal)
            modal:Open()
        end,
    }
    local pauseBtn_ = UI.Button {
        text = "||",
        width = btnSize_, height = btnSize_,
        fontSize = isMobile_ and 18 or 16, fontWeight = "bold",
        backgroundColor = GT.btnBg,
        backgroundImage = "image/btn_lace_frame.png", backgroundFit = "fill",
        imageTint = btnTint_,
        textColor = GT.btnText,
        borderWidth = 0,
        borderRadius = btnRadius_,
        onClick = function()
            AudioManager.PlaySFX(SFX.UI_CLICK, 0.5)
            PauseMenu.Open(root_)
        end,
    }
    local btnGroupProps_ = {
        position = "absolute",
        top = 6 + sm_,
        flexDirection = "row", gap = 8,
        zIndex = 30,
    }
    if isMobile_ then
        btnGroupProps_.left = 200 + sm_
        btnGroupProps_.children = { pauseBtn_, encBtn_, navBtn_ }
    else
        btnGroupProps_.right = 8 + sm_
        btnGroupProps_.children = { navBtn_, encBtn_, pauseBtn_ }
    end
    root_:AddChild(UI.Panel(btnGroupProps_))

    RewardScreen._returnTimer = nil
    RewardScreen._revealElapsed = 0
    RewardScreen._flashOverlay = nil
    -- 注意：_instPanel 在上方 bonusInstrument 分支中已赋值，不要重置
    RewardScreen._instRevealed = false

    -- 传奇闪白遮罩（预创建，平时不可见）
    if hasHighTier then
        RewardScreen._flashOverlay = UI.Panel {
            position = "absolute",
            width = "100%", height = "100%",
            backgroundColor = GT.textPrimary,
            opacity = 0,
            zIndex = 50,
            pointerEvents = "none",
        }
        root_:AddChild(RewardScreen._flashOverlay)
    end

    -- I-4: 确认冲击波粒子层
    local ParticleWidget = require("widgets.ParticleWidget")
    RewardScreen._particleWidget = ParticleWidget { zIndex = 45 }
    root_:AddChild(RewardScreen._particleWidget)

    -- 乐器面板延迟入场引用（instPanel 变量在上方定义）

    -- 首次选卡教学：显示教师对话引导
    if needSkillPickTutorial then
        local dialogueData = TutorialDialogues.SKILL_PICK
        DialogueModal.Show(root_, {
            portrait = dialogueData.portrait,
            portraitSide = dialogueData.portraitSide,
            characterName = dialogueData.characterName,
            lines = dialogueData.lines,
            onComplete = function()
                -- 对话结束，玩家可自由选卡
            end,
        })
    end

    -- 编辑材质按钮（仅GM模式）
    local matEditBtn = MaterialEditOverlay.CreateEditButton("Reward", root_)
    if matEditBtn then root_:AddChild(matEditBtn) end

    return root_
end

-- ============================================================================
-- Update
-- ============================================================================

function RewardScreen.Update(dt)
    -- 教学对话动画更新
    DialogueModal.Update(dt)
    -- 关键词浮窗动画
    KeywordTooltip.Update(dt)

    -- ── 翻牌揭示时序（I-1）────────────────────────
    if RewardScreen._revealTimers and RewardScreen._revealElapsed ~= nil then
        RewardScreen._revealElapsed = RewardScreen._revealElapsed + dt
        local allRevealed = true
        for _, entry in ipairs(RewardScreen._revealTimers) do
            if not entry.revealed and RewardScreen._revealElapsed >= entry.delay then
                entry.revealed = true
                -- 翻开卡片（使用 Animate 逐帧插值，避免 SetStyle+transition 的大小跳变）
                entry.widget:Animate({
                    keyframes = {
                        [0] = { opacity = 0, scale = 0.88, translateY = 16 },
                        [1] = { opacity = 1, scale = 1.0, translateY = 0 },
                    },
                    duration = 0.28,
                    easing = "easeOut",
                    fillMode = "forwards",
                })
                -- 高阶/传奇触发闪白
                local glowLevel = RarityStyle.getGlowLevel(entry.tier)
                if glowLevel >= 2 and RewardScreen._flashOverlay then
                    RarityStyle.playFlash(RewardScreen._flashOverlay)
                end
            end
            if not entry.revealed then allRevealed = false end
        end
        -- 所有卡片翻完后，延迟入场乐器面板
        if allRevealed then
            if RewardScreen._instPanel and not RewardScreen._instRevealed then
                RewardScreen._instRevealed = true
                RewardScreen._instPanel:SetStyle({ opacity = 1, scale = 1.0 })
                -- 传奇乐器呼吸动画
                if RewardScreen._instTier then
                    RarityStyle.applyAnimation(RewardScreen._instPanel, RewardScreen._instTier, "large")
                end
                -- 传奇乐器闪白
                if RewardScreen._instTier and RarityStyle.getGlowLevel(RewardScreen._instTier) >= 3
                   and RewardScreen._flashOverlay then
                    RarityStyle.playFlash(RewardScreen._flashOverlay)
                end
            end
            RewardScreen._revealTimers = nil  -- 完成，停止检查
        end
    end

    -- ── 教学乐器面板入场动画 ──
    if RewardScreen._tutInstPanel and not RewardScreen._tutInstRevealed then
        RewardScreen._tutInstRevealed = true
        RewardScreen._tutInstPanel:SetStyle({ opacity = 1, scale = 1.0 })
        RarityStyle.applyAnimation(RewardScreen._tutInstPanel, "starter", "large")
    end

    -- ── 教学奖励：延迟自动触发对话（替代手动点"继续"按钮）──
    if RewardScreen._tutDialogueDelay then
        RewardScreen._tutDialogueDelay = RewardScreen._tutDialogueDelay - dt
        if RewardScreen._tutDialogueDelay <= 0 then
            RewardScreen._tutDialogueDelay = nil
            local dialogueData = TutorialDialogues.REWARD
            DialogueModal.Show(root_, {
                portrait = dialogueData.portrait,
                portraitSide = dialogueData.portraitSide,
                characterName = dialogueData.characterName,
                lines = dialogueData.lines,
                onComplete = function()
                    RewardScreen._returnTimer = 0.5
                end,
            })
        end
    end

    if RewardScreen._returnTimer then
        RewardScreen._returnTimer = RewardScreen._returnTimer - dt
        if RewardScreen._returnTimer <= 0 then
            RewardScreen._returnTimer = nil

            -- 未舍弃的乐器：装备 + 播放流光吸收 + 延迟切换
            if RewardScreen._pendingInstrument and not RewardScreen._instLootPlayed then
                GameRun.AddRelic(RewardScreen._pendingInstrument.id)
                RewardScreen._instLootPlayed = true
                -- 播放乐器流光吸收效果
                if root_ and encBtn_ and RewardScreen._instPanel then
                    local il = RewardScreen._instPanel:GetAbsoluteLayout()
                    if il then
                        local tc = RarityStyle.getColor(RewardScreen._instTier or "common")
                        LootBeam.play(root_, il.x + il.w * 0.5, il.y + il.h * 0.5,
                            encBtn_, { color = tc })
                    end
                    -- 淡出乐器面板
                    RewardScreen._instPanel:SetStyle({ opacity = 0, scale = 0.9 })
                end
                RewardScreen._pendingInstrument = nil
                -- 等流光飞完再切换（0.9s飞行 + 8*0.08间隔 + 余量）
                RewardScreen._returnTimer = 1.6
                return
            end

            -- 返回地图（教学模式传递教学标记）
            local switchParams = {}
            if params_ and params_.mapNodeId then
                switchParams.completedNodeId = params_.mapNodeId
            end
            if params_ and params_.isTutorial then
                switchParams.fromTutorial = true
            end
            ScreenManager.Switch("map", switchParams)
        end
    end
end

-- ============================================================================
-- 教学奖励（简化流程）
-- ============================================================================

function RewardScreen._CreateTutorialReward()
    local guitar = InstrumentData.Get("electric_guitar")
    local guitarName = guitar and guitar.name or "老师送的电吉他"
    local guitarDesc = guitar and guitar.description or "增加跟拍容错"
    local tier = (guitar and guitar.tier) or "common"
    local tierColor = RarityStyle.getColor(tier)

    local contentChildren = {}

    -- 胜利标题
    table.insert(contentChildren, FSC.Label("reward.victory_title", {
        text = T("reward.tutorial_victory"),
        fontColor = COLORS.gold, fontWeight = "bold",
        whiteSpace = "nowrap",
    }))
    table.insert(contentChildren, FSC.Label("reward.subtitle", {
        text = T("reward.tutorial_subtitle"),
        fontColor = COLORS.textSecondary,
    }))

    -- 电吉他说明面板（与精英乐器格式一致）
    local instRarityStyle = RarityStyle.getStyle(tier, "large")
    local instHasIcon = guitar and guitar.icon and #guitar.icon > 0
    local instTierLabel = InstrumentData.TIER_LABEL and InstrumentData.TIER_LABEL[tier] or tier
    local tutInstDmOpts = getInstCardDmOpts(tier)

    local instPanel = UI.Panel {
        width = "85%", marginTop = 10,
        padding = 10,
        backgroundColor = { 0, 0, 0, 0 },
        borderRadius = 10,
        overflow = "hidden",
        alignItems = "center",
        gap = 4,
        -- 入场动画
        opacity = 0,
        scale = 0.9,
        transition = "opacity 0.5s easeOut, scale 0.5s easeOutBack",
        children = {
            -- DM 纹理背景层（hue/saturation 按乐器品质动态变化）
            DMPanel {
                configKey = "reward.instrumentCard",
                dmOpts = tutInstDmOpts,
                position = "absolute", left = 0, top = 0,
                width = "100%", height = "100%",
                pointerEvents = "none",
            },
            FSC.Label("reward.inst_title", {
                text = T("reward.tutorial_instrument"),
                fontColor = COLORS.gold, fontWeight = "bold",
            }),
            -- 乐器图标（花边框覆盖层）
            RarityStyle.wrapWithFrame(
                UI.Panel {
                    width = 48, height = 48,
                    backgroundColor = { tierColor[1], tierColor[2], tierColor[3], 30 },
                    justifyContent = "center", alignItems = "center",
                    backgroundImage = instHasIcon and guitar.icon or nil,
                    backgroundFit = "contain",
                    children = not instHasIcon and {
                        UI.Label { text = "\u{1F3B8}", fontSize = 22 },
                    } or nil,
                },
                "instrument", tier, 48
            ),
            FSC.Label("reward.inst_name", {
                text = guitarName,
                fontColor = tierColor, fontWeight = "bold",
            }),
            -- 品质标签
            UI.Panel {
                paddingHorizontal = 6, paddingVertical = 2,
                backgroundColor = { tierColor[1], tierColor[2], tierColor[3], 40 },
                borderRadius = 4,
                children = {
                    FSC.Label("reward.inst_tier", { text = instTierLabel, fontColor = tierColor }),
                },
            },
            FSC.Label("reward.inst_desc", {
                text = guitarDesc,
                fontColor = COLORS.textSecondary,
                textAlign = "center", whiteSpace = "normal", width = "90%",
            }),
        },
    }
    table.insert(contentChildren, instPanel)
    -- 延迟入场动画
    RewardScreen._tutInstPanel = instPanel
    RewardScreen._tutInstRevealed = false

    -- 延迟自动触发教学对话（不需要手动点"继续"）
    RewardScreen._tutDialogueDelay = 1.8  -- 电吉他入场动画(0.5s) + 展示时间(1.3s)

    root_ = UI.Panel {
        id = "rewardRoot",
        width = "100%",
        height = "100%",
        backgroundColor = { 0, 0, 0, 0 },
        justifyContent = "center",
        alignItems = "center",
        children = {
            -- DM 程序化背景（与精英奖励一致）
            DMPanel {
                configKey = "reward.selectionBg",
                position = "absolute", left = 0, top = 0,
                width = "100%", height = "100%",
                pointerEvents = "none",
            },
            -- 暗幕遮罩（仅压暗背景，内容面板在其上方不受影响）
            UI.Panel {
                position = "absolute", left = 0, top = 0,
                width = "100%", height = "100%",
                backgroundColor = { 0, 0, 0, 120 },
                pointerEvents = "none",
            },
            UI.Panel {
                position = "relative",
                zIndex = 1,
                width = "100%",
                alignItems = "center",
                gap = 6,
                paddingVertical = 16,
                paddingHorizontal = 16,
                children = contentChildren,
            },
        },
    }

    RewardScreen._pendingInstrument = nil
    RewardScreen._returnTimer = nil

    -- 编辑材质按钮（仅GM模式）
    local matEditBtn2 = MaterialEditOverlay.CreateEditButton("Reward", root_)
    if matEditBtn2 then root_:AddChild(matEditBtn2) end

    return root_
end

-- ============================================================================
-- Destroy
-- ============================================================================

function RewardScreen.Destroy()
    print("[RewardScreen] Destroy")
    DialogueModal.Reset()
    root_ = nil
    RewardScreen._pendingInstrument = nil
    params_ = nil
    RewardScreen._returnTimer = nil
    RewardScreen._revealTimers = nil
    RewardScreen._revealElapsed = nil
    RewardScreen._flashOverlay = nil
    RewardScreen._particleWidget = nil
    RewardScreen._instPanel = nil
    RewardScreen._instTier = nil
    RewardScreen._instRevealed = nil
    RewardScreen._instLootPlayed = nil
    RewardScreen._tutInstPanel = nil
    RewardScreen._tutInstRevealed = nil
    RewardScreen._tutDialogueDelay = nil
    encBtn_ = nil
end

return RewardScreen

