---@diagnostic disable: undefined-global
-- ============================================================================
-- checkin.lua — 7天累计签到系统
-- 设计：8天活动窗口内累计签到7天，奖励按累计天数递进
-- 持久化：clientCloud:Set (values) + 本地 File 双写
-- ============================================================================

-- cjson 由引擎全局注入，无需 require

local Checkin = {}

-- ============================================================================
-- 奖励表
-- ============================================================================
-- type: "dash" = 金刚冲刺(局外), "skin" = 云朵皮肤解锁
Checkin.REWARDS = {
    [1] = { type = "dash", count = 1, label = "金刚冲刺 ×1" },
    [2] = { type = "skin", skinId = 1, label = "紫云皮肤" },
    [3] = { type = "dash", count = 2, label = "金刚冲刺 ×2" },
    [4] = { type = "dash", count = 1, label = "金刚冲刺 ×1" },
    [5] = { type = "dash", count = 2, label = "金刚冲刺 ×2" },
    [6] = { type = "dash", count = 3, label = "金刚冲刺 ×3" },
    [7] = { type = "skin", skinId = 2, label = "青云皮肤" },
}

-- ============================================================================
-- 常量
-- ============================================================================
local CLOUD_KEY     = "checkin_data"
local LOCAL_FILE    = "checkin.json"
local WINDOW_DAYS   = 8     -- 活动窗口天数
local TOTAL_REWARDS = 7     -- 总奖励天数

-- ============================================================================
-- 状态
-- ============================================================================
Checkin.startDay     = 0       -- YYYYMMDD: 首次签到日期（活动窗口起点）
Checkin.signedBits   = 0       -- 位掩码: 第N天是否签到 (bit0=第1天, bit6=第7天, bit7=第8天)
Checkin.claimedBits  = 0       -- 位掩码: 第N个奖励是否已领 (bit0=奖励1, bit6=奖励7)
Checkin.loaded       = false   -- 云端数据是否加载完成
Checkin.panelOpen    = false   -- 签到面板是否打开
Checkin.showRedDot   = false   -- 是否显示红点提示（有未领取奖励）

-- 回调
Checkin.onDashReward = nil     -- function(count): 领取冲刺奖励时
Checkin.onSkinReward = nil     -- function(skinId): 领取皮肤奖励时

-- ── 加载重试 ──
local loadRetryCount = 0
local LOAD_MAX_RETRIES = 3
local LOAD_RETRY_DELAY = 2.0
local loadRetryTimer   = 0

-- ============================================================================
-- 日期工具
-- ============================================================================

--- 获取今日 YYYYMMDD 整数
---@return number
local function todayInt()
    return tonumber(os.date("%Y%m%d")) or 0
end

--- 计算两个 YYYYMMDD 日期之间的天数差 (b - a)
---@param a number YYYYMMDD
---@param b number YYYYMMDD
---@return number days
local function daysBetween(a, b)
    if a <= 0 or b <= 0 then return 0 end
    local ay = math.floor(a / 10000)
    local am = math.floor((a % 10000) / 100)
    local ad = a % 100
    local by = math.floor(b / 10000)
    local bm = math.floor((b % 10000) / 100)
    local bd = b % 100
    local ta = os.time({ year = ay, month = am, day = ad, hour = 12, min = 0, sec = 0 })
    local tb = os.time({ year = by, month = bm, day = bd, hour = 12, min = 0, sec = 0 })
    return math.floor((tb - ta) / 86400)
end

--- 获取当前签到天数（已签到的位数）
---@return number
function Checkin.GetSignedCount()
    local n = 0
    local bits = Checkin.signedBits
    while bits > 0 do
        n = n + (bits & 1)
        bits = bits >> 1
    end
    return n
end

--- 获取今天是活动窗口的第几天（1-8），超出返回 -1
---@return number dayIndex 1-based index in window, or -1 if expired/not started
function Checkin.GetWindowDayIndex()
    if Checkin.startDay <= 0 then return 0 end  -- 未开始
    local elapsed = daysBetween(Checkin.startDay, todayInt())
    if elapsed < 0 then return -1 end           -- 时间异常
    if elapsed >= WINDOW_DAYS then return -1 end -- 已过期
    return elapsed + 1  -- 1-based
end

--- 今天是否已签到
---@return boolean
function Checkin.IsSignedToday()
    local dayIdx = Checkin.GetWindowDayIndex()
    if dayIdx <= 0 then return true end  -- 未开始或已过期视为不可签
    return (Checkin.signedBits & (1 << (dayIdx - 1))) ~= 0
end

--- 活动是否已过期
---@return boolean
function Checkin.IsExpired()
    if Checkin.startDay <= 0 then return false end  -- 未开始不算过期
    return Checkin.GetWindowDayIndex() == -1
end

--- 是否所有奖励已领完
---@return boolean
function Checkin.IsAllClaimed()
    return Checkin.claimedBits == ((1 << TOTAL_REWARDS) - 1)
end

--- 检查第 rewardIdx 个奖励是否已领取 (1-based)
---@param rewardIdx number 1-7
---@return boolean
function Checkin.IsClaimed(rewardIdx)
    return (Checkin.claimedBits & (1 << (rewardIdx - 1))) ~= 0
end

--- 检查第 rewardIdx 个奖励是否可领取（已签到天数 >= rewardIdx 且未领）
---@param rewardIdx number 1-7
---@return boolean
function Checkin.CanClaim(rewardIdx)
    if Checkin.IsClaimed(rewardIdx) then return false end
    return Checkin.GetSignedCount() >= rewardIdx
end

--- 检查是否有任何可领取的奖励（用于红点显示）
---@return boolean
function Checkin.HasClaimable()
    local signed = Checkin.GetSignedCount()
    for i = 1, TOTAL_REWARDS do
        if signed >= i and not Checkin.IsClaimed(i) then
            return true
        end
    end
    return false
end

--- 检查今天是否可签到（未签且活动窗口内，或首次签到）
---@return boolean
function Checkin.CanSignToday()
    -- 首次签到（startDay==0）也算可签
    if Checkin.startDay <= 0 then return true end
    local dayIdx = Checkin.GetWindowDayIndex()
    if dayIdx <= 0 then return false end
    return not Checkin.IsSignedToday()
end

-- ============================================================================
-- 核心操作
-- ============================================================================

--- 执行签到（今天）
---@return boolean success
function Checkin.SignToday()
    local dayIdx = Checkin.GetWindowDayIndex()

    -- 首次签到：初始化活动窗口
    if Checkin.startDay <= 0 then
        Checkin.startDay = todayInt()
        dayIdx = 1
        print("[Checkin] First sign-in, window starts: " .. Checkin.startDay)
    end

    if dayIdx <= 0 then
        print("[Checkin] Cannot sign: expired or invalid")
        return false
    end

    if Checkin.IsSignedToday() then
        print("[Checkin] Already signed today (day " .. dayIdx .. ")")
        return false
    end

    -- 标记签到
    Checkin.signedBits = Checkin.signedBits | (1 << (dayIdx - 1))
    local signedCount = Checkin.GetSignedCount()
    print("[Checkin] Signed day " .. dayIdx .. " of window, total signed=" .. signedCount)

    -- 持久化
    Checkin._Save()

    -- 更新红点
    Checkin.showRedDot = Checkin.HasClaimable()

    return true
end

--- 领取第 rewardIdx 个奖励 (1-based)
---@param rewardIdx number 1-7
---@return boolean success
---@return string|nil msg 结果消息
function Checkin.ClaimReward(rewardIdx)
    if rewardIdx < 1 or rewardIdx > TOTAL_REWARDS then
        return false, "无效奖励"
    end

    if not Checkin.CanClaim(rewardIdx) then
        if Checkin.IsClaimed(rewardIdx) then
            return false, "已领取"
        end
        return false, "签到天数不足"
    end

    -- 标记领取
    Checkin.claimedBits = Checkin.claimedBits | (1 << (rewardIdx - 1))

    local reward = Checkin.REWARDS[rewardIdx]
    if reward then
        if reward.type == "dash" and Checkin.onDashReward then
            Checkin.onDashReward(reward.count)
            print("[Checkin] Claimed reward " .. rewardIdx .. ": " .. reward.label)
        elseif reward.type == "skin" and Checkin.onSkinReward then
            Checkin.onSkinReward(reward.skinId)
            print("[Checkin] Claimed reward " .. rewardIdx .. ": " .. reward.label)
        end
    end

    -- 持久化
    Checkin._Save()

    -- 更新红点
    Checkin.showRedDot = Checkin.HasClaimable()

    return true, reward and reward.label or "未知奖励"
end

-- ============================================================================
-- 持久化
-- ============================================================================

--- 序列化当前状态
---@return table
function Checkin._Serialize()
    return {
        startDay    = Checkin.startDay,
        signedBits  = Checkin.signedBits,
        claimedBits = Checkin.claimedBits,
    }
end

--- 从数据还原状态
---@param data table
function Checkin._Deserialize(data)
    if type(data) ~= "table" then return end
    Checkin.startDay    = data.startDay or 0
    Checkin.signedBits  = data.signedBits or 0
    Checkin.claimedBits = data.claimedBits or 0
end

--- 保存到 cloud + local
function Checkin._Save()
    local data = Checkin._Serialize()

    -- 1. 本地文件
    local ok1, err1 = pcall(function()
        local f = File(LOCAL_FILE, FILE_WRITE)
        if f:IsOpen() then
            f:WriteString(cjson.encode(data))
            f:Close()
        end
    end)
    if not ok1 then print("[Checkin] Local save error: " .. tostring(err1)) end

    -- 2. 云端
    if clientCloud then
        clientCloud:Set(CLOUD_KEY, data, {
            ok = function()
                print("[Checkin] Cloud saved: signed=" .. Checkin.GetSignedCount()
                    .. " claimed=" .. Checkin.claimedBits)
            end,
            error = function(code, msg)
                print("[Checkin] Cloud save error: " .. tostring(code) .. " " .. tostring(msg))
            end
        })
    end
end

--- 加载本地文件（同步）
---@return table|nil
function Checkin._LoadLocal()
    if not fileSystem:FileExists(LOCAL_FILE) then return nil end
    local ok, result = pcall(function()
        local f = File(LOCAL_FILE, FILE_READ)
        if f:IsOpen() then
            local str = f:ReadString()
            f:Close()
            local ok2, data = pcall(cjson.decode, str)
            if ok2 and type(data) == "table" then return data end
        end
        return nil
    end)
    if ok then return result end
    return nil
end

--- 从 clientCloud 加载（异步，带重试）
function Checkin.LoadFromCloud()
    -- 先加载本地
    local localData = Checkin._LoadLocal()
    if localData then
        Checkin._Deserialize(localData)
        print("[Checkin] Local loaded: startDay=" .. Checkin.startDay
            .. " signed=" .. Checkin.GetSignedCount()
            .. " claimed=" .. Checkin.claimedBits)
    end

    if not clientCloud then
        Checkin.loaded = true
        Checkin.showRedDot = Checkin.HasClaimable() or Checkin.CanSignToday()
        print("[Checkin] No clientCloud, using local data")
        return
    end

    clientCloud:Get(CLOUD_KEY, {
        ok = function(values, iscores)
            loadRetryCount = 0
            local cloudData = values and values[CLOUD_KEY]
            if cloudData and type(cloudData) == "table" then
                -- 云端数据优先：取更大的 signedBits/claimedBits（合并本地和云端）
                local mergedSigned  = (Checkin.signedBits or 0) | (cloudData.signedBits or 0)
                local mergedClaimed = (Checkin.claimedBits or 0) | (cloudData.claimedBits or 0)

                -- startDay: 取最早的（非零的）
                local cloudStart = cloudData.startDay or 0
                local localStart = Checkin.startDay or 0
                if cloudStart > 0 and localStart > 0 then
                    Checkin.startDay = math.min(cloudStart, localStart)
                elseif cloudStart > 0 then
                    Checkin.startDay = cloudStart
                end
                -- localStart > 0 的情况已由初始化覆盖

                Checkin.signedBits  = mergedSigned
                Checkin.claimedBits = mergedClaimed

                print("[Checkin] Cloud loaded & merged: startDay=" .. Checkin.startDay
                    .. " signed=" .. Checkin.GetSignedCount()
                    .. " claimed=" .. Checkin.claimedBits)

                -- 合并后回写（确保双端一致）
                Checkin._Save()
            end

            Checkin.loaded = true
            Checkin.showRedDot = Checkin.HasClaimable() or Checkin.CanSignToday()
        end,
        error = function(code, msg)
            print("[Checkin] Cloud load error: " .. tostring(code) .. " " .. tostring(msg))
            loadRetryCount = loadRetryCount + 1
            if loadRetryCount <= LOAD_MAX_RETRIES then
                loadRetryTimer = LOAD_RETRY_DELAY
                print("[Checkin] Will retry in " .. LOAD_RETRY_DELAY .. "s ("
                    .. loadRetryCount .. "/" .. LOAD_MAX_RETRIES .. ")")
            else
                print("[Checkin] Load retries exhausted, using local data")
                Checkin.loaded = true
                Checkin.showRedDot = Checkin.HasClaimable() or Checkin.CanSignToday()
            end
        end
    })
end

--- 在 HandleUpdate 中调用，驱动加载重试
function Checkin.UpdateRetry(dt)
    if loadRetryTimer > 0 then
        loadRetryTimer = loadRetryTimer - dt
        if loadRetryTimer <= 0 then
            loadRetryTimer = 0
            Checkin.LoadFromCloud()
        end
    end
end

-- ============================================================================
-- 自动签到（在 READY 页面自动执行）
-- ============================================================================

--- 尝试自动签到 + 更新红点
--- 应在每次进入 READY 页面时调用
function Checkin.TryAutoSign()
    if not Checkin.loaded then return end

    if Checkin.CanSignToday() then
        Checkin.SignToday()
    end

    Checkin.showRedDot = Checkin.HasClaimable() or Checkin.CanSignToday()
end

-- ============================================================================
-- 开发者工具
-- ============================================================================

--- 重置签到数据（仅开发用）
function Checkin.DevReset()
    Checkin.startDay    = 0
    Checkin.signedBits  = 0
    Checkin.claimedBits = 0
    Checkin._Save()
    -- 重置后 startDay=0 → CanSignToday()=true，红点应亮
    Checkin.showRedDot  = Checkin.CanSignToday()
    print("[Checkin] DEV: Reset all checkin data")
end

--- 模拟签到 N 天（仅开发用，从今天开始倒推）
---@param days number 要签的天数 (1-7)
function Checkin.DevSignDays(days)
    days = math.min(days, WINDOW_DAYS)
    local today = todayInt()

    if Checkin.startDay <= 0 then
        -- 倒推 startDay 使得今天是第 days 天
        local sy = math.floor(today / 10000)
        local sm = math.floor((today % 10000) / 100)
        local sd = today % 100
        local t = os.time({ year = sy, month = sm, day = sd, hour = 12, min = 0, sec = 0 })
        t = t - (days - 1) * 86400
        local d = os.date("*t", t)
        Checkin.startDay = d.year * 10000 + d.month * 100 + d.day
    end

    -- 设置前 days 天的签到位
    Checkin.signedBits = (1 << days) - 1
    Checkin._Save()
    Checkin.showRedDot = Checkin.HasClaimable() or Checkin.CanSignToday()
    print("[Checkin] DEV: Signed " .. days .. " days, startDay=" .. Checkin.startDay)
end

-- ============================================================================
-- UI 渲染（NanoVG 中国风面板）
-- ============================================================================

local BTN_SIZE   = 44
local BTN_X      = 10      -- 设置按钮正下方（与设置按钮左对齐）
local BTN_Y      = 62      -- 风向标位置（设置按钮底部y=54 + 8px间距）
local PANEL_W    = 340
local PANEL_H    = 460
local HEADER_H   = 60

-- NanoVG context（由 Init 传入）
local _vg = nil

-- 签到模块自有的皮肤图片缓存（独立于 CloudSkin._imgCache，兜底用）
local _skinImgCache = {}  -- { [skinId] = { cloud=handle } }

function Checkin.Init(vg)
    _vg = vg
end

-- ── 面板框架（5 层结构，与 vote.lua 风格统一）──────────────────
local function DrawPanelFrame(v, px, py, pw, ph)
    local r = 16
    -- 外发光
    local glow = nvgBoxGradient(v, px - 4, py - 4, pw + 8, ph + 8, r + 4, 20,
        nvgRGBA(180, 140, 60, 50), nvgRGBA(0, 0, 0, 0))
    nvgBeginPath(v)
    nvgRoundedRect(v, px - 12, py - 12, pw + 24, ph + 24, r + 8)
    nvgFillPaint(v, glow)
    nvgFill(v)
    -- 主体背景
    local bgGrad = nvgLinearGradient(v, px, py, px, py + ph,
        nvgRGBA(25, 15, 40, 235), nvgRGBA(15, 8, 25, 245))
    nvgBeginPath(v)
    nvgRoundedRect(v, px, py, pw, ph, r)
    nvgFillPaint(v, bgGrad)
    nvgFill(v)
    -- 内部纹理
    local innerGrad = nvgLinearGradient(v, px, py, px + pw, py + ph,
        nvgRGBA(180, 140, 60, 12), nvgRGBA(120, 80, 30, 8))
    nvgBeginPath(v)
    nvgRoundedRect(v, px + 3, py + 3, pw - 6, ph - 6, r - 2)
    nvgFillPaint(v, innerGrad)
    nvgFill(v)
    -- 金色外边框
    nvgBeginPath(v)
    nvgRoundedRect(v, px, py, pw, ph, r)
    nvgStrokeWidth(v, 2.5)
    nvgStrokeColor(v, nvgRGBA(200, 160, 60, 180))
    nvgStroke(v)
    -- 淡金色内边框
    nvgBeginPath(v)
    nvgRoundedRect(v, px + 4, py + 4, pw - 8, ph - 8, r - 3)
    nvgStrokeWidth(v, 1)
    nvgStrokeColor(v, nvgRGBA(220, 180, 80, 60))
    nvgStroke(v)
    -- 四角 L 形装饰
    local cLen, cOff = 22, 8
    nvgStrokeWidth(v, 2)
    nvgStrokeColor(v, nvgRGBA(220, 180, 80, 140))
    -- 左上
    nvgBeginPath(v)
    nvgMoveTo(v, px + cOff, py + cOff + cLen)
    nvgLineTo(v, px + cOff, py + cOff)
    nvgLineTo(v, px + cOff + cLen, py + cOff)
    nvgStroke(v)
    -- 右上
    nvgBeginPath(v)
    nvgMoveTo(v, px + pw - cOff - cLen, py + cOff)
    nvgLineTo(v, px + pw - cOff, py + cOff)
    nvgLineTo(v, px + pw - cOff, py + cOff + cLen)
    nvgStroke(v)
    -- 左下
    nvgBeginPath(v)
    nvgMoveTo(v, px + cOff, py + ph - cOff - cLen)
    nvgLineTo(v, px + cOff, py + ph - cOff)
    nvgLineTo(v, px + cOff + cLen, py + ph - cOff)
    nvgStroke(v)
    -- 右下
    nvgBeginPath(v)
    nvgMoveTo(v, px + pw - cOff - cLen, py + ph - cOff)
    nvgLineTo(v, px + pw - cOff, py + ph - cOff)
    nvgLineTo(v, px + pw - cOff, py + ph - cOff - cLen)
    nvgStroke(v)
end

-- ── 关闭按钮 ──────────────────────────────────────────────
local function DrawCloseButton(v, px, py, pw)
    local cx = px + pw - 26
    local cy = py + 24
    local cr = 14
    nvgBeginPath(v)
    nvgCircle(v, cx, cy, cr)
    nvgFillColor(v, nvgRGBA(120, 40, 30, 180))
    nvgFill(v)
    nvgStrokeWidth(v, 1.5)
    nvgStrokeColor(v, nvgRGBA(200, 160, 60, 150))
    nvgStroke(v)
    local xr = 6
    nvgBeginPath(v)
    nvgMoveTo(v, cx - xr, cy - xr)
    nvgLineTo(v, cx + xr, cy + xr)
    nvgMoveTo(v, cx + xr, cy - xr)
    nvgLineTo(v, cx - xr, cy + xr)
    nvgStrokeWidth(v, 2)
    nvgStrokeColor(v, nvgRGBA(255, 220, 180, 230))
    nvgStroke(v)
end

-- ── 标题 ──────────────────────────────────────────────────
local function DrawTitle(v, px, py, pw, title)
    local titleY = py + 38
    -- 底部装饰线
    nvgBeginPath(v)
    nvgMoveTo(v, px + 30, py + HEADER_H - 4)
    nvgLineTo(v, px + pw - 30, py + HEADER_H - 4)
    nvgStrokeWidth(v, 1)
    nvgStrokeColor(v, nvgRGBA(200, 160, 60, 80))
    nvgStroke(v)
    -- 两侧短线
    local lineCx = px + pw / 2
    nvgStrokeWidth(v, 1.5)
    nvgStrokeColor(v, nvgRGBA(200, 160, 60, 120))
    nvgBeginPath(v)
    nvgMoveTo(v, lineCx - 55, titleY)
    nvgLineTo(v, lineCx - 85, titleY)
    nvgStroke(v)
    nvgBeginPath(v)
    nvgMoveTo(v, lineCx + 55, titleY)
    nvgLineTo(v, lineCx + 85, titleY)
    nvgStroke(v)
    -- 文字
    useFont(v, "title")
    nvgFontSize(v, 24)
    nvgTextAlign(v, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    nvgFillColor(v, nvgRGBA(0, 0, 0, 80))
    nvgText(v, px + pw / 2 + 1, titleY + 1, title, nil)
    nvgFillColor(v, nvgRGBA(255, 235, 180, 255))
    nvgText(v, px + pw / 2, titleY, title, nil)
end

-- ── 奖励格子 ──────────────────────────────────────────────
-- 7 个奖励格子排列：上排 4 个，下排 3 个居中
local CELL_W   = 68
local CELL_H   = 80
local CELL_GAP = 8

local function DrawRewardCell(v, cx, cy, idx, signed, claimed, canClaim)
    local reward = Checkin.REWARDS[idx]
    if not reward then return end

    local hw = CELL_W / 2
    local hh = CELL_H / 2

    -- 背景
    if claimed then
        -- 已领取：暗灰
        nvgBeginPath(v)
        nvgRoundedRect(v, cx - hw, cy - hh, CELL_W, CELL_H, 8)
        nvgFillColor(v, nvgRGBA(40, 30, 50, 180))
        nvgFill(v)
    elseif canClaim then
        -- 可领取：金色脉冲
        local pulse = math.abs(math.sin(os.clock() * 3)) * 40 + 20
        nvgBeginPath(v)
        nvgRoundedRect(v, cx - hw, cy - hh, CELL_W, CELL_H, 8)
        nvgFillColor(v, nvgRGBA(100, 70, 20, 120 + math.floor(pulse)))
        nvgFill(v)
        -- 金色边框高亮
        nvgStrokeWidth(v, 2)
        nvgStrokeColor(v, nvgRGBA(255, 200, 80, 180 + math.floor(pulse)))
        nvgStroke(v)
    else
        -- 未达成：暗紫
        nvgBeginPath(v)
        nvgRoundedRect(v, cx - hw, cy - hh, CELL_W, CELL_H, 8)
        nvgFillColor(v, nvgRGBA(50, 30, 70, 160))
        nvgFill(v)
        nvgStrokeWidth(v, 1)
        nvgStrokeColor(v, nvgRGBA(200, 160, 60, 60))
        nvgStroke(v)
    end

    -- 天数标签
    useFont(v, "body")
    nvgFontSize(v, 12)
    nvgTextAlign(v, NVG_ALIGN_CENTER + NVG_ALIGN_TOP)
    nvgFillColor(v, nvgRGBA(200, 180, 140, 180))
    nvgText(v, cx, cy - hh + 6, "第" .. idx .. "天", nil)

    -- 奖励图标/文字
    nvgFontSize(v, 13)
    nvgTextAlign(v, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    if reward.type == "dash" then
        -- 冲刺次数
        nvgFillColor(v, claimed and nvgRGBA(120, 110, 100, 150) or nvgRGBA(255, 220, 140, 240))
        nvgText(v, cx, cy + 2, "冲刺", nil)
        nvgFontSize(v, 16)
        nvgFillColor(v, claimed and nvgRGBA(120, 110, 100, 150) or nvgRGBA(255, 200, 80, 255))
        nvgText(v, cx, cy + 20, "x" .. reward.count, nil)
    elseif reward.type == "skin" then
        -- 皮肤：显示云朵缩略图
        local skinDrawn = false
        local cloudHandle = 0

        -- 1) 优先从 CloudSkin 全局缓存获取
        if CloudSkin and CloudSkin._imgCache then
            local cached = CloudSkin._imgCache[reward.skinId]
            if cached and cached.cloud and cached.cloud > 0 then
                cloudHandle = cached.cloud
            end
        end

        -- 2) 缓存没有 → 尝试通过 CloudSkin.LoadSkinImages 加载
        if cloudHandle == 0 and CloudSkin and CloudSkin.LoadSkinImages then
            local cached = CloudSkin.LoadSkinImages(v, reward.skinId)
            if cached and cached.cloud and cached.cloud > 0 then
                cloudHandle = cached.cloud
            end
        end

        -- 3) 仍然没有 → 签到模块自己的兜底缓存，直接 nvgCreateImage
        if cloudHandle == 0 then
            if _skinImgCache[reward.skinId] then
                cloudHandle = _skinImgCache[reward.skinId].cloud or 0
            elseif CloudSkin and CloudSkin.SKINS[reward.skinId] then
                local skin = CloudSkin.SKINS[reward.skinId]
                if skin.cloud then
                    local h = nvgCreateImage(v, skin.cloud, 0)
                    _skinImgCache[reward.skinId] = { cloud = h }
                    if h > 0 then cloudHandle = h end
                    print("[Checkin] Fallback nvgCreateImage skinId=" .. reward.skinId
                        .. " path=" .. tostring(skin.cloud) .. " handle=" .. h)
                end
            end
        end

        -- 绘制缩略图
        if cloudHandle > 0 then
            local thumbW, thumbH = 40, 40
            local thumbX = cx - thumbW / 2
            local thumbY = cy - hh + 18
            local alpha = claimed and 0.4 or 1.0
            local paint = nvgImagePattern(v, thumbX, thumbY, thumbW, thumbH, 0, cloudHandle, alpha)
            nvgBeginPath(v)
            nvgRoundedRect(v, thumbX, thumbY, thumbW, thumbH, 4)
            nvgFillPaint(v, paint)
            nvgFill(v)
            skinDrawn = true
        end

        if not skinDrawn then
            -- fallback：文字（仅在图片确实无法加载时）
            nvgFillColor(v, claimed and nvgRGBA(120, 110, 100, 150) or nvgRGBA(180, 140, 255, 240))
            nvgText(v, cx, cy + 2, "皮肤", nil)
        end
        -- 皮肤名
        nvgFontSize(v, 11)
        nvgTextAlign(v, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
        nvgFillColor(v, claimed and nvgRGBA(120, 110, 100, 150) or nvgRGBA(200, 170, 255, 200))
        local skinName = ""
        if CloudSkin and CloudSkin.SKINS[reward.skinId] then
            skinName = CloudSkin.SKINS[reward.skinId].name
        end
        nvgText(v, cx, cy + hh - 16, skinName, nil)
    end

    -- 已领取勾号
    if claimed then
        nvgStrokeWidth(v, 2.5)
        nvgStrokeColor(v, nvgRGBA(80, 200, 80, 200))
        nvgBeginPath(v)
        nvgMoveTo(v, cx - 8, cy + hh - 22)
        nvgLineTo(v, cx - 2, cy + hh - 16)
        nvgLineTo(v, cx + 10, cy + hh - 28)
        nvgStroke(v)
    end
end

-- ── 面板主绘制 ────────────────────────────────────────────
function Checkin.DrawPanel(screenW, screenH)
    if not Checkin.panelOpen then return end
    local v = _vg
    if not v then return end

    local panelX = (screenW - PANEL_W) / 2
    local panelY = (screenH - PANEL_H) / 2

    -- 遮罩
    nvgBeginPath(v)
    nvgRect(v, 0, 0, screenW, screenH)
    nvgFillColor(v, nvgRGBA(0, 0, 0, 140))
    nvgFill(v)

    DrawPanelFrame(v, panelX, panelY, PANEL_W, PANEL_H)
    DrawTitle(v, panelX, panelY, PANEL_W, "每  日  签  到")
    DrawCloseButton(v, panelX, panelY, PANEL_W)

    -- 签到进度提示
    local signed = Checkin.GetSignedCount()
    local dayIdx = Checkin.GetWindowDayIndex()
    useFont(v, "body")
    nvgFontSize(v, 14)
    nvgTextAlign(v, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    nvgFillColor(v, nvgRGBA(255, 240, 200, 200))
    local statusText = ""
    if Checkin.IsExpired() or (Checkin.startDay > 0 and dayIdx == -1) then
        statusText = "活动已结束  (已签" .. signed .. "天)"
    elseif Checkin.startDay <= 0 then
        statusText = "首次进入自动签到  累计签到领取奖励"
    else
        statusText = "第" .. dayIdx .. "天  已累计签到" .. signed .. "天"
    end
    nvgText(v, panelX + PANEL_W / 2, panelY + HEADER_H + 16, statusText, nil)

    -- ── 奖励格子 ──
    local gridStartY = panelY + HEADER_H + 40
    local totalRowW4 = CELL_W * 4 + CELL_GAP * 3
    local totalRowW3 = CELL_W * 3 + CELL_GAP * 2
    local startX4 = panelX + (PANEL_W - totalRowW4) / 2 + CELL_W / 2
    local startX3 = panelX + (PANEL_W - totalRowW3) / 2 + CELL_W / 2

    -- 存储格子位置（点击用）
    Checkin._cellRects = {}

    for i = 1, TOTAL_REWARDS do
        local row, col
        if i <= 4 then
            row = 0; col = i - 1
        else
            row = 1; col = i - 5
        end
        local startX = (row == 0) and startX4 or startX3
        local cx = startX + col * (CELL_W + CELL_GAP)
        local cy = gridStartY + row * (CELL_H + CELL_GAP) + CELL_H / 2

        local isClaimed = Checkin.IsClaimed(i)
        local canClaim  = Checkin.CanClaim(i)

        DrawRewardCell(v, cx, cy, i, signed >= i, isClaimed, canClaim)

        -- 保存矩形（用于点击检测）
        Checkin._cellRects[i] = {
            x = cx - CELL_W / 2,
            y = cy - CELL_H / 2,
            w = CELL_W,
            h = CELL_H,
            canClaim = canClaim,
        }
    end

    -- ── 底部提示 ──
    local bottomY = gridStartY + 2 * (CELL_H + CELL_GAP) + 12
    useFont(v, "body")
    nvgFontSize(v, 12)
    nvgTextAlign(v, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    nvgFillColor(v, nvgRGBA(180, 160, 130, 140))
    if Checkin.IsExpired() then
        nvgText(v, panelX + PANEL_W / 2, bottomY, "活动周期已结束，等待下次活动", nil)
    elseif Checkin.IsAllClaimed() then
        nvgText(v, panelX + PANEL_W / 2, bottomY, "所有奖励已领取完毕!", nil)
    else
        nvgText(v, panelX + PANEL_W / 2, bottomY, "点击已达成的奖励格子领取", nil)
    end

    -- 今日签到状态（如果刚进面板时可以签到，TryAutoSign 应已自动签到）
    if Checkin.CanSignToday() then
        nvgFontSize(v, 14)
        nvgFillColor(v, nvgRGBA(255, 200, 80, 255))
        nvgText(v, panelX + PANEL_W / 2, bottomY + 20, "今日签到进行中...", nil)
    end

    -- ── QQ 群引导区 ──
    local qqY = panelY + PANEL_H - 42
    local qqCx = panelX + PANEL_W / 2
    useFont(v, "body")
    nvgFontSize(v, 13)
    nvgTextAlign(v, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    -- 两侧装饰线
    nvgStrokeWidth(v, 1)
    nvgStrokeColor(v, nvgRGBA(200, 160, 60, 80))
    nvgBeginPath(v)
    nvgMoveTo(v, panelX + 24, qqY)
    nvgLineTo(v, qqCx - 100, qqY)
    nvgStroke(v)
    nvgBeginPath(v)
    nvgMoveTo(v, qqCx + 100, qqY)
    nvgLineTo(v, panelX + PANEL_W - 24, qqY)
    nvgStroke(v)
    -- 引导文案
    nvgFillColor(v, nvgRGBA(255, 240, 200, 140))
    nvgText(v, qqCx, qqY, "加入玩家群，反馈更多想法", nil)
    -- QQ 群号
    nvgFontSize(v, 15)
    nvgFillColor(v, nvgRGBA(255, 230, 120, 230))
    nvgText(v, qqCx, qqY + 20, "QQ群：763689941", nil)
end

-- ── 入口按钮 ──────────────────────────────────────────────
function Checkin.DrawButton(screenW, screenH)
    local v = _vg
    if not v then return end

    local bx, by = BTN_X, BTN_Y

    -- 圆底
    nvgBeginPath(v)
    nvgCircle(v, bx + BTN_SIZE / 2, by + BTN_SIZE / 2, BTN_SIZE / 2)
    local bg = nvgLinearGradient(v, bx, by, bx, by + BTN_SIZE,
        nvgRGBA(50, 25, 70, 200), nvgRGBA(30, 12, 45, 220))
    nvgFillPaint(v, bg)
    nvgFill(v)
    nvgStrokeWidth(v, 1.5)
    nvgStrokeColor(v, nvgRGBA(200, 160, 60, 160))
    nvgStroke(v)

    -- 签到文字图标（用"签"字）
    useFont(v, "title")
    nvgFontSize(v, 22)
    nvgTextAlign(v, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    nvgFillColor(v, nvgRGBA(255, 230, 180, 220))
    nvgText(v, bx + BTN_SIZE / 2, by + BTN_SIZE / 2, "签", nil)

    -- 红点
    if Checkin.showRedDot then
        local dotR = 6
        local dotX = bx + BTN_SIZE - dotR - 2
        local dotY = by + dotR + 2
        -- 外发光
        nvgBeginPath(v)
        nvgCircle(v, dotX, dotY, dotR + 2)
        nvgFillColor(v, nvgRGBA(255, 50, 30, 80))
        nvgFill(v)
        -- 实体
        nvgBeginPath(v)
        nvgCircle(v, dotX, dotY, dotR)
        nvgFillColor(v, nvgRGBA(240, 50, 30, 255))
        nvgFill(v)
        -- 白色高光
        nvgBeginPath(v)
        nvgCircle(v, dotX - 1.5, dotY - 1.5, 2)
        nvgFillColor(v, nvgRGBA(255, 255, 255, 180))
        nvgFill(v)
    end
end

-- ── 点击处理 ──────────────────────────────────────────────
---@param x number
---@param y number
---@param screenW number
---@param screenH number
---@param isTouchDevice boolean
---@return boolean consumed
function Checkin.HandleClick(x, y, screenW, screenH, isTouchDevice)
    local bx, by = BTN_X, BTN_Y

    if not Checkin.panelOpen then
        -- 入口按钮
        local pad = isTouchDevice and 8 or 0
        if x >= bx - pad and x <= bx + BTN_SIZE + pad
            and y >= by - pad and y <= by + BTN_SIZE + pad then
            Checkin.panelOpen = true
            Checkin.TryAutoSign()
            Checkin.showRedDot = false  -- 打开面板清红点
            return true
        end
        return false
    end

    -- 面板内
    local panelX = (screenW - PANEL_W) / 2
    local panelY = (screenH - PANEL_H) / 2

    -- 关闭按钮
    local closeX = panelX + PANEL_W - 42
    local closeY = panelY + 6
    if x >= closeX and x <= closeX + 36 and y >= closeY and y <= closeY + 36 then
        Checkin.panelOpen = false
        Checkin.showRedDot = Checkin.HasClaimable() or Checkin.CanSignToday()
        return true
    end

    -- 奖励格子点击（领取）
    if Checkin._cellRects then
        for i, rect in pairs(Checkin._cellRects) do
            if rect.canClaim
                and x >= rect.x and x <= rect.x + rect.w
                and y >= rect.y and y <= rect.y + rect.h then
                local ok, msg = Checkin.ClaimReward(i)
                if ok then
                    print("[Checkin] UI claimed reward " .. i .. ": " .. tostring(msg))
                end
                return true
            end
        end
    end

    -- 面板外点击关闭
    if x < panelX or x > panelX + PANEL_W or y < panelY or y > panelY + PANEL_H then
        Checkin.panelOpen = false
        Checkin.showRedDot = Checkin.HasClaimable() or Checkin.CanSignToday()
        return true
    end

    return true  -- 面板内吃掉所有点击
end

return Checkin
