# UrhoX 单机游戏 clientCloud 云存档系统实现指南

> 本文档从项目内部 Skill 导出，作为云存档系统的完整参考指南。
> 适用于任何基于 UrhoX 引擎的单机游戏项目。

---

## 目录

1. [架构概览](#1-架构概览)
2. [clientCloud API 速查](#2-clientcloud-api-速查)
3. [数据类型选择](#3-数据类型选择)
4. [核心实现模式](#4-核心实现模式)
   - 4.1 加载（LoadCloudData）
   - 4.2 保存（SaveCloudData）
   - 4.3 加载保护（防覆盖）
   - 4.4 失败重试
   - 4.5 脏标记 + 自动保存 + 防并发
   - 4.6 旧存档数据迁移
   - 4.7 多模块分散保存
   - 4.8 安全 JSON 解析
5. [关键注意事项](#5-关键注意事项)
6. [完整实现检查清单](#6-完整实现检查清单)
7. [生产级实现参考](#7-生产级实现参考)
8. [常见问题](#8-常见问题)

---

## 1. 架构概览

```
启动 → BatchGet 批量加载全部 key
       ↓
     GameState（运行时内存状态）
       ↓
     多时机触发 BatchSet 批量保存
       ↓
     云端 clientCloud 持久化
```

核心原则：
- **单次批量读取**：启动时一次 `BatchGet` 加载所有字段，避免多次网络往返
- **分散时机保存**：结算、购买、领取等关键节点各自触发保存
- **加载保护**：未成功加载前，拒绝一切保存操作，防止空数据覆盖云端

```
┌─────────────────────────────────────────────┐
│              Game Logic                      │
│    (多个模块：角色、背包、关卡、设置...)       │
├─────────────────────────────────────────────┤
│           CloudManager 模块                  │
│  ┌──────────┐ ┌──────────┐ ┌─────────────┐ │
│  │ 加载保护  │ │ 脏标记    │ │ 失败重试    │ │
│  │ 防覆盖    │ │ 自动保存  │ │ 延迟队列    │ │
│  └──────────┘ └──────────┘ └─────────────┘ │
├─────────────────────────────────────────────┤
│   clientCloud API (BatchGet / BatchSet)      │
├─────────────────────────────────────────────┤
│   Cloud Server（自动持久化 + 跨设备同步）    │
└─────────────────────────────────────────────┘
```

---

## 2. clientCloud API 速查

```lua
-- === 单值操作 ===
clientCloud:Set(key, value, callback)           -- 存储字符串/table（JSON）
clientCloud:SetInt(key, value, callback)        -- 存储整数（支持排行榜）
clientCloud:Get(key, callback)                  -- 读取字符串
clientCloud:GetInt(key, callback)               -- 读取整数
clientCloud:Delete(key, callback)               -- 删除

-- === 批量操作（推荐）===
clientCloud:BatchSet(entries, callback)         -- 批量写入
clientCloud:BatchGet(keys, callback)            -- 批量读取

-- === 排行榜 ===
clientCloud:GetLeaderboard(key, order, page, pageSize, callback)
clientCloud:GetLeaderboardAroundPlayer(key, order, count, callback)
```

> **完整 API 文档**: `engine-docs/recipes/client-cloud-score.md`

---

## 3. 数据类型选择

| 存储方法 | 数据类型 | 排行榜支持 | 适用场景 |
|----------|----------|-----------|---------|
| `SetInt` / 整数 value | 整数 | ✅ 可排序 | 金币、等级、分数、计数 |
| `Set` / 字符串 value | 字符串/JSON | ❌ 不可排序 | 背包、配置、复杂结构 |

**选型规则**：需要排行榜排序 → `SetInt`（整数）；复杂结构 → `Set`（JSON）

```lua
-- BatchSet 中混合使用
local entries = {
    { key = "player_score",     value = 12500 },             -- 整数，可排行
    { key = "player_level",     value = 15 },                -- 整数，可排行
    { key = "player_inventory", value = json.encode(inv) },  -- JSON 字符串
    { key = "game_settings",    value = json.encode(cfg) },  -- JSON 字符串
}
clientCloud:BatchSet(entries, callback)
```

---

## 4. 核心实现模式

### 4.1 加载（LoadCloudData）

```lua
function GameState.LoadCloudData(onDone)
    -- 防御：clientCloud 不可用时使用默认值
    local ok, _ = pcall(function() return clientCloud end)
    if not ok or not clientCloud then
        GameState.cloudLoaded = true
        GameState.cloudLoadSuccess = true
        if onDone then onDone() end
        return
    end

    clientCloud:BatchGet()
        :Key("saved_gold")
        :Key("saved_gem")
        :Key("equip_bag")          -- table 类型
        :Key("equip_worn")         -- table 类型
        -- ... 其他 key
        :Fetch({
            ok = function(values, iscores)
                -- int 字段从 iscores 读取，提供默认值
                GameState.savedGold = iscores.saved_gold or 0
                GameState.savedGem = iscores.saved_gem or 0

                -- table 字段从 values 读取，做类型校验
                if values.equip_bag and type(values.equip_bag) == "table" then
                    GameState.equipBag = values.equip_bag
                else
                    GameState.equipBag = {}
                end

                -- 标记加载成功
                GameState.cloudLoaded = true
                GameState.cloudLoadSuccess = true
                if onDone then onDone() end
            end,
            error = function(code, reason)
                print("[Cloud] 加载失败: " .. tostring(reason))
                GameState.cloudLoaded = true
                -- cloudLoadSuccess 保持 false → 触发重试界面
                if onDone then onDone() end
            end
        })
end
```

### 4.2 保存（SaveCloudData）

```lua
function GameState.SaveCloudData(onDone)
    -- 🔴 关键保护：未成功加载时拒绝保存
    if not GameState.cloudLoadSuccess then
        print("[Cloud] 未成功加载，拒绝保存以保护存档数据")
        if onDone then onDone() end
        return
    end

    local batch = clientCloud:BatchSet()
    -- int 字段 → SetInt（可排行榜）
    batch:SetInt("saved_gold", GameState.savedGold)
        :SetInt("saved_gem", GameState.savedGem)
    -- table 字段 → Set
        :Set("equip_bag", GameState.equipBag)
        :Set("equip_worn", GameState.equipped)

    batch:Save("存档", {
        ok = function()
            print("[Cloud] 保存成功")
            if onDone then onDone() end
        end,
        error = function(code, reason)
            print("[Cloud] 保存失败: " .. tostring(reason))
            if onDone then onDone() end
        end
    })
end
```

### 4.3 加载保护（防覆盖）

**问题**: 云端数据加载是异步的。如果加载尚未完成就执行保存，会用本地默认值覆盖云端数据。

```lua
local cloudState = {
    isLoaded = false,   -- 云端数据是否已加载完成
    isLoading = false,  -- 是否正在加载中
}

function CloudManager.Load(callback)
    if cloudState.isLoading then return end  -- 防止重复加载
    cloudState.isLoading = true

    clientCloud:BatchGet(keys, function(success, results)
        cloudState.isLoading = false
        if success then
            cloudState.isLoaded = true
        end
        callback(success)
    end)
end

function CloudManager.Save(gameData, callback)
    -- 🔴 关键：未加载完成前禁止保存
    if not cloudState.isLoaded then
        print("[CloudManager] 警告：云数据未加载，跳过保存")
        return
    end
    -- 执行保存...
end
```

### 4.4 失败重试

```lua
local cloudState = {
    retryCount = 0,
    maxRetries = 3,
    retryDelay = 2.0,           -- 秒
    pendingRetryTime = 0,
    pendingRetryCallback = nil,
}

function CloudManager.Load(callback)
    clientCloud:BatchGet(keys, function(success, results)
        if not success then
            cloudState.retryCount = cloudState.retryCount + 1
            if cloudState.retryCount <= cloudState.maxRetries then
                -- 延迟重试（通过 Update 事件倒计时）
                cloudState.pendingRetryTime = cloudState.retryDelay
                cloudState.pendingRetryCallback = function()
                    CloudManager.Load(callback)
                end
            else
                -- 超过重试次数 → 显示重试 UI
                callback(false, nil)
            end
            return
        end
        cloudState.retryCount = 0
        callback(true, parseResults(results))
    end)
end

-- 在 HandleUpdate 中驱动重试计时器
function CloudManager.UpdateRetry(dt)
    if cloudState.pendingRetryTime > 0 then
        cloudState.pendingRetryTime = cloudState.pendingRetryTime - dt
        if cloudState.pendingRetryTime <= 0 and cloudState.pendingRetryCallback then
            cloudState.pendingRetryCallback()
            cloudState.pendingRetryCallback = nil
        end
    end
end
```

**重试 UI（加载失败且重试耗尽后显示）**：

```lua
function showRetryUI()
    local dialog = UI.Panel {
        width = 300, height = 180,
        backgroundColor = "#2a2a2a",
        borderRadius = 12,
        flexDirection = "column",
        justifyContent = "center",
        alignItems = "center",
        gap = 16,
        children = {
            UI.Label { text = "云存档加载失败", fontSize = 18, color = "#ff6b6b" },
            UI.Label { text = "请检查网络后重试", fontSize = 14, color = "#999" },
            UI.Button {
                text = "重试",
                variant = "primary",
                onClick = function()
                    CloudManager.Load(onCloudLoaded)
                end,
            },
        },
    }
end
```

### 4.5 脏标记 + 自动保存 + 防并发

```lua
local cloudState = {
    isDirty = false,
    isSaving = false,
    lastSaveTime = 0,
    saveInterval = 30,  -- 自动保存间隔（秒）
}

-- 任何游戏数据变更时调用
function CloudManager.MarkDirty()
    cloudState.isDirty = true
end

-- 在 HandleUpdate 中周期性检查
function CloudManager.AutoSaveCheck(dt, gameData)
    if not cloudState.isDirty then return end

    local elapsed = os.clock() - cloudState.lastSaveTime
    if elapsed < cloudState.saveInterval then return end

    CloudManager.Save(gameData)
end

function CloudManager.Save(gameData, callback)
    if cloudState.isSaving then
        -- 正在保存中，标记脏位等待下次
        cloudState.isDirty = true
        return
    end

    cloudState.isSaving = true

    clientCloud:BatchSet(entries, function(success)
        cloudState.isSaving = false

        if success then
            cloudState.isDirty = false
            cloudState.lastSaveTime = os.clock()
        end

        -- 保存期间又有新变更 → 立即再次保存
        if cloudState.isDirty then
            CloudManager.Save(gameData, callback)
        end

        if callback then callback(success) end
    end)
end
```

### 4.6 旧存档数据迁移

**问题**: 游戏版本更新后，存档数据结构可能变化。需要兼容旧版数据。

```lua
local CURRENT_VERSION = 3

function CloudManager.MigrateData(data)
    local version = data.version or 1

    if version < 2 then
        -- v1 -> v2: 背包从数组改为带数量的对象
        if data.inventory then
            local newInv = {}
            for _, item in ipairs(data.inventory) do
                if type(item) == "string" then
                    table.insert(newInv, { id = item, count = 1 })
                else
                    table.insert(newInv, item)
                end
            end
            data.inventory = newInv
        end
    end

    if version < 3 then
        -- v2 -> v3: 新增成就系统字段
        if not data.achievements then
            data.achievements = {}
        end
    end

    data.version = CURRENT_VERSION
    return data
end
```

**装备系统兼容处理示例**（经历了三个版本）：

| 版本 | 存储格式 | 处理方式 |
|------|----------|----------|
| v1 | `number`（仅装备ID） | 自动转为 `{id, quality=1, level=1, affixes=...}` |
| v2 | `{id}` | 自动补全缺失的 quality/level/affixes |
| v3（当前） | `{id, quality, level, affixes}` | 直接使用 |

```lua
-- 兼容处理：穿戴槽位（旧版 number → 新版 table）
for k, v in pairs(worn) do
    if type(v) == "number" then
        worn[k] = {
            id = v, quality = 1, level = 1,
            affixes = GenerateAffixes(1, 1)
        }
    elseif type(v) == "table" and v.id then
        if not v.quality then v.quality = 1 end
        if not v.level then v.level = 1 end
    end
end
```

### 4.7 多模块分散保存

**问题**: 大型游戏有多个独立模块（战斗、背包、商店等），它们在不同时机触发保存。

```lua
-- 方案：各模块保存到 GameState 字段，统一由 SaveCloudData 写入云端

-- 商店模块
function ShopPage.OnPurchase()
    ShopPage.SaveToGameState()   -- 写入 GS.shopPageState
    GS.SaveCloudData()           -- 统一保存
end

-- 邮件模块
function MailPage.ClaimMail(index)
    GS.claimedMailIds[mailId] = true
    GS.SaveCloudData()
end

-- 兑换码模块
function RedeemCode.Redeem(code)
    GS.redeemedCodes[upper] = true
    GS.SaveCloudData()
end
```

**保存时机建议**：

| 时机 | 方式 | 说明 |
|------|------|------|
| 关卡结算 | 立即保存 | 防止进度丢失 |
| 购买道具 | 立即保存 | 防止刷货币 |
| 领取奖励 | 立即保存 | 防止重复领取 |
| 设置变更 | MarkDirty() | 等待自动保存即可 |
| 战斗中击杀 | MarkDirty() | 等待自动保存即可 |
| 广告播放前 | 立即保存 | 应用可能被系统回收 |
| 游戏退出/切后台 | 立即保存 | 确保最终数据写入 |

### 4.8 安全 JSON 解析

```lua
local json = require("cjson")

--- 安全解码 JSON，失败返回默认值
local function safeJsonDecode(str, default)
    if not str or str == "" then return default end
    local ok, result = pcall(json.decode, str)
    return ok and result or default
end

-- 使用示例
function parseResults(results)
    local data = {}
    for _, r in ipairs(results) do
        if r.key == "player_score" then
            data.score = tonumber(r.value) or 0
        elseif r.key == "player_inventory" then
            data.inventory = safeJsonDecode(r.value, {})
        elseif r.key == "game_settings" then
            data.settings = safeJsonDecode(r.value, {})
        end
    end
    return data
end
```

---

## 5. 关键注意事项

### JSON 数字键字符串化

`clientCloud` 内部使用 JSON 序列化，数字键会变成字符串。加载时需手动转换：

```lua
if values.talent_branches and type(values.talent_branches) == "table" then
    local branches = {}
    for k, v in pairs(values.talent_branches) do
        branches[tonumber(k) or k] = v  -- 字符串键转回数字
    end
    GameState.talentBranches = branches
end
```

### 动态 Key（日期相关计数）

日期相关的计数可用动态 key，避免每天手动清零：

```lua
local adTodayKey = "ad_" .. os.date("%Y%m%d")  -- "ad_20260409"
-- BatchGet 时加入动态 key
:Key(adTodayKey)
-- 加载时读取
GameState.dailyAdCount = iscores[adTodayKey] or 0
```

### 迁移完成后立即保存

数据迁移完成后必须立即调用 `SaveCloudData()` 持久化修复结果，否则下次加载还会再次触发迁移。

---

## 6. 完整实现检查清单

在为项目添加云存档时，逐项检查：

- [ ] **批量操作**: 使用 BatchGet/BatchSet，不逐个读写
- [ ] **类型选择**: 需要排行的用 SetInt/整数，复杂结构用 Set/JSON
- [ ] **加载保护**: 云数据未加载完成前禁止保存（防覆盖）
- [ ] **防并发**: isSaving/isLoading 标志位防止重复请求
- [ ] **失败重试**: 加载/保存失败后延迟重试（建议 3 次，间隔 2 秒）
- [ ] **重试 UI**: 重试耗尽后显示用户可操作的重试弹窗
- [ ] **脏标记**: 数据变更只设标记，周期性统一保存（建议 30 秒间隔）
- [ ] **安全解析**: JSON 解码用 pcall 包裹，提供默认值
- [ ] **版本迁移**: 存档带版本号，加载时执行迁移逻辑
- [ ] **时间戳**: 每次保存写入 ISO 8601 时间戳
- [ ] **JSON 数字键**: 加载后 tonumber 转回数字键
- [ ] **动态 key**: 日期相关计数使用日期后缀的 key

---

## 7. 生产级实现参考

### 存档字段规划模板

| 云端 Key | 方法 | 本地字段 | 说明 |
|----------|------|---------|------|
| `saved_gold` | SetInt | savedGold | 金币 |
| `saved_gem` | SetInt | savedGem | 水晶 |
| `high_score` | SetInt | highScore | 最高分（可排行榜） |
| `player_level` | SetInt | playerLevel | 玩家等级 |
| `equip_bag` | Set | equipBag | 装备背包（array） |
| `equip_worn` | Set | equipped | 穿戴槽位（object） |
| `settings` | Set | settings | 游戏设置（object） |
| `claimed_rewards` | Set | claimedRewards | 已领取奖励记录 |
| `ad_YYYYMMDD` | SetInt | dailyAdCount | 每日广告计数（动态key） |
| `last_save_time` | Set | - | 保存时间戳（自动写入） |

### 排行榜集成

需要排行的字段使用整数类型（`SetInt`），之后可通过排行榜 API 查询：

```lua
-- 查询分数排行榜
clientCloud:GetLeaderboard("player_score", "desc", 1, 10, function(success, entries)
    if success then
        for _, entry in ipairs(entries) do
            print(string.format("#%d %s: %d",
                entry.rank, entry.displayName, entry.value))
        end
    end
end)

-- 查询自己的排名
clientCloud:GetLeaderboardAroundPlayer("player_score", "desc", 5, function(success, entries)
    -- entries 中 isCurrentPlayer=true 的就是自己
end)
```

---

## 8. 常见问题

**Q: BatchGet 返回的 results 是什么格式？**
A: 数组形式 `{ {key="xxx", value="yyy"}, ... }`，遍历时用 `ipairs`。

**Q: 保存频率如何控制？**
A: 通过脏标记 + 自动保存间隔（建议 30 秒）。关键时刻（关卡完成、购买道具等）可强制立即保存。

**Q: 单个 key 的 value 大小限制？**
A: 建议单个 JSON value 不超过 64KB。如果数据量大，拆分成多个 key。

**Q: 如何处理云端和本地数据冲突？**
A: 最简单策略是"最后写入胜出"，以 `last_save_time` 时间戳为准。高级场景可对比版本号做合并。

**Q: clientCloud 不可用怎么办？**
A: 用 `pcall` 检测 `clientCloud` 是否存在。不可用时直接使用默认值，标记 `cloudLoadSuccess = true` 让游戏正常运行。

**Q: 多个模块同时触发保存怎么办？**
A: 各模块只写入 GameState 字段，统一由一个 `SaveCloudData()` 函数批量提交。避免多个模块各自调用 BatchSet 导致竞态。

---

*导出自项目内部 cloud-save Skill*
*最后更新: 2026-04-10*
