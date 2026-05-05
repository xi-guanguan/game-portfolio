-- ============================================================================
-- EnemySIEngine - 敌方技艺/乐器效果引擎
-- 镜像 SkillInstrumentEngine 的钩子架构，但读取敌方装备而非 GameRun
-- 模块级状态通过 Init(loadout) 初始化，bt_ 为战斗内追踪表
-- ============================================================================

local SeedManager = require("core.SeedManager")

local Engine = {}

-- ============================================================================
-- 模块级状态
-- ============================================================================

---@type table|nil
local loadout_ = nil   -- { skills = { {id,name,tier}, ... }, instruments = { ... } }
local bt_ = {}          -- 战斗追踪变量
local enemyCharge_ = 0  -- 缓存敌方蓄力（由外部在调用钩子前设置）
local enemyChargeCap_ = 2

-- 行动类型常量
local A = {
    CHARGE       = "charge",
    ATTACK_SMALL = "attackSmall",
    ATTACK_BIG   = "attackBig",
    DEFEND       = "defend",
}

-- ============================================================================
-- 辅助函数
-- ============================================================================

local function hasSkill(id)
    if not loadout_ then return false end
    for _, s in ipairs(loadout_.skills) do
        if s.id == id then return true end
    end
    return false
end

local function skillStack(id)
    if not loadout_ then return 0 end
    for _, s in ipairs(loadout_.skills) do
        if s.id == id then return s.stack or 1 end
    end
    return 0
end

local function hasInstrument(id)
    if not loadout_ then return false end
    for _, inst in ipairs(loadout_.instruments) do
        if inst.id == id then return true end
    end
    return false
end

local function getBT(k) return bt_[k] end
local function setBT(k, v) bt_[k] = v end

--- 判断是否高级怪物（elite/boss）
local function isHighTierEnemy()
    if not loadout_ then return false end
    local lv = loadout_.level
    return lv == "elite" or lv == "boss"
end

--- 共鸣全局加成: 蓄力>=2时所有效果+20%
local function applyResonance(value)
    if hasSkill("resonance") and enemyCharge_ >= 2 then
        return math.floor(value * 1.20)
    end
    return value
end

-- ============================================================================
-- 公开查询接口
-- ============================================================================

function Engine.HasSkill(id) return hasSkill(id) end
function Engine.HasInstrument(id) return hasInstrument(id) end

--- 设置当前敌方蓄力（每回合结算前由 Resolver 调用）
function Engine.SetCharge(charge, cap)
    enemyCharge_ = charge or 0
    enemyChargeCap_ = cap or 2
end

-- ============================================================================
-- 初始化
-- ============================================================================

--- 初始化敌方效果引擎（每场战斗调用一次）
---@param loadout table { skills={...}, instruments={...} }
function Engine.Init(loadout)
    loadout_ = loadout or { skills = {}, instruments = {} }
    bt_ = {}
    enemyCharge_ = 0
    enemyChargeCap_ = 2
    print("[EnemySI] Init: " .. #loadout_.skills .. " skills, " .. #loadout_.instruments .. " instruments")
end

-- ============================================================================
-- 战斗开始钩子
-- ============================================================================

function Engine.OnBattleStart()
    bt_ = {}
    local effects = {}

    -- 前奏: 开局蓄力（可叠加，每层+1蓄力）
    if hasSkill("prelude") then
        local stacks = skillStack("prelude")
        effects.preludeCharge = stacks
        print("[EnemySI] prelude: +" .. stacks .. " charge (stacks=" .. stacks .. ")")
    end

    return effects
end

-- ============================================================================
-- 回合开始钩子
-- ============================================================================

function Engine.OnRoundStart()
    local effects = {}
    local round = (getBT("roundCount") or 0) + 1
    setBT("roundCount", round)

    -- 渐强: 每N回合累加+1
    if hasSkill("crescendo") then
        local roundsReq = 3  -- SkillData crescendo.roundsRequired
        local counter = (getBT("crescendoRoundCounter") or 0) + 1
        if counter >= roundsReq then
            local bonus = (getBT("crescendoBonus") or 0) + 1
            setBT("crescendoBonus", bonus)
            setBT("crescendoRoundCounter", 0)
        else
            setBT("crescendoRoundCounter", counter)
        end
    end

    -- 练习鼓垫: 前3回合自动产生护盾+5（同玩家）
    if hasInstrument("practice_pad") then
        if round <= 3 then
            effects.autoShield = 5
            print("[EnemySI] practice_pad: auto shield +5 (round " .. round .. ")")
        end
    end

    -- 翻盘: 上回合漏拍后标记就绪
    if hasSkill("offbeat") then
        local lastFailed = getBT("lastRhythmFailed")
        local thisFailed = getBT("thisRhythmFailed")
        if lastFailed and not thisFailed then
            setBT("offbeatReady", true)
        end
        setBT("lastRhythmFailed", thisFailed)
        setBT("thisRhythmFailed", nil)  -- 新回合重置
    end

    -- 拍感: 每隔2回合触发 (模式 1,0,0,1,0,0... 即回合1,4,7,10...)
    if hasSkill("groove") then
        if (round - 1) % 3 == 0 then
            setBT("grooveBonus", true)
        end
    end

    -- 即兴(间接): 每回合抽1-2个随机增益（同玩家数值，去掉蓄力选项）
    if hasSkill("improvise") then
        local buffOptions = { "damage", "defense", "heal" }
        -- 高级怪物 1:1 (50%抽2个)，普通怪物 3:1 (25%抽2个)
        local buffCount = 1
        local twoBuffChance = isHighTierEnemy() and 0.5 or 0.25
        if SeedManager.Random("battle") < twoBuffChance then
            buffCount = 2
        end
        local buffs = {}
        for _ = 1, buffCount do
            local pick = buffOptions[SeedManager.Random("battle", 1, #buffOptions)]
            table.insert(buffs, pick)
        end
        setBT("enemyImproviseBuffs", buffs)
        effects.enemyImproviseBuffs = buffs
        -- 消耗型增益立即生效
        for _, buff in ipairs(buffs) do
            if buff == "heal" then
                effects.improviseHeal = (effects.improviseHeal or 0) + 6  -- 同玩家
            elseif buff == "defense" then
                effects.improviseAutoShield = (effects.improviseAutoShield or 0) + 5  -- 同玩家：自动护盾+5
            end
        end
        print("[EnemySI] improvise: " .. buffCount .. " buffs -> " .. table.concat(buffs, ","))
    end

    -- 三角铁: 每2回合回复7HP（同玩家）
    if hasInstrument("triangle") then
        if round % 2 == 0 then
            local heal = applyResonance(7)
            effects.triangleHeal = heal
            print("[EnemySI] triangle: heal " .. heal .. " (round " .. round .. ")")
        end
    end

    -- 节拍器(间接): 按怪物等级每回合回血
    if hasInstrument("metronome") then
        local lv = loadout_ and loadout_.level
        local heal = 0
        if lv == "boss" then
            heal = 2
        elseif lv == "elite" then
            heal = 1
        else
            -- 普通怪: 50%概率回1HP
            if SeedManager.Random("battle") < 0.5 then
                heal = 1
            end
        end
        if heal > 0 then
            effects.metronomeHeal = heal
            print("[EnemySI] metronome: heal " .. heal)
        end
    end

    -- 节拍链: 连续未漏拍 (漏拍重置在 SetRhythmResult 中)
    -- 不需要在回合开始做什么

    return effects
end

-- ============================================================================
-- 设置本回合跟拍结果（由 BattleScreen 调用）
-- ============================================================================

--- 设置本回合跟拍结果
---@param failed boolean 整体跟拍失败（miss≥阈值，不能行动）
---@param anyMiss boolean 是否有任何单拍miss（用于节拍链等连击重置）
function Engine.SetRhythmResult(failed, anyMiss)
    setBT("thisRhythmFailed", failed)
    if hasSkill("beat_chain") then
        if anyMiss then
            -- 任何单拍miss → 节拍链累计全部重置
            setBT("beatChainAtk", 0)
            setBT("beatChainDef", 0)
        else
            -- 全部命中 → 每层两次独立50%: 先判定是否生效, 再判定+攻/+防
            local stk = skillStack("beat_chain")
            local atkBonus = getBT("beatChainAtk") or 0
            local defBonus = getBT("beatChainDef") or 0
            for _ = 1, stk do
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
        end
    end
end

-- ============================================================================
-- 伤害计算钩子
-- ============================================================================

--- 计算敌方攻击伤害的加成
---@param baseDmg number
---@param actionType string "attackSmall" | "attackBig"
---@param charge number 敌方当前蓄力
---@param playerAction string|nil 玩家行动
---@return number finalDmg
---@return table modifiers
function Engine.ModifyEnemyDamage(baseDmg, actionType, charge, playerAction)
    local dmg = baseDmg
    local mods = {}

    -- 强音: 奏+3/层, 鸣+5/层
    if hasSkill("forte") then
        local stk = skillStack("forte")
        if actionType == A.ATTACK_SMALL then
            local bonus = 3 * stk
            dmg = dmg + bonus
            table.insert(mods, { name = "强音", value = bonus })
        elseif actionType == A.ATTACK_BIG then
            local bonus = 5 * stk
            dmg = dmg + bonus
            table.insert(mods, { name = "强音", value = bonus })
        end
    end

    -- 重音: 鸣+5/层（同玩家）
    if actionType == A.ATTACK_BIG and hasSkill("accent") then
        local stk = skillStack("accent")
        local bonus = 5 * stk
        dmg = dmg + bonus
        table.insert(mods, { name = "重音", value = bonus })
    end

    -- 拍感: 每隔2回合首攻+4 (模式 1,0,0,1,0,0...)
    if hasSkill("groove") then
        if getBT("grooveBonus") then
            dmg = dmg + 4
            setBT("grooveBonus", false)
            table.insert(mods, { name = "拍感", value = 4 })
        end
    end

    -- 回响: 奏命中蓄力中目标+5
    if actionType == A.ATTACK_SMALL and hasSkill("echo") and playerAction == A.CHARGE then
        dmg = dmg + 5
        table.insert(mods, { name = "回响", value = 5 })
    end

    -- 切分: 交替攻击+7
    if hasSkill("syncopation") then
        local lastAct = getBT("lastAction")
        local isAlternate = (lastAct == A.ATTACK_SMALL and actionType == A.ATTACK_BIG) or
                            (lastAct == A.ATTACK_BIG and actionType == A.ATTACK_SMALL)
        if isAlternate then
            dmg = dmg + 7
            table.insert(mods, { name = "切分", value = 7 })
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

    -- 翻盘: 上回合漏拍后+6
    if getBT("offbeatReady") then
        dmg = dmg + 6
        setBT("offbeatReady", false)
        table.insert(mods, { name = "翻盘", value = 6 })
    end

    -- 节拍链: 连续跟拍成功累计攻击加成
    if hasSkill("beat_chain") then
        local atkBonus = getBT("beatChainAtk") or 0
        if atkBonus > 0 then
            dmg = dmg + atkBonus
            table.insert(mods, { name = "节拍链", value = atkBonus })
        end
    end

    -- 调律电贝斯: 蓄力>=2时+5（同玩家）
    if hasInstrument("tuned_bass") and charge >= 2 then
        dmg = dmg + 5
        table.insert(mods, { name = "调律电贝斯", value = 5 })
    end

    -- 拨片: 奏命中后下次奏+4（同玩家）
    if actionType == A.ATTACK_SMALL and getBT("guitarPickReady") then
        dmg = dmg + 4
        setBT("guitarPickReady", false)
        table.insert(mods, { name = "拨片", value = 4 })
    end

    -- 军鼓追击加成
    local snareBonus = getBT("snareDrumBonus") or 0
    if snareBonus > 0 then
        dmg = dmg + snareBonus
        setBT("snareDrumBonus", 0)
        table.insert(mods, { name = "军鼓", value = snareBonus })
    end

    -- 电音标记(定制电吉他): 可叠加, 攻击时全部消耗, 每层+12
    local scarStacks = getBT("scarMark") or 0
    if scarStacks > 0 then
        local bonus = 12 * scarStacks  -- 敌方镜像使用固定值
        dmg = dmg + bonus
        setBT("scarMark", 0)
        table.insert(mods, { name = "电音标记", value = bonus })
    end

    -- 和弦: 满蓄力鸣x1.3
    if actionType == A.ATTACK_BIG and hasSkill("chord") then
        if charge >= enemyChargeCap_ then
            local bonus = math.floor(dmg * 0.3)
            dmg = dmg + bonus
            table.insert(mods, { name = "和弦", value = bonus })
        end
    end

    -- 终章: HP<=30%时x1.5（需外部传入 enemyHp/maxHp，通过 BT 缓存）
    if hasSkill("finale") then
        local hp = getBT("currentHp") or 999
        local maxHp = getBT("maxHp") or 999
        if hp <= maxHp * 0.30 then
            local bonus = math.floor(dmg * 0.5)
            dmg = dmg + bonus
            table.insert(mods, { name = "终章", value = bonus })
        end
    end

    -- 轮指超级奏: 免蓄力x1.5 (001循环: 触发次不计入下轮计数)
    if actionType == A.ATTACK_SMALL and getBT("tremoloReady") then
        local bonus = math.floor(dmg * 0.5)
        dmg = dmg + bonus
        setBT("tremoloReady", false)
        setBT("tremoloFired", true)
        table.insert(mods, { name = "轮指", value = bonus })
    end

    -- 变奏: 3种不同行动x1.5 (音/奏/鸣/静各算独立类型)
    if hasSkill("variation") then
        local history = getBT("variationHistory") or {}
        if #history >= 2 then
            local actions = {}
            actions[history[#history]] = true
            actions[history[#history - 1]] = true
            actions[actionType] = true
            local typeCount = 0
            for _ in pairs(actions) do typeCount = typeCount + 1 end
            if typeCount >= 3 then
                local bonus = math.floor(dmg * 0.5)
                dmg = dmg + bonus
                table.insert(mods, { name = "变奏", value = bonus })
            end
        end
    end

    -- 即兴增益: 攻击+4/个（同玩家）
    local improvBuffs = getBT("enemyImproviseBuffs") or {}
    for _, buff in ipairs(improvBuffs) do
        if buff == "damage" then
            dmg = dmg + 4
            table.insert(mods, { name = "即兴", value = 4 })
        end
    end

    -- 定制架子鼓(间接): 攻击+15%
    if hasInstrument("custom_drums") then
        local bonus = math.floor(dmg * 0.15)
        dmg = dmg + bonus
        table.insert(mods, { name = "定制架子鼓", value = bonus })
    end

    -- 竖笛(间接): 攻击+15%
    if hasInstrument("recorder") then
        local bonus = math.floor(dmg * 0.15)
        dmg = dmg + bonus
        table.insert(mods, { name = "竖笛", value = bonus })
    end

    -- 共鸣: 蓄力>=2时全局+15% (最后应用)
    dmg = applyResonance(dmg)

    if #mods > 0 then
        local modNames = {}
        for _, m in ipairs(mods) do table.insert(modNames, m.name .. "+" .. m.value) end
        print("[EnemySI] DmgMods: " .. table.concat(modNames, ", ") .. " -> " .. dmg)
    end

    return math.floor(dmg), mods
end

-- ============================================================================
-- 防御计算钩子
-- ============================================================================

--- 计算敌方防御护盾的修正
---@param baseBlock number
---@param consecutiveDefends number
---@return number finalBlock
---@return table modifiers
function Engine.ModifyEnemyDefend(baseBlock, consecutiveDefends)
    local block = baseBlock
    local mods = {}

    -- 弱音: +4/层
    if hasSkill("piano_touch") then
        local stk = skillStack("piano_touch")
        local bonus = 4 * stk
        block = block + bonus
        table.insert(mods, { name = "弱音", value = bonus })
    end

    -- 柔板: 连续静每隔一回合翻倍(第2、4、6...次连续静触发，同玩家)
    if hasSkill("adagio") and consecutiveDefends >= 2 and consecutiveDefends % 2 == 0 then
        local bonus = block
        block = block + bonus
        table.insert(mods, { name = "柔板", value = bonus })
    end

    -- 蓄势: 满蓄力时+8（同玩家）
    if hasSkill("buildup") then
        if enemyCharge_ >= enemyChargeCap_ then
            block = block + 8
            table.insert(mods, { name = "蓄势", value = 8 })
        end
    end

    -- 练习鼓垫: 已改为回合开始自动产生护盾 (见 OnRoundStart)

    -- 休止护盾: 已改为蓄力时自动护盾，不再在防御时附加

    -- 节拍链: 连续跟拍成功累计防御加成
    if hasSkill("beat_chain") then
        local defBonus = getBT("beatChainDef") or 0
        if defBonus > 0 then
            block = block + defBonus
            table.insert(mods, { name = "节拍链", value = defBonus })
        end
    end

    -- 即兴增益: 防御改为自动护盾（在 OnRoundStart 中处理），此处不再加防御

    -- 手风琴: 和声3层释放时+6（同玩家）
    if hasInstrument("accordion") then
        local layers = getBT("harmonyLayers") or 0
        if layers >= 3 then
            block = block + 6
            table.insert(mods, { name = "手风琴", value = 6 })
        end
    end

    -- 破音: 护盾惩罚-4（同玩家）
    if hasSkill("distortion") then
        block = math.max(0, block - 4)
        table.insert(mods, { name = "破音惩罚", value = -4 })
    end

    -- 圆号: 护盾惩罚-4（同玩家）
    if hasInstrument("french_horn") then
        block = math.max(0, block - 4)
        table.insert(mods, { name = "圆号惩罚", value = -4 })
    end

    -- 共鸣: 蓄力>=2时+15%
    block = applyResonance(block)

    if #mods > 0 then
        print("[EnemySI] DefMods: " .. block)
    end

    return math.floor(block), mods
end

-- ============================================================================
-- 蓄力钩子
-- ============================================================================

--- 敌方蓄力时触发
---@param charge number 当前蓄力
---@param cap number 蓄力上限
---@param enemyHp number 当前HP
---@param enemyMaxHp number 最大HP
---@return table effects { healAmount, restHeal, restShield, restTriggered }
function Engine.OnEnemyCharge(charge, cap, enemyHp, enemyMaxHp)
    local effects = {}

    -- 余韵: 蓄力时回复7HP
    if hasSkill("afterglow") then
        local heal = applyResonance(7)
        effects.healAmount = heal
        print("[EnemySI] afterglow: heal " .. heal)
    end

    -- 休止: 蓄力已满时回复19HP + 自动护盾12
    if hasSkill("rest") then
        if charge >= cap then
            local heal = applyResonance(19)
            effects.restHeal = heal
            effects.restAutoShield = applyResonance(12)
            effects.restTriggered = true
            print("[EnemySI] rest: heal " .. heal .. " + autoShield 12")
        end
    end

    -- 口琴(间接): 每隔一回合蓄力翻倍
    if hasInstrument("harmonica") then
        local round = getBT("roundCount") or 1
        if round % 2 == 1 then  -- 奇数回合(1,3,5...)翻倍
            effects.bonusCharge = 1
            print("[EnemySI] harmonica: double charge (round " .. round .. ")")
        end
    end

    return effects
end

-- ============================================================================
-- 蓄力被打断钩子
-- ============================================================================

function Engine.OnEnemyChargeBreak()
    local effects = {}

    -- 坚定: v2.5重设计 → 攻击命中回HP，不再保留蓄力（已移至 OnEnemyAttackHit）

    -- 定制电吉他: 已改为受HP伤害后获得伤痕标记，不再与蓄力打断关联

    return effects
end

-- ============================================================================
-- 攻击命中后钩子
-- ============================================================================

--- 敌方攻击命中后(非被完全防御)
---@param actionType string
---@param playerAction string|nil
---@return table effects
function Engine.OnEnemyAttackHit(actionType, playerAction)
    local effects = {}

    -- 跳音: 0101交替 — 奏命中后 toggle staccatoReady
    if actionType == A.ATTACK_SMALL and hasSkill("staccato") then
        local wasFree = getBT("staccatoFreeUsed")
        if wasFree then
            setBT("staccatoReady", false)  -- 刚免费用过，下次要付费
        else
            setBT("staccatoReady", true)   -- 刚付费用过，下次免费
        end
    else
        setBT("staccatoReady", false)
    end

    -- 轮指: 奏命中累计2次后超级奏（同玩家，001循环: 触发次不计入下轮计数）
    if actionType == A.ATTACK_SMALL and hasSkill("tremolo") then
        if getBT("tremoloFired") then
            setBT("tremoloFired", false)
        else
            local count = (getBT("attackSmallHitCount") or 0) + 1
            setBT("attackSmallHitCount", count)
            if count >= 2 then
                setBT("tremoloReady", true)
                setBT("attackSmallHitCount", 0)
                effects.tremoloCharged = true
                print("[EnemySI] tremolo charged!")
            end
        end
    end

    -- 拨片: 奏命中后标记
    if actionType == A.ATTACK_SMALL and hasInstrument("guitar_pick") then
        setBT("guitarPickReady", true)
    end

    -- 木吉他: 12%概率回复12HP
    if hasInstrument("acoustic_guitar") then
        if SeedManager.Random("battle") < 0.12 then
            effects.guitarHeal = 12
            print("[EnemySI] acoustic_guitar: heal 12")
        end
    end

    -- 效果器踏板: 鸣命中50%禁用玩家攻击（同玩家：禁用攻击）
    if actionType == A.ATTACK_BIG and hasInstrument("effects_pedal") then
        if SeedManager.Random("battle") < 0.5 then
            effects.playerAttackDisabled = true
            print("[EnemySI] effects_pedal: player attack disabled!")
        end
    end

    -- 军鼓: 攻击蓄力中的玩家时下回合+10（同玩家）
    if playerAction == A.CHARGE and hasInstrument("snare_drum") then
        setBT("snareDrumBonus", 10)
        effects.snareDrumBonus = 10
        print("[EnemySI] snare_drum: next +10")
    end

    -- 坚定: 攻击命中回复4HP（同玩家 v2.5 重设计）
    if hasSkill("fermata") then
        local heal = applyResonance(4)
        effects.fermataHeal = heal
        print("[EnemySI] fermata: attack hit heal " .. heal)
    end

    return effects
end

--- 敌方攻击被防御
function Engine.OnEnemyAttackBlocked(actionType)
    setBT("staccatoReady", false)
end

-- ============================================================================
-- 防御成功钩子
-- ============================================================================

--- 敌方防御成功(玩家攻击被敌方护盾吸收)
---@param rawDmg number 玩家原始伤害
---@param enemyHp number
---@param enemyMaxHp number
---@return table effects { healAmount, counterDmg, stealCharge }
function Engine.OnEnemyDefendSuccess(rawDmg, enemyHp, enemyMaxHp)
    local effects = {}
    local counterDmg = 0

    -- 泛音: 防御成功回复9HP
    if hasSkill("harmonics") then
        local heal = applyResonance(9)
        effects.healAmount = (effects.healAmount or 0) + heal
        print("[EnemySI] harmonics: heal " .. heal)
    end

    -- 对位: 反弹50%
    if hasSkill("counterpoint") then
        counterDmg = counterDmg + math.floor(rawDmg * 0.5)
    end

    -- 定制话筒: 反弹8 + 偷1蓄力
    if hasInstrument("custom_mic") then
        counterDmg = counterDmg + 8
        effects.stealCharge = 1
        print("[EnemySI] custom_mic: counter 8 + steal 1 charge")
    end

    if counterDmg > 0 then
        effects.counterDmg = counterDmg
        print("[EnemySI] counter damage: " .. counterDmg)
    end

    -- 手风琴: 和声3层释放回复28HP
    if hasInstrument("accordion") then
        local layers = getBT("harmonyLayers") or 0
        if layers >= 3 then
            local heal = applyResonance(28)
            effects.healAmount = (effects.healAmount or 0) + heal
            setBT("harmonyLayers", 0)
            print("[EnemySI] accordion: heal " .. heal)
        end
    end

    return effects
end

-- ============================================================================
-- 回合结算后钩子
-- ============================================================================

function Engine.OnRoundEnd(enemyAction, playerAction, enemyTookDamage)
    local effects = {}

    -- 记录上一回合行动
    setBT("lastAction", enemyAction)

    -- 变奏: 追踪最近3回合行动 (跟拍失败时清空历史, 重新计数)
    if hasSkill("variation") then
        if enemyAction then
            local history = getBT("variationHistory") or {}
            table.insert(history, enemyAction)
            if #history > 3 then
                table.remove(history, 1)
            end
            setBT("variationHistory", history)
        else
            setBT("variationHistory", {})
        end
    end

    -- 手风琴: 连续未受伤计数
    if hasInstrument("accordion") then
        if enemyTookDamage then
            setBT("consecutiveNoHit", 0)
            setBT("harmonyLayers", 0)
        else
            local noHit = (getBT("consecutiveNoHit") or 0) + 1
            setBT("consecutiveNoHit", noHit)
            local layers = (getBT("harmonyLayers") or 0) + 1
            setBT("harmonyLayers", math.min(3, layers))
            if layers >= 3 then
                effects.harmonyReady = true
            end
        end
    end

    -- (拍感已移至 OnRoundStart 基于回合计数触发)

    -- 敌方防御禁用标记每回合重置（由外部管理 playerDefenseDisabled）

    return effects
end

-- ============================================================================
-- 蓄力消耗修正
-- ============================================================================

--- 检查敌方本次攻击是否免蓄力消耗
function Engine.IsFreeAttack(actionType)
    -- 跳音: 0101交替模式
    if actionType == A.ATTACK_SMALL and hasSkill("staccato") then
        local lastAction = getBT("lastAction")
        if lastAction == A.ATTACK_SMALL and getBT("staccatoReady") then
            setBT("staccatoFreeUsed", true)
            return true
        end
    end
    setBT("staccatoFreeUsed", false)

    -- 轮指超级奏
    if actionType == A.ATTACK_SMALL and getBT("tremoloReady") then
        return true
    end

    return false
end

--- 获取鸣的蓄力消耗 (Flying V)
function Engine.GetAttackBigCost()
    if hasInstrument("legendary_flying_v") then
        return 1
    end
    return 2
end

--- 获取鸣的蓄力加成系数 (Flying V)
function Engine.GetAttackBigBonus()
    if hasInstrument("legendary_flying_v") then
        return 2
    end
    return nil  -- nil = 使用默认 enemyData.bonusBig
end

-- ============================================================================
-- 破音: 无视防御判定
-- ============================================================================

function Engine.CheckDistortionPierce()
    if hasSkill("distortion") then
        return SeedManager.Random("battle") < 0.50
    end
    return false
end

-- ============================================================================
-- 幽灵风格: 查询是否持有
-- ============================================================================

--- 检查敌方是否拥有幽灵风格技艺
---@return boolean
function Engine.HasGhostStyle()
    return hasSkill("ghost_style")
end

-- ============================================================================
-- 合成器键盘: 互蓄偷取 (敌方侧)
-- ============================================================================

function Engine.CheckSynthKeyboardSteal(enemyAction, playerAction)
    if not hasInstrument("synth_keyboard") then return false end
    if enemyAction == A.CHARGE and playerAction == A.CHARGE then
        local chance = 0.44  -- 同玩家 stealChance
        return SeedManager.Random("battle") < chance
    end
    return false
end

-- ============================================================================
-- 双颈吉他: 蓄力未满时双倍行动
-- ============================================================================

function Engine.CheckDoubleNeck(charge, cap)
    if not hasInstrument("double_neck") then return false end
    return charge < cap
end

-- ============================================================================
-- 缓存 HP 信息（供终章等效果使用）
-- ============================================================================

function Engine.UpdateHpCache(hp, maxHp)
    setBT("currentHp", hp)
    setBT("maxHp", maxHp)
end

return Engine

