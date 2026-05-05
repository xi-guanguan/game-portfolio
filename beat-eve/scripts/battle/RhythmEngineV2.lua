-- ============================================================================
-- RhythmEngineV2 - BGM 驱动的节拍系统
-- 基于 JSON 节拍文件 + AudioManager.GetBGMTime() 实现精准节拍同步
-- 固定判定窗口（±120ms HIT / ±50ms PERFECT），不随 BPM 变化
-- 支持普通模式（3跟拍+1抉择）和钢琴模式（1跟1选交替）
-- ============================================================================

local AudioManager = require("core.AudioManager")
local SIEngine = require("battle.SkillInstrumentEngine")
local GameRun = require("core.GameRun")
local cjson = cjson ---@diagnostic disable-line: undefined-global

local RhythmEngineV2 = {}

-- ── 拍状态 ──
local BEAT_STATE = {
    PENDING  = "pending",
    HIT      = "hit",
    PERFECT  = "perfect",
    MISS     = "miss",
}
RhythmEngineV2.BEAT_STATE = BEAT_STATE

-- ── 节拍图数据（LoadBeatMap 后填充） ──
local beatMap_ = {
    bpm = 0,
    beats = {},            -- { timestamp, ... } 所有拍的绝对时间戳(秒)
    beat_positions = {},   -- { 1,2,3,4,1,2,3,4,... } 小节内位置
    downbeats = {},        -- 每小节首拍时间戳
    segments = {},         -- 段落标记
    totalMeasures = 0,     -- 总小节数
}

-- ── 运行时状态 ──
local state_ = {
    active = false,
    paused = false,

    -- 判定窗口（秒），由 SIEngine.GetV2Windows() 修正
    hitHalfWindow = 0.120,
    perfectHalfWindow = 0.050,
    allHitArePerfect = false,   -- 节拍器效果

    -- 当前小节（= 当前回合）
    currentMeasure = 0,         -- 1-based
    measureStartBeatIdx = 0,    -- 当前小节首拍在 beats[] 中的索引(1-based)
    measureBeatCount = 4,       -- 当前小节有几拍（通常4）

    -- 每拍状态（当前小节内，1-4）
    beatStates = {},
    lastCheckedBeat = 0,        -- 已检查漏拍的最大拍号（小节内,1-based）

    -- 统计
    hitCount = 0,
    perfectCount = 0,
    missCount = 0,

    -- 钢琴模式
    pianoMode = false,
    choiceBeats = {},           -- { [2]=true, [4]=true } 或 { [2]=true, [4]=true }
    choiceBeatCompleted = {},
    choiceBeatNotified = {},
    onChoiceBeatOpen = nil,
    onChoiceBeatClose = nil,

    -- 回调
    onMeasureComplete = nil,    -- fn(success, hitCount, perfectCount, missCount, rhythmEffects)
    onBGMEnd = nil,             -- fn() BGM 拍用完

    -- MISS 冷却
    missCooldown = 0,

    -- 新拍到达通知（消费一次）
    newBeatReached = nil,

    -- 时间跳跃检测
    lastBGMTime = -1,

    -- MISS 阈值
    missThreshold = 2,

    -- 预输入缓冲（解决第一拍窗口未开时按键丢失的问题）
    preInputPending = false,     -- 等待期间是否有按键待消费
    preInputResult = nil,        -- 自动命中结果 { hit, beatIndex, isPerfect }

    -- 教学输入封锁（教学时停期间禁止所有输入）
    tutorialInputBlocked = false,
}

-- ============================================================================
-- JSON 节拍文件加载
-- ============================================================================

--- 加载 JSON 节拍文件
---@param jsonPath string 资源路径（如 "BeatMaps/BOOM.json"）
---@return boolean success
function RhythmEngineV2.LoadBeatMap(jsonPath)
    local jsonFile = cache:GetResource("JSONFile", jsonPath)
    if not jsonFile then
        print("[RhythmEngineV2] ERROR: Failed to load beat map: " .. jsonPath)
        return false
    end

    local jsonStr = jsonFile:ToString("")
    local ok, data = pcall(cjson.decode, jsonStr)
    if not ok then
        print("[RhythmEngineV2] ERROR: JSON parse failed: " .. tostring(data))
        return false
    end

    beatMap_.bpm = data.bpm or 0
    beatMap_.beats = data.beats or {}
    beatMap_.beat_positions = data.beat_positions or {}
    beatMap_.downbeats = data.downbeats or {}
    beatMap_.segments = data.segments or {}
    beatMap_.introEnd = data.intro_end or 0   -- 前奏结束时间（秒），0=无前奏

    -- 计算总小节数
    local measures = 0
    for _, pos in ipairs(beatMap_.beat_positions) do
        if pos == 1 then measures = measures + 1 end
    end
    beatMap_.totalMeasures = measures

    -- 根据 intro_end 计算前奏占几个小节
    beatMap_.introMeasures = 0
    if beatMap_.introEnd > 0 then
        for i, t in ipairs(beatMap_.downbeats) do
            if t >= beatMap_.introEnd - 0.01 then
                beatMap_.introMeasures = i - 1
                break
            end
        end
        -- 如果没找到（intro_end超出所有downbeat），fallback
        if beatMap_.introMeasures == 0 and beatMap_.bpm > 0 then
            local measureDur = 60 / beatMap_.bpm * 4
            beatMap_.introMeasures = math.max(1, math.floor(beatMap_.introEnd / measureDur))
        end
    end

    -- 重置运行时状态，防止上一场战斗残留（红拍、pianoMode 等）
    state_.active = false
    state_.paused = false
    state_.currentMeasure = 0
    state_.measureStartBeatIdx = 0
    state_.measureBeatCount = 4
    state_.beatStates = {}
    state_.lastCheckedBeat = 0
    state_.hitCount = 0
    state_.perfectCount = 0
    state_.missCount = 0
    state_.pianoMode = false
    state_.choiceBeats = {}
    state_.choiceBeatCompleted = {}
    state_.choiceBeatNotified = {}
    state_.onChoiceBeatOpen = nil
    state_.onChoiceBeatClose = nil
    state_.onMeasureComplete = nil
    state_.onBGMEnd = nil
    state_.missCooldown = 0
    state_.newBeatReached = nil
    state_.lastBGMTime = -1
    state_.missThreshold = 2
    state_.preInputPending = false
    state_.preInputResult = nil

    print("[RhythmEngineV2] Loaded beat map: BPM=" .. beatMap_.bpm
        .. " beats=" .. #beatMap_.beats
        .. " measures=" .. beatMap_.totalMeasures
        .. " introEnd=" .. beatMap_.introEnd .. "s"
        .. " introMeasures=" .. beatMap_.introMeasures)
    return true
end

--- 获取总小节数
---@return number
function RhythmEngineV2.GetTotalMeasures()
    return beatMap_.totalMeasures
end

--- 获取 BPM
---@return number
function RhythmEngineV2.GetBPM()
    return beatMap_.bpm
end

--- 获取前奏占的小节数（基于 beat map 的 intro_end 字段）
--- 返回 0 表示无前奏信息，调用方应使用默认值
---@return number
function RhythmEngineV2.GetIntroMeasures()
    return beatMap_.introMeasures or 0
end

--- 预设钢琴模式（在 LoadBeatMap 之后、StartMeasure 之前调用）
--- 让 GetVisibleBeats 在 prep 阶段就能正确渲染抉择拍（菱形）
---@param enabled boolean
function RhythmEngineV2.SetPianoMode(enabled)
    state_.pianoMode = enabled
end

-- ============================================================================
-- 小节（回合）控制
-- ============================================================================

--- 找到第 N 个小节的首拍在 beats[] 中的索引
---@param measureNum number 小节号 (1-based)
---@return number|nil beatIndex (1-based)
local function FindMeasureStartIndex(measureNum)
    local count = 0
    for i, pos in ipairs(beatMap_.beat_positions) do
        if pos == 1 then
            count = count + 1
            if count == measureNum then
                return i
            end
        end
    end
    return nil
end

--- 获取第 N 个小节首拍（downbeat）在 BGM 中的绝对时间
---@param measureNum number 小节号 (1-based)
---@return number|nil timestamp
function RhythmEngineV2.GetMeasureStartTime(measureNum)
    local idx = FindMeasureStartIndex(measureNum)
    if idx and beatMap_.beats[idx] then
        return beatMap_.beats[idx]
    end
    return nil
end

--- 获取当前小节内第 localBeat 拍的绝对时间戳
---@param localBeat number 小节内拍号 (1-4)
---@return number timestamp
local function GetBeatTimestamp(localBeat)
    local idx = state_.measureStartBeatIdx + localBeat - 1
    return beatMap_.beats[idx] or 0
end

--- 获取当前小节内第 localBeat 拍的 beat_position
---@param localBeat number
---@return number position (1-4)
local function GetBeatPosition(localBeat)
    local idx = state_.measureStartBeatIdx + localBeat - 1
    return beatMap_.beat_positions[idx] or localBeat
end

--- 开始一个小节（= 一个回合的节奏阶段）
---@param measureNum number 小节号 (1-based)
---@param opts table|nil { pianoMode, onChoiceBeatOpen, onChoiceBeatClose, onMeasureComplete, onBGMEnd, missThreshold }
function RhythmEngineV2.StartMeasure(measureNum, opts)
    opts = opts or {}

    -- 检查是否超出总拍数
    local startIdx = FindMeasureStartIndex(measureNum)
    if not startIdx then
        -- 没有更多小节了 = BGM 结束
        if state_.onBGMEnd then
            state_.onBGMEnd()
        end
        return
    end

    -- 获取判定窗口修正
    local hitHalf, perfectHalf, allPerfect = SIEngine.GetV2Windows()

    state_.active = true
    state_.paused = false
    state_.currentMeasure = measureNum
    state_.measureStartBeatIdx = startIdx

    -- 计算本小节拍数（到下一个 position=1 之前，或到结尾）
    local beatCount = 0
    for i = startIdx, #beatMap_.beat_positions do
        if i > startIdx and beatMap_.beat_positions[i] == 1 then
            break
        end
        beatCount = beatCount + 1
    end
    state_.measureBeatCount = beatCount

    state_.hitHalfWindow = hitHalf
    state_.perfectHalfWindow = perfectHalf
    state_.allHitArePerfect = allPerfect

    -- 重置拍状态
    state_.beatStates = {}
    for i = 1, beatCount do
        state_.beatStates[i] = BEAT_STATE.PENDING
    end
    state_.lastCheckedBeat = 0
    state_.hitCount = 0
    state_.perfectCount = 0
    state_.missCount = 0
    state_.missCooldown = 0
    state_.newBeatReached = nil
    state_.lastBGMTime = AudioManager.GetBGMTime()

    -- 钢琴模式设置
    state_.pianoMode = opts.pianoMode or false
    state_.choiceBeats = {}
    state_.choiceBeatCompleted = {}
    state_.choiceBeatNotified = {}
    state_.onChoiceBeatOpen = opts.onChoiceBeatOpen
    state_.onChoiceBeatClose = opts.onChoiceBeatClose

    if state_.pianoMode then
        -- 钢琴：拍2、拍4 是抉择拍
        state_.choiceBeats[2] = true
        state_.choiceBeats[4] = true
    else
        -- 普通：拍4 是抉择拍
        state_.choiceBeats[4] = true
    end

    state_.onMeasureComplete = opts.onMeasureComplete or state_.onMeasureComplete
    state_.onBGMEnd = opts.onBGMEnd or state_.onBGMEnd
    state_.missThreshold = opts.missThreshold or state_.missThreshold

    print("[RhythmEngineV2] StartMeasure " .. measureNum
        .. " startIdx=" .. startIdx
        .. " beatCount=" .. beatCount
        .. " hitWindow=±" .. string.format("%.0f", hitHalf * 1000) .. "ms"
        .. " perfectWindow=±" .. string.format("%.0f", perfectHalf * 1000) .. "ms"
        .. (allPerfect and " ALL_PERFECT" or "")
        .. (state_.pianoMode and " PIANO" or ""))

    -- preInputPending 保留（可能在引擎非活跃期间设置），由 CheckBeatWindows 在窗口开启时消费
    state_.preInputResult = nil
end

--- 暂停
function RhythmEngineV2.Pause()
    state_.paused = true
end

--- 恢复
function RhythmEngineV2.Resume()
    state_.paused = false
end

--- 是否暂停
---@return boolean
function RhythmEngineV2.IsPaused()
    return state_.paused
end

--- 是否活跃
---@return boolean
function RhythmEngineV2.IsActive()
    return state_.active
end

--- 停止
function RhythmEngineV2.Stop()
    state_.active = false
end

--- 消费预输入结果（调用一次后清空）
---@return table|nil result { hit=true, beatIndex=N, isPerfect=bool }
function RhythmEngineV2.ConsumePreInput()
    local r = state_.preInputResult
    state_.preInputResult = nil
    return r
end

-- ============================================================================
-- 判定逻辑
-- ============================================================================

--- 标记某拍为 MISS
---@param localBeat number 小节内拍号
local function MarkMiss(localBeat)
    if localBeat < 1 or localBeat > state_.measureBeatCount then return end
    if state_.beatStates[localBeat] ~= BEAT_STATE.PENDING then return end
    state_.beatStates[localBeat] = BEAT_STATE.MISS
    state_.missCount = state_.missCount + 1
    state_.missCooldown = 0.15  -- 短冷却防连锁
    print("[RhythmEngineV2] Beat " .. localBeat .. " MISS (measure " .. state_.currentMeasure .. ")")
end

--- 检测漏拍
local function CheckMissedBeats()
    local bgmTime = AudioManager.GetBGMTime()

    for i = state_.lastCheckedBeat + 1, state_.measureBeatCount do
        local beatTime = GetBeatTimestamp(i)
        local windowEnd = beatTime + state_.hitHalfWindow

        if bgmTime > windowEnd then
            -- 已过窗口
            if state_.beatStates[i] == BEAT_STATE.PENDING then
                if state_.choiceBeats[i] then
                    -- 抉择拍未完成
                    if not state_.choiceBeatCompleted[i] then
                        MarkMiss(i)
                        if state_.onChoiceBeatClose then
                            state_.onChoiceBeatClose(i, false)
                        end
                    end
                else
                    MarkMiss(i)
                end
            end
            state_.lastCheckedBeat = i
        else
            break
        end
    end
end

--- 检测拍进入判定窗口（用于通知 + 音效）
local function CheckBeatWindows()
    local bgmTime = AudioManager.GetBGMTime()

    for i = 1, state_.measureBeatCount do
        if state_.beatStates[i] ~= BEAT_STATE.PENDING then goto continue end

        local beatTime = GetBeatTimestamp(i)
        local windowStart = beatTime - state_.hitHalfWindow

        if bgmTime >= windowStart and not state_.choiceBeatNotified[i] then
            state_.choiceBeatNotified[i] = true
            state_.newBeatReached = i

            -- 预输入消费：窗口刚开且有待消费的按键 → 自动命中（非抉择拍）
            if state_.preInputPending and not state_.choiceBeats[i]
                and state_.beatStates[i] == BEAT_STATE.PENDING then
                state_.preInputPending = false
                -- 窗口刚开 = 边缘位置，只有 allHitArePerfect 时才算 PERFECT
                local isPerfect = state_.allHitArePerfect
                if isPerfect then
                    state_.beatStates[i] = BEAT_STATE.PERFECT
                    state_.perfectCount = state_.perfectCount + 1
                else
                    state_.beatStates[i] = BEAT_STATE.HIT
                end
                state_.hitCount = state_.hitCount + 1
                state_.preInputResult = { hit = true, beatIndex = i, isPerfect = isPerfect }
                print("[RhythmEngineV2] Beat " .. i .. " PRE-INPUT " .. (isPerfect and "PERFECT" or "HIT")
                    .. " (measure " .. state_.currentMeasure .. ")")
            end

            -- 钢琴模式：抉择拍窗口打开通知
            if state_.choiceBeats[i] and state_.onChoiceBeatOpen then
                state_.onChoiceBeatOpen(i)
            end
        end

        ::continue::
    end
end

--- 检查小节是否完成（所有拍都已判定）
local function CheckMeasureComplete()
    for i = 1, state_.measureBeatCount do
        if state_.beatStates[i] == BEAT_STATE.PENDING then
            return false
        end
    end
    return true
end

--- 每帧更新
---@param dt number
function RhythmEngineV2.Update(dt)
    if not state_.active or state_.paused then return end

    -- 时间跳跃检测（>1s 跳跃视为后台恢复等异常，跳过当前小节所有拍的漏拍判定）
    local bgmNow = AudioManager.GetBGMTime()
    if state_.lastBGMTime >= 0 then
        local jump = bgmNow - state_.lastBGMTime
        if jump > 1.0 or jump < -0.5 then
            print("[RhythmEngineV2] Time jump detected: " .. string.format("%.3f", jump) .. "s, re-aligning")
            -- 将所有已过窗口的 PENDING 拍标记为 MISS（不触发惩罚），然后强制完成小节
            for i = 1, state_.measureBeatCount do
                if state_.beatStates[i] == BEAT_STATE.PENDING then
                    state_.beatStates[i] = BEAT_STATE.MISS
                    state_.missCount = state_.missCount + 1
                end
            end
            state_.lastBGMTime = bgmNow
            -- 不 return，让 CheckMeasureComplete 处理完成逻辑
        end
    end
    state_.lastBGMTime = bgmNow

    -- 冷却衰减
    if state_.missCooldown > 0 then
        state_.missCooldown = state_.missCooldown - dt
    end

    -- 检测拍窗口开启
    CheckBeatWindows()

    -- 检测漏拍
    CheckMissedBeats()

    -- 检查小节完成
    if CheckMeasureComplete() then
        state_.active = false

        -- 计算跟拍成绩（排除抉择拍）
        local scoringBeats = 0
        local scoringHits = state_.hitCount
        local scoringPerfects = state_.perfectCount
        for i = 1, state_.measureBeatCount do
            if not state_.choiceBeats[i] then
                scoringBeats = scoringBeats + 1
            end
        end

        local success = true
        -- 检查 MISS 阈值（只计算跟拍拍的 miss，排除抉择拍的 auto-miss）
        local rhythmMissCount = 0
        for i = 1, state_.measureBeatCount do
            if not state_.choiceBeats[i] and state_.beatStates[i] == BEAT_STATE.MISS then
                rhythmMissCount = rhythmMissCount + 1
            end
        end
        if rhythmMissCount >= state_.missThreshold then
            success = false
        end

        -- 调用 SIEngine 钩子
        local rhythmEffects = SIEngine.OnRhythmComplete(
            success, scoringHits, scoringBeats, scoringPerfects
        )

        if state_.onMeasureComplete then
            state_.onMeasureComplete(success, state_.hitCount, state_.perfectCount, state_.missCount, rhythmEffects)
        end
    end
end

--- 找到当前 BGM 时间所在的判定窗口对应的拍（小节内）
---@return number|nil localBeat
local function FindCurrentWindowBeat()
    local bgmTime = AudioManager.GetBGMTime()
    for i = 1, state_.measureBeatCount do
        local beatTime = GetBeatTimestamp(i)
        if math.abs(bgmTime - beatTime) <= state_.hitHalfWindow then
            return i
        end
    end
    return nil
end

--- 检查是否在 PERFECT 窗口内
---@param localBeat number
---@return boolean
local function IsInPerfectWindow(localBeat)
    local bgmTime = AudioManager.GetBGMTime()
    local beatTime = GetBeatTimestamp(localBeat)
    return math.abs(bgmTime - beatTime) <= state_.perfectHalfWindow
end

--- 玩家点击跟拍
---@return boolean hit
---@return number|nil beatIndex 小节内拍号(1-4)
---@return string|nil reason "early"/"already_hit"/"choice_beat"/"cooldown"/nil
---@return boolean|nil isPerfect
function RhythmEngineV2.Hit()
    -- 教学输入封锁期间：完全忽略输入（不缓冲、不处理）
    if state_.tutorialInputBlocked then
        return false, nil, "blocked", nil
    end

    if not state_.active then
        -- 引擎未激活：标记预输入待消费（供 CheckBeatWindows 在窗口开启时自动命中）
        state_.preInputPending = true
        return false, nil, nil, nil
    end

    -- 冷却期间忽略
    if state_.missCooldown > 0 then
        return false, nil, "cooldown", nil
    end

    local windowBeat = FindCurrentWindowBeat()

    if windowBeat then
        -- 抉择拍不接受跟拍
        if state_.choiceBeats[windowBeat] then
            return false, windowBeat, "choice_beat", nil
        end

        -- 已判定
        if state_.beatStates[windowBeat] ~= BEAT_STATE.PENDING then
            return false, windowBeat, "already_hit", nil
        end

        -- 判定 PERFECT
        local isPerfect = IsInPerfectWindow(windowBeat) or state_.allHitArePerfect

        if isPerfect then
            state_.beatStates[windowBeat] = BEAT_STATE.PERFECT
            state_.perfectCount = state_.perfectCount + 1
            state_.hitCount = state_.hitCount + 1
            AudioManager.PlaySFX(AudioManager.SFX.PERFECT_JUDGE, 0.5)
            print("[RhythmEngineV2] Beat " .. windowBeat .. " PERFECT! (measure " .. state_.currentMeasure .. ")")
            return true, windowBeat, nil, true
        else
            state_.beatStates[windowBeat] = BEAT_STATE.HIT
            state_.hitCount = state_.hitCount + 1
            print("[RhythmEngineV2] Beat " .. windowBeat .. " HIT (measure " .. state_.currentMeasure .. ")")
            return true, windowBeat, nil, false
        end
    else
        -- 不在任何窗口内
        -- 找到第一个跟拍和下一个待判定的跟拍
        local firstRhythmBeat = nil
        local nextPendingRhythm = nil
        for i = 1, state_.measureBeatCount do
            if not state_.choiceBeats[i] then
                if not firstRhythmBeat then
                    firstRhythmBeat = i
                end
                if not nextPendingRhythm and state_.beatStates[i] == BEAT_STATE.PENDING then
                    nextPendingRhythm = i
                end
            end
        end

        if firstRhythmBeat and state_.beatStates[firstRhythmBeat] == BEAT_STATE.PENDING then
            -- 第一拍还没判定 → 预输入缓冲（不惩罚）
            state_.preInputPending = true
        elseif nextPendingRhythm then
            -- 第一拍已判定，后续窗口外点击 → 抢拍：标记下一个待判定拍为 MISS
            MarkMiss(nextPendingRhythm)
            return false, nextPendingRhythm, "early", nil
        end
        return false, nil, nil, nil
    end
end

--- 钢琴模式：标记抉择拍完成
---@param localBeat number 小节内拍号
---@return boolean success
function RhythmEngineV2.CompleteChoiceBeat(localBeat)
    if not state_.active then return false end
    if not state_.choiceBeats[localBeat] then return false end
    if state_.choiceBeatCompleted[localBeat] then return false end
    if state_.beatStates[localBeat] ~= BEAT_STATE.PENDING then return false end

    -- 检查是否在窗口内
    local bgmTime = AudioManager.GetBGMTime()
    local beatTime = GetBeatTimestamp(localBeat)
    if math.abs(bgmTime - beatTime) > state_.hitHalfWindow then
        return false
    end

    state_.choiceBeatCompleted[localBeat] = true
    state_.beatStates[localBeat] = BEAT_STATE.HIT
    -- 抉择拍不计入跟拍统计
    print("[RhythmEngineV2] Choice beat " .. localBeat .. " completed (measure " .. state_.currentMeasure .. ")")
    if state_.onChoiceBeatClose then
        state_.onChoiceBeatClose(localBeat, true)
    end
    return true
end

-- ============================================================================
-- 状态查询（供 UI 渲染）
-- ============================================================================

-- 预分配复用表
local cachedState_ = {
    active = false,
    currentMeasure = 0,
    totalMeasures = 0,
    measureBeatCount = 4,
    beatStates = nil,
    hitCount = 0,
    perfectCount = 0,
    missCount = 0,
    pianoMode = false,
    choiceBeats = nil,
    choiceBeatCompleted = nil,
    newBeatReached = nil,
    bgmTime = 0,
}

--- 获取当前状态
---@return table
function RhythmEngineV2.GetState()
    local newBeat = state_.newBeatReached
    state_.newBeatReached = nil

    local s = cachedState_
    s.active = state_.active
    s.currentMeasure = state_.currentMeasure
    s.totalMeasures = beatMap_.totalMeasures
    s.measureBeatCount = state_.measureBeatCount
    s.beatStates = state_.beatStates
    s.hitCount = state_.hitCount
    s.perfectCount = state_.perfectCount
    s.missCount = state_.missCount
    s.pianoMode = state_.pianoMode
    s.choiceBeats = state_.choiceBeats
    s.choiceBeatCompleted = state_.choiceBeatCompleted
    s.newBeatReached = newBeat
    s.bgmTime = AudioManager.GetBGMTime()
    s.missThreshold = state_.missThreshold
    return s
end

--- 获取可见拍列表（供律动条渲染）
--- 返回当前 BGM 时间附近的拍信息
---@param lookAhead number 提前显示秒数
---@param lookBehind number 保留已过秒数
---@return table[] { { globalIndex, timestamp, position, localBeat, measureNum, state } }
function RhythmEngineV2.GetVisibleBeats(lookAhead, lookBehind)
    local bgmTime = AudioManager.GetBGMTime()
    local result = {}
    local minTime = bgmTime - lookBehind
    local maxTime = bgmTime + lookAhead

    for i = 1, #beatMap_.beats do
        local t = beatMap_.beats[i]
        if t >= minTime and t <= maxTime then
            local pos = beatMap_.beat_positions[i] or 0

            -- 判定状态：如果在当前小节内，用实时状态；否则用默认
            local beatState = BEAT_STATE.PENDING
            local localBeat = i - state_.measureStartBeatIdx + 1
            if localBeat >= 1 and localBeat <= state_.measureBeatCount then
                beatState = state_.beatStates[localBeat] or BEAT_STATE.PENDING
            elseif t < bgmTime - lookBehind * 0.5 then
                -- 已过的小节，默认显示为已完成
                beatState = BEAT_STATE.HIT
            end

            -- 判断是否是抉择拍
            local isChoice = false
            if state_.pianoMode then
                isChoice = (pos == 2 or pos == 4)
            else
                isChoice = (pos == 4)
            end

            -- 计算拍所属小节号
            local beatMeasure = 0
            local cnt = 0
            for j = 1, i do
                if beatMap_.beat_positions[j] == 1 then
                    cnt = cnt + 1
                end
            end
            beatMeasure = cnt

            table.insert(result, {
                globalIndex = i,
                timestamp = t,
                position = pos,         -- 小节内位置(1-4)
                localBeat = localBeat,
                measureNum = beatMeasure,  -- 所属小节号(1-based)
                state = beatState,
                isChoice = isChoice,
            })
        end
        if t > maxTime then break end
    end

    return result
end

--- 获取当前段落信息（intro/verse/chorus/bridge/outro）
---@return table|nil { start, end, label }
function RhythmEngineV2.GetCurrentSegment()
    local bgmTime = AudioManager.GetBGMTime()
    for _, seg in ipairs(beatMap_.segments) do
        local s = seg.start or seg["start"]
        local e = seg["end"]
        if s and e and bgmTime >= s and bgmTime < e then
            return seg
        end
    end
    return nil
end

--- BGM 是否已结束（所有拍用完）
---@return boolean
function RhythmEngineV2.IsBGMEnded()
    if #beatMap_.beats == 0 then return false end
    local lastBeat = beatMap_.beats[#beatMap_.beats]
    return AudioManager.GetBGMTime() > lastBeat + 1.0
end

--- 获取节拍图数据（供外部查询）
---@return table
function RhythmEngineV2.GetBeatMap()
    return beatMap_
end

--- 检查当前是否有跟拍拍（非抉择拍）在判定窗口内
---@return boolean inWindow
---@return number|nil localBeat
function RhythmEngineV2.IsInHitWindow()
    if not state_.active or state_.paused then return false, nil end
    local beat = FindCurrentWindowBeat()
    if beat and not state_.choiceBeats[beat] and state_.beatStates[beat] == BEAT_STATE.PENDING then
        return true, beat
    end
    return false, nil
end

--- 获取指定小节的起始时间戳（秒）
---@param measureNum number 小节号 (1-based)
---@return number|nil timestamp
function RhythmEngineV2.GetMeasureStartTime(measureNum)
    local startIdx = FindMeasureStartIndex(measureNum)
    if not startIdx then return nil end
    return beatMap_.beats[startIdx]
end

--- 获取一拍的时长（秒）
---@return number
function RhythmEngineV2.GetBeatDuration()
    if beatMap_.bpm <= 0 then return 0.55 end
    return 60 / beatMap_.bpm
end

--- 获取当前小节指定拍的绝对时间戳和状态（供教学系统查询）
---@param localBeat number 小节内拍号 (1-4)
---@return number|nil timestamp
---@return string|nil beatState
---@return boolean isChoice
function RhythmEngineV2.GetBeatInfo(localBeat)
    if not state_.active then return nil, nil, false end
    if localBeat < 1 or localBeat > state_.measureBeatCount then return nil, nil, false end
    local idx = state_.measureStartBeatIdx + localBeat - 1
    local ts = beatMap_.beats[idx]
    local st = state_.beatStates[localBeat]
    local isChoice = state_.choiceBeats[localBeat] or false
    return ts, st, isChoice
end

--- 获取判定半窗口（秒）
---@return number hitHalfWindow
function RhythmEngineV2.GetHitHalfWindow()
    return state_.hitHalfWindow or 0.120
end

function RhythmEngineV2.GetPerfectHalfWindow()
    return state_.perfectHalfWindow or 0.050
end

--- 教学输入封锁：封锁所有节奏输入并清除预输入缓冲
---@param blocked boolean
function RhythmEngineV2.SetTutorialInputBlock(blocked)
    state_.tutorialInputBlocked = blocked
    if blocked then
        -- 清除预输入缓冲，防止已缓冲的按键在解锁后被消费
        state_.preInputPending = false
        state_.preInputResult = nil
    end
end

return RhythmEngineV2

