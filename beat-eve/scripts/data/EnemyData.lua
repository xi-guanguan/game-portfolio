-- ============================================================================
-- EnemyData - 敌人配置表
-- 蓄力上限: 普通怪2, 精英3, Boss4
-- 伤害公式: baseDamage + bonusPerCharge * 当前蓄力层数
-- 普通怪无鸣(attackBig)
-- ============================================================================

local EnemyData = {}

EnemyData.Enemies = {
    -- ======== 教学专用: 音乐老师 ========
    music_teacher = {
        id = "music_teacher",
        name = "音乐老师",
        hp = 37,
        tier = "tutorial",
        battleBg = "image/音乐老师新手战斗.jpg",
        rhythmFailChance = 0.5,  -- 教学怪50%跟拍失败，让玩家容易赢
        chargeCap = 1,           -- 不蓄力，每回合直接行动
        baseDamageSmall = 5,
        bonusSmall = 0,
        baseDamageBig = 0,
        bonusBig = 0,
        canAttackBig = false,
        defendBase = 4,
        defendConsecutive = 8,
        aiWeights = {
            charge = 0,          -- 不蓄力
            attackSmall = 50,
            attackBig = 0,
            defend = 50,         -- 高防御比例，拖长战斗让教学有时间
        },
        aiWeightsChargeFull = {
            attackSmall = 50,
            attackBig = 0,
            defend = 50,
        },
        goldReward = 0,          -- 教学战不给金币
        isTutorial = true,       -- 标记教学专用
    },

    -- ======== tier-0: 音乐爱好者 (蓄力上限2, 仅奏, 前3层) ========
    music_lover = {
        id = "music_lover",
        name = "音乐爱好者",
        hp = 45,
        tier = "normal",
        battleBg = "image/音乐爱好者.jpg",
        rhythmFailChance = 0.4,  -- tier-0 40%跟拍失败
        chargeCap = 2,
        baseDamageSmall = 7,
        bonusSmall = 1,
        baseDamageBig = 0,
        bonusBig = 0,
        canAttackBig = false,
        defendBase = 5,
        defendConsecutive = 10,
        aiWeights = {
            charge = 80,
            attackSmall = 10,
            attackBig = 0,
            defend = 10,
        },
        aiWeightsChargeFull = {
            attackSmall = 70,
            attackBig = 0,
            defend = 30,
        },
        goldReward = 15,
    },

    -- ======== tier-1: 社团新人 (蓄力上限2, 仅奏) ========
    amateur_singer = {
        id = "amateur_singer",
        name = "社团新人",
        hp = 108,
        tier = "normal",
        battleBg = "image/社团新人.jpg",
        rhythmFailChance = 0.3,  -- 普通怪30%跟拍失败
        chargeCap = 2,
        baseDamageSmall = 8,
        bonusSmall = 1,
        baseDamageBig = 0,    -- 不可用
        bonusBig = 0,
        canAttackBig = false,
        -- 防御参数 (静 数值化): 普通怪防御较弱
        defendBase = 7,          -- 首次防御护盾/减免
        defendConsecutive = 12,  -- 连续防御护盾/减免
        aiWeights = {
            charge = 70,
            attackSmall = 15,
            attackBig = 0,
            defend = 15,
        },
        goldReward = 15,
    },
    street_musician = {
        id = "street_musician",
        name = "社团乐手",
        hp = 132,
        tier = "normal",
        battleBg = "image/社团乐手.jpg",
        rhythmFailChance = 0.3,  -- 普通怪30%跟拍失败
        chargeCap = 2,
        baseDamageSmall = 8,
        bonusSmall = 1,
        baseDamageBig = 0,
        bonusBig = 0,
        canAttackBig = false,
        defendBase = 7,
        defendConsecutive = 12,
        aiWeights = {
            charge = 70,
            attackSmall = 15,
            attackBig = 0,
            defend = 15,
        },
        goldReward = 20,
    },
    band_member = {
        id = "band_member",
        name = "校园歌手",
        hp = 144,
        tier = "normal",
        battleBg = "image/校园歌手.jpg",
        rhythmFailChance = 0.3,  -- 普通怪30%跟拍失败
        chargeCap = 2,
        baseDamageSmall = 8,
        bonusSmall = 1,
        baseDamageBig = 0,
        bonusBig = 0,
        canAttackBig = false,
        defendBase = 8,          -- 乐队成员稍强
        defendConsecutive = 14,
        aiWeights = {
            charge = 70,
            attackSmall = 15,
            attackBig = 0,
            defend = 15,
        },
        goldReward = 25,
    },

    -- ======== tier-2: 事件战斗弱化精英 ========
    transfer_student = {
        id = "transfer_student",
        name = "神秘转学生",
        hp = 168,
        tier = "elite",
        battleBg = "image/神秘转学生.jpg",
        rhythmFailChance = 0.20,  -- 弱化精英20%跟拍失败
        chargeCap = 3,
        baseDamageSmall = 10,
        bonusSmall = 1,
        baseDamageBig = 14,
        bonusBig = 2,
        canAttackBig = true,
        defendBase = 8,
        defendConsecutive = 14,
        aiWeights = {
            charge = 35,
            attackSmall = 35,
            attackBig = 0,   -- AI动态调整
            defend = 30,
        },
        goldReward = 25,
    },

    -- ======== 精英 (蓄力上限3, 奏+鸣) ========
    elite_band = {
        id = "elite_band",
        name = "乐队主力",
        hp = 216,
        tier = "elite",
        battleBg = "image/校赛精英.jpg",
        rhythmFailChance = 0.15,  -- 精英15%跟拍失败
        chargeCap = 3,
        baseDamageSmall = 12,
        bonusSmall = 2,
        baseDamageBig = 18,
        bonusBig = 3,
        canAttackBig = true,
        defendBase = 9,          -- 精英与玩家基础值持平
        defendConsecutive = 16,  -- 连续防御略低于玩家 (玩家17)
        aiWeights = {
            charge = 30,
            attackSmall = 40,
            attackBig = 0,   -- AI动态调整
            defend = 30,
        },
        goldReward = 40,
    },

    -- ======== Boss (蓄力上限3, 奏+鸣) ========
    school_champion = {
        id = "school_champion",
        name = "校园最强歌姬",
        hp = 400,
        tier = "boss",
        battleBg = "image/校赛boss.jpg",
        rhythmFailChance = 0.05,  -- Boss仅5%跟拍失败
        chargeCap = 4,
        baseDamageSmall = 14,
        bonusSmall = 3,
        baseDamageBig = 28,
        bonusBig = 5,
        canAttackBig = true,
        defendBase = 12,         -- Boss防御最强
        defendConsecutive = 25,  -- 连续防御显著高于玩家 (玩家17)
        aiWeights = {
            charge = 30,
            attackSmall = 40,
            attackBig = 0,   -- AI动态调整
            defend = 30,
        },
        goldReward = 60,
    },
}

--- 获取敌人数据（返回副本，含覆盖）
---@param enemyId string
---@return table|nil
function EnemyData.Get(enemyId)
    local data = EnemyData.Enemies[enemyId]
    if not data then return nil end
    -- 先浅拷贝
    local copy = {}
    for k, v in pairs(data) do
        if type(v) == "table" then
            copy[k] = {}
            for k2, v2 in pairs(v) do copy[k][k2] = v2 end
        else
            copy[k] = v
        end
    end
    -- 应用覆盖
    local DataOverride = require("core.DataOverride")
    return DataOverride.Apply("enemies", enemyId, copy)
end

--- 获取敌人原始数据（不含覆盖，DebugPanel用）
---@param enemyId string
---@return table|nil
function EnemyData.GetRaw(enemyId)
    return EnemyData.Enemies[enemyId]
end

-- 预计算 tier 分组（模块加载时一次性完成）
local tierCache_ = {}
for id, data in pairs(EnemyData.Enemies) do
    local t = data.tier or "normal"
    if not tierCache_[t] then tierCache_[t] = {} end
    tierCache_[t][#tierCache_[t] + 1] = id
end
-- 排序保证种子确定性
for _, list in pairs(tierCache_) do table.sort(list) end

--- 获取指定层级的敌人列表（返回预计算缓存，调用方勿修改）
---@param tier string "normal"|"elite"|"boss"
---@return string[] enemyIds
function EnemyData.GetByTier(tier)
    return tierCache_[tier] or {}
end

local SeedManager = require("core.SeedManager")

--- 随机选一个普通敌人
---@return string enemyId
function EnemyData.RandomNormal()
    local normals = tierCache_["normal"] or {}
    return normals[SeedManager.Random("enemy", 1, #normals)]
end

return EnemyData

