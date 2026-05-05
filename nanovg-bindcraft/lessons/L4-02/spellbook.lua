-- L4-02: 魔法书 / 技能树面板（羊皮纸 + 魔法符文 + 发光粒子）
-- BindCraft 练习 - 拟物 & 奇幻风 (Skeuomorphic & Fantasy)
-- R9: D6装饰加强+D2分支染色 — 目标 ≥4.50
-- 纯 NanoVG 矢量绘制，无纹理贴图

require "LuaScripts/Utilities/Sample"

local vg = nil
local fontNormal = -1
local globalTime = 0

-- ============================================================
-- 确定性伪随机 (T-007a)
-- ============================================================
local function hash(x)
    local h = x * 374761393
    h = ((h >> 16) ~ h) * 668265263
    h = ((h >> 16) ~ h)
    return (h % 1000) / 1000
end

-- ============================================================
-- 配色方案
-- ============================================================
local C = {
    bgTop        = {15, 10, 28},
    bgBottom     = {6, 3, 14},
    coverDark    = {42, 22, 14},
    coverMid     = {62, 35, 20},
    coverLight   = {85, 50, 28},
    spineDark    = {32, 16, 10},
    spineMid     = {52, 30, 16},
    parchLight   = {232, 218, 185},
    parchMid     = {215, 198, 162},
    parchDark    = {185, 165, 128},
    parchEdge    = {155, 135, 100},
    goldLight    = {255, 225, 130},
    goldMid      = {225, 185, 85},
    goldDark     = {170, 130, 50},
    runeGlow     = {120, 180, 255},
    runeGlowWarm = {255, 170, 90},
    fireBright   = {255, 140, 40},
    fireDeep     = {200, 80, 20},
    iceBright    = {80, 180, 255},
    iceDeep      = {40, 100, 200},
    fusionBright = {200, 140, 255},
    fusionDeep   = {120, 60, 200},
    nodeUnlocked = {255, 200, 80},
    nodeAvail    = {180, 200, 160},
    nodeLocked   = {55, 50, 48},
    textDark     = {50, 38, 25},
    textLight    = {228, 218, 195},
    textGold     = {255, 220, 110},
    manaBlue     = {60, 140, 255},
    manaDark     = {20, 50, 120},
    starDust     = {200, 220, 255},
}

-- ============================================================
-- 技能树数据
-- ============================================================
local SKILLS = {
    {id=1,  name="火球术",   tier=1, x=0.50, y=0.12, icon="fire",    state="unlocked", branch="fire",   level=3},
    {id=2,  name="烈焰冲击", tier=2, x=0.28, y=0.30, icon="flame",   state="unlocked", branch="fire",   level=2},
    {id=3,  name="冰霜新星", tier=2, x=0.72, y=0.30, icon="ice",     state="unlocked", branch="ice",    level=1},
    {id=4,  name="火焰风暴", tier=3, x=0.14, y=0.50, icon="storm",   state="available", branch="fire",  level=0},
    {id=5,  name="熔岩护盾", tier=3, x=0.40, y=0.50, icon="shield",  state="available", branch="fire",  level=0},
    {id=6,  name="暴风雪",   tier=3, x=0.60, y=0.50, icon="blizzard",state="available", branch="ice",   level=0},
    {id=7,  name="冰枪术",   tier=3, x=0.86, y=0.50, icon="lance",   state="locked",   branch="ice",    level=0},
    {id=8,  name="陨石术",   tier=4, x=0.28, y=0.70, icon="meteor",  state="locked",   branch="fire",   level=0},
    {id=9,  name="绝对零度", tier=4, x=0.72, y=0.70, icon="zero",    state="locked",   branch="ice",    level=0},
    {id=10, name="元素融合", tier=5, x=0.50, y=0.88, icon="fusion",  state="locked",   branch="fusion", level=0},
}

local LINKS = {
    {1, 2}, {1, 3},
    {2, 4}, {2, 5},
    {3, 6}, {3, 7},
    {4, 8}, {5, 8},
    {6, 9}, {7, 9},
    {8, 10}, {9, 10},
}

-- ============================================================
-- 布局
-- ============================================================
local L = {}
local function recalcLayout(logW, logH)
    local bw = math.min(logW * 0.92, 740)
    local bh = math.min(logH * 0.88, 560)
    local bx = (logW - bw) * 0.5
    local by = (logH - bh) * 0.48

    local spineW = 20
    local coverPad = 14
    local pageX = bx + spineW + coverPad
    local pageY = by + coverPad
    local pageW = bw - spineW - coverPad * 2
    local pageH = bh - coverPad * 2

    local treeX = pageX + 18
    local treeY = pageY + 40
    local treeW = pageW * 0.58
    local treeH = pageH - 56

    -- 信息面板从页面顶部开始，占满高度
    local infoX = pageX + pageW * 0.62
    local infoY = pageY + 8
    local infoW = pageW * 0.36
    local infoH = pageH - 16

    L = {
        logW=logW, logH=logH,
        bx=bx, by=by, bw=bw, bh=bh,
        spineW=spineW, coverPad=coverPad,
        pageX=pageX, pageY=pageY, pageW=pageW, pageH=pageH,
        treeX=treeX, treeY=treeY, treeW=treeW, treeH=treeH,
        infoX=infoX, infoY=infoY, infoW=infoW, infoH=infoH,
    }
end

-- ============================================================
-- 辅助
-- ============================================================
local function rgba(c, a) return nvgRGBA(c[1], c[2], c[3], a or 255) end
local function lerp(a, b, t) return a + (b - a) * t end
local function lerpC(c1, c2, t)
    return {lerp(c1[1],c2[1],t), lerp(c1[2],c2[2],t), lerp(c1[3],c2[3],t)}
end

local function getBranchColor(branch)
    if branch == "fire" then return C.fireBright, C.fireDeep
    elseif branch == "ice" then return C.iceBright, C.iceDeep
    else return C.fusionBright, C.fusionDeep end
end

-- ============================================================
-- R4: 羊皮纸质感 — alpha 大幅提升，确保肉眼可见
-- ============================================================
local function drawParchmentTexture(ctx, x, y, w, h)
    nvgSave(ctx)
    nvgIntersectScissor(ctx, x, y, w, h)

    -- 底色（增加明显的不均匀渐变）
    nvgBeginPath(ctx)
    nvgRect(ctx, x, y, w, h)
    nvgFillPaint(ctx, nvgLinearGradient(ctx, x, y, x+w*0.3, y+h,
        rgba(C.parchLight, 255), rgba(C.parchMid, 248)))
    nvgFill(ctx)

    -- R4: 大色块水渍（alpha 55-70，确保可见）
    for i = 1, 8 do
        local cx2 = x + hash(i * 137 + 77) * w
        local cy2 = y + hash(i * 179 + 23) * h
        local rx = 30 + hash(i * 211) * 65
        local ry = 25 + hash(i * 233) * 50
        nvgBeginPath(ctx)
        nvgEllipse(ctx, cx2, cy2, rx, ry)
        local tone = hash(i * 251)
        if tone > 0.5 then
            -- 暖色水渍（茶色污渍）
            nvgFillPaint(ctx, nvgRadialGradient(ctx, cx2, cy2, rx*0.1, rx*0.75,
                nvgRGBA(160, 135, 90, 55), nvgRGBA(160, 135, 90, 0)))
        else
            -- 浅色水渍（晒白区域）
            nvgFillPaint(ctx, nvgRadialGradient(ctx, cx2, cy2, ry*0.1, ry*0.75,
                nvgRGBA(245, 235, 210, 48), nvgRGBA(245, 235, 210, 0)))
        end
        nvgFill(ctx)
    end

    -- R4: 噪点斑驳（alpha 55-95，比R3翻倍）
    local dotCount = math.floor(w * h / 55)
    for i = 1, dotCount do
        local dx = x + hash(i * 73 + 11) * w
        local dy = y + hash(i * 131 + 43) * h
        local dr = 0.5 + hash(i * 47) * 1.2
        local da = hash(i * 89 + 7)
        nvgBeginPath(ctx)
        nvgCircle(ctx, dx, dy, dr)
        if da > 0.5 then
            -- 暗色斑点
            nvgFillColor(ctx, nvgRGBA(110, 88, 50, 55 + math.floor(da * 40)))
        else
            -- 亮色斑点
            nvgFillColor(ctx, nvgRGBA(250, 242, 218, 35 + math.floor(da * 35)))
        end
        nvgFill(ctx)
    end

    -- R8: 纤维纹理线 — 加粗到 1.0，alpha 45-70，间距更密
    nvgStrokeWidth(ctx, 1.0)
    for i = 1, math.floor(h / 3) do
        local fy = y + i * 2.8 + hash(i * 37 + 3) * 2.5
        local startX = x + hash(i * 53) * w * 0.08
        local endX = x + w * (0.35 + hash(i * 71) * 0.65)
        nvgBeginPath(ctx)
        nvgMoveTo(ctx, startX, fy)
        for dx2 = startX, endX, 6 do
            nvgLineTo(ctx, dx2, fy + (hash(math.floor(dx2) * 11 + i) - 0.5) * 2.2)
        end
        nvgStrokeColor(ctx, nvgRGBA(140, 118, 78, 45 + math.floor(hash(i * 91) * 25)))
        nvgStroke(ctx)
    end

    -- R8 NEW: 老化狐斑 (foxing spots) — 棕色不规则斑点，模拟纸张氧化
    for i = 1, 12 do
        local fx = x + w * 0.1 + hash(i * 401 + 7) * w * 0.8
        local fy = y + h * 0.1 + hash(i * 421 + 13) * h * 0.8
        local fr = 3 + hash(i * 443 + 19) * 8
        -- 外圈模糊
        nvgBeginPath(ctx)
        nvgEllipse(ctx, fx, fy, fr * 2.0, fr * 1.4)
        nvgFillPaint(ctx, nvgRadialGradient(ctx, fx, fy, fr * 0.2, fr * 2.0,
            nvgRGBA(135, 95, 45, 50), nvgRGBA(135, 95, 45, 0)))
        nvgFill(ctx)
        -- 内核深色
        nvgBeginPath(ctx)
        nvgEllipse(ctx, fx, fy, fr * 0.7, fr * 0.5)
        nvgFillColor(ctx, nvgRGBA(120, 80, 30, 65))
        nvgFill(ctx)
    end

    -- R4: 褶皱暗纹（更粗更明显）
    for i = 1, 4 do
        local fx1 = x + hash(i * 317) * w * 0.25
        local fy1 = y + hash(i * 331) * h
        local fx2 = x + w * (0.55 + hash(i * 347) * 0.45)
        local fy2 = y + hash(i * 359) * h
        -- 暗侧
        nvgBeginPath(ctx)
        nvgMoveTo(ctx, fx1, fy1)
        nvgLineTo(ctx, fx2, fy2)
        nvgStrokeColor(ctx, nvgRGBA(125, 105, 65, 30))
        nvgStrokeWidth(ctx, 2.0)
        nvgStroke(ctx)
        -- 亮侧
        nvgBeginPath(ctx)
        nvgMoveTo(ctx, fx1 + 2, fy1 + 1.5)
        nvgLineTo(ctx, fx2 + 2, fy2 + 1.5)
        nvgStrokeColor(ctx, nvgRGBA(255, 248, 230, 22))
        nvgStrokeWidth(ctx, 1.0)
        nvgStroke(ctx)
    end

    -- R4: 墨渍/咖啡渍（更明显）
    for i = 1, 4 do
        local ix2 = x + w * 0.15 + hash(i * 137 + 177) * w * 0.7
        local iy2 = y + h * 0.15 + hash(i * 179 + 123) * h * 0.7
        local ir = 20 + hash(i * 211 + 33) * 35
        nvgBeginPath(ctx)
        nvgEllipse(ctx, ix2, iy2, ir * 1.2, ir * 0.75)
        nvgFillPaint(ctx, nvgRadialGradient(ctx, ix2, iy2, ir*0.04, ir*0.85,
            nvgRGBA(100, 78, 42, 42), nvgRGBA(100, 78, 42, 0)))
        nvgFill(ctx)
    end

    -- R4: 强力中心暗化（模拟翻阅磨损）
    nvgBeginPath(ctx)
    nvgRect(ctx, x, y, w, h)
    nvgFillPaint(ctx, nvgRadialGradient(ctx, x+w*0.45, y+h*0.45,
        w*0.08, w*0.48,
        nvgRGBA(0, 0, 0, 0), nvgRGBA(0, 0, 0, 62)))
    nvgFill(ctx)

    nvgRestore(ctx)
end

-- ============================================================
-- R4: 烧焦边缘 — 更宽更深更明显
-- ============================================================
local function drawBurntEdges(ctx, x, y, w, h)
    nvgSave(ctx)
    nvgIntersectScissor(ctx, x - 6, y - 6, w + 12, h + 12)

    -- R4: 加宽烧焦区域（28px），alpha 提升到 170-200
    local burnW = 28
    -- 顶部
    nvgBeginPath(ctx)
    nvgRect(ctx, x, y, w, burnW)
    nvgFillPaint(ctx, nvgLinearGradient(ctx, x, y, x, y + burnW,
        nvgRGBA(35, 18, 2, 185), nvgRGBA(35, 18, 2, 0)))
    nvgFill(ctx)
    -- 底部
    nvgBeginPath(ctx)
    nvgRect(ctx, x, y+h-burnW, w, burnW)
    nvgFillPaint(ctx, nvgLinearGradient(ctx, x, y+h-burnW, x, y+h,
        nvgRGBA(35, 18, 2, 0), nvgRGBA(35, 18, 2, 195)))
    nvgFill(ctx)
    -- 左侧
    nvgBeginPath(ctx)
    nvgRect(ctx, x, y, burnW, h)
    nvgFillPaint(ctx, nvgLinearGradient(ctx, x, y, x+burnW, y,
        nvgRGBA(35, 18, 2, 175), nvgRGBA(35, 18, 2, 0)))
    nvgFill(ctx)
    -- 右侧
    nvgBeginPath(ctx)
    nvgRect(ctx, x+w-burnW, y, burnW, h)
    nvgFillPaint(ctx, nvgLinearGradient(ctx, x+w-burnW, y, x+w, y,
        nvgRGBA(35, 18, 2, 0), nvgRGBA(35, 18, 2, 190)))
    nvgFill(ctx)

    -- R4: 四角碳化区域更大更深（radius 50, alpha 150）
    local cornerR = 50
    local corners = {{x, y}, {x+w, y}, {x, y+h}, {x+w, y+h}}
    for _, c in ipairs(corners) do
        nvgBeginPath(ctx)
        nvgCircle(ctx, c[1], c[2], cornerR)
        nvgFillPaint(ctx, nvgRadialGradient(ctx, c[1], c[2], cornerR*0.03, cornerR,
            nvgRGBA(20, 8, 0, 150), nvgRGBA(20, 8, 0, 0)))
        nvgFill(ctx)
    end

    -- R4: 不规则烧灼斑（更大更深，alpha 100-160）
    for i = 1, 30 do
        local side = (i - 1) % 4
        local t = hash(i * 67 + 31)
        local bx2, by2
        if side == 0 then bx2 = x + t * w; by2 = y + hash(i*43) * 12
        elseif side == 1 then bx2 = x + w - hash(i*43) * 12; by2 = y + t * h
        elseif side == 2 then bx2 = x + t * w; by2 = y + h - hash(i*43) * 12
        else bx2 = x + hash(i*43) * 12; by2 = y + t * h end
        local br = 5 + hash(i * 97) * 12
        nvgBeginPath(ctx)
        nvgEllipse(ctx, bx2, by2, br * 1.6, br * 0.8)
        nvgFillPaint(ctx, nvgRadialGradient(ctx, bx2, by2, br*0.08, br,
            nvgRGBA(25, 10, 0, 100 + math.floor(hash(i*113) * 60)),
            nvgRGBA(25, 10, 0, 0)))
        nvgFill(ctx)
    end

    nvgRestore(ctx)
end

-- ============================================================
-- R4: 内页阴影（羊皮纸嵌入书框的纵深感）
-- ============================================================
local function drawPageInnerShadow(ctx, x, y, w, h)
    -- R5: 更深内阴影(18px) + 不对称强度(模拟定向光: 左上亮→右下暗)
    local sd = 18
    -- 顶部(弱: 光从上方来，顶部被书框挡住)
    nvgBeginPath(ctx)
    nvgRect(ctx, x, y, w, sd)
    nvgFillPaint(ctx, nvgLinearGradient(ctx, x, y, x, y+sd,
        nvgRGBA(0, 0, 0, 95), nvgRGBA(0, 0, 0, 0)))
    nvgFill(ctx)
    -- 左侧(弱: 靠近书脊，阴影较浅)
    nvgBeginPath(ctx)
    nvgRect(ctx, x, y, sd, h)
    nvgFillPaint(ctx, nvgLinearGradient(ctx, x, y, x+sd, y,
        nvgRGBA(0, 0, 0, 80), nvgRGBA(0, 0, 0, 0)))
    nvgFill(ctx)
    -- 底部(强: 页面底部翘起投影)
    nvgBeginPath(ctx)
    nvgRect(ctx, x, y+h-sd, w, sd)
    nvgFillPaint(ctx, nvgLinearGradient(ctx, x, y+h-sd, x, y+h,
        nvgRGBA(0, 0, 0, 0), nvgRGBA(0, 0, 0, 85)))
    nvgFill(ctx)
    -- 右侧(强: 远离书脊)
    nvgBeginPath(ctx)
    nvgRect(ctx, x+w-sd, y, sd, h)
    nvgFillPaint(ctx, nvgLinearGradient(ctx, x+w-sd, y, x+w, y,
        nvgRGBA(0, 0, 0, 0), nvgRGBA(0, 0, 0, 75)))
    nvgFill(ctx)
end

-- ============================================================
-- R5: 羊皮纸定向光照 (左上亮→右下暗渐变)
-- ============================================================
local function drawParchmentLight(ctx, x, y, w, h)
    -- R6: 左上方温暖受光区 — alpha 65→140，半径扩大
    nvgBeginPath(ctx)
    nvgRect(ctx, x, y, w, h)
    nvgFillPaint(ctx, nvgRadialGradient(ctx, x + w*0.12, y + h*0.08,
        0, w*0.6,
        nvgRGBA(255, 248, 225, 140), nvgRGBA(255, 248, 225, 0)))
    nvgFill(ctx)
    -- R6: 右下方暗化区 — alpha 50→95
    nvgBeginPath(ctx)
    nvgRect(ctx, x, y, w, h)
    nvgFillPaint(ctx, nvgRadialGradient(ctx, x + w*0.88, y + h*0.92,
        0, w*0.5,
        nvgRGBA(0, 0, 0, 95), nvgRGBA(0, 0, 0, 0)))
    nvgFill(ctx)
    -- R6: 中间轴向渐变 — 更强明暗过渡
    nvgBeginPath(ctx)
    nvgRect(ctx, x, y, w, h)
    nvgFillPaint(ctx, nvgLinearGradient(ctx, x, y, x+w, y+h,
        nvgRGBA(255, 245, 215, 55), nvgRGBA(0, 0, 0, 50)))
    nvgFill(ctx)
    -- R6 NEW: 左上角高光条（模拟窗户光斜射）
    nvgBeginPath(ctx)
    nvgRect(ctx, x, y, w, h)
    nvgFillPaint(ctx, nvgLinearGradient(ctx,
        x + w*0.05, y + h*0.02,
        x + w*0.35, y + h*0.25,
        nvgRGBA(255, 252, 240, 70), nvgRGBA(255, 252, 240, 0)))
    nvgFill(ctx)
end

-- ============================================================
-- R5: 羊皮纸四角卷草花饰 (decorative corner flourishes)
-- ============================================================
local function drawCornerFlourish(ctx, cx, cy, dirX, dirY, size)
    local s = size
    local clr = C.goldDark
    -- R6: alpha 85→170, strokeWidth 1.4→2.8 — R5不可见的根因是太淡太细
    local alp = 170

    nvgSave(ctx)
    nvgTranslate(ctx, cx, cy)

    -- 主卷轴弧线（纵向延伸）
    nvgBeginPath(ctx)
    nvgMoveTo(ctx, 0, 0)
    nvgBezierTo(ctx, dirX*s*0.1, dirY*s*0.6, dirX*s*0.5, dirY*s*0.8, dirX*s*0.9, dirY*s*0.5)
    nvgStrokeColor(ctx, nvgRGBA(clr[1], clr[2], clr[3], alp))
    nvgStrokeWidth(ctx, 2.8)
    nvgStroke(ctx)

    -- 横向卷轴弧线
    nvgBeginPath(ctx)
    nvgMoveTo(ctx, 0, 0)
    nvgBezierTo(ctx, dirX*s*0.6, dirY*s*0.1, dirX*s*0.8, dirY*s*0.5, dirX*s*0.5, dirY*s*0.9)
    nvgStrokeColor(ctx, nvgRGBA(clr[1], clr[2], clr[3], alp))
    nvgStrokeWidth(ctx, 2.8)
    nvgStroke(ctx)

    -- 螺旋末端卷曲（更大、更可见）
    nvgBeginPath(ctx)
    nvgCircle(ctx, dirX*s*0.88, dirY*s*0.45, s*0.12)
    nvgStrokeColor(ctx, nvgRGBA(clr[1], clr[2], clr[3], alp - 20))
    nvgStrokeWidth(ctx, 2.0)
    nvgStroke(ctx)
    nvgBeginPath(ctx)
    nvgCircle(ctx, dirX*s*0.45, dirY*s*0.88, s*0.12)
    nvgStrokeColor(ctx, nvgRGBA(clr[1], clr[2], clr[3], alp - 20))
    nvgStrokeWidth(ctx, 2.0)
    nvgStroke(ctx)

    -- 中间叶片（更大、填充更重）
    nvgBeginPath(ctx)
    nvgMoveTo(ctx, dirX*s*0.2, dirY*s*0.2)
    nvgBezierTo(ctx, dirX*s*0.42, dirY*s*0.15, dirX*s*0.55, dirY*s*0.35, dirX*s*0.38, dirY*s*0.5)
    nvgBezierTo(ctx, dirX*s*0.18, dirY*s*0.42, dirX*s*0.17, dirY*s*0.28, dirX*s*0.2, dirY*s*0.2)
    nvgClosePath(ctx)
    nvgFillColor(ctx, nvgRGBA(clr[1], clr[2], clr[3], alp - 30))
    nvgFill(ctx)

    -- 第二片叶子（对称）
    nvgBeginPath(ctx)
    nvgMoveTo(ctx, dirX*s*0.55, dirY*s*0.55)
    nvgBezierTo(ctx, dirX*s*0.7, dirY*s*0.45, dirX*s*0.75, dirY*s*0.6, dirX*s*0.65, dirY*s*0.72)
    nvgBezierTo(ctx, dirX*s*0.5, dirY*s*0.68, dirX*s*0.48, dirY*s*0.6, dirX*s*0.55, dirY*s*0.55)
    nvgClosePath(ctx)
    nvgFillColor(ctx, nvgRGBA(clr[1], clr[2], clr[3], alp - 40))
    nvgFill(ctx)

    -- 角落圆点装饰（更大）
    nvgBeginPath(ctx)
    nvgCircle(ctx, dirX*s*0.05, dirY*s*0.05, 3.5)
    nvgFillColor(ctx, nvgRGBA(clr[1], clr[2], clr[3], alp))
    nvgFill(ctx)

    nvgRestore(ctx)
end

-- ============================================================
-- R4: 魔法符文 — 更大(size 22)、明亮金色(alpha 120+)
-- ============================================================
local function drawRune(ctx, cx, cy, size, glowColor, intensity)
    local s = size
    local t = globalTime
    -- R7: 更强脉冲(0.50~1.0)，呼吸感明显
    local pulse = 0.50 + 0.50 * math.sin(t * 2.2 + cx * 0.1 + cy * 0.05)
    local ia = math.max(intensity * pulse, 0.45)

    -- R7: 超大范围光晕，半径×4.5，alpha 随脉冲 80~180
    nvgBeginPath(ctx)
    nvgCircle(ctx, cx, cy, s * 4.5)
    nvgFillPaint(ctx, nvgRadialGradient(ctx, cx, cy, s * 0.3, s * 4.5,
        nvgRGBA(glowColor[1], glowColor[2], glowColor[3], math.floor(180 * ia)),
        nvgRGBA(glowColor[1], glowColor[2], glowColor[3], 0)))
    nvgFill(ctx)

    -- 外圆环
    nvgBeginPath(ctx)
    nvgCircle(ctx, cx, cy, s * 1.2)
    nvgStrokeColor(ctx, nvgRGBA(glowColor[1], glowColor[2], glowColor[3],
        math.floor(155 * ia)))
    nvgStrokeWidth(ctx, 1.2)
    nvgStroke(ctx)

    -- 内圆环
    nvgBeginPath(ctx)
    nvgCircle(ctx, cx, cy, s * 0.75)
    nvgStrokeColor(ctx, nvgRGBA(glowColor[1], glowColor[2], glowColor[3],
        math.floor(100 * ia)))
    nvgStrokeWidth(ctx, 0.7)
    nvgStroke(ctx)

    -- 旋转六芒星
    local rotAngle = t * 0.35 + cx * 0.01
    nvgSave(ctx)
    nvgTranslate(ctx, cx, cy)
    nvgRotate(ctx, rotAngle)

    for tri = 0, 1 do
        local offset = tri * math.pi / 3
        nvgBeginPath(ctx)
        for i = 0, 2 do
            local a = i * math.pi * 2 / 3 - math.pi / 2 + offset
            local rx = math.cos(a) * s * 0.6
            local ry = math.sin(a) * s * 0.6
            if i == 0 then nvgMoveTo(ctx, rx, ry) else nvgLineTo(ctx, rx, ry) end
        end
        nvgClosePath(ctx)
        nvgStrokeColor(ctx, nvgRGBA(glowColor[1], glowColor[2], glowColor[3],
            math.floor(140 * ia)))
        nvgStrokeWidth(ctx, 0.9)
        nvgStroke(ctx)
    end

    -- 小装饰点（6个，围绕六芒星顶点）
    for i = 0, 5 do
        local a = i * math.pi / 3
        local dx = math.cos(a) * s * 0.9
        local dy = math.sin(a) * s * 0.9
        nvgBeginPath(ctx)
        nvgCircle(ctx, dx, dy, 1.3)
        nvgFillColor(ctx, nvgRGBA(glowColor[1], glowColor[2], glowColor[3],
            math.floor(110 * ia)))
        nvgFill(ctx)
    end

    -- 中心点
    nvgBeginPath(ctx)
    nvgCircle(ctx, 0, 0, s * 0.14)
    nvgFillColor(ctx, nvgRGBA(glowColor[1], glowColor[2], glowColor[3],
        math.floor(220 * ia)))
    nvgFill(ctx)

    nvgRestore(ctx)
end

-- ============================================================
-- 技能图标（不变）
-- ============================================================
local function drawSkillIcon(ctx, cx, cy, size, iconType, branch)
    local s = size * 0.35
    local fireC = {255, 130, 35}
    local iceC = {100, 185, 255}

    if iconType == "fire" then
        nvgBeginPath(ctx)
        nvgMoveTo(ctx, cx, cy - s * 1.0)
        nvgQuadTo(ctx, cx + s*0.5, cy - s*0.3, cx + s*0.35, cy + s*0.5)
        nvgQuadTo(ctx, cx + s*0.15, cy + s*0.2, cx, cy + s*0.4)
        nvgQuadTo(ctx, cx - s*0.15, cy + s*0.2, cx - s*0.35, cy + s*0.5)
        nvgQuadTo(ctx, cx - s*0.5, cy - s*0.3, cx, cy - s*1.0)
        nvgClosePath(ctx)
        nvgFillPaint(ctx, nvgLinearGradient(ctx, cx, cy-s, cx, cy+s*0.5,
            nvgRGBA(255, 230, 90, 240), rgba(fireC, 220)))
        nvgFill(ctx)
    elseif iconType == "flame" then
        for _, ox in ipairs({-s*0.2, s*0.2}) do
            nvgBeginPath(ctx)
            nvgMoveTo(ctx, cx+ox, cy - s*0.8)
            nvgQuadTo(ctx, cx+ox+s*0.3, cy, cx+ox+s*0.2, cy+s*0.45)
            nvgQuadTo(ctx, cx+ox, cy+s*0.3, cx+ox-s*0.2, cy+s*0.45)
            nvgQuadTo(ctx, cx+ox-s*0.3, cy, cx+ox, cy-s*0.8)
            nvgFillPaint(ctx, nvgRadialGradient(ctx, cx+ox, cy-s*0.2, s*0.05, s*0.6,
                nvgRGBA(255,240,100,210), rgba(fireC,180)))
            nvgFill(ctx)
        end
    elseif iconType == "ice" then
        nvgStrokeWidth(ctx, 1.4)
        nvgStrokeColor(ctx, rgba(iceC, 230))
        for i = 0, 5 do
            local a = i * math.pi / 3
            nvgBeginPath(ctx)
            nvgMoveTo(ctx, cx, cy)
            nvgLineTo(ctx, cx+math.cos(a)*s*0.85, cy+math.sin(a)*s*0.85)
            nvgStroke(ctx)
            local mx = cx + math.cos(a)*s*0.5
            local my = cy + math.sin(a)*s*0.5
            for _, da in ipairs({0.45, -0.45}) do
                nvgBeginPath(ctx)
                nvgMoveTo(ctx, mx, my)
                nvgLineTo(ctx, mx+math.cos(a+da)*s*0.28, my+math.sin(a+da)*s*0.28)
                nvgStroke(ctx)
            end
        end
    elseif iconType == "storm" then
        nvgStrokeWidth(ctx, 1.6)
        nvgStrokeColor(ctx, rgba(fireC, 210))
        nvgBeginPath(ctx)
        for i = 0, 30 do
            local a = i * 0.35
            local r = s*0.1 + i*s*0.025
            if i==0 then nvgMoveTo(ctx, cx+math.cos(a)*r, cy+math.sin(a)*r)
            else nvgLineTo(ctx, cx+math.cos(a)*r, cy+math.sin(a)*r) end
        end
        nvgStroke(ctx)
    elseif iconType == "shield" then
        nvgBeginPath(ctx)
        nvgMoveTo(ctx, cx, cy-s*0.7)
        nvgLineTo(ctx, cx+s*0.55, cy-s*0.35)
        nvgLineTo(ctx, cx+s*0.45, cy+s*0.55)
        nvgQuadTo(ctx, cx, cy+s*0.8, cx-s*0.45, cy+s*0.55)
        nvgLineTo(ctx, cx-s*0.55, cy-s*0.35)
        nvgClosePath(ctx)
        nvgFillPaint(ctx, nvgLinearGradient(ctx, cx, cy-s, cx, cy+s,
            nvgRGBA(255,190,70,210), rgba(fireC,190)))
        nvgFill(ctx)
        nvgStrokeColor(ctx, rgba(fireC,130))
        nvgStrokeWidth(ctx, 0.8)
        nvgStroke(ctx)
    elseif iconType == "blizzard" then
        for i = 0, 2 do
            local a = i * math.pi*2/3 + globalTime*0.5
            nvgBeginPath(ctx)
            nvgCircle(ctx, cx+math.cos(a)*s*0.38, cy+math.sin(a)*s*0.38, s*0.2)
            nvgFillColor(ctx, rgba(iceC, 170))
            nvgFill(ctx)
        end
        nvgBeginPath(ctx)
        nvgCircle(ctx, cx, cy, s*0.28)
        nvgFillPaint(ctx, nvgRadialGradient(ctx, cx, cy, s*0.02, s*0.28,
            nvgRGBA(220,240,255,210), rgba(iceC,150)))
        nvgFill(ctx)
    elseif iconType == "lance" then
        nvgBeginPath(ctx)
        nvgMoveTo(ctx, cx, cy-s*1.1)
        nvgLineTo(ctx, cx+s*0.22, cy+s*0.1)
        nvgLineTo(ctx, cx+s*0.09, cy+s*0.7)
        nvgLineTo(ctx, cx-s*0.09, cy+s*0.7)
        nvgLineTo(ctx, cx-s*0.22, cy+s*0.1)
        nvgClosePath(ctx)
        nvgFillPaint(ctx, nvgLinearGradient(ctx, cx, cy-s, cx, cy+s*0.7,
            nvgRGBA(200,235,255,240), rgba(iceC,210)))
        nvgFill(ctx)
    elseif iconType == "meteor" then
        nvgBeginPath(ctx)
        nvgCircle(ctx, cx+s*0.1, cy+s*0.1, s*0.42)
        nvgFillPaint(ctx, nvgRadialGradient(ctx, cx, cy, s*0.05, s*0.42,
            nvgRGBA(255,210,90,240), rgba(fireC,210)))
        nvgFill(ctx)
        nvgBeginPath(ctx)
        nvgMoveTo(ctx, cx-s*0.1, cy-s*0.15)
        nvgQuadTo(ctx, cx-s*0.6, cy-s*0.8, cx-s*0.3, cy-s*1.0)
        nvgQuadTo(ctx, cx-s*0.4, cy-s*0.7, cx+s*0.15, cy-s*0.1)
        nvgFillColor(ctx, nvgRGBA(255,185,55,130))
        nvgFill(ctx)
    elseif iconType == "zero" then
        nvgBeginPath(ctx)
        nvgCircle(ctx, cx, cy, s*0.55)
        nvgCircle(ctx, cx, cy, s*0.3)
        nvgPathWinding(ctx, NVG_HOLE)
        nvgFillColor(ctx, rgba(iceC, 190))
        nvgFill(ctx)
        nvgStrokeWidth(ctx, 1.1)
        nvgStrokeColor(ctx, rgba(iceC, 150))
        for i = 0, 3 do
            local a = i*math.pi/2 + math.pi/4
            nvgBeginPath(ctx)
            nvgMoveTo(ctx, cx+math.cos(a)*s*0.55, cy+math.sin(a)*s*0.55)
            nvgLineTo(ctx, cx+math.cos(a)*s*0.85, cy+math.sin(a)*s*0.85)
            nvgStroke(ctx)
        end
    elseif iconType == "fusion" then
        nvgSave(ctx)
        nvgIntersectScissor(ctx, cx-s, cy-s, s, s*2)
        nvgBeginPath(ctx)
        nvgCircle(ctx, cx, cy, s*0.52)
        nvgFillPaint(ctx, nvgRadialGradient(ctx, cx-s*0.15, cy, s*0.05, s*0.52,
            nvgRGBA(255,210,90,230), rgba(fireC,190)))
        nvgFill(ctx)
        nvgRestore(ctx)
        nvgSave(ctx)
        nvgIntersectScissor(ctx, cx, cy-s, s, s*2)
        nvgBeginPath(ctx)
        nvgCircle(ctx, cx, cy, s*0.52)
        nvgFillPaint(ctx, nvgRadialGradient(ctx, cx+s*0.15, cy, s*0.05, s*0.52,
            nvgRGBA(200,235,255,230), rgba(iceC,190)))
        nvgFill(ctx)
        nvgRestore(ctx)
        nvgBeginPath(ctx)
        nvgCircle(ctx, cx, cy, s*0.16)
        nvgFillColor(ctx, nvgRGBA(255,255,255,210))
        nvgFill(ctx)
    end
end

-- ============================================================
-- 技能节点
-- ============================================================
local function drawSkillNode(ctx, skill, treeX, treeY, treeW, treeH)
    local cx = treeX + skill.x * treeW
    local cy = treeY + skill.y * treeH
    local r = 22
    local t = globalTime

    local isUnlocked = (skill.state == "unlocked")
    local isAvail = (skill.state == "available")
    local isLocked = (skill.state == "locked")

    local brC, brCDeep = getBranchColor(skill.branch)

    -- R7: 解锁节点 — 三层辉光，脉冲更强
    if isUnlocked then
        local pulse = 0.40 + 0.60 * math.sin(t * 2.0 + skill.id * 0.7)
        -- 最外层大光晕
        nvgBeginPath(ctx)
        nvgCircle(ctx, cx, cy, r * 3.5)
        nvgFillPaint(ctx, nvgRadialGradient(ctx, cx, cy, r*0.5, r*3.5,
            rgba(brC, math.floor(55 * pulse)), rgba(brC, 0)))
        nvgFill(ctx)
        -- 中层
        nvgBeginPath(ctx)
        nvgCircle(ctx, cx, cy, r * 2.0)
        nvgFillPaint(ctx, nvgRadialGradient(ctx, cx, cy, r*0.3, r*2.0,
            rgba(brC, math.floor(85 * pulse)), rgba(brC, 0)))
        nvgFill(ctx)
        -- 内层脉冲环（闪烁描边）
        nvgBeginPath(ctx)
        nvgCircle(ctx, cx, cy, r + 3 + pulse * 3)
        nvgStrokeColor(ctx, rgba(brC, math.floor(60 * pulse)))
        nvgStrokeWidth(ctx, 1.0 + pulse * 0.5)
        nvgStroke(ctx)
    end

    -- 可用：明显呼吸
    if isAvail then
        local pulse = 0.4 + 0.6 * math.sin(t * 2.2 + skill.id * 1.3)
        nvgBeginPath(ctx)
        nvgCircle(ctx, cx, cy, r * 1.8)
        nvgFillPaint(ctx, nvgRadialGradient(ctx, cx, cy, r*0.3, r*1.8,
            nvgRGBA(220,210,170, math.floor(40 * pulse)), nvgRGBA(220,210,170, 0)))
        nvgFill(ctx)
        nvgBeginPath(ctx)
        nvgCircle(ctx, cx, cy, r + 5)
        nvgStrokeColor(ctx, nvgRGBA(200,190,150, math.floor(60 + 50 * pulse)))
        nvgStrokeWidth(ctx, 0.9)
        nvgStroke(ctx)
    end

    -- 底座阴影
    nvgBeginPath(ctx)
    nvgCircle(ctx, cx + 1, cy + 3, r + 4)
    nvgFillPaint(ctx, nvgRadialGradient(ctx, cx+1, cy+3, r*0.3, r+4,
        nvgRGBA(0,0,0, isLocked and 80 or 130), nvgRGBA(0,0,0,0)))
    nvgFill(ctx)

    -- 节点主体
    nvgBeginPath(ctx)
    nvgCircle(ctx, cx, cy, r)
    if isLocked then
        -- R9: 锁定节点按分支染色（暗色调，不再全灰）
        local lkR, lkG, lkB = 52, 45, 40
        local lkR2, lkG2, lkB2 = 28, 23, 20
        if skill.branch == "fire" then
            lkR, lkG, lkB = 65, 38, 30
            lkR2, lkG2, lkB2 = 38, 18, 12
        elseif skill.branch == "ice" then
            lkR, lkG, lkB = 32, 42, 62
            lkR2, lkG2, lkB2 = 14, 20, 38
        elseif skill.branch == "fusion" then
            lkR, lkG, lkB = 48, 32, 58
            lkR2, lkG2, lkB2 = 28, 16, 35
        end
        nvgFillPaint(ctx, nvgRadialGradient(ctx, cx-r*0.25, cy-r*0.25, r*0.05, r,
            nvgRGBA(lkR, lkG, lkB, 240), nvgRGBA(lkR2, lkG2, lkB2, 230)))
    elseif isAvail then
        nvgFillPaint(ctx, nvgRadialGradient(ctx, cx-r*0.2, cy-r*0.2, r*0.1, r,
            nvgRGBA(115,105,88,245), nvgRGBA(72,65,54,235)))
    else
        local bgC = skill.branch == "fire" and {55,22,12} or
                    (skill.branch == "ice" and {12,28,55} or {35,18,50})
        nvgFillPaint(ctx, nvgRadialGradient(ctx, cx-r*0.2, cy-r*0.2, r*0.1, r,
            rgba(lerpC(bgC, {125,125,125}, 0.3), 245), rgba(bgC, 235)))
    end
    nvgFill(ctx)

    -- 边框
    nvgBeginPath(ctx)
    nvgCircle(ctx, cx, cy, r)
    if isUnlocked then
        nvgStrokePaint(ctx, nvgLinearGradient(ctx, cx-r, cy-r, cx+r, cy+r,
            rgba(brC, 225), rgba(brCDeep, 185)))
        nvgStrokeWidth(ctx, 2.5)
    elseif isAvail then
        nvgStrokeColor(ctx, nvgRGBA(195,180,145,165))
        nvgStrokeWidth(ctx, 1.8)
    else
        nvgStrokeColor(ctx, nvgRGBA(58,50,42,80))
        nvgStrokeWidth(ctx, 1.0)
    end
    nvgStroke(ctx)

    -- 解锁金色内环
    if isUnlocked then
        nvgBeginPath(ctx)
        nvgCircle(ctx, cx, cy, r - 3)
        nvgStrokeColor(ctx, rgba(C.goldMid, 70))
        nvgStrokeWidth(ctx, 0.7)
        nvgStroke(ctx)
    end

    -- 高光弧
    if not isLocked then
        nvgBeginPath(ctx)
        nvgArc(ctx, cx, cy, r-1.5, math.rad(210), math.rad(330), 2)
        nvgStrokeColor(ctx, nvgRGBA(255,255,255, isUnlocked and 80 or 40))
        nvgStrokeWidth(ctx, 1.2)
        nvgStroke(ctx)
    end

    -- R10: 已解锁节点 — 元素符文光环
    if isUnlocked then
        local runeAlpha = math.floor(40 + 25 * math.sin(t * 1.5 + skill.id * 0.9))
        local runeR = r + 6
        local runeCount = 6
        for ri = 1, runeCount do
            local ang = (ri / runeCount) * math.pi * 2 + t * 0.3 + skill.id
            local rx2 = cx + math.cos(ang) * runeR
            local ry2 = cy + math.sin(ang) * runeR
            -- 小菱形符文标记
            nvgBeginPath(ctx)
            local rs = 2.0
            nvgMoveTo(ctx, rx2, ry2 - rs)
            nvgLineTo(ctx, rx2 + rs, ry2)
            nvgLineTo(ctx, rx2, ry2 + rs)
            nvgLineTo(ctx, rx2 - rs, ry2)
            nvgClosePath(ctx)
            nvgFillColor(ctx, rgba(brC, runeAlpha))
            nvgFill(ctx)
        end
    end

    -- 图标
    if isLocked then
        -- R10: 精致锁头 — 更大锁体 + 钥匙孔 + 链环
        -- 锁体（圆角矩形，更大更厚实）
        nvgBeginPath(ctx)
        nvgRoundedRect(ctx, cx-7, cy-1, 14, 12, 2.5)
        nvgFillPaint(ctx, nvgLinearGradient(ctx, cx-7, cy-1, cx-7, cy+11,
            nvgRGBA(85,75,62,220), nvgRGBA(55,48,38,230)))
        nvgFill(ctx)
        nvgBeginPath(ctx)
        nvgRoundedRect(ctx, cx-7, cy-1, 14, 12, 2.5)
        nvgStrokeColor(ctx, nvgRGBA(110,95,75,120))
        nvgStrokeWidth(ctx, 0.8)
        nvgStroke(ctx)
        -- 锁环（更粗厚实的U形弧）
        nvgBeginPath(ctx)
        nvgArc(ctx, cx, cy-3, 6, math.rad(180), math.rad(360), 2)
        nvgStrokeColor(ctx, nvgRGBA(100,88,70,210))
        nvgStrokeWidth(ctx, 2.5)
        nvgStroke(ctx)
        -- 锁环高光
        nvgBeginPath(ctx)
        nvgArc(ctx, cx, cy-3, 6, math.rad(200), math.rad(280), 2)
        nvgStrokeColor(ctx, nvgRGBA(140,125,100,80))
        nvgStrokeWidth(ctx, 1.0)
        nvgStroke(ctx)
        -- 钥匙孔（倒水滴形）
        nvgBeginPath(ctx)
        nvgCircle(ctx, cx, cy+2, 2.2)
        nvgFillColor(ctx, nvgRGBA(25,20,15,220))
        nvgFill(ctx)
        nvgBeginPath(ctx)
        nvgMoveTo(ctx, cx-1.2, cy+3)
        nvgLineTo(ctx, cx, cy+7)
        nvgLineTo(ctx, cx+1.2, cy+3)
        nvgClosePath(ctx)
        nvgFillColor(ctx, nvgRGBA(25,20,15,200))
        nvgFill(ctx)
    elseif isAvail then
        nvgGlobalAlpha(ctx, 0.5)
        drawSkillIcon(ctx, cx, cy, r*2, skill.icon, skill.branch)
        nvgGlobalAlpha(ctx, 1.0)
    else
        drawSkillIcon(ctx, cx, cy, r*2, skill.icon, skill.branch)
    end

    -- 等级角标
    if isUnlocked and skill.level > 0 then
        local badgeX = cx + r * 0.6
        local badgeY = cy - r * 0.6
        nvgBeginPath(ctx)
        nvgCircle(ctx, badgeX, badgeY, 8)
        nvgFillPaint(ctx, nvgRadialGradient(ctx, badgeX, badgeY, 1, 8,
            rgba(C.goldLight, 240), rgba(C.goldMid, 210)))
        nvgFill(ctx)
        nvgFontFaceId(ctx, fontNormal)
        nvgFontSize(ctx, 10)
        nvgTextAlign(ctx, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
        nvgFillColor(ctx, nvgRGBA(50,30,10,240))
        nvgText(ctx, badgeX, badgeY, tostring(skill.level), nil)
    end

    -- 名称标签
    if fontNormal ~= -1 then
        nvgFontFaceId(ctx, fontNormal)
        nvgFontSize(ctx, 11)
        nvgTextAlign(ctx, NVG_ALIGN_CENTER + NVG_ALIGN_TOP)
        -- 文字阴影
        nvgFillColor(ctx, nvgRGBA(0,0,0, isLocked and 22 or 42))
        nvgText(ctx, cx+0.5, cy+r+6.5, skill.name, nil)
        local labelC = isUnlocked and C.textDark or (isAvail and {100,88,65} or {80,70,58})
        nvgFillColor(ctx, rgba(labelC, isLocked and 105 or (isAvail and 165 or 215)))
        nvgText(ctx, cx, cy+r+6, skill.name, nil)
    end
end

-- ============================================================
-- 技能树连线（含能量流动）
-- ============================================================
local function drawSkillLinks(ctx, treeX, treeY, treeW, treeH)
    for li, link in ipairs(LINKS) do
        local from = SKILLS[link[1]]
        local to = SKILLS[link[2]]
        local x1 = treeX + from.x * treeW
        local y1 = treeY + from.y * treeH
        local x2 = treeX + to.x * treeW
        local y2 = treeY + to.y * treeH
        local bothUnlocked = (from.state == "unlocked" and to.state == "unlocked")
        local oneUnlocked = (from.state == "unlocked" or to.state == "unlocked")
        local midY = (y1 + y2) * 0.5

        nvgBeginPath(ctx)
        nvgMoveTo(ctx, x1, y1)
        nvgBezierTo(ctx, x1, midY, x2, midY, x2, y2)

        if bothUnlocked then
            local brC = getBranchColor(from.branch)
            nvgStrokePaint(ctx, nvgLinearGradient(ctx, x1, y1, x2, y2,
                rgba(brC, 185), rgba(brC, 145)))
            nvgStrokeWidth(ctx, 2.8)
            nvgStroke(ctx)

            nvgBeginPath(ctx)
            nvgMoveTo(ctx, x1, y1)
            nvgBezierTo(ctx, x1, midY, x2, midY, x2, y2)
            nvgStrokePaint(ctx, nvgLinearGradient(ctx, x1, y1, x2, y2,
                rgba(brC, 50), rgba(brC, 28)))
            nvgStrokeWidth(ctx, 7.0)
            nvgStroke(ctx)

            -- R7: 双能量光点 + 光晕更大
            for pi = 0, 1 do
                local flowT = math.fmod(globalTime * 0.45 + li * 0.15 + pi * 0.5, 1.0)
                local mt = 1 - flowT
                local fpx = mt*mt*mt*x1 + 3*mt*mt*flowT*x1 + 3*mt*flowT*flowT*x2 + flowT*flowT*flowT*x2
                local fpy = mt*mt*mt*y1 + 3*mt*mt*flowT*midY + 3*mt*flowT*flowT*midY + flowT*flowT*flowT*y2
                -- 核心亮点
                nvgBeginPath(ctx)
                nvgCircle(ctx, fpx, fpy, 4.0)
                nvgFillPaint(ctx, nvgRadialGradient(ctx, fpx, fpy, 0.5, 4.0,
                    nvgRGBA(255,255,255,235), rgba(brC,0)))
                nvgFill(ctx)
                -- 外层光晕
                nvgBeginPath(ctx)
                nvgCircle(ctx, fpx, fpy, 12)
                nvgFillPaint(ctx, nvgRadialGradient(ctx, fpx, fpy, 1, 12,
                    rgba(brC, 75), rgba(brC, 0)))
                nvgFill(ctx)
            end
        elseif oneUnlocked then
            nvgStrokeColor(ctx, nvgRGBA(145,132,110,105))
            nvgStrokeWidth(ctx, 1.8)
            nvgStroke(ctx)
        else
            nvgStrokeColor(ctx, nvgRGBA(82,70,58,58))
            nvgStrokeWidth(ctx, 1.0)
            nvgStroke(ctx)
        end
    end
end

-- ============================================================
-- R4: 竖向分隔装饰 — 更华丽
-- ============================================================
local function drawVerticalDivider(ctx)
    local dx = L.pageX + L.pageW * 0.61
    local dy1 = L.pageY + 10
    local dy2 = L.pageY + L.pageH - 10

    -- 主线（双线效果）
    nvgBeginPath(ctx)
    nvgMoveTo(ctx, dx - 0.5, dy1 + 8)
    nvgLineTo(ctx, dx - 0.5, dy2 - 8)
    nvgStrokeColor(ctx, rgba(C.goldDark, 45))
    nvgStrokeWidth(ctx, 0.5)
    nvgStroke(ctx)
    nvgBeginPath(ctx)
    nvgMoveTo(ctx, dx + 0.5, dy1 + 8)
    nvgLineTo(ctx, dx + 0.5, dy2 - 8)
    nvgStrokeColor(ctx, rgba(C.goldDark, 35))
    nvgStrokeWidth(ctx, 0.5)
    nvgStroke(ctx)

    -- 上端菱形 + 圈
    nvgBeginPath(ctx)
    nvgMoveTo(ctx, dx, dy1)
    nvgLineTo(ctx, dx+5, dy1+7)
    nvgLineTo(ctx, dx, dy1+14)
    nvgLineTo(ctx, dx-5, dy1+7)
    nvgClosePath(ctx)
    nvgFillColor(ctx, rgba(C.goldDark, 65))
    nvgFill(ctx)
    nvgBeginPath(ctx)
    nvgCircle(ctx, dx, dy1+7, 2)
    nvgFillColor(ctx, rgba(C.goldMid, 75))
    nvgFill(ctx)

    -- 下端菱形 + 圈
    nvgBeginPath(ctx)
    nvgMoveTo(ctx, dx, dy2-14)
    nvgLineTo(ctx, dx+5, dy2-7)
    nvgLineTo(ctx, dx, dy2)
    nvgLineTo(ctx, dx-5, dy2-7)
    nvgClosePath(ctx)
    nvgFillColor(ctx, rgba(C.goldDark, 65))
    nvgFill(ctx)
    nvgBeginPath(ctx)
    nvgCircle(ctx, dx, dy2-7, 2)
    nvgFillColor(ctx, rgba(C.goldMid, 75))
    nvgFill(ctx)

    -- 中间装饰：菱形 + 两个小圆
    local midY = (dy1 + dy2) * 0.5
    nvgBeginPath(ctx)
    nvgMoveTo(ctx, dx, midY-5)
    nvgLineTo(ctx, dx+4, midY)
    nvgLineTo(ctx, dx, midY+5)
    nvgLineTo(ctx, dx-4, midY)
    nvgClosePath(ctx)
    nvgFillColor(ctx, rgba(C.goldDark, 55))
    nvgFill(ctx)
    for _, ofy in ipairs({-18, 18}) do
        nvgBeginPath(ctx)
        nvgCircle(ctx, dx, midY+ofy, 1.8)
        nvgFillColor(ctx, rgba(C.goldDark, 42))
        nvgFill(ctx)
    end
end

-- ============================================================
-- R4: 信息面板（底部内容上移确保可见）
-- ============================================================
local function drawInfoPanel(ctx)
    local ix, iy, iw, ih = L.infoX, L.infoY, L.infoW, L.infoH

    -- 面板背景
    nvgBeginPath(ctx)
    nvgRoundedRect(ctx, ix, iy, iw, ih, 5)
    nvgFillPaint(ctx, nvgLinearGradient(ctx, ix, iy, ix, iy+ih,
        nvgRGBA(178,162,128,205), nvgRGBA(158,142,108,218)))
    nvgFill(ctx)

    -- 嵌入阴影
    nvgBeginPath(ctx)
    nvgRect(ctx, ix-3, iy-2, iw+6, ih+5)
    nvgRoundedRect(ctx, ix, iy, iw, ih, 5)
    nvgPathWinding(ctx, NVG_HOLE)
    nvgFillPaint(ctx, nvgBoxGradient(ctx, ix, iy+1, iw, ih, 5, 6,
        nvgRGBA(0,0,0,55), nvgRGBA(0,0,0,0)))
    nvgFill(ctx)

    -- 双层金色边框
    nvgBeginPath(ctx)
    nvgRoundedRect(ctx, ix+1.5, iy+1.5, iw-3, ih-3, 4)
    nvgStrokeColor(ctx, rgba(C.goldDark, 65))
    nvgStrokeWidth(ctx, 0.8)
    nvgStroke(ctx)
    nvgBeginPath(ctx)
    nvgRoundedRect(ctx, ix+4, iy+4, iw-8, ih-8, 3)
    nvgStrokeColor(ctx, rgba(C.goldDark, 35))
    nvgStrokeWidth(ctx, 0.4)
    nvgStroke(ctx)

    if fontNormal == -1 then return end

    -- scissor 裁剪防溢出
    nvgSave(ctx)
    nvgIntersectScissor(ctx, ix, iy, iw, ih)

    local padX = 14
    local padTop = 10

    -- R8: 标题装饰框
    nvgFontFaceId(ctx, fontNormal)
    nvgFontSize(ctx, 14)
    nvgTextAlign(ctx, NVG_ALIGN_CENTER + NVG_ALIGN_TOP)
    local titleTxt = "技能详情"
    local titleTxtW = 56 -- 4个字约56px
    local titleBgX = ix + iw*0.5 - titleTxtW*0.5 - 8
    local titleBgY = iy + padTop - 2
    local titleBgW = titleTxtW + 16
    local titleBgH = 20
    -- R9: 标题衬底 — alpha 25→65，确保肉眼可见
    nvgBeginPath(ctx)
    nvgRoundedRect(ctx, titleBgX, titleBgY, titleBgW, titleBgH, 3)
    nvgFillColor(ctx, nvgRGBA(175, 148, 95, 65))
    nvgFill(ctx)
    -- R9: 标题装饰边框 — alpha 55→100，线宽 0.6→1.0
    nvgBeginPath(ctx)
    nvgRoundedRect(ctx, titleBgX, titleBgY, titleBgW, titleBgH, 3)
    nvgStrokeColor(ctx, rgba(C.goldDark, 100))
    nvgStrokeWidth(ctx, 1.0)
    nvgStroke(ctx)
    -- 标题文字
    nvgFillColor(ctx, rgba(C.textDark, 225))
    nvgText(ctx, ix + iw*0.5, iy + padTop, titleTxt, nil)

    -- R8: 更华丽的分隔线（双线 + 三菱形）
    local sepY = iy + padTop + 22
    -- R9: 上线加粗 — alpha 45→75，宽 0.4→0.7
    nvgBeginPath(ctx)
    nvgMoveTo(ctx, ix + padX, sepY - 1.5)
    nvgLineTo(ctx, ix + iw - padX, sepY - 1.5)
    nvgStrokeColor(ctx, rgba(C.goldDark, 75))
    nvgStrokeWidth(ctx, 0.7)
    nvgStroke(ctx)
    -- 下线
    nvgBeginPath(ctx)
    nvgMoveTo(ctx, ix + padX, sepY + 1.5)
    nvgLineTo(ctx, ix + iw - padX, sepY + 1.5)
    nvgStrokeColor(ctx, rgba(C.goldDark, 55))
    nvgStrokeWidth(ctx, 0.5)
    nvgStroke(ctx)
    -- R9: 中心菱形放大 — 4px→6px，alpha 65→110
    local sepCx = ix + iw * 0.5
    nvgBeginPath(ctx)
    nvgMoveTo(ctx, sepCx, sepY-6)
    nvgLineTo(ctx, sepCx+6, sepY)
    nvgLineTo(ctx, sepCx, sepY+6)
    nvgLineTo(ctx, sepCx-6, sepY)
    nvgClosePath(ctx)
    nvgFillColor(ctx, rgba(C.goldMid, 110))
    nvgFill(ctx)
    -- 中心菱形内部高光点
    nvgBeginPath(ctx)
    nvgCircle(ctx, sepCx, sepY, 1.5)
    nvgFillColor(ctx, rgba(C.goldLight, 130))
    nvgFill(ctx)
    -- R9: 两侧小菱形放大 — 2.5→4px，alpha 48→80
    for _, offX in ipairs({-26, 26}) do
        nvgBeginPath(ctx)
        nvgMoveTo(ctx, sepCx+offX, sepY-4)
        nvgLineTo(ctx, sepCx+offX+4, sepY)
        nvgLineTo(ctx, sepCx+offX, sepY+4)
        nvgLineTo(ctx, sepCx+offX-4, sepY)
        nvgClosePath(ctx)
        nvgFillColor(ctx, rgba(C.goldDark, 80))
        nvgFill(ctx)
    end

    -- 图标区域
    local iconCY = sepY + 30
    drawSkillIcon(ctx, ix + iw*0.5, iconCY, 50, "fire", "fire")

    -- 技能名
    local nameY = iconCY + 28
    nvgFontSize(ctx, 14)
    nvgTextAlign(ctx, NVG_ALIGN_CENTER + NVG_ALIGN_TOP)
    nvgFillColor(ctx, rgba(C.textDark, 235))
    nvgText(ctx, ix + iw*0.5, nameY, "火球术", nil)

    -- 等级
    nvgFontSize(ctx, 10)
    nvgFillColor(ctx, rgba(C.textDark, 170))
    nvgText(ctx, ix + iw*0.5, nameY + 18, "等级: 3/5", nil)

    -- 分隔
    local descSepY = nameY + 34
    nvgBeginPath(ctx)
    nvgMoveTo(ctx, ix + padX, descSepY)
    nvgLineTo(ctx, ix + iw - padX, descSepY)
    nvgStrokeColor(ctx, rgba(C.goldDark, 30))
    nvgStrokeWidth(ctx, 0.4)
    nvgStroke(ctx)

    -- 描述
    local descY = descSepY + 8
    nvgFontSize(ctx, 10)
    nvgTextAlign(ctx, NVG_ALIGN_LEFT + NVG_ALIGN_TOP)
    nvgFillColor(ctx, rgba(C.textDark, 175))
    nvgText(ctx, ix + padX, descY, "向目标投掷一枚火球，", nil)
    nvgText(ctx, ix + padX, descY + 14, "造成火焰伤害并引燃", nil)
    nvgText(ctx, ix + padX, descY + 28, "周围敌人。", nil)

    -- R9: 属性区装饰分隔线 — 加粗，alpha 提升
    local attrSepY = descY + 44
    nvgBeginPath(ctx)
    nvgMoveTo(ctx, ix + padX + 6, attrSepY)
    nvgLineTo(ctx, ix + iw - padX - 6, attrSepY)
    nvgStrokeColor(ctx, rgba(C.goldDark, 65))
    nvgStrokeWidth(ctx, 0.6)
    nvgStroke(ctx)
    -- 两端圆点（更大更亮）
    for _, dotX in ipairs({ix + padX + 6, ix + iw - padX - 6}) do
        nvgBeginPath(ctx)
        nvgCircle(ctx, dotX, attrSepY, 2.0)
        nvgFillColor(ctx, rgba(C.goldMid, 75))
        nvgFill(ctx)
    end
    -- 中心小菱形
    local attrSepCx = ix + iw * 0.5
    nvgBeginPath(ctx)
    nvgMoveTo(ctx, attrSepCx, attrSepY-3)
    nvgLineTo(ctx, attrSepCx+3, attrSepY)
    nvgLineTo(ctx, attrSepCx, attrSepY+3)
    nvgLineTo(ctx, attrSepCx-3, attrSepY)
    nvgClosePath(ctx)
    nvgFillColor(ctx, rgba(C.goldDark, 60))
    nvgFill(ctx)

    -- R9: 属性区衬底 — alpha 18→50，边框 22→48
    local attrY = attrSepY + 8
    local attrBgH = 48
    nvgBeginPath(ctx)
    nvgRoundedRect(ctx, ix + padX - 2, attrY - 3, iw - padX*2 + 4, attrBgH, 3)
    nvgFillColor(ctx, nvgRGBA(155, 135, 95, 50))
    nvgFill(ctx)
    nvgBeginPath(ctx)
    nvgRoundedRect(ctx, ix + padX - 2, attrY - 3, iw - padX*2 + 4, attrBgH, 3)
    nvgStrokeColor(ctx, rgba(C.goldDark, 48))
    nvgStrokeWidth(ctx, 0.5)
    nvgStroke(ctx)

    -- 属性文字（带小图标符号）
    nvgFontSize(ctx, 10)
    nvgTextAlign(ctx, NVG_ALIGN_LEFT + NVG_ALIGN_TOP)
    nvgFillColor(ctx, rgba(C.textDark, 170))
    nvgText(ctx, ix + padX + 2, attrY + 2, "伤害: 120-180", nil)
    nvgText(ctx, ix + padX + 2, attrY + 16, "法力消耗: 35", nil)
    nvgText(ctx, ix + padX + 2, attrY + 30, "冷却: 2.5秒", nil)

    -- R10: 技能需求区（填充下半区留白）
    local reqY = attrY + attrBgH + 10
    -- 分隔细线
    nvgBeginPath(ctx)
    nvgMoveTo(ctx, ix + padX + 10, reqY)
    nvgLineTo(ctx, ix + iw - padX - 10, reqY)
    nvgStrokeColor(ctx, rgba(C.goldDark, 45))
    nvgStrokeWidth(ctx, 0.5)
    nvgStroke(ctx)
    -- 小标题
    nvgFontFaceId(ctx, fontNormal)
    nvgFontSize(ctx, 9)
    nvgTextAlign(ctx, NVG_ALIGN_LEFT + NVG_ALIGN_TOP)
    nvgFillColor(ctx, rgba(C.textGold, 160))
    nvgText(ctx, ix + padX, reqY + 5, "▸ 需求", nil)
    nvgFontSize(ctx, 9)
    nvgFillColor(ctx, rgba(C.textDark, 140))
    nvgText(ctx, ix + padX + 4, reqY + 18, "等级 5  ·  火焰精通 II", nil)

    -- R10: 连锁效果区
    local chainY = reqY + 36
    nvgBeginPath(ctx)
    nvgMoveTo(ctx, ix + padX + 10, chainY)
    nvgLineTo(ctx, ix + iw - padX - 10, chainY)
    nvgStrokeColor(ctx, rgba(C.goldDark, 45))
    nvgStrokeWidth(ctx, 0.5)
    nvgStroke(ctx)
    nvgFontSize(ctx, 9)
    nvgFillColor(ctx, rgba(C.textGold, 160))
    nvgText(ctx, ix + padX, chainY + 5, "▸ 连锁", nil)
    nvgFillColor(ctx, rgba(C.textDark, 140))
    nvgText(ctx, ix + padX + 4, chainY + 18, "→ 烈焰冲击: 伤害+20%", nil)
    nvgText(ctx, ix + padX + 4, chainY + 31, "→ 火焰风暴: 解锁", nil)

    -- R4: 底部区域 — 技能点放最底部，法力条在上面，留 40px 余量
    local skillPtY = iy + ih - 22
    nvgFontSize(ctx, 11)
    nvgTextAlign(ctx, NVG_ALIGN_CENTER + NVG_ALIGN_TOP)
    nvgFillColor(ctx, rgba(C.textGold, 225))
    nvgText(ctx, ix + iw*0.5, skillPtY, "可用技能点: 3", nil)

    -- 法力条
    local barLabelY = skillPtY - 30
    nvgFontSize(ctx, 10)
    nvgTextAlign(ctx, NVG_ALIGN_LEFT + NVG_ALIGN_TOP)
    nvgFillColor(ctx, rgba(C.manaBlue, 200))
    nvgText(ctx, ix + padX, barLabelY, "法力", nil)
    nvgTextAlign(ctx, NVG_ALIGN_RIGHT + NVG_ALIGN_TOP)
    nvgFillColor(ctx, rgba(C.textDark, 170))
    nvgText(ctx, ix + iw - padX, barLabelY, "320/400", nil)

    local mBarY = barLabelY + 14
    local barW = iw - padX * 2
    local barH = 8

    nvgBeginPath(ctx)
    nvgRoundedRect(ctx, ix + padX, mBarY, barW, barH, 3)
    nvgFillColor(ctx, nvgRGBA(30,25,18,180))
    nvgFill(ctx)

    nvgBeginPath(ctx)
    nvgRoundedRect(ctx, ix + padX, mBarY, barW * 0.8, barH, 3)
    nvgFillPaint(ctx, nvgLinearGradient(ctx, ix+padX, mBarY, ix+padX, mBarY+barH,
        rgba(C.manaBlue, 230), rgba(C.manaDark, 220)))
    nvgFill(ctx)

    -- 条高光
    nvgSave(ctx)
    nvgIntersectScissor(ctx, ix+padX, mBarY, barW*0.8, barH*0.4)
    nvgBeginPath(ctx)
    nvgRoundedRect(ctx, ix+padX, mBarY, barW*0.8, barH, 3)
    nvgFillColor(ctx, nvgRGBA(255,255,255,45))
    nvgFill(ctx)
    nvgRestore(ctx)

    nvgRestore(ctx) -- 恢复 scissor
end

-- ============================================================
-- R4: 星尘粒子（更大更亮）
-- ============================================================
local PARTICLES = {}
local function initParticles(count, logW, logH)
    if #PARTICLES >= count then return end
    for i = 1, count do
        PARTICLES[i] = {
            x = hash(i*73) * logW, y = hash(i*131) * logH,
            vx = (hash(i*47)-0.5) * 8, vy = (hash(i*89)-0.5) * 6 - 3,
            r = 1.5 + hash(i*37) * 3.0, -- R7: 更大半径
            life = hash(i*113),
            speed = 0.3 + hash(i*151) * 0.7,
            bright = 0.6 + hash(i*199) * 0.4, -- R7: 最低亮度提高
        }
    end
end

local function drawParticles(ctx, logW, logH)
    for _, p in ipairs(PARTICLES) do
        p.life = p.life + 0.016 * p.speed * 0.15
        if p.life > 1 then
            p.life = 0
            p.x = hash(math.floor(globalTime*100 + p.vx*37)) * logW
            p.y = hash(math.floor(globalTime*100 + p.vy*53)) * logH
        end
        local alpha = math.sin(p.life * math.pi) * 0.85
        local x2 = p.x + math.sin(globalTime * p.speed + p.vx) * 20
        local y2 = p.y + math.cos(globalTime * p.speed * 0.7 + p.vy) * 14

        -- R7: 外层光晕更大更亮
        nvgBeginPath(ctx)
        nvgCircle(ctx, x2, y2, p.r * 3.0 * alpha)
        nvgFillPaint(ctx, nvgRadialGradient(ctx, x2, y2, 0, p.r*3.0,
            nvgRGBA(C.starDust[1],C.starDust[2],C.starDust[3], math.floor(55*alpha*p.bright)),
            nvgRGBA(C.starDust[1],C.starDust[2],C.starDust[3], 0)))
        nvgFill(ctx)

        -- 核心
        nvgBeginPath(ctx)
        nvgCircle(ctx, x2, y2, p.r * alpha)
        nvgFillPaint(ctx, nvgRadialGradient(ctx, x2, y2, 0, p.r*1.2,
            nvgRGBA(C.starDust[1],C.starDust[2],C.starDust[3], math.floor(110*alpha*p.bright)),
            nvgRGBA(C.starDust[1],C.starDust[2],C.starDust[3], 0)))
        nvgFill(ctx)
    end
end

-- ============================================================
-- R4: 书框皮革缝线装饰
-- ============================================================
local function drawLeatherStitching(ctx, bx, by, bw, bh, spineW)
    nvgSave(ctx)
    nvgIntersectScissor(ctx, bx+spineW, by, bw-spineW, bh)

    local inset = 10
    local sx = bx + spineW + inset
    local sy = by + inset
    local sw = bw - spineW - inset * 2
    local sh = bh - inset * 2

    -- R6: 缝线双色（暗线+亮线模拟真实针脚立体感）
    local dashLen = 7
    local gapLen = 5
    local stitchW = 1.8

    -- 缝线绘制辅助 — 双色立体缝线
    local function drawStitchLine(x1, y1, x2, y2, isHoriz)
        local len = isHoriz and math.abs(x2-x1) or math.abs(y2-y1)
        local steps = math.floor(len / (dashLen + gapLen))
        local offX = isHoriz and 0 or 0.7   -- 亮线偏移方向
        local offY = isHoriz and 0.7 or 0    -- 亮线偏移方向
        for i = 0, steps do
            local t0 = i * (dashLen + gapLen) / len
            local t1 = math.min(1, (i * (dashLen + gapLen) + dashLen) / len)
            local ax = lerp(x1, x2, t0)
            local ay = lerp(y1, y2, t0)
            local bxx = lerp(x1, x2, t1)
            local byy = lerp(y1, y2, t1)
            -- 暗线（阴影面）
            nvgBeginPath(ctx)
            nvgMoveTo(ctx, ax + offX, ay + offY)
            nvgLineTo(ctx, bxx + offX, byy + offY)
            nvgStrokeColor(ctx, nvgRGBA(45, 28, 8, 160))
            nvgStrokeWidth(ctx, stitchW)
            nvgStroke(ctx)
            -- 亮线（受光面）
            nvgBeginPath(ctx)
            nvgMoveTo(ctx, ax, ay)
            nvgLineTo(ctx, bxx, byy)
            nvgStrokeColor(ctx, nvgRGBA(185, 145, 75, 170))
            nvgStrokeWidth(ctx, stitchW)
            nvgStroke(ctx)
            -- 针孔（两端深色圆点）
            for _, pt in ipairs({{ax, ay}, {bxx, byy}}) do
                nvgBeginPath(ctx)
                nvgCircle(ctx, pt[1], pt[2], 1.2)
                nvgFillColor(ctx, nvgRGBA(20, 10, 2, 155))
                nvgFill(ctx)
            end
        end
    end

    -- 四条边缝线
    drawStitchLine(sx, sy, sx+sw, sy, true)       -- 顶边
    drawStitchLine(sx, sy+sh, sx+sw, sy+sh, true)  -- 底边
    drawStitchLine(sx, sy, sx, sy+sh, false)       -- 左边
    drawStitchLine(sx+sw, sy, sx+sw, sy+sh, false) -- 右边

    -- R5: 四角金属角铁 — 2倍大(30px)，高alpha
    local cpSize = 30
    local cpCorners = {{sx,sy,1,1}, {sx+sw,sy,-1,1}, {sx,sy+sh,1,-1}, {sx+sw,sy+sh,-1,-1}}
    for _, cp in ipairs(cpCorners) do
        local cpx, cpy, dirx, diry = cp[1], cp[2], cp[3], cp[4]
        -- 角铁阴影
        nvgBeginPath(ctx)
        nvgMoveTo(ctx, cpx + dirx*2, cpy + diry*2)
        nvgLineTo(ctx, cpx + dirx*(cpSize+2), cpy + diry*2)
        nvgLineTo(ctx, cpx + dirx*(cpSize*0.6+2), cpy + diry*(cpSize*0.4+2))
        nvgLineTo(ctx, cpx + dirx*(cpSize*0.4+2), cpy + diry*(cpSize*0.6+2))
        nvgLineTo(ctx, cpx + dirx*2, cpy + diry*(cpSize+2))
        nvgClosePath(ctx)
        nvgFillColor(ctx, nvgRGBA(0, 0, 0, 85))
        nvgFill(ctx)

        -- 角铁主体 (L形金属板)
        nvgBeginPath(ctx)
        nvgMoveTo(ctx, cpx, cpy)
        nvgLineTo(ctx, cpx + dirx*cpSize, cpy)
        nvgLineTo(ctx, cpx + dirx*cpSize, cpy + diry*cpSize*0.3)
        nvgLineTo(ctx, cpx + dirx*cpSize*0.3, cpy + diry*cpSize*0.3)
        nvgLineTo(ctx, cpx + dirx*cpSize*0.3, cpy + diry*cpSize)
        nvgLineTo(ctx, cpx, cpy + diry*cpSize)
        nvgClosePath(ctx)
        nvgFillPaint(ctx, nvgLinearGradient(ctx, cpx, cpy,
            cpx+dirx*cpSize*0.5, cpy+diry*cpSize*0.5,
            rgba(C.goldLight, 210), rgba(C.goldDark, 170)))
        nvgFill(ctx)

        -- 角铁高光三角
        nvgBeginPath(ctx)
        nvgMoveTo(ctx, cpx + dirx*2, cpy + diry*2)
        nvgLineTo(ctx, cpx + dirx*cpSize*0.8, cpy + diry*2)
        nvgLineTo(ctx, cpx + dirx*cpSize*0.3, cpy + diry*cpSize*0.22)
        nvgClosePath(ctx)
        nvgFillColor(ctx, nvgRGBA(255,255,255, 65))
        nvgFill(ctx)

        -- 边缘高光线
        nvgBeginPath(ctx)
        nvgMoveTo(ctx, cpx + dirx*1, cpy + diry*1)
        nvgLineTo(ctx, cpx + dirx*(cpSize-1), cpy + diry*1)
        nvgStrokeColor(ctx, nvgRGBA(255, 240, 200, 80))
        nvgStrokeWidth(ctx, 0.7)
        nvgStroke(ctx)
        nvgBeginPath(ctx)
        nvgMoveTo(ctx, cpx + dirx*1, cpy + diry*1)
        nvgLineTo(ctx, cpx + dirx*1, cpy + diry*(cpSize-1))
        nvgStrokeColor(ctx, nvgRGBA(255, 240, 200, 60))
        nvgStrokeWidth(ctx, 0.7)
        nvgStroke(ctx)

        -- 两颗铆钉（沿L形两臂各一颗）
        local rivets = {
            {cpx + dirx*cpSize*0.6, cpy + diry*cpSize*0.15},
            {cpx + dirx*cpSize*0.15, cpy + diry*cpSize*0.6},
        }
        for _, rv in ipairs(rivets) do
            -- 铆钉阴影
            nvgBeginPath(ctx)
            nvgCircle(ctx, rv[1]+0.5, rv[2]+0.5, 2.8)
            nvgFillColor(ctx, nvgRGBA(0,0,0,80))
            nvgFill(ctx)
            -- 铆钉主体
            nvgBeginPath(ctx)
            nvgCircle(ctx, rv[1], rv[2], 2.5)
            nvgFillPaint(ctx, nvgRadialGradient(ctx, rv[1]-0.6, rv[2]-0.6, 0.4, 2.5,
                rgba(C.goldLight, 235), rgba(C.goldDark, 195)))
            nvgFill(ctx)
            -- 铆钉高光点
            nvgBeginPath(ctx)
            nvgCircle(ctx, rv[1]-0.6, rv[2]-0.6, 1.0)
            nvgFillColor(ctx, nvgRGBA(255,255,255,90))
            nvgFill(ctx)
        end
    end

    nvgRestore(ctx)
end

-- ============================================================
-- 主渲染
-- ============================================================
local function drawSpellbook(ctx, logW, logH)
    recalcLayout(logW, logH)
    local t = globalTime
    initParticles(50, logW, logH)

    -- 层1: 背景
    nvgBeginPath(ctx)
    nvgRect(ctx, 0, 0, logW, logH)
    nvgFillPaint(ctx, nvgLinearGradient(ctx, 0, 0, 0, logH,
        rgba(C.bgTop), rgba(C.bgBottom)))
    nvgFill(ctx)

    -- R4: 星尘粒子画在背景上（更早渲染，让书遮挡）
    drawParticles(ctx, logW, logH)

    -- 魔法环境光
    nvgBeginPath(ctx)
    nvgRect(ctx, 0, 0, logW, logH)
    nvgFillPaint(ctx, nvgRadialGradient(ctx, logW*0.42, logH*0.25, 0, logW*0.5,
        nvgRGBA(60,50,130,22), nvgRGBA(0,0,0,0)))
    nvgFill(ctx)

    local bx, by, bw, bh = L.bx, L.by, L.bw, L.bh
    local spineW = L.spineW

    -- 层2: 书本外阴影（更深）
    nvgBeginPath(ctx)
    nvgRect(ctx, bx-50, by-35, bw+100, bh+80)
    nvgRoundedRect(ctx, bx, by, bw, bh, 5)
    nvgPathWinding(ctx, NVG_HOLE)
    nvgFillPaint(ctx, nvgBoxGradient(ctx, bx+3, by+8, bw, bh, 5, 40,
        nvgRGBA(0,0,0,225), nvgRGBA(0,0,0,0)))
    nvgFill(ctx)

    -- 层3: 书脊
    nvgBeginPath(ctx)
    nvgRoundedRect(ctx, bx, by, spineW+5, bh, 5)
    nvgFillPaint(ctx, nvgLinearGradient(ctx, bx, by, bx+spineW, by,
        rgba(C.spineDark), rgba(C.spineMid)))
    nvgFill(ctx)

    nvgBeginPath(ctx)
    nvgMoveTo(ctx, bx+spineW, by+8)
    nvgLineTo(ctx, bx+spineW, by+bh-8)
    nvgStrokeColor(ctx, nvgRGBA(0,0,0,95))
    nvgStrokeWidth(ctx, 1.0)
    nvgStroke(ctx)
    nvgBeginPath(ctx)
    nvgMoveTo(ctx, bx+spineW+1, by+8)
    nvgLineTo(ctx, bx+spineW+1, by+bh-8)
    nvgStrokeColor(ctx, nvgRGBA(135,95,48,48))
    nvgStrokeWidth(ctx, 0.5)
    nvgStroke(ctx)

    for i = 1, 4 do
        local sy = by + bh * (i / 5)
        nvgBeginPath(ctx)
        nvgRoundedRect(ctx, bx+3, sy-3, spineW-4, 6, 2)
        nvgFillPaint(ctx, nvgLinearGradient(ctx, bx+3, sy-3, bx+3, sy+3,
            rgba(C.coverLight, 115), rgba(C.coverDark, 95)))
        nvgFill(ctx)
    end

    -- 封面主体
    nvgBeginPath(ctx)
    nvgRoundedRect(ctx, bx+spineW-2, by, bw-spineW+2, bh, 4)
    nvgFillPaint(ctx, nvgLinearGradient(ctx, bx+spineW, by, bx+spineW, by+bh,
        rgba(C.coverMid), rgba(C.coverDark)))
    nvgFill(ctx)

    -- 皮革颗粒（R4: 更明显）
    nvgSave(ctx)
    nvgIntersectScissor(ctx, bx+spineW, by, bw-spineW, bh)
    -- R8: 皮革颗粒更密更大（密度提高50%，半径增大）
    local dC = math.floor((bw-spineW) * bh / 60)
    for i = 1, dC do
        local dx = bx + spineW + hash(i*73+331) * (bw-spineW)
        local dy = by + hash(i*131+443) * bh
        local dr = 0.5 + hash(i*47+557) * 0.7
        nvgBeginPath(ctx)
        nvgCircle(ctx, dx, dy, dr)
        nvgFillColor(ctx, hash(i*89+661)>0.5 and nvgRGBA(100,65,35,50) or nvgRGBA(15,8,2,52))
        nvgFill(ctx)
    end

    -- R8: 皮革划痕线 — 短浅斜线，模拟使用磨损
    nvgStrokeWidth(ctx, 0.6)
    for i = 1, 18 do
        local sx1 = bx + spineW + hash(i*271+11) * (bw-spineW-10) + 5
        local sy1 = by + hash(i*283+13) * (bh-10) + 5
        local sLen = 8 + hash(i*293+17) * 18
        local sAngle = hash(i*307+19) * math.pi
        nvgBeginPath(ctx)
        nvgMoveTo(ctx, sx1, sy1)
        nvgLineTo(ctx, sx1 + math.cos(sAngle)*sLen, sy1 + math.sin(sAngle)*sLen)
        nvgStrokeColor(ctx, nvgRGBA(25, 12, 4, 35 + math.floor(hash(i*311)*25)))
        nvgStroke(ctx)
    end

    -- sin 波纹（皮革纹理波浪）
    nvgStrokeWidth(ctx, 0.5)
    for i = 1, math.floor(bh / 5) do
        local ly = by + i*4 + hash(i*31+7)*3
        nvgBeginPath(ctx)
        nvgMoveTo(ctx, bx+spineW+3, ly)
        for dx2 = bx+spineW+3, bx+bw-3, 8 do
            nvgLineTo(ctx, dx2, ly + math.sin(dx2*0.03 + i*0.7) * 0.7)
        end
        nvgStrokeColor(ctx, nvgRGBA(0,0,0, 12 + math.floor(hash(i*67+13)*15)))
        nvgStroke(ctx)
    end

    -- R5: 封面光源更强 (alpha 75)
    nvgBeginPath(ctx)
    nvgRect(ctx, bx+spineW, by, bw-spineW, bh)
    nvgFillPaint(ctx, nvgRadialGradient(ctx, bx+spineW+bw*0.12, by+bh*0.06,
        0, bw*0.4,
        nvgRGBA(255,232,190,75), nvgRGBA(255,232,190,0)))
    nvgFill(ctx)

    -- R6: 封面浮雕纹章 — alpha 翻倍，线宽加粗
    local embX = bx + spineW + (bw-spineW)*0.5
    local embY = by + bh * 0.18
    local embR = math.min(bw-spineW, bh) * 0.10
    -- 外圈
    nvgBeginPath(ctx)
    nvgCircle(ctx, embX, embY, embR)
    nvgStrokeColor(ctx, rgba(C.goldDark, 110))
    nvgStrokeWidth(ctx, 1.8)
    nvgStroke(ctx)
    -- 内圈
    nvgBeginPath(ctx)
    nvgCircle(ctx, embX, embY, embR*0.65)
    nvgStrokeColor(ctx, rgba(C.goldDark, 90))
    nvgStrokeWidth(ctx, 1.2)
    nvgStroke(ctx)
    -- 十字射线
    for i = 0, 3 do
        local a = i * math.pi / 2
        nvgBeginPath(ctx)
        nvgMoveTo(ctx, embX + math.cos(a)*embR*0.25, embY + math.sin(a)*embR*0.25)
        nvgLineTo(ctx, embX + math.cos(a)*embR*0.9, embY + math.sin(a)*embR*0.9)
        nvgStrokeColor(ctx, rgba(C.goldDark, 85))
        nvgStrokeWidth(ctx, 1.2)
        nvgStroke(ctx)
    end
    -- 斜十字
    for i = 0, 3 do
        local a = i * math.pi / 2 + math.pi / 4
        nvgBeginPath(ctx)
        nvgMoveTo(ctx, embX + math.cos(a)*embR*0.35, embY + math.sin(a)*embR*0.35)
        nvgLineTo(ctx, embX + math.cos(a)*embR*0.7, embY + math.sin(a)*embR*0.7)
        nvgStrokeColor(ctx, rgba(C.goldDark, 65))
        nvgStrokeWidth(ctx, 0.8)
        nvgStroke(ctx)
    end
    -- 中心宝石
    nvgBeginPath(ctx)
    nvgCircle(ctx, embX, embY, 3)
    nvgFillPaint(ctx, nvgRadialGradient(ctx, embX-0.5, embY-0.5, 0.5, 3,
        rgba(C.goldLight, 140), rgba(C.goldDark, 100)))
    nvgFill(ctx)

    nvgRestore(ctx)

    -- R4: 皮革缝线 + 金属角铁
    drawLeatherStitching(ctx, bx, by, bw, bh, spineW)

    -- 金属扣
    local claspX = bx + bw - 9
    local claspY = by + bh * 0.5
    nvgBeginPath(ctx)
    nvgRoundedRect(ctx, claspX-4, claspY-15, 9, 30, 3)
    nvgFillColor(ctx, nvgRGBA(0,0,0,85))
    nvgFill(ctx)
    nvgBeginPath(ctx)
    nvgRoundedRect(ctx, claspX-5, claspY-16, 9, 32, 3)
    nvgFillPaint(ctx, nvgLinearGradient(ctx, claspX-5, claspY-16, claspX+4, claspY-16,
        rgba(C.goldLight,225), rgba(C.goldDark,205)))
    nvgFill(ctx)
    nvgBeginPath(ctx)
    nvgRoundedRect(ctx, claspX-4, claspY-14, 3, 28, 2)
    nvgFillColor(ctx, nvgRGBA(255,255,255,45))
    nvgFill(ctx)
    for _, soy in ipairs({-10, 10}) do
        nvgBeginPath(ctx)
        nvgCircle(ctx, claspX, claspY+soy, 2)
        nvgFillPaint(ctx, nvgRadialGradient(ctx, claspX-0.5, claspY+soy-0.5, 0.3, 2,
            rgba(C.goldLight,205), rgba(C.goldDark,165)))
        nvgFill(ctx)
    end

    -- 层4: 羊皮纸
    local px, py, pw, ph = L.pageX, L.pageY, L.pageW, L.pageH
    -- 页面外阴影
    nvgBeginPath(ctx)
    nvgRect(ctx, px-5, py-4, pw+10, ph+8)
    nvgRoundedRect(ctx, px, py, pw, ph, 3)
    nvgPathWinding(ctx, NVG_HOLE)
    nvgFillPaint(ctx, nvgBoxGradient(ctx, px, py+2, pw, ph, 3, 10,
        nvgRGBA(0,0,0,140), nvgRGBA(0,0,0,0)))
    nvgFill(ctx)

    drawParchmentTexture(ctx, px, py, pw, ph)
    drawParchmentLight(ctx, px, py, pw, ph)
    drawBurntEdges(ctx, px, py, pw, ph)
    drawPageInnerShadow(ctx, px, py, pw, ph)

    -- R7: 羊皮纸鎏金边框（四边 1px 金色描边，增加精致感）
    nvgBeginPath(ctx)
    nvgRoundedRect(ctx, px+1, py+1, pw-2, ph-2, 2)
    nvgStrokeColor(ctx, rgba(C.goldDark, 75))
    nvgStrokeWidth(ctx, 1.0)
    nvgStroke(ctx)
    -- 内层更细的亮金线
    nvgBeginPath(ctx)
    nvgRoundedRect(ctx, px+3, py+3, pw-6, ph-6, 1)
    nvgStrokeColor(ctx, rgba(C.goldLight, 40))
    nvgStrokeWidth(ctx, 0.5)
    nvgStroke(ctx)

    -- 折角
    local foldSize = 18
    nvgBeginPath(ctx)
    nvgMoveTo(ctx, px+pw-foldSize, py+ph)
    nvgLineTo(ctx, px+pw, py+ph-foldSize)
    nvgLineTo(ctx, px+pw, py+ph)
    nvgClosePath(ctx)
    nvgFillColor(ctx, rgba(C.coverMid, 195))
    nvgFill(ctx)
    nvgBeginPath(ctx)
    nvgMoveTo(ctx, px+pw-foldSize-4, py+ph)
    nvgLineTo(ctx, px+pw, py+ph-foldSize-4)
    nvgLineTo(ctx, px+pw-foldSize, py+ph)
    nvgClosePath(ctx)
    nvgFillColor(ctx, nvgRGBA(0,0,0,35))
    nvgFill(ctx)

    -- 层5: 标题
    if fontNormal ~= -1 then
        nvgFontFaceId(ctx, fontNormal)
        nvgFontSize(ctx, 18)
        local titleCX = L.treeX + L.treeW * 0.5
        nvgTextAlign(ctx, NVG_ALIGN_CENTER + NVG_ALIGN_TOP)
        nvgFillColor(ctx, nvgRGBA(255,255,255,22))
        nvgText(ctx, titleCX, py+11, "元素魔法", nil)
        nvgFillColor(ctx, rgba(C.textDark, 225))
        nvgText(ctx, titleCX, py+12, "元素魔法", nil)

        local titleLineY = py + 34
        nvgBeginPath(ctx)
        nvgMoveTo(ctx, titleCX-65, titleLineY)
        nvgLineTo(ctx, titleCX+65, titleLineY)
        nvgStrokeColor(ctx, rgba(C.goldDark, 60))
        nvgStrokeWidth(ctx, 0.6)
        nvgStroke(ctx)
        for _, ddx in ipairs({-65, 65}) do
            nvgBeginPath(ctx)
            nvgCircle(ctx, titleCX+ddx, titleLineY, 2)
            nvgFillColor(ctx, rgba(C.goldDark, 60))
            nvgFill(ctx)
        end
        nvgBeginPath(ctx)
        nvgMoveTo(ctx, titleCX, titleLineY-3.5)
        nvgLineTo(ctx, titleCX+3.5, titleLineY)
        nvgLineTo(ctx, titleCX, titleLineY+3.5)
        nvgLineTo(ctx, titleCX-3.5, titleLineY)
        nvgClosePath(ctx)
        nvgFillColor(ctx, rgba(C.goldMid, 68))
        nvgFill(ctx)
    end

    -- 层6: 连线
    nvgSave(ctx)
    nvgIntersectScissor(ctx, L.treeX-10, L.treeY-10, L.treeW+20, L.treeH+20)
    drawSkillLinks(ctx, L.treeX, L.treeY, L.treeW, L.treeH)
    nvgRestore(ctx)

    -- 层7: 节点
    nvgSave(ctx)
    nvgIntersectScissor(ctx, L.treeX-30, L.treeY-30, L.treeW+60, L.treeH+60)
    for _, skill in ipairs(SKILLS) do
        drawSkillNode(ctx, skill, L.treeX, L.treeY, L.treeW, L.treeH)
    end
    nvgRestore(ctx)

    -- 层7.5: 分隔线
    drawVerticalDivider(ctx)

    -- 层7.8: R6 卷草花饰 (四角装饰，尺寸加大)
    local flourishSize = 65
    local fInset = 14
    nvgSave(ctx)
    nvgIntersectScissor(ctx, px, py, pw, ph)
    drawCornerFlourish(ctx, px+fInset, py+fInset, 1, 1, flourishSize)
    drawCornerFlourish(ctx, px+pw-fInset, py+fInset, -1, 1, flourishSize)
    drawCornerFlourish(ctx, px+fInset, py+ph-fInset, 1, -1, flourishSize)
    drawCornerFlourish(ctx, px+pw-fInset, py+ph-fInset, -1, -1, flourishSize)
    nvgRestore(ctx)

    -- 层8: 符文（R5: size 24，glow更亮）
    local runeR = 24
    local rm = 32
    local rps = {
        {px+rm, py+rm, C.runeGlowWarm, 1.0},
        {px+pw-rm, py+rm, C.runeGlow, 0.95},
        {px+rm, py+ph-rm, C.runeGlow, 0.90},
        {px+pw-rm, py+ph-rm, C.runeGlowWarm, 0.95},
    }
    for _, rp in ipairs(rps) do
        drawRune(ctx, rp[1], rp[2], runeR, rp[3], rp[4])
    end

    -- 层9: 信息面板
    drawInfoPanel(ctx)

    -- 层10: 暗角
    local va = 115
    local vw = logW * 0.22
    local vh = logH * 0.22
    nvgBeginPath(ctx)
    nvgRect(ctx, 0, 0, vw, logH)
    nvgFillPaint(ctx, nvgLinearGradient(ctx, 0, 0, vw, 0,
        nvgRGBA(0,0,0,va), nvgRGBA(0,0,0,0)))
    nvgFill(ctx)
    nvgBeginPath(ctx)
    nvgRect(ctx, logW-vw, 0, vw, logH)
    nvgFillPaint(ctx, nvgLinearGradient(ctx, logW-vw, 0, logW, 0,
        nvgRGBA(0,0,0,0), nvgRGBA(0,0,0,va)))
    nvgFill(ctx)
    nvgBeginPath(ctx)
    nvgRect(ctx, 0, 0, logW, vh)
    nvgFillPaint(ctx, nvgLinearGradient(ctx, 0, 0, 0, vh,
        nvgRGBA(0,0,0,va), nvgRGBA(0,0,0,0)))
    nvgFill(ctx)
    nvgBeginPath(ctx)
    nvgRect(ctx, 0, logH-vh, logW, vh)
    nvgFillPaint(ctx, nvgLinearGradient(ctx, 0, logH-vh, 0, logH,
        nvgRGBA(0,0,0,0), nvgRGBA(0,0,0,va)))
    nvgFill(ctx)
end

-- ============================================================
-- 引擎生命周期
-- ============================================================
function Start()
    SampleStart()
    vg = nvgCreate(1)
    if not vg then print("ERROR: NanoVG context failed") return end
    fontNormal = nvgCreateFont(vg, "sans", "Fonts/MiSans-Regular.ttf")
    SampleInitMouseMode(MM_FREE)
    SubscribeToEvent(vg, "NanoVGRender", "HandleRender")
end

function Stop()
    if vg then nvgDelete(vg) vg = nil end
end

---@param eventType string
---@param eventData VariantMap
function HandleRender(eventType, eventData)
    if not vg then return end
    globalTime = GetTime():GetElapsedTime()
    local g = GetGraphics()
    local pw, ph = g:GetWidth(), g:GetHeight()
    local dpr = g:GetDPR()
    nvgBeginFrame(vg, pw, ph, dpr)
    drawSpellbook(vg, pw / dpr, ph / dpr)
    nvgEndFrame(vg)
end

function GetScreenJoystickPatchString()
    return "<patch><add sel=\"/element/element[./attribute[@name='Name' and @value='Hat0']]\"><attribute name=\"Is Visible\" value=\"false\" /></add></patch>"
end
