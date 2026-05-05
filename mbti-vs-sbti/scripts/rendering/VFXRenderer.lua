-- ============================================================================
-- VFXRenderer.lua — 视觉反馈特效系统 (P0-A)
-- 投射物弹丸 / 增强伤害数字 / 击杀爆发粒子
-- 所有特效在地图坐标空间内绘制，使用对象池模式
-- ============================================================================

local RC = require("rendering.RenderConfig")

local VFX = {}

-- ============================================================================
-- 对象池
-- ============================================================================
local projectiles_ = {}   -- 投射物弹丸
local dmgNumbers_  = {}   -- 伤害数字
local killBursts_  = {}   -- 击杀爆发粒子组
local blockMarkers_ = {}  -- P0-C3: 移动阻挡标记（红X）

-- ============================================================================
-- 角色 → 投射物颜色映射
-- ============================================================================
local ROLE_COLORS = {
    assault = RC.COLORS.PROJ_ASSAULT,
    tank    = RC.COLORS.PROJ_TANK,
    ranged  = RC.COLORS.PROJ_RANGED,
    healer  = RC.COLORS.PROJ_HEALER,
    support = RC.COLORS.PROJ_SUPPORT,
    special = RC.COLORS.PROJ_SPECIAL,
    crystal = RC.COLORS.PROJ_CRYSTAL,
}

--- 获取角色投射物颜色
---@param role string
---@return table {r, g, b}
local function getRoleColor(role)
    return ROLE_COLORS[role] or { 220, 220, 220 }
end

-- ============================================================================
-- 公共 API — 触发特效
-- ============================================================================

--- 添加投射物弹丸（从攻击者飞向目标，纯视觉装饰）
---@param hit table {ax,ay, tx,ty, dmg, role, isCrit, isKill, targetIsEnemy}
function VFX.addProjectile(hit)
    local dx = hit.tx - hit.ax
    local dy = hit.ty - hit.ay
    local dist = math.sqrt(dx * dx + dy * dy)
    if dist < 1 then dist = 1 end

    local duration = dist / RC.FX.PROJ_SPEED
    -- 最小/最大持续时间，避免极端值
    duration = math.max(0.04, math.min(duration, 0.5))

    table.insert(projectiles_, {
        -- 起点/终点
        ax = hit.ax, ay = hit.ay,
        tx = hit.tx, ty = hit.ty,
        -- 方向单位向量
        nx = dx / dist, ny = dy / dist,
        -- 飞行状态
        timer    = 0,
        duration = duration,
        -- 外观
        color = getRoleColor(hit.role),
        role  = hit.role,
        -- 到达后触发（伤害数字和击杀粒子在弹丸抵达时才显示）
        dmg       = hit.dmg,
        isCrit    = hit.isCrit,
        isKill    = hit.isKill,
        targetIsEnemy = hit.targetIsEnemy,
        triggered = false,  -- 是否已触发到达效果
    })
end

--- 直接添加伤害数字（不经投射物，用于水晶受击等）
---@param x number 地图坐标
---@param y number 地图坐标
---@param dmg number
---@param isCrit boolean|nil
---@param isKill boolean|nil
function VFX.addDamageNumber(x, y, dmg, isCrit, isKill)
    local spread = (math.random() * 2 - 1) * RC.FX.VDMG_SPREAD
    local fontSize = RC.FX.VDMG_FONT_SIZE
    local color = { 255, 255, 255 }  -- 默认白色

    if isKill then
        fontSize = RC.FX.VDMG_KILL_SIZE
        color = { 255, 80, 80 }      -- 击杀红
    elseif isCrit then
        fontSize = RC.FX.VDMG_CRIT_SIZE
        color = { 255, 220, 60 }     -- 暴击金
    end

    table.insert(dmgNumbers_, {
        x = x + spread,
        y = y - 12,  -- 在目标头顶偏上
        vy = -RC.FX.VDMG_FLOAT_SPEED,
        timer    = 0,
        duration = RC.FX.VDMG_DURATION,
        text     = string.format("-%d", math.max(1, math.floor(dmg))),
        fontSize = fontSize,
        color    = color,
        isCrit   = isCrit or false,
        isKill   = isKill or false,
        scale    = (isCrit or isKill) and 1.4 or 1.0,  -- 暴击/击杀弹出放大
    })
end

--- 添加击杀爆发粒子
---@param x number 地图坐标
---@param y number 地图坐标
---@param color table {r,g,b}
---@param isBoss boolean|nil
function VFX.addKillBurst(x, y, color, isBoss)
    local count = isBoss and RC.FX.KILL_BOSS_PARTICLE_COUNT or RC.FX.KILL_PARTICLE_COUNT
    local speed = isBoss and RC.FX.KILL_BOSS_PARTICLE_SPEED or RC.FX.KILL_PARTICLE_SPEED

    local particles = {}
    for i = 1, count do
        local angle = (i / count) * math.pi * 2 + math.random() * 0.5
        local spd = speed * (0.6 + math.random() * 0.8)
        local size = RC.FX.KILL_PARTICLE_SIZE * (0.5 + math.random() * 1.0)
        table.insert(particles, {
            x = x, y = y,
            vx = math.cos(angle) * spd,
            vy = math.sin(angle) * spd,
            size = size,
            -- 颜色微扰
            r = math.min(255, color[1] + math.random(-30, 30)),
            g = math.min(255, color[2] + math.random(-30, 30)),
            b = math.min(255, color[3] + math.random(-30, 30)),
        })
    end

    table.insert(killBursts_, {
        timer    = 0,
        duration = RC.FX.KILL_PARTICLE_DURATION,
        particles = particles,
    })
end

--- P0-C3: 添加移动阻挡标记（红X + 闪烁淡出）
---@param x number 地图坐标
---@param y number 地图坐标
function VFX.addBlockMarker(x, y)
    table.insert(blockMarkers_, {
        x = x, y = y,
        timer = 0,
        duration = 0.6,
        size = 14,
    })
end

-- ============================================================================
-- 更新
-- ============================================================================

---@param dt number
function VFX.update(dt)
    -- ── 投射物 ──
    local pi = 1
    while pi <= #projectiles_ do
        local p = projectiles_[pi]
        p.timer = p.timer + dt

        -- 弹丸到达目标：触发伤害数字和击杀效果
        if p.timer >= p.duration and not p.triggered then
            p.triggered = true
            -- 伤害数字
            if p.dmg and p.dmg > 0 then
                VFX.addDamageNumber(p.tx, p.ty, p.dmg, p.isCrit, p.isKill)
            end
            -- 击杀爆发粒子
            if p.isKill then
                VFX.addKillBurst(p.tx, p.ty, p.color, false)
            end
        end

        -- 弹丸超出持续时间后移除（多留一点渲染尾焰）
        if p.timer >= p.duration + 0.05 then
            table.remove(projectiles_, pi)
        else
            pi = pi + 1
        end
    end

    -- ── 伤害数字 ──
    local di = 1
    while di <= #dmgNumbers_ do
        local d = dmgNumbers_[di]
        d.timer = d.timer + dt
        d.y = d.y + d.vy * dt
        -- 弹出缩放衰减
        if d.scale > 1.0 then
            d.scale = math.max(1.0, d.scale - dt * 3.0)
        end
        if d.timer >= d.duration then
            table.remove(dmgNumbers_, di)
        else
            di = di + 1
        end
    end

    -- ── 击杀爆发粒子组 ──
    local ki = 1
    while ki <= #killBursts_ do
        local kb = killBursts_[ki]
        kb.timer = kb.timer + dt
        -- 更新每个粒子位置（含减速）
        local friction = 0.96
        for _, pt in ipairs(kb.particles) do
            pt.x = pt.x + pt.vx * dt
            pt.y = pt.y + pt.vy * dt
            pt.vx = pt.vx * friction
            pt.vy = pt.vy * friction
        end
        if kb.timer >= kb.duration then
            table.remove(killBursts_, ki)
        else
            ki = ki + 1
        end
    end

    -- ── P0-C3: 移动阻挡标记 ──
    local bi = 1
    while bi <= #blockMarkers_ do
        local bm = blockMarkers_[bi]
        bm.timer = bm.timer + dt
        if bm.timer >= bm.duration then
            table.remove(blockMarkers_, bi)
        else
            bi = bi + 1
        end
    end
end

-- ============================================================================
-- 绘制（在地图坐标空间内调用，nvgTranslate 已应用）
-- ============================================================================

---@param nvg NVGContextWrapper
function VFX.draw(nvg)
    VFX.drawProjectiles(nvg)
    VFX.drawDamageNumbers(nvg)
    VFX.drawKillBursts(nvg)
    VFX.drawBlockMarkers(nvg)
end

--- 投射物弹丸绘制
---@param nvg NVGContextWrapper
function VFX.drawProjectiles(nvg)
    for _, p in ipairs(projectiles_) do
        local t = math.min(1.0, p.timer / p.duration)
        -- 当前位置：线性插值
        local cx = p.ax + (p.tx - p.ax) * t
        local cy = p.ay + (p.ty - p.ay) * t

        -- alpha 衰减（到达后快速淡出）
        local alpha = 255
        if t > 0.85 then
            alpha = math.floor(255 * (1.0 - (t - 0.85) / 0.15))
        end
        if alpha <= 0 then goto continue_proj end

        local c = p.color

        nvgSave(nvg)
        nvgTranslate(nvg, cx, cy)

        -- 旋转到飞行方向
        local angle = math.atan(p.ny, p.nx)
        nvgRotate(nvg, angle)

        -- 弹丸拖尾（渐变线条）
        local tailLen = RC.FX.PROJ_LENGTH
        local headColor = nvgRGBA(c[1], c[2], c[3], alpha)
        local tailColor = nvgRGBA(c[1], c[2], c[3], 0)
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, 0, 0)
        nvgLineTo(nvg, -tailLen, 0)
        nvgStrokeWidth(nvg, RC.FX.PROJ_WIDTH)
        nvgStrokeColor(nvg, headColor)
        nvgStroke(nvg)

        -- 拖尾渐变线（更细更淡）
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, -tailLen * 0.3, 0)
        nvgLineTo(nvg, -tailLen * 1.2, 0)
        nvgStrokeWidth(nvg, RC.FX.PROJ_WIDTH * 0.5)
        nvgStrokeColor(nvg, nvgRGBA(c[1], c[2], c[3], math.floor(alpha * 0.4)))
        nvgStroke(nvg)

        -- 弹头发光点
        local glow = nvgRadialGradient(nvg, 0, 0, 0, RC.FX.PROJ_GLOW_R,
            nvgRGBA(255, 255, 255, math.floor(alpha * 0.6)),
            nvgRGBA(c[1], c[2], c[3], 0))
        nvgBeginPath(nvg)
        nvgCircle(nvg, 0, 0, RC.FX.PROJ_GLOW_R)
        nvgFillPaint(nvg, glow)
        nvgFill(nvg)

        nvgRestore(nvg)
        ::continue_proj::
    end
end

--- 伤害数字绘制
---@param nvg NVGContextWrapper
function VFX.drawDamageNumbers(nvg)
    for _, d in ipairs(dmgNumbers_) do
        local t = d.timer / d.duration
        -- easeOutQuad alpha 衰减
        local alpha = math.floor(255 * (1.0 - t * t))
        if alpha <= 0 then goto continue_dmg end

        local c = d.color

        nvgSave(nvg)
        nvgTranslate(nvg, d.x, d.y)

        -- 弹出缩放
        if d.scale > 1.0 then
            nvgScale(nvg, d.scale, d.scale)
        end

        nvgFontFace(nvg, "sans")
        nvgFontSize(nvg, d.fontSize)
        nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)

        -- 描边（增强可读性）
        nvgFillColor(nvg, nvgRGBA(0, 0, 0, math.floor(alpha * 0.5)))
        nvgText(nvg, 1, 1, d.text)

        -- 主色
        nvgFillColor(nvg, nvgRGBA(c[1], c[2], c[3], alpha))
        nvgText(nvg, 0, 0, d.text)

        -- 击杀额外标记
        if d.isKill and t < 0.3 then
            local killAlpha = math.floor(200 * (1.0 - t / 0.3))
            nvgFontSize(nvg, 10)
            nvgFillColor(nvg, nvgRGBA(255, 60, 60, killAlpha))
            nvgText(nvg, 0, -d.fontSize * 0.7, "KILL")
        end

        nvgRestore(nvg)
        ::continue_dmg::
    end
end

--- 击杀爆发粒子绘制
---@param nvg NVGContextWrapper
function VFX.drawKillBursts(nvg)
    for _, kb in ipairs(killBursts_) do
        local t = kb.timer / kb.duration
        local alpha = math.floor(255 * (1.0 - t * t))
        if alpha <= 0 then goto continue_kb end

        for _, pt in ipairs(kb.particles) do
            -- 粒子缩小
            local size = pt.size * (1.0 - t * 0.6)
            if size < 0.5 then goto continue_pt end

            nvgBeginPath(nvg)
            -- 菱形粒子（有棱角感，匹配低多边形风格）
            nvgMoveTo(nvg, pt.x, pt.y - size)
            nvgLineTo(nvg, pt.x + size * 0.7, pt.y)
            nvgLineTo(nvg, pt.x, pt.y + size)
            nvgLineTo(nvg, pt.x - size * 0.7, pt.y)
            nvgClosePath(nvg)
            nvgFillColor(nvg, nvgRGBA(pt.r, pt.g, pt.b, alpha))
            nvgFill(nvg)

            ::continue_pt::
        end
        ::continue_kb::
    end
end

--- P0-C3: 移动阻挡标记绘制（红X + 脉冲淡出）
---@param nvg NVGContextWrapper
function VFX.drawBlockMarkers(nvg)
    for _, bm in ipairs(blockMarkers_) do
        local t = bm.timer / bm.duration
        -- easeOutQuad alpha
        local alpha = math.floor(220 * (1.0 - t * t))
        if alpha <= 0 then goto continue_bm end

        local s = bm.size
        -- 弹出缩放：开始放大，快速收缩到正常
        local scale = 1.0
        if t < 0.15 then
            scale = 1.0 + (1.0 - t / 0.15) * 0.5  -- 1.5 → 1.0
        end

        nvgSave(nvg)
        nvgTranslate(nvg, bm.x, bm.y)
        nvgScale(nvg, scale, scale)

        -- 红色X
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, -s, -s)
        nvgLineTo(nvg, s, s)
        nvgMoveTo(nvg, s, -s)
        nvgLineTo(nvg, -s, s)
        nvgStrokeWidth(nvg, 3.0)
        nvgStrokeColor(nvg, nvgRGBA(255, 60, 60, alpha))
        nvgStroke(nvg)

        -- 外圈
        nvgBeginPath(nvg)
        nvgCircle(nvg, 0, 0, s * 1.2)
        nvgStrokeWidth(nvg, 2.0)
        nvgStrokeColor(nvg, nvgRGBA(255, 60, 60, math.floor(alpha * 0.5)))
        nvgStroke(nvg)

        nvgRestore(nvg)
        ::continue_bm::
    end
end

-- ============================================================================
-- 重置
-- ============================================================================

function VFX.reset()
    projectiles_ = {}
    dmgNumbers_  = {}
    killBursts_  = {}
    blockMarkers_ = {}
end

--- 获取当前活跃特效数量（调试用）
---@return number projCount, number dmgCount, number killCount
function VFX.getActiveCount()
    return #projectiles_, #dmgNumbers_, #killBursts_
end

return VFX
