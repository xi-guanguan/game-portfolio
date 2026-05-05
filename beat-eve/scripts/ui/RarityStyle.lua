-- ============================================================================
-- RarityStyle - 稀有度视觉体系统一模块
-- 所有屏幕通过 getStyle(tier, sizeContext) 消费，改一处全局生效
-- v1.0
-- ============================================================================

local SkillData      = require("data.SkillData")
local InstrumentData = require("data.InstrumentData")

local RarityStyle = {}

-- ═══════════════════════════════════════════════════════════
-- 品阶色映射（直接引用数据源）
-- ═══════════════════════════════════════════════════════════

---@type table<string, {[1]:number,[2]:number,[3]:number,[4]:number}>
local TIER_COLORS = {}

-- 合并 SkillData + InstrumentData 的颜色
for tier, c in pairs(SkillData.TIER_COLOR) do
    TIER_COLORS[tier] = c
end
for tier, c in pairs(InstrumentData.TIER_COLOR) do
    TIER_COLORS[tier] = c
end

-- ═══════════════════════════════════════════════════════════
-- 品阶 → 发光等级映射
-- ═══════════════════════════════════════════════════════════

-- 发光等级: 0=无, 1=微光, 2=中光, 3=强光+呼吸
local GLOW_LEVEL = {
    -- 技艺
    beginner = 0,   -- 低阶：无发光
    advanced = 1,   -- 中阶：微光
    expert   = 2,   -- 高阶：中光
    -- 乐器
    starter   = 0,  -- 低阶
    common    = 0,  -- 低阶
    tuned     = 1,  -- 中阶
    custom    = 2,  -- 高阶
    legendary = 3,  -- 传奇：强光+呼吸
}

-- ═══════════════════════════════════════════════════════════
-- 发光配置（按 sizeContext 分档）
-- ═══════════════════════════════════════════════════════════

-- 标准尺寸 (large / medium)
local GLOW_CONFIG_STANDARD = {
    [0] = nil,  -- 无发光
    [1] = { blur = 6,  spread = 1, alpha = 50 },
    [2] = { blur = 12, spread = 2, alpha = 90 },
    [3] = { blur = 20, spread = 3, alpha = 120 },
}

-- 小尺寸 (small) — 发光减半
local GLOW_CONFIG_SMALL = {
    [0] = nil,
    [1] = { blur = 4, spread = 0, alpha = 40 },
    [2] = { blur = 6, spread = 1, alpha = 60 },
    [3] = { blur = 10, spread = 2, alpha = 80 },
}

-- ═══════════════════════════════════════════════════════════
-- 核心 API
-- ═══════════════════════════════════════════════════════════

--- 获取品阶颜色
---@param tier string
---@return table rgba
function RarityStyle.getColor(tier)
    return TIER_COLORS[tier] or { 180, 180, 180, 255 }
end

--- 获取品阶发光等级
---@param tier string
---@return number 0-3
function RarityStyle.getGlowLevel(tier)
    return GLOW_LEVEL[tier] or 0
end

--- 获取品阶样式表（边框 + 发光 + 背景色）
---@param tier string 品阶字符串
---@param sizeContext? string "large"|"medium"|"small", 默认 "medium"
---@return table style { base = { borderWidth, borderColor, boxShadow, backgroundColor } }
function RarityStyle.getStyle(tier, sizeContext)
    sizeContext = sizeContext or "medium"

    local color = RarityStyle.getColor(tier)
    local r, g, b = color[1], color[2], color[3]
    local glowLevel = GLOW_LEVEL[tier] or 0

    -- 选择发光配置
    local glowTable = (sizeContext == "small") and GLOW_CONFIG_SMALL or GLOW_CONFIG_STANDARD
    local glowCfg = glowTable[glowLevel]

    -- 构建 boxShadow
    local boxShadow = nil
    if glowCfg then
        boxShadow = {
            { x = 0, y = 0, blur = glowCfg.blur, spread = glowCfg.spread,
              color = { r, g, b, glowCfg.alpha } },
        }
    end

    return {
        base = {
            borderWidth = 2.5,
            borderColor = { r, g, b, 255 },
            boxShadow = boxShadow,
            backgroundColor = { r, g, b, 30 },
        },
    }
end

--- 启动品阶动画（传奇呼吸脉冲，低阶空操作）
---@param widget table UI Widget
---@param tier string 品阶字符串
---@param sizeContext? string "large"|"medium"|"small", 默认 "medium"
function RarityStyle.applyAnimation(widget, tier, sizeContext)
    local glowLevel = GLOW_LEVEL[tier] or 0
    if glowLevel < 3 then return end  -- 仅传奇有呼吸动画

    sizeContext = sizeContext or "medium"
    local color = RarityStyle.getColor(tier)
    local r, g, b = color[1], color[2], color[3]

    local glowTable = (sizeContext == "small") and GLOW_CONFIG_SMALL or GLOW_CONFIG_STANDARD
    local cfg = glowTable[3]

    -- 呼吸动画：边框色 + 发光强度同步脉冲
    widget:Animate({
        keyframes = {
            [0]   = {
                borderColor = { r, g, b, 140 },
                boxShadow = { { x = 0, y = 0, blur = cfg.blur * 0.6, spread = cfg.spread,
                                color = { r, g, b, cfg.alpha * 0.5 } } },
            },
            [0.5] = {
                borderColor = { r, g, b, 255 },
                boxShadow = { { x = 0, y = 0, blur = cfg.blur, spread = cfg.spread + 1,
                                color = { r, g, b, cfg.alpha } } },
            },
            [1]   = {
                borderColor = { r, g, b, 140 },
                boxShadow = { { x = 0, y = 0, blur = cfg.blur * 0.6, spread = cfg.spread,
                                color = { r, g, b, cfg.alpha * 0.5 } } },
            },
        },
        duration = 2.0,
        easing = "easeInOut",
        loop = true,
    })
end

--- 停止品阶动画
---@param widget table UI Widget
function RarityStyle.stopAnimation(widget)
    if widget.StopAnimation then
        widget:StopAnimation()
    end
end

--- 传奇专属特效：全屏闪白（仅 large 尺寸调用）
---@param flashOverlay table 预创建的全屏白色半透明遮罩 Widget (opacity=0)
function RarityStyle.playFlash(flashOverlay)
    if not flashOverlay then return end
    -- 先重置
    flashOverlay:SetStyle({ opacity = 0.5, transition = "none" })
    -- 下一帧开始衰减
    flashOverlay:SetStyle({
        opacity = 0,
        transition = "opacity 0.4s easeOut",
    })
end

--- 传奇专属特效：金色粒子喷射（仅 large 尺寸调用）
---@param particleWidget table 粒子 Widget（需要支持 Spawn 方法）
---@param cx number 中心 x
---@param cy number 中心 y
function RarityStyle.playParticles(particleWidget, cx, cy)
    if not particleWidget or not particleWidget.Spawn then return end
    particleWidget:Spawn(cx, cy, {
        color = { 255, 215, 0 },
        count = 12,
    })
end

--- 组合调用：揭示特效（闪白 + 粒子）
---@param flashOverlay table? 全屏闪白遮罩
---@param particleWidget table? 粒子组件
---@param tier string 品阶
---@param cx number 中心 x
---@param cy number 中心 y
function RarityStyle.playReveal(flashOverlay, particleWidget, tier, cx, cy)
    if (GLOW_LEVEL[tier] or 0) < 3 then return end  -- 仅传奇触发
    RarityStyle.playFlash(flashOverlay)
    RarityStyle.playParticles(particleWidget, cx, cy)
end

--- 获取悬停态样式（边框 alpha 提亮）
---@param tier string
---@return table hoverStyle { borderColor }
function RarityStyle.getHoverStyle(tier)
    local color = RarityStyle.getColor(tier)
    return {
        borderColor = { color[1], color[2], color[3], 255 },
    }
end

--- 获取非悬停态样式（恢复默认）
---@param tier string
---@param sizeContext? string
---@return table normalStyle { borderColor }
function RarityStyle.getNormalStyle(tier, sizeContext)
    local style = RarityStyle.getStyle(tier, sizeContext)
    return {
        borderColor = style.base.borderColor,
    }
end

-- ═══════════════════════════════════════════════════════════
-- 花边框覆盖层
-- ═══════════════════════════════════════════════════════════

-- 花边框素材路径（96×96 白色花边，用 imageTint 染色）
local FRAME_IMAGES = {
    skill      = "image/技艺.png",
    instrument = "image/乐器.png",
}

--- 为图标添加品阶花边框覆盖层
--- 将原始 iconWidget 包裹在一个容器中，花边框绝对定位叠在上方，用品阶色染色。
--- 注意：调用方应在构造 iconWidget 时去掉 borderWidth/borderColor（花边框替代边框）。
---@param iconWidget table 原始图标 UI.Panel（建议构造时 borderWidth=0）
---@param itemType string "skill"|"instrument"
---@param tier string 品阶字符串
---@param size number 图标边长(px)
---@param opts? table { frameInset?: number }
---@return table wrappedWidget 包裹后的容器
function RarityStyle.wrapWithFrame(iconWidget, itemType, tier, size, opts)
    local UI = require("urhox-libs/UI")
    opts = opts or {}
    local frameImage = FRAME_IMAGES[itemType]
    if not frameImage then
        return iconWidget  -- 未知类型，不包裹
    end

    local color = RarityStyle.getColor(tier)
    local r, g, b = color[1], color[2], color[3]

    -- 花边框向外扩展的像素数（负值=向外扩，让花纹超出图标边界）
    local inset = opts.frameInset or -2

    local container = UI.Panel {
        width = size, height = size, flexShrink = 0,
        children = {
            iconWidget,
            -- 花边框覆盖层（绝对定位，叠在图标上方）
            UI.Panel {
                position = "absolute",
                left = inset, top = inset, right = inset, bottom = inset,
                backgroundImage = frameImage,
                backgroundFit = "fill",
                imageTint = { r, g, b, 255 },
                pointerEvents = "none",
            },
        },
    }
    return container
end

return RarityStyle

