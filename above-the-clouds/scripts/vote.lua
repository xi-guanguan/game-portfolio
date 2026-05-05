---@diagnostic disable: undefined-global
-- ============================================================================
-- 更新投票模块 (Vote Panel)
-- NanoVG 手绘中国风面板 + 激励视频广告投票 + clientCloud 数据存储
-- ============================================================================

local VoteConfig  = require "vote_config"
local Leaderboard = require "leaderboard"
local DashCharge  = require "dash_charge"
local AdStats     = require "gm_ad_stats"
local AdRecovery  = require "ad_recovery"

local Vote = {}

-- ── 状态 ──
Vote.visible    = false
Vote.loading    = false       -- 正在加载云端数据
Vote.adLoading  = nil         -- 正在播放广告的方案: "a" / "b" / nil
Vote.hasVoted   = false       -- 是否曾投过票（控制比例条显示）
Vote.todayCount = 0           -- 今日已投次数
Vote.todayDate  = ""          -- 今日日期缓存
Vote.totalA     = 0           -- 方案A全局总票数
Vote.totalB     = 0           -- 方案B全局总票数
Vote.myA        = 0           -- 我的A票数
Vote.myB        = 0           -- 我的B票数
Vote.lastFetch  = 0           -- 上次拉取时间

-- ── 兑换码状态 ──
Vote.redeemInput   = ""       -- 输入框内容
Vote.redeemShowing = false    -- 是否展示输入框
Vote.redeemMsg     = nil      -- 提示消息 {text, color, time}

-- ── 红点状态 ──
Vote.showRedDot    = false    -- 是否显示红点
local RED_DOT_FILE = "vote_reddot.txt" -- 本地文件存储已读 round_id

-- ── 比例条动画 ──
local animStartTime  = 0
local animStartRatio = 0.5    -- 动画起始比例 (A占比)
local animTargetRatio = 0.5   -- 动画目标比例
local animDuration   = 0.6
local currentRatio   = 0.5    -- 当前显示比例

-- ── 常量 ──
local PANEL_W    = 340
local PANEL_H    = 680
local HEADER_H   = 65
local BTN_SIZE   = 44
local CARD_W     = 144
local CARD_H     = 188
local CARD_GAP   = 12
local CARD_PAD   = 20
local FETCH_CD   = 10

-- ── 回调（由 main.lua 注入） ──
Vote.onAdStart   = nil   -- function() 暂停游戏和BGM
Vote.onAdEnd     = nil   -- function() 恢复游戏和BGM

-- ── 素材句柄 ──
local iconVote   = nil
local imgOptA    = nil
local imgOptB    = nil
local ICON_PATH  = "image/icon_vote_20260410172223.png"

-- ── 云端 key ──
local function keyA()    return "v" .. VoteConfig.round_id .. "_a" end
local function keyB()    return "v" .. VoteConfig.round_id .. "_b" end
local function keyState() return "v" .. VoteConfig.round_id .. "_state" end

-- ============================================================================
-- 辅助函数
-- ============================================================================

local function DrawImageRect(v, imgH, x, y, w, h, alpha)
    if not imgH or imgH < 0 then return end
    alpha = alpha or 1.0
    local paint = nvgImagePattern(v, x, y, w, h, 0, imgH, alpha)
    nvgBeginPath(v)
    nvgRect(v, x, y, w, h)
    nvgFillPaint(v, paint)
    nvgFill(v)
end

local function easeOutCubic(t)
    t = t - 1
    return t * t * t + 1
end

local function formatCount(n)
    if n >= 10000 then
        return string.format("%.1f万", n / 10000)
    elseif n >= 1000 then
        return string.format("%d,%03d", math.floor(n / 1000), n % 1000)
    end
    return tostring(n)
end

-- ============================================================================
-- 初始化
-- ============================================================================

function Vote.Init(nvgCtx)
    Vote.vg = nvgCtx
    iconVote = nvgCreateImage(nvgCtx, ICON_PATH, 0)
    if VoteConfig.option_a.image then
        imgOptA = nvgCreateImage(nvgCtx, VoteConfig.option_a.image, 0)
    end
    if VoteConfig.option_b.image then
        imgOptB = nvgCreateImage(nvgCtx, VoteConfig.option_b.image, 0)
    end
    print("[Vote] Init complete, round=" .. VoteConfig.round_id)

    -- 红点：本地文件同步读取已读 round_id，判断是否显示红点
    Vote.showRedDot = true  -- 默认显示
    if fileSystem:FileExists(RED_DOT_FILE) then
        local f = File(RED_DOT_FILE, FILE_READ)
        if f:IsOpen() then
            local saved = f:ReadLine()
            f:Close()
            if saved == VoteConfig.round_id then
                Vote.showRedDot = false
                print("[Vote] RedDot: already read " .. VoteConfig.round_id)
            else
                print("[Vote] RedDot: new round " .. VoteConfig.round_id .. ", was " .. tostring(saved))
            end
        end
    else
        print("[Vote] RedDot: first launch, showing dot")
    end
end

-- ============================================================================
-- 数据拉取
-- ============================================================================

local LOADING_TIMEOUT = 5  -- 加载超时秒数，防止回调丢失导致永久转圈

function Vote.Fetch()
    if not clientCloud then
        Vote.loading = false
        return
    end

    local now = time.elapsedTime

    -- 超时保护：loading 超过 LOADING_TIMEOUT 秒强制重置
    if Vote.loading and Vote.loadingStart and (now - Vote.loadingStart > LOADING_TIMEOUT) then
        print("[Vote] Loading timeout, force reset")
        Vote.loading = false
    end

    if now - Vote.lastFetch < FETCH_CD and Vote.lastFetch > 0 then
        return
    end

    Vote.loading = true
    Vote.loadingStart = now
    Vote.lastFetch = now

    -- 1. 读取个人投票状态
    clientCloud:BatchGet()
        :Key(keyState())
        :Key(keyA())
        :Key(keyB())
        :Fetch({
            ok = function(values, iscores)
                Vote.myA = iscores[keyA()] or 0
                Vote.myB = iscores[keyB()] or 0

                local state = values[keyState()]
                if state then
                    local today = os.date("%Y-%m-%d")
                    if state.today == today then
                        Vote.todayCount = state.today_count or 0
                    else
                        Vote.todayCount = 0
                    end
                    Vote.hasVoted = state.has_voted or false
                    Vote.todayDate = today
                end
            end,
            error = function(code, msg)
                print("[Vote] BatchGet error: " .. tostring(code) .. " " .. tostring(msg))
            end
        })

    -- 2. 拉取全局票数（通过排行榜聚合）
    Vote.FetchGlobalTotals()
end

function Vote.FetchGlobalTotals()
    if not clientCloud then return end

    local fetchedA = false
    local fetchedB = false
    local sumA = 0
    local sumB = 0

    -- 拉取A票数排行
    clientCloud:GetRankList(keyA(), 0, 500, {
        ok = function(rankList)
            for _, item in ipairs(rankList) do
                sumA = sumA + (item.iscore[keyA()] or 0)
            end
            Vote.totalA = sumA
            fetchedA = true
            if fetchedA and fetchedB then
                Vote.loading = false
                Vote.StartBarAnimation()
            end
        end,
        error = function(code, msg)
            fetchedA = true
            Vote.totalA = Vote.myA  -- fallback
            if fetchedA and fetchedB then Vote.loading = false end
        end
    })

    -- 拉取B票数排行
    clientCloud:GetRankList(keyB(), 0, 500, {
        ok = function(rankList)
            for _, item in ipairs(rankList) do
                sumB = sumB + (item.iscore[keyB()] or 0)
            end
            Vote.totalB = sumB
            fetchedB = true
            if fetchedA and fetchedB then
                Vote.loading = false
                Vote.StartBarAnimation()
            end
        end,
        error = function(code, msg)
            fetchedB = true
            Vote.totalB = Vote.myB  -- fallback
            if fetchedA and fetchedB then Vote.loading = false end
        end
    })
end

function Vote.StartBarAnimation()
    local total = Vote.totalA + Vote.totalB
    if total > 0 then
        animStartRatio = currentRatio
        animTargetRatio = Vote.totalA / total
    else
        animStartRatio = 0.5
        animTargetRatio = 0.5
    end
    animStartTime = time.elapsedTime
end

-- ============================================================================
-- 投票逻辑
-- ============================================================================

function Vote.CastVote(option)
    if not clientCloud then return end
    if Vote.todayCount >= VoteConfig.max_daily_votes then return end
    if Vote.adLoading then return end

    Vote.adLoading = option

    -- 今日已看满广告的玩家可免广告投票（仅计票，无功德/充能奖励）
    if DashCharge.IsFreeAdToday() then
        AdStats.RecordSkip()
        Vote.adLoading = nil
        Vote.OnAdComplete(option, true)
        return
    end

    -- 播放激励视频广告
    if sdk and sdk.ShowRewardVideoAd then
        -- 先写后播：在 SDK 调用前写入待发奖励（含投票选项）
        AdRecovery.WritePending("vote", { option = option })

        -- 暂停游戏和BGM
        if Vote.onAdStart then Vote.onAdStart() end
        AdStats.RecordRequest("vote")

        sdk:ShowRewardVideoAd(function(result)
            -- 无条件恢复状态（防止任何分支遗漏导致卡死）
            if Vote.onAdEnd then Vote.onAdEnd() end

            -- AdGuard 已介入补发过奖励，跳过重复发放
            if not Vote.adLoading then
                print("[Vote] Ad callback after AdGuard rescue, skip duplicate reward")
                return
            end
            Vote.adLoading = nil

            if result.success then
                AdRecovery.ClearPending()  -- 正常回调到达，清除待发
                AdStats.RecordSuccess("vote")
                Vote.OnAdComplete(option)
            else
                AdRecovery.ClearPending()  -- 用户主动取消，也清除
                AdStats.RecordFail("vote")
                print("[Vote] Ad failed: " .. tostring(result.msg))
            end
        end)
    else
        -- 开发环境无广告SDK，直接计票
        AdStats.RecordSkip()
        Vote.OnAdComplete(option)
    end
end

function Vote.OnAdComplete(option, freeVote)
    Vote.adLoading = nil

    local voteKey = option == "a" and keyA() or keyB()
    local today = os.date("%Y-%m-%d")

    -- 1. 增加票数 (iscores，支持排行榜聚合)
    clientCloud:Add(voteKey, 1, {
        ok = function()
            print("[Vote] Vote counted for " .. option)
        end,
        error = function(code, msg)
            print("[Vote] Add vote error: " .. tostring(code) .. " " .. tostring(msg))
        end
    })

    -- 2. 更新个人状态 (values)
    Vote.todayCount = Vote.todayCount + 1
    Vote.hasVoted = true
    Vote.todayDate = today

    if option == "a" then
        Vote.myA = Vote.myA + 1
        Vote.totalA = Vote.totalA + 1
    else
        Vote.myB = Vote.myB + 1
        Vote.totalB = Vote.totalB + 1
    end

    clientCloud:Set(keyState(), {
        today = today,
        today_count = Vote.todayCount,
        has_voted = true,
    }, {
        ok = function()
            print("[Vote] State saved: count=" .. Vote.todayCount)
        end,
        error = function(code, msg)
            print("[Vote] State save error: " .. tostring(code))
        end
    })

    -- 3. 启动比例条动画
    Vote.StartBarAnimation()

    -- 4. 看广告投票额外奖励功德
    if not freeVote then
        Leaderboard.AddMerit(1)
        DashCharge.RecordAdWatch()
    end

    -- 5. 投票均赠送双倍冲刺充能（x2），无论是否看广告
    DashCharge.AddAdCharge(2)
end

-- ============================================================================
-- 点击处理
-- ============================================================================

function Vote.HandleClick(x, y, screenW, screenH, isTouchDevice)
    local btnX, btnY = 126, 10
    if not Vote.visible then
        local pad = isTouchDevice and 8 or 0
        if x >= btnX - pad and x <= btnX + BTN_SIZE + pad
            and y >= btnY - pad and y <= btnY + BTN_SIZE + pad then
            Vote.visible = true
            Vote.Fetch()
            -- 清除红点并记录已读（本地文件）
            if Vote.showRedDot then
                Vote.showRedDot = false
                local f = File(RED_DOT_FILE, FILE_WRITE)
                if f:IsOpen() then
                    f:WriteLine(VoteConfig.round_id)
                    f:Close()
                    print("[Vote] RedDot: marked read " .. VoteConfig.round_id)
                end
            end
            return true
        end
        return false
    end

    local panelX = (screenW - PANEL_W) / 2
    local panelY = (screenH - PANEL_H) / 2

    -- 关闭按钮
    local closeX = panelX + PANEL_W - 42
    local closeY = panelY + 6
    if x >= closeX and x <= closeX + 36 and y >= closeY and y <= closeY + 36 then
        Vote.visible = false
        return true
    end

    -- 投票按钮区域（坐标必须与 DrawPanel/DrawOptionCard 一致）
    local canVote = Vote.todayCount < VoteConfig.max_daily_votes and not Vote.adLoading

    if canVote then
        -- 与 DrawPanel 一致: textY = panelY + HEADER_H + 12, cardsY = textY + 86
        local cardsY = panelY + HEADER_H + 12 + 86
        local cardAx = panelX + CARD_PAD
        local cardBx = panelX + CARD_PAD + CARD_W + CARD_GAP

        -- 与 DrawOptionCard 一致: btnY = y + CARD_H - 30, btnH = 26, btnW = CARD_W - 16
        local btnVoteY = cardsY + CARD_H - 30
        local btnVoteH = 26
        local btnVoteW = CARD_W - 16
        local touchPad = isTouchDevice and 6 or 0  -- 触屏额外扩大点击区域

        -- 方案 A 按钮
        if x >= cardAx + 8 - touchPad and x <= cardAx + 8 + btnVoteW + touchPad
            and y >= btnVoteY - touchPad and y <= btnVoteY + btnVoteH + touchPad then
            Vote.CastVote("a")
            return true
        end

        -- 方案 B 按钮
        if x >= cardBx + 8 - touchPad and x <= cardBx + 8 + btnVoteW + touchPad
            and y >= btnVoteY - touchPad and y <= btnVoteY + btnVoteH + touchPad then
            Vote.CastVote("b")
            return true
        end
    end

    -- 兑换码按钮（底部区域）
    if VoteConfig.redeem_enabled then
        -- 计算兑换码按钮位置（与 DrawPanel 保持一致）
        local redeemBtnW = 100
        local redeemBtnH = 30
        local redeemBtnX = panelX + (PANEL_W - redeemBtnW) / 2
        local redeemBtnY = panelY + PANEL_H - 46
        local touchPad = isTouchDevice and 6 or 0

        if x >= redeemBtnX - touchPad and x <= redeemBtnX + redeemBtnW + touchPad
            and y >= redeemBtnY - touchPad and y <= redeemBtnY + redeemBtnH + touchPad then
            -- 兑换码功能开发中，显示提示
            Vote.redeemMsg = { text = "兑换码功能开发中，敬请期待", color = {255,235,180}, time = os.clock() }
            return true
        end
    end

    -- 面板外关闭
    if x < panelX or x > panelX + PANEL_W or y < panelY or y > panelY + PANEL_H then
        Vote.visible = false
        return true
    end

    return true
end

-- ============================================================================
-- 绘制入口按钮
-- ============================================================================

function Vote.DrawButton(screenW, screenH)
    local v = Vote.vg
    if not v then return end

    local btnX, btnY = 126, 10
    nvgBeginPath(v)
    nvgCircle(v, btnX + BTN_SIZE / 2, btnY + BTN_SIZE / 2, BTN_SIZE / 2)
    nvgFillColor(v, nvgRGBA(0, 0, 0, 80))
    nvgFill(v)

    local pad = 6
    DrawImageRect(v, iconVote,
        btnX + pad, btnY + pad, BTN_SIZE - pad * 2, BTN_SIZE - pad * 2, 0.9)

    -- 红点（右上角）
    if Vote.showRedDot then
        local dotR = 6
        local dotX = btnX + BTN_SIZE - dotR - 2
        local dotY = btnY + dotR + 2
        -- 外发光
        nvgBeginPath(v)
        nvgCircle(v, dotX, dotY, dotR + 2)
        nvgFillColor(v, nvgRGBA(255, 50, 30, 80))
        nvgFill(v)
        -- 红点实体
        nvgBeginPath(v)
        nvgCircle(v, dotX, dotY, dotR)
        nvgFillColor(v, nvgRGBA(240, 50, 30, 255))
        nvgFill(v)
        -- 白色高光
        nvgBeginPath(v)
        nvgCircle(v, dotX - 1.5, dotY - 1.5, 2)
        nvgFillColor(v, nvgRGBA(255, 255, 255, 180))
        nvgFill(v)
    end
end

-- ============================================================================
-- 绘制面板框架（复用排行榜/设置面板风格）
-- ============================================================================

local function DrawPanelFrame(v, panelX, panelY, pw, ph)
    local r = 16

    -- 外发光
    local glow = nvgBoxGradient(v, panelX - 4, panelY - 4, pw + 8, ph + 8, r + 4, 20,
        nvgRGBA(180, 140, 60, 50), nvgRGBA(0, 0, 0, 0))
    nvgBeginPath(v)
    nvgRoundedRect(v, panelX - 12, panelY - 12, pw + 24, ph + 24, r + 8)
    nvgFillPaint(v, glow)
    nvgFill(v)

    -- 主体背景
    local bgGrad = nvgLinearGradient(v, panelX, panelY, panelX, panelY + ph,
        nvgRGBA(25, 15, 40, 235), nvgRGBA(15, 8, 25, 245))
    nvgBeginPath(v)
    nvgRoundedRect(v, panelX, panelY, pw, ph, r)
    nvgFillPaint(v, bgGrad)
    nvgFill(v)

    -- 内装饰层
    local innerGrad = nvgLinearGradient(v, panelX, panelY, panelX + pw, panelY + ph,
        nvgRGBA(180, 140, 60, 12), nvgRGBA(120, 80, 30, 8))
    nvgBeginPath(v)
    nvgRoundedRect(v, panelX + 3, panelY + 3, pw - 6, ph - 6, r - 2)
    nvgFillPaint(v, innerGrad)
    nvgFill(v)

    -- 金色外边框
    nvgBeginPath(v)
    nvgRoundedRect(v, panelX, panelY, pw, ph, r)
    nvgStrokeWidth(v, 2.5)
    nvgStrokeColor(v, nvgRGBA(200, 160, 60, 180))
    nvgStroke(v)

    -- 内边框
    nvgBeginPath(v)
    nvgRoundedRect(v, panelX + 4, panelY + 4, pw - 8, ph - 8, r - 3)
    nvgStrokeWidth(v, 1)
    nvgStrokeColor(v, nvgRGBA(220, 180, 80, 60))
    nvgStroke(v)

    -- 四角装饰
    local cornerLen = 22
    local cornerOff = 8
    nvgStrokeWidth(v, 2)
    nvgStrokeColor(v, nvgRGBA(220, 180, 80, 140))
    -- 左上
    nvgBeginPath(v)
    nvgMoveTo(v, panelX + cornerOff, panelY + cornerOff + cornerLen)
    nvgLineTo(v, panelX + cornerOff, panelY + cornerOff)
    nvgLineTo(v, panelX + cornerOff + cornerLen, panelY + cornerOff)
    nvgStroke(v)
    -- 右上
    nvgBeginPath(v)
    nvgMoveTo(v, panelX + pw - cornerOff - cornerLen, panelY + cornerOff)
    nvgLineTo(v, panelX + pw - cornerOff, panelY + cornerOff)
    nvgLineTo(v, panelX + pw - cornerOff, panelY + cornerOff + cornerLen)
    nvgStroke(v)
    -- 左下
    nvgBeginPath(v)
    nvgMoveTo(v, panelX + cornerOff, panelY + ph - cornerOff - cornerLen)
    nvgLineTo(v, panelX + cornerOff, panelY + ph - cornerOff)
    nvgLineTo(v, panelX + cornerOff + cornerLen, panelY + ph - cornerOff)
    nvgStroke(v)
    -- 右下
    nvgBeginPath(v)
    nvgMoveTo(v, panelX + pw - cornerOff - cornerLen, panelY + ph - cornerOff)
    nvgLineTo(v, panelX + pw - cornerOff, panelY + ph - cornerOff)
    nvgLineTo(v, panelX + pw - cornerOff, panelY + ph - cornerOff - cornerLen)
    nvgStroke(v)
end

local function DrawTitle(v, panelX, panelY, pw, title)
    local titleY = panelY + 38

    -- 标题底部装饰线
    nvgBeginPath(v)
    nvgMoveTo(v, panelX + 30, panelY + HEADER_H - 4)
    nvgLineTo(v, panelX + pw - 30, panelY + HEADER_H - 4)
    nvgStrokeWidth(v, 1)
    nvgStrokeColor(v, nvgRGBA(200, 160, 60, 80))
    nvgStroke(v)

    -- 标题两侧短线
    local titleTextW = 90
    local lineCx = panelX + pw / 2
    nvgStrokeWidth(v, 1.5)
    nvgStrokeColor(v, nvgRGBA(200, 160, 60, 120))
    nvgBeginPath(v)
    nvgMoveTo(v, lineCx - titleTextW - 10, titleY)
    nvgLineTo(v, lineCx - titleTextW - 40, titleY)
    nvgStroke(v)
    nvgBeginPath(v)
    nvgMoveTo(v, lineCx + titleTextW + 10, titleY)
    nvgLineTo(v, lineCx + titleTextW + 40, titleY)
    nvgStroke(v)

    -- 标题文字（带阴影）
    useFont(v, "title")
    nvgFontSize(v, 24)
    nvgTextAlign(v, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    nvgFillColor(v, nvgRGBA(0, 0, 0, 80))
    nvgText(v, panelX + pw / 2 + 1, titleY + 1, title, nil)
    nvgFillColor(v, nvgRGBA(255, 235, 180, 255))
    nvgText(v, panelX + pw / 2, titleY, title, nil)
end

local function DrawCloseButton(v, panelX, panelY, pw)
    local closeCx = panelX + pw - 26
    local closeCy = panelY + 24
    local closeR = 14
    nvgBeginPath(v)
    nvgCircle(v, closeCx, closeCy, closeR)
    nvgFillColor(v, nvgRGBA(120, 40, 30, 180))
    nvgFill(v)
    nvgStrokeWidth(v, 1.5)
    nvgStrokeColor(v, nvgRGBA(200, 160, 60, 150))
    nvgStroke(v)
    local cx = 6
    nvgBeginPath(v)
    nvgMoveTo(v, closeCx - cx, closeCy - cx)
    nvgLineTo(v, closeCx + cx, closeCy + cx)
    nvgMoveTo(v, closeCx + cx, closeCy - cx)
    nvgLineTo(v, closeCx - cx, closeCy + cx)
    nvgStrokeWidth(v, 2)
    nvgStrokeColor(v, nvgRGBA(255, 220, 180, 230))
    nvgStroke(v)
end

-- ============================================================================
-- 绘制投票按钮（卡片内）
-- ============================================================================

local function DrawVoteButton(v, x, y, w, h, text, enabled, isLoading)
    local r = 8
    if not enabled then
        -- 禁用态
        nvgBeginPath(v)
        nvgRoundedRect(v, x, y, w, h, r)
        nvgFillColor(v, nvgRGBA(80, 70, 60, 180))
        nvgFill(v)
        useFont(v, "body")
        nvgFontSize(v, 13)
        nvgTextAlign(v, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
        nvgFillColor(v, nvgRGBA(150, 140, 130, 180))
        nvgText(v, x + w / 2, y + h / 2, text, nil)
    else
        -- 金色渐变按钮
        local btnGrad = nvgLinearGradient(v, x, y, x, y + h,
            nvgRGBA(180, 120, 40, 230), nvgRGBA(140, 90, 20, 230))
        nvgBeginPath(v)
        nvgRoundedRect(v, x, y, w, h, r)
        nvgFillPaint(v, btnGrad)
        nvgFill(v)
        nvgStrokeWidth(v, 1.5)
        nvgStrokeColor(v, nvgRGBA(220, 180, 80, 200))
        nvgStroke(v)

        -- 小三角播放图标
        useFont(v, "body")
        nvgFontSize(v, 13)
        local textW = 13 * #text * 0.5  -- 估算
        local totalW = 10 + 4 + textW   -- 三角 + 间距 + 文字
        local startX = x + (w - totalW) / 2

        -- 三角形（播放符号）
        local triX = startX
        local triCy = y + h / 2
        nvgBeginPath(v)
        nvgMoveTo(v, triX, triCy - 5)
        nvgLineTo(v, triX + 8, triCy)
        nvgLineTo(v, triX, triCy + 5)
        nvgClosePath(v)
        nvgFillColor(v, nvgRGBA(40, 20, 10, 200))
        nvgFill(v)

        -- 按钮文字
        nvgTextAlign(v, NVG_ALIGN_LEFT + NVG_ALIGN_MIDDLE)
        nvgFillColor(v, nvgRGBA(40, 20, 10, 255))
        nvgText(v, triX + 12, y + h / 2, text, nil)
    end
end

-- ============================================================================
-- 绘制方案卡片
-- ============================================================================

local function DrawOptionCard(v, x, y, option, img, isAdLoading, canVote, gameTime)
    local r = 10

    -- 卡片底板
    nvgBeginPath(v)
    nvgRoundedRect(v, x, y, CARD_W, CARD_H, r)
    nvgFillColor(v, nvgRGBA(40, 25, 60, 200))
    nvgFill(v)
    nvgStrokeWidth(v, 1)
    nvgStrokeColor(v, nvgRGBA(200, 160, 60, 100))
    nvgStroke(v)

    -- 方案配图
    local imgW = CARD_W - 16
    local imgH = 72
    local imgX = x + 8
    local imgY = y + 8
    if img and img >= 0 then
        nvgSave(v)
        nvgScissor(v, imgX, imgY, imgW, imgH)
        DrawImageRect(v, img, imgX, imgY, imgW, imgH, 0.9)
        nvgResetScissor(v)
        nvgRestore(v)
        -- 图片边框
        nvgBeginPath(v)
        nvgRoundedRect(v, imgX, imgY, imgW, imgH, 4)
        nvgStrokeWidth(v, 1)
        nvgStrokeColor(v, nvgRGBA(200, 160, 60, 60))
        nvgStroke(v)
    end

    -- 方案标题
    local titleY = imgY + imgH + 14
    useFont(v, "title")
    nvgFontSize(v, 15)
    nvgTextAlign(v, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    nvgFillColor(v, nvgRGBA(255, 235, 180, 255))
    nvgText(v, x + CARD_W / 2, titleY, option.title, nil)

    -- 方案描述（支持换行）
    useFont(v, "body")
    nvgFontSize(v, 11)
    nvgFillColor(v, nvgRGBA(220, 210, 200, 180))
    local descLines = {}
    for line in option.desc:gmatch("[^\n]+") do
        table.insert(descLines, line)
    end
    for i, line in ipairs(descLines) do
        nvgText(v, x + CARD_W / 2, titleY + 16 + (i - 1) * 14, line, nil)
    end

    -- 投票按钮
    local btnW = CARD_W - 16
    local btnH = 26
    local btnX = x + 8
    local btnY = y + CARD_H - 30

    local isFreeVote = DashCharge.IsFreeAdToday()

    local btnText
    local btnEnabled
    if isAdLoading then
        btnText = "加载中..."
        btnEnabled = false
    elseif not canVote then
        btnText = "明天再来~"
        btnEnabled = false
    elseif isFreeVote then
        btnText = "免费投票"
        btnEnabled = true
    else
        btnText = "看广告支持"
        btnEnabled = true
    end

    -- 充能提示（按钮上方）
    if canVote and not isAdLoading then
        nvgFontSize(v, 8)
        nvgTextAlign(v, NVG_ALIGN_CENTER + NVG_ALIGN_BOTTOM)
        nvgFillColor(v, nvgRGBA(255, 200, 80, 160))
        nvgText(v, x + CARD_W / 2, btnY - 2, "冲刺充能x2", nil)
    end

    DrawVoteButton(v, btnX, btnY, btnW, btnH, btnText, btnEnabled, isAdLoading)
end

-- ============================================================================
-- 绘制比例条
-- ============================================================================

local function DrawProgressBar(v, x, y, w, gameTime)
    local barH = 24
    local r = 12
    local total = Vote.totalA + Vote.totalB

    -- 每日可见性：当天至少投过一次才能看到结果（第二天重新投票才能看）
    if Vote.todayCount <= 0 then
        -- 今日未投票：显示蒙版提示
        nvgBeginPath(v)
        nvgRoundedRect(v, x, y, w, barH, r)
        nvgFillColor(v, nvgRGBA(20, 12, 30, 200))
        nvgFill(v)
        nvgStrokeWidth(v, 1)
        nvgStrokeColor(v, nvgRGBA(200, 160, 60, 60))
        nvgStroke(v)

        useFont(v, "body")
        nvgFontSize(v, 13)
        nvgTextAlign(v, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
        nvgFillColor(v, nvgRGBA(200, 190, 170, 160))
        nvgText(v, x + w / 2, y + barH / 2, "今日投票后可查看结果", nil)
        return y + barH
    end

    -- 动画更新（用引擎时间，os.clock 在 WASM 下不可靠）
    local elapsed = time.elapsedTime - animStartTime
    local t = math.min(1, elapsed / animDuration)
    t = easeOutCubic(t)
    currentRatio = animStartRatio + (animTargetRatio - animStartRatio) * t

    -- 映射缓冲区
    local MIN_VIS = 0.10
    local visualRatio
    if total <= 0 then
        visualRatio = 0.5
    else
        local offset = currentRatio - 0.5
        local sign = offset >= 0 and 1 or -1
        local normalized = math.abs(offset) * 2
        local mapped = math.sqrt(normalized)
        local maxOffset = 0.5 - MIN_VIS
        visualRatio = 0.5 + sign * mapped * maxOffset
    end

    -- 轨道底板
    nvgBeginPath(v)
    nvgRoundedRect(v, x, y, w, barH, r)
    nvgFillColor(v, nvgRGBA(20, 12, 30, 200))
    nvgFill(v)

    -- A 填充 (左侧)
    local fillAw = w * visualRatio
    if fillAw > 2 then
        nvgSave(v)
        nvgScissor(v, x, y, fillAw, barH)
        local gradA = nvgLinearGradient(v, x, y, x, y + barH,
            nvgRGBA(200, 140, 50, 230), nvgRGBA(180, 120, 30, 230))
        nvgBeginPath(v)
        nvgRoundedRect(v, x, y, w, barH, r)
        nvgFillPaint(v, gradA)
        nvgFill(v)
        nvgResetScissor(v)
        nvgRestore(v)
    end

    -- B 填充 (右侧)
    local fillBw = w * (1 - visualRatio)
    if fillBw > 2 then
        nvgSave(v)
        nvgScissor(v, x + fillAw, y, fillBw, barH)
        local gradB = nvgLinearGradient(v, x, y, x, y + barH,
            nvgRGBA(100, 80, 160, 230), nvgRGBA(80, 60, 140, 230))
        nvgBeginPath(v)
        nvgRoundedRect(v, x, y, w, barH, r)
        nvgFillPaint(v, gradB)
        nvgFill(v)
        nvgResetScissor(v)
        nvgRestore(v)
    end

    -- 分界线
    if fillAw > 4 and fillBw > 4 then
        nvgBeginPath(v)
        nvgMoveTo(v, x + fillAw, y + 3)
        nvgLineTo(v, x + fillAw, y + barH - 3)
        nvgStrokeWidth(v, 1)
        nvgStrokeColor(v, nvgRGBA(255, 255, 255, 120))
        nvgStroke(v)
    end

    -- 票数文字
    local textA = "A:" .. formatCount(Vote.totalA) .. "票"
    local textB = "B:" .. formatCount(Vote.totalB) .. "票"

    useFont(v, "body")
    nvgFontSize(v, 12)

    if fillAw > 50 then
        nvgTextAlign(v, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
        nvgFillColor(v, nvgRGBA(255, 255, 255, 230))
        nvgText(v, x + fillAw / 2, y + barH / 2, textA, nil)
    end

    if fillBw > 50 then
        nvgTextAlign(v, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
        nvgFillColor(v, nvgRGBA(255, 255, 255, 230))
        nvgText(v, x + fillAw + fillBw / 2, y + barH / 2, textB, nil)
    end

    -- 外边框
    nvgBeginPath(v)
    nvgRoundedRect(v, x, y, w, barH, r)
    nvgStrokeWidth(v, 1)
    nvgStrokeColor(v, nvgRGBA(200, 160, 60, 80))
    nvgStroke(v)

    return y + barH
end

-- ============================================================================
-- 绘制公告区
-- ============================================================================

local function DrawAnnouncement(v, panelX, y, pw)
    local ann = VoteConfig.announcement
    if not ann then return y end

    local padL = 24
    local padR = 24
    local contentW = pw - padL - padR

    -- 公告区分隔装饰线
    nvgStrokeWidth(v, 1)
    nvgStrokeColor(v, nvgRGBA(200, 160, 60, 60))
    nvgBeginPath(v)
    nvgMoveTo(v, panelX + padL, y)
    nvgLineTo(v, panelX + pw - padR, y)
    nvgStroke(v)

    y = y + 10

    -- 公告标题
    useFont(v, "title")
    nvgFontSize(v, 14)
    nvgTextAlign(v, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    nvgFillColor(v, nvgRGBA(255, 235, 180, 200))
    nvgText(v, panelX + pw / 2, y, ann.title, nil)

    y = y + 16

    -- 公告条目
    useFont(v, "body")
    nvgFontSize(v, 12)
    nvgTextAlign(v, NVG_ALIGN_LEFT + NVG_ALIGN_MIDDLE)
    nvgFillColor(v, nvgRGBA(220, 210, 200, 160))

    if ann.items then
        for i, item in ipairs(ann.items) do
            local bullet = "· " .. item
            nvgText(v, panelX + padL + 4, y, bullet, nil)
            y = y + 16
        end
    end

    return y
end

-- ============================================================================
-- 绘制兑换码按钮
-- ============================================================================

local function DrawRedeemButton(v, panelX, y, pw)
    if not VoteConfig.redeem_enabled then return y end

    local btnW = 100
    local btnH = 30
    local btnX = panelX + (pw - btnW) / 2
    local btnY = y
    local r = 8

    -- 按钮底板（暗色调，与面板融合）
    local btnGrad = nvgLinearGradient(v, btnX, btnY, btnX, btnY + btnH,
        nvgRGBA(60, 40, 80, 200), nvgRGBA(40, 25, 60, 200))
    nvgBeginPath(v)
    nvgRoundedRect(v, btnX, btnY, btnW, btnH, r)
    nvgFillPaint(v, btnGrad)
    nvgFill(v)

    -- 金色边框
    nvgStrokeWidth(v, 1)
    nvgStrokeColor(v, nvgRGBA(200, 160, 60, 120))
    nvgStroke(v)

    -- 按钮文字
    useFont(v, "body")
    nvgFontSize(v, 13)
    nvgTextAlign(v, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    nvgFillColor(v, nvgRGBA(255, 235, 180, 200))
    nvgText(v, btnX + btnW / 2, btnY + btnH / 2, VoteConfig.redeem_label or "兑换码", nil)

    return btnY + btnH
end

-- ============================================================================
-- 绘制面板
-- ============================================================================

function Vote.DrawPanel(screenW, screenH, isTouchDevice, gameTime)
    if not Vote.visible then return end
    local v = Vote.vg
    if not v then return end

    -- 半透明遮罩
    nvgBeginPath(v)
    nvgRect(v, 0, 0, screenW, screenH)
    nvgFillColor(v, nvgRGBA(0, 0, 0, 150))
    nvgFill(v)

    local panelX = (screenW - PANEL_W) / 2
    local panelY = (screenH - PANEL_H) / 2

    -- 面板框架
    DrawPanelFrame(v, panelX, panelY, PANEL_W, PANEL_H)
    DrawTitle(v, panelX, panelY, PANEL_W, "更  新  投  票")
    DrawCloseButton(v, panelX, panelY, PANEL_W)

    -- ── 说明文字区（4行） ──
    local textY = panelY + HEADER_H + 12

    useFont(v, "title")
    nvgFontSize(v, 16)
    nvgTextAlign(v, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    nvgFillColor(v, nvgRGBA(255, 235, 180, 240))
    nvgText(v, panelX + PANEL_W / 2, textY, VoteConfig.line1, nil)

    useFont(v, "body")
    nvgFontSize(v, 13)
    nvgFillColor(v, nvgRGBA(255, 240, 200, 160))
    nvgText(v, panelX + PANEL_W / 2, textY + 22, VoteConfig.line2, nil)
    nvgText(v, panelX + PANEL_W / 2, textY + 38, VoteConfig.line3, nil)

    -- line4（开发中提示，支持\n换行，略带高亮）
    if VoteConfig.line4 then
        nvgFontSize(v, 12)
        nvgFillColor(v, nvgRGBA(255, 220, 140, 180))
        -- 手动分行绘制（nvgText 不支持 \n）
        local lineOff = 0
        for seg in VoteConfig.line4:gmatch("[^\n]+") do
            nvgText(v, panelX + PANEL_W / 2, textY + 56 + lineOff, seg, nil)
            lineOff = lineOff + 14
        end
    end

    -- ── 加载中（含超时保护） ──
    if Vote.loading then
        -- 超时保护：防止回调丢失导致永久转圈
        local now = time.elapsedTime
        if Vote.loadingStart and (now - Vote.loadingStart > LOADING_TIMEOUT) then
            print("[Vote] Loading timeout in draw, force reset")
            Vote.loading = false
        end
    end
    if Vote.loading then
        useFont(v, "body")
        nvgFontSize(v, 18)
        nvgTextAlign(v, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
        local dots = string.rep(".", math.floor(gameTime * 2) % 4)
        nvgFillColor(v, nvgRGBA(255, 240, 200, 200))
        nvgText(v, panelX + PANEL_W / 2, panelY + PANEL_H / 2, "加载中" .. dots, nil)
        return
    end

    -- ── 方案卡片区（line4 两行占 30px，cardsY 从 textY+56 改为 textY+86） ──
    local cardsY = textY + 86
    local cardAx = panelX + CARD_PAD
    local cardBx = panelX + CARD_PAD + CARD_W + CARD_GAP
    local canVote = Vote.todayCount < VoteConfig.max_daily_votes

    DrawOptionCard(v, cardAx, cardsY, VoteConfig.option_a, imgOptA,
        Vote.adLoading == "a", canVote, gameTime)
    DrawOptionCard(v, cardBx, cardsY, VoteConfig.option_b, imgOptB,
        Vote.adLoading == "b", canVote, gameTime)

    -- ── 比例条 ──
    local barX = panelX + CARD_PAD
    local barY = cardsY + CARD_H + 14
    local barW = PANEL_W - CARD_PAD * 2
    local barBottom = DrawProgressBar(v, barX, barY, barW, gameTime)

    -- ── 统计信息 ──
    local statsY = barBottom + 12
    local total = Vote.totalA + Vote.totalB
    local remaining = VoteConfig.max_daily_votes - Vote.todayCount

    -- 分隔线
    nvgBeginPath(v)
    nvgMoveTo(v, panelX + 30, statsY - 4)
    nvgLineTo(v, panelX + PANEL_W - 30, statsY - 4)
    nvgStrokeWidth(v, 1)
    nvgStrokeColor(v, nvgRGBA(200, 170, 80, 80))
    nvgStroke(v)

    useFont(v, "body")
    nvgFontSize(v, 14)
    nvgTextAlign(v, NVG_ALIGN_LEFT + NVG_ALIGN_MIDDLE)
    nvgFillColor(v, nvgRGBA(255, 240, 200, 180))
    nvgText(v, panelX + 24, statsY + 8, "总投票数：", nil)

    nvgFillColor(v, nvgRGBA(255, 230, 120, 255))
    nvgText(v, panelX + 98, statsY + 8, formatCount(total) .. " 票", nil)

    nvgTextAlign(v, NVG_ALIGN_RIGHT + NVG_ALIGN_MIDDLE)
    nvgFillColor(v, nvgRGBA(255, 240, 200, 180))
    nvgText(v, panelX + PANEL_W - 24, statsY + 8,
        "今日剩余：" .. remaining .. "/" .. VoteConfig.max_daily_votes, nil)

    -- ── QQ 群引导区 ──
    local qqY = statsY + 32

    -- 装饰线 + 文字
    local qqText = "加入玩家群，反馈更多想法"
    useFont(v, "body")
    nvgFontSize(v, 13)
    local qqCx = panelX + PANEL_W / 2

    nvgStrokeWidth(v, 1)
    nvgStrokeColor(v, nvgRGBA(200, 160, 60, 80))
    nvgBeginPath(v)
    nvgMoveTo(v, panelX + 24, qqY)
    nvgLineTo(v, qqCx - 100, qqY)
    nvgStroke(v)
    nvgBeginPath(v)
    nvgMoveTo(v, qqCx + 100, qqY)
    nvgLineTo(v, panelX + PANEL_W - 24, qqY)
    nvgStroke(v)

    nvgTextAlign(v, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    nvgFillColor(v, nvgRGBA(255, 240, 200, 140))
    nvgText(v, qqCx, qqY, qqText, nil)

    -- QQ 群号
    nvgFontSize(v, 15)
    nvgFillColor(v, nvgRGBA(255, 230, 120, 230))
    nvgText(v, qqCx, qqY + 20, "QQ群：" .. VoteConfig.qq_group, nil)

    -- ── 公告区 ──
    local annY = qqY + 38
    annY = DrawAnnouncement(v, panelX, annY, PANEL_W)

    -- ── 兑换码按钮 ──
    local redeemY = panelY + PANEL_H - 46
    DrawRedeemButton(v, panelX, redeemY, PANEL_W)

    -- ── 兑换码提示消息（按钮上方，3秒后消失） ──
    if Vote.redeemMsg then
        local elapsed = os.clock() - Vote.redeemMsg.time
        if elapsed < 3.0 then
            local alpha = math.floor(math.max(0, 1 - elapsed / 3.0) * 200)
            useFont(v, "body")
            nvgFontSize(v, 12)
            nvgTextAlign(v, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
            local c = Vote.redeemMsg.color
            nvgFillColor(v, nvgRGBA(c[1], c[2], c[3], alpha))
            nvgText(v, panelX + PANEL_W / 2, redeemY - 10, Vote.redeemMsg.text, nil)
        else
            Vote.redeemMsg = nil
        end
    end
end

return Vote
