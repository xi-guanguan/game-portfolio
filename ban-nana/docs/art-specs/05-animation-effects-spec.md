# 搬nana 动效与动画规范

> 所有视觉动效的参数标准：缓动曲线、粒子系统、状态动画、反馈特效。
> 所有动效由代码实现，素材本身保持静态。

---

## 一、核心动效原则

### 1.1 动效哲学

- **轻盈治愈**：动效服务于"零压力经营"氛围，拒绝激烈/急促/刺激感
- **功能性优先**：每个动效必须传达明确信息（收获成功/解锁完成/金币入账）
- **克制数量**：同屏动效不超过 5 种，避免视觉混乱
- **代码实现**：所有动效通过 NanoVG transform + alpha 动画实现，不依赖外部资源

### 1.2 全局动画参数

```lua
local Anim = {
    -- 缓动函数
    easeOutQuad  = function(t) return 1 - (1 - t) * (1 - t) end,
    easeOutBack  = function(t) local c = 1.7; return 1 + (c + 1) * math.pow(t - 1, 3) + c * math.pow(t - 1, 2) end,
    easeInOutCubic = function(t) return t < 0.5 and 4 * t * t * t or 1 - math.pow(-2 * t + 2, 3) / 2 end,

    -- 时长标准（秒）
    INSTANT    = 0.1,   -- 瞬时反馈（按钮按下）
    QUICK      = 0.2,   -- 快速过渡（收集反馈）
    NORMAL     = 0.35,  -- 常规动画（弹窗出入）
    SLOW       = 0.6,   -- 缓慢动画（解锁展开）
    BREATHE    = 2.0,   -- 呼吸循环（idle微动）
}
```

---

## 二、角色动画

### 2.1 呼吸微动（Idle Breathing）

```lua
-- 所有站立角色的默认动画
-- body scaleY: 1.0 ↔ 1.02，周期 2s
function getBreathScale(timer)
    return 1.0 + math.sin(timer * math.pi) * 0.02
end

-- 应用到渲染
function renderCharacterIdle(vg, x, y, timer)
    local breathScale = getBreathScale(timer)
    nvgSave(vg)
    nvgTranslate(vg, x, y)
    nvgScale(vg, 1.0, breathScale)
    nvgTranslate(vg, -x, -y)
    -- ... 绘制角色 ...
    nvgRestore(vg)
end
```

### 2.2 走路弹跳

```lua
-- 走路时身体上下微弹 + 肢体摆动
-- 详见 02-character-rendering-spec.md §六

-- 弹跳高度: ±2px, 周期 0.4s
-- 肢体摆幅: ±6px
-- 身体微倾: ±3° (朝移动方向)
```

### 2.3 搬运动画

```lua
-- 头顶物品随走路微微晃动
function getCarryBounce(walkCycle)
    -- 物品比身体弹跳延迟 0.05s，且幅度略大
    return math.abs(math.sin(walkCycle * 2 - 0.3)) * 3
end

-- 拾取物品动画: 物品从地面飞到头顶
function animatePickup(item, startX, startY, endX, endY, duration)
    return {
        startX = startX, startY = startY,
        endX = endX, endY = endY,
        timer = 0,
        duration = duration or 0.25,
        easing = Anim.easeOutBack,  -- 带回弹的弧线
    }
end
```

### 2.4 睡眠 Zzz 动画

```lua
-- 睡着的角色/动物头顶浮动 Z 字母
local function drawSleepZzz(vg, x, y, timer)
    local zCount = 3
    for i = 1, zCount do
        local age = (timer + (i - 1) * 0.8) % (zCount * 0.8)
        local t = age / (zCount * 0.8)  -- 0→1 生命周期

        local zx = x + t * 15
        local zy = y - t * 25
        local alpha = 255 * (1 - t)
        local size = 14 + t * 8

        nvgFontFace(vg, "sans")
        nvgFontSize(vg, size)
        nvgTextAlign(vg, NVG_ALIGN_CENTER | NVG_ALIGN_MIDDLE)
        nvgFillColor(vg, nvgRGBA(150, 150, 200, alpha))
        nvgText(vg, zx, zy, "Z")
    end
end
```

---

## 三、经济动效

### 3.1 金币飘字（收入反馈）

```lua
--- 收银台收钱 / 顾客付款时的 "+5" 飘字
--- 从收银台飘向 HUD 金币位置
function updateFloatingText(ft, dt)
    ft.timer = ft.timer + dt
    local t = math.min(ft.timer / ft.duration, 1.0)
    local et = Anim.easeOutQuad(t)

    -- 位置：抛物线弧线
    ft.x = ft.startX + (ft.targetX - ft.startX) * et
    ft.y = ft.startY + (ft.targetY - ft.startY) * et - math.sin(t * math.pi) * 40

    -- 缩放：先放大后缩小
    ft.scale = 1.0 + math.sin(t * math.pi) * 0.3

    -- 透明度：最后 20% 淡出
    ft.alpha = t > 0.8 and 255 * (1 - (t - 0.8) / 0.2) or 255

    return t >= 1.0  -- 返回是否结束
end

function drawFloatingText(vg, ft)
    nvgSave(vg)
    nvgTranslate(vg, ft.x, ft.y)
    nvgScale(vg, ft.scale, ft.scale)
    nvgFontFace(vg, "impact")
    nvgFontSize(vg, 24)
    nvgTextAlign(vg, NVG_ALIGN_CENTER | NVG_ALIGN_MIDDLE)
    nvgFillColor(vg, nvgRGBA(100, 180, 60, ft.alpha))  -- 绿色
    nvgText(vg, 0, 0, ft.text)
    nvgRestore(vg)
end
```

### 3.2 钞票吸入/吸出动画

```lua
--- 解锁时：钞票从玩家飞向解锁点
--- 收银时：钞票从收银台飞向玩家
function createBillFlyAnimation(startX, startY, endX, endY)
    return {
        x = startX, y = startY,
        endX = endX, endY = endY,
        timer = 0,
        duration = 0.4,
        rotation = math.random() * 360,        -- 随机初始旋转
        rotSpeed = (math.random() - 0.5) * 720, -- 飞行中旋转
    }
end

function drawFlyingBill(vg, bill)
    local t = math.min(bill.timer / bill.duration, 1.0)
    local et = Anim.easeInOutCubic(t)

    local x = bill.x + (bill.endX - bill.x) * et
    local y = bill.y + (bill.endY - bill.y) * et - math.sin(t * math.pi) * 20
    local rot = bill.rotation + bill.rotSpeed * t
    local scale = 1.0 - t * 0.3  -- 飞行中缩小

    nvgSave(vg)
    nvgTranslate(vg, x, y)
    nvgRotate(vg, math.rad(rot))
    nvgScale(vg, scale, scale)
    drawBillIcon(vg, 0, 0, 8)
    nvgRestore(vg)
end
```

### 3.3 解锁气泡价格递减

```lua
--- 解锁时：价格数字逐渐减少 + 气泡缩放抖动
function updateUnlockProgress(unlock, dt, drainRate)
    if unlock.remaining > 0 then
        local drain = drainRate * dt
        unlock.remaining = math.max(0, unlock.remaining - drain)

        -- 气泡抖动（每次扣款触发微小振动）
        unlock.shake = math.sin(unlock.timer * 30) * 2
        unlock.timer = unlock.timer + dt

        -- 每扣除一定金额，发射一张钞票
        unlock.billAccum = unlock.billAccum + drain
        if unlock.billAccum >= 5 then  -- 每 5 元一张
            unlock.billAccum = unlock.billAccum - 5
            -- 创建钞票飞出动画
            return true  -- 需要发射钞票
        end
    end
    return false
end
```

---

## 四、收获与生产动效

### 4.1 收获星星粒子

```lua
--- 作物收割时爆出金色星星
function createHarvestParticles(cx, cy, count)
    local particles = {}
    for i = 1, count do
        local angle = math.random() * math.pi * 2
        local speed = 30 + math.random() * 50
        table.insert(particles, {
            x = cx, y = cy,
            vx = math.cos(angle) * speed,
            vy = math.sin(angle) * speed - 40,  -- 初始向上
            gravity = 80,                          -- 下落加速度
            alpha = 255,
            size = 4 + math.random() * 4,
            rotation = math.random() * 360,
            timer = 0,
            lifetime = 0.5 + math.random() * 0.3,
        })
    end
    return particles
end

function drawStarParticle(vg, p)
    nvgSave(vg)
    nvgTranslate(vg, p.x, p.y)
    nvgRotate(vg, math.rad(p.rotation))

    -- 四角星形
    nvgBeginPath(vg)
    local s = p.size
    nvgMoveTo(vg, 0, -s)        -- 上
    nvgLineTo(vg, s * 0.3, -s * 0.3)
    nvgLineTo(vg, s, 0)          -- 右
    nvgLineTo(vg, s * 0.3, s * 0.3)
    nvgLineTo(vg, 0, s)          -- 下
    nvgLineTo(vg, -s * 0.3, s * 0.3)
    nvgLineTo(vg, -s, 0)         -- 左
    nvgLineTo(vg, -s * 0.3, -s * 0.3)
    nvgClosePath(vg)

    nvgFillColor(vg, nvgRGBA(255, 220, 50, p.alpha))
    nvgFill(vg)

    nvgRestore(vg)
end
```

### 4.2 作物成熟闪光

```lua
--- 成熟作物的提示闪光（缓慢呼吸脉动）
function drawReadySparkle(vg, cx, cy, timer)
    -- 周期性闪光环
    local alpha = 100 + math.sin(timer * 3) * 80  -- 20~180 脉动
    local scale = 1.0 + math.sin(timer * 3) * 0.15

    nvgSave(vg)
    nvgTranslate(vg, cx, cy)
    nvgScale(vg, scale, scale)

    -- 光环
    local paint = nvgRadialGradient(vg,
        0, 0, 4, 16,
        nvgRGBA(255, 230, 50, alpha),
        nvgRGBA(255, 230, 50, 0)
    )
    nvgBeginPath(vg)
    nvgCircle(vg, 0, 0, 16)
    nvgFillPaint(vg, paint)
    nvgFill(vg)

    nvgRestore(vg)
end
```

### 4.3 机器加工动画

```lua
--- 微波炉加工：内部灯光闪烁 + 轻微抖动
function animateMachineWorking(vg, cx, cy, timer)
    -- 抖动 ±1px
    local shakeX = math.sin(timer * 20) * 1
    local shakeY = math.cos(timer * 25) * 0.5

    -- 内部光照闪烁
    local glowAlpha = 60 + math.sin(timer * 8) * 40  -- 20~100 脉动

    return shakeX, shakeY, glowAlpha
end

--- 酸奶机：搅拌旋转
function animateYogurtSpinner(timer)
    return timer * 180  -- 每秒旋转 180 度
end
```

---

## 五、过渡动效

### 5.1 弹窗出入

```lua
--- 弹窗弹入：从 scale=0.8 + alpha=0 → scale=1.0 + alpha=255
function animatePopupIn(popup, dt)
    popup.timer = popup.timer + dt
    local t = math.min(popup.timer / Anim.NORMAL, 1.0)
    local et = Anim.easeOutBack(t)

    popup.scale = 0.8 + 0.2 * et
    popup.alpha = 255 * math.min(t / 0.5, 1.0)  -- 前半段淡入
end

--- 弹窗弹出：scale=1.0 → 0.85 + alpha→0
function animatePopupOut(popup, dt)
    popup.timer = popup.timer + dt
    local t = math.min(popup.timer / Anim.QUICK, 1.0)

    popup.scale = 1.0 - 0.15 * t
    popup.alpha = 255 * (1 - t)
end
```

### 5.2 解锁展开

```lua
--- 解锁完成：遮罩消散 + 内容从 scale=0 弹出
function animateUnlockReveal(area, dt)
    area.unlockTimer = area.unlockTimer + dt
    local t = math.min(area.unlockTimer / Anim.SLOW, 1.0)

    -- 遮罩透明度下降
    area.maskAlpha = 120 * (1 - t)

    -- 内容物弹入
    if t > 0.3 then
        local contentT = (t - 0.3) / 0.7
        local et = Anim.easeOutBack(contentT)
        area.contentScale = et
    else
        area.contentScale = 0
    end
end
```

---

## 六、粒子系统框架

### 6.1 通用粒子管理器

```lua
local ParticleManager = {
    particles = {},
    MAX_PARTICLES = 100,
}

function ParticleManager:emit(config)
    for i = 1, config.count do
        if #self.particles >= self.MAX_PARTICLES then break end

        local angle = (config.angleMin or 0) + math.random() * ((config.angleMax or 360) - (config.angleMin or 0))
        local speed = (config.speedMin or 20) + math.random() * ((config.speedMax or 60) - (config.speedMin or 20))

        table.insert(self.particles, {
            x = config.x + (math.random() - 0.5) * (config.spreadX or 0),
            y = config.y + (math.random() - 0.5) * (config.spreadY or 0),
            vx = math.cos(math.rad(angle)) * speed,
            vy = math.sin(math.rad(angle)) * speed,
            gravity = config.gravity or 0,
            alpha = 255,
            size = (config.sizeMin or 3) + math.random() * ((config.sizeMax or 6) - (config.sizeMin or 3)),
            color = config.color,
            timer = 0,
            lifetime = (config.lifetimeMin or 0.3) + math.random() * ((config.lifetimeMax or 0.8) - (config.lifetimeMin or 0.3)),
            drawFn = config.drawFn,
        })
    end
end

function ParticleManager:update(dt)
    for i = #self.particles, 1, -1 do
        local p = self.particles[i]
        p.timer = p.timer + dt
        if p.timer >= p.lifetime then
            table.remove(self.particles, i)
        else
            p.vy = p.vy + (p.gravity or 0) * dt
            p.x = p.x + p.vx * dt
            p.y = p.y + p.vy * dt
            p.alpha = 255 * (1 - p.timer / p.lifetime)
        end
    end
end

function ParticleManager:render(vg)
    for _, p in ipairs(self.particles) do
        if p.drawFn then
            p.drawFn(vg, p)
        else
            -- 默认：圆形粒子
            nvgBeginPath(vg)
            nvgCircle(vg, p.x, p.y, p.size)
            local r, g, b = p.color[1], p.color[2], p.color[3]
            nvgFillColor(vg, nvgRGBA(r, g, b, p.alpha))
            nvgFill(vg)
        end
    end
end
```

### 6.2 预设粒子配置

```lua
-- 收获星星
ParticlePresets.harvest = {
    count = 8,
    color = {255, 220, 50},
    speedMin = 30, speedMax = 80,
    gravity = 80,
    sizeMin = 3, sizeMax = 6,
    lifetimeMin = 0.4, lifetimeMax = 0.7,
    drawFn = drawStarParticle,
}

-- 解锁庆祝
ParticlePresets.celebrate = {
    count = 15,
    color = {255, 215, 0},
    speedMin = 50, speedMax = 120,
    angleMin = 200, angleMax = 340,  -- 向上扇形
    gravity = 60,
    sizeMin = 2, sizeMax = 5,
    lifetimeMin = 0.6, lifetimeMax = 1.0,
}

-- 唤醒涟漪
ParticlePresets.wakeUp = {
    count = 6,
    color = {255, 255, 200},
    speedMin = 15, speedMax = 30,
    gravity = 0,
    sizeMin = 2, sizeMax = 4,
    lifetimeMin = 0.3, lifetimeMax = 0.5,
}
```

---

## 七、动画时间轴速查

| 动效 | 时长 | 缓动 | 触发条件 |
|------|------|------|---------|
| 呼吸微动 | 2.0s 循环 | sin | 角色 idle 状态 |
| 走路弹跳 | 0.4s 循环 | sin | 角色 walking |
| 拾取飞入 | 0.25s | easeOutBack | 路过成熟作物 |
| 物品上架 | 0.3s | easeOutQuad | 停留在货架旁 |
| 金币飘字 | 0.8s | easeOutQuad | 收银/收集金币 |
| 钞票飞行 | 0.4s | easeInOutCubic | 解锁扣款/收银 |
| 弹窗弹入 | 0.35s | easeOutBack | 打开弹窗 |
| 弹窗弹出 | 0.2s | linear | 关闭弹窗 |
| 解锁展开 | 0.6s | easeOutBack | 解锁完成 |
| 收获星星 | 0.4~0.7s | 物理(重力) | 收割作物 |
| 成熟闪光 | 2.0s 循环 | sin 脉动 | 作物成熟状态 |
| 机器抖动 | 持续 | 高频 sin | 机器加工中 |
| 睡眠 Zzz | 持续循环 | 线性上浮 | 角色/动物睡眠 |
| 按钮按下 | 0.1s | 即时 | 触摸按钮 |
| 眨眼 | 0.15s | 即时 | 随机 3~5s 触发 |

---

## 八、性能注意事项

- 同屏粒子上限 **100 个**，超出时回收最老粒子
- 动画更新统一在 `HandleUpdate` 中计算，渲染在 `HandleNanoVGRender` 中执行
- 非可见区域的动画暂停更新（视口裁剪）
- sin/cos 计算使用查表优化（如需）
- 复杂缓动函数每帧只调用一次，缓存结果

---

*版本: v1.0*
*创建日期: 2026-04-09*
*依据: nanovg-技法-02(参数阈值) + nanovg-技法-06(踩坑) + game-brief 交互设计*
