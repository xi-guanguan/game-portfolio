-- ============================================================================
-- S3 题库系统 (Quiz System)
-- 管理人格测试题，负责出题策略
-- ============================================================================

local CFG = require("data.config")

local M = {}

-- 内部状态
local usedIndices = {}        -- 本局已用题目索引
local dimRotation = 1         -- 维度轮转指针 (1-4)

--- 重置题库（新一局）
function M.reset()
    usedIndices = {}
    dimRotation = 1
    print("[Quiz] Reset, pool size = " .. #CFG.QUESTIONS)
end

--- 获取下一波的题目（返回 QUESTIONS_PER_WAVE 道题）
---@return table[] questions
function M.getWaveQuestions()
    local result = {}
    local questionsPerWave = CFG.GAME.QUESTIONS_PER_WAVE

    for i = 1, questionsPerWave do
        -- 当前轮转的维度
        local dimIndex = ((dimRotation - 1) % #CFG.DIMENSIONS) + 1
        local targetDim = CFG.DIMENSIONS[dimIndex]
        dimRotation = dimRotation + 1

        -- 在题库中找未用过的、属于该维度的题
        local q = M._pickQuestion(targetDim)
        if q then
            table.insert(result, q)
        else
            -- 维度题目用完了，随机找一个未用的
            q = M._pickQuestion(nil)
            if q then
                table.insert(result, q)
            end
        end
    end

    print("[Quiz] Generated " .. #result .. " questions for this wave")
    return result
end

--- 内部：从题库中挑一道题
---@param targetDim string|nil
---@return table|nil
function M._pickQuestion(targetDim)
    -- 收集候选
    local candidates = {}
    for idx, q in ipairs(CFG.QUESTIONS) do
        if not usedIndices[idx] then
            if targetDim == nil or q.dim == targetDim then
                table.insert(candidates, idx)
            end
        end
    end

    if #candidates == 0 then
        return nil
    end

    -- 随机选一个
    local pick = candidates[math.random(1, #candidates)]
    usedIndices[pick] = true

    local q = CFG.QUESTIONS[pick]
    -- 维度两侧
    local sides = CFG.DIMENSION_SIDES[q.dim]

    return {
        index = pick,
        dimension = q.dim,
        question = q.question,
        optionA = { text = q.textA, side = sides[1] },
        optionB = { text = q.textB, side = sides[2] },
    }
end

--- 获取题目池剩余数量
---@return number
function M.getRemainingCount()
    local used = 0
    for _ in pairs(usedIndices) do
        used = used + 1
    end
    return #CFG.QUESTIONS - used
end

-- ============================================================================
-- 序列化 / 反序列化（存档系统用）
-- ============================================================================

--- 序列化题库状态
---@return table
function M.serialize()
    -- usedIndices 是稀疏表 {[3]=true,[7]=true}，cjson 无法编码
    -- 转为纯数字数组 {3, 7}
    local indices = {}
    for idx, _ in pairs(usedIndices) do
        indices[#indices + 1] = idx
    end
    return {
        usedIndices = indices,
        dimRotation = dimRotation,
    }
end

--- 从存档恢复题库状态
---@param saved table|nil
function M.deserialize(saved)
    if not saved then
        M.reset()
        return
    end
    -- 数组转回稀疏表
    usedIndices = {}
    for _, idx in ipairs(saved.usedIndices or {}) do
        usedIndices[idx] = true
    end
    dimRotation = saved.dimRotation or 1
    local usedCount = 0
    for _ in pairs(usedIndices) do usedCount = usedCount + 1 end
    print(string.format("[Quiz] Deserialized: %d used, dimRotation=%d", usedCount, dimRotation))
end

return M
