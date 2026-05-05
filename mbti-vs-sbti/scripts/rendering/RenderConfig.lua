-- ============================================================================
-- RenderConfig.lua — 渲染层视觉常量
-- 所有尺寸/颜色/动画参数的唯一权威源
-- ============================================================================

local CFG = require("data.config")

local RC = {}

-- ============================================================================
-- 十字形战场几何（逻辑像素，来源：config.lua + rendering-design.md）
-- ============================================================================
RC.MAP = {
    CENTER_SIZE  = CFG.GAME.CENTER_SIZE,     -- 160  中央区域边长
    ARM_WIDTH    = CFG.GAME.ARM_WIDTH,       -- 120  臂廊宽度
    ARM_LENGTH   = CFG.GAME.ARM_LENGTH,      -- 200  臂廊长度
    TILE_SIZE    = 36,                       -- 单个瓦片边长（视觉装饰用）
}

--- 计算十字形地图总尺寸（像素）
--- 宽: ARM_LENGTH + CENTER_SIZE + ARM_LENGTH (西臂+中央+东臂)
--- 高: ARM_LENGTH + CENTER_SIZE + ARM_LENGTH (北臂+中央+南臂)
RC.MAP.TOTAL_W = RC.MAP.ARM_LENGTH + RC.MAP.CENTER_SIZE + RC.MAP.ARM_LENGTH  -- 560
RC.MAP.TOTAL_H = RC.MAP.ARM_LENGTH + RC.MAP.CENTER_SIZE + RC.MAP.ARM_LENGTH  -- 560

-- ============================================================================
-- 水晶
-- ============================================================================
RC.CRYSTAL = {
    COLLISION_R   = CFG.GAME.CRYSTAL_RADIUS,   -- 24  碰撞半径
    VISUAL_R      = 36,                        -- 视觉半径（八角形外接圆）
    COLOR_NORMAL  = { 120, 100, 220, 255 },    -- 正常态蓝紫色
    COLOR_HURT    = { 255, 60, 60, 255 },      -- 受伤闪红
    CRACK_STAGES  = { 0.75, 0.50, 0.25 },     -- 裂纹出现阈值
}

-- ============================================================================
-- 单位渲染
-- ============================================================================
RC.UNIT = {
    COLLISION_R      = CFG.GAME.UNIT_RADIUS,   -- 18  碰撞半径
    SPRITE_SIZE      = 48,                     -- 全身立绘默认渲染宽度
    SPRITE_SIZE_BOSS = 72,                     -- BOSS +50%
    SHADOW_RX        = 16,                     -- 底部阴影椭圆半宽
    SHADOW_RY        = 6,                      -- 底部阴影椭圆半高
    SHADOW_ALPHA     = 60,                     -- 底部阴影透明度

    -- 选中态
    SELECT_RING_R    = 24,                     -- 选中脚下光圈半径
    SELECT_PULSE_MIN = 0.8,                    -- 光圈脉冲最小缩放
    SELECT_PULSE_MAX = 1.2,                    -- 光圈脉冲最大缩放
    SELECT_PULSE_SPD = 3.0,                    -- 光圈脉冲频率(Hz)

    -- HP 条
    HP_BAR_W         = 32,
    HP_BAR_H         = 4,
    HP_BAR_OFFSET_Y  = -6,                    -- HP条在单位上方偏移

    -- 摇晃滑动动画
    WOBBLE_ANGLE     = 5,                      -- 最大摇晃角度(度)
    WOBBLE_SPEED     = 6.0,                    -- 摇晃频率(Hz)
}

-- ============================================================================
-- MBTI 四色组（16Personalities 标准色）
-- ============================================================================
RC.COLOR_GROUPS = {
    analysts  = { color = { 155, 89, 182 },  name = "分析家", direction = "north" },  -- #9B59B6 紫
    diplomats = { color = { 46, 204, 113 },  name = "外交家", direction = "south" },  -- #2ECC71 绿
    sentinels = { color = { 52, 152, 219 },  name = "守护者", direction = "west"  },  -- #3498DB 蓝
    explorers = { color = { 241, 196, 15 },  name = "探险家", direction = "east"  },  -- #F1C40F 黄
}

--- MBTI 代码 → 色组名映射
RC.MBTI_TO_GROUP = {
    INTJ = "analysts",  INTP = "analysts",  ENTJ = "analysts",  ENTP = "analysts",
    INFJ = "diplomats", INFP = "diplomats", ENFJ = "diplomats", ENFP = "diplomats",
    ISTJ = "sentinels", ISFJ = "sentinels", ESTJ = "sentinels", ESFJ = "sentinels",
    ISTP = "explorers", ISFP = "explorers", ESTP = "explorers", ESFP = "explorers",
}

--- 方向 → 色组名映射
RC.DIR_TO_GROUP = {
    north = "analysts",
    south = "diplomats",
    west  = "sentinels",
    east  = "explorers",
}

-- ============================================================================
-- 竖屏分辨率约束
-- ============================================================================
RC.SCREEN = {
    ORIENTATION   = "portrait",        -- 固定竖屏
    REF_W         = 390,               -- 参考设计宽度（iPhone 14 逻辑分辨率）
    REF_H         = 844,               -- 参考设计高度
    MIN_ASPECT    = 9 / 16,            -- 最窄比例 0.5625（如 9:16）
    MAX_ASPECT    = 3 / 4,             -- 最宽比例 0.75  （如 3:4 iPad）
}

-- ============================================================================
-- 屏幕分区 — 百分比定义（基于参考分辨率 390×844）
-- key = { factor, base }  → base: "w" = screenW, "h" = screenH
-- ============================================================================
local LAYOUT_PCT = {
    HUD_H       = { 44  / 844, "h" },   -- 5.21%h  顶部 HUD 高度
    PANEL_H     = { 230 / 844, "h" },   -- 27.25%h 底部指挥面板高度（增高：选兵2行+详情行+安全区）
    MINIMAP_W   = { 85  / 390, "w" },   -- 21.79%w 小地图宽度（缩小腾出详情面板空间）
    MINIMAP_H   = { 85  / 390, "w" },   -- 21.79%w 小地图高度（正方形，基于宽）
    QUICKBAR_ROW_H = { 38 / 390, "w" }, -- 9.74%w  选兵栏每行高度（加高容纳等级徽章+MBTI标签）
    AVATAR_SIZE = { 28  / 390, "w" },   -- 7.18%w  头像尺寸（缩小到28px@390w，2行×8列）
    FUNC_BTN_W  = { 60  / 390, "w" },   -- 15.38%w 功能按钮区域宽度（略缩小）
    PADDING     = { 6   / 390, "w" },   -- 1.54%w  通用内边距
    BTN_SIZE    = { 32  / 390, "w" },   -- 8.21%w  功能按钮尺寸
    BTN_GAP     = { 8   / 390, "w" },   -- 2.05%w  功能按钮间距
    CELL_GAP    = { 5   / 390, "w" },   -- 1.28%w  选兵栏单元间距（加大呼吸空间）
    QUICKBAR_SEP = { 4  / 390, "w" },   -- 1.03%w  选兵栏与下行的分隔间距
    SAFE_BOTTOM = { 12  / 390, "w" },   -- 3.08%w  底部安全区（手机导航栏遮挡）
}

-- 初始化为参考分辨率下的默认像素值
RC.LAYOUT = {}
for k, def in pairs(LAYOUT_PCT) do
    local base = (def[2] == "w") and RC.SCREEN.REF_W or RC.SCREEN.REF_H
    RC.LAYOUT[k] = math.floor(def[1] * base + 0.5)
end

--- 根据实际逻辑分辨率解析百分比布局为像素值
--- 必须在 Start() 获取逻辑尺寸后调用一次
---@param screenW number 逻辑屏幕宽
---@param screenH number 逻辑屏幕高
function RC.resolve(screenW, screenH)
    for k, def in pairs(LAYOUT_PCT) do
        local base = (def[2] == "w") and screenW or screenH
        RC.LAYOUT[k] = math.floor(def[1] * base + 0.5)
    end
    -- DEV-4: 最小面板高度保护 — 防止宽短屏幕(iPad 3:4)下底部内容被截断
    -- 最小高度 = quickbar(2行) + 分隔 + 小地图行 + 安全区 + padding
    local minPanelH = RC.LAYOUT.QUICKBAR_ROW_H * 2 + RC.LAYOUT.CELL_GAP
                    + RC.LAYOUT.QUICKBAR_SEP
                    + RC.LAYOUT.MINIMAP_H
                    + RC.LAYOUT.SAFE_BOTTOM
                    + RC.LAYOUT.PADDING * 3
    if RC.LAYOUT.PANEL_H < minPanelH then
        print(string.format("[RenderConfig] PANEL_H clamped: %d → %d (min for content)", RC.LAYOUT.PANEL_H, minPanelH))
        RC.LAYOUT.PANEL_H = minPanelH
    end
    print(string.format("[RenderConfig] resolve: %.0fx%.0f → HUD_H=%d PANEL_H=%d MINIMAP=%dx%d AVATAR=%d PAD=%d BTN=%d ROW_H=%d SAFE_B=%d",
        screenW, screenH,
        RC.LAYOUT.HUD_H, RC.LAYOUT.PANEL_H,
        RC.LAYOUT.MINIMAP_W, RC.LAYOUT.MINIMAP_H,
        RC.LAYOUT.AVATAR_SIZE, RC.LAYOUT.PADDING, RC.LAYOUT.BTN_SIZE,
        RC.LAYOUT.QUICKBAR_ROW_H, RC.LAYOUT.SAFE_BOTTOM))
end

-- ============================================================================
-- Idle 微动画参数（活人感 Phase 1）
-- 呼吸缩放 + 重心晃动 + 上下漂浮，按 role 差异化
-- phase 偏移由 unitId * PHASE_STEP 计算，16 个单位自然错开
-- ============================================================================
RC.IDLE = {
    PHASE_STEP = 0.7,  -- 相位偏移步长（避免整数倍同步）

    -- 默认参数（兜底，实际按 role 覆盖）
    DEFAULT = {
        breathAmp   = 0.020,   -- 呼吸缩放幅度（±2%）
        breathFreq  = 0.8,     -- 呼吸频率(Hz)
        swayAngle   = 2.0,     -- 重心晃动角度(°)
        swayFreq    = 0.3,     -- 晃动频率(Hz)
        bobAmp      = 1.5,     -- 上下漂浮幅度(px)
        bobFreq     = 0.5,     -- 漂浮频率(Hz)
    },

    -- 角色差异化参数
    assault = {
        breathAmp   = 0.025,   -- 呼吸幅度稍大（精力旺盛）
        breathFreq  = 1.0,     -- 呼吸稍快
        swayAngle   = 3.0,     -- 晃动角度大（好动）
        swayFreq    = 0.5,     -- 晃动频率高
        bobAmp      = 2.0,     -- 漂浮幅度大
        bobFreq     = 0.6,
        -- fidget: 原地弹跳
        fidgetType  = "bounce",
        fidgetChance = 0.003,  -- 每帧触发概率（~60fps → 每~5.5s一次）
        fidgetDur   = 0.30,    -- 持续时间(s)
        fidgetAmp   = 1.10,    -- 弹跳纵向拉伸倍率
    },
    tank = {
        breathAmp   = 0.015,   -- 呼吸幅度小（沉稳）
        breathFreq  = 0.6,     -- 呼吸很慢（体格大）
        swayAngle   = 1.0,     -- 几乎不晃（稳如磐石）
        swayFreq    = 0.2,
        bobAmp      = 0.8,     -- 基本不漂浮（重）
        bobFreq     = 0.3,
        fidgetType  = nil,     -- 坦克无偶发行为，沉稳如山
    },
    ranged = {
        breathAmp   = 0.020,
        breathFreq  = 0.9,
        swayAngle   = 1.5,
        swayFreq    = 0.35,
        bobAmp      = 1.2,
        bobFreq     = 0.45,
        -- fidget: 警觉张望（快速左右扭头）
        fidgetType  = "lookAround",
        fidgetChance = 0.002,
        fidgetDur   = 0.60,
        fidgetAmp   = 8.0,    -- 扭头角度(°)
    },
    healer = {
        breathAmp   = 0.020,
        breathFreq  = 0.7,
        swayAngle   = 2.0,
        swayFreq    = 0.25,
        bobAmp      = 1.8,     -- 漂浮感强（灵性）
        bobFreq     = 0.4,
        -- fidget: 治疗光晕脉冲
        fidgetType  = "glow",
        fidgetChance = 0.0015,
        fidgetDur   = 1.00,
        fidgetAmp   = 40,     -- 光圈最大alpha
    },
    support = {
        breathAmp   = 0.018,
        breathFreq  = 0.8,
        swayAngle   = 1.5,
        swayFreq    = 0.3,
        bobAmp      = 1.5,
        bobFreq     = 0.5,
        -- fidget: 光环涟漪（周期性扩散环）
        fidgetType  = "aura",
        fidgetInterval = 4.0,  -- 每4秒一次（确定性触发，非概率）
        fidgetDur   = 0.80,
        fidgetAmp   = 28,     -- 涟漪最大半径(px)
    },
    special = {
        breathAmp   = 0.022,
        breathFreq  = 0.85,
        swayAngle   = 3.5,    -- 晃动幅度最大（古灵精怪）
        swayFreq    = 0.4,
        bobAmp      = 2.5,    -- 漂浮感最强
        bobFreq     = 0.55,
        -- fidget: 不规则抖动
        fidgetType  = "twitch",
        fidgetChance = 0.0025,
        fidgetDur   = 0.15,
        fidgetAmp   = 3.0,    -- 抖动像素
    },
}

-- ── Phase2 扩展参数 ──
RC.IDLE.YAWN = {
    IDLE_THRESHOLD = 8.0,   -- 静止超过8秒后有概率打哈欠
    CHANCE         = 0.001, -- 达阈值后每帧触发概率(~60fps → 每~16s一次)
    DUR            = 1.2,   -- 哈欠持续时间(s)
    SCALE_Y        = 1.08,  -- 纵向拉伸峰值
    TILT_ANGLE     = 3.0,   -- 微后仰角度(°)
}
RC.IDLE.BOSS_APPEAR = {
    DUR            = 0.35,  -- 全员微颤持续(s)
    AMP            = 2.5,   -- 抖动幅度(px)
    RECOIL         = 1.5,   -- 后退位移(px)
}
RC.IDLE.MUTUAL_GAZE = {
    INTERVAL       = 6.0,   -- 检查间隔(s)
    CHANCE         = 0.3,   -- 每次检查的触发概率
    DUR            = 1.0,   -- 对视持续时间(s)
    DIST_THRESHOLD = 60,    -- 判定为"相邻"的距离(px)
}

-- ============================================================================
-- 战斗特效参数
-- ============================================================================
RC.FX = {
    -- 伤害数字
    DMG_FLOAT_SPEED   = 30,     -- 上浮速度(px/s)
    DMG_DURATION      = 0.8,    -- 持续时间(s)
    DMG_FONT_SIZE     = 14,     -- 字号

    -- 死亡动画
    DEATH_DURATION    = 0.4,    -- 持续时间(s)
    DEATH_SPIN_SPEED  = 720,    -- 旋转速度(deg/s)

    -- 升级动画
    LVUP_PULSE_SCALE  = 1.5,    -- 脉冲放大倍率
    LVUP_DURATION     = 0.6,    -- 持续时间(s)

    -- 水晶受伤
    CRYSTAL_FLASH_DUR = 0.15,   -- 红闪持续(s)
    SCREEN_SHAKE_DUR  = 0.3,    -- 屏幕震动持续(s)
    SCREEN_SHAKE_AMP  = 4,      -- 震动振幅(px)

    -- 打击闪光
    HIT_FLASH_R       = 12,     -- 白色圆扩散半径
    HIT_FLASH_DUR     = 0.1,    -- 持续时间(s)

    -- 方向解锁
    DIR_UNLOCK_DUR    = 1.0,    -- 通道亮起动画时间(s)

    -- ── VFX 投射物 ──
    PROJ_SPEED        = 280,    -- 飞行速度(px/s)
    PROJ_LENGTH       = 10,     -- 弹丸拖尾长度(px)
    PROJ_WIDTH         = 3,     -- 弹丸宽度(px)
    PROJ_GLOW_R       = 6,     -- 尾部发光半径(px)

    -- ── VFX 增强伤害数字 ──
    VDMG_FONT_SIZE    = 13,     -- 普通伤害字号
    VDMG_CRIT_SIZE    = 18,     -- 暴击伤害字号
    VDMG_KILL_SIZE    = 16,     -- 击杀伤害字号
    VDMG_FLOAT_SPEED  = 28,     -- 上浮速度(px/s)
    VDMG_DURATION     = 0.65,   -- 持续时间(s)
    VDMG_SPREAD       = 8,     -- 水平随机散布(px)

    -- ── VFX 击杀爆发粒子 ──
    KILL_PARTICLE_COUNT    = 8,    -- 每次击杀粒子数
    KILL_PARTICLE_SPEED    = 60,   -- 粒子初速度(px/s)
    KILL_PARTICLE_DURATION = 0.45, -- 粒子持续时间(s)
    KILL_PARTICLE_SIZE     = 3,    -- 粒子半径(px)
    KILL_BOSS_PARTICLE_COUNT = 14, -- BOSS击杀粒子数
    KILL_BOSS_PARTICLE_SPEED = 90, -- BOSS粒子速度

    -- ── P2-A 升级视觉增强 ──
    LVUP_GROWTH_DUR   = 0.5,    -- 成长动画时长(s)
    LVUP_GROWTH_SCALE = 1.35,   -- 最大放大倍率
    LVUP_FLASH_DUR    = 0.15,   -- 闪白持续时间(s)
    LVUP_TEXT_DUR     = 1.5,    -- 屏幕中央文字持续(s)
    LVUP_HIGHLIGHT_DUR = 2.0,   -- 面板高亮持续(s)

    -- ── P2-B 水晶美化 ──
    RUNE_RING_R       = 48,     -- 符文环半径(px)
    RUNE_RING_SPEED   = 0.15,   -- 符文环旋转速度(圈/s)
    RUNE_COUNT        = 8,      -- 符文符号数量
    RUNE_FONT_SIZE    = 9,      -- 符文字号
    RUNE_ALPHA        = 100,    -- 符文基础透明度
    HEAL_PARTICLE_COUNT = 6,    -- 治愈粒子数
    HEAL_PARTICLE_DUR = 1.2,    -- 治愈粒子生命周期(s)
    HEAL_PARTICLE_SPEED = 25,   -- 治愈粒子上浮速度(px/s)
    SHOCKWAVE_DUR     = 0.4,    -- 受击冲击波持续(s)
    SHOCKWAVE_R       = 60,     -- 冲击波最大半径(px)
    GROUND_CRACK_R    = 50,     -- 地面裂纹最大半径(px)

    -- ── VFX 水晶受击增强 ──
    CRYSTAL_SHAKE_AMP = 3,      -- 水晶受击屏幕震幅(px)
    CRYSTAL_SHAKE_DUR = 0.2,    -- 水晶受击震动时长(s)
    BOSS_SHAKE_AMP    = 5,      -- BOSS出场震幅(px)
    CRIT_SHAKE_AMP    = 2,      -- 暴击震幅(px)
}

-- ============================================================================
-- 方向木桩
-- ============================================================================
RC.STAKES = {
    COUNT        = 3,          -- 每条臂入口木桩数量
    WIDTH        = 12,         -- 木桩宽度
    HEIGHT_UP    = 20,         -- 升起高度（挡路）
    HEIGHT_DOWN  = 4,          -- 降下高度（通道开放）
    ANIM_DUR     = 0.5,        -- 升降动画时间(s)
    COLOR        = { 120, 90, 60, 255 },  -- 木桩颜色（棕色）
}

-- ============================================================================
-- 通用颜色
-- ============================================================================
RC.COLORS = {
    BG_DARK       = { 58, 54, 48, 255 },       -- 暖灰深底（GDD 7.3 暖灰基调）
    TILE_ACTIVE   = { 165, 155, 138, 255 },    -- 活跃通道瓦片色（暖米灰）
    TILE_ACTIVE_B = { 148, 140, 125, 255 },    -- 棋盘格交替色（暗格）
    TILE_LOCKED   = { 85, 80, 72, 200 },       -- 锁定通道灰暗色
    TILE_LOCKED_B = { 75, 70, 64, 200 },       -- 锁定棋盘交替色
    TILE_CENTER   = { 180, 170, 150, 255 },    -- 中央区域瓦片色（米黄偏亮）
    TILE_CENTER_B = { 162, 154, 138, 255 },    -- 中央棋盘交替色
    TILE_GRID     = { 120, 110, 95, 60 },      -- 瓦片网格线色（暖灰）
    TILE_DIAG     = { 110, 102, 88, 30 },      -- 瓦片对角线装饰色
    HP_PLAYER     = { 80, 220, 80, 220 },      -- 我方 HP 条绿色
    HP_ENEMY      = { 220, 60, 60, 220 },      -- 敌方 HP 条红色
    HP_BG         = { 40, 40, 40, 180 },       -- HP 条背景
    SELECT_RING   = { 255, 255, 255, 160 },    -- 选中光圈白色
    DEPLOY_RANGE  = { 80, 140, 255, 40 },      -- 可部署区域半透明蓝
    WARNING_RED   = { 255, 40, 40, 80 },       -- 屏幕红闪
    BOSS_GLOW     = { 255, 215, 0, 160 },      -- BOSS 金色光环
    -- 投射物角色颜色
    PROJ_ASSAULT  = { 255, 100, 80 },           -- 突击：红橙
    PROJ_TANK     = { 100, 160, 255 },          -- 坦克：蓝
    PROJ_RANGED   = { 255, 220, 60 },           -- 远程：金黄
    PROJ_HEALER   = { 100, 255, 160 },          -- 治疗：绿
    PROJ_SUPPORT  = { 180, 140, 255 },          -- 支援：紫
    PROJ_SPECIAL  = { 255, 180, 255 },          -- 特殊：粉
    PROJ_CRYSTAL  = { 180, 220, 255 },          -- 水晶自卫：冰蓝
    TEXT_WHITE    = { 255, 255, 255, 240 },
    TEXT_DIM      = { 200, 190, 175, 200 },     -- 暗文字（暖灰调）
    TEXT_GOLD     = { 255, 220, 80, 255 },
    -- 面板 UI 色
    PANEL_BG      = { 48, 44, 38, 220 },       -- 面板底色（暖灰深色）
    PANEL_BORDER  = { 120, 110, 90, 150 },     -- 面板边框
    PANEL_ACCENT  = { 180, 165, 130, 200 },    -- 面板强调色（暖金）
}

-- ============================================================================
-- 九宫格 UI 素材配置（简洁风 — B组预制素材，干净边框不繁杂）
-- ============================================================================
RC.NINE_SLICE = {
    --- 金色面板（标题、结算、天赋选择、人格总览外框）
    --- 128×128, 简洁金边, 边框8px
    PANEL_GEM = {
        image = "image/ui_9s_panel_gold.png",
        slice = { 8, 8, 8, 8 },
    },
    --- 石面板（问答、游戏结束、天赋列表外框）
    --- 128×128, 简洁石纹边, 边框8px
    PANEL_CRYSTAL = {
        image = "image/ui_9s_panel_stone.png",
        slice = { 8, 8, 8, 8 },
    },
    --- 蓝色卡片（天赋三选一卡片、人格卡片）
    --- 96×128, 简洁蓝边, 边框8px
    CARD_GEM = {
        image = "image/ui_9s_card_blue.png",
        slice = { 8, 8, 8, 8 },
    },
    --- 金色按钮（答题选项、再来一局、开始游戏）
    --- 128×40, 简洁金色按钮, 边框5px
    BTN_GEM = {
        image = "image/ui_9s_btn_gold.png",
        slice = { 5, 5, 5, 5 },
    },
    --- 提示框
    --- 128×96, 边框6px
    TOOLTIP = {
        image = "image/ui_9s_tooltip.png",
        slice = { 6, 6, 6, 6 },
    },
}

--- 标题界面素材
RC.TITLE = {
    BG_IMAGE   = "image/title_bg_battle_v3_20260419182803.png",
    TEXT_IMAGE = "image/title_text_art_20260419181404.png",
}

return RC
