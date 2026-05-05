-- ============================================================================
-- 数据定义：游戏配置、兵种属性、敌方属性、天赋池、题库
-- v0.4.0 GDD 对齐：16 MBTI 人格兵种 + Lv.0-5 + 27 SBTI 敌人
-- ============================================================================

local M = {}

-- ============================================================================
-- 游戏常量
-- ============================================================================
M.GAME = {
    TITLE = "十六人格大战SBTI",
    QUESTIONS_PER_WAVE = 1,    -- 每波答题数（v0.6.0: 2→1）
    BASE_HP = 800,             -- 水晶初始HP (= CRYSTAL_MAX_HP)

    -- 水晶自卫攻击（MOBA风格：近身单体弱攻击）
    CRYSTAL_ATK_DPS      = 8,    -- 水晶攻击DPS（固定，不随波次成长）
    CRYSTAL_ATK_INTERVAL = 1.0,  -- 攻击间隔（秒）
    CRYSTAL_ATK_RANGE    = 60,   -- 攻击范围（逻辑像素，近身自卫）

    -- 敌人围攻水晶
    ENEMY_CRYSTAL_ATK_INTERVAL = 0.5,  -- 敌人攻击水晶间隔（秒）
    IMSB_CRYSTAL_DAMAGE  = 100,  -- IMSB自爆对水晶额外伤害（12.5%）
    DEAD_CRYSTAL_DAMAGE  = 15,   -- DEAD死亡爆炸对水晶伤害
    MAX_UNITS_ON_SCREEN = 80,  -- 同屏最大单位数（16兵种×最高4个=64，留余量）

    -- v0.6.0 新增常量
    WAVE_CLEAR_DURATION = 1.5, -- 波次通关展示时间（秒，范围 0.5-3.0）
    GAME_OVER_DURATION  = 2.0, -- 游戏结束过渡时间（秒，范围 1.0-4.0）
    DEPLOY_TIMEOUT      = 15,  -- 初始部署超时（秒，范围 5-30，仅波1）
    VICTORY_WAVE        = 40,  -- 通关波次（到达此波后触发胜利结算，可选进入无尽模式）

    -- 十字坐标系常量（逻辑像素）—— v0.7.3 再次放大
    -- TOTAL = 1000+500+1000 = 2500×2500
    CENTER_SIZE    = 500,      -- 中央区域边长
    ARM_WIDTH      = 240,      -- 臂廊宽度（容纳6列单位）
    ARM_LENGTH     = 1000,     -- 臂廊长度（v0.7.2: 700→1000，更长纵深）
    CRYSTAL_RADIUS = 30,       -- 水晶碰撞半径
    UNIT_RADIUS    = 18,       -- 单位碰撞半径

    -- 调兵常量
    DEPLOY_SPEED_MULT = 1.5,   -- 调兵移动速度倍率
}

-- ============================================================================
-- 人格等级表 (Lv.0 - Lv.5)  —— GDD v0.4.0 精确值
-- ============================================================================
M.PERSONALITY_LEVELS = {
    [0] = { choicesNeeded = 0,  dpsMult = 1.0, hpMult = 1.0, count = 1, name = "基础" },
    [1] = { choicesNeeded = 1,  dpsMult = 1.3, hpMult = 1.2, count = 1, name = "觉醒" },
    [2] = { choicesNeeded = 3,  dpsMult = 1.8, hpMult = 1.5, count = 2, name = "成长" },
    [3] = { choicesNeeded = 6,  dpsMult = 2.5, hpMult = 2.0, count = 2, name = "强化" },
    [4] = { choicesNeeded = 10, dpsMult = 3.5, hpMult = 2.5, count = 3, name = "精英" },
    [5] = { choicesNeeded = 15, dpsMult = 5.0, hpMult = 3.0, count = 4, name = "极致" },
}

-- ============================================================================
-- MBTI 兵种定义 (16种, 按人格类型)  —— GDD v0.4.0
-- ============================================================================
M.TROOP_TYPES = {
    -- === 突击 (assault) × 4：高攻低HP ===
    ENFP = { id = "ENFP", name = "竞选者", role = "assault",
             sides = {"E","N","F","P"},
             baseDPS = 14, baseHP = 25, speed = 1.5,
             trait = "热情感染，攻击叠加激情后AOE爆发",
             color = {255, 160, 60} },
    ESFP = { id = "ESFP", name = "表演者", role = "assault",
             sides = {"E","S","F","P"},
             baseDPS = 13, baseHP = 28, speed = 1.3,
             trait = "暴击率高，攻击带闪光",
             color = {255, 100, 120} },
    ESTP = { id = "ESTP", name = "企业家", role = "assault",
             sides = {"E","S","T","P"},
             baseDPS = 16, baseHP = 20, speed = 1.4,
             trait = "攻击最高血量最低",
             color = {255, 80, 40} },
    ISTP = { id = "ISTP", name = "鉴赏家", role = "assault",
             sides = {"I","S","T","P"},
             baseDPS = 15, baseHP = 22, speed = 1.3,
             trait = "瞬移到敌人后方偷袭",
             color = {200, 80, 80} },

    -- === 坦克 (tank) × 3：高HP高防 ===
    ENTJ = { id = "ENTJ", name = "指挥官", role = "tank",
             sides = {"E","N","T","J"},
             baseDPS = 8, baseHP = 70, speed = 0.7,
             trait = "高HP，提升友军攻击力",
             color = {100, 60, 180} },
    ESTJ = { id = "ESTJ", name = "总经理", role = "tank",
             sides = {"E","S","T","J"},
             baseDPS = 7, baseHP = 75, speed = 0.6,
             trait = "高HP高防稳定推进",
             color = {80, 80, 160} },
    ISFJ = { id = "ISFJ", name = "守卫者", role = "tank",
             sides = {"I","S","F","J"},
             baseDPS = 5, baseHP = 90, speed = 0.5,
             trait = "最高HP护盾再生",
             color = {60, 120, 200} },

    -- === 远程 (ranged) × 3：远距输出 ===
    INTJ = { id = "INTJ", name = "建筑师", role = "ranged",
             sides = {"I","N","T","J"},
             baseDPS = 12, baseHP = 25, speed = 0.8,
             trait = "高精度单体远程输出",
             color = {100, 180, 255} },
    INTP = { id = "INTP", name = "逻辑学家", role = "ranged",
             sides = {"I","N","T","P"},
             baseDPS = 10, baseHP = 22, speed = 0.8,
             trait = "AOE范围不稳定高上限",
             color = {120, 160, 255} },
    ISTJ = { id = "ISTJ", name = "物流师", role = "ranged",
             sides = {"I","S","T","J"},
             baseDPS = 9, baseHP = 28, speed = 0.9,
             trait = "稳定输出攻速最快",
             color = {80, 140, 200} },

    -- === 治疗 (healer) × 2：回复友军 ===
    ESFJ = { id = "ESFJ", name = "执政官", role = "healer",
             sides = {"E","S","F","J"},
             baseDPS = 4, baseHP = 35, speed = 0.9,
             trait = "回复周围友军HP",
             color = {255, 180, 200} },
    INFP = { id = "INFP", name = "调停者", role = "healer",
             sides = {"I","N","F","P"},
             baseDPS = 3, baseHP = 30, speed = 0.8,
             trait = "持续HoT（持续回血）",
             color = {255, 140, 180} },

    -- === 辅助 (support) × 2：buff友军 ===
    ENFJ = { id = "ENFJ", name = "主人公", role = "support",
             sides = {"E","N","F","J"},
             baseDPS = 6, baseHP = 40, speed = 1.0,
             trait = "鼓舞光环，提升友军攻速",
             color = {255, 200, 80} },
    INFJ = { id = "INFJ", name = "提倡者", role = "support",
             sides = {"I","N","F","J"},
             baseDPS = 5, baseHP = 40, speed = 0.9,
             trait = "为友军施加护盾",
             color = {180, 160, 255} },

    -- === 特殊 (special) × 2：独特机制 ===
    ENTP = { id = "ENTP", name = "辩论家", role = "special",
             sides = {"E","N","T","P"},
             baseDPS = 10, baseHP = 35, speed = 1.0,
             trait = "削弱敌方防御",
             color = {200, 255, 100} },
    ISFP = { id = "ISFP", name = "探险家", role = "special",
             sides = {"I","S","F","P"},
             baseDPS = 11, baseHP = 30, speed = 1.2,
             trait = "隐身突进，攻击后现身",
             color = {160, 200, 120} },
}

-- 角色反查表（天赋系统用）
M.ROLES = {
    assault = { "ENFP", "ESFP", "ESTP", "ISTP" },
    tank    = { "ENTJ", "ESTJ", "ISFJ" },
    ranged  = { "INTJ", "INTP", "ISTJ" },
    healer  = { "ESFJ", "INFP" },
    support = { "ENFJ", "INFJ" },
    special = { "ENTP", "ISFP" },
}

-- 维度列表（轮流出题用）
M.DIMENSIONS = { "EI", "SN", "TF", "JP" }
-- 维度到两侧的映射
M.DIMENSION_SIDES = {
    EI = { "E", "I" },
    SN = { "S", "N" },
    TF = { "T", "F" },
    JP = { "J", "P" },
}

-- ============================================================================
-- SBTI 敌兵定义 (27种 + 1 BOSS)  —— GDD v0.4.0
-- ============================================================================
M.ENEMY_TYPES = {
    -- === 普通 (normal) × 8：教学期/成长期 ===
    DEAD  = { id = "DEAD",  name = "死者",   tier = "normal",
              baseHP = 40,  baseDPS = 5,  speed = 0.6,
              trait = "低速高血量，死后爆炸溅射", firstWave = 1,
              color = {80, 120, 80} },
    MALO  = { id = "MALO",  name = "吗喽",   tier = "normal",
              baseHP = 20,  baseDPS = 4,  speed = 1.4,
              trait = "数量多速度快单体弱", firstWave = 1,
              color = {180, 140, 80} },
    GOGO  = { id = "GOGO",  name = "行者",   tier = "normal",
              baseHP = 25,  baseDPS = 8,  speed = 2.0,
              trait = "高速直线冲锋撞到即伤", firstWave = 2,
              color = {255, 100, 50} },
    POOR  = { id = "POOR",  name = "贫困者", tier = "normal",
              baseHP = 15,  baseDPS = 3,  speed = 1.2,
              trait = "最弱但数量最多淹没阵线", firstWave = 1,
              color = {140, 140, 100} },
    HHHH  = { id = "HHHH",  name = "傻乐者", tier = "normal",
              baseHP = 30,  baseDPS = 5,  speed = 1.0,
              trait = "随机移动难以预判", firstWave = 6,
              color = {255, 200, 60} },
    SOLO  = { id = "SOLO",  name = "孤儿",   tier = "normal",
              baseHP = 35,  baseDPS = 9, speed = 1.3,
              trait = "单体高攻优先攻击落单兵种", firstWave = 6,
              color = {100, 80, 60} },
    ZZZZ  = { id = "ZZZZ",  name = "装死者", tier = "normal",
              baseHP = 45,  baseDPS = 10, speed = 0.6,
              trait = "假死后突然起来偷袭", firstWave = 8,
              color = {100, 100, 140} },
    SHIT  = { id = "SHIT",  name = "愤世者", tier = "normal",
              baseHP = 30,  baseDPS = 8,  speed = 1.0,
              trait = "远程攻击降低我方士气", firstWave = 8,
              color = {140, 100, 60} },

    -- === 精英 (elite) × 9：挑战期 ===
    JOKER = { id = "JOKER", name = "小丑",   tier = "elite",
              baseHP = 50,  baseDPS = 6,  speed = 1.0,
              trait = "嘲讽使我方兵种减速", firstWave = 16,
              color = {255, 80, 80} },
    CTRL  = { id = "CTRL",  name = "拿捏者", tier = "elite",
              baseHP = 55,  baseDPS = 4,  speed = 0.6,
              trait = "控制我方兵种短暂叛变", firstWave = 16,
              color = {200, 60, 200} },
    FAKE  = { id = "FAKE",  name = "伪人",   tier = "elite",
              baseHP = 60,  baseDPS = 9,  speed = 1.0,
              trait = "伪装成MBTI兵种混入队伍", firstWave = 18,
              color = {160, 160, 160} },
    DRUNK = { id = "DRUNK", name = "酒鬼",   tier = "elite",
              baseHP = 80,  baseDPS = 5,  speed = 0.8,
              trait = "高HP移动路径摇摆不定", firstWave = 18,
              color = {160, 100, 60} },
    MONK  = { id = "MONK",  name = "僧人",   tier = "elite",
              baseHP = 70,  baseDPS = 6,  speed = 0.7,
              trait = "受伤越多越强狂暴机制", firstWave = 20,
              color = {180, 160, 100} },
    FUCK  = { id = "FUCK",  name = "草者",   tier = "elite",
              baseHP = 40,  baseDPS = 12, speed = 1.5,
              trait = "狂暴攻速极快但自损HP", firstWave = 20,
              color = {255, 40, 40} },
    MUM   = { id = "MUM",   name = "妈妈",   tier = "elite",
              baseHP = 50,  baseDPS = 2,  speed = 0.8,
              trait = "治疗周围友方敌人", firstWave = 22,
              color = {255, 180, 140} },
    ["LOVE-R"] = { id = "LOVE-R", name = "多情者", tier = "elite",
              baseHP = 45,  baseDPS = 10, speed = 1.0,
              trait = "锁定一个我方兵种不攻击其他人", firstWave = 22,
              color = {255, 100, 160} },
    ["OH-NO"]  = { id = "OH-NO",  name = "哦不人", tier = "elite",
              baseHP = 35,  baseDPS = 7,  speed = 1.2,
              trait = "被击杀时触发恐慌周围敌人加速", firstWave = 24,
              color = {200, 180, 60} },

    -- === 稀有 (rare) × 9：压力期/无尽期 ===
    IMFW  = { id = "IMFW",  name = "废物",   tier = "rare",
              baseHP = 100, baseDPS = 9, speed = 0.8,
              trait = "高攻高防免疫控制效果", firstWave = 26,
              color = {200, 40, 40} },
    IMSB  = { id = "IMSB",  name = "傻者",   tier = "rare",
              baseHP = 60,  baseDPS = 5,  speed = 1.5,
              trait = "自爆型冲到阵线中央自爆AOE", firstWave = 26,
              color = {255, 140, 0} },
    SEXY  = { id = "SEXY",  name = "尤物",   tier = "rare",
              baseHP = 45,  baseDPS = 4,  speed = 1.0,
              trait = "魅惑使我方兵种暂时无法攻击", firstWave = 28,
              color = {255, 80, 200} },
    ["ATM-ER"] = { id = "ATM-ER", name = "送钱者", tier = "rare",
              baseHP = 50,  baseDPS = 6,  speed = 1.2,
              trait = "击杀后掉落额外天赋经验", firstWave = 28,
              color = {255, 215, 0} },
    ["DIOR-S"] = { id = "DIOR-S", name = "屌丝",   tier = "rare",
              baseHP = 70,  baseDPS = 10, speed = 0.9,
              trait = "现实打击，无视护盾直接造成真实伤害", firstWave = 30,
              color = {180, 140, 255} },
    OJBK  = { id = "OJBK",  name = "无所谓人", tier = "rare",
              baseHP = 150, baseDPS = 3,  speed = 0.3,
              trait = "极高HP移速极慢", firstWave = 30,
              color = {120, 120, 180} },
    ["THIN-K"] = { id = "THIN-K", name = "思考者", tier = "rare",
              baseHP = 55,  baseDPS = 2,  speed = 0.8,
              trait = "为周围敌方加护盾", firstWave = 32,
              color = {140, 180, 200} },
    WOC   = { id = "WOC",   name = "握草人", tier = "rare",
              baseHP = 40,  baseDPS = 8,  speed = 1.3,
              trait = "被击中概率闪避", firstWave = 32,
              color = {180, 255, 100} },
    ["THAN-K"] = { id = "THAN-K", name = "感恩者", tier = "rare",
              baseHP = 50,  baseDPS = 5,  speed = 0.9,
              trait = "被击杀时回复其他敌人HP", firstWave = 34,
              color = {100, 200, 160} },

    -- === BOSS × 1 ===
    BOSS  = { id = "BOSS",  name = "领导者", tier = "boss",
              baseHP = 200, baseDPS = 15, speed = 0.4,
              trait = "终极BOSS高攻高防多阶段战斗", firstWave = 5,
              color = {255, 215, 0} },
}

-- ============================================================================
-- 波次编排表 (前40波)  —— GDD v0.4.0 四阶段
-- ============================================================================
M.WAVE_TABLE = {
    -- 教学期 1-5：普通敌人（MALO、DEAD、POOR、GOGO）
    [1]  = { enemies = {{"MALO", 3}, {"POOR", 2}}, isBoss = false },
    [2]  = { enemies = {{"MALO", 3}, {"POOR", 2}, {"GOGO", 1}}, isBoss = false },
    [3]  = { enemies = {{"DEAD", 1}, {"MALO", 3}, {"POOR", 2}}, isBoss = false },
    [4]  = { enemies = {{"DEAD", 2}, {"GOGO", 2}, {"MALO", 2}}, isBoss = false },
    [5]  = { enemies = {{"DEAD", 2}, {"GOGO", 2}, {"MALO", 3}, {"POOR", 3}, {"BOSS", 1}}, isBoss = true, bossType = "BOSS", bossName = "BOS" },

    -- 成长期 6-15：普通敌人全开（+HHHH、SOLO、ZZZZ、SHIT）
    [6]  = { enemies = {{"HHHH", 2}, {"MALO", 3}, {"POOR", 2}}, isBoss = false },
    [7]  = { enemies = {{"SOLO", 1}, {"DEAD", 2}, {"GOGO", 2}}, isBoss = false },
    [8]  = { enemies = {{"ZZZZ", 1}, {"SHIT", 1}, {"MALO", 3}}, isBoss = false },
    [9]  = { enemies = {{"HHHH", 2}, {"SOLO", 1}, {"DEAD", 2}}, isBoss = false },
    [10] = { enemies = {{"ZZZZ", 2}, {"SHIT", 2}, {"HHHH", 2}, {"SOLO", 1}, {"BOSS", 1}}, isBoss = true, bossType = "BOSS", bossName = "BOSS" },
    [11] = { enemies = {{"SOLO", 2}, {"SHIT", 2}, {"DEAD", 2}}, isBoss = false },
    [12] = { enemies = {{"ZZZZ", 2}, {"HHHH", 2}, {"GOGO", 2}}, isBoss = false },
    [13] = { enemies = {{"MALO", 2}, {"DEAD", 1}, {"HHHH", 1}, {"SOLO", 1}, {"ZZZZ", 1}, {"SHIT", 1}}, isBoss = false },
    [14] = { enemies = {{"SHIT", 3}, {"SOLO", 2}, {"ZZZZ", 2}}, isBoss = false },
    [15] = { enemies = {{"DEAD", 2}, {"SOLO", 2}, {"SHIT", 2}, {"ZZZZ", 2}, {"HHHH", 2}, {"BOSS", 1}}, isBoss = true, bossType = "BOSS", bossName = "BOSSS" },

    -- 挑战期 16-25：精英敌人（JOKER、CTRL、FAKE、DRUNK等）
    [16] = { enemies = {{"JOKER", 1}, {"CTRL", 1}, {"MALO", 4}}, isBoss = false },
    [17] = { enemies = {{"FAKE", 1}, {"DRUNK", 1}, {"DEAD", 3}}, isBoss = false },
    [18] = { enemies = {{"JOKER", 1}, {"CTRL", 1}, {"FAKE", 1}, {"SOLO", 2}}, isBoss = false },
    [19] = { enemies = {{"MONK", 1}, {"FUCK", 1}, {"ZZZZ", 2}, {"SHIT", 2}}, isBoss = false },
    [20] = { enemies = {{"JOKER", 2}, {"CTRL", 1}, {"DRUNK", 1}, {"MONK", 1}, {"FUCK", 1}, {"BOSS", 1}}, isBoss = true, bossType = "BOSS", bossName = "BOSSSS" },
    [21] = { enemies = {{"MUM", 1}, {"FAKE", 2}, {"SOLO", 2}}, isBoss = false },
    [22] = { enemies = {{"LOVE-R", 1}, {"OH-NO", 1}, {"CTRL", 1}, {"JOKER", 2}}, isBoss = false },
    [23] = { enemies = {{"MUM", 1}, {"DRUNK", 2}, {"MONK", 1}, {"FUCK", 1}}, isBoss = false },
    [24] = { enemies = {{"LOVE-R", 1}, {"OH-NO", 1}, {"FAKE", 2}, {"CTRL", 2}}, isBoss = false },
    [25] = { enemies = {{"JOKER", 1}, {"CTRL", 1}, {"FAKE", 1}, {"DRUNK", 1}, {"MONK", 1}, {"FUCK", 1}, {"MUM", 1}, {"BOSS", 1}}, isBoss = true, bossType = "BOSS", bossName = "BOSSSSS" },

    -- 压力期 26-35：稀有敌人（IMFW、IMSB、DIOR-S等）
    [26] = { enemies = {{"IMFW", 1}, {"IMSB", 1}, {"CTRL", 2}}, isBoss = false },
    [27] = { enemies = {{"SEXY", 1}, {"ATM-ER", 1}, {"FAKE", 2}, {"DRUNK", 2}}, isBoss = false },
    [28] = { enemies = {{"DIOR-S", 1}, {"IMFW", 1}, {"MONK", 2}}, isBoss = false },
    [29] = { enemies = {{"OJBK", 1}, {"THIN-K", 1}, {"FUCK", 2}, {"MUM", 1}}, isBoss = false },
    [30] = { enemies = {{"IMFW", 1}, {"IMSB", 1}, {"SEXY", 1}, {"DIOR-S", 1}, {"OJBK", 1}, {"BOSS", 1}}, isBoss = true, bossType = "BOSS", bossName = "BO S×6" },
    [31] = { enemies = {{"WOC", 1}, {"THAN-K", 1}, {"CTRL", 2}, {"FAKE", 2}}, isBoss = false },
    [32] = { enemies = {{"THIN-K", 1}, {"IMFW", 1}, {"IMSB", 1}, {"DRUNK", 2}}, isBoss = false },
    [33] = { enemies = {{"SEXY", 1}, {"DIOR-S", 1}, {"WOC", 1}, {"THAN-K", 1}, {"MONK", 2}}, isBoss = false },
    [34] = { enemies = {{"ATM-ER", 1}, {"OJBK", 1}, {"IMFW", 1}, {"FUCK", 2}}, isBoss = false },
    [35] = { enemies = {{"IMFW", 2}, {"DIOR-S", 1}, {"SEXY", 1}, {"OJBK", 1}, {"IMSB", 1}, {"BOSS", 1}}, isBoss = true, bossType = "BOSS", bossName = "BO S×7" },

    -- 极限期 36-40：全精英+稀有混编
    [36] = { enemies = {{"IMFW", 2}, {"DIOR-S", 1}, {"FAKE", 3}}, isBoss = false },
    [37] = { enemies = {{"IMSB", 2}, {"WOC", 2}, {"THAN-K", 2}, {"CTRL", 2}}, isBoss = false },
    [38] = { enemies = {{"SEXY", 2}, {"THIN-K", 1}, {"OJBK", 1}, {"MONK", 2}}, isBoss = false },
    [39] = { enemies = {{"IMFW", 1}, {"IMSB", 1}, {"SEXY", 1}, {"DIOR-S", 1}, {"WOC", 1}, {"THAN-K", 1}, {"ATM-ER", 1}, {"OJBK", 1}}, isBoss = false },
    [40] = { enemies = {{"IMFW", 2}, {"DIOR-S", 2}, {"SEXY", 1}, {"IMSB", 1}, {"BOSS", 1}}, isBoss = true, bossType = "BOSS", bossName = "BO S×8" },
}

-- ============================================================================
-- BOSS HP 倍率表
-- ============================================================================
--- BOSS HP 倍率（v0.9.47.1 全波次BOSS数值重做）
--- baseHP=200 × 倍率 × waveMult → 波5≈513 / 波10≈1175 / 波20≈2260 / 波40≈4410
--- 设计目标：每个BOSS在当前波次阵容下20-40秒可击杀（含阵亡衰减）
M.BOSS_HP_MULT = {
    [5] = 1.5, [10] = 2.5, [15] = 3, [20] = 2.5,
    [25] = 2,  [30] = 2,   [35] = 2, [40] = 1.5,
}

-- ============================================================================
-- 天赋池  —— target → targetRole 迁移
-- ============================================================================
M.TALENTS = {
    -- 普通 (N)
    { id = "N01", name = "打鸡血",   rarity = "N", desc = "全员亢奋！攻击+10%",          category = "attack",  value = 0.10 },
    { id = "N02", name = "厚脸皮",   rarity = "N", desc = "骂不哭打不疼，HP+10%",        category = "survive", value = 0.10 },
    { id = "N03", name = "迟到狂魔", rarity = "N", desc = "DDL是第一生产力！移速+10%",   category = "speed",   value = 0.10 },
    { id = "N04", name = "社牛发疯", rarity = "N", desc = "冲锋型人格暴走，攻击+15%",    category = "attack",  value = 0.15, targetRole = "assault" },
    { id = "N05", name = "阴暗角落", rarity = "N", desc = "角落里默默发力，攻击+15%",     category = "attack",  value = 0.15, targetRole = "ranged" },
    { id = "N06", name = "情绪价值", rarity = "N", desc = "共情能力拉满，治愈效果+15%",   category = "attack",  value = 0.15, targetRole = "healer" },
    { id = "N07", name = "嘴硬",     rarity = "N", desc = "我没事！死不认输，HP+15%",     category = "survive", value = 0.15, targetRole = "tank" },
    { id = "N08", name = "键盘侠",   rarity = "N", desc = "打字速度拉满！攻速+8%",       category = "aspeed",  value = 0.08 },
    { id = "N09", name = "创可贴",   rarity = "N", desc = "贴一下就不疼了，水晶回血80",   category = "special", value = 80 },
    { id = "N10", name = "人格分裂", rarity = "N", desc = "一个人活成一支队伍，随机+1",   category = "count",   value = 1 },
    -- 稀有 (R) — 波5+
    { id = "R01", name = "毒舌",     rarity = "R", desc = "每句话都是暴击！暴击率+15%",   category = "crit",    value = 0.15, minWave = 5 },
    { id = "R02", name = "扎心了",   rarity = "R", desc = "伤害翻倍但很真实，暴击伤害+50%", category = "crit",  value = 0.50, minWave = 5 },
    { id = "R03", name = "幕后大佬", rarity = "R", desc = "不出面但拿捏全场，攻击+25%",   category = "attack",  value = 0.25, minWave = 5, targetRole = "ranged" },
    { id = "R04", name = "皮糙肉厚", rarity = "R", desc = "脸皮和护甲一样硬，前排HP+30%", category = "survive", value = 0.30, minWave = 5, targetRole = {"assault", "tank"} },
    { id = "R05", name = "吸血鬼",   rarity = "R", desc = "击败敌人回复水晶HP+8",         category = "special", value = 8,    minWave = 5 },
    { id = "R06", name = "团建狂魔", rarity = "R", desc = "每有Lv.2+人格，全军攻击+5%",   category = "attack",  value = 0.05, minWave = 5 },
    { id = "R07", name = "破罐破摔", rarity = "R", desc = "水晶HP越低攻击越高(缺50%→+15%)", category = "attack",  value = 0.30, minWave = 5 },
    { id = "R08", name = "叫人",     rarity = "R", desc = "我叫人了啊！所有人格+1",       category = "count",   value = 1,    minWave = 5 },
    -- 史诗 (E) — 波10+
    { id = "E01", name = "集体发疯", rarity = "E", desc = "精神状态超好！全军攻击+30%",         category = "attack",  value = 0.30, minWave = 10 },
    { id = "E02", name = "传播焦虑", rarity = "E", desc = "emo是会传染的，溅射伤害30%",         category = "effect",  value = 0.30, minWave = 10 },
    { id = "E03", name = "燃烧自己", rarity = "E", desc = "卷死对面也卷死自己，DPS+25%但水晶每波-5%HP", category = "attack", value = 0.25, minWave = 10 },
    { id = "E04", name = "顿悟",     rarity = "E", desc = "某个人格突然想通了！随机突破Lv.4",    category = "special", value = 5.0,  minWave = 10 },
    { id = "E05", name = "磨洋工",   rarity = "E", desc = "急什么呀～敌方减速25%，己方攻速+20%", category = "aspeed",  value = 0.20, minWave = 10 },
    { id = "E06", name = "MBTI传教", rarity = "E", desc = "你也来测一下！最强人格加成扩展全军",   category = "special", value = 1,    minWave = 10 },
    -- ── P1-A 新增机制型天赋 ──
    { id = "N11", name = "弹幕强化", rarity = "N", desc = "远程攻击发射双发，伤害×0.6每发",    category = "effect",  value = 2,    targetRole = "ranged" },
    { id = "N12", name = "荆棘甲",   rarity = "N", desc = "受击反弹20%伤害给攻击者",          category = "effect",  value = 0.20 },
    { id = "R09", name = "连锁闪电", rarity = "R", desc = "攻击跳跃2个额外敌人(30%伤害)",     category = "effect",  value = 0.30, minWave = 5 },
    { id = "R10", name = "铁壁",     rarity = "R", desc = "前排阻挡数+1, 被攻击时受伤-30%",   category = "effect",  value = 0.30, minWave = 5, targetRole = "tank" },
    { id = "E07", name = "冰冻新星", rarity = "E", desc = "每20秒全屏冻结敌人2秒",            category = "effect",  value = 2.0,  minWave = 10 },
    { id = "E08", name = "灵魂收割", rarity = "E", desc = "击杀积累灵魂，满50释放全屏AOE",    category = "effect",  value = 50,   minWave = 10 },
    { id = "E09", name = "分身术",   rarity = "E", desc = "随机3个人格各产生1个分身(30秒)",    category = "special", value = 3,    minWave = 10 },
}

-- 天赋抽取概率
M.TALENT_RARITY_WEIGHTS = {
    N = 60,
    R = 30,
    E = 10,
}

-- ============================================================================
-- 题库 (每题: dimension, sideA描述, sideB描述)
-- A → 维度左侧 (E/S/T/J)，B → 维度右侧 (I/N/F/P)
-- v0.8.0: 91题（EI:22, SN:22, TF:23, JP:24），来源：公开 MBTI 93 题 ×2 去重改写
-- ============================================================================
M.QUESTIONS = {
    -- ========== EI维度 (22题) ==========
    { dim = "EI", textA = "人越多越好玩，气氛最重要", textB = "三五好友刚好，聊得深才有意思",
      question = "周末聚会，你的理想人数？" },
    { dim = "EI", textA = "随时准备好，说走就走", textB = "给我点时间，我得先做好心理准备",
      question = "朋友突然约你出门" },
    { dim = "EI", textA = "主动找人聊天，不然太无聊了", textB = "享受独处时光，终于可以安静了",
      question = "一个人在家时" },
    { dim = "EI", textA = "大声讨论，思维碰撞才有火花", textB = "先自己想好，再找机会表达",
      question = "开会时你的风格" },
    { dim = "EI", textA = "开放办公区，随时能聊两句", textB = "独立空间，不被打扰最高效",
      question = "理想的工作环境" },
    { dim = "EI", textA = "先说出来，边说边理清思路", textB = "想清楚了再说，避免说错话",
      question = "遇到问题时" },
    { dim = "EI", textA = "去热闹的地方，感受城市活力", textB = "找个安静角落，享受片刻宁静",
      question = "午休时间你会" },
    { dim = "EI", textA = "跟大家一起嗨，越热闹越开心", textB = "找个角落坐着，观察大家就好",
      question = "公司团建时" },
    { dim = "EI", textA = "拉个群聊，大家一起出主意", textB = "私聊靠谱的朋友，听听建议",
      question = "需要做决定时" },
    { dim = "EI", textA = "认识新朋友，扩展社交圈", textB = "维护老朋友，深度比广度重要",
      question = "社交策略上" },
    { dim = "EI", textA = "马上回复，保持对话流畅", textB = "想好再回，或者干脆晚点回",
      question = "收到消息时" },
    { dim = "EI", textA = "充电完成，准备下一场", textB = "电量耗尽，需要独处充电",
      question = "社交活动结束后" },
    { dim = "EI", textA = "组局召集人，负责活跃气氛", textB = "安静参与者，偶尔发表看法",
      question = "在朋友圈里你是" },
    { dim = "EI", textA = "语音通话，说话更方便", textB = "文字聊天，可以慢慢组织语言",
      question = "线上沟通偏好" },
    { dim = "EI", textA = "面对面聊，看表情听语气", textB = "发邮件吧，我需要时间思考",
      question = "工作沟通方式" },
    { dim = "EI", textA = "跟同事聊天，增进感情", textB = "戴上耳机，沉浸在自己的世界",
      question = "通勤路上" },
    { dim = "EI", textA = "约朋友一起，有人陪更有动力", textB = "一个人去，按自己节奏来",
      question = "想去健身房" },
    { dim = "EI", textA = "去朋友推荐的热门店", textB = "找个没人知道的私藏小店",
      question = "探店偏好" },
    { dim = "EI", textA = "实时直播，跟观众互动", textB = "录好视频，精心剪辑后发布",
      question = "如果要做自媒体" },
    { dim = "EI", textA = "多人合作项目，集思广益", textB = "独立负责模块，自主把控",
      question = "项目分工时" },
    { dim = "EI", textA = "现场脱口秀，即兴发挥", textB = "写成文章，仔细推敲每个字",
      question = "分享观点的方式" },
    { dim = "EI", textA = "热闹的音乐节，人群中狂欢", textB = "安静的展览馆，独自欣赏",
      question = "周末活动选择" },

    -- ========== SN维度 (22题) ==========
    { dim = "SN", textA = "看具体数据和案例，要有真凭实据", textB = "看整体趋势和可能性，把握大方向",
      question = "评估新方案时" },
    { dim = "SN", textA = "先处理眼前的，一步一个脚印", textB = "先想想长远目标，规划大方向",
      question = "安排工作时" },
    { dim = "SN", textA = "写实风格，细节还原很重要", textB = "抽象艺术，感受意境就好",
      question = "欣赏艺术作品" },
    { dim = "SN", textA = "按照食谱精确操作，分量要准", textB = "凭感觉随意发挥，创造新口味",
      question = "做饭的方式" },
    { dim = "SN", textA = "关注实际功能，好用最重要", textB = "喜欢概念设计，创意很酷",
      question = "选购产品时" },
    { dim = "SN", textA = "基于过往经验，这样最稳妥", textB = "尝试新思路，说不定有惊喜",
      question = "解决问题时" },
    { dim = "SN", textA = "详细的执行方案，每步都清楚", textB = "灵活的框架思路，随机应变",
      question = "制定计划时" },
    { dim = "SN", textA = "专注手头任务，一件件完成", textB = "思考关联影响，看整体格局",
      question = "工作方式上" },
    { dim = "SN", textA = "具体案例和故事，容易理解", textB = "理论模型和框架，便于迁移",
      question = "学习新知识" },
    { dim = "SN", textA = "传统经典款，经过时间检验", textB = "创新概念款，引领新潮流",
      question = "购物偏好" },
    { dim = "SN", textA = "查看详细配置，对比具体参数", textB = "了解设计理念，感受整体定位",
      question = "选购电子产品" },
    { dim = "SN", textA = "按部就班完成，确保不出错", textB = "寻找创新空间，做点不一样的",
      question = "执行任务时" },
    { dim = "SN", textA = "记录具体事实，还原真实情况", textB = "提炼核心观点，把握本质规律",
      question = "写报告时" },
    { dim = "SN", textA = "实用技能培训，马上能用上", textB = "思维方法课程，提升认知层次",
      question = "选择课程时" },
    { dim = "SN", textA = "关注当下体验，享受此时此刻", textB = "思考深层含义，探寻背后道理",
      question = "看电影时" },
    { dim = "SN", textA = "真实故事改编，贴近生活", textB = "科幻奇幻题材，想象力丰富",
      question = "选择书籍类型" },
    { dim = "SN", textA = "解决实际问题，立竿见影", textB = "探索新的可能，开拓思路",
      question = "研究方向上" },
    { dim = "SN", textA = "优化现有流程，提高效率", textB = "重新设计方案，彻底革新",
      question = "改进工作时" },
    { dim = "SN", textA = "积累实践经验，熟能生巧", textB = "学习理论知识，融会贯通",
      question = "提升能力的方式" },
    { dim = "SN", textA = "关注细节品质，精益求精", textB = "把握整体效果，不纠结细节",
      question = "完成作品时" },
    { dim = "SN", textA = "实地考察体验，眼见为实", textB = "研究背景资料，了解文化内涵",
      question = "旅行准备时" },
    { dim = "SN", textA = "处理具体事务，解决实际问题", textB = "思考战略方向，制定长远规划",
      question = "理想的工作内容" },

    -- ========== TF维度 (23题) ==========
    { dim = "TF", textA = "分析利弊得失，选最优解", textB = "考虑大家感受，寻求共识",
      question = "团队决策时" },
    { dim = "TF", textA = "直接指出问题，对事不对人", textB = "委婉提出建议，照顾对方情绪",
      question = "给反馈时" },
    { dim = "TF", textA = "公平公正最重要，规则面前人人平等", textB = "因人而异也可以，理解特殊情况",
      question = "处理争议时" },
    { dim = "TF", textA = "逻辑清晰有道理，论证充分", textB = "真诚动人有温度，情感共鸣",
      question = "评价演讲时看重" },
    { dim = "TF", textA = "解决方案和建议，帮他们分析", textB = "倾听和陪伴，给予情感支持",
      question = "朋友诉苦时" },
    { dim = "TF", textA = "数据和逻辑，用事实说话", textB = "故事和情感，打动人心",
      question = "说服别人时" },
    { dim = "TF", textA = "能力和业绩，结果导向", textB = "态度和努力，过程也重要",
      question = "评价同事时" },
    { dim = "TF", textA = "效率优先，快速推进", textB = "和谐优先，大家都舒服",
      question = "团队管理理念" },
    { dim = "TF", textA = "真话虽然扎心，但有助成长", textB = "善意的谎言，保护对方感受",
      question = "面对真话与善意" },
    { dim = "TF", textA = "坚持原则，哪怕得罪人", textB = "灵活变通，维护关系和谐",
      question = "原则与人情冲突时" },
    { dim = "TF", textA = "竞争才有进步，优胜劣汰", textB = "合作更加重要，共同成长",
      question = "对竞争的看法" },
    { dim = "TF", textA = "理性分析，找出最优方案", textB = "跟随直觉，相信第一感觉",
      question = "做选择时" },
    { dim = "TF", textA = "表达想法观点，言之有物", textB = "分享感受心情，拉近距离",
      question = "聊天内容偏好" },
    { dim = "TF", textA = "解决问题为主，情绪次要", textB = "先处理情绪，再谈问题",
      question = "处理冲突时" },
    { dim = "TF", textA = "奖惩分明，规则透明", textB = "因材施教，个性化管理",
      question = "团队激励方式" },
    { dim = "TF", textA = "挑战性目标，追求卓越", textB = "舒适的氛围，开心最重要",
      question = "理想的工作环境" },
    { dim = "TF", textA = "客观中立，不带个人色彩", textB = "感同身受，理解各方立场",
      question = "调解矛盾时" },
    { dim = "TF", textA = "严谨的逻辑推理，层层递进", textB = "生动的案例故事，触动人心",
      question = "写作风格偏好" },
    { dim = "TF", textA = "批判性思维，找出不足", textB = "欣赏性思维，发现亮点",
      question = "评价作品时" },
    { dim = "TF", textA = "成就和突破，创造价值", textB = "关系和连接，温暖人心",
      question = "人生追求上" },
    { dim = "TF", textA = "专业能力强，技术过硬", textB = "人格魅力足，亲和力强",
      question = "欣赏的领导类型" },
    { dim = "TF", textA = "就事论事，解决问题", textB = "先安抚情绪，建立信任",
      question = "客户投诉时" },
    { dim = "TF", textA = "追求真理，不怕争议", textB = "追求和谐，避免冲突",
      question = "表达观点时" },

    -- ========== JP维度 (24题) ==========
    { dim = "JP", textA = "提前做好计划，有条不紊", textB = "走一步看一步，随机应变",
      question = "安排旅行时" },
    { dim = "JP", textA = "立即处理，不喜欢拖延", textB = "最后期限前完成就行",
      question = "对待截止日期" },
    { dim = "JP", textA = "整理好再开始，环境影响效率", textB = "无所谓，乱中有序也挺好",
      question = "工作环境要求" },
    { dim = "JP", textA = "按计划执行，确保可控", textB = "随性发挥，保持弹性",
      question = "执行项目时" },
    { dim = "JP", textA = "早做决定，然后全力执行", textB = "保留选项，看情况再说",
      question = "面对选择时" },
    { dim = "JP", textA = "完成任务的满足感", textB = "探索过程的新发现",
      question = "工作中更享受" },
    { dim = "JP", textA = "制定详细计划，分解到每天", textB = "设定大致方向，灵活调整",
      question = "长期目标管理" },
    { dim = "JP", textA = "准时是基本素养，提前到更好", textB = "稍微晚点没关系，别太死板",
      question = "对待约会时间" },
    { dim = "JP", textA = "一件事做完再做下一件", textB = "多任务并行，换着做不无聊",
      question = "任务处理方式" },
    { dim = "JP", textA = "确定的结果，心里有底", textB = "开放的可能，充满惊喜",
      question = "你更喜欢" },
    { dim = "JP", textA = "整理归类，方便查找", textB = "大概记得在哪，用时再找",
      question = "文件管理习惯" },
    { dim = "JP", textA = "例行安排，形成习惯", textB = "即兴安排，保持新鲜",
      question = "周末时间" },
    { dim = "JP", textA = "先做重要紧急的，优先级明确", textB = "看心情和状态，弹性安排",
      question = "任务优先级" },
    { dim = "JP", textA = "合同条款，白纸黑字", textB = "君子协定，相互信任",
      question = "合作方式偏好" },
    { dim = "JP", textA = "规范流程，标准化操作", textB = "灵活处理，因地制宜",
      question = "工作方法上" },
    { dim = "JP", textA = "完成度高，追求完美", textB = "速度够快，差不多就行",
      question = "交付标准上" },
    { dim = "JP", textA = "固定作息，规律生活", textB = "随心而动，自由安排",
      question = "生活节奏上" },
    { dim = "JP", textA = "明确的指导，清晰的要求", textB = "自由发挥空间，创意无限",
      question = "接受任务时希望" },
    { dim = "JP", textA = "系统化整理，结构清晰", textB = "灵感式记录，随时补充",
      question = "做笔记的方式" },
    { dim = "JP", textA = "关闭所有待办，清零的快感", textB = "永远有新想法，不断尝试",
      question = "一天结束时" },
    { dim = "JP", textA = "稳定可预期，按部就班", textB = "充满变化，每天不同",
      question = "理想的生活状态" },
    { dim = "JP", textA = "严格遵守流程，确保合规", textB = "适度灵活变通，提高效率",
      question = "面对规章制度" },
    { dim = "JP", textA = "目标导向，结果为王", textB = "过程导向，体验至上",
      question = "做事的驱动力" },
    { dim = "JP", textA = "尽早确定，减少变数", textB = "保持开放，拥抱变化",
      question = "对待未来规划" },
}

return M
