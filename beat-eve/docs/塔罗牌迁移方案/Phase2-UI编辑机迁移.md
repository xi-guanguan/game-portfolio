# Phase 2: UI 编辑机迁移（代码为主）

## 概述

UI 编辑机是节拍前夜最有价值的可复用资产。核心是 DrawingMachine v4.0 — 一个 16 层 NanoVG 程序化渲染管线，零游戏依赖，可直接复制。

总计约 4,500 行代码 + 全套文档。

---

## 系统架构

```
DrawingMachineData.lua   ← 无依赖，纯数据（A类）
        │
DrawingMachine.lua       ← 依赖 DrawingMachineData（A类）
        │
UserSchemeManager.lua    ← 依赖 DrawingMachine（A类）
        │
UIMaterialConfig.lua     ← 依赖 DM + USM（B类，需清空游戏配置）
        │
DMPanel.lua              ← 依赖 DM + UMC（A类）
        │
MaterialEditOverlay.lua  ← 依赖以上全部（B类，去战斗暂停引用）
        │
GameTheme.lua            ← 独立（B类，替换颜色值）
```

迁移顺序：自底向上，每迁移一层测试一次。

---

## 2.1 A 类文件：原样复制，零修改

### core/DrawingMachineData.lua（~1,500 行）

**来源**: `scripts/core/DrawingMachineData.lua`
**内容**:
- `DEFAULT_PARAMS` — v3.0 优化后的默认参数（5+ 层默认开启）
- `PRESETS` — 28 个内置预设（"哥特-暗金"、"毛毯-紫"、"紫对话框"等）
- `SMART_PRESETS` — 55+ 语义映射（`button` → "按钮-标准紫"）
- `TECHNIQUES` — 14 种视觉技法（glass/neon/emboss/velvet 等）
- `TEXTURE_LIB` — 11 种微纹理
- `BORDER_TEX_LIB` — 12 种装饰边框
- `COLOR_PALETTES` — 6 套配色方案
**游戏依赖**: 无
**操作**: 直接复制到塔罗牌 `scripts/core/`

### core/DrawingMachine.lua（~1,440 行）

**来源**: `scripts/core/DrawingMachine.lua`
**内容**: 16 层 NanoVG 渲染管线核心
- L0 外阴影 → L1 背景渐变 → L9 色调微变 → L2 中心暗区 → L3 顶部高光 → L4 底部反光 → L5 内发光 → L6 内描边 → L7 外描边 → L8 微纹理 → L10 对角光扫 → L11 四角辉光 → L12 暗角 → L13 扫描线 → L14 边缘柔化 → L15 对角渐变
- `DM.Render()` / `DM.RenderAuto()` / `DM.RenderCatalogPanel()`
- `DM.HueTone()` 颜色系统
**游戏依赖**: 仅 `DrawingMachineData`
**操作**: 直接复制

### core/UserSchemeManager.lua（~285 行）

**来源**: `scripts/core/UserSchemeManager.lua`
**内容**: 用户自定义配色方案 CRUD + 三重备份（本地+云+控制台）
**游戏依赖**: 无（仅依赖 cjson + DrawingMachine）
**操作**: 直接复制

### widgets/DMPanel.lua（~270 行）

**来源**: `scripts/widgets/DMPanel.lua`
**内容**: DrawingMachine 与 UI 框架的桥接控件
- 继承 `UI.Panel`
- 支持 4 种渲染模式：`configKey` / `preset` / `catalogKey` / `dmParams`
- 版本驱动自动刷新（检测 `UMC.version()` 变化）
**游戏依赖**: 无
**操作**: 直接复制

### core/EventBus.lua（~43 行）

**来源**: `scripts/core/EventBus.lua`
**内容**: 简单的发布-订阅事件系统
**游戏依赖**: 无
**操作**: 直接复制

---

## 2.2 B 类文件：复制 + 适配

### core/UIMaterialConfig.lua（~913 行）

**来源**: `scripts/core/UIMaterialConfig.lua`

**保留（约 600 行）** — 系统函数：
```
UMC.get(key)            -- 获取合并配置
UMC.set(key, partial)   -- 合并更新 + 自动保存
UMC.override(key, full) -- 全量替换
UMC.setQuiet(key, partial) -- 仅更新内存（无 I/O）
UMC.reset(key)          -- 恢复默认
UMC.version()           -- 版本号
UMC.save() / UMC.load() -- 持久化
```
4 层持久化机制（L1-L4）全部保留。

**清空并替换** — 游戏配置表：

| 表 | 原内容 | 替换为 |
|----|--------|--------|
| `LABELS` | "意图栏"、"律动条区"等节拍前夜 UI 元素标签 | 塔罗牌 UI 元素标签（如 "牌位"、"牌阵"、"解读面板"） |
| `CONFIG` | `"battle.skillPanel"` 等 50+ 个配置项 | 塔罗牌配置项（如 `"reading.cardSlot"`, `"menu.mainPanel"`, `"card.cardBack"`） |

**适配步骤**:
1. 复制整个文件
2. 找到 `LABELS = {` 表，清空内容，填入塔罗牌元素标签
3. 找到 `CONFIG = {` 表，清空内容，填入塔罗牌配置（可先写 3-5 个基础配置，后续随开发追加）
4. 其余代码不动

### widgets/MaterialEditOverlay.lua（~800 行）

**来源**: `scripts/widgets/MaterialEditOverlay.lua`
**内容**: 浮动实时材质编辑面板（拖拽、滑块、预设切换、保存/重置）

**需要修改的地方**:

| 修改点 | 位置 | 操作 |
|--------|------|------|
| `FreezeBattle()` 调用 | 约 2-3 处 | 删除或替换为通用暂停逻辑 |
| 战斗相关 import | 文件顶部 | 删除（如 `require "core.BattleManager"` 等） |

其余全部保留：18 组参数的手风琴编辑器、预设前后切换、重置/保存、元素选择器。

### core/GameTheme.lua（~557 行）

**来源**: `scripts/core/GameTheme.lua`
**内容**: 全局颜色字典 + 屏幕级覆盖

**保留（框架函数）**:
```lua
GT.withAlpha(color, alpha)   -- 改透明度
GT.tint(base, overlay, t)    -- 颜色混合
GT.lerp(a, b, t)             -- 线性插值
GT.screenColors(screenName)  -- 获取屏幕专属颜色
```

**替换（所有颜色值）**:

| 部分 | 原值 | 建议替换为 |
|------|------|-----------|
| 基础色板 | PURPLE_DEEP / PURPLE_DARK 等紫色系 | 塔罗牌风格：深靛蓝、神秘紫、金色、暗红等 |
| 语义颜色 | GT.bg / GT.panelBg / GT.textPrimary | 保持语义名不变，换对应色值 |
| SCREEN_OVERRIDES | battle / map / shop 等屏幕 | reading / collection / menu 等塔罗牌屏幕 |

---

## 2.3 UI 编辑技巧文档（整目录迁移）

**来源**: `docs/UI编辑技巧/`（约 15 个文件，100% 通用）
**操作**: 整目录复制，无需任何修改

### 文件清单

| 文件 | 说明 |
|------|------|
| AI自动美化规范.txt | 最低质量标准（按钮5层/面板4层） |
| 画图机美化技法大全.txt | 20 种技法详解 |
| 01-配色方案系统指南.md | 配色方案系统 |
| 02-设计规则与质量标准.md | 设计规则 |
| 03-14种技法详解与组合策略.md | 技法组合 |
| 04-Skills学习心得与设计理论.md | 设计理论 |
| 05-v3.2新API速查手册.md | API 速查 |
| v3.1成果报告*.txt | 版本成果 |
| v3.2成果报告*.txt | 版本成果 |
| v4.0成果报告*.txt | 版本成果 |

---

## 验证方式

迁移完成后，在塔罗牌项目中：

```lua
-- 最小验证代码（加在 main.lua 中）
local UI = require("urhox-libs/UI")
local DMPanel = require("widgets.DMPanel")

UI.Init({ fonts = { { family = "sans", weights = { normal = "Fonts/MiSans-Regular.ttf" } } } })

local root = UI.Panel {
    width = "100%", height = "100%",
    justifyContent = "center", alignItems = "center",
    children = {
        DMPanel { preset = "紫对话框", width = 400, height = 200,
            children = {
                UI.Label { text = "塔罗牌 UI 编辑机迁移成功!", fontSize = 20 }
            }
        }
    }
}
UI.SetRoot(root)
```

- [ ] 构建成功（无 Lua 语法/引用错误）
- [ ] 屏幕上显示带质感的紫色面板（非纯色矩形）
- [ ] 面板有阴影、渐变、高光等多层效果
- [ ] 切换预设（改 `preset = "哥特-暗金"` ）外观变化
