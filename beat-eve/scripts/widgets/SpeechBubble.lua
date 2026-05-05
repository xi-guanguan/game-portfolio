-- ============================================================================
-- SpeechBubble.lua — 语音气泡组件（教学战斗用）
-- 圆角矩形 + 三角尾巴，定位在敌方立绘左上方
-- 打字机文字 + 点击继续
-- ============================================================================

local UI = require("urhox-libs/UI")
local Settings = require("core.Settings")
local GT = require("core.GameTheme")

local SpeechBubble = {}

-- ── 配置 ──────────────────────────────────────────────────────
local BUBBLE_BG       = GT.withAlpha(GT.panelBgDeep, 230)
local BUBBLE_BORDER   = GT.withAlpha(GT.borderLight, 200)
local TEXT_COLOR       = GT.accentGlow
local NAME_COLOR       = GT.accent
local INDICATOR_COLOR  = GT.textFaint
local TYPEWRITER_SPEED = 18                     -- 字/秒
local TAIL_SIZE        = 10                     -- 尾巴三角尺寸(px)

-- ── 状态 ──────────────────────────────────────────────────────
---@type table|nil
local state_ = nil

-- ============================================================================
-- 公开 API
-- ============================================================================

--- 显示气泡
---@param parent table UI父节点
---@param opts table { speaker:string, text:string, onDismiss:function?, zIndex:number? }
function SpeechBubble.Show(parent, opts)
    if state_ then
        SpeechBubble.Dismiss(true)  -- 强制关闭上一个
    end

    local isMobile = Settings.IsSmallScreen()

    state_ = {
        parent      = parent,
        text        = opts.text or "",
        speaker     = opts.speaker or "",
        onDismiss   = opts.onDismiss,
        autoDismiss = opts.autoDismiss or false,  -- true: 打字完成后不等点击，由外部调 Dismiss
        charTimer   = 0,
        typewriterDone = false,
        container   = nil,
        textLabel   = nil,
        indicatorLabel = nil,
    }

    -- ── 气泡容器 ──
    -- 定位：右半边，敌方立绘左上方
    -- 敌方立绘 right=11%, bottom=14%
    -- 气泡在其左上角：right约30%~35%, bottom约55%~65%
    local bubbleRight = isMobile and "25%" or "30%"
    local bubbleBottom = isMobile and "52%" or "58%"
    local bubbleWidth = isMobile and 220 or 280
    local zIdx = opts.zIndex or 180

    local container = UI.Panel {
        id = "speechBubbleContainer",
        position = "absolute",
        right = bubbleRight,
        bottom = bubbleBottom,
        width = bubbleWidth,
        zIndex = zIdx,
        pointerEvents = "auto",
        opacity = 0,
        transition = "opacity 0.25s easeOut",
        onClick = function()
            SpeechBubble._OnClick()
        end,
        children = {
            -- 气泡主体
            UI.Panel {
                id = "speechBubbleBody",
                backgroundColor = BUBBLE_BG,
                borderWidth = 2,
                borderColor = BUBBLE_BORDER,
                borderRadius = 10,
                paddingHorizontal = 14,
                paddingVertical = 10,
                gap = 3,
                children = {
                    -- 说话者名字
                    UI.Label {
                        id = "speechBubbleName",
                        text = opts.speaker or "",
                        fontSize = isMobile and 13 or 14,
                        fontColor = NAME_COLOR,
                        fontWeight = "bold",
                    },
                    -- 文字内容
                    UI.Label {
                        id = "speechBubbleText",
                        text = "",
                        fontSize = isMobile and 13 or 14,
                        fontColor = TEXT_COLOR,
                        whiteSpace = "normal",
                    },
                    -- 底部提示
                    UI.Label {
                        id = "speechBubbleIndicator",
                        text = "",
                        fontSize = isMobile and 10 or 11,
                        fontColor = INDICATOR_COLOR,
                        textAlign = "right",
                    },
                },
            },
            -- 三角尾巴（指向右侧，即敌方立绘方向）
            -- 使用小的 Panel + borderWidth 模拟三角
            -- 简化实现：用一个小方块旋转45度作为尾巴
            UI.Panel {
                id = "speechBubbleTail",
                position = "absolute",
                right = -(TAIL_SIZE - 2),
                top = "55%",
                width = TAIL_SIZE,
                height = TAIL_SIZE,
                backgroundColor = BUBBLE_BG,
                borderWidth = 0,
                borderTopWidth = 2,
                borderRightWidth = 2,
                borderColor = BUBBLE_BORDER,
                rotation = 45,
                zIndex = -1,
            },
        },
    }

    parent:AddChild(container)
    state_.container = container

    -- 获取子元素引用
    local body = container:FindById("speechBubbleBody")
    if body then
        state_.textLabel = body:FindById("speechBubbleText")
        state_.indicatorLabel = body:FindById("speechBubbleIndicator")
    end

    -- 淡入
    container:SetStyle({ opacity = 1.0 })
end

--- 是否正在显示
---@return boolean
function SpeechBubble.IsActive()
    return state_ ~= nil
end

--- 关闭气泡
---@param immediate boolean? 立即关闭不触发回调
function SpeechBubble.Dismiss(immediate)
    if not state_ then return end
    local cb = not immediate and state_.onDismiss or nil
    if state_.container then
        state_.container:Remove()
    end
    state_ = nil
    if cb then cb() end
end

--- 每帧更新（由外部调用）
---@param dt number
function SpeechBubble.Update(dt)
    if not state_ then return end

    -- 打字机效果
    if not state_.typewriterDone then
        state_.charTimer = state_.charTimer + dt
        local charsToShow = math.floor(state_.charTimer * TYPEWRITER_SPEED)
        local fullLen = SpeechBubble._Utf8Len(state_.text)
        local displayed = SpeechBubble._Utf8Sub(state_.text, charsToShow)
        if state_.textLabel then
            state_.textLabel:SetText(displayed)
        end
        if charsToShow >= fullLen then
            state_.typewriterDone = true
            if not state_.autoDismiss and state_.indicatorLabel then
                state_.indicatorLabel:SetText("[ 点击继续 ]")
            end
        end
    end
end

-- ============================================================================
-- 内部逻辑
-- ============================================================================

function SpeechBubble._OnClick()
    if not state_ then return end

    if not state_.typewriterDone then
        -- 加速：立即显示完整文字
        if state_.textLabel then
            state_.textLabel:SetText(state_.text)
        end
        state_.typewriterDone = true
        if not state_.autoDismiss and state_.indicatorLabel then
            state_.indicatorLabel:SetText("[ 点击继续 ]")
        end
        return
    end

    -- autoDismiss 模式下点击不关闭（由外部控制关闭时机）
    if state_.autoDismiss then return end

    -- 已显示完毕 → 关闭并回调
    SpeechBubble.Dismiss()
end

-- ============================================================================
-- UTF-8 工具
-- ============================================================================

function SpeechBubble._Utf8Len(s)
    local count = 0
    local i = 1
    local len = #s
    while i <= len do
        local b = s:byte(i)
        if b < 0x80 then i = i + 1
        elseif b < 0xE0 then i = i + 2
        elseif b < 0xF0 then i = i + 3
        else i = i + 4 end
        count = count + 1
    end
    return count
end

function SpeechBubble._Utf8Sub(s, n)
    if n <= 0 then return "" end
    local i = 1
    local len = #s
    local count = 0
    while i <= len and count < n do
        local b = s:byte(i)
        if b < 0x80 then i = i + 1
        elseif b < 0xE0 then i = i + 2
        elseif b < 0xF0 then i = i + 3
        else i = i + 4 end
        count = count + 1
    end
    return s:sub(1, i - 1)
end

return SpeechBubble

