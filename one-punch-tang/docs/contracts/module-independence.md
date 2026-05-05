
# 系统契约：模块独立性

> 状态：生效中 | 适用范围：全项目所有代码

## 契约声明

**每个功能模块必须独立，通过 API 暴露能力，禁止将多个功能混写在同一文件中。**

<!-- @seed:contract:7-rules -->
## 7 条规则

### 规则 1：单一职责

每个源文件只承担一个明确的职责。

```
-- 正确
scripts/modules.lua        → 只负责模块数据系统
scripts/draw_feed_panel.lua → 只负责投喂面板渲染

-- 错误
scripts/modules_and_draw.lua → 混合了数据和渲染
```

### 规则 2：模块返回 API 表

每个模块以 `local M = {}` 开头，`return M` 结尾，所有对外能力通过 API 表暴露。

```lua
-- 正确写法
local M = {}

function M.calculate(progress, deaths, zoneStart)
    -- ...
    return newProgress
end

return M
```

```lua
-- 错误写法：裸函数直接暴露到全局
function calculate(progress, deaths, zoneStart)
    -- ...
end
```

### 规则 3：require + API 调用

模块间不共享全局变量，不直接访问另一个模块的内部状态。

```lua
-- 正确：通过 API 调用
local Modules = require("modules")
local result = Modules.calculateFeed(moduleData, robotState)

-- 错误：直接访问内部变量
local m = require("modules")
local rate = m._internalRate  -- 不要访问内部状态
```

### 规则 4：依赖方向必须单向

禁止循环依赖。依赖方向遵循层级关系：

```
main（入口）
  ↓ 调用
core/（核心逻辑模块）
  ↓ 调用
功能模块/（render/, ui/ 等）
  ↓ 调用
utils/（工具函数）
Config（配置常量）
```

**依赖规则**：
- 上层可以调用下层
- 同层模块可以互相调用（但不能循环）
- 下层不能调用上层
- 所有模块都可以访问 Config 和 utils/

### 规则 5：事件驱动解耦

当模块间需要通信但不应直接依赖时，使用事件/回调机制：

```lua
-- 模块 A：发布事件（不需要知道谁在监听）
EventBus.emit("RobotFed", { module = moduleData, result = feedResult })

-- 模块 B：监听事件（不需要知道谁发的）
EventBus.on("RobotFed", function(data)
    -- 更新 HUD ...
end)
```

### 规则 6：类型标注

公开函数必须有 `---@param` / `---@return`：

```lua
local M = {}

--- 计算投喂结果
---@param moduleData table 模块数据
---@param robotState table 机器人状态
---@return table feedResult 投喂结果（含经验和属性变化）
function M.calculateFeed(moduleData, robotState)
    -- ...
end

return M
```

### 规则 7：API 文档归档

每个功能模块完成开发后，**必须生成独立的 API 参考文档**，统一存放到 `docs/api/` 目录。

```
docs/api/
├── modules.md
├── game_state.md
└── ...
```

**文档格式**：

```markdown
# {模块名} — API 参考

> 路径：`scripts/{模块名}.lua`
> 职责：{一句话职责}

## {模块名}.{方法名}({参数列表}) → {返回类型}

{功能描述}

| 参数 | 类型 | 说明 |
|------|------|------|
| {参数名} | {类型} | {说明} |

**返回值**：`{类型}` — {语义说明}
```

**用途**：供 AI 后续会话查阅模块接口，防止遗忘导致调用出错。必须包含所有公开函数签名、参数说明、返回值、使用示例。

<!-- @seed:contract:self-check -->
## 自检清单

- [ ] 每个源文件只有一个职责？
- [ ] `local M = {} ... return M` 结构？
- [ ] 模块间通过 `require + API`，无全局变量？
- [ ] 依赖方向单向，无循环？
- [ ] 跨层通信使用事件/回调？
- [ ] 公开函数有类型标注？
- [ ] API 文档已归档到 `docs/api/`？

## 违反后果

违反此契约的代码**必须在当次会话中修复**，不得遗留到下次。

