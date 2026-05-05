---
name: "lua-nil-hole-guard"
description: >
  Lua 数组 nil 空洞防护。构建 Lua 数组（table 表构造器 {}）时，
  如果某些元素来自条件表达式或可能返回 nil 的函数，nil 会在数组中
  制造"空洞"，导致 ipairs/#/table 操作提前终止或结果错误。
  MUST trigger when: (1) 构建 UI children 数组且包含条件元素（可能为 nil），
  (2) 构建任何 Lua 数组且某些元素来自条件表达式/函数返回值，
  (3) 代码审查时发现表构造器中有 x and Y or nil 模式。
  不触发: 纯字典表（key=value）构造、无条件元素的固定数组。
---

# Lua 数组 nil 空洞防护

## 原理

Lua 数组中出现 `nil` 会产生"空洞"：
- `#t` 可能返回空洞前的长度，后续元素被截断
- `ipairs(t)` 遇到 `nil` 立即停止遍历
- `table.insert` / `table.remove` 行为不可预测

## 危险模式

```lua
-- 模式1: 条件三元 → nil 空洞
local children = {
    headerWidget,                          -- [1] OK
    showScore and scoreWidget or nil,      -- [2] 条件为false时=nil → 空洞！
    footerWidget,                          -- [3] 被截断，ipairs 到不了
}

-- 模式2: 可能返回 nil 的函数
local items = {
    createButton("start"),                 -- [1] OK
    maybeCreateBonus(),                    -- [2] 可能返回nil → 空洞！
    createButton("quit"),                  -- [3] 被截断
}
```

## 正确方案

**方案A — `table.insert` 逐个追加（推荐）：**

```lua
local children = {}
table.insert(children, headerWidget)
if showScore then
    table.insert(children, scoreWidget)
end
table.insert(children, footerWidget)

-- 函数返回值同理
local bonus = maybeCreateBonus()
if bonus then table.insert(children, bonus) end
```

**方案B — `compact()` 过滤（适合一行表达式场景）：**

```lua
local function compact(t)
    local out = {}
    for i = 1, #t do
        if t[i] ~= nil then out[#out + 1] = t[i] end
    end
    return out
end

local children = compact({
    headerWidget,
    showScore and scoreWidget or nil,
    footerWidget,
})
```

## 检查清单

编写数组时自查：
- [ ] 数组中有 `X and Y or nil` 模式？ → 改用 table.insert
- [ ] 数组中有函数调用可能返回 nil？ → 先接收返回值，判空后 insert
- [ ] 数组会传给 ipairs / # / UI children？ → 确保无 nil 空洞
