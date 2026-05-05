-- ============================================================================
-- LootUtils - 战利品/抽取工具
-- 封装技艺/乐器的品质概率抽取、去重筛选等通用逻辑
-- ============================================================================

local SkillData = require("data.SkillData")
local InstrumentData = require("data.InstrumentData")
local MapData = require("data.MapData")
local GameRun = require("core.GameRun")
local DataOverride = require("core.DataOverride")

local SeedManager = require("core.SeedManager")

local LootUtils = {}

-- ============================================================================
-- 按权重随机选择
-- ============================================================================

--- 按权重表随机选一个 key（排序键保证种子确定性）
---@param weights table { [key] = weight }
---@return string key
local function WeightedPick(weights)
    local sorted = {}
    local total = 0
    for k, w in pairs(weights) do
        sorted[#sorted + 1] = k
        total = total + w
    end
    table.sort(sorted)
    if total <= 0 then
        return sorted[1]
    end
    local roll = SeedManager.Random("loot") * total
    local acc = 0
    for _, k in ipairs(sorted) do
        acc = acc + weights[k]
        if roll <= acc then return k end
    end
    return sorted[#sorted]
end

-- ============================================================================
-- 技艺抽取
-- ============================================================================

--- 按层数概率随机抽取一个技艺 tier
---@param layer number
---@return string tier ("beginner"|"advanced"|"expert")
function LootUtils.RollSkillTier(layer)
    local q = MapData.GetSkillQuality(layer)
    return WeightedPick({
        beginner = q.beginner,
        advanced = q.advanced,
        expert = q.expert,
    })
end

--- 从指定 tier 中随机选一个技艺（排除玩家已有且不可叠加的）
---@param tier string
---@return table|nil skillDef
function LootUtils.PickSkillByTier(tier)
    local pool = SkillData.GetByTier(tier)
    local candidates = {}
    for _, skill in ipairs(pool) do
        -- 排除已持有且不可叠加的
        if not GameRun.HasSkill(skill.id) then
            table.insert(candidates, skill)
        else
            -- 已持有但可叠加 → 仍可选
            local canStack, maxStack = SkillData.IsStackable(skill.id)
            if canStack then
                local current = GameRun.GetSkillStack(skill.id)
                if maxStack == 0 or current < maxStack then
                    table.insert(candidates, skill)
                end
            end
        end
    end
    if #candidates == 0 then return nil end
    return candidates[SeedManager.Random("loot", 1, #candidates)]
end

--- 按层数抽取 N 个不重复的技艺（用于奖励 3 选 1）
---@param layer number
---@param count number
---@return table[] skillDefs
function LootUtils.RollSkills(layer, count)
    local result = {}
    local usedIds = {}
    local attempts = 0
    while #result < count and attempts < 50 do
        attempts = attempts + 1
        local tier = LootUtils.RollSkillTier(layer)
        local skill = LootUtils.PickSkillByTier(tier)
        if skill and not usedIds[skill.id] then
            usedIds[skill.id] = true
            table.insert(result, skill)
        end
    end
    return result
end

--- 随机抽取一个入门技艺（录音房练习用）
---@return table|nil skillDef
function LootUtils.RollBeginnerSkill()
    return LootUtils.PickSkillByTier("beginner")
end

-- ============================================================================
-- 乐器抽取
-- ============================================================================

--- 按层数概率随机抽取一个乐器 tier
---@param layer number
---@return string tier
function LootUtils.RollInstrumentTier(layer)
    local q = MapData.GetInstrumentQuality(layer)
    return WeightedPick({
        common = q.common,
        tuned = q.tuned,
        custom = q.custom,
        legendary = q.legendary,
    })
end

--- 从指定 tier 中随机选一个乐器（排除已拥有）
---@param tier string
---@return table|nil instrumentDef
function LootUtils.PickInstrumentByTier(tier)
    local pool = InstrumentData.GetByTier(tier)
    local candidates = {}
    for _, inst in ipairs(pool) do
        if not GameRun.HasRelic(inst.id) then
            table.insert(candidates, inst)
        end
    end
    if #candidates == 0 then return nil end
    return candidates[SeedManager.Random("loot", 1, #candidates)]
end

--- 按层数随机抽取一个乐器
---@param layer number
---@return table|nil instrumentDef
function LootUtils.RollInstrument(layer)
    local attempts = 0
    while attempts < 20 do
        attempts = attempts + 1
        local tier = LootUtils.RollInstrumentTier(layer)
        local inst = LootUtils.PickInstrumentByTier(tier)
        if inst then return inst end
    end
    -- fallback: 从所有未拥有中随机
    local all = {}
    for _, inst in ipairs(InstrumentData.ALL) do
        if not inst.isStarter and not GameRun.HasRelic(inst.id) then
            table.insert(all, inst)
        end
    end
    if #all == 0 then return nil end
    return all[SeedManager.Random("loot", 1, #all)]
end

-- ============================================================================
-- 商店货物生成
-- ============================================================================

--- 商店默认参数（可通过 DataOverride "shopPrices" 覆盖）
LootUtils.ShopDefaults = {
    -- 技艺价格
    skill_beginner_min = 30,  skill_beginner_max = 50,
    skill_advanced_min = 60,  skill_advanced_max = 90,
    skill_expert_min   = 100, skill_expert_max   = 150,
    -- 乐器价格
    inst_common_min    = 64,  inst_common_max    = 80,
    inst_tuned_min     = 96,  inst_tuned_max     = 128,
    inst_custom_min    = 160, inst_custom_max     = 200,
    inst_legendary_min = 200, inst_legendary_max  = 240,
    -- 典藏概率 (%)
    legendary_pct = 30,
}

--- 获取商店参数（合并 DataOverride 覆盖）
---@return table
function LootUtils.GetShopParams()
    return DataOverride.ApplyFlat("shopPrices", LootUtils.ShopDefaults)
end

--- 生成商店技艺列表 (固定槽位: 2入门 + 1进阶 + 1专精)
---@param layer number
---@return table[] { skillDef, price }
function LootUtils.GenerateShopSkills(layer, count)
    local result = {}
    local usedIds = {}
    local sp = LootUtils.GetShopParams()

    -- 价格表（从覆盖参数读取）
    local PRICES = {
        beginner = { sp.skill_beginner_min, sp.skill_beginner_max },
        advanced = { sp.skill_advanced_min, sp.skill_advanced_max },
        expert   = { sp.skill_expert_min,   sp.skill_expert_max },
    }

    -- 固定槽位: 2入门 + 1进阶 + 1专精
    local slots = { "beginner", "beginner", "advanced", "expert" }

    for _, tier in ipairs(slots) do
        local attempts = 0
        while attempts < 20 do
            attempts = attempts + 1
            local skill = LootUtils.PickSkillByTier(tier)
            if skill and not usedIds[skill.id] then
                usedIds[skill.id] = true
                local priceRange = PRICES[tier] or { 50, 80 }
                local price = SeedManager.Random("loot", priceRange[1], priceRange[2])
                table.insert(result, { def = skill, price = price })
                break
            end
        end
    end
    return result
end

--- 生成商店乐器列表 (固定槽位: 1普通 + 1调校 + 1高级[典藏/定制])
--- 乐器价格已降20%
---@param layer number
---@return table[] { instrumentDef, price }
function LootUtils.GenerateShopInstruments(layer, count)
    local result = {}
    local usedIds = {}
    local sp = LootUtils.GetShopParams()

    -- 价格表（从覆盖参数读取）
    local PRICES = {
        common    = { sp.inst_common_min,    sp.inst_common_max },
        tuned     = { sp.inst_tuned_min,     sp.inst_tuned_max },
        custom    = { sp.inst_custom_min,    sp.inst_custom_max },
        legendary = { sp.inst_legendary_min, sp.inst_legendary_max },
    }

    -- 固定槽位: 1普通 + 1调校 + 1高级(典藏概率可调)
    local highTier
    if SeedManager.Random("loot") < (sp.legendary_pct / 100) then
        highTier = "legendary"
    else
        highTier = "custom"
    end
    local slots = { "common", "tuned", highTier }

    for _, tier in ipairs(slots) do
        local attempts = 0
        while attempts < 20 do
            attempts = attempts + 1
            local inst = LootUtils.PickInstrumentByTier(tier)
            if inst and not usedIds[inst.id] then
                usedIds[inst.id] = true
                local priceRange = PRICES[tier] or { 80, 120 }
                local price = SeedManager.Random("loot", priceRange[1], priceRange[2])
                table.insert(result, { def = inst, price = price })
                break
            end
        end
    end
    return result
end

return LootUtils

