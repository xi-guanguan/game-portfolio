-- ============================================================================
-- StageBackgroundWidget - 舞台背景特效 (NanoVG)
-- 渐变天空 + 舞台地板 + 聚光灯呼吸 + 飘浮粒子
-- 支持 SetIntensity() 响应战斗强度
-- ============================================================================

local UI = require("urhox-libs/UI")

local StageBackgroundWidget = UI.Widget:Extend("StageBackgroundWidget")

-- ============================================================================
-- Init
-- ============================================================================
function StageBackgroundWidget:Init(props)
    props = props or {}
    props.width = props.width or "100%"
    props.height = props.height or "100%"
    props.pointerEvents = "none"
    UI.Widget.Init(self, props)

    self.enabled_ = true
    -- 是否有背景图（有图时渐变背景改为半透明叠加，不覆盖图片）
    self.hasBgImage_ = props.hasBgImage or false

    -- 聚光灯呼吸相位
    self.spotlightPhase_ = 0

    -- 强度控制 (0~1): 影响聚光灯亮度、粒子速度/数量、背景色调
    self.intensity_ = 0.3
    self.targetIntensity_ = 0.3

    -- 节拍脉冲相位 (高强度时出现节拍同步脉冲)
    self.pulsePhase_ = 0
    -- B2-2: 金色命中闪光计时
    self.goldFlashTimer_ = 0

    -- 段落驱动视觉 (intro/verse/chorus/bridge/outro)
    self.segmentLabel_ = nil      -- 当前段落名
    self.segmentTint_ = nil       -- 段落色调覆盖 {r,g,b}
    self.segmentTintAlpha_ = 0    -- 色调透明度
    self.outroWarning_ = false    -- outro 警告状态
    self.outroFlashPhase_ = 0     -- outro 红色闪烁相位

    -- 飘浮粒子 (12 个，比之前多)
    self.particles_ = {}
    for i = 1, 12 do
        self.particles_[i] = {
            x = math.random(),
            y = math.random(),
            vx = (math.random() - 0.5) * 0.02,
            vy = (math.random() - 0.5) * 0.015 - 0.005,
            baseSize = 1 + math.random() * 2,
            size = 1 + math.random() * 2,
            baseAlpha = 20 + math.random() * 20,
            alpha = 20 + math.random() * 20,
            gold = math.random() < 0.3,
        }
    end
end

-- ============================================================================
-- SetIntensity (外部调用)
-- ============================================================================

--- 设置舞台强度 (0=平静, 0.5=战斗, 0.8=跟拍, 1.0=高潮)
---@param level number 0~1
function StageBackgroundWidget:SetIntensity(level)
    self.targetIntensity_ = math.max(0, math.min(1, level))
end

--- B2-2: 命中时触发金色脉冲闪光 (0.1s)
function StageBackgroundWidget:FlashGold()
    self.goldFlashTimer_ = 0.1
end

function StageBackgroundWidget:SetEnabled(enabled)
    self.enabled_ = enabled
end

--- 设置当前段落（由 BattleScreen 每帧传入）
--- intro=暗色稀疏, verse=正常, chorus=最亮密集, bridge=过渡, outro=暗红警告
---@param label string|nil 段落名 (intro/verse/chorus/bridge/outro)
function StageBackgroundWidget:SetSegment(label)
    if label == self.segmentLabel_ then return end
    self.segmentLabel_ = label

    -- 段落只控制色调覆盖和 outro 警告，不覆盖 targetIntensity_
    -- （强度由外部 SetIntensity 控制：miss=0.5, combo=0.8+, 拍4=1.0）
    if label == "intro" then
        self.segmentTint_ = nil
        self.outroWarning_ = false
    elseif label == "verse" then
        self.segmentTint_ = nil
        self.outroWarning_ = false
    elseif label == "chorus" then
        self.segmentTint_ = { 255, 220, 130 }  -- 金色高潮
        self.segmentTintAlpha_ = 0
        self.outroWarning_ = false
    elseif label == "bridge" then
        self.segmentTint_ = nil
        self.outroWarning_ = false
    elseif label == "outro" then
        self.segmentTint_ = { 200, 50, 50 }    -- 暗红警告
        self.segmentTintAlpha_ = 0
        self.outroWarning_ = true
        self.outroFlashPhase_ = 0
    end
end

-- ============================================================================
-- OnUpdate
-- ============================================================================
function StageBackgroundWidget:OnUpdate(dt)
    if not self.enabled_ then return end
    -- 强度平滑过渡
    local diff = self.targetIntensity_ - self.intensity_
    self.intensity_ = self.intensity_ + diff * dt * 4

    -- 聚光灯呼吸（频率随强度加快）
    local breatheSpeed = 0.8 + self.intensity_ * 1.5
    self.spotlightPhase_ = self.spotlightPhase_ + dt * breatheSpeed

    -- 脉冲相位 (B2-2: BPM=75 同步, 周期=0.8s)
    local bpmPeriod = 0.8  -- 60/75
    self.pulsePhase_ = self.pulsePhase_ + dt * (math.pi * 2 / bpmPeriod)

    -- B2-2: 金色闪光衰减
    if self.goldFlashTimer_ > 0 then
        self.goldFlashTimer_ = self.goldFlashTimer_ - dt
    end

    -- 段落色调渐变
    if self.segmentTint_ then
        self.segmentTintAlpha_ = math.min(1, self.segmentTintAlpha_ + dt * 2)
    else
        self.segmentTintAlpha_ = math.max(0, self.segmentTintAlpha_ - dt * 3)
    end
    -- outro 红色闪烁
    if self.outroWarning_ then
        self.outroFlashPhase_ = self.outroFlashPhase_ + dt * math.pi * 3
    end

    -- 粒子漂移（速度随强度增大）
    local speedMul = 1 + self.intensity_ * 2
    for _, p in ipairs(self.particles_) do
        p.x = p.x + p.vx * dt * speedMul
        p.y = p.y + p.vy * dt * speedMul
        -- 超出边界则回绕
        if p.x < -0.05 then p.x = 1.05 end
        if p.x > 1.05 then p.x = -0.05 end
        if p.y < -0.05 then p.y = 1.05 end
        if p.y > 1.05 then p.y = -0.05 end
        -- 粒子大小和透明度随强度变化
        p.size = p.baseSize * (1 + self.intensity_ * 0.8)
        p.alpha = p.baseAlpha * (1 + self.intensity_ * 1.5)
    end
end

-- ============================================================================
-- Render
-- ============================================================================
function StageBackgroundWidget:Render(nvg)
    if not self.enabled_ then return end

    local l = self:GetAbsoluteLayout()
    local x, y, w, h = l.x, l.y, l.w, l.h
    local intensity = self.intensity_

    nvgSave(nvg)
    nvgIntersectScissor(nvg, x, y, w, h)

    -- =============================================
    -- 1. 渐变背景 (有背景图时为半透明暗色叠加，无图时为不透明深紫)
    -- =============================================
    local bgBright = math.floor(intensity * 15)
    if self.hasBgImage_ then
        -- 半透明暗色叠加：低强度时较暗（烘托氛围），高强度时变亮（露出更多背景）
        local overlayAlpha = math.floor(120 - intensity * 40)
        local bgPaint = nvgLinearGradient(nvg, x, y, x, y + h,
            nvgRGBA(15, 10, 30, overlayAlpha),
            nvgRGBA(25, 18, 45, overlayAlpha + 20))
        nvgBeginPath(nvg)
        nvgRect(nvg, x, y, w, h)
        nvgFillPaint(nvg, bgPaint)
        nvgFill(nvg)
    else
        local bgPaint = nvgLinearGradient(nvg, x, y, x, y + h,
            nvgRGBA(25 + bgBright, 15 + bgBright, 45 + bgBright * 2, 255),
            nvgRGBA(45 + bgBright, 30 + bgBright, 70 + bgBright * 2, 255))
        nvgBeginPath(nvg)
        nvgRect(nvg, x, y, w, h)
        nvgFillPaint(nvg, bgPaint)
        nvgFill(nvg)
    end

    -- =============================================
    -- 1.5 高强度时的节拍脉冲光晕
    -- =============================================
    if intensity > 0.5 then
        local pulseAlpha = math.floor((intensity - 0.5) * 2 * 20 * (0.5 + 0.5 * math.sin(self.pulsePhase_)))
        -- B2-2: 命中时脉冲变金色
        local pr, pg, pb = 212, 165, 255
        if self.goldFlashTimer_ > 0 then
            local gf = math.min(1, self.goldFlashTimer_ / 0.1)
            pr = math.floor(212 + (255 - 212) * gf)
            pg = math.floor(165 + (220 - 165) * gf)
            pb = math.floor(255 + (80 - 255) * gf)
            pulseAlpha = math.floor(math.max(pulseAlpha, 25 * gf))
        end
        local pulsePaint = nvgRadialGradient(nvg,
            x + w * 0.5, y + h * 0.4,
            0, w * 0.6,
            nvgRGBA(pr, pg, pb, pulseAlpha),
            nvgRGBA(pr, pg, pb, 0))
        nvgBeginPath(nvg)
        nvgRect(nvg, x, y, w, h)
        nvgFillPaint(nvg, pulsePaint)
        nvgFill(nvg)
    end

    -- =============================================
    -- 2. 舞台地板 (底部 18%)
    -- =============================================
    local floorH = h * 0.18
    local floorY = y + h - floorH

    local floorBright = math.floor(intensity * 20)
    if self.hasBgImage_ then
        -- 有背景图：半透明暗色地板，不遮挡背景图
        local floorAlpha = math.floor(100 + intensity * 30)
        local floorPaint = nvgLinearGradient(nvg, x, floorY, x, y + h,
            nvgRGBA(20 + floorBright, 15 + floorBright, 40 + floorBright, floorAlpha),
            nvgRGBA(15 + floorBright, 10 + floorBright, 30 + floorBright, floorAlpha + 30))
        nvgBeginPath(nvg)
        nvgRect(nvg, x, floorY, w, floorH)
        nvgFillPaint(nvg, floorPaint)
        nvgFill(nvg)
    else
        local floorPaint = nvgLinearGradient(nvg, x, floorY, x, y + h,
            nvgRGBA(50 + floorBright, 35 + floorBright, 80 + floorBright, 255),
            nvgRGBA(35 + floorBright, 25 + floorBright, 55 + floorBright, 255))
        nvgBeginPath(nvg)
        nvgRect(nvg, x, floorY, w, floorH)
        nvgFillPaint(nvg, floorPaint)
        nvgFill(nvg)
    end

    -- 地板上沿分隔线（强度越高越亮）
    local lineAlpha = math.floor(40 + intensity * 80)
    nvgBeginPath(nvg)
    nvgMoveTo(nvg, x, floorY)
    nvgLineTo(nvg, x + w, floorY)
    nvgStrokeColor(nvg, nvgRGBA(180, 120, 255, lineAlpha))
    nvgStrokeWidth(nvg, 1 + intensity)
    nvgStroke(nvg)

    -- =============================================
    -- 3. 聚光灯 (2+1 束，强度影响亮度和宽度)
    -- =============================================
    local breathe = math.sin(self.spotlightPhase_) * 0.3 + 0.7

    for _, spotX in ipairs({ 0.25, 0.75 }) do
        local cx = x + w * spotX
        local topW = 30 + intensity * 15
        local botW = 120 + breathe * 30 + intensity * 40
        local spotAlpha = math.floor((14 + intensity * 20) * breathe)

        -- 高强度时聚光灯带色
        local sr, sg, sb = 220, 200, 255
        if intensity > 0.6 then
            sr = math.floor(220 + (255 - 220) * (intensity - 0.6) * 2.5)
            sg = math.floor(200 - (200 - 165) * (intensity - 0.6) * 2.5)
        end

        local spotPaint = nvgLinearGradient(nvg, cx, y, cx, floorY,
            nvgRGBA(sr, sg, sb, spotAlpha),
            nvgRGBA(sr, sg, sb, 0))
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, cx - topW, y)
        nvgLineTo(nvg, cx + topW, y)
        nvgLineTo(nvg, cx + botW, floorY)
        nvgLineTo(nvg, cx - botW, floorY)
        nvgClosePath(nvg)
        nvgFillPaint(nvg, spotPaint)
        nvgFill(nvg)

        -- B2-1: 地板反射高光线（跟随聚光灯）
        local reflectAlpha = math.floor((20 + intensity * 40) * breathe)
        local reflectW = botW * 0.6
        local reflectPaint = nvgLinearGradient(nvg,
            cx - reflectW, floorY + 2,
            cx + reflectW, floorY + 2,
            nvgRGBA(sr, sg, sb, 0),
            nvgRGBA(sr, sg, sb, reflectAlpha))
        nvgBeginPath(nvg)
        nvgRect(nvg, cx - reflectW, floorY + 1, reflectW, 3)
        nvgFillPaint(nvg, reflectPaint)
        nvgFill(nvg)
        local reflectPaint2 = nvgLinearGradient(nvg,
            cx, floorY + 2,
            cx + reflectW, floorY + 2,
            nvgRGBA(sr, sg, sb, reflectAlpha),
            nvgRGBA(sr, sg, sb, 0))
        nvgBeginPath(nvg)
        nvgRect(nvg, cx, floorY + 1, reflectW, 3)
        nvgFillPaint(nvg, reflectPaint2)
        nvgFill(nvg)
    end

    -- B2-1: 第三束中央聚光灯（仅在 intensity > 0.7 时出现）
    if intensity > 0.7 then
        local centerCx = x + w * 0.5
        local centerAlpha = math.floor((intensity - 0.7) * 3.33 * 18 * breathe)
        local cTopW = 25 + intensity * 10
        local cBotW = 100 + breathe * 25
        local csr, csg, csb = 255, 200, 240  -- 暖粉
        local centerPaint = nvgLinearGradient(nvg, centerCx, y, centerCx, floorY,
            nvgRGBA(csr, csg, csb, centerAlpha),
            nvgRGBA(csr, csg, csb, 0))
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, centerCx - cTopW, y)
        nvgLineTo(nvg, centerCx + cTopW, y)
        nvgLineTo(nvg, centerCx + cBotW, floorY)
        nvgLineTo(nvg, centerCx - cBotW, floorY)
        nvgClosePath(nvg)
        nvgFillPaint(nvg, centerPaint)
        nvgFill(nvg)
    end

    -- =============================================
    -- 4. 飘浮粒子（圆形填充）
    -- =============================================
    for _, p in ipairs(self.particles_) do
        local px = x + p.x * w
        local py = y + p.y * h
        local pa = math.floor(math.min(255, p.alpha))

        local r, g, b
        if p.gold then
            r, g, b = 255, 215, 150
        else
            r, g, b = 180, 150, 220
        end
        nvgBeginPath(nvg)
        nvgCircle(nvg, px, py, p.size)
        nvgFillColor(nvg, nvgRGBA(r, g, b, pa))
        nvgFill(nvg)

        -- 高强度时粒子带光晕
        if intensity > 0.6 and p.size > 2 then
            nvgBeginPath(nvg)
            nvgCircle(nvg, px, py, p.size * 2.5)
            nvgFillColor(nvg, nvgRGBA(r, g, b, math.floor(math.min(30, p.alpha * 0.3))))
            nvgFill(nvg)
        end
    end

    -- =============================================
    -- 5. 段落色调覆盖 (chorus金色/outro暗红)
    -- =============================================
    if self.segmentTintAlpha_ > 0.01 then
        local tint = self.segmentTint_ or { 200, 50, 50 }
        local tintA = self.segmentTintAlpha_
        -- outro 闪烁效果
        if self.outroWarning_ then
            local flash = math.sin(self.outroFlashPhase_) * 0.5 + 0.5
            tintA = tintA * (0.4 + flash * 0.6)
        end
        local alpha = math.floor(tintA * 25)  -- 淡色覆盖，不要太重
        if alpha > 0 then
            nvgBeginPath(nvg)
            nvgRect(nvg, x, y, w, h)
            nvgFillColor(nvg, nvgRGBA(tint[1], tint[2], tint[3], alpha))
            nvgFill(nvg)
        end
    end

    nvgRestore(nvg)
end

return StageBackgroundWidget

