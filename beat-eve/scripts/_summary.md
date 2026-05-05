# 模块索引

> 用途：每步开始前读此文件（~50行有效内容），判断哪些 `_summary.md` 需要深入。
> 格式：每模块 2 行——第 1 行"它是什么"，第 2 行"谁用它/它用谁"。
> 路径：均相对于 `scripts/`，`_summary.md` 在对应目录下。

**项目**: 音乐节奏Roguelike卡牌游戏（类杀戮尖塔），BGM驱动节拍战斗 + 18层网状地图探索。~70文件, ~40000+行。

## battle/

节奏战斗系统：节拍引擎(RhythmEngineV2)、技艺/乐器效果引擎(SIEngine)、AI决策、战斗UI。13文件~8881行。
← screens/BattleScreenV2 驱动 | → 读 core/GameRun + data/SkillData + data/InstrumentData

## core/

核心系统：GameRun(状态)、SaveManager(存档)、SeedManager(随机)、DrawingMachine(渲染管线)、AudioManager(音频)、ScreenManager(场景切换)、GameTheme(主题色)、Settings(设置)。17文件~6759行。
← 被所有模块依赖（底层） | → 无上层依赖

## data/

静态数据表：EnemyData(敌人)、SkillData(32技艺)、InstrumentData(26乐器)、MapData(地图)、教学文案。10文件~2074行。
← 被 battle/ + screens/ 读取 | → 读 core/SeedManager。**改数值只需看这里**

## screens/

10个游戏场景：BattleScreenV2、MapScreen、ShopScreen、EventScreen、RestScreen、RewardScreen、TitleScreen等。10文件~9741行。
← main.lua 注册到 ScreenManager | → 用 widgets/ + core/ + data/

## widgets/

UI控件(36文件~13264行)：战斗控件、弹窗、设置面板、debug_tabs/开发者工具。
← 被 screens/ 使用 | → 用 core/DrawingMachine + core/GameTheme

## utils/

战利品抽取工具(LootUtils)。1文件~268行。
← 被 RewardScreen + ShopScreen 调用 | → 无外部依赖。极少改动

## ui/

UI特效：RarityStyle(品质颜色)、LootBeam(光束)、ModalGlow(辉光)、ButtonGlow(按钮发光)。4文件~480行。
← 被 screens/ + widgets/ 引用 | → 无外部依赖

## tools/

离线工具：BeatMapGenerator(节拍图生成器)。1文件~190行。
独立运行，不被运行时引用

## memory/

游戏记忆存档数据(game-memory.lua)。1文件~24行。
← 被 core/SaveManager 读写 | → 无外部依赖。极少改动

## main.lua

游戏入口(137行)：初始化UI/音频/存档 → 注册所有屏幕 → 启动标题界面。

## 高频查询索引

**屏幕注册名**: title, map, battle_v2, shop, event, tutorial_event, rest, reward, codex
**游戏流程**: TitleScreen →[新游戏]→ TutorialEvent → MapScreen →(战斗/休息/商店/事件循环)→ Boss → 通关
