-- ============================================================================
-- L3-03: 极简音游 HUD (Minimalist Rhythm Game HUD) — R2
-- 风格: 纯几何 + 大字体 + 高对比 + 负空间留白
-- 参考: Beat Saber, Monument Valley, Geometry Dash
-- 核心技法: 无阴影纯色块、超大数字、极简图标、负空间留白
-- R2 改进: 光影辉光、微纹理、状态分级、构图分区、动态反馈
-- R3 改进: note内填充、judgment尺寸分级、BPM/MAX COMBO、EQ倒影、双层score glow、
--          accuracy端点光晕、energy分段刻度、PERFECT十字闪光
-- R4 改进: CRT扫描线质感、hit line两端渐变、progress bar圆角端点
-- ============================================================================

require "LuaScripts/Utilities/Sample"

-- ============================================================================
-- Constants & Configuration
-- ============================================================================

local vg = nil
local fontId = -1

-- Resolution (Mode B: System logical)
local physW, physH, dpr, logicalW, logicalH

local globalTime = 0

-- === Color Palette (5 hues + graded variants) ===
local C = {
    bg       = {6, 6, 14},
    bgLight  = {12, 12, 26},
    cyan     = {0, 229, 255},
    cyanDim  = {0, 160, 180},
    magenta  = {255, 23, 68},
    magentaDim = {180, 16, 48},
    gold     = {255, 214, 0},
    goldDim  = {200, 168, 0},
    green    = {0, 230, 118},
    greenDim = {0, 170, 86},
    white    = {255, 255, 255},
}

-- Lane colors (one per lane)
local LANE_COUNT = 4
local LANE_COLORS = {C.cyan, C.magenta, C.green, C.gold}
local LANE_KEYS   = {"D", "F", "J", "K"}

-- Combo tier thresholds and colors
local COMBO_TIERS = {
    {threshold = 50, color = C.gold,    label = "FEVER"},
    {threshold = 30, color = C.magenta, label = "FIRE"},
    {threshold = 16, color = C.green,   label = "HOT"},
    {threshold = 8,  color = C.cyan,    label = "NICE"},
    {threshold = 0,  color = C.white,   label = ""},
}

-- === Game simulation state ===
local state = {
    score         = 0,
    displayScore  = 0,
    combo         = 0,
    maxCombo      = 0,
    multiplier    = 1,
    accuracy      = 100.0,
    energy        = 0.78,
    songProgress  = 0,
    songDuration  = 195,
    bpm           = 140,
    perfects = 0, greats = 0, goods = 0, misses = 0,
}

-- Notes in flight
local notes = {}
local noteSpawnTimer = 0
local NOTE_SPEED = 260

-- Hit ripples
local ripples = {}

-- Judgment feedbacks
local feedbacks = {}

-- Equalizer bars
local eqBars = {}
local EQ_COUNT = 20

-- Animation pulses
local beatPulse = 0
local comboPulse = 0
local lastBeatTime = 0
local missPulse = 0     -- screen flash on miss

-- Score glow
local scoreGlow = 0

-- Hit line beat flash
local hitLineFlash = 0

-- ============================================================================
-- Lifecycle
-- ============================================================================

function Start()
    SampleStart()
    graphics.windowTitle = "L3-03: Minimalist Rhythm HUD"

    vg = nvgCreate(1)
    if not vg then
        print("ERROR: NanoVG init failed")
        return
    end

    fontId = nvgCreateFont(vg, "sans", "Fonts/MiSans-Regular.ttf")
    if fontId == -1 then
        print("ERROR: Font load failed")
    end

    RecalcRes()

    for i = 1, EQ_COUNT do
        eqBars[i] = {value = 0, target = 0}
    end

    SampleInitMouseMode(MM_FREE)
    SubscribeToEvent(vg, "NanoVGRender", "HandleRender")
    SubscribeToEvent("Update", "HandleUpdate")
    SubscribeToEvent("ScreenMode", function() RecalcRes() end)

    print("=== L3-03: Minimalist Rhythm HUD R2 Started ===")
end

function Stop()
    if vg then nvgDelete(vg) end
end

function RecalcRes()
    physW = graphics:GetWidth()
    physH = graphics:GetHeight()
    dpr = graphics:GetDPR()
    logicalW = physW / dpr
    logicalH = physH / dpr
end

-- ============================================================================
-- Helpers
-- ============================================================================

--- Get combo tier info (color + label)
local function GetComboTier(combo)
    for _, tier in ipairs(COMBO_TIERS) do
        if combo >= tier.threshold then
            return tier
        end
    end
    return COMBO_TIERS[#COMBO_TIERS]
end

--- Lerp helper
local function lerp(a, b, t)
    return a + (b - a) * t
end

--- Clamp
local function clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

-- ============================================================================
-- Update (Game Simulation)
-- ============================================================================

---@param eventType string
---@param eventData UpdateEventData
function HandleUpdate(eventType, eventData)
    local dt = eventData["TimeStep"]:GetFloat()
    globalTime = globalTime + dt

    -- Song progress (loops)
    state.songProgress = math.fmod(globalTime / state.songDuration, 1.0)

    -- Beat pulse
    local beatInterval = 60.0 / state.bpm
    if globalTime - lastBeatTime >= beatInterval then
        lastBeatTime = globalTime
        beatPulse = 1.0
        hitLineFlash = 1.0
        for i = 1, EQ_COUNT do
            eqBars[i].target = 0.3 + math.random() * 0.7
        end
    end
    beatPulse = math.max(0, beatPulse - dt * 4.5)
    hitLineFlash = math.max(0, hitLineFlash - dt * 6.0)

    -- Decay pulses
    comboPulse = math.max(0, comboPulse - dt * 5.0)
    missPulse = math.max(0, missPulse - dt * 4.0)
    scoreGlow = math.max(0, scoreGlow - dt * 3.5)

    -- Spawn notes
    noteSpawnTimer = noteSpawnTimer + dt
    local spawnInterval = beatInterval * 0.5
    if noteSpawnTimer >= spawnInterval then
        noteSpawnTimer = noteSpawnTimer - spawnInterval
        SpawnNote()
    end

    UpdateNotes(dt)
    UpdateRipples(dt)
    UpdateFeedbacks(dt)

    -- Equalizer bar smooth decay
    for i = 1, EQ_COUNT do
        local bar = eqBars[i]
        if bar.value < bar.target then
            bar.value = math.min(bar.target, bar.value + dt * 8.0)
        else
            bar.value = math.max(0, bar.value - dt * 2.5)
        end
    end

    -- Animate score display
    if state.displayScore < state.score then
        local diff = state.score - state.displayScore
        state.displayScore = state.displayScore + math.ceil(diff * dt * 8)
        if state.displayScore > state.score then
            state.displayScore = state.score
        end
    end

    -- Energy slow regen
    state.energy = math.min(1.0, state.energy + dt * 0.008)
end

function SpawnNote()
    if math.random() < 0.25 then return end
    local lane = math.random(1, LANE_COUNT)
    table.insert(notes, {lane = lane, y = -30, alive = true})
end

function UpdateNotes(dt)
    local hitY = logicalH * 0.72
    for i = #notes, 1, -1 do
        local n = notes[i]
        n.y = n.y + NOTE_SPEED * dt
        if n.alive and n.y >= hitY - 4 and n.y <= hitY + 25 then
            n.alive = false
            HitNote(n)
        end
        if n.y > logicalH + 50 then
            table.remove(notes, i)
        end
    end
end

function HitNote(note)
    local r = math.random()
    local judgment, jColor, pts
    if r < 0.55 then
        judgment, jColor, pts = "PERFECT", C.cyan, 300
        state.perfects = state.perfects + 1
    elseif r < 0.85 then
        judgment, jColor, pts = "GREAT", C.green, 200
        state.greats = state.greats + 1
    elseif r < 0.95 then
        judgment, jColor, pts = "GOOD", C.gold, 100
        state.goods = state.goods + 1
    else
        judgment, jColor, pts = "MISS", C.magenta, 0
        state.misses = state.misses + 1
        state.combo = 0
        state.multiplier = 1
        state.energy = math.max(0, state.energy - 0.05)
        missPulse = 1.0
    end

    if judgment ~= "MISS" then
        state.combo = state.combo + 1
        if state.combo > state.maxCombo then state.maxCombo = state.combo end
        if state.combo >= 32 then state.multiplier = 8
        elseif state.combo >= 16 then state.multiplier = 4
        elseif state.combo >= 8 then state.multiplier = 2
        else state.multiplier = 1 end
        state.score = state.score + pts * state.multiplier
        state.energy = math.min(1.0, state.energy + 0.015)
        comboPulse = 1.0
        scoreGlow = 1.0
    end

    -- Accuracy
    local total = state.perfects + state.greats + state.goods + state.misses
    if total > 0 then
        state.accuracy = (state.perfects * 100 + state.greats * 75 + state.goods * 50) / total
    end

    -- Hit ripple (dual ring)
    local lx = GetLaneX(note.lane)
    local hitY = logicalH * 0.72
    table.insert(ripples, {
        x = lx, y = hitY, time = 0, maxTime = 0.5,
        color = LANE_COLORS[note.lane], judgment = judgment,
    })

    -- Judgment feedback
    local centerX = logicalW * 0.5
    table.insert(feedbacks, {
        text = judgment, x = centerX, y = hitY - 50,
        time = 0, maxTime = 0.7, color = jColor,
    })
end

function UpdateRipples(dt)
    for i = #ripples, 1, -1 do
        ripples[i].time = ripples[i].time + dt
        if ripples[i].time >= ripples[i].maxTime then
            table.remove(ripples, i)
        end
    end
end

function UpdateFeedbacks(dt)
    for i = #feedbacks, 1, -1 do
        local f = feedbacks[i]
        f.time = f.time + dt
        f.y = f.y - dt * 55
        if f.time >= f.maxTime then
            table.remove(feedbacks, i)
        end
    end
end

function GetLaneX(lane)
    local areaW = logicalW * 0.36
    local startX = (logicalW - areaW) * 0.5
    local spacing = areaW / (LANE_COUNT - 1)
    return startX + (lane - 1) * spacing
end

-- ============================================================================
-- Rendering
-- ============================================================================

function HandleRender(eventType, eventData)
    if not vg then return end

    nvgBeginFrame(vg, logicalW, logicalH, dpr)

    -- Render pipeline (back to front, 18 layers)
    DrawBackground()          -- L1: dark fill + micro grid
    DrawBeatPulse()           -- L2: colored line pulse on beat
    DrawMissFlash()           -- L3: red edge flash on miss
    DrawZoneSeparators()      -- L4: subtle horizontal zone dividers
    DrawEnergyBar()           -- L5: top energy bar (thicker, gradient)
    DrawNoteLanes()           -- L6: vertical lane guides
    DrawRhythmGrid()          -- L7: scrolling horizontal beat lines
    DrawNotes()               -- L8: falling geometric notes (stroke + glow)
    DrawHitLine()             -- L9: horizontal hit line (beat flash)
    DrawRipples()             -- L10: expanding hit rings (dual ring)
    DrawFeedbacks()           -- L11: judgment text (glow + float)
    DrawScore()               -- L12: massive center score (glow halo)
    DrawHUDInfo()             -- L12b: BPM + MAX COMBO small info elements
    DrawCombo()               -- L13: left combo (tier colors + tier label)
    DrawAccuracyRing()        -- L14: right accuracy ring (glow + flicker)
    DrawMultiplierArc()       -- L15: multiplier arc segments
    DrawEqualizer()           -- L16: bottom eq bars (gradient colored)
    DrawSongProgress()        -- L17: bottom progress bar
    DrawCornerVignette()      -- L18: subtle corner darkening

    nvgEndFrame(vg)
end

-- --- L1: Background (dark + micro dot grid) ---
function DrawBackground()
    nvgBeginPath(vg)
    nvgRect(vg, 0, 0, logicalW, logicalH)
    nvgFillColor(vg, nvgRGBA(C.bg[1], C.bg[2], C.bg[3], 255))
    nvgFill(vg)

    -- Micro dot grid (very subtle texture)
    local dotSpacing = 28
    local cols = math.ceil(logicalW / dotSpacing)
    local rows = math.ceil(logicalH / dotSpacing)
    for row = 0, rows do
        for col = 0, cols do
            local dx = col * dotSpacing
            local dy = row * dotSpacing
            -- Fade towards edges
            local cx = logicalW * 0.5
            local cy = logicalH * 0.5
            local dist = math.sqrt((dx - cx)^2 + (dy - cy)^2)
            local maxDist = math.sqrt(cx * cx + cy * cy)
            local fadeA = math.max(0, math.floor(6 * (1 - dist / maxDist * 0.8)))
            if fadeA > 0 then
                nvgBeginPath(vg)
                nvgCircle(vg, dx, dy, 0.5)
                nvgFillColor(vg, nvgRGBA(255, 255, 255, fadeA))
                nvgFill(vg)
            end
        end
    end

    -- R4: CRT scan line (slow sweeping horizontal highlight band)
    local scanSpeed = 0.08  -- slow sweep
    local scanPos = math.fmod(globalTime * scanSpeed, 1.0)
    local scanY = scanPos * (logicalH + 80) - 40
    local scanH = 60
    nvgBeginPath(vg)
    nvgRect(vg, 0, scanY, logicalW, scanH)
    nvgFillPaint(vg, nvgLinearGradient(vg, 0, scanY, 0, scanY + scanH,
        nvgRGBA(255, 255, 255, 0),
        nvgRGBA(255, 255, 255, 3)))
    nvgFill(vg)
    nvgBeginPath(vg)
    nvgRect(vg, 0, scanY + scanH, logicalW, scanH)
    nvgFillPaint(vg, nvgLinearGradient(vg, 0, scanY + scanH, 0, scanY + scanH * 2,
        nvgRGBA(255, 255, 255, 3),
        nvgRGBA(255, 255, 255, 0)))
    nvgFill(vg)
end

-- --- L2: Beat Pulse (colored horizontal line sweep) ---
function DrawBeatPulse()
    if beatPulse <= 0 then return end

    -- Horizontal line sweeping from center outward
    local tier = GetComboTier(state.combo)
    local tc = tier.color
    local a = math.floor(25 * beatPulse)
    local centerY = logicalH * 0.5
    local sweep = (1 - beatPulse) * logicalH * 0.5

    -- Top line sweeping up
    nvgBeginPath(vg)
    nvgRect(vg, 0, centerY - sweep, logicalW, 1)
    nvgFillColor(vg, nvgRGBA(tc[1], tc[2], tc[3], a))
    nvgFill(vg)

    -- Bottom line sweeping down
    nvgBeginPath(vg)
    nvgRect(vg, 0, centerY + sweep, logicalW, 1)
    nvgFillColor(vg, nvgRGBA(tc[1], tc[2], tc[3], a))
    nvgFill(vg)

    -- Subtle full-screen tint
    local bgA = math.floor(5 * beatPulse)
    if bgA > 0 then
        nvgBeginPath(vg)
        nvgRect(vg, 0, 0, logicalW, logicalH)
        nvgFillColor(vg, nvgRGBA(tc[1], tc[2], tc[3], bgA))
        nvgFill(vg)
    end
end

-- --- L3: Miss Flash (red edge vignette flash) ---
function DrawMissFlash()
    if missPulse <= 0 then return end
    local a = math.floor(40 * missPulse)
    local band = logicalW * 0.15

    -- Left edge
    nvgBeginPath(vg)
    nvgRect(vg, 0, 0, band, logicalH)
    nvgFillPaint(vg, nvgLinearGradient(vg, 0, 0, band, 0,
        nvgRGBA(C.magenta[1], C.magenta[2], C.magenta[3], a),
        nvgRGBA(C.magenta[1], C.magenta[2], C.magenta[3], 0)))
    nvgFill(vg)

    -- Right edge
    nvgBeginPath(vg)
    nvgRect(vg, logicalW - band, 0, band, logicalH)
    nvgFillPaint(vg, nvgLinearGradient(vg, logicalW - band, 0, logicalW, 0,
        nvgRGBA(C.magenta[1], C.magenta[2], C.magenta[3], 0),
        nvgRGBA(C.magenta[1], C.magenta[2], C.magenta[3], a)))
    nvgFill(vg)
end

-- --- L4: Zone Separators (subtle horizontal dividers) ---
function DrawZoneSeparators()
    -- Separator between HUD zone and game zone
    local sep1Y = logicalH * 0.24
    DrawFadeLine(sep1Y, logicalW * 0.3, 8)

    -- Separator between game zone and bottom zone
    local sep2Y = logicalH * 0.80
    DrawFadeLine(sep2Y, logicalW * 0.3, 8)
end

--- Draw a centered horizontal fade-in-fade-out line
function DrawFadeLine(y, halfW, alpha)
    local cx = logicalW * 0.5

    -- Left half: transparent → bright
    nvgBeginPath(vg)
    nvgRect(vg, cx - halfW, y, halfW, 1)
    nvgFillPaint(vg, nvgLinearGradient(vg,
        cx - halfW, y, cx, y,
        nvgRGBA(255, 255, 255, 0),
        nvgRGBA(255, 255, 255, alpha)))
    nvgFill(vg)

    -- Right half: bright → transparent
    nvgBeginPath(vg)
    nvgRect(vg, cx, y, halfW, 1)
    nvgFillPaint(vg, nvgLinearGradient(vg,
        cx, y, cx + halfW, y,
        nvgRGBA(255, 255, 255, alpha),
        nvgRGBA(255, 255, 255, 0)))
    nvgFill(vg)
end

-- --- L5: Energy Bar (top edge, 3px, gradient + glow) ---
function DrawEnergyBar()
    local barH = 3
    local fillW = logicalW * state.energy

    -- Track
    nvgBeginPath(vg)
    nvgRect(vg, 0, 0, logicalW, barH)
    nvgFillColor(vg, nvgRGBA(255, 255, 255, 8))
    nvgFill(vg)

    -- Color by energy level
    local isLow = state.energy < 0.3
    local colA, colB
    if isLow then
        colA = C.magenta
        colB = C.magentaDim
    else
        colA = C.cyan
        colB = C.cyanDim
    end

    -- Fill (gradient left to right)
    nvgBeginPath(vg)
    nvgRect(vg, 0, 0, fillW, barH)
    nvgFillPaint(vg, nvgLinearGradient(vg, 0, 0, fillW, 0,
        nvgRGBA(colB[1], colB[2], colB[3], 180),
        nvgRGBA(colA[1], colA[2], colA[3], 255)))
    nvgFill(vg)

    -- Glow below the bar (subtle color spill)
    local glowH = 8
    nvgBeginPath(vg)
    nvgRect(vg, 0, barH, fillW, glowH)
    nvgFillPaint(vg, nvgLinearGradient(vg, 0, barH, 0, barH + glowH,
        nvgRGBA(colA[1], colA[2], colA[3], 25),
        nvgRGBA(colA[1], colA[2], colA[3], 0)))
    nvgFill(vg)

    -- R3: Segment tick marks (at 25%, 50%, 75%)
    for _, frac in ipairs({0.25, 0.5, 0.75}) do
        local tickX = logicalW * frac
        nvgBeginPath(vg)
        nvgRect(vg, tickX, 0, 1, barH + 2)
        nvgFillColor(vg, nvgRGBA(255, 255, 255, 10))
        nvgFill(vg)
    end

    -- Low energy warning: pulse
    if isLow then
        local pulseA = math.floor(20 * (0.5 + 0.5 * math.sin(globalTime * 6)))
        nvgBeginPath(vg)
        nvgRect(vg, 0, 0, fillW, barH)
        nvgFillColor(vg, nvgRGBA(255, 255, 255, pulseA))
        nvgFill(vg)
    end
end

-- --- L12: Score (top center, massive + glow halo) ---
function DrawScore()
    local cx = logicalW * 0.5
    local labelY = logicalH * 0.055

    nvgFontFaceId(vg, fontId)

    -- "SCORE" micro-label
    nvgTextAlign(vg, NVG_ALIGN_CENTER + NVG_ALIGN_BOTTOM)
    nvgFontSize(vg, 10)
    nvgFillColor(vg, nvgRGBA(255, 255, 255, 40))
    nvgText(vg, cx, labelY, "SCORE", nil)

    local scoreStr = FormatNumber(math.floor(state.displayScore))
    local numY = labelY + 4

    -- R3: Dual-layer score glow (outer diffuse + inner bright core)
    if scoreGlow > 0 then
        local tier = GetComboTier(state.combo)
        local tc = tier.color

        -- Outer layer: large diffuse halo
        local outerA = math.floor(22 * scoreGlow)
        local outerR = 65 + scoreGlow * 25
        nvgBeginPath(vg)
        nvgCircle(vg, cx, numY + 22, outerR)
        nvgFillPaint(vg, nvgRadialGradient(vg, cx, numY + 22,
            outerR * 0.15, outerR,
            nvgRGBA(tc[1], tc[2], tc[3], outerA),
            nvgRGBA(tc[1], tc[2], tc[3], 0)))
        nvgFill(vg)

        -- Inner layer: tight bright core
        local innerA = math.floor(50 * scoreGlow)
        local innerR = 25 + scoreGlow * 10
        nvgBeginPath(vg)
        nvgCircle(vg, cx, numY + 22, innerR)
        nvgFillPaint(vg, nvgRadialGradient(vg, cx, numY + 22,
            0, innerR,
            nvgRGBA(255, 255, 255, math.floor(innerA * 0.5)),
            nvgRGBA(tc[1], tc[2], tc[3], 0)))
        nvgFill(vg)
    end

    -- Score number (hero element)
    nvgTextAlign(vg, NVG_ALIGN_CENTER + NVG_ALIGN_TOP)
    nvgFontSize(vg, 72)
    nvgFillColor(vg, nvgRGBA(255, 255, 255, 255))
    nvgText(vg, cx, numY, scoreStr, nil)

    -- Multiplier badge (below score)
    if state.multiplier > 1 then
        local mulY = numY + 68
        nvgFontSize(vg, 13)
        nvgTextAlign(vg, NVG_ALIGN_CENTER + NVG_ALIGN_TOP)
        nvgFillColor(vg, nvgRGBA(C.gold[1], C.gold[2], C.gold[3], 180))
        nvgText(vg, cx, mulY, "×" .. state.multiplier, nil)
    end
end

-- --- L12b: HUD Info (R3: BPM + MAX COMBO small elements) ---
function DrawHUDInfo()
    nvgFontFaceId(vg, fontId)

    -- BPM (left side, below multiplier arc area)
    local bpmX = logicalW * 0.10
    local bpmY = logicalH * 0.06

    -- BPM value
    nvgTextAlign(vg, NVG_ALIGN_CENTER + NVG_ALIGN_BOTTOM)
    nvgFontSize(vg, 14)
    nvgFillColor(vg, nvgRGBA(255, 255, 255, 55))
    nvgText(vg, bpmX, bpmY, tostring(state.bpm), nil)

    -- "BPM" label
    nvgTextAlign(vg, NVG_ALIGN_CENTER + NVG_ALIGN_TOP)
    nvgFontSize(vg, 7)
    nvgFillColor(vg, nvgRGBA(255, 255, 255, 30))
    nvgText(vg, bpmX, bpmY + 2, "BPM", nil)

    -- MAX COMBO (right side, below accuracy ring)
    local mcX = logicalW * 0.90
    local mcY = logicalH * 0.24 + 12

    nvgTextAlign(vg, NVG_ALIGN_CENTER + NVG_ALIGN_BOTTOM)
    nvgFontSize(vg, 13)
    nvgFillColor(vg, nvgRGBA(255, 255, 255, 50))
    nvgText(vg, mcX, mcY, tostring(state.maxCombo), nil)

    -- "MAX" label
    nvgTextAlign(vg, NVG_ALIGN_CENTER + NVG_ALIGN_TOP)
    nvgFontSize(vg, 7)
    nvgFillColor(vg, nvgRGBA(255, 255, 255, 25))
    nvgText(vg, mcX, mcY + 2, "MAX", nil)
end

-- --- L13: Combo (left side, tier-colored) ---
function DrawCombo()
    if state.combo < 2 then return end

    local x = logicalW * 0.10
    local y = logicalH * 0.15

    local tier = GetComboTier(state.combo)
    local tc = tier.color

    nvgFontFaceId(vg, fontId)

    -- Combo glow (behind number)
    if comboPulse > 0.1 then
        local gA = math.floor(25 * comboPulse)
        nvgBeginPath(vg)
        nvgCircle(vg, x, y - 10, 35)
        nvgFillPaint(vg, nvgRadialGradient(vg, x, y - 10,
            5, 35,
            nvgRGBA(tc[1], tc[2], tc[3], gA),
            nvgRGBA(tc[1], tc[2], tc[3], 0)))
        nvgFill(vg)
    end

    -- Combo number
    local scale = 1.0 + comboPulse * 0.18
    nvgTextAlign(vg, NVG_ALIGN_CENTER + NVG_ALIGN_BOTTOM)
    nvgFontSize(vg, 48 * scale)
    nvgFillColor(vg, nvgRGBA(tc[1], tc[2], tc[3], 255))
    nvgText(vg, x, y, tostring(state.combo), nil)

    -- "COMBO" label
    nvgFontSize(vg, 9)
    nvgTextAlign(vg, NVG_ALIGN_CENTER + NVG_ALIGN_TOP)
    nvgFillColor(vg, nvgRGBA(255, 255, 255, 50))
    nvgText(vg, x, y + 4, "COMBO", nil)

    -- Tier label (e.g. "FEVER", "FIRE")
    if #tier.label > 0 then
        nvgFontSize(vg, 11)
        nvgTextAlign(vg, NVG_ALIGN_CENTER + NVG_ALIGN_TOP)
        nvgFillColor(vg, nvgRGBA(tc[1], tc[2], tc[3], 140))
        nvgText(vg, x, y + 18, tier.label, nil)
    end
end

-- --- L14: Accuracy Ring (right side, glow + low flicker) ---
function DrawAccuracyRing()
    local cx = logicalW * 0.90
    local cy = logicalH * 0.12
    local radius = 28

    -- Tier color
    local ac
    if state.accuracy >= 95 then ac = C.cyan
    elseif state.accuracy >= 85 then ac = C.green
    elseif state.accuracy >= 70 then ac = C.gold
    else ac = C.magenta end

    -- Low accuracy flicker
    local flickerAlpha = 1.0
    if state.accuracy < 70 then
        flickerAlpha = 0.6 + 0.4 * math.abs(math.sin(globalTime * 5))
    end

    -- Glow behind ring
    local glowA = math.floor(18 * flickerAlpha)
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy, radius + 12)
    nvgFillPaint(vg, nvgRadialGradient(vg, cx, cy,
        radius * 0.5, radius + 12,
        nvgRGBA(ac[1], ac[2], ac[3], glowA),
        nvgRGBA(ac[1], ac[2], ac[3], 0)))
    nvgFill(vg)

    -- Background ring (full, dim)
    nvgBeginPath(vg)
    nvgArc(vg, cx, cy, radius, 0, math.pi * 2, NVG_CW)
    nvgStrokeWidth(vg, 2.5)
    nvgStrokeColor(vg, nvgRGBA(255, 255, 255, 12))
    nvgStroke(vg)

    -- Accuracy arc (from 12 o'clock)
    local angle = (state.accuracy / 100) * math.pi * 2
    local startA = -math.pi / 2
    local arcAlpha = math.floor(220 * flickerAlpha)
    nvgBeginPath(vg)
    nvgArc(vg, cx, cy, radius, startA, startA + angle, NVG_CW)
    nvgStrokeWidth(vg, 2.5)
    nvgStrokeColor(vg, nvgRGBA(ac[1], ac[2], ac[3], arcAlpha))
    nvgStroke(vg)

    -- Arc endpoint dot + R3: glow halo
    local endAngle = startA + angle
    local dotX = cx + math.cos(endAngle) * radius
    local dotY = cy + math.sin(endAngle) * radius

    -- R3: Endpoint glow halo
    local dotGlowR = 10
    nvgBeginPath(vg)
    nvgCircle(vg, dotX, dotY, dotGlowR)
    nvgFillPaint(vg, nvgRadialGradient(vg, dotX, dotY,
        1, dotGlowR,
        nvgRGBA(ac[1], ac[2], ac[3], math.floor(arcAlpha * 0.25)),
        nvgRGBA(ac[1], ac[2], ac[3], 0)))
    nvgFill(vg)

    -- Dot core
    nvgBeginPath(vg)
    nvgCircle(vg, dotX, dotY, 3)
    nvgFillColor(vg, nvgRGBA(ac[1], ac[2], ac[3], arcAlpha))
    nvgFill(vg)

    -- Percentage text
    nvgFontFaceId(vg, fontId)
    nvgTextAlign(vg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    nvgFontSize(vg, 16)
    nvgFillColor(vg, nvgRGBA(255, 255, 255, math.floor(230 * flickerAlpha)))
    nvgText(vg, cx, cy - 2, string.format("%.1f", state.accuracy), nil)

    -- "%" small
    nvgFontSize(vg, 9)
    nvgFillColor(vg, nvgRGBA(255, 255, 255, 60))
    nvgText(vg, cx, cy + 12, "%", nil)

    -- "ACCURACY" label
    nvgTextAlign(vg, NVG_ALIGN_CENTER + NVG_ALIGN_TOP)
    nvgFontSize(vg, 8)
    nvgFillColor(vg, nvgRGBA(255, 255, 255, 35))
    nvgText(vg, cx, cy + radius + 10, "ACCURACY", nil)
end

-- --- L15: Multiplier Arc ---
function DrawMultiplierArc()
    if state.multiplier <= 1 then return end

    local cx = logicalW * 0.10
    local cy = logicalH * 0.15 - 42
    local radius = 18

    local segments = 0
    if state.multiplier >= 8 then segments = 3
    elseif state.multiplier >= 4 then segments = 2
    elseif state.multiplier >= 2 then segments = 1 end

    local gapAngle = 0.15
    local segAngle = (math.pi * 2 - gapAngle * 3) / 3
    local startAngle = -math.pi / 2

    for i = 1, 3 do
        local a0 = startAngle + (i - 1) * (segAngle + gapAngle)
        local a1 = a0 + segAngle
        nvgBeginPath(vg)
        nvgArc(vg, cx, cy, radius, a0, a1, NVG_CW)
        nvgStrokeWidth(vg, 2)
        if i <= segments then
            nvgStrokeColor(vg, nvgRGBA(C.gold[1], C.gold[2], C.gold[3], 200))
        else
            nvgStrokeColor(vg, nvgRGBA(255, 255, 255, 12))
        end
        nvgStroke(vg)
    end
end

-- --- L6: Note Lanes ---
function DrawNoteLanes()
    local hitY = logicalH * 0.72
    local topY = logicalH * 0.28

    for i = 1, LANE_COUNT do
        local x = GetLaneX(i)
        local lc = LANE_COLORS[i]

        -- Vertical guide (gradient: fading from hit line upward)
        nvgBeginPath(vg)
        nvgMoveTo(vg, x, topY)
        nvgLineTo(vg, x, hitY)
        nvgStrokeWidth(vg, 1)
        nvgStrokePaint(vg, nvgLinearGradient(vg, x, topY, x, hitY,
            nvgRGBA(lc[1], lc[2], lc[3], 0),
            nvgRGBA(lc[1], lc[2], lc[3], 15)))
        nvgStroke(vg)

        -- Key label below hit line
        nvgFontFaceId(vg, fontId)
        nvgTextAlign(vg, NVG_ALIGN_CENTER + NVG_ALIGN_TOP)
        nvgFontSize(vg, 10)
        nvgFillColor(vg, nvgRGBA(lc[1], lc[2], lc[3], 30))
        nvgText(vg, x, hitY + 14, LANE_KEYS[i], nil)
    end
end

-- --- L7: Rhythm Grid ---
function DrawRhythmGrid()
    local hitY = logicalH * 0.72
    local topY = logicalH * 0.28

    local beatInterval = 60.0 / state.bpm
    local pixelsPerBeat = NOTE_SPEED * beatInterval
    local offset = math.fmod(globalTime, beatInterval) / beatInterval * pixelsPerBeat

    local areaW = logicalW * 0.36
    local startX = (logicalW - areaW) * 0.5 - 20
    local endX = startX + areaW + 40

    local y = topY - offset
    while y < hitY do
        if y >= topY then
            local distFromTop = y - topY
            local distFromBottom = hitY - y
            local edgeFade = 1.0
            if distFromTop < 30 then edgeFade = distFromTop / 30 end
            if distFromBottom < 20 then edgeFade = math.min(edgeFade, distFromBottom / 20) end

            local a = math.floor(7 * edgeFade)
            if a > 0 then
                nvgBeginPath(vg)
                nvgMoveTo(vg, startX, y)
                nvgLineTo(vg, endX, y)
                nvgStrokeWidth(vg, 0.5)
                nvgStrokeColor(vg, nvgRGBA(255, 255, 255, a))
                nvgStroke(vg)
            end
        end
        y = y + pixelsPerBeat
    end
end

-- --- L9: Hit Line (beat flash) ---
function DrawHitLine()
    local y = logicalH * 0.72
    local areaW = logicalW * 0.36
    local startX = (logicalW - areaW) * 0.5 - 30
    local endX = startX + areaW + 60

    -- Beat flash glow (horizontal band)
    if hitLineFlash > 0 then
        local flashA = math.floor(30 * hitLineFlash)
        local flashH = 6
        nvgBeginPath(vg)
        nvgRect(vg, startX, y - flashH, endX - startX, flashH * 2)
        nvgFillPaint(vg, nvgLinearGradient(vg, 0, y - flashH, 0, y + flashH,
            nvgRGBA(255, 255, 255, 0),
            nvgRGBA(255, 255, 255, flashA)))
        nvgFill(vg)
        -- Center bright line
        nvgBeginPath(vg)
        nvgMoveTo(vg, startX, y)
        nvgLineTo(vg, endX, y)
        nvgStrokeWidth(vg, 1.5)
        nvgStrokeColor(vg, nvgRGBA(255, 255, 255, math.floor(80 * hitLineFlash)))
        nvgStroke(vg)
    end

    -- R4: Main line with gradient fade at both ends (no hard cutoff)
    local fadeLen = 40
    -- Left fade
    nvgBeginPath(vg)
    nvgRect(vg, startX, y - 0.5, fadeLen, 1)
    nvgFillPaint(vg, nvgLinearGradient(vg, startX, y, startX + fadeLen, y,
        nvgRGBA(255, 255, 255, 0),
        nvgRGBA(255, 255, 255, 35)))
    nvgFill(vg)
    -- Center solid
    nvgBeginPath(vg)
    nvgRect(vg, startX + fadeLen, y - 0.5, (endX - startX) - fadeLen * 2, 1)
    nvgFillColor(vg, nvgRGBA(255, 255, 255, 35))
    nvgFill(vg)
    -- Right fade
    nvgBeginPath(vg)
    nvgRect(vg, endX - fadeLen, y - 0.5, fadeLen, 1)
    nvgFillPaint(vg, nvgLinearGradient(vg, endX - fadeLen, y, endX, y,
        nvgRGBA(255, 255, 255, 35),
        nvgRGBA(255, 255, 255, 0)))
    nvgFill(vg)

    -- Hit zone dots (per lane, with glow)
    for i = 1, LANE_COUNT do
        local x = GetLaneX(i)
        local lc = LANE_COLORS[i]

        -- Dot glow
        nvgBeginPath(vg)
        nvgCircle(vg, x, y, 8)
        nvgFillPaint(vg, nvgRadialGradient(vg, x, y, 1, 8,
            nvgRGBA(lc[1], lc[2], lc[3], 20),
            nvgRGBA(lc[1], lc[2], lc[3], 0)))
        nvgFill(vg)

        -- Dot
        nvgBeginPath(vg)
        nvgCircle(vg, x, y, 3.5)
        nvgFillColor(vg, nvgRGBA(lc[1], lc[2], lc[3], 100))
        nvgFill(vg)
    end
end

-- --- L8: Notes (falling, stroke + inner glow) ---
function DrawNotes()
    local noteSize = 11
    local topY = logicalH * 0.28

    for _, n in ipairs(notes) do
        if n.alive then
            local x = GetLaneX(n.lane)
            local col = LANE_COLORS[n.lane]

            local fadeIn = math.min(1.0, (n.y - topY + 30) / 40)
            if fadeIn <= 0 then goto continue end

            -- Proximity glow (brighter near hit line)
            local hitY = logicalH * 0.72
            local proximity = 1 - clamp((hitY - n.y) / (hitY - topY), 0, 1)
            local glowIntensity = proximity * proximity * fadeIn

            -- Note glow (faint radial behind the note)
            if glowIntensity > 0.1 then
                local gA = math.floor(20 * glowIntensity)
                nvgBeginPath(vg)
                nvgCircle(vg, x, n.y, noteSize + 6)
                nvgFillPaint(vg, nvgRadialGradient(vg, x, n.y,
                    noteSize * 0.3, noteSize + 6,
                    nvgRGBA(col[1], col[2], col[3], gA),
                    nvgRGBA(col[1], col[2], col[3], 0)))
                nvgFill(vg)
            end

            local a = math.floor(220 * fadeIn)
            DrawNoteShape(x, n.y, noteSize, n.lane, col, a)
        end
        ::continue::
    end
end

function DrawNoteShape(x, y, size, lane, col, alpha)
    nvgBeginPath(vg)

    local shape = lane
    if shape == 1 then
        -- Diamond
        nvgMoveTo(vg, x, y - size)
        nvgLineTo(vg, x + size, y)
        nvgLineTo(vg, x, y + size)
        nvgLineTo(vg, x - size, y)
        nvgClosePath(vg)
    elseif shape == 2 then
        -- Circle
        nvgCircle(vg, x, y, size)
    elseif shape == 3 then
        -- Triangle
        nvgMoveTo(vg, x, y - size)
        nvgLineTo(vg, x + size * 0.87, y + size * 0.5)
        nvgLineTo(vg, x - size * 0.87, y + size * 0.5)
        nvgClosePath(vg)
    elseif shape == 4 then
        -- Square
        local hs = size * 0.82
        nvgRect(vg, x - hs, y - hs, hs * 2, hs * 2)
    end

    -- R3: Inner fill (semi-transparent, adds material feel)
    nvgFillColor(vg, nvgRGBA(col[1], col[2], col[3], math.floor(alpha * 0.12)))
    nvgFill(vg)

    -- Stroke outline
    nvgStrokeWidth(vg, 2)
    nvgStrokeColor(vg, nvgRGBA(col[1], col[2], col[3], alpha))
    nvgStroke(vg)
end

-- --- L10: Hit Ripples (dual expanding rings) ---
function DrawRipples()
    for _, r in ipairs(ripples) do
        local t = r.time / r.maxTime
        local col = r.color

        -- Outer ring
        local radius1 = 8 + t * 32
        local alpha1 = math.floor(140 * (1 - t))
        local lw1 = 1.5 * (1 - t * 0.6)
        nvgBeginPath(vg)
        nvgCircle(vg, r.x, r.y, radius1)
        nvgStrokeWidth(vg, lw1)
        nvgStrokeColor(vg, nvgRGBA(col[1], col[2], col[3], alpha1))
        nvgStroke(vg)

        -- Inner ring (delayed, smaller)
        if t > 0.08 then
            local t2 = (t - 0.08) / 0.92
            local radius2 = 4 + t2 * 22
            local alpha2 = math.floor(80 * (1 - t2))
            nvgBeginPath(vg)
            nvgCircle(vg, r.x, r.y, radius2)
            nvgStrokeWidth(vg, 1)
            nvgStrokeColor(vg, nvgRGBA(col[1], col[2], col[3], alpha2))
            nvgStroke(vg)
        end

        -- Center flash (PERFECT only)
        if r.judgment == "PERFECT" and t < 0.15 then
            local flashT = t / 0.15
            local flashA = math.floor(80 * (1 - flashT))
            nvgBeginPath(vg)
            nvgCircle(vg, r.x, r.y, 5 + flashT * 8)
            nvgFillPaint(vg, nvgRadialGradient(vg, r.x, r.y,
                0, 5 + flashT * 8,
                nvgRGBA(255, 255, 255, flashA),
                nvgRGBA(255, 255, 255, 0)))
            nvgFill(vg)
        end

        -- R3: PERFECT cross flash (expanding + and × lines)
        if r.judgment == "PERFECT" and t < 0.25 then
            local ct = t / 0.25
            local crossLen = 6 + ct * 18
            local crossA = math.floor(100 * (1 - ct))
            local crossW = 1.5 * (1 - ct * 0.5)

            nvgStrokeWidth(vg, crossW)
            nvgStrokeColor(vg, nvgRGBA(255, 255, 255, crossA))

            -- Vertical line
            nvgBeginPath(vg)
            nvgMoveTo(vg, r.x, r.y - crossLen)
            nvgLineTo(vg, r.x, r.y + crossLen)
            nvgStroke(vg)

            -- Horizontal line
            nvgBeginPath(vg)
            nvgMoveTo(vg, r.x - crossLen, r.y)
            nvgLineTo(vg, r.x + crossLen, r.y)
            nvgStroke(vg)

            -- Diagonal lines (× shape, smaller)
            local dLen = crossLen * 0.6
            local dA = math.floor(crossA * 0.5)
            nvgStrokeColor(vg, nvgRGBA(col[1], col[2], col[3], dA))

            nvgBeginPath(vg)
            nvgMoveTo(vg, r.x - dLen, r.y - dLen)
            nvgLineTo(vg, r.x + dLen, r.y + dLen)
            nvgStroke(vg)

            nvgBeginPath(vg)
            nvgMoveTo(vg, r.x + dLen, r.y - dLen)
            nvgLineTo(vg, r.x - dLen, r.y + dLen)
            nvgStroke(vg)
        end
    end
end

-- --- L11: Judgment Feedbacks (R3: size grading + MISS shake) ---
function DrawFeedbacks()
    -- R3: Size grading by judgment type
    local JUDGMENT_SIZE = {
        PERFECT = 34, GREAT = 28, GOOD = 24, MISS = 22,
    }

    for _, f in ipairs(feedbacks) do
        local t = f.time / f.maxTime
        local alpha = math.floor(255 * (1 - t * t))
        local baseSize = JUDGMENT_SIZE[f.text] or 26
        local sc = 1.0 + t * 0.15
        local col = f.color

        -- R3: MISS horizontal shake
        local shakeX = 0
        if f.text == "MISS" and t < 0.3 then
            shakeX = math.sin(t * 60) * 4 * (1 - t / 0.3)
        end

        local drawX = f.x + shakeX

        -- Text glow (behind)
        local glowA = math.floor(40 * (1 - t))
        nvgFontFaceId(vg, fontId)
        nvgTextAlign(vg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
        nvgFontSize(vg, (baseSize + 2) * sc)
        nvgFillColor(vg, nvgRGBA(col[1], col[2], col[3], glowA))
        nvgText(vg, drawX, f.y + 1, f.text, nil)

        -- Main text
        nvgFontSize(vg, baseSize * sc)
        nvgFillColor(vg, nvgRGBA(col[1], col[2], col[3], alpha))
        nvgText(vg, drawX, f.y, f.text, nil)
    end
end

-- --- L16: Equalizer (bottom, gradient-colored thin bars + R3 reflection) ---
function DrawEqualizer()
    local barW = 2
    local maxBarH = 22
    local gap = 3
    local totalW = EQ_COUNT * (barW + gap) - gap
    local startX = (logicalW - totalW) * 0.5
    local baseY = logicalH - 40

    for i = 1, EQ_COUNT do
        local h = eqBars[i].value * maxBarH
        if h < 1 then h = 1 end

        -- Center bars use cyan, edges use dimmer
        local centerDist = math.abs(i - (EQ_COUNT + 1) * 0.5) / (EQ_COUNT * 0.5)
        local ba = math.floor(130 * (1 - centerDist * 0.5))

        local x = startX + (i - 1) * (barW + gap)

        -- Bar with vertical gradient (bright top, dim bottom)
        nvgBeginPath(vg)
        nvgRect(vg, x, baseY - h, barW, h)
        nvgFillPaint(vg, nvgLinearGradient(vg, x, baseY - h, x, baseY,
            nvgRGBA(C.cyan[1], C.cyan[2], C.cyan[3], ba),
            nvgRGBA(C.cyan[1], C.cyan[2], C.cyan[3], math.floor(ba * 0.4))))
        nvgFill(vg)

        -- R3: Reflection (mirrored below baseline, fading quickly)
        local reflH = h * 0.45
        if reflH > 1 then
            nvgBeginPath(vg)
            nvgRect(vg, x, baseY + 1, barW, reflH)
            nvgFillPaint(vg, nvgLinearGradient(vg, x, baseY + 1, x, baseY + 1 + reflH,
                nvgRGBA(C.cyan[1], C.cyan[2], C.cyan[3], math.floor(ba * 0.18)),
                nvgRGBA(C.cyan[1], C.cyan[2], C.cyan[3], 0)))
            nvgFill(vg)
        end
    end
end

-- --- L17: Song Progress (bottom timeline, R4: rounded ends) ---
function DrawSongProgress()
    local barY = logicalH - 14
    local margin = logicalW * 0.12
    local barX = margin
    local barW = logicalW - margin * 2
    local barH = 2
    local barR = 1  -- corner radius

    -- Track (rounded)
    nvgBeginPath(vg)
    nvgRoundedRect(vg, barX, barY, barW, barH, barR)
    nvgFillColor(vg, nvgRGBA(255, 255, 255, 12))
    nvgFill(vg)

    -- Fill (rounded)
    local fillW = math.max(barH, barW * state.songProgress)
    nvgBeginPath(vg)
    nvgRoundedRect(vg, barX, barY, fillW, barH, barR)
    nvgFillColor(vg, nvgRGBA(255, 255, 255, 55))
    nvgFill(vg)

    -- Position dot (slightly larger)
    nvgBeginPath(vg)
    nvgCircle(vg, barX + fillW, barY + barH * 0.5, 3.5)
    nvgFillColor(vg, nvgRGBA(255, 255, 255, 160))
    nvgFill(vg)

    -- Time labels
    local elapsed = math.floor(state.songProgress * state.songDuration)

    nvgFontFaceId(vg, fontId)
    nvgFontSize(vg, 10)

    nvgTextAlign(vg, NVG_ALIGN_LEFT + NVG_ALIGN_TOP)
    nvgFillColor(vg, nvgRGBA(255, 255, 255, 40))
    nvgText(vg, barX, barY + 4, FormatTime(elapsed), nil)

    nvgTextAlign(vg, NVG_ALIGN_RIGHT + NVG_ALIGN_TOP)
    nvgText(vg, barX + barW, barY + 4, FormatTime(state.songDuration), nil)
end

-- --- L18: Corner Vignette ---
function DrawCornerVignette()
    local band = logicalW * 0.10
    local bandV = logicalH * 0.08
    local a = 25

    -- Left
    nvgBeginPath(vg)
    nvgRect(vg, 0, 0, band, logicalH)
    nvgFillPaint(vg, nvgLinearGradient(vg, 0, 0, band, 0,
        nvgRGBA(0, 0, 0, a), nvgRGBA(0, 0, 0, 0)))
    nvgFill(vg)

    -- Right
    nvgBeginPath(vg)
    nvgRect(vg, logicalW - band, 0, band, logicalH)
    nvgFillPaint(vg, nvgLinearGradient(vg, logicalW - band, 0, logicalW, 0,
        nvgRGBA(0, 0, 0, 0), nvgRGBA(0, 0, 0, a)))
    nvgFill(vg)

    -- Bottom
    nvgBeginPath(vg)
    nvgRect(vg, 0, logicalH - bandV, logicalW, bandV)
    nvgFillPaint(vg, nvgLinearGradient(vg, 0, logicalH - bandV, 0, logicalH,
        nvgRGBA(0, 0, 0, 0), nvgRGBA(0, 0, 0, a)))
    nvgFill(vg)
end

-- ============================================================================
-- Utilities
-- ============================================================================

function FormatNumber(n)
    local s = tostring(n)
    local result = ""
    local len = #s
    for i = 1, len do
        if i > 1 and (len - i + 1) % 3 == 0 then
            result = result .. ","
        end
        result = result .. s:sub(i, i)
    end
    return result
end

function FormatTime(seconds)
    local m = math.floor(seconds / 60)
    local s = math.floor(seconds % 60)
    return string.format("%d:%02d", m, s)
end
