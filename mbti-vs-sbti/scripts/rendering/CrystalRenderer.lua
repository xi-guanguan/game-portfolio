-- ============================================================================
-- CrystalRenderer.lua — 中央人格水晶渲染
-- 八角形发光体 + HP条 + 裂纹阶段 + 受伤闪红
-- ============================================================================

local UI = require("urhox-libs/UI")
local RC = require("rendering.RenderConfig")

local CR = {}

-- 内部状态
local hurtFlashTimer_ = 0  -- 受伤闪红计时器
local crystalTexHandle_ = 0  -- 水晶纹理句柄
local crystalTexLoaded_ = false
local globalShakeTimer_ = 0  -- P1-B3: 全局微震计时器

local elapsedTime_ = 0       -- 全局时间（用于脉冲动画）

-- P2-B: 冲击波状态
local shockwaveTimer_ = 0
-- P2-B: 治愈粒子池
local healParticles_ = {}
-- P2-B: 符文符号集（MBTI 维度 + 人格标记）
local RUNE_SYMBOLS = { "E", "I", "S", "N", "T", "F", "J", "P" }

--- 触发水晶受伤闪红 + 全局微震 + P2-B冲击波
function CR.triggerHurtFlash()
    hurtFlashTimer_ = RC.FX.CRYSTAL_FLASH_DUR
    globalShakeTimer_ = 0.15  -- P1-B3: 受击微震
    shockwaveTimer_ = RC.FX.SHOCKWAVE_DUR  -- P2-B: 冲击波
end

--- 重置状态
function CR.reset()
    hurtFlashTimer_ = 0
    globalShakeTimer_ = 0
    shockwaveTimer_ = 0
    healParticles_ = {}

    elapsedTime_ = 0
end

--- 获取全局震动偏移（供外部调用）
---@return number dx
---@return number dy
function CR.getShakeOffset()
    if globalShakeTimer_ > 0 then
        local intensity = globalShakeTimer_ / 0.15 * 2.0
        return (math.random() - 0.5) * intensity, (math.random() - 0.5) * intensity
    end
    return 0, 0
end

--- 更新计时器（每帧调用）
---@param dt number
function CR.update(dt)
    elapsedTime_ = elapsedTime_ + dt
    if hurtFlashTimer_ > 0 then
        hurtFlashTimer_ = hurtFlashTimer_ - dt
    end
    if globalShakeTimer_ > 0 then
        globalShakeTimer_ = globalShakeTimer_ - dt
    end
    -- P2-B: 冲击波倒计时
    if shockwaveTimer_ > 0 then
        shockwaveTimer_ = shockwaveTimer_ - dt
    end
    -- P2-B: 治愈粒子更新
    for i = #healParticles_, 1, -1 do
        local p = healParticles_[i]
        p.age = p.age + dt
        if p.age >= p.life then
            table.remove(healParticles_, i)
        else
            p.y = p.y - RC.FX.HEAL_PARTICLE_SPEED * dt
            p.x = p.x + math.sin(p.age * 3.0 + p.phase) * 0.4  -- 轻微横向摆动
        end
    end

end

-- ============================================================================
-- 绘制
-- ============================================================================

--- 确保水晶纹理已加载
---@param nvg NVGContextWrapper
local function ensureCrystalTex(nvg)
    if crystalTexLoaded_ then return end
    crystalTexLoaded_ = true
    local h = nvgCreateImage(nvg, "image/map/personality_crystal.png", 0)
    if h and h > 0 then
        crystalTexHandle_ = h
        print("[CrystalRenderer] Crystal texture loaded")
    else
        print("[CrystalRenderer] WARNING: Crystal texture not found, using fallback")
    end
end

--- 绘制水晶（调用前 nvg 已处于地图坐标空间）
---@param nvg NVGContextWrapper
---@param crystal table {x, y, hp, maxHp, radius}
function CR.draw(nvg, crystal)
    ensureCrystalTex(nvg)

    local cx = crystal.x
    local cy = crystal.y
    local r = RC.CRYSTAL.VISUAL_R
    local hpRatio = math.max(0, math.min(1, crystal.hp / crystal.maxHp))

    -- 受伤脉冲缩放：受伤瞬间微微膨胀再恢复
    local isHurt = hurtFlashTimer_ > 0
    local hurtScale = 1.0
    if isHurt then
        local ht = 1 - (hurtFlashTimer_ / RC.FX.CRYSTAL_FLASH_DUR)  -- 0→1
        hurtScale = 1.0 + 0.08 * (1 - ht * ht)  -- 先膨胀 8% 再回缩
    end

    nvgSave(nvg)
    nvgTranslate(nvg, cx, cy)
    nvgScale(nvg, hurtScale, hurtScale)

    -- ── P2-B: 低HP地面裂纹（最底层） ──
    if hpRatio < 0.5 and hpRatio > 0 then
        CR.drawGroundCracks(nvg, 0, 0, r, hpRatio)
    end

    -- ── P2-B: 旋转符文环（光环之下、水晶之上的底层装饰） ──
    CR.drawRuneRing(nvg, 0, 0, hpRatio)

    -- ── P1-C: 水晶光环回血范围指示 ──
    local healR = crystal.healRadius or 60
    local auraPulse = 0.5 + 0.5 * math.sin(elapsedTime_ * 1.2 * math.pi * 2)
    local auraAlpha = math.floor(12 + 18 * auraPulse)
    local auraPaint = nvgRadialGradient(nvg, 0, 0, healR * 0.4, healR,
        nvgRGBA(80, 255, 120, auraAlpha), nvgRGBA(80, 255, 120, 0))
    nvgBeginPath(nvg)
    nvgCircle(nvg, 0, 0, healR)
    nvgFillPaint(nvg, auraPaint)
    nvgFill(nvg)
    -- 光环边缘细线
    nvgBeginPath(nvg)
    nvgCircle(nvg, 0, 0, healR)
    nvgStrokeColor(nvg, nvgRGBA(100, 255, 140, math.floor(20 + 15 * auraPulse)))
    nvgStrokeWidth(nvg, 0.8)
    nvgStroke(nvg)

    -- ── P1-B2: 阶段状态颜色 ──
    local stageR, stageG, stageB, pulseSpeed
    if hpRatio > 0.7 then
        -- 金色祥和
        stageR, stageG, stageB = 180, 160, 255
        pulseSpeed = 1.0
    elseif hpRatio > 0.4 then
        -- 微裂纹，发光减弱，偏暖
        stageR, stageG, stageB = 220, 160, 120
        pulseSpeed = 1.5
    elseif hpRatio > 0.2 then
        -- 大裂纹，偏暖红，脉冲加速
        stageR, stageG, stageB = 240, 100, 60
        pulseSpeed = 2.5
    else
        -- 危险红色，心跳式脉冲
        stageR, stageG, stageB = 255, 40, 40
        pulseSpeed = 4.0
    end

    -- ── 外层光晕（阶段颜色） ──
    local glowR = r + 12
    local pulse = 0.5 + 0.5 * math.sin(elapsedTime_ * pulseSpeed * math.pi * 2)
    local glowAlpha = isHurt and 100 or math.floor(30 + 40 * pulse)
    local glowPaint = nvgRadialGradient(nvg, 0, 0, r * 0.5, glowR,
        nvgRGBA(stageR, stageG, stageB, glowAlpha), nvgRGBA(stageR, stageG, stageB, 0))
    nvgBeginPath(nvg)
    nvgCircle(nvg, 0, 0, glowR)
    nvgFillPaint(nvg, glowPaint)
    nvgFill(nvg)

    -- ── 水晶主体（纹理或八角形） ──
    local baseColor = isHurt and RC.CRYSTAL.COLOR_HURT or RC.CRYSTAL.COLOR_NORMAL

    if crystalTexHandle_ > 0 then
        -- 纹理水晶：用 personality_crystal.png
        local texSize = r * 2.2  -- 略大于视觉半径，留出边缘
        local imgPaint = nvgImagePattern(nvg, -texSize / 2, -texSize / 2,
            texSize, texSize, 0, crystalTexHandle_, 1.0)
        nvgBeginPath(nvg)
        nvgCircle(nvg, 0, 0, r * 1.05)  -- 圆形裁剪区
        nvgFillPaint(nvg, imgPaint)
        nvgFill(nvg)

        -- 受伤时叠加红色调
        if isHurt then
            nvgBeginPath(nvg)
            nvgCircle(nvg, 0, 0, r * 1.05)
            nvgFillColor(nvg, nvgRGBA(255, 40, 40, 100))
            nvgFill(nvg)
        end
    else
        -- fallback：八角形主体
        nvgBeginPath(nvg)
        local sides = 8
        for i = 0, sides - 1 do
            local angle = (i / sides) * math.pi * 2 - math.pi / 2
            local px = math.cos(angle) * r
            local py = math.sin(angle) * r
            if i == 0 then
                nvgMoveTo(nvg, px, py)
            else
                nvgLineTo(nvg, px, py)
            end
        end
        nvgClosePath(nvg)

        local gradPaint = nvgLinearGradient(nvg, 0, -r, 0, r,
            nvgRGBA(baseColor[1] + 40, baseColor[2] + 40, baseColor[3] + 60, baseColor[4]),
            nvgRGBA(baseColor[1] - 30, baseColor[2] - 30, baseColor[3], baseColor[4]))
        nvgFillPaint(nvg, gradPaint)
        nvgFill(nvg)

        nvgStrokeColor(nvg, nvgRGBA(180, 160, 255, 120))
        nvgStrokeWidth(nvg, 1.5)
        nvgStroke(nvg)
    end

    -- ── P2-B: 受击冲击波 ──
    if shockwaveTimer_ > 0 then
        CR.drawShockwave(nvg, 0, 0)
    end

    -- ── P2-B: 治愈粒子 ──
    CR.drawHealParticles(nvg, crystal)

    -- ── 裂纹（随 HP 下降增加） ──
    CR.drawCracks(nvg, 0, 0, r, hpRatio)

    -- ── 濒死颤抖指示（HP < 15%） ──
    if hpRatio > 0 and hpRatio < 0.15 then
        nvgBeginPath(nvg)
        nvgCircle(nvg, 0, 0, r + 4)
        nvgStrokeColor(nvg, nvgRGBA(255, 40, 40, 100))
        nvgStrokeWidth(nvg, 1)
        nvgStroke(nvg)
    end

    -- ── HP 条（水晶正上方） ──
    CR.drawHP(nvg, 0, 0, r, hpRatio, crystal.hp, crystal.maxHp)

    -- ── 攻击蓄力光晕（atkTimer 从 0 到 1.0 渐亮） ──
    local atkTimer = crystal.atkTimer or 0
    if atkTimer > 0 then
        local chargePct = math.min(1.0, atkTimer / 1.0)  -- 0→1 蓄力进度
        local chargeAlpha = math.floor(20 + 60 * chargePct)
        local chargeR = r * (1.0 + 0.15 * chargePct)
        local chargePaint = nvgRadialGradient(nvg, 0, 0, r * 0.3, chargeR,
            nvgRGBA(180, 220, 255, chargeAlpha), nvgRGBA(180, 220, 255, 0))
        nvgBeginPath(nvg)
        nvgCircle(nvg, 0, 0, chargeR)
        nvgFillPaint(nvg, chargePaint)
        nvgFill(nvg)
    end

    nvgRestore(nvg)  -- 恢复 translate + scale

    -- ── 攻击射线（水晶→目标，在地图坐标空间绘制） ──
    if crystal.atkTargetX and crystal.atkTargetY and atkTimer < 0.15 then
        -- 射击后0.15秒内显示射线闪光
        local fadeAlpha = math.floor(180 * (1.0 - atkTimer / 0.15))
        nvgSave(nvg)
        nvgStrokeColor(nvg, nvgRGBA(180, 220, 255, fadeAlpha))
        nvgStrokeWidth(nvg, 2.0)
        nvgLineCap(nvg, NVG_ROUND)
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, cx, cy)
        nvgLineTo(nvg, crystal.atkTargetX, crystal.atkTargetY)
        nvgStroke(nvg)
        -- 命中点闪光圆
        nvgBeginPath(nvg)
        nvgCircle(nvg, crystal.atkTargetX, crystal.atkTargetY, 4)
        nvgFillColor(nvg, nvgRGBA(200, 240, 255, fadeAlpha))
        nvgFill(nvg)
        nvgRestore(nvg)
    end
end

--- 绘制裂纹
---@param nvg NVGContextWrapper
---@param cx number
---@param cy number
---@param r number
---@param hpRatio number 0~1
function CR.drawCracks(nvg, cx, cy, r, hpRatio)
    local stages = RC.CRYSTAL.CRACK_STAGES  -- {0.75, 0.50, 0.25}

    nvgStrokeColor(nvg, nvgRGBA(60, 30, 30, 180))
    nvgStrokeWidth(nvg, 1.0)
    nvgLineCap(nvg, NVG_ROUND)
    nvgLineJoin(nvg, NVG_ROUND)

    -- 阶段1: HP < 75% — 一条裂纹
    if hpRatio < stages[1] then
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, cx - 4, cy - r * 0.3)
        nvgLineTo(nvg, cx + 2, cy)
        nvgLineTo(nvg, cx - 3, cy + r * 0.3)
        nvgStroke(nvg)
    end

    -- 阶段2: HP < 50% — 两条裂纹
    if hpRatio < stages[2] then
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, cx + r * 0.2, cy - r * 0.4)
        nvgLineTo(nvg, cx + r * 0.1, cy - r * 0.1)
        nvgLineTo(nvg, cx + r * 0.3, cy + r * 0.2)
        nvgStroke(nvg)
    end

    -- 阶段3: HP < 25% — 三条裂纹 + 变红
    if hpRatio < stages[3] then
        nvgStrokeColor(nvg, nvgRGBA(200, 40, 40, 200))
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, cx - r * 0.3, cy + r * 0.1)
        nvgLineTo(nvg, cx, cy + r * 0.05)
        nvgLineTo(nvg, cx + r * 0.1, cy + r * 0.4)
        nvgStroke(nvg)
    end
end

--- 绘制连续渐变 HP 条
---@param nvg NVGContextWrapper
---@param cx number 水晶中心 X
---@param cy number 水晶中心 Y
---@param r number 水晶半径
---@param hpRatio number
---@param hp number
---@param maxHp number
function CR.drawHP(nvg, cx, cy, r, hpRatio, hp, maxHp)
    local totalW = r * 2.4
    local barH = 8
    local barX = cx - totalW / 2
    local barY = cy - r - 18
    local fillW = totalW * math.max(0, math.min(1, hpRatio))

    -- 受伤闪红抖动
    local shakeX, shakeY = 0, 0
    if hurtFlashTimer_ > 0 then
        shakeX = (math.random() - 0.5) * 2
        shakeY = (math.random() - 0.5) * 1.5
    end

    -- 背景（深色底）
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, barX + shakeX, barY + shakeY, totalW, barH, 3)
    nvgFillColor(nvg, nvgRGBA(30, 20, 40, 180))
    nvgFill(nvg)

    -- 填充颜色（阶段渐变）
    if fillW > 0 then
        local fr, fg, fb
        if hpRatio > 0.5 then
            fr, fg, fb = 80, 200, 120       -- 绿色（健康）
        elseif hpRatio > 0.25 then
            -- 黄绿→橙 渐变
            local t = (hpRatio - 0.25) / 0.25
            fr = math.floor(240 - 160 * t)
            fg = math.floor(180 + 20 * t)
            fb = math.floor(60 + 60 * t)
        else
            fr, fg, fb = 240, 60, 60        -- 红色（危险）
        end

        -- 主填充
        nvgBeginPath(nvg)
        nvgRoundedRect(nvg, barX + shakeX, barY + shakeY, fillW, barH, 3)
        nvgFillColor(nvg, nvgRGBA(fr, fg, fb, 220))
        nvgFill(nvg)

        -- 顶部高光
        nvgBeginPath(nvg)
        nvgRoundedRect(nvg, barX + shakeX, barY + shakeY, fillW, barH * 0.4, 3)
        nvgFillColor(nvg, nvgRGBA(255, 255, 255, 50))
        nvgFill(nvg)

        -- 受伤闪红叠加
        if hurtFlashTimer_ > 0 then
            local flashAlpha = math.floor(120 * (hurtFlashTimer_ / RC.FX.CRYSTAL_FLASH_DUR))
            nvgBeginPath(nvg)
            nvgRoundedRect(nvg, barX + shakeX, barY + shakeY, fillW, barH, 3)
            nvgFillColor(nvg, nvgRGBA(255, 40, 40, flashAlpha))
            nvgFill(nvg)
        end
    end

    -- 外框
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, barX + shakeX, barY + shakeY, totalW, barH, 3)
    nvgStrokeColor(nvg, nvgRGBA(100, 80, 140, 120))
    nvgStrokeWidth(nvg, 0.8)
    nvgStroke(nvg)

    -- HP 文字
    nvgFontFace(nvg, UI.Theme.FontFace("sans", "normal"))
    nvgFontSize(nvg, UI.Theme.FontSize(9))
    nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_BOTTOM)
    nvgFillColor(nvg, nvgRGBA(255, 255, 255, 200))
    nvgText(nvg, cx, barY - 2,
        string.format("%.0f / %d", hp, maxHp))
end

--- P1-B3: 绘制低血量全屏红色晕影（在地图坐标外调用）
---@param nvg NVGContextWrapper
---@param screenW number
---@param screenH number
---@param hpRatio number
function CR.drawDangerVignette(nvg, screenW, screenH, hpRatio)
    if hpRatio > 0.2 or hpRatio <= 0 then return end
    -- 越低越红
    local intensity = (0.2 - hpRatio) / 0.2  -- 0→1
    local pulse = 0.5 + 0.5 * math.sin(elapsedTime_ * 4.0 * math.pi * 2)
    local alpha = math.floor((40 + 60 * pulse) * intensity)
    -- 四边渐变红色矩形
    local edgeW = screenW * 0.15
    -- 左
    nvgBeginPath(nvg)
    nvgRect(nvg, 0, 0, edgeW, screenH)
    nvgFillPaint(nvg, nvgLinearGradient(nvg, 0, 0, edgeW, 0,
        nvgRGBA(255, 0, 0, alpha), nvgRGBA(255, 0, 0, 0)))
    nvgFill(nvg)
    -- 右
    nvgBeginPath(nvg)
    nvgRect(nvg, screenW - edgeW, 0, edgeW, screenH)
    nvgFillPaint(nvg, nvgLinearGradient(nvg, screenW - edgeW, 0, screenW, 0,
        nvgRGBA(255, 0, 0, 0), nvgRGBA(255, 0, 0, alpha)))
    nvgFill(nvg)
    -- 上
    nvgBeginPath(nvg)
    nvgRect(nvg, 0, 0, screenW, edgeW)
    nvgFillPaint(nvg, nvgLinearGradient(nvg, 0, 0, 0, edgeW,
        nvgRGBA(255, 0, 0, alpha), nvgRGBA(255, 0, 0, 0)))
    nvgFill(nvg)
    -- 下
    nvgBeginPath(nvg)
    nvgRect(nvg, 0, screenH - edgeW, screenW, edgeW)
    nvgFillPaint(nvg, nvgLinearGradient(nvg, 0, screenH - edgeW, 0, screenH,
        nvgRGBA(255, 0, 0, 0), nvgRGBA(255, 0, 0, alpha)))
    nvgFill(nvg)
end

-- ============================================================================
-- P2-B: 水晶美化特效
-- ============================================================================

--- P2-B: 旋转符文环（MBTI维度字母绕水晶旋转）
---@param nvg NVGContextWrapper
---@param cx number
---@param cy number
---@param hpRatio number
function CR.drawRuneRing(nvg, cx, cy, hpRatio)
    local ringR = RC.FX.RUNE_RING_R
    local count = RC.FX.RUNE_COUNT
    local baseAngle = elapsedTime_ * RC.FX.RUNE_RING_SPEED * math.pi * 2
    -- 低HP时旋转加速
    local speedMult = hpRatio < 0.3 and 2.0 or 1.0
    local angle = baseAngle * speedMult

    -- 符文环底圈（半透明虚线圆）
    local ringAlpha = math.floor(RC.FX.RUNE_ALPHA * 0.3)
    nvgBeginPath(nvg)
    nvgCircle(nvg, cx, cy, ringR)
    nvgStrokeColor(nvg, nvgRGBA(180, 160, 255, ringAlpha))
    nvgStrokeWidth(nvg, 0.5)
    nvgStroke(nvg)

    -- 绘制每个符文字母
    nvgFontFace(nvg, "sans")
    nvgFontSize(nvg, RC.FX.RUNE_FONT_SIZE)
    nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)

    for i = 1, count do
        local a = angle + (i - 1) / count * math.pi * 2
        local rx = cx + math.cos(a) * ringR
        local ry = cy + math.sin(a) * ringR
        -- 每个符文有独立呼吸透明度
        local breathe = 0.6 + 0.4 * math.sin(elapsedTime_ * 1.5 + i * 0.8)
        local alpha = math.floor(RC.FX.RUNE_ALPHA * breathe)

        -- 符文发光底色
        nvgFillColor(nvg, nvgRGBA(160, 140, 255, math.floor(alpha * 0.3)))
        nvgText(nvg, rx + 0.5, ry + 0.5, RUNE_SYMBOLS[i])
        -- 符文主色
        nvgFillColor(nvg, nvgRGBA(200, 185, 255, alpha))
        nvgText(nvg, rx, ry, RUNE_SYMBOLS[i])
    end
end

--- P2-B: 受击径向冲击波
---@param nvg NVGContextWrapper
---@param cx number
---@param cy number
function CR.drawShockwave(nvg, cx, cy)
    local t = 1.0 - (shockwaveTimer_ / RC.FX.SHOCKWAVE_DUR)  -- 0→1
    local ease = 1 - (1 - t) * (1 - t)  -- easeOutQuad
    local maxR = RC.FX.SHOCKWAVE_R
    local r = maxR * ease
    local alpha = math.floor(180 * (1 - ease))

    -- 冲击波环（从中心向外扩散）
    nvgBeginPath(nvg)
    nvgCircle(nvg, cx, cy, r)
    nvgStrokeColor(nvg, nvgRGBA(255, 80, 60, alpha))
    nvgStrokeWidth(nvg, math.max(0.5, 3.0 * (1 - ease)))
    nvgStroke(nvg)

    -- 内层扩散辉光
    if t < 0.5 then
        local glowAlpha = math.floor(80 * (1 - t * 2))
        local glow = nvgRadialGradient(nvg, cx, cy, 0, r * 0.8,
            nvgRGBA(255, 100, 80, glowAlpha), nvgRGBA(255, 60, 40, 0))
        nvgBeginPath(nvg)
        nvgCircle(nvg, cx, cy, r * 0.8)
        nvgFillPaint(nvg, glow)
        nvgFill(nvg)
    end
end

--- P2-B: 治愈粒子（水晶正在治疗时生成绿色上升粒子）
---@param nvg NVGContextWrapper
---@param crystal table
function CR.drawHealParticles(nvg, crystal)
    -- 生成新粒子（光环始终存在，持续生成治愈粒子增添生命感）
    if crystal.hp > 0 then
        local need = RC.FX.HEAL_PARTICLE_COUNT - #healParticles_
        if need > 0 and math.random() < 0.15 then  -- 每帧15%概率补充（缓慢稳定）
            local spawnR = RC.CRYSTAL.VISUAL_R * 0.8
            local a = math.random() * math.pi * 2
            table.insert(healParticles_, {
                x = math.cos(a) * spawnR * math.random(),
                y = math.sin(a) * spawnR * math.random(),
                age = 0,
                life = RC.FX.HEAL_PARTICLE_DUR * (0.7 + math.random() * 0.6),
                phase = math.random() * math.pi * 2,
                size = 1.5 + math.random() * 1.5,
            })
        end
    end

    -- 绘制粒子
    for _, p in ipairs(healParticles_) do
        local t = p.age / p.life
        -- 先淡入再淡出
        local alpha
        if t < 0.2 then
            alpha = math.floor(200 * (t / 0.2))
        else
            alpha = math.floor(200 * (1 - (t - 0.2) / 0.8))
        end
        if alpha > 0 then
            -- 粒子发光
            local glow = nvgRadialGradient(nvg, p.x, p.y, 0, p.size * 2,
                nvgRGBA(100, 255, 140, alpha), nvgRGBA(80, 255, 120, 0))
            nvgBeginPath(nvg)
            nvgCircle(nvg, p.x, p.y, p.size * 2)
            nvgFillPaint(nvg, glow)
            nvgFill(nvg)
            -- 粒子核心
            nvgBeginPath(nvg)
            nvgCircle(nvg, p.x, p.y, p.size)
            nvgFillColor(nvg, nvgRGBA(150, 255, 180, alpha))
            nvgFill(nvg)
        end
    end
end

--- P2-B: 低HP地面裂纹（HP<50%时出现，越低越多越深）
---@param nvg NVGContextWrapper
---@param cx number
---@param cy number
---@param r number 水晶半径
---@param hpRatio number
function CR.drawGroundCracks(nvg, cx, cy, r, hpRatio)
    -- 裂纹强度: HP 50%→0% 对应 0→1
    local intensity = math.min(1, (0.5 - hpRatio) / 0.5)
    local maxR = RC.FX.GROUND_CRACK_R * intensity
    if maxR < 5 then return end

    local alpha = math.floor(60 + 140 * intensity)
    -- 用确定性伪随机生成裂纹路径（基于固定种子保证帧间稳定）
    local crackColor
    if hpRatio < 0.2 then
        crackColor = nvgRGBA(200, 40, 30, alpha)  -- 危险红
    else
        crackColor = nvgRGBA(80, 60, 50, alpha)   -- 暗褐色
    end

    nvgStrokeColor(nvg, crackColor)
    nvgStrokeWidth(nvg, math.max(0.5, 1.5 * intensity))
    nvgLineCap(nvg, NVG_ROUND)
    nvgLineJoin(nvg, NVG_ROUND)

    -- 生成 4-8 条径向裂纹（数量随强度增加）
    local crackCount = math.floor(4 + 4 * intensity)
    for i = 1, crackCount do
        -- 用 i 做确定性角度分布，避免每帧抖动
        local baseAngle = (i / crackCount) * math.pi * 2 + 0.3
        local len = maxR * (0.5 + 0.5 * ((i * 7 % 11) / 11))  -- 伪随机长度

        nvgBeginPath(nvg)
        -- 从水晶边缘开始
        local startDist = r * 0.6
        local sx = cx + math.cos(baseAngle) * startDist
        local sy = cy + math.sin(baseAngle) * startDist
        nvgMoveTo(nvg, sx, sy)

        -- 2-3段折线模拟锯齿裂纹
        local segs = 2 + (i % 2)
        for s = 1, segs do
            local segT = s / segs
            local jitterAngle = baseAngle + ((i * 3 + s * 5) % 7 - 3) * 0.15
            local dist = startDist + len * segT
            local jx = cx + math.cos(jitterAngle) * dist
            local jy = cy + math.sin(jitterAngle) * dist
            nvgLineTo(nvg, jx, jy)
        end
        nvgStroke(nvg)

        -- 分叉（部分裂纹有短分支）
        if i % 2 == 0 and intensity > 0.4 then
            local forkAngle = baseAngle + 0.4
            local forkDist = startDist + len * 0.5
            local fx = cx + math.cos(baseAngle) * forkDist
            local fy = cy + math.sin(baseAngle) * forkDist
            local fx2 = fx + math.cos(forkAngle) * len * 0.3
            local fy2 = fy + math.sin(forkAngle) * len * 0.3
            nvgBeginPath(nvg)
            nvgMoveTo(nvg, fx, fy)
            nvgLineTo(nvg, fx2, fy2)
            nvgStroke(nvg)
        end
    end
end

return CR
