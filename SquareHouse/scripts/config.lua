-- ============================================================================
-- 《方格屋》关卡配置 + 叙事文本
-- 严格对应 docs/剧情/ 下四份剧情文档
-- ============================================================================

local Config = {}

-- 游戏基础配置
Config.TITLE = "方格屋"
Config.SUBTITLE = "每一次点击，都在靠近你"

-- 标题页视频/图片资源
Config.TITLE_VIDEO_LOOP = "video/title_loop.mp4"     -- 门外微动循环视频
Config.TITLE_VIDEO_DOOR = "video/title_door.mp4"     -- 开门过渡视频
Config.TITLE_BG_IMAGE = "image/bg_title_door_outside_20260328175805.png"  -- 静态 fallback

-- 免责声明文本
Config.DISCLAIMER = "本游戏为公益科普作品，旨在帮助公众了解认知与心理健康。\n游戏中的训练环节基于注意力科学原理设计，\n但不构成医疗建议，不宣称任何诊断或治疗效果。\n如有认知或心理健康疑虑，请咨询专业医疗机构。"

-- 色彩方案（治愈系 · 柔和暖色调）
Config.COLORS = {
    bg = { 245, 240, 230, 255 },
    textDark = { 50, 45, 40, 255 },
    textLight = { 255, 255, 255, 255 },
    textMuted = { 140, 130, 120, 200 },
    accent = { 210, 160, 60, 255 },
    gridCell = { 255, 255, 255, 255 },
    gridCellBorder = { 200, 190, 175, 255 },
    gridCellCorrect = { 120, 200, 120, 255 },
    gridCellWrong = { 230, 100, 100, 255 },
    gridCellNext = { 255, 230, 150, 80 },
    gridText = { 60, 55, 50, 255 },
    barFull = { 255, 200, 80, 255 },
    barEmpty = { 180, 175, 170, 255 },
    barDanger = { 230, 100, 80, 255 },
    comboGlow = { 255, 220, 100, 200 },
}

-- ============================================================================
-- 治愈系 UI 设计系统（9-slice 素材 + 程序化渲染混合）
-- ============================================================================

-- 9-slice 素材配置（治愈水彩风）
Config.UI_ASSETS = {
    dialogBox = {
        image = "image/ui/ui_dialog_box.png",
        slice = { 42, 50, 42, 50 },  -- {top, right, bottom, left}
    },
    panel = {
        image = "image/ui/ui_panel_warm.png",
        slice = { 52, 52, 44, 52 },
    },
    button = {
        image = "image/ui/ui_button_soft.png",
        slice = { 60, 83, 61, 86 },
    },
    choiceButton = {
        image = "image/ui/ui_choice_button.png",
        slice = { 63, 85, 64, 85 },
    },
    nameTag = {
        image = "image/ui/ui_name_tag.png",
        slice = { 35, 62, 37, 63 },
    },
}

Config.UI = {
    pageBgLight = {
        type = "linear", direction = "to-bottom",
        from = { 250, 245, 238, 255 },
        to   = { 238, 228, 215, 255 },
    },
    pageBgDark = {
        type = "linear", direction = "to-bottom",
        from = { 48, 44, 40, 255 },
        to   = { 32, 30, 28, 255 },
    },
    btnPrimary = {
        gradient = {
            type = "linear", direction = "to-bottom",
            from = { 225, 180, 80, 255 },
            to   = { 200, 155, 60, 255 },
        },
        shadow = {
            { x = 0, y = 3, blur = 10, spread = 0, color = { 180, 140, 50, 50 } },
        },
        radius = 14,
        fontColor = { 255, 255, 255, 255 },
        height = 48,
        paddingH = 40,
        fontSize = 16,
    },
    btnSecondary = {
        bg = { 255, 255, 255, 100 },
        border = { 200, 192, 178, 180 },
        radius = 12,
        fontColor = { 90, 82, 72, 255 },
        height = 42,
        paddingH = 32,
        fontSize = 14,
    },
    card = {
        bg = { 255, 255, 255, 160 },
        shadow = {
            { x = 0, y = 2, blur = 12, spread = 0, color = { 60, 40, 20, 18 } },
        },
        radius = 16,
    },
    cardDark = {
        bg = { 255, 255, 255, 22 },
        shadow = {
            { x = 0, y = 2, blur = 12, spread = 0, color = { 0, 0, 0, 40 } },
        },
        radius = 16,
    },
    dialogBox = {
        bg = { 35, 32, 28, 220 },
        radius = 18,
        shadow = {
            { x = 0, y = -2, blur = 16, spread = 0, color = { 0, 0, 0, 30 } },
        },
    },
}

-- 状态枚举（线性流程，无 CHAPTER_SELECT / LEVEL_CLEAR）
Config.STATES = {
    DISCLAIMER = "DISCLAIMER",
    TITLE = "TITLE",
    HUB = "HUB",             -- 方格屋据点（接客/自由练习）
    STORY = "STORY",
    PLAYING = "PLAYING",
    FREE_PLAY = "FREE_PLAY",  -- 自由练习 5×5 舒尔特方格
    CHAPTER_END = "CHAPTER_END",
    CREDITS = "CREDITS",
}

-- ============================================================================
-- 序章：方格屋
-- 剧情来源：docs/剧情/序章-方格屋.md
-- 二幕结构：高中(新手教学3×3) → 方格屋成立(纯对话过渡)
-- ============================================================================
local prologue = {
    id = 0,
    title = "序章",
    subtitle = "方格屋",
    character = "白方亭",
    characterTitle = "主角 · 天生共感能力者",
    theme = "prologue",
    unlocked = true,
    colors = {
        primary = { 180, 165, 140, 255 },   -- 暖灰棕（回忆色调）
        surface = { 245, 242, 236, 255 },
    },
    art = {
        bg = "image/bg_grid_house.png",
        desk = "image/fg_desk_surface.png",
        portrait = nil,  -- 序章没有来访者立绘（第一人称独白）
    },
    publicWelfare = {
        "「共感」不是超能力。",
        "它是每个人都有的东西——只是程度不同。",
        "心理咨询师、社工、教师、护士……",
        "很多人每天都在用自己的共感能力，帮助别人。",
        "",
        "方格屋的故事，献给每一个选择「陪伴」的人。",
    },
    sessions = {
        -- 第一幕：高中（= 新手教程 3×3）
        {
            id = 1,
            gridType = "classic",
            gridSize = 3,
            drainSpeed = 0.008,  -- 极慢流失，教学关不会失败
            specialMechanic = nil,
            storyBefore = {
                "我不知道别人的脑子是不是安静的。我的不是。",
                "不对——是我的太安静了，所以装得下别人的。",
                "同桌考试前咬笔杆，那股焦灼我闻得到，铁锈味的。",
                "前排女生趴桌上，肩膀一抽一抽，我鼻根发酸，眼眶胀。不是同情——是她那股难受直接灌进来的，跟自己的分不开。",
                "放学我从来不着急走。不是说我是留在教室的那种好学生，是在等。等教室里的东西散干净。",
                "三十个人的喜怒哀乐搅在一起，像打翻了的调色盘，得等那些颜色慢慢淡下去。",
                "高二升高三的时候，班主任发了张纸下来：「舒尔特方格，练注意力的。5×5 的格子，数字打乱了填在里面。从 1 找到 25，看谁快。」",
                "同桌拿胳膊肘顶我：「快做，别发呆了。」",
            },
            storyAfter = {
                "我盯着格子，一个数一个数地点。",
                "然后安静了。",
                "不是教室安静了——是脑子里安静了。",
                "那些不是我的情绪，一个一个灭掉了。像有人在关灯。啪。啪。啪。",
                "就剩数字。就剩我自己。",
                "我把笔放下来，手心全是汗。周围同学还在埋头找数字，没人注意我。",
                "但我知道刚才肯定发生了什么。",
                -- 第二幕：方格屋（纯对话过渡）
                "",
                "后来的事不重要。重要的是我考了心理学硕士。",
                "不是热爱，是没别的选择。「能感受到别人情绪」这件事，不学心理学我往哪搁？",
                "我还发现了更多——不光能感受情绪，还能「看」到。",
                "焦虑的人脑子里像一团缠死的毛线。失眠的人脑中有一盏灯，灭不掉。",
                "而当我引导他们做舒尔特方格的时候，那些东西会碎。",
                "我在社区租了间房子，十二平米，阳光不错。自己钉了个木牌挂门口，「方格屋」。",
                "隔壁是个棋牌室。天天热闹。我这边安静得能听到隔壁搓麻将的声音。",
                "三个月。就来过四个人、两个问路的、一个发传单的，还有一个以为我是算命的。",
                "房租下个月到期了。",
            },
        },
    },
    -- 序章无终幕
    finale = nil,
}

-- ============================================================================
-- 第一章：阿尔茨海默症 · 张敬山
-- 剧情来源：docs/剧情/第一章-张敬山.md
-- ============================================================================
local chapter1 = {
    id = 1,
    title = "第一章",
    subtitle = "那些数字还在",
    character = "张敬山",
    characterTitle = "78岁 · 退休数学特级教师",
    theme = "alzheimer",
    unlocked = true,
    colors = {
        primary = { 200, 160, 80, 255 },
        surface = { 250, 245, 235, 255 },
    },
    art = {
        bg = "image/bg_grid_house.png",
        desk = "image/fg_desk_surface.png",
        portrait = "image/portrait_zhang_a1.png",
        portraitOffsetY = -50,  -- 老张立绘下移50px
    },
    publicWelfare = {
        "中国约有 1000 万阿尔茨海默症患者。",
        "负责近期记忆的「海马区」神经元大量丧失，是这种病的核心原因。",
        "但职业记忆和程序性记忆——比如教了一辈子的数学——往往是最后消失的。",
        "",
        [[他们不是"老糊涂了"。]],
        "他们只是需要有人记得他们还在。",
    },
    sessions = {
        -- 疗程 1：初见
        {
            id = 1,
            gridType = "classic",
            gridSize = 3,
            drainSpeed = 0.015,
            specialMechanic = nil,
            storyBefore = {
                -- 来客（从序章移入）
                "那天下午我正在收东西。",
                "墙上的方格挂图要不要揭下来？大概要吧。留着也没人看。",
                "门被推开了。",
                { portrait = "image/portrait_zhang_a1.png", effect = "fadeIn" },  -- 老张初见微笑
                "一个老人站在门口。个子不高，背有点驼。手里提着一个保温杯，杯盖上贴着个褪了色的贴纸，写着「张老师退休快乐」。",
                "他走过去凑近了看墙上的方格挂图。",
                "「舒尔特方格。我以前拿这个训练小孩们注意力的。全班一起比谁快——那时候可热闹了。」",
                "他回头看我，笑得眼睛眯成一条缝。",
                "「小同志，你这是棋室吧？隔壁那个满了。」",
                "「不是棋牌室，是做注意力训练的。」",
                "「注意力训练？那更好。正好最近脑子不太清楚——老了嘛，正常的。」",
                "他自己拉了把椅子坐下来。没人请他，他自己就坐了。保温杯搁桌上，但是放反了，瓶盖朝下。",
                "我没纠正他。",
                "三个月了，终于有人坐下了。",
                -- 初见
                "",
                "张敬山。七十八岁。退休数学教师，教了三十五年小学。就住隔壁小区，走过来五分钟。",
                "「我老伴让我出来走走，说老坐家里不好。其实就是嫌我在家碍事。」",
                "他笑。我也笑了。",
                "然后我看见了——他脑子里的东西。",
                { portrait = "image/portrait_zhang_a4.png" },  -- 切换：困惑起雾
                "不是焦虑的毛线团，不是失眠的那盏灯。是一种我没见过的——模糊的、半透明的斑块，像雾，缠在他的记忆周围。",
                "雾在慢慢扩散。不快。但不会停。",
                "什么东西正在吃掉他的记忆。",
                { portrait = "image/portrait_zhang_a1.png" },  -- 切回：微笑
                "他指着挂图上的 5×5 方格：「来，考考我？！」",
                "我把一个 3×3 的方格推到他面前。先从简单的开始。",
                "「3×3？九个数？小同志，我教了三十五年数学，你给我九个数？」",
            },
            storyAfter = {
                { portrait = "image/portrait_zhang_a1.png", effect = "fadeIn" },  -- 方格后重新出现
                "他做完了。确实不慢。",
                { portrait = "image/portrait_zhang_a2.png" },  -- 切换：讲台骄傲/考学生
                "「来——7 乘以 8？」",
                "他盯着我。眼神突然变了。不是在聊天了，是在考学生。",
                "「56。」",
                "「嗯！」他点头，那个「嗯」字拖得很长，是老教师改了几千本作业之后发出的那种满意声。",
            },
        },
        -- 疗程 2：数字老朋友
        {
            id = 2,
            gridType = "classic",
            gridSize = 4,
            drainSpeed = 0.018,
            specialMechanic = nil,
            storyBefore = {
                { portrait = "image/portrait_zhang_a1.png", effect = "fadeIn" },  -- 老张又来了，微笑
                "第二天，他比我先到。",
                "保温杯提着，杯盖朝下——跟昨天一模一样。",
                "「昨晚在家画了两个方格，自己练了练。跟老伴说是练脑子。她说练什么脑子，你那脑子又没坏。」",
            },
            storyAfter = {
                { portrait = "image/portrait_zhang_a1.png", effect = "fadeIn" },  -- 方格后重新出现
                "「这些数字啊——我太熟了。一届届的孩子们都要从这些教起。」",
                "他突然不说话了。",
                { portrait = "image/portrait_zhang_a3.png" },  -- 切换：努力回忆/点太阳穴
                "「但昨天来看我的那个学生……教了他六年。每次考试坐第一排。名字就在嘴边。」",
                "他用手指点了点自己的太阳穴。",
                "「就是出不来。」",
            },
        },
        -- 疗程 3：起雾了
        {
            id = 3,
            gridType = "classic",
            gridSize = 5,
            drainSpeed = 0.022,
            specialMechanic = "flicker",
            storyBefore = {
                { portrait = "image/portrait_zhang_a4.png", effect = "fadeIn" },  -- 困惑起雾
                "今天他来晚了。进门的时候外套扣子扣错了一颗，左边比右边长出一截。",
                "「走岔了。走了二十年的路，今天到了路口觉得不对，绕了一圈才到。」",
                "他拧保温杯——拧反了。自己反应过来，换了个方向。",
                "他老伴后来单独找过我。",
                "「前天凌晨三点，他起来穿好衣服，把客厅茶几当讲台，对着空气讲了一个小时的因式分解。」",
                "「您叫他了吗？」「没敢。我就坐沙发上陪着。」",
            },
            storyAfter = {
                { portrait = "image/portrait_zhang_a4.png", effect = "fadeIn" },  -- 方格后重新出现
                "「有时候一个数就在眼前。」",
                "他低着头，用手指在桌面上画了一个 7。画完了又画一个。两个 7。",
                "「这是 7 吧？」「是 7。」",
                "「明明算了一辈子。但我不确定了。刚才有一下——就一下——我看着 7，不认识了。」",
            },
        },
        -- 疗程 4：倒过来的世界
        {
            id = 4,
            gridType = "reverse",
            gridSize = 4,
            drainSpeed = 0.025,
            specialMechanic = nil,
            storyBefore = {
                { portrait = "image/portrait_zhang_a4.png", effect = "fadeIn" },  -- 仍是困惑
                "「今天试个不一样的。从大到小，倒着来。」",
                "他看着方格。",
                "他的手放在桌面上。手指尖有细微的抖动。",
            },
            storyAfter = {
                { portrait = "image/portrait_zhang_a4.png", effect = "fadeIn" },  -- 方格后重新出现
                "「顺序总是跑。不是它们跑。是我的脑子。」",
                "「你知道最难受的是什么吗？」",
                { portrait = "image/portrait_zhang_a1.png" },  -- 切换：短暂的清醒
                { portrait = "shake" },  -- 震动：情感冲击
                "他看着我。这次他的眼睛很清醒——短暂的、清澈的清醒。",
                "「不是忘了。是你知道自己在忘。你看着它往下掉，接不住。」",
                { portrait = "image/portrait_zhang_a4.png" },  -- 切回：清醒转瞬即逝
            },
        },
        -- 疗程 5：那张照片（含过场：学校门口）
        {
            id = 5,
            gridType = "classic",
            gridSize = 5,
            drainSpeed = 0.028,
            specialMechanic = nil,
            storyBefore = {
                "前天夜里，他老伴打来电话。他穿着睡衣走到了两条街外的小学门口，跟门卫说自己是这儿的数学老师。",
                "我在学校门口找到了他。叫了声「张老师」，他才跟我走。",
                "「……你是谁来着？」「做方格的那个。」「对对对。方格那个小同志。」",
                { portrait = "image/portrait_zhang_a4.png", effect = "fadeIn" },  -- 老张走进方格屋
                "今天他没有笑着进来。手里攥着一张照片。边角磨毛了。",
                { prop = "show", image = "image/photo_minmin_xiaojun.png", width = 120, height = 90, right = "23%", bottom = "22%" },  -- 照片出现在桌面上（左移50px）
                "背面写着一行字：「敏敏和小军，2010年春」。",
                "「这个人——她很重要。我知道她很重要。」",
                "「那是您女儿。」他老伴告诉我的。",
            },
            storyAfter = {
                { portrait = "image/portrait_zhang_a4.png", effect = "fadeIn" },  -- 方格后重新出现
                "方格做完了。慢。比第一次慢了很多。",
                "他看着我。嘴巴动了一下。",
                "「你叫……」",
                "我们认识快一个月了。他来过五次。",
                { portrait = "shake" },  -- 震动：他忘了我的名字
                "「……算了。下次我一定记住。」他笑了。",
            },
        },
    },
    -- 终幕：这些数字还在
    finale = {
        gridType = "keyword",
        gridSize = 3,
        keywords = { "黑板", "粉笔", "教室", "学生", "考试", "毕业", "老伴", "敏敏", "回家" },
        storyBefore = {
            { portrait = "image/portrait_zhang_a4.png", effect = "fadeIn" },  -- 困惑的老张
            "这是最后一次训练。",
            "方格上没有数字。九个格子里写着九个词。",
            "没有顺序。没有计时。点哪个都行。",
            "每点一个，一段记忆浮出来。",
        },
        storyAfter = {
            { portrait = "image/portrait_zhang_a4.png", effect = "fadeIn" },  -- 方格后重新出现
            "他忘了我的名字。忘了早上有没有吃过饭。忘了回家的路。",
            "但我说了四个字——「勾股定理」。",
            { portrait = "image/portrait_zhang_a2.png" },  -- 切回骄傲：眼睛亮了
            { portrait = "shake" },  -- 震动：情感高潮
            "他抬头。眼睛亮了。",
            "「直角三角形两直角边的平方和等于斜边的平方。」",
            "没有犹豫。像条件反射。像呼吸。",
            "雾还在。但数字还在。",
            "它们比雾更早到。也会比雾更晚走。",
            { portrait = "hide" },  -- 章节结束，立绘淡出
        },
        -- 每个关键词的点击回忆
        clickResponses = {
            ["黑板"] = "粉笔灰沾了一袖子。四十双眼睛看着他。\n「翻到第 37 页——」",
            ["粉笔"] = "白色的粉末落在黑色的西装袖口。他从来不拍，说那是勋章。",
            ["教室"] = "四十六平米，挤四十个人。窗户从来关不严，冬天风灌进来。但没人喊冷。",
            ["学生"] = "毕业典礼。一个男生站在他面前，眼圈红红的。\n「张老师，谢谢您。」\n「去吧。比我算得快就行。」",
            ["考试"] = "红笔。勾、勾、勾、叉。叉的旁边写半个解题过程——他改卷子比出题还认真。",
            ["毕业"] = "操场上。学生们抛学士帽。他站在台下看着。风把一顶帽子吹到他脚边。他捡起来，拍了拍灰。",
            ["老伴"] = "「老张——吃饭了！算什么算，菜凉了！」\n油烟味和葱花味一起过来的。\n「来了来了。」",
            ["敏敏"] = "一个小女孩骑在他脖子上。\n「爸爸——数到一百！」\n「一百太多了。数到五十。」\n「不行——一百！」",
            ["回家"] = "巷口的路灯亮了。他提着保温杯，走在回家的路上。走了二十年的路。\n今天也找得到。",
        },
    },
}

-- ============================================================================
-- 第二章：ADHD · 林小北
-- 剧情来源：docs/剧情/第二章-林小北.md
-- ============================================================================
local chapter2 = {
    id = 2,
    title = "第二章",
    subtitle = "安静下来的方格",
    character = "林小北",
    characterTitle = "10岁 · 小学四年级",
    theme = "adhd",
    unlocked = false,
    colors = {
        primary = { 100, 180, 240, 255 },
        surface = { 240, 248, 255, 255 },
    },
    art = {
        bg = "image/bg_grid_house.png",
        desk = "image/fg_desk_surface.png",
        portrait = "image/portrait_xiaobei_b1.png",
    },
    publicWelfare = {
        "中国约有 2300 万 ADHD（注意缺陷多动障碍）患儿。",
        "就诊率不足 10%——绝大多数孩子从未被正确诊断。",
        "2025 年全国两会已有代表建议将 ADHD 筛查纳入学校常规体检。",
        "",
        [[他们不是"不听话"，不是"态度有问题"。]],
        "他们的大脑只是调到了不一样的频道。",
    },
    sessions = {
        -- 疗程 1：坐不住的男孩
        {
            id = 1,
            gridType = "classic",
            gridSize = 3,
            drainSpeed = 0.02,
            specialMechanic = "distractor",
            storyBefore = {
                "门被撞开的。不是推，是整个人带着惯性冲进来的。",
                { portrait = "image/portrait_xiaobei_b1.png", effect = "fadeIn" },  -- 小北冲进来的惊喜
                "「格子！好多格子！这是什么？棋盘吗？能下棋吗？」",
                "林小北。十岁。眼睛大，转得快。脚在地上踢来踢去，手指在桌沿上敲。",
                "他妈妈背对着他，声音压得很低。",
                "「老师打电话了。说他上课搞小动作影响同学。说如果再这样，建议考虑换个学校。」",
                "「已经换过一次了。」",
            },
            storyAfter = {
                { portrait = "image/portrait_xiaobei_b1.png", effect = "fadeIn" },  -- 方格后重新出现
                "「完了！我做完了！再来一个再来一个！」",
                "「哥哥你桌上那个是什么？保温杯？谁的？」",
                { portrait = "image/portrait_xiaobei_b3.png" },  -- 切换：难得的专注/安静
                "他突然安静下来。「我数学不好。老师说我上课不专心。」",
                "「但是——窗外有只鸟。我就是看到了嘛。不是我要看的。眼睛自己看的。」",
                "「我不是故意的。」",
                "很轻。他大概跟很多人说过。没人当回事。",
                "「我知道。看到鸟不是你的错。」",
            },
        },
        -- 疗程 2：跑掉的数字
        {
            id = 2,
            gridType = "classic",
            gridSize = 4,
            drainSpeed = 0.025,
            specialMechanic = "dynamicSwap",  -- 每次正确点击后，随机两个数字交换位置
            storyBefore = {
                { portrait = "image/portrait_xiaobei_b1.png", effect = "fadeIn" },  -- 小北又来了
                "第二次来，他妈妈在门口低声说了几句。",
                "「成绩忽上忽下。上次数学 92，昨天考了 38。同一个老师，同一本教材。」",
                "「打也打了一次——打完我自己哭了一晚上。他就是坐不住。」",
                "「今天的方格有点不一样。你每点对一个数字，剩下的里面会有两个偷偷换位置。」",
                "「换位置？！那不是更难？」他眼睛一亮。",
                "「难。但更好玩。」",
            },
            storyAfter = {
                { portrait = "image/portrait_xiaobei_b1.png", effect = "fadeIn" },  -- 方格后重新出现
                "他错了好几次。每次数字一换，他就「啊——」一声，然后重新扫一遍。",
                "「我明明记住了 7 在左上角！结果一点完 4 它就跑了——」",
                "「我脑子也是这样。上一秒在想数学题，下一秒就想到动画片——不是我要想的！它自己跑进来的！」",
                "「就跟这个方格一样。我刚记住，它就换地方了。」",
            },
        },
        -- 疗程 3：不是你的错
        {
            id = 3,
            gridType = "classic",
            gridSize = 4,
            drainSpeed = 0.028,
            specialMechanic = "wobbleSpread",  -- 字体晃动 + 数字从4×4扩散到6×6
            storyBefore = {
                { portrait = "image/portrait_xiaobei_b5.png", effect = "fadeIn" },  -- 我是不是有病（低落）
                "今天小北来的时候，没冲。走进来的。坐下。没有到处看。",
                "「被罚站了。数学课。我在本子上画了一架飞机。不是不想听——手自己动的。」",
                "他学老师的语气——",
                "「林小北你要是不想听课就出去站着。全班四十五个人就你一个坐不住。」",
                "「放学妈妈去接我。老师跟妈妈说我态度有问题。回家她去厨房了，我听到她在里面——」",
                "他做了一个声音。很小。是学他妈妈哭的声音。",
            },
            storyAfter = {
                { portrait = "image/portrait_xiaobei_b5.png", effect = "fadeIn" },  -- 方格后重新出现（低落）
                "做完之后他没有蹦起来。",
                { portrait = "shake" },  -- 震动：灵魂拷问
                "「哥哥。我是不是有病？」",
                "「你没有病。」",
                "「那为什么别人都能坐住？全班就我一个不行。」",
                "「大部分人的脑子像收音机，一次收一个频道。但你的脑子——一次能收到十个。全部同时响。不是你不专心。是你收到的太多了。」",
                "他没说话。但他点了一下头。很用力。像要把这句话砸进脑子里。",
            },
        },
    },
    -- 终幕：终于安静了
    finale = {
        gridType = "classic",
        gridSize = 3,
        specialMechanic = "distractorFade",  -- 干扰物随点击逐个静止
        storyBefore = {
            { portrait = "image/portrait_xiaobei_b3.png", effect = "fadeIn" },  -- 难得的专注
            "最后一次。3×3。最简单的方格。他第一次做的就是这个。",
            "周围还是有弹跳的光点、闪烁的图案。",
            "他开始点。每点一个，一个弹力球慢了下来。",
        },
        storyAfter = {
            { portrait = "image/portrait_xiaobei_b3.png", effect = "fadeIn" },  -- 方格后重新出现（专注）
            "安静了。画面安静了。没有闪烁，没有弹跳。",
            "「安静了。」他说。声音也是安静的。",
            "不是世界变安静了。是他学会了在噪音里找到那条线。",
            { portrait = "image/portrait_xiaobei_b1.png" },  -- 切回惊喜/开心
            "「哥哥。不是我笨对吧？」",
            "「你不笨。从来不是。」",
            "「那那个——你上次说的——不是我不努力，是我的大脑用不一样的方式在跑。对不对？」",
            "「对。」",
            "「那句话是第一次有人跟我说。我记了一个礼拜了。」",
            { portrait = "hide" },  -- 章节结束，立绘淡出
        },
    },
}

-- ============================================================================
-- 第三章：抑郁症 · 苏晚
-- 剧情来源：docs/剧情/第三章-苏晚.md
-- 方格类型：古诗词方格（poetry）而非数字方格
-- ============================================================================
local chapter3 = {
    id = 3,
    title = "第三章",
    subtitle = "找回颜色",
    character = "苏晚",
    characterTitle = "21岁 · 大三 · 中文系",
    theme = "depression",
    unlocked = false,
    colors = {
        primary = { 160, 140, 180, 255 },
        surface = { 245, 242, 248, 255 },
    },
    art = {
        bg = "image/bg_grid_house.png",
        desk = "image/fg_desk_surface.png",
        portrait = "image/portrait_suwan_c1.png",
        portraitOffsetY = -50,  -- 苏晚立绘下移50px
    },
    publicWelfare = {
        "全球约有 2.8 亿人患有抑郁症。",
        "中国抑郁症患者超过 9500 万。",
        "中国大学生抑郁检出率约 22%——每五个人里就有一个。",
        "但大多数人从未告诉过任何人。",
        "",
        [[他们不是"想太多"，不是"条件这么好还有什么想不开的"。]],
        [[他们需要的不是一句"想开点"。]],
        [[而是一句"我陪你"。]],
    },
    sessions = {
        -- 疗程 1：灰蒙蒙（3×3 古诗词，低对比度）
        {
            id = 1,
            gridType = "poetry",
            gridSize = 3,
            drainSpeed = 0.02,
            specialMechanic = "lowContrast",
            -- 床前明月光疑是地上（静夜思，9字，缺"霜"）
            poemText = "床前明月光，疑是地上霜",
            poemChars = { "床", "前", "明", "月", "光", "疑", "是", "地", "上" },
            storyBefore = {
                { portrait = "image/portrait_suwan_c1.png", effect = "fadeIn" },  -- 完美的假笑
                "苏晚。二十一岁。大三，中文系。诗社社长。",
                "头发洗了。衣服干净。笑起来嘴角弧度刚好——不多不少。",
                "但她的眼圈有一层很淡的乌青。粉底盖过了。",
                "「你是中文系的？那数字方格对你没意思。试试这个。」",
                "格子里不是数字。是字。按原诗的顺序点。",
            },
            storyAfter = {
                { portrait = "image/portrait_suwan_c1.png", effect = "fadeIn" },  -- 方格后重新出现（假笑）
                "「床前明月光，疑是地上霜。少了个'霜'。」",
                "「以前读到这句会想家。」「现在呢？」「现在就是九个字。」",
                { portrait = "image/portrait_suwan_c4.png" },  -- 面具脱落/真实疲惫
                "「不是不开心。是……什么感觉都没有了。」",
                "「像关了一盏灯。别人都在亮着的房间里。我也在。但我那盏灯灭了。门开着，没人知道我这边是暗的。」",
            },
        },
        -- 疗程 2：读不出味道的字（4×5 古诗词，颜色消退）
        {
            id = 2,
            gridType = "poetry",
            gridSize = 5,           -- 列数 (gridCols)
            gridRows = 4,           -- 行数
            gridCols = 5,           -- 列数
            drainSpeed = 0.025,
            specialMechanic = "colorFade",  -- 文字逐渐褪色
            -- 海上生明月天涯共此时情人怨遥夜竟夕起相思（张九龄《望月怀远》，20字）
            poemText = "海上生明月，天涯共此时。\n情人怨遥夜，竟夕起相思。",
            poemChars = {
                "海", "上", "生", "明", "月",
                "天", "涯", "共", "此", "时",
                "情", "人", "怨", "遥", "夜",
                "竟", "夕", "起", "相", "思",
            },
            storyBefore = {
                { portrait = "image/portrait_suwan_c4.png", effect = "fadeIn" },  -- 疲惫/面具脱落
                "第二次来，她迟到了四十分钟。头发没扎。不是故意披着——是没有力气伸手扎。",
                "「不好意思。出门……花了很长时间。」",
                "今天是 4×5。二十个字。",
                "「海上生明月，天涯共此时。情人怨遥夜，竟夕起相思。」",
                "「张九龄。《望月怀远》。」一个字没卡。",
            },
            storyAfter = {
                { portrait = "image/portrait_suwan_c4.png", effect = "fadeIn" },  -- 方格后重新出现（疲惫）
                "「以前讲到'情人怨遥夜'——不是情人，是有情的人——我在教室里哭了。同学以为我失恋了。」",
                "「现在知道它好。分析得出来。论文我能写三千字。」",
                "「但就是感觉不到了。像隔着一层玻璃。看得见烟花，听得见声音，但那个'哇'的一下——没有了。」",
                "「脑子像灌了水泥。明明知道该做什么，但就是……动不了。」",
            },
        },
        -- 疗程 3：说出来（4×4 古诗词，盲玩——展示5秒后隐藏）
        {
            id = 3,
            gridType = "poetry",
            gridSize = 4,
            drainSpeed = 0.022,
            specialMechanic = "blindPlay",  -- 展示5秒后隐藏，凭记忆还原
            -- 人生若只如初见何事秋风悲画扇（纳兰容若，含标点共16字）
            poemText = "人生若只如初见，\n何事秋风悲画扇。",
            poemChars = {
                "人", "生", "若", "只",
                "如", "初", "见", "，",
                "何", "事", "秋", "风",
                "悲", "画", "扇", "。",
            },
            storyBefore = {
                { portrait = "image/portrait_suwan_c4.png", effect = "fadeIn" },  -- 仍然疲惫
                "今天的方格不一样。字会先出现五秒，然后全部翻过去。凭记忆点。",
                "「人生若只如初见，何事秋风悲画扇。纳兰容若。」",
                "她念得很快。五秒。记住了。",
                "「古汉语考试能答满分。有什么用呢。」",
            },
            storyAfter = {
                { portrait = "image/portrait_suwan_c4.png", effect = "fadeIn" },  -- 方格后重新出现（疲惫）
                "「我跟我最好的朋友说了。就……说了。」",
                "「我说我可能不太好。不是感冒发烧那种不好。是——那种不好。」",
                "「她没说'想开点'。」",
                "「她就说了三个字。」",
                "「'我陪你。'」",
                { portrait = "image/portrait_suwan_c5.png" },  -- 切换：带泪的真笑
                { portrait = "shake" },  -- 震动：情感决堤
                "她的眼圈红了。但她在笑。嘴咧得不好看，眼睛挤在一起。",
                "真的笑都很丑。假的才好看。",
            },
        },
    },
    -- 终幕：找回颜色的诗（4×4 诗词方格，每点一个字画面恢复一份色彩）
    finale = {
        gridType = "poetry",
        gridSize = 4,
        specialMechanic = "colorRestore",  -- 每点一个字，画面恢复一份色彩
        -- 山重水复疑无路柳暗花明又一村（陆游，含标点共16字）
        poemText = "山重水复疑无路，\n柳暗花明又一村。",
        poemChars = {
            "山", "重", "水", "复",
            "疑", "无", "路", "，",
            "柳", "暗", "花", "明",
            "又", "一", "村", "。",
        },
        storyBefore = {
            { portrait = "image/portrait_suwan_c4.png", effect = "fadeIn" },  -- 疲惫的灰色世界
            "最后一次。",
            "方格上有十六个字。全是灰色的。",
            "和她脑中的世界一样。",
        },
        storyAfter = {
            { portrait = "image/portrait_suwan_c4.png", effect = "fadeIn" },  -- 方格后重新出现（疲惫）
            "山重水复疑无路，柳暗花明又一村。",
            "陆游写的不是风景。是走到了觉得走不动的时候——又走了一步。",
            { portrait = "image/portrait_suwan_c5.png" },  -- 带泪的真笑：颜色回来了
            "颜色不是消失了。是被盖住了。",
            "还是会有灰蒙蒙的时候。不会一下子全好。她知道。",
            "但她知道了两件事：",
            "第一，那个「我陪你」不是客气话。",
            "第二，走不动的时候可以停下来。不一定要走。但不要把路忘了。",
            { portrait = "hide" },  -- 章节结束，立绘淡出
        },
        -- 每个字的点击色彩描述
        clickResponses = {
            ["山"] = "灰色裂了一条缝。远处浮出了山的轮廓——很淡的青绿。",
            ["重"] = "山后面还有山。一层压一层。颜色一层比一层深一点。",
            ["水"] = "水面亮了。蓝色的。有光在上面碎成一片一片。",
            ["复"] = "水绕过了弯，又出来了。颜色在往两边蔓延。",
            ["疑"] = "暗了一下。像走进了山的影子里。",
            ["无"] = "更暗了。什么都看不清。脚下的路模糊了。",
            ["路"] = "但路还在。看不清不等于没有。灰暗里有一条线。很细。隐隐约约。",
            ["，"] = "停顿。呼吸。路到这里拐了个弯。",
            ["柳"] = "绿色炸开了。柳枝从灰色里抽出来。鲜的。亮的。带着风在晃。",
            ["暗"] = "柳树长得密，走进去暗了。但穿过去——",
            ["花"] = "花开了。从柳暗的缝隙里透出来。先是一朵，再是一片。",
            ["明"] = "亮了。所有颜色一起回来了。像潮水一样。先是脚边，再是膝盖，再是眼前。",
            ["又"] = "又。不是「终于」，是「又」。这条路走过一次了。会再走一次。",
            ["一"] = "一。只需要一步。一个人说「我陪你」。一次伸出手。一步就够了。",
            ["村"] = "村子出来了。炊烟、屋顶、有人在门口等。走了那么远的路。到了。",
            ["。"] = "句号。",
        },
    },
}

-- 章节列表
Config.CHAPTERS = { prologue, chapter1, chapter2, chapter3 }

-- combo 阈值
Config.COMBO = {
    threshold = 3,
    drainPause = 2.0,
    maxMultiplier = 5,
}

-- 进度条配置
Config.PROGRESS = {
    maxValue = 1.0,
    warningThreshold = 0.3,
    failMessage = "今天先到这里，下次再来",
}

-- 开发者模式（绑定作者 ID，可跳过方格）
Config.DEV_USER_IDS = { "1193166727" }

-- 打字机效果速度（秒/字）
Config.TYPEWRITER_SPEED = 0.10

-- 自由练习配置
Config.FREE_PLAY = {
    gridSize = 5,
    leaderboardKey = "best_time_ms",  -- 排行榜 key（毫秒，升序，正计时）
}

-- 通关后回访配置（随机来访者 + 随机旧关卡）
Config.REVISIT = {
    -- 回访时的简短对话（随机挑一条）
    dialogues = {
        { character = "张敬山", lines = {
            "「小同志，我又来了。今天隔壁棋牌室人少，不过我还是喜欢来这边。」",
            "他保温杯放在桌上，这次瓶盖放对了。",
        }},
        { character = "张敬山", lines = {
            "「昨晚梦到以前教书的日子了。梦里学生们的脸都很清楚。」",
            "他笑了笑，眼角有点湿。",
        }},
        { character = "林小北", lines = {
            "「姐姐！我今天在学校坐了整整一节课没动！老师都惊了！」",
            "他说着说着就开始转笔。",
        }},
        { character = "林小北", lines = {
            "「妈妈说我最近作业写得比以前快了。其实我就是少发了点呆。」",
            "他想了想又补一句：「也就少了一点点。」",
        }},
        { character = "苏晚", lines = {
            "「今天读了一首新诗，觉得应该来找你念一念。」",
            "她声音很轻，但比上次亮了一些。",
        }},
        { character = "苏晚", lines = {
            "「学姐说我最近气色好了。我说可能是因为睡眠好了一点。」",
            "她顿了顿：「其实不只是睡眠。」",
        }},
    },
}

return Config
