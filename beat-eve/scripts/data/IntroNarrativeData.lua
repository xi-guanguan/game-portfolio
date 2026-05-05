-- ============================================================================
-- IntroNarrativeData.lua — 战斗前奏叙事文字
-- 每种敌人 2 句随机抽 1 句（boss 固定不随机）
-- ============================================================================

local SeedManager = require("core.SeedManager")

local IntroNarrativeData = {}

---@type table<string, string[]>
IntroNarrativeData.Lines = {
    -- ── 小怪 (tier-0 / tier-1) ──────────────────────────────────
    music_lover = {
        "刚加入音乐社的新人想和你切磋节奏~",
        "抱着吉他的爱好者用节拍向你发出挑战！",
    },
    amateur_singer = {
        "社团里的潜力新人想通过对战提升自己~",
        "刚学会基础节奏的社员\n鼓足勇气拦住了你！",
    },
    street_musician = {
        "社团里的骨干乐手\n要用熟练的节拍压制你~",
        "擅长抓节奏的乐手\n准备用精准跟拍击败你！",
    },
    band_member = {
        "小有名气的校园歌手\n想在赛前检验实力~",
        "舞台经验丰富的歌手\n用节奏博弈发起进攻！",
    },
    -- ── 精英 ────────────────────────────────────────────────────
    elite_band = {
        "乐队的核心主力\n节奏把控力堪称顶尖~",
        "能独当一面的乐队担当要用复杂节拍考验你！",
    },
    transfer_student = {
        "突然出现的转学生\n带着未知的节奏技巧~",
        "传闻擅长多种曲风的转学生主动邀你切磋！",
    },
    -- ── Boss（固定，不随机）────────────────────────────────────
    school_champion = {
        "礼堂的大门已经打开\n聚光灯已经亮起\n这是你的舞台！",
    },
}

--- 获取敌人叙事文字（boss 固定，其他随机抽 1 句）
---@param enemyId string
---@return string|nil
function IntroNarrativeData.Get(enemyId)
    local lines = IntroNarrativeData.Lines[enemyId]
    if not lines or #lines == 0 then return nil end
    if #lines == 1 then return lines[1] end
    return lines[SeedManager.Random("battle", 1, #lines)]
end

return IntroNarrativeData

