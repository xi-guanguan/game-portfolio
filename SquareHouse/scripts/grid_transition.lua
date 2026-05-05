-- ============================================================================
-- 《方格屋》御用转场 — 3×4 网格随机翻转
-- 白 → 黑 → 游戏画面（或任意颜色组合）
-- 使用独立 NanoVG context + NanoVGRender 事件，确保在所有 UI 之上绘制
-- ============================================================================

local GridTransition = {}

-- 默认配置
local ROWS = 3
local COLS = 4
local CELL_FLIP_DURATION = 0.15  -- 单格翻转动画时长（秒）
local CELL_STAGGER = 0.06        -- 每格之间的随机延迟间隔（秒）
local PAUSE_DURATION = 0.10      -- 全黑暂停时长（秒）

-- 转场状态
local active_ = false
local state_ = "idle"  -- idle | phase1 | pause | phase2 | done
local timer_ = 0
local cells_ = {}

-- 颜色
local colorA_ = { 255, 255, 255, 255 }  -- 起始色（白）
local colorB_ = { 0, 0, 0, 255 }        -- 中间色（黑）

-- 回调
local onMiddle_ = nil   -- 全黑时回调（切换场景/状态）
local onComplete_ = nil -- 转场结束回调

-- 缓存屏幕尺寸（物理像素）
local screenW_ = 0
local screenH_ = 0

-- 独立 NanoVG context
local nvgCtx_ = nil
local inited_ = false

-- 调试：渲染函数被调用次数
local renderCallCount_ = 0

--- 生成随机顺序的格子列表
local function buildCells()
    cells_ = {}
    for r = 1, ROWS do
        for c = 1, COLS do
            table.insert(cells_, {
                row = r, col = c,
                delay1 = 0,
                delay2 = 0,
                flip1 = 0,
                flip2 = 0,
            })
        end
    end

    -- 生成两套随机顺序（Fisher-Yates 洗牌）
    local order1 = {}
    local order2 = {}
    for i = 1, #cells_ do
        order1[i] = i
        order2[i] = i
    end
    for i = #order1, 2, -1 do
        local j = math.random(1, i)
        order1[i], order1[j] = order1[j], order1[i]
    end
    for i = #order2, 2, -1 do
        local j = math.random(1, i)
        order2[i], order2[j] = order2[j], order2[i]
    end

    -- 分配延迟
    for rank, idx in ipairs(order1) do
        cells_[idx].delay1 = (rank - 1) * CELL_STAGGER
    end
    for rank, idx in ipairs(order2) do
        cells_[idx].delay2 = (rank - 1) * CELL_STAGGER
    end
end

--- 绘制单个格子
local function drawCell(vg, x, y, cellW, cellH, color)
    nvgBeginPath(vg)
    nvgRect(vg, x, y, cellW + 1, cellH + 1)  -- +1 消除缝隙
    nvgFillColor(vg, nvgRGBA(color[1], color[2], color[3], color[4]))
    nvgFill(vg)
end

--- 绘制翻转中的格子（宽度缩放模拟 3D 翻转）
local function drawFlippingCell(vg, x, y, cellW, cellH, scaleX, color)
    local w = cellW * scaleX
    local cx = x + cellW * 0.5
    nvgBeginPath(vg)
    nvgRect(vg, cx - w * 0.5, y, w + 1, cellH + 1)
    nvgFillColor(vg, nvgRGBA(color[1], color[2], color[3], color[4]))
    nvgFill(vg)
end

--- NanoVGRender 事件处理（全局函数，自动被引擎调用）
function HandleGridTransitionRender(eventType, eventData)
    if not active_ then return end
    if not nvgCtx_ then return end
    renderCallCount_ = renderCallCount_ + 1

    -- 使用物理像素绘制，dpr=1.0（直接覆盖整个物理屏幕）
    nvgBeginFrame(nvgCtx_, screenW_, screenH_, 1.0)

    local cellW = screenW_ / COLS
    local cellH = screenH_ / ROWS

    for _, cell in ipairs(cells_) do
        local x = (cell.col - 1) * cellW
        local y = (cell.row - 1) * cellH

        if state_ == "phase1" then
            local p = cell.flip1
            if p <= 0 then
                -- 未翻转，完整 colorA
                drawCell(nvgCtx_, x, y, cellW, cellH, colorA_)
            elseif p < 0.5 then
                -- 前半：colorA 缩窄（1→0）
                drawFlippingCell(nvgCtx_, x, y, cellW, cellH, 1.0 - p * 2, colorA_)
            else
                -- 后半：colorB 展开（0→1）
                drawFlippingCell(nvgCtx_, x, y, cellW, cellH, (p - 0.5) * 2, colorB_)
            end

        elseif state_ == "pause" then
            drawCell(nvgCtx_, x, y, cellW, cellH, colorB_)

        elseif state_ == "phase2" then
            local p = cell.flip2
            if p <= 0 then
                drawCell(nvgCtx_, x, y, cellW, cellH, colorB_)
            elseif p < 0.5 then
                -- 前半：colorB 缩窄
                drawFlippingCell(nvgCtx_, x, y, cellW, cellH, 1.0 - p * 2, colorB_)
            else
                -- 后半：透明（不绘制，露出下方画面）
            end
        end
    end

    nvgEndFrame(nvgCtx_)
end

--- 初始化：创建独立 NanoVG context 并订阅渲染事件（只调一次）
function GridTransition.Init()
    if inited_ then return end

    -- 创建独立的 NanoVG context
    nvgCtx_ = nvgCreate(1)
    if nvgCtx_ == nil then
        print("[GridTransition] ERROR: nvgCreate 失败，无法创建 NanoVG context")
        -- 注意：不设 inited_=true，下次还能重试
        return false
    end

    inited_ = true

    -- 渲染顺序设为极高，确保在所有 UI 之上（UI=999990, VirtualControls=999999）
    nvgSetRenderOrder(nvgCtx_, 9999999)

    -- 订阅 NanoVGRender 事件（绑定到 context 对象）
    SubscribeToEvent(nvgCtx_, "NanoVGRender", "HandleGridTransitionRender")

    print("[GridTransition] Init 成功: nvgCtx=" .. tostring(nvgCtx_) .. " renderOrder=9999999")
    return true
end

--- 启动转场
---@param opts? table 可选配置 { colorA, colorB, onMiddle, onComplete, rows, cols }
function GridTransition.Start(opts)
    -- 确保已初始化
    if not GridTransition.Init() and not inited_ then
        print("[GridTransition] ERROR: Init 失败，无法启动转场")
        -- 直接执行回调，避免卡死
        opts = opts or {}
        if opts.onMiddle then opts.onMiddle() end
        if opts.onComplete then opts.onComplete() end
        return
    end

    opts = opts or {}
    colorA_ = opts.colorA or { 255, 255, 255, 255 }
    colorB_ = opts.colorB or { 0, 0, 0, 255 }
    onMiddle_ = opts.onMiddle
    onComplete_ = opts.onComplete

    if opts.rows then ROWS = opts.rows end
    if opts.cols then COLS = opts.cols end

    -- 使用物理像素（nvgBeginFrame dpr=1.0）
    screenW_ = graphics:GetWidth()
    screenH_ = graphics:GetHeight()

    buildCells()
    timer_ = 0
    state_ = "phase1"
    active_ = true
    renderCallCount_ = 0  -- 重置渲染计数器

    print("[GridTransition] 转场开始 " .. ROWS .. "×" .. COLS
        .. " 屏幕=" .. screenW_ .. "x" .. screenH_
        .. " nvgCtx=" .. tostring(nvgCtx_ ~= nil)
        .. " inited=" .. tostring(inited_))
end

--- 是否正在转场
function GridTransition.IsActive()
    return active_
end

--- 每帧更新状态机（在 HandleUpdate 中调用）
function GridTransition.Update(dt)
    if not active_ then return end

    timer_ = timer_ + dt

    if state_ == "phase1" then
        local allDone = true
        for _, cell in ipairs(cells_) do
            local t = timer_ - cell.delay1
            if t > 0 then
                cell.flip1 = math.min(t / CELL_FLIP_DURATION, 1.0)
            end
            if cell.flip1 < 1.0 then allDone = false end
        end
        if allDone then
            state_ = "pause"
            timer_ = 0
            if onMiddle_ then
                onMiddle_()
                onMiddle_ = nil
            end
        end

    elseif state_ == "pause" then
        if timer_ >= PAUSE_DURATION then
            state_ = "phase2"
            timer_ = 0
        end

    elseif state_ == "phase2" then
        local allDone = true
        for _, cell in ipairs(cells_) do
            local t = timer_ - cell.delay2
            if t > 0 then
                cell.flip2 = math.min(t / CELL_FLIP_DURATION, 1.0)
            end
            if cell.flip2 < 1.0 then allDone = false end
        end
        if allDone then
            state_ = "done"
            active_ = false
            print("[GridTransition] 转场完毕 (渲染帧数=" .. renderCallCount_ .. ")")
            if onComplete_ then
                onComplete_()
                onComplete_ = nil
            end
        end
    end
end

--- 销毁（可选，正常不需要调用）
function GridTransition.Destroy()
    if nvgCtx_ then
        nvgDelete(nvgCtx_)
        nvgCtx_ = nil
    end
    inited_ = false
end

return GridTransition
