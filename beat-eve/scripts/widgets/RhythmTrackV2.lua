-- ============================================================================
-- RhythmTrackV2 - 无限滚动律动条
-- BGM 驱动：拍点从右向左流动，经过判定线（20%位置）
-- 与 RhythmEngineV2 配合使用
-- ============================================================================

local UI = require("urhox-libs/UI")
local RhythmEngineV2 = require("battle.RhythmEngineV2")
local SIEngine = require("battle.SkillInstrumentEngine")
local AudioManager = require("core.AudioManager")

local RhythmTrackV2 = UI.Widget:Extend("RhythmTrackV2")

-- ============================================================================
-- 颜色
-- ============================================================================
-- 经典紫色调
local C_CLASSIC = {
    accent      = { 212, 165, 255 },
    accentDim   = { 140, 100, 180 },
    beatPending = { 80, 70, 100 },
    beatHit     = { 100, 220, 100 },
    beatPerfect = { 255, 215, 0 },
    beatMiss    = { 255, 68, 68 },
    trackBg     = { 20, 12, 40 },
    judgeLine    = { 212, 165, 255 },
    red         = { 255, 68, 68 },
    choiceIdle  = { 255, 200, 80 },
    choiceHit   = { 255, 215, 0 },
    measureLine = { 100, 80, 140 },
}

--- 当前色板
local function GetC()
    return C_CLASSIC
end

-- C 变量在运行时指向当前色板
local C = C_CLASSIC

-- ============================================================================
-- 布局常量
-- ============================================================================
local JUDGE_LINE_FRAC = 0.20   -- 判定线位于轨道 20% 处
local LOOK_AHEAD = 3.0         -- 提前显示 3 秒
local LOOK_BEHIND = 0.8        -- 保留已过 0.8 秒
local TRACK_PAD = 30           -- 左右留白
local TRACK_H = 8              -- 轨道高度
local BEAT_R = 14              -- 拍点半径
local CURSOR_H = 36            -- 判定线高度
local CURSOR_W = 3             -- 判定线宽度

-- ============================================================================
-- 缓动函数
-- ============================================================================
local function easeOutCubic(t)
    t = 1 - t
    return 1 - t * t * t
end

local function easeOutBack(t)
    local c1 = 1.70158
    local c3 = c1 + 1
    return 1 + c3 * (t - 1) ^ 3 + c1 * (t - 1) ^ 2
end

local function easeOutElastic(t)
    if t <= 0 then return 0 end
    if t >= 1 then return 1 end
    return math.pow(2, -10 * t) * math.sin((t * 10 - 0.75) * (2 * math.pi / 3)) + 1
end

local function smoothstep(t)
    t = math.max(0, math.min(1, t))
    return t * t * (3 - 2 * t)
end

-- ============================================================================
-- Init
-- ============================================================================
function RhythmTrackV2:Init(props)
    props = props or {}
    props.width = props.width or "100%"
    props.height = props.height or 110
    UI.Widget.Init(self, props)
    self.enabled_ = true

    -- 回调
    self.onHit_ = props.onHit
    self.onMiss_ = props.onMiss

    -- 前奏小节数（这些小节只显示小节线，不显示拍点）
    self.prepMeasures_ = props.prepMeasures or 0

    -- 粒子系统
    self.particles_ = {}
    self.trailParticles_ = {}

    -- 环形扩散波
    self.rings_ = {}

    -- 碎片
    self.fragments_ = {}
    -- 裂纹
    self.cracks_ = {}

    -- 连击
    self.comboCount_ = 0
    self.comboBounceTimer_ = 0
    self.lastDisplayedCombo_ = 0

    -- 充能弧旋转
    self.chargeArcPhase_ = 0

    -- 判定线闪烁
    self.judgeFlashTimer_ = 0
    self.judgeFlashColor_ = nil

    -- 已通知的 miss 拍（避免重复通知）
    self.notifiedMiss_ = {}

    -- 波纹
    self.ripplePhase_ = 0
    self.rippleAmp_ = 0.3
    self.rippleTargetAmp_ = 0.3
end

-- ============================================================================
-- SetEnabled / Reset
-- ============================================================================
function RhythmTrackV2:SetEnabled(enabled)
    self.enabled_ = enabled
end

function RhythmTrackV2:Reset()
    self.particles_ = {}
    self.trailParticles_ = {}
    self.rings_ = {}
    self.fragments_ = {}
    self.cracks_ = {}
    -- combo 跨回合保留（仅 miss 时清零），不在此处重置
    self.comboBounceTimer_ = 0
    self.judgeFlashTimer_ = 0
    self.notifiedMiss_ = {}
    -- 波纹幅度根据当前 combo 恢复，而非重置到默认值
    local baseAmp = 0.3 + self.comboCount_ * 0.05
    self.rippleAmp_ = baseAmp
    self.rippleTargetAmp_ = baseAmp
end

-- ============================================================================
-- 坐标转换：BGM 时间戳 → 屏幕 X
-- ============================================================================
local function TimeToX(timestamp, bgmTime, trackX, trackW)
    -- 判定线对应 bgmTime，在 trackX + JUDGE_LINE_FRAC * trackW 处
    -- 未来的拍在右边，过去的拍在左边
    local judgeX = trackX + JUDGE_LINE_FRAC * trackW
    local timeRange = LOOK_AHEAD + LOOK_BEHIND
    local pixelsPerSecond = trackW / timeRange
    local dt = timestamp - bgmTime
    return judgeX + dt * pixelsPerSecond
end

-- ============================================================================
-- OnUpdate
-- ============================================================================
function RhythmTrackV2:OnUpdate(dt)
    if not self.enabled_ then return end

    local rs = RhythmEngineV2.GetState()

    -- 充能弧旋转
    self.chargeArcPhase_ = self.chargeArcPhase_ + dt * 5

    -- 波纹相位
    if rs.active then
        local bpm = RhythmEngineV2.GetBPM()
        if bpm > 0 then
            self.ripplePhase_ = self.ripplePhase_ + dt * (bpm / 60) * math.pi * 2
        end
    end

    -- 波纹振幅衰减（使用 smoothstep 加权的指数衰减，更柔和）
    local ampDiff = self.rippleTargetAmp_ - self.rippleAmp_
    local ampLerpSpeed = ampDiff > 0 and 8 or 4  -- 增幅快，衰减慢
    self.rippleAmp_ = self.rippleAmp_ + ampDiff * (1 - math.exp(-ampLerpSpeed * dt))

    -- 判定线闪烁衰减
    if self.judgeFlashTimer_ > 0 then
        self.judgeFlashTimer_ = self.judgeFlashTimer_ - dt
    end

    -- COMBO 弹跳衰减
    if self.comboBounceTimer_ > 0 then
        self.comboBounceTimer_ = self.comboBounceTimer_ - dt
    end

    -- 检测 miss（通过 beatStates 变化通知）
    if rs.active and rs.beatStates then
        for i = 1, rs.measureBeatCount do
            if rs.beatStates[i] == "miss" and not self.notifiedMiss_[i] then
                self.notifiedMiss_[i] = true
                self.comboCount_ = 0
                self.judgeFlashTimer_ = 0.2
                self.judgeFlashColor_ = C.red
                self.rippleTargetAmp_ = 0.05
                if self.onMiss_ then self.onMiss_(i) end

            end
        end
    end

    -- 更新环形扩散波
    for i = #self.rings_, 1, -1 do
        local ring = self.rings_[i]
        ring.age = ring.age + dt
        if ring.age >= ring.life then
            table.remove(self.rings_, i)
        else
            ring.radius = ring.radius + ring.speed * dt
        end
    end

    -- 更新拖尾粒子
    for i = #self.trailParticles_, 1, -1 do
        local p = self.trailParticles_[i]
        p.age = p.age + dt
        if p.age >= p.life then
            table.remove(self.trailParticles_, i)
        else
            p.y = p.y + p.vy * dt
        end
    end

    -- 更新爆发粒子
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

    -- 更新碎片
    for i = #self.fragments_, 1, -1 do
        local f = self.fragments_[i]
        f.age = f.age + dt
        if f.age >= f.life then
            table.remove(self.fragments_, i)
        else
            f.x = f.x + f.vx * dt
            f.y = f.y + f.vy * dt
            f.vy = f.vy + 200 * dt
            f.rot = f.rot + f.rotSpeed * dt
        end
    end

    -- 更新裂纹
    for i = #self.cracks_, 1, -1 do
        local c = self.cracks_[i]
        c.age = c.age + dt
        if c.age >= c.life then
            table.remove(self.cracks_, i)
        end
    end


end

-- ============================================================================
-- 命中通知（BattleScreenV2 调用）
-- ============================================================================
function RhythmTrackV2:NotifyHit(beatIndex, isPerfect)
    if isPerfect then
        self.comboCount_ = self.comboCount_ + 1
        self.comboBounceTimer_ = 0.15
        self.lastDisplayedCombo_ = self.comboCount_
    end

    self.rippleTargetAmp_ = 0.8 + self.comboCount_ * 0.05
    self.rippleAmp_ = 0.6 + self.comboCount_ * 0.05

    -- 判定线闪烁（绿/金）
    self.judgeFlashTimer_ = 0.15
    self.judgeFlashColor_ = isPerfect and C.beatPerfect or C.beatHit

    -- 在判定线位置生成粒子
    local l = self:GetAbsoluteLayout()
    local trackW = l.w - TRACK_PAD * 2
    local trackX = l.x + TRACK_PAD
    local trackCY = l.y + l.h * 0.5
    local judgeX = trackX + JUDGE_LINE_FRAC * trackW

    -- 颜色
    local pr, pg, pb = C.accent[1], C.accent[2], C.accent[3]
    if self.comboCount_ >= 3 then
        pr, pg, pb = 255, 220, 120
    elseif self.comboCount_ >= 2 then
        pr, pg, pb = 255, 200, 180
    end

    -- 爆发粒子（轻量化：减少数量防止高BPM卡顿）
    local particleCount = math.min(4 + self.comboCount_, 8)
    for _ = 1, particleCount do
        local speed = 160 + self.comboCount_ * 15
        table.insert(self.particles_, {
            x = judgeX, y = trackCY,
            vx = (math.random() - 0.5) * speed,
            vy = (math.random() - 0.5) * (speed * 0.75) - 40,
            life = 0.25 + math.random() * 0.2, age = 0,
            size = 2 + math.random() * 3 + self.comboCount_ * 0.3,
            r = pr, g = pg, b = pb,
        })
    end
    -- 粒子上限（防止高BPM累积）
    while #self.particles_ > 20 do table.remove(self.particles_, 1) end

    -- 环形扩散波（最多2个）
    local ringCount = self.comboCount_ >= 2 and 2 or 1
    for ri = 1, ringCount do
        table.insert(self.rings_, {
            x = judgeX, y = trackCY,
            radius = 8 + (ri - 1) * 4,
            speed = 100 + self.comboCount_ * 20 - (ri - 1) * 30,
            life = 0.35 + (ri - 1) * 0.08, age = 0,
            r = pr, g = pg, b = pb,
        })
    end
    while #self.rings_ > 6 do table.remove(self.rings_, 1) end

    -- 碎片（轻量化）
    self:SpawnFragments(judgeX, trackCY, pr, pg, pb)


end

-- ============================================================================
-- 碎片 / 裂纹
-- ============================================================================
function RhythmTrackV2:SpawnFragments(cx, cy, r, g, b)
    local count = 3 + math.random(0, 2)
    for i = 1, count do
        local angle = (i / count) * math.pi * 2 + (math.random() - 0.5) * 0.4
        local speed = 100 + math.random() * 100
        table.insert(self.fragments_, {
            x = cx, y = cy,
            vx = math.cos(angle) * speed,
            vy = math.sin(angle) * speed - 40,
            rot = math.random() * math.pi * 2,
            rotSpeed = (math.random() - 0.5) * 14,
            size = 2.5 + math.random() * 3,
            life = 0.3 + math.random() * 0.2, age = 0,
            r = r, g = g, b = b,
        })
    end
    while #self.fragments_ > 12 do table.remove(self.fragments_, 1) end
end



-- ============================================================================
-- Render
-- ============================================================================
function RhythmTrackV2:Render(nvg)
    if not self.enabled_ then return end

    -- 每帧更新主题色板
    C = GetC()

    local l = self:GetAbsoluteLayout()
    local rs = RhythmEngineV2.GetState()
    local bgmTime = rs.bgmTime or AudioManager.GetBGMTime()

    local trackW = l.w - TRACK_PAD * 2
    local trackX = l.x + TRACK_PAD
    local trackCY = l.y + l.h * 0.5
    local trackY = trackCY - TRACK_H / 2
    local judgeX = trackX + JUDGE_LINE_FRAC * trackW

    nvgSave(nvg)
    nvgIntersectScissor(nvg, l.x, l.y, l.w, l.h)

    -- =============================================
    -- 1. 轨道背景
    -- =============================================
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, trackX, trackY, trackW, TRACK_H, TRACK_H / 2)
    nvgFillColor(nvg, nvgRGBA(C.trackBg[1], C.trackBg[2], C.trackBg[3], 200))
    nvgFill(nvg)

    -- 判定线左侧渐变光晕
    local glowW = 50
    local gr, gg, gb = C.accent[1], C.accent[2], C.accent[3]
    local glowAlpha = 40
    if self.comboCount_ >= 4 then
        gr, gg, gb, glowAlpha = 255, 220, 80, 70
    elseif self.comboCount_ >= 3 then
        gr, gg, gb, glowAlpha = 255, 180, 80, 55
    elseif self.comboCount_ >= 2 then
        gr, gg, gb, glowAlpha = 255, 160, 120, 45
    end
    local glowPaint = nvgLinearGradient(nvg,
        judgeX - glowW, trackCY, judgeX, trackCY,
        nvgRGBA(gr, gg, gb, 0), nvgRGBA(gr, gg, gb, glowAlpha))
    nvgBeginPath(nvg)
    nvgRect(nvg, judgeX - glowW, trackY - 6, glowW, TRACK_H + 12)
    nvgFillPaint(nvg, glowPaint)
    nvgFill(nvg)

    -- =============================================
    -- 2. 波纹（沿轨道）
    -- =============================================
    if rs.active then
        local amp = self.rippleAmp_ * 6
        local segments = 40
        local segW = trackW / segments

        local wr, wg, wb, wa
        if self.comboCount_ >= 4 then
            wr, wg, wb, wa = 255, 220, 80, 80
        elseif self.comboCount_ >= 3 then
            wr, wg, wb, wa = 255, 180, 80, 60
        elseif self.comboCount_ >= 2 then
            wr, wg, wb, wa = 255, 160, 120, 45
        else
            wr, wg, wb, wa = C.accent[1], C.accent[2], C.accent[3], 30
        end

        nvgBeginPath(nvg)
        nvgMoveTo(nvg, trackX, trackCY)
        for s = 1, segments do
            local sx = trackX + s * segW
            local phase = self.ripplePhase_ + (s / segments) * math.pi * 4
            local sy = trackCY + math.sin(phase) * amp
            nvgLineTo(nvg, sx, sy)
        end
        nvgStrokeColor(nvg, nvgRGBA(wr, wg, wb, wa))
        nvgStrokeWidth(nvg, self.comboCount_ >= 3 and 3 or 2)
        nvgStroke(nvg)
    end

    -- =============================================
    -- 3. 拍点渲染（无限滚动）
    -- =============================================
    local visibleBeats = RhythmEngineV2.GetVisibleBeats(LOOK_AHEAD, LOOK_BEHIND)

    for _, beat in ipairs(visibleBeats) do
        local bx = TimeToX(beat.timestamp, bgmTime, trackX, trackW)
        local by = trackCY

        -- 前奏小节：不渲染拍点（只保留小节线在后面渲染）
        if beat.measureNum and beat.measureNum <= self.prepMeasures_ then
            goto continue_beat
        end

        -- 跳过超出轨道范围的拍
        if bx >= trackX - BEAT_R and bx <= trackX + trackW + BEAT_R then
            local isChoice = beat.isChoice
            local st = beat.state
            local bgColor, borderColor, labelAlpha
            local scale = 1.0

            if st == "perfect" then
                bgColor = C.beatPerfect
                borderColor = C.beatPerfect
                labelAlpha = 255
            elseif st == "hit" then
                bgColor = isChoice and C.choiceHit or C.beatHit
                borderColor = isChoice and C.choiceHit or C.beatHit
                labelAlpha = 255
            elseif st == "miss" then
                bgColor = C.beatMiss
                borderColor = C.beatMiss
                labelAlpha = 180
            else
                -- pending
                if isChoice then
                    bgColor = C.choiceIdle
                    borderColor = C.choiceIdle
                    labelAlpha = 100
                else
                    bgColor = C.beatPending
                    borderColor = C.accentDim
                    labelAlpha = 120
                end

                -- 接近判定线时高亮（使用缓动曲线，更有弹性）
                local dist = math.abs(bx - judgeX)
                if dist < 30 then
                    local proximity = 1.0 - dist / 30
                    scale = 1.0 + easeOutBack(proximity) * 0.3
                    labelAlpha = math.floor(120 + 135 * smoothstep(proximity))
                    if isChoice then
                        bgColor = { 255, 220, 100 }
                        borderColor = { 255, 220, 100 }
                    else
                        bgColor = { 68, 255, 68 }
                        borderColor = { 68, 255, 68 }
                    end
                end
            end

            local r = BEAT_R * scale

            -- 已判定拍：缩小 + 半透明（已过判定线，使用缓动曲线平滑淡出）
            if st ~= "pending" and bx < judgeX then
                local rawFrac = math.max(0, 1.0 - (judgeX - bx) / (JUDGE_LINE_FRAC * trackW))
                local fadeFrac = easeOutCubic(rawFrac)
                r = BEAT_R * (0.4 + fadeFrac * 0.6)
                labelAlpha = math.floor(labelAlpha * fadeFrac * fadeFrac)
            end

            -- PERFECT 区可视化（接近判定线的 pending 跟拍拍）
            if st == "pending" and not isChoice and SIEngine.ShouldShowPerfectEffects() then
                local dist = math.abs(bx - judgeX)
                if dist < 40 then
                    local perfectR = r * 0.55
                    local perfectAlpha = dist < 20 and 180 or 50
                    local arcCount = 4
                    local arcGap = math.pi * 2 / arcCount
                    local arcLen = arcGap * 0.6
                    local phase = self.chargeArcPhase_ * 0.8
                    for a = 0, arcCount - 1 do
                        local startAngle = phase + a * arcGap
                        nvgBeginPath(nvg)
                        nvgArc(nvg, bx, by, perfectR, startAngle, startAngle + arcLen, NVG_CW)
                        nvgStrokeColor(nvg, nvgRGBA(255, 215, 0, perfectAlpha))
                        nvgStrokeWidth(nvg, 1.5)
                        nvgStroke(nvg)
                    end
                end
            end

            -- 接近判定线的 pending 拍：旋转充能弧
            if st == "pending" and math.abs(bx - judgeX) < 20 then
                nvgBeginPath(nvg)
                nvgCircle(nvg, bx, by, r + 6)
                nvgFillColor(nvg, nvgRGBA(bgColor[1], bgColor[2], bgColor[3], 40))
                nvgFill(nvg)

                local arcR = r + 5
                local arcLen2 = math.pi * 0.55
                local arcPhase = self.chargeArcPhase_
                nvgBeginPath(nvg)
                nvgArc(nvg, bx, by, arcR, arcPhase, arcPhase + arcLen2, NVG_CW)
                nvgStrokeColor(nvg, nvgRGBA(bgColor[1], bgColor[2], bgColor[3], 200))
                nvgStrokeWidth(nvg, 2.5)
                nvgStroke(nvg)
                nvgBeginPath(nvg)
                nvgArc(nvg, bx, by, arcR, arcPhase + math.pi, arcPhase + math.pi + arcLen2, NVG_CW)
                nvgStrokeColor(nvg, nvgRGBA(bgColor[1], bgColor[2], bgColor[3], 140))
                nvgStrokeWidth(nvg, 2)
                nvgStroke(nvg)
            end

            -- 拍点形状
            if isChoice then
                -- 菱形
                nvgBeginPath(nvg)
                nvgMoveTo(nvg, bx, by - r)
                nvgLineTo(nvg, bx + r, by)
                nvgLineTo(nvg, bx, by + r)
                nvgLineTo(nvg, bx - r, by)
                nvgClosePath(nvg)
                nvgFillColor(nvg, nvgRGBA(bgColor[1], bgColor[2], bgColor[3], 60))
                nvgFill(nvg)
                nvgStrokeColor(nvg, nvgRGBA(borderColor[1], borderColor[2], borderColor[3], 200))
                nvgStrokeWidth(nvg, 2.5)
                nvgStroke(nvg)
            else
                -- 圆形
                nvgBeginPath(nvg)
                nvgCircle(nvg, bx, by, r)
                nvgFillColor(nvg, nvgRGBA(bgColor[1], bgColor[2], bgColor[3], 60))
                nvgFill(nvg)
                nvgStrokeColor(nvg, nvgRGBA(borderColor[1], borderColor[2], borderColor[3], 200))
                nvgStrokeWidth(nvg, 2.5)
                nvgStroke(nvg)
            end

            -- 小节内位置标签
            local beatLabel = isChoice and "?" or tostring(beat.position)
            if labelAlpha > 10 then
                nvgFontFace(nvg, "sans")
                nvgFontSize(nvg, UI.Theme.FontSize(isChoice and 14 or 12))
                nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
                nvgFillColor(nvg, nvgRGBA(255, 255, 255, labelAlpha))
                nvgText(nvg, bx, by, beatLabel)
            end
        end
        ::continue_beat::
    end

    -- =============================================
    -- 4. 小节分割线（downbeat position=1）
    -- =============================================
    for _, beat in ipairs(visibleBeats) do
        if beat.position == 1 then
            local bx = TimeToX(beat.timestamp, bgmTime, trackX, trackW)
            if bx >= trackX and bx <= trackX + trackW then
                nvgBeginPath(nvg)
                nvgMoveTo(nvg, bx, trackCY - 20)
                nvgLineTo(nvg, bx, trackCY + 20)
                nvgStrokeColor(nvg, nvgRGBA(C.measureLine[1], C.measureLine[2], C.measureLine[3], 60))
                nvgStrokeWidth(nvg, 1)
                nvgStroke(nvg)
            end
        end
    end

    -- =============================================
    -- 5. 判定线
    -- =============================================
    do
        local jc = C.judgeLine
        local ja = 220
        local glowRadius = 14
        if self.judgeFlashTimer_ > 0 and self.judgeFlashColor_ then
            local flashProgress = easeOutCubic(self.judgeFlashTimer_ / 0.2)
            jc = self.judgeFlashColor_
            ja = math.floor(220 + 35 * flashProgress)
            glowRadius = 14 + 6 * flashProgress
        end

        -- 光晕（带脉冲）
        nvgBeginPath(nvg)
        nvgCircle(nvg, judgeX, trackCY, glowRadius)
        nvgFillColor(nvg, nvgRGBA(jc[1], jc[2], jc[3], 50))
        nvgFill(nvg)

        -- 主体
        nvgBeginPath(nvg)
        nvgRoundedRect(nvg, judgeX - CURSOR_W / 2, trackCY - CURSOR_H / 2,
            CURSOR_W, CURSOR_H, CURSOR_W / 2)
        nvgFillColor(nvg, nvgRGBA(jc[1], jc[2], jc[3], ja))
        nvgFill(nvg)

        -- 三角箭头（顶部）
        local arrowSize = 5
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, judgeX, trackCY - CURSOR_H / 2 - arrowSize - 2)
        nvgLineTo(nvg, judgeX - arrowSize, trackCY - CURSOR_H / 2 - 2)
        nvgLineTo(nvg, judgeX + arrowSize, trackCY - CURSOR_H / 2 - 2)
        nvgClosePath(nvg)
        nvgFillColor(nvg, nvgRGBA(jc[1], jc[2], jc[3], ja))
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
    -- 7. 环形扩散波
    -- =============================================
    for _, ring in ipairs(self.rings_) do
        local progress = ring.age / ring.life
        local alpha = math.floor(180 * (1 - smoothstep(progress)))
        local strokeW = math.max(0.5, 2.5 * (1 - easeOutCubic(progress)))
        nvgBeginPath(nvg)
        nvgCircle(nvg, ring.x, ring.y, ring.radius)
        nvgStrokeColor(nvg, nvgRGBA(ring.r, ring.g, ring.b, alpha))
        nvgStrokeWidth(nvg, strokeW)
        nvgStroke(nvg)
    end

    -- =============================================
    -- 7.5 碎片
    -- =============================================
    for _, f in ipairs(self.fragments_) do
        local progress = f.age / f.life
        local alpha = math.floor(220 * (1 - smoothstep(progress)))
        local s = f.size * (1 - easeOutCubic(progress) * 0.3)
        nvgSave(nvg)
        nvgTranslate(nvg, f.x, f.y)
        nvgRotate(nvg, f.rot)
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, -s * 0.5, -s)
        nvgLineTo(nvg, s * 0.6, 0)
        nvgLineTo(nvg, -s * 0.3, s * 0.7)
        nvgClosePath(nvg)
        nvgFillColor(nvg, nvgRGBA(f.r, f.g, f.b, alpha))
        nvgFill(nvg)
        nvgRestore(nvg)
    end

    -- =============================================
    -- 7.6 裂纹
    -- =============================================
    for _, c in ipairs(self.cracks_) do
        local progress = c.age / c.life
        local alpha = math.floor(200 * (1 - smoothstep(progress)))
        local sw = math.max(0.5, 1.8 * (1 - easeOutCubic(progress) * 0.5))
        local ex = c.x + math.cos(c.angle) * c.length
        local ey = c.y + math.sin(c.angle) * c.length
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, c.x, c.y)
        nvgLineTo(nvg, ex, ey)
        nvgStrokeColor(nvg, nvgRGBA(255, 68, 68, alpha))
        nvgStrokeWidth(nvg, sw)
        nvgStroke(nvg)
        -- 分支
        local bsx = c.x + math.cos(c.angle) * c.length * c.branchStart
        local bsy = c.y + math.sin(c.angle) * c.length * c.branchStart
        local bex = bsx + math.cos(c.branchAngle) * c.branchLen
        local bey = bsy + math.sin(c.branchAngle) * c.branchLen
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, bsx, bsy)
        nvgLineTo(nvg, bex, bey)
        nvgStrokeColor(nvg, nvgRGBA(255, 68, 68, math.floor(alpha * 0.7)))
        nvgStrokeWidth(nvg, math.max(0.3, sw * 0.6))
        nvgStroke(nvg)
    end



    -- =============================================
    -- 8. 连击显示
    -- =============================================
    if self.comboCount_ >= 2 then
        local comboX = l.x + 8
        local comboY = l.y + 12
        local cr, cg, cb = C.accent[1], C.accent[2], C.accent[3]
        if self.comboCount_ >= 4 then
            cr, cg, cb = 255, 220, 80
        elseif self.comboCount_ >= 3 then
            cr, cg, cb = 255, 200, 150
        end
        local bounceScale = 1.0
        if self.comboBounceTimer_ > 0 then
            local bt = self.comboBounceTimer_ / 0.15
            bounceScale = 1.0 + 0.3 * easeOutElastic(bt)
        end
        nvgSave(nvg)
        nvgTranslate(nvg, comboX, comboY)
        nvgScale(nvg, bounceScale, bounceScale)
        nvgFontFace(nvg, "impact")
        nvgFontSize(nvg, UI.Theme.FontSize(14))
        nvgTextAlign(nvg, NVG_ALIGN_LEFT + NVG_ALIGN_MIDDLE)
        nvgFillColor(nvg, nvgRGBA(cr, cg, cb, 220))
        nvgText(nvg, 0, 0, self.comboCount_ .. " COMBO")
        nvgRestore(nvg)
    end

    -- =============================================
    -- 9. 小节/进度信息
    -- =============================================
    if rs.active then
        local infoText = "M" .. rs.currentMeasure .. "/" .. rs.totalMeasures
            .. " H:" .. rs.hitCount .. " P:" .. rs.perfectCount
        nvgFontFace(nvg, "sans")
        nvgFontSize(nvg, UI.Theme.FontSize(10))
        nvgTextAlign(nvg, NVG_ALIGN_RIGHT + NVG_ALIGN_TOP)
        nvgFillColor(nvg, nvgRGBA(C.accent[1], C.accent[2], C.accent[3], 150))
        nvgText(nvg, l.x + l.w - 8, l.y + 4, infoText)
    end

    nvgRestore(nvg)
end

return RhythmTrackV2

