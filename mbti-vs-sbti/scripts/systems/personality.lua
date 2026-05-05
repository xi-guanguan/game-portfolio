-- ============================================================================
-- S4 人格等级系统 (Personality Level System)
-- 追踪 16 种 MBTI 人格的等级（Lv.0-5）
-- 维度驱动：选 E → 所有含 E 的 8 种人格同时受益
-- 人格等级 = getPersonalityLevel(4个维度经验之和)
-- ============================================================================

local CFG = require("data.config")
local NUM = require("systems.numerical")

local M = {}

-- 每侧的累计选择次数 { E=0, I=0, S=0, N=0, T=0, F=0, J=0, P=0 }
local choices = {}

-- MBTI → 维度侧映射（从 config 构建）
-- 例: { ENFJ = {"E","N","F","J"}, INFP = {"I","N","F","P"}, ... }
local MBTI_SIDES = {}
for code, def in pairs(CFG.TROOP_TYPES) do
    if def.sides then
        MBTI_SIDES[code] = def.sides
    end
end

--- 重置
function M.reset()
    choices = { E = 0, I = 0, S = 0, N = 0, T = 0, F = 0, J = 0, P = 0 }
    print("[Personality] Reset")
end

--- 记录一次答题选择
---@param side string "E"/"I"/"S"/"N"/"T"/"F"/"J"/"P"
function M.addChoice(side)
    if choices[side] ~= nil then
        choices[side] = choices[side] + 1
        print(string.format("[Personality] %s += 1 (total: %d)", side, choices[side]))
    end
end

--- 获取某侧的累计选择次数
---@param side string
---@return number
function M.getChoices(side)
    return choices[side] or 0
end

--- 获取等级（双模式）
--- key = "E" → 单维度经验 → getPersonalityLevel(单值)
--- key = "ENFJ" → 4维度经验之和 → getPersonalityLevel(总和)
---@param key string 维度侧("E") 或 MBTI代码("ENFJ")
---@return number level 0-5
function M.getLevel(key)
    local sides = MBTI_SIDES[key]
    if sides then
        -- MBTI 模式：sum(4 个维度经验)
        local total = 0
        for _, s in ipairs(sides) do
            total = total + (choices[s] or 0)
        end
        return NUM.getPersonalityLevel(total)
    else
        -- 维度侧模式（向后兼容）
        return NUM.getPersonalityLevel(choices[key] or 0)
    end
end

--- 获取某兵种的 DPS 倍率（双模式）
---@param key string 维度侧或MBTI代码
---@return number
function M.getDPSMult(key)
    return NUM.getPersonalityDPSMult(M.getLevel(key))
end

--- 获取某兵种的 HP 倍率（双模式）
---@param key string 维度侧或MBTI代码
---@return number
function M.getHPMult(key)
    return NUM.getPersonalityHPMult(M.getLevel(key))
end

--- 获取某兵种的部署数量（双模式）
---@param key string 维度侧或MBTI代码
---@return number
function M.getCount(key)
    return NUM.getPersonalityCount(M.getLevel(key))
end

--- 获取所有 MBTI 人格的等级快照
---@return table { ENFJ={level,totalExp}, INFP={...}, ... }
function M.getSnapshot()
    local snap = {}
    for code, sides in pairs(MBTI_SIDES) do
        local total = 0
        for _, s in ipairs(sides) do
            total = total + (choices[s] or 0)
        end
        local lv = NUM.getPersonalityLevel(total)
        snap[code] = { level = lv, totalExp = total }
    end
    return snap
end

--- 获取维度侧经验快照（UI 用）
---@return table { E={choices=N}, I={...}, ... }
function M.getSideSnapshot()
    local snap = {}
    for side, cnt in pairs(choices) do
        snap[side] = { choices = cnt }
    end
    return snap
end

--- 获取 Lv.2+ 的 MBTI 人格数量（协同作战天赋用）
---@return number
function M.getAdvancedCount()
    local count = 0
    for code, _ in pairs(MBTI_SIDES) do
        if M.getLevel(code) >= 2 then
            count = count + 1
        end
    end
    return count
end

--- 判断玩家 MBTI 类型（结算用）
---@return string mbtiType e.g. "ENFJ"
function M.getMBTIType()
    local result = ""
    for _, dim in ipairs(CFG.DIMENSIONS) do
        local sides = CFG.DIMENSION_SIDES[dim]
        local a, b = choices[sides[1]] or 0, choices[sides[2]] or 0
        if a >= b then
            result = result .. sides[1]
        else
            result = result .. sides[2]
        end
    end
    return result
end

--- 强制设置某兵种的等级（E04 顿悟天赋用）
--- 通过注入维度经验来达到目标等级所需的总经验
---@param code string MBTI 代码
function M.forceLevel(code)
    local sides = MBTI_SIDES[code]
    if not sides then
        print("[Personality] forceLevel: unknown code " .. tostring(code))
        return
    end
    -- 计算当前总经验
    local currentTotal = 0
    for _, s in ipairs(sides) do
        currentTotal = currentTotal + (choices[s] or 0)
    end
    -- Lv.4 需要总经验 ≥ 10（从 NUM.getPersonalityLevel: 10→Lv.4）
    local needed = 10
    if currentTotal < needed then
        -- 平均分配额外经验到4个维度
        local deficit = needed - currentTotal
        local perSide = math.ceil(deficit / #sides)
        for _, s in ipairs(sides) do
            if deficit > 0 then
                local add = math.min(perSide, deficit)
                choices[s] = (choices[s] or 0) + add
                deficit = deficit - add
            end
        end
        print(string.format("[Personality] forceLevel: %s → Lv.4 (injected exp)", code))
    end
end

-- ============================================================================
-- 序列化 / 反序列化（存档系统用）
-- ============================================================================

--- 序列化人格状态
---@return table
function M.serialize()
    return {
        choices = {
            E = choices.E, I = choices.I,
            S = choices.S, N = choices.N,
            T = choices.T, F = choices.F,
            J = choices.J, P = choices.P,
        },
    }
end

--- 从存档恢复人格状态
---@param saved table|nil
function M.deserialize(saved)
    if not saved then
        M.reset()
        return
    end
    choices = saved.choices or { E = 0, I = 0, S = 0, N = 0, T = 0, F = 0, J = 0, P = 0 }
    print(string.format("[Personality] Deserialized: E=%d I=%d S=%d N=%d T=%d F=%d J=%d P=%d",
        choices.E, choices.I, choices.S, choices.N, choices.T, choices.F, choices.J, choices.P))
end

return M
