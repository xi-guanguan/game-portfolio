-------------------------------------------------------------------------------
-- fluid.lua  --  CPU wind/fluid (CA-lite version)
--
-- Original GPU pipeline (sandspiel WebGL):
--   gradientSubtract → advection → 25 Jacobi iterations → velocityOut
--
-- Previous CPU version (v0.8.0–v0.14.1):
--   Phase 1: burns inject + dissipation         (full grid, 1 pass)
--   Phase 2: Velocity GS diffusion              (active region, 1 pass)
--   Phase 3: Pressure MAX propagation            (active region, 4 passes!)
--   Phase 4: Pressure gradient → velocity        (active region, 1 pass)
--   Total: 7 passes over active region → too slow on mobile for large fires
--
-- CA-lite version (v0.15.0):
--   Phase 1: burns inject + dissipation          (full grid, 1 pass) — SAME
--   Phase 2: 1-iter pressure MAX + gradient→vel  (active bbox, 1 pass) — NEW
--   Total: 1 pass over active region (7x fewer passes)
--
-- What changed:
--   - Phase 2 (velocity diffusion) REMOVED: fire injects velocity at every
--     fire cell every frame, so diffusion is unnecessary. Wind tool's velocity
--     is already painted as Gaussian splat, doesn't need GS spreading.
--   - Phase 3 (4-iter MAX) → 1-iter: pressure spreads 1 cell/frame instead
--     of 4. Explosions propagate as visible shockwave (4 frames to reach d=4
--     vs 1 frame). Visually may look BETTER (sequential wave front).
--   - Phase 4 merged into the single Phase 2 pass.
--   - Circular cropping removed: only 1 pass, square bbox won't cause
--     visible artifacts. Padding reduced from 6 to 2.
-------------------------------------------------------------------------------

local M = {}

-- === Tunable parameters ===

local VELOCITY_DISSIPATION = 0.82
local DENSITY_DISSIPATION = 0.90
local PRESSURE_DISSIPATION = 0.80

-- Burns velocity injection scale (SWAP + NEGATE, matching GPU convention)
local BURN_VEL_SCALE = -0.06

-- Burns pressure amplification
local BURN_PRESSURE_AMPLIFY = 50

-- Pressure propagation: MAX pull from neighbors, 1 iteration per frame
local PRESSURE_PROP_DECAY = 0.90

-- Pressure gradient → velocity scale
local PRESSURE_GRAD_SCALE = 0.15

-- Active region bbox padding (only need 1 cell for neighbor access)
local BBOX_PAD = 2

--- Run one fluid simulation step (CA-lite).
---@param universe table  Universe instance
function M.step(universe)
    local w = universe.width
    local h = universe.height
    local floor = math.floor
    local max = math.max
    local min = math.min

    -- SoA arrays (local refs for speed)
    local wDx = universe.windDx
    local wDy = universe.windDy
    local wPr = universe.windPressure
    local wDn = universe.windDensity
    local bDx = universe.burnDx
    local bDy = universe.burnDy
    local bPr = universe.burnPressure
    local bDn = universe.burnDensity

    -- Early exit: skip when no wind/pressure and no burns injected
    if not universe.windActive and not universe.hasBurns then
        return
    end

    -- ---------------------------------------------------------------
    -- Phase 1: Inject burns + dissipation + clear burns
    -- (Identical to previous version — this is the minimum cost)
    -- ---------------------------------------------------------------
    local hasWind = false
    local hasPressure = false

    -- Active region bounding box
    local axMin, axMax = w, -1
    local ayMin, ayMax = h, -1

    for x = 0, w - 1 do
        local colBase = x * h
        for y = 0, h - 1 do
            local i = colBase + y + 1

            -- Burns velocity injection with SWAP + SCALE
            local bdy_delta = floor(bDy[i] * BURN_VEL_SCALE + 0.5)
            local bdx_delta = floor(bDx[i] * BURN_VEL_SCALE + 0.5)

            local dx = wDx[i] + bdy_delta
            local dy = wDy[i] + bdx_delta
            local pr = wPr[i] + bPr[i] * BURN_PRESSURE_AMPLIFY
            local dn = wDn[i] + bDn[i]

            -- Clear burns after reading
            bDx[i] = 0
            bDy[i] = 0
            bPr[i] = 0
            bDn[i] = 0

            -- Dissipate
            dx = floor(126 + (dx - 126) * VELOCITY_DISSIPATION + 0.5)
            dy = floor(126 + (dy - 126) * VELOCITY_DISSIPATION + 0.5)
            dn = floor(dn * DENSITY_DISSIPATION + 0.5)
            pr = floor(pr * PRESSURE_DISSIPATION + 0.5)

            -- Clamp [0, 255]
            if dx < 0 then dx = 0 elseif dx > 255 then dx = 255 end
            if dy < 0 then dy = 0 elseif dy > 255 then dy = 255 end
            if pr < 0 then pr = 0 elseif pr > 255 then pr = 255 end
            if dn < 0 then dn = 0 elseif dn > 255 then dn = 255 end

            -- Dead zone (snap to neutral when near fixed points)
            if dx >= 123 and dx <= 129 then dx = 126 end
            if dy >= 123 and dy <= 129 then dy = 126 end
            if pr <= 3 then pr = 0 end
            if dn <= 5 then dn = 0 end

            wDx[i] = dx
            wDy[i] = dy
            wPr[i] = pr
            wDn[i] = dn

            -- Track active region bbox
            local active = (dx ~= 126 or dy ~= 126 or dn ~= 0 or pr > 0)
            if active then
                if x < axMin then axMin = x end
                if x > axMax then axMax = x end
                if y < ayMin then ayMin = y end
                if y > ayMax then ayMax = y end
                if not hasWind and (dx ~= 126 or dy ~= 126 or dn ~= 0) then
                    hasWind = true
                end
                if not hasPressure and pr > 0 then
                    hasPressure = true
                end
            end
        end
    end

    -- Update flags
    universe.windActive = hasWind or hasPressure
    universe.hasBurns = false

    -- No active cells → done
    if axMax < 0 then return end

    -- ---------------------------------------------------------------
    -- Phase 2 (lite): 1-iteration pressure MAX + gradient→velocity
    -- Replaces original Phase 2 + Phase 3 (×4) + Phase 4 = 6 passes
    -- with a single pass over the active bbox.
    -- ---------------------------------------------------------------
    if not hasPressure then return end

    -- Bbox with minimal padding (1 iteration needs only 1-cell neighbor access)
    local bxMin = max(1, axMin - BBOX_PAD)
    local bxMax = min(w - 2, axMax + BBOX_PAD)
    local byMin = max(1, ayMin - BBOX_PAD)
    local byMax = min(h - 2, ayMax + BBOX_PAD)

    local propDecay = PRESSURE_PROP_DECAY
    local gradScale = PRESSURE_GRAD_SCALE

    for x = bxMin, bxMax do
        local colBase = x * h
        local leftBase = (x - 1) * h
        local rightBase = (x + 1) * h
        for y = byMin, byMax do
            local idx = colBase + y + 1
            local li = leftBase + y + 1
            local ri = rightBase + y + 1
            local ui = colBase + y
            local di = colBase + y + 2

            -- (a) 1-iteration pressure MAX pull from 4 neighbors
            local pL = wPr[li]
            local pR = wPr[ri]
            local pU = wPr[ui]
            local pD = wPr[di]

            local maxN = max(pL, pR, pU, pD)
            if maxN > 0 then
                local propagated = floor(maxN * propDecay + 0.5)
                if propagated > wPr[idx] then
                    wPr[idx] = propagated
                end
            end

            -- (b) Pressure gradient → velocity (inline Phase 4)
            local gx = floor((pR - pL) * gradScale + 0.5)
            local gy = floor((pD - pU) * gradScale + 0.5)

            if gx ~= 0 or gy ~= 0 then
                -- Swap: x gradient→wDy, y gradient→wDx
                -- (because blow_wind reads wx=wDy-126, wy=wDx-126)
                local newDx = wDx[idx] - gy
                local newDy = wDy[idx] - gx

                if newDx < 0 then newDx = 0 elseif newDx > 255 then newDx = 255 end
                if newDy < 0 then newDy = 0 elseif newDy > 255 then newDy = 255 end

                wDx[idx] = newDx
                wDy[idx] = newDy
            end
        end
    end
end

return M
