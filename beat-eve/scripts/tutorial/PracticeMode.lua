-- ============================================================================
-- PracticeMode.lua — 节奏练习模式（减法方案 v14）
-- 核心思路：调用 BattleUIBuilder.BuildUITree 获取完整战斗 UI，
-- 然后 **移除** 不需要的元素（RemoveChild），保留节奏轨道 + 跟拍键 + 音按钮。
-- v14: 不再绕开 UI 框架！用 RemoveChild 代替 visibility:hidden，
-- 保持 Yoga 布局树干净，OnPointerDown 原生生效（和战斗模式完全一致）。
-- ============================================================================

local UI = require("urhox-libs/UI")
local BattleUIBuilder = require("battle.BattleUIBuilder")
local RhythmTrackV3 = require("widgets.RhythmTrackV3")
local RhythmEngineV2 = require("battle.RhythmEngineV2")
local AudioManager = require("core.AudioManager")
local BattleTextFX = require("widgets.BattleTextFX")
local BattleSideAnnounce = require("widgets.BattleSideAnnounce")
local Settings = require("core.Settings")
local GT = require("core.GameTheme")
local PauseMenu = require("widgets.PauseMenu")
local DMPanel = require("widgets.DMPanel")
local FancySlider = require("widgets.FancySlider")
local ArrowIcon = require("widgets.ArrowIcon")

local SFX = AudioManager.SFX

local PracticeMode = {}

-- ── 常量 ─────────────────────────────────────────────────────
local BPM = 80
local BEAT_DUR = 60 / BPM
local HIT_WINDOW = 0.20        -- ±200ms 容错（练习模式宽松一点）
local HITS_FOR_SKILL = 5       -- 出现技能拍的命中数（留出语音播放间隔）
local CHARGE_FOR_READY = 3     -- 解锁"准备好了"需要的蓄力次数
local HITS_FOR_READY = 15      -- 解锁"准备好了"的跟拍命中数
local CHARGE_CAP = 3            -- 蓄力槽上限

local VOICE = {
    rhythm     = "audio/voice/teacher_v08_rhythm.ogg",
    skill_beat = "audio/voice/teacher_v09_skill_beat.ogg",
    ready      = "audio/voice/teacher_v10_ready.ogg",
}
-- Sound.length 对 OGG 返回值不准，硬编码 ffprobe 实测时长（秒）
local VOICE_DURATION = {
    rhythm     = 4.3,
    skill_beat = 6.3,
    ready      = 10.3,
}
local SUBTITLE = {
    rhythm     = "看到紫色的节拍条了吗？跟着它按跟拍键就好~",
    skill_beat = "注意金色的技能节拍条！那是释放技能的时机！\n跟着它按技能键「音」",
    ready      = "手感不错嘛~那我们正式来一局练习赛吧！\n拿着这把电吉他，我们去外面舞台那边，\n我陪你练一局，边打边教你~",
}

-- 命中品质判定
local PERFECT_WINDOW = 0.06    -- ±60ms
local GREAT_WINDOW   = 0.12    -- ±120ms

-- ── 模块状态 ──────────────────────────────────────────────────
local state_       = nil   -- 运行时状态
local ui_          = nil   -- BuildUITree 写入的 UI 引用表
local battle_      = nil   -- mock 战斗状态
local rootWidget_  = nil   -- BuildUITree 返回的根控件
local parentRoot_  = nil   -- TutorialEventScreen 的根控件（用于放置 overlay UI）
local readyBtn_    = nil
local readyHint_   = nil
local subtitleLabel_ = nil
local onComplete_  = nil   -- 练习完成回调
local origBgmGain_ = nil   -- 保存原 BGM 增益
local destroyed_       = false -- 防止多次 Destroy
local announceWidget_  = nil   -- BattleSideAnnounce（蓄力+1报幕）
local readyContainer_  = nil   -- 准备好了 按钮+提示 容器
local offsetPanel_     = nil   -- 节拍偏移调节面板
local offsetWrapper_   = nil   -- 偏移面板居中包装器
local pauseBtn_        = nil   -- 暂停/设置按钮
local calibrationMode_ = false -- 校准模式标志（精简版，无教学/立绘/解锁）
local calibrationBg_   = nil   -- 校准模式背景面板
local calibrationOrigMusicVol_ = nil  -- 校准模式进入前的音乐音量
local practiceResumed_ = false  -- 防止 onResume 被 Modal 双重触发

-- monkey-patch 备份
local orig_ = {}

-- ============================================================================
-- 节拍生成（无限循环节拍表）
-- ============================================================================
local function generateVisibleBeats(elapsed, lookAhead, lookBehind, showChoice)
    local result = {}
    local minTime = elapsed - lookBehind
    local maxTime = elapsed + lookAhead
    local firstIdx = math.max(1, math.floor(minTime / BEAT_DUR) + 1)
    local lastIdx  = math.floor(maxTime / BEAT_DUR) + 2

    for i = firstIdx, lastIdx do
        local t = (i - 1) * BEAT_DUR
        if t >= minTime and t <= maxTime then
            local pos = ((i - 1) % 4) + 1            -- 1,2,3,4 循环
            local measureNum = math.floor((i - 1) / 4) + 1
            local isChoice = showChoice and (pos == 4) -- 第4拍为技能拍
            local hitQuality = state_ and state_.hitBeats[i]
            local beatState = hitQuality or "pending"  -- "perfect"/"hit"/"pending"
            table.insert(result, {
                globalIndex = i,
                timestamp   = t,
                position    = pos,
                localBeat   = pos,
                measureNum  = measureNum,
                state       = beatState,
                isChoice    = isChoice,
            })
        end
    end
    return result
end

-- ============================================================================
-- Monkey-patch：让 RhythmTrackV3 读到练习模式的虚拟数据
-- ============================================================================
local function installPatches()
    orig_.GetState        = RhythmEngineV2.GetState
    orig_.GetVisibleBeats = RhythmEngineV2.GetVisibleBeats
    orig_.GetBPM          = RhythmEngineV2.GetBPM
    orig_.GetBGMTime      = AudioManager.GetBGMTime

    RhythmEngineV2.GetState = function()
        local e = state_ and state_.elapsed or 0
        local offsetMs = (Settings.GetAudioOffset and Settings.GetAudioOffset()) or 0
        local eWithOffset = e + offsetMs / 1000
        return {
            active = true,
            currentMeasure   = math.floor(eWithOffset / (BEAT_DUR * 4)) + 1,
            totalMeasures    = 999,
            measureBeatCount = 4,
            beatStates       = { "pending", "pending", "pending", "pending" },
            hitCount     = state_ and state_.hitCount or 0,
            perfectCount = 0,
            missCount    = 0,
            pianoMode    = false,
            choiceBeats  = {},
            choiceBeatCompleted = false,
            newBeatReached      = nil,
            bgmTime        = eWithOffset,
            missThreshold  = 999,
        }
    end

    RhythmEngineV2.GetVisibleBeats = function(lookAhead, lookBehind)
        if not state_ then return {} end
        local showChoice = (state_.phase ~= "FOLLOW")
        local offsetMs = (Settings.GetAudioOffset and Settings.GetAudioOffset()) or 0
        return generateVisibleBeats(state_.elapsed + offsetMs / 1000, lookAhead, lookBehind, showChoice)
    end

    RhythmEngineV2.GetBPM = function() return BPM end

    AudioManager.GetBGMTime = function()
        local t = state_ and state_.elapsed or 0
        local offsetMs = (Settings.GetAudioOffset and Settings.GetAudioOffset()) or 0
        return t + offsetMs / 1000
    end
end

local function removePatches()
    if orig_.GetState        then RhythmEngineV2.GetState        = orig_.GetState end
    if orig_.GetVisibleBeats then RhythmEngineV2.GetVisibleBeats = orig_.GetVisibleBeats end
    if orig_.GetBPM          then RhythmEngineV2.GetBPM          = orig_.GetBPM end
    if orig_.GetBGMTime      then AudioManager.GetBGMTime        = orig_.GetBGMTime end

    orig_ = {}
end

-- ============================================================================
-- 语音排队/打断系统
-- ============================================================================
--- 获取语音时长（使用硬编码实测值，Sound.length 对 OGG 不准）
---@param key string VOICE 表中的 key
---@return number 时长（秒），失败回退 4.0
local function getVoiceDuration(key)
    local dur = VOICE_DURATION[key]
    if dur then
        return dur
    end
    return 4.0
end

--- 立即播放一条语音+字幕
local function playVoiceImmediate(key)
    if not state_ then return end
    AudioManager.PlayVoice(VOICE[key], 0.9)
    if subtitleLabel_ then
        subtitleLabel_:SetText(SUBTITLE[key] or "")
        subtitleLabel_:SetStyle({ opacity = 1 })
        state_.subtitleTimer = 6.0
    end
    state_.voiceBusy = getVoiceDuration(key)
end

--- 播放语音（新语音直接打断旧语音）
---@param key string 语音 key
---@param _interrupt? boolean 保留参数兼容
local function playVoice(key, _interrupt)
    if not state_ or state_.voicePlayed[key] then return end
    state_.voicePlayed[key] = true
    playVoiceImmediate(key)
end

-- ============================================================================
-- 跟拍图标反馈
-- ============================================================================
local function setRhythmIcon(iconState)
    if not ui_ or not ui_.rhythmBtn then return end
    local img
    if iconState == "success" then
        img = ui_.rhythmIconSuccess
    elseif iconState == "fail" then
        img = ui_.rhythmIconFail
    else
        img = ui_.rhythmIconIdle
    end
    ui_.rhythmBtn:SetStyle({ backgroundImage = img })
end

-- ============================================================================
-- 阶段转换检查
-- ============================================================================
local function checkPhaseTransition()
    if not state_ then return end
    -- FOLLOW → SKILL（只数 perfect/great）
    if state_.phase == "FOLLOW" and state_.onBeatCount >= HITS_FOR_SKILL then
        state_.phase = "SKILL"
        state_.chargeCount = 0
        print("[PracticeMode] Phase → SKILL")
        if not calibrationMode_ then playVoice("skill_beat") end
        -- 启用"音"按钮
        if ui_.skillBtns and ui_.skillBtns.charge then
            ui_.skillBtns.charge:SetDisabled(false)
            ui_.skillBtns.charge.props.disabled = false
        end
        if ui_.skillGreyOverlays and ui_.skillGreyOverlays.charge then
            ui_.skillGreyOverlays.charge:SetStyle({ opacity = 0 })
        end
        -- 创建练习专用蓄力槽（校准模式不需要蓄力槽）
        if not calibrationMode_ and not ui_.practiceChargePanel then
            local panel, slots = BattleUIBuilder.CreateChargeSlots(CHARGE_CAP, "player")
            ui_.practiceChargePanel = panel
            ui_.playerChargeSlots = slots
            local chargeFrame = ui_.skillFrames and ui_.skillFrames.charge
            if chargeFrame and chargeFrame.parent then
                chargeFrame.parent:AddChild(panel)
            elseif parentRoot_ then
                parentRoot_:AddChild(panel)
            end
        end
    end
    -- 解锁"准备好了"（双条件：跟拍 + 蓄力）
    local chargeOK = (state_.chargeCount or 0) >= CHARGE_FOR_READY
    if not state_.readyUnlocked and state_.onBeatCount >= HITS_FOR_READY and chargeOK then
        state_.readyUnlocked = true
        print("[PracticeMode] Ready unlocked!")
        if readyBtn_ then
            readyBtn_:SetDisabled(false)
            readyBtn_:SetStyle({
                imageTint = { 255, 200, 80, 220 },
                textColor = { 255, 245, 220, 255 },
            })
        end
        if readyHint_ then readyHint_:SetText("开始练习赛！") end
    end
end

-- ============================================================================
-- 命中检测
-- ============================================================================
local function findNearestBeat(elapsed, requireChoice)
    local bestDist = HIT_WINDOW
    local bestIdx = nil
    local centerIdx = math.floor(elapsed / BEAT_DUR) + 1
    for i = centerIdx - 2, centerIdx + 2 do
        if i >= 1 and not (state_.hitBeats[i]) then
            local t = (i - 1) * BEAT_DUR
            local pos = ((i - 1) % 4) + 1
            local isChoice = (pos == 4)
            local matches = requireChoice and isChoice or (not requireChoice and not isChoice)
            -- FOLLOW 阶段所有拍都不是 choice
            if state_.phase == "FOLLOW" and not requireChoice then
                matches = true
            end
            if matches then
                local dist = math.abs(t - elapsed)
                if dist < bestDist then
                    bestDist = dist
                    bestIdx = i
                end
            end
        end
    end
    return bestIdx, bestDist
end

local function getHitQuality(dist)
    if dist <= PERFECT_WINDOW then return "perfect"
    elseif dist <= GREAT_WINDOW then return "great"
    else return "good"
    end
end

--- 跟拍命中处理
local function registerHit(beatIdx, dist)
    local quality = getHitQuality(dist)
    local isPerfect = (quality == "perfect")
    state_.hitBeats[beatIdx] = isPerfect and "perfect" or "hit"
    state_.hitCount = state_.hitCount + 1
    if quality == "perfect" or quality == "great" then
        state_.onBeatCount = state_.onBeatCount + 1
    end
    battle_.rhythmCombo_ = (battle_.rhythmCombo_ or 0) + 1
    if isPerfect then
        AudioManager.PlaySFX(SFX.PERFECT_HIT, 0.9)
    else
        AudioManager.PlaySFX(SFX.HIT_DRUM, 1.0)
    end
    if ui_.rhythmTrack and ui_.rhythmTrack.NotifyHit then
        ui_.rhythmTrack:NotifyHit(beatIdx, isPerfect)
    end
    setRhythmIcon("success")
    state_.rhythmIconTimer = 0.3
    checkPhaseTransition()
end

--- 技能拍命中处理
local function registerSkillHit(beatIdx, dist)
    local quality = getHitQuality(dist)
    local isPerfect = (quality == "perfect")
    state_.hitBeats[beatIdx] = isPerfect and "perfect" or "hit"
    state_.hitCount = state_.hitCount + 1
    if quality == "perfect" or quality == "great" then
        state_.onBeatCount = state_.onBeatCount + 1
    end
    if calibrationMode_ then
        state_.chargeCount = (state_.chargeCount or 0) + 1  -- 校准模式无上限
    else
        state_.chargeCount = math.min((state_.chargeCount or 0) + 1, CHARGE_CAP)
    end
    AudioManager.PlaySFX(SFX.CHARGE_UP, 0.9)
    if ui_.playerChargeSlots then
        BattleUIBuilder.UpdateChargeSlots(ui_.playerChargeSlots, state_.chargeCount, "player")
    end
    -- 蓄力命中不调用 NotifyHit（不弹 PERFECT/GOOD 碎字），只用报幕
    if announceWidget_ then
        announceWidget_:Push("蓄力+1")
    end
    checkPhaseTransition()
end

-- ── 跟拍按钮弹跳辅助 ──
local function bounceRhythmBtn()
    if ui_.rhythmBtn then
        ui_.rhythmBtn:SetStyle({ scale = 0.85 })
    end
    if ui_.rhythmFrame then
        local ac = GT.accent or { 255, 200, 80 }
        ui_.rhythmFrame:SetStyle({
            borderColor = { ac[1], ac[2], ac[3], 180 },
            scale = 0.92,
        })
    end
    battle_.rhythmBtnBounceTimer_ = 0.12
end

-- ── 音按钮弹跳辅助 ──
local function bounceChargeBtn()
    if ui_.skillBtns and ui_.skillBtns.charge then
        ui_.skillBtns.charge:SetStyle({ scale = 0.85 })
    end
    if not BattleUIBuilder.skillBounceTimers_ then
        BattleUIBuilder.skillBounceTimers_ = {}
    end
    BattleUIBuilder.skillBounceTimers_["charge"] = 0.12
end

local function onRhythmHit()
    if not state_ or state_.exitTimer then return end
    bounceRhythmBtn()
    local offsetSec = ((Settings.GetAudioOffset and Settings.GetAudioOffset()) or 0) / 1000
    local idx, dist = findNearestBeat(state_.elapsed + offsetSec, false)
    if idx then
        registerHit(idx, dist)
    else
        AudioManager.PlaySFX(SFX.UI_CLICK, 0.3)
    end
end

local function onChargeHit()
    if not state_ or state_.phase == "FOLLOW" or state_.exitTimer then return end
    bounceChargeBtn()
    local offsetSec = ((Settings.GetAudioOffset and Settings.GetAudioOffset()) or 0) / 1000
    local idx, dist = findNearestBeat(state_.elapsed + offsetSec, true)
    if idx then
        registerSkillHit(idx, dist)
    else
        AudioManager.PlaySFX(SFX.UI_CLICK, 0.3)
    end
end

local function onReadyClick()
    if not state_ or not state_.readyUnlocked or state_.exitTimer then return end
    print("[PracticeMode] Ready clicked!")
    AudioManager.PlaySFX(SFX.UI_CLICK, 0.5)
    playVoice("ready", true)
    if readyBtn_ then readyBtn_:SetDisabled(true) end
    if subtitleLabel_ then
        subtitleLabel_:SetText(SUBTITLE.ready)
        subtitleLabel_:SetStyle({ opacity = 1 })
    end
    local readyDur = getVoiceDuration("ready")
    state_.exitTimer = readyDur + 1.0
end

-- ============================================================================
-- 减法核心（v14：RemoveChild 代替 visibility:hidden）
-- 从 Yoga 布局树中彻底移除不需要的元素，保持布局干净
-- ============================================================================

--- 安全移除元素：从父节点 RemoveChild
---@param root Widget 根控件（用于 FindById）
---@param id string 元素 ID
local function removeElementById(root, id)
    local el = root:FindById(id)
    if el and el.parent then
        el.parent:RemoveChild(el)
    end
end

local function applySubtraction(root)
    -- 1. 根节点透明（露出事件背景）
    root:SetStyle({ backgroundColor = { 0, 0, 0, 0 } })

    -- 2. 顶栏：直接移除（不再 height:0 + visibility:hidden）
    local topBar = root:FindById("topBar")
    if topBar and topBar.parent then
        topBar.parent:RemoveChild(topBar)
    end

    -- 3. 舞台区域：移除立绘、信息面板、意图等
    removeElementById(root, "stageBgImage")
    removeElementById(root, "playerPortrait")
    removeElementById(root, "enemyPortrait")
    removeElementById(root, "playerInfoPanel")
    removeElementById(root, "enemyInfoPanel")
    removeElementById(root, "intentBadge")

    -- 3.5. 移除无 id 的椭圆阴影（stageContainer 中 borderRadius=100 的小 Panel）
    local stageContainer = root:FindById("stageContainer")
    if stageContainer and stageContainer.children then
        local toRemove = {}
        for _, child in ipairs(stageContainer.children) do
            if child and child.props and not child.props.id and child.props.borderRadius == 100 then
                table.insert(toRemove, child)
            end
        end
        for _, el in ipairs(toRemove) do
            stageContainer:RemoveChild(el)
        end
    end

    -- 4. 底部信息行：移除回合 & 阶段标签，保留中间标签
    removeElementById(root, "roundLabel")
    removeElementById(root, "phaseLabel")
    local rhythmLabel = root:FindById("rhythmLabel")
    if rhythmLabel then
        if calibrationMode_ then
            rhythmLabel:SetText("延迟校准")
            rhythmLabel:SetStyle({ fontColor = { 255, 215, 0, 255 } })  -- 金色
        else
            rhythmLabel:SetText("节奏练习")
            rhythmLabel:SetStyle({ fontColor = GT.accent })
        end
    end

    -- 5. rhythmZone：去掉边框/阴影/圆角，设 overflow=visible
    local rhythmZone = root:FindById("rhythmZone")
    if rhythmZone then
        rhythmZone:SetStyle({
            borderWidth = 0,
            borderColor = { 0, 0, 0, 0 },
            boxShadow = nil,
            borderRadius = 0,
            overflow = "visible",
        })
    end
    -- rhythmFrame 也解除 overflow
    if ui_.rhythmFrame then
        ui_.rhythmFrame:SetStyle({ overflow = "visible" })
    end
    -- 移除 infoBarDM（不再 height:0）
    if ui_.infoBarDM and ui_.infoBarDM.parent then
        ui_.infoBarDM.parent:RemoveChild(ui_.infoBarDM)
    end

    -- 6. 移除 3 个技能按钮容器（静/奏/鸣），只留"音"
    for _, action in ipairs({ "defend", "attackSmall", "attackBig" }) do
        local frame = root:FindById("frame_" .. action)
        if frame and frame.parent then
            -- frame 的 parent 是 container（chargeCtn/defCtn/...），整个移除
            local container = frame.parent
            if container and container.parent then
                container.parent:RemoveChild(container)
            end
        end
    end

    -- 7. "音"按钮装饰框简化
    local frameCharge = root:FindById("frame_charge")
    if frameCharge then
        frameCharge:SetStyle({
            borderWidth = 0,
            borderColor = { 0, 0, 0, 0 },
            boxShadow = nil,
        })
    end

    -- 8. "音"按钮：校准模式直接启用，教学模式初始禁用
    if calibrationMode_ then
        if ui_.skillBtns and ui_.skillBtns.charge then
            ui_.skillBtns.charge:SetDisabled(false)
            ui_.skillBtns.charge.props.disabled = false
        end
        if ui_.skillGreyOverlays and ui_.skillGreyOverlays.charge then
            ui_.skillGreyOverlays.charge:SetStyle({ opacity = 0 })
        end
    else
        if ui_.skillBtns and ui_.skillBtns.charge then
            ui_.skillBtns.charge:SetDisabled(true)
            ui_.skillBtns.charge.props.disabled = true
        end
        if ui_.skillGreyOverlays and ui_.skillGreyOverlays.charge then
            ui_.skillGreyOverlays.charge:SetStyle({ opacity = 0.6 })
        end
    end

    -- 9. 启用跟拍按钮（必须同时设 SetDisabled + props.disabled）
    if ui_.rhythmBtn then
        ui_.rhythmBtn:SetDisabled(false)
        ui_.rhythmBtn.props.disabled = false
    end

    -- 10. 移除教程标签
    removeElementById(root, "tutorialLabel")
    removeElementById(root, "tutorialContainer")

    -- 11. 移除暂停、图鉴、导航按钮（如果 topBar 已移除，这些已随之移除）
    removeElementById(root, "pauseBtn")
    removeElementById(root, "encyclopediaBtn")
    removeElementById(root, "navigationBtn")

    -- 12. 移除乐器/技艺装备面板
    removeElementById(root, "playerLoadoutPanel")
    removeElementById(root, "enemyLoadoutPanel")

    -- 13. 移除手机端技能区占位符（如果存在）
    removeElementById(root, "skillZonePlaceholder")

    print("[PracticeMode] v14 applySubtraction: elements removed from Yoga tree")
end

-- ============================================================================
-- Create
-- ============================================================================
---@param parentRoot Widget TutorialEventScreen 的根控件
---@param params table { onComplete: function }
function PracticeMode.Create(parentRoot, params)
    print("[PracticeMode] Create (v14 RemoveChild)")
    onComplete_ = params and params.onComplete
    calibrationMode_ = params and params.calibrationMode or false
    parentRoot_ = parentRoot
    destroyed_ = false
    practiceResumed_ = false

    -- 初始化状态
    state_ = {
        elapsed         = 0,
        hitCount        = 0,
        onBeatCount     = 0,
        chargeCount     = 0,
        hitBeats        = {},
        phase           = calibrationMode_ and "SKILL" or "FOLLOW",  -- 校准模式直接三紫一黄
        voicePlayed     = {},
        voiceQueue      = {},
        voiceBusy       = nil,
        readyUnlocked   = false,
        rhythmIconTimer = nil,
        subtitleTimer   = nil,
        exitTimer       = nil,
        voiceDelayTimer = calibrationMode_ and nil or 1.5,  -- 校准模式跳过入场语音
    }

    -- 降低 BGM 音量（校准模式不切歌，保持当前屏幕的 BGM）
    if calibrationMode_ then
        origBgmGain_ = nil  -- 校准模式：Destroy 时跳过 BGM 恢复，由调用方管理
        -- 静音 BGM — 校准模式需要安静环境听 tick 音
        calibrationOrigMusicVol_ = AudioManager.GetVolumes().music
        AudioManager.SetMusicVolume(0)
    else
        origBgmGain_ = 0.6
        AudioManager.PlayBGM(AudioManager.BGM.MAP, 0.12)
    end

    -- 安装 monkey-patch（必须在创建 RhythmTrackV3 之前）
    installPatches()

    -- 创建 RhythmTrackV3
    ui_ = {}
    ui_.rhythmTrack = RhythmTrackV3 {
        height = "100%", width = "100%",
        prepMeasures = 0,
        devMode = false,
        onMiss = function() end,
    }

    -- 构造 mock 战斗状态
    battle_ = {
        enemyData = {
            id = "practice_dummy",
            name = "",
            hp = 100,
            chargeCap = 2,
            battleBg = nil,
        },
        enemyHp = 100, enemyMaxHp = 100,
        enemyCharge = 0, enemyChargeCap = 2,
        enemyIntent = "",
        enemyPortrait = nil,
        enemyPortraitOffset = 0,
        enemyGender = nil,
        enemyLoadout = {},
        playerCharge = 0,
        playerConsecDefend = 0, enemyConsecDefend = 0,
        playerShield = 0, enemyShield = 0,
        round = 1,
        phase = "rhythm",
        phaseTimer = 0,
        battleOver = false,
        fromMap = false,
        devMode = false,
        rhythmCombo_ = 0,
        rhythmBtnBounceTimer_ = nil,
        prepMeasuresTotal = 0,
        nodeType = "practice",
        isTutorial = true,
    }

    -- 调用 BuildUITree（获取完整战斗 UI）
    local callbacks = {
        onPause       = function() end,
        onEncyclopedia = function() end,
        onNavigation  = function() end,
        onRhythmHit   = onRhythmHit,
        onActionSelected = function(action)
            if action == "charge" then onChargeHit() end
        end,
    }
    rootWidget_ = BattleUIBuilder.BuildUITree(battle_, ui_, callbacks)

    -- ── v14 减法：RemoveChild 移除不需要的元素 ──
    applySubtraction(rootWidget_)

    -- ── v14: 不需要任何 raw input bypass ──
    -- OnPointerDown 回调由 BattleUIBuilder 设置，和战斗模式完全一致。
    -- 由于 applySubtraction 用 RemoveChild 而非 visibility:hidden，
    -- Yoga 布局树干净，hit-test 坐标系与渲染一致，触摸直接生效。
    print("[PracticeMode] v14: no input bypass needed, OnPointerDown works natively")

    -- ── 双边紫色标志 ──
    if ui_.rhythmTrack then
        ui_.rhythmTrack.practiceMode_ = true
    end

    -- ── 添加练习专用 UI（挂到 parentRoot） ──
    local isMobile = Settings.IsSmallScreen()
    local safeMargin = Settings.GetSafeMargin()

    if calibrationMode_ then
        -- ── 校准模式：只有"返回"按钮，无解锁条件 ──
        local returnW = isMobile and 160 or 140
        local returnH = isMobile and 50 or 42
        readyBtn_ = UI.Button {
            id = "practiceReturnBtn",
            text = "返回",
            width = returnW, height = returnH,
            fontSize = isMobile and 17 or 15,
            fontWeight = "bold",
            backgroundImage = "image/btn_rect_frame.png",
            backgroundFit = "fill",
            imageTint = { 255, 200, 80, 220 },
            borderRadius = 8,
            borderWidth = 0,
            textColor = { 255, 245, 220, 255 },
            zIndex = 100,
            onClick = function()
                AudioManager.PlaySFX(SFX.UI_CLICK, 0.5)
                local cb = onComplete_  -- Destroy 会清空 onComplete_，先保存引用
                PracticeMode.Destroy({ skipBgmRestore = false })
                if cb then cb() end
            end,
        }
        readyContainer_ = UI.Panel {
            id = "practiceReadyContainer",
            position = "absolute",
            left = 0, right = 0,
            bottom = 30 + safeMargin,
            flexDirection = "column",
            alignItems = "center",
            zIndex = 100,
            pointerEvents = "box-none",
        }
        readyContainer_:AddChild(readyBtn_)
        parentRoot:AddChild(readyContainer_)
    else
        -- ── "准备好了" 按钮（粉笔纹理，与暂停菜单同款） ──
        local readyW = isMobile and 200 or 170
        local readyH = isMobile and 56 or 48
        local borderFaint = GT.borderFaint or { 150, 150, 150 }
        local rectTint = { borderFaint[1], borderFaint[2], borderFaint[3], 200 }
        readyBtn_ = UI.Button {
            id = "practiceReadyBtn",
            text = "准备好了",
            width = readyW, height = readyH,
            fontSize = isMobile and 18 or 16,
            fontWeight = "bold",
            variant = "primary",
            disabled = true,
            backgroundImage = "image/btn_rect_frame.png",
            backgroundFit = "fill",
            imageTint = { 100, 100, 100, 150 },
            borderRadius = 8,
            borderWidth = 0,
            textColor = { 150, 150, 150, 255 },
            transition = "imageTint 0.3s easeOut, textColor 0.3s easeOut",
            zIndex = 100,
            onClick = function() onReadyClick() end,
        }

        -- "准备好了"进度提示
        readyHint_ = UI.Label {
            id = "practiceReadyHint",
            text = string.format("踩拍 (0/%d) + 蓄力 (0/%d)", HITS_FOR_READY, CHARGE_FOR_READY),
            fontSize = isMobile and 12 or 11,
            fontColor = { 180, 180, 180, 160 },
            marginTop = 4,
            textAlign = "center",
            pointerEvents = "none",
        }

        -- 容器：手机端居中，PC端靠右下
        readyContainer_ = UI.Panel {
            id = "practiceReadyContainer",
            position = "absolute",
            left = 0, right = 0,
            bottom = 30 + safeMargin,
            flexDirection = "column",
            alignItems = isMobile and "center" or "flex-end",
            paddingRight = isMobile and 0 or (20 + safeMargin),
            zIndex = 100,
            pointerEvents = "box-none",
        }
        readyContainer_:AddChild(readyBtn_)
        readyContainer_:AddChild(readyHint_)
        parentRoot:AddChild(readyContainer_)

        -- 字幕条
        subtitleLabel_ = UI.Label {
            id = "practiceSubtitle",
            text = "",
            position = "absolute",
            left = isMobile and "5%" or 200, width = isMobile and "90%" or "80%",
            bottom = isMobile and (260 + safeMargin) or 50,
            fontSize = isMobile and 15 or 14,
            fontColor = { 255, 255, 220, 230 },
            textAlign = "center",
            whiteSpace = "normal",
            textShadow = { x = 0, y = 1, blur = 4, color = { 0, 0, 0, 200 } },
            paddingHorizontal = 10, paddingVertical = 6,
            opacity = 0,
            transition = "opacity 0.4s easeOut",
            zIndex = 100,
            pointerEvents = "none",
        }
        parentRoot:AddChild(subtitleLabel_)
    end

    -- ── 蓄力报幕组件（偏移面板箭头旁边，技能区那一侧） ──
    -- 手机默认: 右手=技能区 → 蓄力报幕在偏移面板右侧
    -- 交换后:   左手=技能区 → 蓄力报幕在偏移面板左侧
    local swapped = Settings.GetSwapHands and Settings.GetSwapHands() or false
    local skillOnRight = not swapped  -- 默认技能在右
    local announceProps = {
        side = skillOnRight and "right" or "left",
        fontSize = isMobile and 20 or 16,
        position = "absolute",
        top = isMobile and "40%" or "46%",
        width = isMobile and "18%" or "15%", height = "15%",
        zIndex = 101,
        pointerEvents = "none",
    }
    if isMobile then
        -- 手机端：放在偏移面板的技能区那一侧
        if skillOnRight then
            announceProps.right = "20%"
        else
            announceProps.left = "3%"
        end
    else
        -- 桌面端：放在偏移面板左侧
        announceProps.left = "5%"
    end
    announceWidget_ = BattleSideAnnounce(announceProps)
    parentRoot:AddChild(announceWidget_)

    -- ── 节拍偏移调节面板（居中美化版，粉笔纹理+箭头） ──
    local curOffsetMs = (Settings.GetAudioOffset and Settings.GetAudioOffset()) or 0
    local offsetValueLabel  -- 前置声明
    local offsetSlider      -- 前置声明

    -- 更新偏移值的统一入口（箭头按钮用）
    local function updateOffsetByArrow(delta)
        curOffsetMs = math.max(-300, math.min(300, curOffsetMs + delta))
        if Settings.SetAudioOffset then Settings.SetAudioOffset(curOffsetMs) end
        if offsetValueLabel then offsetValueLabel:SetText(string.format("%.0fms", curOffsetMs)) end
        if offsetSlider and offsetSlider.SetValue then offsetSlider:SetValue(curOffsetMs) end
    end

    -- 居中包装器（全宽，水平居中内容）
    offsetWrapper_ = UI.Panel {
        id = "practiceOffsetWrapper",
        position = "absolute",
        left = 0, right = 0,
        top = isMobile and "45%" or "48%",
        flexDirection = "row",
        justifyContent = "center",
        pointerEvents = "box-none",
        zIndex = 100,
    }

    -- 主面板（透明悬浮风格）
    offsetPanel_ = UI.Panel {
        id = "practiceOffsetPanel",
        flexDirection = "column",
        alignItems = "center",
        gap = isMobile and 8 or 6,
        paddingHorizontal = isMobile and 16 or 12,
        paddingVertical = isMobile and 10 or 8,
    }

    -- 标题
    offsetPanel_:AddChild(UI.Label {
        text = "节拍偏移",
        fontSize = isMobile and 16 or 14,
        fontColor = { 255, 220, 180, 220 },
        fontWeight = "bold",
        pointerEvents = "none",
    })

    -- 滑块 + 箭头行
    local sliderRow = UI.Panel {
        flexDirection = "row",
        alignItems = "center",
        gap = isMobile and 10 or 8,
    }

    -- 左箭头 ◀（-10ms）— DMPanel 背景 + 透明按钮
    local arrowW = isMobile and 42 or 34
    local arrowH = isMobile and 42 or 34
    local arrowFontSize = isMobile and 18 or 15
    local leftArrow = UI.Button {
        text = "",
        width = arrowW, height = arrowH,
        backgroundColor = { 0, 0, 0, 0 },
        hoverBackgroundColor = { 255, 255, 255, 20 },
        pressedBackgroundColor = { 255, 255, 255, 40 },
        borderRadius = 10,
        borderWidth = 0,
        overflow = "hidden",
        transition = "scale 0.1s easeOut",
        onClick = function() updateOffsetByArrow(-10) end,
    }
    -- Button 的 OnPointerDown/Up 不走 props，需直接覆盖实例方法
    do
        local _origPD = leftArrow.OnPointerDown
        local _origPU = leftArrow.OnPointerUp
        leftArrow.OnPointerDown = function(self, ev)
            if _origPD then _origPD(self, ev) end
            self:SetStyle({ scale = 0.85 })
        end
        leftArrow.OnPointerUp = function(self, ev)
            if _origPU then _origPU(self, ev) end
            self:SetStyle({ scale = 1.0 })
        end
    end
    leftArrow:AddChild(DMPanel {
        configKey = "practice.arrowButton",
        position = "absolute", left = 0, top = 0,
        width = "100%", height = "100%",
        pointerEvents = "none",
    })
    leftArrow:AddChild(ArrowIcon {
        direction = "left",
        color = { 230, 210, 255 },
        strokeWidth = isMobile and 3 or 2.5,
        position = "absolute", left = 0, top = 0,
        width = "100%", height = "100%",
        pointerEvents = "none",
    })
    sliderRow:AddChild(leftArrow)

    -- 滑块（FancySlider 金色艺术风格，加长）
    offsetSlider = FancySlider {
        id = "practiceOffsetSlider",
        width = isMobile and 320 or 280,
        height = isMobile and 32 or 28,
        min = -300, max = 300, step = 10,
        value = curOffsetMs,
        trackHeight = isMobile and 8 or 6,
        thumbSize = isMobile and 22 or 18,
        onChange = function(self, v)
            curOffsetMs = v
            if Settings.SetAudioOffset then Settings.SetAudioOffset(v) end
            if offsetValueLabel then offsetValueLabel:SetText(string.format("%.0fms", v)) end
        end,
    }
    sliderRow:AddChild(offsetSlider)

    -- 右箭头 ▶（+10ms）— DMPanel 背景 + 透明按钮
    local rightArrow = UI.Button {
        text = "",
        width = arrowW, height = arrowH,
        backgroundColor = { 0, 0, 0, 0 },
        hoverBackgroundColor = { 255, 255, 255, 20 },
        pressedBackgroundColor = { 255, 255, 255, 40 },
        borderRadius = 10,
        borderWidth = 0,
        overflow = "hidden",
        transition = "scale 0.1s easeOut",
        onClick = function() updateOffsetByArrow(10) end,
    }
    do
        local _origPD = rightArrow.OnPointerDown
        local _origPU = rightArrow.OnPointerUp
        rightArrow.OnPointerDown = function(self, ev)
            if _origPD then _origPD(self, ev) end
            self:SetStyle({ scale = 0.85 })
        end
        rightArrow.OnPointerUp = function(self, ev)
            if _origPU then _origPU(self, ev) end
            self:SetStyle({ scale = 1.0 })
        end
    end
    rightArrow:AddChild(DMPanel {
        configKey = "practice.arrowButton",
        position = "absolute", left = 0, top = 0,
        width = "100%", height = "100%",
        pointerEvents = "none",
    })
    rightArrow:AddChild(ArrowIcon {
        direction = "right",
        color = { 230, 210, 255 },
        strokeWidth = isMobile and 3 or 2.5,
        position = "absolute", left = 0, top = 0,
        width = "100%", height = "100%",
        pointerEvents = "none",
    })
    sliderRow:AddChild(rightArrow)

    offsetPanel_:AddChild(sliderRow)

    -- 数值显示（加大加粗）
    offsetValueLabel = UI.Label {
        text = string.format("%.0fms", curOffsetMs),
        fontSize = isMobile and 18 or 15,
        fontColor = { 255, 240, 200, 240 },
        fontWeight = "bold",
        pointerEvents = "none",
    }
    offsetPanel_:AddChild(offsetValueLabel)

    offsetWrapper_:AddChild(offsetPanel_)
    parentRoot:AddChild(offsetWrapper_)

    -- ── 暂停/设置按钮（右上角，双端适配；校准模式不需要） ──
    if not calibrationMode_ then
    local pauseBtnSize = isMobile and 44 or 36
    pauseBtn_ = UI.Button {
        id = "practicePauseBtn",
        text = "||",
        position = "absolute",
        top = 8 + safeMargin,
        right = isMobile and "20%" or (10 + safeMargin),
        width = pauseBtnSize, height = pauseBtnSize,
        fontSize = isMobile and 18 or 16,
        fontWeight = "bold",
        backgroundImage = "image/btn_rect_frame.png",
        backgroundFit = "fill",
        imageTint = { 85, 75, 65, 200 },
        textColor = { 255, 220, 180, 230 },
        borderWidth = 0,
        borderRadius = math.floor(pauseBtnSize / 2),
        zIndex = 110,
        onClick = function()
            AudioManager.PlaySFX(SFX.UI_CLICK, 0.5)
            practiceResumed_ = false  -- 重置防重入标志

            PauseMenu.Open(parentRoot_, {
                hideCalibration = true,  -- PracticeMode 是单例，练习中不能再开校准
                onResume = function()
                    -- 防止 Modal onClose + 按钮 onClick 双重触发
                    if practiceResumed_ then return end
                    practiceResumed_ = true

                    -- ── 清理 PauseMenu 残留子节点 ──
                    -- PauseMenu.Open 在 parentRoot_ 上添加了 Modal 和 editHost_，
                    -- 但 modal:Close() 不会从树中移除它们，残留会导致 battleRoot 渲染异常。
                    if parentRoot_ then
                        local toRemove = {}
                        for _, c in ipairs(parentRoot_.children or {}) do
                            if c.animProgress_ ~= nil then
                                table.insert(toRemove, c)
                            elseif c.props and c.props.zIndex == 99999 then
                                table.insert(toRemove, c)
                            end
                        end
                        for _, c in ipairs(toRemove) do
                            parentRoot_:RemoveChild(c)
                        end
                    end
                end,
                onSaveQuit = function()
                    -- 退出练习模式
                    PracticeMode.Destroy({ skipBgmRestore = false })
                    if onComplete_ then onComplete_() end
                end,
            })
        end,
    }
    parentRoot:AddChild(pauseBtn_)
    end -- if not calibrationMode_

    -- 挂战斗 UI 根控件到父容器
    parentRoot:AddChild(rootWidget_)

    -- 校准模式：通过 PostUpdate 事件驱动律动条（正常模式由 TutorialEventScreen 调用 Update）
    -- 注意：不能用 SubscribeToEvent("Update", ...) —— 它会覆盖 main.lua 的 HandleUpdate，
    -- 导致 ScreenManager.Update 永久停止运行（DoDeferredCreate 不执行 → 黑屏）。
    -- PostUpdate 是独立事件，不会冲突。
    if calibrationMode_ then
        SubscribeToEvent("PostUpdate", function(eventType, eventData)
            if not calibrationMode_ or not state_ then return end  -- Destroy 时置 false，自动停止
            local dt = eventData["TimeStep"]:GetFloat()
            PracticeMode.Update(dt)
        end)
        print("[PracticeMode] Calibration mode: subscribed to PostUpdate event")
    end

    print("[PracticeMode] v14 UI tree built, phase=FOLLOW, BPM=" .. BPM)
end

-- ============================================================================
-- Update
-- ============================================================================
function PracticeMode.Update(dt)
    if not state_ then return end

    -- ── 退出计时 ──
    if state_.exitTimer then
        state_.exitTimer = state_.exitTimer - dt
        if state_.exitTimer <= 0 then
            print("[PracticeMode] Exit → battle")
            if onComplete_ then onComplete_() end
        end
        return
    end

    -- ── 时间推进 ──
    state_.elapsed = state_.elapsed + dt

    -- ── 驱动 RhythmTrackV3 更新 ──
    if ui_ and ui_.rhythmTrack then
        ui_.rhythmTrack:OnUpdate(dt)
    end

    -- ── 节拍器 tick ──
    -- tick 是音频参考（等同于战斗模式的 BGM），必须用原始时间
    -- offset 只应用于视觉节拍和判定（在 monkey-patch 中已处理）
    local currentBeatIdx = math.floor(state_.elapsed / BEAT_DUR) + 1
    if currentBeatIdx > (state_.lastTickBeat or 0) then
        state_.lastTickBeat = currentBeatIdx
        if state_.elapsed > BEAT_DUR * 0.5 then
            AudioManager.PlaySFX("audio/sfx/metronome_click.ogg", 1.0)
        end
    end

    -- ── 延迟播放入场语音 V08（校准模式跳过） ──
    if not calibrationMode_ and state_.voiceDelayTimer then
        state_.voiceDelayTimer = state_.voiceDelayTimer - dt
        if state_.voiceDelayTimer <= 0 then
            state_.voiceDelayTimer = nil
            playVoice("rhythm")
        end
    end

    -- ── 键盘输入（和战斗模式一致） ──
    local keys = Settings.GetKeyBindings()
    if input:GetKeyPress(keys.rhythm) then
        onRhythmHit()
    end
    if state_.phase ~= "FOLLOW" then
        if input:GetKeyPress(keys.charge) then
            onChargeHit()
        end
    end

    -- ── v14: 不需要 PC 端鼠标碰撞检测或手机端 Touch 碰撞检测 ──
    -- OnPointerDown 回调原生处理所有点击/触摸，和战斗模式完全一致

    -- ── 跟拍图标重置计时 ──
    if state_.rhythmIconTimer then
        state_.rhythmIconTimer = state_.rhythmIconTimer - dt
        if state_.rhythmIconTimer <= 0 then
            state_.rhythmIconTimer = nil
            setRhythmIcon("idle")
        end
    end

    -- ── 跟拍按钮弹跳恢复 ──
    if battle_ and battle_.rhythmBtnBounceTimer_ then
        battle_.rhythmBtnBounceTimer_ = battle_.rhythmBtnBounceTimer_ - dt
        if battle_.rhythmBtnBounceTimer_ <= 0 then
            battle_.rhythmBtnBounceTimer_ = nil
            if ui_.rhythmBtn then ui_.rhythmBtn:SetStyle({ scale = 1.0 }) end
            if ui_.rhythmFrame then
                local ac = GT.accent or { 255, 200, 80 }
                ui_.rhythmFrame:SetStyle({
                    borderColor = { ac[1], ac[2], ac[3], 60 },
                    scale = 1.0,
                })
            end
        end
    end

    -- ── 技能按钮弹跳计时 ──
    if BattleUIBuilder.skillBounceTimers_ then
        for action, timer in pairs(BattleUIBuilder.skillBounceTimers_) do
            local newT = timer - dt
            if newT <= 0 then
                BattleUIBuilder.skillBounceTimers_[action] = nil
                if ui_.skillBtns and ui_.skillBtns[action] then
                    ui_.skillBtns[action]:SetStyle({ scale = 1.0 })
                end
                if ui_.skillFrames and ui_.skillFrames[action] then
                    ui_.skillFrames[action]:SetStyle({ scale = 1.0, boxShadow = {} })
                end
            else
                BattleUIBuilder.skillBounceTimers_[action] = newT
            end
        end
    end

    -- ── 字幕淡出计时 ──
    if state_.subtitleTimer then
        state_.subtitleTimer = state_.subtitleTimer - dt
        if state_.subtitleTimer <= 0 then
            state_.subtitleTimer = nil
            if subtitleLabel_ then subtitleLabel_:SetStyle({ opacity = 0 }) end
        end
    end

    -- ── 报幕组件更新 ──
    if announceWidget_ then
        announceWidget_:OnUpdate(dt)
    end

    -- ── 进度提示实时更新 ──
    if readyHint_ and not state_.readyUnlocked then
        readyHint_:SetText(string.format("踩拍 (%d/%d) + 蓄力 (%d/%d)",
            math.min(state_.onBeatCount, HITS_FOR_READY), HITS_FOR_READY,
            math.min(state_.chargeCount or 0, CHARGE_FOR_READY), CHARGE_FOR_READY))
    end

end

-- ============================================================================
-- Destroy
-- ============================================================================
---@param opts? { skipBgmRestore?: boolean }
function PracticeMode.Destroy(opts)
    if destroyed_ then return end
    destroyed_ = true
    opts = opts or {}
    print("[PracticeMode] Destroy (skipBgmRestore=" .. tostring(opts.skipBgmRestore) .. ")")

    -- 校准模式：停止 Update 驱动（用标志位，不用全局 Unsubscribe 以免误杀其他模块的 Update 订阅）
    calibrationMode_ = false  -- handler 检查此标志，false 后不再调用 Update

    if ui_ and ui_.rhythmTrack then
        ui_.rhythmTrack:SetEnabled(false)
        ui_.rhythmTrack.practiceMode_ = nil
    end

    removePatches()           -- 先恢复原函数
    BattleTextFX.Clear()      -- 再用真实 Clear 清除残留
    AudioManager.StopVoice()

    if opts.skipBgmRestore then
        AudioManager.StopBGM()
        if AudioManager.StopAllSFX then AudioManager.StopAllSFX() end
    elseif calibrationOrigMusicVol_ then
        -- 校准模式：只恢复音量，不切歌（BGM 没被换过）
        AudioManager.SetMusicVolume(calibrationOrigMusicVol_)
    elseif origBgmGain_ then
        AudioManager.PlayBGM(AudioManager.BGM.MAP, origBgmGain_)
    end
    origBgmGain_ = nil
    calibrationOrigMusicVol_ = nil

    if rootWidget_ and rootWidget_.parent then
        rootWidget_.parent:RemoveChild(rootWidget_)
    end
    if parentRoot_ then
        if readyContainer_ and readyContainer_.parent then parentRoot_:RemoveChild(readyContainer_) end
        if subtitleLabel_ and subtitleLabel_.parent then parentRoot_:RemoveChild(subtitleLabel_) end
        if announceWidget_ and announceWidget_.parent then parentRoot_:RemoveChild(announceWidget_) end
        if offsetWrapper_ and offsetWrapper_.parent then parentRoot_:RemoveChild(offsetWrapper_) end
        if pauseBtn_ and pauseBtn_.parent then parentRoot_:RemoveChild(pauseBtn_) end
    end

    if ui_ and ui_.practiceChargePanel and ui_.practiceChargePanel.parent then
        ui_.practiceChargePanel.parent:RemoveChild(ui_.practiceChargePanel)
    end

    state_ = nil
    ui_ = nil
    battle_ = nil
    rootWidget_ = nil
    parentRoot_ = nil
    readyBtn_ = nil
    readyHint_ = nil
    readyContainer_ = nil
    announceWidget_ = nil
    offsetPanel_ = nil
    offsetWrapper_ = nil
    pauseBtn_ = nil
    subtitleLabel_ = nil
    onComplete_ = nil
end

return PracticeMode
