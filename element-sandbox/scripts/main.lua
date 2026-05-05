-------------------------------------------------------------------------------
-- main.lua  --  Sandspiel UrhoX entry point
--
-- NanoVG rendering + input + element picker UI (no engine UI library)
-- Resolution mode B: system logical resolution
-------------------------------------------------------------------------------

-- Modules
local U       = require("universe")
local updaters = require("species")
local Fluid   = require("fluid")
local Colors  = require("colors")

local Species = U.Species

-------------------------------------------------------------------------------
-- Configuration
-------------------------------------------------------------------------------

local GRID_W = 150   -- cells wide
local GRID_H = 150   -- cells tall

-- Brush sizes (diameter in cells) matching sandspiel
local SIZE_MAP = { 1, 3, 7, 19, 39 }

-------------------------------------------------------------------------------
-- State
-------------------------------------------------------------------------------

---@type NVGContextWrapper
local nvg = nil
local fontNormal = -1

local universe = nil   ---@type Universe

-- Screen metrics (logical px, Mode B)
local logW = 0
local logH = 0
local dpr  = 1

-- Grid drawing area (in logical px)
local gridOffX = 0
local gridOffY = 0
local cellSize = 1

-- Input
local selectedElement = Species.Sand
local brushSizeIdx = 3   -- index into SIZE_MAP
local isDrawing = false
local isPaused  = false
local isWindMode = false
local drawingOnGrid = false  -- true when current stroke started on grid (not toolbar)

-- Element palette (Chinese names) -- Eraser (Empty) moved to control row
local PALETTE_ORDER = {
    { name = "\u{6c99}\u{5b50}", id = Species.Sand },         -- Sand
    { name = "\u{6c34}", id = Species.Water },                 -- Water
    { name = "\u{77f3}\u{5934}", id = Species.Stone },         -- Stone
    { name = "\u{51b0}", id = Species.Ice },                   -- Ice
    { name = "\u{5929}\u{7136}\u{6c14}", id = Species.Gas },   -- Gas
    { name = "\u{514b}\u{9686}\u{4f53}", id = Species.Cloner },-- Cloner
    { name = "\u{866b}\u{5b50}", id = Species.Mite },          -- Mite
    { name = "\u{6728}\u{5934}", id = Species.Wood },          -- Wood
    { name = "\u{690d}\u{7269}", id = Species.Plant },         -- Plant
    { name = "\u{771f}\u{83cc}", id = Species.Fungus },        -- Fungus
    { name = "\u{79cd}\u{5b50}", id = Species.Seed },          -- Seed
    { name = "\u{706b}", id = Species.Fire },                  -- Fire
    { name = "\u{5ca9}\u{6d46}", id = Species.Lava },          -- Lava
    { name = "\u{5f3a}\u{9178}", id = Species.Acid },          -- Acid
    { name = "\u{7c89}\u{5c18}", id = Species.Dust },          -- Dust
    { name = "\u{77f3}\u{6cb9}", id = Species.Oil },           -- Oil
    { name = "\u{50ac}\u{5316}\u{5242}", id = Species.Rocket },-- Rocket (catalyst)
    { name = "\u{57fa}\u{5ca9}", id = Species.Wall },          -- Wall (bedrock)
}

local frameCount = 0
local lastLogX = -1  -- last pointer position in logical px
local lastLogY = -1
local prevPaintCX = -1  -- previous paint cell x (for line interpolation)
local prevPaintCY = -1  -- previous paint cell y
local simAccum = 0      -- simulation time accumulator
local SIM_DT   = 1/30   -- simulate at 30 Hz max
local fluidSkip = 0     -- fluid runs every 2 sim ticks (0=run, 1=skip)

-- Wind tool: track mouse movement direction (matching original splat)
local prevWindLX = -1  -- previous logical position for wind direction calc
local prevWindLY = -1

-- Toolbar layout cache (recalculated each frame)
local toolbarLayout = nil

-- Pixel-buffer rendering via Image → VideoTexture → NanoVG
local gridImage   = nil  ---@type Image
local gridTexture = nil  ---@type VideoTexture
local gridNvgImg  = -1   -- NanoVG image handle

-- Performance profiler
local perfStats = {
    simTime = 0,     -- ms per sim tick
    renderTime = 0,  -- ms per drawGrid
}

-- Color cache (validate-on-read: compare species/ra/rb to detect changes)
local cacheSpecies = {}   -- [idx] = species when color was computed
local cacheRa      = {}   -- [idx] = ra when color was computed
local cacheRb      = {}   -- [idx] = rb when color was computed
local cacheColor   = {}   -- [idx] = packed ABGR uint32 color
-- Species that have time-dependent colors (bypass cache, always recompute)
local dustSpecies = Species.Dust
local oilSpecies  = Species.Oil

-- BGM player state
local bgmTracks = {
    { file = "audio/bgm_gentle_grains.ogg",  title = "Gentle Grains" },
    { file = "audio/bgm_drifting_sands.ogg", title = "Drifting Sands" },
    { file = "audio/bgm_still_waters.ogg",   title = "Still Waters" },
}
local bgmCurrentIdx = 1
local bgmIsPlaying  = false
local bgmLoopMode   = 1  -- 0=no loop, 1=loop all, 2=loop one
---@type Node
local bgmNode = nil
---@type SoundSource
local bgmSource = nil
---@type Sound[]
local bgmSounds = {}
local bgmVolume = 0.3  -- default volume (0.0 ~ 1.0)
local bgmPlayerLayout = nil  -- cached layout for hit-testing

--- Get engine time in milliseconds (os.clock() returns 0 in WASM)
local function getTimeMs()
    return time.elapsedTime * 1000
end

-------------------------------------------------------------------------------
-- Helpers
-------------------------------------------------------------------------------

--- Convert logical screen position to grid cell (0-based)
---@return integer|nil cellX
---@return integer|nil cellY
local function screenToCell(lx, ly)
    local cx = math.floor((lx - gridOffX) / cellSize)
    local cy = math.floor((ly - gridOffY) / cellSize)
    if cx >= 0 and cx < GRID_W and cy >= 0 and cy < GRID_H then
        return cx, cy
    end
    return nil, nil
end

--- Get preview color for a species
local function getSpeciesColor(sp)
    return Colors.get_color(sp, 130, 0, 0, 0)
end

--- Convert physical event coords to logical coords
local function toLogical(physX, physY)
    return physX / dpr, physY / dpr
end

-------------------------------------------------------------------------------
-- BGM control functions
-------------------------------------------------------------------------------

function bgmPlayTrack(idx)
    if not bgmSounds[idx] then return end
    bgmCurrentIdx = idx
    bgmSource:Play(bgmSounds[idx])
    bgmIsPlaying = true
end

function bgmToggle()
    if bgmIsPlaying then
        audio:PauseSoundType("Music")
        bgmIsPlaying = false
    else
        if bgmSource.playing then
            -- Was paused via PauseSoundType, resume
            audio:ResumeSoundType("Music")
        else
            -- Track ended or never started
            bgmPlayTrack(bgmCurrentIdx)
        end
        bgmIsPlaying = true
    end
end

function bgmNext()
    local next = bgmCurrentIdx + 1
    if next > #bgmTracks then next = 1 end
    bgmPlayTrack(next)
end

function bgmPrev()
    -- If more than 3 seconds in, restart current track; otherwise go previous
    if bgmSource.timePosition > 3.0 then
        bgmPlayTrack(bgmCurrentIdx)
    else
        local prev = bgmCurrentIdx - 1
        if prev < 1 then prev = #bgmTracks end
        bgmPlayTrack(prev)
    end
end

function bgmCycleLoop()
    bgmLoopMode = (bgmLoopMode + 1) % 3
end

--- Check if current track ended, auto-advance based on loop mode
function bgmCheckAutoAdvance()
    if not bgmIsPlaying then return end
    if bgmSource.playing then return end
    -- If paused by PauseSoundType, source reports not playing but we shouldn't advance
    if audio:IsSoundTypePaused("Music") then return end
    -- Track finished
    if bgmLoopMode == 2 then
        -- Loop one: replay same track
        bgmPlayTrack(bgmCurrentIdx)
    elseif bgmLoopMode == 1 then
        -- Loop all: next track
        bgmNext()
    else
        -- No loop: advance, stop at end
        if bgmCurrentIdx < #bgmTracks then
            bgmNext()
        else
            bgmIsPlaying = false
        end
    end
end

-------------------------------------------------------------------------------
-- Engine entry point
-------------------------------------------------------------------------------

function Start()
    nvg = nvgCreate(1)
    fontNormal = nvgCreateFont(nvg, "sans", "Fonts/MiSans-Regular.ttf")

    universe = U.Universe.new(GRID_W, GRID_H)
    universe.updaters = updaters

    math.randomseed(math.floor(time.elapsedTime * 100000) + os.time())

    -- Pixel-buffer: Image → VideoTexture → NanoVG (single draw call for entire grid)
    -- nvgCreateVideo requires VideoTexture (subclass of Texture2D)
    gridImage = Image()
    gridImage:SetSize(GRID_W, GRID_H, 4)  -- RGBA
    gridImage:ClearInt(0xFFDCEBF0)  -- warm light ABGR (R=240,G=235,B=220,A=255)

    gridTexture = VideoTexture:new()
    gridTexture:Initialize(GRID_W, GRID_H)
    gridTexture:SetFilterMode(FILTER_NEAREST)   -- pixel-art crisp scaling
    gridTexture:SetData(gridImage, false)

    -- BGM audio setup
    local bgmScene = Scene()
    bgmNode = bgmScene:CreateChild("BGM")
    bgmSource = bgmNode:CreateComponent("SoundSource")
    bgmSource.soundType = "Music"
    bgmSource.gain = bgmVolume
    for i, track in ipairs(bgmTracks) do
        local snd = cache:GetResource("Sound", track.file)
        if snd then
            snd.looped = false  -- we handle looping ourselves
            bgmSounds[i] = snd
        end
    end
    -- Auto-play first track
    bgmPlayTrack(bgmCurrentIdx)

    SubscribeToEvent(nvg, "NanoVGRender", "HandleNanoVGRender")
    SubscribeToEvent("Update", "HandleUpdate")
    SubscribeToEvent("MouseButtonDown", "HandleMouseDown")
    SubscribeToEvent("MouseButtonUp", "HandleMouseUp")
    SubscribeToEvent("MouseMove", "HandleMouseMove")
    SubscribeToEvent("TouchBegin", "HandleTouchBegin")
    SubscribeToEvent("TouchEnd", "HandleTouchEnd")
    SubscribeToEvent("TouchMove", "HandleTouchMove")
    SubscribeToEvent("KeyDown", "HandleKeyDown")

    log:Write(LOG_INFO, "[Sandspiel] Init " .. GRID_W .. "x" .. GRID_H)
end

-------------------------------------------------------------------------------
-- Update
-------------------------------------------------------------------------------

---@param eventType string
---@param eventData UpdateEventData
function HandleUpdate(eventType, eventData)
    -- BGM auto-advance (runs regardless of game pause)
    bgmCheckAutoAdvance()

    if isPaused then return end
    local dt = eventData["TimeStep"]:GetFloat()
    simAccum = simAccum + dt
    -- Cap at 1 sim step per frame to break death spiral
    if simAccum > SIM_DT then simAccum = SIM_DT end
    local simTotal = 0
    while simAccum >= SIM_DT do
        simAccum = simAccum - SIM_DT
        local t0 = getTimeMs()
        -- Fluid runs every 2 sim ticks to halve CPU cost (~90ms saved on mobile)
        if fluidSkip == 0 then
            Fluid.step(universe)
        end
        fluidSkip = (fluidSkip + 1) % 2
        universe:tick()
        simTotal = simTotal + (getTimeMs() - t0)
        frameCount = frameCount + 1
        Colors.time = frameCount
    end
    perfStats.simTime = simTotal
end

-------------------------------------------------------------------------------
-- Input handlers (all coords converted to logical px)
-------------------------------------------------------------------------------

function HandleMouseDown(eventType, eventData)
    if eventData["Button"]:GetInt() ~= MOUSEB_LEFT then return end
    local lx, ly = toLogical(eventData["X"]:GetInt(), eventData["Y"]:GetInt())
    lastLogX, lastLogY = lx, ly
    -- Check if click is on music player
    if handleMusicPlayerClick(lx, ly) then return end
    -- Check if click is on toolbar
    if toolbarLayout and ly >= toolbarLayout.barY then
        handleToolbarClick(lx, ly)
        return
    end
    -- Started on grid: push undo snapshot (matching original paint.js)
    universe:push_undo()
    isDrawing = true
    drawingOnGrid = true
    prevWindLX, prevWindLY = lx, ly
    doPaint(lx, ly)
end

function HandleMouseUp(eventType, eventData)
    if eventData["Button"]:GetInt() == MOUSEB_LEFT then
        isDrawing = false
        drawingOnGrid = false
        prevPaintCX = -1
        prevPaintCY = -1
        prevWindLX = -1
        prevWindLY = -1
    end
end

function HandleMouseMove(eventType, eventData)
    local lx, ly = toLogical(eventData["X"]:GetInt(), eventData["Y"]:GetInt())
    lastLogX, lastLogY = lx, ly
    if isDrawing and drawingOnGrid then doPaint(lx, ly) end
end

function HandleTouchBegin(eventType, eventData)
    local lx, ly = toLogical(eventData["X"]:GetInt(), eventData["Y"]:GetInt())
    lastLogX, lastLogY = lx, ly
    -- Check if touch is on music player
    if handleMusicPlayerClick(lx, ly) then return end
    -- Check if touch is on toolbar
    if toolbarLayout and ly >= toolbarLayout.barY then
        handleToolbarClick(lx, ly)
        return
    end
    -- Started on grid: push undo snapshot
    universe:push_undo()
    isDrawing = true
    drawingOnGrid = true
    prevWindLX, prevWindLY = lx, ly
    doPaint(lx, ly)
end

function HandleTouchEnd(eventType, eventData)
    isDrawing = false
    drawingOnGrid = false
    prevPaintCX = -1
    prevPaintCY = -1
    prevWindLX = -1
    prevWindLY = -1
end

function HandleTouchMove(eventType, eventData)
    local lx, ly = toLogical(eventData["X"]:GetInt(), eventData["Y"]:GetInt())
    lastLogX, lastLogY = lx, ly
    if isDrawing and drawingOnGrid then doPaint(lx, ly) end
end

function HandleKeyDown(eventType, eventData)
    local key = eventData["Key"]:GetInt()
    if key == KEY_SPACE then
        isPaused = not isPaused
    elseif key == KEY_R then
        universe:reset()
    end
end

--- Wind splat: inject mouse movement direction into fluid velocity
--- Uses Gaussian falloff (center strong, edges weak) matching original
--- GPU splat shader, instead of hard-circle uniform injection.
---@param cx integer  cell x
---@param cy integer  cell y
---@param mdx number  mouse delta x (logical pixels)
---@param mdy number  mouse delta y (logical pixels)
local function windSplat(cx, cy, mdx, mdy)
    local radius = SIZE_MAP[brushSizeIdx] / 2.0
    local floor_r = math.floor(radius + 1.0)
    local scale = 8.0
    local vx = mdx * scale
    local vy = mdy * scale
    if vx == 0 and vy == 0 then return end

    -- Mark wind active so fluid.step() doesn't skip next frame
    universe.windActive = true

    local wDx = universe.windDx
    local wDy = universe.windDy
    local w = GRID_W
    local h = GRID_H

    -- Gaussian sigma = radius/2: center gets full strength, edge gets ~13%
    local sigma2 = (radius * 0.5) * (radius * 0.5)
    if sigma2 < 0.5 then sigma2 = 0.5 end  -- prevent div-by-zero for tiny brush
    local exp = math.exp
    local floor = math.floor

    for ddx = -floor_r, floor_r do
        for ddy = -floor_r, floor_r do
            local dist2 = ddx * ddx + ddy * ddy
            if dist2 <= radius * radius then
                local px = cx + ddx
                local py = cy + ddy
                if px >= 0 and px < w and py >= 0 and py < h then
                    -- Gaussian weight: 1.0 at center, decays smoothly to edges
                    local weight = exp(-dist2 / (2.0 * sigma2))
                    local idx = px * h + py + 1
                    -- blow_wind swaps: wx = wDy - 126, wy = wDx - 126
                    -- So to move particles right (dx>0): increase wDy
                    -- To move particles down (dy>0): increase wDx
                    local newDy = wDy[idx] + floor(vx * weight + 0.5)
                    local newDx = wDx[idx] + floor(vy * weight + 0.5)
                    if newDx < 0 then newDx = 0 elseif newDx > 255 then newDx = 255 end
                    if newDy < 0 then newDy = 0 elseif newDy > 255 then newDy = 255 end
                    wDx[idx] = newDx
                    wDy[idx] = newDy
                end
            end
        end
    end
end

--- Paint a single cell-coordinate point (internal helper)
local function paintAtCell(cx, cy)
    universe:paint(cx, cy, SIZE_MAP[brushSizeIdx], selectedElement)
end

--- Paint a line from (x0,y0) to (x1,y1) in cell coordinates (Bresenham)
local function paintLine(x0, y0, x1, y1)
    local dx = math.abs(x1 - x0)
    local dy = -math.abs(y1 - y0)
    local sx = x0 < x1 and 1 or -1
    local sy = y0 < y1 and 1 or -1
    local err = dx + dy
    while true do
        paintAtCell(x0, y0)
        if x0 == x1 and y0 == y1 then break end
        local e2 = err * 2
        if e2 >= dy then
            err = err + dy
            x0 = x0 + sx
        end
        if e2 <= dx then
            err = err + dx
            y0 = y0 + sy
        end
    end
end

--- Paint at logical coordinates (with line interpolation for continuous strokes)
function doPaint(lx, ly)
    -- Paint on grid (toolbar clicks handled in MouseDown/TouchBegin now)
    local cx, cy = screenToCell(lx, ly)
    if cx == nil then
        prevPaintCX = -1
        prevPaintCY = -1
        prevWindLX = lx
        prevWindLY = ly
        return
    end

    if isWindMode then
        -- Wind tool: inject mouse movement direction as fluid velocity (splat)
        if prevWindLX >= 0 then
            local mdx = lx - prevWindLX
            local mdy = ly - prevWindLY
            -- Bresenham interpolation between previous and current cell positions
            local pcx, pcy = screenToCell(prevWindLX, prevWindLY)
            if pcx and pcx >= 0 and (pcx ~= cx or pcy ~= cy) then
                local dx = math.abs(cx - pcx)
                local dy = math.abs(cy - pcy)
                local sx = pcx < cx and 1 or -1
                local sy = pcy < cy and 1 or -1
                local err = dx - dy
                local ix, iy = pcx, pcy
                while true do
                    windSplat(ix, iy, mdx, mdy)
                    if ix == cx and iy == cy then break end
                    local e2 = 2 * err
                    if e2 > -dy then err = err - dy; ix = ix + sx end
                    if e2 < dx then err = err + dx; iy = iy + sy end
                end
            else
                windSplat(cx, cy, mdx, mdy)
            end
        end
        prevWindLX = lx
        prevWindLY = ly
    else
        -- Normal paint: draw cells with line interpolation
        if prevPaintCX >= 0 and (prevPaintCX ~= cx or prevPaintCY ~= cy) then
            paintLine(prevPaintCX, prevPaintCY, cx, cy)
        else
            paintAtCell(cx, cy)
        end
        prevPaintCX = cx
        prevPaintCY = cy
    end
end

-------------------------------------------------------------------------------
-- NanoVG Rendering
-------------------------------------------------------------------------------

function HandleNanoVGRender(eventType, eventData)
    local g = GetGraphics()
    dpr = g:GetDPR()
    logW = g:GetWidth() / dpr
    logH = g:GetHeight() / dpr

    nvgBeginFrame(nvg, logW, logH, dpr)

    -- Compute toolbar layout first (needed by both rendering and hit-testing)
    toolbarLayout = computeToolbarLayout(logW, logH)

    -- Calculate grid layout, anchored to attribution text position:
    --   attribution center = barTop - 25  (fixed)
    --   canvas bottom      = barTop - 55  (30px above attribution center)
    --   gridOffY           = barTop - 55 - canvasH
    --   player py          = gridOffY - playerH - 30  (see drawMusicPlayer)
    -- Vertical budget: playerH(40) + gap(30) + canvasH + gap(30) + textHalf(25) = 125 + canvasH
    -- So canvasH is limited to barTop - 125
    local barTop = toolbarLayout.barY
    cellSize = math.min(logW / GRID_W, math.max(1, (barTop - 125) / GRID_H))
    gridOffX = (logW - cellSize * GRID_W) * 0.5
    local canvasH = cellSize * GRID_H
    gridOffY = barTop - 55 - canvasH

    -- 1. Background (warm light, eye-friendly)
    nvgBeginPath(nvg)
    nvgRect(nvg, 0, 0, logW, logH)
    nvgFillColor(nvg, nvgRGBA(235, 230, 220, 255))
    nvgFill(nvg)

    -- Lazily create NanoVG image handle (must be after nvgBeginFrame on first call)
    if gridNvgImg < 0 then
        gridNvgImg = nvgCreateVideo(nvg, gridTexture)
    end

    -- 2. Grid area border (soft warm outline on light bg)
    local bx = gridOffX - 2
    local by = gridOffY - 2
    local bw = GRID_W * cellSize + 4
    local bh = GRID_H * cellSize + 4
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, bx - 1, by - 1, bw + 2, bh + 2, 3)
    nvgStrokeColor(nvg, nvgRGBA(180, 170, 155, 120))
    nvgStrokeWidth(nvg, 1)
    nvgStroke(nvg)

    -- 2b. Music player (above grid, in gridOffY area)
    drawMusicPlayer()

    -- 2c. Grid cells (pixel-buffer approach)
    drawGrid()

    -- 3. Toolbar
    drawToolbar()

    -- 4. Brush cursor
    drawCursor()

    -- 5. Attribution (between grid and toolbar)
    drawAttribution()

    -- 6. FPS indicator
    drawFPS()

    nvgEndFrame(nvg)
end

--- Draw the grid using pixel-buffer: write colors into Image, upload to VideoTexture,
--- then draw a single textured rectangle via NanoVG (nvgCreateVideo).
--- Uses SetPixelInt for maximum performance (avoids Color object overhead).
function drawGrid()
    local t0 = getTimeMs()

    local cells = universe.cells
    local w = GRID_W
    local h = GRID_H
    local cs = cellSize
    local ox = gridOffX
    local oy = gridOffY
    local img = gridImage
    local setPixelInt = img.SetPixelInt
    local getColor = Colors.get_color
    local emptySpecies = Species.Empty

    -- Clear entire image to background in one C++ call (replaces per-cell BG writes)
    -- ClearInt format: 0xAABBGGRR (ABGR byte order)
    img:ClearInt(0xFFDCEBF0)  -- warm light: A=255, B=220, G=235, R=240

    -- Only write non-empty cells (empty cells already filled by ClearInt)
    -- Color cache: validate-on-read pattern — compare species/ra/rb to detect changes
    local cSp = cacheSpecies
    local cRa = cacheRa
    local cRb = cacheRb
    local cCol = cacheColor
    local dSp = dustSpecies
    local oSp = oilSpecies

    for x = 0, w - 1 do
        local baseIdx = x * h + 1
        for y = 0, h - 1 do
            local idx = baseIdx + y
            local c = cells[idx]
            local sp = c.species
            if sp ~= emptySpecies then
                local ra_v = c.ra
                local rb_v = c.rb
                -- Dust/Oil have time-dependent colors: always recompute
                if sp == dSp or sp == oSp
                    or sp ~= cSp[idx] or ra_v ~= cRa[idx] or rb_v ~= cRb[idx] then
                    local r, g, b, a = getColor(sp, ra_v, rb_v, x, y)
                    local color = r + g * 256 + b * 65536 + a * 16777216
                    setPixelInt(img, x, y, color)
                    cSp[idx] = sp
                    cRa[idx] = ra_v
                    cRb[idx] = rb_v
                    cCol[idx] = color
                else
                    setPixelInt(img, x, y, cCol[idx])
                end
            end
        end
    end

    -- Upload to GPU
    gridTexture:SetData(gridImage, false)

    perfStats.renderTime = getTimeMs() - t0

    -- Draw as single textured rectangle
    local paint = nvgImagePattern(nvg, ox, oy, w * cs, h * cs, 0, gridNvgImg, 1.0)
    nvgBeginPath(nvg)
    nvgRect(nvg, ox, oy, w * cs, h * cs)
    nvgFillPaint(nvg, paint)
    nvgFill(nvg)
end

-------------------------------------------------------------------------------
-- Toolbar: adaptive grid layout for mobile
-------------------------------------------------------------------------------

function computeToolbarLayout(lw, lh)
    local layout = {}

    -- Determine if portrait (mobile) or landscape
    local isPortrait = (lh > lw)

    -- Element button dimensions
    local btnW, btnH, cols, gap, fontSize
    if isPortrait then
        -- Mobile portrait: grid of buttons
        gap = 3
        cols = 5  -- 5 columns
        btnW = math.floor((lw - gap * (cols + 1)) / cols)
        btnH = 32
        fontSize = 13
    else
        -- Landscape: wider buttons in fewer rows
        gap = 4
        cols = 10
        btnW = math.floor((lw - gap * (cols + 1)) / cols)
        btnH = 28
        fontSize = 12
    end

    -- Element rows
    local elemCount = #PALETTE_ORDER + 1  -- +1 for Wind button
    local elemRows = math.ceil(elemCount / cols)

    -- Size + control row
    local ctrlRowH = btnH

    -- Total toolbar height
    local totalH = elemRows * (btnH + gap) + gap + ctrlRowH + gap * 2
    local barY = lh - totalH

    layout.barY = barY
    layout.totalH = totalH
    layout.btnW = btnW
    layout.btnH = btnH
    layout.cols = cols
    layout.gap = gap
    layout.fontSize = fontSize
    layout.isPortrait = isPortrait

    -- Precompute element button rects
    layout.elemBtns = {}
    local startX = gap
    local startY = barY + gap

    -- Wind button first
    local row, col = 0, 0
    layout.windBtn = {
        x = startX + col * (btnW + gap),
        y = startY + row * (btnH + gap),
        w = btnW, h = btnH
    }
    col = col + 1

    -- Element buttons
    for i, elem in ipairs(PALETTE_ORDER) do
        if col >= cols then
            col = 0
            row = row + 1
        end
        layout.elemBtns[i] = {
            x = startX + col * (btnW + gap),
            y = startY + row * (btnH + gap),
            w = btnW, h = btnH,
            id = elem.id,
            name = elem.name
        }
        col = col + 1
    end

    -- Control row (sizes + pause + reset)
    local ctrlY = startY + (row + 1) * (btnH + gap) + gap
    layout.ctrlY = ctrlY

    -- Size buttons
    local szBtnW = 30
    layout.sizeBtns = {}
    local cx = startX
    for i, sz in ipairs(SIZE_MAP) do
        layout.sizeBtns[i] = {
            x = cx, y = ctrlY, w = szBtnW, h = btnH, size = sz
        }
        cx = cx + szBtnW + gap
    end

    cx = cx + gap * 2

    -- Eraser button (wider, text-based, same style as element buttons)
    local eraserW = isPortrait and 50 or 60
    layout.eraserBtn = { x = cx, y = ctrlY, w = eraserW, h = btnH }
    cx = cx + eraserW + gap * 2

    -- Icon buttons: undo, pause, reset (square, same height as size btns)
    local iconW = btnH  -- square buttons
    layout.undoBtn = { x = cx, y = ctrlY, w = iconW, h = btnH }
    cx = cx + iconW + gap

    layout.pauseBtn = { x = cx, y = ctrlY, w = iconW, h = btnH }
    cx = cx + iconW + gap

    layout.resetBtn = { x = cx, y = ctrlY, w = iconW, h = btnH }

    return layout
end

function drawToolbar()
    local L = toolbarLayout
    if not L then return end

    -- Font
    nvgFontFace(nvg, "sans")
    nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)

    -- Background: frosted panel
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, 0, L.barY, logW, L.totalH + 20, 0)
    nvgFillColor(nvg, nvgRGBA(40, 38, 48, 235))
    nvgFill(nvg)

    -- Top separator line
    nvgBeginPath(nvg)
    nvgMoveTo(nvg, 0, L.barY)
    nvgLineTo(nvg, logW, L.barY)
    nvgStrokeColor(nvg, nvgRGBA(80, 75, 95, 150))
    nvgStrokeWidth(nvg, 1)
    nvgStroke(nvg)

    nvgFontSize(nvg, L.fontSize)

    -- Wind button
    local wb = L.windBtn
    drawBtn(wb.x, wb.y, wb.w, wb.h, "\u{98ce}\u{529b}", isWindMode, 100, 140, 220)

    -- Element buttons
    for i, btn in ipairs(L.elemBtns) do
        local r, g, b, _ = getSpeciesColor(btn.id)
        -- Brighten colors slightly for better visibility on dark bg
        r = math.min(255, r + 40)
        g = math.min(255, g + 40)
        b = math.min(255, b + 40)
        local sel = (not isWindMode) and (selectedElement == btn.id)
        drawBtn(btn.x, btn.y, btn.w, btn.h, btn.name, sel, r, g, b)
    end

    -- Size buttons
    for i, btn in ipairs(L.sizeBtns) do
        local sel = (brushSizeIdx == i)
        drawSizeBtn(btn.x, btn.y, btn.w, btn.h, btn.size, sel)
    end

    -- Eraser button
    local eb = L.eraserBtn
    local eraserSel = (not isWindMode) and (selectedElement == Species.Empty)
    drawBtn(eb.x, eb.y, eb.w, eb.h, "\u{64e6}\u{9664}", eraserSel, 160, 160, 170)

    -- Undo (icon: curved arrow pointing left)
    local ub = L.undoBtn
    drawIconBtn(ub.x, ub.y, ub.w, ub.h, "undo", false, 180, 170, 210)

    -- Pause (icon: two vertical bars / triangle play)
    local pb = L.pauseBtn
    drawIconBtn(pb.x, pb.y, pb.w, pb.h, isPaused and "play" or "pause", isPaused, 130, 180, 140)

    -- Reset (icon: circular arrows)
    local rb = L.resetBtn
    drawIconBtn(rb.x, rb.y, rb.w, rb.h, "reset", false, 200, 110, 100)
end

--- Draw an icon button with NanoVG vector graphics
function drawIconBtn(x, y, w, h, icon, selected, cr, cg, cb)
    local radius = 6

    -- Button background (same style as other buttons)
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, x, y, w, h, radius)
    if selected then
        nvgFillColor(nvg, nvgRGBA(cr, cg, cb, 200))
    else
        nvgFillColor(nvg, nvgRGBA(55, 52, 65, 180))
    end
    nvgFill(nvg)

    if not selected then
        nvgBeginPath(nvg)
        nvgRoundedRect(nvg, x, y, w, h, radius)
        nvgStrokeColor(nvg, nvgRGBA(cr, cg, cb, 80))
        nvgStrokeWidth(nvg, 1)
        nvgStroke(nvg)
    end

    -- Icon color
    local ir = selected and 255 or math.min(255, cr + 60)
    local ig = selected and 255 or math.min(255, cg + 60)
    local ib = selected and 255 or math.min(255, cb + 60)
    local ia = selected and 255 or 210

    local cx = x + w * 0.5
    local cy = y + h * 0.5
    local s = math.min(w, h) * 0.30  -- icon scale factor

    if icon == "undo" then
        -- Curved arrow pointing left (undo): arc from right sweeping CCW to left, arrowhead at left tip
        nvgStrokeColor(nvg, nvgRGBA(ir, ig, ib, ia))
        nvgStrokeWidth(nvg, 2.0)
        nvgLineCap(nvg, NVG_ROUND)
        nvgLineJoin(nvg, NVG_ROUND)
        local r = s * 0.7
        local arcCy = cy + s * 0.15  -- arc center slightly below button center
        -- Arc from ~30deg to ~150deg (bottom half, opening upward like a U-turn)
        local a0 = -2.6  -- left end (~-149 deg)
        local a1 = -0.5  -- right end (~-29 deg)
        nvgBeginPath(nvg)
        nvgArc(nvg, cx, arcCy, r, a1, a0, NVG_CCW)
        nvgStroke(nvg)
        -- Arrowhead at the left tip of the arc (pointing down-left)
        local ax = cx + r * math.cos(a0)
        local ay = arcCy + r * math.sin(a0)
        local aLen = s * 0.4
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, ax + aLen, ay - aLen * 0.15)
        nvgLineTo(nvg, ax, ay)
        nvgLineTo(nvg, ax + aLen * 0.3, ay + aLen)
        nvgStroke(nvg)

    elseif icon == "pause" then
        -- Two vertical bars
        nvgFillColor(nvg, nvgRGBA(ir, ig, ib, ia))
        local barW = s * 0.3
        local barH = s * 1.4
        nvgBeginPath(nvg)
        nvgRoundedRect(nvg, cx - s * 0.55, cy - barH * 0.5, barW, barH, 1.5)
        nvgFill(nvg)
        nvgBeginPath(nvg)
        nvgRoundedRect(nvg, cx + s * 0.25, cy - barH * 0.5, barW, barH, 1.5)
        nvgFill(nvg)

    elseif icon == "play" then
        -- Right-pointing triangle
        nvgFillColor(nvg, nvgRGBA(ir, ig, ib, ia))
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, cx - s * 0.45, cy - s * 0.7)
        nvgLineTo(nvg, cx + s * 0.7, cy)
        nvgLineTo(nvg, cx - s * 0.45, cy + s * 0.7)
        nvgClosePath(nvg)
        nvgFill(nvg)

    elseif icon == "reset" then
        -- Circular arrow (reset): nearly full circle with arrowhead at gap
        nvgStrokeColor(nvg, nvgRGBA(ir, ig, ib, ia))
        nvgStrokeWidth(nvg, 2.0)
        nvgLineCap(nvg, NVG_ROUND)
        nvgLineJoin(nvg, NVG_ROUND)
        local r = s * 0.7
        -- Arc: ~300 degrees CW, gap at top (start from ~-60deg to ~240deg)
        local a0 = -1.0   -- start: upper-right (~-57 deg)
        local a1 = 4.3    -- end: upper-right area, ~300 degrees later
        nvgBeginPath(nvg)
        nvgArc(nvg, cx, cy, r, a0, a1, NVG_CW)
        nvgStroke(nvg)
        -- Arrowhead at the end of the arc (pointing clockwise, i.e. roughly upward at top)
        local ex = cx + r * math.cos(a1)
        local ey = cy + r * math.sin(a1)
        local aLen = s * 0.4
        -- Arrow points roughly upward/right at the arc endpoint
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, ex - aLen * 0.7, ey + aLen * 0.1)
        nvgLineTo(nvg, ex, ey)
        nvgLineTo(nvg, ex + aLen * 0.1, ey + aLen * 0.8)
        nvgStroke(nvg)
    end
end

function drawBtn(x, y, w, h, label, selected, cr, cg, cb)
    local radius = 6

    if selected then
        -- Selected: filled with species color, slight glow
        nvgBeginPath(nvg)
        nvgRoundedRect(nvg, x - 1, y - 1, w + 2, h + 2, radius + 1)
        nvgFillColor(nvg, nvgRGBA(cr, cg, cb, 50))
        nvgFill(nvg)

        nvgBeginPath(nvg)
        nvgRoundedRect(nvg, x, y, w, h, radius)
        nvgFillColor(nvg, nvgRGBA(cr, cg, cb, 220))
        nvgFill(nvg)

        -- Text: white on colored bg
        nvgFillColor(nvg, nvgRGBA(255, 255, 255, 255))
    else
        -- Unselected: subtle dark fill with border
        nvgBeginPath(nvg)
        nvgRoundedRect(nvg, x, y, w, h, radius)
        nvgFillColor(nvg, nvgRGBA(55, 52, 65, 180))
        nvgFill(nvg)

        nvgBeginPath(nvg)
        nvgRoundedRect(nvg, x, y, w, h, radius)
        nvgStrokeColor(nvg, nvgRGBA(cr, cg, cb, 80))
        nvgStrokeWidth(nvg, 1)
        nvgStroke(nvg)

        -- Text: tinted with species color
        nvgFillColor(nvg, nvgRGBA(
            math.min(255, cr + 60),
            math.min(255, cg + 60),
            math.min(255, cb + 60),
            210
        ))
    end
    nvgText(nvg, x + w * 0.5, y + h * 0.5, label)
end

function drawSizeBtn(x, y, w, h, size, selected)
    local radius = 6
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, x, y, w, h, radius)
    if selected then
        nvgFillColor(nvg, nvgRGBA(120, 115, 150, 220))
    else
        nvgFillColor(nvg, nvgRGBA(55, 52, 65, 180))
    end
    nvgFill(nvg)

    if not selected then
        nvgBeginPath(nvg)
        nvgRoundedRect(nvg, x, y, w, h, radius)
        nvgStrokeColor(nvg, nvgRGBA(90, 85, 110, 80))
        nvgStrokeWidth(nvg, 1)
        nvgStroke(nvg)
    end

    local dotR = math.min(h * 0.35, 2.5 + size * 0.35)
    nvgBeginPath(nvg)
    nvgCircle(nvg, x + w * 0.5, y + h * 0.5, dotR)
    nvgFillColor(nvg, nvgRGBA(220, 218, 230, selected and 255 or 180))
    nvgFill(nvg)
end

--- Draw brush cursor
function drawCursor()
    if lastLogX < 0 then return end
    local cx, cy = screenToCell(lastLogX, lastLogY)
    if cx == nil then return end

    local radius = SIZE_MAP[brushSizeIdx] * cellSize * 0.5
    nvgBeginPath(nvg)
    nvgCircle(nvg, gridOffX + (cx + 0.5) * cellSize,
              gridOffY + (cy + 0.5) * cellSize, radius)
    nvgStrokeColor(nvg, nvgRGBA(255, 255, 255, 120))
    nvgStrokeWidth(nvg, 1.5)
    nvgStroke(nvg)
end

--- Draw BGM music player in the gridOffY area above the canvas
function drawMusicPlayer()
    if gridOffY < 36 then return end  -- need enough vertical space

    -- ── Layout ──────────────────────────────────────────────
    local playerH = 40
    local playerW = math.min(logW - 12, GRID_W * cellSize + 4)
    local px = (logW - playerW) * 0.5
    local py = gridOffY - playerH - 30
    local radius = 10

    -- Button sizing
    local btnSize = 32  -- touch-friendly square buttons
    local btnGap = 2
    local btnY = py + (playerH - btnSize) * 0.5

    -- Control cluster: centered horizontally
    -- [prev] [play/pause] [next]
    local clusterW = btnSize * 3 + btnGap * 2
    local clusterX = (logW - clusterW) * 0.5

    local prevX = clusterX
    local playX = clusterX + btnSize + btnGap
    local nextX = clusterX + (btnSize + btnGap) * 2

    -- Right side: [vol-] [vol+] [loop]
    local smallBtn = 26  -- smaller buttons for vol controls
    local loopX = px + playerW - btnSize - 6
    local volUpX = loopX - smallBtn - 1
    local volDnX = volUpX - smallBtn - 1
    local smallBtnY = py + (playerH - smallBtn) * 0.5
    -- Track info: left side
    local infoX = px + 10
    local infoW = prevX - infoX - 4

    -- Cache layout for hit-testing
    bgmPlayerLayout = {
        y = py, h = playerH,
        prevBtn  = { x = prevX, y = btnY, w = btnSize, h = btnSize },
        playBtn  = { x = playX, y = btnY, w = btnSize, h = btnSize },
        nextBtn  = { x = nextX, y = btnY, w = btnSize, h = btnSize },
        volDnBtn = { x = volDnX, y = smallBtnY, w = smallBtn, h = smallBtn },
        volUpBtn = { x = volUpX, y = smallBtnY, w = smallBtn, h = smallBtn },
        loopBtn  = { x = loopX, y = btnY, w = btnSize, h = btnSize },
    }

    -- ── Panel background (frosted dark glass, matching toolbar) ──
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, px, py, playerW, playerH, radius)
    nvgFillColor(nvg, nvgRGBA(40, 38, 48, 210))
    nvgFill(nvg)

    -- Subtle top highlight
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, px, py, playerW, playerH, radius)
    nvgStrokeColor(nvg, nvgRGBA(100, 95, 120, 50))
    nvgStrokeWidth(nvg, 1)
    nvgStroke(nvg)

    -- ── Progress bar (thin strip at panel bottom edge) ──
    local progress = 0
    if bgmSource and bgmSounds[bgmCurrentIdx] then
        local snd = bgmSounds[bgmCurrentIdx]
        local dur = snd.length
        if dur > 0 then
            progress = math.min(1, bgmSource.timePosition / dur)
        end
    end
    local barH = 2.5
    local barY = py + playerH - barH
    local barInset = radius
    local barW = playerW - barInset * 2
    -- Track bg
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, px + barInset, barY, barW, barH, barH * 0.5)
    nvgFillColor(nvg, nvgRGBA(255, 255, 255, 25))
    nvgFill(nvg)
    -- Fill
    if progress > 0.005 then
        nvgBeginPath(nvg)
        nvgRoundedRect(nvg, px + barInset, barY, barW * progress, barH, barH * 0.5)
        nvgFillColor(nvg, nvgRGBA(130, 210, 150, 200))
        nvgFill(nvg)
    end

    -- ── Color palette ──
    local dimColor = nvgRGBA(160, 155, 145, 160)
    local litColor = nvgRGBA(220, 215, 205, 240)
    local accentColor = nvgRGBA(130, 210, 150, 240)

    nvgLineCap(nvg, NVG_ROUND)
    nvgLineJoin(nvg, NVG_ROUND)

    -- ── Prev button ──
    local cx = prevX + btnSize * 0.5
    local cy = py + playerH * 0.5 - 1  -- slight upward shift to clear progress bar
    local s = 5.5  -- icon half-size
    nvgStrokeColor(nvg, litColor)
    nvgStrokeWidth(nvg, 1.8)
    -- bar
    nvgBeginPath(nvg)
    nvgMoveTo(nvg, cx - s, cy - s)
    nvgLineTo(nvg, cx - s, cy + s)
    nvgStroke(nvg)
    -- triangle
    nvgFillColor(nvg, litColor)
    nvgBeginPath(nvg)
    nvgMoveTo(nvg, cx + s, cy - s)
    nvgLineTo(nvg, cx - s + 1, cy)
    nvgLineTo(nvg, cx + s, cy + s)
    nvgClosePath(nvg)
    nvgFill(nvg)

    -- ── Play/Pause button (larger, with circle background) ──
    cx = playX + btnSize * 0.5
    local playR = 13
    -- Circle bg
    nvgBeginPath(nvg)
    nvgCircle(nvg, cx, cy, playR)
    if bgmIsPlaying then
        nvgFillColor(nvg, nvgRGBA(130, 210, 150, 50))
    else
        nvgFillColor(nvg, nvgRGBA(255, 255, 255, 25))
    end
    nvgFill(nvg)
    nvgBeginPath(nvg)
    nvgCircle(nvg, cx, cy, playR)
    nvgStrokeColor(nvg, bgmIsPlaying and accentColor or nvgRGBA(180, 175, 165, 120))
    nvgStrokeWidth(nvg, 1.5)
    nvgStroke(nvg)

    if bgmIsPlaying then
        -- Pause bars
        local bw = 3
        local bh = 11
        nvgFillColor(nvg, accentColor)
        nvgBeginPath(nvg)
        nvgRoundedRect(nvg, cx - 5, cy - bh * 0.5, bw, bh, 1)
        nvgFill(nvg)
        nvgBeginPath(nvg)
        nvgRoundedRect(nvg, cx + 2, cy - bh * 0.5, bw, bh, 1)
        nvgFill(nvg)
    else
        -- Play triangle (slightly offset right for visual centering)
        nvgFillColor(nvg, litColor)
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, cx - 4, cy - 6)
        nvgLineTo(nvg, cx + 7, cy)
        nvgLineTo(nvg, cx - 4, cy + 6)
        nvgClosePath(nvg)
        nvgFill(nvg)
    end

    -- ── Next button ──
    cx = nextX + btnSize * 0.5
    -- triangle
    nvgFillColor(nvg, litColor)
    nvgBeginPath(nvg)
    nvgMoveTo(nvg, cx - s, cy - s)
    nvgLineTo(nvg, cx + s - 1, cy)
    nvgLineTo(nvg, cx - s, cy + s)
    nvgClosePath(nvg)
    nvgFill(nvg)
    -- bar
    nvgStrokeColor(nvg, litColor)
    nvgStrokeWidth(nvg, 1.8)
    nvgBeginPath(nvg)
    nvgMoveTo(nvg, cx + s, cy - s)
    nvgLineTo(nvg, cx + s, cy + s)
    nvgStroke(nvg)

    -- ── Track info (left of controls) ──
    if infoW > 10 then
        local track = bgmTracks[bgmCurrentIdx]
        local title = track and track.title or "---"
        nvgFontFace(nvg, "sans")
        nvgFontSize(nvg, 11)
        nvgTextAlign(nvg, NVG_ALIGN_LEFT + NVG_ALIGN_MIDDLE)
        nvgFillColor(nvg, nvgRGBA(180, 175, 165, 200))
        nvgText(nvg, infoX, cy, title)
    end

    -- ── Volume controls (right side, before loop button) ──
    local volCy = py + playerH * 0.5 - 1
    local volIconS = 4  -- icon half-size
    -- Volume label (percentage)
    local volPct = string.format("%d%%", math.floor(bgmVolume * 100 + 0.5))
    nvgFontFace(nvg, "sans")
    nvgFontSize(nvg, 9)
    nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    nvgFillColor(nvg, nvgRGBA(160, 155, 145, 160))
    nvgText(nvg, volDnX + (smallBtn * 2 + 1) * 0.5, py + 6, volPct)

    -- Vol- button
    local vdCx = volDnX + smallBtn * 0.5
    nvgStrokeColor(nvg, dimColor)
    nvgStrokeWidth(nvg, 1.5)
    nvgBeginPath(nvg)
    nvgMoveTo(nvg, vdCx - volIconS, volCy)
    nvgLineTo(nvg, vdCx + volIconS, volCy)
    nvgStroke(nvg)

    -- Vol+ button
    local vuCx = volUpX + smallBtn * 0.5
    nvgStrokeColor(nvg, litColor)
    nvgStrokeWidth(nvg, 1.5)
    nvgBeginPath(nvg)
    nvgMoveTo(nvg, vuCx - volIconS, volCy)
    nvgLineTo(nvg, vuCx + volIconS, volCy)
    nvgStroke(nvg)
    nvgBeginPath(nvg)
    nvgMoveTo(nvg, vuCx, volCy - volIconS)
    nvgLineTo(nvg, vuCx, volCy + volIconS)
    nvgStroke(nvg)

    -- ── Loop mode button (right side) ──
    cx = loopX + btnSize * 0.5
    local loopActive = bgmLoopMode > 0
    local loopColor = loopActive and accentColor or dimColor

    if bgmLoopMode == 0 then
        -- No loop: right arrow
        nvgStrokeColor(nvg, loopColor)
        nvgStrokeWidth(nvg, 1.5)
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, cx - s, cy)
        nvgLineTo(nvg, cx + s, cy)
        nvgStroke(nvg)
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, cx + s * 0.3, cy - s * 0.6)
        nvgLineTo(nvg, cx + s, cy)
        nvgLineTo(nvg, cx + s * 0.3, cy + s * 0.6)
        nvgStroke(nvg)
    else
        -- Loop: circular arrow
        nvgStrokeColor(nvg, loopColor)
        nvgStrokeWidth(nvg, 1.5)
        local lr = s * 0.8
        nvgBeginPath(nvg)
        nvgArc(nvg, cx, cy, lr, -0.5, 4.0, NVG_CW)
        nvgStroke(nvg)
        -- Arrowhead
        local ax = cx + lr * math.cos(4.0)
        local ay = cy + lr * math.sin(4.0)
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, ax - 3.5, ay - 0.5)
        nvgLineTo(nvg, ax, ay)
        nvgLineTo(nvg, ax + 0.3, ay + 3.5)
        nvgStroke(nvg)
        if bgmLoopMode == 2 then
            -- "1" label for single-track loop
            nvgFontFace(nvg, "sans")
            nvgFontSize(nvg, 8)
            nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
            nvgFillColor(nvg, loopColor)
            nvgText(nvg, cx, cy, "1")
        end
    end
end

--- Handle click on music player area
function handleMusicPlayerClick(lx, ly)
    if not bgmPlayerLayout then return false end
    local L = bgmPlayerLayout
    -- Check bounds of whole player strip
    if ly < L.y or ly > L.y + L.h then return false end

    if hitTest(lx, ly, L.prevBtn) then
        bgmPrev()
        return true
    elseif hitTest(lx, ly, L.playBtn) then
        bgmToggle()
        return true
    elseif hitTest(lx, ly, L.nextBtn) then
        bgmNext()
        return true
    elseif hitTest(lx, ly, L.volDnBtn) then
        bgmVolume = math.max(0, bgmVolume - 0.1)
        if bgmSource then bgmSource.gain = bgmVolume end
        return true
    elseif hitTest(lx, ly, L.volUpBtn) then
        bgmVolume = math.min(1, bgmVolume + 0.1)
        if bgmSource then bgmSource.gain = bgmVolume end
        return true
    elseif hitTest(lx, ly, L.loopBtn) then
        bgmCycleLoop()
        return true
    end
    return false
end

--- Draw attribution text between grid bottom and toolbar top
function drawAttribution()
    local L = toolbarLayout
    if not L then return end

    -- Gap region: from grid bottom to toolbar top
    local gridBottom = gridOffY + GRID_H * cellSize
    local barTop = L.barY
    local gapH = barTop - gridBottom
    if gapH < 40 then return end  -- need at least 40px (20+text+20)

    nvgFontFace(nvg, "sans")
    nvgFontSize(nvg, 10)
    nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    nvgFillColor(nvg, nvgRGBA(140, 135, 125, 180))
    -- 20px above text top, 20px below text bottom (text ~10px tall, center offset 5px)
    local cy = math.max(gridBottom + 25, barTop - 25)
    nvgText(nvg, logW * 0.5, cy, "Based on sandspiel.club by Max Bittker | MIT License")
end

--- Draw compact FPS indicator (top-right capsule)
function drawFPS()
    local fps = time:GetFramesPerSecond()
    local label = string.format("%.0f FPS  S:%.0f R:%.0f",
        fps, perfStats.simTime, perfStats.renderTime)

    nvgFontFace(nvg, "sans")
    nvgFontSize(nvg, 11)
    nvgTextAlign(nvg, NVG_ALIGN_LEFT + NVG_ALIGN_MIDDLE)

    -- Measure text width for capsule background
    local _, bounds = nvgTextBounds(nvg, 0, 0, label)
    local tw = bounds[3] - bounds[1]
    local padH = 4
    local padV = 3
    local capW = tw + padH * 2
    local capH = 11 + padV * 2
    local capX = 4
    local capY = 4

    -- Color based on FPS range
    local cr, cg, cb
    if fps >= 50 then
        cr, cg, cb = 60, 180, 100   -- green
    elseif fps >= 30 then
        cr, cg, cb = 200, 170, 60   -- yellow
    else
        cr, cg, cb = 200, 80, 70    -- red
    end

    -- Capsule background
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, capX, capY, capW, capH, capH * 0.5)
    nvgFillColor(nvg, nvgRGBA(0, 0, 0, 120))
    nvgFill(nvg)

    -- Text
    nvgFillColor(nvg, nvgRGBA(cr, cg, cb, 230))
    nvgText(nvg, capX + padH, capY + capH * 0.5, label)
end

-------------------------------------------------------------------------------
-- Toolbar hit testing (uses precomputed layout, logical coords)
-------------------------------------------------------------------------------

function handleToolbarClick(lx, ly)
    local L = toolbarLayout
    if not L then return end

    -- Wind button
    local wb = L.windBtn
    if hitTest(lx, ly, wb) then
        isWindMode = true
        return
    end

    -- Element buttons
    for i, btn in ipairs(L.elemBtns) do
        if hitTest(lx, ly, btn) then
            selectedElement = btn.id
            isWindMode = false
            return
        end
    end

    -- Size buttons
    for i, btn in ipairs(L.sizeBtns) do
        if hitTest(lx, ly, btn) then
            brushSizeIdx = i
            return
        end
    end

    -- Eraser
    if hitTest(lx, ly, L.eraserBtn) then
        selectedElement = Species.Empty
        isWindMode = false
        return
    end

    -- Undo
    if hitTest(lx, ly, L.undoBtn) then
        universe:pop_undo()
        return
    end

    -- Pause
    if hitTest(lx, ly, L.pauseBtn) then
        isPaused = not isPaused
        return
    end

    -- Reset
    if hitTest(lx, ly, L.resetBtn) then
        universe:push_undo()
        universe:reset()
        return
    end
end

function hitTest(lx, ly, rect)
    return lx >= rect.x and lx <= rect.x + rect.w
       and ly >= rect.y and ly <= rect.y + rect.h
end
