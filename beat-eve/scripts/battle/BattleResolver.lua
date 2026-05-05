-- ============================================================================
-- BattleResolver - 战斗结算逻辑（v3 - 接入 SkillInstrumentEngine）
-- 双方行动结算、仅敌方行动、战斗结束判定、结果展示
-- ============================================================================

local BattleLogic = require("battle.BattleLogic")
local GameRun = require("core.GameRun")
local AudioManager = require("core.AudioManager")
local Effects = require("battle.BattleEffects")
local SIEngine = require("battle.SkillInstrumentEngine")
local EnemySIEngine = require("battle.EnemySIEngine")

local SFX = AudioManager.SFX

local BattleResolver = {}

-- ============================================================================
-- 行动音效映射
-- ============================================================================
local ACTION_SFX = {
    charge      = SFX.CHARGE_UP,
    attackSmall = SFX.ATTACK_SMALL,
    attackBig   = SFX.ATTACK_BIG,
    defend      = SFX.DEFEND_BLOCK,
}

-- mod 中文名 → 技艺/乐器 ID 映射 (用于按效果播放自定义音效)
local MOD_NAME_TO_EFFECT = {
    -- 技艺
    ["强音"] = "forte", ["重音"] = "accent", ["拍感"] = "groove",
    ["回响"] = "echo", ["切分"] = "syncopation", ["渐强"] = "crescendo",
    ["翻盘"] = "offbeat", ["节拍链"] = "beat_chain", ["和弦"] = "chord",
    ["终章"] = "finale", ["轮指"] = "tremolo", ["弱音"] = "piano_touch",
    ["柔板"] = "adagio", ["蓄势"] = "buildup", ["休止"] = "rest",
    ["即兴"] = "improvise",
    -- 乐器
    ["调律电贝斯"] = "tuned_bass", ["拨片"] = "guitar_pick",
    ["军鼓"] = "snare_drum", ["电音标记"] = "custom_guitar",
    ["练习鼓垫"] = "practice_pad",
    ["手风琴"] = "accordion", ["三角铁回复"] = "triangle",
    ["护盾惩罚"] = "distortion",
}

--- 播放效果触发音效（按 mod 查询自定义音效绑定）
---@param mods table[] { {name, value}, ... }
---@param defaultSfx string 默认音效路径
---@param defaultGain number 默认音量
local function playModSFX(mods, defaultSfx, defaultGain)
    if not mods or #mods == 0 then return end
    local played = {}
    local anyCustom = false
    for _, m in ipairs(mods) do
        local effectId = MOD_NAME_TO_EFFECT[m.name]
        if effectId then
            local sfx = AudioManager.GetEffectSFX(effectId)
            if not played[sfx] then
                played[sfx] = true
                AudioManager.PlaySFX(sfx, defaultGain)
                if sfx ~= defaultSfx then anyCustom = true end
            end
        end
    end
    -- 如果没有任何自定义绑定命中，回退到默认
    if not next(played) then
        AudioManager.PlaySFX(defaultSfx, defaultGain)
    end
end

--- 结算双方行动（带完整音效和特效）
---@param battle_ table 战斗状态（会被修改）
---@param playerAction string 玩家选择的行动
---@param fx table 效果回调 { triggerShake, flashPortrait, showFeedback, updateAllUI, updatePhaseLabel }
---@param ui_ table|nil UI引用（用于粒子特效，可选）
---@param shake_ table|nil 震屏状态（用于特效，可选）
function BattleResolver.ResolveBattle(battle_, playerAction, fx, ui_, shake_)
    -- 同步蓄力到 GameRun，供共鸣等技艺在结算中正确读取
    GameRun.Set("charge", battle_.playerCharge or 0)

    -- AI跟拍失败: 敌方行动视为无效 (用 nil 意图传入结算)
    local effectiveEnemyIntent = battle_.enemyIntent
    local enemyRhythmFailed = battle_.enemyRhythmFailed or false
    if enemyRhythmFailed then
        effectiveEnemyIntent = nil  -- 敌方无行动
    end

    local result = BattleLogic.Resolve(
        playerAction,
        effectiveEnemyIntent,
        battle_.playerCharge,
        battle_.enemyCharge,
        battle_.enemyData,
        battle_.playerConsecDefend or 0,
        battle_.enemyConsecDefend or 0
    )
    battle_.lastResult = result

    -- 动态蓄力上限
    local chargeCap = GameRun.GetChargeCap()

    -- === 玩家双颈吉他: 蓄力未满时双倍行动（全额） ===
    -- 检测时机: 抉择前一刻的蓄力状态（即当前 battle_.playerCharge，尚未被 result 修改）
    if GameRun.HasRelic("double_neck") and battle_.playerCharge < chargeCap then
        -- 效果翻倍: 伤害、护盾、蓄力增益
        result.playerChargeChange = result.playerChargeChange * 2
        result.playerShield = result.playerShield * 2
        result.enemyDamage = result.enemyDamage * 2
        -- 消耗不翻倍（双倍行动的强度来源，消耗翻倍反而削弱）
        result._doubleNeck = true
    end

    -- === 双颈吉他负面: 敌方伤害x1.5 ===
    if GameRun.HasRelic("double_neck") then
        local InstrumentData = require("data.InstrumentData")
        local dnDef = InstrumentData.Get("double_neck")
        local enemyMult = (dnDef and dnDef.params and dnDef.params.enemyDmgMultiplier)
            and dnDef.params.enemyDmgMultiplier.value or 1.5
        if enemyMult > 1 and result.playerDamage > 0 then
            result.playerDamage = math.floor(result.playerDamage * enemyMult)
            result._doubleNeckNegative = true
        end
    end

    -- === 敌方双颈吉他: 蓄力未满时双倍行动 ===
    if EnemySIEngine.CheckDoubleNeck(battle_.enemyCharge, battle_.enemyChargeCap) then
        result.playerDamage = result.playerDamage * 2
        result.enemyChargeChange = result.enemyChargeChange * 2
        result.enemyBlockAmount = (result.enemyBlockAmount or 0) * 2
        result._enemyDoubleNeck = true
    end

    -- === 敌方双颈吉他负面: 玩家对敌方伤害x1.5 ===
    if EnemySIEngine.HasInstrument("double_neck") then
        if result.enemyDamage > 0 then
            result.enemyDamage = math.floor(result.enemyDamage * 1.5)
            result._enemyDoubleNeckNegative = true
        end
    end

    -- 玩家蓄力变化: 先消耗, 再扣减, 再增加, 最后cap
    local chargeBefore = battle_.playerCharge
    battle_.playerCharge = math.max(0, battle_.playerCharge - result.playerChargeConsume)
    battle_.playerCharge = math.max(0, battle_.playerCharge - result.playerChargeLoss)
    if result.playerChargeChange > 0 then
        battle_.playerCharge = math.min(chargeCap,
            battle_.playerCharge + result.playerChargeChange)
    end
    print("[Resolver] charge: " .. chargeBefore .. " -> " .. battle_.playerCharge
        .. " (consume=" .. result.playerChargeConsume .. " loss=" .. result.playerChargeLoss
        .. " change=" .. result.playerChargeChange .. " cap=" .. chargeCap .. ")"
        .. " rest=" .. tostring(result.engineEffects.restAutoShield ~= nil))

    -- 引擎效果: 蓄力保留 (坚定/定制电吉他)
    if result.chargePreserved then
        battle_.playerCharge = math.max(1, battle_.playerCharge)
    end

    -- 敌方蓄力变化
    battle_.enemyCharge = math.max(0, battle_.enemyCharge - result.enemyChargeConsume)
    battle_.enemyCharge = math.max(0, battle_.enemyCharge - result.enemyChargeLoss)
    if result.enemyChargeChange > 0 then
        battle_.enemyCharge = math.min(battle_.enemyChargeCap,
            battle_.enemyCharge + result.enemyChargeChange)
    end

    -- 敌方蓄力钩子: 蓄力时触发余韵/休止
    if effectiveEnemyIntent == "charge" and result.enemyChargeChange > 0 then
        local chargeEffects = EnemySIEngine.OnEnemyCharge(
            battle_.enemyCharge, battle_.enemyChargeCap, battle_.enemyHp, battle_.enemyMaxHp)
        if chargeEffects.healAmount and chargeEffects.healAmount > 0 and battle_.enemyHp > 0 then
            battle_.enemyHp = math.min(battle_.enemyMaxHp, battle_.enemyHp + chargeEffects.healAmount)
            result._enemyChargeHeal = chargeEffects.healAmount
        end
        if chargeEffects.restHeal and chargeEffects.restHeal > 0 and battle_.enemyHp > 0 then
            battle_.enemyHp = math.min(battle_.enemyMaxHp, battle_.enemyHp + chargeEffects.restHeal)
            result._enemyRestHeal = chargeEffects.restHeal
        end
        -- 休止自动护盾
        if chargeEffects.restAutoShield and chargeEffects.restAutoShield > 0 then
            battle_.enemyShield = (battle_.enemyShield or 0) + chargeEffects.restAutoShield
        end
    end

    -- 敌方蓄力被打断钩子: 坚定/定制电吉他
    if result.enemyChargeLoss > 0 then
        local breakEffects = EnemySIEngine.OnEnemyChargeBreak()
        if breakEffects.chargePreserved then
            -- 恢复被扣减的蓄力
            battle_.enemyCharge = math.min(battle_.enemyChargeCap,
                battle_.enemyCharge + result.enemyChargeLoss)
            result._enemyChargePreserved = true
        end
    end

    -- 引擎效果: 合成器键盘互蓄偷取
    if result.engineEffects.synthSteal then
        -- 偷取敌方1层蓄力
        if battle_.enemyCharge > 0 then
            print("[Resolver] synthSteal: enemyCharge " .. battle_.enemyCharge .. " -> " .. (battle_.enemyCharge - 1)
                .. ", playerCharge " .. battle_.playerCharge .. " -> " .. math.min(chargeCap, battle_.playerCharge + 1))
            battle_.enemyCharge = battle_.enemyCharge - 1
            battle_.playerCharge = math.min(chargeCap, battle_.playerCharge + 1)
        else
            print("[Resolver] synthSteal: enemyCharge=0, nothing to steal")
        end
    end

    -- 引擎效果: 定制话筒偷蓄力
    if result.engineEffects.stealCharge then
        local steal = result.engineEffects.stealCharge
        local actualSteal = math.min(steal, battle_.enemyCharge)
        if actualSteal > 0 then
            print("[Resolver] stealCharge(话筒): want=" .. steal .. " actual=" .. actualSteal
                .. ", enemyCharge " .. battle_.enemyCharge .. " -> " .. (battle_.enemyCharge - actualSteal)
                .. ", playerCharge " .. battle_.playerCharge .. " -> " .. math.min(chargeCap, battle_.playerCharge + actualSteal))
            battle_.enemyCharge = battle_.enemyCharge - actualSteal
            battle_.playerCharge = math.min(chargeCap, battle_.playerCharge + actualSteal)
        else
            print("[Resolver] stealCharge(话筒): enemyCharge=0, nothing to steal")
        end
    end

    -- 敌方合成器键盘: 偷取玩家蓄力
    if result.engineEffects.enemySynthSteal then
        if battle_.playerCharge > 0 then
            print("[Resolver] enemySynthSteal: playerCharge " .. battle_.playerCharge .. " -> " .. (battle_.playerCharge - 1))
            battle_.playerCharge = battle_.playerCharge - 1
            battle_.enemyCharge = math.min(battle_.enemyChargeCap, battle_.enemyCharge + 1)
        end
    end

    -- 引擎效果: 蓄力回复 (延音)
    if result.engineEffects.chargeHeal and result.engineEffects.chargeHeal > 0 then
        -- 延音的回复在 SIEngine.OnPlayerCharge 中已调用 GameRun.ChangeHp
        -- 这里只需播放特效
        if ui_ then
            Effects.PlayHealEffect(ui_)
        end
    end

    -- 引擎效果: 休止自动护盾 (蓄力满时空蓄触发)
    if result.engineEffects.restAutoShield and result.engineEffects.restAutoShield > 0 then
        battle_.playerShield = (battle_.playerShield or 0) + result.engineEffects.restAutoShield
    end

    -- 引擎效果: 防御回复
    if result.engineEffects.defendHeal and result.engineEffects.defendHeal > 0 then
        if ui_ then
            Effects.PlayHealEffect(ui_)
        end
    end

    -- === 护盾系统: 先给予护盾，再处理伤害 ===
    if result.playerShield > 0 then
        battle_.playerShield = (battle_.playerShield or 0) + result.playerShield
    end

    -- === 同归于尽保护: 玩家攻击能击杀敌方时，免疫敌方伤害 ===
    local effectiveEnemyDmg = result.enemyDamage - (battle_.enemyShield or 0)
    local playerWouldKill = effectiveEnemyDmg > 0 and effectiveEnemyDmg >= battle_.enemyHp
    if playerWouldKill and result.playerDamage > 0 then
        result._deathblowProtection = result.playerDamage  -- 记录被免疫的伤害量
        result.playerDamage = 0
    end

    -- === 幽灵风格: 防御无敌，免疫所有敌方伤害 ===
    if result._ghostStyleActive and result.playerDamage > 0 then
        result._ghostStyleBlocked = result.playerDamage
        result.playerDamage = 0
    end

    -- === 敌方幽灵风格: 防御无敌，免疫所有玩家伤害 ===
    if result._enemyGhostStyleActive and result.enemyDamage > 0 then
        result._enemyGhostStyleBlocked = result.enemyDamage
        result.enemyDamage = 0
    end

    -- ===========================
    -- 角色立绘行动动效
    -- ===========================
    if ui_ then
        -- 玩家行动动效
        Effects.PlayActionPortraitAnim(ui_, "player", playerAction)
        -- 敌方行动动效 (跟拍失败则无动效)
        if not enemyRhythmFailed and battle_.enemyIntent then
            Effects.PlayActionPortraitAnim(ui_, "enemy", battle_.enemyIntent)
        end
    end

    -- ===========================
    -- 行动音效与特效（全覆盖）
    -- ===========================

    -- 玩家行动音效
    if ui_ and shake_ then
        -- 玩家蓄力
        if result.playerChargeChange > 0 then
            Effects.PlayChargeEffect(ui_, "player")
        end
        -- 敌方蓄力
        if result.enemyChargeChange > 0 then
            Effects.PlayChargeEffect(ui_, "enemy")
        end
        -- 玩家蓄力被打断
        if result.playerChargeLoss > 0 then
            Effects.PlayChargeBreakEffect(ui_, "player", shake_)
        end
        -- 敌方蓄力被打断
        if result.enemyChargeLoss > 0 then
            Effects.PlayChargeBreakEffect(ui_, "enemy", shake_)
        end
    end

    -- 伤害处理（护盾吸收 → 剩余扣节奏感(HP)）
    if result.playerDamage > 0 then
        local rawDmg = result.playerDamage
        local shield = battle_.playerShield or 0
        local absorbed = math.min(shield, rawDmg)
        local leak = rawDmg - absorbed
        battle_.playerShield = shield - absorbed

        -- 护盾吸收反馈
        if absorbed > 0 and leak > 0 then
            result._shieldFeedback = T("battle.shield_absorb_leak", { absorbed = absorbed, leak = leak })
        elseif absorbed > 0 then
            result._shieldFeedback = T("battle.shield_absorb_full", { absorbed = absorbed })
        end

        if leak > 0 then
            GameRun.ChangeHp(-leak)
            -- 定制电吉他: 标记实际HP损失(护盾吸收不算)
            GameRun.SetBT("playerLostHp", true)
        end

        local isHeavyHit = (battle_.enemyIntent == BattleLogic.ACTION.ATTACK_BIG)
        if leak > 0 then
            if ui_ and shake_ then
                -- 敌方攻击特效: 从敌方向玩家发射弧线 (与玩家攻击敌方对称)
                if isHeavyHit then
                    Effects.PlayAttackBigEffect(ui_, "enemy", "player", shake_)
                else
                    Effects.PlayAttackSmallEffect(ui_, "enemy", "player", shake_)
                end
                Effects.PlayDamageEffect(ui_, shake_, isHeavyHit)
            else
                fx.triggerShake(5, 0.3)
                fx.flashPortrait("player", { 255, 80, 80, 255 })
                AudioManager.PlaySFX(SFX.DAMAGE_TAKEN, 0.55)
            end

            -- 敌方攻击命中钩子（穿透护盾才算命中）
            if effectiveEnemyIntent == BattleLogic.ACTION.ATTACK_SMALL
                or effectiveEnemyIntent == BattleLogic.ACTION.ATTACK_BIG then
                local hitEffects = EnemySIEngine.OnEnemyAttackHit(effectiveEnemyIntent, playerAction)
                -- 木吉他: 命中回复
                if hitEffects.guitarHeal and hitEffects.guitarHeal > 0 and battle_.enemyHp > 0 then
                    battle_.enemyHp = math.min(battle_.enemyMaxHp, battle_.enemyHp + hitEffects.guitarHeal)
                    result._enemyGuitarHeal = hitEffects.guitarHeal
                end
                -- 效果器: 禁用玩家攻击（存入 battle_ 供 BattleScreen 使用）
                if hitEffects.playerAttackDisabled then
                    battle_.playerAttackDisabled = true
                    result._enemyEffectsPedal = true
                end
                -- 军鼓追击
                if hitEffects.snareDrumBonus then
                    result._enemySnareDrum = true
                end
                -- 坚定: 攻击命中回复HP
                if hitEffects.fermataHeal and hitEffects.fermataHeal > 0 and battle_.enemyHp > 0 then
                    battle_.enemyHp = math.min(battle_.enemyMaxHp, battle_.enemyHp + hitEffects.fermataHeal)
                    result._enemyFermataHeal = hitEffects.fermataHeal
                end
            end
        elseif absorbed > 0 then
            -- 护盾完全吸收: 播放防御音效而非受伤音效
            if ui_ then Effects.PlayDefendEffect(ui_, "player") end
            AudioManager.PlaySFX(SFX.DEFEND_BLOCK, 0.5)
            -- 敌方攻击被玩家护盾完全挡住
            if effectiveEnemyIntent == BattleLogic.ACTION.ATTACK_SMALL
                or effectiveEnemyIntent == BattleLogic.ACTION.ATTACK_BIG then
                EnemySIEngine.OnEnemyAttackBlocked(effectiveEnemyIntent)
            end
        end
    end
    if result.enemyDamage > 0 then
        -- 敌方护盾吸收（练习鼓垫等产生的护盾）
        local enemyShield = battle_.enemyShield or 0
        if enemyShield > 0 then
            local absorbed = math.min(enemyShield, result.enemyDamage)
            result.enemyDamage = result.enemyDamage - absorbed
            battle_.enemyShield = enemyShield - absorbed
            result._enemyShieldAbsorbed = absorbed
        end

        battle_.enemyHp = math.max(0, battle_.enemyHp - result.enemyDamage)

        -- 绝响: 奏击杀时节奏感(HP)上限+9（修复：从SIEngine移到此处，确保HP已扣减）
        if battle_.enemyHp <= 0
            and playerAction == BattleLogic.ACTION.ATTACK_SMALL
            and GameRun.HasSkill("deathknell") then
            GameRun.ChangeMaxHp(9)
            result._deathknellGain = 9
        end

        if ui_ and shake_ then
            -- 根据攻击类型选择特效
            if playerAction == BattleLogic.ACTION.ATTACK_BIG then
                Effects.PlayAttackBigEffect(ui_, "player", "enemy", shake_)
            else
                Effects.PlayAttackSmallEffect(ui_, "player", "enemy", shake_)
            end
        else
            fx.flashPortrait("enemy", { 255, 255, 100, 255 })
            AudioManager.PlaySFX(SFX.ATTACK_SMALL, 0.5)
        end
    end

    -- 防御反馈（特效显示在防御方身上）
    -- enemyBlocked = 敌方执行了防御（挡住了玩家攻击）→ 特效显示在敌方
    if result.enemyBlocked then
        if ui_ then Effects.PlayDefendEffect(ui_, "enemy") end

        -- 敌方防御成功钩子: 泛音回复、对位反弹、话筒偷蓄力
        local rawPlayerDmg = 0
        if playerAction == BattleLogic.ACTION.ATTACK_SMALL then
            rawPlayerDmg = BattleLogic.CalcDamage(
                BattleLogic.PLAYER_DAMAGE.attackSmall.base,
                BattleLogic.PLAYER_DAMAGE.attackSmall.bonus,
                battle_.playerCharge + (result.playerChargeConsume or 0))  -- 用消耗前蓄力
        elseif playerAction == BattleLogic.ACTION.ATTACK_BIG then
            rawPlayerDmg = BattleLogic.CalcDamage(
                BattleLogic.PLAYER_DAMAGE.attackBig.base,
                BattleLogic.PLAYER_DAMAGE.attackBig.bonus,
                battle_.playerCharge + (result.playerChargeConsume or 0))
        end
        local defSuccEffects = EnemySIEngine.OnEnemyDefendSuccess(
            rawPlayerDmg, battle_.enemyHp, battle_.enemyMaxHp)
        -- 敌方回复 (HP<=0后禁止回血)
        if defSuccEffects.healAmount and defSuccEffects.healAmount > 0 and battle_.enemyHp > 0 then
            battle_.enemyHp = math.min(battle_.enemyMaxHp,
                battle_.enemyHp + defSuccEffects.healAmount)
            result._enemyDefendHeal = defSuccEffects.healAmount
        end
        -- 反弹伤害
        if defSuccEffects.counterDmg and defSuccEffects.counterDmg > 0 then
            GameRun.ChangeHp(-defSuccEffects.counterDmg)
            result._enemyCounterDmg = defSuccEffects.counterDmg
            AudioManager.PlaySFX(SFX.COUNTER_REFLECT, 0.45)
            if ui_ and shake_ then
                Effects.PlayDamageEffect(ui_, shake_, false)
            end
        end
        -- 偷蓄力
        if defSuccEffects.stealCharge and defSuccEffects.stealCharge > 0 then
            local steal = math.min(defSuccEffects.stealCharge, battle_.playerCharge)
            if steal > 0 then
                battle_.playerCharge = battle_.playerCharge - steal
                battle_.enemyCharge = math.min(battle_.enemyChargeCap, battle_.enemyCharge + steal)
                result._enemyStealCharge = steal
            end
        end
    end

    -- 反击
    if result.counterHit ~= "" and ui_ and shake_ then
        Effects.PlayCounterEffect(ui_, "enemy", shake_)
    end

    -- 双方都没命中/伤害时，播放行动对应音效（如双蓄力、双防御）
    if result.playerDamage == 0 and result.enemyDamage == 0
        and not result.playerBlocked and not result.enemyBlocked
        and result.playerChargeLoss == 0 and result.enemyChargeLoss == 0 then
        local sfx = ACTION_SFX[playerAction]
        if sfx and not (ui_ and result.playerChargeChange > 0) then
            AudioManager.PlaySFX(sfx, 0.5)
        end
    end

    -- 引擎效果: 免蓄力消耗反馈
    if result.engineEffects.freeAttack then
        fx.showFeedback(T("battle.free_attack_long"))
    end

    -- AI跟拍失败反馈 + 意图区X标记
    if enemyRhythmFailed then
        -- 在意图区显示失败标记
        if ui_ then
            local intentIcon = ui_.root and ui_.root:FindById("intentIcon")
            if intentIcon then
                intentIcon:SetStyle({ opacity = 0.2 })
            end
            local intentLabel = ui_.root and ui_.root:FindById("intentLabel")
            if intentLabel then
                intentLabel:SetText(T("battle.enemy_rhythm_fail_intent"))
            end
            -- 敌方立绘闪灰表示失败
            Effects.FlashPortrait(ui_, "enemy", { 150, 150, 150, 255 })
        end
    end

    -- 反馈文字
    local fb = {}
    if enemyRhythmFailed then
        table.insert(fb, T("battle.enemy_rhythm_fail"))
    end
    if result.counterHit ~= "" then table.insert(fb, result.counterHit) end
    if result.enemyDamage > 0 then table.insert(fb, T("battle.deal_damage", { dmg = result.enemyDamage })) end
    -- 敌方攻击伤害展示（与 ResolveEnemyOnly 一致）
    if result.playerDamage > 0 then
        local intentName = (battle_.enemyIntent == BattleLogic.ACTION.ATTACK_BIG) and T("action.attack_big") or T("action.attack_small")
        table.insert(fb, T("battle.enemy_deal_damage", { action = intentName, dmg = result.playerDamage }))
    end
    -- 护盾吸收反馈（补充说明实际受到多少）
    if result._shieldFeedback then
        table.insert(fb, result._shieldFeedback)
    end
    if result.playerShield > 0 then table.insert(fb, T("battle.shield_gain", { amount = result.playerShield })) end
    if result.playerBlocked then table.insert(fb, T("battle.player_blocked")) end
    if result.enemyBlocked then table.insert(fb, T("battle.enemy_blocked")) end
    if result.feedback ~= "" then table.insert(fb, result.feedback) end
    if result.playerChargeChange > 0 then table.insert(fb, T("battle.charge_gain", { amount = result.playerChargeChange })) end
    -- 玩家蓄力时乐器触发回复（余韵/休止）
    if result.engineEffects.chargeHeal and result.engineEffects.chargeHeal > 0 then
        table.insert(fb, T("battle.echo_heal", { amount = result.engineEffects.chargeHeal }))
    end
    if result.engineEffects.restHeal and result.engineEffects.restHeal > 0 then
        table.insert(fb, T("battle.rest_heal", { amount = result.engineEffects.restHeal }))
    end
    -- 敌方蓄力/防御反馈（与 ResolveEnemyOnly 一致）
    if result.enemyChargeChange > 0 then table.insert(fb, T("battle.enemy_charge_gain", { amount = result.enemyChargeChange })) end
    if effectiveEnemyIntent == BattleLogic.ACTION.DEFEND and result.enemyBlockAmount > 0 then
        table.insert(fb, T("battle.enemy_defend", { amount = result.enemyBlockAmount }))
    end

    -- 伤害修正提示 (来自效果引擎)
    if result.damageMods and #result.damageMods > 0 then
        local modTexts = {}
        for _, m in ipairs(result.damageMods) do
            table.insert(modTexts, m.name .. "+" .. m.value)
        end
        table.insert(fb, "(" .. table.concat(modTexts, ", ") .. ")")
    end
    if result.defendMods and #result.defendMods > 0 then
        local modTexts = {}
        for _, m in ipairs(result.defendMods) do
            if m.value > 0 then
                table.insert(modTexts, m.name .. "+" .. m.value)
            else
                table.insert(modTexts, m.name .. m.value)
            end
        end
        table.insert(fb, "[" .. table.concat(modTexts, ", ") .. "]")
    end

    -- 同归于尽保护反馈
    if result._deathblowProtection then
        table.insert(fb, T("battle.deathblow_protect", { dmg = result._deathblowProtection }))
    end

    -- 幽灵风格无敌反馈
    if result._ghostStyleBlocked then
        table.insert(fb, T("battle.ghost_style_block", { dmg = result._ghostStyleBlocked }))
    end
    if result._enemyGhostStyleBlocked then
        table.insert(fb, T("battle.enemy_ghost_style_block", { dmg = result._enemyGhostStyleBlocked }))
    end

    -- 绝响反馈
    if result._deathknellGain then
        table.insert(fb, T("battle.deathknell_gain", { amount = result._deathknellGain }))
    end

    -- 双颈吉他反馈
    if result._doubleNeck then
        table.insert(fb, T("battle.double_neck"))
    end
    if result._doubleNeckNegative then
        table.insert(fb, T("battle.double_neck_negative"))
    end

    -- 玩家对位反弹反馈
    if result.engineEffects.counterDmg and result.engineEffects.counterDmg > 0 then
        table.insert(fb, T("battle.counter_dmg", { dmg = result.engineEffects.counterDmg }))
    end

    -- 引擎特殊效果反馈
    if result.engineEffects.synthSteal then
        table.insert(fb, T("battle.synth_steal"))
    end
    if result.engineEffects.stealCharge then
        table.insert(fb, T("battle.mic_steal"))
    end
    if result.engineEffects.freeAttack then
        table.insert(fb, T("battle.free_attack"))
    end

    -- 敌方效果反馈
    if result.enemyDamageMods and #result.enemyDamageMods > 0 then
        local modTexts = {}
        for _, m in ipairs(result.enemyDamageMods) do
            table.insert(modTexts, m.name .. "+" .. m.value)
        end
        table.insert(fb, "敌方(" .. table.concat(modTexts, ",") .. ")")
    end
    if result.enemyDefendMods and #result.enemyDefendMods > 0 then
        local modTexts = {}
        for _, m in ipairs(result.enemyDefendMods) do
            table.insert(modTexts, m.name .. "+" .. m.value)
        end
        table.insert(fb, "敌方[" .. table.concat(modTexts, ",") .. "]")
    end
    if result._enemyDoubleNeck then
        table.insert(fb, T("battle.enemy_double_neck"))
    end
    if result._enemyDoubleNeckNegative then
        table.insert(fb, T("battle.enemy_double_neck_neg"))
    end
    if result._enemyChargeHeal then
        table.insert(fb, T("battle.enemy_echo_heal", { amount = result._enemyChargeHeal }))
    end
    if result._enemyRestHeal then
        table.insert(fb, T("battle.enemy_rest_heal", { amount = result._enemyRestHeal }))
    end
    if result._enemyChargePreserved then
        table.insert(fb, T("battle.enemy_charge_preserved"))
    end
    if result._enemyCounterDmg then
        table.insert(fb, T("battle.enemy_counter_dmg", { dmg = result._enemyCounterDmg }))
    end
    if result._enemyDefendHeal then
        table.insert(fb, T("battle.enemy_defend_heal", { amount = result._enemyDefendHeal }))
    end
    if result._enemyStealCharge then
        table.insert(fb, T("battle.enemy_steal_charge", { amount = result._enemyStealCharge }))
    end
    if result._enemyGuitarHeal then
        table.insert(fb, T("battle.enemy_guitar_heal", { amount = result._enemyGuitarHeal }))
    end
    if result._enemyEffectsPedal then
        table.insert(fb, T("battle.enemy_effects_pedal"))
    end
    if result._enemySnareDrum then
        table.insert(fb, T("battle.enemy_snare_drum"))
    end
    if result.engineEffects.enemyFreeAttack then
        table.insert(fb, T("battle.enemy_free_attack"))
    end
    if result.engineEffects.enemyDistortion then
        table.insert(fb, T("battle.enemy_distortion"))
    end
    if result.engineEffects.enemySynthSteal then
        table.insert(fb, T("battle.enemy_synth_steal"))
    end

    -- C7: 技艺/乐器触发音效 (按效果查询自定义音效绑定)
    if (result.damageMods and #result.damageMods > 0) or (result.defendMods and #result.defendMods > 0) then
        local allMods = {}
        if result.damageMods then for _, m in ipairs(result.damageMods) do allMods[#allMods + 1] = m end end
        if result.defendMods then for _, m in ipairs(result.defendMods) do allMods[#allMods + 1] = m end end
        playModSFX(allMods, SFX.SKILL_TRIGGER, 0.45)
    end
    -- C7: 玩家对位/话筒反射音效
    if result.engineEffects.counterDmg and result.engineEffects.counterDmg > 0 then
        AudioManager.PlaySFX(SFX.COUNTER_REFLECT, 0.55)
    end

    fx.showFeedback(table.concat(fb, " | "))
    fx.updateAllUI()

    -- 回合结算后钩子: OnRoundEnd (玩家)
    -- skipRoundEnd: 钢琴拍2即时结算时跳过, 等拍4最后一次行动再触发
    if not battle_.skipRoundEnd then
        local playerTookDamage = result.playerDamage > 0
        local roundEndEffects = SIEngine.OnRoundEnd(playerAction, battle_.enemyIntent, playerTookDamage, {})

        -- 超频自伤
        if roundEndEffects.overdriveSelfDamage then
            GameRun.ChangeHp(-roundEndEffects.overdriveSelfDamage)
        end

        -- 回合结算后钩子: OnRoundEnd (敌方)
        local enemyTookDamage = result.enemyDamage > 0
        EnemySIEngine.OnRoundEnd(effectiveEnemyIntent, playerAction, enemyTookDamage)
    end

    -- 更新敌方 HP 缓存 (供终章等使用)
    battle_.enemyData._currentHp = battle_.enemyHp

    -- 连续流模式：不设 phase="result"，让调用方决定流转
    -- （拍4窗口内结算后应留在 rhythm 阶段等小节结束）
    if not battle_.noResultPhase then
        battle_.phase = "result"
        battle_.phaseTimer = 2.0
    end
end

--- 跟拍失败或行动超时时只结算敌方行动（带音效）
---@param battle_ table 战斗状态（会被修改）
---@param fx table 效果回调
---@param ui_ table|nil UI引用
---@param shake_ table|nil 震屏状态
---@param reason string|nil "rhythm_fail"(跟拍失败) 或 "action_timeout"(行动超时)，默认"rhythm_fail"
function BattleResolver.ResolveEnemyOnly(battle_, fx, ui_, shake_, reason)
    local intent = battle_.enemyIntent
    local cap = battle_.enemyChargeCap

    -- 根据原因选择前缀
    local prefix = (reason == "action_timeout") and T("battle.timeout_prefix") or T("battle.rhythm_fail_prefix")

    -- AI跟拍也失败: 敌方行动无效，双方都失败
    if battle_.enemyRhythmFailed then
        fx.showFeedback(prefix .. "|" .. T("battle.enemy_also_rhythm_fail") .. "|" .. T("battle.both_no_action"))
        if ui_ then
            local intentIcon = ui_.root and ui_.root:FindById("intentIcon")
            if intentIcon then
                intentIcon:SetStyle({ opacity = 0.2 })
            end
            local intentLabel = ui_.root and ui_.root:FindById("intentLabel")
            if intentLabel then
                intentLabel:SetText(T("battle.enemy_rhythm_fail"))
            end
            Effects.FlashPortrait(ui_, "enemy", { 150, 150, 150, 255 })
        end
        -- 仍需调用回合结束钩子
        local roundEndEffects = SIEngine.OnRoundEnd(nil, nil, false, {})
        if roundEndEffects.overdriveSelfDamage then
            GameRun.ChangeHp(-roundEndEffects.overdriveSelfDamage)
        end
        EnemySIEngine.OnRoundEnd(nil, nil, false)
        fx.updateAllUI()
        if not battle_.noResultPhase then
            battle_.phase = "result"
            battle_.phaseTimer = 2.0
        end
        return
    end

    -- 更新 EnemySIEngine 蓄力和HP缓存
    EnemySIEngine.SetCharge(battle_.enemyCharge, cap)
    EnemySIEngine.UpdateHpCache(battle_.enemyHp, battle_.enemyMaxHp)

    -- 敌方行动动效
    if ui_ then
        Effects.PlayActionPortraitAnim(ui_, "enemy", intent)
    end

    local fb = { prefix }

    if intent == "charge" then
        battle_.enemyCharge = math.min(cap, battle_.enemyCharge + 1)
        if ui_ then Effects.PlayChargeEffect(ui_, "enemy") end
        table.insert(fb, T("battle.enemy_charge_gain", { amount = 1 }))
        -- 蓄力钩子
        local chargeEffects = EnemySIEngine.OnEnemyCharge(
            battle_.enemyCharge, cap, battle_.enemyHp, battle_.enemyMaxHp)
        if chargeEffects.healAmount and chargeEffects.healAmount > 0 and battle_.enemyHp > 0 then
            battle_.enemyHp = math.min(battle_.enemyMaxHp, battle_.enemyHp + chargeEffects.healAmount)
            table.insert(fb, T("battle.enemy_echo_heal", { amount = chargeEffects.healAmount }))
        end
        if chargeEffects.restHeal and chargeEffects.restHeal > 0 and battle_.enemyHp > 0 then
            battle_.enemyHp = math.min(battle_.enemyMaxHp, battle_.enemyHp + chargeEffects.restHeal)
            table.insert(fb, T("battle.enemy_rest_heal", { amount = chargeEffects.restHeal }))
        end
        -- 休止自动护盾
        if chargeEffects.restAutoShield and chargeEffects.restAutoShield > 0 then
            battle_.enemyShield = (battle_.enemyShield or 0) + chargeEffects.restAutoShield
            table.insert(fb, T("battle.shield_gain", { amount = chargeEffects.restAutoShield }))
        end
    elseif intent == "attackSmall" then
        -- 免费攻击检查
        local freeAttack = EnemySIEngine.IsFreeAttack("attackSmall")
        local chargeNeeded = freeAttack and 0 or 1
        if battle_.enemyCharge >= chargeNeeded then
            local rawDmg = BattleLogic.CalcDamage(
                battle_.enemyData.baseDamageSmall, battle_.enemyData.bonusSmall, battle_.enemyCharge)
            local finalDmg, eMods = EnemySIEngine.ModifyEnemyDamage(rawDmg, "attackSmall", battle_.enemyCharge, nil)
            -- 双颈吉他
            if EnemySIEngine.CheckDoubleNeck(battle_.enemyCharge, cap) then
                finalDmg = finalDmg * 2
                table.insert(fb, T("battle.enemy_double_neck"))
            end
            GameRun.ChangeHp(-finalDmg)
            GameRun.SetBT("playerLostHp", true)  -- 定制电吉他: 标记HP损失
            if not freeAttack then
                battle_.enemyCharge = math.max(0, battle_.enemyCharge - 1)
            end
            table.insert(fb, T("battle.enemy_deal_damage", { action = T("action.attack_small"), dmg = finalDmg }))
            if freeAttack then table.insert(fb, T("battle.free_attack")) end
            if #eMods > 0 then
                local mt = {}
                for _, m in ipairs(eMods) do table.insert(mt, m.name .. "+" .. m.value) end
                table.insert(fb, "(" .. table.concat(mt, ",") .. ")")
            end
            -- 攻击命中钩子
            local hitEffects = EnemySIEngine.OnEnemyAttackHit("attackSmall", nil)
            if hitEffects.guitarHeal and hitEffects.guitarHeal > 0 and battle_.enemyHp > 0 then
                battle_.enemyHp = math.min(battle_.enemyMaxHp, battle_.enemyHp + hitEffects.guitarHeal)
            end
            if hitEffects.playerAttackDisabled then
                battle_.playerAttackDisabled = true
                table.insert(fb, T("battle.enemy_effects_pedal"))
            end
            if hitEffects.fermataHeal and hitEffects.fermataHeal > 0 and battle_.enemyHp > 0 then
                battle_.enemyHp = math.min(battle_.enemyMaxHp, battle_.enemyHp + hitEffects.fermataHeal)
            end
            if ui_ and shake_ then
                -- 敌方奏攻击特效: 从敌方向玩家发射弧线
                Effects.PlayAttackSmallEffect(ui_, "enemy", "player", shake_)
                Effects.PlayDamageEffect(ui_, shake_)
            else
                fx.triggerShake(5, 0.3)
                fx.flashPortrait("player", { 255, 80, 80, 255 })
                AudioManager.PlaySFX(SFX.DAMAGE_TAKEN, 0.55)
            end
        else
            battle_.enemyCharge = math.min(cap, battle_.enemyCharge + 1)
            if ui_ then Effects.PlayChargeEffect(ui_, "enemy") end
            table.insert(fb, T("battle.enemy_no_charge_fallback"))
        end
    elseif intent == "attackBig" then
        local bigCost = EnemySIEngine.GetAttackBigCost()
        if battle_.enemyCharge >= bigCost then
            local bigBonus = EnemySIEngine.GetAttackBigBonus() or battle_.enemyData.bonusBig
            local rawDmg = BattleLogic.CalcDamage(
                battle_.enemyData.baseDamageBig, bigBonus, battle_.enemyCharge)
            local finalDmg, eMods = EnemySIEngine.ModifyEnemyDamage(rawDmg, "attackBig", battle_.enemyCharge, nil)
            if EnemySIEngine.CheckDoubleNeck(battle_.enemyCharge, cap) then
                finalDmg = finalDmg * 2
                table.insert(fb, T("battle.enemy_double_neck"))
            end
            GameRun.ChangeHp(-finalDmg)
            GameRun.SetBT("playerLostHp", true)  -- 定制电吉他: 标记HP损失
            battle_.enemyCharge = math.max(0, battle_.enemyCharge - bigCost)
            table.insert(fb, T("battle.enemy_deal_damage", { action = T("action.attack_big"), dmg = finalDmg }))
            if #eMods > 0 then
                local mt = {}
                for _, m in ipairs(eMods) do table.insert(mt, m.name .. "+" .. m.value) end
                table.insert(fb, "(" .. table.concat(mt, ",") .. ")")
            end
            local hitEffects = EnemySIEngine.OnEnemyAttackHit("attackBig", nil)
            if hitEffects.guitarHeal and hitEffects.guitarHeal > 0 and battle_.enemyHp > 0 then
                battle_.enemyHp = math.min(battle_.enemyMaxHp, battle_.enemyHp + hitEffects.guitarHeal)
            end
            if hitEffects.playerAttackDisabled then
                battle_.playerAttackDisabled = true
                table.insert(fb, T("battle.enemy_effects_pedal"))
            end
            if hitEffects.fermataHeal and hitEffects.fermataHeal > 0 and battle_.enemyHp > 0 then
                battle_.enemyHp = math.min(battle_.enemyMaxHp, battle_.enemyHp + hitEffects.fermataHeal)
                table.insert(fb, T("battle.enemy_fermata_heal", { amount = hitEffects.fermataHeal }))
            end
            if ui_ and shake_ then
                Effects.PlayAttackBigEffect(ui_, "enemy", "player", shake_)
                Effects.PlayDamageEffect(ui_, shake_, true)
            else
                fx.triggerShake(7, 0.4)
                fx.flashPortrait("player", { 255, 50, 50, 255 })
                AudioManager.PlaySFX(SFX.DAMAGE_TAKEN, 0.55)
            end
        else
            battle_.enemyCharge = math.min(cap, battle_.enemyCharge + 1)
            if ui_ then Effects.PlayChargeEffect(ui_, "enemy") end
            table.insert(fb, T("battle.enemy_low_charge_fallback"))
        end
    elseif intent == "defend" then
        -- 防御0消耗，直接防御
        if ui_ then Effects.PlayDefendEffect(ui_, "enemy") end
        table.insert(fb, T("battle.enemy_defending"))
    end

    fx.showFeedback(table.concat(fb, " | "))

    -- 跟拍失败/超时时也要调用回合结束钩子
    local roundEndEffects = SIEngine.OnRoundEnd(nil, intent, false, {})
    if roundEndEffects.overdriveSelfDamage then
        GameRun.ChangeHp(-roundEndEffects.overdriveSelfDamage)
    end
    EnemySIEngine.OnRoundEnd(intent, nil, false)

    -- 更新敌方 HP 缓存
    battle_.enemyData._currentHp = battle_.enemyHp

    fx.updateAllUI()
    if not battle_.noResultPhase then
        battle_.phase = "result"
        battle_.phaseTimer = 2.0
    end
end

--- 检查战斗是否结束
---@param battle_ table 战斗状态（会被修改）
---@param fx table 效果回调 { showBattleResult }
---@return boolean ended
function BattleResolver.CheckBattleEnd(battle_, fx)
    if battle_.enemyHp <= 0 then
        battle_.battleOver = true
        battle_.playerWon = true
        fx.showBattleResult(true)
        return true
    end
    if not GameRun.IsAlive() then
        battle_.battleOver = true
        battle_.playerWon = false
        fx.showBattleResult(false)
        return true
    end
    return false
end

--- 显示战斗结果（增强动画 + 完整音效 + 效果引擎钩子）
---@param battle_ table 战斗状态
---@param victory boolean 是否胜利
---@param fx table 效果回调
---@param ui_ table|nil UI引用
function BattleResolver.ShowBattleResult(battle_, victory, fx, ui_)
    battle_.phase = "done"
    fx.updatePhaseLabel(victory and T("battle.victory_phase") or T("battle.defeat_phase"))
    if victory then
        -- 效果引擎: 战斗胜利钩子 (安可回复等)
        -- 注意: 金币奖励已移至 RewardScreen (随机波动金币), 此处不再发放固定金币
        local winEffects = SIEngine.OnBattleWin({})

        local fbParts = { T("battle.victory_feedback") }

        -- 安可回复效果
        if winEffects.hpRecovery and winEffects.hpRecovery > 0 then
            table.insert(fbParts, T("battle.encore_heal", { amount = winEffects.hpRecovery }))
            if ui_ then
                Effects.PlayHealEffect(ui_)
            end
        end

        fx.showFeedback(table.concat(fbParts, " | "), "player")  -- 胜利+安可，全部玩家侧
        if battle_.nodeType == "boss" then
            AudioManager.PlaySFX(SFX.VICTORY, 0.6)
        else
            AudioManager.PlaySFX(SFX.SCENE_CONFIRM, 0.6)
        end

        -- 胜利粒子喷射（金色）+ 玩家立绘弹跳
        if ui_ then
            local goldColor = { 255, 215, 0, 255 }
            Effects.SpawnParticlesAtCharacter(ui_, "player", 16, goldColor)
            -- 玩家立绘弹跳庆祝
            local playerP = ui_.root and ui_.root:FindById("playerPortrait")
            if playerP then
                playerP:Animate({
                    keyframes = {
                        [0]   = { scale = 1.15, translateY = -8 },
                        [1]   = { scale = 1.0, translateY = 0 },
                    },
                    duration = 0.35,
                    easing = "easeOut",
                    fillMode = "forwards",
                })
            end
            -- 敌方立绘黯淡
            local enemyP = ui_.root and ui_.root:FindById("enemyPortrait")
            if enemyP then
                enemyP:SetStyle({ opacity = 0.4, scale = 0.95 })
            end
            -- 舞台灯光变亮
            if ui_.stageBg then ui_.stageBg:SetIntensity(1.0) end
        end
    else
        fx.showFeedback(T("battle.defeat_feedback"))
        AudioManager.PlaySFX(SFX.DEFEAT, 0.6)

        -- 失败效果 - 玩家立绘黯淡 + 舞台暗下
        if ui_ then
            local playerP = ui_.root and ui_.root:FindById("playerPortrait")
            if playerP then
                playerP:SetStyle({ opacity = 0.4, scale = 0.95 })
            end
            if ui_.stageBg then ui_.stageBg:SetIntensity(0.1) end
        end
    end
    battle_.phaseTimer = 1.5
end

return BattleResolver

