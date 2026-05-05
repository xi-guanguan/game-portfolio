-- ============================================================================
-- PortraitData - 角色立绘路径管理
-- 按 tier 分组，每组有 male/female 变体，随机选取
-- ============================================================================

local SeedManager = require("core.SeedManager")

local PortraitData = {}

--- 主角立绘（固定）
PortraitData.Hero = "image/hero_portrait.png"

--- 敌方立绘池（按 tier 分组）
PortraitData.EnemyPool = {
    normal = {
        { m = "image/enemy_singer_m.png", f = "image/enemy_singer_f.png" },
    },
    elite = {
        { m = "image/enemy_elite_m.png", f = "image/enemy_elite_f.png" },
    },
    boss = {
        { m = "image/enemy_boss_m.png", f = "image/enemy_boss_f.png" },
    },
}

--- 特定敌人的专属立绘（优先级高于 tier 池）
--- path: 立绘路径, bottomOffset: 底部偏移百分比（负值=下移）
PortraitData.SpecificEnemy = {
    transfer_student = { path = "image/转学生.png", bottomOffset = -15, gender = "f" },
    music_teacher    = { path = "image/yyls_portrait_compressed.png", gender = "f" },
}

--- 获取敌方立绘路径（随机性别）
---@param tier string "normal"|"elite"|"boss"
---@param enemyId? string 敌人ID，用于匹配专属立绘
---@return string path, string gender, number bottomOffset 底部偏移百分比（0=默认）
function PortraitData.GetEnemyPortrait(tier, enemyId)
    -- 专属立绘优先
    if enemyId and PortraitData.SpecificEnemy[enemyId] then
        local entry = PortraitData.SpecificEnemy[enemyId]
        -- 专属敌人使用固定性别（如有），否则随机
        local gender
        if entry.gender then
            gender = entry.gender
        else
            ---@diagnostic disable-next-line: missing-parameter
            gender = SeedManager.Random("enemy") < 0.5 and "m" or "f"
        end
        return entry.path, gender, entry.bottomOffset or 0
    end
    local pool = PortraitData.EnemyPool[tier] or PortraitData.EnemyPool.normal
    local pair = pool[SeedManager.Random("enemy", 1, #pool)]
    ---@diagnostic disable-next-line: missing-parameter
    local gender = SeedManager.Random("enemy") < 0.5 and "m" or "f"
    return pair[gender], gender, 0
end

return PortraitData

