# Dispatcher — 协议执行内核 v1.0

> 全向判定器：分类 → 管线绑定 → FSM 守卫 → 中断/恢复 → 状态持久化。
> 将 MUST 规则从"文字约束"转化为"状态机约束"——规范可被压缩遗忘，pipeline.json 中的状态不会丢失。

## 三层状态模型

| 层 | 文件 | 内容 |
|----|------|------|
| 过程层 | `.project/pipeline.json` | 当前管线、步骤、守卫、中断栈 |
| 结果层 | `CLAUDE.md` | 交付成果、状态摘要、恢复指令 |
| 知识层 | `memory-index.md` | 决策、抗体、避雷、回归场景 |

---

## 一、分类器

> 门槛 0。每条用户输入触发。

| 分类 | 判断标准 | 管线 | 认知 | 步骤 |
|------|---------|------|------|------|
| `new_feature` | 增加没有的功能 | pipeline-new-feature | S2 | 16 |
| `bug_fix` | 修复已有功能 | pipeline-bugfix | S1 | 7/10 |
| `adjustment` | 改参数/美化/重构 | pipeline-adjustment | S1 | 7/10 |
| `discussion` | 讨论方向/想法 | pipeline-discussion | S2 | 按需 |
| `screenshot_bug` | 截图+明确问题 | pipeline-bugfix | S1 | 7/10 |
| `screenshot_review` | 截图+无说明 | pipeline-review | 混合 | 按需 |
| `casual` | 闲聊/问候/离题（无功能/策划意图） | — | — | 0 |

> **casual 判定**：用户输入不涉及游戏功能、策划讨论、bug 报告或截图。例如："你好"、"今天天气不错"、"你是谁"。
> casual 不创建管线、不触发 POST，仅按人格配置自然回复。
> casual 仍写入 `last_classification`（type="casual"），但不创建 `active_pipeline`。这保证分类审计轨迹完整。

分类审计：TodoWrite 第一条前缀 `"[new_feature|S2] 添加背包系统"`。casual 无需 TodoWrite 审计前缀（无管线无条目）。

---

## 二、管线模板

**new-feature（16 步）**：
`ROADMAP → RESEARCH → PROPOSE → CONFIRM → DEVPLAN → DEV → BUILD → REV → REPORT → API-DOC → POST-1~6`

**bugfix/adjustment lite（7 步，默认）**：
`DEV → BUILD → REV → REPORT → POST-1 → POST-2(lite) → POST-4+6`

**bugfix/adjustment full（10 步，lite_count ≥ 3 强制）**：
`DEV → BUILD → REV → REPORT → POST-1~6`

**discussion / review**：无固定模板，按需执行。

---

## 三、FSM 守卫

> 🔴 = 硬守卫（绝对阻止），⚪ = 软守卫（可标记跳过）

### new-feature 守卫

| 转换 | 守卫 | 类型 |
|------|------|------|
| ROADMAP→RESEARCH | roadmap.md 已更新 | 🔴 |
| CONFIRM→DEVPLAN | 用户确认（决策文档在 CONFIRM 步骤内创建，非前置条件） | 🔴 |
| DEVPLAN→DEV | 四维度文档已落盘 (`ls docs/dev-plans/v*/ \| wc -l >= 4`) | 🔴 |
| BUILD→REV | build 成功 | 🔴 |
| POST-4→POST-5 | trace 已生成 + git commit 完成 | 🔴 |
| POST-6→DONE | CLAUDE.md 已更新 + likely_next_task | 🔴 |
| REPORT→API-DOC | 审查报告已生成 | ⚪ |
| API-DOC→POST-1 | API 文档覆盖率达标（所有 `return M` 模块有对应 docs/api/*.md） | 🔴 |
| RESEARCH→PROPOSE, PROPOSE→CONFIRM, REV→REPORT | 内部标记完成 | ⚪ |

### bugfix/adjustment 守卫

| 转换 | 守卫 |
|------|------|
| DEV→BUILD | 代码已修改 |
| BUILD→REV | build 成功 🔴 |
| POST-4+6→DONE | trace + commit + self-update 完成 🔴 |

硬守卫失败 → 回退前一步重新执行，不允许跳过。

### lite 模式跳步规则

lite（7 步）相对 full（10 步）跳过 POST-3/POST-5，并合并 POST-4+POST-6：

| full 步骤 | lite 处理 | 说明 |
|----------|----------|------|
| POST-1 | ✅ 执行 | doc-sync |
| POST-2 | ✅ 执行（精简） | 仅抗体+回归场景，跳过"最近变更" |
| POST-3 | ⏭ 跳过 | persona-capture（lite 不做） |
| POST-4 | ✅ 执行 | trace + git commit |
| POST-5 | ⏭ 跳过 | health-check（lite 不做） |
| POST-6 | ✅ 合并入 POST-4 | self-update（与 POST-4 合并为一步） |

FSM 步骤序列：lite = `REPORT → POST-1 → POST-2 → POST-4+6 → DONE`

---

## 四、pipeline.json

### Schema

```json
{
  "$schema": "dispatcher-v1",
  "active_pipeline": {
    "type": "new_feature",
    "task": "添加背包系统",
    "version": "v0.2.0",
    "cognitive_mode": "S2",
    "current_step": "DEV",
    "step_index": 6,
    "total_steps": 16,
    "completed_steps": ["ROADMAP","RESEARCH","PROPOSE","CONFIRM","DEVPLAN"],
    "artifacts": {
      "decision": "docs/decisions/D-002.md",
      "devplan": "docs/dev-plans/v0.2.0-inventory/"
    },
    "started_at": "2026-04-05T10:00:00Z",
    "last_checkpoint": "2026-04-05T12:30:00Z"
  },
  "interrupt_stack": [],
  "lite_count": 0,
  "session_id": "conversation-uuid",
  "last_classification": {
    "type": "new_feature",
    "label": "[new_feature|S2] 添加背包系统",
    "timestamp": "2026-04-05T10:00:00Z"
  }
}
```

### discussion/review 管线 schema 补充

开放式管线（discussion/review）的 `total_steps` 设为 `-1` 表示按需执行：

```json
{
  "active_pipeline": {
    "type": "discussion",
    "task": "讨论关卡设计方向",
    "cognitive_mode": "S2",
    "current_step": "DISCUSS",
    "step_index": 1,
    "total_steps": -1,
    "completed_steps": []
  }
}
```

> discussion 管线结束条件：用户明确表示讨论完毕（"好的"/"就这样"/"可以了"），或产生决策文档。
> review 管线结束条件：6 维度视觉审查完成并向用户报告。
> 结束后 `active_pipeline` → null。如果讨论产生了决策变更，视为交付事件，触发 POST-lite。

**决策变更判定标准**（discussion 管线何时触发 POST-lite）：

| 变更类型 | 判定标准 | 是否触发 POST-lite |
|---------|---------|-------------------|
| 玩法方向调整 | 讨论结论与 game-brief 核心玩法不同 → 需更新 game-brief | ✅ 触发 |
| 技术选型变更 | 讨论结论推翻已有 decisions/D-XXX.md 的结论 | ✅ 触发 |
| roadmap 调整 | 讨论结论导致 roadmap 优先级/范围变化 | ✅ 触发 |
| 纯信息交换 | 未改变任何现有文档的内容（如"这个方案怎么样"→"了解了"） | ❌ 不触发 |
| 灵感记录 | 产生新想法但未落实为功能/决策（记录到 roadmap 待定区即可） | ❌ 不触发 |

> 判定公式：**讨论结束时，是否有≥1个 docs/ 下的文件需要更新？** 有 → 触发 POST-lite；无 → 不触发。

### 写入时机

| 事件 | 操作 |
|------|------|
| 分类完成 | 创建 `active_pipeline` |
| 步骤完成 | 更新 `current_step`/`step_index`，追加 `completed_steps` |
| 产出文件 | 追加 `artifacts` |
| 管线完成 | `active_pipeline` → null，更新 `lite_count` |
| 中断/恢复 | push/pop `interrupt_stack` |

**纪律**：每个步骤完成 → 立即写入 pipeline.json → 然后标记 TodoWrite 完成。

---

## 五、中断/恢复

1. 当前 active_pipeline push 到 interrupt_stack
2. 创建新 active_pipeline（紧急任务）
3. 紧急任务 DONE → pop 恢复原管线（从 `current_step` 继续）
4. 栈深度上限：**3 层**（超过则拒绝中断，见下方溢出处理）
5. **DONE 状态清理**：pop 后如果恢复的管线 `current_step` = "DONE"，直接丢弃（该管线已完成），继续 pop 或置 `active_pipeline` = null

**栈溢出处理**（interrupt_stack 已有 3 层时收到新中断请求）：

| 新请求类型 | 处理 | 对用户说 |
|-----------|------|---------|
| bug_fix（紧急） | 放弃栈底最旧管线（标记"已搁置"），腾出空间入栈 | "手头任务比较多，我先把最早那个搁一搁，优先修这个" |
| new_feature | 拒绝中断，记录到 roadmap 待定区 | "先记下来，等手头的做完再开始" |
| adjustment | 拒绝中断，记录到 roadmap 待定区 | "这个调整先记着，做完当前的就处理" |
| discussion | 直接回应（discussion 无需独占管线），不入栈 | 正常讨论回复 |

> **紧急 bug 特权**：bug_fix 是唯一允许在栈满时通过"丢弃最旧"获得入栈资格的类型，因为 bug 通常比新功能/调整更紧急。被丢弃的管线产物保留，可在日后恢复。

| 用户意图 | 处理 |
|---------|------|
| "先修这个 bug" | 中断（入栈） |
| "不做了，换一个" | 放弃（不入栈，见§5.1 放弃清理） |
| "这个也要做" | 排队（记录 roadmap） |

### TodoWrite 中断状态处理

中断管线时，TodoWrite 条目处理规则：

| 操作 | 处理 |
|------|------|
| 入栈（中断） | 当前所有 TodoWrite 条目保留原状（pending/in_progress 不变）；新管线创建**全新的 TodoWrite 条目集**（覆盖显示）；被中断管线的条目被新条目集覆盖但逻辑上仍存在于 pipeline.json 的 interrupt_stack 中 |
| 出栈（恢复） | 根据 interrupt_stack 中保存的管线状态，**重建 TodoWrite 条目集**：completed_steps 对应的条目标记 completed，current_step 标记 in_progress，后续步骤标记 pending |
| 放弃 | 当前所有 TodoWrite 条目清空，等待新输入创建新条目 |

> **核心原则**：TodoWrite 是会话级可见性工具，pipeline.json 是持久化真相源。中断/恢复时 TodoWrite 从 pipeline.json 重建，不依赖 TodoWrite 自身状态的连续性。

### 管线类型转换

| 当前管线 | 触发条件 | 转换为 |
|---------|---------|--------|
| `review` | 审查中发现 bug 需要修复 | `bugfix`（review 结束 → 创建 bugfix 管线） |
| `discussion` | 讨论中产生新功能需求 | `new_feature`（discussion 结束 → 创建 new_feature 管线） |
| `bugfix`/`adjustment` | 发现复杂度超预期（补丁信号） | S1→S2 升级（管线类型不变，步骤扩展为 10 步） |

> 转换时当前管线正常结束（不入栈），然后创建新管线。

### 5.1 管线放弃时的产物清理

用户明确放弃当前管线（"不做了"/"换一个"）时，已产生的产物处理规则：

| 产物类型 | 处理 | 原因 |
|---------|------|------|
| roadmap 条目 | 标记为"已放弃"（保留条目，不删除） | 留痕审计，将来可能恢复 |
| docs/decisions/D-XXX.md | 保留，文件头追加 `> ⚠️ 已放弃（{日期}）` | 决策记录有历史价值 |
| docs/dev-plans/v{版本}-{功能}/ | 保留，目录名追加 `-abandoned` | 防止与未来新功能目录冲突 |
| 已写入 scripts/ 的代码 | **保留不动**（不回滚 git） | 回滚风险大于保留成本；如需清理由用户手动决定 |
| pipeline.json | `active_pipeline` → null；不入 interrupt_stack | 管线生命周期终止 |
| memory-index.md | 无需更新（放弃不算交付，不触发 POST） | POST 仅交付触发 |

> **原则：保留优于删除**。放弃的产物不占运行成本，但删除可能丢失有价值的思考过程。如果用户日后说"之前那个功能还是做吧"，可以从保留的产物快速恢复。

---

## 六、会话恢复

新对话恢复流程（在 CLAUDE.md 恢复指令基础上）：
1. 读取 pipeline.json → 有活跃管线则从 current_step 继续
2. interrupt_stack 非空 → 告知用户有暂停任务
3. session_id 变化 → 执行完整恢复流程

### 步骤预加载映射

恢复管线后，根据 `current_step` 预加载对应文件以减少后续等待：

| current_step | 预加载文件 |
|-------------|-----------|
| ROADMAP~CONFIRM | `docs/project/roadmap.md`, `docs/workflow/skills/planning-loop.md` |
| DEVPLAN | `docs/workflow/skills/dev-plan.md`, `docs/dev-plans/` 目录 |
| DEV | `artifacts.devplan` 指向的四维度文档, 相关 `scripts/` 源码 |
| BUILD~REV | `docs/workflow/skills/dev-review.md` |
| POST-1~6 | `docs/workflow/skills/memory.md`, `docs/project/memory-index.md` |
| DISCUSS（discussion 管线） | `docs/project/roadmap.md`（讨论可能产生新功能） |

---

## 七、S1/S2 自动判定

| 事件 | 操作 |
|------|------|
| POST-lite 完成 | `lite_count += 1` |
| POST 全量完成 | `lite_count = 0` |
| `lite_count >= 3`（在分类器创建 bugfix/adjustment 管线时检查） | 本次强制 full（管线模板直接使用 10 步） |
| S1 执行中发现 ≥3 模块/架构变更/补丁信号 | 升级 S2（不可降级） |

---

## 八、Skill 绑定

| FSM 步骤 | Skill | 文件 |
|----------|-------|------|
| ROADMAP~CONFIRM | planning-loop | `workflow/skills/planning-loop.md` |
| DEVPLAN | dev-plan | `workflow/skills/dev-plan.md` |
| REV | dev-review | `workflow/skills/dev-review.md` |
| POST-1~6 | memory | `workflow/skills/memory.md` |
| POST-4 | git-version | `workflow/skills/git-version.md` |

FSM 到达步骤 → 加载 Skill → 执行 → 守卫检查 → 推进。

---

## 九、组件关系

| Dispatcher 替代 | 原组件 |
|----------------|--------|
| 分类器 | 门槛 0 分类逻辑 |
| 管线模板+FSM | TodoWrite 状态机/强制模板 |
| pipeline.json | lite_count 隐含规则 |

| 保留不变 | 原因 |
|---------|------|
| 六层记忆 | 知识层，非过程层 |
| 认知增强（FOK/JOL/奥卡姆） | 决策工具 |
| Skill 内容 | 步骤内部逻辑 |
| MUST/NEVER | 兜底（pipeline.json 丢失时降级） |

---

## 十、降级策略

| 场景 | 处理 |
|------|------|
| pipeline.json 丢失 | 降级为 MUST 规则模式 + TodoWrite 模板；从 CLAUDE.md 恢复 `当前状态` + `预测下一步` 推断管线位置；POST-6 时重建 pipeline.json（含 step_index、completed_steps、artifacts） |
| 与实际不一致 | 以 TodoWrite 为准，修正 pipeline.json（保留 artifacts 和 completed_steps） |
| 上下文压缩遗忘 | CLAUDE.md 恢复指令读取 pipeline.json 恢复 |
| pipeline.json 部分损坏 | 保留可读字段，缺失字段从 CLAUDE.md 和 TodoWrite 推断补全 |

### 管线位置推断算法（pipeline.json 丢失时）

当 pipeline.json 完全丢失，按以下优先级推断当前管线状态：

```
1. 读取 CLAUDE.md
   ├─ "当前状态.版本" → 推断版本号
   ├─ "当前状态.阶段" → 推断项目阶段
   └─ "预测下一步.likely_next_task" → 推断下一步意图

2. 扫描文件系统产物
   ├─ ls docs/dev-plans/v{版本}/ → 存在？→ DEVPLAN 已完成
   ├─ ls docs/decisions/D-*.md → 最新决策 → CONFIRM 已完成
   ├─ ls docs/traces/v{版本}-trace.md → 存在？→ POST-4 已完成（该版本已交付）
   ├─ git log --oneline -5 → 最近 commit 信息 → 推断最后交付版本
   └─ ls scripts/ → 有相关代码？→ DEV 已完成

3. 推断规则
   ├─ 有 trace + commit → 管线已 DONE，active_pipeline = null
   ├─ 有 devplan 无 trace → 管线在 DEV~POST 之间
   ├─ 有 decision 无 devplan → 管线在 DEVPLAN 步骤
   ├─ 有 roadmap 条目"开发中"无 decision → 管线在 RESEARCH~CONFIRM 之间
   └─ 无任何产物 → 无活跃管线

4. 重建 pipeline.json
   根据推断结果创建最小可用的 pipeline.json，step_index 设为推断步骤的索引，
   completed_steps 填入已确认完成的步骤，artifacts 从文件系统路径填充。
```

> 推断结果可能不完全精确，但保证不会跳过硬守卫步骤（宁可多执行不可少执行）。

---

## 十一、执行纪律

每次用户输入后：
1. 读取 pipeline.json → 2. 分类输入 → 3. 判断（无管线=新建/一致=继续/不一致=中断判断）→ 4. 检查守卫 → 5. 执行步骤 → 6. 写入 pipeline.json → 循环

Dispatcher 与 TodoWrite **双写**：TodoWrite=会话内可见性，pipeline.json=跨会话持久性。

---

*版本: v1.0 | 创建: 2026-04-05*
