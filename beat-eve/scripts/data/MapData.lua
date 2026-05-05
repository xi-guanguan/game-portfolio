-- ============================================================================
-- MapData - 地图节点类型定义与品质概率表
-- v3: 18层竖向网状结构，6种节点类型（前3层tier-0入门区）
-- ============================================================================

local MapData = {}

-- ============================================================================
-- 节点类型定义
-- ============================================================================

---@alias NodeType "battle"|"elite"|"rest"|"shop"|"encounter"|"boss"

MapData.NodeTypes = {
    battle = {
        id = "battle",
        label = T("node.battle"),
        icon = "\u{1F3A4}",       -- 🎤
        color = { 180, 170, 200, 255 },
    },
    elite = {
        id = "elite",
        label = T("node.elite"),
        icon = "\u{1F451}",       -- 👑
        color = { 255, 215, 0, 255 },
    },
    rest = {
        id = "rest",
        label = T("node.rest"),
        icon = "\u{1F3B9}",       -- 🎹
        color = { 100, 220, 180, 255 },
    },
    shop = {
        id = "shop",
        label = T("node.shop"),
        icon = "\u{1F3EA}",       -- 🏪
        color = { 255, 180, 80, 255 },
    },
    encounter = {
        id = "encounter",
        label = T("node.encounter"),
        icon = "\u{2753}",        -- ❓
        color = { 200, 160, 255, 255 },
    },
    boss = {
        id = "boss",
        label = T("node.boss"),
        icon = "\u{1F525}",       -- 🔥
        color = { 255, 80, 80, 255 },
    },
}

-- ============================================================================
-- 层级配置（18层: 1-3入门区, 4-17正式区, 18Boss）
-- ============================================================================

MapData.TOTAL_LAYERS = 18

--- 每层节点数量配置
--- 返回 { min, max } 或固定值
---@param layer number
---@return number min
---@return number max
function MapData.GetNodeCount(layer)
    if layer == 1 then return 3, 4 end       -- 起点3-4个（杀戮尖塔风格多起点）
    if layer == 2 then return 3, 4 end       -- tier-0区域
    if layer == 3 then return 3, 4 end       -- tier-0区域
    if layer == 4 then return 3, 4 end       -- 正式区展开
    if layer == 5 then return 3, 4 end       -- 保持丰富
    if layer == 17 then return 2, 3 end      -- Boss前休息（原14）
    if layer == 18 then return 1, 1 end      -- Boss固定1个（原15）
    return 2, 4                               -- 其余层 2-4个
end

--- 获取倒计时天数
---@param layer number
---@return number
function MapData.GetCountdownDay(layer)
    return 19 - layer
end

--- 获取倒计时颜色
---@param layer number
---@return table rgba
function MapData.GetCountdownColor(layer)
    local day = MapData.GetCountdownDay(layer)
    if day >= 10 then
        return { 255, 255, 255, 255 }         -- 白色（平静）
    elseif day >= 5 then
        return { 255, 230, 100, 255 }         -- 黄色（紧迫）
    elseif day >= 2 then
        return { 255, 140, 60, 255 }          -- 橙红色（紧张）
    else
        return { 255, 215, 0, 255 }           -- 金色（决战）
    end
end

-- ============================================================================
-- 节点类型概率权重
-- ============================================================================

--- 基础权重（非固定层的节点）
MapData.BaseWeights = {
    battle    = 40,
    encounter = 25,
    rest      = 12,
    elite     = 10,
    shop      =  5,
}

--- 后半段调整（Layer 10+）
MapData.LateGameAdjust = {
    battle = -5,
    elite  = 5,
}

-- ============================================================================
-- 敌人难度缩放
-- ============================================================================

MapData.DifficultyScale = {
    { layerMin = 1,  layerMax = 3,  hpScale = 1.0,  dmgScale = 1.0,  goldMin = 10, goldMax = 20 },  -- tier-0 入门（不缩放）
    { layerMin = 4,  layerMax = 7,  hpScale = 1.0,  dmgScale = 1.0,  goldMin = 10, goldMax = 15 },
    { layerMin = 8,  layerMax = 10, hpScale = 1.1,  dmgScale = 1.05, goldMin = 15, goldMax = 20 },
    { layerMin = 11, layerMax = 13, hpScale = 1.2,  dmgScale = 1.1,  goldMin = 18, goldMax = 25 },
    { layerMin = 14, layerMax = 16, hpScale = 1.3,  dmgScale = 1.15, goldMin = 22, goldMax = 30 },
}

--- 获取某层的难度数据（含覆盖）
---@param layer number
---@return table|nil { hpScale, dmgScale, goldMin, goldMax }
function MapData.GetDifficulty(layer)
    local DataOverride = require("core.DataOverride")
    local arr = DataOverride.ApplyArray("mapDifficulty", MapData.DifficultyScale)
    for _, d in ipairs(arr) do
        if layer >= d.layerMin and layer <= d.layerMax then
            return d
        end
    end
    return arr[#arr]
end

-- ============================================================================
-- 品质概率表（按层数递增）
-- ============================================================================

--- 技艺品质概率（按比例缩放至18层）
MapData.SkillQualityByLayer = {
    { layerMin = 1,  layerMax = 5,  beginner = 80, advanced = 18, expert = 2 },
    { layerMin = 6,  layerMax = 9,  beginner = 60, advanced = 30, expert = 10 },
    { layerMin = 10, layerMax = 13, beginner = 45, advanced = 38, expert = 17 },
    { layerMin = 14, layerMax = 17, beginner = 30, advanced = 42, expert = 28 },
}

--- 乐器品质概率（按比例缩放至18层）
MapData.InstrumentQualityByLayer = {
    { layerMin = 1,  layerMax = 5,  common = 85, tuned = 15, custom = 0,  legendary = 0 },
    { layerMin = 6,  layerMax = 9,  common = 60, tuned = 30, custom = 10, legendary = 0 },
    { layerMin = 10, layerMax = 13, common = 40, tuned = 35, custom = 20, legendary = 5 },
    { layerMin = 14, layerMax = 17, common = 25, tuned = 35, custom = 28, legendary = 12 },
}

--- 获取某层的技艺品质概率（含覆盖）
---@param layer number
---@return table { beginner, advanced, expert }
function MapData.GetSkillQuality(layer)
    local DataOverride = require("core.DataOverride")
    local arr = DataOverride.ApplyArray("mapSkillQuality", MapData.SkillQualityByLayer)
    for _, q in ipairs(arr) do
        if layer >= q.layerMin and layer <= q.layerMax then
            return q
        end
    end
    return arr[#arr]
end

--- 获取某层的乐器品质概率（含覆盖）
---@param layer number
---@return table { common, tuned, custom, legendary }
function MapData.GetInstrumentQuality(layer)
    local DataOverride = require("core.DataOverride")
    local arr = DataOverride.ApplyArray("mapInstrumentQuality", MapData.InstrumentQualityByLayer)
    for _, q in ipairs(arr) do
        if layer >= q.layerMin and layer <= q.layerMax then
            return q
        end
    end
    return arr[#arr]
end

-- ============================================================================
-- 普通敌人池（按层数分配）
-- ============================================================================

MapData.NormalEnemyPool = {
    { layerMin = 1,  layerMax = 3,  pool = { "music_lover" } },                       -- tier-0 入门
    { layerMin = 4,  layerMax = 7,  pool = { "amateur_singer", "street_musician" } },
    { layerMin = 8,  layerMax = 10, pool = { "street_musician", "band_member" } },
    { layerMin = 11, layerMax = 13, pool = { "band_member" } },
    { layerMin = 14, layerMax = 16, pool = { "band_member" } },
}

MapData.EliteEnemyPool = { "elite_band" }
MapData.BossEnemyPool = { "school_champion" }

--- 获取某层的普通敌人池（含覆盖）
---@param layer number
---@return string[]
function MapData.GetNormalEnemies(layer)
    local DataOverride = require("core.DataOverride")
    local arr = DataOverride.ApplyArray("mapEnemyPool", MapData.NormalEnemyPool)
    for _, e in ipairs(arr) do
        if layer >= e.layerMin and layer <= e.layerMax then
            return e.pool
        end
    end
    return { "band_member" }
end

--- 获取节点类型基础权重（含覆盖）
---@return table { battle, encounter, rest, elite, shop }
function MapData.GetBaseWeights()
    local DataOverride = require("core.DataOverride")
    return DataOverride.ApplyFlat("mapBaseWeights", MapData.BaseWeights)
end

return MapData

