-- ============================================================================
-- ScreenTransition - 角落拉幕过渡动画 (Corner Wipe with Feathered Edge)
-- 随机选一个角，黑幕从该角扫入覆盖屏幕，再从另一个角拉开露出新屏幕
-- 对角线边缘带渐变羽化，模拟翻页质感
-- 幕布上随机铺设 7-8 个技艺/乐器图标花纹装饰
-- 注册为 UI GlobalComponent，在所有 widget/DMPanel 之上渲染
-- ============================================================================

local UI = require("urhox-libs/UI")

local ScreenTransition = {}

-- ---------------------------------------------------------------------------
-- State
-- ---------------------------------------------------------------------------
local state_ = "idle"        -- idle | closing | hold | opening
local timer_ = 0
local coverAmount_ = 0       -- 0 = fully open, 1 = fully closed
local closeCorner_ = 1       -- 合拢方向 (1=左上 2=右上 3=左下 4=右下)
local openCorner_  = 1       -- 拉开方向

-- Timing (用户指定)
local CLOSE_DURATION = 0.58
local OPEN_DURATION  = 0.73
local FEATHER = 80           -- 边缘羽化宽度（base pixels）

-- Callbacks
local onMidpoint_ = nil
local onComplete_ = nil
local holdFrames_ = 0
local HOLD_DURATION = 0.25  -- 黑幕完全覆盖后停留时间（秒），让玩家看到花纹
local holdTimer_ = 0

-- ---------------------------------------------------------------------------
-- Icon Decoration (幕布花纹)
-- ---------------------------------------------------------------------------
-- 非初始乐器图标路径池（排除 starter 和 legendary，只取 common/tuned/custom）
-- 注意：乐器图标是彩色 JPG，渲染时用 tinted 灰白处理
local INSTRUMENT_ICONS = {
    "image/练习鼓垫.jpg",
    "image/木吉他.jpg",
    "image/三角铁.jpg",
    "image/铃鼓.jpg",
    "image/长笛.jpg",
    "image/电贝斯.jpg",
    "image/拨片.jpg",
    "image/口琴.jpg",
    "image/节拍器.jpg",
    "image/效果器踏板.jpg",
    "image/合成器键盘.jpg",
    "image/军鼓.jpg",
    "image/大提琴.jpg",
    "image/电子鼓机.jpg",
    "image/进阶电吉他.jpg",
    "image/定制架子鼓.jpg",
    "image/定制话筒.jpg",
    "image/手风琴.jpg",
    "image/圆号.jpg",
    "image/管风琴.jpg",
    "image/断音器.jpg",
}

-- 技艺图标路径池（全部 32 个 PNG）
local SKILL_ICONS = {
    "Textures/skills/quick_beat.png",
    "Textures/skills/forte.png",
    "Textures/skills/accent.png",
    "Textures/skills/groove.png",
    "Textures/skills/piano_touch.png",
    "Textures/skills/prelude.png",
    "Textures/skills/echo.png",
    "Textures/skills/fermata.png",
    "Textures/skills/encore.png",
    "Textures/skills/offbeat.png",
    "Textures/skills/adagio.png",
    "Textures/skills/beat_chain.png",
    "Textures/skills/buildup.png",
    "Textures/skills/vitality.png",
    "Textures/skills/syncopation.png",
    "Textures/skills/chord.png",
    "Textures/skills/crescendo.png",
    "Textures/skills/staccato.png",
    "Textures/skills/harmonics.png",
    "Textures/skills/variation.png",
    "Textures/skills/overdrive.png",
    "Textures/skills/finale.png",
    "Textures/skills/rest.png",
    "Textures/skills/warspirit.png",
    "Textures/skills/improvise.png",
    "Textures/skills/distortion.png",
    "Textures/skills/tremolo.png",
    "Textures/skills/counterpoint.png",
    "Textures/skills/resonance.png",
    "Textures/skills/afterglow.png",
    "Textures/skills/deathknell.png",
    "Textures/skills/ghost_style.png",
}

-- 已加载的 NVG image handles 缓存
local imageHandles_ = {}   -- path -> handle
local imagesLoaded_ = false

-- 渐进式加载队列（每帧加载少量图片，避免首帧批量加载导致GL状态异常）
local loadQueue_ = {}       -- 待加载的路径列表
local LOAD_PER_FRAME = 3    -- 每帧最多加载 3 张图片

-- 当前过渡的图标布局（每次过渡重新生成）
local iconLayout_ = {}  -- { {handle, x, y, size, angle, isInstrument}, ... }
local needsLayoutRegen_ = false  -- 延迟生成标记（图片未加载时 Start 设置）
local layoutW_ = 0  -- 生成布局时使用的 W
local layoutH_ = 0  -- 生成布局时使用的 H

--- 初始化加载队列（只调用一次）
local function initLoadQueue()
    if imagesLoaded_ or #loadQueue_ > 0 then return end
    for _, path in ipairs(INSTRUMENT_ICONS) do
        table.insert(loadQueue_, path)
    end
    for _, path in ipairs(SKILL_ICONS) do
        table.insert(loadQueue_, path)
    end
    print("[ScreenTransition] Queued " .. #loadQueue_ .. " icons for gradual loading")
end

--- 每帧加载少量图片（在 Render 中调用）
---@return boolean allDone 是否全部加载完成
local function loadNextBatch(nvg)
    if imagesLoaded_ then return true end
    if #loadQueue_ == 0 then return true end

    local count = math.min(LOAD_PER_FRAME, #loadQueue_)
    for _ = 1, count do
        local path = table.remove(loadQueue_, 1)
        if path then
            local h = nvgCreateImage(nvg, path, 0)
            if h and h > 0 then
                imageHandles_[path] = h
            end
        end
    end

    if #loadQueue_ == 0 then
        imagesLoaded_ = true
        print("[ScreenTransition] All icons loaded (gradual)")
        return true
    end
    return false
end

--- Fisher-Yates shuffle
local function shuffle(t)
    for i = #t, 2, -1 do
        local j = math.random(1, i)
        t[i], t[j] = t[j], t[i]
    end
end

--- 生成随机图标布局（7~8 个，不重叠，±20度倾斜）
local function generateIconLayout(W, H)
    iconLayout_ = {}
    layoutW_ = W
    layoutH_ = H
    local totalIcons = math.random(7, 8)

    -- 乐器:技艺 随机分配，倾向均匀，极端比例最多 2:6
    -- 加权随机：中间（均匀）概率高，两端概率低
    local minInstr = 2
    local maxInstr = totalIcons - 2  -- 技艺也至少 2 个
    local mid = (minInstr + maxInstr) / 2
    local candidates = {}
    for n = minInstr, maxInstr do
        -- 离中心越远权重越低：中心权重 4，边缘权重 1
        local dist = math.abs(n - mid)
        local maxDist = (maxInstr - minInstr) / 2
        local weight = math.max(1, math.floor(4 - dist / math.max(maxDist, 1) * 3))
        for _ = 1, weight do
            table.insert(candidates, n)
        end
    end
    local instrumentCount = candidates[math.random(1, #candidates)]
    local skillCount = totalIcons - instrumentCount

    -- 随机挑选乐器图标
    local availInstr = {}
    for _, path in ipairs(INSTRUMENT_ICONS) do
        if imageHandles_[path] then
            table.insert(availInstr, path)
        end
    end
    shuffle(availInstr)

    -- 随机挑选技艺图标
    local availSkill = {}
    for _, path in ipairs(SKILL_ICONS) do
        if imageHandles_[path] then
            table.insert(availSkill, path)
        end
    end
    shuffle(availSkill)

    -- 收集选中的图标
    local selectedIcons = {}
    for i = 1, math.min(instrumentCount, #availInstr) do
        table.insert(selectedIcons, { path = availInstr[i], isInstrument = true })
    end
    for i = 1, math.min(skillCount, #availSkill) do
        table.insert(selectedIcons, { path = availSkill[i], isInstrument = false })
    end
    shuffle(selectedIcons)

    -- 图标尺寸：适中大小，铺满约 80% 区域但不会显得过大
    -- 每个图标约占屏幕面积 4%，视觉上作为花纹而非主体
    local baseSize = math.sqrt(W * H * 0.04)
    -- 限制在合理范围内
    local minDim = math.min(W, H)
    baseSize = math.min(baseSize, minDim * 0.22)
    baseSize = math.max(baseSize, 45)

    -- 边距 (留一些边)
    local margin = baseSize * 0.15

    -- 随机放置，确保不重叠
    local placed = {}
    for _, iconInfo in ipairs(selectedIcons) do
        local handle = imageHandles_[iconInfo.path]
        if handle then
            -- 每个图标大小略有随机 (±15%)
            local size = baseSize * (0.85 + math.random() * 0.30)
            local angle = (math.random() * 40 - 20) * math.pi / 180  -- ±20 度

            -- 尝试放置（最多 50 次避免死循环）
            local px, py
            local placed_ok = false
            for attempt = 1, 50 do
                px = margin + math.random() * (W - size - margin * 2)
                py = margin + math.random() * (H - size - margin * 2)

                -- 检查与已放置图标是否重叠
                -- 旋转 ±20° 后实际占用约扩大 1.15x，再留 10% 间隙
                local overlap = false
                for _, p in ipairs(placed) do
                    local cx1, cy1 = px + size / 2, py + size / 2
                    local cx2, cy2 = p.x + p.size / 2, p.y + p.size / 2
                    local dist = math.sqrt((cx1 - cx2) ^ 2 + (cy1 - cy2) ^ 2)
                    local minDist = (size + p.size) / 2 * 1.25
                    if dist < minDist then
                        overlap = true
                        break
                    end
                end
                if not overlap then
                    placed_ok = true
                    break
                end
            end

            if placed_ok then
                table.insert(placed, { x = px, y = py, size = size })
                table.insert(iconLayout_, {
                    handle = handle,
                    x = px,
                    y = py,
                    size = size,
                    angle = angle,
                    isInstrument = iconInfo.isInstrument,
                })
            end
        end
    end
    print("[ScreenTransition] Generated icon layout: " .. #iconLayout_ .. " icons")
end

--- 渲染图标花纹在黑幕上
local function renderIcons(nvg, alpha)
    if #iconLayout_ == 0 then return end
    local a = math.floor(alpha * 255)
    if a <= 0 then return end

    for _, icon in ipairs(iconLayout_) do
        nvgSave(nvg)
        -- 移到图标中心，旋转，再偏移回来绘制
        local cx = icon.x + icon.size / 2
        local cy = icon.y + icon.size / 2
        nvgTranslate(nvg, cx, cy)
        nvgRotate(nvg, icon.angle)

        local halfSize = icon.size / 2
        nvgBeginPath(nvg)
        nvgRect(nvg, -halfSize, -halfSize, icon.size, icon.size)

        if icon.isInstrument then
            -- 乐器图标是彩色 JPG，用 tinted 亮灰白色渲染
            local paint = nvgImagePatternTinted(nvg,
                -halfSize, -halfSize, icon.size, icon.size, 0, icon.handle,
                nvgRGBA(255, 255, 255, a))
            nvgFillPaint(nvg, paint)
        else
            -- 技艺图标是 PNG（透明背景），直接半透明渲染
            local paint = nvgImagePattern(nvg,
                -halfSize, -halfSize, icon.size, icon.size, 0, icon.handle,
                a / 255)
            nvgFillPaint(nvg, paint)
        end
        nvgFill(nvg)
        nvgRestore(nvg)
    end
end

-- ---------------------------------------------------------------------------
-- Easing
-- ---------------------------------------------------------------------------
local function easeInQuad(t)    return t * t end
local function easeOutCubic(t)  local u = 1 - t; return 1 - u * u * u end

--- Pick a random corner (1-4)
local function randomCorner()
    return math.random(1, 4)
end

-- ---------------------------------------------------------------------------
-- Public API
-- ---------------------------------------------------------------------------

--- Start a screen transition
---@param onMidpoint function  Called when screen is fully covered
---@param onComplete function|nil  Called when curtain fully opens
function ScreenTransition.Start(onMidpoint, onComplete)
    if state_ ~= "idle" then
        onMidpoint_ = onMidpoint
        onComplete_ = onComplete
        return
    end
    state_ = "closing"
    timer_ = 0
    coverAmount_ = 0
    closeCorner_ = randomCorner()
    openCorner_  = randomCorner()
    -- 避免开合同角
    if openCorner_ == closeCorner_ then
        openCorner_ = (closeCorner_ % 4) + 1
    end
    onMidpoint_ = onMidpoint
    onComplete_ = onComplete
    holdFrames_ = 0
    holdTimer_ = 0

    -- 每次过渡重新生成图标布局
    if imagesLoaded_ then
        local W = UI.GetWidth()
        local H = UI.GetHeight()
        if W > 0 and H > 0 then
            generateIconLayout(W, H)
        end
    else
        -- 图片还没加载（首次），延迟到 Render 中加载完再生成
        needsLayoutRegen_ = true
    end

    print("[ScreenTransition] Closing from corner " .. closeCorner_ .. ", will open from corner " .. openCorner_)
end

--- Is a transition currently active?
---@return boolean
function ScreenTransition.IsActive()
    return state_ ~= "idle"
end

-- ---------------------------------------------------------------------------
-- GlobalComponent: Update
-- ---------------------------------------------------------------------------
function ScreenTransition:Update(dt)
    if state_ == "idle" then return end

    if state_ == "closing" then
        timer_ = timer_ + dt
        local t = math.min(timer_ / CLOSE_DURATION, 1.0)
        coverAmount_ = easeInQuad(t)  -- 0 -> 1，缓起渐快
        if t >= 1.0 then
            coverAmount_ = 1.0
            state_ = "hold"
            holdFrames_ = 0
            holdTimer_ = 0
            holdPhase_ = "wait"
            print("[ScreenTransition] Closed, executing midpoint")
            if onMidpoint_ then
                local cb = onMidpoint_
                onMidpoint_ = nil
                cb()
            end
        end

    elseif state_ == "hold" then
        holdTimer_ = holdTimer_ + dt
        if holdTimer_ >= HOLD_DURATION then
            state_ = "opening"
            timer_ = 0
            print("[ScreenTransition] Opening from corner " .. openCorner_)
        end

    elseif state_ == "opening" then
        timer_ = timer_ + dt
        local t = math.min(timer_ / OPEN_DURATION, 1.0)
        coverAmount_ = 1.0 - easeOutCubic(t)  -- 1 -> 0，快起缓落
        if t >= 1.0 then
            coverAmount_ = 0
            state_ = "idle"
            print("[ScreenTransition] Complete")
            if onComplete_ then
                local cb = onComplete_
                onComplete_ = nil
                cb()
            end
        end
    end
end

-- ---------------------------------------------------------------------------
-- GlobalComponent: Render
-- ---------------------------------------------------------------------------

--- 绘制带羽化边缘的角落幕布
--- 用 NanoVG 线性渐变实现：从角落到对角方向，黑色渐变到透明
--- s=0: 无黑幕, s=1: 全屏黑幕
---@param nvg userdata
---@param W number
---@param H number
---@param corner number 1=TL 2=TR 3=BL 4=BR
---@param s number coverage 0..1
local function drawCornerCurtain(nvg, W, H, corner, s)
    if s <= 0.001 then return end

    -- 角落位置和对角方向
    local cx, cy, dx, dy
    if corner == 1 then     -- top-left -> bottom-right
        cx, cy, dx, dy = 0, 0, W, H
    elseif corner == 2 then -- top-right -> bottom-left
        cx, cy, dx, dy = W, 0, -W, H
    elseif corner == 3 then -- bottom-left -> top-right
        cx, cy, dx, dy = 0, H, W, -H
    elseif corner == 4 then -- bottom-right -> top-left
        cx, cy, dx, dy = W, H, -W, -H
    end

    local diag = math.sqrt(dx * dx + dy * dy)
    local ndx, ndy = dx / diag, dy / diag

    -- 边缘位置沿对角线方向，1.15x 保证 s=1 时完全覆盖屏幕
    local edgePos = s * diag * 1.15

    -- 渐变: 从 (edgePos - FEATHER) 处纯黑，到 edgePos 处全透明
    local solidEnd = math.max(0, edgePos - FEATHER)
    local x1 = cx + ndx * solidEnd
    local y1 = cy + ndy * solidEnd
    local x2 = cx + ndx * edgePos
    local y2 = cy + ndy * edgePos

    local paint = nvgLinearGradient(nvg, x1, y1, x2, y2,
        nvgRGBA(0, 0, 0, 255), nvgRGBA(0, 0, 0, 0))

    nvgBeginPath(nvg)
    nvgRect(nvg, 0, 0, W, H)
    nvgFillPaint(nvg, paint)
    nvgFill(nvg)

    -- 图标花纹只在黑幕覆盖较多时显示（s > 0.3），随覆盖量渐入
    local iconAlpha = math.max(0, (s - 0.3) / 0.7) * 0.90
    if iconAlpha > 0 then
        -- 裁切到黑幕已覆盖的纯黑区域，避免图标画到羽化边缘外
        nvgSave(nvg)
        -- 用对角线上的 solidEnd 位置做裁切
        -- 简化：根据角落确定裁切矩形
        local clipX, clipY, clipW, clipH
        if corner == 1 then
            clipX, clipY = 0, 0
            clipW = math.min(W, cx + ndx * solidEnd)
            clipH = math.min(H, cy + ndy * solidEnd)
        elseif corner == 2 then
            local rightEdge = cx + ndx * solidEnd
            clipX = math.max(0, rightEdge)
            clipY = 0
            clipW = W - clipX
            clipH = math.min(H, cy + ndy * solidEnd)
        elseif corner == 3 then
            local bottomEdge = cy + ndy * solidEnd
            clipX = 0
            clipY = math.max(0, bottomEdge)
            clipW = math.min(W, cx + ndx * solidEnd)
            clipH = H - clipY
        elseif corner == 4 then
            local rightEdge = cx + ndx * solidEnd
            local bottomEdge = cy + ndy * solidEnd
            clipX = math.max(0, rightEdge)
            clipY = math.max(0, bottomEdge)
            clipW = W - clipX
            clipH = H - clipY
        end
        -- 保证裁切区有效
        if clipW > 10 and clipH > 10 and layoutW_ > 0 and layoutH_ > 0 then
            nvgIntersectScissor(nvg, clipX, clipY, clipW, clipH)
            -- 图标布局按 layoutW_/layoutH_ 生成，当前空间可能不同，scale 补偿
            nvgSave(nvg)
            nvgScale(nvg, W / layoutW_, H / layoutH_)
            renderIcons(nvg, iconAlpha)
            nvgRestore(nvg)
        end
        nvgRestore(nvg)
    end
end

function ScreenTransition:Render(nvg)
    -- 渐进式预加载图片（每帧加载少量，避免首帧批量加载导致GL状态异常/视野跳变）
    if not imagesLoaded_ then
        initLoadQueue()
        local allDone = loadNextBatch(nvg)
        -- 全部加载完后，若有延迟布局则生成
        if allDone and needsLayoutRegen_ then
            needsLayoutRegen_ = false
            local W = UI.GetWidth()
            local H = UI.GetHeight()
            if W > 0 and H > 0 then
                generateIconLayout(W, H)
            end
        end
    elseif needsLayoutRegen_ then
        needsLayoutRegen_ = false
        local W = UI.GetWidth()
        local H = UI.GetHeight()
        if W > 0 and H > 0 then
            generateIconLayout(W, H)
        end
    end

    if state_ == "idle" then return end

    local W = UI.GetWidth()
    local H = UI.GetHeight()

    nvgSave(nvg)

    if state_ == "closing" then
        drawCornerCurtain(nvg, W, H, closeCorner_, coverAmount_)
    elseif state_ == "hold" then
        nvgBeginPath(nvg)
        nvgRect(nvg, 0, 0, W, H)
        nvgFillColor(nvg, nvgRGBA(0, 0, 0, 255))
        nvgFill(nvg)
        -- 图标布局可能在旧坐标空间生成（切屏前后 UI 尺寸不同）
        -- 用 scale 变换补偿，让图标在视觉上保持同一位置，无跳变
        if layoutW_ > 0 and layoutH_ > 0 and #iconLayout_ > 0 then
            nvgSave(nvg)
            nvgScale(nvg, W / layoutW_, H / layoutH_)
            renderIcons(nvg, 0.90)
            nvgRestore(nvg)
        end
    elseif state_ == "opening" then
        drawCornerCurtain(nvg, W, H, openCorner_, coverAmount_)
    end

    nvgRestore(nvg)
end

-- ---------------------------------------------------------------------------
-- Init
-- ---------------------------------------------------------------------------
function ScreenTransition.Init()
    UI.RegisterGlobalComponent("ScreenTransition", ScreenTransition)
    print("[ScreenTransition] Registered as GlobalComponent")
end

return ScreenTransition
