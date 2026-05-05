---
name: memory-freshness-guard
description: >
  记忆文档新鲜度守卫。主动检测记忆文档是否与项目实际版本脱节，超过阈值时阻断新任务，
  强制先补全文档。解决"规则存在但不执行"的问题——把被动声明变成主动检测+阻断。
  MUST trigger when: (1) 会话开始读完记忆文档后，执行版本一致性检查,
  (2) 每次 feat:/fix: 类型的 git commit 之后，检查是否需要同步文档,
  (3) dev-acceptance-sop S2 构建通过后、S3 通知预览前，强制执行文档同步检查。
  不触发: 纯 docs:/chore:/art: 类型的 commit、纯问答、纯阅读。
---

# 记忆文档新鲜度守卫

## 设计背景

问题：`update-memory-docs` 规定了"什么时候该更新"和"更新什么"，但没有**验证是否真的更新了**。
结果：文档从 v0.8.5 断档到 v0.9.29，差了 14 个小版本，新会话读到的"项目全貌"与实际代码相差甚远。
根因：规则是被动声明，没有绑定到工作流节点，没有阻断能力。

## 核心流程

### 触发点 1：会话开始（read-memory-docs 之后）

```
1. 读 session-meta.json → 获取 last_session.version（当前版本）
2. 读主记忆文档 → 提取文档中描述的版本号
   - 主记忆文档 → 搜索 "版本" / "v0." / "v1." 等模式
   - 架构记忆文档 → 同上
3. 计算版本差（minor version gap）
4. 分级响应（见下方）
```

### 触发点 2：每次 feat/fix commit 之后

```
1. 检查本次 commit 改动了哪些文件/系统
2. 对照 update-memory-docs 的变更-文档映射表
3. 检查对应文档是否已包含本次变更的描述
4. 如果缺失 → 立即追加
5. 更新 session-meta.json 的 doc_health 字段
```

### 触发点 3：dev-acceptance-sop S2→S3 之间

```
S2 构建通过后，进入 S3 通知预览之前：
1. 检查本次任务是否是 feat/fix 类型
2. 如果是 → 执行触发点 2 的逻辑
3. 文档同步完成后才进入 S3
```

## 分级响应

| 版本差 | 级别 | 行为 |
|--------|------|------|
| 0 | ✅ 同步 | 静默通过 |
| 1-2 | ⚠️ 轻微滞后 | 警告："记忆文档落后 N 个版本，本次任务完成后同步。" |
| 3-5 | 🔴 严重滞后 | 阻断："记忆文档已落后 N 个版本（文档: vA.B.C，实际: vX.Y.Z）。在开始新任务前，必须先同步文档。" → 读 git log 补全 → 更新文档 → 再开始任务 |
| >5 | 🔴 极度滞后 | 同上，额外提醒用户问题严重性 |

## 版本号提取方法

```
从文档中提取版本号：
1. grep -i "版本" / "version" / "v[0-9]" 
2. 找到最新提及的版本号
3. 如果文档中没有明确版本号 → 视为 v0.0.0（最过期）
```

```
从 git 获取当前版本：
1. 优先读 session-meta.json 的 last_session.version
2. 备选：git tag --sort=-v:refname | head -1
3. 备选：git log --oneline -1 的 commit message 中提取
```

## 文档补全流程（gap >= 3 时执行）

```
1. git log --oneline v{doc_version}..HEAD 获取变更列表
2. 按变更类型分类：
   - feat: → 新功能描述追加到记忆文档
   - fix: → 重要 BUG 修复追加到 BUG 修复经验
   - refactor: → 架构变更追加到架构文档
3. 更新文档中的版本号标记
4. 更新 session-meta.json 的 doc_health
```

## session-meta.json 追踪字段

每次检查后更新：

```json
{
  "doc_health": {
    "last_synced_version": "v0.9.29",
    "main_memory_version": "v0.9.29",
    "arch_memory_version": "v0.9.29",
    "last_check_time": "2026-03-30T05:30:00"
  }
}
```

## 与其他 skill 的协作

| 协作 skill | 关系 |
|-----------|------|
| read-memory-docs | 读完后触发本 skill 的版本检查 |
| update-memory-docs | 本 skill 检测到滞后 → 触发 update 的更新逻辑 |
| dev-acceptance-sop | S2→S3 之间插入本 skill 的检查 |
| context-saver | 文档更新后同步 _summary.md |

## 检查清单

- [ ] 会话开始后，记忆文档版本与项目版本一致？
- [ ] feat/fix commit 后，对应文档已更新？
- [ ] session-meta.json 的 doc_health 是最新的？
