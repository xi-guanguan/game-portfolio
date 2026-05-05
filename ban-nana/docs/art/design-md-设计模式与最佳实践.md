# 跨品牌设计模式与最佳实践

> 基于 55 个顶级品牌 DESIGN.md 的跨行业分析

---

## 一、色彩系统趋势

### 1.1 暗色 vs 亮色分布
- **暗色优先**（~45%）：Linear, Raycast, Resend, Sentry, Supabase, VoltAgent, xAI, Framer, ClickHouse, Composio, Sanity, MongoDB, Spotify, Lamborghini, SpaceX
- **亮色优先**（~40%）：Claude, Expo, Lovable, Mintlify, PostHog, Vercel, Zapier, Airtable, Cal.com, Notion, Pinterest, Webflow, Airbnb, Apple(部分), Tesla
- **双模式**（~15%）：Cohere, HashiCorp, Together AI, Superhuman, BMW, Ferrari, Renault

### 1.2 "非纯白/非纯黑"趋势
- 多数亮色品牌不使用纯白 `#ffffff` 作为背景，而选择暖色调：
  - Claude `#f5f4ed`（羊皮纸）, Lovable `#f7f4ed`（暖奶油）, PostHog `#fdfdf8`（暖羊皮纸）, Notion `#f6f5f4`（暖白）, Clay `#faf9f7`（暖奶油）, Intercom `#faf9f6`（暖灰白）
- 暗色品牌也避免纯黑：
  - Linear `#08090a`, Raycast `#07080a`, VoltAgent `#050507`, xAI `#1f2228`, OpenCode.ai `#201d1d`（暖红棕底色）, MongoDB `#001e2b`（青调）

### 1.3 单一强调色纪律
- 多数品牌严格限制强调色数量为 1 种：
  - Linear（indigo）, Mintlify（绿）, Superhuman（薰衣草）, Apple（蓝）, IBM（蓝）, Tesla（电蓝）
- 少数例外用多色系统：Webflow（6 种）, Resend（多色刻度）, Miro（粉彩配对）

### 1.4 品牌色调阴影
- 顶级品牌让阴影带有品牌色调，而非中性灰/黑：
  - Stripe `rgba(50,50,93,0.25)` 蓝调
  - MongoDB `rgba(0,30,43,0.12)` 青调
  - Together AI `rgba(1,1,32,0.1)` 午夜蓝调
  - MiniMax `rgba(44,30,116,0.16)` 紫调
  - ElevenLabs `rgba(78,50,23,0.04)` 暖棕调
  - Mistral AI 金琥珀调 5 层

---

## 二、排版趋势

### 2.1 显示字号负字间距已成标准
- 几乎所有品牌在显示字号使用负字间距：
  - 最极端：Framer -5.5px, Sanity -4.48px, Clay -3.2px, Vercel -2.88px, Revolut -2.72px
  - 中等：Notion -2.125px, Mistral -2.05px, Zapier -1.92px
  - 温和：Apple -0.28px（但所有尺寸都用）

### 2.2 字重走向极端
| 极端 | 品牌 | 字重 | 效果 |
|------|------|------|------|
| 最重 | Wise | 900 | 抗议标语/不可忽视 |
| 极重 | ClickHouse | 900 | 物理质量感 |
| 中性 | 多数品牌 | 400-600 | 标准范围 |
| 极轻 | Stripe | 300 | 耳语权威/奢华信心 |
| 极轻 | IBM / BMW | 300 | 企业优雅 |
| 超轻显示 | ElevenLabs | 300 | 空灵/声波具象化 |
| 超轻极限 | xAI | 300 at 320px | 等宽奢华 |

### 2.3 自定义/可变字体成为身份
- 越来越多品牌投资专有字体作为品牌 DNA：
  - Figma: figmaSans（非标准字重 320/330/340）
  - Superhuman: Super Sans VF（字重 460/540）
  - Airbnb: Cereal VF
  - Lovable: Camera Plain Variable
  - Renault: NouvelR（28度激进 r）
  - Lamborghini: LamboType（12度角末端）

### 2.4 OpenType 特性不再可选
- 多品牌强制启用 OpenType 特性：
  - Stripe: `"ss01"` 全文强制
  - Vercel: `"liga"` 全局连字
  - Linear: `"cv01","ss03"` 变为品牌签名
  - Clay: 5 套样式集
  - Wise: `"calt"` 全文强制

---

## 三、组件样式模式

### 3.1 圆角哲学分化
| 哲学 | 代表品牌 | 圆角值 | 传达信息 |
|------|---------|--------|---------|
| 零圆角（矩形） | IBM, BMW, Lamborghini, Ferrari | 0px | 精密/工程/权威 |
| 锐利圆角 | Intercom, Webflow, Notion, Tesla | 4px | 功能/精确/现代 |
| 标准圆角 | 多数品牌 | 8-16px | 平衡亲切与专业 |
| 药丸圆角 | Ollama, Replicate, Uber, Spotify | 9999px | 友好/有机/现代 |
| 二元圆角 | Ollama(12px/9999px), Superhuman(8px/16px) | 两极值 | 明确分类/简化决策 |

### 3.2 阴影进化路径
| 策略 | 代表品牌 | 实现方式 |
|------|---------|---------|
| 零阴影 | Ollama, OpenCode.ai, Runway, SpaceX, Revolut, Tesla, Lamborghini | 完全依赖边框/颜色对比 |
| 边框替代阴影 | Supabase, PostHog, Zapier, Warp | 边框色差层次传达深度 |
| Ring shadow | Vercel, Claude, Cal.com | `0px 0px 0px 1px rgba(...)` |
| 单层轻阴影 | Mintlify, Expo | 5-8% 不透明度 |
| 多层阴影 | Stripe(蓝调2层), Cal.com(11层), Notion(5层), Webflow(5层) | 品牌色调+多层视差 |
| 色度深度（无阴影）| Sanity, Linear | 通过表面色亮度差传达层级 |

### 3.3 按钮悬停动画趋势
| 技巧 | 品牌 | 效果 |
|------|------|------|
| 不透明度降低 | PostHog, Raycast, Warp, Revolut | 传统/安全 |
| 变暗（逆传统） | xAI（50% 不透明度） | 反直觉/独特 |
| 缩放放大 | Intercom scale(1.1), Wise scale(1.05) | 物理生长感 |
| 颜色闪现 | PostHog（隐藏橙闪现）, Cursor（深红闪烁）| 品牌惊喜 |
| 倾斜+跳跃 | Clay rotateZ(-8deg) | 俏皮/手工艺 |
| 水平位移 | MongoDB translateX(5px) | 微妙方向暗示 |

---

## 四、布局原则

### 4.1 8px 网格为行业标准
- 几乎所有品牌使用 8px 基准间距单元
- 少数使用分数间距：Webflow（2.4px, 3.2px, 5.6px）, Notion（包含分数值如 5.6px）

### 4.2 区间间距趋势
- 慷慨是共识：80-120px 区间间距为常态
- 极端：Replicate 192px, SpaceX 全视口区段

### 4.3 响应断点差异巨大
| 品牌 | 断点数 | 风格 |
|------|--------|------|
| Airbnb | 61 | 超精细 |
| Cohere | 26 | 企业级 |
| Airtable | 23 | 精细 |
| VoltAgent | 23 | 开发者级 |
| ElevenLabs | 2 | Apple 式简洁 |
| Tesla | ~3 | 极简 |

---

## 五、最佳实践总结

### 5.1 DESIGN.md 编写建议
1. **色彩**：每个颜色必须有明确角色（不只列色值）
2. **字体**：指定确切字重、行高、字间距——不只字体名
3. **组件**：给出精确 CSS 值（圆角、内边距、阴影），而非笼统描述
4. **禁忌**：明确列出"不要做什么"（比"要做什么"更重要）
5. **提示指南**：为 AI 代理提供可直接使用的代码片段

### 5.2 设计系统中的极端值记录
| 维度 | 最极端 | 品牌 |
|------|--------|------|
| 最大字号 | 320px | xAI |
| 最小行高 | 0.85 | Wise |
| 最重字重 | 900 | Wise, ClickHouse |
| 最轻字重 | 300 at 320px | xAI |
| 最极端字间距 | -5.5px | Framer |
| 最多断点 | 61 | Airbnb |
| 最多阴影层 | 11 定义 | Cal.com |
| 最多专有字体 | 5 种家族 | Framer |
| 零设计元素 | 零卡片/容器/面板 | SpaceX |
| 最窄强调色限制 | 仅黑+光谱白 | SpaceX |

---

## 六、行业风格光谱

```
冷/技术 ←──────────────────────────────────→ 暖/人文
   xAI   Linear   Vercel   Stripe   Claude   PostHog   Clay
   
暗色 ←──────────────────────────────────→ 亮色
   Lamborghini   Framer   Linear   Notion   Expo   Tesla(白)
   
极简 ←──────────────────────────────────→ 丰富
   SpaceX   Ollama   Tesla   Webflow   Clay   Replicate
   
锐利 ←──────────────────────────────────→ 圆润
   IBM(0px)   BMW   Tesla(4px)   Airbnb(20px)   Uber(999px)
```
