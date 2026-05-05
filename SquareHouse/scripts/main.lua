-- ============================================================================
-- 《方格屋》—— 公益向多章节叙事闯关舒尔特方格游戏
-- 入口文件 + 状态机路由
-- ============================================================================

local UI = require("urhox-libs/UI")
local Video = require("urhox-libs/Video")
local Config = require("config")
local Grid = require("grid")
local Effects = require("effects")
local SaveSystem = require("save_system")
local GridTransition = require("grid_transition")
local PrologueVideo = require("prologue_video")
local VideoResolver = require("video_url_resolver")
local PlatformUtils = require("urhox-libs.Platform.PlatformUtils")

-- ============================================================================
-- 全局状态
-- ============================================================================
local uiRoot_ = nil
local currentState_ = Config.STATES.DISCLAIMER

-- 游戏进度
local currentChapter_ = 1
local currentSession_ = 1
local isFinale_ = false

-- 方格运行时数据
---@type table|nil
local gridData_ = nil
local cellWidgets_ = {}
local gridWidget_ = nil

-- 进度条
local drainValue_ = 1.0        -- 认知流失进度条，1.0=满，0=空
local drainSpeed_ = 0.02       -- 每秒流失速度
local drainPaused_ = false     -- combo 暂停流失
local drainPauseTimer_ = 0

-- combo
local comboCount_ = 0

-- 打字机
local typewriterText_ = {}     -- 当前要显示的文本行
local typewriterLine_ = 1      -- 当前行
local typewriterChar_ = 0      -- 当前字符位置
local typewriterTimer_ = 0     -- 计时器
local typewriterComplete_ = false
local typewriterBeepCount_ = 0 -- 文字音效节流计数（每2个有效字符响1次）
local storyPhase_ = "before"   -- "before" | "after"

-- 免责声明（点击推进 + 网格转场）
local DisclaimerToTitle  -- 前向声明，实现在 BuildDisclaimerUI 附近

-- NanoVG context（用于粒子渲染）
local nvgContext_ = nil

-- 立绘动画状态
local portraitPanel_ = nil      -- 立绘 UI.Panel 引用
local portraitOpacity_ = 0      -- 当前不透明度 (0-255)
local portraitTargetOpacity_ = 0 -- 目标不透明度
local portraitFadeSpeed_ = 400  -- 每秒变化量（255/0.6秒≈425）
local portraitShakeTimer_ = 0   -- 震动剩余时间
local portraitShakeIntensity_ = 8 -- 震动幅度(px)

-- 故事场景道具层（保温杯等，由指令控制显示/隐藏）
local propPanel_ = nil           -- 道具 UI.Panel 引用
local propOpacity_ = 0           -- 当前不透明度 (0-255)
local propTargetOpacity_ = 0     -- 目标不透明度
local propFadeSpeed_ = 400       -- 每秒变化量
local portraitBaseLeft_ = "24%" -- 基准left位置

-- 开发者模式
local isDevMode_ = false

-- 剧情回顾模式（通关后回看剧情，不推进存档）
local isStoryReview_ = false
local storyReviewOverlay_ = nil  -- 章节选择界面

-- 特殊模式状态快照（剧情回顾/Dev跳关/回访 进入前保存，退出时恢复）
local stateSnapshot_ = nil

-- 暂停菜单 / 存读档
local pauseMenuOpen_ = false
local pauseOverlay_ = nil        -- 暂停菜单覆盖层
local saveLoadMode_ = nil        -- nil / "save" / "load"
local saveLoadOverlay_ = nil     -- 存读档界面覆盖层
local menuButton_ = nil          -- 左上角菜单按钮
local hasSaveData_ = false       -- 是否有存档（标题页"继续"按钮）

-- 设置系统
local settingsOverlay_ = nil     -- 设置界面覆盖层
local bgmVolume_ = 70            -- BGM 音量（0-100），默认 70
local sfxVolume_ = 80            -- 音效音量（0-100），默认 80

-- 闪烁机制（Ch1 S3 flicker）
local flickerTimer_ = 0
local flickerActive_ = false

-- 干扰物机制（Ch2 S1 distractor / Ch2终幕 distractorFade）
local distractors_ = {}         -- 浮动干扰元素列表
local distractorWidgets_ = {}   -- 对应 UI 控件
local distractorContainer_ = nil

-- dynamicSwap 机制（Ch2 S2）
-- 无额外全局变量，在 HandleCellClick 中处理

-- wobbleSpread 机制（Ch2 S3）
local wobbleTimer_ = 0

-- colorFade 机制（Ch3 S2）
local colorFadeProgress_ = 0    -- 0=正常 → 1=完全褪色

-- blindPlay 机制（Ch3 S3）
local blindPlayTimer_ = 0       -- 5秒展示倒计时
local blindPlayRevealed_ = true -- 是否在展示阶段

-- colorRestore 机制（Ch3 终幕）
local colorRestoreProgress_ = 0 -- 0=全灰 → 1=全彩
local colorRestoreTotal_ = 0    -- 总格子数（用于计算每步恢复量）

-- 标题页视频
local titleVideoPlayer_ = nil   -- Video.VideoPlayer 实例
local titleTransitioning_ = false  -- 是否正在播放开门过渡
local titleVideoLoadTimer_ = -1    -- 视频加载超时计时器（-1=不计时）
local doorVideoTimer_ = -1         -- 开门视频超时计时器（-1=不计时）
local doorVideoStartFn_ = nil      -- 开门超时后的 fallback 回调
local titleVideoWorks_ = true      -- 标题页视频是否可用（独立判断）
local prologueVideoWorks_ = true   -- 序章视频是否可用（独立判断）


-- 手机 Web 检测（TapTap Maker 在手机上用 WebView，GetPlatform() 返回 "Web"）
-- 检测逻辑: Web平台 + 高DPR + 小屏幕 = 手机 Web
-- ⚠️ 必须用 AND（DPR>=2 且 逻辑宽度<600），不能用 OR！
--    Mac Retina DPR=2 但逻辑宽度 1440+，用 OR 会误判桌面为手机
local isMobileWeb_ = false
if PlatformUtils.IsWebPlatform() then
    local dpr = graphics:GetDPR()
    local logicalW = graphics:GetWidth() / dpr
    if dpr >= 2 and logicalW < 600 then
        isMobileWeb_ = true
        print("[Platform] Mobile Web detected: DPR=" .. dpr .. " logicalW=" .. math.floor(logicalW))
    else
        print("[Platform] Desktop Web: DPR=" .. dpr .. " logicalW=" .. math.floor(logicalW))
    end
end

--- 手机端 VideoPlayer.GetVideoWidth/Height 返回 0 的 workaround
--- 引擎 JS 层在 HTTPS 直链模式下可能无法获取视频原始尺寸，
--- 导致 widget.Render() 中跳过绘制 = 黑屏。用 textureWidth/Height 兜底。
---@param widget table Video.VideoPlayer widget
function PatchVideoSizeForMobile(widget)
    if not isMobileWeb_ or not widget or not widget.player_ then return end
    local p = widget.player_
    local origGetW = p.GetVideoWidth
    local origGetH = p.GetVideoHeight
    local tw = widget.props.textureWidth or 1920
    local th = widget.props.textureHeight or 1080
    p.GetVideoWidth = function(self)
        local w = origGetW(self)
        return (w and w > 0) and w or tw
    end
    p.GetVideoHeight = function(self)
        local h = origGetH(self)
        return (h and h > 0) and h or th
    end
end

-- 点击防抖（手机 WebView 一次触摸同时触发 Touch + 模拟 Mouse 事件，导致双击）
local CLICK_DEBOUNCE_SEC = 0.25   -- 250ms 内同一 key 的重复点击被忽略
local lastClickTimes_ = {}        -- { [key] = elapsedTime }

--- 获取可靠时间戳（os.clock() 在 WASM 中可能不走，用引擎时间替代）
local function getTime()
    return time:GetElapsedTime()
end

--- 点击防抖：返回 true 表示应忽略本次点击
---@param key string 防抖 key（同一按钮/区域用同一 key）
---@return boolean shouldIgnore
local function clickDebounce(key)
    local now = getTime()
    local last = lastClickTimes_[key]
    if last and (now - last) < CLICK_DEBOUNCE_SEC then
        return true  -- 忽略
    end
    lastClickTimes_[key] = now
    return false
end

-- 视频预加载（免责声明期间后台加载，消除后续卡顿）
local preloadTitlePlayer_ = nil     -- 预加载的标题循环视频 C++ 播放器
local preloadProloguePlayer_ = nil  -- 预加载的序幕A1视频 C++ 播放器
local preloadTitleDone_ = false     -- 标题视频预加载是否完成（成功或失败）
local preloadPrologueDone_ = false  -- 序幕视频预加载是否完成
local preloadAllDone_ = false       -- 所有预加载完成（可以点击继续）
local PRELOAD_TIMEOUT = 8.0         -- 预加载最大等待时间（秒）
local preloadTimer_ = 0             -- 预加载计时器

-- 二级预加载（标题页/游玩期间异步加载后续视频，手机端必须走 AsyncLoad+swap 路径）
local preloadDoorPlayer_ = nil      -- 预加载的开门过渡视频
local preloadDoorDone_ = false
local preloadB1Player_ = nil        -- 预加载的序幕B1视频（方格玩法期间加载）
local preloadB1Done_ = false

-- 据点 (HUB) 相关
local hubDay_ = 1                -- 当前天数（第几天营业）
local allChaptersComplete_ = false -- 所有章节是否已通关

-- 自由练习 (FREE_PLAY) 相关
local freePlayTimer_ = 0         -- 计时器（秒）
local freePlayRunning_ = false   -- 计时是否开始
local freePlayComplete_ = false  -- 本轮是否已完成
local freePlayGridData_ = nil    -- 方格数据
local freePlayCellWidgets_ = {}  -- 格子控件列表（Grid.CreateUI 返回）
local freePlayStarted_ = false   -- 是否已翻牌
local freePlayLeaderboard_ = {}  -- 排行榜缓存

-- ============================================================================
-- 音效 & BGM 系统
-- ============================================================================
local audioNode_ = nil           -- 音频播放节点
local bgmSource_ = nil           -- BGM SoundSource（循环播放）
local sfxSource_ = nil           -- 音效 SoundSource（一次性播放）
local currentBgmKey_ = nil       -- 当前播放的 BGM key

-- 预加载的 Sound 资源
local sounds_ = {}               -- { sfx_grid_tap = Sound, bgm_main = Sound, ... }

-- BGM 映射：章节 → BGM 文件
local BGM_MAP = {
    title      = "audio/bgm_main_theme.ogg",
    prologue   = "audio/bgm_main_theme.ogg",
    chapter1   = "audio/bgm_ch1_fading_memories.ogg",
    chapter2   = "audio/bgm_ch2_bouncing_light.ogg",
    chapter3   = "audio/bgm_ch3_gray_to_color.ogg",
    credits    = "audio/bgm_main_theme.ogg",
}

-- 音效文件映射
local SFX_FILES = {
    grid_tap    = "audio/sfx/sfx_grid_tap.ogg",
    correct     = "audio/sfx/sfx_correct.ogg",
    wrong       = "audio/sfx/sfx_wrong.ogg",
    combo       = "audio/sfx/sfx_combo.ogg",
    complete    = "audio/sfx/sfx_complete.ogg",
    page_turn   = "audio/sfx/sfx_page_turn.ogg",
    fail_gentle = "audio/sfx/sfx_fail_gentle.ogg",
    chapter_transition = "audio/sfx/sfx_chapter_transition.ogg",
    ui_click    = "ui/sounds/sfx_click_a.ogg",
    door_open   = "audio/sfx/sfx_door_open.ogg",
    text_beep   = "audio/sfx/sfx_text_beep.ogg",
}

-- ============================================================================
-- 生命周期
-- ============================================================================

function Start()
    graphics.windowTitle = Config.TITLE

    -- 检测开发者模式
    if clientCloud then
        local uid = tostring(clientCloud.userId or "")
        for _, devId in ipairs(Config.DEV_USER_IDS) do
            if uid == devId then
                isDevMode_ = true
                print("[DEV] 开发者模式已激活, uid=" .. uid)
                break
            end
        end
    end

    InitUI()
    Effects.Init()
    CreateGameContent()

    -- 在免责声明期间后台预加载关键视频（标题循环 + 序幕A1）
    StartVideoPreload()

    -- 初始化存档系统（异步，云端优先）
    SaveSystem.Init(function(hasExisting)
        hasSaveData_ = hasExisting
        print("[Save] 初始化完成, 有存档=" .. tostring(hasExisting))
        -- 存档加载完成后再显示标题页（确保"继续"按钮状态正确）
        SetState(Config.STATES.DISCLAIMER)
    end)

    SubscribeToEvent("Update", "HandleUpdate")
    SubscribeToEvent("KeyDown", "HandleKeyDown")

    print("=== " .. Config.TITLE .. " 启动 ===")
end

function Stop()
    UI.Shutdown()
end

function InitUI()
    UI.Init({
        fonts = {
            -- 正文/对话 — 寒蝉半圆体（默认字体族）
            { family = "sans", weights = {
                normal = "ui/fonts/chill_round_regular.otf",
                bold   = "ui/fonts/chill_round_bold.otf",
            }},
            -- 标题/冲击力 — 得意黑
            { family = "title", weights = {
                normal = "ui/fonts/smiley_sans_oblique.ttf",
            }},
            -- 可爱/手写场景 — 荆南麦圆体
            { family = "cute", weights = {
                normal = "ui/fonts/kn_maiyuan_regular.ttf",
            }},

        },
        scale = UI.Scale.DEFAULT,
    })
end

function CreateGameContent()
    -- 初始化随机种子
    math.randomseed(os.time())

    -- 初始化音频系统
    InitAudio()

    -- 提前初始化转场模块（在引擎完全就绪时创建 NanoVG context）
    GridTransition.Init()
end

-- ============================================================================
-- 音频系统
-- ============================================================================

function InitAudio()
    ---@type Scene
    local scene = scene_
    if not scene then
        -- 创建一个简单场景用于音频播放
        scene = Scene()
        scene_ = scene
        scene:CreateComponent("Octree")
    end

    audioNode_ = scene:CreateChild("AudioSystem")

    -- BGM 播放器（循环，音量较低）
    bgmSource_ = audioNode_:CreateComponent("SoundSource")
    bgmSource_.soundType = "Music"
    bgmSource_.gain = 0.35

    -- 预加载所有音效
    for key, path in pairs(SFX_FILES) do
        local snd = cache:GetResource("Sound", path)
        if snd then
            sounds_[key] = snd
            print("[Audio] 加载音效: " .. key)
        else
            print("[Audio] 警告: 音效未找到 " .. path)
        end
    end

    -- 预加载所有 BGM
    for key, path in pairs(BGM_MAP) do
        if not sounds_["bgm_" .. key] then
            local snd = cache:GetResource("Sound", path)
            if snd then
                snd.looped = true
                sounds_["bgm_" .. key] = snd
                print("[Audio] 加载BGM: " .. key)
            else
                print("[Audio] 警告: BGM未找到 " .. path)
            end
        end
    end

    print("[Audio] 音频系统初始化完成")

    -- 加载保存的音量设置
    LoadSettings()
    ApplyVolumeSettings()
end

--- 加载音量设置（从本地文件）
function LoadSettings()
    if fileSystem:FileExists("settings.json") then
        local file = File("settings.json", FILE_READ)
        if file:IsOpen() then
            ---@diagnostic disable-next-line: undefined-global
            local ok, data = pcall(cjson.decode, file:ReadString())
            file:Close()
            if ok and data then
                bgmVolume_ = data.bgm or 70
                sfxVolume_ = data.sfx or 80
                print("[Settings] 加载音量设置: BGM=" .. bgmVolume_ .. " SFX=" .. sfxVolume_)
            end
        end
    end
end

--- 保存音量设置（到本地文件）
function SaveSettings()
    local file = File("settings.json", FILE_WRITE)
    if file:IsOpen() then
        ---@diagnostic disable-next-line: undefined-global
        file:WriteString(cjson.encode({ bgm = bgmVolume_, sfx = sfxVolume_ }))
        file:Close()
        print("[Settings] 保存音量设置: BGM=" .. bgmVolume_ .. " SFX=" .. sfxVolume_)
    end
end

--- 应用音量设置到引擎
function ApplyVolumeSettings()
    audio:SetMasterGain(SOUND_MUSIC, bgmVolume_ / 100)
    audio:SetMasterGain(SOUND_EFFECT, sfxVolume_ / 100)
end

--- 播放一次性音效
---@param sfxKey string 音效键名（对应 SFX_FILES 的 key）
---@param gain? number 音量（0-1，默认 0.6）
function PlaySFX(sfxKey, gain)
    local snd = sounds_[sfxKey]
    if not snd or not audioNode_ then return end

    -- 为每个音效创建独立的 SoundSource 以支持重叠播放
    local src = audioNode_:CreateComponent("SoundSource")
    src.soundType = "Effect"
    src.gain = gain or 0.6
    src.autoRemoveMode = REMOVE_COMPONENT
    src:Play(snd)
end

--- 切换 BGM（如果已经在播放同一首则不切换）
---@param bgmKey string BGM 键名（对应 BGM_MAP 的 key）
function PlayBGM(bgmKey)
    if currentBgmKey_ == bgmKey then return end
    currentBgmKey_ = bgmKey

    local snd = sounds_["bgm_" .. bgmKey]
    if snd and bgmSource_ then
        bgmSource_:Play(snd)
        print("[Audio] 切换BGM: " .. bgmKey)
    end
end

--- 停止 BGM
function StopBGM()
    if bgmSource_ then
        bgmSource_:Stop()
    end
    currentBgmKey_ = nil
end

--- BGM 淡出状态
local bgmFade_ = nil  -- { duration, elapsed, startGain, onDone }

--- 开始 BGM 淡出
---@param duration number 淡出时长（秒）
---@param onDone? function 淡出完毕回调
function FadeBGMOut(duration, onDone)
    if not bgmSource_ then
        if onDone then onDone() end
        return
    end
    bgmFade_ = {
        duration = duration,
        elapsed = 0,
        startGain = bgmSource_.gain,
        onDone = onDone,
    }
end

--- 每帧驱动 BGM 淡出（在 HandleUpdate 中调用）
function UpdateBGMFade(dt)
    if not bgmFade_ then return end
    bgmFade_.elapsed = bgmFade_.elapsed + dt
    local t = math.min(bgmFade_.elapsed / bgmFade_.duration, 1.0)
    if bgmSource_ then
        bgmSource_.gain = bgmFade_.startGain * (1.0 - t)
    end
    if t >= 1.0 then
        StopBGM()
        -- 恢复默认音量以便下次播放
        if bgmSource_ then bgmSource_.gain = 0.35 end
        local cb = bgmFade_.onDone
        bgmFade_ = nil
        if cb then cb() end
    end
end

--- 根据当前章节获取 BGM key
---@param chapterIndex number
---@return string
function GetBGMKeyForChapter(chapterIndex)
    local chapter = Config.CHAPTERS[chapterIndex]
    if not chapter then return "title" end
    local theme = chapter.theme
    if theme == "prologue" then return "prologue"
    elseif theme == "alzheimer" then return "chapter1"
    elseif theme == "adhd" then return "chapter2"
    elseif theme == "depression" then return "chapter3"
    else return "title"
    end
end

-- ============================================================================
-- 状态机
-- ============================================================================

--- 进入特殊模式前保存游戏状态快照（已在保护中则跳过，防止嵌套覆盖）
local function EnterSandboxMode()
    if SaveSystem.IsProtected() then return end  -- 已在特殊模式中（如 Dev 跳关中再跳关）
    stateSnapshot_ = {
        chapter = currentChapter_,
        session = currentSession_,
        isFinale = isFinale_,
        storyPhase = storyPhase_,
        hubDay = hubDay_,
        allChaptersComplete = allChaptersComplete_,
    }
    SaveSystem.SetProtected(true)
    print("[Sandbox] 快照已保存: Ch" .. currentChapter_ .. " S" .. currentSession_)
end

--- 退出特殊模式，恢复游戏状态快照
local function ExitSandboxMode()
    if not stateSnapshot_ then
        SaveSystem.SetProtected(false)
        return
    end
    currentChapter_ = stateSnapshot_.chapter
    currentSession_ = stateSnapshot_.session
    isFinale_ = stateSnapshot_.isFinale
    storyPhase_ = stateSnapshot_.storyPhase
    hubDay_ = stateSnapshot_.hubDay
    allChaptersComplete_ = stateSnapshot_.allChaptersComplete
    stateSnapshot_ = nil
    SaveSystem.SetProtected(false)
    print("[Sandbox] 快照已恢复: Ch" .. currentChapter_ .. " S" .. currentSession_)
end

function SetState(newState)
    -- 返回 HUB 或标题页时，自动退出特殊模式并恢复快照
    if (newState == Config.STATES.HUB or newState == Config.STATES.TITLE)
        and SaveSystem.IsProtected() then
        local wasReview = isStoryReview_
        isStoryReview_ = false
        ExitSandboxMode()
        RestoreRevisitStories()
    end

    print("[State] " .. (currentState_ or "nil") .. " -> " .. newState)
    currentState_ = newState
    Effects.Clear()

    -- 清空点击防抖（状态切换后旧的 debounce key 不应残留）
    lastClickTimes_ = {}

    -- 关闭暂停菜单 / 存读档覆盖层
    pauseMenuOpen_ = false
    if pauseOverlay_ then pauseOverlay_:Destroy(); pauseOverlay_ = nil end
    if saveLoadOverlay_ then saveLoadOverlay_:Destroy(); saveLoadOverlay_ = nil end
    saveLoadMode_ = nil
    if menuButton_ then menuButton_:Destroy(); menuButton_ = nil end

    -- 清除标题页视频引用
    titleVideoPlayer_ = nil
    titleTransitioning_ = false
    titleVideoLoadTimer_ = -1
    doorVideoTimer_ = -1
    doorVideoStartFn_ = nil
    -- 离开标题页时释放开门视频预加载（如果还没用掉）
    if preloadDoorPlayer_ then
        preloadDoorPlayer_:Stop()
        preloadDoorPlayer_ = nil
    end

    -- 清除旧 UI
    if uiRoot_ then
        uiRoot_:Destroy()
        uiRoot_ = nil
    end

    -- BGM 自动切换
    if newState == Config.STATES.TITLE then
        PlayBGM("title")
    elseif newState == Config.STATES.HUB then
        PlayBGM("title")
    elseif newState == Config.STATES.STORY or newState == Config.STATES.PLAYING then
        PlayBGM(GetBGMKeyForChapter(currentChapter_))
    elseif newState == Config.STATES.CHAPTER_END then
        PlaySFX("chapter_transition", 0.5)
    elseif newState == Config.STATES.CREDITS then
        PlayBGM("credits")
    elseif newState == Config.STATES.FREE_PLAY then
        -- 自由练习沿用据点 BGM
    end

    -- 根据状态创建新 UI
    if newState == Config.STATES.DISCLAIMER then
        BuildDisclaimerUI()
    elseif newState == Config.STATES.TITLE then
        BuildTitleUI()
    elseif newState == Config.STATES.HUB then
        BuildHubUI()
    elseif newState == Config.STATES.STORY then
        BuildStoryUI()
    elseif newState == Config.STATES.PLAYING then
        BuildPlayingUI()
    elseif newState == Config.STATES.FREE_PLAY then
        BuildFreePlayUI()
    elseif newState == Config.STATES.CHAPTER_END then
        BuildChapterEndUI()
    elseif newState == Config.STATES.CREDITS then
        BuildCreditsUI()
    end
end

-- ============================================================================
-- 帧更新
-- ============================================================================

---@param eventType string
---@param eventData UpdateEventData
function HandleUpdate(eventType, eventData)
    local dt = eventData["TimeStep"]:GetFloat()

    -- BGM 淡出驱动
    UpdateBGMFade(dt)

    -- 网格翻转转场（渲染由独立 NanoVGRender 事件驱动）
    GridTransition.Update(dt)

    -- 存档系统帧更新（防抖+定时存档）
    SaveSystem.Update(dt)


    -- 标题页视频加载超时检测（3秒未就绪则 fallback 到静态图）
    if titleVideoLoadTimer_ >= 0 then
        titleVideoLoadTimer_ = titleVideoLoadTimer_ + dt
        if titleVideoLoadTimer_ > 3.0 then
            titleVideoLoadTimer_ = -1
            titleVideoWorks_ = false
            print("[Title] 视频加载超时(3s)，fallback 到静态图片")

            titleVideoPlayer_ = nil
            -- 重建标题页 UI（会走 else 分支）
            if currentState_ == Config.STATES.TITLE then
                if uiRoot_ then uiRoot_:Destroy(); uiRoot_ = nil end
                BuildTitleUI()
            end
        end
    end

    -- 开门视频超时检测（5秒未播完则强制网格转场）
    if doorVideoTimer_ >= 0 then
        doorVideoTimer_ = doorVideoTimer_ + dt
        if doorVideoTimer_ > 5.0 then
            doorVideoTimer_ = -1
            print("[Title] 开门视频超时(5s)，强制网格转场")
            local fn = doorVideoStartFn_
            doorVideoStartFn_ = nil
            titleVideoPlayer_ = nil
            titleVideoWorks_ = false
            if fn then
                GridTransition.Start({
                    colorA = { 255, 255, 255, 255 },
                    colorB = { 0, 0, 0, 255 },
                    onMiddle = function() fn() end,
                    onComplete = function()
                        titleTransitioning_ = false
                    end,
                })
            end
        end
    end

    -- 序幕视频系统帧更新
    PrologueVideo.Update(dt)

    -- ── 二级预加载驱动（开门视频 + 序幕B1，手机端需要 AsyncLoad+swap） ──
    if isMobileWeb_ then
        if preloadDoorPlayer_ and not preloadDoorDone_ then
            preloadDoorPlayer_:Update()
            -- 轮询兜底
            if not preloadDoorPlayer_:IsAsyncLoading() then
                preloadDoorDone_ = true
                if preloadDoorPlayer_:IsReady() then
                    print("[Preload] 开门视频就绪(轮询)")
                else
                    preloadDoorPlayer_ = nil
                end
            end
        end
        if preloadB1Player_ and not preloadB1Done_ then
            preloadB1Player_:Update()
            if not preloadB1Player_:IsAsyncLoading() then
                preloadB1Done_ = true
                if preloadB1Player_:IsReady() then
                    print("[Preload] 序幕B1视频就绪(轮询)")
                else
                    preloadB1Player_ = nil
                end
            end
        end
    end

    if currentState_ == Config.STATES.DISCLAIMER then
        UpdateDisclaimer(dt)
    elseif currentState_ == Config.STATES.STORY then
        -- 序幕视频模式下打字机由 PrologueVideo 驱动
        if not PrologueVideo.IsActive() then
            UpdateTypewriter(dt)
        end
        -- 立绘动画（淡入淡出 + 震动）
        UpdatePortraitAnimation(dt)
    elseif currentState_ == Config.STATES.PLAYING then
        UpdatePlaying(dt)
    elseif currentState_ == Config.STATES.FREE_PLAY then
        UpdateFreePlay(dt)
    end

    Effects.Update(dt)
end

---@param eventType string
---@param eventData KeyDownEventData
function HandleKeyDown(eventType, eventData)
    local key = eventData["Key"]:GetInt()

    if key == KEY_ESCAPE then
        -- 设置界面打开时：关闭设置
        if settingsOverlay_ then
            CloseSettingsUI()
            return
        end
        -- 存读档界面打开时：关闭存读档回到暂停菜单
        if saveLoadOverlay_ then
            CloseSaveLoadUI()
            return
        end
        -- 暂停菜单打开时：关闭暂停菜单
        if pauseMenuOpen_ then
            ClosePauseMenu()
            return
        end
        -- 游戏中（STORY / PLAYING）：打开暂停菜单
        if currentState_ == Config.STATES.STORY or currentState_ == Config.STATES.PLAYING then
            OpenPauseMenu()
            return
        end
    end

    if currentState_ == Config.STATES.DISCLAIMER then
        -- 任意键跳过免责声明（网格转场）
        DisclaimerToTitle()
    elseif currentState_ == Config.STATES.STORY then
        -- 暂停时不响应推进
        if pauseMenuOpen_ then return end
        -- 序幕视频模式：键盘只在暂停最后一行时响应
        if PrologueVideo.IsActive() then
            if PrologueVideo.IsPausedAtLastLine() then
                if key == KEY_SPACE or key == KEY_RETURN then
                    PrologueVideo.HandleClick()
                end
            end
            return
        end
        -- 空格/回车：ADV 模式推进（与点击对话框行为一致）
        if key == KEY_SPACE or key == KEY_RETURN then
            HandleStoryClick()
        end
    end
end

-- ============================================================================
-- 视频预加载（免责声明期间后台加载）
-- ============================================================================

--- 免责声明：呼吸闪烁计时器（前置声明，供 CheckPreloadComplete 引用）
local disclaimerBreathTimer_ = 0
---@type Widget|nil
local disclaimerContinueLabel_ = nil

--- 检查预加载是否全部完成
local function CheckPreloadComplete()
    if preloadTitleDone_ and preloadPrologueDone_ then
        preloadAllDone_ = true
        print("[Preload] 全部完成")

    end
end

--- 实际执行视频预加载（在 CDN 探测完成后调用）
local function DoVideoPreload()
    local titleUrl = VideoResolver.resolve(Config.TITLE_VIDEO_LOOP)
    local prologueUrl = VideoResolver.resolve("video/prologue_a1.mp4")
    print("[Preload] 使用URL: title=" .. titleUrl)
    print("[Preload] 使用URL: prologue=" .. prologueUrl)

    -- 预加载标题循环视频
    preloadTitlePlayer_ = VideoPlayer:new()
    preloadTitlePlayer_:SetMuted(true)
    preloadTitlePlayer_:AsyncLoad(titleUrl, 1080, 1920, function(result)
        preloadTitleDone_ = true
        if result == 0 then
            -- 预热解码器首帧
            preloadTitlePlayer_:Play()
            preloadTitlePlayer_:Pause()
            print("[Preload] 标题视频就绪")
        else
            print("[Preload] 标题视频加载失败(result=" .. result .. ") → 将使用静态图片")
            preloadTitlePlayer_ = nil
            titleVideoWorks_ = false
        end
        CheckPreloadComplete()
    end)

    -- 预加载序幕第一段视频
    preloadProloguePlayer_ = VideoPlayer:new()
    preloadProloguePlayer_:SetMuted(true)
    preloadProloguePlayer_:AsyncLoad(prologueUrl, 1080, 1920, function(result)
        preloadPrologueDone_ = true
        if result == 0 then
            preloadProloguePlayer_:Play()
            preloadProloguePlayer_:Pause()
            print("[Preload] 序幕A1视频就绪")
        else
            print("[Preload] 序幕A1视频加载失败(result=" .. result .. ") → 将使用ADV文字模式")
            preloadProloguePlayer_ = nil
            prologueVideoWorks_ = false
        end
        CheckPreloadComplete()
    end)
end

--- 在免责声明期间后台预加载关键视频
function StartVideoPreload()
    if not VideoPlayer then
        preloadAllDone_ = true
        preloadTitleDone_ = true
        preloadPrologueDone_ = true
        print("[Preload] 非WASM平台，跳过预加载")
        return
    end

    -- v0.9.56: 手机端使用 CDN HTTPS 直链
    -- 引擎更新后手机端改用 HTTPS 直链（不再走 blob URL），
    -- 但引擎默认域名 games.tapapps.cn 返回 302 重定向（不可用），
    -- 正确 CDN: tapcode-sce.spark.xd.com/src/{project_id}/assets/
    -- （与 engine-res/official-res 同域，已验证可直接访问 video/mp4）
    if isMobileWeb_ then
        local cdnBase = "https://tapcode-sce.spark.xd.com/src/p_8xed/assets/"
        VideoResolver.setBaseUrl(cdnBase)
        print("[Preload] 手机Web: CDN直链模式 → " .. cdnBase)
    end

    preloadTimer_ = 0
    print("[Preload] 开始预加载视频")

    -- 桌面端: startProbe 返回 false，resolve() 返回虚拟路径 → blob URL（正常工作）
    -- 手机端: 已在上方 setBaseUrl，resolve() 返回 HTTPS 直链 → 绕过 blob URL
    VideoResolver.startProbe(function(success)
        if success then
            print("[Preload] CDN探测成功（补充确认）")
        end
        DoVideoPreload()
    end)
end

-- ============================================================================
-- 免责声明
-- ============================================================================

--- 免责声明 → 标题页的网格转场（防重复触发）
local disclaimerTransitioning_ = false
DisclaimerToTitle = function()
    if disclaimerTransitioning_ then return end
    -- 最短展示时间（确保用户至少看到免责声明）
    if disclaimerBreathTimer_ < 1.5 then return end
    -- 预加载未完成 → 用户主动跳过等待，放弃视频
    if not preloadAllDone_ then
        print("[Preload] 用户跳过等待，放弃视频预加载")
        preloadAllDone_ = true
        if not preloadTitleDone_ then
            preloadTitleDone_ = true
            preloadTitlePlayer_ = nil
            titleVideoWorks_ = false
        end
        if not preloadPrologueDone_ then
            preloadPrologueDone_ = true
            preloadProloguePlayer_ = nil
            prologueVideoWorks_ = false
        end
    end
    disclaimerTransitioning_ = true
    PlaySFX("ui_click", 0.3)
    GridTransition.Start({
        colorA = { 0, 0, 0, 255 },
        colorB = { 0, 0, 0, 255 },
        onMiddle = function()
            SetState(Config.STATES.TITLE)
        end,
        onComplete = function()
            disclaimerTransitioning_ = false
        end,
    })
end

function BuildDisclaimerUI()
    disclaimerTransitioning_ = false
    disclaimerBreathTimer_ = 0

    -- 底部提示：始终显示"点击任意位置继续"（1.5s 后开始呼吸动画）
    disclaimerContinueLabel_ = UI.Label {
        text = "点击任意位置继续",
        fontSize = 11,
        fontColor = { 160, 150, 135, 0 },  -- 初始透明，1.5s 后渐显
        textAlign = "center",
        width = "100%",
    }

    -- 加载进度条（纯信息展示，不阻塞用户操作）
    local showBar = not preloadAllDone_
    local progressBarFill = UI.Panel {
        id = "preloadProgressFill",
        width = "0%",
        height = "100%",
        borderRadius = 2,
        backgroundColor = { 210, 160, 60, 180 },
    }
    local progressBar = UI.Panel {
        id = "preloadProgressBar",
        width = "40%",
        height = 3,
        borderRadius = 2,
        backgroundColor = { 160, 150, 135, showBar and 40 or 0 },
        marginTop = 12,
        marginBottom = 4,
        alignSelf = "center",
        children = { progressBarFill },
    }

    uiRoot_ = UI.Panel {
        width = "100%", height = "100%",
        backgroundColor = { 32, 30, 28, 255 },
        justifyContent = "center",
        alignItems = "center",
        padding = 32,
        onClick = function()
            if clickDebounce("disclaimer") then return end
            DisclaimerToTitle()
        end,
        children = {
            -- 免责声明标题
            UI.Label {
                text = "免责声明",
                fontSize = 14,
                fontColor = { 210, 160, 60, 255 },
                textAlign = "center",
                marginBottom = 20,
            },

            -- 声明正文
            UI.Label {
                text = "本游戏为公益科普作品\n"
                    .. "旨在帮助公众了解认知与心理健康\n"
                    .. "\n"
                    .. "训练环节基于注意力科学原理设计\n"
                    .. "不构成医疗建议，不宣称诊断或治疗效果\n"
                    .. "\n"
                    .. "如有疑虑，请咨询专业医疗机构",
                fontSize = 12,
                fontColor = { 190, 185, 175, 220 },
                textAlign = "center",
                whiteSpace = "normal",
                lineHeight = 1.9,
                width = "80%",
            },

            -- 底部分隔
            UI.Panel {
                width = 24, height = 1,
                backgroundColor = { 160, 150, 135, 50 },
                borderRadius = 1,
                marginTop = 28, marginBottom = 16,
            },

            -- 加载进度条
            progressBar,

            -- 呼吸提示 / 加载状态
            disclaimerContinueLabel_,
        },
    }
    UI.SetRoot(uiRoot_)
end

function UpdateDisclaimer(dt)
    disclaimerBreathTimer_ = disclaimerBreathTimer_ + dt

    -- ── 后台预加载驱动（纯后台，不阻塞用户） ──
    if not preloadAllDone_ then
        -- 驱动预加载播放器（让 AsyncLoad 回调触发）
        if preloadTitlePlayer_ and not preloadTitleDone_ then
            preloadTitlePlayer_:Update()
        end
        if preloadProloguePlayer_ and not preloadPrologueDone_ then
            preloadProloguePlayer_:Update()
        end

        -- 轮询兜底：某些手机浏览器 AsyncLoad 回调不触发
        if not preloadTitleDone_ and preloadTitlePlayer_ then
            if not preloadTitlePlayer_:IsAsyncLoading() then
                preloadTitleDone_ = true
                if preloadTitlePlayer_:IsReady() then
                    print("[Preload] 标题视频就绪(轮询)")
                else
                    print("[Preload] 标题视频不可用(轮询) → fallback")
                    preloadTitlePlayer_ = nil
                    titleVideoWorks_ = false
                end
                CheckPreloadComplete()
            end
        end
        if not preloadPrologueDone_ and preloadProloguePlayer_ then
            if not preloadProloguePlayer_:IsAsyncLoading() then
                preloadPrologueDone_ = true
                if preloadProloguePlayer_:IsReady() then
                    print("[Preload] 序幕A1视频就绪(轮询)")
                else
                    print("[Preload] 序幕A1视频不可用(轮询) → fallback")
                    preloadProloguePlayer_ = nil
                    prologueVideoWorks_ = false
                end
                CheckPreloadComplete()
            end
        end

        -- 超时兜底（清理资源，标记完成）
        preloadTimer_ = preloadTimer_ + dt
        if preloadTimer_ > PRELOAD_TIMEOUT then
            print("[Preload] 超时(" .. PRELOAD_TIMEOUT .. "s)")
            if not preloadTitleDone_ then
                preloadTitleDone_ = true
                preloadTitlePlayer_ = nil
                titleVideoWorks_ = false
            end
            if not preloadPrologueDone_ then
                preloadPrologueDone_ = true
                preloadProloguePlayer_ = nil
                prologueVideoWorks_ = false
            end
            preloadAllDone_ = true
        end

        -- 更新进度条（纯展示）
        local doneCount = (preloadTitleDone_ and 1 or 0) + (preloadPrologueDone_ and 1 or 0)
        local progressPct = math.floor(doneCount / 2 * 100)
        local fill = uiRoot_ and uiRoot_:FindById("preloadProgressFill")
        if fill then
            fill:SetStyle({ width = progressPct .. "%" })
        end
        -- 预加载全部完成 → 隐藏进度条
        if preloadAllDone_ then
            local bar = uiRoot_ and uiRoot_:FindById("preloadProgressBar")
            if bar then bar:SetStyle({ backgroundColor = { 0, 0, 0, 0 } }) end
        end
    end

    -- ── 呼吸闪烁动画（1.5s 后开始，不依赖预加载状态） ──
    if disclaimerContinueLabel_ and disclaimerBreathTimer_ > 1.5 then
        local t = disclaimerBreathTimer_ - 1.5
        local alpha = 80 + 120 * (0.5 + 0.5 * math.sin(t * math.pi))
        disclaimerContinueLabel_:SetFontColor({ 160, 150, 135, math.floor(alpha) })
    end

    -- ── 点击/触摸 → 进入标题页（DisclaimerToTitle 内检查 1.5s 最短展示） ──
    if input:GetMouseButtonPress(MOUSEB_LEFT) then
        DisclaimerToTitle()
    end
    -- 触摸支持
    if input.numTouches > 0 then
        local touch = input:GetTouch(0)
        if touch and touch.pressure > 0 then
            DisclaimerToTitle()
        end
    end
end

-- ============================================================================
-- 标题画面
-- ============================================================================

--- 标题页开门过渡：切换到开门视频 → 播完进入游戏
---@param startGameFn function 进入游戏的函数
function TitleStartDoorTransition(startGameFn)
    if titleTransitioning_ then return end
    titleTransitioning_ = true

    -- BGM 淡出（2秒内渐弱到静音）
    FadeBGMOut(2.0)
    -- 播放开门音效
    PlaySFX("door_open", 0.6)

    if titleVideoPlayer_ and Video.isSupported and titleVideoWorks_ then
        -- 隐藏 UI 叠加层（标题/按钮淡出）
        local overlay = uiRoot_ and uiRoot_:FindById("titleOverlay")
        if overlay then overlay:SetVisible(false) end

        -- 切换到开门过渡视频
        titleVideoPlayer_.props.loop = false
        if preloadDoorPlayer_ and titleVideoPlayer_.player_ then
            -- 手机端：使用预加载 swap（同步 Load 在手机端会黑屏）
            local oldPlayer = titleVideoPlayer_.player_
            oldPlayer:Stop()
            titleVideoPlayer_.player_ = preloadDoorPlayer_
            titleVideoPlayer_.nvgImageHandle_ = nil
            titleVideoPlayer_.player_:SetLoop(false)
            titleVideoPlayer_.player_:SetMuted(true)
            titleVideoPlayer_.player_:Play()
            PatchVideoSizeForMobile(titleVideoPlayer_)
            titleVideoPlayer_:SetState({ ready = true })
            preloadDoorPlayer_ = nil
            print("[Title] 开门视频使用预加载播放器")
        else
            -- 桌面端或预加载未就绪：走原有 SetSrc 路径
            titleVideoPlayer_:SetSrc(VideoResolver.resolve(Config.TITLE_VIDEO_DOOR))
            titleVideoPlayer_:Play()
        end

        -- 启动开门视频超时保护（5秒内 onEnded 必须触发）
        doorVideoTimer_ = 0
        doorVideoStartFn_ = startGameFn

        -- 保存回调，onEnded 时触发网格翻转转场
        titleVideoPlayer_.props.onEnded = function(self)
            -- 防止与超时 handler 双重触发
            if doorVideoTimer_ < 0 and doorVideoStartFn_ == nil then
                print("[Title] 开门视频播完，但超时已触发过，跳过")
                return
            end
            doorVideoTimer_ = -1  -- 正常播完，停止超时计时
            doorVideoStartFn_ = nil
            print("[Title] 开门视频播完，启动网格转场")
            titleVideoPlayer_ = nil
            GridTransition.Start({
                colorA = { 255, 255, 255, 255 },  -- 白（承接视频结尾的白光）
                colorB = { 0, 0, 0, 255 },        -- 黑
                onMiddle = function()
                    -- 全黑时切换游戏状态（用户看不到切换过程）
                    startGameFn()
                end,
                onComplete = function()
                    -- 转场结束，恢复操作
                    titleTransitioning_ = false
                    print("[Title] 网格转场完毕")
                end,
            })
        end
    else
        -- 无视频支持，直接用网格转场
        GridTransition.Start({
            colorA = { 255, 255, 255, 255 },
            colorB = { 0, 0, 0, 255 },
            onMiddle = function()
                startGameFn()
            end,
            onComplete = function()
                titleTransitioning_ = false
            end,
        })
    end
end

function BuildTitleUI()
    local btn = Config.UI.btnPrimary
    local btn2 = Config.UI.btnSecondary
    titleTransitioning_ = false

    -- 进入新游戏的通用函数
    local function startNewGame()
        SaveSystem.NewGame()
        currentChapter_ = 1
        currentSession_ = 1
        isFinale_ = false
        storyPhase_ = "before"
        hubDay_ = 1
        allChaptersComplete_ = false
        SaveSystem.UpdateProgress({
            chapter = 1, session = 1,
            isFinale = false, storyPhase = "before", storyLineIndex = 1,
        })
        SaveSystem.AutoSave(Config)
        SetState(Config.STATES.HUB)
    end

    -- 构建按钮列表
    local titleButtons = {}

    -- 标题页纯文字按钮（融入背景 + hover 高亮）
    local function makeTitleTextBtn(text, onClick, isPrimary)
        local normalAlpha = isPrimary and 240 or 150
        local hoverAlpha  = 255
        local label = UI.Label {
            text = text,
            fontSize = isPrimary and 18 or 15,
            fontFamily = "cute",
            fontWeight = isPrimary and "bold" or "normal",
            fontColor = isPrimary and { 255, 255, 255, normalAlpha } or { 255, 255, 255, normalAlpha },
            pointerEvents = "auto",
            textAlign = "center",
            paddingVertical = 10,
            paddingHorizontal = 16,
            onClick = function()
                if clickDebounce("title_" .. text) then return end
                PlaySFX("ui_click", 0.4)
                onClick()
            end,
            onPointerEnter = function(_, self)
                self:SetFontColor({ 255, 245, 220, hoverAlpha })
            end,
            onPointerLeave = function(_, self)
                self:SetFontColor({ 255, 255, 255, normalAlpha })
            end,
        }
        return label
    end

    if hasSaveData_ then
        titleButtons[#titleButtons + 1] = makeTitleTextBtn("继续游戏", function()
            TitleStartDoorTransition(function() RestoreFromSave() end)
        end, true)
        titleButtons[#titleButtons + 1] = makeTitleTextBtn("新游戏", function()
            TitleStartDoorTransition(startNewGame)
        end, false)
    else
        titleButtons[#titleButtons + 1] = makeTitleTextBtn("推开门", function()
            TitleStartDoorTransition(startNewGame)
        end, true)
    end

    -- 设置按钮（与"继续游戏"/"新游戏"同格式）
    titleButtons[#titleButtons + 1] = makeTitleTextBtn("设置", function()
        OpenSettingsUI()
    end, false)

    -- 标题/按钮叠加层（浮在视频上方）
    -- 布局：上方留给牌匾 → 装饰线分隔 → 门区域放副标题和按钮
    -- 用 table.insert 构建 children，避免 table.unpack 不在末尾丢元素
    local overlayChildren = {}
    -- 上方留白给牌匾（约占 35%，比之前少 → 副标题上移）
    table.insert(overlayChildren, UI.Panel { flex = 35 })

    -- 装饰线 —— 牌匾与门的分界
    table.insert(overlayChildren, UI.Panel {
        flexDirection = "row",
        alignItems = "center",
        justifyContent = "center",
        width = "70%",
        gap = 12,
        children = {
            UI.Panel { flex = 1, height = 1, backgroundColor = { 255, 255, 255, 80 } },
            UI.Label {
                text = Config.SUBTITLE,
                fontSize = 13,
                fontFamily = "title",
                fontColor = { 255, 255, 255, 160 },
                textAlign = "center",
            },
            UI.Panel { flex = 1, height = 1, backgroundColor = { 255, 255, 255, 80 } },
        },
    })

    -- 门区域：间距 + 按钮
    table.insert(overlayChildren, UI.Panel { flex = 8 })
    for _, tbtn in ipairs(titleButtons) do
        table.insert(overlayChildren, tbtn)
    end

    -- 下方留白
    table.insert(overlayChildren, UI.Panel { flex = 35 })

    local titleOverlay = UI.Panel {
        id = "titleOverlay",
        position = "absolute",
        top = 0, left = 0, right = 0, bottom = 0,
        pointerEvents = "auto",
        justifyContent = "center",
        alignItems = "center",
        gap = 16,
        children = overlayChildren,
    }

    -- 底部渐变遮罩（让文字在视频上方更清晰 + 拦截点击防止视频暂停）
    local gradientOverlay = UI.Panel {
        position = "absolute",
        left = 0, right = 0, bottom = 0,
        height = "60%",
        pointerEvents = "auto",
        backgroundGradient = {
            type = "linear", direction = "to-bottom",
            from = { 0, 0, 0, 0 },
            to   = { 0, 0, 0, 180 },
        },
    }

    -- 视频背景 or 静态图片 fallback
    if Video.isSupported and titleVideoWorks_ then
        titleVideoPlayer_ = Video.VideoPlayer {
            id = "titleVideo",
            src = VideoResolver.resolve(Config.TITLE_VIDEO_LOOP),
            width = "100%",
            height = "100%",
            textureWidth = 1080,
            textureHeight = 1920,
            autoPlay = true,
            loop = true,
            muted = true,
            objectFit = "cover",
            backgroundColor = { 40, 36, 32, 255 },
            pointerEvents = "none",

            onReady = function(self)
                print("[Title] 循环视频已就绪")
                titleVideoLoadTimer_ = -1
            end,
        }
        -- 覆盖 OnPointerUp，彻底禁用点击暂停
        titleVideoPlayer_.OnPointerUp = function(self, event) end

        -- 手机端 GetVideoWidth/Height 返回 0 的 workaround（详见 PatchVideoSizeForMobile）
        PatchVideoSizeForMobile(titleVideoPlayer_)

        -- 如果有预加载好的播放器，直接交换进去（零延迟）
        -- 手机端和桌面端统一使用预加载 swap（序幕视频在手机端也走这条路径且成功）
        if preloadTitlePlayer_ and titleVideoPlayer_.player_ then
            local oldPlayer = titleVideoPlayer_.player_
            oldPlayer:Stop()
            titleVideoPlayer_.player_ = preloadTitlePlayer_
            titleVideoPlayer_.nvgImageHandle_ = nil
            titleVideoPlayer_.player_:SetLoop(true)
            titleVideoPlayer_.player_:SetMuted(true)
            titleVideoPlayer_.player_:Play()
            PatchVideoSizeForMobile(titleVideoPlayer_)  -- swap 后重新 patch
            titleVideoPlayer_:SetState({ ready = true })
            preloadTitlePlayer_ = nil
            titleVideoLoadTimer_ = -1  -- 无需超时计时
            print("[Title] 使用预加载播放器（零延迟）")

            -- 标题视频就绪后，立即预加载开门视频（手机端必须走 AsyncLoad+swap）
            if isMobileWeb_ and not preloadDoorDone_ then
                local doorUrl = VideoResolver.resolve(Config.TITLE_VIDEO_DOOR)
                preloadDoorPlayer_ = VideoPlayer:new()
                preloadDoorPlayer_:SetMuted(true)
                preloadDoorPlayer_:AsyncLoad(doorUrl, 1080, 1920, function(result)
                    preloadDoorDone_ = true
                    if result == 0 then
                        preloadDoorPlayer_:Play()
                        preloadDoorPlayer_:Pause()
                        print("[Preload] 开门视频就绪")
                    else
                        print("[Preload] 开门视频加载失败(result=" .. result .. ")")
                        preloadDoorPlayer_ = nil
                    end
                end)
                print("[Preload] 开始预加载开门视频")
            end
        else
            titleVideoLoadTimer_ = 0
        end
        -- 视频和叠加层作为同级兄弟，避免事件冒泡到 VideoPlayer
        uiRoot_ = UI.Panel {
            width = "100%", height = "100%",
            titleVideoPlayer_,
            gradientOverlay,
            titleOverlay,
        }
    else
        -- 非 WASM 或视频加载失败：静态图片背景
        titleVideoPlayer_ = nil
        uiRoot_ = UI.Panel {
            width = "100%", height = "100%",
            backgroundImage = Config.TITLE_BG_IMAGE,
            backgroundSize = "cover",

            -- 叠加层
            gradientOverlay,
            titleOverlay,
        }
    end

    UI.SetRoot(uiRoot_)
    print("[Title] 标题页已构建, 视频支持=" .. tostring(Video.isSupported) .. ", 标题视频=" .. tostring(titleVideoWorks_) .. ", 序章视频=" .. tostring(prologueVideoWorks_))
end

--- 从存档恢复游戏状态
function RestoreFromSave()
    local data = SaveSystem.GetData()
    if not data then
        print("[Save] 无存档数据可恢复")
        return
    end

    -- 恢复游戏进度变量
    currentChapter_ = data.chapter or 1
    currentSession_ = data.session or 1
    isFinale_ = data.isFinale or false
    storyPhase_ = data.storyPhase or "before"

    -- 恢复章节解锁状态
    if data.chapterCompleted then
        for chIdx, _ in pairs(data.chapterCompleted) do
            local nextIdx = chIdx + 1
            if nextIdx <= #Config.CHAPTERS then
                Config.CHAPTERS[nextIdx].unlocked = true
            end
        end
    end

    -- 计算当前天数
    hubDay_ = CalculateHubDay()

    -- 检查是否全部通关
    allChaptersComplete_ = CheckAllChaptersComplete()

    print("[Save] 恢复: Ch" .. currentChapter_ .. " S" .. currentSession_
        .. " finale=" .. tostring(isFinale_) .. " phase=" .. storyPhase_
        .. " day=" .. hubDay_)

    -- 恢复后进入据点
    SetState(Config.STATES.HUB)
end

-- ============================================================================
-- 叙事对话（打字机效果）
-- ============================================================================

function BuildStoryUI()
    print("[Story] BuildStoryUI: chapter=" .. tostring(currentChapter_) .. " phase=" .. tostring(storyPhase_))
    local chapter = Config.CHAPTERS[currentChapter_]
    if not chapter then
        SetState(Config.STATES.TITLE)
        return
    end

    -- 确定当前文本
    local session
    if isFinale_ then
        session = chapter.finale
    else
        session = chapter.sessions[currentSession_]
    end

    if not session then
        SetState(Config.STATES.TITLE)
        return
    end

    local textLines
    if storyPhase_ == "before" then
        textLines = session.storyBefore
    else
        textLines = session.storyAfter
    end

    if not textLines or #textLines == 0 then
        -- 没有文本，直接跳到下一步
        OnStoryComplete()
        return
    end

    -- ================================================================
    -- 序章视频模式：用 PrologueVideo 接管整个故事播放
    -- v0.9.54+: 引擎更新后手机端也支持视频，统一走视频模式
    -- 视频加载失败时有 onVideoFailed fallback 到 ADV 文字模式
    -- ================================================================
    local useSlideshow_ = false  -- v0.9.54: 引擎已支持手机视频，不再强制幻灯片
    local usePrologueVideo = chapter.id == 0 and (
        (Video.isSupported and prologueVideoWorks_) or useSlideshow_
    )
    if usePrologueVideo then
        -- [存档] 进入叙事时自动存档
        SaveSystem.UpdateProgress({
            chapter = currentChapter_, session = currentSession_,
            isFinale = isFinale_, storyPhase = storyPhase_, storyLineIndex = 1,
        })
        SaveSystem.AutoSave(Config)

        if storyPhase_ == "before" then
            -- 传递免责声明期间预加载好的序幕A1播放器（仅视频模式）
            if not useSlideshow_ and preloadProloguePlayer_ then
                PrologueVideo.SetPreloadedFirstClip(preloadProloguePlayer_)
                preloadProloguePlayer_ = nil
            end
            PrologueVideo.StartSegmentA(textLines, chapter, {
                onPausedAtLastLine = function()
                    print("[Main] Segment A 暂停在最后一行")
                end,
                onRequestGridToGame = function()
                    -- 网格转场 → 进入 3×3 方格
                    SaveSystem.UpdateProgress({ storyPhase = "playing" })
                    SaveSystem.MarkDirty()
                    GridTransition.Start({
                        colorA = { 0, 0, 0, 255 },
                        colorB = { 245, 242, 238, 255 },
                        onMiddle = function()
                            SetState(Config.STATES.PLAYING)
                        end,
                    })
                end,
                onVideoFailed = function()
                    -- 视频加载超时, 降级为 ADV 文字模式（幻灯片模式不会触发）
                    print("[Main] Segment A video failed, fallback to ADV mode")
                    prologueVideoWorks_ = false
                    BuildStoryUI()
                end,
            }, useSlideshow_)  -- 移动端强制幻灯片模式
        else
            -- 传递方格玩法期间预加载好的序幕B1播放器（手机端必须走 swap）
            if not useSlideshow_ and preloadB1Player_ then
                PrologueVideo.SetPreloadedFirstClip(preloadB1Player_)
                preloadB1Player_ = nil
            end
            PrologueVideo.StartSegmentB(textLines, chapter, {
                onSegmentComplete = function()
                    -- storyAfter 播完 → 网格转场 → 推进
                    GridTransition.Start({
                        colorA = { 0, 0, 0, 255 },
                        colorB = { 0, 0, 0, 255 },
                        onMiddle = function()
                            AdvanceToNext()
                        end,
                    })
                end,
                onRequestChapterEnd = function()
                    -- 跳过后半截 → 直接到章节结尾
                    GridTransition.Start({
                        colorA = { 0, 0, 0, 255 },
                        colorB = { 0, 0, 0, 255 },
                        onMiddle = function()
                            AdvanceToNext()
                        end,
                    })
                end,
                onVideoFailed = function()
                    -- 视频加载超时, 降级为 ADV 文字模式（幻灯片模式不会触发）
                    print("[Main] Segment B video failed, fallback to ADV mode")
                    prologueVideoWorks_ = false
                    BuildStoryUI()
                end,
            }, useSlideshow_)  -- 移动端强制幻灯片模式
        end
        -- 左上角菜单按钮仍然需要
        CreateMenuButton()
        return  -- 不走普通 ADV 流程
    end

    -- 初始化打字机（ADV 模式：逐行推进，AdvanceStoryLine 控制流程）
    typewriterText_ = textLines
    typewriterLine_ = 1
    typewriterChar_ = 0
    typewriterTimer_ = 0
    typewriterComplete_ = false

    -- [存档] 进入叙事时自动存档（A1 存档点）
    SaveSystem.UpdateProgress({
        chapter = currentChapter_,
        session = currentSession_,
        isFinale = isFinale_,
        storyPhase = storyPhase_,
        storyLineIndex = 1,
    })
    SaveSystem.AutoSave(Config)

    -- 获取美术资源配置（方格屋视角）
    local art = chapter.art
    local bgImage = art and art.bg or nil
    local deskImage = art and art.desk or nil
    local portrait = art and art.portrait or nil
    local portraitOffsetY = art and art.portraitOffsetY or 0

    -- 构建场景图层
    local sceneChildren = {}

    -- 层0：背景图（方格屋内部，铺满全屏）
    if bgImage then
        sceneChildren[#sceneChildren + 1] = UI.Panel {
            position = "absolute",
            width = "100%",
            height = "100%",
            zIndex = 0,
            backgroundImage = bgImage,
            backgroundFit = "cover",
        }
        -- 轻微暗色遮罩，提升文字可读性
        sceneChildren[#sceneChildren + 1] = UI.Panel {
            position = "absolute",
            width = "100%",
            height = "100%",
            zIndex = 1,
            backgroundColor = { 0, 0, 0, 60 },
        }
    end

    -- 层2：来访者立绘（初始隐藏，由故事指令控制显示）
    -- 始终创建立绘容器（即使 art.portrait 为 nil，指令也可能动态设置）
    portraitPanel_ = UI.Panel {
        id = "portraitLayer",
        position = "absolute",
        bottom = "20%",
        marginBottom = portraitOffsetY,
        left = "24%",
        width = "52%",
        height = "78%",
        zIndex = 2,
        backgroundImage = portrait,
        backgroundFit = "contain",
        opacity = 0,  -- 初始隐藏，等指令淡入
    }
    portraitOpacity_ = 0
    portraitTargetOpacity_ = 0
    portraitShakeTimer_ = 0
    sceneChildren[#sceneChildren + 1] = portraitPanel_

    -- 层3：近景桌面（与背景同尺寸叠加，图片上半部透明露出背景，下半部桌面形成前景）
    if deskImage then
        sceneChildren[#sceneChildren + 1] = UI.Panel {
            position = "absolute",
            width = "100%",
            height = "100%",
            zIndex = 3,
            backgroundImage = deskImage,
            backgroundFit = "cover",
        }
    end

    -- 层5：道具层（保温杯等，由 { prop = "show", image = "..." } 指令控制）
    propPanel_ = UI.Panel {
        id = "propLayer",
        position = "absolute",
        right = 145,
        bottom = "18%",
        width = 160, height = 160,
        zIndex = 5,
        backgroundFit = "contain",
        opacity = 0,  -- 初始隐藏，等指令淡入
    }
    propOpacity_ = 0
    propTargetOpacity_ = 0
    sceneChildren[#sceneChildren + 1] = propPanel_

    -- 层10：底部对话框（ADV 模式，一次一行）
    sceneChildren[#sceneChildren + 1] = UI.Panel {
        position = "absolute",
        bottom = 0,
        left = 0,
        right = 0,
        zIndex = 10,
        padding = { 16, 20, 24, 20 },
        onClick = function()
            if clickDebounce("story_click") then return end
            HandleStoryClick()
        end,
        children = {
            -- 说话人名字标签（动态切换）
            UI.Panel {
                id = "speakerTag",
                backgroundColor = chapter.colors.primary,
                borderRadius = 6,
                paddingHorizontal = 14,
                paddingVertical = 4,
                alignSelf = "flex-start",
                marginBottom = 6,
                children = {
                    UI.Label {
                        id = "speakerLabel",
                        text = "",
                        fontSize = 13,
                        fontWeight = "bold",
                        fontColor = { 255, 255, 255, 255 },
                    },
                },
            },
            -- 对话文本区域（只显示当前一行）
            UI.Panel {
                id = "storyBox",
                width = "100%",
                minHeight = 90,
                padding = { 16, 18 },
                backgroundColor = Config.UI.dialogBox.bg,
                borderRadius = Config.UI.dialogBox.radius,
                boxShadow = Config.UI.dialogBox.shadow,
                children = {
                    UI.Label {
                        id = "storyLabel",
                        text = "",
                        fontSize = 15,
                        fontColor = { 240, 235, 225, 255 },
                        whiteSpace = "normal",
                        lineHeight = 1.8,
                    },
                },
            },
            -- 点击继续提示（三角形 ▼）
            UI.Label {
                id = "storyContinue",
                text = "",
                fontSize = 11,
                fontColor = { 180, 180, 180, 180 },
                textAlign = "right",
                marginTop = 6,
            },
        },
    }

    -- 构建 UI
    uiRoot_ = UI.Panel {
        width = "100%", height = "100%",
        backgroundColor = { 30, 30, 35, 255 },
        children = sceneChildren,
    }
    UI.SetRoot(uiRoot_)

    -- ADV 模式：立即开始显示第一行
    StartCurrentLine()

    -- 左上角菜单按钮
    CreateMenuButton()
end

-- ============================================================================
-- ADV 模式打字机：一次一行，点击推进
-- ============================================================================

-- 判断一行文本的说话人
-- 「」开头 → 角色台词；否则 → 独白
function GetLineSpeaker(line, chapterCharacter)
    if not line then return "独白" end
    -- 检测是否以「开头（角色台词）
    local firstChar = ""
    for _, c in utf8.codes(line) do
        firstChar = utf8.char(c)
        break
    end
    if firstChar == "「" or firstChar == "「" then
        return chapterCharacter
    end
    return "独白"
end

-- ============================================================================
-- 立绘指令系统：处理 story 数组中的 table 类型条目
-- ============================================================================

--- 处理立绘指令（table 类型的 story 条目）
--- @param directive table 指令表
--- @return boolean 是否为有效指令（需自动推进）
function HandlePortraitDirective(directive)
    if not directive or type(directive) ~= "table" then return false end

    local handled = false

    -- 立绘指令
    if directive.portrait == "hide" then
        portraitTargetOpacity_ = 0
        handled = true
    elseif directive.portrait == "shake" then
        portraitShakeTimer_ = 0.4
        handled = true
    elseif directive.portrait then
        if portraitPanel_ then
            portraitPanel_:SetStyle({ backgroundImage = directive.portrait })
        end
        portraitTargetOpacity_ = 255
        handled = true
    end

    -- 道具指令：{ prop = "show", image = "image/xxx.png" } 或 { prop = "hide" }
    if directive.prop == "hide" then
        propTargetOpacity_ = 0
        handled = true
    elseif directive.prop == "show" and directive.image then
        if propPanel_ then
            local style = { backgroundImage = directive.image }
            if directive.width then style.width = directive.width end
            if directive.height then style.height = directive.height end
            if directive.left then style.left = directive.left end
            if directive.right then style.right = directive.right end
            if directive.top then style.top = directive.top end
            if directive.bottom then style.bottom = directive.bottom end
            propPanel_:SetStyle(style)
        end
        propTargetOpacity_ = 255
        handled = true
    end

    return handled
end

--- 更新立绘动画（淡入淡出 + 震动），在 HandleUpdate 中调用
function UpdatePortraitAnimation(dt)
    if not portraitPanel_ then return end

    -- 淡入淡出
    if portraitOpacity_ ~= portraitTargetOpacity_ then
        if portraitOpacity_ < portraitTargetOpacity_ then
            portraitOpacity_ = math.min(portraitTargetOpacity_, portraitOpacity_ + portraitFadeSpeed_ * dt)
        else
            portraitOpacity_ = math.max(portraitTargetOpacity_, portraitOpacity_ - portraitFadeSpeed_ * dt)
        end
        portraitPanel_:SetStyle({ opacity = math.floor(portraitOpacity_) })
    end

    -- 震动
    if portraitShakeTimer_ > 0 then
        portraitShakeTimer_ = portraitShakeTimer_ - dt
        local offsetX = math.random(-portraitShakeIntensity_, portraitShakeIntensity_)
        local offsetY = math.random(-portraitShakeIntensity_ // 2, portraitShakeIntensity_ // 2)
        portraitPanel_:SetStyle({ marginLeft = offsetX, marginTop = offsetY })
        if portraitShakeTimer_ <= 0 then
            portraitShakeTimer_ = 0
            portraitPanel_:SetStyle({ marginLeft = 0, marginTop = 0 })
        end
    end

    -- 道具层淡入淡出
    if propPanel_ and propOpacity_ ~= propTargetOpacity_ then
        if propOpacity_ < propTargetOpacity_ then
            propOpacity_ = math.min(propTargetOpacity_, propOpacity_ + propFadeSpeed_ * dt)
        else
            propOpacity_ = math.max(propTargetOpacity_, propOpacity_ - propFadeSpeed_ * dt)
        end
        propPanel_:SetStyle({ opacity = math.floor(propOpacity_) })
    end
end

-- 开始显示当前行（重置打字机状态 + 更新说话人标签）
-- 如果当前行是 table 指令，执行后自动跳到下一行
function StartCurrentLine()
    local currentLine = typewriterText_[typewriterLine_]
    if not currentLine then return end

    -- 处理立绘指令（table 类型）：执行后自动推进
    if type(currentLine) == "table" then
        HandlePortraitDirective(currentLine)
        -- 自动推进到下一行（不等点击）
        if typewriterLine_ < #typewriterText_ then
            typewriterLine_ = typewriterLine_ + 1
            StartCurrentLine()  -- 递归处理（连续指令也能串联）
        else
            -- 指令是最后一条，标记完成
            typewriterComplete_ = true
            local hint = uiRoot_ and uiRoot_:FindById("storyContinue")
            if hint then hint:SetText("点击继续 ▶") end
        end
        return
    end

    typewriterChar_ = 0
    typewriterTimer_ = 0
    typewriterComplete_ = false
    typewriterBeepCount_ = 0

    -- 更新说话人名字
    local chapter = Config.CHAPTERS[currentChapter_]
    local speaker = GetLineSpeaker(currentLine, chapter.character)

    local speakerLabel = uiRoot_ and uiRoot_:FindById("speakerLabel")
    local speakerTag = uiRoot_ and uiRoot_:FindById("speakerTag")
    if speakerLabel then
        speakerLabel:SetText(speaker)
    end
    -- 独白用半透明暗色，角色台词用章节主题色
    if speakerTag then
        if speaker == "独白" then
            speakerTag:SetStyle({ backgroundColor = { 80, 75, 70, 200 } })
        else
            speakerTag:SetStyle({ backgroundColor = chapter.colors.primary })
        end
    end

    -- 清空文本和提示
    local label = uiRoot_ and uiRoot_:FindById("storyLabel")
    if label then label:SetText("") end
    local hint = uiRoot_ and uiRoot_:FindById("storyContinue")
    if hint then hint:SetText("") end
end

-- 帧更新：只打当前一行
function UpdateTypewriter(dt)
    if typewriterComplete_ then return end

    typewriterTimer_ = typewriterTimer_ + dt
    if typewriterTimer_ >= Config.TYPEWRITER_SPEED then
        typewriterTimer_ = typewriterTimer_ - Config.TYPEWRITER_SPEED
        typewriterChar_ = typewriterChar_ + 1

        local currentLine = typewriterText_[typewriterLine_] or ""
        local lineLen = utf8.len(currentLine) or #currentLine

        if typewriterChar_ >= lineLen then
            -- 当前行打完
            typewriterChar_ = lineLen
            typewriterComplete_ = true

            -- 显示完整行
            local label = uiRoot_ and uiRoot_:FindById("storyLabel")
            if label then label:SetText(currentLine) end

            -- 显示继续提示
            local hint = uiRoot_ and uiRoot_:FindById("storyContinue")
            if hint then
                if typewriterLine_ >= #typewriterText_ then
                    hint:SetText("点击继续 ▶")
                    -- 序章最后一行打完：播放提示音效，引导玩家点击
                    local ch = Config.CHAPTERS[currentChapter_]
                    if ch and ch.id == 0 and storyPhase_ == "before" then
                        PlaySFX("complete", 0.4)
                    end
                else
                    hint:SetText("▼")
                end
            end
            return
        end

        -- 逆转裁判式文字音效：跳过标点空格，每2个有效字符响1次
        local curChar = ""
        local ci = 0
        for _, c in utf8.codes(currentLine) do
            ci = ci + 1
            if ci == typewriterChar_ then curChar = utf8.char(c); break end
        end
        local PUNCT = [[ 　，。！？、；：""''……——（）《》【】·「」,.!?;:"'()-]]
        if curChar ~= "" and not string.find(PUNCT, curChar, 1, true) then
            typewriterBeepCount_ = typewriterBeepCount_ + 1
            if typewriterBeepCount_ % 2 == 1 then
                PlaySFX("text_beep", 0.15)
            end
        end

        -- 截取到当前字符
        local sub = ""
        local count = 0
        for _, c in utf8.codes(currentLine) do
            count = count + 1
            if count > typewriterChar_ then break end
            sub = sub .. utf8.char(c)
        end

        local label = uiRoot_ and uiRoot_:FindById("storyLabel")
        if label then
            label:SetText(sub)
        end
    end
end

-- 点击对话框：ADV 模式点击逻辑
function HandleStoryClick()
    if GridTransition.IsActive() then return end
    -- 序幕视频模式下点击由 PrologueVideo 自行处理
    if PrologueVideo.IsActive() then return end
    if not typewriterComplete_ then
        -- 打字中 → 立即显示完整当前行
        SkipTypewriter()
    else
        -- 当前行已完成 → 推进到下一行或结束
        AdvanceStoryLine()
    end
end

-- 跳过打字机动画，显示当前行完整文本
function SkipTypewriter()
    local currentLine = typewriterText_[typewriterLine_] or ""
    local label = uiRoot_ and uiRoot_:FindById("storyLabel")
    if label then
        label:SetText(currentLine)
    end

    typewriterComplete_ = true
    local hint = uiRoot_ and uiRoot_:FindById("storyContinue")
    if hint then
        if typewriterLine_ >= #typewriterText_ then
            hint:SetText("点击继续 ▶")
        else
            hint:SetText("▼")
        end
    end
end

-- 推进到下一行，或触发完成回调
function AdvanceStoryLine()
    if typewriterLine_ >= #typewriterText_ then
        -- 所有行都看完了
        PlaySFX("complete", 0.4)
        OnStoryComplete()
    else
        -- 下一行
        PlaySFX("page_turn", 0.4)
        typewriterLine_ = typewriterLine_ + 1
        StartCurrentLine()

        -- [存档] 每 N 行存一次行号进度
        if typewriterLine_ % SaveSystem.GetStoryLineSaveInterval() == 0 then
            SaveSystem.UpdateProgress({ storyLineIndex = typewriterLine_ })
            SaveSystem.MarkDirty()
        end
    end
end

function OnStoryComplete()
    -- 剧情回顾模式：读完直接回 HUB（SetState(HUB) 自动恢复快照+解除存档保护）
    if isStoryReview_ then
        GridTransition.Start({
            colorA = { 0, 0, 0, 255 },
            colorB = { 0, 0, 0, 255 },
            onMiddle = function()
                SetState(Config.STATES.HUB)
            end,
        })
        return
    end

    if storyPhase_ == "before" then
        -- 剧情前 → 网格转场 → 进入方格玩法
        SaveSystem.UpdateProgress({ storyPhase = "playing" })
        SaveSystem.MarkDirty()
        GridTransition.Start({
            colorA = { 0, 0, 0, 255 },    -- 黑（承接剧情暗色调）
            colorB = { 245, 242, 238, 255 }, -- 暖白（方格界面底色）
            onMiddle = function()
                SetState(Config.STATES.PLAYING)
            end,
        })
    else
        -- 剧情后 → 根据情况决定去向
        GridTransition.Start({
            colorA = { 0, 0, 0, 255 },
            colorB = { 0, 0, 0, 255 },
            onMiddle = function()
                AdvanceToNext()
            end,
        })
    end
end

--- 计算当前是第几天营业
function CalculateHubDay()
    local day = 0
    for i = 1, #Config.CHAPTERS do
        local ch = Config.CHAPTERS[i]
        if i < currentChapter_ then
            -- 已完成的章节：所有疗程 + 终幕（如有）
            day = day + #ch.sessions + (ch.finale and 1 or 0)
        elseif i == currentChapter_ then
            -- 当前章节：已完成的疗程数
            day = day + currentSession_ - 1
            if isFinale_ then
                day = day + #ch.sessions  -- 所有常规疗程已完成
            end
        end
    end
    return day + 1  -- 第1天 = 还没做任何疗程
end

--- 检查是否所有章节都已通关
function CheckAllChaptersComplete()
    local data = SaveSystem.GetData()
    if not data or not data.chapterCompleted then return false end
    for i = 1, #Config.CHAPTERS do
        if not data.chapterCompleted[i] then return false end
    end
    return true
end

-- 推进到下一步：回据点 / 章节结尾 / 制作人员
function AdvanceToNext()
    -- 回访模式（通关后随机旧关卡）→ 直接回据点
    -- SetState(HUB) 会自动恢复快照 + 解除存档保护 + RestoreRevisitStories
    if allChaptersComplete_ then
        SetState(Config.STATES.HUB)
        return
    end

    local chapter = Config.CHAPTERS[currentChapter_]
    if not chapter then
        SetState(Config.STATES.HUB)
        return
    end

    if isFinale_ then
        -- 终幕完成 → 章节结尾（公益信息）
        SaveSystem.MarkChapterCompleted(currentChapter_)
        SaveSystem.AutoSave(Config)
        SetState(Config.STATES.CHAPTER_END)
    else
        local hasNextSession = currentSession_ < #chapter.sessions
        if hasNextSession then
            -- 还有下一个疗程 → 推进 session，回据点
            currentSession_ = currentSession_ + 1
            storyPhase_ = "before"
            hubDay_ = hubDay_ + 1
            SaveSystem.UpdateProgress({
                chapter = currentChapter_,
                session = currentSession_,
                isFinale = false,
                storyPhase = "before",
                storyLineIndex = 1,
            })
            SaveSystem.AutoSave(Config)
            SetState(Config.STATES.HUB)
        elseif chapter.finale then
            -- 最后一个疗程完成 → 进入终幕（不回据点，直接连续）
            isFinale_ = true
            storyPhase_ = "before"
            SaveSystem.UpdateProgress({
                chapter = currentChapter_,
                session = currentSession_,
                isFinale = true,
                storyPhase = "before",
                storyLineIndex = 1,
            })
            SaveSystem.AutoSave(Config)
            SetState(Config.STATES.STORY)
        else
            -- 没有终幕 → 直接到章节结尾
            SaveSystem.MarkChapterCompleted(currentChapter_)
            SaveSystem.AutoSave(Config)
            SetState(Config.STATES.CHAPTER_END)
        end
    end
end

-- ============================================================================
-- 闯关主界面
-- ============================================================================

function BuildPlayingUI()
    local chapter = Config.CHAPTERS[currentChapter_]
    if not chapter then return end

    local session
    if isFinale_ then
        session = chapter.finale
    else
        session = chapter.sessions[currentSession_]
    end
    if not session then return end

    -- 初始化方格数据
    local keywords = nil
    if session.gridType == "keyword" then
        keywords = session.keywords
    elseif session.gridType == "poetry" then
        keywords = session.poemChars
    end
    -- wobbleSpread 使用 6×6 扩散方格
    if session.specialMechanic == "wobbleSpread" then
        gridData_ = Grid.CreateSpreadData()
    else
        gridData_ = Grid.CreateData(session.gridSize, session.gridType, keywords, {
            gridRows = session.gridRows,
            gridCols = session.gridCols,
        })
    end

    -- 初始化进度条
    drainValue_ = 1.0
    drainSpeed_ = session.drainSpeed or 0.02
    drainPaused_ = false
    drainPauseTimer_ = 0
    comboCount_ = 0

    -- 闪烁机制
    flickerTimer_ = 0
    flickerActive_ = false

    -- 终幕不计时
    if isFinale_ then
        drainSpeed_ = 0
    end

    -- 决定 UI 参数：根据网格最大维度确定格子大小
    local gridRows, gridCols
    if gridData_.isSpreadGrid then
        gridRows = gridData_.rows  -- 6
        gridCols = gridData_.cols  -- 6
    else
        gridRows = session.gridRows or session.gridSize
        gridCols = session.gridCols or session.gridSize
    end
    local maxDim = math.max(gridRows, gridCols)
    local gap = 6
    -- 响应式 cellSize：基于可用屏幕空间动态计算
    local uiScale = UI.GetScale()
    local screenLogicalW = graphics:GetWidth() / uiScale
    local screenLogicalH = graphics:GetHeight() / uiScale
    local padding = 24
    local availableW = screenLogicalW - 2 * padding
    local availableH = screenLogicalH * 0.50  -- 网格区域占屏幕高度 50%
    local maxCellW = math.floor((availableW - (gridCols - 1) * gap) / gridCols)
    local maxCellH = math.floor((availableH - (gridRows - 1) * gap) / gridRows)
    local cellSize = math.min(maxCellW, maxCellH)
    cellSize = math.max(32, math.min(cellSize, 80))  -- 限制在 32~80 之间

    -- 特殊机制选项
    local gridOptions = {
        cellSize = cellSize,
        gap = gap,
        lowContrastEnabled = (session.specialMechanic == "lowContrast"),
        depressionSaturation = 0.3,
    }

    -- 创建方格 UI
    local onCellClick = function(cellIndex)
        HandleCellClick(cellIndex)
    end

    gridWidget_, cellWidgets_ = Grid.CreateUI(gridData_, onCellClick, gridOptions)

    -- 方格提示文本
    local gridHintText = ""
    local totalCells = gridData_.total or (session.gridSize * session.gridSize)
    if session.gridType == "poetry" then
        gridHintText = session.poemText or ""
    elseif session.gridType == "keyword" then
        if isFinale_ then
            gridHintText = "点击任意词语，唤醒一段记忆"
        else
            gridHintText = "按顺序点击词语！"
        end
    elseif session.gridType == "reverse" then
        gridHintText = "逆序点击 " .. totalCells .. " - 1！"
    else
        gridHintText = "按顺序点击 1 - " .. totalCells .. "！"
    end

    local isPoetry = session.gridType == "poetry"
    local gridHintWidget = UI.Label {
        text = gridHintText,
        fontSize = isPoetry and 15 or 13,
        fontFamily = isPoetry and "cute" or "sans",
        fontColor = { chapter.colors.primary[1], chapter.colors.primary[2], chapter.colors.primary[3], isPoetry and 220 or 180 },
        textAlign = "center",
        lineHeight = isPoetry and 1.6 or 1.4,
        marginBottom = isPoetry and 16 or 8,
    }

    -- 构建完整 UI
    local chapterLabel = chapter.title .. " · 疗程 " .. currentSession_
    if isFinale_ then
        chapterLabel = chapter.title .. " · 终幕"
    end

    -- colorRestore 终幕：山水画背景层（初始完全透明）
    local landscapeBgWidget = nil
    if session.specialMechanic == "colorRestore" then
        landscapeBgWidget = UI.Panel {
            id = "landscapeBg",
            position = "absolute",
            width = "100%", height = "100%",
            backgroundImage = "image/bg_landscape_painting.png",
            backgroundFit = "cover",
            opacity = 0,
        }
    end

    uiRoot_ = UI.Panel {
        width = "100%", height = "100%",
        backgroundColor = chapter.colors.surface,
        children = {
            -- 顶栏：只保留章节标签，极简
            UI.Panel {
                width = "100%",
                padding = { 10, 16 },
                alignItems = "center",
                children = {
                    UI.Label {
                        text = chapterLabel,
                        fontSize = 12,
                        fontColor = Config.COLORS.textMuted,
                    },
                },
            },

            -- 进度条：安静细条，无文字标签
            UI.Panel {
                width = "100%",
                paddingHorizontal = 32,
                paddingVertical = 4,
                children = {
                    UI.Panel {
                        id = "drainBarOuter",
                        width = "100%",
                        height = 4,
                        backgroundColor = { 220, 215, 208, 255 },
                        borderRadius = 2,
                        overflow = "hidden",
                        children = {
                            UI.Panel {
                                id = "drainBarInner",
                                width = "100%",
                                height = "100%",
                                backgroundColor = chapter.colors.primary,
                                borderRadius = 2,
                            },
                        },
                    },
                },
            },

            -- 方格区域（居中）
            UI.Panel {
                flexGrow = 1,
                flexBasis = 0,
                width = "100%",
                justifyContent = "center",
                alignItems = "center",
                children = {
                    gridHintWidget,
                    gridWidget_,
                    -- 终幕：方格下方的剧情文字区域（紧贴方格下方）
                    isFinale_ and UI.Panel {
                        id = "finaleResponseBox",
                        width = "85%",
                        maxWidth = screenLogicalW - 100,  -- 两侧各留 50px 保留区
                        minHeight = 48,
                        marginTop = 12,
                        paddingHorizontal = 24,
                        paddingVertical = 10,
                        backgroundColor = { 0, 0, 0, 0 },  -- 初始透明
                        borderRadius = 10,
                        alignItems = "center",
                        justifyContent = "center",
                        children = {
                            UI.Label {
                                id = "finaleResponseLabel",
                                text = "",
                                fontSize = 14,
                                fontFamily = "cute",
                                fontColor = { 80, 70, 55, 230 },
                                textAlign = "center",
                                whiteSpace = "normal",
                                lineHeight = 1.7,
                                flexShrink = 1,
                            },
                        },
                    } or nil,
                },
            },

            -- 底部信息
            UI.Panel {
                width = "100%",
                maxWidth = screenLogicalW - 100,  -- 两侧各留 50px 保留区
                padding = { 12, 16 },
                flexDirection = "row",
                justifyContent = "center",
                alignItems = "center",
                alignSelf = "center",
                children = {
                    UI.Label {
                        id = "characterQuote",
                        text = "",
                        fontSize = 11,
                        fontColor = Config.COLORS.textMuted,
                        textAlign = "center",
                        whiteSpace = "normal",
                        lineHeight = 1.5,
                        flexGrow = 1,
                        flexShrink = 1,
                    },
                    -- 开发者跳过按钮
                    isDevMode_ and UI.Panel {
                        backgroundColor = { 100, 100, 100, 120 },
                        borderRadius = 8,
                        paddingHorizontal = 12,
                        paddingVertical = 6,
                        onClick = function()
                            DevSkipGrid()
                        end,
                        children = {
                            UI.Label {
                                text = "DEV:跳过",
                                fontSize = 10,
                                fontColor = { 255, 255, 255, 180 },
                            },
                        },
                    } or nil,
                },
            },
        },
    }
    UI.SetRoot(uiRoot_)

    -- ========== 特殊机制初始化 ==========
    local mechanic = session.specialMechanic

    -- distractor / distractorFade：生成浮动干扰元素
    if mechanic == "distractor" or mechanic == "distractorFade" then
        InitDistractors(mechanic == "distractorFade")
    end

    -- wobbleSpread：启动晃动计时器
    if mechanic == "wobbleSpread" then
        wobbleTimer_ = 0
    end

    -- colorFade：初始化褪色进度
    if mechanic == "colorFade" then
        colorFadeProgress_ = 0
    end

    -- blindPlay：开始5秒展示阶段
    if mechanic == "blindPlay" then
        blindPlayTimer_ = 5.0
        blindPlayRevealed_ = true
    end

    -- colorRestore：初始化灰色状态 + 山水画背景层
    if mechanic == "colorRestore" then
        colorRestoreProgress_ = 0
        colorRestoreTotal_ = gridData_.total
        -- 初始全灰：所有格子文字颜色设为暗灰
        ApplyColorRestoreToGrid()
        -- 背景也变灰
        if uiRoot_ then
            uiRoot_:SetStyle({ backgroundColor = { 180, 178, 176, 255 } })
            -- 添加山水画背景层（初始完全透明，阶段2渐现）
            if landscapeBgWidget then
                uiRoot_:AddChild(landscapeBgWidget)
            end
        end
    end

    -- 手机端：在方格玩法期间预加载序幕B1视频（用户做方格时后台加载）
    if isMobileWeb_ and prologueVideoWorks_ and not preloadB1Done_ and storyPhase_ == "before" then
        local b1Url = VideoResolver.resolve("video/prologue_b1.mp4")
        preloadB1Player_ = VideoPlayer:new()
        preloadB1Player_:SetMuted(true)
        preloadB1Player_:AsyncLoad(b1Url, 1080, 1920, function(result)
            preloadB1Done_ = true
            if result == 0 then
                preloadB1Player_:Play()
                preloadB1Player_:Pause()
                print("[Preload] 序幕B1视频就绪")
            else
                print("[Preload] 序幕B1视频加载失败(result=" .. result .. ")")
                preloadB1Player_ = nil
            end
        end)
        print("[Preload] 开始预加载序幕B1视频（方格玩法期间）")
    end

    -- 左上角菜单按钮
    CreateMenuButton()
end

-- ============================================================================
-- 特殊机制：干扰物（distractor / distractorFade）
-- ============================================================================

function InitDistractors(isFadeMode)
    distractors_ = {}
    distractorWidgets_ = {}

    -- 获取屏幕尺寸
    local w = graphics:GetWidth() / graphics:GetDPR()
    local h = graphics:GetHeight() / graphics:GetDPR()

    local count = 9  -- 匹配 3×3 方格数，每点对一个格子消一个干扰物
    local symbols = { "●", "▲", "■", "★", "◆", "○", "△", "□", "◎" }
    local colors = {
        { 255, 120, 80, 200 },
        { 80, 200, 255, 200 },
        { 255, 220, 60, 200 },
        { 180, 120, 255, 200 },
        { 100, 255, 150, 200 },
        { 255, 160, 200, 200 },
        { 255, 180, 100, 200 },
        { 120, 220, 220, 200 },
        { 200, 160, 120, 200 },
    }

    for i = 1, count do
        distractors_[i] = {
            x = math.random(40, math.floor(w) - 40),
            y = math.random(100, math.floor(h) - 200),
            vx = (math.random() * 2 - 1) * 60,
            vy = (math.random() * 2 - 1) * 60,
            symbol = symbols[((i - 1) % #symbols) + 1],
            color = colors[((i - 1) % #colors) + 1],
            alive = true,
            size = 20 + math.random(16),
        }
    end

    -- 创建干扰物容器（绝对定位覆盖在方格上方）
    local distractorChildren = {}
    for i, d in ipairs(distractors_) do
        distractorWidgets_[i] = UI.Label {
            id = "distractor_" .. i,
            position = "absolute",
            left = d.x,
            top = d.y,
            text = d.symbol,
            fontSize = d.size,
            fontColor = d.color,
        }
        distractorChildren[#distractorChildren + 1] = distractorWidgets_[i]
    end

    distractorContainer_ = UI.Panel {
        id = "distractorLayer",
        position = "absolute",
        width = "100%",
        height = "100%",
        zIndex = 5,
        pointerEvents = "none",
        children = distractorChildren,
    }

    -- 把干扰层加到 uiRoot_
    uiRoot_:AddChild(distractorContainer_)
end

function UpdateDistractors(dt)
    local w = graphics:GetWidth() / graphics:GetDPR()
    local h = graphics:GetHeight() / graphics:GetDPR()

    for i, d in ipairs(distractors_) do
        if not d.alive then goto continue end

        d.x = d.x + d.vx * dt
        d.y = d.y + d.vy * dt

        -- 边界反弹
        if d.x < 20 or d.x > w - 20 then d.vx = -d.vx; d.x = math.max(20, math.min(w - 20, d.x)) end
        if d.y < 60 or d.y > h - 120 then d.vy = -d.vy; d.y = math.max(60, math.min(h - 120, d.y)) end

        local widget = distractorWidgets_[i]
        if widget then
            widget:SetStyle({ left = math.floor(d.x), top = math.floor(d.y) })
        end

        ::continue::
    end
end

-- distractorFade：使一个干扰物静止消失
function FadeOneDistractor()
    for i = #distractors_, 1, -1 do
        if distractors_[i].alive then
            distractors_[i].alive = false
            distractors_[i].vx = 0
            distractors_[i].vy = 0
            local widget = distractorWidgets_[i]
            if widget then
                widget:Animate({
                    keyframes = {
                        [0] = { opacity = 1.0 },
                        [1] = { opacity = 0.0 },
                    },
                    duration = 0.5,
                    fillMode = "forwards",
                })
            end
            return
        end
    end
end

-- ============================================================================
-- 特殊机制：dynamicSwap（正确点击后随机交换两格）
-- ============================================================================

function PerformDynamicSwap()
    if not gridData_ then return end

    -- 收集所有未完成的格子索引
    local normalCells = {}
    for i, cell in ipairs(gridData_.cells) do
        if cell.state == "normal" then
            normalCells[#normalCells + 1] = i
        end
    end

    if #normalCells < 2 then return end

    -- 随机选两个交换
    local idx1 = math.random(#normalCells)
    local idx2 = idx1
    while idx2 == idx1 do
        idx2 = math.random(#normalCells)
    end

    local ci1 = normalCells[idx1]
    local ci2 = normalCells[idx2]

    -- 交换 cells 数组中的数据
    local cell1 = gridData_.cells[ci1]
    local cell2 = gridData_.cells[ci2]

    -- 交换 value、displayValue、index
    cell1.value, cell2.value = cell2.value, cell1.value
    cell1.displayValue, cell2.displayValue = cell2.displayValue, cell1.displayValue
    cell1.index, cell2.index = cell2.index, cell1.index

    -- 交换动画：两个格子同时闪一下
    local w1 = cellWidgets_[ci1]
    local w2 = cellWidgets_[ci2]
    if w1 then
        w1:Animate({
            keyframes = { [0] = { opacity = 1 }, [0.3] = { opacity = 0.3 }, [1] = { opacity = 1 } },
            duration = 0.4,
            fillMode = "none",
        })
    end
    if w2 then
        w2:Animate({
            keyframes = { [0] = { opacity = 1 }, [0.3] = { opacity = 0.3 }, [1] = { opacity = 1 } },
            duration = 0.4,
            fillMode = "none",
        })
    end

    RefreshGridUI()
end

-- ============================================================================
-- 特殊机制：wobbleSpread（6×6 棋盘，中心 4×4 扩散）
-- 扩散由 HandleCellClick 中 Grid.SpreadOneCell 驱动
-- 此处仅做轻微视觉提示（边缘有数字的格子微微呼吸闪烁）
-- ============================================================================

function UpdateWobble(dt)
    wobbleTimer_ = wobbleTimer_ + dt
    if not gridData_ or not gridData_.isSpreadGrid then return end

    -- 每 2 秒对一个边缘数字格做一次微弱呼吸提示
    if wobbleTimer_ >= 2.0 then
        wobbleTimer_ = 0

        -- 找到所有在边缘位置（与空格相邻）的 normal 数字格
        local edgeCells = {}
        local rows = gridData_.rows
        local cols = gridData_.cols
        for i, cell in ipairs(gridData_.cells) do
            if not cell.isEmpty and cell.state == "normal" then
                local r = math.ceil(i / cols)
                local c = i - (r - 1) * cols
                -- 检查是否有相邻空格
                local dirs = {}
                if r > 1 then dirs[#dirs + 1] = (r - 2) * cols + c end
                if r < rows then dirs[#dirs + 1] = r * cols + c end
                if c > 1 then dirs[#dirs + 1] = (r - 1) * cols + (c - 1) end
                if c < cols then dirs[#dirs + 1] = (r - 1) * cols + (c + 1) end
                for _, nIdx in ipairs(dirs) do
                    if gridData_.cells[nIdx] and gridData_.cells[nIdx].isEmpty then
                        edgeCells[#edgeCells + 1] = i
                        break
                    end
                end
            end
        end

        -- 随机选一个做呼吸动画
        if #edgeCells > 0 then
            local pick = edgeCells[math.random(#edgeCells)]
            local widget = cellWidgets_[pick]
            if widget then
                widget:Animate({
                    keyframes = {
                        [0]   = { scale = 1.0 },
                        [0.5] = { scale = 1.06 },
                        [1]   = { scale = 1.0 },
                    },
                    duration = 0.6,
                    fillMode = "none",
                })
            end
        end
    end
end

-- ============================================================================
-- 特殊机制：colorFade（文字逐渐褪色）
-- ============================================================================

function UpdateColorFade(dt)
    colorFadeProgress_ = math.min(1.0, colorFadeProgress_ + dt * 0.03)  -- ~33秒从正常到完全褪色

    -- 计算当前文字颜色（从正常色 60,55,50 → 接近背景色 240,238,235）
    local t = colorFadeProgress_
    local r = math.floor(60 + (240 - 60) * t)
    local g = math.floor(55 + (238 - 55) * t)
    local b = math.floor(50 + (235 - 50) * t)

    for i, cell in ipairs(gridData_.cells) do
        if cell.state == "normal" then
            local label = uiRoot_ and uiRoot_:FindById("cellLabel_" .. i)
            if label then
                label:SetFontColor({ r, g, b, 255 })
            end
        end
    end
end

-- ============================================================================
-- 特殊机制：blindPlay（展示5秒后翻面）
-- ============================================================================

function UpdateBlindPlay(dt)
    if blindPlayRevealed_ then
        blindPlayTimer_ = blindPlayTimer_ - dt
        if blindPlayTimer_ <= 0 then
            blindPlayRevealed_ = false
            -- 翻面：隐藏所有未完成格子的文字
            for i, cell in ipairs(gridData_.cells) do
                if cell.state == "normal" then
                    local label = uiRoot_ and uiRoot_:FindById("cellLabel_" .. i)
                    if label then
                        label:SetText("？")
                        label:SetFontColor({ 160, 155, 150, 200 })
                    end
                end
            end
        else
            -- 倒计时提示（可选：最后2秒闪烁）
            if blindPlayTimer_ < 2 then
                local blink = math.sin(blindPlayTimer_ * 8) > 0
                for i, cell in ipairs(gridData_.cells) do
                    if cell.state == "normal" then
                        local label = uiRoot_ and uiRoot_:FindById("cellLabel_" .. i)
                        if label then
                            local alpha = blink and 255 or 120
                            label:SetFontColor({ 60, 55, 50, alpha })
                        end
                    end
                end
            end
        end
    end
end

-- blindPlay：正确点击后揭示该格（显示勾）
function BlindPlayRevealCell(cellIndex)
    local label = uiRoot_ and uiRoot_:FindById("cellLabel_" .. cellIndex)
    if label then
        label:SetText("✓")
        label:SetFontColor({ 120, 200, 120, 255 })
    end
end

-- blindPlay：错误点击后短暂显示该格原内容
function BlindPlayFlashCell(cellIndex)
    local cell = gridData_.cells[cellIndex]
    if not cell then return end
    local label = uiRoot_ and uiRoot_:FindById("cellLabel_" .. cellIndex)
    if label then
        label:SetText(cell.displayValue)
        label:SetFontColor({ 230, 100, 100, 255 })
        -- 0.5秒后恢复为问号
        -- 使用简单的状态标记，在 Update 中处理
    end
end

-- blindPlay：重新显示所有未完成格子的原始内容（点击后重置展示）
function BlindPlayShowAll()
    if not gridData_ then return end
    for i, cell in ipairs(gridData_.cells) do
        if cell.state == "normal" then
            local label = uiRoot_ and uiRoot_:FindById("cellLabel_" .. i)
            if label then
                label:SetText(cell.displayValue)
                label:SetFontColor({ 60, 55, 50, 255 })
            end
        end
    end
end

-- ============================================================================
-- 特殊机制：colorRestore（逐步恢复色彩）
-- ============================================================================

function ApplyColorRestoreToGrid()
    if not gridData_ then return end

    -- 两阶段机制：16个格子，前8个恢复灰度，后8个渐现山水画
    local clickCount = gridData_.currentTarget - 1  -- 已点击数（0~16）
    local halfTotal = math.floor(colorRestoreTotal_ / 2)  -- 8

    -- 阶段1进度：前8步，0→1 恢复灰度
    local phase1 = math.min(1.0, clickCount / halfTotal)
    -- 阶段2进度：后8步，0→1 渐现山水画
    local phase2 = math.max(0, math.min(1.0, (clickCount - halfTotal) / halfTotal))

    -- 阶段1：恢复方格灰度（等比例渐进）
    for i, cell in ipairs(gridData_.cells) do
        if cell.state == "normal" then
            -- 格子背景：灰 200 → 暖白 248,244,236
            local bgR = math.floor(200 + (248 - 200) * phase1)
            local bgG = math.floor(200 + (244 - 200) * phase1)
            local bgB = math.floor(200 + (236 - 200) * phase1)
            local widget = cellWidgets_[i]
            if widget then
                widget:SetStyle({ backgroundColor = { bgR, bgG, bgB, 255 } })
            end
            -- 文字颜色：深灰 150 → 正常 50,45,40
            local tcR = math.floor(150 + (50 - 150) * phase1)
            local tcG = math.floor(150 + (45 - 150) * phase1)
            local tcB = math.floor(150 + (40 - 150) * phase1)
            local label = uiRoot_ and uiRoot_:FindById("cellLabel_" .. i)
            if label then
                label:SetFontColor({ tcR, tcG, tcB, 255 })
            end
        end
    end

    -- 阶段1同步：背景从灰 → 章节原色
    if uiRoot_ then
        local chapter = Config.CHAPTERS[currentChapter_]
        local surface = chapter.colors.surface
        local gr = math.floor(180 + (surface[1] - 180) * phase1)
        local gg = math.floor(178 + (surface[2] - 178) * phase1)
        local gb = math.floor(176 + (surface[3] - 176) * phase1)
        uiRoot_:SetStyle({ backgroundColor = { gr, gg, gb, 255 } })
    end

    -- 阶段2：渐现山水画背景
    if uiRoot_ and phase2 > 0 then
        local landscapeBg = uiRoot_:FindById("landscapeBg")
        if landscapeBg then
            landscapeBg:SetStyle({ opacity = phase2 })
        end
    end
end

function HandleCellClick(cellIndex)
    if not gridData_ then return end
    if GridTransition.IsActive() then return end
    local debounceKey = "cell_" .. cellIndex
    if clickDebounce(debounceKey) then
        print(string.format("[CLICK-DIAG] DEBOUNCED cell=%d t=%.3f", cellIndex, getTime()))
        return
    end

    -- 诊断日志：打印点击详情
    local cell = gridData_.cells[cellIndex]
    local expectedValue = gridData_.targetOrder[gridData_.currentTarget]
    print(string.format("[CLICK-DIAG] ACCEPTED cell=%d val=%s expected=%s state=%s target=%d t=%.3f",
        cellIndex,
        tostring(cell and cell.value or "nil"),
        tostring(expectedValue or "nil"),
        tostring(cell and cell.state or "nil"),
        gridData_.currentTarget or -1,
        getTime()))

    -- wobbleSpread 使用专用点击判定（跳过空格）
    local result
    local chapter = Config.CHAPTERS[currentChapter_]
    local session = isFinale_ and chapter.finale or chapter.sessions[currentSession_]
    if isFinale_ and session and session.gridType == "keyword" then
        -- keyword 终幕（老张）：点哪个都行，不强制顺序
        if not cell or cell.state == "correct" then
            result = "ignore"  -- 已点过的不重复响应（不算错）
        else
            cell.state = "correct"
            gridData_.currentTarget = gridData_.currentTarget + 1
            if gridData_.currentTarget > gridData_.total then
                gridData_.completed = true
                result = "completed"
            else
                result = "correct"
            end
        end
    elseif gridData_.isSpreadGrid then
        result = Grid.HandleSpreadClick(gridData_, cellIndex)
        if result == "ignore" then return end  -- 空格点击不响应
    else
        result = Grid.HandleClick(gridData_, cellIndex)
        if result == "ignore" then return end  -- 已点正确的格子不响应
    end

    if result == "correct" then
        comboCount_ = comboCount_ + 1

        -- 音效：正确点击 / combo
        if comboCount_ >= Config.COMBO.threshold then
            PlaySFX("combo", 0.5)
        else
            PlaySFX("correct", 0.5)
        end

        -- combo 效果（暂停流失，但不显示文字）
        if comboCount_ >= Config.COMBO.threshold then
            drainPaused_ = true
            drainPauseTimer_ = Config.COMBO.drainPause
        end

        -- 点击特效（NanoVG 粒子）
        ---@diagnostic disable-next-line: redefined-local
        local chapter = Config.CHAPTERS[currentChapter_]
        local widget = cellWidgets_[cellIndex]
        if widget then
            local layout = widget:GetAbsoluteLayout()
            local hitLayout = widget:GetAbsoluteLayoutForHitTest()
            local cx = hitLayout.x + hitLayout.w / 2
            local cy = hitLayout.y + hitLayout.h / 2
            print("[FX-DIAG] cell=" .. cellIndex
                .. " absLayout=(" .. string.format("%.0f,%.0f", layout.x, layout.y) .. ")"
                .. " hitLayout=(" .. string.format("%.0f,%.0f", hitLayout.x, hitLayout.y) .. ")"
                .. " center=(" .. string.format("%.0f,%.0f", cx, cy) .. ")"
                .. " cellSize=" .. string.format("%.0f x %.0f", hitLayout.w, hitLayout.h))

            if comboCount_ >= Config.COMBO.threshold then
                Effects.Combo(cx, cy, comboCount_)
                Effects.TriggerShake(2, 0.1)
            else
                Effects.Correct(cx, cy, chapter.colors.primary, comboCount_)
            end
        end

        -- 终幕 clickResponses：显示点击对应的记忆/描述
        if isFinale_ then
            ---@diagnostic disable-next-line: redefined-local
            local session = chapter.finale
            if session and session.clickResponses then
                local response = session.clickResponses[cell.value]
                if response then
                    ShowClickResponse(response)
                end
            end
        end

        -- 特殊机制响应（正确点击时）
        local session2 = isFinale_ and chapter.finale or chapter.sessions[currentSession_]
        local mechanic = session2 and session2.specialMechanic

        if mechanic == "dynamicSwap" then
            PerformDynamicSwap()
        end

        if mechanic == "distractorFade" then
            FadeOneDistractor()
        end

        if mechanic == "colorRestore" then
            ApplyColorRestoreToGrid()
        end

        if mechanic == "blindPlay" then
            if not blindPlayRevealed_ then
                BlindPlayRevealCell(cellIndex)
            end
            -- 正确点击后重置5秒倒计时，重新显示所有未完成格子
            blindPlayTimer_ = 5.0
            blindPlayRevealed_ = true
            BlindPlayShowAll()
        end

        -- wobbleSpread：正确点击后触发一次扩散
        if mechanic == "wobbleSpread" and gridData_.isSpreadGrid then
            local fromIdx, toIdx = Grid.SpreadOneCell(gridData_)
            if fromIdx and toIdx then
                print("[SPREAD] 数字从格子 " .. fromIdx .. " 扩散到格子 " .. toIdx)
            end
        end

        -- 刷新方格 UI
        RefreshGridUI()

    elseif result == "wrong" then
        comboCount_ = 0
        PlaySFX("wrong", 0.4)

        -- 加速流失
        drainValue_ = drainValue_ - 0.03

        -- 错误点击特效 + 震动
        local widget = cellWidgets_[cellIndex]
        if widget then
            local hitLayout = widget:GetAbsoluteLayoutForHitTest()
            local cx = hitLayout.x + hitLayout.w / 2
            local cy = hitLayout.y + hitLayout.h / 2
            Effects.Wrong(cx, cy)
        end
        Effects.TriggerShake(4, 0.15)

        -- blindPlay：错误点击后也重置5秒倒计时，重新显示所有格子
        ---@diagnostic disable-next-line: redefined-local
        local chapter = Config.CHAPTERS[currentChapter_]
        local session2 = isFinale_ and chapter.finale or chapter.sessions[currentSession_]
        if session2 and session2.specialMechanic == "blindPlay" then
            if not blindPlayRevealed_ then
                BlindPlayFlashCell(cellIndex)
            end
            blindPlayTimer_ = 5.0
            blindPlayRevealed_ = true
            BlindPlayShowAll()
        end

        -- 刷新方格 UI
        RefreshGridUI()

        -- 角色反馈
        ShowCharacterReaction("wrong")

    elseif result == "completed" then
        -- 方格完成 → 完成特效 + 网格转场 → 剧情后
        PlaySFX("complete", 0.6)
        local dpr = graphics:GetDPR()
        local sw = graphics:GetWidth() / dpr
        local sh = graphics:GetHeight() / dpr
        Effects.Complete(sw, sh)
        RefreshGridUI()
        comboCount_ = 0

        GridTransition.Start({
            colorA = { 245, 242, 238, 255 },  -- 暖白（方格界面底色）
            colorB = { 0, 0, 0, 255 },        -- 黑
            onMiddle = function()
                storyPhase_ = "after"
                SetState(Config.STATES.STORY)
            end,
        })
    end
end

function UpdatePlaying(dt)
    if not gridData_ then return end

    -- 更新方格动画
    Grid.Update(gridData_, dt)

    -- 更新特殊机制
    local chapter = Config.CHAPTERS[currentChapter_]
    local session = isFinale_ and chapter.finale or chapter.sessions[currentSession_]
    local mechanic = session and session.specialMechanic

    if mechanic == "flicker" then
        UpdateFlicker(dt)
    elseif mechanic == "distractor" or mechanic == "distractorFade" then
        UpdateDistractors(dt)
    elseif mechanic == "wobbleSpread" then
        UpdateWobble(dt)
    elseif mechanic == "colorFade" then
        UpdateColorFade(dt)
    elseif mechanic == "blindPlay" then
        UpdateBlindPlay(dt)
    end
    -- colorRestore 不需要帧更新（在点击时触发）

    -- 更新进度条
    if drainPaused_ then
        drainPauseTimer_ = drainPauseTimer_ - dt
        if drainPauseTimer_ <= 0 then
            drainPaused_ = false
        end
    else
        drainValue_ = drainValue_ - drainSpeed_ * dt
    end

    -- 更新进度条 UI（安静细条）
    local barInner = uiRoot_ and uiRoot_:FindById("drainBarInner")
    if barInner then
        local pct = math.max(0, math.min(1, drainValue_))
        barInner:SetStyle({ width = string.format("%.1f%%", pct * 100) })

        -- 低于警告值时变为柔和暖红
        if pct < Config.PROGRESS.warningThreshold then
            barInner:SetStyle({ backgroundColor = { 210, 120, 100, 255 } })
        end
    end

    -- 进度条耗尽 → 温柔失败
    if drainValue_ <= 0 then
        drainValue_ = 0
        ShowFailMessage()
        return
    end

    -- 更新需要刷新的错误闪烁格子
    local needRefresh = false
    for _, cell in ipairs(gridData_.cells) do
        if cell.state == "wrong" and cell.flashTimer <= 0 then
            needRefresh = true
        end
    end
    if needRefresh then
        RefreshGridUI()
    end
end

function UpdateFlicker(dt)
    flickerTimer_ = flickerTimer_ + dt
    -- 每 2-4 秒闪烁一次
    if flickerTimer_ > 2 + math.random() * 2 then
        flickerTimer_ = 0
        -- 随机让一个未完成的格子闪烁
        local normalCells = {}
        for i, cell in ipairs(gridData_.cells) do
            if cell.state == "normal" then
                normalCells[#normalCells + 1] = i
            end
        end
        if #normalCells > 0 then
            local idx = normalCells[math.random(#normalCells)]
            local widget = cellWidgets_[idx]
            if widget then
                -- 快速闪烁动画
                widget:Animate({
                    keyframes = {
                        [0] = { opacity = 1.0 },
                        [0.3] = { opacity = 0.2 },
                        [0.6] = { opacity = 1.0 },
                        [1] = { opacity = 1.0 },
                    },
                    duration = 0.8,
                    fillMode = "none",
                })
            end
        end
    end
end

function RefreshGridUI()
    if not gridData_ or not cellWidgets_ then return end

    local chapter = Config.CHAPTERS[currentChapter_]
    local session = isFinale_ and chapter.finale or chapter.sessions[currentSession_]

    local options = {
        lowContrastEnabled = session and session.specialMechanic == "lowContrast",
        depressionSaturation = 0.3,
    }

    Grid.RefreshUI(gridData_, cellWidgets_, options)
end

-- 开发者模式：跳过当前方格，视为完成
function DevSkipGrid()
    if not isDevMode_ or not gridData_ then return end
    print("[DEV] 跳过方格")
    gridData_.completed = true
    storyPhase_ = "after"
    comboCount_ = 0
    SetState(Config.STATES.STORY)
end

function ShowCharacterReaction(reactionType)
    local label = uiRoot_ and uiRoot_:FindById("characterQuote")
    if not label then return end

    local chapter = Config.CHAPTERS[currentChapter_]
    if reactionType == "wrong" then
        local reactions = {
            "没关系，再试一次。",
            "慢慢来。",
            "不着急。",
        }
        label:SetText(chapter.character .. ": " .. reactions[math.random(#reactions)])
    end
end

-- 终幕：显示点击某个关键词/诗字后的记忆文本
function ShowClickResponse(text)
    -- 终幕：优先使用方格下方的大文字区域
    local finaleLabel = uiRoot_ and uiRoot_:FindById("finaleResponseLabel")
    local finaleBox = uiRoot_ and uiRoot_:FindById("finaleResponseBox")
    if finaleLabel and finaleBox then
        finaleLabel:SetText(text)
        finaleBox:SetStyle({ backgroundColor = { 255, 252, 245, 200 } })
        return
    end
    -- 兜底：使用底部小字
    local label = uiRoot_ and uiRoot_:FindById("characterQuote")
    if not label then return end
    label:SetText(text)
end

function ShowFailMessage()
    -- 温柔失败
    PlaySFX("fail_gentle", 0.5)
    gridData_ = nil

    if uiRoot_ then
        uiRoot_:Destroy()
        uiRoot_ = nil
    end

    local btn = Config.UI.btnPrimary
    local btn2 = Config.UI.btnSecondary
    local card = Config.UI.cardDark
    uiRoot_ = UI.Panel {
        width = "100%", height = "100%",
        backgroundColor = { 40, 38, 36, 250 },
        justifyContent = "center",
        alignItems = "center",
        gap = 20,
        children = {
            -- 内容框
            UI.Panel {
                backgroundColor = card.bg,
                borderRadius = card.radius,
                boxShadow = card.shadow,
                padding = 32,
                alignItems = "center",
                gap = 20,
                maxWidth = 320,
                children = {
                    UI.Label {
                        text = Config.PROGRESS.failMessage,
                        fontSize = 18,
                        fontFamily = "title",
                        fontColor = { 230, 225, 215, 255 },
                        textAlign = "center",
                    },
                    UI.Panel {
                        backgroundGradient = btn.gradient,
                        boxShadow = btn.shadow,
                        borderRadius = btn.radius,
                        height = btn.height,
                        paddingHorizontal = btn.paddingH,
                        alignItems = "center",
                        justifyContent = "center",
                        onClick = function()
                            if clickDebounce("retry_btn") then return end
                            PlaySFX("ui_click", 0.4)
                            GridTransition.Start({
                                colorA = { 0, 0, 0, 255 },
                                colorB = { 245, 242, 238, 255 },
                                onMiddle = function()
                                    storyPhase_ = "before"
                                    SetState(Config.STATES.PLAYING)
                                end,
                            })
                        end,
                        children = {
                            UI.Label {
                                text = "再试一次",
                                fontSize = btn.fontSize - 2,
                                fontWeight = "bold",
                                fontColor = btn.fontColor,
                            },
                        },
                    },
                    UI.Panel {
                        backgroundColor = btn2.bg,
                        borderRadius = btn2.radius,
                        borderWidth = 1,
                        borderColor = btn2.border,
                        height = btn2.height,
                        paddingHorizontal = btn2.paddingH,
                        alignItems = "center",
                        justifyContent = "center",
                        onClick = function()
                            if clickDebounce("result_back") then return end
                            PlaySFX("ui_click", 0.4)
                            GridTransition.Start({
                                colorA = { 0, 0, 0, 255 },
                                colorB = { 0, 0, 0, 255 },
                                onMiddle = function()
                                    SetState(Config.STATES.TITLE)
                                end,
                            })
                        end,
                        children = {
                            UI.Label {
                                text = "返回标题",
                                fontSize = btn2.fontSize,
                                fontColor = btn2.fontColor,
                            },
                        },
                    },
                },
            },
        },
    }
    UI.SetRoot(uiRoot_)
end

-- ============================================================================
-- 章节结尾 + 公益信息
-- ============================================================================

function BuildChapterEndUI()
    local chapter = Config.CHAPTERS[currentChapter_]
    if not chapter then return end

    local welfareLabels = {}
    for i, line in ipairs(chapter.publicWelfare) do
        local isEmptyLine = line == ""
        welfareLabels[#welfareLabels + 1] = UI.Label {
            text = isEmptyLine and " " or line,
            fontSize = isEmptyLine and 8 or 14,
            fontColor = { 220, 215, 205, isEmptyLine and 0 or 255 },
            textAlign = "center",
            whiteSpace = "normal",
            lineHeight = 1.6,
        }
    end

    -- 解锁下一章
    local nextChapterIndex = currentChapter_ + 1
    if nextChapterIndex <= #Config.CHAPTERS then
        Config.CHAPTERS[nextChapterIndex].unlocked = true
    end

    -- 构建 children 列表（避免 table.unpack 不在最后位置的陷阱）
    local chapterEndChildren = {
        -- 章节名
        UI.Label {
            text = chapter.title .. "  " .. chapter.subtitle,
            fontSize = 18,
            fontFamily = "title",
            fontColor = chapter.colors.primary,
            textAlign = "center",
            marginBottom = 24,
        },
    }
    -- 公益信息逐条添加
    for _, label in ipairs(welfareLabels) do
        chapterEndChildren[#chapterEndChildren + 1] = label
    end
    -- 继续按钮
    local isLastChapter = nextChapterIndex > #Config.CHAPTERS
    local btnText = isLastChapter and "感谢游玩" or "回到方格屋"
    local btn = Config.UI.btnPrimary
    chapterEndChildren[#chapterEndChildren + 1] = UI.Panel {
        marginTop = 40,
        alignItems = "center",
        children = {
            UI.Panel {
                backgroundGradient = btn.gradient,
                boxShadow = btn.shadow,
                borderRadius = btn.radius,
                height = btn.height,
                paddingHorizontal = btn.paddingH,
                alignItems = "center",
                justifyContent = "center",
                onClick = function()
                    if clickDebounce("chapter_next") then return end
                    PlaySFX("ui_click", 0.4)
                    GridTransition.Start({
                        colorA = { 0, 0, 0, 255 },
                        colorB = { 0, 0, 0, 255 },
                        onMiddle = function()
                            if isLastChapter then
                                -- 最后一章完成 → 先看制作人员
                                SetState(Config.STATES.CREDITS)
                            else
                                -- 推进到下一章，回据点
                                currentChapter_ = nextChapterIndex
                                currentSession_ = 1
                                isFinale_ = false
                                storyPhase_ = "before"
                                hubDay_ = hubDay_ + 1
                                SaveSystem.UpdateProgress({
                                    chapter = currentChapter_,
                                    session = 1,
                                    isFinale = false,
                                    storyPhase = "before",
                                    storyLineIndex = 1,
                                })
                                SaveSystem.AutoSave(Config)
                                SetState(Config.STATES.HUB)
                            end
                        end,
                    })
                end,
                children = {
                    UI.Label {
                        text = btnText,
                        fontSize = btn.fontSize,
                        fontWeight = "bold",
                        fontColor = btn.fontColor,
                    },
                },
            },
        },
    }

    uiRoot_ = UI.Panel {
        width = "100%", height = "100%",
        backgroundGradient = Config.UI.pageBgDark,
        justifyContent = "center",
        alignItems = "center",
        padding = 32,
        gap = 8,
        children = chapterEndChildren,
    }
    UI.SetRoot(uiRoot_)
end

-- ============================================================================
-- 据点 (HUB) —— 方格屋内景，接客 / 自由练习
-- ============================================================================

function BuildHubUI()
    local chapter = Config.CHAPTERS[currentChapter_]
    local hasStory = chapter and not allChaptersComplete_

    -- 来访者信息（当前章节当前 session 的角色）
    local visitorName = nil
    local visitorDesc = nil
    if hasStory then
        visitorName = chapter.character
        visitorDesc = chapter.characterTitle
    end

    -- 据点 UI 构建
    local btn = Config.UI.btnPrimary

    -- ================================================================
    -- 场景分层道具（环境叙事——道具为剧情服务）
    -- 层0: 方格屋背景（bg_grid_house.png，cover铺满）
    -- 层1: 暗色遮罩（增加景深感）
    -- 层2: 桌面道具层（保温杯、相框等，绝对定位）
    -- 层3: 桌面前景（fg_desk_surface.png，底部透明前景）
    -- 层5: UI 交互层（按钮、文字等）
    -- ================================================================

    -- 层2：桌面道具（绝对定位，叠在背景上、桌面前景下）
    local deskPropsChildren = {}

    -- 顶部信息栏：天数（zIndex 5，下移避免与菜单按钮重叠）
    local topBar = UI.Panel {
        position = "absolute",
        top = 0, left = 0, right = 0,
        zIndex = 5,
        flexDirection = "row",
        justifyContent = "space-between",
        alignItems = "center",
        paddingHorizontal = 20,
        paddingTop = 166,
        children = {
            UI.Label {
                text = "第 " .. hubDay_ .. " 天",
                fontSize = 13,
                fontFamily = "cute",
                fontColor = { 180, 165, 140, 220 },
            },
        },
    }

    -- 桌面区域：5×5 舒尔特卡纸道具（可点击进入自由练习）
    -- 放在左下角桌面上，直接贴在桌上；hover 时高光描边
    local deskArea = UI.Button {
        position = "absolute",
        zIndex = 5,
        bottom = "1%",
        left = "1%",
        width = 360, height = 400,
        backgroundColor = { 0, 0, 0, 1 },  -- 近透明
        hoverBackgroundColor = { 255, 255, 240, 40 },  -- hover 时微微泛光
        pressedBackgroundColor = { 255, 255, 220, 60 },
        borderRadius = 8,
        borderColor = { 0, 0, 0, 0 },  -- 默认无边框
        borderWidth = 2,
        alignItems = "center",
        justifyContent = "center",
        paddingVertical = 8,
        rotate = -3,  -- 微微歪斜，像随手放在桌上的卡纸
        transition = "all 0.2s easeOut",
        onClick = function()
            if clickDebounce("free_play") then return end
            PlaySFX("ui_click", 0.4)
            GridTransition.Start({
                colorA = { 0, 0, 0, 255 },
                colorB = { 245, 242, 238, 255 },
                onMiddle = function()
                    SetState(Config.STATES.FREE_PLAY)
                end,
            })
        end,
        children = {
            UI.Panel {
                width = 280, height = 280,
                backgroundImage = "image/5x5舒尔特数字.png",
                backgroundFit = "contain",
            },
            UI.Label {
                text = "自由练习",
                fontSize = 28,
                fontFamily = "cute",
                fontColor = { 220, 210, 190, 220 },
                marginTop = 8,
            },
        },
    }

    -- 来访者区域 / 通关后回访区域（椅子右侧，zIndex 5）
    local visitorArea
    if hasStory then
        -- 有新来访者，显示接客按钮
        local sessionLabel = ""
        local btnText = "接客"
        if currentSession_ == 1 and currentChapter_ == 1 and not isFinale_ then
            sessionLabel = "新的来访者"
            btnText = "回忆"
        elseif currentSession_ == 1 and not isFinale_ then
            sessionLabel = "新的来访者"
            btnText = "\u{201c}请进！\u{201d}"
        else
            sessionLabel = visitorName .. "  第" .. currentSession_ .. "次"
            btnText = "\u{201c}请进！\u{201d}"
            if isFinale_ then sessionLabel = visitorName .. "  最后一次" end
        end
        visitorArea = UI.Panel {
            position = "absolute",
            bottom = "32%",
            left = "50%",
            translateX = 105,  -- 椅子右侧（左移50px避免超出屏幕）
            zIndex = 5,
            alignItems = "center",
            gap = 8,
            children = {
                UI.Label {
                    text = sessionLabel,
                    fontSize = 13,
                    fontColor = { 220, 210, 190, 180 },
                    fontFamily = "cute",
                },
                UI.Panel {
                    width = 160,
                    height = 56,
                    backgroundImage = "image/ui/btn_ornamental.png",
                    backgroundFit = "contain",
                    alignItems = "center",
                    justifyContent = "center",
                    onClick = function()
                        if clickDebounce("visitor_enter") then return end
                        PlaySFX("door_open", 0.5)
                        GridTransition.Start({
                            colorA = { 0, 0, 0, 255 },
                            colorB = { 0, 0, 0, 255 },
                            onMiddle = function()
                                storyPhase_ = "before"
                                SetState(Config.STATES.STORY)
                            end,
                        })
                    end,
                    children = {
                        UI.Label {
                            text = btnText,
                            fontSize = 17,
                            fontWeight = "bold",
                            fontFamily = "cute",
                            fontColor = { 120, 90, 40, 240 },
                        },
                    },
                },
            },
        }
    else
        -- 全部通关：随机回访（同样放椅子右侧）
        visitorArea = UI.Panel {
            position = "absolute",
            bottom = "32%",
            left = "50%",
            translateX = 105,  -- 左移50px避免超出屏幕
            zIndex = 5,
            alignItems = "center",
            gap = 8,
            children = {
                UI.Label {
                    text = "今天没有预约",
                    fontSize = 13,
                    fontColor = { 180, 170, 155, 160 },
                    fontFamily = "cute",
                },
                UI.Panel {
                    backgroundGradient = {
                        type = "linear", direction = "to-bottom",
                        from = { 180, 140, 80, 255 },
                        to   = { 150, 115, 60, 255 },
                    },
                    borderRadius = btn.radius,
                    height = btn.height,
                    paddingHorizontal = btn.paddingH,
                    alignItems = "center",
                    justifyContent = "center",
                    onClick = function()
                        if clickDebounce("revisit_enter") then return end
                        PlaySFX("door_open", 0.5)
                        StartRandomRevisit()
                    end,
                    children = {
                        UI.Label {
                            text = "等等看",
                            fontSize = btn.fontSize,
                            fontWeight = "bold",
                            fontColor = { 255, 250, 240, 255 },
                        },
                    },
                },
            },
        }
    end

    -- 剧情回顾入口（仅通关后可见，桌面右下角，像一本日记本）
    local storyReviewArea
    if allChaptersComplete_ then
        storyReviewArea = UI.Button {
            position = "absolute",
            zIndex = 5,
            bottom = "1%",
            right = "1%",
            width = 200, height = 260,
            backgroundColor = { 0, 0, 0, 1 },
            hoverBackgroundColor = { 255, 255, 240, 40 },
            pressedBackgroundColor = { 255, 255, 220, 60 },
            borderRadius = 8,
            borderColor = { 0, 0, 0, 0 },
            borderWidth = 2,
            alignItems = "center",
            justifyContent = "center",
            paddingVertical = 12,
            rotate = 3,  -- 微微歪斜（和左边自由练习反向）
            transition = "all 0.2s easeOut",
            onClick = function()
                if clickDebounce("story_review") then return end
                PlaySFX("ui_click", 0.4)
                OpenStoryReviewUI()
            end,
            children = {
                UI.Label {
                    text = "\u{1f4d6}",
                    fontSize = 48,
                },
                UI.Label {
                    text = "剧情回顾",
                    fontSize = 24,
                    fontFamily = "cute",
                    fontColor = { 200, 185, 160, 220 },
                    marginTop = 8,
                },
                UI.Label {
                    text = "重温他们的故事",
                    fontSize = 11,
                    fontFamily = "cute",
                    fontColor = { 160, 150, 135, 150 },
                    marginTop = 4,
                },
            },
        }
    end

    -- 底部提示（zIndex 5）
    local bottomHint
    if allChaptersComplete_ then
        bottomHint = UI.Panel {
            position = "absolute",
            bottom = 16, left = 0, right = 0,
            zIndex = 5,
            alignItems = "center",
            children = {
                UI.Label {
                    text = "所有来访者的故事已结束。方格屋还在。",
                    fontSize = 11,
                    fontColor = { 140, 130, 120, 120 },
                    fontFamily = "cute",
                    textAlign = "center",
                },
            },
        }
    end

    -- 构建 root children（分层叠加）
    local rootChildren = {}

    -- 层0：方格屋背景（已由 root 的 backgroundImage 实现）
    -- 层1：半透明暗色遮罩（景深 + 可读性）
    rootChildren[#rootChildren + 1] = UI.Panel {
        position = "absolute",
        top = 0, left = 0, right = 0, bottom = 0,
        zIndex = 1,
        backgroundColor = { 0, 0, 0, 100 },
    }

    -- 层2：桌面前景（透明底，盖住下半部分，形成纵深感）
    rootChildren[#rootChildren + 1] = UI.Panel {
        position = "absolute",
        width = "100%",
        height = "100%",
        zIndex = 2,
        backgroundImage = "image/fg_desk_surface.png",
        backgroundFit = "cover",
    }

    -- 层3：桌面道具（保温杯、相框等，在桌面前景之上）
    if #deskPropsChildren > 0 then
        rootChildren[#rootChildren + 1] = UI.Panel {
            position = "absolute",
            top = 0, left = 0, right = 0, bottom = 0,
            zIndex = 3,
            children = deskPropsChildren,
        }
    end

    -- 层5：UI 交互元素
    rootChildren[#rootChildren + 1] = topBar
    rootChildren[#rootChildren + 1] = deskArea
    rootChildren[#rootChildren + 1] = visitorArea
    if storyReviewArea then
        rootChildren[#rootChildren + 1] = storyReviewArea
    end
    if bottomHint then
        rootChildren[#rootChildren + 1] = bottomHint
    end

    uiRoot_ = UI.Panel {
        width = "100%", height = "100%",
        backgroundImage = "image/bg_grid_house.png",
        backgroundFit = "cover",
        children = rootChildren,
    }
    UI.SetRoot(uiRoot_)
    CreateMenuButton()
    print("[HUB] 据点页构建, day=" .. hubDay_ .. " ch=" .. currentChapter_
        .. " story=" .. tostring(hasStory)
        .. " allComplete=" .. tostring(allChaptersComplete_))
end

--- 开始随机回访（通关后）
function StartRandomRevisit()
    EnterSandboxMode()

    local dialogues = Config.REVISIT.dialogues
    local chosen = dialogues[math.random(#dialogues)]

    -- 根据对话角色找到对应章节，保证角色与关卡匹配
    local matchChapter = nil
    for ci = 2, #Config.CHAPTERS do  -- 跳过序章
        if Config.CHAPTERS[ci].character == chosen.character then
            matchChapter = ci
            break
        end
    end
    -- 安全兜底：找不到就随机选一个非序章章节
    if not matchChapter then matchChapter = math.random(2, #Config.CHAPTERS) end

    -- 从该章节的 sessions 里随机选一个关卡
    local matchCh = Config.CHAPTERS[matchChapter]
    local randomSessionIdx = math.random(1, #matchCh.sessions)

    -- 设置为回访模式：先演出短对话，再做随机关卡
    currentChapter_ = matchChapter
    currentSession_ = randomSessionIdx
    isFinale_ = false
    storyPhase_ = "before"

    -- 临时覆盖 storyBefore 为回访对话
    local ch = Config.CHAPTERS[currentChapter_]
    local sess = ch.sessions[currentSession_]

    -- 保存原始 story 数据（用于恢复，使用标志位正确处理 nil 值）
    if not sess._revisitModified then
        sess._originalStoryBefore = sess.storyBefore
        sess._originalStoryAfter = sess.storyAfter
        sess._revisitModified = true
    end
    -- 构建回访对话：开头插入立绘淡入指令，否则立绘不会出现
    local revisitLines = {}
    local portraitPath = ch.art and ch.art.portrait or nil
    if portraitPath then
        table.insert(revisitLines, { portrait = portraitPath, effect = "fadeIn" })
    end
    for _, line in ipairs(chosen.lines) do
        table.insert(revisitLines, line)
    end
    sess.storyBefore = revisitLines
    -- 清空 storyAfter 避免重复剧情
    sess.storyAfter = { "今天的练习结束了。" }

    GridTransition.Start({
        colorA = { 0, 0, 0, 255 },
        colorB = { 0, 0, 0, 255 },
        onMiddle = function()
            SetState(Config.STATES.STORY)
        end,
    })
end

-- ============================================================================
-- 自由练习模式 (FREE_PLAY)
-- ============================================================================

function BuildFreePlayUI()
    local gridSize = Config.FREE_PLAY.gridSize
    freePlayTimer_ = 0
    freePlayRunning_ = false
    freePlayComplete_ = false
    freePlayStarted_ = false

    -- 生成 5×5 经典方格数据
    freePlayGridData_ = Grid.CreateData(gridSize, "classic", nil, {})
    freePlayCellWidgets_ = {}

    -- 计时标签（顶部，正计时）
    local timerLabel = UI.Label {
        id = "fpTimer",
        text = "0.000",
        fontSize = 28,
        fontFamily = "title",
        fontColor = { 255, 220, 100, 255 },
        textAlign = "center",
    }

    -- 复用关卡模式的 Grid.CreateUI 架构（触摸反馈、颜色驱动完全一致）
    local fpGap = 6
    local fpUiScale = UI.GetScale()
    local fpScreenW = graphics:GetWidth() / fpUiScale
    local fpScreenH = graphics:GetHeight() / fpUiScale
    local fpPadding = 24
    local fpAvailW = fpScreenW - 2 * fpPadding
    local fpAvailH = fpScreenH * 0.45
    local fpMaxCellW = math.floor((fpAvailW - (gridSize - 1) * fpGap) / gridSize)
    local fpMaxCellH = math.floor((fpAvailH - (gridSize - 1) * fpGap) / gridSize)
    local fpCellSize = math.min(fpMaxCellW, fpMaxCellH)
    fpCellSize = math.max(32, math.min(fpCellSize, 64))

    -- 用 Grid.CreateUI 构建方格（和关卡完全一致的触摸反馈架构）
    local gridContainer
    gridContainer, freePlayCellWidgets_ = Grid.CreateUI(freePlayGridData_, function(cellIndex)
        OnFreePlayCellClick(cellIndex)
    end, {
        cellSize = fpCellSize,
        gap = fpGap,
    })

    -- 暗牌：初始隐藏所有数字（点"开始练习"后通过 RefreshUI 显示）
    for i = 1, freePlayGridData_.total do
        local label = freePlayCellWidgets_[i] and freePlayCellWidgets_[i]:FindById("cellLabel_" .. i)
        if label then
            label:SetText("")
        end
    end

    -- "开始练习"按钮（治愈风文字按钮）
    local startBtn = UI.Label {
        id = "fpStartBtn",
        text = "开始练习",
        fontSize = 16,
        fontFamily = "cute",
        fontWeight = "bold",
        fontColor = { 180, 155, 100, 220 },
        textAlign = "center",
        pointerEvents = "auto",
        paddingVertical = 10,
        paddingHorizontal = 16,
        marginTop = 10,
        onClick = function()
            if clickDebounce("fp_start") then return end
            PlaySFX("ui_click", 0.4)
            StartFreePlayRound()
        end,
        onPointerEnter = function(_, self)
            self:SetFontColor({ 210, 170, 60, 255 })
        end,
        onPointerLeave = function(_, self)
            self:SetFontColor({ 180, 155, 100, 220 })
        end,
    }

    -- 提示文字
    local hintLabel = UI.Label {
        id = "fpHint",
        text = "准备好了就点击开始",
        fontSize = 12,
        fontFamily = "cute",
        fontColor = { 160, 150, 140, 200 },
        marginTop = 8,
    }

    -- 排行榜区域
    local leaderboardArea = UI.Panel {
        id = "fpLeaderboard",
        width = "90%",
        maxWidth = 320,
        marginTop = 16,
        gap = 4,
        children = {
            UI.Label {
                text = "排行榜",
                fontSize = 13,
                fontFamily = "title",
                fontColor = { 140, 120, 90, 255 },
                textAlign = "center",
                marginBottom = 4,
            },
            UI.Label {
                id = "fpLeaderboardLoading",
                text = "加载中...",
                fontSize = 11,
                fontColor = { 140, 130, 120, 200 },
                textAlign = "center",
            },
        },
    }

    -- 返回按钮（onClick 必须在 Panel 上，Label 不响应点击）
    local backBtn = UI.Panel {
        marginTop = 12,
        paddingVertical = 8,
        paddingHorizontal = 16,
        onClick = function()
            if clickDebounce("fp_back") then return end
            PlaySFX("ui_click", 0.3)
            -- SetState(HUB) 会自动恢复快照 + 解除存档保护 + RestoreRevisitStories
            GridTransition.Start({
                colorA = { 245, 242, 238, 255 },
                colorB = { 0, 0, 0, 255 },
                onMiddle = function()
                    SetState(Config.STATES.HUB)
                end,
            })
        end,
        children = {
            UI.Label {
                text = "结束练习",
                fontSize = 13,
                fontFamily = "cute",
                fontColor = { 180, 170, 155, 200 },
            },
        },
    }

    uiRoot_ = UI.Panel {
        width = "100%", height = "100%",
        backgroundGradient = Config.UI.pageBgLight,
        alignItems = "center",
        justifyContent = "center",
        gap = 8,
        children = {
            timerLabel,
            gridContainer,
            startBtn,
            hintLabel,
            leaderboardArea,
            backBtn,
        },
    }
    UI.SetRoot(uiRoot_)

    -- 异步加载排行榜
    LoadLeaderboard()

    print("[FreePlay] 自由练习页构建, gridSize=" .. gridSize)
end

--- 恢复被回访模式临时覆盖的 story 数据
function RestoreRevisitStories()
    for ci = 1, #Config.CHAPTERS do
        local ch = Config.CHAPTERS[ci]
        for si = 1, #ch.sessions do
            local sess = ch.sessions[si]
            if sess._revisitModified then
                sess.storyBefore = sess._originalStoryBefore
                sess.storyAfter = sess._originalStoryAfter
                sess._originalStoryBefore = nil
                sess._originalStoryAfter = nil
                sess._revisitModified = nil
            end
        end
    end
end

--- 自由练习格子点击
--- 翻牌开始——显示所有数字，开始计时
function StartFreePlayRound()
    -- "再来一次"：重建整个自由练习页面（新数据 + 新控件绑定）
    if freePlayComplete_ then
        BuildFreePlayUI()
        -- BuildFreePlayUI 重置了所有状态，继续走下面的启动流程
    elseif freePlayStarted_ then
        return  -- 正在进行中，不重复开始
    end

    freePlayStarted_ = true
    freePlayRunning_ = true
    freePlayComplete_ = false
    freePlayTimer_ = 0  -- 正计时从 0 开始

    -- 翻牌：RefreshUI 会根据 cell.state 显示数字（normal → 显示 displayValue）
    if freePlayGridData_ and freePlayCellWidgets_ then
        Grid.RefreshUI(freePlayGridData_, freePlayCellWidgets_)
    end

    -- 隐藏开始按钮
    local startBtn = uiRoot_ and uiRoot_:FindById("fpStartBtn")
    if startBtn then
        startBtn:SetVisible(false)
    end

    -- 更新提示
    local hint = uiRoot_ and uiRoot_:FindById("fpHint")
    if hint then
        hint:SetText("从 1 开始依次点击")
    end

    print("[FreePlay] 翻牌开始，正计时")
end

--- 自由练习格子点击
function OnFreePlayCellClick(idx)
    if not freePlayStarted_ then return end
    if freePlayComplete_ then return end

    -- 防抖（和关卡模式完全一致）
    local debounceKey = "fp_cell_" .. idx
    if clickDebounce(debounceKey) then return end

    -- 走 Grid.HandleClick：状态判定 + cell.state 标记全部由 Grid 模块完成
    -- Grid.HandleClick 内部已有 cell.state=="correct" 保护（防 Touch+Mouse 双击）
    local result = Grid.HandleClick(freePlayGridData_, idx)
    if result == "ignore" then return end

    if result == "correct" then
        PlaySFX("correct", 0.5)

        -- 更新提示
        local hint = uiRoot_ and uiRoot_:FindById("fpHint")
        if hint then
            hint:SetText("下一个: " .. Grid.GetCurrentTargetValue(freePlayGridData_))
        end

    elseif result == "completed" then
        freePlayComplete_ = true
        freePlayRunning_ = false
        PlaySFX("complete", 0.6)

        -- 正计时：freePlayTimer_ 本身就是耗时
        local hint = uiRoot_ and uiRoot_:FindById("fpHint")
        if hint then
            hint:SetText("完成! 用时 " .. string.format("%.3f", freePlayTimer_) .. " 秒")
        end

        local timerLabel = uiRoot_ and uiRoot_:FindById("fpTimer")
        if timerLabel then
            timerLabel:SetText(string.format("%.3f", freePlayTimer_))
            timerLabel:SetFontColor({ 120, 200, 120, 255 })
        end

        local startBtn = uiRoot_ and uiRoot_:FindById("fpStartBtn")
        if startBtn then
            startBtn:SetText("再来一次")
            startBtn:SetVisible(true)
        end

        SubmitFreePlayScore()

    elseif result == "wrong" then
        PlaySFX("wrong", 0.4)
        -- Grid.HandleClick 已设置 cell.state="wrong" + flashTimer=0.4
        -- 颜色由 Grid.RefreshUI 在 UpdateFreePlay 中每帧驱动，无需手动 SetStyle
    end
end

--- 自由练习帧更新
function UpdateFreePlay(dt)
    -- 1. Grid 动画更新（错误闪烁 flashTimer 递减 → 自动恢复 normal）
    -- 暗牌守卫：未点"开始练习"前不执行 Update/RefreshUI，避免覆盖隐藏的数字
    if freePlayStarted_ and freePlayGridData_ then
        Grid.Update(freePlayGridData_, dt)
    end

    -- 2. 状态驱动颜色刷新（和关卡完全一致：correct=绿, wrong=红, normal=纸质纹理）
    if freePlayStarted_ and freePlayGridData_ and freePlayCellWidgets_ then
        Grid.RefreshUI(freePlayGridData_, freePlayCellWidgets_)
    end

    -- 3. 正计时
    if freePlayRunning_ and not freePlayComplete_ then
        freePlayTimer_ = freePlayTimer_ + dt
        local timerLabel = uiRoot_ and uiRoot_:FindById("fpTimer")
        if timerLabel then
            timerLabel:SetText(string.format("%.3f", freePlayTimer_))
        end
    end
end

--- 提交自由练习成绩
function SubmitFreePlayScore()
    if not clientCloud then
        print("[FreePlay] clientCloud 不可用，跳过成绩提交")
        return
    end

    local ms = math.floor(freePlayTimer_ * 1000)
    local key = Config.FREE_PLAY.leaderboardKey

    -- 先读取当前最佳，只在更好时提交
    clientCloud:Get(key, {
        ok = function(values, iscores)
            local currentBest = iscores[key]
            if not currentBest or ms < currentBest then
                clientCloud:SetInt(key, ms, {
                    ok = function()
                        print("[FreePlay] 成绩已提交: " .. ms .. "ms (新纪录!)")
                        -- 刷新排行榜
                        LoadLeaderboard()
                    end,
                    error = function(code, reason)
                        print("[FreePlay] 提交失败: " .. tostring(reason))
                    end,
                })
            else
                print("[FreePlay] 未刷新纪录: " .. ms .. "ms >= " .. currentBest .. "ms")
                -- 仍然刷新排行榜显示
                LoadLeaderboard()
            end
        end,
        error = function()
            -- 没有历史记录，直接提交
            clientCloud:SetInt(key, ms, {
                ok = function()
                    print("[FreePlay] 首次成绩提交: " .. ms .. "ms")
                    LoadLeaderboard()
                end,
            })
        end,
    })
end

--- 加载排行榜
function LoadLeaderboard()
    if not clientCloud then
        print("[FreePlay] clientCloud 不可用，跳过排行榜加载")
        local loadingLabel = uiRoot_ and uiRoot_:FindById("fpLeaderboardLoading")
        if loadingLabel then
            loadingLabel:SetText("排行榜不可用")
        end
        return
    end

    local key = Config.FREE_PLAY.leaderboardKey
    clientCloud:GetRankList(key, 0, 10, true, {
        ok = function(rankList)
            if not rankList or #rankList == 0 then
                local loadingLabel = uiRoot_ and uiRoot_:FindById("fpLeaderboardLoading")
                if loadingLabel then
                    loadingLabel:SetText("暂无记录")
                end
                return
            end

            -- 收集 userId 查询昵称
            local userIds = {}
            local entries = {}
            for i, item in ipairs(rankList) do
                local timeMs = item.iscore[key] or 0
                table.insert(entries, {
                    rank = i,
                    userId = item.player,
                    timeMs = timeMs,
                    isMe = item.player == clientCloud.userId,
                })
                table.insert(userIds, item.player)
            end

            -- 查询昵称
            GetUserNickname({
                userIds = userIds,
                onSuccess = function(nicknames)
                    local nameMap = {}
                    for _, info in ipairs(nicknames) do
                        nameMap[info.userId] = info.nickname or "玩家"
                    end
                    for _, entry in ipairs(entries) do
                        entry.nickname = nameMap[entry.userId] or "玩家"
                    end
                    RenderLeaderboard(entries)
                end,
                onError = function()
                    -- 昵称查询失败，用 ID 代替
                    for _, entry in ipairs(entries) do
                        entry.nickname = "玩家" .. tostring(entry.userId):sub(-4)
                    end
                    RenderLeaderboard(entries)
                end,
            })
        end,
        error = function(code, reason)
            print("[FreePlay] 排行榜加载失败: " .. tostring(reason))
            local loadingLabel = uiRoot_ and uiRoot_:FindById("fpLeaderboardLoading")
            if loadingLabel then
                loadingLabel:SetText("加载失败")
            end
        end,
    })
end

--- 渲染排行榜到 UI
function RenderLeaderboard(entries)
    local container = uiRoot_ and uiRoot_:FindById("fpLeaderboard")
    if not container then return end

    -- 清空并重建
    container:ClearChildren()

    container:AddChild(UI.Label {
        text = "排行榜",
        fontSize = 13,
        fontFamily = "title",
        fontColor = { 140, 120, 90, 255 },
        textAlign = "center",
        marginBottom = 6,
    })

    for _, entry in ipairs(entries) do
        local timeSec = entry.timeMs / 1000
        local timeStr = string.format("%.3f秒", timeSec)
        local rankIcon = ""
        if entry.rank == 1 then rankIcon = "1"
        elseif entry.rank == 2 then rankIcon = "2"
        elseif entry.rank == 3 then rankIcon = "3"
        else rankIcon = tostring(entry.rank) end

        local nameColor = entry.isMe and { 180, 140, 40, 255 } or { 100, 90, 75, 255 }
        local bgColor = entry.isMe and { 200, 170, 60, 30 } or { 0, 0, 0, 0 }

        container:AddChild(UI.Panel {
            flexDirection = "row",
            width = "100%",
            alignItems = "center",
            paddingVertical = 3,
            paddingHorizontal = 8,
            backgroundColor = bgColor,
            borderRadius = 4,
            children = {
                UI.Label {
                    text = rankIcon,
                    fontSize = 12,
                    fontWeight = "bold",
                    fontColor = { 120, 105, 80, 255 },
                    width = 24,
                },
                UI.Label {
                    text = entry.nickname .. (entry.isMe and " (我)" or ""),
                    fontSize = 12,
                    fontColor = nameColor,
                    flex = 1,
                    flexShrink = 1,
                },
                UI.Label {
                    text = timeStr,
                    fontSize = 12,
                    fontFamily = "title",
                    fontColor = { 140, 125, 90, 255 },
                },
            },
        })
    end
end

-- ============================================================================
-- 制作人员 / 结束画面
-- ============================================================================

function BuildCreditsUI()
    local function onCreditsClick()
        PlaySFX("ui_click", 0.3)
        GridTransition.Start({
            colorA = { 0, 0, 0, 255 },
            colorB = { 0, 0, 0, 255 },
            onMiddle = function()
                -- 通关后回到据点（据点仍可用，有回访和自由练习）
                allChaptersComplete_ = true
                -- 存档记录"全部通关"状态
                SaveSystem.UpdateProgress({
                    chapter = currentChapter_,
                    session = currentSession_,
                    isFinale = isFinale_,
                    storyPhase = "complete",
                    storyLineIndex = 1,
                    allChaptersComplete = true,
                })
                SaveSystem.AutoSave(Config)
                SetState(Config.STATES.HUB)
            end,
        })
    end

    uiRoot_ = UI.Panel {
        width = "100%", height = "100%",
        backgroundGradient = Config.UI.pageBgDark,
        justifyContent = "center",
        alignItems = "center",
        gap = 16,
        padding = 32,
        children = {
            UI.Label {
                text = "感谢游玩",
                fontSize = 28,
                fontFamily = "title",
                fontColor = Config.COLORS.accent,
                textAlign = "center",
            },
            UI.Label {
                text = Config.TITLE,
                fontSize = 16,
                fontFamily = "title",
                fontColor = { 200, 195, 190, 255 },
                textAlign = "center",
            },
            UI.Label {
                text = "谢谢你，记住了他们",
                fontSize = 13,
                fontFamily = "cute",
                fontColor = Config.COLORS.textMuted,
                textAlign = "center",
                marginTop = 8,
            },
            UI.Label {
                text = "如果身边有人需要帮助，请拨打：\n心理援助热线 400-161-9995\n北京心理危机研究与干预中心 010-82951332",
                fontSize = 12,
                fontColor = { 160, 155, 150, 200 },
                textAlign = "center",
                whiteSpace = "normal",
                lineHeight = 1.8,
                marginTop = 24,
            },
            UI.Label {
                text = "点击任意位置回到方格屋",
                fontSize = 11,
                fontColor = { 100, 100, 100, 200 },
                marginTop = 40,
            },
            -- 全屏透明点击层（确保任意位置点击都能响应）
            UI.Panel {
                position = "absolute",
                width = "100%", height = "100%",
                left = 0, top = 0,
                zIndex = 10,
                backgroundColor = { 0, 0, 0, 1 },  -- 近透明，但可点击
                onClick = onCreditsClick,
            },
        },
    }
    UI.SetRoot(uiRoot_)
end

-- ============================================================================
-- 暂停菜单 + 存读档系统 UI
-- ============================================================================

--- 在 STORY / PLAYING 状态下创建左上角菜单按钮
function CreateMenuButton()
    if menuButton_ then return end

    menuButton_ = UI.Panel {
        position = "absolute",
        left = 12,
        top = 12,
        zIndex = 50,
        width = 40,
        height = 40,
        backgroundColor = { 0, 0, 0, 100 },
        borderRadius = 20,
        justifyContent = "center",
        alignItems = "center",
        onClick = function()
            if clickDebounce("menu_btn") then return end
            PlaySFX("ui_click", 0.4)
            if pauseMenuOpen_ then
                ClosePauseMenu()
            else
                OpenPauseMenu()
            end
        end,
        children = {
            UI.Label {
                text = "≡",
                fontSize = 22,
                fontColor = { 255, 255, 255, 220 },
                textAlign = "center",
            },
        },
    }
    if uiRoot_ then uiRoot_:AddChild(menuButton_) end
end

--- 打开暂停菜单
function OpenPauseMenu()
    if pauseMenuOpen_ then return end
    pauseMenuOpen_ = true

    local btn = Config.UI.btnPrimary
    local btn2 = Config.UI.btnSecondary

    pauseOverlay_ = UI.Panel {
        position = "absolute",
        width = "100%",
        height = "100%",
        zIndex = 100,
        backgroundColor = { 0, 0, 0, 160 },
        justifyContent = "center",
        alignItems = "center",
        onClick = function()
            -- 点击空白区域关闭
            if clickDebounce("pause_overlay") then return end
            ClosePauseMenu()
        end,
        children = {
            UI.Panel {
                backgroundColor = { 45, 42, 40, 250 },
                borderRadius = 16,
                padding = 28,
                gap = 14,
                alignItems = "center",
                minWidth = 220,
                onClick = function() end,  -- 阻止冒泡关闭
                children = {
                    UI.Label {
                        text = "暂停",
                        fontSize = 20,
                        fontFamily = "title",
                        fontColor = { 220, 215, 205, 255 },
                        textAlign = "center",
                        marginBottom = 8,
                    },
                    -- 继续游戏
                    MakePauseButton("继续游戏", btn, function()
                        ClosePauseMenu()
                    end),
                    -- 存档
                    MakePauseButton("存档", btn2, function()
                        ClosePauseMenu()
                        OpenSaveLoadUI("save")
                    end),
                    -- 读档
                    MakePauseButton("读档", btn2, function()
                        ClosePauseMenu()
                        OpenSaveLoadUI("load")
                    end),
                    -- 开发者跳关（仅开发者可见）
                    isDevMode_ and MakePauseButton("跳关 (DEV)", btn2, function()
                        ClosePauseMenu()
                        OpenDevJumpUI()
                    end),
                    -- 设置
                    MakePauseButton("设置", btn2, function()
                        ClosePauseMenu()
                        OpenSettingsUI()
                    end),
                    -- 返回标题
                    UI.Panel {
                        marginTop = 8,
                        onClick = function()
                            if clickDebounce("pause_返回标题") then return end
                            PlaySFX("ui_click", 0.4)
                            -- 返回前立即存档，然后网格转场
                            SaveSystem.SaveNow(function()
                                hasSaveData_ = SaveSystem.HasSave()
                                GridTransition.Start({
                                    colorA = { 0, 0, 0, 255 },
                                    colorB = { 0, 0, 0, 255 },
                                    onMiddle = function()
                                        SetState(Config.STATES.TITLE)
                                    end,
                                })
                            end)
                        end,
                        children = {
                            UI.Label {
                                text = "返回标题",
                                fontSize = 13,
                                fontColor = { 180, 120, 100, 220 },
                                textAlign = "center",
                            },
                        },
                    },
                },
            },
        },
    }
    if uiRoot_ then uiRoot_:AddChild(pauseOverlay_) end
end

--- 关闭暂停菜单
function ClosePauseMenu()
    pauseMenuOpen_ = false
    if pauseOverlay_ then
        pauseOverlay_:Destroy()
        pauseOverlay_ = nil
    end
end

--- 暂停菜单按钮工厂
function MakePauseButton(text, style, onClick)
    local wrappedClick = function()
        if clickDebounce("pause_" .. text) then return end
        PlaySFX("ui_click", 0.4)
        onClick()
    end
    if style.gradient then
        return UI.Panel {
            backgroundGradient = style.gradient,
            boxShadow = style.shadow,
            borderRadius = style.radius or 10,
            height = style.height or 42,
            paddingHorizontal = style.paddingH or 40,
            width = 200,
            alignItems = "center",
            justifyContent = "center",
            onClick = wrappedClick,
            children = {
                UI.Label {
                    text = text,
                    fontSize = style.fontSize or 15,
                    fontWeight = "bold",
                    fontColor = style.fontColor or { 255, 255, 255, 255 },
                    textAlign = "center",
                },
            },
        }
    else
        return UI.Panel {
            backgroundColor = style.bg or { 60, 58, 55, 255 },
            borderRadius = style.radius or 10,
            borderWidth = 1,
            borderColor = style.border or { 100, 95, 90, 255 },
            height = style.height or 42,
            paddingHorizontal = style.paddingH or 40,
            width = 200,
            alignItems = "center",
            justifyContent = "center",
            onClick = wrappedClick,
            children = {
                UI.Label {
                    text = text,
                    fontSize = style.fontSize or 15,
                    fontColor = style.fontColor or { 200, 195, 190, 255 },
                    textAlign = "center",
                },
            },
        }
    end
end

-- ============================================================================
-- 存读档界面
-- ============================================================================

--- 打开存读档界面
---@param mode string "save" / "load"
function OpenSaveLoadUI(mode)
    saveLoadMode_ = mode

    -- 获取所有槽位元数据后构建 UI
    SaveSystem.FetchAllSlotMeta(function(meta)
        BuildSaveLoadOverlay(mode, meta)
    end)
end

--- 关闭存读档界面
function CloseSaveLoadUI()
    saveLoadMode_ = nil
    if saveLoadOverlay_ then
        saveLoadOverlay_:Destroy()
        saveLoadOverlay_ = nil
    end
end

--- 构建存读档覆盖层
---@param mode string "save" / "load"
---@param meta table 元数据
function BuildSaveLoadOverlay(mode, meta)
    if saveLoadOverlay_ then
        saveLoadOverlay_:Destroy()
        saveLoadOverlay_ = nil
    end

    local title = mode == "save" and "存档" or "读档"
    local slots = meta and meta.slots or {}

    -- 构建 7 个槽位卡片（auto + 1~6）
    local slotCards = {}

    -- 自动存档槽（只可读取，不可手动保存）
    local autoSummary = slots["auto"]
    slotCards[#slotCards + 1] = BuildSlotCard("auto", autoSummary, mode)

    -- 手动槽 1~6
    for i = 1, 6 do
        local summary = slots[tostring(i)]
        slotCards[#slotCards + 1] = BuildSlotCard(tostring(i), summary, mode)
    end

    saveLoadOverlay_ = UI.Panel {
        position = "absolute",
        width = "100%",
        height = "100%",
        zIndex = 110,
        backgroundColor = { 0, 0, 0, 180 },
        justifyContent = "center",
        alignItems = "center",
        onClick = function()
            if clickDebounce("saveload_overlay") then return end
            CloseSaveLoadUI()
        end,
        children = {
            UI.Panel {
                backgroundColor = { 40, 38, 36, 250 },
                borderRadius = 16,
                padding = 20,
                gap = 8,
                alignItems = "center",
                maxWidth = 340,
                maxHeight = "85%",
                overflow = "scroll",
                onClick = function() end,  -- 阻止冒泡
                children = {
                    -- 标题栏
                    UI.Panel {
                        width = "100%",
                        flexDirection = "row",
                        justifyContent = "space-between",
                        alignItems = "center",
                        marginBottom = 8,
                        children = {
                            UI.Label {
                                text = title,
                                fontSize = 18,
                                fontFamily = "title",
                                fontColor = { 220, 215, 205, 255 },
                            },
                            UI.Panel {
                                width = 32,
                                height = 32,
                                borderRadius = 16,
                                backgroundColor = { 80, 75, 70, 200 },
                                justifyContent = "center",
                                alignItems = "center",
                                onClick = function()
                                    if clickDebounce("saveload_close") then return end
                                    PlaySFX("ui_click", 0.4)
                                    CloseSaveLoadUI()
                                end,
                                children = {
                                    UI.Label {
                                        text = "✕",
                                        fontSize = 14,
                                        fontColor = { 200, 200, 200, 255 },
                                        textAlign = "center",
                                    },
                                },
                            },
                        },
                    },
                    -- 槽位列表
                    table.unpack(slotCards),
                },
            },
        },
    }
    if uiRoot_ then uiRoot_:AddChild(saveLoadOverlay_) end
end

--- 构建单个槽位卡片
---@param slotId string "auto" / "1"-"6"
---@param summary table|nil 槽位摘要
---@param mode string "save" / "load"
function BuildSlotCard(slotId, summary, mode)
    local isAuto = (slotId == "auto")
    local isEmpty = (summary == nil or next(summary) == nil)
    local label = isAuto and "自动存档" or ("存档 " .. slotId)

    -- 摘要信息
    local infoText = ""
    if not isEmpty then
        local chName = summary.chapterName or ""
        local ssName = summary.sessionName or ""
        local phase = summary.storyPhase or ""
        local phaseLabel = ""
        if phase == "before" then phaseLabel = "剧情前"
        elseif phase == "after" then phaseLabel = "剧情后"
        elseif phase == "playing" then phaseLabel = "方格中"
        end
        infoText = chName .. " " .. ssName
        if phaseLabel ~= "" then infoText = infoText .. " · " .. phaseLabel end

        -- 时间
        local savedAt = summary.savedAt or 0
        if savedAt > 0 then
            local ok, timeStr = pcall(function()
                return os.date("%m/%d %H:%M", savedAt)
            end)
            if ok then
                infoText = infoText .. "\n" .. timeStr
            end
        end
    else
        infoText = "空"
    end

    -- 卡片颜色
    local bgColor = isEmpty and { 55, 52, 50, 200 } or { 65, 60, 56, 255 }
    local borderColor = isAuto and { 120, 160, 200, 150 } or { 90, 85, 80, 200 }

    -- 点击行为
    local canClick = true
    if mode == "save" and isAuto then
        canClick = false  -- 自动存档槽不可手动保存
    end
    if mode == "load" and isEmpty then
        canClick = false  -- 空槽不可读取
    end

    return UI.Panel {
        width = 280,
        padding = 12,
        backgroundColor = bgColor,
        borderRadius = 10,
        borderWidth = 1,
        borderColor = borderColor,
        flexDirection = "row",
        alignItems = "center",
        gap = 10,
        opacity = canClick and 1.0 or 0.5,
        onClick = canClick and function()
            if clickDebounce("slot_" .. slotId) then return end
            PlaySFX("ui_click", 0.4)
            if mode == "save" then
                -- 手动存档
                SaveSystem.SaveToSlot(slotId, Config, function(ok)
                    if ok then
                        print("[Save] 手动存档成功: 槽位 " .. slotId)
                        -- 刷新界面
                        CloseSaveLoadUI()
                        OpenSaveLoadUI("save")
                    end
                end)
            else
                -- 读档
                SaveSystem.LoadSlot(slotId, function(ok, data)
                    if ok and data then
                        CloseSaveLoadUI()
                        RestoreFromSave()
                    end
                end)
            end
        end or nil,
        children = {
            -- 槽位标签
            UI.Panel {
                flexShrink = 0,
                children = {
                    UI.Label {
                        text = label,
                        fontSize = 13,
                        fontWeight = isAuto and "bold" or "normal",
                        fontColor = isAuto and { 140, 180, 220, 255 } or { 200, 195, 190, 255 },
                    },
                },
            },
            -- 摘要信息
            UI.Panel {
                flexGrow = 1,
                flexShrink = 1,
                children = {
                    UI.Label {
                        text = infoText,
                        fontSize = 11,
                        fontColor = isEmpty and { 120, 115, 110, 180 } or { 180, 175, 170, 255 },
                        whiteSpace = "normal",
                        lineHeight = 1.4,
                    },
                },
            },
            -- 自动存档标记
            isAuto and (mode == "save") and UI.Label {
                text = "只读",
                fontSize = 10,
                fontColor = { 140, 135, 130, 150 },
            } or nil,
        },
    }
end


-- ============================================================================
-- 开发者跳关系统
-- ============================================================================

---@type Panel|nil
local devJumpOverlay_ = nil

function CloseDevJumpUI()
    if devJumpOverlay_ then
        devJumpOverlay_:Destroy()
        devJumpOverlay_ = nil
    end
end

function OpenDevJumpUI()
    if not isDevMode_ then return end
    CloseDevJumpUI()

    local chapters = Config.CHAPTERS
    local listChildren = {}

    for ci = 1, #chapters do
        local ch = chapters[ci]
        local chTitle = (ch.title or ("Ch" .. ch.id)) .. (ch.subtitle and (" · " .. ch.subtitle) or "")

        -- 章节标题
        listChildren[#listChildren + 1] = UI.Panel {
            width = "100%",
            backgroundColor = { 80, 75, 65, 200 },
            borderRadius = 6,
            paddingVertical = 6,
            paddingHorizontal = 12,
            marginTop = ci > 1 and 10 or 0,
            children = {
                UI.Label {
                    text = chTitle,
                    fontSize = 14,
                    fontWeight = "bold",
                    fontColor = { 255, 220, 160, 255 },
                },
            },
        }

        -- 每个疗程按钮
        local sessions = ch.sessions or {}
        for si = 1, #sessions do
            local sess = sessions[si]
            local label = "疗程 " .. si
            -- 用闭包捕获 ci, si
            local capturedCi, capturedSi = ci, si
            listChildren[#listChildren + 1] = UI.Panel {
                width = "100%",
                flexDirection = "row",
                gap = 8,
                paddingLeft = 16,
                children = {
                    -- storyBefore
                    UI.Panel {
                        flex = 1,
                        backgroundColor = { 60, 80, 100, 200 },
                        borderRadius = 5,
                        paddingVertical = 8,
                        paddingHorizontal = 10,
                        onClick = function()
                            DevJumpTo(capturedCi, capturedSi, false, "before")
                        end,
                        children = {
                            UI.Label {
                                text = label .. " 剧情前",
                                fontSize = 12,
                                fontColor = { 200, 220, 255, 255 },
                                textAlign = "center",
                            },
                        },
                    },
                    -- playing
                    UI.Panel {
                        flex = 1,
                        backgroundColor = { 60, 100, 70, 200 },
                        borderRadius = 5,
                        paddingVertical = 8,
                        paddingHorizontal = 10,
                        onClick = function()
                            DevJumpTo(capturedCi, capturedSi, false, "playing")
                        end,
                        children = {
                            UI.Label {
                                text = label .. " 方格",
                                fontSize = 12,
                                fontColor = { 200, 255, 220, 255 },
                                textAlign = "center",
                            },
                        },
                    },
                    -- storyAfter
                    UI.Panel {
                        flex = 1,
                        backgroundColor = { 100, 70, 60, 200 },
                        borderRadius = 5,
                        paddingVertical = 8,
                        paddingHorizontal = 10,
                        onClick = function()
                            DevJumpTo(capturedCi, capturedSi, false, "after")
                        end,
                        children = {
                            UI.Label {
                                text = label .. " 剧情后",
                                fontSize = 12,
                                fontColor = { 255, 220, 200, 255 },
                                textAlign = "center",
                            },
                        },
                    },
                },
            }
        end

        -- 终幕按钮（如果有）
        if ch.finale then
            listChildren[#listChildren + 1] = UI.Panel {
                width = "100%",
                flexDirection = "row",
                gap = 8,
                paddingLeft = 16,
                children = {
                    UI.Panel {
                        flex = 1,
                        backgroundColor = { 120, 80, 50, 200 },
                        borderRadius = 5,
                        paddingVertical = 8,
                        paddingHorizontal = 10,
                        onClick = function()
                            local capturedCi2 = ci
                            DevJumpTo(capturedCi2, 1, true, "before")
                        end,
                        children = {
                            UI.Label {
                                text = "终幕 剧情前",
                                fontSize = 12,
                                fontColor = { 255, 200, 160, 255 },
                                textAlign = "center",
                            },
                        },
                    },
                    UI.Panel {
                        flex = 1,
                        backgroundColor = { 120, 100, 40, 200 },
                        borderRadius = 5,
                        paddingVertical = 8,
                        paddingHorizontal = 10,
                        onClick = function()
                            local capturedCi2 = ci
                            DevJumpTo(capturedCi2, 1, true, "playing")
                        end,
                        children = {
                            UI.Label {
                                text = "终幕 方格",
                                fontSize = 12,
                                fontColor = { 255, 240, 180, 255 },
                                textAlign = "center",
                            },
                        },
                    },
                },
            }
        end
    end

    devJumpOverlay_ = UI.Panel {
        position = "absolute",
        width = "100%",
        height = "100%",
        zIndex = 200,
        backgroundColor = { 0, 0, 0, 200 },
        justifyContent = "center",
        alignItems = "center",
        onClick = function()
            if clickDebounce("devjump_overlay") then return end
            CloseDevJumpUI()
        end,
        children = {
            UI.Panel {
                backgroundColor = { 35, 32, 30, 250 },
                borderRadius = 14,
                padding = 20,
                maxHeight = "80%",
                width = 420,
                gap = 6,
                overflow = "scroll",
                onClick = function() end,  -- 阻止冒泡
                children = (function()
                    local c = {}
                    -- 标题
                    c[#c + 1] = UI.Label {
                        text = "开发者跳关",
                        fontSize = 18,
                        fontWeight = "bold",
                        fontColor = { 255, 200, 100, 255 },
                        textAlign = "center",
                        marginBottom = 10,
                    }
                    -- 当前位置
                    c[#c + 1] = UI.Label {
                        text = "当前: Ch" .. currentChapter_ .. " S" .. currentSession_
                            .. " " .. storyPhase_ .. (isFinale_ and " (终幕)" or ""),
                        fontSize = 11,
                        fontColor = { 180, 175, 165, 200 },
                        textAlign = "center",
                        marginBottom = 6,
                    }
                    for i = 1, #listChildren do
                        c[#c + 1] = listChildren[i]
                    end
                    return c
                end)(),
            },
        },
    }
    if uiRoot_ then uiRoot_:AddChild(devJumpOverlay_) end
end

--- 跳转到指定章节/疗程
function DevJumpTo(chapterIdx, sessionIdx, isFinale, phase)
    if not isDevMode_ then return end
    if clickDebounce("dev_jump") then return end
    print("[DEV] 跳转: Ch" .. chapterIdx .. " S" .. sessionIdx
        .. " finale=" .. tostring(isFinale) .. " phase=" .. phase)

    CloseDevJumpUI()

    -- Dev跳关允许写存档（开发调试用，跳到哪存到哪）
    currentChapter_ = chapterIdx
    currentSession_ = sessionIdx
    isFinale_ = isFinale
    storyPhase_ = (phase == "playing") and "playing" or phase

    -- 更新 hubDay
    hubDay_ = CalculateHubDay()

    -- 跳转到对应状态
    if phase == "before" then
        storyPhase_ = "before"
        SetState(Config.STATES.STORY)
    elseif phase == "playing" then
        storyPhase_ = "playing"
        SetState(Config.STATES.PLAYING)
    elseif phase == "after" then
        storyPhase_ = "after"
        SetState(Config.STATES.STORY)
    end
end

-- ============================================================================
-- 剧情回顾（通关后回看所有章节剧情）
-- ============================================================================

function CloseStoryReviewUI()
    if storyReviewOverlay_ then
        storyReviewOverlay_:Destroy()
        storyReviewOverlay_ = nil
    end
end

function OpenStoryReviewUI()
    if not allChaptersComplete_ then return end
    CloseStoryReviewUI()

    local chapters = Config.CHAPTERS
    local listChildren = {}

    for ci = 1, #chapters do
        local ch = chapters[ci]
        local chTitle = (ch.title or ("Ch" .. ch.id)) .. (ch.subtitle and (" · " .. ch.subtitle) or "")
        local chColor = ch.themeColor or { 200, 185, 160 }

        -- 章节标题
        listChildren[#listChildren + 1] = UI.Panel {
            width = "100%",
            backgroundColor = { chColor[1], chColor[2], chColor[3], 50 },
            borderRadius = 8,
            paddingVertical = 8,
            paddingHorizontal = 14,
            marginTop = ci > 1 and 14 or 0,
            children = {
                UI.Label {
                    text = chTitle,
                    fontSize = 15,
                    fontWeight = "bold",
                    fontFamily = "cute",
                    fontColor = { chColor[1], chColor[2], chColor[3], 255 },
                },
            },
        }

        -- 每个疗程：剧情前 / 方格 / 剧情后
        local sessions = ch.sessions or {}
        for si = 1, #sessions do
            local label = "疗程 " .. si
            local capturedCi, capturedSi = ci, si
            listChildren[#listChildren + 1] = UI.Panel {
                width = "100%",
                flexDirection = "row",
                gap = 6,
                paddingLeft = 16,
                marginTop = 4,
                children = {
                    UI.Panel {
                        flex = 1,
                        backgroundColor = { 245, 240, 232, 255 },
                        borderRadius = 6,
                        paddingVertical = 10,
                        paddingHorizontal = 6,
                        onClick = function()
                            StoryReviewJumpTo(capturedCi, capturedSi, false, "before")
                        end,
                        children = {
                            UI.Label {
                                text = label .. " 剧情前",
                                fontSize = 11,
                                fontFamily = "cute",
                                fontColor = { 100, 90, 75, 220 },
                                textAlign = "center",
                            },
                        },
                    },
                    UI.Panel {
                        flex = 1,
                        backgroundColor = { 240, 245, 238, 255 },
                        borderRadius = 6,
                        paddingVertical = 10,
                        paddingHorizontal = 6,
                        onClick = function()
                            StoryReviewJumpTo(capturedCi, capturedSi, false, "playing")
                        end,
                        children = {
                            UI.Label {
                                text = label .. " 方格",
                                fontSize = 11,
                                fontFamily = "cute",
                                fontColor = { 80, 100, 75, 220 },
                                textAlign = "center",
                            },
                        },
                    },
                    UI.Panel {
                        flex = 1,
                        backgroundColor = { 245, 240, 232, 255 },
                        borderRadius = 6,
                        paddingVertical = 10,
                        paddingHorizontal = 6,
                        onClick = function()
                            StoryReviewJumpTo(capturedCi, capturedSi, false, "after")
                        end,
                        children = {
                            UI.Label {
                                text = label .. " 剧情后",
                                fontSize = 11,
                                fontFamily = "cute",
                                fontColor = { 100, 90, 75, 220 },
                                textAlign = "center",
                            },
                        },
                    },
                },
            }
        end

        -- 终幕（如果有）
        if ch.finale then
            local capturedCi2 = ci
            listChildren[#listChildren + 1] = UI.Panel {
                width = "100%",
                flexDirection = "row",
                gap = 6,
                paddingLeft = 16,
                marginTop = 4,
                children = {
                    UI.Panel {
                        flex = 1,
                        backgroundColor = { 250, 245, 235, 255 },
                        borderRadius = 6,
                        paddingVertical = 10,
                        paddingHorizontal = 6,
                        borderColor = { chColor[1], chColor[2], chColor[3], 80 },
                        borderWidth = 1,
                        onClick = function()
                            StoryReviewJumpTo(capturedCi2, 1, true, "before")
                        end,
                        children = {
                            UI.Label {
                                text = "终幕 剧情前",
                                fontSize = 11,
                                fontWeight = "bold",
                                fontFamily = "cute",
                                fontColor = { chColor[1], chColor[2], chColor[3], 255 },
                                textAlign = "center",
                            },
                        },
                    },
                    UI.Panel {
                        flex = 1,
                        backgroundColor = { 245, 250, 240, 255 },
                        borderRadius = 6,
                        paddingVertical = 10,
                        paddingHorizontal = 6,
                        borderColor = { chColor[1], chColor[2], chColor[3], 80 },
                        borderWidth = 1,
                        onClick = function()
                            StoryReviewJumpTo(capturedCi2, 1, true, "playing")
                        end,
                        children = {
                            UI.Label {
                                text = "终幕 方格",
                                fontSize = 11,
                                fontWeight = "bold",
                                fontFamily = "cute",
                                fontColor = { chColor[1], chColor[2], chColor[3], 255 },
                                textAlign = "center",
                            },
                        },
                    },
                    UI.Panel {
                        flex = 1,
                        backgroundColor = { 250, 245, 235, 255 },
                        borderRadius = 6,
                        paddingVertical = 10,
                        paddingHorizontal = 6,
                        borderColor = { chColor[1], chColor[2], chColor[3], 80 },
                        borderWidth = 1,
                        onClick = function()
                            StoryReviewJumpTo(capturedCi2, 1, true, "after")
                        end,
                        children = {
                            UI.Label {
                                text = "终幕 剧情后",
                                fontSize = 11,
                                fontWeight = "bold",
                                fontFamily = "cute",
                                fontColor = { chColor[1], chColor[2], chColor[3], 255 },
                                textAlign = "center",
                            },
                        },
                    },
                },
            }
        end
    end

    storyReviewOverlay_ = UI.Panel {
        position = "absolute",
        width = "100%",
        height = "100%",
        zIndex = 200,
        backgroundColor = { 0, 0, 0, 180 },
        justifyContent = "center",
        alignItems = "center",
        onClick = function()
            if clickDebounce("review_overlay") then return end
            CloseStoryReviewUI()
        end,
        children = {
            UI.Panel {
                backgroundColor = { 255, 252, 245, 250 },
                borderRadius = 16,
                padding = 20,
                maxHeight = "80%",
                width = 380,
                gap = 4,
                overflow = "scroll",
                onClick = function() end,  -- 阻止冒泡
                children = (function()
                    local c = {}
                    c[#c + 1] = UI.Label {
                        text = "剧情回顾",
                        fontSize = 20,
                        fontWeight = "bold",
                        fontFamily = "cute",
                        fontColor = { 120, 100, 70, 255 },
                        textAlign = "center",
                        marginBottom = 4,
                    }
                    c[#c + 1] = UI.Label {
                        text = "选择想重温的章节",
                        fontSize = 11,
                        fontFamily = "cute",
                        fontColor = { 160, 145, 120, 180 },
                        textAlign = "center",
                        marginBottom = 12,
                    }
                    for i = 1, #listChildren do
                        c[#c + 1] = listChildren[i]
                    end
                    return c
                end)(),
            },
        },
    }
    if uiRoot_ then uiRoot_:AddChild(storyReviewOverlay_) end
end

--- 剧情回顾跳转（不影响存档进度）
function StoryReviewJumpTo(chapterIdx, sessionIdx, isFinale, phase)
    if not allChaptersComplete_ then return end
    if clickDebounce("review_jump") then return end
    print("[StoryReview] 回顾: Ch" .. chapterIdx .. " S" .. sessionIdx
        .. " finale=" .. tostring(isFinale) .. " phase=" .. phase)

    CloseStoryReviewUI()

    EnterSandboxMode()
    isStoryReview_ = true
    currentChapter_ = chapterIdx
    currentSession_ = sessionIdx
    isFinale_ = isFinale
    storyPhase_ = phase

    local targetState = (phase == "playing") and Config.STATES.PLAYING or Config.STATES.STORY
    GridTransition.Start({
        colorA = { 0, 0, 0, 255 },
        colorB = (phase == "playing") and { 245, 242, 238, 255 } or { 0, 0, 0, 255 },
        onMiddle = function()
            SetState(targetState)
        end,
    })
end

-- ============================================================================
-- 设置界面
-- ============================================================================

--- 打开设置界面
function OpenSettingsUI()
    if settingsOverlay_ then return end

    local btn = Config.UI.btnPrimary
    local btn2 = Config.UI.btnSecondary

    --- 创建音量滑块行（标签 + 滑块 + 数值）
    local function makeVolumeRow(label, currentValue, onChange)
        ---@type any
        local valueLabel = nil

        local row = UI.Panel {
            flexDirection = "row",
            alignItems = "center",
            gap = 12,
            width = 220,
            children = {
                -- 标签
                UI.Label {
                    text = label,
                    fontSize = 14,
                    fontColor = { 200, 195, 190, 255 },
                    width = 50,
                },
                -- 滑块
                UI.Slider {
                    flex = 1,
                    height = 28,
                    min = 0,
                    max = 100,
                    value = currentValue,
                    onChange = function(self, value)
                        local v = math.floor(value + 0.5)
                        if valueLabel then
                            valueLabel:SetText(tostring(v))
                        end
                        onChange(v)
                    end,
                },
                -- 数值显示
                UI.Label {
                    id = label .. "_val",
                    text = tostring(currentValue),
                    fontSize = 13,
                    fontColor = { 180, 175, 170, 255 },
                    width = 30,
                    textAlign = "right",
                },
            },
        }

        -- 获取数值 label 引用
        valueLabel = row:FindById(label .. "_val")

        return row
    end

    settingsOverlay_ = UI.Panel {
        position = "absolute",
        width = "100%",
        height = "100%",
        zIndex = 100,
        backgroundColor = { 0, 0, 0, 160 },
        justifyContent = "center",
        alignItems = "center",
        onClick = function()
            if clickDebounce("settings_overlay") then return end
            CloseSettingsUI()
        end,
        children = {
            UI.Panel {
                backgroundColor = { 45, 42, 40, 250 },
                borderRadius = 16,
                padding = 28,
                gap = 18,
                alignItems = "center",
                minWidth = 260,
                onClick = function() end,  -- 阻止冒泡关闭
                children = {
                    -- 标题
                    UI.Label {
                        text = "设置",
                        fontSize = 20,
                        fontFamily = "title",
                        fontColor = { 220, 215, 205, 255 },
                        textAlign = "center",
                        marginBottom = 4,
                    },
                    -- 音乐音量
                    makeVolumeRow("音乐", bgmVolume_, function(v)
                        bgmVolume_ = v
                        ApplyVolumeSettings()
                    end),
                    -- 音效音量
                    makeVolumeRow("音效", sfxVolume_, function(v)
                        sfxVolume_ = v
                        ApplyVolumeSettings()
                    end),
                    -- 确定按钮
                    UI.Panel { height = 4 },  -- 间距
                    MakePauseButton("确定", btn, function()
                        SaveSettings()
                        CloseSettingsUI()
                    end),
                },
            },
        },
    }
    if uiRoot_ then uiRoot_:AddChild(settingsOverlay_) end
end

--- 关闭设置界面
function CloseSettingsUI()
    if settingsOverlay_ then
        -- 关闭时保存设置
        SaveSettings()
        settingsOverlay_:Destroy()
        settingsOverlay_ = nil
    end
end
