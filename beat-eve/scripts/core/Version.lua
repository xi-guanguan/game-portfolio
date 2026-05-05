-- ============================================================================
-- Version - 游戏版本管理
-- 提供版本常量、版本编码、在线版本检测
-- ============================================================================

local Version = {}

--- 当前游戏版本 (更新时只改这里)
Version.GAME_VERSION = "3.5.0"

--- 将版本字符串编码为整数, 用于排行榜比较
--- "0.13.8" -> 0*10000 + 13*100 + 8 = 1308
---@param verStr string 版本字符串 "major.minor.patch"
---@return number
function Version.ToInt(verStr)
    local major, minor, patch = verStr:match("(%d+)%.(%d+)%.(%d+)")
    if not major then return 0 end
    return tonumber(major) * 10000 + tonumber(minor) * 100 + tonumber(patch)
end

--- 将版本整数解码为字符串
---@param verInt number
---@return string
function Version.FromInt(verInt)
    local major = math.floor(verInt / 10000)
    local minor = math.floor((verInt % 10000) / 100)
    local patch = verInt % 100
    return string.format("%.0f.%.0f.%.0f", major, minor, patch)
end

--- 检查是否有更新版本
--- 利用 clientScore 排行榜机制: 所有玩家写入自己的版本号,
--- 读取排行榜第1名即为全服最高版本
---@param callback function function(hasUpdate, latestVersion)
function Version.CheckForUpdate(callback)
    if not clientScore then
        if callback then callback(false, nil) end
        return
    end

    local myVersion = Version.ToInt(Version.GAME_VERSION)

    -- 先写入自己的版本到排行榜
    clientScore:SetInt("beat_eve_game_ver", myVersion, {
        ok = function()
            -- 然后读取全服最高版本
            clientScore:GetRankList("beat_eve_game_ver", 0, 1, {
                ok = function(data)
                    local topValue = data and #data > 0 and data[1].value
                    if topValue and topValue > myVersion then
                        local latestStr = Version.FromInt(data[1].value)
                        print("[Version] Update available: v" .. Version.GAME_VERSION .. " -> v" .. latestStr)
                        if callback then callback(true, latestStr) end
                    else
                        print("[Version] Up to date: v" .. Version.GAME_VERSION)
                        if callback then callback(false, nil) end
                    end
                end,
                error = function(code, reason)
                    print("[Version] GetRankList failed: " .. tostring(reason))
                    if callback then callback(false, nil) end
                end,
                timeout = function()
                    print("[Version] GetRankList timeout")
                    if callback then callback(false, nil) end
                end,
            })
        end,
        error = function(code, reason)
            print("[Version] SetInt failed: " .. tostring(reason))
            if callback then callback(false, nil) end
        end,
        timeout = function()
            print("[Version] SetInt timeout")
            if callback then callback(false, nil) end
        end,
    })
end

return Version

