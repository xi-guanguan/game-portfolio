-- ============================================================================
-- S5 玩家战斗模块 (Player Combat)
-- 从 battlefield.lua 提取的玩家兵种常量、部署函数、调兵函数
-- ============================================================================

local CFG = require("data.config")
local NUM = require("systems.numerical")
local Personality = require("systems.personality")
local Talent = require("systems.talent")

local PC = {}

-- ============================================================================
-- 玩家角色战斗常量
-- ============================================================================

-- 角色攻击范围（逻辑像素）——与 GDD §6.1 对齐
PC.ROLE_ATTACK_RANGE = {
    assault = 30,   -- 近战
    tank    = 30,   -- 近战
    ranged  = 80,   -- 远程
    healer  = 60,   -- 治疗范围
    support = 50,   -- 光环范围
    special = 50,   -- 特殊范围
}

-- 追击范围倍率（GDD §6.3: assault 主动追击×3，tank 不追击）
PC.ROLE_DETECT_MULT = {
    assault = 3.0,   -- 大范围追击
    tank    = 1.2,   -- 极小追击范围，守卫型
    ranged  = 2.0,   -- 中等感知
    healer  = 1.5,   -- 低追击，跟在友军后
    support = 1.5,   -- 低追击
    special = 2.5,   -- 中高感知
}

-- ranged 风筝行为：敌人进入此距离后后退（攻击范围×0.4）
PC.RANGED_KITE_DIST = PC.ROLE_ATTACK_RANGE.ranged * 0.4   -- 32px
PC.RANGED_SAFE_DIST = PC.ROLE_ATTACK_RANGE.ranged * 0.6    -- 48px

-- healer 治疗效率倍率
PC.HEAL_EFFICIENCY = 0.7    -- DPS×0.5×HEAL_EFFICIENCY = 单次治疗量
PC.HEALER_LOW_DPS_MULT = 0.3  -- 无伤友军时低效攻击倍率

-- INFP HoT 持续治疗参数
PC.HOT_DURATION = 3.0       -- HoT 持续秒数
PC.HOT_TICK = 0.5           -- HoT tick 间隔

-- support 光环参数
PC.AURA_RANGE = PC.ROLE_ATTACK_RANGE.support  -- 光环半径 = 攻击范围
PC.ENFJ_ASPEED_BONUS = 0.2   -- ENFJ +20% 攻速（interval ×0.8）
PC.INFJ_SHIELD_COOLDOWN = 10.0  -- INFJ 护盾每 10s 刷新
PC.INFJ_SHIELD_MULT = 2.0      -- 护盾吸收量 = support.DPS × 2

-- ENTP 削弱 debuff
PC.ENTP_DEBUFF_DURATION = 3.0   -- 削弱持续 3s
PC.ENTP_DEBUFF_EXTRA_DMG = 0.3  -- 受伤 +30%

-- ISFP 隐身参数
PC.ISFP_STEALTH_COOLDOWN = 8.0  -- 每 8s 进入隐身
PC.ISFP_STEALTH_DURATION = 2.0  -- 隐身 2s
PC.ISFP_SNEAK_DMG_MULT = 2.0   -- 偷袭伤害 ×2

-- support 低效攻击倍率
PC.SUPPORT_LOW_DPS_MULT = 0.5

-- P1-C: 水晶光环回血（距水晶近的友方单位被动回复）
PC.CRYSTAL_HEAL_RADIUS = 60    -- 光环半径（逻辑像素）
PC.CRYSTAL_HEAL_RATE  = 0.02   -- 每秒回复 maxHP 的 2%

-- 游荡参数（无敌人时原地小范围随机移动）
PC.WANDER_RADIUS = 30          -- 游荡半径（逻辑像素）
PC.WANDER_SPEED_MULT = 0.15    -- 游荡速度倍率
PC.WANDER_PAUSE_MIN = 1.0      -- 到达游荡点后最少停顿秒数
PC.WANDER_PAUSE_MAX = 3.0      -- 到达游荡点后最长停顿秒数

-- ============================================================================
-- 创建单位模板（内部复用）
-- ============================================================================

--- 创建一个玩家兵种单位对象
---@param code string MBTI代码
---@param troopDef table 兵种定义
---@param level number 人格等级
---@param role string 角色定位
---@param dps number 计算后的DPS
---@param hp number 计算后的HP
---@param lx number 逻辑X
---@param ly number 逻辑Y
---@param sx number 屏幕X
---@param sy number 屏幕Y
---@param unitAngle number 部署角度（弧度）
---@param unitId number 单位ID
---@return table unit
local function createUnit(code, troopDef, level, role, dps, hp, lx, ly, sx, sy, unitAngle, unitId)
    return {
        id = unitId,
        type = code,
        name = troopDef.name,
        role = role,
        lx = lx, ly = ly,       -- 逻辑坐标（水晶原点）
        x = sx, y = sy,          -- 屏幕坐标（渲染直接使用）
        hp = hp,
        maxHp = hp,
        dps = dps,
        speed = troopDef.speed * 60,  -- 逻辑像素/秒
        attackRange = PC.ROLE_ATTACK_RANGE[role] or 30,
        alive = true,
        color = troopDef.color,
        level = level,
        state = "idle",          -- "idle" / "fighting" / "healing" / "deploying"
        target = nil,
        deployTarget = nil,      -- {x, y} 调兵目标（逻辑坐标）
        attackTimer = 0,
        -- ── 活人感字段 ──
        facingAngle = (math.deg(unitAngle) + 360) % 360,  -- 初始朝向（角度制 0-360）
        nearestEnemyDist = math.huge,                     -- 最近敌人距离
        -- ── 角色分化字段 ──
        shield = 0,              -- 护盾值（INFJ 光环赋予）
        shieldMax = 0,
        hotTimer = 0,            -- HoT 剩余时间（INFP 持续治疗）
        hotTick = 0,             -- HoT tick 计时
        hotHealPerTick = 0,      -- HoT 每 tick 治疗量
        stealthTimer = 0,        -- ISFP 隐身冷却计时
        stealthActive = false,   -- 当前是否隐身
        stealthRemain = 0,       -- 隐身剩余时间
        sneakNextAttack = false, -- 下次攻击是偷袭
        auraCooldown = 0,        -- INFJ 护盾光环冷却
        aspdBonus = 0,           -- 攻速加成（来自 ENFJ 光环）
        debuffTimer = 0,         -- ENTP 削弱 debuff 剩余时间（敌人字段也用）
        -- ── S6 敌人施加的debuff ──
        _slowTimer = 0,          -- JOKER/SHIT减速剩余
        _slowMult = 1.0,         -- 减速倍率(1.0=正常)
        _charmTimer = 0,         -- SEXY魅惑剩余(无法攻击)
        _controlTimer = 0,       -- CTRL叛变剩余(攻击友军)
    }
end

-- ============================================================================
-- S5 兵种部署（十字中央防守阵型）
-- 按色组分配到四个方向扇区，围绕水晶形成防守环
-- v0.6.0: Lv.0 也出兵（不再跳过）
-- ============================================================================

--- 部署全部玩家兵种
---@param state table { playerUnits, nextUnitId, GROUP_TYPES, GROUP_DIRS, DIR_ANGLES, CENTER_HALF, UNIT_R, logicToScreen }
---@return number nextUnitId 更新后的下一个单位ID
function PC.deployPlayerTroops(state)
    local playerUnits = state.playerUnits
    local nextUnitId = state.nextUnitId
    local GROUP_TYPES = state.GROUP_TYPES
    local GROUP_DIRS = state.GROUP_DIRS
    local DIR_ANGLES = state.DIR_ANGLES
    local CENTER_HALF = state.CENTER_HALF
    local UNIT_R = state.UNIT_R
    local logicToScreen = state.logicToScreen

    -- S9 v2: 天赋乘数全部通过 Talent API 查询，不再手动聚合
    local extraCount = Talent.getExtraCount()

    -- 按色组部署到对应方向扇区
    for group, types in pairs(GROUP_TYPES) do
        local dir = GROUP_DIRS[group]
        local baseAngle = DIR_ANGLES[dir]
        local deployRadius = CENTER_HALF * 0.5  -- 在中央区域内围成防守环

        for ti, code in ipairs(types) do
            local troopDef = CFG.TROOP_TYPES[code]
            if not troopDef then goto nextType end

            local level = Personality.getLevel(code)
            -- v0.6.0: Lv.0 也出兵！所有16兵种开局全员上阵
            local count = Personality.getCount(code) + extraCount + Talent.getRoleCountBonus(code)
            local role = troopDef.role

            -- S9 v2: 一行搞定天赋乘数（含动态加成 R06/R07/E06）
            local talentMult = Talent.getFullAttackMult(role)
            local talentSurvive = Talent.getSurviveMult(role)

            -- 计算实际属性
            local dps = NUM.getTroopDPS(troopDef.baseDPS, level, talentMult)
            local hp = NUM.getTroopHP(troopDef.baseHP, level, talentSurvive)

            -- 在色组扇区内按序排开（4个兵种分散在 90° 扇区内）
            local angleOffset = ((ti - 2.5) / 4) * (math.pi / 2)
            local unitAngle = baseAngle + angleOffset

            for i = 1, count do
                local r = deployRadius + (i - 1) * UNIT_R * 2.5
                local lx = r * math.cos(unitAngle) + math.random(-4, 4)
                local ly = r * math.sin(unitAngle) + math.random(-4, 4)
                local sx, sy = logicToScreen(lx, ly)

                local unit = createUnit(code, troopDef, level, role, dps, hp, lx, ly, sx, sy, unitAngle, nextUnitId)
                table.insert(playerUnits, unit)
                nextUnitId = nextUnitId + 1
            end

            ::nextType::
        end
    end

    return nextUnitId
end

-- ============================================================================
-- 波间刷新：保留存活兵种位置，更新属性，补充阵亡
-- ============================================================================

--- 刷新存活兵种属性并补充阵亡
---@param state table { playerUnits, nextUnitId, GROUP_TYPES, GROUP_DIRS, DIR_ANGLES, CENTER_HALF, UNIT_R, logicToScreen }
---@return table newPlayerUnits 清理死亡后的单位列表
---@return number nextUnitId 更新后的下一个单位ID
function PC.refreshAndReinforce(state)
    local playerUnits = state.playerUnits
    local nextUnitId = state.nextUnitId
    local GROUP_TYPES = state.GROUP_TYPES
    local GROUP_DIRS = state.GROUP_DIRS
    local DIR_ANGLES = state.DIR_ANGLES
    local CENTER_HALF = state.CENTER_HALF
    local UNIT_R = state.UNIT_R
    local logicToScreen = state.logicToScreen

    -- S9 v2: 天赋乘数全部通过 Talent API 查询
    local extraCount = Talent.getExtraCount()

    -- 按类型统计存活单位
    local aliveByType = {}
    for _, u in ipairs(playerUnits) do
        if u.alive then
            aliveByType[u.type] = (aliveByType[u.type] or 0) + 1
        end
    end

    -- 清理死亡单位
    local alive = {}
    for _, u in ipairs(playerUnits) do
        if u.alive then
            table.insert(alive, u)
        end
    end
    playerUnits = alive

    -- 刷新存活兵种属性（DPS/HP 按新等级重算，HP 按比例保留）
    for _, u in ipairs(playerUnits) do
        local troopDef = CFG.TROOP_TYPES[u.type]
        if troopDef then
            local level = Personality.getLevel(u.type)
            local role = troopDef.role
            local talentMult = Talent.getFullAttackMult(role)
            local talentSurvive = Talent.getSurviveMult(role)

            local newDps = NUM.getTroopDPS(troopDef.baseDPS, level, talentMult)
            local newMaxHp = NUM.getTroopHP(troopDef.baseHP, level, talentSurvive)
            local hpRatio = u.hp / u.maxHp

            u.dps = newDps
            u.maxHp = newMaxHp
            u.hp = newMaxHp * hpRatio  -- 保留血量比例
            u.level = level
            u.attackRange = PC.ROLE_ATTACK_RANGE[role] or 45
            u.state = "idle"
            u.target = nil
            u.attackTimer = 0
        end
    end

    -- 补充阵亡：每类兵种应有 count 个，不足则在水晶附近补兵
    for group, types in pairs(GROUP_TYPES) do
        local dir = GROUP_DIRS[group]
        local baseAngle = DIR_ANGLES[dir]
        local deployRadius = CENTER_HALF * 0.5

        for ti, code in ipairs(types) do
            local troopDef = CFG.TROOP_TYPES[code]
            if not troopDef then goto nextRefresh end

            local level = Personality.getLevel(code)
            local count = Personality.getCount(code) + extraCount + Talent.getRoleCountBonus(code)
            local currentAlive = aliveByType[code] or 0
            local need = count - currentAlive
            if need <= 0 then goto nextRefresh end

            local role = troopDef.role
            local talentMult = Talent.getFullAttackMult(role)
            local talentSurvive = Talent.getSurviveMult(role)
            local dps = NUM.getTroopDPS(troopDef.baseDPS, level, talentMult)
            local hp = NUM.getTroopHP(troopDef.baseHP, level, talentSurvive)

            local angleOffset = ((ti - 2.5) / 4) * (math.pi / 2)
            local unitAngle = baseAngle + angleOffset

            for i = 1, need do
                local r = deployRadius + math.random(0, 2) * UNIT_R * 2.5
                local lx = r * math.cos(unitAngle) + math.random(-6, 6)
                local ly = r * math.sin(unitAngle) + math.random(-6, 6)
                local sx, sy = logicToScreen(lx, ly)

                local unit = createUnit(code, troopDef, level, role, dps, hp, lx, ly, sx, sy, unitAngle, nextUnitId)
                table.insert(playerUnits, unit)
                nextUnitId = nextUnitId + 1
            end

            print(string.format("[Battlefield] Reinforce %s ×%d", code, need))

            ::nextRefresh::
        end
    end

    return playerUnits, nextUnitId
end

-- ============================================================================
-- RTS 调兵
-- ============================================================================

--- 调兵：同类兵种全部移向目标位置
--- 部署中不参与战斗，速度×1.5
---@param state table { playerUnits, UNIT_R, clampToUnlockedArea }
---@param typeId string MBTI人格代码（如 "ENFJ"）
---@param targetX number 目标逻辑X
---@param targetY number 目标逻辑Y
---@return boolean success
---@return boolean|nil clamped
---@return number|nil clampedX
---@return number|nil clampedY
function PC.deployUnit(state, typeId, targetX, targetY)
    local playerUnits = state.playerUnits
    local UNIT_R = state.UNIT_R
    local clampToUnlockedArea = state.clampToUnlockedArea

    -- P0-C3: 记录原始目标，检测是否被大幅钳制
    local origX, origY = targetX, targetY
    -- BUG-7: 钳制到可通行区域（十字 & 非锁定臂）
    targetX, targetY = clampToUnlockedArea(targetX, targetY)
    local clampDx = targetX - origX
    local clampDy = targetY - origY
    local clampDist = math.sqrt(clampDx * clampDx + clampDy * clampDy)
    local clamped = clampDist > 10  -- 超过 10 逻辑像素视为被阻挡

    -- 收集同类存活单位
    local units = {}
    for _, u in ipairs(playerUnits) do
        if u.alive and u.type == typeId then
            table.insert(units, u)
        end
    end

    local count = #units
    if count == 0 then return false end

    -- 散开阵型：围绕目标点均匀分布
    local spreadR = UNIT_R * 2
    for i, u in ipairs(units) do
        local angle = (2 * math.pi / count) * (i - 1)
        local dx = count > 1 and (spreadR * math.cos(angle)) or 0
        local dy = count > 1 and (spreadR * math.sin(angle)) or 0

        u.deployTarget = { x = targetX + dx, y = targetY + dy }
        u.state = "deploying"
        u.target = nil  -- 脱离战斗
    end

    print(string.format("[Battlefield] Deploy %s ×%d → (%.0f, %.0f)%s",
        typeId, count, targetX, targetY, clamped and " [CLAMPED]" or ""))
    return true, clamped, targetX, targetY
end

--- RTS 框选调兵：按单位 ID 列表移动到目标位置
---@param state table { playerUnits, UNIT_R, clampToUnlockedArea }
---@param unitIds table 单位 ID 数组
---@param targetX number 目标逻辑 X
---@param targetY number 目标逻辑 Y
---@return number movedCount 实际移动的单位数
---@return boolean|nil clamped
---@return number|nil clampedX
---@return number|nil clampedY
function PC.moveUnits(state, unitIds, targetX, targetY)
    local playerUnits = state.playerUnits
    local UNIT_R = state.UNIT_R
    local clampToUnlockedArea = state.clampToUnlockedArea

    -- P0-C3: 记录原始目标，检测是否被大幅钳制
    local origX, origY = targetX, targetY
    -- BUG-7: 钳制到可通行区域（十字 & 非锁定臂）
    targetX, targetY = clampToUnlockedArea(targetX, targetY)
    local clampDx = targetX - origX
    local clampDy = targetY - origY
    local clampDist = math.sqrt(clampDx * clampDx + clampDy * clampDy)
    local clamped = clampDist > 10

    -- 建立 ID 查找表
    local idSet = {}
    for _, id in ipairs(unitIds) do idSet[id] = true end

    -- 收集匹配的存活单位
    local units = {}
    for _, u in ipairs(playerUnits) do
        if u.alive and idSet[u.id] then
            table.insert(units, u)
        end
    end

    local count = #units
    if count == 0 then return 0 end

    -- 散开阵型：围绕目标点均匀分布
    local spreadR = UNIT_R * 2
    for i, u in ipairs(units) do
        local angle = (2 * math.pi / count) * (i - 1)
        local dx = count > 1 and (spreadR * math.cos(angle)) or 0
        local dy = count > 1 and (spreadR * math.sin(angle)) or 0

        u.deployTarget = { x = targetX + dx, y = targetY + dy }
        u.state = "deploying"
        u.target = nil  -- 脱离战斗
    end

    print(string.format("[Battlefield] MoveUnits ×%d → (%.0f, %.0f)%s",
        count, targetX, targetY, clamped and " [CLAMPED]" or ""))
    return count, clamped, targetX, targetY
end

return PC
