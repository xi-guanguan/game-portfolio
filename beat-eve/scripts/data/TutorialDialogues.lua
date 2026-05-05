-- ============================================================================
-- TutorialDialogues.lua — 教学对话文案数据
-- 包含事件对话（TutorialEventScreen 用）和气泡对话（SpeechBubble 用）的全部文案
-- 文案来源: docs/zh.json (i18n), 通过 T() 加载
-- ============================================================================

local TutorialDialogues = {}

-- ── 资源路径 ──────────────────────────────────────────────────
TutorialDialogues.TEACHER_PORTRAIT_EVENT  = "image/yyls.png"                  -- 事件立绘（右侧）
TutorialDialogues.TEACHER_PORTRAIT_BATTLE = "image/yyls_portrait_compressed.png" -- 战斗立绘
TutorialDialogues.HERO_PORTRAIT_EVENT     = "image/白川泠事件立绘.png"          -- 主角事件立绘（左侧）
TutorialDialogues.EVENT_BG               = "image/starting_compressed.jpg"     -- 事件背景
TutorialDialogues.TEACHER_NAME = T("tutorial.teacher_name")
TutorialDialogues.HERO_NAME   = T("tutorial.hero_name")

-- ── 战前事件对话（首次完整流程，TutorialEventScreen 用）──────
-- speaker: "teacher" | "hero"，用于高亮对应立绘和显示角色名
TutorialDialogues.PRE_BATTLE_FIRST = {
    lines = {
        { speaker = "teacher", text = T("tutorial.pre_first_1") },
        { speaker = "hero",    text = T("tutorial.pre_first_2") },
        { speaker = "teacher", text = T("tutorial.pre_first_3") },
    },
    choices = {
        {
            text = T("tutorial.pre_first_yes"),
            afterLine = { speaker = "teacher", text = T("tutorial.pre_first_yes_reply") },
            result = "practice",  -- 先进练习模式，练习完再进教学战
        },
        {
            text = T("tutorial.pre_first_no"),
            afterLine = { speaker = "teacher", text = T("tutorial.pre_first_no_reply") },
            result = "map",     -- 直接进地图
        },
    },
}

-- ── 战前事件对话（非首次简化流程）─────────────────────────────
TutorialDialogues.PRE_BATTLE_RETURN = {
    lines = {
        { speaker = "teacher", text = T("tutorial.pre_return_1") },
    },
    choices = {
        {
            text = T("tutorial.pre_return_yes"),
            afterLine = { speaker = "teacher", text = T("tutorial.pre_return_yes_reply") },
            result = "practice",  -- 先进练习模式
        },
        {
            text = T("tutorial.pre_return_no"),
            afterLine = { speaker = "teacher", text = T("tutorial.pre_return_no_reply") },
            result = "map",
        },
    },
}

-- ── 奖励屏对话（DialogueModal 用）────────────────────────────
TutorialDialogues.REWARD = {
    portrait = TutorialDialogues.TEACHER_PORTRAIT_EVENT,
    portraitSide = "right",
    characterName = TutorialDialogues.TEACHER_NAME,
    lines = {
        T("tutorial.reward_1"),
        T("tutorial.reward_2"),
        T("tutorial.reward_3"),
    },
}

-- ── 地图教学对话（首次进入地图，DialogueModal 用）───────────
TutorialDialogues.MAP_FIRST = {
    portrait = TutorialDialogues.TEACHER_PORTRAIT_EVENT,
    portraitSide = "right",
    characterName = TutorialDialogues.TEACHER_NAME,
    lines = {
        T("tutorial.map_first_1"),
        T("tutorial.map_first_2"),
        T("tutorial.map_first_3"),
    },
}

-- ── 选卡教学对话（RewardScreen 首次选卡时，DialogueModal 用）──
TutorialDialogues.SKILL_PICK = {
    portrait = TutorialDialogues.TEACHER_PORTRAIT_EVENT,
    portraitSide = "right",
    characterName = TutorialDialogues.TEACHER_NAME,
    lines = {
        T("tutorial.skill_pick_1"),
        T("tutorial.skill_pick_2"),
        T("tutorial.skill_pick_3"),
        T("tutorial.skill_pick_4"),
    },
}

-- ── 1-3关渐进式文字提示（基于玩家行为推进）─────────────────────────
-- 阶段1: 前奏结束后显示 → 阶段2: 跟拍成功2回合后 → 阶段3: 蓄力有能量后 → 阶段4: 拥有2蓄力后
TutorialDialogues.GUIDE_STAGES = {
    [1] = T("tutorial.guide_1"),
    [2] = T("tutorial.guide_2"),
    [3] = T("tutorial.guide_3"),
    [4] = T("tutorial.guide_4"),
}

return TutorialDialogues
