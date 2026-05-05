---@diagnostic disable: undefined-doc-name
-------------------------------------------------------------------------------
-- colors.lua  --  HSV color system (port from sand.glsl)
--
-- Converts cell data to RGBA color for NanoVG rendering.
-- Uses the exact same HSV mapping as the original GLSL shader.
-------------------------------------------------------------------------------

local U = require("universe")
local Species = U.Species

local M = {}

---------------------------------------------------------------------------
-- HSV -> RGB conversion (standard algorithm, matches glsl-hsv2rgb)
---------------------------------------------------------------------------

local abs = math.abs
local floor_f = math.floor

--- Convert HSV to RGB.  h in [0,1] (wraps), s in [0,1], v in [0,1]
---@param h number
---@param s number
---@param v number
---@return number r
---@return number g_val
---@return number b_val
local function hsv2rgb(h, s, v)
    h = h % 1.0
    if h < 0 then h = h + 1.0 end
    local c = v * s
    local x = c * (1.0 - abs((h * 6.0) % 2.0 - 1.0))
    local m = v - c
    local r, g, b
    local hi = floor_f(h * 6.0) % 6
    if     hi == 0 then r, g, b = c, x, 0
    elseif hi == 1 then r, g, b = x, c, 0
    elseif hi == 2 then r, g, b = 0, c, x
    elseif hi == 3 then r, g, b = 0, x, c
    elseif hi == 4 then r, g, b = x, 0, c
    else                r, g, b = c, 0, x
    end
    return r + m, g + m, b + m
end

M.hsv2rgb = hsv2rgb

---------------------------------------------------------------------------
-- Simple 2D hash noise (deterministic, replaces simplex noise)
-- Inlined in get_color for performance; standalone version kept for external use.
---------------------------------------------------------------------------
local function hash_noise(x, y)
    local n = x * 374761393 + y * 668265263
    n = (n ~ (n >> 13)) * 1274126177
    n = n ~ (n >> 16)
    return (n % 1000) * 0.001  -- [0, 1)  (multiply is faster than divide)
end

---------------------------------------------------------------------------
-- Get RGBA color for a cell (port of sand.glsl main())
--
-- data.r = species (as fraction: type/255)
-- data.g = ra / 255  (0..1 range in shader)
-- data.b = rb / 255  (0..1 range in shader)
--
-- Returns r, g, b, a  all in [0, 255] integer for NanoVG
---------------------------------------------------------------------------

--- Per-frame time counter (set externally via M.time)
M.time = 0

-- Local math references for hot-path performance
local floor = math.floor
local mmax = math.max
local mmin = math.min
local mabs = math.abs

--- Get NanoVG-ready RGBA for a cell.
---@param species integer
---@param ra integer  0..255
---@param rb integer  0..255
---@param cx integer  cell x (for noise)
---@param cy integer  cell y (for noise)
---@return integer r_val
---@return integer g_val
---@return integer b_val
---@return integer a_val
function M.get_color(species, ra, rb, cx, cy)
    local g = ra * 0.003921569  -- 1/255, multiply faster than divide
    local b_val = rb * 0.003921569

    local hue = 0.0
    local saturation = 0.6
    local lightness = 0.3 + g * 0.5
    local a = 1.0

    -- Inline hash_noise for hot path
    local n = cx * 374761393 + cy * 668265263
    n = (n ~ (n >> 13)) * 1274126177
    n = n ~ (n >> 16)
    local noise = ((n % 1000) * 0.001 - 0.5) * 0.15

    if species == Species.Empty then
        hue = 0.0
        saturation = 0.1
        lightness = 0.1
        a = 0.1
    elseif species == Species.Wall then
        hue = 0.1
        saturation = 0.1
        lightness = 0.4
    elseif species == Species.Sand then
        hue = 0.1
        saturation = 0.5
        lightness = lightness + 0.3
    elseif species == Species.Water then
        hue = 0.6
        lightness = 0.7 + g * 0.25 + noise * 0.1
        if ra % 2 == 0 then
            lightness = lightness + 0.01
        end
    elseif species == Species.Gas then
        hue = 0.0
        lightness = lightness + 0.4
        saturation = 0.2 + (b_val * 1.5)
    elseif species == Species.Cloner then
        hue = 0.9
        saturation = 0.3
    elseif species == Species.Fire then
        hue = g * 0.1
        saturation = 0.7
        lightness = 0.7 + (g * 0.3) + ((noise + 0.8) * 0.5)
    elseif species == Species.Wood then
        hue = g * 0.1
        saturation = 0.3
        lightness = 0.3 + g * 0.3
    elseif species == Species.Lava then
        hue = g * 0.1
        lightness = 0.7 + g * 0.25 + noise * 0.1
    elseif species == Species.Ice then
        hue = 0.6
        saturation = 0.4
        lightness = 0.7 + g * 0.5
    elseif species == Species.Plant then
        hue = 0.4
        saturation = 0.4
    elseif species == Species.Acid then
        hue = 0.18
        saturation = 0.9
        lightness = 0.8 + g * 0.2 + noise * 0.05
    elseif species == Species.Stone then
        hue = -0.4 + (g * 0.5)
        saturation = 0.1
    elseif species == Species.Dust then
        hue = (g * 2.0) + M.time * 0.0008
        saturation = 0.4
        lightness = 0.8
    elseif species == Species.Mite then
        hue = 0.8
        saturation = 0.9
        lightness = 0.8
    elseif species == Species.Oil then
        hue = (g * 5.0) + M.time * 0.008
        saturation = 0.2
        lightness = 0.3
    elseif species == Species.Rocket then
        hue = 0.0
        saturation = 0.4 + b_val
        lightness = 0.9
    elseif species == Species.Fungus then
        hue = (g * 0.15) - 0.1
        saturation = (g * 0.8) - 0.05
        lightness = 1.5 - (g * 0.2)
    elseif species == Species.Seed then
        hue = ((b_val * 2.0) % 1.0) * 0.5 - 0.3
        saturation = 0.7 * (g + 0.4) + b_val * 0.2
        lightness = 0.9 * (g + 0.9)
    end

    -- clamp
    if lightness < 0 then lightness = 0 elseif lightness > 1 then lightness = 1 end
    if saturation < 0 then saturation = 0 elseif saturation > 1 then saturation = 1 end

    local r, gv, bv = hsv2rgb(hue, saturation, lightness)
    return
        floor(r * 255 + 0.5),
        floor(gv * 255 + 0.5),
        floor(bv * 255 + 0.5),
        floor(a * 255 + 0.5)
end

return M
