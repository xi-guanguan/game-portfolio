---@diagnostic disable: undefined-global
-- ============================================================================
-- 唐三藏：踩云之上 (Tang Sanzang: Above the Clouds)
-- Doodle Jump 风格垂直跳跃游戏
-- 基于造梦西游三加载等待小游戏 (FuYun.swf) 移植
-- ============================================================================

local Settings      = require "settings"
local Leaderboard   = require "leaderboard"
local Vote          = require "vote"
local Dash          = require "dash"
local DashCharge    = require "dash_charge"
-- 以下模块使用 global 避免 local-limit（upvalue 上限 200）
PsychedelicFX = require "psychedelic_fx"
RankTracker   = require "RankTracker"
SecureVars    = require "obfuscate"
AdStats       = require "gm_ad_stats"
AdRecovery    = require "ad_recovery"
BgRenderer    = require "bg_renderer"
LoadingScreen = require "loading_screen_renderer"
GameUI        = require "game_ui"
GameRenderer  = require "game_renderer"
Checkin       = require "checkin"
CloudSkin     = require "cloud_skin"

-- ============================================================================
-- 全局共享状态表（供拆分模块读取，main.lua 每帧同步）
-- ============================================================================
G = {}

-- 全局字体 handle 映射表（Start() 中初始化，异步下载后热更新）
fontId = {}

--- 按 handle 设置字体（支持异步热替换，替代 nvgFontFace 字符串查找）
---@param ctx userdata NanoVG context
---@param name string 字体名："body"|"title"|"xiaokai"|"combo"|"sans"
function useFont(ctx, name)
    local h = fontId[name]
    if h and h >= 0 then
        nvgFontFaceId(ctx, h)
    else
        nvgFontFaceId(ctx, fontId.sans or 0)
    end
end



-- ============================================================================
-- NanoVG & Resources
-- ============================================================================

---@type userdata
local vg = nil
local fontSans = -1
-- 字体 handle 已迁移到全局 fontId 表（支持 DWP 热替换）
-- body=霞鹜文楷Regular  title=霞鹜文楷Bold  xiaokai=演示悠然小楷  combo=ZCOOL快乐体

-- Screen dimensions (logical pixels, Mode B)
local GAME_W = 390          -- fixed game width (portrait phone)
local screenW, screenH = GAME_W, 600
local dpr = 1.0
local realScreenW = GAME_W  -- actual logical screen width (for black bars)
local gameOffsetX = 0       -- horizontal offset for centering game area

-- Sprite image handles
local img = {}
defaultCloudImg = -1     -- 白云默认 handle（皮肤回退用）(global 避免 local-limit)
defaultCloudHitImg = -1  -- 碎裂白云默认 handle (global 避免 local-limit)
local SPRITE_PATHS = {
    stand     = "image/唐僧_待机站立v2_20260408172921.png",
    run       = "image/唐僧_行走_20260408170557.png",
    jump      = "image/唐僧_跳跃v4_20260408193004.png",
    fall      = "image/唐僧_下落_20260408170618.png",
    horse     = "image/白龙马_20260408170554.png",
    cloud     = "image/云朵_正常_20260408163721.png",
    cloud_hit = "image/云朵_碎裂_20260408163700.png",
    logo      = "image/logo_踩云之上_20260408232422.png",
}

-- Background parallax images
local bgGround = -1  -- ground image handle

-- ── Scene definitions ─────────────────────────────────────────────────────
-- curHeight = groundY - camY (game units; ~100 units = 1m)
-- Thresholds: S1→S2=20000 | S2→S3=70000 | S3→S4=250000 | S4→S5=850000
local SCENE_HEIGHTS    = { 20000, 70000, 250000, 850000 }
local SCENE_TRANSITION = 3000  -- total fade band around each threshold
-- 场景报幕文案（对应 SCENE_HEIGHTS 的4个切换点，idx 1~4）
local SCENE_BANNER_NAMES = { "三十三天", "南天门", "凌霄宝殿", "大雷音寺" }

local SCENE_DATA = {
    -- S1: 人间 (code-drawn gradient sky)
    { skyPath = nil,
      layers = {
        { key="s1_far",  path="image/bg_cloud_far_20260408222803.png",   speed=0.05, aMax=22  },
        { key="s1_mid",  path="image/bg_cloud_mid_20260408222818.png",   speed=0.15, aMax=30  },
        { key="s1_near", path="image/bg_cloud_near_20260408222758.png",  speed=0.30, aMax=25  },
      }
    },
    -- S2: 三十三天（紫色宫殿群浮云）— 4层
    { skyPath = "image/bg_scene3_sky_v2_20260419140421.png",
      layers = {
        { key="s2_far",   path="image/bg_s2_far_palace_v3_20260420003008.png",          speed=0.05, aMax=120 },
        { key="s2_mid1",  path="image/bg_s2_mid_purple_cloud_v4_20260420005943.png",    speed=0.12, aMax=100 },
        { key="s2_mid2",  path="image/bg_s2_mid_purple_cloud_v2_20260419184103.png",    speed=0.22, aMax=140 },
        { key="s2_near",  path="image/bg_s2_near_purple_qi_v3_20260420003533.png",      speed=0.35, aMax=120 },
      }
    },
    -- S3: 南天门外（金色天门牌坊）
    { skyPath = "image/bg_scene2_sky_20260419132152.png",
      layers = {
        { key="s3_far",  path="image/bg_s3_far_gate_v2_20260419184047.png",           speed=0.05, aMax=130 },
        { key="s3_mid",  path="image/bg_s3_mid_golden_cloud_v2_20260419184051.png",   speed=0.15, aMax=150 },
        { key="s3_near", path="image/bg_s3_near_sacred_cloud_v2_20260419184051.png",  speed=0.30, aMax=140 },
      }
    },
    -- S4: 凌霄宝殿
    { skyPath = "image/bg_scene4_sky_v2_20260419140421.png",
      layers = {
        { key="s4_far",   path="image/bg_s4_far_palace_v2_20260419184151.png",         speed=0.05, aMax=120 },
        { key="s4_mid",   path="image/bg_s4_mid_dragon_cloud_v2_20260419184148.png",   speed=0.15, aMax=150 },
        { key="s4_near1", path="image/bg_s4_near1_crimson_haze_v2_20260419184152.png", speed=0.30, aMax=150 },
        { key="s4_near2", path="image/bg_s4_near2_crimson_flame_v2_20260419184220.png",speed=0.45, aMax=100 },
      }
    },
    -- S5: 大雷音寺
    { skyPath = "image/bg_scene5_sky_20260419132117.png",
      layers = {
        { key="s5_far", path="image/bg_s5_far_lotus_v2_20260419184149.png",           speed=0.05, aMax=130 },
        { key="s5_mid", path="image/bg_s5_mid_dunhuang_cloud_v2_20260419184208.png",  speed=0.15, aMax=150 },
      }
    },
}

-- Loaded NanoVG image handles (populated in Start())
local sceneImg = { sky = {}, layer = {} }

local BG_TILE_H = 600  -- tile height for parallax layers

-- Animated cloud drift
local bgDriftTime  = 0

-- DEV: background overlay state
--   false        = 关闭
--   true         = 只显示 HUD（跟随相机）
--   number (>0)  = 锁定该高度预览 + 显示 HUD
local devBgOverlay = false
devTeleported = false   -- 传送开局标记，禁止提交排行榜（global 避免 local-limit）

-- Audio
---@type Scene
local sndScene = nil
---@type Node
local sndNode = nil
---@type SoundSource
local bgmSource_ = nil
local bgmSound_  = nil  -- 缓存 Sound 资源引用（Stop 后 GetSound 返回 nil）
local sfx = {}

-- ============================================================================
-- Game Constants (time-based, logical pixels)
-- Derived from original SWF parameters (30fps frame-based → 60fps time-based)
-- ============================================================================

-- ── 距离参数 ×1.5（降低视觉密度），速度参数 ×1，重力 ÷1.5（滞空更久） ──
-- 物理推导：距离×1.5 + 时间×1.5 → 速度不变(d/t) + 加速度÷1.5(d/t²)
-- 效果：跳跃轨迹更大、滞空1.70s(原1.13s)、每跳仍≈2.0朵云
local GRAVITY         = 653       -- px/s² (980÷1.5, 使滞空时间×1.5)
local JUMP_POWER      = -560      -- px/s (原值, 速度不变)
local BOUNCE_POWER    = -555      -- px/s (原值, cloud bounce)
local HORSE_BOUNCE    = -832      -- px/s (555×1.5, 马跳跃力额外×1.5)
local FOLLOW_SPEED    = 5.0       -- X easing factor per second

-- Player
local PLAYER_SIZE     = 68        -- sprite width & height (logical px)

-- Clouds
local CLOUD_W         = 108       -- cloud render width
local CLOUD_H         = 48        -- cloud render height
local CLOUD_HIT_ZONE  = 27        -- collision zone height at cloud top (18×1.5)
local CLOUD_Y_GAP_BASE = 117      -- base vertical gap between clouds (78×1.5)
local CLOUD_X_PAD     = 20        -- min edge padding
local CLOUD_SPREAD0   = 80        -- initial horizontal spread
local CLOUD_SPREAD_INC = 1.08     -- spread increase per cloud (封顶延到10万分/~316朵)
local CLOUD_SPREAD_MAX = 420      -- max horizontal spread (×1.2)
local CLOUD_Y_JITTER0 = 0         -- initial Y-axis random offset
local CLOUD_Y_JITTER_INC = 0.093  -- Y jitter increase per cloud (封顶延到15万分/~387朵)
local CLOUD_Y_JITTER_MAX = 36     -- max Y offset (降1px增大安全余量)
local CLOUD_SINK      = 30        -- px/s clouds & horses drift down (原值)
local CLOUD_FADE_DUR  = 0.4       -- fade-out seconds after hit
local CLOUD_SINK_FADE = 0.35      -- fade-out seconds when sinking into ground

-- Cloud horizontal movement (high difficulty)
local CLOUD_MOVE_START     = 5000    -- score threshold to begin moving
local CLOUD_MOVE_MAX_SPEED = 96      -- max horizontal speed (px/s, ×1.2)
local CLOUD_MOVE_CURVE     = 495000  -- score range to reach max speed (50万封顶: 500000-5000)

-- Cloud gap scaling (10w+ 分数后逐渐拉大间距)
-- 跳跃高度 = v²/(2g) = 555²/(2×653) ≈ 236px
-- 基础每跳云数 = 236/117 ≈ 2.0 朵
-- 目标最低每跳 ≈ 1.57 朵 → 最大间距 150px（gap+2*(osc20+jolt11)=212≤236）
local CLOUD_GAP_SCALE_START = 100000   -- 10w 分开始拉大间距
local CLOUD_GAP_SCALE_END   = 2000000 -- 200w 分达到最大间距（大幅延长）
local CLOUD_Y_GAP_MAX       = 150     -- 最大间距（降7px，为osc/jolt留余量）

-- Edge cloud bias (5w+ 分后逐渐偏向边缘生成)
local EDGE_BIAS_START = 100000  -- 10w 分开始（推入S2中段）
local EDGE_BIAS_END   = 800000  -- 80w 分达到最大偏移
local EDGE_BIAS_MAX   = 0.72    -- 最大边缘偏移强度 (×1.2)


-- Cloud/Horse oscillation (10w+ 分后上下浮动)
-- 安全推导: 跳跃高度236px, 最大间距150px → gap+2*(oscY+joltY)=150+62=212≤236, 余量24px(10.2%)
local OSC_START        = 300000   -- 30w 分开始浮动（推入S3）
local OSC_FULL         = 2500000  -- 250w 分达到最大振幅
local CLOUD_OSC_AMP_Y  = 20       -- 云最大垂直振幅 px（不变）
local CLOUD_OSC_AMP_X  = 30       -- 云最大水平振幅 px (×1.2)
local HORSE_OSC_AMP_Y  = 48       -- 马垂直振幅更大 (×1.2)
local HORSE_OSC_AMP_X  = 60       -- 马水平振幅更大 (×1.2)
local OSC_FREQ_MIN     = 0.25     -- 最小振荡频率 Hz
local OSC_FREQ_MAX     = 0.66     -- 最大振荡频率 Hz (×1.2)

-- Jolt (50w+ 分踩云时其他云快速位移)
-- 行为：踩云 → 其他云瞬间移向随机新位置 → 慢慢回归原位 → 再踩又跳新位置
local JOLT_START       = 500000   -- 50w 分开始
local JOLT_FULL        = 5000000  -- 500w 分达到最大位移
local JOLT_X_MAX       = 36       -- 水平最大位移 px (×1.2)
local JOLT_Y_MAX       = 11       -- 垂直最大位移 px（保守+1，gap+2*(osc+jolt)=212≤236）
local JOLT_LERP_SPEED  = 12.0     -- 快速移向目标的插值速度
local JOLT_DECAY_SPEED = 0.8      -- 目标位移慢慢回归零的衰减速度

-- Wind (逆风, 250万起; 等推模式, 零可达性风险)
-- 用全局表避免 200 local 限制
WIND = {
    START          = 2500000,  -- 250万分开始
    FULL           = 5000000,  -- 500万分达到最大风力
    FORCE_MAX      = 160,      -- 最大风力 px/s（×2，PC端因鼠标锁定感知弱，手机端体感更强）
    CHANGE_MIN     = 2.0,      -- 风向切换最短间隔 s
    CHANGE_MAX     = 5.0,      -- 风向切换最长间隔 s
    LERP_SPEED_MIN = 0.3,      -- 风向插值速度下限
    LERP_SPEED_MAX = 0.8,      -- 风向插值速度上限
    INDICATOR_FADE_START = 2500000,  -- 250万分经幡淡入（与风同步）
    -- 运行时状态
    dir            = 0,        -- 当前风向 -1~+1
    target         = 0,        -- 目标风向
    nextChangeTime = 0,        -- 下次切换目标的时间
    lerpSpeed      = 0.5,      -- 当前插值速度
    force          = 0,        -- 当前帧风力 px/s (dir*strength)
    indicatorAlpha = 0,        -- 经幡透明度 0~1
}

-- Mirage (六耳迷云, 2000万起)
MIRAGE = {
    START          = 20000000,  -- 2000万分开始
    PHASE2         = 30000000,  -- 3000万分进入 Phase 2
    PROB_MIN       = 0.15,      -- Phase 1 初始概率 15%
    PROB_MAX       = 0.30,      -- 最大概率 30%
    ALPHA_P1       = 0.85,      -- Phase 1 透明度
    ALPHA_P2       = 0.90,      -- Phase 2 透明度（更难分辨）
    SHATTER_DUR_P1 = 0.4,       -- Phase 1 碎裂动画时长
    SHATTER_DUR_P2 = 0.3,       -- Phase 2 碎裂动画时长
    MIN_DIST       = 180,       -- 迷云与真云最小水平距离 px（≈1.7个云宽，生成时一次性保证）
    FLICKER_AMP    = 0.05,      -- 闪烁振幅 ±
    REPULSE_SPEED  = 8.0,       -- 软排斥插值速度
}

-- Score
local SCORE_BASE      = 10
local SCORE_INC       = 2         -- 连续踩云时每次递增+2

-- Horse (白龙马 - moving platform)
local HORSE_W         = 80
local HORSE_H         = 58
local HORSE_SPEED     = 75        -- px/s horizontal
local HORSE_INTERVAL  = 1800      -- height units between horse spawns (1200×1.5)
local HORSE_FIRST     = 900       -- first horse spawn height (600×1.5)
local HORSE_SCORE_X   = 10        -- score multiplier
local HORSE_ACCEL     = 6.0       -- startle acceleration per second

-- Camera (original: player at stageHeight*0.6 from top; div=2 up, div=10 down)
local CAM_POS         = 0.60      -- player target position (60% from top, see more above)
local CAM_UP_K        = 20.0      -- camera follow speed going up (original div=2 @30fps)
local CAM_DOWN_K      = 3.0       -- camera follow speed going down (original div=10 @30fps)

-- Ground
local GROUND_PAD      = 60        -- ground area height at screen bottom

-- ============================================================================
-- Game State
-- ============================================================================

local STATE_LOADING = 0   -- loading screen: wait for DWP resources
local STATE_READY   = 1
local STATE_PLAYING = 2
local STATE_FALLING = 3   -- cutscene: camera descends to ground, clouds regenerate
local gameState     = STATE_LOADING
local hiScore       = 0
local maxHeight     = 0        -- current run max height (px)
local lastRunHeight = 0        -- previous run max height (for StartGame logic)
local hiHeight      = 0        -- all-time best height
local hiRecordsLoaded = false  -- cloud load complete flag
local gameTime      = 0
local sessionStart  = 0       -- 每局开始时的 gameTime（防作弊：计算游戏时长）
local adPaused      = false   -- 广告播放期间冻结所有更新

-- ── 启动日志静默（抑制 Twemoji 跨线程等无害警告）──
local startupLogSilenced = false
local startupLogTimer    = 0
local STARTUP_SILENCE_DURATION = 5.0  -- 秒

-- 广告会话守卫（三层防线防黑屏）
local AD_TIMEOUT       = 45    -- 绝对超时（秒）
local AD_GRACE_PERIOD  = 3.0   -- 焦点恢复后等SDK迟到回调的宽限期（秒）
local adSessionStart   = 0     -- 广告开始时间戳
local adFocusRestoredAt = nil  -- 焦点恢复时间戳

--- AdGuard 强制结束时补发奖励（视为成功）
--- 检查当前哪个模块在等广告回调，直接发放对应奖励
---@param reason string 触发原因："focus_grace" | "timeout"
local function forceRewardPendingAd(reason)
    if Dash.adLoading then
        print("[AdGuard] Force reward: dash charge (" .. reason .. ")")
        AdRecovery.ClearPending()
        AdStats.RecordRescue("dash")
        DashCharge.RecordAdWatch()
        DashCharge.AddAdCharge(1)
        Leaderboard.AddMerit(1)    -- 视为看完广告，奖励功德
        -- 注：不做 immediate 冲刺，因为游戏状态可能已变化
    elseif Vote.adLoading then
        local option = Vote.adLoading
        print("[AdGuard] Force reward: vote " .. tostring(option) .. " (" .. reason .. ")")
        AdRecovery.ClearPending()
        AdStats.RecordRescue("vote")
        Vote.OnAdComplete(option)
    end
end

-- Loading screen state
local loadingProgress   = 0       -- 0~1 显示进度
local loadingTarget     = 0       -- 0~1 实际进度（平滑动画用）
local loadingTimer      = 0       -- 加载屏计时
local loadingMinTime    = 1.5     -- 最短展示时间（秒），避免闪烁
local loadingDone       = false   -- ObserveDownloads 回调已触发
local loadingFadeOut    = 0       -- 淡出动画 0~1
local loadingObserveId  = nil     -- ObserveDownloads 返回的句柄

-- Player (world coordinates, Y-down = falling)
local px, py     = 0, 0       -- center position
local pvy        = 0          -- vertical velocity
local pState     = "stand"    -- stand / run / jump / fall
local pFlip      = false      -- facing left

-- Camera (world Y at screen top)
local camY       = 0

-- Ground level (world Y)
local groundY    = 0

-- Clouds
local clouds     = {}
local nextCY     = 0          -- next cloud spawn world Y
local cSpread    = CLOUD_SPREAD0
-- score & cScore 使用内存混淆存储（防 GameGuardian 扫描）
local V = SecureVars.new({ score = 0, cScore = SCORE_BASE })
local cloudSpawnCounter = 0   -- 云生成序号计数器
local dashEndDebugFrames = 0  -- 冲刺结束后调试帧计数
local lastSteppedIndex  = 0   -- 上次踩中的云序号（用于漏云检测）
local comboCount        = 0   -- 连续踩云无漏计数（用于combo字号递增）


-- Horses
local horses     = {}

-- Touch input (mobile relative control)
local isTouchDevice   = false    -- auto-detected on first touch
local touchTargetX    = 0        -- target X from touch delta accumulation
-- TOUCH_SENS now read from Settings.sensitivity (cloud-synced)
pcTargetX    = 0        -- PC: delta-based target X (global: 200 local limit)
pcLastMouseX = nil      -- PC: last frame mouse X for delta calc
local nextHH     = HORSE_FIRST  -- height threshold for next horse

-- Score popups
local popups     = {}

-- FALLING cutscene display
local fallingDisplayScore  = 0      -- score to show during cutscene
local fallingDisplayHeight = 0      -- height (px) to show
local fallingIsNewHiScore  = false  -- new high score flag
local fallingIsNewHiHeight = false  -- new height record flag
local fallingSpeed         = 0      -- calculated constant fall speed (px/s)
local fallingTimer         = 0      -- elapsed time in FALLING state

-- 冲刺 FALLING 按钮位置（由 HandleRender 更新，HandleMouseDown/TouchBegin 检测）
local dashFallingBtnX, dashFallingBtnY, dashFallingBtnW, dashFallingBtnH = 0, 0, 0, 0

-- Landing squash & stretch animation
local landSquashTimer = 0       -- remaining squash time (seconds)
local landSquashIntensity = 0   -- 0~1 how hard the landing was
local LAND_SQUASH_DURATION = 0.35  -- total squash animation time

-- UI transition animation state
local uiReadyTimer = 0          -- time spent in READY state (for fade-in)
local uiFallingPrevState = 0    -- previous game state for detecting transitions
local uiScoreBumpTimer = 0      -- score "bump" timer on cloud bounce
local uiScoreBumpScale = 1.0    -- current score scale from bump

-- ============================================================================
-- Best records persistence (cloud + local dual-write)
-- ============================================================================

local BEST_RECORDS_FILE = "best_records.json"

--- Save to both cloud and local file
local function SaveBestRecords()
    local data = { hiScore = hiScore, hiHeight = hiHeight }

    -- 1. Local file
    local ok1, err1 = pcall(function()
        local f = File(BEST_RECORDS_FILE, FILE_WRITE)
        if f:IsOpen() then
            f:WriteString(cjson.encode(data))
            f:Close()
            print("[BestRecords] Local saved")
        end
    end)
    if not ok1 then print("[BestRecords] Local save error: " .. tostring(err1)) end

    -- 2. Cloud
    if clientCloud then
        clientCloud:Set("best_records", data, {
            ok = function()
                print("[BestRecords] Cloud saved: hiScore=" .. hiScore .. " hiHeight=" .. hiHeight)
            end,
            error = function(code, msg)
                print("[BestRecords] Cloud save error: " .. tostring(code) .. " " .. tostring(msg))
            end
        })
    end
end

--- Load from local file (sync, returns table or nil)
local function LoadBestRecordsLocal()
    if not fileSystem:FileExists(BEST_RECORDS_FILE) then return nil end
    local ok, result = pcall(function()
        local f = File(BEST_RECORDS_FILE, FILE_READ)
        if f:IsOpen() then
            local str = f:ReadString()
            f:Close()
            local ok2, data = pcall(cjson.decode, str)
            if ok2 and type(data) == "table" then return data end
        end
        return nil
    end)
    if ok then return result end
    return nil
end

-- ============================================================================
-- Easing helpers
-- ============================================================================

--- easeOutBack: overshoots then settles (good for popups)
local function easeOutBack(t)
    local c1 = 1.70158
    local c3 = c1 + 1
    local u = t - 1
    return 1 + c3 * u * u * u + c1 * u * u
end

--- easeOutElastic: bouncy spring (good for landing squash)
local function easeOutElastic(t)
    if t <= 0 then return 0 end
    if t >= 1 then return 1 end
    return math.pow(2, -10 * t) * math.sin((t * 10 - 0.75) * (2 * math.pi / 3)) + 1
end

--- easeOutCubic: smooth deceleration
local function easeOutCubic(t)
    local u = 1 - t
    return 1 - u * u * u
end

--- Squash & stretch: returns scaleX, scaleY based on squash timer
--- Phase 1 (0~40%): squash down (wide + short)
--- Phase 2 (40~70%): stretch up (narrow + tall)
--- Phase 3 (70~100%): settle back to normal
local function GetSquashStretch(timer, duration, intensity)
    if timer <= 0 then return 1, 1 end
    local t = 1 - (timer / duration)  -- 0→1 progress
    local sx, sy
    if t < 0.15 then
        -- Quick squash
        local p = t / 0.15
        sx = 1 + 0.3 * intensity * p
        sy = 1 - 0.25 * intensity * p
    elseif t < 0.4 then
        -- Hold squash briefly then start recovering
        local p = (t - 0.15) / 0.25
        sx = 1 + 0.3 * intensity * (1 - p)
        sy = 1 - 0.25 * intensity * (1 - p * 1.3)
    elseif t < 0.65 then
        -- Overshoot stretch
        local p = (t - 0.4) / 0.25
        local bounce = math.sin(p * math.pi) * 0.12 * intensity
        sx = 1 - bounce
        sy = 1 + bounce
    else
        -- Settle with tiny wobble
        local p = (t - 0.65) / 0.35
        local wobble = math.sin(p * math.pi * 2) * 0.04 * intensity * (1 - p)
        sx = 1 + wobble
        sy = 1 - wobble
    end
    return sx, sy
end

-- ============================================================================
-- Helper: Draw sprite centered at (cx, cy) on screen
-- ============================================================================

local function DrawSprite(imgHandle, cx, cy, w, h, flipX, alpha)
    if not imgHandle or imgHandle < 0 then
        -- Fallback: magenta rect for missing sprite
        nvgBeginPath(vg)
        nvgRect(vg, cx - w / 2, cy - h / 2, w, h)
        nvgFillColor(vg, nvgRGBA(255, 0, 255, 100))
        nvgFill(vg)
        return
    end

    alpha = alpha or 1.0
    nvgSave(vg)

    if flipX then
        nvgTranslate(vg, cx, 0)
        nvgScale(vg, -1, 1)
        nvgTranslate(vg, -cx, 0)
    end

    local dx = cx - w / 2
    local dy = cy - h / 2
    local paint = nvgImagePattern(vg, dx, dy, w, h, 0, imgHandle, alpha)
    nvgBeginPath(vg)
    nvgRect(vg, dx, dy, w, h)
    nvgFillPaint(vg, paint)
    nvgFill(vg)

    nvgRestore(vg)
end

-- 获取对象有效位置（基础 + 振荡 + 抖动）— 前置声明供 syncToG 捕获
local function EffX(obj) return obj.x + obj.oscOffX + obj.joltOffX end
local function EffY(obj) return obj.y + obj.oscOffY + obj.joltOffY end

-- ============================================================================
-- Audio helper
-- ============================================================================

local function PlaySfx(sound)
    if not sound or not sndNode then return end
    local src = sndNode:CreateComponent("SoundSource")
    src.soundType = "Effect"
    src.autoRemoveMode = REMOVE_COMPONENT
    src:Play(sound)
end

-- ============================================================================
-- Screen refresh
-- ============================================================================

local function RefreshScreen()
    local pw = graphics:GetWidth()
    local ph = graphics:GetHeight()
    dpr = graphics:GetDPR()

    local realW = pw / dpr
    local realH = ph / dpr
    realScreenW = realW

    -- Game width is always fixed at GAME_W; height fills screen
    screenW = GAME_W
    screenH = realH

    -- Center game area horizontally if screen is wider
    if realW > GAME_W then
        gameOffsetX = (realW - GAME_W) / 2
    else
        -- Narrow screen (shouldn't happen on phone, but handle gracefully)
        gameOffsetX = 0
        screenW = realW
    end
end

-- ============================================================================
-- 同步共享状态到 G 表（供拆分模块读取）
-- ============================================================================

local function syncToG()
    -- NanoVG & 屏幕
    G.vg = vg;  G.screenW = screenW;  G.screenH = screenH
    G.dpr = dpr;  G.realScreenW = realScreenW;  G.gameOffsetX = gameOffsetX
    -- 相机 & 世界
    G.camY = camY;  G.groundY = groundY
    -- 背景
    G.bgDriftTime = bgDriftTime;  G.devBgOverlay = devBgOverlay
    G.sceneImg = sceneImg;  G.bgGround = bgGround
    G.SCENE_DATA = SCENE_DATA;  G.SCENE_HEIGHTS = SCENE_HEIGHTS
    G.SCENE_TRANSITION = SCENE_TRANSITION;  G.BG_TILE_H = BG_TILE_H
    -- 游戏状态
    G.gameState = gameState;  G.gameTime = gameTime
    G.STATE_LOADING = STATE_LOADING;  G.STATE_READY = STATE_READY
    G.STATE_PLAYING = STATE_PLAYING;  G.STATE_FALLING = STATE_FALLING
    -- 分数 & 记录
    G.V = V;  G.hiScore = hiScore;  G.hiHeight = hiHeight
    G.maxHeight = maxHeight;  G.comboCount = comboCount
    -- 玩家
    G.px = px;  G.py = py;  G.pState = pState;  G.pFlip = pFlip
    G.PLAYER_SIZE = PLAYER_SIZE
    -- 云 & 马
    G.clouds = clouds;  G.horses = horses
    G.CLOUD_W = CLOUD_W;  G.CLOUD_H = CLOUD_H
    G.cloudSkinSquare = (CloudSkin.selectedSkin ~= 0)  -- 皮肤云图是1:1正方形
    G.HORSE_W = HORSE_W;  G.HORSE_H = HORSE_H
    -- 图片
    G.img = img
    -- UI 动画
    G.uiReadyTimer = uiReadyTimer
    G.uiScoreBumpTimer = uiScoreBumpTimer;  G.uiScoreBumpScale = uiScoreBumpScale
    G.fallingTimer = fallingTimer
    G.fallingDisplayScore = fallingDisplayScore
    G.fallingDisplayHeight = fallingDisplayHeight
    G.fallingIsNewHiScore = fallingIsNewHiScore
    G.fallingIsNewHiHeight = fallingIsNewHiHeight
    -- 着地动画
    G.landSquashTimer = landSquashTimer
    G.landSquashIntensity = landSquashIntensity
    G.LAND_SQUASH_DURATION = LAND_SQUASH_DURATION
    -- 加载屏
    G.loadingTimer = loadingTimer;  G.loadingProgress = loadingProgress
    G.loadingDone = loadingDone;  G.loadingFadeOut = loadingFadeOut
    -- 输入
    G.isTouchDevice = isTouchDevice;  G.touchTargetX = touchTargetX
    G.draggingSettingsPC = draggingSettingsPC
    -- 冲刺按钮位置
    G.dashFallingBtnX = dashFallingBtnX;  G.dashFallingBtnY = dashFallingBtnY
    G.dashFallingBtnW = dashFallingBtnW;  G.dashFallingBtnH = dashFallingBtnH
    -- 广告
    G.adPaused = adPaused
    -- 外部模块引用（供 input_handler 调用）
    G.Settings = Settings;  G.Leaderboard = Leaderboard
    G.Vote = Vote;  G.Dash = Dash;  G.DashCharge = DashCharge
    G.AdStats = AdStats;  G.input = input
    G.Checkin = Checkin;  G.CloudSkin = CloudSkin
    -- 工具函数（供渲染模块使用）
    G.easeOutCubic = easeOutCubic
    G.easeOutBack = easeOutBack
    G.DrawSprite = DrawSprite
    G.EffX = EffX;  G.EffY = EffY
    G.GetSquashStretch = GetSquashStretch
    -- 弹窗列表
    G.popups = popups
    -- 风起横幅
    G.windBannerTimer = windBannerTimer
    -- 场景报幕
    G.sceneBannerTimer = sceneBannerTimer
    G.sceneBannerText  = sceneBannerText
    G.devPanelOpen = devPanelOpen
end

-- ============================================================================
-- Cloud management
-- ============================================================================

local cYJitter = CLOUD_Y_JITTER0  -- current Y jitter amount

-- 根据当前分数计算云间距（10w+ 分后逐渐拉大）
local function GetCurrentCloudGap()
    if V.score < CLOUD_GAP_SCALE_START then
        return CLOUD_Y_GAP_BASE
    end
    local t = math.min(1.0, (V.score - CLOUD_GAP_SCALE_START)
                            / (CLOUD_GAP_SCALE_END - CLOUD_GAP_SCALE_START))
    -- smoothstep 缓入缓出
    t = t * t * (3 - 2 * t)
    return CLOUD_Y_GAP_BASE + (CLOUD_Y_GAP_MAX - CLOUD_Y_GAP_BASE) * t
end

local function SpawnOneCloud(y)
    local halfSpread = math.min(cSpread, CLOUD_SPREAD_MAX) / 2
    local prevX = #clouds > 0 and clouds[#clouds].x or (screenW / 2)
    -- Pull toward center to prevent drift to one side
    local centerX = screenW / 2
    prevX = prevX * 0.7 + centerX * 0.3
    local xMin = math.max(CLOUD_X_PAD + CLOUD_W / 2, prevX - halfSpread)
    local xMax = math.min(screenW - CLOUD_X_PAD - CLOUD_W / 2, prevX + halfSpread)
    if xMin > xMax then xMin, xMax = xMax, xMin end

    local x = xMin + math.random() * (xMax - xMin)

    -- Edge bias: 5w+ 分后逐渐偏向边缘生成
    if V.score >= EDGE_BIAS_START then
        local edgeT = math.min(1.0, (V.score - EDGE_BIAS_START)
                                    / (EDGE_BIAS_END - EDGE_BIAS_START))
        local bias = edgeT * EDGE_BIAS_MAX
        -- 以一定概率将云推向边缘
        if math.random() < bias then
            local edgeLeft = CLOUD_X_PAD + CLOUD_W / 2
            local edgeRight = screenW - CLOUD_X_PAD - CLOUD_W / 2
            -- 随机选左边缘或右边缘附近
            if math.random() < 0.5 then
                x = edgeLeft + math.random() * (screenW * 0.15)
            else
                x = edgeRight - math.random() * (screenW * 0.15)
            end
            x = math.max(edgeLeft, math.min(edgeRight, x))
        end
    end

    -- Y jitter: random vertical offset increases with height for chaotic feel
    local yOff = 0
    if cYJitter > 0 then
        yOff = (math.random() - 0.5) * 2 * cYJitter
    end

    -- Cloud horizontal movement at high scores
    local cvx = 0
    if V.score >= CLOUD_MOVE_START then
        local t = math.min(1.0, (V.score - CLOUD_MOVE_START) / CLOUD_MOVE_CURVE)
        local spd = t * CLOUD_MOVE_MAX_SPEED
        cvx = spd * (math.random() < 0.5 and 1 or -1)
    end

    cloudSpawnCounter = cloudSpawnCounter + 1
    local realCloud = {
        x     = x,
        y     = y + yOff,
        vx    = cvx,
        scale = 1.0,
        hit   = false,
        fadeT = 0,
        alpha = 1.0,
        idx   = cloudSpawnCounter,  -- 生成序号（越大越高）
        -- 振荡参数（每朵云独立相位和频率，避免同步运动）
        oscPhaseX = math.random() * math.pi * 2,
        oscPhaseY = math.random() * math.pi * 2,
        oscFreqX  = OSC_FREQ_MIN + math.random() * (OSC_FREQ_MAX - OSC_FREQ_MIN),
        oscFreqY  = OSC_FREQ_MIN + math.random() * (OSC_FREQ_MAX - OSC_FREQ_MIN),
        oscOffX   = 0,
        oscOffY   = 0,
        -- 抖动参数（踩云触发快速位移，慢慢回归）
        joltOffX    = 0,
        joltOffY    = 0,
        joltTargetX = 0,
        joltTargetY = 0,
    }
    table.insert(clouds, realCloud)

    -- 六耳迷云生成（2000万分起）
    if V.score >= MIRAGE.START then
        local prob
        if V.score >= MIRAGE.PHASE2 then
            prob = MIRAGE.PROB_MAX
        else
            local mt = (V.score - MIRAGE.START) / (MIRAGE.PHASE2 - MIRAGE.START)
            prob = MIRAGE.PROB_MIN + mt * (MIRAGE.PROB_MAX - MIRAGE.PROB_MIN)
        end
        if math.random() < prob then
            -- 镜像位置（关于屏幕中心对称）
            local mirX = screenW - realCloud.x
            -- 强制最小间距
            local dx = mirX - realCloud.x
            if math.abs(dx) < MIRAGE.MIN_DIST then
                local pushDir = (dx >= 0) and 1 or -1
                if dx == 0 then pushDir = 1 end
                mirX = realCloud.x + pushDir * MIRAGE.MIN_DIST
            end
            -- 边界 clamp
            mirX = math.max(CLOUD_X_PAD + CLOUD_W / 2,
                            math.min(screenW - CLOUD_X_PAD - CLOUD_W / 2, mirX))

            local mirAlpha = (V.score >= MIRAGE.PHASE2)
                and MIRAGE.ALPHA_P2 or MIRAGE.ALPHA_P1

            cloudSpawnCounter = cloudSpawnCounter + 1
            table.insert(clouds, {
                x     = mirX,
                y     = realCloud.y,
                vx    = cvx ~= 0 and (-cvx) or 0,  -- 镜像运动方向
                scale = 1.0,
                hit   = false,
                fadeT = 0,
                alpha = mirAlpha,
                idx   = cloudSpawnCounter,
                isMirage    = true,
                mirrorFlip  = true,
                linkedCloud = realCloud,
                shattering  = false,
                -- 独立振荡相位
                oscPhaseX = math.random() * math.pi * 2,
                oscPhaseY = math.random() * math.pi * 2,
                oscFreqX  = OSC_FREQ_MIN + math.random() * (OSC_FREQ_MAX - OSC_FREQ_MIN),
                oscFreqY  = OSC_FREQ_MIN + math.random() * (OSC_FREQ_MAX - OSC_FREQ_MIN),
                oscOffX   = 0,
                oscOffY   = 0,
                joltOffX    = 0,
                joltOffY    = 0,
                joltTargetX = 0,
                joltTargetY = 0,
            })
            print(string.format("[MIRAGE] spawned at x=%.0f y=%.0f linked=%.0f,%0.f score=%d",
                mirX, realCloud.y, realCloud.x, realCloud.y, V.score))
        end
    end

    cSpread = math.min(CLOUD_SPREAD_MAX, cSpread + CLOUD_SPREAD_INC)
    cYJitter = math.min(CLOUD_Y_JITTER_MAX, cYJitter + CLOUD_Y_JITTER_INC)
end

local function SpawnCloudsUpTo(targetY)
    local gap = GetCurrentCloudGap()
    while nextCY > targetY do
        SpawnOneCloud(nextCY)
        nextCY = nextCY - gap
    end
end

-- ============================================================================
-- Oscillation & Jolt helpers
-- ============================================================================

-- 获取当前振荡强度 (0~1, smoothstep曲线)
local function GetOscStrength()
    if V.score < OSC_START then return 0 end
    local t = math.min(1.0, (V.score - OSC_START) / (OSC_FULL - OSC_START))
    return t * t * (3 - 2 * t)  -- smoothstep
end

-- 获取当前抖动强度 (0~1, smoothstep曲线)
local function GetJoltStrength()
    if V.score < JOLT_START then return 0 end
    local t = math.min(1.0, (V.score - JOLT_START) / (JOLT_FULL - JOLT_START))
    return t * t * (3 - 2 * t)
end

-- 更新单个对象的振荡偏移（云或马）
local function UpdateOscillation(obj, oscStr, ampX, ampY)
    if oscStr <= 0 then
        obj.oscOffX = 0
        obj.oscOffY = 0
        return
    end
    obj.oscOffX = math.sin(gameTime * obj.oscFreqX * 2 * math.pi + obj.oscPhaseX) * ampX * oscStr
    obj.oscOffY = math.sin(gameTime * obj.oscFreqY * 2 * math.pi + obj.oscPhaseY) * ampY * oscStr
end

-- 更新单个对象的抖动位移
-- 行为：joltOff 快速插值向 joltTarget，joltTarget 慢慢衰减回零
local function UpdateJolt(obj, dt)
    -- 目标慢慢回归零（没有新的踩云事件时，云会缓慢归位）
    local decay = math.max(0, 1 - JOLT_DECAY_SPEED * dt)
    obj.joltTargetX = obj.joltTargetX * decay
    obj.joltTargetY = obj.joltTargetY * decay
    -- 当前偏移快速追向目标（看起来是瞬间跳过去）
    local lerp = math.min(1.0, JOLT_LERP_SPEED * dt)
    obj.joltOffX = obj.joltOffX + (obj.joltTargetX - obj.joltOffX) * lerp
    obj.joltOffY = obj.joltOffY + (obj.joltTargetY - obj.joltOffY) * lerp
    -- 接近零时直接归零，避免微小浮动
    if math.abs(obj.joltOffX) < 0.5 and math.abs(obj.joltTargetX) < 0.5 then
        obj.joltOffX = 0
        obj.joltTargetX = 0
    end
    if math.abs(obj.joltOffY) < 0.5 and math.abs(obj.joltTargetY) < 0.5 then
        obj.joltOffY = 0
        obj.joltTargetY = 0
    end
end

-- EffX/EffY 已前置到 syncToG 之前（供模块捕获）

-- ============================================================================
-- Wind (逆风): 随机游走 + smoothstep 强度 + 等推位移
-- ============================================================================

local function GetWindStrength()
    if V.score < WIND.START then return 0 end
    local t = math.min(1.0, (V.score - WIND.START) / (WIND.FULL - WIND.START))
    return t * t * (3 - 2 * t)  -- smoothstep
end

--- 每帧调用：更新风向随机游走 + 计算当前帧风力
local function UpdateWind(dt)
    local str = GetWindStrength()
    if str <= 0 then
        WIND.force = 0
        WIND.dir = 0
        return
    end

    -- 随机游走：到达 nextChangeTime 后选新目标
    if gameTime >= WIND.nextChangeTime then
        WIND.target = math.random() * 2 - 1  -- -1 ~ +1
        WIND.lerpSpeed = WIND.LERP_SPEED_MIN
            + math.random() * (WIND.LERP_SPEED_MAX - WIND.LERP_SPEED_MIN)
        WIND.nextChangeTime = gameTime
            + WIND.CHANGE_MIN + math.random() * (WIND.CHANGE_MAX - WIND.CHANGE_MIN)
    end

    -- 平滑插值 dir → target
    local lerpT = math.min(1.0, WIND.lerpSpeed * dt)
    WIND.dir = WIND.dir + (WIND.target - WIND.dir) * lerpT

    -- 当前帧风力 px/s
    WIND.force = WIND.dir * str * WIND.FORCE_MAX

    -- 经幡透明度（250万分淡入，与风同步）
    if V.score >= WIND.INDICATOR_FADE_START then
        WIND.indicatorAlpha = math.min(1.0, WIND.indicatorAlpha + dt * 0.5)
    else
        WIND.indicatorAlpha = 0
    end

    -- "风起"横幅：首次达到250万时触发
    if not windBannerTriggered and V.score >= WIND.START then
        windBannerTriggered = true
        windBannerTimer = 3.0   -- 横幅持续3秒
    end
    if windBannerTimer > 0 then
        windBannerTimer = windBannerTimer - dt
    end
end

--- 等量推动所有对象 + 软边界
local function ApplyWind(dt)
    if WIND.force == 0 then return end
    local displacement = WIND.force * dt

    -- 推动玩家 + 虚拟目标（否则角色被拉回目标位置，位移被抵消）
    px = px + displacement
    touchTargetX = touchTargetX + displacement
    pcTargetX = pcTargetX + displacement

    -- 推动云 + 软边界
    local softL = -CLOUD_W * 0.5
    local softR = screenW + CLOUD_W * 0.5
    for _, c in ipairs(clouds) do
        if not c.hit and not c.sinking then
            c.x = c.x + displacement
            c.x = math.max(softL, math.min(softR, c.x))
        end
    end

    -- 推动马 + 软边界
    local softLH = -HORSE_W * 0.5
    local softRH = screenW + HORSE_W * 0.5
    for _, h in ipairs(horses) do
        if not h.startled and not h.gone then
            h.x = h.x + displacement
            h.x = math.max(softLH, math.min(softRH, h.x))
        end
    end
end

-- 踩云/马时触发其他云快速位移
local function TriggerJolt()
    local str = GetJoltStrength()
    if str <= 0 then return end
    local jx = JOLT_X_MAX * str
    local jy = JOLT_Y_MAX * str
    -- 每朵云/马获得新的随机目标偏移（不定方向）
    for _, c in ipairs(clouds) do
        if not c.hit and not c.sinking then
            c.joltTargetX = (math.random() * 2 - 1) * jx
            c.joltTargetY = (math.random() * 2 - 1) * jy
        end
    end
    for _, h in ipairs(horses) do
        if not h.startled and not h.gone then
            h.joltTargetX = (math.random() * 2 - 1) * jx
            h.joltTargetY = (math.random() * 2 - 1) * jy
        end
    end
end

local function UpdateClouds(dt)
    local sink = CLOUD_SINK * dt
    local halfW = CLOUD_W / 2
    -- Ground threshold: trigger shatter when cloud center reaches ground minus half cloud height
    local sinkThreshold = groundY - CLOUD_H * 0.4
    for _, c in ipairs(clouds) do
        -- Drift down
        c.y = c.y + sink
        -- Horizontal movement (bounce off edges)
        if c.vx and c.vx ~= 0 and not c.hit and not c.sinking then
            c.x = c.x + c.vx * dt
            if c.x < halfW + CLOUD_X_PAD then
                c.x = halfW + CLOUD_X_PAD
                c.vx = math.abs(c.vx)
            elseif c.x > screenW - halfW - CLOUD_X_PAD then
                c.x = screenW - halfW - CLOUD_X_PAD
                c.vx = -math.abs(c.vx)
            end
        end
        -- Fade if hit (stepped on)
        if c.hit and not c.sinking then
            c.fadeT = c.fadeT - dt
            c.alpha = math.max(0, c.fadeT / CLOUD_FADE_DUR)
        end
        -- Shatter animation when sinking into ground (not during FALLING — preserve freshly spawned clouds)
        if not c.sinking and not c.hit and c.y >= sinkThreshold and gameState ~= STATE_FALLING then
            c.sinking = true
            c.sinkTimer = CLOUD_SINK_FADE
            c.sinkScale = 1.0
        end
        if c.sinking then
            c.sinkTimer = c.sinkTimer - dt
            local dur = c.sinkDuration or CLOUD_SINK_FADE
            local t = 1.0 - math.max(0, c.sinkTimer / dur) -- 0→1
            -- Scale: expand slightly then shrink (pop effect)
            if t < 0.3 then
                c.sinkScale = 1.0 + t * 0.5  -- expand to 1.15
            else
                c.sinkScale = 1.15 * (1.0 - (t - 0.3) / 0.7)  -- shrink to 0
            end
            c.alpha = math.max(0, 1.0 - t)
            -- Stop horizontal movement
            c.vx = 0
        end
    end

    -- 振荡 & 抖动更新（在所有基础位置更新之后）
    local oscStr = GetOscStrength()
    for _, c in ipairs(clouds) do
        if not c.hit and not c.sinking then
            UpdateOscillation(c, oscStr, CLOUD_OSC_AMP_X, CLOUD_OSC_AMP_Y)
            UpdateJolt(c, dt)
        else
            -- 被踩/正在沉没的云不振荡不抖动
            c.oscOffX, c.oscOffY = 0, 0
            c.joltOffX, c.joltOffY = 0, 0
        end
    end

    -- 六耳迷云：闪烁 + 消散检查 + 距离维护
    for _, c in ipairs(clouds) do
        if c.isMirage and not c.shattering and not c.hit and not c.sinking then
            -- 微弱闪烁：alpha 小幅正弦波动
            local baseAlpha = (V.score >= MIRAGE.PHASE2)
                and MIRAGE.ALPHA_P2 or MIRAGE.ALPHA_P1
            c.alpha = baseAlpha
                + math.sin(gameTime * 3.0 + c.oscPhaseX) * MIRAGE.FLICKER_AMP

            -- 消散：迷云正下方最近 N 朵真云全被踩 → 六耳被识破
            local threshold = (V.score >= MIRAGE.PHASE2) and 1 or 2
            local n1Dist, n1Hit = math.huge, false
            local n2Dist, n2Hit = math.huge, false
            for _, other in ipairs(clouds) do
                if not other.isMirage and other.y > c.y then
                    local d = other.y - c.y
                    if d < n1Dist then
                        n2Dist, n2Hit = n1Dist, n1Hit
                        n1Dist, n1Hit = d, other.hit
                    elseif d < n2Dist then
                        n2Dist, n2Hit = d, other.hit
                    end
                end
            end
            local shouldDissolve = false
            if threshold == 1 then
                shouldDissolve = (n1Dist < math.huge and n1Hit)
            else
                shouldDissolve = (n2Dist < math.huge and n1Hit and n2Hit)
            end
            if shouldDissolve then
                print(string.format("[MIRAGE] dissolve! y=%.0f nearest=%.0f threshold=%d",
                    c.y, n1Dist, threshold))
                c.shattering = true
                c.sinking = true
                local dur = (V.score >= MIRAGE.PHASE2)
                    and MIRAGE.SHATTER_DUR_P2 or MIRAGE.SHATTER_DUR_P1
                c.sinkTimer = dur
                c.sinkDuration = dur
                c.sinkScale = 1.0
            end

            -- 迷云生成后独立运动，不再每帧软排斥（拉大初始间距已足够）
        end
    end
end

-- ============================================================================
-- Horse management (白龙马 - moving platform)
-- ============================================================================

local HORSE_HEIGHT_JITTER = 300    -- random height offset for spawn variety (200×1.5)

local function TrySpawnHorse()
    local height = groundY - py
    if height >= nextHH then
        -- Spawn above screen top (not visible) with height jitter
        local jitter = (math.random() - 0.5) * HORSE_HEIGHT_JITTER
        local hy = camY - HORSE_H  -- just above visible area
        local hx = HORSE_W / 2 + math.random() * (screenW - HORSE_W)
        table.insert(horses, {
            x        = hx,
            y        = hy,
            vx       = HORSE_SPEED * (math.random() < 0.5 and 1 or -1),
            startled = false,
            gone     = false,
            scale    = 1.0,
            -- 振荡参数（马的振幅比云大）
            oscPhaseX = math.random() * math.pi * 2,
            oscPhaseY = math.random() * math.pi * 2,
            oscFreqX  = OSC_FREQ_MIN + math.random() * (OSC_FREQ_MAX - OSC_FREQ_MIN),
            oscFreqY  = OSC_FREQ_MIN + math.random() * (OSC_FREQ_MAX - OSC_FREQ_MIN),
            oscOffX   = 0,
            oscOffY   = 0,
            -- 抖动参数
            joltOffX    = 0,
            joltOffY    = 0,
            joltTargetX = 0,
            joltTargetY = 0,
        })
        nextHH = nextHH + HORSE_INTERVAL + jitter
        print("Horse spawned at height " .. math.floor(height))
    end
end

local function UpdateHorses(dt)
    local sink = CLOUD_SINK * dt
    for _, h in ipairs(horses) do
        -- Drift down (same as clouds)
        h.y = h.y + sink

        -- Startle acceleration
        if h.startled then
            h.vx = h.vx * (1 + HORSE_ACCEL * dt)
        end

        h.x = h.x + h.vx * dt

        -- Wall bounce (only when not startled), use scaled width
        local hw = HORSE_W * h.scale
        if not h.startled then
            if h.x < hw / 2 then
                h.x = hw / 2
                h.vx = math.abs(h.vx)
            elseif h.x > screenW - hw / 2 then
                h.x = screenW - hw / 2
                h.vx = -math.abs(h.vx)
            end
        end

        -- Mark gone if off screen
        if h.startled and (h.x < -hw * 2 or h.x > screenW + hw * 2) then
            h.gone = true
        end
    end

    -- 马的振荡 & 抖动更新
    local oscStr = GetOscStrength()
    for _, h in ipairs(horses) do
        if not h.startled and not h.gone then
            UpdateOscillation(h, oscStr, HORSE_OSC_AMP_X, HORSE_OSC_AMP_Y)
            UpdateJolt(h, dt)
        else
            h.oscOffX, h.oscOffY = 0, 0
            h.joltOffX, h.joltOffY = 0, 0
        end
    end
end

-- ============================================================================
-- Score popups
-- ============================================================================

local function AddPopup(x, y, text, combo)
    table.insert(popups, {
        x     = x,
        y     = y,
        text  = text,
        timer = 0.8,
        combo = combo or 0,  -- combo连击数，影响字号
    })
end

local function UpdatePopups(dt)
    for i = #popups, 1, -1 do
        local p = popups[i]
        p.timer = p.timer - dt
        p.y = p.y - 50 * dt
        if p.timer <= 0 then
            table.remove(popups, i)
        end
    end
end

-- ============================================================================
-- Cleanup off-screen objects
-- ============================================================================

local function CleanupObjects()
    local camBot = camY + screenH  -- camera bottom edge
    for i = #clouds, 1, -1 do
        local c = clouds[i]
        -- Remove: hit-faded, sink-animated done, too far past ground, or too far above/below camera
        local hitDone = c.hit and not c.sinking and c.fadeT <= 0
        local sinkDone = c.sinking and c.sinkTimer <= 0
        local tooFarBelow = c.y > groundY + CLOUD_H and not c.sinking
        -- Not during dash: pre-spawned clouds along path are far above camera
        local tooFarAbove = not Dash.isDashing and c.y < camY - screenH * 4
        -- Off-screen below: 1.5 screens past camera bottom (PLAYING only — prevents invisible bouncing)
        -- Not in FALLING/READY: newly regenerated clouds near ground would be wrongly cleaned
        -- Not during dash: camera moves 7200px up rapidly, would wrongly clean clouds below
        local offScreenBelow = gameState == STATE_PLAYING and not Dash.isDashing
            and c.y > camBot + screenH * 1.5 and not c.sinking
        if hitDone or sinkDone or tooFarBelow or tooFarAbove or offScreenBelow then
            table.remove(clouds, i)
        end
    end

    for i = #horses, 1, -1 do
        local h = horses[i]
        local offBelow = gameState == STATE_PLAYING and not Dash.isDashing
            and h.y > camBot + screenH * 1.5
        local horseTooFarAbove = not Dash.isDashing and h.y < camY - screenH * 4
        if h.gone or h.y > groundY or horseTooFarAbove or offBelow then
            table.remove(horses, i)
        end
    end
end

-- ============================================================================
-- Collision detection
-- ============================================================================

local function CheckCloudCollision(dt)
    -- Player's lower third: from ~1/6 below center to bottom edge
    local bodyLow = py + PLAYER_SIZE / 6    -- top of lower 1/3
    local bodyBot = py + PLAYER_SIZE / 2    -- bottom of character

    for _, c in ipairs(clouds) do
        if not c.hit and not c.sinking then
            local cw = CLOUD_W * c.scale
            local ch = CLOUD_H * c.scale
            -- 使用有效位置（含振荡+抖动偏移）
            local cx = EffX(c)
            local cy = EffY(c)
            local cTop = cy - ch / 2
            local hitZone = CLOUD_HIT_ZONE * c.scale

            -- Horizontal overlap
            if math.abs(px - cx) < cw / 2 then
                -- Vertical: player's lower third overlaps cloud top zone
                if bodyBot >= cTop - hitZone * 0.3 and bodyLow <= cTop + hitZone then
                    -- 迷云：玩家穿过，触发碎裂
                    if c.isMirage and not c.shattering then
                        c.shattering = true
                        c.sinking = true
                        c.sinkTimer = 0.3
                        c.sinkDuration = 0.3
                        c.sinkScale = 1.0
                        goto continue_cloud_check
                    end
                    -- Bounce!
                    local wasFalling = pvy >= 0
                    pvy = BOUNCE_POWER
                    -- Only snap position when falling; ascending snap causes jitter
                    if wasFalling then
                        py = cTop - PLAYER_SIZE * 0.3
                    end
                    c.hit = true
                    c.fadeT = CLOUD_FADE_DUR

                    -- 漏云惩罚：检测是否跳过了中间的云
                    if c.idx > lastSteppedIndex then
                        -- 向上前进：统计中间未踩的云数量
                        local missCount = 0
                        for _, other in ipairs(clouds) do
                            if not other.isMirage
                                and not other.hit and not other.sinking
                                and other.idx > lastSteppedIndex
                                and other.idx < c.idx then
                                missCount = missCount + 1
                            end
                        end
                        if missCount > 0 then
                            V.cScore = math.max(SCORE_BASE, V.cScore - missCount)
                            comboCount = 0  -- 漏云，combo中断
                        else
                            comboCount = comboCount + 1  -- 连续踩，combo+1
                            -- 连击达到 20 次以上才开始充能（字体变红才算连击）
                            if comboCount >= 20 then
                                DashCharge.AddEnergy(1)
                                Dash.PulseEnergy()
                            end
                        end
                        lastSteppedIndex = c.idx
                    else
                        -- 回落踩低序号云，不惩罚，combo继续（但不充能）
                        comboCount = comboCount + 1
                    end

                    local points = V.cScore
                    V.score = V.score + points
                    V.cScore = V.cScore + SCORE_INC

                    -- Score bump animation
                    uiScoreBumpTimer = 0.25
                    uiScoreBumpScale = 1.3

                    AddPopup(cx, cTop, "+" .. points, comboCount)
                    PlaySfx(sfx.cloud_bounce)

                    -- 50w+ 踩云触发全屏抖动
                    TriggerJolt()
                    return
                end
            end
        end
        ::continue_cloud_check::
    end
end

local function CheckHorseCollision(dt)
    local bodyLow = py + PLAYER_SIZE / 6
    local bodyBot = py + PLAYER_SIZE / 2

    for _, h in ipairs(horses) do
        if not h.startled and not h.gone then
            local hw = HORSE_W * h.scale
            local hh = HORSE_H * h.scale
            -- 使用有效位置（含振荡+抖动偏移）
            local hx = EffX(h)
            local hy = EffY(h)
            local hTop = hy - hh / 2
            local hitZone = 16 * h.scale

            -- Player's lower third overlaps horse top zone
            if math.abs(px - hx) < hw / 2 then
                if bodyBot >= hTop - hitZone * 0.3 and bodyLow <= hTop + hitZone then
                    -- Bounce off horse! (马跳跃力额外×1.5)
                    local wasFalling = pvy >= 0
                    pvy = HORSE_BOUNCE
                    if wasFalling then
                        py = hTop - PLAYER_SIZE * 0.3
                    end
                    h.startled = true

                    local points = V.cScore * HORSE_SCORE_X
                    V.score = V.score + points

                    -- 踩马积攒能量：连击 2+ 时+5，非连击+1
                    if comboCount >= 2 then
                        DashCharge.AddEnergy(5)
                    else
                        DashCharge.AddEnergy(1)
                    end
                    Dash.PulseEnergy()

                    -- 踩马后更新 lastSteppedIndex 到当前最高云序号
                    for _, cc in ipairs(clouds) do
                        if cc.idx > lastSteppedIndex and not cc.hit then
                            if cc.y >= h.y then
                                lastSteppedIndex = math.max(lastSteppedIndex, cc.idx)
                            end
                        end
                    end

                    -- Score bump animation (bigger for horse)
                    uiScoreBumpTimer = 0.35
                    uiScoreBumpScale = 1.5

                    AddPopup(hx, hTop, "+" .. points)
                    PlaySfx(sfx.horse_stomp)
                    print("Horse stomped! +" .. points)

                    -- 50w+ 踩马触发全屏抖动
                    TriggerJolt()
                    return
                end
            end
        end
    end
end

-- ============================================================================
-- Camera
-- ============================================================================

local function UpdateCamera(dt)
    local target = py - screenH * CAM_POS
    local diff = target - camY
    -- Original uses player velocity to select speed, not camera diff direction
    -- Going up (pvy < 0): fast camera (div=2); Falling/apex: slow camera (div=10)
    local k = (pvy < 0) and CAM_UP_K or CAM_DOWN_K
    camY = camY + diff * math.min(1.0, k * dt)

    -- Safety clamp: keep player on screen when ascending or near apex
    -- Let fast-falling players drop off screen bottom for cinematic effect
    if pvy < 200 then
        local playerScreenY = py - camY
        if playerScreenY > screenH - PLAYER_SIZE then
            camY = py - screenH + PLAYER_SIZE
        end
    end
end

-- ============================================================================
-- Game init / reset
-- ============================================================================

function InitGame()
    RefreshScreen()

    -- Ground position: 88% on standard 16:9 screens.
    -- On taller screens (9:20 etc.), reduce percentage so ground stays well on-screen.
    local aspect = screenH / screenW  -- e.g., 1.78 for 16:9, 2.22 for 9:20
    local REF_ASPECT = 16 / 9         -- 1.778
    local groundPct = 0.88
    if aspect > REF_ASPECT then
        -- Gradually pull ground up: at 9:20 → 0.83, at 9:21+ → floor 0.80
        local extra = aspect - REF_ASPECT
        groundPct = math.max(0.80, 0.88 - extra * 0.11)
    end
    groundY = screenH * groundPct

    -- Player on ground
    px = screenW / 2
    py = groundY - PLAYER_SIZE / 2
    pvy = 0
    pState = "stand"
    pFlip = false
    touchTargetX = screenW / 2
    pcTargetX = screenW / 2
    pcLastMouseX = nil

    -- Camera
    camY = 0
    devTeleported = false  -- 重置传送标记

    -- Score
    V.score = 0
    maxHeight = 0
    V.cScore = SCORE_BASE
    cloudSpawnCounter = 0
    lastSteppedIndex = 0
    comboCount = 0
    PsychedelicFX.Reset()
    Dash.ResetPerGame()
    Dash.ResetDoubleTap()
    DashCharge.ResetPerGame()
    cSpread = CLOUD_SPREAD0
    cYJitter = CLOUD_Y_JITTER0
    popups = {}

    -- Wind 重置
    WIND.dir = 0;  WIND.target = 0;  WIND.force = 0
    WIND.nextChangeTime = 0;  WIND.lerpSpeed = 0.5
    WIND.indicatorAlpha = 0
    windBannerTimer = -1          -- "风起"横幅倒计时（<0=未触发）
    windBannerTriggered = false   -- 本局是否已触发过
    sceneBannerTimer = -1         -- 场景报幕倒计时（<0=无）
    sceneBannerText  = ""         -- 当前报幕文案
    sceneBannersTriggered = {}    -- 各场景是否已报幕 {[1]=bool,...}
    devPanelOpen = false
    devLongPressStart = 0  -- 已弃用，保留避免 nil 引用

    -- Clouds - pre-spawn from ground up to 3 screen heights
    clouds = {}
    nextCY = groundY - CLOUD_Y_GAP_BASE
    SpawnCloudsUpTo(groundY - screenH * 3)

    -- Horses
    horses = {}
    nextHH = HORSE_FIRST

    gameState = STATE_READY
    print("Game initialized. Ground=" .. math.floor(groundY) .. " Screen=" .. math.floor(screenW) .. "x" .. math.floor(screenH))
end

-- ============================================================================
-- Update: READY state
-- ============================================================================

local function UpdateReady(dt, targetX)
    -- Player follows target X on ground (walking)
    local dx = targetX - px
    px = px + dx * FOLLOW_SPEED * dt
    px = math.max(PLAYER_SIZE / 2, math.min(screenW - PLAYER_SIZE / 2, px))

    -- Animation
    if math.abs(dx) > 2 then
        pState = "run"
        pFlip = dx < 0
    else
        pState = "stand"
    end

    -- Gentle breathing bob
    py = groundY - PLAYER_SIZE / 2 + math.sin(gameTime * 2.5) * 1.5

    -- Camera smoothly lerps back to ground view
    local camTarget = 0   -- ground-level view
    camY = camY + (camTarget - camY) * math.min(1.0, 3.0 * dt)
    -- Snap when close enough to avoid perpetual drift
    if math.abs(camY - camTarget) < 0.5 then camY = camTarget end

    -- World stays alive: clouds keep sinking
    UpdateClouds(dt)
    UpdateHorses(dt)
    CleanupObjects()

    -- Maintain full cloud column: sync nextCY with sinking, fill up to 3 screens above
    -- Same pattern as UpdatePlaying — ensures clouds are always stocked for jump
    nextCY = nextCY + CLOUD_SINK * dt
    SpawnCloudsUpTo(camY - screenH * 3)
end

-- ============================================================================
-- Update: FALLING cutscene
-- Player is still mid-air, falling with gravity. Camera tracks tightly.
-- No collision — player visually falls past clouds.
-- On ground hit → STATE_READY, camera lerps smoothly from there.
-- ============================================================================

local FALL_CAM_K = 8.0  -- fast camera tracking

local function UpdateFalling(dt, targetX)
    fallingTimer = fallingTimer + dt

    -- ── 金刚冲刺复活：冲刺激活后回到 PLAYING ──
    if Dash.isDashing then
        -- 冲刺已激活，恢复分数并切回 PLAYING
        V.score = fallingDisplayScore
        V.cScore = SCORE_BASE
        maxHeight = fallingDisplayHeight
        -- 恢复 best records 如果刚提交了
        if fallingIsNewHiScore then
            hiScore = fallingDisplayScore  -- 已在 branch A 里保存过
        end
        if fallingIsNewHiHeight then
            hiHeight = fallingDisplayHeight
        end
        gameState = STATE_PLAYING
        -- 修正白龙马生成阈值：从HORSE_FIRST(900)跳到当前高度，避免每帧追赶生成
        local curHeight = groundY - py
        if curHeight > nextHH then
            local hs = math.ceil((curHeight - HORSE_FIRST) / HORSE_INTERVAL)
            nextHH = HORSE_FIRST + hs * HORSE_INTERVAL
        end
        print("[Dash] FALLING -> PLAYING revival! score=" .. V.score)
        return
    end

    -- Accelerate smoothly toward target fallingSpeed (not instant)
    if pvy < fallingSpeed then
        pvy = pvy + GRAVITY * 3 * dt  -- 3x gravity ramp-up
        if pvy > fallingSpeed then pvy = fallingSpeed end
    end
    py = py + pvy * dt
    pState = "fall"

    -- Slight X drift allowed (reduced control)
    local dx = targetX - px
    px = px + dx * FOLLOW_SPEED * 0.3 * dt
    px = math.max(PLAYER_SIZE / 2, math.min(screenW - PLAYER_SIZE / 2, px))
    if math.abs(dx) > 3 then pFlip = dx < 0 end

    -- Camera tracks player — blend from centered (far from ground) to normal (near ground)
    -- This ensures smooth visual transition when landing
    local distToGround = math.max(0, groundY - py)
    local blendT = math.min(1.0, distToGround / (screenH * 1.5))
    -- Far: player at 45% from top (centered); Near ground: player at CAM_POS (60%)
    local camPos = 0.45 * blendT + CAM_POS * (1.0 - blendT)
    local target = py - screenH * camPos
    camY = camY + (target - camY) * math.min(1.0, FALL_CAM_K * dt)

    -- Safety: keep player on screen
    local pScreenY = py - camY
    if pScreenY > screenH - PLAYER_SIZE then
        camY = py - screenH + PLAYER_SIZE
    end

    -- Clouds drift (alive world feel)
    UpdateClouds(dt)
    CleanupObjects()

    -- Sync nextCY with cloud sinking — without this, a gap forms at the top
    -- of the cloud column that grows by CLOUD_SINK * fallingDuration (up to 120px),
    -- making the first cloud unreachable when the player starts the next game
    nextCY = nextCY + CLOUD_SINK * dt

    -- Replenish cloud stream from top as camera descends
    local topCloudY = groundY
    for _, c in ipairs(clouds) do
        if not c.hit and c.y < topCloudY and c.y > camY - screenH then
            topCloudY = c.y
        end
    end
    if topCloudY > camY + GetCurrentCloudGap() then
        SpawnOneCloud(camY)
    end

    -- NO collision — player falls through clouds

    -- Ground: land → READY (camera will lerp in UpdateReady)
    if py + PLAYER_SIZE / 2 >= groundY then
        py = groundY - PLAYER_SIZE / 2
        pvy = 0
        pState = "stand"
        -- Trigger landing squash (strong: falling from high)
        landSquashTimer = LAND_SQUASH_DURATION
        landSquashIntensity = 1.0
        PlaySfx(sfx.landing)
        -- Don't snap camY — let READY's lerp handle smooth settle
        gameState = STATE_READY
        uiReadyTimer = 0  -- reset for fade-in animation
        print("FALLING: landed -> READY, camY=" .. math.floor(camY))
    end
end

-- ============================================================================
-- Update: PLAYING state
-- ============================================================================

local function UpdatePlaying(dt, targetX)
    -- ── 金刚冲刺：物理覆盖 ──
    local prevPY = py  -- 记录冲刺前 Y，用于 Y 坐标碰撞
    local dashVY, dashPY = Dash.Update(dt, px, py)

    if dashVY ~= nil then
        -- 冲刺期间：用 Dash 返回的物理值覆盖正常重力
        pvy = dashVY
        py = dashPY
        pState = "jump"  -- 冲刺期间始终显示跳跃姿态
    else
        -- 正常物理
        pvy = pvy + GRAVITY * dt
        py = py + pvy * dt
    end

    -- X following
    local dx = targetX - px
    px = px + dx * FOLLOW_SPEED * dt
    px = math.max(PLAYER_SIZE / 2, math.min(screenW - PLAYER_SIZE / 2, px))

    -- Facing direction
    if math.abs(dx) > 3 then
        pFlip = dx < 0
    end

    -- Player animation state（非冲刺时按速度判断）
    if not Dash.isDashing then
        if pvy < -20 then
            pState = "jump"
        elseif pvy > 20 then
            pState = "fall"
        end
    end

    -- Track max height
    local curHeight = math.max(0, groundY - py)
    if curHeight > maxHeight then
        maxHeight = curHeight
    end

    -- 场景报幕：首次到达各场景阈值时触发
    for i, thr in ipairs(SCENE_HEIGHTS) do
        if curHeight >= thr and not sceneBannersTriggered[i] then
            sceneBannersTriggered[i] = true
            sceneBannerText  = SCENE_BANNER_NAMES[i] or ""
            sceneBannerTimer = 3.0  -- 3秒显示
        end
    end
    if sceneBannerTimer > 0 then
        sceneBannerTimer = sceneBannerTimer - dt
    end

    -- ── 碰撞检测：冲刺 vs 正常 ──
    if Dash.isDashing then
        -- 冲刺期间：Y 坐标碰撞（经过的云/马全部算踩到）
        local hitClouds = Dash.CheckDashCloudHits(clouds, prevPY, py)
        for _, c in ipairs(hitClouds) do
            c.hit = true
            c.fadeT = CLOUD_FADE_DUR
            -- 正常计分逻辑（含连击）
            comboCount = comboCount + 1
            if c.idx > lastSteppedIndex then
                lastSteppedIndex = c.idx
            end
            local points = V.cScore
            V.score = V.score + points
            V.cScore = V.cScore + SCORE_INC
            uiScoreBumpTimer = 0.25
            uiScoreBumpScale = 1.3
            local cx = EffX(c)
            local cy = EffY(c)
            AddPopup(cx, cy, "+" .. points, comboCount)
            PlaySfx(sfx.cloud_bounce)  -- 冲刺破云音效（复用踩云音效）
        end
        local hitHorses = Dash.CheckDashHorseHits(horses, prevPY, py)
        for _, h in ipairs(hitHorses) do
            h.startled = true
            local points = V.cScore * HORSE_SCORE_X
            V.score = V.score + points
            uiScoreBumpTimer = 0.25
            uiScoreBumpScale = 1.5
            local hx = EffX(h)
            local hy = EffY(h)
            AddPopup(hx, hy, "+" .. points, comboCount)
            PlaySfx(sfx.horse_stomp)
        end
    else
        -- 正常碰撞检测
        CheckCloudCollision(dt)
        CheckHorseCollision(dt)
    end

    -- Camera
    UpdateCamera(dt)

    -- Sync spawn tracker with cloud sinking so no gap forms
    nextCY = nextCY + CLOUD_SINK * dt

    -- Spawn clouds above current view (look ahead one full screen)
    SpawnCloudsUpTo(camY - screenH)

    -- Spawn horse
    TrySpawnHorse()

    -- Wind: 随机游走 + 等推位移（在实体更新之前）
    UpdateWind(dt)
    ApplyWind(dt)

    -- Update entities
    UpdateHorses(dt)
    UpdateClouds(dt)
    CleanupObjects()
    UpdatePopups(dt)

    -- ── 调试：冲刺结束后追踪 ──
    if dashEndDebugFrames > 0 then
        dashEndDebugFrames = dashEndDebugFrames - 1
        local nearBelow = 0
        local nearAbove = 0
        local closestBelow = 99999
        local closestAbove = 99999
        for _, c in ipairs(clouds) do
            if not c.hit and not c.sinking then
                if c.y > py and c.y < py + screenH then
                    nearBelow = nearBelow + 1
                    local d = c.y - py
                    if d < closestBelow then closestBelow = d end
                elseif c.y < py and c.y > py - screenH then
                    nearAbove = nearAbove + 1
                    local d = py - c.y
                    if d < closestAbove then closestAbove = d end
                end
            end
        end
        if dashEndDebugFrames % 10 == 0 then
            print(string.format("[DashDbg] py=%.0f pvy=%.0f camY=%.0f scrY=%.0f nB=%d nA=%d cB=%.0f cA=%.0f",
                py, pvy, camY, py - camY, nearBelow, nearAbove, closestBelow, closestAbove))
        end
    end

    -- ── Branch A: player fell off screen bottom → FALLING cutscene ──
    -- Player is still mid-air; UpdateFalling handles gravity + landing
    local playerScreenY = py - camY
    if pvy > 100 and playerScreenY > screenH + PLAYER_SIZE then
        -- Save display values BEFORE resetting
        fallingDisplayScore  = V.score
        fallingDisplayHeight = maxHeight
        fallingIsNewHiScore  = V.score > hiScore
        fallingIsNewHiHeight = maxHeight > hiHeight
        fallingTimer         = 0

        -- Record best scores & submit to leaderboard
        local sessionSecs = gameTime - sessionStart
        local hiChanged = false
        if not devTeleported then
            Leaderboard.SubmitDaily(V.score)  -- 每日榜：每局都提交（独立于总榜）
            if V.score > hiScore then
                hiScore = V.score
                Leaderboard.SubmitScore(V.score, sessionSecs)
                Leaderboard.ForceRefresh()  -- 新高分后强制刷新排行榜缓存
                RankTracker.Init()          -- 刷新排名快照
                hiChanged = true
            end
            if maxHeight > hiHeight then hiHeight = maxHeight; hiChanged = true end
        end
        -- 皮肤解锁：基于本局最高高度，不受 devTeleported 限制（成就≠排行榜）
        if maxHeight > 0 then
            local peakH = math.max(hiHeight, maxHeight)
            if CloudSkin.CheckHeightUnlocks(peakH) then hiChanged = true end
        end
        if hiChanged then
            SaveBestRecords()
        end
        lastRunHeight = maxHeight
        print("Fell off screen. Score=" .. V.score .. " Height=" .. math.floor(maxHeight))

        -- Calculate fall duration based on score tiers
        local fallDuration
        if V.score < 5000 then       fallDuration = 1.5
        elseif V.score < 10000 then  fallDuration = 2.0
        elseif V.score < 20000 then  fallDuration = 2.5
        elseif V.score < 50000 then  fallDuration = 3.0
        elseif V.score < 100000 then fallDuration = 3.5
        else                       fallDuration = 4.0
        end

        -- Calculate constant fall speed to reach ground in target duration
        local distToGround = math.max(1, groundY - py)
        fallingSpeed = math.max(800, distToGround / fallDuration)

        -- Reset scoring
        V.score = 0
        maxHeight = 0
        V.cScore = SCORE_BASE
        cloudSpawnCounter = 0
        lastSteppedIndex = 0
        comboCount = 0
        popups = {}
        nextHH = HORSE_FIRST
        touchTargetX = px
        pcTargetX = px; pcLastMouseX = nil

        -- Full cloud reset: player was high up, regenerate fresh set at ground
        clouds = {}
        horses = {}
        cSpread = CLOUD_SPREAD0
        cYJitter = CLOUD_Y_JITTER0
        nextCY = groundY - CLOUD_Y_GAP_BASE
        SpawnCloudsUpTo(groundY - screenH * 3)

        gameState = STATE_FALLING
        print("-> STATE_FALLING, speed=" .. math.floor(fallingSpeed) .. " duration~" .. string.format("%.1f", fallDuration) .. "s")
        return
    end

    -- ── Branch B: ground collision (short hop, player stayed on screen) ──
    if py + PLAYER_SIZE / 2 >= groundY then
        py = groundY - PLAYER_SIZE / 2
        pvy = 0
        pState = "stand"
        -- Trigger landing squash (medium: short hop)
        landSquashTimer = LAND_SQUASH_DURATION
        landSquashIntensity = 0.6
        PlaySfx(sfx.landing)

        -- Record best scores & submit to leaderboard
        local sessionSecs = gameTime - sessionStart
        local hiChanged = false
        if not devTeleported then
            Leaderboard.SubmitDaily(V.score)  -- 每日榜：每局都提交（独立于总榜）
            if V.score > hiScore then
                hiScore = V.score
                Leaderboard.SubmitScore(V.score, sessionSecs)
                Leaderboard.ForceRefresh()  -- 新高分后强制刷新排行榜缓存
                RankTracker.Init()          -- 刷新排名快照
                hiChanged = true
            end
            if maxHeight > hiHeight then hiHeight = maxHeight; hiChanged = true end
        end
        -- 皮肤解锁：基于本局最高高度，不受 devTeleported 限制（成就≠排行榜）
        if maxHeight > 0 then
            local peakH = math.max(hiHeight, maxHeight)
            if CloudSkin.CheckHeightUnlocks(peakH) then hiChanged = true end
        end
        if hiChanged then
            SaveBestRecords()
        end
        lastRunHeight = maxHeight
        print("Short hop landed. Score=" .. V.score .. " Height=" .. math.floor(maxHeight))

        -- Reset scoring
        V.score = 0
        maxHeight = 0
        V.cScore = SCORE_BASE
        cloudSpawnCounter = 0
        lastSteppedIndex = 0
        comboCount = 0
        cSpread = CLOUD_SPREAD0
        cYJitter = CLOUD_Y_JITTER0
        popups = {}
        nextHH = HORSE_FIRST
        touchTargetX = px
        pcTargetX = px; pcLastMouseX = nil

        -- Short hop: restore stepped-on and sinking clouds, fill gaps
        for _, c in ipairs(clouds) do
            if c.hit or c.sinking then
                c.hit = false; c.fadeT = 0; c.alpha = 1.0
                c.sinking = false; c.sinkTimer = 0; c.sinkScale = 1.0
            end
        end
        -- Remove far-above leftovers
        for i = #clouds, 1, -1 do
            if clouds[i].y < camY - screenH then
                table.remove(clouds, i)
            end
        end
        -- Fill gaps where clouds were cleaned (exclude sinking — they'll vanish soon)
        nextCY = groundY - CLOUD_Y_GAP_BASE
        local targetFillY = groundY - screenH * 3
        while nextCY > targetFillY do
            local hasNearby = false
            for _, c in ipairs(clouds) do
                if not c.sinking and math.abs(c.y - nextCY) < CLOUD_Y_GAP_BASE * 0.6 then
                    hasNearby = true; break
                end
            end
            if not hasNearby then SpawnOneCloud(nextCY) end
            nextCY = nextCY - CLOUD_Y_GAP_BASE
        end
        horses = {}

        camY = 0
        gameState = STATE_READY
        print("Short hop -> READY, clouds=" .. #clouds)
    end
end

-- Background rendering → bg_renderer.lua

-- Game object rendering → game_renderer.lua

-- Loading screen rendering → loading_screen_renderer.lua

-- Game UI rendering → game_ui.lua

-- ============================================================================
-- Event: NanoVGRender
-- ============================================================================

function HandleRender(eventType, eventData)
    if not vg then return end
    RefreshScreen()
    -- 应用云朵皮肤（在 syncToG 将 img 写入 G 表之前切换 handle）
    CloudSkin.ApplyToImgTable(vg, img, defaultCloudImg, defaultCloudHitImg)
    syncToG()

    nvgBeginFrame(vg, realScreenW, screenH, dpr)

    -- Side bars: fill with sky gradient instead of black
    if gameOffsetX > 0 then
        local heightRatio = math.min(5.0, math.max(0, groundY - camY) / 20000)
        local sr1 = math.max(30, math.floor(175 - heightRatio * 28))
        local sg1 = math.max(50, math.floor(220 - heightRatio * 32))
        local sb1 = math.min(255, math.floor(245 - heightRatio * 5))
        local sr2 = math.max(20, math.floor(135 - heightRatio * 22))
        local sg2 = math.max(40, math.floor(195 - heightRatio * 28))
        local sb2 = math.min(255, math.floor(235 + heightRatio * 3))
        if heightRatio > 3.0 then
            local t = (heightRatio - 3.0) / 2.0
            sr1 = math.floor(sr1 + t * 60); sg1 = math.floor(sg1 + t * 30)
            sr2 = math.floor(sr2 + t * 40)
        end
        local sideGrad = nvgLinearGradient(vg, 0, 0, 0, screenH,
            nvgRGBA(sr1, sg1, sb1, 255), nvgRGBA(sr2, sg2, sb2, 255))
        -- Left bar
        nvgBeginPath(vg)
        nvgRect(vg, 0, 0, gameOffsetX, screenH)
        nvgFillPaint(vg, sideGrad)
        nvgFill(vg)
        -- Right bar
        nvgBeginPath(vg)
        nvgRect(vg, realScreenW - gameOffsetX, 0, gameOffsetX, screenH)
        nvgFillPaint(vg, sideGrad)
        nvgFill(vg)
    end

    -- Translate + clip to game area
    nvgSave(vg)
    nvgTranslate(vg, gameOffsetX, 0)
    nvgScissor(vg, 0, 0, screenW, screenH)

    -- 加载屏：独立渲染路径
    if gameState == STATE_LOADING then
        LoadingScreen.Draw()
        nvgResetScissor(vg)
        nvgRestore(vg)
        nvgEndFrame(vg)
        return
    end

    BgRenderer.Draw()
    GameRenderer.DrawClouds()
    GameRenderer.DrawHorses()
    GameRenderer.DrawPlayer()

    -- 冲刺 VFX（在玩家上层、UI 下层）
    if gameState == STATE_PLAYING then
        local playerScreenY = py - camY
        Dash.DrawVFX(vg, px, playerScreenY, screenW, screenH)
    end

    -- 超现实特效叠加（10万分起，在游戏元素之上、UI之下）
    if gameState == STATE_PLAYING then
        PsychedelicFX.Draw(vg, screenW, screenH, V.score)
    end

    GameRenderer.DrawPopups()
    GameUI.Draw()

    -- FALLING 状态：冲刺复活按钮（在分数面板之下）
    if gameState == STATE_FALLING then
        dashFallingBtnX, dashFallingBtnY, dashFallingBtnW, dashFallingBtnH =
            Dash.DrawFallingButton(vg, screenW, screenH, fallingTimer)
    end

    -- 实时排名 HUD（游戏中显示排名指示器+通知）
    if gameState == STATE_PLAYING then
        RankTracker.Draw(vg, screenW, screenH, V.score, gameTime)
    end

    -- 设置 & 排行榜按钮（始终可见）
    Settings.DrawButton(screenW, screenH)
    Leaderboard.DrawButton(screenW, screenH)
    if DashCharge.ADS_ENABLED then Vote.DrawButton(screenW, screenH) end
    if gameState == STATE_READY then
        Checkin.DrawButton(screenW, screenH)
        CloudSkin.DrawButton(screenW, screenH, gameTime)
    end

    -- 冲刺技能按钮（READY/PLAYING 状态显示，右下角）
    if gameState == STATE_READY or gameState == STATE_PLAYING then
        Dash.DrawButton(vg, screenW, screenH, gameState)
    end

    -- 开发者按钮（右下角，仅 DEV_MODE 可见）
    if Dash.DEV_MODE and gameState == STATE_READY and not devPanelOpen then
        local dbSize = 36
        local dbx = screenW - dbSize - 10
        local dby = screenH - dbSize - 10
        nvgBeginPath(vg)
        nvgCircle(vg, dbx + dbSize / 2, dby + dbSize / 2, dbSize / 2)
        nvgFillColor(vg, nvgRGBA(40, 20, 60, 160))
        nvgFill(vg)
        nvgStrokeWidth(vg, 1.0)
        nvgStrokeColor(vg, nvgRGBA(180, 120, 40, 120))
        nvgStroke(vg)
        useFont(vg, "body")
        nvgFontSize(vg, 12)
        nvgTextAlign(vg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
        nvgFillColor(vg, nvgRGBA(180, 160, 100, 140))
        nvgText(vg, dbx + dbSize / 2, dby + dbSize / 2, "DEV", nil)
    end

    -- 冲刺广告确认弹窗（覆盖在上层）
    if DashCharge.ADS_ENABLED then Dash.DrawAdPopup(vg, screenW, screenH) end

    -- 弹出面板（覆盖在上层）
    Settings.DrawPanel(screenW, screenH, isTouchDevice)
    Leaderboard.DrawPanel(screenW, screenH, gameTime)
    if DashCharge.ADS_ENABLED then Vote.DrawPanel(screenW, screenH, isTouchDevice, gameTime) end
    Checkin.DrawPanel(screenW, screenH)
    CloudSkin.DrawPanel(screenW, screenH, gameTime)

    -- GM 广告统计面板（覆盖在最上层）
    AdStats.CheckVisibilityChange()
    AdStats.DrawPanel(screenW, screenH)

    nvgResetScissor(vg)
    nvgRestore(vg)

    nvgEndFrame(vg)
end

-- ============================================================================
-- Event: Update
-- ============================================================================

---@param eventType string
---@param eventData UpdateEventData
function HandleUpdate(eventType, eventData)
    local dt = eventData["TimeStep"]:GetFloat()

    -- 启动日志静默恢复
    if startupLogSilenced then
        startupLogTimer = startupLogTimer + dt
        if startupLogTimer >= STARTUP_SILENCE_DURATION then
            log:SetLevel(LOG_DEBUG)
            startupLogSilenced = false
            print("[Main] Startup log silence ended, log level restored")
        end
    end

    -- 驱动云存档重试计时器（不受 adPaused 影响）
    DashCharge.UpdateRetry(dt)
    Leaderboard.UpdateRetry(dt)
    Checkin.UpdateRetry(dt)
    CloudSkin.UpdateRetry(dt)
    AdStats.Update(dt)

    -- 广告播放期间冻结所有游戏逻辑
    -- 但仍检查超时/焦点兜底，防止黑屏卡死（用 os.clock 不依赖 gameTime）
    if adPaused then
        local now = os.clock()
        -- 第二层：焦点恢复 + 宽限期
        if adFocusRestoredAt then
            if now - adFocusRestoredAt >= AD_GRACE_PERIOD then
                print("[AdGuard] Focus grace expired, force end ad session")
                -- 视为成功，补发奖励（用户从广告返回，大概率已看完）
                forceRewardPendingAd("focus_grace")
                adPaused = false
                adFocusRestoredAt = nil
                Vote.adLoading = nil
                Dash.adLoading = false
                if bgmSource_ and bgmSound_ then bgmSource_:Play(bgmSound_) end
            end
        end
        -- 第三层：绝对超时
        if adPaused and now - adSessionStart >= AD_TIMEOUT then
            print("[AdGuard] Absolute timeout (" .. AD_TIMEOUT .. "s), force end ad session")
            -- 视为成功，补发奖励（超时兜底，防黑屏）
            forceRewardPendingAd("timeout")
            adPaused = false
            adFocusRestoredAt = nil
            Vote.adLoading = nil
            Dash.adLoading = false
            if bgmSource_ and bgmSound_ then bgmSource_:Play(bgmSound_) end
        end
        if adPaused then return end
    end

    gameTime = gameTime + dt
    bgDriftTime = bgDriftTime + dt
    PsychedelicFX.Update(dt)
    Dash.UpdatePopup(dt)  -- 弹窗动画在所有状态下都需要更新

    -- DEV 按钮改为右下角独立按钮，点击处理在 HandleMouseDown/HandleTouchBegin 中

    -- 实时排名追踪更新（仅 STATE_PLAYING 时有效）
    if gameState == STATE_PLAYING then
        RankTracker.Update(dt, V.score)
    end

    -- BGM 手动循环：检测播放结束后重新播放
    if bgmSource_ and bgmSound_ and not bgmSource_:IsPlaying() then
        bgmSource_:Play(bgmSound_)
    end

    RefreshScreen()



    -- ── STATE_LOADING 更新 ──
    if gameState == STATE_LOADING then
        loadingTimer = loadingTimer + dt

        -- 平滑进度条动画（追赶 loadingTarget）
        if loadingProgress < loadingTarget then
            loadingProgress = math.min(loadingTarget,
                loadingProgress + dt * 1.5)  -- 每秒最多涨 150%
        end

        -- 淡出阶段
        if loadingDone and loadingTimer >= loadingMinTime and loadingProgress >= 0.99 then
            loadingFadeOut = loadingFadeOut + dt * 2.5  -- 0.4 秒淡出
            if loadingFadeOut >= 1.0 then
                gameState = STATE_READY
                uiReadyTimer = 0
                Checkin.TryAutoSign()
                print("[Loading] Complete → STATE_READY")
            end
        end

        return  -- 加载期间不执行游戏逻辑
    end

    -- Determine target X based on input mode
    local targetX
    if isTouchDevice then
        -- Mobile: touchTargetX is updated by TouchMove events (relative delta)
        touchTargetX = math.max(PLAYER_SIZE / 2, math.min(screenW - PLAYER_SIZE / 2, touchTargetX))
        targetX = touchTargetX
    else
        -- PC: hold-to-control (like mobile touch), so player can release & reposition mouse
        if input:GetMouseButtonDown(MOUSEB_LEFT) then
            local curMouseX = input.mousePosition.x / dpr - gameOffsetX
            if pcLastMouseX then
                pcTargetX = pcTargetX + (curMouseX - pcLastMouseX) * Settings.sensitivity
            else
                pcTargetX = curMouseX  -- first press: sync to mouse
            end
            pcLastMouseX = curMouseX
        else
            pcLastMouseX = nil  -- released: next press starts fresh
        end
        pcTargetX = math.max(PLAYER_SIZE / 2, math.min(screenW - PLAYER_SIZE / 2, pcTargetX))
        targetX = pcTargetX
    end

    -- 面板打开时暂停游戏（但 FALLING 动画继续）
    if (Settings.visible or Leaderboard.visible) and gameState ~= STATE_FALLING then
        return
    end

    -- Update animation timers
    if landSquashTimer > 0 then
        landSquashTimer = landSquashTimer - dt
    end
    if uiScoreBumpTimer > 0 then
        uiScoreBumpTimer = uiScoreBumpTimer - dt
        -- Lerp scale back to 1.0
        local t = math.max(0, uiScoreBumpTimer / 0.25)
        uiScoreBumpScale = 1.0 + (uiScoreBumpScale - 1.0) * t * t
    else
        uiScoreBumpScale = 1.0
    end

    if gameState == STATE_READY then
        uiReadyTimer = uiReadyTimer + dt
        UpdateReady(dt, targetX)
    elseif gameState == STATE_PLAYING then
        UpdatePlaying(dt, targetX)
    elseif gameState == STATE_FALLING then
        UpdateFalling(dt, targetX)
    end

    uiFallingPrevState = gameState

end

-- ============================================================================
-- Event: Input
-- ============================================================================

-- PC 端滑条拖拽标记
local draggingSettingsPC = false

local function StartGame(teleportHeight)
    if teleportHeight then
        -- === DEV TELEPORT: 传送到指定高度，以对应难度开局 ===
        -- 估算分数: score after n clouds = n² + 9n
        local P1_H, P12_H = 312 * 117, 312 * 117 + 231 * 137  -- 36504, 68151
        local cn
        if teleportHeight <= P1_H then cn = teleportHeight / 117
        elseif teleportHeight <= P12_H then cn = 312 + (teleportHeight - P1_H) / 137
        else cn = 543 + (teleportHeight - P12_H) / 157 end
        cn = math.max(0, math.floor(cn))
        local score = cn * cn + 9 * cn
        V.score = score
        V.cScore = SCORE_BASE + SCORE_INC * cn

        -- 相机与玩家位置
        camY = groundY - teleportHeight
        px = screenW / 2
        py = camY + screenH * 0.4
        pFlip = false
        touchTargetX = screenW / 2
        pcTargetX = screenW / 2; pcLastMouseX = nil
        maxHeight = teleportHeight
        cloudSpawnCounter = 0
        lastSteppedIndex = 0
        comboCount = 0
        popups = {}

        -- 难度参数（S2+ 全部已封顶）
        cSpread = CLOUD_SPREAD_MAX
        cYJitter = CLOUD_Y_JITTER_MAX

        -- 重新生成云朵
        clouds = {}
        local gap = GetCurrentCloudGap()
        nextCY = py + CLOUD_H
        SpawnOneCloud(nextCY)
        nextCY = nextCY - gap
        SpawnCloudsUpTo(camY - screenH * 2)
        local belowY = py + CLOUD_H + gap
        for i = 1, 4 do SpawnOneCloud(belowY); belowY = belowY + gap end

        -- Horse: 跳到最近的下一个马生成高度
        horses = {}
        local hs = math.ceil((teleportHeight - HORSE_FIRST) / HORSE_INTERVAL)
        nextHH = HORSE_FIRST + hs * HORSE_INTERVAL

        devTeleported = true
        devBgOverlay = false
        PsychedelicFX.Reset()

        -- 传送模式：Wind 立即以对应强度启动（跳过冷启动）
        local windStr = 0
        if V.score >= WIND.START then
            local wt = math.min(1.0, (V.score - WIND.START) / (WIND.FULL - WIND.START))
            windStr = wt * wt * (3 - 2 * wt)
        end
        if windStr > 0 then
            WIND.target = math.random() * 2 - 1
            WIND.dir = WIND.target  -- 立即到位，不等插值
            WIND.force = WIND.dir * windStr * WIND.FORCE_MAX
            WIND.lerpSpeed = WIND.LERP_SPEED_MIN
                + math.random() * (WIND.LERP_SPEED_MAX - WIND.LERP_SPEED_MIN)
            WIND.nextChangeTime = gameTime
                + WIND.CHANGE_MIN + math.random() * (WIND.CHANGE_MAX - WIND.CHANGE_MIN)
            WIND.indicatorAlpha = (V.score >= WIND.INDICATOR_FADE_START) and 1.0 or 0
            print(string.format("DEV TELEPORT WIND: str=%.2f dir=%.2f force=%.1f",
                windStr, WIND.dir, WIND.force))
        else
            WIND.dir = 0;  WIND.target = 0;  WIND.force = 0
            WIND.nextChangeTime = gameTime + WIND.CHANGE_MIN
            WIND.lerpSpeed = 0.5;  WIND.indicatorAlpha = 0
        end

        -- 统计迷云数量
        local mirageCount = 0
        for _, c in ipairs(clouds) do
            if c.isMirage then mirageCount = mirageCount + 1 end
        end
        print(string.format("DEV TELEPORT: h=%d score=%d gap=%.0f clouds=%d mirages=%d",
            teleportHeight, score, gap, #clouds, mirageCount))
    else
        -- === 正常开局 ===
        devTeleported = false
        cSpread = CLOUD_SPREAD0
        cYJitter = CLOUD_Y_JITTER0
        horses = {}
        nextHH = HORSE_FIRST
    end

    -- 共通设置
    Dash.ResetPerGame()
    DashCharge.ResetPerGame()
    Dash.ResetDoubleTap()
    RankTracker.Reset()
    gameState = STATE_PLAYING
    sessionStart = gameTime
    pvy = JUMP_POWER
    pState = "jump"
    PlaySfx(sfx.game_start)
    if not teleportHeight then print("StartGame: jump! clouds=" .. #clouds) end
end

-- Dev panel: 点击传送按钮或关闭
function HandleDevPanelClick(cx, cy)
    local pw, ph = 200, 451
    local panelX = screenW / 2 - pw / 2
    local panelY = screenH / 2 - ph / 2
    local btnW, btnH, gap = 170, 32, 5
    local bx = screenW / 2 - btnW / 2
    local by = panelY + 36

    local targets = {
        SCENE_HEIGHTS[1] - 2000,   -- S2前
        SCENE_HEIGHTS[2] - 2000,   -- S3前
        SCENE_HEIGHTS[3] - 2000,   -- S4前
        SCENE_HEIGHTS[4] - 2000,   -- S5前
        225000,                     -- 风前240w
    }

    for i = 1, #targets do
        local btnY = by + (i - 1) * (btnH + gap)
        if cx >= bx and cx <= bx + btnW and cy >= btnY and cy <= btnY + btnH then
            devPanelOpen = false
            StartGame(targets[i])
            return
        end
    end

    -- "+1冲刺" 按钮 (第6个)
    local chargeY = by + #targets * (btnH + gap)
    if cx >= bx and cx <= bx + btnW and cy >= chargeY and cy <= chargeY + btnH then
        DashCharge.AddAdCharge(1)
        print("[DEV] +1 ad charge via panel, total=" .. DashCharge.adCharges)
        return  -- 不关闭面板，方便连续点击
    end

    -- "皮肤全解/锁定" 按钮 (第7个)
    local skinY = chargeY + btnH + gap
    if cx >= bx and cx <= bx + btnW and cy >= skinY and cy <= skinY + btnH then
        local allUnlocked = CloudSkin.unlockedBits == (1 << CloudSkin.SKIN_COUNT) - 1
        if allUnlocked then
            CloudSkin.DevReset()
        else
            CloudSkin.DevUnlockAll()
        end
        return  -- 不关闭面板，方便查看状态切换
    end

    -- "清除皮肤" 按钮 (第8个)
    local skinResetY = skinY + btnH + gap
    if cx >= bx and cx <= bx + btnW and cy >= skinResetY and cy <= skinResetY + btnH then
        CloudSkin.DevReset()
        print("[DEV] Reset all skins via panel")
        return
    end

    -- "签到+1" 按钮 (第9个)
    local checkinY = skinResetY + btnH + gap
    if cx >= bx and cx <= bx + btnW and cy >= checkinY and cy <= checkinY + btnH then
        local days = Checkin.GetSignedCount() + 1
        Checkin.DevSignDays(days)
        print("[DEV] Simulated checkin to " .. days .. " days")
        return
    end

    -- "签到清除" 按钮 (第10个)
    local checkinResetY = checkinY + btnH + gap
    if cx >= bx and cx <= bx + btnW and cy >= checkinResetY and cy <= checkinResetY + btnH then
        Checkin.DevReset()
        print("[DEV] Reset all checkin data via panel")
        return
    end

    -- 关闭按钮 (第11个)
    local closeY = checkinResetY + btnH + gap
    if cx >= bx and cx <= bx + btnW and cy >= closeY and cy <= closeY + btnH then
        devPanelOpen = false
        return
    end

    -- 点击面板外关闭
    if cx < panelX or cx > panelX + pw or cy < panelY or cy > panelY + ph then
        devPanelOpen = false
    end
end

---@param eventType string
---@param eventData MouseButtonDownEventData
function HandleMouseDown(eventType, eventData)
    -- 触摸设备上引擎会把 Touch 模拟为 Mouse 事件，跳过以防双重触发
    if isTouchDevice then return end

    local button = eventData["Button"]:GetInt()
    if button ~= MOUSEB_LEFT then return end

    -- 转换到游戏坐标
    local mx = input.mousePosition.x / dpr - gameOffsetX
    local my = input.mousePosition.y / dpr

    -- GM 广告统计面板优先拦截
    if AdStats.visible then
        AdStats.HandleClick(mx, my, screenW, screenH)
        return
    end
    -- 面板优先拦截 (投票 > 排行榜 > 设置)
    if Vote.visible then
        Vote.HandleClick(mx, my, screenW, screenH, false)
        return
    end
    if Leaderboard.visible then
        Leaderboard.HandleClick(mx, my, screenW, screenH, false)
        return
    end
    if Settings.visible then
        if Settings.HandleClick(mx, my, screenW, screenH, false) then
            draggingSettingsPC = true  -- 可能开始拖拽滑条
        end
        return
    end
    if Checkin.panelOpen then
        Checkin.HandleClick(mx, my, screenW, screenH, false)
        return
    end
    if CloudSkin.panelOpen then
        CloudSkin.HandleClick(mx, my, screenW, screenH, false)
        return
    end
    -- Dev panel intercept
    if devPanelOpen then
        HandleDevPanelClick(mx, my)
        return
    end
    -- 按钮检查（设置在左、排行榜在右、投票在最右，按位置从左到右检查）
    if Settings.HandleClick(mx, my, screenW, screenH, false) then
        draggingSettingsPC = true
        return
    end
    if Leaderboard.HandleClick(mx, my, screenW, screenH, false) then return end
    if Vote.HandleClick(mx, my, screenW, screenH, false) then return end
    if gameState == STATE_READY then
        if Checkin.HandleClick(mx, my, screenW, screenH, false) then return end
        if CloudSkin.HandleClick(mx, my, screenW, screenH, false) then return end
        -- DEV 按钮（右下角）
        if Dash.DEV_MODE and not devPanelOpen then
            local dbSize = 36
            local dbx = screenW - dbSize - 10
            local dby = screenH - dbSize - 10
            if mx >= dbx and mx <= dbx + dbSize and my >= dby and my <= dby + dbSize then
                devPanelOpen = true
                return
            end
        end
    end

    if gameState == STATE_LOADING then return end   -- block during loading

    -- 冲刺广告弹窗优先拦截（含同帧防穿透）
    if Dash.showAdPopup then
        local action = Dash.HandlePopupClick(mx, my, screenW, screenH)
        if action == "confirm" then
            Dash.WatchAd(false, py)  -- 确认：看广告获得充能
        end
        return  -- 弹窗期间吃掉所有点击
    end
    if Dash.IsPopupJustClosed() then return end  -- 同帧防穿透
    if Dash.adLoading or Vote.adLoading then return end  -- 广告播放中吃掉点击

    -- FALLING 状态：仅允许冲刺复活按钮点击（仅广告充能可复活）
    if gameState == STATE_FALLING then
        if dashFallingBtnW > 0 and Dash.HitTestFallingButton(mx, my, dashFallingBtnX, dashFallingBtnY, dashFallingBtnW, dashFallingBtnH) then
            if Dash.HasAdCharge() then
                Dash.RevivalDash(py)
            else
                Dash.WatchAd(true, py)
            end
        end
        return
    end

    -- PLAYING 状态：有充能才响应按钮/双击，局内不看广告
    if gameState == STATE_PLAYING then
        if Dash.HasCharge() and Dash.CanUse() then
            if Dash.HitTestButton(mx, my, screenW, screenH) then
                Dash.TriggerDash(py)
                return
            end
        end
    end

    -- READY 状态：冲刺按钮/提示区域 → 弹窗确认
    if gameState == STATE_READY then
        if DashCharge.ADS_ENABLED
            and (Dash.HitTestButton(mx, my, screenW, screenH)
                or Dash.HitTestHint(mx, my, screenW, screenH)) then
            Dash.ShowAdPopup()
            return
        end
        StartGame()
    end
end

-- ============================================================================
-- Event: Touch Input (mobile relative control)
-- ============================================================================

---@param eventType string
---@param eventData TouchBeginEventData
function HandleTouchBegin(eventType, eventData)
    isTouchDevice = true

    local tx = eventData:GetInt("X") / dpr - gameOffsetX
    local ty = eventData:GetInt("Y") / dpr

    -- GM 广告统计面板优先拦截
    if AdStats.visible then
        AdStats.HandleClick(tx, ty, screenW, screenH)
        return
    end
    -- 面板优先拦截
    if Vote.visible then
        Vote.HandleClick(tx, ty, screenW, screenH, true)
        return
    end
    if Leaderboard.visible then
        Leaderboard.HandleClick(tx, ty, screenW, screenH, true)
        return
    end
    if Settings.visible then
        Settings.HandleClick(tx, ty, screenW, screenH, true)
        return
    end
    if Checkin.panelOpen then
        Checkin.HandleClick(tx, ty, screenW, screenH, true)
        return
    end
    if CloudSkin.panelOpen then
        CloudSkin.HandleClick(tx, ty, screenW, screenH, true)
        return
    end
    -- Dev panel intercept
    if devPanelOpen then
        HandleDevPanelClick(tx, ty)
        return
    end
    -- 按钮检查（设置在左、排行榜在右、投票在最右）
    if Settings.HandleClick(tx, ty, screenW, screenH, true) then return end
    if Leaderboard.HandleClick(tx, ty, screenW, screenH, true) then return end
    if Vote.HandleClick(tx, ty, screenW, screenH, true) then return end
    if gameState == STATE_READY then
        if Checkin.HandleClick(tx, ty, screenW, screenH, true) then return end
        if CloudSkin.HandleClick(tx, ty, screenW, screenH, true) then return end
        -- DEV 按钮（右下角）
        if Dash.DEV_MODE and not devPanelOpen then
            local dbSize = 36
            local dbx = screenW - dbSize - 10
            local dby = screenH - dbSize - 10
            if tx >= dbx and tx <= dbx + dbSize and ty >= dby and ty <= dby + dbSize then
                devPanelOpen = true
                return
            end
        end
    end

    -- 冲刺广告弹窗优先拦截（含同帧防穿透）
    if Dash.showAdPopup then
        local action = Dash.HandlePopupClick(tx, ty, screenW, screenH)
        if action == "confirm" then
            Dash.WatchAd(false, py)  -- 确认：看广告获得充能
        end
        return  -- 弹窗期间吃掉所有点击
    end
    if Dash.IsPopupJustClosed() then return end  -- 同帧防穿透
    if Dash.adLoading or Vote.adLoading then return end  -- 广告播放中吃掉点击

    -- Sync touchTargetX to current player position on first touch
    touchTargetX = px
    if gameState == STATE_LOADING then return end   -- block during loading

    -- FALLING 状态：仅允许冲刺复活按钮点击（仅广告充能可复活）
    if gameState == STATE_FALLING then
        if dashFallingBtnW > 0 and Dash.HitTestFallingButton(tx, ty, dashFallingBtnX, dashFallingBtnY, dashFallingBtnW, dashFallingBtnH) then
            if Dash.HasAdCharge() then
                Dash.RevivalDash(py)
            else
                Dash.WatchAd(true, py)
            end
        end
        return
    end

    -- PLAYING 状态：有充能才响应按钮/双击，局内不看广告
    if gameState == STATE_PLAYING then
        if Dash.HasCharge() and Dash.CanUse() then
            if Dash.HitTestButton(tx, ty, screenW, screenH) then
                Dash.TriggerDash(py)
                return
            end
            -- 双击屏幕触发冲刺
            if Dash.CheckDoubleTap() then
                Dash.TriggerDash(py)
                return
            end
        else
            -- 无充能：仍然记录点击时间
            Dash.CheckDoubleTap()
        end
    end

    -- READY 状态：冲刺按钮/提示区域弹出广告确认弹窗
    if gameState == STATE_READY then
        if DashCharge.ADS_ENABLED
            and (Dash.HitTestButton(tx, ty, screenW, screenH)
                or Dash.HitTestHint(tx, ty, screenW, screenH)) then
            Dash.ShowAdPopup()
            return
        end
        -- Dev panel: 长按设置按钮3秒触发（HandleUpdate中检测）
        StartGame()
    end
end

---@param eventType string
---@param eventData TouchMoveEventData
function HandleTouchMove(eventType, eventData)
    -- 面板打开时拦截滑动
    if Settings.visible or Leaderboard.visible or Vote.visible then
        -- 设置面板滑条拖拽
        if Settings.visible then
            local tx = eventData:GetInt("X") / dpr - gameOffsetX
            local ty = eventData:GetInt("Y") / dpr
            Settings.HandleDrag(tx, ty, screenW, screenH, true)
        end
        return
    end

    local dx = eventData:GetInt("DX")
    -- Apply sensitivity: small finger movement → large character movement
    touchTargetX = touchTargetX + (dx / dpr) * Settings.sensitivity
end

---@param eventType string
---@param eventData TouchEndEventData
function HandleTouchEnd(eventType, eventData)
    Settings.HandleRelease()
end

-- ============================================================================
-- Event: Mouse Move & Up (PC slider drag)
-- ============================================================================

function HandleMouseMove(eventType, eventData)
    if isTouchDevice then return end
    if Settings.visible and draggingSettingsPC then
        local mx = input.mousePosition.x / dpr - gameOffsetX
        local my = input.mousePosition.y / dpr
        Settings.HandleDrag(mx, my, screenW, screenH, false)
    end
end

function HandleMouseUp(eventType, eventData)
    if isTouchDevice then return end
    if draggingSettingsPC then
        Settings.HandleRelease()
        draggingSettingsPC = false
    end
end

---@param eventType string
---@param eventData KeyDownEventData
function HandleKeyDown(eventType, eventData)
    local key = eventData["Key"]:GetInt()

    -- ESC 关闭面板
    if key == KEY_ESCAPE then
        if Vote.visible then Vote.visible = false; return end
        if Leaderboard.visible then Leaderboard.visible = false; return end
        if Settings.visible then Settings.visible = false; return end
    end

    -- 面板打开时拦截
    if Settings.visible or Leaderboard.visible or Vote.visible then return end

    if gameState == STATE_LOADING then return end   -- block during loading
    if gameState == STATE_FALLING then return end  -- block during cutscene

    if key == KEY_SPACE then
        if gameState == STATE_READY then
            StartGame()
        elseif gameState == STATE_PLAYING then
            -- PC端空格键触发冲刺
            if Dash.HasCharge() and Dash.CanUse() then
                Dash.TriggerDash(py)
            end
        end
    end

    -- DEV: 仅 GM_OWNER 可用键盘快捷键
    if Dash.DEV_MODE then
        -- 1=预览S1, 2-5=传送到场景过渡前2000px（任何状态可传送，不计排行榜）
        -- 6-9=预览过渡中点
        if key == KEY_1 then devBgOverlay = 10000
        elseif key == KEY_2 then StartGame(SCENE_HEIGHTS[1] - 2000)   -- S1→S2前 = 18000
        elseif key == KEY_3 then StartGame(SCENE_HEIGHTS[2] - 2000)   -- S2→S3前 = 68000
        elseif key == KEY_4 then StartGame(SCENE_HEIGHTS[3] - 2000)   -- S3→S4前 = 248000
        elseif key == KEY_5 then StartGame(SCENE_HEIGHTS[4] - 2000)   -- S4→S5前 = 848000
        elseif key == KEY_6 then StartGame(225000)                     -- 传送到≈240万分（风起前）
        elseif key == KEY_7 then devBgOverlay = SCENE_HEIGHTS[2]      -- S2→S3 过渡中点
        elseif key == KEY_8 then devBgOverlay = SCENE_HEIGHTS[3]      -- S3→S4 过渡中点
        elseif key == KEY_9 then
            -- DEV: +1 局外冲刺充能（adCharges，跨局持久化）
            DashCharge.AddAdCharge(1)
            print("[DEV] +1 ad charge via KEY_9, total=" .. DashCharge.adCharges)
        elseif key == KEY_0 then
            -- 数字→true（解锁高度，保留 HUD）；true→false（关闭）；false→true（开启 HUD）
            if type(devBgOverlay) == "number" then devBgOverlay = true
            else devBgOverlay = not devBgOverlay end
        end
    end
end

-- ============================================================================
-- Lifecycle
-- ============================================================================

function Start()
    graphics.windowTitle = "踩云之上"

    -- 启动阶段静默日志（抑制 Twemoji 跨线程加载等无害警告）
    log:SetLevel(LOG_NONE)
    startupLogSilenced = true
    startupLogTimer = 0

    -- Create NanoVG context
    vg = nvgCreate(1)
    if not vg then
        print("ERROR: Failed to create NanoVG context")
        return
    end
    print("NanoVG context created")

    -- 主线程预加载 Twemoji emoji 字体，避免渲染线程首次遇到 emoji 时跨线程加载报错
    cache:GetResource("Font", "Fonts/Twemoji.Mozilla.ttf")

    -- Font loading (with DWP hot-reload)
    local MISANS_PATH = "Fonts/MiSans-Regular.ttf"
    fontSans = nvgCreateFont(vg, "sans", MISANS_PATH)

    -- 全局字体 handle 映射表（供 useFont() 查找，异步下载后可热更新）
    fontId = { sans = fontSans }

    local fontDefs = {
        { name = "body",    path = "Fonts/LXGWWenKai-Regular.ttf" },
        { name = "title",   path = "Fonts/LXGWWenKai-Bold.ttf" },
        { name = "xiaokai", path = "Fonts/SlideYouRan.ttf" },
        { name = "combo",   path = "Fonts/ZCOOLKuaiLe-Regular.ttf" },
    }

    -- 第一遍：尝试同步加载（本地已有的字体立即生效）
    local pendingFonts = {}
    for _, def in ipairs(fontDefs) do
        local handle = nvgCreateFont(vg, def.name, def.path)
        if handle >= 0 then
            fontId[def.name] = handle
        else
            -- DWP 未就绪：用 MiSans 临时注册保证文字可见，名字加 _fb 后缀避免占用原名
            local fbName = def.name .. "_fb"
            handle = nvgCreateFont(vg, fbName, MISANS_PATH)
            fontId[def.name] = handle  -- 临时指向 MiSans handle
            pendingFonts[#pendingFonts + 1] = def
            print("[Font] " .. def.name .. " not ready → MiSans fallback, async downloading...")
        end
    end

    -- Fallback chain: custom fonts → MiSans (for any missing glyphs)
    for _, def in ipairs(fontDefs) do
        local h = fontId[def.name]
        if h and h >= 0 and fontSans >= 0 then
            nvgAddFallbackFontId(vg, h, fontSans)
        end
    end

    -- 异步预下载未就绪的字体 → 下载完成后注册原名并热替换 handle
    for _, def in ipairs(pendingFonts) do
        cache:GetResourceAsync("Font", def.path, function(resource)
            if resource then
                -- 文件已下载到本地，用原名注册真实字体
                local realHandle = nvgCreateFont(vg, def.name, def.path)
                if realHandle >= 0 then
                    if fontSans >= 0 then nvgAddFallbackFontId(vg, realHandle, fontSans) end
                    fontId[def.name] = realHandle  -- 热替换：下一帧 useFont() 自动生效
                    print("[Font] " .. def.name .. " hot-reloaded (handle=" .. realHandle .. ")")
                else
                    print("[Font] " .. def.name .. " downloaded but register failed, keeping fallback")
                end
            else
                print("[Font] " .. def.name .. " download failed, keeping MiSans fallback")
            end
        end)
    end

    print("Fonts loaded: sans=" .. tostring(fontSans)
        .. " body=" .. tostring(fontId.body)
        .. " title=" .. tostring(fontId.title)
        .. " xiaokai=" .. tostring(fontId.xiaokai))

    -- Load sprite images
    for k, path in pairs(SPRITE_PATHS) do
        img[k] = nvgCreateImage(vg, path, 0)
        print("Sprite [" .. k .. "] handle=" .. tostring(img[k]))
    end
    -- 保存白云默认 handle（皮肤系统回退用）
    defaultCloudImg    = img.cloud
    defaultCloudHitImg = img.cloud_hit

    -- Load ground image (tiling)
    bgGround = nvgCreateImage(vg, "image/ground_clean_20260408225247.png", 3)
    print("BG ground handle=" .. tostring(bgGround))

    -- Load sky background images (no repeat, full-screen overlay)
    for si, scene in ipairs(SCENE_DATA) do
        if scene.skyPath then
            sceneImg.sky[si] = nvgCreateImage(vg, scene.skyPath, 0)
            print(string.format("BG sky[%d] handle=%s path=%s", si, tostring(sceneImg.sky[si]), scene.skyPath))
        end
    end

    -- Load parallax layer images (REPEATX|REPEATY for vertical tiling)
    for _, scene in ipairs(SCENE_DATA) do
        for _, layer in ipairs(scene.layers) do
            if not sceneImg.layer[layer.key] then
                sceneImg.layer[layer.key] = nvgCreateImage(vg, layer.path, 3)
                print(string.format("BG layer[%s] handle=%s", layer.key, tostring(sceneImg.layer[layer.key])))
            end
        end
    end

    -- Audio scene
    sndScene = Scene()
    sndNode = sndScene:CreateChild("SFX")

    -- SoundListener（引擎必须有 Listener 才能输出音频）
    local listenerNode = sndScene:CreateChild("Listener")
    listenerNode:CreateComponent("SoundListener")
    audio:SetListener(listenerNode:GetComponent("SoundListener"))

    -- BGM: loop playback
    bgmSound_ = cache:GetResource("Sound", "audio/bgm_main.ogg")
    if bgmSound_ then
        bgmSound_:SetLooped(true)
        bgmSource_ = sndNode:CreateComponent("SoundSource")
        bgmSource_:SetSoundType("Music")
        bgmSource_.gain = 0.5
        bgmSource_:Play(bgmSound_)
        print("BGM playing (looped=" .. tostring(bgmSound_:IsLooped()) .. ")")
    else
        print("WARNING: BGM file not found")
    end

    -- Load sound effects
    sfx.cloud_bounce = cache:GetResource("Sound", "audio/cloud_bounce.ogg")
    sfx.horse_stomp  = cache:GetResource("Sound", "audio/horse_stomp.ogg")
    sfx.game_start   = cache:GetResource("Sound", "audio/game_start.ogg")
    sfx.landing      = cache:GetResource("Sound", "audio/landing.ogg")
    sfx.energy_ding     = cache:GetResource("Sound", "audio/sfx/energy_ding.ogg")
    sfx.dash_cloud_hit  = cache:GetResource("Sound", "audio/sfx/dash_cloud_hit.ogg")
    print("SFX loaded: bounce=" .. tostring(sfx.cloud_bounce ~= nil)
        .. " stomp=" .. tostring(sfx.horse_stomp ~= nil)
        .. " start=" .. tostring(sfx.game_start ~= nil)
        .. " land=" .. tostring(sfx.landing ~= nil))

    -- Initial screen
    RefreshScreen()

    -- Init modules
    Settings.Init(vg)
    Settings.ApplyAudio()
    Leaderboard.Init(vg)
    Vote.Init(vg)
    Checkin.Init(vg)
    CloudSkin.Init(vg)
    Dash.Init(vg)
    DashCharge.Init()
    Checkin.LoadFromCloud()
    CloudSkin.LoadFromCloud()
    -- 签到回调：冲刺奖励 → AddAdCharge，皮肤奖励 → Unlock
    Checkin.onDashReward = function(count) DashCharge.AddAdCharge(count) end
    Checkin.onSkinReward = function(skinId) CloudSkin.Unlock(skinId) end
    AdStats.Init(vg)

    -- 崩溃恢复：检查上次是否有未发放的广告奖励（先写后播机制）
    AdRecovery.CheckOnStartup({
        dash = function()
            print("[AdRecovery] Startup: recovering dash charge")
            AdStats.RecordRescue("dash")
            DashCharge.RecordAdWatch()
            DashCharge.AddAdCharge(1)
            Leaderboard.AddMerit(1)    -- 视为看完广告，奖励功德
        end,
        vote = function(option)
            print("[AdRecovery] Startup: recovering vote for " .. tostring(option))
            AdStats.RecordRescue("vote")
            if option then
                Vote.OnAdComplete(option)
            end
        end,
    })

    -- 打印当前用户 ID（GM 功能用）
    local myUid = clientCloud and clientCloud.userId or "unknown"
    print("[GM] Current userId = " .. tostring(myUid))
    -- 能量转化为充能时播放提示音
    DashCharge.onEnergyCharged = function()
        PlaySfx(sfx.energy_ding)
    end

    -- 预加载排行榜和投票数据（不等用户点击面板按钮）
    Leaderboard.FetchAll()
    Leaderboard.LoadCloudState()
    Vote.Fetch()

    -- 广告会话共用入口：启动广告时记录时间戳
    local function adStart(tag)
        adPaused = true
        adSessionStart = os.clock()
        adFocusRestoredAt = nil
        if bgmSource_ then bgmSource_:Stop() end
        print("[" .. tag .. "] Ad started, game paused")
    end
    local function adEnd(tag)
        adPaused = false
        adFocusRestoredAt = nil
        if bgmSource_ and bgmSound_ then bgmSource_:Play(bgmSound_) end
        print("[" .. tag .. "] Ad ended, game resumed")
    end

    Vote.onAdStart = function() adStart("Vote") end
    Vote.onAdEnd   = function() adEnd("Vote") end
    Dash.onAdStart = function() adStart("Dash") end
    Dash.onAdEnd   = function() adEnd("Dash") end
    Dash.onPlaySfx = PlaySfx     -- 注入音效播放能力

    -- 焦点恢复事件（第二层防线：SDK回调丢失时的兜底）
    SubscribeToEvent("InputFocus", function(_, eventData)
        local focus = eventData["Focus"]:GetBool()
        if focus and adPaused and not adFocusRestoredAt then
            adFocusRestoredAt = os.clock()
            print("[AdGuard] Focus restored, grace period started (" .. AD_GRACE_PERIOD .. "s)")
        end
    end)
    -- 冲刺开始：预生成云朵到目标高度
    Dash.onDashStart = function(startY, targetY)
        SpawnCloudsUpTo(targetY - screenH)
        print("[Dash] Pre-spawned clouds to Y=" .. math.floor(targetY))
    end
    -- 冲刺结束：在着陆区 + 恢复区补充新云（冲刺路径上的云全被踩碎了）
    -- 着陆云（下方）：让玩家有东西踩
    -- 恢复云（上方）：玩家弹跳时经过，重置 pvy=-555 持续攀升，最终连接高空预生成区
    Dash.onDashEnd = function()
        local gap = GetCurrentCloudGap()

        -- ① 下方着陆区：py+gap*0.5 ~ py+screenH*1.5
        local spawnY = py + gap * 0.5
        local bottomY = py + screenH * 1.5
        local countBelow = 0
        while spawnY < bottomY do
            SpawnOneCloud(spawnY)
            spawnY = spawnY + gap
            countBelow = countBelow + 1
        end

        -- ② 上方恢复区：py-gap ~ py-screenH（弹跳可达范围，形成向上的云梯）
        -- 玩家弹跳 BOUNCE_POWER=-555 可达 236 单位，远大于 gap(117)，
        -- 所以每次弹跳都能穿过上方的云获得速度重置，持续攀升
        local spawnAbove = py - gap
        local topY = py - screenH
        local countAbove = 0
        while spawnAbove > topY do
            SpawnOneCloud(spawnAbove)
            spawnAbove = spawnAbove - gap
            countAbove = countAbove + 1
        end

        dashEndDebugFrames = 60  -- 追踪后续60帧（覆盖完整弹跳周期）
        -- 统计当前可用云
        local aliveCount = 0
        local nearBelow = 0
        local nearAbove = 0
        for _, c in ipairs(clouds) do
            if not c.hit and not c.sinking then
                aliveCount = aliveCount + 1
                if c.y > py and c.y < py + screenH * 2 then
                    nearBelow = nearBelow + 1
                end
                if c.y < py and c.y > py - screenH then
                    nearAbove = nearAbove + 1
                end
            end
        end
        print(string.format("[Dash] Spawned %d below + %d above Y=%.0f | gap=%.0f alive=%d nearB=%d nearA=%d",
            countBelow, countAbove, py, gap, aliveCount, nearBelow, nearAbove))
    end

    -- Load best records: local first (sync), then cloud (async, takes higher)
    local localRecords = LoadBestRecordsLocal()
    if localRecords then
        if localRecords.hiScore and localRecords.hiScore > hiScore then
            hiScore = localRecords.hiScore
        end
        if localRecords.hiHeight and localRecords.hiHeight > hiHeight then
            hiHeight = localRecords.hiHeight
        end
        print("[BestRecords] Local loaded: hiScore=" .. hiScore .. " hiHeight=" .. hiHeight)
    end

    if clientCloud then
        clientCloud:Get("best_records", {
            ok = function(values, iscores)
                if values and values["best_records"] then
                    local saved = values["best_records"]
                    if saved.hiScore and saved.hiScore > hiScore then
                        hiScore = saved.hiScore
                    end
                    if saved.hiHeight and saved.hiHeight > hiHeight then
                        hiHeight = saved.hiHeight
                    end
                    print("[BestRecords] Cloud loaded: hiScore=" .. hiScore .. " hiHeight=" .. hiHeight)
                end
                hiRecordsLoaded = true
            end,
            error = function(code, msg)
                print("[BestRecords] Cloud load error: " .. tostring(code) .. " " .. tostring(msg))
                hiRecordsLoaded = true
            end
        })
    end

    -- Init game state（InitGame 内部会设 STATE_READY，这里恢复为 STATE_LOADING）
    InitGame()
    gameState = STATE_LOADING

    -- 实时排名追踪初始化（拉取总人数、排名、前100快照）
    RankTracker.Init()

    -- ── DWP 下载监听：加载屏进度 ──
    -- ObserveDownloads 自动追踪所有后台下载（字体、图片、音效等）
    -- onProgress 更新进度，onComplete 标记完成
    loadingObserveId = cache:ObserveDownloads(
        function(completedCount, totalCount, completedBytes)
            if totalCount > 0 then
                loadingTarget = completedCount / totalCount
            end
            print(string.format("[Loading] %d/%d (%.0f%%)",
                completedCount, totalCount, (loadingTarget * 100)))
        end,
        function(completedBytes)
            -- 全部下载完成
            loadingTarget = 1.0
            loadingDone = true
            print("[Loading] All downloads complete (" .. tostring(completedBytes) .. " bytes)")
        end
    )

    -- 安全网：如果没有任何待下载资源（全部本地缓存命中），直接标记完成
    -- ObserveDownloads 在无下载时不会触发 onComplete，需要手动处理
    local safetyElapsed = 0
    SubscribeToEvent("Update", function(_, ed)
        if gameState ~= STATE_LOADING then return end
        safetyElapsed = safetyElapsed + ed:GetFloat("TimeStep")
        if safetyElapsed > 0.5 and not loadingDone then
            -- 0.5 秒内没有任何下载活动 → 所有资源已就绪
            loadingTarget = 1.0
            loadingDone = true
            print("[Loading] No pending downloads, all resources local")
        end
    end)

    -- Subscribe events
    SubscribeToEvent(vg, "NanoVGRender", "HandleRender")
    SubscribeToEvent("Update", "HandleUpdate")
    SubscribeToEvent("MouseButtonDown", "HandleMouseDown")
    SubscribeToEvent("MouseButtonUp", "HandleMouseUp")
    SubscribeToEvent("MouseMove", "HandleMouseMove")
    SubscribeToEvent("TouchBegin", "HandleTouchBegin")
    SubscribeToEvent("TouchMove", "HandleTouchMove")
    SubscribeToEvent("TouchEnd", "HandleTouchEnd")
    SubscribeToEvent("KeyDown", "HandleKeyDown")

    print("=== 踩云之上 Started ===")
    print("Screen: " .. math.floor(screenW) .. "x" .. math.floor(screenH) .. " DPR=" .. dpr)
end

function Stop()
    if vg then
        nvgDelete(vg)
        vg = nil
    end
    print("=== 踩云之上 Stopped ===")
end
