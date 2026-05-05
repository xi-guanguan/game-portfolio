-- ============================================================================
-- SFXManager — 音效管理模块
-- 预加载 + 按事件播放
-- 内部创建轻量 Scene 用于挂载 SoundSource（本游戏无 3D 场景）
-- ============================================================================

local M = {}

--- 音效资源表（名称 → Sound 对象）
---@type table<string, Sound>
local sounds_ = {}

--- 全局音量缩放（0~1，由设置面板控制）
local masterGain_ = 1.0

--- 内部场景（仅供音频使用）
---@type Scene
local audioScene_ = nil

--- 音效节点（挂 SoundSource 用）
---@type Node
local sfxNode_ = nil

--- 音效文件映射（全部 12 个，来源: Kenney.nl CC0）
local SFX_FILES = {
    -- 战斗核心
    deploy           = "audio/sfx/sfx_deploy.ogg",         -- 部署兵种
    battle_hit       = "audio/sfx/battle_hit.ogg",          -- 战斗命中
    crystal_hit      = "audio/sfx/sfx_crystal_hit.ogg",     -- 水晶受击
    unit_death       = "audio/sfx/sfx_unit_death.ogg",      -- 单位阵亡
    boss_appear      = "audio/sfx/boss_appear.ogg",         -- BOSS出场钟声
    -- 成长 & 进度
    level_up         = "audio/sfx/sfx_level_up.ogg",        -- 人格升级
    direction_unlock = "audio/sfx/sfx_direction_unlock.ogg",-- 方向解锁
    wave_clear       = "audio/sfx/wave_clear.ogg",          -- 波次清完
    talent_pick      = "audio/sfx/talent_pick.ogg",         -- 天赋选取
    -- UI & 系统
    btn_click        = "audio/sfx/btn_click.ogg",           -- 按钮点击
    quiz_answer      = "audio/sfx/quiz_answer.ogg",         -- 答题选择
    game_over        = "audio/sfx/game_over.ogg",           -- 游戏结束
}

--- 预加载所有音效资源
function M.preload()
    for name, path in pairs(SFX_FILES) do
        local snd = cache:GetResource("Sound", path)
        if snd then
            snd.looped = false
            sounds_[name] = snd
            print(string.format("[SFX] Loaded: %s", path))
        else
            print(string.format("[SFX] WARN: Failed to load %s", path))
        end
    end
end

--- 初始化音频场景和节点
function M.init()
    if not audioScene_ then
        audioScene_ = Scene()
        audioScene_:CreateComponent("Octree")  -- Scene 需要 Octree
    end
    sfxNode_ = audioScene_:CreateChild("SFXNode")
    print("[SFX] Initialized (internal audio scene)")
end

--- 播放一个音效
---@param name string 音效名称（deploy/crystal_hit/unit_death/level_up/direction_unlock）
---@param gain? number 音量（0~1，默认 0.6）
function M.play(name, gain)
    local snd = sounds_[name]
    if not snd then return end
    if not sfxNode_ then return end

    -- 每次播放创建一个临时 SoundSource 并设置自动移除
    local source = sfxNode_:CreateComponent("SoundSource")
    source.soundType = "Effect"
    source.gain = (gain or 0.6) * masterGain_
    source.autoRemoveMode = REMOVE_COMPONENT
    source:Play(snd)
end

--- 设置全局音量缩放（0~1）
---@param g number
function M.setMasterGain(g)
    masterGain_ = math.max(0, math.min(1, g))
end

--- 获取全局音量缩放
---@return number
function M.getMasterGain()
    return masterGain_
end

--- 重置（新游戏时调用）
function M.reset()
    if sfxNode_ then
        sfxNode_:Remove()
        sfxNode_ = nil
    end
end

return M
