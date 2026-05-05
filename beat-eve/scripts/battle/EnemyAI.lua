-- ============================================================================
-- EnemyAI - 敌方AI决策 (v2)
-- 普通小怪: 70%音, 无鸣; 精英/Boss: 30%音/40%奏/30%静, 有鸣
-- 0蓄力时仅选音/静
-- ============================================================================

local SeedManager = require("core.SeedManager")
local EnemySIEngine = require("battle.EnemySIEngine")

local EnemyAI = {}

--- 决定敌方本回合行动
---@param enemyData table 敌人配置(含 aiWeights, chargeCap, canAttackBig)
---@param enemyCharge number 敌方当前蓄力层数
---@return string action
function EnemyAI.Decide(enemyData, enemyCharge)
    local weights = {}
    local cap = enemyData.chargeCap or 2

    -- 复制基础权重
    weights.charge = enemyData.aiWeights.charge or 30
    weights.attackSmall = enemyData.aiWeights.attackSmall or 25
    weights.attackBig = enemyData.aiWeights.attackBig or 0
    weights.defend = enemyData.aiWeights.defend or 25

    -- 规则: 普通怪不能用鸣
    if not enemyData.canAttackBig then
        weights.attackBig = 0
    end

    -- 规则: 0蓄力时不能攻击, 但可以蓄力或防御
    if enemyCharge == 0 then
        weights.attackSmall = 0
        weights.attackBig = 0
        -- 幽灵风格: 防御需要消耗1蓄力, 0蓄力时不能防御
        if EnemySIEngine.HasGhostStyle() then
            weights.defend = 0
            weights.charge = 100
        else
            weights.charge = 80
            weights.defend = math.max(weights.defend, 20)
        end
    end

    -- 规则: 蓄力不足鸣消耗时不能用鸣 (Flying V: 1, 默认: 2)
    local attackBigCost = EnemySIEngine.GetAttackBigCost()
    if enemyCharge < attackBigCost then
        weights.attackBig = 0
    end

    -- 规则: 蓄力已满时不再蓄力
    if enemyCharge >= cap then
        weights.charge = 0
        -- 使用专用的充能满权重（如 tier-0 音乐爱好者: 攻70/防30）
        if enemyData.aiWeightsChargeFull then
            weights.attackSmall = enemyData.aiWeightsChargeFull.attackSmall or 0
            weights.attackBig = enemyData.aiWeightsChargeFull.attackBig or 0
            weights.defend = enemyData.aiWeightsChargeFull.defend or 0
        end
    end

    -- 精英/Boss 蓄力够用时, 动态增加鸣的权重
    if enemyData.canAttackBig and enemyCharge >= attackBigCost then
        weights.attackBig = 25
        -- 蓄力满时更倾向攻击（仅无 aiWeightsChargeFull 时生效）
        if enemyCharge >= cap and not enemyData.aiWeightsChargeFull then
            weights.attackBig = 40
            weights.attackSmall = weights.attackSmall + 10
        end
    end

    -- 有蓄力时增加奏权重
    if enemyCharge >= 1 then
        weights.attackSmall = weights.attackSmall + 10
    end

    -- 加权随机选择
    local total = 0
    for _, w in pairs(weights) do
        total = total + w
    end

    if total <= 0 then
        return "charge"
    end

    local roll = SeedManager.Random("battle") * total
    local cumulative = 0

    for action, w in pairs(weights) do
        cumulative = cumulative + w
        if roll <= cumulative then
            return action
        end
    end

    return "charge"
end

return EnemyAI

