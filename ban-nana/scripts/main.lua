-- main.lua — 搬nana 入口（模块化编排器）
require "LuaScripts/Utilities/Sample"

local GameTheme   = require "core.GameTheme"
local IsoEngine   = require "core.IsoEngine"
local Map         = require "world.Map"
local Camera      = require "world.Camera"
local Player      = require "entities.Player"
local CarrySystem = require "systems.CarrySystem"
local Economy     = require "systems.Economy"
local HUD         = require "ui.HUD"
local Joystick    = require "ui.Joystick"

-- ══ NanoVG ══
local vg = nil

-- ══ 图片资产句柄 ══
local IMG = {}

-- ══ 屏幕（Mode B：系统逻辑分辨率） ══
local physW, physH
local dpr
local logicalW, logicalH

-- ════════════════════════════════════════════════════
function Start()
    SampleStart()
    SampleInitMouseMode(MM_FREE)

    vg = nvgCreate(1)
    nvgCreateFont(vg, "sans",   "Fonts/MiSans-Regular.ttf")
    nvgCreateFont(vg, "impact", "Fonts/MiSans-Regular.ttf")

    physW    = graphics:GetWidth()
    physH    = graphics:GetHeight()
    dpr      = graphics:GetDPR()
    logicalW = physW / dpr
    logicalH = physH / dpr

    -- ── 加载图片精灵 ──
    IMG.cropSeedling = nvgCreateImage(vg, "image/banana_seedling_20260411084834.png", 0)
    IMG.cropGrowing  = nvgCreateImage(vg, "image/banana_growing_20260411084832.png", 0)
    IMG.cropMature   = nvgCreateImage(vg, "image/banana_mature_20260411084906.png", 0)
    IMG.shelf        = nvgCreateImage(vg, "image/shelf_20260411084836.png", 0)
    IMG.monkey       = nvgCreateImage(vg, "image/monkey_20260411084848.png", 0)
    IMG.banana       = nvgCreateImage(vg, "image/banana_item_20260411084844.png", 0)

    for k, handle in pairs(IMG) do
        if not handle or handle <= 0 then
            log:Write(LOG_WARNING, "[搬nana] Failed to load image: " .. k)
        else
            log:Write(LOG_INFO, "[搬nana] Loaded image: " .. k .. " handle=" .. handle)
        end
    end

    -- ── 初始化各模块 ──
    Map.Init(vg, IMG)
    Player.Init(vg, IMG)
    Joystick.Init(logicalW, logicalH)
    Camera.Init(Player.col, Player.row)

    -- ── 订阅事件 ──
    SubscribeToEvent("Update",       "HandleUpdate")
    SubscribeToEvent(vg, "NanoVGRender", "HandleNanoVGRender")
    SubscribeToEvent("TouchBegin",   "HandleTouchBegin")
    SubscribeToEvent("TouchMove",    "HandleTouchMove")
    SubscribeToEvent("TouchEnd",     "HandleTouchEnd")
    SubscribeToEvent("ScreenMode",   "HandleScreenMode")

    log:Write(LOG_INFO, "[搬nana] Started  " ..
              math.floor(logicalW) .. "x" .. math.floor(logicalH))
end

function Stop()
    if vg then
        for _, handle in pairs(IMG) do
            if handle and handle > 0 then
                nvgDeleteImage(vg, handle)
            end
        end
        IMG = {}
        nvgDelete(vg); vg = nil
    end
end

-- ════════════════════════════════════════════════════
-- Update
-- ════════════════════════════════════════════════════
function HandleUpdate(eventType, eventData)
    local dt = eventData["TimeStep"]:GetFloat()

    Joystick.UpdateKeyboard(input)
    Player.UpdateMovement(dt, Joystick.dx, Joystick.dy)
    CarrySystem.Update(dt, Player, Map)
    Player.money = Player.money + Economy.SellFromShelves(dt, Map.shelves)
    Map.Update(dt)
    Camera.Update(dt, Player.col, Player.row)
end

-- ════════════════════════════════════════════════════
-- Render
-- ════════════════════════════════════════════════════
function HandleNanoVGRender(eventType, eventData)
    nvgBeginFrame(vg, logicalW, logicalH, dpr)

    local cx = logicalW / 2
    local cy = logicalH / 2
    local camX, camY = Camera.x, Camera.y

    -- ── 天空渐变 ──
    local skyT = GameTheme.skyTop
    local skyB = GameTheme.skyBottom
    local skyPaint = nvgLinearGradient(vg, 0, 0, 0, logicalH,
        nvgRGBA(skyT[1], skyT[2], skyT[3], 255),
        nvgRGBA(skyB[1], skyB[2], skyB[3], 255))
    nvgBeginPath(vg)
    nvgRect(vg, 0, 0, logicalW, logicalH)
    nvgFillPaint(vg, skyPaint)
    nvgFill(vg)

    -- ── 地面 ──
    Map.DrawGround(vg, camX, camY, cx, cy)

    -- ── 实体深度排序 ──
    local entities = {}

    for _, crop in ipairs(Map.crops) do
        if crop.stage > 0 then
            entities[#entities + 1] = {
                kind  = "crop",
                data  = crop,
                depth = IsoEngine.DepthKey(crop.col, crop.row),
            }
        end
    end
    for _, shelf in ipairs(Map.shelves) do
        entities[#entities + 1] = {
            kind  = "shelf",
            data  = shelf,
            depth = IsoEngine.DepthKey(shelf.col, shelf.row),
        }
    end
    entities[#entities + 1] = {
        kind  = "player",
        depth = Player.DepthKey(),
    }

    table.sort(entities, function(a, b) return a.depth < b.depth end)

    for _, e in ipairs(entities) do
        if e.kind == "crop" then
            Map.DrawCrop(vg, e.data, camX, camY, cx, cy)
        elseif e.kind == "shelf" then
            Map.DrawShelf(vg, e.data, camX, camY, cx, cy)
        elseif e.kind == "player" then
            Player.Draw(vg, camX, camY, cx, cy)
        end
    end

    -- ── HUD + 摇杆 ──
    HUD.Draw(vg, logicalW, Player.money, Player.carrying)
    Joystick.Draw(vg)

    nvgEndFrame(vg)
end

-- ════════════════════════════════════════════════════
-- 输入事件
-- ════════════════════════════════════════════════════
function HandleTouchBegin(eventType, eventData)
    local x  = eventData["X"]:GetInt() / dpr
    local y  = eventData["Y"]:GetInt() / dpr
    local id = eventData["TouchID"]:GetInt()
    Joystick.OnTouchBegin(x, y, id)
end

function HandleTouchMove(eventType, eventData)
    local x  = eventData["X"]:GetInt() / dpr
    local y  = eventData["Y"]:GetInt() / dpr
    local id = eventData["TouchID"]:GetInt()
    Joystick.OnTouchMove(x, y, id)
end

function HandleTouchEnd(eventType, eventData)
    local id = eventData["TouchID"]:GetInt()
    Joystick.OnTouchEnd(id)
end

function HandleScreenMode(eventType, eventData)
    physW    = graphics:GetWidth()
    physH    = graphics:GetHeight()
    dpr      = graphics:GetDPR()
    logicalW = physW / dpr
    logicalH = physH / dpr
    Joystick.Resize(logicalW, logicalH)
end
