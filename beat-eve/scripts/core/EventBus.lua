-- ============================================================================
-- EventBus - 简易事件总线（模块间通信）
-- ============================================================================

local EventBus = {}
local listeners_ = {}

--- 订阅事件
---@param event string
---@param callback function
---@return number listenerId
function EventBus.On(event, callback)
    if not listeners_[event] then
        listeners_[event] = {}
    end
    local id = #listeners_[event] + 1
    listeners_[event][id] = callback
    return id
end

--- 发送事件
---@param event string
---@param ... any
function EventBus.Emit(event, ...)
    if not listeners_[event] then return end
    for _, cb in pairs(listeners_[event]) do
        cb(...)
    end
end

--- 移除指定事件的所有监听
---@param event string
function EventBus.Off(event)
    listeners_[event] = nil
end

--- 清除所有监听
function EventBus.Clear()
    listeners_ = {}
end

return EventBus

