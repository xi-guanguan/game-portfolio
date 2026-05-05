# Remotion 动画理念 → NanoVG/Lua 转译指南

> Remotion 是 React 视频框架，但它的动画设计理念是通用的。
> 本文档把 Remotion 的核心模式翻译成我们 NanoVG + Lua 的等价写法。
> 最后更新：2026-03-19

---

## 一、核心对照表

| Remotion 概念 | 我们的等价物 | 说明 |
|--------------|------------|------|
| `useCurrentFrame()` | `HandleUpdate` 中的 `elapsed` 累计时间 | 帧驱动 vs 时间驱动 |
| `interpolate(frame, [a,b], [c,d])` | `lerp(t, from, to)` + easing | 值映射 |
| `spring({ frame, fps, config })` | 自写 spring 函数 | 物理弹簧动画 |
| `<Sequence from={x}>` | `if elapsed > delay then ...` | 延迟出现 |
| `<Series>` | 按 elapsed 阶段判断 | 依次播放 |
| `Easing.inOut(Easing.quad)` | `easeInOutQuad(t)` | 缓动函数 |
| `extrapolateRight: "clamp"` | `math.min(1, t)` | 钳位 |
| `durationInFrames` | `duration`（秒） | 时长单位不同 |

---

## 二、核心模式转译

### 模式 1：基础插值 (interpolate)

**Remotion**:
```tsx
const opacity = interpolate(frame, [0, 30], [0, 1], {
    easing: Easing.out(Easing.quad),
    extrapolateRight: "clamp",
});
```

**Lua 等价**:
```lua
-- 通用插值函数
function interpolate(value, inputRange, outputRange, easing)
    easing = easing or function(t) return t end
    local t = (value - inputRange[1]) / (inputRange[2] - inputRange[1])
    t = math.max(0, math.min(1, t))  -- clamp
    t = easing(t)
    return outputRange[1] + (outputRange[2] - outputRange[1]) * t
end

-- 使用
local opacity = interpolate(elapsed, {0, 0.5}, {0, 1}, easeOutQuad)
```

### 模式 2：Spring 弹簧动画

**Remotion**:
```tsx
const scale = spring({ frame, fps, config: { damping: 20, stiffness: 200 } });
```

**Lua 等价**（简化的临界阻尼弹簧）:
```lua
-- 弹簧动画（阻尼弹簧系统）
-- 返回 0→1 的值，带有弹性过冲
function springAnimation(elapsed, config)
    config = config or {}
    local damping   = config.damping or 10
    local stiffness = config.stiffness or 100
    local mass      = config.mass or 1
    
    -- 简化模拟：用指数衰减正弦波近似
    local omega = math.sqrt(stiffness / mass)       -- 自然频率
    local zeta  = damping / (2 * math.sqrt(stiffness * mass)) -- 阻尼比
    
    if zeta >= 1 then
        -- 过阻尼/临界阻尼：无振荡
        local decay = math.exp(-omega * zeta * elapsed)
        return 1 - decay * (1 + omega * zeta * elapsed)
    else
        -- 欠阻尼：有振荡（弹性效果）
        local omegaD = omega * math.sqrt(1 - zeta * zeta)
        local decay = math.exp(-omega * zeta * elapsed)
        return 1 - decay * (math.cos(omegaD * elapsed) 
               + (zeta * omega / omegaD) * math.sin(omegaD * elapsed))
    end
end

-- 常用配置
SPRING_SMOOTH = { damping = 200 }                  -- 平滑，无弹跳
SPRING_SNAPPY = { damping = 20, stiffness = 200 }  -- 敏捷，微弹
SPRING_BOUNCY = { damping = 8 }                     -- 弹跳入场
SPRING_HEAVY  = { damping = 15, stiffness = 80, mass = 2 } -- 沉重
```

### 模式 3：序列编排 (Sequence)

**Remotion**:
```tsx
<Sequence from={0} durationInFrames={30}><FadeIn /></Sequence>
<Sequence from={30} durationInFrames={45}><SlideIn /></Sequence>
<Sequence from={60} durationInFrames={30}><ScaleUp /></Sequence>
```

**Lua 等价**:
```lua
-- 动画序列系统
function createSequence(steps)
    return {
        steps = steps,
        -- steps 格式: { {delay, duration, animFn}, ... }
    }
end

function updateSequence(seq, elapsed)
    for _, step in ipairs(seq.steps) do
        local localT = elapsed - step.delay
        if localT >= 0 and localT <= step.duration then
            local progress = math.min(1, localT / step.duration)
            step.animFn(progress)  -- 调用动画函数，传入 0~1 进度
        elseif localT > step.duration then
            step.animFn(1)  -- 已完成，保持终态
        end
    end
end

-- 使用示例
local cardEntrance = createSequence({
    { delay = 0.0, duration = 0.3, animFn = function(t)
        cardAlpha = easeOutQuad(t)
    end },
    { delay = 0.2, duration = 0.4, animFn = function(t)
        cardScale = interpolate(springAnimation(t * 2, SPRING_BOUNCY), 
                                {0,1}, {0.5, 1.0})
    end },
    { delay = 0.5, duration = 0.2, animFn = function(t)
        glowAlpha = easeOutQuad(t) * 0.6
    end },
})
```

### 模式 4：转场 (Transitions)

**Remotion** 有 fade、slide、wipe、flip、clockWipe 等转场。

**Lua 等价**（常用转场）:
```lua
-- 淡入淡出转场
function transitionFade(t)
    -- t: 0=全A, 1=全B
    return { alphaA = 1 - t, alphaB = t }
end

-- 滑动转场
function transitionSlide(t, direction, width)
    direction = direction or "from-right"
    if direction == "from-right" then
        return { offsetA = -t * width, offsetB = (1-t) * width }
    elseif direction == "from-left" then
        return { offsetA = t * width, offsetB = -(1-t) * width }
    end
end

-- 缩放转场
function transitionZoom(t)
    return {
        scaleA = 1 + t * 0.3,  alphaA = 1 - t,
        scaleB = 0.7 + t * 0.3, alphaB = t,
    }
end
```

### 模式 5：交错延迟 (Stagger)

**Remotion**:
```tsx
{items.map((item, i) => (
    <Sequence from={i * 5} key={i}>
        <AnimatedItem item={item} />
    </Sequence>
))}
```

**Lua 等价**:
```lua
local STAGGER_DELAY = 0.06  -- 每项延迟60ms

for i, item in ipairs(items) do
    local itemDelay = (i - 1) * STAGGER_DELAY
    local itemElapsed = math.max(0, elapsed - itemDelay)
    local t = math.min(1, itemElapsed / 0.3)  -- 每项动画持续 300ms
    
    -- 从右侧滑入 + 淡入
    local alpha = easeOutQuad(t)
    local offsetX = (1 - easeOutQuad(t)) * 40
    
    nvgGlobalAlpha(vg, alpha)
    drawItem(vg, item, baseX + offsetX, baseY + (i-1) * itemH)
end
nvgGlobalAlpha(vg, 1)
```

### 模式 6：进出动画配对 (Enter/Exit)

**Remotion**:
```tsx
const enter = spring({ frame, fps });
const exit = spring({ frame, fps, delay: durationInFrames - 30 });
const scale = enter - exit;
```

**Lua 等价**:
```lua
-- 进场 + 退场组合
function enterExitAnimation(elapsed, totalDuration, enterDur, exitDur)
    -- 进场
    local enterT = math.min(1, elapsed / enterDur)
    local enter = springAnimation(enterT * 2, SPRING_SNAPPY)
    
    -- 退场
    local exitStart = totalDuration - exitDur
    local exitT = math.max(0, (elapsed - exitStart) / exitDur)
    exitT = math.min(1, exitT)
    local exit = easeInQuad(exitT)
    
    return enter * (1 - exit)  -- 组合
end
```

---

## 三、Remotion 的关键教训

### 1. 不要用 CSS/定时器做动画
Remotion 严格禁止 CSS transition 和 animation。我们的等价教训：
- 不要用 `setTimeout` 或独立定时器驱动动画
- 所有动画都在 `HandleUpdate` / `NanoVGRender` 中基于 `elapsed` 计算
- 保证动画是确定性的（给相同的 elapsed，输出相同的画面）

### 2. 秒为单位，帧为精度
Remotion 用 fps 把秒换成帧。我们反过来：
- 设计时按**秒**思考（0.3秒飞入，0.5秒弹跳）
- 运行时用 `dt`（deltaTime）累加
- NanoVG 渲染约 60fps，所以 1秒 ≈ 60帧

### 3. Clamp 永远要加
Remotion 需要显式写 `extrapolateRight: "clamp"`。
我们的代码中 **`math.min(1, math.max(0, t))`** 要成为肌肉记忆。

---

## 四、工具函数模板

```lua
-- ============================================
-- 动画工具函数（可直接复制到项目中使用）
-- ============================================

local AnimUtils = {}

-- 基础插值（带 clamp + easing）
function AnimUtils.interpolate(value, inMin, inMax, outMin, outMax, easingFn)
    local t = (value - inMin) / (inMax - inMin)
    t = math.max(0, math.min(1, t))
    if easingFn then t = easingFn(t) end
    return outMin + (outMax - outMin) * t
end

-- 简易 Tween 管理器
AnimUtils.tweens = {}

function AnimUtils.tween(id, target, duration, easingFn, onUpdate, onComplete)
    AnimUtils.tweens[id] = {
        elapsed = 0,
        duration = duration,
        easing = easingFn or easeOutQuad,
        onUpdate = onUpdate,
        onComplete = onComplete,
        done = false,
    }
end

function AnimUtils.updateTweens(dt)
    for id, tw in pairs(AnimUtils.tweens) do
        if not tw.done then
            tw.elapsed = tw.elapsed + dt
            local t = math.min(1, tw.elapsed / tw.duration)
            local easedT = tw.easing(t)
            tw.onUpdate(easedT)
            if t >= 1 then
                tw.done = true
                if tw.onComplete then tw.onComplete() end
            end
        end
    end
end

function AnimUtils.cancelTween(id)
    AnimUtils.tweens[id] = nil
end

return AnimUtils
```

---

## 参考来源

- [Remotion Skills — animations.md](https://www.remotion.dev/docs/ai/skills)
- [Remotion Skills — timing.md（Spring 物理动画）](https://www.remotion.dev/docs/the-fundamentals)
- [Remotion Skills — sequencing.md](https://www.remotion.dev/docs/ai/skills)
- [Remotion Skills — transitions.md](https://www.remotion.dev/docs/ai/skills)
