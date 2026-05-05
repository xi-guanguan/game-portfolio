-- ============================================================================
-- TitleBackgroundWidget - 标题画面 NanoVG 动态背景
-- 浮动音符粒子 + 渐变背景 + 脉冲光环
-- ============================================================================

local UI = require("urhox-libs/UI")
local FSC = require("core.FontStyleConfig")

local TitleBackgroundWidget = UI.Widget:Extend("TitleBackgroundWidget")
FSC.Register("title.note_decor", "display", 35)

local NOTE_CHARS = { "\u{266A}", "\u{266B}", "\u{266C}", "\u{2669}", "\u{2606}" }

function TitleBackgroundWidget:Init(props)
    props = props or {}
    props.width = "100%"
    props.height = "100%"
    props.pointerEvents = "none"
    UI.Widget.Init(self, props)

    self.enabled_ = true
    self.globalAlpha_ = 1.0  -- NanoVG 全局透明度（0~1），用于淡入

    -- B1-1: 浮动音符粒子（层次感 + 脉冲同步）
    self.notes_ = {}
    for i = 1, 16 do
        local depth = math.random()  -- 0=远处(小暗慢) 1=近处(大亮快)
        self.notes_[i] = {
            x = math.random(),
            y = math.random(),
            vx = (math.random() - 0.5) * (0.008 + depth * 0.012),
            vy = -(0.006 + depth * 0.014),
            size = 8 + depth * 20,           -- 8~28px
            baseAlpha = 10 + depth * 30,     -- 近亮远暗
            alpha = 10 + depth * 30,
            char = NOTE_CHARS[math.random(1, #NOTE_CHARS)],
            rot = (math.random() - 0.5) * 0.6,
            rotSpeed = (math.random() - 0.5) * 0.3,
            gold = math.random() < 0.3,
            depth = depth,
            pulseOffset = math.random() * math.pi * 2,
        }
    end

    -- 脉冲光环相位
    self.pulsePhase_ = 0

    -- 星光粒子
    self.stars_ = {}
    for i = 1, 20 do
        self.stars_[i] = {
            x = math.random(),
            y = math.random(),
            size = 0.5 + math.random() * 1.5,
            phase = math.random() * math.pi * 2,
            speed = 0.5 + math.random() * 1.5,
        }
    end
end

function TitleBackgroundWidget:SetEnabled(enabled)
    self.enabled_ = enabled
end

function TitleBackgroundWidget:OnUpdate(dt)
    if not self.enabled_ then return end
    self.pulsePhase_ = self.pulsePhase_ + dt * 0.6

    -- 音符漂移 + B1-1 脉冲同步呼吸
    for _, n in ipairs(self.notes_) do
        n.x = n.x + n.vx * dt
        n.y = n.y + n.vy * dt
        n.rot = n.rot + n.rotSpeed * dt
        -- 脉冲同步：透明度随中心光环微弱呼吸
        local breathe = math.sin(self.pulsePhase_ * 2 + n.pulseOffset) * 0.15 + 1.0
        n.alpha = n.baseAlpha * breathe
        -- 超出顶部回到底部
        if n.y < -0.1 then
            n.y = 1.1
            n.x = math.random()
        end
        -- 左右环绕
        if n.x < -0.05 then n.x = 1.05 end
        if n.x > 1.05 then n.x = -0.05 end
    end

    -- 星光闪烁相位
    for _, s in ipairs(self.stars_) do
        s.phase = s.phase + s.speed * dt
    end
end

function TitleBackgroundWidget:Render(nvg)
    if not self.enabled_ then return end

    local l = self:GetAbsoluteLayout()
    local x, y, w, h = l.x, l.y, l.w, l.h

    nvgSave(nvg)
    if self.globalAlpha_ < 1.0 then
        nvgGlobalAlpha(nvg, self.globalAlpha_)
    end
    nvgIntersectScissor(nvg, x, y, w, h)

    -- 1. 背景由 TitleScreen 的 backgroundImage 提供，此处不再绘制不透明渐变
    --    仅叠加半透明粒子特效

    -- 2. 双层脉冲光环 (B1-2)
    local cx, cy = x + w * 0.5, y + h * 0.42
    local maxR = math.min(w, h) * 0.4
    -- 内层：紫色快速脉冲 (~1.2s 周期)
    local innerPulse = math.sin(self.pulsePhase_ * (math.pi * 2 / 1.2)) * 0.3 + 0.7
    local innerR = maxR * 0.6 * innerPulse
    local innerPaint = nvgRadialGradient(nvg, cx, cy, 0, innerR,
        nvgRGBA(120, 80, 200, math.floor(22 * innerPulse)),
        nvgRGBA(120, 80, 200, 0))
    nvgBeginPath(nvg)
    nvgCircle(nvg, cx, cy, innerR)
    nvgFillPaint(nvg, innerPaint)
    nvgFill(nvg)
    -- 外层：淡金色慢速脉冲 (~3s 周期)
    local outerPulse = math.sin(self.pulsePhase_ * (math.pi * 2 / 3.0)) * 0.25 + 0.75
    local outerR = maxR * outerPulse
    local outerPaint = nvgRadialGradient(nvg, cx, cy, innerR * 0.5, outerR,
        nvgRGBA(200, 180, 120, math.floor(12 * outerPulse)),
        nvgRGBA(200, 180, 120, 0))
    nvgBeginPath(nvg)
    nvgCircle(nvg, cx, cy, outerR)
    nvgFillPaint(nvg, outerPaint)
    nvgFill(nvg)

    -- 3. 星光粒子
    for _, s in ipairs(self.stars_) do
        local sa = math.sin(s.phase) * 0.5 + 0.5
        local alpha = math.floor(40 * sa)
        if alpha > 5 then
            local sx = x + s.x * w
            local sy = y + s.y * h
            local sz = s.size * (0.8 + sa * 0.4)
            nvgBeginPath(nvg)
            nvgCircle(nvg, sx, sy, sz)
            nvgFillColor(nvg, nvgRGBA(220, 200, 255, alpha))
            nvgFill(nvg)
        end
    end

    -- 4. 浮动音符粒子
    nvgFontFace(nvg, FSC.Get("title.note_decor").face)
    nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    for _, n in ipairs(self.notes_) do
        local nx = x + n.x * w
        local ny = y + n.y * h
        nvgSave(nvg)
        nvgTranslate(nvg, nx, ny)
        nvgRotate(nvg, n.rot)
        nvgFontSize(nvg, UI.Theme.FontSize(n.size))
        local r, g, b
        if n.gold then
            r, g, b = 255, 215, 120
        else
            r, g, b = 180, 140, 220
        end
        nvgFillColor(nvg, nvgRGBA(r, g, b, math.floor(n.alpha)))
        nvgText(nvg, 0, 0, n.char)
        nvgRestore(nvg)
    end

    -- 5. 底部舞台光晕
    local floorGlow = nvgLinearGradient(nvg, x, y + h * 0.85, x, y + h,
        nvgRGBA(80, 40, 160, 0),
        nvgRGBA(80, 40, 160, 25))
    nvgBeginPath(nvg)
    nvgRect(nvg, x, y + h * 0.85, w, h * 0.15)
    nvgFillPaint(nvg, floorGlow)
    nvgFill(nvg)

    -- 6. 底部五线谱装饰线（5条淡色水平线，暗示音乐主题）
    local staffY = y + h - 40
    local staffMargin = w * 0.1
    nvgStrokeWidth(nvg, 0.5)
    local staffColor = { 120, 80, 200 }
    for i = 0, 4 do
        local lineY = staffY + i * 4
        local lineAlpha = 10 + i * 3
        nvgStrokeColor(nvg, nvgRGBA(staffColor[1], staffColor[2], staffColor[3], lineAlpha))
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, x + staffMargin, lineY)
        nvgLineTo(nvg, x + w - staffMargin, lineY)
        nvgStroke(nvg)
    end

    -- 顶部聚光灯效果（两道倾斜的微弱光锥从上方洒下）
    local spotAlpha = 8
    local spotW1 = w * 0.15
    -- 左侧聚光灯
    local lSpotPaint = nvgLinearGradient(nvg, x + w * 0.25, y, x + w * 0.25, y + h * 0.5,
        nvgRGBA(255, 240, 200, spotAlpha), nvgRGBA(255, 240, 200, 0))
    nvgBeginPath(nvg)
    nvgMoveTo(nvg, x + w * 0.25 - spotW1 * 0.3, y)
    nvgLineTo(nvg, x + w * 0.25 + spotW1 * 0.3, y)
    nvgLineTo(nvg, x + w * 0.25 + spotW1, y + h * 0.5)
    nvgLineTo(nvg, x + w * 0.25 - spotW1, y + h * 0.5)
    nvgClosePath(nvg)
    nvgFillPaint(nvg, lSpotPaint)
    nvgFill(nvg)
    -- 右侧聚光灯
    local rSpotPaint = nvgLinearGradient(nvg, x + w * 0.75, y, x + w * 0.75, y + h * 0.5,
        nvgRGBA(255, 240, 200, spotAlpha), nvgRGBA(255, 240, 200, 0))
    nvgBeginPath(nvg)
    nvgMoveTo(nvg, x + w * 0.75 - spotW1 * 0.3, y)
    nvgLineTo(nvg, x + w * 0.75 + spotW1 * 0.3, y)
    nvgLineTo(nvg, x + w * 0.75 + spotW1, y + h * 0.5)
    nvgLineTo(nvg, x + w * 0.75 - spotW1, y + h * 0.5)
    nvgClosePath(nvg)
    nvgFillPaint(nvg, rSpotPaint)
    nvgFill(nvg)

    nvgRestore(nvg)
end

return TitleBackgroundWidget

