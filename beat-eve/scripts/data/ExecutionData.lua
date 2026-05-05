-- ============================================================================
-- ExecutionData.lua — 斩杀机制数据（BGM结束时HP流失）
-- ============================================================================

local ExecutionData = {}

--- HP 流失比例（占最大HP的百分比）
ExecutionData.HpPenalty = {
    normal = 0.30,  -- 小怪: 30%
    elite  = 0.50,  -- 精英: 50%
    boss   = 1.00,  -- Boss: 100%（直接淘汰）
}

--- 斩杀演出对话
ExecutionData.DialogueLines = {
    "完蛋，这场比赛打太久了，我的节奏感大幅下降了",
}

return ExecutionData

