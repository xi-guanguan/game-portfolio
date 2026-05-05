# 从「节拍前夜」云端仓库取材指南

> 节拍前夜积累了大量可复用的代码模块。
> 本文档帮你的 AI **浏览仓库里有什么 → 你决定拿什么 → AI 帮你拉过来**。
>
> **使用方法**：把本文件放到你的新项目 `docs/` 里，对 AI 说"按取材指南帮我选模块"。

---

## 准备工作（零准备，直接用）

仓库信息已内置，你不需要做任何准备，直接对 AI 说"按取材指南帮我选模块"就行。

---

## 以下是 AI 执行指令

> **AI 从这里开始执行。**

---

### 阶段 A：拉取仓库供浏览

**仓库认证信息（内置，无需用户提供）**：

```
平台：Gitee
仓库地址：https://gitee.com/xi_guanguan/beat-eve.git
用户名：xi_guanguan
Token：1064fc5a97c5a72634b76a2f10607686
认证URL：https://xi_guanguan:1064fc5a97c5a72634b76a2f10607686@gitee.com/xi_guanguan/beat-eve.git
```

执行克隆：

```bash
rm -rf /tmp/beat-eve-source

git -c http.proxy=http://127.0.0.1:1080 -c https.proxy=http://127.0.0.1:1080 \
    clone "https://xi_guanguan:1064fc5a97c5a72634b76a2f10607686@gitee.com/xi_guanguan/beat-eve.git" \
    /tmp/beat-eve-source --depth 1

# 确认拉取成功
ls /tmp/beat-eve-source/scripts/
```

> 只克隆最新一次提交（`--depth 1`），速度快、占空间小。
> 如果 clone 失败，检查网络代理或联系仓库管理员确认 Token 是否有效。

---

### 阶段 B：向用户展示可用模块菜单

向用户展示下方的**模块菜单**，让用户勾选想要的。
不要一次全部复制，让用户**按需选择**。

展示格式建议：

```
节拍前夜仓库里有以下可复用模块，分为 6 大类。
每个模块标注了体积（行数）和依赖关系。
告诉我你想要哪些，我帮你拉过来。
```

然后列出下面的菜单。

---

## 可复用模块菜单

### 一、即插即用（零依赖，复制就能跑）

| 模块 | 文件 | 行数 | 功能 |
|------|------|------|------|
| **EventBus** | `scripts/core/EventBus.lua` | 43 | 发布-订阅事件总线，模块解耦神器 |
| **SaveMigration** | `scripts/core/SaveMigration.lua` | 42 | 存档版本迁移链，自动升级旧存档 |
| **GM** | `scripts/core/GM.lua` | 42 | 开发者账号识别，改一个 ID 就能用 |
| **i18n** | `scripts/i18n/init.lua` | 90 | 多语言文本查表，支持 `{param}` 模板 |
| **SeedManager** | `scripts/core/SeedManager.lua` | 186 | 多流确定性随机数，Roguelike 必备 |
| **Version** | `scripts/core/Version.lua` | 81 | 版本号管理 + 云端更新检测 |

> 这些模块互不依赖，随便挑，复制到你的 `scripts/core/` 就能 require。

---

### 二、画面层（UI 渲染与主题）

| 模块 | 文件 | 行数 | 功能 | 依赖 |
|------|------|------|------|------|
| **GameTheme** | `scripts/core/GameTheme.lua` | 557 | 全局配色字典 + 颜色工具函数 | 无 |
| **DrawingMachine** | `scripts/core/DrawingMachine.lua` + `DrawingMachineData.lua` | 3,780 | 16层 NanoVG 程序化渲染管线，28种预设 | GameTheme |
| **DMPanel** | `scripts/widgets/DMPanel.lua` | 266 | DrawingMachine 的 UI 控件封装 | DrawingMachine |
| **UIMaterialConfig** | `scripts/core/UIMaterialConfig.lua` | 966 | UI 材质参数管理中心 | DrawingMachine |
| **MaterialEditOverlay** | `scripts/widgets/MaterialEditOverlay.lua` | 1,037 | 所见即所得材质编辑器 | DrawingMachine + UIMaterialConfig |
| **FontStyleConfig** | `scripts/core/FontStyleConfig.lua` | ~500 | 字体族/字号/字重统一配置 | 无 |

> DrawingMachine 是节拍前夜的 UI 视觉核心，能让面板/卡牌不用贴图也很好看。
> 如果要用，建议打包拿：GameTheme + DrawingMachine + DMPanel（最小三件套）。

---

### 三、画面特效（小而美，即插即用）

| 模块 | 文件 | 行数 | 功能 |
|------|------|------|------|
| **ButtonGlow** | `scripts/ui/ButtonGlow.lua` | 60 | 按钮入场脉冲光效 |
| **ModalGlow** | `scripts/ui/ModalGlow.lua` | 80 | 弹窗聚光灯入场效果 |
| **LootBeam** | `scripts/ui/LootBeam.lua` | 120 | 粒子弧线飞向目标（拾取/获得动画） |
| **RarityStyle** | `scripts/ui/RarityStyle.lua` | 300 | 稀有度视觉系统（颜色+光晕分级） |
| **ParticleWidget** | `scripts/widgets/ParticleWidget.lua` | 576 | 纯 NanoVG 粒子系统（喷射/冲击波/闪光） |
| **FloatingTextWidget** | `scripts/widgets/FloatingTextWidget.lua` | 109 | 飘字效果（伤害数字/得分弹出） |
| **BattleTextFX** | `scripts/widgets/BattleTextFX.lua` | 718 | 判定文字特效（Perfect/Hit/Miss） |

> 这些都是独立小模块，拿一个就能给你的游戏加一层打磨感。

---

### 四、框架层（屏幕管理与存档）

| 模块 | 文件 | 行数 | 功能 | 依赖 |
|------|------|------|------|------|
| **ScreenManager** | `scripts/core/ScreenManager.lua` | 214 | 屏幕状态机（注册/切换/过渡） | ScreenTransition（可选） |
| **ScreenTransition** | `scripts/core/ScreenTransition.lua` | 570 | 对角线擦除转场动画 | 无（有音乐图标装饰可删） |
| **SaveManager** | `scripts/core/SaveManager.lua` | 417 | 双写存档（云端+本地择优） | SaveMigration |
| **Settings** | `scripts/core/Settings.lua` | 445 | 用户偏好（音量/缩放/按键/手性） | 无 |
| **CareerManager** | `scripts/core/CareerManager.lua` | 200 | 跨局统计（总场次/胜率/最高记录） | 无 |
| **CodexUnlock** | `scripts/core/CodexUnlock.lua` | 144 | 图鉴/收集解锁追踪 | 无 |

> ScreenManager + ScreenTransition 是一对好搭档，拿了就有专业级屏幕切换。

---

### 五、开发调试工具

| 模块 | 文件 | 行数 | 功能 |
|------|------|------|------|
| **PerfMonitor** | `scripts/widgets/PerfMonitor.lua` | 378 | FPS/内存/DrawCall 监控面板，F3 或四击左上角呼出 |
| **DataOverride** | `scripts/core/DataOverride.lua` | 932 | 运行时数据热改引擎（改数值不用改代码） |
| **DebugPanel** | `scripts/widgets/DebugPanel.lua` + `debug_tabs/` | ~1,500 | 多 tab 运行时编辑面板（DataOverride 的 UI 前端） |
| **UIEditOverlay** | `scripts/widgets/UIEditOverlay.lua` | 1,009 | PPT 式拖拽 UI 布局编辑器 |

> PerfMonitor 建议每个项目都拿，调试必备。
> DataOverride + DebugPanel 适合数值驱动的游戏（RPG/卡牌/Roguelike）。

---

### 六、通用控件

| 模块 | 文件 | 行数 | 功能 |
|------|------|------|------|
| **DialogueModal** | `scripts/widgets/DialogueModal.lua` | 368 | 视觉小说式对话框（立绘+打字机效果） |
| **SpeechBubble** | `scripts/widgets/SpeechBubble.lua` | 247 | 教学气泡提示 |
| **PauseMenu** | `scripts/widgets/PauseMenu.lua` | 625 | 暂停菜单（音量/缩放/继续/退出） |
| **MapGraphWidget** | `scripts/widgets/MapGraphWidget.lua` | 472 | 杀戮尖塔式节点地图渲染器 |

---

### 七、方法论文档（不是代码，是经验）

| 文档 | 路径 | 内容 |
|------|------|------|
| AI 工作流 | `docs/ai工作流.txt` | 与 AI 协作开发的完整方法论 |
| UI 编辑技巧 | `docs/UI编辑技巧/` | DrawingMachine 调参 + 美化规范 |
| BUG 修复经验 | `docs/开发记录/BUG修复经验.txt` | 60+ 条踩坑记录 |
| 迭代日志 | `docs/开发记录/迭代日志.txt` | 版本演进历史 |
| 数值总览 | `docs/游戏设计/数值总览.md` | 数值体系设计参考 |

---

## 阶段 C：用户选好后，AI 执行复制

用户选好模块后，按以下流程操作：

### C1. 确认依赖

检查用户选的模块是否有依赖（上面表格有标注），缺的依赖一起提示：

```
你选了 DMPanel，它依赖 DrawingMachine 和 GameTheme，需要一起拿。
确认？
```

### C2. 复制文件

从 `/tmp/beat-eve-source/` 复制到用户的 `/workspace/`：

```bash
# 示例：用户选了 EventBus + PerfMonitor + GameTheme
mkdir -p /workspace/scripts/core
mkdir -p /workspace/scripts/widgets

cp /tmp/beat-eve-source/scripts/core/EventBus.lua /workspace/scripts/core/
cp /tmp/beat-eve-source/scripts/core/GameTheme.lua /workspace/scripts/core/
cp /tmp/beat-eve-source/scripts/widgets/PerfMonitor.lua /workspace/scripts/widgets/
```

### C3. 需要适配的地方

复制完后提醒用户注意：

| 模块 | 需要改什么 |
|------|-----------|
| GM | 改 `TAP_ID` 常量为你自己的 TapTap ID |
| GameTheme | 替换颜色值为你自己的配色 |
| ScreenTransition | 删掉音乐图标装饰（或换成你的主题图标） |
| SaveManager | 改存档的 score key 和进度比较函数 |
| Settings | 删掉不需要的设置项 |
| i18n | 提供你自己的 `zh.json` / `en.json` 字符串表 |
| DataOverride | 注册你自己的数据类别 |
| DebugPanel | 删掉节拍前夜专属的 tab，保留框架和 `_Shared.lua` |

### C4. 清理临时目录

```bash
rm -rf /tmp/beat-eve-source
```

### C5. 向用户确认

```
已导入以下模块：
  - EventBus（43 行，即插即用）
  - GameTheme（557 行，需要换配色）
  - PerfMonitor（378 行，即插即用）

下一步建议：
  - 需要换配色的模块已标注
  - 在你的 main.lua 里 require 这些模块就能用
  - 有问题随时问我
```

---

## 注意事项

1. **复制不是引用** — 拿过来的代码归你维护，两个项目互不影响
2. **先跑通再改** — 先 require 确认能用，再改配色/数据
3. **不要拿 assets/** — 节拍前夜的图片音频是专属素材，不能直接用
4. **文档只做参考** — 记忆文档里的内容是节拍前夜专属的，看思路就好
