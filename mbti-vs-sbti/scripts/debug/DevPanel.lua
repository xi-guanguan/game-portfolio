--- DevPanel.lua
--- 开发者模式悬浮面板：快速清场 / 跳波，用于调试后期内容。
--- 使用方式：
---   draw(nvg, W, H)     — 在 BattleCanvas:Render 末尾调用（屏幕坐标空间）
---   hitTest(lx, ly)     — 在 HandleUpdate 输入轮询中调用，返回 action 字符串或 nil
---   setWave(n)          — 每帧同步当前波次
---   ACTIONS             — 枚举所有返回值常量

local DP = {}

-- ── 白名单：只有这些 userId 能看到 DevPanel ─────────────────────────────
local DEV_WHITELIST = {
    ["1665464090"] = true,  -- 开发者
}
local isDevUser_ = false   -- Start 后由 DP.init() 设置

-- ── 常量 ──────────────────────────────────────────────────────────────────
-- 折叠时：左上角小图标按钮
local TOGGLE_X, TOGGLE_Y = 8, 40
local TOGGLE_W, TOGGLE_H = 44, 22

-- 展开面板（相对屏幕左上角）
local PANEL_X = 8
local PANEL_Y = TOGGLE_Y + TOGGLE_H + 4
local PANEL_W = 192
local PANEL_H = 106  -- 三行：波次信息 + 战斗按钮行 + 存档按钮行

-- 按钮行（相对面板左上角）
local BTN_MARGIN   = 8
local BTN_Y_OFFSET = 36   -- 按钮行顶部距面板顶部
local BTN_H        = 26

-- ── 状态 ──────────────────────────────────────────────────────────────────
local open_    = false
local wave_    = 1
local pressedBtn_ = nil   -- 当前帧按下的按钮 id（用于高亮）

-- ── 动作常量 ──────────────────────────────────────────────────────────────
DP.ACTIONS = {
    TOGGLE       = "toggle",
    CLEAR        = "clearEnemies",  -- 清场（自然流入 QUIZ → TALENT → 下一波）
    SKIP_WAVE    = "skipWave",      -- 跳波（清场 + 跳过 QUIZ / TALENT）
    SAVE         = "devSave",       -- 手动存档
    LOAD         = "devLoad",       -- 手动读档
    DEL_SAVE     = "devDelSave",    -- 删除存档
}

-- ── 公开 API ──────────────────────────────────────────────────────────────

--- 初始化：检查当前用户是否在白名单中（Start 时调一次）
function DP.init()
    local ok, cc = pcall(function() return clientCloud end)
    if ok and cc and cc.userId then
        isDevUser_ = DEV_WHITELIST[tostring(cc.userId)] == true
    else
        isDevUser_ = false
    end
end

function DP.setWave(n)
    wave_ = n or wave_
end

function DP.isOpen()
    return open_
end

function DP.toggle()
    open_ = not open_
end

--- 命中测试：传入逻辑坐标，返回 ACTIONS 常量或 nil
---@param lx number
---@param ly number
---@return string|nil
function DP.hitTest(lx, ly)
    if not isDevUser_ then return nil end
    -- 折叠/展开 按钮
    if lx >= TOGGLE_X and lx <= TOGGLE_X + TOGGLE_W
    and ly >= TOGGLE_Y and ly <= TOGGLE_Y + TOGGLE_H then
        return DP.ACTIONS.TOGGLE
    end

    if not open_ then return nil end

    -- 面板内按钮（第一行：战斗操作）
    local btnW2 = (PANEL_W - BTN_MARGIN * 3) / 2
    local btn1X = PANEL_X + BTN_MARGIN
    local btn2X = btn1X + btnW2 + BTN_MARGIN
    local btnY1 = PANEL_Y + BTN_Y_OFFSET

    if ly >= btnY1 and ly <= btnY1 + BTN_H then
        if lx >= btn1X and lx <= btn1X + btnW2 then
            return DP.ACTIONS.CLEAR
        end
        if lx >= btn2X and lx <= btn2X + btnW2 then
            return DP.ACTIONS.SKIP_WAVE
        end
    end

    -- 面板内按钮（第二行：存档操作）
    local btnW3 = (PANEL_W - BTN_MARGIN * 4) / 3
    local s1X = PANEL_X + BTN_MARGIN
    local s2X = s1X + btnW3 + BTN_MARGIN
    local s3X = s2X + btnW3 + BTN_MARGIN
    local btnY2 = btnY1 + BTN_H + 6

    if ly >= btnY2 and ly <= btnY2 + BTN_H then
        if lx >= s1X and lx <= s1X + btnW3 then
            return DP.ACTIONS.SAVE
        end
        if lx >= s2X and lx <= s2X + btnW3 then
            return DP.ACTIONS.LOAD
        end
        if lx >= s3X and lx <= s3X + btnW3 then
            return DP.ACTIONS.DEL_SAVE
        end
    end

    return nil
end

--- 设置当前帧高亮按钮（可选，用于按下反馈）
---@param action string|nil
function DP.setPressed(action)
    pressedBtn_ = action
end

--- 绘制面板（在屏幕坐标空间中调用）
---@param nvg NVGContextWrapper
---@param W number 屏幕逻辑宽
---@param H number 屏幕逻辑高（未使用，备用）
function DP.draw(nvg, W, H)
    if not isDevUser_ then return end
    nvgSave(nvg)

    -- ── 折叠/展开 切换按钮 ──
    local togActive = open_
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, TOGGLE_X, TOGGLE_Y, TOGGLE_W, TOGGLE_H, 5)
    nvgFillColor(nvg, togActive and nvgRGBA(220, 80, 40, 210) or nvgRGBA(40, 40, 60, 180))
    nvgFill(nvg)
    nvgStrokeColor(nvg, nvgRGBA(255, 160, 100, togActive and 220 or 100))
    nvgStrokeWidth(nvg, 1.0)
    nvgStroke(nvg)

    nvgFontFace(nvg, "sans")
    nvgFontSize(nvg, 11)
    nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    nvgFillColor(nvg, nvgRGBA(255, 220, 180, togActive and 255 or 200))
    nvgText(nvg, TOGGLE_X + TOGGLE_W / 2, TOGGLE_Y + TOGGLE_H / 2, "DEV")

    if not open_ then
        nvgRestore(nvg)
        return
    end

    -- ── 面板背景 ──
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, PANEL_X, PANEL_Y, PANEL_W, PANEL_H, 8)
    nvgFillColor(nvg, nvgRGBA(15, 18, 30, 210))
    nvgFill(nvg)
    nvgStrokeColor(nvg, nvgRGBA(220, 80, 40, 160))
    nvgStrokeWidth(nvg, 1.0)
    nvgStroke(nvg)

    -- ── 波次信息 ──
    nvgFontFace(nvg, "sans")
    nvgFontSize(nvg, 11)
    nvgTextAlign(nvg, NVG_ALIGN_LEFT + NVG_ALIGN_MIDDLE)
    nvgFillColor(nvg, nvgRGBA(200, 200, 200, 200))
    nvgText(nvg, PANEL_X + BTN_MARGIN, PANEL_Y + 18,
        string.format("开发者模式  |  当前: 第 %d 波", wave_))

    -- ── 按钮绘制辅助 ──
    local function drawBtn(bx, by, bw, bh, label, action, r, g, b)
        local isPressed = (pressedBtn_ == action)
        nvgBeginPath(nvg)
        nvgRoundedRect(nvg, bx, by, bw, bh, 5)
        nvgFillColor(nvg, isPressed
            and nvgRGBA(r, g, b, 220)
            or  nvgRGBA(r // 2, g // 2, b // 2, 180))
        nvgFill(nvg)
        nvgStrokeColor(nvg, nvgRGBA(r, g, b, isPressed and 255 or 140))
        nvgStrokeWidth(nvg, 1.0)
        nvgStroke(nvg)

        nvgFontSize(nvg, 11)
        nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
        nvgFillColor(nvg, nvgRGBA(255, 255, 255, 230))
        nvgText(nvg, bx + bw / 2, by + bh / 2, label)
    end

    -- ── 第一行：战斗操作 ──
    local btnW2 = (PANEL_W - BTN_MARGIN * 3) / 2
    local btn1X = PANEL_X + BTN_MARGIN
    local btn2X = btn1X + btnW2 + BTN_MARGIN
    local btnY1 = PANEL_Y + BTN_Y_OFFSET

    drawBtn(btn1X, btnY1, btnW2, BTN_H, "清场",  DP.ACTIONS.CLEAR,     80, 180, 100)
    drawBtn(btn2X, btnY1, btnW2, BTN_H, "跳波",  DP.ACTIONS.SKIP_WAVE, 80, 120, 220)

    -- ── 第二行：存档操作 ──
    local btnW3 = (PANEL_W - BTN_MARGIN * 4) / 3
    local s1X = PANEL_X + BTN_MARGIN
    local s2X = s1X + btnW3 + BTN_MARGIN
    local s3X = s2X + btnW3 + BTN_MARGIN
    local btnY2 = btnY1 + BTN_H + 6

    drawBtn(s1X, btnY2, btnW3, BTN_H, "存档",  DP.ACTIONS.SAVE,     180, 160, 60)
    drawBtn(s2X, btnY2, btnW3, BTN_H, "读档",  DP.ACTIONS.LOAD,     60, 160, 180)
    drawBtn(s3X, btnY2, btnW3, BTN_H, "删档",  DP.ACTIONS.DEL_SAVE, 180, 60, 60)

    nvgRestore(nvg)
end

return DP
