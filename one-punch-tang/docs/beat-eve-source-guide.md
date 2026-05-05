# 从「节拍前夜」云端仓库取材指南

> 节拍前夜积累了大量可复用的代码模块。
> 本文档帮 AI **浏览仓库里有什么 → 用户决定拿什么 → AI 帮你拉过来**。

---

## 可复用模块菜单

### 一、即插即用（零依赖，复制就能跑）

| 模块 | 文件 | 行数 | 功能 |
|------|------|------|------|
| **EventBus** | `scripts/core/EventBus.lua` | 43 | 发布-订阅事件总线 |
| **SaveMigration** | `scripts/core/SaveMigration.lua` | 42 | 存档版本迁移链 |
| **GM** | `scripts/core/GM.lua` | 42 | 开发者账号识别 |
| **i18n** | `scripts/i18n/init.lua` | 90 | 多语言文本查表 |
| **SeedManager** | `scripts/core/SeedManager.lua` | 186 | 多流确定性随机数 |
| **Version** | `scripts/core/Version.lua` | 81 | 版本号管理 + 云端更新检测 |

### 二、画面层（UI 渲染与主题）

| 模块 | 文件 | 行数 | 功能 | 依赖 |
|------|------|------|------|------|
| **GameTheme** | `scripts/core/GameTheme.lua` | 557 | 全局配色字典 | 无 |
| **DrawingMachine** | `scripts/core/DrawingMachine.lua` + Data | 3,780 | 16层 NanoVG 渲染管线 | GameTheme |
| **DMPanel** | `scripts/widgets/DMPanel.lua` | 266 | DrawingMachine 控件封装 | DrawingMachine |
| **UIMaterialConfig** | `scripts/core/UIMaterialConfig.lua` | 966 | UI 材质参数管理 | DrawingMachine |
| **MaterialEditOverlay** | `scripts/widgets/MaterialEditOverlay.lua` | 1,037 | 所见即所得材质编辑器 | DM + UIMaterialConfig |
| **FontStyleConfig** | `scripts/core/FontStyleConfig.lua` | ~500 | 字体族/字号/字重配置 | 无 |

### 三、画面特效（小而美）

| 模块 | 文件 | 行数 | 功能 |
|------|------|------|------|
| **ButtonGlow** | `scripts/ui/ButtonGlow.lua` | 60 | 按钮脉冲光效 |
| **ModalGlow** | `scripts/ui/ModalGlow.lua` | 80 | 弹窗聚光灯效果 |
| **LootBeam** | `scripts/ui/LootBeam.lua` | 120 | 粒子弧线飞向目标 |
| **RarityStyle** | `scripts/ui/RarityStyle.lua` | 300 | 稀有度视觉分级 |
| **ParticleWidget** | `scripts/widgets/ParticleWidget.lua` | 576 | NanoVG 粒子系统 |
| **FloatingTextWidget** | `scripts/widgets/FloatingTextWidget.lua` | 109 | 飘字效果 |
| **BattleTextFX** | `scripts/widgets/BattleTextFX.lua` | 718 | 判定文字特效 |

### 四、框架层（屏幕管理与存档）

| 模块 | 文件 | 行数 | 功能 | 依赖 |
|------|------|------|------|------|
| **ScreenManager** | `scripts/core/ScreenManager.lua` | 214 | 屏幕状态机 | ScreenTransition（可选） |
| **ScreenTransition** | `scripts/core/ScreenTransition.lua` | 570 | 对角线擦除转场 | 无 |
| **SaveManager** | `scripts/core/SaveManager.lua` | 417 | 双写存档（云端+本地） | SaveMigration |
| **Settings** | `scripts/core/Settings.lua` | 445 | 用户偏好管理 | 无 |
| **CareerManager** | `scripts/core/CareerManager.lua` | 200 | 跨局统计 | 无 |
| **CodexUnlock** | `scripts/core/CodexUnlock.lua` | 144 | 图鉴/收集解锁追踪 | 无 |

### 五、开发调试工具

| 模块 | 文件 | 行数 | 功能 |
|------|------|------|------|
| **PerfMonitor** | `scripts/widgets/PerfMonitor.lua` | 378 | FPS/内存/DrawCall 监控 |
| **DataOverride** | `scripts/core/DataOverride.lua` | 932 | 运行时数据热改 |
| **DebugPanel** | `scripts/widgets/DebugPanel.lua` + tabs | ~1,500 | 多 tab 运行时编辑面板 |
| **UIEditOverlay** | `scripts/widgets/UIEditOverlay.lua` | 1,009 | 拖拽 UI 布局编辑器 |

### 六、通用控件

| 模块 | 文件 | 行数 | 功能 |
|------|------|------|------|
| **DialogueModal** | `scripts/widgets/DialogueModal.lua` | 368 | 视觉小说式对话框 |
| **SpeechBubble** | `scripts/widgets/SpeechBubble.lua` | 247 | 教学气泡提示 |
| **PauseMenu** | `scripts/widgets/PauseMenu.lua` | 625 | 暂停菜单 |
| **MapGraphWidget** | `scripts/widgets/MapGraphWidget.lua` | 472 | 杀戮尖塔式节点地图 |

### 七、方法论文档

| 文档 | 路径 | 内容 |
|------|------|------|
| AI 工作流 | `docs/ai工作流.txt` | AI 协作开发方法论 |
| UI 编辑技巧 | `docs/UI编辑技巧/` | DrawingMachine 调参规范 |
| BUG 修复经验 | `docs/开发记录/BUG修复经验.txt` | 60+ 条踩坑记录 |
| 数值总览 | `docs/游戏设计/数值总览.md` | 数值体系设计参考 |

---

## 适配提醒

| 模块 | 需要改什么 |
|------|-----------|
| GM | 改 `TAP_ID` 为自己的 ID |
| GameTheme | 替换配色 |
| ScreenTransition | 删掉/换主题图标 |
| SaveManager | 改存档 key 和进度比较函数 |
| Settings | 删掉不需要的设置项 |
| i18n | 提供自己的字符串表 |
| DataOverride | 注册自己的数据类别 |
| DebugPanel | 删掉专属 tab，保留框架 |

---

*基于节拍前夜项目整理*
