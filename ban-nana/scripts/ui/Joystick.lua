-- ui/Joystick.lua — 虚拟摇杆（触摸 + 键盘兜底）
local M = {}

local BASE_RADIUS = 65
local KNOB_RADIUS = 28
local DEAD_ZONE   = 0.15

M.cx      = 0
M.cy      = 0
M.dx      = 0
M.dy      = 0
M.active  = false
M.touchID = -1

function M.Init(logicalW, logicalH)
    M.cx = BASE_RADIUS + 30
    M.cy = logicalH - BASE_RADIUS - 30
end

function M.OnTouchBegin(x, y, id)
    if M.active then return false end
    local dist = math.sqrt((x - M.cx)^2 + (y - M.cy)^2)
    if dist <= BASE_RADIUS * 1.5 then
        M.active  = true
        M.touchID = id
        M.UpdateKnob(x, y)
        return true
    end
    return false
end

function M.OnTouchMove(x, y, id)
    if not M.active or id ~= M.touchID then return false end
    M.UpdateKnob(x, y)
    return true
end

function M.OnTouchEnd(id)
    if not M.active or id ~= M.touchID then return false end
    M.active  = false
    M.touchID = -1
    M.dx = 0
    M.dy = 0
    return true
end

function M.UpdateKnob(x, y)
    local ox = x - M.cx
    local oy = y - M.cy
    local dist = math.sqrt(ox * ox + oy * oy)
    if dist < DEAD_ZONE * BASE_RADIUS then
        M.dx = 0
        M.dy = 0
    else
        local clamped = math.min(dist, BASE_RADIUS)
        M.dx = (ox / dist) * (clamped / BASE_RADIUS)
        M.dy = (oy / dist) * (clamped / BASE_RADIUS)
    end
end

function M.UpdateKeyboard(inp)
    if M.active then return end
    local kx, ky = 0, 0
    if inp:GetKeyDown(KEY_W) or inp:GetKeyDown(KEY_UP) then    ky = -1 end
    if inp:GetKeyDown(KEY_S) or inp:GetKeyDown(KEY_DOWN) then  ky =  1 end
    if inp:GetKeyDown(KEY_A) or inp:GetKeyDown(KEY_LEFT) then  kx = -1 end
    if inp:GetKeyDown(KEY_D) or inp:GetKeyDown(KEY_RIGHT) then kx =  1 end
    if kx ~= 0 or ky ~= 0 then
        local len = math.sqrt(kx * kx + ky * ky)
        M.dx = kx / len
        M.dy = ky / len
    else
        M.dx = 0
        M.dy = 0
    end
end

function M.Draw(vg)
    -- 底盘
    nvgBeginPath(vg)
    nvgCircle(vg, M.cx, M.cy, BASE_RADIUS)
    local basePaint = nvgRadialGradient(vg,
        M.cx, M.cy, BASE_RADIUS * 0.3, BASE_RADIUS,
        nvgRGBA(80, 80, 80, 60),
        nvgRGBA(60, 60, 60, 30))
    nvgFillPaint(vg, basePaint)
    nvgFill(vg)
    nvgStrokeColor(vg, nvgRGBA(255, 255, 255, 60))
    nvgStrokeWidth(vg, 2)
    nvgStroke(vg)

    -- 摇杆球
    local knobX = M.cx + M.dx * BASE_RADIUS
    local knobY = M.cy + M.dy * BASE_RADIUS
    nvgBeginPath(vg)
    nvgCircle(vg, knobX, knobY, KNOB_RADIUS)
    local knobPaint = nvgRadialGradient(vg,
        knobX - 4, knobY - 4, 2, KNOB_RADIUS,
        nvgRGBA(255, 255, 255, 200),
        nvgRGBA(200, 200, 200, 140))
    nvgFillPaint(vg, knobPaint)
    nvgFill(vg)
    nvgStrokeColor(vg, nvgRGBA(255, 255, 255, 100))
    nvgStrokeWidth(vg, 1.5)
    nvgStroke(vg)
end

function M.Resize(logicalW, logicalH)
    M.cx = BASE_RADIUS + 30
    M.cy = logicalH - BASE_RADIUS - 30
end

return M
