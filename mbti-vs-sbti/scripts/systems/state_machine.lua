-- ============================================================================
-- S1 游戏状态机 (Game State Machine)
-- v0.6.0: TITLE → GAME_INIT → DEPLOY(波1) → BATTLE → WAVE_CLEAR → QUIZ → TALENT_PICK → BATTLE → ...
-- ============================================================================

local M = {}

-- 状态枚举 (v0.6.0: 移除 PREP，新增 DEPLOY + QUIZ)
M.STATES = {
    TITLE       = "TITLE",
    GAME_INIT   = "GAME_INIT",
    DEPLOY      = "DEPLOY",       -- 初始部署（仅波1）
    BATTLE      = "BATTLE",
    WAVE_CLEAR  = "WAVE_CLEAR",
    QUIZ        = "QUIZ",         -- 答题（每波1题）
    TALENT_PICK = "TALENT_PICK",
    GAME_OVER   = "GAME_OVER",
    SETTLEMENT  = "SETTLEMENT",
}

-- 当前状态
local currentState = M.STATES.TITLE
local stateTimer = 0          -- 当前状态持续时间
local stateData = {}          -- 状态私有数据

-- 事件回调表
local listeners = {}

-- ============================================================================
-- 事件系统
-- ============================================================================

--- 注册状态变更监听
---@param event string 事件名: "onEnter", "onExit", "onUpdate"
---@param callback function
function M.on(event, callback)
    if not listeners[event] then
        listeners[event] = {}
    end
    table.insert(listeners[event], callback)
end

--- 触发事件
local function emit(event, ...)
    if listeners[event] then
        for _, cb in ipairs(listeners[event]) do
            cb(...)
        end
    end
end

-- ============================================================================
-- 状态切换
-- ============================================================================

--- 获取当前状态
---@return string
function M.getState()
    return currentState
end

--- 获取状态持续时间
---@return number
function M.getStateTimer()
    return stateTimer
end

--- 获取状态数据
---@return table
function M.getStateData()
    return stateData
end

--- 切换状态
---@param newState string
---@param data table|nil 传入新状态的数据
function M.transition(newState, data)
    local oldState = currentState
    print(string.format("[StateMachine] %s → %s", oldState, newState))

    -- 触发退出回调
    emit("onExit", oldState, newState)
    emit("onExit:" .. oldState, newState)

    -- 更新状态
    currentState = newState
    stateTimer = 0
    stateData = data or {}

    -- 触发进入回调
    emit("onEnter", newState, oldState)
    emit("onEnter:" .. newState, oldState, stateData)
end

--- 更新（每帧调用）
---@param dt number
function M.update(dt)
    stateTimer = stateTimer + dt
    emit("onUpdate", currentState, dt, stateTimer)
    emit("onUpdate:" .. currentState, dt, stateTimer)
end

--- 重置状态机
function M.reset()
    currentState = M.STATES.TITLE
    stateTimer = 0
    stateData = {}
    listeners = {}
    print("[StateMachine] Reset")
end

--- 判断当前是否为指定状态
---@param state string
---@return boolean
function M.is(state)
    return currentState == state
end

return M
