---@diagnostic disable: undefined-global
-- ============================================================================
-- 金刚冲刺 (Vajra Dash) Module
-- 看激励视频广告获得冲刺技能，向上猛冲 72 米，无敌穿云
-- 充能管理已委托给 DashCharge 模块（双轨充能 + 每日广告池）
-- ============================================================================

local DashCharge  = require "dash_charge"
local AdStats     = require "gm_ad_stats"
local AdRecovery  = require "ad_recovery"
local Leaderboard = require "leaderboard"

local Dash = {}

-- ── 常量 ──
local DEV_FREE_DASH     = false      -- 生产模式：冲刺需要广告
local GM_OWNER_UID      = "1193166727"  -- 开发者 UID，仅此 UID 可见 GM 面板
Dash.DEV_MODE           = false      -- 运行时由 InitDevMode 设置
local DASH_HEIGHT       = 7200       -- 72m = 7200 height units
local DASH_SPEED        = 2400       -- px/s 向上速度（约 3 秒完成）
local DASH_MAX_PER_GAME = 5          -- 每局最多使用 5 次（含复活）
local DASH_COOLDOWN     = 0.5        -- 使用后冷却时间（防连按）

-- 冲刺阶段时长
local PHASE_CHARGE      = 0.3        -- 蓄力阶段
local PHASE_APEX        = 0.3        -- 到达顶点阶段

-- 视觉特效常量
local VFX_TRAIL_COUNT   = 8          -- 残影数量
local VFX_SPEED_LINE_COUNT = 12      -- 速度线数量
local VFX_SEAL_ROTATE_SPEED = 2.0    -- 佛印旋转速度 rad/s
local VFX_SHIELD_PULSE_SPEED = 4.0   -- 金刚罩脉动速度

-- 配色
local COLOR_GOLD       = { r = 255, g = 215, b = 50 }
local COLOR_DARK_GOLD  = { r = 180, g = 140, b = 30 }
local COLOR_WHITE_HOT  = { r = 255, g = 250, b = 230 }
local COLOR_SEAL       = { r = 200, g = 160, b = 60 }

-- ── 状态 ──
-- 注意: Dash.charges 已移除，充能管理委托给 DashCharge 模块
Dash.usedCount    = 0          -- 本局已使用次数
Dash.isDashing    = false      -- 是否正在冲刺
Dash.cooldownTimer = 0         -- 冷却计时器
Dash.adLoading    = false      -- 正在播放广告

-- 冲刺物理状态
local dashStartY    = 0        -- 冲刺起始 Y
local dashTargetY   = 0        -- 冲刺目标 Y (startY - DASH_HEIGHT)
local dashTimer     = 0        -- 冲刺已持续时间
local dashPhase     = "idle"   -- idle / charge / dash / apex
local dashDuration  = 0        -- 冲刺运动阶段总时长

-- 视觉特效状态
local vfxTrail      = {}       -- 残影位置记录 {x, y, alpha}
local vfxTrailTimer = 0        -- 残影采样计时
local vfxSpeedLines = {}       -- 速度线 {x, y, len, speed, alpha}
local vfxSealAngle  = 0        -- 佛印旋转角度
local vfxShockwave  = 0        -- 冲击波扩散进度 0~1
local vfxShockAlpha = 0        -- 冲击波透明度
local vfxScreenShake = 0       -- 屏幕震动强度
local vfxParticles  = {}       -- 顶点粒子

-- 按钮 UI 状态
local btnIcon       = nil      -- NanoVG 图标句柄
local BTN_SIZE      = 60
local BTN_MARGIN_R  = 15
local BTN_MARGIN_B  = 80

-- 双击触发状态
local lastTapTime   = 0        -- 上次点击时间（os.clock）
local DOUBLE_TAP_INTERVAL = 0.35  -- 双击判定间隔（秒）

-- 双击操作提示（进入游戏后短暂显示）
local hintTimer     = 0        -- 提示倒计时（秒）
local HINT_DURATION = 4.0      -- 显示总时长
local HINT_FADE     = 1.0      -- 最后淡出时长
local hintDismissed = false    -- 本局用过冲刺后不再提示

-- 广告确认弹窗状态
Dash.showAdPopup    = false    -- 弹窗是否可见（供 main.lua 拦截点击）
local popupAlpha    = 0        -- 弹窗渐入动画 0~1
local popupCloseTime  = -1     -- 弹窗关闭时的时间（防同帧穿透）
local POPUP_FADE_SPEED = 6.0   -- 渐入速度

-- 能量获得视觉反馈
local energyPulseTimer = 0     -- 充能环脉冲计时（踩云时触发闪光）
local ENERGY_PULSE_DURATION = 0.5  -- 脉冲动画时长

-- ── 音效资源 ──
local dashSfx = {}             -- 音效 Sound 资源表

-- ── 回调（由 main.lua 注入） ──
Dash.onAdStart  = nil          -- function() 暂停游戏和BGM
Dash.onAdEnd    = nil          -- function() 恢复游戏和BGM
Dash.onDashStart = nil         -- function(startY, targetY) 冲刺开始回调
Dash.onDashEnd  = nil          -- function() 冲刺结束回调
Dash.onDashScore = nil         -- function(cloudOrHorse) 冲刺经过云/马时回调
Dash.onPlaySfx  = nil          -- function(sound) 播放音效（由 main.lua 注入 PlaySfx）

-- ============================================================================
-- Init
-- ============================================================================

function Dash.Init(vg)
    -- GM 面板：仅开发者 UID 可见
    local myUid = clientCloud and tostring(clientCloud.userId) or ""
    Dash.DEV_MODE = (myUid == GM_OWNER_UID)
    if Dash.DEV_MODE then
        DEV_FREE_DASH = true  -- 开发者自己仍享受免广告
        print("[Dash] GM mode ON for uid=" .. myUid)
    end

    -- 加载技能图标
    btnIcon = nvgCreateImage(vg, "image/dash_icon.png", 0)
    if btnIcon and btnIcon < 0 then btnIcon = nil end

    -- 加载冲刺音效组
    dashSfx.charge = cache:GetResource("Sound", "audio/sfx/dash_charge.ogg")
    dashSfx.launch = cache:GetResource("Sound", "audio/sfx/dash_launch.ogg")
    dashSfx.apex   = cache:GetResource("Sound", "audio/sfx/dash_apex.ogg")

    print("[Dash] Init, icon=" .. tostring(btnIcon)
        .. " sfx: charge=" .. tostring(dashSfx.charge ~= nil)
        .. " launch=" .. tostring(dashSfx.launch ~= nil)
        .. " apex=" .. tostring(dashSfx.apex ~= nil))
end

--- 内部音效播放（通过 main.lua 注入的 PlaySfx）
local function playSfx(sound)
    if sound and Dash.onPlaySfx then
        Dash.onPlaySfx(sound)
    end
end

-- ============================================================================
-- 充能管理
-- ============================================================================

--- 重置每局状态（在 StartGame 时调用）
function Dash.ResetPerGame()
    Dash.usedCount = 0
    Dash.isDashing = false
    Dash.cooldownTimer = 0
    Dash.adLoading = false
    dashPhase = "idle"
    dashTimer = 0
    vfxTrail = {}
    vfxSpeedLines = {}
    vfxParticles = {}
    vfxShockwave = 0
    vfxShockAlpha = 0
    vfxScreenShake = 0
    -- 操作提示：有充能时开始倒计时
    local total = DashCharge.adCharges + DashCharge.energyCharges
    hintTimer = total > 0 and HINT_DURATION or 0
    hintDismissed = false
end

--- 是否可以使用冲刺
function Dash.CanUse()
    if Dash.isDashing then return false end
    if Dash.cooldownTimer > 0 then return false end
    if Dash.usedCount >= DASH_MAX_PER_GAME then return false end
    if Dash.adLoading then return false end
    return true
end

--- 是否有充能（委托 DashCharge，含能量+广告）
function Dash.HasCharge()
    return DashCharge.HasCharge()
end

--- 是否有广告充能（仅广告充能，用于复活判断）
function Dash.HasAdCharge()
    return DashCharge.HasAdCharge()
end

-- ============================================================================
-- 广告触发
-- ============================================================================

--- 看广告获得充能（READY 状态预存/无充能时即时触发）
--- 集成每日免广告：当日看满 DAILY_AD_MAX 个广告后自动跳过广告直接给奖励
---@param immediate boolean 广告完成后是否立即触发冲刺
---@param playerY number 当前玩家 Y 坐标（immediate=true 时需要）
function Dash.WatchAd(immediate, playerY)
    if Dash.adLoading then return end

    -- 广告完成后的统一处理
    ---@param realAd boolean|nil 是否真正看了广告（true 时额外奖励功德）
    local function onAdReward(realAd)
        DashCharge.RecordAdWatch()     -- 计入每日广告池
        DashCharge.AddAdCharge(1)      -- 获得 1 次广告充能
        if realAd then
            Leaderboard.AddMerit(1)    -- 看广告奖励功德
        end
        if immediate and Dash.CanUse() then
            -- 立即触发冲刺：消耗刚获得的广告充能
            DashCharge.ConsumeCharge(false)  -- 仅消耗广告充能（复活场景）
            Dash.usedCount = Dash.usedCount + 1
            Dash.StartDash(playerY)
        end
        -- 非 immediate 模式：充能已存储，不触发冲刺
    end

    -- 开发模式：跳过广告直接给充能（GM 强制关闭特权时走真实广告流程）
    if DEV_FREE_DASH and DashCharge.devForceFree ~= false then
        print("[Dash] DEV_FREE_DASH: free charge")
        AdStats.RecordSkip()
        onAdReward()
        return
    end

    -- 每日免广告：当日广告池已满，直接给奖励不播广告
    if DashCharge.IsFreeAdToday() then
        print("[Dash] Daily free ad: skip ad, direct reward")
        AdStats.RecordSkip()
        onAdReward()
        return
    end

    Dash.adLoading = true

    if sdk and sdk.ShowRewardVideoAd then
        -- 先写后播：在 SDK 调用前写入待发奖励
        AdRecovery.WritePending("dash")

        if Dash.onAdStart then Dash.onAdStart() end
        AdStats.RecordRequest("dash")

        sdk:ShowRewardVideoAd(function(result)
            if Dash.onAdEnd then Dash.onAdEnd() end

            -- AdGuard 已介入补发过奖励，跳过重复发放
            if not Dash.adLoading then
                print("[Dash] Ad callback after AdGuard rescue, skip duplicate reward")
                return
            end
            Dash.adLoading = false

            if result.success then
                print("[Dash] Ad reward received")
                AdRecovery.ClearPending()  -- 正常回调到达，清除待发
                AdStats.RecordSuccess("dash")
                onAdReward(true)  -- 真正看了广告，奖励功德
            else
                print("[Dash] Ad failed or cancelled")
                AdRecovery.ClearPending()  -- 用户主动取消，也清除
                AdStats.RecordFail("dash")
            end
        end)
    else
        -- 无广告 SDK（测试模式）：直接给充能
        print("[Dash] No ad SDK, free charge (test mode)")
        AdStats.RecordSkip()
        Dash.adLoading = false
        onAdReward()
    end
end

-- ============================================================================
-- 冲刺核心逻辑
-- ============================================================================

--- 消耗充能并开始冲刺（PLAYING 状态正常使用，能量+广告均可消耗）
---@param playerY number 当前玩家 Y 坐标
function Dash.TriggerDash(playerY)
    if not Dash.CanUse() then return false end

    local chargeType = DashCharge.ConsumeCharge(true)  -- 允许能量充能
    if not chargeType then return false end

    Dash.usedCount = Dash.usedCount + 1
    Dash.StartDash(playerY)
    print("[Dash] TriggerDash: consumed " .. chargeType .. " charge")
    return true
end

--- 消耗广告充能并复活冲刺（FALLING 状态专用，仅广告充能可复活）
---@param playerY number 当前玩家 Y 坐标
---@return boolean success
function Dash.RevivalDash(playerY)
    if not Dash.CanUse() then return false end
    if not DashCharge.HasAdCharge() then return false end

    DashCharge.ConsumeCharge(false)  -- 仅消耗广告充能
    Dash.usedCount = Dash.usedCount + 1
    Dash.StartDash(playerY)
    print("[Dash] RevivalDash: consumed ad charge for revival")
    return true
end

--- 开始冲刺（内部调用）
---@param playerY number
function Dash.StartDash(playerY)
    Dash.isDashing = true
    hintDismissed = true  -- 已学会冲刺，不再提示
    dashStartY = playerY
    dashTargetY = playerY - DASH_HEIGHT
    dashTimer = 0
    dashPhase = "charge"
    dashDuration = DASH_HEIGHT / DASH_SPEED

    -- 蓄力音效
    playSfx(dashSfx.charge)

    -- 初始化视觉特效
    vfxTrail = {}
    vfxTrailTimer = 0
    vfxSealAngle = 0
    vfxShockwave = 0
    vfxShockAlpha = 0
    vfxScreenShake = 1.0
    vfxParticles = {}

    -- 初始化速度线
    vfxSpeedLines = {}
    for i = 1, VFX_SPEED_LINE_COUNT do
        vfxSpeedLines[i] = {
            x = math.random() * 390,  -- GAME_W
            y = math.random() * 600,
            len = 30 + math.random() * 60,
            speed = 300 + math.random() * 400,
            alpha = 0.3 + math.random() * 0.5,
        }
    end

    -- 通知 main.lua 预生成云朵
    if Dash.onDashStart then
        Dash.onDashStart(dashStartY, dashTargetY)
    end

    print("[Dash] Started! from Y=" .. math.floor(playerY)
        .. " to Y=" .. math.floor(dashTargetY)
        .. " used=" .. Dash.usedCount)
end

--- 更新冲刺状态（在 HandleUpdate 中调用）
---@param dt number 帧间隔
---@param playerX number 玩家当前 X
---@param playerY number 玩家当前 Y
---@return number|nil newVY 新的垂直速度（nil 表示不干预）
---@return number|nil newPY 新的 Y 坐标（nil 表示不干预）
function Dash.Update(dt, playerX, playerY)
    -- 冷却计时
    if Dash.cooldownTimer > 0 then
        Dash.cooldownTimer = Dash.cooldownTimer - dt
    end

    -- 能量脉冲计时
    if energyPulseTimer > 0 then
        energyPulseTimer = energyPulseTimer - dt
    end

    -- 双击操作提示倒计时
    if hintTimer > 0 and not hintDismissed then
        hintTimer = hintTimer - dt
    end

    if not Dash.isDashing then return nil, nil end

    dashTimer = dashTimer + dt

    -- ── 阶段 1: 蓄力 (0 ~ PHASE_CHARGE) ──
    if dashPhase == "charge" then
        vfxSealAngle = vfxSealAngle + VFX_SEAL_ROTATE_SPEED * dt * 3  -- 快速旋转蓄力
        vfxScreenShake = math.max(0, vfxScreenShake - dt * 2)

        if dashTimer >= PHASE_CHARGE then
            dashPhase = "dash"
            dashTimer = 0  -- 重置计时用于冲刺阶段
            playSfx(dashSfx.launch)  -- 发射音效
            print("[Dash] Phase: dash")
        end
        return 0, playerY  -- 蓄力期间不动
    end

    -- ── 阶段 2: 冲刺上升 (持续 dashDuration 秒) ──
    if dashPhase == "dash" then
        local newY = playerY - DASH_SPEED * dt
        local progress = (dashStartY - newY) / DASH_HEIGHT

        -- 到达目标
        if newY <= dashTargetY or progress >= 1.0 then
            newY = dashTargetY
            dashPhase = "apex"
            dashTimer = 0
            playSfx(dashSfx.apex)  -- 顶点冲击波音效
            print("[Dash] Phase: apex")
        end

        -- 更新残影
        vfxTrailTimer = vfxTrailTimer + dt
        if vfxTrailTimer >= 0.04 then  -- 每 40ms 采样一次
            vfxTrailTimer = 0
            table.insert(vfxTrail, 1, { x = playerX, y = newY, alpha = 1.0 })
            -- 保持最多 VFX_TRAIL_COUNT 个
            while #vfxTrail > VFX_TRAIL_COUNT do
                table.remove(vfxTrail)
            end
        end
        -- 衰减残影
        for i, t in ipairs(vfxTrail) do
            t.alpha = t.alpha - dt * 3
        end

        -- 更新速度线
        for _, line in ipairs(vfxSpeedLines) do
            line.y = line.y + line.speed * dt
            if line.y > 800 then  -- 超出屏幕重置
                line.y = -line.len
                line.x = math.random() * 390
            end
        end

        -- 佛印旋转
        vfxSealAngle = vfxSealAngle + VFX_SEAL_ROTATE_SPEED * dt

        return -DASH_SPEED, newY
    end

    -- ── 阶段 3: 到达顶点 (0 ~ PHASE_APEX) ──
    if dashPhase == "apex" then
        -- 冲击波扩散
        vfxShockwave = math.min(1.0, vfxShockwave + dt / PHASE_APEX)
        vfxShockAlpha = 1.0 - vfxShockwave

        -- 生成顶点粒子
        if #vfxParticles < 20 and dashTimer < 0.15 then
            for _ = 1, 3 do
                local angle = math.random() * math.pi * 2
                local spd = 50 + math.random() * 150
                table.insert(vfxParticles, {
                    x = playerX + (math.random() - 0.5) * 30,
                    y = playerY,
                    vx = math.cos(angle) * spd,
                    vy = math.sin(angle) * spd + 50,  -- 略微下落
                    life = 0.6 + math.random() * 0.4,
                    size = 2 + math.random() * 3,
                })
            end
        end

        -- 更新粒子
        for i = #vfxParticles, 1, -1 do
            local p = vfxParticles[i]
            p.x = p.x + p.vx * dt
            p.y = p.y + p.vy * dt
            p.life = p.life - dt
            if p.life <= 0 then
                table.remove(vfxParticles, i)
            end
        end

        if dashTimer >= PHASE_APEX then
            -- 冲刺结束
            Dash.isDashing = false
            Dash.cooldownTimer = DASH_COOLDOWN
            dashPhase = "idle"
            vfxTrail = {}
            vfxSpeedLines = {}

            if Dash.onDashEnd then
                Dash.onDashEnd()
            end
            print("[Dash] Ended, cooldown=" .. DASH_COOLDOWN)
            return 0, playerY  -- 速度归零，正常重力接管
        end

        return 0, playerY  -- 顶点滞留
    end

    return nil, nil
end

-- ============================================================================
-- Y 坐标碰撞检测（冲刺经过的云和马）
-- ============================================================================

--- 检查冲刺过程中经过的云朵（由 main.lua 调用）
---@param clouds table 云朵数组
---@param prevY number 上一帧 Y
---@param curY number 当前帧 Y
---@return table hitClouds 本帧经过的云朵列表
function Dash.CheckDashCloudHits(clouds, prevY, curY)
    if not Dash.isDashing or dashPhase ~= "dash" then return {} end

    local hits = {}
    -- 上升：curY < prevY，检查 prevY 到 curY 之间的云
    local topY = math.min(prevY, curY)
    local botY = math.max(prevY, curY)

    for _, c in ipairs(clouds) do
        if not c.hit and not c.sinking then
            local cy = c.y + (c.oscOffY or 0) + (c.joltOffY or 0)
            if cy >= topY and cy <= botY then
                table.insert(hits, c)
            end
        end
    end
    return hits
end

--- 检查冲刺过程中经过的马（由 main.lua 调用）
---@param horses table 马数组
---@param prevY number 上一帧 Y
---@param curY number 当前帧 Y
---@return table hitHorses 本帧经过的马列表
function Dash.CheckDashHorseHits(horses, prevY, curY)
    if not Dash.isDashing or dashPhase ~= "dash" then return {} end

    local hits = {}
    local topY = math.min(prevY, curY)
    local botY = math.max(prevY, curY)

    for _, h in ipairs(horses) do
        if not h.startled and not h.gone then
            local hy = h.y + (h.oscOffY or 0) + (h.joltOffY or 0)
            if hy >= topY and hy <= botY then
                table.insert(hits, h)
            end
        end
    end
    return hits
end

-- ============================================================================
-- 渲染：技能按钮
-- ============================================================================

--- 获取按钮位置（供点击检测用）
---@param screenW number
---@param screenH number
---@return number x, number y, number size 按钮中心 x, y 和尺寸
function Dash.GetButtonRect(screenW, screenH)
    local bx = screenW - BTN_MARGIN_R - BTN_SIZE / 2
    local by = screenH - BTN_MARGIN_B - BTN_SIZE / 2
    return bx, by, BTN_SIZE
end

--- 绘制技能按钮
---@param vg userdata NanoVG context
---@param screenW number
---@param screenH number
---@param gameState number 当前游戏状态
function Dash.DrawButton(vg, screenW, screenH, gameState)
    -- LOADING 状态不显示
    if gameState == 0 then return end  -- STATE_LOADING

    local bx, by, bs = Dash.GetButtonRect(screenW, screenH)
    local r = bs / 2

    -- ── 状态判断 ──
    local canUse = Dash.CanUse()
    local hasCharge = Dash.HasCharge()
    local totalCharges = DashCharge.GetTotalCharges()
    local isPlaying = (gameState == 2)  -- STATE_PLAYING
    local energyProg = DashCharge.GetEnergyProgress()  -- 0~1
    local exhausted = Dash.usedCount >= DASH_MAX_PER_GAME  -- 本局次数用完

    -- 脉动效果（有充能且可用时，次数未用完）
    local pulse = 1.0
    if hasCharge and canUse and not Dash.isDashing and not exhausted then
        pulse = 1.0 + 0.06 * math.sin(os.clock() * 3)
    end

    nvgSave(vg)

    -- ══════════════════════════════════════════
    -- 能量充能环（PLAYING 状态且次数未用完时显示）
    -- ══════════════════════════════════════════
    if isPlaying and not exhausted then
        local arcR = r + 5          -- 环半径（按钮外圈）
        local arcW = 4.0            -- 环宽度

        -- 底环（暗色轨道）
        nvgBeginPath(vg)
        nvgArc(vg, bx, by, arcR, 0, math.pi * 2, NVG_CW)
        nvgStrokeWidth(vg, arcW)
        nvgStrokeColor(vg, nvgRGBA(60, 50, 40, 100))
        nvgStroke(vg)

        -- 脉冲额外光晕（踩云获能量时短暂闪亮）
        local pulseT = energyPulseTimer > 0 and (energyPulseTimer / ENERGY_PULSE_DURATION) or 0
        if pulseT > 0 then
            nvgBeginPath(vg)
            nvgCircle(vg, bx, by, arcR + 2 + 6 * pulseT)
            nvgStrokeWidth(vg, 3 * pulseT)
            local pa = math.floor(120 * pulseT)
            nvgStrokeColor(vg, nvgRGBA(140, 255, 200, pa))
            nvgStroke(vg)
        end

        -- 进度环（从顶部顺时针）
        if energyProg > 0.005 then
            local startA = -math.pi / 2           -- 12点方向
            local endA = startA + energyProg * math.pi * 2

            -- 发光底层
            nvgBeginPath(vg)
            nvgArc(vg, bx, by, arcR, startA, endA, NVG_CW)
            local glowExtra = pulseT > 0 and (4 * pulseT) or 0
            nvgStrokeWidth(vg, arcW + 4 + glowExtra)
            local glowA = math.floor(40 + 80 * pulseT)
            nvgStrokeColor(vg, nvgRGBA(100, 255, 140, glowA))
            nvgStroke(vg)

            -- 主进度弧
            nvgBeginPath(vg)
            nvgArc(vg, bx, by, arcR, startA, endA, NVG_CW)
            nvgStrokeWidth(vg, arcW)
            -- 颜色随进度变化：绿→金（脉冲时更亮）
            local brightBoost = pulseT > 0 and (60 * pulseT) or 0
            local gr = math.floor(math.min(255, 80 + 175 * energyProg + brightBoost))
            local gg = math.floor(math.min(255, 220 - 40 * energyProg + brightBoost * 0.5))
            local gb = math.floor(math.min(255, 80 - 30 * energyProg + brightBoost * 0.3))
            nvgStrokeColor(vg, nvgRGBA(gr, gg, gb, 230))
            nvgStroke(vg)

            -- 头部亮点
            local headR = 3 + (pulseT > 0 and (2 * pulseT) or 0)
            local headX = bx + arcR * math.cos(endA)
            local headY = by + arcR * math.sin(endA)
            nvgBeginPath(vg)
            nvgCircle(vg, headX, headY, headR)
            nvgFillColor(vg, nvgRGBA(255, 255, 220, 220))
            nvgFill(vg)
        end

        -- 能量百分比文字（按钮正上方，避免与底部 N/5 重叠）
        if not hasCharge and not Dash.isDashing then
            useFont(vg, "title")
            nvgFontSize(vg, 11)
            nvgTextAlign(vg, NVG_ALIGN_CENTER + NVG_ALIGN_BOTTOM)
            nvgFillColor(vg, nvgRGBA(140, 255, 180, 200))
            local pct = math.floor(energyProg * 100)
            nvgText(vg, bx, by - r - 8, pct .. "%", nil)
        end
    end

    -- ══════════════════════════════════════════
    -- 底圆
    -- ══════════════════════════════════════════
    nvgBeginPath(vg)
    nvgCircle(vg, bx, by, r * pulse)
    if exhausted then
        -- 本局次数用完：深灰禁用态
        nvgFillColor(vg, nvgRGBA(40, 38, 36, 160))
    elseif hasCharge and canUse then
        -- 有充能可用：金色渐变
        local grad = nvgRadialGradient(vg, bx, by - 4, r * 0.2, r * pulse,
            nvgRGBA(255, 220, 80, 240), nvgRGBA(180, 130, 30, 220))
        nvgFillPaint(vg, grad)
    elseif isPlaying and not hasCharge then
        -- 局内无充能：暗底（能量环是主角）
        nvgFillColor(vg, nvgRGBA(50, 45, 40, 160))
    elseif not hasCharge and canUse then
        -- 局外无充能：深金色（可看广告）
        local grad = nvgRadialGradient(vg, bx, by - 4, r * 0.2, r,
            nvgRGBA(180, 150, 60, 160), nvgRGBA(120, 90, 30, 140))
        nvgFillPaint(vg, grad)
    else
        -- 冷却中/冲刺中
        nvgFillColor(vg, nvgRGBA(80, 70, 60, 180))
    end
    nvgFill(vg)

    -- 描边
    nvgBeginPath(vg)
    nvgCircle(vg, bx, by, r * pulse)
    nvgStrokeWidth(vg, 2.0)
    if exhausted then
        nvgStrokeColor(vg, nvgRGBA(60, 55, 50, 100))
    elseif hasCharge then
        nvgStrokeColor(vg, nvgRGBA(120, 80, 20, 220))
    else
        nvgStrokeColor(vg, nvgRGBA(80, 70, 60, 120))
    end
    nvgStroke(vg)

    -- 冷却中覆盖层
    if not exhausted and (Dash.isDashing or Dash.cooldownTimer > 0) then
        nvgBeginPath(vg)
        nvgCircle(vg, bx, by, r)
        nvgFillColor(vg, nvgRGBA(0, 0, 0, 120))
        nvgFill(vg)
    end

    -- ══════════════════════════════════════════
    -- 图标（始终显示冲刺图标，有无充能控制亮度）
    -- ══════════════════════════════════════════
    if btnIcon then
        local iconAlpha = 1.0
        if exhausted then iconAlpha = 0.15
        elseif not hasCharge then iconAlpha = 0.3
        elseif not canUse then iconAlpha = 0.25 end
        local iconS = bs * 0.6
        local paint = nvgImagePattern(vg, bx - iconS / 2, by - iconS / 2,
            iconS, iconS, 0, btnIcon, iconAlpha)
        nvgBeginPath(vg)
        nvgRect(vg, bx - iconS / 2, by - iconS / 2, iconS, iconS)
        nvgFillPaint(vg, paint)
        nvgFill(vg)
    else
        useFont(vg, "title")
        nvgFontSize(vg, 20)
        nvgTextAlign(vg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
        local a = exhausted and 40 or (hasCharge and 255 or 80)
        nvgFillColor(vg, nvgRGBA(255, 255, 255, a))
        nvgText(vg, bx, by - 2, "冲", nil)
    end

    -- ══════════════════════════════════════════
    -- 局外（READY）无充能：广告提示（次数用完时不显示）
    -- ══════════════════════════════════════════
    if DashCharge.ADS_ENABLED and not exhausted and not isPlaying and not Dash.isDashing then
        -- 始终显示「小电视 +1次」提示（READY 状态，不论有无充能）
        local hintY = by + r + 8
        useFont(vg, "title")
        nvgFontSize(vg, 13)
        nvgTextAlign(vg, NVG_ALIGN_CENTER + NVG_ALIGN_TOP)

        -- 小电视 + "+1次" 一行排列
        local label = "+1次"
        local tw = nvgTextBounds(vg, 0, 0, label, nil)
        local tvW = 14    -- 电视宽
        local tvH = 10    -- 电视高
        local gap = 3
        local totalW = tvW + gap + tw
        local startX = bx - totalW / 2
        local tvCy = hintY + 8   -- 垂直中心

        -- ── 小电视图标（NanoVG 手绘）──
        local tvX = startX
        local tvY = tvCy - tvH / 2
        -- 电视屏幕（圆角矩形）
        nvgBeginPath(vg)
        nvgRoundedRect(vg, tvX, tvY, tvW, tvH, 2)
        nvgFillColor(vg, nvgRGBA(255, 220, 100, 180))
        nvgFill(vg)
        -- 屏幕内部深色区域
        nvgBeginPath(vg)
        nvgRoundedRect(vg, tvX + 1.5, tvY + 1.5, tvW - 3, tvH - 3, 1)
        nvgFillColor(vg, nvgRGBA(60, 30, 10, 200))
        nvgFill(vg)
        -- 屏幕中小三角（播放键）
        local triS = 3
        local triCx = tvX + tvW / 2
        local triCy2 = tvCy
        nvgBeginPath(vg)
        nvgMoveTo(vg, triCx - triS * 0.5, triCy2 - triS)
        nvgLineTo(vg, triCx + triS, triCy2)
        nvgLineTo(vg, triCx - triS * 0.5, triCy2 + triS)
        nvgClosePath(vg)
        nvgFillColor(vg, nvgRGBA(255, 220, 100, 240))
        nvgFill(vg)
        -- 底座小支架
        nvgBeginPath(vg)
        nvgMoveTo(vg, tvX + tvW * 0.3, tvY + tvH)
        nvgLineTo(vg, tvX + tvW * 0.2, tvY + tvH + 3)
        nvgStrokeWidth(vg, 1.2)
        nvgStrokeColor(vg, nvgRGBA(255, 220, 100, 160))
        nvgStroke(vg)
        nvgBeginPath(vg)
        nvgMoveTo(vg, tvX + tvW * 0.7, tvY + tvH)
        nvgLineTo(vg, tvX + tvW * 0.8, tvY + tvH + 3)
        nvgStroke(vg)

        -- "+1次" 文字
        nvgTextAlign(vg, NVG_ALIGN_LEFT + NVG_ALIGN_MIDDLE)
        nvgFillColor(vg, nvgRGBA(255, 220, 100, 220))
        nvgText(vg, tvX + tvW + gap, tvCy, label, nil)
    end

    -- ══════════════════════════════════════════
    -- 充能数 badge（右下角小圆，次数用完时不显示）
    -- ══════════════════════════════════════════
    if not exhausted and totalCharges > 0 then
        local cR = 10
        local cx = bx + r * 0.65
        local cy = by + r * 0.65
        nvgBeginPath(vg)
        nvgCircle(vg, cx, cy, cR)
        if DashCharge.adCharges > 0 then
            nvgFillColor(vg, nvgRGBA(220, 50, 50, 240))
        else
            nvgFillColor(vg, nvgRGBA(50, 180, 80, 240))
        end
        nvgFill(vg)
        nvgBeginPath(vg)
        nvgCircle(vg, cx, cy, cR)
        nvgStrokeWidth(vg, 1.5)
        nvgStrokeColor(vg, nvgRGBA(255, 255, 255, 220))
        nvgStroke(vg)
        useFont(vg, "title")
        nvgFontSize(vg, 13)
        nvgTextAlign(vg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
        nvgFillColor(vg, nvgRGBA(255, 255, 255, 255))
        nvgText(vg, cx, cy, tostring(totalCharges), nil)
    end

    -- ══════════════════════════════════════════
    -- 底部状态文字
    -- ══════════════════════════════════════════
    if isPlaying then
        useFont(vg, "title")
        nvgTextAlign(vg, NVG_ALIGN_CENTER + NVG_ALIGN_TOP)

        if exhausted then
            -- 次数用完：红色醒目提示
            nvgFontSize(vg, 13)
            -- 阴影
            nvgFillColor(vg, nvgRGBA(0, 0, 0, 160))
            nvgText(vg, bx + 1, by + r + 9, "本局已用完", nil)
            -- 正文
            nvgFillColor(vg, nvgRGBA(200, 80, 60, 220))
            nvgText(vg, bx, by + r + 8, "本局已用完", nil)
        else
            -- 始终显示剩余次数 N/5
            local remaining = DASH_MAX_PER_GAME - Dash.usedCount
            local label = remaining .. "/" .. DASH_MAX_PER_GAME
            nvgFontSize(vg, 12)
            if remaining <= 1 then
                -- 最后1次：红色警告
                nvgFillColor(vg, nvgRGBA(255, 100, 70, 220))
            elseif remaining <= 2 then
                -- 剩2次：橙色提醒
                nvgFillColor(vg, nvgRGBA(255, 180, 60, 200))
            else
                -- 充裕：白色
                nvgFillColor(vg, nvgRGBA(255, 255, 255, 160))
            end
            nvgText(vg, bx, by + r + 10, label, nil)

            -- 双击操作提示（有充能 + 未 dismiss + 计时器有效）
            if hasCharge and not hintDismissed and hintTimer > 0 then
                local hAlpha = 1.0
                if hintTimer < HINT_FADE then
                    hAlpha = hintTimer / HINT_FADE  -- 最后1秒淡出
                end
                -- 呼吸闪烁效果
                local breath = 0.7 + 0.3 * math.sin(os.clock() * 4)
                local a = math.floor(240 * hAlpha * breath)
                useFont(vg, "body")
                nvgFontSize(vg, 12)
                nvgTextAlign(vg, NVG_ALIGN_CENTER + NVG_ALIGN_TOP)
                local hintText = G.isTouchDevice and "双击屏幕冲刺" or "空格键冲刺"
                nvgFillColor(vg, nvgRGBA(0, 0, 0, math.floor(a * 0.6)))
                nvgText(vg, bx + 1, by + r + 27, hintText, nil)
                nvgFillColor(vg, nvgRGBA(255, 220, 100, a))
                nvgText(vg, bx, by + r + 26, hintText, nil)
            end
        end
    end

    nvgRestore(vg)
end

-- ============================================================================
-- 渲染：FALLING 时的冲刺面板按钮
-- ============================================================================

--- 绘制死亡面板上的冲刺复活按钮
---@param vg userdata
---@param screenW number
---@param screenH number
---@param fallingTimer number FALLING 已持续时间
---@return number bx, number by, number bw, number bh 按钮区域
function Dash.DrawFallingButton(vg, screenW, screenH, fallingTimer)
    if Dash.usedCount >= DASH_MAX_PER_GAME then return 0, 0, 0, 0 end

    -- 广告关闭且无充能时不显示复活按钮
    if not DashCharge.ADS_ENABLED and not Dash.HasCharge() then return 0, 0, 0, 0 end

    -- 延迟出现（等分数面板显示后再出现）
    local showT = math.max(0, math.min(1.0, (fallingTimer - 0.8) / 0.3))
    if showT <= 0 then return 0, 0, 0, 0 end

    local cx = screenW / 2
    local btnW = 200
    local btnH = 44
    local btnX = cx - btnW / 2
    local btnY = screenH * 0.55

    nvgSave(vg)
    nvgGlobalAlpha(vg, showT)

    -- 按钮背景（金色渐变）
    local grad = nvgLinearGradient(vg, btnX, btnY, btnX, btnY + btnH,
        nvgRGBA(220, 180, 50, 240), nvgRGBA(180, 130, 20, 240))
    nvgBeginPath(vg)
    nvgRoundedRect(vg, btnX, btnY, btnW, btnH, 10)
    nvgFillPaint(vg, grad)
    nvgFill(vg)

    -- 描边
    nvgBeginPath(vg)
    nvgRoundedRect(vg, btnX, btnY, btnW, btnH, 10)
    nvgStrokeWidth(vg, 1.5)
    nvgStrokeColor(vg, nvgRGBA(255, 240, 180, 200))
    nvgStroke(vg)

    -- 文字
    useFont(vg, "title")
    nvgFontSize(vg, 18)
    nvgTextAlign(vg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    local text
    if DashCharge.HasAdCharge() then
        -- 有广告充能可直接复活
        text = "金刚冲刺 x" .. DashCharge.adCharges
    elseif Dash.HasCharge() then
        -- 有免费充能（广告关闭时走此分支）
        text = "金刚冲刺"
    else
        -- 无充能：需要看广告获得
        text = "看广告 金刚冲刺"
    end
    -- 阴影
    nvgFillColor(vg, nvgRGBA(80, 50, 0, 180))
    nvgText(vg, cx + 1, btnY + btnH / 2 + 1, text, nil)
    -- 正文
    nvgFillColor(vg, nvgRGBA(255, 255, 255, 255))
    nvgText(vg, cx, btnY + btnH / 2, text, nil)

    -- 脉动光效
    local pulse = math.sin(os.clock() * 4) * 0.3 + 0.7
    nvgBeginPath(vg)
    nvgRoundedRect(vg, btnX - 2, btnY - 2, btnW + 4, btnH + 4, 12)
    nvgStrokeWidth(vg, 2)
    nvgStrokeColor(vg, nvgRGBA(255, 220, 100, math.floor(60 * pulse)))
    nvgStroke(vg)

    nvgRestore(vg)

    return btnX, btnY, btnW, btnH
end

-- ============================================================================
-- 渲染：冲刺特效
-- ============================================================================

--- 绘制冲刺中的视觉特效
---@param vg userdata
---@param playerX number 玩家屏幕 X
---@param playerY number 玩家屏幕 Y
---@param screenW number
---@param screenH number
function Dash.DrawVFX(vg, playerX, playerY, screenW, screenH)
    if not Dash.isDashing and vfxShockAlpha <= 0 and #vfxParticles == 0 then return end

    local clock = os.clock()
    nvgSave(vg)

    -- ── 速度线（最底层，先画） ──
    if dashPhase == "dash" then
        for _, line in ipairs(vfxSpeedLines) do
            local a = math.floor(line.alpha * 140)
            -- 粗细渐变的速度线（头细尾粗）
            local headW = 0.8
            local tailW = 2.5 + line.alpha * 1.5
            -- 发光底层（宽一点、透明一些）
            nvgBeginPath(vg)
            nvgMoveTo(vg, line.x, line.y)
            nvgLineTo(vg, line.x, line.y + line.len)
            nvgStrokeWidth(vg, tailW + 3)
            nvgStrokeColor(vg, nvgRGBA(255, 200, 80, math.floor(a * 0.25)))
            nvgStroke(vg)
            -- 实体线
            nvgBeginPath(vg)
            nvgMoveTo(vg, line.x, line.y)
            nvgLineTo(vg, line.x, line.y + line.len * 0.7)
            nvgStrokeWidth(vg, headW)
            nvgStrokeColor(vg, nvgRGBA(255, 250, 220, math.floor(a * 0.6)))
            nvgStroke(vg)
            nvgBeginPath(vg)
            nvgMoveTo(vg, line.x, line.y + line.len * 0.3)
            nvgLineTo(vg, line.x, line.y + line.len)
            nvgStrokeWidth(vg, tailW)
            nvgStrokeColor(vg, nvgRGBA(COLOR_GOLD.r, COLOR_GOLD.g, COLOR_GOLD.b, a))
            nvgStroke(vg)
        end
    end

    -- ── 残影（金色拖尾椭圆 + 发光） ──
    if dashPhase == "dash" then
        for i, t in ipairs(vfxTrail) do
            if t.alpha > 0.05 then
                local a = math.floor(t.alpha * 150)
                local aGlow = math.floor(t.alpha * 60)
                local trailR = 12 + 8 * (1 - t.alpha)  -- 越旧越大越散
                local trailH = trailR * 1.6             -- 纵向拉伸
                -- 外发光
                local glowPaint = nvgRadialGradient(vg, t.x, t.y, trailR * 0.3, trailR * 2.2,
                    nvgRGBA(255, 200, 60, aGlow), nvgRGBA(255, 180, 30, 0))
                nvgBeginPath(vg)
                nvgEllipse(vg, t.x, t.y, trailR * 2.2, trailH * 1.5)
                nvgFillPaint(vg, glowPaint)
                nvgFill(vg)
                -- 核心椭圆
                local corePaint = nvgRadialGradient(vg, t.x, t.y, 0, trailR,
                    nvgRGBA(255, 240, 180, a), nvgRGBA(COLOR_GOLD.r, COLOR_GOLD.g, COLOR_GOLD.b, math.floor(a * 0.3)))
                nvgBeginPath(vg)
                nvgEllipse(vg, t.x, t.y, trailR, trailH)
                nvgFillPaint(vg, corePaint)
                nvgFill(vg)
            end
        end
    end

    -- ── 佛印法阵（脚下，双层旋转 + 八卦纹） ──
    if dashPhase == "charge" or dashPhase == "dash" then
        local sealR = 50
        local sealAlpha = 1.0
        if dashPhase == "charge" then
            sealAlpha = math.min(1.0, dashTimer / PHASE_CHARGE)
            sealR = 30 + 20 * sealAlpha
        end
        local sa = math.floor(220 * sealAlpha)
        local sa2 = math.floor(160 * sealAlpha)

        nvgSave(vg)
        nvgTranslate(vg, playerX, playerY + 30)

        -- 外圈底光（不旋转）
        local sealGlow = nvgRadialGradient(vg, 0, 0, sealR * 0.4, sealR * 1.3,
            nvgRGBA(255, 200, 60, math.floor(50 * sealAlpha)),
            nvgRGBA(255, 180, 30, 0))
        nvgBeginPath(vg)
        nvgCircle(vg, 0, 0, sealR * 1.3)
        nvgFillPaint(vg, sealGlow)
        nvgFill(vg)

        -- 外层旋转（正向）
        nvgSave(vg)
        nvgRotate(vg, vfxSealAngle)

        -- 外圈 — 粗描边
        nvgBeginPath(vg)
        nvgCircle(vg, 0, 0, sealR)
        nvgStrokeWidth(vg, 2.5)
        nvgStrokeColor(vg, nvgRGBA(COLOR_SEAL.r, COLOR_SEAL.g, COLOR_SEAL.b, sa))
        nvgStroke(vg)

        -- 八方射线（八卦纹）
        for i = 0, 7 do
            local a = i * math.pi / 4
            local innerR = (i % 2 == 0) and 0.35 or 0.45
            nvgBeginPath(vg)
            nvgMoveTo(vg, math.cos(a) * sealR * innerR, math.sin(a) * sealR * innerR)
            nvgLineTo(vg, math.cos(a) * sealR * 0.92, math.sin(a) * sealR * 0.92)
            nvgStrokeWidth(vg, (i % 2 == 0) and 2.0 or 1.2)
            nvgStrokeColor(vg, nvgRGBA(COLOR_GOLD.r, COLOR_GOLD.g, COLOR_GOLD.b, sa2))
            nvgStroke(vg)
        end

        -- 八角星尖端小菱形
        for i = 0, 7 do
            local a = i * math.pi / 4
            local tipX = math.cos(a) * sealR * 0.95
            local tipY = math.sin(a) * sealR * 0.95
            local ds = 3
            nvgBeginPath(vg)
            nvgMoveTo(vg, tipX + math.cos(a) * ds, tipY + math.sin(a) * ds)
            nvgLineTo(vg, tipX + math.cos(a + math.pi/2) * ds * 0.5, tipY + math.sin(a + math.pi/2) * ds * 0.5)
            nvgLineTo(vg, tipX - math.cos(a) * ds * 0.3, tipY - math.sin(a) * ds * 0.3)
            nvgLineTo(vg, tipX + math.cos(a - math.pi/2) * ds * 0.5, tipY + math.sin(a - math.pi/2) * ds * 0.5)
            nvgClosePath(vg)
            nvgFillColor(vg, nvgRGBA(255, 220, 80, sa2))
            nvgFill(vg)
        end

        nvgRestore(vg)  -- 外层旋转

        -- 内层旋转（反向，双层视差）
        nvgSave(vg)
        nvgRotate(vg, -vfxSealAngle * 0.7)

        -- 内圈
        nvgBeginPath(vg)
        nvgCircle(vg, 0, 0, sealR * 0.55)
        nvgStrokeWidth(vg, 1.8)
        nvgStrokeColor(vg, nvgRGBA(COLOR_GOLD.r, COLOR_GOLD.g, COLOR_GOLD.b, sa2))
        nvgStroke(vg)

        -- 内层六芒纹
        for i = 0, 5 do
            local a = i * math.pi / 3
            local nextA = (i + 2) * math.pi / 3
            nvgBeginPath(vg)
            nvgMoveTo(vg, math.cos(a) * sealR * 0.5, math.sin(a) * sealR * 0.5)
            nvgLineTo(vg, math.cos(nextA) * sealR * 0.5, math.sin(nextA) * sealR * 0.5)
            nvgStrokeWidth(vg, 1.0)
            nvgStrokeColor(vg, nvgRGBA(255, 210, 100, math.floor(sa2 * 0.7)))
            nvgStroke(vg)
        end

        nvgRestore(vg)  -- 内层旋转

        -- 中心光球（脉动）
        local glowR = 10 + 5 * math.sin(clock * 8)
        local coreGlow = nvgRadialGradient(vg, 0, 0, 0, glowR,
            nvgRGBA(255, 250, 200, math.floor(240 * sealAlpha)),
            nvgRGBA(255, 200, 50, 0))
        nvgBeginPath(vg)
        nvgCircle(vg, 0, 0, glowR)
        nvgFillPaint(vg, coreGlow)
        nvgFill(vg)
        -- 内核亮点
        nvgBeginPath(vg)
        nvgCircle(vg, 0, 0, 3)
        nvgFillColor(vg, nvgRGBA(255, 255, 240, math.floor(255 * sealAlpha)))
        nvgFill(vg)

        nvgRestore(vg)  -- translate
    end

    -- ── 金刚罩光环（多层 + 八角形） ──
    if dashPhase == "dash" then
        local pulse = 1.0 + 0.08 * math.sin(clock * VFX_SHIELD_PULSE_SPEED)
        local pulse2 = 1.0 + 0.05 * math.sin(clock * VFX_SHIELD_PULSE_SPEED * 1.3 + 1.0)
        local shieldR = 42 * pulse

        -- 最外层光晕（大范围柔和）
        local outerGlow = nvgRadialGradient(vg, playerX, playerY, shieldR * 0.6, shieldR * 1.6,
            nvgRGBA(255, 200, 50, 30), nvgRGBA(255, 180, 30, 0))
        nvgBeginPath(vg)
        nvgCircle(vg, playerX, playerY, shieldR * 1.6)
        nvgFillPaint(vg, outerGlow)
        nvgFill(vg)

        -- 中层渐变光环
        local midGlow = nvgRadialGradient(vg, playerX, playerY, shieldR * 0.4, shieldR,
            nvgRGBA(COLOR_GOLD.r, COLOR_GOLD.g, COLOR_GOLD.b, 70),
            nvgRGBA(COLOR_GOLD.r, COLOR_GOLD.g, COLOR_GOLD.b, 0))
        nvgBeginPath(vg)
        nvgCircle(vg, playerX, playerY, shieldR)
        nvgFillPaint(vg, midGlow)
        nvgFill(vg)

        -- 八角形描边（旋转）
        nvgSave(vg)
        nvgTranslate(vg, playerX, playerY)
        nvgRotate(vg, clock * 0.8)
        local octR = shieldR * 0.85 * pulse2
        nvgBeginPath(vg)
        for i = 0, 7 do
            local a = i * math.pi / 4
            local ox = math.cos(a) * octR
            local oy = math.sin(a) * octR
            if i == 0 then nvgMoveTo(vg, ox, oy) else nvgLineTo(vg, ox, oy) end
        end
        nvgClosePath(vg)
        nvgStrokeWidth(vg, 1.8)
        nvgStrokeColor(vg, nvgRGBA(255, 230, 130, 100))
        nvgStroke(vg)
        nvgRestore(vg)

        -- 内层圆描边
        nvgBeginPath(vg)
        nvgCircle(vg, playerX, playerY, shieldR * 0.65)
        nvgStrokeWidth(vg, 1.2)
        nvgStrokeColor(vg, nvgRGBA(COLOR_WHITE_HOT.r, COLOR_WHITE_HOT.g, COLOR_WHITE_HOT.b, 50))
        nvgStroke(vg)
    end

    -- ── 顶点冲击波（双层 + 渐变） ──
    if vfxShockAlpha > 0.01 then
        local maxR = 140
        local shockR = maxR * vfxShockwave
        local sw = math.max(0.5, 3.5 * (1 - vfxShockwave))
        local a1 = math.floor(220 * vfxShockAlpha)
        local a2 = math.floor(130 * vfxShockAlpha)

        -- 外层冲击波（大、淡）
        nvgBeginPath(vg)
        nvgCircle(vg, playerX, playerY, shockR * 1.15)
        nvgStrokeWidth(vg, sw * 0.6)
        nvgStrokeColor(vg, nvgRGBA(255, 220, 100, math.floor(a2 * 0.5)))
        nvgStroke(vg)

        -- 主冲击波
        nvgBeginPath(vg)
        nvgCircle(vg, playerX, playerY, shockR)
        nvgStrokeWidth(vg, sw)
        nvgStrokeColor(vg, nvgRGBA(COLOR_GOLD.r, COLOR_GOLD.g, COLOR_GOLD.b, a1))
        nvgStroke(vg)

        -- 内层光晕填充
        local shockGlow = nvgRadialGradient(vg, playerX, playerY, 0, shockR * 0.8,
            nvgRGBA(255, 240, 180, math.floor(a2 * 0.3)),
            nvgRGBA(255, 200, 50, 0))
        nvgBeginPath(vg)
        nvgCircle(vg, playerX, playerY, shockR * 0.8)
        nvgFillPaint(vg, shockGlow)
        nvgFill(vg)
    end

    -- ── 顶点粒子（菱形 + 圆形混合） ──
    for idx, p in ipairs(vfxParticles) do
        local lifeRatio = math.max(0, p.life / 0.8)
        local a = math.floor(255 * lifeRatio)
        local s = p.size * (0.5 + 0.5 * lifeRatio)  -- 缩小消逝

        if idx % 3 == 0 then
            -- 菱形粒子
            nvgSave(vg)
            nvgTranslate(vg, p.x, p.y)
            nvgRotate(vg, clock * 3 + idx)
            nvgBeginPath(vg)
            nvgMoveTo(vg, 0, -s * 1.4)
            nvgLineTo(vg, s, 0)
            nvgLineTo(vg, 0, s * 1.4)
            nvgLineTo(vg, -s, 0)
            nvgClosePath(vg)
            nvgFillColor(vg, nvgRGBA(255, 230, 100, a))
            nvgFill(vg)
            nvgRestore(vg)
        elseif idx % 3 == 1 then
            -- 星形（四角星）
            nvgSave(vg)
            nvgTranslate(vg, p.x, p.y)
            nvgRotate(vg, -clock * 2 + idx * 0.5)
            local sr = s * 1.2
            local si = s * 0.4
            nvgBeginPath(vg)
            for j = 0, 7 do
                local angle = j * math.pi / 4
                local r = (j % 2 == 0) and sr or si
                local sx = math.cos(angle) * r
                local sy = math.sin(angle) * r
                if j == 0 then nvgMoveTo(vg, sx, sy) else nvgLineTo(vg, sx, sy) end
            end
            nvgClosePath(vg)
            nvgFillColor(vg, nvgRGBA(255, 250, 200, a))
            nvgFill(vg)
            nvgRestore(vg)
        else
            -- 圆形 + 发光
            local pGlow = nvgRadialGradient(vg, p.x, p.y, 0, s * 2,
                nvgRGBA(255, 220, 80, a), nvgRGBA(255, 200, 50, 0))
            nvgBeginPath(vg)
            nvgCircle(vg, p.x, p.y, s * 2)
            nvgFillPaint(vg, pGlow)
            nvgFill(vg)
            nvgBeginPath(vg)
            nvgCircle(vg, p.x, p.y, s)
            nvgFillColor(vg, nvgRGBA(255, 240, 180, a))
            nvgFill(vg)
        end
    end

    nvgRestore(vg)
end

--- 获取屏幕震动偏移（供 main.lua 的 HandleRender 使用）
function Dash.GetScreenShake()
    if vfxScreenShake <= 0.01 then return 0, 0 end
    local sx = (math.random() - 0.5) * 6 * vfxScreenShake
    local sy = (math.random() - 0.5) * 4 * vfxScreenShake
    return sx, sy
end

-- ============================================================================
-- 点击检测
-- ============================================================================

--- 检查点击是否命中技能按钮
---@param mx number 点击 X（游戏坐标）
---@param my number 点击 Y（游戏坐标）
---@param screenW number
---@param screenH number
---@return boolean
function Dash.HitTestButton(mx, my, screenW, screenH)
    if Dash.usedCount >= DASH_MAX_PER_GAME then return false end
    local bx, by, bs = Dash.GetButtonRect(screenW, screenH)
    local dx = mx - bx
    local dy = my - by
    return (dx * dx + dy * dy) <= (bs / 2 + 10) * (bs / 2 + 10)  -- 扩大点击区
end

--- 双击检测：返回 true 表示这是一次有效双击
---@return boolean
function Dash.CheckDoubleTap()
    local now = os.clock()
    local dt = now - lastTapTime
    lastTapTime = now
    if dt < DOUBLE_TAP_INTERVAL then
        lastTapTime = 0  -- 消费掉，防止三连击继续触发
        return true
    end
    return false
end

--- 重置双击状态（切换游戏状态时调用）
function Dash.ResetDoubleTap()
    lastTapTime = 0
end

--- 触发能量脉冲（踩云获得能量时调用，充能环短暂闪亮）
function Dash.PulseEnergy()
    energyPulseTimer = ENERGY_PULSE_DURATION
end

--- 检查点击是否命中 FALLING 面板冲刺按钮
---@param mx number
---@param my number
---@param fbx number 按钮 X
---@param fby number 按钮 Y
---@param fbw number 按钮宽
---@param fbh number 按钮高
---@return boolean
function Dash.HitTestFallingButton(mx, my, fbx, fby, fbw, fbh)
    return mx >= fbx and mx <= fbx + fbw and my >= fby and my <= fby + fbh
end

--- 检查点击是否命中提示区域（按钮 + 下方 +1次 文字）
---@param mx number
---@param my number
---@param screenW number
---@param screenH number
---@return boolean
function Dash.HitTestHint(mx, my, screenW, screenH)
    local bx, by, bs = Dash.GetButtonRect(screenW, screenH)
    local r = bs / 2
    -- 按钮中心下方到提示文字底部的矩形区域
    local hintTop = by + r
    local hintBottom = hintTop + 24
    local hintLeft = bx - 40
    local hintRight = bx + 40
    return mx >= hintLeft and mx <= hintRight and my >= hintTop and my <= hintBottom
end

-- ============================================================================
-- 广告确认弹窗
-- ============================================================================

--- 显示广告确认弹窗
function Dash.ShowAdPopup()
    Dash.showAdPopup = true
    popupAlpha = 0
end

--- 隐藏广告确认弹窗
function Dash.HideAdPopup()
    Dash.showAdPopup = false
    popupAlpha = 0
    popupCloseTime = os.clock()  -- 记录关闭时刻
end

--- 弹窗是否刚关闭（同帧防穿透，100ms 内视为同帧）
function Dash.IsPopupJustClosed()
    return popupCloseTime > 0 and (os.clock() - popupCloseTime) < 0.1
end

--- 更新弹窗动画（在 Update 中调用）
function Dash.UpdatePopup(dt)
    if Dash.showAdPopup and popupAlpha < 1 then
        popupAlpha = math.min(1.0, popupAlpha + dt * POPUP_FADE_SPEED)
    end
end

--- 弹窗尺寸/位置常量
local POPUP_W = 260
local POPUP_H = 218
local POPUP_BTN_W = 100
local POPUP_BTN_H = 38
local POPUP_BTN_GAP = 16

--- 获取弹窗布局（复用于绘制和点击检测）
local function getPopupLayout(screenW, screenH)
    local px = (screenW - POPUP_W) / 2
    local py = (screenH - POPUP_H) / 2 - 20  -- 稍偏上
    local btnY = py + POPUP_H - 20 - POPUP_BTN_H
    local confirmX = px + POPUP_W / 2 - POPUP_BTN_GAP / 2 - POPUP_BTN_W
    local cancelX = px + POPUP_W / 2 + POPUP_BTN_GAP / 2
    return px, py, btnY, confirmX, cancelX
end

--- 绘制广告确认弹窗（紫底金框中国风）
---@param vg userdata
---@param screenW number
---@param screenH number
function Dash.DrawAdPopup(vg, screenW, screenH)
    if not Dash.showAdPopup then return end

    local alpha = popupAlpha
    if alpha <= 0 then return end

    local px, py, btnY, confirmX, cancelX = getPopupLayout(screenW, screenH)
    local r = 10
    local consts = DashCharge.GetConstants()

    nvgSave(vg)
    nvgGlobalAlpha(vg, alpha)

    -- ── 半透明遮罩 ──
    nvgBeginPath(vg)
    nvgRect(vg, 0, 0, screenW, screenH)
    nvgFillColor(vg, nvgRGBA(0, 0, 0, 120))
    nvgFill(vg)

    -- ── 外发光 ──
    local glow = nvgRadialGradient(vg, px + POPUP_W / 2, py + POPUP_H / 2,
        POPUP_W * 0.3, POPUP_W * 0.8,
        nvgRGBA(180, 140, 60, 40), nvgRGBA(0, 0, 0, 0))
    nvgBeginPath(vg)
    nvgRoundedRect(vg, px - 15, py - 15, POPUP_W + 30, POPUP_H + 30, r + 10)
    nvgFillPaint(vg, glow)
    nvgFill(vg)

    -- ── 主体背景（深紫渐变）──
    local bgGrad = nvgLinearGradient(vg, px, py, px, py + POPUP_H,
        nvgRGBA(25, 15, 40, 240), nvgRGBA(15, 8, 25, 250))
    nvgBeginPath(vg)
    nvgRoundedRect(vg, px, py, POPUP_W, POPUP_H, r)
    nvgFillPaint(vg, bgGrad)
    nvgFill(vg)

    -- ── 内装饰层 ──
    local innerGrad = nvgLinearGradient(vg, px, py, px + POPUP_W, py + POPUP_H,
        nvgRGBA(180, 140, 60, 10), nvgRGBA(120, 80, 30, 6))
    nvgBeginPath(vg)
    nvgRoundedRect(vg, px + 3, py + 3, POPUP_W - 6, POPUP_H - 6, r - 2)
    nvgFillPaint(vg, innerGrad)
    nvgFill(vg)

    -- ── 金色外边框 ──
    nvgBeginPath(vg)
    nvgRoundedRect(vg, px, py, POPUP_W, POPUP_H, r)
    nvgStrokeWidth(vg, 2.0)
    nvgStrokeColor(vg, nvgRGBA(200, 160, 60, 180))
    nvgStroke(vg)

    -- ── 内边框 ──
    nvgBeginPath(vg)
    nvgRoundedRect(vg, px + 4, py + 4, POPUP_W - 8, POPUP_H - 8, r - 3)
    nvgStrokeWidth(vg, 0.8)
    nvgStrokeColor(vg, nvgRGBA(220, 180, 80, 50))
    nvgStroke(vg)

    -- ── 四角装饰 ──
    local cLen = 16
    local cOff = 7
    nvgStrokeWidth(vg, 1.8)
    nvgStrokeColor(vg, nvgRGBA(220, 180, 80, 120))
    -- 左上
    nvgBeginPath(vg)
    nvgMoveTo(vg, px + cOff, py + cOff + cLen)
    nvgLineTo(vg, px + cOff, py + cOff)
    nvgLineTo(vg, px + cOff + cLen, py + cOff)
    nvgStroke(vg)
    -- 右上
    nvgBeginPath(vg)
    nvgMoveTo(vg, px + POPUP_W - cOff - cLen, py + cOff)
    nvgLineTo(vg, px + POPUP_W - cOff, py + cOff)
    nvgLineTo(vg, px + POPUP_W - cOff, py + cOff + cLen)
    nvgStroke(vg)
    -- 左下
    nvgBeginPath(vg)
    nvgMoveTo(vg, px + cOff, py + POPUP_H - cOff - cLen)
    nvgLineTo(vg, px + cOff, py + POPUP_H - cOff)
    nvgLineTo(vg, px + cOff + cLen, py + POPUP_H - cOff)
    nvgStroke(vg)
    -- 右下
    nvgBeginPath(vg)
    nvgMoveTo(vg, px + POPUP_W - cOff - cLen, py + POPUP_H - cOff)
    nvgLineTo(vg, px + POPUP_W - cOff, py + POPUP_H - cOff)
    nvgLineTo(vg, px + POPUP_W - cOff, py + POPUP_H - cOff - cLen)
    nvgStroke(vg)

    -- ── 标题 ──
    local cx = px + POPUP_W / 2
    useFont(vg, "title")
    nvgFontSize(vg, 20)
    nvgTextAlign(vg, NVG_ALIGN_CENTER + NVG_ALIGN_TOP)
    -- 阴影
    nvgFillColor(vg, nvgRGBA(0, 0, 0, 180))
    nvgText(vg, cx + 1, py + 19, "金刚冲刺", nil)
    -- 金色标题
    nvgFillColor(vg, nvgRGBA(255, 220, 100, 255))
    nvgText(vg, cx, py + 18, "金刚冲刺", nil)

    -- ── 说明文字 ──
    useFont(vg, "body")
    nvgFontSize(vg, 13)
    nvgTextAlign(vg, NVG_ALIGN_CENTER + NVG_ALIGN_TOP)

    local isFree = DashCharge.IsFreeAdToday()
    local adCharges = DashCharge.adCharges
    local dailyRemaining = DashCharge.GetDailyAdRemaining()

    -- 第1行：主说明
    nvgFillColor(vg, nvgRGBA(220, 210, 200, 240))
    if isFree then
        nvgText(vg, cx, py + 50, "今日广告已满,免费获得冲刺!", nil)
    else
        nvgText(vg, cx, py + 50, "观看广告获得一次金刚冲刺", nil)
    end

    -- 第2行：当前储存
    nvgFontSize(vg, 12)
    nvgFillColor(vg, nvgRGBA(180, 170, 160, 200))
    nvgText(vg, cx, py + 72,
        "当前储存: " .. adCharges .. "/" .. consts.AD_CHARGE_MAX .. "次", nil)

    -- 第3行：每日广告
    if not isFree then
        nvgFillColor(vg, nvgRGBA(160, 150, 140, 180))
        nvgText(vg, cx, py + 92,
            "每日观看" .. consts.DAILY_AD_MAX .. "次后免广告"
            .. " (剩" .. dailyRemaining .. "次)", nil)
    else
        nvgFillColor(vg, nvgRGBA(140, 220, 120, 200))
        nvgText(vg, cx, py + 92, "已解锁今日免广告特权!", nil)
    end

    -- ── 电视图标（标题上方装饰）──
    local tvW2, tvH2 = 22, 16
    local tvX2 = cx - tvW2 / 2
    local tvY2 = py + 108
    nvgBeginPath(vg)
    nvgRoundedRect(vg, tvX2, tvY2, tvW2, tvH2, 3)
    nvgFillColor(vg, nvgRGBA(255, 220, 100, 140))
    nvgFill(vg)
    nvgBeginPath(vg)
    nvgRoundedRect(vg, tvX2 + 2, tvY2 + 2, tvW2 - 4, tvH2 - 4, 1.5)
    nvgFillColor(vg, nvgRGBA(40, 20, 60, 200))
    nvgFill(vg)
    -- 播放三角
    local ts = 4.5
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx - ts * 0.5, tvY2 + tvH2 / 2 - ts)
    nvgLineTo(vg, cx + ts, tvY2 + tvH2 / 2)
    nvgLineTo(vg, cx - ts * 0.5, tvY2 + tvH2 / 2 + ts)
    nvgClosePath(vg)
    nvgFillColor(vg, nvgRGBA(255, 220, 100, 220))
    nvgFill(vg)
    -- 底座
    nvgBeginPath(vg)
    nvgMoveTo(vg, tvX2 + tvW2 * 0.35, tvY2 + tvH2)
    nvgLineTo(vg, tvX2 + tvW2 * 0.25, tvY2 + tvH2 + 4)
    nvgStrokeWidth(vg, 1.5)
    nvgStrokeColor(vg, nvgRGBA(255, 220, 100, 120))
    nvgStroke(vg)
    nvgBeginPath(vg)
    nvgMoveTo(vg, tvX2 + tvW2 * 0.65, tvY2 + tvH2)
    nvgLineTo(vg, tvX2 + tvW2 * 0.75, tvY2 + tvH2 + 4)
    nvgStroke(vg)

    -- ── PC 端提示（电视图标下方）──
    useFont(vg, "body")
    nvgFontSize(vg, 10)
    nvgTextAlign(vg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    nvgFillColor(vg, nvgRGBA(180, 170, 160, 140))
    nvgText(vg, cx, tvY2 + tvH2 + 14, "电脑客户端暂不支持广告，请移至手机端观看", nil)

    -- ── 确认按钮（金色）──
    local btnR = 8
    -- 发光
    nvgBeginPath(vg)
    nvgRoundedRect(vg, confirmX - 2, btnY - 2, POPUP_BTN_W + 4, POPUP_BTN_H + 4, btnR + 2)
    nvgFillColor(vg, nvgRGBA(255, 200, 60, 30))
    nvgFill(vg)
    -- 按钮背景
    local btnGrad = nvgLinearGradient(vg, confirmX, btnY, confirmX, btnY + POPUP_BTN_H,
        nvgRGBA(220, 180, 50, 240), nvgRGBA(180, 130, 20, 240))
    nvgBeginPath(vg)
    nvgRoundedRect(vg, confirmX, btnY, POPUP_BTN_W, POPUP_BTN_H, btnR)
    nvgFillPaint(vg, btnGrad)
    nvgFill(vg)
    -- 按钮边框
    nvgBeginPath(vg)
    nvgRoundedRect(vg, confirmX, btnY, POPUP_BTN_W, POPUP_BTN_H, btnR)
    nvgStrokeWidth(vg, 1.2)
    nvgStrokeColor(vg, nvgRGBA(255, 240, 180, 160))
    nvgStroke(vg)
    -- 按钮文字
    useFont(vg, "title")
    nvgFontSize(vg, 16)
    nvgTextAlign(vg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    nvgFillColor(vg, nvgRGBA(60, 30, 0, 180))
    nvgText(vg, confirmX + POPUP_BTN_W / 2 + 1, btnY + POPUP_BTN_H / 2 + 1,
        isFree and "免费领取" or "观看广告", nil)
    nvgFillColor(vg, nvgRGBA(255, 255, 255, 255))
    nvgText(vg, confirmX + POPUP_BTN_W / 2, btnY + POPUP_BTN_H / 2,
        isFree and "免费领取" or "观看广告", nil)

    -- ── 取消按钮（灰色）──
    nvgBeginPath(vg)
    nvgRoundedRect(vg, cancelX, btnY, POPUP_BTN_W, POPUP_BTN_H, btnR)
    nvgFillColor(vg, nvgRGBA(60, 50, 65, 220))
    nvgFill(vg)
    nvgBeginPath(vg)
    nvgRoundedRect(vg, cancelX, btnY, POPUP_BTN_W, POPUP_BTN_H, btnR)
    nvgStrokeWidth(vg, 1.0)
    nvgStrokeColor(vg, nvgRGBA(140, 120, 100, 100))
    nvgStroke(vg)
    useFont(vg, "title")
    nvgFontSize(vg, 16)
    nvgTextAlign(vg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    nvgFillColor(vg, nvgRGBA(180, 170, 160, 220))
    nvgText(vg, cancelX + POPUP_BTN_W / 2, btnY + POPUP_BTN_H / 2, "取消", nil)

    nvgRestore(vg)
end

--- 处理弹窗点击
---@param mx number
---@param my number
---@param screenW number
---@param screenH number
---@return string|nil action "confirm" / "cancel" / "outside" / nil
function Dash.HandlePopupClick(mx, my, screenW, screenH)
    if not Dash.showAdPopup then return nil end

    local px, py, btnY, confirmX, cancelX = getPopupLayout(screenW, screenH)

    -- 确认按钮
    if mx >= confirmX and mx <= confirmX + POPUP_BTN_W
        and my >= btnY and my <= btnY + POPUP_BTN_H then
        Dash.HideAdPopup()
        return "confirm"
    end

    -- 取消按钮
    if mx >= cancelX and mx <= cancelX + POPUP_BTN_W
        and my >= btnY and my <= btnY + POPUP_BTN_H then
        Dash.HideAdPopup()
        return "cancel"
    end

    -- 点击弹窗外部
    if mx < px or mx > px + POPUP_W or my < py or my > py + POPUP_H then
        Dash.HideAdPopup()
        return "outside"
    end

    -- 点击弹窗内部（非按钮区域）：不做任何事
    return "inside"
end

return Dash
