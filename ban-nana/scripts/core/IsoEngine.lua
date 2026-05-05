-- core/IsoEngine.lua — 等距坐标系 + 瓦片渲染 + 精灵工具
local M = {}

-- ══ 瓦片常量 ══
M.TILE_W = 96
M.TILE_H = 48
M.HALF_W = 96 / 2
M.HALF_H = 48 / 2

-- ══ 地图尺寸（可由 Map 覆盖） ══
M.COLS = 10
M.ROWS = 8

-- ════════════════════════════════════════════
-- 坐标转换
-- ════════════════════════════════════════════

--- 网格坐标 → 屏幕坐标
---@param col number
---@param row number
---@return number sx, number sy
function M.GridToScreen(col, row)
    local c, r = col - 1, row - 1
    return (c - r) * M.HALF_W, (c + r) * M.HALF_H
end

--- 屏幕坐标 → 网格坐标
---@param sx number
---@param sy number
---@return number col, number row
function M.ScreenToGrid(sx, sy)
    return (sx / M.HALF_W + sy / M.HALF_H) / 2 + 1,
           (sy / M.HALF_H - sx / M.HALF_W) / 2 + 1
end

--- 深度排序键（col+row 之和越大，越靠前/越晚绘制）
---@param col number
---@param row number
---@return number
function M.DepthKey(col, row)
    return (col - 1) + (row - 1)
end

-- ════════════════════════════════════════════
-- 瓦片渲染
-- ════════════════════════════════════════════

--- 绘制等距菱形瓦片
---@param vg userdata
---@param sx number  屏幕中心 x
---@param sy number  屏幕中心 y
---@param tc table   {fill={r,g,b}, shade={r,g,b}, edge={r,g,b,a}}
function M.DrawIsoTile(vg, sx, sy, tc)
    nvgBeginPath(vg)
    nvgMoveTo(vg, sx, sy - M.HALF_H)
    nvgLineTo(vg, sx + M.HALF_W, sy)
    nvgLineTo(vg, sx, sy + M.HALF_H)
    nvgLineTo(vg, sx - M.HALF_W, sy)
    nvgClosePath(vg)

    local f, s = tc.fill, tc.shade
    local paint = nvgLinearGradient(vg,
        sx, sy - M.HALF_H, sx, sy + M.HALF_H,
        nvgRGBA(f[1], f[2], f[3], 255),
        nvgRGBA(s[1], s[2], s[3], 255))
    nvgFillPaint(vg, paint)
    nvgFill(vg)

    if tc.edge then
        nvgStrokeColor(vg, nvgRGBA(tc.edge[1], tc.edge[2], tc.edge[3], tc.edge[4] or 40))
        nvgStrokeWidth(vg, 0.5)
        nvgStroke(vg)
    end
end

-- ════════════════════════════════════════════
-- 精灵/阴影工具
-- ════════════════════════════════════════════

--- 绘制精灵图（居中锚点）
---@param vg userdata
---@param handle integer  nvgCreateImage 返回的句柄
---@param cx number       中心 x
---@param cy number       中心 y
---@param drawW number    显示宽
---@param drawH number    显示高
---@param alpha number?   透明度 0~1，默认 1.0
function M.DrawSprite(vg, handle, cx, cy, drawW, drawH, alpha)
    if not handle or handle <= 0 then return end
    alpha = alpha or 1.0
    local x = cx - drawW / 2
    local y = cy - drawH / 2
    local paint = nvgImagePattern(vg, x, y, drawW, drawH, 0, handle, alpha)
    nvgBeginPath(vg)
    nvgRect(vg, x, y, drawW, drawH)
    nvgFillPaint(vg, paint)
    nvgFill(vg)
end

--- 投地阴影（径向渐变椭圆）
---@param vg userdata
---@param cx number      中心 x
---@param groundY number 地面 y
---@param rx number      水平半径
---@param ry number      垂直半径
---@param alpha integer? 不透明度 0~255，默认 100
function M.DrawGroundShadow(vg, cx, groundY, rx, ry, alpha)
    alpha = alpha or 100
    local paint = nvgRadialGradient(vg,
        cx, groundY, rx * 0.3, rx,
        nvgRGBA(0, 0, 0, alpha),
        nvgRGBA(0, 0, 0, 0))
    nvgBeginPath(vg)
    nvgEllipse(vg, cx, groundY, rx, ry)
    nvgFillPaint(vg, paint)
    nvgFill(vg)
end

return M
