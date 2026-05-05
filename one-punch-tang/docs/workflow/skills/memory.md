
# Skill: 记忆维护 v9.0

> 六层记忆模型：TodoWrite(执行) → CLAUDE.md(核心) → memory-index(召回) → structured(结构化) → archive(归档)
> 所有记忆操作对用户完全透明。

## 触发条件

- 交付后（POST-2 ~ POST-6）
- 新对话开始时（门槛 4）
- 预研准备阶段

---

<!-- @seed:mem:create -->
## 一、创建（含 JOL 标注）

| 事件 | 写入 | JOL 初始值 |
|------|------|-----------|
| 协作提案确认 | docs/decisions/D-XXX.md | 0.9 |
| 四维度文档创建 | docs/dev-plans/ | 0.9 |
| 用户明确偏好 | docs/project/persona.md | 0.95 |
| 隐式偏好推断 | docs/project/persona.md | 0.6 |
| 新系统契约 | docs/contracts/ | 0.85 |
| 完成里程碑 | docs/project/milestones.md | 0.8 |
| 踩坑记录 | docs/project/memory-index.md 避雷清单 | 0.8 |
| API 文档归档 | docs/api/ | 0.85 |

每创建一条记忆，同步更新 docs/project/memory-index.md。

---

<!-- @seed:mem:retrieve -->
## 二、检索（FOK 驱动）

| 级别 | 时机 | 读什么 |
|------|------|--------|
| 1 | 每次必读 | docs/project/memory-index.md |
| 1.5 | FOK 后 | 低 JOL（<0.7）的源文件 |
| 2 | 预研时 | docs/decisions/ + docs/contracts/ + docs/dev-plans/ |
| 3 | 记忆不足 | 定点读代码 → 回写记忆 |
| 4 | 审查冲突 | 全量回顾 docs/decisions/ |
| 5 | 兜底 | docs/archive/ |

---

<!-- @seed:mem:consolidate -->
## 三、巩固

> 触发：可计入行数 > 60 / 里程碑完成 / 阶段转换
> 豁免章节不计入行数：避雷清单、TodoWrite 强制模板、抗体清单、回归场景库

**必须执行 shell 命令检查**（不允许目测跳过）：
```bash
cd docs/project && awk '
/^## (避雷清单|TodoWrite 强制模板|抗体清单|回归场景库|health-check 自检清单)/{exempt=1}
/^## /{if(exempt && !/^## (避雷清单|TodoWrite 强制模板|抗体清单|回归场景库|health-check 自检清单)/)exempt=0}
{total++; if(exempt)ex++}
END{printf "总%d 豁免%d 可计入%d\n",total,ex,total-ex}
' memory-index.md
```
> 豁免章节：避雷清单、TodoWrite 强制模板、抗体清单、回归场景库、health-check 自检清单。
> 如果项目新增了其他固定模板章节，在 awk 的正则中追加章节名。

**巩固流程（先归档再压缩）** 🔴：
1. **归档**：将即将被压缩的详细内容写入 `docs/archive/memory-index-vX.X.X-detail.md`
2. **压缩**：瘦身到 ≤ 55 行。优先级：合并同类 → 压缩描述 → 折叠旧变更为一行
3. **验证**：再次执行 awk 命令确认 ≤ 55

**禁止直接删除详细内容**——archive 是冷存储，确保信息可追溯。

---

<!-- @seed:mem:forget -->
## 四、遗忘（时效性审查）

> ~~原设计使用贝叶斯衰减公式，但 AI 无跨会话持久化能力，无法跟踪 `days_since_last_use`。~~
> 降级为**基于日期标记的手动审查**。

**日期标记规则**：每条记忆写入时附加创建日期 `[date:YYYY-MM-DD]`。

**巩固时审查**（POST-5 或巩固触发时）：
```
当前日期 - 记忆日期 = 存活天数

存活 ≤ 30 天 → 活跃（保留）
30 < 存活 ≤ 90 天 → 休眠（检查：最近是否引用过？是→保留，否→标记待归档）
存活 > 90 天 → 归档（移至 docs/archive/）
```

**判断辅助**：巩固时对每条休眠/待归档记忆，问"这条记忆是否在最近的开发中被实际使用过？"——基于当前会话上下文做定性判断。

---

<!-- @seed:mem:meta-calibration-loop -->
## 四½、元记忆校准循环

> POST-5 执行校准，CLAUDE.md 持久化校准状态。

**校准流程**（定性判断，非精确计算）：
1. 回顾本次会话中 JOL 标注的记忆——使用时是否准确？
2. 发现**严重偏差**（标注 JOL≥0.8 但实际使用时出错/需要重新查阅）→ 降低该记忆的 JOL 值
3. 本次会话有 ≥2 条记忆出现严重偏差 → 更新 CLAUDE.md 元记忆校准区，标记"本轮有过度自信"
4. 连续 3 次会话均标记"过度自信" → 全局降低 JOL 初始值 -0.1（系统性修正）
5. 更新 CLAUDE.md 中的校准字段

**CLAUDE.md 元记忆校准字段**：
```
## 元记忆校准
- 校准偏差: 0          ← 上次偏差值
- JOL 全局修正: 无      ← 触发全局修正后记录（如 "-0.1"）
- 连续偏差计数: 0/3     ← 达到 3/3 触发全局修正后重置
```

---

<!-- @seed:mem:distill -->
## 五、蒸馏

| 输入 | 蒸馏为 | 输出位置 |
|------|--------|---------|
| persona 偏好 >10 条 | ≤3 行画像 | docs/project/memory-index.md 头部 |
| 同类踩坑 >=3 条 | 1 行备忘 | docs/project/memory-index.md 避雷清单 |
| 被否决方案 >=3 条 | 1 行"不做"清单 | docs/project/memory-index.md 避雷清单 |

**触发机制**：蒸馏检查在 **POST-5 health-check** 中执行（与 #3 persona 完整性检查联动）：
1. 数 persona.md 中的偏好条目数 → >10 触发蒸馏
2. 数 memory-index.md 避雷清单中同类条目 → >=3 触发合并
3. 数 decisions/ 中被否决方案 → >=3 触发归纳

---

<!-- @seed:mem:persona-capture -->
## 六、Persona 三时机捕获

| 时机 | 触发 | 置信度 |
|------|------|--------|
| 实时 | 用户明确表达偏好 | [confidence:0.9] |
| POST 回顾 | POST-3 隐式推断 | [implicit][confidence:0.6] |
| 蒸馏 | 偏好 >10 条 | 取最高置信度 |

**隐式偏好推断（POST-3 详细指导）**：
分析以下 4 种行为模式：
- 用户在 A/B 选项中选了 A → 推断偏好（附 `[implicit][confidence:0.6]`）
- 用户手动修改了 AI 交付的代码 → 分析修改意图，推断编码风格偏好
- 用户对某类提案直接说"行"而对另一类详细讨论 → 推断信任度差异
- 用户忽略了 AI 的某个建议（未回应）→ **不记录**（沉默不等于否定）

**偏好漂移检测**：
- 新偏好与 persona.md 已有偏好矛盾 → 标记 `[drift][drift-count:1]`
- 再次出现同一偏好不一致 → 递增 `[drift-count:N]`（在 persona.md 对应条目上更新计数）
- `drift-count` 达到 3 → 降级旧偏好（降低 confidence），用新偏好替代
- 存在 `[drift]` 标记时 → 下次交互主动询问用户确认
- 对话模板：`"我注意到你之前偏好 X，但最近几次选择了 Y，是改主意了吗？"`
- 用户确认漂移 → 清除 `[drift]` 标记，更新为新偏好 `[confidence:0.9]`

---

<!-- @seed:mem:health-check -->
## 七、Health-check（POST-5）

| # | 检查项 | 合格标准 |
|---|--------|---------|
| 1 | memory-index 行数 | ≤ 60 可计入 |
| 2 | milestones 匹配 | 与实际版本一致 |
| 3 | persona 完整性 | 本次偏好已捕获 |
| 4 | CLAUDE.md 状态 | 与交付一致 |
| 5 | 避雷清单时效 | 无过时条目 |
| 6 | JOL 校准 | 偏差 ≤ 0.3 |
| 7 | 抗体有效性 | bug 被覆盖或新抗体已添加 |
| 8 | 偏好漂移 | 无待确认 [drift] |
| 9 | 四维度文档同步 | 03-progress.md 已更新（**有活跃 dev-plan 时检查；无则跳过**） |
| 10 | API 文档覆盖率 | 所有  模块在  有对应 .md（**缺失 → 当场生成，不可跳过**） |
| 11 | 决策文档完整 | memory-index 有效决策每条 D-XXX → `docs/decisions/D-XXX.md` 存在 |
| 12 | 协议合规自检 | 抗体 ≥3 条指向同一根因 → 标记结构性问题；有应执行但被跳过的步骤 → 补抗体 |
| 13 | 执行轨迹完整 | 当前版本有对应 `docs/traces/{版本号}-trace.md`；缺失 → 补建；超 10 个 → 归档旧版本 |

---

<!-- @seed:mem:claude-md-update -->
## 八、CLAUDE.md 自更新（POST-6）

**更新范围**：
- 当前状态：版本号、阶段、里程碑、上次交付
- 用户画像：≤5 条核心特征
- 关键避雷：≤6 条最高频
- likely_next_task：必填 + 相关文件
- 元记忆校准：偏差和全局修正

**容量约束**：≤ 80 行有效内容（固定模板部分如 TodoWrite 模板、health-check 清单、恢复指令不计入）。

---

<!-- @seed:mem:claude-md-template -->
## 九、CLAUDE.md 初始模板

```markdown
# [项目名] — 项目核心记忆（AI 自维护）

> 本文件由 AI 在每次交付后自动更新。

## 当前状态
- 版本: 0.1.0
- 阶段: 1（原型冲刺）
- 里程碑: M-001（待开始）
- 上次交付: 初始化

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

## 用户画像
- [待首次 POST 后填充]

## 预测下一步
- likely_next_task: [待填充]
- 相关文件: [待填充]

## 恢复指令
1. 读本文件 → 状态+规则
2. 🔴 **验证项目级智能体准则**：`mcp__mkr__Read` 读取 `{项目根}/.claude/settings.json`，确认包含 6 个 Hook 事件。不存在/内容不对 → 立即从 `docs/protocol.md` 重新提取并部署到**项目根** `.claude/`（严禁写入 `~/.claude/`）
3. 读 docs/project/memory-index.md → 上下文
4. 读 docs/project/persona.md → 人格+偏好
5. 读 docs/workflow/ai-workflow.md → 工作流 + MCP 工具编排（28 工具 × 5 管线 × 阶段映射）
6. FOK 自测 → 开始工作

<!-- @seed:mem:tpl-key-pitfalls -->
## 关键避雷
- 新功能必须走 Roadmap → 四维度文档流程
- 代码必须遵守模块独立性契约
- 🔴 **devplan 门禁**：新功能 CONFIRM 后，必须先创建 devplan 四维度文档再写第一行代码。devplan 是 DEV 的前置门禁，不是后补材料
- POST 是记忆存活唯一入口
- TodoWrite 条目禁止合并多个强制步骤（BUILD/REV/POST 各自独立）

<!-- @seed:mem:tpl-todowrite-template -->
## TodoWrite 强制模板

🔴 **原子性铁律：每个编号 = 一个独立 TodoWrite 条目。禁止合并多步为一个条目。**
> 违反案例：`"Build + Dev Review + POST"` 合并了 3 个独立步骤 → 导致 Build 后中断，dev-review 和 POST 被遗忘。
> 正确做法：BUILD、REV、REPORT、POST-1~6 各自独立建条目。

### bug修复/调整优化（System 1, 7 步 POST-lite）
1. DEV → 2. BUILD → 3. REV → 4. REPORT → 5. POST-1 → 6. POST-2(lite) → 7. POST-4(trace+commit)+6
> 连续≥3次lite → 强制升级为全量10步

### bug修复/调整优化（全量升级版, 10 步）
1. DEV → 2. BUILD → 3. REV → 4. REPORT → 5~10. POST-1~6

### 新功能（16 步）
1. ROADMAP → 2. RESEARCH → 3. PROPOSE → 4. CONFIRM
→ 5. **DEVPLAN（门禁：创建四维度文档，文件落盘后才允许写代码）**
→ 6. DEV → 7. BUILD → 8. REV → 9. REPORT → 10. API-DOC（🔴 硬守卫）→ 11~16. POST-1~6

> POST-4 = trace 生成 + git commit（原子绑定：先写 docs/traces/{版本号}-trace.md 再 commit）

<!-- @seed:mem:tpl-meta-calibration -->
## 元记忆校准
- 校准偏差: 0
- JOL 全局修正: 无
- 连续偏差计数: 0/3

<!-- @seed:mem:tpl-health-check-list -->
## health-check 自检清单
- [ ] memory-index ≤ 60 行 🔴 **必须执行 awk 命令并贴出数字**（不允许目测）
- [ ] milestones 与实际匹配
- [ ] persona 偏好已捕获（>10条 → 触发蒸馏）
- [ ] 本文件状态与交付一致
- [ ] 避雷清单无过时条目（检查 [date:] 标记，>90天 → 归档）
- [ ] JOL 校准（有严重偏差的记忆 → 降低 JOL；本轮≥2条偏差 → 标记过度自信）
- [ ] 抗体有效性
- [ ] 偏好漂移无待确认（检查 [drift-count:N]，N≥3 → 降级旧偏好）
- [ ] 四维度文档已更新（**有活跃 dev-plan 时检查；无则跳过**）
- [ ] API 文档覆盖率（`ls scripts/` 所有 `return M` 模块在 `docs/api/` 有对应 .md；缺失 → **当场生成，不可跳过**）
- [ ] 决策文档完整（memory-index 有效决策每条 D-XXX → `docs/decisions/D-XXX.md` 存在）
- [ ] 协议合规自检（抗体 ≥3 条指向同一根因 → 标记结构性问题；有应执行但被跳过的步骤 → 补抗体）
- [ ] 执行轨迹完整（当前版本有对应 docs/traces/{版本号}-trace.md；缺失 → 补建；超 10 个 → 归档旧版本）
```

---

<!-- @seed:mem:reverse-order-rule -->
## 十、倒序排列规则（Reverse Chronological Order）

> **通用原则：所有持续追加、包含版本/时间信息的文档章节，必须最新条目在最上面。**
> 
> 这确保任何人（AI 或用户）打开文档时，第一眼看到的就是最新状态，无需滚动。

### 受管控的文档与章节

| 文档 | 章节 | 排列规则 | 操作方式 |
|------|------|---------|---------|
| `versions.md` | 整个版本表格 | 最新版本在表格第一行 | 表头下方插入新行 |
| `memory-index.md` | 最近变更 | 最新变更在最上面 | 章节标题后插入新条目 |
| `memory-index.md` | 有效决策 | 最新决策在最上面 | 章节标题后插入新条目 |
| `memory-index.md` | 抗体清单 | 最新抗体（AB 编号最大）在最上面 | 章节标题后插入新条目 |
| `memory-index.md` | 回归场景库 | 最新场景（RS 编号最大）在最上面 | 章节标题后插入新条目 |
| `milestones.md` | 里程碑列表 | 最新里程碑在最上面 | 章节标题后插入新块 |
| `roadmap.md` | 已完成版本 | 最近完成的在最上面 | 章节标题后插入新块 |
| `persona.md` | 用户偏好记录 | 最新偏好在最上面 | 章节标题后插入新条目 |
| `03-progress.md` | 变更日志 | 最新日志在最上面 | 章节标题后插入新块 |
| `decisions/` | 按文件名排序 | D 编号最大的最新 | 新建时用递增编号 |

### 操作范式

```
## 章节标题
- [NEW] 最新条目 ← 每次追加到这里
- [OLD] 较早条目
- [OLDEST] 最早条目
```

**表格类**：
```
| 版本 | 日期 | 摘要 |
|------|------|------|
| v1.3.0 | 2024-12-20 | ← 最新，在表头下方第一行
| v1.2.0 | 2024-12-15 |
| v1.1.0 | 2024-12-10 | ← 最早
```

**日志类**：
```
## 变更日志

### 2024-12-20 ← 最新日期在最上面
- 新增功能 X

### 2024-12-15
- 修复 Bug Y

### 2024-12-10 ← 最早日期在最下面
- 方案定稿
```

### POST 写入时的强制检查

POST-2（memory-update）和 POST-4（git commit）写入上述文档时：
1. **定位到章节标题**（如 `## 最近变更`）
2. **在标题的下一行插入新条目**（不是追加到末尾）
3. **不移动已有条目的位置**

**NEVER**：在列表末尾追加新条目（这会导致最新内容沉底）
**ALWAYS**：在章节标题后、已有条目前插入新条目

---

<!-- @seed:mem:capacity-budget -->
## 容量预算

| 文件 | 上限 | 超限处理 |
|------|------|---------|
| CLAUDE.md | 80 行有效内容（固定模板不计入） | 压缩 |
| docs/project/memory-index.md | 60 行可计入 | 巩固到 ≤55 |
| 单条决策 | 15 行 | 合并 |
| persona 偏好 | 10 条 | 蒸馏 |

