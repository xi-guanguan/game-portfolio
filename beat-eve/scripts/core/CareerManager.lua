-- ============================================================================
-- CareerManager - 比赛生涯统计
-- 通过 clientScore API 持久化生涯数据
-- key: "beat_eve_career" 存储生涯统计
-- ============================================================================

local SaveMigration = require("core.SaveMigration")

local CareerManager = {}

local CAREER_KEY = "beat_eve_career"
local CURRENT_VERSION = 1
local loaded_ = false

-- 迁移函数表
local migrations = {
    -- [1] = function(data) ... end,  -- v1 -> v2
}

---@class CareerData
---@field totalRuns number 总比赛场次
---@field wins number 胜场
---@field losses number 败场 (淘汰)
---@field abandons number 弃赛场次
---@field bestLayer number 最远到达层数
---@field totalEnemiesDefeated number 总击败敌人数
---@field history CareerRunRecord[] 最近比赛记录 (保留最近20条)

---@class CareerRunRecord
---@field result string "win"|"loss"|"abandon"
---@field layer number 到达层数
---@field seed number 种子号
---@field enemiesDefeated number 击败敌人数
---@field skills number 获得技艺数
---@field relics number 获得乐器数
---@field timestamp number 时间戳

---@type CareerData
local data_ = nil

local MAX_HISTORY = 20

--- 获取默认空数据
---@return CareerData
local function DefaultData()
    return {
        totalRuns = 0,
        wins = 0,
        losses = 0,
        abandons = 0,
        bestLayer = 0,
        totalEnemiesDefeated = 0,
        history = {},
    }
end

--- 深拷贝 (简单版)
local function DeepCopy(orig)
    if type(orig) ~= "table" then return orig end
    local copy = {}
    for k, v in pairs(orig) do
        copy[k] = DeepCopy(v)
    end
    return copy
end

--- 加载生涯数据 (异步)
---@param callback function|nil function(success)
function CareerManager.Load(callback)
    if not clientScore then
        print("[CareerManager] clientScore not available")
        data_ = DefaultData()
        loaded_ = true
        if callback then callback(true) end
        return
    end

    clientScore:Get(CAREER_KEY, {
        ok = function(values)
            local raw = values[CAREER_KEY]
            if raw and type(raw) == "table" and raw.totalRuns then
                SaveMigration.Run(raw, CURRENT_VERSION, migrations, "Career")
                data_ = raw
                -- 确保所有字段存在 (兼容旧版本)
                data_.abandons = data_.abandons or 0
                data_.bestLayer = data_.bestLayer or 0
                data_.totalEnemiesDefeated = data_.totalEnemiesDefeated or 0
                data_.history = data_.history or {}
            else
                data_ = DefaultData()
            end
            loaded_ = true
            print("[CareerManager] Load OK, totalRuns=" .. data_.totalRuns)
            if callback then callback(true) end
        end,
        error = function(code, reason)
            print("[CareerManager] Load failed: " .. tostring(reason))
            data_ = DefaultData()
            loaded_ = true
            if callback then callback(false) end
        end,
    })
end

--- 保存生涯数据 (异步)
---@param callback function|nil function(success)
function CareerManager.Save(callback)
    if not data_ then
        if callback then callback(false) end
        return
    end

    if not clientScore then
        print("[CareerManager] clientScore not available, save skipped")
        if callback then callback(true) end
        return
    end

    data_._version = CURRENT_VERSION
    clientScore:Set(CAREER_KEY, data_, {
        ok = function()
            print("[CareerManager] Save OK")
            if callback then callback(true) end
        end,
        error = function(code, reason)
            print("[CareerManager] Save failed: " .. tostring(reason))
            if callback then callback(false) end
        end,
    })
end

--- 记录一次比赛结果
---@param result string "win"|"loss"|"abandon"
---@param details table { layer, seed, enemiesDefeated, skills, relics }
function CareerManager.RecordRun(result, details)
    if not data_ then data_ = DefaultData() end

    data_.totalRuns = data_.totalRuns + 1
    if result == "win" then
        data_.wins = data_.wins + 1
    elseif result == "loss" then
        data_.losses = data_.losses + 1
    elseif result == "abandon" then
        data_.abandons = data_.abandons + 1
    end

    local layer = (details and details.layer) or 0
    if layer > data_.bestLayer then
        data_.bestLayer = layer
    end

    local defeated = (details and details.enemiesDefeated) or 0
    data_.totalEnemiesDefeated = data_.totalEnemiesDefeated + defeated

    -- 添加历史记录
    local record = {
        result = result,
        layer = layer,
        seed = (details and details.seed) or 0,
        enemiesDefeated = defeated,
        skills = (details and details.skills) or 0,
        relics = (details and details.relics) or 0,
        timestamp = (function() local ok, t = pcall(os.time); return ok and t or 0 end)(),
    }

    table.insert(data_.history, 1, record)  -- 最新在前
    -- 限制历史长度
    while #data_.history > MAX_HISTORY do
        table.remove(data_.history)
    end

    print(string.format("[CareerManager] RecordRun: %s, layer=%.0f, total=%.0f",
        result, layer, data_.totalRuns))

    -- 自动保存
    CareerManager.Save()
end

--- 获取生涯数据 (只读副本)
---@return CareerData|nil
function CareerManager.GetData()
    if not data_ then return nil end
    return DeepCopy(data_)
end

--- 获取胜率
---@return number 0.0~1.0
function CareerManager.GetWinRate()
    if not data_ or data_.totalRuns == 0 then return 0 end
    return data_.wins / data_.totalRuns
end

--- 是否已加载
---@return boolean
function CareerManager.IsLoaded()
    return loaded_
end

return CareerManager

