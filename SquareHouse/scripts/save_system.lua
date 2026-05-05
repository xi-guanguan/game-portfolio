-- ============================================================================
-- 《方格屋》存档系统
-- 云端权威 + 本地缓存双保险 · 1自动存档 + 6手动存档槽
-- ============================================================================

local SaveSystem = {}

---@diagnostic disable: undefined-global
-- cjson 是引擎内置全局变量，无需 require

-- ============================================================================
-- 常量
-- ============================================================================

local CURRENT_VERSION = 1           -- 存档数据版本号
local MAX_MANUAL_SLOTS = 6          -- 手动存档槽数量
local AUTO_SAVE_INTERVAL = 60       -- 定时自动存档间隔（秒）
local DIRTY_DELAY = 3.0             -- MarkDirty 后延迟保存（秒）
local STORY_LINE_SAVE_INTERVAL = 5  -- 每读N行对话自动存一次行号
local LOCAL_META_FILE = "save_meta.json"
local LOCAL_SLOT_PREFIX = "save_"   -- 本地文件前缀: save_auto.json, save_1.json ...

-- 云端 key
local CLOUD_META_KEY = "save_meta"
local CLOUD_SLOT_PREFIX = "save_"   -- save_auto, save_1 ... save_6

-- ============================================================================
-- 运行时状态
-- ============================================================================

local loaded_ = false               -- 是否已完成初始化加载
local meta_ = nil                   -- 存档元数据（所有槽位摘要）
local activeData_ = nil             -- 当前活跃的存档数据（运行时内存）
local activeSlotId_ = nil           -- 当前活跃的槽位 ID ("auto" / "1"-"6")

-- 防抖
local dirty_ = false                -- 数据是否有变更
local dirtyTimer_ = 0               -- 脏数据延迟计时器
local autoSaveTimer_ = 0            -- 定时自动存档计时器
local totalPlayTime_ = 0            -- 本次会话累计时长

-- 存档保护（特殊模式下冻结存档，防止剧情回顾/Dev跳关/回访污染存档）
local protected_ = false

-- 回调
local onInitReady_ = nil            -- 初始化完成回调

-- ============================================================================
-- 默认数据工厂
-- ============================================================================

--- 创建一份全新的空存档数据
---@return table
local function CreateDefaultSaveData()
    local now = 0
    pcall(function() now = os.time() end)

    return {
        version = CURRENT_VERSION,
        chapter = 1,
        session = 1,
        isFinale = false,
        storyPhase = "before",      -- "before" / "after" / "playing"
        storyLineIndex = 1,         -- ADV 对话当前行号

        -- 统计
        totalPlayTime = 0,
        chapterCompleted = {},      -- { [1]=true, [2]=true, ... }

        -- 各疗程最佳成绩（回忆模式用）
        sessionResults = {},        -- { ["1-1"] = { attempts = 1 }, ... }

        -- 时间戳
        savedAt = now,
        createdAt = now,
    }
end

--- 创建空的元数据
---@return table
local function CreateDefaultMeta()
    return {
        version = 1,
        slots = {},                 -- { ["auto"] = { summary }, ["1"] = { ... }, ... }
    }
end

-- ============================================================================
-- 版本迁移
-- ============================================================================

local MIGRATIONS = {
    -- [1] = function(data) ... end,   -- v1 → v2 时在这里加
}

---@param data table
local function RunMigrations(data)
    if not data.version then data.version = 1 end
    while data.version < CURRENT_VERSION do
        local fn = MIGRATIONS[data.version]
        if fn then
            fn(data)
            data.version = data.version + 1
        else
            break
        end
    end
end

-- ============================================================================
-- 序列化 / 反序列化（短键名，带默认值兜底）
-- ============================================================================

--- 从运行时数据压缩为存储格式（短键名节省空间）
---@param data table
---@return table
local function Serialize(data)
    return {
        v   = data.version or CURRENT_VERSION,
        ch  = data.chapter or 1,
        ss  = data.session or 1,
        fi  = data.isFinale or false,
        sp  = data.storyPhase or "before",
        sl  = data.storyLineIndex or 1,
        pt  = data.totalPlayTime or 0,
        cc  = data.chapterCompleted or {},
        sr  = data.sessionResults or {},
        sa  = data.savedAt or 0,
        ca  = data.createdAt or 0,
    }
end

--- 从存储格式恢复为运行时数据（每个字段都有默认值）
---@param raw table
---@return table
local function Deserialize(raw)
    if not raw then return CreateDefaultSaveData() end

    local data = {
        version         = raw.v  or raw.version or CURRENT_VERSION,
        chapter         = raw.ch or raw.chapter or 1,
        session         = raw.ss or raw.session or 1,
        isFinale        = raw.fi or raw.isFinale or false,
        storyPhase      = raw.sp or raw.storyPhase or "before",
        storyLineIndex  = raw.sl or raw.storyLineIndex or 1,
        totalPlayTime   = raw.pt or raw.totalPlayTime or 0,
        chapterCompleted = raw.cc or raw.chapterCompleted or {},
        sessionResults  = raw.sr or raw.sessionResults or {},
        savedAt         = raw.sa or raw.savedAt or 0,
        createdAt       = raw.ca or raw.createdAt or 0,
    }

    RunMigrations(data)
    return data
end

-- ============================================================================
-- 本地文件读写
-- ============================================================================

--- 写入本地 JSON 文件
---@param filename string
---@param data table
local function WriteLocalFile(filename, data)
    local ok, jsonStr = pcall(cjson.encode, data)
    if not ok then
        print("[Save] 本地序列化失败: " .. tostring(jsonStr))
        return false
    end

    local file = File(filename, FILE_WRITE)
    if file:IsOpen() then
        file:WriteString(jsonStr)
        file:Close()
        return true
    else
        print("[Save] 本地文件写入失败: " .. filename)
        return false
    end
end

--- 读取本地 JSON 文件
---@param filename string
---@return table|nil
local function ReadLocalFile(filename)
    if not fileSystem:FileExists(filename) then
        return nil
    end

    local file = File(filename, FILE_READ)
    if not file:IsOpen() then
        return nil
    end

    local str = file:ReadString()
    file:Close()

    local ok, data = pcall(cjson.decode, str)
    if ok and type(data) == "table" then
        return data
    else
        print("[Save] 本地文件解析失败: " .. filename)
        return nil
    end
end

-- ============================================================================
-- 槽位 ID ↔ Key 映射
-- ============================================================================

--- 获取云端 key
---@param slotId string "auto" / "1"-"6"
---@return string
local function GetCloudKey(slotId)
    return CLOUD_SLOT_PREFIX .. slotId
end

--- 获取本地文件名
---@param slotId string
---@return string
local function GetLocalFile(slotId)
    return LOCAL_SLOT_PREFIX .. slotId .. ".json"
end

-- ============================================================================
-- 构建槽位摘要（用于存档选择界面快速展示）
-- ============================================================================

--- 根据存档数据生成摘要信息
---@param data table 完整存档数据
---@param Config table 游戏配置（用于获取章节名等）
---@return table
function SaveSystem.BuildSlotSummary(data, Config)
    local chapterName = ""
    local sessionName = ""
    local allComplete = false

    if Config and Config.CHAPTERS then
        -- 检查是否全部通关
        local cc = data.chapterCompleted
        if cc then
            allComplete = true
            for i = 1, #Config.CHAPTERS do
                if not cc[i] then allComplete = false; break end
            end
        end

        if allComplete then
            chapterName = "全部通关"
            sessionName = ""
        else
            local ch = Config.CHAPTERS[data.chapter or 1]
            if ch then
                chapterName = ch.title or ""
                if data.isFinale then
                    sessionName = "终幕"
                else
                    local ss = ch.sessions and ch.sessions[data.session or 1]
                    if ss then
                        sessionName = ss.title or ("疗程 " .. (data.session or 1))
                    end
                end
            end
        end
    end

    local now = 0
    pcall(function() now = os.time() end)

    return {
        chapter = data.chapter or 1,
        session = data.session or 1,
        isFinale = data.isFinale or false,
        allComplete = allComplete,
        chapterName = chapterName,
        sessionName = sessionName,
        storyPhase = data.storyPhase or "before",
        totalPlayTime = data.totalPlayTime or 0,
        savedAt = data.savedAt or now,
    }
end

-- ============================================================================
-- 核心 API
-- ============================================================================

--- 初始化存档系统（启动时调用一次）
--- 优先从云端加载，失败则本地兜底
---@param onReady function(hasExistingSave: boolean)
function SaveSystem.Init(onReady)
    onInitReady_ = onReady
    loaded_ = false
    dirty_ = false
    dirtyTimer_ = 0
    autoSaveTimer_ = 0
    totalPlayTime_ = 0

    print("[Save] 初始化存档系统...")

    -- 尝试从云端读取 meta
    if clientCloud then
        clientCloud:BatchGet()
            :Key(CLOUD_META_KEY)
            :Key(GetCloudKey("auto"))
            :Fetch({
                ok = function(values, iscores)
                    print("[Save] 云端读取成功")

                    -- 恢复 meta
                    if values[CLOUD_META_KEY] then
                        meta_ = values[CLOUD_META_KEY]
                        if type(meta_) ~= "table" then meta_ = CreateDefaultMeta() end
                    else
                        meta_ = CreateDefaultMeta()
                    end

                    -- 恢复自动存档到本地缓存
                    if values[GetCloudKey("auto")] then
                        local raw = values[GetCloudKey("auto")]
                        if type(raw) == "table" then
                            activeData_ = Deserialize(raw)
                            activeSlotId_ = "auto"
                            -- 同步写入本地缓存
                            WriteLocalFile(GetLocalFile("auto"), Serialize(activeData_))
                            WriteLocalFile(LOCAL_META_FILE, meta_)
                        end
                    end

                    loaded_ = true
                    local hasExisting = (activeData_ ~= nil)
                    if onReady then onReady(hasExisting) end
                end,
                error = function(code, reason)
                    print("[Save] 云端读取失败: " .. tostring(reason) .. "，尝试本地")
                    SaveSystem._FallbackToLocal()
                end,
                timeout = function()
                    print("[Save] 云端读取超时，尝试本地")
                    SaveSystem._FallbackToLocal()
                end,
            })
    else
        -- 没有 clientCloud（纯本地开发环境）
        print("[Save] 无云端，使用纯本地模式")
        SaveSystem._FallbackToLocal()
    end
end

--- 本地兜底加载
function SaveSystem._FallbackToLocal()
    meta_ = ReadLocalFile(LOCAL_META_FILE) or CreateDefaultMeta()

    local localAuto = ReadLocalFile(GetLocalFile("auto"))
    if localAuto then
        activeData_ = Deserialize(localAuto)
        activeSlotId_ = "auto"
    else
        activeData_ = nil
        activeSlotId_ = nil
    end

    loaded_ = true
    local hasExisting = (activeData_ ~= nil)
    if onInitReady_ then onInitReady_(hasExisting) end
end

--- 每帧调用
---@param dt number
function SaveSystem.Update(dt)
    if not loaded_ then return end

    -- 累计游戏时长
    totalPlayTime_ = totalPlayTime_ + dt
    if activeData_ then
        activeData_.totalPlayTime = (activeData_.totalPlayTime or 0) + dt
    end

    -- 存档保护模式下跳过所有写操作
    if protected_ then return end

    -- 防抖保存
    if dirty_ then
        dirtyTimer_ = dirtyTimer_ + dt
        if dirtyTimer_ >= DIRTY_DELAY then
            SaveSystem.Save()
        end
    end

    -- 定时自动存档
    autoSaveTimer_ = autoSaveTimer_ + dt
    if autoSaveTimer_ >= AUTO_SAVE_INTERVAL then
        autoSaveTimer_ = 0
        if activeData_ then
            SaveSystem.AutoSave()
        end
    end
end

--- 标记数据已变更（延迟合并保存）
function SaveSystem.MarkDirty()
    if protected_ then return end
    dirty_ = true
    dirtyTimer_ = 0
end

--- 常规保存（写入当前活跃槽位）
function SaveSystem.Save()
    if protected_ then return end
    if not activeData_ then return end

    dirty_ = false
    dirtyTimer_ = 0

    local now = 0
    pcall(function() now = os.time() end)
    activeData_.savedAt = now

    local slotId = activeSlotId_ or "auto"
    local serialized = Serialize(activeData_)

    -- 1. 写本地（同步，快）
    WriteLocalFile(GetLocalFile(slotId), serialized)

    -- 2. 写云端（异步）
    if clientCloud then
        clientCloud:BatchSet()
            :Set(GetCloudKey(slotId), serialized)
            :Set(CLOUD_META_KEY, meta_)
            :Save("存档", {
                ok = function()
                    print("[Save] 云端保存成功: " .. slotId)
                end,
                error = function(code, reason)
                    print("[Save] 云端保存失败: " .. tostring(reason))
                end,
            })
    end
end

--- 立即保存（关键节点/退出时调用，不走防抖）
---@param onComplete function|nil
function SaveSystem.SaveNow(onComplete)
    if protected_ then
        if onComplete then onComplete(false) end
        return
    end
    if not activeData_ then
        if onComplete then onComplete(false) end
        return
    end

    dirty_ = false
    dirtyTimer_ = 0

    local now = 0
    pcall(function() now = os.time() end)
    activeData_.savedAt = now

    local slotId = activeSlotId_ or "auto"
    local serialized = Serialize(activeData_)

    -- 写本地
    WriteLocalFile(GetLocalFile(slotId), serialized)
    WriteLocalFile(LOCAL_META_FILE, meta_)

    -- 写云端
    if clientCloud then
        clientCloud:BatchSet()
            :Set(GetCloudKey(slotId), serialized)
            :Set(CLOUD_META_KEY, meta_)
            :Save("存档", {
                ok = function()
                    print("[Save] 立即保存成功: " .. slotId)
                    if onComplete then onComplete(true) end
                end,
                error = function(code, reason)
                    print("[Save] 立即保存失败(已有本地): " .. tostring(reason))
                    if onComplete then onComplete(true) end  -- 本地已保存，视为成功
                end,
            })
    else
        if onComplete then onComplete(true) end
    end
end

--- 自动存档（写入 auto 槽位 + 更新 meta）
---@param Config table|nil 游戏配置（可选，用于构建摘要）
function SaveSystem.AutoSave(Config)
    if protected_ then return end
    if not activeData_ then return end

    local now = 0
    pcall(function() now = os.time() end)
    activeData_.savedAt = now

    local serialized = Serialize(activeData_)

    -- 更新 meta 中 auto 槽的摘要
    if not meta_ then meta_ = CreateDefaultMeta() end
    meta_.slots = meta_.slots or {}
    meta_.slots["auto"] = SaveSystem.BuildSlotSummary(activeData_, Config)

    -- 写本地
    WriteLocalFile(GetLocalFile("auto"), serialized)
    WriteLocalFile(LOCAL_META_FILE, meta_)

    -- 写云端
    if clientCloud then
        clientCloud:BatchSet()
            :Set(GetCloudKey("auto"), serialized)
            :Set(CLOUD_META_KEY, meta_)
            :Save("自动存档", {
                ok = function() end,
                error = function(code, reason)
                    print("[Save] 自动存档云端失败: " .. tostring(reason))
                end,
            })
    end

    print("[Save] 自动存档完成")
end

--- 手动保存到指定槽位
---@param slotId string "1"-"6"
---@param Config table|nil 游戏配置
---@param onComplete function|nil
function SaveSystem.SaveToSlot(slotId, Config, onComplete)
    if not activeData_ then
        if onComplete then onComplete(false) end
        return
    end

    local slotNum = tonumber(slotId)
    if not slotNum or slotNum < 1 or slotNum > MAX_MANUAL_SLOTS then
        print("[Save] 无效槽位: " .. tostring(slotId))
        if onComplete then onComplete(false) end
        return
    end

    local now = 0
    pcall(function() now = os.time() end)
    activeData_.savedAt = now

    local serialized = Serialize(activeData_)

    -- 更新 meta
    if not meta_ then meta_ = CreateDefaultMeta() end
    meta_.slots = meta_.slots or {}
    meta_.slots[tostring(slotId)] = SaveSystem.BuildSlotSummary(activeData_, Config)

    -- 写本地
    WriteLocalFile(GetLocalFile(tostring(slotId)), serialized)
    WriteLocalFile(LOCAL_META_FILE, meta_)

    -- 写云端
    if clientCloud then
        clientCloud:BatchSet()
            :Set(GetCloudKey(tostring(slotId)), serialized)
            :Set(CLOUD_META_KEY, meta_)
            :Save("手动存档 #" .. slotId, {
                ok = function()
                    print("[Save] 手动存档成功: 槽位 " .. slotId)
                    if onComplete then onComplete(true) end
                end,
                error = function(code, reason)
                    print("[Save] 手动存档云端失败: " .. tostring(reason))
                    if onComplete then onComplete(true) end  -- 本地已保存
                end,
            })
    else
        if onComplete then onComplete(true) end
    end
end

--- 从指定槽位加载存档
---@param slotId string "auto" / "1"-"6"
---@param onComplete function(success: boolean, data: table|nil)
function SaveSystem.LoadSlot(slotId, onComplete)
    print("[Save] 加载槽位: " .. tostring(slotId))

    local function applyData(raw)
        activeData_ = Deserialize(raw)
        activeSlotId_ = "auto"  -- 加载后活跃槽位回到 auto（避免手动槽被后续自动存档覆盖）
        print("[Save] 加载成功: Ch" .. activeData_.chapter .. " S" .. activeData_.session)
        if onComplete then onComplete(true, activeData_) end
    end

    -- 优先云端
    if clientCloud then
        clientCloud:Get(GetCloudKey(tostring(slotId)), {
            ok = function(values, iscores)
                local raw = values[GetCloudKey(tostring(slotId))]
                if raw and type(raw) == "table" then
                    applyData(raw)
                    -- 同步到本地缓存
                    WriteLocalFile(GetLocalFile(tostring(slotId)), Serialize(activeData_))
                else
                    -- 云端无数据，尝试本地
                    local localData = ReadLocalFile(GetLocalFile(tostring(slotId)))
                    if localData then
                        applyData(localData)
                    else
                        if onComplete then onComplete(false, nil) end
                    end
                end
            end,
            error = function(code, reason)
                print("[Save] 云端加载失败: " .. tostring(reason) .. "，尝试本地")
                local localData = ReadLocalFile(GetLocalFile(tostring(slotId)))
                if localData then
                    applyData(localData)
                else
                    if onComplete then onComplete(false, nil) end
                end
            end,
        })
    else
        local localData = ReadLocalFile(GetLocalFile(tostring(slotId)))
        if localData then
            applyData(localData)
        else
            if onComplete then onComplete(false, nil) end
        end
    end
end

--- 删除指定手动存档槽位
---@param slotId string "1"-"6"（不允许删除 auto）
---@param onComplete function|nil
function SaveSystem.DeleteSlot(slotId, onComplete)
    if slotId == "auto" then
        print("[Save] 不允许删除自动存档")
        if onComplete then onComplete(false) end
        return
    end

    -- 从 meta 移除
    if meta_ and meta_.slots then
        meta_.slots[tostring(slotId)] = nil
    end

    -- 云端删除 + 更新 meta
    if clientCloud then
        clientCloud:BatchSet()
            :Delete(GetCloudKey(tostring(slotId)))
            :Set(CLOUD_META_KEY, meta_)
            :Save("删除存档 #" .. slotId, {
                ok = function()
                    print("[Save] 删除成功: 槽位 " .. slotId)
                    if onComplete then onComplete(true) end
                end,
                error = function(code, reason)
                    print("[Save] 删除云端失败: " .. tostring(reason))
                    if onComplete then onComplete(true) end
                end,
            })
    else
        if onComplete then onComplete(true) end
    end

    -- 本地也清除（写空）
    -- 注：fileSystem 无 remove，写空文件标记
    WriteLocalFile(GetLocalFile(tostring(slotId)), {})
    WriteLocalFile(LOCAL_META_FILE, meta_)
end

--- 开始新游戏（重置存档为初始状态）
function SaveSystem.NewGame()
    activeData_ = CreateDefaultSaveData()
    activeSlotId_ = "auto"
    dirty_ = false
    dirtyTimer_ = 0
    autoSaveTimer_ = 0
    print("[Save] 新游戏开始")
end

--- 获取所有槽位的元数据（用于存档选择界面）
---@param onComplete function(meta: table)
function SaveSystem.FetchAllSlotMeta(onComplete)
    if not meta_ then meta_ = CreateDefaultMeta() end

    -- 如果云端可用，刷新一次 meta
    if clientCloud then
        clientCloud:Get(CLOUD_META_KEY, {
            ok = function(values, iscores)
                if values[CLOUD_META_KEY] and type(values[CLOUD_META_KEY]) == "table" then
                    meta_ = values[CLOUD_META_KEY]
                    WriteLocalFile(LOCAL_META_FILE, meta_)
                end
                if onComplete then onComplete(meta_) end
            end,
            error = function()
                if onComplete then onComplete(meta_) end
            end,
        })
    else
        if onComplete then onComplete(meta_) end
    end
end

-- ============================================================================
-- 便捷接口（供 main.lua 使用）
-- ============================================================================

--- 获取当前活跃存档数据（运行时内存）
---@return table|nil
function SaveSystem.GetData()
    return activeData_
end

--- 是否已完成初始化加载
---@return boolean
function SaveSystem.IsLoaded()
    return loaded_
end

--- 是否有活跃存档
---@return boolean
function SaveSystem.HasSave()
    return activeData_ ~= nil
end

--- 开启/关闭存档保护（特殊模式：剧情回顾/Dev跳关/回访时冻结存档）
---@param v boolean
function SaveSystem.SetProtected(v)
    protected_ = v
    print("[Save] 存档保护" .. (v and "已开启" or "已关闭"))
end

--- 是否处于存档保护状态
---@return boolean
function SaveSystem.IsProtected()
    return protected_
end

--- 更新游戏进度到存档数据（由 main.lua 在关键节点调用）
---@param progress table { chapter, session, isFinale, storyPhase, storyLineIndex }
function SaveSystem.UpdateProgress(progress)
    if protected_ then return end
    if not activeData_ then
        activeData_ = CreateDefaultSaveData()
        activeSlotId_ = "auto"
    end

    if progress.chapter then activeData_.chapter = progress.chapter end
    if progress.session then activeData_.session = progress.session end
    if progress.isFinale ~= nil then activeData_.isFinale = progress.isFinale end
    if progress.storyPhase then activeData_.storyPhase = progress.storyPhase end
    if progress.storyLineIndex then activeData_.storyLineIndex = progress.storyLineIndex end
end

--- 标记章节完成
---@param chapterIndex number
function SaveSystem.MarkChapterCompleted(chapterIndex)
    if protected_ then return end
    if not activeData_ then return end
    activeData_.chapterCompleted = activeData_.chapterCompleted or {}
    activeData_.chapterCompleted[chapterIndex] = true
end

--- 获取元数据
---@return table
function SaveSystem.GetMeta()
    return meta_ or CreateDefaultMeta()
end

--- 对话行号存档间隔
---@return number
function SaveSystem.GetStoryLineSaveInterval()
    return STORY_LINE_SAVE_INTERVAL
end

return SaveSystem
