-- ============================================================================
-- ParticleWidget - NanoVG 粒子效果控件
-- 用 Widget:Extend 自定义渲染，覆盖在战斗界面上
-- ============================================================================

local UI = require("urhox-libs/UI")

local ParticleWidget = UI.Widget:Extend("ParticleWidget")

function ParticleWidget:Init(props)
    props = props or {}
    props.width = props.width or "100%"
    props.height = props.height or "100%"
    props.pointerEvents = "none"
    props.position = props.position or "absolute"
    props.top = 0
    props.left = 0
    UI.Widget.Init(self, props)
    self.enabled_ = true
    self.particles_ = {}
    self.arcWaves_ = {}
    self.shockwaves_ = {}
    self.flash_ = nil
end

--- 在指定位置喷射粒子
---@param x number 绝对 x 坐标
---@param y number 绝对 y 坐标
---@param count number|nil 粒子数量，默认8
---@param color table|nil {r,g,b,a}，默认紫色
function ParticleWidget:Spawn(x, y, count, color)
    count = count or 8
    color = color or { 212, 165, 255, 255 }
    for _ = 1, count do
        table.insert(self.particles_, {
            x = x,
            y = y,
            vx = (math.random() - 0.5) * 200,
            vy = (math.random() - 0.5) * 200 - 80,
            life = 0.3 + math.random() * 0.4,
            age = 0,
            size = 2 + math.random() * 4,
            color = { color[1], color[2], color[3], color[4] or 255 },
        })
    end
    -- 上限25个粒子（性能优化）
    while #self.particles_ > 25 do
        table.remove(self.particles_, 1)
    end
end

--- 螺旋聚拢粒子（蓄力特效 B4-1）
---@param cx number 中心x
---@param cy number 中心y（角色脚底）
---@param height number 上升高度
---@param count number 粒子数
---@param color table {r,g,b,a}
function ParticleWidget:SpawnSpiral(cx, cy, height, count, color)
    count = count or 8
    color = color or { 212, 165, 255, 255 }
    for i = 1, count do
        local angle = (i / count) * math.pi * 2 * 1.5  -- 1.5圈螺旋
        local radius = 40 + math.random() * 20
        table.insert(self.particles_, {
            x = cx + math.cos(angle) * radius,
            y = cy,
            vx = 0, vy = 0,
            life = 0.5 + math.random() * 0.2,
            age = 0,
            size = 2.5 + math.random() * 2,
            color = { color[1], color[2], color[3], color[4] or 255 },
            -- 螺旋参数
            spiral = true,
            cx = cx, cy = cy,
            radius = radius,
            angle = angle,
            targetY = cy - height * (0.4 + 0.6 * i / count),
            shrinkRate = radius / 0.5,
        })
    end
    while #self.particles_ > 25 do table.remove(self.particles_, 1) end
end

--- 弧形音波线（轻击特效 B4-2）
---@param fromX number 攻击者x
---@param fromY number 攻击者y
---@param toX number 受击者x
---@param toY number 受击者y
---@param color table {r,g,b,a}
function ParticleWidget:SpawnArcWave(fromX, fromY, toX, toY, color)
    color = color or { 255, 180, 100, 255 }
    -- 主弧波 + 尾随回声弧波，层次更厚
    table.insert(self.arcWaves_, {
        fromX = fromX, fromY = fromY,
        toX = toX, toY = toY,
        life = 0.45,
        age = 0,
        color = { color[1], color[2], color[3] },
        thick = true,
    })
    -- 延迟回声弧波（偏移轨迹）
    table.insert(self.arcWaves_, {
        fromX = fromX, fromY = fromY - 8,
        toX = toX, toY = toY - 8,
        life = 0.35,
        age = 0,
        color = { math.min(255, color[1] + 30), math.min(255, color[2] + 30), color[3] },
    })
end

--- 冲击波扩散环（重击特效 B4-3）
---@param cx number 中心x
---@param cy number 中心y
---@param color table {r,g,b,a}
function ParticleWidget:SpawnShockwave(cx, cy, color)
    color = color or { 255, 80, 50, 255 }
    -- 主冲击波（更长寿命、更大范围）
    table.insert(self.shockwaves_, {
        cx = cx, cy = cy,
        radius = 0,
        maxRadius = 160,
        life = 0.55,
        age = 0,
        color = { color[1], color[2], color[3] },
        thick = true,
    })
    -- 内层冲击波（延迟略小的次级环）
    table.insert(self.shockwaves_, {
        cx = cx, cy = cy,
        radius = 0,
        maxRadius = 100,
        life = 0.4,
        age = 0,
        color = { math.min(255, color[1] + 40), math.min(255, color[2] + 40), math.min(255, color[3] + 40) },
    })
end

--- 全屏闪光（重击特效 B4-3）
---@param alpha number 最大alpha
function ParticleWidget:TriggerFlash(alpha)
    self.flash_ = { alpha = alpha or 80, age = 0, life = 0.18 }
end

--- B4-4: 盾形护罩（防御特效）
---@param cx number 角色中心x
---@param cy number 角色中心y
---@param w number 护罩宽度
---@param h number 护罩高度
---@param side string|nil "player"|"enemy" 决定护罩朝向
function ParticleWidget:SpawnShield(cx, cy, w, h, side)
    self.shield_ = {
        cx = cx, cy = cy,
        w = w, h = h,
        age = 0, life = 0.7,
        flashAt = 0.12,
        side = side or "player",
    }
end

--- B4-5: 蓄力碎裂环（蓄力被打断特效）
---@param cx number 角色中心x
---@param cy number 角色中心y
function ParticleWidget:SpawnChargeBreak(cx, cy)
    if not self.breakFrags_ then self.breakFrags_ = {} end
    local count = 5
    for i = 1, count do
        local angle = (i / count) * math.pi * 2
        local radius = 25
        table.insert(self.breakFrags_, {
            x = cx + math.cos(angle) * radius,
            y = cy + math.sin(angle) * radius,
            vx = math.cos(angle) * 140,
            vy = math.sin(angle) * 140 - 30,
            angle = angle,
            size = 8 + math.random() * 4,
            life = 0.4,
            age = 0,
        })
    end
end

--- B4-6: 反击电弧线
---@param cx number 中心x
---@param cy number 中心y
function ParticleWidget:SpawnLightning(cx, cy)
    if not self.lightnings_ then self.lightnings_ = {} end
    local count = 5
    for i = 1, count do
        local angle = (i / count) * math.pi * 2 + (math.random() - 0.5) * 0.6
        local length = 50 + math.random() * 40
        -- 生成锯齿节点
        local nodes = {}
        local segs = 5 + math.random(0, 3)
        for s = 0, segs do
            local t = s / segs
            local nx = cx + math.cos(angle) * length * t
            local ny = cy + math.sin(angle) * length * t
            if s > 0 and s < segs then
                nx = nx + (math.random() - 0.5) * 16
                ny = ny + (math.random() - 0.5) * 16
            end
            table.insert(nodes, { x = nx, y = ny })
        end
        table.insert(self.lightnings_, {
            nodes = nodes,
            life = 0.4,
            age = 0,
        })
    end
end

--- 音符粒子（乐队主题特色）
---@param cx number 中心x
---@param cy number 中心y
---@param count number 音符数量
---@param color table {r,g,b,a}
function ParticleWidget:SpawnNotes(cx, cy, count, color)
    if not self.notes_ then self.notes_ = {} end
    count = count or 4
    color = color or { 255, 220, 100, 255 }
    for _ = 1, count do
        local angle = math.random() * math.pi * 2
        local speed = 60 + math.random() * 80
        table.insert(self.notes_, {
            x = cx + (math.random() - 0.5) * 20,
            y = cy + (math.random() - 0.5) * 10,
            vx = math.cos(angle) * speed * 0.3,
            vy = -40 - math.random() * 60,
            rot = (math.random() - 0.5) * 1.0,
            rotSpeed = (math.random() - 0.5) * 4,
            size = 8 + math.random() * 6,
            life = 0.6 + math.random() * 0.4,
            age = 0,
            color = { color[1], color[2], color[3], color[4] or 255 },
            noteType = math.random(1, 3), -- 1=八分音符, 2=四分音符, 3=十六分音符
        })
    end
    while #self.notes_ > 20 do table.remove(self.notes_, 1) end
end

function ParticleWidget:SetEnabled(enabled)
    self.enabled_ = enabled
end

function ParticleWidget:OnUpdate(dt)
    if not self.enabled_ then return end
    for i = #self.particles_, 1, -1 do
        local p = self.particles_[i]
        p.age = p.age + dt
        if p.age >= p.life then
            table.remove(self.particles_, i)
        else
            if p.spiral then
                -- 螺旋聚拢: 半径收缩 + 角度旋转 + 上浮
                p.radius = math.max(0, p.radius - p.shrinkRate * dt)
                p.angle = p.angle + 8 * dt
                p.x = p.cx + math.cos(p.angle) * p.radius
                local t = p.age / p.life
                p.y = p.cy + (p.targetY - p.cy) * t
            else
                p.x = p.x + p.vx * dt
                p.y = p.y + p.vy * dt
                p.vy = p.vy + 300 * dt  -- 重力
            end
        end
    end
    -- 弧波更新
    for i = #self.arcWaves_, 1, -1 do
        local w = self.arcWaves_[i]
        w.age = w.age + dt
        if w.age >= w.life then
            table.remove(self.arcWaves_, i)
        end
    end
    -- 冲击波更新
    for i = #self.shockwaves_, 1, -1 do
        local s = self.shockwaves_[i]
        s.age = s.age + dt
        if s.age >= s.life then
            table.remove(self.shockwaves_, i)
        else
            s.radius = s.maxRadius * (s.age / s.life)
        end
    end
    -- 全屏闪光更新
    if self.flash_ then
        self.flash_.age = self.flash_.age + dt
        if self.flash_.age >= self.flash_.life then
            self.flash_ = nil
        end
    end
    -- B4-4: 盾形护罩更新
    if self.shield_ then
        self.shield_.age = self.shield_.age + dt
        if self.shield_.age >= self.shield_.life then
            self.shield_ = nil
        end
    end
    -- B4-5: 碎裂环更新
    if self.breakFrags_ then
        for i = #self.breakFrags_, 1, -1 do
            local f = self.breakFrags_[i]
            f.age = f.age + dt
            if f.age >= f.life then
                table.remove(self.breakFrags_, i)
            else
                f.x = f.x + f.vx * dt
                f.y = f.y + f.vy * dt
                f.vy = f.vy + 150 * dt
            end
        end
    end
    -- B4-6: 电弧更新
    if self.lightnings_ then
        for i = #self.lightnings_, 1, -1 do
            local l = self.lightnings_[i]
            l.age = l.age + dt
            if l.age >= l.life then
                table.remove(self.lightnings_, i)
            end
        end
    end
    -- 音符粒子更新
    if self.notes_ then
        for i = #self.notes_, 1, -1 do
            local n = self.notes_[i]
            n.age = n.age + dt
            if n.age >= n.life then
                table.remove(self.notes_, i)
            else
                n.x = n.x + n.vx * dt
                n.y = n.y + n.vy * dt
                n.vy = n.vy + 50 * dt  -- 轻微重力
                n.rot = n.rot + n.rotSpeed * dt
            end
        end
    end
end

function ParticleWidget:Render(nvg)
    if not self.enabled_ then return end
    -- 全屏闪光（最底层）
    if self.flash_ then
        local t = self.flash_.age / self.flash_.life
        local a = math.floor(self.flash_.alpha * (1 - t))
        local layout = self:GetAbsoluteLayout()
        if layout then
            nvgBeginPath(nvg)
            nvgRect(nvg, layout.x, layout.y, layout.w, layout.h)
            nvgFillColor(nvg, nvgRGBA(255, 255, 255, a))
            nvgFill(nvg)
        end
    end

    -- 冲击波
    for _, s in ipairs(self.shockwaves_) do
        local t = s.age / s.life
        local alpha = math.floor(200 * (1 - t))
        local lw = s.thick and (3.5 * (1 - t) + 1.0) or (2.5 * (1 - t) + 0.5)
        nvgBeginPath(nvg)
        nvgCircle(nvg, s.cx, s.cy, s.radius)
        nvgStrokeColor(nvg, nvgRGBA(s.color[1], s.color[2], s.color[3], alpha))
        nvgStrokeWidth(nvg, lw)
        nvgStroke(nvg)
        -- 主冲击波额外光晕
        if s.thick and t < 0.5 then
            local ga = math.floor(60 * (1 - t * 2))
            nvgBeginPath(nvg)
            nvgCircle(nvg, s.cx, s.cy, s.radius)
            nvgStrokeColor(nvg, nvgRGBA(255, 255, 255, ga))
            nvgStrokeWidth(nvg, lw + 2)
            nvgStroke(nvg)
        end
    end

    -- 弧波（从攻击者到受击者的弧形线条）
    for _, w in ipairs(self.arcWaves_) do
        local t = w.age / w.life
        local alpha = math.floor(220 * (1 - t))
        local midX = (w.fromX + w.toX) * 0.5
        local midY = math.min(w.fromY, w.toY) - 35 - 25 * (1 - t)
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, w.fromX, w.fromY)
        local steps = 10
        for i = 1, steps do
            local s = i / steps
            local ix = (1-s)*(1-s)*w.fromX + 2*(1-s)*s*midX + s*s*w.toX
            local iy = (1-s)*(1-s)*w.fromY + 2*(1-s)*s*midY + s*s*w.toY
            nvgLineTo(nvg, ix, iy)
        end
        local baseWidth = w.thick and 3.5 or 2.0
        nvgStrokeColor(nvg, nvgRGBA(w.color[1], w.color[2], w.color[3], alpha))
        nvgStrokeWidth(nvg, baseWidth * (1 - t * 0.4))
        nvgStroke(nvg)
        -- 主弧波白色内芯
        if w.thick and t < 0.6 then
            nvgBeginPath(nvg)
            nvgMoveTo(nvg, w.fromX, w.fromY)
            for i = 1, steps do
                local s = i / steps
                local ix = (1-s)*(1-s)*w.fromX + 2*(1-s)*s*midX + s*s*w.toX
                local iy = (1-s)*(1-s)*w.fromY + 2*(1-s)*s*midY + s*s*w.toY
                nvgLineTo(nvg, ix, iy)
            end
            nvgStrokeColor(nvg, nvgRGBA(255, 255, 255, math.floor(alpha * 0.4)))
            nvgStrokeWidth(nvg, 1.5)
            nvgStroke(nvg)
        end
    end

    -- 普通粒子 + 螺旋粒子
    for _, p in ipairs(self.particles_) do
        local alpha = math.floor(255 * (1 - p.age / p.life))
        local s = p.size * (1 - p.age / p.life * 0.5)
        nvgBeginPath(nvg)
        nvgCircle(nvg, p.x, p.y, s)
        nvgFillColor(nvg, nvgRGBA(p.color[1], p.color[2], p.color[3], alpha))
        nvgFill(nvg)
    end

    -- B4-4: 盾形护罩（方向区分）
    if self.shield_ then
        local sh = self.shield_
        local t = sh.age / sh.life
        -- 出现阶段(0~0.15)：扩展，中间(0.15~0.35)：闪亮，消散(0.35~1)：淡出
        local alpha
        if t < 0.2 then
            alpha = math.floor(100 * (t / 0.2))
        else
            alpha = math.floor(100 * (1 - (t - 0.2) / 0.8))
        end
        -- 受击闪亮
        local flashBoost = 0
        if math.abs(sh.age - sh.flashAt) < 0.06 then
            flashBoost = 140
        end
        local hw = sh.w * 0.5
        -- 玩家护罩面向右侧（朝敌人），敌方护罩面向左侧（朝玩家）
        local arcStart, arcEnd
        if sh.side == "enemy" then
            -- 敌方：弧形开口朝左 (面向玩家)
            arcStart = math.pi * 0.4
            arcEnd = math.pi * 1.6
        else
            -- 玩家：弧形开口朝右 (面向敌人)
            arcStart = -math.pi * 0.6
            arcEnd = math.pi * 0.6
        end
        -- 护罩颜色：玩家蓝色，敌方红紫色
        local sr, sg, sb = 68, 136, 255
        if sh.side == "enemy" then sr, sg, sb = 200, 80, 120 end
        -- 弧形护罩
        nvgBeginPath(nvg)
        nvgArc(nvg, sh.cx, sh.cy, hw, arcStart, arcEnd, NVG_CW)
        nvgStrokeColor(nvg, nvgRGBA(sr, sg, sb, math.min(255, alpha + flashBoost)))
        nvgStrokeWidth(nvg, 3.5)
        nvgStroke(nvg)
        -- 外层光晕
        if t < 0.5 then
            nvgBeginPath(nvg)
            nvgArc(nvg, sh.cx, sh.cy, hw + 3, arcStart, arcEnd, NVG_CW)
            nvgStrokeColor(nvg, nvgRGBA(sr, sg, sb, math.floor(alpha * 0.3)))
            nvgStrokeWidth(nvg, 5)
            nvgStroke(nvg)
        end
        -- 内部填充
        nvgBeginPath(nvg)
        nvgArc(nvg, sh.cx, sh.cy, hw * 0.88, arcStart * 0.9, arcEnd * 0.9, NVG_CW)
        nvgClosePath(nvg)
        nvgFillColor(nvg, nvgRGBA(sr, sg, sb, math.min(120, math.floor(alpha * 0.35) + flashBoost)))
        nvgFill(nvg)
    end

    -- B4-5: 蓄力碎裂碎片
    if self.breakFrags_ then
        for _, f in ipairs(self.breakFrags_) do
            local t = f.age / f.life
            local alpha = math.floor(200 * (1 - t))
            local s = f.size * (1 - t * 0.3)
            nvgSave(nvg)
            nvgTranslate(nvg, f.x, f.y)
            nvgRotate(nvg, f.angle + f.age * 6)
            -- 弧形碎片（代替矩形）
            nvgBeginPath(nvg)
            nvgArc(nvg, 0, 0, s, 0, math.pi * 0.4, NVG_CW)
            nvgStrokeColor(nvg, nvgRGBA(212, 165, 255, alpha))
            nvgStrokeWidth(nvg, 2.5)
            nvgStroke(nvg)
            nvgRestore(nvg)
        end
    end

    -- B4-6: 反击电弧
    if self.lightnings_ then
        for _, l in ipairs(self.lightnings_) do
            local t = l.age / l.life
            local alpha = math.floor(220 * (1 - t))
            if #l.nodes >= 2 then
                nvgBeginPath(nvg)
                nvgMoveTo(nvg, l.nodes[1].x, l.nodes[1].y)
                for ni = 2, #l.nodes do
                    nvgLineTo(nvg, l.nodes[ni].x, l.nodes[ni].y)
                end
                nvgStrokeColor(nvg, nvgRGBA(255, 255, 100, alpha))
                nvgStrokeWidth(nvg, 2 * (1 - t * 0.5))
                nvgStroke(nvg)
                -- 明亮内芯
                nvgBeginPath(nvg)
                nvgMoveTo(nvg, l.nodes[1].x, l.nodes[1].y)
                for ni = 2, #l.nodes do
                    nvgLineTo(nvg, l.nodes[ni].x, l.nodes[ni].y)
                end
                nvgStrokeColor(nvg, nvgRGBA(255, 255, 255, math.floor(alpha * 0.6)))
                nvgStrokeWidth(nvg, 1)
                nvgStroke(nvg)
            end
        end
    end
    -- 音符粒子（乐队主题）
    if self.notes_ then
        for _, n in ipairs(self.notes_) do
            local t = n.age / n.life
            local alpha = math.floor(240 * (1 - t))
            local s = n.size * (1 - t * 0.3)
            nvgSave(nvg)
            nvgTranslate(nvg, n.x, n.y)
            nvgRotate(nvg, n.rot)
            nvgFillColor(nvg, nvgRGBA(n.color[1], n.color[2], n.color[3], alpha))
            if n.noteType == 1 then
                -- 八分音符：椭圆符头 + 符杆 + 符尾
                nvgBeginPath(nvg)
                nvgEllipse(nvg, 0, 0, s * 0.45, s * 0.35)
                nvgFill(nvg)
                nvgBeginPath(nvg)
                nvgRect(nvg, s * 0.35, -s * 1.2, 1.5, s * 1.2)
                nvgFill(nvg)
                nvgBeginPath(nvg)
                nvgMoveTo(nvg, s * 0.35 + 1.5, -s * 1.2)
                nvgLineTo(nvg, s * 0.35 + 1.5 + s * 0.3, -s * 0.7)
                nvgStrokeColor(nvg, nvgRGBA(n.color[1], n.color[2], n.color[3], alpha))
                nvgStrokeWidth(nvg, 1.5)
                nvgStroke(nvg)
            elseif n.noteType == 2 then
                -- 四分音符：实心符头 + 符杆
                nvgBeginPath(nvg)
                nvgEllipse(nvg, 0, 0, s * 0.45, s * 0.35)
                nvgFill(nvg)
                nvgBeginPath(nvg)
                nvgRect(nvg, s * 0.35, -s * 1.2, 1.5, s * 1.2)
                nvgFill(nvg)
            else
                -- 双八分音符（连旗）
                nvgBeginPath(nvg)
                nvgEllipse(nvg, -s * 0.25, 0, s * 0.35, s * 0.28)
                nvgFill(nvg)
                nvgBeginPath(nvg)
                nvgEllipse(nvg, s * 0.45, 0, s * 0.35, s * 0.28)
                nvgFill(nvg)
                -- 两条符杆 + 横梁
                nvgBeginPath(nvg)
                nvgRect(nvg, -s * 0.25 + s * 0.3, -s * 1.1, 1.5, s * 1.1)
                nvgFill(nvg)
                nvgBeginPath(nvg)
                nvgRect(nvg, s * 0.45 + s * 0.3, -s * 1.1, 1.5, s * 1.1)
                nvgFill(nvg)
                nvgBeginPath(nvg)
                nvgRect(nvg, -s * 0.25 + s * 0.3, -s * 1.1, s * 0.7 + 3, 2)
                nvgFill(nvg)
            end
            nvgRestore(nvg)
        end
    end
end

return ParticleWidget

