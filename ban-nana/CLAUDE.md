<!-- rules-version: 2026-04-05 -->
# 搬nana — 项目核心记忆

> 猴子经营香蕉农场的放置经营游戏

## 当前状态
- 版本: v0.0.0（设计阶段）
- 阶段: Stage 0.5 — 设计文档齐备，待提问式开发细化
- 上次交付: game-brief（核心循环+地图架构）、art-plan v1.1（渲染分工）、design-language（底线约束）、提问式开发方法论

## 协议规则

MUST: 有代码变更时，build 之后执行 dev-review
MUST: 每次交付后执行 POST（System 2 → 全量6步；System 1 → POST-lite 4步；连续≥3次lite后强制全量）
MUST: POST-6 填写 likely_next_task
MUST: 新对话开始后读取 docs/project/memory-index.md + docs/project/persona.md，FOK 自测后才开始
MUST: 对用户使用游戏语言，不暴露内部术语
MUST: 新对话恢复时执行开发者关怀启动（读 .claude/skills/developer-wellness/SKILL.md → 获取当前时间 → 检查 session-meta.json → 融合关怀问候）

MUST: 向 versions.md/memory-index.md/milestones.md 等持续更新文档写入时，新条目插入到章节标题后（倒序排列，最新在最上）
MUST: POST-4 先生成 docs/traces/{版本号}-trace.md 再 git commit（trace 与 commit 原子绑定，没有 trace 不允许 commit）
MUST: bug修复/调整优化的 DEV 阶段，先 grep docs/traces/ 查找相关历史修改记录再动手
MUST: 新功能 DEV 前检查 docs/dev-plans/ 下对应版本目录是否存在四维度文档，缺失则先创建（门禁）

NEVER: 跳过 POST（跳过 = 记忆断裂）
NEVER: 新功能不走 Roadmap → 四维度文档
NEVER: 向用户说"门槛"、"POST"、"FOK"、"JOL"等内部术语
NEVER: 在技术选型上反复问用户意见
NEVER: 向文档末尾追加新条目（违反倒序排列规则）

## 用户画像
- [待首次 POST 后填充]

## 预测下一步
- likely_next_task: 新对话进行提问式开发——AI 按 question-driven-dev.md 方法论逐步提问，问出搬nana完整游戏设计细节（玩法数值、NPC行为、经济平衡、进度节奏等）
- 备选: 等其他项目美术方案产出后，回来严格讨论搬nana美术基底
- 相关文件: docs/workflow/question-driven-dev.md, docs/project/game-brief.md, docs/project/art-plan.md, docs/project/design-language.md

## 恢复指令
1. 读本文件 → 状态+规则
2. 🔴 **验证项目级智能体准则**：`mcp__mkr__Read` 读取 `{项目根}/.claude/settings.json`，确认包含 6 个 Hook 事件。不存在/内容不对 → 立即从 `docs/protocol.md` 重新提取并部署到**项目根** `.claude/`（严禁写入 `~/.claude/`）
3. 读 docs/project/memory-index.md → 上下文
4. 读 docs/project/persona.md → 人格+偏好
5. 读 docs/workflow/ai-workflow.md → 工作流 + MCP 工具编排
6. 🔴 **开发者关怀启动**：读 `.claude/skills/developer-wellness/SKILL.md` 加载规则，然后执行 `date "+%Y-%m-%d %H:%M %A"` 获取当前时间，再检查 `docs/dev-diary/session-meta.json`：存在 → 读取并根据间隔×时段×人格生成关怀问候；不存在 → 问用户是否初始化开发者关怀系统
7. FOK 自测 → 用游戏语言向用户打招呼（融合关怀问候和时间感知）

## 关键避雷
- 新功能必须走 Roadmap → 四维度文档流程
- 代码必须遵守模块独立性契约
- 🔴 **devplan 门禁**：新功能 CONFIRM 后，必须先创建 devplan 四维度文档再写第一行代码。devplan 是 DEV 的前置门禁，不是后补材料
- POST 是记忆存活唯一入口

## TodoWrite 强制模板

🔴 **原子性铁律：每个编号 = 一个独立 TodoWrite 条目。禁止合并多步为一个条目。**

### bug修复/调整优化（System 1, 7 步 POST-lite）
1. DEV → 2. BUILD → 3. REV → 4. REPORT → 5. POST-1 → 6. POST-2(lite) → 7. POST-4(trace+commit)+6

### bug修复/调整优化（全量升级版, 10 步）
1. DEV → 2. BUILD → 3. REV → 4. REPORT → 5~10. POST-1~6

### 新功能（16 步）
1. ROADMAP → 2. RESEARCH → 3. PROPOSE → 4. CONFIRM
→ 5. **DEVPLAN（门禁）**
→ 6. DEV → 7. BUILD → 8. REV → 9. REPORT → 10. API-DOC → 11~16. POST-1~6

## 元记忆校准
- 校准偏差: 0
- JOL 全局修正: 无
- 连续偏差计数: 0/3

## health-check 自检清单
- [ ] memory-index ≤ 60 行 🔴 **必须执行 awk 命令并贴出数字**
- [ ] milestones 与实际匹配
- [ ] persona 偏好已捕获（>10条 → 触发蒸馏）
- [ ] 本文件状态与交付一致
- [ ] 避雷清单无过时条目（>90天 → 归档）
- [ ] JOL 校准
- [ ] 抗体有效性
- [ ] 偏好漂移无待确认
- [ ] 四维度文档已更新
- [ ] API 文档覆盖率
- [ ] 决策文档完整
- [ ] 协议合规自检
- [ ] 执行轨迹完整
