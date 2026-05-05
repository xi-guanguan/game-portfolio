---@diagnostic disable: undefined-global
-- ============================================================================
-- 金刚冲刺充能管理模块 (Dash Charge Manager)
-- 双轨充能系统：广告充能（clientCloud 持久化）+ 能量充能（单局临时）
-- 每日广告池管理（投票+冲刺共享，10次/天上限）
-- ============================================================================

local DashCharge = {}

-- ── 常量 ──
local AD_CHARGE_MAX     = 20    -- 广告充能存储上限
local ENERGY_PER_CHARGE = 100   -- 每 100 能量积攒兑换 1 次能量充能
local DAILY_AD_MAX      = 10    -- 每日广告上限（投票+冲刺共享池）
local CLOUD_KEY_CHARGES = "dash_ad_charges"   -- clientCloud iscores key
local CLOUD_KEY_DAILY   = "dash_daily_ad"     -- clientCloud values key

-- ── 广告充能（跨局持久化） ──
DashCharge.adCharges       = 0      -- 当前广告充能次数
DashCharge.adChargesLoaded = false  -- 是否已从云端加载

-- ── 能量充能（单局临时，局结束归零） ──
DashCharge.energy          = 0      -- 当前能量积攒值 (0 ~ ENERGY_PER_CHARGE-1)
DashCharge.energyCharges   = 0      -- 当前能量充能次数

-- ── 每日广告池（投票+冲刺共享） ──
DashCharge.dailyAdCount    = 0      -- 今日已看广告数
DashCharge.dailyDate       = ""     -- 记录日期（用于跨天重置）
DashCharge.dailyLoaded     = false

-- ── 回调（由 main.lua 注入） ──
DashCharge.onChargeChanged = nil    -- function(adCharges, energyCharges) 充能数变化
DashCharge.onEnergyChanged = nil    -- function(energy, energyCharges) 能量进度变化
DashCharge.onEnergyCharged = nil    -- function() 能量攒满获得充能时的通知（触发特效/音效）

-- ── 广告总开关 ──
-- false = 隐藏所有广告内容（参加官方活动时关闭）
DashCharge.ADS_ENABLED = false

-- ── 开发者调试开关 ──
-- nil=正常逻辑, true=强制已有特权, false=强制无特权
DashCharge.devForceFree = nil    -- nil=正常逻辑, 由设置面板 GM 开关切换

-- ============================================================================
-- 初始化 & 云端加载
-- ============================================================================

function DashCharge.Init()
    DashCharge.LoadFromCloud()
end

-- ── 加载重试 ──
local LOAD_MAX_RETRIES = 3
local LOAD_RETRY_DELAY = 2.0
local loadRetryCount = 0
local loadRetryTimer = 0

--- 从 clientCloud 加载持久化数据（广告充能 + 每日广告池）
--- 失败时自动重试最多 LOAD_MAX_RETRIES 次
function DashCharge.LoadFromCloud()
    if not clientCloud then
        DashCharge.adChargesLoaded = true
        DashCharge.dailyLoaded = true
        print("[DashCharge] No clientCloud, using local defaults")
        return
    end

    clientCloud:BatchGet()
        :Key(CLOUD_KEY_CHARGES)
        :Key(CLOUD_KEY_DAILY)
        :Fetch({
            ok = function(values, iscores)
                loadRetryCount = 0  -- 成功，重置重试计数
                -- 广告充能（iscores 原子计数）
                DashCharge.adCharges = math.min(AD_CHARGE_MAX,
                    math.max(0, iscores[CLOUD_KEY_CHARGES] or 0))
                DashCharge.adChargesLoaded = true

                -- 每日广告池（values JSON 对象）
                local dailyData = values[CLOUD_KEY_DAILY]
                local today = os.date("%Y-%m-%d")
                if dailyData and dailyData.date == today then
                    DashCharge.dailyAdCount = dailyData.count or 0
                else
                    DashCharge.dailyAdCount = 0
                end
                DashCharge.dailyDate = today
                DashCharge.dailyLoaded = true

                print("[DashCharge] Loaded: adCharges=" .. DashCharge.adCharges
                    .. " dailyAd=" .. DashCharge.dailyAdCount .. "/" .. DAILY_AD_MAX)

                if DashCharge.onChargeChanged then
                    DashCharge.onChargeChanged(DashCharge.adCharges, DashCharge.energyCharges)
                end
            end,
            error = function(code, msg)
                print("[DashCharge] Load error: " .. tostring(code) .. " " .. tostring(msg))
                loadRetryCount = loadRetryCount + 1
                if loadRetryCount <= LOAD_MAX_RETRIES then
                    -- 延迟重试（通过 UpdateRetry 倒计时驱动）
                    loadRetryTimer = LOAD_RETRY_DELAY
                    print("[DashCharge] Will retry in " .. LOAD_RETRY_DELAY .. "s ("
                        .. loadRetryCount .. "/" .. LOAD_MAX_RETRIES .. ")")
                else
                    -- 重试耗尽，允许游戏继续（本地默认值）
                    print("[DashCharge] Load retries exhausted, using defaults")
                    DashCharge.adChargesLoaded = true
                    DashCharge.dailyLoaded = true
                end
            end
        })
end

--- 在 HandleUpdate 中调用，驱动加载重试计时器
function DashCharge.UpdateRetry(dt)
    if loadRetryTimer > 0 then
        loadRetryTimer = loadRetryTimer - dt
        if loadRetryTimer <= 0 then
            loadRetryTimer = 0
            DashCharge.LoadFromCloud()
        end
    end
end

-- ============================================================================
-- 每局重置
-- ============================================================================

--- 重置单局临时数据（在 StartGame 时调用）
function DashCharge.ResetPerGame()
    DashCharge.energy = 0
    DashCharge.energyCharges = 0
    if DashCharge.onEnergyChanged then
        DashCharge.onEnergyChanged(0, 0)
    end
    if DashCharge.onChargeChanged then
        DashCharge.onChargeChanged(DashCharge.adCharges, 0)
    end
end

-- ============================================================================
-- 能量积攒（单局内，踩云/踩马时由 main.lua 调用）
-- ============================================================================

--- 添加能量值
--- 规则：连击踩云 +1，普通踩马 +1，连击踩马 +5
--- 每累积 ENERGY_PER_CHARGE(100) 点自动转换为 1 次能量充能
---@param amount number 能量增量
---@return number gained 本次转换获得的充能次数（通常 0 或 1）
function DashCharge.AddEnergy(amount)
    if amount <= 0 then return 0 end

    DashCharge.energy = DashCharge.energy + amount
    local gained = 0

    while DashCharge.energy >= ENERGY_PER_CHARGE do
        DashCharge.energy = DashCharge.energy - ENERGY_PER_CHARGE
        DashCharge.energyCharges = DashCharge.energyCharges + 1
        gained = gained + 1
    end

    if DashCharge.onEnergyChanged then
        DashCharge.onEnergyChanged(DashCharge.energy, DashCharge.energyCharges)
    end

    if gained > 0 then
        print("[DashCharge] Energy charge gained! energy=" .. DashCharge.energy
            .. " energyCharges=" .. DashCharge.energyCharges)
        if DashCharge.onChargeChanged then
            DashCharge.onChargeChanged(DashCharge.adCharges, DashCharge.energyCharges)
        end
        if DashCharge.onEnergyCharged then
            DashCharge.onEnergyCharged()
        end
    end

    return gained
end

-- ============================================================================
-- 广告充能管理（持久化）
-- ============================================================================

--- 添加广告充能（看完广告 / 投票广告奖励时调用）
---@param count number 充能增量（默认 1）
---@return number actual 实际增加的数量（可能因上限而少于 count）
function DashCharge.AddAdCharge(count)
    count = count or 1

    -- 加载保护：云端未加载完成时仍允许 Add（原子增量不会覆盖），但本地值可能不准
    if not DashCharge.adChargesLoaded then
        print("[DashCharge] WARNING: AddAdCharge before cloud loaded, cloud Add still safe")
    end

    local prev = DashCharge.adCharges
    DashCharge.adCharges = math.min(AD_CHARGE_MAX, DashCharge.adCharges + count)
    local actual = DashCharge.adCharges - prev

    -- 持久化到云端（原子增量，防篡改）
    if actual > 0 and clientCloud then
        clientCloud:Add(CLOUD_KEY_CHARGES, actual, {
            ok = function()
                print("[DashCharge] Ad charge saved: " .. DashCharge.adCharges)
            end,
            error = function(code, msg)
                print("[DashCharge] Ad charge save error: " .. tostring(code))
            end
        })
    end

    if DashCharge.onChargeChanged then
        DashCharge.onChargeChanged(DashCharge.adCharges, DashCharge.energyCharges)
    end

    print("[DashCharge] Ad charge +" .. actual .. ": " .. prev .. " -> " .. DashCharge.adCharges)
    return actual
end

-- ============================================================================
-- 充能消耗
-- ============================================================================

--- 消耗一次充能
--- 消耗优先级：能量充能优先 → 再消耗广告充能
---@param allowEnergy boolean 是否允许消耗能量充能（复活时传 false，仅消耗广告充能）
---@return string|nil chargeType 消耗的类型: "energy" / "ad" / nil（无充能可消耗）
function DashCharge.ConsumeCharge(allowEnergy)
    -- 优先消耗能量充能（单局临时，不涉及持久化）
    if allowEnergy ~= false and DashCharge.energyCharges > 0 then
        DashCharge.energyCharges = DashCharge.energyCharges - 1
        if DashCharge.onChargeChanged then
            DashCharge.onChargeChanged(DashCharge.adCharges, DashCharge.energyCharges)
        end
        if DashCharge.onEnergyChanged then
            DashCharge.onEnergyChanged(DashCharge.energy, DashCharge.energyCharges)
        end
        print("[DashCharge] Consumed energy charge, remaining=" .. DashCharge.energyCharges)
        return "energy"
    end

    -- 再消耗广告充能（需同步云端）
    if DashCharge.adCharges > 0 then
        DashCharge.adCharges = DashCharge.adCharges - 1
        if clientCloud then
            clientCloud:Add(CLOUD_KEY_CHARGES, -1, {
                ok = function()
                    print("[DashCharge] Ad charge consumed, saved: " .. DashCharge.adCharges)
                end,
                error = function(code, msg)
                    print("[DashCharge] Ad charge consume save error: " .. tostring(code))
                end
            })
        end
        if DashCharge.onChargeChanged then
            DashCharge.onChargeChanged(DashCharge.adCharges, DashCharge.energyCharges)
        end
        print("[DashCharge] Consumed ad charge, remaining=" .. DashCharge.adCharges)
        return "ad"
    end

    return nil  -- 无充能可消耗
end

-- ============================================================================
-- 充能查询
-- ============================================================================

--- 获取总充能数（能量 + 广告）
function DashCharge.GetTotalCharges()
    return DashCharge.energyCharges + DashCharge.adCharges
end

--- 是否有任何充能（能量 or 广告）
function DashCharge.HasCharge()
    return DashCharge.GetTotalCharges() > 0
end

--- 是否有广告充能（仅广告充能，用于复活判断——能量充能不可复活）
function DashCharge.HasAdCharge()
    return DashCharge.adCharges > 0
end

-- ============================================================================
-- 每日广告池管理（投票 + 冲刺 共享）
-- ============================================================================

--- 确保日期是今天（跨天自动重置）
local function ensureToday()
    local today = os.date("%Y-%m-%d")
    if DashCharge.dailyDate ~= today then
        DashCharge.dailyAdCount = 0
        DashCharge.dailyDate = today
    end
end

--- 是否还能看广告（未达每日上限）
function DashCharge.CanWatchAd()
    ensureToday()
    return DashCharge.dailyAdCount < DAILY_AD_MAX
end

--- 今日是否已免广告（看满 DAILY_AD_MAX 个广告后免广告）
function DashCharge.IsFreeAdToday()
    if DashCharge.devForceFree ~= nil then return DashCharge.devForceFree end
    ensureToday()
    return DashCharge.dailyAdCount >= DAILY_AD_MAX
end

--- 记录一次广告观看（投票/冲刺共享池调用）
---@return boolean reachedCap 是否刚好达到每日上限
function DashCharge.RecordAdWatch()
    ensureToday()
    DashCharge.dailyAdCount = DashCharge.dailyAdCount + 1

    -- 持久化到云端
    if clientCloud then
        clientCloud:Set(CLOUD_KEY_DAILY, {
            date = DashCharge.dailyDate,
            count = DashCharge.dailyAdCount,
        }, {
            ok = function()
                print("[DashCharge] Daily ad count saved: " .. DashCharge.dailyAdCount)
            end,
            error = function(code, msg)
                print("[DashCharge] Daily ad save error: " .. tostring(code))
            end
        })
    end

    local reachedCap = DashCharge.dailyAdCount >= DAILY_AD_MAX
    print("[DashCharge] Ad watched today: " .. DashCharge.dailyAdCount .. "/" .. DAILY_AD_MAX
        .. (reachedCap and " (FREE AD UNLOCKED)" or ""))
    return reachedCap
end

-- ============================================================================
-- UI 辅助查询
-- ============================================================================

--- 获取能量进度 (0.0 ~ 1.0)
function DashCharge.GetEnergyProgress()
    return DashCharge.energy / ENERGY_PER_CHARGE
end

--- 获取常量（供 UI 显示用）
function DashCharge.GetConstants()
    return {
        AD_CHARGE_MAX = AD_CHARGE_MAX,
        ENERGY_PER_CHARGE = ENERGY_PER_CHARGE,
        DAILY_AD_MAX = DAILY_AD_MAX,
    }
end

--- 获取每日广告剩余次数
function DashCharge.GetDailyAdRemaining()
    if DashCharge.devForceFree == true then return 0 end
    if DashCharge.devForceFree == false then return DAILY_AD_MAX end
    ensureToday()
    return math.max(0, DAILY_AD_MAX - DashCharge.dailyAdCount)
end

return DashCharge
