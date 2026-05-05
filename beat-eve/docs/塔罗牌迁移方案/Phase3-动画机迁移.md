# Phase 3: 动画机迁移

## 概述

节拍前夜的「动画机」包含两部分：
1. **方法论文档**（5 篇动画技巧文档） — 100% 通用的动画理论和工具
2. **通用动画组件**（6 个 UI 动画控件） — 屏幕管理、转场、特效

战斗/节奏专属的动画组件（BattleTextFX、ParticleWidget、RhythmTrackV3）不迁移。

---

## 3.1 动画技巧文档

**来源**: `docs/动画技巧/`
**目标**: 塔罗牌 `docs/动画技巧/`

| 文件 | 行数(约) | 类型 | 处理 |
|------|----------|------|------|
| `01-核心动画秘诀.md` | ~200 | A类 | 原样复制。包含：Squash&Stretch、弹簧物理、渐入渐出、延迟叠加等通用理论 |
| `02-Remotion动画理念转译.md` | ~150 | A类 | 原样复制。Web 动画理念到游戏引擎的转译方法 |
| `03-节拍前夜动画方案.md` | ~300 | B类 | 复制并重命名为 `03-动画方案参考(节拍前夜).md`。其中的「5 阶段动画流程」（准备→飞行→落地→确认→安定）可作为塔罗牌翻牌动画的参考 |
| `04-缓动函数速查表.md` | ~100 | A类 | 原样复制。easeOutQuad / easeInOutCubic / spring / bounce 等函数公式和适用场景 |
| `05-Skills学习心得与进阶技巧.md` | ~200 | A类 | 原样复制。动画设计进阶理论 |

---

## 3.2 通用动画组件

### A 类：原样复制

#### core/ScreenManager.lua（~203 行）

**来源**: `scripts/core/ScreenManager.lua`
**内容**: 屏幕生命周期管理状态机
- `ScreenManager:push(screen)` / `pop()` / `replace(screen)`
- 屏幕生命周期：`onCreate` → `onEnter` → `onUpdate` → `onExit` → `onDestroy`
- 自动调用 ScreenTransition 处理转场
**游戏依赖**: 无（通用状态机）

#### widgets/FloatingTextWidget.lua（~109 行）

**来源**: `scripts/widgets/FloatingTextWidget.lua`
**内容**: 动画漂浮文字（上飘+渐隐）
**用途**: 伤害数字、获得提示、状态变化提示
**塔罗牌用途**: 翻牌得分提示、抽到稀有牌提示

#### ui/ButtonGlow.lua（~57 行）

**来源**: `scripts/ui/ButtonGlow.lua`
**内容**: 按钮脉冲入场动画
**用途**: 引导玩家注意某个按钮

#### ui/ModalGlow.lua（~79 行）

**来源**: `scripts/ui/ModalGlow.lua`
**内容**: 弹窗聚光灯入场效果
**用途**: 模态框弹出时的视觉强调

#### ui/LootBeam.lua（~120 行）

**来源**: `scripts/ui/LootBeam.lua`
**内容**: 粒子光柱特效
**用途**: 稀有物品获得时的光柱效果
**塔罗牌用途**: 抽到大阿尔卡纳牌时的光柱

### B 类：需适配

#### core/ScreenTransition.lua（~570 行）

**来源**: `scripts/core/ScreenTransition.lua`
**内容**: 屏幕转场动画系统
- 幕布式转场（上下合拢 → 停留 → 展开）
- 转场过程中播放装饰图标动画

**需要修改的地方**:

| 修改点 | 位置 | 操作 |
|--------|------|------|
| `INSTRUMENT_ICONS` 数组 | 约第 42-62 行 | 替换为塔罗牌主题图标路径（如塔罗符号、星座图标），或清空为 `{}` 使用纯色幕布 |
| `SKILL_ICONS` 数组 | 约第 63-95 行 | 同上替换或清空 |

其余转场逻辑、缓动曲线、回调机制全部保留。

---

## 3.3 不迁移的动画组件

| 组件 | 行数 | 原因 |
|------|------|------|
| `BattleTextFX.lua` | 718 | 战斗专属（攻击/防御/蓄力文字动画） |
| `ParticleWidget.lua` | 576 | 战斗专属粒子系统 |
| `RhythmTrackV3.lua` | 927 | 节奏专属（双波碰撞轨道） |
| `BattleEffects.lua` | 370 | 战斗专属（屏幕震动、闪光） |

如果塔罗牌未来需要类似效果（如翻牌粒子），可参考这些文件的实现方式重新编写。

---

## 验证方式

迁移完成后：

```lua
-- 验证 ScreenManager + ScreenTransition
local ScreenManager = require("core.ScreenManager")

-- 创建两个测试屏幕
local Screen1 = { name = "test1" }
function Screen1:onCreate() print("Screen1 created") end
function Screen1:onEnter() print("Screen1 entered") end

local Screen2 = { name = "test2" }
function Screen2:onCreate() print("Screen2 created") end
function Screen2:onEnter() print("Screen2 entered") end

-- 切换测试
ScreenManager:push(Screen1)
ScreenManager:replace(Screen2)  -- 应有转场动画
```

- [ ] ScreenManager 能正常管理屏幕生命周期
- [ ] ScreenTransition 转场动画播放（幕布合拢→展开）
- [ ] FloatingTextWidget 能显示上飘文字
- [ ] ButtonGlow / ModalGlow 入场效果正常
