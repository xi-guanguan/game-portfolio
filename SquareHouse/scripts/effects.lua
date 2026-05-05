-- ============================================================================
-- 《方格屋》特效模块 v2 — NanoVG 粒子渲染 + 多类型视觉反馈
-- ============================================================================

local UI = require("urhox-libs/UI")

local Effects = {}

-- ============================================================================
-- 缓动函数
-- ============================================================================

local function easeOutQuad(t) return 1 - (1 - t) * (1 - t) end
local function easeOutCubic(t) return 1 - (1 - t) ^ 3 end
local function easeOutBack(t)
    local c = 1.70158
    return 1 + (c + 1) * (t - 1) ^ 3 + c * (t - 1) ^ 2
end
local function easeOutElastic(t)
    if t == 0 or t == 1 then return t end
    return 2 ^ (-10 * t) * math.sin((t * 10 - 0.75) * (2 * math.pi) / 3) + 1
end

-- ============================================================================
-- 状态
-- ============================================================================

Effects.particles = {}    -- 活跃粒子
Effects.ripples = {}      -- 涟漪（扩展环）
Effects.flashCells = {}   -- 格子闪光
Effects.sparkles = {}     -- 持续闪烁星星

-- 屏幕震动
Effects.shake = {
    intensity = 0, duration = 0, timer = 0,
    offsetX = 0, offsetY = 0,
}

-- NanoVG context
local nvgCtx_ = nil
local inited_ = false
local renderCount_ = 0

-- 纹理句柄（NanoVG image）
local imgSparkle_ = -1
local imgGlow_ = -1
local imgCheck_ = -1

-- ============================================================================
-- 初始化
-- ============================================================================

function Effects.Init()
    if inited_ then return true end

    nvgCtx_ = nvgCreate(1)
    if not nvgCtx_ then
        print("[Effects] ERROR: nvgCreate 失败")
        return false
    end

    inited_ = true

    -- 渲染层级：在 UI (999990) 之上，在转场 (9999999) 之下
    nvgSetRenderOrder(nvgCtx_, 1000000)

    -- 加载纹理
    imgSparkle_ = nvgCreateImage(nvgCtx_, "image/fx_sparkle_gold.png", 0)
    imgGlow_ = nvgCreateImage(nvgCtx_, "image/fx_glow_warm.png", 0)
    imgCheck_ = nvgCreateImage(nvgCtx_, "image/fx_check_green.png", 0)

    print("[Effects] Init: sparkle=" .. imgSparkle_ .. " glow=" .. imgGlow_ .. " check=" .. imgCheck_)

    -- 订阅 NanoVGRender
    SubscribeToEvent(nvgCtx_, "NanoVGRender", "HandleEffectsRender")

    print("[Effects] Init 完成, renderOrder=1000000")
    return true
end

-- ============================================================================
-- 粒子创建 API
-- ============================================================================

--- 正确点击：金色星芒爆发 + 绿色对勾 + 扩散涟漪
function Effects.Correct(x, y, color, comboCount)
    comboCount = comboCount or 0
    local r, g, b = color[1] or 220, color[2] or 200, color[3] or 100

    -- 星芒粒子（带纹理旋转）
    local count = 6 + math.min(comboCount, 6) * 2
    for i = 1, count do
        local angle = (i / count) * math.pi * 2 + (math.random() - 0.5) * 0.6
        local speed = 80 + math.random() * 100 + comboCount * 15
        local size = 16 + math.random() * 12

        table.insert(Effects.particles, {
            x = x, y = y,
            vx = math.cos(angle) * speed,
            vy = math.sin(angle) * speed - 30,
            size = size,
            rotation = math.random() * math.pi * 2,
            rotSpeed = (math.random() - 0.5) * 6,
            life = 0.5 + math.random() * 0.3,
            maxLife = 0.8,
            type = "sparkle",
            r = r, g = g, b = b,
        })
    end

    -- 软光晕（中心一个大的暖色光圈，快速消退）
    table.insert(Effects.particles, {
        x = x, y = y,
        vx = 0, vy = 0,
        size = 50 + comboCount * 8,
        rotation = 0, rotSpeed = 0,
        life = 0.35,
        maxLife = 0.35,
        type = "glow",
        r = r, g = g, b = b,
    })

    -- 绿色对勾（淡入后上浮消失）
    table.insert(Effects.particles, {
        x = x, y = y - 5,
        vx = 0, vy = -25,
        size = 28,
        rotation = 0, rotSpeed = 0,
        life = 0.6,
        maxLife = 0.6,
        type = "check",
        r = 120, g = 220, b = 140,
    })

    -- 涟漪（从中心向外扩散的圆环）
    table.insert(Effects.ripples, {
        x = x, y = y,
        radius = 8,
        maxRadius = 40 + comboCount * 8,
        life = 0.4,
        maxLife = 0.4,
        r = r, g = g, b = b,
        lineWidth = 2.5,
    })
end

--- Combo 特效：更多粒子 + 双层涟漪 + 星星轨迹
function Effects.Combo(x, y, comboCount)
    -- 金色粒子爆发（更大更多）
    local count = 12 + comboCount * 3
    for i = 1, count do
        local angle = (i / count) * math.pi * 2 + (math.random() - 0.5) * 0.4
        local speed = 120 + math.random() * 150
        local size = 12 + math.random() * 18

        table.insert(Effects.particles, {
            x = x, y = y,
            vx = math.cos(angle) * speed,
            vy = math.sin(angle) * speed - 50,
            size = size,
            rotation = math.random() * math.pi * 2,
            rotSpeed = (math.random() - 0.5) * 8,
            life = 0.7 + math.random() * 0.4,
            maxLife = 1.1,
            type = "sparkle",
            r = 255, g = 220, b = 80,
        })
    end

    -- 双层涟漪
    for layer = 1, 2 do
        table.insert(Effects.ripples, {
            x = x, y = y,
            radius = 5,
            maxRadius = 55 + comboCount * 6 + layer * 15,
            life = 0.35 + layer * 0.12,
            maxLife = 0.35 + layer * 0.12,
            r = 255, g = 200 + layer * 20, b = 60,
            lineWidth = 3 - layer * 0.5,
        })
    end

    -- 大光晕
    table.insert(Effects.particles, {
        x = x, y = y,
        vx = 0, vy = 0,
        size = 70 + comboCount * 10,
        rotation = 0, rotSpeed = 0,
        life = 0.5,
        maxLife = 0.5,
        type = "glow",
        r = 255, g = 210, b = 80,
    })
end

--- 错误点击：红色闪烁 + 小幅抖动粒子
function Effects.Wrong(x, y)
    -- 红色碎片飞散（少量、小、快消）
    for i = 1, 4 do
        local angle = (i / 4) * math.pi * 2 + (math.random() - 0.5) * 1.0
        local speed = 40 + math.random() * 30
        table.insert(Effects.particles, {
            x = x + (math.random() - 0.5) * 10,
            y = y + (math.random() - 0.5) * 10,
            vx = math.cos(angle) * speed,
            vy = math.sin(angle) * speed,
            size = 5 + math.random() * 4,
            rotation = 0, rotSpeed = 0,
            life = 0.3,
            maxLife = 0.3,
            type = "circle",
            r = 230, g = 90, b = 80,
        })
    end

    -- 红色闪光环
    table.insert(Effects.ripples, {
        x = x, y = y,
        radius = 5,
        maxRadius = 25,
        life = 0.2,
        maxLife = 0.2,
        r = 230, g = 80, b = 70,
        lineWidth = 2,
    })
end

--- 完成特效：全屏金色星星雨
function Effects.Complete(screenW, screenH)
    for i = 1, 30 do
        local startX = math.random() * screenW
        table.insert(Effects.particles, {
            x = startX,
            y = -20 - math.random() * 60,
            vx = (math.random() - 0.5) * 40,
            vy = 80 + math.random() * 120,
            size = 14 + math.random() * 16,
            rotation = math.random() * math.pi * 2,
            rotSpeed = (math.random() - 0.5) * 4,
            life = 1.2 + math.random() * 0.8,
            maxLife = 2.0,
            type = "sparkle",
            r = 255, g = 200 + math.random(55), b = 50 + math.random(100),
        })
    end

    -- 中心大光晕
    table.insert(Effects.particles, {
        x = screenW / 2, y = screenH / 2,
        vx = 0, vy = 0,
        size = 150,
        rotation = 0, rotSpeed = 0,
        life = 1.0,
        maxLife = 1.0,
        type = "glow",
        r = 255, g = 230, b = 120,
    })
end

--- 屏幕震动
function Effects.TriggerShake(intensity, duration)
    Effects.shake.intensity = intensity or 3
    Effects.shake.duration = duration or 0.15
    Effects.shake.timer = Effects.shake.duration
end

-- ============================================================================
-- 更新
-- ============================================================================

function Effects.Update(dt)
    -- 粒子物理
    for i = #Effects.particles, 1, -1 do
        local p = Effects.particles[i]
        p.life = p.life - dt
        p.x = p.x + p.vx * dt
        p.y = p.y + p.vy * dt
        p.rotation = p.rotation + (p.rotSpeed or 0) * dt

        -- 不同类型的物理行为
        if p.type == "sparkle" then
            p.vy = p.vy + 120 * dt   -- 轻重力
            p.vx = p.vx * (1 - dt * 1.5) -- 空气阻力
        elseif p.type == "circle" then
            p.vx = p.vx * (1 - dt * 3)
            p.vy = p.vy * (1 - dt * 3)
        end
        -- glow 和 check 不受重力

        if p.life <= 0 then
            table.remove(Effects.particles, i)
        end
    end

    -- 涟漪扩散
    for i = #Effects.ripples, 1, -1 do
        local r = Effects.ripples[i]
        r.life = r.life - dt
        local progress = 1 - (r.life / r.maxLife)
        r.radius = r.radius + (r.maxRadius - r.radius) * easeOutCubic(progress) * dt * 8

        if r.life <= 0 then
            table.remove(Effects.ripples, i)
        end
    end

    -- 屏幕震动
    if Effects.shake.timer > 0 then
        Effects.shake.timer = Effects.shake.timer - dt
        local progress = Effects.shake.timer / Effects.shake.duration
        local intensity = Effects.shake.intensity * progress
        Effects.shake.offsetX = (math.random() * 2 - 1) * intensity
        Effects.shake.offsetY = (math.random() * 2 - 1) * intensity
    else
        Effects.shake.offsetX = 0
        Effects.shake.offsetY = 0
    end
end

-- ============================================================================
-- NanoVG 渲染
-- ============================================================================

function HandleEffectsRender(eventType, eventData)
    if not nvgCtx_ then return end

    if #Effects.particles == 0 and #Effects.ripples == 0 then return end

    renderCount_ = renderCount_ + 1
    if renderCount_ <= 10 then
        print("[FX-RENDER] HAS_PARTICLES frame#" .. renderCount_
            .. " particles=" .. #Effects.particles .. " ripples=" .. #Effects.ripples
            .. " p1=(" .. string.format("%.0f,%.0f", Effects.particles[1].x, Effects.particles[1].y) .. ")"
            .. " physW=" .. graphics:GetWidth() .. " physH=" .. graphics:GetHeight()
            .. " dpr=" .. graphics:GetDPR())
    end

    local screenW = graphics:GetWidth()
    local screenH = graphics:GetHeight()

    local uiScale = UI.GetScale()  -- DPR * densityFactor，与 UI 坐标空间一致

    -- 传物理尺寸 + uiScale → NanoVG 坐标空间 = UI base pixels（与 GetAbsoluteLayoutForHitTest 一致）
    nvgBeginFrame(nvgCtx_, screenW, screenH, uiScale)

    -- 绘制涟漪（扩散环）
    for _, r in ipairs(Effects.ripples) do
        local alpha = (r.life / r.maxLife)
        alpha = alpha * alpha * 200  -- 平方衰减，更自然

        nvgBeginPath(nvgCtx_)
        nvgCircle(nvgCtx_, r.x, r.y, r.radius)
        nvgStrokeColor(nvgCtx_, nvgRGBA(r.r, r.g, r.b, math.floor(alpha)))
        nvgStrokeWidth(nvgCtx_, r.lineWidth * (r.life / r.maxLife))
        nvgStroke(nvgCtx_)
    end

    -- 绘制粒子
    for _, p in ipairs(Effects.particles) do
        local t = p.life / p.maxLife  -- 1→0
        local alpha = math.floor(t * 255)

        if p.type == "sparkle" and imgSparkle_ >= 0 then
            -- 纹理星芒粒子（带旋转+缩放）
            local s = p.size * easeOutBack(math.min(1, (1 - t) * 4))  -- 快速弹出
            if t < 0.3 then s = s * (t / 0.3) end  -- 末端缩小

            nvgSave(nvgCtx_)
            nvgTranslate(nvgCtx_, p.x, p.y)
            nvgRotate(nvgCtx_, p.rotation)
            nvgGlobalAlpha(nvgCtx_, t * t)  -- 平方衰减

            local patt = nvgImagePattern(nvgCtx_, -s / 2, -s / 2, s, s, 0, imgSparkle_, 1.0)
            nvgBeginPath(nvgCtx_)
            nvgRect(nvgCtx_, -s / 2, -s / 2, s, s)
            nvgFillPaint(nvgCtx_, patt)
            nvgFill(nvgCtx_)

            nvgRestore(nvgCtx_)

        elseif p.type == "glow" and imgGlow_ >= 0 then
            -- 光晕（从小到大扩散，快速消退）
            local expand = easeOutCubic(1 - t)
            local s = p.size * (0.6 + expand * 0.5)
            local a = t * t  -- 平方衰减

            nvgSave(nvgCtx_)
            nvgGlobalAlpha(nvgCtx_, a * 0.7)

            local patt = nvgImagePattern(nvgCtx_, p.x - s / 2, p.y - s / 2, s, s, 0, imgGlow_, 1.0)
            nvgBeginPath(nvgCtx_)
            nvgRect(nvgCtx_, p.x - s / 2, p.y - s / 2, s, s)
            nvgFillPaint(nvgCtx_, patt)
            nvgFill(nvgCtx_)

            nvgRestore(nvgCtx_)

        elseif p.type == "check" and imgCheck_ >= 0 then
            -- 对勾（弹入 + 上浮淡出）
            local popT = math.min(1, (1 - t) * 5)  -- 前0.2秒弹入
            local scale = easeOutBack(popT)
            local s = p.size * scale
            local a = t  -- 线性淡出

            nvgSave(nvgCtx_)
            nvgGlobalAlpha(nvgCtx_, a)

            local patt = nvgImagePattern(nvgCtx_, p.x - s / 2, p.y - s / 2, s, s, 0, imgCheck_, 1.0)
            nvgBeginPath(nvgCtx_)
            nvgRect(nvgCtx_, p.x - s / 2, p.y - s / 2, s, s)
            nvgFillPaint(nvgCtx_, patt)
            nvgFill(nvgCtx_)

            nvgRestore(nvgCtx_)

        elseif p.type == "circle" then
            -- 纯色圆形粒子（错误反馈）
            local s = p.size * t
            nvgBeginPath(nvgCtx_)
            nvgCircle(nvgCtx_, p.x, p.y, s)
            nvgFillColor(nvgCtx_, nvgRGBA(p.r, p.g, p.b, alpha))
            nvgFill(nvgCtx_)
        end
    end

    nvgEndFrame(nvgCtx_)
end

-- ============================================================================
-- 清除 / 兼容
-- ============================================================================

function Effects.Clear()
    Effects.particles = {}
    Effects.ripples = {}
    Effects.flashCells = {}
    Effects.sparkles = {}
    Effects.shake = { intensity = 0, duration = 0, timer = 0, offsetX = 0, offsetY = 0 }
end

-- 兼容旧接口
Effects.CreateBurstParticles = function(x, y, color, count)
    Effects.Correct(x, y, color, 0)
end

Effects.CreateComboParticles = function(x, y, comboCount)
    Effects.Combo(x, y, comboCount)
end

return Effects
