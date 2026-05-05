-- ============================================================================
-- SeedManager - 多流种子伪随机管理器
-- 借鉴杀戮尖塔(Slay the Spire)的随机数架构：
-- 不同系统使用独立随机流，互不干扰。
-- 同一种子 + 同一路线 = 同一体验。
--
-- 随机流:
--   map    - 地图结构生成 (MapGenerator)
--   enemy  - 敌人选择、装备、性别、立绘 (MapScreen/EnemyData/PortraitData/EnemyLoadoutGen)
--   battle - 战斗内随机 (技艺触发/AI决策/节奏失败/即兴)
--   loot   - 奖励、商店 (LootUtils/RewardScreen)
--   event  - 随机事件 (EventScreen)
--
-- 每个流使用独立 LCG，与 math.random (视觉特效) 完全隔离。
-- ============================================================================

local SeedManager = {}

--- 流名称常量
SeedManager.MAP    = "map"
SeedManager.ENEMY  = "enemy"
SeedManager.BATTLE = "battle"
SeedManager.LOOT   = "loot"
SeedManager.EVENT  = "event"

local seed_ = 0           -- 本局主种子（不变，用于存档/分享）
local streams_ = {}       -- { [streamName] = { state = number } }

-- LCG 参数 (glibc / Numerical Recipes)
local LCG_A = 1103515245
local LCG_C = 12345
local LCG_M = 1 << 31  -- 2147483648 (整数，避免 2^31 的 float 问题)

-- 各流的种子偏移量（确保不同流产生不同序列）
local STREAM_OFFSETS = {
    map    = 0,
    enemy  = 1111,
    battle = 2222,
    loot   = 3333,
    event  = 4444,
}

-- ============================================================================
-- LCG 核心（按流操作）
-- ============================================================================

--- 推进指定流的 LCG 状态，返回 [0, LCG_M-1) 整数
---@param stream string
---@return number
local function lcgNext(stream)
    local s = streams_[stream]
    s.state = (LCG_A * s.state + LCG_C) % LCG_M
    return s.state
end

--- 从指定流生成 [0, 1) 浮点数
---@param stream string
---@return number
local function lcgFloat(stream)
    return lcgNext(stream) / LCG_M
end

--- 从指定流生成 [a, b] 整数
---@param stream string
---@param a number
---@param b number
---@return number
local function lcgInt(stream, a, b)
    return a + math.floor(lcgFloat(stream) * (b - a + 1))
end

--- 初始化所有流
---@param masterSeed number
local function initAllStreams(masterSeed)
    streams_ = {}
    for name, offset in pairs(STREAM_OFFSETS) do
        streams_[name] = { state = (masterSeed + offset) % LCG_M }
    end
end

-- ============================================================================
-- 公共 API
-- ============================================================================

--- 生成新种子并初始化所有随机流（每局开始时调用）
---@return number seed
function SeedManager.NewRun()
    local ok, t = pcall(os.time)
    if ok and t then
        seed_ = t
    else
        local engineOk, elapsed = pcall(function()
            return math.floor(GetTime():GetElapsedTime() * 10000)
        end)
        if engineOk and elapsed then
            seed_ = elapsed
        else
            seed_ = 12345
        end
    end
    initAllStreams(seed_)
    -- math.random 仅供视觉特效使用（粒子、背景、震屏等）
    math.randomseed(seed_)
    print("[SeedManager] NewRun seed=" .. seed_)
    return seed_
end

--- 设置指定种子并重置所有流（用于种子复现）
---@param s number
function SeedManager.SetSeed(s)
    seed_ = s
    initAllStreams(seed_)
    math.randomseed(seed_)
    print("[SeedManager] SetSeed=" .. seed_)
end

--- 获取当前主种子
---@return number
function SeedManager.GetSeed()
    return seed_
end

--- 从指定流获取随机数
--- Random("enemy")         → [0, 1) 浮点数
--- Random("enemy", 10)     → [1, 10] 整数
--- Random("enemy", 3, 8)   → [3, 8] 整数
---@param stream string 流名称 ("map"/"enemy"/"battle"/"loot"/"event")
---@param a? number
---@param b? number
---@return number
function SeedManager.Random(stream, a, b)
    if not streams_[stream] then
        print("[SeedManager] WARNING: unknown stream '" .. tostring(stream) .. "', using battle")
        stream = "battle"
    end
    if a and b then
        return lcgInt(stream, a, b)
    elseif a then
        return lcgInt(stream, 1, a)
    else
        return lcgFloat(stream)
    end
end

--- 获取所有流的 LCG 状态（存档用）
---@return table { [streamName] = stateNumber }
function SeedManager.GetStreamStates()
    local states = {}
    for name, s in pairs(streams_) do
        states[name] = s.state
    end
    return states
end

--- 从存档恢复：主种子 + 各流 LCG 状态
---@param s number 主种子
---@param streamStates table { [streamName] = stateNumber }
function SeedManager.RestoreState(s, streamStates)
    seed_ = s
    -- 先用主种子初始化所有流（确保新增流有默认值）
    initAllStreams(seed_)
    -- 用存档中的状态覆盖
    if streamStates then
        for name, state in pairs(streamStates) do
            if streams_[name] then
                streams_[name].state = state
            end
        end
    end
    -- math.random 给视觉特效用
    math.randomseed(os.time() or 12345)
    print("[SeedManager] RestoreState seed=" .. seed_)
end

--- 重置指定流（如每场战斗开始时重置 battle 流）
--- 不传 subSeed 时使用 masterSeed + offset
---@param stream string
---@param subSeed? number 可选子种子
function SeedManager.ResetStream(stream, subSeed)
    local offset = STREAM_OFFSETS[stream] or 0
    local s = subSeed or (seed_ + offset)
    streams_[stream] = { state = s % LCG_M }
end

return SeedManager

