-- systems/CarrySystem.lua — 搬运 / 拾取 / 放置
local M = {}

local PICKUP_RADIUS = 1.5
local DROP_RADIUS   = 1.5
local DROP_INTERVAL = 0.3

local dropTimer = 0

--- 每帧更新：自动拾取（移动中）+ 自动上架（静止时）
---@param dt number
---@param player table   entities/Player
---@param map table      world/Map
function M.Update(dt, player, map)
    -- ── 路过自动拾取 ──
    if player.moving and player.carrying < player.maxCarry then
        if map.TryHarvest(player.col, player.row, PICKUP_RADIUS) then
            player.carrying = player.carrying + 1
        end
    end

    -- ── 停下自动上架 ──
    if not player.moving and player.carrying > 0 then
        dropTimer = dropTimer + dt
        if dropTimer >= DROP_INTERVAL then
            dropTimer = dropTimer - DROP_INTERVAL
            if map.TryPlaceOnShelf(player.col, player.row, DROP_RADIUS) then
                player.carrying = player.carrying - 1
            end
        end
    else
        dropTimer = 0
    end
end

function M.Reset()
    dropTimer = 0
end

return M
