
<!-- RECOVERY INSTRUCTIONS -->
<!-- 0. CLAUDE.md 已自动注入 -->
<!-- 1. 读取本文件 → 恢复项目上下文 -->
<!-- 2. 读取 docs/project/persona.md → 加载人格+偏好 -->
<!-- 3. 缺失文件 → 读取 docs/protocol.md 重新部署 -->
<!-- END RECOVERY INSTRUCTIONS -->

# 项目记忆索引

项目：观心
当前版本：v0.1.0
简述：真实修仙养成游戏
最后巩固：2026-04-06

<!-- @seed:midx:project-overview -->
## 项目概况
- 项目：观心 — 真实修仙养成游戏
- 技术栈：UrhoX Lua + NanoVG
- 当前版本：v0.1.0（阶段 0，初始化）
- 云端仓库：Gitee `xi_guanguan/guan-xin`（私有）[date:2026-04-06]
- 取材来源：节拍前夜 `xi_guanguan/beat-eve`（可复用模块库）[date:2026-04-06]

<!-- @seed:midx:key-files -->
## 关键文件
| 文件 | 用途 |
|------|------|
| `.git-deploy-config.json` | 云端推送配置（含认证URL，不推送） |
| `scripts/` | 游戏代码（当前仅 .luarc.json） |
| `docs/` | 项目文档 |

<!-- @seed:midx:decisions -->
## 有效决策
<!-- ⚠️ 倒序排列：最新决策插入到本注释下方 -->
- D-001: [标题]（[版本]）[JOL:0.X]

## 活跃系统契约
| 契约 | 文件 | 状态 |
|------|------|------|

<!-- @seed:midx:dev-plan -->
## 活跃 Dev-Plan
| 版本 | 功能 | 状态 | 路径 |
|------|------|------|------|

<!-- @seed:midx:pitfall-list -->
## 避雷清单
> 踩过的坑，永不再犯。本章节不计入行数上限，严禁压缩。
- **新功能必须走 Roadmap → 四维度文档流程**
- **代码必须遵守模块独立性契约**
- **POST 是记忆存活唯一入口，不可跳过**
- 🔴 **devplan 门禁**：新功能 CONFIRM 后，必须先创建 devplan 四维度文档再写第一行代码。devplan 是 DEV 的前置门禁，不是后补材料

<!-- @seed:midx:todowrite-template -->
## TodoWrite 强制模板
> 本章节不计入行数上限，严禁压缩。

🔴 **原子性铁律：每个编号 = 一个独立 TodoWrite 条目。禁止合并多步为一个条目。**
> 违反案例：`"Build + Dev Review + POST"` 合并了 3 个独立步骤 → 导致 Build 后中断，dev-review 和 POST 被遗忘。
> 正确做法：BUILD、REV、REPORT、POST-1~6 各自独立建条目。

### bug修复/调整优化（10 步）
1. DEV → 2. BUILD → 3. REV → 4. REPORT → 5~10. POST-1~6

### 新功能（16 步）
1. ROADMAP → 2. RESEARCH → 3. PROPOSE → 4. CONFIRM
→ 5. **DEVPLAN（门禁：创建四维度文档，文件落盘后才允许写代码）**
→ 6. DEV → 7. BUILD → 8. REV → 9. REPORT → 10. API-DOC（🔴 硬守卫）→ 11~16. POST-1~6

> POST-4 = trace 生成 + git commit（原子绑定：先写 docs/traces/{版本号}-trace.md 再 commit）

<!-- @seed:midx:antibody-list -->
## 抗体清单
> DEV 阶段修改相关模块前必须查阅。本章节不计入行数上限。
<!-- ⚠️ 倒序排列：最新抗体（编号最大）插入到本注释下方 -->
<!-- - [AB-XXX] [模块名] 抗体描述（触发版本） -->

<!-- @seed:midx:regression-lib -->
## 回归场景库
> REV 阶段审查时必须扫描。本章节不计入行数上限。
<!-- ⚠️ 倒序排列：最新场景（编号最大）插入到本注释下方 -->
<!-- - [RS-XXX] [触发条件] → [现象]（修复版本） -->

<!-- @seed:midx:recent-changes -->
## 最近变更
<!-- ⚠️ 倒序排列：最新条目插入到本注释下方，旧条目自然下沉 -->
- v0.1.0: 云端 Git 部署完成（Gitee 建仓 + 首次推送 32 文件）；节拍前夜取材仓库已拉取，模块菜单已展示待用户选择 [JOL:0.9] [date:2026-04-06]

## 下一步
1. 从节拍前夜取材（用户选模块）
2. 开始游戏原型开发

