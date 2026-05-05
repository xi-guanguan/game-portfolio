-- ============================================================================
-- CommandPanel.lua — 底部指挥面板
-- P6.5 改版: 斜切边角面板 + 几何形按钮（GDD 7.2 立体主义风格）
-- ============================================================================

local UI  = require("urhox-libs/UI")
local RC  = require("rendering.RenderConfig")
local MA  = require("rendering.MechanismAdapter")
local CMR = require("rendering.CrossMapRenderer")
local SC  = require("rendering.SpriteCache")
local CFG = require("data.config")

local CP = {}

-- ============================================================================
-- P3-A: 职能图标符号 + 色彩
-- ============================================================================
local ROLE_ICONS = {
    assault = { icon = "A", color = { 255, 120, 60 } },   -- 突击：橙红
    tank    = { icon = "T", color = { 80, 120, 200 } },   -- 坦克：蓝
    ranged  = { icon = "R", color = { 100, 180, 255 } },  -- 射手：亮蓝
    healer  = { icon = "H", color = { 60, 200, 100 } },   -- 治疗：绿
    support = { icon = "S", color = { 180, 140, 255 } },  -- 辅助：紫
    special = { icon = "X", color = { 255, 200, 60 } },   -- 特殊：金
}

--- DEV-3: 职能中文名映射
local ROLE_NAMES = {
    assault = "突击",
    tank    = "坦克",
    ranged  = "射手",
    healer  = "治疗",
    support = "辅助",
    special = "特殊",
}

-- ============================================================================
-- 内部状态
-- ============================================================================
local L = RC.LAYOUT

--- 当前选中的兵种 MBTI 代码（nil = 未选中）
---@type string|nil
local selectedUnit_ = nil

-- P2-A: 升级高亮状态  key=mbtiCode, value={ timer=number, duration=number, color={r,g,b} }
local highlightState_ = {}

-- ============================================================================
-- 几何形状绘制工具（GDD 7.2 立体主义风格）
-- ============================================================================

--- 斜切矩形路径（左上+右下切角）
---@param nvg NVGContextWrapper
---@param x number
---@param y number
---@param w number
---@param h number
---@param cut number 切角大小
local function chamferedRect(nvg, x, y, w, h, cut)
    nvgBeginPath(nvg)
    nvgMoveTo(nvg, x + cut, y)           -- 左上切角起点
    nvgLineTo(nvg, x + w, y)             -- 顶边→右上
    nvgLineTo(nvg, x + w, y + h - cut)   -- 右边→右下切角
    nvgLineTo(nvg, x + w - cut, y + h)   -- 右下切角
    nvgLineTo(nvg, x, y + h)             -- 底边→左下
    nvgLineTo(nvg, x, y + cut)           -- 左边→左上切角
    nvgClosePath(nvg)
end

--- 菱形路径（选兵头像用）
---@param nvg NVGContextWrapper
---@param cx number 中心X
---@param cy number 中心Y
---@param r number 半径（菱形对角线/2）
local function diamondPath(nvg, cx, cy, r)
    nvgBeginPath(nvg)
    nvgMoveTo(nvg, cx, cy - r)   -- 上
    nvgLineTo(nvg, cx + r, cy)   -- 右
    nvgLineTo(nvg, cx, cy + r)   -- 下
    nvgLineTo(nvg, cx - r, cy)   -- 左
    nvgClosePath(nvg)
end

--- 六边形路径（功能按钮用）
---@param nvg NVGContextWrapper
---@param cx number 中心X
---@param cy number 中心Y
---@param r number 半径
local function hexagonPath(nvg, cx, cy, r)
    nvgBeginPath(nvg)
    for i = 0, 5 do
        local angle = math.rad(60 * i - 90)  -- 从顶部开始
        local px = cx + r * math.cos(angle)
        local py = cy + r * math.sin(angle)
        if i == 0 then
            nvgMoveTo(nvg, px, py)
        else
            nvgLineTo(nvg, px, py)
        end
    end
    nvgClosePath(nvg)
end

-- ============================================================================
-- 布局计算
-- ============================================================================

--- 获取面板绝对区域
---@param screenW number 逻辑屏幕宽度
---@param screenH number 逻辑屏幕高度
---@return table {x, y, w, h}
function CP.getPanelRect(screenW, screenH)
    return {
        x = 0,
        y = screenH - L.PANEL_H,
        w = screenW,
        h = L.PANEL_H,
    }
end

--- 获取选兵栏区域（面板上半部分，满宽 2×8 网格）
---@param pr table 面板区域
---@return table {x, y, w, h}
local function getQuickbarRect(pr)
    local rowH = L.QUICKBAR_ROW_H
    local totalH = rowH * 2 + L.CELL_GAP  -- 两行头像 + 行间距
    return {
        x = pr.x + L.PADDING,
        y = pr.y + L.PADDING,
        w = pr.w - L.PADDING * 2,
        h = totalH,
    }
end

--- 获取下层区域 Y 起点（选兵栏底部 + 分隔间距）
---@param pr table 面板区域
---@return number bottomRowY
local function getBottomRowY(pr)
    local qr = getQuickbarRect(pr)
    return qr.y + qr.h + L.QUICKBAR_SEP
end

--- 获取小地图区域（下层左侧，含底部安全区）
---@param pr table 面板区域
---@return table {x, y, w, h}
local function getMinimapRect(pr)
    local by = getBottomRowY(pr)
    local safeB = L.SAFE_BOTTOM or 0
    local bottomH = pr.y + pr.h - by - L.PADDING - safeB
    local mapSize = math.min(L.MINIMAP_W, L.MINIMAP_H, bottomH)
    return {
        x = pr.x + L.PADDING,
        y = by + (bottomH - mapSize) / 2,
        w = mapSize,
        h = mapSize,
    }
end

--- 获取详情面板区域（下层中部，小地图与功能按钮之间）
---@param pr table 面板区域
---@return table {x, y, w, h}
local function getDetailRect(pr)
    local by = getBottomRowY(pr)
    local safeB = L.SAFE_BOTTOM or 0
    local bottomH = pr.y + pr.h - by - L.PADDING - safeB
    local leftEnd = pr.x + L.PADDING + math.min(L.MINIMAP_W, L.MINIMAP_H, bottomH) + L.PADDING
    local rightStart = pr.x + pr.w - L.FUNC_BTN_W
    return {
        x = leftEnd,
        y = by,
        w = math.max(0, rightStart - leftEnd - L.PADDING),
        h = bottomH,
    }
end

--- 获取功能按钮区域（下层右侧，含底部安全区）
---@param pr table 面板区域
---@return table {x, y, w, h}
local function getFuncBtnRect(pr)
    local by = getBottomRowY(pr)
    local safeB = L.SAFE_BOTTOM or 0
    local bottomH = pr.y + pr.h - by - L.PADDING - safeB
    return {
        x = pr.x + pr.w - L.FUNC_BTN_W,
        y = by,
        w = L.FUNC_BTN_W,
        h = bottomH,
    }
end

-- ============================================================================
-- 绘制：小地图 (A)
-- ============================================================================

---@param nvg NVGContextWrapper
---@param mr table 小地图区域 {x,y,w,h}
---@param canvasW number 主画布宽度
---@param canvasH number 主画布高度
local function drawMinimap(nvg, mr, canvasW, canvasH)
    -- 背景（斜切边角）
    local C = RC.COLORS
    chamferedRect(nvg, mr.x, mr.y, mr.w, mr.h, 8)
    nvgFillColor(nvg, nvgRGBA(C.PANEL_BG[1], C.PANEL_BG[2], C.PANEL_BG[3], 230))
    nvgFill(nvg)
    chamferedRect(nvg, mr.x, mr.y, mr.w, mr.h, 8)
    nvgStrokeColor(nvg, nvgRGBA(C.PANEL_BORDER[1], C.PANEL_BORDER[2], C.PANEL_BORDER[3], C.PANEL_BORDER[4]))
    nvgStrokeWidth(nvg, 1.0)
    nvgStroke(nvg)

    -- 地图总尺寸 → 小地图缩放比
    local totalW = RC.MAP.TOTAL_W
    local totalH = RC.MAP.TOTAL_H
    local scaleX = (mr.w - 4) / totalW
    local scaleY = (mr.h - 4) / totalH
    local s = math.min(scaleX, scaleY)
    local offsetX = mr.x + 2 + ((mr.w - 4) - totalW * s) / 2
    local offsetY = mr.y + 2 + ((mr.h - 4) - totalH * s) / 2

    -- 十字形轮廓
    local crossMap = MA.getCrossMap()
    nvgSave(nvg)
    nvgIntersectScissor(nvg, mr.x, mr.y, mr.w, mr.h)

    -- 中央区域
    local c = crossMap.center
    nvgBeginPath(nvg)
    nvgRect(nvg,
        offsetX + c.x * s, offsetY + c.y * s,
        c.w * s, c.h * s)
    nvgFillColor(nvg, nvgRGBA(C.TILE_CENTER[1], C.TILE_CENTER[2], C.TILE_CENTER[3], 200))
    nvgFill(nvg)

    -- 四条臂
    local dirs = MA.getActiveDirections()
    for dir, arm in pairs(crossMap.arms) do
        local active = dirs[dir]
        local gc = RC.COLOR_GROUPS[RC.DIR_TO_GROUP[dir]]
        nvgBeginPath(nvg)
        nvgRect(nvg,
            offsetX + arm.x * s, offsetY + arm.y * s,
            arm.w * s, arm.h * s)
        if active and gc then
            nvgFillColor(nvg, nvgRGBA(gc.color[1], gc.color[2], gc.color[3], 80))
        else
            nvgFillColor(nvg, nvgRGBA(C.TILE_LOCKED[1], C.TILE_LOCKED[2], C.TILE_LOCKED[3], 150))
        end
        nvgFill(nvg)
    end

    -- 单位点：我方（四色）
    local playerUnits = MA.getPlayerUnits()
    for _, u in ipairs(playerUnits) do
        local group = RC.MBTI_TO_GROUP[u.type]
        local gc = group and RC.COLOR_GROUPS[group]
        local clr = gc and gc.color or { 200, 200, 200 }
        nvgBeginPath(nvg)
        nvgCircle(nvg, offsetX + u.x * s, offsetY + u.y * s, 2)
        nvgFillColor(nvg, nvgRGBA(clr[1], clr[2], clr[3], 220))
        nvgFill(nvg)
    end

    -- 单位点：敌方（红色）
    local enemyUnits = MA.getEnemyUnits()
    for _, u in ipairs(enemyUnits) do
        nvgBeginPath(nvg)
        nvgCircle(nvg, offsetX + u.x * s, offsetY + u.y * s, 1.5)
        nvgFillColor(nvg, nvgRGBA(220, 60, 60, 200))
        nvgFill(nvg)
    end

    -- 水晶：中央亮点
    local crystal = MA.getCrystal()
    nvgBeginPath(nvg)
    nvgCircle(nvg, offsetX + crystal.x * s, offsetY + crystal.y * s, 3)
    nvgFillColor(nvg, nvgRGBA(100, 200, 255, 255))
    nvgFill(nvg)

    -- 当前视口框
    local vpOx, vpOy = CMR.getViewportOffset()
    local vx = offsetX + vpOx * s
    local vy = offsetY + vpOy * s
    local vw = canvasW * s
    local vh = canvasH * s
    nvgBeginPath(nvg)
    nvgRect(nvg, vx, vy, vw, vh)
    nvgStrokeColor(nvg, nvgRGBA(255, 255, 255, 180))
    nvgStrokeWidth(nvg, 1.0)
    nvgStroke(nvg)

    nvgRestore(nvg)
end

-- ============================================================================
-- 绘制：快速选兵栏 (B) — 2×8 网格
-- ============================================================================

--- 按色组排列的 MBTI 类型顺序（2行×8列）
--- 第一行: 分析家4 + 外交家4
--- 第二行: 守护者4 + 探险家4
local QUICKBAR_ORDER = {
    -- 行 1
    { "INTJ", "INTP", "ENTJ", "ENTP", "INFJ", "INFP", "ENFJ", "ENFP" },
    -- 行 2
    { "ISTJ", "ISFJ", "ESTJ", "ESFJ", "ISTP", "ISFP", "ESTP", "ESFP" },
}

--- P3-A: 汇总每种 MBTI 类型的单位统计数据
---@param units table[] MA.getPlayerUnits() 返回的单位列表
---@return table<string, {total:number, alive:number, minHpRatio:number, level:number, role:string}>
local function aggregateUnitStats(units)
    local stats = {}
    for _, u in ipairs(units) do
        local t = u.type
        if not stats[t] then
            stats[t] = { total = 0, alive = 0, minHpRatio = 1.0, level = u.level or 0, role = u.role or "assault" }
        end
        local s = stats[t]
        s.total = s.total + 1
        if u.alive then
            s.alive = s.alive + 1
            local ratio = (u.maxHp and u.maxHp > 0) and (u.hp / u.maxHp) or 1.0
            if ratio < s.minHpRatio then s.minHpRatio = ratio end
        end
        if (u.level or 0) > s.level then s.level = u.level end
    end
    -- 对于无存活单位的类型，HP比例归零
    for _, s in pairs(stats) do
        if s.alive == 0 then s.minHpRatio = 0 end
    end
    return stats
end

---@param nvg NVGContextWrapper
---@param qr table 选兵栏区域 {x,y,w,h}
local function drawQuickbar(nvg, qr)
    local C = RC.COLORS
    -- 背景（斜切边角面板）
    chamferedRect(nvg, qr.x, qr.y, qr.w, qr.h, 10)
    nvgFillColor(nvg, nvgRGBA(C.PANEL_BG[1], C.PANEL_BG[2], C.PANEL_BG[3], 180))
    nvgFill(nvg)
    chamferedRect(nvg, qr.x, qr.y, qr.w, qr.h, 10)
    nvgStrokeColor(nvg, nvgRGBA(C.PANEL_BORDER[1], C.PANEL_BORDER[2], C.PANEL_BORDER[3], 80))
    nvgStrokeWidth(nvg, 1.0)
    nvgStroke(nvg)

    nvgSave(nvg)
    nvgIntersectScissor(nvg, qr.x, qr.y, qr.w, qr.h)

    local avatarSize = L.AVATAR_SIZE
    local cellGap = L.CELL_GAP
    local rowH = L.QUICKBAR_ROW_H
    local cols = 8

    -- 计算水平居中偏移
    local cellW = avatarSize + cellGap
    local totalRowW = cols * cellW - cellGap
    local startX = qr.x + (qr.w - totalRowW) / 2

    -- P3-A: 汇总单位统计
    local units = MA.getPlayerUnits()
    local typeStats = aggregateUnitStats(units)

    for row = 1, 2 do
        local rowTypes = QUICKBAR_ORDER[row]
        local rowY = qr.y + (row - 1) * (rowH + cellGap)
        local centerY = rowY + rowH / 2

        local prevGroup = nil
        for col = 1, cols do
            local mbti = rowTypes[col]
            if not mbti then break end

            local group = RC.MBTI_TO_GROUP[mbti]
            local gc = RC.COLOR_GROUPS[group]
            local cx = startX + (col - 1) * cellW + avatarSize / 2
            local cy = centerY

            -- 色组分隔线（每4个一组之间）
            if col == 5 and prevGroup and prevGroup ~= group then
                local sepX = cx - avatarSize / 2 - cellGap / 2
                nvgBeginPath(nvg)
                nvgMoveTo(nvg, sepX, rowY + 6)
                nvgLineTo(nvg, sepX, rowY + rowH - 6)
                nvgStrokeColor(nvg, nvgRGBA(C.PANEL_ACCENT[1], C.PANEL_ACCENT[2], C.PANEL_ACCENT[3], 80))
                nvgStrokeWidth(nvg, 1.0)
                nvgStroke(nvg)
            end
            prevGroup = group

            local stat = typeStats[mbti]
            local hasAlive = stat and stat.alive > 0
            local alpha = hasAlive and 255 or 80
            local isSelected = (selectedUnit_ == mbti)
            local diaR = avatarSize / 2

            -- ── 菱形底色 ──
            diamondPath(nvg, cx, cy, diaR)
            if isSelected then
                nvgFillColor(nvg, nvgRGBA(gc.color[1], gc.color[2], gc.color[3], 120))
            else
                nvgFillColor(nvg, nvgRGBA(C.PANEL_BG[1], C.PANEL_BG[2], C.PANEL_BG[3], alpha))
            end
            nvgFill(nvg)

            -- ── P3-A: 角色小头像（菱形填充图案） ──
            local imgHandle = SC.getSprite(mbti, false)
            if imgHandle and imgHandle > 0 then
                local iw, ih = SC.getSpriteSize(mbti, false)
                if iw > 0 and ih > 0 then
                    local drawSize = avatarSize * 1.1
                    local aspect = iw / ih
                    local dw, dh
                    if aspect >= 1 then
                        dh = drawSize
                        dw = dh * aspect
                    else
                        dw = drawSize
                        dh = dw / aspect
                    end
                    -- 用菱形路径 + imagePattern 填充实现裁切效果
                    local paint = nvgImagePattern(nvg, cx - dw / 2, cy - dh * 0.35, dw, dh, 0, imgHandle, hasAlive and 200 or 60)
                    diamondPath(nvg, cx, cy, diaR - 1)
                    nvgFillPaint(nvg, paint)
                    nvgFill(nvg)
                end
            end

            -- ── 菱形边框 ──
            diamondPath(nvg, cx, cy, diaR)
            if isSelected then
                nvgStrokeColor(nvg, nvgRGBA(255, 255, 255, 255))
                nvgStrokeWidth(nvg, 2.0)
            else
                nvgStrokeColor(nvg, nvgRGBA(gc.color[1], gc.color[2], gc.color[3], alpha))
                nvgStrokeWidth(nvg, 1.5)
            end
            nvgStroke(nvg)

            -- ── P2-A: 升级高亮脉冲 ──
            local hl = highlightState_[mbti]
            if hl then
                local ht = 1.0 - (hl.timer / hl.duration)
                local hc = hl.color
                local pulse = math.abs(math.sin(ht * math.pi * 4))
                local hAlpha = math.floor(180 * pulse * (1.0 - ht))
                if hAlpha > 5 then
                    diamondPath(nvg, cx, cy, diaR)
                    nvgFillColor(nvg, nvgRGBA(hc[1], hc[2], hc[3], math.floor(hAlpha * 0.4)))
                    nvgFill(nvg)
                    diamondPath(nvg, cx, cy, diaR + 2)
                    nvgStrokeColor(nvg, nvgRGBA(hc[1], hc[2], hc[3], hAlpha))
                    nvgStrokeWidth(nvg, 2.0)
                    nvgStroke(nvg)
                end
            end

            -- ── P3-A: 职能图标（菱形左上角小标） ──
            local troopDef = CFG.TROOP_TYPES[mbti]
            local role = troopDef and troopDef.role or (stat and stat.role or "assault")
            local ri = ROLE_ICONS[role]
            if ri then
                local iconX = cx - diaR + 3
                local iconY = cy - diaR / 2 + 1
                nvgFontFace(nvg, UI.Theme.FontFace("sans", "normal"))
                nvgFontSize(nvg, UI.Theme.FontSize(6))
                nvgTextAlign(nvg, NVG_ALIGN_LEFT + NVG_ALIGN_TOP)
                nvgFillColor(nvg, nvgRGBA(ri.color[1], ri.color[2], ri.color[3], alpha))
                nvgText(nvg, iconX, iconY, ri.icon)
            end

            -- ── DEV-1: 等级徽章（菱形右上角小圆） ──
            if stat then
                local lvl = stat.level or 0
                if lvl > 0 then
                    local badgeR = 5
                    local badgeX = cx + diaR - 2
                    local badgeY = cy - diaR + 2
                    -- 徽章背景圆
                    nvgBeginPath(nvg)
                    nvgCircle(nvg, badgeX, badgeY, badgeR)
                    nvgFillColor(nvg, nvgRGBA(gc.color[1], gc.color[2], gc.color[3], 220))
                    nvgFill(nvg)
                    -- 等级数字
                    nvgFontFace(nvg, UI.Theme.FontFace("sans", "normal"))
                    nvgFontSize(nvg, UI.Theme.FontSize(6))
                    nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
                    nvgFillColor(nvg, nvgRGBA(255, 255, 255, 255))
                    nvgText(nvg, badgeX, badgeY, tostring(lvl))
                end
            end

            -- ── DEV-1: 存活数量（菱形左下角小数字） ──
            if stat and stat.alive > 0 then
                nvgFontFace(nvg, UI.Theme.FontFace("sans", "normal"))
                nvgFontSize(nvg, UI.Theme.FontSize(5.5))
                nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
                nvgFillColor(nvg, nvgRGBA(220, 210, 180, hasAlive and 200 or 80))
                nvgText(nvg, cx - diaR + 4, cy + diaR - 3, tostring(stat.alive))
            end

            -- ── P3-A: HP 条（菱形底部下方） ──
            if stat and stat.total > 0 then
                local hpBarW = avatarSize * 0.8
                local hpBarH = 2
                local hpBarX = cx - hpBarW / 2
                local hpBarY = cy + diaR + 1
                local hpRatio = stat.minHpRatio
                -- 背景
                nvgBeginPath(nvg)
                nvgRect(nvg, hpBarX, hpBarY, hpBarW, hpBarH)
                nvgFillColor(nvg, nvgRGBA(40, 40, 40, hasAlive and 180 or 60))
                nvgFill(nvg)
                -- 填充
                if hpRatio > 0 then
                    local fillW = hpBarW * hpRatio
                    local r, g, b
                    if hpRatio > 0.5 then
                        r, g, b = 60, 200, 80     -- 绿
                    elseif hpRatio > 0.25 then
                        r, g, b = 240, 180, 40    -- 黄
                    else
                        r, g, b = 220, 60, 60     -- 红
                    end
                    nvgBeginPath(nvg)
                    nvgRect(nvg, hpBarX, hpBarY, fillW, hpBarH)
                    nvgFillColor(nvg, nvgRGBA(r, g, b, alpha))
                    nvgFill(nvg)
                end
            end

            -- ── DEV-1: MBTI 代码标签（HP条下方） ──
            local labelY = cy + diaR + 5
            nvgFontFace(nvg, UI.Theme.FontFace("sans", "normal"))
            nvgFontSize(nvg, UI.Theme.FontSize(5))
            nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_TOP)
            nvgFillColor(nvg, nvgRGBA(gc.color[1], gc.color[2], gc.color[3], hasAlive and 180 or 60))
            nvgText(nvg, cx, labelY, mbti)
        end
    end

    nvgRestore(nvg)
end

-- ============================================================================
-- 绘制：功能按钮 (C)
-- ============================================================================

---@param nvg NVGContextWrapper
---@param fr table 功能按钮区域 {x,y,w,h}
local function drawFuncButtons(nvg, fr)
    local C = RC.COLORS
    local btnSize = L.BTN_SIZE
    local gap = L.BTN_GAP
    local cx = fr.x + fr.w / 2
    local totalH = btnSize * 3 + gap * 2
    local startY = fr.y + (fr.h - totalH) / 2

    local buttons = {
        { label = "天赋", icon = "T", y = startY, color = { 180, 160, 120 } },
        { label = "人格", icon = "P", y = startY + btnSize + gap, color = { 160, 175, 140 } },
        { label = "成就", icon = "M", y = startY + (btnSize + gap) * 2, color = { 200, 175, 60 } },
    }

    for _, btn in ipairs(buttons) do
        local bcy = btn.y + btnSize / 2
        -- 六边形按钮（几何立体主义）
        hexagonPath(nvg, cx, bcy, btnSize / 2)
        nvgFillColor(nvg, nvgRGBA(C.PANEL_BG[1], C.PANEL_BG[2], C.PANEL_BG[3], 230))
        nvgFill(nvg)
        hexagonPath(nvg, cx, bcy, btnSize / 2)
        nvgStrokeColor(nvg, nvgRGBA(btn.color[1], btn.color[2], btn.color[3], 180))
        nvgStrokeWidth(nvg, 1.5)
        nvgStroke(nvg)

        -- 图标文字
        nvgFontFace(nvg, UI.Theme.FontFace("sans", "normal"))
        nvgFontSize(nvg, UI.Theme.FontSize(13))
        nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
        nvgFillColor(nvg, nvgRGBA(btn.color[1], btn.color[2], btn.color[3], 255))
        nvgText(nvg, cx, bcy, btn.icon)

        -- 标签（六边形下方）
        nvgFontSize(nvg, UI.Theme.FontSize(7))
        nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_TOP)
        nvgFillColor(nvg, nvgRGBA(btn.color[1], btn.color[2], btn.color[3], 160))
        nvgText(nvg, cx, btn.y + btnSize + 2, btn.label)
    end
end

-- ============================================================================
-- 绘制：详情面板 (D) — DEV-3：左立绘 + 右数值
-- ============================================================================

--- 绘制人格详情面板
---@param nvg NVGContextWrapper
---@param dr table 详情区域 {x,y,w,h}
local function drawDetailPanel(nvg, dr)
    if dr.w < 20 or dr.h < 20 then return end
    local C = RC.COLORS

    -- 斜切背景
    chamferedRect(nvg, dr.x, dr.y, dr.w, dr.h, 6)
    nvgFillColor(nvg, nvgRGBA(C.PANEL_BG[1], C.PANEL_BG[2], C.PANEL_BG[3], 200))
    nvgFill(nvg)
    chamferedRect(nvg, dr.x, dr.y, dr.w, dr.h, 6)
    nvgStrokeColor(nvg, nvgRGBA(C.PANEL_BORDER[1], C.PANEL_BORDER[2], C.PANEL_BORDER[3], 100))
    nvgStrokeWidth(nvg, 1.0)
    nvgStroke(nvg)

    local mbti = selectedUnit_
    if not mbti then
        -- 未选中时显示提示文字
        nvgFontFace(nvg, UI.Theme.FontFace("sans", "normal"))
        nvgFontSize(nvg, UI.Theme.FontSize(7))
        nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
        nvgFillColor(nvg, nvgRGBA(C.TEXT_DIM[1], C.TEXT_DIM[2], C.TEXT_DIM[3], 120))
        nvgText(nvg, dr.x + dr.w / 2, dr.y + dr.h / 2, "点击兵种查看详情")
        return
    end

    local troopDef = CFG.TROOP_TYPES[mbti]
    if not troopDef then return end

    local group = RC.MBTI_TO_GROUP[mbti]
    local gc = RC.COLOR_GROUPS[group]
    local clr = gc and gc.color or { 200, 200, 200 }

    -- 左侧立绘区 (约40%宽度)
    local portraitW = math.floor(dr.h * 0.7)  -- 保持竖向比例
    if portraitW > dr.w * 0.45 then portraitW = math.floor(dr.w * 0.45) end
    local portraitH = dr.h - 4
    local portraitX = dr.x + 2
    local portraitY = dr.y + 2

    nvgSave(nvg)
    nvgIntersectScissor(nvg, portraitX, portraitY, portraitW, portraitH)
    local imgHandle = SC.getSprite(mbti, false)
    if imgHandle and imgHandle > 0 then
        local iw, ih = SC.getSpriteSize(mbti, false)
        if iw > 0 and ih > 0 then
            local aspect = iw / ih
            local dw, dh
            if aspect >= portraitW / portraitH then
                dh = portraitH
                dw = dh * aspect
            else
                dw = portraitW
                dh = dw / aspect
            end
            local paint = nvgImagePattern(nvg,
                portraitX + (portraitW - dw) / 2,
                portraitY + (portraitH - dh) * 0.2,
                dw, dh, 0, imgHandle, 220)
            nvgBeginPath(nvg)
            nvgRect(nvg, portraitX, portraitY, portraitW, portraitH)
            nvgFillPaint(nvg, paint)
            nvgFill(nvg)
        end
    end
    nvgRestore(nvg)

    -- 右侧数值区
    local infoX = portraitX + portraitW + 4
    local infoW = dr.x + dr.w - infoX - 3
    if infoW < 10 then return end

    local Pers = MA.Personality
    local lvl = Pers and Pers.getLevel(mbti) or 0
    local dpsMult = Pers and Pers.getDPSMult(mbti) or 1.0
    local hpMult = Pers and Pers.getHPMult(mbti) or 1.0
    local role = troopDef.role or "assault"
    local roleName = ROLE_NAMES[role] or role
    local ri = ROLE_ICONS[role]
    local roleClr = ri and ri.color or { 200, 200, 200 }

    local lineH = math.max(9, math.floor(dr.h / 7.5))
    local curY = dr.y + 3

    -- 行1: 名称 + MBTI代码
    nvgFontFace(nvg, UI.Theme.FontFace("sans", "normal"))
    nvgFontSize(nvg, UI.Theme.FontSize(8))
    nvgTextAlign(nvg, NVG_ALIGN_LEFT + NVG_ALIGN_TOP)
    nvgFillColor(nvg, nvgRGBA(clr[1], clr[2], clr[3], 255))
    nvgText(nvg, infoX, curY, troopDef.name)
    -- MBTI代码靠右
    nvgFontSize(nvg, UI.Theme.FontSize(6.5))
    nvgTextAlign(nvg, NVG_ALIGN_RIGHT + NVG_ALIGN_TOP)
    nvgFillColor(nvg, nvgRGBA(C.TEXT_DIM[1], C.TEXT_DIM[2], C.TEXT_DIM[3], 180))
    nvgText(nvg, infoX + infoW, curY + 1, mbti)
    curY = curY + lineH

    -- 行2: 定位 + 等级
    nvgFontSize(nvg, UI.Theme.FontSize(6.5))
    nvgTextAlign(nvg, NVG_ALIGN_LEFT + NVG_ALIGN_TOP)
    nvgFillColor(nvg, nvgRGBA(roleClr[1], roleClr[2], roleClr[3], 220))
    nvgText(nvg, infoX, curY, roleName)
    nvgFillColor(nvg, nvgRGBA(C.TEXT_GOLD[1], C.TEXT_GOLD[2], C.TEXT_GOLD[3], 220))
    nvgText(nvg, infoX + 28, curY, string.format("Lv.%d", lvl))
    curY = curY + lineH

    -- 分隔线
    nvgBeginPath(nvg)
    nvgMoveTo(nvg, infoX, curY)
    nvgLineTo(nvg, infoX + infoW, curY)
    nvgStrokeColor(nvg, nvgRGBA(C.PANEL_BORDER[1], C.PANEL_BORDER[2], C.PANEL_BORDER[3], 60))
    nvgStrokeWidth(nvg, 0.5)
    nvgStroke(nvg)
    curY = curY + 2

    -- 行3: DPS
    local baseDPS = troopDef.baseDPS or 0
    local effDPS = math.floor(baseDPS * dpsMult + 0.5)
    nvgFontSize(nvg, UI.Theme.FontSize(6))
    nvgTextAlign(nvg, NVG_ALIGN_LEFT + NVG_ALIGN_TOP)
    nvgFillColor(nvg, nvgRGBA(C.TEXT_DIM[1], C.TEXT_DIM[2], C.TEXT_DIM[3], 180))
    nvgText(nvg, infoX, curY, "DPS")
    nvgTextAlign(nvg, NVG_ALIGN_RIGHT + NVG_ALIGN_TOP)
    if dpsMult > 1.0 then
        nvgFillColor(nvg, nvgRGBA(C.TEXT_GOLD[1], C.TEXT_GOLD[2], C.TEXT_GOLD[3], 240))
        nvgText(nvg, infoX + infoW, curY, string.format("%d(+%d)", effDPS, effDPS - baseDPS))
    else
        nvgFillColor(nvg, nvgRGBA(C.TEXT_WHITE[1], C.TEXT_WHITE[2], C.TEXT_WHITE[3], 200))
        nvgText(nvg, infoX + infoW, curY, tostring(effDPS))
    end
    curY = curY + lineH

    -- 行4: HP
    local baseHP = troopDef.baseHP or 0
    local effHP = math.floor(baseHP * hpMult + 0.5)
    nvgFontSize(nvg, UI.Theme.FontSize(6))
    nvgTextAlign(nvg, NVG_ALIGN_LEFT + NVG_ALIGN_TOP)
    nvgFillColor(nvg, nvgRGBA(C.TEXT_DIM[1], C.TEXT_DIM[2], C.TEXT_DIM[3], 180))
    nvgText(nvg, infoX, curY, "HP")
    nvgTextAlign(nvg, NVG_ALIGN_RIGHT + NVG_ALIGN_TOP)
    if hpMult > 1.0 then
        nvgFillColor(nvg, nvgRGBA(80, 220, 80, 240))
        nvgText(nvg, infoX + infoW, curY, string.format("%d(+%d)", effHP, effHP - baseHP))
    else
        nvgFillColor(nvg, nvgRGBA(C.TEXT_WHITE[1], C.TEXT_WHITE[2], C.TEXT_WHITE[3], 200))
        nvgText(nvg, infoX + infoW, curY, tostring(effHP))
    end
    curY = curY + lineH

    -- 行5: 速度
    nvgTextAlign(nvg, NVG_ALIGN_LEFT + NVG_ALIGN_TOP)
    nvgFillColor(nvg, nvgRGBA(C.TEXT_DIM[1], C.TEXT_DIM[2], C.TEXT_DIM[3], 180))
    nvgText(nvg, infoX, curY, "SPD")
    nvgTextAlign(nvg, NVG_ALIGN_RIGHT + NVG_ALIGN_TOP)
    nvgFillColor(nvg, nvgRGBA(C.TEXT_WHITE[1], C.TEXT_WHITE[2], C.TEXT_WHITE[3], 200))
    nvgText(nvg, infoX + infoW, curY, string.format("%.1f", troopDef.speed or 1.0))
    curY = curY + lineH

    -- 行6: 特性（截断避免溢出）
    local trait = troopDef.trait or ""
    if #trait > 0 then
        nvgTextAlign(nvg, NVG_ALIGN_LEFT + NVG_ALIGN_TOP)
        nvgFontSize(nvg, UI.Theme.FontSize(5.5))
        nvgFillColor(nvg, nvgRGBA(C.TEXT_DIM[1], C.TEXT_DIM[2], C.TEXT_DIM[3], 140))
        nvgSave(nvg)
        nvgIntersectScissor(nvg, infoX, curY, infoW, lineH)
        nvgText(nvg, infoX, curY, trait)
        nvgRestore(nvg)
    end
end

-- ============================================================================
-- 公开 API
-- ============================================================================

--- 面板可见的渲染子状态
local VISIBLE_STATES = {
    DEPLOY     = true,
    BATTLE     = true,
    WAVE_CLEAR = true,
}

--- 绘制底部指挥面板
---@param nvg NVGContextWrapper
---@param screenW number
---@param screenH number
---@param canvasW number 战斗画布宽度（用于小地图视口框）
---@param canvasH number 战斗画布高度
function CP.draw(nvg, screenW, screenH, canvasW, canvasH)
    local subState = MA.getRenderSubState()
    if not VISIBLE_STATES[subState] then return end

    local C = RC.COLORS
    local pr = CP.getPanelRect(screenW, screenH)

    -- 面板整体背景（斜切边角 — 只切左上和右上，底部贴屏幕边）
    nvgBeginPath(nvg)
    local cut = 14
    nvgMoveTo(nvg, pr.x + cut, pr.y)             -- 左上切角
    nvgLineTo(nvg, pr.x + pr.w - cut, pr.y)       -- 顶边
    nvgLineTo(nvg, pr.x + pr.w, pr.y + cut)       -- 右上切角
    nvgLineTo(nvg, pr.x + pr.w, pr.y + pr.h)      -- 右边→底
    nvgLineTo(nvg, pr.x, pr.y + pr.h)              -- 底边
    nvgLineTo(nvg, pr.x, pr.y + cut)               -- 左边→左上
    nvgClosePath(nvg)
    nvgFillColor(nvg, nvgRGBA(C.PANEL_BG[1], C.PANEL_BG[2], C.PANEL_BG[3], C.PANEL_BG[4]))
    nvgFill(nvg)

    -- 顶部斜切边框线
    nvgBeginPath(nvg)
    nvgMoveTo(nvg, pr.x, pr.y + cut)
    nvgLineTo(nvg, pr.x + cut, pr.y)
    nvgLineTo(nvg, pr.x + pr.w - cut, pr.y)
    nvgLineTo(nvg, pr.x + pr.w, pr.y + cut)
    nvgStrokeColor(nvg, nvgRGBA(C.PANEL_ACCENT[1], C.PANEL_ACCENT[2], C.PANEL_ACCENT[3], 120))
    nvgStrokeWidth(nvg, 1.5)
    nvgStroke(nvg)

    -- 上层：选兵网格
    local qr = getQuickbarRect(pr)
    drawQuickbar(nvg, qr)

    -- 下层分隔线（几何装饰：中间菱形 + 两侧横线）
    local bottomY = getBottomRowY(pr)
    local sepY = bottomY - L.QUICKBAR_SEP / 2
    local midX = pr.x + pr.w / 2
    -- 左线
    nvgBeginPath(nvg)
    nvgMoveTo(nvg, pr.x + L.PADDING, sepY)
    nvgLineTo(nvg, midX - 8, sepY)
    nvgStrokeColor(nvg, nvgRGBA(C.PANEL_BORDER[1], C.PANEL_BORDER[2], C.PANEL_BORDER[3], 60))
    nvgStrokeWidth(nvg, 0.5)
    nvgStroke(nvg)
    -- 中央菱形装饰
    diamondPath(nvg, midX, sepY, 4)
    nvgFillColor(nvg, nvgRGBA(C.PANEL_ACCENT[1], C.PANEL_ACCENT[2], C.PANEL_ACCENT[3], 100))
    nvgFill(nvg)
    -- 右线
    nvgBeginPath(nvg)
    nvgMoveTo(nvg, midX + 8, sepY)
    nvgLineTo(nvg, pr.x + pr.w - L.PADDING, sepY)
    nvgStrokeColor(nvg, nvgRGBA(C.PANEL_BORDER[1], C.PANEL_BORDER[2], C.PANEL_BORDER[3], 60))
    nvgStrokeWidth(nvg, 0.5)
    nvgStroke(nvg)

    -- 下层：小地图 + 详情面板 + 功能按钮
    local mr = getMinimapRect(pr)
    local dr = getDetailRect(pr)
    local fr = getFuncBtnRect(pr)

    drawMinimap(nvg, mr, canvasW, canvasH)
    drawDetailPanel(nvg, dr)
    drawFuncButtons(nvg, fr)
end

--- 获取选中兵种
---@return string|nil
function CP.getSelectedUnit()
    return selectedUnit_
end

--- 设置选中兵种
---@param mbtiType string|nil
function CP.setSelectedUnit(mbtiType)
    selectedUnit_ = mbtiType
end

--- 点击检测：判断屏幕坐标落在面板哪个区域
---@param x number 逻辑屏幕 X
---@param y number 逻辑屏幕 Y
---@param screenW number
---@param screenH number
---@return table|nil  {zone="minimap"|"quickbar"|"talent"|"personality", mbtiType=string|nil}
function CP.hitTest(x, y, screenW, screenH)
    local subState = MA.getRenderSubState()
    if not VISIBLE_STATES[subState] then return nil end

    local pr = CP.getPanelRect(screenW, screenH)
    -- 不在面板内
    if x < pr.x or x > pr.x + pr.w or y < pr.y or y > pr.y + pr.h then
        return nil
    end

    -- 选兵栏区域（2×8 网格）
    local qr = getQuickbarRect(pr)
    if x >= qr.x and x <= qr.x + qr.w and y >= qr.y and y <= qr.y + qr.h then
        local avatarSize = L.AVATAR_SIZE
        local cellGap = L.CELL_GAP
        local cellW = avatarSize + cellGap
        local rowH = L.QUICKBAR_ROW_H
        local cols = 8
        local totalRowW = cols * cellW - cellGap
        local startX = qr.x + (qr.w - totalRowW) / 2
        local hitR = avatarSize / 2 + 2

        for row = 1, 2 do
            local rowTypes = QUICKBAR_ORDER[row]
            local rowY = qr.y + (row - 1) * (rowH + cellGap)
            local centerY = rowY + rowH / 2

            for col = 1, cols do
                local mbti = rowTypes[col]
                if not mbti then break end
                local cx = startX + (col - 1) * cellW + avatarSize / 2
                local cy = centerY
                local dx = x - cx
                local dy = y - cy
                if dx * dx + dy * dy <= hitR * hitR then
                    return { zone = "quickbar", mbtiType = mbti, index = (row - 1) * cols + col }
                end
            end
        end
        return { zone = "quickbar" }
    end

    -- 小地图区域
    local mr = getMinimapRect(pr)
    if x >= mr.x and x <= mr.x + mr.w and y >= mr.y and y <= mr.y + mr.h then
        local nx = (x - mr.x) / mr.w
        local ny = (y - mr.y) / mr.h
        return { zone = "minimap", normX = nx, normY = ny }
    end

    -- DEV-3: 详情面板区域
    local dr = getDetailRect(pr)
    if x >= dr.x and x <= dr.x + dr.w and y >= dr.y and y <= dr.y + dr.h then
        return { zone = "detail" }
    end

    -- 功能按钮区域
    local fr = getFuncBtnRect(pr)
    if x >= fr.x and x <= fr.x + fr.w and y >= fr.y and y <= fr.y + fr.h then
        local btnSize = L.BTN_SIZE
        local gap = L.BTN_GAP
        local cx = fr.x + fr.w / 2
        local totalBtnH = btnSize * 3 + gap * 2
        local startY = fr.y + (fr.h - totalBtnH) / 2
        -- 天赋按钮
        local ty1 = startY
        if y >= ty1 and y <= ty1 + btnSize then
            local dx = x - cx
            local dy = y - (ty1 + btnSize / 2)
            if dx * dx + dy * dy <= (btnSize / 2 + 4) * (btnSize / 2 + 4) then
                return { zone = "talent" }
            end
        end
        -- 人格按钮
        local py1 = startY + btnSize + gap
        if y >= py1 and y <= py1 + btnSize then
            local dx = x - cx
            local dy = y - (py1 + btnSize / 2)
            if dx * dx + dy * dy <= (btnSize / 2 + 4) * (btnSize / 2 + 4) then
                return { zone = "personality" }
            end
        end
        -- 里程碑按钮
        local my1 = startY + (btnSize + gap) * 2
        if y >= my1 and y <= my1 + btnSize then
            local dx = x - cx
            local dy = y - (my1 + btnSize / 2)
            if dx * dx + dy * dy <= (btnSize / 2 + 4) * (btnSize / 2 + 4) then
                return { zone = "milestone" }
            end
        end
        return { zone = "panel" }
    end

    return { zone = "panel" }
end

--- 判断屏幕坐标是否在面板区域内（快速排除用）
---@param y number 逻辑屏幕 Y
---@param screenH number
---@return boolean
function CP.isInPanel(y, screenH)
    return y >= (screenH - L.PANEL_H)
end

--- P2-A: 触发指定格子高亮闪烁
---@param mbtiCode string
---@param color table {r, g, b}
function CP.highlightCell(mbtiCode, color)
    highlightState_[mbtiCode] = {
        timer = RC.FX.LVUP_HIGHLIGHT_DUR,
        duration = RC.FX.LVUP_HIGHLIGHT_DUR,
        color = color or { 200, 180, 255 },
    }
end

--- P2-A: 更新高亮计时器（每帧调用）
---@param dt number
function CP.update(dt)
    for code, h in pairs(highlightState_) do
        h.timer = h.timer - dt
        if h.timer <= 0 then
            highlightState_[code] = nil
        end
    end
end

--- 重置面板状态
function CP.reset()
    selectedUnit_ = nil
    highlightState_ = {}
end

--- DEV-2: 计算屏幕坐标在小地图上的归一化位置（供拖拽连续跳转用）
--- 如果坐标不在小地图范围内则钳制到 [0,1]
---@param x number 逻辑屏幕 X
---@param y number 逻辑屏幕 Y
---@param screenW number
---@param screenH number
---@return number normX, number normY  归一化坐标 [0,1]
function CP.getMinimapNormPos(x, y, screenW, screenH)
    local pr = CP.getPanelRect(screenW, screenH)
    local mr = getMinimapRect(pr)
    local nx = (x - mr.x) / mr.w
    local ny = (y - mr.y) / mr.h
    nx = math.max(0, math.min(1, nx))
    ny = math.max(0, math.min(1, ny))
    return nx, ny
end

return CP
