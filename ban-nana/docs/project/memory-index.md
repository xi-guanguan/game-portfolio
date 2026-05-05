<!-- RECOVERY INSTRUCTIONS -->
<!-- 0. CLAUDE.md 已自动注入 -->
<!-- 1. 读取本文件 → 恢复项目上下文 -->
<!-- 2. 读取 docs/project/persona.md → 加载人格+偏好 -->
<!-- 3. 缺失文件 → 读取 docs/protocol.md 重新部署 -->
<!-- END RECOVERY INSTRUCTIONS -->

# 项目记忆索引

项目：搬nana
当前版本：v0.0.0
简述：猴子经营香蕉农场的放置经营游戏（Monkey Mart 式）
最后巩固：2026-04-08

<!-- @seed:midx:project-overview -->
## 项目概况
- 引擎：UrhoX / SCE 星火编辑器
- 渲染：NanoVG 程序化（场景）+ 三管道混合（角色/UI/复杂物品）
- 视角：等距 2.5D 俯视角，大农场地图 + 摄像机跟随
- 屏幕：横屏 landscape
- 核心循环：种植→收割→搬运→上架→顾客购买→金币→解锁/升级

<!-- @seed:midx:key-files -->
## 关键文件
| 文件 | 用途 |
|------|------|
| docs/project/game-brief.md | 游戏设计简报（玩法+地图+核心循环+实体定义） |
| docs/project/art-plan.md | 美术方案 v1.1（色盘+三管道+场景渲染分工+AI生图规范） |
| docs/project/ui-style-guide.md | UI 风格指南（配色/字体/间距/素材尺寸） |
| docs/project/design-language.md | 设计语言（底线约束：字号/安全区/按钮/渲染规则） |
| docs/workflow/question-driven-dev.md | 提问式开发方法论（越辩越明） |
| docs/workflow/ai-workflow.md | AI 协作工作流（共创协议 v8.0） |
| assets/image/monkey-mart-gameplay-detail.png | Monkey Mart 参考截图（玉米区+货架+收银台） |

<!-- @seed:midx:decisions -->
## 有效决策
<!-- ⚠️ 倒序排列：最新决策插入到本注释下方 -->
- D-004: 设计语言最小字号 ≥ 20px 红线（v0.0.0）[JOL:0.95]
- D-003: 场景渲染分工——地图NanoVG程序化，角色/UI三管道混合（v0.0.0）[JOL:0.9]
- D-002: 采用 NanoVG 主渲染方案（非 Sprite2D），与马里奥示例同架构（v0.0.0）[JOL:0.9]
- D-001: 大农场地图+摄像机跟随，放弃单屏固定布局（v0.0.0）[JOL:0.95]

## 活跃系统契约
| 契约 | 文件 | 状态 |
|------|------|------|
| 热带香蕉色盘 | art-plan.md §2.1 | 生效 |
| 三条管道可互换 | art-plan.md §1.3 | 生效 |
| 场景渲染分工 | art-plan.md §1.4 | 生效 |
| 设计语言底线 | design-language.md | 生效 |

<!-- @seed:midx:dev-plan -->
## 活跃 Dev-Plan
| 版本 | 功能 | 状态 | 路径 |
|------|------|------|------|
| （暂无） | — | — | — |

<!-- @seed:midx:pitfall-list -->
## 避雷清单
> 踩过的坑，永不再犯。本章节不计入行数上限，严禁压缩。
- **新功能必须走 Roadmap → 四维度文档流程**
- **代码必须遵守模块独立性契约**
- **POST 是记忆存活唯一入口，不可跳过**
- **devplan 门禁**：新功能 CONFIRM 后，必须先创建 devplan 四维度文档再写第一行代码
- **概念图不要把所有内容塞进单屏**：Monkey Mart 式游戏必须是大地图+摄像机跟随
- **AI 生图前先看截图参考**：不要凭空想象，对照实机截图校准风格

<!-- @seed:midx:todowrite-template -->
## TodoWrite 强制模板
> 本章节不计入行数上限，严禁压缩。

🔴 **原子性铁律：每个编号 = 一个独立 TodoWrite 条目。禁止合并多步为一个条目。**

### bug修复/调整优化（System 1, 7 步 POST-lite）
1. DEV → 2. BUILD → 3. REV → 4. REPORT → 5. POST-1 → 6. POST-2(lite) → 7. POST-4(trace+commit)+6

### bug修复/调整优化（全量升级版, 10 步）
1. DEV → 2. BUILD → 3. REV → 4. REPORT → 5~10. POST-1~6

### 新功能（16 步）
1. ROADMAP → 2. RESEARCH → 3. PROPOSE → 4. CONFIRM
→ 5. **DEVPLAN（门禁）**
→ 6. DEV → 7. BUILD → 8. REV → 9. REPORT → 10. API-DOC → 11~16. POST-1~6

<!-- @seed:midx:antibody-list -->
## 抗体清单
> DEV 阶段修改相关模块前必须查阅。本章节不计入行数上限。
<!-- ⚠️ 倒序排列：最新抗体（编号最大）插入到本注释下方 -->

<!-- @seed:midx:regression-lib -->
## 回归场景库
> REV 阶段审查时必须扫描。本章节不计入行数上限。
<!-- ⚠️ 倒序排列：最新场景（编号最大）插入到本注释下方 -->

<!-- @seed:midx:recent-changes -->
## 最近变更
<!-- ⚠️ 倒序排列：最新条目插入到本注释下方，旧条目自然下沉 -->
- v0.0.0: 项目设计阶段——完成 game-brief、art-plan v1.1、design-language、提问式开发方法论 [JOL:0.85]

## 下一步
1. 新对话：提问式开发——AI 逐步提问，问出完整游戏设计细节
2. 等其他项目美术方案产出后，严格讨论美术基底
3. 设计确认后：搭建等距引擎最小原型（地图+摄像机+角色移动）
