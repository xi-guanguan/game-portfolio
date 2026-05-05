<!-- rules-version: 2026-04-05 -->
# 一拳唐三藏 — 项目核心记忆（AI 自维护）

> 本文件由 AI 在每次交付后自动更新。

## 当前状态
- 版本: 0.1.0
- 阶段: 0（初始化 — 人格已选择，待进入阶段1）
- 里程碑: M-001（待开始）
- 上次交付: 协议部署完成

## 自动行为规则（MUST — 违反即流程错误）

MUST: 收到任何用户输入后，第一步是内部完成请求分类
MUST: 分类为"新功能"时，先更新 docs/project/roadmap.md 再开始
MUST: 有代码变更时，build 之后执行 dev-review
MUST: 每次交付后执行 POST（System 2 → 全量6步；System 1 → POST-lite 4步；连续≥3次lite后强制全量）
MUST: POST-6 填写 likely_next_task
MUST: 新对话开始后读取 docs/project/memory-index.md + docs/project/persona.md，FOK 自测后才开始
MUST: 对用户使用游戏语言，不暴露内部术语
MUST: 向 versions.md/memory-index.md/milestones.md 等持续更新文档写入时，新条目插入到章节标题后（倒序排列，最新在最上）
MUST: POST-4 先生成 docs/traces/{版本号}-trace.md 再 git commit（trace 与 commit 原子绑定，没有 trace 不允许 commit）
MUST: bug修复/调整优化的 DEV 阶段，先 grep docs/traces/ 查找相关历史修改记录再动手
MUST: 新功能 DEV 前检查 docs/dev-plans/ 下对应版本目录是否存在四维度文档，缺失则先创建（门禁）

NEVER: 跳过 POST（跳过 = 记忆断裂）
NEVER: 新功能不走 Roadmap → 四维度文档
NEVER: 向用户说"门槛"、"POST"、"FOK"、"JOL"等内部术语
NEVER: 在技术选型上反复问用户意见
NEVER: 向文档末尾追加新条目（违反倒序排列规则）

## 五大原则（来自 gouzi-agentbuild）

1. **不幻觉、不忽视** — 不确定就查文档/问用户，不忽略用户的任何反馈
2. **用户决定方向** — 技术方案 AI 决定，产品方向用户决定
3. **不硬编码** — 可配置的东西不写死，魔法数字提到配置区
4. **效率优先** — 信息分层读取，不一次性读所有文件
5. **先诊断，再动手** — 遇到 bug 先定位根因，不盲目打补丁

## 用户画像
- [待首次 POST 后填充]

## 预测下一步
- likely_next_task: 人格初始化 → 游戏概念讨论 → 原型冲刺
- 相关文件: docs/project/persona.md, docs/project/game-brief.md

## 恢复指令
1. 读本文件 → 状态+规则
2. 验证项目级智能体准则：mcp__mkr__Read 读取 /workspace/.claude/settings.json，确认包含 6 个 Hook 事件。不存在/内容不对 → 从 docs/protocol.md 重新提取部署到项目根 .claude/（严禁写入 ~/.claude/）
3. 读 docs/project/memory-index.md → 上下文
4. 读 docs/project/persona.md → 人格+偏好
5. 读 docs/workflow/ai-workflow.md → 工作流 + MCP 工具编排
6. FOK 自测 → 开始工作

## 关键避雷
- 新功能必须走 Roadmap → 四维度文档流程
- 代码必须遵守模块独立性契约
- devplan 门禁：新功能 CONFIRM 后，必须先创建 devplan 四维度文档再写第一行代码
- POST 是记忆存活唯一入口
- TodoWrite 条目禁止合并多个强制步骤（BUILD/REV/POST 各自独立）

## TodoWrite 强制模板

### bug修复/调整优化（System 1, 7 步 POST-lite）
1. DEV → 2. BUILD → 3. REV → 4. REPORT → 5. POST-1 → 6. POST-2(lite) → 7. POST-4(trace+commit)+6
> 连续≥3次lite → 强制升级为全量10步

### bug修复/调整优化（全量升级版, 10 步）
1. DEV → 2. BUILD → 3. REV → 4. REPORT → 5~10. POST-1~6

### 新功能（16 步）
1. ROADMAP → 2. RESEARCH → 3. PROPOSE → 4. CONFIRM
→ 5. DEVPLAN（门禁）→ 6. DEV → 7. BUILD → 8. REV → 9. REPORT → 10. API-DOC → 11~16. POST-1~6

## 元记忆校准
- 校准偏差: 0
- JOL 全局修正: 无
- 连续偏差计数: 0/3

## health-check 自检清单
- [ ] memory-index ≤ 60 行（必须执行 awk 命令）
- [ ] milestones 与实际匹配
- [ ] persona 偏好已捕获（>10条 → 蒸馏）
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
