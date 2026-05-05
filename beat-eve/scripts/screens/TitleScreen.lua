-- ============================================================================
-- TitleScreen - 标题/主菜单界面 (视觉升级版)
-- 动态 NanoVG 背景 + 标题脉冲 + 入场动画 + 完善音效反馈
-- v2: 图鉴入口 + 24技艺/18乐器 开发者测试面板
-- ============================================================================

local UI = require("urhox-libs/UI")
local ScreenManager = require("core.ScreenManager")
local GameRun = require("core.GameRun")
local AudioManager = require("core.AudioManager")
local TitleBackgroundWidget = require("widgets.TitleBackgroundWidget")
local ResourceManager = require("screens.ResourceManager")
local Settings = require("core.Settings")
local SaveManager = require("core.SaveManager")
local SeedManager = require("core.SeedManager")
local CareerManager = require("core.CareerManager")
local GM = require("core.GM")
local CodexUnlock = require("core.CodexUnlock")
-- TutorialModal / DialogueModal 已被 TutorialEventScreen 替代
local DevTestModal = require("widgets.DevTestModal")
local DebugPanel = require("widgets.DebugPanel")
local CareerModal = require("widgets.CareerModal")
local UIEditOverlay = require("widgets.UIEditOverlay")
local MaterialEditOverlay = require("widgets.MaterialEditOverlay")
local Version = require("core.Version")
local PerfMonitor = require("widgets.PerfMonitor")
local ModalGlow = require("ui.ModalGlow")
local GT = require("core.GameTheme")
local PauseMenu = require("widgets.PauseMenu")
local D = require("core.DrawingMachineData")
local UMC = require("core.UIMaterialConfig")
local TitleModals = require("screens.TitleScreenModals")
local TitleMenuItems = require("screens.TitleMenuItems")

-- PlatformUtils 不再直接用于小屏检测, 改用 Settings.IsSmallScreen()

local SFX = AudioManager.SFX

-- 颜色常量 — 引用 GameTheme 统一色板
local TC = GT.screenTC("title")

local TitleScreen = {}

---@type Widget|nil
local root_ = nil
local message_ = ""
local ruleModal_ = nil
local settingsModal_ = nil
local devModal_ = nil
local debugPanel_ = nil
local confirmModal_ = nil
local careerModal_ = nil

local resManagerModal_ = nil
local resManagerBtn_ = nil
local bgWidget_ = nil
local bgImageWidget_ = nil  -- 背景图 widget（编辑模式用）
local hasSave_ = false
local landscapeTipModal_ = nil
local updateModal_ = nil  -- 版本更新提示弹窗
local settingsEditHost_ = nil  -- 设置面板材质编辑按钮宿主
local settingsMatEditBtn_ = nil  -- 设置面板材质编辑按钮
local isGM_ = false
local continueLoading_ = false  -- 防止"继续比赛"重复点击
-- 新菜单项引用（TitleMenuItems 创建）
local menuItems_ = {}  -- { continue=widget, newgame=widget, ... }

-- 入场动画
local entranceTimer_ = 0
local entranceStage_ = 0 -- 0=等待, 1=标题, 2=消息, 3~6=按钮, 8=版本

-- 标题脉冲
local titlePulseTimer_ = 0
local titleLabel_ = nil

-- ============================================================================
-- Create
-- ============================================================================

function TitleScreen.Create(params)
    print("[TitleScreen] Create")

    message_ = (params and params.message) or ""
    hasSave_ = false
    continueLoading_ = false
    entranceTimer_ = 0
    entranceStage_ = 0
    titlePulseTimer_ = 0

    -- 标题 BGM
    AudioManager.PlayBGM(AudioManager.BGM.TITLE, AudioManager.NEW_BGM_GAIN)

    -- NanoVG 动态背景（粒子叠加层）
    bgWidget_ = TitleBackgroundWidget {}

    local titleChildren = {}

    -- 背景图层 (absolute, bottom)
    bgImageWidget_ = UI.Panel {
        position = "absolute", top = 0, left = 0, right = 0, bottom = 0,
        zIndex = 0, pointerEvents = "none",
        backgroundImage = "Textures/title_background.jpg",
        backgroundFit = "cover",
        opacity = UIEditOverlay.GetProp("title_bg", "opacity", 1.0),
    }
    table.insert(titleChildren, bgImageWidget_)

    -- NanoVG 粒子叠加层 (在背景图之上)
    table.insert(titleChildren, UI.Panel {
        position = "absolute", top = 0, left = 0, right = 0, bottom = 0,
        zIndex = 1, pointerEvents = "none",
        children = { bgWidget_ },
    })

    -- 标题区 — absolute 全宽横条，内部 flex 居中 logo
    local isMobileLogo = Settings.IsSmallScreen()
    local titlePanel = UI.Panel {
        id = "titleArea",
        width = "100%",
        alignItems = "center", justifyContent = "center",
        pointerEvents = "none",  -- 纯装饰区，防止 titleLogo 溢出时拦截按钮点击
        opacity = 0, scale = 0.8,
        transition = "opacity 0.5s easeOut, translateY 0.4s easeOut, scale 0.5s easeOut",
        translateY = -15,
        zIndex = 10,
        position = "absolute",
        top = isMobileLogo and "2%" or "3%",
        left = 0,
        children = (function()
            local items = {}
            local defaultW = isMobileLogo and 480 or 720
            local defaultH = isMobileLogo and 240 or 360
            items[#items + 1] = UI.Panel {
                id = "titleLogo",
                width = UIEditOverlay.GetProp("title_logo", "widthPx", defaultW),
                height = UIEditOverlay.GetProp("title_logo", "heightPx", defaultH),
                backgroundImage = "image/logo.png",
                backgroundFit = "contain",
                transition = "scale 0.3s easeOut",
                translateX = UIEditOverlay.GetProp("title_logo", "translateX", 0),
                translateY = UIEditOverlay.GetProp("title_logo", "translateY", 0),
                scale = UIEditOverlay.GetProp("title_logo", "scale", 1.0),
            }
            return items
        end)(),
    }
    table.insert(titleChildren, titlePanel)

    -- 上局消息 — absolute 左上角，不干扰菜单 flex 流
    if message_ ~= "" then
        table.insert(titleChildren, UI.Panel {
            id = "messageArea",
            padding = 12, paddingHorizontal = 24,
            backgroundColor = { 0, 0, 0, 0 }, borderRadius = 10,
            borderWidth = 1, borderColor = TC.msgBorder,
            overflow = "hidden",
            pointerEvents = "none",
            opacity = 0, transition = "opacity 0.5s easeOut",
            zIndex = 10,
            position = "absolute",
            top = isMobileLogo and 40 or 24,
            left = isMobileLogo and 16 or 48,
            children = {
                UI.Label {
                    text = message_, fontSize = 14,
                    fontColor = { 255, 220, 140, 255 },
                },
            },
        })
    end


    -- ========== 倒梯形菜单区（TitleMenuItems 工厂 + 等比缩放） ==========

    -- 6 项从顶(最大)到底(最小)线性插值
    local TIER_COUNT = 6
    local TIER_TOP = { w = 320, h = 58, fs = 17, sub = 10, icon = 42 }
    local TIER_BOT = { w = 260, h = 46, fs = 14, sub = 8,  icon = 32 }
    local function tierSize(i)
        local t = (i - 1) / (TIER_COUNT - 1)
        return {
            width       = math.floor(TIER_TOP.w    - (TIER_TOP.w    - TIER_BOT.w)    * t),
            height      = math.floor(TIER_TOP.h    - (TIER_TOP.h    - TIER_BOT.h)    * t),
            fontSize    = math.floor(TIER_TOP.fs   - (TIER_TOP.fs   - TIER_BOT.fs)   * t + 0.5),
            subFontSize = math.floor(TIER_TOP.sub  - (TIER_TOP.sub  - TIER_BOT.sub)  * t + 0.5),
            iconSize    = math.floor(TIER_TOP.icon - (TIER_TOP.icon - TIER_BOT.icon) * t + 0.5),
        }
    end
    local ts1, ts2, ts3, ts4, ts5, ts6 =
        tierSize(1), tierSize(2), tierSize(3), tierSize(4),
        tierSize(5), tierSize(6)

    -- [继续比赛] — 仅存档存在时显示，内嵌弃赛 × 按钮 (tier 1)
    menuItems_.continue = TitleMenuItems.CreateItem({
        id = "continue",
        label = T("title.btn_continue"),
        sublabel = "CONTINUE",
        width = ts1.width, height = ts1.height,
        fontSize = ts1.fontSize, subFontSize = ts1.subFontSize, iconSize = ts1.iconSize,
        visible = false,
        abandonClick = function()
            AudioManager.PlaySFX(SFX.UI_CLICK, 0.6)
            if not root_ then return end
            ---@type any
            local abandonModal = nil
            abandonModal = UI.Modal {
                title = T("title.btn_abandon_title"),
                size = "sm",
                children = {
                    UI.Panel {
                        gap = 12, alignItems = "center", width = "100%",
                        children = {
                            UI.Label {
                                text = T("title.btn_abandon_body"),
                                fontSize = 14, fontColor = { 255, 200, 140, 255 }, textAlign = "center",
                            },
                            UI.Panel {
                                flexDirection = "row", gap = 16, marginTop = 8,
                                children = {
                                    UI.Button {
                                        text = T("ui.back"), width = 110, height = 40, fontSize = 14,
                                        backgroundColor = TC.btnSecondaryBg,
                                        textColor = TC.btnSecondaryText,
                                        backgroundImage = "image/btn_rect_frame.png", backgroundFit = "fill",
                                        imageTint = { GT.borderFaint[1] or 150, GT.borderFaint[2] or 150, GT.borderFaint[3] or 150, 200 },
                                        borderWidth = 0, borderRadius = 8,
                                        onClick = function()
                                            AudioManager.PlaySFX(SFX.UI_CLICK, 0.4)
                                            abandonModal:Close()
                                        end,
                                    },
                                    UI.Button {
                                        text = T("title.btn_abandon_confirm"), width = 110, height = 40, fontSize = 14,
                                        backgroundColor = TC.btnDangerBg,
                                        textColor = GT.textPrimary,
                                        backgroundImage = "image/btn_rect_frame.png", backgroundFit = "fill",
                                        imageTint = { 180, 60, 60, 200 },
                                        borderWidth = 0, borderRadius = 8,
                                        onClick = function()
                                            AudioManager.PlaySFX(SFX.UI_CLICK, 0.7)
                                            abandonModal:Close()
                                            CareerManager.RecordRun("abandon", {
                                                layer = 0, seed = 0, enemiesDefeated = 0, skills = 0, relics = 0,
                                            })
                                            SaveManager.ClearSave(function()
                                                hasSave_ = false
                                                local ci = menuItems_.continue
                                                if ci then
                                                    YGNodeStyleSetDisplay(ci.node, YGDisplayNone)
                                                    ci:SetStyle({ visible = false, opacity = 0 })
                                                end
                                                local ni = menuItems_.newgame
                                                if ni then
                                                    local ml = root_:FindById("newgame_mainLabel")
                                                    if ml then ml:SetStyle({ text = T("title.btn_start") }) end
                                                    local sl = root_:FindById("newgame_subLabel")
                                                    if sl then sl:SetStyle({ text = "NEW GAME" }) end
                                                end
                                                print("[TitleScreen] Save abandoned")
                                            end)
                                        end,
                                    },
                                },
                            },
                        },
                    },
                },
            }
            PauseMenu.ApplyDMBackground(abandonModal, { configKey = "title.modalContent" })
            ModalGlow.attach(abandonModal, {
                borderColor = { 0, 0, 0, 0 },
                borderWidth = 0,
            })
            root_:AddChild(abandonModal)
            abandonModal:Open()
        end,
        onClick = function()
            if continueLoading_ then return end
            continueLoading_ = true
            AudioManager.PlaySFX(SFX.UI_CLICK, 0.7)
            SaveManager.Load(function(success)
                if success then
                    print("[TitleScreen] Save loaded, entering map")
                    ScreenManager.Switch("map")
                else
                    print("[TitleScreen] Load failed, showing error dialog")
                    continueLoading_ = false
                    ---@type any
                    local errorModal = nil
                    errorModal = UI.Modal {
                        title = T("title.save_load_failed"),
                        size = "md",
                        children = {
                            UI.Label {
                                text = T("title.network_error"),
                                fontSize = 17, fontWeight = "bold",
                                textAlign = "center",
                                color = GT.dangerRed,
                                marginBottom = 6,
                            },
                            UI.Panel { height = 2, backgroundColor = { 255, 80, 60, 80 }, marginBottom = 10 },
                            UI.Label {
                                text = T("title.cloud_save_error"),
                                textAlign = "center", fontSize = 14,
                                color = { 255, 255, 255, 220 },
                                marginBottom = 6,
                            },
                            UI.Label {
                                text = T("title.cloud_save_hint"),
                                textAlign = "center", fontSize = 13,
                                color = { 255, 220, 140, 200 },
                                marginBottom = 14,
                            },
                            UI.Panel { flexDirection = "row", justifyContent = "center", gap = 12, children = {
                                UI.Button { text = T("title.retry_load"), variant = "primary", onClick = function()
                                    errorModal:Close()
                                    SaveManager.Load(function(ok)
                                        if ok then
                                            ScreenManager.Switch("map")
                                        else
                                            root_:AddChild(errorModal)
                                            errorModal:Open()
                                        end
                                    end)
                                end },
                                UI.Button {
                                    text = T("title.delete_restart"),
                                    variant = "outline",
                                    borderColor = GT.btnDangerBorder,
                                    color = GT.dangerRed,
                                    onClick = function()
                                        errorModal:Close()
                                        ---@type any
                                        local confirmDel = nil
                                        confirmDel = UI.Modal {
                                            title = T("title.confirm_delete_title"),
                                            size = "sm",
                                            children = {
                                                UI.Label {
                                                    text = T("title.confirm_delete_body"),
                                                    textAlign = "center", fontSize = 14,
                                                    color = GT.dangerRed,
                                                    marginBottom = 16,
                                                },
                                                UI.Panel { flexDirection = "row", justifyContent = "center", gap = 12, children = {
                                                    UI.Button { text = T("ui.back"), variant = "outline", onClick = function()
                                                        confirmDel:Close()
                                                        root_:AddChild(errorModal)
                                                        errorModal:Open()
                                                    end },
                                                    UI.Button {
                                                        text = T("title.confirm_delete"),
                                                        variant = "outline",
                                                        backgroundColor = GT.btnDangerBg,
                                                        borderColor = GT.btnDangerBorder,
                                                        color = GT.dangerRed,
                                                        onClick = function()
                                                            confirmDel:Close()
                                                            GameRun.Init()
                                                            local MapScreen = require("screens.MapScreen")
                                                            MapScreen.ResetProgress()
                                                            ScreenManager.Switch("map")
                                                        end,
                                                    },
                                                }},
                                            },
                                        }
                                        root_:AddChild(confirmDel)
                                        confirmDel:Open()
                                    end,
                                },
                            }},
                        },
                    }
                    root_:AddChild(errorModal)
                    errorModal:Open()
                end
            end)
        end,
    })

    -- [开始比赛 / 开始新比赛] (tier 2)
    menuItems_.newgame = TitleMenuItems.CreateItem({
        id = "newgame",
        label = T("title.btn_start"),
        sublabel = "NEW GAME",
        width = ts2.width, height = ts2.height,
        fontSize = ts2.fontSize, subFontSize = ts2.subFontSize, iconSize = ts2.iconSize,
        onClick = function()
            AudioManager.PlaySFX(SFX.UI_CLICK, 0.7)
            if hasSave_ then
                if confirmModal_ then confirmModal_:Open() end
            else
                local function startNewGame()
                    GameRun.Init()
                    local MapScreen = require("screens.MapScreen")
                    MapScreen.ResetProgress()
                    local isNewbie = not Settings.HasShownZeroTutorial()
                        and (Settings.IsForceNewbie() or (function()
                            local cd = CareerManager.GetData()
                            return not cd or cd.totalRuns == 0
                        end)())
                    ScreenManager.Switch("tutorial_event", { isReturnVisit = not isNewbie })
                end
                startNewGame()
            end
        end,
    })

    -- [规则] (tier 3)
    menuItems_.rules = TitleMenuItems.CreateItem({
        id = "rules",
        label = T("title.btn_rules"),
        sublabel = "RULES",
        width = ts3.width, height = ts3.height,
        fontSize = ts3.fontSize, subFontSize = ts3.subFontSize, iconSize = ts3.iconSize,
        onClick = function()
            AudioManager.PlaySFX(SFX.UI_CLICK, 0.6)
            if ruleModal_ then ruleModal_:Open() end
        end,
    })

    -- [图鉴] (tier 4)
    menuItems_.codex = TitleMenuItems.CreateItem({
        id = "codex",
        label = T("title.btn_codex"),
        sublabel = "COLLECTION",
        width = ts4.width, height = ts4.height,
        fontSize = ts4.fontSize, subFontSize = ts4.subFontSize, iconSize = ts4.iconSize,
        onClick = function()
            AudioManager.PlaySFX(SFX.UI_CLICK, 0.6)
            ScreenManager.Switch("codex", { devMode = GM.IsGM() })
        end,
    })

    -- [生涯] (tier 5)
    menuItems_.career = TitleMenuItems.CreateItem({
        id = "career",
        label = T("title.btn_career"),
        sublabel = "CAREER",
        width = ts5.width, height = ts5.height,
        fontSize = ts5.fontSize, subFontSize = ts5.subFontSize, iconSize = ts5.iconSize,
        onClick = function()
            AudioManager.PlaySFX(SFX.UI_CLICK, 0.6)
            if careerModal_ then
                careerModal_:Destroy()
                careerModal_ = nil
            end
            careerModal_ = CareerModal.Create(root_)
            root_:AddChild(careerModal_)
            careerModal_:Open()
        end,
    })

    -- [设置] (tier 6)
    menuItems_.settings = TitleMenuItems.CreateItem({
        id = "settings",
        label = T("title.btn_settings"),
        sublabel = "SETTINGS",
        width = ts6.width, height = ts6.height,
        fontSize = ts6.fontSize, subFontSize = ts6.subFontSize, iconSize = ts6.iconSize,
        onClick = function()
            AudioManager.PlaySFX(SFX.UI_CLICK, 0.6)
            if settingsModal_ then settingsModal_:Open() end
        end,
    })

    -- GM 按钮组（左侧栏）
    local gmBtnQuick = UI.Button {
        id = "btnQuick",
        text = "DEV",
        width = 40, height = 40, fontSize = 9,
        backgroundColor = TC.gmBtnBg,
        textColor = TC.gmBtnText,
        borderWidth = 1, borderColor = TC.gmBtnBorder, borderRadius = 6,
        opacity = 0, translateY = 10,
        transition = "opacity 0.35s easeOut, translateY 0.35s easeOut, scale 0.1s easeOut",
        onPointerDown = function(ev, self) self:SetStyle({ scale = 0.9 }) end,
        onPointerUp = function(ev, self) self:SetStyle({ scale = 1.0 }) end,
        onClick = function()
            AudioManager.PlaySFX(SFX.UI_CLICK, 0.6)
            if devModal_ then devModal_:Open() end
        end,
    }
    local gmBtnDebug = UI.Button {
        id = "btnDebug",
        text = "DBG",
        width = 40, height = 40, fontSize = 9,
        backgroundColor = TC.gmBtnBg,
        textColor = TC.gmBtnText,
        borderWidth = 1, borderColor = TC.gmBtnBorder, borderRadius = 6,
        opacity = 0, translateY = 10,
        transition = "opacity 0.35s easeOut, translateY 0.35s easeOut, scale 0.1s easeOut",
        onPointerDown = function(ev, self) self:SetStyle({ scale = 0.9 }) end,
        onPointerUp = function(ev, self) self:SetStyle({ scale = 1.0 }) end,
        onClick = function()
            AudioManager.PlaySFX(SFX.UI_CLICK, 0.6)
            if debugPanel_ then debugPanel_:Open() end
        end,
    }
    local gmBtnPerfHUD = UI.Button {
        id = "btnPerfHUD",
        text = "HUD",
        width = 40, height = 34, fontSize = 9,
        backgroundColor = TC.seedBtnBg,
        textColor = TC.seedBtnHover,
        borderWidth = 1, borderColor = TC.seedBtnBorder, borderRadius = 6,
        opacity = 0, translateY = 10,
        transition = "opacity 0.35s easeOut, translateY 0.35s easeOut, scale 0.1s easeOut",
        onPointerDown = function(ev, self) self:SetStyle({ scale = 0.9 }) end,
        onPointerUp = function(ev, self) self:SetStyle({ scale = 1.0 }) end,
        onClick = function(self)
            AudioManager.PlaySFX(SFX.UI_CLICK, 0.5)
            local on = PerfMonitor.ToggleHUD(root_)
            self:SetStyle({
                backgroundColor = on and TC.seedBtnActiveBg or TC.seedBtnBg,
                textColor = on and { 130, 255, 170, 255 } or TC.seedBtnHover,
                text = on and "ON" or "HUD",
            })
        end,
    }
    local gmBtnProfiler = UI.Button {
        id = "btnProfiler",
        text = "PRF",
        width = 40, height = 34, fontSize = 9,
        backgroundColor = TC.debugBtnBg,
        textColor = TC.debugBtnHover,
        borderWidth = 1, borderColor = TC.debugBtnBorder, borderRadius = 6,
        opacity = 0, translateY = 10,
        transition = "opacity 0.35s easeOut, translateY 0.35s easeOut, scale 0.1s easeOut",
        onPointerDown = function(ev, self) self:SetStyle({ scale = 0.9 }) end,
        onPointerUp = function(ev, self) self:SetStyle({ scale = 1.0 }) end,
        onClick = function(self)
            AudioManager.PlaySFX(SFX.UI_CLICK, 0.5)
            local on = PerfMonitor.ToggleProfiler(root_)
            self:SetStyle({
                backgroundColor = on and TC.debugBtnActiveBg or TC.debugBtnBg,
                textColor = on and { 170, 160, 255, 255 } or TC.debugBtnHover,
                text = on and "ON" or "PRF",
            })
        end,
    }
    local gmBtnResetTut = UI.Button {
        id = "btnResetTutorial",
        text = "TUT",
        width = 40, height = 34, fontSize = 9,
        fontColor = GT.withAlpha(GT.shopOrange, 200),
        backgroundColor = TC.gmBtnBg,
        textColor = GT.withAlpha(GT.shopOrange, 200),
        borderWidth = 1, borderColor = TC.gmBtnBorder, borderRadius = 6,
        opacity = 0, translateY = 10,
        transition = "opacity 0.35s easeOut, translateY 0.35s easeOut",
        onClick = function()
            AudioManager.PlaySFX(SFX.UI_CLICK, 0.4)
            Settings.ResetTutorialFlags()
            print("[TitleScreen] Tutorial flags reset")
        end,
    }

    -- 底部工具栏：GM 按钮横排（和"库"按钮同一行）
    local safeMargin = Settings.GetSafeMargin()
    local gmToolbar = UI.Panel {
        id = "leftSidebar",  -- 保持 id 不变，入场动画和隐藏逻辑用这个 id
        flexDirection = "row", alignItems = "center", gap = 4,
        position = "absolute",
        bottom = 12 + safeMargin, left = 52 + safeMargin,  -- "库"按钮右侧（库宽36+间距）
        opacity = 0,
        transition = "opacity 0.35s easeOut",
        zIndex = 20,
        children = { gmBtnQuick, gmBtnDebug, gmBtnPerfHUD, gmBtnProfiler, gmBtnResetTut },
    }

    -- 倒梯形菜单列表（尺寸已在 CreateItem 时由 tierSize 传入）
    local menuList = {
        menuItems_.continue,
        menuItems_.newgame,
        menuItems_.rules,
        menuItems_.codex,
        menuItems_.career,
        menuItems_.settings,
    }

    -- 中心菜单（可通过 UI 编辑器调整位置/缩放）
    local centerMenu = UI.Panel {
        id = "centerMenu",
        alignItems = "flex-start", gap = 2,
        flexShrink = 1,
        scale = UIEditOverlay.GetProp("title_menu", "scale", 1.5),
        transformOrigin = "bottom-left",
        translateX = UIEditOverlay.GetProp("title_menu", "translateX", 0),
        translateY = UIEditOverlay.GetProp("title_menu", "translateY", 0),
        children = menuList,
    }

    -- 右侧栏（占位，保持中心菜单居中）
    local rightSidebar = UI.Panel {
        id = "rightSidebar",
        width = 60,
    }

    -- 左侧菜单容器（菜单左置布局）
    table.insert(titleChildren, UI.Panel {
        id = "contentArea",
        flexDirection = "row",
        justifyContent = "flex-start", alignItems = "flex-end",
        width = "100%",
        zIndex = 10,
        flexShrink = 1,
        flexGrow = 1,
        paddingLeft = isMobileLogo and 32 or 80,
        paddingBottom = isMobileLogo and 40 or 64,
        children = { centerMenu },
    })

    -- GM 工具栏独立挂到 root（absolute 定位在底部）
    table.insert(titleChildren, gmToolbar)

    -- 初始隐藏继续比赛（等 CheckSave 回调决定）
    YGNodeStyleSetDisplay(menuItems_.continue.node, YGDisplayNone)

    -- GM 身份缓存（用于后续判断）
    isGM_ = GM.IsGM()

    -- 版本信息 — absolute 右下角
    table.insert(titleChildren, UI.Label {
        id = "versionLabel",
        text = "v" .. Version.GAME_VERSION,
        fontSize = 11, fontColor = TC.versionColor,
        opacity = 0, transition = "opacity 0.5s easeOut",
        zIndex = 10,
        position = "absolute",
        bottom = 8, right = 12,
    })

    safeMargin = Settings.GetSafeMargin()  -- 刷新（分辨率可能变化）
    root_ = UI.Panel {
        id = "titleRoot",
        width = "100%", height = "100%",
        justifyContent = "flex-end",
        alignItems = "flex-start",
        paddingTop = safeMargin,
        paddingBottom = safeMargin,
        children = titleChildren,
    }


    -- 确认弹窗材质：D.styled = 语义预设(dialog_warning) + 技法(focused) + 手动微调
    UMC.overrideQuiet("title.modalContent", {
        dmParams = D.styled("dialog_warning", "focused", {
            hue = 15,                -- 偏红橙警告色调
            saturation = 65,         -- 中高饱和突出警告感
            brightness = 28,         -- 稍亮底色区分哥特暗金
            cornerRadius = 12,
            textureAlpha = 25,       -- 面板花纹可见度
            vignetteAlpha = 45,      -- 暗角聚焦中心内容
            vignetteStrength = 55,
            innerGlowAlpha = 55,     -- 内发光增加层次
            innerGlowBright = 20,
            diagGradEnable = true,   -- L15 对角渐变打破对称
            diagGradAlpha = 20,
            diagGradAngle = 135,
            -- 花纹边框（音符装饰，音乐游戏主题）
            tpBorderTexEnable = true,
            tpBorderTexType   = 12,  -- 音符装饰
            tpBorderTexAlpha  = 200, -- 边框可见度
            tpBorderTexScale  = 100, -- 原始大小
            tpBorderTexOffset = 0,
            tpBorderTexTintEnable = true,
            tpBorderTexTintHue    = 25,  -- 暖橙色调染色
            tpBorderTexTintSat    = 60,
            tpBorderTexTintBright = 55,
        }),
        cornerRadius = 12,
        dmAlpha = 230,
    })

    confirmModal_ = UI.Modal {
        title = T("title.overwrite_title"),
        size = "sm",
        children = {
            UI.Panel {
                gap = 12, alignItems = "center", width = "100%",
                children = {
                    UI.Label {
                        text = T("title.overwrite_body"),
                        fontSize = 14, fontColor = { 255, 200, 140, 255 }, textAlign = "center",  -- 功能色: 警告暖黄
                    },
                    UI.Label {
                        text = T("title.overwrite_confirm"),
                        fontSize = 13, fontColor = GT.textLight, textAlign = "center",
                    },
                    UI.Panel {
                        flexDirection = "row", gap = 16, marginTop = 8,
                        children = {
                            UI.Button {
                                text = T("ui.cancel"), width = 110, height = 40, fontSize = 14,
                                backgroundColor = TC.btnSecondaryBg,
                                textColor = TC.btnSecondaryText,
                                backgroundImage = "image/btn_rect_frame.png", backgroundFit = "fill",
                                imageTint = { GT.borderFaint[1] or 150, GT.borderFaint[2] or 150, GT.borderFaint[3] or 150, 200 },
                                borderWidth = 0, borderRadius = 8,
                                onClick = function()
                                    AudioManager.PlaySFX(SFX.UI_CLICK, 0.4)
                                    if confirmModal_ then confirmModal_:Close() end
                                end,
                            },
                            UI.Button {
                                text = T("ui.confirm"), width = 110, height = 40, fontSize = 14,
                                backgroundColor = TC.btnDangerBg,
                                textColor = GT.textPrimary,
                                backgroundImage = "image/btn_rect_frame.png", backgroundFit = "fill",
                                imageTint = { 180, 60, 60, 200 },
                                borderWidth = 0, borderRadius = 8,
                                onClick = function()
                                    AudioManager.PlaySFX(SFX.UI_CLICK, 0.7)
                                    if confirmModal_ then confirmModal_:Close() end
                                    -- 记录弃赛到生涯 (覆盖存档 = 放弃当前比赛)
                                    CareerManager.RecordRun("abandon", {
                                        layer = 0, seed = 0, enemiesDefeated = 0, skills = 0, relics = 0,
                                    })
                                    SaveManager.ClearSave(function()
                                        hasSave_ = false
                                        GameRun.Init()
                                        local MapScreen = require("screens.MapScreen")
                                        MapScreen.ResetProgress()

                                        -- 开局事件对话：新手走完整教学，老玩家走简化流程
                                        local isNewbie = not Settings.HasShownZeroTutorial()
                                            and (Settings.IsForceNewbie() or (function()
                                                local cd = CareerManager.GetData()
                                                return not cd or cd.totalRuns == 0
                                            end)())
                                        ScreenManager.Switch("tutorial_event", { isReturnVisit = not isNewbie })
                                    end)
                                end,
                            },
                        },
                    },
                },
            },
        },
    }

    PauseMenu.ApplyDMBackground(confirmModal_, { configKey = "title.modalContent" })
    ModalGlow.attach(confirmModal_, {
        borderColor = { 0, 0, 0, 0 },  -- DM 背景自带边框，隐藏 ModalGlow 常态边框
        borderWidth = 0,
    })

    -- 添加弹窗
    ruleModal_ = TitleModals.CreateRuleModal()
    root_:AddChild(ruleModal_)

    -- 设置面板：editHost 放在 root_ 层级，zIndex=99999 确保在 Modal 遮罩上方
    settingsEditHost_ = UI.Panel {
        position = "absolute", left = 0, top = 0,
        width = "100%", height = "100%",
        zIndex = 99999,
        pointerEvents = "box-none",  -- 自身不拦截，子元素（编辑面板）可交互
    }
    root_:AddChild(settingsEditHost_)

    -- 覆写 Render + CustomRenderChildren：将 editHost 整棵子树推到 overlay 渲染阶段，
    -- 确保编辑面板视觉上在 Modal 遮罩之上。
    local origSettingsEditRender = settingsEditHost_.Render
    settingsEditHost_.Render = function(self, nvg)
        if not self:IsVisible() then return end
        UI.QueueOverlay(function(overlayNvg)
            origSettingsEditRender(self, overlayNvg)
            local renderList = self:GetRenderChildren()
            for i = 1, #renderList do
                UI.RenderWidgetSubtree(renderList[i], overlayNvg)
            end
        end)
    end
    -- 阻止子节点在正常树遍历中渲染
    settingsEditHost_.CustomRenderChildren = function(self, nvg, renderFn)
    end

    -- 覆写 HitTest：只在点击命中编辑面板子节点时返回 true，
    -- 否则返回 false 让事件透传给 Modal 正常处理
    settingsEditHost_.HitTest = function(self, x, y)
        if not self.children then return false end
        for _, child in ipairs(self.children) do
            if child:IsVisible() then
                local l = child:GetAbsoluteLayoutForHitTest()
                if l and l.w == l.w and l.h == l.h then
                    if x >= l.x and x <= l.x + l.w and y >= l.y and y <= l.y + l.h then
                        return true
                    end
                end
            end
        end
        return false
    end

    settingsMatEditBtn_ = MaterialEditOverlay.CreateEditButton("Pause", settingsEditHost_, {
        bottom = 10,
    })
    settingsModal_ = TitleModals.CreateSettingsModal(settingsMatEditBtn_, root_)
    root_:AddChild(settingsModal_)

    -- 覆写 settingsModal_ 的 Open/Close：在 Modal overlay 之上 push/pop editHost overlay
    local origSettingsOpen = settingsModal_.Open
    settingsModal_.Open = function(self)
        local result = origSettingsOpen(self)
        -- 立即启用 HitTest 事件拦截（animProgress_ 从 0 动画到 1，但 HitTest
        -- 要求 > 0 才拦截；校准退出后同帧 Open 时 animProgress_ 仍为 0，
        -- 会导致指针事件穿透到底层"继续比赛"按钮）
        if self.animProgress_ == 0 then
            self.animProgress_ = 0.01
        end
        UI.PushOverlay(settingsEditHost_)
        return result
    end
    local origSettingsClose = settingsModal_.Close
    settingsModal_.Close = function(self)
        UI.PopOverlay(settingsEditHost_)
        return origSettingsClose(self)
    end

    root_:AddChild(confirmModal_)

    -- GM 专属：开发者测试面板 + Debug 面板 + 资源管理器
    if isGM_ then
        devModal_ = DevTestModal.Create(root_)
        root_:AddChild(devModal_)
        debugPanel_ = DebugPanel.Create()
        root_:AddChild(debugPanel_)
    else
        -- 非 GM：隐藏整个左侧 GM 工具栏
        local ls = root_:FindById("leftSidebar")
        if ls then YGNodeStyleSetDisplay(ls.node, YGDisplayNone) end
    end

    -- 资源管理器（仅 GM 可见）
    if isGM_ then
        resManagerModal_ = ResourceManager.CreateModal(root_)
        root_:AddChild(resManagerModal_)

        resManagerBtn_ = UI.Button {
            id = "btnResManager",
            text = "库",
            position = "absolute", bottom = 12 + safeMargin, left = 12 + safeMargin,
            width = 36, height = 36, fontSize = 14,
            backgroundColor = TC.secretBtnBg,
            textColor = GT.gmBtnText,
            borderWidth = 1, borderColor = GT.gmBtnBorder, borderRadius = 18,
            zIndex = 20,
            opacity = 0,
            transition = "opacity 0.35s easeOut, scale 0.1s easeOut, borderColor 0.12s easeOut",
            onPointerEnter = function(ev, self)
                self:SetStyle({ borderColor = TC.secretBtnHover })
            end,
            onPointerLeave = function(ev, self)
                self:SetStyle({ borderColor = GT.gmBtnBorder, scale = 1.0 })
            end,
            onPointerDown = function(ev, self) self:SetStyle({ scale = 0.9 }) end,
            onPointerUp = function(ev, self) self:SetStyle({ scale = 1.0 }) end,
            onClick = function()
                AudioManager.PlaySFX(SFX.UI_CLICK, 0.5)
                if resManagerModal_ then resManagerModal_:Open() end
            end,
        }
        root_:AddChild(resManagerBtn_)
    end

    -- 异步加载生涯数据
    CareerManager.Load(function(success)
        print("[TitleScreen] CareerManager.Load: " .. tostring(success))
        -- 新手 checkbox 默认值：bestLayer < 5 则默认勾选，否则默认不勾选
        if success and not Settings.HasForceNewbieBeenSet() then
            local careerData = CareerManager.GetData()
            local isNewbie = not careerData or (careerData.bestLayer or 0) < 5
            -- 自动设置默认值，但不标记 forceNewbieSet
            -- 这样用户未手动操作前，每次进入都会根据 bestLayer 重新判断
            Settings.SetForceNewbieAuto(isNewbie)
        end
    end)

    -- 异步加载图鉴解锁数据
    CodexUnlock.Load(function(success)
        print("[TitleScreen] CodexUnlock.Load: " .. tostring(success))
    end)

    -- 异步检查存档
    SaveManager.CheckSave(function(has)
        if not root_ then return end  -- 防止已切换界面
        hasSave_ = has
        print("[TitleScreen] CheckSave result: " .. tostring(has) .. ", entranceStage=" .. tostring(entranceStage_))
        if has then
            -- 显示"继续比赛"菜单项
            local ci = menuItems_.continue
            if ci then
                YGNodeStyleSetDisplay(ci.node, YGDisplayFlex)
                ci:SetStyle({ visible = true })
                -- 如果入场动画已过阶段3，直接显示（异步回调可能晚于动画）
                if entranceStage_ >= 3 then
                    ci:SetStyle({ opacity = 1, translateY = 0 })
                end
            end
            -- "开始比赛"降级为"开始新比赛"
            local ni = menuItems_.newgame
            if ni then
                local ml = root_:FindById("newgame_mainLabel")
                if ml then ml:SetStyle({ text = T("title.btn_start_new") }) end
                local sl = root_:FindById("newgame_subLabel")
                if sl then sl:SetStyle({ text = "NEW GAME" }) end
            end
        end
    end)

    -- 手机/平板首次进入: 延迟弹出横屏提醒 (仅一次)
    if Settings.IsMobilePlatform() and not Settings.HasShownLandscapeTip() then
        landscapeTipModal_ = UI.Modal {
            title = T("title.landscape_title"),
            size = "sm",
            onClose = function()
                -- 确保任何关闭方式（X按钮/背景遮罩/Escape）都标记已读
                Settings.MarkLandscapeTipShown()
            end,
            children = {
                UI.Panel {
                    gap = 10, alignItems = "center", width = "100%",
                    children = {
                        UI.Label {
                            text = T("title.landscape_heading"),
                            fontSize = 18, fontColor = GT.gold, fontWeight = "bold",
                            textAlign = "center",
                        },
                        UI.Label {
                            text = T("title.landscape_body"),
                            fontSize = 13, fontColor = GT.textLight,
                            textAlign = "center", whiteSpace = "normal",
                        },
                        UI.Button {
                            text = T("ui.understood"),
                            width = 160, height = 42, fontSize = 15,
                            variant = "primary",
                            backgroundColor = TC.btnPrimaryBg,
                            borderRadius = 21,
                            marginTop = 6,
                            onClick = function()
                                AudioManager.PlaySFX(SFX.UI_CLICK, 0.5)
                                Settings.MarkLandscapeTipShown()
                                if landscapeTipModal_ then landscapeTipModal_:Close() end
                            end,
                        },
                    },
                },
            },
        }
        ModalGlow.attach(landscapeTipModal_)
        root_:AddChild(landscapeTipModal_)
        -- 延迟到入场动画结束后弹出
        TitleScreen._landscapeTipDelay = 1.2
    end

    -- 编辑按钮（材质+UI布局统一入口，仅GM模式）
    local matEditBtn = MaterialEditOverlay.CreateEditButton("Title", root_, {
        getUITargets = function()
            return {
                title_bg = bgImageWidget_,
                title_logo = root_ and root_:FindById("titleLogo") or nil,
                title_menu = root_ and root_:FindById("centerMenu") or nil,
            }
        end,
    })
    if matEditBtn then root_:AddChild(matEditBtn) end

    return root_
end

-- ============================================================================
-- Update - 入场动画 + 标题脉冲 + 背景更新
-- ============================================================================

function TitleScreen.Update(dt)
    if not root_ then return end

    -- 更新背景
    if bgWidget_ then bgWidget_:OnUpdate(dt) end

    -- 更新呼吸虚线边框时间
    TitleMenuItems.Update(dt)

    -- 横屏提醒延迟弹出
    if TitleScreen._landscapeTipDelay then
        TitleScreen._landscapeTipDelay = TitleScreen._landscapeTipDelay - dt
        if TitleScreen._landscapeTipDelay <= 0 then
            TitleScreen._landscapeTipDelay = nil
            if landscapeTipModal_ then
                landscapeTipModal_:Open()
            end
        end
    end

    -- 入场动画（分阶段淡入）— 新菜单项版
    entranceTimer_ = entranceTimer_ + dt

    -- 辅助：显示单个菜单项（淡入 + 平移 + 平行四边形可见）
    local function showMenuItem(key)
        local item = menuItems_[key]
        if item then
            item:SetStyle({ opacity = 1, translateY = 0 })
            -- paraBg 的 visibility 由 hover 事件控制，入场动画不要碰
        end
    end

    if entranceStage_ == 0 and entranceTimer_ >= 0.15 then
        -- 标题缩放弹跳入场
        entranceStage_ = 1
        local titleArea = root_:FindById("titleArea")
        if titleArea then
            titleArea:SetStyle({ opacity = 1, translateY = 0, scale = 1.0 })
        end
        titleLabel_ = root_:FindById("titleLogo")
    end
    if entranceStage_ == 1 and entranceTimer_ >= 0.35 then
        -- 消息淡入
        entranceStage_ = 2
        local msgArea = root_:FindById("messageArea")
        if msgArea then msgArea:SetStyle({ opacity = 1 }) end
    end
    if entranceStage_ == 2 and entranceTimer_ >= 0.50 then
        -- 菜单项逐个淡入：continue（如果有存档）+ newgame
        entranceStage_ = 3
        if hasSave_ then showMenuItem("continue") end
        showMenuItem("newgame")
    end
    if entranceStage_ == 3 and entranceTimer_ >= 0.58 then
        entranceStage_ = 4
        showMenuItem("rules")
    end
    if entranceStage_ == 4 and entranceTimer_ >= 0.66 then
        entranceStage_ = 5
        showMenuItem("codex")
    end
    if entranceStage_ == 5 and entranceTimer_ >= 0.74 then
        entranceStage_ = 6
        showMenuItem("career")
        showMenuItem("settings")
        -- GM 工具栏淡入
        if isGM_ then
            local ls = root_:FindById("leftSidebar")
            if ls then
                ls:SetStyle({ opacity = 1 })
                for _, btnId in ipairs({ "btnQuick", "btnDebug", "btnPerfHUD", "btnProfiler", "btnResetTutorial" }) do
                    local btn = root_:FindById(btnId)
                    if btn then btn:SetStyle({ opacity = 1 }) end
                end
            end
        end
    end
    if entranceStage_ == 6 and entranceTimer_ >= 0.82 then
        -- 版本信息淡入
        entranceStage_ = 8
        local ver = root_:FindById("versionLabel")
        if ver then ver:SetStyle({ opacity = 1 }) end
        -- 资源管理器按钮淡入
        if resManagerBtn_ then
            resManagerBtn_:SetStyle({ opacity = 1 })
        end
        -- 版本更新检测
        Version.CheckForUpdate(function(hasUpdate, latestVersion)
            if not root_ then return end  -- 防止已切换界面
            if hasUpdate and latestVersion then
                -- 更新版本号显示
                local vl = root_:FindById("versionLabel")
                if vl then
                    vl:SetStyle({
                        text = T("title.version_update_label", { current = Version.GAME_VERSION, latest = latestVersion }),
                        fontColor = GT.withAlpha(GT.shopOrange, 220),
                    })
                end
                -- 弹出更新提示
                if not updateModal_ then
                    updateModal_ = UI.Modal {
                        title = T("title.update_title"),
                        size = "sm",
                        children = {
                            UI.Panel {
                                gap = 10, alignItems = "center", width = "100%",
                                children = {
                                    UI.Label {
                                        text = T("title.update_detected", { version = latestVersion }),
                                        fontSize = 16, fontColor = GT.gold, fontWeight = "bold",
                                        textAlign = "center",
                                    },
                                    UI.Label {
                                        text = T("title.update_hint", { current = Version.GAME_VERSION }),
                                        fontSize = 13, fontColor = GT.textLight,
                                        textAlign = "center", whiteSpace = "normal",
                                    },
                                    UI.Button {
                                        text = T("ui.understood"),
                                        width = 160, height = 42, fontSize = 15,
                                        variant = "primary",
                                        backgroundColor = TC.btnPrimaryBg,
                                        borderRadius = 21,
                                        marginTop = 6,
                                        onClick = function()
                                            AudioManager.PlaySFX(SFX.UI_CLICK, 0.5)
                                            if updateModal_ then updateModal_:Close() end
                                        end,
                                    },
                                },
                            },
                        },
                    }
                    ModalGlow.attach(updateModal_)
                    root_:AddChild(updateModal_)
                end
                updateModal_:Open()
            end
        end)
    end

    -- 安全兜底：超过 2 秒动画未完成，强制显示所有元素
    if entranceStage_ < 8 and entranceTimer_ >= 2.0 then
        print("[TitleScreen] WARNING: entrance animation timeout, force-showing all elements (stuck at stage " .. tostring(entranceStage_) .. ")")
        entranceStage_ = 8
        -- 强制显示所有菜单项
        for key, item in pairs(menuItems_) do
            if item and item.SetStyle then
                item:SetStyle({ opacity = 1, translateY = 0 })
            end
        end
        -- 其它 UI 元素
        local forceIds = { "titleArea", "messageArea", "versionLabel" }
        for _, id in ipairs(forceIds) do
            local el = root_ and root_:FindById(id)
            if el then el:SetStyle({ opacity = 1, translateY = 0 }) end
        end
        if isGM_ then
            local ls = root_:FindById("leftSidebar")
            if ls then
                ls:SetStyle({ opacity = 1 })
                for _, btnId in ipairs({ "btnQuick", "btnDebug", "btnPerfHUD", "btnProfiler", "btnResetTutorial" }) do
                    local btn = root_:FindById(btnId)
                    if btn then btn:SetStyle({ opacity = 1 }) end
                end
            end
        end
        if resManagerBtn_ then resManagerBtn_:SetStyle({ opacity = 1 }) end
    end

    -- 标题脉冲（微弱呼吸效果）
    if titleLabel_ and entranceStage_ >= 1 then
        titlePulseTimer_ = titlePulseTimer_ + dt
        local s = 1.0 + math.sin(titlePulseTimer_ * 1.2) * 0.02
        titleLabel_:SetStyle({ scale = s })
    end
end

--- 屏幕切换前清理（backgroundImage/NanoVG 不继承父级 opacity，必须直接处理）
function TitleScreen.WillHide()
    if not root_ then return end
    -- backgroundImage 元素：直接 opacity=0
    if bgImageWidget_ then bgImageWidget_:SetStyle({ opacity = 0 }) end
    -- NanoVG bgWidget：禁用渲染
    if bgWidget_ then bgWidget_:SetEnabled(false) end
end

function TitleScreen.Destroy()
    print("[TitleScreen] Destroy")
    AudioManager.StopBGM()
    if settingsModal_ then
        if settingsModal_:IsOpen() then settingsModal_:Close() end
    end
    settingsModal_ = nil
    if settingsMatEditBtn_ and settingsMatEditBtn_.Destroy then
        settingsMatEditBtn_:Destroy()
    end
    settingsMatEditBtn_ = nil
    if settingsEditHost_ and settingsEditHost_.Destroy then
        settingsEditHost_:Destroy()
    end
    settingsEditHost_ = nil
    if ruleModal_ then
        if ruleModal_:IsOpen() then ruleModal_:Close() end
    end
    ruleModal_ = nil
    if devModal_ then
        if devModal_:IsOpen() then devModal_:Close() end
    end
    devModal_ = nil
    if debugPanel_ then
        if debugPanel_:IsOpen() then debugPanel_:Close() end
    end
    debugPanel_ = nil
    if confirmModal_ then
        if confirmModal_:IsOpen() then confirmModal_:Close() end
    end
    confirmModal_ = nil
    if careerModal_ then
        if careerModal_:IsOpen() then careerModal_:Close() end
    end
    careerModal_ = nil
    if landscapeTipModal_ then
        if landscapeTipModal_:IsOpen() then landscapeTipModal_:Close() end
    end
    landscapeTipModal_ = nil
    if updateModal_ then
        if updateModal_:IsOpen() then updateModal_:Close() end
    end
    updateModal_ = nil
    TitleScreen._landscapeTipDelay = nil
    -- 资源管理器清理
    ResourceManager.Cleanup()
    resManagerModal_ = nil
    resManagerBtn_ = nil
    -- 禁用 NanoVG 渲染，防止切换时闪烁
    if bgWidget_ then bgWidget_:SetEnabled(false) end
    bgWidget_ = nil
    bgImageWidget_ = nil
    if UIEditOverlay.IsOpen() then UIEditOverlay.Close() end
    menuItems_ = {}
    titleLabel_ = nil
    root_ = nil
end

return TitleScreen

