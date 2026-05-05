-- entities/Player.lua — 主角猴子：移动 + 渲染
local IsoEngine = require "core.IsoEngine"

local M = {}

-- ══ NanoVG + 图片引用（由 Init 注入） ══
local vg_  = nil
local IMG_ = nil

-- ══ 位置/状态 ══
M.col   = 5
M.row   = 4
M.speed = 3.0
M.facing = 1   -- 1=右  -1=左

-- ══ 搬运（由 CarrySystem 读写） ══
M.carrying = 0
M.maxCarry = 3
M.money    = 0

-- ══ 移动 ══
M.moving = false
M.velCol = 0
M.velRow = 0

-- ══ 动画 ══
local walkCycle   = 0
local WALK_SPEED  = math.pi * 5

-- ══ 精灵尺寸 ══
local MONKEY_W         = 64
local MONKEY_H         = 80
local CARRY_BANANA_SIZE = 22
local CARRY_STACK_GAP   = 16

-- ════════════════════════════════════════════
function M.Init(nvgCtx, imgTable)
    vg_        = nvgCtx
    IMG_       = imgTable
    M.col      = 5
    M.row      = 4
    M.carrying = 0
    M.money    = 0
    M.facing   = 1
    walkCycle  = 0
end

-- ════════════════════════════════════════════
-- 移动（由摇杆输入驱动）
-- ════════════════════════════════════════════
function M.UpdateMovement(dt, jx, jy)
    -- 屏幕方向 → 等距网格方向
    local dCol = (jx / IsoEngine.HALF_W + jy / IsoEngine.HALF_H) / 2
    local dRow = (jy / IsoEngine.HALF_H - jx / IsoEngine.HALF_W) / 2

    local len = math.sqrt(dCol * dCol + dRow * dRow)
    if len > 0.01 then
        dCol = dCol / len
        dRow = dRow / len
        M.moving = true
        M.velCol = dCol
        M.velRow = dRow
        walkCycle = walkCycle + dt * WALK_SPEED
        if jx > 0.1 then M.facing = 1
        elseif jx < -0.1 then M.facing = -1 end
    else
        M.moving = false
        M.velCol = 0
        M.velRow = 0
        walkCycle = walkCycle * 0.85
    end

    M.col = M.col + M.velCol * M.speed * dt
    M.row = M.row + M.velRow * M.speed * dt
    M.col = math.max(1, math.min(IsoEngine.COLS, M.col))
    M.row = math.max(1, math.min(IsoEngine.ROWS, M.row))
end

-- ════════════════════════════════════════════
-- 渲染
-- ════════════════════════════════════════════
function M.Draw(vg, camX, camY, cx, cy)
    local sx, sy = IsoEngine.GridToScreen(M.col, M.row)
    local vx = sx - camX + cx
    local vy = sy - camY + cy

    -- 弹跳动画
    local bodyBounce = 0
    if M.moving then
        bodyBounce = math.abs(math.sin(walkCycle * 2)) * 2
    end
    local by = vy - bodyBounce

    -- 1. 投地阴影
    IsoEngine.DrawGroundShadow(vg, vx, vy, 20, 7, 100)

    -- 2. 猴子精灵（水平翻转实现朝向）
    local handle = IMG_ and IMG_.monkey
    if handle and handle > 0 then
        nvgSave(vg)
        local spriteCX = vx
        local spriteCY = by - MONKEY_H / 2 + 4

        if M.facing < 0 then
            nvgTranslate(vg, spriteCX, spriteCY)
            nvgScale(vg, -1, 1)
            nvgTranslate(vg, -spriteCX, -spriteCY)
        end

        IsoEngine.DrawSprite(vg, handle, spriteCX, spriteCY, MONKEY_W, MONKEY_H)
        nvgRestore(vg)
    end

    -- 3. 搬运的香蕉（头顶堆叠）
    if M.carrying > 0 and IMG_ and IMG_.banana then
        local carryBounce = 0
        if M.moving then
            carryBounce = math.abs(math.sin(walkCycle * 2 - 0.3)) * 3
        end
        local stackBaseY = by - MONKEY_H - carryBounce

        for i = 1, M.carrying do
            local bx = vx + (i - 2) * 10
            local bby = stackBaseY - (i - 1) * CARRY_STACK_GAP
            IsoEngine.DrawSprite(vg, IMG_.banana, bx, bby, CARRY_BANANA_SIZE, CARRY_BANANA_SIZE)
        end
    end
end

function M.DepthKey()
    return IsoEngine.DepthKey(M.col, M.row)
end

return M
