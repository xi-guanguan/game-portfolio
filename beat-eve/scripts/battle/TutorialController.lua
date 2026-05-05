-- ============================================================================
-- TutorialController.lua — 教学战斗状态机 (v2)
-- 零级教学战核心控制器：基于"拍到达判定条前"时停 + 按键完成教学
-- ============================================================================

local SpeechBubble = require("widgets.SpeechBubble")
local AudioManager = require("core.AudioManager")
local RhythmEngineV2 = require("battle.RhythmEngineV2")
local BattleLogic = require("battle.BattleLogic")
local Settings = require("core.Settings")
local GameRun = require("core.GameRun")

local TutorialController = {}

-- ── 教学步骤枚举 ──────────────────────────────────────────────
local STEP = {
    NONE        = "none",         -- 未启动/已完成
    RHYTHM      = "rhythm",       -- 教跟拍（第1拍到达前时停）
    ACTION      = "action",       -- 教选技能蓄（第4拍到达前时停）
    CHARGE_DONE = "charge_done",  -- 蓄力成功后教奏（下一回合第4拍到达前时停）
    ATTACK      = "attack",       -- 已教过奏，等蓄力到2教鸣
    MING        = "ming",         -- 教鸣（第4拍到达前时停）
    KILL        = "kill",         -- 击杀后
    NONE_DONE   = "done",         -- 击杀教学完成
}
TutorialController.STEP = STEP

-- ── 对话文案 ──────────────────────────────────────────────────
-- voice 字段为可选语音路径，_PauseAndBubble 中自动播放（设计文档中带 🔊 的步骤）
-- voiceMode: "queue" = 排队播放（必须讲完）, "interrupt" = 打断当前语音播放新的
local DIALOGUES = {
    [STEP.RHYTHM] = {
        speaker = T("tutorial.speaker"),
        text = T("tutorial.rhythm"),
        voice = "audio/voice/teacher_v11_battle_rhythm.ogg",
        voiceMode = "queue",       -- 基础教学，必须讲完
    },
    [STEP.RHYTHM .. "_encourage"] = {
        speaker = T("tutorial.speaker"),
        text = T("tutorial.rhythm_encourage"),
        voice = "audio/voice/teacher_v17_encourage.ogg",
        voiceMode = "queue",       -- 鼓励语，排队讲完
    },
    [STEP.RHYTHM .. "_skip"] = {
        speaker = T("tutorial.speaker"),
        text = T("tutorial.rhythm_skip"),
        voice = "audio/voice/teacher_v18_skip.ogg",
        voiceMode = "queue",       -- 跳过提示，排队讲完
    },
    [STEP.ACTION] = {
        speaker = T("tutorial.speaker"),
        text = T("tutorial.action"),
        voice = "audio/voice/teacher_v13_charge.ogg",
        voiceMode = "queue",       -- 蓄力教学，必须讲完
    },
    [STEP.ACTION .. "_wrong"] = {
        speaker = T("tutorial.speaker"),
        text = T("tutorial.action_wrong"),
        voice = "audio/voice/teacher_v19_wrong_choice.ogg",
        voiceMode = "queue",       -- 纠错教学，必须讲完
    },
    [STEP.CHARGE_DONE] = {
        speaker = T("tutorial.speaker"),
        text = T("tutorial.charge_done"),
        voice = "audio/voice/teacher_v14_attack.ogg",
        voiceMode = "interrupt",   -- 打断当前语音（玩家已理解蓄力）
    },
    [STEP.ATTACK] = {
        speaker = T("tutorial.speaker"),
        text = T("tutorial.attack"),
        voice = "audio/voice/teacher_v20_attack_explain.ogg",
        voiceMode = "queue",       -- 奏解说，排队讲完
    },
    [STEP.MING] = {
        speaker = T("tutorial.speaker"),
        text = T("tutorial.ming"),
        voice = "audio/voice/teacher_v15_ming.ogg",
        voiceMode = "interrupt",   -- 鸣是进阶操作，玩家打得快可以打断
    },
    [STEP.MING .. "_force"] = {
        speaker = T("tutorial.speaker"),
        text = T("tutorial.ming_force"),
        voice = "audio/voice/teacher_v21_force_ming.ogg",
        voiceMode = "interrupt",   -- 强制鸣提示，可打断
    },
    [STEP.KILL] = {
        speaker = T("tutorial.speaker"),
        text = T("tutorial.kill"),
        voice = "audio/voice/teacher_v16_kill.ogg",
        voiceMode = "interrupt",   -- 击杀反馈，可打断
    },
    -- V12 容错教学（奏成功后蓄力期间，能抉择但有miss时触发）
    ["miss_tolerance"] = {
        speaker = T("tutorial.speaker"),
        text = T("tutorial.miss_tolerance"),
        voice = "audio/voice/teacher_v12_miss_tolerance.ogg",
        voiceMode = "queue",       -- 容错说明，排队讲完
    },
    -- 斩杀前教学（BGM 结束时触发）
    ["pre_execute"] = {
        speaker = T("tutorial.speaker"),
        text = T("tutorial.pre_execute"),
        voice = "audio/voice/teacher_v22_bgm_end.ogg",
        voiceMode = "interrupt",   -- 斩杀前提示，可打断
    },
}

-- ── "拍接近"检测配置 ──
local APPROACH_LEAD_MS = 0.001   -- 判定窗口开启前 1ms 触发时停
-- 时停触发条件：bgmTime >= beatTimestamp - hitHalfWindow - APPROACH_LEAD_MS
-- 即：拍的判定窗口刚要开启时暂停

-- ── 内部状态 ──────────────────────────────────────────────────
local state_ = {
    active = false,
    step = STEP.NONE,
    -- 防卡关计数
    rhythmMissTotal = 0,
    rhythmSkipped = false,
    actionWrongCount = 0,
    chargeDoneShown = false,
    attackShown = false,
    mingPromptCount = 0,
    mingForced = false,
    -- 暂停状态
    paused = false,
    expectedAction = nil,       -- 当前气泡期望玩家按的行动键
    allowedActions = nil,       -- 当前气泡允许的所有行动键（数组）
    -- 拍前时停状态
    pendingStopBeat = 0,        -- 要在这个拍到达前时停（1=跟拍教学，4=行动教学）
    pendingStopTriggered = false, -- 已触发过此拍的时停
    inputBlocked = false,        -- 判定窗口前输入封锁（防下意识按键）
    -- 斩杀教学
    executeHintShown = false,
    -- 非暂停气泡状态
    noPauseBubbleActive = false,
    noPauseBubbleOnDismiss = nil,
    -- 容错教学
    v12Shown = false,           -- V12容错教学是否已显示
    roundMissCount = 0,         -- 当回合miss次数（每回合重置）
    hasEverCharged = false,     -- 是否曾经蓄过力（用于skip条件判断）
    -- 回调
    battleRef = nil,
    uiRef = nil,
    bubbleParent = nil,
    -- HP 保护
    hpBeforeBattle = 0,         -- 教学战开始前的 HP（用于恢复）
}

-- ============================================================================
-- 公开 API
-- ============================================================================

--- 初始化教学控制器
---@param battle table 战斗状态
---@param ui table UI 引用
---@param bubbleParent table 气泡挂载父节点
---@param onPauseUI function|nil 教程暂停时控制 UI 按钮的回调: (paused: boolean, allowedActions: string[]|nil)
function TutorialController.Init(battle, ui, bubbleParent, onPauseUI)
    state_.active = true
    state_.step = STEP.RHYTHM
    state_.rhythmMissTotal = 0
    state_.rhythmSkipped = false
    state_.actionWrongCount = 0
    state_.chargeDoneShown = false
    state_.attackShown = false
    state_.mingPromptCount = 0
    state_.mingForced = false
    state_.paused = false
    state_.expectedAction = nil
    state_.allowedActions = nil
    state_.pendingStopBeat = 1  -- 第1回合在第1拍前时停教跟拍
    state_.pendingStopTriggered = false
    state_.executeHintShown = false
    state_.noPauseBubbleActive = false
    state_.noPauseBubbleOnDismiss = nil
    state_.v12Shown = false
    state_.roundMissCount = 0
    state_.hasEverCharged = false
    state_.encourageShown = false
    state_.battleRef = battle
    state_.uiRef = ui
    state_.bubbleParent = bubbleParent
    state_.onPauseUI = onPauseUI
    -- 记录教学战前 HP
    state_.hpBeforeBattle = GameRun.Get("playerHp") or 200

    print("[Tutorial] Init - starting tutorial battle, HP saved: " .. state_.hpBeforeBattle)
end

function TutorialController.IsActive()
    return state_.active
end

function TutorialController.GetStep()
    return state_.step
end

function TutorialController.IsPaused()
    return state_.paused
end

--- 检查行动是否真的可用（蓄力满了不能再蓄、蓄力不够不能鸣等）
---@param action string
---@return boolean
local function canActuallyUse(action)
    if not state_.battleRef then return true end
    -- rhythm 不是技能行动，始终允许
    if action == "rhythm" then return true end
    local canUse = BattleLogic.CanUseAction(action, state_.battleRef.playerCharge)
    return canUse
end

--- 是否处于输入封锁状态（时停前后的短暂窗口）
function TutorialController.IsInputBlocked()
    if not state_.active then return false end
    return state_.paused or state_.inputBlocked
end

--- 每帧更新（更新气泡动画 + 检测"拍接近"时停 + 检测期望按键）
---@param dt number
function TutorialController.Update(dt)
    if not state_.active then return end
    SpeechBubble.Update(dt)

    -- ── 语音队列推进 ──
    AudioManager.UpdateVoiceQueue()

    -- ── 非暂停气泡：语音结束后自动关闭 ──
    if state_.noPauseBubbleActive and SpeechBubble.IsActive() then
        if not AudioManager.IsVoicePlaying() then
            SpeechBubble.Dismiss()  -- 触发 onDismiss 回调
        end
    end

    -- ── 拍前时停检测（两阶段） ──
    -- 阶段1：判定窗口前 1ms → 封锁输入（防下意识按键）
    -- 阶段2：拍到达判定条时 → 时停暂停 + 显示气泡（恢复后玩家有完整后半窗口操作）
    if not state_.paused and state_.pendingStopBeat > 0 and not state_.pendingStopTriggered then
        local beatTs, beatState, isChoice = RhythmEngineV2.GetBeatInfo(state_.pendingStopBeat)
        if beatTs and beatState == "pending" then
            local bgmTime = AudioManager.GetBGMTime()
            local hitHalf = RhythmEngineV2.GetHitHalfWindow()

            -- 阶段1：封锁输入（判定窗口前 1ms）
            if not state_.inputBlocked then
                local blockTime = beatTs - hitHalf - APPROACH_LEAD_MS
                if bgmTime >= blockTime then
                    state_.inputBlocked = true
                    RhythmEngineV2.SetTutorialInputBlock(true)
                end
            end

            -- 阶段2：perfect 窗口左边缘时停（恢复后玩家在 perfect 窗口内，有足够时间操作）
            local perfectHalf = RhythmEngineV2.GetPerfectHalfWindow()
            local pauseTime = beatTs - perfectHalf
            if bgmTime >= pauseTime then
                state_.pendingStopTriggered = true
                TutorialController._TriggerBeatApproachStop()
            end
        elseif state_.inputBlocked then
            -- ── 竞态修复 ──
            -- 拍已被消费（onChoiceBeatOpen 在阶段2前自动结算了抉择拍）
            -- 但 inputBlocked 仍为 true → 立即清除，防止永久死锁
            print("[Tutorial] Race fix: beat " .. state_.pendingStopBeat
                .. " consumed while inputBlocked, clearing")
            state_.inputBlocked = false
            RhythmEngineV2.SetTutorialInputBlock(false)
            state_.pendingStopTriggered = true  -- 标记已处理
        end
    end

    -- ── 教学暂停中：检测期望按键 → 关闭气泡 ──
    if state_.paused and SpeechBubble.IsActive() then
        local keys = Settings.GetKeyBindings()
        local keyMap = {
            rhythm      = keys.rhythm,
            charge      = keys.charge,
            defend      = keys.defend,
            attackSmall = keys.attackSmall,
            attackBig   = keys.attackBig,
        }

        -- 检查期望行动的按键
        if state_.expectedAction then
            local keyToCheck = keyMap[state_.expectedAction]
            if keyToCheck and input:GetKeyPress(keyToCheck) and canActuallyUse(state_.expectedAction) then
                SpeechBubble.Dismiss()
                return
            end
        end

        -- 检查所有允许的行动按键
        if state_.allowedActions then
            for _, action in ipairs(state_.allowedActions) do
                local keyToCheck = keyMap[action]
                if keyToCheck and input:GetKeyPress(keyToCheck) and canActuallyUse(action) then
                    SpeechBubble.Dismiss()
                    return
                end
            end
        end

        -- 对话框里也可以点击空格关闭（点击对话框由 SpeechBubble._OnClick 处理）
    end
end

--- 鼠标点击技能按钮时尝试关闭教学气泡
---@param action string 玩家点击的行动
---@return boolean handled 是否已处理
function TutorialController.TryDismissWithAction(action)
    if not state_.paused or not SpeechBubble.IsActive() then return false end

    -- 检查是否是期望的行动
    if state_.expectedAction and action == state_.expectedAction then
        if not canActuallyUse(action) then return false end
        SpeechBubble.Dismiss()
        return true
    end

    -- 检查是否在允许的行动列表中
    if state_.allowedActions then
        for _, allowed in ipairs(state_.allowedActions) do
            if action == allowed then
                if not canActuallyUse(action) then return false end
                SpeechBubble.Dismiss()
                return true
            end
        end
    end

    return false
end

function TutorialController.Reset()
    if SpeechBubble.IsActive() then
        SpeechBubble.Dismiss(true)
    end
    -- 停止语音播放 + 清空队列
    AudioManager.StopVoice()
    -- 清除输入封锁
    state_.inputBlocked = false
    RhythmEngineV2.SetTutorialInputBlock(false)
    state_.noPauseBubbleActive = false
    state_.noPauseBubbleOnDismiss = nil
    state_.active = false
    state_.step = STEP.NONE
    state_.paused = false
    state_.battleRef = nil
    state_.uiRef = nil
    state_.bubbleParent = nil
    state_.onPauseUI = nil
end

--- 恢复教学战前的 HP（教学战结束后调用）
function TutorialController.RestoreHP()
    local saved = state_.hpBeforeBattle or 200
    local maxHp = GameRun.Get("maxPlayerHp") or 200
    GameRun.Set("playerHp", math.min(saved, maxHp))
    print("[Tutorial] HP restored to " .. math.min(saved, maxHp))
end

-- ============================================================================
-- 钩子：由 BattleScreenV2 在关键时机调用
-- ============================================================================

--- 回合开始前调用
---@param round number 当前回合数
---@param playerCharge number 玩家当前蓄力
function TutorialController.OnBeforeRound(round, playerCharge)
    if not state_.active then return end

    -- ── 安全清理：重置上一回合可能残留的输入封锁 ──
    -- 防止竞态条件导致 inputBlocked 永久残留（onChoiceBeatOpen 在教程暂停前
    -- 就自动结算了抉择拍，导致阶段2无法触发、inputBlocked 无法清除）
    if state_.inputBlocked and not state_.paused then
        print("[Tutorial] OnBeforeRound: clearing stale inputBlocked")
        state_.inputBlocked = false
        RhythmEngineV2.SetTutorialInputBlock(false)
    end

    -- ── 步骤自动校正：根据玩家实际状态跳过已不适用的步骤 ──
    -- 玩家可能忽略教程指导自由操作，导致实际状态超前于教程步骤
    local step = state_.step
    local cap = GameRun.GetChargeCap()

    if step == STEP.ACTION and playerCharge >= 1 then
        print("[Tutorial] Auto-advance: ACTION → CHARGE_DONE (charge=" .. playerCharge .. ")")
        state_.step = STEP.CHARGE_DONE
        step = STEP.CHARGE_DONE
    end
    if step == STEP.CHARGE_DONE and playerCharge >= 2 then
        print("[Tutorial] Auto-advance: CHARGE_DONE → MING (charge=" .. playerCharge .. ")")
        state_.step = STEP.MING
        step = STEP.MING
    end

    -- ── 每回合重置本回合 miss 计数 ──
    state_.roundMissCount = 0

    -- ── RHYTHM skip 判断（≥10miss + 从没蓄过力 + 无法行动） ──
    if step == STEP.RHYTHM and not state_.rhythmSkipped
        and state_.rhythmMissTotal >= 10
        and not state_.hasEverCharged
        and playerCharge == 0 then
        -- 触发 skip：时停 + 补 1 能量 + 跳到 CHARGE_DONE
        print("[Tutorial][DIAG] missTotal>=10 + never charged + charge=0 → SKIP rhythm")
        state_.rhythmSkipped = true
        state_.step = STEP.CHARGE_DONE
        step = STEP.CHARGE_DONE

        -- 补 1 能量并刷新蓄力槽 UI
        if state_.battleRef then
            state_.battleRef.playerCharge = 1
            -- 刷新 UI（通过 UIUpdater）
            local ok, err = pcall(function()
                local UIUpdater = require("battle.BattleUIUpdater")
                UIUpdater.UpdateAllUI(state_.battleRef, state_.uiRef)
            end)
            if not ok then
                print("[Tutorial] WARNING: UIUpdater.UpdateAllUI failed: " .. tostring(err))
            end
        end

        -- 时停气泡：允许选奏关闭（草稿要求"这次时停可以选择奏"）
        TutorialController._PauseAndBubble(DIALOGUES[STEP.RHYTHM .. "_skip"], function()
            state_.pendingStopBeat = 4
            state_.pendingStopTriggered = false
        end, "attackSmall", { "attackSmall", "charge", "defend" })
        return  -- skip 已处理，不再设置 pendingStopBeat
    end

    -- 根据当前步骤设置本回合的"拍前时停"目标
    if step == STEP.RHYTHM then
        -- 教跟拍：第1拍到达前时停
        state_.pendingStopBeat = 1
        state_.pendingStopTriggered = false

    elseif step == STEP.ACTION then
        -- 教蓄力：第4拍到达前时停
        state_.pendingStopBeat = 4
        state_.pendingStopTriggered = false

    elseif step == STEP.CHARGE_DONE then
        -- 教奏：第4拍到达前时停
        state_.pendingStopBeat = 4
        state_.pendingStopTriggered = false

    elseif step == STEP.MING then
        -- 教鸣：需要蓄力>=2时在第4拍到达前时停
        if playerCharge >= 2 then
            state_.pendingStopBeat = 4
            state_.pendingStopTriggered = false
        else
            state_.pendingStopBeat = 0
            state_.pendingStopTriggered = false
        end

    elseif step == STEP.ATTACK then
        -- 奏教学后等蓄力到2，暂不时停
        state_.pendingStopBeat = 0
        state_.pendingStopTriggered = false
    else
        state_.pendingStopBeat = 0
        state_.pendingStopTriggered = false
    end
end

--- 跟拍结果回调
---@param success boolean
---@param hitCount number
---@param round number
function TutorialController.OnRhythmResult(success, hitCount, round)
    if not state_.active then return end
    local step = state_.step

    -- ── 全步骤 miss 计数（按 beat 粒度） ──
    local beatMisses = 3 - hitCount  -- 本回合 miss 的 beat 数
    if beatMisses > 0 then
        state_.rhythmMissTotal = state_.rhythmMissTotal + beatMisses
        state_.roundMissCount = beatMisses  -- 本回合 miss 数（供 V12 判断）
    end

    print("[Tutorial][DIAG] OnRhythmResult: success=" .. tostring(success)
        .. " hitCount=" .. tostring(hitCount) .. " round=" .. tostring(round)
        .. " step=" .. tostring(step) .. " missTotal=" .. tostring(state_.rhythmMissTotal)
        .. " roundMiss=" .. tostring(state_.roundMissCount))

    -- ── encourage: missTotal 达到 5 时触发一次（任意 step，不暂停） ──
    if not state_.encourageShown and state_.rhythmMissTotal >= 5 then
        state_.encourageShown = true
        print("[Tutorial][DIAG] missTotal>=5 → encourage bubble (no pause)")
        TutorialController._ShowBubbleNoPause(DIALOGUES[STEP.RHYTHM .. "_encourage"])
    end

    -- ── V12 容错教学: step==ATTACK 期间，本回合有 miss 时触发一次（不暂停） ──
    if step == STEP.ATTACK and not state_.v12Shown and state_.roundMissCount >= 1 then
        state_.v12Shown = true
        print("[Tutorial][DIAG] V12 miss tolerance triggered (roundMiss=" .. state_.roundMissCount .. ")")
        TutorialController._ShowBubbleNoPause(DIALOGUES["miss_tolerance"])
    end

    if step == STEP.RHYTHM then
        if success then
            -- 跟拍成功 → 推进到行动教学
            print("[Tutorial][DIAG] Rhythm success → advance to ACTION")
            state_.step = STEP.ACTION
            state_.pendingStopBeat = 4
            state_.pendingStopTriggered = false
        end
        -- skip 在 OnBeforeRound 中判断（需要检测"到了无法行动的抉择阶段"）
    end
end

--- 玩家行动结果回调
---@param action string
---@param round number
---@param playerCharge number 行动后的蓄力值
function TutorialController.OnActionResult(action, round, playerCharge)
    if not state_.active then return end
    local step = state_.step
    local A = BattleLogic.ACTION

    -- ── 蓄力追踪（用于 skip 条件判断） ──
    if action == A.CHARGE then
        state_.hasEverCharged = true
    end

    if step == STEP.ACTION then
        if action == A.CHARGE then
            -- 蓄力成功 → 下一回合教奏
            state_.step = STEP.CHARGE_DONE
            state_.chargeDoneShown = true
        else
            state_.actionWrongCount = state_.actionWrongCount + 1
            -- 下一回合继续教蓄
        end

    elseif step == STEP.CHARGE_DONE then
        if action == A.ATTACK_SMALL then
            -- 奏成功 → 进入 ATTACK 步骤，显示 V20 说明（不暂停）
            state_.step = STEP.ATTACK
            state_.attackShown = true
            print("[Tutorial][DIAG] 奏成功 → ATTACK step, showing V20 (no pause)")
            TutorialController._ShowBubbleNoPause(DIALOGUES[STEP.ATTACK])
            -- 不立即跳到 MING，等蓄力到 2 后在 OnBeforeRound 中自动校正
        elseif action == A.CHARGE then
            if playerCharge >= 2 then
                state_.step = STEP.MING
            end
        end

    elseif step == STEP.ATTACK then
        -- ATTACK 步骤：等玩家蓄力到 2 后跳到 MING
        if action == A.CHARGE and playerCharge >= 2 then
            state_.step = STEP.MING
        end
        -- V12 容错教学已移至 OnRhythmResult（OnActionResult 时本回合 miss 数据尚未更新）

    elseif step == STEP.MING then
        if action == A.ATTACK_BIG then
            state_.step = STEP.KILL
        elseif action == A.CHARGE and playerCharge >= 2 then
            state_.mingPromptCount = state_.mingPromptCount + 1
            if state_.mingPromptCount >= 2 then
                state_.mingForced = true
            end
        end
    end
end

--- 敌人被击杀时调用
---@param onComplete function|nil
function TutorialController.OnEnemyKilled(onComplete)
    if not state_.active then
        if onComplete then
            local ok, err = pcall(onComplete)
            if not ok then print("[Tutorial] ERROR in onComplete (inactive): " .. tostring(err)) end
        end
        return
    end
    state_.step = STEP.KILL
    -- 不暂停，语音结束后自动关闭气泡
    TutorialController._ShowBubbleNoPause(DIALOGUES[STEP.KILL], function()
        local ok, err = pcall(function()
            state_.step = STEP.NONE_DONE
            state_.active = false
            -- 恢复教学战前 HP
            TutorialController.RestoreHP()
            print("[Tutorial] Completed!")
            if onComplete then onComplete() end
        end)
        if not ok then
            print("[Tutorial] ERROR in OnEnemyKilled callback: " .. tostring(err))
            -- 兜底：确保即使出错也尝试跳转
            state_.active = false
            if onComplete then
                local ok2, err2 = pcall(onComplete)
                if not ok2 then print("[Tutorial] ERROR in fallback onComplete: " .. tostring(err2)) end
            end
        end
    end)
end

--- BGM 结束、即将进入斩杀阶段前调用（由 BattleScreenV2 的 onBGMEnd 回调触发）
--- 时停显示老师教学对话，对话结束后通过 onComplete 回调继续斩杀流程
---@param onComplete function 对话结束后调用（进入斩杀阶段）
function TutorialController.OnPreExecution(onComplete)
    if not state_.active then
        if onComplete then onComplete() end
        return
    end
    if state_.executeHintShown then
        if onComplete then onComplete() end
        return
    end
    state_.executeHintShown = true
    TutorialController._PauseAndBubble(DIALOGUES["pre_execute"], function()
        if onComplete then onComplete() end
    end)
end

--- 检查是否应该限制玩家行动选择
---@return string|nil suggestedAction
---@return string|nil hintText
function TutorialController.GetActionHint()
    if not state_.active then return nil, nil end
    local step = state_.step
    local A = BattleLogic.ACTION

    if step == STEP.ACTION then
        return A.CHARGE, T("tutorial.hint_charge")
    elseif step == STEP.CHARGE_DONE then
        return A.ATTACK_SMALL, T("tutorial.hint_attack_small")
    elseif step == STEP.MING and state_.mingForced then
        return A.ATTACK_BIG, T("tutorial.hint_attack_big")
    end

    return nil, nil
end

-- ============================================================================
-- 内部逻辑
-- ============================================================================

--- 根据当前步骤和接近的拍，触发对应的教学时停
function TutorialController._TriggerBeatApproachStop()
    local step = state_.step
    local beat = state_.pendingStopBeat

    print("[Tutorial][DIAG] _TriggerBeatApproachStop: step=" .. tostring(step)
        .. " beat=" .. tostring(beat) .. " missTotal=" .. tostring(state_.rhythmMissTotal))

    if step == STEP.RHYTHM and beat == 1 then
        -- 第1拍接近：教跟拍
        -- encourage(≥5) 和 skip(≥10) 在 OnRhythmResult / OnBeforeRound 中处理（不时停）
        -- 这里只处理首次教学和普通教学时停
        local dialogue = DIALOGUES[STEP.RHYTHM]
        print("[Tutorial][DIAG] Showing dialogue: rhythm (missTotal=" .. state_.rhythmMissTotal .. ")")
        TutorialController._PauseAndBubble(dialogue, nil, "rhythm")

    elseif step == STEP.ACTION and beat == 4 then
        -- 第4拍接近：教蓄力
        local dialogue = DIALOGUES[STEP.ACTION]
        if state_.actionWrongCount > 0 then
            dialogue = DIALOGUES[STEP.ACTION .. "_wrong"]
        end
        -- 允许按蓄力或防御来关闭气泡（都算有效行动）
        TutorialController._PauseAndBubble(dialogue, nil, "charge", { "charge", "defend" })

    elseif step == STEP.CHARGE_DONE and beat == 4 then
        -- 第4拍接近：教奏
        TutorialController._PauseAndBubble(DIALOGUES[STEP.CHARGE_DONE], nil, "attackSmall",
            { "attackSmall", "defend", "charge" })

    elseif step == STEP.MING and beat == 4 then
        -- 第4拍接近：教鸣
        local dialogue = DIALOGUES[STEP.MING]
        if state_.mingPromptCount >= 2 then
            dialogue = DIALOGUES[STEP.MING .. "_force"]
        end
        if state_.mingPromptCount == 0 then
            state_.mingPromptCount = 1
        end
        TutorialController._PauseAndBubble(dialogue, nil, "attackBig",
            { "attackBig", "attackSmall", "defend", "charge" })
    else
        -- ── 安全兜底：步骤/拍组合不匹配时清除输入封锁 ──
        -- 防止 inputBlocked 被设置但无气泡显示（onDismiss 永远不会被调用）
        print("[Tutorial] _TriggerBeatApproachStop: no match for step="
            .. tostring(step) .. " beat=" .. tostring(beat) .. ", clearing inputBlocked")
        if state_.inputBlocked then
            state_.inputBlocked = false
            RhythmEngineV2.SetTutorialInputBlock(false)
        end
    end
end

--- 暂停战斗并显示气泡
---@param dialogue table { speaker:string, text:string }
---@param onDismiss function|nil
---@param expectedAction string|nil 首选行动键
---@param allowedActions string[]|nil 所有允许关闭气泡的行动
function TutorialController._PauseAndBubble(dialogue, onDismiss, expectedAction, allowedActions)
    if not state_.bubbleParent then
        print("[Tutorial] WARNING: bubbleParent is nil, skipping bubble but calling onDismiss")
        if onDismiss then onDismiss() end
        return
    end

    -- 封锁输入 + 清除预输入缓冲（兜底：如果不是从 Update 触发也能封锁）
    if not state_.inputBlocked then
        state_.inputBlocked = true
        RhythmEngineV2.SetTutorialInputBlock(true)
    end
    RhythmEngineV2.Pause()
    AudioManager.PauseBGMOnly()
    state_.paused = true
    state_.expectedAction = expectedAction
    state_.allowedActions = allowedActions

    -- 通知 UI 启用教程相关技能按钮（手机端点击用）
    if state_.onPauseUI then
        state_.onPauseUI(true, allowedActions)
    end

    -- 播放语音（如果有），根据 voiceMode 决定排队还是打断
    if dialogue.voice then
        if dialogue.voiceMode == "queue" then
            AudioManager.QueueVoice(dialogue.voice, 0.9)
        else
            -- "interrupt" 或未指定 → 打断当前语音
            AudioManager.PlayVoice(dialogue.voice, 0.9)
        end
    end

    SpeechBubble.Show(state_.bubbleParent, {
        speaker = dialogue.speaker,
        text = dialogue.text,
        zIndex = 180,
        onDismiss = function()
            -- 通知 UI 禁用技能按钮（恢复正常状态）
            if state_.onPauseUI then
                state_.onPauseUI(false, nil)
            end

            -- 解除输入封锁（必须在 Resume 之前，避免 Resume 后立即处理缓冲输入）
            state_.inputBlocked = false
            RhythmEngineV2.SetTutorialInputBlock(false)
            RhythmEngineV2.Resume()
            AudioManager.ResumeBGMOnly()
            state_.paused = false
            state_.expectedAction = nil
            state_.allowedActions = nil

            if onDismiss then onDismiss() end
        end,
    })
end

--- 不暂停的气泡（encourage/attack/kill/V12容错等）
--- 显示气泡 + 播语音，不暂停BGM/节奏引擎，语音结束后自动关闭气泡
---@param dialogue table { speaker:string, text:string, voice:string?, voiceMode:string? }
---@param onDismiss function|nil
function TutorialController._ShowBubbleNoPause(dialogue, onDismiss)
    if not state_.bubbleParent then
        if onDismiss then onDismiss() end
        return
    end

    -- 关闭已有气泡
    if SpeechBubble.IsActive() then
        SpeechBubble.Dismiss(true)
    end

    -- 播放语音
    if dialogue.voice then
        if dialogue.voiceMode == "queue" then
            AudioManager.QueueVoice(dialogue.voice, 0.9)
        else
            AudioManager.PlayVoice(dialogue.voice, 0.9)
        end
    end

    -- 标记：有非暂停气泡在显示，Update 中检测语音结束后自动关闭
    state_.noPauseBubbleActive = true
    state_.noPauseBubbleOnDismiss = onDismiss

    SpeechBubble.Show(state_.bubbleParent, {
        speaker = dialogue.speaker,
        text = dialogue.text,
        zIndex = 180,
        autoDismiss = true,  -- 不显示"点击继续"，不响应点击关闭
        onDismiss = function()
            state_.noPauseBubbleActive = false
            state_.noPauseBubbleOnDismiss = nil
            if onDismiss then onDismiss() end
        end,
    })
end

return TutorialController

