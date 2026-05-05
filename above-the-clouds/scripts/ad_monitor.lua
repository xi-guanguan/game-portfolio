---@diagnostic disable: undefined-global
-- ============================================================================
-- 广告监测云端上传模块 (Ad Monitor Cloud Upload)
-- 每次广告交互后将统计数据上传至 clientCloud iscores
-- 生涯维度：5 个 key (Add 原子递增)
-- 周循环维度：7 个 key (SetInt 打包整数, 每周自动覆盖)
-- ============================================================================

local AdMonitor = {}

-- ── 常量 ──
local UTC8_OFFSET = 8 * 3600  -- UTC+8 偏移秒数

-- 生涯 key 前缀
local LIFETIME_KEYS = {
    click  = "adm_click",
    ok     = "adm_ok",
    free   = "adm_free",
    skip   = "adm_skip",
    rescue = "adm_rescue",
}

-- 打包 bit 偏移（每维度 6 bits，max 63，5×6=30 bits 安全在 32-bit 内）
local PACK_BITS = 6
local PACK_MASK = (1 << PACK_BITS) - 1  -- 0x3F

local PACK_SHIFT = {
    click  = 0,
    ok     = 6,
    free   = 12,
    skip   = 18,
    rescue = 24,
}

-- ── 状态 ──
local initialized = false
local daySlot = 1           -- 1=周一 ~ 7=周日
local localCounters = {     -- 当日本地计数器
    click  = 0,
    ok     = 0,
    free   = 0,
    skip   = 0,
    rescue = 0,
}

-- ============================================================================
-- 工具函数
-- ============================================================================

--- 获取 UTC+8 星期几 (1=周一, 7=周日)
---@return integer
local function getDaySlot()
    local utc8_time = os.time() + UTC8_OFFSET
    local wday = os.date("!*t", utc8_time).wday  -- 1=Sunday, 2=Monday, ...
    -- 转换: Sunday(1)->7, Monday(2)->1, ..., Saturday(7)->6
    return wday == 1 and 7 or (wday - 1)
end

--- 打包 5 个维度到一个 30-bit 整数（安全在 32-bit signed int 范围内）
---@return integer
local function packWeekly(click, ok, free, skip, rescue)
    return (click  & PACK_MASK)
         | ((ok     & PACK_MASK) << 6)
         | ((free   & PACK_MASK) << 12)
         | ((skip   & PACK_MASK) << 18)
         | ((rescue & PACK_MASK) << 24)
end

--- 解包 30-bit 整数为 5 个维度
---@param packed integer
---@return integer click, integer ok, integer free, integer skip, integer rescue
function AdMonitor.UnpackWeekly(packed)
    if not packed or packed == 0 then return 0, 0, 0, 0, 0 end
    local click  = packed & PACK_MASK
    local ok     = (packed >> 6) & PACK_MASK
    local free   = (packed >> 12) & PACK_MASK
    local skip   = (packed >> 18) & PACK_MASK
    local rescue = (packed >> 24) & PACK_MASK
    return click, ok, free, skip, rescue
end

-- ============================================================================
-- 初始化
-- ============================================================================

function AdMonitor.Init()
    if not clientCloud then
        print("[AdMonitor] No clientCloud, disabled")
        return
    end

    daySlot = getDaySlot()
    print("[AdMonitor] Init, daySlot=" .. daySlot .. " (1=Mon, 7=Sun)")

    -- 从云端读取当日 weekly key，恢复本地计数器
    local weekKey = "adm_w" .. daySlot
    clientCloud:Get(weekKey, {
        ok = function(values, iscores)
            local packed = iscores and iscores[weekKey] or 0
            if packed and packed ~= 0 then
                localCounters.click, localCounters.ok,
                localCounters.free, localCounters.skip,
                localCounters.rescue = AdMonitor.UnpackWeekly(packed)
                print("[AdMonitor] Restored counters: click=" .. localCounters.click
                    .. " ok=" .. localCounters.ok
                    .. " free=" .. localCounters.free
                    .. " skip=" .. localCounters.skip
                    .. " rescue=" .. localCounters.rescue)
            end
            initialized = true
        end,
        error = function(code, msg)
            print("[AdMonitor] Init read error: " .. tostring(code) .. " " .. tostring(msg))
            initialized = true  -- 仍标记初始化完成，允许写入
        end
    })
end

-- ============================================================================
-- 记录 API
-- ============================================================================

--- 记录一次广告行为并上传至云端
---@param action string "click" | "ok" | "free" | "skip" | "rescue"
function AdMonitor.Record(action)
    if not clientCloud then return end
    if not LIFETIME_KEYS[action] then
        print("[AdMonitor] Unknown action: " .. tostring(action))
        return
    end

    -- 跨天检测
    local newSlot = getDaySlot()
    if newSlot ~= daySlot then
        print("[AdMonitor] Day changed: " .. daySlot .. " -> " .. newSlot)
        daySlot = newSlot
        localCounters.click  = 0
        localCounters.ok     = 0
        localCounters.free   = 0
        localCounters.skip   = 0
        localCounters.rescue = 0
    end

    -- 1) 生涯：原子递增（维度 key + 汇总 key）
    clientCloud:Add(LIFETIME_KEYS[action], 1, {
        error = function(code, msg)
            print("[AdMonitor] Add error (" .. action .. "): " .. tostring(code))
        end
    })
    clientCloud:Add("adm_total", 1, {
        error = function(code, msg)
            print("[AdMonitor] Add error (adm_total): " .. tostring(code))
        end
    })

    -- 2) 周循环：更新本地计数器 -> repack -> SetInt
    localCounters[action] = (localCounters[action] or 0) + 1
    local packed = packWeekly(
        localCounters.click,
        localCounters.ok,
        localCounters.free,
        localCounters.skip,
        localCounters.rescue
    )
    local weekKey = "adm_w" .. daySlot
    clientCloud:SetInt(weekKey, packed, {
        error = function(code, msg)
            print("[AdMonitor] SetInt error (" .. weekKey .. "): " .. tostring(code))
        end
    })
end

return AdMonitor
