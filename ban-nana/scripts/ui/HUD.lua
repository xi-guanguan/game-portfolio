-- ui/HUD.lua — 顶部资源栏（金币 + 搬运数）
local GameTheme = require "core.GameTheme"

local M = {}

-- ════════════════════════════════════════════
-- 内部绘制工具
-- ════════════════════════════════════════════

--- 绿色钞票小图标
local function drawBillIcon(vg, cx, cy, r)
    nvgBeginPath(vg)
    nvgRoundedRect(vg, cx - r, cy - r * 0.65, r * 2, r * 1.3, 2)
    nvgFillColor(vg, nvgRGBA(100, 180, 60, 255))
    nvgFill(vg)
    nvgFontFace(vg, "sans")
    nvgFontSize(vg, r * 1.2)
    nvgTextAlign(vg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    nvgFillColor(vg, nvgRGBA(255, 255, 255, 200))
    nvgText(vg, cx, cy, "$")
end

--- 白色药丸容器（阴影 + 白底）
local function drawHUDPill(vg, x, y, w, h)
    local r = h / 2

    -- 极淡投影
    local shadowPaint = nvgBoxGradient(vg,
        x, y + 1, w, h, r,
        4,
        nvgRGBA(0, 0, 0, 20),
        nvgRGBA(0, 0, 0, 0))
    nvgBeginPath(vg)
    nvgRoundedRect(vg, x - 2, y - 1, w + 4, h + 4, r + 2)
    nvgFillPaint(vg, shadowPaint)
    nvgFill(vg)

    -- 纯白药丸
    nvgBeginPath(vg)
    nvgRoundedRect(vg, x, y, w, h, r)
    nvgFillColor(vg, nvgRGBA(255, 255, 255, 230))
    nvgFill(vg)
end

-- ════════════════════════════════════════════
-- 公开接口
-- ════════════════════════════════════════════

--- 绘制 HUD
---@param vg userdata
---@param logicalW number
---@param money number
---@param carrying number
function M.Draw(vg, logicalW, money, carrying)
    local tp = GameTheme.textPrimary

    -- ═══ 金币 HUD（右上角）═══
    local pillW = 136
    local pillH = 40
    local pillX = logicalW - pillW - GameTheme.SAFE_TOP
    local pillY = GameTheme.SAFE_TOP

    drawHUDPill(vg, pillX, pillY, pillW, pillH)

    local iconCX = pillX + pillH / 2 + 2
    local iconCY = pillY + pillH / 2
    drawBillIcon(vg, iconCX, iconCY, pillH * 0.35)

    nvgFontFace(vg, "impact")
    nvgFontSize(vg, 28)
    nvgTextAlign(vg, NVG_ALIGN_RIGHT + NVG_ALIGN_MIDDLE)
    nvgFillColor(vg, nvgRGBA(tp[1], tp[2], tp[3], 255))
    nvgText(vg, pillX + pillW - 14, iconCY, tostring(money))

    -- ═══ 搬运数 HUD（左上角）═══
    if carrying > 0 then
        local carryW = 100
        local carryH = 38
        local carryX = GameTheme.SAFE_TOP
        local carryY = GameTheme.SAFE_TOP

        drawHUDPill(vg, carryX, carryY, carryW, carryH)

        nvgFontFace(vg, "impact")
        nvgFontSize(vg, 22)
        nvgTextAlign(vg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
        nvgFillColor(vg, nvgRGBA(tp[1], tp[2], tp[3], 255))
        nvgText(vg, carryX + carryW / 2, carryY + carryH / 2,
            "🍌 x" .. carrying)
    end
end

return M
