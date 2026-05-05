-- ============================================================================
-- DamageDefenseCalc - 伤害/防御计算子模块
-- 从 SkillInstrumentEngine 提取，处理技艺/乐器对攻防数值的加成
-- 通过 init(helpers) 接收辅助函数注入，不直接 require 主模块
-- ============================================================================

local GameRun = require("core.GameRun")

local M = {}

-- 注入的辅助函数（由 SkillInstrumentEngine.init 设置）
local hasSkill, skillStack, hasRelic, getBT, setBT, skillParam, relicParam, applyResonance

-- 行动类型常量 (内联定义, 与 BattleLogic.ACTION 保持一致)
local A = {
    CHARGE       = "charge",
    ATTACK_SMALL = "attackSmall",
    ATTACK_BIG   = "attackBig",
    DEFEND       = "defend",
}

--- 初始化：接收主模块的辅助函数
---@param helpers table
function M.init(helpers)
    hasSkill       = helpers.hasSkill
    skillStack     = helpers.skillStack
    hasRelic       = helpers.hasRelic
    getBT          = helpers.getBT
    setBT          = helpers.setBT
    skillParam     = helpers.skillParam
    relicParam     = helpers.relicParam
    applyResonance = helpers.applyResonance
end

-- ============================================================================
-- 伤害计算钩子
-- ============================================================================

--- 计算玩家攻击伤害的加成
---@param baseDmg number 基础计算后的伤害
---@param actionType string "attackSmall" | "attackBig"
---@param charge number 当前蓄力
---@param enemyAction string 敌方行动
---@param battle table 战斗状态
---@return number finalDmg
---@return table modifiers 应用的修正 { {name, value}, ... }
function M.ModifyPlayerDamage(baseDmg, actionType, charge, enemyAction, battle)
    local dmg = baseDmg
    local mods = {}

    -- 强音: 仅奏+dmgPerStack/层
    if actionType == A.ATTACK_SMALL and hasSkill("forte") then
        local perStack = skillParam("forte", "dmgPerStack") or 3
        local bonus = skillStack("forte") * perStack
        dmg = dmg + bonus
        table.insert(mods, { name = "强音", value = bonus })
    end

    -- 重音: 鸣基础+N/层
    if actionType == A.ATTACK_BIG and hasSkill("accent") then
        local perStack = skillParam("accent", "dmgPerStack") or 3
        local bonus = skillStack("accent") * perStack
        dmg = dmg + bonus
        table.insert(mods, { name = "重音", value = bonus })
    end

    -- 拍感: 3/3后首攻+N
    if getBT("grooveBonus") then
        local bonus = skillParam("groove", "bonusDmg") or 7
        dmg = dmg + bonus
        setBT("grooveBonus", false)
        table.insert(mods, { name = "拍感", value = bonus })
    end

    -- 回响: 奏/鸣命中蓄力中目标+N
    if (actionType == A.ATTACK_SMALL or actionType == A.ATTACK_BIG) and hasSkill("echo") and enemyAction == A.CHARGE then
        local bonus = skillParam("echo", "bonusDmg") or 5
        dmg = dmg + bonus
        table.insert(mods, { name = "回响", value = bonus })
    end

    -- 切分: 交替攻击+N
    if hasSkill("syncopation") then
        local lastAct = getBT("lastAction")
        local isAlternate = (lastAct == A.ATTACK_SMALL and actionType == A.ATTACK_BIG) or
                            (lastAct == A.ATTACK_BIG and actionType == A.ATTACK_SMALL)
        if isAlternate then
            local bonus = skillParam("syncopation", "bonusDmg") or 7
            dmg = dmg + bonus
            table.insert(mods, { name = "切分", value = bonus })
        end
    end

    -- 渐强: 累计回合加成
    if hasSkill("crescendo") then
        local bonus = getBT("crescendoBonus") or 0
        if bonus > 0 then
            dmg = dmg + bonus
            table.insert(mods, { name = "渐强", value = bonus })
        end
    end

    -- 翻盘: 跟拍失败后翻盘+N
    if getBT("offbeatReady") then
        local bonus = skillParam("offbeat", "bonusDmg") or 6
        dmg = dmg + bonus
        setBT("offbeatReady", false)
        table.insert(mods, { name = "翻盘", value = bonus })
    end

    -- 节拍链: 连续跟拍成功累计攻击加成
    if hasSkill("beat_chain") then
        local atkBonus = getBT("beatChainAtk") or 0
        if atkBonus > 0 then
            dmg = dmg + atkBonus
            table.insert(mods, { name = "节拍链", value = atkBonus })
        end
    end

    -- 调律电贝斯: 蓄力>=N时+M
    if hasRelic("tuned_bass") then
        local req = relicParam("tuned_bass", "chargeReq") or 2
        if charge >= req then
            local bonus = relicParam("tuned_bass", "bonusDmg") or 12
            dmg = dmg + bonus
            table.insert(mods, { name = "调律电贝斯", value = bonus })
        end
    end

    -- 拨片: 奏命中后下次奏+N
    if actionType == A.ATTACK_SMALL and getBT("guitarPickReady") then
        local bonus = relicParam("guitar_pick", "bonusDmg") or 3
        dmg = dmg + bonus
        setBT("guitarPickReady", false)
        table.insert(mods, { name = "拨片", value = bonus })
    end

    -- 军鼓追击加成
    local snareBonus = getBT("snareDrumBonus") or 0
    if snareBonus > 0 then
        dmg = dmg + snareBonus
        setBT("snareDrumBonus", 0)
        table.insert(mods, { name = "军鼓", value = snareBonus })
    end

    -- 电音标记 (定制电吉他): HP降低+1层, 攻击时全部消耗, 每层+5
    local scarStacks = getBT("scarMark") or 0
    if scarStacks > 0 then
        local perStack = relicParam("custom_guitar", "scarDmg") or 12
        local bonus = perStack * scarStacks
        dmg = dmg + bonus
        setBT("scarMark", 0)
        table.insert(mods, { name = "电音标记", value = bonus })
    end

    -- 定制架子鼓: 已改为基本功系统，通过 fundamentalAtk 统一结算

    -- 即兴增益: 攻击+N
    local improvBuffs = getBT("improviseBuffs") or {}
    for _, buff in ipairs(improvBuffs) do
        if buff == "damage" then
            local improvDmg = skillParam("improvise", "dmgBuff") or 3
            dmg = dmg + improvDmg
            table.insert(mods, { name = "即兴", value = improvDmg })
        end
    end


    -- 和弦: 满蓄力鸣×N (v2.1: ×1.25→×1.3)
    if actionType == A.ATTACK_BIG and hasSkill("chord") then
        local cap = GameRun.GetChargeCap()
        if charge >= cap then
            local mult = skillParam("chord", "multiplier") or 0.3
            local bonus = math.floor(dmg * mult)
            dmg = dmg + bonus
            table.insert(mods, { name = "和弦", value = bonus })
        end
    end

    -- 终章: 节奏感(HP)<=N%时×M (v2.1: 恢复25%)
    if hasSkill("finale") then
        local hp = GameRun.Get("playerHp") or 80
        local maxHp = GameRun.Get("maxPlayerHp") or 80
        local threshold = skillParam("finale", "hpThreshold") or 0.25
        if hp <= maxHp * threshold then
            local mult = skillParam("finale", "multiplier") or 0.5
            local bonus = math.floor(dmg * mult)
            dmg = dmg + bonus
            table.insert(mods, { name = "终章", value = bonus })
        end
    end

    -- 轮指超级奏: 免蓄力×N (001循环: 触发次不计入下轮计数)
    if actionType == A.ATTACK_SMALL and getBT("tremoloReady") then
        local mult = skillParam("tremolo", "multiplier") or 0.5
        local bonus = math.floor(dmg * mult)
        dmg = dmg + bonus
        setBT("tremoloReady", false)
        setBT("tremoloFired", true)
        table.insert(mods, { name = "轮指", value = bonus })
    end

    -- 基本功攻击加成（独立乘区，录音房练习获得）
    local fundAtk = GameRun.GetFundamentalAtk()
    if fundAtk > 0 then
        dmg = dmg + fundAtk
        table.insert(mods, { name = "基本功", value = fundAtk })
    end

    -- 共鸣: 蓄力≥2时全局+15% (v2.1 新增, 最后应用)
    dmg = applyResonance(dmg)

    return math.floor(dmg), mods
end

-- ============================================================================
-- 防御计算钩子
-- ============================================================================

--- 计算玩家防御护盾的修正
---@param baseBlock number 基础护盾值
---@param consecutiveDefends number 连续防御回合数
---@param battle table 战斗状态
---@return number finalBlock
---@return table modifiers
function M.ModifyPlayerDefend(baseBlock, consecutiveDefends, battle)
    local block = baseBlock
    local mods = {}

    -- 弱音: +4/层 (v2.6: +2→+4)
    if hasSkill("piano_touch") then
        local perStack = skillParam("piano_touch", "shieldPerStack") or 4
        local bonus = skillStack("piano_touch") * perStack
        block = block + bonus
        table.insert(mods, { name = "弱音", value = bonus })
    end

    -- 柔板: 连续静每隔一回合翻倍(第2、4、6...次连续静触发)
    if hasSkill("adagio") and consecutiveDefends % 2 == 1 then
        local bonus = block
        block = block + bonus
        table.insert(mods, { name = "柔板", value = bonus })
    end

    -- 蓄势: 满蓄力时静护盾+N (v2.1 新增)
    if hasSkill("buildup") then
        local charge = GameRun.Get("charge") or 0
        local cap = GameRun.GetChargeCap()
        if charge >= cap then
            local bonus = skillParam("buildup", "shieldBonus") or 19
            block = block + bonus
            table.insert(mods, { name = "蓄势", value = bonus })
        end
    end

    -- 练习鼓垫: 已改为回合开始自动产生护盾 (见 OnRoundStart)

    -- 节拍链: 连续跟拍成功累计防御加成
    if hasSkill("beat_chain") then
        local defBonus = getBT("beatChainDef") or 0
        if defBonus > 0 then
            block = block + defBonus
            table.insert(mods, { name = "节拍链", value = defBonus })
        end
    end

    -- 破音+圆号 总护盾惩罚
    local penalty = GameRun.GetShieldPenalty()
    if penalty > 0 then
        block = math.max(0, block - penalty)
        table.insert(mods, { name = "护盾惩罚", value = -penalty })
    end

    -- 休止护盾: 已改为蓄力时自动护盾，不再在防御时附加

    -- 手风琴: 已改为 OnRoundStart 自动护盾，不再在防御时附加

    -- 三角铁: 清音标记消耗回复N节奏感(HP) (v2.1: 4→3)
    if hasRelic("triangle") and getBT("cleanNoteMark") then
        setBT("cleanNoteMark", false)
        local heal = relicParam("triangle", "heal") or 7
        if GameRun.IsAlive() then
            GameRun.ChangeHp(heal)
        end
        table.insert(mods, { name = "三角铁回复", value = heal })
    end

    -- 即兴防御: 已改为 OnRoundStart 自动护盾，不再在防御时附加

    -- 基本功防御加成（独立乘区，录音房练习获得）
    local fundDef = GameRun.GetFundamentalDef()
    if fundDef > 0 then
        block = block + fundDef
        table.insert(mods, { name = "基本功", value = fundDef })
    end

    -- 共鸣: 蓄力≥2时全局+15% (v2.1 新增, 最后应用)
    block = applyResonance(block)

    return math.floor(block), mods
end

return M
