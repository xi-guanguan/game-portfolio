-- ============================================================================
-- NanoVG BindCraft — L3-02: 卡通 RPG 对话框 + 背包面板 (R16)
-- 风格: 赛璐璐 / Cel-shading — 卡通 RPG
-- 参考: 塞尔达 Wind Waker, 原神, 堡垒之夜
-- 核心技法: 粗描边、硬边阴影（赛璐璐）、手绘感边框
-- 纯 NanoVG 绘制，无 UI 库依赖
-- ============================================================================

local M = {}

M.id = "L3_02"
M.title = "RPG Panel"
M.description = "卡通RPG对话+背包"
M.level = "L3"
M.revision = "R21"

-- ============================================================================
-- Module-level aliases
-- ============================================================================
local vg, logicalW, logicalH, dpr, globalTime, fontNormal

-- ============================================================================
-- Cel-shading RPG Color Palette
-- ============================================================================
local C = {
    skyTop       = { 135, 200, 248 },
    skyBot       = { 195, 228, 255 },
    grassLight   = { 125, 205, 85 },
    grassMid     = { 95, 178, 62 },
    grassDark    = { 65, 142, 42 },
    grassEdge    = { 50, 118, 32 },

    parch        = { 252, 238, 208 },
    parchDark    = { 228, 208, 172 },
    parchShadow  = { 198, 178, 142 },

    wood         = { 155, 105, 58 },
    woodDark     = { 112, 72, 38 },
    woodLight    = { 192, 142, 92 },
    woodGrain    = { 138, 92, 48 },

    outline      = { 45, 32, 22 },
    outlineSoft  = { 82, 58, 38 },

    textDark     = { 48, 35, 25 },
    textLight    = { 252, 242, 225 },
    textGold     = { 255, 218, 78 },
    textShadow   = { 0, 0, 0 },

    common       = { 175, 175, 168 },
    uncommon     = { 78, 205, 78 },
    rare         = { 78, 148, 255 },
    epic         = { 185, 78, 255 },
    legendary    = { 255, 175, 38 },

    dialogBg     = { 38, 28, 48 },
    dialogBgLt   = { 58, 45, 72 },
    dialogBorder = { 185, 155, 105 },
    dialogGold   = { 218, 185, 108 },
    nameBg       = { 112, 75, 148 },
    nameBgDark   = { 82, 52, 112 },

    gold         = { 255, 218, 58 },
    goldDark     = { 205, 162, 32 },
    red          = { 230, 58, 58 },
    green        = { 78, 192, 78 },
    blue         = { 78, 138, 242 },

    hpBar        = { 78, 215, 78 },
    hpBarDark    = { 48, 155, 48 },
    mpBar        = { 78, 138, 245 },
    mpBarDark    = { 45, 95, 188 },
    expBar       = { 245, 205, 48 },
    expBarDark   = { 192, 155, 28 },

    slotBg       = { 55, 42, 65 },
    slotBorder   = { 115, 95, 75 },
    slotEmpty    = { 72, 58, 82 },
    slotHover    = { 255, 255, 255 },
    slotSelect   = { 255, 225, 98 },

    invBg        = { 42, 32, 55 },
    invBgDark    = { 28, 22, 38 },

    cloudWhite   = { 255, 255, 255 },
    cloudShadow  = { 208, 225, 242 },

    sunGlow      = { 255, 248, 205 },
}

local RARITY_COLORS = {
    common = C.common, uncommon = C.uncommon, rare = C.rare,
    epic = C.epic, legendary = C.legendary,
}

local RARITY_NAMES = {
    common = "普通", uncommon = "精良", rare = "稀有", epic = "史诗", legendary = "传说",
}

-- ============================================================================
-- Item & Dialog Data
-- ============================================================================
local ITEMS = {
    { name = "勇者之剑", icon = "sword",  rarity = "rare",      desc = "传说中勇者使用的利剑",  stat = "ATK +45" },
    { name = "铁盾",     icon = "shield", rarity = "common",    desc = "坚固的铁制盾牌",       stat = "DEF +20" },
    { name = "生命药水", icon = "potion", rarity = "common",    desc = "恢复50点生命值",       stat = "HP +50", qty = 5 },
    { name = "魔法戒指", icon = "ring",   rarity = "epic",      desc = "蕴含强大魔力的戒指",   stat = "MATK +35" },
    { name = "龙鳞铠甲", icon = "armor",  rarity = "legendary", desc = "由龙鳞锻造的铠甲",     stat = "DEF +80" },
    { name = "精灵之弓", icon = "bow",    rarity = "rare",      desc = "精灵族的远程武器",     stat = "ATK +38" },
    { name = "古代卷轴", icon = "scroll", rarity = "uncommon",  desc = "记载着古老的咒语",     stat = "MATK +25" },
    { name = "红宝石",   icon = "gem",    rarity = "rare",      desc = "闪耀着红色光芒的宝石", stat = "价值500G" },
    { name = "铁头盔",   icon = "helmet", rarity = "common",    desc = "基础防护头盔",         stat = "DEF +10" },
    { name = "橡木法杖", icon = "staff",  rarity = "uncommon",  desc = "魔法师的基础法杖",     stat = "MATK +20" },
    nil, nil, nil, nil, nil,
    nil, nil, nil, nil, nil,
}

-- Equipped items (shown in character panel)
local EQUIP_SLOTS = {
    { label = "武器", icon = "sword",  item = ITEMS[1] },
    { label = "防具", icon = "armor",  item = ITEMS[5] },
    { label = "头盔", icon = "helmet", item = ITEMS[9] },
    { label = "饰品", icon = "ring",   item = ITEMS[4] },
}

local DIALOGS = {
    { speaker = "艾拉", text = "勇者，欢迎来到冒险者公会！先检查一下背包里的装备吧，确保你已经准备好出发了。" },
    { speaker = "艾拉", text = "听说北方的暗影森林里出现了一条巨龙......你有兴趣去看看吗？奖励非常丰厚哦！" },
    { speaker = "艾拉", text = "对了，公会商店新进了一批稀有装备。要是金币够的话，可以去看看。" },
}

-- ============================================================================
-- State
-- ============================================================================
local selectedSlot = 1
local hoveredSlot = 0
local dialogIndex = 1
local typewriterPos = 0
local typewriterSpeed = 14
local typewriterDone = false
local slotRects = {}
local layout = {}

-- ============================================================================
-- UTF-8 helpers
-- ============================================================================
local function utf8Sub(str, maxChars)
    local i = 1
    local count = 0
    while i <= #str and count < maxChars do
        local byte = str:byte(i)
        if byte < 128 then i = i + 1
        elseif byte < 224 then i = i + 2
        elseif byte < 240 then i = i + 3
        else i = i + 4 end
        count = count + 1
    end
    return str:sub(1, i - 1)
end

local function utf8Len(str)
    local count = 0
    for _ in str:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
        count = count + 1
    end
    return count
end

-- ============================================================================
-- Forward Declarations
-- ============================================================================
local drawBackground, drawGrass, drawClouds, drawSunRays, drawFlowers
local drawDistantTrees, drawHills, drawFloatingParticles
local drawCelPanel, drawWoodFrame, drawCornerDecor, drawGoldNail, drawRibbonBanner
local drawCharacterPanel, drawCharAvatar, drawStatBar, drawEquipSlots
local drawInventoryPanel, drawItemSlot, drawItemIcon
local drawDialogBox, drawDialogAvatar, drawDialogNameplate, drawDialogText, drawDialogIndicator
local drawItemTooltip

-- ============================================================================
-- Layout — centered two-column + bottom dialog
-- ============================================================================
local function recalcLayout()
    local W, H = logicalW, logicalH

    -- Dialog box (bottom, full width with margin)
    local dlgH = math.max(130, math.min(170, H * 0.22))
    local dlgM = math.max(14, W * 0.028)
    layout.dialog = { x = dlgM, y = H - dlgH - dlgM * 0.5, w = W - dlgM * 2, h = dlgH }

    -- Available area above dialog
    local topMargin = math.max(14, H * 0.018)
    local botGap = math.max(8, H * 0.01)
    local availTop = topMargin
    local availH = layout.dialog.y - botGap - availTop

    local gap = math.max(16, W * 0.022)

    -- Inventory panel sizing first (drives layout)
    local invCols = 5
    local invRows = 4
    local invPad = 16
    local invTitleH = 44
    -- Slot size based on available height
    local maxSlotFromH = math.max(48, (availH - invTitleH - invPad * 2 - (invRows - 1) * 7) / invRows)
    local slotSize = math.min(68, maxSlotFromH)
    local slotGap = math.max(7, slotSize * 0.11)
    local invInnerW = invCols * slotSize + (invCols - 1) * slotGap
    local invInnerH = invRows * slotSize + (invRows - 1) * slotGap
    local actualInvW = invInnerW + invPad * 2
    local actualInvH = invInnerH + invPad * 2 + invTitleH

    -- Character panel width ~38% of total, taller to fit equipment
    local charW = math.min(actualInvW * 0.72, 280)
    local equipExtraH = 90  -- equipment slots + labels + divider
    local charH = actualInvH + equipExtraH

    local totalW = charW + gap + actualInvW

    -- Center horizontally
    local startX = (W - totalW) / 2

    -- Center vertically in available area (use taller panel)
    local panelH = math.max(charH, actualInvH)
    local startY = availTop + (availH - panelH) / 2

    -- Inventory aligns vertically with character panel top
    local invStartY = startY

    layout.char = {
        x = startX,
        y = startY,
        w = charW,
        h = charH,
    }

    layout.inv = {
        x = startX + charW + gap,
        y = invStartY,
        w = actualInvW,
        h = actualInvH,
        cols = invCols, rows = invRows,
        slotSize = slotSize, slotGap = slotGap,
        padding = invPad, titleH = invTitleH,
    }
end

-- ============================================================================
-- Module Interface
-- ============================================================================
local inited = false

function M.Init(shared)
    vg = shared.vg; fontNormal = shared.fontNormal
    logicalW = shared.logicalW; logicalH = shared.logicalH
    dpr = shared.dpr; globalTime = shared.globalTime or 0
    recalcLayout()
    inited = true
end

function M.Enter(shared)
    if not inited then M.Init(shared) end
    vg = shared.vg; fontNormal = shared.fontNormal
    logicalW = shared.logicalW; logicalH = shared.logicalH
    dpr = shared.dpr; globalTime = shared.globalTime or 0
    selectedSlot = 1; hoveredSlot = 0
    dialogIndex = 1; typewriterPos = 0; typewriterDone = false
    recalcLayout()
end

function M.Leave(shared) hoveredSlot = 0 end

function M.OnResize(shared)
    logicalW = shared.logicalW; logicalH = shared.logicalH
    dpr = shared.dpr; recalcLayout()
end

function M.Update(shared, dt)
    vg = shared.vg; fontNormal = shared.fontNormal
    logicalW = shared.logicalW; logicalH = shared.logicalH
    dpr = shared.dpr; globalTime = shared.globalTime or 0

    if not typewriterDone then
        typewriterPos = typewriterPos + typewriterSpeed * dt
        local dlg = DIALOGS[dialogIndex]
        if dlg then
            local total = utf8Len(dlg.text)
            if typewriterPos >= total then
                typewriterPos = total; typewriterDone = true
            end
        end
    end

    local mp = input:GetMousePosition()
    local mx, my = mp.x / dpr, mp.y / dpr
    hoveredSlot = 0
    for i, r in ipairs(slotRects) do
        if mx >= r.x and mx <= r.x + r.w and my >= r.y and my <= r.y + r.h then
            hoveredSlot = i; break
        end
    end
end

function M.OnMouseDown(shared, mx, my, button)
    if button ~= MOUSEB_LEFT then return end
    if hoveredSlot > 0 then selectedSlot = hoveredSlot; return end
    local d = layout.dialog
    if mx >= d.x and mx <= d.x + d.w and my >= d.y and my <= d.y + d.h then
        if typewriterDone then
            dialogIndex = (dialogIndex % #DIALOGS) + 1
            typewriterPos = 0; typewriterDone = false
        else
            typewriterPos = 9999; typewriterDone = true
        end
    end
end

function M.OnMouseUp(shared, mx, my, button) end

function M.Render(shared)
    drawBackground()
    drawSunRays()
    drawClouds()
    drawHills()
    drawDistantTrees()
    drawGrass()
    drawFlowers()
    drawFloatingParticles()
    drawCharacterPanel()
    drawInventoryPanel()
    drawDialogBox()
    if hoveredSlot > 0 and ITEMS[hoveredSlot] then drawItemTooltip() end
end

-- ============================================================================
-- Reusable Helpers
-- ============================================================================

drawCelPanel = function(x, y, w, h, cr, bgCol, shadowCol, outCol, strokeW)
    cr = cr or 12; strokeW = strokeW or 3.5
    -- Drop shadow
    nvgBeginPath(vg)
    nvgRoundedRect(vg, x + 4, y + 5, w, h, cr)
    nvgFillColor(vg, nvgRGBA(0, 0, 0, 80))
    nvgFill(vg)
    -- Base fill
    nvgBeginPath(vg)
    nvgRoundedRect(vg, x, y, w, h, cr)
    nvgFillColor(vg, nvgRGBA(bgCol[1], bgCol[2], bgCol[3], 255))
    nvgFill(vg)
    -- Cel shadow (bottom 42%)
    nvgSave(vg)
    nvgIntersectScissor(vg, x, y + h * 0.58, w, h * 0.42)
    nvgBeginPath(vg)
    nvgRoundedRect(vg, x, y, w, h, cr)
    nvgFillColor(vg, nvgRGBA(shadowCol[1], shadowCol[2], shadowCol[3], 72))
    nvgFill(vg)
    nvgRestore(vg)
    -- Top highlight band
    nvgSave(vg)
    nvgIntersectScissor(vg, x, y, w, h * 0.15)
    nvgBeginPath(vg)
    nvgRoundedRect(vg, x, y, w, h, cr)
    nvgFillColor(vg, nvgRGBA(255, 255, 255, 42))
    nvgFill(vg)
    nvgRestore(vg)
    -- Thick outline
    if strokeW > 0 then
        nvgBeginPath(vg)
        nvgRoundedRect(vg, x, y, w, h, cr)
        nvgStrokeWidth(vg, strokeW)
        nvgStrokeColor(vg, nvgRGBA(outCol[1], outCol[2], outCol[3], 255))
        nvgStroke(vg)
    end
end

drawWoodFrame = function(x, y, w, h, cr, frameW)
    cr = cr or 12; frameW = frameW or 8
    local fx, fy = x - frameW, y - frameW
    local fw, fh = w + frameW * 2, h + frameW * 2
    local fcr = cr + 5
    -- Outer wood
    nvgBeginPath(vg)
    nvgRoundedRect(vg, fx, fy, fw, fh, fcr)
    nvgFillColor(vg, nvgRGBA(C.wood[1], C.wood[2], C.wood[3], 255))
    nvgFill(vg)
    -- Wood cel shadow (bottom 48%)
    nvgSave(vg)
    nvgIntersectScissor(vg, fx, fy + fh * 0.52, fw, fh * 0.48)
    nvgBeginPath(vg)
    nvgRoundedRect(vg, fx, fy, fw, fh, fcr)
    nvgFillColor(vg, nvgRGBA(C.woodDark[1], C.woodDark[2], C.woodDark[3], 115))
    nvgFill(vg)
    nvgRestore(vg)
    -- Wood highlight (top edge)
    nvgSave(vg)
    nvgIntersectScissor(vg, fx, fy, fw, frameW + 5)
    nvgBeginPath(vg)
    nvgRoundedRect(vg, fx, fy, fw, fh, fcr)
    nvgFillColor(vg, nvgRGBA(C.woodLight[1], C.woodLight[2], C.woodLight[3], 95))
    nvgFill(vg)
    nvgRestore(vg)
    -- Wood grain stripes
    for i = 1, 3 do
        local gy = fy + fh * (0.2 + i * 0.2)
        nvgBeginPath(vg)
        nvgMoveTo(vg, fx + 5, gy)
        nvgLineTo(vg, fx + fw - 5, gy + math.sin(i * 1.2) * 3)
        nvgStrokeWidth(vg, 1)
        nvgStrokeColor(vg, nvgRGBA(C.woodGrain[1], C.woodGrain[2], C.woodGrain[3], 35))
        nvgStroke(vg)
    end
    -- Thick outline
    nvgBeginPath(vg)
    nvgRoundedRect(vg, fx, fy, fw, fh, fcr)
    nvgStrokeWidth(vg, 3.5)
    nvgStrokeColor(vg, nvgRGBA(C.outline[1], C.outline[2], C.outline[3], 255))
    nvgStroke(vg)
    -- Inner outline
    nvgBeginPath(vg)
    nvgRoundedRect(vg, x - 1, y - 1, w + 2, h + 2, cr)
    nvgStrokeWidth(vg, 1.5)
    nvgStrokeColor(vg, nvgRGBA(C.outline[1], C.outline[2], C.outline[3], 180))
    nvgStroke(vg)
end

drawCornerDecor = function(cx, cy, size, rot)
    nvgSave(vg)
    nvgTranslate(vg, cx, cy)
    nvgRotate(vg, rot)
    -- Diamond shape
    nvgBeginPath(vg)
    nvgMoveTo(vg, 0, -size)
    nvgLineTo(vg, size * 0.65, 0)
    nvgLineTo(vg, 0, size)
    nvgLineTo(vg, -size * 0.65, 0)
    nvgClosePath(vg)
    nvgFillColor(vg, nvgRGBA(C.gold[1], C.gold[2], C.gold[3], 235))
    nvgFill(vg)
    -- Cel shadow (right half)
    nvgSave(vg)
    nvgIntersectScissor(vg, 0, -size, size, size * 2)
    nvgBeginPath(vg)
    nvgMoveTo(vg, 0, -size)
    nvgLineTo(vg, size * 0.65, 0)
    nvgLineTo(vg, 0, size)
    nvgClosePath(vg)
    nvgFillColor(vg, nvgRGBA(C.goldDark[1], C.goldDark[2], C.goldDark[3], 100))
    nvgFill(vg)
    nvgRestore(vg)
    -- Outline
    nvgBeginPath(vg)
    nvgMoveTo(vg, 0, -size)
    nvgLineTo(vg, size * 0.65, 0)
    nvgLineTo(vg, 0, size)
    nvgLineTo(vg, -size * 0.65, 0)
    nvgClosePath(vg)
    nvgStrokeWidth(vg, 2)
    nvgStrokeColor(vg, nvgRGBA(C.outline[1], C.outline[2], C.outline[3], 220))
    nvgStroke(vg)
    nvgRestore(vg)
end

drawGoldNail = function(cx, cy, r)
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy, r)
    nvgFillColor(vg, nvgRGBA(C.gold[1], C.gold[2], C.gold[3], 240))
    nvgFill(vg)
    -- Highlight
    nvgBeginPath(vg)
    nvgCircle(vg, cx - r * 0.25, cy - r * 0.3, r * 0.35)
    nvgFillColor(vg, nvgRGBA(255, 255, 255, 120))
    nvgFill(vg)
    -- Outline
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy, r)
    nvgStrokeWidth(vg, 1.5)
    nvgStrokeColor(vg, nvgRGBA(C.goldDark[1], C.goldDark[2], C.goldDark[3], 200))
    nvgStroke(vg)
end

-- ============================================================================
-- Ribbon Banner (decorative title banner with fishtail ends)
-- ============================================================================

drawRibbonBanner = function(cx, cy, totalW, h, text)
    local notch = h * 0.28         -- fishtail notch depth
    local foldW = 10               -- fold-behind triangle width
    local foldH = h * 0.45         -- fold-behind triangle height

    -- Fold-behind triangles (visible behind ribbon at panel edge)
    for _, side in ipairs({-1, 1}) do
        nvgBeginPath(vg)
        local ex = cx + side * totalW / 2
        nvgMoveTo(vg, ex, cy - h / 2)
        nvgLineTo(vg, ex + side * foldW, cy - h / 2 + 2)
        nvgLineTo(vg, ex + side * foldW, cy - h / 2 + foldH)
        nvgLineTo(vg, ex, cy - h / 2 + foldH - 3)
        nvgClosePath(vg)
        nvgFillColor(vg, nvgRGBA(C.woodDark[1] - 20, C.woodDark[2] - 15, C.woodDark[3] - 8, 230))
        nvgFill(vg)
    end

    -- Main ribbon body (with fishtail V-notch at both ends)
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx - totalW / 2, cy - h / 2)                  -- top-left
    nvgLineTo(vg, cx + totalW / 2, cy - h / 2)                  -- top-right
    nvgLineTo(vg, cx + totalW / 2 - notch, cy)                  -- right notch
    nvgLineTo(vg, cx + totalW / 2, cy + h / 2)                  -- bottom-right
    nvgLineTo(vg, cx - totalW / 2, cy + h / 2)                  -- bottom-left
    nvgLineTo(vg, cx - totalW / 2 + notch, cy)                  -- left notch
    nvgClosePath(vg)
    -- Rich gradient fill (warm golden → deeper brown)
    local ribGrad = nvgLinearGradient(vg, cx, cy - h / 2, cx, cy + h / 2,
        nvgRGBA(C.wood[1] + 12, C.wood[2] + 8, C.wood[3], 235),
        nvgRGBA(C.wood[1] - 10, C.wood[2] - 8, C.wood[3] - 5, 230))
    nvgFillPaint(vg, ribGrad)
    nvgFill(vg)

    -- Cel shadow (bottom half)
    nvgSave(vg)
    nvgIntersectScissor(vg, cx - totalW / 2 - 1, cy, totalW + 2, h / 2 + 1)
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx - totalW / 2, cy - h / 2)
    nvgLineTo(vg, cx + totalW / 2, cy - h / 2)
    nvgLineTo(vg, cx + totalW / 2 - notch, cy)
    nvgLineTo(vg, cx + totalW / 2, cy + h / 2)
    nvgLineTo(vg, cx - totalW / 2, cy + h / 2)
    nvgLineTo(vg, cx - totalW / 2 + notch, cy)
    nvgClosePath(vg)
    nvgFillColor(vg, nvgRGBA(C.woodDark[1], C.woodDark[2], C.woodDark[3], 100))
    nvgFill(vg)
    nvgRestore(vg)

    -- Stitching dots along top and bottom edges
    local stitchInset = 3.5
    local stitchCount = math.floor(totalW / 12)
    for _, yOff in ipairs({cy - h / 2 + stitchInset, cy + h / 2 - stitchInset}) do
        for si = 1, stitchCount do
            local t = si / (stitchCount + 1)
            local sx = cx - totalW / 2 + totalW * t
            -- Skip stitches near the notch points
            local distToCenter = math.abs(sx - cx)
            if distToCenter < totalW / 2 - notch * 1.5 then
                nvgBeginPath(vg)
                nvgCircle(vg, sx, yOff, 0.8)
                nvgFillColor(vg, nvgRGBA(C.woodLight[1], C.woodLight[2], C.woodLight[3], 120))
                nvgFill(vg)
            end
        end
    end

    -- Outline
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx - totalW / 2, cy - h / 2)
    nvgLineTo(vg, cx + totalW / 2, cy - h / 2)
    nvgLineTo(vg, cx + totalW / 2 - notch, cy)
    nvgLineTo(vg, cx + totalW / 2, cy + h / 2)
    nvgLineTo(vg, cx - totalW / 2, cy + h / 2)
    nvgLineTo(vg, cx - totalW / 2 + notch, cy)
    nvgClosePath(vg)
    nvgStrokeWidth(vg, 2.5)
    nvgStrokeColor(vg, nvgRGBA(C.outline[1], C.outline[2], C.outline[3], 210))
    nvgStroke(vg)

    -- Text (4-layer: outline + shadow + gold gradient fill + highlight)
    nvgFontFaceId(vg, fontNormal)
    nvgFontSize(vg, 20)
    nvgTextAlign(vg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    -- Layer 1: dark outline (4-dir)
    nvgFillColor(vg, nvgRGBA(28, 18, 8, 210))
    for _, off in ipairs({{-1.3,0},{1.3,0},{0,-1.3},{0,1.3}}) do
        nvgText(vg, cx + off[1], cy + off[2], text, nil)
    end
    -- Layer 2: drop shadow
    nvgFillColor(vg, nvgRGBA(0, 0, 0, 90))
    nvgText(vg, cx + 1.2, cy + 1.2, text, nil)
    -- Layer 3: gold gradient fill (top bright gold → bottom deep gold)
    local textGrad = nvgLinearGradient(vg, cx, cy - h * 0.35, cx, cy + h * 0.35,
        nvgRGBA(255, 238, 155, 255),
        nvgRGBA(C.textGold[1], C.textGold[2], C.textGold[3], 255))
    nvgFillPaint(vg, textGrad)
    nvgText(vg, cx, cy, text, nil)
    -- Layer 4: top highlight shimmer
    nvgFillColor(vg, nvgRGBA(255, 255, 240, 65))
    nvgText(vg, cx, cy - 0.8, text, nil)
end

-- ============================================================================
-- Background / Environment
-- ============================================================================

drawBackground = function()
    -- Sky gradient (simple, cel-shading style = 2 bands)
    local midY = logicalH * 0.42
    -- Upper sky
    nvgBeginPath(vg)
    nvgRect(vg, 0, 0, logicalW, midY)
    nvgFillColor(vg, nvgRGBA(C.skyTop[1], C.skyTop[2], C.skyTop[3], 255))
    nvgFill(vg)
    -- Lower sky
    nvgBeginPath(vg)
    nvgRect(vg, 0, midY, logicalW, logicalH - midY)
    nvgFillColor(vg, nvgRGBA(C.skyBot[1], C.skyBot[2], C.skyBot[3], 255))
    nvgFill(vg)
    -- Soft transition at boundary
    nvgBeginPath(vg)
    nvgRect(vg, 0, midY - 15, logicalW, 30)
    local transGrad = nvgLinearGradient(vg, 0, midY - 15, 0, midY + 15,
        nvgRGBA(C.skyTop[1], C.skyTop[2], C.skyTop[3], 255),
        nvgRGBA(C.skyBot[1], C.skyBot[2], C.skyBot[3], 255))
    nvgFillPaint(vg, transGrad)
    nvgFill(vg)
end

drawSunRays = function()
    local rx = logicalW * 0.85
    local ry = -20
    for i = 1, 6 do
        local angle = -0.35 + i * 0.12
        local len = logicalH * 0.7
        nvgSave(vg)
        nvgTranslate(vg, rx, ry)
        nvgRotate(vg, angle)
        nvgBeginPath(vg)
        nvgMoveTo(vg, -10, 0)
        nvgLineTo(vg, -18, len)
        nvgLineTo(vg, 18, len)
        nvgLineTo(vg, 10, 0)
        nvgClosePath(vg)
        nvgFillColor(vg, nvgRGBA(C.sunGlow[1], C.sunGlow[2], C.sunGlow[3], 12))
        nvgFill(vg)
        nvgRestore(vg)
    end
end

drawClouds = function()
    local function cloud(cx, cy, sc)
        -- Shadow layer
        nvgBeginPath(vg)
        nvgCircle(vg, cx, cy + 4 * sc, 30 * sc)
        nvgCircle(vg, cx - 25 * sc, cy + 5 * sc, 22 * sc)
        nvgCircle(vg, cx + 25 * sc, cy + 5 * sc, 24 * sc)
        nvgCircle(vg, cx - 12 * sc, cy - 10 * sc + 4 * sc, 20 * sc)
        nvgCircle(vg, cx + 12 * sc, cy - 7 * sc + 4 * sc, 18 * sc)
        nvgCircle(vg, cx + 38 * sc, cy + 8 * sc, 16 * sc)
        nvgFillColor(vg, nvgRGBA(C.cloudShadow[1], C.cloudShadow[2], C.cloudShadow[3], 95))
        nvgFill(vg)
        -- Main white body
        nvgBeginPath(vg)
        nvgCircle(vg, cx, cy, 30 * sc)
        nvgCircle(vg, cx - 25 * sc, cy + 2, 22 * sc)
        nvgCircle(vg, cx + 25 * sc, cy + 2, 24 * sc)
        nvgCircle(vg, cx - 12 * sc, cy - 10 * sc, 20 * sc)
        nvgCircle(vg, cx + 12 * sc, cy - 7 * sc, 18 * sc)
        nvgCircle(vg, cx + 38 * sc, cy + 4 * sc, 16 * sc)
        nvgFillColor(vg, nvgRGBA(255, 255, 255, 235))
        nvgFill(vg)
        -- Cel-shading bottom highlight on cloud (bottom 35%)
        nvgSave(vg)
        nvgIntersectScissor(vg, cx - 50 * sc, cy + 2, 100 * sc, 30 * sc)
        nvgBeginPath(vg)
        nvgCircle(vg, cx, cy, 30 * sc)
        nvgCircle(vg, cx - 25 * sc, cy + 2, 22 * sc)
        nvgCircle(vg, cx + 25 * sc, cy + 2, 24 * sc)
        nvgCircle(vg, cx + 38 * sc, cy + 4 * sc, 16 * sc)
        nvgFillColor(vg, nvgRGBA(C.cloudShadow[1], C.cloudShadow[2], C.cloudShadow[3], 55))
        nvgFill(vg)
        nvgRestore(vg)
    end
    -- Parallax drift: farther clouds move slower, closer clouds move faster
    local drift = globalTime * 8
    cloud(logicalW * 0.15 + math.fmod(drift * 0.25, logicalW * 0.10), logicalH * 0.06, 0.70)   -- far, small, slow
    cloud(logicalW * 0.50 + math.fmod(drift * 0.45, logicalW * 0.08), logicalH * 0.09, 0.90)   -- mid
    cloud(logicalW * 0.80 + math.fmod(drift * 0.70, logicalW * 0.12), logicalH * 0.13, 1.10)   -- near, large, fast
end

drawGrass = function()
    local gy = logicalH * 0.68
    -- Light grass (top)
    nvgBeginPath(vg)
    nvgRect(vg, 0, gy, logicalW, logicalH - gy)
    nvgFillColor(vg, nvgRGBA(C.grassLight[1], C.grassLight[2], C.grassLight[3], 255))
    nvgFill(vg)
    -- Cel shadow band (sharp transition at 50%)
    nvgBeginPath(vg)
    nvgRect(vg, 0, gy + (logicalH - gy) * 0.5, logicalW, (logicalH - gy) * 0.5)
    nvgFillColor(vg, nvgRGBA(C.grassDark[1], C.grassDark[2], C.grassDark[3], 255))
    nvgFill(vg)
    -- Wavy grass edge with thickness
    local segs = 28
    nvgBeginPath(vg)
    nvgMoveTo(vg, -10, gy + 8)
    for i = 0, segs do
        local px = (i / segs) * (logicalW + 20) - 10
        local py = gy + math.sin(i * 0.75 + 1.2) * 8 + math.sin(i * 1.8) * 4
        nvgLineTo(vg, px, py)
    end
    nvgLineTo(vg, logicalW + 10, logicalH + 10)
    nvgLineTo(vg, -10, logicalH + 10)
    nvgClosePath(vg)
    nvgFillColor(vg, nvgRGBA(C.grassMid[1], C.grassMid[2], C.grassMid[3], 255))
    nvgFill(vg)
    -- Grass edge outline (thick, cel-style)
    nvgBeginPath(vg)
    nvgMoveTo(vg, -10, gy + 8)
    for i = 0, segs do
        local px = (i / segs) * (logicalW + 20) - 10
        local py = gy + math.sin(i * 0.75 + 1.2) * 8 + math.sin(i * 1.8) * 4
        nvgLineTo(vg, px, py)
    end
    nvgStrokeWidth(vg, 3.5)
    nvgStrokeColor(vg, nvgRGBA(C.grassEdge[1], C.grassEdge[2], C.grassEdge[3], 150))
    nvgStroke(vg)
    -- Grass blade tufts
    for i = 0, 12 do
        local bx = logicalW * (0.04 + i * 0.078)
        local by = gy + math.sin(i * 2.1 + 0.7) * 6 + 5
        local bh = 8 + math.sin(i * 1.3) * 4
        nvgBeginPath(vg)
        nvgMoveTo(vg, bx - 3, by)
        nvgLineTo(vg, bx, by - bh)
        nvgLineTo(vg, bx + 3, by)
        nvgFillColor(vg, nvgRGBA(C.grassEdge[1], C.grassEdge[2], C.grassEdge[3], 120))
        nvgFill(vg)
    end
end

drawFlowers = function()
    local gy = logicalH * 0.68
    local function flower(fx, fy, petalR, col)
        -- Petals
        for a = 0, 4 do
            local angle = a * math.pi * 2 / 5
            local px = fx + math.cos(angle) * petalR * 0.7
            local py = fy + math.sin(angle) * petalR * 0.7
            nvgBeginPath(vg)
            nvgCircle(vg, px, py, petalR)
            nvgFillColor(vg, nvgRGBA(col[1], col[2], col[3], 200))
            nvgFill(vg)
        end
        -- Center
        nvgBeginPath(vg)
        nvgCircle(vg, fx, fy, petalR * 0.6)
        nvgFillColor(vg, nvgRGBA(255, 235, 100, 230))
        nvgFill(vg)
    end
    flower(logicalW * 0.08, gy + 18, 4, { 255, 120, 140 })
    flower(logicalW * 0.22, gy + 22, 3.5, { 255, 255, 140 })
    flower(logicalW * 0.45, gy + 16, 3, { 180, 140, 255 })
    flower(logicalW * 0.68, gy + 24, 4, { 255, 180, 120 })
    flower(logicalW * 0.92, gy + 19, 3.5, { 140, 220, 255 })
end

-- ============================================================================
-- Floating Atmosphere Particles (light motes / sparkles)
-- ============================================================================

local PARTICLES = {}
for i = 1, 18 do
    PARTICLES[i] = {
        xPhase = math.random() * math.pi * 2,
        yPhase = math.random() * math.pi * 2,
        xAnchor = math.random() * 0.9 + 0.05,   -- 5%~95% of screen
        yAnchor = math.random() * 0.55 + 0.08,   -- 8%~63% of screen (above grass)
        radius = 1.5 + math.random() * 2.5,
        speed = 0.4 + math.random() * 0.8,
        alphaBase = 45 + math.random(55),
        hue = math.random(3),                     -- 0=gold, 1=white, 2=pale blue
    }
end

drawFloatingParticles = function()
    local t = globalTime
    for i = 1, #PARTICLES do
        local p = PARTICLES[i]
        local px = p.xAnchor * logicalW + math.sin(t * p.speed + p.xPhase) * 18
        local py = p.yAnchor * logicalH + math.cos(t * p.speed * 0.7 + p.yPhase) * 12
        local alpha = p.alphaBase + math.sin(t * 1.8 + p.xPhase) * 30
        local r, g, b
        if p.hue == 0 then
            r, g, b = 255, 235, 150   -- gold
        elseif p.hue == 1 then
            r, g, b = 255, 255, 245   -- white
        else
            r, g, b = 200, 225, 255   -- pale blue
        end
        -- Outer glow
        local glowR = p.radius * 3.0
        local glowGrad = nvgRadialGradient(vg, px, py, p.radius * 0.3, glowR,
            nvgRGBA(r, g, b, math.floor(alpha * 0.35)),
            nvgRGBA(r, g, b, 0))
        nvgBeginPath(vg)
        nvgRect(vg, px - glowR, py - glowR, glowR * 2, glowR * 2)
        nvgFillPaint(vg, glowGrad)
        nvgFill(vg)
        -- Core dot
        nvgBeginPath(vg)
        nvgCircle(vg, px, py, p.radius)
        nvgFillColor(vg, nvgRGBA(r, g, b, math.floor(alpha)))
        nvgFill(vg)
    end
end

-- ============================================================================
-- Distant Hills & Trees (fill background space)
-- ============================================================================

drawHills = function()
    local gy = logicalH * 0.68
    -- Far hill (lighter green, behind trees)
    nvgBeginPath(vg)
    nvgMoveTo(vg, -20, gy + 5)
    local hillSegs = 20
    for i = 0, hillSegs do
        local px = (i / hillSegs) * (logicalW + 40) - 20
        local py = gy - 12 + math.sin(i * 0.45 + 0.8) * 18 + math.sin(i * 0.9 + 2.1) * 8
        nvgLineTo(vg, px, py)
    end
    nvgLineTo(vg, logicalW + 20, gy + 20)
    nvgLineTo(vg, -20, gy + 20)
    nvgClosePath(vg)
    nvgFillColor(vg, nvgRGBA(105, 188, 72, 255))
    nvgFill(vg)
    -- Cel shadow on far hill (bottom 50%)
    nvgSave(vg)
    nvgIntersectScissor(vg, 0, gy - 5, logicalW, 30)
    nvgBeginPath(vg)
    nvgMoveTo(vg, -20, gy + 5)
    for i = 0, hillSegs do
        local px = (i / hillSegs) * (logicalW + 40) - 20
        local py = gy - 12 + math.sin(i * 0.45 + 0.8) * 18 + math.sin(i * 0.9 + 2.1) * 8
        nvgLineTo(vg, px, py)
    end
    nvgLineTo(vg, logicalW + 20, gy + 20)
    nvgLineTo(vg, -20, gy + 20)
    nvgClosePath(vg)
    nvgFillColor(vg, nvgRGBA(82, 158, 52, 120))
    nvgFill(vg)
    nvgRestore(vg)
end

drawDistantTrees = function()
    local gy = logicalH * 0.68
    local function tree(tx, ty, h, w)
        -- Trunk
        nvgBeginPath(vg)
        nvgRect(vg, tx - w * 0.08, ty, w * 0.16, h * 0.25)
        nvgFillColor(vg, nvgRGBA(95, 68, 42, 180))
        nvgFill(vg)
        -- Foliage (stacked triangles, cel-shading)
        for i = 0, 2 do
            local fh = h * (0.38 - i * 0.04)
            local fw = w * (1.0 - i * 0.18)
            local fy = ty - h * 0.12 - i * h * 0.22
            -- Main triangle
            nvgBeginPath(vg)
            nvgMoveTo(vg, tx, fy - fh)
            nvgLineTo(vg, tx + fw / 2, fy)
            nvgLineTo(vg, tx - fw / 2, fy)
            nvgClosePath(vg)
            nvgFillColor(vg, nvgRGBA(55, 128, 38, 200))
            nvgFill(vg)
            -- Cel shadow (right half)
            nvgSave(vg)
            nvgIntersectScissor(vg, tx, fy - fh, fw, fh + 2)
            nvgBeginPath(vg)
            nvgMoveTo(vg, tx, fy - fh)
            nvgLineTo(vg, tx + fw / 2, fy)
            nvgLineTo(vg, tx, fy)
            nvgClosePath(vg)
            nvgFillColor(vg, nvgRGBA(38, 95, 25, 130))
            nvgFill(vg)
            nvgRestore(vg)
        end
    end
    -- Place trees at various positions along the horizon
    tree(logicalW * 0.03, gy - 8, 55, 28)
    tree(logicalW * 0.12, gy - 5, 42, 22)
    tree(logicalW * 0.20, gy - 10, 58, 30)
    tree(logicalW * 0.35, gy - 4, 38, 20)
    tree(logicalW * 0.52, gy - 8, 48, 24)
    tree(logicalW * 0.62, gy - 6, 52, 26)
    tree(logicalW * 0.75, gy - 3, 40, 22)
    tree(logicalW * 0.85, gy - 9, 56, 28)
    tree(logicalW * 0.95, gy - 5, 44, 24)
end

-- ============================================================================
-- Character Panel (Left)
-- ============================================================================

drawCharacterPanel = function()
    local p = layout.char
    drawWoodFrame(p.x, p.y, p.w, p.h, 12, 8)
    drawCelPanel(p.x, p.y, p.w, p.h, 12, C.parch, C.parchShadow, C.outline, 0)

    -- Parchment texture (horizontal fibers + vertical cross-fibers + age spots)
    nvgSave(vg)
    nvgIntersectScissor(vg, p.x + 2, p.y + 2, p.w - 4, p.h - 4)
    -- Horizontal fibers
    for i = 0, math.floor(p.h / 12) do
        local ly = p.y + 8 + i * 12
        nvgBeginPath(vg)
        nvgMoveTo(vg, p.x + 8, ly)
        nvgLineTo(vg, p.x + p.w - 8, ly)
        nvgStrokeWidth(vg, 0.6)
        nvgStrokeColor(vg, nvgRGBA(C.parchDark[1], C.parchDark[2], C.parchDark[3], 28 + math.floor(math.sin(i * 1.7) * 12)))
        nvgStroke(vg)
    end
    -- Vertical cross-fibers (sparser)
    for i = 0, math.floor(p.w / 18) do
        local lx = p.x + 10 + i * 18
        nvgBeginPath(vg)
        nvgMoveTo(vg, lx, p.y + 8)
        nvgLineTo(vg, lx, p.y + p.h - 8)
        nvgStrokeWidth(vg, 0.3)
        nvgStrokeColor(vg, nvgRGBA(C.parchDark[1], C.parchDark[2], C.parchDark[3], 15 + math.floor(math.sin(i * 2.3 + 0.5) * 8)))
        nvgStroke(vg)
    end
    -- Age spots (deterministic scatter)
    for i = 1, 8 do
        local sx = p.x + (((i * 137 + 31) % 97) / 97.0) * (p.w - 20) + 10
        local sy = p.y + (((i * 83 + 47) % 67) / 67.0) * (p.h - 20) + 10
        local sr = 2 + ((i * 53) % 5)
        nvgBeginPath(vg)
        nvgCircle(vg, sx, sy, sr)
        nvgFillColor(vg, nvgRGBA(C.parchDark[1], C.parchDark[2], C.parchDark[3], 18 + (i % 3) * 6))
        nvgFill(vg)
    end
    -- Linen texture overlay (subtle crosshatch lines for parchment feel)
    nvgStrokeWidth(vg, 0.5)
    nvgStrokeColor(vg, nvgRGBA(C.parchDark[1], C.parchDark[2], C.parchDark[3], 12))
    local texStep = 8
    for ty = 0, math.floor(p.h / texStep) do
        nvgBeginPath(vg)
        nvgMoveTo(vg, p.x + 6, p.y + ty * texStep)
        nvgLineTo(vg, p.x + p.w - 6, p.y + ty * texStep)
        nvgStroke(vg)
    end
    for tx = 0, math.floor(p.w / texStep) do
        nvgBeginPath(vg)
        nvgMoveTo(vg, p.x + tx * texStep, p.y + 6)
        nvgLineTo(vg, p.x + tx * texStep, p.y + p.h - 6)
        nvgStroke(vg)
    end

    -- Floating dust sparkle particles (animated ambient magic)
    for i = 1, 6 do
        local seed1 = i * 73 + 17
        local seed2 = i * 41 + 59
        local baseX = p.x + ((seed1 % 89) / 89.0) * (p.w - 24) + 12
        local baseY = p.y + ((seed2 % 71) / 71.0) * (p.h - 24) + 12
        local driftX = math.sin(globalTime * 0.6 + i * 1.3) * 8
        local driftY = math.cos(globalTime * 0.4 + i * 0.9) * 6 - globalTime * 3
        local px = baseX + driftX
        local py = baseY + math.fmod(driftY, p.h * 0.8)
        if py < p.y + 8 then py = py + p.h * 0.7 end
        local sparkAlpha = math.floor(40 + 35 * math.sin(globalTime * 2.5 + i * 1.7))
        local sparkR = 1.0 + 0.4 * math.sin(globalTime * 3.0 + i * 2.1)
        nvgBeginPath(vg)
        nvgCircle(vg, px, py, sparkR)
        nvgFillColor(vg, nvgRGBA(255, 245, 200, sparkAlpha))
        nvgFill(vg)
    end
    nvgRestore(vg)

    -- Title ribbon banner (fishtail with fold-behind triangles)
    local bannerW = p.w * 0.88
    local bannerH = 34
    local bannerCx = p.x + p.w / 2
    local bannerCy = p.y + 10 + bannerH / 2
    drawRibbonBanner(bannerCx, bannerCy, bannerW, bannerH, "⚔ 勇者状态")

    -- Avatar
    local avSize = math.min(78, p.w * 0.40)
    local avX = p.x + p.w / 2
    local avY = p.y + 52 + avSize / 2
    drawCharAvatar(avX, avY, avSize)

    -- Name & Level (embossed multi-layer text + level badge)
    local infoY = avY + avSize / 2 + 18
    local nameCx = p.x + p.w / 2
    nvgFontFaceId(vg, fontNormal)
    nvgFontSize(vg, 23)
    nvgTextAlign(vg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    -- Layer 1: deep shadow (offset)
    nvgFillColor(vg, nvgRGBA(40, 25, 10, 120))
    nvgText(vg, nameCx + 1.5, infoY + 2, "勇者", nil)
    -- Layer 2: 4-dir outline (dark brown)
    nvgFillColor(vg, nvgRGBA(60, 40, 20, 200))
    for _, off in ipairs({{-1.2,0},{1.2,0},{0,-1.2},{0,1.2}}) do
        nvgText(vg, nameCx + off[1], infoY + off[2], "勇者", nil)
    end
    -- Layer 3: main fill (warm gradient)
    local nameG = nvgLinearGradient(vg, nameCx, infoY - 11, nameCx, infoY + 11,
        nvgRGBA(255, 248, 235, 255), nvgRGBA(220, 185, 120, 255))
    nvgFillPaint(vg, nameG)
    nvgText(vg, nameCx, infoY, "勇者", nil)
    -- Layer 4: top highlight (inner glow)
    nvgFillColor(vg, nvgRGBA(255, 255, 255, 70))
    nvgText(vg, nameCx, infoY - 0.8, "勇者", nil)

    -- Level badge (pill-shaped)
    local lvText = "Lv.15"
    nvgFontSize(vg, 13)
    local lvW = 42
    local lvH = 18
    local lvX = nameCx + 28
    local lvY = infoY - lvH / 2
    -- Badge background (dark brown pill)
    nvgBeginPath(vg)
    nvgRoundedRect(vg, lvX, lvY, lvW, lvH, lvH / 2)
    local lvBgGrad = nvgLinearGradient(vg, lvX, lvY, lvX, lvY + lvH,
        nvgRGBA(80, 55, 30, 220), nvgRGBA(55, 35, 18, 240))
    nvgFillPaint(vg, lvBgGrad)
    nvgFill(vg)
    -- Badge gold border
    nvgStrokeWidth(vg, 1.2)
    nvgStrokeColor(vg, nvgRGBA(C.gold[1], C.gold[2], C.gold[3], 160))
    nvgStroke(vg)
    -- Badge text
    nvgTextAlign(vg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    nvgFillColor(vg, nvgRGBA(255, 235, 180, 255))
    nvgText(vg, lvX + lvW / 2, lvY + lvH / 2, lvText, nil)
    -- Reset alignment
    nvgTextAlign(vg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)

    -- Decorative double-line divider under name (with center gem)
    local divLineW = p.w * 0.60
    local divCx = p.x + p.w / 2
    local divY = infoY + 12
    -- Top line
    nvgBeginPath(vg)
    nvgMoveTo(vg, divCx - divLineW / 2, divY - 1)
    nvgLineTo(vg, divCx + divLineW / 2, divY - 1)
    nvgStrokeWidth(vg, 1.0)
    nvgStrokeColor(vg, nvgRGBA(C.parchDark[1], C.parchDark[2], C.parchDark[3], 160))
    nvgStroke(vg)
    -- Bottom line
    nvgBeginPath(vg)
    nvgMoveTo(vg, divCx - divLineW / 2, divY + 2)
    nvgLineTo(vg, divCx + divLineW / 2, divY + 2)
    nvgStrokeWidth(vg, 1.0)
    nvgStrokeColor(vg, nvgRGBA(C.parchDark[1], C.parchDark[2], C.parchDark[3], 100))
    nvgStroke(vg)
    -- Center gem diamond
    nvgBeginPath(vg)
    local gemS = 3.5
    nvgMoveTo(vg, divCx, divY - gemS - 0.5)
    nvgLineTo(vg, divCx + gemS, divY + 0.5)
    nvgLineTo(vg, divCx, divY + gemS + 1.5)
    nvgLineTo(vg, divCx - gemS, divY + 0.5)
    nvgClosePath(vg)
    nvgFillColor(vg, nvgRGBA(C.gold[1], C.gold[2], C.gold[3], 200))
    nvgFill(vg)
    nvgStrokeWidth(vg, 0.8)
    nvgStrokeColor(vg, nvgRGBA(C.parchDark[1], C.parchDark[2], C.parchDark[3], 130))
    nvgStroke(vg)

    -- Stats bars
    local barX = p.x + 18
    local barW = p.w - 36
    local barH = 22
    local barY = infoY + 28
    local barGap = barH + 10
    drawStatBar(barX, barY, barW, barH, 0.72, C.hpBar, C.hpBarDark, "HP", "360/500")
    drawStatBar(barX, barY + barGap, barW, barH, 0.45, C.mpBar, C.mpBarDark, "MP", "90/200")
    drawStatBar(barX, barY + barGap * 2, barW, barH, 0.65, C.expBar, C.expBarDark, "EXP", "65%")

    -- Section divider between stat bars and gold (thin double line)
    local statDivY = barY + barGap * 3 - 4
    local statDivL = barX + 6
    local statDivR = barX + barW - 6
    nvgBeginPath(vg)
    nvgMoveTo(vg, statDivL, statDivY)
    nvgLineTo(vg, statDivR, statDivY)
    nvgStrokeWidth(vg, 0.7)
    nvgStrokeColor(vg, nvgRGBA(C.parchDark[1], C.parchDark[2], C.parchDark[3], 80))
    nvgStroke(vg)
    nvgBeginPath(vg)
    nvgMoveTo(vg, statDivL + 8, statDivY + 2.5)
    nvgLineTo(vg, statDivR - 8, statDivY + 2.5)
    nvgStrokeWidth(vg, 0.5)
    nvgStrokeColor(vg, nvgRGBA(C.parchDark[1], C.parchDark[2], C.parchDark[3], 50))
    nvgStroke(vg)

    -- Gold display (spinning coin + sparkle particles)
    local goldY = barY + barGap * 3 + 4
    local coinCx = barX + 10
    local coinR = 9
    -- Spinning coin: ellipse width oscillates via sin
    local spinPhase = globalTime * 2.8
    local coinScaleX = 0.3 + 0.7 * math.abs(math.cos(spinPhase))  -- 0.3~1.0
    -- Coin body (ellipse for spin effect)
    nvgBeginPath(vg)
    nvgEllipse(vg, coinCx, goldY, coinR * coinScaleX, coinR)
    nvgFillColor(vg, nvgRGBA(C.gold[1], C.gold[2], C.gold[3], 255))
    nvgFill(vg)
    -- Cel shadow on coin (right half of ellipse)
    nvgSave(vg)
    nvgIntersectScissor(vg, coinCx, goldY - coinR, coinR * coinScaleX, coinR * 2)
    nvgBeginPath(vg)
    nvgEllipse(vg, coinCx, goldY, coinR * coinScaleX, coinR)
    nvgFillColor(vg, nvgRGBA(C.goldDark[1], C.goldDark[2], C.goldDark[3], 100))
    nvgFill(vg)
    nvgRestore(vg)
    -- Coin outline
    nvgBeginPath(vg)
    nvgEllipse(vg, coinCx, goldY, coinR * coinScaleX, coinR)
    nvgStrokeWidth(vg, 2)
    nvgStrokeColor(vg, nvgRGBA(C.outline[1], C.outline[2], C.outline[3], 200))
    nvgStroke(vg)
    -- "G" letter (only visible when coin is facing forward enough)
    if coinScaleX > 0.55 then
        nvgFontFaceId(vg, fontNormal)
        nvgFontSize(vg, 13)
        nvgTextAlign(vg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
        nvgFillColor(vg, nvgRGBA(C.outline[1], C.outline[2], C.outline[3], math.floor(220 * math.min(1, (coinScaleX - 0.55) / 0.45))))
        nvgText(vg, coinCx, goldY, "G", nil)
    end
    -- Sparkle particles around spinning coin
    for si = 1, 4 do
        local angle = globalTime * 1.5 + si * math.pi / 2
        local sparkDist = coinR + 4 + math.sin(globalTime * 3.2 + si * 1.8) * 3
        local spx = coinCx + math.cos(angle) * sparkDist
        local spy = goldY + math.sin(angle) * sparkDist * 0.7
        local sparkA = math.floor(80 + 80 * math.sin(globalTime * 4.5 + si * 2.1))
        local sparkR = 1.0 + 0.5 * math.sin(globalTime * 5 + si)
        nvgBeginPath(vg)
        nvgCircle(vg, spx, spy, sparkR)
        nvgFillColor(vg, nvgRGBA(255, 245, 180, sparkA))
        nvgFill(vg)
    end

    nvgFontSize(vg, 20)
    nvgTextAlign(vg, NVG_ALIGN_LEFT + NVG_ALIGN_MIDDLE)
    -- Outline
    nvgFillColor(vg, nvgRGBA(85, 62, 22, 200))
    for _, off in ipairs({{-0.8,0},{0.8,0},{0,-0.8},{0,0.8}}) do
        nvgText(vg, barX + 24 + off[1], goldY + off[2], "2,450", nil)
    end
    -- Shadow
    nvgFillColor(vg, nvgRGBA(0, 0, 0, 50))
    nvgText(vg, barX + 25, goldY + 1, "2,450", nil)
    -- Gold-colored fill
    nvgFillColor(vg, nvgRGBA(C.gold[1], C.gold[2], C.gold[3], 255))
    nvgText(vg, barX + 24, goldY, "2,450", nil)
    -- Top highlight pass
    nvgFillColor(vg, nvgRGBA(255, 255, 220, 50))
    nvgText(vg, barX + 24, goldY - 0.6, "2,450", nil)

    -- Ornamental divider before equipment (curly flourish)
    local eqDivY = goldY + 16
    local eqDivCx = p.x + p.w / 2
    local eqDivW = p.w * 0.50
    -- Left flourish
    nvgBeginPath(vg)
    nvgMoveTo(vg, eqDivCx - 5, eqDivY)
    nvgBezierTo(vg, eqDivCx - eqDivW * 0.3, eqDivY - 3, eqDivCx - eqDivW * 0.4, eqDivY + 4, eqDivCx - eqDivW / 2, eqDivY)
    nvgStrokeWidth(vg, 1.0)
    nvgStrokeColor(vg, nvgRGBA(C.parchDark[1], C.parchDark[2], C.parchDark[3], 120))
    nvgStroke(vg)
    -- Right flourish
    nvgBeginPath(vg)
    nvgMoveTo(vg, eqDivCx + 5, eqDivY)
    nvgBezierTo(vg, eqDivCx + eqDivW * 0.3, eqDivY - 3, eqDivCx + eqDivW * 0.4, eqDivY + 4, eqDivCx + eqDivW / 2, eqDivY)
    nvgStrokeWidth(vg, 1.0)
    nvgStrokeColor(vg, nvgRGBA(C.parchDark[1], C.parchDark[2], C.parchDark[3], 120))
    nvgStroke(vg)
    -- Center dot
    nvgBeginPath(vg)
    nvgCircle(vg, eqDivCx, eqDivY, 2.0)
    nvgFillColor(vg, nvgRGBA(C.gold[1], C.gold[2], C.gold[3], 160))
    nvgFill(vg)

    -- Equipment section
    local equipY = goldY + 28
    drawEquipSlots(p.x, equipY, p.w)

    -- Corner decorations (basic)
    local cd = 8
    drawCornerDecor(p.x - 4, p.y - 4, cd, 0)
    drawCornerDecor(p.x + p.w + 4, p.y - 4, cd, math.pi / 2)
    drawCornerDecor(p.x + p.w + 4, p.y + p.h + 4, cd, math.pi)
    drawCornerDecor(p.x - 4, p.y + p.h + 4, cd, -math.pi / 2)

    -- Corner vine filigree (complex bezier ornaments at each corner)
    local vineLen = 28
    local vineAlpha = 100
    local vineC = {C.gold[1], C.gold[2], C.gold[3]}
    -- Helper: draw a vine curl from corner inward
    for ci = 1, 4 do
        nvgSave(vg)
        local cx0, cy0
        if ci == 1 then cx0, cy0 = p.x + 8, p.y + 8
        elseif ci == 2 then cx0, cy0 = p.x + p.w - 8, p.y + 8
        elseif ci == 3 then cx0, cy0 = p.x + p.w - 8, p.y + p.h - 8
        else cx0, cy0 = p.x + 8, p.y + p.h - 8
        end
        local dx = (ci == 1 or ci == 4) and 1 or -1
        local dy = (ci == 1 or ci == 2) and 1 or -1
        -- Main vine stroke (bezier curve)
        nvgBeginPath(vg)
        nvgMoveTo(vg, cx0, cy0)
        nvgBezierTo(vg, cx0 + dx * vineLen * 0.5, cy0,
                        cx0 + dx * vineLen * 0.8, cy0 + dy * vineLen * 0.3,
                        cx0 + dx * vineLen, cy0 + dy * vineLen * 0.6)
        nvgStrokeWidth(vg, 1.5)
        nvgStrokeColor(vg, nvgRGBA(vineC[1], vineC[2], vineC[3], vineAlpha))
        nvgStroke(vg)
        -- Vertical vine stroke
        nvgBeginPath(vg)
        nvgMoveTo(vg, cx0, cy0)
        nvgBezierTo(vg, cx0, cy0 + dy * vineLen * 0.5,
                        cx0 + dx * vineLen * 0.3, cy0 + dy * vineLen * 0.8,
                        cx0 + dx * vineLen * 0.6, cy0 + dy * vineLen)
        nvgStrokeWidth(vg, 1.5)
        nvgStrokeColor(vg, nvgRGBA(vineC[1], vineC[2], vineC[3], vineAlpha))
        nvgStroke(vg)
        -- Small leaf/dot at vine tip
        nvgBeginPath(vg)
        nvgCircle(vg, cx0 + dx * vineLen, cy0 + dy * vineLen * 0.6, 2.0)
        nvgFillColor(vg, nvgRGBA(vineC[1], vineC[2], vineC[3], vineAlpha + 30))
        nvgFill(vg)
        nvgBeginPath(vg)
        nvgCircle(vg, cx0 + dx * vineLen * 0.6, cy0 + dy * vineLen, 2.0)
        nvgFillColor(vg, nvgRGBA(vineC[1], vineC[2], vineC[3], vineAlpha + 30))
        nvgFill(vg)
        -- Inner curl (smaller bezier)
        nvgBeginPath(vg)
        nvgMoveTo(vg, cx0 + dx * 5, cy0 + dy * 5)
        nvgBezierTo(vg, cx0 + dx * 14, cy0 + dy * 3,
                        cx0 + dx * 16, cy0 + dy * 12,
                        cx0 + dx * 10, cy0 + dy * 16)
        nvgStrokeWidth(vg, 1.0)
        nvgStrokeColor(vg, nvgRGBA(vineC[1], vineC[2], vineC[3], vineAlpha - 20))
        nvgStroke(vg)
        nvgRestore(vg)
    end

    -- Thin gold inner border (luxury inset line)
    nvgBeginPath(vg)
    nvgRoundedRect(vg, p.x + 4, p.y + 4, p.w - 8, p.h - 8, 9)
    nvgStrokeWidth(vg, 0.8)
    nvgStrokeColor(vg, nvgRGBA(C.gold[1], C.gold[2], C.gold[3], 55))
    nvgStroke(vg)

    -- Gold nails (match inventory panel)
    drawGoldNail(p.x + 6, p.y + 6, 3)
    drawGoldNail(p.x + p.w - 6, p.y + 6, 3)
    drawGoldNail(p.x + 6, p.y + p.h - 6, 3)
    drawGoldNail(p.x + p.w - 6, p.y + p.h - 6, 3)
end

drawCharAvatar = function(cx, cy, size)
    local r = size / 2
    -- Outer decorative ring (wider, golden)
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy, r + 7)
    nvgStrokeWidth(vg, 2.0)
    nvgStrokeColor(vg, nvgRGBA(C.gold[1], C.gold[2], C.gold[3], 100))
    nvgStroke(vg)
    -- Background ring (main frame)
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy, r + 4)
    local ringGrad = nvgLinearGradient(vg, cx, cy - r - 4, cx, cy + r + 4,
        nvgRGBA(C.wood[1] + 20, C.wood[2] + 15, C.wood[3], 230),
        nvgRGBA(C.wood[1] - 15, C.wood[2] - 15, C.wood[3] - 10, 230))
    nvgFillPaint(vg, ringGrad)
    nvgFill(vg)
    nvgStrokeWidth(vg, 2.5)
    nvgStrokeColor(vg, nvgRGBA(C.outline[1], C.outline[2], C.outline[3], 220))
    nvgStroke(vg)
    -- 4 cardinal gem dots on outer ring
    local gemR = 3.0
    for gi, gAngle in ipairs({0, math.pi/2, math.pi, math.pi*1.5}) do
        local gx = cx + math.cos(gAngle) * (r + 5.5)
        local gy = cy + math.sin(gAngle) * (r + 5.5)
        nvgBeginPath(vg)
        nvgCircle(vg, gx, gy, gemR)
        nvgFillColor(vg, nvgRGBA(C.gold[1], C.gold[2], C.gold[3], 220))
        nvgFill(vg)
        nvgStrokeWidth(vg, 1.0)
        nvgStrokeColor(vg, nvgRGBA(C.outline[1], C.outline[2], C.outline[3], 160))
        nvgStroke(vg)
        -- Gem highlight
        nvgBeginPath(vg)
        nvgCircle(vg, gx - 0.6, gy - 0.8, gemR * 0.4)
        nvgFillColor(vg, nvgRGBA(255, 255, 255, 120))
        nvgFill(vg)
    end
    -- Face base
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy, r)
    nvgFillColor(vg, nvgRGBA(255, 222, 188, 255))
    nvgFill(vg)
    -- Face cel shadow (bottom half)
    nvgSave(vg)
    nvgIntersectScissor(vg, cx - r, cy + r * 0.08, r * 2, r)
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy, r)
    nvgFillColor(vg, nvgRGBA(238, 198, 158, 255))
    nvgFill(vg)
    nvgRestore(vg)
    -- Hair (helmet shape)
    nvgBeginPath(vg)
    nvgArc(vg, cx, cy - r * 0.08, r + 2, -math.pi, 0, NVG_CW)
    nvgLineTo(vg, cx + r + 2, cy + r * 0.18)
    nvgLineTo(vg, cx + r * 0.72, cy - r * 0.12)
    nvgLineTo(vg, cx - r * 0.72, cy - r * 0.12)
    nvgLineTo(vg, cx - r - 2, cy + r * 0.18)
    nvgClosePath(vg)
    nvgFillColor(vg, nvgRGBA(82, 68, 148, 255))
    nvgFill(vg)
    -- Hair cel shadow (right half)
    nvgSave(vg)
    nvgIntersectScissor(vg, cx, cy - r * 2, r * 2, r * 4)
    nvgBeginPath(vg)
    nvgArc(vg, cx, cy - r * 0.08, r + 2, -math.pi, 0, NVG_CW)
    nvgLineTo(vg, cx + r + 2, cy + r * 0.18)
    nvgLineTo(vg, cx + r * 0.72, cy - r * 0.12)
    nvgLineTo(vg, cx - r * 0.72, cy - r * 0.12)
    nvgLineTo(vg, cx - r - 2, cy + r * 0.18)
    nvgClosePath(vg)
    nvgFillColor(vg, nvgRGBA(62, 48, 118, 255))
    nvgFill(vg)
    nvgRestore(vg)
    -- Hair shine highlight (left arc)
    nvgBeginPath(vg)
    nvgArc(vg, cx - r * 0.28, cy - r * 0.38, r * 0.22, -math.pi * 0.8, -math.pi * 0.3, NVG_CW)
    nvgStrokeWidth(vg, 2.5)
    nvgStrokeColor(vg, nvgRGBA(255, 255, 255, 48))
    nvgStroke(vg)
    -- Eyebrows
    for _, sx in ipairs({ -1, 1 }) do
        nvgBeginPath(vg)
        nvgMoveTo(vg, cx + sx * (r * 0.18), cy - r * 0.12)
        nvgLineTo(vg, cx + sx * (r * 0.42), cy - r * 0.16)
        nvgStrokeWidth(vg, 2.2)
        nvgStrokeColor(vg, nvgRGBA(52, 38, 108, 240))
        nvgStroke(vg)
    end
    -- Eyes
    local eyeY = cy + r * 0.05
    local eyeSp = r * 0.32
    for _, sx in ipairs({ -1, 1 }) do
        -- White
        nvgBeginPath(vg)
        nvgEllipse(vg, cx + sx * eyeSp, eyeY, r * 0.15, r * 0.18)
        nvgFillColor(vg, nvgRGBA(255, 255, 255, 255))
        nvgFill(vg)
        -- Iris (larger, more detail)
        nvgBeginPath(vg)
        nvgEllipse(vg, cx + sx * eyeSp, eyeY + 1, r * 0.11, r * 0.15)
        nvgFillColor(vg, nvgRGBA(72, 108, 188, 255))
        nvgFill(vg)
        -- Iris darker ring
        nvgBeginPath(vg)
        nvgEllipse(vg, cx + sx * eyeSp, eyeY + 1, r * 0.11, r * 0.15)
        nvgStrokeWidth(vg, 1.2)
        nvgStrokeColor(vg, nvgRGBA(42, 68, 148, 180))
        nvgStroke(vg)
        -- Pupil
        nvgBeginPath(vg)
        nvgCircle(vg, cx + sx * eyeSp, eyeY + 2, r * 0.055)
        nvgFillColor(vg, nvgRGBA(C.outline[1], C.outline[2], C.outline[3], 255))
        nvgFill(vg)
        -- Primary highlight
        nvgBeginPath(vg)
        nvgCircle(vg, cx + sx * eyeSp + 2, eyeY - 2, r * 0.045)
        nvgFillColor(vg, nvgRGBA(255, 255, 255, 240))
        nvgFill(vg)
        -- Secondary highlight (smaller, bottom-right)
        nvgBeginPath(vg)
        nvgCircle(vg, cx + sx * eyeSp - 1, eyeY + 4, r * 0.025)
        nvgFillColor(vg, nvgRGBA(255, 255, 255, 160))
        nvgFill(vg)
    end
    -- Nose hint (tiny shadow)
    nvgBeginPath(vg)
    nvgEllipse(vg, cx, cy + r * 0.16, r * 0.03, r * 0.02)
    nvgFillColor(vg, nvgRGBA(218, 178, 148, 180))
    nvgFill(vg)
    -- Mouth
    nvgBeginPath(vg)
    nvgArc(vg, cx, cy + r * 0.3, r * 0.16, 0.2, math.pi - 0.2, NVG_CW)
    nvgStrokeWidth(vg, 2)
    nvgStrokeColor(vg, nvgRGBA(C.outline[1], C.outline[2], C.outline[3], 200))
    nvgStroke(vg)
    -- Blush
    for _, sx in ipairs({ -1, 1 }) do
        nvgBeginPath(vg)
        nvgEllipse(vg, cx + sx * r * 0.42, cy + r * 0.22, r * 0.10, r * 0.06)
        nvgFillColor(vg, nvgRGBA(255, 155, 155, 65))
        nvgFill(vg)
    end
    -- Neck hint (visible below face)
    nvgBeginPath(vg)
    nvgRect(vg, cx - r * 0.15, cy + r * 0.88, r * 0.30, r * 0.18)
    nvgFillColor(vg, nvgRGBA(248, 212, 178, 255))
    nvgFill(vg)
    -- Collar (simple V-neck)
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx - r * 0.35, cy + r * 0.92)
    nvgLineTo(vg, cx, cy + r * 1.08)
    nvgLineTo(vg, cx + r * 0.35, cy + r * 0.92)
    nvgStrokeWidth(vg, 2)
    nvgStrokeColor(vg, nvgRGBA(82, 68, 148, 200))
    nvgStroke(vg)
    -- Face outline (thick)
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy, r)
    nvgStrokeWidth(vg, 3)
    nvgStrokeColor(vg, nvgRGBA(C.outline[1], C.outline[2], C.outline[3], 255))
    nvgStroke(vg)
end

drawStatBar = function(x, y, w, h, pct, col, colDk, label, valText)
    local cr = h / 2
    -- Background
    nvgBeginPath(vg)
    nvgRoundedRect(vg, x, y, w, h, cr)
    nvgFillColor(vg, nvgRGBA(38, 28, 48, 210))
    nvgFill(vg)

    -- Low-HP pulse effect (red pulsing overlay when HP < 20%)
    local isLowHP = (label == "HP" and pct < 0.20)
    if isLowHP then
        local pulse = 0.4 + 0.6 * math.abs(math.sin(globalTime * 4.0))
        local pulseA = math.floor(45 * pulse)
        nvgBeginPath(vg)
        nvgRoundedRect(vg, x, y, w, h, cr)
        nvgFillColor(vg, nvgRGBA(230, 40, 40, pulseA))
        nvgFill(vg)
    end

    -- Fill
    local fw = math.max(h, w * pct)
    nvgBeginPath(vg)
    nvgRoundedRect(vg, x, y, fw, h, cr)
    if isLowHP then
        -- Pulsing red tint on the fill bar
        local rPulse = 0.7 + 0.3 * math.sin(globalTime * 4.0)
        local r = math.floor(col[1] * (1 - rPulse * 0.3) + 230 * rPulse * 0.3)
        nvgFillColor(vg, nvgRGBA(r, col[2], col[3], 255))
    else
        nvgFillColor(vg, nvgRGBA(col[1], col[2], col[3], 255))
    end
    nvgFill(vg)
    -- Cel shadow (bottom 50%)
    nvgSave(vg)
    nvgIntersectScissor(vg, x, y + h * 0.5, fw, h * 0.5)
    nvgBeginPath(vg)
    nvgRoundedRect(vg, x, y, fw, h, cr)
    nvgFillColor(vg, nvgRGBA(colDk[1], colDk[2], colDk[3], 130))
    nvgFill(vg)
    nvgRestore(vg)
    -- Top highlight strip
    nvgSave(vg)
    nvgIntersectScissor(vg, x, y, fw, h * 0.30)
    nvgBeginPath(vg)
    nvgRoundedRect(vg, x, y, fw, h, cr)
    nvgFillColor(vg, nvgRGBA(255, 255, 255, 55))
    nvgFill(vg)
    nvgRestore(vg)

    -- 10% segment divider tick marks
    nvgSave(vg)
    nvgIntersectScissor(vg, x + cr, y, w - cr * 2, h)  -- clip within bar (avoid rounded ends)
    for seg = 1, 9 do
        local segX = x + w * seg * 0.1
        nvgBeginPath(vg)
        nvgMoveTo(vg, segX, y + 2)
        nvgLineTo(vg, segX, y + h - 2)
        nvgStrokeWidth(vg, 0.6)
        local segInFill = (seg * 0.1 <= pct)
        if segInFill then
            nvgStrokeColor(vg, nvgRGBA(0, 0, 0, 30))
        else
            nvgStrokeColor(vg, nvgRGBA(255, 255, 255, 18))
        end
        nvgStroke(vg)
    end
    nvgRestore(vg)

    -- Inner emboss lines (carved depth within fill bar)
    if pct > 0.05 then
        nvgSave(vg)
        nvgIntersectScissor(vg, x + cr * 0.5, y, fw - cr, h)
        -- Top inner highlight line
        nvgBeginPath(vg)
        nvgMoveTo(vg, x + cr, y + 2)
        nvgLineTo(vg, x + fw - 1, y + 2)
        nvgStrokeWidth(vg, 0.7)
        nvgStrokeColor(vg, nvgRGBA(255, 255, 255, 40))
        nvgStroke(vg)
        -- Bottom inner shadow line
        nvgBeginPath(vg)
        nvgMoveTo(vg, x + cr, y + h - 2)
        nvgLineTo(vg, x + fw - 1, y + h - 2)
        nvgStrokeWidth(vg, 0.7)
        nvgStrokeColor(vg, nvgRGBA(0, 0, 0, 50))
        nvgStroke(vg)
        nvgRestore(vg)
    end

    -- Outline
    nvgBeginPath(vg)
    nvgRoundedRect(vg, x, y, w, h, cr)
    nvgStrokeWidth(vg, 2.5)
    nvgStrokeColor(vg, nvgRGBA(C.outline[1], C.outline[2], C.outline[3], 215))
    nvgStroke(vg)
    -- Shimmer sweep animation (traveling bright highlight across fill)
    if pct > 0.05 then
        local shimmerT = math.fmod(globalTime * 0.4, 1.0)  -- 0→1 cycle every 2.5s
        local shimmerX = x + fw * shimmerT
        local shimmerW = fw * 0.18
        nvgSave(vg)
        nvgIntersectScissor(vg, x, y, fw, h)
        nvgBeginPath(vg)
        nvgRect(vg, shimmerX - shimmerW / 2, y, shimmerW, h)
        local shimGrad = nvgLinearGradient(vg, shimmerX - shimmerW / 2, y, shimmerX + shimmerW / 2, y,
            nvgRGBA(255, 255, 255, 0), nvgRGBA(255, 255, 255, 55))
        nvgFillPaint(vg, shimGrad)
        nvgFill(vg)
        nvgRestore(vg)
    end

    -- Label text (outline + gradient fill)
    nvgFontFaceId(vg, fontNormal)
    nvgFontSize(vg, math.max(14, h - 2))
    nvgTextAlign(vg, NVG_ALIGN_LEFT + NVG_ALIGN_MIDDLE)
    local lx, ly = x + 8, y + h / 2
    -- Dark outline (4-dir)
    nvgFillColor(vg, nvgRGBA(0, 0, 0, 180))
    for _, off in ipairs({{-1,0},{1,0},{0,-1},{0,1}}) do
        nvgText(vg, lx + off[1], ly + off[2], label, nil)
    end
    -- Drop shadow
    nvgFillColor(vg, nvgRGBA(0, 0, 0, 100))
    nvgText(vg, lx + 1, ly + 1, label, nil)
    -- Gradient fill (white top → light gold bottom)
    local lblGrad = nvgLinearGradient(vg, lx, y + 1, lx, y + h - 1,
        nvgRGBA(255, 255, 255, 255), nvgRGBA(255, 228, 160, 255))
    nvgFillPaint(vg, lblGrad)
    nvgText(vg, lx, ly, label, nil)
    -- Value text (outline + bright + colored glow)
    nvgFontSize(vg, math.max(13, h - 4))
    nvgTextAlign(vg, NVG_ALIGN_RIGHT + NVG_ALIGN_MIDDLE)
    local vx, vy = x + w - 7, y + h / 2
    -- Soft colored glow behind text (bar color, blurred via multiple offset draws)
    nvgFillColor(vg, nvgRGBA(col[1], col[2], col[3], 50))
    for _, off in ipairs({{-2,0},{2,0},{0,-2},{0,2},{-1,-1},{1,-1},{-1,1},{1,1}}) do
        nvgText(vg, vx + off[1], vy + off[2], valText, nil)
    end
    -- Dark outline (4-dir)
    nvgFillColor(vg, nvgRGBA(0, 0, 0, 160))
    for _, off in ipairs({{-1,0},{1,0},{0,-1},{0,1}}) do
        nvgText(vg, vx + off[1], vy + off[2], valText, nil)
    end
    nvgFillColor(vg, nvgRGBA(255, 255, 255, 250))
    nvgText(vg, vx, vy, valText, nil)
end

-- ============================================================================
-- Equipment Slots (inside Character Panel)
-- ============================================================================

drawEquipSlots = function(panelX, startY, panelW)
    local pad = 18
    local slotCount = #EQUIP_SLOTS
    local availW = panelW - pad * 2
    local slotSize = math.min(48, (availW - (slotCount - 1) * 8) / slotCount)
    local slotGap = math.max(6, (availW - slotCount * slotSize) / (slotCount - 1))
    local sx = panelX + (panelW - (slotCount * slotSize + (slotCount - 1) * slotGap)) / 2

    -- Section divider
    nvgBeginPath(vg)
    local lineW = panelW * 0.60
    nvgMoveTo(vg, panelX + (panelW - lineW) / 2, startY - 4)
    nvgLineTo(vg, panelX + (panelW + lineW) / 2, startY - 4)
    nvgStrokeWidth(vg, 1.2)
    nvgStrokeColor(vg, nvgRGBA(C.parchDark[1], C.parchDark[2], C.parchDark[3], 140))
    nvgStroke(vg)

    -- "装备" label
    nvgFontFaceId(vg, fontNormal)
    nvgFontSize(vg, 14)
    nvgTextAlign(vg, NVG_ALIGN_CENTER + NVG_ALIGN_TOP)
    nvgFillColor(vg, nvgRGBA(C.textDark[1], C.textDark[2], C.textDark[3], 140))
    nvgText(vg, panelX + panelW / 2, startY + 1, "— 装 备 —", nil)

    local slotY = startY + 22
    for i, eq in ipairs(EQUIP_SLOTS) do
        local x = sx + (i - 1) * (slotSize + slotGap)
        local cr = 6

        -- Slot bg
        nvgBeginPath(vg)
        nvgRoundedRect(vg, x, slotY, slotSize, slotSize, cr)
        nvgFillColor(vg, nvgRGBA(C.slotBg[1], C.slotBg[2], C.slotBg[3], 200))
        nvgFill(vg)

        -- Cel shadow bottom
        nvgSave(vg)
        nvgIntersectScissor(vg, x, slotY + slotSize * 0.6, slotSize, slotSize * 0.4)
        nvgBeginPath(vg)
        nvgRoundedRect(vg, x, slotY, slotSize, slotSize, cr)
        nvgFillColor(vg, nvgRGBA(0, 0, 0, 30))
        nvgFill(vg)
        nvgRestore(vg)

        -- Item icon
        if eq.item then
            local rarCol = RARITY_COLORS[eq.item.rarity] or C.common

            -- Breathing pulse glow (subtle pulsing aura behind equipped item)
            local pulse = 0.5 + math.sin(globalTime * 1.8 + i * 1.2) * 0.5
            local pulseA = math.floor(25 * pulse)
            local pulseG = nvgRadialGradient(vg, x + slotSize / 2, slotY + slotSize / 2,
                slotSize * 0.1, slotSize * 0.55,
                nvgRGBA(rarCol[1], rarCol[2], rarCol[3], pulseA),
                nvgRGBA(rarCol[1], rarCol[2], rarCol[3], 0))
            nvgBeginPath(vg)
            nvgRoundedRect(vg, x, slotY, slotSize, slotSize, cr)
            nvgFillPaint(vg, pulseG)
            nvgFill(vg)

            -- Breathing scale animation on equipped icon
            local breathScale = 1.0 + 0.04 * math.sin(globalTime * 2.2 + i * 1.5)
            local iconCx, iconCy = x + slotSize / 2, slotY + slotSize / 2
            nvgSave(vg)
            nvgTranslate(vg, iconCx, iconCy)
            nvgScale(vg, breathScale, breathScale)
            nvgTranslate(vg, -iconCx, -iconCy)
            drawItemIcon(eq.icon, iconCx, iconCy, slotSize * 0.40, rarCol)
            nvgRestore(vg)

            -- Rarity border
            nvgBeginPath(vg)
            nvgRoundedRect(vg, x, slotY, slotSize, slotSize, cr)
            nvgStrokeWidth(vg, 2)
            nvgStrokeColor(vg, nvgRGBA(rarCol[1], rarCol[2], rarCol[3], 200))
            nvgStroke(vg)

            -- Rotating corner highlight arcs (spinning gleam around border)
            local cx2 = x + slotSize / 2
            local cy2 = slotY + slotSize / 2
            local rotAngle = math.fmod(globalTime * 1.6 + i * 1.0, math.pi * 2)
            local arcR = slotSize * 0.55
            local arcLen = math.pi * 0.35  -- length of each highlight arc
            for a = 0, 3 do
                local baseA = rotAngle + a * math.pi / 2
                local ax1 = cx2 + math.cos(baseA) * arcR
                local ay1 = cy2 + math.sin(baseA) * arcR
                local ax2 = cx2 + math.cos(baseA + arcLen) * arcR
                local ay2 = cy2 + math.sin(baseA + arcLen) * arcR
                local arcGrad = nvgLinearGradient(vg, ax1, ay1, ax2, ay2,
                    nvgRGBA(255, 255, 255, 0),
                    nvgRGBA(rarCol[1], rarCol[2], rarCol[3], 120))
                nvgSave(vg)
                nvgIntersectScissor(vg, x - 1, slotY - 1, slotSize + 2, slotSize + 2)
                nvgBeginPath(vg)
                nvgRoundedRect(vg, x - 0.5, slotY - 0.5, slotSize + 1, slotSize + 1, cr + 0.5)
                nvgStrokeWidth(vg, 2.5)
                nvgStrokePaint(vg, arcGrad)
                nvgStroke(vg)
                nvgRestore(vg)
            end
        else
            nvgBeginPath(vg)
            nvgRoundedRect(vg, x, slotY, slotSize, slotSize, cr)
            nvgStrokeWidth(vg, 1.5)
            nvgStrokeColor(vg, nvgRGBA(C.slotBorder[1], C.slotBorder[2], C.slotBorder[3], 100))
            nvgStroke(vg)
        end

        -- Slot label underneath
        nvgFontSize(vg, 11)
        nvgTextAlign(vg, NVG_ALIGN_CENTER + NVG_ALIGN_TOP)
        nvgFillColor(vg, nvgRGBA(C.textDark[1], C.textDark[2], C.textDark[3], 130))
        nvgText(vg, x + slotSize / 2, slotY + slotSize + 3, eq.label, nil)
    end
end

-- ============================================================================
-- Inventory Panel (Right)
-- ============================================================================

drawInventoryPanel = function()
    local p = layout.inv
    drawWoodFrame(p.x, p.y, p.w, p.h, 12, 8)
    drawCelPanel(p.x, p.y, p.w, p.h, 12, C.invBg, C.invBgDark, C.outline, 0)

    -- Title ribbon banner (matching character panel style)
    local titleCx = p.x + p.w / 2
    local titleCy = p.y + p.titleH / 2
    drawRibbonBanner(titleCx, titleCy, p.w * 0.88, 34, "🎒 背 包")

    -- Ornamental separator line (double line with diamond center)
    local sepY = p.y + p.titleH
    local sepL = p.x + 14
    local sepR = p.x + p.w - 14
    local sepMid = p.x + p.w / 2
    -- Top line
    nvgBeginPath(vg)
    nvgMoveTo(vg, sepL, sepY - 1)
    nvgLineTo(vg, sepR, sepY - 1)
    nvgStrokeWidth(vg, 1.2)
    nvgStrokeColor(vg, nvgRGBA(C.dialogGold[1], C.dialogGold[2], C.dialogGold[3], 100))
    nvgStroke(vg)
    -- Bottom line
    nvgBeginPath(vg)
    nvgMoveTo(vg, sepL, sepY + 1.5)
    nvgLineTo(vg, sepR, sepY + 1.5)
    nvgStrokeWidth(vg, 1.2)
    nvgStrokeColor(vg, nvgRGBA(C.slotBorder[1], C.slotBorder[2], C.slotBorder[3], 100))
    nvgStroke(vg)
    -- Center diamond
    nvgBeginPath(vg)
    nvgMoveTo(vg, sepMid, sepY - 4)
    nvgLineTo(vg, sepMid + 4, sepY)
    nvgLineTo(vg, sepMid, sepY + 4)
    nvgLineTo(vg, sepMid - 4, sepY)
    nvgClosePath(vg)
    nvgFillColor(vg, nvgRGBA(C.dialogGold[1], C.dialogGold[2], C.dialogGold[3], 180))
    nvgFill(vg)

    -- Item count
    nvgFontSize(vg, 15)
    nvgTextAlign(vg, NVG_ALIGN_RIGHT + NVG_ALIGN_MIDDLE)
    nvgFillColor(vg, nvgRGBA(C.textLight[1], C.textLight[2], C.textLight[3], 150))
    local itemCount = 0
    for _, it in ipairs(ITEMS) do if it then itemCount = itemCount + 1 end end
    nvgText(vg, p.x + p.w - 14, p.y + p.titleH / 2, itemCount .. "/20", nil)

    -- Capacity micro-bar (thin visual indicator under count text)
    local capBarW = 52
    local capBarH = 3
    local capBarX = p.x + p.w - 14 - capBarW
    local capBarY = p.y + p.titleH / 2 + 10
    local capPct = itemCount / 20
    local capCr = capBarH / 2
    -- Background
    nvgBeginPath(vg)
    nvgRoundedRect(vg, capBarX, capBarY, capBarW, capBarH, capCr)
    nvgFillColor(vg, nvgRGBA(0, 0, 0, 60))
    nvgFill(vg)
    -- Fill (green→yellow→red based on capacity)
    local capFillW = math.max(capBarH, capBarW * capPct)
    local capR = math.floor(255 * math.min(1, capPct * 2 - 0.6))
    local capG = math.floor(255 * math.min(1, (1 - capPct) * 2))
    nvgBeginPath(vg)
    nvgRoundedRect(vg, capBarX, capBarY, capFillW, capBarH, capCr)
    nvgFillColor(vg, nvgRGBA(math.max(0, capR), math.max(0, capG), 80, 180))
    nvgFill(vg)
    -- Outline
    nvgBeginPath(vg)
    nvgRoundedRect(vg, capBarX, capBarY, capBarW, capBarH, capCr)
    nvgStrokeWidth(vg, 0.6)
    nvgStrokeColor(vg, nvgRGBA(255, 255, 255, 30))
    nvgStroke(vg)

    -- Inner vignette (dark edges, brighter center)
    local vigG = nvgBoxGradient(vg, p.x + 8, p.y + p.titleH + 4, p.w - 16, p.h - p.titleH - 8, 12, p.w * 0.4,
        nvgRGBA(0, 0, 0, 0), nvgRGBA(0, 0, 0, 38))
    nvgBeginPath(vg)
    nvgRoundedRect(vg, p.x + 2, p.y + p.titleH + 2, p.w - 4, p.h - p.titleH - 4, 10)
    nvgFillPaint(vg, vigG)
    nvgFill(vg)

    -- Slots grid
    slotRects = {}
    local startX = p.x + p.padding
    local startY = p.y + p.titleH + p.padding
    for row = 0, p.rows - 1 do
        for col = 0, p.cols - 1 do
            local idx = row * p.cols + col + 1
            local sx = startX + col * (p.slotSize + p.slotGap)
            local sy = startY + row * (p.slotSize + p.slotGap)
            slotRects[idx] = { x = sx, y = sy, w = p.slotSize, h = p.slotSize }
            drawItemSlot(idx, sx, sy, p.slotSize)
        end
    end

    -- Bottom flourish divider (below grid, decorative end-cap)
    local gridBottomY = startY + p.rows * (p.slotSize + p.slotGap) - p.slotGap + 8
    local flCx = p.x + p.w / 2
    local flW = p.w * 0.45
    -- Center horizontal line
    nvgBeginPath(vg)
    nvgMoveTo(vg, flCx - flW / 2, gridBottomY)
    nvgLineTo(vg, flCx + flW / 2, gridBottomY)
    nvgStrokeWidth(vg, 0.8)
    nvgStrokeColor(vg, nvgRGBA(C.gold[1], C.gold[2], C.gold[3], 70))
    nvgStroke(vg)
    -- Left curl
    nvgBeginPath(vg)
    nvgMoveTo(vg, flCx - flW / 2, gridBottomY)
    nvgBezierTo(vg, flCx - flW / 2 - 8, gridBottomY - 3, flCx - flW / 2 - 10, gridBottomY + 5, flCx - flW / 2 - 4, gridBottomY + 3)
    nvgStrokeWidth(vg, 0.8)
    nvgStrokeColor(vg, nvgRGBA(C.gold[1], C.gold[2], C.gold[3], 60))
    nvgStroke(vg)
    -- Right curl
    nvgBeginPath(vg)
    nvgMoveTo(vg, flCx + flW / 2, gridBottomY)
    nvgBezierTo(vg, flCx + flW / 2 + 8, gridBottomY - 3, flCx + flW / 2 + 10, gridBottomY + 5, flCx + flW / 2 + 4, gridBottomY + 3)
    nvgStrokeWidth(vg, 0.8)
    nvgStrokeColor(vg, nvgRGBA(C.gold[1], C.gold[2], C.gold[3], 60))
    nvgStroke(vg)
    -- Center small diamond
    nvgBeginPath(vg)
    nvgMoveTo(vg, flCx, gridBottomY - 3)
    nvgLineTo(vg, flCx + 3, gridBottomY)
    nvgLineTo(vg, flCx, gridBottomY + 3)
    nvgLineTo(vg, flCx - 3, gridBottomY)
    nvgClosePath(vg)
    nvgFillColor(vg, nvgRGBA(C.gold[1], C.gold[2], C.gold[3], 100))
    nvgFill(vg)

    -- Corner decorations
    local cd = 8
    drawCornerDecor(p.x - 4, p.y - 4, cd, 0)
    drawCornerDecor(p.x + p.w + 4, p.y - 4, cd, math.pi / 2)
    drawCornerDecor(p.x + p.w + 4, p.y + p.h + 4, cd, math.pi)
    drawCornerDecor(p.x - 4, p.y + p.h + 4, cd, -math.pi / 2)

    -- Corner vine filigree (matching character panel)
    local vineLen = 28
    local vineAlpha = 90
    local vineC = {C.gold[1], C.gold[2], C.gold[3]}
    for ci = 1, 4 do
        nvgSave(vg)
        local cx0, cy0
        if ci == 1 then cx0, cy0 = p.x + 8, p.y + 8
        elseif ci == 2 then cx0, cy0 = p.x + p.w - 8, p.y + 8
        elseif ci == 3 then cx0, cy0 = p.x + p.w - 8, p.y + p.h - 8
        else cx0, cy0 = p.x + 8, p.y + p.h - 8
        end
        local dx = (ci == 1 or ci == 4) and 1 or -1
        local dy = (ci == 1 or ci == 2) and 1 or -1
        nvgBeginPath(vg)
        nvgMoveTo(vg, cx0, cy0)
        nvgBezierTo(vg, cx0 + dx * vineLen * 0.5, cy0,
                        cx0 + dx * vineLen * 0.8, cy0 + dy * vineLen * 0.3,
                        cx0 + dx * vineLen, cy0 + dy * vineLen * 0.6)
        nvgStrokeWidth(vg, 1.5)
        nvgStrokeColor(vg, nvgRGBA(vineC[1], vineC[2], vineC[3], vineAlpha))
        nvgStroke(vg)
        nvgBeginPath(vg)
        nvgMoveTo(vg, cx0, cy0)
        nvgBezierTo(vg, cx0, cy0 + dy * vineLen * 0.5,
                        cx0 + dx * vineLen * 0.3, cy0 + dy * vineLen * 0.8,
                        cx0 + dx * vineLen * 0.6, cy0 + dy * vineLen)
        nvgStrokeWidth(vg, 1.5)
        nvgStrokeColor(vg, nvgRGBA(vineC[1], vineC[2], vineC[3], vineAlpha))
        nvgStroke(vg)
        nvgBeginPath(vg)
        nvgCircle(vg, cx0 + dx * vineLen, cy0 + dy * vineLen * 0.6, 2.0)
        nvgFillColor(vg, nvgRGBA(vineC[1], vineC[2], vineC[3], vineAlpha + 30))
        nvgFill(vg)
        nvgBeginPath(vg)
        nvgCircle(vg, cx0 + dx * vineLen * 0.6, cy0 + dy * vineLen, 2.0)
        nvgFillColor(vg, nvgRGBA(vineC[1], vineC[2], vineC[3], vineAlpha + 30))
        nvgFill(vg)
        nvgRestore(vg)
    end

    -- Gold inner border (matching character panel)
    nvgBeginPath(vg)
    nvgRoundedRect(vg, p.x + 4, p.y + 4, p.w - 8, p.h - 8, 9)
    nvgStrokeWidth(vg, 0.8)
    nvgStrokeColor(vg, nvgRGBA(C.gold[1], C.gold[2], C.gold[3], 45))
    nvgStroke(vg)

    -- Gold nails on frame
    drawGoldNail(p.x + 6, p.y + 6, 3.5)
    drawGoldNail(p.x + p.w - 6, p.y + 6, 3.5)
    drawGoldNail(p.x + 6, p.y + p.h - 6, 3.5)
    drawGoldNail(p.x + p.w - 6, p.y + p.h - 6, 3.5)
end

drawItemSlot = function(idx, x, y, size)
    local cr = 6
    local item = ITEMS[idx]
    local isSel = (idx == selectedSlot)
    local isHov = (idx == hoveredSlot)

    -- Slot background
    nvgBeginPath(vg)
    nvgRoundedRect(vg, x, y, size, size, cr)
    if item then
        nvgFillColor(vg, nvgRGBA(C.slotBg[1], C.slotBg[2], C.slotBg[3], 255))
        nvgFill(vg)
        -- Rarity-tinted background gradient (subtle colored wash from bottom)
        if item.rarity ~= "common" then
            local rarCol = RARITY_COLORS[item.rarity] or C.common
            local rarTintG = nvgLinearGradient(vg, x, y + size, x, y,
                nvgRGBA(rarCol[1], rarCol[2], rarCol[3], 38),
                nvgRGBA(rarCol[1], rarCol[2], rarCol[3], 0))
            nvgBeginPath(vg)
            nvgRoundedRect(vg, x, y, size, size, cr)
            nvgFillPaint(vg, rarTintG)
            nvgFill(vg)
        end
    else
        -- Subtle radial gradient for empty slots (slightly brighter center)
        local emptyGrad = nvgRadialGradient(vg, x + size / 2, y + size / 2,
            size * 0.05, size * 0.55,
            nvgRGBA(C.slotEmpty[1] + 8, C.slotEmpty[2] + 8, C.slotEmpty[3] + 12, 155),
            nvgRGBA(C.slotEmpty[1], C.slotEmpty[2], C.slotEmpty[3], 130))
        nvgFillPaint(vg, emptyGrad)
        nvgFill(vg)
    end

    -- Cel shadow on slot (bottom 40%)
    if item then
        nvgSave(vg)
        nvgIntersectScissor(vg, x, y + size * 0.60, size, size * 0.40)
        nvgBeginPath(vg)
        nvgRoundedRect(vg, x, y, size, size, cr)
        nvgFillColor(vg, nvgRGBA(0, 0, 0, 32))
        nvgFill(vg)
        nvgRestore(vg)
    end

    -- Inner shadow (inset effect for depth)
    local inG = nvgBoxGradient(vg, x + 1, y + 1, size - 2, size - 2, cr, size * 0.35,
        nvgRGBA(0, 0, 0, 0), nvgRGBA(0, 0, 0, item and 55 or 28))
    nvgBeginPath(vg)
    nvgRoundedRect(vg, x, y, size, size, cr)
    nvgFillPaint(vg, inG)
    nvgFill(vg)

    -- Empty slot placeholder (diamond socket + corner dots)
    if not item then
        local ccx, ccy = x + size / 2, y + size / 2
        local ds = size * 0.16  -- diamond half-size
        -- Diamond outline (gem socket silhouette)
        nvgBeginPath(vg)
        nvgMoveTo(vg, ccx, ccy - ds)
        nvgLineTo(vg, ccx + ds, ccy)
        nvgLineTo(vg, ccx, ccy + ds)
        nvgLineTo(vg, ccx - ds, ccy)
        nvgClosePath(vg)
        nvgStrokeWidth(vg, 0.8)
        nvgStrokeColor(vg, nvgRGBA(255, 255, 255, 20))
        nvgStroke(vg)
        -- Center dot
        nvgBeginPath(vg)
        nvgCircle(vg, ccx, ccy, 1.2)
        nvgFillColor(vg, nvgRGBA(255, 255, 255, 16))
        nvgFill(vg)
        -- Corner dots (four corners of slot interior)
        local dotInset = size * 0.22
        for _, dp in ipairs({{-1,-1},{1,-1},{-1,1},{1,1}}) do
            nvgBeginPath(vg)
            nvgCircle(vg, ccx + dp[1] * dotInset, ccy + dp[2] * dotInset, 0.8)
            nvgFillColor(vg, nvgRGBA(255, 255, 255, 12))
            nvgFill(vg)
        end
    end

    -- Top edge highlight (subtle bevel)
    if item then
        nvgSave(vg)
        nvgIntersectScissor(vg, x + 2, y + 1, size - 4, size * 0.15)
        nvgBeginPath(vg)
        nvgRoundedRect(vg, x + 1, y + 1, size - 2, size - 2, cr)
        nvgStrokeWidth(vg, 1.2)
        nvgStrokeColor(vg, nvgRGBA(255, 255, 255, 28))
        nvgStroke(vg)
        nvgRestore(vg)
    end

    -- Selected glow
    if isSel and item then
        local pulse = 0.7 + math.sin(globalTime * 3.5) * 0.3
        local ga = math.floor(110 * pulse)
        local gp = nvgBoxGradient(vg, x - 3, y - 3, size + 6, size + 6, cr + 3, 10,
            nvgRGBA(C.slotSelect[1], C.slotSelect[2], C.slotSelect[3], ga),
            nvgRGBA(C.slotSelect[1], C.slotSelect[2], C.slotSelect[3], 0))
        nvgBeginPath(vg)
        nvgRect(vg, x - 14, y - 14, size + 28, size + 28)
        nvgRoundedRect(vg, x, y, size, size, cr)
        nvgPathWinding(vg, NVG_HOLE)
        nvgFillPaint(vg, gp)
        nvgFill(vg)
    end

    -- Hover highlight
    if isHov and not isSel then
        nvgBeginPath(vg)
        nvgRoundedRect(vg, x, y, size, size, cr)
        nvgFillColor(vg, nvgRGBA(C.slotHover[1], C.slotHover[2], C.slotHover[3], 35))
        nvgFill(vg)
    end

    -- Item icon with rarity glow
    if item then
        local rarCol = RARITY_COLORS[item.rarity] or C.common

        -- Micro ellipse shadow base under icon
        nvgBeginPath(vg)
        nvgEllipse(vg, x + size / 2, y + size * 0.82, size * 0.28, size * 0.06)
        nvgFillColor(vg, nvgRGBA(0, 0, 0, 40))
        nvgFill(vg)

        -- Rarity glow for rare+ items
        if item.rarity == "rare" or item.rarity == "epic" or item.rarity == "legendary" then
            local glowPulse = 0.5 + math.sin(globalTime * 2.2 + idx * 0.8) * 0.3
            local glowA = math.floor(55 * glowPulse)
            local gp = nvgRadialGradient(vg, x + size / 2, y + size / 2, size * 0.12, size * 0.48,
                nvgRGBA(rarCol[1], rarCol[2], rarCol[3], glowA),
                nvgRGBA(rarCol[1], rarCol[2], rarCol[3], 0))
            nvgBeginPath(vg)
            nvgRect(vg, x, y, size, size)
            nvgFillPaint(vg, gp)
            nvgFill(vg)
        end
        drawItemIcon(item.icon, x + size / 2, y + size / 2, size * 0.48, rarCol)

        -- Diagonal shine sweep for rare+ items
        if item.rarity == "rare" or item.rarity == "epic" or item.rarity == "legendary" then
            local period = 4.0
            local phase = (globalTime + idx * 0.6) % period
            local t = phase / period  -- 0~1
            if t < 0.3 then  -- sweep only during first 30% of cycle
                local sweep = t / 0.3  -- 0~1 during sweep
                local sweepX = x - size * 0.3 + sweep * size * 1.6
                nvgSave(vg)
                nvgIntersectScissor(vg, x + 1, y + 1, size - 2, size - 2)
                local shG = nvgLinearGradient(vg,
                    sweepX - size * 0.15, y,
                    sweepX + size * 0.15, y,
                    nvgRGBA(255, 255, 255, 0),
                    nvgRGBA(255, 255, 255, 38))
                nvgBeginPath(vg)
                -- Angled parallelogram
                nvgMoveTo(vg, sweepX - size * 0.08, y)
                nvgLineTo(vg, sweepX + size * 0.12, y)
                nvgLineTo(vg, sweepX - size * 0.02, y + size)
                nvgLineTo(vg, sweepX - size * 0.22, y + size)
                nvgClosePath(vg)
                nvgFillPaint(vg, shG)
                nvgFill(vg)
                nvgRestore(vg)
            end
        end
    end

    -- Rarity corner triangle (top-left colored triangle for rare+ items)
    if item and item.rarity ~= "common" then
        local rarCol = RARITY_COLORS[item.rarity] or C.common
        local triSize = size * 0.28
        nvgSave(vg)
        nvgIntersectScissor(vg, x, y, size, size)
        nvgBeginPath(vg)
        nvgMoveTo(vg, x, y)
        nvgLineTo(vg, x + triSize, y)
        nvgLineTo(vg, x, y + triSize)
        nvgClosePath(vg)
        nvgFillColor(vg, nvgRGBA(rarCol[1], rarCol[2], rarCol[3], 160))
        nvgFill(vg)
        -- Tiny star dot in corner
        nvgBeginPath(vg)
        nvgCircle(vg, x + triSize * 0.30, y + triSize * 0.30, 1.8)
        nvgFillColor(vg, nvgRGBA(255, 255, 255, 180))
        nvgFill(vg)
        nvgRestore(vg)
    end

    -- Border
    nvgBeginPath(vg)
    nvgRoundedRect(vg, x, y, size, size, cr)
    if item then
        local rarCol = RARITY_COLORS[item.rarity] or C.common
        nvgStrokeColor(vg, nvgRGBA(rarCol[1], rarCol[2], rarCol[3], isSel and 255 or 175))
        nvgStrokeWidth(vg, isSel and 3 or 2)
    else
        nvgStrokeColor(vg, nvgRGBA(C.slotBorder[1], C.slotBorder[2], C.slotBorder[3], 75))
        nvgStrokeWidth(vg, 1.5)
    end
    nvgStroke(vg)

    -- Rarity bottom accent strip (colored bar at bottom edge)
    if item and item.rarity ~= "common" then
        local rarCol = RARITY_COLORS[item.rarity] or C.common
        local stripH = 3.5
        nvgSave(vg)
        nvgIntersectScissor(vg, x + 2, y, size - 4, size)
        nvgBeginPath(vg)
        nvgRoundedRect(vg, x + 4, y + size - stripH - 2, size - 8, stripH, 1.5)
        local stripGrad = nvgLinearGradient(vg, x + 4, y + size - stripH - 2, x + size - 4, y + size - stripH - 2,
            nvgRGBA(rarCol[1], rarCol[2], rarCol[3], 0),
            nvgRGBA(rarCol[1], rarCol[2], rarCol[3], 180))
        nvgFillPaint(vg, stripGrad)
        nvgFill(vg)
        -- Center bright highlight on strip
        nvgBeginPath(vg)
        nvgRoundedRect(vg, x + size * 0.3, y + size - stripH - 1.5, size * 0.4, stripH - 1, 1)
        nvgFillColor(vg, nvgRGBA(255, 255, 255, 45))
        nvgFill(vg)
        nvgRestore(vg)
    end

    -- Quantity badge (bottom-right corner for stackable items)
    if item and item.qty and item.qty > 1 then
        local badgeR = 8
        local bx = x + size - badgeR + 1
        local by = y + size - badgeR + 1
        -- Badge shadow
        nvgBeginPath(vg)
        nvgCircle(vg, bx + 1, by + 1, badgeR)
        nvgFillColor(vg, nvgRGBA(0, 0, 0, 100))
        nvgFill(vg)
        -- Badge background (red)
        nvgBeginPath(vg)
        nvgCircle(vg, bx, by, badgeR)
        nvgFillColor(vg, nvgRGBA(210, 48, 48, 240))
        nvgFill(vg)
        -- Cel shadow bottom half
        nvgSave(vg)
        nvgIntersectScissor(vg, bx - badgeR, by, badgeR * 2, badgeR)
        nvgBeginPath(vg)
        nvgCircle(vg, bx, by, badgeR)
        nvgFillColor(vg, nvgRGBA(165, 28, 28, 100))
        nvgFill(vg)
        nvgRestore(vg)
        -- Badge outline
        nvgBeginPath(vg)
        nvgCircle(vg, bx, by, badgeR)
        nvgStrokeWidth(vg, 1.5)
        nvgStrokeColor(vg, nvgRGBA(C.outline[1], C.outline[2], C.outline[3], 200))
        nvgStroke(vg)
        -- Quantity number
        nvgFontFaceId(vg, fontNormal)
        nvgFontSize(vg, 12)
        nvgTextAlign(vg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
        nvgFillColor(vg, nvgRGBA(255, 255, 255, 250))
        nvgText(vg, bx, by, tostring(item.qty), nil)
    end

    -- Sparkle particles for rare+ items (tiny animated dots)
    if item and (item.rarity == "rare" or item.rarity == "epic" or item.rarity == "legendary") then
        local rarCol = RARITY_COLORS[item.rarity] or C.common
        local sparkCount = (item.rarity == "legendary") and 4 or (item.rarity == "epic") and 3 or 2
        nvgSave(vg)
        nvgIntersectScissor(vg, x, y, size, size)
        for sp = 1, sparkCount do
            local seed = idx * 7 + sp * 13
            local spSpeed = 1.8 + (seed % 5) * 0.4
            local spPhase = math.fmod(globalTime * spSpeed + seed * 0.37, 3.0)
            if spPhase < 1.5 then  -- visible only part of cycle
                local t = spPhase / 1.5
                local fade = math.sin(t * math.pi)  -- fade in-out
                local spX = x + size * (0.15 + (seed % 70) / 100)
                local spY = y + size * (0.85 - t * 0.7)  -- rise upward
                local spR = 1.2 + 0.6 * fade
                nvgBeginPath(vg)
                nvgCircle(vg, spX, spY, spR)
                nvgFillColor(vg, nvgRGBA(rarCol[1], rarCol[2], rarCol[3], math.floor(200 * fade)))
                nvgFill(vg)
                -- Tiny cross glint
                if fade > 0.5 then
                    nvgBeginPath(vg)
                    nvgMoveTo(vg, spX - spR * 1.5, spY)
                    nvgLineTo(vg, spX + spR * 1.5, spY)
                    nvgMoveTo(vg, spX, spY - spR * 1.5)
                    nvgLineTo(vg, spX, spY + spR * 1.5)
                    nvgStrokeWidth(vg, 0.6)
                    nvgStrokeColor(vg, nvgRGBA(255, 255, 255, math.floor(150 * (fade - 0.5) * 2)))
                    nvgStroke(vg)
                end
            end
        end
        nvgRestore(vg)
    end

    -- Item name label (inside slot bottom, dark gradient backdrop — no overlap)
    if item then
        nvgFontFaceId(vg, fontNormal)
        nvgFontSize(vg, 10)
        nvgTextAlign(vg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
        local shortName = item.name
        if utf8Len(shortName) > 3 then
            shortName = utf8Sub(shortName, 3) .. ".."
        end
        local lblH = 14
        nvgSave(vg)
        nvgIntersectScissor(vg, x, y, size, size)
        -- Dark gradient backdrop at slot bottom
        local lblGrad = nvgLinearGradient(vg, x, y + size - lblH - 4, x, y + size,
            nvgRGBA(0, 0, 0, 0), nvgRGBA(0, 0, 0, 150))
        nvgBeginPath(vg)
        nvgRect(vg, x, y + size - lblH - 2, size, lblH + 2)
        nvgFillPaint(vg, lblGrad)
        nvgFill(vg)
        -- Text (bright on dark)
        local lblY = y + size - lblH / 2 + 1
        nvgFillColor(vg, nvgRGBA(0, 0, 0, 130))
        nvgText(vg, x + size / 2 + 0.5, lblY + 0.5, shortName, nil)
        nvgFillColor(vg, nvgRGBA(255, 255, 255, 230))
        nvgText(vg, x + size / 2, lblY, shortName, nil)
        nvgRestore(vg)
    end
end

-- ============================================================================
-- Item Icons (Pure NVG) — same 10 icons, with thicker outlines
-- ============================================================================

drawItemIcon = function(iconType, cx, cy, size, col)
    local s = size
    local OL = 2  -- outline thickness for all icons
    nvgSave(vg)

    if iconType == "sword" then
        -- Blade
        nvgBeginPath(vg)
        nvgMoveTo(vg, cx, cy - s * 0.9)
        nvgLineTo(vg, cx + s * 0.16, cy - s * 0.08)
        nvgLineTo(vg, cx, cy + s * 0.05)
        nvgLineTo(vg, cx - s * 0.16, cy - s * 0.08)
        nvgClosePath(vg)
        nvgFillColor(vg, nvgRGBA(205, 215, 232, 255))
        nvgFill(vg)
        -- Blade cel shadow (right half)
        nvgSave(vg)
        nvgIntersectScissor(vg, cx, cy - s, s, s * 2)
        nvgBeginPath(vg)
        nvgMoveTo(vg, cx, cy - s * 0.9)
        nvgLineTo(vg, cx + s * 0.16, cy - s * 0.08)
        nvgLineTo(vg, cx, cy + s * 0.05)
        nvgClosePath(vg)
        nvgFillColor(vg, nvgRGBA(158, 172, 192, 255))
        nvgFill(vg)
        nvgRestore(vg)
        -- Guard
        nvgBeginPath(vg)
        nvgRoundedRect(vg, cx - s * 0.32, cy - s * 0.02, s * 0.64, s * 0.11, 2)
        nvgFillColor(vg, nvgRGBA(col[1], col[2], col[3], 255))
        nvgFill(vg)
        -- Handle
        nvgBeginPath(vg)
        nvgRoundedRect(vg, cx - s * 0.07, cy + s * 0.12, s * 0.14, s * 0.42, 2)
        nvgFillColor(vg, nvgRGBA(122, 85, 55, 255))
        nvgFill(vg)
        -- Handle wrap bands
        for bi = 0, 2 do
            local by = cy + s * 0.16 + bi * s * 0.13
            nvgBeginPath(vg)
            nvgRect(vg, cx - s * 0.08, by, s * 0.16, s * 0.03)
            nvgFillColor(vg, nvgRGBA(162, 118, 72, 220))
            nvgFill(vg)
        end
        -- Handle cel shadow (right half)
        nvgSave(vg)
        nvgIntersectScissor(vg, cx, cy + s * 0.12, s * 0.2, s * 0.42)
        nvgBeginPath(vg)
        nvgRoundedRect(vg, cx - s * 0.07, cy + s * 0.12, s * 0.14, s * 0.42, 2)
        nvgFillColor(vg, nvgRGBA(0, 0, 0, 35))
        nvgFill(vg)
        nvgRestore(vg)
        -- Blade center highlight (sharper)
        nvgBeginPath(vg)
        nvgMoveTo(vg, cx - s * 0.02, cy - s * 0.78)
        nvgLineTo(vg, cx - s * 0.02, cy - s * 0.06)
        nvgStrokeWidth(vg, 1.5)
        nvgStrokeColor(vg, nvgRGBA(255, 255, 255, 100))
        nvgStroke(vg)
        -- Blade edge highlight (left edge)
        nvgBeginPath(vg)
        nvgMoveTo(vg, cx - s * 0.14, cy - s * 0.12)
        nvgLineTo(vg, cx - s * 0.01, cy - s * 0.86)
        nvgStrokeWidth(vg, 0.8)
        nvgStrokeColor(vg, nvgRGBA(255, 255, 255, 55))
        nvgStroke(vg)
        -- Guard end caps (two small circles)
        nvgBeginPath(vg)
        nvgCircle(vg, cx - s * 0.32, cy + s * 0.03, s * 0.04)
        nvgCircle(vg, cx + s * 0.32, cy + s * 0.03, s * 0.04)
        nvgFillColor(vg, nvgRGBA(col[1], col[2], col[3], 255))
        nvgFill(vg)
        -- Pommel
        nvgBeginPath(vg)
        nvgCircle(vg, cx, cy + s * 0.6, s * 0.10)
        nvgFillColor(vg, nvgRGBA(col[1], col[2], col[3], 255))
        nvgFill(vg)
        -- Pommel gem highlight
        nvgBeginPath(vg)
        nvgCircle(vg, cx - s * 0.03, cy + s * 0.57, s * 0.03)
        nvgFillColor(vg, nvgRGBA(255, 255, 255, 165))
        nvgFill(vg)
        -- Outline
        nvgBeginPath(vg)
        nvgMoveTo(vg, cx, cy - s * 0.9)
        nvgLineTo(vg, cx + s * 0.16, cy - s * 0.08)
        nvgLineTo(vg, cx, cy + s * 0.05)
        nvgLineTo(vg, cx - s * 0.16, cy - s * 0.08)
        nvgClosePath(vg)
        nvgStrokeWidth(vg, OL)
        nvgStrokeColor(vg, nvgRGBA(C.outline[1], C.outline[2], C.outline[3], 230))
        nvgStroke(vg)

    elseif iconType == "shield" then
        nvgBeginPath(vg)
        nvgMoveTo(vg, cx, cy - s * 0.7)
        nvgLineTo(vg, cx + s * 0.55, cy - s * 0.32)
        nvgLineTo(vg, cx + s * 0.45, cy + s * 0.22)
        nvgLineTo(vg, cx, cy + s * 0.72)
        nvgLineTo(vg, cx - s * 0.45, cy + s * 0.22)
        nvgLineTo(vg, cx - s * 0.55, cy - s * 0.32)
        nvgClosePath(vg)
        nvgFillColor(vg, nvgRGBA(col[1], col[2], col[3], 255))
        nvgFill(vg)
        -- Cel shadow (right half)
        nvgSave(vg)
        nvgIntersectScissor(vg, cx, cy - s, s, s * 2)
        nvgBeginPath(vg)
        nvgMoveTo(vg, cx, cy - s * 0.7)
        nvgLineTo(vg, cx + s * 0.55, cy - s * 0.32)
        nvgLineTo(vg, cx + s * 0.45, cy + s * 0.22)
        nvgLineTo(vg, cx, cy + s * 0.72)
        nvgClosePath(vg)
        nvgFillColor(vg, nvgRGBA(0, 0, 0, 40))
        nvgFill(vg)
        nvgRestore(vg)
        -- Cross emblem
        nvgBeginPath(vg)
        nvgRect(vg, cx - s * 0.06, cy - s * 0.32, s * 0.12, s * 0.65)
        nvgRect(vg, cx - s * 0.24, cy - s * 0.06, s * 0.48, s * 0.12)
        nvgFillColor(vg, nvgRGBA(225, 208, 168, 255))
        nvgFill(vg)
        -- Cross emblem shadow (bottom)
        nvgSave(vg)
        nvgIntersectScissor(vg, cx - s * 0.24, cy + s * 0.02, s * 0.48, s * 0.4)
        nvgBeginPath(vg)
        nvgRect(vg, cx - s * 0.06, cy - s * 0.32, s * 0.12, s * 0.65)
        nvgFillColor(vg, nvgRGBA(185, 168, 128, 255))
        nvgFill(vg)
        nvgRestore(vg)
        -- Shield rim highlight (top arc)
        nvgBeginPath(vg)
        nvgMoveTo(vg, cx - s * 0.48, cy - s * 0.28)
        nvgLineTo(vg, cx, cy - s * 0.65)
        nvgLineTo(vg, cx + s * 0.12, cy - s * 0.56)
        nvgStrokeWidth(vg, 1.0)
        nvgStrokeColor(vg, nvgRGBA(255, 255, 255, 70))
        nvgStroke(vg)
        -- Outline
        nvgBeginPath(vg)
        nvgMoveTo(vg, cx, cy - s * 0.7)
        nvgLineTo(vg, cx + s * 0.55, cy - s * 0.32)
        nvgLineTo(vg, cx + s * 0.45, cy + s * 0.22)
        nvgLineTo(vg, cx, cy + s * 0.72)
        nvgLineTo(vg, cx - s * 0.45, cy + s * 0.22)
        nvgLineTo(vg, cx - s * 0.55, cy - s * 0.32)
        nvgClosePath(vg)
        nvgStrokeWidth(vg, OL)
        nvgStrokeColor(vg, nvgRGBA(C.outline[1], C.outline[2], C.outline[3], 230))
        nvgStroke(vg)

    elseif iconType == "potion" then
        -- Bottle body
        nvgBeginPath(vg)
        nvgRoundedRect(vg, cx - s * 0.3, cy - s * 0.05, s * 0.6, s * 0.7, s * 0.15)
        nvgFillColor(vg, nvgRGBA(col[1], col[2], col[3], 170))
        nvgFill(vg)
        -- Liquid
        nvgSave(vg)
        nvgIntersectScissor(vg, cx - s * 0.3, cy + s * 0.15, s * 0.6, s * 0.6)
        nvgBeginPath(vg)
        nvgRoundedRect(vg, cx - s * 0.3, cy - s * 0.05, s * 0.6, s * 0.7, s * 0.15)
        nvgFillColor(vg, nvgRGBA(225, 48, 48, 210))
        nvgFill(vg)
        nvgRestore(vg)
        -- Neck
        nvgBeginPath(vg)
        nvgRoundedRect(vg, cx - s * 0.11, cy - s * 0.42, s * 0.22, s * 0.4, 3)
        nvgFillColor(vg, nvgRGBA(col[1], col[2], col[3], 150))
        nvgFill(vg)
        -- Cork
        nvgBeginPath(vg)
        nvgRoundedRect(vg, cx - s * 0.14, cy - s * 0.52, s * 0.28, s * 0.14, 3)
        nvgFillColor(vg, nvgRGBA(165, 125, 85, 255))
        nvgFill(vg)
        -- Liquid surface wave
        nvgBeginPath(vg)
        nvgMoveTo(vg, cx - s * 0.26, cy + s * 0.14)
        nvgBezierTo(vg, cx - s * 0.12, cy + s * 0.08, cx + s * 0.12, cy + s * 0.20, cx + s * 0.26, cy + s * 0.14)
        nvgStrokeWidth(vg, 1.0)
        nvgStrokeColor(vg, nvgRGBA(255, 120, 120, 120))
        nvgStroke(vg)
        -- Highlight (bottle shine)
        nvgBeginPath(vg)
        nvgEllipse(vg, cx - s * 0.12, cy + s * 0.18, s * 0.05, s * 0.14)
        nvgFillColor(vg, nvgRGBA(255, 255, 255, 140))
        nvgFill(vg)
        -- Small bubble
        nvgBeginPath(vg)
        nvgCircle(vg, cx + s * 0.08, cy + s * 0.32, s * 0.04)
        nvgFillColor(vg, nvgRGBA(255, 255, 255, 95))
        nvgFill(vg)
        -- Outline
        nvgBeginPath(vg)
        nvgRoundedRect(vg, cx - s * 0.3, cy - s * 0.05, s * 0.6, s * 0.7, s * 0.15)
        nvgStrokeWidth(vg, OL)
        nvgStrokeColor(vg, nvgRGBA(C.outline[1], C.outline[2], C.outline[3], 230))
        nvgStroke(vg)

    elseif iconType == "ring" then
        -- Band
        nvgBeginPath(vg)
        nvgEllipse(vg, cx, cy + s * 0.1, s * 0.34, s * 0.3)
        nvgStrokeWidth(vg, s * 0.12)
        nvgStrokeColor(vg, nvgRGBA(C.gold[1], C.gold[2], C.gold[3], 255))
        nvgStroke(vg)
        -- Gem
        nvgBeginPath(vg)
        nvgCircle(vg, cx, cy - s * 0.2, s * 0.2)
        nvgFillColor(vg, nvgRGBA(col[1], col[2], col[3], 255))
        nvgFill(vg)
        -- Gem highlight
        nvgBeginPath(vg)
        nvgCircle(vg, cx - s * 0.06, cy - s * 0.26, s * 0.06)
        nvgFillColor(vg, nvgRGBA(255, 255, 255, 190))
        nvgFill(vg)
        -- Gem outline
        nvgBeginPath(vg)
        nvgCircle(vg, cx, cy - s * 0.2, s * 0.2)
        nvgStrokeWidth(vg, OL)
        nvgStrokeColor(vg, nvgRGBA(C.outline[1], C.outline[2], C.outline[3], 210))
        nvgStroke(vg)

    elseif iconType == "armor" then
        nvgBeginPath(vg)
        nvgMoveTo(vg, cx - s * 0.44, cy - s * 0.5)
        nvgLineTo(vg, cx + s * 0.44, cy - s * 0.5)
        nvgLineTo(vg, cx + s * 0.5, cy - s * 0.18)
        nvgLineTo(vg, cx + s * 0.34, cy + s * 0.54)
        nvgLineTo(vg, cx, cy + s * 0.7)
        nvgLineTo(vg, cx - s * 0.34, cy + s * 0.54)
        nvgLineTo(vg, cx - s * 0.5, cy - s * 0.18)
        nvgClosePath(vg)
        nvgFillColor(vg, nvgRGBA(col[1], col[2], col[3], 255))
        nvgFill(vg)
        -- Cel shadow (right half)
        nvgSave(vg)
        nvgIntersectScissor(vg, cx, cy - s, s, s * 2)
        nvgBeginPath(vg)
        nvgMoveTo(vg, cx, cy - s * 0.5)
        nvgLineTo(vg, cx + s * 0.5, cy - s * 0.18)
        nvgLineTo(vg, cx + s * 0.34, cy + s * 0.54)
        nvgLineTo(vg, cx, cy + s * 0.7)
        nvgClosePath(vg)
        nvgFillColor(vg, nvgRGBA(0, 0, 0, 48))
        nvgFill(vg)
        nvgRestore(vg)
        -- Center line
        nvgBeginPath(vg)
        nvgMoveTo(vg, cx, cy - s * 0.44)
        nvgLineTo(vg, cx, cy + s * 0.64)
        nvgStrokeWidth(vg, 1.5)
        nvgStrokeColor(vg, nvgRGBA(255, 255, 255, 55))
        nvgStroke(vg)
        -- Shoulder plates (two angled rects)
        nvgBeginPath(vg)
        nvgMoveTo(vg, cx - s * 0.44, cy - s * 0.46)
        nvgLineTo(vg, cx - s * 0.22, cy - s * 0.42)
        nvgLineTo(vg, cx - s * 0.18, cy - s * 0.28)
        nvgLineTo(vg, cx - s * 0.46, cy - s * 0.30)
        nvgClosePath(vg)
        nvgFillColor(vg, nvgRGBA(math.min(255, col[1] + 25), math.min(255, col[2] + 25), math.min(255, col[3] + 25), 255))
        nvgFill(vg)
        nvgBeginPath(vg)
        nvgMoveTo(vg, cx + s * 0.44, cy - s * 0.46)
        nvgLineTo(vg, cx + s * 0.22, cy - s * 0.42)
        nvgLineTo(vg, cx + s * 0.18, cy - s * 0.28)
        nvgLineTo(vg, cx + s * 0.46, cy - s * 0.30)
        nvgClosePath(vg)
        nvgFillColor(vg, nvgRGBA(math.max(0, col[1] - 20), math.max(0, col[2] - 20), math.max(0, col[3] - 20), 255))
        nvgFill(vg)
        -- Chest plate highlight
        nvgBeginPath(vg)
        nvgMoveTo(vg, cx - s * 0.15, cy - s * 0.18)
        nvgLineTo(vg, cx, cy - s * 0.38)
        nvgLineTo(vg, cx + s * 0.02, cy + s * 0.12)
        nvgLineTo(vg, cx - s * 0.12, cy + s * 0.08)
        nvgClosePath(vg)
        nvgFillColor(vg, nvgRGBA(255, 255, 255, 30))
        nvgFill(vg)
        -- Outline
        nvgBeginPath(vg)
        nvgMoveTo(vg, cx - s * 0.44, cy - s * 0.5)
        nvgLineTo(vg, cx + s * 0.44, cy - s * 0.5)
        nvgLineTo(vg, cx + s * 0.5, cy - s * 0.18)
        nvgLineTo(vg, cx + s * 0.34, cy + s * 0.54)
        nvgLineTo(vg, cx, cy + s * 0.7)
        nvgLineTo(vg, cx - s * 0.34, cy + s * 0.54)
        nvgLineTo(vg, cx - s * 0.5, cy - s * 0.18)
        nvgClosePath(vg)
        nvgStrokeWidth(vg, OL)
        nvgStrokeColor(vg, nvgRGBA(C.outline[1], C.outline[2], C.outline[3], 230))
        nvgStroke(vg)

    elseif iconType == "bow" then
        -- Bow arc
        nvgBeginPath(vg)
        nvgArc(vg, cx + s * 0.22, cy, s * 0.55, math.pi * 0.65, math.pi * 1.35, NVG_CW)
        nvgStrokeWidth(vg, s * 0.09)
        nvgStrokeColor(vg, nvgRGBA(145, 100, 60, 255))
        nvgStroke(vg)
        -- String
        local topX = cx + s * 0.22 + s * 0.55 * math.cos(math.pi * 0.65)
        local topY = cy + s * 0.55 * math.sin(math.pi * 0.65)
        local botX = cx + s * 0.22 + s * 0.55 * math.cos(math.pi * 1.35)
        local botY = cy + s * 0.55 * math.sin(math.pi * 1.35)
        nvgBeginPath(vg)
        nvgMoveTo(vg, topX, topY)
        nvgLineTo(vg, botX, botY)
        nvgStrokeWidth(vg, 1.5)
        nvgStrokeColor(vg, nvgRGBA(col[1], col[2], col[3], 255))
        nvgStroke(vg)
        -- Arrow
        nvgBeginPath(vg)
        nvgMoveTo(vg, cx - s * 0.5, cy)
        nvgLineTo(vg, cx + s * 0.08, cy)
        nvgStrokeWidth(vg, 2)
        nvgStrokeColor(vg, nvgRGBA(col[1], col[2], col[3], 255))
        nvgStroke(vg)
        -- Arrowhead
        nvgBeginPath(vg)
        nvgMoveTo(vg, cx - s * 0.52, cy)
        nvgLineTo(vg, cx - s * 0.36, cy - s * 0.12)
        nvgLineTo(vg, cx - s * 0.36, cy + s * 0.12)
        nvgClosePath(vg)
        nvgFillColor(vg, nvgRGBA(col[1], col[2], col[3], 255))
        nvgFill(vg)

    elseif iconType == "scroll" then
        -- Body
        nvgBeginPath(vg)
        nvgRoundedRect(vg, cx - s * 0.3, cy - s * 0.5, s * 0.6, s, 3)
        nvgFillColor(vg, nvgRGBA(250, 240, 215, 255))
        nvgFill(vg)
        -- Top roll
        nvgBeginPath(vg)
        nvgEllipse(vg, cx, cy - s * 0.5, s * 0.34, s * 0.1)
        nvgFillColor(vg, nvgRGBA(col[1], col[2], col[3], 255))
        nvgFill(vg)
        nvgStrokeWidth(vg, OL)
        nvgStrokeColor(vg, nvgRGBA(C.outline[1], C.outline[2], C.outline[3], 210))
        nvgStroke(vg)
        -- Bottom roll
        nvgBeginPath(vg)
        nvgEllipse(vg, cx, cy + s * 0.5, s * 0.34, s * 0.1)
        nvgFillColor(vg, nvgRGBA(col[1], col[2], col[3], 255))
        nvgFill(vg)
        nvgStrokeWidth(vg, OL)
        nvgStrokeColor(vg, nvgRGBA(C.outline[1], C.outline[2], C.outline[3], 210))
        nvgStroke(vg)
        -- Text lines
        for i = 0, 3 do
            local ly = cy - s * 0.3 + i * s * 0.18
            nvgBeginPath(vg)
            nvgMoveTo(vg, cx - s * 0.15, ly)
            nvgLineTo(vg, cx + s * 0.15, ly)
            nvgStrokeWidth(vg, 1)
            nvgStrokeColor(vg, nvgRGBA(C.outline[1], C.outline[2], C.outline[3], 65))
            nvgStroke(vg)
        end

    elseif iconType == "gem" then
        nvgBeginPath(vg)
        nvgMoveTo(vg, cx, cy - s * 0.62)
        nvgLineTo(vg, cx + s * 0.44, cy - s * 0.08)
        nvgLineTo(vg, cx, cy + s * 0.62)
        nvgLineTo(vg, cx - s * 0.44, cy - s * 0.08)
        nvgClosePath(vg)
        nvgFillColor(vg, nvgRGBA(col[1], col[2], col[3], 255))
        nvgFill(vg)
        -- Facet shadow (right half)
        nvgBeginPath(vg)
        nvgMoveTo(vg, cx, cy - s * 0.62)
        nvgLineTo(vg, cx + s * 0.44, cy - s * 0.08)
        nvgLineTo(vg, cx, cy + s * 0.62)
        nvgClosePath(vg)
        nvgFillColor(vg, nvgRGBA(0, 0, 0, 42))
        nvgFill(vg)
        -- Highlight facet (top-left)
        nvgBeginPath(vg)
        nvgMoveTo(vg, cx - s * 0.14, cy - s * 0.34)
        nvgLineTo(vg, cx, cy - s * 0.54)
        nvgLineTo(vg, cx + s * 0.06, cy - s * 0.22)
        nvgClosePath(vg)
        nvgFillColor(vg, nvgRGBA(255, 255, 255, 158))
        nvgFill(vg)
        -- Facet lines (internal structure)
        nvgBeginPath(vg)
        nvgMoveTo(vg, cx, cy - s * 0.62)
        nvgLineTo(vg, cx, cy + s * 0.62)
        nvgMoveTo(vg, cx - s * 0.44, cy - s * 0.08)
        nvgLineTo(vg, cx, cy + s * 0.12)
        nvgLineTo(vg, cx + s * 0.44, cy - s * 0.08)
        nvgStrokeWidth(vg, 0.8)
        nvgStrokeColor(vg, nvgRGBA(255, 255, 255, 40))
        nvgStroke(vg)
        -- Small sparkle at top
        local sparkA = 0.5 + math.sin(globalTime * 3.8) * 0.5
        nvgBeginPath(vg)
        nvgMoveTo(vg, cx - s * 0.08, cy - s * 0.42)
        nvgLineTo(vg, cx - s * 0.03, cy - s * 0.46)
        nvgLineTo(vg, cx + s * 0.02, cy - s * 0.42)
        nvgLineTo(vg, cx - s * 0.03, cy - s * 0.38)
        nvgClosePath(vg)
        nvgFillColor(vg, nvgRGBA(255, 255, 255, math.floor(200 * sparkA)))
        nvgFill(vg)
        -- Outline
        nvgBeginPath(vg)
        nvgMoveTo(vg, cx, cy - s * 0.62)
        nvgLineTo(vg, cx + s * 0.44, cy - s * 0.08)
        nvgLineTo(vg, cx, cy + s * 0.62)
        nvgLineTo(vg, cx - s * 0.44, cy - s * 0.08)
        nvgClosePath(vg)
        nvgStrokeWidth(vg, OL)
        nvgStrokeColor(vg, nvgRGBA(C.outline[1], C.outline[2], C.outline[3], 230))
        nvgStroke(vg)

    elseif iconType == "helmet" then
        nvgBeginPath(vg)
        nvgArc(vg, cx, cy, s * 0.44, math.pi, 0, NVG_CW)
        nvgLineTo(vg, cx + s * 0.44, cy + s * 0.3)
        nvgLineTo(vg, cx - s * 0.44, cy + s * 0.3)
        nvgClosePath(vg)
        nvgFillColor(vg, nvgRGBA(col[1], col[2], col[3], 255))
        nvgFill(vg)
        -- Cel shadow (right half)
        nvgSave(vg)
        nvgIntersectScissor(vg, cx, cy - s, s, s * 2)
        nvgBeginPath(vg)
        nvgArc(vg, cx, cy, s * 0.44, math.pi, 0, NVG_CW)
        nvgLineTo(vg, cx + s * 0.44, cy + s * 0.3)
        nvgClosePath(vg)
        nvgFillColor(vg, nvgRGBA(0, 0, 0, 45))
        nvgFill(vg)
        nvgRestore(vg)
        -- Crest/ridge on top
        nvgBeginPath(vg)
        nvgMoveTo(vg, cx, cy - s * 0.46)
        nvgLineTo(vg, cx + s * 0.04, cy - s * 0.12)
        nvgLineTo(vg, cx - s * 0.04, cy - s * 0.12)
        nvgClosePath(vg)
        nvgFillColor(vg, nvgRGBA(math.min(255, col[1] + 30), math.min(255, col[2] + 30), math.min(255, col[3] + 30), 255))
        nvgFill(vg)
        -- Visor slit
        nvgBeginPath(vg)
        nvgRoundedRect(vg, cx - s * 0.3, cy + s * 0.05, s * 0.6, s * 0.1, 2)
        nvgFillColor(vg, nvgRGBA(28, 22, 38, 225))
        nvgFill(vg)
        -- Visor reflection
        nvgBeginPath(vg)
        nvgEllipse(vg, cx - s * 0.12, cy + s * 0.08, s * 0.05, s * 0.025)
        nvgFillColor(vg, nvgRGBA(255, 255, 255, 60))
        nvgFill(vg)
        -- Helmet rim at bottom
        nvgBeginPath(vg)
        nvgRect(vg, cx - s * 0.44, cy + s * 0.24, s * 0.88, s * 0.06)
        nvgFillColor(vg, nvgRGBA(math.max(0, col[1] - 25), math.max(0, col[2] - 25), math.max(0, col[3] - 25), 200))
        nvgFill(vg)
        -- Outline
        nvgBeginPath(vg)
        nvgArc(vg, cx, cy, s * 0.44, math.pi, 0, NVG_CW)
        nvgLineTo(vg, cx + s * 0.44, cy + s * 0.3)
        nvgLineTo(vg, cx - s * 0.44, cy + s * 0.3)
        nvgClosePath(vg)
        nvgStrokeWidth(vg, OL)
        nvgStrokeColor(vg, nvgRGBA(C.outline[1], C.outline[2], C.outline[3], 230))
        nvgStroke(vg)

    elseif iconType == "staff" then
        -- Shaft
        nvgBeginPath(vg)
        nvgRoundedRect(vg, cx - s * 0.06, cy - s * 0.28, s * 0.12, s * 0.9, 3)
        nvgFillColor(vg, nvgRGBA(125, 90, 60, 255))
        nvgFill(vg)
        nvgStrokeWidth(vg, OL)
        nvgStrokeColor(vg, nvgRGBA(C.outline[1], C.outline[2], C.outline[3], 210))
        nvgStroke(vg)
        -- Orb
        nvgBeginPath(vg)
        nvgCircle(vg, cx, cy - s * 0.44, s * 0.2)
        nvgFillColor(vg, nvgRGBA(col[1], col[2], col[3], 255))
        nvgFill(vg)
        -- Orb highlight
        nvgBeginPath(vg)
        nvgCircle(vg, cx - s * 0.06, cy - s * 0.5, s * 0.06)
        nvgFillColor(vg, nvgRGBA(255, 255, 255, 190))
        nvgFill(vg)
        -- Orb outline
        nvgBeginPath(vg)
        nvgCircle(vg, cx, cy - s * 0.44, s * 0.2)
        nvgStrokeWidth(vg, OL)
        nvgStrokeColor(vg, nvgRGBA(C.outline[1], C.outline[2], C.outline[3], 230))
        nvgStroke(vg)
    end

    -- Universal top-left specular highlight for all icons
    nvgBeginPath(vg)
    local hlGrad = nvgRadialGradient(vg, cx - s * 0.25, cy - s * 0.30, s * 0.05, s * 0.35,
        nvgRGBA(255, 255, 255, 75), nvgRGBA(255, 255, 255, 0))
    nvgRect(vg, cx - s * 0.65, cy - s * 0.70, s * 0.8, s * 0.8)
    nvgFillPaint(vg, hlGrad)
    nvgFill(vg)

    nvgRestore(vg)
end

-- ============================================================================
-- Dialog Box (Bottom)
-- ============================================================================

drawDialogBox = function()
    local d = layout.dialog
    local cr = 14
    local avatarSize = math.min(80, d.h * 0.70)

    -- Large drop shadow
    nvgBeginPath(vg)
    nvgRoundedRect(vg, d.x + 4, d.y + 5, d.w, d.h, cr)
    nvgFillColor(vg, nvgRGBA(0, 0, 0, 95))
    nvgFill(vg)

    -- Main panel gradient
    nvgBeginPath(vg)
    nvgRoundedRect(vg, d.x, d.y, d.w, d.h, cr)
    local dlgGrad = nvgLinearGradient(vg, d.x, d.y, d.x, d.y + d.h,
        nvgRGBA(C.dialogBgLt[1], C.dialogBgLt[2], C.dialogBgLt[3], 248),
        nvgRGBA(C.dialogBg[1], C.dialogBg[2], C.dialogBg[3], 252))
    nvgFillPaint(vg, dlgGrad)
    nvgFill(vg)

    -- Top highlight band
    nvgSave(vg)
    nvgIntersectScissor(vg, d.x, d.y, d.w, 6)
    nvgBeginPath(vg)
    nvgRoundedRect(vg, d.x, d.y, d.w, d.h, cr)
    nvgFillColor(vg, nvgRGBA(255, 255, 255, 22))
    nvgFill(vg)
    nvgRestore(vg)

    -- Outer decorative border (thick)
    nvgBeginPath(vg)
    nvgRoundedRect(vg, d.x, d.y, d.w, d.h, cr)
    nvgStrokeWidth(vg, 3.5)
    nvgStrokeColor(vg, nvgRGBA(C.dialogBorder[1], C.dialogBorder[2], C.dialogBorder[3], 215))
    nvgStroke(vg)

    -- Breathing glow border (pulsing outer aura)
    local glowPulse = 0.3 + 0.7 * (0.5 + 0.5 * math.sin(globalTime * 1.8))
    local glowA = math.floor(35 * glowPulse)
    local glowSpread = 6 + 3 * glowPulse
    local glowG = nvgBoxGradient(vg, d.x - 2, d.y - 2, d.w + 4, d.h + 4,
        cr + 4, glowSpread,
        nvgRGBA(C.dialogGold[1], C.dialogGold[2], C.dialogGold[3], glowA),
        nvgRGBA(C.dialogGold[1], C.dialogGold[2], C.dialogGold[3], 0))
    nvgBeginPath(vg)
    nvgRect(vg, d.x - 14, d.y - 14, d.w + 28, d.h + 28)
    nvgRoundedRect(vg, d.x, d.y, d.w, d.h, cr)
    nvgPathWinding(vg, NVG_HOLE)
    nvgFillPaint(vg, glowG)
    nvgFill(vg)

    -- Inner decorative border
    nvgBeginPath(vg)
    nvgRoundedRect(vg, d.x + 5, d.y + 5, d.w - 10, d.h - 10, cr - 3)
    nvgStrokeWidth(vg, 1)
    nvgStrokeColor(vg, nvgRGBA(C.dialogBorder[1], C.dialogBorder[2], C.dialogBorder[3], 75))
    nvgStroke(vg)

    -- Inner vignette (subtle edge darkening)
    local dlgVig = nvgBoxGradient(vg, d.x + 8, d.y + 8, d.w - 16, d.h - 16,
        cr, d.h * 0.4,
        nvgRGBA(0, 0, 0, 0), nvgRGBA(0, 0, 0, 22))
    nvgBeginPath(vg)
    nvgRoundedRect(vg, d.x, d.y, d.w, d.h, cr)
    nvgFillPaint(vg, dlgVig)
    nvgFill(vg)

    -- Bottom warm glow (subtle golden warmth at dialog base)
    nvgSave(vg)
    nvgIntersectScissor(vg, d.x, d.y, d.w, d.h)
    local bottomGlow = nvgLinearGradient(vg, d.x, d.y + d.h - 20, d.x, d.y + d.h,
        nvgRGBA(C.dialogGold[1], C.dialogGold[2], C.dialogGold[3], 0),
        nvgRGBA(C.dialogGold[1], C.dialogGold[2], C.dialogGold[3], 18))
    nvgBeginPath(vg)
    nvgRoundedRect(vg, d.x, d.y, d.w, d.h, cr)
    nvgFillPaint(vg, bottomGlow)
    nvgFill(vg)
    nvgRestore(vg)

    -- Top center ornament (diamond + flourish lines)
    local ornCx = d.x + d.w / 2
    local ornCy = d.y
    -- Center diamond
    nvgBeginPath(vg)
    nvgMoveTo(vg, ornCx, ornCy - 5)
    nvgLineTo(vg, ornCx + 6, ornCy)
    nvgLineTo(vg, ornCx, ornCy + 5)
    nvgLineTo(vg, ornCx - 6, ornCy)
    nvgClosePath(vg)
    nvgFillColor(vg, nvgRGBA(C.dialogGold[1], C.dialogGold[2], C.dialogGold[3], 220))
    nvgFill(vg)
    nvgStrokeWidth(vg, 1.2)
    nvgStrokeColor(vg, nvgRGBA(C.outline[1], C.outline[2], C.outline[3], 140))
    nvgStroke(vg)
    -- Left flourish curl
    nvgBeginPath(vg)
    nvgMoveTo(vg, ornCx - 8, ornCy)
    nvgBezierTo(vg, ornCx - 25, ornCy - 2, ornCx - 35, ornCy - 6, ornCx - 50, ornCy)
    nvgStrokeWidth(vg, 1.5)
    nvgStrokeColor(vg, nvgRGBA(C.dialogGold[1], C.dialogGold[2], C.dialogGold[3], 160))
    nvgStroke(vg)
    -- Right flourish curl
    nvgBeginPath(vg)
    nvgMoveTo(vg, ornCx + 8, ornCy)
    nvgBezierTo(vg, ornCx + 25, ornCy - 2, ornCx + 35, ornCy - 6, ornCx + 50, ornCy)
    nvgStrokeWidth(vg, 1.5)
    nvgStrokeColor(vg, nvgRGBA(C.dialogGold[1], C.dialogGold[2], C.dialogGold[3], 160))
    nvgStroke(vg)

    -- Decorative corner brackets (L-shaped gold accents)
    local brkLen = 22
    local brkInset = 10
    local brkW = 2.0
    local brkC = nvgRGBA(C.dialogGold[1], C.dialogGold[2], C.dialogGold[3], 140)
    -- Top-left bracket
    nvgBeginPath(vg)
    nvgMoveTo(vg, d.x + brkInset, d.y + brkInset + brkLen)
    nvgLineTo(vg, d.x + brkInset, d.y + brkInset)
    nvgLineTo(vg, d.x + brkInset + brkLen, d.y + brkInset)
    nvgStrokeWidth(vg, brkW)
    nvgStrokeColor(vg, brkC)
    nvgStroke(vg)
    -- Top-right bracket
    nvgBeginPath(vg)
    nvgMoveTo(vg, d.x + d.w - brkInset - brkLen, d.y + brkInset)
    nvgLineTo(vg, d.x + d.w - brkInset, d.y + brkInset)
    nvgLineTo(vg, d.x + d.w - brkInset, d.y + brkInset + brkLen)
    nvgStrokeWidth(vg, brkW)
    nvgStrokeColor(vg, brkC)
    nvgStroke(vg)
    -- Bottom-left bracket
    nvgBeginPath(vg)
    nvgMoveTo(vg, d.x + brkInset, d.y + d.h - brkInset - brkLen)
    nvgLineTo(vg, d.x + brkInset, d.y + d.h - brkInset)
    nvgLineTo(vg, d.x + brkInset + brkLen, d.y + d.h - brkInset)
    nvgStrokeWidth(vg, brkW)
    nvgStrokeColor(vg, brkC)
    nvgStroke(vg)
    -- Bottom-right bracket
    nvgBeginPath(vg)
    nvgMoveTo(vg, d.x + d.w - brkInset - brkLen, d.y + d.h - brkInset)
    nvgLineTo(vg, d.x + d.w - brkInset, d.y + d.h - brkInset)
    nvgLineTo(vg, d.x + d.w - brkInset, d.y + d.h - brkInset - brkLen)
    nvgStrokeWidth(vg, brkW)
    nvgStrokeColor(vg, brkC)
    nvgStroke(vg)
    -- Corner bracket gem dots (at each corner junction)
    for _, pos in ipairs({
        {d.x + brkInset, d.y + brkInset},
        {d.x + d.w - brkInset, d.y + brkInset},
        {d.x + brkInset, d.y + d.h - brkInset},
        {d.x + d.w - brkInset, d.y + d.h - brkInset}
    }) do
        nvgBeginPath(vg)
        nvgCircle(vg, pos[1], pos[2], 2.5)
        nvgFillColor(vg, nvgRGBA(C.dialogGold[1], C.dialogGold[2], C.dialogGold[3], 200))
        nvgFill(vg)
        nvgBeginPath(vg)
        nvgCircle(vg, pos[1] - 0.5, pos[2] - 0.5, 1.0)
        nvgFillColor(vg, nvgRGBA(255, 255, 255, 90))
        nvgFill(vg)
    end

    -- Corner nails
    drawGoldNail(d.x + 10, d.y + 10, 4)
    drawGoldNail(d.x + d.w - 10, d.y + 10, 4)
    drawGoldNail(d.x + 10, d.y + d.h - 10, 4)
    drawGoldNail(d.x + d.w - 10, d.y + d.h - 10, 4)

    -- Avatar (positioned half-outside left edge)
    local avX = d.x + 20 + avatarSize / 2
    local avY = d.y + d.h / 2
    drawDialogAvatar(avX, avY, avatarSize)

    -- Text area
    local textX = d.x + avatarSize + 42
    local textW = d.w - avatarSize - 68
    local textY = d.y + 18

    local dlg = DIALOGS[dialogIndex]
    if dlg then
        drawDialogNameplate(textX, textY, dlg.speaker)
        drawDialogText(textX, textY + 42, textW, dlg.text, math.floor(typewriterPos))
        if typewriterDone then
            drawDialogIndicator(d.x + d.w - 30, d.y + d.h - 24)
        end
    end
end

drawDialogAvatar = function(cx, cy, size)
    local r = size / 2
    -- Outer glow aura (soft radial glow behind avatar)
    local auraR = r + 14
    local auraGrad = nvgRadialGradient(vg, cx, cy, r * 0.5, auraR,
        nvgRGBA(C.dialogGold[1], C.dialogGold[2], C.dialogGold[3], 55),
        nvgRGBA(C.dialogGold[1], C.dialogGold[2], C.dialogGold[3], 0))
    nvgBeginPath(vg)
    nvgRect(vg, cx - auraR, cy - auraR, auraR * 2, auraR * 2)
    nvgFillPaint(vg, auraGrad)
    nvgFill(vg)
    -- Background ring (double layer for depth)
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy, r + 5)
    nvgFillColor(vg, nvgRGBA(C.outline[1], C.outline[2], C.outline[3], 150))
    nvgFill(vg)
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy, r + 4)
    nvgFillColor(vg, nvgRGBA(C.dialogGold[1], C.dialogGold[2], C.dialogGold[3], 220))
    nvgFill(vg)
    -- Ring bevel highlight (top arc)
    nvgBeginPath(vg)
    nvgArc(vg, cx, cy, r + 3.5, -math.pi * 0.85, -math.pi * 0.15, NVG_CW)
    nvgStrokeWidth(vg, 1.2)
    nvgStrokeColor(vg, nvgRGBA(255, 255, 255, 55))
    nvgStroke(vg)
    nvgStrokeWidth(vg, 3)
    nvgStrokeColor(vg, nvgRGBA(C.outline[1], C.outline[2], C.outline[3], 230))
    -- Ring outline
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy, r + 4)
    nvgStroke(vg)
    -- Face
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy, r)
    nvgFillColor(vg, nvgRGBA(255, 230, 200, 255))
    nvgFill(vg)
    -- Face cel shadow
    nvgSave(vg)
    nvgIntersectScissor(vg, cx - r, cy + r * 0.05, r * 2, r)
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy, r)
    nvgFillColor(vg, nvgRGBA(245, 205, 172, 255))
    nvgFill(vg)
    nvgRestore(vg)
    -- Hair (long flowing, purple)
    nvgBeginPath(vg)
    nvgArc(vg, cx, cy - r * 0.1, r + 2, -math.pi, 0, NVG_CW)
    nvgLineTo(vg, cx + r + 4, cy + r * 0.6)
    nvgBezierTo(vg, cx + r + 5, cy + r * 0.9, cx + r * 0.5, cy + r, cx + r * 0.3, cy + r * 0.8)
    nvgLineTo(vg, cx - r * 0.3, cy + r * 0.8)
    nvgBezierTo(vg, cx - r * 0.5, cy + r, cx - r - 5, cy + r * 0.9, cx - r - 4, cy + r * 0.6)
    nvgClosePath(vg)
    nvgFillColor(vg, nvgRGBA(165, 125, 208, 255))
    nvgFill(vg)
    -- Hair cel shadow (right half)
    nvgSave(vg)
    nvgIntersectScissor(vg, cx, cy - r * 2, r * 2, r * 4)
    nvgBeginPath(vg)
    nvgArc(vg, cx, cy - r * 0.1, r + 2, -math.pi, 0, NVG_CW)
    nvgLineTo(vg, cx + r + 4, cy + r * 0.6)
    nvgBezierTo(vg, cx + r + 5, cy + r * 0.9, cx + r * 0.5, cy + r, cx + r * 0.3, cy + r * 0.8)
    nvgLineTo(vg, cx, cy + r * 0.8)
    nvgClosePath(vg)
    nvgFillColor(vg, nvgRGBA(135, 95, 175, 255))
    nvgFill(vg)
    nvgRestore(vg)
    -- Hair shine highlight (left arc)
    nvgBeginPath(vg)
    nvgArc(vg, cx - r * 0.28, cy - r * 0.38, r * 0.22, -math.pi * 0.8, -math.pi * 0.3, NVG_CW)
    nvgStrokeWidth(vg, 2.5)
    nvgStrokeColor(vg, nvgRGBA(255, 255, 255, 48))
    nvgStroke(vg)
    -- Eyebrows
    for _, sx in ipairs({ -1, 1 }) do
        nvgBeginPath(vg)
        nvgMoveTo(vg, cx + sx * (r * 0.14), cy - r * 0.1)
        nvgLineTo(vg, cx + sx * (r * 0.38), cy - r * 0.14)
        nvgStrokeWidth(vg, 2.0)
        nvgStrokeColor(vg, nvgRGBA(125, 85, 165, 240))
        nvgStroke(vg)
    end
    -- Eyes (bigger, more expressive, with blink animation)
    local eyeY = cy - r * 0.02
    local eyeSp = r * 0.3
    -- Blink cycle: open most of time, quick close every ~3.5s
    local blinkCycle = math.fmod(globalTime, 3.5)
    local blinkOpen = 1.0  -- 1.0 = fully open, 0.0 = closed
    if blinkCycle > 3.2 and blinkCycle < 3.35 then
        -- Closing phase (3.2→3.275)
        local t = (blinkCycle - 3.2) / 0.075
        blinkOpen = 1.0 - t
    elseif blinkCycle >= 3.35 and blinkCycle < 3.5 then
        -- Opening phase (3.35→3.5)
        local t = (blinkCycle - 3.35) / 0.15
        blinkOpen = t
    end
    blinkOpen = math.max(0.08, blinkOpen)  -- never fully zero (keeps a sliver)
    for _, sx in ipairs({ -1, 1 }) do
        local ex = cx + sx * eyeSp
        -- White (vertical radius scaled by blink)
        nvgBeginPath(vg)
        nvgEllipse(vg, ex, eyeY, r * 0.17, r * 0.2 * blinkOpen)
        nvgFillColor(vg, nvgRGBA(255, 255, 255, 255))
        nvgFill(vg)
        if blinkOpen > 0.3 then
            -- Iris
            nvgBeginPath(vg)
            nvgEllipse(vg, ex, eyeY + 1, r * 0.12, r * 0.15 * blinkOpen)
            nvgFillColor(vg, nvgRGBA(108, 78, 188, 255))
            nvgFill(vg)
            -- Iris darker ring
            nvgBeginPath(vg)
            nvgEllipse(vg, ex, eyeY + 1, r * 0.12, r * 0.15 * blinkOpen)
            nvgStrokeWidth(vg, 1.2)
            nvgStrokeColor(vg, nvgRGBA(78, 48, 148, 180))
            nvgStroke(vg)
            -- Pupil
            nvgBeginPath(vg)
            nvgEllipse(vg, ex, eyeY + 2, r * 0.06, r * 0.06 * blinkOpen)
            nvgFillColor(vg, nvgRGBA(28, 18, 48, 255))
            nvgFill(vg)
            -- Primary highlight
            nvgBeginPath(vg)
            nvgCircle(vg, ex + 2, eyeY - 2.5 * blinkOpen, r * 0.04 * math.min(1, blinkOpen * 1.5))
            nvgFillColor(vg, nvgRGBA(255, 255, 255, 245))
            nvgFill(vg)
            -- Secondary highlight (smaller, bottom-right)
            nvgBeginPath(vg)
            nvgCircle(vg, ex - 1, eyeY + 4 * blinkOpen, r * 0.025)
            nvgFillColor(vg, nvgRGBA(255, 255, 255, 160))
            nvgFill(vg)
        else
            -- When mostly closed, draw a thin line
            nvgBeginPath(vg)
            nvgMoveTo(vg, ex - r * 0.15, eyeY)
            nvgLineTo(vg, ex + r * 0.15, eyeY)
            nvgStrokeWidth(vg, 1.5)
            nvgStrokeColor(vg, nvgRGBA(78, 48, 148, 200))
            nvgStroke(vg)
        end
    end
    -- Nose hint (tiny shadow)
    nvgBeginPath(vg)
    nvgEllipse(vg, cx, cy + r * 0.16, r * 0.03, r * 0.02)
    nvgFillColor(vg, nvgRGBA(218, 178, 148, 180))
    nvgFill(vg)
    -- Mouth (small smile)
    nvgBeginPath(vg)
    nvgArc(vg, cx, cy + r * 0.3, r * 0.12, 0.15, math.pi - 0.15, NVG_CW)
    nvgStrokeWidth(vg, 2)
    nvgStrokeColor(vg, nvgRGBA(205, 125, 125, 225))
    nvgStroke(vg)
    -- Blush
    for _, sx in ipairs({ -1, 1 }) do
        nvgBeginPath(vg)
        nvgEllipse(vg, cx + sx * r * 0.42, cy + r * 0.2, r * 0.10, r * 0.06)
        nvgFillColor(vg, nvgRGBA(255, 158, 158, 68))
        nvgFill(vg)
    end
    -- Face outline
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy, r)
    nvgStrokeWidth(vg, 3)
    nvgStrokeColor(vg, nvgRGBA(C.outline[1], C.outline[2], C.outline[3], 255))
    nvgStroke(vg)
end

drawDialogNameplate = function(x, y, name)
    local nameW = 110
    local nameH = 34
    local cr = 7
    -- Subtle glow behind nameplate
    local npGlow = nvgBoxGradient(vg, x - 4, y - 2, nameW + 8, nameH + 4,
        cr + 4, 10,
        nvgRGBA(C.nameBg[1], C.nameBg[2], C.nameBg[3], 45),
        nvgRGBA(C.nameBg[1], C.nameBg[2], C.nameBg[3], 0))
    nvgBeginPath(vg)
    nvgRoundedRect(vg, x - 8, y - 6, nameW + 16, nameH + 12, cr + 6)
    nvgFillPaint(vg, npGlow)
    nvgFill(vg)
    -- Background
    nvgBeginPath(vg)
    nvgRoundedRect(vg, x, y, nameW, nameH, cr)
    nvgFillColor(vg, nvgRGBA(C.nameBg[1], C.nameBg[2], C.nameBg[3], 255))
    nvgFill(vg)
    -- Cel shadow (bottom 48%)
    nvgSave(vg)
    nvgIntersectScissor(vg, x, y + nameH * 0.52, nameW, nameH * 0.48)
    nvgBeginPath(vg)
    nvgRoundedRect(vg, x, y, nameW, nameH, cr)
    nvgFillColor(vg, nvgRGBA(C.nameBgDark[1], C.nameBgDark[2], C.nameBgDark[3], 115))
    nvgFill(vg)
    nvgRestore(vg)
    -- Top bevel highlight
    nvgSave(vg)
    nvgIntersectScissor(vg, x + 2, y + 1, nameW - 4, nameH * 0.2)
    nvgBeginPath(vg)
    nvgRoundedRect(vg, x + 1, y + 1, nameW - 2, nameH - 2, cr - 1)
    nvgStrokeWidth(vg, 1.0)
    nvgStrokeColor(vg, nvgRGBA(255, 255, 255, 35))
    nvgStroke(vg)
    nvgRestore(vg)
    -- Outline
    nvgBeginPath(vg)
    nvgRoundedRect(vg, x, y, nameW, nameH, cr)
    nvgStrokeWidth(vg, 2.5)
    nvgStrokeColor(vg, nvgRGBA(C.outline[1], C.outline[2], C.outline[3], 210))
    nvgStroke(vg)
    -- Edge gem decorations (small diamonds at left/right of nameplate)
    for _, side in ipairs({-1, 1}) do
        local gx = (side == -1) and (x - 2) or (x + nameW + 2)
        local gy = y + nameH / 2
        local gs = 4.5
        nvgBeginPath(vg)
        nvgMoveTo(vg, gx, gy - gs)
        nvgLineTo(vg, gx + gs, gy)
        nvgLineTo(vg, gx, gy + gs)
        nvgLineTo(vg, gx - gs, gy)
        nvgClosePath(vg)
        nvgFillColor(vg, nvgRGBA(C.dialogGold[1], C.dialogGold[2], C.dialogGold[3], 220))
        nvgFill(vg)
        -- Gem highlight
        nvgBeginPath(vg)
        nvgMoveTo(vg, gx, gy - gs + 1)
        nvgLineTo(vg, gx + gs * 0.4, gy)
        nvgLineTo(vg, gx, gy + 1)
        nvgLineTo(vg, gx - gs * 0.4, gy)
        nvgClosePath(vg)
        nvgFillColor(vg, nvgRGBA(255, 255, 240, 100))
        nvgFill(vg)
        -- Gem outline
        nvgBeginPath(vg)
        nvgMoveTo(vg, gx, gy - gs)
        nvgLineTo(vg, gx + gs, gy)
        nvgLineTo(vg, gx, gy + gs)
        nvgLineTo(vg, gx - gs, gy)
        nvgClosePath(vg)
        nvgStrokeWidth(vg, 1.2)
        nvgStrokeColor(vg, nvgRGBA(C.outline[1], C.outline[2], C.outline[3], 160))
        nvgStroke(vg)
    end

    -- Name text (outline + shadow + main + highlight)
    nvgFontFaceId(vg, fontNormal)
    nvgFontSize(vg, 21)
    nvgTextAlign(vg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    local tcx, tcy = x + nameW / 2, y + nameH / 2
    -- Dark outline (4-dir)
    nvgFillColor(vg, nvgRGBA(0, 0, 0, 110))
    for _, off in ipairs({{-1,0},{1,0},{0,-1},{0,1}}) do
        nvgText(vg, tcx + off[1], tcy + off[2], name, nil)
    end
    -- Drop shadow
    nvgFillColor(vg, nvgRGBA(0, 0, 0, 75))
    nvgText(vg, tcx + 1, tcy + 1.5, name, nil)
    -- Main text (gold gradient)
    local nameGrad = nvgLinearGradient(vg, tcx, y + 2, tcx, y + nameH - 2,
        nvgRGBA(255, 255, 255, 255), nvgRGBA(255, 228, 175, 255))
    nvgFillPaint(vg, nameGrad)
    nvgText(vg, tcx, tcy, name, nil)
    -- Top highlight
    nvgFillColor(vg, nvgRGBA(255, 255, 255, 45))
    nvgText(vg, tcx, tcy - 0.8, name, nil)
end

drawDialogText = function(x, y, w, text, charCount)
    local shown = utf8Sub(text, charCount)

    -- Subtle highlight gradient behind text for reading guidance
    local textH = 21 * 1.35 * 3  -- approx 3 lines height
    local hlGrad = nvgLinearGradient(vg, x, y, x, y + textH,
        nvgRGBA(255, 248, 220, 12), nvgRGBA(255, 248, 220, 0))
    nvgBeginPath(vg)
    nvgRect(vg, x - 4, y - 2, w + 8, textH + 4)
    nvgFillPaint(vg, hlGrad)
    nvgFill(vg)

    -- Ornamental side borders (vertical gold accents framing text)
    for _, sx in ipairs({-1, 1}) do
        local lineX = (sx == -1) and (x - 8) or (x + w + 8)
        -- Main vertical line (gradient: transparent → gold → transparent)
        local sideGrad = nvgLinearGradient(vg, lineX, y - 4, lineX, y + textH + 4,
            nvgRGBA(C.dialogGold[1], C.dialogGold[2], C.dialogGold[3], 0),
            nvgRGBA(C.dialogGold[1], C.dialogGold[2], C.dialogGold[3], 80))
        nvgBeginPath(vg)
        nvgMoveTo(vg, lineX, y - 4)
        nvgLineTo(vg, lineX, y + textH + 4)
        nvgStrokeWidth(vg, 1.2)
        nvgStrokePaint(vg, sideGrad)
        nvgStroke(vg)
        -- Small horizontal serif ticks at top and bottom
        nvgBeginPath(vg)
        nvgMoveTo(vg, lineX - sx * 4, y - 4)
        nvgLineTo(vg, lineX + sx * 1, y - 4)
        nvgMoveTo(vg, lineX - sx * 4, y + textH + 4)
        nvgLineTo(vg, lineX + sx * 1, y + textH + 4)
        nvgStrokeWidth(vg, 1.0)
        nvgStrokeColor(vg, nvgRGBA(C.dialogGold[1], C.dialogGold[2], C.dialogGold[3], 70))
        nvgStroke(vg)
    end

    nvgFontFaceId(vg, fontNormal)
    nvgFontSize(vg, 21)
    nvgTextAlign(vg, NVG_ALIGN_LEFT + NVG_ALIGN_TOP)
    -- Text shadow
    nvgFillColor(vg, nvgRGBA(0, 0, 0, 85))
    nvgTextBox(vg, x + 1, y + 1, w, shown, nil)
    -- Main text
    nvgFillColor(vg, nvgRGBA(C.textLight[1], C.textLight[2], C.textLight[3], 255))
    nvgTextBox(vg, x, y, w, shown, nil)

    -- Blinking typewriter cursor (when text is still typing)
    if not typewriterDone and #shown > 0 then
        local cursorAlpha = math.floor(200 * (0.5 + 0.5 * math.sin(globalTime * 6.0)))
        -- Estimate cursor position from character count and font metrics
        local fontSize = 21
        local charW = fontSize * 0.52  -- approximate average char width for CJK
        local lineH = fontSize * 1.35
        local charsPerLine = math.max(1, math.floor(w / charW))
        local totalChars = utf8Len(shown)
        local curLine = math.floor((totalChars - 1) / charsPerLine)
        local curCol = (totalChars - 1) % charsPerLine + 1
        local curX = x + curCol * charW
        local curY = y + curLine * lineH
        nvgBeginPath(vg)
        nvgRect(vg, curX + 2, curY + 2, 2, fontSize - 2)
        nvgFillColor(vg, nvgRGBA(C.textGold[1], C.textGold[2], C.textGold[3], cursorAlpha))
        nvgFill(vg)
    end
end

drawDialogIndicator = function(x, y)
    local bounce = math.sin(globalTime * 4) * 4
    local pulse = 0.5 + 0.5 * math.sin(globalTime * 3)
    local alpha = math.floor(160 + 95 * pulse)
    local ty = y + bounce
    -- Glow halo behind arrow
    local glowR = 10 + 3 * pulse
    local glowGrad = nvgRadialGradient(vg, x, ty, 2, glowR,
        nvgRGBA(C.textGold[1], C.textGold[2], C.textGold[3], math.floor(60 * pulse)),
        nvgRGBA(C.textGold[1], C.textGold[2], C.textGold[3], 0))
    nvgBeginPath(vg)
    nvgRect(vg, x - glowR, ty - glowR, glowR * 2, glowR * 2)
    nvgFillPaint(vg, glowGrad)
    nvgFill(vg)
    -- Outer arrow (larger, semi-transparent)
    local s1 = 7
    nvgBeginPath(vg)
    nvgMoveTo(vg, x - s1, ty - s1 * 0.5)
    nvgLineTo(vg, x + s1, ty - s1 * 0.5)
    nvgLineTo(vg, x, ty + s1 * 0.7)
    nvgClosePath(vg)
    nvgFillColor(vg, nvgRGBA(C.textGold[1], C.textGold[2], C.textGold[3], math.floor(alpha * 0.4)))
    nvgFill(vg)
    -- Inner arrow (smaller, bright)
    local s2 = 5
    nvgBeginPath(vg)
    nvgMoveTo(vg, x - s2, ty - s2 * 0.4)
    nvgLineTo(vg, x + s2, ty - s2 * 0.4)
    nvgLineTo(vg, x, ty + s2 * 0.7)
    nvgClosePath(vg)
    nvgFillColor(vg, nvgRGBA(C.textGold[1], C.textGold[2], C.textGold[3], alpha))
    nvgFill(vg)
    -- Outline
    nvgStrokeWidth(vg, 1.0)
    nvgStrokeColor(vg, nvgRGBA(C.outline[1], C.outline[2], C.outline[3], math.floor(alpha * 0.5)))
    nvgStroke(vg)
end

-- ============================================================================
-- Item Tooltip
-- ============================================================================

drawItemTooltip = function()
    local item = ITEMS[hoveredSlot]
    if not item then return end

    local mp = input:GetMousePosition()
    local mx, my = mp.x / dpr, mp.y / dpr

    local tipW = 220
    local tipH = 105
    local tipX = mx + 14
    local tipY = my - tipH - 10
    local cr = 10

    if tipX + tipW > logicalW - 8 then tipX = mx - tipW - 14 end
    if tipY < 8 then tipY = my + 20 end

    local rarCol = RARITY_COLORS[item.rarity] or C.common
    local rarName = RARITY_NAMES[item.rarity] or "普通"

    -- Shadow
    nvgBeginPath(vg)
    nvgRoundedRect(vg, tipX + 3, tipY + 4, tipW, tipH, cr)
    nvgFillColor(vg, nvgRGBA(0, 0, 0, 110))
    nvgFill(vg)

    -- Background
    nvgBeginPath(vg)
    nvgRoundedRect(vg, tipX, tipY, tipW, tipH, cr)
    nvgFillColor(vg, nvgRGBA(32, 25, 42, 245))
    nvgFill(vg)

    -- Rarity top strip
    nvgSave(vg)
    nvgIntersectScissor(vg, tipX, tipY, tipW, 5)
    nvgBeginPath(vg)
    nvgRoundedRect(vg, tipX, tipY, tipW, tipH, cr)
    nvgFillColor(vg, nvgRGBA(rarCol[1], rarCol[2], rarCol[3], 185))
    nvgFill(vg)
    nvgRestore(vg)

    -- Border
    nvgBeginPath(vg)
    nvgRoundedRect(vg, tipX, tipY, tipW, tipH, cr)
    nvgStrokeWidth(vg, 2.5)
    nvgStrokeColor(vg, nvgRGBA(rarCol[1], rarCol[2], rarCol[3], 210))
    nvgStroke(vg)

    -- Item name
    nvgFontFaceId(vg, fontNormal)
    nvgFontSize(vg, 19)
    nvgTextAlign(vg, NVG_ALIGN_LEFT + NVG_ALIGN_TOP)
    nvgFillColor(vg, nvgRGBA(rarCol[1], rarCol[2], rarCol[3], 255))
    nvgText(vg, tipX + 14, tipY + 14, item.name .. "  [" .. rarName .. "]", nil)

    -- Description
    nvgFontSize(vg, 16)
    nvgFillColor(vg, nvgRGBA(205, 200, 215, 235))
    nvgText(vg, tipX + 14, tipY + 40, item.desc, nil)

    -- Stat
    nvgFontSize(vg, 18)
    nvgFillColor(vg, nvgRGBA(C.textGold[1], C.textGold[2], C.textGold[3], 255))
    nvgText(vg, tipX + 14, tipY + 68, item.stat, nil)
end

return M
