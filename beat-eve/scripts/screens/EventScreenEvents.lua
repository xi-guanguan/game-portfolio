-- ============================================================================
-- screens/EventScreenEvents.lua
-- 奇遇事件定义：8个随机事件的数据+执行逻辑
-- 从 EventScreen.lua 提取，减少主文件行数
-- ============================================================================

local UI = require("urhox-libs/UI")
local GameRun = require("core.GameRun")
local AudioManager = require("core.AudioManager")
local LootUtils = require("utils.LootUtils")
local SeedManager = require("core.SeedManager")
local ScreenManager = require("core.ScreenManager")
local MapData = require("data.MapData")
local EnemyData = require("data.EnemyData")
local GT = require("core.GameTheme")
local DMPanel = require("widgets.DMPanel")

local SFX = AudioManager.SFX
local COLORS = GT.screenColors("event")

local E = {}

-- ============================================================================
-- 绑定变量（由 EventScreen.lua 调用 Bind 注入）
-- ============================================================================
local EventScreen   -- 主模块引用（用于 ._ShowResult）
local getParams     -- function() return params_ end
local setReturnTimer -- function(v) returnTimer_ = v end
local setParamsField -- function(k, v) params_[k] = v end

--- 绑定外部依赖（必须在任何 execute 调用前完成）
---@param deps table { EventScreen, getParams, setReturnTimer, setParamsField }
function E.Bind(deps)
    EventScreen     = deps.EventScreen
    getParams       = deps.getParams
    setReturnTimer  = deps.setReturnTimer
    setParamsField  = deps.setParamsField
end

-- ============================================================================
-- 事件ID → 背景图映射
-- ============================================================================
E.EVENT_BG_MAP = {
    rooftop                = "image/tiantai.jpg",
    sheet_music            = "image/canye.jpg",
    club_recruit           = "image/new one.jpg",
    vending_machine        = "image/售货机.jpg",
    practice_room_conflict = "image/对抗.jpg",
    transfer_student       = "image/转学生事件.jpg",
    old_music_shop         = "image/oldshop.jpg",
    senior_advice          = "image/senior.jpg",
}

-- ============================================================================
-- 非战斗死亡检查
-- ============================================================================

--- 扣血后检查HP是否归零，如果是则显示死亡并返回标题
---@param resultPanel Widget
---@return boolean isDead 是否已死亡（调用者应跳过后续逻辑）
local function CheckNonBattleDeath(resultPanel)
    local hp = GameRun.Get("playerHp") or 0
    if hp <= 0 then
        resultPanel:ClearChildren()
        resultPanel:AddChild(UI.Label {
            text = "\u{1F480} 体力耗尽...", fontFamily = "display",
            fontSize = 20, fontColor = COLORS.danger, fontWeight = "bold",
            textAlign = "center",
        })
        resultPanel:AddChild(UI.Label {
            text = "你倒在了校园的角落", fontFamily = "wenkai",
            fontSize = 14, fontColor = COLORS.textSecondary,
            textAlign = "center",
        })
        resultPanel:SetStyle({ opacity = 1 })
        AudioManager.PlaySFX(SFX.DAMAGE_TAKEN, 0.8)
        -- 延迟后返回标题
        setReturnTimer(3.0)
        -- 标记特殊返回：死亡回标题
        setParamsField("deathReturn", true)
        return true
    end
    return false
end

-- ============================================================================
-- 事件定义（8个随机事件）
-- ============================================================================

E.EVENTS = {
    {
        id = "rooftop",
        title = "天台练习",
        desc = "天台上有人在练习，你可以...",
        minLayer = 4, maxLayer = 16,
        options = {
            {
                text = "\u{1F3B5} 加入合奏",
                hint = "获得1个随机入门技艺",
                params = { skillTier = "beginner" },
                execute = function(resultPanel, opt)
                    local tier = opt.params.skillTier
                    local skill
                    if tier == "beginner" then
                        skill = LootUtils.RollBeginnerSkill()
                    else
                        skill = LootUtils.PickSkillByTier(tier)
                    end
                    if skill then
                        local ok, _ = GameRun.AddSkill(skill.id)
                        if ok then
                            EventScreen._ShowResult(resultPanel, "习得: " .. skill.name, skill.description, COLORS.textPrimary, { icon = skill.icon, tier = skill.tier })
                        else
                            EventScreen._ShowResult(resultPanel, "练习了一会儿", "但没有新的收获", COLORS.textSecondary)
                        end
                    else
                        EventScreen._ShowResult(resultPanel, "入门技艺已全部掌握!", "", COLORS.gold)
                    end
                    AudioManager.PlaySFX(SFX.SKILL_ACQUIRE, 0.65)
                end,
            },
            {
                text = "\u{1F442} 旁听学习",
                hint = "回复 36 节奏感(HP)",
                params = { healHp = 36 },
                execute = function(resultPanel, opt)
                    local heal = opt.params.healHp
                    local healed = GameRun.ChangeHp(heal)
                    EventScreen._ShowResult(resultPanel, "静心聆听...", "回复了 " .. healed .. " 节奏感(HP)", COLORS.healGreen)
                    AudioManager.PlaySFX(SFX.HEAL, 0.6)
                end,
            },
        },
    },
    {
        id = "sheet_music",
        title = "乐谱残页",
        desc = "走廊角落捡到一张残缺的乐谱...",
        minLayer = 6, maxLayer = 16,
        options = {
            {
                text = "\u{1F3B6} 尝试演奏",
                hint = "70%获得进阶技艺 / 50%受到24伤害",
                params = { successChance = 0.7, skillTier = "advanced", failDamage = 24 },
                execute = function(resultPanel, opt)
                    local p = opt.params
                    if SeedManager.Random("event") < p.successChance then
                        local skill = LootUtils.PickSkillByTier(p.skillTier)
                        if skill then
                            GameRun.AddSkill(skill.id)
                            EventScreen._ShowResult(resultPanel, "演奏成功! 习得: " .. skill.name, skill.description, COLORS.accent, { icon = skill.icon, tier = skill.tier })
                        else
                            EventScreen._ShowResult(resultPanel, "演奏成功!", "但没有新的领悟", COLORS.textSecondary)
                        end
                        AudioManager.PlaySFX(SFX.SKILL_ACQUIRE, 0.65)
                    else
                        GameRun.ChangeHp(-p.failDamage)
                        if CheckNonBattleDeath(resultPanel) then return end
                        EventScreen._ShowResult(resultPanel, "乐谱太难了...", "受到 " .. p.failDamage .. " 点伤害", COLORS.danger)
                        AudioManager.PlaySFX(SFX.DAMAGE_TAKEN, 0.6)
                    end
                end,
            },
            {
                text = "\u{1F4B0} 收藏起来",
                hint = "获得 50 金币",
                params = { goldGain = 50 },
                execute = function(resultPanel, opt)
                    local gold = opt.params.goldGain
                    GameRun.ChangeGold(gold)
                    EventScreen._ShowResult(resultPanel, "卖给了收藏家", "获得 " .. gold .. " 金币", COLORS.gold)
                    AudioManager.PlaySFX(SFX.UI_CLICK, 0.5)
                end,
            },
        },
    },
    {
        id = "club_recruit",
        title = "社团招新",
        desc = "轻音部正在招新，加入需要缴纳团费...",
        minLayer = 5, maxLayer = 13,
        options = {
            {
                text = "\u{1F3A4} 参加试演",
                hint = "缴纳 40 金币团费，获得1个随机普通~调校乐器",
                goldCost = 40,
                params = { commonChance = 0.3 },
                execute = function(resultPanel, opt)
                    local cost = opt.goldCost or 40
                    local p = opt.params
                    GameRun.ChangeGold(-cost)
                    -- 30%普通 / 70%调校
                    local tier = SeedManager.Random("event") < p.commonChance and "common" or "tuned"
                    local inst = LootUtils.PickInstrumentByTier(tier)
                    if not inst then
                        inst = LootUtils.PickInstrumentByTier(tier == "common" and "tuned" or "common")
                    end
                    if inst then
                        GameRun.AddRelic(inst.id)
                        EventScreen._ShowResult(resultPanel, "社团赠礼! 获得: " .. inst.name, inst.description, COLORS.gold, { icon = inst.icon, tier = inst.tier })
                    else
                        EventScreen._ShowResult(resultPanel, "已有所有相关乐器", "无新收获", COLORS.textSecondary)
                    end
                    AudioManager.PlaySFX(SFX.INSTRUMENT_EQUIP, 0.65)
                end,
            },
            {
                text = "\u{1F6B6} 路过不理",
                hint = "无事发生",
                execute = function(resultPanel)
                    EventScreen._ShowResult(resultPanel, "继续前行", "", COLORS.textSecondary)
                    AudioManager.PlaySFX(SFX.UI_CLICK, 0.4)
                end,
            },
        },
    },
    {
        id = "vending_machine",
        title = "自动贩卖机",
        desc = "校园里的自动贩卖机，投币试试？",
        minLayer = 4, maxLayer = 16,
        options = {
            {
                text = "\u{1FA99} 投入 36 金币",
                hint = "随机: 回复节奏感(HP) / 获得技艺 / 什么都没有",
                goldCost = 36,
                params = { healHp = 48, skillTier = "beginner", outcomes = 3 },
                execute = function(resultPanel, opt)
                    local cost = opt.goldCost or 36
                    local p = opt.params
                    GameRun.ChangeGold(-cost)
                    local roll = SeedManager.Random("event", 1, p.outcomes)
                    if roll == 1 then
                        GameRun.ChangeHp(p.healHp)
                        EventScreen._ShowResult(resultPanel, "掉出了饮料!", "回复 " .. p.healHp .. " 节奏感(HP)", COLORS.healGreen)
                        AudioManager.PlaySFX(SFX.HEAL, 0.51)
                    elseif roll == 2 then
                        local skill
                        if p.skillTier == "beginner" then
                            skill = LootUtils.RollBeginnerSkill()
                        else
                            skill = LootUtils.PickSkillByTier(p.skillTier)
                        end
                        if skill then
                            GameRun.AddSkill(skill.id)
                            EventScreen._ShowResult(resultPanel, "掉出了乐谱! 习得: " .. skill.name, skill.description, COLORS.accent, { icon = skill.icon, tier = skill.tier })
                        else
                            EventScreen._ShowResult(resultPanel, "掉出了过期饮料...", "什么也没发生", COLORS.textSecondary)
                        end
                        AudioManager.PlaySFX(SFX.SKILL_ACQUIRE, 0.55)
                    else
                        EventScreen._ShowResult(resultPanel, "机器卡住了...", "什么也没掉出来", COLORS.textSecondary)
                        AudioManager.PlaySFX(SFX.MISS, 0.6)
                    end
                end,
            },
            {
                text = "\u{1F6B6} 路过不理",
                hint = "无事发生",
                execute = function(resultPanel)
                    EventScreen._ShowResult(resultPanel, "继续前行", "", COLORS.textSecondary)
                    AudioManager.PlaySFX(SFX.UI_CLICK, 0.4)
                end,
            },
        },
    },
    {
        id = "practice_room_conflict",
        title = "练习室冲突",
        desc = "两个社团在争抢练习室，你站哪边？",
        minLayer = 7, maxLayer = 16,
        options = {
            {
                text = "\u{1F3B8} 帮轻音部",
                hint = "获得1个随机技艺，但受到28伤害",
                params = { damage = 28 },
                execute = function(resultPanel, opt)
                    local dmg = opt.params.damage
                    local p = getParams()
                    local layer = (p and p.mapLayer) or 5
                    local skill = LootUtils.RollSkills(layer, 1)[1]
                    GameRun.ChangeHp(-dmg)
                    if CheckNonBattleDeath(resultPanel) then return end
                    if skill then
                        GameRun.AddSkill(skill.id)
                        EventScreen._ShowResult(resultPanel, "习得: " .. skill.name, skill.description .. "\n受到 " .. dmg .. " 点伤害", COLORS.accent, { icon = skill.icon, tier = skill.tier })
                    else
                        EventScreen._ShowResult(resultPanel, "帮忙打赢了", "受到 " .. dmg .. " 伤害，但没有新收获", COLORS.textSecondary)
                    end
                    AudioManager.PlaySFX(SFX.DAMAGE_TAKEN, 0.4)
                end,
            },
            {
                text = "\u{1F3BB} 帮管弦部",
                hint = "回复 24 节奏感(HP) + 30 金币",
                params = { healHp = 24, goldGain = 30 },
                execute = function(resultPanel, opt)
                    local p = opt.params
                    GameRun.ChangeHp(p.healHp)
                    GameRun.ChangeGold(p.goldGain)
                    EventScreen._ShowResult(resultPanel, "管弦部感谢你!", "回复 " .. p.healHp .. " 节奏感(HP) + 获得 " .. p.goldGain .. " 金币", COLORS.healGreen)
                    AudioManager.PlaySFX(SFX.HEAL, 0.43)
                end,
            },
            {
                text = "\u{1F91D} 调解矛盾",
                hint = "花费 50 金币，获得调校以上品级乐器",
                goldCost = 50,
                execute = function(resultPanel, opt)
                    local cost = opt.goldCost or 50
                    GameRun.ChangeGold(-cost)
                    -- 按当前层数的乐器品质权重，排除普通，按比例抽取调校以上乐器
                    local p = getParams()
                    local layer = (p and p.mapLayer) or 5
                    local q = MapData.GetInstrumentQuality(layer)
                    -- 收集调校以上品级及其权重
                    local tiers = {}
                    if q.tuned and q.tuned > 0 then table.insert(tiers, { tier = "tuned", w = q.tuned }) end
                    if q.custom and q.custom > 0 then table.insert(tiers, { tier = "custom", w = q.custom }) end
                    if q.legendary and q.legendary > 0 then table.insert(tiers, { tier = "legendary", w = q.legendary }) end
                    -- 如果当前层没有调校以上权重（早期层），默认给调校
                    if #tiers == 0 then
                        table.insert(tiers, { tier = "tuned", w = 1 })
                    end
                    -- 加权随机
                    local totalW = 0
                    for _, t in ipairs(tiers) do totalW = totalW + t.w end
                    local roll = SeedManager.Random("event") * totalW
                    local acc = 0
                    local chosenTier = tiers[1].tier
                    for _, t in ipairs(tiers) do
                        acc = acc + t.w
                        if roll < acc then chosenTier = t.tier; break end
                    end
                    local inst = LootUtils.PickInstrumentByTier(chosenTier)
                    if not inst then
                        -- 尝试其他品级
                        for _, t in ipairs(tiers) do
                            if t.tier ~= chosenTier then
                                inst = LootUtils.PickInstrumentByTier(t.tier)
                                if inst then break end
                            end
                        end
                    end
                    if inst then
                        GameRun.AddRelic(inst.id)
                        EventScreen._ShowResult(resultPanel, "调解成功! 获得: " .. inst.name, inst.description .. "\n花费 " .. cost .. " 金币", COLORS.gold, { icon = inst.icon, tier = inst.tier })
                    else
                        EventScreen._ShowResult(resultPanel, "调解成功", "花费 " .. cost .. " 金币，但已拥有所有相关乐器", COLORS.textSecondary)
                    end
                    AudioManager.PlaySFX(SFX.INSTRUMENT_EQUIP, 0.65)
                end,
            },
        },
    },
    {
        id = "transfer_student",
        title = "神秘转学生",
        desc = "一个神秘的转学生主动跟你搭话...",
        minLayer = 8, maxLayer = 15,
        options = {
            {
                text = "\u{1F3B5} 切磋一曲",
                hint = "进入特殊战斗(弱化精英)，胜利获得调校乐器",
                execute = function(resultPanel)
                    -- 进入真实战斗（弱化版精英）
                    local evtBgm, evtBeatMap, evtOffset = AudioManager.GetBattleBGM("elite")
                    local p = getParams()
                    ScreenManager.Switch("battle_v2", {
                        enemyId = "transfer_student",
                        fromMap = true,
                        mapNodeId = p and p.mapNodeId or nil,
                        mapLayer = p and p.mapLayer or 1,
                        nodeType = "event_battle",
                        devMode = GameRun.Get("devMode") or false,
                        bgmPath = evtBgm,
                        beatMapPath = evtBeatMap,
                        audioOffset = evtOffset,
                    })
                end,
            },
            {
                text = "\u{1F4AC} 友好交谈",
                hint = "获得 30 金币 + 36 节奏感(HP)",
                params = { goldGain = 30, healHp = 36 },
                execute = function(resultPanel, opt)
                    local p = opt.params
                    GameRun.ChangeGold(p.goldGain)
                    GameRun.ChangeHp(p.healHp)
                    EventScreen._ShowResult(resultPanel, "聊得很愉快!", "获得 " .. p.goldGain .. " 金币 + 回复 " .. p.healHp .. " 节奏感(HP)", COLORS.healGreen)
                    AudioManager.PlaySFX(SFX.HEAL, 0.43)
                end,
            },
        },
    },
    {
        id = "old_music_shop",
        title = "旧琴行",
        desc = "后门小巷里有家快倒闭的琴行...",
        minLayer = 6, maxLayer = 16,
        options = {
            {
                text = "\u{1FA99} 花 40 金币淘宝",
                hint = "获得随机乐器(50%普通/40%调校/10%定制)",
                goldCost = 40,
                params = { commonChance = 0.5, tunedChance = 0.4, customChance = 0.1, refundGold = 20 },
                execute = function(resultPanel, opt)
                    local cost = opt.goldCost or 40
                    local p = opt.params
                    GameRun.ChangeGold(-cost)
                    -- 50%普通 / 40%调校 / 10%定制
                    local roll = SeedManager.Random("event")
                    local tier
                    if roll < p.commonChance then
                        tier = "common"
                    elseif roll < p.commonChance + p.tunedChance then
                        tier = "tuned"
                    else
                        tier = "custom"
                    end
                    local inst = LootUtils.PickInstrumentByTier(tier)
                    if not inst then
                        -- 该品级全拥有，尝试其他品级
                        for _, fallback in ipairs({"tuned", "common", "custom"}) do
                            if fallback ~= tier then
                                inst = LootUtils.PickInstrumentByTier(fallback)
                                if inst then break end
                            end
                        end
                    end
                    if inst then
                        GameRun.AddRelic(inst.id)
                        EventScreen._ShowResult(resultPanel, "淘到宝了! 获得: " .. inst.name, inst.description, COLORS.gold, { icon = inst.icon, tier = inst.tier })
                    else
                        GameRun.ChangeGold(p.refundGold)
                        EventScreen._ShowResult(resultPanel, "没有合适的...", "退回 " .. p.refundGold .. " 金币", COLORS.textSecondary)
                    end
                    AudioManager.PlaySFX(SFX.INSTRUMENT_EQUIP, 0.65)
                end,
            },
            {
                text = "\u{1F4AA} 帮忙搬货",
                hint = "减少 31 节奏感(HP)，获得 50 金币",
                params = { damage = 31, goldGain = 50 },
                execute = function(resultPanel, opt)
                    local p = opt.params
                    GameRun.ChangeHp(-p.damage)
                    if CheckNonBattleDeath(resultPanel) then return end
                    GameRun.ChangeGold(p.goldGain)
                    EventScreen._ShowResult(resultPanel, "搬完货了!", "受到 " .. p.damage .. " 点伤害，获得 " .. p.goldGain .. " 金币", COLORS.gold)
                    AudioManager.PlaySFX(SFX.UI_CLICK, 0.6)
                end,
            },
        },
    },
    {
        id = "senior_advice",
        title = "学长的忠告",
        desc = "去年的亚军学长拦住你，说可以告诉你决赛对手的情报...",
        minLayer = 9, maxLayer = 16,
        options = {
            {
                text = "\u{1F50D} 查看Boss情报",
                hint = "花费 20 金币查看决赛BOSS信息",
                goldCost = 20,
                execute = function(resultPanel, opt)
                    local cost = opt.goldCost or 20
                    GameRun.ChangeGold(-cost)

                    -- 获取Boss数据
                    local bossPool = MapData.BossEnemyPool
                    local bossId = bossPool and bossPool[1] or "school_champion"
                    local bossData = EnemyData.Get(bossId)

                    if not bossData then
                        EventScreen._ShowResult(resultPanel, "学长摇了摇头", "情报不太确定...", COLORS.textSecondary)
                        return
                    end

                    resultPanel:ClearChildren()

                    -- 标题
                    resultPanel:AddChild(UI.Label {
                        text = "\u{1F3AF} Boss 情报: " .. bossData.name, fontFamily = "display",
                        fontSize = 18, fontColor = COLORS.gold, fontWeight = "bold",
                        textAlign = "center",
                    })

                    -- 信息卡片
                    local infoCard = UI.Panel {
                        width = "85%",
                        padding = 12,
                        marginTop = 8,
                        backgroundColor = { 0, 0, 0, 0 },
                        borderWidth = 1,
                        borderColor = COLORS.infoCardBorder,
                        borderRadius = 10,
                        gap = 6,
                        alignItems = "flex-start",
                        overflow = "hidden",
                        boxShadow = {
                            { x = 0, y = 0, blur = 16, spread = 0, color = COLORS.infoCardGlow },
                        },
                    }
                    -- DMPanel 纹理背景
                    infoCard:AddChild(DMPanel {
                        configKey = "event.bossInfo",
                        position = "absolute", left = 0, top = 0,
                        width = "100%", height = "100%",
                        pointerEvents = "none",
                    })

                    -- 基础属性
                    infoCard:AddChild(UI.Label {
                        text = "\u{2764} 节奏感(HP): " .. bossData.hp, fontFamily = "sans",
                        fontSize = 14, fontColor = COLORS.bossHpColor,
                    })
                    infoCard:AddChild(UI.Label {
                        text = "\u{26A1} 蓄力上限: " .. bossData.chargeCap, fontFamily = "sans",
                        fontSize = 14, fontColor = COLORS.bossChargeColor,
                    })

                    -- 攻击数据
                    infoCard:AddChild(UI.Panel { width = "100%", height = 1, backgroundColor = COLORS.separator, marginVertical = 4 })
                    infoCard:AddChild(UI.Label {
                        text = "\u{1F3B5} 奏(小攻击): " .. bossData.baseDamageSmall .. " + " .. bossData.bonusSmall .. "/蓄力层",
                        fontSize = 13, fontFamily = "sans", fontColor = COLORS.textPrimary,
                    })
                    if bossData.canAttackBig then
                        infoCard:AddChild(UI.Label {
                            text = "\u{1F3B6} 鸣(大攻击): " .. bossData.baseDamageBig .. " + " .. bossData.bonusBig .. "/蓄力层",
                            fontSize = 13, fontFamily = "sans", fontColor = COLORS.bossBigAtkColor,
                        })
                    end

                    -- 防御数据
                    infoCard:AddChild(UI.Label {
                        text = "\u{1F6E1} 静(防御): " .. bossData.defendBase .. " (连续: " .. bossData.defendConsecutive .. ")",
                        fontSize = 13, fontFamily = "sans", fontColor = COLORS.bossDefendColor,
                    })

                    -- 节拍失败率
                    local failPct = math.floor(bossData.rhythmFailChance * 100)
                    infoCard:AddChild(UI.Label {
                        text = "\u{1F3AF} 节拍失误率: " .. failPct .. "%",
                        fontSize = 13, fontFamily = "sans", fontColor = COLORS.textSecondary,
                    })

                    -- 技艺与乐器（从预生成的 Boss 装备中读取）
                    infoCard:AddChild(UI.Panel { width = "100%", height = 1, backgroundColor = COLORS.separator, marginVertical = 4 })
                    local bossLoadout = GameRun.GetBossLoadout()
                    if bossLoadout and #bossLoadout.skills > 0 then
                        local skillNames = {}
                        for _, s in ipairs(bossLoadout.skills) do
                            table.insert(skillNames, s.name)
                        end
                        infoCard:AddChild(UI.Label {
                            text = "\u{1F3BC} 技艺: " .. table.concat(skillNames, ", "),
                            fontSize = 13, fontFamily = "sans", fontColor = COLORS.accent,
                        })
                    else
                        infoCard:AddChild(UI.Label {
                            text = "\u{1F3BC} 技艺: 暂未探知",
                            fontSize = 13, fontFamily = "sans", fontColor = COLORS.bossUnknownText,
                        })
                    end

                    if bossLoadout and #bossLoadout.instruments > 0 then
                        local instNames = {}
                        for _, inst in ipairs(bossLoadout.instruments) do
                            table.insert(instNames, inst.name)
                        end
                        infoCard:AddChild(UI.Label {
                            text = "\u{1F3B8} 乐器: " .. table.concat(instNames, ", "),
                            fontSize = 13, fontFamily = "sans", fontColor = COLORS.gold,
                        })
                    else
                        infoCard:AddChild(UI.Label {
                            text = "\u{1F3B8} 乐器: 暂未探知",
                            fontSize = 13, fontFamily = "sans", fontColor = COLORS.bossUnknownText,
                        })
                    end

                    resultPanel:AddChild(infoCard)

                    -- "我看完了"确认按钮（手动触发返回，不自动倒计时）
                    resultPanel:AddChild(UI.Button {
                        text = "我看完了", fontFamily = "sans",
                        width = 160, height = 40, fontSize = 15,
                        variant = "primary",
                        borderRadius = 8, borderWidth = 0,
                        backgroundImage = "image/btn_rect_frame.png", backgroundFit = "fill",
                        imageTint = { 150, 150, 160, 200 },
                        marginTop = 10,
                        onClick = function()
                            AudioManager.PlaySFX(SFX.UI_CLICK, 0.5)
                            setReturnTimer(0.1)
                        end,
                    })

                    resultPanel:SetStyle({ opacity = 1 })
                    AudioManager.PlaySFX(SFX.UI_CLICK, 0.5)
                end,
            },
            {
                text = "\u{1F44B} 不用了，谢谢",
                hint = "无事发生",
                execute = function(resultPanel)
                    EventScreen._ShowResult(resultPanel, "学长摇摇头离开了", "也许下次还能遇到", COLORS.textSecondary)
                    AudioManager.PlaySFX(SFX.UI_CLICK, 0.4)
                end,
            },
        },
    },
}

return E
