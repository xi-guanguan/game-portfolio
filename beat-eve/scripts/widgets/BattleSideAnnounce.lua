-- ============================================================================
-- BattleSideAnnounce - 双侧报幕系统（无面板背景，文字淡入淡出上推）
-- 左侧显示玩家回合结果，右侧显示敌方回合结果
-- NanoVG 渲染，UI.Widget 基类
-- ============================================================================

local UI = require("urhox-libs/UI")
local FSC = require("core.FontStyleConfig")

local BattleSideAnnounce = UI.Widget:Extend("BattleSideAnnounce")
FSC.Register("battle.announce", "heiti", 15)

-- ============================================================================
-- 常量
-- ============================================================================
local LINE_HEIGHT = 18       -- 每行高度
local MSG_LIFE    = 5.0      -- 消息存活秒数
local FADE_IN     = 0.25     -- 淡入时间
local FADE_OUT    = 0.6      -- 淡出时间（生命末尾）
local MAX_MSGS    = 8        -- 最多同时显示条数
local LERP_SPEED  = 10       -- 位置插值速度

-- ============================================================================
-- 自动颜色（简化版）
-- ============================================================================
local function autoColor(text)
    if text:find("被封") or text:find("超时") then return { 255, 80, 80 } end  -- 封印/超时=红
    if text:find("失败") or text:find("失误") then return { 255, 80, 80 } end
    if text:find("通过") and text:find("[23]/3") then return { 100, 220, 130 } end  -- 跟拍通过2/3+=绿
    if text:find("免疫.*伤害") then return { 255, 170, 50 } end   -- 致命保护=橙
    if text:find("造成.*伤害") then return { 100, 220, 130 } end  -- 我方输出=绿色
    if text:find("对位") then return { 255, 200, 80 } end           -- 对位反弹=黄色(乐器特技)
    if text:find("伤害") or text:find("反弹") then return { 255, 100, 100 } end  -- 受到伤害/反弹=红色
    if text:find("护盾")   then return { 100, 180, 255 } end
    if text:find("治疗") or text:find("恢复") or text:find("回复") or text:find("节拍器") then return { 100, 220, 130 } end
    if text:find("蓄力")   then return { 180, 130, 255 } end
    if text:find("技艺") or text:find("发动") or text:find("跳音") or text:find("免耗") or text:find("铃鼓")
        or text:find("绝响") or text:find("双颈") or text:find("军鼓") then return { 255, 200, 80 } end
    if text:find("乐器")   then return { 200, 170, 255 } end
    if text:find("防御") or text:find("格挡") then return { 100, 180, 255 } end
    return { 220, 215, 240 }  -- 默认淡紫白
end

-- ============================================================================
-- Init
-- ============================================================================
function BattleSideAnnounce:Init(props)
    props = props or {}
    props.pointerEvents = "none"
    UI.Widget.Init(self, props)

    self.side_     = props.side or "left"   -- "left" | "right"
    self.messages_ = {}
    self.fontSize_ = props.fontSize or 11
    self.lineHeight_ = math.max(LINE_HEIGHT, (self.fontSize_ or 11) * 1.4)
end

-- ============================================================================
-- Push - 推送一条消息
-- ============================================================================
---@param text string 显示文字
---@param color table|nil {r,g,b}
function BattleSideAnnounce:Push(text, color)
    if not text or text == "" then return end

    -- 支持 " | " 分隔的多条消息拆分
    if text:find("|") then
        for part in text:gmatch("[^|]+") do
            local trimmed = part:match("^%s*(.-)%s*$")
            if trimmed and trimmed ~= "" then
                self:PushSingle(trimmed, color)
            end
        end
        return
    end

    self:PushSingle(text, color)
end

function BattleSideAnnounce:PushSingle(text, color)
    local finalColor = color or autoColor(text)

    -- 初始 Y 设为底部（渲染时会插值到正确位置）
    local l = self:GetAbsoluteLayout()
    local bottomY = l.y + l.h

    self.messages_[#self.messages_ + 1] = {
        text    = text,
        color   = finalColor,
        age     = 0,
        life    = MSG_LIFE,
        targetY = bottomY,
        curY    = bottomY + self.lineHeight_,  -- 从下方滑入
        alpha   = 0,
    }

    -- 限制最大条数（移除最早的）
    while #self.messages_ > MAX_MSGS do
        table.remove(self.messages_, 1)
    end
end

-- ============================================================================
-- ClearAll
-- ============================================================================
function BattleSideAnnounce:ClearAll()
    self.messages_ = {}
end

-- ============================================================================
-- OnUpdate
-- ============================================================================
function BattleSideAnnounce:OnUpdate(dt)
    local l = self:GetAbsoluteLayout()
    local bottomY = l.y + l.h

    -- 老化消息，移除过期
    local i = 1
    while i <= #self.messages_ do
        local m = self.messages_[i]
        m.age = m.age + dt
        if m.age >= m.life then
            table.remove(self.messages_, i)
        else
            i = i + 1
        end
    end

    -- 计算目标 Y：最新消息在底部，向上堆叠
    for idx = 1, #self.messages_ do
        local fromBottom = #self.messages_ - idx
        self.messages_[idx].targetY = bottomY - (fromBottom + 1) * self.lineHeight_
    end

    -- 平滑插值 + 透明度
    for _, m in ipairs(self.messages_) do
        m.curY = m.curY + (m.targetY - m.curY) * math.min(1, dt * LERP_SPEED)

        if m.age < FADE_IN then
            m.alpha = m.age / FADE_IN
        elseif m.age > m.life - FADE_OUT then
            m.alpha = math.max(0, (m.life - m.age) / FADE_OUT)
        else
            m.alpha = 1.0
        end
    end
end

-- ============================================================================
-- Render
-- ============================================================================
function BattleSideAnnounce:Render(nvg)
    local l = self:GetAbsoluteLayout()
    if #self.messages_ == 0 then return end

    nvgSave(nvg)
    nvgIntersectScissor(nvg, l.x, l.y, l.w, l.h)

    local align = self.side_ == "left"
        and (NVG_ALIGN_LEFT + NVG_ALIGN_MIDDLE)
        or  (NVG_ALIGN_RIGHT + NVG_ALIGN_MIDDLE)
    local textX = self.side_ == "left" and (l.x + 4) or (l.x + l.w - 4)

    nvgFontFace(nvg, FSC.Get("battle.announce").face)
    nvgFontSize(nvg, UI.Theme.FontSize(self.fontSize_))

    for _, m in ipairs(self.messages_) do
        if m.alpha > 0.01 then
            local a = math.floor(m.alpha * 210)
            nvgTextAlign(nvg, align)
            -- 阴影
            nvgFillColor(nvg, nvgRGBA(0, 0, 0, math.floor(a * 0.5)))
            nvgText(nvg, textX + 1, m.curY + 1, m.text)
            -- 正文
            nvgFillColor(nvg, nvgRGBA(m.color[1], m.color[2], m.color[3], a))
            nvgText(nvg, textX, m.curY, m.text)
        end
    end

    nvgRestore(nvg)
end

return BattleSideAnnounce
