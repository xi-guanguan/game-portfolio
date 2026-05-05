-- ============================================================================
-- BattleHUD.lua — NanoVG 绘制的战斗 HUD 覆盖层
-- 波次标题 / 水晶HP / 击杀数 / 提示文本
-- 直接在 NanoVG 渲染层绘制，不走 UI 系统
-- ============================================================================

local UI = require("urhox-libs/UI")
local RC = require("rendering.RenderConfig")
local MA = require("rendering.MechanismAdapter")

local HUD = {}

-- ============================================================================
-- 内部状态
-- ============================================================================
local waveAnim_ = { timer = 0, text = "", active = false }
local toast_ = { timer = 0, text = "", duration = 0 }

-- ============================================================================
-- 公共 API
-- ============================================================================

--- 触发波次标题动画（"第 N 波"大字闪现）
---@param wave number
function HUD.showWaveBanner(wave)
    waveAnim_.text = string.format("— 第 %d 波 —", wave)
    waveAnim_.timer = 0
    waveAnim_.active = true
end

--- 显示一条提示文字（1~3秒后自动消失）
---@param text string
---@param duration number|nil 秒，默认2
function HUD.showToast(text, duration)
    toast_.text = text
    toast_.timer = 0
    toast_.duration = duration or 2.0
end

--- 更新计时器
---@param dt number
function HUD.update(dt)
    if waveAnim_.active then
        waveAnim_.timer = waveAnim_.timer + dt
        if waveAnim_.timer > 2.0 then
            waveAnim_.active = false
        end
    end
    if toast_.timer < toast_.duration then
        toast_.timer = toast_.timer + dt
    end
end

--- 重置
function HUD.reset()
    waveAnim_.active = false
    toast_.timer = toast_.duration
end

-- ============================================================================
-- 绘制（在屏幕坐标空间，NanoVG frame 内调用）
-- ============================================================================

--- 绘制整个 HUD 层
---@param nvg NVGContextWrapper
---@param screenW number 逻辑屏幕宽
---@param screenH number 逻辑屏幕高
function HUD.draw(nvg, screenW, screenH)
    HUD.drawTopBar(nvg, screenW)
    HUD.drawWaveBanner(nvg, screenW, screenH)
    HUD.drawToast(nvg, screenW, screenH)
end

-- ============================================================================
-- 顶部信息条：波次 | 水晶HP | 击杀数
-- ============================================================================

---@param nvg NVGContextWrapper
---@param screenW number
function HUD.drawTopBar(nvg, screenW)
    local barH = RC.LAYOUT.HUD_H
    local padX = RC.LAYOUT.PADDING
    local crystal = MA.getCrystal()
    local wave = MA.getCurrentWave()
    local pAlive, eAlive = MA.getAliveCount()

    -- 面板色（暖灰色板）
    local bg = RC.COLORS.PANEL_BG
    local border = RC.COLORS.PANEL_BORDER

    nvgSave(nvg)

    -- 半透明暖灰背景渐变（顶部深→底部透明）
    local bgPaint = nvgLinearGradient(nvg, 0, 0, 0, barH,
        nvgRGBA(bg[1], bg[2], bg[3], 210),
        nvgRGBA(bg[1], bg[2], bg[3], 0))
    nvgBeginPath(nvg)
    nvgRect(nvg, 0, 0, screenW, barH)
    nvgFillPaint(nvg, bgPaint)
    nvgFill(nvg)

    -- 底部分隔线（暖灰调）
    nvgBeginPath(nvg)
    nvgMoveTo(nvg, 0, barH - 0.5)
    nvgLineTo(nvg, screenW, barH - 0.5)
    nvgStrokeColor(nvg, nvgRGBA(border[1], border[2], border[3], 40))
    nvgStrokeWidth(nvg, 0.5)
    nvgStroke(nvg)

    local fontFace = UI.Theme.FontFace("sans", "normal")
    local cy = barH / 2

    -- ── 左侧：波次号 ──
    nvgFontFace(nvg, fontFace)
    nvgFontSize(nvg, UI.Theme.FontSize(14))
    nvgTextAlign(nvg, NVG_ALIGN_LEFT + NVG_ALIGN_MIDDLE)
    local gc = RC.COLORS.TEXT_GOLD
    nvgFillColor(nvg, nvgRGBA(gc[1], gc[2], gc[3], gc[4]))
    nvgText(nvg, padX, cy, string.format("WAVE %d", wave))

    -- ── 中间：水晶HP条 ──
    local hpBarW = math.min(120, screenW * 0.28)
    local hpBarH = 8
    local hpX = (screenW - hpBarW) / 2
    local hpY = cy - hpBarH / 2
    local hpRatio = math.max(0, math.min(1, crystal.hp / crystal.maxHp))

    -- HP条背景（暖灰深色圆角）
    local hpBg = RC.COLORS.HP_BG
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, hpX, hpY, hpBarW, hpBarH, 4)
    nvgFillColor(nvg, nvgRGBA(hpBg[1], hpBg[2], hpBg[3], hpBg[4]))
    nvgFill(nvg)

    -- HP条填充（渐变色）
    if hpRatio > 0 then
        local fr, fg, fb
        if hpRatio > 0.5 then
            fr, fg, fb = 60, 200, 140
        elseif hpRatio > 0.25 then
            fr, fg, fb = 240, 180, 60
        else
            fr, fg, fb = 240, 60, 60
        end
        local hpFillPaint = nvgLinearGradient(nvg,
            hpX, hpY, hpX + hpBarW * hpRatio, hpY,
            nvgRGBA(fr + 40, fg + 20, fb, 255),
            nvgRGBA(fr, fg, fb, 200))
        nvgBeginPath(nvg)
        nvgRoundedRect(nvg, hpX, hpY, hpBarW * hpRatio, hpBarH, 4)
        nvgFillPaint(nvg, hpFillPaint)
        nvgFill(nvg)
    end

    -- HP 条边框（暖灰调）
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, hpX, hpY, hpBarW, hpBarH, 4)
    nvgStrokeColor(nvg, nvgRGBA(border[1], border[2], border[3], 60))
    nvgStrokeWidth(nvg, 0.5)
    nvgStroke(nvg)

    -- 水晶图标（小八角）
    local iconR = 5
    local iconX = hpX - iconR - 6
    local iconY = cy
    nvgBeginPath(nvg)
    for i = 0, 7 do
        local a = (i / 8) * math.pi * 2 - math.pi / 2
        local px = iconX + math.cos(a) * iconR
        local py = iconY + math.sin(a) * iconR
        if i == 0 then nvgMoveTo(nvg, px, py) else nvgLineTo(nvg, px, py) end
    end
    nvgClosePath(nvg)
    local cc = RC.CRYSTAL.COLOR_NORMAL
    nvgFillColor(nvg, nvgRGBA(cc[1], cc[2], cc[3], 200))
    nvgFill(nvg)

    -- ── HP条右侧：兵力计数（从右上角移至HP条右边，避开TapTap安全区）──
    nvgFontSize(nvg, UI.Theme.FontSize(11))
    nvgTextAlign(nvg, NVG_ALIGN_LEFT + NVG_ALIGN_MIDDLE)
    local countX = hpX + hpBarW + 10
    nvgFillColor(nvg, nvgRGBA(80, 220, 120, 220))
    nvgText(nvg, countX, cy - 1, string.format("%d⚔%d", pAlive, eAlive))

    nvgRestore(nvg)
end

-- ============================================================================
-- 波次标题横幅（大字闪现 + 淡出）
-- ============================================================================

---@param nvg NVGContextWrapper
---@param screenW number
---@param screenH number
function HUD.drawWaveBanner(nvg, screenW, screenH)
    if not waveAnim_.active then return end

    local t = waveAnim_.timer
    local alpha, scale
    if t < 0.3 then
        alpha = math.floor(255 * (t / 0.3))
        scale = 1.0 + 0.3 * (1 - t / 0.3)
    elseif t < 1.2 then
        alpha = 255
        scale = 1.0
    else
        local fadeT = (t - 1.2) / 0.8
        alpha = math.floor(255 * (1 - fadeT))
        scale = 1.0
    end
    if alpha <= 0 then return end

    nvgSave(nvg)
    local cx = screenW / 2
    local cy = screenH * 0.3

    nvgTranslate(nvg, cx, cy)
    nvgScale(nvg, scale, scale)

    -- 文字阴影
    nvgFontFace(nvg, UI.Theme.FontFace("sans", "normal"))
    nvgFontSize(nvg, UI.Theme.FontSize(32))
    nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    nvgFillColor(nvg, nvgRGBA(0, 0, 0, math.floor(alpha * 0.5)))
    nvgText(nvg, 2, 2, waveAnim_.text)

    -- 金色文字
    nvgFillColor(nvg, nvgRGBA(255, 220, 80, alpha))
    nvgText(nvg, 0, 0, waveAnim_.text)

    nvgRestore(nvg)
end

-- ============================================================================
-- 提示文字（底部中央，自动消失）
-- ============================================================================

---@param nvg NVGContextWrapper
---@param screenW number
---@param screenH number
function HUD.drawToast(nvg, screenW, screenH)
    if toast_.timer >= toast_.duration then return end

    local t = toast_.timer / toast_.duration
    local alpha
    if t < 0.1 then
        alpha = math.floor(255 * (t / 0.1))
    elseif t > 0.75 then
        alpha = math.floor(255 * (1 - (t - 0.75) / 0.25))
    else
        alpha = 255
    end
    if alpha <= 0 then return end

    nvgSave(nvg)

    local cx = screenW / 2
    local cy = screenH * 0.8

    -- 背景胶囊（暖灰色调）
    local bg = RC.COLORS.PANEL_BG
    nvgFontFace(nvg, UI.Theme.FontFace("sans", "normal"))
    nvgFontSize(nvg, UI.Theme.FontSize(13))
    nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)

    local bounds = {}
    nvgTextBounds(nvg, cx, cy, toast_.text, nil, bounds)
    local tw = (bounds[3] or cx + 40) - (bounds[1] or cx - 40)
    local padX = 16
    local padY = 6
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, cx - tw / 2 - padX, cy - padY - 7, tw + padX * 2, 14 + padY * 2, 10)
    nvgFillColor(nvg, nvgRGBA(bg[1], bg[2], bg[3], math.floor(alpha * 0.75)))
    nvgFill(nvg)

    -- 文字（暖白色调）
    local tc = RC.COLORS.TEXT_WHITE
    nvgFillColor(nvg, nvgRGBA(tc[1], tc[2], tc[3], alpha))
    nvgText(nvg, cx, cy, toast_.text)

    nvgRestore(nvg)
end

return HUD
