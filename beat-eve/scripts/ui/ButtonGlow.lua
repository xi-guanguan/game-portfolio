-- ============================================================================
-- ButtonGlow - 按钮"灯光打亮"入场脉冲
-- 舞台上设备通电时灯光会亮一下再回到正常亮度
-- 使用 Animate keyframes 实现，不依赖外部定时器
-- ============================================================================

local ButtonGlow = {}

-- 高亮色：亮紫白
local FLASH_COLOR = { 240, 210, 255, 255 }

--- 按钮入场灯光脉冲（一次性闪烁后衰减回正常色）
---@param widget Widget 按钮控件
---@param normalColor table {r,g,b,a} 正常边框色
---@param delay number? 延迟秒数再触发闪烁（默认 0，立即闪）
function ButtonGlow.flashEntrance(widget, normalColor, delay)
    if not widget or not normalColor then return end
    delay = delay or 0

    -- 用 Animate 实现：起始高亮 → 衰减回正常色，一次性播放
    -- delay 通过 keyframe 比例模拟：delay 期间保持高亮，之后衰减
    -- 总时长 = delay + 0.4s（衰减时间）
    local totalDur = delay + 0.4
    local flashEnd = (totalDur > 0) and (delay / totalDur) or 0

    local kf = {}
    kf[0] = { borderColor = FLASH_COLOR }
    if flashEnd > 0.01 then
        kf[flashEnd] = { borderColor = FLASH_COLOR }
    end
    kf[1] = { borderColor = normalColor }

    widget:Animate({
        keyframes = kf,
        duration = totalDur,
        easing = "easeOut",
        loop = false,
        fillMode = "forwards",
    })
end

--- 批量按钮级联灯光脉冲
--- 每个按钮以 stagger 间隔依次闪亮
---@param buttons table[] { {widget, normalColor}, ... }
---@param baseDelay number? 首个按钮延迟秒数（默认 0.1）
---@param stagger number? 相邻间隔秒数（默认 0.08）
function ButtonGlow.flashCascade(buttons, baseDelay, stagger)
    baseDelay = baseDelay or 0.1
    stagger = stagger or 0.08
    for i, entry in ipairs(buttons) do
        local d = baseDelay + (i - 1) * stagger
        ButtonGlow.flashEntrance(entry[1], entry[2], d)
    end
end

return ButtonGlow

