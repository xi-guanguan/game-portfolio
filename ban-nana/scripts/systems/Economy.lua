-- systems/Economy.lua — 货架自动售卖 + 金钱管理
local M = {}

--- 货架自动售卖，返回本帧收入
---@param dt number
---@param shelves table[]  Map.shelves
---@return number earned
function M.SellFromShelves(dt, shelves)
    local earned = 0
    for _, shelf in ipairs(shelves) do
        if shelf.items > 0 then
            shelf.sellTimer = shelf.sellTimer + dt
            if shelf.sellTimer >= shelf.sellInterval then
                shelf.sellTimer = shelf.sellTimer - shelf.sellInterval
                shelf.items = shelf.items - 1
                earned = earned + shelf.sellPrice
            end
        end
    end
    return earned
end

return M
