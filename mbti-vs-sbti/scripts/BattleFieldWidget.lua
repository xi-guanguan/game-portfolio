-- ============================================================================
-- BattleFieldWidget - 战场自定义渲染控件
-- 使用 UI.Widget:Extend 实现 NanoVG 自定义绘制
-- ============================================================================

local UI = require("urhox-libs/UI")
local CFG = require("GameConfig")

local BattleField = UI.Widget:Extend("BattleField")

function BattleField:Init(props)
    props = props or {}
    props.backgroundColor = props.backgroundColor or { 0, 0, 0, 0 }
    UI.Widget.Init(self, props)

    self.playerUnits = {}
    self.enemyUnits = {}
    self.particles = {}
    self.playerBase = { hp = 100, maxHp = 100 }
    self.enemyBase = { hp = 100, maxHp = 100 }
    self.time = 0
end

-- ============================================================================
-- 每帧更新
-- ============================================================================
function BattleField:Update(dt)
    self.time = (self.time or 0) + dt
    -- 更新粒子
    local i = 1
    while i <= #self.particles do
        local p = self.particles[i]
        p.x = p.x + p.vx * dt
        p.y = p.y + p.vy * dt
        p.vy = p.vy + (p.gravity or 40) * dt
        p.life = p.life - dt
        if p.life <= 0 then
            table.remove(self.particles, i)
        else
            i = i + 1
        end
    end
end

-- ============================================================================
-- 渲染入口
-- ============================================================================
function BattleField:Render(nvg)
    local l = self:GetAbsoluteLayout()
    if l.w <= 0 or l.h <= 0 then return end

    local bx, by, bw, bh = l.x, l.y, l.w, l.h

    -- 1. 绘制战场背景
    self:DrawFieldBackground(nvg, bx, by, bw, bh)

    -- 2. 绘制兵道
    self:DrawLanes(nvg, bx, by, bw, bh)

    -- 3. 绘制基地
    self:DrawBase(nvg, bx + 2, by, 32, bh, CFG.COLORS.MBTI_PRIMARY, self.playerBase, "MBTI", true)
    self:DrawBase(nvg, bx + bw - 34, by, 32, bh, CFG.COLORS.SBTI_PRIMARY, self.enemyBase, "SBTI", false)

    -- 4. 绘制所有兵种
    for _, unit in ipairs(self.playerUnits) do
        self:DrawUnit(nvg, unit, bx, by, bw, bh)
    end
    for _, unit in ipairs(self.enemyUnits) do
        self:DrawUnit(nvg, unit, bx, by, bw, bh)
    end

    -- 5. 绘制粒子特效
    self:DrawParticles(nvg)
end

-- ============================================================================
-- 战场背景
-- ============================================================================
function BattleField:DrawFieldBackground(nvg, bx, by, bw, bh)
    -- 深色渐变背景
    local bg = nvgLinearGradient(nvg, bx, by, bx, by + bh,
        nvgRGBA(15, 18, 30, 255),
        nvgRGBA(25, 30, 50, 255))
    nvgBeginPath(nvg)
    nvgRect(nvg, bx, by, bw, bh)
    nvgFillPaint(nvg, bg)
    nvgFill(nvg)

    -- 微弱的网格线（增加科技感）
    nvgStrokeColor(nvg, nvgRGBA(255, 255, 255, 6))
    nvgStrokeWidth(nvg, 0.5)
    local gridSize = 30
    for gx = bx, bx + bw, gridSize do
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, gx, by)
        nvgLineTo(nvg, gx, by + bh)
        nvgStroke(nvg)
    end
    for gy = by, by + bh, gridSize do
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, bx, gy)
        nvgLineTo(nvg, bx + bw, gy)
        nvgStroke(nvg)
    end
end

-- ============================================================================
-- 兵道
-- ============================================================================
function BattleField:DrawLanes(nvg, bx, by, bw, bh)
    local laneCount = CFG.FIELD.LANE_COUNT
    local laneH = bh / laneCount

    -- 兵道分割线（带发光）
    for i = 1, laneCount - 1 do
        local ly = by + i * laneH

        -- 发光底层
        local glow = nvgLinearGradient(nvg, bx, ly - 3, bx, ly + 3,
            nvgRGBA(100, 140, 255, 0),
            nvgRGBA(100, 140, 255, 15))
        nvgBeginPath(nvg)
        nvgRect(nvg, bx, ly - 3, bw, 6)
        nvgFillPaint(nvg, glow)
        nvgFill(nvg)

        -- 细线
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, bx + 36, ly)
        nvgLineTo(nvg, bx + bw - 36, ly)
        nvgStrokeColor(nvg, nvgRGBA(80, 120, 200, 30))
        nvgStrokeWidth(nvg, 1)
        nvgStroke(nvg)
    end

    -- 中线（分界线）
    local midX = bx + bw / 2
    -- 发光
    local midGlow = nvgLinearGradient(nvg, midX - 4, by, midX + 4, by,
        nvgRGBA(255, 255, 255, 0),
        nvgRGBA(255, 255, 255, 12))
    nvgBeginPath(nvg)
    nvgRect(nvg, midX - 4, by, 8, bh)
    nvgFillPaint(nvg, midGlow)
    nvgFill(nvg)

    nvgBeginPath(nvg)
    nvgMoveTo(nvg, midX, by)
    nvgLineTo(nvg, midX, by + bh)
    nvgStrokeColor(nvg, nvgRGBA(255, 255, 255, 20))
    nvgStrokeWidth(nvg, 1)
    nvgStroke(nvg)

    -- 中线标记 VS
    nvgFontFace(nvg, "sans")
    nvgFontSize(nvg, 10)
    nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    nvgFillColor(nvg, nvgRGBA(255, 255, 255, 30))
    nvgText(nvg, midX, by + bh / 2, "VS")
end

-- ============================================================================
-- 基地
-- ============================================================================
function BattleField:DrawBase(nvg, x, y, w, h, color, base, label, isLeft)
    local hpRatio = math.max(0, base.hp / base.maxHp)
    local r, g, b = color[1], color[2], color[3]

    -- 基地外发光
    local glowR = 20
    local glow = nvgRadialGradient(nvg, x + w / 2, y + h / 2, w / 2, w / 2 + glowR,
        nvgRGBA(r, g, b, 20),
        nvgRGBA(r, g, b, 0))
    nvgBeginPath(nvg)
    nvgRect(nvg, x - glowR, y - glowR, w + glowR * 2, h + glowR * 2)
    nvgFillPaint(nvg, glow)
    nvgFill(nvg)

    -- 基地背景渐变
    local baseBg = nvgLinearGradient(nvg, x, y, x + w, y,
        nvgRGBA(r, g, b, 25),
        nvgRGBA(r, g, b, 15))
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, x, y + 4, w, h - 8, 6)
    nvgFillPaint(nvg, baseBg)
    nvgFill(nvg)

    -- 血量填充（从底部向上）
    local fillH = (h - 12) * hpRatio
    local hpGradient = nvgLinearGradient(nvg, x, y + h - 6 - fillH, x, y + h - 6,
        nvgRGBA(r, g, b, 100),
        nvgRGBA(r, g, b, 50))
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, x + 2, y + h - 6 - fillH, w - 4, fillH, 4)
    nvgFillPaint(nvg, hpGradient)
    nvgFill(nvg)

    -- 边框
    local borderAlpha = math.floor(80 + 40 * hpRatio)
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, x, y + 4, w, h - 8, 6)
    nvgStrokeColor(nvg, nvgRGBA(r, g, b, borderAlpha))
    nvgStrokeWidth(nvg, 1.5)
    nvgStroke(nvg)

    -- 标签
    nvgFontFace(nvg, "sans")
    nvgFontSize(nvg, 8)
    nvgFillColor(nvg, nvgRGBA(r, g, b, 180))
    nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    nvgText(nvg, x + w / 2, y + h / 2 - 6, label)

    -- 血量百分比
    nvgFontSize(nvg, 9)
    nvgFillColor(nvg, nvgRGBA(255, 255, 255, 160))
    nvgText(nvg, x + w / 2, y + h / 2 + 6, tostring(math.floor(hpRatio * 100)) .. "%")

    -- 低血量闪烁警告
    if hpRatio < 0.3 then
        local flash = math.sin(self.time * 6) * 0.5 + 0.5
        local flashAlpha = math.floor(30 * flash)
        nvgBeginPath(nvg)
        nvgRoundedRect(nvg, x, y + 4, w, h - 8, 6)
        nvgFillColor(nvg, nvgRGBA(255, 50, 50, flashAlpha))
        nvgFill(nvg)
    end
end

-- ============================================================================
-- 兵种绘制
-- ============================================================================
function BattleField:DrawUnit(nvg, unit, bx, by, bw, bh)
    if unit.dead then return end

    local sz = CFG.FIELD.UNIT_SIZE
    if unit.is_boss then sz = sz * 1.5 end
    local ux = unit.x
    local uy = unit.y
    local c = unit.color
    local r, g, b = c[1], c[2], c[3]

    -- 脚下阴影
    nvgBeginPath(nvg)
    nvgEllipse(nvg, ux, uy + sz / 2 - 2, sz / 2, sz / 6)
    nvgFillColor(nvg, nvgRGBA(0, 0, 0, 40))
    nvgFill(nvg)

    -- 外发光（战斗中的光环）
    local glowGrad = nvgRadialGradient(nvg, ux, uy, sz / 3, sz,
        nvgRGBA(r, g, b, 25),
        nvgRGBA(r, g, b, 0))
    nvgBeginPath(nvg)
    nvgCircle(nvg, ux, uy, sz)
    nvgFillPaint(nvg, glowGrad)
    nvgFill(nvg)

    -- 主体圆形（渐变）
    local bodyGrad = nvgRadialGradient(nvg, ux - 2, uy - 2, 2, sz / 2,
        nvgRGBA(math.min(255, r + 40), math.min(255, g + 40), math.min(255, b + 40), 220),
        nvgRGBA(r, g, b, 200))
    nvgBeginPath(nvg)
    nvgCircle(nvg, ux, uy, sz / 2)
    nvgFillPaint(nvg, bodyGrad)
    nvgFill(nvg)

    -- 边框
    nvgBeginPath(nvg)
    nvgCircle(nvg, ux, uy, sz / 2)
    nvgStrokeColor(nvg, nvgRGBA(r, g, b, 150))
    nvgStrokeWidth(nvg, 1.5)
    nvgStroke(nvg)

    -- Emoji
    nvgFontFace(nvg, "sans")
    nvgFontSize(nvg, unit.is_boss and 18 or 13)
    nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    nvgFillColor(nvg, nvgRGBA(255, 255, 255, 255))
    nvgText(nvg, ux, uy - 1, unit.emoji)

    -- 血条（受伤时才显示）
    if unit.hp < unit.maxHp then
        local barW = sz * 0.9
        local barH = 3
        local barX = ux - barW / 2
        local barY = uy - sz / 2 - 7
        local hpRatio = math.max(0, unit.hp / unit.maxHp)

        -- 血条背景
        nvgBeginPath(nvg)
        nvgRoundedRect(nvg, barX, barY, barW, barH, 1.5)
        nvgFillColor(nvg, nvgRGBA(0, 0, 0, 150))
        nvgFill(nvg)

        -- 血条填充（根据血量变色）
        local hr, hg, hb
        if hpRatio > 0.5 then
            hr, hg, hb = 80, 220, 80
        elseif hpRatio > 0.25 then
            hr, hg, hb = 255, 200, 0
        else
            hr, hg, hb = 255, 60, 60
        end
        nvgBeginPath(nvg)
        nvgRoundedRect(nvg, barX, barY, barW * hpRatio, barH, 1.5)
        nvgFillColor(nvg, nvgRGBA(hr, hg, hb, 230))
        nvgFill(nvg)
    end

    -- 等级标记（玩家Lv2+）
    if unit.level and unit.level > 1 and unit.side == "player" then
        -- 等级光环
        nvgBeginPath(nvg)
        nvgCircle(nvg, ux + sz / 2 - 2, uy - sz / 2 + 2, 6)
        nvgFillColor(nvg, nvgRGBA(255, 200, 0, 200))
        nvgFill(nvg)
        nvgFontSize(nvg, 7)
        nvgFillColor(nvg, nvgRGBA(40, 20, 0, 255))
        nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
        nvgText(nvg, ux + sz / 2 - 2, uy - sz / 2 + 2, tostring(unit.level))
    end
end

-- ============================================================================
-- 粒子特效
-- ============================================================================
function BattleField:DrawParticles(nvg)
    for _, p in ipairs(self.particles) do
        local lifeRatio = p.life / p.maxLife
        local alpha = math.floor(255 * lifeRatio * lifeRatio)
        local sz = p.size * (0.3 + 0.7 * lifeRatio)

        if p.type == "spark" then
            -- 火花（小方块旋转）
            nvgSave(nvg)
            nvgTranslate(nvg, p.x, p.y)
            nvgRotate(nvg, self.time * 8 + p.angle)
            nvgBeginPath(nvg)
            nvgRect(nvg, -sz / 2, -sz / 2, sz, sz)
            nvgFillColor(nvg, nvgRGBA(p.color[1], p.color[2], p.color[3], alpha))
            nvgFill(nvg)
            nvgRestore(nvg)
        elseif p.type == "glow" then
            -- 发光圆（带光晕）
            local glowGrad = nvgRadialGradient(nvg, p.x, p.y, 0, sz * 2,
                nvgRGBA(p.color[1], p.color[2], p.color[3], alpha),
                nvgRGBA(p.color[1], p.color[2], p.color[3], 0))
            nvgBeginPath(nvg)
            nvgCircle(nvg, p.x, p.y, sz * 2)
            nvgFillPaint(nvg, glowGrad)
            nvgFill(nvg)
        else
            -- 默认圆形粒子
            nvgBeginPath(nvg)
            nvgCircle(nvg, p.x, p.y, sz)
            nvgFillColor(nvg, nvgRGBA(p.color[1], p.color[2], p.color[3], alpha))
            nvgFill(nvg)
        end
    end
end

-- ============================================================================
-- 粒子生成接口
-- ============================================================================
function BattleField:AddSpawnParticles(x, y, color)
    for i = 1, 8 do
        local angle = math.random() * math.pi * 2
        local speed = 30 + math.random() * 50
        table.insert(self.particles, {
            x = x, y = y,
            vx = math.cos(angle) * speed,
            vy = math.sin(angle) * speed,
            life = 0.6, maxLife = 0.6,
            size = 2 + math.random() * 3,
            color = color,
            type = "spark",
            angle = math.random() * math.pi,
            gravity = 20,
        })
    end
    -- 中心发光
    table.insert(self.particles, {
        x = x, y = y,
        vx = 0, vy = 0,
        life = 0.4, maxLife = 0.4,
        size = 8,
        color = color,
        type = "glow",
        gravity = 0,
    })
end

function BattleField:AddAttackParticles(x1, y1, x2, y2, color)
    local mx = (x1 + x2) / 2
    local my = (y1 + y2) / 2
    for i = 1, 4 do
        table.insert(self.particles, {
            x = mx + math.random(-6, 6),
            y = my + math.random(-6, 6),
            vx = math.random(-25, 25),
            vy = math.random(-35, -10),
            life = 0.25, maxLife = 0.25,
            size = 2 + math.random() * 2,
            color = color,
            type = "spark",
            angle = math.random() * math.pi,
            gravity = 50,
        })
    end
end

function BattleField:AddDeathParticles(x, y, color)
    for i = 1, 10 do
        local angle = math.random() * math.pi * 2
        local speed = 40 + math.random() * 70
        table.insert(self.particles, {
            x = x, y = y,
            vx = math.cos(angle) * speed,
            vy = math.sin(angle) * speed,
            life = 0.7, maxLife = 0.7,
            size = 2 + math.random() * 4,
            color = color,
            type = (math.random() > 0.5) and "spark" or "default",
            angle = math.random() * math.pi,
            gravity = 60,
        })
    end
    -- 爆炸光晕
    table.insert(self.particles, {
        x = x, y = y,
        vx = 0, vy = 0,
        life = 0.5, maxLife = 0.5,
        size = 12,
        color = color,
        type = "glow",
        gravity = 0,
    })
end

function BattleField:AddHitBaseParticles(x, y, color)
    for i = 1, 12 do
        local angle = math.random() * math.pi * 2
        local speed = 50 + math.random() * 90
        table.insert(self.particles, {
            x = x, y = y,
            vx = math.cos(angle) * speed,
            vy = math.sin(angle) * speed,
            life = 0.8, maxLife = 0.8,
            size = 3 + math.random() * 5,
            color = color,
            type = "glow",
            gravity = 40,
        })
    end
end

return BattleField
