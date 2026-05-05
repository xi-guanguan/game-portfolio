-- ============================================================================
-- BattleScreenV2 - BGM 驱动的新战斗系统
-- 复用: BattleUIBuilder, BattleUIUpdater, BattleResolver, BattleEffects,
--        BattleLogic, EnemyAI, SIEngine, EnemySIEngine
-- 替换: RhythmEngine → RhythmEngineV2, RhythmTrackWidget → RhythmTrackV2
-- 新特性: JSON 节拍图, 固定判定窗口, 无限滚动律动条, 多小节循环
-- ============================================================================

local UI = require("urhox-libs/UI")
local ScreenManager = require("core.ScreenManager")
local GameRun = require("core.GameRun")
local RhythmEngineV2 = require("battle.RhythmEngineV2")
local BattleLogic = require("battle.BattleLogic")
local EnemyAI = require("battle.EnemyAI")
local EnemyData = require("data.EnemyData")
local EventBus = require("core.EventBus")
local AudioManager = require("core.AudioManager")
local PortraitData = require("data.PortraitData")
local ParticleWidget = require("widgets.ParticleWidget")
local RhythmTrackV2 = require("widgets.RhythmTrackV2")
local RhythmTrackV3 = require("widgets.RhythmTrackV3")

-- 双向音波律动条：V3 已转正为默认律动条
local StageBackgroundWidget = require("widgets.StageBackgroundWidget")
local FloatingTextWidget = require("widgets.FloatingTextWidget")
local BattleLogWidget = require("widgets.BattleLogWidget")
local BattleSideAnnounce = require("widgets.BattleSideAnnounce")
local BattleStatusBar = require("widgets.BattleStatusBar")
local IntroNarrativeData = require("data.IntroNarrativeData")
local ExecutionData = require("data.ExecutionData")
local DialogueModal = require("widgets.DialogueModal")
local TutorialController = require("battle.TutorialController")
local TutorialDialogues = require("data.TutorialDialogues")
-- 子模块（完全复用 V1）
local UIBuilder = require("battle.BattleUIBuilder")
local UIUpdater = require("battle.BattleUIUpdater")
local Resolver = require("battle.BattleResolver")
local Effects = require("battle.BattleEffects")

local SIEngine = require("battle.SkillInstrumentEngine")
local EnemySIEngine = require("battle.EnemySIEngine")
local SeedManager = require("core.SeedManager")
local EnemyLoadoutGen = require("battle.EnemyLoadoutGenerator")
local Settings = require("core.Settings")
local CareerManager = require("core.CareerManager")
local SaveManager = require("core.SaveManager")
local NavigationOverlay = require("widgets.NavigationOverlay")
local MaterialEditOverlay = require("widgets.MaterialEditOverlay")
local MapData = require("data.MapData")
local FSC = require("core.FontStyleConfig")
local TwelveToneDiskWidget = require("widgets.TwelveToneDiskWidget")
local SkillDetailModal = require("widgets.SkillDetailModal")
local BattleLoadoutIcons = require("battle.BattleLoadoutIcons")

local BattleScreenV2 = {}

-- ============================================================================
-- 状态
-- ============================================================================
local battle_ = {}
local initParams_ = nil
local ui_ = {}
local shake_ = { active = false, timer = 0, intensity = 0 }
local chargeBreathTimer_ = 0
local comboBorderTimer_ = 0     -- combo 边框色彩动画累计时间

-- 当前小节号（从1开始，每个小节 = 一个回合）
local currentMeasure_ = 1

-- 钢琴模式状态
local piano_ = {
    action1 = nil,
    action2 = nil,
    projectedCharge = 0,
    activeChoiceBeat = 0,
    isPianoRound = false,
}

-- BGM 状态
local bgmStarted_ = false
-- FSC 监听
local fscListenerId_ = nil

local SFX = AudioManager.SFX

-- 前奏最短时间（秒）：无论 BPM 多快，前奏不少于此时长
local MIN_PREP_SECONDS = 8.0

--- 判断反馈文本属于哪一侧（玩家/敌人/状态）
local function classifyFeedbackPart(part)
    -- 敌方关键词（优先匹配）
    -- 注意：用"敌方"而非"敌"，避免"无敌"被误判为敌方
    if part:find("敌方") or part:find("对手") or part:find("怪物")
        or part:find("Boss") or part:find("boss") then
        return "enemy"
    end
    -- 节奏反馈 → 中央状态栏（拍X命中/MISS、连击、抢拍等）
    -- 注意："跟拍失败/通过"走玩家侧（通过"失败"/"通过"匹配player）
    if part:find("拍%d") or part:find("命中") or part:find("miss")
        or part:find("MISS") or part:find("PERFECT")
        or part:find("抢拍")
        or part:find("连击") or part:find("完美") then
        return "status"
    end
    -- 玩家行动/结果关键词（伤害、护盾、技能效果等）
    if part:find("伤害") or part:find("护盾") or part:find("蓄力")
        or part:find("治疗") or part:find("反击") or part:find("暴击")
        or part:find("格挡") or part:find("闪避")
        or part:find("跳音") or part:find("防御")
        or part:find("抉择")
        -- 玩家技能/乐器效果
        or part:find("铃鼓") or part:find("节拍器")
        or part:find("免耗") or part:find("合成器") or part:find("话筒")
        or part:find("被封") or part:find("无法使用")
        or part:find("失败") or part:find("通过")
        -- 玩家乐器触发（幽灵/双颈/绝响/余韵/休止/安可）
        -- 注：敌方版本用"敌方余韵回复"/"敌方休止回复"（含"敌方"前缀），优先由敌方分支匹配
        or part:find("幽灵") or part:find("双颈")
        or part:find("绝响") or part:find("余韵")
        or part:find("休止") or part:find("安可")
        or part:find("对位") then
        return "player"
    end
    return "status"
end

--- 统一反馈函数：同时更新单行 feedbackLabel + 战斗日志上推
--- 显示战斗反馈文本，路由到三区（玩家左/敌方右/状态中）
--- @param text string 反馈文本，可用 | 分隔多段
--- @param side string|nil 显示侧强制指定："player"/"enemy"/"status"，nil 则按关键词自动判断
local function showFeedback(text, side)
    UIUpdater.ShowFeedback(battle_, ui_, text)

    -- 三区信息系统：按关键词路由到左侧(玩家)/右侧(敌方)/中央(状态)
    if ui_.announceL or ui_.announceR or ui_.statusBar then
        local parts = {}
        for seg in text:gmatch("[^|]+") do
            parts[#parts + 1] = seg:match("^%s*(.-)%s*$")  -- trim
        end
        for _, part in ipairs(parts) do
            -- side 有值时直接路由，跳过关键词猜测
            local dst = side or classifyFeedbackPart(part)
            if dst == "enemy" and ui_.announceR then
                -- 敌方侧去掉"敌方也"/"敌方"前缀，简洁显示
                local cleanPart = part:gsub("^敌方也", ""):gsub("^敌方", "")
                ui_.announceR:Push(cleanPart)
            elseif dst == "player" and ui_.announceL then
                ui_.announceL:Push(part)
            elseif ui_.statusBar then
                ui_.statusBar:SetStatus(part)
            end
        end
    end
end

-- ============================================================================
-- 效果回调表
-- ============================================================================
local fx_ = {}

local function InitFxCallbacks()
    fx_.triggerShake = function(intensity, duration)
        Effects.TriggerShake(shake_, intensity, duration)
    end
    fx_.flashPortrait = function(side, color)
        Effects.FlashPortrait(ui_, side, color)
    end
    fx_.showFeedback = function(text, side)
        showFeedback(text, side)
    end
    fx_.updateAllUI = function()
        UIUpdater.UpdateAllUI(battle_, ui_)
    end
    fx_.updatePhaseLabel = function(text)
        UIUpdater.UpdatePhaseLabel(ui_, text)
    end
    fx_.showBattleResult = function(victory)
        Resolver.ShowBattleResult(battle_, victory, fx_, ui_)
        UIUpdater.SetActionButtonsEnabled(battle_, ui_, false)
    end
end

-- ============================================================================
-- Create
-- ============================================================================
function BattleScreenV2.Create(params)
    print("[BattleScreenV2] Create")
    initParams_ = params

    UIUpdater.Reset()
    Effects.Reset()

    local enemyId = params and params.enemyId or "transfer_student"
    local eData = EnemyData.Get(enemyId)

    -- 使用缓存的敌方数据（如有）
    if params and params.cachedEnemyData then
        eData = params.cachedEnemyData
    end

    -- 敌方装备
    local enemyLoadout
    local enemyPortrait, enemyGender, enemyPortraitOffset
    if params and params.cachedLoadout then
        enemyLoadout = params.cachedLoadout
        enemyPortrait = params.cachedPortrait
        enemyGender = params.cachedGender
        enemyPortraitOffset = params.cachedPortraitOffset or 0
        -- DevTestModal 首次传入手动装备时，cachedEnemyData 不存在，需补 ApplyEffects
        if not params.cachedEnemyData then
            EnemyLoadoutGen.ApplyEffects(eData, enemyLoadout)
        end
        -- DevTestModal 未传立绘数据时，补生成立绘 + 性别加成
        if not enemyPortrait then
            enemyPortrait, enemyGender, enemyPortraitOffset = PortraitData.GetEnemyPortrait(eData.tier, enemyId)
            if enemyGender == "m" then
                eData.hp = math.floor(eData.hp * 1.1)
            elseif enemyGender == "f" then
                eData.baseDamageSmall = math.floor(eData.baseDamageSmall * 1.05)
                if eData.baseDamageBig and eData.baseDamageBig > 0 then
                    eData.baseDamageBig = math.floor(eData.baseDamageBig * 1.05)
                end
            end
        end
    else
        enemyLoadout = EnemyLoadoutGen.Generate(enemyId)
        EnemyLoadoutGen.ApplyEffects(eData, enemyLoadout)
        enemyPortrait, enemyGender, enemyPortraitOffset = PortraitData.GetEnemyPortrait(eData.tier, enemyId)
        if enemyGender == "m" then
            eData.hp = math.floor(eData.hp * 1.1)
        elseif enemyGender == "f" then
            eData.baseDamageSmall = math.floor(eData.baseDamageSmall * 1.05)
            if eData.baseDamageBig and eData.baseDamageBig > 0 then
                eData.baseDamageBig = math.floor(eData.baseDamageBig * 1.05)
            end
        end
        -- 层数难度缩放 (HP + 伤害) —— boss 和 tutorial 不缩放
        if eData.tier ~= "boss" and eData.tier ~= "tutorial" then
            local mapLayer = params and params.mapLayer or 1
            local diff = MapData.GetDifficulty(mapLayer)
            if diff and diff.hpScale and diff.hpScale ~= 1.0 then
                eData.hp = math.floor(eData.hp * diff.hpScale)
            end
            if diff and diff.dmgScale and diff.dmgScale ~= 1.0 then
                eData.baseDamageSmall = math.floor(eData.baseDamageSmall * diff.dmgScale)
                if eData.baseDamageBig and eData.baseDamageBig > 0 then
                    eData.baseDamageBig = math.floor(eData.baseDamageBig * diff.dmgScale)
                end
            end
        end
        if params then
            params.cachedEnemyData = eData
            params.cachedLoadout = enemyLoadout
            params.cachedPortrait = enemyPortrait
            params.cachedPortraitOffset = enemyPortraitOffset
            params.cachedGender = enemyGender
        end

        -- 持久化到 GameRun，存档恢复后 MapScreen 再次进入同一节点时复用
        GameRun.Set("pendingBattle", {
            enemyId = enemyId,
            cachedEnemyData = eData,
            cachedLoadout = enemyLoadout,
            cachedPortrait = enemyPortrait,
            cachedPortraitOffset = enemyPortraitOffset,
            cachedGender = enemyGender,
            mapNodeId = params and params.mapNodeId,
        })
    end

    battle_ = {
        enemyData = eData,
        enemyHp = eData.hp,
        enemyMaxHp = eData.hp,
        enemyCharge = 0,
        enemyChargeCap = eData.chargeCap or 2,
        enemyIntent = "",
        enemyPortrait = enemyPortrait,
        enemyPortraitOffset = enemyPortraitOffset or 0,
        enemyGender = enemyGender,
        enemyLoadout = enemyLoadout,
        playerCharge = 0,
        playerConsecDefend = 0,
        enemyConsecDefend = 0,
        playerShield = 0,
        enemyShield = 0,
        round = 1,
        phase = "idle",
        phaseTimer = 0,
        lastResult = nil,
        feedbackText = "",
        feedbackTimer = 0,
        battleOver = false,
        playerWon = false,
        fromMap = params and params.fromMap or false,
        mapNodeId = params and params.mapNodeId or nil,
        mapLayer = params and params.mapLayer or 1,
        nodeType = params and params.nodeType or "battle",
        devMode = params and params.devMode or false,
        rhythmCombo_ = 0,
    }

    shake_ = { active = false, timer = 0, intensity = 0 }
    chargeBreathTimer_ = 0
    comboBorderTimer_ = 0
    currentMeasure_ = 1
    bgmStarted_ = false

    -- 提前加载节拍图，以便 UI 创建时能拿到正确的 prepMeasures
    local beatMapPath = params and params.beatMapPath or "BeatMaps/BOOM.json"
    local bgmPath = params and params.bgmPath or AudioManager.BGM.BOOM
    if not RhythmEngineV2.LoadBeatMap(beatMapPath) then
        print("[BattleScreenV2] ERROR: Failed to load beat map!")
    end
    local introM = RhythmEngineV2.GetIntroMeasures()
    if introM > 0 then
        -- beat map 明确指定了前奏结束点
        battle_.prepMeasuresTotal = introM
    else
        -- 无 intro_end：根据 BPM 动态计算，保证前奏至少 MIN_PREP_SECONDS
        local bpm = RhythmEngineV2.GetBPM()
        if bpm <= 0 then bpm = 109 end
        local measureDur = (60 / bpm) * 4  -- 一小节时长（4拍）
        battle_.prepMeasuresTotal = math.max(2, math.ceil(MIN_PREP_SECONDS / measureDur))
    end
    battle_.bgmPath = bgmPath
    battle_.audioOffset = (params and params.audioOffset) or 0
    print("[BattleScreenV2] prepMeasures=" .. battle_.prepMeasuresTotal
        .. " (from " .. ((introM > 0) and "beatmap intro_end" or "calc MIN_PREP=" .. MIN_PREP_SECONDS .. "s") .. ")"
        .. " audioOffset=" .. battle_.audioOffset .. "s")

    -- 预设钢琴模式，让 prep 阶段的律动条就能正确渲染菱形抉择拍
    if GameRun.HasRelic("piano") then
        RhythmEngineV2.SetPianoMode(true)
    end

    ui_ = {}

    -- NanoVG 控件（使用 V2 律动条）
    ui_.particleWidget = ParticleWidget {}
    ui_.stageBg = StageBackgroundWidget {
        hasBgImage = (battle_.enemyData and battle_.enemyData.battleBg ~= nil),
    }
    ui_.floatingText = FloatingTextWidget {}
    -- 战斗日志上推控件（伤害文字聊天式滚动） — 已被三区系统替代，保留备用
    ui_.battleLog = BattleLogWidget {
        position = "absolute",
        left = "15%", width = "70%",
        top = "30%", bottom = "30%",
        zIndex = 30,
        opacity = 0,  -- 默认隐藏，开局叙事时临时显示
    }

    -- 三区信息系统（替代旧 battleLog）
    -- 位置：底部中间偏两侧（角色信息面板与中央之间的区域）
    ui_.announceL = BattleSideAnnounce {
        side = "left",
        position = "absolute",
        left = "32%", bottom = "2%",
        width = "18%", height = "25%",
        zIndex = 27, pointerEvents = "none",
    }
    ui_.announceR = BattleSideAnnounce {
        side = "right",
        position = "absolute",
        right = "32%", bottom = "2%",
        width = "18%", height = "25%",
        zIndex = 27, pointerEvents = "none",
    }
    ui_.statusBar = BattleStatusBar {
        position = "absolute",
        left = "30%", width = "40%",
        bottom = "12%", height = 28,
        zIndex = 27, pointerEvents = "none",
    }

    local RhythmTrackClass = RhythmTrackV3
    -- V3 全场景叠加模式：填满 stageContainer
    local rtWidth = "100%"
    local rtHeight = "100%"
    ui_.rhythmTrack = RhythmTrackClass {
        height = rtHeight, width = rtWidth,
        prepMeasures = battle_.prepMeasuresTotal or 2,
        devMode = battle_.devMode,
        onMiss = function(beatIndex)
            AudioManager.PlaySFX(SFX.MISS, 1.0)
            battle_.rhythmCombo_ = 0
            showFeedback("拍" .. beatIndex .. " MISS")
            if ui_.stageBg then ui_.stageBg:SetIntensity(0.5) end
            UIUpdater.SetRhythmIcon(ui_, "fail")
            battle_.rhythmIconResetTimer_ = 0.4
        end,
    }

    InitFxCallbacks()

    local uiCallbacks = {
        onPause = function() BattleScreenV2.PauseGame() end,
        onEncyclopedia = function() BattleScreenV2.ShowEncyclopedia() end,
        onNavigation = function() BattleScreenV2.ShowNavigation() end,
        onRhythmHit = function() BattleScreenV2.OnRhythmHit() end,
        onActionSelected = function(action) BattleScreenV2.OnActionSelected(action) end,
    }

    -- 十二律：在构建 UI 之前先执行 ResetBattleTracking + DrawActiveSkills，
    -- 确保 BuildPlayerLoadoutPanel 调用 GetActiveSkills() 时已有正确的激活列表。
    -- （原先在 SIEngine.OnBattleStart 中执行，但那在 BuildUITree 之后，导致 fallback 到全量）
    GameRun.ResetBattleTracking()
    GameRun.DrawActiveSkills()

    -- 注入装备图标点击回调：点击技艺图标 → 冻结战斗 + 打开大卡详情
    BattleLoadoutIcons.SetOnSkillInspect(function(skill)
        BattleScreenV2.ShowSkillDetail(skill)
    end)

    local rootWidget = UIBuilder.BuildUITree(battle_, ui_, uiCallbacks)
    ui_.root = rootWidget

    UIUpdater.BindTooltipDataFn(battle_)

    -- 暂停弹窗
    local pauseModal = UIBuilder.CreatePauseModal({
        onResume = function() BattleScreenV2.ResumeGame() end,
        onRestart = function()
            ui_.pauseModal:Close(); AudioManager.Resume()
            TwelveToneDiskWidget.Hide()  -- 清理十二律盘（全局组件，切屏不会自动销毁）
            GameRun.RestoreSnapshot(); ScreenManager.Restart(initParams_)
        end,
        onQuit = function()
            ui_.pauseModal:Close(); AudioManager.Resume()
            TwelveToneDiskWidget.Hide()  -- 清理十二律盘
            ScreenManager.Switch("title")
        end,
    }, ui_)
    ui_.pauseModal = pauseModal
    ui_.root:AddChild(pauseModal)

    -- DEV 覆盖层（仅开发者模式显示）
    if battle_.devMode then
        ui_.devOverlay = UI.Label {
            id = "devOverlay",
            text = "[V2 DEV]",
            position = "absolute", top = 2, left = 4,
            fontSize = 10, fontColor = { 0, 255, 0, 180 },
            zIndex = 200, pointerEvents = "none",
        }
        ui_.root:AddChild(ui_.devOverlay)
    end

    -- 秒杀按钮（仅开发者模式显示）
    if battle_.devMode then
        ui_.devKillBtn = UI.Button {
            text = "秒杀", width = 64, height = 32, fontSize = 12,
            position = "absolute", bottom = 6, left = 6,
            backgroundColor = { 200, 40, 40, 200 },
            fontColor = { 255, 255, 255, 255 },
            borderRadius = 6, zIndex = 200,
            onClick = function()
                if battle_.battleOver then return end
                battle_.enemyHp = 0
                Resolver.CheckBattleEnd(battle_, fx_)
            end,
        }
        ui_.root:AddChild(ui_.devKillBtn)

        -- 直接触发斩杀（开发用，跳过等待 BGM 结束）
        ui_.devExecBtn = UI.Button {
            text = "斩杀", width = 64, height = 32, fontSize = 12,
            position = "absolute", bottom = 6, left = 76,
            backgroundColor = { 180, 100, 40, 200 },
            fontColor = { 255, 255, 255, 255 },
            borderRadius = 6, zIndex = 200,
            onClick = function()
                if battle_.battleOver then return end
                if battle_.phase == "execution" then return end
                showFeedback("DEV: 直接触发斩杀!")
                BattleScreenV2.EnterExecution()
            end,
        }
        ui_.root:AddChild(ui_.devExecBtn)

    end

    -- 编辑材质按钮（仅GM模式，战斗时停）
    ui_.matEditBtn = MaterialEditOverlay.CreateEditButton("Battle", ui_.root, {
        onPause = function() BattleScreenV2.FreezeBattle() end,
        onResume = function() BattleScreenV2.UnfreezeBattle() end,
    })
    if ui_.matEditBtn then ui_.root:AddChild(ui_.matEditBtn) end

    BattleScreenV2.CacheUIRefs()

    -- FSC 实时监听：编辑器改字体/字号时立即更新 UI.Label
    local fscIdMap = {
        ["battle.player_name"]  = "playerNameLabel",
        ["battle.enemy_name"]   = "enemyNameLabel",
        ["battle.hp"]           = { "playerHp_text", "enemyHp_text" },
        ["battle.round"]        = "roundLabel",
        ["battle.rhythm_label"] = "rhythmLabel",
        ["battle.phase"]        = "phaseLabel",
        ["battle.intent"]       = "intentLabel",
        ["battle.tutorial"]     = "tutorialLabel",
        ["battle.skill_desc"]   = "rhythmDescLabel",  -- 节奏按钮描述也用 skill_desc
    }
    -- skill 区域 label（存在 ui_ 表中，不需要 FindById）
    local fscSkillMap = {
        ["battle.skill_desc"]  = ui_.skillDescLabels,
        ["battle.skill_val"]   = ui_.skillValueLabels,
        ["battle.skill_annot"] = ui_.skillAnnotLabels,
    }
    fscListenerId_ = FSC.Listen(FSC.SCREEN_ROLES.Battle, function(roleKey, style)
        local r = ui_.root
        if not r then return end
        -- 通过 id 定位的 label
        local ids = fscIdMap[roleKey]
        if ids then
            if type(ids) == "string" then ids = { ids } end
            for _, eid in ipairs(ids) do
                local el = r:FindById(eid)
                if el then
                    el:SetStyle({ fontFamily = style.face, fontSize = style.size })
                end
            end
        end
        -- 技艺区域的 label 组（4 个：charge/attackSmall/attackBig/defend）
        local skillGroup = fscSkillMap[roleKey]
        if skillGroup then
            for _, label in pairs(skillGroup) do
                if label then
                    label:SetStyle({ fontFamily = style.face, fontSize = style.size })
                end
            end
        end
    end)

    UIUpdater.UpdateAllUI(battle_, ui_)
    UIUpdater.SetActionButtonsEnabled(battle_, ui_, false)

    -- 初始蓄力
    local initCharge = GameRun.Get("charge") or 0
    if initCharge > 0 then
        battle_.playerCharge = initCharge
        UIUpdater.UpdateAllUI(battle_, ui_)
    end

    -- 效果引擎（OnBattleStart 内部会 ResetBattleTracking，清零节拍链等临时变量）
    local startEffects = SIEngine.OnBattleStart(battle_)
    if startEffects.preludeCharge then
        battle_.playerCharge = math.min(GameRun.GetChargeCap(),
            battle_.playerCharge + startEffects.preludeCharge)
    end

    EnemySIEngine.Init(enemyLoadout)
    local enemyStartEffects = EnemySIEngine.OnBattleStart()
    if enemyStartEffects.preludeCharge then
        battle_.enemyCharge = math.min(battle_.enemyChargeCap,
            battle_.enemyCharge + enemyStartEffects.preludeCharge)
    end

    -- 统一刷新 UI（确保节拍链等 BT 变量清零后的值反映到 annotLabel）
    UIUpdater.UpdateAllUI(battle_, ui_)
    -- 刷新按钮视觉状态（前奏等技艺可能已改变蓄力，需重新评估 S1/S2 预测态）
    UIUpdater.SetActionButtonsEnabled(battle_, ui_, false)

    GameRun.CreateSnapshot()

    -- 倒计时覆盖层
    local isMobile = Settings.IsSmallScreen()
    local cdImgW = isMobile and 240 or 320
    local cdImgH = math.floor(cdImgW * 1365 / 2048)
    local countdownImg = UI.Panel {
        id = "countdownImg",
        width = cdImgW, height = cdImgH,
        backgroundFit = "contain", opacity = 0,
    }
    local countdownOverlay = UI.Panel {
        id = "countdownOverlay",
        position = "absolute",
        width = "100%", height = "100%",
        justifyContent = "center", alignItems = "center",
        zIndex = 100, opacity = 0,
        pointerEvents = "none",
    }
    countdownOverlay:AddChild(countdownImg)
    rootWidget:AddChild(countdownOverlay)
    ui_.countdownOverlay = countdownOverlay
    ui_.countdownImg = countdownImg

    -- 教学模式检测
    local isTutorial = initParams_ and initParams_.isTutorial
    if isTutorial then
        -- 初始化教学控制器（传入 onPauseUI 回调，控制教程暂停时的技能按钮状态）
        TutorialController.Init(battle_, ui_, ui_.root, function(paused, allowedActions)
            if paused then
                -- 教程时停：始终启用跟拍按钮（RHYTHM 步骤需要点击跟拍关闭气泡）
                if ui_.rhythmBtn then
                    ui_.rhythmBtn:SetDisabled(false)
                    ui_.rhythmBtn:SetStyle({ opacity = 1.0 })
                end

                if allowedActions then
                    -- ACTION/CHARGE_DONE/MING 步骤：启用允许的技能按钮，禁用其他
                    for key, btn in pairs(ui_.skillBtns) do
                        local allowed = false
                        for _, a in ipairs(allowedActions) do
                            if a == key then allowed = true; break end
                        end
                        if allowed then
                            btn:SetDisabled(false)
                            btn:SetStyle({ opacity = 1.0 })
                            if ui_.skillGreyOverlays and ui_.skillGreyOverlays[key] then
                                ui_.skillGreyOverlays[key]:SetStyle({ opacity = 0 })
                            end
                        else
                            btn:SetDisabled(true)
                            btn:SetStyle({ opacity = 0.6 })
                            if ui_.skillGreyOverlays and ui_.skillGreyOverlays[key] then
                                ui_.skillGreyOverlays[key]:SetStyle({ opacity = 1 })
                            end
                        end
                    end
                else
                    -- RHYTHM 步骤：不需要技能按钮，全部禁用
                    for key, btn in pairs(ui_.skillBtns) do
                        btn:SetDisabled(true)
                        btn:SetStyle({ opacity = 0.6 })
                        if ui_.skillGreyOverlays and ui_.skillGreyOverlays[key] then
                            ui_.skillGreyOverlays[key]:SetStyle({ opacity = 1 })
                        end
                    end
                end
            else
                -- 教程恢复：如果抉择窗口仍然激活，保持按钮启用（否则玩家无法选技能）
                if battle_.choiceBeatActive_ or (piano_ and piano_.activeChoiceBeat and piano_.activeChoiceBeat > 0) then
                    UIUpdater.SetActionButtonsEnabled(battle_, ui_, true)
                else
                    UIUpdater.SetActionButtonsEnabled(battle_, ui_, false)
                end
            end
        end)
        battle_.isTutorial = true
        -- 战前对话已在 TitleScreen 播完，直接进入倒计时
    end

    -- 所有模式统一进入倒计时
    BattleScreenV2.StartCountdown()

    -- ── 1-3关渐进式文字提示（仅完成过教学战的玩家才显示）────
    local mapLayer = initParams_ and initParams_.mapLayer or 0
    if not isTutorial and Settings.DidTutorialBattle()
        and mapLayer >= 1 and mapLayer <= 3 then
        -- 渐进式提示状态（每场战斗从阶段1开始，不持久化）
        battle_.guideActive = true
        battle_.guideStage = 1
        battle_.guideRhythmOK = 0     -- 跟拍成功的回合数
        battle_.guideShown = false    -- 是否已显示（等前奏结束再显示）
        battle_.tutorialLayer = mapLayer
    end

    return rootWidget
end

function BattleScreenV2.CacheUIRefs()
    local r = ui_.root
    ui_.roundLabel = r:FindById("roundLabel")
    ui_.phaseLabel = r:FindById("phaseLabel")
    ui_.intentLabel = r:FindById("intentLabel")
    ui_.intentIcon = r:FindById("intentIcon")
    ui_.intentIconUnknown = r:FindById("intentIconUnknown")
    ui_.stageContainer = r:FindById("stageContainer")
    ui_.playerPortrait = r:FindById("playerPortrait")
    ui_.enemyPortrait = r:FindById("enemyPortrait")
    ui_.playerLoadoutPanel = r:FindById("playerLoadoutPanel")
    ui_.enemyLoadoutPanel = r:FindById("enemyLoadoutPanel")
end

-- ============================================================================
-- 暂停/恢复
-- ============================================================================
local function isBattleOver()
    return battle_.battleOver
        or battle_.phase == "done"
        or battle_.phase == "resolve"
        or battle_.enemyHp <= 0
        or not GameRun.IsAlive()
end

function BattleScreenV2.PauseGame()
    if isBattleOver() or battle_.phase == "paused" then return end
    -- 教程时停期间禁止暂停（引擎和 BGM 已被教程暂停，再暂停会永久冻结）
    if TutorialController.IsActive() and TutorialController.IsPaused() then return end
    RhythmEngineV2.Pause(); AudioManager.Pause()
    battle_.pausedPhase = battle_.phase
    battle_.phase = "paused"
    -- 十二律盘动画期间也要暂停
    if battle_.pausedPhase == "disk_animation" then TwelveToneDiskWidget.Pause() end
    if ui_.pauseModal then ui_.pauseModal:Open() end
    AudioManager.PlaySFX(SFX.UI_CLICK, 0.6)
end

function BattleScreenV2.ResumeGame()
    if ui_.pauseModal and ui_.pauseModal:IsOpen() then ui_.pauseModal:Close() end
    RhythmEngineV2.Resume(); AudioManager.Resume()
    if battle_.pausedPhase then
        -- 恢复十二律盘动画（如果之前暂停了的话）
        if battle_.pausedPhase == "disk_animation" then TwelveToneDiskWidget.Resume() end
        battle_.phase = battle_.pausedPhase
        battle_.pausedPhase = nil
    end
    AudioManager.PlaySFX(SFX.UI_CLICK, 0.6)
end

--- 轻量冻结：暂停节拍引擎+BGM，不弹暂停面板（用于材质编辑等覆盖层）
function BattleScreenV2.FreezeBattle()
    if isBattleOver() or battle_.phase == "paused" then return end
    if TutorialController.IsActive() and TutorialController.IsPaused() then return end
    RhythmEngineV2.Pause()
    AudioManager.PauseBGMOnly()
    battle_.pausedPhase = battle_.phase
    battle_.phase = "paused"
    -- 十二律盘动画期间也要暂停
    if battle_.pausedPhase == "disk_animation" then TwelveToneDiskWidget.Pause() end
end

--- 解除轻量冻结
function BattleScreenV2.UnfreezeBattle()
    if battle_.phase ~= "paused" then return end
    RhythmEngineV2.Resume()
    AudioManager.ResumeBGMOnly()
    if battle_.pausedPhase then
        -- 恢复十二律盘动画
        if battle_.pausedPhase == "disk_animation" then TwelveToneDiskWidget.Resume() end
        battle_.phase = battle_.pausedPhase
        battle_.pausedPhase = nil
    end
end

-- ============================================================================
-- 乐录（百科）/ 导航
-- ============================================================================
function BattleScreenV2.ShowEncyclopedia()
    if isBattleOver() or battle_.phase == "paused" then return end
    if TutorialController.IsActive() and TutorialController.IsPaused() then return end
    RhythmEngineV2.Pause(); AudioManager.Pause()
    battle_.pausedPhase = battle_.phase
    battle_.phase = "paused"
    -- 十二律盘动画期间也要暂停
    if battle_.pausedPhase == "disk_animation" then TwelveToneDiskWidget.Pause() end
    if ui_.encyclopediaModal then
        ui_.encyclopediaModal:Close()
        ui_.encyclopediaModal:Destroy()
    end
    local modal = UIBuilder.CreateEncyclopediaModal({
        onClose = function() BattleScreenV2.ResumeGame() end,
    })
    ui_.encyclopediaModal = modal
    ui_.root:AddChild(modal)
    modal:Open()
    AudioManager.PlaySFX(SFX.UI_CLICK, 0.6)
end

--- 技艺大卡详情（装备图标点击触发，冻结战斗）
function BattleScreenV2.ShowSkillDetail(skill)
    if isBattleOver() or battle_.phase == "paused" then return end
    if TutorialController.IsActive() and TutorialController.IsPaused() then return end
    BattleScreenV2.FreezeBattle()
    SkillDetailModal.Open(skill, {
        onClose = function()
            BattleScreenV2.UnfreezeBattle()
        end,
    })
end

function BattleScreenV2.ShowNavigation()
    if isBattleOver() or battle_.phase == "paused" then return end
    if TutorialController.IsActive() and TutorialController.IsPaused() then return end
    RhythmEngineV2.Pause(); AudioManager.Pause()
    battle_.pausedPhase = battle_.phase
    battle_.phase = "paused"
    -- 十二律盘动画期间也要暂停
    if battle_.pausedPhase == "disk_animation" then TwelveToneDiskWidget.Pause() end

    if ui_.navOverlay then
        ui_.navOverlay:Remove()
        ui_.navOverlay = nil
    end

    ui_.navOverlay = NavigationOverlay.Show(
        ui_.root,
        battle_.mapNodeId,
        function()
            ui_.navOverlay = nil
            BattleScreenV2.ResumeGame()
        end
    )
end

-- ============================================================================
-- 倒计时 (Ready-Steady-Go)
-- ============================================================================
-- 斩杀机制（BGM结束时触发）
-- ============================================================================

--- 进入斩杀演出阶段
function BattleScreenV2.EnterExecution()
    battle_.phase = "execution"
    battle_.executionRestartTimer_ = nil

    -- 立即停止 BGM 和节奏引擎
    AudioManager.StopBGM()
    RhythmEngineV2.Stop()
    if ui_.rhythmTrack then
        ui_.rhythmTrack:Reset()
    end

    showFeedback("BGM结束! 节奏感下降!")

    -- 显示对话演出
    DialogueModal.Show(ui_.root, {
        portrait = "image/白川泠事件立绘.png",
        characterName = "白川泠",
        lines = ExecutionData.DialogueLines,
        onComplete = function()
            BattleScreenV2.ApplyExecutionPenalty()
        end,
    })
end

--- 应用斩杀HP惩罚
function BattleScreenV2.ApplyExecutionPenalty()
    local tier = battle_.enemyData.tier or "normal"
    local penaltyRate = ExecutionData.HpPenalty[tier] or ExecutionData.HpPenalty.normal
    local maxHp = GameRun.Get("maxPlayerHp") or 1
    local damage = math.floor(maxHp * penaltyRate)
    local currentHp = GameRun.Get("playerHp") or 0

    print("[BattleScreenV2] Execution penalty: tier=" .. tier
        .. " rate=" .. penaltyRate .. " dmg=" .. damage)

    -- 扣血
    local newHp = math.max(0, currentHp - damage)
    GameRun.Set("playerHp", newHp)

    -- 受伤音效
    AudioManager.PlaySFX(SFX.EXECUTION_HURT, 0.7)

    -- 反馈
    local pctText = math.floor(penaltyRate * 100) .. "%"
    showFeedback("节奏感下降! HP-" .. damage .. " (" .. pctText .. "最大HP)")
    UIUpdater.UpdateAllUI(battle_, ui_)

    -- 屏幕震动
    Effects.TriggerShake(shake_, 8, 0.5)

    -- 检查是否淘汰
    if newHp <= 0 then
        showFeedback("节奏感完全丧失... 败北!")
        battle_.battleOver = true
        battle_.playerWon = false
        fx_.showBattleResult(false)
        return
    end

    -- 存活 → 延迟1.5秒后重启回合（让玩家看到扣血效果）
    battle_.executionRestartTimer_ = 1.5
end

--- 重启战斗回合（保留当前HP，重置所有临时状态）
function BattleScreenV2.RestartBattleRound()
    print("[BattleScreenV2] Restarting battle round after execution")

    -- 重置战斗临时状态
    battle_.round = 1
    battle_.playerCharge = 0
    battle_.enemyCharge = 0
    battle_.playerShield = 0
    battle_.enemyShield = 0
    battle_.playerConsecDefend = 0
    battle_.enemyConsecDefend = 0
    battle_.rhythmCombo_ = 0
    battle_.enemyIntent = ""
    battle_.choiceBeatActive_ = false
    battle_.choiceTimedOut_ = nil
    battle_.playerDefenseDisabled = false
    battle_.playerAttackDisabled = false
    battle_.lastResult = nil
    battle_.feedbackText = ""
    battle_.feedbackTimer = 0
    battle_.executionRestartTimer_ = nil

    -- 重置钢琴模式状态
    piano_ = {
        action1 = nil, action2 = nil,
        projectedCharge = 0, activeChoiceBeat = 0,
        isPianoRound = false,
    }

    -- 重置小节
    currentMeasure_ = 1
    bgmStarted_ = false

    -- 重置 BT 变量（不调用 OnBattleStart，避免重复触发战灵等效果）
    GameRun.ResetBattleTracking()
    -- 十二律：重新抽取激活技艺（重启战斗可能产生不同抽取结果）
    GameRun.DrawActiveSkills()

    -- 清空战斗日志
    if ui_.battleLog then
        ui_.battleLog:Clear()
    end

    -- 重置律动条
    if ui_.rhythmTrack then
        ui_.rhythmTrack:Reset()
    end

    -- 停止当前 BGM
    AudioManager.StopBGM()

    -- 重新加载节拍图（重置引擎内部状态）
    local beatMapPath = (initParams_ and initParams_.beatMapPath) or "BeatMaps/BOOM.json"
    RhythmEngineV2.LoadBeatMap(beatMapPath)
    if GameRun.HasRelic("piano") then
        RhythmEngineV2.SetPianoMode(true)
    end

    -- 重建倒计时覆盖层（原覆盖层在首次倒计时结束时已被 Remove）
    local isMobile = Settings.IsSmallScreen()
    local cdImgW = isMobile and 240 or 320
    local cdImgH = math.floor(cdImgW * 1365 / 2048)
    local countdownImg = UI.Panel {
        id = "countdownImg",
        width = cdImgW, height = cdImgH,
        backgroundFit = "contain", opacity = 0,
    }
    local countdownOverlay = UI.Panel {
        id = "countdownOverlay",
        position = "absolute",
        width = "100%", height = "100%",
        justifyContent = "center", alignItems = "center",
        zIndex = 100, opacity = 0,
        pointerEvents = "none",
    }
    countdownOverlay:AddChild(countdownImg)
    ui_.root:AddChild(countdownOverlay)
    ui_.countdownOverlay = countdownOverlay
    ui_.countdownImg = countdownImg

    -- 重置意图为"未知"状态（图标容器收起，文字重置）
    local ib1 = ui_.root and ui_.root:FindById("intentIconBox") or nil
    if ib1 then ib1:SetStyle({ width = 0 }) end
    if ui_.intentIcon then ui_.intentIcon:SetStyle({ opacity = 0, backgroundImage = "" }) end
    if ui_.intentIconUnknown then ui_.intentIconUnknown:SetStyle({ opacity = 0 }) end
    if ui_.intentLabel then ui_.intentLabel:SetText("敌方意图未知...") end

    UIUpdater.SetActionButtonsEnabled(battle_, ui_, false)
    UIUpdater.UpdateAllUI(battle_, ui_)

    showFeedback("重新开始!")

    -- 开始倒计时
    BattleScreenV2.StartCountdown()
end

-- ============================================================================
local countdown_ = { step = 0, beatDuration = 0 }

function BattleScreenV2.StartCountdown()
    battle_.phase = "countdown"
    battle_.phaseTimer = 0
    countdown_.step = 0
    -- 使用 JSON 中的 BPM 计算拍长
    local bpm = RhythmEngineV2.GetBPM()
    if bpm <= 0 then bpm = 109 end
    countdown_.beatDuration = 60 / bpm

    if ui_.countdownOverlay then
        ui_.countdownOverlay:SetStyle({ opacity = 1.0 })
    end
    if ui_.countdownImg then
        ui_.countdownImg:SetStyle({ opacity = 0, backgroundImage = "" })
    end

    -- countdown 期间隐藏律动条，BGM 开始后再启用
    if ui_.rhythmTrack and ui_.rhythmTrack.SetEnabled then
        ui_.rhythmTrack:SetEnabled(false)
    end

    UIUpdater.UpdatePhaseLabel(ui_, "准备...")
end

-- ============================================================================
-- 回合流程
-- ============================================================================
function BattleScreenV2.StartRound()
    print("[BattleScreenV2] Round " .. battle_.round .. " (Measure " .. currentMeasure_ .. ")")
    battle_.phaseTimer = 0

    -- 标记开局叙事进入淡出：等消息 life 到期自然消失后再隐藏
    if ui_.battleLog and ui_.battleLog.props.opacity == 1 then
        battle_.introLogFading = true
    end
    battle_.playerShield = 0
    battle_.enemyShield = 0

    -- 教学钩子：回合开始前
    if TutorialController.IsActive() then
        TutorialController.OnBeforeRound(battle_.round, battle_.playerCharge)
    end

    -- 钢琴模式标记（供 SIEngine 双倍回合计数使用）
    battle_.isPianoMode = GameRun.HasRelic("piano")

    -- SIEngine 回合开始
    local roundEffects = SIEngine.OnRoundStart(battle_)
    if roundEffects.autoShield and roundEffects.autoShield > 0 then
        battle_.playerShield = battle_.playerShield + roundEffects.autoShield
        local sources = roundEffects.autoShieldSources or {}
        local srcText = #sources > 0 and table.concat(sources, "+") or "自动护盾"
        showFeedback(srcText .. ": 自动护盾+" .. roundEffects.autoShield)
    end
    if roundEffects.bonusCharge and roundEffects.bonusCharge > 0 then
        battle_.playerCharge = math.min(GameRun.GetChargeCap(),
            battle_.playerCharge + roundEffects.bonusCharge)
    end

    -- 敌方效果
    local enemyRoundEffects = EnemySIEngine.OnRoundStart()
    if enemyRoundEffects.autoShield and enemyRoundEffects.autoShield > 0 then
        battle_.enemyShield = battle_.enemyShield + enemyRoundEffects.autoShield
    end
    -- 即兴自动护盾
    if enemyRoundEffects.improviseAutoShield and enemyRoundEffects.improviseAutoShield > 0 then
        battle_.enemyShield = battle_.enemyShield + enemyRoundEffects.improviseAutoShield
    end
    -- 即兴回血 (HP<=0后禁止回血)
    if enemyRoundEffects.improviseHeal and enemyRoundEffects.improviseHeal > 0 and battle_.enemyHp > 0 then
        battle_.enemyHp = math.min(battle_.enemyMaxHp, battle_.enemyHp + enemyRoundEffects.improviseHeal)
    end
    -- 三角铁回血 (HP<=0后禁止回血)
    if enemyRoundEffects.triangleHeal and enemyRoundEffects.triangleHeal > 0 and battle_.enemyHp > 0 then
        battle_.enemyHp = math.min(battle_.enemyMaxHp, battle_.enemyHp + enemyRoundEffects.triangleHeal)
    end
    -- 节拍器回血 (HP<=0后禁止回血)
    if enemyRoundEffects.metronomeHeal and enemyRoundEffects.metronomeHeal > 0 and battle_.enemyHp > 0 then
        battle_.enemyHp = math.min(battle_.enemyMaxHp, battle_.enemyHp + enemyRoundEffects.metronomeHeal)
    end

    battle_.playerDefenseDisabled = false
    battle_.playerAttackDisabled = false

    -- 重置意图为"未知"状态（图标容器收起，文字重置）
    local ib2 = ui_.root and ui_.root:FindById("intentIconBox") or nil
    if ib2 then ib2:SetStyle({ width = 0 }) end
    if ui_.intentIcon then ui_.intentIcon:SetStyle({ opacity = 0, backgroundImage = "" }) end
    if ui_.intentIconUnknown then ui_.intentIconUnknown:SetStyle({ opacity = 0 }) end
    if ui_.intentLabel then ui_.intentLabel:SetText("敌方意图未知...") end

    -- 敌方决策
    battle_.enemyIntent = EnemyAI.Decide(battle_.enemyData, battle_.enemyCharge)

    -- 效果器踏板
    if GameRun.GetBT("enemyAttackDisabled") then
        if battle_.enemyIntent == "attackSmall" or battle_.enemyIntent == "attackBig" then
            if battle_.enemyCharge < (battle_.enemyData.chargeCap or 2) then
                battle_.enemyIntent = "charge"
            else
                battle_.enemyIntent = "defend"
            end
            battle_.enemyAttackWasDisabled = true
        end
    end

    -- AI 跟拍逐拍模拟（3拍各自判定miss）
    -- missThreshold 保护"能否行动"，但 anyMiss 影响节拍链等连击型效果
    local failChance = battle_.enemyData.rhythmFailChance or 0
    local enemyMissCount = 0
    local enemyTotalBeats = 3
    for _ = 1, enemyTotalBeats do
        if failChance > 0 and SeedManager.Random("battle") < failChance then
            enemyMissCount = enemyMissCount + 1
        end
    end
    local enemyMissThreshold = 2  -- 允许1次miss仍可行动，与玩家一致
    battle_.enemyRhythmFailed = (enemyMissCount >= enemyMissThreshold)
    local enemyAnyMiss = (enemyMissCount > 0)
    EnemySIEngine.SetRhythmResult(battle_.enemyRhythmFailed, enemyAnyMiss)

    -- 意图可见性（暗牌：前3拍隐藏，拍4揭牌）
    local intentVisible = GameRun.HasRelic("baton")
    UIUpdater.UpdateIntent(battle_, ui_, not intentVisible)
    UIUpdater.SetActionButtonsEnabled(battle_, ui_, false)
    UIUpdater.UpdateAllUI(battle_, ui_)

    if ui_.rhythmTrack then
        ui_.rhythmTrack:Reset()
        ui_.rhythmTrack.notifiedMiss_ = {}
    end

    if ui_.stageBg then ui_.stageBg:SetIntensity(0.8) end

    -- 直接进入节奏（无 show_intent 等待）
    BattleScreenV2.StartRhythm()
end

function BattleScreenV2.StartRhythm()
    local isPiano = GameRun.HasRelic("piano")

    battle_.phase = "rhythm"
    battle_.rhythmCombo_ = battle_.rhythmCombo_ or 0
    UIUpdater.UpdatePhaseLabel(ui_, isPiano and "钢琴跟拍中..." or "跟拍中...")

    local rhythmLabel = ui_.root:FindById("rhythmLabel")
    if rhythmLabel then
        rhythmLabel:SetText(isPiano and "拍1/3跟拍 拍2/4选技能!" or "跟着节拍点击!")
    end

    -- 钢琴模式重置
    if isPiano then
        piano_ = {
            action1 = nil, action2 = nil,
            projectedCharge = 0, activeChoiceBeat = 0,
            isPianoRound = true,
        }
    else
        piano_.isPianoRound = false
    end

    -- MISS 阈值：默认2（允许1次miss），电吉他+1（非钢琴）
    local missThreshold = (initParams_ and initParams_.missThreshold) or 2
    if not isPiano and GameRun.HasRelic("electric_guitar") then
        missThreshold = missThreshold + 1
    end

    -- 抉择拍回调（标准模式和钢琴模式都使用，拍4=抉择窗口）
    local onChoiceBeatOpen = function(beatIndex)
        if isPiano then
            -- 钢琴模式：检查前一拍跟拍是否 miss
            local rhythmBeat = beatIndex - 1
            local rs = RhythmEngineV2.GetState()
            if rs.beatStates and rs.beatStates[rhythmBeat] == "miss" then
                local choiceNum = (beatIndex == 2) and 1 or 2
                showFeedback("拍" .. rhythmBeat .. " miss! 抉择" .. choiceNum .. " 无效")
                return
            end
            piano_.activeChoiceBeat = beatIndex
            local choiceNum = (beatIndex == 2) and 1 or 2
            UIUpdater.UpdatePhaseLabel(ui_, "选技能! 抉择" .. choiceNum)
            -- 拍2/拍4都直接用实际蓄力(action1已即时结算, playerCharge已更新)
            UIUpdater.SetActionButtonsEnabled(battle_, ui_, true)
        else
            -- 标准模式：拍4抉择窗口 → 先检查跟拍miss数
            local rs = RhythmEngineV2.GetState()
            local rhythmMissCount = 0
            for i = 1, 3 do
                if rs.beatStates and rs.beatStates[i] == "miss" then
                    rhythmMissCount = rhythmMissCount + 1
                end
            end

            if rhythmMissCount >= missThreshold then
                -- miss过多 → 禁止行动，只承受敌方攻击
                showFeedback("跟拍失败! 无法行动!")
                AudioManager.PlaySFX(SFX.MISS, 1.0)
                battle_.noResultPhase = true
                UIUpdater.RevealIntent(battle_, ui_)
                Resolver.ResolveEnemyOnly(battle_, fx_, ui_, shake_)
                battle_.noResultPhase = nil
                BattleScreenV2.UpdateConsecDefend(nil, battle_.enemyIntent)
                RhythmEngineV2.CompleteChoiceBeat(4)
            else
                battle_.choiceBeatActive_ = true
                UIUpdater.RevealIntent(battle_, ui_)
                UIUpdater.SetActionButtonsEnabled(battle_, ui_, true)
                UIUpdater.UpdatePhaseLabel(ui_, "选技能!")
            end


        end
    end

    local onChoiceBeatClose = function(beatIndex, completed)
        if isPiano then
            piano_.activeChoiceBeat = 0
            UIUpdater.SetActionButtonsEnabled(battle_, ui_, false)
            if not completed then
                local choiceNum = (beatIndex == 2) and 1 or 2
                GameRun.ChangeHp(-4)
                showFeedback("抉择" .. choiceNum .. " 失败! -4节奏感(HP)")
                AudioManager.PlaySFX(SFX.MISS, 1.0)
                UIUpdater.UpdateAllUI(battle_, ui_)
            end
            UIUpdater.UpdatePhaseLabel(ui_, "钢琴跟拍中...")
        else
            -- 标准模式：拍4窗口关闭
            battle_.choiceBeatActive_ = false
            UIUpdater.SetActionButtonsEnabled(battle_, ui_, false)
            if not completed then
                -- 抉择超时（没选技能） → 只受敌方攻击（不切 phase）
                battle_.choiceTimedOut_ = true
                showFeedback("抉择超时!")
                AudioManager.PlaySFX(SFX.MISS, 0.8)
                battle_.noResultPhase = true
                UIUpdater.RevealIntent(battle_, ui_)
                Resolver.ResolveEnemyOnly(battle_, fx_, ui_, shake_)
                battle_.noResultPhase = nil
                BattleScreenV2.UpdateConsecDefend(nil, battle_.enemyIntent)
            end
        end
    end

    -- 启动 RhythmEngineV2 小节
    RhythmEngineV2.StartMeasure(currentMeasure_, {
        pianoMode = isPiano,
        missThreshold = missThreshold,
        onChoiceBeatOpen = onChoiceBeatOpen,
        onChoiceBeatClose = onChoiceBeatClose,
        onMeasureComplete = function(success, hitCount, perfectCount, missCount, rhythmEffects)
            BattleScreenV2.OnRhythmComplete(success, hitCount, perfectCount, missCount, rhythmEffects)
        end,
        onBGMEnd = function()
            print("[BattleScreenV2] BGM ended → entering execution phase")
            if battle_.battleOver then return end
            -- 教学模式：先时停老师对话教学，再进入斩杀
            if battle_.isTutorial and TutorialController.IsActive() then
                TutorialController.OnPreExecution(function()
                    if not battle_.battleOver then
                        BattleScreenV2.EnterExecution()
                    end
                end)
            else
                BattleScreenV2.EnterExecution()
            end
        end,
    })

end

--- 跟拍阶段完成回调
function BattleScreenV2.OnRhythmComplete(success, hitCount, perfectCount, missCount, rhythmEffects)
    -- 节拍器回血反馈（钢琴/标准模式通用）
    if rhythmEffects and rhythmEffects.metronomeHeal then
        showFeedback("节拍器: +" .. rhythmEffects.metronomeHeal .. "HP")
        UIUpdater.UpdateAllUI(battle_, ui_)
    end

    local isPiano = piano_.isPianoRound

    if isPiano then
        piano_.activeChoiceBeat = 0
        UIUpdater.SetActionButtonsEnabled(battle_, ui_, false)

        if not GameRun.IsAlive() then
            UIUpdater.RevealIntent(battle_, ui_)
            Resolver.ResolveEnemyOnly(battle_, fx_, ui_, shake_)
            BattleScreenV2.UpdateConsecDefend(nil, battle_.enemyIntent)
            return
        end

        -- 钢琴模式: 行动已在拍2/拍4即时结算完毕, 直接推进下一回合
        -- 如果两个抉择都未选(都miss了), 只承受敌方行动
        if not piano_.action1 and not piano_.action2 then
            battle_.noResultPhase = true
            UIUpdater.RevealIntent(battle_, ui_)
            Resolver.ResolveEnemyOnly(battle_, fx_, ui_, shake_)
            battle_.noResultPhase = nil
            BattleScreenV2.UpdateConsecDefend(nil, battle_.enemyIntent)
        elseif not piano_.action2 then
            -- 只选了action1(已在拍2结算, 跳过了OnRoundEnd), action2 miss → 只承受敌方行动
            -- 补录action1的变奏历史(拍2跳过了OnRoundEnd)
            SIEngine.RecordVariationAction(piano_.action1)
            battle_.noResultPhase = true
            UIUpdater.RevealIntent(battle_, ui_)
            Resolver.ResolveEnemyOnly(battle_, fx_, ui_, shake_)
            battle_.noResultPhase = nil
            BattleScreenV2.UpdateConsecDefend(nil, battle_.enemyIntent)
        end
        -- 如果action2已选, 它在拍4已经结算过了, 不再重复

        battle_.comboSfxDelay = 0.15

        -- 曲子即将结束提示（钢琴模式）
        local totalMP = RhythmEngineV2.GetTotalMeasures()
        local remainingP = totalMP - currentMeasure_
        if remainingP == 2 then
            if ui_.statusBar then ui_.statusBar:SetStatus("曲子即将结束!") end
        elseif remainingP == 1 then
            if ui_.statusBar then ui_.statusBar:SetStatus("最后一轮!") end
        end

        if Resolver.CheckBattleEnd(battle_, fx_) then return end
        currentMeasure_ = currentMeasure_ + 1
        battle_.round = battle_.round + 1
        BattleScreenV2.StartRound()
        return
    end

    -- 标准模式：小节结束 → 直接进入下一回合（结算已在拍4回调完成）
    -- 区分：抉择超时 vs 跟拍失败（抉择超时不算跟拍失败）
    local wasChoiceTimeout = battle_.choiceTimedOut_
    battle_.choiceTimedOut_ = nil

    if success then
        local perfectText = ""
        if perfectCount > 0 then
            perfectText = " (PERFECT×" .. perfectCount .. ")"
        end
        if hitCount >= 3 then
            showFeedback("节奏完美! " .. hitCount .. "/3" .. perfectText)
        else
            showFeedback("跟拍通过! " .. hitCount .. "/3" .. perfectText)
        end
        battle_.comboSfxDelay = 0.15
    elseif wasChoiceTimeout then
        -- 跟拍本身可能成功，只是抉择超时（反馈已在 onChoiceBeatClose 显示）
        if hitCount >= 3 then
            showFeedback("节奏完美但抉择超时! " .. hitCount .. "/3")
        else
            showFeedback("跟拍 " .. hitCount .. "/3 + 抉择超时!")
        end
    else
        showFeedback("跟拍失败... " .. hitCount .. "/3")
        AudioManager.PlaySFX(SFX.MISS, 1.0)
    end

    -- 曲子即将结束提示
    local totalM = RhythmEngineV2.GetTotalMeasures()
    local remaining = totalM - currentMeasure_  -- 当前小节刚完成，剩余 = 总数 - 当前
    if remaining == 2 then
        if ui_.statusBar then ui_.statusBar:SetStatus("曲子即将结束!") end
    elseif remaining == 1 then
        if ui_.statusBar then ui_.statusBar:SetStatus("最后一轮!") end
    end

    -- 教学钩子：跟拍结果
    if TutorialController.IsActive() then
        TutorialController.OnRhythmResult(success, hitCount, battle_.round)
    end

    -- 渐进式提示：跟拍成功2回合后 → 阶段1→2
    if battle_.guideActive and battle_.guideStage == 1 and success then
        battle_.guideRhythmOK = (battle_.guideRhythmOK or 0) + 1
        if battle_.guideRhythmOK >= 2 then
            BattleScreenV2._AdvanceGuide(2)
        end
    end

    -- 无论成败，直接推进下一小节
    if Resolver.CheckBattleEnd(battle_, fx_) then return end
    currentMeasure_ = currentMeasure_ + 1
    battle_.round = battle_.round + 1
    BattleScreenV2.StartRound()
end

function BattleScreenV2.StartAction()
    battle_.phase = "action"
    battle_.phaseTimer = 3.0
    UIUpdater.UpdatePhaseLabel(ui_, "选择行动! (3s)")
    UIUpdater.SetActionButtonsEnabled(battle_, ui_, true)

    AudioManager.PlaySFX(SFX.PHASE_TRANSITION, 0.3)
    if ui_.stageBg then ui_.stageBg:SetIntensity(1.0) end

    local rhythmLabel = ui_.root:FindById("rhythmLabel")
    if rhythmLabel then rhythmLabel:SetText("跟拍完成!") end
end

--- 钢琴模式蓄力预测
function BattleScreenV2.CalcPianoProjectedCharge()
    local A = BattleLogic.ACTION
    local projected = battle_.playerCharge
    local action = piano_.action1
    if action == A.ATTACK_SMALL then
        if not SIEngine.IsFreeAttack(A.ATTACK_SMALL) then
            projected = math.max(0, projected - 1)
        end
    elseif action == A.ATTACK_BIG then
        projected = math.max(0, projected - SIEngine.GetAttackBigCost())
    elseif action == A.DEFEND then
        projected = math.max(0, projected - 1)
    end
    piano_.projectedCharge = projected
end

-- ============================================================================
-- 输入处理
-- ============================================================================
function BattleScreenV2.OnRhythmHit()
    if not battle_ then return end

    -- 教学暂停中：手机端点击跟拍按钮 → 通知 TutorialController 关闭气泡
    if TutorialController.IsActive() and TutorialController.IsPaused() then
        TutorialController.TryDismissWithAction("rhythm")
        return
    end

    -- 始终调用 Hit()：引擎非活跃或无窗口时会设 preInputPending 标记
    local hit, beatIndex, reason, isPerfect = RhythmEngineV2.Hit()
    if hit then
        if isPerfect then
            battle_.rhythmCombo_ = (battle_.rhythmCombo_ or 0) + 1
        end
        local combo = battle_.rhythmCombo_ or 0

        if isPerfect then
            AudioManager.PlaySFX(SFX.PERFECT_HIT, 0.9)
        else
            AudioManager.PlaySFX(SFX.HIT_DRUM, 1.0)
        end

        -- 铃鼓揭示
        if isPerfect and GameRun.HasRelic("tambourine") and battle_.intentHidden_ then
            if SeedManager.Random("battle") < 0.15 then
                UIUpdater.RevealIntent(battle_, ui_)
                showFeedback("铃鼓! 敌方意图暴露!", "player")  -- 玩家铃鼓技能，含"敌方"需显式指定侧
                AudioManager.PlaySFX(SFX.PHASE_TRANSITION, 0.5)
                goto rhythm_hit_end
            end
        end

        do
            local perfectTag = isPerfect and " PERFECT!" or ""
            local comboText = combo >= 2 and (" " .. combo .. "连击!") or ""
            showFeedback("拍" .. beatIndex .. " 命中!" .. perfectTag .. comboText)
        end

        ::rhythm_hit_end::

        if ui_.rhythmTrack then ui_.rhythmTrack:NotifyHit(beatIndex, isPerfect) end

        UIUpdater.SetRhythmIcon(ui_, "success")
        battle_.rhythmIconResetTimer_ = 0.3

        local shakeIntensity = math.min(2 + combo, 5)
        Effects.TriggerShake(shake_, shakeIntensity, 0.05 + combo * 0.02)

        -- 按钮弹跳动画（与 PracticeMode 对齐）
        if ui_.rhythmBtn then
            ui_.rhythmBtn:SetStyle({ scale = 0.85 })
        end
        if ui_.rhythmFrame then
            local ac = UIBuilder.COLORS.accent
            ui_.rhythmFrame:SetStyle({
                borderColor = { ac[1], ac[2], ac[3], 180 },
                scale = 0.92,
            })
        end
        battle_.rhythmBtnBounceTimer_ = 0.12

        if ui_.stageBg then
            ui_.stageBg:SetIntensity(0.8 + combo * 0.05)
            ui_.stageBg:FlashGold()
        end
    elseif not reason or reason == "cooldown" then
        -- 预输入或静默忽略：给按钮一个按压动画（热身手感）
        local isPrelude = battle_.phase == "prep" or battle_.phase == "countdown"
        if ui_.rhythmBtn then
            ui_.rhythmBtn:SetStyle({ scale = 0.85 })
            battle_.rhythmBtnBounceTimer_ = 0.12
        end
        -- 边框闪烁反馈（手机端更明显的视觉提示）
        if ui_.rhythmFrame then
            local ac = UIBuilder.COLORS.accent
            ui_.rhythmFrame:SetStyle({
                borderColor = { ac[1], ac[2], ac[3], 180 },
                scale = 0.92,
            })
            -- 通过 bounceTimer 结束时恢复（在 Update 的弹回逻辑中处理）
        end
    elseif reason == "early" and beatIndex then
        -- 抢拍：窗口外点击导致下一拍 MISS
        battle_.rhythmCombo_ = 0
        AudioManager.PlaySFX(SFX.MISS, 1.0)
        showFeedback("抢拍! 拍" .. beatIndex .. " MISS")
        if ui_.rhythmTrack then
            -- miss 回调由 RhythmTrackV2 内部 beatStates 检测触发
        end
        if ui_.stageBg then ui_.stageBg:SetIntensity(0.5) end
        UIUpdater.SetRhythmIcon(ui_, "fail")
        battle_.rhythmIconResetTimer_ = 0.4
    end
end

function BattleScreenV2.OnActionSelected(action)
    -- 教学暂停中：点击技能按钮 → 关闭气泡恢复游戏
    if TutorialController.IsActive() and TutorialController.IsPaused() then
        local inChoice = battle_.choiceBeatActive_ or (piano_ and piano_.activeChoiceBeat and piano_.activeChoiceBeat > 0)
        -- 抉择窗口激活时，先验证行动是否真的能用（蓄力满了按音、蓄力不够按鸣等）
        -- 不能用则不 dismiss，避免气泡关闭但行动失败导致卡死
        if inChoice then
            if action == BattleLogic.ACTION.DEFEND and battle_.playerDefenseDisabled then
                showFeedback("防御被封! 无法使用静!")
                AudioManager.PlaySFX(SFX.MISS, 1.0)
                return
            end
            if (action == BattleLogic.ACTION.ATTACK_SMALL or action == BattleLogic.ACTION.ATTACK_BIG) and battle_.playerAttackDisabled then
                showFeedback("攻击被封! 无法使用奏/鸣!")
                AudioManager.PlaySFX(SFX.MISS, 1.0)
                return
            end
            local canUse, reason = BattleLogic.CanUseAction(action, battle_.playerCharge)
            if not canUse then
                showFeedback(reason or "无法使用")
                AudioManager.PlaySFX(SFX.MISS, 1.0)
                return
            end
        end
        local handled = TutorialController.TryDismissWithAction(action)
        if not handled then return end
        -- dismiss 成功且抉择窗口仍激活：直接执行该行动（避免手机端需要点两次）
        if inChoice then
            -- 继续往下执行，不 return
        else
            return
        end
    end

    -- 钢琴模式：节奏阶段内的抉择拍
    if battle_.phase == "rhythm" and piano_.activeChoiceBeat > 0 then
        BattleScreenV2.OnPianoChoiceBeatAction(action)
        return
    end

    -- 标准模式：拍4抉择窗口内选技能
    if battle_.phase == "rhythm" and battle_.choiceBeatActive_ then
        -- 防御禁用检查
        if action == BattleLogic.ACTION.DEFEND and battle_.playerDefenseDisabled then
            showFeedback("防御被封! 无法使用静!")
            AudioManager.PlaySFX(SFX.MISS, 1.0)
            return
        end
        -- 攻击禁用检查
        if (action == BattleLogic.ACTION.ATTACK_SMALL or action == BattleLogic.ACTION.ATTACK_BIG) and battle_.playerAttackDisabled then
            showFeedback("攻击被封! 无法使用奏/鸣!")
            AudioManager.PlaySFX(SFX.MISS, 1.0)
            return
        end

        local canUse, reason = BattleLogic.CanUseAction(action, battle_.playerCharge)
        if not canUse then
            showFeedback(reason or "无法使用")
            AudioManager.PlaySFX(SFX.MISS, 1.0)
            return
        end

        AudioManager.PlaySFX(SFX.UI_CLICK, 0.7)
        UIBuilder.TriggerSkillBounce(action, ui_)
        battle_.lastPlayerAction = action

        -- 结算（拍4窗口内，不切 phase，等小节结束再推进）
        battle_.noResultPhase = true
        UIUpdater.RevealIntent(battle_, ui_)
        Resolver.ResolveBattle(battle_, action, fx_, ui_, shake_)
        battle_.noResultPhase = nil
        BattleScreenV2.UpdateConsecDefend(action, battle_.enemyIntent)

        -- 教学钩子：行动结果
        if TutorialController.IsActive() then
            TutorialController.OnActionResult(action, battle_.round, battle_.playerCharge)
        end

        -- 渐进式提示：根据行动结果推进阶段
        if battle_.guideActive then
            -- 阶段2→3：使用「音」蓄力后有能量
            if battle_.guideStage == 2 and battle_.playerCharge >= 1 then
                BattleScreenV2._AdvanceGuide(3)
            -- 阶段3→4：拥有2个蓄力
            elseif battle_.guideStage == 3 and battle_.playerCharge >= 2 then
                BattleScreenV2._AdvanceGuide(4)
            end
        end

        -- 标记抉择拍完成，让引擎继续
        RhythmEngineV2.CompleteChoiceBeat(4)
        battle_.choiceBeatActive_ = false
        UIUpdater.SetActionButtonsEnabled(battle_, ui_, false)
        return
    end

    -- 兼容旧 action 阶段（钢琴模式超时等）
    if battle_.phase ~= "action" then return end

    -- 防御禁用检查
    if action == BattleLogic.ACTION.DEFEND and battle_.playerDefenseDisabled then
        showFeedback("防御被封! 无法使用静!")
        AudioManager.PlaySFX(SFX.MISS, 1.0)
        return
    end
    -- 攻击禁用检查
    if (action == BattleLogic.ACTION.ATTACK_SMALL or action == BattleLogic.ACTION.ATTACK_BIG) and battle_.playerAttackDisabled then
        showFeedback("攻击被封! 无法使用奏/鸣!")
        AudioManager.PlaySFX(SFX.MISS, 1.0)
        return
    end

    local canUse, reason = BattleLogic.CanUseAction(action, battle_.playerCharge)
    if not canUse then
        showFeedback(reason or "无法使用")
        AudioManager.PlaySFX(SFX.MISS, 1.0)
        return
    end

    AudioManager.PlaySFX(SFX.UI_CLICK, 0.7)
    battle_.phase = "resolve"
    UIUpdater.SetActionButtonsEnabled(battle_, ui_, false)

    UIUpdater.RevealIntent(battle_, ui_)
    UIUpdater.UpdatePhaseLabel(ui_, "结算中...")

    battle_.lastPlayerAction = action

    Resolver.ResolveBattle(battle_, action, fx_, ui_, shake_)

    BattleScreenV2.UpdateConsecDefend(action, battle_.enemyIntent)
end

--- 钢琴模式抉择拍选技能
--- 新设计: 拍2行动立即结算(敌方无法防御), 拍4行动与敌方正常对抗
function BattleScreenV2.OnPianoChoiceBeatAction(action)
    local beatIndex = piano_.activeChoiceBeat
    if beatIndex == 0 then return end

    if action == BattleLogic.ACTION.DEFEND and battle_.playerDefenseDisabled then
        showFeedback("防御被封! 无法使用静!")
        AudioManager.PlaySFX(SFX.MISS, 1.0)
        return
    end
    if (action == BattleLogic.ACTION.ATTACK_SMALL or action == BattleLogic.ACTION.ATTACK_BIG) and battle_.playerAttackDisabled then
        showFeedback("攻击被封! 无法使用奏/鸣!")
        AudioManager.PlaySFX(SFX.MISS, 1.0)
        return
    end

    local canUse, reason = BattleLogic.CanUseAction(action, battle_.playerCharge)
    if not canUse then
        showFeedback(reason or "无法使用")
        AudioManager.PlaySFX(SFX.MISS, 1.0)
        return
    end

    AudioManager.PlaySFX(SFX.PIANO_CHOICE, 1.0)
    UIBuilder.TriggerSkillBounce(action, ui_)

    RhythmEngineV2.CompleteChoiceBeat(beatIndex)
    UIUpdater.SetActionButtonsEnabled(battle_, ui_, false)
    piano_.activeChoiceBeat = 0

    if beatIndex == 2 then
        -- 拍2: 立即结算, 敌方无法回应(intent=nil), 我方有特权
        piano_.action1 = action
        local info = BattleLogic.ACTION_INFO[action]
        showFeedback("抉择1: " .. (info and info.name or action) .. " 直接出手!")

        -- 临时清除敌方意图, 让 ResolveBattle 按"无敌方行动"结算
        -- 跳过 OnRoundEnd, 等拍4最后一次行动再触发
        local savedIntent = battle_.enemyIntent
        battle_.enemyIntent = nil
        battle_.noResultPhase = true
        battle_.skipRoundEnd = true
        Resolver.ResolveBattle(battle_, action, fx_, ui_, shake_)
        battle_.skipRoundEnd = nil
        battle_.noResultPhase = nil
        battle_.enemyIntent = savedIntent  -- 恢复, 供拍4正常对抗

        -- 更新连续防御(仅玩家侧, 敌方侧不变因为敌方没行动)
        if action == BattleLogic.ACTION.DEFEND then
            battle_.playerConsecDefend = (battle_.playerConsecDefend or 0) + 1
        else
            battle_.playerConsecDefend = 0
        end

        UIUpdater.UpdateAllUI(battle_, ui_)

        -- 检查战斗是否结束(action1可能击杀敌方)
        if Resolver.CheckBattleEnd(battle_, fx_) then return end
    else
        -- 拍4: 与敌方正常对抗结算
        piano_.action2 = action
        local info = BattleLogic.ACTION_INFO[action]
        showFeedback("抉择2: " .. (info and info.name or action))

        battle_.noResultPhase = true
        UIUpdater.RevealIntent(battle_, ui_)
        Resolver.ResolveBattle(battle_, action, fx_, ui_, shake_)
        battle_.noResultPhase = nil
        BattleScreenV2.UpdateConsecDefend(action, battle_.enemyIntent)

        UIUpdater.UpdateAllUI(battle_, ui_)
    end
end

--- 渐进式提示：推进到指定阶段并更新文本（仅当场战斗有效，不持久化）
function BattleScreenV2._AdvanceGuide(newStage)
    if not battle_.guideActive then return end
    if newStage <= battle_.guideStage then return end
    battle_.guideStage = newStage
    local text = TutorialDialogues.GUIDE_STAGES[newStage]
    if text and ui_.tutorialLabel then
        ui_.tutorialLabel:SetText(text)
    end
end

--- 连续防御追踪
function BattleScreenV2.UpdateConsecDefend(playerAction, enemyAction)
    local A = BattleLogic.ACTION
    if playerAction == A.DEFEND then
        battle_.playerConsecDefend = battle_.playerConsecDefend + 1
    else
        battle_.playerConsecDefend = 0
    end
    if enemyAction == A.DEFEND then
        battle_.enemyConsecDefend = battle_.enemyConsecDefend + 1
    else
        battle_.enemyConsecDefend = 0
    end
end

-- ============================================================================
-- V2 跟拍按钮更新（替代 BattleUIUpdater.UpdateRhythmButton）
-- ============================================================================
local ACCENT_COLOR = { 100, 200, 255 }  -- 跟拍按钮高亮色

function BattleScreenV2.UpdateRhythmButtonV2()
    if not ui_.rhythmBtn then return end

    local rhythmActive = RhythmEngineV2.IsActive()
    -- 手机端前奏热身：不完全禁用按钮，允许按压动画触发
    local shouldDisable = battle_.battleOver or battle_.phase == "done"
    ui_.rhythmBtn:SetDisabled(shouldDisable)

    if rhythmActive then
        -- 弹跳动画播放中，不覆盖 scale（与 PracticeMode 对齐）
        if battle_.rhythmBtnBounceTimer_ and battle_.rhythmBtnBounceTimer_ > 0 then
            return
        end
        local inWindow, _ = RhythmEngineV2.IsInHitWindow()
        if inWindow then
            -- 判定窗口内：放大 + 边框发光（节拍同步脉冲）
            ui_.rhythmBtn:SetStyle({ scale = 1.06 })
            if ui_.rhythmFrame then
                ui_.rhythmFrame:SetStyle({
                    borderColor = { ACCENT_COLOR[1], ACCENT_COLOR[2], ACCENT_COLOR[3], 200 },
                    boxShadow = {
                        { x = 0, y = 0, blur = 14, spread = 3,
                          color = { ACCENT_COLOR[1], ACCENT_COLOR[2], ACCENT_COLOR[3], 100 } },
                    },
                })
            end
        else
            -- 节奏进行中但不在窗口：正常
            ui_.rhythmBtn:SetStyle({ scale = 1.0 })
            if ui_.rhythmFrame then
                ui_.rhythmFrame:SetStyle({
                    borderColor = { ACCENT_COLOR[1], ACCENT_COLOR[2], ACCENT_COLOR[3], 80 },
                    boxShadow = {
                        { x = 0, y = 0, blur = 6, spread = 1,
                          color = { ACCENT_COLOR[1], ACCENT_COLOR[2], ACCENT_COLOR[3], 30 } },
                    },
                })
            end
        end
    else
        -- 未激活（前奏/结束等）：bounceTimer 激活时跳过重置，保留弹回动画
        if not battle_.rhythmBtnBounceTimer_ then
            ui_.rhythmBtn:SetStyle({ scale = 1.0 })
            if ui_.rhythmFrame then
                ui_.rhythmFrame:SetStyle({
                    borderColor = { 80, 80, 80, 120 },
                    boxShadow = {},
                })
            end
        end
    end
end

-- ============================================================================
-- Update
-- ============================================================================
function BattleScreenV2.Update(dt)
    if not ui_.root then return end

    -- 先提取 newBeatReached（GetState 有消费副作用，必须在 widget OnUpdate 前读取）
    local newBeatReached = RhythmEngineV2.GetState().newBeatReached

    -- 控件更新
    if ui_.particleWidget then ui_.particleWidget:OnUpdate(dt) end
    if ui_.stageBg then ui_.stageBg:OnUpdate(dt) end
    if ui_.rhythmTrack then ui_.rhythmTrack:OnUpdate(dt) end
    if ui_.floatingText then ui_.floatingText:OnUpdate(dt) end
    if ui_.battleLog then
        ui_.battleLog:OnUpdate(dt)
        -- 开局叙事消息全部消失后，自动隐藏 battleLog
        if battle_.introLogFading and #ui_.battleLog.messages_ == 0 then
            ui_.battleLog.props.opacity = 0
            battle_.introLogFading = false
        end
    end
    if ui_.announceL then ui_.announceL:OnUpdate(dt) end
    if ui_.announceR then ui_.announceR:OnUpdate(dt) end
    if ui_.statusBar then ui_.statusBar:OnUpdate(dt) end
    Effects.UpdateShake(shake_, ui_, dt)
    Effects.UpdatePortraitAnims(dt)
    DialogueModal.Update(dt)
    TutorialController.Update(dt)

    -- 1-3关渐进式提示：前奏结束后显示，基于玩家行为推进阶段
    if ui_.tutorialLabel and battle_.guideActive then
        if not battle_.guideShown and battle_.phase == "rhythm" then
            -- 前奏结束，首次进入跟拍阶段 → 显示当前阶段提示
            battle_.guideShown = true
            local text = TutorialDialogues.GUIDE_STAGES[battle_.guideStage] or ""
            ui_.tutorialLabel:SetText(text)
            ui_.tutorialLabel:SetStyle({ opacity = 1 })
        end
    end

    -- 连击完成音效延迟
    if battle_.comboSfxDelay then
        battle_.comboSfxDelay = battle_.comboSfxDelay - dt
        if battle_.comboSfxDelay <= 0 then
            AudioManager.PlaySFX(SFX.COMBO_COMPLETE, 0.8)
            battle_.comboSfxDelay = nil
        end
    end

    -- 满蓄力呼吸闪烁
    chargeBreathTimer_ = chargeBreathTimer_ + dt
    if battle_.playerCharge >= GameRun.GetChargeCap() and ui_.playerChargeSlots then
        local breath = math.sin(chargeBreathTimer_ * math.pi * 4) * 0.5 + 0.5
        local ba = math.floor(140 + breath * 115)
        local s = 1.0 + breath * 0.08
        for _, slot in ipairs(ui_.playerChargeSlots) do
            local ac = { 212, 165, 255 }
            slot:SetStyle({ borderColor = { ac[1], ac[2], ac[3], ba }, scale = s })
        end
    end
    if battle_.enemyCharge >= (battle_.enemyChargeCap or 2) and ui_.enemyChargeSlots then
        local breath = math.sin(chargeBreathTimer_ * math.pi * 4) * 0.5 + 0.5
        local ba = math.floor(140 + breath * 115)
        local s = 1.0 + breath * 0.08
        for _, slot in ipairs(ui_.enemyChargeSlots) do
            slot:SetStyle({ borderColor = { 255, 68, 68, ba }, scale = s })
        end
    end

    -- ── combo 边框色彩动画 ──
    -- 色相路径: 紫(290) → 洋红(340) → 橙红(20) → 橙(35) → 金(45)
    -- 同步过渡饱和度和明度，25+ 进入彩虹轮换 + 温和波动
    if ui_.infoBarDM then
        comboBorderTimer_ = comboBorderTimer_ + dt
        local combo = battle_.rhythmCombo_ or 0
        -- 基线值（来自 CONFIG: battle.infoBar 的 dmOpts）
        local BASE_HUE, BASE_SAT, BASE_BRT = 290, 98, 93
        -- 首次写入时浅拷贝 dmOpts，避免污染 CONFIG 原始表
        if not ui_.infoBarDM._comboOptsCloned then
            local src = ui_.infoBarDM.dmOpts_
            local copy = {}
            if src then for k, v in pairs(src) do copy[k] = v end end
            ui_.infoBarDM.dmOpts_ = copy
            ui_.infoBarDM._comboOptsCloned = true
        end
        local opts = ui_.infoBarDM.dmOpts_
        if combo <= 0 then
            -- 无 combo: 恢复原色
            opts.tpBorderTexTintHue = BASE_HUE
            opts.tpBorderTexTintSat = BASE_SAT
            opts.tpBorderTexTintBright = BASE_BRT
        elseif combo <= 25 then
            -- 1~25: 关键帧插值 紫→洋红→橙红→橙→金
            -- 连续色相避免 mod 跳变: 290, 340, 380(=20), 395(=35), 405(=45)
            local KF_P   = { 0,    0.25,  0.50,  0.75,  1.0  }
            local KF_HUE = { 290,  340,   380,   395,   405  }
            local KF_SAT = { 98,   95,    90,    84,    76   }
            local KF_BRT = { 93,   88,    86,    91,    96   }
            local p = combo / 25
            -- 找到所在区间并线性插值
            local hue, sat, brt = KF_HUE[5], KF_SAT[5], KF_BRT[5]
            for i = 1, 4 do
                if p <= KF_P[i + 1] then
                    local t = (p - KF_P[i]) / (KF_P[i + 1] - KF_P[i])
                    hue = KF_HUE[i] + t * (KF_HUE[i + 1] - KF_HUE[i])
                    sat = KF_SAT[i] + t * (KF_SAT[i + 1] - KF_SAT[i])
                    brt = KF_BRT[i] + t * (KF_BRT[i + 1] - KF_BRT[i])
                    break
                end
            end
            opts.tpBorderTexTintHue = math.floor(hue) % 360
            opts.tpBorderTexTintSat = math.floor(sat)
            opts.tpBorderTexTintBright = math.floor(brt)
        else
            -- 25+: 彩虹色相轮换 + 饱和度/明度温和波动
            -- 速度随 combo 缓慢递增 (25→100 映射, 超过100不再涨)
            local extra = math.min(combo - 25, 75)  -- 0~75
            -- 色相旋转: 0.3圈/秒 起步, 每多1combo加 0.03, 上限2.5
            local hueSpd = 0.3 + extra * 0.03
            hueSpd = math.min(hueSpd, 2.5)
            local hue = math.floor((comboBorderTimer_ * hueSpd % 1.0) * 360) % 360
            -- 饱和度波动: 中心85, 振幅10 → 范围75~95, 频率缓慢递增
            local satSpd = 0.2 + extra * 0.008   -- 0.2→0.8 Hz
            local satWave = math.sin(comboBorderTimer_ * satSpd * math.pi * 2)
            local sat = math.floor(85 + satWave * 10)
            -- 明度波动: 中心88, 振幅8 → 范围80~96, 错相, 频率更慢
            local brtSpd = 0.15 + extra * 0.006  -- 0.15→0.6 Hz
            local brtWave = math.sin(comboBorderTimer_ * brtSpd * math.pi * 2 + 1.2)
            local brt = math.floor(88 + brtWave * 8)
            opts.tpBorderTexTintHue = hue
            opts.tpBorderTexTintSat = sat
            opts.tpBorderTexTintBright = brt
        end
    end

    if battle_.phase == "paused" then return end

    -- 教学暂停/封锁中：跳过常规键盘输入（由 TutorialController.Update 处理期望按键）
    local tutBlocked = TutorialController.IsActive() and TutorialController.IsInputBlocked()
    if not tutBlocked then
        -- 键盘跟拍 + 技能快捷键
        local keys = Settings.GetKeyBindings()
        if input:GetKeyPress(keys.rhythm) then
            BattleScreenV2.OnRhythmHit()
        end
        -- 技能键（节奏阶段抉择窗口内有效）
        if (battle_.phase == "rhythm" and (battle_.choiceBeatActive_ or piano_.activeChoiceBeat > 0)) then
            if input:GetKeyPress(keys.charge) then
                BattleScreenV2.OnActionSelected("charge")
            elseif input:GetKeyPress(keys.defend) then
                BattleScreenV2.OnActionSelected("defend")
            elseif input:GetKeyPress(keys.attackSmall) then
                BattleScreenV2.OnActionSelected("attackSmall")
            elseif input:GetKeyPress(keys.attackBig) then
                BattleScreenV2.OnActionSelected("attackBig")
            end
        end
    end

    -- 反馈计时（feedbackLabel 已合并到 BattleLogWidget，此处仅维护状态）
    if battle_.feedbackTimer > 0 then
        battle_.feedbackTimer = battle_.feedbackTimer - dt
    end

    -- 跟拍图标状态恢复
    if battle_.rhythmIconResetTimer_ and battle_.rhythmIconResetTimer_ > 0 then
        battle_.rhythmIconResetTimer_ = battle_.rhythmIconResetTimer_ - dt
        if battle_.rhythmIconResetTimer_ <= 0 then
            battle_.rhythmIconResetTimer_ = nil
            UIUpdater.ResetRhythmIcon(ui_)
        end
    end

    -- 跟拍按钮按压弹回（热身动画）
    if battle_.rhythmBtnBounceTimer_ and battle_.rhythmBtnBounceTimer_ > 0 then
        battle_.rhythmBtnBounceTimer_ = battle_.rhythmBtnBounceTimer_ - dt
        if battle_.rhythmBtnBounceTimer_ <= 0 then
            battle_.rhythmBtnBounceTimer_ = nil
            if ui_.rhythmBtn then ui_.rhythmBtn:SetStyle({ scale = 1.0 }) end
            -- 恢复边框样式
            if ui_.rhythmFrame then
                local ac = UIBuilder.COLORS.accent
                ui_.rhythmFrame:SetStyle({
                    borderColor = { ac[1], ac[2], ac[3], 60 },
                    scale = 1.0,
                })
            end
        end
    end

    -- 技能按钮按压弹回（同跟拍键 bounceTimer 机制）
    if UIBuilder.skillBounceTimers_ then
        for action, timer in pairs(UIBuilder.skillBounceTimers_) do
            if timer > 0 then
                UIBuilder.skillBounceTimers_[action] = timer - dt
                if UIBuilder.skillBounceTimers_[action] <= 0 then
                    UIBuilder.skillBounceTimers_[action] = nil
                    -- 弹回：恢复按钮到正常尺寸 + 补设被 bounce 保护期间跳过的 opacity
                    if ui_.skillBtns and ui_.skillBtns[action] then
                        local btn = ui_.skillBtns[action]
                        local targetOpacity = btn:IsDisabled() and 0.75 or 1.0
                        btn:SetStyle({ scale = 1.0, opacity = targetOpacity })
                    end
                    -- 弹回 frame：始终恢复 scale，但仅在按钮未禁用时重启呼吸动画
                    if ui_.skillFrames and ui_.skillFrames[action] then
                        local btn = ui_.skillBtns and ui_.skillBtns[action]
                        ui_.skillFrames[action]:SetStyle({ scale = 1.0, boxShadow = {} })
                        if not btn or not btn:IsDisabled() then
                            -- 重启呼吸动画（OnPointerDown 中被停止）
                            ui_.skillFrames[action]:Animate({
                                keyframes = {
                                    [0]   = { scale = 1.0 },
                                    [0.5] = { scale = 1.06 },
                                    [1]   = { scale = 1.0 },
                                },
                                duration = 2.0,
                                easing = "easeInOut",
                                loop = true,
                            })
                        end
                    end
                end
            end
        end
    end

    -- 跟拍按钮状态：每帧更新（不受引擎激活限制，前奏阶段也需启用按钮）
    BattleScreenV2.UpdateRhythmButtonV2()

    -- 节奏引擎：仅在激活时更新
    if RhythmEngineV2.IsActive() then
        RhythmEngineV2.Update(dt)

        -- 消费预输入自动命中结果（CheckBeatWindows 在窗口开启时触发）
        local preInput = RhythmEngineV2.ConsumePreInput()
        if preInput and preInput.hit then
            local bi = preInput.beatIndex
            local isPre = preInput.isPerfect
            if isPre then
                battle_.rhythmCombo_ = (battle_.rhythmCombo_ or 0) + 1
                AudioManager.PlaySFX(SFX.PERFECT_HIT, 0.9)
            else
                AudioManager.PlaySFX(SFX.HIT_DRUM, 1.0)
            end
            local combo = battle_.rhythmCombo_ or 0
            local perfectTag = isPre and " PERFECT!" or ""
            local comboText = combo >= 2 and (" " .. combo .. "连击!") or ""
            showFeedback("拍" .. bi .. " 命中!" .. perfectTag .. comboText)
            if ui_.rhythmTrack then ui_.rhythmTrack:NotifyHit(bi, isPre) end
            UIUpdater.SetRhythmIcon(ui_, "success")
            battle_.rhythmIconResetTimer_ = 0.3
        end
    end

    -- segments 驱动舞台背景视觉 (intro暗/chorus亮/outro红色警告)
    if ui_.stageBg and bgmStarted_ then
        local seg = RhythmEngineV2.GetCurrentSegment()
        ui_.stageBg:SetSegment(seg and seg.label or nil)
    end

    -- 每拍被动律动反馈：脉冲闪光 + 立绘微动 + 屏幕边缘呼吸
    -- （newBeatReached 在 Update 开头已预提取，避免被 widget OnUpdate 的 GetState 消费）
    if newBeatReached and battle_.phase == "rhythm" then
        -- 立绘微动（每拍轻微缩放脉冲）
        -- 跳过正在播放 Flash 动画的立绘，避免 SetStyle 干扰 opacity transition
        local playerP = ui_.playerPortrait
        local enemyP = ui_.enemyPortrait
        if playerP and not Effects.IsPortraitAnimating("playerPortrait") then
            playerP:SetStyle({ scale = 1.03, translateY = -1 })
        end
        if enemyP and not Effects.IsPortraitAnimating("enemyPortrait") then
            enemyP:SetStyle({ scale = 1.02, translateY = -1 })
        end
        battle_.beatPulseReset_ = 0.12  -- 脉冲恢复计时

        -- 舞台背景脉冲
        if ui_.stageBg then
            ui_.stageBg:FlashGold()
        end
    end

    -- 立绘脉冲恢复（短延迟后恢复原始大小）
    if battle_.beatPulseReset_ then
        battle_.beatPulseReset_ = battle_.beatPulseReset_ - dt
        if battle_.beatPulseReset_ <= 0 then
            battle_.beatPulseReset_ = nil
            local playerP = ui_.playerPortrait
            local enemyP = ui_.enemyPortrait
            if playerP and not Effects.IsPortraitAnimating("playerPortrait") then
                playerP:SetStyle({ scale = 1.0, translateY = 0 })
            end
            if enemyP and not Effects.IsPortraitAnimating("enemyPortrait") then
                enemyP:SetStyle({ scale = 1.0, translateY = 0 })
            end
        end
    end

    -- ====== 状态机 ======
    if battle_.phase == "countdown" then
        battle_.phaseTimer = battle_.phaseTimer + dt
        local bd = countdown_.beatDuration
        local isMobile = Settings.IsSmallScreen()

        local newStep = 1
        if battle_.phaseTimer >= bd * 2 then
            newStep = 3
        elseif battle_.phaseTimer >= bd then
            newStep = 2
        end

        if newStep ~= countdown_.step then
            countdown_.step = newStep
            if ui_.countdownImg then
                local imgMap = {
                    [1] = "image/ready.png",
                    [2] = "image/steady.png",
                    [3] = "image/go.png",
                }
                local scaleMap = { [1] = 1.5, [2] = 1.5, [3] = 2.0 }
                local cdImgW = isMobile and 240 or 320
                local s = scaleMap[newStep]
                local w = math.floor(cdImgW * s)
                local h = math.floor(w * 1365 / 2048)
                ui_.countdownImg:SetStyle({
                    backgroundImage = imgMap[newStep],
                    width = w, height = h, opacity = 1.0,
                })
                if newStep == 1 then
                    AudioManager.PlaySFX(SFX.COUNTDOWN_READY, 0.7)
                elseif newStep == 2 then
                    AudioManager.PlaySFX(SFX.COUNTDOWN_STEADY, 0.8)
                elseif newStep == 3 then
                    AudioManager.PlaySFX(SFX.COUNTDOWN_GO, 1.0)
                end
            end
        end

        if battle_.phaseTimer >= bd * 3 then
            if ui_.countdownOverlay then
                ui_.countdownOverlay:Remove()
                ui_.countdownOverlay = nil
                ui_.countdownImg = nil
            end
            countdown_.step = 0
            -- BGM 开始！先播放（PlayBGM 内部 StopBGM 会清零 offset），再设置叠加偏移
            AudioManager.PlayBGM(battle_.bgmPath, AudioManager.NEW_BGM_GAIN)
            local userOffsetSec = (Settings.GetAudioOffset() or 0) / 1000
            AudioManager.SetAudioOffset((battle_.audioOffset or 0) + userOffsetSec)
            bgmStarted_ = true
            currentMeasure_ = 1
            -- 启用律动条（countdown 期间被禁用）
            if ui_.rhythmTrack and ui_.rhythmTrack.SetEnabled then
                ui_.rhythmTrack:SetEnabled(true)
            end

            -- 十二律盘动画 → 前奏叙事 → 战斗
            local function enterPrepOrStart()
                if battle_.prepMeasuresTotal > 0 then
                    -- 进入前奏准备期：玩家纯听拍，不需要跟拍操作
                    battle_.phase = "prep"
                    battle_.phaseTimer = 0
                    battle_.prepMeasuresLeft = battle_.prepMeasuresTotal
                    UIUpdater.UpdatePhaseLabel(ui_, "听节奏...")
                    -- 前奏叙事：用居中 battleLog 显示（原版样式，屏幕中间大字）
                    local narrative = IntroNarrativeData.Get(battle_.enemyData.id)
                    if ui_.battleLog then
                        ui_.battleLog.props.opacity = 1  -- 开局阶段临时显示
                        if narrative then
                            ui_.battleLog:Push(narrative, { 220, 200, 255 }, 13, false, { life = 5.0 })
                        end
                        ui_.battleLog:Push("听节奏，感受拍点...", nil, nil, nil, { life = 5.0 })
                    end
                    UIUpdater.ShowFeedback(battle_, ui_, "听节奏，感受拍点...")
                else
                    BattleScreenV2.StartRound()
                end
            end

            -- 非教程战斗：播放十二律盘入场动画
            if not battle_.isTutorial then
                local playerSkills = GameRun.GetActiveSkills()
                local enemySkills = battle_.enemyLoadout and battle_.enemyLoadout.skills or {}
                battle_.phase = "disk_animation"
                battle_.phaseTimer = 0
                -- 玩家/敌方技艺栏：空槽模式已在 BuildUITree 中激活，提前显示空槽框体（幽影可见）
                if ui_.playerLoadoutPanel then ui_.playerLoadoutPanel:SetStyle({ visibility = "visible" }) end
                if ui_.enemyLoadoutPanel then ui_.enemyLoadoutPanel:SetStyle({ visibility = "visible" }) end
                -- 获取律动条判定线中心作为圆盘中心
                local cx, cy
                if ui_.rhythmTrack and ui_.rhythmTrack.GetJudgeLineCenter then
                    cx, cy = ui_.rhythmTrack:GetJudgeLineCenter()
                end
                TwelveToneDiskWidget.Show(playerSkills, enemySkills, {
                    centerX = cx,
                    centerY = cy,
                    getCenterFn = function()
                        if ui_.rhythmTrack and ui_.rhythmTrack.GetJudgeLineCenter then
                            return ui_.rhythmTrack:GetJudgeLineCenter()
                        end
                        return cx, cy
                    end,
                    -- 懒获取玩家/敌方图标真实屏幕位置（飞出启动时调用）
                    getPlayerTargetFn = function(index)
                        return UIBuilder.GetPlayerIconPosition(index)
                    end,
                    getEnemyTargetFn = function(index)
                        return UIBuilder.GetEnemyIconPosition(index)
                    end,
                    -- 轮盘图标到达目标时，填充对应空槽
                    onIconArrived = function(playerIndex)
                        UIBuilder.RevealPlayerIcon(playerIndex)
                    end,
                    onEnemyIconArrived = function(enemyIndex)
                        UIBuilder.RevealEnemyIcon(enemyIndex)
                    end,
                    onComplete = function()
                        -- 动画结束：确保所有图标都已显示（防止残余图标未触发回调）
                        UIBuilder.RevealAllPlayerIcons()
                        UIBuilder.RevealAllEnemyIcons()
                        enterPrepOrStart()
                    end,
                })
            else
                -- 教程战斗跳过十二律盘动画，直接显示装备面板（非空槽模式）
                UIBuilder.RevealAllPlayerIcons()
                if ui_.playerLoadoutPanel then ui_.playerLoadoutPanel:SetStyle({ visibility = "visible" }) end
                if ui_.enemyLoadoutPanel then ui_.enemyLoadoutPanel:SetStyle({ visibility = "visible" }) end
                enterPrepOrStart()
            end
        end

    elseif battle_.phase == "prep" then
        -- 前奏准备期: 纯听拍，用 beat map 的实际 downbeat 时间判断
        local bgmTime = AudioManager.GetBGMTime()
        local firstPlayMeasure = battle_.prepMeasuresTotal + 1
        local prepEndTime = RhythmEngineV2.GetMeasureStartTime(firstPlayMeasure)
        if not prepEndTime then
            -- fallback：beat map 不够长，直接用 BPM 估算
            local bpm = RhythmEngineV2.GetBPM()
            if bpm <= 0 then bpm = 109 end
            prepEndTime = battle_.prepMeasuresTotal * (60 / bpm * 4)
        end
        if bgmTime >= prepEndTime then
            -- 准备期结束，进入首回合
            currentMeasure_ = firstPlayMeasure
            BattleScreenV2.StartRound()
        else
            -- 显示倒计时
            local bpm = RhythmEngineV2.GetBPM()
            if bpm <= 0 then bpm = 109 end
            local measureDuration = 60 / bpm * 4
            local measuresLeft = math.ceil((prepEndTime - bgmTime) / measureDuration)
            if measuresLeft ~= battle_.prepMeasuresLeft then
                battle_.prepMeasuresLeft = measuresLeft
                UIUpdater.UpdatePhaseLabel(ui_, "听节奏... " .. measuresLeft)
            end
        end

    elseif battle_.phase == "rhythm" then
        -- 节奏引擎每帧更新（在 rhythm phase 内）
        -- 注: 引擎也在下方统一更新，这里保留以确保状态机分支正确

    elseif battle_.phase == "action" then
        battle_.phaseTimer = battle_.phaseTimer - dt
        if piano_.isPianoRound then
            -- 兜底: 正常流程钢琴不再进入action phase(已在拍内即时结算)
            -- 如果异常进入, 立即推进下一回合
            battle_.phase = "result"
        else
            UIUpdater.UpdatePhaseLabel(ui_, "选择行动! (" .. math.ceil(battle_.phaseTimer) .. "s)")
            if battle_.phaseTimer <= 0 then
                showFeedback("超时! 未选择行动")
                AudioManager.PlaySFX(SFX.MISS, 1.0)
                battle_.phase = "resolve"
                UIUpdater.SetActionButtonsEnabled(battle_, ui_, false)
                UIUpdater.RevealIntent(battle_, ui_)
                Resolver.ResolveEnemyOnly(battle_, fx_, ui_, shake_, "action_timeout")
                BattleScreenV2.UpdateConsecDefend(nil, battle_.enemyIntent)
            end
        end

    elseif battle_.phase == "result" then
        -- 连续流：不等待，直接推进下一回合
        if Resolver.CheckBattleEnd(battle_, fx_) then return end
        currentMeasure_ = currentMeasure_ + 1
        battle_.round = battle_.round + 1
        BattleScreenV2.StartRound()

    elseif battle_.phase == "done" then
        battle_.phaseTimer = battle_.phaseTimer - dt

        -- 教学战超时兜底：resultRecorded 后 10 秒仍未切屏，强制跳转
        if battle_.resultRecorded and battle_.isTutorial and battle_.playerWon then
            battle_.tutorialDoneTimeout_ = (battle_.tutorialDoneTimeout_ or 0) + dt
            if battle_.tutorialDoneTimeout_ >= 10.0 then
                print("[BattleScreenV2] Tutorial done timeout! Force switching to reward")
                battle_.tutorialDoneTimeout_ = nil
                Settings.MarkZeroTutorialShown()
                Settings.MarkTutorialBattleDone()
                ScreenManager.Switch("reward", {
                    mapNodeId = battle_.mapNodeId,
                    mapLayer = battle_.mapLayer or 1,
                    nodeType = "tutorial",
                    enemyName = battle_.enemyData.name,
                    isTutorial = true,
                })
                return
            end
        end

        if battle_.phaseTimer <= 0 and battle_.battleOver and not battle_.resultRecorded then
            battle_.resultRecorded = true
            if battle_.playerWon then
                EventBus.Emit("battle_won", {
                    enemyId = battle_.enemyData.id,
                    enemyTier = battle_.enemyData.tier,
                })

                -- 教学模式：击杀后显示对话，气泡关闭后再跳转奖励
                if battle_.isTutorial then
                    TutorialController.OnEnemyKilled(function()
                        Settings.MarkZeroTutorialShown()
                        Settings.MarkTutorialBattleDone()
                        ScreenManager.Switch("reward", {
                            mapNodeId = battle_.mapNodeId,
                            mapLayer = battle_.mapLayer or 1,
                            nodeType = "tutorial",
                            enemyName = battle_.enemyData.name,
                            isTutorial = true,
                        })
                    end)
                elseif battle_.nodeType == "event_battle" then
                    ScreenManager.Switch("reward", {
                        mapNodeId = battle_.mapNodeId,
                        mapLayer = battle_.mapLayer or 1,
                        nodeType = "event_battle",
                        enemyName = battle_.enemyData.name,
                    })
                elseif battle_.fromMap and battle_.mapNodeId then
                    ScreenManager.Switch("reward", {
                        mapNodeId = battle_.mapNodeId,
                        mapLayer = battle_.mapLayer or 1,
                        nodeType = battle_.nodeType or "battle",
                        enemyName = battle_.enemyData.name,
                        tutorialLayer = battle_.tutorialLayer,  -- 传递给 RewardScreen，选卡后再标记
                    })
                else
                    ScreenManager.Switch("title")
                end
            else
                EventBus.Emit("battle_lost")
                if battle_.nodeType == "event_battle" then
                    ScreenManager.Switch("map", {
                        completedNodeId = battle_.mapNodeId,
                        message = "切磋失败... 下次再来吧",
                    })
                else
                    local skills = GameRun.Get("skills") or {}
                    local relics = GameRun.Get("relics") or {}
                    local skillCount = 0
                    for _ in pairs(skills) do skillCount = skillCount + 1 end
                    local relicCount = 0
                    for _ in pairs(relics) do relicCount = relicCount + 1 end
                    local completedNodes = GameRun.Get("completedNodes") or {}
                    local defeated = 0
                    for _ in pairs(completedNodes) do defeated = defeated + 1 end
                    CareerManager.RecordRun("loss", {
                        layer = GameRun.Get("currentLayer") or 0,
                        seed = SeedManager.GetSeed(),
                        enemiesDefeated = defeated,
                        skills = skillCount,
                        relics = relicCount,
                    })
                    SaveManager.ClearSave()
                    ScreenManager.Switch("title")
                end
            end
        end

    elseif battle_.phase == "execution" then
        -- 斩杀阶段：重启延迟（DialogueModal.Update 已在上方统一调用）
        if battle_.executionRestartTimer_ then
            battle_.executionRestartTimer_ = battle_.executionRestartTimer_ - dt
            if battle_.executionRestartTimer_ <= 0 then
                BattleScreenV2.RestartBattleRound()
            end
        end

    elseif battle_.phase == "idle" then
        battle_.phaseTimer = battle_.phaseTimer + dt
        if battle_.phaseTimer >= 0.5 then
            BattleScreenV2.StartRound()
        end
    end

    -- devOverlay 调试信息
    if ui_.devOverlay then
        local devRs = RhythmEngineV2.GetState()
        local pHp = GameRun.Get("playerHp") or 0
        local pMax = GameRun.Get("maxPlayerHp") or 0
        local intent = battle_.enemyIntent ~= "" and battle_.enemyIntent or "-"
        local timer = string.format("%.1f", battle_.phaseTimer or 0)
        local bgmT = string.format("%.2f", AudioManager.GetBGMTime())
        local parts = {
            "[V2] R", tostring(battle_.round),
            " M", tostring(currentMeasure_), "/", tostring(devRs.totalMeasures),
            " ", battle_.phase, " T:", timer, "s",
            " BGM:", bgmT,
            " | HP:", tostring(pHp), "/", tostring(pMax),
            " C:", tostring(battle_.playerCharge),
            " E:", tostring(battle_.enemyHp), "/", tostring(battle_.enemyMaxHp),
            " I:", intent,
            " H:", tostring(devRs.hitCount), " P:", tostring(devRs.perfectCount), " M:", tostring(devRs.missCount),
            " | FPS:", tostring(time:GetFramesPerSecond()),
        }
        ui_.devOverlay:SetText(table.concat(parts))
    end
end

-- ============================================================================
-- WillHide / Destroy
-- ============================================================================
function BattleScreenV2.WillHide()
    if not ui_.root then return end
    local fadeStyle = { opacity = 0 }
    if ui_.skillBtns then
        for _, btn in pairs(ui_.skillBtns) do
            if btn and btn.SetStyle then btn:SetStyle(fadeStyle) end
        end
    end
    if ui_.skillFrames then
        for _, frame in pairs(ui_.skillFrames) do
            if frame and frame.SetStyle then frame:SetStyle(fadeStyle) end
        end
    end
    if ui_.rhythmBtn then ui_.rhythmBtn:SetStyle(fadeStyle) end
    if ui_.rhythmFrame then ui_.rhythmFrame:SetStyle(fadeStyle) end

    local ids = { "skillZone", "rhythmBtnContainer", "countdownOverlay" }
    for _, id in ipairs(ids) do
        local w = ui_.root:FindById(id)
        if w then
            w:SetStyle({ transition = "opacity 0.3s easeOut", opacity = 0 })
        end
    end
    -- backgroundImage 不继承父级 opacity (BUG-15)，需要直接淡出
    -- 战斗背景图、玩家头像、敌人头像
    local bgIds = { "stageBgImage", "playerPortrait", "enemyPortrait" }
    for _, id in ipairs(bgIds) do
        local w = ui_.root:FindById(id)
        if w then w:SetStyle(fadeStyle) end
    end
    -- skillGreyOverlays 遮罩层
    if ui_.skillGreyOverlays then
        for _, overlay in pairs(ui_.skillGreyOverlays) do
            if overlay and overlay.SetStyle then overlay:SetStyle(fadeStyle) end
        end
    end
    -- matEditBtn
    if ui_.matEditBtn then ui_.matEditBtn:SetStyle(fadeStyle) end
    -- DMPanel (NanoVG 渲染) 不受 opacity 影响，visibility:hidden 使 renderWidgetTree 跳过渲染
    local dmIds = { "intentBadge", "rhythmZone" }
    for _, id in ipairs(dmIds) do
        local w = ui_.root:FindById(id)
        if w then w:SetStyle({ visibility = "hidden" }) end
    end
    -- NanoVG Widget 不受 opacity 影响 (BUG-33)，需要 SetEnabled(false)
    if ui_.stageBg then ui_.stageBg:SetEnabled(false) end
    if ui_.particleWidget and ui_.particleWidget.SetEnabled then ui_.particleWidget:SetEnabled(false) end
    if ui_.floatingText and ui_.floatingText.SetEnabled then ui_.floatingText:SetEnabled(false) end
    if ui_.battleLog and ui_.battleLog.SetEnabled then ui_.battleLog:SetEnabled(false) end
    if ui_.rhythmTrack and ui_.rhythmTrack.SetEnabled then ui_.rhythmTrack:SetEnabled(false) end
    -- 侧边公告和状态栏也是 NanoVG Widget (BUG-33 补充)
    if ui_.announceL and ui_.announceL.SetEnabled then ui_.announceL:SetEnabled(false) end
    if ui_.announceR and ui_.announceR.SetEnabled then ui_.announceR:SetEnabled(false) end
    if ui_.statusBar and ui_.statusBar.SetEnabled then ui_.statusBar:SetEnabled(false) end
end

function BattleScreenV2.Destroy()
    print("[BattleScreenV2] Destroy")
    if fscListenerId_ then
        FSC.Unlisten(fscListenerId_)
        fscListenerId_ = nil
    end
    DialogueModal.Reset()
    TutorialController.Reset()
    RhythmEngineV2.Stop()
    AudioManager.StopBGM()
    if ui_.pauseModal then
        if ui_.pauseModal:IsOpen() then ui_.pauseModal:Close() end
    end
    if ui_.encyclopediaModal then
        pcall(function() ui_.encyclopediaModal:Close() end)
        pcall(function() ui_.encyclopediaModal:Destroy() end)
    end
    if ui_.navOverlay then
        pcall(function() ui_.navOverlay:Remove() end)
        ui_.navOverlay = nil
    end
    if ui_.stageBg then ui_.stageBg:SetEnabled(false) end
    if ui_.particleWidget and ui_.particleWidget.SetEnabled then ui_.particleWidget:SetEnabled(false) end
    if ui_.floatingText and ui_.floatingText.SetEnabled then ui_.floatingText:SetEnabled(false) end
    if ui_.battleLog and ui_.battleLog.SetEnabled then ui_.battleLog:SetEnabled(false) end
    if ui_.rhythmTrack and ui_.rhythmTrack.SetEnabled then ui_.rhythmTrack:SetEnabled(false) end
    if ui_.announceL and ui_.announceL.SetEnabled then ui_.announceL:SetEnabled(false) end
    if ui_.announceR and ui_.announceR.SetEnabled then ui_.announceR:SetEnabled(false) end
    if ui_.statusBar and ui_.statusBar.SetEnabled then ui_.statusBar:SetEnabled(false) end
    if MaterialEditOverlay.IsOpen and MaterialEditOverlay.IsOpen() then
        MaterialEditOverlay.Close()
    end
    ui_ = {}
end

return BattleScreenV2

