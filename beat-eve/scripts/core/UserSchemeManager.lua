-- ============================================================================
-- UserSchemeManager — 用户自定义画图机方案管理器
-- 独立模块，供 DMPanel 和 UIStyleLabTab 共享
--
-- 用法:
--   local USM = require("core.UserSchemeManager")
--   USM.save("我的紫色", paramsTable)       -- 保存/更新方案
--   local p = USM.get("我的紫色")           -- 获取方案参数（副本）
--   USM.delete("我的紫色")                  -- 删除方案
--   USM.rename("旧名", "新名")             -- 重命名
--   local names = USM.list()                -- 获取排序后的方案名列表
--   USM.copyFromPreset("紫对话框-暗", "紫对话框")  -- 从内置预设创建副本
--
-- 持久化: AppPreferencesDir/BeatEve/StyleLab/user_schemes_v1.json
--
-- v1.0 — 2026-03-09
-- ============================================================================

local cjson = cjson ---@diagnostic disable-line: undefined-global

local M = {}

local FILENAME = "user_schemes_v1.json"
local CLOUD_KEY_USM = "usm_cloud_v1"

---@type table<string, table>
local schemes_ = {}

-- ============================================================================
-- 持久化（本地文件 + clientScore 云备份 + F12 日志三重保障）
-- ============================================================================
---@return string|nil
local function getPath()
    if not fileSystem then return nil end
    return FILENAME
end

--- 云端备份：将 schemes_ 写入 clientScore
local function cloudBackup()
    if not clientScore then return end
    local hasData = false
    for _ in pairs(schemes_) do hasData = true; break end
    local payload = hasData and schemes_ or {}
    clientScore:Set(CLOUD_KEY_USM, payload, {
        ok = function()
            print("[USM] 云端备份成功, 方案数: " .. M.count())
        end,
        error = function(code, reason)
            print("[USM] 云端备份失败: " .. tostring(reason))
        end,
    })
end

--- F12 日志导出：打印 JSON 到控制台
local function f12LogExport()
    local hasData = false
    for _ in pairs(schemes_) do hasData = true; break end
    if not hasData then return end
    local ok, jsonStr = pcall(cjson.encode, schemes_)
    if ok then
        print("[USM_BACKUP_START]")
        print(jsonStr)
        print("[USM_BACKUP_END]")
    end
end

local function persist()
    local path = getPath()
    if not path then return end
    local hasData = false
    for _ in pairs(schemes_) do hasData = true; break end
    if not hasData then
        if fileSystem:FileExists(path) then
            pcall(function() fileSystem:Delete(path) end)
        end
        cloudBackup()
        return
    end
    pcall(function()
        local jsonStr = cjson.encode(schemes_)
        local file = File.new(path, FILE_WRITE)
        if not file or not file:IsOpen() then return end
        file:WriteString(jsonStr)
        file:Close()
    end)
    -- 三重保障：云端备份 + F12 日志
    cloudBackup()
    f12LogExport()
end

local function loadFromDisk()
    local path = getPath()
    local localLoaded = false
    if path and fileSystem:FileExists(path) then
        local ok, result = pcall(function()
            local file = File.new(path, FILE_READ)
            if not file or not file:IsOpen() then return nil end
            local jsonStr = file:ReadString()
            file:Close()
            if not jsonStr or jsonStr == "" then return nil end
            return cjson.decode(jsonStr)
        end)
        if ok and type(result) == "table" then
            schemes_ = result
            localLoaded = true
            print("[USM] 本地加载成功, 方案数: " .. M.count())
        end
    end
    -- 本地为空 → 尝试云端恢复
    if not localLoaded then
        M._restoreFromCloud()
    end
end

--- 从云端恢复方案（启动时本地文件丢失时自动调用）
function M._restoreFromCloud()
    if not clientScore then return end
    clientScore:Get(CLOUD_KEY_USM, {
        ok = function(values)
            local cloudData = values[CLOUD_KEY_USM]
            if cloudData and type(cloudData) == "table" then
                local count = 0
                for _ in pairs(cloudData) do count = count + 1 end
                if count > 0 then
                    schemes_ = cloudData
                    print("[USM] 从云端恢复方案, 方案数: " .. count)
                    -- 恢复后写回本地
                    local path = getPath()
                    if path then
                        pcall(function()
                            local jsonStr = cjson.encode(schemes_)
                            local file = File.new(path, FILE_WRITE)
                            if file and file:IsOpen() then
                                file:WriteString(jsonStr)
                                file:Close()
                            end
                        end)
                    end
                else
                    print("[USM] 云端无备份数据")
                end
            else
                print("[USM] 云端无备份数据")
            end
        end,
        error = function(code, reason)
            print("[USM] 云端恢复失败: " .. tostring(reason))
        end,
    })
end

-- ============================================================================
-- API
-- ============================================================================

--- 获取方案参数（返回副本）
---@param name string
---@return table|nil
function M.get(name)
    local s = schemes_[name]
    if not s then return nil end
    local copy = {}
    for k, v in pairs(s) do copy[k] = v end
    return copy
end

--- 保存/更新方案（存储副本）
---@param name string
---@param params table 完整画图机参数
function M.save(name, params)
    local copy = {}
    for k, v in pairs(params) do copy[k] = v end
    schemes_[name] = copy
    persist()
end

--- 删除方案
---@param name string
function M.delete(name)
    schemes_[name] = nil
    persist()
end

--- 重命名方案
---@param oldName string
---@param newName string
---@return boolean
function M.rename(oldName, newName)
    if not schemes_[oldName] then return false end
    if schemes_[newName] then return false end -- 新名已存在
    schemes_[newName] = schemes_[oldName]
    schemes_[oldName] = nil
    persist()
    return true
end

--- 从内置预设创建副本
---@param newName string
---@param presetName string
---@return boolean
function M.copyFromPreset(newName, presetName)
    local DM = require("core.DrawingMachine")
    local p = DM.PRESETS[presetName]
    if not p then return false end
    -- 合并 DEFAULT_PARAMS + preset
    local full = {}
    for k, v in pairs(DM.DEFAULT_PARAMS) do full[k] = v end
    for k, v in pairs(p) do full[k] = v end
    schemes_[newName] = full
    persist()
    return true
end

--- 列出所有方案名（排序）
---@return string[]
function M.list()
    local names = {}
    for name in pairs(schemes_) do
        names[#names + 1] = name
    end
    table.sort(names)
    return names
end

--- 检查方案是否存在
---@param name string
---@return boolean
function M.exists(name)
    return schemes_[name] ~= nil
end

--- 获取方案总数
---@return number
function M.count()
    local n = 0
    for _ in pairs(schemes_) do n = n + 1 end
    return n
end

-- ============================================================================
-- 启动时加载 + 兼容旧格式迁移
-- ============================================================================

-- 从旧 StyleLab 格式迁移（如果旧文件存在但新文件不存在）
local function migrateFromOldFormat()
    if not fileSystem then return end
    local oldPath = "style_lab_presets_v2.json"
    local newPath = FILENAME
    if fileSystem:FileExists(oldPath) and not fileSystem:FileExists(newPath) then
        -- 旧文件存在但新文件不存在，迁移数据
        local mok, result = pcall(function()
            local file = File.new(oldPath, FILE_READ)
            if not file or not file:IsOpen() then return nil end
            local jsonStr = file:ReadString()
            file:Close()
            if not jsonStr or jsonStr == "" then return nil end
            return cjson.decode(jsonStr)
        end)
        if mok and type(result) == "table" then
            for name, params in pairs(result) do
                schemes_[name] = params
            end
            persist()
            print("[UserSchemeManager] 已从旧格式迁移 " .. M.count() .. " 个方案")
        end
    end
end

loadFromDisk()
if M.count() == 0 then
    migrateFromOldFormat()
end

return M
