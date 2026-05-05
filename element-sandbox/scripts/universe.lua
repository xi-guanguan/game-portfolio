-------------------------------------------------------------------------------
-- universe.lua  --  Sandspiel core framework (1:1 port from lib.rs + utils.rs)
--
-- Exports: Species, EMPTY_CELL, Wind, Cell, Universe, SandApi,
--          adjacency_left, adjacency_right, join_dy_dx, split_dy_dx
-------------------------------------------------------------------------------

local M = {}

---------------------------------------------------------------------------
-- Forward declarations
---------------------------------------------------------------------------

---@class SandApi
---@field x integer
---@field y integer
---@field universe Universe
local SandApi = {}
SandApi.__index = SandApi

---------------------------------------------------------------------------
-- Species enum (values match sand.glsl / species.rs)
---------------------------------------------------------------------------
local Species = {
    Empty  = 0,
    Wall   = 1,
    Sand   = 2,
    Water  = 3,
    Gas    = 4,
    Cloner = 5,
    Fire   = 6,
    Wood   = 7,
    Lava   = 8,
    Ice    = 9,
    -- 10 is skipped in the original
    Plant  = 11,
    Acid   = 12,
    Stone  = 13,
    Dust   = 14,
    Mite   = 15,
    Oil    = 16,
    Rocket = 17,
    Fungus = 18,
    Seed   = 19,
}
M.Species = Species

---------------------------------------------------------------------------
-- Helpers: direction utilities (from utils.rs)
---------------------------------------------------------------------------

--- Rotate direction 45 degrees clockwise
---@param dx integer
---@param dy integer
---@return integer, integer
function M.adjacency_right(dx, dy)
    if dx ==  0 and dy ==  1 then return  1,  1 end
    if dx ==  1 and dy ==  1 then return  1,  0 end
    if dx ==  1 and dy ==  0 then return  1, -1 end
    if dx ==  1 and dy == -1 then return  0, -1 end
    if dx ==  0 and dy == -1 then return -1, -1 end
    if dx == -1 and dy == -1 then return -1,  0 end
    if dx == -1 and dy ==  0 then return -1,  1 end
    if dx == -1 and dy ==  1 then return  0,  1 end
    return 0, 0
end

--- Rotate direction 45 degrees counter-clockwise
---@param dx integer
---@param dy integer
---@return integer, integer
function M.adjacency_left(dx, dy)
    if dx ==  0 and dy ==  1 then return -1,  1 end
    if dx ==  1 and dy ==  1 then return  0,  1 end
    if dx ==  1 and dy ==  0 then return  1,  1 end
    if dx ==  1 and dy == -1 then return  1,  0 end
    if dx ==  0 and dy == -1 then return  1, -1 end
    if dx == -1 and dy == -1 then return  0, -1 end
    if dx == -1 and dy ==  0 then return -1, -1 end
    if dx == -1 and dy ==  1 then return -1,  0 end
    return 0, 0
end

--- Encode direction into a single byte: (dx+1)*3 + (dy+1)
---@param dx integer
---@param dy integer
---@return integer
function M.join_dy_dx(dx, dy)
    return ((dx + 1) * 3) + (dy + 1)
end

--- Decode direction from a single byte
---@param s integer
---@return integer, integer
function M.split_dy_dx(s)
    local dx = math.floor(s / 3) - 1
    local dy = (s % 3) - 1
    return dx, dy
end

-- Wind constructors removed: winds/burns use SoA flat arrays now
-- (windDx[], windDy[], windPressure[], windDensity[], burn* likewise)

---------------------------------------------------------------------------
-- Cell constructors
---------------------------------------------------------------------------

local EMPTY_CELL = {
    species = Species.Empty,
    ra      = 0,
    rb      = 0,
    clock   = 0,
}
M.EMPTY_CELL = EMPTY_CELL

--- Create a new Cell table with random ra (matching Rust Cell::new)
---@param species integer
---@return table
function M.new_cell(species)
    return {
        species = species,
        ra      = 100 + math.random(0, 49),
        rb      = 0,
        clock   = 0,
    }
end

--- Copy a cell (field-by-field, matches Rust Copy semantics)
---@param c table
---@return table
function M.copy_cell(c)
    return {
        species = c.species,
        ra      = c.ra,
        rb      = c.rb,
        clock   = c.clock,
    }
end

--- Copy an EMPTY_CELL (fast path)
---@return table
function M.empty_cell()
    return {
        species = Species.Empty,
        ra      = 0,
        rb      = 0,
        clock   = 0,
    }
end

---------------------------------------------------------------------------
-- rand_vec / rand_vec_8 lookup tables (avoid per-call branching)
---------------------------------------------------------------------------
local RAND_VEC_TABLE = {
    { 1,  1}, { 1,  0}, { 1, -1},
    { 0, -1}, {-1, -1}, {-1,  0},
    {-1,  1}, { 0,  1}, { 0,  0},
}

local RAND_VEC_8_TABLE = {
    { 1,  1}, { 1,  0}, { 1, -1},
    { 0, -1}, {-1, -1}, {-1,  0},
    {-1,  1}, { 0,  1},
}

---------------------------------------------------------------------------
-- Wind threshold per species (for blow_wind)
---------------------------------------------------------------------------
local WIND_THRESHOLD = {
    [Species.Empty]  = 500,
    [Species.Wall]   = 500,
    [Species.Cloner] = 500,
    [Species.Stone]  = 70,
    [Species.Wood]   = 70,
    [Species.Plant]  = 60,
    [Species.Lava]   = 60,
    [Species.Ice]    = 60,
    [Species.Fungus] = 54,
    [Species.Oil]    = 50,
    [Species.Seed]   = 35,
    [Species.Sand]   = 30,
    [Species.Mite]   = 30,
    [Species.Rocket] = 30,
    [Species.Dust]   = 10,
    [Species.Fire]   = 5,
    [Species.Gas]    = 5,
}
local DEFAULT_WIND_THRESHOLD = 40  -- Water, Acid, and any unlisted

---------------------------------------------------------------------------
-- "Liftable by wind" set (for the extra dy=-2 check in blow_wind)
---------------------------------------------------------------------------
local LIFTABLE = {
    [Species.Sand]   = true,
    [Species.Water]  = true,
    [Species.Lava]   = true,
    [Species.Acid]   = true,
    [Species.Mite]   = true,
    [Species.Dust]   = true,
    [Species.Oil]    = true,
    [Species.Rocket] = true,
}

---------------------------------------------------------------------------
-- Universe class
---------------------------------------------------------------------------

---@class Universe
local Universe = {}
Universe.__index = Universe

--- Create a new Universe
---@param width integer
---@param height integer
---@return Universe
function Universe.new(width, height)
    local total = width * height
    local cells = {}
    -- SoA flat arrays for winds (8 arrays total)
    local windDx = {}
    local windDy = {}
    local windPressure = {}
    local windDensity = {}
    local burnDx = {}
    local burnDy = {}
    local burnPressure = {}
    local burnDensity = {}
    for i = 1, total do
        cells[i] = M.empty_cell()
        windDx[i] = 126          -- neutral velocity (no wind)
        windDy[i] = 126
        windPressure[i] = 0
        windDensity[i] = 0
        burnDx[i] = 0
        burnDy[i] = 0
        burnPressure[i] = 0
        burnDensity[i] = 0
    end
    local self = setmetatable({}, Universe)
    self.width        = width
    self.height       = height
    self.cells        = cells
    self.windDx       = windDx
    self.windDy       = windDy
    self.windPressure = windPressure
    self.windDensity  = windDensity
    self.burnDx       = burnDx
    self.burnDy       = burnDy
    self.burnPressure = burnPressure
    self.burnDensity  = burnDensity
    self.generation   = 0
    -- updaters table will be set externally by main.lua
    -- mapping: species_id -> function(cell, api)
    self.updaters     = nil
    -- Undo stack (matching original: VecDeque<Vec<Cell>>, max 50)
    self.undo_stack   = {}
    self.undo_max     = 50
    self.hasBurns     = false   -- set by set_fluid(), cleared by fluid.step()
    self.windActive   = false   -- set by fluid.step() when wind/pressure detected
    return self
end

--- Column-major index (0-based coords -> 1-based Lua array)
---@param x integer  0-based column
---@param y integer  0-based row
---@return integer   1-based index
function Universe:get_index(x, y)
    return x * self.height + y + 1
end

--- Get a copy of the cell at (x,y)
---@param x integer
---@param y integer
---@return table
function Universe:get_cell(x, y)
    local i = self.width > 0 and (x * self.height + y + 1) or 1
    local c = self.cells[i]
    return {
        species = c.species,
        ra      = c.ra,
        rb      = c.rb,
        clock   = c.clock,
    }
end

--- Get wind at (x,y) — returns 4 values (SoA)
---@param x integer
---@param y integer
---@return integer dx, integer dy, integer pressure, integer density
function Universe:get_wind(x, y)
    local idx = x * self.height + y + 1
    return self.windDx[idx], self.windDy[idx], self.windPressure[idx], self.windDensity[idx]
end

--- Reset all cells to empty AND clear wind/burn arrays
function Universe:reset()
    local total = self.width * self.height
    for i = 1, total do
        local c = self.cells[i]
        c.species = Species.Empty
        c.ra      = 0
        c.rb      = 0
        c.clock   = 0
        -- Clear wind arrays (prevents fluid.step from running on empty grid)
        self.windDx[i] = 126   -- neutral velocity
        self.windDy[i] = 126
        self.windPressure[i] = 0
        self.windDensity[i] = 0
        self.burnDx[i] = 0
        self.burnDy[i] = 0
        self.burnPressure[i] = 0
        self.burnDensity[i] = 0
    end
    self.windActive = false
    self.hasBurns = false
end

--- Save current cells snapshot to undo stack (matching Rust push_undo)
function Universe:push_undo()
    local total = self.width * self.height
    local snapshot = {}
    local cells = self.cells
    for i = 1, total do
        local c = cells[i]
        snapshot[i] = { species = c.species, ra = c.ra, rb = c.rb, clock = c.clock }
    end
    table.insert(self.undo_stack, 1, snapshot)
    -- Truncate to max size
    while #self.undo_stack > self.undo_max do
        self.undo_stack[#self.undo_stack] = nil
    end
end

--- Restore cells from the most recent undo snapshot (matching Rust pop_undo)
---@return boolean  true if restored, false if stack empty
function Universe:pop_undo()
    if #self.undo_stack == 0 then return false end
    local snapshot = table.remove(self.undo_stack, 1)
    local cells = self.cells
    for i = 1, #snapshot do
        local s = snapshot[i]
        local c = cells[i]
        c.species = s.species
        c.ra      = s.ra
        c.rb      = s.rb
        c.clock   = s.clock
    end
    return true
end

--- Clear all undo snapshots (matching Rust flush_undos)
function Universe:flush_undos()
    self.undo_stack = {}
end

---------------------------------------------------------------------------
-- blow_wind (static-style, operates via SandApi)
---------------------------------------------------------------------------

---@param cell table     copy of cell
---@param wDx integer    wind dx from SoA
---@param wDy integer    wind dy from SoA
---@param api  table     SandApi instance
local function blow_wind(cell, wDx, wDy, api)
    -- skip if already updated this generation
    if (cell.clock - api.universe.generation) % 256 == 1 then
        return
    end
    if cell.species == Species.Empty then
        return
    end

    local threshold = WIND_THRESHOLD[cell.species] or DEFAULT_WIND_THRESHOLD

    -- NOTE: Rust code swaps dx/dy from wind: wx = wind.dy - 126, wy = wind.dx - 126
    local wx = wDy - 126
    local wy = wDx - 126

    local dx = 0
    local dy = 0
    if wx > threshold then dx =  1 end
    if wx < -threshold then dx = -1 end
    if wy > threshold then dy =  1 end
    if wy < -threshold then dy = -1 end

    if (dx ~= 0 or dy ~= 0) and api:get(dx, dy).species == Species.Empty then
        api:set(0, 0, M.empty_cell())
        -- extra lift for certain species
        if dy == -1
            and LIFTABLE[cell.species]
            and api:get(dx, -2).species == Species.Empty
        then
            dy = -2
        end
        api:set(dx, dy, cell)
    end
end

---------------------------------------------------------------------------
-- update_cell (static-style)
---------------------------------------------------------------------------

---@param cell table      copy of cell
---@param api  table      SandApi instance
---@param updaters table  species_id -> function(cell, api)
local function update_cell(cell, api, updaters)
    -- skip if already updated this generation
    if (cell.clock - api.universe.generation) % 256 == 1 then
        return
    end
    local fn = updaters[cell.species]
    if fn then
        fn(cell, api)
    end
end

---------------------------------------------------------------------------
-- Universe:tick()
---------------------------------------------------------------------------

function Universe:tick()
    local w = self.width
    local h = self.height
    local cells = self.cells
    local wDx = self.windDx
    local wDy = self.windDy
    local updaters = self.updaters
    local emptySpecies = Species.Empty
    local wallSpecies = Species.Wall

    -- Pre-compute generation+1 for clock stamps (matches api:set behavior)
    local genPlus1 = (self.generation + 1) % 256

    -- Pass 1: blow_wind INLINED (eliminates ~18k function calls per tick)
    for x = 0, w - 1 do
        local colBase = x * h + 1
        for y = 0, h - 1 do  -- top to bottom (matches Rust: 0..height)
            local idx = colBase + y
            local src = cells[idx]
            local sp = src.species
            -- Skip empty and already-updated cells
            if sp ~= emptySpecies and src.clock ~= genPlus1 then
                -- Wind direction (Rust swaps dx/dy: wx = wDy - 126)
                local wx = wDy[idx] - 126
                local wy = wDx[idx] - 126
                local threshold = WIND_THRESHOLD[sp] or DEFAULT_WIND_THRESHOLD
                local wdx = 0
                local wdy = 0
                if wx > threshold then wdx = 1 elseif wx < -threshold then wdx = -1 end
                if wy > threshold then wdy = 1 elseif wy < -threshold then wdy = -1 end

                if wdx ~= 0 or wdy ~= 0 then
                    local nx = x + wdx
                    local ny = y + wdy
                    if nx >= 0 and nx < w and ny >= 0 and ny < h then
                        local tgtIdx = nx * h + ny + 1
                        if cells[tgtIdx].species == emptySpecies then
                            local origRa = src.ra
                            local origRb = src.rb
                            -- Extra lift for liftable species going up
                            if wdy == -1 and LIFTABLE[sp] then
                                local ny2 = y - 2
                                if ny2 >= 0 and cells[nx * h + ny2 + 1].species == emptySpecies then
                                    tgtIdx = nx * h + ny2 + 1
                                end
                            end
                            -- Clear source cell
                            src.species = emptySpecies
                            src.ra = 0
                            src.rb = 0
                            src.clock = genPlus1
                            -- Write target cell
                            local tgt = cells[tgtIdx]
                            tgt.species = sp
                            tgt.ra = origRa
                            tgt.rb = origRb
                            tgt.clock = genPlus1
                        end
                    end
                end
            end
        end
    end

    -- Increment generation (u8 wrapping)
    self.generation = (self.generation + 1) % 256

    -- Pass 2: update cells (burns clear moved to fluid.step Phase 1)
    local gen = self.generation
    local evenGen = (gen % 2 == 0)
    local tmpCell = { species = 0, ra = 0, rb = 0, clock = 0 }
    local tmpApi = setmetatable({ x = 0, y = 0, universe = self }, SandApi)
    for x = 0, w - 1 do
        local scanx = evenGen and (w - 1 - x) or x
        local colBase = scanx * h + 1
        for y = 0, h - 1 do  -- top to bottom (matches Rust: 0..height)
            local idx = colBase + y
            local src = cells[idx]
            local sp = src.species
            if sp ~= emptySpecies and sp ~= wallSpecies then
                -- Inline generation check: skip cells already updated this gen
                -- Avoids 4 field copies + function call overhead for moved cells
                if (src.clock - gen) % 256 ~= 1 then
                    tmpCell.species = sp
                    tmpCell.ra      = src.ra
                    tmpCell.rb      = src.rb
                    tmpCell.clock   = src.clock
                    tmpApi.x = scanx
                    tmpApi.y = y
                    local fn = updaters[sp]
                    if fn then fn(tmpCell, tmpApi) end
                end
            end
        end
    end

    -- Increment generation again (u8 wrapping)
    self.generation = (self.generation + 1) % 256
end

---------------------------------------------------------------------------
-- Universe:paint()  -- circular brush
---------------------------------------------------------------------------

---@param x integer        center x (0-based)
---@param y integer        center y (0-based)
---@param size integer     brush diameter
---@param species integer  Species enum value
function Universe:paint(x, y, size, species)
    local radius = size / 2.0
    local floor_r = math.floor(radius + 1.0)
    local ceil_r  = math.floor(radius + 1.5)
    local w = self.width
    local h = self.height
    local cells = self.cells
    local gen = self.generation

    for ddx = -floor_r, ceil_r - 1 do
        for ddy = -floor_r, ceil_r - 1 do
            if (ddx * ddx + ddy * ddy) <= radius * radius then
                local px = x + ddx
                local py = y + ddy
                if px >= 0 and px < w and py >= 0 and py < h then
                    local idx = px * h + py + 1
                    local c = cells[idx]
                    if c.species == Species.Empty or species == Species.Empty then
                        c.species = species
                        c.ra = 60
                            + size
                            + math.random(0, 29)
                            + math.abs(((gen % 127) - 60))
                        c.rb = 0
                        c.clock = gen
                    end
                end
            end
        end
    end
end

M.Universe = Universe

---------------------------------------------------------------------------
-- SandApi class
---------------------------------------------------------------------------

--- Create a new SandApi for cell at (x, y)
---@param universe Universe
---@param x integer
---@param y integer
---@return SandApi
function M.new_api(universe, x, y)
    return setmetatable({
        x = x,
        y = y,
        universe = universe,
    }, SandApi)
end

--- Wall cell returned for out-of-bounds access (reused, do NOT modify)
local OOB_WALL = { species = Species.Wall, ra = 0, rb = 0, clock = 0 }

--- Get cell at relative offset (dx, dy). Returns a SHARED reference.
--- Out-of-bounds returns a Wall cell. Callers must NOT cache the result
--- across multiple get() calls (the returned table may be reused).
---@param dx integer  -2..2
---@param dy integer  -2..2
---@return table
function SandApi:get(dx, dy)
    local nx = self.x + dx
    local ny = self.y + dy
    local u = self.universe
    if nx < 0 or nx >= u.width or ny < 0 or ny >= u.height then
        OOB_WALL.clock = u.generation
        return OOB_WALL
    end
    -- Return direct reference to cell (avoids table allocation)
    return u.cells[nx * u.height + ny + 1]
end

--- Set cell at relative offset (dx, dy). Copies fields into the target.
--- Automatically sets clock = generation + 1 (mod 256).
---@param dx integer  -2..2
---@param dy integer  -2..2
---@param v table     cell data {species, ra, rb, clock}
function SandApi:set(dx, dy, v)
    local nx = self.x + dx
    local ny = self.y + dy
    local u = self.universe
    if nx < 0 or nx >= u.width or ny < 0 or ny >= u.height then
        return
    end
    local idx = nx * u.height + ny + 1
    local c = u.cells[idx]
    c.species = v.species
    c.ra      = v.ra
    c.rb      = v.rb
    c.clock   = (u.generation + 1) % 256
end

--- Get wind/fluid at current cell position (SoA: returns 4 values)
---@return integer dx, integer dy, integer pressure, integer density
function SandApi:get_fluid()
    local idx = self.x * self.universe.height + self.y + 1
    local u = self.universe
    return u.windDx[idx], u.windDy[idx], u.windPressure[idx], u.windDensity[idx]
end

--- Set burns at current cell position (SoA: accepts 4 values)
---@param dx integer
---@param dy integer
---@param pressure integer
---@param density integer
function SandApi:set_fluid(dx, dy, pressure, density)
    local idx = self.x * self.universe.height + self.y + 1
    local u = self.universe
    u.burnDx[idx] = dx
    u.burnDy[idx] = dy
    u.burnPressure[idx] = pressure
    u.burnDensity[idx] = density
    u.hasBurns = true
end

--- Random integer in [0, n-1]
---@param n integer
---@return integer
function SandApi:rand_int(n)
    return math.random(0, n - 1)
end

--- Returns true with probability 1/n
---@param n integer
---@return boolean
function SandApi:once_in(n)
    return self:rand_int(n) == 0
end

--- Random direction: -1, 0, or 1
---@return integer
function SandApi:rand_dir()
    return (math.random(0, 999) % 3) - 1
end

--- Random direction: -1 or 1 (never 0)
---@return integer
function SandApi:rand_dir_2()
    if math.random(0, 999) % 2 == 0 then
        return -1
    else
        return 1
    end
end

--- Random direction vector from 9 possibilities (includes 0,0)
---@return integer, integer
function SandApi:rand_vec()
    local v = RAND_VEC_TABLE[(math.random(0, 1999) % 9) + 1]
    return v[1], v[2]
end

--- Random direction vector from 8 possibilities (excludes 0,0)
---@return integer, integer
function SandApi:rand_vec_8()
    local v = RAND_VEC_8_TABLE[math.random(1, 8)]
    return v[1], v[2]
end

M.SandApi = SandApi

return M
