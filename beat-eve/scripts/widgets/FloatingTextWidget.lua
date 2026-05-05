-- ============================================================================
-- FloatingTextWidget - 浮动文字效果 (NanoVG)
-- 用于节奏感变化浮动数字、伤害/治疗数值弹出等
-- ============================================================================

local UI = require("urhox-libs/UI")
local FSC = require("core.FontStyleConfig")

local FloatingTextWidget = UI.Widget:Extend("FloatingTextWidget")
FSC.Register("battle.damage", "impact", 25)

function FloatingTextWidget:Init(props)
    props = props or {}
    props.width = "100%"
    props.height = "100%"
    props.pointerEvents = "none"
    UI.Widget.Init(self, props)
    self.enabled_ = true

    self.texts_ = {}
end

--- 生成浮动文字
---@param x number 起始X坐标（绝对）
---@param y number 起始Y坐标（绝对）
---@param text string 显示文字
---@param color table {r,g,b}
---@param fontSize number|nil 字号，默认18
function FloatingTextWidget:Spawn(x, y, text, color, fontSize)
    table.insert(self.texts_, {
        x = x,
        y = y,
        startY = y,
        text = text,
        r = color[1] or 255,
        g = color[2] or 255,
        b = color[3] or 255,
        fontSize = fontSize or 18,
        life = 0.8,
        age = 0,
    })
    -- 上限保护
    while #self.texts_ > 20 do
        table.remove(self.texts_, 1)
    end
end

function FloatingTextWidget:SetEnabled(enabled)
    self.enabled_ = enabled
end

function FloatingTextWidget:OnUpdate(dt)
    if not self.enabled_ then return end
    for i = #self.texts_, 1, -1 do
        local t = self.texts_[i]
        t.age = t.age + dt
        if t.age >= t.life then
            table.remove(self.texts_, i)
        else
            -- 上浮 30px
            t.y = t.startY - (t.age / t.life) * 30
        end
    end
end

function FloatingTextWidget:Render(nvg)
    if not self.enabled_ then return end
    if #self.texts_ == 0 then return end

    local l = self:GetAbsoluteLayout()
    nvgSave(nvg)
    nvgIntersectScissor(nvg, l.x, l.y, l.w, l.h)
    nvgFontFace(nvg, FSC.Get("battle.damage").face)
    nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)

    for _, t in ipairs(self.texts_) do
        local progress = t.age / t.life

        -- 透明度：快速出现，后半段淡出
        local alpha = 255
        if t.age < 0.08 then
            alpha = math.floor(255 * (t.age / 0.08))
        elseif progress > 0.4 then
            alpha = math.floor(255 * (1 - (progress - 0.4) / 0.6))
        end

        -- 缩放：弹出效果
        local scale = 1.0
        if t.age < 0.08 then
            scale = 0.5 + 0.8 * (t.age / 0.08)   -- 0.5 → 1.3
        elseif t.age < 0.18 then
            scale = 1.3 - 0.3 * ((t.age - 0.08) / 0.1) -- 1.3 → 1.0
        end

        local fs = UI.Theme.FontSize(t.fontSize * scale)
        nvgFontSize(nvg, fs)

        -- 描边/阴影（提升可读性）
        nvgFillColor(nvg, nvgRGBA(0, 0, 0, math.floor(alpha * 0.6)))
        nvgText(nvg, t.x + 1, t.y + 1, t.text)

        -- 主体文字
        nvgFillColor(nvg, nvgRGBA(t.r, t.g, t.b, alpha))
        nvgText(nvg, t.x, t.y, t.text)
    end

    nvgRestore(nvg)
end

return FloatingTextWidget

