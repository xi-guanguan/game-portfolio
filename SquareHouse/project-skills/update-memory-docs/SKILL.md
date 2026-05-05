---
name: update-memory-docs
description: |
  项目记忆文档自动同步 + Git 自动存档系统。每次回复用户后，自动执行两件事：
  1. 检查本次回复中是否产生了需要记录到 docs/ 文档的变更，并立即更新对应文档
  2. 如果有代码/资源变更，自动 git commit + 版本号递增
  与 read-memory-docs 形成读写闭环：read 在工作前读取上下文，update 在每次回复后同步变更。
  MUST trigger when: 每次回复用户之后（不是每次对话开始，而是对话中的每一次回复），只要本次回复中包含了代码修改、功能实现、BUG修复、素材生成、架构调整、数值调整等任何实质性工作。
  不触发的情况: 纯聊天、纯问答、纯阅读代码未做任何修改、用户只是在讨论方案尚未落地。
---

# 项目记忆文档自动同步 + Git 自动存档

## 执行顺序

每次回复用户后，按以下顺序执行：

```
Step 1: 记忆文档更新（如有需要）
Step 2: Git 自动存档（如有代码/资源变更）
```

两步都是静默执行，不需要告知用户。

---

## Step 1: 记忆文档更新

### 核心规则

**每次回复用户后，执行以下检查流程（内心独白，不输出给用户）：**

1. 本次回复中做了什么实质性工作？
2. 这些工作涉及哪些文档的覆盖范围？
3. 对应文档中是否缺少这些信息？
4. 如果缺少 → 立即追加更新

### 变更-文档映射表

| 本次做了什么 | 更新哪个文档 | 更新什么内容 |
|------------|------------|------------|
| 改了项目概要/文件结构/核心规则/游戏流程 | `节拍前夜记忆文档.txt` | 对应章节的描述 |
| 改了架构/系统/控件/接口/屏幕切换/模块依赖 | `记忆文档-架构与系统.txt` | 架构变更、新增接口、模块关系 |
| 改了规范/发现新方法论/做了重要设计决策 | `记忆文档-规范与历史.txt` | 新规范、决策记录（含原因） |
| 修了BUG（有普遍性教训） | `开发记录/BUG修复经验.txt` | 症状→原因→修复→教训，追加到末尾 |
| 改了技艺/乐器数值、机制、新增/删除 | `游戏设计/技艺与乐器设计文档.txt` | 对应技艺/乐器条目 |
| 改了技艺/乐器图标路径或素材匹配 | `技艺与乐器图标素材对照表.txt` | 对应图标映射条目 |
| 改了地图系统（节点/权重/层级/事件） | `游戏设计/地图系统策划文档.txt` | 对应章节 |
| 改了怪物属性/AI/技能交互 | `游戏设计/怪物间接生效清单.txt` | 对应怪物条目 |
| 生成/新增了图片、音频、音效等素材 | `游戏设计/资源清单.txt` | 追加资源条目（路径+用途） |
| 改了素材规范（尺寸/格式/流程） | `UI设计/游戏素材需求与制作规范.txt` | 对应规范章节 |
| 改了AI工作流/协作方法 | `ai工作流.txt` | 对应章节 |
| 完成了一个功能点/迭代/里程碑 | `开发记录/迭代日志.txt` | 追加日志条目（日期+内容+改动文件） |
| 用户说"收工"/写了开发日记 | `dev-diary/session-meta.json` | 更新 last_session（时间/摘要/下一步/版本）和 stats |
| 完成任务节点/切换任务方向 | `dev-diary/session-meta.json` | 更新 current_activity（timestamp/task/files/session_id），供并行会话读取 |
| 改了AI工作流/关怀规则 | `ai工作流.txt` | 对应章节（含第十六章关怀流程） |

### 更新原则

1. **追加而非覆盖** — 在文档已有内容基础上追加/修改，不要删除或重写无关段落
2. **最小化改动** — 只更新本次变更涉及的部分，不要"顺便整理"整个文档
3. **保持格式一致** — 沿用文档已有的标题层级、列表格式、表格样式
4. **先读后写** — 更新前先读取目标文档当前内容，确认需要改什么
5. **一次可更新多个文档** — 如果本次回复涉及多个领域，并行更新所有相关文档
6. **不打扰用户** — 文档更新是静默执行的后台工作，不需要告知用户"我更新了文档"，除非用户主动问

### 不更新的情况

- 纯对话/问答，无代码或配置变更
- 只是阅读代码，未做任何修改
- 讨论方案但尚未实施
- 变更太微小（如只改了一个拼写错误），不值得记录

### 长任务跨会话断更防护 🔴

**问题**：长任务（如"新手教程大改"、"多日bug修复"）常跨多天、多个会话进行。中间会话往往聚焦于修bug→构建→测试循环，不触发"收工"仪式，导致 session-meta.json 和日记出现多天空白。

**防护规则**：

1. **会话开始时检测断更**：读 session-meta.json 的 `last_session.date`，如果距今 ≥ 2 天，主动用 `git log --since="<上次日期>"` 检查中间是否有 commit。如果有，提醒用户："上次记录是 X 天前，但 git log 显示中间有 N 次提交，要不要补一下 session-meta？"

2. **每次实质性 commit 后更新 session-meta**：不仅在"收工"时更新 session-meta，**每次 git commit 后也顺便更新 `last_session` 的 date/time/summary**。这样即使用户不说"收工"，session-meta 也能保持大致同步。

3. **session-meta 的 summary 允许累积**：对于跨多天的长任务，summary 可以写成累积形式，如"PracticeMode 教程大改——已修复 9+ 个 bug（列表...）"，而不是只记最后一次会话做的事。

**核心教训**：session-meta 的更新不应该只依赖"收工仪式"这一个触发点。Git commit 是更可靠的触发信号——有 commit 就说明有实质工作，就应该更新 session-meta。

---

## Step 2: Git 自动存档 + 自动版本号

### 执行条件

本次回复中包含了**实质性文件变更**（代码、资源、配置等）时，执行 git 存档。
纯聊天不需要存档。

### 前置自检（每次执行前必须检查）

**在执行 git 命令前，必须先确认 git 仓库已初始化：**

```bash
cd /workspace

# 自检1: git 是否可用
if \! command -v git &> /dev/null; then
    echo "[Git] git 未安装，跳过存档"
    exit 0
fi

# 自检2: 仓库是否已初始化
if [ \! -d .git ]; then
    echo "[Git] 仓库未初始化，正在初始化..."
    git init
    git config user.email "maker@taptap.dev"
    git config user.name "TapTap Maker"
    
    # 确保 .gitignore 存在
    if [ \! -f .gitignore ]; then
        cat > .gitignore << 'EOF'
# 构建产物
.build/
dist/

# 临时文件
.tmp/

# 日志
logs/

# 引擎知识库（只读，不属于用户项目）
engine-docs/
examples/
templates/
urhox-libs/
schemas/
prompts/
.emmylua/
lua-tools/

# AI 配置
.claude/
EOF
    fi
    
    git add -A
    git commit -m "chore: 初始化仓库"
    git tag v1.0.0
fi

# 自检3: 是否有需要提交的变更
if git diff --quiet && git diff --cached --quiet && [ -z "$(git ls-files --others --exclude-standard)" ]; then
    echo "[Git] 无变更，跳过存档"
    exit 0
fi
```

**关键：如果 `.git/` 不存在，自动执行 git init + 首次提交 + 打 v1.0.0 tag。**
这确保了无论是新项目还是迁移项目，git 存档都能正常工作。

### 执行步骤（通过自检后）

```bash
cd /workspace
git add -A
git commit -m "<type>: <简短描述>"
```

### commit message 规范

| 前缀 | 场景 | 示例 |
|------|------|------|
| `feat:` | 新功能 | `feat: 添加商店系统` |
| `fix:` | 修 BUG | `fix: 修复战斗结算崩溃` |
| `refactor:` | 重构 | `refactor: 拆分战斗模块` |
| `art:` | 素材变更 | `art: 新增Boss立绘` |
| `docs:` | 仅文档 | `docs: 更新记忆文档` |
| `chore:` | 杂项 | `chore: 清理无用文件` |

### 自动版本号规则

版本号格式：`vX.Y.Z`（大版本.功能版本.补丁版本）

**自动递增逻辑**（根据 commit 类型决定）：

| 改动类型 | 版本号变化 | 示例 |
|---------|----------|------|
| `fix:` / `chore:` / `art:` / `docs:` | Z + 1（补丁） | v3.1.0 → v3.1.1 |
| `feat:` | Y + 1，Z 归零（新功能） | v3.1.5 → v3.2.0 |
| `refactor:` | Y + 1，Z 归零 | v3.2.0 → v3.3.0 |

**X（大版本）不自动递增**，仅当用户明确说"大版本更新"/"发布正式版"时才手动递增。

**执行方式**：
```bash
# 1. 查最新 tag
LATEST=$(git tag --sort=-v:refname | head -1)
# 如果没有 tag，默认 v1.0.0
if [ -z "$LATEST" ]; then LATEST="v1.0.0"; git tag v1.0.0; fi

# 2. 解析版本号
MAJOR=$(echo $LATEST | sed 's/v//' | cut -d. -f1)
MINOR=$(echo $LATEST | sed 's/v//' | cut -d. -f2)
PATCH=$(echo $LATEST | sed 's/v//' | cut -d. -f3)

# 3. 按 commit 类型递增
# feat/refactor → MINOR+1, PATCH=0
# 其他 → PATCH+1

# 4. 打 tag
git tag $NEW_VER
```

同时更新 `.project/project.json` 中的 `version` 字段保持一致。

### 用户交互

- **静默执行** — 正常情况下不需要告知用户
- **用户说"存个档"** — 立即执行 git commit + 告知当前版本号
- **用户问"现在是什么版本"** — 执行 `git tag --sort=-v:refname | head -1` 告知
- **用户说"回滚到上个版本"** — 执行 `git log --oneline -5` 展示历史，确认后 `git checkout`
- **一次对话多次修改** — 每次实质性工作完成后都存一次档

### 故障处理

| 情况 | 处理方式 |
|------|---------|
| git 未安装 | 静默跳过，不报错 |
| .git/ 不存在 | 自动 init + 首次提交（见自检流程） |
| commit 失败 | 打印错误信息但不中断用户工作流 |
| tag 冲突 | 跳过 tag，下次 commit 再尝试 |
