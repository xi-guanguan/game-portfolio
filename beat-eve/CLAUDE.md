# 节拍前夜 (Beat Eve) — 项目级 AI 准则

> 每次新会话自动加载。由灰语记忆系统 v3.9.1 掌管。

---

## 恢复指令（新会话必执行）

**每次新会话开始，按以下顺序执行，不可跳过：**

1. 读 `docs/memory-index.md` → 了解项目全貌、当前状态、避雷清单
2. 读 `docs/persona.md` → 了解用户画像、沟通偏好、工作习惯
3. 自测三连：
   - 项目是什么？→ Roguelike节拍音乐对战游戏，UrhoX/Lua，v3.5.x
   - 上次做了什么？→ 查 memory-index.md "最近变更记录"
   - 下一步？→ 查 memory-index.md "likely_next_task"
4. 不够清楚 → 按 memory-index.md "文档读写规则 → 读取规则" 深入阅读
5. 简要告知用户记忆恢复状态（一句话），然后处理用户请求
6. 检查 `docs/skill-config.json` 的 `execution_order` 是否有额外启动步骤

### 任务启动模板

收到非纯讨论任务后，第一个动作：

```
TodoWrite([
  { content: "DEV: [任务描述]", status: "in_progress" },
  { content: "POST-1 更新记忆", status: "pending" },
  { content: "POST-2 持久化", status: "pending" },
  { content: "POST-3 同步随行记忆", status: "pending" }
])
```

---

## 当前状态

| 字段 | 值 |
|------|-----|
| 版本 | v3.5.32 |
| 状态 | v3.5.32 蒸馏#111 长宁-瓦片地图编辑器(L1, 07类) |
| likely_next_task | 补截图/录屏 → 发布创作资源申请帖 → 实机验证v3.5.30 BUG-74修复 → B7 emoji排查 |
| 记忆系统 | 灰语记忆系统 v3.9.1 已部署（含变更映射+skill钩子） |
| 废弃 skill | memory-docs, context-saver（功能已被记忆系统吸收） |

### 用户画像摘要

- 简洁直接，不要冗余解释
- 快速迭代，先做出来再优化
- 直接指出问题，喜欢看到具体改动
- AI辅助开发：用户主导设计，AI写代码
- 主色调 hue=278，强调色 hue=42

---

## 🚨 Git 安全禁令

**一句话原则**：本地工作区 = 圣地。assets/ 和 scripts/ 里的文件，除非用户明确要求修改某个具体文件的内容，否则绝不动。

### 绝对禁止的 git 命令

```
❌ git filter-repo / git filter-branch  — 重写历史 + 删除本地文件
❌ git rm assets/ / git rm scripts/     — 删除游戏资源/代码
❌ git clean -fd / -ffd                 — 删除未跟踪文件
❌ git reset --hard                     — 丢弃所有未提交修改
❌ git checkout -- assets/              — 旧版本覆盖资源
❌ git reflog expire / gc --prune=now   — 销毁恢复点
```

### push 失败 → `git push --force`（本地是主体），绝不 `git pull`

### 远端仓库太大 → 告诉用户去 Gitee 网站清理，不在本地执行破坏性操作

---

## 避雷清单

### 引擎级
- `SetMode()` 已禁用 → 用 `GetWidth()/GetHeight()/GetDPR()`
- NanoVG 必须在 `NanoVGRender` 事件中绘制
- `nvgCreateFont()` 只调用一次
- eventData 必须用 `:GetInt()/:GetFloat()` 访问
- Lua 数组从1开始
- 鼠标按钮用枚举 `MOUSEB_LEFT`，不要用数字0

### 项目级
- BUG-54: DMPanel opacity 继承 → 用 separateOpacity
- BUG-73: 转场第一帧闪烁 → defer到第二帧
- BUG-72c: clientScore 回调不可靠 → 加超时兜底
- BUG-75: ScreenManager快切 → DoSwitch必须设currentName_
- BUG-76: UI transformOrigin用连字符格式("bottom-left")，不是CSS空格格式("left bottom")
- BUG-77: DataOverride.Init()异步加载clientScore → LoadingScreen检查IsLoaded()再切换，但必须加5s超时兜底（BUG-72c回调不可靠会卡死）
- **UIEditOverlay烘焙** 🔴：用户调UI位置后值在个人云端，必须烘焙到baked_overrides.lua才对所有玩家生效。流程：读`/opt/log/dev/user_script.log`的UIL_BACKUP→更新baked_overrides.lua→更新数值总览.md→构建→提交
- **运行时日志**：console输出在`/opt/log/dev/user_script.log`，AI直接读取不需用户贴
- 详见 `docs/memory-index.md` 避雷清单完整版

### 跨项目
- UrhoX 长度单位是米，Y-up左手坐标系
- 内置模型尺寸不要猜 → 用 boundingBox
- 文件路径沙箱：只能用相对路径
- **Task子代理git推送不可信** 🔴：会伪造commit hash和文件路径，push显示成功实际未推送。git推送必须用直接Bash，禁止委托Task子代理
- **SubscribeToEvent("Update",...)会覆盖main.lua的HandleUpdate** 🔴：全局只能有一个Update订阅者，后注册覆盖先注册。需要每帧更新的模块必须由main.lua的HandleUpdate统一驱动，用PostUpdate或模块.Update()方式

---

## 📌 三层架构

| 层 | 路径 | 作用 | 隔离性 |
|----|------|------|--------|
| Skill（通用方法论） | `.claude/skills/<name>/SKILL.md` | HOW — 流程与规范 | 跨项目共享 |
| 项目准则 | `/workspace/CLAUDE.md`（本文件） | WHAT — 安全规则、工作流 | 项目独立 |
| 项目配置 | `docs/skill-config.json` | 参数桥梁 — skill 读取项目特有参数 | 项目独立 |

---

## 📋 开发工作流

**记忆系统优先级**：灰语记忆系统 > skill-config.json > 其他文档。

**执行序列**：
1. 新会话开始 → 执行恢复指令（见上方）
2. 收到任务 → TodoWrite 前置（含 POST 三步）
3. 完成任务 → POST 三步（更新记忆 → 持久化 → 同步随行记忆）
4. 用户说"收工" → 按 `skill-config.json` 的 `execution_order.收工` 执行
5. 修 BUG → **必须先查** `docs/开发记录/BUG修复经验.txt`（变更映射：修完有教训则写回）
6. 继续迭代 → 先查 `docs/开发记录/迭代日志.txt`（变更映射：完成功能则写回）
7. 改架构/系统 → 先查 `docs/记忆文档-架构与系统.txt`（变更映射：改了则写回）
8. 改规范/设计决策 → 先查 `docs/记忆文档-规范与历史.txt`（变更映射：改了则写回）
9. 涉及资源 → 先查 `docs/游戏设计/资源清单.txt`
10. 涉及数值 → 先查 `docs/游戏设计/数值总览.md`
11. 涉及 UI → 必读 skill-config.json `ui-rules` 段

---

## 🔴 POST 工作流（每次交付后必做）

### POST-1: 更新记忆
- `CLAUDE.md`：更新"当前状态"段
- `docs/memory-index.md`：记录变更、更新结构索引
- `docs/persona.md`：捕获新发现的用户特征（如有）

### POST-2: 持久化
- `docs/versions.md`：追加版本行到表头
- `git add -A && git commit`
- 版本号：fix/chore/art/docs → Z+1，feat/refactor → Y+1 Z归零

### POST-3: 同步随行记忆
- persona.md → 合并写入 `.agent/memory-runtime/persona.md`
- 避雷清单[跨项目] → 追加去重写入 `.agent/memory-runtime/antibodies.md`
- preferences.json → 字段级合并写入 `.agent/memory-runtime/preferences.json`

### 跨会话断更防护
- 会话开始：读 `docs/dev-diary/session-meta.json`，距今 ≥ 2 天则提醒补记
- 每次 commit 后：更新 `session-meta.json` 的 `last_session`

---

## 🔴 Gitee 推送准则（强制执行）

用户说"push"/"推送"/"推到云端"时 → **必须先读** `docs/云端推送操作手册.md`，按手册执行。

### 三条红线

```
❌ 绝不在 /workspace/ 执行 git push — 会把 assets/（250MB+）推上去
❌ 绝不推送 assets/ — 图片音频是仓库膨胀的元凶
❌ 绝不跳过手册凭记忆操作
```

---

*由灰语记忆系统 v3.9.1 管理 | 部署: 2026-04-24*
