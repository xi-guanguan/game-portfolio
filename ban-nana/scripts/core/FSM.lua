-- core/FSM.lua — 通用有限状态机
--
-- 用法：
--   local fsm = FSM.New({
--       initial = "idle",
--       states  = {
--           idle = {
--               enter  = function(self, prev) ... end,
--               update = function(self, dt) ... end,
--               exit   = function(self, next) ... end,
--           },
--           walk = { ... },
--       },
--   })
--   fsm:Update(dt)
--   fsm:Transition("walk")
--
local M = {}
M.__index = M

---@param def table  { initial: string, states: table<string, StateHandlers> }
---@return table
function M.New(def)
    local self = setmetatable({}, M)
    self.states  = def.states or {}
    self.current = def.initial or "idle"
    self.data    = def.data or {}

    -- 调用初始状态 enter
    local s = self.states[self.current]
    if s and s.enter then s.enter(self, nil) end

    return self
end

--- 切换状态
---@param name string
function M:Transition(name)
    if name == self.current then return end
    local old = self.states[self.current]
    if old and old.exit then old.exit(self, name) end

    local prev = self.current
    self.current = name

    local new = self.states[name]
    if new and new.enter then new.enter(self, prev) end
end

--- 每帧更新
---@param dt number
function M:Update(dt)
    local s = self.states[self.current]
    if s and s.update then s.update(self, dt) end
end

--- 获取当前状态名
---@return string
function M:GetState()
    return self.current
end

return M
