-- world/Map.lua — 地图数据 + 作物 + 货架 + 地面渲染
local IsoEngine = require "core.IsoEngine"
local GameTheme = require "core.GameTheme"

local M = {}

-- ══ NanoVG + 图片引用（由 Init 注入） ══
local vg_  = nil
local IMG_ = nil

-- ══ 瓦片类型 ══
local SHOP = 1
local PATH = 2
local FARM = 3
local SOIL = 4

-- ══ 瓦片配色 ══
local TileColors = {
    [SHOP] = {
        fill  = {245, 230, 200},
        shade = {230, 215, 185},
        edge  = {210, 195, 165, 40},
    },
    [PATH] = {
        fill  = {235, 220, 190},
        shade = {215, 200, 170},
        edge  = {195, 180, 150, 40},
    },
    [FARM] = {
        fill  = {126, 200, 80},
        shade = {100, 170, 60},
        edge  = {80, 140, 40, 30},
    },
    [SOIL] = {
        fill  = {160, 120, 70},
        shade = {139, 111, 71},
        edge  = {110, 85, 50, 50},
    },
}

-- ══ 作物阶段 ══
M.STAGE_EMPTY    = 0
M.STAGE_SEEDLING = 1
M.STAGE_GROWING  = 2
M.STAGE_MATURE   = 3

local GROWTH_TIME = 5.0

-- ══ 运行时数据 ══
M.grid    = {}
M.crops   = {}
M.shelves = {}

-- ══ 作物精灵配置 ══
local CROP_SIZES = {
    [1] = {w = 40,  h = 40},   -- SEEDLING
    [2] = {w = 72,  h = 72},   -- GROWING
    [3] = {w = 100, h = 100},  -- MATURE
}
local CROP_IMG_KEYS = {
    [1] = "cropSeedling",
    [2] = "cropGrowing",
    [3] = "cropMature",
}

-- ══ 货架精灵配置 ══
local SHELF_W          = 80
local SHELF_H          = 80
local BANANA_ICON_SIZE = 20

-- ════════════════════════════════════════════
-- 初始化
-- ════════════════════════════════════════════
function M.Init(nvgCtx, imgTable)
    vg_  = nvgCtx
    IMG_ = imgTable

    -- 构建网格
    for row = 1, IsoEngine.ROWS do
        M.grid[row] = {}
        for col = 1, IsoEngine.COLS do
            if row <= 3 then
                M.grid[row][col] = SHOP
            elseif row == 4 then
                M.grid[row][col] = PATH
            else
                if col >= 2 and col <= 5 and row >= 6 and row <= 7 then
                    M.grid[row][col] = SOIL
                else
                    M.grid[row][col] = FARM
                end
            end
        end
    end

    -- 初始作物
    M.crops = {
        {col = 2, row = 6, stage = M.STAGE_MATURE,  timer = 0},
        {col = 4, row = 6, stage = M.STAGE_MATURE,  timer = 0},
        {col = 3, row = 7, stage = M.STAGE_GROWING, timer = 0},
        {col = 5, row = 7, stage = M.STAGE_MATURE,  timer = 0},
    }

    -- 初始货架
    M.shelves = {
        {
            col          = 6,
            row          = 2,
            items        = 0,
            maxItems     = 6,
            sellTimer    = 0,
            sellInterval = 3.0,
            sellPrice    = 5,
        },
    }
end

-- ════════════════════════════════════════════
-- 逻辑更新
-- ════════════════════════════════════════════

--- 作物生长
function M.Update(dt)
    for _, crop in ipairs(M.crops) do
        if crop.stage > M.STAGE_EMPTY and crop.stage < M.STAGE_MATURE then
            crop.timer = crop.timer + dt
            if crop.timer >= GROWTH_TIME then
                crop.timer = 0
                crop.stage = crop.stage + 1
            end
        end
    end
end

--- 尝试收割（半径内第一个成熟作物）
---@return boolean
function M.TryHarvest(col, row, radius)
    for _, crop in ipairs(M.crops) do
        if crop.stage == M.STAGE_MATURE then
            local dc, dr = col - crop.col, row - crop.row
            if math.sqrt(dc * dc + dr * dr) < radius then
                crop.stage = M.STAGE_SEEDLING
                crop.timer = 0
                return true
            end
        end
    end
    return false
end

--- 尝试上架（半径内第一个未满货架）
---@return boolean
function M.TryPlaceOnShelf(col, row, radius)
    for _, shelf in ipairs(M.shelves) do
        if shelf.items < shelf.maxItems then
            local dc, dr = col - shelf.col, row - shelf.row
            if math.sqrt(dc * dc + dr * dr) < radius then
                shelf.items = shelf.items + 1
                return true
            end
        end
    end
    return false
end

-- ════════════════════════════════════════════
-- 渲染：地面
-- ════════════════════════════════════════════
function M.DrawGround(vg, camX, camY, cx, cy)
    for row = 1, IsoEngine.ROWS do
        for col = 1, IsoEngine.COLS do
            local sx, sy = IsoEngine.GridToScreen(col, row)
            local tc = TileColors[M.grid[row][col]] or TileColors[SHOP]
            IsoEngine.DrawIsoTile(vg, sx - camX + cx, sy - camY + cy, tc)
        end
    end
end

-- ════════════════════════════════════════════
-- 渲染：作物
-- ════════════════════════════════════════════
function M.DrawCrop(vg, crop, camX, camY, cx, cy)
    if crop.stage == M.STAGE_EMPTY then return end
    local sx, sy = IsoEngine.GridToScreen(crop.col, crop.row)
    local vx = sx - camX + cx
    local vy = sy - camY + cy

    local size   = CROP_SIZES[crop.stage]
    local imgKey = CROP_IMG_KEYS[crop.stage]
    local handle = IMG_ and IMG_[imgKey]

    -- 投地阴影
    IsoEngine.DrawGroundShadow(vg, vx, vy, size.w * 0.25, size.w * 0.25 * 0.35, 80)

    -- 精灵（底部中心对齐瓦片中心）
    local spriteCY = vy - size.h / 2 + 4
    IsoEngine.DrawSprite(vg, handle, vx, spriteCY, size.w, size.h)

    -- 成熟光晕
    if crop.stage == M.STAGE_MATURE then
        nvgBeginPath(vg)
        nvgCircle(vg, vx, spriteCY, size.w * 0.55)
        nvgFillColor(vg, nvgRGBA(255, 220, 40, 18))
        nvgFill(vg)
    end
end

-- ════════════════════════════════════════════
-- 渲染：货架
-- ════════════════════════════════════════════
function M.DrawShelf(vg, shelf, camX, camY, cx, cy)
    local sx, sy = IsoEngine.GridToScreen(shelf.col, shelf.row)
    local vx = sx - camX + cx
    local vy = sy - camY + cy

    IsoEngine.DrawGroundShadow(vg, vx, vy, 28, 8, 80)

    -- 货架精灵
    local shelfCY = vy - SHELF_H / 2 + 4
    IsoEngine.DrawSprite(vg, IMG_ and IMG_.shelf, vx, shelfCY, SHELF_W, SHELF_H)

    -- 架上香蕉（小图标排列）
    if shelf.items > 0 and IMG_ and IMG_.banana then
        for i = 1, shelf.items do
            local bx = vx - 14 + ((i - 1) % 3) * 14
            local by = vy - SHELF_H + 20 + math.floor((i - 1) / 3) * 14
            IsoEngine.DrawSprite(vg, IMG_.banana, bx, by, BANANA_ICON_SIZE, BANANA_ICON_SIZE)
        end
    end

    -- 数量标签
    nvgFontFace(vg, "sans")
    nvgFontSize(vg, 16)
    nvgTextAlign(vg, NVG_ALIGN_CENTER + NVG_ALIGN_TOP)
    nvgFillColor(vg, GameTheme.rgba(GameTheme.textPrimary, 200))
    nvgText(vg, vx, vy + 16, shelf.items .. "/" .. shelf.maxItems)
end

return M
