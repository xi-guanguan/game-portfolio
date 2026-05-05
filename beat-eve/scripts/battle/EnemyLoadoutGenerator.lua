-- ============================================================================
-- EnemyLoadoutGenerator - 怪物装备（技艺/乐器）生成器
-- 根据怪物等级自动生成技艺和乐器配置
-- 并通过 ApplyEffects 将装备效果映射到战斗属性
-- ============================================================================

local SkillData = require("data.SkillData")
local InstrumentData = require("data.InstrumentData")
local SeedManager = require("core.SeedManager")

local Generator = {}

-- ============================================================================
-- 跨节点精英去重历史 (由外部 GameRun 注入/读取)
-- ============================================================================

---@type table[] 之前精英节点的乐器组合 { { instruments = {"synth_keyboard", "rest"} }, ... }
local eliteHistory_ = {}

--- 设置精英装备历史 (每局开始重置, 生成精英装备后自动追加)
---@param history table[]|nil
function Generator.SetEliteHistory(history)
    eliteHistory_ = history or {}
end

--- 获取精英装备历史
---@return table[]
function Generator.GetEliteHistory()
    return eliteHistory_
end

--- 清空精英装备历史
function Generator.ClearEliteHistory()
    eliteHistory_ = {}
end

-- ============================================================================
-- 怪物 → 等级映射
-- ============================================================================

Generator.LEVEL_MAP = {
    amateur_singer   = 1,
    street_musician  = 2,
    band_member      = 3,
    transfer_student = "elite",
    elite_band       = "elite",
    school_champion  = "boss",
}

-- ============================================================================
-- 每等级装备配置
-- ============================================================================

Generator.LOADOUT_CONFIG = {
    [1] = {
        skills = { beginner = 1 },
        instruments = {},
    },
    [2] = {
        skills = { beginner = 2 },
        instruments = {},
    },
    [3] = {
        skills = { beginner = 2, advanced = 1 },
        instruments = { common = 1 },
    },
    elite = {
        skills = { beginner = 1, advanced = 2, expert = 1 },
        instruments = { common = 1, tuned = 1 },
    },
    boss = {
        skills = { beginner = 3, advanced = 3, expert = 2 },
        instruments = { common = 1, tuned = 1, custom = 1, legendary = 1 },
        legendaryProb = 0.15,
    },
}

-- ============================================================================
-- 禁用列表（3级及以上禁止出现）
-- ============================================================================

Generator.BANNED_ABOVE_LV2 = {
    tambourine = true,
    baton = true,
    piano = true,
}

-- ============================================================================
-- 节拍类技艺 → rhythmFailChance 减少量
-- ============================================================================

Generator.RHYTHM_SKILL_BONUS = {
    quick_beat   = 0.05,   -- 加速拍: 跟拍失败率-5%
    groove       = 0.02,   -- 拍感: 节拍强化
    beat_chain   = -0.05,  -- 节拍链: 获得后跟拍失败率+5%（惩罚，抵消连击收益）
    adagio       = 0.02,   -- 柔板: 舒缓 → 更稳定
    echo         = 0.01,   -- 回声: 轻微节拍辅助
}

-- ============================================================================
-- HP 百分比加成技艺
-- ============================================================================

Generator.HP_PERCENT_SKILL_BONUS = {
    encore    = 0.06,   -- 安可: +6% HP 上限
    warspirit = 0.15,   -- 战意: +15% HP（间接适配：怪物只打1战）
    deathknell = 0.20,  -- 绝响: +20% HP（间接适配：怪物无击杀机制）
}

-- ============================================================================
-- HP 类乐器 → 额外 HP 加成
-- ============================================================================

Generator.HP_INSTRUMENT_BONUS = {
    cello       = 33,   -- 大提琴: +33 HP（同玩家）
    pipe_organ  = 50,   -- 管风琴: +50 HP（同玩家）
}

-- ============================================================================
-- HP 类技艺 → 额外 HP 加成（固定值）
-- ============================================================================

Generator.HP_FLAT_SKILL_BONUS = {
    vitality = 12,   -- 强健: +12 HP（同玩家）
}

-- ============================================================================
-- 间接适应：敌方效果与玩家不同的装备，tooltip 显示敌方实际效果
-- ============================================================================

Generator.INDIRECT_ADAPT = {
    -- 技艺（敌方效果与玩家不同）
    warspirit  = "HP上限+15%（间接适应）",
    deathknell = "HP上限+20%（间接适应）",
    encore     = "HP上限+6%/层（间接适应）",
    quick_beat = "跟拍失败率-5%/层（间接适应）",
    groove     = "每3回合首攻+4（间接适应）",
    improvise  = "每回合随机1-2个增益（间接适应）",
    beat_chain = "跟拍成功50%概率+1攻或+1防，失败重置(叠奏每层独立判定，间接适应）",
    -- 乐器
    metronome        = "跟拍失败率-10%，PERFECT回1HP（间接适应）",
    pipe_organ       = "HP上限+50，跟拍失败率+20%（间接适应）",
    electronic_drums = "跟拍失败率减半（间接适应）",
    harmonica        = "每隔一回合蓄力翻倍（间接适应）",
    recorder         = "攻击伤害+15%（间接适应）",
    custom_drums     = "攻击伤害+15%（间接适应）",
}

--- 获取装备的 description（间接适应时替换为敌方版本，只返回短描述）
---@param sourceItem table 原始数据源（SkillData/InstrumentData 中的条目）
---@return string description
local function getEnemyDesc(sourceItem)
    return Generator.INDIRECT_ADAPT[sourceItem.id] or sourceItem.description or ""
end

-- ============================================================================
-- 内部工具
-- ============================================================================

--- 从指定 tier 的技艺池中随机选一个（可叠加技艺允许重复抽取）
---@param tier string
---@param usedCounts table { [skillId] = count }
---@return table|nil skillDef
local function pickSkill(tier, usedCounts)
    local pool = SkillData.GetByTier(tier)
    local candidates = {}
    for _, s in ipairs(pool) do
        local count = usedCounts[s.id] or 0
        if count == 0 then
            table.insert(candidates, s)
        else
            local canStack, maxStack = SkillData.IsStackable(s.id)
            if canStack and (maxStack == 0 or count < maxStack) then
                table.insert(candidates, s)
            end
        end
    end
    if #candidates == 0 then return nil end
    return candidates[SeedManager.Random("enemy", 1, #candidates)]
end

--- 合并重复技艺，添加 stack 字段
---@param rawSkills table[]
---@return table[]
local function mergeSkills(rawSkills)
    local merged = {}
    local seen = {}
    for _, s in ipairs(rawSkills) do
        if seen[s.id] then
            seen[s.id].stack = seen[s.id].stack + 1
        else
            local entry = { id = s.id, name = s.name, tier = s.tier, icon = s.icon, description = s.description, stack = 1 }
            seen[s.id] = entry
            table.insert(merged, entry)
        end
    end
    return merged
end

--- 从指定 tier 的乐器池中随机选一个（排除已选 + ban 列表）
---@param tier string
---@param usedIds table
---@param banList table|nil
---@param excludeId string|nil 额外排除的乐器ID（用于去重重选）
---@return table|nil instrumentDef
local function pickInstrument(tier, usedIds, banList, excludeId)
    local pool = InstrumentData.GetByTier(tier)
    local candidates = {}
    for _, inst in ipairs(pool) do
        if not usedIds[inst.id]
            and not (banList and banList[inst.id])
            and inst.id ~= excludeId then
            table.insert(candidates, inst)
        end
    end
    if #candidates == 0 then return nil end
    return candidates[SeedManager.Random("enemy", 1, #candidates)]
end

-- ============================================================================
-- 核心 API
-- ============================================================================

--- 为指定敌人生成装备方案
---@param enemyId string
---@return table loadout { skills = { {id, name, tier, icon}, ... }, instruments = { ... } }
function Generator.Generate(enemyId)
    local level = Generator.LEVEL_MAP[enemyId]
    if not level then
        return { skills = {}, instruments = {} }
    end

    local config = Generator.LOADOUT_CONFIG[level]
    if not config then
        return { skills = {}, instruments = {} }
    end

    -- 是否需要 ban 列表（3级及以上）
    local needBan = (level == 3 or level == "elite" or level == "boss")
    local banList = needBan and Generator.BANNED_ABOVE_LV2 or nil
    local isElite = (level == "elite")

    -- 生成技艺（排序键保证种子确定性；可叠加技艺允许重复；技艺不做跨精英去重）
    local rawSkills = {}
    local usedSkillCounts = {}
    local skillTierOrder = { "beginner", "advanced", "expert" }
    for _, tier in ipairs(skillTierOrder) do
        local count = config.skills[tier] or 0
        for _ = 1, count do
            local skill = pickSkill(tier, usedSkillCounts)
            if skill then
                usedSkillCounts[skill.id] = (usedSkillCounts[skill.id] or 0) + 1
                table.insert(rawSkills, {
                    id = skill.id,
                    name = skill.name,
                    tier = skill.tier,
                    icon = skill.icon,
                    description = getEnemyDesc(skill),
                })
            end
        end
    end
    -- 合并重复技艺（添加 stack 字段）
    local skills = mergeSkills(rawSkills)

    -- 生成乐器（排序键保证种子确定性；先正常生成，精英再做组合级轻度去重）
    local instruments = {}
    local usedInstIds = {}
    local instTierOrder = { "common", "tuned", "custom", "legendary" }
    for _, tier in ipairs(instTierOrder) do
        local count = config.instruments[tier] or 0
        if count == 0 then goto continueInst end
        -- Boss 典藏乐器概率检查
        if tier == "legendary" and config.legendaryProb then
            for _ = 1, count do
                ---@diagnostic disable-next-line: missing-parameter
                if SeedManager.Random("enemy") < config.legendaryProb then
                    local inst = pickInstrument(tier, usedInstIds, banList)
                    if inst then
                        usedInstIds[inst.id] = true
                        table.insert(instruments, {
                            id = inst.id,
                            name = inst.name,
                            tier = inst.tier,
                            icon = inst.icon,
                            description = getEnemyDesc(inst),
                        })
                    end
                end
            end
        else
            for _ = 1, count do
                local inst = pickInstrument(tier, usedInstIds, banList)
                if inst then
                    usedInstIds[inst.id] = true
                    table.insert(instruments, {
                        id = inst.id,
                        name = inst.name,
                        tier = inst.tier,
                        icon = inst.icon,
                        description = getEnemyDesc(inst),
                    })
                end
            end
        end
        ::continueInst::
    end

    -- ================================================================
    -- 精英轻度去重：乐器组合不能与前序精英完全相同
    -- 策略：如果本次两把乐器的ID集合与某前序精英完全一致，
    --       尝试重选其中一把（优先换 tuned，因为 tuned 池=7 选择更多）
    -- "比完全不重复严一点" → 两把中有一把不同即可
    -- ================================================================
    if isElite and #eliteHistory_ > 0 and #instruments >= 2 then
        -- 构建本次乐器ID集合
        local myInstSet = {}
        for _, inst in ipairs(instruments) do
            myInstSet[inst.id] = true
        end

        -- 检查是否与任一前序精英乐器组合完全相同
        local isDuplicate = false
        for _, record in ipairs(eliteHistory_) do
            if record.instruments and #record.instruments == #instruments then
                local allMatch = true
                for _, id in ipairs(record.instruments) do
                    if not myInstSet[id] then
                        allMatch = false
                        break
                    end
                end
                if allMatch then
                    isDuplicate = true
                    break
                end
            end
        end

        -- 组合重复 → 重选最后一把乐器（tuned 位）
        if isDuplicate then
            local lastIdx = #instruments
            local lastInst = instruments[lastIdx]
            print("[EnemyLoadout] Combo duplicate detected, re-rolling " .. lastInst.id)

            -- 用 excludeId 排除当前这把，从同 tier 重选
            local replacement = pickInstrument(lastInst.tier, usedInstIds, banList, lastInst.id)
            if replacement then
                -- 更新 usedInstIds
                usedInstIds[lastInst.id] = nil
                usedInstIds[replacement.id] = true
                instruments[lastIdx] = {
                    id = replacement.id,
                    name = replacement.name,
                    tier = replacement.tier,
                    icon = replacement.icon,
                    description = getEnemyDesc(replacement),
                }
                print("[EnemyLoadout] Re-rolled to " .. replacement.id)
            else
                print("[EnemyLoadout] No alternative available, keeping " .. lastInst.id)
            end
        end
    end

    local loadout = { skills = skills, instruments = instruments, level = level }

    -- 精英：记录本次乐器组合到历史（用于后续精英去重比对）
    if isElite then
        local instIds = {}
        for _, inst in ipairs(instruments) do
            table.insert(instIds, inst.id)
        end
        table.insert(eliteHistory_, { instruments = instIds })
        print("[EnemyLoadout] Elite history updated, total " .. #eliteHistory_ .. " records")
    end

    print("[EnemyLoadout] " .. enemyId .. " (lv=" .. tostring(level) .. "): "
        .. #skills .. " skills, " .. #instruments .. " instruments")
    return loadout
end

--- 将装备效果应用到敌人数据（轻量级属性修正）
--- 修改 enemyData 的 rhythmFailChance 和 hp/maxHp
---@param enemyData table 已浅拷贝的敌人数据
---@param loadout table Generate() 返回的装备方案
function Generator.ApplyEffects(enemyData, loadout)
    -- 节拍类技艺：调整 rhythmFailChance（正值=降低失败率，负值=增加失败率）
    local rhythmDelta = 0
    for _, skill in ipairs(loadout.skills) do
        local stk = skill.stack or 1
        local bonus = Generator.RHYTHM_SKILL_BONUS[skill.id]
        if bonus then
            rhythmDelta = rhythmDelta + bonus * stk
        end
    end

    -- 节拍类乐器：调整 rhythmFailChance
    for _, inst in ipairs(loadout.instruments) do
        if inst.id == "metronome" then
            rhythmDelta = rhythmDelta + 0.10      -- 节拍器: 跟拍失败率-10%
        elseif inst.id == "pipe_organ" then
            rhythmDelta = rhythmDelta - 0.20      -- 管风琴惩罚: 跟拍失败率+20%
        end
    end

    if rhythmDelta ~= 0 then
        local original = enemyData.rhythmFailChance or 0
        enemyData.rhythmFailChance = math.max(0, original - rhythmDelta)
        print("[EnemyLoadout] rhythmFailChance: " .. original .. " -> " .. enemyData.rhythmFailChance)
    end

    -- 电子鼓机: 跟拍失败率减半（乘法修正，在加减修正之后）
    for _, inst in ipairs(loadout.instruments) do
        if inst.id == "electronic_drums" then
            local before = enemyData.rhythmFailChance or 0
            enemyData.rhythmFailChance = before * 0.5
            print("[EnemyLoadout] electronic_drums: rhythmFail halved " .. before .. " -> " .. enemyData.rhythmFailChance)
        end
    end

    -- 超频: chargeCap + 1 per stack
    for _, skill in ipairs(loadout.skills) do
        if skill.id == "overdrive" then
            local stk = skill.stack or 1
            enemyData.chargeCap = (enemyData.chargeCap or 2) + stk
            print("[EnemyLoadout] overdrive: chargeCap -> " .. enemyData.chargeCap)
        end
    end

    -- 圆号: chargeCap + 2（同玩家，蓄力上限+2）
    for _, inst in ipairs(loadout.instruments) do
        if inst.id == "french_horn" then
            enemyData.chargeCap = (enemyData.chargeCap or 2) + 2
            print("[EnemyLoadout] french_horn: chargeCap -> " .. enemyData.chargeCap)
        end
    end

    -- HP 百分比技艺：按比例增加 HP（如安可 +6%、战意 +15%、绝响 +20%）
    local hpPercent = 0
    for _, skill in ipairs(loadout.skills) do
        local stk = skill.stack or 1
        local pct = Generator.HP_PERCENT_SKILL_BONUS[skill.id]
        if pct then
            hpPercent = hpPercent + pct * stk
        end
    end
    if hpPercent > 0 then
        local before = enemyData.hp
        enemyData.hp = math.floor(enemyData.hp * (1 + hpPercent))
        print("[EnemyLoadout] HP% bonus: +" .. math.floor(hpPercent * 100) .. "% -> " .. before .. " -> " .. enemyData.hp)
    end

    -- HP 类技艺：增加 HP（固定值）
    local hpFlatSkill = 0
    for _, skill in ipairs(loadout.skills) do
        local stk = skill.stack or 1
        local bonus = Generator.HP_FLAT_SKILL_BONUS[skill.id]
        if bonus then
            hpFlatSkill = hpFlatSkill + bonus * stk
        end
    end
    if hpFlatSkill > 0 then
        enemyData.hp = enemyData.hp + hpFlatSkill
        print("[EnemyLoadout] HP flat skill bonus: +" .. hpFlatSkill .. " -> " .. enemyData.hp)
    end

    -- HP 类乐器：增加 HP（固定值）
    local hpBonus = 0
    for _, inst in ipairs(loadout.instruments) do
        local bonus = Generator.HP_INSTRUMENT_BONUS[inst.id]
        if bonus then
            hpBonus = hpBonus + bonus
        end
    end
    if hpBonus > 0 then
        enemyData.hp = enemyData.hp + hpBonus
        print("[EnemyLoadout] HP bonus: +" .. hpBonus .. " -> " .. enemyData.hp)
    end
end

return Generator

