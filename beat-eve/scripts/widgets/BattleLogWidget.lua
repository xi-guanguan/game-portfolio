-- ============================================================================
-- BattleLogWidget - 战斗日志上推控件 (NanoVG)
-- 伤害/结算文字从底部出现，像聊天记录一样被新消息顶上去，慢慢淡出
-- ============================================================================

local UI = require("urhox-libs/UI")
local FSC = require("core.FontStyleConfig")

local BattleLogWidget = UI.Widget:Extend("BattleLogWidget")
FSC.Register("battle.log", "wenkai", 14)
FSC.Register("battle.log_headline", "wenkai", 22)

-- 默认配置
local DEFAULT_LINE_HEIGHT = 22    -- 每行高度
local DEFAULT_FONT_SIZE = 14      -- 默认字号
local DEFAULT_LIFE = 3.5          -- 消息存活秒数
local DEFAULT_FADE_START = 0.55   -- 从存活时间的 55% 开始淡出
local MAX_MESSAGES = 12           -- 最多同时显示条数
local SLIDE_SPEED = 8.0           -- 滑入速度（越大越快）

function BattleLogWidget:Init(props)
    props = props or {}
    props.pointerEvents = "none"
    UI.Widget.Init(self, props)
    self.enabled_ = true
    self.messages_ = {}
    self.lineHeight_ = props.lineHeight or DEFAULT_LINE_HEIGHT
    self.defaultFontSize_ = props.fontSize or DEFAULT_FONT_SIZE
    self.life_ = props.life or DEFAULT_LIFE
    self.fadeStart_ = props.fadeStart or DEFAULT_FADE_START
end

--- 推送一条战斗日志
---@param text string 显示文字
---@param color table|nil {r,g,b} 颜色，默认白色
---@param fontSize number|nil 字号覆盖
---@param bold boolean|nil 是否加粗（用更大字号模拟）
---@param opts table|nil { life = number } 可选参数
function BattleLogWidget:Push(text, color, fontSize, bold, opts)
    if not text or text == "" then return end
    color = color or { 255, 255, 255 }

    -- 支持 "|" 分隔的多条消息拆分
    if text:find("|") then
        for part in text:gmatch("[^|]+") do
            local trimmed = part:match("^%s*(.-)%s*$")
            if trimmed and trimmed ~= "" then
                self:PushSingle(trimmed, color, fontSize, bold, opts)
            end
        end
    else
        self:PushSingle(text, color, fontSize, bold, opts)
    end
end

--- 推送单条消息（内部）
function BattleLogWidget:PushSingle(text, color, fontSize, bold, opts)
    -- 根据内容自动着色
    local autoColor = self:AutoColor(text)
    local finalColor = autoColor or color
    local fs = fontSize or self.defaultFontSize_

    -- 重要消息自动加大
    local important = text:find("伤害") or text:find("胜利") or text:find("败北")
        or text:find("PERFECT") or text:find("连击") or text:find("失败")
    if important and not fontSize then
        fs = fs + 2
    end
    if bold then
        fs = fs + 2
    end

    table.insert(self.messages_, {
        text = text,
        r = finalColor[1] or 255,
        g = finalColor[2] or 255,
        b = finalColor[3] or 255,
        fontSize = fs,
        life = (opts and opts.life) or self.life_,
        age = 0,
        slideIn = 0,  -- 0→1 的滑入进度
    })

    -- 上限保护
    while #self.messages_ > MAX_MESSAGES do
        table.remove(self.messages_, 1)
    end
end

--- 根据内容自动选颜色（优先级从高到低）
function BattleLogWidget:AutoColor(text)
    local isEnemy = text:find("敌方") ~= nil

    -- 1. 敌方造成伤害 → 红色（敌方输出 = 玩家受伤）
    if isEnemy and text:find("造成") and text:find("伤害") then
        return { 255, 100, 100 }

    -- 2. 受到伤害 → 红色（玩家受伤，兼容旧格式）
    elseif text:find("受到") and text:find("伤害") then
        return { 255, 100, 100 }

    -- 3. 玩家造成伤害 → 翠绿色（玩家输出）
    elseif text:find("造成") and text:find("伤害") then
        return { 60, 220, 100 }

    -- 4. 防御/护盾 → 天蓝色
    elseif text:find("防御") or text:find("护盾") then
        return { 100, 180, 255 }

    -- 5. 蓄力 → 淡紫色
    elseif text:find("蓄力") and not text:find("偷") then
        return { 212, 165, 255 }

    -- 6. PERFECT/连击/完美 → 亮金色
    elseif text:find("PERFECT") or text:find("连击") or text:find("完美") then
        return { 255, 220, 80 }

    -- 7. 胜利 → 橙黄色
    elseif text:find("胜利") then
        return { 255, 180, 60 }

    -- 8. 敌方跟拍失败/双方均未行动 → 灰色（必须在一般失败之前）
    elseif isEnemy and (text:find("跟拍失败") or text:find("均未行动")) then
        return { 180, 180, 180 }

    -- 9. 跟拍失败/miss/超时/失败 → 浅红色
    elseif text:find("失败") or text:find("miss") or text:find("MISS") or text:find("超时") then
        return { 255, 120, 120 }

    -- 10. 免耗/偷取/双颈 → 玩家黄色 / 敌方粉红色
    elseif text:find("免耗") or text:find("偷取") or text:find("偷蓄力") or text:find("双颈") then
        if isEnemy then
            return { 255, 120, 180 }  -- 敌方=粉红
        else
            return { 255, 200, 50 }   -- 玩家=黄
        end

    -- 11. 回复/治疗/安可 → 青绿色
    elseif text:find("回复") or text:find("治疗") or text:find("安可") then
        return { 80, 255, 160 }

    -- 12. 反弹/反击 → 橙色
    elseif text:find("反弹") or text:find("反击") then
        return { 255, 160, 60 }

    -- 13. 命中 → 浅绿色
    elseif text:find("命中") then
        return { 180, 255, 180 }

    -- 14. 幽灵风格/无敌/免疫 → 浅紫色
    elseif text:find("幽灵") or text:find("无敌") or text:find("免疫") then
        return { 200, 180, 255 }

    -- 15. 绝响/致命 → 亮金色
    elseif text:find("绝响") or text:find("致命") then
        return { 255, 220, 80 }

    -- 16. 敌方技艺/乐器加成 敌方(...) 或 敌方[...] → 紫红色
    elseif isEnemy and (text:find("%(") or text:find("%[")) then
        return { 200, 80, 200 }

    -- 17. 玩家技艺/乐器加成 (...) 或 [...] → 青草色
    elseif text:find("%(") or text:find("%[") then
        return { 120, 255, 140 }

    -- 18. 败北/淘汰 → 浅红色
    elseif text:find("败北") or text:find("淘汰") then
        return { 255, 120, 120 }
    end

    return nil  -- 使用传入颜色
end

function BattleLogWidget:SetEnabled(enabled)
    self.enabled_ = enabled
end

function BattleLogWidget:Clear()
    self.messages_ = {}
end

function BattleLogWidget:OnUpdate(dt)
    if not self.enabled_ then return end
    for i = #self.messages_, 1, -1 do
        local m = self.messages_[i]
        m.age = m.age + dt
        -- 滑入动画
        if m.slideIn < 1 then
            m.slideIn = math.min(1, m.slideIn + dt * SLIDE_SPEED)
        end
        if m.age >= m.life then
            table.remove(self.messages_, i)
        end
    end
end

-- 最新行（底部）大字号配置
local HEADLINE_FONT_SIZE = 20    -- 最新行字号
local HEADLINE_LINE_HEIGHT = 30  -- 最新行行高
local HEADLINE_BOLD_BUMP = 2     -- 加粗额外字号

function BattleLogWidget:Render(nvg)
    if not self.enabled_ then return end
    if #self.messages_ == 0 then return end

    local l = self:GetAbsoluteLayout()
    nvgSave(nvg)
    nvgIntersectScissor(nvg, l.x, l.y, l.w, l.h)
    nvgFontFace(nvg, FSC.Get("battle.log").face)
    nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)

    -- 从底部向上渲染：最新消息在底部
    local bottomY = l.y + l.h - 8   -- 底部留 8px 边距
    local lh = UI.Theme.FontSize(self.lineHeight_)
    local headlineLh = UI.Theme.FontSize(HEADLINE_LINE_HEIGHT)
    local count = #self.messages_

    -- 倒序遍历：最新的在 messages_ 末尾，渲染在底部
    local yPos = bottomY
    for i = count, 1, -1 do
        local m = self.messages_[i]
        local isHeadline = (i == count)  -- 最新一条 = 大字标题行
        local progress = m.age / m.life
        local curLh = isHeadline and headlineLh or lh

        -- 透明度计算
        local alpha = 255
        if m.slideIn < 1 then
            alpha = math.floor(255 * m.slideIn)
        elseif progress > self.fadeStart_ then
            local fadeProgress = (progress - self.fadeStart_) / (1 - self.fadeStart_)
            alpha = math.floor(255 * (1 - fadeProgress))
        end
        if alpha <= 0 then goto continue end

        -- 滑入偏移（easeOut）
        local ease = 1 - (1 - m.slideIn) * (1 - m.slideIn)
        local slideOffset = (1 - ease) * 30

        -- 字号：最新行大字，其他行正常
        local fs
        if isHeadline then
            fs = UI.Theme.FontSize(HEADLINE_FONT_SIZE + HEADLINE_BOLD_BUMP)
        else
            fs = UI.Theme.FontSize(m.fontSize)
        end
        nvgFontSize(nvg, fs)

        local drawX = l.x + l.w * 0.5 + slideOffset

        -- 拆分 \n 换行（支持多行叙事文字）
        local subLines = {}
        for line in m.text:gmatch("[^\n]+") do
            subLines[#subLines + 1] = line
        end
        if #subLines == 0 then subLines = { m.text } end

        -- 多行从底部向上逐行绘制
        for si = #subLines, 1, -1 do
            local drawY = yPos - curLh * 0.5

            -- 文字阴影（大字加强阴影）
            local shadowAlpha = isHeadline and math.floor(alpha * 0.7) or math.floor(alpha * 0.5)
            nvgFillColor(nvg, nvgRGBA(0, 0, 0, shadowAlpha))
            nvgText(nvg, drawX + 1, drawY + 1, subLines[si])
            if isHeadline then
                nvgFillColor(nvg, nvgRGBA(0, 0, 0, math.floor(alpha * 0.4)))
                nvgText(nvg, drawX + 2, drawY + 2, subLines[si])
            end

            -- 主体文字
            nvgFillColor(nvg, nvgRGBA(m.r, m.g, m.b, alpha))
            nvgText(nvg, drawX, drawY, subLines[si])

            yPos = yPos - curLh
        end

        -- 超出顶部就不画了
        if yPos < l.y then break end

        ::continue::
    end

    nvgRestore(nvg)
end

return BattleLogWidget

