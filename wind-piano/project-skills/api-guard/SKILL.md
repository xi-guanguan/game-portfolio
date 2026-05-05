---
name: api-guard
description: >
  UrhoX/SCE 引擎 API 可用性守卫。编写 Lua 游戏代码时自动识别不可用、已废弃、
  行为异常的 API，阻止使用并给出替代方案。
  MUST trigger when: (1) 编写任何新的 Lua 游戏代码,
  (2) 调用引擎 API（Graphics/Input/Audio/Physics/UI/File 等）,
  (3) 使用标准 Lua 库函数, (4) 遇到 API 相关报错（nil value/not found/Stack index）,
  (5) 涉及分辨率、文件读写、音频模式等已知受限领域。
  不触发: 纯文档编辑、纯问答、不涉及代码的讨论。
---

# API Guard — 编码前自动拦截不可用 API

## 核心流程

编写每一行引擎 API 调用前，执行三步检查：

```
1. 黑名单拦截 → 命中？→ 用替代方案
2. 灰名单警惕 → 命中？→ 查文档确认用法
3. 不确定？    → 查 LSP / .emmylua / engine-docs/api/ 验证
```

## 第一层：黑名单（绝对不可用）

以下 API 在 UrhoX 运行时**不存在或被禁用**，调用必崩：

### 标准 Lua 沙箱移除

| 被移除 API | 替代方案 |
|-----------|---------|
| `io` 库（io.open/read/write/close） | `File` 类（见 `recipes/file-storage.md`） |
| `loadfile()` / `dofile()` | `require` |
| `os.execute()` / `os.remove()` / `os.rename()` | 无替代（`os.clock`/`os.time`/`os.date` 可用） |
| `debug` 库 | 无替代 |

### 引擎 API 禁用

| 被禁用 API | 替代方案 |
|-----------|---------|
| `graphics:SetMode(...)` | `graphics:GetWidth()` / `graphics:GetHeight()` / `graphics:GetDPR()` |
| `FileSystem:SystemCommand()` | 无替代（沙箱禁止系统调用） |
| `FileSystem:GetProgramDir()` 等路径 getter | 返回空字符串，不可依赖 |
| `NamedPipe` / `PackageFile` | 无替代 |

### 已废弃系统

| 废弃项 | 替代方案 |
|-------|---------|
| 原生 UI（UIElement/Button/Text/Window） | `urhox-libs/UI`（Yoga+NanoVG，40+控件） |
| `sscores`（旧排行榜） | `clientScore` API |

## 第二层：灰名单（容易用错）

以下 API 存在但**行为与直觉不同**，必须查文档后使用：

| API / 场景 | 陷阱 | 正确用法 |
|-----------|------|---------|
| `eventData["TimeStep"]` | iOS TapTap 容器可能减半 | 用 wall-clock `time:GetElapsedTime()` 交叉验证 |
| `eventData["Key"]:GetInt()` | 不是直接取值，是 tolua++ 绑定 | `eventData:GetInt("Key")` 更高效 |
| `nvgCreateFont()` | 每次调用分配显存，**只能调一次** | 在 `Start()` 中调用一次，句柄复用 |
| NanoVG 绑定在 `Update` 事件 | 不会渲染任何东西 | 必须用 `NanoVGRender` 事件 |
| `nvgText()` 不显示 | 没创建字体 | 先 `nvgCreateFont` 再 `nvgFontFace` |
| 鼠标按钮 `== 0` | 枚举值不一定是 0 | 用 `MOUSEB_LEFT` / `MOUSEB_RIGHT` |
| 键盘按键用数字 | 跨平台不一致 | 用 `KEY_SPACE` / `KEY_ESCAPE` 等枚举 |
| `array[0]` | Lua 数组从 1 开始 | `array[1]` |
| `camera.orthoSize` | 代表全高度，内部用半高 | 手动计算时乘 `0.5` |
| `Technique` 路径猜测 | 猜错直接白屏 | 程序化材质只用 `PBRNoTexture.xml` / `PBRNoTextureAlpha.xml` / `NoTextureUnlit.xml` |
| `table.unpack()` 不在末尾 | 只展开第一个元素 | 确保 unpack 在表构造器最后位置 |
| Box2D 碰撞体放子节点 | 碰撞检测失败 | 碰撞形状必须和 `RigidBody2D` 在同一节点 |
| `node:SetEnabled(false)` | 子节点组件仍渲染 | 用 `node:SetDeepEnabled(false)` |
| WASM 文件存档 | 刷新即丢失 | 用 `clientScore` 云存档持久化 |
| 服务端文件读写 | 完全屏蔽，返回 nil | 文件操作只放客户端 |
| `string.format("%d", x)` | Lua 5.4 严格区分 int/float，Slider 等返回 float 传 `%d` 直接崩 | **永远用 `%.0f` 代替 `%d`**，或先 `math.floor()` (2026-03-08) |

## 第三层：验证流程（不确定时）

当遇到不确定的 API：

```
Step 1: LSP 查询
  → lua_lsp_client textDocument/hover 查看类型签名
  → 返回 nil / unknown → API 不存在

Step 2: .emmylua 类型定义
  → grep .emmylua/ 目录查找类/方法定义
  → 无结果 → 大概率不存在

Step 3: engine-docs/api/ 文档
  → 查对应模块文档确认签名和用法
  → 无记录 → 确定不存在

Step 4: examples/ 实际用法
  → grep examples/ 查找实际使用案例
  → 有用例 → 安全；无用例 → 谨慎
```

## 替代方案思维

当 API 不可用时，按优先级选择替代：

1. **官方替代** — 文档明确给出的替代 API
2. **库封装** — `urhox-libs/` 中是否有封装
3. **组合现有 API** — 用多个可用 API 组合实现
4. **程序化实现** — 手写算法替代（如 CustomGeometry 替代缺失的几何体）
5. **降级方案** — 简化需求，用更简单的方式达到近似效果

## 自更新协议

本 skill 的名单是**缓存**，真正的数据源是引擎文件：

```
权威数据源（引擎随时可能更新）:
  .emmylua/*.d.lua        → API 类型定义（最权威）
  engine-docs/api/*.md    → API 文档
  engine-docs/recipes/    → 用法指南
  urhox-libs/             → 封装库源码
```

### 何时触发自更新

| 场景 | 动作 |
|------|------|
| 黑名单 API 在 LSP/emmylua 中查到了定义 | 可能已恢复可用 → 从黑名单移除，写入灰名单观察 |
| 编码时发现新的不可用 API（报错） | 确认后追加到黑名单 |
| 发现新的行为陷阱（用了但结果不对） | 追加到灰名单 |
| 用户报告"这个 API 现在能用了" | LSP 验证 → 确认后从名单移除 |

### 更新操作

直接编辑本文件 `.claude/skills/api-guard/SKILL.md` 对应表格即可。
更新后在灰名单条目末尾标注发现日期，便于追溯。

### 验证优先级

名单与 LSP/emmylua 冲突时，**以 LSP/emmylua 为准**：

```
LSP 说存在 + 名单说不存在 → 名单过时，移除
LSP 说不存在 + 名单没收录 → 新发现，追加
LSP 说存在 + 名单说有陷阱 → 灰名单保留（存在≠好用）
```

## 编码检查清单

写完代码后，快速过一遍：

- [ ] 没用 `io` 库？（→ `File`）
- [ ] 没调 `graphics:SetMode()`？（→ `GetWidth/GetHeight/GetDPR`）
- [ ] 没用原生 UI？（→ `urhox-libs/UI`）
- [ ] 鼠标/键盘用的枚举不是数字？
- [ ] NanoVG 在 `NanoVGRender` 事件中？
- [ ] `nvgCreateFont` 只调一次？
- [ ] 数组索引从 1 开始？
- [ ] Technique 路径是已知存在的？
- [ ] `eventData` 用的 tolua++ 访问模式？
- [ ] `string.format` 没用 `%d`？（→ 用 `%.0f` 或先 `math.floor`）
