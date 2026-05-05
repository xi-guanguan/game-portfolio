-- ============================================================================
-- AudioManager - 音频管理单例
-- scaffold-2d 项目需要创建最小 Scene 作为 SoundSource 载体
-- ============================================================================

local Effects = require("urhox-libs.Effects.Effects")

local AudioManager = {}

---@type Scene|nil
local scene_ = nil
---@type table|nil
local bgmHandle_ = nil
local paused_ = false
local sfxPathToName_ = nil              -- path→name 反查缓存（延迟构建）
local sfxGainOverrides_ = {}            -- { [sfxName] = gain } 开发者覆盖音量

-- ============================================================================
-- BGM 视觉时钟 — PLL (锁相环) 解耦架构
--   视觉时钟独立于音频引擎运行，每帧 dt 匀速推进，天然无回弹。
--   通过速率微调(±几%)柔性追踪音频时钟，漂移过大时硬重置。
--   为未来中心判定条（节奏地牢风格）铺路。
-- ============================================================================
local smoothBgm_ = {
    rawTime     = 0,    -- 上次音频引擎返回的原始值
    smoothTime  = 0,    -- 视觉时钟输出值（独立于音频，dt 驱动）
    lastOutput  = 0,    -- 上次 GetBGMTime() 返回值（最终单调性兜底）
    drift       = 0,    -- smoothTime - rawTime（正=视觉超前，负=视觉落后）
    active      = false, -- 是否激活
}

-- dt 封顶：限制单帧推进量，防止触摸事件导致的帧尖峰过度推进
local MAX_EXTRAP_DT = 0.040  -- 40ms ≈ 25fps 下限
-- 漂移修正增益：drift × GAIN = 速率偏移量。值越大追踪越快，但越容易可感知
local DRIFT_GAIN = 3.0       -- 10ms漂移→3%速率调整，约0.3s内收敛
-- 硬重置阈值：超过此值直接跳转（seek/暂停恢复/循环）
local HARD_RESET_THRESHOLD = 0.15  -- 150ms

-- 音频偏移校准（秒），补偿设备音频延迟。正值=音频比画面延迟
local audioOffset_ = 0

-- ============================================================================
-- WASM 安全访问：检测已释放的 C++ 对象
-- WASM 中引擎释放 C++ 对象后，Lua userdata 不会变 nil，
-- 但访问其属性会触发 "memory access out of bounds" 崩溃。
-- 用 pcall 尝试读取属性来验证对象是否仍然有效。
-- ============================================================================

--- 安全获取 bgmHandle_.source，如果底层 C++ 对象已释放则返回 nil 并清理句柄
---@return SoundSource|nil
local function safeSource()
    if not bgmHandle_ or not bgmHandle_.source then return nil end
    local ok, _ = pcall(function() return bgmHandle_.source.gain end)
    if not ok then
        -- source 底层已释放，清理 Lua 侧引用防止后续帧反复崩溃
        print("[AudioManager] WARNING: BGM source invalidated (native object freed), cleaning up")
        bgmHandle_ = nil
        smoothBgm_.rawTime = 0
        smoothBgm_.smoothTime = 0
        smoothBgm_.lastOutput = 0
        smoothBgm_.drift = 0
        smoothBgm_.active = false
        return nil
    end
    return bgmHandle_.source
end

-- ============================================================================
-- 全局音量系统 (主音量 × 分类音量)
-- ============================================================================
local volumes_ = {
    master = 0.8,   -- 主音量
    music  = 0.7,   -- 音乐音量
    sfx    = 1.0,   -- 音效音量 (默认满, 由各调用点的gain控制细节)
}

--- 获取音量设置
---@return table { master, music, sfx }
function AudioManager.GetVolumes()
    return { master = volumes_.master, music = volumes_.music, sfx = volumes_.sfx }
end

--- 设置主音量 (0~1)
function AudioManager.SetMasterVolume(v)
    volumes_.master = math.max(0, math.min(1, v))
    -- 立即更新正在播放的 BGM
    local src = safeSource()
    if src then
        local base = bgmHandle_.baseGain_ or 0.5
        src.gain = base * volumes_.master * volumes_.music
    end
end

--- 设置音乐音量 (0~1)
function AudioManager.SetMusicVolume(v)
    volumes_.music = math.max(0, math.min(1, v))
    -- 立即更新正在播放的 BGM
    local src = safeSource()
    if src then
        local base = bgmHandle_.baseGain_ or 0.5
        src.gain = base * volumes_.master * volumes_.music
    end
end

--- 设置音效音量 (0~1)
function AudioManager.SetSFXVolume(v)
    volumes_.sfx = math.max(0, math.min(1, v))
end

--- 设置单个音效的覆盖音量（DebugPanel 调用，实时生效）
---@param sfxName string SFX 名称（如 "HEAL", "DAMAGE_TAKEN"）
---@param gain number 0~2（0%~200%，>1 为放大音量）
function AudioManager.SetSFXGainOverride(sfxName, gain)
    sfxGainOverrides_[sfxName] = gain
end

-- ============================================================================
-- 音效资源表 (统一管理路径，避免硬编码字符串)
-- ============================================================================
AudioManager.SFX = {
    -- UI 交互
    UI_CLICK        = "Sounds/ui_click.ogg",
    UI_HOVER        = "audio/sfx/button_hover.ogg",
    -- 战斗行动
    CHARGE_UP       = "audio/sfx/charge_up.ogg",
    ATTACK_SMALL    = "audio/sfx/attack_small.ogg",
    ATTACK_BIG      = "audio/sfx/attack_big.ogg",
    DEFEND_BLOCK    = "audio/sfx/defend_block.ogg",
    COUNTER_HIT     = "audio/sfx/counter_hit.ogg",
    DAMAGE_TAKEN    = "audio/sfx/damage_taken.ogg",
    CHARGE_BREAK    = "audio/sfx/charge_break.ogg",
    -- 节拍
    HIT_DRUM        = "audio/sfx/beat_hit_light.ogg",
    PERFECT_HIT     = "audio/sfx/beat_perfect_light.ogg",
    MISS            = "Sounds/miss.ogg",
    COMBO_COMPLETE  = "audio/sfx/combo_complete.ogg",
    PIANO_CHOICE    = "audio/sfx/piano_choice_confirm.ogg",
    -- 阶段
    ENEMY_INTENT    = "audio/sfx/enemy_intent.ogg",
    PHASE_TRANSITION = "audio/sfx/phase_transition.ogg",
    ROUND_START     = "audio/sfx/round_start.ogg",
    SCENE_CONFIRM   = "audio/sfx/scene_confirm.ogg",
    -- 倒计时 (Ready-Steady-Go)
    COUNTDOWN_READY  = "audio/sfx/countdown_ready.ogg",
    COUNTDOWN_STEADY = "audio/sfx/countdown_steady.ogg",
    COUNTDOWN_GO     = "audio/sfx/countdown_go.ogg",
    -- 过渡
    SCREEN_WHOOSH   = "audio/sfx/screen_whoosh.ogg",
    -- 结果
    VICTORY         = "audio/sfx/victory.ogg",
    DEFEAT          = "Sounds/defeat.ogg",
    HEAL            = "audio/sfx/heal_sound.ogg",
    NODE_UNLOCK     = "Sounds/node_unlock.ogg",
    -- C7: 技艺/乐器触发音效
    SKILL_TRIGGER   = "audio/sfx/skill_trigger.ogg",
    SKILL_ACQUIRE   = "audio/sfx/skill_acquire.ogg",
    INSTRUMENT_EQUIP = "audio/sfx/instrument_equip.ogg",
    PERFECT_JUDGE   = "audio/sfx/perfect_judge.ogg",
    COUNTER_REFLECT = "audio/sfx/counter_reflect.ogg",
    LEGENDARY_SHINE = "audio/sfx/legendary_shine.ogg",
    EXECUTION_HURT  = "audio/sfx/execution_hurt.ogg",
}

--- 背景音乐路径表
AudioManager.BGM = {
    BATTLE = "Music/battle_bgm.ogg",
    TITLE  = "audio/标题.ogg",
    MAP    = "Music/map_bgm.ogg",
    -- 备用 BGM
    LIFE        = "audio/LIFE - Neuro-sama.ogg",
    BOOM        = "audio/BOOM - Evil Neuro.ogg",
    BATTLE_8BIT = "audio/一层精英1.ogg",  -- 原名"战斗音乐电8bit"，实为同一首
    -- 校赛一层 BGM（新）
    NORMAL_1    = "audio/小怪1.ogg",
    NORMAL_2    = "audio/小怪备用.ogg",
    NORMAL_3    = "audio/一层小怪3.ogg",
    ELITE_1     = "audio/一层精英1.ogg",
    ELITE_2     = "audio/Elite Battle 2.ogg",
    BOSS_1      = "audio/一层boss.ogg",
}

-- ============================================================================
-- 战斗 BGM 随机抽取系统
-- 小怪: 3首随机抽1首，相邻两场不重复
-- 精英: 2首随机抽1首，相邻两场不重复
-- Boss: 固定使用 BOSS_1
-- ============================================================================
-- audioOffset = beatmap第一拍时间 - 工具实测节拍延迟（正值=谱面偏晚需提前，负值=谱面偏早需延后）
local battleBGMPools_ = {
    normal = {
        { bgm = "audio/小怪1.ogg",     beatMap = "BeatMaps/normal1.json",  audioOffset = 0.07  },  -- 0.60-0.53
        { bgm = "audio/小怪备用.ogg",   beatMap = "BeatMaps/normal2.json",  audioOffset = 0     },  -- 0.59-0.59
        { bgm = "audio/一层小怪3.ogg", beatMap = "BeatMaps/normal3.json",  audioOffset = 0.01  },  -- 0.55-0.54
    },
    elite = {
        { bgm = "audio/一层精英1.ogg", beatMap = "BeatMaps/elite1.json",   audioOffset = -0.02 },  -- 0.56-0.58
        { bgm = "audio/Elite Battle 2.ogg", beatMap = "BeatMaps/elite2.json", audioOffset = 0.04  },  -- 0.60-0.56
    },
    boss = {
        { bgm = "audio/一层boss.ogg",  beatMap = "BeatMaps/boss1.json",    audioOffset = 0.05  },  -- 0.41-0.36
    },
    tutorial = {
        { bgm = "audio/小怪备用.ogg",  beatMap = "BeatMaps/tutorial.json", audioOffset = 0     },  -- 同小怪备用
    },
}
local lastBattleBGM_ = { normal = nil, elite = nil }  -- 记录上次使用的索引

--- 获取战斗 BGM 和 BeatMap（自动去重相邻场次）
---@param tier string "normal"|"elite"|"boss"
---@return string bgmPath, string beatMapPath, number audioOffset
function AudioManager.GetBattleBGM(tier)
    local pool = battleBGMPools_[tier]
    if not pool or #pool == 0 then
        -- fallback
        return AudioManager.BGM.BOOM, "BeatMaps/BOOM.json", 0
    end

    if #pool == 1 then
        return pool[1].bgm, pool[1].beatMap, pool[1].audioOffset or 0
    end

    -- 从池中排除上次使用的索引，随机选一个
    local lastIdx = lastBattleBGM_[tier]
    local candidates = {}
    for i, entry in ipairs(pool) do
        if i ~= lastIdx then
            table.insert(candidates, i)
        end
    end

    local pick = candidates[math.random(1, #candidates)]
    lastBattleBGM_[tier] = pick
    local entry = pool[pick]
    print("[AudioManager] BattleBGM tier=" .. tier .. " pick=" .. pick .. " bgm=" .. entry.bgm
        .. " audioOffset=" .. (entry.audioOffset or 0) .. "s")
    return entry.bgm, entry.beatMap, entry.audioOffset or 0
end

--- 新 BGM 音量倍率（外部生成的 BGM 音量偏大，需要降低）
AudioManager.NEW_BGM_GAIN = 0.65

--- 初始化（创建最小 Scene 用于音频）
function AudioManager.Init()
    scene_ = Scene()
    scene_:CreateComponent("Octree")

    -- 尝试立即加载覆盖（DataOverride 可能尚未加载完成）
    AudioManager.ApplyOverrides()

    print("[AudioManager] Initialized with " .. 0 .. " SFX entries")
end

--- 从 DataOverride 加载音量覆盖值（可多次调用，幂等）
--- DataOverride 异步加载完成后应再调用一次
function AudioManager.ApplyOverrides()
    local ok, DataOverride = pcall(require, "core.DataOverride")
    if not (ok and DataOverride and DataOverride.IsLoaded and DataOverride.IsLoaded()) then
        return
    end
    local audioOv = DataOverride.GetOverrides("audio")
    if audioOv then
        if audioOv.master then volumes_.master = audioOv.master end
        if audioOv.music then volumes_.music = audioOv.music end
        if audioOv.sfx then volumes_.sfx = audioOv.sfx end
    end
    -- 加载每个音效的独立覆盖音量
    local sfxOv = DataOverride.GetOverrides("audioSfx")
    if sfxOv then
        for name, val in pairs(sfxOv) do
            if type(val) == "table" and val.gain then
                sfxGainOverrides_[name] = val.gain
            end
        end
    end
    if next(sfxGainOverrides_) then
        local count = 0
        for _ in pairs(sfxGainOverrides_) do count = count + 1 end
        print("[AudioManager] Applied " .. count .. " SFX gain overrides")
    end
end

--- 播放背景音乐（循环，应用全局音量）
---@param path string 音乐文件路径
---@param gain number|nil 基础音量(0-1)，默认0.5
function AudioManager.PlayBGM(path, gain)
    if not scene_ then return end
    AudioManager.StopBGM()
    local baseGain = gain or 0.5
    local finalGain = baseGain * volumes_.master * volumes_.music
    bgmHandle_ = Effects.PlaySoundLooped(scene_, path, {
        gain = finalGain,
        soundType = SOUND_MUSIC,
    })
    if bgmHandle_ then
        bgmHandle_.baseGain_ = baseGain  -- 保存基础音量用于后续调节
        print("[AudioManager] BGM playing: " .. path .. " gain=" .. string.format("%.2f", finalGain))
    else
        print("[AudioManager] BGM failed to load: " .. path)
    end
end

--- 停止背景音乐
function AudioManager.StopBGM()
    -- 如果 Music 类型被暂停，先恢复它，让引擎从 paused list 中移除所有 Music SoundSource。
    -- 否则 Stop() 释放 C++ 对象后，paused list 中残留悬空指针，
    -- 后续 ResumeSoundType("Music") 会访问已释放对象导致 WASM 崩溃。
    if paused_ then
        pcall(function() audio:ResumeSoundType("Music") end)
    end
    if bgmHandle_ then
        pcall(function() bgmHandle_:Stop() end)
        bgmHandle_ = nil
    end
    smoothBgm_.rawTime = 0
    smoothBgm_.smoothTime = 0
    smoothBgm_.lastOutput = 0
    smoothBgm_.drift = 0
    smoothBgm_.active = false
    -- 清零每首歌的音频偏移，避免影响下一首
    audioOffset_ = 0
end

--- 根据音效路径反查 SFX 名称（用于读取覆盖音量）
---@param path string
---@return string|nil
local function GetSFXNameByPath(path)
    if not sfxPathToName_ then
        sfxPathToName_ = {}
        for name, p in pairs(AudioManager.SFX) do
            sfxPathToName_[p] = name
        end
    end
    return sfxPathToName_[path]
end

--- 播放一次性音效（应用全局音量 + 开发者覆盖音量）
---@param path string 音效文件路径
---@param gain number|nil 基础音量(0-1)，默认0.8
function AudioManager.PlaySFX(path, gain)
    if not scene_ then return end
    local baseGain = gain or 0.8

    -- 如果有开发者覆盖音量，使用覆盖值替代调用点的 gain
    local sfxName = GetSFXNameByPath(path)
    if sfxName and sfxGainOverrides_[sfxName] then
        baseGain = sfxGainOverrides_[sfxName]
    end

    local finalGain = baseGain * volumes_.master * volumes_.sfx
    Effects.PlaySound(scene_, path, {
        gain = finalGain,
        autoRemove = true,
    })
end

-- ── 语音播放系统（教学专用，支持打断/排队两种模式） ──

---@type table|nil 当前语音 handle（Effects.PlaySound 返回的句柄）
local currentVoiceHandle_ = nil
---@type table[] 语音排队队列 { path, gain }
local voiceQueue_ = {}

--- 内部：检测当前语音是否仍在播放
local function isVoicePlaying()
    if not currentVoiceHandle_ then return false end
    local ok, playing = pcall(function()
        return currentVoiceHandle_.source and currentVoiceHandle_.source.playing
    end)
    if ok and playing then return true end
    -- source 已被回收或属性不可访问 → 视为已结束
    currentVoiceHandle_ = nil
    return false
end

--- 内部：立即播放一条语音（不检查队列/前一条）
local function playVoiceInternal(path, gain)
    if not scene_ then return end
    local baseGain = gain or 0.9
    local finalGain = baseGain * volumes_.master * volumes_.sfx
    currentVoiceHandle_ = Effects.PlaySound(scene_, path, {
        gain = finalGain,
        autoRemove = true,
    })
end

--- 播放语音（打断模式：立即停掉上一条，清空队列，播放新的）
---@param path string 语音文件路径
---@param gain number|nil 基础音量(0-1)，默认0.9
function AudioManager.PlayVoice(path, gain)
    voiceQueue_ = {}  -- 打断时清空排队
    AudioManager.StopVoice()
    playVoiceInternal(path, gain)
end

--- 排队播放语音（排队模式：如果有语音在播，排到后面等；没有则立即播）
---@param path string 语音文件路径
---@param gain number|nil 基础音量(0-1)，默认0.9
function AudioManager.QueueVoice(path, gain)
    if isVoicePlaying() then
        table.insert(voiceQueue_, { path = path, gain = gain or 0.9 })
        print("[AudioManager] Voice queued: " .. tostring(path))
    else
        playVoiceInternal(path, gain)
    end
end

--- 语音队列推进（需要在某个 Update 中每帧调用）
function AudioManager.UpdateVoiceQueue()
    if #voiceQueue_ == 0 then return end
    if not isVoicePlaying() then
        local next = table.remove(voiceQueue_, 1)
        print("[AudioManager] Voice dequeue: " .. tostring(next.path))
        playVoiceInternal(next.path, next.gain)
    end
end

--- 检测当前是否有语音在播放
---@return boolean
function AudioManager.IsVoicePlaying()
    return isVoicePlaying()
end

--- 停止当前正在播放的语音（并清空队列）
function AudioManager.StopVoice()
    voiceQueue_ = {}
    if currentVoiceHandle_ then
        local ok, err = pcall(function()
            currentVoiceHandle_:Stop()
        end)
        if not ok then
            print("[AudioManager] StopVoice warning: " .. tostring(err))
        end
        currentVoiceHandle_ = nil
    end
end

--- 获取音频文件时长（秒）
---@param path string 音频文件路径
---@return number duration 时长（秒），加载失败返回 0
function AudioManager.GetSoundDuration(path)
    local ok, sound = pcall(function()
        return cache:GetResource("Sound", path)
    end)
    if ok and sound then
        return sound.length
    end
    print("[AudioManager] GetSoundDuration: failed to load " .. tostring(path))
    return 0
end

--- 暂停所有音频
function AudioManager.Pause()
    if not paused_ then
        -- 没暂停过，全部暂停
        paused_ = true
        audio:PauseSoundType("Music")
        audio:PauseSoundType("Effect")
    else
        -- 已处于暂停状态（可能只暂停了 BGM），确保 Effect 也被暂停
        audio:PauseSoundType("Effect")
    end
end

--- 恢复所有音频
function AudioManager.Resume()
    if not paused_ then return end
    paused_ = false
    pcall(function() audio:ResumeSoundType("Music") end)
    pcall(function() audio:ResumeSoundType("Effect") end)
    -- 恢复后重新对齐视觉时钟，漂移清零
    local src = safeSource()
    if src then
        local raw = src.timePosition or 0
        smoothBgm_.rawTime = raw
        smoothBgm_.smoothTime = raw
        smoothBgm_.lastOutput = raw
        smoothBgm_.drift = 0
    end
end

--- 只暂停背景音乐（保留音效可播放，用于开发者面板试听）
function AudioManager.PauseBGMOnly()
    if paused_ then return end
    paused_ = true
    audio:PauseSoundType("Music")
end

--- 恢复背景音乐
function AudioManager.ResumeBGMOnly()
    if not paused_ then return end
    paused_ = false
    pcall(function() audio:ResumeSoundType("Music") end)
    -- 恢复后重新对齐视觉时钟，漂移清零
    local src = safeSource()
    if src then
        local raw = src.timePosition or 0
        smoothBgm_.rawTime = raw
        smoothBgm_.smoothTime = raw
        smoothBgm_.lastOutput = raw
        smoothBgm_.drift = 0
    end
end

--- 是否暂停中
---@return boolean
function AudioManager.IsPaused()
    return paused_
end

--- 每帧更新平滑 BGM 时间（在 HandleUpdate 中调用）
--- PLL 解耦时钟：视觉时钟独立于音频引擎，dt 驱动匀速推进
---   - 每帧：smoothTime += dt × rate（rate 根据漂移微调，永远 > 0）
---   - 音频更新时：计算漂移，调整 rate（±几%），天然无回弹
---   - 大漂移（>150ms）：硬重置（seek/暂停恢复/循环）
---   - dt 封顶 40ms：限制帧尖峰
---@param dt number 帧间隔
function AudioManager.UpdateSmooth(dt)
    if paused_ then return end
    local src = safeSource()
    if not src then return end

    -- 1. 视觉时钟推进（速率根据漂移微调，但始终 > 0，永不回退）
    if smoothBgm_.active then
        local cappedDt = math.min(dt, MAX_EXTRAP_DT)
        -- rate = 1.0 ± 漂移修正：超前则减速，落后则加速
        local rate = 1.0 - smoothBgm_.drift * DRIFT_GAIN
        rate = math.max(0.5, math.min(1.5, rate))  -- 钳位 [0.5x, 1.5x]
        smoothBgm_.smoothTime = smoothBgm_.smoothTime + cappedDt * rate
    end

    -- 2. 读取音频时钟，更新漂移
    local raw = src.timePosition or 0
    if raw ~= smoothBgm_.rawTime then
        smoothBgm_.rawTime = raw

        if not smoothBgm_.active then
            -- 首次激活，直接对齐
            smoothBgm_.smoothTime = raw
            smoothBgm_.drift = 0
            smoothBgm_.active = true
        else
            smoothBgm_.drift = smoothBgm_.smoothTime - raw

            if smoothBgm_.drift > HARD_RESET_THRESHOLD
            or smoothBgm_.drift < -HARD_RESET_THRESHOLD then
                -- 大漂移：seek / 暂停恢复 / 循环，硬重置
                smoothBgm_.smoothTime = raw
                smoothBgm_.lastOutput = raw
                smoothBgm_.drift = 0
            end
            -- 小漂移：不做位置跳转，靠下一帧的 rate 调整自然收敛
        end
    end
end

--- 获取 BGM 当前播放时间（PLL 视觉时钟 + 音频偏移，用于视觉和判定）
--- 最终输出层单调性兜底 — 返回值绝不小于上次返回值
---@return number 秒
function AudioManager.GetBGMTime()
    local t
    if smoothBgm_.active then
        t = smoothBgm_.smoothTime
    else
        local src = safeSource()
        t = src and (src.timePosition or 0) or 0
    end
    -- 叠加音频偏移（补偿设备延迟）
    t = t + audioOffset_
    -- 单调性守卫：输出绝不回退
    if t < smoothBgm_.lastOutput then
        t = smoothBgm_.lastOutput
    end
    smoothBgm_.lastOutput = t
    return t
end

--- 获取 BGM 原始时间（未插值，含音频偏移，用于精确判定）
---@return number 秒
function AudioManager.GetBGMTimeRaw()
    local src = safeSource()
    if src then
        return (src.timePosition or 0) + audioOffset_
    end
    return 0
end

--- 跳转 BGM 到指定时间点（秒）
---@param timeSec number 目标时间（秒）
function AudioManager.SeekBGM(timeSec)
    local src = safeSource()
    if src then
        local t = math.max(0, timeSec)
        src.timePosition = t
        smoothBgm_.rawTime = t
        smoothBgm_.smoothTime = t
        smoothBgm_.lastOutput = t
        smoothBgm_.drift = 0
        print("[AudioManager] BGM seek to " .. string.format("%.2f", t) .. "s")
    end
end

--- 设置音频偏移（秒），补偿设备音频延迟
--- 正值=音频比画面延迟（如蓝牙耳机），负值=音频提前
---@param seconds number 偏移量(秒)
function AudioManager.SetAudioOffset(seconds)
    audioOffset_ = seconds or 0
    -- 重置单调性守卫，避免 offset 变化被误拦
    smoothBgm_.lastOutput = 0
    print("[AudioManager] Audio offset set to " .. string.format("%.0f", audioOffset_ * 1000) .. "ms")
end

--- 获取当前音频偏移（秒）
---@return number 秒
function AudioManager.GetAudioOffset()
    return audioOffset_
end

--- 获取技艺/乐器效果的自定义 SFX 路径
--- 优先读取 DataOverride 中的 sfxBindings 覆盖，否则返回默认 SKILL_TRIGGER
---@param effectId string 技艺/乐器 ID (如 "forte", "tuned_bass")
---@return string SFX 文件路径
function AudioManager.GetEffectSFX(effectId)
    local ok, DataOverride = pcall(require, "core.DataOverride")
    if ok and DataOverride and DataOverride.IsLoaded and DataOverride.IsLoaded() then
        local bindings = DataOverride.GetOverrides("sfxBindings")
        if bindings and bindings[effectId] and bindings[effectId] ~= "" then
            return bindings[effectId]
        end
    end
    return AudioManager.SFX.SKILL_TRIGGER
end

--- 获取所有可用 SFX 路径列表（用于 DebugPanel 选择器）
---@return table { { key = "SKILL_TRIGGER", path = "audio/sfx/skill_trigger.ogg" }, ... }
function AudioManager.GetSFXList()
    local list = {}
    for key, path in pairs(AudioManager.SFX) do
        table.insert(list, { key = key, path = path })
    end
    table.sort(list, function(a, b) return a.key < b.key end)
    return list
end

--- 清理
function AudioManager.Shutdown()
    AudioManager.StopBGM()
    if scene_ then
        scene_:Remove()
        scene_ = nil
    end
    paused_ = false
    print("[AudioManager] Shutdown")
end

return AudioManager

