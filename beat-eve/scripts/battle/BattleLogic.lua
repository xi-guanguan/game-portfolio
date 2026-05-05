-- ============================================================================
-- BattleLogic - 博弈结算逻辑 (v3)
-- 蓄力: 奏消耗1层, 鸣消耗2层(飞V:1层), 被攻击不打断(需断音器才打断,不倒扣)
-- 伤害: baseDamage + bonusPerCharge * 当前蓄力层数
-- v3: 通过 SkillInstrumentEngine 钩子驱动所有技艺/乐器效果
-- ============================================================================

local GameRun = require("core.GameRun")
local SIEngine = require("battle.SkillInstrumentEngine")
local EnemySIEngine = require("battle.EnemySIEngine")

local BattleLogic = {}

--- 动作类型常量
BattleLogic.ACTION = {
    CHARGE = "charge",
    ATTACK_SMALL = "attackSmall",
    ATTACK_BIG = "attackBig",
    DEFEND = "defend",
}

--- 动作显示信息
BattleLogic.ACTION_INFO = {
    charge      = { name = "音", icon = "", desc = "蓄力+1", color = {180, 130, 255, 255} },
    attackSmall = { name = "奏", icon = "", desc = "消耗1蓄力攻击", color = {255, 130, 130, 255} },
    attackBig   = { name = "鸣", icon = "", desc = "消耗2蓄力重击", color = {255, 80, 80, 255} },
    defend      = { name = "静", icon = "", desc = "防御(生成护盾)", color = {100, 160, 255, 255} },
}

--- 玩家固定伤害参数
BattleLogic.PLAYER_DAMAGE = {
    attackSmall = { base = 7,  bonus = 2 },  -- 奏: 7 + 2*蓄力
    attackBig   = { base = 18, bonus = 4 },  -- 鸣: 18 + 4*蓄力
}

--- 玩家蓄力上限 (动态, 通过 GameRun.GetChargeCap() 获取)
BattleLogic.PLAYER_CHARGE_CAP = 3  -- 默认值, 运行时使用 GameRun.GetChargeCap()

--- 玩家防御参数 (静 → 护盾)
BattleLogic.PLAYER_DEFEND = {
    base = 9,            -- 首次/非连续使用时的护盾值
    consecutive = 17,   -- 连续使用时的护盾值
}

--- 获取当前蓄力上限 (动态)
---@return number
function BattleLogic.GetChargeCap()
    return GameRun.GetChargeCap()
end

--- 计算防御护盾值
---@param defendParams table { base, consecutive } 防御参数
---@param consecutiveDefends number 连续使用静的次数 (0=本回合是第一次, 1+=连续)
---@return number blockAmount 本次护盾值
function BattleLogic.CalcDefendBlock(defendParams, consecutiveDefends)
    if consecutiveDefends >= 1 then
        return defendParams.consecutive
    end
    return defendParams.base
end

--- 计算伤害 (纯基础公式, 不含技艺/乐器加成)
---@param baseDamage number 基础伤害
---@param bonusPerCharge number 每层蓄力加成
---@param charge number 当前蓄力层数(消耗前)
---@return number damage
function BattleLogic.CalcDamage(baseDamage, bonusPerCharge, charge)
    return math.floor(baseDamage + bonusPerCharge * charge)
end

--- 生成敌方意图描述 (含具体数值)
---@param enemyData table
---@param enemyCharge number
---@param action string
---@param enemyConsecDef number|nil 敌方连续防御次数 (用于显示护盾值)
---@return string desc 如 "奏 - 消耗1蓄力, 9点伤害"
function BattleLogic.GetIntentDesc(enemyData, enemyCharge, action, enemyConsecDef)
    local A = BattleLogic.ACTION
    if action == A.CHARGE then
        return "蓄力+1"
    elseif action == A.ATTACK_SMALL then
        local dmg = enemyData.baseDamageSmall + enemyData.bonusSmall * enemyCharge
        return dmg .. "点伤害"
    elseif action == A.ATTACK_BIG then
        local dmg = enemyData.baseDamageBig + enemyData.bonusBig * enemyCharge
        return dmg .. "点伤害"
    elseif action == A.DEFEND then
        local defParams = {
            base = enemyData.defendBase or 9,
            consecutive = enemyData.defendConsecutive or 17,
        }
        local blockAmt = BattleLogic.CalcDefendBlock(defParams, enemyConsecDef or 0)
        return "护盾" .. blockAmt
    end
    return "?"
end

--- 结算一回合战斗
---@param playerAction string
---@param enemyAction string
---@param playerCharge number
---@param enemyCharge number
---@param enemyData table 敌人配置
---@param playerConsecDef number 玩家连续使用静的回合数 (0=上回合未用静)
---@param enemyConsecDef number 敌方连续使用静的回合数 (0=上回合未用静)
---@return table result
function BattleLogic.Resolve(playerAction, enemyAction, playerCharge, enemyCharge, enemyData, playerConsecDef, enemyConsecDef)
    local A = BattleLogic.ACTION
    local PD = BattleLogic.PLAYER_DAMAGE

    -- 防御参数 (敌方从 enemyData 读取，有默认值兜底)
    local playerDefParams = BattleLogic.PLAYER_DEFEND
    local enemyDefParams = {
        base = enemyData.defendBase or 9,
        consecutive = enemyData.defendConsecutive or 17,
    }

    local result = {
        playerDamage = 0,        -- 玩家受到的原始伤害（未经护盾吸收）
        enemyDamage = 0,
        playerChargeChange = 0,
        enemyChargeChange = 0,
        playerChargeConsume = 0,
        enemyChargeConsume = 0,
        playerChargeLoss = 0,
        enemyChargeLoss = 0,
        feedback = "",
        playerBlocked = false,
        enemyBlocked = false,
        counterHit = "",
        playerShield = 0,        -- 玩家本回合获得的护盾值
        enemyBlockAmount = 0,    -- 敌方防御的护盾/减免值
        enemyDamageBlocked = 0,
        enemyLeakDamage = 0,
        -- 效果引擎修正信息
        damageMods = {},
        defendMods = {},
        engineEffects = {},
        chargePreserved = false,
    }

    -- 获取动态蓄力上限和鸣的消耗
    local chargeCap = GameRun.GetChargeCap()
    local attackBigCost = SIEngine.GetAttackBigCost()
    local attackBigBonus = SIEngine.GetAttackBigBonus()

    -- 变奏检查
    local variationActive, variationMult = SIEngine.CheckVariation(playerAction)

    -- === 玩家行动 ===
    if playerAction == A.CHARGE then
        if (enemyAction == A.ATTACK_SMALL or enemyAction == A.ATTACK_BIG)
            and EnemySIEngine.HasInstrument("mute_device") then
            -- 敌方有断音器: 打断本次蓄力(不获得+1), 但不倒扣层数
            result.counterHit = "断音! 蓄力被打断!"
        else
            -- 正常蓄力(敌方无断音器, 或敌方未攻击)
            result.playerChargeChange = 1
            local chargeEffects = SIEngine.OnPlayerCharge({})
            if chargeEffects.bonusCharge then
                result.playerChargeChange = result.playerChargeChange + chargeEffects.bonusCharge
            end
            result.engineEffects.chargeHeal = chargeEffects.healAmount
            result.engineEffects.restHeal = chargeEffects.restHeal
            result.engineEffects.restAutoShield = chargeEffects.restAutoShield
        end

    elseif playerAction == A.ATTACK_SMALL then
        if SIEngine.IsFreeAttack(A.ATTACK_SMALL) then
            result.playerChargeConsume = 0
            result.engineEffects.freeAttack = true
        else
            result.playerChargeConsume = 1
        end

        if enemyAction == A.DEFEND then
            -- 幽灵风格的防御无法被破音穿透
            if SIEngine.CheckDistortionPierce() and not EnemySIEngine.HasGhostStyle() then
                local rawDmg = BattleLogic.CalcDamage(PD.attackSmall.base, PD.attackSmall.bonus, playerCharge)
                local finalDmg, mods = SIEngine.ModifyPlayerDamage(rawDmg, A.ATTACK_SMALL, playerCharge, enemyAction, {})
                if variationActive then finalDmg = math.floor(finalDmg * variationMult) end
                result.enemyDamage = finalDmg
                result.damageMods = mods
                result.feedback = "破音! 无视防御!"
                SIEngine.OnPlayerAttackHit(A.ATTACK_SMALL, enemyAction, {})
                GameRun.SetBT("lastAttackHit", true)
            else
                local rawDmg = BattleLogic.CalcDamage(PD.attackSmall.base, PD.attackSmall.bonus, playerCharge)
                local finalDmg, mods = SIEngine.ModifyPlayerDamage(rawDmg, A.ATTACK_SMALL, playerCharge, enemyAction, {})
                if variationActive then finalDmg = math.floor(finalDmg * variationMult) end
                result.damageMods = mods

                local rawBlock = BattleLogic.CalcDefendBlock(enemyDefParams, enemyConsecDef or 0)
                local blockAmt, eDefMods = EnemySIEngine.ModifyEnemyDefend(rawBlock, enemyConsecDef or 0)
                result.enemyBlockAmount = blockAmt
                result.enemyDefendMods = eDefMods
                local leaked = math.max(0, finalDmg - blockAmt)
                result.enemyDamageBlocked = math.min(finalDmg, blockAmt)
                result.enemyLeakDamage = leaked
                if leaked > 0 then
                    result.enemyDamage = leaked
                    result.enemyBlocked = true
                    result.feedback = "敌方护盾吸收" .. result.enemyDamageBlocked .. "! 穿透" .. leaked .. "!"
                    SIEngine.OnPlayerAttackHit(A.ATTACK_SMALL, enemyAction, {})
                    GameRun.SetBT("lastAttackHit", true)
                else
                    result.enemyBlocked = true
                    result.playerBlocked = true
                    result.feedback = "攻击被完全防御! (护盾" .. blockAmt .. ")"
                    SIEngine.OnPlayerAttackBlocked(A.ATTACK_SMALL, {})
                    GameRun.SetBT("lastAttackHit", false)
                end
            end
        else
            local rawDmg = BattleLogic.CalcDamage(PD.attackSmall.base, PD.attackSmall.bonus, playerCharge)
            local finalDmg, mods = SIEngine.ModifyPlayerDamage(rawDmg, A.ATTACK_SMALL, playerCharge, enemyAction, {})
            if variationActive then finalDmg = math.floor(finalDmg * variationMult) end
            result.enemyDamage = finalDmg
            result.damageMods = mods
            if enemyAction == A.CHARGE and SIEngine.CheckChargeInterrupt() then
                result.counterHit = "断音! 打断敌方蓄力!"
                result.engineEffects.chargeInterrupted = true
            end
            SIEngine.OnPlayerAttackHit(A.ATTACK_SMALL, enemyAction, {})
            GameRun.SetBT("lastAttackHit", true)
        end

    elseif playerAction == A.ATTACK_BIG then
        result.playerChargeConsume = attackBigCost

        if enemyAction == A.DEFEND then
            -- 幽灵风格的防御无法被破音穿透
            if SIEngine.CheckDistortionPierce() and not EnemySIEngine.HasGhostStyle() then
                local rawDmg = BattleLogic.CalcDamage(PD.attackBig.base, attackBigBonus, playerCharge)
                local finalDmg, mods = SIEngine.ModifyPlayerDamage(rawDmg, A.ATTACK_BIG, playerCharge, enemyAction, {})
                if variationActive then finalDmg = math.floor(finalDmg * variationMult) end
                result.enemyDamage = finalDmg
                result.damageMods = mods
                result.feedback = "破音! 无视防御!"
                SIEngine.OnPlayerAttackHit(A.ATTACK_BIG, enemyAction, {})
                GameRun.SetBT("lastAttackHit", true)
            else
                local rawDmg = BattleLogic.CalcDamage(PD.attackBig.base, attackBigBonus, playerCharge)
                local finalDmg, mods = SIEngine.ModifyPlayerDamage(rawDmg, A.ATTACK_BIG, playerCharge, enemyAction, {})
                if variationActive then finalDmg = math.floor(finalDmg * variationMult) end
                result.damageMods = mods

                local rawBlock = BattleLogic.CalcDefendBlock(enemyDefParams, enemyConsecDef or 0)
                local blockAmt, eDefMods = EnemySIEngine.ModifyEnemyDefend(rawBlock, enemyConsecDef or 0)
                result.enemyBlockAmount = blockAmt
                result.enemyDefendMods = eDefMods
                local leaked = math.max(0, finalDmg - blockAmt)
                result.enemyDamageBlocked = math.min(finalDmg, blockAmt)
                result.enemyLeakDamage = leaked
                if leaked > 0 then
                    result.enemyDamage = leaked
                    result.enemyBlocked = true
                    result.feedback = "敌方护盾吸收" .. result.enemyDamageBlocked .. "! 穿透" .. leaked .. "!"
                    SIEngine.OnPlayerAttackHit(A.ATTACK_BIG, enemyAction, {})
                    GameRun.SetBT("lastAttackHit", true)
                else
                    result.enemyBlocked = true
                    result.playerBlocked = true
                    result.feedback = "攻击被完全防御! (护盾" .. blockAmt .. ")"
                    SIEngine.OnPlayerAttackBlocked(A.ATTACK_BIG, {})
                    GameRun.SetBT("lastAttackHit", false)
                end
            end
        else
            local rawDmg = BattleLogic.CalcDamage(PD.attackBig.base, attackBigBonus, playerCharge)
            local finalDmg, mods = SIEngine.ModifyPlayerDamage(rawDmg, A.ATTACK_BIG, playerCharge, enemyAction, {})
            if variationActive then finalDmg = math.floor(finalDmg * variationMult) end
            result.enemyDamage = finalDmg
            result.damageMods = mods
            if enemyAction == A.CHARGE and SIEngine.CheckChargeInterrupt() then
                result.counterHit = "断音! 打断敌方蓄力!"
                result.engineEffects.chargeInterrupted = true
            end
            SIEngine.OnPlayerAttackHit(A.ATTACK_BIG, enemyAction, {})
            GameRun.SetBT("lastAttackHit", true)
        end

    elseif playerAction == A.DEFEND then
        -- 玩家使用静: 生成护盾（临时节奏感，先于伤害生效）
        -- 幽灵风格: 消耗1层蓄力但无敌; 默认: 0消耗
        if SIEngine.HasGhostStyle() then
            result.playerChargeConsume = 1
            result._ghostStyleActive = true  -- 无敌标记，BattleResolver处理
        else
            result.playerChargeConsume = 0
        end
        local baseShield = BattleLogic.CalcDefendBlock(playerDefParams, playerConsecDef or 0)
        local finalShield, defMods = SIEngine.ModifyPlayerDefend(baseShield, playerConsecDef or 0, {})
        if variationActive then finalShield = math.floor(finalShield * variationMult) end
        result.playerShield = finalShield
        result.defendMods = defMods

        -- 防御成功触发效果（仅当敌方攻击时）
        if enemyAction == A.ATTACK_SMALL or enemyAction == A.ATTACK_BIG then
            local rawDmg
            if enemyAction == A.ATTACK_SMALL then
                rawDmg = BattleLogic.CalcDamage(enemyData.baseDamageSmall, enemyData.bonusSmall, enemyCharge)
            else
                rawDmg = BattleLogic.CalcDamage(enemyData.baseDamageBig, enemyData.bonusBig, enemyCharge)
            end
            -- 对位反弹基于最终伤害（含敌方技艺/乐器加成），而非基础伤害
            local finalEnemyDmg = EnemySIEngine.ModifyEnemyDamage(rawDmg, enemyAction, enemyCharge, playerAction)
            local defEffects = SIEngine.OnPlayerDefendSuccess(enemyAction, finalEnemyDmg, {})
            local counterDmg = defEffects.counterDmg or 0
            if counterDmg > 0 then
                result.enemyDamage = result.enemyDamage + counterDmg
                result.engineEffects.counterDmg = counterDmg
            end
            if defEffects.stealCharge then
                result.engineEffects.stealCharge = defEffects.stealCharge
            end
            if defEffects.healAmount then
                result.engineEffects.defendHeal = defEffects.healAmount
            end
        elseif enemyAction == A.CHARGE then
            result.feedback = "获得护盾 " .. finalShield
        end
    end

    -- === 敌方行动 ===
    -- 更新 EnemySIEngine 的蓄力缓存和HP缓存
    EnemySIEngine.SetCharge(enemyCharge, enemyData.chargeCap or 2)
    EnemySIEngine.UpdateHpCache(enemyData._currentHp or enemyData.hp, enemyData.hp)

    if enemyAction == A.CHARGE then
        if (playerAction == A.ATTACK_SMALL or playerAction == A.ATTACK_BIG)
            and SIEngine.CheckChargeInterrupt() then
            -- 玩家有断音器: 打断敌方蓄力(不获得+1), 但不倒扣层数
            result.counterHit = (result.counterHit ~= "" and result.counterHit .. " | " or "")
                .. "断音! 打断敌方蓄力!"
        else
            -- 敌方正常蓄力(玩家无断音器, 或玩家未攻击)
            result.enemyChargeChange = 1
        end

    elseif enemyAction == A.ATTACK_SMALL then
        -- 敌方跳音/轮指免费攻击
        if EnemySIEngine.IsFreeAttack(A.ATTACK_SMALL) then
            result.enemyChargeConsume = 0
            result.engineEffects.enemyFreeAttack = true
        else
            result.enemyChargeConsume = 1
        end

        if playerAction == A.DEFEND then
            -- 敌方破音穿透检查 (幽灵风格的防御无法被破音穿透)
            if EnemySIEngine.CheckDistortionPierce() and not SIEngine.HasGhostStyle() then
                local rawDmg = BattleLogic.CalcDamage(enemyData.baseDamageSmall, enemyData.bonusSmall, enemyCharge)
                local finalDmg, eMods = EnemySIEngine.ModifyEnemyDamage(rawDmg, A.ATTACK_SMALL, enemyCharge, playerAction)
                result.playerDamage = finalDmg
                result.enemyDamageMods = eMods
                result.engineEffects.enemyDistortion = true
            else
                local rawDmg = BattleLogic.CalcDamage(enemyData.baseDamageSmall, enemyData.bonusSmall, enemyCharge)
                local finalDmg, eMods = EnemySIEngine.ModifyEnemyDamage(rawDmg, A.ATTACK_SMALL, enemyCharge, playerAction)
                result.playerDamage = finalDmg
                result.enemyDamageMods = eMods
            end
        else
            local rawDmg = BattleLogic.CalcDamage(enemyData.baseDamageSmall, enemyData.bonusSmall, enemyCharge)
            local finalDmg, eMods = EnemySIEngine.ModifyEnemyDamage(rawDmg, A.ATTACK_SMALL, enemyCharge, playerAction)
            result.playerDamage = finalDmg
            result.enemyDamageMods = eMods
        end

    elseif enemyAction == A.ATTACK_BIG then
        local enemyBigCost = EnemySIEngine.GetAttackBigCost()
        result.enemyChargeConsume = enemyBigCost
        local bigBonus = EnemySIEngine.GetAttackBigBonus() or enemyData.bonusBig

        if playerAction == A.DEFEND then
            -- 幽灵风格的防御无法被破音穿透
            if EnemySIEngine.CheckDistortionPierce() and not SIEngine.HasGhostStyle() then
                local rawDmg = BattleLogic.CalcDamage(enemyData.baseDamageBig, bigBonus, enemyCharge)
                local finalDmg, eMods = EnemySIEngine.ModifyEnemyDamage(rawDmg, A.ATTACK_BIG, enemyCharge, playerAction)
                result.playerDamage = finalDmg
                result.enemyDamageMods = eMods
                result.engineEffects.enemyDistortion = true
            else
                local rawDmg = BattleLogic.CalcDamage(enemyData.baseDamageBig, bigBonus, enemyCharge)
                local finalDmg, eMods = EnemySIEngine.ModifyEnemyDamage(rawDmg, A.ATTACK_BIG, enemyCharge, playerAction)
                result.playerDamage = finalDmg
                result.enemyDamageMods = eMods
            end
        else
            local rawDmg = BattleLogic.CalcDamage(enemyData.baseDamageBig, bigBonus, enemyCharge)
            local finalDmg, eMods = EnemySIEngine.ModifyEnemyDamage(rawDmg, A.ATTACK_BIG, enemyCharge, playerAction)
            result.playerDamage = finalDmg
            result.enemyDamageMods = eMods
        end

    elseif enemyAction == A.DEFEND then
        -- 幽灵风格: 消耗1层蓄力但无敌; 默认: 0消耗
        if EnemySIEngine.HasGhostStyle() then
            result.enemyChargeConsume = 1
            result._enemyGhostStyleActive = true  -- 无敌标记，BattleResolver处理
        else
            result.enemyChargeConsume = 0
        end
        -- 护盾值在玩家攻击段已通过 EnemySIEngine 修正计算
        -- 玩家未攻击时，也要设置护盾值（用于反馈显示）
        if playerAction ~= A.ATTACK_SMALL and playerAction ~= A.ATTACK_BIG then
            local baseBlock = BattleLogic.CalcDefendBlock(enemyDefParams, enemyConsecDef or 0)
            local finalBlock, eDefMods = EnemySIEngine.ModifyEnemyDefend(baseBlock, enemyConsecDef or 0)
            result.enemyBlockAmount = finalBlock
            result.enemyDefendMods = eDefMods
        end
    end

    -- 合成器键盘: 敌方侧偷取（敌方蓄力且玩家蓄力时）
    if EnemySIEngine.CheckSynthKeyboardSteal(enemyAction, playerAction) then
        result.engineEffects.enemySynthSteal = true
    end

    -- 合成器键盘: 互蓄偷取
    if SIEngine.CheckSynthKeyboardSteal(playerAction, enemyAction) then
        result.engineEffects.synthSteal = true
    end

    return result
end

--- 检查玩家是否能使用指定动作 (动态蓄力上限和鸣消耗)
---@param action string
---@param playerCharge number
---@return boolean canUse
---@return string|nil reason
function BattleLogic.CanUseAction(action, playerCharge)
    local A = BattleLogic.ACTION
    if action == A.CHARGE then
        local cap = GameRun.GetChargeCap()
        if playerCharge >= cap then
            -- 休止: 满蓄力时允许选择音(空蓄), 触发回复+护盾
            if GameRun.HasSkill("rest") then
                return true, nil
            end
            return false, "蓄力已满"
        end
    elseif action == A.ATTACK_SMALL then
        -- 跳音/轮指免费攻击
        if SIEngine.IsFreeAttack(A.ATTACK_SMALL) then
            return true, nil
        end
        if playerCharge < 1 then
            return false, "需要至少1层蓄力"
        end
    elseif action == A.ATTACK_BIG then
        local cost = SIEngine.GetAttackBigCost()
        if playerCharge < cost then
            return false, "需要至少" .. cost .. "层蓄力"
        end
    elseif action == A.DEFEND then
        -- 幽灵风格: 需要1蓄力; 默认: 0费
        if SIEngine.HasGhostStyle() then
            if playerCharge < 1 then
                return false, "幽灵风格需要1层蓄力"
            end
        end
    end
    return true, nil
end

return BattleLogic

