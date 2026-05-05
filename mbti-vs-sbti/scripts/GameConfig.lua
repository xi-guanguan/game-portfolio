-- GameConfig.lua
-- 十六人格大战SBTI 全部游戏配置
-- 兵种数据、题目库、关卡配置、数值平衡

local M = {}

-- ============================================================================
-- 屏幕与战场
-- ============================================================================
M.FIELD = {
    -- 战场区域（相对于屏幕高度的比例）
    TOP_HUD_RATIO = 0.08,       -- 顶部HUD区域
    BATTLE_RATIO = 0.55,        -- 战场区域
    QUIZ_RATIO = 0.37,          -- 底部答题区域

    -- 基地
    BASE_WIDTH = 60,
    BASE_HEIGHT = 80,
    BASE_HP = 100,

    -- 兵种行军
    LANE_COUNT = 3,             -- 3条兵道
    UNIT_SIZE = 24,             -- 兵种大小（像素）
    SPAWN_OFFSET = 40,          -- 出生点距基地的偏移
}

-- ============================================================================
-- MBTI 维度定义
-- ============================================================================
M.DIMENSIONS = {
    { id = "EI", name = "能量", optA = "E", optB = "I", nameA = "外向", nameB = "内向" },
    { id = "SN", name = "感知", optA = "S", optB = "N", nameA = "实感", nameB = "直觉" },
    { id = "TF", name = "判断", optA = "T", optB = "F", nameA = "思考", nameB = "情感" },
    { id = "JP", name = "生活", optA = "J", optB = "P", nameA = "计划", nameB = "即兴" },
}

-- ============================================================================
-- MBTI 兵种配置（玩家侧）
-- ============================================================================
M.MBTI_UNITS = {
    -- E/I 维度
    E = {
        name = "突击兵",
        emoji = "⚔️",
        color = { 255, 80, 80 },
        levels = {
            { hp = 30, atk = 15, speed = 80, desc = "冲锋陷阵" },
            { hp = 50, atk = 25, speed = 90, desc = "精英突击" },
            { hp = 80, atk = 40, speed = 100, desc = "狂战士", special = "攻击时有20%几率双击" },
        }
    },
    I = {
        name = "守卫",
        emoji = "🛡️",
        color = { 80, 130, 255 },
        levels = {
            { hp = 60, atk = 8, speed = 40, desc = "坚守阵地" },
            { hp = 100, atk = 12, speed = 45, desc = "铁壁守卫" },
            { hp = 150, atk = 18, speed = 50, desc = "不动如山", special = "受击时有30%几率格挡" },
        }
    },
    -- S/N 维度
    S = {
        name = "弓箭手",
        emoji = "🏹",
        color = { 80, 200, 80 },
        levels = {
            { hp = 25, atk = 12, speed = 50, range = 120, desc = "精准射击" },
            { hp = 35, atk = 20, speed = 55, range = 150, desc = "神射手" },
            { hp = 50, atk = 30, speed = 60, range = 180, desc = "连弩手", special = "攻击速度翻倍" },
        }
    },
    N = {
        name = "法师",
        emoji = "✨",
        color = { 180, 80, 255 },
        levels = {
            { hp = 20, atk = 18, speed = 45, range = 100, aoe = 30, desc = "魔法新手" },
            { hp = 30, atk = 30, speed = 50, range = 120, aoe = 45, desc = "元素法师" },
            { hp = 45, atk = 45, speed = 55, range = 140, aoe = 60, desc = "大魔导师", special = "AOE伤害" },
        }
    },
    -- T/F 维度
    T = {
        name = "工程师",
        emoji = "🔧",
        color = { 255, 180, 0 },
        levels = {
            { hp = 35, atk = 10, speed = 35, desc = "修修补补", buff_atk = 5 },
            { hp = 50, atk = 15, speed = 40, desc = "战地工程师", buff_atk = 10 },
            { hp = 70, atk = 20, speed = 45, desc = "首席架构师", special = "给周围友军加攻击", buff_atk = 15 },
        }
    },
    F = {
        name = "治疗师",
        emoji = "💚",
        color = { 80, 220, 180 },
        levels = {
            { hp = 30, atk = 5, speed = 40, desc = "绿手指", heal = 5 },
            { hp = 45, atk = 8, speed = 45, desc = "白衣天使", heal = 10 },
            { hp = 65, atk = 12, speed = 50, desc = "生命守护者", special = "持续回血", heal = 15 },
        }
    },
    -- J/P 维度
    J = {
        name = "将军",
        emoji = "👑",
        color = { 255, 215, 0 },
        levels = {
            { hp = 45, atk = 12, speed = 50, desc = "小队长", aura_range = 60, aura_boost = 0.1 },
            { hp = 70, atk = 18, speed = 55, desc = "指挥官", aura_range = 80, aura_boost = 0.2 },
            { hp = 100, atk = 25, speed = 60, desc = "元帅", special = "范围增攻", aura_range = 100, aura_boost = 0.3 },
        }
    },
    P = {
        name = "刺客",
        emoji = "🗡️",
        color = { 150, 50, 200 },
        levels = {
            { hp = 20, atk = 25, speed = 100, desc = "暗影新手" },
            { hp = 30, atk = 40, speed = 110, desc = "无声杀手" },
            { hp = 45, atk = 60, speed = 120, desc = "幻影刺客", special = "有几率瞬移到后排" },
        }
    },
}

-- ============================================================================
-- SBTI 敌人配置
-- ============================================================================
M.SBTI_UNITS = {
    MALOU = {
        name = "吗喽",
        emoji = "🐒",
        color = { 180, 130, 60 },
        hp = 15, atk = 8, speed = 70,
        desc = "数量多速度快",
    },
    DEAD = {
        name = "死者",
        emoji = "💀",
        color = { 100, 100, 100 },
        hp = 80, atk = 15, speed = 25,
        desc = "缓慢但耐打",
    },
    JOKER = {
        name = "小丑",
        emoji = "🤡",
        color = { 255, 50, 50 },
        hp = 30, atk = 12, speed = 55,
        desc = "减速我方",
        debuff_slow = 0.3,
    },
    SHIT = {
        name = "愤世者",
        emoji = "💩",
        color = { 139, 90, 43 },
        hp = 25, atk = 18, speed = 45,
        desc = "远程降攻",
        range = 100,
        debuff_atk = 5,
    },
    ZZZZ = {
        name = "装死兵",
        emoji = "😴",
        color = { 150, 150, 200 },
        hp = 40, atk = 30, speed = 30,
        desc = "假死后偷袭",
        fake_death_hp_ratio = 0.3,
    },
    CTRL = {
        name = "控制师",
        emoji = "🎭",
        color = { 200, 50, 200 },
        hp = 35, atk = 10, speed = 40,
        desc = "控制我方单位",
        control_duration = 2.0,
    },
    FAKE = {
        name = "伪人",
        emoji = "🎪",
        color = { 200, 200, 200 },
        hp = 35, atk = 15, speed = 50,
        desc = "伪装混入",
    },
    YI = {
        name = "义人",
        emoji = "⛩️",
        color = { 255, 0, 0 },
        hp = 300, atk = 40, speed = 35,
        desc = "BOSS级",
        is_boss = true,
    },
}

-- ============================================================================
-- 题目库（60+道）
-- ============================================================================
M.QUESTIONS = {
    -- ===== E/I 维度 =====
    { dim = "EI", text = "周末你更想？", optA = "约朋友出去浪", optB = "在家追剧打游戏" },
    { dim = "EI", text = "到了新公司第一天，你会？", optA = "主动和同事打招呼", optB = "安静坐在工位等别人来" },
    { dim = "EI", text = "朋友突然来电话说附近有聚会，你？", optA = "马上出发！", optB = "编个理由婉拒" },
    { dim = "EI", text = "排队等很久，你会？", optA = "跟旁边的人聊天", optB = "刷手机自己待着" },
    { dim = "EI", text = "你更享受哪种旅行？", optA = "和一群朋友热热闹闹", optB = "一个人自由自在" },
    { dim = "EI", text = "开会时你通常？", optA = "积极发言表达想法", optB = "默默记笔记会后再说" },
    { dim = "EI", text = "你的能量来源是？", optA = "跟人交流越聊越兴奋", optB = "独处安静才能充电" },
    { dim = "EI", text = "你的朋友圈风格？", optA = "天天发动态分享日常", optB = "三个月不发一条" },
    { dim = "EI", text = "电梯里遇到邻居，你会？", optA = "微笑打招呼聊两句", optB = "低头看手机假装没看到" },
    { dim = "EI", text = "理想的生日怎么过？", optA = "办个派对请一堆人来", optB = "约一两个最好的朋友" },
    { dim = "EI", text = "视频会议你习惯？", optA = "开摄像头积极互动", optB = "关摄像头默默听" },
    { dim = "EI", text = "你在群聊里通常？", optA = "话题发起者，活跃分子", optB = "潜水员，偶尔冒泡" },
    { dim = "EI", text = "拿到新手机你会？", optA = "发朋友圈晒一下", optB = "默默用，没人知道换了" },
    { dim = "EI", text = "你觉得最尴尬的是？", optA = "冷场没人说话", optB = "被迫社交应酬" },
    { dim = "EI", text = "lunch time你喜欢？", optA = "跟同事一起吃饭聊天", optB = "戴耳机自己吃" },

    -- ===== S/N 维度 =====
    { dim = "SN", text = "看到一朵云，你想到？", optA = "今天是多云天气", optB = "那朵云像一只龙" },
    { dim = "SN", text = "你更关注？", optA = "已经发生的事实", optB = "未来的可能性" },
    { dim = "SN", text = "读书时你更喜欢？", optA = "实用的工具书和攻略", optB = "天马行空的小说和哲学" },
    { dim = "SN", text = "做饭时你会？", optA = "严格按照菜谱来", optB = "随心所欲放调料" },
    { dim = "SN", text = "你记路的方式是？", optA = "记路标和建筑物", optB = "靠方向感和直觉" },
    { dim = "SN", text = "你更信赖？", optA = "数据和经验", optB = "直觉和第六感" },
    { dim = "SN", text = "你的桌面风格？", optA = "整齐有序每样东西有位置", optB = "创意混乱但我知道啥在哪" },
    { dim = "SN", text = "选餐厅你看？", optA = "评分和点评数据", optB = "直觉觉得这家有感觉" },
    { dim = "SN", text = "你更擅长？", optA = "发现细节中的问题", optB = "看到大局和趋势" },
    { dim = "SN", text = "考试前你会？", optA = "把所有知识点过一遍", optB = "猜题押重点" },
    { dim = "SN", text = "你喜欢的游戏类型？", optA = "规则明确的棋类/策略", optB = "自由探索的开放世界" },
    { dim = "SN", text = "你看电影更关注？", optA = "剧情逻辑是否合理", optB = "氛围和隐喻想表达什么" },
    { dim = "SN", text = "你怎么描述一个人？", optA = "身高体重穿什么衣服", optB = "给人什么感觉什么气质" },
    { dim = "SN", text = "你的购物决策？", optA = "对比参数性价比", optB = "看眼缘喜欢就买" },
    { dim = "SN", text = "旅行时你更想？", optA = "打卡所有著名景点", optB = "漫无目的随便走走" },

    -- ===== T/F 维度 =====
    { dim = "TF", text = "朋友跟你吐槽被老板骂了，你会？", optA = "分析问题帮TA想方案", optB = "先安慰TA的情绪" },
    { dim = "TF", text = "你做决定主要靠？", optA = "理性分析利弊", optB = "感受和价值观" },
    { dim = "TF", text = "评价一部电影你看？", optA = "叙事结构和逻辑", optB = "是否打动了我" },
    { dim = "TF", text = "两个朋友吵架找你评理，你？", optA = "分析谁对谁错", optB = "两边都安慰和解" },
    { dim = "TF", text = "给同事提反馈你倾向？", optA = "直接说问题在哪", optB = "先夸再委婉提建议" },
    { dim = "TF", text = "你更看重？", optA = "公平和效率", optB = "和谐和感受" },
    { dim = "TF", text = "你买东西时？", optA = "看性能参数和评测", optB = "看颜值和品牌故事" },
    { dim = "TF", text = "你觉得好领导应该？", optA = "目标明确执行力强", optB = "关心团队有亲和力" },
    { dim = "TF", text = "你在吵架时通常？", optA = "摆事实讲道理", optB = "在意对方的态度和感受" },
    { dim = "TF", text = "选工作你更看重？", optA = "薪资和发展前景", optB = "氛围和同事关系" },
    { dim = "TF", text = "朋友创业点子不靠谱，你？", optA = "直说我觉得不行", optB = "鼓励TA去尝试" },
    { dim = "TF", text = "你更讨厌哪种人？", optA = "做事没逻辑效率低", optB = "冷漠无情不考虑别人" },
    { dim = "TF", text = "看到流浪猫你会？", optA = "想这只猫的生存策略", optB = "好可怜想喂它" },
    { dim = "TF", text = "成绩好但不喜欢的课 vs 喜欢但成绩一般的课？", optA = "选成绩好的", optB = "选喜欢的" },
    { dim = "TF", text = "你的座右铭更接近？", optA = "用数据说话", optB = "跟着心走" },

    -- ===== J/P 维度 =====
    { dim = "JP", text = "你出门旅行会？", optA = "提前做好详细攻略", optB = "到了再说随机应变" },
    { dim = "JP", text = "你的日程安排？", optA = "日历排满，有条不紊", optB = "没啥计划，走一步看一步" },
    { dim = "JP", text = "deadline来了你通常？", optA = "早就做完了在检查", optB = "最后一晚疯狂赶工" },
    { dim = "JP", text = "你的房间通常？", optA = "整洁有序物归原处", optB = "有点乱但我能找到东西" },
    { dim = "JP", text = "你更喜欢？", optA = "按计划执行的安全感", optB = "随机应变的自由感" },
    { dim = "JP", text = "你的TODO List？", optA = "写得清清楚楚逐项打勾", optB = "脑子里大概记着就行" },
    { dim = "JP", text = "朋友临时改计划你？", optA = "有点烦，说好的呢", optB = "无所谓，灵活点好" },
    { dim = "JP", text = "你的衣柜？", optA = "按颜色/季节分类挂好", optB = "能找到穿的就行" },
    { dim = "JP", text = "你做PPT的风格？", optA = "提前准备反复打磨", optB = "临场发挥随机应变" },
    { dim = "JP", text = "对于意外惊喜你？", optA = "不太喜欢，打乱计划了", optB = "超爱！生活需要惊喜" },
    { dim = "JP", text = "你的学习方式？", optA = "按大纲系统学习", optB = "哪里感兴趣学哪里" },
    { dim = "JP", text = "约人你倾向？", optA = "提前几天确定时间地点", optB = "当天临时约看谁有空" },
    { dim = "JP", text = "你点外卖？", optA = "固定几家轮着吃", optB = "每次都想试新的" },
    { dim = "JP", text = "你打游戏的风格？", optA = "研究攻略找最优解", optB = "随便玩怎么开心怎么来" },
    { dim = "JP", text = "周末计划泡汤了你？", optA = "赶紧安排新计划", optB = "没关系就躺着也挺好" },
}

-- ============================================================================
-- 关卡配置（15关）
-- ============================================================================
M.LEVELS = {
    -- 关卡1-3: 教学
    {
        id = 1, name = "吗喽入侵",
        quiz_count = 5,
        enemies = {
            { type = "MALOU", count = 8, interval = 2.0 },
        },
        base_hp = 100,
        tip = "选择你的答案，召唤对应的兵种！",
    },
    {
        id = 2, name = "猴群来袭",
        quiz_count = 5,
        enemies = {
            { type = "MALOU", count = 12, interval = 1.5 },
        },
        base_hp = 100,
        tip = "重复选同一方向可以升级兵种！",
    },
    {
        id = 3, name = "初次抵抗",
        quiz_count = 6,
        enemies = {
            { type = "MALOU", count = 10, interval = 1.8 },
            { type = "DEAD", count = 3, interval = 4.0 },
        },
        base_hp = 100,
        tip = "死者很耐打，需要高攻击兵种！",
    },
    -- 关卡4-5: 解锁2级
    {
        id = 4, name = "死者围城",
        quiz_count = 6,
        enemies = {
            { type = "DEAD", count = 8, interval = 2.5 },
            { type = "MALOU", count = 6, interval = 2.0 },
        },
        base_hp = 120,
    },
    {
        id = 5, name = "双线作战",
        quiz_count = 7,
        enemies = {
            { type = "MALOU", count = 10, interval = 1.5 },
            { type = "DEAD", count = 5, interval = 3.0 },
            { type = "JOKER", count = 3, interval = 5.0 },
        },
        base_hp = 120,
    },
    -- 关卡6-8: 中等
    {
        id = 6, name = "小丑嘉年华",
        quiz_count = 7,
        enemies = {
            { type = "JOKER", count = 8, interval = 2.0 },
            { type = "MALOU", count = 8, interval = 1.5 },
            { type = "SHIT", count = 4, interval = 4.0 },
        },
        base_hp = 140,
    },
    {
        id = 7, name = "愤世者围攻",
        quiz_count = 7,
        enemies = {
            { type = "SHIT", count = 8, interval = 2.5 },
            { type = "JOKER", count = 5, interval = 3.0 },
            { type = "DEAD", count = 4, interval = 3.5 },
        },
        base_hp = 140,
    },
    {
        id = 8, name = "混沌前线",
        quiz_count = 8,
        enemies = {
            { type = "MALOU", count = 10, interval = 1.2 },
            { type = "JOKER", count = 6, interval = 2.5 },
            { type = "SHIT", count = 5, interval = 3.0 },
            { type = "DEAD", count = 4, interval = 3.5 },
        },
        base_hp = 150,
    },
    -- 关卡9-10: 中等+
    {
        id = 9, name = "装死兵的陷阱",
        quiz_count = 7,
        enemies = {
            { type = "ZZZZ", count = 6, interval = 3.0 },
            { type = "MALOU", count = 8, interval = 1.5 },
            { type = "CTRL", count = 3, interval = 5.0 },
        },
        base_hp = 160,
    },
    {
        id = 10, name = "伪人渗透",
        quiz_count = 8,
        enemies = {
            { type = "FAKE", count = 5, interval = 3.0 },
            { type = "CTRL", count = 4, interval = 4.0 },
            { type = "ZZZZ", count = 4, interval = 3.5 },
            { type = "MALOU", count = 6, interval = 2.0 },
        },
        base_hp = 170,
    },
    -- 关卡11-13: 困难
    {
        id = 11, name = "全面进攻",
        quiz_count = 8,
        enemies = {
            { type = "MALOU", count = 12, interval = 1.0 },
            { type = "DEAD", count = 6, interval = 2.5 },
            { type = "JOKER", count = 5, interval = 2.5 },
            { type = "SHIT", count = 4, interval = 3.0 },
            { type = "ZZZZ", count = 3, interval = 4.0 },
        },
        base_hp = 180,
    },
    {
        id = 12, name = "精英突袭",
        quiz_count = 8,
        enemies = {
            { type = "CTRL", count = 5, interval = 3.0 },
            { type = "FAKE", count = 5, interval = 3.0 },
            { type = "DEAD", count = 5, interval = 2.5 },
            { type = "JOKER", count = 5, interval = 2.5 },
        },
        base_hp = 190,
    },
    {
        id = 13, name = "暗夜风暴",
        quiz_count = 8,
        enemies = {
            { type = "MALOU", count = 15, interval = 0.8 },
            { type = "SHIT", count = 6, interval = 2.0 },
            { type = "CTRL", count = 4, interval = 3.0 },
            { type = "ZZZZ", count = 4, interval = 3.0 },
            { type = "FAKE", count = 3, interval = 4.0 },
        },
        base_hp = 200,
    },
    -- 关卡14: 困难+
    {
        id = 14, name = "决战前夜",
        quiz_count = 9,
        enemies = {
            { type = "DEAD", count = 8, interval = 2.0 },
            { type = "JOKER", count = 6, interval = 2.0 },
            { type = "SHIT", count = 6, interval = 2.0 },
            { type = "CTRL", count = 5, interval = 2.5 },
            { type = "FAKE", count = 4, interval = 3.0 },
            { type = "ZZZZ", count = 4, interval = 3.0 },
        },
        base_hp = 220,
    },
    -- 关卡15: BOSS
    {
        id = 15, name = "最终审判",
        quiz_count = 10,
        enemies = {
            { type = "MALOU", count = 10, interval = 1.5 },
            { type = "DEAD", count = 5, interval = 3.0 },
            { type = "JOKER", count = 4, interval = 3.0 },
            { type = "YI", count = 1, interval = 15.0 },
        },
        base_hp = 250,
        is_boss_level = true,
    },
}

-- ============================================================================
-- MBTI 类型名称映射
-- ============================================================================
M.MBTI_TYPES = {
    ENFJ = "主人公", ENFP = "竞选者", ENTJ = "指挥官", ENTP = "辩论家",
    ESFJ = "执政官", ESFP = "表演者", ESTJ = "总经理", ESTP = "企业家",
    INFJ = "提倡者", INFP = "调停者", INTJ = "建筑师", INTP = "逻辑学家",
    ISFJ = "守卫者", ISFP = "探险家", ISTJ = "物流师", ISTP = "鉴赏家",
}

-- ============================================================================
-- 颜色主题
-- ============================================================================
M.COLORS = {
    -- 阵营颜色
    MBTI_PRIMARY = { 60, 120, 255 },      -- MBTI蓝
    SBTI_PRIMARY = { 255, 60, 60 },        -- SBTI红
    
    -- UI颜色
    BG_DARK = { 18, 18, 28 },
    BG_PANEL = { 30, 35, 50, 230 },
    TEXT_PRIMARY = { 255, 255, 255 },
    TEXT_SECONDARY = { 180, 180, 200 },
    ACCENT = { 100, 200, 255 },
    SUCCESS = { 80, 200, 120 },
    DANGER = { 255, 80, 80 },
    WARNING = { 255, 200, 60 },
    
    -- 战场颜色
    FIELD_BG = { 25, 30, 45 },
    FIELD_LANE = { 35, 40, 55 },
    FIELD_MIDLINE = { 255, 255, 255, 40 },
}

return M
