# awesome-design-md 总览

> 基于 [VoltAgent/awesome-design-md](https://github.com/VoltAgent/awesome-design-md) 仓库整理，收录 55 个知名品牌的 DESIGN.md 文件。

---

## 什么是 DESIGN.md

DESIGN.md 是一种纯文本 Markdown 格式的设计系统文档，源自 Google Stitch 概念。它的定位类似于 AGENTS.md（面向 AI 代理的行为规范），但专注于**视觉设计**层面。

核心用途：让 AI 代理读取 DESIGN.md 后，能够生成与品牌风格一致的 UI，无需人工逐项指定颜色、字体、间距等设计参数。

简而言之：
- **AGENTS.md** 告诉 AI "怎么做事"
- **DESIGN.md** 告诉 AI "界面长什么样"

---

## DESIGN.md 标准结构（9 个章节）

| 序号 | 章节名称 | 说明 |
|------|---------|------|
| 1 | **Visual Theme & Atmosphere**（视觉主题与氛围） | 定义整体视觉风格、情绪基调和品牌调性 |
| 2 | **Color Palette & Roles**（调色板与角色分配） | 主色、辅助色、语义色及其使用场景 |
| 3 | **Typography Rules**（排版规则） | 字体族、字号层级、行高、字重规范 |
| 4 | **Component Stylings**（组件样式） | 按钮、输入框、卡片等核心组件的样式定义 |
| 5 | **Layout Principles**（布局原则） | 栅格系统、间距规则、对齐方式 |
| 6 | **Depth & Elevation**（深度与层级） | 阴影、层叠顺序、模糊效果 |
| 7 | **Do's and Don'ts**（应做与不应做） | 明确的设计规范边界和常见错误 |
| 8 | **Responsive Behavior**（响应式行为） | 断点定义、自适应策略、移动端适配 |
| 9 | **Agent Prompt Guide**（AI 代理提示指南） | 指导 AI 如何正确应用以上规范 |

---

## 收录品牌一览（55 个品牌）

### AI 与机器学习（12 个）

| 品牌 | 简述 |
|------|------|
| Claude | Anthropic 的 AI 助手 |
| Cohere | 企业级 NLP 平台 |
| ElevenLabs | AI 语音合成 |
| MiniMax | 多模态 AI 平台 |
| Mistral AI | 开源大语言模型 |
| Ollama | 本地大模型运行工具 |
| OpenCode.ai | AI 编程平台 |
| Replicate | 云端模型运行平台 |
| RunwayML | AI 视频生成 |
| Together AI | 开源模型推理平台 |
| VoltAgent | AI 代理框架 |
| xAI | Elon Musk 的 AI 公司 |

### 开发者工具（14 个）

| 品牌 | 简述 |
|------|------|
| Cursor | AI 代码编辑器 |
| Expo | React Native 开发框架 |
| Linear | 项目管理工具 |
| Lovable | AI 全栈应用生成 |
| Mintlify | 文档生成平台 |
| PostHog | 开源产品分析 |
| Raycast | macOS 效率启动器 |
| Resend | 开发者邮件服务 |
| Sentry | 错误监控平台 |
| Supabase | 开源 Firebase 替代 |
| Superhuman | 高效邮件客户端 |
| Vercel | 前端部署平台 |
| Warp | 现代终端模拟器 |
| Zapier | 自动化工作流平台 |

### 基础设施与云（6 个）

| 品牌 | 简述 |
|------|------|
| ClickHouse | 列式数据库 |
| Composio | AI 工具集成平台 |
| HashiCorp | 基础设施自动化 |
| MongoDB | 文档数据库 |
| Sanity | 结构化内容平台 |
| Stripe | 支付基础设施 |

### 设计与生产力（10 个）

| 品牌 | 简述 |
|------|------|
| Airtable | 智能表格平台 |
| Cal.com | 开源日程调度 |
| Clay | 数据丰富化平台 |
| Figma | 协作设计工具 |
| Framer | 网站构建工具 |
| Intercom | 客户沟通平台 |
| Miro | 在线白板协作 |
| Notion | 知识管理工具 |
| Pinterest | 图片社交平台 |
| Webflow | 可视化建站工具 |

### 金融科技（4 个）

| 品牌 | 简述 |
|------|------|
| Coinbase | 加密货币交易所 |
| Kraken | 加密货币交易平台 |
| Revolut | 数字银行 |
| Wise | 跨境汇款服务 |

### 企业与消费（7 个）

| 品牌 | 简述 |
|------|------|
| Airbnb | 民宿短租平台 |
| Apple | 消费电子与软件 |
| IBM | 企业科技服务 |
| NVIDIA | GPU 与 AI 计算 |
| SpaceX | 航天运输公司 |
| Spotify | 音乐流媒体 |
| Uber | 出行与配送平台 |

### 汽车品牌（5 个）

| 品牌 | 简述 |
|------|------|
| BMW | 德国豪华汽车 |
| Ferrari | 意大利超级跑车 |
| Lamborghini | 意大利超级跑车 |
| Renault | 法国汽车制造商 |
| Tesla | 电动汽车与能源 |

---

## 如何使用这些文档

**为 AI 代理提供品牌设计规范**
将对应品牌的 DESIGN.md 文件注入 AI 代理的上下文中，使其生成的 UI 代码自动遵循品牌设计系统，无需反复人工校对。

**作为 UI 设计参考和灵感来源**
55 份文档覆盖了从科技公司到汽车品牌的多种设计风格，可作为设计决策的横向参考。例如对比 Stripe 和 Coinbase 在金融科技领域的不同设计取向。

**学习顶级品牌的设计系统架构**
通过统一的 9 章节结构，可以系统性地了解各品牌如何定义调色板、排版、组件样式和响应式策略。

---

## 相关文档导航

- [design-md-AI与机器学习.md](design-md-AI与机器学习.md) -- AI 与机器学习类品牌详细分析
- [design-md-开发者工具.md](design-md-开发者工具.md) -- 开发者工具类品牌详细分析
- [design-md-基础设施与云.md](design-md-基础设施与云.md) -- 基础设施与云服务类品牌详细分析
- [design-md-设计与生产力.md](design-md-设计与生产力.md) -- 设计与生产力类品牌详细分析
- [design-md-金融科技与企业消费.md](design-md-金融科技与企业消费.md) -- 金融科技、企业与消费类品牌详细分析
- [design-md-汽车品牌.md](design-md-汽车品牌.md) -- 汽车品牌详细分析
