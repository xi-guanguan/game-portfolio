-- ============================================================================
-- 节拍前夜 (Beat Eve) - 主入口
-- Roguelike 节拍对战游戏
-- Phase 2: 立绘/音频/地图/视觉反馈
-- ============================================================================

local UI = require("urhox-libs/UI")
local i18n = require("i18n.init")
i18n.Init("zh")
T = i18n.T  -- 全局快捷方式（必须在其他模块 require 之前设置）
local ScreenManager = require("core.ScreenManager")
local GameRun = require("core.GameRun")
local EventBus = require("core.EventBus")
local AudioManager = require("core.AudioManager")
local Settings = require("core.Settings")
local DataOverride = require("core.DataOverride")
local GM = require("core.GM")
local PerfMonitor = require("widgets.PerfMonitor")
local ScreenTransition = require("core.ScreenTransition")

-- 屏幕模块
local LoadingScreen = require("screens.LoadingScreen")
local TitleScreen = require("screens.TitleScreen")
local MapScreen = require("screens.MapScreen")
local CodexScreen = require("screens.CodexScreen")
local RestScreen = require("screens.RestScreen")
local RewardScreen = require("screens.RewardScreen")
local ShopScreen = require("screens.ShopScreen")
local EventScreen = require("screens.EventScreen")
local BattleScreenV2 = require("screens.BattleScreenV2")
local TutorialEventScreen = require("screens.TutorialEventScreen")

-- 开发调试时改为 true，可看到启动期全部日志（含 Twemoji 无害报错）
local DEBUG_SHOW_ALL_STARTUP_LOGS = false

-- ============================================================================
-- 生命周期
-- ============================================================================

function Start()
    engine:SetMaxFps(0)  -- 解锁帧率上限（音游需要尽可能高的帧率）
    graphics.windowTitle = "节拍前夜 Beat Eve"

    -- 0. PC 窗口大小调整（仅桌面端）
    local platform = GetPlatform()
    if platform ~= "Android" and platform ~= "iOS" and platform ~= "Web" then
        local TARGET_W, TARGET_H = 1834, 930
        pcall(function()
            graphics:SetMode(TARGET_W, TARGET_H)
            local desktop = graphics:GetDesktopResolution(graphics:GetCurrentMonitor())
            local posX = math.max(0, math.floor((desktop.x - TARGET_W) / 2))
            local posY = math.max(0, math.floor((desktop.y - TARGET_H) / 2))
            graphics:SetWindowPosition(posX, posY)
        end)
    end

    -- 0.5 抑制 Twemoji 线程报错（引擎已知问题，无害但触发错误报告）
    -- 原理：引擎 NanoVG 渲染线程首次遇到 emoji 时调用 cache:GetResource 加载
    -- Twemoji.Mozilla.ttf，线程安全检查产生 ERROR 日志。报错无害（emoji 渲染正常），
    -- 但会被 TapTap Maker 错误报告捕获。触发时机不确定——取决于哪帧首次渲染含
    -- emoji 的文本（MapData 图标🎤🎹、LoadingScreen 音符♪♫、BattleUI 性别符号等），
    -- 属于竞态条件，有时出现有时不出现。
    -- 方案：启动前 10 秒设置 LOG_NONE 静默全部日志，覆盖 Loading→Title→首局完整流程。
    -- 代价：这 10 秒内其他错误也会被静默。启动期错误是确定性的，
    -- 开发阶段可将 DEBUG_SHOW_ALL_STARTUP_LOGS 设为 true 排查。
    if not DEBUG_SHOW_ALL_STARTUP_LOGS then
        twemojiOrigLogLevel_ = log:GetLevel()
        log:SetLevel(LOG_NONE)
    end

    -- 1. 初始化 UI 系统
    UI.Init({
        fonts = {
            { family = "sans", weights = {
                normal = "Fonts/AlibabaPuHuiTi-Regular.ttf",
            } },
            { family = "heiti", weights = {
                normal = "Fonts/SourceHanSansSC-Regular.otf",
            } },
            { family = "display", weights = {
                normal = "Fonts/SmileySans-Oblique.ttf",
            } },
            { family = "impact", weights = {
                normal = "Fonts/YouSheBiaoTiHei.ttf",
            } },
            { family = "fun", weights = {
                normal = "Fonts/ZhanKuKuaiLeTi.ttf",
            } },
            { family = "wenkai", weights = {
                normal = "Fonts/LXGWWenKai-Regular.ttf",
            } },

            { family = "serif", weights = {
                normal = "Fonts/SourceHanSerifSC-Regular.otf",
            } },
            { family = "fangsong", weights = {
                normal = "Fonts/ZhuqueFangsong-Regular.ttf",
            } },
        },
        designSize = 1080,
    })

    -- 1.5 Twemoji 预注册（主线程侧：缓存资源 + 注册 fallback）
    cache:GetResource("Font", "Fonts/Twemoji.Mozilla.ttf")
    local nvg = UI.GetNVGContext()
    if nvg then
        local twemojiId = nvgCreateFont(nvg, "__twemoji", "Fonts/Twemoji.Mozilla.ttf")
        if twemojiId >= 0 then
            local allFonts = {
                "sans", "sans-bold",
                "heiti", "heiti-bold",
                "display", "display-bold",
                "impact", "impact-bold",
                "fun", "fun-bold",
                "wenkai", "wenkai-bold",

                "serif", "serif-bold",
                "fangsong", "fangsong-bold",
            }
            for _, fontName in ipairs(allFonts) do
                nvgAddFallbackFont(nvg, fontName, "__twemoji")
            end
        end
    end

    -- 2. 初始化音频系统
    AudioManager.Init()

    -- 2.5 加载持久化设置（UI缩放、横屏提醒标记等）
    Settings.Load()

    -- 2.55 同步音频偏移到 AudioManager
    local offsetMs = Settings.GetAudioOffset()
    if offsetMs ~= 0 then
        AudioManager.SetAudioOffset(offsetMs / 1000)
    end

    -- 2.6 加载 Debug 数据覆盖（GM 专用）
    DataOverride.Init()

    -- 3. 注册所有屏幕
    ScreenManager.Register("loading", LoadingScreen)
    ScreenManager.Register("title", TitleScreen)
    ScreenManager.Register("map", MapScreen)
    ScreenManager.Register("codex", CodexScreen)
    ScreenManager.Register("rest", RestScreen)
    ScreenManager.Register("reward", RewardScreen)
    ScreenManager.Register("shop", ShopScreen)
    ScreenManager.Register("encounter", EventScreen)
    ScreenManager.Register("battle_v2", BattleScreenV2)
    ScreenManager.Register("tutorial_event", TutorialEventScreen)

    -- 4. 初始化运行数据
    GameRun.Init()

    -- 5. 初始化性能监控（所有用户可用，默认隐藏，F3/左上角4连点打开）
    PerfMonitor.Init()

    -- 5.5 初始化屏幕过渡动画（角落拉幕）
    ScreenTransition.Init()

    -- 6. 进入加载画面（DWP 模式：先加载资源，完成后自动切到标题画面）
    ScreenManager.Switch("loading")

    -- 7. 订阅事件
    SubscribeToEvent("Update", "HandleUpdate")

    print("=== 节拍前夜 Beat Eve - Phase 2 Started ===")
end

function Stop()
    AudioManager.Shutdown()
    EventBus.Clear()
    UI.Shutdown()
end

-- ============================================================================
-- 事件处理
-- ============================================================================

-- Twemoji 日志静默定时器（见 Start() §0.5 注释）
-- 10 秒：覆盖 Loading(~3s) + Title(~2s) + 首局 Map/Battle 首帧渲染
local twemojiSuppressTimer_ = 10.0
local twemojiOrigLogLevel_ = LOG_INFO

-- 墙钟 dt 修正：部分平台（iOS TapTap 小程序）eventData.TimeStep 可能被减半
-- 用 time:GetElapsedTime() 墙钟差值计算真实 dt，所有平台通用
local lastWallTime_ = 0

---@param eventType string
---@param eventData UpdateEventData
function HandleUpdate(eventType, eventData)
    -- 墙钟 dt：用引擎墙钟差值替代 eventData.TimeStep
    local wallNow = time:GetElapsedTime()
    local dt
    if lastWallTime_ > 0 then
        dt = wallNow - lastWallTime_
    else
        dt = eventData["TimeStep"]:GetFloat()
    end
    lastWallTime_ = wallNow
    -- 安全钳位：防止异常值（暂停恢复、tab切回等）
    if dt < 0 then dt = 0 end
    if dt > 0.1 then dt = 0.1 end

    -- Twemoji 日志静默定时器倒计时（见 Start() §0.5 注释）
    if twemojiSuppressTimer_ > 0 then
        twemojiSuppressTimer_ = twemojiSuppressTimer_ - dt
        if twemojiSuppressTimer_ <= 0 then
            log:SetLevel(twemojiOrigLogLevel_)
        end
    end

    AudioManager.UpdateSmooth(dt)
    ScreenManager.Update(dt)
    -- 技艺关键词浮窗位置跟踪（全局驱动，不能用独立 SubscribeToEvent，会覆盖 HandleUpdate）
    local SkillTermFloater = require("widgets.SkillTermFloater")
    SkillTermFloater.Update()
    PerfMonitor.Update(dt)

    -- PC: F3 切换性能 HUD（手机端通过设置界面开关）
    if PerfMonitor.IsInitialized() and input:GetKeyPress(KEY_F3) then
        PerfMonitor.SetHUDVisible(not PerfMonitor.IsHUDVisible())
    end
end
