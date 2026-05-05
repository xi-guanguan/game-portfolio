---@diagnostic disable: undefined-global
-- ============================================================================
-- 广告崩溃恢复模块 (Ad Crash Recovery)
-- 实现"先写后播"策略：广告播放前写入待发奖励，回调后清除
-- 如果进程被杀，下次启动时检测到未领取的待发奖励 → 补发
-- ============================================================================

local AdRecovery = {}

-- ── 常量 ──
local CLOUD_KEY_PENDING    = "ad_pending_reward"   -- clientCloud values key
local PENDING_EXPIRE_SEC   = 600                   -- 待发奖励过期时间（10 分钟）
local PENDING_MIN_AGE_SEC  = 5                     -- 最短存活时间（秒）：低于此值视为刷奖励
local RECOVERED_THIS_LAUNCH = false                -- 本次启动是否已执行过恢复（防重复）

-- ── 状态 ──
AdRecovery.pendingType = nil   -- 当前挂起的广告类型: "dash" / "vote" / nil
AdRecovery.pendingData = nil   -- 附加数据（vote 需要 option）
AdRecovery.flushed     = false -- 云端是否已确认写入

-- ============================================================================
-- 写入待发奖励（广告播放前调用）
-- ============================================================================

--- 在 SDK 调用前写入待发奖励到云端
--- 如果云端写入成功则标记 flushed，但不阻塞广告播放
---@param adType string "dash" | "vote"
---@param data? table 附加数据，如 {option="a"}
function AdRecovery.WritePending(adType, data)
    AdRecovery.pendingType = adType
    AdRecovery.pendingData = data
    AdRecovery.flushed = false

    if not clientCloud then
        AdRecovery.flushed = true
        return
    end

    local payload = {
        type = adType,
        data = data or {},
        ts = os.time(),
        claimed = false,   -- 关键：用 false 而非 nil，防止 nil 删除 key
    }

    clientCloud:Set(CLOUD_KEY_PENDING, payload, {
        ok = function()
            AdRecovery.flushed = true
            print("[AdRecovery] Pending reward written: " .. adType)
        end,
        error = function(code, msg)
            -- 写入失败也不阻塞，最坏情况是崩溃时无法恢复（但 AdGuard 兜底仍有效）
            AdRecovery.flushed = true
            print("[AdRecovery] Write pending error: " .. tostring(code) .. " " .. tostring(msg))
        end
    })
end

-- ============================================================================
-- 清除待发奖励（广告回调到达后调用）
-- ============================================================================

--- 广告 SDK 回调到达后，标记奖励已领取
--- 用 claimed=true 覆盖，而非 nil 删除（Lua table[k]=nil 会丢 key）
function AdRecovery.ClearPending()
    AdRecovery.pendingType = nil
    AdRecovery.pendingData = nil

    if not clientCloud then return end

    clientCloud:Set(CLOUD_KEY_PENDING, { claimed = true }, {
        ok = function()
            print("[AdRecovery] Pending reward cleared")
        end,
        error = function(code, msg)
            print("[AdRecovery] Clear pending error: " .. tostring(code))
        end
    })
end

-- ============================================================================
-- 启动时恢复检查
-- ============================================================================

--- 启动时检查是否有未领取的待发奖励
--- 如果有且未过期 → 调用对应回调补发奖励
---@param callbacks table { dash = function(), vote = function(option) }
function AdRecovery.CheckOnStartup(callbacks)
    if RECOVERED_THIS_LAUNCH then return end
    if not clientCloud then return end

    clientCloud:Get(CLOUD_KEY_PENDING, {
        ok = function(value)
            if not value then return end
            if value.claimed == true then return end  -- 已领取
            if not value.type then return end
            if not value.ts then return end

            -- 时效检查
            local age = os.time() - value.ts
            -- 过期丢弃
            if age > PENDING_EXPIRE_SEC then
                print("[AdRecovery] Pending reward expired (" .. age .. "s), discarding")
                AdRecovery.ClearPending()
                return
            end
            -- 防刷：广告刚弹出就杀进程（<5秒），不补发
            if age < PENDING_MIN_AGE_SEC then
                print("[AdRecovery] Pending reward too fresh (" .. age .. "s < " .. PENDING_MIN_AGE_SEC .. "s), likely exploit, discarding")
                AdRecovery.ClearPending()
                return
            end

            -- 防重复：标记本次启动已恢复
            RECOVERED_THIS_LAUNCH = true

            -- 先清后发：先清除缓存，再发奖励（防止发放期间再次崩溃导致重复）
            AdRecovery.ClearPending()

            local adType = value.type
            local data = value.data or {}
            print("[AdRecovery] Recovering reward: type=" .. adType .. " age=" .. age .. "s")

            if adType == "dash" and callbacks.dash then
                callbacks.dash()
            elseif adType == "vote" and callbacks.vote then
                callbacks.vote(data.option)
            else
                print("[AdRecovery] Unknown pending type: " .. tostring(adType))
            end
        end,
        error = function(code, msg)
            print("[AdRecovery] Startup check error: " .. tostring(code))
        end
    })
end

return AdRecovery
