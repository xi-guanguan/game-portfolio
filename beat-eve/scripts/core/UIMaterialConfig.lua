-- ============================================================================
-- UIMaterialConfig — 全局 UI 材质配置中心
-- 所有 DMPanel 的材质参数集中管理，后续修改只需改本文件，无需改代码
--
-- 用法:
--   local UMC = require("core.UIMaterialConfig")
--   DMPanel { configKey = "map.topBar", ... }     -- DMPanel 自动查表
--   local cfg = UMC.get("map.topBar")             -- 手动查表
--   UMC.set("map.topBar", { dmAlpha = 180 })      -- 运行时覆盖（合并）
--   UMC.override("map.topBar", { preset = "蓝对话框" }) -- 运行时完整替换
--
-- 每个配置条目支持的字段:
--   preset       string    DrawingMachine 预设名称
--   userScheme   string    用户方案名称（与 preset 互斥，优先级高于 preset）
--   catalogKey   string    TEXTURE_CATALOG 键名（与 preset 互斥）
--   dmParams     table     自定义 DrawingMachine 参数表（与 preset/catalogKey 互斥）
--   tintColor    table     染色 {r,g,b,a}（仅 catalogKey 模式有效）
--   dmAlpha      number    整体透明度 0~255（默认 255）
--   cornerRadius number    圆角半径覆盖
--   dmOpts       table     额外参数传给 RenderCatalogPanel/RenderAuto
--
-- v1.0 — 2026-03-09  初版
-- v1.1 — 2026-03-09  增加版本号 + save/load 持久化 + userScheme 支持
-- ============================================================================

local cjson = cjson ---@diagnostic disable-line: undefined-global
local D = require("core.DrawingMachineData")

local UMC = {}

-- ============================================================================
-- 版本号：每次 set/override/reset 递增，DMPanel 用于检测变化
-- ============================================================================
local _version = 0

--- 获取当前版本号
---@return number
function UMC.version()
    return _version
end

-- ============================================================================
-- 中文标签映射：configKey → { label, desc }
-- 开发面板、MaterialEditOverlay 等处使用，方便定位 UI 元素
-- ============================================================================
---@type table<string, {label: string, desc: string}>
local LABELS = {
    -- 战斗 UI
    ["battle.skillPanel"]   = { label = "意图栏",         desc = "战斗中敌方意图标签(badge)的背景纹理" },
    ["battle.infoBar"]      = { label = "律动条区",       desc = "战斗底部音游律动区域的背景纹理" },
    -- 主菜单
    ["title.btnContinue"]   = { label = "继续按钮",       desc = "主菜单继续游戏按钮背景" },
    ["title.btnStart"]      = { label = "开始按钮",       desc = "主菜单新游戏按钮背景" },
    ["title.btnAbandon"]    = { label = "弃赛按钮",       desc = "主菜单弃赛按钮背景" },
    ["title.btnRules"]      = { label = "规则按钮",       desc = "主菜单规则说明按钮背景" },
    ["title.btnCodex"]      = { label = "乐录按钮",       desc = "主菜单乐录(图鉴)按钮背景" },
    ["title.btnCareer"]     = { label = "生涯按钮",       desc = "主菜单生涯记录按钮背景" },
    ["title.modalContent"]  = { label = "确认弹窗背景",   desc = "主菜单覆盖存档确认弹窗的背景面板" },
    -- 地图
    ["map.navPanel"]        = { label = "导航面板",       desc = "地图底部导航栏背景" },
    ["map.topBar"]          = { label = "顶部栏",         desc = "地图顶部金币/血量状态栏" },
    -- 商店
    ["shop.itemCard"]       = { label = "商品卡(技能)",   desc = "商店中技能商品卡片背景" },
    ["shop.itemCardInstrument"] = { label = "商品卡(乐器)", desc = "商店中乐器商品卡片背景" },
    ["shop.topBar"]         = { label = "顶部栏",         desc = "商店顶部金币/老板信息栏" },
    ["shop.tuneButton"]     = { label = "调音按钮",       desc = "商店调音按钮背景（十二律系统）" },
    ["shop.tuneModal"]      = { label = "调音弹窗背景",   desc = "调音弹窗的整体背景面板" },
    ["shop.tuneSkillCard"]  = { label = "调音技艺卡",     desc = "调音弹窗中的技艺卡片背景" },
    ["shop.skillCard.beginner"] = { label = "商店技艺卡-入门", desc = "商店中入门品阶技艺竖向卡牌" },
    ["shop.skillCard.advanced"] = { label = "商店技艺卡-进阶", desc = "商店中进阶品阶技艺竖向卡牌" },
    ["shop.skillCard.expert"]   = { label = "商店技艺卡-专精", desc = "商店中专精品阶技艺竖向卡牌" },
    -- 奖励
    ["reward.summaryCard"]  = { label = "结算卡",         desc = "战斗胜利后的结算摘要卡片" },
    ["reward.skillCard"]    = { label = "技能奖励卡",     desc = "奖励选择中的技能卡片（旧，统一背景）" },
    ["reward.skillCard.beginner"] = { label = "技能卡-入门", desc = "入门品阶技艺卡面背景" },
    ["reward.skillCard.advanced"] = { label = "技能卡-进阶", desc = "进阶品阶技艺卡面背景" },
    ["reward.skillCard.expert"]   = { label = "技能卡-专精", desc = "专精品阶技艺卡面背景" },
    ["reward.instrumentCard"] = { label = "乐器奖励卡",   desc = "奖励选择中的乐器卡片" },
    ["reward.selectionBg"]  = { label = "选择区背景",     desc = "奖励选择区域的底部背景纹理" },
    -- 事件
    ["event.bossInfo"]      = { label = "Boss信息框",     desc = "事件界面的Boss/NPC信息面板" },
    ["event.resultCard"]    = { label = "结果卡",         desc = "事件结果展示卡片" },
    ["event.optionButton"]  = { label = "选项按钮",       desc = "事件选择项按钮背景" },
    -- 休息
    ["rest.restButton"]     = { label = "休息按钮",       desc = "休息界面的休息操作按钮" },
    ["rest.practiceButton"] = { label = "练习按钮",       desc = "休息界面的练习操作按钮" },
    ["rest.resultCard"]     = { label = "结果卡",         desc = "录音房选择后的结果展示卡片" },
    -- 图鉴
    ["codex.background"]    = { label = "图鉴背景",       desc = "图鉴界面全屏九宫格泛黄乐谱纸背景" },
    ["codex.topBar"]        = { label = "顶部栏",         desc = "图鉴界面顶部标题栏" },
    -- 教学
    ["tutorial.dialogueBox"] = { label = "对话框",        desc = "教学事件中的对话气泡背景" },
    ["tutorial.choiceButton"] = { label = "选择按钮",     desc = "教学事件中的选项按钮" },
    -- 练习模式
    ["practice.offsetPanel"]  = { label = "偏移面板",     desc = "练习模式中的节拍偏移调节面板" },
    ["practice.arrowButton"]  = { label = "偏移箭头",     desc = "偏移面板两侧的±10ms箭头按钮" },
    -- 导航
    ["nav.header"]          = { label = "导航头部",       desc = "导航覆盖层的标题区域" },
    ["nav.legend"]          = { label = "图例面板",       desc = "导航覆盖层的图标说明区" },
    -- 暂停
    ["pause.settingsPanel"] = { label = "设置面板",       desc = "暂停菜单中的设置区域" },
    ["pause.keybindPanel"]  = { label = "按键面板",       desc = "暂停菜单中的按键绑定区域" },
    ["pause.modalContent"]  = { label = "模态背景",       desc = "暂停菜单的整体内容背景面板" },
    -- 生涯
    ["career.statsPanel"]   = { label = "数据面板",       desc = "生涯弹窗中的统计数据区" },
    ["career.historyPanel"] = { label = "历史面板",       desc = "生涯弹窗中的历史记录区" },
    -- 百科
    ["encyclopedia.modalContent"]  = { label = "乐录模态背景", desc = "乐录弹窗的整体背景面板（泛黄乐谱纸）" },
    ["encyclopedia.skillCard"]     = { label = "乐录技艺卡", desc = "乐录弹窗中技艺小卡片的纹理背景" },
    -- 关键词浮窗
    ["keyword.tooltip"]     = { label = "关键词浮窗",     desc = "关键词释义悬浮提示面板" },
}

-- ============================================================================
-- Helper 工厂函数：消除近重复 CONFIG 条目
-- ============================================================================

--- 休息界面按钮样式（restButton 与 practiceButton 仅色相不同）
local function restBtnStyle(presetName, hue)
    return {
        preset = presetName,
        cornerRadius = 12,
        dmAlpha = 255,
        dmOpts = {
            botGlowAlpha = 80, botGlowEnable = true, botGlowRatio = 15,
            brightness = 72, centerDimAlpha = 46, centerDimEnable = true,
            centerDimSpread = 55, gradBotOffset = 21, gradTopOffset = 4,
            hue = hue, innerGlowAlpha = 200, innerGlowBright = 18,
            innerGlowEnable = true, innerGlowSpread = 24,
            innerStrokeBright = -79, innerStrokeEnable = true, innerStrokeWidth = 3,
            outerStrokeBright = 65, outerStrokeWidth = 3.5,
            saturation = 90, shadowEnable = false, shadowOffsetY = 5,
            textureAlpha = 70, textureScale = 3.75, textureTint = 2, textureType = 6,
            toneVarEnable = false, toneVarStrength = 40,
            topHighAlpha = 102, topHighEnable = true, topHighRatio = 30,
            tpBorderTexAlpha = 255, tpBorderTexEnable = false, tpBorderTexOffset = -6,
            tpBorderTexScale = 195, tpBorderTexTintBright = 72, tpBorderTexTintEnable = true,
            tpBorderTexTintHue = hue, tpBorderTexTintSat = 90, tpBorderTexType = 1,
            width = 265,
        },
    }
end

--- 主菜单次级按钮样式（btnCareer 与 btnCodex 仅配色不同）
local function titleMenuBtnStyle(hue, brightness, saturation, tintHue, tintSat, tintBright)
    return {
        preset = "毛毯-紫",
        cornerRadius = 12,
        dmAlpha = 214,
        dmOpts = {
            botGlowAlpha = 47, botGlowEnable = true, botGlowRatio = 14,
            brightness = brightness, centerDimAlpha = 200, centerDimEnable = true,
            centerDimSpread = 85, gradAlpha = 255, gradBotOffset = 15, gradTopOffset = 27,
            hue = hue, innerGlowAlpha = 72, innerGlowBright = 5, innerGlowEnable = true,
            innerGlowSpread = 15, innerStrokeBright = 11, innerStrokeEnable = true,
            innerStrokeWidth = 2.5, outerStrokeBright = -17, outerStrokeWidth = 2,
            pipeline = true, saturation = saturation, shadowAlpha = 108, shadowOffsetY = 6,
            shadowSpread = 13, textureAlpha = 80, textureScale = 1.75, textureTint = 0,
            textureType = 4, toneVarStrength = 5, topHighAlpha = 64, topHighEnable = true,
            topHighRatio = 19,
            tpBorderTexEnable = true, tpBorderTexOffset = -17, tpBorderTexScale = 190,
            tpBorderTexTintBright = tintBright, tpBorderTexTintEnable = true,
            tpBorderTexTintHue = tintHue, tpBorderTexTintSat = tintSat, tpBorderTexType = 6,
            tpBorderWidth = 3, tpOverlayEnable = false, tpOverlayHue = 215,
            tpRenderMode = 3, tpSliceLeft = 37, tpTexType = 3,
        },
    }
end

--- 主菜单主按钮共享 dmOpts（btnContinue 与 btnStart 仅 catalogKey 不同）
local TITLE_PRIMARY_DMOPTS = {
    shadowEnable = true, shadowOffsetY = 3, shadowSpread = 6, shadowAlpha = 60,
    overlayEnable = false,
    borderEnable = false,
    tpBorderTexEnable = false,
}

-- ============================================================================
-- 配置表：按 "屏幕.元素" 命名，覆盖全部 UI
-- ============================================================================
---@type table<string, table>
local CONFIG = {

    -- ========================================================================
    -- 战斗 UI (BattleUIBuilder / BattleScreenV2)
    -- ========================================================================
    ["battle.infoBar"] = {
        preset = "TP-紫叠色九宫格",
        cornerRadius = 21,
        dmAlpha = 255,
        dmOpts = {
            cornerRadius = 29,
            tpBorderTexAlpha = 255, tpBorderTexEnable = true, tpBorderTexOffset = -8,
            tpBorderTexScale = 145, tpBorderTexTintBright = 93, tpBorderTexTintEnable = true,
            tpBorderTexTintHue = 290, tpBorderTexTintSat = 98, tpBorderTexType = 7,
            tpBorderWidth = 3.5, tpOverlayAlpha = 87, tpOverlayBright = 65,
            tpOverlayHue = 266, tpOverlaySat = 80, tpRenderMode = 2,
            tpSliceLeft = 29, tpTexAlpha = 97, tpTexType = 5,
        },
    },
    ["battle.skillPanel"] = {
        preset = "卡面框-品质紫",
        cornerRadius = 28,
        dmAlpha = 226,
        dmOpts = {
            botGlowAlpha = 0, botGlowRatio = 10, brightness = 45,
            centerDimAlpha = 83, centerDimEnable = true, centerDimSpread = 63,
            cornerRadius = 12, gradBotOffset = 14, gradTopOffset = 1, hue = 360,
            innerGlowAlpha = 179, innerGlowBright = 63, innerGlowEnable = false,
            innerGlowSpread = 14, innerStrokeEnable = true, innerStrokeWidth = 2.5,
            outerStrokeWidth = 2.5, saturation = 68, shadowEnable = false,
            toneVarStrength = 27, topHighRatio = 7,
            tpBorderTexEnable = true, tpBorderTexOffset = -3,
            tpBorderTexTintBright = 90, tpBorderTexTintEnable = true,
            tpBorderTexTintHue = 360, tpBorderTexTintSat = 91, tpBorderTexType = 1,
        },
    },

    -- ========================================================================
    -- 主菜单 (TitleScreen)
    -- ========================================================================
    ["title.btnAbandon"] = {
        catalogKey = "btn_abandon",
        cornerRadius = 10,
        dmAlpha = 102,
        dmOpts = {
            shadowEnable = false,
            overlayEnable = false,
            borderEnable = false,
            tpBorderTexEnable = false,
        },
    },
    --            titleMenuBtnStyle(hue, brightness, saturation, tintHue, tintSat, tintBright)
    ["title.btnCareer"] = titleMenuBtnStyle(278, 53, 89, 280, 55, 84),
    ["title.btnCodex"]  = titleMenuBtnStyle( 52, 69, 96,  49, 53, 78),
    ["title.btnContinue"] = {
        catalogKey = "btn_continue",
        cornerRadius = 10,
        dmAlpha = 255,
        dmOpts = TITLE_PRIMARY_DMOPTS,
    },
    ["title.btnRules"] = {
        preset = "TP-干净边框-蓝",
        cornerRadius = 12,
        dmAlpha = 255,
        dmOpts = {
            hue = 350, innerStrokeBright = 48, innerStrokeEnable = true,
            innerStrokeWidth = 4.5, shadowAlpha = 68, shadowEnable = true,
            shadowOffsetY = 4, shadowSpread = 17, toneVarEnable = true,
            toneVarStrength = 32,
            tpBorderAlpha = 132, tpBorderBright = 54, tpBorderEnable = true,
            tpBorderTexAlpha = 221, tpBorderTexEnable = true, tpBorderTexOffset = -5,
            tpBorderTexScale = 105, tpBorderTexTintBright = 94, tpBorderTexTintEnable = true,
            tpBorderTexTintHue = 217, tpBorderTexTintSat = 35, tpBorderTexType = 9,
            tpBorderWidth = 3, tpOverlayAlpha = 152, tpOverlayBright = 64,
            tpOverlayEnable = true, tpOverlayHue = 202, tpOverlaySat = 80,
            tpRenderMode = 3, tpTexType = 6,
        },
    },
    ["title.btnStart"] = {
        catalogKey = "btn_start",
        cornerRadius = 10,
        dmAlpha = 255,
        dmOpts = TITLE_PRIMARY_DMOPTS,
    },
    ["title.modalContent"] = {
        -- dmParams 由 TitleScreen 通过 D.styled() 注入（见 overrideQuiet 调用）
        cornerRadius = 12,
        dmAlpha = 230,
    },

    -- ========================================================================
    -- 地图界面 (MapScreen)
    -- ========================================================================
    ["map.navPanel"] = {
        preset = "TP-简约面板-棕",
        cornerRadius = 30,
        dmAlpha = 236,
        dmOpts = {
            hue = 281,
            tpBorderAlpha = 255, tpBorderBright = 41, tpBorderEnable = false,
            tpBorderTexAlpha = 255, tpBorderTexEnable = true, tpBorderTexOffset = -9,
            tpBorderTexScale = 240, tpBorderTexTintBright = 87, tpBorderTexTintEnable = true,
            tpBorderTexTintHue = 39, tpBorderTexTintSat = 100, tpBorderTexType = 5,
            tpBorderWidth = 0.5, tpRenderMode = 2,
            tpSliceBottom = 37, tpSliceLeft = 31, tpSliceTop = 39,
            tpTexAlpha = 255, tpTexType = 7,
        },
    },
    ["map.topBar"] = {
        preset = "TP-简约面板-棕",
        cornerRadius = 0,
        dmAlpha = 255,
        dmOpts = {
            tpBorderTexAlpha = 143, tpBorderTexEnable = true, tpBorderTexOffset = -8,
            tpBorderTexTintBright = 50, tpBorderTexTintEnable = true,
            tpBorderTexTintHue = 360, tpBorderTexTintSat = 46, tpBorderTexType = 2,
        },
    },

    -- ========================================================================
    -- 商店界面 (ShopScreen)
    -- ========================================================================
    ["shop.itemCard"] = {
        preset = "TextBox暗",
        cornerRadius = 8,
        dmAlpha = 203,
        dmOpts = {
            centerDimAlpha = 168, centerDimSpread = 19,
            innerGlowBright = 18, innerGlowSpread = 16,
            outerStrokeEnable = false, outerStrokeWidth = 0.5,
            topHighAlpha = 81, topHighEnable = true, topHighRatio = 30,
        },
    },
    ["shop.itemCardInstrument"] = {
        preset = "TextBox亮",
        cornerRadius = 8,
        dmAlpha = 205,
        dmOpts = {
            botGlowAlpha = 79, botGlowEnable = true, botGlowRatio = 10,
            centerDimAlpha = 78, innerStrokeEnable = true,
            tpBorderTexEnable = true, tpBorderTexOffset = -3, tpBorderTexScale = 135,
            tpBorderTexTintBright = 100, tpBorderTexTintEnable = true,
            tpBorderTexTintHue = 360, tpBorderTexTintSat = 1, tpBorderTexType = 1,
        },
    },
    ["shop.topBar"] = {
        preset = "哥特-暗金",
        cornerRadius = 0,
        dmAlpha = 140,
        dmOpts = {
            brightness = 48, centerDimSpread = 83, gradAlpha = 204, gradTopOffset = 39,
            outerStrokeEnable = true, outerStrokeWidth = 5.5,
            saturation = 82,
            tpBorderTexEnable = true, tpBorderTexOffset = -7, tpBorderTexScale = 115,
            tpBorderTexTintBright = 86, tpBorderTexTintEnable = true,
            tpBorderTexTintHue = 50, tpBorderTexTintSat = 100, tpBorderTexType = 9,
        },
    },
    ["shop.tuneButton"] = {
        dmParams = D.styled("button_confirm", "neon", {
            hue = 278, saturation = 85, brightness = 60,
        }),
        cornerRadius = 12,
        dmAlpha = 230,
    },
    ["shop.tuneModal"] = {
        dmParams = D.styled("panel_gothic", "mystical", {
            hue = 270, saturation = 60, brightness = 30,
        }),
        cornerRadius = 16,
        dmAlpha = 240,
    },
    ["shop.tuneSkillCard"] = {
        dmParams = D.styled("panel_gothic", "neon", {
            hue = 288, saturation = 50, brightness = 35,
        }),
        cornerRadius = 10,
        dmAlpha = 210,
    },
    ["shop.skillCard.beginner"] = {
        catalogKey = "skill_card_beginner",
        cornerRadius = 12,
        dmAlpha = 245,
    },
    ["shop.skillCard.advanced"] = {
        catalogKey = "skill_card_advanced",
        cornerRadius = 12,
        dmAlpha = 245,
    },
    ["shop.skillCard.expert"] = {
        catalogKey = "skill_card_expert",
        cornerRadius = 12,
        dmAlpha = 245,
    },

    -- ========================================================================
    -- 奖励界面 (RewardScreen)
    -- ========================================================================
    ["reward.instrumentCard"] = {
        preset = "哥特-暗金",
        cornerRadius = 12,
        dmAlpha = 255,
        dmOpts = {
            botGlowAlpha = 38, botGlowEnable = true, botGlowRatio = 8,
            brightness = 27, centerDimAlpha = 52, centerDimSpread = 63,
            hue = 288, innerGlowAlpha = 112, innerGlowBright = -11, innerGlowSpread = 14,
            innerStrokeBright = 72, innerStrokeEnable = true, innerStrokeWidth = 7.5,
            outerStrokeBright = -17, outerStrokeEnable = true, outerStrokeWidth = 2,
            saturation = 44, toneVarStrength = 22, topHighRatio = 7,
            tpBorderTexEnable = true, tpBorderTexOffset = -6, tpBorderTexScale = 190,
            tpBorderTexType = 7,
        },
    },
    ["reward.selectionBg"] = {
        catalogKey = "selection_bg",
        cornerRadius = 0,
        dmAlpha = 210,
        dmOpts = { brightness = 25 },
    },
    ["reward.skillCard"] = {
        dmParams = D.styled("panel_gothic"),
        cornerRadius = 22,
        dmAlpha = 203,
    },
    ["reward.skillCard.beginner"] = {
        catalogKey = "skill_card_beginner",
        cornerRadius = 14,
        dmAlpha = 255,
    },
    ["reward.skillCard.advanced"] = {
        catalogKey = "skill_card_advanced",
        cornerRadius = 14,
        dmAlpha = 255,
    },
    ["reward.skillCard.expert"] = {
        catalogKey = "skill_card_expert",
        cornerRadius = 14,
        dmAlpha = 255,
    },
    ["reward.summaryCard"] = {
        preset = "卡面框-品质紫",
        cornerRadius = 14,
        dmAlpha = 255,
        dmOpts = { botGlowAlpha = 14 },
    },

    -- ========================================================================
    -- 事件界面 (EventScreen)
    -- ========================================================================
    ["event.bossInfo"] = {
        dmParams = D.styled("panel_gothic"),
        cornerRadius = 10,
        dmAlpha = 190,
    },
    ["event.resultCard"] = {
        dmParams = D.styled("dialog"),
        cornerRadius = 12,
        dmAlpha = 180,
    },
    ["event.optionButton"] = {
        dmParams = D.styled("dialog_info"),
        cornerRadius = 10,
        dmAlpha = 180,
    },

    -- ========================================================================
    -- 休息界面 (RestScreen)
    -- ========================================================================
    ["rest.practiceButton"] = restBtnStyle("毛毯-紫", 278),
    ["rest.restButton"]    = restBtnStyle("毛毯-蓝", 205),
    ["rest.resultCard"] = {
        preset = "毛毯-蓝",
        cornerRadius = 17,
        dmAlpha = 230,
        dmOpts = {
            botGlowAlpha = 48, botGlowEnable = true, botGlowRatio = 19,
            brightness = 41, centerDimAlpha = 158, centerDimEnable = true,
            centerDimSpread = 88, gradAlpha = 204.63566582246,
            gradBotOffset = 28, gradTopOffset = 29,
            hue = 360, innerGlowAlpha = 92, innerGlowBright = 40,
            innerGlowEnable = true, innerGlowSpread = 18,
            outerStrokeBright = 80, outerStrokeWidth = 4.5,
            saturation = 67, shadowAlpha = 200, shadowOffsetY = 11, shadowSpread = 21,
            toneVarStrength = 47, topHighAlpha = 92, topHighRatio = 20,
            tpBorderTexEnable = true, tpBorderTexOffset = -9, tpBorderTexScale = 120,
            tpBorderTexTintBright = 94, tpBorderTexTintEnable = true,
            tpBorderTexTintHue = 339, tpBorderTexTintSat = 82, tpBorderTexType = 10,
        },
    },

    -- ========================================================================
    -- 图鉴界面 (CodexScreen)
    -- ========================================================================
    ["codex.background"] = {
        catalogKey = "encyclopedia_bg",
        cornerRadius = 0,
        dmAlpha = 255,
    },
    ["codex.topBar"] = {
        catalogKey = "encyclopedia_bg",
        cornerRadius = 0,
        dmAlpha = 180,
    },

    -- ========================================================================
    -- 教学事件 (TutorialEventScreen)
    -- ========================================================================
    ["tutorial.dialogueBox"] = {
        dmParams = D.styled("dialog"),
        cornerRadius = 12,
        dmAlpha = 210,
    },
    ["tutorial.choiceButton"] = {
        dmParams = D.styled("dialog_info"),
        cornerRadius = 10,
        dmAlpha = 180,
    },

    -- ========================================================================
    -- 练习模式 (PracticeMode) — 偏移调节面板
    -- ========================================================================
    ["practice.offsetPanel"] = {
        dmParams = D.styled("panel", nil, {
            hue = 30,
            saturation = 40,
            brightness = 18,
            gradAlpha = 220,
            shadowEnable = true,
            shadowAlpha = 80,
            shadowOffsetY = 4,
            shadowSpread = 8,
            topHighEnable = true,
            topHighAlpha = 35,
            topHighRatio = 12,
            innerStrokeEnable = true,
            innerStrokeWidth = 1.5,
            innerStrokeBright = -15,
        }),
        cornerRadius = 12,
        dmAlpha = 220,
    },
    ["practice.arrowButton"] = {
        dmParams = D.styled("button", nil, {
            hue = 270,
            saturation = 60,
            brightness = 65,
            gradAlpha = 245,
            shadowEnable = true,
            shadowAlpha = 80,
            shadowOffsetY = 3,
            shadowSpread = 6,
            innerStrokeEnable = true,
            innerStrokeWidth = 1.5,
            innerStrokeBright = 15,
            topHighEnable = true,
            topHighAlpha = 90,
            topHighRatio = 20,
        }),
        cornerRadius = 10,
        dmAlpha = 255,
    },

    -- ========================================================================
    -- 导航覆盖层 (NavigationOverlay)
    -- ========================================================================
    ["nav.header"] = {
        dmParams = D.styled("textbox"),
        cornerRadius = 0,
        dmAlpha = 210,
    },
    ["nav.legend"] = {
        dmParams = D.styled("textbox"),
        cornerRadius = 0,
        dmAlpha = 200,
    },

    -- ========================================================================
    -- 暂停菜单 (PauseMenu)
    -- ========================================================================
    ["pause.settingsPanel"] = {
        dmParams = D.styled("panel_gothic"),
        cornerRadius = 12,
        dmAlpha = 200,
    },
    ["pause.keybindPanel"] = {
        dmParams = D.styled("panel_gothic"),
        cornerRadius = 12,
        dmAlpha = 200,
    },
    ["pause.modalContent"] = {
        catalogKey = "settings_bg",
        cornerRadius = 12,
        dmAlpha = 210,
    },

    -- ========================================================================
    -- 生涯弹窗 (CareerModal)
    -- ========================================================================
    ["career.statsPanel"] = {
        dmParams = D.styled("dialog_info"),
        cornerRadius = 10,
        dmAlpha = 200,
    },
    ["career.historyPanel"] = {
        dmParams = D.styled("dialog"),
        cornerRadius = 10,
        dmAlpha = 190,
    },

    -- ========================================================================
    -- 百科弹窗 (EncyclopediaModal)
    -- ========================================================================
    ["encyclopedia.modalContent"] = {
        catalogKey = "encyclopedia_bg",
        cornerRadius = 12,
        dmAlpha = 240,
    },
    ["encyclopedia.skillCard"] = {
        catalogKey = "encyclopedia_bg",
        cornerRadius = 10,
        dmAlpha = 200,
    },
    ["keyword.tooltip"] = {
        dmParams = D.styled("panel_gothic", "glass", {
            hue = 278, saturation = 55, brightness = 25,
        }),
        cornerRadius = 10,
        dmAlpha = 235,
    },
}

-- ============================================================================
-- 运行时覆盖层（优先级高于 CONFIG）
-- ============================================================================
---@type table<string, table>
local OVERRIDES = {}

-- ============================================================================
-- 持久化 — 四层保护
--   L1: clientScore 主云端（umc_cloud_v1）    — 跨设备、刷新不丢
--   L2: clientScore 冗余云端（umc_cloud_bak） — 主 key 损坏时兜底
--   L3: F12 控制台日志导出                     — 最终人工兜底
--   L4: 本地文件（原生平台）                   — Web 不可用，优雅降级
--
-- save() 流程: L4(同步) → L1(异步,等确认) + L2(异步,fire-and-forget) + L3(同步)
-- load() 流程: L4 → L1 → L2（逐层回退）
-- ============================================================================
local SAVE_FILENAME    = "umc_overrides_v1.json"
local CLOUD_KEY_PRIMARY = "umc_cloud_v1"    -- L1 主云端
local CLOUD_KEY_BACKUP  = "umc_cloud_bak"   -- L2 冗余云端

--- 序列化 OVERRIDES 为 payload（共用逻辑）
local function makePayload()
    local hasData = false
    for _ in pairs(OVERRIDES) do hasData = true; break end
    return hasData and OVERRIDES or {}, hasData
end

---@return string|nil
local function getSavePath()
    if not fileSystem then return nil end
    return SAVE_FILENAME
end

-- ── L4: 本地文件（同步） ──────────────────────────────────────
local function localFileSave()
    local path = getSavePath()
    if not path then return false end
    local payload, hasData = makePayload()
    if not hasData then
        if fileSystem:FileExists(path) then
            pcall(function() fileSystem:Delete(path) end)
        end
        return true
    end
    local ok, err = pcall(function()
        local jsonStr = cjson.encode(payload)
        local file = File.new(path, FILE_WRITE)
        if not file or not file:IsOpen() then error("cannot open file (WASM sandbox)") end
        file:WriteString(jsonStr)
        file:Close()
    end)
    if ok then
        print("[UMC-L4] 本地文件已保存")
    else
        print("[UMC-L4] 本地文件保存失败: " .. tostring(err))
    end
    return ok
end

-- ── L3: F12 日志导出（同步） ──────────────────────────────────
local function f12LogExport()
    local _, hasData = makePayload()
    if not hasData then return end
    local ok, jsonStr = pcall(cjson.encode, OVERRIDES)
    if ok then
        print("[UMC_BACKUP_START]")
        print(jsonStr)
        print("[UMC_BACKUP_END]")
    end
end

-- ── L2: 冗余云端（fire-and-forget） ──────────────────────────
local function cloudBackupRedundant()
    if not clientScore then return end
    local payload = makePayload()
    clientScore:Set(CLOUD_KEY_BACKUP, payload, {
        ok = function()
            print("[UMC-L2] 冗余云端备份成功")
        end,
        error = function(_, reason)
            print("[UMC-L2] 冗余云端备份失败: " .. tostring(reason))
        end,
    })
end

-- ── L1: 主云端（等确认，回调通知调用方） ─────────────────────
---@param callbacks? { ok?: function, error?: fun(reason: string) }
local function cloudBackupPrimary(callbacks)
    if not clientScore then
        if callbacks and callbacks.error then
            callbacks.error("clientScore 不可用")
        end
        return
    end
    local payload = makePayload()
    clientScore:Set(CLOUD_KEY_PRIMARY, payload, {
        ok = function()
            print("[UMC-L1] 主云端保存成功")
            if callbacks and callbacks.ok then callbacks.ok() end
        end,
        error = function(_, reason)
            local msg = tostring(reason)
            print("[UMC-L1] 主云端保存失败: " .. msg)
            if callbacks and callbacks.error then callbacks.error(msg) end
        end,
    })
end

-- ============================================================================
-- save / load 公共接口
-- ============================================================================

--- 保存覆盖层（四层保护）
--- @param callbacks? { ok?: function, error?: fun(reason: string) }
---   传入时：L1 主云端确认后回调（"已保存"/"保存失败"由调用方决定）
---   不传时：fire-and-forget（内部 API 调用，如 set/override/reset）
function UMC.save(callbacks)
    -- L4: 本地文件（同步，Web 上跳过）
    localFileSave()
    -- L3: F12 日志（同步）
    f12LogExport()
    -- L2: 冗余云端（fire-and-forget）
    cloudBackupRedundant()
    -- L1: 主云端（等确认，回调结果）
    cloudBackupPrimary(callbacks)
end

--- 从持久化加载覆盖层
--- 优先级: L4 本地文件 → L1 主云端 → L2 冗余云端
function UMC.load()
    local path = getSavePath()
    local localLoaded = false
    -- L4: 尝试本地文件
    if path and fileSystem:FileExists(path) then
        local ok, result = pcall(function()
            local file = File.new(path, FILE_READ)
            if not file or not file:IsOpen() then return nil end
            local jsonStr = file:ReadString()
            file:Close()
            if not jsonStr or jsonStr == "" then return nil end
            return cjson.decode(jsonStr)
        end)
        if ok and type(result) == "table" then
            OVERRIDES = result
            _version = _version + 1
            localLoaded = true
            print("[UMC-L4] 从本地文件加载，键数: " .. #UMC.keys())
        end
    end
    -- L4 失败 → 云端恢复（L1 → L2）
    if not localLoaded then
        UMC._restoreFromCloud()
    end
    return true
end

--- 从云端恢复覆盖层（L1 主 key → L2 冗余 key 逐层回退）
function UMC._restoreFromCloud()
    if not clientScore then return end

    --- 尝试从指定 key 恢复
    ---@param key string
    ---@param label string
    ---@param fallback? function  恢复失败时的回退函数
    local function tryRestore(key, label, fallback)
        clientScore:Get(key, {
            ok = function(values)
                local data = values[key]
                if data and type(data) == "table" then
                    local count = 0
                    for _ in pairs(data) do count = count + 1 end
                    if count > 0 then
                        OVERRIDES = data
                        _version = _version + 1
                        print("[UMC-" .. label .. "] 从云端恢复，键数: " .. count)
                        -- 恢复后写回本地文件（如果可用）
                        local path = getSavePath()
                        if path then
                            pcall(function()
                                local jsonStr = cjson.encode(data)
                                local file = File.new(path, FILE_WRITE)
                                if file and file:IsOpen() then
                                    file:WriteString(jsonStr)
                                    file:Close()
                                end
                            end)
                        end
                        return
                    end
                end
                -- 此 key 无数据，尝试回退
                print("[UMC-" .. label .. "] 云端无数据")
                if fallback then fallback() end
            end,
            error = function(_, reason)
                print("[UMC-" .. label .. "] 云端恢复失败: " .. tostring(reason))
                if fallback then fallback() end
            end,
        })
    end

    -- L1 → L2 链式回退
    tryRestore(CLOUD_KEY_PRIMARY, "L1", function()
        tryRestore(CLOUD_KEY_BACKUP, "L2", nil)
    end)
end

-- ============================================================================
-- API
-- ============================================================================

--- 获取指定 UI 元素的材质配置（合并运行时覆盖）
---@param key string 配置键名，如 "map.topBar"
---@return table|nil 材质配置表，未找到返回 nil
function UMC.get(key)
    local base = CONFIG[key]
    local over = OVERRIDES[key]
    if not base and not over then
        return nil
    end
    if not over then
        -- 返回副本，避免外部修改 CONFIG
        local copy = {}
        for k, v in pairs(base) do copy[k] = v end
        return copy
    end
    if not base then
        local copy = {}
        for k, v in pairs(over) do copy[k] = v end
        return copy
    end
    -- 合并：over 覆盖 base
    local merged = {}
    for k, v in pairs(base) do merged[k] = v end
    for k, v in pairs(over) do merged[k] = v end
    return merged
end

--- 获取基础配置（不含覆盖）
---@param key string
---@return table|nil
function UMC.getBase(key)
    local base = CONFIG[key]
    if not base then return nil end
    local copy = {}
    for k, v in pairs(base) do copy[k] = v end
    return copy
end

--- 获取覆盖层数据（不含基础）
---@param key string
---@return table|nil
function UMC.getOverride(key)
    return OVERRIDES[key]
end

--- 运行时合并覆盖（不保存磁盘，仅更新内存+版本号）
--- 适用于高频操作（如滑块拖拽），避免每帧 I/O 阻塞
---@param key string
---@param partial table 部分字段覆盖
function UMC.setQuiet(key, partial)
    if not OVERRIDES[key] then
        OVERRIDES[key] = {}
    end
    for k, v in pairs(partial) do
        OVERRIDES[key][k] = v
    end
    _version = _version + 1
end

--- 运行时完整替换（不保存磁盘，仅更新内存+版本号）
---@param key string
---@param full table 完整配置
function UMC.overrideQuiet(key, full)
    OVERRIDES[key] = full
    _version = _version + 1
end

--- 运行时合并覆盖（保留原有字段，只覆盖传入的字段）+ 自动保存
---@param key string
---@param partial table 部分字段覆盖
function UMC.set(key, partial)
    if not OVERRIDES[key] then
        OVERRIDES[key] = {}
    end
    for k, v in pairs(partial) do
        OVERRIDES[key][k] = v
    end
    _version = _version + 1
    UMC.save()
end

--- 运行时完整替换（丢弃原配置）+ 自动保存
---@param key string
---@param full table 完整配置
function UMC.override(key, full)
    OVERRIDES[key] = full
    _version = _version + 1
    UMC.save()
end

--- 清除指定键的运行时覆盖（恢复为默认配置）+ 自动保存
---@param key string
function UMC.reset(key)
    OVERRIDES[key] = nil
    _version = _version + 1
    UMC.save()
end

--- 清除所有运行时覆盖 + 自动保存
function UMC.resetAll()
    OVERRIDES = {}
    _version = _version + 1
    UMC.save()
end

--- 列出所有配置键名
---@return string[]
function UMC.keys()
    local result = {}
    for k in pairs(CONFIG) do
        result[#result + 1] = k
    end
    table.sort(result)
    return result
end

--- 批量更新多个配置（用于主题切换等场景）+ 自动保存
---@param updates table<string, table> 键名→部分字段 映射
function UMC.batchSet(updates)
    for key, partial in pairs(updates) do
        if not OVERRIDES[key] then
            OVERRIDES[key] = {}
        end
        for k, v in pairs(partial) do
            OVERRIDES[key][k] = v
        end
    end
    _version = _version + 1
    UMC.save()
end

--- 检查某个键是否有运行时覆盖
---@param key string
---@return boolean
function UMC.hasOverride(key)
    return OVERRIDES[key] ~= nil
end

--- 获取中文标签信息
---@param key string
---@return string label 中文标签（如 "技能面板"）
---@return string desc 描述（如 "底部技能按钮区域的背景面板"）
function UMC.getLabel(key)
    local info = LABELS[key]
    if info then
        return info.label, info.desc
    end
    -- 回退：从 key 中提取简短名
    local dot = key:find("%.")
    local short = dot and key:sub(dot + 1) or key
    return short, ""
end

--- 获取完整标签映射表（只读）
---@return table<string, {label: string, desc: string}>
function UMC.getLabels()
    return LABELS
end

-- ============================================================================
-- D.styled 便捷集成 API
-- ============================================================================

--- 快捷创建 CONFIG 条目：语义化类型 + 可选覆盖
--- 等价于 { dmParams = D.styled(semanticType, technique, overrides), cornerRadius = cr, dmAlpha = alpha }
--- 外部模块可用此方法动态注册新条目，无需直接操作 DrawingMachineData
---
--- 用法:
---   UMC.fromStyled("myScreen.panel", "dialog_info", { cornerRadius = 14, dmAlpha = 200 })
---   UMC.fromStyled("myScreen.btn", "button_primary", { cornerRadius = 8 }, "glass")
---
---@param configKey string   UMC 配置键名
---@param semanticType string D.styled 语义类型（如 "dialog", "panel_gothic"）
---@param opts? table        { cornerRadius?, dmAlpha?, ... } 额外 CONFIG 字段
---@param technique? string  可选 TECHNIQUE 名（如 "glass", "focused"）
---@param overrides? table   传给 D.styled 的参数覆盖
function UMC.fromStyled(configKey, semanticType, opts, technique, overrides)
    opts = opts or {}
    local entry = {
        dmParams     = D.styled(semanticType, technique, overrides),
        cornerRadius = opts.cornerRadius or 12,
        dmAlpha      = opts.dmAlpha or 255,
    }
    CONFIG[configKey] = entry
    _version = _version + 1
end

-- ============================================================================
-- 启动时自动加载
-- ============================================================================
UMC.load()

return UMC
