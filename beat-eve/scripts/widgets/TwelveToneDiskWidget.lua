-- ============================================================================
-- TwelveToneDiskWidget - 十二律盘入场动画 (NanoVG Global Overlay)
--
-- 战斗开始时播放的仪式感动画:
--   十二律盘旋转展开 → 技艺图标飞入嵌合 → 减速展示 → 加速甩出 → 盘消条现
-- 使用双层旋转（外环 + 内核）模拟星盘/浑仪视觉
--
-- 用法:
--   local Disk = require("widgets.TwelveToneDiskWidget")
--   Disk.Show(playerSkills, enemySkills, {
--       onComplete = function() ... end,
--       centerX = judgeX,  -- 判定线中心X
--       centerY = trackCY, -- 律动条中心Y
--   })
-- ============================================================================

local GT = require("core.GameTheme")
local Settings = require("core.Settings")
local SkillData = require("data.SkillData")
local InstrumentData = require("data.InstrumentData")

-- ===== 品阶颜色（用于盘面图标边框） =====
local TIER_BORDER_COLORS = {}
for tier, c in pairs(SkillData.TIER_COLOR) do TIER_BORDER_COLORS[tier] = c end
for tier, c in pairs(InstrumentData.TIER_COLOR) do TIER_BORDER_COLORS[tier] = c end
-- keynote 使用金色
TIER_BORDER_COLORS["keynote"] = { 255, 215, 0, 255 }
-- 默认色（灰）
local DEFAULT_BORDER_COLOR = { 180, 180, 180, 255 }
-- 品阶发光强度
local TIER_GLOW = {
    keynote  = 0.8,
    expert   = 0.5,  advanced = 0.3,
    legendary = 0.8, custom   = 0.5,  tuned = 0.3,
}

local TwelveToneDiskWidget = {}

-- ===== 纹理路径（从 Settings 动态读取） =====
local function getRingImg() return Settings.GetDiskRing() end
local function getCoreImg() return Settings.GetDiskCore() end

-- ===== 阶段时间点 (秒) =====
local P1 = 0.5     -- 盘现结束
local P2 = 1.6     -- 飞入嵌合结束
local P3 = 2.4     -- 张力展示结束
local P4 = 3.6     -- 甩出分发结束
local P5 = 4.0     -- 动画结束

-- ===== 角速度 (rad/s) =====
local SPIN_FAST  = math.pi * 3.5
local SPIN_SLOW  = math.pi * 0.3
local SPIN_FLING = math.pi * 6

-- ===== 飞行参数 =====
local FLY_IN_DURATION  = 0.28   -- 单个图标飞入耗时
local FLY_OUT_DURATION = 0.32   -- 单个图标飞出耗时
local ICON_FLASH_LIFE  = 0.15   -- 嵌入闪光持续时间

-- ============================================================================
-- 缓动函数
-- ============================================================================

local function easeOutBack(t)
    local s = 1.70158
    t = t - 1
    return t * t * ((s + 1) * t + s) + 1
end

local function easeOutCubic(t)
    t = t - 1
    return t * t * t + 1
end

local function easeInCubic(t)
    return t * t * t
end

local function easeInQuad(t)
    return t * t
end

local function lerp(a, b, t)
    return a + (b - a) * math.max(0, math.min(1, t))
end

-- ============================================================================
-- 模块级缓存（跨 Show/Hide 复用）
-- ============================================================================

local imgCache_ = {}  -- { [path] = nvgHandle }

---@param nvg userdata
---@param path string
---@return integer handle
local function getImage(nvg, path)
    if not path or #path == 0 then return 0 end
    if imgCache_[path] then return imgCache_[path] end
    local h = nvgCreateImage(nvg, path, 0)
    if h and h > 0 then
        imgCache_[path] = h
    end
    return h or 0
end

-- ============================================================================
-- 动画状态
-- ============================================================================

local state_ = {
    active       = false,
    paused       = false,    -- 暂停标记（打开乐录/设置时暂停）
    timer        = 0,
    -- 盘
    ringAngle    = 0,      -- 外环当前角度 (rad)
    coreAngle    = 0,      -- 内核当前角度 (rad)
    diskScale    = 0,      -- 盘缩放 (0→1→0)
    diskAlpha    = 0,      -- 盘透明度 (0→1→0)
    -- 屏幕
    screenW      = 0,
    screenH      = 0,
    centerX      = 0,
    centerY      = 0,
    -- 尺寸（动态计算）
    diskSize     = 0,
    coreSize     = 0,
    orbitR       = 0,
    iconSize     = 0,
    -- 图标列表
    icons        = {},     -- { path, orbitAngle, phase, ... }
    -- 嵌入闪光
    flashes      = {},     -- { x, y, life, maxLife }
    -- 回调
    onComplete   = nil,
    completeFired = false,
    -- 注册标记
    registered   = false,
}

-- ============================================================================
-- 构建图标列表（基调优先、敌我交替）
-- ============================================================================

---@param playerSkills table[] { id, name, tier, icon, stack, ... }
---@param enemySkills  table[] { id, name, tier, icon, stack, ... }
---@return table[] ordered  { skill, side, isKeynote }
local function buildIconList(playerSkills, enemySkills)
    -- 按 stack 展开：stack=3 → 3 个图标条目（与 BattleLoadoutIcons 索引对齐）
    local function expandStack(skills, side)
        local key, norm = {}, {}
        for _, s in ipairs(skills or {}) do
            local count = s.stack or 1
            local isKN = s.keynote == true or s.tier == "keynote"
            local target = isKN and key or norm
            for _ = 1, count do
                target[#target + 1] = { skill = s, side = side, isKeynote = isKN }
            end
        end
        return key, norm
    end

    local pKey, pNorm = expandStack(playerSkills, "player")
    local eKey, eNorm = expandStack(enemySkills, "enemy")

    -- 交替合并: 基调先, 普通后
    local ordered = {}
    local function interleave(a, b)
        local ai, bi = 1, 1
        while ai <= #a or bi <= #b do
            if ai <= #a then ordered[#ordered + 1] = a[ai]; ai = ai + 1 end
            if bi <= #b then ordered[#ordered + 1] = b[bi]; bi = bi + 1 end
        end
    end
    interleave(pKey, eKey)
    interleave(pNorm, eNorm)
    return ordered
end

-- ============================================================================
-- Show / Hide / IsActive / Pause / Resume
-- ============================================================================

---@param playerSkills table[] 我方激活技艺 (GameRun.GetActiveSkills() 格式)
---@param enemySkills  table[] 敌方激活技艺 (enemyLoadout.skills 格式)
---@param opts? { onComplete?: function, centerX?: number, centerY?: number }
function TwelveToneDiskWidget.Show(playerSkills, enemySkills, opts)
    opts = opts or {}
    -- 屏幕尺寸
    local dpr = graphics:GetDPR()
    local sw = graphics:GetWidth() / dpr
    local sh = graphics:GetHeight() / dpr

    -- 圆盘中心：优先使用外部传入的判定线中心，否则用屏幕中心
    local cx = opts.centerX or (sw / 2)
    local cy = opts.centerY or (sh / 2)

    -- 响应式尺寸（增大律盘以增强仪式感）
    local isMobile = Settings.IsSmallScreen()
    local diskSize = isMobile
        and math.floor(math.min(sh * 0.65, sw * 0.45, 520))
        or  math.floor(math.min(sh * 0.55, sw * 0.40, 520))
    local coreSize = math.floor(diskSize * 0.5)
    local orbitR   = math.floor(diskSize * 0.36)
    local iconSize = math.max(24, math.floor(diskSize * 0.13))

    -- 重置状态
    state_.active       = true
    state_.paused       = false
    state_.timer        = 0
    state_.ringAngle    = 0
    state_.coreAngle    = 0
    state_.diskScale    = 0
    state_.diskAlpha    = 0
    state_.screenW      = sw
    state_.screenH      = sh
    state_.centerX      = cx
    state_.centerY      = cy
    state_.diskSize     = diskSize
    state_.coreSize     = coreSize
    state_.orbitR       = orbitR
    state_.iconSize     = iconSize
    state_.onComplete          = opts.onComplete
    state_.onIconArrived       = opts.onIconArrived       -- 可选：玩家图标到达目标时回调 (playerIndex)
    state_.onEnemyIconArrived  = opts.onEnemyIconArrived  -- 可选：敌方图标到达目标时回调 (enemyIndex)
    state_.getPlayerTargetFn   = opts.getPlayerTargetFn    -- 可选：懒获取玩家图标位置 fn(index) → x,y
    state_.getEnemyTargetFn    = opts.getEnemyTargetFn     -- 可选：懒获取敌方图标位置 fn(index) → x,y
    state_.completeFired  = false
    state_.flashes        = {}
    state_.getCenterFn    = opts.getCenterFn  -- 可选：每帧动态获取中心坐标的回调

    -- 构建图标列表
    local ordered = buildIconList(playerSkills, enemySkills)
    local total = #ordered

    -- 计算飞入/飞出延迟
    local flyInWindow  = (P2 - P1) - FLY_IN_DURATION
    local flyOutWindow = (P4 - P3) - FLY_OUT_DURATION
    local inStep  = total > 1 and (flyInWindow / (total - 1)) or 0
    local outStep = total > 1 and (flyOutWindow / (total - 1)) or 0

    -- 飞出目标位置：通过回调在飞出启动时懒获取，保证 UI 布局已完成
    -- 后备硬编码位置（仅当回调不可用时使用），存入 state_ 供 Update 阶段 4/5 访问
    state_.fallbackLoadoutX = sw * 0.11
    state_.fallbackLoadoutY = sh * 0.02
    state_.fallbackIconSize = 32
    state_.fallbackIconGap  = 4
    state_.fallbackEnemyX   = sw * 0.75
    state_.fallbackEnemyY   = sh * 0.02

    local pIdx, eIdx = 0, 0
    -- 同技艺 stack 组映射：skillId → { loadout 索引列表 }，用于到达时批量 Reveal
    local playerStackGroups = {}  -- [skillId] = { idx1, idx2, ... }
    local enemyStackGroups  = {}

    state_.icons = {}
    for i, entry in ipairs(ordered) do
        local angle = (i - 1) / math.max(total, 1) * math.pi * 2

        -- 飞入起点：我方左上 / 敌方右下
        local sx, sy
        if entry.side == "player" then
            sx, sy = -40, -40
        else
            sx, sy = sw + 40, sh + 40
        end

        -- 飞出目标：延迟到飞出启动时通过回调获取，此处仅记录索引
        local skillId = entry.skill.id or entry.skill.name
        if entry.side == "player" then
            pIdx = pIdx + 1
            if not playerStackGroups[skillId] then playerStackGroups[skillId] = {} end
            table.insert(playerStackGroups[skillId], pIdx)
        else
            eIdx = eIdx + 1
            if not enemyStackGroups[skillId] then enemyStackGroups[skillId] = {} end
            table.insert(enemyStackGroups[skillId], eIdx)
        end

        state_.icons[i] = {
            path       = entry.skill.icon or "",
            name       = entry.skill.name or "",
            tier       = entry.skill.tier or "common",
            skillId    = skillId,
            orbitAngle = angle,
            side       = entry.side,
            isKeynote  = entry.isKeynote,
            playerIndex = entry.side == "player" and pIdx or nil,  -- 玩家技艺在 loadout 中的索引 (1-based)
            enemyIndex  = entry.side == "enemy"  and eIdx or nil,  -- 敌方技艺在 loadout 中的索引 (1-based)
            -- 飞入
            startX     = sx,
            startY     = sy,
            flyInDelay = (i - 1) * inStep,
            -- 飞出（目标位置在飞出启动时通过回调懒获取）
            targetX    = nil,
            targetY    = nil,
            flyOutDelay = (i - 1) * outStep,
            flyOutStart = 0,
            -- 当前
            currentX   = sx,
            currentY   = sy,
            alpha      = 0,
            scale      = 1,
            phase      = "waiting",  -- waiting → flying → orbiting → flinging → arrived → done
        }
    end

    state_.playerStackGroups  = playerStackGroups
    state_.enemyStackGroups   = enemyStackGroups
    state_.revealedGroups     = {}  -- 已批量 Reveal 的 skillId 集合，防重复

    print(string.format("[TwelveToneDisk] Show: %d player + %d enemy = %d icons (stack-expanded), disk=%dpx, center=(%.0f,%.0f)",
        pIdx, eIdx, total, diskSize, cx, cy))
end

--- 图标到达时批量 Reveal 同技艺的所有 stack 图标
--- 第一个到达的图标触发整组 Reveal，后续同组图标不再重复
local function batchRevealOnArrived(icon)
    local sid = icon.skillId
    if not sid then return end
    local groupKey = icon.side .. ":" .. tostring(sid)
    if state_.revealedGroups[groupKey] then return end  -- 已处理
    state_.revealedGroups[groupKey] = true

    if icon.side == "player" and state_.onIconArrived then
        local indices = state_.playerStackGroups[sid]
        if indices then
            for _, idx in ipairs(indices) do
                state_.onIconArrived(idx)
            end
        end
    elseif icon.side == "enemy" and state_.onEnemyIconArrived then
        local indices = state_.enemyStackGroups[sid]
        if indices then
            for _, idx in ipairs(indices) do
                state_.onEnemyIconArrived(idx)
            end
        end
    end
end

function TwelveToneDiskWidget.Hide()
    state_.active = false
    state_.paused = false
    state_.icons = {}
    state_.flashes = {}
end

function TwelveToneDiskWidget.IsActive()
    return state_.active
end

--- 暂停动画（打开乐录/设置/导航时调用）
function TwelveToneDiskWidget.Pause()
    state_.paused = true
end

--- 恢复动画
function TwelveToneDiskWidget.Resume()
    state_.paused = false
end

--- 是否暂停中
function TwelveToneDiskWidget.IsPaused()
    return state_.paused
end

-- ============================================================================
-- Update - 5 阶段状态机
-- ============================================================================

function TwelveToneDiskWidget:Update(dt)
    if not state_.active then return end
    if state_.paused then return end  -- 暂停时不更新

    state_.timer = state_.timer + dt
    local t = state_.timer

    -- 每帧动态更新中心坐标（适应窗口缩放）
    if state_.getCenterFn then
        local ncx, ncy = state_.getCenterFn()
        if ncx and ncy and ncx ~= 0 and ncy ~= 0 then
            state_.centerX = ncx
            state_.centerY = ncy
        end
    end

    local cx = state_.centerX
    local cy = state_.centerY
    local orbitR = state_.orbitR

    -- ── 更新闪光粒子 ──
    local fi = 1
    while fi <= #state_.flashes do
        local f = state_.flashes[fi]
        f.life = f.life - dt
        if f.life <= 0 then
            table.remove(state_.flashes, fi)
        else
            fi = fi + 1
        end
    end

    -- ── 阶段 1: 盘现 (0 → P1) ──
    if t < P1 then
        local p = t / P1
        state_.diskScale = easeOutBack(p)
        state_.diskAlpha = math.min(1, p * 2.5)
        state_.ringAngle = state_.ringAngle + SPIN_FAST * dt
        state_.coreAngle = state_.coreAngle - SPIN_FAST * 0.6 * dt  -- 反转慢速
        return
    end

    -- ── 阶段 2: 飞入嵌合 (P1 → P2) ──
    if t < P2 then
        local p2 = (t - P1) / (P2 - P1)
        -- 盘：快转逐渐减速
        local spinRate = lerp(SPIN_FAST, SPIN_SLOW * 2, p2)
        state_.ringAngle = state_.ringAngle + spinRate * dt
        state_.coreAngle = state_.coreAngle - spinRate * 0.6 * dt
        state_.diskScale = 1
        state_.diskAlpha = 1

        -- 图标飞入
        local phaseLocalT = t - P1
        for _, icon in ipairs(state_.icons) do
            local elapsed = phaseLocalT - icon.flyInDelay
            if elapsed > 0 and icon.phase == "waiting" then
                icon.phase = "flying"
            end
            if icon.phase == "flying" then
                local fp = math.min(1, elapsed / FLY_IN_DURATION)
                local ep = easeOutCubic(fp)
                -- 目标：盘上轨道位置（跟随盘旋转）
                local worldAngle = icon.orbitAngle + state_.ringAngle
                local tx = cx + math.cos(worldAngle) * orbitR
                local ty = cy + math.sin(worldAngle) * orbitR
                icon.currentX = lerp(icon.startX, tx, ep)
                icon.currentY = lerp(icon.startY, ty, ep)
                icon.alpha = ep
                if fp >= 1 then
                    icon.phase = "orbiting"
                    -- 嵌入闪光
                    state_.flashes[#state_.flashes + 1] = {
                        x = icon.currentX, y = icon.currentY,
                        life = ICON_FLASH_LIFE, maxLife = ICON_FLASH_LIFE,
                    }
                end
            end
            if icon.phase == "orbiting" then
                local worldAngle = icon.orbitAngle + state_.ringAngle
                icon.currentX = cx + math.cos(worldAngle) * orbitR
                icon.currentY = cy + math.sin(worldAngle) * orbitR
                icon.alpha = 1
            end
        end
        return
    end

    -- ── 阶段 3: 张力展示 (P2 → P3) ──
    if t < P3 then
        local p3 = (t - P2) / (P3 - P2)
        state_.ringAngle = state_.ringAngle + SPIN_SLOW * dt
        state_.coreAngle = state_.coreAngle - SPIN_SLOW * 0.6 * dt
        -- 微小呼吸脉动
        state_.diskScale = 1 + math.sin(p3 * math.pi) * 0.02

        -- 所有未完成图标强制进入轨道
        for _, icon in ipairs(state_.icons) do
            if icon.phase ~= "done" and icon.phase ~= "arrived" then
                icon.phase = "orbiting"
                local worldAngle = icon.orbitAngle + state_.ringAngle
                icon.currentX = cx + math.cos(worldAngle) * orbitR
                icon.currentY = cy + math.sin(worldAngle) * orbitR
                icon.alpha = 1
            end
        end
        return
    end

    -- ── 阶段 4: 甩出分发 (P3 → P4) ──
    if t < P4 then
        local p4 = (t - P3) / (P4 - P3)
        -- 盘加速旋转
        local spinRate = lerp(SPIN_SLOW, SPIN_FLING, easeInQuad(p4))
        state_.ringAngle = state_.ringAngle + spinRate * dt
        state_.coreAngle = state_.coreAngle - spinRate * 0.6 * dt
        state_.diskScale = 1

        local phaseLocalT = t - P3
        for _, icon in ipairs(state_.icons) do
            -- 启动飞出：懒获取目标位置
            if icon.phase == "orbiting" and phaseLocalT >= icon.flyOutDelay then
                icon.phase = "flinging"
                icon.flyOutStart = t
                icon.flingStartX = icon.currentX
                icon.flingStartY = icon.currentY
                -- 通过回调获取真实 UI 位置，fallback 到估算位置
                if icon.side == "player" then
                    local idx = icon.playerIndex or 1
                    if state_.getPlayerTargetFn then
                        local rx, ry = state_.getPlayerTargetFn(idx)
                        if rx and ry then icon.targetX, icon.targetY = rx, ry end
                    end
                    if not icon.targetX then
                        local lx, ly = state_.fallbackLoadoutX, state_.fallbackLoadoutY
                        local isz, igp = state_.fallbackIconSize, state_.fallbackIconGap
                        icon.targetX = lx + (idx - 1) * (isz + igp) + isz / 2
                        icon.targetY = ly + isz / 2
                    end
                else
                    local idx = icon.enemyIndex or 1
                    if state_.getEnemyTargetFn then
                        local rx, ry = state_.getEnemyTargetFn(idx)
                        if rx and ry then icon.targetX, icon.targetY = rx, ry end
                    end
                    if not icon.targetX then
                        local ex, ey = state_.fallbackEnemyX, state_.fallbackEnemyY
                        local isz, igp = state_.fallbackIconSize, state_.fallbackIconGap
                        icon.targetX = ex + (idx - 1) * (isz + igp) + isz / 2
                        icon.targetY = ey + isz / 2
                    end
                end
            end
            -- 仍在轨道
            if icon.phase == "orbiting" then
                local worldAngle = icon.orbitAngle + state_.ringAngle
                icon.currentX = cx + math.cos(worldAngle) * orbitR
                icon.currentY = cy + math.sin(worldAngle) * orbitR
            end
            -- 飞出中（七星归位 — 飞到目标位置）
            if icon.phase == "flinging" then
                local fp = math.min(1, (t - icon.flyOutStart) / FLY_OUT_DURATION)
                local ep = easeOutCubic(fp)
                icon.currentX = lerp(icon.flingStartX, icon.targetX, ep)
                icon.currentY = lerp(icon.flingStartY, icon.targetY, ep)
                -- 玩家/敌方：飞到位后缩小到 loadout 图标大小
                icon.alpha = 1
                icon.scale = lerp(1, 0.6, ep)
                if fp >= 1 then
                    icon.phase = "arrived"
                    -- 批量 Reveal 同技艺所有 stack 图标
                    batchRevealOnArrived(icon)
                end
            end
        end
        return
    end

    -- ── 阶段 5: 盘消条现 (P4 → P5) ──
    if t < P5 then
        local p5 = (t - P4) / (P5 - P4)
        state_.diskScale = lerp(1, 0, easeInCubic(p5))
        state_.diskAlpha = lerp(1, 0, p5)
        state_.ringAngle = state_.ringAngle + SPIN_FLING * dt
        state_.coreAngle = state_.coreAngle - SPIN_FLING * 0.6 * dt

        -- 残余飞行图标继续
        for _, icon in ipairs(state_.icons) do
            if icon.phase == "flinging" then
                local fp = math.min(1, (t - icon.flyOutStart) / FLY_OUT_DURATION)
                local ep = easeOutCubic(fp)
                icon.currentX = lerp(icon.flingStartX, icon.targetX, ep)
                icon.currentY = lerp(icon.flingStartY, icon.targetY, ep)
                icon.alpha = 1
                icon.scale = lerp(1, 0.6, ep)
                if fp >= 1 then
                    icon.phase = "arrived"
                    batchRevealOnArrived(icon)
                end
            end
            -- arrived 图标：短暂保持后快速淡出（NanoVG 层淡出，UI 层已接管显示）
            if icon.phase == "arrived" then
                icon.alpha = lerp(1, 0, p5)
                if p5 >= 1 then icon.phase = "done" end
            end
        end
        return
    end

    -- ── 动画完成 ──
    if not state_.completeFired then
        state_.completeFired = true
        state_.active = false
        print("[TwelveToneDisk] Animation complete")
        if state_.onComplete then
            state_.onComplete()
        end
    end
end

-- ============================================================================
-- Render - NanoVG 绘制
-- ============================================================================

function TwelveToneDiskWidget:Render(nvg)
    if not state_.active then return end
    -- 暂停时不渲染（避免动画层级越过模态窗口）
    if state_.paused then return end

    local cx = state_.centerX
    local cy = state_.centerY
    local diskSize = state_.diskSize
    local coreSize = state_.coreSize
    local halfDisk = diskSize / 2
    local halfCore = coreSize / 2
    local iconSize = state_.iconSize
    local halfIcon = iconSize / 2
    local dAlpha = state_.diskAlpha
    local dScale = state_.diskScale

    -- ── 绘制盘 ──
    if dScale > 0.01 and dAlpha > 0.01 then
        -- 背景光晕
        nvgSave(nvg)
        nvgTranslate(nvg, cx, cy)
        local glowR = halfDisk * dScale * 1.4
        local innerR = halfDisk * dScale * 0.3
        local ga = math.floor(dAlpha * 50)
        local glowPaint = nvgRadialGradient(nvg, 0, 0, innerR, glowR,
            nvgRGBA(GT.accent[1], GT.accent[2], GT.accent[3], ga),
            nvgRGBA(GT.accent[1], GT.accent[2], GT.accent[3], 0))
        nvgBeginPath(nvg)
        nvgCircle(nvg, 0, 0, glowR)
        nvgFillPaint(nvg, glowPaint)
        nvgFill(nvg)
        nvgRestore(nvg)

        -- 外环
        local ringHandle = getImage(nvg, getRingImg())
        if ringHandle > 0 then
            nvgSave(nvg)
            nvgTranslate(nvg, cx, cy)
            nvgRotate(nvg, state_.ringAngle)
            nvgScale(nvg, dScale, dScale)
            local paint = nvgImagePattern(nvg,
                -halfDisk, -halfDisk, diskSize, diskSize,
                0, ringHandle, dAlpha)
            nvgBeginPath(nvg)
            nvgCircle(nvg, 0, 0, halfDisk)
            nvgFillPaint(nvg, paint)
            nvgFill(nvg)
            nvgRestore(nvg)
        end

        -- 内核（反向慢旋转）
        local coreHandle = getImage(nvg, getCoreImg())
        if coreHandle > 0 then
            nvgSave(nvg)
            nvgTranslate(nvg, cx, cy)
            nvgRotate(nvg, state_.coreAngle)
            nvgScale(nvg, dScale, dScale)
            local paint = nvgImagePattern(nvg,
                -halfCore, -halfCore, coreSize, coreSize,
                0, coreHandle, dAlpha)
            nvgBeginPath(nvg)
            nvgCircle(nvg, 0, 0, halfCore)
            nvgFillPaint(nvg, paint)
            nvgFill(nvg)
            nvgRestore(nvg)
        end
    end

    -- ── 绘制图标（品阶花纹边框） ──
    local borderPad = 3
    local totalIcon = iconSize + borderPad * 2
    local halfTotal = totalIcon / 2
    for _, icon in ipairs(state_.icons) do
        if icon.phase ~= "waiting" and icon.phase ~= "done" and icon.alpha > 0.01 then
            local h = getImage(nvg, icon.path)
            nvgSave(nvg)
            nvgTranslate(nvg, icon.currentX, icon.currentY)
            if icon.scale ~= 1 then
                nvgScale(nvg, icon.scale, icon.scale)
            end

            -- 品阶颜色
            local tc = TIER_BORDER_COLORS[icon.tier] or DEFAULT_BORDER_COLOR
            local tr, tg, tb = tc[1], tc[2], tc[3]
            local glowStr = TIER_GLOW[icon.tier] or 0
            local a = icon.alpha

            -- 外发光（高品阶才有）
            if glowStr > 0 then
                local glowR = halfTotal + 4
                local glowA = math.floor(a * glowStr * 100)
                local outerPaint = nvgRadialGradient(nvg, 0, 0, halfTotal - 2, glowR + 2,
                    nvgRGBA(tr, tg, tb, glowA), nvgRGBA(tr, tg, tb, 0))
                nvgBeginPath(nvg)
                nvgRoundedRect(nvg, -glowR, -glowR, glowR * 2, glowR * 2, 8)
                nvgFillPaint(nvg, outerPaint)
                nvgFill(nvg)
            end

            -- 边框底色（深色底 + 品阶色渐变）
            nvgBeginPath(nvg)
            nvgRoundedRect(nvg, -halfTotal, -halfTotal, totalIcon, totalIcon, 6)
            nvgFillColor(nvg, nvgRGBA(30, 20, 50, math.floor(a * 200)))
            nvgFill(nvg)
            -- 品阶色描边（替代统一金色）
            nvgStrokeWidth(nvg, 1.5)
            nvgStrokeColor(nvg, nvgRGBA(tr, tg, tb, math.floor(a * 200)))
            nvgStroke(nvg)

            -- keynote 额外加第二层金色内描边（双线花纹感）
            if icon.isKeynote then
                nvgBeginPath(nvg)
                nvgRoundedRect(nvg, -halfTotal + 1.5, -halfTotal + 1.5,
                    totalIcon - 3, totalIcon - 3, 5)
                nvgStrokeWidth(nvg, 0.8)
                nvgStrokeColor(nvg, nvgRGBA(255, 240, 180, math.floor(a * 140)))
                nvgStroke(nvg)
            end

            -- 品阶角标装饰（四角小三角，高品阶/keynote）
            if glowStr >= 0.5 then
                local cornerSize = 4
                local cAlpha = math.floor(a * 180)
                nvgFillColor(nvg, nvgRGBA(tr, tg, tb, cAlpha))
                -- 左上角
                nvgBeginPath(nvg)
                nvgMoveTo(nvg, -halfTotal, -halfTotal)
                nvgLineTo(nvg, -halfTotal + cornerSize, -halfTotal)
                nvgLineTo(nvg, -halfTotal, -halfTotal + cornerSize)
                nvgClosePath(nvg)
                nvgFill(nvg)
                -- 右上角
                nvgBeginPath(nvg)
                nvgMoveTo(nvg, halfTotal, -halfTotal)
                nvgLineTo(nvg, halfTotal - cornerSize, -halfTotal)
                nvgLineTo(nvg, halfTotal, -halfTotal + cornerSize)
                nvgClosePath(nvg)
                nvgFill(nvg)
                -- 左下角
                nvgBeginPath(nvg)
                nvgMoveTo(nvg, -halfTotal, halfTotal)
                nvgLineTo(nvg, -halfTotal + cornerSize, halfTotal)
                nvgLineTo(nvg, -halfTotal, halfTotal - cornerSize)
                nvgClosePath(nvg)
                nvgFill(nvg)
                -- 右下角
                nvgBeginPath(nvg)
                nvgMoveTo(nvg, halfTotal, halfTotal)
                nvgLineTo(nvg, halfTotal - cornerSize, halfTotal)
                nvgLineTo(nvg, halfTotal, halfTotal - cornerSize)
                nvgClosePath(nvg)
                nvgFill(nvg)
            end

            if h > 0 then
                -- 图标图片
                local paint = nvgImagePattern(nvg,
                    -halfIcon, -halfIcon, iconSize, iconSize,
                    0, h, a)
                nvgBeginPath(nvg)
                nvgRoundedRect(nvg, -halfIcon, -halfIcon, iconSize, iconSize, 4)
                nvgFillPaint(nvg, paint)
                nvgFill(nvg)
            else
                -- 无图片时绘制占位圆
                nvgBeginPath(nvg)
                nvgCircle(nvg, 0, 0, halfIcon * 0.8)
                nvgFillColor(nvg, nvgRGBA(
                    GT.accent[1], GT.accent[2], GT.accent[3],
                    math.floor(a * 180)))
                nvgFill(nvg)
            end
            nvgRestore(nvg)
        end
    end

    -- ── 绘制嵌入闪光 ──
    for _, flash in ipairs(state_.flashes) do
        local progress = 1 - (flash.life / flash.maxLife)
        local radius = lerp(4, 20, progress)
        local alpha = lerp(200, 0, progress)
        nvgBeginPath(nvg)
        nvgCircle(nvg, flash.x, flash.y, radius)
        nvgFillColor(nvg, nvgRGBA(255, 255, 255, math.floor(alpha)))
        nvgFill(nvg)
    end
end

-- ============================================================================
-- HitTest - 动画期间不拦截交互
-- ============================================================================

function TwelveToneDiskWidget:HitTest(x, y)
    return false
end

-- ============================================================================
-- 注册为全局组件（懒加载 UI 模块）
-- ============================================================================

local UI_ = nil
local function getUI()
    if not UI_ then UI_ = require("urhox-libs/UI") end
    return UI_
end

if not state_.registered then
    state_.registered = true
    getUI().RegisterGlobalComponent("TwelveToneDisk", TwelveToneDiskWidget)
end

return TwelveToneDiskWidget
