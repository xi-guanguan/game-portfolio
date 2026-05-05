-- ============================================================================
-- core/DrawingMachine.lua - 画图机核心：16层NanoVG程序化渲染管线
-- 基于37张参考素材的画法学习，纯NanoVG程序化绘制
-- v2.2 - 5种分析级噪声纹理 + L8微纹理 + L9色调微变
-- v2.3 - 新增九宫格/平铺/拉伸纹理面板渲染 + 叠色 API
-- v2.4 - 双管线统一参数系统 + RenderAuto + 纹理面板预设
-- v4.0 - 6个全新渲染层(L10-L15)：对角光扫、四角辉光、暗角、扫描线、边缘柔化、对角渐变
-- ============================================================================

local M = {}

-- ============================================================================
-- 数据子模块 → core.DrawingMachineData (预设/参数/纹理注册表)
-- ============================================================================
local Data = require("core.DrawingMachineData")

-- 挂载数据到 M（外部通过 DM.PRESETS / DM.TEXTURE_CATALOG 等访问）
M.DEFAULT_PARAMS     = Data.DEFAULT_PARAMS
M.TEXTURE_LIB        = Data.TEXTURE_LIB
M.BORDER_TEX_LIB     = Data.BORDER_TEX_LIB
M.PARAM_GROUPS       = Data.PARAM_GROUPS
M.PARAM_META         = Data.PARAM_META
M.PRESETS            = Data.PRESETS
M.RENDER_MODES       = Data.RENDER_MODES
M.RENDER_MODE_LABELS = Data.RENDER_MODE_LABELS
M.TEXTURE_CATALOG    = Data.TEXTURE_CATALOG

-- 内部本地引用（渲染函数使用）
local TEXTURE_LIB    = Data.TEXTURE_LIB
local BORDER_TEX_LIB = Data.BORDER_TEX_LIB
local TEXTURE_PATHS  = Data.TEXTURE_PATHS
local TEXTURE_SIZES  = Data.TEXTURE_SIZES

-- ============================================================================
-- HueTone 色彩系统
-- ============================================================================

--- HSB → RGB 转换
---@param hue number 色相 0~360
---@param sat number 饱和度 0~100
---@param bright number 明度 0~100
---@return number r, number g, number b (0~255)
function M.HueTone(hue, sat, bright)
    local s = sat / 100
    local v = bright / 100
    if s <= 0 then
        local c = math.floor(v * 255)
        return c, c, c
    end
    local h = (hue % 360) / 60
    local i = math.floor(h)
    local f = h - i
    local p = v * (1 - s)
    local q = v * (1 - s * f)
    local t = v * (1 - s * (1 - f))
    local r, g, b
    if i == 0 then     r, g, b = v, t, p
    elseif i == 1 then r, g, b = q, v, p
    elseif i == 2 then r, g, b = p, v, t
    elseif i == 3 then r, g, b = p, q, v
    elseif i == 4 then r, g, b = t, p, v
    else               r, g, b = v, p, q
    end
    return math.floor(r * 255), math.floor(g * 255), math.floor(b * 255)
end

--- 基于基色偏移亮度
---@param hue number
---@param sat number
---@param baseBright number
---@param offset number 亮度偏移 (可正可负)
---@return number r, number g, number b
function M.HueToneOffset(hue, sat, baseBright, offset)
    local b = math.max(0, math.min(100, baseBright + offset))
    return M.HueTone(hue, sat, b)
end

-- ============================================================================
-- 纹理管理（懒加载，整个生命周期只创建一次）
-- ============================================================================
local textureHandles_ = {}  -- { [path] = nvgImageHandle }

--- 获取或创建 NanoVG 纹理句柄（只在第一次调用时加载）
---@param nvg userdata
---@param path string 纹理文件路径
---@return integer handle (0 if failed)
local function getTexture(nvg, path)
    if textureHandles_[path] then
        return textureHandles_[path]
    end
    local flags = NVG_IMAGE_REPEATX | NVG_IMAGE_REPEATY
    local handle = nvgCreateImage(nvg, path, flags)
    if handle and handle > 0 then
        textureHandles_[path] = handle
    else
        print("[DrawingMachine] WARNING: Failed to load texture: " .. path)
        handle = 0
    end
    return handle
end

-- ============================================================================
-- 数据表 → 已提取到 core.DrawingMachineData
-- DEFAULT_PARAMS / TEXTURE_LIB / BORDER_TEX_LIB / PARAM_GROUPS / PARAM_META
-- 通过顶部 require + 挂载（见文件头部）
-- ============================================================================

-- ============================================================================
-- 8+1+1 层渲染管线
-- ============================================================================

--- 核心渲染函数：在指定位置绘制一个UI元素
---@param nvg userdata NanoVG context
---@param x number 绘制位置X
---@param y number 绘制位置Y
---@param w number 绘制宽度（覆盖params.width）
---@param h number 绘制高度（覆盖params.height）
---@param params table 画图机参数表
function M.Render(nvg, x, y, w, h, params)
    local p = params or M.DEFAULT_PARAMS
    local radius = p.cornerRadius or 10
    local hue = p.hue or 270
    local sat = p.saturation or 65
    local bright = p.brightness or 35

    -- ── L0: 外阴影 ──
    if p.shadowEnable and (p.shadowAlpha or 0) > 0 then
        local shadowPaint = nvgBoxGradient(nvg,
            x, y + (p.shadowOffsetY or 3), w, h,
            radius + 2, p.shadowSpread or 6,
            nvgRGBA(0, 0, 0, p.shadowAlpha or 60),
            nvgRGBA(0, 0, 0, 0))
        nvgBeginPath(nvg)
        nvgRect(nvg,
            x - 20, y - 10,
            w + 40, h + 30 + (p.shadowOffsetY or 3))
        nvgFillPaint(nvg, shadowPaint)
        nvgFill(nvg)
    end

    -- ── L1: 背景渐变 ──
    local tr, tg, tb = M.HueToneOffset(hue, sat, bright, p.gradTopOffset or 10)
    local br, bg, bb = M.HueToneOffset(hue, sat, bright, p.gradBotOffset or -10)
    local ga = p.gradAlpha or 255
    local bgPaint = nvgLinearGradient(nvg,
        x, y, x, y + h,
        nvgRGBA(tr, tg, tb, ga),
        nvgRGBA(br, bg, bb, ga))
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, x, y, w, h, radius)
    nvgFillPaint(nvg, bgPaint)
    nvgFill(nvg)

    -- ── L9: 色调微变（叠加在L1之上，给渐变增加色相偏移层次） ──
    if p.toneVarEnable and (p.toneVarStrength or 0) > 0 then
        local str = p.toneVarStrength or 20

        -- 左侧偏暖(+色相)，右侧偏冷(-色相)，制造色调层次
        local warmHue = (hue + str * 0.3) % 360
        local coolHue = (hue - str * 0.3 + 360) % 360
        local wr, wg, wb = M.HueTone(warmHue, sat * 0.7, bright)
        local cr, cg, cb = M.HueTone(coolHue, sat * 0.7, bright)
        local varAlpha = math.floor(str * 0.6)

        -- 水平色调渐变
        local tonePaint = nvgLinearGradient(nvg,
            x, y + h * 0.3, x + w, y + h * 0.7,
            nvgRGBA(wr, wg, wb, varAlpha),
            nvgRGBA(cr, cg, cb, varAlpha))
        nvgBeginPath(nvg)
        nvgRoundedRect(nvg, x, y, w, h, radius)
        nvgFillPaint(nvg, tonePaint)
        nvgFill(nvg)

        -- 中心微亮径向（模拟参考素材的表面高光聚焦）
        if str > 10 then
            local cenAlpha = math.floor(str * 0.35)
            local cenPaint = nvgRadialGradient(nvg,
                x + w * 0.5, y + h * 0.4, w * 0.1, w * 0.6,
                nvgRGBA(255, 255, 255, cenAlpha),
                nvgRGBA(255, 255, 255, 0))
            nvgBeginPath(nvg)
            nvgRoundedRect(nvg, x, y, w, h, radius)
            nvgFillPaint(nvg, cenPaint)
            nvgFill(nvg)
        end
    end

    -- ── L2: 中心暗区 ──
    if p.centerDimEnable and (p.centerDimAlpha or 0) > 0 then
        local spread = p.centerDimSpread or 60
        local dimPaint = nvgBoxGradient(nvg,
            x + spread * 0.3, y + spread * 0.3,
            w - spread * 0.6, h - spread * 0.6,
            radius * 0.5, spread,
            nvgRGBA(0, 0, 0, p.centerDimAlpha or 100),
            nvgRGBA(0, 0, 0, 0))
        nvgBeginPath(nvg)
        nvgRoundedRect(nvg, x, y, w, h, radius)
        nvgFillPaint(nvg, dimPaint)
        nvgFill(nvg)
    end

    -- ── L3: 顶部高光带 ──
    if p.topHighEnable and (p.topHighAlpha or 0) > 0 then
        local hlH = h * (p.topHighRatio or 12) / 100
        nvgSave(nvg)
        nvgIntersectScissor(nvg, x, y, w, hlH)
        local hlPaint = nvgLinearGradient(nvg,
            x, y, x, y + hlH,
            nvgRGBA(255, 255, 255, p.topHighAlpha or 80),
            nvgRGBA(255, 255, 255, 0))
        nvgBeginPath(nvg)
        nvgRoundedRect(nvg, x, y, w, h, radius)
        nvgFillPaint(nvg, hlPaint)
        nvgFill(nvg)
        nvgRestore(nvg)
    end

    -- ── L4: 底部反光 ──
    if p.botGlowEnable and (p.botGlowAlpha or 0) > 0 then
        local glH = h * (p.botGlowRatio or 8) / 100
        nvgSave(nvg)
        nvgIntersectScissor(nvg, x, y + h - glH, w, glH)
        local glPaint = nvgLinearGradient(nvg,
            x, y + h, x, y + h - glH,
            nvgRGBA(255, 255, 255, p.botGlowAlpha or 40),
            nvgRGBA(255, 255, 255, 0))
        nvgBeginPath(nvg)
        nvgRoundedRect(nvg, x, y, w, h, radius)
        nvgFillPaint(nvg, glPaint)
        nvgFill(nvg)
        nvgRestore(nvg)
    end

    -- ── L5: 内发光/内阴影 ──
    if p.innerGlowEnable and (p.innerGlowAlpha or 0) > 0 then
        local glowBright = p.innerGlowBright or 30
        local gr, gg, gb
        if glowBright >= 0 then
            gr, gg, gb = M.HueToneOffset(hue, sat * 0.5, bright, glowBright)
        else
            gr, gg, gb = 0, 0, 0
        end
        local absAlpha = math.abs(p.innerGlowAlpha or 40)
        local glowPaint = nvgBoxGradient(nvg,
            x + 1, y + 1, w - 2, h - 2,
            radius, p.innerGlowSpread or 4,
            nvgRGBA(gr, gg, gb, 0),
            nvgRGBA(gr, gg, gb, absAlpha))
        nvgBeginPath(nvg)
        nvgRoundedRect(nvg, x + 1, y + 1, w - 2, h - 2, radius)
        nvgFillPaint(nvg, glowPaint)
        nvgFill(nvg)
    end

    -- ── L6: 内描边 ──
    if p.innerStrokeEnable and (p.innerStrokeWidth or 0) > 0 then
        local sw = p.innerStrokeWidth or 2
        local sr, sg, sb = M.HueToneOffset(hue, sat * 0.6, bright, p.innerStrokeBright or -30)
        nvgBeginPath(nvg)
        nvgRoundedRect(nvg, x + sw / 2, y + sw / 2, w - sw, h - sw, math.max(0, radius - sw / 2))
        nvgStrokeWidth(nvg, sw)
        nvgStrokeColor(nvg, nvgRGBA(sr, sg, sb, 200))
        nvgStroke(nvg)
    end

    -- ── L7: 外描边 ──
    if p.outerStrokeEnable and (p.outerStrokeWidth or 0) > 0 then
        local sw = p.outerStrokeWidth or 1
        local sr, sg, sb = M.HueToneOffset(hue, sat * 0.6, bright, p.outerStrokeBright or 20)
        nvgBeginPath(nvg)
        nvgRoundedRect(nvg, x, y, w, h, radius)
        nvgStrokeWidth(nvg, sw)
        nvgStrokeColor(nvg, nvgRGBA(sr, sg, sb, 180))
        nvgStroke(nvg)
    end

    -- ── L8: 微纹理叠加 ──
    if p.textureEnable and (p.textureAlpha or 0) > 0 then
        local texType = p.textureType or 1
        local texPath = TEXTURE_PATHS[texType] or TEXTURE_PATHS[1]
        local texHandle = getTexture(nvg, texPath)

        if texHandle > 0 then
            local texAlpha = (p.textureAlpha or 15) / 255.0
            local texScale = p.textureScale or 1.0
            local tileSize = TEXTURE_SIZES[texType] or 64
            local scaledSize = tileSize * texScale

            local tintMode = p.textureTint or 0

            nvgSave(nvg)
            nvgIntersectScissor(nvg, x, y, w, h)
            nvgBeginPath(nvg)
            nvgRoundedRect(nvg, x, y, w, h, radius)

            if tintMode == 0 then
                -- 灰色原色叠加
                local texPaint = nvgImagePattern(nvg,
                    x, y, scaledSize, scaledSize, 0, texHandle, texAlpha)
                nvgFillPaint(nvg, texPaint)
            else
                -- 着色叠加
                local tR, tG, tB
                if tintMode == 1 then
                    -- 基色调
                    tR, tG, tB = M.HueTone(hue, sat * 0.5, bright)
                elseif tintMode == 2 then
                    -- 暗色调
                    tR, tG, tB = M.HueToneOffset(hue, sat * 0.6, bright, -20)
                else
                    -- 亮色调
                    tR, tG, tB = M.HueToneOffset(hue, sat * 0.4, bright, 20)
                end
                local tintAlpha = math.floor(p.textureAlpha or 15)
                local texPaint = nvgImagePatternTinted(nvg,
                    x, y, scaledSize, scaledSize, 0, texHandle,
                    nvgRGBA(tR, tG, tB, tintAlpha))
                nvgFillPaint(nvg, texPaint)
            end

            nvgFill(nvg)
            nvgRestore(nvg)
        end
    end

    -- ── L10: 对角光扫（Diagonal Light Sweep） ──
    -- 从左上到右下方向的斜向渐变高光带，可用 sweepProgress 驱动动画
    if p.sweepEnable then
        local sweepAlpha  = p.sweepAlpha or 40
        local sweepWidth  = (p.sweepWidth or 30) / 100  -- 光带宽度占比 (0~100 → 0~1)
        local sweepAngle  = p.sweepAngle or 45           -- 角度（度）
        local sweepProgress = p.sweepProgress or 0.5     -- 光带位置 0~1（可动画驱动）

        -- 将 progress 从 0~1 映射到对角线上的位置
        local diagLen = math.sqrt(w * w + h * h)
        local rad = math.rad(sweepAngle)
        local cosA = math.cos(rad)
        local sinA = math.sin(rad)

        -- 光带中心沿对角线移动
        local centerPos = sweepProgress * (diagLen + diagLen * sweepWidth) - diagLen * sweepWidth * 0.5
        local bandHalf = diagLen * sweepWidth * 0.5

        -- 计算渐变起止点（垂直于扫描方向）
        local cx = x + w * 0.5
        local cy = y + h * 0.5
        local sx = cx + cosA * (centerPos - bandHalf - diagLen * 0.5)
        local sy = cy + sinA * (centerPos - bandHalf - diagLen * 0.5)
        local ex = cx + cosA * (centerPos + bandHalf - diagLen * 0.5)
        local ey = cy + sinA * (centerPos + bandHalf - diagLen * 0.5)

        nvgSave(nvg)
        nvgIntersectScissor(nvg, x, y, w, h)
        local sweepPaint = nvgLinearGradient(nvg,
            sx, sy, ex, ey,
            nvgRGBA(255, 255, 255, 0),
            nvgRGBA(255, 255, 255, sweepAlpha))
        nvgBeginPath(nvg)
        nvgRoundedRect(nvg, x, y, w, h, radius)
        nvgFillPaint(nvg, sweepPaint)
        nvgFill(nvg)

        -- 对称衰减：第二段从亮→暗
        local sx2 = ex
        local sy2 = ey
        local ex2 = cx + cosA * (centerPos + bandHalf * 3 - diagLen * 0.5)
        local ey2 = cy + sinA * (centerPos + bandHalf * 3 - diagLen * 0.5)
        local sweepPaint2 = nvgLinearGradient(nvg,
            sx2, sy2, ex2, ey2,
            nvgRGBA(255, 255, 255, sweepAlpha),
            nvgRGBA(255, 255, 255, 0))
        nvgBeginPath(nvg)
        nvgRoundedRect(nvg, x, y, w, h, radius)
        nvgFillPaint(nvg, sweepPaint2)
        nvgFill(nvg)
        nvgRestore(nvg)
    end

    -- ── L11: 四角辉光（Corner Accent Glows） ──
    -- 四个角落分别添加径向渐变辉光，模拟高级 UI 的角落发光效果
    if p.cornerGlowEnable then
        local cgAlpha   = p.cornerGlowAlpha or 35
        local cgRadius  = p.cornerGlowRadius or 40   -- 辉光半径占比百分比
        local cgColor   = p.cornerGlowColor           -- 自定义 {r,g,b}，nil=使用白色
        local cr, cg, cb = 255, 255, 255
        if cgColor then
            cr, cg, cb = cgColor[1] or 255, cgColor[2] or 255, cgColor[3] or 255
        end
        local glowR = math.min(w, h) * cgRadius / 100

        nvgSave(nvg)
        nvgIntersectScissor(nvg, x, y, w, h)

        -- 四个角: 左上、右上、右下、左下
        local corners = {
            { x,     y     },
            { x + w, y     },
            { x + w, y + h },
            { x,     y + h },
        }
        -- 可为每个角单独设置不同透明度
        local cornerAlphas = p.cornerGlowAlphas or { cgAlpha, cgAlpha, cgAlpha, cgAlpha }

        for i = 1, 4 do
            local ca = cornerAlphas[i] or cgAlpha
            if ca > 0 then
                local cgPaint = nvgRadialGradient(nvg,
                    corners[i][1], corners[i][2],
                    glowR * 0.1, glowR,
                    nvgRGBA(cr, cg, cb, ca),
                    nvgRGBA(cr, cg, cb, 0))
                nvgBeginPath(nvg)
                nvgRoundedRect(nvg, x, y, w, h, radius)
                nvgFillPaint(nvg, cgPaint)
                nvgFill(nvg)
            end
        end
        nvgRestore(nvg)
    end

    -- ── L12: 暗角/渐晕（Vignette） ──
    -- 从中心向四周渐暗，制造聚焦效果和高级感
    if p.vignetteEnable then
        local vigAlpha    = p.vignetteAlpha or 50
        local vigStrength = (p.vignetteStrength or 60) / 100  -- 暗区范围 0~1
        local vigColor    = p.vignetteColor  -- 自定义 {r,g,b}，nil=黑色

        local vr, vg_, vb = 0, 0, 0
        if vigColor then
            vr, vg_, vb = vigColor[1] or 0, vigColor[2] or 0, vigColor[3] or 0
        end

        -- 用椭圆形径向渐变，从中心透明到边缘半透明暗色
        local cx = x + w * 0.5
        local cy = y + h * 0.5
        local innerR = math.max(w, h) * 0.5 * (1 - vigStrength)
        local outerR = math.max(w, h) * 0.75

        local vigPaint = nvgRadialGradient(nvg,
            cx, cy, innerR, outerR,
            nvgRGBA(vr, vg_, vb, 0),
            nvgRGBA(vr, vg_, vb, vigAlpha))
        nvgSave(nvg)
        nvgIntersectScissor(nvg, x, y, w, h)
        nvgBeginPath(nvg)
        nvgRoundedRect(nvg, x, y, w, h, radius)
        nvgFillPaint(nvg, vigPaint)
        nvgFill(nvg)
        nvgRestore(nvg)
    end

    -- ── L13: 扫描线（Scanlines Overlay） ──
    -- 重复绘制半透明水平细线，制造 CRT/赛博朋克/科幻感
    if p.scanlineEnable then
        local slAlpha    = p.scanlineAlpha or 20
        local slSpacing  = p.scanlineSpacing or 4     -- 线间距（像素）
        local slThick    = p.scanlineThickness or 1   -- 线粗（像素）
        local slColor    = p.scanlineColor             -- {r,g,b}，nil=黑色

        local sr, sg, sb = 0, 0, 0
        if slColor then
            sr, sg, sb = slColor[1] or 0, slColor[2] or 0, slColor[3] or 0
        end

        nvgSave(nvg)
        nvgIntersectScissor(nvg, x, y, w, h)
        nvgBeginPath(nvg)

        local lineY = y
        while lineY < y + h do
            nvgRect(nvg, x, lineY, w, slThick)
            lineY = lineY + slSpacing + slThick
        end

        nvgFillColor(nvg, nvgRGBA(sr, sg, sb, slAlpha))
        nvgFill(nvg)
        nvgRestore(nvg)
    end

    -- ── L14: 边缘柔化（Edge Feathering） ──
    -- 在面板内边缘添加柔和的渐变暗化，不同于 L5 的内发光
    -- 使用 4 条独立的线性渐变（上下左右）实现不对称羽化
    if p.featherEnable then
        local featherSize  = p.featherSize or 15       -- 羽化宽度（像素）
        local featherAlpha = p.featherAlpha or 30
        local featherColor = p.featherColor             -- {r,g,b}，nil=黑色
        local fr, fg, fb = 0, 0, 0
        if featherColor then
            fr, fg, fb = featherColor[1] or 0, featherColor[2] or 0, featherColor[3] or 0
        end

        -- 支持四边独立控制
        local fTop    = p.featherTop or featherSize
        local fBottom = p.featherBottom or featherSize
        local fLeft   = p.featherLeft or featherSize
        local fRight  = p.featherRight or featherSize

        nvgSave(nvg)
        nvgIntersectScissor(nvg, x, y, w, h)

        -- 上边缘：从上向下渐暗
        if fTop > 0 then
            local ftPaint = nvgLinearGradient(nvg,
                x, y, x, y + fTop,
                nvgRGBA(fr, fg, fb, featherAlpha),
                nvgRGBA(fr, fg, fb, 0))
            nvgBeginPath(nvg)
            nvgRoundedRect(nvg, x, y, w, h, radius)
            nvgFillPaint(nvg, ftPaint)
            nvgFill(nvg)
        end

        -- 下边缘
        if fBottom > 0 then
            local fbPaint = nvgLinearGradient(nvg,
                x, y + h, x, y + h - fBottom,
                nvgRGBA(fr, fg, fb, featherAlpha),
                nvgRGBA(fr, fg, fb, 0))
            nvgBeginPath(nvg)
            nvgRoundedRect(nvg, x, y, w, h, radius)
            nvgFillPaint(nvg, fbPaint)
            nvgFill(nvg)
        end

        -- 左边缘
        if fLeft > 0 then
            local flPaint = nvgLinearGradient(nvg,
                x, y, x + fLeft, y,
                nvgRGBA(fr, fg, fb, featherAlpha),
                nvgRGBA(fr, fg, fb, 0))
            nvgBeginPath(nvg)
            nvgRoundedRect(nvg, x, y, w, h, radius)
            nvgFillPaint(nvg, flPaint)
            nvgFill(nvg)
        end

        -- 右边缘
        if fRight > 0 then
            local frPaint = nvgLinearGradient(nvg,
                x + w, y, x + w - fRight, y,
                nvgRGBA(fr, fg, fb, featherAlpha),
                nvgRGBA(fr, fg, fb, 0))
            nvgBeginPath(nvg)
            nvgRoundedRect(nvg, x, y, w, h, radius)
            nvgFillPaint(nvg, frPaint)
            nvgFill(nvg)
        end

        nvgRestore(nvg)
    end

    -- ── L15: 对角渐变叠加（Diagonal Gradient Overlay） ──
    -- 从左上到右下（或自定义角度）叠加一层色彩渐变，打破上下对称
    if p.diagGradEnable then
        local dgAlpha     = p.diagGradAlpha or 30
        local dgAngle     = p.diagGradAngle or 135    -- 角度（度）
        local dgColorFrom = p.diagGradColorFrom        -- {r,g,b}，nil=白色
        local dgColorTo   = p.diagGradColorTo           -- {r,g,b}，nil=使用基色暗化

        local dfr, dfg, dfb = 255, 255, 255
        if dgColorFrom then
            dfr, dfg, dfb = dgColorFrom[1] or 255, dgColorFrom[2] or 255, dgColorFrom[3] or 255
        end

        local dtr, dtg, dtb
        if dgColorTo then
            dtr, dtg, dtb = dgColorTo[1] or 0, dgColorTo[2] or 0, dgColorTo[3] or 0
        else
            -- 默认：从基色偏移
            dtr, dtg, dtb = M.HueToneOffset(hue, sat * 0.6, bright, -15)
        end

        local rad = math.rad(dgAngle)
        local cosA = math.cos(rad)
        local sinA = math.sin(rad)
        local halfDiag = math.sqrt(w * w + h * h) * 0.5
        local cx = x + w * 0.5
        local cy = y + h * 0.5

        local dgPaint = nvgLinearGradient(nvg,
            cx - cosA * halfDiag, cy - sinA * halfDiag,
            cx + cosA * halfDiag, cy + sinA * halfDiag,
            nvgRGBA(dfr, dfg, dfb, dgAlpha),
            nvgRGBA(dtr, dtg, dtb, dgAlpha))

        nvgSave(nvg)
        nvgIntersectScissor(nvg, x, y, w, h)
        nvgBeginPath(nvg)
        nvgRoundedRect(nvg, x, y, w, h, radius)
        nvgFillPaint(nvg, dgPaint)
        nvgFill(nvg)
        nvgRestore(nvg)
    end
end

-- ============================================================================
-- 预设配方 → 已提取到 core.DrawingMachineData
-- PRESETS (全部预设，含 TP- 系列)
-- 通过顶部 require + 挂载（见文件头部）
-- ============================================================================

-- ============================================================================
-- 纹理面板渲染 API（九宫格 / 平铺 / 拉伸 + 叠色）
-- v2.3 新增
-- ============================================================================

--- 公开的纹理加载接口（懒加载，整个生命周期只创建一次）
---@param nvg userdata
---@param path string 纹理文件路径
---@param flags? integer 默认 NVG_IMAGE_REPEATX|NVG_IMAGE_REPEATY
---@return integer handle (0 if failed)
function M.LoadTexture(nvg, path, flags)
    if textureHandles_[path] then
        return textureHandles_[path]
    end
    flags = flags or (NVG_IMAGE_REPEATX | NVG_IMAGE_REPEATY)
    local handle = nvgCreateImage(nvg, path, flags)
    if handle and handle > 0 then
        textureHandles_[path] = handle
    else
        print("[DrawingMachine] WARNING: Failed to load texture: " .. path)
        handle = 0
    end
    return handle
end

--- 获取纹理尺寸（先查表，再尝试 nvgImageSize）
---@param nvg userdata
---@param handle integer nvg image handle
---@param path? string 可选路径用于查表
---@return number w, number h
function M.GetTextureSize(nvg, handle, path)
    -- 先通过已知表查询
    if path then
        for idx, p in pairs(TEXTURE_PATHS) do
            if p == path then
                local s = TEXTURE_SIZES[idx] or 64
                return s, s
            end
        end
    end
    -- 尝试 nvgImageSize
    if handle > 0 then
        local ok, w, h = pcall(nvgImageSize, nvg, handle)
        if ok and w and w > 0 then return w, h end
    end
    return 64, 64 -- fallback
end

--- 九宫格渲染：将纹理分成9个区域，角固定尺寸，边拉伸填充
---@param nvg userdata
---@param x number 目标区域左上角X
---@param y number 目标区域左上角Y
---@param w number 目标区域宽
---@param h number 目标区域高
---@param texHandle integer nvg 纹理句柄
---@param texW number 纹理原始宽
---@param texH number 纹理原始高
---@param slice table {left, top, right, bottom} 四边切片像素
---@param alpha? number 0~255 不透明度，默认255
function M.RenderNineSlice(nvg, x, y, w, h, texHandle, texW, texH, slice, alpha, skipCenter)
    if texHandle <= 0 then return end
    alpha = alpha or 255
    local sL = slice.left or 16
    local sT = slice.top or 16
    local sR = slice.right or 16
    local sB = slice.bottom or 16

    -- 目标 9 区域
    local dstCols = { x, x + sL, x + w - sR }
    local dstRows = { y, y + sT, y + h - sB }
    local dstWs   = { sL, w - sL - sR, sR }
    local dstHs   = { sT, h - sT - sB, sB }

    -- 源 9 区域
    local srcCols = { 0, sL, texW - sR }
    local srcRows = { 0, sT, texH - sB }
    local srcWs   = { sL, texW - sL - sR, sR }
    local srcHs   = { sT, texH - sT - sB, sB }

    local a = alpha / 255.0

    for row = 1, 3 do
        for col = 1, 3 do
            -- 边框模式：跳过中心区域，只绘制 8 个边缘+角落
            if skipCenter and row == 2 and col == 2 then goto continue end

            local dw = dstWs[col]
            local dh = dstHs[row]
            if dw <= 0 or dh <= 0 then goto continue end

            local sw = srcWs[col]
            local sh = srcHs[row]
            if sw <= 0 or sh <= 0 then goto continue end

            local dx = dstCols[col]
            local dy = dstRows[row]
            local sx = srcCols[col]
            local sy = srcRows[row]

            -- 计算 pattern 参数：将源区域映射到目标区域
            local scaleX = dw / sw
            local scaleY = dh / sh
            local patX = dx - sx * scaleX
            local patY = dy - sy * scaleY
            local patW = texW * scaleX
            local patH = texH * scaleY

            nvgSave(nvg)
            nvgIntersectScissor(nvg, dx, dy, dw, dh)
            local paint = nvgImagePattern(nvg, patX, patY, patW, patH, 0, texHandle, a)
            nvgBeginPath(nvg)
            nvgRect(nvg, dx, dy, dw, dh)
            nvgFillPaint(nvg, paint)
            nvgFill(nvg)
            nvgRestore(nvg)

            ::continue::
        end
    end
end

--- v2.5: 九宫格 tint 染色版（白色素材 × 乘色）
---@param nvg userdata
---@param x number
---@param y number
---@param w number
---@param h number
---@param texHandle integer
---@param texW number
---@param texH number
---@param slice table {left, top, right, bottom}
---@param tintColor table {r, g, b, a?} 染色颜色(0~255)
function M.RenderNineSliceTinted(nvg, x, y, w, h, texHandle, texW, texH, slice, tintColor, skipCenter)
    if texHandle <= 0 then return end
    local tr = tintColor[1] or 255
    local tg = tintColor[2] or 255
    local tb = tintColor[3] or 255
    local ta = tintColor[4] or 255
    local sL = slice.left or 16
    local sT = slice.top or 16
    local sR = slice.right or 16
    local sB = slice.bottom or 16

    local dstCols = { x, x + sL, x + w - sR }
    local dstRows = { y, y + sT, y + h - sB }
    local dstWs   = { sL, w - sL - sR, sR }
    local dstHs   = { sT, h - sT - sB, sB }
    local srcCols = { 0, sL, texW - sR }
    local srcRows = { 0, sT, texH - sB }
    local srcWs   = { sL, texW - sL - sR, sR }
    local srcHs   = { sT, texH - sT - sB, sB }

    for row = 1, 3 do
        for col = 1, 3 do
            -- 边框模式：跳过中心区域，只绘制 8 个边缘+角落
            if skipCenter and row == 2 and col == 2 then goto continue end

            local dw = dstWs[col]
            local dh = dstHs[row]
            if dw <= 0 or dh <= 0 then goto continue end
            local sw = srcWs[col]
            local sh = srcHs[row]
            if sw <= 0 or sh <= 0 then goto continue end

            local dx = dstCols[col]
            local dy = dstRows[row]
            local sx = srcCols[col]
            local sy = srcRows[row]

            local scaleX = dw / sw
            local scaleY = dh / sh
            local patX = dx - sx * scaleX
            local patY = dy - sy * scaleY
            local patW = texW * scaleX
            local patH = texH * scaleY

            nvgSave(nvg)
            nvgIntersectScissor(nvg, dx, dy, dw, dh)
            local paint = nvgImagePatternTinted(nvg, patX, patY, patW, patH, 0, texHandle,
                nvgRGBA(tr, tg, tb, ta))
            nvgBeginPath(nvg)
            nvgRect(nvg, dx, dy, dw, dh)
            nvgFillPaint(nvg, paint)
            nvgFill(nvg)
            nvgRestore(nvg)

            ::continue::
        end
    end
end

--- 叠色：在区域上叠加半透明纯色（用于给纹理面板调色）
---@param nvg userdata
---@param x number
---@param y number
---@param w number
---@param h number
---@param r number 0~255
---@param g number 0~255
---@param b number 0~255
---@param a number 0~255 不透明度
---@param radius? number 圆角半径，默认0
function M.RenderOverlayColor(nvg, x, y, w, h, r, g, b, a, radius)
    if a <= 0 then return end
    radius = radius or 0
    nvgBeginPath(nvg)
    if radius > 0 then
        nvgRoundedRect(nvg, x, y, w, h, radius)
    else
        nvgRect(nvg, x, y, w, h)
    end
    nvgFillColor(nvg, nvgRGBA(r, g, b, a))
    nvgFill(nvg)
end

--- 便捷函数：阴影 + 纹理面板(九宫格/平铺/拉伸) + tint染色 + 叠色 一站式渲染
--- v2.5: 新增 tintColor 参数支持白色素材染色
-- ============================================================================
-- 花纹边框渲染（管线无关，两个管线共享）
-- ============================================================================
--- 渲染花纹边框叠加层（从 RenderAuto 统一参数 p 中读取 tpBorderTex* 字段）
---@param nvg userdata
---@param x number
---@param y number
---@param w number
---@param h number
---@param p table 统一参数表（包含 tpBorderTexEnable 等字段）
local function renderBorderTexOverlay(nvg, x, y, w, h, p)
    if not p.tpBorderTexEnable then return end
    local btIdx = p.tpBorderTexType or 1
    local btLib = BORDER_TEX_LIB[btIdx]
    if not btLib then return end
    local btEntry = M.TEXTURE_CATALOG[btLib.catalogKey]
    if not btEntry then return end
    local btHandle = getTexture(nvg, btEntry.path)
    if btHandle <= 0 then return end

    local btSlice = btEntry.slice or {8,8,8,8}
    local rawL, rawT, rawR, rawB = btSlice[1], btSlice[2], btSlice[3], btSlice[4]
    local btAlpha = p.tpBorderTexAlpha or 255

    -- 用户缩放（滑块值 50~300 → 0.5x~3.0x）
    -- 注意：Lua 中 0 是 truthy，(0 or 100) 返回 0 而非 100，必须显式判断
    local rawScale = p.tpBorderTexScale
    if rawScale == nil or rawScale == 0 then rawScale = 100 end
    local scale = rawScale / 100

    local slL = math.floor(rawL * scale + 0.5)
    local slT = math.floor(rawT * scale + 0.5)
    local slR = math.floor(rawR * scale + 0.5)
    local slB = math.floor(rawB * scale + 0.5)
    local slice = { left = slL, top = slT, right = slR, bottom = slB }

    -- 额外偏移（正值=向外扩更多，负值=向内收）
    local offset = p.tpBorderTexOffset or 0

    -- 向外扩展：让九宫格的中心空白区对齐面板尺寸，花纹装饰向外延伸
    local ox = x - slL - offset
    local oy = y - slT - offset
    local ow = w + slL + slR + offset * 2
    local oh = h + slT + slB + offset * 2

    nvgSave(nvg)

    if p.tpBorderTexTintEnable and btEntry.tintable and p.tpBorderTexTintHue then
        local r, g, b = M.HueTone(p.tpBorderTexTintHue, p.tpBorderTexTintSat or 50, p.tpBorderTexTintBright or 60)
        local tintColor = { r, g, b, btAlpha }
        M.RenderNineSliceTinted(nvg, ox, oy, ow, oh,
            btHandle, btEntry.w, btEntry.h, slice, tintColor, true)
    else
        M.RenderNineSlice(nvg, ox, oy, ow, oh,
            btHandle, btEntry.w, btEntry.h, slice, btAlpha, true)
    end

    nvgRestore(nvg)
end

-- ============================================================================
-- 纹理面板渲染（textured pipeline）
-- ============================================================================

---@param nvg userdata
---@param x number
---@param y number
---@param w number
---@param h number
---@param params table 面板参数表
function M.RenderTexturedPanel(nvg, x, y, w, h, params)
    local p = params or {}
    local radius = p.cornerRadius or 0

    -- 阴影
    if p.shadowEnable and (p.shadowAlpha or 0) > 0 then
        local shadowPaint = nvgBoxGradient(nvg,
            x, y + (p.shadowOffsetY or 3), w, h,
            radius + 2, p.shadowSpread or 6,
            nvgRGBA(0, 0, 0, p.shadowAlpha or 60),
            nvgRGBA(0, 0, 0, 0))
        nvgBeginPath(nvg)
        nvgRect(nvg, x - 20, y - 10, w + 40, h + 30 + (p.shadowOffsetY or 3))
        nvgFillPaint(nvg, shadowPaint)
        nvgFill(nvg)
    end

    -- 纹理渲染
    local texHandle = p.texHandle or 0
    local texW = p.texW or 64
    local texH = p.texH or 64
    local texAlpha = p.texAlpha or 255
    local renderMode = p.renderMode or "nine_slice"
    -- v2.5: tint染色 — {r,g,b,a} 用于白色素材乘色
    local tintColor = p.tintColor  -- nil=原色, {r,g,b,a}=染色

    if texHandle > 0 then
        local a = texAlpha / 255.0

        --- 内部辅助: 创建普通或tinted的图案
        local function makePattern(px, py, pw, ph)
            if tintColor then
                return nvgImagePatternTinted(nvg, px, py, pw, ph, 0, texHandle,
                    nvgRGBA(tintColor[1] or 255, tintColor[2] or 255, tintColor[3] or 255,
                            tintColor[4] or texAlpha))
            else
                return nvgImagePattern(nvg, px, py, pw, ph, 0, texHandle, a)
            end
        end

        if renderMode == "nine_slice" then
            local slice = {
                left   = p.sliceLeft or 16,
                top    = p.sliceTop or 16,
                right  = p.sliceRight or 16,
                bottom = p.sliceBottom or 16,
            }
            nvgSave(nvg)
            nvgBeginPath(nvg)
            if radius > 0 then
                nvgRoundedRect(nvg, x, y, w, h, radius)
            else
                nvgRect(nvg, x, y, w, h)
            end
            nvgIntersectScissor(nvg, x, y, w, h)
            if tintColor then
                M.RenderNineSliceTinted(nvg, x, y, w, h, texHandle, texW, texH, slice, tintColor)
            else
                M.RenderNineSlice(nvg, x, y, w, h, texHandle, texW, texH, slice, texAlpha)
            end
            nvgRestore(nvg)

        elseif renderMode == "tile" then
            nvgSave(nvg)
            nvgIntersectScissor(nvg, x, y, w, h)
            nvgBeginPath(nvg)
            if radius > 0 then
                nvgRoundedRect(nvg, x, y, w, h, radius)
            else
                nvgRect(nvg, x, y, w, h)
            end
            nvgFillPaint(nvg, makePattern(x, y, texW, texH))
            nvgFill(nvg)
            nvgRestore(nvg)

        elseif renderMode == "cover" then
            -- cover: 保持宽高比缩放至完全覆盖面板，居中裁剪溢出
            local scale = math.max(w / texW, h / texH)
            local drawW = texW * scale
            local drawH = texH * scale
            local drawX = x + (w - drawW) * 0.5
            local drawY = y + (h - drawH) * 0.5
            nvgSave(nvg)
            nvgBeginPath(nvg)
            if radius > 0 then
                nvgRoundedRect(nvg, x, y, w, h, radius)
            else
                nvgRect(nvg, x, y, w, h)
            end
            nvgFillPaint(nvg, makePattern(drawX, drawY, drawW, drawH))
            nvgFill(nvg)
            nvgRestore(nvg)

        elseif renderMode == "contain" then
            -- contain: 保持宽高比缩放至完全放入面板，不裁剪，透明区域自然融合
            local scale = math.min(w / texW, h / texH)
            local drawW = texW * scale
            local drawH = texH * scale
            local drawX = x + (w - drawW) * 0.5
            local drawY = y + (h - drawH) * 0.5
            nvgSave(nvg)
            nvgBeginPath(nvg)
            if radius > 0 then
                nvgRoundedRect(nvg, x, y, w, h, radius)
            else
                nvgRect(nvg, x, y, w, h)
            end
            nvgFillPaint(nvg, makePattern(drawX, drawY, drawW, drawH))
            nvgFill(nvg)
            nvgRestore(nvg)

        else -- "stretch"
            nvgSave(nvg)
            nvgIntersectScissor(nvg, x, y, w, h)
            nvgBeginPath(nvg)
            if radius > 0 then
                nvgRoundedRect(nvg, x, y, w, h, radius)
            else
                nvgRect(nvg, x, y, w, h)
            end
            nvgFillPaint(nvg, makePattern(x, y, w, h))
            nvgFill(nvg)
            nvgRestore(nvg)
        end
    end

    -- 叠色
    if p.overlayEnable and (p.overlayAlpha or 0) > 0 then
        local oR, oG, oB
        if p.overlayHue ~= nil then
            oR, oG, oB = M.HueTone(
                p.overlayHue or 270,
                p.overlaySat or 50,
                p.overlayBright or 40
            )
        else
            oR, oG, oB = 128, 80, 180
        end
        M.RenderOverlayColor(nvg, x, y, w, h, oR, oG, oB, p.overlayAlpha or 60, radius)
    end

    -- 外描边
    if p.borderEnable and (p.borderAlpha or 0) > 0 then
        local bR, bG, bB
        if p.overlayHue ~= nil then
            bR, bG, bB = M.HueToneOffset(
                p.overlayHue or 270,
                (p.overlaySat or 50) * 0.6,
                p.overlayBright or 40,
                p.borderBright or 20
            )
        else
            bR, bG, bB = 160, 130, 200
        end
        nvgBeginPath(nvg)
        if radius > 0 then
            nvgRoundedRect(nvg, x, y, w, h, radius)
        else
            nvgRect(nvg, x, y, w, h)
        end
        nvgStrokeWidth(nvg, p.borderWidth or 1)
        nvgStrokeColor(nvg, nvgRGBA(bR, bG, bB, p.borderAlpha or 120))
        nvgStroke(nvg)
    end
end

-- RENDER_MODES / RENDER_MODE_LABELS / TEXTURE_CATALOG → core.DrawingMachineData

-- ============================================================================
-- 统一渲染入口：根据 pipeline 参数自动选择渲染管线
-- ============================================================================

--- 统一渲染：根据 params.pipeline 选择 Render / RenderTexturedPanel
---@param nvg userdata
---@param x number
---@param y number
---@param w number
---@param h number
---@param params table 统一参数表
function M.RenderAuto(nvg, x, y, w, h, params)
    local p = params or M.DEFAULT_PARAMS
    if p.pipeline == "textured" then
        -- 将统一参数映射为 RenderTexturedPanel 所需的参数格式
        local texIdx = p.tpTexType or 1
        local entry = TEXTURE_LIB[texIdx] or TEXTURE_LIB[1]
        local texHandle = getTexture(nvg, entry.path)
        local texW, texH = entry.size, entry.size

        M.RenderTexturedPanel(nvg, x, y, w, h, {
            cornerRadius = p.cornerRadius or 0,
            -- 阴影（共享参数）
            shadowEnable  = p.shadowEnable,
            shadowOffsetY = p.shadowOffsetY,
            shadowSpread  = p.shadowSpread,
            shadowAlpha   = p.shadowAlpha,
            -- 纹理
            texHandle     = texHandle,
            texW          = texW,
            texH          = texH,
            texAlpha      = p.tpTexAlpha or 255,
            renderMode    = M.RENDER_MODES[p.tpRenderMode or 1] or "nine_slice",
            -- 九宫格
            sliceLeft     = p.tpSliceLeft or 16,
            sliceTop      = p.tpSliceTop or 16,
            sliceRight    = p.tpSliceRight or 16,
            sliceBottom   = p.tpSliceBottom or 16,
            -- 叠色
            overlayEnable = p.tpOverlayEnable,
            overlayHue    = p.tpOverlayHue,
            overlaySat    = p.tpOverlaySat,
            overlayBright = p.tpOverlayBright,
            overlayAlpha  = p.tpOverlayAlpha,
            -- 描边
            borderEnable  = p.tpBorderEnable,
            borderWidth   = p.tpBorderWidth,
            borderAlpha   = p.tpBorderAlpha,
            borderBright  = p.tpBorderBright,
        })
    else
        M.Render(nvg, x, y, w, h, p)
    end
    -- 花纹边框叠加层（管线无关，程序化和纹理管线都支持）
    renderBorderTexOverlay(nvg, x, y, w, h, p)
end

-- ============================================================================
-- v2.5: RenderCatalogPanel — 基于 TEXTURE_CATALOG 的高层渲染
-- 只需传 catalogKey + tintColor，自动解析路径/尺寸/切片
-- ============================================================================

--- 从 TEXTURE_CATALOG 渲染面板（自动加载纹理、解析参数）
---@param nvg userdata
---@param x number
---@param y number
---@param w number
---@param h number
---@param catalogKey string TEXTURE_CATALOG 的键名
---@param opts? table 可选参数覆盖: { tintColor, cornerRadius, shadowEnable, shadowAlpha, overlayEnable, ... }
function M.RenderCatalogPanel(nvg, x, y, w, h, catalogKey, opts)
    local entry = M.TEXTURE_CATALOG[catalogKey]
    if not entry then
        print("[DrawingMachine] WARNING: Unknown catalog key: " .. tostring(catalogKey))
        return
    end
    local o = opts or {}
    local texHandle = getTexture(nvg, entry.path)
    local sl = entry.slice or {16,16,16,16}

    M.RenderTexturedPanel(nvg, x, y, w, h, {
        cornerRadius = o.cornerRadius or 0,
        shadowEnable  = o.shadowEnable or false,
        shadowOffsetY = o.shadowOffsetY or 3,
        shadowSpread  = o.shadowSpread or 6,
        shadowAlpha   = o.shadowAlpha or 60,
        texHandle     = texHandle,
        texW          = entry.w,
        texH          = entry.h,
        texAlpha      = o.texAlpha or 255,
        renderMode    = entry.mode or "nine_slice",
        sliceLeft     = sl[1], sliceTop = sl[2], sliceRight = sl[3], sliceBottom = sl[4],
        tintColor     = (entry.tintable and o.tintColor) or nil,
        overlayEnable = o.overlayEnable or false,
        overlayHue    = o.overlayHue,
        overlaySat    = o.overlaySat,
        overlayBright = o.overlayBright,
        overlayAlpha  = o.overlayAlpha,
        borderEnable  = o.borderEnable or false,
        borderWidth   = o.borderWidth,
        borderAlpha   = o.borderAlpha,
        borderBright  = o.borderBright,
    })

    -- 花纹边框叠加层（opts 中携带 tpBorderTex* 参数，由 UMC dmOpts 传入）
    renderBorderTexOverlay(nvg, x, y, w, h, o)
end

-- ============================================================================
-- v2.5: RenderHPBar — HP条复合渲染（外框 + 填充 + 文字）
-- ============================================================================

--- 渲染HP条（三层结构：外框 → 填充条 → 数值文字）
---@param nvg userdata
---@param x number 外框左上角X
---@param y number 外框左上角Y
---@param w number 外框宽度
---@param h number 外框高度
---@param ratio number HP比例 0~1
---@param opts? table { fillKey, frameKey, padding, textEnable, textFont, textSize, currentHP, maxHP, fillTint }
function M.RenderHPBar(nvg, x, y, w, h, ratio, opts)
    local o = opts or {}
    local frameKey = o.frameKey or "hp_bar_frame"
    local fillKey  = o.fillKey or "hp_bar_fill"
    local pad = o.padding or 4

    -- 层1: 外框
    M.RenderCatalogPanel(nvg, x, y, w, h, frameKey)

    -- 层2: 填充条（按比例裁剪）
    local fillX = x + pad
    local fillY = y + pad
    local fillMaxW = w - pad * 2
    local fillH = h - pad * 2
    local fillW = fillMaxW * math.max(0, math.min(1, ratio))

    if fillW > 0 then
        local fillEntry = M.TEXTURE_CATALOG[fillKey]
        if fillEntry then
            local fillHandle = getTexture(nvg, fillEntry.path)
            if fillHandle > 0 then
                nvgSave(nvg)
                nvgIntersectScissor(nvg, fillX, fillY, fillW, fillH)
                local fillSl = fillEntry.slice or {5,5,5,5}
                if o.fillTint then
                    M.RenderNineSliceTinted(nvg, fillX, fillY, fillMaxW, fillH,
                        fillHandle, fillEntry.w, fillEntry.h,
                        { left = fillSl[1], top = fillSl[2], right = fillSl[3], bottom = fillSl[4] },
                        o.fillTint)
                else
                    M.RenderNineSlice(nvg, fillX, fillY, fillMaxW, fillH,
                        fillHandle, fillEntry.w, fillEntry.h,
                        { left = fillSl[1], top = fillSl[2], right = fillSl[3], bottom = fillSl[4] },
                        255)
                end
                nvgRestore(nvg)
            end
        end
    end

    -- 层3: 文字（可选）
    if o.textEnable ~= false and o.currentHP and o.maxHP then
        nvgFontFace(nvg, o.textFont or "impact")
        nvgFontSize(nvg, o.textSize or 14)
        nvgTextAlign(nvg, NVG_ALIGN_CENTER | NVG_ALIGN_MIDDLE)
        nvgFillColor(nvg, nvgRGBA(255, 255, 255, 220))
        nvgText(nvg, x + w / 2, y + h / 2, tostring(o.currentHP) .. "/" .. tostring(o.maxHP))
    end
end

-- TP- 纹理预设 (TP-简约面板/大理石/HP条/边框等) → core.DrawingMachineData

-- ============================================================================
-- v2.5: RenderAuto 升级 — 支持 tpCatalogKey 和 tpTintColor
-- ============================================================================

-- 保存原始 RenderAuto 以便覆盖
local _origRenderAuto = M.RenderAuto

--- 统一渲染（v2.5 升级版）：支持 tpCatalogKey 自动从 CATALOG 加载纹理
---@param nvg userdata
---@param x number
---@param y number
---@param w number
---@param h number
---@param params table 统一参数表
function M.RenderAuto(nvg, x, y, w, h, params)
    local p = params or M.DEFAULT_PARAMS
    if p.pipeline == "textured" and p.tpCatalogKey then
        local entry = M.TEXTURE_CATALOG[p.tpCatalogKey]
        if entry then
            local texHandle = getTexture(nvg, entry.path)
            local sl = entry.slice or {16,16,16,16}
            local tintColor = nil
            if entry.tintable and p.tpTintColor then
                tintColor = p.tpTintColor
            end
            M.RenderTexturedPanel(nvg, x, y, w, h, {
                cornerRadius = p.cornerRadius or 0,
                shadowEnable  = p.shadowEnable,
                shadowOffsetY = p.shadowOffsetY,
                shadowSpread  = p.shadowSpread,
                shadowAlpha   = p.shadowAlpha,
                texHandle     = texHandle,
                texW          = entry.w,
                texH          = entry.h,
                texAlpha      = p.tpTexAlpha or 255,
                renderMode    = entry.mode or "nine_slice",
                sliceLeft     = sl[1], sliceTop = sl[2], sliceRight = sl[3], sliceBottom = sl[4],
                tintColor     = tintColor,
                overlayEnable = p.tpOverlayEnable,
                overlayHue    = p.tpOverlayHue,
                overlaySat    = p.tpOverlaySat,
                overlayBright = p.tpOverlayBright,
                overlayAlpha  = p.tpOverlayAlpha,
                borderEnable  = p.tpBorderEnable,
                borderWidth   = p.tpBorderWidth,
                borderAlpha   = p.tpBorderAlpha,
                borderBright  = p.tpBorderBright,
            })
            -- 花纹边框叠加层（管线无关）
            renderBorderTexOverlay(nvg, x, y, w, h, p)
            return
        end
    end
    -- fallback 到原始逻辑（TEXTURE_LIB 索引方式或纯程序化管线）
    _origRenderAuto(nvg, x, y, w, h, params)
end

-- ============================================================================
-- v2.5: ToStyle — 预设→UI库属性桥接（Level 1 轻量）
-- 从预设中提取 backgroundColor / borderColor 等 UI.Panel 可用的属性
-- ============================================================================

--- 从预设提取 UI 库兼容的样式属性
---@param presetName string 预设名称
---@return table style { backgroundColor, borderColor, borderWidth, borderRadius }
function M.ToStyle(presetName)
    local p = M.PRESETS[presetName]
    if not p then
        return { backgroundColor = { 80, 50, 120, 255 } }
    end

    local style = {}

    if p.pipeline == "textured" then
        -- 纹理预设：从叠色/tint提取近似色
        if p.tpTintColor then
            style.backgroundColor = { p.tpTintColor[1], p.tpTintColor[2], p.tpTintColor[3], p.tpTintColor[4] or 255 }
        elseif p.tpOverlayEnable and p.tpOverlayHue then
            local r, g, b = M.HueTone(p.tpOverlayHue, p.tpOverlaySat or 50, p.tpOverlayBright or 40)
            style.backgroundColor = { r, g, b, 255 }
        elseif p.tpCatalogKey then
            -- 根据 catalog key 推断近似色
            local colorMap = {
                panel_beige = { 208, 176, 144, 255 },
                panel_blue  = { 144, 144, 160, 255 },
                panel_brown = { 144, 112, 80, 255 },
                marble_1    = { 176, 176, 176, 255 },
                marble_5    = { 176, 144, 80, 255 },
                marble_9    = { 176, 112, 80, 255 },
            }
            style.backgroundColor = colorMap[p.tpCatalogKey] or { 128, 128, 128, 255 }
        else
            style.backgroundColor = { 128, 128, 128, 255 }
        end
    else
        -- 程序化预设：从 HSB 提取主色
        local hue = p.hue or 270
        local sat = p.saturation or 65
        local bright = p.brightness or 35
        local r, g, b = M.HueTone(hue, sat, bright)
        style.backgroundColor = { r, g, b, p.gradAlpha or 255 }
    end

    -- 描边
    if p.outerStrokeEnable or p.tpBorderEnable then
        local bw = p.outerStrokeWidth or p.tpBorderWidth or 1
        style.borderWidth = bw
        style.borderRadius = p.cornerRadius or 0
        if p.pipeline == "textured" and p.tpOverlayHue then
            local br, bg, bb = M.HueToneOffset(p.tpOverlayHue, (p.tpOverlaySat or 50) * 0.6,
                p.tpOverlayBright or 40, p.tpBorderBright or 20)
            style.borderColor = { br, bg, bb, p.tpBorderAlpha or 120 }
        elseif p.hue then
            local br, bg, bb = M.HueToneOffset(p.hue, (p.saturation or 65) * 0.6,
                p.brightness or 35, p.outerStrokeBright or 20)
            style.borderColor = { br, bg, bb, 180 }
        end
    end

    style.borderRadius = p.cornerRadius or 0
    return style
end

--- 从预设提取 NanoVG 绘制参数（Level 2 深度桥接）
---@param presetName string 预设名称
---@return table nvgStyle { fillR, fillG, fillB, fillA, strokeR, strokeG, strokeB, strokeA, strokeWidth, cornerRadius }
function M.ToNVGStyle(presetName)
    local s = M.ToStyle(presetName)
    local bg = s.backgroundColor or { 80, 50, 120, 255 }
    local bc = s.borderColor or bg

    return {
        fillR = bg[1], fillG = bg[2], fillB = bg[3], fillA = bg[4] or 255,
        strokeR = bc[1], strokeG = bc[2], strokeB = bc[3], strokeA = bc[4] or 180,
        strokeWidth = s.borderWidth or 0,
        cornerRadius = s.borderRadius or 0,
    }
end

return M
