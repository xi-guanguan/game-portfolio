-- ============================================================================
-- S9 天赋系统 (Talent System)
-- 每波结束三选一 buff，乘法叠加
-- v2: multCache 缓存 + 统一查询 API + 特殊天赋处理
-- ============================================================================

local CFG = require("data.config")

local M = {}

-- ============================================================================
-- 内部状态
-- ============================================================================

--- 本局已选天赋列表 (SelectedTalent[])
---@type {def:table, wave:number, index:number}[]
local selectedTalents = {}

--- 乘数缓存——selectTalent 后重算，查询时 O(1)
---@class TalentMultCache
local multCache = {
    globalAttack  = 0,   -- 全局攻击加成总和（加法）
    globalSurvive = 0,   -- 全局生存加成总和（加法）
    globalAspeed  = 0,   -- 全局攻速加成总和（加法）
    globalCritRate = 0,  -- 全局暴击率总和
    globalCritDmg  = 0,  -- 全局暴击伤害总和
    globalSpeed   = 0,   -- 全局移速加成总和
    roleAttack  = {},    -- 角色专属攻击加成 {assault=0.15, ...}
    roleSurvive = {},    -- 角色专属生存加成 {tank=0.30, ...}
    extraCount  = 0,     -- 额外出兵数量（R08 叫人）
    effectSplash = 0,    -- 溅射伤害比例（E02）
}

--- 特殊天赋状态
local specialState = {
    lifestealValue = 0,      -- R05 嗜血：每次击杀回复水晶 HP 总值
    soulBurnStacks = 0,      -- E03 灵魂燃烧：层数（每层每波 -0.5）
    roleCountBonus = {},     -- N10 人海战术：每个角色的额外数量 {ENFJ=1, ...}
    synergyStacks = 0,       -- R06 协同作战：层数
    berserkStacks = 0,       -- R07 破罐破摔：层数
    resonanceStacks = 0,     -- E06 人格共鸣：层数
    enemySlowStacks = 0,     -- E05 磨洋工：层数（敌方减速部分）
    -- P1-A 新增
    chainLightning = 0,      -- R09 连锁闪电：层数（每层跳2个额外目标）
    ironWallStacks = 0,      -- R10 铁壁：层数（每层阻挡数+1 + 受伤-30%叠加）
    doubleShot = 0,          -- N11 弹幕强化：层数（每层使 ranged 双发）
    thornRatio = 0,          -- N12 荆棘甲：反弹比例（加法叠加）
    frostNovaStacks = 0,     -- E07 冰冻新星：层数
    soulReapStacks = 0,      -- E08 灵魂收割：层数
    soulReapEnergy = 0,      -- E08 灵魂收割：当前积累灵魂（运行时，不重算）
}

-- ============================================================================
-- 重置
-- ============================================================================

function M.reset()
    selectedTalents = {}
    multCache = {
        globalAttack = 0, globalSurvive = 0, globalAspeed = 0,
        globalCritRate = 0, globalCritDmg = 0, globalSpeed = 0,
        roleAttack = {}, roleSurvive = {},
        extraCount = 0, effectSplash = 0,
    }
    specialState = {
        lifestealValue = 0, soulBurnStacks = 0,
        roleCountBonus = {},
        synergyStacks = 0, berserkStacks = 0, resonanceStacks = 0,
        enemySlowStacks = 0,
        -- P1-A 新增
        chainLightning = 0, ironWallStacks = 0, doubleShot = 0,
        thornRatio = 0, frostNovaStacks = 0,
        soulReapStacks = 0, soulReapEnergy = 0,
    }
    print("[Talent] Reset")
end

-- ============================================================================
-- 候选生成
-- ============================================================================

--- 生成 3 个候选天赋
---@param currentWave number
---@return table[] candidates (最多3个天赋定义)
function M.generateCandidates(currentWave)
    local pool = {}
    for _, t in ipairs(CFG.TALENTS) do
        if currentWave >= (t.minWave or 0) then
            pool[#pool + 1] = t
        end
    end

    local candidates = {}
    local usedIds = {}
    for _ = 1, 3 do
        local picked = M._weightedPick(pool, usedIds)
        if picked then
            candidates[#candidates + 1] = picked
            usedIds[picked.id] = true
        end
    end

    print("[Talent] Generated " .. #candidates .. " candidates for wave " .. currentWave)
    return candidates
end

--- 加权随机选择（内部）
---@param pool table[]
---@param exclude table<string,boolean>
---@return table|nil
function M._weightedPick(pool, exclude)
    local weights = CFG.TALENT_RARITY_WEIGHTS
    local entries = {}
    local totalWeight = 0

    for _, t in ipairs(pool) do
        if not exclude[t.id] then
            local w = weights[t.rarity] or 10
            entries[#entries + 1] = { def = t, weight = w }
            totalWeight = totalWeight + w
        end
    end

    if totalWeight == 0 then return nil end

    local roll = math.random() * totalWeight
    local acc = 0
    for _, e in ipairs(entries) do
        acc = acc + e.weight
        if roll <= acc then return e.def end
    end
    return entries[#entries].def
end

-- ============================================================================
-- 选择与记录
-- ============================================================================

--- 选择一个天赋
---@param talent table 天赋定义 (TalentDef)
---@param wave number|nil 当前波次（可选，向后兼容）
function M.selectTalent(talent, wave)
    local idx = #selectedTalents + 1
    selectedTalents[idx] = {
        def   = talent,
        wave  = wave or 0,
        index = idx,
    }

    -- 重算缓存
    M._recalcMultCache()

    -- 处理特殊天赋即时效果
    M._handleSpecialEffect(talent)

    print(string.format("[Talent] #%d Selected: %s (%s) - %s",
        idx, talent.name, talent.rarity, talent.desc))
end

--- 获取已选天赋列表（向后兼容：返回 def 引用列表）
---@return table[]
function M.getSelectedTalents()
    -- 为了向后兼容，返回扁平的 def 列表
    -- battlefield.lua 中 R05 嗜血迭代仍在用（但会被简化掉）
    local flat = {}
    for _, sel in ipairs(selectedTalents) do
        flat[#flat + 1] = sel.def
    end
    return flat
end

--- 获取已选天赋完整记录（含波次和索引）
---@return {def:table, wave:number, index:number}[]
function M.getSelectedRecords()
    return selectedTalents
end

--- 获取已选天赋数量
---@return number
function M.getCount()
    return #selectedTalents
end

-- ============================================================================
-- multCache 重算（内部）
-- ============================================================================

--- 解析 targetRole → 角色列表 or nil(全局)
---@param targetRole string|string[]|nil
---@return string[]|nil
local function resolveTargets(targetRole)
    if targetRole == nil then return nil end
    if type(targetRole) == "string" then return { targetRole } end
    return targetRole
end

--- 重算乘数缓存
function M._recalcMultCache()
    -- 清零
    multCache = {
        globalAttack = 0, globalSurvive = 0, globalAspeed = 0,
        globalCritRate = 0, globalCritDmg = 0, globalSpeed = 0,
        roleAttack = {}, roleSurvive = {},
        extraCount = 0, effectSplash = 0,
    }

    -- 清零特殊状态的累积部分
    specialState.lifestealValue = 0
    specialState.soulBurnStacks = 0
    specialState.roleCountBonus = {}
    specialState.synergyStacks = 0
    specialState.berserkStacks = 0
    specialState.resonanceStacks = 0
    specialState.enemySlowStacks = 0
    -- P1-A
    specialState.chainLightning = 0
    specialState.ironWallStacks = 0
    specialState.doubleShot = 0
    specialState.thornRatio = 0
    specialState.frostNovaStacks = 0
    specialState.soulReapStacks = 0
    specialState.soulReapEnergy = 0

    for _, sel in ipairs(selectedTalents) do
        local def = sel.def
        local targets = resolveTargets(def.targetRole)

        -- ── 动态天赋标记（R06/R07 虽然 category=attack，但需要动态计算） ──
        if def.id == "R06" then
            specialState.synergyStacks = specialState.synergyStacks + 1
            -- R06 不进入静态 multCache，由 getSynergyBonus() 动态计算
        elseif def.id == "R07" then
            specialState.berserkStacks = specialState.berserkStacks + 1
            -- R07 不进入静态 multCache，由 getBerserkBonus() 动态计算

        -- ── 标准类别 ──
        elseif def.category == "attack" then
            -- E03 灵魂燃烧: 攻击部分走标准管线，副作用单独记录
            if def.id == "E03" then
                specialState.soulBurnStacks = specialState.soulBurnStacks + 1
            end
            -- 加法累加到全局或角色专属
            if targets == nil then
                multCache.globalAttack = multCache.globalAttack + def.value
            else
                for _, role in ipairs(targets) do
                    multCache.roleAttack[role] = (multCache.roleAttack[role] or 0) + def.value
                end
            end

        elseif def.category == "survive" then
            if targets == nil then
                multCache.globalSurvive = multCache.globalSurvive + def.value
            else
                for _, role in ipairs(targets) do
                    multCache.roleSurvive[role] = (multCache.roleSurvive[role] or 0) + def.value
                end
            end

        elseif def.category == "aspeed" then
            multCache.globalAspeed = multCache.globalAspeed + def.value

        elseif def.category == "crit" then
            if def.id == "R01" then
                multCache.globalCritRate = multCache.globalCritRate + def.value
            elseif def.id == "R02" then
                multCache.globalCritDmg = multCache.globalCritDmg + def.value
            end

        elseif def.category == "speed" then
            multCache.globalSpeed = multCache.globalSpeed + def.value

        elseif def.category == "count" then
            -- R08 叫人：全局 +1
            if def.id == "R08" then
                multCache.extraCount = multCache.extraCount + def.value
            end
            -- N10 人海战术：随机兵种 +1（由 _handleSpecialEffect 处理 roleCountBonus）

        elseif def.category == "effect" then
            if def.id == "E02" then
                multCache.effectSplash = multCache.effectSplash + def.value
            elseif def.id == "R09" then
                specialState.chainLightning = specialState.chainLightning + 1
            elseif def.id == "R10" then
                specialState.ironWallStacks = specialState.ironWallStacks + 1
            elseif def.id == "N11" then
                specialState.doubleShot = specialState.doubleShot + 1
            elseif def.id == "N12" then
                specialState.thornRatio = specialState.thornRatio + def.value
            elseif def.id == "E07" then
                specialState.frostNovaStacks = specialState.frostNovaStacks + 1
            elseif def.id == "E08" then
                specialState.soulReapStacks = specialState.soulReapStacks + 1
            end

        elseif def.category == "special" then
            -- R05 嗜血
            if def.id == "R05" then
                specialState.lifestealValue = specialState.lifestealValue + def.value
            -- E06 人格共鸣
            elseif def.id == "E06" then
                specialState.resonanceStacks = specialState.resonanceStacks + 1
            end
            -- N09 韧性：即时效果，不缓存
            -- E04 顿悟：即时效果，不缓存
        end
    end
end

-- ============================================================================
-- 特殊天赋即时效果（内部）
-- ============================================================================

--- 选中特殊天赋时的即时处理
---@param def table TalentDef
function M._handleSpecialEffect(def)
    if def.id == "N09" then
        -- 韧性：水晶回血（通过回调，避免循环依赖）
        if M._onCrystalHeal then
            M._onCrystalHeal(def.value)
        end
        print("[Talent] N09 韧性: 水晶回血 " .. def.value .. " 格")

    elseif def.id == "N10" then
        -- 人海战术：随机兵种 +1
        local types = {}
        for code, _ in pairs(CFG.TROOP_TYPES) do
            types[#types + 1] = code
        end
        if #types > 0 then
            local pick = types[math.random(#types)]
            specialState.roleCountBonus[pick] =
                (specialState.roleCountBonus[pick] or 0) + 1
            print("[Talent] N10 人海战术: " .. pick .. " +1")
        end

    elseif def.id == "E09" then
        -- 分身术：随机3个人格各产生1个临时分身（通过回调）
        if M._onSpawnClone then
            local types = {}
            for code, _ in pairs(CFG.TROOP_TYPES) do
                types[#types + 1] = code
            end
            local picked = {}
            for _ = 1, math.min(3, #types) do
                if #types == 0 then break end
                local idx = math.random(#types)
                picked[#picked + 1] = types[idx]
                table.remove(types, idx)
            end
            for _, code in ipairs(picked) do
                M._onSpawnClone(code, 30.0)  -- 30秒临时分身
            end
            print("[Talent] E09 分身术: 生成分身 " .. table.concat(picked, ", "))
        end

    elseif def.id == "E04" then
        -- 顿悟：随机兵种突破 Lv.4（通过回调，避免循环依赖）
        if M._onForceLevel then
            local below4 = {}
            for code, _ in pairs(CFG.TROOP_TYPES) do
                -- 需要 Personality 数据，通过回调获取
                if M._getPersonalityLevel and M._getPersonalityLevel(code) < 4 then
                    below4[#below4 + 1] = code
                end
            end
            if #below4 > 0 then
                local pick = below4[math.random(#below4)]
                M._onForceLevel(pick, 4)
                print("[Talent] E04 顿悟: " .. pick .. " → Lv.4")
            else
                print("[Talent] E04 顿悟: 所有兵种已 ≥ Lv.4，不生效")
            end
        end
    end
end

-- ============================================================================
-- 回调注册（避免循环依赖）
-- ============================================================================

--- 注册回调函数（由 battlefield.lua 在初始化时调用）
---@param callbacks table { onCrystalHeal, onForceLevel, getPersonalityLevel, getCrystalHP, getCrystalMaxHP }
function M.registerCallbacks(callbacks)
    M._onCrystalHeal = callbacks.onCrystalHeal           -- function(amount)
    M._onForceLevel = callbacks.onForceLevel               -- function(typeId, level)
    M._getPersonalityLevel = callbacks.getPersonalityLevel -- function(code) → number
    M._getCrystalHP = callbacks.getCrystalHP               -- function() → number
    M._getCrystalMaxHP = callbacks.getCrystalMaxHP         -- function() → number
    M._onSpawnClone = callbacks.onSpawnClone               -- function(code, duration) P1-A E09
    print("[Talent] Callbacks registered")
end

-- ============================================================================
-- 对外查询 API（供 battlefield / S5 使用）
-- ============================================================================

--- 获取指定角色的攻击力加法层乘数
--- 返回 1.0 + 全局攻击加成 + 角色专属攻击加成
---@param role string 兵种定位 ("assault"/"ranged"/"healer"/"tank")
---@return number ≥1.0
function M.getAttackMult(role)
    return 1.0 + multCache.globalAttack + (multCache.roleAttack[role] or 0)
end

--- 获取指定角色的生存加法层乘数
---@param role string
---@return number ≥1.0
function M.getSurviveMult(role)
    return 1.0 + multCache.globalSurvive + (multCache.roleSurvive[role] or 0)
end

--- 获取攻速乘数（全局）
---@return number ≥1.0
function M.getAspeedMult()
    return 1.0 + multCache.globalAspeed
end

--- 获取暴击期望乘数
--- 暴击期望 = 1 + critRate × (1 + critDmg)
---@return number ≥1.0
function M.getCritMult()
    local rate = multCache.globalCritRate
    local dmg  = multCache.globalCritDmg
    if rate <= 0 then return 1.0 end
    return 1.0 + rate * (1.0 + dmg)
end

--- 获取额外出兵数量（R08 叫人，全局）
---@return number
function M.getExtraCount()
    return multCache.extraCount
end

--- 获取角色专属的额外数量（N10 人海战术）
---@param code string MBTI 代码
---@return number
function M.getRoleCountBonus(code)
    return specialState.roleCountBonus[code] or 0
end

--- 获取移速加成比例
---@return number
function M.getSpeedBonus()
    return multCache.globalSpeed
end

--- 获取溅射伤害比例（E02 传播焦虑）
---@return number
function M.getSplashRatio()
    return multCache.effectSplash
end

--- 获取综合 DPS 乘数（攻击层 × 攻速层 × 暴击层）
--- 这是 battlefield 最常用的接口，一个调用替代之前的手动计算
---@param role string 兵种定位
---@return number
function M.getCombinedAttackMult(role)
    return M.getAttackMult(role) * M.getAspeedMult() * M.getCritMult()
end

-- ============================================================================
-- 特殊天赋查询 API
-- ============================================================================

--- R05 嗜血：是否有嗜血天赋
---@return boolean
function M.hasLifesteal()
    return specialState.lifestealValue > 0
end

--- R05 嗜血：每次击杀回复水晶 HP 量
---@return number
function M.getLifestealValue()
    return specialState.lifestealValue
end

--- E03 灵魂燃烧：层数（每层每波 -0.5 水晶 HP）
---@return number
function M.getSoulBurnStacks()
    return specialState.soulBurnStacks
end

--- E05 磨洋工：敌方减速比例（每层 25%，加法叠加）
---@return number
function M.getEnemySlowRatio()
    return specialState.enemySlowStacks * 0.25
end

--- R06 协同作战：动态加成（需要 Personality 数据）
--- 每层 R06 × 每个 Lv.2+ 人格 × 5% 攻击加成
---@return number 额外攻击力加成比例
function M.getSynergyBonus()
    if specialState.synergyStacks == 0 then return 0 end
    if not M._getPersonalityLevel then return 0 end

    local count = 0
    for code, _ in pairs(CFG.TROOP_TYPES) do
        if M._getPersonalityLevel(code) >= 2 then
            count = count + 1
        end
    end
    return specialState.synergyStacks * count * 0.05
end

--- R07 破罐破摔：动态加成（需要水晶 HP 数据）
--- 每层 R07 × 水晶缺失百分比 × 30% 攻击加成（缺50%→+15%）
---@return number 额外攻击力加成比例
function M.getBerserkBonus()
    if specialState.berserkStacks == 0 then return 0 end
    if not M._getCrystalHP or not M._getCrystalMaxHP then return 0 end

    local maxHp = M._getCrystalMaxHP()
    if maxHp <= 0 then return 0 end
    local missingPct = 1.0 - (M._getCrystalHP() / maxHp)
    if missingPct <= 0 then return 0 end
    return specialState.berserkStacks * missingPct * 0.30
end

--- E06 人格共鸣：动态加成（需要 Personality 数据）
--- 最高等级人格的 DPS 倍率扩展至全军（不叠加层数）
---@return number 额外全局 DPS 倍率加成
function M.getResonanceBonus()
    if specialState.resonanceStacks == 0 then return 0 end
    if not M._getPersonalityLevel then return 0 end

    local maxLevel = 0
    for code, _ in pairs(CFG.TROOP_TYPES) do
        local lv = M._getPersonalityLevel(code)
        if lv > maxLevel then maxLevel = lv end
    end

    local lvData = CFG.PERSONALITY_LEVELS[maxLevel]
    local maxMult = lvData and lvData.dpsMult or 1.0
    return maxMult - 1.0
end

--- 获取所有动态攻击加成之和（R06 + R07 + E06）
---@return number
function M.getDynamicAttackBonus()
    return M.getSynergyBonus() + M.getBerserkBonus() + M.getResonanceBonus()
end

--- 获取含动态加成的综合 DPS 乘数
--- = (攻击层 + 动态加成) × 攻速层 × 暴击层
---@param role string
---@return number
function M.getFullAttackMult(role)
    local atkBase = M.getAttackMult(role) + M.getDynamicAttackBonus()
    return atkBase * M.getAspeedMult() * M.getCritMult()
end

-- ============================================================================
-- P1-A 新增天赋查询 API
-- ============================================================================

--- R09 连锁闪电：跳跃目标数（每层2个）
---@return number 额外跳跃目标数（0=无连锁）
function M.getChainTargets()
    return specialState.chainLightning * 2
end

--- R09 连锁闪电：跳跃伤害比例
---@return number 0.30 per stack
function M.getChainDmgRatio()
    if specialState.chainLightning == 0 then return 0 end
    return 0.30
end

--- R10 铁壁：额外阻挡数
---@return number
function M.getIronWallBlockBonus()
    return specialState.ironWallStacks
end

--- R10 铁壁：Tank受伤减免比例（每层30%加法叠加，上限90%）
---@return number 0~0.9
function M.getIronWallDmgReduce()
    return math.min(0.9, specialState.ironWallStacks * 0.30)
end

--- N11 弹幕强化：ranged是否双发
---@return boolean
function M.hasDoubleShot()
    return specialState.doubleShot > 0
end

--- N12 荆棘甲：反弹伤害比例
---@return number 0~1
function M.getThornRatio()
    return specialState.thornRatio
end

--- E07 冰冻新星：是否激活
---@return boolean
function M.hasFrostNova()
    return specialState.frostNovaStacks > 0
end

--- E08 灵魂收割：是否激活
---@return boolean
function M.hasSoulReap()
    return specialState.soulReapStacks > 0
end

--- E08 灵魂收割：获取释放所需灵魂数
---@return number
function M.getSoulReapThreshold()
    if specialState.soulReapStacks == 0 then return 999 end
    return 50  -- 基础50，多层不降低阈值
end

--- E08 灵魂收割：累加灵魂
---@param amount number
---@return boolean triggered 是否触发了释放
function M.addSoulReapEnergy(amount)
    if specialState.soulReapStacks == 0 then return false end
    specialState.soulReapEnergy = specialState.soulReapEnergy + amount
    if specialState.soulReapEnergy >= M.getSoulReapThreshold() then
        specialState.soulReapEnergy = 0
        return true
    end
    return false
end

--- E08 灵魂收割：当前灵魂数
---@return number
function M.getSoulReapEnergy()
    return specialState.soulReapEnergy
end

-- ============================================================================
-- 序列化 / 反序列化（存档系统用）
-- ============================================================================

--- 序列化天赋状态
---@return table
function M.serialize()
    -- 存 talent ID 而非 def 对象（引用不可序列化）
    local records = {}
    for _, sel in ipairs(selectedTalents) do
        records[#records + 1] = {
            id    = sel.def.id,
            wave  = sel.wave,
            index = sel.index,
        }
    end
    -- roleCountBonus 是随机结果，不可重现，必须显式保存
    local rcb = {}
    for code, cnt in pairs(specialState.roleCountBonus) do
        rcb[code] = cnt
    end
    return {
        selectedTalents = records,
        soulReapEnergy  = specialState.soulReapEnergy,
        roleCountBonus  = rcb,
    }
end

--- 从存档恢复天赋状态
---@param saved table|nil
function M.deserialize(saved)
    if not saved then
        M.reset()
        return
    end

    -- 构建 ID → def 查找表
    local talentById = {}
    for _, t in ipairs(CFG.TALENTS) do
        talentById[t.id] = t
    end

    -- 重建 selectedTalents
    selectedTalents = {}
    for _, rec in ipairs(saved.selectedTalents or {}) do
        local def = talentById[rec.id]
        if def then
            selectedTalents[#selectedTalents + 1] = {
                def   = def,
                wave  = rec.wave or 0,
                index = rec.index or #selectedTalents + 1,
            }
        else
            print("[Talent] WARNING: unknown talent ID in save: " .. tostring(rec.id))
        end
    end

    -- 重算 multCache（从 selectedTalents 推导，不需要保存）
    M._recalcMultCache()

    -- 恢复不可重算的运行时状态
    specialState.soulReapEnergy = saved.soulReapEnergy or 0

    -- 恢复 roleCountBonus（随机结果，覆盖 _recalcMultCache 清零的值）
    if saved.roleCountBonus then
        for code, cnt in pairs(saved.roleCountBonus) do
            specialState.roleCountBonus[code] = cnt
        end
    end

    print(string.format("[Talent] Deserialized: %d talents, soulReapEnergy=%.0f",
        #selectedTalents, specialState.soulReapEnergy))
end

return M
