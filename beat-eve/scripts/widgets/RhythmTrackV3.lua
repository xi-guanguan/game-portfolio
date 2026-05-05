-- ============================================================================
-- RhythmTrackV3 - 双向音波对撞律动条 (Demo)
-- 判定线居中，玩家音波从左→中，敌人音波从右→中
-- 穿过判定线后消散；仅颜色区分双方，形态对称
-- 接口与 RhythmTrackV2 完全一致，可直接替换
-- ============================================================================

local UI = require("urhox-libs/UI")
local RhythmEngineV2 = require("battle.RhythmEngineV2")
local AudioManager = require("core.AudioManager")
local BattleTextFX = require("widgets.BattleTextFX")
local FSC = require("core.FontStyleConfig")

local RhythmTrackV3 = UI.Widget:Extend("RhythmTrackV3")
FSC.Register("battle.rhythm_combo", "fun", 29)
FSC.Register("battle.rhythm_info", "sans", 10)

-- ============================================================================
-- 颜色
-- ============================================================================
local C = {
    -- 玩家侧（紫/蓝）
    playerWave    = { 160, 120, 255 },
    playerBright  = { 200, 170, 255 },
    -- 敌人侧（冰蓝）
    enemyWave     = { 80, 180, 220 },
    enemyBright   = { 130, 210, 240 },
    -- 通用
    choiceColor   = { 255, 200, 80 },   -- 技能/抉择拍：黄色
    beatHit       = { 100, 220, 100 },
    beatPerfect   = { 255, 215, 0 },
    beatMiss      = { 255, 68, 68 },
    trackBg       = { 20, 12, 40 },
    judgeLine      = { 255, 255, 255 },
    measureLine   = { 100, 80, 140 },
}

-- ============================================================================
-- 布局常量
-- ============================================================================
local JUDGE_LINE_FRAC = 0.50   -- 判定线居中
local LOOK_AHEAD  = 2.5        -- 前瞻 2.5 秒（左右各半）
local LOOK_BEHIND = 0.5        -- 穿越后保留 0.5 秒消散
local TRACK_PAD   = 30         -- 左右留白
local CURSOR_W    = 8          -- 判定线竖线宽度
-- CURSOR_H 改为动态：使用控件 50% 高度（居中）

-- 音波线参数
local WAVE_MIN_H  = 8          -- 远端最小高度
local WAVE_MAX_H  = 100        -- 靠近判定线最大高度（覆盖全场景）
local WAVE_W      = 8          -- 音波线宽度
local WAVE_BORDER = 2          -- 音波线边框宽度

-- 五线谱流动引导线（多条波浪线交织，像乐谱般流动）
-- { yOffset, amp1, freq1, amp2, freq2, phaseOffset, baseAlpha, strokeWidth }
local STAFF_LINES = {
    { -55, 12, 0.0090, 4, 0.021, 0.0, 22, 2.0 },
    { -24, 18, 0.0065, 6, 0.016, 1.4, 30, 2.4 },
    {   0,  8, 0.0045, 3, 0.012, 2.8, 40, 3.0 },   -- 中心线，最醒目
    {  24, 18, 0.0070, 6, 0.018, 4.0, 30, 2.4 },
    {  55, 12, 0.0085, 4, 0.020, 5.3, 22, 2.0 },
}
local STAFF_STEP  = 4          -- 曲线绘制步长（px）
local STAFF_COLOR = { 180, 160, 220 }  -- 淡紫基色

-- 全场景叠加模式
local BASE_ALPHA  = 185        -- 音波基础透明度

-- ============================================================================
-- 缓动
-- ============================================================================
local function smoothstep(t)
    t = math.max(0, math.min(1, t))
    return t * t * (3 - 2 * t)
end

local function easeOutCubic(t)
    t = 1 - t
    return 1 - t * t * t
end

local function easeOutElastic(t)
    if t <= 0 then return 0 end
    if t >= 1 then return 1 end
    return math.pow(2, -10 * t) * math.sin((t * 10 - 0.75) * (2 * math.pi / 3)) + 1
end

-- ============================================================================
-- 坐标映射：时间 → X
-- 玩家侧：dt<0 在判定线左边（过去），dt>0 不渲染（未来在右侧由敌人占）
-- 双向映射：
--   playerX = judgeX - dt * pps   (未来的拍在左边，向右移动)
--   enemyX  = judgeX + dt * pps   (未来的拍在右边，向左移动)
-- ============================================================================
local function PlayerTimeToX(timestamp, bgmTime, trackX, trackW)
    local judgeX = trackX + JUDGE_LINE_FRAC * trackW
    local halfW = JUDGE_LINE_FRAC * trackW  -- 玩家侧可用宽度
    local pps = halfW / LOOK_AHEAD
    local dt = timestamp - bgmTime  -- >0 = 未来, <0 = 过去
    return judgeX - dt * pps
end

local function EnemyTimeToX(timestamp, bgmTime, trackX, trackW)
    local judgeX = trackX + JUDGE_LINE_FRAC * trackW
    local halfW = (1 - JUDGE_LINE_FRAC) * trackW  -- 敌人侧可用宽度
    local pps = halfW / LOOK_AHEAD
    local dt = timestamp - bgmTime
    return judgeX + dt * pps
end

-- ============================================================================
-- Init
-- ============================================================================
function RhythmTrackV3:Init(props)
    props = props or {}
    props.width = props.width or "100%"
    props.height = props.height or 110
    UI.Widget.Init(self, props)
    self.enabled_ = true

    -- 回调
    self.onHit_ = props.onHit
    self.onMiss_ = props.onMiss

    -- 前奏小节数
    self.prepMeasures_ = props.prepMeasures or 0

    -- 粒子
    self.particles_ = {}
    -- 光环（替代旧环形波）
    self.halos_ = {}
    -- 几何粒子（Geometry Dash 风格）
    self.geoParticles_ = {}

    -- 连击
    self.comboCount_ = 0
    self.comboBounceTimer_ = 0
    self.lastDisplayedCombo_ = 0
    self.comboDisplayTimer_ = 0  -- 里程碑后显示持续时间

    -- 判定线闪烁
    self.judgeFlashTimer_ = 0
    self.judgeFlashColor_ = nil

    -- 已通知 miss
    self.notifiedMiss_ = {}

    -- 脉冲相位
    self.pulsePhase_ = 0

    -- 判定文字爆炸特效（已实装）
end

-- ============================================================================
-- SetEnabled / Reset
-- ============================================================================
function RhythmTrackV3:SetEnabled(enabled)
    self.enabled_ = enabled
end

--- 获取判定线（白条）的屏幕中心坐标
---@return number judgeX, number trackCY  判定线中心X坐标, 律动条中心Y坐标
function RhythmTrackV3:GetJudgeLineCenter()
    local l = self:GetAbsoluteLayout()
    if not l then return 0, 0 end
    local trackW = l.w - TRACK_PAD * 2
    local trackX = l.x + TRACK_PAD
    local trackCY = l.y + l.h * 0.5
    local judgeX = trackX + JUDGE_LINE_FRAC * trackW
    return judgeX, trackCY
end

function RhythmTrackV3:Reset()
    self.particles_ = {}
    self.halos_ = {}
    self.geoParticles_ = {}
    self.comboBounceTimer_ = 0
    self.comboDisplayTimer_ = 0
    self.judgeFlashTimer_ = 0
    self.notifiedMiss_ = {}
end

-- ============================================================================
-- NotifyHit
-- ============================================================================
function RhythmTrackV3:NotifyHit(beatIndex, isPerfect)
    if isPerfect then
        self.comboCount_ = self.comboCount_ + 1
        self.comboBounceTimer_ = 0.15
        self.lastDisplayedCombo_ = self.comboCount_
    end

    self.judgeFlashTimer_ = 0.15
    self.judgeFlashColor_ = isPerfect and C.beatPerfect or C.beatHit

    -- 在判定线位置生成粒子
    local l = self:GetAbsoluteLayout()
    local trackW = l.w - TRACK_PAD * 2
    local trackX = l.x + TRACK_PAD
    local trackCY = l.y + l.h * 0.5
    local judgeX = trackX + JUDGE_LINE_FRAC * trackW

    local pr, pg, pb = C.playerWave[1], C.playerWave[2], C.playerWave[3]
    if self.comboCount_ >= 3 then
        pr, pg, pb = 255, 220, 120
    end

    -- 判定线文字爆炸特效
    do
        local fxText = isPerfect and "PERFECT" or "GOOD"
        BattleTextFX.Spawn(fxText, judgeX, trackCY,
            { fontSize = UI.Theme.FontSize(20), comboCount = self.comboCount_ })
        -- 连击里程碑额外爆一个 COMBO 文字
        -- 前20combo每5次出现一次，20以上每次PERFECT都出现
        local showComboFX = false
        if isPerfect then
            if self.comboCount_ >= 20 then
                showComboFX = true
            elseif self.comboCount_ >= 5 and self.comboCount_ % 5 == 0 then
                showComboFX = true
            end
        end
        if showComboFX then
            BattleTextFX.Spawn(self.comboCount_ .. " COMBO", judgeX, trackCY - 20,
                { fontSize = UI.Theme.FontSize(16), comboCount = self.comboCount_ })
            self.comboDisplayTimer_ = 2.0  -- 里程碑后持久显示2秒
        end
    end

    -- PERFECT 命中刷新持久 combo 显示（非里程碑时短暂闪现）
    if isPerfect and self.comboCount_ >= 2 then
        self.comboDisplayTimer_ = math.max(self.comboDisplayTimer_, 1.0)
    end

    -- 爆发粒子
    local count = math.min(4 + self.comboCount_, 8)
    for _ = 1, count do
        local speed = 140 + self.comboCount_ * 12
        table.insert(self.particles_, {
            x = judgeX, y = trackCY,
            vx = (math.random() - 0.5) * speed,
            vy = (math.random() - 0.5) * (speed * 0.7) - 30,
            life = 0.25 + math.random() * 0.15, age = 0,
            size = 2 + math.random() * 3,
            r = pr, g = pg, b = pb,
        })
    end
    while #self.particles_ > 20 do table.remove(self.particles_, 1) end

    -- 光环（三层：内核闪光 + 外层光环 + 辉光晕）
    table.insert(self.halos_, {
        x = judgeX, y = trackCY,
        age = 0, life = 0.50,
        r = pr, g = pg, b = pb,
        ringSpeed = 160 + self.comboCount_ * 20,
    })
    while #self.halos_ > 4 do table.remove(self.halos_, 1) end

    -- 几何粒子（Geometry Dash 风格：旋转飞射的三角/方块/菱形/六边形）
    local geoCount = 3 + math.min(self.comboCount_, 5)
    for _ = 1, geoCount do
        local angle = math.random() * math.pi * 2
        local spd = 100 + math.random() * 160
        table.insert(self.geoParticles_, {
            x = judgeX, y = trackCY,
            vx = math.cos(angle) * spd,
            vy = math.sin(angle) * spd - 50,
            rot = math.random() * math.pi * 2,
            rotSpd = (math.random() - 0.5) * 14,
            size = 2.5 + math.random() * 4,
            shape = math.random(4),  -- 1=▲ 2=■ 3=◆ 4=⬡
            life = 0.35 + math.random() * 0.20,
            age = 0,
            r = pr, g = pg, b = pb,
        })
    end
    while #self.geoParticles_ > 30 do table.remove(self.geoParticles_, 1) end
end

-- ============================================================================
-- OnUpdate
-- ============================================================================
function RhythmTrackV3:OnUpdate(dt)
    if not self.enabled_ then return end

    local rs = RhythmEngineV2.GetState()

    -- 脉冲相位（前奏阶段也跟 BGM 摆动，不等拍子传送过来）
    local bpm = RhythmEngineV2.GetBPM()
    if bpm > 0 then
        self.pulsePhase_ = self.pulsePhase_ + dt * (bpm / 60) * math.pi * 2
    end

    -- 判定线闪烁衰减
    if self.judgeFlashTimer_ > 0 then
        self.judgeFlashTimer_ = self.judgeFlashTimer_ - dt
    end

    -- COMBO 弹跳衰减
    if self.comboBounceTimer_ > 0 then
        self.comboBounceTimer_ = self.comboBounceTimer_ - dt
    end

    -- miss 检测
    if rs.active and rs.beatStates then
        for i = 1, rs.measureBeatCount do
            if rs.beatStates[i] == "miss" and not self.notifiedMiss_[i] then
                self.notifiedMiss_[i] = true
                self.comboCount_ = 0
                self.judgeFlashTimer_ = 0.2
                self.judgeFlashColor_ = C.beatMiss
                -- MISS 文字爆炸
                do
                    local ml = self:GetAbsoluteLayout()
                    local mTrackW = ml.w - TRACK_PAD * 2
                    local mTrackX = ml.x + TRACK_PAD
                    local mJudgeX = mTrackX + JUDGE_LINE_FRAC * mTrackW
                    local mTrackCY = ml.y + ml.h * 0.5
                    BattleTextFX.Spawn("MISS", mJudgeX, mTrackCY,
                        { fontSize = UI.Theme.FontSize(18) })
                end
                if self.onMiss_ then self.onMiss_(i) end
            end
        end
    end

    -- 粒子更新
    for i = #self.particles_, 1, -1 do
        local p = self.particles_[i]
        p.age = p.age + dt
        if p.age >= p.life then
            table.remove(self.particles_, i)
        else
            p.x = p.x + p.vx * dt
            p.y = p.y + p.vy * dt
            p.vy = p.vy + 120 * dt
        end
    end

    -- 光环更新
    for i = #self.halos_, 1, -1 do
        local h = self.halos_[i]
        h.age = h.age + dt
        if h.age >= h.life then
            table.remove(self.halos_, i)
        end
    end

    -- 几何粒子更新
    for i = #self.geoParticles_, 1, -1 do
        local gp = self.geoParticles_[i]
        gp.age = gp.age + dt
        if gp.age >= gp.life then
            table.remove(self.geoParticles_, i)
        else
            gp.x = gp.x + gp.vx * dt
            gp.y = gp.y + gp.vy * dt
            gp.vy = gp.vy + 280 * dt  -- 重力
            gp.rot = gp.rot + gp.rotSpd * dt
            gp.vx = gp.vx * 0.98  -- 空气阻力
        end
    end

    -- combo显示计时器衰减
    if self.comboDisplayTimer_ > 0 then
        self.comboDisplayTimer_ = self.comboDisplayTimer_ - dt
    end

    -- 更新文字爆炸特效
    BattleTextFX.Update(dt)
end

-- ============================================================================
-- 渲染辅助：绘制单条音波线
-- ============================================================================
local function DrawWaveLine(nvg, x, cy, halfH, w, r, g, b, alpha)
    -- 边框（白色半透明描边）
    if WAVE_BORDER > 0 then
        local bw = w + WAVE_BORDER * 2
        local bh = halfH + WAVE_BORDER
        nvgBeginPath(nvg)
        nvgRoundedRect(nvg, x - bw / 2, cy - bh, bw, bh * 2, bw / 2)
        nvgFillColor(nvg, nvgRGBA(255, 255, 255, math.floor(alpha * 0.35)))
        nvgFill(nvg)
    end
    -- 主体
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, x - w / 2, cy - halfH, w, halfH * 2, w / 2)
    nvgFillColor(nvg, nvgRGBA(r, g, b, alpha))
    nvgFill(nvg)
end

-- ============================================================================
-- Render
-- ============================================================================
function RhythmTrackV3:Render(nvg)
    if not self.enabled_ then return end

    local l = self:GetAbsoluteLayout()
    local rs = RhythmEngineV2.GetState()
    local bgmTime = rs.bgmTime or AudioManager.GetBGMTime()

    local trackW = l.w - TRACK_PAD * 2
    local trackX = l.x + TRACK_PAD
    local trackCY = l.y + l.h * 0.5
    local judgeX = trackX + JUDGE_LINE_FRAC * trackW

    nvgSave(nvg)
    nvgIntersectScissor(nvg, l.x, l.y, l.w, l.h)

    -- =============================================
    -- 1. 五线谱流动引导线（多条波浪线交织，BPM 同步）
    -- =============================================
    -- 击中时短暂增亮
    local staffFlashBoost = 0
    if self.judgeFlashTimer_ > 0 then
        staffFlashBoost = math.floor(25 * (self.judgeFlashTimer_ / 0.2))
    end

    for _, sl in ipairs(STAFF_LINES) do
        local baseY = trackCY + sl[1]
        local a1, f1, a2, f2 = sl[2], sl[3], sl[4], sl[5]
        local ph = self.pulsePhase_ * 0.3 + sl[6]
        local alpha = math.min(255, sl[7] + staffFlashBoost)
        local sw = sl[8]

        nvgBeginPath(nvg)
        for px = l.x, l.x + l.w, STAFF_STEP do
            local y = baseY
                + math.sin(px * f1 + ph) * a1
                + math.sin(px * f2 + ph * 1.7) * a2
            if px == l.x then
                nvgMoveTo(nvg, px, y)
            else
                nvgLineTo(nvg, px, y)
            end
        end
        nvgStrokeColor(nvg, nvgRGBA(STAFF_COLOR[1], STAFF_COLOR[2], STAFF_COLOR[3], alpha))
        nvgStrokeWidth(nvg, sw)
        nvgStroke(nvg)
    end

    -- 判定线附近渐变光晕（玩家色 + 敌人色，微弱）
    local glowW = 80
    local glowPaintL = nvgLinearGradient(nvg,
        judgeX - glowW, trackCY, judgeX, trackCY,
        nvgRGBA(C.playerWave[1], C.playerWave[2], C.playerWave[3], 0),
        nvgRGBA(C.playerWave[1], C.playerWave[2], C.playerWave[3], 20))
    nvgBeginPath(nvg)
    nvgRect(nvg, judgeX - glowW, trackCY - 40, glowW, 80)
    nvgFillPaint(nvg, glowPaintL)
    nvgFill(nvg)

    -- practiceMode_: 练习模式下右侧也用玩家色（紫色统一）
    local eWave = self.practiceMode_ and C.playerWave or C.enemyWave
    local eBright = self.practiceMode_ and C.playerBright or C.enemyBright

    local glowPaintR = nvgLinearGradient(nvg,
        judgeX, trackCY, judgeX + glowW, trackCY,
        nvgRGBA(eWave[1], eWave[2], eWave[3], 20),
        nvgRGBA(eWave[1], eWave[2], eWave[3], 0))
    nvgBeginPath(nvg)
    nvgRect(nvg, judgeX, trackCY - 40, glowW, 80)
    nvgFillPaint(nvg, glowPaintR)
    nvgFill(nvg)

    -- =============================================
    -- 2. 玩家侧音波线（从左 → 中心）
    -- =============================================
    local visibleBeats = RhythmEngineV2.GetVisibleBeats(LOOK_AHEAD, LOOK_BEHIND)
    local playerHalfW = JUDGE_LINE_FRAC * trackW

    for _, beat in ipairs(visibleBeats) do
        -- 前奏小节不渲染
        if beat.measureNum and beat.measureNum <= self.prepMeasures_ then
            goto continue_player
        end

        local dt = beat.timestamp - bgmTime  -- >0=未来, <0=过去
        local bx = PlayerTimeToX(beat.timestamp, bgmTime, trackX, trackW)

        -- 裁剪到玩家侧区域（左边界 ～ 判定线 + 消散余量）
        local fadeMargin = LOOK_BEHIND / LOOK_AHEAD * playerHalfW
        if bx < trackX - 10 or bx > judgeX + fadeMargin then
            goto continue_player
        end

        local st = beat.state
        local isChoice = beat.isChoice

        -- 计算与判定线的距离比（0=远端，1=判定线处）
        local distToJudge = math.abs(bx - judgeX)
        local maxDist = playerHalfW
        local proximity = 1.0 - math.min(1.0, distToJudge / maxDist)

        -- 波线高度：靠近判定线越大
        local halfH = WAVE_MIN_H + (WAVE_MAX_H - WAVE_MIN_H) * smoothstep(proximity)

        -- 颜色和透明度
        local wr, wg, wb = C.playerWave[1], C.playerWave[2], C.playerWave[3]
        local alpha = BASE_ALPHA

        if isChoice then
            wr, wg, wb = C.choiceColor[1], C.choiceColor[2], C.choiceColor[3]
        end

        -- 状态染色
        if st == "perfect" then
            wr, wg, wb = C.beatPerfect[1], C.beatPerfect[2], C.beatPerfect[3]
        elseif st == "hit" then
            wr, wg, wb = C.beatHit[1], C.beatHit[2], C.beatHit[3]
        elseif st == "miss" then
            wr, wg, wb = C.beatMiss[1], C.beatMiss[2], C.beatMiss[3]
        end

        -- 穿过判定线后消散（在右侧）
        if bx > judgeX then
            local pastFrac = (bx - judgeX) / fadeMargin
            alpha = math.floor(alpha * math.max(0, 1.0 - pastFrac))
            halfH = halfH * math.max(0.3, 1.0 - pastFrac * 0.7)
        end

        -- 远端淡入
        if dt > 0 and proximity < 0.15 then
            local fadeIn = proximity / 0.15
            alpha = math.floor(alpha * fadeIn)
        end

        if alpha > 5 then
            DrawWaveLine(nvg, bx, trackCY, halfH, WAVE_W, wr, wg, wb, alpha)

            -- pending 拍接近判定线时加辉光
            if st == "pending" and distToJudge < 25 then
                local glowA = math.floor(60 * (1.0 - distToJudge / 25))
                nvgBeginPath(nvg)
                nvgCircle(nvg, bx, trackCY, halfH + 4)
                nvgFillColor(nvg, nvgRGBA(wr, wg, wb, glowA))
                nvgFill(nvg)
            end
        end

        ::continue_player::
    end

    -- =============================================
    -- 3. 敌人侧音波线（从右 → 中心，镜像）
    -- =============================================
    local enemyHalfW = (1 - JUDGE_LINE_FRAC) * trackW

    for _, beat in ipairs(visibleBeats) do
        if beat.measureNum and beat.measureNum <= self.prepMeasures_ then
            goto continue_enemy
        end

        local dt = beat.timestamp - bgmTime
        local bx = EnemyTimeToX(beat.timestamp, bgmTime, trackX, trackW)

        local fadeMargin = LOOK_BEHIND / LOOK_AHEAD * enemyHalfW
        if bx > trackX + trackW + 10 or bx < judgeX - fadeMargin then
            goto continue_enemy
        end

        local st = beat.state

        -- 距离比
        local distToJudge = math.abs(bx - judgeX)
        local maxDist = enemyHalfW
        local proximity = 1.0 - math.min(1.0, distToJudge / maxDist)

        local halfH = WAVE_MIN_H + (WAVE_MAX_H - WAVE_MIN_H) * smoothstep(proximity)

        -- 敌人侧颜色（practiceMode_ 下统一用紫色）
        local wr, wg, wb = eWave[1], eWave[2], eWave[3]
        local alpha = BASE_ALPHA

        -- 只有标准抉择拍（末拍）显示黄色，钢琴额外的第2拍保持红色
        if beat.isChoice and beat.position == rs.measureBeatCount then
            wr, wg, wb = C.choiceColor[1], C.choiceColor[2], C.choiceColor[3]
        end

        -- 状态染色（practiceMode_ 下与玩家侧统一颜色，否则用敌人侧亮色）
        if st == "perfect" then
            if self.practiceMode_ then
                wr, wg, wb = C.beatPerfect[1], C.beatPerfect[2], C.beatPerfect[3]
            else
                wr, wg, wb = eBright[1], eBright[2], eBright[3]
            end
        elseif st == "hit" then
            if self.practiceMode_ then
                wr, wg, wb = C.beatHit[1], C.beatHit[2], C.beatHit[3]
            else
                wr, wg, wb = eBright[1], eBright[2], eBright[3]
            end
        elseif st == "miss" then
            wr, wg, wb = C.beatMiss[1], C.beatMiss[2], C.beatMiss[3]
        end

        -- 穿过判定线后消散（在左侧）
        if bx < judgeX then
            local pastFrac = (judgeX - bx) / fadeMargin
            alpha = math.floor(alpha * math.max(0, 1.0 - pastFrac))
            halfH = halfH * math.max(0.3, 1.0 - pastFrac * 0.7)
        end

        -- 远端淡入
        if dt > 0 and proximity < 0.15 then
            local fadeIn = proximity / 0.15
            alpha = math.floor(alpha * fadeIn)
        end

        if alpha > 5 then
            DrawWaveLine(nvg, bx, trackCY, halfH, WAVE_W, wr, wg, wb, alpha)
        end

        ::continue_enemy::
    end

    -- =============================================
    -- 4. 小节分割线
    -- =============================================
    for _, beat in ipairs(visibleBeats) do
        if beat.position == 1 then
            -- 玩家侧小节线
            local bxP = PlayerTimeToX(beat.timestamp, bgmTime, trackX, trackW)
            if bxP >= trackX and bxP <= judgeX then
                nvgBeginPath(nvg)
                nvgMoveTo(nvg, bxP, trackCY - 18)
                nvgLineTo(nvg, bxP, trackCY + 18)
                nvgStrokeColor(nvg, nvgRGBA(C.measureLine[1], C.measureLine[2], C.measureLine[3], 40))
                nvgStrokeWidth(nvg, 1)
                nvgStroke(nvg)
            end
            -- 敌人侧小节线
            local bxE = EnemyTimeToX(beat.timestamp, bgmTime, trackX, trackW)
            if bxE >= judgeX and bxE <= trackX + trackW then
                nvgBeginPath(nvg)
                nvgMoveTo(nvg, bxE, trackCY - 18)
                nvgLineTo(nvg, bxE, trackCY + 18)
                nvgStrokeColor(nvg, nvgRGBA(C.measureLine[1], C.measureLine[2], C.measureLine[3], 40))
                nvgStrokeWidth(nvg, 1)
                nvgStroke(nvg)
            end
        end
    end

    -- =============================================
    -- 5. 判定线 — 长条菱形造型（参考素材风格）
    -- =============================================
    do
        local jc = C.judgeLine   -- {255,255,255}
        local ja = 120
        local flashP = 0
        if self.judgeFlashTimer_ > 0 and self.judgeFlashColor_ then
            flashP = easeOutCubic(self.judgeFlashTimer_ / 0.2)
            jc = self.judgeFlashColor_
            ja = math.floor(120 + 100 * flashP)
        end

        -- 菱形几何参数
        local bodyW   = 6 + flashP * 3         -- 主体半宽（中段）
        local tipH    = 14 + flashP * 4        -- 上下菱形尖端高度
        local tipW    = 10 + flashP * 5        -- 尖端菱形半宽
        local cursorH = l.h * 0.50             -- 总高度 50%
        local topY    = trackCY - cursorH * 0.5 -- 顶端 Y
        local botY    = trackCY + cursorH * 0.5 -- 底端 Y

        -- 菱形 path 辅助函数：上下尖端 + 中段平行
        -- 形状：上尖端菱形 → 平行中段 → 下尖端菱形
        --         tipTop(尖)
        --        / \
        --  tipMidL   tipMidR  (菱形最宽处)
        --  |               |
        --  bodyL    bodyR   (中段收窄平行)
        --  |               |
        --  tipBotMidL tipBotMidR (下菱形最宽处)
        --        \ /
        --       tipBot(尖)
        local function diamondPath(halfW, tipHeight)
            local hw = halfW
            local th = tipHeight
            nvgBeginPath(nvg)
            -- 顶部尖点
            nvgMoveTo(nvg, judgeX, topY)
            -- 顶部菱形展开到最宽
            nvgLineTo(nvg, judgeX + hw + 4, topY + th)
            -- 中段右侧平行线 → 收窄到 bodyW
            nvgLineTo(nvg, judgeX + hw, topY + th + 2)
            nvgLineTo(nvg, judgeX + hw, botY - th - 2)
            -- 底部菱形展开到最宽
            nvgLineTo(nvg, judgeX + hw + 4, botY - th)
            -- 底部尖点
            nvgLineTo(nvg, judgeX, botY)
            -- 底部菱形左侧
            nvgLineTo(nvg, judgeX - hw - 4, botY - th)
            nvgLineTo(nvg, judgeX - hw, botY - th - 2)
            -- 中段左侧平行线
            nvgLineTo(nvg, judgeX - hw, topY + th + 2)
            -- 顶部菱形左侧
            nvgLineTo(nvg, judgeX - hw - 4, topY + th)
            nvgClosePath(nvg)
        end

        -- ── L0：外发光（大范围柔和辉光） ──
        local glowFeather = 25 + flashP * 15
        local glowAlpha = math.floor((30 + flashP * 40) * ja / 120)
        -- 上半紫色辉光
        local glowPaintTop = nvgBoxGradient(nvg,
            judgeX - bodyW - 4, topY - 5,
            (bodyW + 4) * 2, cursorH * 0.5 + 5,
            4, glowFeather,
            nvgRGBA(C.playerWave[1], C.playerWave[2], C.playerWave[3], glowAlpha),
            nvgRGBA(C.playerWave[1], C.playerWave[2], C.playerWave[3], 0))
        nvgBeginPath(nvg)
        nvgRect(nvg, judgeX - bodyW - glowFeather, topY - glowFeather,
            (bodyW + glowFeather) * 2, cursorH * 0.5 + glowFeather + 5)
        nvgFillPaint(nvg, glowPaintTop)
        nvgFill(nvg)
        -- 下半冰蓝辉光
        local glowPaintBot = nvgBoxGradient(nvg,
            judgeX - bodyW - 4, trackCY,
            (bodyW + 4) * 2, cursorH * 0.5 + 5,
            4, glowFeather,
            nvgRGBA(C.enemyWave[1], C.enemyWave[2], C.enemyWave[3], glowAlpha),
            nvgRGBA(C.enemyWave[1], C.enemyWave[2], C.enemyWave[3], 0))
        nvgBeginPath(nvg)
        nvgRect(nvg, judgeX - bodyW - glowFeather, trackCY,
            (bodyW + glowFeather) * 2, cursorH * 0.5 + glowFeather + 5)
        nvgFillPaint(nvg, glowPaintBot)
        nvgFill(nvg)

        -- ── L1：菱形内填充（半透明渐变：上紫 → 中白 → 下冰蓝） ──
        diamondPath(bodyW, tipH)
        local fillPaint = nvgLinearGradient(nvg,
            judgeX, topY, judgeX, botY,
            nvgRGBA(C.playerWave[1], C.playerWave[2], C.playerWave[3], math.floor(ja * 0.35)),
            nvgRGBA(C.enemyWave[1], C.enemyWave[2], C.enemyWave[3], math.floor(ja * 0.35)))
        nvgFillPaint(nvg, fillPaint)
        nvgFill(nvg)

        -- ── L2：菱形外描边（白色发光边框） ──
        diamondPath(bodyW, tipH)
        local strokeAlpha = math.floor(math.min(255, 140 + flashP * 80))
        nvgStrokeWidth(nvg, 1.5 + flashP * 0.5)
        nvgStrokeColor(nvg, nvgRGBA(jc[1], jc[2], jc[3], strokeAlpha))
        nvgStroke(nvg)

        -- ── L3：内部双白线（中段两条平行细线，模拟图中的双轨） ──
        local innerHW = bodyW - 2.5   -- 内线比外框稍窄
        if innerHW > 1 then
            local innerTopY = topY + tipH + 4
            local innerBotY = botY - tipH - 4
            local lineAlpha = math.floor(math.min(255, 180 + flashP * 60))
            -- 左竖线
            nvgBeginPath(nvg)
            nvgMoveTo(nvg, judgeX - innerHW, innerTopY)
            nvgLineTo(nvg, judgeX - innerHW, innerBotY)
            nvgStrokeWidth(nvg, 1.0)
            nvgStrokeColor(nvg, nvgRGBA(jc[1], jc[2], jc[3], lineAlpha))
            nvgStroke(nvg)
            -- 右竖线
            nvgBeginPath(nvg)
            nvgMoveTo(nvg, judgeX + innerHW, innerTopY)
            nvgLineTo(nvg, judgeX + innerHW, innerBotY)
            nvgStrokeWidth(nvg, 1.0)
            nvgStrokeColor(nvg, nvgRGBA(jc[1], jc[2], jc[3], lineAlpha))
            nvgStroke(nvg)
        end

        -- ── L4：上下菱形端点辉光（RadialGradient 光晕） ──
        local tipGlowR = 12 + flashP * 8
        local tipGlowAlpha = math.floor(50 + flashP * 60)
        -- 顶端辉光（紫色调）
        local topGlow = nvgRadialGradient(nvg, judgeX, topY,
            2, tipGlowR,
            nvgRGBA(C.playerBright[1], C.playerBright[2], C.playerBright[3], tipGlowAlpha),
            nvgRGBA(C.playerBright[1], C.playerBright[2], C.playerBright[3], 0))
        nvgBeginPath(nvg)
        nvgRect(nvg, judgeX - tipGlowR, topY - tipGlowR, tipGlowR * 2, tipGlowR * 2)
        nvgFillPaint(nvg, topGlow)
        nvgFill(nvg)
        -- 底端辉光（冰蓝色调）
        local botGlow = nvgRadialGradient(nvg, judgeX, botY,
            2, tipGlowR,
            nvgRGBA(C.enemyBright[1], C.enemyBright[2], C.enemyBright[3], tipGlowAlpha),
            nvgRGBA(C.enemyBright[1], C.enemyBright[2], C.enemyBright[3], 0))
        nvgBeginPath(nvg)
        nvgRect(nvg, judgeX - tipGlowR, botY - tipGlowR, tipGlowR * 2, tipGlowR * 2)
        nvgFillPaint(nvg, botGlow)
        nvgFill(nvg)

        -- ── L5：中心横向光带（微妙的水平扩散，表示判定区域） ──
        local centerGlowW = 20 + flashP * 15
        local centerGlowH = 3
        local cgAlpha = math.floor(35 + flashP * 45)
        local cgPaint = nvgRadialGradient(nvg, judgeX, trackCY,
            1, centerGlowW,
            nvgRGBA(jc[1], jc[2], jc[3], cgAlpha),
            nvgRGBA(jc[1], jc[2], jc[3], 0))
        nvgBeginPath(nvg)
        nvgRect(nvg, judgeX - centerGlowW, trackCY - centerGlowH,
            centerGlowW * 2, centerGlowH * 2)
        nvgFillPaint(nvg, cgPaint)
        nvgFill(nvg)
    end

    -- =============================================
    -- 6. 爆发粒子
    -- =============================================
    for _, p in ipairs(self.particles_) do
        local progress = p.age / p.life
        local alpha = math.floor(255 * (1 - smoothstep(progress)))
        local s = p.size * (1 - easeOutCubic(progress) * 0.5)
        nvgBeginPath(nvg)
        nvgCircle(nvg, p.x, p.y, s)
        nvgFillColor(nvg, nvgRGBA(p.r, p.g, p.b, alpha))
        nvgFill(nvg)
    end

    -- =============================================
    -- 7. 光环 + 几何粒子（Geometry Dash 风格）
    -- =============================================
    -- 7a. 光环：内层闪光 + 外层扩散环 + 柔光
    for _, h in ipairs(self.halos_) do
        local p = h.age / h.life
        local easeP = easeOutCubic(p)

        -- 外层扩散环（快速扩展，逐渐消失）
        local ringR = 6 + easeP * h.ringSpeed * h.life * 0.6
        local ringAlpha = math.floor(140 * (1 - smoothstep(p)))
        local sw = math.max(0.3, 2.5 * (1 - easeP))
        nvgBeginPath(nvg)
        nvgCircle(nvg, h.x, h.y, ringR)
        nvgStrokeColor(nvg, nvgRGBA(h.r, h.g, h.b, ringAlpha))
        nvgStrokeWidth(nvg, sw)
        nvgStroke(nvg)

        -- 内层闪光（短暂亮斑，前30%生命周期）
        if p < 0.30 then
            local flashP = 1 - (p / 0.30)
            local flashR = 4 + flashP * 8
            local flashA = math.floor(200 * flashP * flashP)
            local paint = nvgRadialGradient(nvg, h.x, h.y, 0, flashR,
                nvgRGBA(255, 255, 255, flashA),
                nvgRGBA(h.r, h.g, h.b, 0))
            nvgBeginPath(nvg)
            nvgCircle(nvg, h.x, h.y, flashR)
            nvgFillPaint(nvg, paint)
            nvgFill(nvg)
        end

        -- 柔光晕（更大范围的微弱辉光）
        if ringAlpha > 10 then
            local glowR2 = ringR * 1.4
            local glowPaint = nvgRadialGradient(nvg, h.x, h.y, ringR * 0.5, glowR2,
                nvgRGBA(h.r, h.g, h.b, math.floor(ringAlpha * 0.2)),
                nvgRGBA(h.r, h.g, h.b, 0))
            nvgBeginPath(nvg)
            nvgCircle(nvg, h.x, h.y, glowR2)
            nvgFillPaint(nvg, glowPaint)
            nvgFill(nvg)
        end
    end

    -- 7b. 几何粒子（三角/方块/菱形/六边形）
    for _, gp in ipairs(self.geoParticles_) do
        local p = gp.age / gp.life
        local alpha = math.floor(230 * (1 - smoothstep(p)))
        if alpha <= 0 then goto continue_geo end
        local s = gp.size * (1.0 - easeOutCubic(p) * 0.4)
        nvgSave(nvg)
        nvgTranslate(nvg, gp.x, gp.y)
        nvgRotate(nvg, gp.rot)
        nvgBeginPath(nvg)
        if gp.shape == 1 then
            -- 三角形 ▲
            nvgMoveTo(nvg, 0, -s)
            nvgLineTo(nvg, s * 0.866, s * 0.5)
            nvgLineTo(nvg, -s * 0.866, s * 0.5)
            nvgClosePath(nvg)
        elseif gp.shape == 2 then
            -- 方块 ■
            nvgRect(nvg, -s * 0.5, -s * 0.5, s, s)
        elseif gp.shape == 3 then
            -- 菱形 ◆
            nvgMoveTo(nvg, 0, -s)
            nvgLineTo(nvg, s * 0.7, 0)
            nvgLineTo(nvg, 0, s)
            nvgLineTo(nvg, -s * 0.7, 0)
            nvgClosePath(nvg)
        else
            -- 六边形 ⬡
            for hi = 0, 5 do
                local ang = hi * math.pi / 3
                local hx = math.cos(ang) * s * 0.6
                local hy = math.sin(ang) * s * 0.6
                if hi == 0 then nvgMoveTo(nvg, hx, hy)
                else nvgLineTo(nvg, hx, hy) end
            end
            nvgClosePath(nvg)
        end
        nvgFillColor(nvg, nvgRGBA(gp.r, gp.g, gp.b, alpha))
        nvgFill(nvg)
        nvgRestore(nvg)
        ::continue_geo::
    end

    -- =============================================
    -- 8. 连击显示（计时器控制，带淡出）
    -- =============================================
    if self.comboDisplayTimer_ > 0 and self.comboCount_ >= 2 then
        local comboX = l.x + 8
        local comboY = l.y + l.h - 84
        -- 最后0.5秒淡出
        local fadeAlpha = 1.0
        if self.comboDisplayTimer_ < 0.5 then
            fadeAlpha = self.comboDisplayTimer_ / 0.5
        end
        local baseAlpha = math.floor(220 * fadeAlpha)
        local bounceScale = 1.0
        if self.comboBounceTimer_ > 0 then
            local bt = self.comboBounceTimer_ / 0.15
            bounceScale = 1.0 + 0.3 * easeOutElastic(bt)
        end
        nvgSave(nvg)
        nvgTranslate(nvg, comboX, comboY)
        nvgScale(nvg, bounceScale, bounceScale)
        nvgFontFace(nvg, FSC.Get("battle.rhythm_combo").face)
        nvgFontSize(nvg, UI.Theme.FontSize(FSC.Get("battle.rhythm_combo").size))
        nvgTextAlign(nvg, NVG_ALIGN_LEFT + NVG_ALIGN_MIDDLE)
        nvgFillColor(nvg, nvgRGBA(255, 215, 0, baseAlpha))
        nvgText(nvg, 0, 0, self.comboCount_ .. " COMBO")
        nvgRestore(nvg)
    end

    -- =============================================
    -- 9. 小节/进度信息（练习模式隐藏）
    -- =============================================
    if rs.active and not self.practiceMode_ then
        local infoText = "M" .. rs.currentMeasure .. "/" .. rs.totalMeasures
            .. " H:" .. rs.hitCount .. " P:" .. rs.perfectCount
        nvgFontFace(nvg, FSC.Get("battle.rhythm_info").face)
        nvgFontSize(nvg, UI.Theme.FontSize(FSC.Get("battle.rhythm_info").size))
        nvgTextAlign(nvg, NVG_ALIGN_RIGHT + NVG_ALIGN_BOTTOM)
        nvgFillColor(nvg, nvgRGBA(C.playerWave[1], C.playerWave[2], C.playerWave[3], 120))
        nvgText(nvg, l.x + l.w - 8, l.y + l.h - 6, infoText)
    end

    -- =============================================
    -- 10. 判定文字爆炸特效（最上层）
    -- =============================================
    BattleTextFX.Render(nvg)

    nvgRestore(nvg)
end

return RhythmTrackV3
