-- ============================================================================
-- SIPreviewCalculator - 只读伤害/防御预览引擎
-- 镜像 SIEngine 的修改逻辑，但只调用 getBT() 不调用 setBT()
-- 用于实时显示技能按钮下方的最终数值预览
-- v3: 全面重平衡数值 + 新技艺乐器注解 + 共鸣全局加成
-- ============================================================================

local GameRun = require("core.GameRun")
local BattleLogic = require("battle.BattleLogic")
local SIEngine = require("battle.SkillInstrumentEngine")
local SkillData = require("data.SkillData")
local InstrumentData = require("data.InstrumentData")

local Preview = {}

-- 行动类型常量
local A = {
    CHARGE       = "charge",
    ATTACK_SMALL = "attackSmall",
    ATTACK_BIG   = "attackBig",
    DEFEND       = "defend",
}

-- 只读辅助函数
local function hasSkill(id) return GameRun.HasActiveSkill(id) end
local function skillStack(id) return GameRun.GetActiveSkillStack(id) end
local function hasRelic(id) return GameRun.HasRelic(id) end
local function getBT(k) return GameRun.GetBT(k) end

--- 从数据定义中读取 params 值（自动应用 DataOverride 覆盖）
--- 镜像 SIEngine.getParam / skillParam / relicParam
---@param kind "skill"|"relic"
---@param id string
---@param paramName string
---@return number|nil
local function getParam(kind, id, paramName)
    local data
    if kind == "skill" then
        data = SkillData.Get(id)
    else
        data = InstrumentData.Get(id)
    end
    if data and data.params and data.params[paramName] then
        local p = data.params[paramName]
        if type(p) == "table" then return p.value end
        return p
    end
    return nil
end
local function skillParam(id, name) return getParam("skill", id, name) end
local function relicParam(id, name) return getParam("relic", id, name) end

--- 共鸣全局加成预览 (只读, 镜像 SIEngine.applyResonance)
---@param value number
---@return number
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
-- 预览玩家攻击伤害（不消耗 BT 标记）
-- ============================================================================

--- 预览玩家伤害
---@param actionType string "attackSmall" | "attackBig"
---@param battle_ table 当前战斗状态
---@return number finalDmg 最终伤害
---@return table annotations 效果注解列表 { {text, color}, ... }
---@return boolean isBuffed 是否有增益
---@return boolean isDebuffed 是否有减益
function Preview.PreviewPlayerDamage(actionType, battle_)
    local PD = BattleLogic.PLAYER_DAMAGE
    local charge = battle_.playerCharge or 0
    local annotations = {}
    local isBuffed = false
    local isDebuffed = false

    -- 基础伤害
    local bonus = PD[actionType].bonus
    if actionType == A.ATTACK_BIG then
        bonus = SIEngine.GetAttackBigBonus()
    end
    local dmg = BattleLogic.CalcDamage(PD[actionType].base, bonus, charge)
    table.insert(annotations, { text = "基础: " .. PD[actionType].base .. "+" .. bonus .. "x" .. charge, color = {200, 200, 200} })

    -- 强音: 仅奏+dmgPerStack/层
    if actionType == A.ATTACK_SMALL and hasSkill("forte") then
        local perStack = skillParam("forte", "dmgPerStack") or 3
        local val = skillStack("forte") * perStack
        dmg = dmg + val
        table.insert(annotations, { text = "强音 +" .. val, color = {255, 215, 0} })
        isBuffed = true
    end

    -- 重音: 鸣基础+dmgPerStack/层
    if actionType == A.ATTACK_BIG and hasSkill("accent") then
        local perStack = skillParam("accent", "dmgPerStack") or 3
        local val = skillStack("accent") * perStack
        dmg = dmg + val
        table.insert(annotations, { text = "重音 +" .. val, color = {255, 215, 0} })
        isBuffed = true
    end

    -- 拍感: 3/3后首攻+bonusDmg
    if getBT("grooveBonus") then
        local grooveBonus = skillParam("groove", "bonusDmg") or 7
        dmg = dmg + grooveBonus
        table.insert(annotations, { text = "拍感 +" .. grooveBonus, color = {255, 215, 0} })
        isBuffed = true
    end

    -- 回响: 奏/鸣命中蓄力中目标+bonusDmg (始终显示注解，避免泄露敌方意图)
    if (actionType == A.ATTACK_SMALL or actionType == A.ATTACK_BIG) and hasSkill("echo") then
        local echoBonus = skillParam("echo", "bonusDmg") or 5
        local enemyIntent = battle_.enemyIntent or ""
        local intentRevealed = not battle_.intentHidden_
        if intentRevealed and enemyIntent == A.CHARGE then
            -- 意图已揭示：确定会触发，加入伤害计算
            dmg = dmg + echoBonus
            table.insert(annotations, { text = "回响 +" .. echoBonus, color = {255, 215, 0} })
            isBuffed = true
        else
            -- 意图未知或非蓄力：始终显示条件提示，不加入伤害
            table.insert(annotations, { text = "回响 对蓄力+" .. echoBonus, color = {160, 160, 160} })
        end
    end

    -- 切分: 交替攻击+bonusDmg
    if hasSkill("syncopation") then
        local lastAct = getBT("lastAction")
        local isAlternate = (lastAct == A.ATTACK_SMALL and actionType == A.ATTACK_BIG) or
                            (lastAct == A.ATTACK_BIG and actionType == A.ATTACK_SMALL)
        if isAlternate then
            local syncoBonus = skillParam("syncopation", "bonusDmg") or 7
            dmg = dmg + syncoBonus
            table.insert(annotations, { text = "切分 +" .. syncoBonus, color = {255, 215, 0} })
            isBuffed = true
        end
    end

    -- 渐强: 累计回合加成
    if hasSkill("crescendo") then
        local val = getBT("crescendoBonus") or 0
        if val > 0 then
            dmg = dmg + val
            table.insert(annotations, { text = "渐强 +" .. val, color = {255, 215, 0} })
            isBuffed = true
        end
    end

    -- 翻盘(原反拍): 跟拍失败后翻盘+bonusDmg
    if getBT("offbeatReady") then
        local offbeatBonus = skillParam("offbeat", "bonusDmg") or 6
        dmg = dmg + offbeatBonus
        table.insert(annotations, { text = "翻盘 +" .. offbeatBonus, color = {255, 215, 0} })
        isBuffed = true
    end

    -- 节拍链: 连续跟拍成功累计攻击加成 (v2.2 改版)
    if hasSkill("beat_chain") then
        local atkBonus = getBT("beatChainAtk") or 0
        if atkBonus > 0 then
            dmg = dmg + atkBonus
            table.insert(annotations, { text = "节拍链 +" .. atkBonus, color = {255, 215, 0} })
            isBuffed = true
        end
    end

    -- 调律电贝斯: 蓄力>=chargeReq时+bonusDmg
    if hasRelic("tuned_bass") then
        local req = relicParam("tuned_bass", "chargeReq") or 2
        if charge >= req then
            local bassBonus = relicParam("tuned_bass", "bonusDmg") or 12
            dmg = dmg + bassBonus
            table.insert(annotations, { text = "电贝斯 +" .. bassBonus, color = {255, 215, 0} })
            isBuffed = true
        end
    end

    -- 拨片: 奏命中后下次奏+bonusDmg
    if actionType == A.ATTACK_SMALL and getBT("guitarPickReady") then
        local pickBonus = relicParam("guitar_pick", "bonusDmg") or 3
        dmg = dmg + pickBonus
        table.insert(annotations, { text = "拨片 +" .. pickBonus, color = {255, 215, 0} })
        isBuffed = true
    end

    -- 军鼓追击加成
    local snareBonus = getBT("snareDrumBonus") or 0
    if snareBonus > 0 then
        dmg = dmg + snareBonus
        table.insert(annotations, { text = "军鼓 +" .. snareBonus, color = {255, 215, 0} })
        isBuffed = true
    end

    -- 电音标记 (定制电吉他): HP降低+1层, 攻击时全部消耗, 每层+5
    local scarStacks = getBT("scarMark") or 0
    if scarStacks > 0 then
        local perStack = relicParam("custom_guitar", "scarDmg") or 12
        local scarBonus = perStack * scarStacks
        dmg = dmg + scarBonus
        table.insert(annotations, { text = "电音标记 +" .. scarBonus .. " (x" .. scarStacks .. ")", color = {255, 215, 0} })
        isBuffed = true
    end

    -- 定制架子鼓: 已改为基本功系统，通过 fundamentalAtk 统一结算

    -- 即兴增益: 攻击+dmgBuff
    local improvBuffs = getBT("improviseBuffs") or {}
    for _, buff in ipairs(improvBuffs) do
        if buff == "damage" then
            local improvDmg = skillParam("improvise", "dmgBuff") or 3
            dmg = dmg + improvDmg
            table.insert(annotations, { text = "即兴 +" .. improvDmg, color = {255, 215, 0} })
            isBuffed = true
        end
    end

    -- 和弦: 满蓄力鸣×multiplier
    if actionType == A.ATTACK_BIG and hasSkill("chord") then
        local cap = GameRun.GetChargeCap()
        if charge >= cap then
            local mult = skillParam("chord", "multiplier") or 0.3
            local val = math.floor(dmg * mult)
            dmg = dmg + val
            local displayMult = string.format("x%.1f", 1 + mult)
            table.insert(annotations, { text = "和弦 " .. displayMult, color = {255, 215, 0} })
            isBuffed = true
        end
    end

    -- 终章: 节奏感(HP)<=hpThreshold时×multiplier
    if hasSkill("finale") then
        local hp = GameRun.Get("playerHp") or 80
        local maxHp = GameRun.Get("maxPlayerHp") or 80
        local threshold = skillParam("finale", "hpThreshold") or 0.25
        if hp <= maxHp * threshold then
            local mult = skillParam("finale", "multiplier") or 0.5
            local val = math.floor(dmg * mult)
            dmg = dmg + val
            local displayMult = string.format("x%.1f", 1 + mult)
            table.insert(annotations, { text = "终章 " .. displayMult, color = {255, 80, 80} })
            isBuffed = true
        end
    end

    -- 轮指超级奏: 免蓄力×multiplier
    if actionType == A.ATTACK_SMALL and getBT("tremoloReady") then
        local mult = skillParam("tremolo", "multiplier") or 0.5
        local val = math.floor(dmg * mult)
        dmg = dmg + val
        local displayMult = string.format("x%.1f", 1 + mult)
        table.insert(annotations, { text = "轮指 " .. displayMult, color = {255, 215, 0} })
        isBuffed = true
    end

    -- 变奏: 连续3种不同行动×1.5
    local variationActive, variationMult = SIEngine.CheckVariation(actionType)
    if variationActive then
        local val = math.floor(dmg * (variationMult - 1))
        dmg = dmg + val
        table.insert(annotations, { text = "变奏 x1.5", color = {255, 215, 0} })
        isBuffed = true
    end

    -- 基本功攻击加成（独立乘区，录音房练习获得）
    local fundAtk = GameRun.GetFundamentalAtk()
    if fundAtk > 0 then
        dmg = dmg + fundAtk
        table.insert(annotations, { text = "基本功 +" .. fundAtk, color = {180, 220, 255} })
        isBuffed = true
    end

    -- 共鸣: 蓄力≥chargeReq时+bonusPct%
    if hasSkill("resonance") then
        local curCharge = GameRun.Get("charge") or 0
        local req = skillParam("resonance", "chargeReq") or 2
        if curCharge >= req then
            local pct = skillParam("resonance", "bonusPct") or 0.15
            local beforeResonance = dmg
            dmg = math.floor(dmg * (1 + pct))
            local resonanceVal = dmg - beforeResonance
            if resonanceVal > 0 then
                table.insert(annotations, { text = "共鸣 +" .. resonanceVal, color = {200, 150, 255} })
                isBuffed = true
            end
        end
    end

    -- 破音: pierceChance%无视防御 (概率性，标注为潜在)
    if hasSkill("distortion") then
        local chance = skillParam("distortion", "pierceChance") or 0.25
        local pctStr = math.floor(chance * 100) .. "%"
        table.insert(annotations, { text = "破音 " .. pctStr .. "穿透", color = {180, 180, 180} })
    end

    -- 坚定: 攻击命中回复heal节奏感(HP)
    if hasSkill("fermata") then
        local heal = skillParam("fermata", "heal") or 4
        table.insert(annotations, { text = "坚定 +" .. heal .. "节奏感(HP)", color = {80, 255, 80} })
    end

    return math.floor(dmg), annotations, isBuffed, isDebuffed
end

-- ============================================================================
-- 预览玩家防御
-- ============================================================================

--- 预览玩家防御护盾值
---@param battle_ table 当前战斗状态
---@return number finalBlock 最终护盾值
---@return table annotations 效果注解列表
---@return boolean isBuffed
---@return boolean isDebuffed
function Preview.PreviewPlayerDefend(battle_)
    local PDef = BattleLogic.PLAYER_DEFEND
    local consecDef = battle_.playerConsecDefend or 0
    local annotations = {}
    local isBuffed = false
    local isDebuffed = false

    local block = BattleLogic.CalcDefendBlock(PDef, consecDef)
    local isConsec = consecDef >= 1
    table.insert(annotations, { text = "基础: " .. block .. (isConsec and " (连续)" or ""), color = {200, 200, 200} })

    -- 弱音: +shieldPerStack/层
    if hasSkill("piano_touch") then
        local perStack = skillParam("piano_touch", "shieldPerStack") or 4
        local val = skillStack("piano_touch") * perStack
        block = block + val
        table.insert(annotations, { text = "弱音 +" .. val, color = {255, 215, 0} })
        isBuffed = true
    end

    -- 柔板: 连续静每隔一回合翻倍(第2、4、6...次)
    if hasSkill("adagio") and consecDef % 2 == 1 then
        local val = block
        block = block + val
        table.insert(annotations, { text = "柔板 x2", color = {255, 215, 0} })
        isBuffed = true
    end

    -- 蓄势: 满蓄力时静护盾+shieldBonus
    if hasSkill("buildup") then
        local charge = GameRun.Get("charge") or 0
        local cap = GameRun.GetChargeCap()
        if charge >= cap then
            local buildupBonus = skillParam("buildup", "shieldBonus") or 19
            block = block + buildupBonus
            table.insert(annotations, { text = "蓄势 +" .. buildupBonus, color = {255, 215, 0} })
            isBuffed = true
        end
    end

    -- 练习鼓垫: 已改为回合开始自动产生护盾 (不再在防御预览中显示)

    -- 总护盾惩罚 (破音-3 + 圆号-4) (v2.1: 合并惩罚)
    local penalty = GameRun.GetShieldPenalty()
    if penalty > 0 then
        block = math.max(0, block - penalty)
        table.insert(annotations, { text = "护盾惩罚 -" .. penalty, color = {255, 80, 80} })
        isDebuffed = true
    end

    -- 休止护盾: 已改为蓄力时自动护盾，不再在防御预览中显示

    -- 节拍链: 连续跟拍成功累计防御加成 (v2.2 新增)
    if hasSkill("beat_chain") then
        local defBonus = getBT("beatChainDef") or 0
        if defBonus > 0 then
            block = block + defBonus
            table.insert(annotations, { text = "节拍链 +" .. defBonus, color = {255, 215, 0} })
            isBuffed = true
        end
    end

    -- 手风琴: 和声layersRequired层释放时+shieldBonus
    if hasRelic("accordion") then
        local layers = getBT("harmonyLayers") or 0
        local reqLayers = relicParam("accordion", "layersRequired") or 3
        if layers >= reqLayers then
            local accordBonus = relicParam("accordion", "shieldBonus") or 14
            block = block + accordBonus
            table.insert(annotations, { text = "手风琴 +" .. accordBonus, color = {255, 215, 0} })
            isBuffed = true
        end
    end

    -- 变奏: ×1.5
    local variationActive, variationMult = SIEngine.CheckVariation(A.DEFEND)
    if variationActive then
        local val = math.floor(block * (variationMult - 1))
        block = block + val
        table.insert(annotations, { text = "变奏 x1.5", color = {255, 215, 0} })
        isBuffed = true
    end

    -- 基本功防御加成（独立乘区，录音房练习获得）
    local fundDef = GameRun.GetFundamentalDef()
    if fundDef > 0 then
        block = block + fundDef
        table.insert(annotations, { text = "基本功 +" .. fundDef, color = {180, 220, 255} })
        isBuffed = true
    end

    -- 共鸣: 蓄力≥chargeReq时+bonusPct%
    if hasSkill("resonance") then
        local curCharge = GameRun.Get("charge") or 0
        local req = skillParam("resonance", "chargeReq") or 2
        if curCharge >= req then
            local pct = skillParam("resonance", "bonusPct") or 0.15
            local beforeResonance = block
            block = math.floor(block * (1 + pct))
            local resonanceVal = block - beforeResonance
            if resonanceVal > 0 then
                table.insert(annotations, { text = "共鸣 +" .. resonanceVal, color = {200, 150, 255} })
                isBuffed = true
            end
        end
    end

    -- 即兴增益: 防御+defBuff
    local improvBuffs = getBT("improviseBuffs") or {}
    for _, buff in ipairs(improvBuffs) do
        if buff == "defense" then
            local improvDef = skillParam("improvise", "defBuff") or 19
            block = block + improvDef
            table.insert(annotations, { text = "即兴 +" .. improvDef, color = {255, 215, 0} })
            isBuffed = true
        end
    end

    -- 三角铁: 清音标记回复heal节奏感(HP)
    if hasRelic("triangle") and getBT("cleanNoteMark") then
        local heal = relicParam("triangle", "heal") or 7
        table.insert(annotations, { text = "三角铁 +" .. heal .. "节奏感(HP)", color = {80, 255, 80} })
    end

    -- 对位: 反弹reflectPct%原始伤害
    if hasSkill("counterpoint") then
        local pct = skillParam("counterpoint", "reflectPct") or 0.5
        local pctStr = math.floor(pct * 100) .. "%"
        table.insert(annotations, { text = "对位 反弹" .. pctStr, color = {255, 180, 100} })
    end

    -- 定制话筒: 反弹counterDmg + 偷stealCharge蓄力
    if hasRelic("custom_mic") then
        local reflDmg = relicParam("custom_mic", "counterDmg") or 8
        local steal = relicParam("custom_mic", "stealCharge") or 1
        table.insert(annotations, { text = "话筒 反弹" .. reflDmg .. "+偷" .. steal .. "蓄", color = {255, 180, 100} })
    end

    -- 泛音: 防御成功回复heal节奏感(HP)
    if hasSkill("harmonics") then
        local heal = skillParam("harmonics", "heal") or 9
        table.insert(annotations, { text = "泛音 +" .. heal .. "节奏感(HP)", color = {80, 255, 80} })
    end

    return math.floor(block), annotations, isBuffed, isDebuffed
end

-- ============================================================================
-- 预览蓄力效果
-- ============================================================================

--- 预览蓄力附加效果
---@param battle_ table 当前战斗状态
---@return table annotations 效果注解列表
function Preview.PreviewCharge(battle_)
    local annotations = {}
    local charge = battle_.playerCharge or 0
    local cap = GameRun.GetChargeCap()

    table.insert(annotations, { text = "蓄力→" .. math.min(charge + 1, cap) .. "/" .. cap .. "层", color = {200, 200, 200} })

    if charge >= cap then
        table.insert(annotations, { text = "已满!", color = {255, 80, 80} })

        -- 休止: 满蓄力时回复heal节奏感(HP)+shield护盾
        if hasSkill("rest") then
            local heal = skillParam("rest", "heal") or 19
            local shield = skillParam("rest", "shield") or 12
            table.insert(annotations, { text = "休止 +" .. heal .. "节奏感(HP) +" .. shield .. "自动护盾", color = {80, 255, 80} })
        end
    end

    -- 余韵(原延音): 蓄力时回复heal节奏感(HP)
    if hasSkill("afterglow") then
        local heal = skillParam("afterglow", "heal") or 7
        table.insert(annotations, { text = "余韵 +" .. heal .. "节奏感(HP)", color = {80, 255, 80} })
    end

    -- 口琴: 双蓄力
    if getBT("harmonicaDoubleCharge") then
        table.insert(annotations, { text = "口琴 双蓄力", color = {255, 215, 0} })
    end

    -- 坚定: 已改为攻击命中回复，蓄力预览中不再显示

    -- 定制电吉他: 电音标记效果已在攻击伤害预览中显示(见上方scarMark段)

    -- 合成器键盘: 互蓄偷取 (始终显示注解，避免泄露敌方意图)
    if hasRelic("synth_keyboard") then
        local enemyIntent = battle_.enemyIntent or ""
        local intentRevealed = not battle_.intentHidden_
        if intentRevealed and enemyIntent == A.CHARGE then
            -- 意图已揭示：确定会触发偷取判定
            table.insert(annotations, { text = "合成器 互蓄概率偷一蓄", color = {255, 215, 0} })
        else
            -- 意图未知或非蓄力：始终显示条件提示
            table.insert(annotations, { text = "合成器 互蓄概率偷一蓄", color = {160, 160, 160} })
        end
    end

    -- 共鸣: 蓄力≥chargeReq时提示
    if hasSkill("resonance") then
        local req = skillParam("resonance", "chargeReq") or 2
        local pct = skillParam("resonance", "bonusPct") or 0.15
        local pctStr = math.floor(pct * 100) .. "%"
        if charge >= req then
            table.insert(annotations, { text = "共鸣 已激活 全效果+" .. pctStr, color = {200, 150, 255} })
        elseif charge >= req - 1 then
            table.insert(annotations, { text = "共鸣 蓄力后激活(≥" .. req .. ")", color = {150, 120, 200} })
        end
    end

    return annotations
end

-- ============================================================================
-- 预览敌方最终伤害
-- ============================================================================

--- 预览敌方最终伤害（含玩家减伤效果）
---@param battle_ table 当前战斗状态
---@return number finalDmg 预计敌方伤害
---@return table annotations 效果注解
function Preview.PreviewEnemyDamage(battle_)
    local annotations = {}
    local eData = battle_.enemyData
    local eCharge = battle_.enemyCharge or 0
    local intent = battle_.enemyIntent or ""

    if intent == A.ATTACK_SMALL then
        local dmg = BattleLogic.CalcDamage(eData.baseDamageSmall, eData.bonusSmall, eCharge)
        table.insert(annotations, { text = "敌方奏: " .. dmg, color = {255, 100, 100} })
        return dmg, annotations
    elseif intent == A.ATTACK_BIG then
        local dmg = BattleLogic.CalcDamage(eData.baseDamageBig, eData.bonusBig, eCharge)
        table.insert(annotations, { text = "敌方鸣: " .. dmg, color = {255, 80, 80} })
        return dmg, annotations
    end

    return 0, annotations
end

return Preview

