-- ============================================================================
-- LootBeam - 流光吸收效果
-- 获取技艺/乐器时，发光粒子从获取位置沿弧线飞向目标（乐录按钮）
-- ============================================================================

local UI = require("urhox-libs/UI")

local LootBeam = {}

--- 在 root 上播放流光吸收效果
---@param root Widget 根容器
---@param fromX number 起始绝对 x
---@param fromY number 起始绝对 y
---@param targetWidget Widget 目标控件（用 GetAbsoluteLayout 获取中心坐标）
---@param opts table|nil { color={r,g,b}, count=8, duration=0.9 }
function LootBeam.play(root, fromX, fromY, targetWidget, opts)
    if not root or not targetWidget then return end
    opts = opts or {}
    local color = opts.color or { 212, 165, 255 }
    local count = opts.count or 8
    local flyDur = opts.duration or 0.9

    -- 获取目标中心坐标
    local tl = targetWidget:GetAbsoluteLayout()
    if not tl then return end
    local toX = tl.x + tl.w * 0.5
    local toY = tl.y + tl.h * 0.5

    local dx = toX - fromX
    local dy = toY - fromY

    for i = 1, count do
        local delayFrac = (i - 1) * 0.08  -- 每个粒子间隔0.08s
        local totalDur = flyDur + delayFrac + 0.05
        local startFrac = delayFrac / totalDur  -- 开始飞行的 keyframe 位置
        local offsetX = (math.random() - 0.5) * 20
        local offsetY = (math.random() - 0.5) * 14
        local sz = 4 + math.random() * 3

        local p = UI.Panel {
            position = "absolute",
            left = fromX - sz * 0.5 + offsetX,
            top = fromY - sz * 0.5 + offsetY,
            width = sz, height = sz,
            backgroundColor = { color[1], color[2], color[3], 220 },
            borderRadius = sz,
            zIndex = 60,
            pointerEvents = "none",
            opacity = 0,
            boxShadow = {
                { x = 0, y = 0, blur = sz, spread = 0,
                  color = { color[1], color[2], color[3], 128 } },
            },
        }
        root:AddChild(p)

        -- 用 Animate 驱动 translateX/Y + opacity + scale
        -- keyframe 0 ~ startFrac: 隐藏等待
        -- startFrac ~ 1: 飞行 + 渐隐
        local midFrac = startFrac + (1 - startFrac) * 0.15  -- 刚出发时短暂放大
        p:Animate({
            duration = totalDur,
            easing = "easeIn",
            fillMode = "forwards",
            keyframes = {
                [0] = {
                    opacity = 0, scale = 0.3,
                    translateX = 0, translateY = 0,
                },
                [startFrac] = {
                    opacity = 1, scale = 1.2,
                    translateX = 0, translateY = 0,
                },
                [midFrac] = {
                    opacity = 1, scale = 1.0,
                    translateX = dx * 0.1,
                    translateY = dy * 0.1 - 15,  -- 轻微上弧
                },
                [1] = {
                    opacity = 0, scale = 0.4,
                    translateX = dx - offsetX,
                    translateY = dy - offsetY,
                },
            },
        })
    end

    -- 目标处闪光环（粒子到达后亮一下）
    local glowSz = 36
    local glow = UI.Panel {
        position = "absolute",
        left = toX - glowSz * 0.5,
        top = toY - glowSz * 0.5,
        width = glowSz, height = glowSz,
        borderRadius = glowSz * 0.5,
        backgroundColor = { color[1], color[2], color[3], 80 },
        zIndex = 59,
        pointerEvents = "none",
        opacity = 0,
    }
    root:AddChild(glow)

    local arriveTime = flyDur + count * 0.08
    local glowTotal = arriveTime + 0.35
    local arrFrac = arriveTime / glowTotal
    glow:Animate({
        duration = glowTotal,
        easing = "easeOut",
        fillMode = "forwards",
        keyframes = {
            [0] = { opacity = 0, scale = 0.5 },
            [arrFrac] = { opacity = 0, scale = 0.5 },
            [math.min(1, arrFrac + 0.05)] = { opacity = 0.9, scale = 1.4 },
            [1] = { opacity = 0, scale = 2.0 },
        },
    })
end

return LootBeam

