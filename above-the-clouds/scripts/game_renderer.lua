-- ============================================================================
-- game_renderer.lua — 游戏对象渲染（云、马、玩家、弹窗）
-- 所有状态通过全局 G 表读取，由 main.lua 每帧 syncToG() 同步
-- ============================================================================

local M = {}

-- ============================================================================
-- DrawClouds: 绘制云彩平台
-- ============================================================================
function M.DrawClouds()
    local clouds   = G.clouds
    local camY     = G.camY
    local screenH  = G.screenH
    local CLOUD_W  = G.CLOUD_W
    local CLOUD_H  = G.CLOUD_H
    local imgT     = G.img
    local EffX     = G.EffX
    local EffY     = G.EffY
    local DrawSpr  = G.DrawSprite
    local skinSq   = G.cloudSkinSquare  -- 皮肤云图是1:1正方形
    local v        = G.vg

    for _, c in ipairs(clouds) do
        local drawX = EffX(c)
        local drawY = EffY(c)
        local sy = drawY - camY
        if sy > -CLOUD_H * 2 and sy < screenH + CLOUD_H * 2 then
            local s = c.scale
            local imgC = imgT.cloud
            if c.sinking then
                s = s * (c.sinkScale or 1.0)
                imgC = imgT.cloud_hit
            elseif c.hit then
                imgC = imgT.cloud_hit
            end
            local w = CLOUD_W * s
            local h = CLOUD_H * s
            local flip = c.mirrorFlip or false

            if skinSq and v then
                -- 皮肤云图(256x256正方形): cover-fit 到 w×h，保持1:1比例不压扁
                local alpha = c.alpha or 1.0
                nvgSave(v)
                if flip then
                    nvgTranslate(v, drawX, 0)
                    nvgScale(v, -1, 1)
                    nvgTranslate(v, -drawX, 0)
                end
                -- 以 w×(192/256) 为基准：将256px皮肤云缩小到192px等效尺寸
                local patW = w * (192 / 256)
                local patH = patW  -- 1:1
                local patX = drawX - patW / 2
                local patY = sy - patH / 2
                local paint = nvgImagePattern(v, patX, patY, patW, patH, 0, imgC, alpha)
                nvgBeginPath(v)
                nvgRect(v, drawX - w / 2, sy - h / 2, w, h)
                nvgFillPaint(v, paint)
                nvgFill(v)
                nvgRestore(v)
            else
                -- 默认白云(192x129): 原始拉伸渲染
                DrawSpr(imgC, drawX, sy, w, h, flip, c.alpha)
            end
        end
    end
end

-- ============================================================================
-- DrawHorses: 绘制移动马匹
-- ============================================================================
function M.DrawHorses()
    local horses   = G.horses
    local camY     = G.camY
    local screenH  = G.screenH
    local HORSE_W  = G.HORSE_W
    local HORSE_H  = G.HORSE_H
    local imgT     = G.img
    local EffX     = G.EffX
    local EffY     = G.EffY
    local DrawSpr  = G.DrawSprite

    for _, h in ipairs(horses) do
        local drawX = EffX(h)
        local drawY = EffY(h)
        local sy = drawY - camY
        local hw = HORSE_W * h.scale
        local hh = HORSE_H * h.scale
        if sy > -hh and sy < screenH + hh then
            local flip = h.vx > 0
            DrawSpr(imgT.horse, drawX, sy, hw, hh, flip, 1.0)
        end
    end
end

-- ============================================================================
-- DrawPlayer: 绘制玩家（含着地形变）
-- ============================================================================
function M.DrawPlayer()
    local vg       = G.vg
    local camY     = G.camY
    local px       = G.px
    local py       = G.py
    local pState   = G.pState
    local pFlip    = G.pFlip
    local imgT     = G.img
    local PLAYER_SIZE = G.PLAYER_SIZE
    local DrawSpr  = G.DrawSprite
    local GetSS    = G.GetSquashStretch

    local sy = py - camY
    local spriteImg = imgT.stand
    if pState == "run" then
        spriteImg = imgT.run
    elseif pState == "jump" then
        spriteImg = imgT.jump
    elseif pState == "fall" then
        spriteImg = imgT.fall
    end

    -- Apply squash & stretch on landing
    local sqX, sqY = GetSS(G.landSquashTimer, G.LAND_SQUASH_DURATION, G.landSquashIntensity)
    if sqX ~= 1 or sqY ~= 1 then
        nvgSave(vg)
        local footY = sy + PLAYER_SIZE / 2
        nvgTranslate(vg, px, footY)
        nvgScale(vg, sqX, sqY)
        nvgTranslate(vg, -px, -footY)
        DrawSpr(spriteImg, px, sy, PLAYER_SIZE, PLAYER_SIZE, pFlip, 1.0)
        nvgRestore(vg)
    else
        DrawSpr(spriteImg, px, sy, PLAYER_SIZE, PLAYER_SIZE, pFlip, 1.0)
    end
end

-- ============================================================================
-- DrawPopups: 绘制分数弹窗
-- ============================================================================
function M.DrawPopups()
    local vg      = G.vg
    local popups  = G.popups
    local camY    = G.camY

    useFont(vg, "combo")
    nvgTextAlign(vg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)

    for _, p in ipairs(popups) do
        local sy = p.y - camY
        local alpha = math.floor(255 * math.max(0, p.timer / 0.8))

        local combo = p.combo or 0
        local fontSize = math.min(36, 18 + combo)
        nvgFontSize(vg, fontSize)

        local r = 255
        local g = math.max(100, math.floor(255 - combo * 8))
        local b = math.max(0, math.floor(80 - combo * 4))

        -- Shadow
        nvgFillColor(vg, nvgRGBA(0, 0, 0, math.floor(alpha * 0.4)))
        nvgText(vg, p.x + 1, sy + 1, p.text, nil)
        -- Text
        nvgFillColor(vg, nvgRGBA(r, g, b, alpha))
        nvgText(vg, p.x, sy, p.text, nil)
    end
end

return M
