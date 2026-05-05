-------------------------------------------------------------------------------
-- species.lua  --  Element update functions (1:1 port from species.rs)
--
-- Each function: update_xxx(cell, api)
--   cell = copy of the current cell {species, ra, rb, clock}
--   api  = SandApi instance (get/set/get_fluid/set_fluid/rand_*)
--
-- Returns: updaters table  (species_id -> function)
-------------------------------------------------------------------------------

local U = require("universe")

local Species          = U.Species
local EMPTY_CELL       = U.EMPTY_CELL
local adjacency_left   = U.adjacency_left
local adjacency_right  = U.adjacency_right
local join_dy_dx       = U.join_dy_dx
local split_dy_dx      = U.split_dy_dx
local new_cell         = U.new_cell
local empty_cell       = U.empty_cell

---------------------------------------------------------------------------
-- helpers
---------------------------------------------------------------------------

--- Create a cell table inline (avoids verbose table literal every time)
local function C(species, ra, rb)
    return { species = species, ra = ra, rb = rb or 0, clock = 0 }
end

--- Clone cell with overrides
local function cellWith(base, overrides)
    return {
        species = overrides.species or base.species,
        ra      = overrides.ra or base.ra,
        rb      = overrides.rb or base.rb,
        clock   = overrides.clock or base.clock,
    }
end

--- u8 subtract (wrapping)
local function u8sub(a, b)
    return (a - b) % 256
end

---------------------------------------------------------------------------
-- Sand
---------------------------------------------------------------------------
local function update_sand(cell, api)
    local dx = api:rand_dir_2()
    local nbr = api:get(0, 1)
    if nbr.species == Species.Empty then
        api:set(0, 0, empty_cell())
        api:set(0, 1, cell)
    elseif api:get(dx, 1).species == Species.Empty then
        api:set(0, 0, empty_cell())
        api:set(dx, 1, cell)
    elseif nbr.species == Species.Water
        or nbr.species == Species.Gas
        or nbr.species == Species.Oil
        or nbr.species == Species.Acid
    then
        api:set(0, 0, nbr)
        api:set(0, 1, cell)
    else
        api:set(0, 0, cell)
    end
end

---------------------------------------------------------------------------
-- Dust
---------------------------------------------------------------------------
local function update_dust(cell, api)
    local dx = api:rand_dir()
    local _, _, fPr, _ = api:get_fluid()

    if fPr > 120 then
        api:set(0, 0, C(Species.Fire, math.min(255, 150 + math.floor(cell.ra / 10)), 0))
        api:set_fluid(0, 0, 80, 5)
        return
    end

    local nbr = api:get(0, 1)
    if nbr.species == Species.Empty then
        api:set(0, 0, empty_cell())
        api:set(0, 1, cell)
    elseif nbr.species == Species.Water then
        api:set(0, 0, nbr)
        api:set(0, 1, cell)
    elseif api:get(dx, 1).species == Species.Empty then
        api:set(0, 0, empty_cell())
        api:set(dx, 1, cell)
    else
        api:set(0, 0, cell)
    end
end

---------------------------------------------------------------------------
-- Stone
---------------------------------------------------------------------------
local function update_stone(cell, api)
    if api:get(-1, -1).species == Species.Stone
        and api:get(1, -1).species == Species.Stone then
        return
    end

    local _, _, fPr, _ = api:get_fluid()
    if fPr > 120 and api:rand_int(1) == 0 then
        api:set(0, 0, C(Species.Sand, cell.ra, 0))
        return
    end

    local nbr = api:get(0, 1)
    local ns = nbr.species
    if ns == Species.Empty then
        api:set(0, 0, empty_cell())
        api:set(0, 1, cell)
    elseif ns == Species.Water or ns == Species.Gas
        or ns == Species.Oil or ns == Species.Acid then
        api:set(0, 0, nbr)
        api:set(0, 1, cell)
    else
        api:set(0, 0, cell)
    end
end

---------------------------------------------------------------------------
-- Water
---------------------------------------------------------------------------
local function update_water(cell, api)
    local dx = api:rand_dir()
    local below = api:get(0, 1)
    local dx1 = api:get(dx, 1)

    -- fall down
    if below.species == Species.Empty or below.species == Species.Oil then
        api:set(0, 0, below)
        local ra = cell.ra
        if api:once_in(20) then
            ra = 100 + api:rand_int(50)
        end
        api:set(0, 1, cellWith(cell, { ra = ra }))
        return
    elseif dx1.species == Species.Empty or dx1.species == Species.Oil then
        api:set(0, 0, dx1)
        api:set(dx, 1, cell)
        return
    elseif api:get(-dx, 1).species == Species.Empty then
        api:set(0, 0, empty_cell())
        api:set(-dx, 1, cell)
        return
    end

    -- horizontal flow with "opinion" system
    local left = (cell.ra % 2 == 0)
    dx = left and 1 or -1
    local dx0 = api:get(dx, 0)
    local dxd = api:get(dx * 2, 0)

    if dx0.species == Species.Empty and dxd.species == Species.Empty then
        -- scoot double
        api:set(0, 0, dxd)
        api:set(2 * dx, 0, cellWith(cell, { rb = 6 }))
        local vx, vy = api:rand_vec_8()
        local vnbr = api:get(vx, vy)
        if vnbr.species == Species.Water then
            if vnbr.ra % 2 ~= cell.ra % 2 then
                api:set(vx, vy, cellWith(cell, { ra = cell.ra }))
            end
        end
    elseif dx0.species == Species.Empty or dx0.species == Species.Oil then
        api:set(0, 0, dx0)
        api:set(dx, 0, cellWith(cell, { rb = 3 }))
        local vx, vy = api:rand_vec_8()
        local vnbr = api:get(vx, vy)
        if vnbr.species == Species.Water then
            if vnbr.ra % 2 ~= cell.ra % 2 then
                api:set(vx, vy, cellWith(cell, { ra = cell.ra }))
            end
        end
    elseif cell.rb == 0 then
        if api:get(-dx, 0).species == Species.Empty then
            -- bump direction
            api:set(0, 0, cellWith(cell, { ra = (cell.ra + dx) % 256 }))
        end
    else
        -- become less certain
        api:set(0, 0, cellWith(cell, { rb = cell.rb - 1 }))
    end
end

---------------------------------------------------------------------------
-- Oil
---------------------------------------------------------------------------
local function update_oil(cell, api)
    local rb = cell.rb
    local dx, dy = api:rand_vec()

    local new_c = { species = cell.species, ra = cell.ra, rb = cell.rb, clock = cell.clock }
    local nbr = api:get(dx, dy)

    if (rb == 0 and nbr.species == Species.Fire)
        or nbr.species == Species.Lava
        or (nbr.species == Species.Oil and nbr.rb > 1 and nbr.rb < 20)
    then
        new_c = C(Species.Oil, cell.ra, 50)
    end

    if rb > 1 then
        new_c = C(Species.Oil, cell.ra, rb - 1)
        api:set_fluid(0, 10, 10, 180)
        if rb % 4 ~= 0 and nbr.species == Species.Empty and nbr.species ~= Species.Water then
            local ra = 20 + api:rand_int(30)
            api:set(dx, dy, C(Species.Fire, ra, 0))
        end
        if nbr.species == Species.Water then
            new_c = C(Species.Oil, 50, 0)
        end
    elseif rb == 1 then
        api:set(0, 0, { species = Species.Empty, ra = cell.ra, rb = 90, clock = 0 })
        return
    end

    -- gravity + spread
    if api:get(0, 1).species == Species.Empty then
        api:set(0, 0, empty_cell())
        api:set(0, 1, new_c)
    elseif api:get(dx, 1).species == Species.Empty then
        api:set(0, 0, empty_cell())
        api:set(dx, 1, new_c)
    elseif api:get(-dx, 1).species == Species.Empty then
        api:set(0, 0, empty_cell())
        api:set(-dx, 1, new_c)
    elseif api:get(dx, 0).species == Species.Empty then
        api:set(0, 0, empty_cell())
        api:set(dx, 0, new_c)
    elseif api:get(-dx, 0).species == Species.Empty then
        api:set(0, 0, empty_cell())
        api:set(-dx, 0, new_c)
    else
        api:set(0, 0, new_c)
    end
end

---------------------------------------------------------------------------
-- Gas
---------------------------------------------------------------------------
local function update_gas(cell, api)
    local dx, dy = api:rand_vec()
    local nbr = api:get(dx, dy)

    if cell.rb == 0 then
        api:set(0, 0, cellWith(cell, { rb = 5 }))
    end

    if nbr.species == Species.Empty then
        if cell.rb < 3 then
            -- single molecule
            api:set(0, 0, empty_cell())
            api:set(dx, dy, cell)
        else
            api:set(0, 0, cellWith(cell, { rb = 1 }))
            api:set(dx, dy, cellWith(cell, { rb = cell.rb - 1 }))
        end
    elseif (dx ~= 0 or dy ~= 0) and nbr.species == Species.Gas and nbr.rb < 4 then
        api:set(0, 0, empty_cell())
        api:set(dx, dy, cellWith(cell, { rb = nbr.rb + cell.rb }))
    end
end

---------------------------------------------------------------------------
-- Cloner
---------------------------------------------------------------------------

--- Species value -> Species enum (safe transmute replacement)
local SPECIES_FROM_U8 = {}
for name, val in pairs(Species) do
    SPECIES_FROM_U8[val] = val
end

local function update_cloner(cell, api)
    local clone_species = SPECIES_FROM_U8[cell.rb] or Species.Empty
    local g = api.universe.generation

    for _, ddx in ipairs({-1, 0, 1}) do
        for _, ddy in ipairs({-1, 0, 1}) do
            if cell.rb == 0 then
                local ns = api:get(ddx, ddy).species
                if ns ~= Species.Empty and ns ~= Species.Cloner and ns ~= Species.Wall then
                    clone_species = ns
                    api:set(0, 0, { species = cell.species, ra = 200, rb = clone_species, clock = 0 })
                    -- break both loops by returning after first find
                    goto cloner_done
                end
            else
                if api:rand_int(100) > 90 and api:get(ddx, ddy).species == Species.Empty then
                    local ra = 80 + api:rand_int(30) + math.abs(((g % 127) - 60))
                    api:set(ddx, ddy, C(clone_species, ra, 0))
                    goto cloner_done
                end
            end
        end
    end
    ::cloner_done::
end

---------------------------------------------------------------------------
-- Rocket
---------------------------------------------------------------------------
local function update_rocket(cell, api)
    if cell.rb == 0 then
        -- initialize
        api:set(0, 0, cellWith(cell, { ra = 0, rb = 100 }))
        return
    end

    local clone_species
    if cell.rb ~= 100 then
        clone_species = SPECIES_FROM_U8[cell.rb] or Species.Sand
    else
        clone_species = Species.Sand
    end

    local sx, sy = api:rand_vec()
    local sample = api:get(sx, sy)

    if cell.rb == 100
        and sample.species ~= Species.Empty
        and sample.species ~= Species.Rocket
        and sample.species ~= Species.Wall
        and sample.species ~= Species.Cloner
    then
        api:set(0, 0, cellWith(cell, { ra = 1, rb = sample.species }))
        return
    end

    local ra = cell.ra

    if ra == 0 then
        -- falling (dormant)
        local dx = api:rand_dir()
        local nbr = api:get(0, 1)
        if nbr.species == Species.Empty then
            api:set(0, 0, empty_cell())
            api:set(0, 1, cell)
        elseif api:get(dx, 1).species == Species.Empty then
            api:set(0, 0, empty_cell())
            api:set(dx, 1, cell)
        elseif nbr.species == Species.Water
            or nbr.species == Species.Gas
            or nbr.species == Species.Oil
            or nbr.species == Species.Acid
        then
            api:set(0, 0, nbr)
            api:set(0, 1, cell)
        else
            api:set(0, 0, cell)
        end
    elseif ra == 1 then
        -- launch
        api:set(0, 0, cellWith(cell, { ra = 2 }))
    elseif ra == 2 then
        local rdx, rdy = api:rand_vec_8()
        local rnbr = api:get(rdx, rdy)
        if rnbr.species ~= Species.Empty then
            rdx = -rdx
            rdy = -rdy
        end
        api:set(0, 0, cellWith(cell, { ra = 100 + join_dy_dx(rdx, rdy) }))
    elseif ra > 50 then
        local fdx, fdy = split_dy_dx(cell.ra - 100)
        local fnbr = api:get(fdx, fdy * 2)

        if fnbr.species == Species.Empty
            or fnbr.species == Species.Fire
            or fnbr.species == Species.Rocket
        then
            api:set(0, 0, new_cell(clone_species))
            api:set(0, fdy, new_cell(clone_species))

            local ndx, ndy
            local rr = api:rand_int(100) % 5
            if rr == 0 then
                ndx, ndy = adjacency_left(fdx, fdy)
            elseif rr == 1 then
                ndx, ndy = adjacency_right(fdx, fdy)
            else
                ndx, ndy = fdx, fdy
            end
            api:set(fdx, fdy * 2, cellWith(cell, { ra = 100 + join_dy_dx(ndx, ndy) }))
        else
            -- fizzle
            api:set(0, 0, empty_cell())
        end
    end
end

---------------------------------------------------------------------------
-- Fire
---------------------------------------------------------------------------
local function update_fire(cell, api)
    local ra = cell.ra
    local degraded_ra = u8sub(ra, 2 + api:rand_dir())
    local degraded = { species = cell.species, ra = degraded_ra, rb = cell.rb, clock = cell.clock }

    local dx, dy = api:rand_vec()

    api:set_fluid(0, 150, 1, 120)

    local nbr_sp = api:get(dx, dy).species
    if nbr_sp == Species.Gas or nbr_sp == Species.Dust then
        api:set(dx, dy, C(Species.Fire, (150 + (dx + dy) * 10) % 256, 0))
        api:set_fluid(0, 0, 80, 40)
    end

    if ra < 5 or api:get(dx, dy).species == Species.Water then
        api:set(0, 0, empty_cell())
    elseif api:get(dx, dy).species == Species.Empty then
        api:set(0, 0, empty_cell())
        api:set(dx, dy, degraded)
    else
        api:set(0, 0, degraded)
    end
end

---------------------------------------------------------------------------
-- Lava
---------------------------------------------------------------------------
local function update_lava(cell, api)
    api:set_fluid(0, 10, 0, 60)

    local dx, dy = api:rand_vec()
    local nbr_sp = api:get(dx, dy).species

    if nbr_sp == Species.Gas or nbr_sp == Species.Dust then
        api:set(dx, dy, C(Species.Fire, (150 + (dx + dy) * 10) % 256, 0))
    end

    local sample = api:get(dx, dy)
    if sample.species == Species.Water then
        api:set(0, 0, C(Species.Stone, (150 + (dx + dy) * 10) % 256, 0))
        api:set(dx, dy, empty_cell())
    elseif api:get(0, 1).species == Species.Empty then
        api:set(0, 0, empty_cell())
        api:set(0, 1, cell)
    elseif api:get(dx, 1).species == Species.Empty then
        api:set(0, 0, empty_cell())
        api:set(dx, 1, cell)
    elseif api:get(dx, 0).species == Species.Empty then
        api:set(0, 0, empty_cell())
        api:set(dx, 0, cell)
    else
        api:set(0, 0, cell)
    end
end

---------------------------------------------------------------------------
-- Wood
---------------------------------------------------------------------------
local function update_wood(cell, api)
    local rb = cell.rb
    local dx, dy = api:rand_vec()
    local nbr_sp = api:get(dx, dy).species

    if (rb == 0 and nbr_sp == Species.Fire) or nbr_sp == Species.Lava then
        api:set(0, 0, C(Species.Wood, cell.ra, 90))
    end

    if rb > 1 then
        api:set(0, 0, C(Species.Wood, cell.ra, rb - 1))
        if rb % 4 == 0 and nbr_sp == Species.Empty then
            local ra = 30 + api:rand_int(60)
            api:set(dx, dy, C(Species.Fire, ra, 0))
        end
        if nbr_sp == Species.Water then
            api:set(0, 0, C(Species.Wood, 50, 0))
            api:set_fluid(0, 0, 0, 220)
        end
    elseif rb == 1 then
        api:set(0, 0, { species = Species.Empty, ra = cell.ra, rb = 90, clock = 0 })
    end
end

---------------------------------------------------------------------------
-- Ice
---------------------------------------------------------------------------
local function update_ice(cell, api)
    local dx, dy = api:rand_vec()
    local i = api:rand_int(100)
    local _, _, fPr, _ = api:get_fluid()

    if fPr > 120 and api:rand_int(1) == 0 then
        api:set(0, 0, C(Species.Water, cell.ra, 0))
        return
    end

    local nbr_sp = api:get(dx, dy).species
    if nbr_sp == Species.Fire or nbr_sp == Species.Lava then
        api:set(0, 0, C(Species.Water, cell.ra, cell.rb))
    elseif nbr_sp == Species.Water and i < 7 then
        api:set(dx, dy, C(Species.Ice, cell.ra, cell.rb))
    end
end

---------------------------------------------------------------------------
-- Plant
---------------------------------------------------------------------------
local function update_plant(cell, api)
    local rb = cell.rb
    local i = api:rand_int(100)
    local dx, dy = api:rand_vec()
    local nbr_sp = api:get(dx, dy).species

    if (rb == 0 and nbr_sp == Species.Fire) or nbr_sp == Species.Lava then
        api:set(0, 0, C(Species.Plant, cell.ra, 20))
    end

    if nbr_sp == Species.Wood then
        local dx2, dy2 = api:rand_vec()
        local drift = (i % 15) - 7
        local newra = (cell.ra + drift) % 256
        if api:get(dx2, dy2).species == Species.Empty then
            api:set(dx2, dy2, C(Species.Plant, newra, 0))
        end
    end

    if api:rand_int(100) > 80
        and (nbr_sp == Species.Water
            or (nbr_sp == Species.Fungus
                and (api:get(-dx, dy).species == Species.Empty
                    or api:get(-dx, dy).species == Species.Water
                    or api:get(-dx, dy).species == Species.Fungus)))
    then
        i = api:rand_int(100)
        local drift = (i % 15) - 7
        local newra = (cell.ra + drift) % 256
        api:set(dx, dy, cellWith(cell, { ra = newra, rb = 0 }))
        api:set(-dx, dy, empty_cell())
    end

    if rb > 1 then
        api:set(0, 0, cellWith(cell, { ra = cell.ra, rb = rb - 1 }))
        if nbr_sp == Species.Empty then
            local ra = 20 + api:rand_int(30)
            api:set(dx, dy, C(Species.Fire, ra, 0))
        end
        if nbr_sp == Species.Water then
            api:set(0, 0, cellWith(cell, { ra = 50, rb = 0 }))
        end
    elseif rb == 1 then
        api:set(0, 0, empty_cell())
    end

    local ra = cell.ra
    if ra > 50
        and api:get(1, 1).species ~= Species.Plant
        and api:get(-1, 1).species ~= Species.Plant
    then
        if api:get(0, 1).species == Species.Empty then
            local rr = math.random() * math.random() * 100
            local dec = api:rand_int(30) - 20
            if (rr + ra) > 165 then
                api:set(0, 1, cellWith(cell, { ra = (ra + dec) % 256 }))
            end
        else
            api:set(0, 0, cellWith(cell, { ra = (ra - 1) % 256 }))
        end
    end
end

---------------------------------------------------------------------------
-- Seed
---------------------------------------------------------------------------
local function update_seed(cell, api)
    local rb = cell.rb
    local ra = cell.ra
    local dx, dy = api:rand_vec()
    local nbr_sp = api:get(dx, dy).species

    if nbr_sp == Species.Fire or nbr_sp == Species.Lava then
        api:set(0, 0, C(Species.Fire, 5, 0))
        return
    end

    if rb == 0 then
        -- falling
        local dxf = api:rand_dir()
        local below_sp = api:get(dxf, 1).species
        if below_sp == Species.Sand or below_sp == Species.Plant or below_sp == Species.Fungus then
            local new_rb = api:rand_int(253) + 1
            api:set(0, 0, cellWith(cell, { rb = new_rb }))
            return
        end

        local nbr = api:get(0, 1)
        if nbr.species == Species.Empty then
            api:set(0, 0, empty_cell())
            api:set(0, 1, cell)
        elseif api:get(dxf, 1).species == Species.Empty then
            api:set(0, 0, empty_cell())
            api:set(dxf, 1, cell)
        elseif nbr.species == Species.Water
            or nbr.species == Species.Gas
            or nbr.species == Species.Oil
            or nbr.species == Species.Acid
        then
            api:set(0, 0, nbr)
            api:set(0, 1, cell)
        else
            api:set(0, 0, cell)
        end
    else
        if ra > 60 then
            -- stem
            local dxr = api:rand_dir()
            if api:rand_int(100) > 75 then
                local above_sp = api:get(dxr, -1).species
                if (above_sp == Species.Empty
                    or above_sp == Species.Sand
                    or above_sp == Species.Seed)
                    and api:get(1, -1).species ~= Species.Plant
                    and api:get(-1, -1).species ~= Species.Plant
                then
                    local new_ra = ra - api:rand_int(10)
                    api:set(dxr, -1, cellWith(cell, { ra = new_ra % 256 }))
                    local ra2 = 80 + api:rand_int(30)
                    api:set(0, 0, C(Species.Plant, ra2, 0))
                else
                    api:set(0, 0, empty_cell())
                end
            end
        elseif ra > 40 then
            -- petals
            local mdx, mdy = api:rand_vec()
            local ldx, ldy = adjacency_left(mdx, mdy)
            local rdx, rdy = adjacency_right(mdx, mdy)

            if (api:get(mdx, mdy).species == Species.Empty
                or api:get(mdx, mdy).species == Species.Plant)
                and (api:get(ldx, ldy).species == Species.Empty
                    or api:get(rdx, rdy).species == Species.Empty)
            then
                local rr = math.random() * math.random() * 100
                local dec = 9 - api:rand_int(3)
                if (rr + ra) > 100 then
                    api:set(mdx, mdy, cellWith(cell, { ra = (ra - dec) % 256 }))
                end
            end
        else
            if nbr_sp == Species.Water then
                api:set(dx, dy, new_cell(Species.Seed))
            end
        end
    end
end

---------------------------------------------------------------------------
-- Fungus
---------------------------------------------------------------------------
local function update_fungus(cell, api)
    local rb = cell.rb
    local dx, dy = api:rand_vec()
    local nbr_sp = api:get(dx, dy).species

    if (rb == 0 and nbr_sp == Species.Fire) or nbr_sp == Species.Lava then
        api:set(0, 0, C(Species.Fungus, cell.ra, 10))
    end

    local i = api:rand_int(100)

    if nbr_sp ~= Species.Empty
        and nbr_sp ~= Species.Fungus
        and nbr_sp ~= Species.Fire
        and nbr_sp ~= Species.Ice
    then
        local dx2, dy2 = api:rand_vec()
        local drift = (i % 15) - 7
        local newra = (cell.ra + drift) % 256
        if api:get(dx2, dy2).species == Species.Empty then
            api:set(dx2, dy2, C(Species.Fungus, newra, 0))
        end
    end

    if i > 9
        and nbr_sp == Species.Wood
        and api:get(-dx, dy).species == Species.Wood
        and api:get(dx, -dy).species == Species.Wood
        and api:get(dx, dy).ra % 4 ~= 0
    then
        i = api:rand_int(100)
        local drift = (i % 15) - 7
        local newra = (cell.ra + drift) % 256
        api:set(dx, dy, cellWith(cell, { ra = newra, rb = 0 }))
    end

    if rb > 1 then
        api:set(0, 0, cellWith(cell, { ra = cell.ra, rb = rb - 1 }))
        if nbr_sp == Species.Empty then
            local ra = 10 + api:rand_int(10)
            api:set(dx, dy, C(Species.Fire, ra, 0))
        end
        if nbr_sp == Species.Water then
            api:set(0, 0, cellWith(cell, { ra = 50, rb = 0 }))
        end
    elseif rb == 1 then
        api:set(0, 0, empty_cell())
    end

    local ra = cell.ra
    if ra > 120 then
        local mdx, mdy = api:rand_vec()
        local ldx, ldy = adjacency_left(mdx, mdy)
        local rdx, rdy = adjacency_right(mdx, mdy)
        if api:get(mdx, mdy).species == Species.Empty
            and api:get(ldx, ldy).species ~= Species.Fungus
            and api:get(rdx, rdy).species ~= Species.Fungus
        then
            local rr = math.random() * math.random() * 100
            local dec = 15 - api:rand_int(20)
            if (rr + ra) > 165 then
                api:set(mdx, mdy, cellWith(cell, { ra = (ra - dec) % 256 }))
            end
        end
    end
end

---------------------------------------------------------------------------
-- Acid
---------------------------------------------------------------------------
local function update_acid(cell, api)
    local dx = api:rand_dir()
    local ra = cell.ra
    local degraded_ra = ra - 60
    local degraded
    if degraded_ra < 80 then
        degraded = empty_cell()
    else
        degraded = { species = cell.species, ra = degraded_ra, rb = cell.rb, clock = cell.clock }
    end

    if api:get(0, 1).species == Species.Empty then
        api:set(0, 0, empty_cell())
        api:set(0, 1, cell)
    elseif api:get(dx, 0).species == Species.Empty then
        api:set(0, 0, empty_cell())
        api:set(dx, 0, cell)
    elseif api:get(-dx, 0).species == Species.Empty then
        api:set(0, 0, empty_cell())
        api:set(-dx, 0, cell)
    else
        local b = api:get(0, 1).species
        if b ~= Species.Wall and b ~= Species.Acid then
            api:set(0, 0, empty_cell())
            api:set(0, 1, degraded)
        elseif api:get(dx, 0).species ~= Species.Wall and api:get(dx, 0).species ~= Species.Acid then
            api:set(0, 0, empty_cell())
            api:set(dx, 0, degraded)
        elseif api:get(-dx, 0).species ~= Species.Wall and api:get(-dx, 0).species ~= Species.Acid then
            api:set(0, 0, empty_cell())
            api:set(-dx, 0, degraded)
        elseif api:get(0, -1).species ~= Species.Wall
            and api:get(0, -1).species ~= Species.Acid
            and api:get(0, -1).species ~= Species.Empty
        then
            api:set(0, 0, empty_cell())
            api:set(0, -1, degraded)
        else
            api:set(0, 0, cell)
        end
    end
end

---------------------------------------------------------------------------
-- Mite
---------------------------------------------------------------------------
local function update_mite(cell, api)
    local i = api:rand_int(100)
    local dx = 0
    if cell.ra < 20 then
        dx = cell.ra - 1
    end
    local dy = 1
    local mite = { species = cell.species, ra = cell.ra, rb = cell.rb, clock = cell.clock }

    if cell.rb > 10 then
        -- ascending
        mite.rb = math.max(0, mite.rb - 1)
        dy = -1
    elseif cell.rb > 1 then
        -- descending
        mite.rb = math.max(0, mite.rb - 1)
    else
        -- straight down
        dx = 0
    end

    local nbr = api:get(dx, dy)

    local sx = (i % 3) - 1
    i = api:rand_int(1000)
    local sy = (i % 3) - 1
    local sample = api:get(sx, sy).species

    if sample == Species.Fire
        or sample == Species.Lava
        or sample == Species.Water
        or sample == Species.Oil
    then
        api:set(0, 0, empty_cell())
        return
    end

    if (sample == Species.Plant or sample == Species.Wood or sample == Species.Seed) and i > 800 then
        api:set(0, 0, empty_cell())
        api:set(sx, sy, cell)
        return
    end

    if sample == Species.Dust then
        api:set(sx, sy, i > 800 and cell or empty_cell())
    end

    if nbr.species == Species.Empty then
        api:set(0, 0, empty_cell())
        api:set(dx, dy, mite)
    elseif dy == 1 and i > 800 then
        i = api:rand_int(100)
        local ndx = (i % 3) - 1
        if i < 6 then
            -- switch direction
            ndx = dx
        end
        mite.ra = (1 + ndx) % 256
        mite.rb = 10 + (i % 10)
        api:set(0, 0, mite)
    else
        if api:get(-1, 0).species == Species.Mite
            and api:get(1, 0).species == Species.Mite
            and api:get(0, -1).species == Species.Mite
        then
            api:set(0, 0, empty_cell())
        else
            if api:get(0, 1).species == Species.Ice then
                if api:get(dx, 0).species == Species.Empty then
                    api:set(0, 0, empty_cell())
                    api:set(dx, 0, mite)
                end
            else
                api:set(0, 0, mite)
            end
        end
    end
end

---------------------------------------------------------------------------
-- Build and return the updaters table
---------------------------------------------------------------------------
local updaters = {
    [Species.Sand]   = update_sand,
    [Species.Dust]   = update_dust,
    [Species.Stone]  = update_stone,
    [Species.Water]  = update_water,
    [Species.Oil]    = update_oil,
    [Species.Gas]    = update_gas,
    [Species.Cloner] = update_cloner,
    [Species.Rocket] = update_rocket,
    [Species.Fire]   = update_fire,
    [Species.Lava]   = update_lava,
    [Species.Wood]   = update_wood,
    [Species.Ice]    = update_ice,
    [Species.Plant]  = update_plant,
    [Species.Seed]   = update_seed,
    [Species.Fungus] = update_fungus,
    [Species.Acid]   = update_acid,
    [Species.Mite]   = update_mite,
    -- Empty and Wall have no update function
}

return updaters
