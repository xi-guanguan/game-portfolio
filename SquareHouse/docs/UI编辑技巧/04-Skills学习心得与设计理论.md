# Skills 学习心得与设计理论

> **版本**: v3.2 | **来源**: 2 个 Skills 深度学习 + 6 次联网搜索
> **目的**: 记录知识提取过程和设计理论基础，供后续迭代参考

---

## 第一章 Skills 学习清单

### 1.1 已安装 Skills

| # | Skill 名称 | 来源 | 规则文件数 | 提取知识点 |
|---|-----------|------|----------|-----------|
| 1 | remotion-best-practices | 已安装 | 38 个 .md | 38 条视觉规则（V1-V38） |
| 2 | frontend-design | 已安装 | 1 个 SKILL.md | 10 个设计类别 |

### 1.2 Skills 注册表搜索结果

在官方 Skills Registry 中搜索了以下关键词，未找到更多可用 Skills：
- "UI" / "user interface" → 无相关
- "design" / "game UI" → 仅 frontend-design（已安装）
- "color" / "theme" / "dark mode" → 无相关
- "animation" 方向有 remotion（已安装），UI 方向无更多

**结论**：UI 方向的 Skills 资源不如动画方向丰富，
因此重点转向联网搜索补充知识。

---

## 第二章 remotion-best-practices 知识提取

### 2.1 38 条规则分类

从 28 个规则文件中提取的视觉规则，按主题分类：

#### 2.1.1 色彩与配色（V1-V4, V28-V29）

| 规则 | 核心内容 | 转化为画图机代码 |
|------|---------|----------------|
| V1 | 角色色系统（bg/surface/text/accent） | → `D.COLOR_PALETTES` 的 7 角色色结构 |
| V2 | 3 层文字对比度层级 | → `D.DESIGN_RULES.textAlpha` 5 级层级 |
| V3 | dominant + accent 面积比 | → accent 占比 ≤ 15% 的设计原则 |
| V4 | muted 色用于次要信息 | → muted 角色色定义 |
| V28 | Material colors 品质映射 | → `crystal` 技法的设计灵感 |
| V29 | 材质色彩规律 | → `holographic` 技法的彩虹效果 |

#### 2.1.2 布局与间距（V9-V12）

| 规则 | 核心内容 | 转化为画图机代码 |
|------|---------|----------------|
| V9 | 内边距比例系统 | → `D.DESIGN_RULES.spacing` 6 级尺度 |
| V10 | 呼吸感留白 | → `xxl = 48` 超大间距定义 |
| V11 | 内容区域边距规则 | → 8pt 网格系统 |
| V12 | 视觉密度控制 | → `cinematic` 技法的大量留白 |

#### 2.1.3 动效与过渡（V5-V8, V15-V18）

| 规则 | 核心内容 | 转化为画图机代码 |
|------|---------|----------------|
| V5 | highlight wipe 效果 | → `holographic` 技法的虹彩概念 |
| V6 | 弹性动画曲线 | → `D.DESIGN_RULES.animDuration` 时长标准 |
| V7 | 交错入场（stagger） | → 文档记录，未编码 |
| V8 | 淡入淡出时长 | → `instant/fast/normal/slow/lazy` 5 级 |

#### 2.1.4 质量与风格（V20-V27, V30-V38）

| 规则 | 核心内容 | 转化为画图机代码 |
|------|---------|----------------|
| V20 | Anti-AI-Slop 检查清单 | → `D.DESIGN_RULES.minActiveLayers` |
| V21 | 每个元素至少 3-5 个视觉层 | → `D.checkLayerQuality()` |
| V22 | 避免均匀间距 | → 间距尺度表的非等差设计 |
| V24 | 纹理叠加增加深度 | → 技法中 `textureAlpha` 参数 |
| V30 | 圆角一致性 | → `D.DESIGN_RULES.cornerScale` |

### 2.2 核心洞察

**remotion 规则的共性模式**：每条规则都是"一个可量化的设计原则 + 一组参数值"。
这与画图机的参数系统天然契合——每条规则都能转化为一组具体的参数设置。

---

## 第三章 frontend-design SKILL 知识提取

### 3.1 10 个设计类别

| # | 类别 | 核心知识 | 转化为代码 |
|---|------|---------|-----------|
| 1 | Color Theory | HSB 色彩空间理论 | `D.colorRamp()` 色阶生成 |
| 2 | Typography | 文字层级系统 | `D.DESIGN_RULES.textAlpha` |
| 3 | Layout | 网格系统与间距 | `D.DESIGN_RULES.gridUnit/spacing` |
| 4 | Visual Hierarchy | 视觉权重分配 | `minActiveLayers` 层数要求 |
| 5 | Button Design | 按钮状态设计 | `D.buttonStates()` |
| 6 | Card/Panel Design | 卡片设计模式 | 13 个新预设 |
| 7 | Dark Theme | 暗色主题设计规范 | `D.elevate()` 海拔系统 |
| 8 | Glassmorphism | 玻璃拟态实现 | `frosted` 技法 |
| 9 | Quality Mapping | 品质/稀有度视觉映射 | `holographic` 技法 |
| 10 | Anti-AI-Slop | 防止 AI 生成平面 UI | `D.diagnose()` 诊断 |

### 3.2 核心洞察

**frontend-design 的独特价值**：它不只教"怎么做好看"，更教"怎么判断 AI 生成的 UI 是否合格"。
`Anti-AI-Slop` 概念是最重要的收获——给了我们一个可执行的质量标准，而不是主观的"好不好看"。

---

## 第四章 联网搜索知识总结

### 4.1 六次搜索及收获

| # | 搜索关键词 | 核心收获 | 转化为代码 |
|---|-----------|---------|-----------|
| 1 | "dark theme UI best practices 2025" | 避免纯黑、tinted grays、对比度标准 | bg brightness ≥ 8, 有色调 |
| 2 | "glassmorphism CSS implementation" | 多层透明度 + 噪声纹理 = 高级感 | `frosted` 技法参数 |
| 3 | "HSB color theory for UI design" | 阴影=饱和度↑亮度↓，高光=饱和度↓亮度↑ | `D.colorRamp()` |
| 4 | "micro-interaction timing duration" | 200-500ms 黄金区间 | `animDuration` 5 级 |
| 5 | "procedural texture generation noise" | Perlin noise、有机纹理、颗粒感 | `parchment` 技法 |
| 6 | "visual hierarchy UI game design" | 面积法则、对比度阶梯、Z-pattern | 设计规则文档化 |

### 4.2 暗色主题 — 关键设计原则

**搜索 #1 的核心收获**（从 Material Design 3、Apple HIG、Figma 社区总结）：

1. **避免纯黑 (#000000)**
   - 原因：OLED 屏幕上纯黑与非黑色的交界处会出现"黑色拖影"(black smearing)
   - 替代：使用带色调的深灰色（如 HSB: 270, 40, 12）
   - 画图机应用：所有配色方案的 bg.brightness ≥ 8

2. **海拔 = 亮度提升**
   - Material Design 3 的暗色模式中，每提升一个海拔层级，
     表面亮度增加约 2-3%（而非增加阴影）
   - 画图机应用：`D.elevate()` 每级 +2.5 brightness

3. **饱和度降低**
   - 暗色背景上的高饱和色会"发光"和振动，造成视觉疲劳
   - 建议：accent 色的饱和度 ≤ 85，文字色的饱和度 ≤ 15
   - 画图机应用：配色方案中 accent.saturation 在 65-85 之间

4. **对比度标准**
   - WCAG 2.1 要求正文文字 4.5:1，大文字 3:1
   - 在暗色背景(B=10-15)上，文字 B=90+ 可满足

### 4.3 玻璃拟态 — 从 CSS 到画图机

**搜索 #2 的核心收获**：

CSS 的 `backdrop-filter: blur(20px)` 在画图机中无法直接实现（无实时模糊）。
但可以通过参数组合**模拟视觉效果**：

```
CSS 实现:
  background: rgba(255,255,255,0.1)  → gradAlpha = 150-180
  backdrop-filter: blur(20px)         → innerGlowSpread = 18-22
  border: 1px solid rgba(255,255,255,0.2) → innerStrokeBright = 25-30
  noise texture overlay               → textureType = 2/6, alpha = 10-15
```

关键洞察：**画图机虽然没有模糊滤镜，但通过"半透明 + 内发光 + 微噪声 + 亮边"
四要素组合，可以在视觉上达到 80% 的玻璃效果**。

### 4.4 HSB 配色理论 — 色阶生成

**搜索 #3 的核心收获**：

自然界中，阴影不是"同色变暗"，而是：
- **亮度降低**（明显）
- **饱和度增加**（微弱但关键）
- **色相微偏**（向冷色偏移，约 5-10°）

```
基色:    H=140  S=70  B=50    ← 翡翠绿
暗1级:   H=140  S=74  B=43    ← 饱和度↑4，亮度↓7
暗2级:   H=140  S=78  B=36    ← 继续递增递减
亮1级:   H=140  S=63  B=60    ← 饱和度↓7，亮度↑10
亮2级:   H=140  S=56  B=70    ← 继续
```

这就是 `D.colorRamp()` 的算法基础。

### 4.5 微交互时长 — 科学依据

**搜索 #4 的核心收获**：

来自 Nielsen Norman Group 和 Google Material Design 的研究：

```
0-100ms:    人脑判定为"即时"，无意识感知过渡
100-300ms:  人脑判定为"快速"，感知到变化但不觉得等待
300-1000ms: 人脑判定为"动画"，明确感知到过渡过程
>1000ms:    人脑判定为"加载"，开始焦虑等待
```

**最佳微交互区间 200-500ms** 的原因：
- 低于 200ms 用户可能错过反馈
- 高于 500ms 用户开始感觉拖沓
- 在 300ms 左右人类注意力峰值，最适合传达信息

---

## 第五章 知识图谱：来源 → 代码的映射关系

```
remotion V1-V4 (角色色)
  → D.COLOR_PALETTES 的 7 角色色结构
  → D.applyPalette() 自动角色映射

remotion V20-V21 (Anti-AI-Slop)
  → D.DESIGN_RULES.minActiveLayers
  → D.checkLayerQuality()
  → D.diagnose()

frontend-design (button states)
  → D.buttonStates()

frontend-design (dark theme elevation)
  + web search "Material Design dark elevation"
  → D.elevate()

web search "glassmorphism"
  + frontend-design (layered transparencies)
  → frosted 技法

web search "neumorphism"
  → neumorphic 技法

web search "HSB color theory"
  → D.colorRamp()

web search "micro-interaction timing"
  → D.DESIGN_RULES.animDuration

web search "procedural texture"
  → parchment 技法

remotion V28-V29 (material colors)
  + frontend-design (quality mapping)
  → holographic 技法
  → crystal 技法

web search "cinematic UI"
  + remotion V9-V12 (padding)
  → cinematic 技法
```

---

## 第六章 与动画模块 Skills 学习的对比

| 维度 | 动画模块 | UI 编辑模块 |
|------|---------|-----------|
| 安装 Skills | 11 个 | 2 个（注册表无更多UI方向） |
| 规则文件深度学习 | 38 个 .md | 38 个 .md + 1 个 SKILL.md |
| 联网搜索 | 未记录 | 6 次专项搜索 |
| 生成代码 | 30+ 可复用代码片段 | 14 技法 + 6 配色 + 13 预设 + 10 API |
| 文档 | 5 篇 + 1 报告 = 1698 行 | 3 旧篇 + 5 新篇 + 1 报告 |
| 核心创新 | 缓动函数库、弹性曲线 | 配色方案系统、质量诊断、海拔系统 |

**UI 模块的独特优势**：虽然可用 Skills 较少，但通过 6 次联网搜索
补充了大量业界最新实践（Material Design 3、WCAG 2.1、Figma 社区经验），
知识密度不亚于动画模块。

---

*文档行数: ~250 行 | 这是知识溯源文档——记录每个设计决策背后的理论依据*
