-- ============================================================================
-- CodexUnlock - 图鉴解锁数据持久化
-- 通过 clientScore API 存储玩家历史获得过的技艺/乐器 ID
-- key: "beat_eve_codex"
-- ============================================================================

local SaveMigration = require("core.SaveMigration")

local CodexUnlock = {}

local CODEX_KEY = "beat_eve_codex"
local CURRENT_VERSION = 1
local loaded_ = false
local dirty_ = false

-- 迁移函数表: migrations[N] = function(data) 将 vN 迁移到 v(N+1)
local migrations = {
    -- 示例: 未来新增迁移时在这里添加
    -- [1] = function(data) ... end,  -- v1 -> v2
}

---@class CodexData
---@field skills table<string, boolean> 已解锁的技艺 ID
---@field instruments table<string, boolean> 已解锁的乐器 ID

---@type CodexData
local data_ = { skills = {}, instruments = {} }

--- 加载解锁数据 (异步)
---@param callback function|nil function(success)
function CodexUnlock.Load(callback)
    if not clientScore then
        print("[CodexUnlock] clientScore not available")
        loaded_ = true
        if callback then callback(true) end
        return
    end

    clientScore:Get(CODEX_KEY, {
        ok = function(values)
            local raw = values[CODEX_KEY]
            if raw and type(raw) == "table" then
                SaveMigration.Run(raw, CURRENT_VERSION, migrations, "Codex")
                data_.skills = raw.skills or {}
                data_.instruments = raw.instruments or {}
            end
            loaded_ = true
            local sc, ic = 0, 0
            for _ in pairs(data_.skills) do sc = sc + 1 end
            for _ in pairs(data_.instruments) do ic = ic + 1 end
            print("[CodexUnlock] Load OK, skills=" .. sc .. " instruments=" .. ic)
            if callback then callback(true) end
        end,
        error = function(code, reason)
            print("[CodexUnlock] Load failed: " .. tostring(reason))
            loaded_ = true
            if callback then callback(false) end
        end,
    })
end

--- 保存解锁数据 (异步，仅在有变更时)
---@param callback function|nil function(success)
function CodexUnlock.Save(callback)
    if not dirty_ then
        if callback then callback(true) end
        return
    end

    if not clientScore then
        print("[CodexUnlock] clientScore not available, save skipped")
        if callback then callback(true) end
        return
    end

    data_._version = CURRENT_VERSION
    clientScore:Set(CODEX_KEY, data_, {
        ok = function()
            dirty_ = false
            print("[CodexUnlock] Save OK")
            if callback then callback(true) end
        end,
        error = function(code, reason)
            print("[CodexUnlock] Save failed: " .. tostring(reason))
            if callback then callback(false) end
        end,
    })
end

--- 记录技艺解锁
---@param skillId string
function CodexUnlock.UnlockSkill(skillId)
    if not data_.skills[skillId] then
        data_.skills[skillId] = true
        dirty_ = true
    end
end

--- 记录乐器解锁
---@param instrumentId string
function CodexUnlock.UnlockInstrument(instrumentId)
    if not data_.instruments[instrumentId] then
        data_.instruments[instrumentId] = true
        dirty_ = true
    end
end

--- 检查技艺是否已解锁
---@param skillId string
---@return boolean
function CodexUnlock.IsSkillUnlocked(skillId)
    return data_.skills[skillId] == true
end

--- 检查乐器是否已解锁
---@param instrumentId string
---@return boolean
function CodexUnlock.IsInstrumentUnlocked(instrumentId)
    return data_.instruments[instrumentId] == true
end

--- 是否已加载
---@return boolean
function CodexUnlock.IsLoaded()
    return loaded_
end

--- 是否有未保存的变更
---@return boolean
function CodexUnlock.IsDirty()
    return dirty_
end

--- 获取解锁统计
---@return number skillCount, number instrumentCount
function CodexUnlock.GetCounts()
    local sc, ic = 0, 0
    for _ in pairs(data_.skills) do sc = sc + 1 end
    for _ in pairs(data_.instruments) do ic = ic + 1 end
    return sc, ic
end

return CodexUnlock

