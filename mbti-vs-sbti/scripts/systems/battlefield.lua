-- ============================================================================
-- S5/S6/S7/S8 战场系统 (Battlefield)
-- v0.6.0 十字坐标系 + 方向渐进解锁 + 水晶防守 + RTS调兵
-- 整合: 兵种系统 + 敌方系统 + 战场碰撞 + 波次管理
-- ============================================================================

local CFG = require("data.config")
local NUM = require("systems.numerical")
local Personality = require("systems.personality")
local Talent = require("systems.talent")
local EnemyAI = require("systems.enemy_ai")
local PC = require("systems.player_combat")

local M = {}

-- ============================================================================
-- 十字坐标系常量（从 config 读取）
-- 原点 = 水晶位置 (0,0)
-- Y轴：北 = 负，南 = 正（与屏幕Y轴一致）
-- X轴：西 = 负，东 = 正
-- ============================================================================
local CENTER_HALF = CFG.GAME.CENTER_SIZE / 2   -- 80
local ARM_W_HALF  = CFG.GAME.ARM_WIDTH / 2     -- 60
local ARM_LENGTH  = CFG.GAME.ARM_LENGTH        -- 200
local SPAWN_DIST  = CENTER_HALF + ARM_LENGTH   -- 280
local CRYSTAL_R   = CFG.GAME.CRYSTAL_RADIUS    -- 24
local UNIT_R      = CFG.GAME.UNIT_RADIUS       -- 18
local COLLISION_R = CRYSTAL_R + UNIT_R          -- 42（水晶碰撞距离）
local TOTAL_SIZE  = ARM_LENGTH + CFG.GAME.CENTER_SIZE + ARM_LENGTH  -- 560

-- 角色战斗常量（从 PC 模块引用）
local ROLE_ATTACK_RANGE    = PC.ROLE_ATTACK_RANGE
local ROLE_DETECT_MULT     = PC.ROLE_DETECT_MULT
local RANGED_KITE_DIST     = PC.RANGED_KITE_DIST
local RANGED_SAFE_DIST     = PC.RANGED_SAFE_DIST
local HEAL_EFFICIENCY      = PC.HEAL_EFFICIENCY
local HEALER_LOW_DPS_MULT  = PC.HEALER_LOW_DPS_MULT
local HOT_DURATION         = PC.HOT_DURATION
local HOT_TICK             = PC.HOT_TICK
local AURA_RANGE           = PC.AURA_RANGE
local ENFJ_ASPEED_BONUS    = PC.ENFJ_ASPEED_BONUS
local INFJ_SHIELD_COOLDOWN = PC.INFJ_SHIELD_COOLDOWN
local INFJ_SHIELD_MULT     = PC.INFJ_SHIELD_MULT
local ENTP_DEBUFF_DURATION = PC.ENTP_DEBUFF_DURATION
local ENTP_DEBUFF_EXTRA_DMG = PC.ENTP_DEBUFF_EXTRA_DMG
local ISFP_STEALTH_COOLDOWN = PC.ISFP_STEALTH_COOLDOWN
local ISFP_STEALTH_DURATION = PC.ISFP_STEALTH_DURATION
local ISFP_SNEAK_DMG_MULT  = PC.ISFP_SNEAK_DMG_MULT
local SUPPORT_LOW_DPS_MULT = PC.SUPPORT_LOW_DPS_MULT

-- P0-C4: Tank 阻挡数（从 EnemyAI 模块引用）
local TANK_BLOCK_COUNT = EnemyAI.TANK_BLOCK_COUNT
local TANK_BLOCK_RANGE = EnemyAI.TANK_BLOCK_RANGE

-- P1-C: 水晶光环回血（从 PC 模块引用）
local CRYSTAL_HEAL_RADIUS = PC.CRYSTAL_HEAL_RADIUS
local CRYSTAL_HEAL_RATE  = PC.CRYSTAL_HEAL_RATE

-- 水晶避障半径（逻辑坐标系，单位在部署/追击时绕开水晶）
local CRYSTAL_AVOID_R = CRYSTAL_R + UNIT_R + 4  -- 46

-- BUG-6: 怪物分批出生（从 EnemyAI 模块引用）
local SPAWN_STAGGER = EnemyAI.SPAWN_STAGGER

-- 检测范围倍率（已废弃：改用 ROLE_DETECT_MULT 按角色分化，见上方）
-- local DETECT_MULT = 5.0  -- 旧统一倍率，已被 ROLE_DETECT_MULT 替代

-- BUG-8: 敌人仇恨系统常量（从 EnemyAI 模块引用）
local ENEMY_AGGRO_RANGE = EnemyAI.ENEMY_AGGRO_RANGE
local ENEMY_LEASH_RANGE = EnemyAI.ENEMY_LEASH_RANGE
local ENEMY_CHASE_SPEED_MULT = EnemyAI.ENEMY_CHASE_SPEED_MULT

-- 游荡参数（从 PC 模块引用）
local WANDER_RADIUS     = PC.WANDER_RADIUS
local WANDER_SPEED_MULT = PC.WANDER_SPEED_MULT
local WANDER_PAUSE_MIN  = PC.WANDER_PAUSE_MIN
local WANDER_PAUSE_MAX  = PC.WANDER_PAUSE_MAX

-- ──── S6 敌人特殊行为常量（从 EnemyAI 模块引用） ────
local HHHH_DIR_INTERVAL   = EnemyAI.HHHH_DIR_INTERVAL
local HHHH_DIR_ANGLE_MIN  = EnemyAI.HHHH_DIR_ANGLE_MIN
local HHHH_DIR_ANGLE_MAX  = EnemyAI.HHHH_DIR_ANGLE_MAX
local DRUNK_WOBBLE_FREQ   = EnemyAI.DRUNK_WOBBLE_FREQ
local DRUNK_WOBBLE_AMP    = EnemyAI.DRUNK_WOBBLE_AMP
local DEAD_EXPLOSION_RADIUS = EnemyAI.DEAD_EXPLOSION_RADIUS
local DEAD_EXPLOSION_DAMAGE = EnemyAI.DEAD_EXPLOSION_DAMAGE
local OHNO_PANIC_RADIUS     = EnemyAI.OHNO_PANIC_RADIUS
local OHNO_PANIC_SPEED_MULT = EnemyAI.OHNO_PANIC_SPEED_MULT
local OHNO_PANIC_DURATION   = EnemyAI.OHNO_PANIC_DURATION
local THANK_HEAL_RADIUS     = EnemyAI.THANK_HEAL_RADIUS
local THANK_HEAL_PCT        = EnemyAI.THANK_HEAL_PCT
local ATMER_BONUS_AMOUNT    = EnemyAI.ATMER_BONUS_AMOUNT
local JOKER_TAUNT_CD        = EnemyAI.JOKER_TAUNT_CD
local JOKER_TAUNT_RADIUS    = EnemyAI.JOKER_TAUNT_RADIUS
local JOKER_SLOW_PCT        = EnemyAI.JOKER_SLOW_PCT
local JOKER_SLOW_DURATION   = EnemyAI.JOKER_SLOW_DURATION
local CTRL_CONTROL_CD       = EnemyAI.CTRL_CONTROL_CD
local CTRL_CONTROL_RADIUS   = EnemyAI.CTRL_CONTROL_RADIUS
local CTRL_CONTROL_DURATION = EnemyAI.CTRL_CONTROL_DURATION
local SEXY_CHARM_CD         = EnemyAI.SEXY_CHARM_CD
local SEXY_CHARM_RADIUS     = EnemyAI.SEXY_CHARM_RADIUS
local SEXY_CHARM_DURATION   = EnemyAI.SEXY_CHARM_DURATION
local FAKE_DISGUISE_DURATION = EnemyAI.FAKE_DISGUISE_DURATION
local FUCK_SELF_DMG_PCT      = EnemyAI.FUCK_SELF_DMG_PCT
local IMSB_TRIGGER_DIST      = EnemyAI.IMSB_TRIGGER_DIST
local IMSB_FUSE_DURATION     = EnemyAI.IMSB_FUSE_DURATION
local IMSB_BLAST_RADIUS      = EnemyAI.IMSB_BLAST_RADIUS
local IMSB_BLAST_DAMAGE      = EnemyAI.IMSB_BLAST_DAMAGE
local MUM_HEAL_CD            = EnemyAI.MUM_HEAL_CD
local MUM_HEAL_RADIUS        = EnemyAI.MUM_HEAL_RADIUS
local MUM_HEAL_PCT           = EnemyAI.MUM_HEAL_PCT
local THINK_SHIELD_CD        = EnemyAI.THINK_SHIELD_CD
local THINK_SHIELD_RADIUS    = EnemyAI.THINK_SHIELD_RADIUS
local THINK_SHIELD_PCT       = EnemyAI.THINK_SHIELD_PCT
local ZZZZ_FEIGN_THRESHOLD   = EnemyAI.ZZZZ_FEIGN_THRESHOLD
local ZZZZ_FEIGN_DURATION    = EnemyAI.ZZZZ_FEIGN_DURATION
local ZZZZ_FEIGN_HEAL_PCT    = EnemyAI.ZZZZ_FEIGN_HEAL_PCT
local ZZZZ_BOOST_SPEED_MULT  = EnemyAI.ZZZZ_BOOST_SPEED_MULT
local ZZZZ_BOOST_DURATION    = EnemyAI.ZZZZ_BOOST_DURATION
local MONK_BERSERK_MULT      = EnemyAI.MONK_BERSERK_MULT
local WOC_DODGE_CHANCE       = EnemyAI.WOC_DODGE_CHANCE
local SOLO_ISOLATION_RANGE   = EnemyAI.SOLO_ISOLATION_RANGE
local SHIT_ATTACK_RANGE      = EnemyAI.SHIT_ATTACK_RANGE
local SHIT_SLOW_PCT          = EnemyAI.SHIT_SLOW_PCT
local SHIT_SLOW_DURATION     = EnemyAI.SHIT_SLOW_DURATION
local BOSS_PHASE2_THRESHOLD  = EnemyAI.BOSS_PHASE2_THRESHOLD
local BOSS_PHASE2_SPEED_MULT = EnemyAI.BOSS_PHASE2_SPEED_MULT
local BOSS_PHASE2_DPS_MULT   = EnemyAI.BOSS_PHASE2_DPS_MULT
local BOSS_SUMMON_CD         = EnemyAI.BOSS_SUMMON_CD
local BOSS_SUMMON_COUNT      = EnemyAI.BOSS_SUMMON_COUNT

-- ============================================================================
-- 色组 ↔ 方向 ↔ MBTI 映射
-- ============================================================================
local GROUP_DIRS = {
    analysts  = "north",   -- 紫: INTJ, INTP, ENTJ, ENTP
    diplomats = "south",   -- 绿: INFJ, INFP, ENFJ, ENFP
    sentinels = "west",    -- 蓝: ISTJ, ISFJ, ESTJ, ESFJ
    explorers = "east",    -- 黄: ISTP, ISFP, ESTP, ESFP
}

local GROUP_TYPES = {
    analysts  = { "INTJ", "INTP", "ENTJ", "ENTP" },
    diplomats = { "INFJ", "INFP", "ENFJ", "ENFP" },
    sentinels = { "ISTJ", "ISFJ", "ESTJ", "ESFJ" },
    explorers = { "ISTP", "ISFP", "ESTP", "ESFP" },
}

local MBTI_GROUP = {
    INTJ = "analysts",  INTP = "analysts",  ENTJ = "analysts",  ENTP = "analysts",
    INFJ = "diplomats", INFP = "diplomats", ENFJ = "diplomats", ENFP = "diplomats",
    ISTJ = "sentinels", ISFJ = "sentinels", ESTJ = "sentinels", ESFJ = "sentinels",
    ISTP = "explorers", ISFP = "explorers", ESTP = "explorers", ESFP = "explorers",
}

-- 方向角度基准（弧度，Y-down 坐标系）
local DIR_ANGLES = {
    north = -math.pi / 2,   -- 上方
    east  = 0,               -- 右方
    south = math.pi / 2,     -- 下方
    west  = math.pi,         -- 左方
}

-- ============================================================================
-- 十字区域边界约束（逻辑坐标，原点=水晶）
-- ============================================================================

--- 判断逻辑坐标是否在十字区域内
---@param lx number
---@param ly number
---@return boolean
local function isInCrossLogic(lx, ly)
    local ax, ay = math.abs(lx), math.abs(ly)
    -- 中央区域: |x|<=80, |y|<=80
    if ax <= CENTER_HALF and ay <= CENTER_HALF then return true end
    -- 北/南臂: |x|<=60, 80<|y|<=280
    if ax <= ARM_W_HALF and ay <= SPAWN_DIST then return true end
    -- 东/西臂: 80<|x|<=280, |y|<=60
    if ax <= SPAWN_DIST and ay <= ARM_W_HALF then return true end
    return false
end

--- 将逻辑坐标钳制到十字区域内（找最近的合法位置）
---@param lx number
---@param ly number
---@return number clampedX, number clampedY
local function clampToCross(lx, ly)
    if isInCrossLogic(lx, ly) then return lx, ly end

    -- 尝试钳制到中央区域
    local cx = math.max(-CENTER_HALF, math.min(CENTER_HALF, lx))
    local cy = math.max(-CENTER_HALF, math.min(CENTER_HALF, ly))
    -- 尝试钳制到最近的臂
    local candidates = {
        -- 中央
        { cx, cy },
        -- 北/南臂
        { math.max(-ARM_W_HALF, math.min(ARM_W_HALF, lx)), math.max(-SPAWN_DIST, math.min(SPAWN_DIST, ly)) },
        -- 东/西臂
        { math.max(-SPAWN_DIST, math.min(SPAWN_DIST, lx)), math.max(-ARM_W_HALF, math.min(ARM_W_HALF, ly)) },
    }
    local bestX, bestY = lx, ly
    local bestDist = math.huge
    for _, c in ipairs(candidates) do
        if isInCrossLogic(c[1], c[2]) then
            local dx = lx - c[1]
            local dy = ly - c[2]
            local d = dx * dx + dy * dy
            if d < bestDist then
                bestDist = d
                bestX, bestY = c[1], c[2]
            end
        end
    end
    return bestX, bestY
end

--- 水晶避障：若当前位置在水晶碰撞圈内，沿径向推出
---@param lx number
---@param ly number
---@return number newX, number newY
local function avoidCrystal(lx, ly)
    local dist = math.sqrt(lx * lx + ly * ly)
    if dist < CRYSTAL_AVOID_R and dist > 0.01 then
        local scale = CRYSTAL_AVOID_R / dist
        return lx * scale, ly * scale
    end
    return lx, ly
end

-- ============================================================================
-- 战场状态
-- ============================================================================
local playerUnits = {}     -- 我方兵种 { id, type, lx, ly, x, y, hp, ... }
local enemyUnits  = {}     -- 敌方实体 { id, type, lx, ly, x, y, hp, ... }
local crystal = { hp = 10, maxHp = 10 }
local activeDirections = { north = false, south = false, east = false, west = false }
local randomSideChosen = nil      -- "east"/"west"（波6随机选择，整局固定）
local lastUnlockedDirection = "north"
local currentWave = 0
local nextUnitId = 1
local battleStats = { kills = 0, bossKills = 0, totalDamage = 0 }
local particles = {}               -- 战斗特效（屏幕坐标）

-- ── SFX 事件标志（每帧重置，供 MA.detectBattleEvents 读取） ──
local combatHitThisFrame_ = false   -- 本帧有战斗伤害发生
local bossSpawnedThisFrame_ = false -- 本帧有 BOSS 生成

-- ── VFX 战斗命中详细数据队列（每帧重置，供 VFXRenderer 消费） ──
local combatHits_ = {}  -- { {ax,ay, tx,ty, dmg, role, isCrit, isKill, targetIsEnemy} ... }

-- ── 水晶攻击常量（从 config 读取） ──
local CRYSTAL_ATK_DPS      = CFG.GAME.CRYSTAL_ATK_DPS       -- 8
local CRYSTAL_ATK_INTERVAL = CFG.GAME.CRYSTAL_ATK_INTERVAL  -- 1.0s
local CRYSTAL_ATK_RANGE    = CFG.GAME.CRYSTAL_ATK_RANGE     -- 60px
local ENEMY_CRYSTAL_ATK_INTERVAL = EnemyAI.ENEMY_CRYSTAL_ATK_INTERVAL
local IMSB_CRYSTAL_DAMAGE  = EnemyAI.IMSB_CRYSTAL_DAMAGE
local DEAD_CRYSTAL_DAMAGE  = EnemyAI.DEAD_CRYSTAL_DAMAGE

-- ── P1-A 天赋战场状态 ──
local frostNovaTimer_ = 0        -- E07 冰冻新星：冷却计时器
local FROST_NOVA_CD = 20.0       -- E07 冰冻新星：冷却时间
local FROST_NOVA_DUR = 2.0       -- E07 冰冻新星：冻结持续时间
local frostNovaActive_ = 0       -- E07 冰冻新星：当前冻结剩余时间

--- BUG-7: 判断坐标是否处于未解锁（脑雾）方向臂内
--- 中央区域始终允许，只检查臂区域
---@param lx number
---@param ly number
---@return boolean true=位于锁定区域，不可进入
local function isInLockedArm(lx, ly)
    local ax, ay = math.abs(lx), math.abs(ly)
    -- 中央区域始终允许
    if ax <= CENTER_HALF and ay <= CENTER_HALF then return false end
    -- 判断落在哪个臂内
    -- 北臂: y < -CENTER_HALF, |x| <= ARM_W_HALF
    if ly < -CENTER_HALF and ax <= ARM_W_HALF then
        return not activeDirections.north
    end
    -- 南臂: y > CENTER_HALF, |x| <= ARM_W_HALF
    if ly > CENTER_HALF and ax <= ARM_W_HALF then
        return not activeDirections.south
    end
    -- 东臂: x > CENTER_HALF, |y| <= ARM_W_HALF
    if lx > CENTER_HALF and ay <= ARM_W_HALF then
        return not activeDirections.east
    end
    -- 西臂: x < -CENTER_HALF, |y| <= ARM_W_HALF
    if lx < -CENTER_HALF and ay <= ARM_W_HALF then
        return not activeDirections.west
    end
    -- 落在十字区域外（不在任何臂中）→ 不算锁定臂
    return false
end

--- BUG-7: 将目标坐标钳制到"可通行区域"（十字 & 非锁定臂）
--- 如果目标在锁定臂中，沿运动方向钳制到臂入口（中央边界）
---@param lx number
---@param ly number
---@return number clampedX, number clampedY
local function clampToUnlockedArea(lx, ly)
    -- 先钳制到十字区域
    local cx, cy = clampToCross(lx, ly)
    -- 如果钳制后仍在锁定臂中，推回到中央区域边界
    if isInLockedArm(cx, cy) then
        -- 推回到中央区域边界
        local ax, ay = math.abs(cx), math.abs(cy)
        if ay > ax then
            -- 在北/南臂 → 钳制 Y 到中央边界
            cy = (cy < 0) and -CENTER_HALF or CENTER_HALF
        else
            -- 在东/西臂 → 钳制 X 到中央边界
            cx = (cx < 0) and -CENTER_HALF or CENTER_HALF
        end
    end
    return cx, cy
end

-- 屏幕映射参数
local screenW_ = 400
local screenH_ = 800
local mapScale_ = 1.0
local mapCenterX_ = 200
local mapCenterY_ = 400

-- ============================================================================
-- 屏幕映射
-- ============================================================================

--- 设置战场尺寸（由 main 调用，传入逻辑屏幕尺寸）
---@param screenW number
---@param screenH number
function M.setFieldSize(screenW, screenH)
    screenW_ = screenW
    screenH_ = screenH

    local padding = 10
    local hudH = 44
    local availW = screenW - padding * 2
    local availH = screenH - hudH - padding * 2

    mapScale_ = math.min(availW / TOTAL_SIZE, availH / TOTAL_SIZE)
    mapCenterX_ = screenW / 2
    mapCenterY_ = hudH + padding + availH / 2

    print(string.format("[Battlefield] Screen: %.0fx%.0f, mapScale=%.3f, center=(%.0f,%.0f)",
        screenW, screenH, mapScale_, mapCenterX_, mapCenterY_))
end

--- 逻辑坐标 → 屏幕像素（渲染用）
---@param lx number 逻辑X
---@param ly number 逻辑Y
---@return number screenX, number screenY
function M.logicToScreen(lx, ly)
    return mapCenterX_ + lx * mapScale_,
           mapCenterY_ + ly * mapScale_
end

-- ============================================================================
-- 方向管理
-- ============================================================================

--- 解锁方向（内部）
local function unlockDirection(dir, wave)
    if not activeDirections[dir] then
        activeDirections[dir] = true
        lastUnlockedDirection = dir
        print(string.format("[Battlefield] Direction unlocked: %s (wave %d)", dir, wave))
    end
end

--- 检查并执行方向解锁（每波开始前调用）
--- 规则: 波1-5北 → 波6+1随机侧 → 波11三方向 → 波16+全开
local function checkDirectionUnlock(wave)
    -- 北方始终解锁
    if wave >= 1 then
        unlockDirection("north", wave)
    end
    -- 波6：随机解锁东或西（整局固定）
    if wave >= 6 then
        if not randomSideChosen then
            randomSideChosen = math.random() < 0.5 and "east" or "west"
        end
        unlockDirection(randomSideChosen, wave)
    end
    -- 波11：解锁另一侧
    if wave >= 11 then
        local otherSide = (randomSideChosen == "east") and "west" or "east"
        unlockDirection(otherSide, wave)
    end
    -- 波16：解锁南方
    if wave >= 16 then
        unlockDirection("south", wave)
    end
end

-- ============================================================================
-- 初始化 / 重置
-- ============================================================================

function M.reset()
    playerUnits = {}
    enemyUnits = {}
    crystal = {
        hp = CFG.GAME.BASE_HP,
        maxHp = CFG.GAME.BASE_HP,
        -- 水晶自卫攻击状态
        atkTimer = 0,           -- 攻击冷却计时
        atkTarget = nil,        -- 当前攻击目标ID
    }
    activeDirections = { north = false, south = false, east = false, west = false }
    randomSideChosen = nil
    lastUnlockedDirection = "north"
    currentWave = 0
    nextUnitId = 1
    battleStats = { kills = 0, bossKills = 0, totalDamage = 0 }
    particles = {}
    combatHitThisFrame_ = false
    bossSpawnedThisFrame_ = false
    frostNovaTimer_ = 0
    frostNovaActive_ = 0

    -- S9: 注册天赋系统回调（避免循环依赖）
    Talent.registerCallbacks({
        onCrystalHeal = function(amount)
            crystal.hp = math.min(crystal.maxHp, crystal.hp + amount)
        end,
        onForceLevel = function(typeId, level)
            -- E04 顿悟：通过 Personality 强制升级
            Personality.forceLevel(typeId, level)
        end,
        getPersonalityLevel = function(code)
            return Personality.getLevel(code)
        end,
        getCrystalHP = function()
            return crystal.hp
        end,
        getCrystalMaxHP = function()
            return crystal.maxHp
        end,
        onSpawnClone = function(code, duration)
            -- E09 分身术：在水晶附近生成临时分身
            local troopDef = CFG.TROOP_TYPES[code]
            if not troopDef then return end
            local role = troopDef.role or "assault"
            local talentMult = Talent.getFullAttackMult(role)
            local talentSurvive = Talent.getSurviveMult(role)
            local level = Personality.getLevel(code)
            local lvData = CFG.PERSONALITY_LEVELS[level]
            local dpsMult = lvData and lvData.dpsMult or 1.0
            local dps = troopDef.baseDPS * dpsMult * talentMult
            local hp = troopDef.baseHP * dpsMult * talentSurvive
            local angle = math.random() * math.pi * 2
            local dist = 20 + math.random() * 20
            local lx = math.cos(angle) * dist
            local ly = math.sin(angle) * dist
            local sx, sy = M.logicToScreen(lx, ly)
            local unit = {
                id = nextUnitId, type = code, name = troopDef.name, role = role,
                lx = lx, ly = ly, x = sx, y = sy,
                hp = hp, maxHp = hp, dps = dps,
                speed = troopDef.speed * 60,
                attackRange = ROLE_ATTACK_RANGE[role] or 30,
                alive = true, color = troopDef.color, level = level,
                state = "idle", target = nil, deployTarget = nil, attackTimer = 0,
                facingAngle = math.random(0, 359), nearestEnemyDist = math.huge,
                shield = 0, shieldMax = 0,
                hotTimer = 0, hotTick = 0, hotHealPerTick = 0,
                stealthTimer = 0, stealthActive = false, stealthRemain = 0,
                sneakNextAttack = false, auraCooldown = 0, aspdBonus = 0,
                debuffTimer = 0,
                _slowTimer = 0, _slowMult = 1.0, _charmTimer = 0, _controlTimer = 0,
                _cloneTimer = duration,  -- 临时分身标记
            }
            table.insert(playerUnits, unit)
            nextUnitId = nextUnitId + 1
            M._addParticle(sx, sy - 15, "CLONE!", {200, 150, 255})
        end,
    })

    print("[Battlefield] Reset")
end

-- ============================================================================
-- 查询 API
-- ============================================================================

--- 获取水晶状态（固定位于原点）
---@return table {x, y, hp, maxHp, radius}
function M.getCrystal()
    return {
        x = 0, y = 0,
        hp = crystal.hp,
        maxHp = crystal.maxHp,
        radius = CRYSTAL_R,
        healRadius = CRYSTAL_HEAL_RADIUS,
    }
end

--- 获取活跃方向
---@return table {north=bool, south=bool, east=bool, west=bool}
function M.getActiveDirections()
    return activeDirections
end

--- 获取最后解锁的方向（BOSS出场方向）
---@return string
function M.getLastUnlockedDirection()
    return lastUnlockedDirection
end

--- 获取十字地图几何信息
---@return table
function M.getCrossMap()
    return {
        centerSize = CFG.GAME.CENTER_SIZE,
        armWidth   = CFG.GAME.ARM_WIDTH,
        armLength  = ARM_LENGTH,
        totalW     = TOTAL_SIZE,
        totalH     = TOTAL_SIZE,
    }
end

function M.getCurrentWave()
    return currentWave
end

function M.getBattleStats()
    return battleStats
end

function M.getParticles()
    return particles
end

function M.getPlayerUnits()
    return playerUnits
end

function M.getEnemyUnits()
    return enemyUnits
end

--- [开发者模式] 一键清场：所有敌人立即死亡，自然触发 wave_clear 判定
function M.devClearEnemies()
    for _, eu in ipairs(enemyUnits) do
        eu.hp = 0
        eu.alive = false
        eu._spawnDelay = 0  -- 消除延迟出生队列
    end
end

--- [开发者模式] 跳过当前波次直接进入下一波（供外部状态机调用）
function M.devSkipWave()
    M.devClearEnemies()
    -- 直接推进波次计数，下次 startNextWave() 将从新波次开始
    currentWave = currentWave + 1
end

--- 获取存活单位数量
function M.getAliveCount()
    local p, e = 0, 0
    for _, u in ipairs(playerUnits) do if u.alive then p = p + 1 end end
    for _, u in ipairs(enemyUnits) do if u.alive then e = e + 1 end end
    return p, e
end

--- 水晶回血（韧性天赋等）
function M.healBase(amount)
    crystal.hp = math.min(crystal.maxHp, crystal.hp + amount)
end

--- 灵魂燃烧天赋：每层每波扣 当前HP×5%（递减衰减，血越少扣越少）
function M.applySoulBurn()
    local stacks = Talent.getSoulBurnStacks()
    if stacks > 0 then
        local dmg = stacks * crystal.hp * 0.05
        crystal.hp = crystal.hp - dmg
        print(string.format("[Battlefield] Soul burn: -%g crystal HP (%d stacks, cur=%.0f)", dmg, stacks, crystal.hp))
    end
end

-- ── 向下兼容（MechanismAdapter stub 使用） ──

function M.getPlayerBase()
    return { hp = crystal.hp, maxHp = crystal.maxHp }
end

function M.getField()
    -- 返回屏幕空间的战场边界（兼容旧版 DrawGrid）
    local extent = SPAWN_DIST * mapScale_
    return {
        TOP = mapCenterY_ - extent,
        BOTTOM = mapCenterY_ + extent,
        CENTER_Y = mapCenterY_,
        LEFT = mapCenterX_ - extent,
        RIGHT = mapCenterX_ + extent,
        UNIT_RADIUS = UNIT_R * mapScale_,
        COLLISION_DIST = COLLISION_R * mapScale_,
    }
end

-- ============================================================================
-- S8 波次管理
-- ============================================================================

--- 启动下一波
---@return table waveInfo { wave, isBoss, bossName, enemyCount, playerCount }
function M.startNextWave()
    currentWave = currentWave + 1

    -- v0.9.46: 波间回血 — 普通波后5%maxHP，BOSS波后12%maxHP
    if currentWave > 1 then
        local prevWave = currentWave - 1
        local wasBoss = (prevWave % 5 == 0)
        local healPct = wasBoss and 0.12 or 0.05
        local healAmt = math.floor(crystal.maxHp * healPct)
        crystal.hp = math.min(crystal.maxHp, crystal.hp + healAmt)
        print(string.format("[Battlefield] Wave heal: +%d HP (%.0f%%, cur=%d/%d)",
            healAmt, healPct * 100, crystal.hp, crystal.maxHp))
    end

    -- v0.9.46: 水晶HP缩放 — 每5波maxHP+10%（复利），波6/11/16/21/26/31/36触发
    if currentWave > 1 and (currentWave % 5 == 1) then
        local oldMax = crystal.maxHp
        crystal.maxHp = math.floor(crystal.maxHp * 1.10)
        crystal.hp = crystal.hp + (crystal.maxHp - oldMax) -- 新增的maxHP直接加到当前HP
        print(string.format("[Battlefield] Crystal scale: maxHP %d → %d (+10%%)", oldMax, crystal.maxHp))
    end

    -- 方向解锁检查
    checkDirectionUnlock(currentWave)

    -- 清空敌人
    enemyUnits = {}

    if currentWave == 1 then
        -- 首波：初始部署
        M._deployPlayerTroops()
    else
        -- 后续波：保留存活兵种位置，刷新属性，补充阵亡
        M._refreshAndReinforce()
    end

    local waveData = M._getWaveData(currentWave)
    M._spawnEnemies(waveData)

    local info = {
        wave = currentWave,
        isBoss = waveData.isBoss,
        bossName = waveData.bossName,
        enemyCount = #enemyUnits,
        playerCount = #playerUnits,
    }
    print(string.format(
        "[Battlefield] Wave %d | P:%d E:%d Boss:%s | N=%s S=%s E=%s W=%s",
        currentWave, #playerUnits, #enemyUnits, tostring(waveData.isBoss),
        tostring(activeDirections.north), tostring(activeDirections.south),
        tostring(activeDirections.east), tostring(activeDirections.west)))
    return info
end

--- 波次数量乘数（v0.9.46 数值平衡重构）
--- 旧公式：阶梯式(1.0→3.5)，波1-10数量不增长
--- 新公式：对数增长，基底2.0（WAVE_TABLE每类仅1-2基数偏低）+ 缓增
--- 波1≈2.07, 波10≈2.68, 波20≈2.99, 波30≈3.20, 波40≈3.36
local function _getWaveMult(wave)
    return 2.0 + math.log(1 + wave * 0.05) * 1.5
end

--- P0-B2: 怪潮波弱怪类型（每10波触发 —— 纯弱怪 ×3 数量，割草快感）
local SWARM_WEAK_TYPES = { "MALO", "POOR", "GOGO", "DEAD" }

--- 获取波次数据（分段增长 + 怪潮波 + 超40波循环加强）
---@param wave number
---@return table
function M._getWaveData(wave)
    -- P0-B2: 怪潮波检测 — 每10波(10,20,30...)，非BOSS波的那些
    -- BOSS波是每5波(5,10,15...)，10波既是BOSS又是怪潮，怪潮让BOSS波也出弱怪群
    local isSwarmWave = (wave % 10 == 0) and wave > 5

    -- 获取基础波次数据
    local baseData
    if wave <= 40 then
        baseData = CFG.WAVE_TABLE[wave] or { enemies = {{"MALO", 3}}, isBoss = false }
    else
        local baseWave = ((wave - 1) % 40) + 1
        baseData = CFG.WAVE_TABLE[baseWave] or { enemies = {{"MALO", 3}}, isBoss = false }
    end

    -- 构建副本并应用分段乘数
    local mult = _getWaveMult(wave)

    -- v0.9.46: 呼吸波 — BOSS后首波(波6/11/16/21/26/31/36)数量×0.65，给玩家喘息
    local isBreatherWave = (wave > 1) and (wave % 5 == 1)
    if isBreatherWave then mult = mult * 0.65 end

    local copy = {
        enemies = {},
        isBoss = baseData.isBoss or (wave > 40 and wave % 5 == 0),
        bossType = baseData.bossType,
        bossName = baseData.bossName,
        isSwarmWave = isSwarmWave,  -- 标记供渲染层显示
    }
    for _, e in ipairs(baseData.enemies) do
        -- BOSS 类型始终只生成 1 个，不受波次乘数缩放
        local scaledCount = (e[1] == "BOSS") and 1 or math.max(1, math.floor(e[2] * mult + 0.5))
        table.insert(copy.enemies, { e[1], scaledCount })
    end

    -- P0-B2: 怪潮波额外注入弱怪群（数量 = 当前总数 × 2，即最终 ×3 效果）
    if isSwarmWave then
        local totalEnemies = 0
        for _, e in ipairs(copy.enemies) do totalEnemies = totalEnemies + e[2] end
        local swarmCount = totalEnemies * 2  -- 弱怪群 = 常规总数 × 2
        local perType = math.max(1, math.floor(swarmCount / #SWARM_WEAK_TYPES + 0.5))
        for _, weakType in ipairs(SWARM_WEAK_TYPES) do
            table.insert(copy.enemies, { weakType, perType })
        end
    end

    return copy
end

-- ============================================================================
-- S5 兵种部署（十字中央防守阵型）
-- 按色组分配到四个方向扇区，围绕水晶形成防守环
-- v0.6.0: Lv.0 也出兵（不再跳过）
-- ============================================================================

function M._deployPlayerTroops()
    nextUnitId = PC.deployPlayerTroops({
        playerUnits = playerUnits,
        nextUnitId = nextUnitId,
        GROUP_TYPES = GROUP_TYPES,
        GROUP_DIRS = GROUP_DIRS,
        DIR_ANGLES = DIR_ANGLES,
        CENTER_HALF = CENTER_HALF,
        UNIT_R = UNIT_R,
        logicToScreen = M.logicToScreen,
    })
end

-- ============================================================================
-- 波间刷新：保留存活兵种位置，更新属性，补充阵亡
-- ============================================================================

function M._refreshAndReinforce()
    playerUnits, nextUnitId = PC.refreshAndReinforce({
        playerUnits = playerUnits,
        nextUnitId = nextUnitId,
        GROUP_TYPES = GROUP_TYPES,
        GROUP_DIRS = GROUP_DIRS,
        DIR_ANGLES = DIR_ANGLES,
        CENTER_HALF = CENTER_HALF,
        UNIT_R = UNIT_R,
        logicToScreen = M.logicToScreen,
    })
end

-- ============================================================================
-- S6 敌方生成（多方向臂端点刷怪）
-- ============================================================================

--- 生成一波敌人（委托给 EnemyAI 模块）
function M._spawnEnemies(waveData)
    local newNextId, bossSpawned = EnemyAI.spawnEnemies(waveData, {
        enemyUnits = enemyUnits,
        nextUnitId = nextUnitId,
        currentWave = currentWave,
        activeDirections = activeDirections,
        lastUnlockedDirection = lastUnlockedDirection,
        logicToScreen = M.logicToScreen,
    })
    nextUnitId = newNextId
    if bossSpawned then
        bossSpawnedThisFrame_ = true
    end
end

-- ============================================================================
-- RTS 调兵
-- ============================================================================

--- 调兵：同类兵种全部移向目标位置
--- 部署中不参与战斗，速度×1.5
---@param typeId string MBTI人格代码（如 "ENFJ"）
---@param targetX number 目标逻辑X
---@param targetY number 目标逻辑Y
---@return boolean success
function M.deployUnit(typeId, targetX, targetY)
    return PC.deployUnit({
        playerUnits = playerUnits,
        UNIT_R = UNIT_R,
        clampToUnlockedArea = clampToUnlockedArea,
    }, typeId, targetX, targetY)
end

--- RTS 框选调兵：按单位 ID 列表移动到目标位置
---@param unitIds table 单位 ID 数组
---@param targetX number 目标逻辑 X
---@param targetY number 目标逻辑 Y
---@return number movedCount 实际移动的单位数
function M.moveUnits(unitIds, targetX, targetY)
    return PC.moveUnits({
        playerUnits = playerUnits,
        UNIT_R = UNIT_R,
        clampToUnlockedArea = clampToUnlockedArea,
    }, unitIds, targetX, targetY)
end

-- ============================================================================
-- 击杀触发链（委托给 EnemyAI 模块）
-- ============================================================================

--- 处理敌人死亡后的所有触发效果（委托给 EnemyAI）
---@param enemy table 被击杀的敌人单位
local function handleEnemyKill(enemy)
    EnemyAI.handleEnemyKill(enemy, {
        battleStats = battleStats,
        crystal = crystal,
        enemyUnits = enemyUnits,
        playerUnits = playerUnits,
        logicToScreen = M.logicToScreen,
        addParticle = M._addParticle,
    })
end

-- ============================================================================
-- S7 战场更新（行军 + 碰撞 + 伤害）
-- ============================================================================

--- 每帧更新战场
---@param dt number
---@return string|nil event "wave_clear" / "base_destroyed" / nil
function M.update(dt)
    -- 重置帧事件标志
    combatHitThisFrame_ = false
    bossSpawnedThisFrame_ = false
    combatHits_ = {}

    -- 更新特效
    M._updateParticles(dt)

    -- 1. 移动调兵中的我方单位（BUG-2 fix: 十字区域约束 + 水晶避障 + BUG-7: 脑雾约束）
    for _, u in ipairs(playerUnits) do
        if u.alive and u.state == "deploying" and u.deployTarget then
            -- BUG-7: 实时重新钳制目标（防止方向解锁状态变化后目标仍在锁定臂内）
            u.deployTarget.x, u.deployTarget.y = clampToUnlockedArea(u.deployTarget.x, u.deployTarget.y)

            local dx = u.deployTarget.x - u.lx
            local dy = u.deployTarget.y - u.ly
            local dist = math.sqrt(dx * dx + dy * dy)
            if dist < 3 then
                -- 到达目标
                u.lx = u.deployTarget.x
                u.ly = u.deployTarget.y
                u.lx, u.ly = clampToUnlockedArea(u.lx, u.ly)
                u.lx, u.ly = avoidCrystal(u.lx, u.ly)
                u.state = "idle"
                u.deployTarget = nil
            else
                local spd = u.speed * CFG.GAME.DEPLOY_SPEED_MULT * dt
                local newX = u.lx + (dx / dist) * spd
                local newY = u.ly + (dy / dist) * spd
                -- BUG-7: 钳制到可通行区域 + 避开水晶
                newX, newY = clampToUnlockedArea(newX, newY)
                newX, newY = avoidCrystal(newX, newY)
                u.lx = newX
                u.ly = newY
            end
        end
    end

    -- P0-C4: 预计算每个 tank 当前阻挡的敌人数
    local tankBlockCounts = {}  -- { [tankId] = count }
    for _, pu in ipairs(playerUnits) do
        if pu.alive and pu.role == "tank" then
            tankBlockCounts[pu.id] = 0
        end
    end
    for _, eu in ipairs(enemyUnits) do
        if eu.alive and eu.target and eu.target.role == "tank" and eu.target.alive then
            local dx = eu.target.lx - eu.lx
            local dy = eu.target.ly - eu.ly
            local d = math.sqrt(dx * dx + dy * dy)
            if d <= TANK_BLOCK_RANGE then
                local tid = eu.target.id
                tankBlockCounts[tid] = (tankBlockCounts[tid] or 0) + 1
            end
        end
    end

    -- 2. 敌方移动 + BUG-8: 仇恨/追击/牵绳系统 + S6 特殊行为
    for _, eu in ipairs(enemyUnits) do
        if eu.alive then
            -- BUG-6: 出生延迟——等待期间完全静止
            if eu._spawnDelay and eu._spawnDelay > 0 then
                eu._spawnDelay = eu._spawnDelay - dt
            -- 出生动画：计时结束前不移动
            elseif eu._spawnTimer and eu._spawnTimer < eu._spawnDuration then
                eu._spawnTimer = eu._spawnTimer + dt
            else
                -- S6: ZZZZ 假死状态——完全静止，不索敌不移动
                if eu._zzzzFeignTimer > 0 then
                    eu._zzzzFeignTimer = eu._zzzzFeignTimer - dt
                    if eu._zzzzFeignTimer <= 0 then
                        -- 假死结束：回复HP，获得加速
                        eu.hp = math.min(eu.maxHp, eu.hp + eu.maxHp * ZZZZ_FEIGN_HEAL_PCT)
                        eu._zzzzBoostTimer = ZZZZ_BOOST_DURATION
                        local sx, sy = M.logicToScreen(eu.lx, eu.ly)
                        M._addParticle(sx, sy - 20, "REVIVE!", {255, 100, 100})
                    end
                    goto nextEnemy
                end

                -- 围攻水晶中：不移动、不索敌，攻击逻辑在 Section 4 处理
                if eu._siegingCrystal then
                    goto nextEnemy
                end

                -- S6: IMSB 自爆引信——原地膨胀，不移动
                if eu._imsbState == "fusing" then
                    eu._imsbTimer = eu._imsbTimer + dt
                    if eu._imsbTimer >= IMSB_FUSE_DURATION then
                        -- 自爆！AOE伤害我方兵种
                        eu._imsbState = "exploded"
                        eu.alive = false
                        for _, pu in ipairs(playerUnits) do
                            if pu.alive then
                                local dx = pu.lx - eu.lx
                                local dy = pu.ly - eu.ly
                                local d = math.sqrt(dx * dx + dy * dy)
                                if d <= IMSB_BLAST_RADIUS then
                                    local blastDmg = IMSB_BLAST_DAMAGE
                                    -- R10 铁壁减伤
                                    if pu.role == "tank" then
                                        local ir = Talent.getIronWallDmgReduce()
                                        if ir > 0 then blastDmg = blastDmg * (1.0 - ir) end
                                    end
                                    pu.hp = pu.hp - blastDmg
                                    if pu.hp <= 0 then pu.alive = false end
                                    local psx, psy = M.logicToScreen(pu.lx, pu.ly)
                                    M._addParticle(psx, psy - 10,
                                        string.format("-%d", IMSB_BLAST_DAMAGE), {255, 80, 0})
                                end
                            end
                        end
                        local sx, sy = M.logicToScreen(eu.lx, eu.ly)
                        M._addParticle(sx, sy, "BOOM!", {255, 140, 0})
                        battleStats.kills = battleStats.kills + 1
                        -- IMSB 自爆对水晶造成额外伤害（在爆炸范围内）
                        local crystalDist = math.sqrt(eu.lx * eu.lx + eu.ly * eu.ly)
                        if crystalDist <= IMSB_BLAST_RADIUS then
                            crystal.hp = crystal.hp - IMSB_CRYSTAL_DAMAGE
                            local csx, csy = M.logicToScreen(0, 0)
                            M._addParticle(csx, csy + 10,
                                string.format("-%d", IMSB_CRYSTAL_DAMAGE), {255, 140, 0})
                            print(string.format("[Battlefield] IMSB blast hit crystal! -%d HP", IMSB_CRYSTAL_DAMAGE))
                        end
                    end
                    goto nextEnemy
                end

                -- S6: 恐慌计时递减
                if eu._panicTimer > 0 then
                    eu._panicTimer = eu._panicTimer - dt
                end

                -- S6: ZZZZ 起身加速计时递减
                if eu._zzzzBoostTimer > 0 then
                    eu._zzzzBoostTimer = eu._zzzzBoostTimer - dt
                end

                -- S6: FAKE 伪装计时
                if eu.type == "FAKE" and not eu._fakeRevealed then
                    if not eu._fakeDisguise then
                        -- 首次：随机伪装为一个在场的MBTI兵种
                        local availTypes = {}
                        for _, pu in ipairs(playerUnits) do
                            if pu.alive then availTypes[pu.type] = true end
                        end
                        local typeList = {}
                        for t, _ in pairs(availTypes) do table.insert(typeList, t) end
                        if #typeList > 0 then
                            eu._fakeDisguise = typeList[math.random(1, #typeList)]
                            eu._fakeDisguiseTimer = FAKE_DISGUISE_DURATION
                        end
                    else
                        eu._fakeDisguiseTimer = eu._fakeDisguiseTimer - dt
                        if eu._fakeDisguiseTimer <= 0 then
                            eu._fakeRevealed = true
                            eu._fakeDisguise = nil
                            local sx, sy = M.logicToScreen(eu.lx, eu.ly)
                            M._addParticle(sx, sy - 20, "FAKE!", {160, 160, 160})
                        end
                    end
                end

                -- S6: BOSS 二阶段检测
                if eu.isBoss and eu._bossPhase == 1 and eu.hp <= eu.maxHp * BOSS_PHASE2_THRESHOLD then
                    eu._bossPhase = 2
                    eu.speed = eu.speed * BOSS_PHASE2_SPEED_MULT
                    eu.dps = eu.dps * BOSS_PHASE2_DPS_MULT
                    eu._bossSummonTimer = BOSS_SUMMON_CD
                    local sx, sy = M.logicToScreen(eu.lx, eu.ly)
                    M._addParticle(sx, sy - 30, "PHASE 2!", {255, 50, 50})
                end

                -- S6: BOSS 阶段2召唤
                if eu.isBoss and eu._bossPhase == 2 then
                    eu._bossSummonTimer = eu._bossSummonTimer - dt
                    if eu._bossSummonTimer <= 0 then
                        eu._bossSummonTimer = BOSS_SUMMON_CD
                        -- 召唤当前波次最弱的普通敌人
                        local weakestType = nil
                        local weakestHP = math.huge
                        for tid, def in pairs(CFG.ENEMY_TYPES) do
                            if def.tier == "normal" and def.firstWave <= currentWave and def.baseHP < weakestHP then
                                weakestHP = def.baseHP
                                weakestType = tid
                            end
                        end
                        if weakestType then
                            local eDef = CFG.ENEMY_TYPES[weakestType]
                            for s = 1, BOSS_SUMMON_COUNT do
                                local slx = eu.lx + math.random(-30, 30)
                                local sly = eu.ly + math.random(-30, 30)
                                local ssx, ssy = M.logicToScreen(slx, sly)
                                local sHP = NUM.getEnemyHP(currentWave, eDef.baseHP)
                                local summon = {
                                    id = nextUnitId,
                                    type = weakestType,
                                    name = eDef.name,
                                    lx = slx, ly = sly,
                                    x = ssx, y = ssy,
                                    hp = sHP, maxHp = sHP,
                                    dps = NUM.getEnemyDPS(currentWave, eDef.baseDPS),
                                    speed = eDef.speed * 60,
                                    alive = true,
                                    color = eDef.color,
                                    isBoss = false,
                                    trait = eDef.trait,
                                    direction = eu.direction,
                                    attackTimer = 0,
                                    asset = eDef.asset,
                                    target = nil,
                                    _spawnDelay = 0,
                                    _spawnTimer = 1, _spawnDuration = 0.4,
                                    specialTimer = 0, shield = 0, debuffTimer = 0,
                                    _panicTimer = 0,
                                    _hhhhDirTimer = 0, _hhhhAngle = 0,
                                    _drunkPhase = math.random() * 6.28, _drunkTime = 0,
                                    _zzzzFeigned = false, _zzzzFeignTimer = 0, _zzzzBoostTimer = 0,
                                    _imsbState = "normal", _imsbTimer = 0,
                                    _bossPhase = 1, _bossSummonTimer = 0,
                                    _loverTargetId = nil,
                                    _fakeDisguise = nil, _fakeDisguiseTimer = 0, _fakeRevealed = false,
                                    _fuckSelfDmgAcc = 0,
                                    _siegingCrystal = false, _crystalAtkTimer = 0,
                                }
                                table.insert(enemyUnits, summon)
                                nextUnitId = nextUnitId + 1
                            end
                            local sx, sy = M.logicToScreen(eu.lx, eu.ly)
                            M._addParticle(sx, sy - 15, "SUMMON!", {255, 200, 50})
                        end
                    end
                end

                -- BUG-8: 清除无效/超距目标
                if eu.target then
                    if not eu.target.alive then
                        eu.target = nil
                    else
                        -- 牵绳检查：目标超出追击距离则脱离
                        local tdx = eu.target.lx - eu.lx
                        local tdy = eu.target.ly - eu.ly
                        local tdist = math.sqrt(tdx * tdx + tdy * tdy)
                        if tdist > ENEMY_LEASH_RANGE then
                            eu.target = nil
                        end
                    end
                end

                -- BUG-8: 无目标时主动索敌（搜索附近玩家单位）
                -- S6: SOLO 优先落单目标 / LOVE-R 锁定目标
                if not eu.target then
                    if eu.type == "SOLO" then
                        -- SOLO: 优先攻击距离其他友军最远的兵种
                        local bestPu = nil
                        local bestIsolation = -1
                        for _, pu in ipairs(playerUnits) do
                            if pu.alive and pu._controlTimer <= 0 then
                                local dx = pu.lx - eu.lx
                                local dy = pu.ly - eu.ly
                                local d = math.sqrt(dx * dx + dy * dy)
                                if d < SOLO_ISOLATION_RANGE then
                                    -- 计算该兵种与最近友军的距离
                                    local minAllyDist = math.huge
                                    for _, ally in ipairs(playerUnits) do
                                        if ally.alive and ally.id ~= pu.id then
                                            local adx = ally.lx - pu.lx
                                            local ady = ally.ly - pu.ly
                                            local ad = math.sqrt(adx * adx + ady * ady)
                                            if ad < minAllyDist then minAllyDist = ad end
                                        end
                                    end
                                    if minAllyDist > bestIsolation then
                                        bestIsolation = minAllyDist
                                        bestPu = pu
                                    end
                                end
                            end
                        end
                        eu.target = bestPu  -- 可能为nil，会fallback到行军
                    elseif eu.type == "LOVE-R" and eu._loverTargetId then
                        -- LOVE-R: 尝试恢复锁定目标
                        for _, pu in ipairs(playerUnits) do
                            if pu.alive and pu.id == eu._loverTargetId then
                                eu.target = pu
                                break
                            end
                        end
                        if not eu.target then eu._loverTargetId = nil end
                    end

                    -- 通用索敌（SOLO fallback / LOVE-R 新锁定 / 默认）
                    -- P0-C4: 优先索引阻挡槽未满的 tank，已满则跳过 tank
                    if not eu.target then
                        local nearest = nil
                        local nearestDist = ENEMY_AGGRO_RANGE
                        for _, pu in ipairs(playerUnits) do
                            if pu.alive and pu._controlTimer <= 0 then
                                -- P0-C4: 跳过阻挡数已满的 tank
                                if pu.role == "tank" then
                                    local bc = tankBlockCounts[pu.id] or 0
                                    local maxBlock = TANK_BLOCK_COUNT + Talent.getIronWallBlockBonus()
                                    if bc >= maxBlock then
                                        goto skipTarget
                                    end
                                end
                                local dx = pu.lx - eu.lx
                                local dy = pu.ly - eu.ly
                                local d = math.sqrt(dx * dx + dy * dy)
                                if d < nearestDist then
                                    nearestDist = d
                                    nearest = pu
                                end
                                ::skipTarget::
                            end
                        end
                        if nearest then
                            eu.target = nearest
                            -- P0-C4: 更新阻挡计数
                            if nearest.role == "tank" then
                                tankBlockCounts[nearest.id] = (tankBlockCounts[nearest.id] or 0) + 1
                            end
                            -- LOVE-R: 锁定第一个遇到的目标
                            if eu.type == "LOVE-R" then
                                eu._loverTargetId = nearest.id
                            end
                        end
                    end
                end

                -- S6: IMSB 进入中央广场触发自爆
                if eu.type == "IMSB" and eu._imsbState == "normal" then
                    local crystalDist = math.sqrt(eu.lx * eu.lx + eu.ly * eu.ly)
                    if crystalDist < IMSB_TRIGGER_DIST then
                        eu._imsbState = "fusing"
                        eu._imsbTimer = 0
                        eu.target = nil
                        local sx, sy = M.logicToScreen(eu.lx, eu.ly)
                        M._addParticle(sx, sy - 20, "FUSE!", {255, 140, 0})
                        goto nextEnemy
                    end
                end

                -- 计算实际移速（恐慌加速 / ZZZZ起身加速 / BOSS阶段修正已在属性中）
                local moveSpeed = eu.speed
                if eu._panicTimer > 0 then
                    moveSpeed = moveSpeed * OHNO_PANIC_SPEED_MULT
                end
                if eu._zzzzBoostTimer > 0 then
                    moveSpeed = moveSpeed * ZZZZ_BOOST_SPEED_MULT
                end

                -- E07 冰冻新星：冻结中的敌人不能移动和攻击
                if eu._frozenTimer and eu._frozenTimer > 0 then
                    eu._frozenTimer = eu._frozenTimer - dt
                    goto nextEnemy
                end

                -- 移动行为
                if eu.target then
                    -- BUG-8: 追击目标（而非原地站着）
                    -- S6: SHIT 远程攻击——保持距离
                    if eu.type == "SHIT" then
                        local cdx = eu.target.lx - eu.lx
                        local cdy = eu.target.ly - eu.ly
                        local cdist = math.sqrt(cdx * cdx + cdy * cdy)
                        if cdist > SHIT_ATTACK_RANGE then
                            -- 走近到攻击范围
                            eu.lx = eu.lx + (cdx / cdist) * moveSpeed * ENEMY_CHASE_SPEED_MULT * dt
                            eu.ly = eu.ly + (cdy / cdist) * moveSpeed * ENEMY_CHASE_SPEED_MULT * dt
                        end
                        -- 在范围内不移动，远程攻击在 Section 2.8 处理
                    else
                        local cdx = eu.target.lx - eu.lx
                        local cdy = eu.target.ly - eu.ly
                        local cdist = math.sqrt(cdx * cdx + cdy * cdy)
                        if cdist > UNIT_R * 2 then
                            eu.lx = eu.lx + (cdx / cdist) * moveSpeed * ENEMY_CHASE_SPEED_MULT * dt
                            eu.ly = eu.ly + (cdy / cdist) * moveSpeed * ENEMY_CHASE_SPEED_MULT * dt
                        end
                    end
                else
                    -- 无目标：向水晶 (0,0) 行军
                    local dx = -eu.lx
                    local dy = -eu.ly
                    local dist = math.sqrt(dx * dx + dy * dy)
                    if dist > 1 then
                        -- S6: HHHH 随机偏转
                        if eu.type == "HHHH" then
                            eu._hhhhDirTimer = eu._hhhhDirTimer + dt
                            if eu._hhhhDirTimer >= HHHH_DIR_INTERVAL then
                                eu._hhhhDirTimer = 0
                                local angleDeg = HHHH_DIR_ANGLE_MIN + math.random() * (HHHH_DIR_ANGLE_MAX - HHHH_DIR_ANGLE_MIN)
                                if math.random() < 0.5 then angleDeg = -angleDeg end
                                eu._hhhhAngle = math.rad(angleDeg)
                            end
                            -- 在基础方向上叠加偏转
                            local baseAngle = math.atan(dy, dx)
                            local finalAngle = baseAngle + eu._hhhhAngle
                            eu.lx = eu.lx + math.cos(finalAngle) * moveSpeed * dt
                            eu.ly = eu.ly + math.sin(finalAngle) * moveSpeed * dt
                        -- S6: DRUNK 摇摆路径
                        elseif eu.type == "DRUNK" then
                            eu._drunkTime = eu._drunkTime + dt
                            -- 主方向朝水晶，叠加正弦横向摇摆
                            local baseAngle = math.atan(dy, dx)
                            local perpAngle = baseAngle + math.pi / 2
                            local wobble = math.sin(eu._drunkTime * DRUNK_WOBBLE_FREQ * 2 * math.pi + eu._drunkPhase) * DRUNK_WOBBLE_AMP
                            local wobbleDelta = math.cos(eu._drunkTime * DRUNK_WOBBLE_FREQ * 2 * math.pi + eu._drunkPhase) * DRUNK_WOBBLE_AMP * DRUNK_WOBBLE_FREQ * 2 * math.pi * dt
                            eu.lx = eu.lx + (dx / dist) * moveSpeed * dt + math.cos(perpAngle) * wobbleDelta
                            eu.ly = eu.ly + (dy / dist) * moveSpeed * dt + math.sin(perpAngle) * wobbleDelta
                        else
                            -- 默认：直线向水晶
                            eu.lx = eu.lx + (dx / dist) * moveSpeed * dt
                            eu.ly = eu.ly + (dy / dist) * moveSpeed * dt
                        end
                    end
                end
            end
        end
        ::nextEnemy::
    end

    -- 2.5 预处理：HoT tick / debuff 递减 / 隐身计时 / 光环重置 / S6 敌方debuff
    for _, pu in ipairs(playerUnits) do
        if pu.alive then
            -- S6: 敌方施加的 debuff 递减
            if pu._slowTimer > 0 then
                pu._slowTimer = pu._slowTimer - dt
                if pu._slowTimer <= 0 then pu._slowMult = 1.0 end
            end
            if pu._charmTimer > 0 then
                pu._charmTimer = pu._charmTimer - dt
            end
            if pu._controlTimer > 0 then
                pu._controlTimer = pu._controlTimer - dt
            end
            -- HoT tick（INFP 持续治疗）
            if pu.hotTimer > 0 then
                pu.hotTimer = pu.hotTimer - dt
                pu.hotTick = pu.hotTick - dt
                if pu.hotTick <= 0 then
                    pu.hotTick = HOT_TICK
                    pu.hp = math.min(pu.maxHp, pu.hp + pu.hotHealPerTick)
                    local hsx, hsy = M.logicToScreen(pu.lx, pu.ly)
                    M._addParticle(hsx, hsy - 15,
                        string.format("+%d", math.floor(pu.hotHealPerTick)), {100, 255, 100})
                end
                if pu.hotTimer <= 0 then
                    pu.hotTimer = 0
                    pu.hotHealPerTick = 0
                end
            end
            -- 每帧重置攻速加成（光环每帧重新判定）
            pu.aspdBonus = 0
            -- ISFP 隐身计时
            if pu.stealthActive then
                pu.stealthRemain = pu.stealthRemain - dt
                if pu.stealthRemain <= 0 then
                    pu.stealthActive = false
                    pu.sneakNextAttack = true  -- 隐身结束，下次攻击是偷袭
                    pu.stealthTimer = ISFP_STEALTH_COOLDOWN
                end
            else
                pu.stealthTimer = pu.stealthTimer - dt
                if pu.type == "ISFP" and pu.stealthTimer <= 0 then
                    pu.stealthActive = true
                    pu.stealthRemain = ISFP_STEALTH_DURATION
                end
            end
        end
    end
    -- debuff 递减（敌人身上的 ENTP 削弱）
    for _, eu in ipairs(enemyUnits) do
        if eu.alive and eu.debuffTimer and eu.debuffTimer > 0 then
            eu.debuffTimer = eu.debuffTimer - dt
        end
    end

    -- 2.5b 克隆分身倒计时（E09 分身术）
    for i = #playerUnits, 1, -1 do
        local pu = playerUnits[i]
        if pu.alive and pu._cloneTimer then
            pu._cloneTimer = pu._cloneTimer - dt
            if pu._cloneTimer <= 0 then
                pu.alive = false
                local sx, sy = M.logicToScreen(pu.lx, pu.ly)
                M._addParticle(sx, sy, "POOF!", {180, 120, 255})
            end
        end
    end

    -- 2.5c 冰冻新星计时（E07）
    if Talent.hasFrostNova() then
        if frostNovaActive_ > 0 then
            frostNovaActive_ = frostNovaActive_ - dt
            if frostNovaActive_ <= 0 then
                -- 冻结结束：解冻所有敌人
                for _, eu in ipairs(enemyUnits) do
                    if eu.alive then eu._frozenTimer = nil end
                end
            end
        else
            frostNovaTimer_ = frostNovaTimer_ + dt
            if frostNovaTimer_ >= FROST_NOVA_CD then
                frostNovaTimer_ = 0
                frostNovaActive_ = FROST_NOVA_DUR
                -- 冻结所有敌人
                for _, eu in ipairs(enemyUnits) do
                    if eu.alive then
                        eu._frozenTimer = FROST_NOVA_DUR
                        local sx, sy = M.logicToScreen(eu.lx, eu.ly)
                        M._addParticle(sx, sy - 15, "FROZEN!", {100, 200, 255})
                    end
                end
            end
        end
    end

    -- 2.6 support 光环应用（ENFJ 攻速 / INFJ 护盾）
    for _, pu in ipairs(playerUnits) do
        if pu.alive and pu.role == "support" then
            -- INFJ 护盾冷却
            if pu.type == "INFJ" then
                pu.auraCooldown = pu.auraCooldown - dt
            end
            -- 扫描光环范围内友军
            for _, ally in ipairs(playerUnits) do
                if ally.alive and ally.id ~= pu.id then
                    local dx = ally.lx - pu.lx
                    local dy = ally.ly - pu.ly
                    local d = math.sqrt(dx * dx + dy * dy)
                    if d <= AURA_RANGE then
                        if pu.type == "ENFJ" then
                            -- 攻速 +20%
                            ally.aspdBonus = math.max(ally.aspdBonus, ENFJ_ASPEED_BONUS)
                        elseif pu.type == "INFJ" and pu.auraCooldown <= 0 then
                            -- 刷新护盾（不叠加，覆盖）
                            if ally.shield <= 0 then
                                local shieldVal = pu.dps * INFJ_SHIELD_MULT
                                ally.shield = shieldVal
                                ally.shieldMax = shieldVal
                            end
                        end
                    end
                end
            end
            -- INFJ 护盾冷却重置
            if pu.type == "INFJ" and pu.auraCooldown <= 0 then
                pu.auraCooldown = INFJ_SHIELD_COOLDOWN
            end
        end
    end

    -- ========================================================================
    -- 2.6b P1-C: 水晶光环回血（距水晶中心 < CRYSTAL_HEAL_RADIUS 的友军被动回复）
    -- ========================================================================
    for _, pu in ipairs(playerUnits) do
        if pu.alive and not pu._cloneTimer then  -- 克隆体不享受光环
            local d = math.sqrt(pu.lx * pu.lx + pu.ly * pu.ly)  -- 水晶在逻辑(0,0)
            if d <= CRYSTAL_HEAL_RADIUS then
                local healAmt = pu.maxHp * CRYSTAL_HEAL_RATE * dt
                local oldHp = pu.hp
                pu.hp = math.min(pu.hp + healAmt, pu.maxHp)
                local actual = pu.hp - oldHp
                if actual > 0.5 then
                    -- 每1秒飘一次绿色+号（避免每帧刷屏）
                    pu._auraHealAccum = (pu._auraHealAccum or 0) + actual
                    pu._auraHealTimer = (pu._auraHealTimer or 0) + dt
                    if pu._auraHealTimer >= 1.0 then
                        local sx, sy = M.logicToScreen(pu.lx, pu.ly)
                        M._addParticle(sx, sy - 10,
                            string.format("+%d", math.floor(pu._auraHealAccum)),
                            {100, 255, 130})
                        pu._auraHealAccum = 0
                        pu._auraHealTimer = 0
                    end
                end
            end
        end
    end

    -- ========================================================================
    -- 2.7 S6: 敌人周期技能（控制/辅助）
    -- ========================================================================
    for _, eu in ipairs(enemyUnits) do
        if eu.alive and eu._spawnTimer and eu._spawnTimer >= (eu._spawnDuration or 0.4) then
            eu.specialTimer = eu.specialTimer + dt

            -- JOKER: 嘲讽减速（每8s对范围内我方施加减速）
            if eu.type == "JOKER" and eu.specialTimer >= JOKER_TAUNT_CD then
                eu.specialTimer = 0
                for _, pu in ipairs(playerUnits) do
                    if pu.alive then
                        local dx = pu.lx - eu.lx
                        local dy = pu.ly - eu.ly
                        local d = math.sqrt(dx * dx + dy * dy)
                        if d <= JOKER_TAUNT_RADIUS then
                            -- IMFW/BOSS 免疫控制
                            if pu._controlTimer <= 0 and pu._charmTimer <= 0 then
                                pu._slowTimer = JOKER_SLOW_DURATION
                                pu._slowMult = 1.0 - JOKER_SLOW_PCT  -- 0.6
                                local sx, sy = M.logicToScreen(pu.lx, pu.ly)
                                M._addParticle(sx, sy - 15, "SLOW!", {150, 100, 255})
                            end
                        end
                    end
                end
                local sx, sy = M.logicToScreen(eu.lx, eu.ly)
                M._addParticle(sx, sy - 20, "TAUNT!", {200, 100, 255})
            end

            -- CTRL: 叛变（每12s控制范围内1个随机我方兵种）
            if eu.type == "CTRL" and eu.specialTimer >= CTRL_CONTROL_CD then
                eu.specialTimer = 0
                local candidates = {}
                for _, pu in ipairs(playerUnits) do
                    if pu.alive and pu._controlTimer <= 0 and pu._charmTimer <= 0 then
                        local dx = pu.lx - eu.lx
                        local dy = pu.ly - eu.ly
                        local d = math.sqrt(dx * dx + dy * dy)
                        if d <= CTRL_CONTROL_RADIUS then
                            table.insert(candidates, pu)
                        end
                    end
                end
                if #candidates > 0 then
                    local victim = candidates[math.random(1, #candidates)]
                    victim._controlTimer = CTRL_CONTROL_DURATION
                    local sx, sy = M.logicToScreen(victim.lx, victim.ly)
                    M._addParticle(sx, sy - 15, "CTRL!", {255, 50, 200})
                end
            end

            -- SEXY: 魅惑（每10s对范围内DPS最高的1个我方施加魅惑）
            if eu.type == "SEXY" and eu.specialTimer >= SEXY_CHARM_CD then
                eu.specialTimer = 0
                local bestPu = nil
                local bestDps = -1
                for _, pu in ipairs(playerUnits) do
                    if pu.alive and pu._charmTimer <= 0 and pu._controlTimer <= 0 then
                        local dx = pu.lx - eu.lx
                        local dy = pu.ly - eu.ly
                        local d = math.sqrt(dx * dx + dy * dy)
                        if d <= SEXY_CHARM_RADIUS and pu.dps > bestDps then
                            bestDps = pu.dps
                            bestPu = pu
                        end
                    end
                end
                if bestPu then
                    bestPu._charmTimer = SEXY_CHARM_DURATION
                    local sx, sy = M.logicToScreen(bestPu.lx, bestPu.ly)
                    M._addParticle(sx, sy - 15, "CHARM!", {255, 100, 200})
                end
            end

            -- MUM: 治疗友军（每3s回复范围内HP最低的1个友方敌人）
            if eu.type == "MUM" and eu.specialTimer >= MUM_HEAL_CD then
                eu.specialTimer = 0
                local healTarget = nil
                local lowestPct = 1.0
                for _, ally in ipairs(enemyUnits) do
                    if ally.alive and ally.id ~= eu.id then
                        local dx = ally.lx - eu.lx
                        local dy = ally.ly - eu.ly
                        local d = math.sqrt(dx * dx + dy * dy)
                        if d <= MUM_HEAL_RADIUS then
                            local pct = ally.hp / ally.maxHp
                            if pct < 1.0 and pct < lowestPct then
                                lowestPct = pct
                                healTarget = ally
                            end
                        end
                    end
                end
                if healTarget then
                    local healAmt = healTarget.maxHp * MUM_HEAL_PCT
                    healTarget.hp = math.min(healTarget.maxHp, healTarget.hp + healAmt)
                    local sx, sy = M.logicToScreen(healTarget.lx, healTarget.ly)
                    M._addParticle(sx, sy - 15,
                        string.format("+%d", math.floor(healAmt)), {100, 255, 100})
                end
            end

            -- THIN-K: 加护盾（每5s为范围内所有友方敌人加护盾）
            if eu.type == "THIN-K" and eu.specialTimer >= THINK_SHIELD_CD then
                eu.specialTimer = 0
                for _, ally in ipairs(enemyUnits) do
                    if ally.alive and ally.id ~= eu.id then
                        local dx = ally.lx - eu.lx
                        local dy = ally.ly - eu.ly
                        local d = math.sqrt(dx * dx + dy * dy)
                        if d <= THINK_SHIELD_RADIUS and (ally.shield <= 0) then
                            local shieldVal = ally.maxHp * THINK_SHIELD_PCT
                            ally.shield = shieldVal
                            local sx, sy = M.logicToScreen(ally.lx, ally.ly)
                            M._addParticle(sx, sy - 15, "SHIELD", {100, 180, 255})
                        end
                    end
                end
                local sx, sy = M.logicToScreen(eu.lx, eu.ly)
                M._addParticle(sx, sy - 20, "THINK!", {100, 180, 255})
            end
        end
    end

    -- ========================================================================
    -- 2.8 S6: SHIT远程攻击 + FUCK自损（在敌人追击目标时触发）
    -- ========================================================================
    for _, eu in ipairs(enemyUnits) do
        if eu.alive and eu.target and eu.target.alive then
            -- SHIT: 远程攻击+减速（在SHIT_ATTACK_RANGE内且有目标时）
            if eu.type == "SHIT" then
                local dx = eu.target.lx - eu.lx
                local dy = eu.target.ly - eu.ly
                local d = math.sqrt(dx * dx + dy * dy)
                if d <= SHIT_ATTACK_RANGE then
                    eu.attackTimer = eu.attackTimer + dt
                    if eu.attackTimer >= 0.5 then
                        eu.attackTimer = 0
                        local dmg = eu.dps * 0.5
                        -- R10 铁壁：tank 被攻击减伤
                        if eu.target.role == "tank" then
                            local ironReduce = Talent.getIronWallDmgReduce()
                            if ironReduce > 0 then dmg = dmg * (1.0 - ironReduce) end
                        end
                        local preDmg = dmg
                        -- 先扣护盾
                        if eu.target.shield > 0 then
                            if dmg <= eu.target.shield then
                                eu.target.shield = eu.target.shield - dmg
                                dmg = 0
                            else
                                dmg = dmg - eu.target.shield
                                eu.target.shield = 0
                            end
                        end
                        eu.target.hp = eu.target.hp - dmg
                        -- N12 荆棘甲反伤
                        local thornR = Talent.getThornRatio()
                        if thornR > 0 and preDmg > 0 then
                            local td = preDmg * thornR
                            eu.hp = eu.hp - td
                            local tsx, tsy = M.logicToScreen(eu.lx, eu.ly)
                            M._addParticle(tsx, tsy - 15,
                                string.format("-%d", math.floor(td)), {80, 200, 80})
                            if eu.hp <= 0 then
                                eu.alive = false
                                battleStats.kills = battleStats.kills + 1
                            end
                        end
                        -- 附加减速 debuff
                        eu.target._slowTimer = SHIT_SLOW_DURATION
                        eu.target._slowMult = 1.0 - SHIT_SLOW_PCT  -- 0.8
                        local sx, sy = M.logicToScreen(eu.target.lx, eu.target.ly)
                        M._addParticle(sx, sy - 15,
                            string.format("-%d", math.floor(dmg)), {180, 140, 60})
                        if eu.target.hp <= 0 then
                            eu.target.alive = false
                            eu.target = nil
                        end
                    end
                end
            end

            -- FUCK: 自损（每次攻击扣自身3% maxHP）
            if eu.type == "FUCK" and eu.target and eu.target.alive then
                -- FUCK 攻击间隔减半 (0.25s)
                eu.attackTimer = eu.attackTimer + dt
                if eu.attackTimer >= 0.25 then
                    eu.attackTimer = 0
                    local dmg = eu.dps * 0.25  -- 半间隔伤害
                    -- R10 铁壁减伤
                    if eu.target.role == "tank" then
                        local ironReduce = Talent.getIronWallDmgReduce()
                        if ironReduce > 0 then dmg = dmg * (1.0 - ironReduce) end
                    end
                    local preDmg = dmg
                    -- 先扣目标护盾
                    if eu.target.shield > 0 then
                        if dmg <= eu.target.shield then
                            eu.target.shield = eu.target.shield - dmg
                            dmg = 0
                        else
                            dmg = dmg - eu.target.shield
                            eu.target.shield = 0
                        end
                    end
                    eu.target.hp = eu.target.hp - dmg
                    -- N12 荆棘甲反伤
                    local thornR2 = Talent.getThornRatio()
                    if thornR2 > 0 and preDmg > 0 then
                        local td = preDmg * thornR2
                        eu.hp = eu.hp - td  -- 和自损叠加
                    end
                    -- 自损
                    local selfDmg = eu.maxHp * FUCK_SELF_DMG_PCT
                    eu.hp = eu.hp - selfDmg
                    eu._fuckSelfDmgAcc = eu._fuckSelfDmgAcc + selfDmg
                    if eu.target.hp <= 0 then
                        eu.target.alive = false
                        eu.target = nil
                    end
                    if eu.hp <= 0 then
                        eu.alive = false
                        -- FUCK 自损死亡：不触发击杀奖励
                        local sx, sy = M.logicToScreen(eu.lx, eu.ly)
                        M._addParticle(sx, sy, "SELF-KO", {255, 100, 0})
                    end
                end
            end
        end
    end

    -- ========================================================================
    -- 3. 我方兵种角色分化AI（S5 v2: 6 定位差异化行为）
    -- BUG-8: deploying 单位也参与被动战斗
    -- ========================================================================
    for _, pu in ipairs(playerUnits) do
        if not pu.alive then goto nextPlayer end

        -- S6: charm 魅惑——无法攻击，原地发呆
        if pu._charmTimer > 0 then
            pu.state = "charmed"
            pu.target = nil
            -- [fix] 魅惑期间：允许正在攻击本单位的敌人继续造成伤害（否则双方原地摇摆谁也不打）
            if not pu.stealthActive then
                for _, eu in ipairs(enemyUnits) do
                    if eu.alive and eu.target and eu.target.id == pu.id
                        and eu.type ~= "SHIT" and eu.type ~= "FUCK" then
                        eu.attackTimer = eu.attackTimer + dt
                        if eu.attackTimer >= 0.5 and eu.alive then
                            eu.attackTimer = 0
                            local dmg = eu.dps * 0.5
                            if eu.type == "MONK" then
                                local missingPct = 1.0 - (eu.hp / eu.maxHp)
                                dmg = dmg * (1.0 + MONK_BERSERK_MULT * missingPct)
                            end
                            if pu.role == "tank" then
                                local ironReduce = Talent.getIronWallDmgReduce()
                                if ironReduce > 0 then dmg = dmg * (1.0 - ironReduce) end
                            end
                            local preDmg = dmg
                            if eu.type == "DIOR-S" then
                                pu.hp = pu.hp - dmg
                            else
                                if pu.shield > 0 then
                                    if dmg <= pu.shield then
                                        pu.shield = pu.shield - dmg; dmg = 0
                                    else
                                        dmg = dmg - pu.shield; pu.shield = 0
                                    end
                                end
                                pu.hp = pu.hp - dmg
                            end
                            local thornRatio = Talent.getThornRatio()
                            if thornRatio > 0 and preDmg > 0 then
                                eu.hp = eu.hp - preDmg * thornRatio
                                if eu.hp <= 0 then
                                    eu.alive = false
                                    battleStats.kills = battleStats.kills + 1
                                end
                            end
                            if pu.hp <= 0 then pu.alive = false; eu.target = nil end
                        end
                        break
                    end
                end
            end
            goto nextPlayer
        end

        -- S6: control 叛变——攻击友军
        if pu._controlTimer > 0 then
            pu.state = "controlled"
            -- 每 0.5s 攻击范围内一个随机友军
            pu.attackTimer = pu.attackTimer + dt
            if pu.attackTimer >= 0.5 then
                pu.attackTimer = 0
                local allies = {}
                for _, ally in ipairs(playerUnits) do
                    if ally.alive and ally.id ~= pu.id then
                        local dx = ally.lx - pu.lx
                        local dy = ally.ly - pu.ly
                        local d = math.sqrt(dx * dx + dy * dy)
                        if d <= pu.attackRange then
                            table.insert(allies, ally)
                        end
                    end
                end
                if #allies > 0 then
                    local victim = allies[math.random(1, #allies)]
                    local dmg = pu.dps * 0.5
                    victim.hp = victim.hp - dmg
                    local sx, sy = M.logicToScreen(victim.lx, victim.ly)
                    M._addParticle(sx, sy - 15,
                        string.format("-%d", math.floor(dmg)), {255, 50, 200})
                    if victim.hp <= 0 then victim.alive = false end
                end
            end
            -- [fix] 叛变期间：允许正在攻击本单位的敌人继续造成伤害（否则双方原地摇摆谁也不打）
            if not pu.stealthActive then
                for _, eu in ipairs(enemyUnits) do
                    if eu.alive and eu.target and eu.target.id == pu.id
                        and eu.type ~= "SHIT" and eu.type ~= "FUCK" then
                        eu.attackTimer = eu.attackTimer + dt
                        if eu.attackTimer >= 0.5 and eu.alive then
                            eu.attackTimer = 0
                            local dmg = eu.dps * 0.5
                            if eu.type == "MONK" then
                                local missingPct = 1.0 - (eu.hp / eu.maxHp)
                                dmg = dmg * (1.0 + MONK_BERSERK_MULT * missingPct)
                            end
                            if pu.role == "tank" then
                                local ironReduce = Talent.getIronWallDmgReduce()
                                if ironReduce > 0 then dmg = dmg * (1.0 - ironReduce) end
                            end
                            local preDmg = dmg
                            if eu.type == "DIOR-S" then
                                pu.hp = pu.hp - dmg
                            else
                                if pu.shield > 0 then
                                    if dmg <= pu.shield then
                                        pu.shield = pu.shield - dmg; dmg = 0
                                    else
                                        dmg = dmg - pu.shield; pu.shield = 0
                                    end
                                end
                                pu.hp = pu.hp - dmg
                            end
                            local thornRatio = Talent.getThornRatio()
                            if thornRatio > 0 and preDmg > 0 then
                                eu.hp = eu.hp - preDmg * thornRatio
                                if eu.hp <= 0 then
                                    eu.alive = false
                                    battleStats.kills = battleStats.kills + 1
                                end
                            end
                            if pu.hp <= 0 then pu.alive = false; eu.target = nil end
                        end
                        break
                    end
                end
            end
            goto nextPlayer
        end

        local isDeploying = (pu.state == "deploying")
        local role = pu.role
        local atkRange = pu.attackRange
        local detectMult = ROLE_DETECT_MULT[role] or 2.0

        -- ── 辅助：判断敌人是否已出生可交互 ──
        local function isEnemyReady(eu)
            return eu.alive
                and not (eu._spawnDelay and eu._spawnDelay > 0)
                and not (eu._spawnTimer and eu._spawnTimer < eu._spawnDuration)
        end

        -- ================================================================
        -- healer 特殊分支：优先治疗友军
        -- ================================================================
        if role == "healer" and not isDeploying then
            -- 扫描范围内 HP% 最低的受伤友军
            local healTarget = nil
            local lowestPct = 1.0
            for _, ally in ipairs(playerUnits) do
                if ally.alive and ally.id ~= pu.id then
                    local dx = ally.lx - pu.lx
                    local dy = ally.ly - pu.ly
                    local d = math.sqrt(dx * dx + dy * dy)
                    local pct = ally.hp / ally.maxHp
                    if d <= atkRange and pct < 1.0 and pct < lowestPct then
                        lowestPct = pct
                        healTarget = ally
                    end
                end
            end

            if healTarget then
                -- 治疗模式
                pu.state = "healing"
                pu.target = healTarget
                pu.attackTimer = pu.attackTimer + dt
                local interval = 0.5 * (1.0 - pu.aspdBonus)
                if pu.attackTimer >= interval then
                    pu.attackTimer = 0
                    local healAmt = pu.dps * 0.5 * HEAL_EFFICIENCY
                    if pu.type == "INFP" then
                        -- INFP: HoT（刷新持续时间，不叠加）
                        healTarget.hotTimer = HOT_DURATION
                        healTarget.hotTick = HOT_TICK
                        healTarget.hotHealPerTick = healAmt / (HOT_DURATION / HOT_TICK)
                        local sx, sy = M.logicToScreen(healTarget.lx, healTarget.ly)
                        M._addParticle(sx, sy - 15,
                            string.format("+%d", math.floor(healTarget.hotHealPerTick)), {100, 255, 100})
                    else
                        -- ESFJ: 瞬间治疗
                        healTarget.hp = math.min(healTarget.maxHp, healTarget.hp + healAmt)
                        local sx, sy = M.logicToScreen(healTarget.lx, healTarget.ly)
                        M._addParticle(sx, sy - 15,
                            string.format("+%d", math.floor(healAmt)), {100, 255, 100})
                    end
                end
                goto nextPlayer
            end
            -- 无受伤友军 → 降级为低效攻击（继续往下走通用战斗逻辑，DPS×0.3）
        end

        -- ================================================================
        -- 通用目标选择（按角色分化策略）
        -- ================================================================
        local bestEnemy = nil
        local bestScore = math.huge  -- 越小越优先

        for _, eu in ipairs(enemyUnits) do
            if isEnemyReady(eu) then
                local dx = pu.lx - eu.lx
                local dy = pu.ly - eu.ly
                local dist = math.sqrt(dx * dx + dy * dy)

                if role == "assault" then
                    -- 最近的敌人
                    if dist < bestScore then
                        bestScore = dist
                        bestEnemy = eu
                    end
                elseif role == "tank" then
                    -- 最靠近水晶的敌人（dist to origin 最小）
                    local crystalDist = math.sqrt(eu.lx * eu.lx + eu.ly * eu.ly)
                    if crystalDist < bestScore then
                        bestScore = crystalDist
                        bestEnemy = eu
                    end
                elseif role == "ranged" then
                    -- 血量最低的敌人（优先收割残血）
                    if eu.hp < bestScore then
                        bestScore = eu.hp
                        bestEnemy = eu
                    end
                elseif role == "healer" then
                    -- 无受伤友军时的低效攻击：最近的敌人
                    if dist < bestScore then
                        bestScore = dist
                        bestEnemy = eu
                    end
                elseif role == "support" then
                    -- 最近的敌人（低 DPS 顺便打）
                    if dist < bestScore then
                        bestScore = dist
                        bestEnemy = eu
                    end
                elseif role == "special" then
                    if pu.type == "ENTP" then
                        -- HP 最高的敌人（配合集火）
                        local score = -eu.hp  -- 负数使 HP 高的优先
                        if score < bestScore then
                            bestScore = score
                            bestEnemy = eu
                        end
                    else
                        -- ISFP: 最近的敌人
                        if dist < bestScore then
                            bestScore = dist
                            bestEnemy = eu
                        end
                    end
                end
            end
        end

        -- 计算选中目标的实际距离
        local targetDist = math.huge
        if bestEnemy then
            local dx = pu.lx - bestEnemy.lx
            local dy = pu.ly - bestEnemy.ly
            targetDist = math.sqrt(dx * dx + dy * dy)
        end

        -- ================================================================
        -- 战斗 / 追击 / 风筝 / 游荡 行为
        -- ================================================================
        if bestEnemy and targetDist < atkRange then
            -- ── 在攻击范围内：战斗 ──
            if not isDeploying then
                pu.state = "fighting"
            end
            pu.target = bestEnemy
            bestEnemy.target = pu

            -- ranged 风筝：敌人太近则后退
            if role == "ranged" and not isDeploying and targetDist < RANGED_KITE_DIST then
                local dx = pu.lx - bestEnemy.lx
                local dy = pu.ly - bestEnemy.ly
                local dist = math.sqrt(dx * dx + dy * dy)
                if dist > 0 then
                    local kiteSpd = pu.speed * 0.6 * (pu._slowMult or 1.0) * dt
                    local newX = pu.lx + (dx / dist) * kiteSpd
                    local newY = pu.ly + (dy / dist) * kiteSpd
                    newX, newY = clampToUnlockedArea(newX, newY)
                    newX, newY = avoidCrystal(newX, newY)
                    pu.lx = newX
                    pu.ly = newY
                end
            end

            -- 攻击计时（含攻速加成）
            pu.attackTimer = pu.attackTimer + dt
            local interval = 0.5 * (1.0 - pu.aspdBonus)

            if pu.attackTimer >= interval then
                pu.attackTimer = 0

                -- 计算伤害
                local dmg = pu.dps * 0.5
                -- healer 低效攻击
                if role == "healer" then
                    dmg = dmg * HEALER_LOW_DPS_MULT
                end
                -- support 低效攻击
                if role == "support" then
                    dmg = dmg * SUPPORT_LOW_DPS_MULT
                end
                -- ISFP 偷袭加成
                if pu.sneakNextAttack then
                    dmg = dmg * ISFP_SNEAK_DMG_MULT
                    pu.sneakNextAttack = false
                    local sx, sy = M.logicToScreen(bestEnemy.lx, bestEnemy.ly)
                    M._addParticle(sx, sy - 25, "SNEAK!", {255, 180, 0})
                end
                -- ENTP 削弱 debuff：受伤加深
                if bestEnemy.debuffTimer and bestEnemy.debuffTimer > 0 then
                    dmg = dmg * (1.0 + ENTP_DEBUFF_EXTRA_DMG)
                end

                -- N11 弹幕强化：远程双发（每发0.6倍伤害，总伤1.2倍）
                local doubleShot = (role == "ranged") and Talent.hasDoubleShot()
                if doubleShot then
                    dmg = dmg * 0.6  -- 单发伤害降低，但打两次
                end

                -- S6: FAKE 首次受击揭露
                if bestEnemy.type == "FAKE" and not bestEnemy._fakeRevealed and bestEnemy._fakeDisguise then
                    bestEnemy._fakeRevealed = true
                    bestEnemy._fakeDisguise = nil
                    local fsx, fsy = M.logicToScreen(bestEnemy.lx, bestEnemy.ly)
                    M._addParticle(fsx, fsy - 20, "EXPOSED!", {160, 160, 160})
                end

                -- S6: WOC 闪避（30%概率伤害归零）
                if bestEnemy.type == "WOC" and math.random() < WOC_DODGE_CHANCE then
                    dmg = 0
                    local dsx, dsy = M.logicToScreen(bestEnemy.lx, bestEnemy.ly)
                    M._addParticle(dsx, dsy - 15, "MISS", {200, 200, 200})
                end

                -- 先扣护盾再扣 HP
                if bestEnemy.shield and bestEnemy.shield > 0 then
                    if dmg <= bestEnemy.shield then
                        bestEnemy.shield = bestEnemy.shield - dmg
                        dmg = 0
                    else
                        dmg = dmg - bestEnemy.shield
                        bestEnemy.shield = 0
                    end
                end
                bestEnemy.hp = bestEnemy.hp - dmg
                combatHitThisFrame_ = true
                battleStats.totalDamage = battleStats.totalDamage + dmg

                -- VFX 命中详细数据（供 VFXRenderer 消费）
                table.insert(combatHits_, {
                    ax = pu.lx,  ay = pu.ly,   -- 攻击者逻辑坐标
                    tx = bestEnemy.lx, ty = bestEnemy.ly,  -- 目标逻辑坐标
                    dmg = dmg,
                    role = pu.role or "assault",
                    isCrit = false,  -- 预留暴击扩展
                    isKill = bestEnemy.hp <= 0,
                    targetIsEnemy = true,
                })

                -- ENTP 附加削弱 debuff
                if pu.type == "ENTP" then
                    bestEnemy.debuffTimer = ENTP_DEBUFF_DURATION
                end

                -- N11 双发第二击
                if doubleShot and bestEnemy.alive then
                    local dmg2 = dmg  -- 同等伤害的第二发
                    if bestEnemy.shield and bestEnemy.shield > 0 then
                        if dmg2 <= bestEnemy.shield then
                            bestEnemy.shield = bestEnemy.shield - dmg2
                            dmg2 = 0
                        else
                            dmg2 = dmg2 - bestEnemy.shield
                            bestEnemy.shield = 0
                        end
                    end
                    bestEnemy.hp = bestEnemy.hp - dmg2
                    battleStats.totalDamage = battleStats.totalDamage + dmg2
                    table.insert(combatHits_, {
                        ax = pu.lx, ay = pu.ly,
                        tx = bestEnemy.lx, ty = bestEnemy.ly,
                        dmg = dmg2, role = pu.role or "assault",
                        isCrit = false, isKill = bestEnemy.hp <= 0,
                        targetIsEnemy = true,
                    })
                end

                -- R09 连锁闪电：攻击跳跃到附近敌人
                local chainTargets = Talent.getChainTargets()
                if chainTargets > 0 and dmg > 0 then
                    local chainDmg = dmg * Talent.getChainDmgRatio()
                    local chainRange = 80  -- 逻辑距离跳跃范围
                    local lastX, lastY = bestEnemy.lx, bestEnemy.ly
                    local chained = { [bestEnemy.id] = true }
                    for _ = 1, chainTargets do
                        local bestChain, bestChainDist = nil, chainRange + 1
                        for _, eu2 in ipairs(enemyUnits) do
                            if eu2.alive and not chained[eu2.id] then
                                local cdx = eu2.lx - lastX
                                local cdy = eu2.ly - lastY
                                local cd = math.sqrt(cdx * cdx + cdy * cdy)
                                if cd < bestChainDist then
                                    bestChain = eu2
                                    bestChainDist = cd
                                end
                            end
                        end
                        if not bestChain then break end
                        chained[bestChain.id] = true
                        bestChain.hp = bestChain.hp - chainDmg
                        battleStats.totalDamage = battleStats.totalDamage + chainDmg
                        local csx, csy = M.logicToScreen(bestChain.lx, bestChain.ly)
                        M._addParticle(csx, csy - 15,
                            string.format("-%d⚡", math.floor(chainDmg)), {120, 180, 255})
                        table.insert(combatHits_, {
                            ax = lastX, ay = lastY,
                            tx = bestChain.lx, ty = bestChain.ly,
                            dmg = chainDmg, role = "chain",
                            isCrit = false, isKill = bestChain.hp <= 0,
                            targetIsEnemy = true,
                        })
                        if bestChain.hp <= 0 then
                            bestChain.alive = false
                            battleStats.kills = battleStats.kills + 1
                            M._addParticle(csx, csy, "KILL!", {255, 80, 80})
                            -- 连锁击杀也触发灵魂收割
                            if Talent.hasSoulReap() then
                                if Talent.addSoulReapEnergy(1) then
                                    -- AOE 在下方统一处理
                                end
                            end
                        end
                        lastX, lastY = bestChain.lx, bestChain.ly
                    end
                end

                -- 伤害数字特效
                local sx, sy = M.logicToScreen(bestEnemy.lx, bestEnemy.ly)
                M._addParticle(sx, sy - 15,
                    string.format("-%d", math.floor(dmg)), {255, 255, 100})

                if bestEnemy.hp <= 0 then
                    -- S6: ZZZZ 假死触发（HP<30%首次触发，不是真正死亡）
                    if bestEnemy.type == "ZZZZ" and not bestEnemy._zzzzFeigned then
                        bestEnemy._zzzzFeigned = true
                        bestEnemy._zzzzFeignTimer = ZZZZ_FEIGN_DURATION
                        bestEnemy.hp = 1  -- 保留1HP，假死状态
                        pu.target = nil
                        if not isDeploying then pu.state = "idle" end
                        M._addParticle(sx, sy, "FEIGN!", {180, 180, 180})
                    else
                        bestEnemy.alive = false
                        bestEnemy._siegingCrystal = false
                        pu.target = nil
                        if not isDeploying then
                            pu.state = "idle"
                        end
                        handleEnemyKill(bestEnemy)
                    end
                end
            end

            -- 敌人反击（隐身单位不被攻击；SHIT/FUCK在2.8已处理；围攻水晶的敌人不反击）
            if not pu.stealthActive
                and bestEnemy.type ~= "SHIT"
                and bestEnemy.type ~= "FUCK"
                and not bestEnemy._siegingCrystal then
                bestEnemy.attackTimer = bestEnemy.attackTimer + dt
                if bestEnemy.attackTimer >= 0.5 and bestEnemy.alive then
                    bestEnemy.attackTimer = 0
                    local dmg = bestEnemy.dps * 0.5
                    -- S6: MONK 狂暴——HP越低DPS越高
                    if bestEnemy.type == "MONK" then
                        local missingPct = 1.0 - (bestEnemy.hp / bestEnemy.maxHp)
                        dmg = dmg * (1.0 + MONK_BERSERK_MULT * missingPct)
                    end
                    -- R10 铁壁：tank 被攻击减伤
                    if role == "tank" then
                        local ironReduce = Talent.getIronWallDmgReduce()
                        if ironReduce > 0 then
                            dmg = dmg * (1.0 - ironReduce)
                        end
                    end
                    -- S6: DIOR-S 真伤——无视护盾直接扣HP
                    local preDmg = dmg  -- 记录反伤前的伤害
                    if bestEnemy.type == "DIOR-S" then
                        -- 跳过护盾，直接扣HP
                        pu.hp = pu.hp - dmg
                    else
                        -- 先扣护盾
                        if pu.shield > 0 then
                            if dmg <= pu.shield then
                                pu.shield = pu.shield - dmg
                                dmg = 0
                            else
                                dmg = dmg - pu.shield
                                pu.shield = 0
                            end
                        end
                        pu.hp = pu.hp - dmg
                    end
                    -- N12 荆棘甲：反弹伤害给攻击者
                    local thornRatio = Talent.getThornRatio()
                    if thornRatio > 0 and preDmg > 0 then
                        local thornDmg = preDmg * thornRatio
                        bestEnemy.hp = bestEnemy.hp - thornDmg
                        local tsx, tsy = M.logicToScreen(bestEnemy.lx, bestEnemy.ly)
                        M._addParticle(tsx, tsy - 15,
                            string.format("-%d🌿", math.floor(thornDmg)), {80, 200, 80})
                        if bestEnemy.hp <= 0 then
                            bestEnemy.alive = false
                            battleStats.kills = battleStats.kills + 1
                            M._addParticle(tsx, tsy, "KILL!", {255, 80, 80})
                        end
                    end
                    if pu.hp <= 0 then
                        pu.alive = false
                        bestEnemy.target = nil
                    end
                end
            end

        elseif not isDeploying and bestEnemy and targetDist < atkRange * detectMult then
            -- ── 检测范围内：追击 / 拦截 ──
            if role == "tank" then
                -- P0-C1: Tank 拦截行为 — 移动到敌人和水晶之间的拦截点
                pu.state = "moving"
                pu.target = bestEnemy
                local interceptFactor = 0.7  -- 拦截点在敌人→水晶路径的 70% 位置
                local goalX = bestEnemy.lx * interceptFactor
                local goalY = bestEnemy.ly * interceptFactor
                local gdx = goalX - pu.lx
                local gdy = goalY - pu.ly
                local gDist = math.sqrt(gdx * gdx + gdy * gdy)
                if gDist > 3 then  -- 距拦截点超过3px才移动
                    local moveSpd = pu.speed * 0.6 * (pu._slowMult or 1.0) * dt
                    local newX = pu.lx + (gdx / gDist) * moveSpd
                    local newY = pu.ly + (gdy / gDist) * moveSpd
                    newX, newY = clampToUnlockedArea(newX, newY)
                    newX, newY = avoidCrystal(newX, newY)
                    pu.lx = newX
                    pu.ly = newY
                else
                    pu.state = "idle"  -- 已到拦截点，原地守候
                end
            else
                pu.state = "moving"
                pu.target = nil
                pu._wanderX = nil
                pu._homeX = nil
                pu._homeY = nil
                local dx = bestEnemy.lx - pu.lx
                local dy = bestEnemy.ly - pu.ly
                local dist = math.sqrt(dx * dx + dy * dy)
                if dist > 0 then
                    local chaseSpd = pu.speed * (pu._slowMult or 1.0) * dt
                    local newX = pu.lx + (dx / dist) * chaseSpd
                    local newY = pu.ly + (dy / dist) * chaseSpd
                    newX, newY = clampToUnlockedArea(newX, newY)
                    newX, newY = avoidCrystal(newX, newY)
                    pu.lx = newX
                    pu.ly = newY
                end
            end

        elseif not isDeploying then
            -- ── 无敌人在检测范围 ──
            pu.target = nil

            -- P0-C2: Healer 跟随最低HP友军 / Support 跟随友军质心
            local followX, followY = nil, nil
            if role == "healer" then
                -- 找 HP% 最低的受伤友军
                local lowestPct, followTarget = 1.0, nil
                for _, ally in ipairs(playerUnits) do
                    if ally.alive and ally.id ~= pu.id then
                        local pct = ally.hp / ally.maxHp
                        if pct < lowestPct then
                            lowestPct = pct
                            followTarget = ally
                        end
                    end
                end
                if followTarget and lowestPct < 0.95 then
                    -- 保持 attackRange×0.8 距离跟随
                    local keepDist = atkRange * 0.8
                    local fdx = followTarget.lx - pu.lx
                    local fdy = followTarget.ly - pu.ly
                    local fDist = math.sqrt(fdx * fdx + fdy * fdy)
                    if fDist > keepDist then
                        followX = followTarget.lx - (fdx / fDist) * keepDist
                        followY = followTarget.ly - (fdy / fDist) * keepDist
                    end
                end
            elseif role == "support" then
                -- 跟随友军群质心
                local cx, cy, cnt = 0, 0, 0
                for _, ally in ipairs(playerUnits) do
                    if ally.alive and ally.id ~= pu.id then
                        cx = cx + ally.lx
                        cy = cy + ally.ly
                        cnt = cnt + 1
                    end
                end
                if cnt > 0 then
                    cx, cy = cx / cnt, cy / cnt
                    local fdx = cx - pu.lx
                    local fdy = cy - pu.ly
                    local fDist = math.sqrt(fdx * fdx + fdy * fdy)
                    if fDist > 20 then  -- 距质心超过20px才跟随
                        followX, followY = cx, cy
                    end
                end
            end

            if followX then
                -- P0-C2: 跟随移动
                pu.state = "moving"
                pu._wanderX = nil  -- 清除游荡状态
                local fdx = followX - pu.lx
                local fdy = followY - pu.ly
                local fDist = math.sqrt(fdx * fdx + fdy * fdy)
                if fDist > 0 then
                    local moveSpd = pu.speed * 0.5 * (pu._slowMult or 1.0) * dt
                    local newX = pu.lx + (fdx / fDist) * moveSpd
                    local newY = pu.ly + (fdy / fDist) * moveSpd
                    newX, newY = clampToUnlockedArea(newX, newY)
                    newX, newY = avoidCrystal(newX, newY)
                    pu.lx = newX
                    pu.ly = newY
                end
            else
                -- 原地游荡（assault/ranged/tank/special 以及 healer/support 无跟随目标时）
                if not pu._wanderX then
                    pu._homeX = pu._homeX or pu.lx
                    pu._homeY = pu._homeY or pu.ly
                    local angle = math.random() * 2 * math.pi
                    local dist = math.random() * WANDER_RADIUS
                    pu._wanderX = pu._homeX + math.cos(angle) * dist
                    pu._wanderY = pu._homeY + math.sin(angle) * dist
                    pu._wanderPause = 0
                end

                if pu._wanderPause > 0 then
                    pu._wanderPause = pu._wanderPause - dt
                    pu.state = "idle"
                    if pu._wanderPause <= 0 then
                        pu._wanderX = nil
                    end
                else
                    local wdx = pu._wanderX - pu.lx
                    local wdy = pu._wanderY - pu.ly
                    local wdist = math.sqrt(wdx * wdx + wdy * wdy)
                    if wdist > 3 then
                        pu.state = "moving"
                        local spd = pu.speed * WANDER_SPEED_MULT * (pu._slowMult or 1.0) * dt
                        local newX = pu.lx + (wdx / wdist) * spd
                        local newY = pu.ly + (wdy / wdist) * spd
                        newX, newY = clampToUnlockedArea(newX, newY)
                        newX, newY = avoidCrystal(newX, newY)
                        pu.lx = newX
                        pu.ly = newY
                    else
                        pu._wanderPause = WANDER_PAUSE_MIN + math.random() * (WANDER_PAUSE_MAX - WANDER_PAUSE_MIN)
                        pu._wanderX = nil
                    end
                end
            end
        end

        ::nextPlayer::
    end

    -- 4. 敌人围攻水晶（MOBA nexus 模式：到达水晶后驻留持续攻击）
    for _, eu in ipairs(enemyUnits) do
        if eu.alive and not (eu._spawnDelay and eu._spawnDelay > 0) then
            local dist = math.sqrt(eu.lx * eu.lx + eu.ly * eu.ly)
            -- SHIT 可在远距离攻击水晶（无需 _siegingCrystal，见 Section 2.8）
            if eu.type == "SHIT" and not eu.target and dist < SHIT_ATTACK_RANGE then
                -- SHIT 远程攻击水晶（复用远程攻击节奏）
                eu._crystalAtkTimer = eu._crystalAtkTimer + dt
                if eu._crystalAtkTimer >= ENEMY_CRYSTAL_ATK_INTERVAL then
                    eu._crystalAtkTimer = 0
                    local dmg = eu.dps * ENEMY_CRYSTAL_ATK_INTERVAL
                    crystal.hp = crystal.hp - dmg
                    combatHitThisFrame_ = true
                    local sx, sy = M.logicToScreen(0, 0)
                    M._addParticle(sx, sy + 10,
                        string.format("-%d", math.floor(dmg)), {255, 80, 0})
                    table.insert(combatHits_, {
                        ax = eu.x, ay = eu.y,
                        tx = sx, ty = sy,
                        dmg = dmg, role = "enemy", isCrit = false,
                        isKill = false, targetIsEnemy = false,
                    })
                end
            -- 近距离接触：进入围攻状态
            elseif dist < COLLISION_R then
                if not eu._siegingCrystal then
                    eu._siegingCrystal = true
                    eu._crystalAtkTimer = 0
                    eu.target = nil  -- 放弃追击玩家单位
                    print(string.format("[Battlefield] %s entered siege mode", eu.type))
                end
                -- 围攻中：持续攻击水晶
                local interval = ENEMY_CRYSTAL_ATK_INTERVAL
                if eu.type == "FUCK" then interval = 0.25 end  -- FUCK 快速攻击
                eu._crystalAtkTimer = eu._crystalAtkTimer + dt
                if eu._crystalAtkTimer >= interval then
                    eu._crystalAtkTimer = 0
                    local dmg = eu.dps * interval
                    -- MONK 狂暴加成
                    if eu.type == "MONK" then
                        local missingPct = 1.0 - (eu.hp / eu.maxHp)
                        dmg = dmg * (1.0 + MONK_BERSERK_MULT * missingPct)
                    end
                    crystal.hp = crystal.hp - dmg
                    combatHitThisFrame_ = true
                    local sx, sy = M.logicToScreen(0, 0)
                    M._addParticle(sx, sy + 10,
                        string.format("-%d", math.floor(dmg)), {255, 0, 0})
                    table.insert(combatHits_, {
                        ax = eu.x, ay = eu.y,
                        tx = sx, ty = sy,
                        dmg = dmg, role = "enemy", isCrit = false,
                        isKill = false, targetIsEnemy = false,
                    })
                end
            end
        end
    end

    -- 4.5 水晶自卫攻击（弱单体，优先攻击最近的围攻敌人）
    crystal.atkTimer = crystal.atkTimer + dt
    if crystal.atkTimer >= CRYSTAL_ATK_INTERVAL then
        -- 寻找范围内最近的围攻中敌人
        local nearestSiege, nearestDist = nil, CRYSTAL_ATK_RANGE
        for _, eu in ipairs(enemyUnits) do
            if eu.alive and eu._siegingCrystal then
                local d = math.sqrt(eu.lx * eu.lx + eu.ly * eu.ly)
                if d < nearestDist then
                    nearestDist = d
                    nearestSiege = eu
                end
            end
        end
        -- 没有围攻者则找范围内任意最近敌人
        if not nearestSiege then
            for _, eu in ipairs(enemyUnits) do
                if eu.alive and not (eu._spawnDelay and eu._spawnDelay > 0) then
                    local d = math.sqrt(eu.lx * eu.lx + eu.ly * eu.ly)
                    if d < nearestDist then
                        nearestDist = d
                        nearestSiege = eu
                    end
                end
            end
        end
        if nearestSiege then
            crystal.atkTimer = 0
            crystal.atkTarget = nearestSiege
            local dmg = CRYSTAL_ATK_DPS * CRYSTAL_ATK_INTERVAL
            nearestSiege.hp = nearestSiege.hp - dmg
            combatHitThisFrame_ = true
            local sx, sy = M.logicToScreen(0, 0)
            local tsx, tsy = M.logicToScreen(nearestSiege.lx, nearestSiege.ly)
            M._addParticle(tsx, tsy - 15,
                string.format("-%d", math.floor(dmg)), {180, 220, 255})
            table.insert(combatHits_, {
                ax = sx, ay = sy,
                tx = tsx, ty = tsy,
                dmg = dmg, role = "crystal", isCrit = false,
                isKill = (nearestSiege.hp <= 0), targetIsEnemy = true,
            })
            if nearestSiege.hp <= 0 then
                nearestSiege.alive = false
                nearestSiege._siegingCrystal = false
                handleEnemyKill(nearestSiege)
                crystal.atkTarget = nil
            end
        end
    end

    -- 4b. 活人感：更新 nearestEnemyDist + facingAngle
    for _, u in ipairs(playerUnits) do
        if u.alive then
            local minD = math.huge
            local nearEx, nearEy = nil, nil
            for _, eu in ipairs(enemyUnits) do
                if eu.alive and not (eu._spawnDelay and eu._spawnDelay > 0) then
                    local dx = eu.lx - u.lx
                    local dy = eu.ly - u.ly
                    local d = math.sqrt(dx * dx + dy * dy)
                    if d < minD then
                        minD = d
                        nearEx, nearEy = eu.lx, eu.ly
                    end
                end
            end
            u.nearestEnemyDist = minD

            -- 朝向：面向最近敌人（在检测距离内时平滑转向）
            if nearEx and minD < (u.attackRange or 45) * 4 then
                local targetAngle = (math.deg(math.atan(nearEy - u.ly, nearEx - u.lx)) + 360) % 360
                -- 平滑插值朝向（每帧转最多 180°/s * dt）
                local diff = targetAngle - u.facingAngle
                if diff > 180 then diff = diff - 360 end
                if diff < -180 then diff = diff + 360 end
                local maxTurn = 180 * dt
                if math.abs(diff) > maxTurn then
                    diff = maxTurn * (diff > 0 and 1 or -1)
                end
                u.facingAngle = (u.facingAngle + diff + 360) % 360
            end
        end
    end

    -- 5. 同步所有单位的屏幕坐标
    for _, u in ipairs(playerUnits) do
        u.x, u.y = M.logicToScreen(u.lx, u.ly)
    end
    for _, u in ipairs(enemyUnits) do
        u.x, u.y = M.logicToScreen(u.lx, u.ly)
    end

    -- 6. 判定：水晶被摧毁
    if crystal.hp <= 0 then
        print("[Battlefield] CRYSTAL DESTROYED!")
        return "base_destroyed"
    end

    -- 7. 判定：波次清除（所有敌人死亡）
    local allDead = true
    for _, eu in ipairs(enemyUnits) do
        if eu.alive then allDead = false; break end
    end
    if allDead and #enemyUnits > 0 then
        print(string.format("[Battlefield] Wave %d CLEARED!", currentWave))
        return "wave_clear"
    end

    return nil
end

-- ============================================================================
-- 特效系统（屏幕坐标）
-- ============================================================================

function M._addParticle(screenX, screenY, text, color)
    table.insert(particles, {
        x = screenX, y = screenY,
        text = text,
        color = color or {255, 255, 255},
        timer = 0,
        duration = 0.8,
        vy = -40,
    })
end

function M._updateParticles(dt)
    for i = #particles, 1, -1 do
        local p = particles[i]
        p.timer = p.timer + dt
        p.y = p.y + p.vy * dt
        if p.timer >= p.duration then
            table.remove(particles, i)
        end
    end
end

--- BUG-7: 暴露锁定臂判断（渲染层可用于视觉反馈）
M.isInLockedArm = isInLockedArm

--- SFX 帧事件查询（供 MA.detectBattleEvents 使用）
function M.hasCombatHitThisFrame() return combatHitThisFrame_ end
function M.hasBossSpawnedThisFrame() return bossSpawnedThisFrame_ end

--- VFX 帧命中详情队列（供 MechanismAdapter → VFXRenderer 消费）
--- 返回本帧所有攻击的详细数据（逻辑坐标）
---@return table[] hits {ax,ay,tx,ty,dmg,role,isCrit,isKill,targetIsEnemy}
function M.getCombatHits() return combatHits_ end

-- ============================================================================
-- 存档序列化 / 反序列化
-- 波间存档：此时 enemyUnits 为空，不需序列化敌人
-- ============================================================================

--- 将当前战场状态序列化为可 JSON 编码的 table
---@return table
function M.serialize()
    -- ── 序列化存活的非克隆玩家单位 ──
    local units = {}
    for _, u in ipairs(playerUnits) do
        if u.alive and not u._cloneTimer then
            units[#units + 1] = {
                id          = u.id,
                type        = u.type,
                lx          = u.lx,
                ly          = u.ly,
                hp          = u.hp,
                maxHp       = u.maxHp,
                dps         = u.dps,
                speed       = u.speed,
                attackRange = u.attackRange,
                level       = u.level,
                facingAngle = u.facingAngle,
                shield      = u.shield,
                shieldMax   = u.shieldMax,
            }
        end
    end

    return {
        currentWave          = currentWave,
        nextUnitId           = nextUnitId,
        activeDirections     = {
            north = activeDirections.north,
            south = activeDirections.south,
            east  = activeDirections.east,
            west  = activeDirections.west,
        },
        randomSideChosen     = randomSideChosen,
        lastUnlockedDirection = lastUnlockedDirection,
        crystal = {
            hp    = crystal.hp,
            maxHp = crystal.maxHp,
        },
        battleStats = {
            kills       = battleStats.kills,
            bossKills   = battleStats.bossKills,
            totalDamage = battleStats.totalDamage,
        },
        frostNovaTimer  = frostNovaTimer_,
        frostNovaActive = frostNovaActive_,
        playerUnits     = units,
    }
end

--- 从存档数据恢复战场状态
---@param saved table serialize() 产出的数据
function M.deserialize(saved)
    if not saved then
        M.reset()
        return
    end

    -- ── 标量状态 ──
    currentWave           = saved.currentWave or 0
    nextUnitId            = saved.nextUnitId  or 1
    randomSideChosen      = saved.randomSideChosen
    lastUnlockedDirection = saved.lastUnlockedDirection or "north"
    frostNovaTimer_       = saved.frostNovaTimer  or 0
    frostNovaActive_      = saved.frostNovaActive or 0

    -- ── 方向 ──
    local dirs = saved.activeDirections or {}
    activeDirections = {
        north = dirs.north == true,
        south = dirs.south == true,
        east  = dirs.east  == true,
        west  = dirs.west  == true,
    }

    -- ── 水晶 ──
    local sc = saved.crystal or {}
    crystal = {
        hp       = sc.hp    or CFG.GAME.BASE_HP,
        maxHp    = sc.maxHp or CFG.GAME.BASE_HP,
        atkTimer = 0,
        atkTarget = nil,
    }

    -- ── 战绩 ──
    local bs = saved.battleStats or {}
    battleStats = {
        kills       = bs.kills       or 0,
        bossKills   = bs.bossKills   or 0,
        totalDamage = bs.totalDamage or 0,
    }

    -- ── 清空临时列表 ──
    enemyUnits = {}
    particles  = {}
    combatHitThisFrame_ = false
    bossSpawnedThisFrame_ = false
    combatHits_ = {}

    -- ── 重建玩家单位 ──
    playerUnits = {}
    for _, su in ipairs(saved.playerUnits or {}) do
        local troopDef = CFG.TROOP_TYPES[su.type]
        if troopDef then
            local role = troopDef.role or "assault"
            local sx, sy = M.logicToScreen(su.lx, su.ly)
            local unit = {
                id          = su.id,
                type        = su.type,
                name        = troopDef.name,
                role        = role,
                lx          = su.lx,
                ly          = su.ly,
                x           = sx,
                y           = sy,
                hp          = su.hp,
                maxHp       = su.maxHp,
                dps         = su.dps,
                speed       = su.speed,
                attackRange = su.attackRange,
                alive       = true,
                color       = troopDef.color,
                level       = su.level,
                state       = "idle",
                target      = nil,
                deployTarget = nil,
                attackTimer = 0,
                facingAngle      = su.facingAngle or 0,
                nearestEnemyDist = math.huge,
                -- 角色分化字段——重置为初始值
                shield       = su.shield    or 0,
                shieldMax    = su.shieldMax  or 0,
                hotTimer     = 0,
                hotTick      = 0,
                hotHealPerTick = 0,
                stealthTimer = 0,
                stealthActive = false,
                stealthRemain = 0,
                sneakNextAttack = false,
                auraCooldown = 0,
                aspdBonus    = 0,
                debuffTimer  = 0,
                _slowTimer   = 0,
                _slowMult    = 1.0,
                _charmTimer  = 0,
                _controlTimer = 0,
                _auraHealAccum = 0,
                _auraHealTimer = 0,
            }
            table.insert(playerUnits, unit)
        end
    end

    -- ── 确保 nextUnitId 大于所有已有 id ──
    for _, u in ipairs(playerUnits) do
        if u.id >= nextUnitId then
            nextUnitId = u.id + 1
        end
    end

    -- ── 重新注册天赋回调（reset 中做的事，这里也要做） ──
    Talent.registerCallbacks({
        onCrystalHeal = function(amount)
            crystal.hp = math.min(crystal.maxHp, crystal.hp + amount)
        end,
        onForceLevel = function(typeId, level)
            Personality.forceLevel(typeId, level)
        end,
        getPersonalityLevel = function(code)
            return Personality.getLevel(code)
        end,
        getCrystalHP = function()
            return crystal.hp
        end,
        getCrystalMaxHP = function()
            return crystal.maxHp
        end,
        onSpawnClone = function(code, duration)
            local td = CFG.TROOP_TYPES[code]
            if not td then return end
            local r = td.role or "assault"
            local tMult = Talent.getFullAttackMult(r)
            local tSurv = Talent.getSurviveMult(r)
            local lv = Personality.getLevel(code)
            local lvData = CFG.PERSONALITY_LEVELS[lv]
            local dpsMult = lvData and lvData.dpsMult or 1.0
            local d = td.baseDPS * dpsMult * tMult
            local h = td.baseHP * dpsMult * tSurv
            local angle = math.random() * math.pi * 2
            local dist = 20 + math.random() * 20
            local clx = math.cos(angle) * dist
            local cly = math.sin(angle) * dist
            local csx, csy = M.logicToScreen(clx, cly)
            local cu = {
                id = nextUnitId, type = code, name = td.name, role = r,
                lx = clx, ly = cly, x = csx, y = csy,
                hp = h, maxHp = h, dps = d,
                speed = td.speed * 60,
                attackRange = ROLE_ATTACK_RANGE[r] or 30,
                alive = true, color = td.color, level = lv,
                state = "idle", target = nil, deployTarget = nil, attackTimer = 0,
                facingAngle = math.random(0, 359), nearestEnemyDist = math.huge,
                shield = 0, shieldMax = 0,
                hotTimer = 0, hotTick = 0, hotHealPerTick = 0,
                stealthTimer = 0, stealthActive = false, stealthRemain = 0,
                sneakNextAttack = false, auraCooldown = 0, aspdBonus = 0,
                debuffTimer = 0,
                _slowTimer = 0, _slowMult = 1.0, _charmTimer = 0, _controlTimer = 0,
                _cloneTimer = duration,
            }
            table.insert(playerUnits, cu)
            nextUnitId = nextUnitId + 1
            M._addParticle(csx, csy - 15, "CLONE!", {200, 150, 255})
        end,
    })

    print("[Battlefield] Deserialized — wave " .. currentWave .. ", " .. #playerUnits .. " units restored")
end

return M
