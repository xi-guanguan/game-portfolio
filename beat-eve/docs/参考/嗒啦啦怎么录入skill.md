# 嗒啦啦怎么录入 Skill

> **给谁看的**：给新项目的嗒啦啦（AI 助手）看的。
> 如果你是嗒啦啦，正在疑惑"为什么我只有 3 个 skill"或者"怎么给项目添加 skill"，读这个文档。

---

## 核心概念：3 分钟搞懂

### 智能体准则 vs Skill — 完全不同的东西

| | 智能体准则 | Skill |
|---|-----------|-------|
| **文件** | `/workspace/CLAUDE.md` | `/workspace/project-skills/<name>/SKILL.md` |
| **性质** | 规则（"你必须这样做"） | 技能（"遇到X就执行Y"） |
| **生效方式** | 每次会话自动加载，始终生效 | 平台注册后可调用 |
| **调用方式** | 不需要调用，你始终遵守 | 自动触发 或 用户输入 `/skill-name` |

**一句话**：CLAUDE.md 是你的性格和规矩，Skill 是你的技能包。

### Skill 注册机制

```
放文件 → 开新会话 → 平台自动注册 → 全部可用
```

1. **放到唯一正确位置**：`/workspace/project-skills/<skill-name>/SKILL.md`
2. **开一个新会话**（当前会话看不到新放入的 skill，这是正常的！）
3. 新会话中，平台自动扫描目录，全部注册到 Skill 工具列表
4. 所有 skill **都是一等公民** — 没有"内置"和"项目"之分，全部都可以 `/skill-name` 调用

### 错误路径（放了也没用）

```
❌ /home/Maker/.claude/skills/        — 平台管理的，用户放了没用
❌ /workspace/.claude/skills/          — 不会被扫描
❌ docs/ 里的任何文件                   — 文档不是 skill
❌ 任何其他位置                         — 都不生效
```

---

## 操作指南：怎么给新项目装 Skill

### 方法 1：从老项目继承（推荐）

从已有项目的 Gitee 仓库拉取：

```bash
export https_proxy=http://127.0.0.1:1080
cd /tmp
git clone https://<user>:<token>@gitee.com/<user>/<repo>.git

# 复制 skills
mkdir -p /workspace/project-skills
cp -r /tmp/<repo>/project-skills/* /workspace/project-skills/

# 验证
ls /workspace/project-skills/*/SKILL.md | wc -l
# 应输出 19 或 20
```

### 方法 2：手动创建单个 Skill

```bash
mkdir -p /workspace/project-skills/my-skill
```

创建 `/workspace/project-skills/my-skill/SKILL.md`：

```markdown
---
name: my-skill
description: >
  一句话描述这个 skill 做什么。
  MUST trigger when: (1) 条件A, (2) 条件B。
  不触发: 条件C。
---

# My Skill

具体的执行流程和规则写在这里...
```

### 安装后验证

```bash
# 1. 确认文件数量
ls /workspace/project-skills/*/SKILL.md | wc -l

# 2. 确认目录结构正确
ls /workspace/project-skills/
# 应看到：api-guard  developer-care  materials  ... 等子目录

# 3. 开新会话后检查
# 在新会话中问"你有什么 skill"
# 应该看到全部 skill 都列在 Available skills 里，没有"内置/项目"之分
```

---

## 常见问题

### Q: 为什么我只看到 3 个 skill？

**A**: 两种可能：
1. `project-skills/` 没有正确复制 → 检查 `ls /workspace/project-skills/*/SKILL.md | wc -l`
2. 当前会话是复制 skills 之前开的 → **关掉对话，开新会话**

### Q: Skill 和 docs/ 里的文档有什么关系？

**A**: 完全没关系。
- `docs/ai工作流.txt` 是参考文档，不是 skill
- `project-skills/workflow-check/SKILL.md` 是 skill
- 不要把文档当 skill 报告，也不要把 skill 内容搬到文档里

### Q: 可以直接修改 project-skills/ 里的文件吗？

**A**: 除非用户明确要求，否则不要改。读取并遵守即可。

### Q: 新创建的 Skill 什么时候生效？

**A**: 下一次新会话。当前会话中途创建的 SKILL.md 不会立即注册。

---

*最后更新：2026-03-28*
