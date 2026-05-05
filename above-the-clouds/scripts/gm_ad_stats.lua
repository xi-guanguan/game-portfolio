---@diagnostic disable: undefined-global
-- ============================================================================
-- GM 广告统计模块 (Ad Statistics Panel) — 云端版
-- 仅开发者可见（Dash.DEV_MODE）
-- 通过 clientCloud iscores 收集所有玩家的广告数据
-- 通过 GetRankList 拉取并聚合展示
-- ============================================================================

local AdMonitor = require "ad_monitor"

---@type table
local Dash   -- 延迟引用，避免与 dash.lua 循环依赖

local AdStats = {}

--- 延迟获取 Dash 模块
local function getDash()
    if not Dash then Dash = require "dash" end
    return Dash
end

-- ── 状态 ──
AdStats.visible = false

-- ── NanoVG 上下文 ──
local vg = nil

-- ── 面板常量 ──
local PANEL_W     = 420
local PANEL_MIN_H = 400
local HEADER_H    = 50
local TAB_H       = 32
local SUMMARY_H   = 44
local ROW_H       = 38    -- 每个玩家占用高度（双行）
local PAGE_SIZE   = 50
local QUERY_TIMEOUT = 30  -- 秒

-- ── Tab 定义 ──
local TAB_LABELS = { "一", "二", "三", "四", "五", "六", "日", "生涯" }
local TAB_COUNT  = #TAB_LABELS
local TAB_LIFETIME = TAB_COUNT  -- 最后一个 tab = 生涯

-- ── 颜色常量 ──
local COL_WHITE   = { 220, 220, 220 }
local COL_GREEN   = { 100, 220, 120 }
local COL_PURPLE  = { 200, 120, 255 }
local COL_CYAN    = { 80,  200, 255 }
local COL_ORANGE  = { 255, 180, 60 }
local COL_DIM     = { 200, 210, 230, 100 }
local COL_GOLD    = { 255, 235, 180 }

-- ── 面板数据状态 ──
local currentTab   = TAB_LIFETIME  -- 默认打开生涯
local rankCache    = {}            -- rankCache[tabIdx] = { list, summary, nickMap, page, totalPages }
local nickCache    = {}            -- userId -> nickname (全局缓存)
local loading      = false
local loadingTimer = 0
local errorMsg     = nil
local currentPage  = 1

-- ============================================================================
-- 初始化
-- ============================================================================

function AdStats.Init(nvgCtx)
    vg = nvgCtx
    AdMonitor.Init()

    -- 初始化时确定当天对应的 Tab
    local daySlot = AdMonitor.GetDaySlot and AdMonitor.GetDaySlot() or nil
    if not daySlot then
        -- 手动计算
        local utc8_time = os.time() + 8 * 3600
        local wday = os.date("!*t", utc8_time).wday
        daySlot = wday == 1 and 7 or (wday - 1)
    end
    currentTab = daySlot  -- 默认打开当日 Tab

    print("[AdStats] Init (cloud mode), default tab=" .. currentTab)
end

-- ============================================================================
-- 数据记录 API（由 vote.lua / dash.lua / main.lua 调用）
-- 内部透传至 AdMonitor 上传云端
-- ============================================================================

--- 记录一次广告请求
---@param source string "vote" | "dash"
function AdStats.RecordRequest(source)
    AdMonitor.Record("click")
    print("[AdStats] RecordRequest: " .. tostring(source))
end

--- 记录广告成功
---@param source string "vote" | "dash"
function AdStats.RecordSuccess(source)
    AdMonitor.Record("ok")
    print("[AdStats] RecordSuccess: " .. tostring(source))
end

--- 记录广告失败/取消
---@param source string "vote" | "dash"
function AdStats.RecordFail(source)
    AdMonitor.Record("skip")
    print("[AdStats] RecordFail: " .. tostring(source))
end

--- 记录免广告跳过（超日限/无SDK/DEV模式）
function AdStats.RecordSkip()
    AdMonitor.Record("free")
    print("[AdStats] RecordSkip (free)")
end

--- 记录崩溃恢复补发（AdGuard/AdRecovery 触发）
---@param source string "vote" | "dash"
function AdStats.RecordRescue(source)
    AdMonitor.Record("rescue")
    print("[AdStats] RecordRescue: " .. tostring(source))
end

-- ============================================================================
-- 云端数据拉取
-- ============================================================================

--- 拉取指定 tab 的排行榜数据
---@param tabIdx integer 1~8
local function fetchTabData(tabIdx)
    if not clientCloud then
        errorMsg = "无 clientCloud"
        return
    end

    loading = true
    loadingTimer = QUERY_TIMEOUT
    errorMsg = nil

    if tabIdx == TAB_LIFETIME then
        -- 生涯 tab：按 adm_total 排序（汇总 key，任何维度有值都会上榜），附带 5 个维度
        clientCloud:GetRankList("adm_total", 0, PAGE_SIZE, {
            ok = function(rankList)
                loading = false
                processLifetimeData(rankList)
            end,
            error = function(code, msg)
                loading = false
                errorMsg = "拉取失败: " .. tostring(code)
                print("[AdStats] GetRankList error: " .. tostring(code) .. " " .. tostring(msg))
            end
        }, "adm_click", "adm_ok", "adm_free", "adm_skip", "adm_rescue")
    else
        -- 周几 tab：按 adm_wN 排序（打包整数）
        local weekKey = "adm_w" .. tabIdx
        clientCloud:GetRankList(weekKey, 0, PAGE_SIZE, {
            ok = function(rankList)
                loading = false
                processWeeklyData(tabIdx, rankList)
            end,
            error = function(code, msg)
                loading = false
                errorMsg = "拉取失败: " .. tostring(code)
                print("[AdStats] GetRankList error: " .. tostring(code) .. " " .. tostring(msg))
            end
        })
    end
end

--- 处理生涯排行榜数据
---@param rankList table
function processLifetimeData(rankList)
    local list = {}
    local summary = { players = 0, click = 0, ok = 0, free = 0, skip = 0, rescue = 0 }
    local userIds = {}

    if rankList then
        for _, item in ipairs(rankList) do
            local uid = item.userId or item.player
            local is = item.iscore or {}
            local entry = {
                userId = uid,
                click  = is["adm_click"] or 0,
                ok     = is["adm_ok"] or 0,
                free   = is["adm_free"] or 0,
                skip   = is["adm_skip"] or 0,
                rescue = is["adm_rescue"] or 0,
            }
            -- 跳过全零玩家
            if entry.click > 0 or entry.ok > 0 or entry.free > 0 or entry.skip > 0 or entry.rescue > 0 then
                table.insert(list, entry)
                summary.players = summary.players + 1
                summary.click   = summary.click + entry.click
                summary.ok      = summary.ok + entry.ok
                summary.free    = summary.free + entry.free
                summary.skip    = summary.skip + entry.skip
                summary.rescue  = summary.rescue + entry.rescue

                if not nickCache[uid] then
                    table.insert(userIds, uid)
                end
            end
        end
    end

    rankCache[TAB_LIFETIME] = { list = list, summary = summary }
    batchQueryNicknames(userIds)
end

--- 处理周循环排行榜数据
---@param tabIdx integer 1~7
---@param rankList table
function processWeeklyData(tabIdx, rankList)
    local list = {}
    local summary = { players = 0, click = 0, ok = 0, free = 0, skip = 0, rescue = 0 }
    local userIds = {}
    local weekKey = "adm_w" .. tabIdx

    if rankList then
        for _, item in ipairs(rankList) do
            local uid = item.userId or item.player
            local is = item.iscore or {}
            local packed = is[weekKey] or 0
            local click, ok, free, skip, rescue = AdMonitor.UnpackWeekly(packed)
            local entry = {
                userId = uid,
                click  = click,
                ok     = ok,
                free   = free,
                skip   = skip,
                rescue = rescue,
            }
            if entry.click > 0 or entry.ok > 0 or entry.free > 0 or entry.skip > 0 or entry.rescue > 0 then
                table.insert(list, entry)
                summary.players = summary.players + 1
                summary.click   = summary.click + entry.click
                summary.ok      = summary.ok + entry.ok
                summary.free    = summary.free + entry.free
                summary.skip    = summary.skip + entry.skip
                summary.rescue  = summary.rescue + entry.rescue

                if not nickCache[uid] then
                    table.insert(userIds, uid)
                end
            end
        end
    end

    rankCache[tabIdx] = { list = list, summary = summary }
    batchQueryNicknames(userIds)
end

--- 批量查询昵称
---@param userIds table
function batchQueryNicknames(userIds)
    if #userIds == 0 then return end
    GetUserNickname({
        userIds = userIds,
        onSuccess = function(nicknames)
            for _, info in ipairs(nicknames) do
                nickCache[info.userId] = info.nickname or ""
            end
        end,
        onError = function(code)
            print("[AdStats] Nickname query error: " .. tostring(code))
        end
    })
end

--- 计算成功率
---@param ok integer
---@param rescue integer
---@param click integer
---@param skip integer
---@return integer percent
local function calcRate(ok, rescue, click, skip)
    local effectiveOk    = ok - rescue
    local effectiveClick = click - skip
    if effectiveClick <= 0 then return 0 end
    return math.floor(effectiveOk / effectiveClick * 100 + 0.5)
end

-- ============================================================================
-- 点击处理
-- ============================================================================

function AdStats.HandleClick(x, y, screenW, screenH)
    if not getDash().DEV_MODE then return false end
    if not AdStats.visible then return false end

    local panelH = math.min(screenH - 40, 600)
    local panelX = (screenW - PANEL_W) / 2
    local panelY = (screenH - panelH) / 2

    -- 关闭按钮
    local closeCx = panelX + PANEL_W - 22
    local closeCy = panelY + 20
    if (x - closeCx)^2 + (y - closeCy)^2 <= 14*14 then
        AdStats.visible = false
        return true
    end

    -- 面板外关闭
    if x < panelX or x > panelX + PANEL_W or y < panelY or y > panelY + panelH then
        AdStats.visible = false
        return true
    end

    -- Tab 栏点击
    local tabY = panelY + HEADER_H
    if y >= tabY and y <= tabY + TAB_H then
        local tabTotalW = PANEL_W - 32
        local tabW = tabTotalW / TAB_COUNT
        local tabStartX = panelX + 16
        local idx = math.floor((x - tabStartX) / tabW) + 1
        if idx >= 1 and idx <= TAB_COUNT and idx ~= currentTab then
            currentTab = idx
            if not rankCache[currentTab] then
                fetchTabData(currentTab)
            end
            return true
        end
    end

    -- 翻页按钮（底部区域）
    local bottomY = panelY + panelH - 30
    if y >= bottomY - 10 and y <= bottomY + 16 then
        local cache = rankCache[currentTab]
        if cache and cache.list then
            local totalPages = math.max(1, math.ceil(#cache.list / PAGE_SIZE))
            local centerX = panelX + PANEL_W / 2
            -- 上一页
            if x >= centerX - 100 and x <= centerX - 40 and currentPage > 1 then
                currentPage = currentPage - 1
                return true
            end
            -- 下一页
            if x >= centerX + 40 and x <= centerX + 100 and currentPage < totalPages then
                currentPage = currentPage + 1
                return true
            end
        end
    end

    return true  -- 吞掉面板内点击
end

-- ============================================================================
-- 更新（loading 超时保护）
-- ============================================================================

function AdStats.Update(dt)
    if loading and loadingTimer > 0 then
        loadingTimer = loadingTimer - dt
        if loadingTimer <= 0 then
            loading = false
            errorMsg = "请求超时，请稍后重试"
        end
    end
end

-- ============================================================================
-- 绘制
-- ============================================================================

function AdStats.DrawPanel(screenW, screenH)
    if not AdStats.visible then return end
    if not vg then return end
    if not getDash().DEV_MODE then return end

    -- 首次打开时拉取数据
    if not rankCache[currentTab] and not loading then
        fetchTabData(currentTab)
    end

    local v = vg
    local panelH = math.min(screenH - 40, 600)
    local panelX = (screenW - PANEL_W) / 2
    local panelY = (screenH - panelH) / 2
    local r = 12

    -- 半透明遮罩
    nvgBeginPath(v)
    nvgRect(v, 0, 0, screenW, screenH)
    nvgFillColor(v, nvgRGBA(0, 0, 0, 160))
    nvgFill(v)

    -- ── 面板背景 ──
    local bgGrad = nvgLinearGradient(v, panelX, panelY, panelX, panelY + panelH,
        nvgRGBA(20, 12, 35, 240), nvgRGBA(12, 6, 20, 250))
    nvgBeginPath(v)
    nvgRoundedRect(v, panelX, panelY, PANEL_W, panelH, r)
    nvgFillPaint(v, bgGrad)
    nvgFill(v)

    -- 金色边框
    nvgBeginPath(v)
    nvgRoundedRect(v, panelX, panelY, PANEL_W, panelH, r)
    nvgStrokeWidth(v, 2)
    nvgStrokeColor(v, nvgRGBA(200, 160, 60, 150))
    nvgStroke(v)

    -- ── 标题 ──
    useFont(v, "title")
    nvgFontSize(v, 18)
    nvgTextAlign(v, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    nvgFillColor(v, nvgRGBA(255, 100, 80, 240))
    nvgText(v, panelX + PANEL_W / 2, panelY + 28, "GM  广告数据监测", nil)

    -- 标题底线
    nvgBeginPath(v)
    nvgMoveTo(v, panelX + 20, panelY + HEADER_H)
    nvgLineTo(v, panelX + PANEL_W - 20, panelY + HEADER_H)
    nvgStrokeWidth(v, 1)
    nvgStrokeColor(v, nvgRGBA(200, 160, 60, 60))
    nvgStroke(v)

    -- ── 关闭按钮 ──
    local closeCx = panelX + PANEL_W - 22
    local closeCy = panelY + 20
    nvgBeginPath(v)
    nvgCircle(v, closeCx, closeCy, 12)
    nvgFillColor(v, nvgRGBA(120, 40, 30, 180))
    nvgFill(v)
    local cx = 5
    nvgBeginPath(v)
    nvgMoveTo(v, closeCx - cx, closeCy - cx)
    nvgLineTo(v, closeCx + cx, closeCy + cx)
    nvgMoveTo(v, closeCx + cx, closeCy - cx)
    nvgLineTo(v, closeCx - cx, closeCy + cx)
    nvgStrokeWidth(v, 2)
    nvgStrokeColor(v, nvgRGBA(255, 220, 180, 230))
    nvgStroke(v)

    -- ── Tab 栏 ──
    local tabY = panelY + HEADER_H + 4
    local tabTotalW = PANEL_W - 32
    local tabW = tabTotalW / TAB_COUNT
    local tabStartX = panelX + 16

    -- 计算当日 daySlot 用于高亮
    local utc8_time = os.time() + 8 * 3600
    local wday = os.date("!*t", utc8_time).wday
    local todaySlot = wday == 1 and 7 or (wday - 1)

    for i = 1, TAB_COUNT do
        local tx = tabStartX + (i - 1) * tabW
        local isActive = (i == currentTab)
        local isToday  = (i == todaySlot and i ~= TAB_LIFETIME)

        -- Tab 背景
        if isActive then
            nvgBeginPath(v)
            nvgRoundedRect(v, tx + 2, tabY, tabW - 4, TAB_H - 2, 6)
            nvgFillColor(v, nvgRGBA(200, 160, 60, 80))
            nvgFill(v)
        end

        -- Tab 文字
        useFont(v, "body")
        nvgFontSize(v, 12)
        nvgTextAlign(v, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
        if isActive then
            nvgFillColor(v, nvgRGBA(255, 235, 180, 255))
        elseif isToday then
            nvgFillColor(v, nvgRGBA(100, 220, 120, 220))  -- 今天绿色
        else
            nvgFillColor(v, nvgRGBA(180, 170, 160, 160))
        end
        nvgText(v, tx + tabW / 2, tabY + TAB_H / 2, TAB_LABELS[i], nil)

        -- 今日标记小点
        if isToday and not isActive then
            nvgBeginPath(v)
            nvgCircle(v, tx + tabW / 2, tabY + TAB_H - 4, 2)
            nvgFillColor(v, nvgRGBA(100, 220, 120, 200))
            nvgFill(v)
        end
    end

    -- Tab 底线
    local contentY = tabY + TAB_H + 4
    nvgBeginPath(v)
    nvgMoveTo(v, panelX + 16, contentY - 2)
    nvgLineTo(v, panelX + PANEL_W - 16, contentY - 2)
    nvgStrokeWidth(v, 1)
    nvgStrokeColor(v, nvgRGBA(200, 160, 60, 40))
    nvgStroke(v)

    -- ── Loading / Error / 数据内容 ──
    if loading then
        useFont(v, "body")
        nvgFontSize(v, 14)
        nvgTextAlign(v, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
        nvgFillColor(v, nvgRGBA(200, 200, 200, 180))
        local msg = string.format("加载中... (%ds)", math.ceil(math.max(0, loadingTimer)))
        nvgText(v, panelX + PANEL_W / 2, panelY + panelH / 2, msg, nil)
        return
    end

    if errorMsg then
        useFont(v, "body")
        nvgFontSize(v, 13)
        nvgTextAlign(v, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
        nvgFillColor(v, nvgRGBA(220, 100, 80, 220))
        nvgText(v, panelX + PANEL_W / 2, panelY + panelH / 2, errorMsg, nil)
        return
    end

    local cache = rankCache[currentTab]
    if not cache then
        useFont(v, "body")
        nvgFontSize(v, 13)
        nvgTextAlign(v, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
        nvgFillColor(v, nvgRGBA(180, 170, 160, 160))
        nvgText(v, panelX + PANEL_W / 2, panelY + panelH / 2, "暂无数据", nil)
        return
    end

    local summary = cache.summary
    local list    = cache.list

    -- ── 汇总行 ──
    local sy = contentY + 4
    useFont(v, "body")
    nvgFontSize(v, 12)
    nvgTextAlign(v, NVG_ALIGN_LEFT + NVG_ALIGN_TOP)

    -- 第一行：玩家 / 点击 / 成功 / 救活 / 率
    local rate = calcRate(summary.ok, summary.rescue, summary.click, summary.skip)
    nvgFillColor(v, nvgRGBA(COL_GOLD[1], COL_GOLD[2], COL_GOLD[3], 200))
    local sumLine1 = string.format("玩家:%d  点击:%d  成功:%d  救活:%d  率:%d%%",
        summary.players, summary.click, summary.ok, summary.rescue, rate)
    nvgText(v, panelX + 16, sy, sumLine1, nil)

    -- 第二行：免费 / 跳过
    sy = sy + 16
    local sumLine2 = string.format("  免费:%d  跳过:%d", summary.free, summary.skip)
    nvgFillColor(v, nvgRGBA(180, 170, 160, 150))
    nvgText(v, panelX + 16, sy, sumLine2, nil)
    sy = sy + 20

    -- 分隔线
    nvgBeginPath(v)
    nvgMoveTo(v, panelX + 16, sy)
    nvgLineTo(v, panelX + PANEL_W - 16, sy)
    nvgStrokeWidth(v, 1)
    nvgStrokeColor(v, nvgRGBA(200, 160, 60, 40))
    nvgStroke(v)
    sy = sy + 4

    -- ── 表头 ──
    useFont(v, "title")
    nvgFontSize(v, 11)
    nvgTextAlign(v, NVG_ALIGN_LEFT + NVG_ALIGN_TOP)
    nvgFillColor(v, nvgRGBA(200, 190, 180, 150))

    local col1 = panelX + 16    -- #
    local col2 = panelX + 34    -- 玩家名
    local col3 = panelX + 160   -- 点击
    local col4 = panelX + 210   -- 成功
    local col5 = panelX + 260   -- 救活
    local col6 = panelX + 310   -- 率
    local col3b = panelX + 160  -- 免费（第二行）
    local col4b = panelX + 210  -- 跳过（第二行）

    nvgText(v, col1, sy, "#", nil)
    nvgText(v, col2, sy, "玩家", nil)
    nvgText(v, col3, sy, "点击", nil)
    nvgText(v, col4, sy, "成功", nil)
    nvgText(v, col5, sy, "救活", nil)
    nvgText(v, col6, sy, "率", nil)
    sy = sy + 14

    nvgFillColor(v, nvgRGBA(180, 170, 160, 100))
    nvgText(v, col3b, sy, "免费", nil)
    nvgText(v, col4b, sy, "跳过", nil)
    sy = sy + 16

    -- ── 玩家列表 ──
    useFont(v, "body")
    nvgFontSize(v, 12)

    local startIdx = (currentPage - 1) * PAGE_SIZE + 1
    local endIdx   = math.min(#list, currentPage * PAGE_SIZE)
    local bottomLimit = panelY + panelH - 36  -- 留底部空间给分页

    for i = startIdx, endIdx do
        if sy + ROW_H > bottomLimit then break end

        local entry = list[i]
        local nick = nickCache[entry.userId] or tostring(entry.userId)
        local entryRate = calcRate(entry.ok, entry.rescue, entry.click, entry.skip)

        -- 第一行：# 玩家名 点击 成功 救活 率
        nvgTextAlign(v, NVG_ALIGN_LEFT + NVG_ALIGN_TOP)

        -- 排名
        nvgFillColor(v, nvgRGBA(180, 170, 160, 160))
        nvgText(v, col1, sy, tostring(i), nil)

        -- 玩家名
        nvgFillColor(v, nvgRGBA(COL_WHITE[1], COL_WHITE[2], COL_WHITE[3], 220))
        -- 截断长名
        local displayNick = #nick > 18 and string.sub(nick, 1, 18) .. ".." or nick
        nvgText(v, col2, sy, displayNick, nil)

        -- 点击
        nvgFillColor(v, nvgRGBA(COL_WHITE[1], COL_WHITE[2], COL_WHITE[3], 200))
        nvgText(v, col3, sy, tostring(entry.click), nil)

        -- 成功
        nvgFillColor(v, nvgRGBA(COL_GREEN[1], COL_GREEN[2], COL_GREEN[3], 220))
        nvgText(v, col4, sy, tostring(entry.ok), nil)

        -- 救活（紫色，零值弱化）
        if entry.rescue > 0 then
            nvgFillColor(v, nvgRGBA(COL_PURPLE[1], COL_PURPLE[2], COL_PURPLE[3], 220))
        else
            nvgFillColor(v, nvgRGBA(COL_DIM[1], COL_DIM[2], COL_DIM[3], COL_DIM[4]))
        end
        nvgText(v, col5, sy, tostring(entry.rescue), nil)

        -- 成功率
        nvgFillColor(v, nvgRGBA(COL_WHITE[1], COL_WHITE[2], COL_WHITE[3], 200))
        nvgText(v, col6, sy, entryRate .. "%", nil)

        -- 第二行：免费跳过 / 主动跳过
        sy = sy + 16

        -- 免费跳过（青色，零值弱化）
        if entry.free > 0 then
            nvgFillColor(v, nvgRGBA(COL_CYAN[1], COL_CYAN[2], COL_CYAN[3], 220))
        else
            nvgFillColor(v, nvgRGBA(COL_DIM[1], COL_DIM[2], COL_DIM[3], COL_DIM[4]))
        end
        nvgText(v, col3b, sy, tostring(entry.free), nil)

        -- 主动跳过（橙色，零值弱化）
        if entry.skip > 0 then
            nvgFillColor(v, nvgRGBA(COL_ORANGE[1], COL_ORANGE[2], COL_ORANGE[3], 220))
        else
            nvgFillColor(v, nvgRGBA(COL_DIM[1], COL_DIM[2], COL_DIM[3], COL_DIM[4]))
        end
        nvgText(v, col4b, sy, tostring(entry.skip), nil)

        sy = sy + ROW_H - 16  -- 下一个玩家
    end

    -- ── 分页控件 ──
    local totalPages = math.max(1, math.ceil(#list / PAGE_SIZE))
    local bottomY = panelY + panelH - 20
    useFont(v, "body")
    nvgFontSize(v, 12)
    nvgTextAlign(v, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)

    if totalPages > 1 then
        -- 上一页
        if currentPage > 1 then
            nvgFillColor(v, nvgRGBA(200, 160, 60, 200))
        else
            nvgFillColor(v, nvgRGBA(120, 110, 100, 80))
        end
        nvgText(v, panelX + PANEL_W / 2 - 70, bottomY, "< 上一页", nil)

        -- 页码
        nvgFillColor(v, nvgRGBA(180, 170, 160, 160))
        nvgText(v, panelX + PANEL_W / 2, bottomY, currentPage .. " / " .. totalPages, nil)

        -- 下一页
        if currentPage < totalPages then
            nvgFillColor(v, nvgRGBA(200, 160, 60, 200))
        else
            nvgFillColor(v, nvgRGBA(120, 110, 100, 80))
        end
        nvgText(v, panelX + PANEL_W / 2 + 70, bottomY, "下一页 >", nil)
    else
        -- 单页：显示总数
        nvgFillColor(v, nvgRGBA(180, 170, 160, 120))
        nvgText(v, panelX + PANEL_W / 2, bottomY, "共 " .. #list .. " 位玩家", nil)
    end
end

-- ============================================================================
-- 可见性切换（清缓存、重新拉取）
-- ============================================================================

local _origVisible = false

--- 每帧检测 visible 变化
function AdStats.CheckVisibilityChange()
    if AdStats.visible and not _origVisible then
        -- 刚打开：清空缓存，拉取当前 tab
        rankCache = {}
        currentPage = 1
        errorMsg = nil
        fetchTabData(currentTab)
    end
    _origVisible = AdStats.visible
end

return AdStats
