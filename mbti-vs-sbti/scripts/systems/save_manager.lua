-- ============================================================================
-- SaveManager — 双写存档系统
-- 本地文件（同步）+ 云端 clientCloud（异步）
-- 择优加载 | 防降级保护 | 云端失败安全
-- ============================================================================

-- cjson 是引擎内置全局变量，无需 require，直接使用

local SM = {}

-- 常量
local SAVE_FILE     = "save.json"
local CLOUD_KEY     = "game_save"
local SCHEMA_VERSION = 1

-- 模块引用（由 init 注入）
---@type table
local Battlefield, Personality, Quiz, Talent, Milestones

-- ============================================================================
-- 初始化
-- ============================================================================

--- 注册各系统模块引用（由 MechanismAdapter.init() 调用一次）
---@param modules table { battlefield, personality, quiz, talent, milestones }
function SM.init(modules)
    Battlefield = modules.battlefield
    Personality = modules.personality
    Quiz        = modules.quiz
    Talent      = modules.talent
    Milestones  = modules.milestones
    print("[SaveManager] Initialized")
end

-- ============================================================================
-- 进度分数（用于择优比较 & 防降级）
-- ============================================================================

--- 计算进度分数：波次为主权重，击杀为次权重
---@param data table save envelope 的 data 字段
---@return number
function SM.computeProgressScore(data)
    local bf    = data.battlefield or {}
    local wave  = bf.currentWave or 0
    local kills = bf.battleStats and bf.battleStats.kills or 0
    return wave * 10000 + math.min(kills, 9999)
end

-- ============================================================================
-- 公开 API
-- ============================================================================

--- 存档（双写：本地同步 + 云端异步）
---@param extraState table  { endlessMode = bool } 来自 main.lua
---@param callback function(ok:boolean, msg:string)|nil
function SM.save(extraState, callback)
    -- 1. 收集各模块序列化数据
    local data = {
        battlefield = Battlefield.serialize(),
        personality = Personality.serialize(),
        quiz        = Quiz.serialize(),
        talent      = Talent.serialize(),
        milestones  = Milestones and Milestones.getSaveData() or {},
        gameState   = extraState or {},
    }

    local envelope = {
        version       = SCHEMA_VERSION,
        timestamp     = os.time(),
        progressScore = SM.computeProgressScore(data),
        data          = data,
    }

    -- 2. 本地写入（同步）
    local localOk = SM._writeLocal(envelope)

    -- 3. 云端写入（异步，带防降级，fire-and-forget）
    --    本地结果立即返回，云端结果只做日志
    SM._writeCloud(envelope, function(cloudOk, cloudMsg)
        -- 云端写入结果仅日志，不二次回调
        if not cloudOk then
            print("[SaveManager] Cloud write background: " .. tostring(cloudMsg))
        end
    end)

    -- 以本地结果立即回调（不等云端）
    if callback then
        callback(localOk, localOk and "local ok" or "local fail")
    end
end

--- 加载存档（择优：本地 + 云端取 progressScore 高者）
--- 不做 deserialize，返回原始 envelope 由调用方（MA.restoreFromSave）处理
---@param callback function(ok:boolean, envelope:table|nil)
---   envelope = { version, timestamp, progressScore, data={...}, _source }
function SM.load(callback)
    -- 1. 读本地（同步）
    local localSave = SM._readLocal()

    -- 2. 读云端（异步）
    SM._readCloud(function(cloudSave)
        -- 3. 择优
        local best = SM._pickBest(localSave, cloudSave)
        if not best then
            callback(false, nil)
            return
        end

        -- 4. 版本迁移
        best = SM._migrate(best)

        -- 5. 返回 envelope，不做 deserialize
        local wave = best.data.battlefield and best.data.battlefield.currentWave or 0
        print(string.format("[SaveManager] Load OK: wave=%d source=%s", wave, best._source or "?"))
        callback(true, best)
    end)
end

--- 检查是否存在存档（异步，用于标题屏"继续"按钮）
---@param callback function(hasSave:boolean, info:table|nil)
function SM.hasSave(callback)
    local localSave = SM._readLocal()
    print("[SaveManager] hasSave: local=" .. (localSave and "YES" or "NO"))

    SM._readCloud(function(cloudSave)
        print("[SaveManager] hasSave: cloud=" .. (cloudSave and "YES" or "NO"))
        local best = SM._pickBest(localSave, cloudSave)
        if best then
            local wave = best.data.battlefield and best.data.battlefield.currentWave or 0
            print("[SaveManager] hasSave: YES, wave=" .. wave .. " source=" .. (best._source or "?"))
            callback(true, { wave = wave })
        else
            print("[SaveManager] hasSave: NO save found")
            callback(false, nil)
        end
    end)
end

--- 删除存档（新游戏确认时调用）
function SM.deleteSave()
    -- 清本地
    local file = File(SAVE_FILE, FILE_WRITE)
    if file:IsOpen() then
        file:WriteString("")
        file:Close()
    end
    -- 清云端（fire-and-forget）
    clientCloud:Set(CLOUD_KEY, "", {
        ok    = function() print("[SaveManager] Cloud save cleared") end,
        error = function() end,
    })
    print("[SaveManager] Save deleted")
end

-- ============================================================================
-- 内部：本地 I/O（同步）
-- ============================================================================

function SM._writeLocal(envelope)
    local ok, jsonStr = pcall(cjson.encode, envelope)
    if not ok then
        print("[SaveManager] JSON encode FAIL: " .. tostring(jsonStr))
        return false
    end

    local file = File(SAVE_FILE, FILE_WRITE)
    if file:IsOpen() then
        file:WriteString(jsonStr)
        file:Close()
        print(string.format("[SaveManager] Local save OK (%d bytes, wave=%d)",
            #jsonStr, envelope.data.battlefield.currentWave or 0))
        return true
    end
    print("[SaveManager] Local file open FAIL")
    return false
end

function SM._readLocal()
    if not fileSystem:FileExists(SAVE_FILE) then
        return nil
    end
    local file = File(SAVE_FILE, FILE_READ)
    if not file:IsOpen() then return nil end
    local content = file:ReadString()
    file:Close()

    if not content or #content == 0 then return nil end

    local ok, data = pcall(cjson.decode, content)
    if ok and type(data) == "table" and data.version then
        data._source = "local"
        return data
    end
    print("[SaveManager] Local save corrupted, ignoring")
    return nil
end

-- ============================================================================
-- 内部：云端 I/O（异步，带防降级）
-- ============================================================================

function SM._writeCloud(envelope, callback)
    -- 防降级：先读云端现有数据
    clientCloud:Get(CLOUD_KEY, {
        ok = function(values)
            local existing = values[CLOUD_KEY]
            if type(existing) == "table" and existing.progressScore then
                if envelope.progressScore <= existing.progressScore then
                    print(string.format(
                        "[SaveManager] Anti-downgrade: new=%d <= cloud=%d, skip",
                        envelope.progressScore, existing.progressScore))
                    if callback then callback(true, "skipped (anti-downgrade)") end
                    return
                end
            end

            -- 安全写入
            clientCloud:Set(CLOUD_KEY, envelope, {
                ok = function()
                    print("[SaveManager] Cloud save OK")
                    if callback then callback(true, "ok") end
                end,
                error = function(code, msg)
                    print("[SaveManager] Cloud write FAIL: " .. tostring(msg))
                    if callback then callback(false, msg) end
                end,
                timeout = function()
                    print("[SaveManager] Cloud write timeout")
                    if callback then callback(false, "timeout") end
                end,
            })
        end,
        error = function(code, msg)
            -- 云端读取失败——尝试直接写入（可能是首次存档）
            print("[SaveManager] Cloud read FAIL, attempting blind write")
            clientCloud:Set(CLOUD_KEY, envelope, {
                ok = function()
                    if callback then callback(true, "ok") end
                end,
                error = function()
                    if callback then callback(false, "cloud unavailable") end
                end,
                timeout = function()
                    if callback then callback(false, "timeout") end
                end,
            })
        end,
        timeout = function()
            print("[SaveManager] Cloud read timeout, skip write")
            if callback then callback(false, "timeout") end
        end,
    })
end

function SM._readCloud(callback)
    clientCloud:Get(CLOUD_KEY, {
        ok = function(values)
            local data = values[CLOUD_KEY]
            if type(data) == "table" and data.version then
                data._source = "cloud"
                print("[SaveManager] Cloud read OK, wave=" ..
                    tostring(data.data and data.data.battlefield and data.data.battlefield.currentWave))
                callback(data)
            else
                print("[SaveManager] Cloud read OK but no valid save data (type=" .. type(data) .. ")")
                callback(nil)
            end
        end,
        error = function(code, msg)
            print("[SaveManager] Cloud read FAIL: code=" .. tostring(code) .. " msg=" .. tostring(msg))
            callback(nil)
        end,
        timeout = function()
            print("[SaveManager] Cloud read timeout")
            callback(nil)
        end,
    })
end

-- ============================================================================
-- 内部：择优选择
-- ============================================================================

function SM._pickBest(localSave, cloudSave)
    if not localSave and not cloudSave then return nil end
    if not localSave then return cloudSave end
    if not cloudSave then return localSave end

    local ls = localSave.progressScore or 0
    local cs = cloudSave.progressScore or 0

    if cs > ls then
        print(string.format("[SaveManager] Cloud wins: %d > %d", cs, ls))
        return cloudSave
    elseif ls > cs then
        print(string.format("[SaveManager] Local wins: %d > %d", ls, cs))
        return localSave
    else
        -- 同分：取更新的时间戳
        local lt = localSave.timestamp or 0
        local ct = cloudSave.timestamp or 0
        if ct > lt then return cloudSave end
        return localSave
    end
end

-- ============================================================================
-- 内部：版本迁移
-- ============================================================================

function SM._migrate(envelope)
    local v = envelope.version or 1

    -- v1 为当前版本，无需迁移
    -- 未来新版本在此添加链式迁移：
    -- if v < 2 then
    --     envelope.data.newField = default
    --     envelope.version = 2
    --     v = 2
    -- end

    return envelope
end

return SM
