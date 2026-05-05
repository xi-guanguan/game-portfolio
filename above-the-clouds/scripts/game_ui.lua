-- ============================================================================
-- Game UI Renderer (extracted from main.lua)
-- 分数显示、标题画面、FALLING 结算面板
-- 读取 G 表获取所有渲染状态
-- ============================================================================
local M = {}

function M.Draw()
    local vg        = G.vg
    local screenW   = G.screenW
    local screenH   = G.screenH
    local gameState = G.gameState
    local gameTime  = G.gameTime
    local img       = G.img
    local V         = G.V
    local hiScore   = G.hiScore
    local hiHeight  = G.hiHeight
    local maxHeight = G.maxHeight

    local STATE_READY   = G.STATE_READY
    local STATE_PLAYING = G.STATE_PLAYING
    local STATE_FALLING = G.STATE_FALLING

    local uiReadyTimer      = G.uiReadyTimer
    local uiScoreBumpTimer  = G.uiScoreBumpTimer
    local uiScoreBumpScale  = G.uiScoreBumpScale
    local fallingTimer       = G.fallingTimer
    local fallingDisplayScore  = G.fallingDisplayScore
    local fallingDisplayHeight = G.fallingDisplayHeight
    local fallingIsNewHiScore  = G.fallingIsNewHiScore

    local easeOutCubic = G.easeOutCubic
    local easeOutBack  = G.easeOutBack

    useFont(vg, "body")

    if gameState == STATE_READY then
        -- Entrance animation timing
        local entrT = math.min(1.0, uiReadyTimer / 0.6)  -- 0->1 over 0.6s
        local logoT = easeOutCubic(math.min(1.0, uiReadyTimer / 0.5))
        local subT  = easeOutCubic(math.max(0, math.min(1.0, (uiReadyTimer - 0.2) / 0.4)))
        local hiT   = easeOutCubic(math.max(0, math.min(1.0, (uiReadyTimer - 0.35) / 0.4)))

        -- Logo 图片 (水墨风格) -- fade in + slight scale up
        if img.logo and img.logo >= 0 then
            local logoScale = 0.92 + 0.08 * logoT  -- 0.92->1.0
            local logoW = screenW * 0.75 * logoScale
            local logoH = logoW * 343 / 512
            local logoX = (screenW - logoW) / 2
            local logoY = screenH * 0.14 + (1 - logoT) * 12  -- slight slide down
            nvgSave(vg)
            nvgGlobalAlpha(vg, logoT)
            local paint = nvgImagePattern(vg, logoX, logoY, logoW, logoH, 0, img.logo, 1.0)
            nvgBeginPath(vg)
            nvgRect(vg, logoX, logoY, logoW, logoH)
            nvgFillPaint(vg, paint)
            nvgFill(vg)
            nvgRestore(vg)
        end

        nvgTextAlign(vg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)

        -- Subtitle (pulsing + fade in)
        useFont(vg, "xiaokai")
        nvgFontSize(vg, 18)
        local pulse = math.floor(180 + 75 * math.sin(gameTime * 3))
        local subAlpha = math.floor(pulse * subT)
        nvgFillColor(vg, nvgRGBA(80, 60, 40, subAlpha))
        nvgText(vg, screenW / 2, screenH * 0.36 + (1 - subT) * 8, "点击屏幕开始", nil)

        -- High scores -- fade in with delay
        if hiScore > 0 then
            useFont(vg, "body")
            nvgFontSize(vg, 14)
            nvgFillColor(vg, nvgRGBA(120, 90, 40, math.floor(200 * hiT)))
            local hiHeightM = string.format("%.1fm", hiHeight / 100)
            nvgText(vg, screenW / 2, screenH * 0.40 + (1 - hiT) * 6, "最高分: " .. hiScore .. "  最高: " .. hiHeightM, nil)
        end

    elseif gameState == STATE_PLAYING then
        -- Current score (large, top center) with bump animation
        local scoreStr = tostring(V.score)
        local bumpScale = 1.0
        if uiScoreBumpTimer > 0 then
            local bt = 1 - (uiScoreBumpTimer / 0.25)
            bumpScale = 1.0 + (uiScoreBumpScale - 1.0) * (1 - bt) * (1 - bt)
        end

        useFont(vg, "title")
        nvgTextAlign(vg, NVG_ALIGN_CENTER + NVG_ALIGN_TOP)

        nvgSave(vg)
        local scoreBaseY = 70  -- 下移避免被左上角按钮遮挡
        local scoreCx = screenW / 2
        local scoreCy = scoreBaseY + 22  -- approximate text center
        nvgTranslate(vg, scoreCx, scoreCy)
        nvgScale(vg, bumpScale, bumpScale)
        nvgTranslate(vg, -scoreCx, -scoreCy)

        nvgFontSize(vg, 44)
        -- Shadow
        nvgFillColor(vg, nvgRGBA(0, 0, 0, 60))
        nvgText(vg, screenW / 2 + 2, scoreBaseY + 2, scoreStr, nil)
        -- Text
        nvgFillColor(vg, nvgRGBA(255, 255, 255, 255))
        nvgText(vg, screenW / 2, scoreBaseY, scoreStr, nil)
        nvgRestore(vg)

        -- Height (smaller, below score)
        useFont(vg, "body")
        local heightM = string.format("%.1fm", maxHeight / 100)
        nvgFontSize(vg, 16)
        nvgFillColor(vg, nvgRGBA(255, 255, 255, 180))
        nvgText(vg, screenW / 2, scoreBaseY + 48, heightM, nil)

        -- ── 经幡风向标（2000万分淡入）──
        if WIND.indicatorAlpha > 0.01 then
            local wa = WIND.indicatorAlpha
            local wdir = WIND.dir      -- -1 ~ +1
            local wstr = math.abs(wdir)  -- 0 ~ 1

            local flagX = 22   -- 设置按钮(10,10,44x44)中心X下方
            local flagY = 62   -- 设置按钮底部下方
            local poleH = 8    -- 短杆长度
            local clothW = 6   -- 幡布宽度
            local clothH = 40  -- 幡布长度

            nvgSave(vg)
            nvgGlobalAlpha(vg, wa)

            -- 短杆（金色横杆）
            nvgBeginPath(vg)
            nvgMoveTo(vg, flagX - 4, flagY)
            nvgLineTo(vg, flagX + 4, flagY)
            nvgStrokeColor(vg, nvgRGBA(218, 165, 32, 220))
            nvgStrokeWidth(vg, 2.0)
            nvgStroke(vg)

            -- 竖杆
            nvgBeginPath(vg)
            nvgMoveTo(vg, flagX, flagY)
            nvgLineTo(vg, flagX, flagY + poleH)
            nvgStrokeColor(vg, nvgRGBA(218, 165, 32, 200))
            nvgStrokeWidth(vg, 1.5)
            nvgStroke(vg)

            -- 幡布：顶部固定在杆底，下方随风弯曲
            -- 弯曲方向 = wdir，幅度 = wstr
            local topY = flagY + poleH
            local botY = topY + clothH
            local bendX = wdir * wstr * clothH * 0.7  -- 最大弯曲约28px

            -- 幡布左边缘
            local lx = flagX - clothW / 2
            local rx = flagX + clothW / 2
            -- 控制点：中段 + 底部
            local midY = topY + clothH * 0.4
            local cpBendMid = bendX * 0.5
            local cpBendBot = bendX

            -- 紫底幡布
            nvgBeginPath(vg)
            nvgMoveTo(vg, lx, topY)
            nvgBezierTo(vg,
                lx + cpBendMid * 0.3, midY,
                lx + cpBendBot * 0.8, botY - clothH * 0.15,
                lx + cpBendBot, botY)
            nvgLineTo(vg, rx + cpBendBot, botY)
            nvgBezierTo(vg,
                rx + cpBendBot * 0.8, botY - clothH * 0.15,
                rx + cpBendMid * 0.3, midY,
                rx, topY)
            nvgClosePath(vg)
            nvgFillColor(vg, nvgRGBA(120, 60, 160, 200))
            nvgFill(vg)

            -- 金色边框
            nvgStrokeColor(vg, nvgRGBA(218, 165, 32, 180))
            nvgStrokeWidth(vg, 1.0)
            nvgStroke(vg)

            -- 幡布上的横纹装饰（中国风）
            for i = 1, 3 do
                local frac = 0.2 + i * 0.2  -- 0.4, 0.6, 0.8
                local ly = topY + clothH * frac
                local lBend = bendX * frac
                nvgBeginPath(vg)
                nvgMoveTo(vg, lx + lBend * 0.9, ly)
                nvgLineTo(vg, rx + lBend * 0.9, ly)
                nvgStrokeColor(vg, nvgRGBA(218, 165, 32, 100))
                nvgStrokeWidth(vg, 0.5)
                nvgStroke(vg)
            end

            nvgRestore(vg)
        end

    elseif gameState == STATE_FALLING then
        -- FALLING cutscene: show run results with smooth animations
        local cx = screenW / 2
        -- Staggered eased fade-in for each element
        local panelT  = easeOutCubic(math.min(1.0, fallingTimer / 0.4))
        local scoreT  = easeOutBack(math.max(0, math.min(1.0, (fallingTimer - 0.15) / 0.4)))
        local labelT  = easeOutCubic(math.max(0, math.min(1.0, (fallingTimer - 0.25) / 0.35)))
        local heightT = easeOutCubic(math.max(0, math.min(1.0, (fallingTimer - 0.35) / 0.35)))
        local badgeT  = easeOutBack(math.max(0, math.min(1.0, (fallingTimer - 0.5) / 0.4)))
        local alpha = math.floor(255 * panelT)

        nvgTextAlign(vg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)

        -- Semi-transparent panel -- slides down from above
        local panelH = 160
        local panelY = screenH * 0.25 + (1 - panelT) * (-30)  -- slide from -30px
        nvgBeginPath(vg)
        nvgRoundedRect(vg, cx - 140, panelY - panelH / 2, 280, panelH, 16)
        nvgFillColor(vg, nvgRGBA(0, 0, 0, math.floor(100 * panelT)))
        nvgFill(vg)

        -- Score (大数字) -- scales in with overshoot
        local scoreScale = 0.5 + 0.5 * scoreT
        nvgSave(vg)
        nvgTranslate(vg, cx, panelY - 40)
        nvgScale(vg, scoreScale, scoreScale)
        nvgTranslate(vg, -cx, -(panelY - 40))
        useFont(vg, "title")
        nvgFontSize(vg, 48)
        nvgFillColor(vg, nvgRGBA(255, 255, 255, math.floor(255 * scoreT)))
        nvgText(vg, cx, panelY - 40, tostring(fallingDisplayScore), nil)
        nvgRestore(vg)

        -- "分" label -- fade in with delay
        useFont(vg, "xiaokai")
        nvgFontSize(vg, 18)
        nvgFillColor(vg, nvgRGBA(255, 255, 255, math.floor(180 * labelT)))
        nvgText(vg, cx, panelY - 10 + (1 - labelT) * 6, "分", nil)

        -- Height -- slide up + fade in
        local heightStr = string.format("%.1fm", fallingDisplayHeight / 100)
        useFont(vg, "body")
        nvgFontSize(vg, 22)
        nvgFillColor(vg, nvgRGBA(200, 230, 255, math.floor(255 * heightT)))
        nvgText(vg, cx, panelY + 20 + (1 - heightT) * 8, "高度 " .. heightStr, nil)

        -- New record badge -- pop in with overshoot + pulse
        if fallingIsNewHiScore then
            local badgeScale = badgeT * (0.8 + 0.2 * easeOutBack(badgeT))
            nvgSave(vg)
            nvgTranslate(vg, cx, panelY + 52)
            nvgScale(vg, badgeScale, badgeScale)
            nvgTranslate(vg, -cx, -(panelY + 52))
            useFont(vg, "xiaokai")
            nvgFontSize(vg, 22)
            local pulse = math.floor(200 + 55 * math.sin(gameTime * 5))
            nvgFillColor(vg, nvgRGBA(255, 220, 50, math.floor(math.min(pulse, 255) * badgeT)))
            nvgText(vg, cx, panelY + 52, "新纪录!", nil)
            nvgRestore(vg)
        elseif hiScore > 0 then
            useFont(vg, "body")
            nvgFontSize(vg, 14)
            nvgFillColor(vg, nvgRGBA(255, 255, 255, math.floor(128 * badgeT)))
            nvgText(vg, cx, panelY + 52 + (1 - badgeT) * 6, "最高分: " .. hiScore, nil)
        end

    end

    -- ── "风起"横幅（250万分首次触发）──
    local wbt = G.windBannerTimer or -1
    if wbt > 0 then
        local DURATION = 3.0
        local elapsed = DURATION - wbt

        -- 动画阶段：入场0~0.5s → 持续 → 退场最后0.6s
        local enterT = math.min(1.0, elapsed / 0.5)              -- 0→1
        local exitT  = math.max(0, math.min(1.0, wbt / 0.6))     -- 1→0
        local alpha  = math.min(enterT, exitT)                    -- 综合不透明度
        local slideY = (1 - easeOutCubic(enterT)) * (-60)         -- 从上方滑入
            + (1 - exitT) * (-30)                                 -- 退场上滑

        if alpha > 0.01 then
            local cx = screenW / 2
            local cy = screenH * 0.22 + slideY

            nvgSave(vg)
            nvgGlobalAlpha(vg, alpha)

            -- ── 背景：紫色渐变条 ──
            local banW = math.min(320, screenW * 0.75)
            local banH = 52
            local bx = cx - banW / 2
            local by = cy - banH / 2

            -- 外发光（金色柔光）
            local glowPaint = nvgBoxGradient(vg, bx - 4, by - 4, banW + 8, banH + 8,
                16, 20, nvgRGBA(218, 165, 32, math.floor(60 * alpha)), nvgRGBA(0, 0, 0, 0))
            nvgBeginPath(vg)
            nvgRoundedRect(vg, bx - 20, by - 20, banW + 40, banH + 40, 24)
            nvgFillPaint(vg, glowPaint)
            nvgFill(vg)

            -- 主背景（深紫渐变）
            local bgPaint = nvgLinearGradient(vg, bx, by, bx + banW, by,
                nvgRGBA(60, 20, 90, 230), nvgRGBA(90, 35, 130, 230))
            nvgBeginPath(vg)
            nvgRoundedRect(vg, bx, by, banW, banH, 8)
            nvgFillPaint(vg, bgPaint)
            nvgFill(vg)

            -- 金色边框
            nvgStrokeColor(vg, nvgRGBA(218, 175, 62, 200))
            nvgStrokeWidth(vg, 1.5)
            nvgStroke(vg)

            -- ── 装饰：两侧金色横线 ──
            local lineW = banW * 0.22
            local lineY = cy

            -- 左侧横线
            local leftPaint = nvgLinearGradient(vg, bx + 12, lineY, bx + 12 + lineW, lineY,
                nvgRGBA(218, 175, 62, 0), nvgRGBA(218, 175, 62, 180))
            nvgBeginPath(vg)
            nvgMoveTo(vg, bx + 12, lineY)
            nvgLineTo(vg, bx + 12 + lineW, lineY)
            nvgStrokeWidth(vg, 1.0)
            nvgStrokePaint(vg, leftPaint)
            nvgStroke(vg)

            -- 右侧横线
            local rightPaint = nvgLinearGradient(vg, bx + banW - 12 - lineW, lineY, bx + banW - 12, lineY,
                nvgRGBA(218, 175, 62, 180), nvgRGBA(218, 175, 62, 0))
            nvgBeginPath(vg)
            nvgMoveTo(vg, bx + banW - 12 - lineW, lineY)
            nvgLineTo(vg, bx + banW - 12, lineY)
            nvgStrokeWidth(vg, 1.0)
            nvgStrokePaint(vg, rightPaint)
            nvgStroke(vg)

            -- ── 文字 ──
            nvgTextAlign(vg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)

            -- "风起" 主文字（金色，脉冲发光）
            local pulse = 0.85 + 0.15 * math.sin(gameTime * 4)
            useFont(vg, "title")
            nvgFontSize(vg, 30)

            -- 文字阴影
            nvgFillColor(vg, nvgRGBA(0, 0, 0, math.floor(80 * alpha)))
            nvgText(vg, cx + 1.5, cy + 1.5, "风起", nil)

            -- 金色主文字
            local gR = math.floor(255 * pulse)
            local gG = math.floor(215 * pulse)
            local gB = math.floor(60 * pulse)
            nvgFillColor(vg, nvgRGBA(gR, gG, gB, 255))
            nvgText(vg, cx, cy, "风起", nil)

            nvgRestore(vg)
        end
    end

    -- ── 场景切换报幕（古风艺术字，无背景条）──
    local sbt = G.sceneBannerTimer or -1
    if sbt > 0 and G.sceneBannerText and G.sceneBannerText ~= "" then
        local DURATION = 3.0
        local elapsed = DURATION - sbt

        -- 动画：入场0~0.6s → 持续 → 退场最后0.8s
        local enterT = math.min(1.0, elapsed / 0.6)
        local exitT  = math.max(0, math.min(1.0, sbt / 0.8))
        local alpha  = math.min(enterT, exitT)
        local slideY = (1 - easeOutCubic(enterT)) * (-50)
            + (1 - exitT) * (-20)

        if alpha > 0.01 then
            local cx = screenW / 2
            local cy = screenH * 0.20 + slideY
            local txt = G.sceneBannerText

            nvgSave(vg)
            nvgGlobalAlpha(vg, alpha)

            -- ── 装饰：两侧渐变金线 ──
            local lineW = math.min(100, screenW * 0.18)
            local charCount = math.max(2, math.floor(#txt / 3))  -- UTF-8 中文3字节/字
            local textHalfW = 17 * charCount * 0.5  -- 粗估文字半宽（34号字约17px/字）
            local lineGap = textHalfW + 14

            -- 左侧线
            local lp = nvgLinearGradient(vg, cx - lineGap - lineW, cy, cx - lineGap, cy,
                nvgRGBA(218, 175, 62, 0), nvgRGBA(218, 175, 62, 160))
            nvgBeginPath(vg)
            nvgMoveTo(vg, cx - lineGap - lineW, cy)
            nvgLineTo(vg, cx - lineGap, cy)
            nvgStrokeWidth(vg, 1.2)
            nvgStrokePaint(vg, lp)
            nvgStroke(vg)

            -- 右侧线
            local rp = nvgLinearGradient(vg, cx + lineGap, cy, cx + lineGap + lineW, cy,
                nvgRGBA(218, 175, 62, 160), nvgRGBA(218, 175, 62, 0))
            nvgBeginPath(vg)
            nvgMoveTo(vg, cx + lineGap, cy)
            nvgLineTo(vg, cx + lineGap + lineW, cy)
            nvgStrokeWidth(vg, 1.2)
            nvgStrokePaint(vg, rp)
            nvgStroke(vg)

            -- ── 文字：金色脉冲发光 ──
            nvgTextAlign(vg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
            local pulse = 0.80 + 0.20 * math.sin(gameTime * 3.5)
            useFont(vg, "title")
            nvgFontSize(vg, 34)

            -- 外发光（大号模糊文字模拟）
            nvgFontBlur(vg, 6)
            nvgFillColor(vg, nvgRGBA(255, 200, 60, math.floor(80 * pulse)))
            nvgText(vg, cx, cy, txt, nil)

            -- 文字阴影
            nvgFontBlur(vg, 0)
            nvgFillColor(vg, nvgRGBA(40, 10, 0, math.floor(120 * alpha)))
            nvgText(vg, cx + 1.5, cy + 2, txt, nil)

            -- 金色主文字
            local gR = math.floor(255 * pulse)
            local gG = math.floor(218 * pulse)
            local gB = math.floor(65 * pulse)
            nvgFillColor(vg, nvgRGBA(gR, gG, gB, 255))
            nvgText(vg, cx, cy, txt, nil)

            nvgRestore(vg)
        end
    end

    -- ── Dev Panel (手机开发者传送面板) ──
    if G.devPanelOpen and gameState == STATE_READY then
        local pw, ph = 200, 451
        local panelX = screenW / 2 - pw / 2
        local panelY = screenH / 2 - ph / 2
        local btnW, btnH, bGap = 170, 32, 5
        local bx = screenW / 2 - btnW / 2
        local by = panelY + 36

        -- 半透明遮罩
        nvgSave(vg)
        nvgBeginPath(vg)
        nvgRect(vg, 0, 0, screenW, screenH)
        nvgFillColor(vg, nvgRGBA(0, 0, 0, 120))
        nvgFill(vg)

        -- 面板背景（深紫渐变）
        local bgP = nvgLinearGradient(vg, panelX, panelY, panelX, panelY + ph,
            nvgRGBA(45, 15, 70, 240), nvgRGBA(30, 10, 50, 240))
        nvgBeginPath(vg)
        nvgRoundedRect(vg, panelX, panelY, pw, ph, 10)
        nvgFillPaint(vg, bgP)
        nvgFill(vg)
        nvgStrokeColor(vg, nvgRGBA(218, 175, 62, 160))
        nvgStrokeWidth(vg, 1.5)
        nvgStroke(vg)

        -- 标题
        nvgTextAlign(vg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
        useFont(vg, "title")
        nvgFontSize(vg, 16)
        nvgFillColor(vg, nvgRGBA(218, 195, 82, 220))
        nvgText(vg, screenW / 2, panelY + 18, "DEV 传送", nil)

        -- 按钮列表
        local allSkinsUnlocked = G.CloudSkin and G.CloudSkin.unlockedBits == (1 << G.CloudSkin.SKIN_COUNT) - 1
        local skinLabel = allSkinsUnlocked and "皮肤锁定" or "皮肤全解"
        local checkinDays = G.Checkin and G.Checkin.GetSignedCount and G.Checkin.GetSignedCount() or 0
        local labels = { "S2前 (18k)", "S3前 (68k)", "S4前 (248k)", "S5前 (848k)", "风前 (240w)",
            "+1冲刺 (x" .. tostring(G.DashCharge and G.DashCharge.adCharges or 0) .. ")",
            skinLabel,
            "清除皮肤",
            "签到+1 (d" .. checkinDays .. ")",
            "签到清除",
            "关闭" }
        useFont(vg, "body")
        nvgFontSize(vg, 14)

        -- 按钮索引常量 (1-5=传送, 6=冲刺, 7=皮肤全解, 8=清除皮肤, 9=签到+1, 10=签到清除, 11=关闭)
        local IDX_CHARGE = 6
        local IDX_SKIN   = 7
        local IDX_SKIN_RESET = 8
        local IDX_CHECKIN = 9
        local IDX_CHECKIN_RESET = 10
        local IDX_CLOSE  = #labels

        for i, label in ipairs(labels) do
            local btnY = by + (i - 1) * (btnH + bGap)
            local isClose = (i == IDX_CLOSE)
            local isSkin = (i == IDX_SKIN)
            local isCharge = (i == IDX_CHARGE)
            local isSkinReset = (i == IDX_SKIN_RESET)
            local isCheckin = (i == IDX_CHECKIN)
            local isCheckinReset = (i == IDX_CHECKIN_RESET)

            nvgBeginPath(vg)
            nvgRoundedRect(vg, bx, btnY, btnW, btnH, 6)
            if isClose then
                nvgFillColor(vg, nvgRGBA(80, 30, 30, 200))
            elseif isSkin then
                if allSkinsUnlocked then
                    local bp = nvgLinearGradient(vg, bx, btnY, bx + btnW, btnY,
                        nvgRGBA(120, 60, 15, 200), nvgRGBA(160, 80, 20, 200))
                    nvgFillPaint(vg, bp)
                else
                    local bp = nvgLinearGradient(vg, bx, btnY, bx + btnW, btnY,
                        nvgRGBA(20, 50, 100, 200), nvgRGBA(30, 70, 140, 200))
                    nvgFillPaint(vg, bp)
                end
            elseif isSkinReset then
                -- 红橙色（清除皮肤）
                local bp = nvgLinearGradient(vg, bx, btnY, bx + btnW, btnY,
                    nvgRGBA(100, 35, 20, 200), nvgRGBA(140, 50, 25, 200))
                nvgFillPaint(vg, bp)
            elseif isCheckin then
                -- 青色（签到模拟）
                local bp = nvgLinearGradient(vg, bx, btnY, bx + btnW, btnY,
                    nvgRGBA(20, 70, 80, 200), nvgRGBA(30, 100, 110, 200))
                nvgFillPaint(vg, bp)
            elseif isCheckinReset then
                -- 品红色（签到清除）
                local bp = nvgLinearGradient(vg, bx, btnY, bx + btnW, btnY,
                    nvgRGBA(80, 20, 60, 200), nvgRGBA(110, 30, 80, 200))
                nvgFillPaint(vg, bp)
            elseif isCharge then
                local bp = nvgLinearGradient(vg, bx, btnY, bx + btnW, btnY,
                    nvgRGBA(25, 70, 40, 200), nvgRGBA(35, 100, 55, 200))
                nvgFillPaint(vg, bp)
            else
                local bp = nvgLinearGradient(vg, bx, btnY, bx + btnW, btnY,
                    nvgRGBA(60, 25, 90, 200), nvgRGBA(80, 35, 120, 200))
                nvgFillPaint(vg, bp)
            end
            nvgFill(vg)
            if isClose then
                nvgStrokeColor(vg, nvgRGBA(180, 80, 60, 160))
            elseif isSkin then
                nvgStrokeColor(vg, allSkinsUnlocked and nvgRGBA(220, 140, 40, 160) or nvgRGBA(60, 140, 220, 160))
            elseif isSkinReset then
                nvgStrokeColor(vg, nvgRGBA(200, 100, 60, 160))
            elseif isCheckin then
                nvgStrokeColor(vg, nvgRGBA(80, 200, 210, 160))
            elseif isCheckinReset then
                nvgStrokeColor(vg, nvgRGBA(200, 80, 150, 160))
            elseif isCharge then
                nvgStrokeColor(vg, nvgRGBA(80, 200, 120, 160))
            else
                nvgStrokeColor(vg, nvgRGBA(218, 175, 62, 120))
            end
            nvgStrokeWidth(vg, 1.0)
            nvgStroke(vg)

            -- 按钮文字
            nvgTextAlign(vg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
            if isSkin then
                nvgFillColor(vg, allSkinsUnlocked and nvgRGBA(255, 200, 100, 240) or nvgRGBA(140, 200, 255, 240))
            elseif isSkinReset then
                nvgFillColor(vg, nvgRGBA(255, 160, 120, 240))
            elseif isCheckin then
                nvgFillColor(vg, nvgRGBA(140, 240, 255, 240))
            elseif isCheckinReset then
                nvgFillColor(vg, nvgRGBA(255, 140, 200, 240))
            elseif isCharge then
                nvgFillColor(vg, nvgRGBA(140, 255, 180, 240))
            else
                nvgFillColor(vg, nvgRGBA(255, 230, 180, 220))
            end
            nvgText(vg, screenW / 2, btnY + btnH / 2, label, nil)
        end

        nvgRestore(vg)
    end
end

return M
