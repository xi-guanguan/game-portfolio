-- ============================================================================
-- GameTheme — 全局主题色字典
-- 节拍前夜 (Beat Eve) 所有 UI 颜色的统一来源
-- 替代各文件散落的 local COLORS / local TC 硬编码
--
-- 使用方式:
--   local GT = require("core.GameTheme")
--   backgroundColor = GT.panelBg
--   fontColor = GT.textPrimary
--   borderColor = GT.border
--
-- 辅助函数:
--   GT.withAlpha(color, alpha)   → 返回新表 {r,g,b,newAlpha}
--   GT.tint(color, factor)       → 亮度缩放（>1 变亮, <1 变暗）
--   GT.screenColors(screenName)  → 获取屏幕级 COLORS 表（兼容渐进迁移）
--
-- v1.0 — 2026-03-08
-- ============================================================================

local GT = {}

-- ============================================================================
-- §1 辅助函数
-- ============================================================================

--- 创建颜色的 alpha 变体（返回新表，不修改原表）
---@param c table {r,g,b,a}
---@param a number 新 alpha (0-255)
---@return table {r,g,b,a}
function GT.withAlpha(c, a)
    return { c[1], c[2], c[3], a }
end

--- 亮度缩放（返回新表）
---@param c table {r,g,b,a}
---@param factor number >1 变亮, <1 变暗
---@return table {r,g,b,a}
function GT.tint(c, factor)
    return {
        math.min(255, math.floor(c[1] * factor)),
        math.min(255, math.floor(c[2] * factor)),
        math.min(255, math.floor(c[3] * factor)),
        c[4] or 255,
    }
end

--- 混合两色（线性插值, 返回新表）
---@param a table {r,g,b,a}
---@param b table {r,g,b,a}
---@param t number 0.0=全a, 1.0=全b
---@return table {r,g,b,a}
function GT.lerp(a, b, t)
    local s = 1 - t
    return {
        math.floor(a[1] * s + b[1] * t),
        math.floor(a[2] * s + b[2] * t),
        math.floor(a[3] * s + b[3] * t),
        math.floor((a[4] or 255) * s + (b[4] or 255) * t),
    }
end

-- ============================================================================
-- §2 基础色板（原子色值，所有语义色引用这里）
-- ============================================================================

-- 主题紫色族
local PURPLE_DEEP    = { 26, 15, 46, 255 }   -- 最深背景
local PURPLE_DARK    = { 40, 25, 70, 255 }    -- 面板背景基色
local PURPLE_MID     = { 60, 40, 100, 255 }   -- 次级按钮/面板
local PURPLE_LIGHT   = { 100, 50, 160, 255 }  -- 主按钮背景
local PURPLE_ACCENT  = { 212, 165, 255, 255 } -- 主强调色（薰衣草）
local PURPLE_GLOW    = { 240, 210, 255, 255 } -- 高亮/悬停态
local PURPLE_DIM     = { 140, 100, 180, 255 } -- 暗强调色

-- 边框色族
local BORDER_LIGHT   = { 140, 100, 180, 150 } -- 标准边框
local BORDER_DIM     = { 120, 100, 160, 120 } -- 淡边框（最常用）
local BORDER_FAINT   = { 100, 80, 140, 80 }   -- 微边框
local BORDER_DEEP    = { 80, 70, 120, 150 }   -- 深色边框

-- 功能色
local GOLD           = { 255, 215, 0, 255 }
local HEAL_GREEN     = { 68, 255, 68, 255 }
local DANGER_RED     = { 255, 100, 80, 255 }
local SKILL_BLUE     = { 120, 200, 255, 255 }
local SHOP_ORANGE    = { 255, 180, 80, 255 }
local REST_TEAL      = { 100, 220, 180, 255 }

-- 中性色
local WHITE          = { 255, 255, 255, 255 }
local TRANSPARENT    = { 0, 0, 0, 0 }

-- ============================================================================
-- §3 语义色 — 全局通用（所有屏幕共享）
-- ============================================================================

-- ── 背景 ──
GT.bg              = PURPLE_DEEP                            -- 屏幕主背景
GT.panelBg         = { PURPLE_DARK[1], PURPLE_DARK[2], PURPLE_DARK[3], 200 }  -- 面板背景
GT.panelBgDeep     = { 20, 12, 40, 220 }                   -- 深色面板（Tooltip/嵌入）
GT.panelBgLight    = { 50, 35, 80, 200 }                   -- 浅色面板（选项/卡片）
GT.overlayBg       = { PURPLE_DEEP[1], PURPLE_DEEP[2], PURPLE_DEEP[3], 120 }  -- 半透明遮罩
GT.overlayBgDark   = { 10, 5, 25, 230 }                    -- 深遮罩（导航栏底）
GT.transparent     = TRANSPARENT

-- ── 文字 ──
GT.textPrimary     = WHITE                                  -- 主文字
GT.textSecondary   = { 180, 170, 200, 255 }                -- 次要文字（全局统一！）
GT.textMuted       = { 210, 200, 230, 240 }                -- 柔和文字
GT.textDim         = { 200, 190, 220, 230 }                -- 微暗文字
GT.textFaint       = { 180, 170, 200, 180 }                -- 极暗文字
GT.textLight       = { 220, 210, 240, 255 }                -- 亮色正文

-- ── 强调/高亮 ──
GT.accent          = PURPLE_ACCENT                          -- 主强调色 {212,165,255}
GT.accentDim       = PURPLE_DIM                             -- 暗强调色 {140,100,180}
GT.accentGlow      = PURPLE_GLOW                            -- 高亮态   {240,210,255}
GT.gold            = GOLD                                   -- 金色
GT.goldDim         = { 255, 215, 0, 220 }                  -- 金色微暗

-- ── 状态色 ──
GT.healGreen       = HEAL_GREEN                             -- 回复/治疗绿
GT.dangerRed       = DANGER_RED                             -- 危险/伤害红
GT.skillBlue       = SKILL_BLUE                             -- 技艺蓝
GT.shopOrange      = SHOP_ORANGE                            -- 商店暖橙
GT.restTeal        = REST_TEAL                              -- 休息点青绿

-- ── 边框 ──
GT.border          = BORDER_DIM                             -- 标准边框 {120,100,160,120}
GT.borderLight     = BORDER_LIGHT                           -- 亮边框 {140,100,180,150}
GT.borderFaint     = BORDER_FAINT                           -- 微边框 {100,80,140,80}
GT.borderDeep      = BORDER_DEEP                            -- 深边框 {80,70,120,150}

-- ── 分割线 ──
GT.separator       = { 120, 100, 160, 60 }                 -- 分割线

-- ── 按钮：主按钮（紫色） ──
GT.btnPrimaryBg       = { PURPLE_LIGHT[1], PURPLE_LIGHT[2], PURPLE_LIGHT[3], 230 }  -- {100,50,160,230}
GT.btnPrimaryBorder   = PURPLE_ACCENT                       -- {212,165,255,255}
GT.btnPrimaryHover    = PURPLE_GLOW                         -- {240,210,255,255}
GT.btnPrimaryText     = WHITE

-- ── 按钮：次按钮（暗紫） ──
GT.btnSecondaryBg     = { PURPLE_MID[1], PURPLE_MID[2], PURPLE_MID[3], 200 }  -- {60,40,100,200}
GT.btnSecondaryBorder = BORDER_LIGHT                        -- {140,100,180,150}
GT.btnSecondaryHover  = { 200, 160, 240, 220 }
GT.btnSecondaryText   = PURPLE_ACCENT

-- ── 按钮：危险按钮（红色） ──
GT.btnDangerBg        = { 80, 30, 30, 200 }
GT.btnDangerBorder    = { 180, 60, 60, 150 }
GT.btnDangerHover     = { 255, 100, 100, 220 }

-- ── 按钮：通用/标准按钮 ──
GT.btnBg              = { 40, 30, 60, 180 }                -- 通用按钮背景
GT.btnBorder          = BORDER_DIM                          -- {120,100,160,120}
GT.btnText            = { 200, 190, 220, 255 }
GT.btnHover           = { 200, 160, 240, 220 }

-- ── 按钮：GM/开发者按钮 ──
GT.gmBtnBg            = { 50, 40, 70, 180 }
GT.gmBtnBorder        = { 100, 90, 130, 150 }
GT.gmBtnHover         = { 150, 130, 180, 220 }
GT.gmBtnText          = { 160, 150, 180, 255 }

-- ── 模态框/弹窗 ──
GT.modalBg            = { 40, 25, 70, 150 }                -- 弹窗面板背景
GT.modalBorder        = BORDER_FAINT                        -- 弹窗边框
GT.modalMaskColor     = { 0, 0, 0, 160 }                   -- 弹窗遮罩

-- ── HP条 ──
GT.hpBarBg            = { 0, 0, 0, 150 }                   -- HP条底板
GT.hpPlayer           = { 68, 255, 68, 200 }               -- 玩家HP填充
GT.hpEnemy            = { 255, 80, 80, 200 }               -- 敌人HP填充
GT.hpShield           = { 100, 180, 255, 180 }             -- 护盾

-- ── 卡片 ──
GT.cardBg             = { 60, 40, 100, 120 }               -- 技艺卡片背景
GT.cardBgDark         = { 40, 30, 60, 80 }                 -- 暗色卡片（未解锁）
GT.cardInstBg         = { 80, 60, 30, 100 }                -- 乐器卡片背景
GT.cardInstBgDark     = { 40, 30, 20, 80 }                 -- 乐器暗色卡片

-- ── 版本号 ──
GT.versionColor       = { 100, 90, 130, 180 }

-- ── 图鉴按钮（金色） ──
GT.codexBorder        = { 180, 140, 60, 150 }
GT.codexHover         = { 255, 215, 0, 220 }
GT.codexText          = { 255, 215, 0, 220 }

-- ── 开发面板 ──
GT.devBtnBg           = { 60, 40, 90, 200 }
GT.devBtnBorder       = { 160, 130, 220, 120 }
GT.devBtnText         = { 230, 220, 255, 255 }
GT.devLabelColor      = { 180, 170, 210, 200 }
GT.devPanelBg         = { 20, 12, 40, 220 }

-- ── 消息区域 ──
GT.msgBg              = { 80, 60, 120, 120 }
GT.msgBorder          = { 140, 100, 180, 100 }

-- ── 胜利横幅 ──
GT.victoryBg          = { 40, 20, 60, 230 }
GT.victoryText        = { 255, 230, 180, 220 }

-- ============================================================================
-- §4 屏幕专属色覆盖
-- 每个屏幕可以有自己的 accent 色调（商店=暖橙, 休息=青绿, 战斗=紫）
-- 通过 GT.screenColors(name) 获取一个兼容现有 local COLORS 结构的表
-- ============================================================================

local SCREEN_OVERRIDES = {
    -- 战斗/地图/标题/图鉴/奖励 → 默认紫色，无需覆盖

    shop = {
        bg            = { 25, 18, 38, 255 },
        accent        = SHOP_ORANGE,
        overlayBg     = { 22, 15, 40, 120 },
        topBarBg      = { 30, 20, 48, 230 },
        soldOut       = { 100, 90, 110, 180 },
        soldOutBorder = { 80, 70, 100, 60 },
        soldOutText   = { 120, 110, 140, 200 },
        -- 卡片
        cardSkillBg   = { 45, 30, 70, 200 },
        cardInstBg    = { 60, 45, 25, 200 },
        -- 按钮
        leaveBg       = { 80, 50, 120, 220 },
        leaveBorder   = { 140, 100, 180, 150 },
        -- 标题
        skillTitle    = { 180, 140, 255, 255 },
    },

    rest = {
        bg            = { 20, 15, 35, 255 },
        accent        = REST_TEAL,
        -- 休息特有：回复按钮（背景由 DMPanel 负责，此处透明）
        healBtnBg     = { 0, 0, 0, 0 },
        healBtnBorder = { 68, 200, 68, 200 },
        -- 练习按钮（背景由 DMPanel 负责，此处透明）
        practiceBtnBg     = { 0, 0, 0, 0 },
        practiceBtnBorder = { 100, 160, 255, 200 },
        -- 按钮发光
        btnGlow       = { 255, 215, 80, 40 },
    },

    event = {
        bg            = { 22, 15, 40, 255 },
        accent        = { 200, 160, 255, 255 },
        overlayBg     = { 22, 15, 40, 120 },
        separator     = { 150, 130, 180, 60 },
        optionBg      = { 50, 35, 75, 200 },
        resultCardBg  = { 15, 10, 30, 200 },
        resultCardBorder = { 120, 100, 160, 100 },
        infoCardBg    = { 40, 30, 65, 200 },
        infoCardBorder = { 200, 160, 255, 100 },
        infoCardGlow  = { 255, 215, 80, 15 },
        -- Boss 情报专色
        bossHpColor      = { 255, 120, 120, 255 },
        bossChargeColor  = { 255, 200, 100, 255 },
        bossBigAtkColor  = { 255, 180, 100, 255 },
        bossDefendColor  = { 120, 200, 255, 255 },
        bossUnknownText  = { 150, 140, 170, 180 },
        -- 禁用态（金币不足）
        disabledBg       = { 40, 35, 45, 150 },
        disabledBorder   = { 80, 70, 90, 80 },
        disabledText     = { 120, 110, 130, 180 },
        disabledHint     = { 120, 100, 110, 150 },
    },

    map = {
        overlayBg      = { 10, 5, 25, 140 },
        panelBg        = { 20, 15, 35, 200 },
        topBarBg       = { 15, 10, 30, 200 },
        panelBorder    = { 120, 110, 150, 100 },
        -- 胜利
        victoryBg      = { 40, 20, 60, 230 },
        victoryText    = { 255, 230, 180, 220 },
    },

    navigation = {
        overlayBg       = { 10, 5, 25, 230 },
        panelBg         = { 15, 10, 30, 220 },
        panelBorder     = { 100, 90, 140, 120 },
        dangerBg        = { 80, 40, 40, 180 },
        deepPanelBg     = { 20, 15, 35, 200 },
        deepPanelBorder = { 100, 90, 130, 100 },
    },

    pause = {
        panelBg      = { 40, 30, 60, 180 },
        panelBorder  = { 120, 100, 160, 120 },
        sectionBg    = { 60, 45, 100, 200 },
        sectionBorder = { 120, 100, 160, 120 },
        confirmBtnBg = { 60, 120, 60, 200 },
        cancelBtnBg  = { 60, 45, 100, 150 },
        kbPanelBg    = { 40, 25, 70, 150 },
        kbPanelBorder = { 100, 80, 140, 80 },
        kbBtnBg      = { 80, 50, 140, 220 },
        hint         = { 150, 140, 170, 150 },
    },

    codex = {
        -- 基础色覆盖（浅色纸张背景适配）
        bg                  = { 211, 191, 143, 255 },    -- 纸张同色，遮住九宫格边缘滤波黑线
        accent              = { 130, 75, 15, 255 },     -- 深棕强调色
        accentDim           = { 110, 80, 40, 200 },
        textPrimary         = { 55, 35, 15, 255 },      -- 深棕文字
        textSecondary       = { 100, 75, 40, 210 },
        gold                = { 150, 100, 10, 255 },    -- 深金
        topBarBg            = { 160, 135, 95, 180 },    -- 深纸色半透
        topBarGlow          = { 180, 150, 80, 15 },
        returnBtnBg         = { 140, 115, 75, 160 },
        returnBtnBdr        = { 120, 90, 50, 120 },
        skillTabActiveBg    = { 130, 75, 15, 180 },     -- 深棕
        tabInactiveBg       = { 170, 145, 110, 100 },
        tabInactiveBdr      = { 140, 110, 60, 100 },
        instTabActiveBg     = { 150, 100, 10, 180 },    -- 深金
        skillCardBgUnlocked = { 190, 170, 130, 80 },
        skillCardBgLocked   = { 175, 155, 120, 60 },
        instCardBgUnlocked  = { 185, 165, 120, 80 },
        instCardBgLocked    = { 175, 155, 120, 60 },
        skillDetailText     = { 90, 70, 40, 220 },
        instDetailText      = { 100, 80, 40, 220 },
        detailBg            = { 160, 140, 100, 30 },
        lockedName          = { 130, 115, 90, 255 },
        lockedDesc          = { 140, 120, 90, 200 },
    },

    encyclopedia = {
        accent        = { 130, 75, 15, 255 },
        gold          = { 150, 100, 10, 255 },
        textPrimary   = { 55, 35, 15, 255 },
        textSecondary = { 100, 75, 40, 210 },
        skillRowBg    = { 170, 145, 100, 45 },
        instRowBg     = { 160, 130, 80, 45 },
        contentBg     = { 0, 0, 0, 0 },
        contentBorder = { 140, 110, 60, 70 },
    },

    career = {
        accent       = { 212, 165, 255, 255 },
        text         = { 220, 210, 240, 255 },
        dim          = { 160, 150, 180, 255 },
        win          = { 100, 255, 140, 255 },
        loss         = { 255, 100, 100, 255 },
        abandon      = { 255, 200, 100, 255 },
        rowEvenBg    = { 50, 35, 80, 120 },
        rowOddBg     = { 40, 25, 70, 80 },
        separator    = { 100, 80, 140, 100 },
        sectionBg    = { 40, 25, 70, 180 },
        sectionBorder = { 100, 80, 140, 80 },
    },

    tutorialModal = {
        gold          = { 255, 215, 0, 255 },
        text          = { 220, 210, 240, 255 },
        accentOrange  = { 255, 120, 80, 255 },
        dim           = { 180, 160, 210, 255 },
        separator     = { 120, 80, 180, 100 },
    },

    tutorial = {
        bg            = { 22, 15, 40, 255 },
        boxBg         = { 20, 12, 40, 220 },
        boxBorder     = { 140, 100, 220, 180 },
        nameTeacher   = { 212, 165, 255 },
        nameHero      = { 120, 200, 255 },
        text          = { 240, 235, 255 },
        indicator     = { 180, 160, 220, 180 },
        btnBg         = { 60, 40, 90, 220 },
        btnBorder     = { 180, 140, 255, 140 },
        btnText       = { 255, 255, 255 },
        maskBg        = { 22, 15, 40, 140 },
    },

    title = {
        -- 种子按钮（绿色调）
        seedBtnBg       = { 30, 50, 40, 180 },
        seedBtnBorder   = { 60, 120, 80, 150 },
        seedBtnHover    = { 100, 200, 140, 220 },
        seedBtnActiveBg = { 40, 80, 55, 220 },
        -- Debug按钮（紫色调）
        debugBtnBg       = { 40, 35, 60, 180 },
        debugBtnBorder   = { 80, 70, 120, 150 },
        debugBtnHover    = { 140, 130, 200, 220 },
        debugBtnActiveBg = { 60, 45, 90, 220 },
        -- 秘曲按钮（紫强调）
        secretBtnBg     = { 50, 35, 80, 180 },
        secretBtnBorder = { 100, 90, 130, 150 },
        secretBtnHover  = { 200, 160, 240, 220 },
    },

    battle = {
        -- 意图面板背景（按技能类型）
        intentAttackBg  = { 80, 60, 120, 150 },
        intentDefendBg  = { 60, 40, 100, 150 },
        intentBuffBg    = { 40, 60, 100, 150 },
        intentDebuffBg  = { 40, 60, 100, 150 },
        intentSpecialBg = { 60, 40, 100, 150 },
        intentUltimateBg = { 80, 60, 120, 150 },
        -- 战斗面板
        chargeEmpty     = { 30, 20, 50, 200 },
        infoPanelBg     = { 20, 12, 40, 220 },
        statusBg        = { 40, 40, 50, 160 },
        -- HP颜色
        shadowPlayer    = { 0, 0, 0, 100 },
        shadowEnemy     = { 0, 0, 0, 100 },
        enemyDamageBg   = { 255, 68, 68, 35 },
        nameBadgeBg     = { 0, 0, 0, 150 },
    },
}

--- 获取屏幕级颜色表（兼容渐进迁移）
--- 返回的表先复制全局通用色，再用屏幕覆盖值覆盖
---@param screenName string "shop"|"rest"|"event"|"battle"|"map"|"pause"|"codex"|"title"|"navigation"
---@return table 兼容现有 local COLORS 格式的表
function GT.screenColors(screenName)
    -- 基础通用色（每个 COLORS 表都有的字段）
    local base = {
        bg            = GT.bg,
        accent        = GT.accent,
        accentDim     = GT.accentDim,
        textPrimary   = GT.textPrimary,
        textSecondary = GT.textSecondary,
        textMuted     = GT.textMuted,
        textDim       = GT.textDim,
        textFaint     = GT.textFaint,
        gold          = GT.gold,
        healGreen     = GT.healGreen,
        danger        = GT.dangerRed,
        skillBlue     = GT.skillBlue,
        overlayBg     = GT.overlayBg,
        panelBg       = GT.panelBg,
        panelBorder   = GT.border,
        topBarBg      = { 15, 10, 30, 200 },
        separator     = GT.separator,
        -- 按钮
        btnBg         = GT.btnBg,
        btnText       = GT.btnText,
        btnBorder     = GT.btnBorder,
        -- HP
        hpPlayer      = GT.hpPlayer,
        hpEnemy       = GT.hpEnemy,
        hpBarBg       = GT.hpBarBg,
        -- 开发者
        devBtnBg      = GT.devBtnBg,
        devBtnBorder  = GT.devBtnBorder,
        devBtnText    = GT.devBtnText,
        devLabelColor = GT.devLabelColor,
        devPanelBg    = GT.devPanelBg,
    }

    -- 屏幕特有覆盖
    local overrides = SCREEN_OVERRIDES[screenName]
    if overrides then
        for k, v in pairs(overrides) do
            base[k] = v
        end
    end

    return base
end

--- 获取屏幕级 TC（Theme Config）表
--- 与 screenColors 类似，但返回 TC 命名空间下的色值
--- 用于 TitleScreen / ShopScreen / CodexScreen 等已经使用 TC.xxx 的文件
---@param screenName string
---@return table 兼容现有 local TC 格式的表
function GT.screenTC(screenName)
    -- TC 命名空间的全局公共色
    local base = {
        -- 按钮组
        btnPrimaryBg       = GT.btnPrimaryBg,
        btnPrimaryBorder   = GT.btnPrimaryBorder,
        btnPrimaryHover    = GT.btnPrimaryHover,
        btnPrimaryText     = GT.btnPrimaryText,
        btnSecondaryBg     = GT.btnSecondaryBg,
        btnSecondaryBorder = GT.btnSecondaryBorder,
        btnSecondaryHover  = GT.btnSecondaryHover,
        btnSecondaryText   = GT.btnSecondaryText,
        btnDangerBg        = GT.btnDangerBg,
        btnDangerBorder    = GT.btnDangerBorder,
        btnDangerHover     = GT.btnDangerHover,
        -- 按钮通用
        btnBg              = GT.btnBg,
        btnBorder          = GT.btnBorder,
        btnText            = GT.btnText,
        -- 面板
        panelBg            = GT.modalBg,
        overlayBg          = GT.overlayBg,
        topBarBg           = { 15, 10, 30, 200 },
        -- 消息
        msgBg              = GT.msgBg,
        msgBorder          = GT.msgBorder,
        -- GM
        gmBtnBg            = GT.gmBtnBg,
        gmBtnBorder        = GT.gmBtnBorder,
        gmBtnHover         = GT.gmBtnHover,
        gmBtnText          = GT.gmBtnText,
        -- 图鉴
        codexBorder        = GT.codexBorder,
        codexHover         = GT.codexHover,
        codexText          = GT.codexText,
        -- 离开按钮
        leaveBg            = GT.btnSecondaryBg,
        leaveBorder        = GT.btnSecondaryBorder,
    }

    -- 屏幕专有覆盖
    local overrides = SCREEN_OVERRIDES[screenName]
    if overrides then
        for k, v in pairs(overrides) do
            base[k] = v
        end
    end

    return base
end

-- ============================================================================
-- §5 NanoVG 专用色（0-255 整数，配合 nvgRGBA 使用）
-- 与 UI 属性色值完全相同，仅为语义别名
-- ============================================================================

GT.nvg = {
    -- 舞台背景渐变（StageBackgroundWidget / TitleBackgroundWidget）
    stageBgTop     = { 15, 10, 30 },      -- 渐变顶部
    stageBgBottom  = { 30, 20, 50 },      -- 渐变底部
    stageAccent    = { 120, 80, 200 },    -- 舞台紫光
    stageGlow      = { 180, 120, 255 },   -- 舞台高光
    stageStarDim   = { 220, 200, 255 },   -- 星星暗态
    stageStarBright = { 255, 240, 255 },  -- 星星亮态

    -- 节奏轨道（RhythmTrackV2 / V3）
    trackBg        = { 20, 12, 40 },      -- 轨道底色
    trackLine      = { 255, 255, 255 },   -- 节拍线
    notePerfect    = { 255, 220, 100 },   -- PERFECT 音符色
    noteGood       = { 68, 255, 68 },     -- GOOD 音符色
    noteMiss       = { 255, 80, 80 },     -- MISS 色
    noteOK         = { 100, 200, 255 },   -- OK 色

    -- DrawingMachine 内部色（参考，不强制）
    panelShadow    = { 0, 0, 0 },         -- 面板投影
    panelHighlight = { 255, 255, 255 },   -- 面板高光
}

-- ============================================================================
-- §6 RarityStyle 联动
-- 品阶颜色由 SkillData.TIER_COLOR / InstrumentData.TIER_COLOR 定义
-- GameTheme 不重复定义品阶色，统一通过 RarityStyle.getColor(tier) 获取
-- 此处仅记录品阶色的 alpha 规范，供 P6 清理时参考:
--   borderColor  alpha: 255（全不透明）
--   backgroundColor alpha: 30~40（淡底色）
--   boxShadow color alpha: 由 RarityStyle.getStyle() 的 glowLevel 决定
-- ============================================================================

return GT
