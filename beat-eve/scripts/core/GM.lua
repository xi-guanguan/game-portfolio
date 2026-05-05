-- ============================================================================
-- GM - GM 账号系统
-- 绑定 TapTap ID，仅 GM 账号可见开发者测试、资源管理库，图鉴全收集
-- ============================================================================

local GM = {}

local TAP_ID = "1193166727"

local cachedResult_ = nil

--- 检查当前用户是否为 GM 账号
---@return boolean
function GM.IsGM()
    if cachedResult_ ~= nil then
        return cachedResult_
    end
    -- lobby:GetMyUserId()
    local ok, result = pcall(function()
        ---@diagnostic disable-next-line: undefined-global
        return lobby:GetMyUserId()
    end)
    if ok and result then
        print("[GM] lobby:GetMyUserId() = '" .. tostring(result) .. "', TAP_ID = '" .. TAP_ID .. "', match = " .. tostring(tostring(result) == TAP_ID))
        cachedResult_ = (tostring(result) == TAP_ID)
        return cachedResult_
    else
        print("[GM] lobby:GetMyUserId() failed: ok=" .. tostring(ok) .. ", result=" .. tostring(result))
    end
    -- fallback: clientScore.userId
    local ok2, result2 = pcall(function()
        ---@diagnostic disable-next-line: undefined-global
        return clientScore and clientScore.userId
    end)
    if ok2 and result2 then
        print("[GM] clientScore.userId = '" .. tostring(result2) .. "', match = " .. tostring(tostring(result2) == TAP_ID))
        cachedResult_ = (tostring(result2) == TAP_ID)
        return cachedResult_
    else
        print("[GM] clientScore.userId failed: ok2=" .. tostring(ok2) .. ", result2=" .. tostring(result2))
    end
    -- 预览/开发环境无法获取用户 ID，默认允许
    print("[GM] No user ID source available, defaulting to GM=true (dev environment)")
    cachedResult_ = true
    return cachedResult_
end

return GM

