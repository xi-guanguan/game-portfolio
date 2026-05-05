-- ============================================================================
-- SkillInstrumentEngine - 技艺/乐器效果引擎
-- 集中管理所有 32 技艺 + 26 乐器的触发逻辑
-- 所有效果通过钩子函数在战斗流程中调用
-- v3: 全面重平衡 + 新技艺乐器 + 移除超频自伤 + 共鸣全局加成
-- ============================================================================

local GameRun = require("core.GameRun")
local SeedManager = require("core.SeedManager")

local Engine = {}

-- 延迟获取 BattleLogic 以避免循环 require
---@type table|nil
local BattleLogic_ = nil
local function getBattleLogic()
    if not BattleLogic_ then
        BattleLogic_ = require("battle.BattleLogic")
    end
    return BattleLogic_
end

-- 行动类型常量 (内联定义, 与 BattleLogic.ACTION 保持一致)
local A = {
    CHARGE       = "charge",
    ATTACK_SMALL = "attackSmall",
    ATTACK_BIG   = "attackBig",
    DEFEND       = "defend",
}

-- ============================================================================
-- 辅助函数
-- ============================================================================

local function hasSkill(id) return GameRun.HasActiveSkill(id) end
local function skillStack(id) return GameRun.GetActiveSkillStack(id) end
local function hasRelic(id) return GameRun.HasRelic(id) end
local function getBT(k) return GameRun.GetBT(k) end
local function setBT(k, v) GameRun.SetBT(k, v) end

--- 从数据定义中读取 params 值（自动应用 DataOverride 覆盖）
--- 技艺使用 SkillData，乐器使用 InstrumentData
---@param kind "skill"|"relic" 技艺或乐器
---@param id string 技艺/乐器 ID
---@param paramName string params 中的键名
---@return number|nil 参数值（覆盖优先），若不存在返回 nil
local function getParam(kind, id, paramName)
    local data
    if kind == "skill" then
        local SkillData = require("data.SkillData")
        data = SkillData.Get(id)
    else
        local InstrumentData = require("data.InstrumentData")
        data = InstrumentData.Get(id)
    end
    if data and data.params and data.params[paramName] then
        local p = data.params[paramName]
        -- params 条目可能是 { label, value, ... } 结构，或被覆盖为纯数值
        if type(p) == "table" then return p.value end
        return p
    end
    return nil
end
local function skillParam(id, name) return getParam("skill", id, name) end
local function relicParam(id, name) return getParam("relic", id, name) end

--- 共鸣全局加成: 蓄力≥2时所有效果+15%
---@param value number 原始数值
---@return number 加成后数值
local function applyResonance(value)
    if hasSkill("resonance") then
        local charge = GameRun.Get("charge") or 0
        local req = skillParam("resonance", "chargeReq") or 2
        if charge >= req then
            local pct = skillParam("resonance", "bonusPct") or 0.15
            return math.floor(value * (1 + pct))
        end
    end
    return value
end

-- ============================================================================
-- 辅助函数共享表（供子模块注入使用）
-- ============================================================================
local helpers_ = {
    hasSkill    = hasSkill,
    skillStack  = skillStack,
    hasRelic    = hasRelic,
    skillParam  = skillParam,
    relicParam  = relicParam,
    getBT       = getBT,
    setBT       = setBT,
    getParam    = getParam,
    applyResonance = applyResonance,
}

-- ============================================================================
-- 子模块加载（注入辅助函数，代理挂载到 Engine 表）
-- ============================================================================
local RhythmModifiers = require("battle.RhythmModifiers")
RhythmModifiers.init(helpers_)

Engine.GetBPMMultiplier       = RhythmModifiers.GetBPMMultiplier
Engine.GetHitWindowMultiplier = RhythmModifiers.GetHitWindowMultiplier
Engine.GetPerfectWindowRatio  = RhythmModifiers.GetPerfectWindowRatio
Engine.ShouldShowPerfectEffects = RhythmModifiers.ShouldShowPerfectEffects
Engine.GetV2Windows           = RhythmModifiers.GetV2Windows

local DamageDefenseCalc = require("battle.DamageDefenseCalc")
DamageDefenseCalc.init(helpers_)

Engine.ModifyPlayerDamage  = DamageDefenseCalc.ModifyPlayerDamage
Engine.ModifyPlayerDefend  = DamageDefenseCalc.ModifyPlayerDefend

-- ============================================================================
-- 战斗开始钩子
-- ============================================================================

--- 战斗开始时调用 (初始化追踪变量 + 触发开局效果)
---@param battle table 战斗状态
---@return table effects { preludeCharge, warspiritMaxHpGain, ... }
function Engine.OnBattleStart(battle)
    -- 注意：ResetBattleTracking + DrawActiveSkills 已在 BattleScreenV2 的 BuildUITree 之前提前执行，
    -- 确保 UI 构建时 GetActiveSkills() 能拿到正确的激活列表。此处不再重复。
    local effects = {}

    -- 前奏: 开局蓄力（可叠加，每层+1蓄力）
    if hasSkill("prelude") then
        local stacks = skillStack("prelude")
        local chargePerStack = skillParam("prelude", "charge") or 1
        effects.preludeCharge = chargePerStack * stacks
    end

    -- 战意: 每场新战斗节奏感(HP)上限+
    if hasSkill("warspirit") then
        local gain = skillParam("warspirit", "maxHpGain") or 7
        GameRun.ChangeMaxHp(gain)
        effects.warspiritMaxHpGain = gain
    end

    -- 定制架子鼓: 现在通过基本功系统(fundamentals)永久生效，不需要加载

    return effects
end

-- ============================================================================
-- 回合开始钩子
-- ============================================================================

--- 每回合开始时调用
---@param battle table 战斗状态
---@return table effects
function Engine.OnRoundStart(battle)
    local effects = {}
    local round = getBT("roundCount") or 0
    -- 钢琴模式: 每小节算2回合(2拍=1回合), 加速叠加型技艺/乐器
    local isPiano = battle and battle.isPianoMode
    local roundInc = isPiano and 2 or 1
    round = round + roundInc
    setBT("roundCount", round)

    -- 记录回合开始时的HP (定制电吉他: 任何HP降低都触发电音标记)
    setBT("roundStartHp", GameRun.Get("playerHp"))

    -- 渐强: 每N回合累加+1攻击 (钢琴模式下计数器+2)
    if hasSkill("crescendo") then
        local roundsReq = skillParam("crescendo", "roundsRequired") or 3
        local counter = (getBT("crescendoRoundCounter") or 0) + roundInc
        if counter >= roundsReq then
            local bonus = getBT("crescendoBonus") or 0
            local perRound = skillParam("crescendo", "dmgPerRound") or 1
            setBT("crescendoBonus", bonus + perRound)
            counter = 0
        end
        setBT("crescendoRoundCounter", counter)
    end

    -- 三角铁: 每N回合生成清音标记 (v2.1: 3→2回合)
    if hasRelic("triangle") then
        local interval = relicParam("triangle", "interval") or 2
        local timer = (getBT("cleanNoteTimer") or 0) + roundInc
        setBT("cleanNoteTimer", timer)
        if timer >= interval then
            setBT("cleanNoteMark", true)
            setBT("cleanNoteTimer", 0)
        end
    end

    -- 练习鼓垫: 前N回合自动产生护盾
    -- 钢琴模式: 每小节=2子回合, autoShield 需要累积两回合的量
    effects.autoShieldSources = {}
    if hasRelic("practice_pad") then
        local rounds = relicParam("practice_pad", "rounds") or 3
        if round <= rounds then
            local bonus = relicParam("practice_pad", "shieldBonus") or 12
            -- 钢琴模式下护盾×2 (两个子回合的资源叠加)
            if isPiano then bonus = bonus * 2 end
            effects.autoShield = bonus
            table.insert(effects.autoShieldSources, "练习鼓垫")
        end
    end

    -- 即兴增益消耗 (上回合 PERFECT 产生的增益在本回合生效)
    -- heal 立即生效；defense → 自动护盾(回合开始)；damage 保留给结算阶段消耗
    local improvBuffs = getBT("improviseBuffs") or {}
    if #improvBuffs > 0 then
        effects.improviseBuffs = improvBuffs
        local remaining = {}
        for _, buff in ipairs(improvBuffs) do
            if buff == "heal" then
                local improvHeal = skillParam("improvise", "healBuff") or 9
                if GameRun.IsAlive() then
                    GameRun.ChangeHp(improvHeal)
                end
                effects.healAmount = (effects.healAmount or 0) + improvHeal
            elseif buff == "defense" then
                -- 自动护盾: 回合开始时直接获得护盾(无需使用静)
                local improvShield = skillParam("improvise", "defBuff") or 19
                -- 钢琴模式下护盾×2 (两个子回合的资源叠加)
                if isPiano then improvShield = improvShield * 2 end
                effects.autoShield = (effects.autoShield or 0) + improvShield
                table.insert(effects.autoShieldSources, "即兴")
            else
                -- damage 保留到结算阶段
                remaining[#remaining + 1] = buff
            end
        end
        setBT("improviseBuffs", remaining)
    end

    -- 手风琴: 和声层达标时自动触发回复+自动护盾 (回合开始)
    if hasRelic("accordion") then
        local layers = getBT("harmonyLayers") or 0
        local reqLayers = relicParam("accordion", "layersRequired") or 3
        if layers >= reqLayers then
            -- 自动回复
            local baseHeal = relicParam("accordion", "heal") or 28
            local heal = applyResonance(baseHeal)
            if GameRun.IsAlive() then
                GameRun.ChangeHp(heal)
            end
            effects.healAmount = (effects.healAmount or 0) + heal
            effects.accordionHeal = heal
            -- 自动护盾 (钢琴模式×2)
            local bonus = relicParam("accordion", "shieldBonus") or 14
            if isPiano then bonus = bonus * 2 end
            effects.autoShield = (effects.autoShield or 0) + bonus
            effects.accordionShield = bonus
            table.insert(effects.autoShieldSources, "手风琴")
            -- 重置和声层
            setBT("harmonyLayers", 0)
            print("[SIEngine] accordion: harmony triggered, heal=" .. heal .. " shield=" .. bonus)
        end
    end

    return effects
end

-- ============================================================================
-- 伤害/防御计算钩子 → 已提取到 battle.DamageDefenseCalc
-- Engine.ModifyPlayerDamage / ModifyPlayerDefend 通过代理挂载（见文件顶部）
-- ============================================================================

-- ============================================================================
-- 蓄力钩子
-- ============================================================================

--- 玩家蓄力时触发的效果
---@param battle table
---@return table effects { healAmount, bonusCharge, restTriggered, ... }
function Engine.OnPlayerCharge(battle)
    local effects = {}

    -- 余韵(原延音): 蓄力时回复N节奏感(HP) (v2.1: 改名sustain→afterglow)
    if hasSkill("afterglow") then
        local baseHeal = skillParam("afterglow", "heal") or 7
        local heal = applyResonance(baseHeal)
        if GameRun.IsAlive() then
            GameRun.ChangeHp(heal)
        end
        effects.healAmount = heal
    end

    -- 休止: 蓄力已满时选择音, 回复N节奏感(HP)+护盾M (v2.1 新增)
    if hasSkill("rest") then
        local charge = GameRun.Get("charge") or 0
        local cap = GameRun.GetChargeCap()
        print("[SIEngine] OnPlayerCharge: rest check charge=" .. charge .. " cap=" .. cap
            .. " harmonicaFlag=" .. tostring(getBT("harmonicaDoubleCharge")))
        if charge >= cap then
            -- 蓄力已满, 不会增加蓄力, 触发休止回复
            local baseHeal = skillParam("rest", "heal") or 19
            local heal = applyResonance(baseHeal)
            if GameRun.IsAlive() then
                GameRun.ChangeHp(heal)
            end
            effects.restHeal = heal
            -- 自动护盾: 直接给予护盾，无需使用静
            local baseShield = skillParam("rest", "shield") or 12
            effects.restAutoShield = applyResonance(baseShield)
            effects.restTriggered = true
            print("[SIEngine] rest TRIGGERED: heal=" .. heal .. " shield=" .. effects.restAutoShield)
        end
    end

    -- 口琴: 双蓄力
    if getBT("harmonicaDoubleCharge") then
        local bonusCharge = relicParam("harmonica", "bonusCharge") or 1
        effects.bonusCharge = bonusCharge
        setBT("harmonicaDoubleCharge", false)
        print("[SIEngine] harmonica doubleCharge applied, bonusCharge=" .. bonusCharge)
    end

    return effects
end

-- ============================================================================
-- 蓄力被打断钩子
-- ============================================================================

--- 玩家蓄力被打断时的效果
---@param battle table
---@return table effects { chargePreserved, angerGained }
function Engine.OnPlayerChargeBreak(battle)
    local effects = {}

    -- 坚定: 已改为攻击命中回复，不再保留蓄力

    -- 定制电吉他: 已改为受HP伤害后获得伤痕标记(见OnRoundEnd)，不再与蓄力打断关联

    return effects
end

-- ============================================================================
-- 攻击命中后钩子
-- ============================================================================

--- 玩家攻击命中后 (非被防御)
---@param actionType string
---@param enemyAction string
---@param battle table
---@param enemyHpAfter number|nil 敌方剩余HP (用于击杀判定)
---@return table effects
function Engine.OnPlayerAttackHit(actionType, enemyAction, battle, enemyHpAfter)
    local effects = {}

    -- 跳音: 0101交替 — 奏命中后 toggle staccatoReady
    if actionType == A.ATTACK_SMALL and hasSkill("staccato") then
        -- 本次是免费奏→下次付费(false), 本次付费奏→下次免费(true)
        local wasFree = getBT("staccatoFreeUsed")
        if wasFree then
            setBT("staccatoReady", false)  -- 刚免费用过，下次要付费
        else
            setBT("staccatoReady", true)   -- 刚付费用过，下次免费
        end
    else
        setBT("staccatoReady", false)
    end

    -- 轮指: 奏命中累计 (001循环: 触发次不计入下轮计数)
    if actionType == A.ATTACK_SMALL and hasSkill("tremolo") then
        if getBT("tremoloFired") then
            setBT("tremoloFired", false)
        else
            local count = (getBT("attackSmallHitCount") or 0) + 1
            setBT("attackSmallHitCount", count)
            local hitsReq = skillParam("tremolo", "hitsRequired") or 2
            if count >= hitsReq then
                setBT("tremoloReady", true)
                setBT("attackSmallHitCount", 0)
                effects.tremoloCharged = true
            end
        end
    end

    -- 拨片: 奏命中后标记 (v2.1 新增)
    if actionType == A.ATTACK_SMALL and hasRelic("guitar_pick") then
        setBT("guitarPickReady", true)
        effects.guitarPickReady = true
    end

    -- 木吉他: N%概率回复M节奏感(HP) (v2.1: 10%→12%)
    if hasRelic("acoustic_guitar") and GameRun.IsAlive() then
        local chance = relicParam("acoustic_guitar", "healChance") or 0.12
        if SeedManager.Random("battle") < chance then
            local heal = relicParam("acoustic_guitar", "healAmount") or 12
            GameRun.ChangeHp(heal)
            effects.guitarHeal = heal
        end
    end

    -- 效果器踏板: 鸣命中N%禁用敌方攻击(奏和鸣)
    if actionType == A.ATTACK_BIG and hasRelic("effects_pedal") then
        local chance = relicParam("effects_pedal", "disableChance") or 0.5
        if SeedManager.Random("battle") < chance then
            setBT("enemyAttackDisabled", true)
            effects.enemyAttackDisabled = true
        end
    end

    -- 军鼓: 攻击正在蓄力的敌方时,下回合+N (v3: 打断→命中蓄力)
    if enemyAction == A.CHARGE and hasRelic("snare_drum") then
        local bonus = relicParam("snare_drum", "bonusDmg") or 16
        setBT("snareDrumBonus", bonus)
        effects.snareDrumBonus = bonus
    end

    -- 绝响: 已移到 BattleResolver 中处理（需要实际HP扣减后判定）

    -- 坚定: 攻击未被完全格挡时回复N点节奏感(HP)
    if hasSkill("fermata") and GameRun.IsAlive() then
        local heal = skillParam("fermata", "heal") or 4
        GameRun.ChangeHp(heal)
        effects.fermataHeal = heal
    end

    return effects
end

--- 玩家攻击被防御
---@param actionType string
---@param battle table
function Engine.OnPlayerAttackBlocked(actionType, battle)
    -- 跳音: 被防御不触发
    setBT("staccatoReady", false)
end

-- ============================================================================
-- 防御成功钩子
-- ============================================================================

--- 玩家防御成功 (敌方攻击被护盾吸收)
---@param enemyAction string
---@param rawDmg number 敌方原始伤害
---@param battle table
---@return table effects { counterDmg, healAmount, stealCharge }
function Engine.OnPlayerDefendSuccess(enemyAction, rawDmg, battle)
    local effects = {}
    local counterDmg = 0

    -- 泛音: 防御成功回复N节奏感(HP) (v2.1: 3→4)
    if hasSkill("harmonics") and GameRun.IsAlive() then
        local baseHeal = skillParam("harmonics", "heal") or 9
        local heal = applyResonance(baseHeal)
        GameRun.ChangeHp(heal)
        effects.healAmount = (effects.healAmount or 0) + heal
    end

    -- 对位: 反弹N%原始伤害
    if hasSkill("counterpoint") then
        local pct = skillParam("counterpoint", "reflectPct") or 0.5
        counterDmg = counterDmg + math.floor(rawDmg * pct)
    end

    -- 定制话筒: 反弹N + 偷M蓄力
    if hasRelic("custom_mic") then
        local reflDmg = relicParam("custom_mic", "counterDmg") or 8
        counterDmg = counterDmg + reflDmg
        local steal = relicParam("custom_mic", "stealCharge") or 1
        effects.stealCharge = steal
    end

    if counterDmg > 0 then
        effects.counterDmg = counterDmg
    end

    -- 手风琴: 已改为 OnRoundStart 自动触发(回复+自动护盾)

    return effects
end

-- ============================================================================
-- 跟拍钩子
-- ============================================================================

--- 跟拍完成后调用
---@param success boolean 跟拍是否成功(hit >= required)
---@param hitCount number 命中数
---@param totalBeats number 总拍数
---@param perfectHits number PERFECT判定数
---@return table effects
function Engine.OnRhythmComplete(success, hitCount, totalBeats, perfectHits)
    local effects = {}

    -- 拍感: 3/3 PERFECT全中加成 (每回合重新判定，不跨回合延续)
    if hasSkill("groove") then
        if success and perfectHits >= totalBeats then
            setBT("grooveBonus", true)
            effects.grooveActive = true
        else
            setBT("grooveBonus", false)
        end
    end

    -- 翻盘(原反拍): 上回合有任何单拍miss + 本回合全部命中
    local anyMiss = (hitCount < totalBeats)
    if hasSkill("offbeat") then
        local lastAnyMiss = getBT("lastAnyMiss")
        if lastAnyMiss and not anyMiss then
            setBT("offbeatReady", true)
            effects.offbeatReady = true
        end
    end

    -- 节拍链: 全部命中时累加, 任何单拍miss则重置
    -- 每层两次独立50%: 先判定是否生效(50%), 再判定+攻/+防(50%)
    if hasSkill("beat_chain") then
        if not anyMiss then
            local stack = skillStack("beat_chain")
            local atkBonus = getBT("beatChainAtk") or 0
            local defBonus = getBT("beatChainDef") or 0
            for _ = 1, stack do
                if SeedManager.Random("battle") < 0.5 then   -- 第一次50%: 本层是否生效
                    if SeedManager.Random("battle") < 0.5 then
                        atkBonus = atkBonus + 1
                    else
                        defBonus = defBonus + 1
                    end
                end
            end
            setBT("beatChainAtk", atkBonus)
            setBT("beatChainDef", defBonus)
            effects.beatChainAtk = atkBonus
            effects.beatChainDef = defBonus
        else
            setBT("beatChainAtk", 0)
            setBT("beatChainDef", 0)
        end
    end

    -- 口琴: 3/3 PERFECT全中后蓄力翻倍 (每回合重新判定，不跨回合延续)
    if hasRelic("harmonica") then
        if success and perfectHits >= totalBeats then
            setBT("harmonicaDoubleCharge", true)
            effects.harmonicaDoubleCharge = true
        else
            setBT("harmonicaDoubleCharge", false)
        end
    end

    -- 定制架子鼓: COMBO(连续PERFECT)达到20 → 永久+1基本功攻击
    if hasRelic("custom_drums") then
        local combo = getBT("drumsPerfectCombo") or 0
        if success and perfectHits >= totalBeats then
            -- 全PERFECT: 累加本回合PERFECT数
            combo = combo + perfectHits
        else
            -- 有miss: COMBO重置
            combo = 0
        end
        local reqCombo = relicParam("custom_drums", "comboRequired") or 20
        if combo >= reqCombo then
            -- 触发成长: 永久+1基本功攻击值
            local growthAdd = relicParam("custom_drums", "bonusDmg") or 1
            GameRun.AddFundamentalAtk(growthAdd)
            combo = combo - reqCombo  -- 溢出部分保留
            effects.customDrumsFundamental = GameRun.GetFundamentalAtk()
            print("[SIEngine] custom_drums: COMBO " .. reqCombo .. "! +1 fundamental atk -> " .. GameRun.GetFundamentalAtk())
        else
            effects.drumsPerfectCombo = combo
        end
        setBT("drumsPerfectCombo", combo)
    end

    -- 即兴: PERFECT判定随机增益 (miss则下回合全部不触发)
    if hasSkill("improvise") and perfectHits and perfectHits > 0 then
        if not success then
            -- 跟拍失败(有miss) → 清空增益，下回合不触发
            setBT("improviseBuffs", {})
            effects.improviseMissed = true
        else
            local buffOptions = { "damage", "defense", "heal" }
            local buffs = {}
            for _ = 1, perfectHits do
                local pick = buffOptions[SeedManager.Random("battle", 1, #buffOptions)]
                table.insert(buffs, pick)
            end
            setBT("improviseBuffs", buffs)
            effects.improviseBuffs = buffs
        end
    end

    -- 节拍器: 每次PERFECT回复1HP
    if hasRelic("metronome") and perfectHits and perfectHits > 0 and GameRun.IsAlive() then
        local healPer = relicParam("metronome", "healPerPerfect") or 1
        local totalHeal = perfectHits * healPer
        GameRun.ChangeHp(totalHeal)
        effects.metronomeHeal = totalHeal
    end

    -- 记录跟拍结果
    setBT("lastRhythmResult", success)
    setBT("lastRhythmCombo", hitCount)
    setBT("lastAnyMiss", anyMiss)

    return effects
end

-- ============================================================================
-- 回合结算后钩子
-- ============================================================================

--- 回合结算完毕后调用 (更新追踪变量)
---@param playerAction string|nil 玩家行动
---@param enemyAction string 敌方行动
---@param playerTookDamage boolean 玩家是否受伤
---@param battle table
---@return table effects
function Engine.OnRoundEnd(playerAction, enemyAction, playerTookDamage, battle)
    local effects = {}

    -- 记录上一回合行动
    setBT("lastAction", playerAction)

    -- 变奏: 追踪最近3回合行动 (跟拍失败时清空历史, 重新计数)
    if hasSkill("variation") then
        if playerAction then
            local history = getBT("variationHistory") or {}
            table.insert(history, playerAction)
            if #history > 3 then
                table.remove(history, 1)
            end
            setBT("variationHistory", history)
        else
            setBT("variationHistory", {})
        end
    end

    -- 手风琴: 连续未受伤计数
    if hasRelic("accordion") then
        if playerTookDamage then
            setBT("consecutiveNoHit", 0)
            setBT("harmonyLayers", 0)
        else
            local noHit = (getBT("consecutiveNoHit") or 0) + 1
            setBT("consecutiveNoHit", noHit)
            local layers = (getBT("harmonyLayers") or 0) + 1
            local maxLayers = relicParam("accordion", "layersRequired") or 3
            setBT("harmonyLayers", math.min(maxLayers, layers))
            if layers >= maxLayers then
                effects.harmonyReady = true
            end
        end
    end

    -- 定制电吉他: 任何HP降低都+1层电音标记(可叠加, 每层+5)
    if hasRelic("custom_guitar") then
        local startHp = getBT("roundStartHp") or GameRun.Get("playerHp")
        local currentHp = GameRun.Get("playerHp")
        if currentHp < startHp then
            local stacks = (getBT("scarMark") or 0) + 1
            setBT("scarMark", stacks)
            effects.scarMarkGained = true
            effects.scarMarkStacks = stacks
            print("[SIEngine] custom_guitar: scar mark gained, stacks=" .. stacks .. " (HP " .. startHp .. " -> " .. currentHp .. ")")
        end
    end

    -- v2.1: 超频自伤已移除, 增幅(overdrive)现在是纯增益

    -- 敌方攻击禁用重置 (下回合重新判定)
    setBT("enemyAttackDisabled", false)

    return effects
end

-- ============================================================================
-- 战斗结束钩子
-- ============================================================================

--- 战斗胜利时调用
---@param battle table
---@return table effects { hpRecovery, goldBonus }
function Engine.OnBattleWin(battle)
    local effects = {}
    local totalHeal = 0

    -- 安可: N节奏感(HP)/层 (v2.1: 5→6)
    if hasSkill("encore") and GameRun.IsAlive() then
        local perStack = skillParam("encore", "healPerStack") or 14
        local heal = skillStack("encore") * perStack
        GameRun.ChangeHp(heal)
        totalHeal = totalHeal + heal
    end

    if totalHeal > 0 then
        effects.hpRecovery = totalHeal
    end

    -- 竖笛金币已统一至 RewardScreen 发放, 此处不再重复结算

    return effects
end

-- ============================================================================
-- 蓄力消耗修正钩子
-- ============================================================================

--- 检查本次攻击是否免蓄力消耗
---@param actionType string
---@return boolean freeAttack
function Engine.IsFreeAttack(actionType)
    -- 跳音: 0101交替模式 — 上回合奏命中且staccatoReady=true时免费
    if actionType == A.ATTACK_SMALL and hasSkill("staccato") then
        local lastAction = getBT("lastAction")
        local lastHit = getBT("lastAttackHit")
        if lastAction == A.ATTACK_SMALL and lastHit and getBT("staccatoReady") then
            setBT("staccatoFreeUsed", true)  -- 标记本次是免费的
            return true
        end
    end
    setBT("staccatoFreeUsed", false)  -- 非免费攻击

    -- 轮指超级奏
    if actionType == A.ATTACK_SMALL and getBT("tremoloReady") then
        return true
    end

    return false
end

--- 获取鸣的蓄力消耗 (传奇飞V修改)
---@return number chargeRequired
function Engine.GetAttackBigCost()
    if hasRelic("legendary_flying_v") then
        return relicParam("legendary_flying_v", "bigAttackCost") or 1
    end
    return 2
end

--- 获取鸣的蓄力加成系数 (传奇飞V修改)
---@return number bonusPerCharge
function Engine.GetAttackBigBonus()
    if hasRelic("legendary_flying_v") then
        return relicParam("legendary_flying_v", "bigAttackBonus") or 2
    end
    return getBattleLogic().PLAYER_DAMAGE.attackBig.bonus
end

-- ============================================================================
-- 断音器: 打断蓄力判定
-- ============================================================================

--- 检查本次攻击是否打断敌方蓄力（需要断音器乐器）
---@return boolean
function Engine.CheckChargeInterrupt()
    if hasRelic("mute_device") then
        return true
    end
    return false
end

-- ============================================================================
-- 破音: 无视防御判定
-- ============================================================================

--- 检查本次攻击是否无视防御
---@return boolean
function Engine.CheckDistortionPierce()
    if hasSkill("distortion") then
        local chance = skillParam("distortion", "pierceChance") or 0.25
        return SeedManager.Random("battle") < chance
    end
    return false
end

-- ============================================================================
-- 变奏: 检查效果倍率
-- ============================================================================

--- 检查变奏是否触发 (连续N种不同行动, 音/奏/鸣/静各算独立类型)
---@param currentAction string
---@return boolean active
---@return number multiplier
function Engine.CheckVariation(currentAction)
    if not hasSkill("variation") then return false, 1.0 end

    local history = getBT("variationHistory") or {}
    if #history < 2 then return false, 1.0 end

    -- 每个行动都是独立类型 (音/奏/鸣/静 = 4种)
    local actions = {}
    actions[history[#history]] = true
    actions[history[#history - 1]] = true
    actions[currentAction] = true

    local typeCount = 0
    for _ in pairs(actions) do typeCount = typeCount + 1 end

    local reqTypes = skillParam("variation", "requiredTypes") or 3
    if typeCount >= reqTypes then
        local mult = skillParam("variation", "multiplier") or 1.5
        return true, mult
    end
    return false, 1.0
end

--- 记录一个行动到变奏历史 (供钢琴双行动模式中间插入使用)
---@param action string
function Engine.RecordVariationAction(action)
    if not hasSkill("variation") or not action then return end
    local history = getBT("variationHistory") or {}
    table.insert(history, action)
    if #history > 3 then
        table.remove(history, 1)
    end
    setBT("variationHistory", history)
end

-- ============================================================================
-- 幽灵风格: 查询是否持有
-- ============================================================================

--- 检查玩家是否拥有幽灵风格技艺
---@return boolean
function Engine.HasGhostStyle()
    return hasSkill("ghost_style")
end

-- ============================================================================
-- 合成器键盘: 互蓄偷取
-- ============================================================================

--- 检查互蓄偷取
---@param playerAction string
---@param enemyAction string
---@return boolean stolen
function Engine.CheckSynthKeyboardSteal(playerAction, enemyAction)
    if not hasRelic("synth_keyboard") then return false end
    if playerAction == A.CHARGE and enemyAction == A.CHARGE then
        local chance = relicParam("synth_keyboard", "stealChance") or 0.44
        return SeedManager.Random("battle") < chance
    end
    return false
end

-- ============================================================================
-- 节拍器 / 判定窗口修正 → 已提取到 battle.RhythmModifiers
-- Engine.GetBPMMultiplier / GetHitWindowMultiplier / GetPerfectWindowRatio
-- / ShouldShowPerfectEffects / GetV2Windows 通过代理挂载（见文件顶部）
-- ============================================================================

-- ============================================================================
-- 电子鼓机: miss自动修正 (v2.1 新增)
-- ============================================================================

--- 检查miss是否被修正为hit (在RhythmEngine中调用)
---@return boolean shouldCorrect
function Engine.CheckElectronicDrumsCorrection()
    if hasRelic("electronic_drums") then
        local chance = relicParam("electronic_drums", "correctChance") or 0.5
        return SeedManager.Random("battle") < chance
    end
    return false
end

-- ============================================================================
-- 铃鼓: PERFECT揭示 (v2.1 数值: 15%→20%)
-- ============================================================================

--- 检查铃鼓是否触发揭示 (每次PERFECT命中独立判定)
---@return boolean shouldReveal
function Engine.CheckTambourineReveal()
    if hasRelic("tambourine") then
        local chance = relicParam("tambourine", "revealChance") or 0.20
        return SeedManager.Random("battle") < chance
    end
    return false
end

return Engine

