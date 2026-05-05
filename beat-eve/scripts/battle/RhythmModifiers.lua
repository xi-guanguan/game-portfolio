-- ============================================================================
-- RhythmModifiers - 节拍/判定窗口修正子模块
-- 从 SkillInstrumentEngine 提取，纯计算函数，无副作用
-- 通过 init(helpers) 接收辅助函数注入，不直接 require 主模块
-- ============================================================================

local GameRun = require("core.GameRun")

local M = {}

-- 注入的辅助函数（由 SkillInstrumentEngine.init 设置）
local hasSkill, skillStack, hasRelic, skillParam, relicParam

--- 初始化：接收主模块的辅助函数
---@param helpers table { hasSkill, skillStack, hasRelic, skillParam, relicParam }
function M.init(helpers)
    hasSkill    = helpers.hasSkill
    skillStack  = helpers.skillStack
    hasRelic    = helpers.hasRelic
    skillParam  = helpers.skillParam
    relicParam  = helpers.relicParam
end

-- ============================================================================
-- 节拍器 / 判定窗口修正
-- ============================================================================

--- 获取 BPM 修正系数
---@return number multiplier (小于1=变慢)
function M.GetBPMMultiplier()
    return 1.0
end

--- 获取判定窗口修正
---@return number multiplier (大于1=更宽, 小于1=更窄)
function M.GetHitWindowMultiplier()
    local mult = 1.0

    -- 加速拍: +N%/层 (v2.1: 10%→8%)
    if hasSkill("quick_beat") then
        local perStack = skillParam("quick_beat", "windowPerStack") or 0.08
        mult = mult + skillStack("quick_beat") * perStack
    end

    -- 指挥棒: -N%
    if hasRelic("baton") then
        local reduction = relicParam("baton", "windowPenalty") or 0.20
        mult = mult * (1.0 - reduction)
    end

    -- 管风琴: -N% (v2.1 新增)
    if GameRun.IsPipeOrganActive() then
        local reduction = relicParam("pipe_organ", "windowPenalty") or 0.15
        mult = mult * (1.0 - reduction)
    end

    return mult
end

--- 获取 PERFECT 判定窗口比例
---@return number ratio (0.3 = 窗口30%范围内)
function M.GetPerfectWindowRatio()
    return 0.3
end

--- 是否应该展示 PERFECT 相关视觉效果
---@return boolean
function M.ShouldShowPerfectEffects()
    return true
end

-- ============================================================================
-- V2 固定判定窗口（RhythmEngineV2 专用）
-- ============================================================================

--- 获取 V2 固定判定窗口（秒），已应用乐器修正
--- 节拍器: 窗口 ×1.30（不叠加）
--- 加速拍: 窗口 ×1.10（不叠加）
--- 指挥棒/管风琴: 窗口缩小惩罚仍然生效
---@return number hitHalf 半窗口(秒)
---@return number perfectHalf 半窗口(秒)
---@return boolean allPerfect 是否所有 HIT 判为 PERFECT
function M.GetV2Windows()
    local BASE_HIT = 0.120       -- ±120ms
    local BASE_PERFECT = 0.050   -- ±50ms

    local hitHalf = BASE_HIT
    local perfectHalf = BASE_PERFECT
    local allPerfect = false

    -- 节拍器: 窗口整体 ×1.30（不叠加，只看有没有）
    if hasRelic("metronome") then
        local bonus = relicParam("metronome", "windowBonus") or 0.30
        hitHalf = hitHalf * (1.0 + bonus)
        perfectHalf = perfectHalf * (1.0 + bonus)
    end

    -- 加速拍: 窗口整体 ×1.10（不叠加，只看有没有）
    if hasSkill("quick_beat") then
        hitHalf = hitHalf * 1.10
        perfectHalf = perfectHalf * 1.10
    end

    -- 指挥棒: 窗口缩小惩罚
    if hasRelic("baton") then
        local reduction = relicParam("baton", "windowPenalty") or 0.20
        hitHalf = hitHalf * (1.0 - reduction)
        perfectHalf = perfectHalf * (1.0 - reduction)
    end

    -- 管风琴: 窗口缩小惩罚
    if GameRun.IsPipeOrganActive() then
        local reduction = relicParam("pipe_organ", "windowPenalty") or 0.15
        hitHalf = hitHalf * (1.0 - reduction)
        perfectHalf = perfectHalf * (1.0 - reduction)
    end

    return hitHalf, perfectHalf, allPerfect
end

return M
