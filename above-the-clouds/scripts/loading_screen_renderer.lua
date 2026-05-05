-- ============================================================================
-- Loading Screen Renderer (extracted from main.lua)
-- 读取 G 表获取所有渲染状态
-- ============================================================================
local M = {}

function M.Draw()
    local vg       = G.vg
    local screenW  = G.screenW
    local screenH  = G.screenH
    local loadingTimer    = G.loadingTimer
    local loadingProgress = G.loadingProgress
    local loadingDone     = G.loadingDone
    local loadingFadeOut  = G.loadingFadeOut
    local img      = G.img

    -- 天空渐变背景（与游戏起始状态相同的浅蓝色）
    local bg = nvgLinearGradient(vg, 0, 0, 0, screenH,
        nvgRGBA(175, 220, 245, 255), nvgRGBA(135, 195, 235, 255))
    nvgBeginPath(vg)
    nvgRect(vg, 0, 0, screenW, screenH)
    nvgFillPaint(vg, bg)
    nvgFill(vg)

    -- 淡出阶段：整体透明度渐变
    local alpha = 1.0
    if loadingFadeOut > 0 then
        alpha = 1.0 - loadingFadeOut
    end
    nvgSave(vg)
    nvgGlobalAlpha(vg, alpha)

    local cx = screenW / 2

    -- ── Logo 图片（如果已加载） ──
    local logoBottomY = screenH * 0.38
    if img.logo and img.logo >= 0 then
        local logoW = screenW * 0.65
        local logoH = logoW * 343 / 512
        local logoX = (screenW - logoW) / 2
        local logoY = screenH * 0.12
        logoBottomY = logoY + logoH + 16

        -- 呼吸光效
        local breathe = 0.92 + 0.08 * math.sin(loadingTimer * 1.8)
        local bW = logoW * breathe
        local bH = logoH * breathe
        local bX = (screenW - bW) / 2
        local bY = logoY + (logoH - bH) / 2

        local paint = nvgImagePattern(vg, bX, bY, bW, bH, 0, img.logo, 1.0)
        nvgBeginPath(vg)
        nvgRect(vg, bX, bY, bW, bH)
        nvgFillPaint(vg, paint)
        nvgFill(vg)
    end

    -- ── 中国风面板框 ──
    local pw = math.min(280, screenW * 0.75)
    local ph = 120
    local panelX = cx - pw / 2
    local panelY = logoBottomY + 10
    local r = 14

    -- 外发光
    local glow = nvgBoxGradient(vg, panelX - 4, panelY - 4, pw + 8, ph + 8, r + 4, 18,
        nvgRGBA(180, 140, 60, 40), nvgRGBA(0, 0, 0, 0))
    nvgBeginPath(vg)
    nvgRoundedRect(vg, panelX - 10, panelY - 10, pw + 20, ph + 20, r + 6)
    nvgFillPaint(vg, glow)
    nvgFill(vg)

    -- 主体背景（深紫渐变）
    local bgGrad = nvgLinearGradient(vg, panelX, panelY, panelX, panelY + ph,
        nvgRGBA(25, 15, 40, 230), nvgRGBA(15, 8, 25, 240))
    nvgBeginPath(vg)
    nvgRoundedRect(vg, panelX, panelY, pw, ph, r)
    nvgFillPaint(vg, bgGrad)
    nvgFill(vg)

    -- 内装饰层
    local innerGrad = nvgLinearGradient(vg, panelX, panelY, panelX + pw, panelY + ph,
        nvgRGBA(180, 140, 60, 10), nvgRGBA(120, 80, 30, 6))
    nvgBeginPath(vg)
    nvgRoundedRect(vg, panelX + 3, panelY + 3, pw - 6, ph - 6, r - 2)
    nvgFillPaint(vg, innerGrad)
    nvgFill(vg)

    -- 金色外边框
    nvgBeginPath(vg)
    nvgRoundedRect(vg, panelX, panelY, pw, ph, r)
    nvgStrokeWidth(vg, 2.0)
    nvgStrokeColor(vg, nvgRGBA(200, 160, 60, 160))
    nvgStroke(vg)

    -- 内边框
    nvgBeginPath(vg)
    nvgRoundedRect(vg, panelX + 3, panelY + 3, pw - 6, ph - 6, r - 2)
    nvgStrokeWidth(vg, 1)
    nvgStrokeColor(vg, nvgRGBA(220, 180, 80, 50))
    nvgStroke(vg)

    -- 四角装饰
    local cornerLen = 16
    local cornerOff = 7
    nvgStrokeWidth(vg, 1.5)
    nvgStrokeColor(vg, nvgRGBA(220, 180, 80, 130))
    -- 左上
    nvgBeginPath(vg)
    nvgMoveTo(vg, panelX + cornerOff, panelY + cornerOff + cornerLen)
    nvgLineTo(vg, panelX + cornerOff, panelY + cornerOff)
    nvgLineTo(vg, panelX + cornerOff + cornerLen, panelY + cornerOff)
    nvgStroke(vg)
    -- 右上
    nvgBeginPath(vg)
    nvgMoveTo(vg, panelX + pw - cornerOff - cornerLen, panelY + cornerOff)
    nvgLineTo(vg, panelX + pw - cornerOff, panelY + cornerOff)
    nvgLineTo(vg, panelX + pw - cornerOff, panelY + cornerOff + cornerLen)
    nvgStroke(vg)
    -- 左下
    nvgBeginPath(vg)
    nvgMoveTo(vg, panelX + cornerOff, panelY + ph - cornerOff - cornerLen)
    nvgLineTo(vg, panelX + cornerOff, panelY + ph - cornerOff)
    nvgLineTo(vg, panelX + cornerOff + cornerLen, panelY + ph - cornerOff)
    nvgStroke(vg)
    -- 右下
    nvgBeginPath(vg)
    nvgMoveTo(vg, panelX + pw - cornerOff - cornerLen, panelY + ph - cornerOff)
    nvgLineTo(vg, panelX + pw - cornerOff, panelY + ph - cornerOff)
    nvgLineTo(vg, panelX + pw - cornerOff, panelY + ph - cornerOff - cornerLen)
    nvgStroke(vg)

    -- ── 提示文字 ──
    local textY = panelY + 30
    useFont(vg, "body")
    nvgFontSize(vg, 16)
    nvgTextAlign(vg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)

    -- 加载提示（带省略号动画）
    local dots = string.rep(".", math.floor(loadingTimer * 2) % 4)
    local loadingText = "正在准备资源" .. dots
    if loadingDone and loadingProgress >= 0.99 then
        loadingText = "准备完毕"
    end
    nvgFillColor(vg, nvgRGBA(0, 0, 0, 60))
    nvgText(vg, cx + 1, textY + 1, loadingText, nil)
    nvgFillColor(vg, nvgRGBA(255, 235, 180, 230))
    nvgText(vg, cx, textY, loadingText, nil)

    -- ── 进度条 ──
    local barMargin = 28
    local barX = panelX + barMargin
    local barW = pw - barMargin * 2
    local barH = 14
    local barY = panelY + ph - 38
    local barR = barH / 2

    -- 进度条背景槽
    nvgBeginPath(vg)
    nvgRoundedRect(vg, barX, barY, barW, barH, barR)
    nvgFillColor(vg, nvgRGBA(0, 0, 0, 100))
    nvgFill(vg)
    nvgBeginPath(vg)
    nvgRoundedRect(vg, barX, barY, barW, barH, barR)
    nvgStrokeWidth(vg, 1)
    nvgStrokeColor(vg, nvgRGBA(200, 160, 60, 60))
    nvgStroke(vg)

    -- 进度条填充（金色渐变 + 流光）
    local fillW = math.max(barH, barW * loadingProgress)  -- 最小=圆角直径
    local barGrad = nvgLinearGradient(vg, barX, barY, barX, barY + barH,
        nvgRGBA(220, 180, 60, 255), nvgRGBA(180, 130, 30, 255))
    nvgBeginPath(vg)
    nvgRoundedRect(vg, barX, barY, fillW, barH, barR)
    nvgFillPaint(vg, barGrad)
    nvgFill(vg)

    -- 流光高光
    if loadingProgress > 0.05 then
        local shimmer = math.sin(loadingTimer * 3.0) * 0.5 + 0.5
        local hlX = barX + fillW * 0.3
        local hlW = fillW * 0.4
        local hlGrad = nvgLinearGradient(vg, hlX, barY, hlX + hlW, barY,
            nvgRGBA(255, 255, 220, math.floor(80 * shimmer)),
            nvgRGBA(255, 255, 220, 0))
        nvgBeginPath(vg)
        nvgRoundedRect(vg, barX, barY + 1, fillW, barH * 0.45, barR)
        nvgFillPaint(vg, hlGrad)
        nvgFill(vg)
    end

    -- 进度百分比
    nvgFontSize(vg, 11)
    local pct = math.floor(loadingProgress * 100)
    nvgFillColor(vg, nvgRGBA(0, 0, 0, 80))
    nvgText(vg, cx + 1, barY + barH / 2 + 1, pct .. "%", nil)
    nvgFillColor(vg, nvgRGBA(255, 250, 230, 255))
    nvgText(vg, cx, barY + barH / 2, pct .. "%", nil)

    nvgRestore(vg)
end

return M
