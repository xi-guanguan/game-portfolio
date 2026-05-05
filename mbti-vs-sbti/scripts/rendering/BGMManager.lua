-- ============================================================================
-- BGMManager — 背景音乐管理模块
-- 循环播放 + 淡入淡出 + 波次分层轮换 + BOSS 战切换
-- 内部创建轻量 Scene 用于挂载 SoundSource（本游戏无 3D 场景）
-- ============================================================================

local M = {}

-- ── 常量 ──
local FADE_DURATION = 1.2   -- 淡入/淡出时间（秒）
local DEFAULT_GAIN  = 0.35  -- BGM 默认音量（不抢 SFX）
local masterGain_   = 1.0   -- 全局音量缩放（0~1，由设置面板控制）

-- ── BGM 曲目表 ──
local TRACKS = {
    menu     = "audio/music_1775991632443.ogg",    -- 主菜单 / 结算
    battle   = "audio/bgm_battle.ogg",             -- 战斗（中世纪管弦+战鼓+鲁特琴）
    battle2  = "audio/bgm_battle2.ogg",            -- 战斗变体2（木管主旋律）
    battle3  = "audio/bgm_battle3.ogg",            -- 战斗变体3（弦乐主旋律）
    boss     = "audio/bgm_boss.ogg",               -- BOSS 战（合唱+密集打击）
    intense1 = "audio/bgm_intense1.ogg",           -- 高紧张1（急促铜管）
    intense2 = "audio/bgm_intense2.ogg",           -- 高紧张2（混沌打击+弗里几亚）
}

-- ── 波次分层：不同波段可选的战斗曲目池 ──
local TIER_POOLS = {
    -- 波 1-9：只用原始战斗 BGM
    early   = { "battle" },
    -- 波 10-19：轮换三首战斗曲
    mid     = { "battle", "battle2", "battle3" },
    -- 波 20+：高紧张曲目
    late    = { "intense1", "intense2" },
}

-- ── 内部状态 ──
---@type table<string, Sound>
local sounds_      = {}
---@type Scene
local bgmScene_    = nil
---@type Node
local bgmNode_     = nil
---@type SoundSource
local bgmSource_   = nil

local currentTrack_ = nil   -- 当前播放的曲目名
local currentGain_  = 0     -- 当前逻辑音量（不含 masterGain_）
local targetGain_   = 0     -- 目标逻辑音量
local fadeSpeed_    = 0     -- 每秒逻辑音量变化速度
local pendingTrack_ = nil   -- 淡出后要切换的曲目
local pendingGain_  = 0     -- 切换后的目标音量

-- ── 轮换状态 ──
local currentWave_    = 1     -- 当前波次
local lastBattleIdx_  = {}    -- 每个 tier 上次播放的索引，避免连续重复
local preBossTrack_   = nil   -- 进 BOSS 前播放的曲目名（BOSS 结束后恢复）
local inBoss_         = false -- 是否在 BOSS 战中

-- ── 同步物理音量（统一出口，避免 masterGain_ 双重乘） ──
local function syncGain()
    if bgmSource_ then
        bgmSource_.gain = currentGain_ * masterGain_
    end
end

-- ============================================================================
-- 生命周期
-- ============================================================================

--- 预加载所有 BGM 资源
function M.preload()
    for name, path in pairs(TRACKS) do
        local snd = cache:GetResource("Sound", path)
        if snd then
            snd.looped = true
            sounds_[name] = snd
            print(string.format("[BGM] Loaded: %s → %s", name, path))
        else
            print(string.format("[BGM] WARN: Failed to load %s", path))
        end
    end
end

--- 初始化音频场景和节点
function M.init()
    if not bgmScene_ then
        bgmScene_ = Scene()
        bgmScene_:CreateComponent("Octree")
    end
    if bgmNode_ then
        bgmNode_:Remove()
    end
    bgmNode_ = bgmScene_:CreateChild("BGMNode")
    bgmSource_ = bgmNode_:CreateComponent("SoundSource")
    bgmSource_.soundType = "Music"
    bgmSource_.gain = 0
    currentTrack_ = nil
    currentGain_ = 0
    targetGain_ = 0
    fadeSpeed_ = 0
    pendingTrack_ = nil
    currentWave_ = 1
    lastBattleIdx_ = {}
    preBossTrack_ = nil
    inBoss_ = false
    print("[BGM] Initialized (internal audio scene)")
end

--- 每帧更新（处理淡入淡出 + 循环兜底 + masterGain_ 实时同步）
---@param dt number
function M.update(dt)
    if not bgmSource_ then return end

    -- ── 循环兜底：播完但有 track → 重新播放 ──
    if currentTrack_ and not bgmSource_:IsPlaying() and fadeSpeed_ == 0 and not pendingTrack_ then
        local snd = sounds_[currentTrack_]
        if snd then
            snd.looped = true
            bgmSource_:Play(snd)
            currentGain_ = targetGain_
            syncGain()
            print(string.format("[BGM] Loop fallback: %s", currentTrack_))
        end
        return
    end

    -- 无需渐变 → 仅同步 masterGain_（滑块实时生效）
    if fadeSpeed_ == 0 then
        syncGain()
        return
    end

    -- 向目标音量插值（纯逻辑空间，不含 masterGain_）
    if fadeSpeed_ > 0 then
        currentGain_ = math.min(currentGain_ + fadeSpeed_ * dt, targetGain_)
        if currentGain_ >= targetGain_ then
            currentGain_ = targetGain_
            fadeSpeed_ = 0
        end
    else
        currentGain_ = math.max(currentGain_ + fadeSpeed_ * dt, targetGain_)
        if currentGain_ <= targetGain_ then
            currentGain_ = targetGain_
            fadeSpeed_ = 0
            -- 淡出完成 → 检查是否有待切换曲目
            if pendingTrack_ then
                M._playImmediate(pendingTrack_, 0)
                currentGain_ = 0
                targetGain_ = pendingGain_
                fadeSpeed_ = pendingGain_ / FADE_DURATION
                pendingTrack_ = nil
            elseif currentGain_ <= 0.001 then
                bgmSource_:Stop()
                currentTrack_ = nil
            end
        end
    end

    syncGain()
end

-- ============================================================================
-- 公共 API
-- ============================================================================

--- 播放指定曲目（带淡入，如需切换自动交叉淡化）
---@param trackName string 曲目名
---@param gain? number 目标音量（默认 DEFAULT_GAIN）
function M.play(trackName, gain)
    gain = gain or DEFAULT_GAIN
    if not sounds_[trackName] then
        print(string.format("[BGM] WARN: Unknown track '%s'", trackName))
        return
    end

    -- 已在播放同一曲目 → 无操作
    if currentTrack_ == trackName and bgmSource_ and bgmSource_:IsPlaying() then
        return
    end

    -- 当前有音乐在播放 → 交叉淡化（先淡出再淡入）
    if currentTrack_ and bgmSource_ and currentGain_ > 0.01 then
        pendingTrack_ = trackName
        pendingGain_ = gain
        targetGain_ = 0
        fadeSpeed_ = -(currentGain_ / FADE_DURATION)
        return
    end

    -- 无音乐或已静音 → 直接播放 + 淡入
    M._playImmediate(trackName, 0)
    currentGain_ = 0
    targetGain_ = gain
    fadeSpeed_ = gain / FADE_DURATION
end

--- 根据当前波次自动选择并播放战斗 BGM
---@param wave number 当前波次
function M.playBattle(wave)
    currentWave_ = wave or currentWave_
    inBoss_ = false
    local trackName = M._pickBattleTrack(currentWave_)
    M.play(trackName)
end

--- 播放 BOSS 战 BGM（记住之前的曲目以便恢复）
function M.playBoss()
    if inBoss_ then return end
    inBoss_ = true
    preBossTrack_ = currentTrack_
    M.play("boss")
end

--- BOSS 死亡后恢复战斗 BGM
function M.endBoss()
    if not inBoss_ then return end
    inBoss_ = false
    -- 恢复 BOSS 前的曲目，如果是战斗曲则继续；否则按当前波次选
    if preBossTrack_ and preBossTrack_ ~= "boss" and sounds_[preBossTrack_] then
        M.play(preBossTrack_)
    else
        M.playBattle(currentWave_)
    end
    preBossTrack_ = nil
end

--- 通知波次变化（用于在新波开始时决定是否换曲）
---@param wave number
function M.onWaveStart(wave)
    currentWave_ = wave
    -- 如果在 BOSS 战中不切换
    if inBoss_ then return end
    -- 跨越档位边界时换曲
    local oldTier = M._getTier(wave - 1)
    local newTier = M._getTier(wave)
    if oldTier ~= newTier then
        local trackName = M._pickBattleTrack(wave)
        M.play(trackName)
        print(string.format("[BGM] Tier change: %s → %s, playing %s", oldTier, newTier, trackName))
    end
end

--- 停止播放（带淡出）
function M.stop()
    if not bgmSource_ then return end
    if currentGain_ <= 0.001 then
        bgmSource_:Stop()
        currentTrack_ = nil
        return
    end
    pendingTrack_ = nil
    targetGain_ = 0
    fadeSpeed_ = -(currentGain_ / FADE_DURATION)
end

--- 重置（新游戏时调用）
function M.reset()
    if bgmSource_ then
        bgmSource_:Stop()
        bgmSource_.gain = 0
    end
    currentTrack_ = nil
    currentGain_ = 0
    targetGain_ = 0
    fadeSpeed_ = 0
    pendingTrack_ = nil
    currentWave_ = 1
    lastBattleIdx_ = {}
    preBossTrack_ = nil
    inBoss_ = false
end

--- 获取当前播放曲目名
---@return string|nil
function M.getCurrentTrack()
    return currentTrack_
end

--- 设置全局音量缩放（0~1）
---@param g number
function M.setMasterGain(g)
    masterGain_ = math.max(0, math.min(1, g))
    -- 立即同步到音频源（滑块拖动即时生效）
    syncGain()
end

--- 获取全局音量缩放
---@return number
function M.getMasterGain()
    return masterGain_
end

-- ============================================================================
-- 内部方法
-- ============================================================================

--- 获取波次对应的 tier 名称
---@param wave number
---@return string
function M._getTier(wave)
    if wave >= 20 then return "late"
    elseif wave >= 10 then return "mid"
    else return "early"
    end
end

--- 从波次对应 tier 的曲目池中选一首（避免连续重复）
---@param wave number
---@return string trackName
function M._pickBattleTrack(wave)
    local tier = M._getTier(wave)
    local pool = TIER_POOLS[tier]
    if #pool == 1 then return pool[1] end

    local lastIdx = lastBattleIdx_[tier] or 0
    local idx
    -- 避免连续重复
    repeat
        idx = math.random(1, #pool)
    until idx ~= lastIdx or #pool <= 1
    lastBattleIdx_[tier] = idx
    return pool[idx]
end

--- 立即播放（不淡入）
---@param trackName string
---@param gain number
function M._playImmediate(trackName, gain)
    if not bgmSource_ then return end
    local snd = sounds_[trackName]
    if not snd then return end
    snd.looped = true  -- 再次确保 looped 标志
    currentGain_ = gain
    bgmSource_.gain = gain * masterGain_
    bgmSource_:Play(snd)
    currentTrack_ = trackName
    print(string.format("[BGM] Playing: %s (gain=%.2f, master=%.2f)", trackName, gain, masterGain_))
end

return M
