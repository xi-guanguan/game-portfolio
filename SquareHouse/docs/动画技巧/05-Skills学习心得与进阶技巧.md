# Skills 学习心得与进阶技巧

> 从 Remotion Best Practices + Frontend Design + 其他 Claude Code Skills 提炼的可用知识。
> 重点记录**对节拍前夜项目有实际价值**的技巧，忽略 React/Web 特有内容。

---

## 一、音频可视化（来自 Remotion audio-visualization）

### 核心思路：频谱分离 → 驱动动画

Remotion 的音频可视化将音频数据分为**频谱条**和**波形**两种模式：

| 模式 | 数据来源 | 视觉效果 | 适用场景 |
|------|---------|---------|---------|
| 频谱条 (Spectrum Bar) | FFT 频率分析 | 柱状图上下跳动 | 音乐节奏可视化 |
| 波形 (Waveform) | 时域采样 | 示波器式曲线 | 语音/音效可视化 |
| 低频提取 (Bass) | 取频谱前 1/4 | 全局脉动效果 | 节拍驱动的动画 |

### 转译到节拍前夜的关键思路

**低频脉动（Bass-Reactive）**：
```lua
-- 伪代码：如果将来能接入音频 FFT 数据
local bassIntensity = getBassLevel()  -- 0~1
local scale = 1 + bassIntensity * 0.3  -- 节拍时放大 30%
local glowAlpha = math.min(0.6, bassIntensity * 0.8)
```

**对数缩放**（让低频不完全压过高频）：
```lua
local function logScale(value)
    local minDb, maxDb = -100, -30
    local db = 20 * math.log10(math.max(value, 1e-10))
    return (db - minDb) / (maxDb - minDb)
end
```

**交错延迟节奏条**（频谱柱状图效果）：
```lua
local STAGGER = 0.05  -- 每根柱子延迟 50ms
for i, bar in ipairs(bars) do
    local delay = (i - 1) * STAGGER
    local height = spring(elapsed - delay, bar.targetHeight)
    -- 绘制柱子
end
```

---

## 二、光斑泄漏效果（来自 Remotion light-leaks）

### 设计思路

Light Leak = 半透明渐变光斑覆盖在画面上，前半段展开、后半段收缩。

**NanoVG 实现方案**：
```lua
-- 使用径向渐变模拟光斑
local function drawLightLeak(vg, cx, cy, radius, hue, alpha)
    local paint = nvgRadialGradient(vg, cx, cy, 0, radius,
        nvgHSLA(hue/360, 0.8, 0.6, alpha * 255),
        nvgHSLA(hue/360, 0.8, 0.6, 0))
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy, radius)
    nvgFillPaint(vg, paint)
    nvgFill(vg)
end

-- 使用方式：场景转换时叠加 2-3 个不同色调的光斑
-- hueShift: 0=暖黄橙, 120=绿, 240=蓝
```

**应用场景**：
- 技艺抽取到槽的"闪光确认"阶段
- 界面切换时的过渡装饰
- 胜利/完美演奏时的屏幕闪光

---

## 三、路径动画与线条描绘（来自 Remotion charts/paths）

### SVG Path 动画 → NanoVG 等价

Remotion 用 `strokeDasharray + strokeDashoffset` 实现路径逐步绘制。NanoVG 没有 dash 动画，但可以用**路径裁剪**模拟：

```lua
-- 沿路径逐步绘制（使用贝塞尔曲线分段）
local function drawPathProgress(vg, points, progress)
    if #points < 2 or progress <= 0 then return end
    
    local totalSegments = #points - 1
    local segsToDraw = progress * totalSegments
    
    nvgBeginPath(vg)
    nvgMoveTo(vg, points[1].x, points[1].y)
    
    for i = 1, math.min(math.floor(segsToDraw), totalSegments) do
        nvgLineTo(vg, points[i + 1].x, points[i + 1].y)
    end
    
    -- 最后一段的部分插值
    local partialSeg = segsToDraw - math.floor(segsToDraw)
    if partialSeg > 0 and math.floor(segsToDraw) < totalSegments then
        local idx = math.floor(segsToDraw) + 1
        local x = lerp(points[idx].x, points[idx + 1].x, partialSeg)
        local y = lerp(points[idx].y, points[idx + 1].y, partialSeg)
        nvgLineTo(vg, x, y)
    end
    
    nvgStroke(vg)
end
```

**应用场景**：
- 乐谱轨道动画绘制
- 战斗界面连线特效
- 教学引导的路径指示

### 跟随标记（Path Marker）

在路径末端放一个标记物（箭头/光点）：

```lua
local function getPointOnPath(points, progress)
    local totalLen = 0
    local segLens = {}
    for i = 1, #points - 1 do
        local dx = points[i+1].x - points[i].x
        local dy = points[i+1].y - points[i].y
        segLens[i] = math.sqrt(dx*dx + dy*dy)
        totalLen = totalLen + segLens[i]
    end
    
    local targetLen = progress * totalLen
    local accumulated = 0
    for i = 1, #segLens do
        if accumulated + segLens[i] >= targetLen then
            local t = (targetLen - accumulated) / segLens[i]
            return {
                x = lerp(points[i].x, points[i+1].x, t),
                y = lerp(points[i].y, points[i+1].y, t),
                angle = math.atan(points[i+1].y - points[i].y,
                                  points[i+1].x - points[i].x)
            }
        end
        accumulated = accumulated + segLens[i]
    end
    return { x = points[#points].x, y = points[#points].y, angle = 0 }
end
```

---

## 四、图表动画（来自 Remotion charts）

### 交错柱状图 Stagger Bar Chart

```lua
local STAGGER_DELAY = 0.08  -- 每根柱子延迟 80ms
local function drawBarChart(vg, data, elapsed, x, y, w, h)
    local barW = w / #data
    for i, item in ipairs(data) do
        local delay = (i - 1) * STAGGER_DELAY
        local t = math.max(0, elapsed - delay)
        local barH = easeOutBack(math.min(t / 0.4, 1)) * item.value * h
        
        nvgBeginPath(vg)
        nvgRect(vg, x + (i-1) * barW + 2, y + h - barH, barW - 4, barH)
        nvgFillColor(vg, item.color)
        nvgFill(vg)
    end
end
```

**应用场景**：
- 战斗结算画面的得分统计
- 排行榜数据展示
- 乐器熟练度显示

### 饼图/扇形进度

```lua
local function drawPieProgress(vg, cx, cy, r, progress, color)
    local startAngle = -math.pi / 2  -- 12 点钟方向开始
    local endAngle = startAngle + progress * math.pi * 2
    
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx, cy)
    nvgArc(vg, cx, cy, r, startAngle, endAngle, NVG_CW)
    nvgClosePath(vg)
    nvgFillColor(vg, color)
    nvgFill(vg)
end
```

---

## 五、Frontend Design 美学原则（来自 frontend-design skill）

### 核心反模式 —— 避免 "AI Slop"

frontend-design skill 明确列出了 AI 生成界面的典型劣质特征：

| 特征 | 描述 | 避免方式 |
|------|------|---------|
| 渐变滥用 | 到处使用彩虹渐变 | 克制使用，1-2 个重点渐变即可 |
| 圆角过大 | 所有元素都是胶囊形 | 根据元素大小选择 4-12px 圆角 |
| 阴影泛滥 | 每个元素都有阴影 | 仅在浮层/弹出层使用 |
| 色彩过多 | 5+ 种颜色混搭 | 主色 + 辅色 + 中性色体系 |
| 间距不一致 | 随意填充间距 | 使用 4/8 的倍数体系 |

### 排版层级

```
标题:     24-32px, 加粗, 主色或高对比
副标题:   18-20px, 中等, 次要色
正文:     14-16px, 正常, 正文色
辅助文字:  12px,    正常, 低对比灰色
```

### 色彩体系设计

```lua
-- 好的做法：定义色彩体系而不是随便选颜色
local THEME = {
    primary = { 66/255, 133/255, 244/255 },       -- 主操作色
    primaryDark = { 48/255, 98/255, 180/255 },     -- 主色深版
    secondary = { 234/255, 67/255, 53/255 },       -- 强调/警告
    surface = { 255/255, 255/255, 255/255 },       -- 卡片/面板背景
    background = { 245/255, 245/255, 245/255 },    -- 页面背景
    textPrimary = { 32/255, 33/255, 36/255 },      -- 主文字
    textSecondary = { 95/255, 99/255, 104/255 },   -- 次要文字
    divider = { 218/255, 220/255, 224/255 },       -- 分割线
}
```

### 动效黄金法则

1. **持续时间**：150-300ms 是最佳范围，< 100ms 感觉太突兀，> 500ms 感觉拖沓
2. **缓动选择**：进入用 easeOut，退出用 easeIn，持续用 easeInOut
3. **层级动效**：大元素慢，小元素快；背景先动，前景后动
4. **目的性**：每个动画都要有功能目的（引导注意力/反馈操作/建立空间关系）

### 空间构图

- **留白是设计元素**：不要试图填满所有空间
- **对齐创造秩序**：同类元素对齐到网格
- **分组传达关系**：相关元素靠近，无关元素拉远（邻近性原则）

---

## 六、其他 Skills 概要（开发工具向）

以下 skills 主要面向 Claude Code 插件开发，非直接的游戏开发知识，但部分理念有价值：

| Skill | 核心内容 | 对游戏项目的价值 |
|-------|---------|----------------|
| **Hook Development** | 事件驱动的自动化脚本（PreToolUse/PostToolUse/Stop） | 理念：事件驱动架构，可借鉴到游戏事件系统 |
| **Agent Development** | 自主子代理设计（触发条件/系统提示/工具限制） | 理念：任务分解、单一职责、清晰边界 |
| **Command Development** | 斜杠命令设计（参数/文件引用/Bash执行） | 理念：可复用的工作流模板化 |
| **MCP Integration** | 外部服务连接（stdio/SSE/HTTP/WebSocket） | 理念：服务集成模式，类似游戏的网络通信 |
| **Plugin Settings** | 配置文件模式（YAML frontmatter + markdown） | 理念：配置驱动行为，游戏也用类似模式 |
| **Writing Hookify Rules** | 模式匹配规则引擎（正则 + 事件类型） | 理念：规则引擎模式，可用于游戏触发系统 |
| **Opus 4.5 Migration** | 模型迁移指南 | 直接价值不大，了解即可 |

### 可借鉴的架构思路

1. **事件驱动 + 匹配器模式**（来自 Hook/Hookify）
   - 定义事件 → 注册匹配器 → 触发回调
   - 游戏场景：成就系统、任务系统、教学引导触发

2. **配置驱动行为**（来自 Plugin Settings）
   - 将行为参数外置到配置文件
   - 游戏场景：关卡配置、难度调节、AB 测试

3. **任务分解 + 单一职责**（来自 Agent Development）
   - 复杂任务拆解为专注的子任务
   - 游戏场景：模块化架构、状态机设计

---

## 七、综合总结：对节拍前夜项目的优先级排序

### 立即可用（P0）

| 技巧 | 来源 | 应用点 |
|------|------|--------|
| 交错延迟（Stagger） | Remotion timing | 列表入场、卡牌排列 |
| 弹簧动画（Spring） | Remotion animations | 弹出框、数值跳变 |
| 光斑叠加（Light Leak） | Remotion light-leaks | 技艺确认闪光、界面转场 |
| 色彩体系设计 | Frontend Design | 统一 UI 色彩 |
| 排版层级 | Frontend Design | 文字大小/粗细规范 |
| 低频脉动 | Audio Visualization | 节拍驱动的 UI 呼吸 |

### 中期可用（P1）

| 技巧 | 来源 | 应用点 |
|------|------|--------|
| 路径动画 | Remotion charts/paths | 乐谱轨道、连线特效 |
| 柱状图动画 | Remotion charts | 结算画面统计 |
| 对数频谱缩放 | Audio Visualization | 高级音频可视化 |
| 空间构图/留白 | Frontend Design | 界面布局优化 |

### 远期参考（P2）

| 技巧 | 来源 | 应用点 |
|------|------|--------|
| 事件驱动架构 | Hook Development | 成就/任务系统 |
| 配置驱动行为 | Plugin Settings | 关卡/难度配置 |
| 规则引擎模式 | Hookify Rules | 教学触发系统 |

---

*最后更新: 2026-03-19*
*来源: Remotion Best Practices (31 rules) + Frontend Design + 6 个 Claude Code 开发 Skills*
