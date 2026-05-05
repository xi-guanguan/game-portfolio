-- ============================================================================
-- BattleFX.lua — 战斗视觉特效系统
-- 打击闪光 / 死亡旋转 / 升级脉冲 / 方向解锁光柱 / 屏幕震动
-- 所有特效使用对象池模式，update(dt) 驱动，draw(nvg) 渲染
-- ============================================================================

local RC = require("rendering.RenderConfig")

local FX = {}

-- ============================================================================
-- 特效池
-- ============================================================================
---@type table[]
local pool_ = {}

--- 屏幕震动状态
local shake_ = { timer = 0, amp = 0, ox = 0, oy = 0 }

-- ============================================================================
-- 公共 API — 触发特效
-- ============================================================================

--- 打击闪光（白色扩散圆 + 星芒射线）
---@param x number 地图坐标
---@param y number 地图坐标
function FX.hitFlash(x, y)
    table.insert(pool_, {
        type = "hit",
        x = x, y = y,
        timer = 0,
        duration = RC.FX.HIT_FLASH_DUR,
    })
end

--- 死亡动画（旋转 + 缩小 + 淡出）
---@param x number
---@param y number
---@param color table {r, g, b}
---@param isBoss boolean|nil
function FX.deathAnim(x, y, color, isBoss)
    local size = (isBoss and RC.UNIT.SPRITE_SIZE_BOSS or RC.UNIT.SPRITE_SIZE) * 0.4
    table.insert(pool_, {
        type = "death",
        x = x, y = y,
        timer = 0,
        duration = RC.FX.DEATH_DURATION,
        color = color or { 180, 180, 180 },
        size = size,
        isBoss = isBoss,
    })
end

--- 升级脉冲（发光扩散环）
---@param x number
---@param y number
---@param color table {r, g, b}
function FX.levelUpPulse(x, y, color)
    table.insert(pool_, {
        type = "lvup",
        x = x, y = y,
        timer = 0,
        duration = RC.FX.LVUP_DURATION,
        color = color or { 200, 180, 255 },
    })
end

--- 屏幕中央升级文字（"INTJ Lv.1 → Lv.2!" 大字闪现）
--- 在屏幕坐标空间绘制，需要单独的 draw 调用
---@param mbtiCode string
---@param prevLv number
---@param newLv number
---@param color table {r, g, b}
function FX.levelUpText(mbtiCode, prevLv, newLv, color)
    table.insert(pool_, {
        type = "lvup_text",
        mbtiCode = mbtiCode,
        prevLv = prevLv,
        newLv = newLv,
        timer = 0,
        duration = RC.FX.LVUP_TEXT_DUR,
        color = color or { 200, 180, 255 },
    })
end

--- 方向解锁光柱（臂通道亮起渐变）
---@param dir string "north"|"south"|"east"|"west"
function FX.directionUnlock(dir)
    table.insert(pool_, {
        type = "dir_unlock",
        dir = dir,
        timer = 0,
        duration = RC.FX.DIR_UNLOCK_DUR,
    })
end

--- 屏幕震动
---@param amp number|nil 振幅（默认 RC.FX.SCREEN_SHAKE_AMP）
function FX.screenShake(amp)
    shake_.timer = RC.FX.SCREEN_SHAKE_DUR
    shake_.amp = amp or RC.FX.SCREEN_SHAKE_AMP
end

-- ============================================================================
-- 更新
-- ============================================================================

---@param dt number
function FX.update(dt)
    -- 更新特效池
    local i = 1
    while i <= #pool_ do
        local e = pool_[i]
        e.timer = e.timer + dt
        if e.timer >= e.duration then
            table.remove(pool_, i)
        else
            i = i + 1
        end
    end

    -- 屏幕震动
    if shake_.timer > 0 then
        shake_.timer = shake_.timer - dt
        local t = math.max(0, shake_.timer / RC.FX.SCREEN_SHAKE_DUR)
        local amp = shake_.amp * t
        shake_.ox = (math.random() * 2 - 1) * amp
        shake_.oy = (math.random() * 2 - 1) * amp
    else
        shake_.ox = 0
        shake_.oy = 0
    end
end

--- 获取屏幕震动偏移（BattleCanvas 用于抖动整个地图）
---@return number ox, number oy
function FX.getShakeOffset()
    return shake_.ox, shake_.oy
end

--- 重置所有特效
function FX.reset()
    pool_ = {}
    shake_.timer = 0
    shake_.ox = 0
    shake_.oy = 0
end

-- ============================================================================
-- 绘制（在地图坐标空间内调用）
-- ============================================================================

---@param nvg NVGContextWrapper
function FX.draw(nvg)
    for _, e in ipairs(pool_) do
        if e.type == "hit" then
            FX.drawHitFlash(nvg, e)
        elseif e.type == "death" then
            FX.drawDeathAnim(nvg, e)
        elseif e.type == "lvup" then
            FX.drawLevelUp(nvg, e)
        elseif e.type == "dir_unlock" then
            FX.drawDirUnlock(nvg, e)
        end
    end
end

-- ============================================================================
-- 各类型特效绘制实现
-- ============================================================================

--- 打击闪光：白色扩散圆 + 4 道星芒射线
---@param nvg NVGContextWrapper
---@param e table
function FX.drawHitFlash(nvg, e)
    local t = e.timer / e.duration               -- 0→1 归一化进度
    local ease = 1 - (1 - t) * (1 - t)           -- easeOutQuad: 先快后慢
    local maxR = RC.FX.HIT_FLASH_R
    local r = maxR * ease                         -- 半径扩大（缓动）
    local alpha = math.floor(255 * (1 - ease))    -- 透明度衰减

    nvgSave(nvg)
    nvgTranslate(nvg, e.x, e.y)

    -- 核心白色圆（径向渐变：中心亮→边缘透明）
    local inner = nvgRGBA(255, 255, 255, alpha)
    local outer = nvgRGBA(255, 240, 200, 0)
    local paint = nvgRadialGradient(nvg, 0, 0, r * 0.2, r, inner, outer)
    nvgBeginPath(nvg)
    nvgCircle(nvg, 0, 0, r)
    nvgFillPaint(nvg, paint)
    nvgFill(nvg)

    -- 4 道星芒射线（十字形）
    local rayLen = r * 1.8
    local rayAlpha = math.floor(200 * (1 - t))
    nvgStrokeColor(nvg, nvgRGBA(255, 255, 240, rayAlpha))
    nvgStrokeWidth(nvg, math.max(0.5, 2 * (1 - t)))
    nvgLineCap(nvg, NVG_ROUND)
    for i = 0, 3 do
        local angle = i * math.pi / 2 + math.pi / 4  -- 45° 偏转
        local dx = math.cos(angle) * rayLen
        local dy = math.sin(angle) * rayLen
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, 0, 0)
        nvgLineTo(nvg, dx, dy)
        nvgStroke(nvg)
    end

    nvgRestore(nvg)
end

--- 死亡动画：旋转碎裂 + 缩小 + 淡出
---@param nvg NVGContextWrapper
---@param e table
function FX.drawDeathAnim(nvg, e)
    local t = e.timer / e.duration
    local ease = 1 - (1 - t) * (1 - t)           -- easeOutQuad
    local alpha = math.floor(255 * (1 - ease))
    local scale = 1 - ease * 0.7                  -- 缩小到 0.3（缓动）
    local rot = ease * math.rad(RC.FX.DEATH_SPIN_SPEED * e.duration)  -- 旋转（缓动）
    local c = e.color

    nvgSave(nvg)
    nvgTranslate(nvg, e.x, e.y)
    nvgRotate(nvg, rot)
    nvgScale(nvg, scale, scale)

    -- 碎裂菱形（模拟像素化碎片）
    local s = e.size
    local fragCount = e.isBoss and 6 or 4
    for i = 1, fragCount do
        local angle = (i / fragCount) * math.pi * 2 + t * 3
        local dist = s * 0.5 * t * 2
        local fx = math.cos(angle) * dist
        local fy = math.sin(angle) * dist
        local fragSize = s * (1 - t * 0.6) * (0.3 + 0.2 * (i % 3))

        nvgBeginPath(nvg)
        nvgMoveTo(nvg, fx, fy - fragSize)
        nvgLineTo(nvg, fx + fragSize * 0.6, fy)
        nvgLineTo(nvg, fx, fy + fragSize)
        nvgLineTo(nvg, fx - fragSize * 0.6, fy)
        nvgClosePath(nvg)
        nvgFillColor(nvg, nvgRGBA(c[1], c[2], c[3], alpha))
        nvgFill(nvg)
    end

    nvgRestore(nvg)
end

--- 升级脉冲：双波扩散环 + 辉光 + 上浮文字
---@param nvg NVGContextWrapper
---@param e table
function FX.drawLevelUp(nvg, e)
    local t = e.timer / e.duration
    local ease = 1 - (1 - t) * (1 - t)           -- easeOutQuad
    local c = e.color
    local maxR = RC.UNIT.SPRITE_SIZE * RC.FX.LVUP_PULSE_SCALE

    nvgSave(nvg)
    nvgTranslate(nvg, e.x, e.y)

    -- 第一波扩散环（主环）
    local ringR = maxR * ease
    local ringAlpha = math.floor(220 * (1 - ease))
    nvgBeginPath(nvg)
    nvgCircle(nvg, 0, 0, ringR)
    nvgStrokeColor(nvg, nvgRGBA(c[1], c[2], c[3], ringAlpha))
    nvgStrokeWidth(nvg, math.max(0.5, 3 * (1 - ease)))
    nvgStroke(nvg)

    -- 第二波扩散环（延迟 0.15 占比，更窄更淡）
    local t2 = math.max(0, (t - 0.15) / 0.85)
    if t2 > 0 then
        local ease2 = 1 - (1 - t2) * (1 - t2)
        local ringR2 = maxR * 0.85 * ease2
        local ringAlpha2 = math.floor(140 * (1 - ease2))
        nvgBeginPath(nvg)
        nvgCircle(nvg, 0, 0, ringR2)
        nvgStrokeColor(nvg, nvgRGBA(c[1], c[2], c[3], ringAlpha2))
        nvgStrokeWidth(nvg, math.max(0.5, 2 * (1 - ease2)))
        nvgStroke(nvg)
    end

    -- 内层辉光
    if t < 0.5 then
        local glowAlpha = math.floor(120 * (1 - t * 2))
        local glow = nvgRadialGradient(nvg, 0, 0, 0, maxR * 0.4,
            nvgRGBA(c[1], c[2], c[3], glowAlpha), nvgRGBA(c[1], c[2], c[3], 0))
        nvgBeginPath(nvg)
        nvgCircle(nvg, 0, 0, maxR * 0.4)
        nvgFillPaint(nvg, glow)
        nvgFill(nvg)
    end

    -- 上浮 "LV UP" 文字（替代原来的箭头，信息更清晰）
    local textY = -24 * ease
    local textAlpha = math.floor(255 * (1 - ease))
    if textAlpha > 0 then
        nvgFontFace(nvg, "sans")
        nvgFontSize(nvg, 11)
        nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
        -- 描边底色（增强可读性）
        nvgFillColor(nvg, nvgRGBA(0, 0, 0, math.floor(textAlpha * 0.5)))
        nvgText(nvg, 1, textY + 1, "LV UP")
        -- 主色
        nvgFillColor(nvg, nvgRGBA(c[1], c[2], c[3], textAlpha))
        nvgText(nvg, 0, textY, "LV UP")
    end

    nvgRestore(nvg)
end

--- 方向解锁光柱：扫光条 + 臂通道渐亮 + 中心线
---@param nvg NVGContextWrapper
---@param e table
function FX.drawDirUnlock(nvg, e)
    local t = e.timer / e.duration
    local ease = 1 - (1 - t) * (1 - t)           -- easeOutQuad
    local dir = e.dir
    local group = RC.DIR_TO_GROUP[dir]
    if not group then return end
    local gc = RC.COLOR_GROUPS[group].color

    -- alpha: 快速亮起 → 缓慢衰退（easeOutQuad 驱动）
    local alpha
    if t < 0.2 then
        alpha = math.floor(200 * (t / 0.2))
    else
        alpha = math.floor(200 * (1 - (ease - 0.2) / 0.8))
    end
    if alpha < 0 then alpha = 0 end

    local cs = RC.MAP.CENTER_SIZE
    local aw = RC.MAP.ARM_WIDTH
    local al = RC.MAP.ARM_LENGTH
    local hw = RC.MAP.TOTAL_W / 2
    local hh = RC.MAP.TOTAL_H / 2

    -- 臂矩形
    local ax, ay, aw2, ah2
    if dir == "north" then
        ax, ay, aw2, ah2 = hw - aw / 2, 0, aw, al
    elseif dir == "south" then
        ax, ay, aw2, ah2 = hw - aw / 2, hh + cs / 2, aw, al
    elseif dir == "west" then
        ax, ay, aw2, ah2 = 0, hh - aw / 2, al, aw
    elseif dir == "east" then
        ax, ay, aw2, ah2 = hw + cs / 2, hh - aw / 2, al, aw
    end

    if not ax then return end

    nvgSave(nvg)

    -- 整条臂泛光
    nvgBeginPath(nvg)
    nvgRect(nvg, ax, ay, aw2, ah2)
    nvgFillColor(nvg, nvgRGBA(gc[1], gc[2], gc[3], alpha))
    nvgFill(nvg)

    -- 扫光条：从臂外端扫向中央（白色渐变窄带）
    local sweepT = math.min(1, t / 0.6)  -- 前 60% 时间完成扫光
    local sweepEase = 1 - (1 - sweepT) * (1 - sweepT)
    local sweepAlpha = math.floor(240 * (1 - sweepT))
    local bandW = 16  -- 扫光条宽度

    if sweepAlpha > 0 then
        nvgBeginPath(nvg)
        if dir == "north" then
            -- 从顶部扫向中央（y 从 0 → al）
            local sy = al * sweepEase
            nvgRect(nvg, ax, sy - bandW / 2, aw2, bandW)
        elseif dir == "south" then
            -- 从底部扫向中央（y 从 ah2 → 0）
            local sy = ah2 * (1 - sweepEase)
            nvgRect(nvg, ax, ay + sy - bandW / 2, aw2, bandW)
        elseif dir == "west" then
            -- 从左侧扫向中央（x 从 0 → al）
            local sx = al * sweepEase
            nvgRect(nvg, sx - bandW / 2, ay, bandW, ah2)
        elseif dir == "east" then
            -- 从右侧扫向中央（x 从 aw2 → 0）
            local sx = aw2 * (1 - sweepEase)
            nvgRect(nvg, ax + sx - bandW / 2, ay, bandW, ah2)
        end
        nvgFillColor(nvg, nvgRGBA(255, 255, 255, sweepAlpha))
        nvgFill(nvg)
    end

    -- 中心线高亮（更亮的窄条）
    local lineAlpha = math.floor(alpha * 1.4)
    if lineAlpha > 255 then lineAlpha = 255 end
    nvgBeginPath(nvg)
    if dir == "north" or dir == "south" then
        nvgRect(nvg, hw - 2, ay, 4, ah2)
    else
        nvgRect(nvg, ax, hh - 2, aw2, 4)
    end
    nvgFillColor(nvg, nvgRGBA(255, 255, 255, lineAlpha))
    nvgFill(nvg)

    nvgRestore(nvg)
end

-- ============================================================================
-- P2-A: 屏幕坐标空间特效（HUD 层之上绘制）
-- ============================================================================

--- 绘制屏幕坐标空间的特效（升级文字等）
--- 在 HUD 绘制之后、最顶层调用
---@param nvg NVGContextWrapper
---@param screenW number
---@param screenH number
function FX.drawScreen(nvg, screenW, screenH)
    for _, e in ipairs(pool_) do
        if e.type == "lvup_text" then
            FX.drawLevelUpText(nvg, e, screenW, screenH)
        end
    end
end

--- 升级文字：屏幕中央 "INTJ Lv.1 → Lv.2!" 缩放闪现 + 淡出
---@param nvg NVGContextWrapper
---@param e table
---@param screenW number
---@param screenH number
function FX.drawLevelUpText(nvg, e, screenW, screenH)
    local t = e.timer / e.duration  -- 0→1
    local c = e.color

    -- 动画分段：0-0.15 缩放弹入, 0.15-0.7 稳定, 0.7-1.0 淡出上浮
    local alpha, scale, offsetY
    if t < 0.15 then
        -- 弹入阶段：scale 1.3→1.0 easeOutBack
        local st = t / 0.15
        local s = 1.70158
        local t1 = st - 1
        scale = 1.3 - 0.3 * (t1 * t1 * ((s + 1) * t1 + s) + 1)
        alpha = math.floor(255 * math.min(1, st * 3))
        offsetY = 0
    elseif t < 0.7 then
        scale = 1.0
        alpha = 255
        offsetY = 0
    else
        -- 淡出上浮
        local fadeT = (t - 0.7) / 0.3
        scale = 1.0
        alpha = math.floor(255 * (1 - fadeT))
        offsetY = -20 * fadeT
    end
    if alpha <= 0 then return end

    local cx = screenW / 2
    local cy = screenH * 0.38 + offsetY

    nvgSave(nvg)
    nvgTranslate(nvg, cx, cy)
    nvgScale(nvg, scale, scale)

    local text = string.format("%s Lv.%d → Lv.%d", e.mbtiCode, e.prevLv, e.newLv)

    -- 文字阴影
    nvgFontFace(nvg, "sans")
    nvgFontSize(nvg, 22)
    nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    nvgFillColor(nvg, nvgRGBA(0, 0, 0, math.floor(alpha * 0.6)))
    nvgText(nvg, 2, 2, text)

    -- 主色文字
    nvgFillColor(nvg, nvgRGBA(c[1], c[2], c[3], alpha))
    nvgText(nvg, 0, 0, text)

    -- 下方小字（等级名称，如 "觉醒 → 成长"）
    local CFG = require("data.config")
    local prevInfo = CFG.PERSONALITY_LEVELS[e.prevLv]
    local newInfo  = CFG.PERSONALITY_LEVELS[e.newLv]
    local prevName = prevInfo and prevInfo.name or ""
    local newName  = newInfo  and newInfo.name  or ""
    if prevName ~= "" and newName ~= "" then
        local subText = prevName .. " → " .. newName
        nvgFontSize(nvg, 12)
        nvgFillColor(nvg, nvgRGBA(c[1], c[2], c[3], math.floor(alpha * 0.7)))
        nvgText(nvg, 0, 18, subText)
    end

    nvgRestore(nvg)
end

return FX
