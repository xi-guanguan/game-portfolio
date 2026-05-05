-- ============================================================================
-- Tutorial.lua — 新手引导系统
-- 前3波嵌入式引导提示，首次游玩时触发
-- 通过 NanoVG 绘制指引箭头 + 提示面板，不侵入其他模块
-- ============================================================================

local UI  = require("urhox-libs/UI")
local RC  = require("rendering.RenderConfig")
local MA  = require("rendering.MechanismAdapter")
local CMR = require("rendering.CrossMapRenderer")

local Tutorial = {}

-- ============================================================================
-- 引导步骤定义
-- ============================================================================

--- 步骤 ID 枚举
local STEP = {
    -- Wave 1
    W1_DEPLOY_INTRO     = "w1_deploy_intro",      -- "你的兵种已就位！点击地图任意位置开始"
    W1_BATTLE_WATCH     = "w1_battle_watch",       -- "兵种自动战斗中，保护中央水晶！"
    W1_PANEL_INTRO      = "w1_panel_intro",        -- "底部面板显示你的16种人格兵种"
    -- Wave 2
    W2_QUIZ_INTRO       = "w2_quiz_intro",         -- "答题升级人格维度，让兵种变强！"
    W2_QUIZ_NO_WRONG    = "w2_quiz_no_wrong",      -- "没有对错之分，选择决定成长方向"
    -- Wave 3
    W3_TALENT_INTRO     = "w3_talent_intro",       -- "天赋是强力增益，三选一！"
    W3_SELECT_MODE      = "w3_select_mode",        -- "试试框选调兵：选中→点击目标"
    -- 完成
    DONE                = "done",
}

--- 步骤序列配置
--- trigger: 触发条件 { state, wave }
--- text: 提示主文本
--- subText: 副文本
--- duration: 自动消失时间（秒），nil=需手动推进
--- position: 提示面板位置 "top"|"center"|"bottom"
--- arrow: 箭头指向 { dir="down"|"up"|"left"|"right", x=比例, y=比例 } 或 nil
local STEPS = {
    {
        id = STEP.W1_DEPLOY_INTRO,
        trigger = { state = "DEPLOY", wave = 1 },
        text = "欢迎！你的16种人格兵种已就位",
        subText = "点击地图任意位置开始",
        duration = nil,  -- DEPLOY→BATTLE 自动推进
        position = "center",
        arrow = { dir = "down", rx = 0.5, ry = 0.35 },
    },
    {
        id = STEP.W1_BATTLE_WATCH,
        trigger = { state = "BATTLE", wave = 1 },
        text = "兵种自动战斗，保护中央水晶!",
        subText = "敌人从四面八方来袭",
        duration = 4.0,
        position = "top_below",
        arrow = nil,
    },
    {
        id = STEP.W1_PANEL_INTRO,
        trigger = { state = "BATTLE", wave = 1, delay = 4.5 },
        text = "底部面板 = 你的16种人格兵种",
        subText = "点击可查看详情",
        duration = 4.0,
        position = "above_panel",
        arrow = { dir = "down", rx = 0.5, ry = 0.92 },
    },
    {
        id = STEP.W2_QUIZ_INTRO,
        trigger = { state = "QUIZ", wave = 2 },
        text = "答题时间！选择将升级对应人格",
        subText = "让相关兵种变得更强",
        duration = 4.5,
        position = "top_below",
        arrow = nil,
    },
    {
        id = STEP.W2_QUIZ_NO_WRONG,
        trigger = { state = "QUIZ", wave = 2, delay = 5.0 },
        text = "没有对错，只有不同的成长路线",
        subText = "跟着直觉走就好",
        duration = 3.5,
        position = "top_below",
        arrow = nil,
    },
    {
        id = STEP.W3_TALENT_INTRO,
        trigger = { state = "TALENT_PICK", wave = 3 },
        text = "天赋！三选一的强力被动增益",
        subText = "仔细看效果，选最合适的",
        duration = 5.0,
        position = "top_below",
        arrow = nil,
    },
    {
        id = STEP.W3_SELECT_MODE,
        trigger = { state = "DEPLOY", wave = 3 },
        text = "试试调兵：左下角框选按钮",
        subText = "框选兵种 → 点击目标位置移动",
        duration = 5.0,
        position = "center",
        arrow = { dir = "down", rx = 0.08, ry = 0.88 },
    },
}

-- ============================================================================
-- 内部状态
-- ============================================================================

local state_ = {
    active    = false,   -- 引导是否激活
    stepIdx   = 0,       -- 当前步骤索引（STEPS 数组索引）
    timer     = 0,       -- 当前步骤已持续时间
    showTimer = 0,       -- 显示动画计时
    fadeOut   = false,    -- 正在淡出
    fadeTimer = 0,       -- 淡出计时
    completed = false,   -- 全部完成
    stateTime = 0,       -- 当前游戏状态持续时间（用于 delay 触发）
    lastState = "",      -- 上一帧的游戏状态
}

local FADE_DUR = 0.4  -- 淡入淡出时间

-- ============================================================================
-- 首次游玩检测（本地文件标记）
-- ============================================================================

--- 检查是否首次游玩
---@return boolean
local function isFirstPlay()
    return not fileSystem:FileExists("tutorial_done.flag")
end

--- 标记引导完成
local function markComplete()
    local f = File("tutorial_done.flag", FILE_WRITE)
    if f:IsOpen() then
        f:WriteString("1")
        f:Close()
    end
end

-- ============================================================================
-- 公共 API
-- ============================================================================

--- 初始化/重置引导系统（每局游戏开始时调用）
function Tutorial.reset()
    if not isFirstPlay() then
        state_.active = false
        state_.completed = true
        return
    end
    state_.active = true
    state_.stepIdx = 0
    state_.timer = 0
    state_.showTimer = 0
    state_.fadeOut = false
    state_.fadeTimer = 0
    state_.completed = false
    state_.stateTime = 0
    state_.lastState = ""
    print("[Tutorial] Reset — first play detected, tutorial active")
end

--- 通知游戏状态变更（由状态机 onEnter 调用）
---@param stateName string  如 "DEPLOY", "BATTLE", "QUIZ", "TALENT_PICK"
---@param wave number
function Tutorial.onStateEnter(stateName, wave)
    if not state_.active then return end
    state_.stateTime = 0
    state_.lastState = stateName
    -- 检查是否有匹配当前状态的下一步（无 delay 的立即触发）
    Tutorial._tryAdvance(stateName, wave, 0)
end

--- 每帧更新
---@param dt number
function Tutorial.update(dt)
    if not state_.active then return end

    state_.stateTime = state_.stateTime + dt

    -- 当前有活跃步骤
    if state_.stepIdx > 0 and state_.stepIdx <= #STEPS then
        local step = STEPS[state_.stepIdx]

        if state_.fadeOut then
            state_.fadeTimer = state_.fadeTimer + dt
            if state_.fadeTimer >= FADE_DUR then
                -- 淡出完成，推进到下一步
                state_.stepIdx = 0
                state_.fadeOut = false
                state_.fadeTimer = 0
            end
        else
            state_.showTimer = state_.showTimer + dt
            state_.timer = state_.timer + dt

            -- 有持续时间的步骤：超时后自动淡出
            if step.duration and state_.timer >= step.duration then
                state_.fadeOut = true
                state_.fadeTimer = 0
            end
        end
    end

    -- 尝试触发延迟步骤
    if state_.stepIdx == 0 and not state_.completed then
        local wave = MA.getCurrentWave()
        Tutorial._tryAdvance(state_.lastState, wave, state_.stateTime)
    end
end

--- 手动推进（当 duration=nil 的步骤被外部事件完成时调用）
function Tutorial.advance()
    if not state_.active then return end
    if state_.stepIdx > 0 then
        state_.fadeOut = true
        state_.fadeTimer = 0
    end
end

--- 检查引导是否激活中
---@return boolean
function Tutorial.isActive()
    return state_.active
end

-- ============================================================================
-- 内部：尝试推进到下一步
-- ============================================================================

function Tutorial._tryAdvance(stateName, wave, elapsed)
    -- 从当前步骤之后开始找匹配的下一步
    local startFrom = math.max(1, state_.stepIdx + 1)
    for i = startFrom, #STEPS do
        local step = STEPS[i]
        local t = step.trigger
        if t.state == stateName and (not t.wave or t.wave <= wave) then
            -- 检查 delay
            local delay = t.delay or 0
            if elapsed >= delay then
                -- 但只有精确匹配当前波次的才触发（避免跳过波次后补触发旧步骤）
                if t.wave == wave then
                    Tutorial._activateStep(i)
                    return
                end
            end
        end
    end

    -- 所有步骤都已过 → 完成
    if startFrom > #STEPS then
        Tutorial._finish()
    end
end

function Tutorial._activateStep(idx)
    state_.stepIdx = idx
    state_.timer = 0
    state_.showTimer = 0
    state_.fadeOut = false
    state_.fadeTimer = 0
    print(string.format("[Tutorial] Step %d: %s", idx, STEPS[idx].id))
end

function Tutorial._finish()
    state_.active = false
    state_.completed = true
    markComplete()
    print("[Tutorial] All steps completed — tutorial marked done")
end

-- ============================================================================
-- NanoVG 绘制（在屏幕坐标空间调用，L10.7 层级）
-- ============================================================================

--- 绘制引导覆盖层
---@param nvg NVGContextWrapper
---@param screenW number
---@param screenH number
function Tutorial.draw(nvg, screenW, screenH)
    if not state_.active then return end
    if state_.stepIdx < 1 or state_.stepIdx > #STEPS then return end

    local step = STEPS[state_.stepIdx]

    -- 计算透明度（淡入淡出）
    local alpha = 1.0
    if state_.showTimer < FADE_DUR then
        alpha = state_.showTimer / FADE_DUR
    end
    if state_.fadeOut then
        alpha = math.max(0, 1.0 - state_.fadeTimer / FADE_DUR)
    end
    if alpha <= 0 then return end

    local a255 = math.floor(alpha * 255)

    -- ── 绘制提示面板 ──
    Tutorial._drawPanel(nvg, screenW, screenH, step, a255)

    -- ── 绘制箭头 ──
    if step.arrow then
        Tutorial._drawArrow(nvg, screenW, screenH, step.arrow, a255)
    end
end

-- ============================================================================
-- 提示面板绘制
-- ============================================================================

---@param nvg NVGContextWrapper
---@param screenW number
---@param screenH number
---@param step table
---@param a255 number 0~255
function Tutorial._drawPanel(nvg, screenW, screenH, step, a255)
    local gameAreaH = screenH - RC.LAYOUT.PANEL_H
    local panelW = math.min(280, screenW * 0.82)
    local panelH = 60
    local panelX = (screenW - panelW) / 2
    local panelY

    if step.position == "center" then
        panelY = gameAreaH * 0.45 - panelH / 2
    elseif step.position == "top_below" then
        panelY = RC.LAYOUT.HUD_H + 8
    elseif step.position == "above_panel" then
        panelY = gameAreaH - panelH - 12
    else
        panelY = gameAreaH * 0.4
    end

    nvgSave(nvg)

    -- 面板背景：深色半透明圆角矩形 + 金边
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, panelX, panelY, panelW, panelH, 10)
    nvgFillColor(nvg, nvgRGBA(20, 18, 30, math.floor(a255 * 0.88)))
    nvgFill(nvg)

    -- 金色边框
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, panelX, panelY, panelW, panelH, 10)
    nvgStrokeColor(nvg, nvgRGBA(255, 200, 60, math.floor(a255 * 0.6)))
    nvgStrokeWidth(nvg, 1.2)
    nvgStroke(nvg)

    -- 左侧指引图标 "?"
    local iconX = panelX + 20
    local iconY = panelY + panelH / 2
    nvgFontFace(nvg, UI.Theme.FontFace("sans", "normal"))
    nvgFontSize(nvg, UI.Theme.FontSize(20))
    nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    nvgFillColor(nvg, nvgRGBA(255, 200, 60, a255))
    nvgText(nvg, iconX, iconY, "!")

    -- 主文本
    local textX = panelX + 38
    local textMaxW = panelW - 50
    nvgFontSize(nvg, UI.Theme.FontSize(13))
    nvgTextAlign(nvg, NVG_ALIGN_LEFT + NVG_ALIGN_MIDDLE)
    nvgFillColor(nvg, nvgRGBA(255, 240, 200, a255))
    nvgText(nvg, textX, panelY + panelH * 0.35, step.text)

    -- 副文本
    if step.subText then
        nvgFontSize(nvg, UI.Theme.FontSize(10))
        nvgFillColor(nvg, nvgRGBA(180, 175, 160, math.floor(a255 * 0.75)))
        nvgText(nvg, textX, panelY + panelH * 0.68, step.subText)
    end

    nvgRestore(nvg)
end

-- ============================================================================
-- 箭头绘制（脉冲呼吸动画）
-- ============================================================================

---@param nvg NVGContextWrapper
---@param screenW number
---@param screenH number
---@param arrow table { dir, rx, ry }
---@param a255 number
function Tutorial._drawArrow(nvg, screenW, screenH, arrow, a255)
    local gameAreaH = screenH - RC.LAYOUT.PANEL_H
    local ax = arrow.rx * screenW
    local ay = arrow.ry * gameAreaH

    -- 呼吸脉冲
    local pulse = math.sin(state_.showTimer * 3.5) * 4
    local arrowSize = 8

    nvgSave(nvg)

    if arrow.dir == "down" then
        -- 向下箭头（指向目标）
        local ty = ay + pulse
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, ax, ty + arrowSize)
        nvgLineTo(nvg, ax - arrowSize, ty - arrowSize * 0.3)
        nvgLineTo(nvg, ax + arrowSize, ty - arrowSize * 0.3)
        nvgClosePath(nvg)
        nvgFillColor(nvg, nvgRGBA(255, 200, 60, a255))
        nvgFill(nvg)

        -- 箭杆
        nvgBeginPath(nvg)
        nvgRect(nvg, ax - 2, ty - arrowSize * 1.8, 4, arrowSize * 1.2)
        nvgFillColor(nvg, nvgRGBA(255, 200, 60, math.floor(a255 * 0.7)))
        nvgFill(nvg)

    elseif arrow.dir == "up" then
        local ty = ay - pulse
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, ax, ty - arrowSize)
        nvgLineTo(nvg, ax - arrowSize, ty + arrowSize * 0.3)
        nvgLineTo(nvg, ax + arrowSize, ty + arrowSize * 0.3)
        nvgClosePath(nvg)
        nvgFillColor(nvg, nvgRGBA(255, 200, 60, a255))
        nvgFill(nvg)

        nvgBeginPath(nvg)
        nvgRect(nvg, ax - 2, ty + arrowSize * 0.6, 4, arrowSize * 1.2)
        nvgFillColor(nvg, nvgRGBA(255, 200, 60, math.floor(a255 * 0.7)))
        nvgFill(nvg)
    end

    nvgRestore(nvg)
end

return Tutorial
