# screens/ — 游戏场景层

> 10个独立游戏场景，统一通过 ScreenManager 管理切换。
> **总计: 10 文件, ~9741 行**

## 文件索引

| 文件 | 行数 | 注册名 | 说明 |
|------|------|--------|------|
| BattleScreenV2.lua | 2219 | battle_v2 | BGM驱动节奏战斗，JSON节拍图，双向音波律动条 |
| TitleScreen.lua | 1265 | title | 标题/主菜单，动态NanoVG背景，开发者测试面板 |
| EventScreen.lua | 1235 | encounter | 奇遇事件，8个随机事件各2-3选项分支 |
| MapScreen.lua | 1165 | map | 竖向网状地图（18层），NanoVG连线+节点绘制 |
| RewardScreen.lua | 1021 | reward | 战斗奖励：金币 → 技艺3选1 → 精英额外乐器 |
| ShopScreen.lua | 687 | shop | 商店：4技艺+3乐器，花金币购买 |
| TutorialEventScreen.lua | 613 | tutorial_event | 教学事件（EventScreen风格），双立绘对话+选项 |
| RestScreen.lua | 539 | rest | 录音房：休息(HP回复)或练习(随机技艺+基本功) |
| ResourceManager.lua | 510 | — | 开发者资源管理器（缩略图+音频播放，仅GM可见） |
| CodexScreen.lua | 487 | codex | 图鉴：所有技艺+乐器信息，解锁进度追踪 |

## 屏幕跳转流程

```
TitleScreen
  ├─ [新游戏] → TutorialEventScreen → MapScreen
  ├─ [继续] → MapScreen
  └─ [图鉴] → CodexScreen

MapScreen
  ├─ [战斗] → BattleScreenV2 → RewardScreen → MapScreen
  ├─ [精英] → BattleScreenV2 → RewardScreen(+乐器) → MapScreen
  ├─ [Boss] → BattleScreenV2 → RewardScreen → TitleScreen(通关)
  ├─ [休息] → RestScreen → MapScreen
  ├─ [商店] → ShopScreen → MapScreen
  └─ [事件] → EventScreen → MapScreen
```

## 统一接口

所有屏幕遵循 `{ root, Update?, WillHide? }` 工厂模式：
```lua
function Screen.Create(params) return { root = root_, Update = fn, WillHide = fn } end
```

## 关键共用依赖

- `urhox-libs/UI` — UI框架
- `core.ScreenManager` — 屏幕切换
- `core.GameRun` — 运行时状态
- `core.GameTheme` — 统一配色
- `widgets.DMPanel` — 动态材质面板
