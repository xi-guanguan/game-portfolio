-- ============================================================================
-- S6 敌人 AI 模块 (Enemy AI)
-- 从 battlefield.lua 提取的敌人常量、生成函数、击杀触发链
-- ============================================================================

local CFG = require("data.config")
local NUM = require("systems.numerical")
local Talent = require("systems.talent")

local EnemyAI = {}

-- ============================================================================
-- 敌人行为常量
-- ============================================================================

-- P0-C4: Tank 阻挡数（最多同时阻挡 N 个敌人，超出的绕行）
EnemyAI.TANK_BLOCK_COUNT = 2        -- 默认阻挡 2 个
EnemyAI.TANK_BLOCK_RANGE = 35       -- 阻挡判定半径（逻辑像素）

-- BUG-6: 怪物分批出生——同方向每个怪物依次延迟出现
EnemyAI.SPAWN_STAGGER = 0.15  -- 每个怪物间隔秒数

-- BUG-8: 敌人仇恨系统常量
EnemyAI.ENEMY_AGGRO_RANGE = 80       -- 敌人主动索敌半径（逻辑像素）
EnemyAI.ENEMY_LEASH_RANGE = 140      -- 牵绳距离：超出则脱离战斗恢复行军
EnemyAI.ENEMY_CHASE_SPEED_MULT = 0.8 -- 追击速度倍率（相对自身 speed）

-- 水晶攻击间隔（敌人对水晶）
EnemyAI.ENEMY_CRYSTAL_ATK_INTERVAL = CFG.GAME.ENEMY_CRYSTAL_ATK_INTERVAL  -- 0.5s

-- 水晶相关伤害
EnemyAI.IMSB_CRYSTAL_DAMAGE = CFG.GAME.IMSB_CRYSTAL_DAMAGE   -- 100
EnemyAI.DEAD_CRYSTAL_DAMAGE = CFG.GAME.DEAD_CRYSTAL_DAMAGE   -- 15

-- ──── S6 敌人特殊行为常量 ────

-- 速度异常
EnemyAI.HHHH_DIR_INTERVAL = 1.5     -- 每1.5s随机偏转
EnemyAI.HHHH_DIR_ANGLE_MIN = 30     -- 偏转最小角度（度）
EnemyAI.HHHH_DIR_ANGLE_MAX = 60     -- 偏转最大角度（度）
EnemyAI.DRUNK_WOBBLE_FREQ = 2.0     -- 摇摆频率
EnemyAI.DRUNK_WOBBLE_AMP = 30       -- 摇摆振幅（像素）

-- 死亡触发
EnemyAI.DEAD_EXPLOSION_RADIUS = 40  -- 爆炸半径
EnemyAI.DEAD_EXPLOSION_DAMAGE = 15  -- 爆炸伤害
EnemyAI.OHNO_PANIC_RADIUS = 60      -- 恐慌感染半径
EnemyAI.OHNO_PANIC_SPEED_MULT = 1.5 -- 恐慌速度倍率
EnemyAI.OHNO_PANIC_DURATION = 3.0   -- 恐慌持续秒数
EnemyAI.THANK_HEAL_RADIUS = 80      -- 死亡回血半径
EnemyAI.THANK_HEAL_PCT = 0.20       -- 回复20% maxHP
EnemyAI.ATMER_BONUS_AMOUNT = 1      -- 天赋经验掉落量

-- 控制类
EnemyAI.JOKER_TAUNT_CD = 8.0        -- 嘲讽冷却
EnemyAI.JOKER_TAUNT_RADIUS = 50     -- 嘲讽半径
EnemyAI.JOKER_SLOW_PCT = 0.40       -- 减速40%
EnemyAI.JOKER_SLOW_DURATION = 3.0   -- 减速持续秒数
EnemyAI.CTRL_CONTROL_CD = 12.0      -- 叛变冷却
EnemyAI.CTRL_CONTROL_RADIUS = 40    -- 叛变半径
EnemyAI.CTRL_CONTROL_DURATION = 3.0 -- 叛变持续秒数
EnemyAI.SEXY_CHARM_CD = 10.0        -- 魅惑冷却
EnemyAI.SEXY_CHARM_RADIUS = 50      -- 魅惑半径
EnemyAI.SEXY_CHARM_DURATION = 4.0   -- 魅惑持续秒数

-- 伪装
EnemyAI.FAKE_DISGUISE_DURATION = 10.0  -- 伪装持续秒数

-- 自损
EnemyAI.FUCK_SELF_DMG_PCT = 0.03      -- 每次攻击自损3% maxHP
EnemyAI.IMSB_TRIGGER_DIST = CFG.GAME.CENTER_SIZE / 2  -- 自爆触发距离=中央广场半径(80px)
EnemyAI.IMSB_FUSE_DURATION = 1.0       -- 自爆引信时间
EnemyAI.IMSB_BLAST_RADIUS = 60         -- 自爆AOE半径
EnemyAI.IMSB_BLAST_DAMAGE = 50         -- 自爆AOE伤害

-- 辅助类
EnemyAI.MUM_HEAL_CD = 3.0              -- 妈妈治疗冷却
EnemyAI.MUM_HEAL_RADIUS = 50           -- 治疗半径
EnemyAI.MUM_HEAL_PCT = 0.10            -- 10% maxHP
EnemyAI.THINK_SHIELD_CD = 5.0          -- 思考者护盾冷却
EnemyAI.THINK_SHIELD_RADIUS = 50       -- 护盾半径
EnemyAI.THINK_SHIELD_PCT = 0.15        -- 15% maxHP

-- 特殊类
EnemyAI.ZZZZ_FEIGN_THRESHOLD = 0.30    -- HP<30%触发假死
EnemyAI.ZZZZ_FEIGN_DURATION = 3.0      -- 假死持续秒数
EnemyAI.ZZZZ_FEIGN_HEAL_PCT = 0.50     -- 假死回复50% maxHP
EnemyAI.ZZZZ_BOOST_SPEED_MULT = 1.5    -- 起身加速倍率
EnemyAI.ZZZZ_BOOST_DURATION = 2.0      -- 起身加速持续秒数
EnemyAI.MONK_BERSERK_MULT = 2.0        -- 狂暴DPS倍率
EnemyAI.WOC_DODGE_CHANCE = 0.30        -- 30%闪避概率
EnemyAI.SOLO_ISOLATION_RANGE = 100     -- 落单检测范围
EnemyAI.SHIT_ATTACK_RANGE = 70         -- 远程攻击距离
EnemyAI.SHIT_SLOW_PCT = 0.20           -- 命中减速20%
EnemyAI.SHIT_SLOW_DURATION = 2.0       -- 减速持续秒数

-- BOSS 二阶段
EnemyAI.BOSS_PHASE2_THRESHOLD = 0.50   -- HP<=50%触发阶段2
EnemyAI.BOSS_PHASE2_SPEED_MULT = 1.3   -- 阶段2速度+30%
EnemyAI.BOSS_PHASE2_DPS_MULT = 1.2     -- 阶段2 DPS+20%（v0.9.47.1: 1.5→1.2 防止死亡螺旋）
EnemyAI.BOSS_SUMMON_CD = 8.0           -- 阶段2每8s召唤
EnemyAI.BOSS_SUMMON_COUNT = 2          -- 每次召唤2个

-- ============================================================================
-- 敌人生成
-- ============================================================================

--- 获取指定方向的出生位置
---@param dir string "north"/"south"/"east"/"west"
---@return number lx, number ly
local function getSpawnPosition(dir)
    local ARM_W_HALF = CFG.GAME.ARM_WIDTH / 2
    local SPAWN_DIST = CFG.GAME.CENTER_SIZE / 2 + CFG.GAME.ARM_LENGTH
    if dir == "north" then
        return math.random() * CFG.GAME.ARM_WIDTH - ARM_W_HALF, -SPAWN_DIST
    elseif dir == "south" then
        return math.random() * CFG.GAME.ARM_WIDTH - ARM_W_HALF, SPAWN_DIST
    elseif dir == "east" then
        return SPAWN_DIST, math.random() * CFG.GAME.ARM_WIDTH - ARM_W_HALF
    elseif dir == "west" then
        return -SPAWN_DIST, math.random() * CFG.GAME.ARM_WIDTH - ARM_W_HALF
    end
    return 0, -SPAWN_DIST  -- fallback north
end

--- 生成一波敌人
---@param waveData table 波次数据（来自 _getWaveData）
---@param state table 战场状态引用 { enemyUnits, nextUnitId, currentWave, activeDirections, lastUnlockedDirection, bossSpawnedThisFrame_, logicToScreen }
---@return number newNextUnitId 更新后的 nextUnitId
---@return boolean bossSpawned 本次是否生成了 BOSS
function EnemyAI.spawnEnemies(waveData, state)
    local enemyUnits = state.enemyUnits
    local nextUnitId = state.nextUnitId
    local currentWave = state.currentWave
    local activeDirections = state.activeDirections
    local lastUnlockedDirection = state.lastUnlockedDirection
    local logicToScreen = state.logicToScreen
    local bossSpawned = false

    -- 收集活跃方向列表
    local activeDirs = {}
    for dir, active in pairs(activeDirections) do
        if active then table.insert(activeDirs, dir) end
    end
    if #activeDirs == 0 then
        activeDirs = { "north" }
    end

    local dirIndex = 0  -- 轮流分配到各方向(wave<20使用)
    local dirSpawnCount = {}  -- BUG-6: 每方向已分配计数，用于交错延迟
    -- P0-B3: wave20+多方向同时出怪 — 随机分配而非轮流，增加压迫感
    local multiDirMode = currentWave >= 20 and #activeDirs >= 2

    for _, entry in ipairs(waveData.enemies) do
        local typeId = entry[1]
        local count = entry[2]
        local enemyDef = CFG.ENEMY_TYPES[typeId]
        if not enemyDef then
            print("[Battlefield] WARNING: unknown enemy type: " .. typeId)
            goto nextEnemyType
        end

        for i = 1, count do
            local dir
            if multiDirMode then
                -- P0-B3: 随机分配方向，多路同时涌入
                dir = activeDirs[math.random(1, #activeDirs)]
            else
                dirIndex = dirIndex + 1
                dir = activeDirs[((dirIndex - 1) % #activeDirs) + 1]
            end

            -- BOSS 从最后解锁的方向出现
            local isBoss = (waveData.isBoss and typeId == waveData.bossType and i == 1)
            if isBoss then
                dir = lastUnlockedDirection
            end

            -- BUG-6: 计算分批出生延迟
            dirSpawnCount[dir] = (dirSpawnCount[dir] or 0) + 1
            local spawnDelay = isBoss and 0 or ((dirSpawnCount[dir] - 1) * EnemyAI.SPAWN_STAGGER)

            local lx, ly = getSpawnPosition(dir)
            local baseHP = NUM.getEnemyHP(currentWave, enemyDef.baseHP)
            local hp = isBoss and NUM.getBossHP(currentWave, baseHP) or baseHP
            local sx, sy = logicToScreen(lx, ly)

            local unit = {
                id = nextUnitId,
                type = typeId,
                name = isBoss and (waveData.bossName or enemyDef.name) or enemyDef.name,
                lx = lx, ly = ly,
                x = sx, y = sy,
                hp = hp,
                maxHp = hp,
                dps = isBoss and NUM.getBossDPS(currentWave, enemyDef.baseDPS)
                              or NUM.getEnemyDPS(currentWave, enemyDef.baseDPS),
                speed = enemyDef.speed * 60 * (isBoss and 0.7 or 1.0),
                alive = true,
                color = enemyDef.color,
                isBoss = isBoss,
                trait = enemyDef.trait,
                direction = dir,
                attackTimer = 0,
                asset = enemyDef.asset,
                target = nil,
                _spawnDelay = spawnDelay,
                _spawnTimer = 0,
                _spawnDuration = isBoss and 0.6 or 0.4,
                -- ── S6 特殊行为字段 ──
                specialTimer = 0,              -- 通用特殊行为冷却
                shield = 0,                    -- THIN-K 护盾值
                debuffTimer = 0,               -- ENTP 削弱 debuff 剩余
                _panicTimer = 0,               -- OH-NO 恐慌加速剩余
                -- 速度异常
                _hhhhDirTimer = 0,             -- HHHH 偏转计时
                _hhhhAngle = 0,                -- HHHH 当前偏转角(弧度)
                _drunkPhase = math.random() * 6.28,  -- DRUNK 摇摆初始相位
                _drunkTime = 0,                -- DRUNK 摇摆时间累计
                -- ZZZZ 假死
                _zzzzFeigned = false,          -- 是否已触发过假死
                _zzzzFeignTimer = 0,           -- 假死剩余秒数
                _zzzzBoostTimer = 0,           -- 起身加速剩余
                -- IMSB 自爆
                _imsbState = "normal",         -- normal/fusing/exploded
                _imsbTimer = 0,                -- 引信计时
                -- BOSS 二阶段
                _bossPhase = 1,                -- 当前阶段
                _bossSummonTimer = 0,          -- 召唤冷却
                -- LOVE-R 锁定
                _loverTargetId = nil,          -- 锁定目标ID
                -- FAKE 伪装
                _fakeDisguise = nil,           -- 伪装为哪个MBTI type
                _fakeDisguiseTimer = 0,        -- 伪装剩余时间
                _fakeRevealed = false,         -- 是否已暴露
                -- FUCK 自损
                _fuckSelfDmgAcc = 0,           -- 自损累计
                -- 水晶围攻状态
                _siegingCrystal = false,        -- 是否正在围攻水晶
                _crystalAtkTimer = 0,          -- 对水晶攻击计时器
            }
            table.insert(enemyUnits, unit)
            nextUnitId = nextUnitId + 1
            if isBoss then
                bossSpawned = true
            end
        end

        ::nextEnemyType::
    end

    return nextUnitId, bossSpawned
end

-- ============================================================================
-- 击杀触发链（玩家击杀和水晶击杀共享）
-- ============================================================================

--- 处理敌人死亡后的所有触发效果
---@param enemy table 被击杀的敌人单位
---@param state table { battleStats, crystal, enemyUnits, playerUnits, logicToScreen, addParticle }
function EnemyAI.handleEnemyKill(enemy, state)
    local battleStats = state.battleStats
    local crystal = state.crystal
    local enemyUnits = state.enemyUnits
    local playerUnits = state.playerUnits
    local logicToScreen = state.logicToScreen
    local addParticle = state.addParticle

    battleStats.kills = battleStats.kills + 1
    if enemy.isBoss then
        battleStats.bossKills = battleStats.bossKills + 1
    end
    local sx, sy = logicToScreen(enemy.lx, enemy.ly)
    addParticle(sx, sy, "KILL!", {255, 80, 80})

    -- DEAD: 爆炸伤害周围我方兵种 + 水晶
    if enemy.type == "DEAD" then
        for _, pu2 in ipairs(playerUnits) do
            if pu2.alive then
                local edx = pu2.lx - enemy.lx
                local edy = pu2.ly - enemy.ly
                local ed = math.sqrt(edx * edx + edy * edy)
                if ed <= EnemyAI.DEAD_EXPLOSION_RADIUS then
                    pu2.hp = pu2.hp - EnemyAI.DEAD_EXPLOSION_DAMAGE
                    if pu2.hp <= 0 then pu2.alive = false end
                    local esx, esy = logicToScreen(pu2.lx, pu2.ly)
                    addParticle(esx, esy - 10,
                        string.format("-%d", EnemyAI.DEAD_EXPLOSION_DAMAGE), {255, 100, 0})
                end
            end
        end
        -- DEAD 爆炸对水晶伤害
        local cdist = math.sqrt(enemy.lx * enemy.lx + enemy.ly * enemy.ly)
        if cdist <= EnemyAI.DEAD_EXPLOSION_RADIUS then
            crystal.hp = crystal.hp - EnemyAI.DEAD_CRYSTAL_DAMAGE
            local csx, csy = logicToScreen(0, 0)
            addParticle(csx, csy + 10,
                string.format("-%d", EnemyAI.DEAD_CRYSTAL_DAMAGE), {255, 100, 0})
        end
        addParticle(sx, sy, "BOOM!", {255, 140, 0})
    end

    -- OH-NO: 恐慌——附近友方敌人加速
    if enemy.type == "OH-NO" then
        for _, ally in ipairs(enemyUnits) do
            if ally.alive and ally.id ~= enemy.id then
                local pdx = ally.lx - enemy.lx
                local pdy = ally.ly - enemy.ly
                local pd = math.sqrt(pdx * pdx + pdy * pdy)
                if pd <= EnemyAI.OHNO_PANIC_RADIUS then
                    ally._panicTimer = EnemyAI.OHNO_PANIC_DURATION
                    local psx, psy = logicToScreen(ally.lx, ally.ly)
                    addParticle(psx, psy - 15, "PANIC!", {255, 200, 50})
                end
            end
        end
    end

    -- THAN-K: 死亡回血——附近友方敌人回复HP
    if enemy.type == "THAN-K" then
        for _, ally in ipairs(enemyUnits) do
            if ally.alive and ally.id ~= enemy.id then
                local tdx = ally.lx - enemy.lx
                local tdy = ally.ly - enemy.ly
                local td = math.sqrt(tdx * tdx + tdy * tdy)
                if td <= EnemyAI.THANK_HEAL_RADIUS then
                    local healAmt = ally.maxHp * EnemyAI.THANK_HEAL_PCT
                    ally.hp = math.min(ally.maxHp, ally.hp + healAmt)
                    local tsx, tsy = logicToScreen(ally.lx, ally.ly)
                    addParticle(tsx, tsy - 15,
                        string.format("+%d", math.floor(healAmt)), {100, 255, 100})
                end
            end
        end
        addParticle(sx, sy, "GRATITUDE", {100, 255, 150})
    end

    -- ATM-ER: 击杀掉落天赋经验
    if enemy.type == "ATM-ER" then
        battleStats.talentExpBonus = (battleStats.talentExpBonus or 0) + EnemyAI.ATMER_BONUS_AMOUNT
        addParticle(sx, sy, "+EXP!", {255, 220, 50})
    end

    -- S9 v2: 嗜血天赋——击杀回复水晶 HP
    if Talent.hasLifesteal() then
        crystal.hp = math.min(crystal.maxHp, crystal.hp + Talent.getLifestealValue())
    end

    -- E08 灵魂收割：击杀积累灵魂能量
    if Talent.hasSoulReap() then
        if Talent.addSoulReapEnergy(1) then
            -- 满50，释放全屏AOE
            local soulDmg = crystal.maxHp * 0.1
            for _, eu2 in ipairs(enemyUnits) do
                if eu2.alive then
                    eu2.hp = eu2.hp - soulDmg
                    local esx, esy = logicToScreen(eu2.lx, eu2.ly)
                    addParticle(esx, esy - 15,
                        string.format("-%d", math.floor(soulDmg)), {200, 50, 255})
                    if eu2.hp <= 0 then
                        eu2.alive = false
                        battleStats.kills = battleStats.kills + 1
                    end
                end
            end
            addParticle(0, 0, "SOUL REAP!", {200, 50, 255})
        end
    end
end

return EnemyAI
