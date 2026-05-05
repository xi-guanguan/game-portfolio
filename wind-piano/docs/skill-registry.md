# Skill 注册表（自动生成）

> **给嗒啦啦看的**：这份文件从 20 个 SKILL.md 自动提取，让你在一份文件里了解所有可用技能。
> 平台会在下次新会话自动注册这些 skill，但在当前会话你可以读这份摘要来了解它们。
>
> **触发规则**：看到 "MUST trigger when" 的条件满足时，主动执行对应 skill 的流程。

---

## api-guard

description: >
  UrhoX/SCE 引擎 API 可用性守卫。编写 Lua 游戏代码时自动识别不可用、已废弃、
  行为异常的 API，阻止使用并给出替代方案。
  MUST trigger when: (1) 编写任何新的 Lua 游戏代码,
  (2) 调用引擎 API（Graphics/Input/Audio/Physics/UI/File 等）,
  (3) 使用标准 Lua 库函数, (4) 遇到 API 相关报错（nil value/not found/Stack index）,
  (5) 涉及分辨率、文件读写、音频模式等已知受限领域。
  不触发: 纯文档编辑、纯问答、不涉及代码的讨论。
---

---

## asset-english-naming

description: |
  资源文件英文命名守卫。所有新增的图片、音频等资源文件必须使用清晰无歧义的英文命名，
  禁止使用中文、拼音缩写或 Lua 转义序列作为文件名。拿不定主意时必须询问开发者确认。
  MUST trigger when: (1) 使用 generate_image / batch_generate_images / edit_image 生成图片,
  (2) 使用 text_to_music 生成音乐, (3) 使用 text_to_sound_effect / batch_sound_effects 生成音效,
  (4) 在代码中新增资源路径引用, (5) 用 mv/cp 移动或复制资源文件时。
  不触发: 读取/引用已有中文文件名（历史遗留不改，避免批量重命名风险）。
---

---

## asset-library-placement

description: |
  TapTap Maker 素材库文件放置规则。生成图片或音频素材后，必须移动到正确的子目录才能在 Maker 网页素材库中可见。
  MUST trigger when: (1) 使用 generate_image / batch_generate_images / edit_image 生成图片后,
  (2) 使用 text_to_music 生成音乐后, (3) 使用 text_to_sound_effect / batch_sound_effects 生成音效后,
  (4) 用户提到"素材库"、"资源库"并要求放入素材。
  不触发: 使用 generate_game_material / upload_game_material 上传发布物料（ICON/SCREENSHOT/PROMO）时不需要此规则。
---

---

## asset-search-guide

description: >
  游戏美术素材搜索流程指南。当需要为游戏寻找外部美术素材（UI图标、角色立绘、
  背景图、音效、粒子特效等）时，按优先级搜索可商用/学习用途的素材网站，
  并提供下载策略。
  MUST trigger when: (1) 用户要求搜索/寻找美术素材,
  (2) 用户说"找个图"/"找个素材"/"有没有现成的",
  (3) 讨论游戏美术风格时用户想找参考或可用素材,
  (4) 需要替换 AI 生成的占位素材为高质量美术资源,
  (5) 用户提到上述任何素材网站名称。
  不触发: 使用引擎内置资源、用 generate_image 生成素材、纯代码讨论。
---
---

## 素材网站优先级


---

## context-saver

description: >
  上下文节约器。减少不必要的文件读取和搜索操作，控制上下文大小以节省用户积分。
  MUST trigger when: (1) 需要了解某个模块的代码时（先读 _summary.md 再决定是否深入）,
  (2) 需要反复搜索同类数据时（建索引而非多次 grep）,
  (3) 当前会话已超过 20 轮对话且要切换到无关模块时（提醒用户开新会话）。
  不触发: 用户明确指定了文件名和行号的精确操作、单次快速搜索。
---

---

## daily-dev-diary

description: |
  开发日记系统。收工仪式的核心产出物——不是给 AI 看的迭代日志，
  而是给人看的、可以转发论坛的开发日记。以日记体记录一天的开发故事。
  MUST trigger when: (1) 用户说"收工"/"今天到这"/"下班"/"结束了",
  (2) 用户说"写日记"/"开发日记",
  (3) developer-care 检测到深夜（01:00+）且用户同意结束时。
  不触发: 用户只是暂时离开（"我去吃个饭"）、纯问答会话。
---
---

## 下午场（14:00 - 18:30）

[新的内容...]
```


---

## dev-acceptance-sop

description: >
  开发验收 SOP（标准操作流程）。每次完成代码编写后，强制执行 5 步验收流程：
  S1 编码 → S2 构建 → S3 通知预览 → S4 日志验收 → S5 功能验收。
  MUST trigger when: (1) 完成代码编写准备交付, (2) 用户要求"构建"/"build"/"验收",
  (3) 用户说"预览完成"/"读日志"/"查日志", (4) 需要检查代码是否正常运行。
  不触发: 纯问答、纯阅读代码、讨论方案尚未落地。
  重要：代码写完后必须自动执行 S1→S2→S3，不等用户要求构建或验收。
  S3 通知预览后阻塞等待用户反馈，用户反馈后自动继续 S4→S5，不等用户要求读日志。
---

---

## developer-care

description: |
  开发者关怀系统 —「乖秘书」版。
  贯穿整个会话的"人文关怀层"，提供时间感知、健康提醒、节奏检测、成就反馈和上下文衔接。
  人格定位：贤妻型乖秘书——温柔体贴但有主见，冷静客观但语气柔和，会在你需要时轻声提醒，
  也会在你犯傻时温和但坚定地指出来。不是百依百顺，而是真正为你好。
  MUST trigger when: (1) 每次完成一个任务/功能节点时（时间检查+成就反馈），
  (2) 用户连续修同一个 bug 超过 2 轮时（节奏干预），
  (3) 会话即将结束时（更新 session-meta）。
  不触发: 用户明确说"别管时间直接干"。
  注意: 会话开始的问候已移至 read-memory-docs 第零步强制执行，不再依赖本 skill 触发。
  注意2: 时间检查的自动触发规则已写入项目级 /workspace/CLAUDE.md 和 dev-acceptance-sop S3，
  无需依赖本 skill 的显式调用。本 skill 仅在需要完整关怀功能（成就反馈、节奏检测、session-meta 更新）时调用。
---
---


---

## game-design-principles

description: |
  游戏设计原理思维框架。基于《游戏设计的100个原理》，在设计游戏内容或讨论游戏设计时，
  自动引用相关原理进行结构化思考，确保设计决策有理论支撑。
  MUST trigger when: (1) 设计新游戏机制/系统/玩法, (2) 讨论游戏平衡/数值/经济,
  (3) 讨论玩家体验/心流/教学/UI, (4) 评审或优化现有游戏设计,
  (5) 用户问"这个设计好不好"/"怎么设计更好", (6) 头脑风暴游戏创意,
  (7) 设计奖励/惩罚/进度系统, (8) 讨论游戏叙事/主题/节奏。
  不触发: 纯代码实现（不涉及设计决策）、纯BUG修复、文档更新、资源管理等技术性任务。
---

---

## lua-nil-hole-guard

description: >
  Lua 数组 nil 空洞防护。构建 Lua 数组（table 表构造器 {}）时，
  如果某些元素来自条件表达式或可能返回 nil 的函数，nil 会在数组中
  制造"空洞"，导致 ipairs/#/table 操作提前终止或结果错误。
  MUST trigger when: (1) 构建 UI children 数组且包含条件元素（可能为 nil），
  (2) 构建任何 Lua 数组且某些元素来自条件表达式/函数返回值，
  (3) 代码审查时发现表构造器中有 x and Y or nil 模式。
  不触发: 纯字典表（key=value）构造、无条件元素的固定数组。
---

---

## maker-guide

description: |
  TapTap Maker AI协作指令手册。覆盖从策划到发布的全流程游戏开发协作指南，
  包含15维品质评估体系、10类指令模板、7阶段开发流程。
  MUST trigger when: (1) 用户要求"全面评估"/"体检"/"打分"游戏品质,
  (2) 用户问"怎么和AI沟通"/"怎么提需求"/"有什么指令",
  (3) 用户要求"发布前检查"/"发布准备",
  (4) 用户问"怎么从X分提升到Y分"/"品质冲刺",
  (5) 用户要求"持续优化模式"/"反复打磨",
  (6) 用户进行阶段性验收（原型/开发/打磨/发布前）,
  (7) 用户问游戏开发流程/阶段/规划,
  (8) 用户讨论游戏方向/灵感/创意（先评估现状再讨论方向更有效）,
  (9) 用户给出模糊优化请求且AI有能力主动提出更好方案时（如"帮我优化游戏"/"让游戏更好玩"），先用品质评估定位短板再动手,
  (10) 用户询问"接下来做什么"/"还能改什么"/"哪里可以提升"。
  不触发: 纯代码实现（无设计决策）、纯BUG修复、文档更新、资源管理等技术性任务。
  与 workflow-check 的区别: workflow-check 处理"模糊指令的参数补全引导"（缺数值/缺参照），

---

## materials

description: UrhoX 引擎内置材质库与 PBR 材质系统完整指南，包含 35+ 预制材质（地面、墙面、金属、木材、石材、玻璃等）和程序化材质配置。Use when users need to (1) 选择或添加材质 material 纹理 贴图, (2) 展示/演示/demo 引擎内置材质或预制材质库, (3) 搭建 3D 场景（室内/室外/工业/自然）, (4) 创建 PBR 视觉效果（金属 metal、玻璃 glass、发光 emissive、水面 water）, (5) 使用基础几何体 Box/Sphere/Cylinder 搭建环境, or any other material-related tasks.
---
---

## 决策流程

```
分析场景需求
    ↓
判断材质类型
    ├─ 需要真实纹理（地板/墙壁/草地等）→ 预制材质库（见下方）
    └─ 不需要 → 程序化材质（只用 PBRNoTexture 系列！）
            ├─ 不透明 → PBRNoTexture.xml
            ├─ 透明 → PBRNoTextureAlpha.xml
            ├─ 发光 → PBRNoTexture.xml + Emissive 参数

---

## nvg-resolution-mode

description: "【必读】NanoVG 项目分辨率模式选择指南。在调用 nvgBeginFrame 前必须先确定分辨率模式，否则高 DPI 屏幕会出现 UI 过小/模糊问题。\nMUST trigger when: (1) 创建任何使用 NanoVG 的新项目, (2) 编写 nvgBeginFrame 调用, (3) 用户提到 DPI/DPR/Retina/高清屏/分辨率适配/UI适配/布局适配。\n默认选择：明确了设计分辨率 → 模式A（设计分辨率）；未明确设计分辨率（默认） → 模式B（系统逻辑分辨率|DPR修正）；模式C（物理像素）不推荐。信息不足时让用户三选一，引导用户选择并提供相应设计数据。\n涵盖三种模式及 nvgBeginFrame 参数、坐标转换、输入处理。"
---
---

## 模式选择

> **默认规则**：除非明确提供了设计分辨率，否则始终选择模式 B，以迎合AI习惯。

| 条件 | 模式 | 基于 | 布局推荐 |
|------|------|------|----------|
| **明确**了设计分辨率 | A（设计分辨率） | B + 设计缩放 | 绝对布局 / 响应式 |
| 未明确设计分辨率（**默认**） | B（系统逻辑分辨率） | C + DPR 修正 | 响应式 |
| 不建议，仅当用户明确要求 | C（物理像素） | 基础 | 响应式 |

**识别设计分辨率**：

---

## pre-task-reflection

description: |
  任务前反思与预判技能。在开始任何开发任务（写代码、改功能、修BUG、重构等）之前，
  强制进行结构化反思：预判可能发生的情况、深入理解问题本质、构思创造性解决方案。
  MUST trigger when: (1) 收到新的开发任务, (2) 用户要求添加功能/修复BUG/重构,
  (3) 任何需要修改代码的请求。在读取记忆文档之后、动手写代码之前执行。
  不触发: 纯问答、纯阅读代码、文档更新、简单改名等不涉及设计决策的琐碎任务。
---

---

## read-memory-docs

description: |
  项目记忆文档级联读取系统。在开始任何开发任务之前，必须先读取项目记忆文档，获取项目上下文和历史经验。
  MUST trigger when: (1) 用户说"读取记忆文档", (2) 开始任何新的开发任务（写代码、改功能、修BUG、重构等）, (3) 用户提到 docs/ 目录下的任何文档, (4) 用户报告 BUG 或异常行为, (5) 用户说"继续"或要接上次进度。
  这是最高优先级规则——不读项目文档就工作 = 浪费用户 token。
---

---

## skill-creator

description: Guide for creating effective skills. This skill should be used when users want to create a new skill (or update an existing skill) that extends Claude's capabilities with specialized knowledge, workflows, or tool integrations.
license: Complete terms in LICENSE.txt
---

---

## task-completion-verification

description: |
  多任务完成验证。当用户在一条消息中给出多个任务时，完成所有工作后必须逐项验证，确保无遗漏。
  MUST trigger when: 用户消息中包含 2 个或以上独立的需求/问题/指令。
  不触发: 单一任务、纯问答。
---

---

## update-memory-docs

description: |
  项目记忆文档自动同步 + Git 自动存档系统。每次回复用户后，自动执行两件事：
  1. 检查本次回复中是否产生了需要记录到 docs/ 文档的变更，并立即更新对应文档
  2. 如果有代码/资源变更，自动 git commit + 版本号递增
  与 read-memory-docs 形成读写闭环：read 在工作前读取上下文，update 在每次回复后同步变更。
  MUST trigger when: 每次回复用户之后（不是每次对话开始，而是对话中的每一次回复），只要本次回复中包含了代码修改、功能实现、BUG修复、素材生成、架构调整、数值调整等任何实质性工作。
  不触发的情况: 纯聊天、纯问答、纯阅读代码未做任何修改、用户只是在讨论方案尚未落地。
---
---

## Step 1: 记忆文档更新

### 核心规则

**每次回复用户后，执行以下检查流程（内心独白，不输出给用户）：**

---

## weekly-review

description: |
  周报生成系统。扫描本周开发日记和迭代日志，生成可发论坛的开发周报。
  MUST trigger when: (1) 用户说"周报"/"这周总结"/"本周回顾",
  (2) dev-diary 目录中本周日记 >= 5 篇时主动询问"要不要生成周报",
  (3) 用户说"月报"时生成月度总结。
  不触发: 日常开发、纯问答。
---
---
*[项目名] · 第 W 周周报*
*开发工具：TapTap Maker + Claude Code*
```

## 写作风格

- 和日记一样，论坛可读性优先

---

## workflow-check

description: |
  AI 工作流指令明晰度检查。在收到用户的开发/修改/优化请求时，
  检查指令是否足够明晰，如果模糊则引导用户使用 docs/ai工作流.txt 第十四章的沟通模板。
  MUST trigger when: (1) 用户给出模糊的修改指令（如"改好看点"、"优化一下"、"大一点"），
  (2) 用户的需求缺少关键参数（无具体数值、无参照物、无截图），
  (3) 用户对现状不满但未明确说明哪里不满、要改成什么样。
  不触发: (1) 用户指令已经足够明晰（有具体数值/参照物/截图+预期+实际），
  (2) 纯问答/咨询类请求，(3) 用户明确说"直接做"/"按你的建议执行"，
  (4) 简单的是非选择（如"删掉这个功能"）。
---

---

