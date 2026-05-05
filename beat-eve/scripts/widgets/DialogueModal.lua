-- ============================================================================
-- DialogueModal.lua — 美少女游戏风格对话框（暗幕 + 立绘 + 打字机文字）
-- 用于战斗中CG演出（斩杀机制）及后续剧情事件
-- ============================================================================

local UI = require("urhox-libs/UI")
local Settings = require("core.Settings")
local GT = require("core.GameTheme")

local DialogueModal = {}

-- ── 配置 ──────────────────────────────────────────────────────
local MASK_COLOR       = GT.modalMaskColor
local BOX_BG_COLOR     = GT.panelBgDeep
local BOX_BORDER_COLOR = GT.withAlpha(GT.borderLight, 180)
local NAME_COLOR       = GT.accent
local TEXT_COLOR       = GT.accentGlow
local TYPEWRITER_SPEED = 16                   -- 字/秒
local PORTRAIT_ANIM_DUR = 0.6                -- 立绘滑入时长（秒）
local PORTRAIT_SLIDE_X  = -50                -- 立绘起始偏移
local CLOSE_FADE_DUR    = 0.4                -- 关闭淡出时长（秒）

-- ── 状态 ──────────────────────────────────────────────────────
---@type table|nil
local state_ = nil

-- ============================================================================
-- 公开 API
-- ============================================================================

--- 显示对话演出
---@param parent table UI根节点（用于 AddChild）
---@param opts table { portrait:string, characterName:string, lines:string[], onComplete:function }
function DialogueModal.Show(parent, opts)
    if state_ then return end  -- 防重入

    local isMobile = Settings.IsSmallScreen()

    state_ = {
        parent       = parent,
        portrait     = opts.portrait,
        characterName = opts.characterName or "",
        lines        = opts.lines or {},
        onComplete   = opts.onComplete,
        lineIndex    = 1,
        charIndex    = 0,
        charTimer    = 0,
        typewriterDone = false,
        portraitTime = 0,       -- 立绘动画计时
        portraitDone = false,
        overlay      = nil,     -- UI 引用
        portraitW    = nil,
        textLabel    = nil,
        nameLabel    = nil,
        indicatorLabel = nil,
    }

    -- ── 暗幕遮罩 ──
    local maskColor = (opts.opaqueMask) and { 0, 0, 0, 255 } or MASK_COLOR
    local overlay = UI.Panel {
        id = "dialogueModalOverlay",
        position = "absolute",
        left = 0, top = 0,
        width = "100%", height = "100%",
        zIndex = 200,
        backgroundColor = maskColor,
        opacity = 0,
        transition = "opacity 0.3s easeOut",
        onClick = function()
            DialogueModal._OnClick()
        end,
    }

    -- ── 立绘 ──
    local portraitHeight = isMobile and 70 or 80  -- 屏幕高度百分比
    local isRight = (opts.portraitSide == "right")
    local portraitStyle = {
        id = "dialoguePortrait",
        position = "absolute",
        bottom = 0,
        height = portraitHeight .. "%",
        aspectRatio = 1152 / 2048,  -- teacher portrait (yyls.png) actual 1152x2048
        zIndex = 201,
        pointerEvents = "none",
        backgroundImage = opts.portrait or "",
        backgroundFit = "contain",
        opacity = 0,
    }
    if isRight then
        portraitStyle.right = 0
        portraitStyle.translateX = -PORTRAIT_SLIDE_X  -- 从右侧滑入（正值）
    else
        portraitStyle.left = 0
        portraitStyle.translateX = PORTRAIT_SLIDE_X   -- 从左侧滑入（负值）
    end
    state_.portraitRight = isRight
    local portraitW = UI.Panel(portraitStyle)
    overlay:AddChild(portraitW)

    -- ── 对话框容器（底部） ──
    local boxMarginH = isMobile and 8 or 40
    local boxHeight = isMobile and 260 or 150
    local dialogueBox = UI.Panel {
        id = "dialogueBox",
        position = "absolute",
        left = boxMarginH, right = boxMarginH,
        bottom = isMobile and 12 or 24,
        height = boxHeight,
        zIndex = 202,
        backgroundColor = BOX_BG_COLOR,
        borderWidth = 2,
        borderColor = BOX_BORDER_COLOR,
        borderRadius = 12,
        boxShadow = (function()
            local s = {}
            s[#s + 1] = { x = 0, y = -2, blur = 14, spread = 0, color = GT.withAlpha(GT.gold, 15) }
            return s
        end)(),
        paddingHorizontal = 20,
        paddingVertical = 14,
        gap = 4,
    }

    -- 角色名行（含音符装饰）
    local nameLabel = UI.Label {
        id = "dialogueName",
        text = opts.characterName or "",
        fontSize = isMobile and 30 or 17,
        fontFamily = "wenkai",
        fontColor = NAME_COLOR,
        fontWeight = "bold",
    }
    local nameRow = UI.Panel {
        flexDirection = "row", alignItems = "center", gap = 6,
        children = {
            nameLabel,
        },
    }
    dialogueBox:AddChild(nameRow)

    -- 文字区域（手机端左侧缩进4个字符宽度）
    local textLabel = UI.Label {
        id = "dialogueText",
        text = "",
        fontSize = isMobile and 28 or 16,
        fontFamily = "wenkai",
        fontColor = TEXT_COLOR,
        flexGrow = 1,
        flexShrink = 1,
        whiteSpace = "normal",  -- 允许自动换行（手机端字体放大后必需）
        paddingLeft = isMobile and 112 or 0,
    }
    dialogueBox:AddChild(textLabel)

    -- 底部右下角提示
    local indicatorLabel = UI.Label {
        id = "dialogueIndicator",
        text = "",
        fontSize = isMobile and 22 or 12,
        fontFamily = "wenkai",
        fontColor = GT.textFaint,
        textAlign = "right",
    }
    dialogueBox:AddChild(indicatorLabel)

    overlay:AddChild(dialogueBox)

    parent:AddChild(overlay)
    state_.overlay = overlay
    state_.portraitW = portraitW
    state_.textLabel = textLabel
    state_.nameLabel = nameLabel
    state_.indicatorLabel = indicatorLabel

    -- 淡入遮罩
    overlay:SetStyle({ opacity = 1.0 })
end

--- 是否正在显示
---@return boolean
function DialogueModal.IsActive()
    return state_ ~= nil
end

--- 强制重置（屏幕销毁时调用，不触发回调）
function DialogueModal.Reset()
    if not state_ then return end
    if state_.overlay then
        state_.overlay:Remove()
    end
    state_ = nil
end

-- ============================================================================
-- 内部逻辑
-- ============================================================================

--- 每帧更新（由外部调用，不自行订阅 Update 事件）
---@param dt number
function DialogueModal.Update(dt)
    if not state_ then return end

    -- ── 立绘滑入动画 ──
    -- ── 空格键/回车键快进对话 ──
    if not state_.closing then
        if input:GetKeyPress(KEY_SPACE) or input:GetKeyPress(KEY_RETURN) then
            DialogueModal._OnClick()
        end
    end

    -- ── 关闭淡出阶段 ──
    if state_.closing then
        state_.closeTimer = (state_.closeTimer or 0) + dt
        local t = math.min(state_.closeTimer / CLOSE_FADE_DUR, 1.0)
        local eased = 1.0 - (1.0 - t) * (1.0 - t)  -- easeOut
        if state_.overlay then
            state_.overlay:SetStyle({ opacity = 1.0 - eased })
        end
        if t >= 1.0 then
            DialogueModal._Destroy()
        end
        return  -- 关闭中不处理其他逻辑
    end

    -- ── 立绘滑入动画 ──
    if not state_.portraitDone then
        state_.portraitTime = state_.portraitTime + dt
        local t = math.min(state_.portraitTime / PORTRAIT_ANIM_DUR, 1.0)
        local ease = 1.0 - (1.0 - t) * (1.0 - t)  -- easeOut
        local curOpacity = ease
        local slideX = state_.portraitRight and -PORTRAIT_SLIDE_X or PORTRAIT_SLIDE_X
        local curTransX = slideX * (1.0 - ease)
        if state_.portraitW then
            state_.portraitW:SetStyle({ opacity = curOpacity, translateX = curTransX })
        end
        if t >= 1.0 then
            state_.portraitDone = true
        end
    end

    -- ── 打字机效果 ──
    if not state_.typewriterDone then
        local line = state_.lines[state_.lineIndex]
        if line then
            state_.charTimer = state_.charTimer + dt
            local charsToShow = math.floor(state_.charTimer * TYPEWRITER_SPEED)
            -- UTF-8 安全截取
            local displayed = DialogueModal._Utf8Sub(line, charsToShow)
            if state_.textLabel then
                state_.textLabel:SetText(displayed)
            end
            if charsToShow >= DialogueModal._Utf8Len(line) then
                state_.typewriterDone = true
                if state_.indicatorLabel then
                    local isLast = state_.lineIndex >= #state_.lines
                    state_.indicatorLabel:SetText(isLast and "[ 点击关闭 ]" or "[ 点击继续 ▶ ]")
                end
            end
        end
    end
end

function DialogueModal._OnClick()
    if not state_ then return end

    if not state_.typewriterDone then
        -- 还在打字 → 立即显示完整文字
        local line = state_.lines[state_.lineIndex]
        if line and state_.textLabel then
            state_.textLabel:SetText(line)
        end
        state_.typewriterDone = true
        if state_.indicatorLabel then
            local isLast = state_.lineIndex >= #state_.lines
            state_.indicatorLabel:SetText(isLast and "[ 点击关闭 ]" or "[ 点击继续 ▶ ]")
        end
        return
    end

    -- 打字已完成 → 推进到下一句或结束
    if state_.lineIndex < #state_.lines then
        state_.lineIndex = state_.lineIndex + 1
        state_.charIndex = 0
        state_.charTimer = 0
        state_.typewriterDone = false
        if state_.textLabel then
            state_.textLabel:SetText("")
        end
        if state_.indicatorLabel then
            state_.indicatorLabel:SetText("")
        end
    else
        -- 所有对话完毕 → 关闭
        DialogueModal._Close()
    end
end

function DialogueModal._Close()
    if not state_ then return end
    if state_.closing then return end  -- 已在关闭中
    -- 启动淡出动画，不立即销毁
    state_.closing = true
    state_.closeTimer = 0
end

--- 淡出完成后真正销毁（不调用 UnsubscribeFromEvent）
function DialogueModal._Destroy()
    if not state_ then return end
    local cb = state_.onComplete
    if state_.overlay then
        state_.overlay:Remove()
    end
    state_ = nil
    -- 注意：不调用 UnsubscribeFromEvent("Update")
    -- _HandleUpdate 开头的 if not state_ then return end 会自动跳过
    if cb then cb() end
end

-- ============================================================================
-- UTF-8 工具函数
-- ============================================================================

--- 获取 UTF-8 字符串的字符数
---@param s string
---@return number
function DialogueModal._Utf8Len(s)
    local count = 0
    local i = 1
    local len = #s
    while i <= len do
        local b = s:byte(i)
        if b < 0x80 then
            i = i + 1
        elseif b < 0xE0 then
            i = i + 2
        elseif b < 0xF0 then
            i = i + 3
        else
            i = i + 4
        end
        count = count + 1
    end
    return count
end

--- UTF-8 安全截取前 n 个字符
---@param s string
---@param n number
---@return string
function DialogueModal._Utf8Sub(s, n)
    if n <= 0 then return "" end
    local i = 1
    local len = #s
    local count = 0
    while i <= len and count < n do
        local b = s:byte(i)
        if b < 0x80 then
            i = i + 1
        elseif b < 0xE0 then
            i = i + 2
        elseif b < 0xF0 then
            i = i + 3
        else
            i = i + 4
        end
        count = count + 1
    end
    return s:sub(1, i - 1)
end

return DialogueModal

