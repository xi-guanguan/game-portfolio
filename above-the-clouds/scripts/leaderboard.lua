-- ============================================================================
-- 排行榜模块 (Leaderboard) — 多 Tab 版
-- 总榜 / 每日榜 / 功德榜
-- 使用 clientCloud API + NanoVG 绘制，中国风素材 UI
-- ============================================================================

local Leaderboard = {}

-- ── Tab 定义 ──
local DashCharge = require "dash_charge"
local ALL_TABS = { "total", "daily", "merit" }
local NO_AD_TABS = { "total", "daily" }
local TABS = DashCharge.ADS_ENABLED and ALL_TABS or NO_AD_TABS
local TAB_LABELS = { total = "总  榜", daily = "每日榜", merit = "功德榜" }

-- ── 状态 ──
Leaderboard.visible = false
Leaderboard.currentTab = "total"    -- 当前选中的 Tab

-- 每个 Tab 独立的数据状态
local tabData = {
    total = { loading = false, error = nil, rankList = {}, myRank = nil, myScore = nil, lastFetchDay = "" },
    daily = { loading = false, error = nil, rankList = {}, myRank = nil, myScore = nil, lastFetchDay = "" },
    merit = { loading = false, error = nil, rankList = {}, myRank = nil, myScore = nil, lastFetchDay = "" },
}

-- 每日榜本地跟踪（用于 SubmitScore 时更新 daily_score）
Leaderboard._dailyScore = 0
Leaderboard._dailyDate  = 0         -- YYYYMMDD 整数

-- 功德榜本地跟踪
Leaderboard._meritTotal = 0

-- ── 常量 ──
local PANEL_W = 330
local PANEL_H = 600
local ROW_H   = 38
local TOP_N   = 10
local BTN_SIZE = 44
local HEADER_H = 65          -- 标题区
local TAB_H    = 36          -- Tab 栏高度
local LIST_TOP_PAD = 32      -- 表头+分隔 高度
local FOOTER_H = 50          -- 底部区域
local FETCH_N  = 50          -- API 拉取条数（多取，过滤后截断到 TOP_N）

-- ── 防作弊：签名 ──
local SIG_P1  = 791397
local SIG_P2  = 348259
local SIG_MOD = 999983

function Leaderboard._MakeSig(score)
    return (score * SIG_P1 + SIG_P2) % SIG_MOD
end

function Leaderboard._CheckSig(score, sig)
    if not sig then return false end
    return sig == Leaderboard._MakeSig(score)
end

-- ── 图标/素材 ──
local iconTrophy = nil
local ICON_PATH = "image/icon_leaderboard_20260408230404.png"

-- ── 滚动 ──
local scrollY = 0

-- ── emoji 过滤（禁止触发 Twemoji fallback） ──
local function stripEmoji(text)
    if not text then return "" end
    local result = text:gsub("[\xF0-\xF4][\x80-\xBF][\x80-\xBF][\x80-\xBF]", "")
    result = result:gsub("\xE2[\x8C-\x9E][\x80-\xBF]", "")
    result = result:gsub("\xEF\xB8[\x80-\x8F]", "")
    result = result:gsub("\xE2\x80\x8D", "")
    result = result:match("^%s*(.-)%s*$") or ""
    return result
end

-- ── 奖牌颜色 ──
local MEDAL_COLORS = {
    { 255, 215, 0 },    -- 金
    { 200, 200, 210 },  -- 银
    { 205, 127, 50 },   -- 铜
}

-- ============================================================================
-- 绘制辅助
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

-- ============================================================================
-- 初始化
-- ============================================================================

function Leaderboard.Init(nvgCtx)
    Leaderboard.vg = nvgCtx
    iconTrophy = nvgCreateImage(nvgCtx, ICON_PATH, 0)
end

-- ============================================================================
-- 获取当前 Tab 数据的快捷方式
-- ============================================================================

local function curTab()
    return tabData[Leaderboard.currentTab]
end

-- ============================================================================
-- 上传分数（总榜 + 每日榜）
-- ============================================================================

-- ── 提交重试 ──
local pendingRetryScore = nil       -- { score, sig, sessionSeconds, retries }
local submitRetryTimer = 0
local SUBMIT_MAX_RETRIES = 3
local SUBMIT_RETRY_DELAY = 2.0

function Leaderboard.SubmitScore(newScore, sessionSeconds)
    if not clientCloud or newScore <= 0 then return end

    -- ── 防作弊：游戏时长 vs 分数校验 ──
    if sessionSeconds then
        if sessionSeconds < 3 then
            print("[Leaderboard] BLOCKED: session too short " .. string.format("%.1f", sessionSeconds) .. "s")
            return
        end
        local t = sessionSeconds
        local maxScore = 50 * (12 * t * t + 1000)
        if newScore > maxScore then
            print(string.format("[Leaderboard] BLOCKED: score %d exceeds dynamic cap %d (%.0fs played)",
                newScore, math.floor(maxScore), t))
            return
        end
    end

    -- 签名
    local sig = Leaderboard._MakeSig(newScore)

    Leaderboard._DoSubmitScore(newScore, sig, 0)
end

function Leaderboard._DoSubmitScore(score, sig, retryCount)
    clientCloud:BatchSet()
        :SetInt("high_score_v2", score)
        :SetInt("high_score_v2_sig", sig)
        :Save("提交总榜", {
            ok = function()
                pendingRetryScore = nil
                print("[Leaderboard] Total score submitted: " .. score .. " sig=" .. sig)
            end,
            error = function(code, msg)
                print("[Leaderboard] Total submit error: " .. tostring(code) .. " " .. tostring(msg))
                if retryCount < SUBMIT_MAX_RETRIES then
                    pendingRetryScore = { score = score, sig = sig, retries = retryCount + 1 }
                    submitRetryTimer = SUBMIT_RETRY_DELAY
                    print("[Leaderboard] Will retry submit in " .. SUBMIT_RETRY_DELAY .. "s ("
                        .. (retryCount + 1) .. "/" .. SUBMIT_MAX_RETRIES .. ")")
                else
                    pendingRetryScore = nil
                    print("[Leaderboard] Submit retries exhausted for score=" .. score)
                end
            end
        })
end

--- 在 HandleUpdate 中调用，驱动提交重试计时器
function Leaderboard.UpdateRetry(dt)
    if submitRetryTimer > 0 then
        submitRetryTimer = submitRetryTimer - dt
        if submitRetryTimer <= 0 then
            submitRetryTimer = 0
            if pendingRetryScore then
                local p = pendingRetryScore
                Leaderboard._DoSubmitScore(p.score, p.sig, p.retries)
            end
        end
    end
end

-- ============================================================================
-- 上传每日榜分数（独立于总榜，每局结束都应调用）
-- ============================================================================

function Leaderboard.SubmitDaily(newScore)
    if not clientCloud or newScore <= 0 then return end

    -- 日期检查：跨天重置
    local todayInt = tonumber(os.date("%Y%m%d"))
    if Leaderboard._dailyDate ~= todayInt then
        Leaderboard._dailyScore = 0
        Leaderboard._dailyDate = todayInt
    end

    -- 只在超过今日最高分时提交
    if newScore <= Leaderboard._dailyScore then return end

    Leaderboard._dailyScore = newScore
    local dailySig = Leaderboard._MakeSig(newScore)

    clientCloud:BatchSet()
        :SetInt("daily_score", newScore)
        :SetInt("daily_score_sig", dailySig)
        :SetInt("daily_date", todayInt)
        :Save("提交每日榜", {
            ok = function()
                print("[Leaderboard] Daily score submitted: " .. newScore .. " date=" .. todayInt)
            end,
            error = function(code, msg)
                print("[Leaderboard] Daily submit error: " .. tostring(code) .. " " .. tostring(msg))
            end
        })
end

-- ============================================================================
-- 提交功德（看完广告后调用）
-- ============================================================================

function Leaderboard.AddMerit(amount)
    if not clientCloud then return end
    amount = amount or 1

    Leaderboard._meritTotal = Leaderboard._meritTotal + amount
    local sig = Leaderboard._MakeSig(Leaderboard._meritTotal)

    clientCloud:BatchSet()
        :SetInt("merit_total", Leaderboard._meritTotal)
        :SetInt("merit_total_sig", sig)
        :Save("提交功德", {
            ok = function()
                print("[Leaderboard] Merit submitted: " .. Leaderboard._meritTotal .. " sig=" .. sig)
            end,
            error = function(code, msg)
                print("[Leaderboard] Merit submit error: " .. tostring(code) .. " " .. tostring(msg))
            end
        })
end

-- ============================================================================
-- 加载本地功德/每日分数状态（Start 时从云端恢复）
-- ============================================================================

function Leaderboard.LoadCloudState()
    if not clientCloud then return end
    clientCloud:BatchGet()
        :Key("merit_total")
        :Key("daily_score")
        :Key("daily_date")
        :Fetch({
            ok = function(values, iscores)
                Leaderboard._meritTotal = iscores["merit_total"] or 0
                Leaderboard._dailyScore = iscores["daily_score"] or 0
                Leaderboard._dailyDate  = iscores["daily_date"] or 0
                -- 日期不匹配则重置本地每日分数
                local todayInt = tonumber(os.date("%Y%m%d"))
                if Leaderboard._dailyDate ~= todayInt then
                    Leaderboard._dailyScore = 0
                    Leaderboard._dailyDate = todayInt
                end
                print("[Leaderboard] Cloud state loaded: merit=" .. Leaderboard._meritTotal
                    .. " daily=" .. Leaderboard._dailyScore .. " date=" .. Leaderboard._dailyDate)
            end,
            error = function(code, msg)
                print("[Leaderboard] Cloud state load error: " .. tostring(code) .. " " .. tostring(msg))
            end
        })
end

-- ============================================================================
-- 拉取排行榜
-- ============================================================================

--- 强制刷新排行榜（无视每日缓存，提交新高分后调用）
function Leaderboard.ForceRefresh()
    for _, tab in pairs(tabData) do
        tab.lastFetchDay = ""
    end
    Leaderboard.Fetch()
end

function Leaderboard.Fetch()
    local tab = Leaderboard.currentTab
    Leaderboard._FetchTab(tab)
end

--- 预加载所有 Tab（启动时调用）
function Leaderboard.FetchAll()
    for _, tab in ipairs(TABS) do
        Leaderboard._FetchTab(tab)
    end
end

function Leaderboard._FetchTab(tabName)
    if not clientCloud then
        tabData[tabName].error = "云服务不可用"
        return
    end

    local td = tabData[tabName]
    local today = os.date("%Y-%m-%d")
    if today == td.lastFetchDay and #td.rankList > 0 then
        return
    end

    td.loading = true
    td.error = nil
    td.lastFetchDay = today

    if tabName == "total" then
        Leaderboard._FetchTotal(td)
    elseif tabName == "daily" then
        Leaderboard._FetchDaily(td)
    elseif tabName == "merit" then
        Leaderboard._FetchMerit(td)
    end
end

-- ── 总榜拉取 ──
function Leaderboard._FetchTotal(td)
    clientCloud:GetRankList("high_score_v2", 0, FETCH_N, {
        ok = function(rankList)
            td.loading = false
            td.rankList = {}
            scrollY = 0

            if not rankList or #rankList == 0 then
                td.error = "暂无排行数据"
                return
            end

            local DISPLAY_CAP  = 12 * 3600 * 3600 + 1000
            local SIG_EXEMPT   = 500000
            local myId = clientCloud and clientCloud.userId or nil
            local userIds = {}
            local tempList = {}
            local displayRank = 0
            local myEntry = nil   -- 保存用户条目（可能在 TOP_N 之外）

            for _, item in ipairs(rankList) do
                local uid = item.userId or item.player
                local sc  = 0
                local sig = nil
                if item.iscore then
                    sc  = item.iscore["high_score_v2"] or 0
                    sig = item.iscore["high_score_v2_sig"]
                end
                local isMe = (myId ~= nil and uid == myId)
                local hasSig = Leaderboard._CheckSig(sc, sig)
                local show = isMe or hasSig or (sc <= SIG_EXEMPT) or (sc <= DISPLAY_CAP)

                if show then
                    displayRank = displayRank + 1
                    local entry = {
                        rank   = displayRank,
                        userId = uid,
                        score  = sc,
                        name   = stripEmoji("玩家" .. tostring(uid):sub(-4)),
                        isMe   = isMe,
                    }
                    if isMe then myEntry = entry end

                    if displayRank <= TOP_N then
                        table.insert(tempList, entry)
                        table.insert(userIds, uid)
                    elseif isMe then
                        -- 用户在 TOP_N 之外，也加入（底部显示排名用）
                        table.insert(tempList, entry)
                        table.insert(userIds, uid)
                    end
                end
            end

            Leaderboard._ResolveNicknames(td, tempList, userIds)
        end,
        error = function(code, msg)
            td.loading = false
            td.error = "加载失败"
            print("[Leaderboard] Total fetch error: " .. tostring(code) .. " " .. tostring(msg))
        end
    }, "high_score_v2_sig")
end

-- ── 每日榜拉取 ──
function Leaderboard._FetchDaily(td)
    local todayInt = tonumber(os.date("%Y%m%d"))

    clientCloud:GetRankList("daily_score", 0, TOP_N * 3, {
        ok = function(rankList)
            td.loading = false
            td.rankList = {}
            scrollY = 0

            if not rankList or #rankList == 0 then
                td.error = "今日暂无数据"
                return
            end

            local myId = clientCloud and clientCloud.userId or nil
            local userIds = {}
            local tempList = {}
            local displayRank = 0
            local DISPLAY_CAP  = 12 * 3600 * 3600 + 1000
            local SIG_EXEMPT   = 500000

            for _, item in ipairs(rankList) do
                if displayRank >= TOP_N then break end
                local uid = item.userId or item.player
                local sc  = 0
                local sig = nil
                local dateVal = 0
                if item.iscore then
                    sc  = item.iscore["daily_score"] or 0
                    sig = item.iscore["daily_score_sig"]
                    dateVal = item.iscore["daily_date"] or 0
                end

                -- 只显示今天的数据
                if dateVal ~= todayInt then
                    goto continue
                end

                local isMe = (myId ~= nil and uid == myId)
                local hasSig = Leaderboard._CheckSig(sc, sig)
                local show = isMe or hasSig or (sc <= SIG_EXEMPT) or (sc <= DISPLAY_CAP)

                if show then
                    displayRank = displayRank + 1
                    table.insert(tempList, {
                        rank   = displayRank,
                        userId = uid,
                        score  = sc,
                        name   = stripEmoji("玩家" .. tostring(uid):sub(-4)),
                        isMe   = isMe,
                    })
                    table.insert(userIds, uid)
                end

                ::continue::
            end

            if #tempList == 0 then
                td.error = "今日暂无数据"
                return
            end

            Leaderboard._ResolveNicknames(td, tempList, userIds)
        end,
        error = function(code, msg)
            td.loading = false
            td.error = "加载失败"
            print("[Leaderboard] Daily fetch error: " .. tostring(code) .. " " .. tostring(msg))
        end
    }, "daily_score_sig", "daily_date")
end

-- ── 功德榜拉取 ──
function Leaderboard._FetchMerit(td)
    clientCloud:GetRankList("merit_total", 0, FETCH_N, {
        ok = function(rankList)
            td.loading = false
            td.rankList = {}
            scrollY = 0

            if not rankList or #rankList == 0 then
                td.error = "暂无功德数据"
                return
            end

            local myId = clientCloud and clientCloud.userId or nil
            local userIds = {}
            local tempList = {}
            local displayRank = 0

            -- 功德防作弊：每日最多看 5 次广告，签名验证
            -- 宽松上限：假设游戏上线 365 天，5次/天 → 1825 次
            local MERIT_CAP = 5000
            local MERIT_SIG_EXEMPT = 100

            for _, item in ipairs(rankList) do
                local uid = item.userId or item.player
                local sc  = 0
                local sig = nil
                if item.iscore then
                    sc  = item.iscore["merit_total"] or 0
                    sig = item.iscore["merit_total_sig"]
                end

                local isMe = (myId ~= nil and uid == myId)
                local hasSig = Leaderboard._CheckSig(sc, sig)
                local show = isMe or hasSig or (sc <= MERIT_SIG_EXEMPT) or (sc <= MERIT_CAP)

                if show then
                    displayRank = displayRank + 1
                    local entry = {
                        rank   = displayRank,
                        userId = uid,
                        score  = sc,
                        name   = stripEmoji("玩家" .. tostring(uid):sub(-4)),
                        isMe   = isMe,
                    }
                    if displayRank <= TOP_N then
                        table.insert(tempList, entry)
                        table.insert(userIds, uid)
                    elseif isMe then
                        table.insert(tempList, entry)
                        table.insert(userIds, uid)
                    end
                end
            end

            if #tempList == 0 then
                td.error = "暂无功德数据"
                return
            end

            Leaderboard._ResolveNicknames(td, tempList, userIds)
        end,
        error = function(code, msg)
            td.loading = false
            td.error = "加载失败"
            print("[Leaderboard] Merit fetch error: " .. tostring(code) .. " " .. tostring(msg))
        end
    }, "merit_total_sig")
end

-- ── 昵称解析（共用） ──
function Leaderboard._ResolveNicknames(td, tempList, userIds)
    GetUserNickname({
        userIds = userIds,
        onSuccess = function(nicknames)
            local nameMap = {}
            for _, info in ipairs(nicknames) do
                nameMap[info.userId] = info.nickname
            end
            for _, entry in ipairs(tempList) do
                if nameMap[entry.userId] then
                    entry.name = stripEmoji(nameMap[entry.userId])
                end
            end
            td.rankList = tempList
            print("[Leaderboard] Loaded " .. #tempList .. " entries with nicknames")
        end,
        onError = function(errorCode)
            td.rankList = tempList
            print("[Leaderboard] Nickname error, using fallback: " .. tostring(errorCode))
        end
    })
end

-- ============================================================================
-- 点击处理
-- ============================================================================

function Leaderboard.HandleClick(x, y, screenW, screenH, isTouchDevice)
    local btnX, btnY = 68, 10
    if not Leaderboard.visible then
        local pad = isTouchDevice and 8 or 0
        if x >= btnX - pad and x <= btnX + BTN_SIZE + pad
            and y >= btnY - pad and y <= btnY + BTN_SIZE + pad then
            Leaderboard.visible = true
            Leaderboard.Fetch()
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
        Leaderboard.visible = false
        return true
    end

    -- Tab 点击区域
    local tabY = panelY + HEADER_H + 2
    local tabW = (PANEL_W - 40) / 3
    local touchPad = isTouchDevice and 4 or 0
    for i, tabName in ipairs(TABS) do
        local tx = panelX + 20 + (i - 1) * tabW
        if x >= tx - touchPad and x <= tx + tabW + touchPad
            and y >= tabY - touchPad and y <= tabY + TAB_H + touchPad then
            if Leaderboard.currentTab ~= tabName then
                Leaderboard.currentTab = tabName
                scrollY = 0
                Leaderboard.Fetch()
            end
            return true
        end
    end

    -- 面板外关闭
    if x < panelX or x > panelX + PANEL_W or y < panelY or y > panelY + PANEL_H then
        Leaderboard.visible = false
        return true
    end

    return true
end

-- ============================================================================
-- 绘制奖杯按钮
-- ============================================================================

function Leaderboard.DrawButton(screenW, screenH)
    local v = Leaderboard.vg
    if not v then return end

    local btnX, btnY = 68, 10
    nvgBeginPath(v)
    nvgCircle(v, btnX + BTN_SIZE / 2, btnY + BTN_SIZE / 2, BTN_SIZE / 2)
    nvgFillColor(v, nvgRGBA(0, 0, 0, 80))
    nvgFill(v)

    local pad = 6
    DrawImageRect(v, iconTrophy,
        btnX + pad, btnY + pad, BTN_SIZE - pad * 2, BTN_SIZE - pad * 2, 0.9)
end

-- ============================================================================
-- 绘制排行榜面板
-- ============================================================================

function Leaderboard.DrawPanel(screenW, screenH, gameTime)
    if not Leaderboard.visible then return end
    local v = Leaderboard.vg
    if not v then return end

    local td = curTab()

    -- ── 半透明遮罩 ──
    nvgBeginPath(v)
    nvgRect(v, 0, 0, screenW, screenH)
    nvgFillColor(v, nvgRGBA(0, 0, 0, 150))
    nvgFill(v)

    local panelX = (screenW - PANEL_W) / 2
    local panelY = (screenH - PANEL_H) / 2

    -- ── 面板背景（程序化绘制） ──
    local r = 16
    -- 外发光
    local glow = nvgBoxGradient(v, panelX - 4, panelY - 4, PANEL_W + 8, PANEL_H + 8, r + 4, 20,
        nvgRGBA(180, 140, 60, 50), nvgRGBA(0, 0, 0, 0))
    nvgBeginPath(v)
    nvgRoundedRect(v, panelX - 12, panelY - 12, PANEL_W + 24, PANEL_H + 24, r + 8)
    nvgFillPaint(v, glow)
    nvgFill(v)

    -- 主体背景（深紫+渐变）
    local bgGrad = nvgLinearGradient(v, panelX, panelY, panelX, panelY + PANEL_H,
        nvgRGBA(25, 15, 40, 235), nvgRGBA(15, 8, 25, 245))
    nvgBeginPath(v)
    nvgRoundedRect(v, panelX, panelY, PANEL_W, PANEL_H, r)
    nvgFillPaint(v, bgGrad)
    nvgFill(v)

    -- 内装饰层
    local innerGrad = nvgLinearGradient(v, panelX, panelY, panelX + PANEL_W, panelY + PANEL_H,
        nvgRGBA(180, 140, 60, 12), nvgRGBA(120, 80, 30, 8))
    nvgBeginPath(v)
    nvgRoundedRect(v, panelX + 3, panelY + 3, PANEL_W - 6, PANEL_H - 6, r - 2)
    nvgFillPaint(v, innerGrad)
    nvgFill(v)

    -- 金色外边框
    nvgBeginPath(v)
    nvgRoundedRect(v, panelX, panelY, PANEL_W, PANEL_H, r)
    nvgStrokeWidth(v, 2.5)
    nvgStrokeColor(v, nvgRGBA(200, 160, 60, 180))
    nvgStroke(v)

    -- 内边框
    nvgBeginPath(v)
    nvgRoundedRect(v, panelX + 4, panelY + 4, PANEL_W - 8, PANEL_H - 8, r - 3)
    nvgStrokeWidth(v, 1)
    nvgStrokeColor(v, nvgRGBA(220, 180, 80, 60))
    nvgStroke(v)

    -- 四角装饰
    local cornerLen = 22
    local cornerOff = 8
    nvgStrokeWidth(v, 2)
    nvgStrokeColor(v, nvgRGBA(220, 180, 80, 140))
    nvgBeginPath(v)
    nvgMoveTo(v, panelX + cornerOff, panelY + cornerOff + cornerLen)
    nvgLineTo(v, panelX + cornerOff, panelY + cornerOff)
    nvgLineTo(v, panelX + cornerOff + cornerLen, panelY + cornerOff)
    nvgStroke(v)
    nvgBeginPath(v)
    nvgMoveTo(v, panelX + PANEL_W - cornerOff - cornerLen, panelY + cornerOff)
    nvgLineTo(v, panelX + PANEL_W - cornerOff, panelY + cornerOff)
    nvgLineTo(v, panelX + PANEL_W - cornerOff, panelY + cornerOff + cornerLen)
    nvgStroke(v)
    nvgBeginPath(v)
    nvgMoveTo(v, panelX + cornerOff, panelY + PANEL_H - cornerOff - cornerLen)
    nvgLineTo(v, panelX + cornerOff, panelY + PANEL_H - cornerOff)
    nvgLineTo(v, panelX + cornerOff + cornerLen, panelY + PANEL_H - cornerOff)
    nvgStroke(v)
    nvgBeginPath(v)
    nvgMoveTo(v, panelX + PANEL_W - cornerOff - cornerLen, panelY + PANEL_H - cornerOff)
    nvgLineTo(v, panelX + PANEL_W - cornerOff, panelY + PANEL_H - cornerOff)
    nvgLineTo(v, panelX + PANEL_W - cornerOff, panelY + PANEL_H - cornerOff - cornerLen)
    nvgStroke(v)

    -- ── 标题区域 ──
    local titleY = panelY + 38
    nvgBeginPath(v)
    nvgMoveTo(v, panelX + 30, panelY + HEADER_H - 4)
    nvgLineTo(v, panelX + PANEL_W - 30, panelY + HEADER_H - 4)
    nvgStrokeWidth(v, 1)
    nvgStrokeColor(v, nvgRGBA(200, 160, 60, 80))
    nvgStroke(v)

    local titleTextW = 90
    local lineCx = panelX + PANEL_W / 2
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

    useFont(v, "title")
    nvgFontSize(v, 24)
    nvgTextAlign(v, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    nvgFillColor(v, nvgRGBA(0, 0, 0, 80))
    nvgText(v, panelX + PANEL_W / 2 + 1, titleY + 1, "排  行  榜", nil)
    nvgFillColor(v, nvgRGBA(255, 235, 180, 255))
    nvgText(v, panelX + PANEL_W / 2, titleY, "排  行  榜", nil)

    -- ── 关闭按钮 ──
    local closeCx = panelX + PANEL_W - 26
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

    -- ── Tab 栏 ──
    local tabY = panelY + HEADER_H + 2
    local tabW = (PANEL_W - 40) / 3
    local tabPadX = 20

    for i, tabName in ipairs(TABS) do
        local tx = panelX + tabPadX + (i - 1) * tabW
        local isActive = (Leaderboard.currentTab == tabName)

        if isActive then
            -- 选中态：金色底 + 圆角
            local tabGrad = nvgLinearGradient(v, tx, tabY, tx, tabY + TAB_H,
                nvgRGBA(180, 140, 50, 200), nvgRGBA(140, 100, 30, 200))
            nvgBeginPath(v)
            nvgRoundedRect(v, tx + 2, tabY, tabW - 4, TAB_H, 8)
            nvgFillPaint(v, tabGrad)
            nvgFill(v)
            nvgStrokeWidth(v, 1.5)
            nvgStrokeColor(v, nvgRGBA(220, 180, 80, 200))
            nvgStroke(v)

            useFont(v, "title")
            nvgFontSize(v, 15)
            nvgTextAlign(v, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
            nvgFillColor(v, nvgRGBA(40, 20, 10, 255))
            nvgText(v, tx + tabW / 2, tabY + TAB_H / 2, TAB_LABELS[tabName], nil)
        else
            -- 未选中态：透明底 + 淡文字
            nvgBeginPath(v)
            nvgRoundedRect(v, tx + 2, tabY, tabW - 4, TAB_H, 8)
            nvgFillColor(v, nvgRGBA(255, 255, 255, 10))
            nvgFill(v)
            nvgStrokeWidth(v, 1)
            nvgStrokeColor(v, nvgRGBA(200, 160, 60, 40))
            nvgStroke(v)

            useFont(v, "body")
            nvgFontSize(v, 14)
            nvgTextAlign(v, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
            nvgFillColor(v, nvgRGBA(200, 190, 170, 160))
            nvgText(v, tx + tabW / 2, tabY + TAB_H / 2, TAB_LABELS[tabName], nil)
        end
    end

    -- Tab 栏底部装饰线
    local tabBottomY = tabY + TAB_H + 4
    nvgBeginPath(v)
    nvgMoveTo(v, panelX + 18, tabBottomY)
    nvgLineTo(v, panelX + PANEL_W - 18, tabBottomY)
    nvgStrokeWidth(v, 1)
    nvgStrokeColor(v, nvgRGBA(200, 160, 60, 60))
    nvgStroke(v)

    -- ── 表头 ──
    local headerY = tabBottomY + 8
    useFont(v, "body")
    nvgFontSize(v, 13)
    nvgFillColor(v, nvgRGBA(200, 190, 170, 180))
    nvgTextAlign(v, NVG_ALIGN_LEFT + NVG_ALIGN_MIDDLE)
    nvgText(v, panelX + 22, headerY, "排名", nil)
    nvgText(v, panelX + 72, headerY, "玩家", nil)
    nvgTextAlign(v, NVG_ALIGN_RIGHT + NVG_ALIGN_MIDDLE)
    -- 功德榜显示"功德"，其他显示"分数"
    local scoreLabel = Leaderboard.currentTab == "merit" and "功德" or "分数"
    nvgText(v, panelX + PANEL_W - 22, headerY, scoreLabel, nil)

    local sepY = headerY + 14
    nvgBeginPath(v)
    nvgMoveTo(v, panelX + 18, sepY)
    nvgLineTo(v, panelX + PANEL_W - 18, sepY)
    nvgStrokeColor(v, nvgRGBA(200, 170, 80, 100))
    nvgStrokeWidth(v, 1)
    nvgStroke(v)

    -- ── 列表区域 ──
    local listTop = sepY + 6
    local listH = PANEL_H - (listTop - panelY) - FOOTER_H

    nvgSave(v)
    nvgScissor(v, panelX, listTop, PANEL_W, listH)

    if td.loading then
        nvgFontSize(v, 18)
        nvgTextAlign(v, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
        local dots = string.rep(".", math.floor(gameTime * 2) % 4)
        nvgFillColor(v, nvgRGBA(255, 240, 200, 200))
        useFont(v, "body")
        nvgText(v, panelX + PANEL_W / 2, listTop + listH / 2, "加载中" .. dots, nil)
    elseif td.error and #td.rankList == 0 then
        nvgFontSize(v, 16)
        nvgTextAlign(v, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
        nvgFillColor(v, nvgRGBA(255, 200, 200, 200))
        useFont(v, "body")
        nvgText(v, panelX + PANEL_W / 2, listTop + listH / 2, td.error, nil)
    else
        local drawIdx = 0
        for i, entry in ipairs(td.rankList) do
            if entry.rank > TOP_N then goto skip_draw end  -- 超出 top N 的不画（仅 footer 用）
            drawIdx = drawIdx + 1
            local rowY = listTop + (drawIdx - 1) * ROW_H - scrollY
            if rowY + ROW_H > listTop and rowY < listTop + listH then
                local rowCy = rowY + ROW_H / 2

                -- 行背景
                if entry.isMe then
                    nvgBeginPath(v)
                    nvgRoundedRect(v, panelX + 12, rowY + 2, PANEL_W - 24, ROW_H - 4, 6)
                    nvgFillColor(v, nvgRGBA(200, 160, 60, 40))
                    nvgFill(v)
                    nvgStrokeWidth(v, 1)
                    nvgStrokeColor(v, nvgRGBA(200, 160, 60, 80))
                    nvgStroke(v)
                elseif i % 2 == 0 then
                    nvgBeginPath(v)
                    nvgRoundedRect(v, panelX + 12, rowY + 2, PANEL_W - 24, ROW_H - 4, 4)
                    nvgFillColor(v, nvgRGBA(255, 255, 255, 10))
                    nvgFill(v)
                end

                -- 排名
                local rankCx = panelX + 38
                if entry.rank <= 3 then
                    local mc = MEDAL_COLORS[entry.rank]
                    nvgBeginPath(v)
                    nvgCircle(v, rankCx, rowCy, 15)
                    local medalGrad = nvgRadialGradient(v, rankCx - 3, rowCy - 3, 2, 16,
                        nvgRGBA(math.min(255, mc[1] + 40), math.min(255, mc[2] + 40), math.min(255, mc[3] + 40), 255),
                        nvgRGBA(math.max(0, mc[1] - 40), math.max(0, mc[2] - 40), math.max(0, mc[3] - 40), 255))
                    nvgFillPaint(v, medalGrad)
                    nvgFill(v)
                    nvgStrokeColor(v, nvgRGBA(mc[1], mc[2], mc[3], 180))
                    nvgStrokeWidth(v, 1.5)
                    nvgStroke(v)
                    useFont(v, "body")
                    nvgFontSize(v, 16)
                    nvgTextAlign(v, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
                    nvgFillColor(v, nvgRGBA(40, 20, 10, 255))
                    nvgText(v, rankCx, rowCy, tostring(entry.rank), nil)
                else
                    useFont(v, "body")
                    nvgFontSize(v, 15)
                    nvgTextAlign(v, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
                    nvgFillColor(v, nvgRGBA(200, 200, 200, 180))
                    nvgText(v, rankCx, rowCy, tostring(entry.rank), nil)
                end

                -- 玩家名
                useFont(v, "body")
                nvgFontSize(v, 15)
                nvgTextAlign(v, NVG_ALIGN_LEFT + NVG_ALIGN_MIDDLE)
                if entry.isMe then
                    nvgFillColor(v, nvgRGBA(255, 230, 120, 255))
                else
                    nvgFillColor(v, nvgRGBA(240, 235, 220, 230))
                end
                local displayName = stripEmoji(entry.name)
                if #displayName == 0 then displayName = "玩家" end
                if #displayName > 24 then
                    displayName = displayName:sub(1, 21) .. "..."
                end
                nvgText(v, panelX + 62, rowCy, displayName, nil)

                -- 分数
                useFont(v, "body")
                nvgFontSize(v, 16)
                nvgTextAlign(v, NVG_ALIGN_RIGHT + NVG_ALIGN_MIDDLE)
                if entry.isMe then
                    nvgFillColor(v, nvgRGBA(255, 240, 160, 255))
                else
                    nvgFillColor(v, nvgRGBA(255, 255, 255, 230))
                end
                nvgText(v, panelX + PANEL_W - 24, rowCy, tostring(entry.score), nil)
            end
            ::skip_draw::
        end
    end

    nvgResetScissor(v)
    nvgRestore(v)

    -- ── 底部：我的排名/信息 ──
    local footY = panelY + PANEL_H - FOOTER_H

    nvgBeginPath(v)
    nvgMoveTo(v, panelX + 18, footY + 4)
    nvgLineTo(v, panelX + PANEL_W - 18, footY + 4)
    nvgStrokeColor(v, nvgRGBA(200, 170, 80, 80))
    nvgStrokeWidth(v, 1)
    nvgStroke(v)

    -- 底部行背景
    nvgBeginPath(v)
    nvgRoundedRect(v, panelX + 12, footY + 10, PANEL_W - 24, 34, 6)
    nvgFillColor(v, nvgRGBA(200, 160, 60, 25))
    nvgFill(v)
    nvgStrokeWidth(v, 1)
    nvgStrokeColor(v, nvgRGBA(200, 160, 60, 50))
    nvgStroke(v)

    useFont(v, "body")
    nvgFontSize(v, 15)

    if Leaderboard.currentTab == "merit" then
        -- 功德榜底部：显示我的功德 + 感谢文字
        nvgTextAlign(v, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
        nvgFillColor(v, nvgRGBA(255, 230, 120, 220))
        nvgText(v, panelX + PANEL_W / 2, footY + 19,
            "我的功德: " .. tostring(Leaderboard._meritTotal), nil)
        nvgFontSize(v, 11)
        nvgFillColor(v, nvgRGBA(255, 240, 200, 120))
        nvgText(v, panelX + PANEL_W / 2, footY + 37,
            "感谢每一位看广告支持的玩家", nil)
    elseif Leaderboard.currentTab == "daily" then
        -- 每日榜底部：显示今日最高分
        nvgTextAlign(v, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
        nvgFillColor(v, nvgRGBA(255, 230, 120, 220))
        nvgText(v, panelX + PANEL_W / 2, footY + 27,
            "今日最高: " .. tostring(Leaderboard._dailyScore), nil)
    else
        -- 总榜底部：显示我的排名和最高分
        nvgTextAlign(v, NVG_ALIGN_LEFT + NVG_ALIGN_MIDDLE)
        nvgFillColor(v, nvgRGBA(255, 230, 120, 220))
        local myRankText = "我的排名: -"
        -- 从列表中查找自己的排名
        for _, entry in ipairs(td.rankList) do
            if entry.isMe then
                myRankText = "我的排名: #" .. tostring(entry.rank)
                break
            end
        end
        nvgText(v, panelX + 22, footY + 27, myRankText, nil)

        nvgTextAlign(v, NVG_ALIGN_RIGHT + NVG_ALIGN_MIDDLE)
        nvgFillColor(v, nvgRGBA(255, 240, 200, 210))
        -- 从列表中查找自己的分数
        local myScoreText = "最高分: -"
        for _, entry in ipairs(td.rankList) do
            if entry.isMe then
                myScoreText = "最高分: " .. tostring(entry.score)
                break
            end
        end
        nvgText(v, panelX + PANEL_W - 22, footY + 27, myScoreText, nil)
    end
end

return Leaderboard
