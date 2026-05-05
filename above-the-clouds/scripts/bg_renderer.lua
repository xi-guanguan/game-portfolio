-- ============================================================================
-- 背景渲染模块 (Background Renderer)
-- 从 main.lua 提取的背景视差渲染系统
-- 所有状态通过全局 G 表读取
-- ============================================================================

local M = {}

-- ============================================================================
-- 视差层绘制
-- ============================================================================

---@param imgHandle integer  NanoVG 图片句柄
---@param speedRatio number  camera speed multiplier (0=static, 1=game speed)
---@param tileW number  tile width in logical px
---@param tileH number  tile height in logical px
---@param alpha number  opacity 0-255
---@param xDrift number  horizontal offset for sway animation
local function DrawParallaxLayer(imgHandle, speedRatio, tileW, tileH, alpha, xDrift)
    if not imgHandle or imgHandle < 0 then return end
    local vg = G.vg

    local scrollY = G.camY * speedRatio
    -- Tile offset: how much the tile shifts on screen
    local offsetY = -(scrollY % tileH)
    if offsetY > 0 then offsetY = offsetY - tileH end

    nvgSave(vg)
    nvgGlobalAlpha(vg, alpha / 255)

    -- Draw enough tiles to cover screen
    local y = offsetY
    local screenW = G.screenW
    local screenH = G.screenH
    while y < screenH + tileH do
        local paint = nvgImagePattern(vg, xDrift, y, tileW, tileH, 0, imgHandle, 1.0)
        nvgBeginPath(vg)
        nvgRect(vg, 0, y, screenW, tileH)
        nvgFillPaint(vg, paint)
        nvgFill(vg)
        y = y + tileH
    end

    nvgRestore(vg)
end

-- ============================================================================
-- 场景与过渡计算
-- ============================================================================

--- Returns primary scene, optional next scene, and blend alpha for transitions.
--- @param curH number  curHeight = groundY - camY
--- @return integer sceneA  current scene index (1-5)
--- @return integer|nil sceneB  scene being transitioned to (nil if steady)
--- @return number alpha  blend factor 0->1 toward sceneB
local function GetSceneAndAlpha(curH)
    local half = G.SCENE_TRANSITION * 0.5
    for i, thr in ipairs(G.SCENE_HEIGHTS) do
        if curH >= thr - half and curH <= thr + half then
            local a = (curH - (thr - half)) / G.SCENE_TRANSITION
            return i, i + 1, a
        end
    end
    local idx = 1
    for i, thr in ipairs(G.SCENE_HEIGHTS) do
        if curH >= thr then idx = i + 1 end
    end
    return idx, nil, 0
end

-- 导出供其他模块使用（如 HandleRender 的侧边栏天空渐变）
M.GetSceneAndAlpha = GetSceneAndAlpha

-- ============================================================================
-- 主背景绘制
-- ============================================================================

function M.Draw()
    local vg = G.vg
    local screenW = G.screenW
    local screenH = G.screenH
    local sceneImg = G.sceneImg
    local bgGround = G.bgGround
    local SCENE_DATA = G.SCENE_DATA
    local BG_TILE_H = G.BG_TILE_H
    local bgDriftTime = G.bgDriftTime
    local devBgOverlay = G.devBgOverlay
    local camY = G.camY
    local groundY = G.groundY
    local gameOffsetX = G.gameOffsetX
    local realScreenW = G.realScreenW

    local curH = (type(devBgOverlay) == "number") and devBgOverlay or (groundY - camY)
    local sA, sB, blend = GetSceneAndAlpha(curH)

    -- 1. Code gradient (S1 base; also shows through during S1->S2 blend)
    local h = math.min(5.0, math.max(0, curH) / 20000)

    local r1 = math.max(30,  math.floor(175 - h * 28))
    local g1 = math.max(50,  math.floor(220 - h * 32))
    local b1 = math.min(255, math.floor(245 - h * 5))
    local r2 = math.max(20,  math.floor(135 - h * 22))
    local g2 = math.max(40,  math.floor(195 - h * 28))
    local b2 = math.min(255, math.floor(235 + h * 3))
    if h > 3.0 then
        local t = (h - 3.0) / 2.0
        r1 = math.floor(r1 + t * 60)
        g1 = math.floor(g1 + t * 30)
        r2 = math.floor(r2 + t * 40)
    end
    local bg = nvgLinearGradient(vg, 0, 0, 0, screenH,
        nvgRGBA(r1, g1, b1, 255), nvgRGBA(r2, g2, b2, 255))
    nvgBeginPath(vg)
    nvgRect(vg, 0, 0, screenW, screenH)
    nvgFillPaint(vg, bg)
    nvgFill(vg)

    -- 2. Sky background images (S2-S5 opaque images overlay gradient)
    local function DrawSkyImg(idx, alpha)
        local handle = sceneImg.sky[idx]
        if not handle or handle < 0 then return end
        local paint = nvgImagePattern(vg, 0, 0, screenW, screenH, 0, handle, alpha)
        nvgBeginPath(vg)
        nvgRect(vg, 0, 0, screenW, screenH)
        nvgFillPaint(vg, paint)
        nvgFill(vg)
    end

    if sB then
        DrawSkyImg(sA, 1.0 - blend)
        DrawSkyImg(sB, blend)
    else
        DrawSkyImg(sA, 1.0)
    end

    -- 3. Scene parallax layers
    local drifts = {
        math.sin(bgDriftTime * 0.15) * 12,
        math.sin(bgDriftTime * 0.25 + 1.0) * 20,
        math.sin(bgDriftTime * 0.35 + 2.0) * 30,
        math.sin(bgDriftTime * 0.40 + 3.0) * 35,
    }

    --- Draw scene layers with optional scatter/gather transition
    --- @param sceneIdx number  scene index in SCENE_DATA
    --- @param sceneAlpha number  overall opacity 0-1
    --- @param mode string|nil  "leave"=scatter out, "enter"=gather in, nil=static
    --- @param t01 number  transition progress 0-1 (blend)
    local function DrawSceneLayers(sceneIdx, sceneAlpha, mode, t01)
        local layers = SCENE_DATA[sceneIdx].layers
        local n = #layers
        for li, layer in ipairs(layers) do
            local handle = sceneImg.layer[layer.key]
            local drift  = drifts[li] or drifts[3]
            local extraDrift = 0

            if mode == "leave" then
                -- Scatter outward: far layers lead, near layers follow
                local stagger = (li - 1) / math.max(1, n - 1) * 0.25
                local lt = math.max(0, math.min(1, (t01 - stagger) / (1 - stagger)))
                lt = lt * lt  -- ease-in: accelerate out
                local dir = (li % 2 == 1) and 1 or -1
                extraDrift = lt * screenW * 0.5 * dir
            elseif mode == "enter" then
                -- Gather inward: near layers settle first, far layers last
                local stagger = (n - li) / math.max(1, n - 1) * 0.25
                local lt = math.max(0, math.min(1, (t01 - stagger) / (1 - stagger)))
                lt = 1 - (1 - lt) * (1 - lt)  -- ease-out: decelerate in
                local dir = (li % 2 == 1) and -1 or 1
                extraDrift = (1 - lt) * screenW * 0.5 * dir
            end

            DrawParallaxLayer(handle, layer.speed, screenW, BG_TILE_H,
                math.floor(layer.aMax * sceneAlpha), drift + extraDrift)
        end
    end

    if sB then
        DrawSceneLayers(sA, 1.0 - blend, "leave", blend)
        DrawSceneLayers(sB, blend, "enter", blend)
    else
        DrawSceneLayers(sA, 1.0, nil, 0)
    end

    -- 4. Ground texture
    local gScreenY = groundY - camY
    if gScreenY < screenH + 10 then
        local groundH = screenH - gScreenY + 10
        if bgGround >= 0 then
            local tileW = screenW * 2
            local tileH = math.floor(screenW * 2 * 343 / 512)
            local groundOffset = math.floor(tileH * 0.35)
            local imgY = gScreenY - groundOffset
            local patternX = (screenW - tileW) / 2
            nvgResetScissor(vg)
            local paint = nvgImagePattern(vg, patternX, imgY, tileW, tileH, 0, bgGround, 1.0)
            nvgBeginPath(vg)
            nvgRect(vg, -gameOffsetX, imgY, realScreenW, groundH + groundOffset)
            nvgFillPaint(vg, paint)
            nvgFill(vg)
            nvgScissor(vg, 0, 0, screenW, screenH)
        else
            local grassGrad = nvgLinearGradient(vg, 0, gScreenY, 0, gScreenY + 20,
                nvgRGBA(139, 195, 74, 255), nvgRGBA(104, 159, 56, 255))
            nvgBeginPath(vg)
            nvgRect(vg, 0, gScreenY, screenW, groundH)
            nvgFillPaint(vg, grassGrad)
            nvgFill(vg)
        end
    end

    -- 5. DEV overlay (key 0 to toggle)
    if devBgOverlay ~= false then
        local label = sB and string.format("S%d->S%d a=%.2f", sA, sB, blend)
                          or  string.format("S%d", sA)
        local lock  = (type(devBgOverlay) == "number") and "[LOCK]" or ""
        useFont(vg, "sans")
        nvgFontSize(vg, 11)
        nvgFillColor(vg, nvgRGBAf(1, 1, 0, 0.9))
        nvgText(vg, 8, 18, string.format("H=%d %s %s", math.floor(curH), label, lock))
    end
end

return M
