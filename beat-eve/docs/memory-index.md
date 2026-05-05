# 节拍前夜 (Beat Eve) — 项目记忆索引

<!--
恢复指令（新会话必执行）：
1. 读本文件 → 了解项目全貌和当前状态
2. 读 docs/persona.md → 了解用户画像和沟通偏好
3. 自测：项目是什么？上次做了什么？下一步？
4. 不够清楚 → 按"关键文件速查"深入阅读
5. 简要告知恢复状态，处理用户请求
-->

## 项目概要

| 字段 | 值 |
|------|-----|
| 项目名 | 节拍前夜 (Beat Eve) |
| 类型 | Roguelike 节拍音乐对战策略游戏 |
| 引擎 | UrhoX / TapTap Maker |
| 语言 | Lua 5.4 |
| 版本 | v3.5.x (build 1.0.9) |
| 状态 | v3.5.32 蒸馏#111 长宁-瓦片地图编辑器(L1, 07类)，删除源文件 |
| 方向 | 横屏 |
| 模式 | 单机 (multiplayer.enabled = false) |
| TapTap app_id | 819105 |
| project_id | p_s9hd |

## 代码规模

| 模块 | 文件数 | 行数 | 占比 | 职责 |
|------|--------|------|------|------|
| widgets/ | 50 | 19,022 | 32.9% | UI组件库 |
| screens/ | 11 | 12,264 | 21.2% | 游戏场景 |
| core/ | 17 | 11,276 | 19.5% | 核心系统 |
| battle/ | 16 | 9,575 | 16.6% | 战斗逻辑 |
| data/ | 10 | 2,223 | 3.8% | 游戏数据 |
| 其他 | 12 | 3,475 | 6.0% | 工具/教学/UI美化/i18n |
| **总计** | **116** | **57,835** | **100%** | — |

## 核心架构

```
main.lua → ScreenManager (状态机+菱形虹膜转场)
  → screens/ (Title/Map/Battle/Reward/Shop/Rest/Event/Codex)
    → core/ (GameRun/AudioManager/SaveManager/DrawingMachine/EventBus)
      → battle/ (RhythmEngineV2/BattleLogic/SkillInstrumentEngine/EnemyAI)
        → data/ (SkillData×32/InstrumentData×26/EnemyData×8/MapData×18层)
          → widgets/ (50+可复用NanoVG组件)
```

### 关键技术亮点

1. **DrawingMachine** — 16层NanoVG程序化渲染管线，纯代码绘制无图片依赖
2. **RhythmEngineV2** — BGM驱动节拍系统，PLL视觉时钟，±120ms/±50ms判定窗口
3. **SkillInstrumentEngine** — 32技艺+26乐器钩子驱动效果引擎
4. **SaveManager** — clientScore云端+本地文件双写，优先云端失败回退
5. **GameRun** — 单局运行时：HP/金币/技艺叠加/乐器/蓄力/地图进度

### 核心玩法

- 跟随节拍蓄力 → 技艺+乐器策略对战 → 18层网状地图推进
- 3拍跟拍(允许1miss) → 1拍抉择(奏/鸣/守/歇)
- 伤害 = baseDamage + bonusPerCharge × 蓄力层数
- 蓄力上限3（玩家）/ 2-4（敌人按等级）

## 文档读写规则

### 读取规则（何时读什么）

| 文件 | 用途 | 何时**读取** |
|------|------|-------------|
| `scripts/main.lua` | 游戏入口，UI初始化，屏幕注册 | 了解启动流程 |
| `scripts/core/ScreenManager.lua` | 屏幕状态机 | 添加新屏幕 |
| `scripts/core/GameRun.lua` | 单局运行时数据 | 改游戏机制 |
| `scripts/core/AudioManager.lua` | PLL音频时钟 | 节拍/音效问题 |
| `scripts/core/SaveManager.lua` | 云端+本地存档 | 存档问题 |
| `scripts/core/DrawingMachine.lua` | 16层渲染管线 | UI美化/材质 |
| `scripts/battle/BattleLogic.lua` | 博弈结算v3 | 改战斗规则 |
| `scripts/battle/RhythmEngineV2.lua` | 节拍引擎 | 节拍判定问题 |
| `scripts/battle/SkillInstrumentEngine.lua` | 效果引擎 | 改技艺/乐器效果 |
| `scripts/screens/BattleScreenV2.lua` | 战斗界面 | 改战斗UI |
| `scripts/screens/MapScreen.lua` | 地图界面 | 改地图逻辑 |
| `scripts/data/SkillData.lua` | 32技艺数据 | 加/改技艺 |
| `scripts/data/InstrumentData.lua` | 26乐器数据 | 加/改乐器 |
| `scripts/data/EnemyData.lua` | 8种敌人 | 加/改敌人 |
| `docs/游戏设计/数值总览.md` | 全部数值汇总 | 数值调整 |
| `docs/游戏设计/资源清单.txt` | 音频/图片索引 | 资源引用 |
| `docs/roadmap.md` | 项目路线图v6.1 | 确认优先级 |
| `docs/开发记录/迭代日志.txt` | 迭代历史 | 了解最近变更 |
| `docs/开发记录/BUG修复经验.txt` | BUG经验v5.8 | **修BUG前必查** |
| `docs/记忆文档-架构与系统.txt` | 架构设计、系统接口、模块依赖 | 改架构/系统/接口时**必读** |
| `docs/记忆文档-规范与历史.txt` | 规范、设计决策、历史约定 | 做设计决策/改规范时**必读** |
| `docs/skill-config.json` | skill参数桥梁 | 配置开发流程 |
| `docs/archive/节拍前夜记忆文档-归档-20260424.txt` | 旧主记忆文档（已归档） | 仅当 memory-index 信息不足时翻阅 |

### 写入规则（变更-文档映射）🔴

**每次实质性工作完成后，POST-1 阶段必须按此表同步文档。静默执行，不告知用户。**

| 做了什么变更 | 必须更新的文档 | 文档路径 |
|-------------|--------------|---------|
| 改了文件结构/核心规则/游戏流程 | 本文件(memory-index) | `docs/memory-index.md` |
| 改了架构/系统/接口/模块依赖 | 架构文档 | `docs/记忆文档-架构与系统.txt` |
| 改了规范/做了重要设计决策 | 规范文档 | `docs/记忆文档-规范与历史.txt` |
| 修了BUG（有普遍性教训） | BUG经验 | `docs/开发记录/BUG修复经验.txt` |
| 改了技艺/乐器数值/机制 | 技艺与乐器 | `docs/游戏设计/技艺与乐器设计文档.txt` |
| 改了地图系统 | 地图系统 | `docs/游戏设计/地图系统策划文档.txt` |
| 新增/修改了素材 | 资源清单 | `docs/游戏设计/资源清单.txt` |
| 完成功能点/迭代/里程碑 | 迭代日志 | `docs/开发记录/迭代日志.txt` |
| 改了数值（baked_overrides等） | 数值总览 | `docs/游戏设计/数值总览.md` |
| 改了UI视觉/画图机/美化 | 美术规范 | `docs/UI设计/游戏素材需求与制作规范.txt` |
| 完成路线图中的功能 | 路线图 | `docs/roadmap.md` |
| 新增避雷经验（引擎级/项目级） | 本文件(避雷清单) | `docs/memory-index.md` |
| 代码文件增删/模块重组 | 本文件(代码规模) | `docs/memory-index.md` |

### 更新原则

- **追加不覆盖** — 不删除无关段落，只更新变更涉及的部分
- **先读后写** — 更新前先读取目标文档当前内容
- **静默执行** — 不告知用户"我更新了文档"
- **versions.md 同步** — 每次 POST-2 追加版本行到表头（最新在最上）

## 活跃决策

| ID | 决策 | 状态 | 上下文 |
|----|------|------|--------|
| D-001 | UI系统选用 urhox-libs/UI (Yoga+NanoVG) | 已确定 | 全部UI基于此 |
| D-002 | 画图机16层管线作为统一视觉风格 | 已确定 | v4.0确立 |
| D-003 | 存档双写策略(云端优先+本地备份) | 已确定 | SaveManager |
| D-004 | BGM驱动节拍(PLL视觉时钟) | 已确定 | RhythmEngineV2 |
| D-005 | 记忆系统由灰语记忆系统v3.9.1掌管 | 已确定 | 本次部署 |
| D-006 | 废弃 memory-docs + context-saver skill | 已确定 | 功能被记忆系统吸收 |
| D-007 | skill 通过生命周期钩子自动触发 | 已确定 | 8个事件×19个skill映射表 |

## 系统契约

### 蓄力机制
- 跟拍成功 +1蓄力（上限3，可被技艺修改）
- 奏：消耗1层蓄力攻击
- 鸣：消耗2层蓄力强攻（飞V乐器降为1层）
- 守：不消耗，减伤50%
- 歇：不消耗，回复1HP

### 存档契约
- 写入：clientScore.Set() + File本地备份，双写
- 读取：clientScore.Get() 优先，失败 → 本地File
- 防降级：比较时间戳，拒绝旧数据覆盖

### UI契约
- 全部使用 urhox-libs/UI (Yoga Flexbox)
- 视觉风格通过 DrawingMachine + GameTheme 统一
- 主色调 hue=278，强调色 hue=42

## 避雷清单

### 引擎级
- `SetMode()` 已禁用 → 用 `GetWidth()/GetHeight()/GetDPR()`
- NanoVG 必须在 `NanoVGRender` 事件中绘制
- `nvgCreateFont()` 只调用一次，多次调用会显存泄漏
- eventData 必须用 `:GetInt()/:GetFloat()` 访问
- Lua 数组从1开始，`array[0]` 返回 nil
- `table.unpack()` 不在表构造器最后位置只取第一个值
- 鼠标按钮用枚举 `MOUSEB_LEFT`，不要用数字0
- 程序化材质只用 `PBR/PBRNoTexture.xml` 系列
- 第三人称相机必须用 `ThirdPersonCamera` 库

### 项目级
- BUG-54: DMPanel opacity 继承导致子元素透明 → 用 separateOpacity
- BUG-73: 转场动画第一帧闪烁 → onEnter 不做重UI，defer到第二帧
- BUG-74: widget隐藏/移除时onPointerLeave不触发 → 浮窗必须自带存活检测（每帧检查祖先链可见性）+ 选卡回调中主动Hide + 滚动时onPointerLeave不触发需用鼠标位置检测补偿 + 购买suppress用时间戳不要用计时器 + **SubscribeToEvent("Update",...)会覆盖main.lua HandleUpdate导致全局卡死→必须由main.lua驱动Update**
- BUG-72c: clientScore 回调不可靠 → 加超时兜底
- BUG-75: ScreenManager快切 → DoSwitch必须设currentName_，否则DoDeferredCreate因名称匹配跳过
- BUG-76: UI transformOrigin用连字符格式("bottom-left")，不是CSS空格格式("left bottom")，后者静默回退到"center"
- BUG-77: DataOverride.Init()的clientScore:Get是异步的 → LoadingScreen切换前检查DataOverride.IsLoaded()，但必须加5s超时兜底（BUG-72c回调不可靠会导致永久卡死）
- **UIEditOverlay烘焙工作流** 🔴：用户通过UIEditOverlay调整UI位置后，值保存在个人clientScore（仅本人可见）。**必须烘焙到 `baked_overrides.lua` 才能让所有玩家生效**。流程：读日志→更新baked_overrides.lua→更新数值总览.md→构建→提交
- **运行时日志读取**：游戏运行时的console输出（UIL_BACKUP/FSC_BACKUP/UMC_BACKUP等）保存在 `/opt/log/dev/user_script.log`，AI可以直接读取，不需要用户贴日志
- Git禁令: 禁止 filter-repo/rm assets/clean -fd/reset --hard
- push失败 → `git push --force`，绝不 `git pull`
- 远端仓库太大 → 告诉用户去Gitee网站清理

### 跨项目
- UrhoX 长度单位是米
- Y-up左手坐标系（同Unity）
- 内置模型尺寸不要猜 → 用 boundingBox 或查文档
- 文件路径沙箱：只能用相对路径如 "save.json"
- **Task子代理git推送不可信** 🔴：Task子代理（subagent）执行git clone/push时可能伪造输出（编造commit hash、虚构文件路径），push显示成功但实际未推送。**对策：git推送必须用直接Bash执行，禁止委托给Task子代理**

## 当前状态快照

### 最近完成 (v3.5.x)
- B1-B6 全部BUG修复完成
- 路线图同步到 v6.1，追加 B7/B8/B9/I5
- 游戏介绍文案已编写
- 记忆系统开始部署

### 活跃任务
- 创作资源申请帖已撰写完成（docs/宣发/创作资源申请帖.md），待补截图/录屏后发布
- v3.5.30 BUG-74终修已提交，待实机验证

### 待办（按路线图优先级）
- TitleScreen 实机验证菜单改版+BUG修复效果 → 微调参数
- B7: emoji显示异常排查
- B8: skill格式问题排查
- B9: dwp机制检查
- Q1: 技艺详情弹窗方向优化
- Q2: 踏板变灰优化

### likely_next_task
补截图/录屏 → 发布创作资源申请帖 → 实机验证v3.5.30 BUG-74修复 → B7 emoji排查

## 最近变更记录

| 日期 | 版本 | 变更 |
|------|------|------|
| 2026-05-01 | v3.5.32 | docs: 蒸馏#111 长宁-瓦片地图编辑器(L1, 07类)；删除源文件文档传输.txt |
| 2026-05-01 | v3.5.31 | docs: 撰写TapTap创作资源申请帖（计划三600K/28天），整合72游戏市场分析+44项路线图任务+其他游戏项目 |
| 2026-04-30 | v3.5.30 | BUG-74终修：SubscribeToEvent("Update")会覆盖main.lua HandleUpdate导致全局卡死→改为main.lua驱动SkillTermFloater.Update() |
| 2026-04-29 | v3.5.29 | 烘焙title_menu最新UIEditOverlay调整(translateX=-26,translateY=-18,scale=1.52)到baked_overrides，让全部玩家生效 |
| 2026-04-29 | v3.5.28 | 首次烘焙title_menu/title_logo到baked_overrides(translateX=-1,translateY=-1 / translateY=17) |
| 2026-04-29 | v3.5.27 | DataOverride超时兜底：LoadingScreen等待DataOverride最多5s，超时放行防卡死（BUG-77补丁，应对BUG-72c clientScore回调不可靠） |
| 2026-04-29 | v3.5.26 | DataOverride加载时序修复：LoadingScreen切换条件增加DataOverride.IsLoaded()检查，防止clientScore云端数据未就绪时TitleScreen读到UIEditOverlay默认值导致菜单/logo位置偏移 |
| 2026-04-29 | v3.5.25 | 三项BUG修复：logo translateY恢复云端覆盖读取(撤销硬编码0)+ScreenManager快切修复(DoSwitch设currentName_防DoDeferredCreate跳过)+菜单transformOrigin修正("left bottom"→"bottom-left"解决竖屏菜单底部截断) |
| 2026-04-28 | v3.5.23 | TitleScreen呼吸边框斜边平移修正：w缩50px(BREATH_EDGE_SHRINK)保持角度，修复v3.5.22的skew角度错误 |
| 2026-04-28 | v3.5.22 | TitleScreen呼吸边框斜边左移50px(BREATH_SKEW_EXTRA)+左直角边常亮底线(1.2px/alpha42) — ⚠️ skew角度错误已在v3.5.23修正 |
| 2026-04-28 | v3.5.21 | TitleScreen梯形呼吸虚线边框(30%若隐若现)+弃赛图标左移(marginLeft=8)：borderBg始终可见面板+renderBreathDashes时变dash+M.Update(dt) |
| 2026-04-28 | v3.5.20 | DataOverride添加UILayout自动备份：保存/加载时输出[UIL_BACKUP_START/END]到控制台，与FSC/UMC同机制 |
| 2026-04-28 | v3.5.19 | TitleScreen倒直角梯形菜单+等比缩放重新实现：TitleMenuItems直角梯形渲染+tierSize线性插值(w320→260/h58→46/fs17→14/icon42→32)+overflow=hidden |
| 2026-04-28 | v3.5.18 | TitleScreen菜单项初始全亮修复：入场动画showMenuItem不再设paraBg visible |
| 2026-04-28 | v3.5.17 | TitleScreen菜单回退到v3.5.14版本（倒梯形方案撤销） |
| 2026-04-28 | v3.5.16 | TitleScreen layout overflow修复：菜单项overflow=hidden防溢出+logo maxWidth窄屏适配 |
| 2026-04-27 | v3.5.15 | TitleScreen倒梯形菜单：7项等比缩放(w320→260/h58→46/fs17→14)+直角梯形hover+线性渐变+左边缘高光 |
| 2026-04-27 | v3.5.14 | BUG-74深修：suppress改时间戳(不依赖onUpdate)+SubscribeToEvent懒注册(首次Show时注册)+pcall防崩 |
| 2026-04-26 | v3.5.13 | BUG-74图鉴滚动+商城延迟：onUpdate鼠标位置检测补偿滚动、HideDelayed(0.6)商城购买 |
| 2026-04-26 | v3.5.12 | BUG-74全场景收口：图鉴关闭/点卡、商店点卡/购买均主动Hide浮窗 |
| 2026-04-26 | v3.5.11 | BUG-74最终修复：RewardScreen选卡回调主动Hide浮窗+清理诊断日志 |
| 2026-04-26 | v3.5.10 | GM工具栏子按钮fadeIn修复：入场动画+跳过动画两处同步fadeIn |
| 2026-04-26 | v3.5.9 | 弃赛确认弹窗改DM材质风格+GM.IsGM加debug日志（ID确认匹配） |
| 2026-04-26 | v3.5.8 | TitleScreen修复：翻译键(settings/quit)+弃赛图标替换+弃赛确认弹窗 |
| 2026-04-26 | v3.5.7 | TitleScreen三栏菜单重构：DMPanel/FSC脱钩，TitleMenuItems工厂+平行四边形选中态，7个v2图标 |
| 2026-04-26 | v3.5.6 | BUG-74修复：SkillTermFloater选卡后浮窗残留，增加祖先链可见性检测 |
| 2026-04-24 | v3.5.2+ | B1-B6修复，路线图v6.1，游戏介绍，记忆系统部署 |
| 2026-04-23 | v3.5.2 | B2渐强/B3连锁/B6战斗日志路由修复 |
| 2026-04-22 | v3.5.1 | SkillDetailModal v2.1, FontSize联动 |
| 2026-04-21 | v3.5.0 | TwelveToneDisk, SkillCardWidget统一 |

## 资源概况

- **BGM**: 13首（战斗池6: normal×3/elite×2/boss×1）
- **SFX**: 76个（5旧Sounds/ + 36新audio/sfx/ + 35引擎内置）
- **语音**: 43条（音乐老师教学）
- **节拍图**: 10个JSON (BeatMaps/)
- **图片**: 132个（场景背景12/立绘7/技艺卡32/乐器图标26/四艺8/十二律等/菜单图标8）
- **发布素材**: 已上传TapTap CDN

## Skill 自动触发钩子

**记忆系统作为元 skill，负责在生命周期事件中自动触发其他 skill。**

### 生命周期事件

| 事件 | 触发时机 | 说明 |
|------|---------|------|
| `on_session_start` | 会话恢复后（读完记忆） | 加载 skill 上下文 |
| `on_pre_task` | 收到开发任务、动手之前 | 反思、检查、准备 |
| `on_code_write` | 编写/修改 Lua 代码时 | 代码质量守护 |
| `on_post` | POST-1 同步阶段 | 同步 skill 专属数据 |
| `on_ui_change` | 创建/修改 UI 视觉时 | UI 规范守护 |
| `on_design` | 讨论游戏设计/机制时 | 设计原理引用 |
| `on_asset` | 生成/管理素材时 | 资源规范守护 |
| `on_publish` | 构建/发布/验收时 | 发布流程守护 |

### 已整合 Skill 钩子表 🔴

| Skill | on_session_start | on_pre_task | on_code_write | on_post | 特殊事件 |
|-------|-----------------|-------------|---------------|---------|---------|
| **developer-wellness** | 问候+时间感知+上下文衔接 | — | — | 更新 session-meta | 收工→写日记；周末→周报 |
| **pre-task-reflection** | — | **强制**：结构化反思+预判 | — | — | — |
| **api-guard** | — | — | **强制**：检查不可用/废弃 API | — | — |
| **lua-nil-hole-guard** | — | — | **强制**：检查 table 构造器 nil 空洞 | — | — |
| **ad-reward-guard** | — | — | 写广告代码时：五大风险检查 | — | — |
| **ui-rules** | — | — | — | — | `on_ui_change`：画图机体系+交付检查 |
| **materials** | — | — | — | — | `on_ui_change`：PBR 材质选择指南 |
| **dev-workflow** | — | 指令明晰度检查 | — | S1→S5 验收 SOP | `on_publish`：构建验收 |
| **roadmap-sync** | 加载路线图状态 | — | — | 检查是否完成路线图功能 | — |
| **game-design-principles** | — | — | — | — | `on_design`：引用设计原理 |
| **game-quality-review** | — | — | — | — | `on_design`/`on_publish`：品质评估 |
| **asset-manager** | — | — | — | — | `on_asset`：英文命名+素材库放置 |
| **game-design-studio** | — | — | — | — | `on_design`：GDD 框架 |
| **game-production-pipeline** | — | — | — | — | `on_design`：制作管线 |
| **question-driven-dev** | — | 引导用户给清晰指令 | — | — | — |
| **dev-flow-manager** | — | — | — | — | 用户说"管家"时触发 |
| **skill-creator** | — | — | — | — | 用户说"创建skill"时触发 |
| **memory-docs** | ⛔ 废弃 | — | — | — | — |
| **context-saver** | ⛔ 废弃 | — | — | — | — |

### 执行优先级

```
on_session_start 顺序:
  1. 记忆系统恢复（memory-index + persona）
  2. developer-wellness（问候+时间感知）
  3. roadmap-sync（路线图状态）

on_pre_task 顺序:
  1. pre-task-reflection（反思预判）
  2. question-driven-dev（指令明晰度，仅模糊指令时）
  3. dev-workflow（指令明晰度检查）

on_code_write 顺序（并行检查）:
  1. api-guard（API 可用性）
  2. lua-nil-hole-guard（nil 空洞）
  3. ad-reward-guard（仅广告代码时）

on_post 顺序:
  1. 记忆系统 POST-1/2/3
  2. dev-workflow 验收 SOP（S1-S5）
  3. roadmap-sync（功能完成则同步路线图）
  4. developer-wellness（更新 session-meta）
```

### 触发机制说明

旧记忆系统（memory-docs + context-saver）失败的原因是 skill 无法自触发。
现在由灰语记忆系统在生命周期事件中**主动调度**所有 skill：

1. **强制触发**（标记为"强制"的）：无条件执行，不可跳过
2. **条件触发**：匹配场景时自动执行（如 `on_ui_change` 仅在 UI 变更时）
3. **按需触发**：仅在用户明确要求时执行（如 skill-creator、dev-flow-manager）

AI 在每个生命周期事件点，扫描上方钩子表，执行所有匹配的 skill。
这确保了 skill 不是"死的文档"而是"活的工作流"。

---
*由灰语记忆系统 v3.9.1 生成 | 更新: 2026-04-24*
