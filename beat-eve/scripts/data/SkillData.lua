-- ============================================================================
-- SkillData - 全部 32 个技艺的数据定义
-- 入门 13 / 进阶 13 / 专精 6
-- v2.1: 等级调整 + 数值重平衡 + 叠加封顶 + 7个新技艺
-- ============================================================================

local SkillData = {}

--- 等级常量
SkillData.TIER = {
    BEGINNER = "beginner",   -- 入门
    ADVANCED = "advanced",   -- 进阶
    EXPERT   = "expert",     -- 专精
}

--- 等级显示名
SkillData.TIER_LABEL = {
    beginner = T("tier.beginner"),
    advanced = T("tier.advanced"),
    expert   = T("tier.expert"),
}

--- 等级颜色
SkillData.TIER_COLOR = {
    beginner = { 120, 200, 120, 255 },
    advanced = { 100, 160, 255, 255 },
    expert   = { 255, 160, 60, 255 },
}

--- 全部技艺定义
--- stackable: false=不可叠加, number=最大叠加层数 (0=无上限)
SkillData.ALL = {
    -- ========== 入门级 (14) ==========
    {
        id = "quick_beat",
        name = "加速拍",
        tier = "beginner",
        stackable = 3,
        description = "跟拍判定窗口扩大8%/层",
        detail = "判定窗口越大，跟拍越容易成功。每层+8%，最多3层(+24%)。",
        icon = "Textures/skills/quick_beat.png",
        params = { windowPerStack = { label = "窗口%/层", value = 0.08, min = 0, max = 0.3, step = 0.01, pct = true } },
    },
    {
        id = "forte",
        name = "强音",
        tier = "beginner",
        stackable = 5,
        description = "奏+3/层",
        detail = "每层使奏(轻击)+3。最多5层。",
        icon = "Textures/skills/forte.png",
        params = { dmgPerStack = { label = "奏伤害/层", value = 3, min = 0, max = 10 } },
    },
    {
        id = "accent",
        name = "重音",
        tier = "beginner",
        stackable = 4,
        description = "鸣基础伤害+5/层",
        detail = "每层使鸣(重击)的基础伤害+5。最多4层: 21→26→31→36。",
        icon = "Textures/skills/accent.png",
        params = { dmgPerStack = { label = "伤害/层", value = 5, min = 0, max = 15 } },
    },
    {
        id = "groove",
        name = "拍感",
        tier = "beginner",
        stackable = false,
        description = "3/3 PERFECT后首攻伤害+7",
        detail = "跟拍阶段3拍全部PERFECT命中后，下回合的第一次攻击(奏或鸣)额外+7伤害，消耗后需再次触发。",
        icon = "Textures/skills/groove.png",
        params = { bonusDmg = { label = "首攻加伤", value = 7, min = 0, max = 20 } },
    },
    {
        id = "piano_touch",
        name = "弱音",
        tier = "beginner",
        stackable = 3,
        description = "静护盾+4/层",
        detail = "使用静(防御)时护盾值额外+4/层，最多3层(+12)。",
        icon = "Textures/skills/piano_touch.png",
        params = { shieldPerStack = { label = "护盾/层", value = 4, min = 0, max = 10 } },
    },
    {
        id = "prelude",
        name = "前奏",
        tier = "advanced",
        stackable = 2,
        description = "战斗开始时自动蓄力+1",
        detail = "每场战斗开局自动获得1层蓄力，省去首回合蓄力，可直接出奏。可叠加（最多2层），每层+1蓄力。",
        icon = "Textures/skills/prelude.png",
        params = { charge = { label = "开局蓄力", value = 1, min = 0, max = 5 } },
    },
    {
        id = "echo",
        name = "回响",
        tier = "beginner",
        stackable = false,
        description = "奏/鸣命中蓄力中目标额外+5伤害",
        detail = "当敌方本回合选择音(蓄力)而你选择了奏(轻击)或鸣(重击)，命中时额外造成5点伤害。奖励正确预判。",
        icon = "Textures/skills/echo.png",
        params = { bonusDmg = { label = "额外伤害", value = 5, min = 0, max = 20 } },
    },
    {
        id = "fermata",
        name = "坚定",
        tier = "beginner",
        stackable = false,
        description = "攻击命中时回复4节奏感(HP)",
        detail = "每次攻击(奏或鸣)命中敌方时(未被完全格挡)，回复4点节奏感(HP)。稳定的续航手段。",
        icon = "Textures/skills/fermata.png",
        params = { heal = { label = "回复HP", value = 4, min = 0, max = 10 } },
    },
    {
        id = "encore",
        name = "安可",
        tier = "beginner",
        stackable = 3,
        description = "胜利时回复14节奏感(HP)/层",
        detail = "每场战斗胜利后回复14节奏感(HP)/层。最多3层(42节奏感(HP))，是多场战斗间的续航手段。",
        icon = "Textures/skills/encore.png",
        params = { healPerStack = { label = "回复/层", value = 14, min = 0, max = 50 } },
    },
    {
        id = "offbeat",
        name = "翻盘",
        tier = "beginner",
        stackable = false,
        description = "跟拍失败后翻盘攻击+6",
        detail = "翻盘攻击: 上回合跟拍失败后，若本回合跟拍成功，本回合攻击伤害+6。跌倒后爬起来更强!",
        icon = "Textures/skills/offbeat.png",
        params = { bonusDmg = { label = "翻盘加伤", value = 6, min = 0, max = 20 } },
    },
    {
        id = "adagio",
        name = "柔板",
        tier = "beginner",
        stackable = false,
        description = "连续静每隔一回合护盾翻倍",
        detail = "连续使用静时，第2、4、6...次的护盾翻倍。中断连续静后重新计数。",
        icon = "Textures/skills/adagio.png",
        params = { requiredRounds = { label = "需连续回合", value = 1, min = 1, max = 5 } },
    },
    {
        id = "beat_chain",
        name = "节拍链",
        tier = "beginner",
        stackable = 3,
        description = "跟拍成功每层50%触发：随机+1攻或+1防，失败重置(叠奏)",
        detail = "每次跟拍成功时，每层独立50%判定是否生效；生效则再50%随机+1攻击或+1防御(累计)。跟拍失败时全部重置。叠奏：每多一层多一次独立双重50%判定，期望加成翻倍。",
        icon = "Textures/skills/beat_chain.png",
        params = { bonusPerHit = { label = "加成/次", value = 1, min = 0, max = 5 } },
    },
    {
        id = "buildup",
        name = "蓄势",
        tier = "beginner",
        stackable = false,
        description = "满蓄力时静护盾额外+8",
        detail = "蓄力达到上限时使用静(防御)，护盾额外+8。满蓄力不一定要攻击，也可以坚守。",
        icon = "Textures/skills/buildup.png",
        params = { shieldBonus = { label = "护盾加成", value = 8, min = 0, max = 50 } },
    },
    {
        id = "vitality",
        name = "强健",
        tier = "beginner",
        stackable = false,
        keynote = true,
        description = "获得时节奏感(HP)上限+12",
        detail = "获得时节奏感(HP)上限永久+12，并立即回复12节奏感(HP)。简单直接的生存提升。",
        icon = "Textures/skills/vitality.png",
        params = { maxHpGain = { label = "HP上限+", value = 12, min = 0, max = 50 } },
    },

    -- ========== 进阶级 (10) ==========
    {
        id = "syncopation",
        name = "切分",
        tier = "advanced",
        stackable = false,
        description = "交替攻击(奏/鸣)第二击+7",
        detail = "连续两回合使用不同攻击(如先奏后鸣，或先鸣后奏)，第二次攻击额外+7伤害。",
        icon = "Textures/skills/syncopation.png",
        params = { bonusDmg = { label = "交替加伤", value = 7, min = 0, max = 20 } },
    },
    {
        id = "chord",
        name = "和弦",
        tier = "advanced",
        stackable = false,
        description = "满蓄力鸣伤害x1.3",
        detail = "蓄力达到上限(通常3层)时使用鸣，最终伤害x1.3(向下取整)。3层鸣:30x1.3=39。",
        icon = "Textures/skills/chord.png",
        params = { multiplier = { label = "伤害倍率", value = 0.3, min = 0, max = 1, step = 0.05, pct = true } },
    },
    {
        id = "crescendo",
        name = "渐强",
        tier = "advanced",
        stackable = false,
        description = "每三回合攻击+1累加(战斗内)",
        detail = "每过三个回合，攻击伤害+1。第3回合+1，第6回合+2...战斗越久越强，战斗结束后重置。",
        icon = "Textures/skills/crescendo.png",
        params = { dmgPerRound = { label = "加伤/回合", value = 1, min = 0, max = 5 }, roundsRequired = { label = "需回合数", value = 3, min = 1, max = 5 } },
    },
    {
        id = "staccato",
        name = "跳音",
        tier = "advanced",
        stackable = false,
        description = "连续奏交替免蓄力(0101)",
        detail = "连续奏命中时交替免费: 第1次付费→第2次免费→第3次付费→第4次免费...被防御或中断则重置。",
        icon = "Textures/skills/staccato.png",
    },
    {
        id = "harmonics",
        name = "泛音",
        tier = "advanced",
        stackable = false,
        description = "防御成功时回复9节奏感(HP)",
        detail = "使用静时若敌方攻击了你(奏或鸣)，即为防御成功，回复9节奏感(HP)。敌方蓄力/防御时不触发。",
        icon = "Textures/skills/harmonics.png",
        params = { heal = { label = "回复HP", value = 9, min = 0, max = 25 } },
    },
    {
        id = "variation",
        name = "变奏",
        tier = "advanced",
        stackable = false,
        description = "3种不同行动后效果x1.5",
        detail = "连续3回合使用3种不同行动(音/奏/鸣/静各算一种)，第3回合攻击/防御效果x1.5。蓄力时不加成。跟拍失败重新计数。",
        icon = "Textures/skills/variation.png",
        params = { multiplier = { label = "效果倍率", value = 1.5, min = 1, max = 3, step = 0.1 }, requiredTypes = { label = "需行动种数", value = 3, min = 2, max = 4 } },
    },
    {
        id = "overdrive",
        name = "增幅",
        tier = "advanced",
        stackable = false,
        keynote = true,
        description = "蓄力上限+1",
        detail = "蓄力上限从3提升到4，解锁更高伤害区间。奏(7+2×4=15)，鸣(18+4×4=34)。纯增益，无副作用。",
        icon = "Textures/skills/overdrive.png",
        params = { chargeCapBonus = { label = "蓄力上限+", value = 1, min = 0, max = 3 } },
    },
    {
        id = "finale",
        name = "终章",
        tier = "advanced",
        stackable = false,
        description = "节奏感(HP)<=30%时攻击伤害x1.5",
        detail = "当你的节奏感(HP)降到最大值的30%以下时，所有攻击伤害x1.5。背水一战的翻盘之力!",
        icon = "Textures/skills/finale.png",
        params = { hpThreshold = { label = "HP阈值%", value = 0.30, min = 0.05, max = 0.5, step = 0.05, pct = true }, multiplier = { label = "伤害倍率", value = 0.5, min = 0, max = 2, step = 0.1, pct = true } },
    },
    {
        id = "rest",
        name = "休止",
        tier = "advanced",
        stackable = false,
        description = "满蓄力空蓄回复19节奏感(HP)+5自动护盾",
        detail = "蓄力已满时选择音(不获得蓄力)，回复19节奏感(HP)并立即获得5自动护盾（无需使用静）。满蓄力后的第三条路。",
        icon = "Textures/skills/rest.png",
        params = { heal = { label = "回复HP", value = 19, min = 0, max = 50 }, shield = { label = "护盾", value = 5, min = 0, max = 30 } },
    },
    {
        id = "warspirit",
        name = "战意",
        tier = "advanced",
        stackable = false,
        description = "每进入新战斗节奏感(HP)上限+7",
        detail = "每进入一场新战斗时，节奏感(HP)上限永久+7并立即回复7节奏感(HP)。越到后期越强的长线投资。",
        icon = "Textures/skills/warspirit.png",
        params = { maxHpGain = { label = "HP上限+", value = 7, min = 0, max = 20 } },
    },

    -- ========== 专精级 (7) ==========
    {
        id = "improvise",
        name = "即兴",
        tier = "expert",
        stackable = false,
        description = "PERFECT跟拍获得随机增益(含自动护盾)",
        detail = "跟拍阶段每个PERFECT判定，下回合获得一个随机增益(攻击+4/自动护盾+5/回复6节奏感(HP))。跟拍失败则下回合全部不触发。",
        icon = "Textures/skills/improvise.png",
        params = { dmgBuff = { label = "攻击增益", value = 4, min = 0, max = 15 }, defBuff = { label = "自动护盾增益", value = 5, min = 0, max = 50 }, healBuff = { label = "回复增益", value = 6, min = 0, max = 25 } },
    },
    {
        id = "distortion",
        name = "破音",
        tier = "advanced",
        stackable = false,
        keynote = true,
        description = "50%概率破防，\"静\"的护盾永久-4",
        detail = "攻击时50%概率无视敌方防御直接造成伤害。代价：获得后\"静\"(防御)产生的护盾值永久-4。与圆号等护盾惩罚叠加计算。",
        icon = "Textures/skills/distortion.png",
        params = { shieldPenalty = { label = "护盾惩罚", value = 4, min = 0, max = 20 }, pierceChance = { label = "穿透概率", value = 0.5, min = 0, max = 1 } },
    },
    {
        id = "tremolo",
        name = "轮指",
        tier = "expert",
        stackable = false,
        description = "奏命中2次后连奏(免蓄力x1.5)",
        detail = "奏累计命中2次后(战斗内)，下一次奏变为'连奏':免消耗蓄力且伤害x1.5，然后重置计数(001循环)。",
        icon = "Textures/skills/tremolo.png",
        params = { hitsRequired = { label = "需命中次数", value = 2, min = 1, max = 5 }, multiplier = { label = "伤害倍率", value = 0.5, min = 0, max = 2, step = 0.1, pct = true } },
    },
    {
        id = "counterpoint",
        name = "对位",
        tier = "expert",
        stackable = false,
        description = "防御时反弹50%伤害",
        detail = "使用静防御敌方攻击时，反弹敌方原始伤害的50%。纯增益，不再限制弱音。",
        icon = "Textures/skills/counterpoint.png",
        params = { reflectPct = { label = "反弹%", value = 0.5, min = 0, max = 1, step = 0.05, pct = true } },
    },
    {
        id = "resonance",
        name = "共鸣",
        tier = "expert",
        stackable = false,
        description = "蓄力>=2时所有效果+20%",
        detail = "蓄力层数>=2时，所有伤害/护盾/回复效果+20%(向下取整)。蓄力<2时加成消失。",
        icon = "Textures/skills/resonance.png",
        params = { bonusPct = { label = "加成%", value = 0.20, min = 0, max = 0.5, step = 0.05, pct = true }, chargeReq = { label = "需蓄力层", value = 2, min = 1, max = 5 } },
    },
    {
        id = "afterglow",
        name = "余韵",
        tier = "advanced",
        stackable = false,
        description = "蓄力时额外回复7节奏感(HP)",
        detail = "每次选择音(蓄力)时，除了蓄力+1外，还回复7点节奏感(HP)。蓄力不再是空转。",
        icon = "Textures/skills/afterglow.png",
        params = { heal = { label = "回复HP", value = 7, min = 0, max = 20 } },
    },
    {
        id = "deathknell",
        name = "绝响",
        tier = "expert",
        stackable = false,
        description = "奏击杀对手时节奏感(HP)上限+9",
        detail = "使用奏击杀对手时，节奏感(HP)上限永久+9并立即回复9节奏感(HP)。只有奏击杀才触发，鸣击杀不算。",
        icon = "Textures/skills/deathknell.png",
        params = { maxHpGain = { label = "HP上限+", value = 9, min = 0, max = 25 } },
    },
    {
        id = "ghost_style",
        name = "幽灵风格",
        tier = "expert",
        stackable = false,
        description = "防消耗1蓄力但本次无敌",
        detail = "使用静(防御)时消耗1层蓄力，但本回合变为无敌，完全免疫所有敌方攻击伤害(不依赖护盾)。",
        icon = "Textures/skills/ghost_style.png",
        params = { chargeCost = { label = "蓄力消耗", value = 1, min = 0, max = 3 } },
    },
}

-- 建立 ID 索引
SkillData._byId = {}
for _, skill in ipairs(SkillData.ALL) do
    SkillData._byId[skill.id] = skill
end

--- 根据 ID 获取技艺定义（含 Debug 覆盖）
---@param id string
---@return table|nil
function SkillData.Get(id)
    local original = SkillData._byId[id]
    if not original then return nil end
    local DataOverride = require("core.DataOverride")
    return DataOverride.Apply("skills", id, original)
end

--- 获取技艺原始数据（不含覆盖，DebugPanel 用）
---@param id string
---@return table|nil
function SkillData.GetRaw(id)
    return SkillData._byId[id]
end

--- 获取指定等级的所有技艺
---@param tier string
---@return table[]
function SkillData.GetByTier(tier)
    local result = {}
    for _, skill in ipairs(SkillData.ALL) do
        local merged = SkillData.Get(skill.id) or skill
        if merged.tier == tier then
            table.insert(result, merged)
        end
    end
    return result
end

--- 检查技艺是否可叠加
---@param id string
---@return boolean canStack
---@return number maxStack (0=无上限, false=不可叠加)
function SkillData.IsStackable(id)
    local def = SkillData.Get(id)
    if not def then return false, 0 end
    if def.stackable == false then return false, 0 end
    return true, def.stackable
end

--- 检查技艺是否为基调（永久生效，不占槽位）
---@param id string
---@return boolean
function SkillData.IsKeynote(id)
    local def = SkillData.Get(id)
    return def and def.keynote == true
end

-- ============================================================================
-- 关键词字典（十二律系统）
-- ============================================================================

--- 全局关键词释义字典，所有场景共用
SkillData.KeywordDict = {
    ["基调"] = "永久生效，不占槽位",
    ["叠奏"] = "同名技艺全部层数激活",
    ["钉选"] = "每场战斗必定入选",
    ["永恒"] = "不可被调音移除",
}

--- 关键词对应的显示颜色 { r, g, b } — 统一橙色
SkillData.KeywordColors = {
    ["基调"] = { 255, 140, 60 },   -- 橙色
    ["叠奏"] = { 255, 140, 60 },   -- 橙色
    ["钉选"] = { 255, 140, 60 },   -- 橙色
    ["永恒"] = { 255, 140, 60 },   -- 橙色
}

--- 游戏核心术语释义字典（与技艺属性词分开存储）
SkillData.GameTermDict = {
    ["音"]       = "蓄力行动，增加1层蓄力（默认上限3）",
    ["奏"]       = "轻击，消耗2层蓄力，基础伤害7+2×蓄力层数",
    ["鸣"]       = "重击，消耗3层蓄力，基础伤害18+4×蓄力层数",
    ["静"]       = "防御，获得护盾减免伤害（基础9，连续17）",
    ["蓄力"]     = "攻击前积累的能量层数，影响奏/鸣伤害",
    ["护盾"]     = "防御产生的伤害减免值，回合结束消失",
    ["跟拍"]     = "跟随音乐节拍点击，判定为PERFECT/HIT/MISS",
    ["PERFECT"]  = "完美判定（±50ms），可触发乐器和技艺特殊效果",
    ["HIT"]      = "成功判定（±120ms），允许选择行动",
    ["MISS"]     = "判定失败，失去本拍行动机会",
    ["节奏感"]   = "生命值(HP)，降至0则战斗失败",
    ["COMBO"]    = "PERFECT连击次数，部分乐器/技艺依赖此数值",
    ["基本功"]   = "跨战斗永久攻击加成（来自练习房与定制架子鼓）",
    ["自动护盾"] = "回合开始自动获得的护盾，无需使用静",
}

--- 游戏术语统一显示颜色 — 青色（与橙色属性词区分）
SkillData.GAME_TERM_COLOR = { 100, 200, 255 }

--- 查询词条释义（技艺属性优先，再查游戏术语）
---@param word string 词条名
---@return table|nil  { text=释义, color={r,g,b}, category="keyword"|"term" }
function SkillData.LookupTerm(word)
    if SkillData.KeywordDict[word] then
        return {
            text = SkillData.KeywordDict[word],
            color = SkillData.KeywordColors[word] or { 255, 140, 60 },
            category = "keyword",
        }
    end
    if SkillData.GameTermDict[word] then
        return {
            text = SkillData.GameTermDict[word],
            color = SkillData.GAME_TERM_COLOR,
            category = "term",
        }
    end
    return nil
end

--- 获取技艺拥有的词条列表
---@param id string 技艺 ID
---@return string[] 词条名列表（如 {"基调"} 或 {"叠奏"} 或 {}）
function SkillData.GetKeywords(id)
    local def = SkillData.Get(id)
    if not def then return {} end
    local keywords = {}
    if def.keynote then
        table.insert(keywords, "基调")
    end
    if def.stackable and def.stackable ~= false then
        table.insert(keywords, "叠奏")
    end
    if def.pinned then
        table.insert(keywords, "钉选")
    end
    if def.eternal then
        table.insert(keywords, "永恒")
    end
    return keywords
end

return SkillData

