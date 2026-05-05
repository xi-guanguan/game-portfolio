# battle/ — 节奏战斗系统

> BGM驱动的节奏回合制战斗，支持32种技艺+26种乐器效果组合。
> **总计: 13 文件, ~8881 行**

## 文件索引

### 核心节奏系统
| 文件 | 行数 | 说明 |
|------|------|------|
| RhythmEngineV2.lua | 866 | BGM驱动节拍系统，JSON节拍图，普通模式(3跟拍+1抉择)和钢琴模式 |

### 战斗逻辑
| 文件 | 行数 | 说明 |
|------|------|------|
| BattleLogic.lua | 466 | 博弈结算核心：蓄力机制、伤害公式、行动常量 |
| BattleResolver.lua | 955 | 结算执行器：双方行动结算、胜负判定、结果展示 |

### 技艺/乐器效果引擎
| 文件 | 行数 | 说明 |
|------|------|------|
| SkillInstrumentEngine.lua | 1181 | 玩家效果引擎，32技艺+26乐器触发逻辑和钩子系统 |
| EnemySIEngine.lua | 865 | 敌方效果引擎，镜像玩家引擎架构但读取敌方装备 |
| SIPreviewCalculator.lua | 567 | 只读伤害/防御预览，镜像SIEngine但不修改状态 |

### 敌人AI
| 文件 | 行数 | 说明 |
|------|------|------|
| EnemyAI.lua | 101 | 敌方AI决策，按权重+蓄力层选行动 |
| EnemyLoadoutGenerator.lua | 483 | 怪物装备生成器，按等级自动配技艺/乐器 |

### 战斗UI
| 文件 | 行数 | 说明 |
|------|------|------|
| BattleUIBuilder.lua | 1409 | 战斗界面UI构建器（纯创建），颜色常量、蓄力槽、技能按钮 |
| BattleUIUpdater.lua | 797 | 运行时UI更新：血条、蓄力槽、伤害预览、浮动数字 |
| BattlePauseModal.lua | 192 | 战斗暂停弹窗（音量/显示/操作设置） |
| BattleEffects.lua | 370 | 视觉反馈：震屏、立绘闪烁、粒子喷射、屏幕闪光 |

### 教学
| 文件 | 行数 | 说明 |
|------|------|------|
| TutorialController.lua | 629 | 教学战斗状态机，拍到达前时停+按键完成教学 |

## 关键依赖

- **入口**: `screens/BattleScreenV2.lua` 创建并驱动所有战斗模块
- **核心数据**: `core/GameRun`(玩家状态) → `data/SkillData` + `data/InstrumentData`
- **随机种子**: `core/SeedManager` 保证战斗可复现
- **音频同步**: `core/AudioManager.GetBGMTime()` 驱动节拍

## 设计模式

- **钩子系统**: SIEngine 在战斗流程特定时刻触发效果
- **镜像架构**: 敌方引擎完全镜像玩家引擎
- **UI分离**: Builder(创建) / Updater(运行时) 严格分离
