-- ============================================================================
-- MechanismAdapter.lua — 机制层适配器
-- 解耦渲染层与机制层，提供：
--   1. 统一 API 门面（转发 + stub 兜底）
--   2. 坐标映射（机制坐标 → 十字地图像素）
--   3. PREP 子状态拆分（DEPLOY / QUIZ 渲染子状态）
--   4. 内部事件总线（跨 Widget 通信）
-- ============================================================================

local SM         = require("systems.state_machine")
local Quiz       = require("systems.quiz")
local Personality = require("systems.personality")
local Talent     = require("systems.talent")
local Battlefield = require("systems.battlefield")
local NUM        = require("systems.numerical")
local CFG        = require("data.config")
local RC         = require("rendering.RenderConfig")
local SaveMgr    = require("systems.save_manager")
local Milestones = require("systems.milestones")

local MA = {}

-- ============================================================================
-- 屏幕映射参数（与 battlefield.setFieldSize 同步计算，用于粒子坐标反算）
-- ============================================================================
local screenMapScale_   = 1.0
local screenMapCenterX_ = 200
local screenMapCenterY_ = 400

-- ============================================================================
-- 内部事件总线（渲染层内部通信）
-- ============================================================================
local eventBus_ = {}

--- 订阅内部事件
---@param event string
---@param callback function
function MA.on(event, callback)
    if not eventBus_[event] then eventBus_[event] = {} end
    table.insert(eventBus_[event], callback)
end

--- 发布内部事件
---@param event string
function MA.emit(event, ...)
    if eventBus_[event] then
        for _, cb in ipairs(eventBus_[event]) do
            cb(...)
        end
    end
end

--- 清除所有事件监听
function MA.clearEvents()
    eventBus_ = {}
end

-- ============================================================================
-- 渲染子状态管理
-- 机制层 DEPLOY 和 QUIZ 是独立状态，渲染层需要追踪子阶段
-- ============================================================================
local renderSubState_ = "NONE"
-- 可选值: "NONE", "DEPLOY", "QUIZ", "TALENT_PICK",
--          "BATTLE", "WAVE_CLEAR", "TITLE", "GAME_OVER", "SETTLEMENT"

--- 获取当前渲染子状态
---@return string
function MA.getRenderSubState()
    return renderSubState_
end

--- 同步渲染子状态（由 main.lua 的状态机回调驱动）
---@param subState string
function MA.setRenderSubState(subState)
    local old = renderSubState_
    renderSubState_ = subState
    if old ~= subState then
        MA.emit("subStateChanged", subState, old)
    end
end

-- ============================================================================
-- 状态机转发
-- ============================================================================
MA.SM = SM

--- 快捷访问状态枚举
MA.STATES = SM.STATES

-- ============================================================================
-- 战场数据转发（直接代理现有 API）
-- ============================================================================

--- 逻辑坐标 → 地图坐标（水晶原点 → 地图像素）
--- 逻辑坐标以水晶(0,0)为原点，范围约 ±280
--- 地图坐标以左上角(0,0)为原点，范围 0~560
---@param lx number 逻辑坐标 x
---@param ly number 逻辑坐标 y
---@return number mapX, number mapY
local function logicToMap(lx, ly)
    return RC.MAP.TOTAL_W / 2 + lx,
           RC.MAP.TOTAL_H / 2 + ly
end

--- 获取我方单位列表（坐标已转为地图坐标）
---@return table[] units
function MA.getPlayerUnits()
    local raw = Battlefield.getPlayerUnits()
    for _, u in ipairs(raw) do
        u.x, u.y = logicToMap(u.lx, u.ly)
    end
    return raw
end

--- 获取敌方单位列表（坐标已转为地图坐标）
---@return table[] units
function MA.getEnemyUnits()
    local raw = Battlefield.getEnemyUnits()
    for _, u in ipairs(raw) do
        u.x, u.y = logicToMap(u.lx, u.ly)
    end
    return raw
end

--- 获取战场粒子特效列表（屏幕坐标 → 地图坐标）
--- battlefield 存储的是屏幕坐标（logicToScreen 产生），
--- 但 DrawParticles 在 nvgTranslate 后的地图坐标空间绘制，
--- 因此需要反算：screen → logic → map
---@return table[] particles
function MA.getParticles()
    local raw = Battlefield.getParticles()
    local mapHW = RC.MAP.TOTAL_W / 2
    local mapHH = RC.MAP.TOTAL_H / 2
    local scale = screenMapScale_
    local result = {}

    for i, p in ipairs(raw) do
        -- 不修改原始数据（battlefield 每帧更新 p.y += vy*dt），返回坐标转换后的副本
        local mx, my = p.x, p.y
        if scale > 0 then
            local lx = (p.x - screenMapCenterX_) / scale
            local ly = (p.y - screenMapCenterY_) / scale
            mx = mapHW + lx
            my = mapHH + ly
        end
        result[i] = {
            x = mx, y = my,
            text = p.text,
            color = p.color,
            timer = p.timer,
            duration = p.duration,
        }
    end
    return result
end

--- 获取存活数量
---@return number playerAlive, number enemyAlive
function MA.getAliveCount()
    return Battlefield.getAliveCount()
end

--- 获取当前波次号
---@return number
function MA.getCurrentWave()
    return Battlefield.getCurrentWave()
end

--- 获取战斗统计
---@return table stats {kills, bossKills, totalDamage}
function MA.getBattleStats()
    return Battlefield.getBattleStats()
end

--- 获取战场布局
---@return table field
function MA.getField()
    return Battlefield.getField()
end

-- ============================================================================
-- 水晶 API（stub — 等机制层实现 getCrystal()）
-- ============================================================================

--- 获取水晶数据（始终返回地图坐标）
---@return table {x, y, hp, maxHp, radius}
function MA.getCrystal()
    -- 始终使用地图中心坐标，机制层 getCrystal 返回逻辑坐标 (0,0)
    -- 而渲染管线 nvgTranslate 后期望地图坐标 (TOTAL_W/2, TOTAL_H/2)
    local cx = RC.MAP.TOTAL_W / 2
    local cy = RC.MAP.TOTAL_H / 2

    if Battlefield.getCrystal then
        local c = Battlefield.getCrystal()
        -- 攻击目标的地图坐标（供 CrystalRenderer 绘制攻击特效）
        local atkTargetX, atkTargetY = nil, nil
        if c.atkTarget and c.atkTarget.alive then
            atkTargetX = RC.MAP.TOTAL_W / 2 + c.atkTarget.lx
            atkTargetY = RC.MAP.TOTAL_H / 2 + c.atkTarget.ly
        end
        return {
            x = cx,
            y = cy,
            hp = c.hp,
            maxHp = c.maxHp,
            radius = c.radius or RC.CRYSTAL.COLLISION_R,
            atkTimer = c.atkTimer or 0,
            atkTargetX = atkTargetX,
            atkTargetY = atkTargetY,
        }
    end

    -- Stub: 从 playerBase 合成
    local base = Battlefield.getPlayerBase()
    return {
        x = cx,
        y = cy,
        hp = base.hp,
        maxHp = base.maxHp,
        radius = RC.CRYSTAL.COLLISION_R,
    }
end

-- ============================================================================
-- 方向 API（stub — 等机制层实现 getActiveDirections()）
-- ============================================================================

--- 获取活跃方向
---@return table {north=bool, south=bool, east=bool, west=bool}
function MA.getActiveDirections()
    if Battlefield.getActiveDirections then
        return Battlefield.getActiveDirections()
    end
    -- Stub: 根据波次渐进解锁
    local wave = Battlefield.getCurrentWave()
    return {
        north = true,               -- 波1就有北
        south = wave >= 5,
        east  = wave >= 10,
        west  = wave >= 15,
    }
end

-- ============================================================================
-- 调兵 API（stub — 等机制层实现 deployUnit()）
-- ============================================================================

--- 发送调兵指令
---@param unitId number|string 兵种类型ID
---@param mapX number 目标X（地图像素坐标，左上角=0）
---@param mapY number 目标Y（地图像素坐标，左上角=0）
---@return boolean success
function MA.deployUnit(unitId, mapX, mapY)
    -- 地图像素坐标 → 逻辑坐标（水晶原点 = 地图中心）
    local halfW = RC.MAP.TOTAL_W / 2
    local halfH = RC.MAP.TOTAL_H / 2
    local logicX = mapX - halfW
    local logicY = mapY - halfH

    if Battlefield.deployUnit then
        local ok, clamped, clampedLX, clampedLY = Battlefield.deployUnit(unitId, logicX, logicY)
        -- P0-C3: 目标被大幅钳制 → 发出 moveBlocked 事件（渲染层显示红X+音效）
        if clamped and clampedLX then
            MA.emit("moveBlocked", clampedLX + halfW, clampedLY + halfH, mapX, mapY)
        end
        return ok
    end
    -- Stub: 打印日志
    print(string.format("[Adapter] deployUnit stub: unit=%s → map(%.0f,%.0f) logic(%.0f,%.0f)",
        tostring(unitId), mapX, mapY, logicX, logicY))
    return true
end

--- RTS 框选调兵：按单位 ID 列表移动到目标位置（地图像素坐标）
---@param unitIds table 单位 ID 数组
---@param mapX number 目标 X（地图像素坐标）
---@param mapY number 目标 Y（地图像素坐标）
---@return number movedCount
function MA.moveUnits(unitIds, mapX, mapY)
    local halfW = RC.MAP.TOTAL_W / 2
    local halfH = RC.MAP.TOTAL_H / 2
    local logicX = mapX - halfW
    local logicY = mapY - halfH

    if Battlefield.moveUnits then
        local cnt, clamped, clampedLX, clampedLY = Battlefield.moveUnits(unitIds, logicX, logicY)
        -- P0-C3: 目标被大幅钳制 → 发出 moveBlocked 事件
        if clamped and clampedLX then
            MA.emit("moveBlocked", clampedLX + halfW, clampedLY + halfH, mapX, mapY)
        end
        return cnt
    end
    print(string.format("[Adapter] moveUnits stub: %d units → map(%.0f,%.0f)",
        #unitIds, mapX, mapY))
    return #unitIds
end

-- ============================================================================
-- 十字地图 API（stub — 等机制层实现 getCrossMap()）
-- ============================================================================

--- 获取十字地图几何信息
---@return table crossMap
function MA.getCrossMap()
    -- 始终由渲染层计算像素坐标结构，机制层只提供逻辑常量
    -- （Battlefield.getCrossMap 返回的是 centerSize/armWidth 等原始值，无 center/arms 像素结构）
    local cs = RC.MAP.CENTER_SIZE
    local aw = RC.MAP.ARM_WIDTH
    local al = RC.MAP.ARM_LENGTH
    local hw = RC.MAP.TOTAL_W / 2   -- 280
    local hh = RC.MAP.TOTAL_H / 2   -- 280

    return {
        center = {
            x = hw - cs / 2,        -- 200
            y = hh - cs / 2,        -- 200
            w = cs,                  -- 160
            h = cs,                  -- 160
        },
        arms = {
            north = { x = hw - aw / 2, y = 0,               w = aw, h = al },
            south = { x = hw - aw / 2, y = hh + cs / 2,     w = aw, h = al },
            west  = { x = 0,           y = hh - aw / 2,     w = al, h = aw },
            east  = { x = hw + cs / 2, y = hh - aw / 2,     w = al, h = aw },
        },
        tileSize = RC.MAP.TILE_SIZE,
        totalW = RC.MAP.TOTAL_W,
        totalH = RC.MAP.TOTAL_H,
    }
end

-- ============================================================================
-- 坐标映射：机制坐标 → 地图像素
-- 机制层目前使用线性坐标(TOP/BOTTOM/LEFT/RIGHT)
-- 渲染层使用十字地图像素坐标
-- ============================================================================

--- 将机制层逻辑坐标映射到十字地图坐标
--- 逻辑坐标以水晶(0,0)为原点 → 地图坐标以左上角(0,0)为原点
---@param mx number 机制层逻辑 x
---@param my number 机制层逻辑 y
---@return number mapX, number mapY 十字地图像素坐标
function MA.mechanismToMapXY(mx, my)
    return logicToMap(mx, my)
end

-- ============================================================================
-- 答题/人格/天赋转发
-- ============================================================================
MA.Quiz = Quiz
MA.Personality = Personality
MA.Talent = Talent
MA.Numerical = NUM
MA.Config = CFG

-- ============================================================================
-- 战斗事件检测（帧对比 → 发出渲染事件，驱动 BattleFX）
-- ============================================================================
local prevCrystalHp_ = -1
local prevPlayerAlive_ = {}   -- [index] = alive
local prevEnemyAlive_ = {}    -- [index] = alive
local prevDirs_ = {}          -- {north=bool, ...}
local combatHitCooldown_ = 0  -- 战斗命中音效节流计时

--- 每帧调用：对比前后帧数据，emit 渲染层事件
---@param dt number
function MA.detectBattleEvents(dt)
    dt = dt or 0.016
    -- 水晶受击 → screenShake
    local crystal = MA.getCrystal()
    if prevCrystalHp_ > 0 and crystal.hp < prevCrystalHp_ then
        MA.emit("crystalHit", crystal.hp, crystal.maxHp)
    end
    prevCrystalHp_ = crystal.hp

    -- 敌方死亡 → deathAnim + hitFlash (在击杀时触发)
    local enemies = Battlefield.getEnemyUnits()
    for i, eu in ipairs(enemies) do
        local wasAlive = prevEnemyAlive_[i]
        if wasAlive and not eu.alive then
            -- 死亡：发出事件（传递地图坐标）
            local mx, my = logicToMap(eu.lx, eu.ly)
            MA.emit("enemyDeath", mx, my, eu.isBoss, eu.type)
        end
        prevEnemyAlive_[i] = eu.alive
    end
    -- 清理多余的旧记录
    for i = #enemies + 1, #prevEnemyAlive_ do
        prevEnemyAlive_[i] = nil
    end

    -- 我方死亡
    local players = Battlefield.getPlayerUnits()
    for i, pu in ipairs(players) do
        local wasAlive = prevPlayerAlive_[i]
        if wasAlive and not pu.alive then
            local mx, my = logicToMap(pu.lx, pu.ly)
            MA.emit("playerDeath", mx, my, false, pu.type)
        end
        prevPlayerAlive_[i] = pu.alive
    end
    for i = #players + 1, #prevPlayerAlive_ do
        prevPlayerAlive_[i] = nil
    end

    -- 方向解锁
    local dirs = MA.getActiveDirections()
    for _, d in ipairs({"north", "south", "east", "west"}) do
        if dirs[d] and not prevDirs_[d] then
            MA.emit("directionUnlocked", d)
        end
    end
    prevDirs_ = { north = dirs.north, south = dirs.south, east = dirs.east, west = dirs.west }

    -- 战斗命中（节流 0.3s，避免音效过于密集）
    combatHitCooldown_ = math.max(0, combatHitCooldown_ - dt)
    if Battlefield.hasCombatHitThisFrame() and combatHitCooldown_ <= 0 then
        MA.emit("combatHit")
        combatHitCooldown_ = 0.3
    end

    -- VFX 详细命中事件（每帧每次命中都发，不节流，供 VFXRenderer 使用）
    if Battlefield.getCombatHits then
        local hits = Battlefield.getCombatHits()
        for _, h in ipairs(hits) do
            MA.emit("combatHitDetail", {
                ax = RC.MAP.TOTAL_W / 2 + h.ax,  -- 地图坐标
                ay = RC.MAP.TOTAL_H / 2 + h.ay,
                tx = RC.MAP.TOTAL_W / 2 + h.tx,
                ty = RC.MAP.TOTAL_H / 2 + h.ty,
                dmg  = h.dmg,
                role = h.role,
                isCrit = h.isCrit,
                isKill = h.isKill,
                targetIsEnemy = h.targetIsEnemy,
            })
        end
    end

    -- BOSS 出场
    if Battlefield.hasBossSpawnedThisFrame() then
        MA.emit("bossSpawned")
    end
end

--- 重置事件检测状态（新一局时调用）
local function resetEventDetection()
    prevCrystalHp_ = -1
    prevPlayerAlive_ = {}
    prevEnemyAlive_ = {}
    prevDirs_ = {}
    combatHitCooldown_ = 0
end

-- ============================================================================
-- 初始化与重置
-- ============================================================================

--- 初始化适配器
function MA.init()
    renderSubState_ = "NONE"
    MA.clearEvents()
    resetEventDetection()
    -- 初始化存档管理器
    SaveMgr.init({
        battlefield  = Battlefield,
        personality  = Personality,
        quiz         = Quiz,
        talent       = Talent,
        milestones   = Milestones,
    })
    print("[Adapter] Initialized")
end

--- 游戏重置（新一局）
function MA.resetGame()
    Quiz.reset()
    Personality.reset()
    Talent.reset()
    Battlefield.reset()
    renderSubState_ = "NONE"
    print("[Adapter] Game reset")
end

--- 设置战场尺寸（同时同步计算屏幕映射参数，用于粒子坐标反算）
---@param w number
---@param h number
function MA.setFieldSize(w, h)
    Battlefield.setFieldSize(w, h)

    -- 复制 battlefield.setFieldSize 的计算逻辑，保持同步
    local padding = 10
    local hudH = 44
    local availW = w - padding * 2
    local availH = h - hudH - padding * 2
    local TOTAL_SIZE = RC.MAP.TOTAL_W  -- 正方形地图，W==H

    screenMapScale_   = math.min(availW / TOTAL_SIZE, availH / TOTAL_SIZE)
    screenMapCenterX_ = w / 2
    screenMapCenterY_ = hudH + padding + availH / 2
    print(string.format("[Adapter] Screen mapping synced: scale=%.3f, center=(%.0f,%.0f)",
        screenMapScale_, screenMapCenterX_, screenMapCenterY_))
end

--- 战场更新（每帧）
---@param dt number
---@return string|nil result "wave_clear"|"base_destroyed"|nil
function MA.updateBattle(dt)
    return Battlefield.update(dt)
end

--- 开始下一波
---@return table info
function MA.startNextWave()
    return Battlefield.startNextWave()
end

--- 应用灵魂燃烧天赋
function MA.applySoulBurn()
    if Battlefield.applySoulBurn then
        Battlefield.applySoulBurn()
    end
end

-- ============================================================================
-- 开发者工具接口
-- ============================================================================
MA.Dev = {}

--- 清场：所有敌人立即死亡，自然触发 wave_clear
function MA.Dev.clearEnemies()
    Battlefield.devClearEnemies()
end

--- 跳波标志（main.lua 在 update 中轮询）
MA.Dev._skipWaveFlag = false

--- 请求跳过当前波次（跳过quiz+天赋，直接下一波）
function MA.Dev.requestSkipWave()
    MA.Dev._skipWaveFlag = true
end

--- main.lua 轮询用：消费跳波请求
function MA.Dev.consumeSkipWave()
    if MA.Dev._skipWaveFlag then
        MA.Dev._skipWaveFlag = false
        return true
    end
    return false
end

-- ============================================================================
-- 存档系统 API（转发 SaveManager）
-- ============================================================================

--- 保存游戏（波间调用）
---@param extraState table|nil 额外需要持久化的渲染层状态 { endlessMode }
---@param callback function|nil function(ok, msg)
function MA.saveGame(extraState, callback)
    SaveMgr.save(extraState, callback)
end

--- 加载游戏（异步：先读本地，再读云端择优，自动 deserialize）
---@param callback function function(ok, info) info={ wave, source, gameState }
function MA.loadGame(callback)
    SaveMgr.load(function(ok, envelope)
        if not ok or not envelope then
            callback(false, nil)
            return
        end
        -- deserialize 到各机制模块
        local success, err = pcall(MA.restoreFromSave, envelope)
        if success then
            local wave = envelope.data.battlefield and envelope.data.battlefield.currentWave or 0
            callback(true, {
                wave      = wave,
                source    = envelope._source or "unknown",
                gameState = envelope.data.gameState or {},
            })
        else
            print("[Adapter] restoreFromSave FAILED: " .. tostring(err))
            callback(false, nil)
        end
    end)
end

--- 异步查询是否存在存档（用于标题画面 "继续游戏" 按钮显隐）
---@param callback function function(exists)
function MA.hasSave(callback)
    SaveMgr.hasSave(callback)
end

--- 删除存档（本地+云端）
function MA.deleteSave()
    SaveMgr.deleteSave()
end

--- 从已加载的存档信封中恢复所有机制层状态
---@param envelope table SaveManager.load 回调中的 data 参数
function MA.restoreFromSave(envelope)
    local d = envelope.data or {}

    -- 按依赖顺序恢复：personality → talent → quiz → battlefield → milestones
    Personality.deserialize(d.personality)
    Talent.deserialize(d.talent)
    Quiz.deserialize(d.quiz)
    Battlefield.deserialize(d.battlefield)
    if Milestones.loadSave and d.milestones then
        Milestones.loadSave(d.milestones)
    end

    -- 重新注册天赋回调已在 Battlefield.deserialize 内部完成
    print("[Adapter] All modules restored from save")
end

return MA
