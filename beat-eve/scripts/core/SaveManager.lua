-- ============================================================================
-- SaveManager - 持久存档管理
-- 双写策略: clientScore (云端) + 本地文件 (备份)
-- 读取策略: 优先云端, 云端失败回退本地文件
-- 防护策略: 写入前校验 + 防降级 + 时间戳
-- key: "beat_eve_save" 存储 GameRun 状态
-- ============================================================================

local GameRun = require("core.GameRun")
local SaveMigration = require("core.SaveMigration")
local cjson = cjson ---@diagnostic disable-line: undefined-global

local SaveManager = {}

local SAVE_KEY = "beat_eve_save"
local CURRENT_VERSION = 3
local LOCAL_SAVE_FILENAME = "beat_eve_save.json"

-- 迁移函数表
local migrations = {
    [1] = function(data)
        -- v1 -> v2: 地图从15层扩展到18层，旧地图数据不兼容需清除
        data.mapData = nil
        data.currentLayer = 1
        data.currentNode = nil
        data.completedNodes = {}
        data.chosenPath = {}
        -- 新增基本功字段
        if data.fundamentalAtk == nil then data.fundamentalAtk = 0 end
        if data.fundamentalDef == nil then data.fundamentalDef = 0 end
        print("[SaveMigration] v1->v2: cleared 15-layer map, added fundamental stats")
    end,
    [2] = function(data)
        -- v2 -> v3: 地图生成算法改为杀戮尖塔路径风格+节点数2-4，旧地图不兼容
        data.mapData = nil
        data.currentLayer = 1
        data.currentNode = nil
        data.completedNodes = {}
        data.chosenPath = {}
        print("[SaveMigration] v2->v3: cleared map for new path-based generator")
    end,
}
local saveLoaded_ = false
local hasSave_ = false

-- ============================================================================
-- 本地文件存档 (内部方法)
-- ============================================================================

--- 获取本地存档文件路径（相对路径，引擎自动隔离）
---@return string|nil
local function getLocalSavePath()
    if not fileSystem then return nil end
    return LOCAL_SAVE_FILENAME
end

--- 写入本地存档
---@param data table 序列化后的 GameRun 状态
---@return boolean 是否成功
local function saveLocal(data)
    local path = getLocalSavePath()
    if not path then return false end

    local ok, err = pcall(function()
        local jsonStr = cjson.encode(data)
        local file = File.new(path, FILE_WRITE)
        if not file or not file:IsOpen() then
            error("cannot open file for writing (WASM sandbox)")
        end
        file:WriteString(jsonStr)
        file:Close()
    end)

    if ok then
        print("[SaveManager] Local save OK: " .. path)
    else
        print("[SaveManager] Local save failed: " .. tostring(err))
    end
    return ok
end

--- 读取本地存档
---@return table|nil
local function loadLocal()
    local path = getLocalSavePath()
    if not path then return nil end
    if not fileSystem:FileExists(path) then return nil end

    local ok, result = pcall(function()
        local file = File.new(path, FILE_READ)
        if not file or not file:IsOpen() then
            error("cannot open file for reading (WASM sandbox)")
        end
        local jsonStr = file:ReadString()
        file:Close()
        if not jsonStr or jsonStr == "" then
            error("empty file")
        end
        return cjson.decode(jsonStr)
    end)

    if ok and type(result) == "table" then
        print("[SaveManager] Local load OK: " .. path)
        return result
    else
        print("[SaveManager] Local load failed: " .. tostring(result))
        return nil
    end
end

--- 删除本地存档
local function clearLocal()
    local path = getLocalSavePath()
    if not path then return end
    if fileSystem:FileExists(path) then
        pcall(function() fileSystem:Delete(path) end)
        print("[SaveManager] Local save cleared")
    end
end

--- 校验数据是否为有效存档 (增强版)
--- 防止"空白新游戏"状态被误判为有效存档
---@param data any
---@return boolean
local function isValidSave(data)
    if data == nil or type(data) ~= "table" then return false end
    -- 核心字段存在性
    if data.seed == nil then return false end
    -- 玩家状态有效性: HP 必须为正数
    if not data.playerHp or data.playerHp <= 0 then return false end
    -- 层级有效性: 至少进入过地图 (currentLayer >= 1)
    if not data.currentLayer or data.currentLayer < 1 then return false end
    return true
end

--- 计算存档的"进度分"，用于防降级比较
--- 分数越高代表进度越深，不应被低进度覆盖
---@param data table
---@return number
local function getProgressScore(data)
    if not data or type(data) ~= "table" then return 0 end
    local score = 0
    -- 层数是最重要的进度指标 (权重 1000)
    score = score + (data.currentLayer or 0) * 1000
    -- 已完成节点数 (权重 10)
    if data.completedNodes then
        for _ in pairs(data.completedNodes) do
            score = score + 10
        end
    end
    -- 技艺数量 (权重 5)
    if data.skills then
        for _ in pairs(data.skills) do
            score = score + 5
        end
    end
    return score
end

-- ============================================================================
-- 公共 API
-- ============================================================================

--- 保存当前游戏状态 (双写: 云端 + 本地)
--- 含防降级保护: 写入云端前检查，如果新数据进度明显低于云端已有存档则拒绝云端写入
---@param callback function|nil 可选回调 function(success)
function SaveManager.Save(callback)
    local data = GameRun.SerializeState()
    if not data then
        print("[SaveManager] No state to save")
        if callback then callback(false) end
        return
    end

    data._version = CURRENT_VERSION
    data._savedAt = os.time()

    -- 写入前校验: 拒绝保存空白/无效状态
    if not isValidSave(data) then
        print("[SaveManager] BLOCKED: refusing to save invalid data (seed="
            .. tostring(data.seed) .. " hp=" .. tostring(data.playerHp)
            .. " layer=" .. tostring(data.currentLayer) .. ")")
        if callback then callback(false) end
        return
    end

    -- 始终尝试本地保存 (本地不做防降级，因为本地只有一个设备)
    saveLocal(data)

    -- clientScore 可能不存在 (本地调试)
    if not clientScore then
        print("[SaveManager] clientScore not available, local-only save")
        hasSave_ = true
        if callback then callback(true) end
        return
    end

    -- 防降级: 先读取云端现有存档，比较进度再决定是否写入
    local newScore = getProgressScore(data)

    clientScore:Get(SAVE_KEY, {
        ok = function(values)
            local cloudData = values[SAVE_KEY]
            local cloudScore = getProgressScore(cloudData)

            if cloudData and cloudScore > 0 and newScore < cloudScore then
                -- 新数据进度低于云端已有存档，拒绝写入
                print(string.format(
                    "[SaveManager] BLOCKED cloud write: new progress(%d) < cloud progress(%d), layer %d vs %d",
                    newScore, cloudScore,
                    data.currentLayer or 0, cloudData.currentLayer or 0
                ))
                -- 本地已保存，云端不覆盖，仍算成功
                hasSave_ = true
                if callback then callback(true) end
                return
            end

            -- 进度相同或更高，正常写入云端
            clientScore:Set(SAVE_KEY, data, {
                ok = function()
                    print("[SaveManager] Cloud save OK (progress=" .. newScore .. ")")
                    hasSave_ = true
                    if callback then callback(true) end
                end,
                error = function(code, reason)
                    print("[SaveManager] Cloud save failed: " .. tostring(reason) .. ", local backup exists")
                    hasSave_ = true  -- 本地有备份
                    if callback then callback(true) end
                end,
            })
        end,
        error = function(code, reason)
            -- 读取云端失败，无法比较，保守策略：仍然写入（本地已有备份）
            print("[SaveManager] Cloud read for anti-downgrade failed: " .. tostring(reason) .. ", writing anyway")
            clientScore:Set(SAVE_KEY, data, {
                ok = function()
                    print("[SaveManager] Cloud save OK (no anti-downgrade check)")
                    hasSave_ = true
                    if callback then callback(true) end
                end,
                error = function(code2, reason2)
                    print("[SaveManager] Cloud save failed: " .. tostring(reason2) .. ", local backup exists")
                    hasSave_ = true
                    if callback then callback(true) end
                end,
            })
        end,
    })
end

--- 加载存档并恢复 GameRun 状态 (优先云端, 回退本地)
--- 当云端和本地都存在时，选择进度更高的那个
---@param callback function function(success, data)
function SaveManager.Load(callback)
    -- 内部: 尝试从本地加载的回退方法
    local function tryLocalFallback()
        local localData = loadLocal()
        if isValidSave(localData) then
            print("[SaveManager] Using local fallback save")
            SaveMigration.Run(localData, CURRENT_VERSION, migrations, "Save")
            GameRun.RestoreState(localData)
            hasSave_ = true
            saveLoaded_ = true
            callback(true, localData)
        else
            print("[SaveManager] No valid save found (cloud + local)")
            hasSave_ = false
            saveLoaded_ = true
            callback(false, nil)
        end
    end

    if not clientScore then
        print("[SaveManager] clientScore not available, trying local")
        tryLocalFallback()
        return
    end

    clientScore:Get(SAVE_KEY, {
        ok = function(values, iscores)
            local cloudData = values[SAVE_KEY]
            local localData = loadLocal()

            -- 选择进度更高的存档 (云端 vs 本地)
            local useCloud = isValidSave(cloudData)
            local useLocal = isValidSave(localData)

            if useCloud and useLocal then
                -- 两边都有，比较进度
                local cloudScore = getProgressScore(cloudData)
                local localScore = getProgressScore(localData)
                if localScore > cloudScore then
                    print(string.format("[SaveManager] Local save has higher progress (%d > %d), using local",
                        localScore, cloudScore))
                    useCloud = false
                else
                    useLocal = false
                end
            end

            if useCloud then
                SaveMigration.Run(cloudData, CURRENT_VERSION, migrations, "Save")
                GameRun.RestoreState(cloudData)
                hasSave_ = true
                saveLoaded_ = true
                print("[SaveManager] Cloud load OK, seed=" .. tostring(cloudData.seed)
                    .. ", layer=" .. tostring(cloudData.currentLayer))
                callback(true, cloudData)
            elseif useLocal then
                print("[SaveManager] Cloud save empty/invalid, using local save")
                SaveMigration.Run(localData, CURRENT_VERSION, migrations, "Save")
                GameRun.RestoreState(localData)
                hasSave_ = true
                saveLoaded_ = true
                callback(true, localData)
            else
                -- 都无效
                print("[SaveManager] No valid save found (cloud + local)")
                hasSave_ = false
                saveLoaded_ = true
                callback(false, nil)
            end
        end,
        error = function(code, reason)
            print("[SaveManager] Cloud load failed: " .. tostring(reason) .. ", trying local")
            tryLocalFallback()
        end,
    })
end

--- 检查是否有存档 (异步, 云端+本地双检)
---@param callback function function(hasSave)
function SaveManager.CheckSave(callback)
    -- 内部: 检查本地存档
    local function checkLocal()
        local localData = loadLocal()
        local found = isValidSave(localData)
        hasSave_ = found
        saveLoaded_ = true
        if found then
            print("[SaveManager] Local save found")
        end
        callback(found)
    end

    if not clientScore then
        checkLocal()
        return
    end

    clientScore:Get(SAVE_KEY, {
        ok = function(values, iscores)
            local data = values[SAVE_KEY]
            if isValidSave(data) then
                hasSave_ = true
                saveLoaded_ = true
                callback(true)
            else
                -- 云端没有, 检查本地
                checkLocal()
            end
        end,
        error = function(code, reason)
            print("[SaveManager] Cloud check failed: " .. tostring(reason) .. ", checking local")
            checkLocal()
        end,
    })
end

--- 清除存档 (云端+本地双清)
---@param callback function|nil 可选回调 function(success)
function SaveManager.ClearSave(callback)
    hasSave_ = false

    -- 始终清除本地
    clearLocal()

    if not clientScore then
        print("[SaveManager] clientScore not available, local cleared")
        if callback then callback(true) end
        return
    end

    clientScore:Set(SAVE_KEY, nil, {
        ok = function()
            print("[SaveManager] Save cleared (cloud + local)")
            if callback then callback(true) end
        end,
        error = function(code, reason)
            print("[SaveManager] Cloud clear failed: " .. tostring(reason) .. ", local already cleared")
            if callback then callback(false) end
        end,
    })
end

--- 仅执行本地清除，云端 fire-and-forget（用于退出流程，不阻塞导航）
---@return boolean localSuccess
function SaveManager.ClearSaveLocal()
    hasSave_ = false
    clearLocal()

    -- 云端尽力清除，不等待回调
    if clientScore then
        clientScore:Set(SAVE_KEY, nil, {
            ok = function()
                print("[SaveManager] Cloud clear OK (fire-and-forget)")
            end,
            error = function(code, reason)
                print("[SaveManager] Cloud clear failed (fire-and-forget): " .. tostring(reason))
            end,
        })
    end
    return true
end

--- 仅执行本地保存，云端 fire-and-forget（用于退出流程，不阻塞导航）
---@return boolean localSuccess
function SaveManager.SaveLocal()
    local data = GameRun.SerializeState()
    if not data then
        print("[SaveManager] SaveLocal: No state to save")
        return false
    end

    data._version = CURRENT_VERSION
    data._savedAt = os.time()

    if not isValidSave(data) then
        print("[SaveManager] SaveLocal: BLOCKED invalid data")
        return false
    end

    local localOk = saveLocal(data)
    hasSave_ = true

    -- 云端尽力保存，不等待回调（跳过防降级检查，退出场景下优先保证数据落地）
    if clientScore then
        clientScore:Set(SAVE_KEY, data, {
            ok = function()
                print("[SaveManager] Cloud save OK (fire-and-forget)")
            end,
            error = function(code, reason)
                print("[SaveManager] Cloud save failed (fire-and-forget): " .. tostring(reason))
            end,
        })
    end

    return localOk
end

--- 同步查询是否有存档 (需要先调用过 CheckSave/Load)
---@return boolean
function SaveManager.HasSave()
    return hasSave_
end

--- 是否已完成存档检查
---@return boolean
function SaveManager.IsLoaded()
    return saveLoaded_
end

return SaveManager
