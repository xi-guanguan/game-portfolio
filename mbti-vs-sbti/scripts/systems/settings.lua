-- ============================================================================
-- Settings — 用户设置持久化模块
-- 保存/加载 BGM/SFX 音量等偏好到本地文件
-- ============================================================================

local M = {}

local FILENAME = "user_settings.json"

local defaults_ = {
    bgmVolume = 100,  -- 0~100
    sfxVolume = 100,  -- 0~100
}

---@type table<string, any>
local current_ = {}

--- 加载设置（启动时调用一次）
function M.load()
    for k, v in pairs(defaults_) do current_[k] = v end
    if fileSystem:FileExists(FILENAME) then
        local file = File(FILENAME, FILE_READ)
        if file:IsOpen() then
            local raw = file:ReadString()
            file:Close()
            local ok, data = pcall(cjson.decode, raw)
            if ok and type(data) == "table" then
                for k in pairs(defaults_) do
                    if data[k] ~= nil then current_[k] = data[k] end
                end
            end
        end
    end
    print(string.format("[Settings] Loaded: bgm=%d, sfx=%d", current_.bgmVolume, current_.sfxVolume))
    return current_
end

--- 保存设置
function M.save()
    local file = File(FILENAME, FILE_WRITE)
    if file:IsOpen() then
        file:WriteString(cjson.encode(current_))
        file:Close()
    end
end

---@param key string
---@return any
function M.get(key)
    return current_[key]
end

---@param key string
---@param val any
function M.set(key, val)
    current_[key] = val
end

return M
