-- ============================================================================
-- S2 数值引擎 (Numerical Engine)
-- 封装所有数学公式，对外提供纯函数接口
-- 公式来源：docs/gdd/numerical-model-wave1-40.md
-- ============================================================================

local CFG = require("data.config")

local M = {}

-- ============================================================================
-- 敌方 HP 缩放 (分段函数)
-- ============================================================================

--- 获取波次倍率（v0.9.46 数值平衡重构）
--- 旧公式：分段复合指数，波40达576×，远超玩家成长（约30-60×）
--- 新公式：多项式增长，波40约27×，配合数量乘数(~3.4×)总有效约92×
--- 玩家16兵种分散四方向防守、敌人分批进攻，实际交战比低于全员对决
---@param wave number
---@return number
function M.getWaveMultiplier(wave)
    -- 线性底 + 幂次加速（多项式，非指数）
    return 1.0 + (wave - 1) * 0.15 + (wave / 10) ^ 2.2 * 0.5
end

--- 获取敌方单体 HP
---@param wave number
---@param baseHP number
---@return number
function M.getEnemyHP(wave, baseHP)
    return math.floor(baseHP * M.getWaveMultiplier(wave))
end

--- 获取敌方单体 DPS（v0.9.47.2 加硬上限防止死亡螺旋）
--- sqrt 缩放 + cap=15：普通怪 DPS 不应超过 BOSS 上限(20)
--- 波30 FUCK(base12): floor(12×3.31×0.6)=23 → cap 15 → assault TTK=2.7s (安全)
---@param wave number
---@param baseDPS number
---@return number
function M.getEnemyDPS(wave, baseDPS)
    local waveMult = M.getWaveMultiplier(wave)
    local raw = math.floor(baseDPS * math.sqrt(waveMult) * 0.6)
    return math.min(raw, 15)  -- 硬上限 15 DPS（普通怪 < BOSS上限20）
end

-- ============================================================================
-- BOSS HP / DPS
-- ============================================================================

--- 获取 BOSS HP 倍率
---@param wave number
---@return number
function M.getBossHPMult(wave)
    return CFG.BOSS_HP_MULT[wave] or 2
end

--- 获取 BOSS HP
---@param wave number
---@param singleEnemyHP number
---@return number
function M.getBossHP(wave, singleEnemyHP)
    return singleEnemyHP * M.getBossHPMult(wave)
end

--- 获取 BOSS DPS（v0.9.47.1 独立函数，比小怪缩放更慢+带上限）
--- BOSS 体型大攻击慢，DPS 缩放用 waveMult^0.35 而非 sqrt(0.5)
--- 上限 cap=20 防止后期一击秒杀玩家兵种
---@param wave number
---@param baseDPS number
---@return number
function M.getBossDPS(wave, baseDPS)
    local waveMult = M.getWaveMultiplier(wave)
    local raw = baseDPS * (waveMult ^ 0.35) * 0.6
    return math.min(math.floor(raw), 20)  -- 硬上限 20 DPS
end

-- ============================================================================
-- 人格等级
-- ============================================================================

--- 根据累计经验获取人格等级
---@param totalExp number 维度经验总和（单维度或4维度之和）
---@return number level (0-5)
function M.getPersonalityLevel(totalExp)
    if totalExp >= 15 then return 5
    elseif totalExp >= 10 then return 4
    elseif totalExp >= 6 then return 3
    elseif totalExp >= 3 then return 2
    elseif totalExp >= 1 then return 1
    else return 0
    end
end

--- 获取人格等级的 DPS 倍率
---@param level number
---@return number
function M.getPersonalityDPSMult(level)
    local data = CFG.PERSONALITY_LEVELS[level]
    return data and data.dpsMult or 1.0
end

--- 获取人格等级的 HP 倍率
---@param level number
---@return number
function M.getPersonalityHPMult(level)
    local data = CFG.PERSONALITY_LEVELS[level]
    return data and data.hpMult or 1.0
end

--- 获取人格等级的兵种数量
---@param level number
---@return number
function M.getPersonalityCount(level)
    local data = CFG.PERSONALITY_LEVELS[level]
    return data and data.count or 1
end

-- ============================================================================
-- 天赋乘数
-- ============================================================================

--- 计算天赋总乘数 (同类加法,异类乘法)
---@param talentList table 已选天赋列表 { {talent, ...}, ... }
---@return table categoryMults 各类别乘数
function M.calcTalentMultipliers(talentList)
    -- 按类别聚合
    local categories = {}
    for _, t in ipairs(talentList) do
        local cat = t.category
        if cat ~= "special" and cat ~= "count" then
            categories[cat] = (categories[cat] or 0) + t.value
        end
    end

    -- 各类别: 1 + 加法总和
    local result = {}
    for cat, sum in pairs(categories) do
        result[cat] = 1.0 + sum
    end
    return result
end

--- 计算天赋对攻击的总乘数
---@param talentList table
---@return number
function M.getTalentAttackMult(talentList)
    local mults = M.calcTalentMultipliers(talentList)
    local total = 1.0
    -- 攻击力
    total = total * (mults.attack or 1.0)
    -- 攻速
    total = total * (mults.aspeed or 1.0)
    -- 暴击期望 = (1 + critRate * critDmgBonus)
    if mults.crit then
        total = total * mults.crit
    end
    -- 特效
    if mults.effect then
        total = total * mults.effect
    end
    return total
end

-- ============================================================================
-- 玩家 DPS 计算
-- ============================================================================

--- 计算单兵种实际 DPS
---@param baseDPS number
---@param personalityLevel number
---@param talentAttackMult number
---@return number
function M.getTroopDPS(baseDPS, personalityLevel, talentAttackMult)
    local pMult = M.getPersonalityDPSMult(personalityLevel)
    return baseDPS * pMult * talentAttackMult
end

--- 计算单兵种实际 HP
---@param baseHP number
---@param personalityLevel number
---@param talentSurviveMult number|nil
---@return number
function M.getTroopHP(baseHP, personalityLevel, talentSurviveMult)
    local pMult = M.getPersonalityHPMult(personalityLevel)
    return math.floor(baseHP * pMult * (talentSurviveMult or 1.0))
end

return M
