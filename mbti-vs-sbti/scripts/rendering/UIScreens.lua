-- ============================================================================
-- rendering/UIScreens.lua
-- UI 屏幕构建函数（从 main.lua 提取）
-- ============================================================================

local UI       = require("urhox-libs/UI")
local RC       = require("rendering.RenderConfig")
local SFX      = require("rendering.SFXManager")
local BGM      = require("rendering.BGMManager")
local MA       = require("rendering.MechanismAdapter")
local Settings = require("systems.settings")
local OMS      = require("rendering.OverlayMilestones")
local SCard    = require("rendering.ShareCard")

local SM = MA.SM

local UIScreens = {}

--- Shared mutable game state (passed from main.lua via init)
---@type { paused: boolean, uiRoot: any, isLoadingGame: boolean, endlessMode: boolean }
local G = nil

function UIScreens.init(gameState)
    G = gameState
end

-- ── 音量设置辅助函数 ──
local function applyVolumeSettings()
    BGM.setMasterGain(Settings.get("bgmVolume") / 100)
    SFX.setMasterGain(Settings.get("sfxVolume") / 100)
end
UIScreens.applyVolumeSettings = applyVolumeSettings

-- ── 创建音量设置面板（暂停菜单 / 标题设置 共用）──
---@param opts? { onResume?: function, onQuit?: function, showResume?: boolean, showQuit?: boolean }
local function CreateSettingsContent(opts)
    opts = opts or {}
    local children = {}

    -- BGM 音量
    table.insert(children, UI.Panel {
        width = "100%", flexDirection = "row", alignItems = "center", gap = 8,
        children = {
            UI.Label { text = "音乐", fontSize = 13, fontColor = { 200, 190, 175, 220 }, width = 36 },
            UI.Slider {
                value = Settings.get("bgmVolume"),
                min = 0, max = 100, step = 5,
                flexGrow = 1,
                trackHeight = 4, thumbSize = 18,
                onChange = function(self, v)
                    Settings.set("bgmVolume", math.floor(v))
                    applyVolumeSettings()
                end,
                onChangeEnd = function(self, v)
                    Settings.set("bgmVolume", math.floor(v))
                    applyVolumeSettings()
                    Settings.save()
                end,
            },
        },
    })

    -- SFX 音量
    table.insert(children, UI.Panel {
        width = "100%", flexDirection = "row", alignItems = "center", gap = 8,
        children = {
            UI.Label { text = "音效", fontSize = 13, fontColor = { 200, 190, 175, 220 }, width = 36 },
            UI.Slider {
                value = Settings.get("sfxVolume"),
                min = 0, max = 100, step = 5,
                flexGrow = 1,
                trackHeight = 4, thumbSize = 18,
                onChange = function(self, v)
                    Settings.set("sfxVolume", math.floor(v))
                    applyVolumeSettings()
                end,
                onChangeEnd = function(self, v)
                    Settings.set("sfxVolume", math.floor(v))
                    applyVolumeSettings()
                    SFX.play("btn_click", 0.5)
                    Settings.save()
                end,
            },
        },
    })

    -- 继续游戏按钮
    if opts.showResume ~= false then
        local btnNs = RC.NINE_SLICE.BTN_GEM
        table.insert(children, UI.Panel {
            marginTop = 8,
            width = "100%", height = 44,
            alignItems = "center", justifyContent = "center",
            backgroundImage = btnNs.image, backgroundFit = "sliced", backgroundSlice = btnNs.slice,
            onClick = function()
                SFX.play("btn_click", 0.3)
                if opts.onResume then opts.onResume() end
            end,
            children = {
                UI.Label { text = "继续游戏", fontSize = 15, fontFamily = "title",
                    fontColor = { 255, 245, 220, 255 }, textAlign = "center" },
            },
        })
    end

    -- 返回标题按钮
    if opts.showQuit then
        table.insert(children, UI.Panel {
            marginTop = 4,
            width = "100%", height = 40,
            alignItems = "center", justifyContent = "center",
            backgroundColor = { 80, 60, 50, 120 },
            borderRadius = 6,
            onClick = function()
                SFX.play("btn_click", 0.3)
                if opts.onQuit then opts.onQuit() end
            end,
            children = {
                UI.Label { text = "返回标题", fontSize = 14,
                    fontColor = { 200, 180, 160, 200 }, textAlign = "center" },
            },
        })
    end

    return children
end

-- ── 暂停菜单 ──
function UIScreens.CreatePauseMenu()
    local ns = RC.NINE_SLICE.PANEL_CRYSTAL
    return UI.Panel {
        id = "pause_menu",
        visible = false,
        position = "absolute", top = 0, left = 0, right = 0, bottom = 0,
        justifyContent = "center", alignItems = "center",
        backgroundColor = { 0, 0, 0, 160 },
        -- 点击遮罩区域也可恢复游戏
        onClick = function(self)
            SFX.play("btn_click", 0.3)
            G.paused = false
            self:SetVisible(false)
            print("[Main] Game resumed (overlay click)")
        end,
        children = {
            UI.Panel {
                width = "80%", maxWidth = 280,
                padding = 16, gap = 12,
                alignItems = "center",
                backgroundImage = ns.image, backgroundFit = "sliced", backgroundSlice = ns.slice,
                -- 阻止点击穿透到遮罩
                onClick = function() end,
                children = (function()
                    local items = {}
                    -- 标题
                    table.insert(items, UI.Label {
                        text = "已暂停", fontSize = 22, fontFamily = "title",
                        fontColor = { 255, 220, 80, 240 }, textAlign = "center",
                        marginBottom = 4,
                    })
                    -- 分隔线
                    table.insert(items, UI.Panel {
                        width = "60%", height = 1, backgroundColor = { 120, 110, 90, 80 },
                    })
                    -- 音量设置 + 按钮
                    local settingsItems = CreateSettingsContent({
                        showResume = true,
                        showQuit = true,
                        onResume = function()
                            G.paused = false
                            local pm = G.uiRoot and G.uiRoot:FindById("pause_menu")
                            if pm then pm:SetVisible(false) end
                            print("[Main] Game resumed")
                        end,
                        onQuit = function()
                            G.paused = false
                            local pm = G.uiRoot and G.uiRoot:FindById("pause_menu")
                            if pm then pm:SetVisible(false) end
                            SM.transition(MA.STATES.TITLE)
                            print("[Main] Quit to title")
                        end,
                    })
                    for _, item in ipairs(settingsItems) do
                        table.insert(items, item)
                    end
                    return items
                end)(),
            },
        },
    }
end

-- ── 标题页设置弹窗 ──
function UIScreens.CreateTitleSettingsOverlay()
    local ns = RC.NINE_SLICE.PANEL_CRYSTAL
    return UI.Panel {
        id = "title_settings",
        visible = false,
        position = "absolute", top = 0, left = 0, right = 0, bottom = 0,
        justifyContent = "center", alignItems = "center",
        backgroundColor = { 0, 0, 0, 160 },
        onClick = function(self)
            SFX.play("btn_click", 0.3)
            self:SetVisible(false)
        end,
        children = {
            UI.Panel {
                width = "80%", maxWidth = 280,
                padding = 16, gap = 12,
                alignItems = "center",
                backgroundImage = ns.image, backgroundFit = "sliced", backgroundSlice = ns.slice,
                onClick = function() end,
                children = (function()
                    local items = {}
                    table.insert(items, UI.Label {
                        text = "设置", fontSize = 20, fontFamily = "title",
                        fontColor = { 255, 220, 80, 240 }, textAlign = "center",
                        marginBottom = 4,
                    })
                    table.insert(items, UI.Panel {
                        width = "60%", height = 1, backgroundColor = { 120, 110, 90, 80 },
                    })
                    local settingsItems = CreateSettingsContent({
                        showResume = false,
                        showQuit = false,
                    })
                    for _, item in ipairs(settingsItems) do
                        table.insert(items, item)
                    end
                    -- 关闭按钮
                    local btnNs = RC.NINE_SLICE.BTN_GEM
                    table.insert(items, UI.Panel {
                        marginTop = 8,
                        width = "100%", height = 44,
                        alignItems = "center", justifyContent = "center",
                        backgroundImage = btnNs.image, backgroundFit = "sliced", backgroundSlice = btnNs.slice,
                        onClick = function()
                            SFX.play("btn_click", 0.3)
                            local overlay = G.uiRoot and G.uiRoot:FindById("title_settings")
                            if overlay then overlay:SetVisible(false) end
                        end,
                        children = {
                            UI.Label { text = "关闭", fontSize = 15, fontFamily = "title",
                                fontColor = { 255, 245, 220, 255 }, textAlign = "center" },
                        },
                    })
                    return items
                end)(),
            },
        },
    }
end

function UIScreens.CreateTitleScreen()
    local btnNs = RC.NINE_SLICE.BTN_GEM
    return UI.Panel {
        id = "screen_title",
        position = "absolute", top = 0, left = 0, right = 0, bottom = 0,
        alignItems = "center",
        -- 全屏战斗背景图
        backgroundImage = RC.TITLE.BG_IMAGE,
        backgroundFit = "cover",
        children = {
            -- 半透明暗色遮罩
            UI.Panel {
                position = "absolute", top = 0, left = 0, right = 0, bottom = 0,
                backgroundColor = { 0, 0, 0, 100 },
            },
            -- Logo 艺术字（无边框，放大 2.5 倍，下移 200px）
            UI.Panel {
                width = "95%", maxWidth = 420, height = 162,
                marginTop = 260,
                backgroundImage = RC.TITLE.TEXT_IMAGE,
                backgroundFit = "contain",
            },
            -- 继续游戏按钮（默认隐藏，TITLE onEnter 异步查询后显示）
            UI.Panel {
                id = "btn_continue",
                visible = false,
                marginTop = 40,
                width = "65%", maxWidth = 240, height = 50,
                alignItems = "center",
                justifyContent = "center",
                backgroundImage = btnNs.image,
                backgroundFit = "sliced",
                backgroundSlice = btnNs.slice,
                onClick = function()
                    SFX.play("btn_click", 0.5)
                    G.isLoadingGame = true
                    SM.transition(MA.STATES.GAME_INIT)
                end,
                children = {
                    UI.Label {
                        id = "btn_continue_label",
                        text = "继续游戏",
                        fontSize = 16,
                        fontFamily = "title",
                        fontColor = { 255, 245, 220, 255 },
                        textAlign = "center",
                    },
                },
            },
            -- 开始新游戏按钮
            UI.Panel {
                marginTop = 12,
                width = "65%", maxWidth = 240, height = 50,
                alignItems = "center",
                justifyContent = "center",
                backgroundImage = btnNs.image,
                backgroundFit = "sliced",
                backgroundSlice = btnNs.slice,
                onClick = function()
                    SFX.play("btn_click", 0.5)
                    G.isLoadingGame = false
                    SM.transition(MA.STATES.GAME_INIT)
                end,
                children = {
                    UI.Label {
                        text = "开始游戏",
                        fontSize = 16,
                        fontFamily = "title",
                        fontColor = { 255, 245, 220, 255 },
                        textAlign = "center",
                    },
                },
            },
            -- 里程碑进度（异步加载后更新文本）
            UI.Panel {
                id = "title_milestones",
                marginTop = 24,
                width = "65%", maxWidth = 240, height = 44,
                alignItems = "center", justifyContent = "center",
                backgroundImage = btnNs.image,
                backgroundFit = "sliced",
                backgroundSlice = btnNs.slice,
                onClick = function()
                    SFX.play("btn_click", 0.3)
                    OMS.toggle()
                end,
                children = {
                    UI.Label {
                        id = "title_milestone_label",
                        text = "成就",
                        fontSize = 14,
                        fontFamily = "title",
                        fontColor = { 255, 245, 220, 255 },
                        textAlign = "center",
                    },
                },
            },
            -- 设置按钮
            UI.Panel {
                marginTop = 12,
                width = "65%", maxWidth = 240, height = 44,
                alignItems = "center", justifyContent = "center",
                backgroundImage = btnNs.image,
                backgroundFit = "sliced",
                backgroundSlice = btnNs.slice,
                onClick = function()
                    SFX.play("btn_click", 0.3)
                    local overlay = G.uiRoot and G.uiRoot:FindById("title_settings")
                    if overlay then overlay:SetVisible(true) end
                end,
                children = {
                    UI.Label {
                        text = "设置",
                        fontSize = 16,
                        fontFamily = "title",
                        fontColor = { 255, 245, 220, 255 },
                        textAlign = "center",
                    },
                },
            },
        },
    }
end

function UIScreens.CreateQuizScreen()
    local ns = RC.NINE_SLICE.PANEL_CRYSTAL
    local btnNs = RC.NINE_SLICE.BTN_GEM
    return UI.Panel {
        id = "screen_quiz",
        visible = false,
        position = "absolute", top = 0, left = 0, right = 0, bottom = 0,
        justifyContent = "center", alignItems = "center",
        backgroundColor = { 0, 0, 0, 170 },
        children = {
            -- 主卡片（九宫格水晶边框）
            UI.Panel {
                id = "quiz_card",
                width = "90%", maxWidth = 380,
                padding = 10, gap = 16,
                alignItems = "center",
                backgroundImage = ns.image,
                backgroundFit = "sliced",
                backgroundSlice = ns.slice,
                children = {
                    -- 问题文本
                    UI.Label {
                        id = "quiz_question",
                        text = "加载中...",
                        fontSize = 16,
                        fontColor = { 220, 225, 240, 255 },
                        textAlign = "center",
                    },
                    -- 间隔线
                    UI.Panel {
                        width = "40%", height = 1,
                        backgroundColor = { 120, 160, 220, 60 },
                    },
                    -- 选项 A（九宫格宝石按钮）
                    UI.Panel {
                        id = "btn_optA",
                        width = "100%",
                        height = 52,
                        alignItems = "center",
                        justifyContent = "center",
                        backgroundImage = btnNs.image,
                        backgroundFit = "sliced",
                        backgroundSlice = btnNs.slice,
                        onClick = function()
                            OnQuizAnswer("A")
                        end,
                        children = {
                            UI.Label {
                                id = "btn_optA_label",
                                text = "选项A",
                                fontSize = 14,
                                fontColor = { 255, 245, 220, 255 },
                                textAlign = "center",
                            },
                        },
                    },
                    -- 选项 B（九宫格宝石按钮）
                    UI.Panel {
                        id = "btn_optB",
                        width = "100%",
                        height = 52,
                        alignItems = "center",
                        justifyContent = "center",
                        backgroundImage = btnNs.image,
                        backgroundFit = "sliced",
                        backgroundSlice = btnNs.slice,
                        onClick = function()
                            OnQuizAnswer("B")
                        end,
                        children = {
                            UI.Label {
                                id = "btn_optB_label",
                                text = "选项B",
                                fontSize = 14,
                                fontColor = { 255, 245, 220, 255 },
                                textAlign = "center",
                            },
                        },
                    },
                },
            },
        },
    }
end

function UIScreens.CreateDeployScreen()
    -- 已改为地图浮空文字点击，保留空壳避免 ShowScreens 报错
    return UI.Panel {
        id = "screen_deploy",
        visible = false,
        position = "absolute",
        width = 0, height = 0,
    }
end

function UIScreens.CreateBattleHUD()
    return UI.Panel {
        id = "screen_battle_hud",
        visible = false,
        position = "absolute", top = 0, left = 0, right = 0,
        height = RC.LAYOUT.HUD_H,
        flexDirection = "row",
        justifyContent = "space-between",
        alignItems = "center",
        paddingLeft = 16, paddingRight = 16,
        backgroundColor = { 0, 0, 0, 120 },
        pointerEvents = "none",
        children = {
            UI.Label {
                id = "hud_wave",
                text = "第 1 波",
                fontSize = 13,
                fontColor = RC.COLORS.TEXT_GOLD,
            },
            UI.Label {
                id = "hud_count",
                text = "友军: 0 | 敌军: 0",
                fontSize = 11,
                fontColor = RC.COLORS.TEXT_DIM,
            },
        },
    }
end

function UIScreens.CreateWaveClearOverlay()
    return UI.Panel {
        id = "screen_wave_clear",
        visible = false,
        position = "absolute", top = 0, left = 0, right = 0, bottom = 0,
        justifyContent = "center", alignItems = "center",
        backgroundColor = { 0, 0, 0, 100 },
        pointerEvents = "none",
        children = {
            UI.Label {
                id = "wave_clear_text",
                text = "WAVE CLEARED!",
                fontSize = 28,
                fontFamily = "title",
                fontColor = RC.COLORS.TEXT_GOLD,
            },
        },
    }
end

function UIScreens.CreateTalentScreen()
    local ns = RC.NINE_SLICE.PANEL_GEM
    return UI.Panel {
        id = "screen_talent",
        visible = false,
        position = "absolute", top = 0, left = 0, right = 0, bottom = 0,
        justifyContent = "center", alignItems = "center",
        backgroundColor = { 0, 0, 0, 185 },
        children = {
            -- 主容器（九宫格宝石边框）
            UI.Panel {
                id = "talent_container",
                width = "94%", maxWidth = 420,
                padding = 10, gap = 10,
                alignItems = "center",
                backgroundImage = ns.image,
                backgroundFit = "sliced",
                backgroundSlice = ns.slice,
            },
        },
    }
end

function UIScreens.CreateGameOverScreen()
    local ns = RC.NINE_SLICE.PANEL_CRYSTAL
    return UI.Panel {
        id = "screen_gameover",
        visible = false,
        position = "absolute", top = 0, left = 0, right = 0, bottom = 0,
        justifyContent = "center", alignItems = "center",
        backgroundColor = { 0, 0, 0, 200 },
        children = {
            -- 分享引导气泡（指向右上角小程序按钮）
            UI.Panel {
                position = "absolute", top = 80, right = 115,
                width = 160, padding = 8,
                alignItems = "flex-end",
                gap = 4,
                children = {
                    UI.Label {
                        text = "↗",
                        fontSize = 22,
                        fontColor = { 255, 220, 80, 220 },
                        textAlign = "right",
                    },
                    UI.Label {
                        text = "点击右上角「···」\n分享叫朋友来\n守护人格水晶",
                        fontSize = 11,
                        fontColor = { 220, 210, 200, 200 },
                        textAlign = "right",
                    },
                },
            },
            -- 主卡片（九宫格水晶边框）
            UI.Panel {
                width = "90%", maxWidth = 380,
                padding = 10, gap = 10,
                alignItems = "center",
                backgroundImage = ns.image,
                backgroundFit = "sliced",
                backgroundSlice = ns.slice,
                children = {
                    -- 标题：成就感基调
                    UI.Label {
                        text = "水晶陷落",
                        fontSize = 22,
                        fontFamily = "title",
                        fontColor = { 255, 160, 140, 255 },
                    },
                    -- 波次成就语（鼓励性）
                    UI.Label {
                        id = "gameover_wave_msg",
                        text = "这次打到了第 ? 波",
                        fontSize = 14,
                        fontColor = { 220, 200, 180, 220 },
                        textAlign = "center",
                    },
                    -- 分隔线
                    UI.Panel {
                        width = "40%", height = 1,
                        backgroundColor = { 180, 120, 140, 50 },
                    },
                    -- 统计数据区域
                    UI.Panel {
                        id = "gameover_stats_box",
                        width = "100%",
                        gap = 6,
                        alignItems = "center",
                    },
                    -- 分隔线
                    UI.Panel {
                        width = "30%", height = 1,
                        backgroundColor = { 180, 120, 140, 40 },
                    },
                    -- 自动进入结算提示
                    UI.Label {
                        text = "即将进入战斗结算...",
                        fontSize = 10,
                        fontColor = { 140, 120, 130, 130 },
                        textAlign = "center",
                    },
                },
            },
        },
    }
end

function UIScreens.CreateSettlementScreen()
    local ns = RC.NINE_SLICE.PANEL_GEM
    return UI.Panel {
        id = "screen_settlement",
        visible = false,
        position = "absolute", top = 0, left = 0, right = 0, bottom = 0,
        justifyContent = "center", alignItems = "center",
        backgroundColor = RC.COLORS.BG_DARK,
        children = {
            -- 分享引导气泡（指向右上角小程序按钮）
            UI.Panel {
                position = "absolute", top = 80, right = 115,
                width = 160, padding = 8,
                alignItems = "flex-end",
                gap = 4,
                children = {
                    -- 箭头（指向右上角的 ↗ 符号）
                    UI.Label {
                        text = "↗",
                        fontSize = 22,
                        fontColor = { 255, 220, 80, 220 },
                        textAlign = "right",
                    },
                    -- 引导文字
                    UI.Label {
                        text = "点击右上角「···」\n分享叫朋友来\n守护人格水晶",
                        fontSize = 11,
                        fontColor = { 220, 210, 200, 200 },
                        textAlign = "right",
                    },
                },
            },
            -- 主卡片（九宫格金+翡翠边框）
            UI.Panel {
                width = "92%", maxWidth = 400,
                padding = 14, gap = 10,
                alignItems = "center",
                backgroundImage = ns.image,
                backgroundFit = "sliced",
                backgroundSlice = ns.slice,
                children = {
                    UI.Label {
                        id = "settlement_title",
                        text = "战斗结算",
                        fontSize = 20,
                        fontFamily = "title",
                        fontColor = RC.COLORS.TEXT_GOLD,
                    },
                    -- 人格结果
                    UI.Label {
                        id = "settlement_mbti",
                        text = "你的人格: ????",
                        fontSize = 16,
                        fontColor = { 180, 200, 255, 255 },
                    },
                    -- 分隔线
                    UI.Panel {
                        width = "35%", height = 1,
                        backgroundColor = { 180, 160, 80, 50 },
                    },
                    -- 统计数据
                    UI.Label {
                        id = "settlement_stats",
                        text = "...",
                        fontSize = 12,
                        fontColor = RC.COLORS.TEXT_DIM,
                        textAlign = "center",
                    },
                    -- 云存档状态
                    UI.Label {
                        id = "settlement_cloud_status",
                        text = "",
                        fontSize = 10,
                        fontColor = { 120, 200, 140, 180 },
                    },
                    -- 排行榜区域
                    UI.Panel {
                        id = "settlement_rank_box",
                        width = "100%",
                        alignItems = "center",
                        gap = 4,
                        children = {
                            UI.Label {
                                text = "排行榜",
                                fontSize = 13,
                                fontColor = { 220, 190, 80, 200 },
                            },
                            UI.Panel {
                                id = "settlement_rank_list",
                                width = "100%",
                                gap = 2,
                                alignItems = "center",
                                children = {
                                    UI.Label {
                                        text = "加载中...",
                                        fontSize = 10,
                                        fontColor = RC.COLORS.TEXT_DIM,
                                    },
                                },
                            },
                        },
                    },
                    -- 分隔线
                    UI.Panel {
                        width = "25%", height = 1,
                        backgroundColor = { 180, 160, 80, 40 },
                    },
                    -- P4-C3: 战绩报告按钮（打开分享卡片/雷达图）
                    UI.Panel {
                        width = "80%", height = 38,
                        marginTop = 2,
                        alignItems = "center",
                        justifyContent = "center",
                        backgroundImage = RC.NINE_SLICE.BTN_GEM.image,
                        backgroundFit = "sliced",
                        backgroundSlice = RC.NINE_SLICE.BTN_GEM.slice,
                        onClick = function()
                            SFX.play("btn_click", 0.5)
                            SCard.open()
                        end,
                        children = {
                            UI.Label {
                                text = "战绩报告",
                                fontSize = 14,
                                fontFamily = "title",
                                fontColor = { 255, 245, 220, 255 },
                                textAlign = "center",
                            },
                        },
                    },
                    -- 回到主界面按钮（九宫格宝石按钮）
                    UI.Panel {
                        width = "80%", height = 44,
                        marginTop = 4,
                        alignItems = "center",
                        justifyContent = "center",
                        backgroundImage = RC.NINE_SLICE.BTN_GEM.image,
                        backgroundFit = "sliced",
                        backgroundSlice = RC.NINE_SLICE.BTN_GEM.slice,
                        onClick = function()
                            SFX.play("btn_click", 0.5)
                            SM.transition(MA.STATES.TITLE)
                        end,
                        children = {
                            UI.Label {
                                text = "回到主界面再战一场",
                                fontSize = 15,
                                fontFamily = "title",
                                fontColor = { 255, 245, 220, 255 },
                                textAlign = "center",
                            },
                        },
                    },
                },
            },
        },
    }
end

-- ============================================================================
-- 屏幕管理
-- ============================================================================
local SCREEN_IDS = {
    "screen_title", "screen_deploy", "screen_quiz",
    "screen_battle_hud", "screen_wave_clear", "screen_talent",
    "screen_gameover", "screen_settlement",
}

---@param showIds string[]
function UIScreens.ShowScreens(showIds)
    local showSet = {}
    for _, id in ipairs(showIds) do showSet[id] = true end
    for _, sid in ipairs(SCREEN_IDS) do
        local w = G.uiRoot:FindById(sid)
        if w then
            w:SetVisible(showSet[sid] == true)
        end
    end
end

return UIScreens
