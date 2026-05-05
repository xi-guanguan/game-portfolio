-- ============================================================================
-- DevTestModal - 开发者测试弹窗
-- 从 TitleScreen 提取，未来归入 Debug 模式体系
-- ============================================================================

local UI = require("urhox-libs/UI")
local ScreenManager = require("core.ScreenManager")
local GameRun = require("core.GameRun")
local AudioManager = require("core.AudioManager")
local Settings = require("core.Settings")
local EnemyData = require("data.EnemyData")
local SkillData = require("data.SkillData")
local InstrumentData = require("data.InstrumentData")

local EnemyLoadoutGen = require("battle.EnemyLoadoutGenerator")

local SFX = AudioManager.SFX

local DevTestModal = {}

--- 创建开发者测试弹窗
---@param parentRoot? Widget 父容器（用于挂载子弹窗到 widget 树）
---@return Widget modal
function DevTestModal.Create(parentRoot)
    local accentColor = { 212, 165, 255, 255 }
    local textColor = { 220, 210, 240, 255 }
    local goldColor = { 255, 215, 0, 220 }
    local dimColor = { 160, 150, 180, 255 }
    local DEV_STACK_CAP = 5  -- 无上限技艺在测试模式下的叠加上限

    -- 怪物列表
    local enemyList = {
        { id = "music_lover",     label = "音乐爱好者 (入门)", tier = "normal" },
        { id = "amateur_singer",  label = "社团新人 (普通)",   tier = "normal" },
        { id = "street_musician", label = "社团乐手 (普通)",   tier = "normal" },
        { id = "band_member",     label = "校园歌手 (普通)",   tier = "normal" },
        { id = "transfer_student",label = "神秘转学生 (精英)", tier = "elite" },
        { id = "elite_band",      label = "乐队主力 (精英)",   tier = "elite" },
        { id = "school_champion", label = "校园最强歌姬 (Boss)", tier = "boss" },
    }

    -- 选中状态
    local selectedEnemy = "amateur_singer"
    local selectedTier = "normal"
    local devHp = 200
    local devCharge = 0
    local skillStacks = {}    -- { [skillId] = count }
    local selectedRelics = {} -- { [relicId] = true }

    -- 对手装备选择
    local enemySkillStacks = {}    -- { [skillId] = count }
    local selectedEnemyRelics = {} -- { [relicId] = true }

    -- Widget 引用
    local enemyBtnWidgets = {}
    local skillBtnWidgets = {}  -- { [skillId] = widget }
    local relicBtnWidgets = {}  -- { [relicId] = widget }
    local enemySkillBtnWidgets = {}  -- { [skillId] = widget }
    local enemyRelicBtnWidgets = {}  -- { [relicId] = widget }

    -- ── 怪物选择按钮 ──
    local enemyChildren = {}
    for i, e in ipairs(enemyList) do
        local isSelected = (e.id == selectedEnemy)
        local btn = UI.Button {
            id = "devEnemy_" .. e.id,
            text = e.label,
            width = "100%", height = 30, fontSize = 11,
            backgroundColor = isSelected and { 100, 50, 160, 200 } or { 50, 35, 80, 120 },
            textColor = isSelected and { 255, 255, 255, 255 } or dimColor,
            borderWidth = 1,
            borderColor = isSelected and accentColor or { 80, 70, 100, 100 },
            borderRadius = 6,
            transition = "backgroundColor 0.15s easeOut, borderColor 0.15s easeOut",
            onClick = function()
                AudioManager.PlaySFX(SFX.UI_CLICK, 0.4)
                selectedEnemy = e.id
                selectedTier = e.tier
                for j, btn2 in ipairs(enemyBtnWidgets) do
                    local sel = (enemyList[j].id == selectedEnemy)
                    btn2:SetStyle({
                        backgroundColor = sel and { 100, 50, 160, 200 } or { 50, 35, 80, 120 },
                        textColor = sel and { 255, 255, 255, 255 } or dimColor,
                        borderColor = sel and accentColor or { 80, 70, 100, 100 },
                    })
                end
            end,
        }
        enemyBtnWidgets[i] = btn
        table.insert(enemyChildren, btn)
    end

    -- ── 技艺按钮 (按稀有度分组, 点击循环叠加) ──
    local skillChildren = {}
    local skillTiers = { "beginner", "advanced", "expert" }
    for _, tier in ipairs(skillTiers) do
        local skills = SkillData.GetByTier(tier)
        local tierColor = SkillData.TIER_COLOR[tier] or accentColor
        local tierLabel = SkillData.TIER_LABEL[tier] or tier

        table.insert(skillChildren, UI.Label {
            text = "── " .. tierLabel .. " ──",
            fontSize = 11, fontColor = tierColor, fontWeight = "bold",
            marginTop = 3, textAlign = "center",
        })

        for _, skill in ipairs(skills) do
            local canStack, maxStack = SkillData.IsStackable(skill.id)
            local devMax = canStack and ((maxStack == 0) and DEV_STACK_CAP or maxStack) or 1

            local btn = UI.Button {
                text = skill.name,
                width = "100%", height = 25, fontSize = 10,
                backgroundColor = { 50, 35, 80, 120 },
                textColor = dimColor,
                borderWidth = 1, borderColor = { 80, 70, 100, 80 }, borderRadius = 5,
                transition = "backgroundColor 0.12s easeOut",
                onClick = function()
                    AudioManager.PlaySFX(SFX.UI_CLICK, 0.3)
                    local current = skillStacks[skill.id] or 0
                    local next = current + 1
                    if next > devMax then next = 0 end
                    skillStacks[skill.id] = next > 0 and next or nil

                    local label = skill.name
                    if next > 0 then
                        if canStack then
                            label = skill.name .. " \u{00D7}" .. next
                        else
                            label = skill.name .. " \u{2713}"
                        end
                    end

                    skillBtnWidgets[skill.id]:SetStyle({
                        text = label,
                        backgroundColor = next > 0 and { 60, 100, 60, 180 } or { 50, 35, 80, 120 },
                        textColor = next > 0 and { 200, 255, 200, 255 } or dimColor,
                        borderColor = next > 0 and { 100, 200, 100, 200 } or { 80, 70, 100, 80 },
                    })
                end,
            }
            skillBtnWidgets[skill.id] = btn
            table.insert(skillChildren, btn)
        end
    end

    -- ── 乐器按钮 (按稀有度分组, 唯一切换) ──
    local relicChildren = {}
    local instTiers = { "common", "tuned", "custom", "legendary" }
    for _, tier in ipairs(instTiers) do
        local instruments = InstrumentData.GetByTier(tier)
        local tierColor = InstrumentData.TIER_COLOR[tier] or goldColor
        local tierLabel = InstrumentData.TIER_LABEL[tier] or tier

        table.insert(relicChildren, UI.Label {
            text = "── " .. tierLabel .. " ──",
            fontSize = 11, fontColor = tierColor, fontWeight = "bold",
            marginTop = 3, textAlign = "center",
        })

        for _, inst in ipairs(instruments) do
            local btn = UI.Button {
                text = inst.name,
                width = "100%", height = 25, fontSize = 10,
                backgroundColor = { 50, 35, 80, 120 },
                textColor = dimColor,
                borderWidth = 1, borderColor = { 80, 70, 100, 80 }, borderRadius = 5,
                transition = "backgroundColor 0.12s easeOut",
                onClick = function()
                    AudioManager.PlaySFX(SFX.UI_CLICK, 0.3)
                    if selectedRelics[inst.id] then
                        selectedRelics[inst.id] = nil
                        relicBtnWidgets[inst.id]:SetStyle({
                            text = inst.name,
                            backgroundColor = { 50, 35, 80, 120 },
                            textColor = dimColor,
                            borderColor = { 80, 70, 100, 80 },
                        })
                    else
                        selectedRelics[inst.id] = true
                        relicBtnWidgets[inst.id]:SetStyle({
                            text = inst.name .. " \u{2713}",
                            backgroundColor = { 100, 80, 30, 180 },
                            textColor = goldColor,
                            borderColor = { 200, 170, 60, 200 },
                        })
                    end
                end,
            }
            relicBtnWidgets[inst.id] = btn
            table.insert(relicChildren, btn)
        end
    end

    -- ── 对手技艺按钮 ──
    local enemyAccent = { 255, 150, 120, 255 }
    local enemySkillChildren = {}
    for _, tier in ipairs(skillTiers) do
        local skills = SkillData.GetByTier(tier)
        local tierColor = SkillData.TIER_COLOR[tier] or enemyAccent
        local tierLabel = SkillData.TIER_LABEL[tier] or tier
        table.insert(enemySkillChildren, UI.Label {
            text = "── " .. tierLabel .. " ──",
            fontSize = 11, fontColor = tierColor, fontWeight = "bold",
            marginTop = 3, textAlign = "center",
        })
        for _, skill in ipairs(skills) do
            local canStack, maxStack = SkillData.IsStackable(skill.id)
            local devMax = canStack and ((maxStack == 0) and DEV_STACK_CAP or maxStack) or 1
            local btn = UI.Button {
                text = skill.name,
                width = "100%", height = 25, fontSize = 10,
                backgroundColor = { 80, 35, 35, 120 },
                textColor = dimColor,
                borderWidth = 1, borderColor = { 100, 70, 70, 80 }, borderRadius = 5,
                transition = "backgroundColor 0.12s easeOut",
                onClick = function()
                    AudioManager.PlaySFX(SFX.UI_CLICK, 0.3)
                    local current = enemySkillStacks[skill.id] or 0
                    local nxt = current + 1
                    if nxt > devMax then nxt = 0 end
                    enemySkillStacks[skill.id] = nxt > 0 and nxt or nil
                    local label = skill.name
                    if nxt > 0 then
                        if canStack then
                            label = skill.name .. " \u{00D7}" .. nxt
                        else
                            label = skill.name .. " \u{2713}"
                        end
                    end
                    enemySkillBtnWidgets[skill.id]:SetStyle({
                        text = label,
                        backgroundColor = nxt > 0 and { 120, 60, 60, 180 } or { 80, 35, 35, 120 },
                        textColor = nxt > 0 and { 255, 200, 200, 255 } or dimColor,
                        borderColor = nxt > 0 and { 200, 100, 100, 200 } or { 100, 70, 70, 80 },
                    })
                end,
            }
            enemySkillBtnWidgets[skill.id] = btn
            table.insert(enemySkillChildren, btn)
        end
    end

    -- ── 对手乐器按钮 ──
    local enemyRelicChildren = {}
    for _, tier in ipairs(instTiers) do
        local instruments = InstrumentData.GetByTier(tier)
        local tierColor = InstrumentData.TIER_COLOR[tier] or goldColor
        local tierLabel = InstrumentData.TIER_LABEL[tier] or tier
        table.insert(enemyRelicChildren, UI.Label {
            text = "── " .. tierLabel .. " ──",
            fontSize = 11, fontColor = tierColor, fontWeight = "bold",
            marginTop = 3, textAlign = "center",
        })
        for _, inst in ipairs(instruments) do
            local btn = UI.Button {
                text = inst.name,
                width = "100%", height = 25, fontSize = 10,
                backgroundColor = { 80, 35, 35, 120 },
                textColor = dimColor,
                borderWidth = 1, borderColor = { 100, 70, 70, 80 }, borderRadius = 5,
                transition = "backgroundColor 0.12s easeOut",
                onClick = function()
                    AudioManager.PlaySFX(SFX.UI_CLICK, 0.3)
                    if selectedEnemyRelics[inst.id] then
                        selectedEnemyRelics[inst.id] = nil
                        enemyRelicBtnWidgets[inst.id]:SetStyle({
                            text = inst.name,
                            backgroundColor = { 80, 35, 35, 120 },
                            textColor = dimColor,
                            borderColor = { 100, 70, 70, 80 },
                        })
                    else
                        selectedEnemyRelics[inst.id] = true
                        enemyRelicBtnWidgets[inst.id]:SetStyle({
                            text = inst.name .. " \u{2713}",
                            backgroundColor = { 140, 60, 30, 180 },
                            textColor = { 255, 200, 120, 255 },
                            borderColor = { 255, 170, 60, 200 },
                        })
                    end
                end,
            }
            enemyRelicBtnWidgets[inst.id] = btn
            table.insert(enemyRelicChildren, btn)
        end
    end

    -- ── 节奏感(HP) Slider ──
    local hpValLabel = UI.Label {
        text = "80", fontSize = 12, fontColor = textColor, width = 30, textAlign = "right",
    }
    local hpRow = UI.Panel {
        flexDirection = "row", alignItems = "center", gap = 6, width = "100%",
        children = {
            UI.Label { text = "节奏感(HP)", fontSize = 12, fontColor = accentColor, width = 30 },
            UI.Slider {
                flex = 1, height = 20,
                min = 1, max = 200, value = 80,
                onChange = function(self, v)
                    devHp = math.floor(v)
                    hpValLabel:SetStyle({ text = tostring(devHp) })
                end,
            },
            hpValLabel,
        },
    }

    -- ── Charge Slider (max=5 for overdrive testing) ──
    local chargeValLabel = UI.Label {
        text = "0", fontSize = 12, fontColor = textColor, width = 30, textAlign = "right",
    }
    local chargeRow = UI.Panel {
        flexDirection = "row", alignItems = "center", gap = 6, width = "100%",
        children = {
            UI.Label { text = "蓄力", fontSize = 12, fontColor = accentColor, width = 30 },
            UI.Slider {
                flex = 1, height = 20,
                min = 0, max = 5, value = 0,
                onChange = function(self, v)
                    devCharge = math.floor(v)
                    chargeValLabel:SetStyle({ text = tostring(devCharge) })
                end,
            },
            chargeValLabel,
        },
    }

    -- ── 十二律系统开关 ──
    local devSlotCapEnabled = true
    local devSlotCap = 12
    local slotCapValLabel = UI.Label {
        text = "12", fontSize = 12, fontColor = textColor, width = 30, textAlign = "right",
    }
    local slotCapSlider = UI.Slider {
        flex = 1, height = 20,
        min = 1, max = 20, value = 12,
        onChange = function(self, v)
            devSlotCap = math.floor(v)
            slotCapValLabel:SetStyle({ text = tostring(devSlotCap) })
        end,
    }
    local slotCapRow = UI.Panel {
        flexDirection = "row", alignItems = "center", gap = 6, width = "100%",
        children = {
            UI.Label { text = "槽位上限", fontSize = 12, fontColor = accentColor, width = 50 },
            slotCapSlider,
            slotCapValLabel,
        },
    }
    local slotCapToggleLabel = UI.Label {
        text = "十二律: 开启", fontSize = 12, fontColor = goldColor,
    }
    local slotCapToggle = UI.Button {
        text = "切换", width = 50, height = 24, fontSize = 11,
        onClick = function()
            devSlotCapEnabled = not devSlotCapEnabled
            slotCapToggleLabel:SetStyle({
                text = devSlotCapEnabled and "十二律: 开启" or "十二律: 关闭",
                fontColor = devSlotCapEnabled and goldColor or dimColor,
            })
        end,
    }
    local slotCapSection = UI.Panel {
        width = "100%", gap = 4,
        children = {
            UI.Panel {
                flexDirection = "row", alignItems = "center", gap = 8, width = "100%",
                children = { slotCapToggleLabel, slotCapToggle },
            },
            slotCapRow,
        },
    }

    -- ── 启动测试的公共逻辑 ──
    local function applyDevState()
        GameRun.Init()
        GameRun.Set("playerHp", devHp)
        GameRun.Set("maxPlayerHp", devHp)
        GameRun.Set("charge", devCharge)
        for skillId, count in pairs(skillStacks) do
            for i = 1, count do
                GameRun.AddSkill(skillId)
            end
        end
        for relicId, _ in pairs(selectedRelics) do
            GameRun.AddRelic(relicId)
        end
        -- 十二律系统
        GameRun.SetSkillSlotCapEnabled(devSlotCapEnabled)
        if devSlotCapEnabled then
            -- 先设上限再抽取（ChangeSkillSlotCap 是 delta，这里直接设绝对值）
            GameRun.Set("skillSlotCap", devSlotCap)
        end
    end

    -- ── 组装弹窗 ──
    ---@type Widget
    local modal
    local mainScrollView = UI.ScrollView {
        width = "100%", scrollY = true, bounces = false, gap = 6,
                children = {
                    -- 怪物选择
                    UI.Label { text = "选择对手", fontSize = 13, fontColor = goldColor, fontWeight = "bold" },
                    UI.Panel { width = "100%", gap = 3, children = enemyChildren },

                    -- 玩家状态
                    UI.Label { text = "玩家初始状态", fontSize = 13, fontColor = goldColor, fontWeight = "bold", marginTop = 4 },
                    hpRow,
                    chargeRow,
                    slotCapSection,

                    -- 两列: 技艺 | 乐器
                    UI.Panel {
                        flexDirection = "row", gap = 8, width = "100%", marginTop = 4,
                        children = {
                            -- 技艺列
                            UI.Panel {
                                flex = 1, gap = 2,
                                children = {
                                    UI.Label { text = "技艺 (点击选择/叠加)", fontSize = 12, fontColor = accentColor, fontWeight = "bold" },
                                    UI.ScrollView {
                                        width = "100%", height = 280, gap = 2,
                                        children = skillChildren,
                                    },
                                },
                            },
                            -- 乐器列
                            UI.Panel {
                                flex = 1, gap = 2,
                                children = {
                                    UI.Label { text = "乐器 (唯一/无上限)", fontSize = 12, fontColor = goldColor, fontWeight = "bold" },
                                    UI.ScrollView {
                                        width = "100%", height = 280, gap = 2,
                                        children = relicChildren,
                                    },
                                },
                            },
                        },
                    },

                    -- 对手初始装备 (留空=自动生成)
                    UI.Label { text = "对手初始装备 (留空=自动生成)", fontSize = 13, fontColor = enemyAccent, fontWeight = "bold", marginTop = 4 },
                    UI.Panel {
                        flexDirection = "row", gap = 8, width = "100%",
                        children = {
                            UI.Panel {
                                flex = 1, gap = 2,
                                children = {
                                    UI.Label { text = "敌方技艺 (点击选择/叠加)", fontSize = 12, fontColor = enemyAccent, fontWeight = "bold" },
                                    UI.ScrollView {
                                        width = "100%", height = 280, gap = 2,
                                        children = enemySkillChildren,
                                    },
                                },
                            },
                            UI.Panel {
                                flex = 1, gap = 2,
                                children = {
                                    UI.Label { text = "敌方乐器", fontSize = 12, fontColor = { 255, 180, 100, 255 }, fontWeight = "bold" },
                                    UI.ScrollView {
                                        width = "100%", height = 280, gap = 2,
                                        children = enemyRelicChildren,
                                    },
                                },
                            },
                        },
                    },

                    -- 按钮区域
                    UI.Panel {
                        width = "100%", alignItems = "center", marginTop = 8, gap = 8,
                        children = {

                            -- 开始战斗按钮
                            UI.Button {
                                text = "开始测试战斗", width = 220, height = 44, fontSize = 15,
                                variant = "primary",
                                backgroundColor = { 100, 50, 160, 230 },
                                borderRadius = 22, borderWidth = 2,
                                borderColor = accentColor,
                                onClick = function()
                                    AudioManager.PlaySFX(SFX.UI_CLICK, 0.7)
                                    applyDevState()
                                    local devBgm, devBeatMap, devOffset = AudioManager.GetBattleBGM(selectedTier)

                                    -- 构建对手装备（如有选择则覆盖自动生成）
                                    local devEnemyLoadout = nil
                                    local hasEnemyGear = next(enemySkillStacks) ~= nil or next(selectedEnemyRelics) ~= nil
                                    if hasEnemyGear then
                                        local loadoutSkills = {}
                                        for skillId, count in pairs(enemySkillStacks) do
                                            local def = SkillData.Get(skillId)
                                            if def then
                                                table.insert(loadoutSkills, {
                                                    id = skillId, name = def.name, tier = def.tier,
                                                    icon = def.icon, description = def.description,
                                                    stack = count,
                                                })
                                            end
                                        end
                                        local loadoutInstruments = {}
                                        for relicId in pairs(selectedEnemyRelics) do
                                            local def = InstrumentData.Get(relicId)
                                            if def then
                                                table.insert(loadoutInstruments, {
                                                    id = relicId, name = def.name, tier = def.tier,
                                                    icon = def.icon, description = def.description,
                                                })
                                            end
                                        end
                                        devEnemyLoadout = { skills = loadoutSkills, instruments = loadoutInstruments }
                                    end

                                    modal:Close()
                                    ScreenManager.Switch("battle_v2", {
                                        enemyId = selectedEnemy,
                                        devMode = true,
                                        bgmPath = devBgm,
                                        beatMapPath = devBeatMap,
                                        audioOffset = devOffset,
                                        cachedLoadout = devEnemyLoadout,
                                    })
                                end,
                            },
                            -- 进入地图按钮
                            UI.Button {
                                text = "进入地图(测试)", width = 220, height = 44, fontSize = 15,
                                variant = "primary",
                                backgroundColor = { 40, 100, 60, 230 },
                                borderRadius = 22, borderWidth = 2,
                                borderColor = { 80, 200, 120, 255 },
                                onClick = function()
                                    AudioManager.PlaySFX(SFX.UI_CLICK, 0.7)
                                    applyDevState()
                                    GameRun.Set("devMode", true)
                                    modal:Close()
                                    ScreenManager.Switch("map")
                                end,
                            },

                        },
                    },
                },
    }

    -- 计算 ScrollView 可用高度：Modal 90% 屏高 - header(56) - padding(32)
    local dpr = graphics:GetDPR()
    local screenH = graphics:GetHeight() / dpr
    local modalSize = Settings.ModalSize("fullscreen")
    local maxRatio = (modalSize == "fullscreen") and 0.9 or 0.8
    local scrollH = math.floor(screenH * maxRatio - 56 - 32)

    mainScrollView:SetStyle({ height = scrollH })

    modal = UI.Modal {
        title = "开发者测试", size = modalSize,
        children = { mainScrollView },
    }

    modal.OnWheel = function(self, dx, dy)
        mainScrollView:OnWheel(dx, dy)
    end

    return modal
end

return DevTestModal

