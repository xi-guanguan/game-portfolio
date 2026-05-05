-- ============================================================================
-- RankTracker: 游戏内实时排名追踪模块
-- 根据总榜分数快照做本地估算，不频繁请求 API
-- ============================================================================

local RankTracker = {}

-- ── 状态 ──
local totalPlayers  = 0       -- 排行榜总人数
local myBestRank    = nil     -- 云端我的历史最佳排名（开局拉取）
local myBestScore   = 0       -- 云端我的历史最佳分数

local top100Scores  = {}      -- 前100名分数快照（降序），用于本地排名估算
local snapshotReady = false   -- 快照数据是否就绪

-- ── 当局实时状态 ──
local currentRank   = nil     -- 估算排名（nil=未上榜/数据未就绪）
local prevRank      = nil     -- 上一次估算排名（用于检测变化）
local lastScore     = 0       -- 上次估算时的分数

-- ── 通知队列 ──
local notifications = {}      -- { text, timer, alpha, color }
local NOTIF_DURATION = 3.0    -- 通知显示时长
local NOTIF_FADE    = 0.5     -- 淡出时间

-- ── 百分比里程碑（超过X%玩家）──
local MILESTONES = { 10, 25, 50, 75, 90, 95, 99 }
local passedMilestones = {}   -- 本局已触发的里程碑
local highestMilestone = nil  -- 当前最高已通过里程碑（用于徽章显示）

-- ── 下一目标提示 ──
local nextTargetLabel = nil   -- "前50%" / "前100"
local nextTargetGap   = nil   -- 还差多少分

-- ── 刷新节流 ──
local ESTIMATE_INTERVAL = 0.5 -- 每 0.5 秒重新估算一次
local estimateTimer = 0

-- ============================================================================
-- 初始化：开局拉取数据（调一次就够）
-- ============================================================================

function RankTracker.Init()
    totalPlayers  = 0
    myBestRank    = nil
    myBestScore   = 0
    top100Scores  = {}
    snapshotReady = false
    currentRank   = nil
    prevRank      = nil
    lastScore     = 0
    notifications = {}
    passedMilestones = {}
    highestMilestone = nil
    nextTargetLabel = nil
    nextTargetGap   = nil
    estimateTimer = 0

    if not clientCloud then return end

    -- 1) 获取总人数
    clientCloud:GetRankTotal("high_score_v2", {
        ok = function(total)
            totalPlayers = total or 0
            print("[RankTracker] Total players: " .. totalPlayers)
        end,
        error = function(code, msg)
            print("[RankTracker] GetRankTotal error: " .. tostring(code))
        end
    })

    -- 2) 获取自己的排名
    clientCloud:GetUserRank(clientCloud.userId, "high_score_v2", {
        ok = function(rank, scoreValue)
            if rank then
                myBestRank  = rank
                myBestScore = scoreValue or 0
                print("[RankTracker] My rank: #" .. rank .. " score: " .. myBestScore)
            else
                myBestRank  = nil
                myBestScore = 0
                print("[RankTracker] Not ranked yet")
            end
        end,
        error = function(code, msg)
            print("[RankTracker] GetUserRank error: " .. tostring(code))
        end
    })

    -- 3) 拉取前100名分数快照
    clientCloud:GetRankList("high_score_v2", 0, 100, {
        ok = function(rankList)
            top100Scores = {}
            if rankList then
                for i, item in ipairs(rankList) do
                    local sc = 0
                    if item.iscore then
                        sc = item.iscore["high_score_v2"] or 0
                    end
                    top100Scores[i] = sc
                end
            end
            snapshotReady = true
            print("[RankTracker] Snapshot loaded: " .. #top100Scores .. " entries")
        end,
        error = function(code, msg)
            snapshotReady = true  -- 标记就绪避免阻塞
            print("[RankTracker] Snapshot error: " .. tostring(code))
        end
    })
end

-- ============================================================================
-- 本地排名估算
-- ============================================================================

local function estimateRank(score)
    if not snapshotReady or score <= 0 then return nil end

    -- 在前100名快照中二分查找（降序数组，找 score 能插入的位置）
    local n = #top100Scores
    if n == 0 then
        -- 没有任何数据，你就是第一名
        return 1
    end

    -- 如果分数 >= 第1名，你是第1名
    if score >= top100Scores[1] then return 1 end

    -- 如果分数 < 第100名（或最后一名），估算百分位
    if score < top100Scores[n] then
        -- 不在前100，估算大致排名
        if totalPlayers <= n then
            return n + 1  -- 总人数少于快照数量，排在最后
        end
        -- 线性估算：假设 100~totalPlayers 区间分数均匀分布
        -- 粗略：排在第100名之后
        local lastScore100 = top100Scores[n]
        if lastScore100 <= 0 then return totalPlayers end
        local ratio = score / lastScore100  -- 0~1
        local tailCount = totalPlayers - n
        -- 分数越高，排名越靠前
        local estPos = n + math.floor(tailCount * (1 - ratio))
        return math.max(n + 1, math.min(totalPlayers, estPos))
    end

    -- 在前100名内：找到插入位置
    for i = 1, n do
        if score >= top100Scores[i] then
            return i
        end
    end
    return n + 1
end

-- ============================================================================
-- 反推：给定目标排名，估算所需分数
-- ============================================================================

local function estimateScoreForRank(targetRank)
    if not snapshotReady then return nil end
    local n = #top100Scores
    if n == 0 then return 0 end

    -- 目标在快照范围内，直接查表
    if targetRank >= 1 and targetRank <= n then
        return top100Scores[targetRank] or 0
    end

    -- 目标在快照外（rank > 100），反推线性估算公式
    -- 正推: estPos = n + floor(tailCount * (1 - score/lastScore100))
    -- 反推: score = lastScore100 * (1 - (targetRank - n) / tailCount)
    if totalPlayers <= n then return 0 end
    local lastScore100 = top100Scores[n]
    if lastScore100 <= 0 then return 0 end

    local tailCount = totalPlayers - n
    local ratio = 1 - (targetRank - n) / tailCount
    if ratio <= 0 then return 0 end
    return math.ceil(lastScore100 * ratio)
end

-- ============================================================================
-- 百分比计算
-- ============================================================================

local function getPercentile(rank)
    if not rank or totalPlayers <= 0 then return nil end
    -- 超过的百分比 = (总人数 - 我的排名) / 总人数 * 100
    local pct = (totalPlayers - rank) / totalPlayers * 100
    return math.floor(pct)
end

-- ============================================================================
-- 添加通知
-- ============================================================================

local function pushNotification(text, color)
    table.insert(notifications, {
        text  = text,
        timer = NOTIF_DURATION,
        alpha = 1.0,
        color = color or "gold",  -- "gold" / "purple"
    })
    print("[RankTracker] Notification: " .. text)
end

-- ============================================================================
-- 每帧更新（在 HandleUpdate 中调用）
-- ============================================================================

function RankTracker.Update(dt, currentScore)
    -- 更新通知动画
    local i = 1
    while i <= #notifications do
        local n = notifications[i]
        n.timer = n.timer - dt
        if n.timer <= 0 then
            table.remove(notifications, i)
        else
            if n.timer < NOTIF_FADE then
                n.alpha = n.timer / NOTIF_FADE
            end
            i = i + 1
        end
    end

    -- 非游戏中或无数据，不估算
    if currentScore <= 0 or not snapshotReady then return end

    -- 节流
    estimateTimer = estimateTimer + dt
    if estimateTimer < ESTIMATE_INTERVAL then return end
    estimateTimer = 0

    -- 只在分数变化时重新估算
    if currentScore == lastScore then return end
    lastScore = currentScore

    local newRank = estimateRank(currentScore)
    if not newRank then return end

    local pct = getPercentile(newRank)

    -- ── 排名变化检测 ──
    if currentRank and newRank < currentRank then
        if newRank <= 100 then
            -- 进入/在前100名内：显示精确排名变化
            pushNotification(
                "#" .. currentRank .. " -> #" .. newRank,
                "gold"
            )
        end
    end

    -- ── 百分比里程碑检测（前100名外）──
    if pct and newRank > 100 then
        for _, ms in ipairs(MILESTONES) do
            if pct >= ms and not passedMilestones[ms] then
                passedMilestones[ms] = true
                highestMilestone = ms
                pushNotification(
                    "超过" .. ms .. "%玩家",
                    "purple"
                )
            end
        end
    end

    -- 首次进入前100名的特殊通知
    if newRank <= 100 and (not currentRank or currentRank > 100) then
        pushNotification("闯入前100名!", "gold")
    end

    -- ── 计算下一目标差距 ──
    nextTargetLabel = nil
    nextTargetGap   = nil

    if newRank > 100 then
        -- 找下一个未通过的里程碑
        local nextMs = nil
        for _, ms in ipairs(MILESTONES) do
            if not passedMilestones[ms] then
                nextMs = ms
                break
            end
        end

        if nextMs then
            -- 目标：超过 nextMs% 的玩家 → 排名 = totalPlayers * (1 - nextMs/100)
            local targetRank = math.max(1, math.floor(totalPlayers * (1 - nextMs / 100)))
            local targetScore = estimateScoreForRank(targetRank)
            if targetScore and targetScore > currentScore then
                nextTargetLabel = "超" .. nextMs .. "%"
                nextTargetGap   = math.ceil(targetScore - currentScore)
            end
        else
            -- 所有百分比里程碑已过，目标：冲进前100
            local n = #top100Scores
            local score100 = (n > 0) and top100Scores[n] or 0
            if score100 > currentScore then
                nextTargetLabel = "前100"
                nextTargetGap   = math.ceil(score100 - currentScore)
            end
        end
    end

    prevRank    = currentRank
    currentRank = newRank
end

-- ============================================================================
-- 重置（新局开始时）
-- ============================================================================

function RankTracker.Reset()
    currentRank = nil
    prevRank    = nil
    lastScore   = 0
    notifications = {}
    passedMilestones = {}
    highestMilestone = nil
    nextTargetLabel = nil
    nextTargetGap   = nil
    estimateTimer = 0
end

-- ============================================================================
-- 获取当前状态（供 HUD 渲染用）
-- ============================================================================

function RankTracker.GetRank()
    return currentRank
end

function RankTracker.GetPercentile()
    if not currentRank or totalPlayers <= 0 then return nil end
    return getPercentile(currentRank)
end

function RankTracker.GetTotalPlayers()
    return totalPlayers
end

function RankTracker.IsReady()
    return snapshotReady
end

function RankTracker.GetNotifications()
    return notifications
end

-- ============================================================================
-- 绘制 HUD（NanoVG）
-- ============================================================================

---@param v any NanoVG context
---@param screenW number
---@param screenH number
---@param score number 当前分数
---@param gameTime number 游戏时间（用于动画）
function RankTracker.Draw(v, screenW, screenH, score, gameTime)
    if score <= 0 or not snapshotReady then return end

    -- ── 1) 右上角排名指示器 ──
    local rank = currentRank
    local pct  = RankTracker.GetPercentile()

    local badgeBottomY = 62  -- 默认起点（设置/排行榜按钮下方）

    if rank then
        local labelText
        if rank <= 100 then
            labelText = "#" .. rank
        elseif highestMilestone then
            -- 用已通过的最高里程碑显示，如超过90%玩家 → "超90%"
            labelText = "超" .. highestMilestone .. "%"
        end

        if labelText then
            local padX = 12
            local padY = 6
            local tx = screenW - 10
            local ty = 62

            useFont(v, "body")
            nvgFontSize(v, 14)
            nvgTextAlign(v, NVG_ALIGN_RIGHT + NVG_ALIGN_TOP)

            -- 测量文字宽度（返回 advance, {xmin,ymin,xmax,ymax}）
            local _, bounds = nvgTextBounds(v, tx, ty, labelText)
            local textW = (bounds and bounds[3] and bounds[1]) and (bounds[3] - bounds[1]) or (#labelText * 8)
            local textH = (bounds and bounds[4] and bounds[2]) and (bounds[4] - bounds[2]) or 14

            local bgX = tx - textW - padX * 2
            local bgY = ty - padY
            local bgW = textW + padX * 2
            local bgH = textH + padY * 2

            -- 背景胶囊
            nvgBeginPath(v)
            nvgRoundedRect(v, bgX, bgY, bgW, bgH, bgH / 2)
            if rank <= 100 then
                nvgFillColor(v, nvgRGBA(180, 140, 40, 160))
            else
                nvgFillColor(v, nvgRGBA(60, 30, 80, 160))
            end
            nvgFill(v)
            nvgStrokeWidth(v, 1)
            nvgStrokeColor(v, nvgRGBA(200, 160, 60, 120))
            nvgStroke(v)

            -- 文字
            nvgFillColor(v, nvgRGBA(255, 240, 200, 240))
            nvgText(v, tx - padX, ty, labelText, nil)

            badgeBottomY = bgY + bgH + 4
        end
    end

    -- ── 1.5) "距XX还差XX分" 目标提示 ──
    if nextTargetLabel and nextTargetGap and nextTargetGap > 0 then
        local hintText = "距" .. nextTargetLabel .. "还差" .. nextTargetGap .. "分"
        local hx = screenW - 10

        useFont(v, "body")
        nvgFontSize(v, 12)
        nvgTextAlign(v, NVG_ALIGN_RIGHT + NVG_ALIGN_TOP)

        -- 阴影
        nvgFillColor(v, nvgRGBA(0, 0, 0, 100))
        nvgText(v, hx + 1, badgeBottomY + 1, hintText, nil)
        -- 金色文字
        nvgFillColor(v, nvgRGBA(220, 180, 80, 200))
        nvgText(v, hx, badgeBottomY, hintText, nil)
    end

    -- ── 2) 排名变化通知（屏幕中上方弹出） ──
    local notifs = notifications
    for i, n in ipairs(notifs) do
        local ny = 100 + (i - 1) * 40

        -- 入场动画：从上方滑入
        local slideIn = math.min(1.0, (NOTIF_DURATION - n.timer) / 0.3)
        local offsetY = (1 - slideIn) * (-20)
        ny = ny + offsetY

        nvgSave(v)
        nvgGlobalAlpha(v, n.alpha)

        -- 背景
        useFont(v, "title")
        nvgFontSize(v, 18)
        nvgTextAlign(v, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)

        local _, bounds = nvgTextBounds(v, screenW / 2, ny, n.text)
        local tw = (bounds and bounds[3] and bounds[1]) and (bounds[3] - bounds[1]) or (#n.text * 10)
        local th = (bounds and bounds[4] and bounds[2]) and (bounds[4] - bounds[2]) or 18
        local px = 16
        local py = 8

        nvgBeginPath(v)
        nvgRoundedRect(v, screenW / 2 - tw / 2 - px, ny - th / 2 - py,
            tw + px * 2, th + py * 2, (th + py * 2) / 2)

        if n.color == "gold" then
            local grad = nvgLinearGradient(v,
                screenW / 2 - tw / 2, ny - th / 2,
                screenW / 2 + tw / 2, ny + th / 2,
                nvgRGBA(180, 140, 40, 200), nvgRGBA(140, 100, 20, 200))
            nvgFillPaint(v, grad)
        else
            local grad = nvgLinearGradient(v,
                screenW / 2 - tw / 2, ny - th / 2,
                screenW / 2 + tw / 2, ny + th / 2,
                nvgRGBA(80, 40, 120, 200), nvgRGBA(50, 20, 80, 200))
            nvgFillPaint(v, grad)
        end
        nvgFill(v)

        -- 金色边框
        nvgStrokeWidth(v, 1.5)
        nvgStrokeColor(v, nvgRGBA(220, 180, 80, 180))
        nvgStroke(v)

        -- 文字（深色阴影+亮字）
        nvgFillColor(v, nvgRGBA(0, 0, 0, 80))
        nvgText(v, screenW / 2 + 1, ny + 1, n.text, nil)
        nvgFillColor(v, nvgRGBA(255, 245, 200, 255))
        nvgText(v, screenW / 2, ny, n.text, nil)

        nvgRestore(v)
    end
end

return RankTracker
