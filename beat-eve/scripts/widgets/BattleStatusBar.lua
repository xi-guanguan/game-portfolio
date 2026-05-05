-- ============================================================================
-- BattleStatusBar - 中间状态栏（带小边框，实时覆盖不留存）
-- 显示当前操作/阶段的单行文字，被新内容覆盖，不累积历史
-- NanoVG 渲染，UI.Widget 基类
-- ============================================================================

local UI = require("urhox-libs/UI")
local GT = require("core.GameTheme")
local FSC = require("core.FontStyleConfig")

local BattleStatusBar = UI.Widget:Extend("BattleStatusBar")
FSC.Register("battle.status", "impact", 12)

-- ============================================================================
-- 常量
-- ============================================================================
local FADE_IN_DUR    = 0.12    -- 淡入时间
local DISPLAY_DUR    = 2.5     -- 默认显示时长（被新内容覆盖时重置）
local FADE_OUT_DUR   = 0.4     -- 淡出时间
local PAD_X          = 14      -- 水平内边距（略增，匹配纹理风格）
local PAD_Y          = 6       -- 垂直内边距
local BORDER_RADIUS  = 6       -- 圆角（略大，更柔和）
local BORDER_COLOR   = GT.accentDim       -- 边框颜色（主题淡紫）
local BG_COLOR       = GT.panelBgDeep     -- 背景色（主题深紫面板）

-- ============================================================================
-- 自动颜色
-- ============================================================================
local function autoColor(text)
    if text:find("MISS") or text:find("miss")  then return { 255, 90, 90 } end
    if text:find("丧失") or text:find("败北") or text:find("淘汰") then return { 255, 90, 90 } end
    if text:find("失误") or text:find("失败")  then return { 255, 90, 90 } end
    if text:find("抢拍") or text:find("超时")  then return { 255, 90, 90 } end
    if text:find("下降")                       then return { 255, 170, 50 } end  -- 节奏感下降=橙色警告
    if text:find("胜利") or text:find("重新开始") then return { 255, 215, 0 } end
    if text:find("绝响") or text:find("双颈") or text:find("军鼓") then return { 255, 200, 80 } end  -- 乐器效果=金
    if text:find("命中") or text:find("GOOD")  then return { 100, 220, 120 } end
    if text:find("回复") or text:find("安可")  then return { 100, 220, 120 } end
    if text:find("完美") or text:find("PERFECT") then return { 255, 215, 0 } end
    if text:find("防御") or text:find("格挡")  then return { 100, 180, 255 } end
    if text:find("攻击") or text:find("伤害")  then return { 255, 130, 100 } end
    if text:find("蓄力")                       then return { 180, 130, 255 } end
    return { 210, 205, 230 }
end

-- ============================================================================
-- Init
-- ============================================================================
function BattleStatusBar:Init(props)
    props = props or {}
    props.pointerEvents = "none"
    UI.Widget.Init(self, props)

    self.text_     = ""
    self.color_    = { 255, 255, 255 }
    self.timer_    = 0
    self.life_     = 0       -- 剩余显示时间
    self.fontSize_ = props.fontSize or 12
end

-- ============================================================================
-- SetStatus - 设置状态文字（覆盖旧内容）
-- ============================================================================
---@param text string
---@param color table|nil {r,g,b}
---@param duration number|nil 显示时长（默认 DISPLAY_DUR）
function BattleStatusBar:SetStatus(text, color, duration)
    if not text or text == "" then return end
    self.text_  = text
    self.color_ = color or autoColor(text)
    self.timer_ = 0
    self.life_  = duration or DISPLAY_DUR
end

-- ============================================================================
-- OnUpdate
-- ============================================================================
function BattleStatusBar:OnUpdate(dt)
    if self.life_ <= 0 then return end
    self.timer_ = self.timer_ + dt
    if self.timer_ >= self.life_ + FADE_OUT_DUR then
        self.life_ = 0
        self.text_ = ""
    end
end

-- ============================================================================
-- Render
-- ============================================================================
function BattleStatusBar:Render(nvg)
    if self.text_ == "" or self.life_ <= 0 then return end

    local l = self:GetAbsoluteLayout()
    local cx = l.x + l.w * 0.5
    local cy = l.y + l.h * 0.5

    -- 计算透明度
    local alpha = 1.0
    if self.timer_ < FADE_IN_DUR then
        alpha = self.timer_ / FADE_IN_DUR
    elseif self.timer_ > self.life_ then
        alpha = math.max(0, 1 - (self.timer_ - self.life_) / FADE_OUT_DUR)
    end
    if alpha <= 0.01 then return end

    local a = math.floor(alpha * 230)

    -- 测量文字宽度（使用字符数估算，避免 API 不确定性）
    nvgFontFace(nvg, FSC.Get("battle.status").face)
    local fs = UI.Theme.FontSize(self.fontSize_)
    nvgFontSize(nvg, fs)
    nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)

    -- 估算文字宽度：中文字符约 fs 宽，ASCII 约 fs*0.55
    local textLen = 0
    local i = 1
    while i <= #self.text_ do
        local b = self.text_:byte(i)
        if b >= 0xE0 then
            textLen = textLen + fs       -- CJK 字符
            i = i + (b >= 0xF0 and 4 or 3)
        elseif b >= 0xC0 then
            textLen = textLen + fs * 0.6
            i = i + 2
        else
            textLen = textLen + fs * 0.55 -- ASCII
            i = i + 1
        end
    end

    local boxW = textLen + PAD_X * 2
    local boxH = fs + PAD_Y * 2
    local boxX = cx - boxW * 0.5
    local boxY = cy - boxH * 0.5

    -- 背景框
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, boxX, boxY, boxW, boxH, BORDER_RADIUS)
    nvgFillColor(nvg, nvgRGBA(BG_COLOR[1], BG_COLOR[2], BG_COLOR[3], math.floor(a * 0.65)))
    nvgFill(nvg)

    -- 边框
    nvgStrokeColor(nvg, nvgRGBA(BORDER_COLOR[1], BORDER_COLOR[2], BORDER_COLOR[3], math.floor(a * 0.5)))
    nvgStrokeWidth(nvg, 1)
    nvgStroke(nvg)

    -- 文字
    nvgFillColor(nvg, nvgRGBA(self.color_[1], self.color_[2], self.color_[3], a))
    nvgText(nvg, cx, cy, self.text_)
end

return BattleStatusBar
