-- ============================================================================
-- ModalGlow - 弹窗"聚光灯亮起"入场效果 (I-3)
-- 舞台追光灯打到弹窗上——弹窗打开时边框高亮一闪后衰减回常态
-- 复用 I-2 ButtonGlow 的"灯光打亮"手法，保持全局视觉一致性
-- ============================================================================

local ModalGlow = {}

-- 聚光灯高亮色：亮紫白（与 ButtonGlow.FLASH_COLOR 保持一致）
local FLASH_COLOR = { 240, 210, 255, 255 }
-- 默认常态边框色：深紫（大多数弹窗的默认边框）
local DEFAULT_BORDER = { 120, 80, 200, 120 }
-- 边框宽度
local BORDER_WIDTH = 1.5
-- 闪烁衰减时长
local DECAY_DURATION = 0.45

--- 为弹窗附加聚光灯入场效果
--- 在 Modal 创建后、Open 之前或之后调用均可
--- 会 hook Modal 的 Open 方法，在每次打开时自动播放边框闪烁
---@param modal Widget Modal 控件
---@param opts table|nil 可选配置
---   opts.borderColor  {r,g,b,a}  常态边框色（默认深紫）
---   opts.borderWidth  number     边框宽度（默认 1.5）
---   opts.flashColor   {r,g,b,a}  高亮色（默认亮紫白）
---   opts.duration     number     衰减时长秒（默认 0.45）
function ModalGlow.attach(modal, opts)
    if not modal then return end
    opts = opts or {}

    local normalColor = opts.borderColor or DEFAULT_BORDER
    local flashColor  = opts.flashColor or FLASH_COLOR
    local bw          = opts.borderWidth or BORDER_WIDTH
    local dur         = opts.duration or DECAY_DURATION

    -- 获取 contentContainer_（Modal 内部的内容面板）
    local container = modal.contentContainer_
    if not container then return end

    -- 设置常态边框
    container:SetStyle({
        borderColor = normalColor,
        borderWidth = bw,
    })

    -- Hook Modal:Open()，在内置动画启动后追加边框闪烁
    local origOpen = modal.Open
    modal.Open = function(self)
        -- 调用原始 Open
        origOpen(self)
        -- 播放边框闪烁 keyframe 动画
        if container and container.Animate then
            container:Animate({
                keyframes = {
                    [0]   = { borderColor = flashColor },
                    [0.2] = { borderColor = flashColor },
                    [1]   = { borderColor = normalColor },
                },
                duration = dur,
                easing = "easeOut",
                loop = false,
                fillMode = "forwards",
            })
        end
    end
end

--- 便捷函数：创建 Modal 后立即附加聚光灯效果并返回
--- 适用于内联创建场景
---@param modal Widget Modal 控件
---@param opts table|nil 同 attach 的 opts
---@return Widget modal 原样返回便于链式调用
function ModalGlow.wrap(modal, opts)
    ModalGlow.attach(modal, opts)
    return modal
end

return ModalGlow

