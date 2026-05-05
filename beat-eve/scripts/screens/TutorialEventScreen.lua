-- ============================================================================
-- TutorialEventScreen — 教学事件画面（EventScreen 风格）
-- 背景图 + 双立绘（左白川泠/右老师）+ 底部对话框 + 选项分支
-- ============================================================================

local UI = require("urhox-libs/UI")
local ScreenManager = require("core.ScreenManager")
local AudioManager = require("core.AudioManager")
local Settings = require("core.Settings")
local GameRun = require("core.GameRun")
local TutorialDialogues = require("data.TutorialDialogues")
local CareerManager = require("core.CareerManager")
local GT = require("core.GameTheme")
local DMPanel = require("widgets.DMPanel")
local MaterialEditOverlay = require("widgets.MaterialEditOverlay")
local PracticeMode = require("tutorial.PracticeMode")
local FSC = require("core.FontStyleConfig")

FSC.RegisterBatch({
    ["tutorial.name"]      = { "wenkai", 17 },
    ["tutorial.text"]      = { "wenkai", 16 },
    ["tutorial.indicator"] = { "wenkai", 12 },
    ["tutorial.choice"]    = { "sans", 16 },
})

local TutorialEventScreen = {}

-- ── 配色（来自 GameTheme 统一管理）──
local COLORS = GT.screenColors("tutorial")
local TC = COLORS  -- tutorial 的 TC 字段合并到 COLORS
local TYPEWRITER_SPEED = 18   -- 字/秒
local PORTRAIT_ANIM_DUR = 0.7 -- 立绘滑入时长

-- ── 内部状态 ──────────────────────────────────────────────────
---@type Widget|nil
local root_ = nil
local state_ = nil  -- { dialogueData, lineIndex, charTimer, ... }
local matEditBtn_ = nil
local bgPanel_ = nil  -- 背景图引用（WillHide 需要）
local dialogueBox_ = nil  -- 对话框（含 DMPanel，WillHide 需要）

-- ============================================================================
-- UTF-8 工具
-- ============================================================================
local function utf8Len(s)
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

local function utf8Sub(s, n)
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

-- ============================================================================
-- Create
-- ============================================================================
function TutorialEventScreen.Create(params)
    print("[TutorialEventScreen] Create")
    local isReturn = params and params.isReturnVisit or false
    local dialogueData = isReturn
        and TutorialDialogues.PRE_BATTLE_RETURN
        or TutorialDialogues.PRE_BATTLE_FIRST

    local isMobile = Settings.IsSmallScreen()

    state_ = {
        dialogueData  = dialogueData,
        params        = params or {},
        lineIndex     = 1,
        charTimer     = 0,
        typewriterDone = false,
        phase         = "dialogue",  -- "dialogue" | "choosing" | "afterChoice" | "exit"
        -- 立绘动画
        heroAnimTime  = 0,
        heroAnimDone  = false,
        teacherAnimTime = 0,
        teacherAnimDone = false,
        heroAnimDelay   = 0.2,
        teacherAnimDelay = 0.5,
        -- UI 引用
        textLabel     = nil,
        nameLabel     = nil,
        indicatorLabel = nil,
        choicePanel   = nil,
        heroPortrait  = nil,
        teacherPortrait = nil,
        exitTimer     = nil,
    }

    -- 播放地图 BGM
    AudioManager.PlayBGM(AudioManager.BGM.MAP, 0.6)

    -- ── 背景图 ──
    bgPanel_ = UI.Panel {
        position = "absolute",
        left = 0, top = 0,
        width = "100%", height = "100%",
        zIndex = 0, pointerEvents = "none",
        backgroundImage = TutorialDialogues.EVENT_BG,
        backgroundFit = "cover",
        backgroundPosition = "center",
        opacity = 0.3,
    }

    -- ── 半透明遮罩 ──
    local maskPanel = UI.Panel {
        position = "absolute",
        left = 0, top = 0,
        width = "100%", height = "100%",
        zIndex = 0, pointerEvents = "none",
        backgroundColor = TC.maskBg,
    }

    -- ── 立绘使用逐帧动画（不预创建，在 Update 首帧创建以避免闪烁）──
    state_.heroHeight = isMobile and 70 or 80
    state_.teacherHeight = isMobile and 65 or 75
    state_.heroExtraX = isMobile and 200 or 0     -- 手机端白川泠右移200（靠近中间）
    state_.teacherExtraX = isMobile and -200 or 0 -- 手机端老师左移200（靠近中间）
    state_.heroPortrait = nil
    state_.teacherPortrait = nil
    state_.heroCreated = false
    state_.teacherCreated = false

    -- ── 对话框容器（底部）──
    -- 手机端：文本框右移150px并加宽100px(左+50右+50)，适配放大字体
    local boxMarginH = isMobile and 8 or 40
    local boxMarginL = isMobile and (boxMarginH + 150 - 50) or boxMarginH  -- 108
    local boxMarginR = isMobile and math.max(boxMarginH - 150 - 50, 0) or boxMarginH  -- 0
    local boxHeight = isMobile and 260 or 150
    dialogueBox_ = UI.Panel {
        id = "tutEventDialogueBox",
        position = "absolute",
        left = boxMarginL, right = boxMarginR,
        bottom = isMobile and 12 or 24,
        height = boxHeight,
        zIndex = 10,
        backgroundColor = { 0, 0, 0, 0 },
        borderWidth = 2,
        borderColor = COLORS.boxBorder,
        borderRadius = 12,
        overflow = "hidden",
        paddingHorizontal = 20,
        paddingVertical = 14,
        gap = 4,
        onClick = function()
            TutorialEventScreen._OnClick()
        end,
    }
    -- DMPanel 纹理背景
    dialogueBox_:AddChild(DMPanel {
        configKey = "tutorial.dialogueBox",
        position = "absolute", left = 0, top = 0,
        width = "100%", height = "100%",
        pointerEvents = "none",
    })

    -- 角色名
    local nameFont = FSC.Get("tutorial.name")
    local nameLabel = UI.Label {
        id = "tutEventName",
        text = "",
        fontSize = isMobile and 30 or nameFont.size,
        fontFamily = nameFont.face,
        fontColor = COLORS.nameTeacher,
        fontWeight = "bold",
    }
    if not isMobile then FSC.BindWidget("tutorial.name", nameLabel) end
    dialogueBox_:AddChild(nameLabel)

    -- 文字区域（手机端左侧缩进4个字符宽度）
    local textFont = FSC.Get("tutorial.text")
    local textLabel = UI.Label {
        id = "tutEventText",
        text = "",
        fontSize = isMobile and 28 or textFont.size,
        fontFamily = textFont.face,
        fontColor = COLORS.text,
        flexGrow = 1, flexShrink = 1,
        whiteSpace = "normal",  -- 允许自动换行（手机端字体放大后必需）
        paddingLeft = isMobile and 112 or 0,  -- 约4个中文字符宽度(28*4)
    }
    if not isMobile then FSC.BindWidget("tutorial.text", textLabel) end
    dialogueBox_:AddChild(textLabel)

    -- 底部提示
    local indicatorFont = FSC.Get("tutorial.indicator")
    local indicatorLabel = UI.Label {
        id = "tutEventIndicator",
        text = "",
        fontSize = isMobile and 22 or indicatorFont.size,
        fontFamily = indicatorFont.face,
        fontColor = COLORS.indicator,
        textAlign = "right",
    }
    if not isMobile then FSC.BindWidget("tutorial.indicator", indicatorLabel) end
    dialogueBox_:AddChild(indicatorLabel)

    state_.textLabel = textLabel
    state_.nameLabel = nameLabel
    state_.indicatorLabel = indicatorLabel

    -- ── 选项面板（对话完后显示）──
    local choicePanel = UI.Panel {
        id = "tutEventChoices",
        position = "absolute",
        left = 0, right = 0,
        bottom = (isMobile and 12 or 24) + boxHeight + 12,
        zIndex = 11,
        alignItems = "center",
        gap = 10,
        visibility = "hidden",
    }

    for i, choice in ipairs(dialogueData.choices) do
        local choiceBtn = UI.Button {
            id = "tutEventChoice" .. i,
            text = "",
            width = isMobile and "80%" or "50%",
            height = isMobile and 48 or 44,
            backgroundColor = { 0, 0, 0, 0 },
            borderWidth = 1,
            borderColor = COLORS.btnBorder,
            borderRadius = 10,
            overflow = "hidden",
            onClick = function()
                TutorialEventScreen._OnChoice(i)
            end,
        }
        choiceBtn:AddChild(DMPanel {
            configKey = "tutorial.choiceButton",
            position = "absolute", left = 0, top = 0,
            width = "100%", height = "100%",
            pointerEvents = "none",
        })
        local choiceFont = FSC.Get("tutorial.choice")
        local choiceLabel = UI.Label {
            text = choice.text,
            fontSize = isMobile and 15 or choiceFont.size,
            fontFamily = choiceFont.face,
            fontColor = COLORS.btnText,
            fontWeight = "bold",
            pointerEvents = "none",
        }
        if not isMobile then FSC.BindWidget("tutorial.choice", choiceLabel) end
        choiceBtn:AddChild(choiceLabel)
        choicePanel:AddChild(choiceBtn)
    end
    state_.choicePanel = choicePanel

    -- ── 组装根节点 ──
    root_ = UI.Panel {
        id = "tutorialEventRoot",
        width = "100%", height = "100%",
        backgroundColor = COLORS.bg,
        children = {
            bgPanel_,
            maskPanel,
            -- 立绘在 Update 中逐帧创建以避免闪烁
            dialogueBox_,
            choicePanel,
        },
    }

    -- 编辑材质按钮（仅GM模式）
    matEditBtn_ = MaterialEditOverlay.CreateEditButton("Tutorial", root_)
    if matEditBtn_ then root_:AddChild(matEditBtn_) end

    return root_
end

-- ============================================================================
-- Update
-- ============================================================================
function TutorialEventScreen.Update(dt)
    if not state_ then return end

    -- ── 立绘动画（手动逐帧动画，不依赖 transition，防止闪烁）──
    -- 白川泠（左侧）
    if not state_.heroAnimDone then
        if state_.heroAnimDelay > 0 then
            state_.heroAnimDelay = state_.heroAnimDelay - dt
        else
            state_.heroAnimTime = state_.heroAnimTime + dt
            local t = math.min(state_.heroAnimTime / PORTRAIT_ANIM_DUR, 1.0)
            local ease = 1.0 - (1.0 - t) * (1.0 - t)
            local curOpacity = 0.6 * ease
            local baseTransX = -40 * (1.0 - ease)
            local curTransX = baseTransX + (state_.heroExtraX or 0)

            if not state_.heroCreated then
                -- 首帧：创建立绘，初始值来自 ease 计算，不会是 0
                state_.heroCreated = true
                state_.heroPortrait = UI.Panel {
                    id = "tutEventHeroPortrait",
                    position = "absolute",
                    left = 0, bottom = 0,
                    height = state_.heroHeight .. "%",
                    aspectRatio = 1438 / 2048,  -- 白川泠事件立绘 actual 1438x2048
                    zIndex = 1, pointerEvents = "none",
                    backgroundImage = TutorialDialogues.HERO_PORTRAIT_EVENT,
                    backgroundFit = "contain",
                    opacity = curOpacity,
                    translateX = curTransX,
                }
                root_:AddChild(state_.heroPortrait)
            else
                state_.heroPortrait:SetStyle({
                    opacity = curOpacity,
                    translateX = curTransX,
                })
            end
            if t >= 1.0 then
                state_.heroAnimDone = true
                -- 入场动画结束后启用 transition，使高亮切换平滑过渡
                state_.heroPortrait:SetStyle({ transition = "opacity 0.2s easeOut" })
            end
        end
    end

    -- 老师（右侧）
    if not state_.teacherAnimDone then
        if state_.teacherAnimDelay > 0 then
            state_.teacherAnimDelay = state_.teacherAnimDelay - dt
        else
            state_.teacherAnimTime = state_.teacherAnimTime + dt
            local t = math.min(state_.teacherAnimTime / PORTRAIT_ANIM_DUR, 1.0)
            local ease = 1.0 - (1.0 - t) * (1.0 - t)
            local curOpacity = 0.6 * ease
            local baseTransX = 40 * (1.0 - ease)
            local curTransX = baseTransX + (state_.teacherExtraX or 0)

            if not state_.teacherCreated then
                -- 首帧：创建立绘，初始值来自 ease 计算，不会是 0
                state_.teacherCreated = true
                state_.teacherPortrait = UI.Panel {
                    id = "tutEventTeacherPortrait",
                    position = "absolute",
                    right = 0, bottom = 0,
                    height = state_.teacherHeight .. "%",
                    aspectRatio = 1152 / 2048,  -- yyls.png actual 1152x2048
                    zIndex = 1, pointerEvents = "none",
                    backgroundImage = TutorialDialogues.TEACHER_PORTRAIT_EVENT,
                    backgroundFit = "contain",
                    opacity = curOpacity,
                    translateX = curTransX,
                }
                root_:AddChild(state_.teacherPortrait)
            else
                state_.teacherPortrait:SetStyle({
                    opacity = curOpacity,
                    translateX = curTransX,
                })
            end
            if t >= 1.0 then
                state_.teacherAnimDone = true
                state_.teacherPortrait:SetStyle({ transition = "opacity 0.2s easeOut" })
            end
        end
    end

    -- ── 发言者高亮 ──
    if state_.phase == "dialogue" or state_.phase == "afterChoice" then
        local lines = state_.dialogueData.lines
        local currentLine = nil
        if state_.phase == "afterChoice" then
            currentLine = state_.afterChoiceLine
        elseif state_.lineIndex <= #lines then
            currentLine = lines[state_.lineIndex]
        end
        if currentLine then
            TutorialEventScreen._HighlightSpeaker(currentLine.speaker)
        end
    end

    -- ── 练习模式阶段 ──
    if state_.phase == "practice" then
        PracticeMode.Update(dt)
        return  -- 练习模式接管，不处理对话逻辑
    end

    -- ── 空格键快进对话 ──
    if state_.phase ~= "choosing" then
        if input:GetKeyPress(KEY_SPACE) or input:GetKeyPress(KEY_RETURN) then
            TutorialEventScreen._OnClick()
        end
    end

    -- ── 选项淡出完成 → 隐藏选项、开始 afterChoice 打字机 ──
    if state_.choiceFadeTimer then
        state_.choiceFadeTimer = state_.choiceFadeTimer - dt
        if state_.choiceFadeTimer <= 0 then
            state_.choiceFadeTimer = nil
            if state_.choicePanel then
                state_.choicePanel:SetStyle({ visibility = "hidden" })
            end
            -- 清空文字并开始 afterChoice 打字机（对话框本身不变）
            if state_.textLabel then state_.textLabel:SetText("") end
            if state_.indicatorLabel then state_.indicatorLabel:SetText("") end
            state_.phase = "afterChoice"
            state_.charTimer = 0
            state_.typewriterDone = false
        end
    end

    -- ── 退出延时 ──
    if state_.exitTimer then
        state_.exitTimer = state_.exitTimer - dt
        if state_.exitTimer <= 0 then
            TutorialEventScreen._DoExit()
        end
        return
    end

    -- ── 打字机效果 ──
    if state_.phase == "dialogue" then
        TutorialEventScreen._UpdateTypewriter(dt, state_.dialogueData.lines)
    elseif state_.phase == "afterChoice" then
        TutorialEventScreen._UpdateAfterChoiceTypewriter(dt)
    end
end

-- ============================================================================
-- 内部逻辑
-- ============================================================================

--- 高亮当前说话者的立绘
function TutorialEventScreen._HighlightSpeaker(speaker)
    if not state_ then return end
    local heroOpacity = (speaker == "hero") and 1.0 or 0.45
    local teacherOpacity = (speaker == "teacher") and 1.0 or 0.45
    -- 只在动画完成后控制
    if state_.heroAnimDone and state_.heroPortrait then
        state_.heroPortrait:SetStyle({ opacity = heroOpacity })
    end
    if state_.teacherAnimDone and state_.teacherPortrait then
        state_.teacherPortrait:SetStyle({ opacity = teacherOpacity })
    end
    -- 更新角色名颜色
    if state_.nameLabel then
        local name = (speaker == "hero") and TutorialDialogues.HERO_NAME or TutorialDialogues.TEACHER_NAME
        local color = (speaker == "hero") and COLORS.nameHero or COLORS.nameTeacher
        state_.nameLabel:SetText(name)
        state_.nameLabel:SetStyle({ fontColor = color })
    end
end

--- 打字机更新（主对话阶段）
function TutorialEventScreen._UpdateTypewriter(dt, lines)
    if state_.typewriterDone then return end
    local line = lines[state_.lineIndex]
    if not line then return end

    state_.charTimer = state_.charTimer + dt
    local charsToShow = math.floor(state_.charTimer * TYPEWRITER_SPEED)
    local displayed = utf8Sub(line.text, charsToShow)
    if state_.textLabel then
        state_.textLabel:SetText(displayed)
    end
    if charsToShow >= utf8Len(line.text) then
        state_.typewriterDone = true
        TutorialEventScreen._UpdateIndicator()
    end
end

--- 选择后对话的打字机
function TutorialEventScreen._UpdateAfterChoiceTypewriter(dt)
    if state_.typewriterDone then return end
    local line = state_.afterChoiceLine
    if not line then return end

    state_.charTimer = state_.charTimer + dt
    local charsToShow = math.floor(state_.charTimer * TYPEWRITER_SPEED)
    local displayed = utf8Sub(line.text, charsToShow)
    if state_.textLabel then
        state_.textLabel:SetText(displayed)
    end
    if charsToShow >= utf8Len(line.text) then
        state_.typewriterDone = true
        if state_.indicatorLabel then
            state_.indicatorLabel:SetText(T("tutorial.click_continue_short"))
        end
    end
end

--- 更新底部提示
function TutorialEventScreen._UpdateIndicator()
    if not state_ or not state_.indicatorLabel then return end
    local lines = state_.dialogueData.lines
    local isLastLine = state_.lineIndex >= #lines
    if isLastLine then
        -- 最后一句对话后不显示提示（等显示选项）
        state_.indicatorLabel:SetText("")
    else
        state_.indicatorLabel:SetText(T("tutorial.click_continue"))
    end
end

--- 点击处理
function TutorialEventScreen._OnClick()
    if not state_ then return end

    if state_.phase == "dialogue" then
        local lines = state_.dialogueData.lines
        if not state_.typewriterDone then
            -- 打字未完成 → 立即显示完整文字
            local line = lines[state_.lineIndex]
            if line and state_.textLabel then
                state_.textLabel:SetText(line.text)
            end
            state_.typewriterDone = true
            TutorialEventScreen._UpdateIndicator()
            return
        end

        -- 打字完成 → 下一句或显示选项
        if state_.lineIndex < #lines then
            state_.lineIndex = state_.lineIndex + 1
            state_.charTimer = 0
            state_.typewriterDone = false
            if state_.textLabel then state_.textLabel:SetText("") end
            if state_.indicatorLabel then state_.indicatorLabel:SetText("") end
        else
            -- 所有对话完 → 显示选项
            state_.phase = "choosing"
            if state_.indicatorLabel then state_.indicatorLabel:SetText("") end
            if state_.choicePanel then
                -- 淡入：先可见但透明，再动画至不透明
                state_.choicePanel:SetStyle({ visibility = "visible", opacity = 0 })
                state_.choicePanel:SetStyle({ transition = "opacity 0.3s easeOut", opacity = 1 })
            end
        end

    elseif state_.phase == "afterChoice" then
        if not state_.typewriterDone then
            -- 快速显示选择后的台词
            if state_.afterChoiceLine and state_.textLabel then
                state_.textLabel:SetText(state_.afterChoiceLine.text)
            end
            state_.typewriterDone = true
            if state_.indicatorLabel then
                state_.indicatorLabel:SetText(T("tutorial.click_continue_short"))
            end
            return
        end
        -- 点击→退出
        state_.exitTimer = 0.3
    end
end

--- 选项点击
function TutorialEventScreen._OnChoice(index)
    if not state_ or state_.phase ~= "choosing" then return end
    AudioManager.PlaySFX(AudioManager.SFX.UI_CLICK, 0.5)

    local choice = state_.dialogueData.choices[index]
    if not choice then return end

    state_.chosenResult = choice.result
    state_.afterChoiceLine = choice.afterLine

    -- 选项按钮淡出（对话框文字保持不变，等淡出完成后再切换到 afterChoice）
    if state_.choicePanel then
        state_.choicePanel:SetStyle({ transition = "opacity 0.4s easeInOut", opacity = 0 })
    end
    state_.phase = "choiceFading"  -- 防止淡出期间重复点击
    state_.choiceFadeTimer = 0.45  -- 淡出完成后再切换到 afterChoice 阶段
end

--- 退出逻辑
function TutorialEventScreen._DoExit()
    if not state_ then return end
    local result = state_.chosenResult or "map"
    local params = state_.params

    if result == "practice" then
        -- 进入练习模式（不切 Screen，在当前事件画面上叠加）
        print("[TutorialEventScreen] → practice phase")
        state_.phase = "practice"
        -- 隐藏对话 UI
        if dialogueBox_ then dialogueBox_:SetStyle({ visibility = "hidden", opacity = 0, pointerEvents = "none" }) end
        if state_.choicePanel then state_.choicePanel:SetStyle({ visibility = "hidden", opacity = 0, pointerEvents = "none" }) end
        if state_.indicatorLabel then state_.indicatorLabel:SetText("") end
        -- 隐藏材质编辑按钮
        if matEditBtn_ then matEditBtn_:SetStyle({ visibility = "hidden", pointerEvents = "none" }) end
        -- 立绘降暗（练习模式下立绘不抢焦点）
        if state_.heroPortrait then state_.heroPortrait:SetStyle({ opacity = 0.2 }) end
        if state_.teacherPortrait then state_.teacherPortrait:SetStyle({ opacity = 0.2 }) end
        -- 创建 PracticeMode（练习完成后 → 切到教学战）
        PracticeMode.Create(root_, {
            onComplete = function()
                TutorialEventScreen._SwitchToBattle()
            end,
        })

    elseif result == "battle" then
        -- 直接进入教学战斗（从练习完成后的回调走这里）
        TutorialEventScreen._SwitchToBattle()
    else
        -- 选否 → 设标记 + 清除教学战完成标记（覆盖上一局的状态）+ 进地图
        Settings.MarkZeroTutorialShown()
        Settings.ClearTutorialBattleDone()
        ScreenManager.Switch("map")
    end
end

--- 切换到教学战斗（练习完成后 或 直接进战斗）
function TutorialEventScreen._SwitchToBattle()
    local params = state_ and state_.params or {}
    -- 先清理 PracticeMode（如果存在）— 转场到战斗，跳过 MAP BGM 恢复
    PracticeMode.Destroy({ skipBgmRestore = true })
    -- 切换到战斗
    local bgmPath, beatMapPath, audioOffset = AudioManager.GetBattleBGM("tutorial")
    ScreenManager.Switch("battle_v2", {
        enemyId = "music_teacher",
        isTutorial = true,
        isReturnVisit = params.isReturnVisit or false,
        fromMap = false,
        mapLayer = 0,
        nodeType = "tutorial",
        bgmPath = bgmPath,
        beatMapPath = beatMapPath,
        audioOffset = audioOffset,
    })
end

-- ============================================================================
-- WillHide / Destroy
-- ============================================================================

--- 屏幕切换前清理（backgroundImage 不继承父级 opacity，必须直接设 0）
function TutorialEventScreen.WillHide()
    if not root_ then return end
    local fadeStyle = { opacity = 0 }
    local hideStyle = { opacity = 0, visibility = "hidden" }  -- visibility:hidden 使 renderWidgetTree 跳过 DMPanel 渲染
    -- 先清理 PracticeMode（如果存在）
    PracticeMode.Destroy()
    -- backgroundImage 元素 (BUG-15 Pattern 21)
    if state_ then
        if state_.heroPortrait then state_.heroPortrait:SetStyle(fadeStyle) end
        if state_.teacherPortrait then state_.teacherPortrait:SetStyle(fadeStyle) end
        -- choicePanel 含 tutorial.choiceButton DMPanel
        if state_.choicePanel then state_.choicePanel:SetStyle(hideStyle) end
    end
    if bgPanel_ then bgPanel_:SetStyle(fadeStyle) end
    -- dialogueBox 含 tutorial.dialogueBox DMPanel（NanoVG 渲染，不继承父级 opacity）
    if dialogueBox_ then dialogueBox_:SetStyle(hideStyle) end
    -- matEditBtn
    if matEditBtn_ then matEditBtn_:SetStyle(fadeStyle) end
end

function TutorialEventScreen.Destroy()
    print("[TutorialEventScreen] Destroy")
    -- 先清理 PracticeMode（如果存在）
    PracticeMode.Destroy()
    if MaterialEditOverlay.IsOpen and MaterialEditOverlay.IsOpen() then
        MaterialEditOverlay.Close()
    end
    state_ = nil
    root_ = nil
    matEditBtn_ = nil
    bgPanel_ = nil
    dialogueBox_ = nil
end

return TutorialEventScreen

