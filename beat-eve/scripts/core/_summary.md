# core/ — 核心系统层

> 游戏状态、随机、存档、UI框架、音频、开发者工具六大子系统。
> **总计: 17 文件, ~6759 行**

## 文件索引

### 游戏状态管理
| 文件 | 行数 | 说明 |
|------|------|------|
| GameRun.lua | 556 | 单局运行时数据（HP、金币、技艺、乐器、地图进度） |
| SeedManager.lua | 186 | 多流种子伪随机管理器（地图/敌人/战斗/奖励/事件独立流） |
| EventBus.lua | 43 | 简易事件总线，模块间解耦通信 |
| Version.lua | 81 | 版本管理，版本编码与在线检测 |

### 持久化系统
| 文件 | 行数 | 说明 |
|------|------|------|
| SaveManager.lua | 304 | 双写存档（clientScore云端 + 本地文件备份） |
| SaveMigration.lua | 42 | 存档版本迁移运行器，通用链式迁移 |
| Settings.lua | 445 | 全局设置（跨局保持）：UI缩放、键位、教学进度 |
| CodexUnlock.lua | 144 | 图鉴解锁持久化（clientScore云端） |
| CareerManager.lua | 200 | 比赛生涯统计（总场次、胜败、最远层数） |

### UI框架与渲染
| 文件 | 行数 | 说明 |
|------|------|------|
| DrawingMachine.lua | 1535 | 8+1层NanoVG程序化渲染管线，纯代码绘制UI素材 |
| UIMaterialConfig.lua | 642 | 全局UI材质配置中心，集中管理DMPanel材质参数 |
| GameTheme.lua | 547 | 全局主题色字典，所有UI颜色统一来源 |
| ScreenManager.lua | 214 | 屏幕切换状态机，黑幕淡出/淡入过渡 |

### 音频系统
| 文件 | 行数 | 说明 |
|------|------|------|
| AudioManager.lua | 561 | BGM视觉时钟（PLL锁相环）、SFX播放管理 |

### 开发者工具
| 文件 | 行数 | 说明 |
|------|------|------|
| GM.lua | 42 | GM账号系统，绑定TapTap ID |
| DataOverride.lua | 932 | 非侵入式数据覆盖引擎（运行时修改+可回滚） |
| UserSchemeManager.lua | 285 | 用户自定义画图机方案管理器 |

## 关键依赖链

```
SaveManager → GameRun → SeedManager (核心状态链)
ScreenManager → AudioManager (屏幕+音效)
UIMaterialConfig → DrawingMachine (UI渲染链)
所有持久化模块 → SaveMigration (版本迁移)
GameTheme → (无依赖，被所有UI引用)
```

## 主要入口

- `GameRun.Init()` — 新一局初始化
- `ScreenManager.Switch(name, params)` — 屏幕切换
- `SeedManager.Random(stream, min, max)` — 确定性随机
- `DrawingMachine.RenderAuto(nvg, x, y, w, h, params)` — 程序化渲染
