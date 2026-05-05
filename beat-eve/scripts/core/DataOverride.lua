-- ============================================================================
-- DataOverride - 非侵入式数据覆盖引擎
-- GM 专用：运行时修改游戏数据，持久化到 clientScore，支持回滚/导出/导入
-- 不 require 任何数据模块，避免循环依赖
-- ============================================================================

local cjson = cjson ---@diagnostic disable-line: undefined-global

local DataOverride = {}

local STORAGE_KEY = "beat_eve_debug"
local MAX_LOG = 200
local SAVE_DEBOUNCE = 2.0

-- ============================================================================
-- 内部状态
-- ============================================================================

---@class DataOverrideState
local state_ = {
    overrides = {
        skills = {},           -- { [skillId] = { field = value, ... } }
        instruments = {},      -- { [instId] = { field = value, ... } }
        enemies = {},          -- { [enemyId] = { field = value, ... } }
        mapDifficulty = {},    -- { ["1"] = { hpScale = 1.2, ... } }
        mapSkillQuality = {},  -- { ["1"] = { beginner = 70, ... } }
        mapInstrumentQuality = {}, -- { ["1"] = { common = 50, ... } }
        mapBaseWeights = {},   -- { battle = 35, encounter = 30, ... }
        mapEnemyPool = {},     -- { ["1"] = { pool = { "id1", "id2" } } }
        events = {},           -- { [eventId] = { title = "...", ... } }
        audio = {},            -- { master = 0.9, music = 0.5, sfx = 1.0 }
        audioSfx = {},         -- { [sfxName] = { gain = 0.6 } } 每个音效独立音量
        uiLayout = {},         -- { [elementId] = { opacity = 0.5, height = 80, ... } }
        shopPrices = {},       -- { skill_beginner_min = 30, inst_common_min = 64, legendary_pct = 30, ... }
        fontStyle = {},        -- { [roleKey] = { fontFamily = "impact", fontSize = 20 } }
    },
    snapshot = nil,            -- 上一版覆盖数据快照（深拷贝）
    log = {},                  -- { { time, module, key, field, old, new }, ... }
    version = 1,
}

local loaded_ = false
local saveTimer_ = nil
local manualSaveMode_ = false   -- 手动保存模式：Set 不再自动持久化
local dirty_ = false            -- 内存中有未保存的修改

--- 深拷贝表（用于快照）
local function deepCopy(t)
    if type(t) ~= "table" then return t end
    local copy = {}
    for k, v in pairs(t) do
        copy[k] = deepCopy(v)
    end
    return copy
end

-- ============================================================================
-- 初始化 / 持久化
-- ============================================================================

--- 从 baked_overrides.lua 加载项目级覆盖（随项目分享）
local function LoadBakedOverrides()
    local ok, baked = pcall(require, "data.baked_overrides")
    if ok and type(baked) == "table" then
        local count = 0
        for module, items in pairs(baked) do
            if state_.overrides[module] ~= nil and type(items) == "table" then
                state_.overrides[module] = deepCopy(items)
                for _ in pairs(items) do count = count + 1 end
            end
        end
        if count > 0 then
            print("[DataOverride] Loaded " .. count .. " baked overrides from project file")
        end
    end
end

--- 从 clientScore 加载覆盖数据
---@param callback function|nil function(success)
function DataOverride.Init(callback)
    -- 第一步：加载项目级 baked_overrides（基础层）
    LoadBakedOverrides()

    if not clientScore then
        loaded_ = true
        print("[DataOverride] No clientScore, running without persistence")
        if callback then callback(true) end
        return
    end

    clientScore:Get(STORAGE_KEY, {
        ok = function(values)
            local saved = values[STORAGE_KEY]
            if saved and type(saved) == "table" then
                -- 第二步：clientScore 覆盖在 baked 之上
                if saved.overrides and type(saved.overrides) == "table" then
                    for module, items in pairs(saved.overrides) do
                        if state_.overrides[module] ~= nil and type(items) == "table" then
                            -- 逐项合并而非整体替换，保留 baked 中未被 clientScore 覆盖的项
                            for key, val in pairs(items) do
                                if type(val) == "table" then
                                    if not state_.overrides[module][key] then
                                        state_.overrides[module][key] = {}
                                    end
                                    for f, v in pairs(val) do
                                        state_.overrides[module][key][f] = v
                                    end
                                else
                                    state_.overrides[module][key] = val
                                end
                            end
                        end
                    end
                end
                -- 恢复快照
                if saved.snapshot and type(saved.snapshot) == "table" then
                    state_.snapshot = saved.snapshot
                end
                -- 日志不再持久化（仅内存），跳过加载
                if saved.version then
                    state_.version = saved.version
                end
            end
            loaded_ = true
            print("[DataOverride] Loaded, overrides: " .. DataOverride.GetOverrideCount())
            -- 数据已就绪，通知 AudioManager 重新应用覆盖值
            local aOk, AM = pcall(require, "core.AudioManager")
            if aOk and AM and AM.ApplyOverrides then AM.ApplyOverrides() end
            -- 自动备份：加载完成后输出覆盖数据到日志
            DataOverride._BackupFontStyle()
            DataOverride._BackupUILayout()
            if callback then callback(true) end
        end,
        error = function(code, reason)
            print("[DataOverride] Load failed: " .. tostring(reason))
            loaded_ = true
            if callback then callback(false) end
        end,
    })
end

--- 是否已加载
---@return boolean
function DataOverride.IsLoaded()
    return loaded_
end

--- 防抖保存定时器（在 ScreenManager.Update 中调用）
---@param dt number
function DataOverride.Update(dt)
    if saveTimer_ then
        saveTimer_ = saveTimer_ - dt
        if saveTimer_ <= 0 then
            saveTimer_ = nil
            DataOverride._DoSave()
        end
    end
end

--- 安排一次防抖保存
function DataOverride._ScheduleSave()
    dirty_ = true
    if manualSaveMode_ then
        -- 手动模式下不自动触发定时器，修改仅留在内存
        return
    end
    saveTimer_ = SAVE_DEBOUNCE
end

--- 实际执行保存
function DataOverride._DoSave()
    if not clientScore then return end
    -- 保存前：将当前覆盖数据作为快照备份（用于一键回滚）
    -- 仅在已有覆盖数据且尚未制作快照时拍摄，避免连续保存覆盖快照
    if not state_.snapshotTaken then
        state_.snapshot = deepCopy(state_.overrides)
        state_.snapshotTaken = true
    end

    -- 只保存覆盖数据，不保存日志（日志仅内存中，防止 protobuf 溢出）
    -- 清理空表减小数据体积
    local cleaned = {}
    for module, items in pairs(state_.overrides) do
        if type(items) == "table" and next(items) ~= nil then
            cleaned[module] = items
        end
    end

    -- 同时保存快照
    local cleanedSnapshot = nil
    if state_.snapshot then
        cleanedSnapshot = {}
        for module, items in pairs(state_.snapshot) do
            if type(items) == "table" and next(items) ~= nil then
                cleanedSnapshot[module] = items
            end
        end
        if next(cleanedSnapshot) == nil then cleanedSnapshot = nil end
    end

    clientScore:Set(STORAGE_KEY, {
        overrides = cleaned,
        snapshot = cleanedSnapshot,
        version = state_.version,
    }, {
        ok = function()
            print("[DataOverride] Saved (with snapshot)")
            DataOverride._lastSaveTime = os.time()
            state_.snapshotTaken = false  -- 下次修改时允许重新拍摄快照
            dirty_ = false
            -- 自动备份：保存成功后输出覆盖数据到日志
            DataOverride._BackupFontStyle()
            DataOverride._BackupUILayout()
        end,
        error = function(code, reason)
            print("[DataOverride] Save failed: " .. tostring(reason))
        end,
    })
end

--- FSC 自动备份：将 fontStyle 覆盖数据输出到控制台日志
--- 类似 UIMaterialConfig 的 [UMC_BACKUP_START/END] 机制
function DataOverride._BackupFontStyle()
    local fontOv = state_.overrides.fontStyle
    if not fontOv or next(fontOv) == nil then return end
    local ok, jsonStr = pcall(cjson.encode, fontOv)
    if ok then
        print("[FSC_BACKUP_START]")
        print(jsonStr)
        print("[FSC_BACKUP_END]")
    end
end

--- UILayout 自动备份：将 uiLayout 覆盖数据输出到控制台日志
--- 与 FSC_BACKUP / UMC_BACKUP 同理，供 AI 读取调参结果
function DataOverride._BackupUILayout()
    local uiOv = state_.overrides.uiLayout
    if not uiOv or next(uiOv) == nil then return end
    local ok, jsonStr = pcall(cjson.encode, uiOv)
    if ok then
        print("[UIL_BACKUP_START]")
        print(jsonStr)
        print("[UIL_BACKUP_END]")
    end
end

--- 获取上次保存时间（用于 UI 显示）
---@return number|nil
function DataOverride.GetLastSaveTime()
    return DataOverride._lastSaveTime
end

-- ============================================================================
-- 覆盖应用 API
-- ============================================================================

--- 合并单项覆盖（用于 skills/instruments/enemies/events）
--- 无覆盖时返回原对象（零开销），有覆盖时返回浅拷贝+合并
---@param moduleName string "skills"|"instruments"|"enemies"|"events"
---@param key string       物品 ID
---@param original table   原始数据表
---@return table           原始或合并后的副本
function DataOverride.Apply(moduleName, key, original)
    local moduleOv = state_.overrides[moduleName]
    if not moduleOv then return original end
    local itemOv = moduleOv[key]
    if not itemOv or next(itemOv) == nil then return original end

    -- 浅拷贝 + 合并覆盖
    local copy = {}
    for k, v in pairs(original) do
        copy[k] = v
    end
    for k, v in pairs(itemOv) do
        if type(v) == "table" and type(copy[k]) == "table" then
            -- 嵌套表做一层合并（如 aiWeights）
            local sub = {}
            for sk, sv in pairs(copy[k]) do sub[sk] = sv end
            for sk, sv in pairs(v) do sub[sk] = sv end
            copy[k] = sub
        else
            copy[k] = v
        end
    end
    return copy
end

--- 合并数组覆盖（用于 MapData.DifficultyScale 等索引数组）
---@param moduleName string  如 "mapDifficulty"
---@param originalArray table 原始数组
---@return table             合并后的数组副本（或原始数组如无覆盖）
function DataOverride.ApplyArray(moduleName, originalArray)
    local moduleOv = state_.overrides[moduleName]
    if not moduleOv or next(moduleOv) == nil then return originalArray end

    local result = {}
    for i, item in ipairs(originalArray) do
        local key = tostring(i)
        local itemOv = moduleOv[key]
        if itemOv and next(itemOv) ~= nil then
            local copy = {}
            for k, v in pairs(item) do copy[k] = v end
            for k, v in pairs(itemOv) do copy[k] = v end
            result[i] = copy
        else
            result[i] = item
        end
    end
    return result
end

--- 合并扁平表覆盖（用于 MapData.BaseWeights 等简单 key-value）
---@param moduleName string
---@param original table
---@return table
function DataOverride.ApplyFlat(moduleName, original)
    local moduleOv = state_.overrides[moduleName]
    if not moduleOv or next(moduleOv) == nil then return original end

    local copy = {}
    for k, v in pairs(original) do copy[k] = v end
    for k, v in pairs(moduleOv) do copy[k] = v end
    return copy
end

--- 直接获取某模块的覆盖表（DebugPanel 和集成点使用）
---@param moduleName string
---@return table
function DataOverride.GetOverrides(moduleName)
    return state_.overrides[moduleName] or {}
end

-- ============================================================================
-- 覆盖设置 API
-- ============================================================================

--- 设置单个字段覆盖
---@param moduleName string
---@param key string       物品 ID 或数组索引字符串
---@param field string     字段名
---@param value any        新值
---@param oldValue any|nil 旧值（用于日志，可选）
function DataOverride.Set(moduleName, key, field, value, oldValue)
    if not state_.overrides[moduleName] then
        state_.overrides[moduleName] = {}
    end
    if not state_.overrides[moduleName][key] then
        state_.overrides[moduleName][key] = {}
    end
    -- 跳过值未变化的调用（避免拖动 Slider 时产生大量重复日志和保存）
    local cur = state_.overrides[moduleName][key][field]
    if cur == value then return end
    if cur == nil and value == oldValue then return end

    state_.overrides[moduleName][key][field] = value

    -- 写日志
    DataOverride._AddLog(moduleName, key, field, oldValue, value)

    -- 安排保存
    DataOverride._ScheduleSave()
end

--- 设置嵌套字段覆盖（如 enemies.amateur_singer.aiWeights.charge）
---@param moduleName string
---@param key string       物品 ID
---@param field string     一级字段名（如 "aiWeights"）
---@param subField string  二级字段名（如 "charge"）
---@param value any        新值
---@param oldValue any|nil 原始值（用于日志和跳过无变化调用）
function DataOverride.SetSub(moduleName, key, field, subField, value, oldValue)
    if not state_.overrides[moduleName] then
        state_.overrides[moduleName] = {}
    end
    if not state_.overrides[moduleName][key] then
        state_.overrides[moduleName][key] = {}
    end
    if not state_.overrides[moduleName][key][field] then
        state_.overrides[moduleName][key][field] = {}
    end
    local cur = state_.overrides[moduleName][key][field][subField]
    if cur == value then return end
    if cur == nil and value == oldValue then return end

    state_.overrides[moduleName][key][field][subField] = value

    DataOverride._AddLog(moduleName, key, field .. "." .. subField, oldValue, value)
    DataOverride._ScheduleSave()
end

--- 设置扁平模块的字段（如 audio.master, mapBaseWeights.battle）
---@param moduleName string
---@param field string
---@param value any
---@param oldValue any|nil
function DataOverride.SetFlat(moduleName, field, value, oldValue)
    if not state_.overrides[moduleName] then
        state_.overrides[moduleName] = {}
    end
    -- 跳过值未变化的调用
    local cur = state_.overrides[moduleName][field]
    if cur == value then return end
    if cur == nil and value == oldValue then return end

    state_.overrides[moduleName][field] = value

    DataOverride._AddLog(moduleName, "", field, oldValue, value)
    DataOverride._ScheduleSave()
end

--- 设置二级扁平字段（如 uiLayout.event_bg.opacity = 0.3）
--- 存储结构: overrides[moduleName][key][field] = value
---@param moduleName string
---@param key string 子对象 key
---@param field string 属性名
---@param value any
---@param oldValue any|nil
function DataOverride.SetProp(moduleName, key, field, value, oldValue)
    if not state_.overrides[moduleName] then
        state_.overrides[moduleName] = {}
    end
    if not state_.overrides[moduleName][key] then
        state_.overrides[moduleName][key] = {}
    end
    local cur = state_.overrides[moduleName][key][field]
    if cur == value then return end
    if cur == nil and value == oldValue then return end

    state_.overrides[moduleName][key][field] = value

    DataOverride._AddLog(moduleName, key, field, oldValue, value)
    DataOverride._ScheduleSave()
end

--- 设置手动保存模式（DebugPanel 开启时启用）
---@param enabled boolean
function DataOverride.SetManualSaveMode(enabled)
    manualSaveMode_ = enabled
    if not enabled and dirty_ then
        -- 退出手动模式时，如果有未保存的修改则自动保存一次
        DataOverride._ScheduleSave()
    end
end

--- 是否处于手动保存模式
---@return boolean
function DataOverride.IsManualSaveMode()
    return manualSaveMode_
end

--- 是否有未保存的修改
---@return boolean
function DataOverride.IsDirty()
    return dirty_
end

--- 手动触发立即保存
function DataOverride.SaveNow()
    if dirty_ then
        saveTimer_ = nil  -- 清除可能的定时器
        DataOverride._DoSave()
    end
end

--- 放弃所有未保存的修改（重新从持久化数据加载）
---@param callback function|nil
function DataOverride.DiscardChanges(callback)
    if not dirty_ then
        if callback then callback(true) end
        return
    end
    -- 重新从 clientScore 加载，覆盖内存
    DataOverride.Init(function(success)
        dirty_ = false
        if callback then callback(success) end
    end)
end

--- 是否存在可回滚的快照
---@return boolean
function DataOverride.HasSnapshot()
    return state_.snapshot ~= nil
end

--- 一键回滚到上一版快照
---@return boolean success
function DataOverride.Rollback()
    if not state_.snapshot then
        print("[DataOverride] No snapshot to rollback to")
        return false
    end
    -- 当前覆盖变为新的快照（允许再次回滚到"回滚前"的状态）
    local currentBackup = deepCopy(state_.overrides)
    -- 恢复快照
    for module, _ in pairs(state_.overrides) do
        state_.overrides[module] = state_.snapshot[module] or {}
    end
    -- 把回滚前的状态作为新快照
    state_.snapshot = currentBackup
    DataOverride._AddLog("*", "*", "ROLLBACK", nil, nil)
    state_.snapshotTaken = false
    DataOverride._ScheduleSave()
    print("[DataOverride] Rolled back to previous snapshot")
    return true
end

--- 重置单个模块的全部覆盖
---@param moduleName string
function DataOverride.Reset(moduleName)
    if state_.overrides[moduleName] then
        state_.overrides[moduleName] = {}
    end
    DataOverride._AddLog(moduleName, "*", "RESET", nil, nil)
    DataOverride._ScheduleSave()
end

--- 重置全部覆盖
function DataOverride.ResetAll()
    for module, _ in pairs(state_.overrides) do
        state_.overrides[module] = {}
    end
    DataOverride._AddLog("*", "*", "RESET_ALL", nil, nil)
    DataOverride._ScheduleSave()
end

--- 清除云端覆盖数据，保留 baked 值
--- 用于 baked 写入后清理云端冗余数据，避免摘要重复显示
function DataOverride.ClearCloudAndReloadBaked()
    -- 先清空内存
    for module, _ in pairs(state_.overrides) do
        state_.overrides[module] = {}
    end
    -- 立即写空数据到云端
    if clientScore then
        clientScore:Set(STORAGE_KEY, {
            overrides = {},
            snapshot = nil,
            version = state_.version,
        }, {
            ok = function()
                print("[DataOverride] Cloud overrides cleared")
            end,
            error = function(code, reason)
                print("[DataOverride] Cloud clear failed: " .. tostring(reason))
            end,
        })
    end
    -- 重新加载 baked 覆盖（恢复项目级默认值）
    LoadBakedOverrides()
    dirty_ = false
    -- 重新应用音量覆盖
    local aOk, AM = pcall(require, "core.AudioManager")
    if aOk and AM and AM.ApplyOverrides then AM.ApplyOverrides() end
    print("[DataOverride] Reloaded baked, overrides: " .. DataOverride.GetOverrideCount())
end

--- 检查某项是否有覆盖
---@param moduleName string
---@param key string
---@return boolean
function DataOverride.HasOverride(moduleName, key)
    local moduleOv = state_.overrides[moduleName]
    if not moduleOv then return false end
    local itemOv = moduleOv[key]
    return itemOv ~= nil and next(itemOv) ~= nil
end

--- 获取活跃覆盖总数
---@return number
function DataOverride.GetOverrideCount()
    local count = 0
    for _, items in pairs(state_.overrides) do
        if type(items) == "table" then
            for k, v in pairs(items) do
                if type(v) == "table" then
                    -- 嵌套覆盖（skills/instruments/enemies/events）
                    if next(v) ~= nil then
                        count = count + 1
                    end
                else
                    -- 扁平覆盖（audio/mapBaseWeights）
                    count = count + 1
                end
            end
        end
    end
    return count
end

-- ============================================================================
-- 日志
-- ============================================================================

--- 添加日志条目
function DataOverride._AddLog(module, key, field, old, new)
    local entry = {
        time = os.time(),
        module = module,
        key = key,
        field = field,
        old = old,
        new = new,
    }
    table.insert(state_.log, entry)

    -- 裁剪超出上限的旧条目
    while #state_.log > MAX_LOG do
        table.remove(state_.log, 1)
    end
end

--- 获取修改日志
---@return table[]
function DataOverride.GetLog()
    return state_.log
end

--- 清空日志
function DataOverride.ClearLog()
    state_.log = {}
    DataOverride._ScheduleSave()
end

-- ============================================================================
-- 项目级烘焙（同步到项目文件，随项目分享）
-- ============================================================================

--- 序列化 Lua 值为源码字符串
---@param val any
---@param indent number
---@return string
local function serializeLua(val, indent)
    indent = indent or 0
    local pad = string.rep("    ", indent)
    local padInner = string.rep("    ", indent + 1)

    if type(val) == "string" then
        -- 安全转义
        return string.format("%q", val)
    elseif type(val) == "number" then
        if val == math.floor(val) then
            return tostring(math.floor(val))
        else
            return string.format("%.4g", val)
        end
    elseif type(val) == "boolean" then
        return tostring(val)
    elseif type(val) == "table" then
        local entries = {}
        -- 收集 key 并排序
        local keys = {}
        for k in pairs(val) do table.insert(keys, k) end
        table.sort(keys, function(a, b)
            if type(a) == type(b) then return tostring(a) < tostring(b) end
            return type(a) < type(b)
        end)
        for _, k in ipairs(keys) do
            local v = val[k]
            local keyStr
            if type(k) == "string" and k:match("^[%a_][%w_]*$") then
                keyStr = k
            else
                keyStr = "[" .. serializeLua(k, 0) .. "]"
            end
            table.insert(entries, padInner .. keyStr .. " = " .. serializeLua(v, indent + 1))
        end
        if #entries == 0 then return "{}" end
        return "{\n" .. table.concat(entries, ",\n") .. ",\n" .. pad .. "}"
    else
        return "nil"
    end
end

--- 获取当前所有非空覆盖数据用于烘焙（JSON 格式）
--- 游戏运行时调用，输出到日志供编辑器读取
function DataOverride.RequestBake()
    -- 收集非空覆盖
    local cleaned = {}
    local totalCount = 0
    for module, items in pairs(state_.overrides) do
        if type(items) == "table" and next(items) ~= nil then
            cleaned[module] = items
            for _ in pairs(items) do totalCount = totalCount + 1 end
        end
    end

    if totalCount == 0 then
        print("[BAKE_OVERRIDES] EMPTY")
        print("[DataOverride] No overrides to bake")
        return
    end

    local ok, json = pcall(cjson.encode, cleaned)
    if ok then
        -- 用特殊标记输出到日志，编辑器可以读取
        print("[BAKE_OVERRIDES_START]")
        print(json)
        print("[BAKE_OVERRIDES_END]")
        print("[DataOverride] Bake export done, " .. totalCount .. " items. Tell Claude to sync overrides.")
    else
        print("[DataOverride] Bake encode error: " .. tostring(json))
    end
end

--- 生成 baked_overrides.lua 文件内容（供编辑器写入）
---@return string luaSource
function DataOverride.GenerateBakeContent()
    local cleaned = {}
    for module, items in pairs(state_.overrides) do
        if type(items) == "table" and next(items) ~= nil then
            cleaned[module] = items
        end
    end

    local lines = {
        "-- ============================================================================",
        "-- Baked Overrides - 项目级数据覆盖（随项目分享）",
        "-- 由 DebugPanel「同步到项目」功能生成，勿手动编辑",
        "-- ============================================================================",
        "return " .. serializeLua(cleaned, 0),
        "",
    }
    return table.concat(lines, "\n")
end

-- ============================================================================
-- 导出 / 导入
-- ============================================================================

--- 导出全部覆盖为 JSON 字符串
---@return string
function DataOverride.Export()
    local data = {
        overrides = state_.overrides,
        version = state_.version,
        exportTime = os.time(),
    }
    local ok, json = pcall(cjson.encode, data)
    if ok then
        return json
    else
        print("[DataOverride] Export encode error: " .. tostring(json))
        return "{}"
    end
end

--- 生成所有覆盖的可读摘要文本
---@return string
function DataOverride.GetReadableSummary()
    local lines = { "=== 节拍前夜 · 调试改动摘要 ===" }
    local totalCount = 0

    -- 模块名映射（完整）
    local moduleLabel = {
        skills = "技艺", instruments = "乐器", enemies = "敌人",
        events = "事件", audio = "音频", mapBaseWeights = "地图权重",
        mapDifficulty = "难度缩放", mapSkillQuality = "技艺品质概率",
        mapInstrumentQuality = "乐器品质概率", mapEnemyPool = "敌人池",
        sfxBindings = "音效绑定", audioSfx = "音效音量", uiLayout = "UI布局",
        shopPrices = "商店价格",
    }

    -- UI 元素 ID → 可读名称
    local uiElementLabel = {
        event_bg = "事件背景", event_portrait = "玩家立绘(事件)",
        shop_bg = "商店背景", shop_player_portrait = "玩家立绘(商店)",
        shop_boss_portrait = "老板立绘(商店)", shop_top_bar = "顶部栏(商店)",
        rest_bg = "休息背景",
        title_bg = "标题背景", title_logo = "标题Logo", title_menu = "菜单", title_settings = "设置按钮",
        map_bg = "地图背景", map_top_bar = "顶部状态栏(地图)", map_legend = "导航图例(地图)",
        battle_player_portrait = "玩家立绘(战斗)",
        battle_enemy_portrait = "敌方立绘(战斗)",
        battle_player_info = "玩家信息(战斗)",
        battle_enemy_info = "敌方信息(战斗)",
        battle_intent = "意图标签(战斗)",
        battle_enemy_loadout = "敌方装备(战斗)",
        battle_skill_zone = "技能按钮区(战斗)",
        battle_rhythm_btn = "跟拍按钮(战斗)",
    }

    -- UI 属性显示信息
    local uiPropInfo = {
        opacity    = { label = "透明度", scale = 100, suffix = "%" },
        height     = { label = "高度", suffix = "%" },
        translateX = { label = "X偏移" },
        translateY = { label = "Y偏移" },
        left       = { label = "左边距" },
        right      = { label = "右边距" },
        scale      = { label = "缩放", scale = 100, suffix = "%" },
        bottom     = { label = "底边距" },
    }

    -- 音量 key → 可读标签
    local audioLabel = { master = "主音量", music = "音乐", sfx = "音效" }

    -- 地图权重 key → 可读标签
    local mapWeightLabel = {
        battle = "战斗", encounter = "遭遇", rest = "休息",
        elite = "精英", shop = "商店",
    }

    -- ===== 各模块专用格式化 =====

    local function formatUILayout(items)
        for elemId, props in pairs(items) do
            if type(props) == "table" and next(props) ~= nil then
                totalCount = totalCount + 1
                -- 复合 ID 支持: "battle_enemy_portrait:amateur_singer" → "敌方立绘(战斗) [amateur_singer]"
                local label = uiElementLabel[elemId]
                if not label then
                    local baseId, ctx = elemId:match("^(.+):(.+)$")
                    if baseId and ctx then
                        label = (uiElementLabel[baseId] or baseId) .. " [" .. ctx .. "]"
                    else
                        label = elemId
                    end
                end
                local parts = {}
                for prop, val in pairs(props) do
                    local info = uiPropInfo[prop] or { label = prop }
                    local dv = val
                    if info.scale then dv = val * info.scale end
                    parts[#parts + 1] = info.label .. "=" .. string.format("%.0f", dv) .. (info.suffix or "")
                end
                table.sort(parts)
                lines[#lines + 1] = "  " .. label .. ": " .. table.concat(parts, ", ")
            end
        end
    end

    local function formatSfxBindings(items)
        for effectId, path in pairs(items) do
            if type(path) == "string" and path ~= "" then
                totalCount = totalCount + 1
                local fname = path:match("[^/]+$") or path
                lines[#lines + 1] = "  " .. effectId .. " -> " .. fname
            end
        end
    end

    local function formatAudioSfx(items)
        for sfxName, props in pairs(items) do
            if type(props) == "table" and props.gain ~= nil then
                totalCount = totalCount + 1
                lines[#lines + 1] = "  " .. sfxName .. ": " .. string.format("%.0f%%", props.gain * 100)
            end
        end
    end

    local function formatAudio(items)
        local parts = {}
        for key, val in pairs(items) do
            totalCount = totalCount + 1
            local label = audioLabel[key] or key
            parts[#parts + 1] = label .. "=" .. string.format("%.0f%%", val * 100)
        end
        if #parts > 0 then
            lines[#lines + 1] = "  " .. table.concat(parts, ", ")
        end
    end

    local function formatMapBaseWeights(items)
        local parts = {}
        for key, val in pairs(items) do
            totalCount = totalCount + 1
            local label = mapWeightLabel[key] or key
            parts[#parts + 1] = label .. "=" .. tostring(val)
        end
        if #parts > 0 then
            lines[#lines + 1] = "  " .. table.concat(parts, ", ")
        end
    end

    local function formatGeneric(items)
        for key, fields in pairs(items) do
            if type(fields) == "table" and next(fields) ~= nil then
                totalCount = totalCount + 1
                lines[#lines + 1] = "  " .. key .. ":"
                for field, val in pairs(fields) do
                    if type(val) == "table" then
                        if val.value ~= nil then
                            lines[#lines + 1] = "    " .. field .. " = " .. tostring(val.value)
                        else
                            for sub, sv in pairs(val) do
                                if type(sv) == "table" and sv.value ~= nil then
                                    lines[#lines + 1] = "    " .. field .. "." .. sub .. " = " .. tostring(sv.value)
                                else
                                    lines[#lines + 1] = "    " .. field .. "." .. sub .. " = " .. tostring(sv)
                                end
                            end
                        end
                    else
                        lines[#lines + 1] = "    " .. field .. " = " .. tostring(val)
                    end
                end
            elseif type(fields) ~= "table" then
                totalCount = totalCount + 1
                lines[#lines + 1] = "  " .. key .. " = " .. tostring(fields)
            end
        end
    end

    -- ===== 按固定顺序遍历模块 =====
    local moduleOrder = {
        "audio", "audioSfx", "sfxBindings", "uiLayout",
        "skills", "instruments", "enemies", "events",
        "mapBaseWeights", "mapDifficulty", "mapSkillQuality",
        "mapInstrumentQuality", "mapEnemyPool",
    }

    local formatters = {
        uiLayout = formatUILayout,
        sfxBindings = formatSfxBindings,
        audioSfx = formatAudioSfx,
        audio = formatAudio,
        mapBaseWeights = formatMapBaseWeights,
    }

    for _, module in ipairs(moduleOrder) do
        local items = state_.overrides[module]
        if items and type(items) == "table" and next(items) ~= nil then
            local label = moduleLabel[module] or module
            lines[#lines + 1] = ""
            lines[#lines + 1] = "【" .. label .. "】"
            local fmt = formatters[module]
            if fmt then
                fmt(items)
            else
                formatGeneric(items)
            end
        end
    end

    lines[#lines + 1] = ""
    lines[#lines + 1] = "共 " .. totalCount .. " 项覆盖"
    return table.concat(lines, "\n")
end

--- 从 JSON 字符串导入覆盖，替换当前全部覆盖
---@param json string
---@return boolean success
---@return string|nil error
function DataOverride.Import(json)
    local ok, data = pcall(cjson.decode, json)
    if not ok then
        return false, "JSON parse error: " .. tostring(data)
    end
    if type(data) ~= "table" or type(data.overrides) ~= "table" then
        return false, "Invalid format: missing overrides table"
    end

    -- 验证并合并
    for module, items in pairs(data.overrides) do
        if state_.overrides[module] ~= nil and type(items) == "table" then
            state_.overrides[module] = items
        end
    end

    DataOverride._AddLog("*", "*", "IMPORT", nil, nil)
    DataOverride._ScheduleSave()
    return true, nil
end

return DataOverride

