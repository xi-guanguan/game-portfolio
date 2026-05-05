-- ============================================================================
-- GameRun - 单局运行时数据
-- 管理一局游戏中的所有状态：节奏感(HP)、金币、技艺、乐器、地图进度等
-- v3: 技艺叠加管理 + 乐器唯一性 + 蓄力/节奏感(HP)上限动态管理
--     + 乐器获取钩子 + 扩展战斗追踪变量
-- ============================================================================

local SkillData = require("data.SkillData")
local SeedManager = require("core.SeedManager")
local EnemyLoadoutGen = require("battle.EnemyLoadoutGenerator")
local CodexUnlock = require("core.CodexUnlock")

local GameRun = {}

local state_ = {}
local battleTracking_ = {}

--- 初始化新一局
function GameRun.Init()
    -- 初始化种子随机系统
    local seed = SeedManager.NewRun()

    state_ = {
        -- 种子
        seed = seed,
        -- 玩家状态
        playerHp = 200,
        maxPlayerHp = 200,
        gold = 88,
        charge = 0,           -- 蓄力层数

        -- 技艺列表: { [skillId] = stackCount }
        skills = {},
        -- 技艺顺序记录 (用于 UI 展示顺序)
        skillOrder = {},

        -- 乐器列表: { [relicId] = true } (唯一, 无上限)
        relics = { electric_guitar = true },  -- 初始自带电吉他
        -- 乐器顺序记录
        relicOrder = { "electric_guitar" },

        -- 运行级变量 (整局保持)
        chargeCap = 3,            -- 蓄力上限 (增幅/圆号+1)
        distortionPenalty = 0,    -- 破音护盾惩罚 (永久-4)
        frenchHornPenalty = 0,    -- 圆号护盾惩罚 (永久-4)
        pipeOrganActive = false,  -- 管风琴激活 (跟拍窗口-15%)
        customDrumsGrowth = 0,    -- 定制架子鼓局外成长层数 (跨战斗永久+1攻)

        -- 地图进度
        currentLayer = 0,
        currentNode = nil,
        mapData = nil,

        -- 已触发的事件ID列表（唯一性控制）
        usedEvents = {},

        -- 十二律系统（技艺槽位上限）
        skillSlotCap = 12,              -- 技艺槽位上限（默认12）
        enableSkillSlotCap = true,      -- 是否启用槽位上限（默认启用，十二律系统核心）

        -- 基本功（录音房练习获得，独立乘区）
        fundamentalAtk = 0,   -- 基本功攻击加成
        fundamentalDef = 0,   -- 基本功防御加成

        -- 统计
        battlesWon = 0,
        totalDamageDealt = 0,

        -- Boss 装备（局初预生成，供学长情报 + Boss战复用）
        bossLoadout = nil,
    }

    -- 清空精英装备历史（每局重置）
    EnemyLoadoutGen.ClearEliteHistory()

    -- 预生成 Boss 装备方案（种子已初始化，确保确定性）
    state_.bossLoadout = EnemyLoadoutGen.Generate("school_champion")
    print("[GameRun] Boss loadout pre-generated: "
        .. #state_.bossLoadout.skills .. " skills, "
        .. #state_.bossLoadout.instruments .. " instruments")
end

--- 获取状态值
---@param key string
---@return any
function GameRun.Get(key)
    return state_[key]
end

--- 设置状态值
---@param key string
---@param value any
function GameRun.Set(key, value)
    state_[key] = value
end

--- 修改节奏感(HP)
---@param amount number 正数恢复，负数扣除
---@return number actualChange
function GameRun.ChangeHp(amount)
    local oldHp = state_.playerHp
    state_.playerHp = math.max(0, math.min(state_.maxPlayerHp, state_.playerHp + amount))
    return state_.playerHp - oldHp
end

--- 修改金币
---@param amount number
function GameRun.ChangeGold(amount)
    state_.gold = math.max(0, state_.gold + amount)
end

-- ============================================================================
-- 蓄力上限 / 节奏感(HP)上限 动态管理
-- ============================================================================

--- 修改蓄力上限
---@param delta number 正数增加, 负数减少
---@return number newCap 修改后的蓄力上限
function GameRun.ChangeChargeCap(delta)
    state_.chargeCap = math.max(1, state_.chargeCap + delta)
    -- 如果当前蓄力超过新上限, 截断
    if state_.charge > state_.chargeCap then
        state_.charge = state_.chargeCap
    end
    return state_.chargeCap
end

--- 修改节奏感(HP)上限 (同时回复等量节奏感(HP))
---@param delta number 正数增加, 负数减少
---@return number newMaxHp 修改后的节奏感(HP)上限
function GameRun.ChangeMaxHp(delta)
    state_.maxPlayerHp = math.max(1, state_.maxPlayerHp + delta)
    -- 增加上限时同时回复等量节奏感(HP)
    if delta > 0 then
        state_.playerHp = math.min(state_.maxPlayerHp, state_.playerHp + delta)
    end
    -- 减少上限时如果当前节奏感(HP)超限则截断
    if state_.playerHp > state_.maxPlayerHp then
        state_.playerHp = state_.maxPlayerHp
    end
    return state_.maxPlayerHp
end

-- ============================================================================
-- 十二律系统（技艺槽位上限）
-- ============================================================================

--- 获取技艺槽位上限
---@return number
function GameRun.GetSkillSlotCap()
    return state_.skillSlotCap or 12
end

--- 修改技艺槽位上限
---@param delta number 正数增加, 负数减少
---@return number newCap 修改后的上限
function GameRun.ChangeSkillSlotCap(delta)
    state_.skillSlotCap = math.max(1, (state_.skillSlotCap or 12) + delta)
    return state_.skillSlotCap
end

--- 设置是否启用槽位上限
---@param enabled boolean
function GameRun.SetSkillSlotCapEnabled(enabled)
    state_.enableSkillSlotCap = enabled == true
end

--- 查询是否启用槽位上限
---@return boolean
function GameRun.IsSkillSlotCapEnabled()
    return state_.enableSkillSlotCap == true
end

-- ============================================================================
-- 基本功管理（录音房练习获得）
-- ============================================================================

--- 增加基本功攻击
---@param val number
function GameRun.AddFundamentalAtk(val)
    state_.fundamentalAtk = (state_.fundamentalAtk or 0) + val
end

--- 增加基本功防御
---@param val number
function GameRun.AddFundamentalDef(val)
    state_.fundamentalDef = (state_.fundamentalDef or 0) + val
end

--- 获取基本功攻击加成
---@return number
function GameRun.GetFundamentalAtk()
    return state_.fundamentalAtk or 0
end

--- 获取基本功防御加成
---@return number
function GameRun.GetFundamentalDef()
    return state_.fundamentalDef or 0
end

--- 获取当前蓄力上限
---@return number
function GameRun.GetChargeCap()
    return state_.chargeCap or 3
end

--- 获取总护盾惩罚 (破音 + 圆号)
---@return number
function GameRun.GetShieldPenalty()
    return (state_.distortionPenalty or 0) + (state_.frenchHornPenalty or 0)
end

--- 获取破音护盾惩罚
---@return number
function GameRun.GetDistortionPenalty()
    return state_.distortionPenalty or 0
end

--- 获取圆号护盾惩罚
---@return number
function GameRun.GetFrenchHornPenalty()
    return state_.frenchHornPenalty or 0
end

--- 管风琴是否激活 (跟拍窗口-15%)
---@return boolean
function GameRun.IsPipeOrganActive()
    return state_.pipeOrganActive == true
end

-- ============================================================================
-- 十二律抽取算法（每场战斗开始时调用）
-- ============================================================================

--- Fisher-Yates shuffle（使用 SeedManager BATTLE 流，确定性）
---@param arr table 原地打乱
local function seedShuffle(arr)
    for i = #arr, 2, -1 do
        local j = SeedManager.Random(SeedManager.BATTLE, 1, i)
        arr[i], arr[j] = arr[j], arr[i]
    end
end

--- 抽取本场战斗激活的技艺，结果写入 battleTracking_.activeSkills
--- 规则:
---   1. enableSkillSlotCap == false → 全量激活
---   2. 基调(keynote)技艺不占槽位，全部激活
---   3. 钉选(pinned)技艺优先入选
---   4. 剩余槽位从普通技艺中随机抽取
---   5. 使用 SeedManager.BATTLE 流做确定性 shuffle
---   6. 每次抽取前重置 BATTLE 流（subSeed = currentLayer），
---      确保同一层重开结果一致，不同层结果不同
function GameRun.DrawActiveSkills()
    -- 重置 BATTLE 流，确保确定性抽取（同一层重开 = 同一结果）
    local layerSeed = (state_.seed or 0) + (state_.currentLayer or 0) * 7919
    SeedManager.ResetStream(SeedManager.BATTLE, layerSeed)
    local active = {}

    -- 未启用槽位上限 → 全量激活
    if not GameRun.IsSkillSlotCapEnabled() then
        for id, stack in pairs(state_.skills) do
            if stack > 0 then
                active[id] = stack
            end
        end
        battleTracking_.activeSkills = active
        print("[十二律] 未启用槽位上限，全量激活 " .. GameRun._countTable(active) .. " 种技艺")
        return
    end

    local cap = GameRun.GetSkillSlotCap()

    -- 分类：基调 / 钉选 / 普通
    local keynotes = {}   -- { {id, stack}, ... }
    local pinned = {}     -- { {id, stack}, ... }
    local normals = {}    -- { {id, stack}, ... }

    for _, skillId in ipairs(state_.skillOrder) do
        local stack = state_.skills[skillId]
        if stack and stack > 0 then
            local def = SkillData.Get(skillId)
            if def then
                if def.keynote then
                    table.insert(keynotes, { id = skillId, stack = stack })
                elseif def.pinned then
                    table.insert(pinned, { id = skillId, stack = stack })
                else
                    table.insert(normals, { id = skillId, stack = stack })
                end
            end
        end
    end

    -- 基调全部激活（不占槽位）
    for _, entry in ipairs(keynotes) do
        active[entry.id] = entry.stack
    end

    local slotsLeft = cap

    -- 钉选处理
    if #pinned <= slotsLeft then
        -- 钉选全部入选
        for _, entry in ipairs(pinned) do
            active[entry.id] = entry.stack
        end
        slotsLeft = slotsLeft - #pinned

        -- 普通技艺 shuffle 后取前 N
        seedShuffle(normals)
        for i = 1, math.min(slotsLeft, #normals) do
            active[normals[i].id] = normals[i].stack
        end
    else
        -- 钉选太多，超过槽位 → 钉选之间 shuffle 取 cap 个
        seedShuffle(pinned)
        for i = 1, math.min(cap, #pinned) do
            active[pinned[i].id] = pinned[i].stack
        end
        -- 普通技艺全部落选
    end

    battleTracking_.activeSkills = active

    local keynoteCount = #keynotes
    local activeCount = GameRun._countTable(active)
    local normalTotal = #pinned + #normals
    print(string.format("[十二律] 抽取完成: %d基调 + %d槽位激活 / %d非基调总数 (上限%d) | 总技艺%d种",
        keynoteCount, activeCount - keynoteCount,
        normalTotal, cap,
        GameRun._countTable(state_.skills)))
    -- 逐个输出激活技艺（调试用）
    for id, stack in pairs(active) do
        local def = SkillData.Get(id)
        local tag = (def and def.keynote) and "[基调]" or ""
        print(string.format("  → %s x%d %s", id, stack, tag))
    end
end

--- 查询本场战斗是否激活了某技艺
---@param skillId string
---@return boolean
function GameRun.HasActiveSkill(skillId)
    local active = battleTracking_.activeSkills
    if not active then
        -- fallback: 未执行 Draw 时先尝试即时抽取
        print("[十二律] ⚠️ HasActiveSkill fallback — 执行即时 DrawActiveSkills")
        GameRun.DrawActiveSkills()
        active = battleTracking_.activeSkills
        if not active then return GameRun.HasSkill(skillId) end
    end
    return (active[skillId] or 0) > 0
end

--- 获取本场战斗某技艺的激活层数
---@param skillId string
---@return number
function GameRun.GetActiveSkillStack(skillId)
    local active = battleTracking_.activeSkills
    if not active then
        print("[十二律] ⚠️ GetActiveSkillStack fallback — 执行即时 DrawActiveSkills")
        GameRun.DrawActiveSkills()
        active = battleTracking_.activeSkills
        if not active then return GameRun.GetSkillStack(skillId) end
    end
    return active[skillId] or 0
end

--- 获取本场战斗所有激活技艺（供 UI 展示）
---@return table[] { id, name, description, tier, keynote, stack, icon }
function GameRun.GetActiveSkills()
    local active = battleTracking_.activeSkills
    if not active then
        -- 未执行过 Draw，先尝试即时抽取
        print("[十二律] ⚠️ WARNING: GetActiveSkills — activeSkills 为 nil，执行即时 DrawActiveSkills")
        GameRun.DrawActiveSkills()
        active = battleTracking_.activeSkills
    end
    if not active then
        -- 即时抽取也失败了，紧急限流
        print("[十二律] ⚠️ CRITICAL: DrawActiveSkills 执行后仍为 nil，执行紧急限流")
        local all = GameRun.GetSkills()
        if not GameRun.IsSkillSlotCapEnabled() then
            return all
        end
        local cap = GameRun.GetSkillSlotCap()
        local keynotes, normals = {}, {}
        for _, s in ipairs(all) do
            if s.keynote then
                table.insert(keynotes, s)
            else
                table.insert(normals, s)
            end
        end
        local result = {}
        for _, s in ipairs(keynotes) do table.insert(result, s) end
        for i = 1, math.min(cap, #normals) do table.insert(result, normals[i]) end
        print(string.format("[十二律] 紧急限流结果: %d基调 + %d非基调 (上限%d)", #keynotes, math.min(cap, #normals), cap))
        return result
    end
    local result = {}
    for _, skillId in ipairs(state_.skillOrder) do
        if active[skillId] and active[skillId] > 0 then
            local def = SkillData.Get(skillId)
            if def then
                table.insert(result, {
                    id = skillId,
                    name = def.name,
                    description = def.description,
                    tier = def.tier,
                    keynote = def.keynote or false,
                    stack = active[skillId],
                    icon = def.icon,
                })
            end
        end
    end
    return result
end

--- 内部辅助: 计算表中值 > 0 的键数量
---@param t table
---@return number
function GameRun._countTable(t)
    local n = 0
    for _, v in pairs(t) do
        if type(v) == "number" and v > 0 then
            n = n + 1
        end
    end
    return n
end

-- ============================================================================
-- 技艺管理 (支持叠加)
-- ============================================================================

--- 添加技艺 (自动处理叠加逻辑)
---@param skillId string 技艺 ID
---@return boolean success
---@return string|nil reason 失败原因
function GameRun.AddSkill(skillId)
    local def = SkillData.Get(skillId)
    if not def then
        return false, "unknown_skill"
    end

    local currentStack = state_.skills[skillId] or 0

    if currentStack == 0 then
        -- 首次获取
        state_.skills[skillId] = 1
        table.insert(state_.skillOrder, skillId)
        -- 图鉴解锁记录
        CodexUnlock.UnlockSkill(skillId)
        -- 特殊效果: 获取时触发
        GameRun._OnSkillAcquired(skillId)
        return true, nil
    end

    -- 已持有, 检查是否可叠加
    local canStack, maxStack = SkillData.IsStackable(skillId)
    if not canStack then
        return false, "not_stackable"
    end
    if maxStack > 0 and currentStack >= maxStack then
        return false, "max_stack"
    end

    state_.skills[skillId] = currentStack + 1
    -- 叠加时也触发获取效果 (如 vitality 每次叠加都不应该触发, 但它不可叠加)
    return true, nil
end

--- 获取技艺叠加层数
---@param skillId string
---@return number 层数 (0=未持有)
function GameRun.GetSkillStack(skillId)
    return state_.skills[skillId] or 0
end

--- 检查是否拥有某技艺
---@param skillId string
---@return boolean
function GameRun.HasSkill(skillId)
    return (state_.skills[skillId] or 0) > 0
end

--- 获取所有技艺 (按获取顺序, 用于 UI)
---@return table[] { id, name, description, tier, keynote, stack }
function GameRun.GetSkills()
    local result = {}
    for _, skillId in ipairs(state_.skillOrder) do
        local def = SkillData.Get(skillId)
        if def and state_.skills[skillId] and state_.skills[skillId] > 0 then
            table.insert(result, {
                id = skillId,
                name = def.name,
                description = def.description,
                tier = def.tier,
                keynote = def.keynote or false,
                stack = state_.skills[skillId],
                icon = def.icon,
            })
        end
    end
    return result
end

--- 获取技艺原始表 (供引擎直接访问)
---@return table { [skillId] = stackCount }
function GameRun.GetSkillsRaw()
    return state_.skills
end

--- 技艺获取时的特殊效果
---@param skillId string
function GameRun._OnSkillAcquired(skillId)
    if skillId == "overdrive" then
        -- 增幅: 蓄力上限+1 (v2.1 移除自伤, 纯增益)
        GameRun.ChangeChargeCap(1)
    elseif skillId == "distortion" then
        -- 破音: 护盾永久-4
        state_.distortionPenalty = state_.distortionPenalty + 4
    elseif skillId == "vitality" then
        -- 强健: 节奏感(HP)上限+12, 立即回复12节奏感(HP)
        GameRun.ChangeMaxHp(12)
    end
end

-- ============================================================================
-- 调音（技艺移除）
-- ============================================================================

--- 移除技艺（调音操作，叠奏整组移除）
---@param skillId string 技艺 ID
---@return boolean success
---@return string|nil reason 失败原因
function GameRun.RemoveSkill(skillId)
    local stack = state_.skills[skillId]
    if not stack or stack <= 0 then
        return false, "not_owned"
    end

    local def = SkillData.Get(skillId)
    if def and def.eternal then
        return false, "eternal"
    end

    -- 整组移除（叠奏层数全清）
    state_.skills[skillId] = nil

    -- 从顺序表中移除
    for i = #state_.skillOrder, 1, -1 do
        if state_.skillOrder[i] == skillId then
            table.remove(state_.skillOrder, i)
            break
        end
    end

    -- 反转获取时的效果
    GameRun._OnSkillRemoved(skillId)

    print(string.format("[调音] 移除技艺: %s (原层数 %d)", skillId, stack))
    return true, nil
end

--- 技艺移除时的反转效果
---@param skillId string
function GameRun._OnSkillRemoved(skillId)
    if skillId == "overdrive" then
        -- 增幅: 蓄力上限-1
        GameRun.ChangeChargeCap(-1)
    elseif skillId == "distortion" then
        -- 破音: 反转护盾惩罚
        state_.distortionPenalty = math.max(0, state_.distortionPenalty - 4)
    elseif skillId == "vitality" then
        -- 强健: 节奏感(HP)上限-12（不低于1）
        GameRun.ChangeMaxHp(-12)
    end
end

--- 获取当前调音价格（按持有技艺总数阶梯定价）
---@return number price 金币花费
function GameRun.GetTuningPrice()
    local count = #state_.skillOrder
    if count <= 6 then
        return 25
    elseif count <= 11 then
        return 50
    elseif count <= 15 then
        return 75
    else
        return 100
    end
end

-- ============================================================================
-- 乐器管理 (唯一, 无上限)
-- ============================================================================

--- 添加乐器 (唯一性检查, 无数量上限)
---@param relicId string 乐器 ID
---@return boolean success
---@return string|nil reason
function GameRun.AddRelic(relicId)
    if state_.relics[relicId] then
        return false, "already_owned"
    end
    state_.relics[relicId] = true
    table.insert(state_.relicOrder, relicId)
    -- 图鉴解锁记录
    CodexUnlock.UnlockInstrument(relicId)
    -- 乐器获取时触发特殊效果
    GameRun._OnRelicAcquired(relicId)
    return true, nil
end

--- 乐器获取时的特殊效果
---@param relicId string
function GameRun._OnRelicAcquired(relicId)
    if relicId == "cello" then
        -- 大提琴: 节奏感(HP)上限+14, 立即回复14节奏感(HP)
        local InstrumentData = require("data.InstrumentData")
        local def = InstrumentData.Get("cello")
        local gain = (def and def.params and def.params.maxHpGain) and def.params.maxHpGain.value or 14
        GameRun.ChangeMaxHp(gain)
    elseif relicId == "french_horn" then
        -- 圆号: 蓄力上限+2, 护盾永久-4
        local InstrumentData = require("data.InstrumentData")
        local def = InstrumentData.Get("french_horn")
        local capBonus = (def and def.params and def.params.chargeCapBonus) and def.params.chargeCapBonus.value or 2
        local penalty = (def and def.params and def.params.shieldPenalty) and def.params.shieldPenalty.value or 4
        GameRun.ChangeChargeCap(capBonus)
        state_.frenchHornPenalty = penalty
    elseif relicId == "pipe_organ" then
        -- 管风琴: 节奏感(HP)上限+21, 立即回复21节奏感(HP), 跟拍窗口-15%
        local InstrumentData = require("data.InstrumentData")
        local def = InstrumentData.Get("pipe_organ")
        local gain = (def and def.params and def.params.maxHpGain) and def.params.maxHpGain.value or 21
        GameRun.ChangeMaxHp(gain)
        state_.pipeOrganActive = true
    end
end

--- 获取所有乐器 (按获取顺序, 用于 UI)
---@return table[]
function GameRun.GetRelics()
    local InstrumentData = require("data.InstrumentData")
    local result = {}
    for _, relicId in ipairs(state_.relicOrder) do
        if state_.relics[relicId] then
            local def = InstrumentData.Get(relicId)
            if def then
                table.insert(result, {
                    id = relicId,
                    name = def.name,
                    description = def.description,
                    tier = def.tier,
                    icon = def.icon,
                })
            end
        end
    end
    return result
end

--- 检查是否拥有某乐器
---@param relicId string
---@return boolean
function GameRun.HasRelic(relicId)
    return state_.relics[relicId] == true
end

--- 获取乐器原始表
---@return table { [relicId] = true }
function GameRun.GetRelicsRaw()
    return state_.relics
end

-- ============================================================================
-- 战斗追踪变量 (每场战斗重置)
-- ============================================================================

--- 重置战斗追踪变量 (每场战斗开始时调用)
function GameRun.ResetBattleTracking()
    battleTracking_ = {
        lastAction = nil,                -- 上一回合行动类型
        lastAttackHit = false,           -- 上一回合奏是否命中(非被防御)
        lastRhythmResult = nil,          -- 上一回合跟拍结果 (true/false/nil)
        lastRhythmCombo = 0,             -- 上一回合跟拍命中数
        roundCount = 0,                  -- 当前回合数
        consecutiveNoHit = 0,            -- 连续未受伤回合数 (手风琴)
        attackSmallHitCount = 0,         -- 奏命中累计次数 (轮指)
        crescendoBonus = 0,              -- 渐强累计加成
        drumsPerfectCombo = 0,           -- 定制架子鼓PERFECT连击计数 (累计20触发+1成长)
        scarMark = 0,                    -- 电音标记层数 (定制电吉他: HP降低+1层, 攻击时全部消耗, 每层+5)
        playerLostHp = false,            -- 本回合玩家是否实际损失HP (护盾吸收不算)
        harmonyLayers = 0,               -- 和声层数 (手风琴)
        cleanNoteMark = false,           -- 清音标记 (三角铁)
        cleanNoteTimer = 0,              -- 清音计时回合数
        syncopationReady = false,        -- 切分就绪标记
        variationHistory = {},           -- 最近3回合行动记录
        staccatoReady = false,           -- 跳音就绪标记
        grooveBonus = false,             -- 拍感加成 (本回合首攻+7)
        offbeatReady = false,            -- 翻盘就绪标记
        tremoloReady = false,            -- 轮指超级奏就绪
        tremoloFired = false,            -- 轮指本次已触发(001循环跳过计数用)
        enemyAttackDisabled = false,     -- 敌方攻击禁用 (效果器踏板)
        snareDrumBonus = 0,              -- 军鼓追击加成
        harmonicaDoubleCharge = false,   -- 口琴双蓄力

        improviseBuffs = {},             -- 即兴随机增益列表

        -- 十二律系统
        activeSkills = nil,              -- 本场战斗激活的技艺 { [skillId] = stackCount }（DrawActiveSkills 填充）

        -- v2.1 新增 (v2.2: 拆分为攻/防双计数)
        beatChainAtk = 0,                -- 节拍链攻击加成累计
        beatChainDef = 0,                -- 节拍链防御加成累计
        guitarPickReady = false,         -- 拨片标记 (奏命中后下次奏+3)
        -- restShieldBonus 已废弃: 休止改为蓄力时自动护盾

        -- 钢琴双行动
        pianoAction1 = nil,              -- 钢琴第1个行动
        pianoAction2 = nil,              -- 钢琴第2个行动
    }
end

--- 获取战斗追踪变量
---@param key string
---@return any
function GameRun.GetBT(key)
    return battleTracking_[key]
end

--- 设置战斗追踪变量
---@param key string
---@param value any
function GameRun.SetBT(key, value)
    battleTracking_[key] = value
end

--- 获取完整战斗追踪表 (只读用途)
---@return table
function GameRun.GetBattleTracking()
    return battleTracking_
end

-- ============================================================================
-- 通用
-- ============================================================================

--- 获取预生成的 Boss 装备方案
---@return table|nil loadout { skills = {...}, instruments = {...} }
function GameRun.GetBossLoadout()
    return state_.bossLoadout
end

--- 玩家是否存活
---@return boolean
function GameRun.IsAlive()
    return state_.playerHp > 0
end

--- 获取完整状态（只读用途）
---@return table
function GameRun.GetState()
    return state_
end

-- ============================================================================
-- 节点完成标记（供节点界面在选择后立即调用，防止保存退出时遗漏）
-- ============================================================================

--- 标记地图节点为已完成，直接更新 GameRun 状态
--- 这样即使玩家保存退出而不返回地图，节点也不会被重复进入
---@param nodeId string 节点ID
---@param nodeLayer number 节点所在层级
function GameRun.MarkNodeCompleted(nodeId, nodeLayer)
    if not nodeId then return end
    -- 跳过开发者模式虚拟节点（dev_xxx 不在真实地图 edges 中，写入 chosenPath 会导致地图卡死）
    if type(nodeId) == "string" and nodeId:sub(1, 4) == "dev_" then
        print("[GameRun] Skipping dev mode node: " .. nodeId)
        return
    end
    local completed = state_.completedNodes or {}
    if completed[nodeId] then return end  -- 已标记，跳过
    completed[nodeId] = true
    state_.completedNodes = completed

    local path = state_.chosenPath or {}
    table.insert(path, nodeId)
    state_.chosenPath = path

    if nodeLayer then
        state_.currentLayer = nodeLayer + 1
    end

    -- 清除缓存的战斗数据
    state_.pendingBattle = nil

    print("[GameRun] Node marked completed: " .. nodeId .. (nodeLayer and (", layer→" .. (nodeLayer + 1)) or ""))
end

-- ============================================================================
-- 快照机制 (战斗重开用)
-- ============================================================================

local snapshot_ = nil
local snapshotStreamStates_ = nil

--- 深拷贝一个table (支持嵌套)
---@param orig table
---@return table
local function DeepCopy(orig)
    if type(orig) ~= "table" then return orig end
    local copy = {}
    for k, v in pairs(orig) do
        copy[k] = DeepCopy(v)
    end
    return copy
end

--- 创建当前状态快照 (战斗开始前调用)
function GameRun.CreateSnapshot()
    -- 同步精英历史到 state_ 以便快照捕获
    state_.eliteHistory = DeepCopy(EnemyLoadoutGen.GetEliteHistory())
    snapshot_ = DeepCopy(state_)
    snapshotStreamStates_ = SeedManager.GetStreamStates()
    print("[GameRun] Snapshot created")
end

--- 恢复到快照状态 (战斗重开时调用, 替代 Init)
---@return boolean success 是否有快照可恢复
function GameRun.RestoreSnapshot()
    if not snapshot_ then
        print("[GameRun] No snapshot to restore, fallback to Init")
        GameRun.Init()
        return false
    end
    state_ = DeepCopy(snapshot_)
    -- 恢复所有随机流状态
    if snapshotStreamStates_ then
        SeedManager.RestoreState(state_.seed, snapshotStreamStates_)
    end
    -- 恢复精英历史（快照中记录的精英历史）
    EnemyLoadoutGen.SetEliteHistory(state_.eliteHistory or {})
    print("[GameRun] Snapshot restored")
    return true
end

--- 清除快照
function GameRun.ClearSnapshot()
    snapshot_ = nil
end

--- 是否有快照
---@return boolean
function GameRun.HasSnapshot()
    return snapshot_ ~= nil
end

-- ============================================================================
-- 序列化/反序列化 (存档用)
-- ============================================================================

--- 序列化当前状态为可存储的table
---@return table
function GameRun.SerializeState()
    local data = DeepCopy(state_)
    -- 保存所有随机流状态
    data.seedStreamStates = SeedManager.GetStreamStates()
    return data
end

--- 从存档数据恢复状态
---@param data table 之前SerializeState()返回的数据
function GameRun.RestoreState(data)
    if not data then return end
    -- 提取并移除种子恢复用的额外字段
    local streamStates = data.seedStreamStates
    local seed = data.seed
    state_ = DeepCopy(data)
    state_.seedStreamStates = nil  -- 运行时状态不需要此字段
    state_.seedLCGState = nil      -- 清除旧版存档字段
    state_.seedRandomCount = nil   -- 清除旧版存档字段
    -- 恢复所有随机流状态
    if seed then
        SeedManager.RestoreState(seed, streamStates)
    end
    -- 存档中可能残留旧的 enableSkillSlotCap=false（DevTestModal 旧默认值），
    -- 十二律系统在正常流程中必须始终启用，加载后强制重置
    state_.enableSkillSlotCap = true

    print("[GameRun] State restored from save data (enableSkillSlotCap forced true)")
end

return GameRun

