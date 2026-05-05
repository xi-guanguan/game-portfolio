-- world/Camera.lua — 摄像机平滑跟随
local IsoEngine = require "core.IsoEngine"

local M = {}

M.x = 0
M.y = 0

local SMOOTH_FACTOR = 5   -- 越大越紧跟

--- 初始化：直接对准目标位置
---@param col number  目标网格列
---@param row number  目标网格行
function M.Init(col, row)
    M.x, M.y = IsoEngine.GridToScreen(col, row)
end

--- 每帧平滑跟随目标
---@param dt number
---@param col number  目标网格列
---@param row number  目标网格行
function M.Update(dt, col, row)
    local tx, ty = IsoEngine.GridToScreen(col, row)
    local s = 1 - math.exp(-SMOOTH_FACTOR * dt)
    M.x = M.x + (tx - M.x) * s
    M.y = M.y + (ty - M.y) * s
end

return M
