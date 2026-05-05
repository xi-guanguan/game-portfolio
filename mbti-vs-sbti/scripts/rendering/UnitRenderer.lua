-- ============================================================================
-- UnitRenderer.lua — 兵种/敌人全身立绘渲染
-- 无框全身立绘 + 底部阴影 + 摇晃动画 + HP条 + BOSS光环
-- ============================================================================

local UI = require("urhox-libs/UI")
local RC = require("rendering.RenderConfig")
local SC = require("rendering.SpriteCache")

local UR = {}

-- 全局动画计时器（由外部每帧调用 update 累加）
local animTime_ = 0

--- 当前选中的兵种 MBTI 代码（nil = 未选中）
---@type string|nil
local selectedType_ = nil

--- 选中信息浮窗自动消失计时器
local selectInfoTimer_ = 0
local SELECT_INFO_DURATION = 3.0  -- 选中信息显示时长

-- ── P2-A: 升级成长动画状态 ──
-- key=mbtiCode, value={ timer=number, duration=number, color={r,g,b} }
local growthState_ = {}

-- ── Phase2: fidget 偶发行为状态机 ──
-- key=unitId, value={ type=string, timer=number, dur=number, amp=number, seed=number }
local fidgetState_ = {}
-- aura 类型使用累计时间而非概率触发
local auraAccum_ = {}  -- key=unitId, value=number(累积秒数)

-- ── Phase3: 水晶受损全员抖动 ──
local crystalShakeTimer_ = 0
local CRYSTAL_SHAKE_DUR = 0.12   -- 抖动持续(s)
local CRYSTAL_SHAKE_AMP = 3      -- 抖动幅度(px)

-- ── Phase2 扩展: BOSS出场微颤 ──
local bossAppearTimer_ = 0

-- ── Phase2 扩展: idle 久站打哈欠追踪 ──
-- key=unitId, value=number (连续idle秒数；移动/战斗时重置为0)
local idleSince_ = {}

-- ── Phase2 扩展: 同色组对视 ──
local gazeAccum_ = 0  -- 全局对视检查累计时间
-- key=unitId, value={ targetAngle=number, timer=number, dur=number }
local gazeState_ = {}

--- 触发水晶受损抖动（由外部事件调用）
function UR.triggerCrystalShake()
    crystalShakeTimer_ = CRYSTAL_SHAKE_DUR
end

--- 触发BOSS出场全员微颤（由外部 bossSpawned 事件调用）
function UR.triggerBossAppear()
    bossAppearTimer_ = RC.IDLE.BOSS_APPEAR.DUR
end

--- 更新动画计时器
---@param dt number
function UR.update(dt)
    animTime_ = animTime_ + dt
    -- 选中信息浮窗计时
    if selectedType_ and selectInfoTimer_ > 0 then
        selectInfoTimer_ = selectInfoTimer_ - dt
    end
    -- 水晶抖动衰减
    if crystalShakeTimer_ > 0 then
        crystalShakeTimer_ = crystalShakeTimer_ - dt
    end
    -- P2-A: 成长动画计时器衰减
    for code, g in pairs(growthState_) do
        g.timer = g.timer - dt
        if g.timer <= 0 then
            growthState_[code] = nil
        end
    end
    -- fidget 计时器衰减
    for uid, f in pairs(fidgetState_) do
        f.timer = f.timer - dt
        if f.timer <= 0 then
            fidgetState_[uid] = nil
        end
    end
    -- aura 累计时间（support 角色周期触发用）
    for uid, acc in pairs(auraAccum_) do
        auraAccum_[uid] = acc + dt
    end
    -- Phase2: BOSS出场微颤衰减
    if bossAppearTimer_ > 0 then
        bossAppearTimer_ = bossAppearTimer_ - dt
    end
    -- Phase2: 对视计时器衰减
    for uid, g in pairs(gazeState_) do
        g.timer = g.timer - dt
        if g.timer <= 0 then
            gazeState_[uid] = nil
        end
    end
    -- Phase2: 对视检查累计
    gazeAccum_ = gazeAccum_ + dt
end

--- 重置
function UR.reset()
    animTime_ = 0
    selectedType_ = nil
    selectInfoTimer_ = 0
    fidgetState_ = {}
    auraAccum_ = {}
    crystalShakeTimer_ = 0
    growthState_ = {}
    bossAppearTimer_ = 0
    idleSince_ = {}
    gazeAccum_ = 0
    gazeState_ = {}
end

--- P2-A: 触发指定兵种的成长动画（所有该类型单位同时播放）
---@param mbtiCode string MBTI 代码
---@param color table {r, g, b} 色组颜色
function UR.triggerGrowth(mbtiCode, color)
    growthState_[mbtiCode] = {
        timer = RC.FX.LVUP_GROWTH_DUR,
        duration = RC.FX.LVUP_GROWTH_DUR,
        color = color or { 200, 180, 255 },
    }
end

--- 设置选中兵种类型
---@param mbtiType string|nil
function UR.setSelectedType(mbtiType)
    selectedType_ = mbtiType
    selectInfoTimer_ = SELECT_INFO_DURATION
end

--- 获取选中兵种类型
---@return string|nil
function UR.getSelectedType()
    return selectedType_
end

--- Phase2 扩展: 同色组对视检查（由外部每帧调用，内部按 INTERVAL 节流）
--- 遍历玩家单位列表，找到同色组且距离足够近的一对，触发对视 fidget
---@param units table[] 玩家单位列表 {id, x, y, type, alive, state, ...}
function UR.checkMutualGaze(units)
    local cfg = RC.IDLE.MUTUAL_GAZE
    if gazeAccum_ < cfg.INTERVAL then return end
    gazeAccum_ = 0  -- 重置累计

    if math.random() > cfg.CHANCE then return end  -- 概率门槛

    -- 收集 idle 状态的玩家单位，按色组分桶
    local buckets = {}  -- key=groupName, value={{id,x,y}, ...}
    for _, u in ipairs(units) do
        if u.alive and u.state ~= "moving" and u.state ~= "deploying" then
            local group = RC.MBTI_TO_GROUP[u.type]
            if group then
                if not buckets[group] then buckets[group] = {} end
                table.insert(buckets[group], { id = u.id, x = u.x, y = u.y })
            end
        end
    end

    -- 在每个色组桶中找距离最近的一对
    local bestPair, bestDist = nil, cfg.DIST_THRESHOLD + 1
    for _, bucket in pairs(buckets) do
        if #bucket >= 2 then
            for i = 1, #bucket - 1 do
                for j = i + 1, #bucket do
                    local a, b = bucket[i], bucket[j]
                    local dx = a.x - b.x
                    local dy = a.y - b.y
                    local dist = math.sqrt(dx * dx + dy * dy)
                    if dist < bestDist and dist > 0 then
                        bestDist = dist
                        bestPair = { a, b }
                    end
                end
            end
        end
    end

    -- 触发对视：双方各倾斜向对方
    if bestPair then
        local a, b = bestPair[1], bestPair[2]
        -- 计算 a→b 方向，用倾斜角度表示（正=右倾，负=左倾）
        local tiltA = (b.x > a.x) and 4.0 or -4.0
        local tiltB = (a.x > b.x) and 4.0 or -4.0

        -- 只在没有其他 fidget 时触发
        if not fidgetState_[a.id] then
            fidgetState_[a.id] = { type = "gaze", timer = cfg.DUR, dur = cfg.DUR, amp = tiltA }
        end
        if not fidgetState_[b.id] then
            fidgetState_[b.id] = { type = "gaze", timer = cfg.DUR, dur = cfg.DUR, amp = tiltB }
        end
    end
end

-- ============================================================================
-- 单个单位绘制
-- ============================================================================

--- 绘制单个单位（调用前 nvg 已在地图坐标空间）
---@param nvg NVGContextWrapper
---@param u table 单位数据 {x, y, hp, maxHp, alive, typeId, isBoss, name, color, ...}
---@param isPlayer boolean
function UR.drawUnit(nvg, u, isPlayer)
    if not u.alive then return end
    -- BUG-6: 出生延迟期间不渲染
    if u._spawnDelay and u._spawnDelay > 0 then return end

    local ux = u.x
    local uy = u.y
    local isBoss = u.isBoss
    local spriteSize = isBoss and RC.UNIT.SPRITE_SIZE_BOSS or RC.UNIT.SPRITE_SIZE

    -- ── 出生动画 ──
    local spawnAlpha = 1.0
    local spawnScale = 1.0
    if u._spawnTimer and u._spawnDuration and u._spawnTimer < u._spawnDuration then
        local t = u._spawnTimer / u._spawnDuration  -- 0→1
        -- alpha: 线性淡入
        spawnAlpha = t
        -- scale: 0.3→1.0 easeOutBack
        local s = 1.70158
        local t1 = t - 1
        spawnScale = 0.3 + 0.7 * (t1 * t1 * ((s + 1) * t1 + s) + 1)
    end

    -- ── 动画参数计算 ──
    local wobbleAngle = 0
    local scaleX = 1.0
    local scaleY = 1.0
    local offsetY = 0

    local offsetX = 0

    if u.state == "moving" or u.state == "deploying" then
        -- 行军摇晃（保持原有逻辑）
        wobbleAngle = math.sin(animTime_ * RC.UNIT.WOBBLE_SPEED + (u.id or 0))
            * RC.UNIT.WOBBLE_ANGLE
        -- Phase2: 移动中重置idle计时
        idleSince_[u.id or 0] = 0
    else
        -- ── idle 微动画（活人感 Phase 1） ──
        local role = u.role or "support"
        local p = RC.IDLE[role] or RC.IDLE.DEFAULT
        local uid = u.id or 0
        local phase = uid * RC.IDLE.PHASE_STEP
        local t2pi = animTime_ * 2 * math.pi

        -- 呼吸缩放：Y轴为主，X轴幅度减半（自然胸腔起伏感）
        scaleY = 1.0 + p.breathAmp * math.sin(t2pi * p.breathFreq + phase)
        scaleX = 1.0 + p.breathAmp * 0.5 * math.sin(t2pi * p.breathFreq + phase)

        -- 重心晃动（错开相位避免同步）
        wobbleAngle = p.swayAngle * math.sin(t2pi * p.swayFreq + phase * 1.3)

        -- 上下漂浮
        offsetY = p.bobAmp * math.sin(t2pi * p.bobFreq + phase * 0.9)

        -- BOSS 额外脉冲：叠加低频缩放
        if isBoss then
            local bossPulse = 0.015 * math.sin(t2pi * 0.4 + phase * 0.5)
            scaleX = scaleX + bossPulse
            scaleY = scaleY + bossPulse
        end

        -- ── Phase2 扩展: idle 久站计时 + 打哈欠触发 ──
        if isPlayer then
            idleSince_[uid] = (idleSince_[uid] or 0) + (1.0 / 60.0)  -- 近似dt
            local yawnCfg = RC.IDLE.YAWN
            if idleSince_[uid] >= yawnCfg.IDLE_THRESHOLD
                and not fidgetState_[uid]
                and math.random() < yawnCfg.CHANCE then
                fidgetState_[uid] = {
                    type = "yawn",
                    timer = yawnCfg.DUR,
                    dur = yawnCfg.DUR,
                    amp = yawnCfg.SCALE_Y,
                    seed = yawnCfg.TILT_ANGLE,
                }
                idleSince_[uid] = 0  -- 重置，避免连续触发
            end
        end

        -- ── Phase2: fidget 偶发行为 ──
        local fidget = fidgetState_[uid]
        if fidget then
            -- 正在播放偶发动画，计算归一化进度 t: 1→0
            local t = math.max(0, fidget.timer / fidget.dur)
            if fidget.type == "bounce" then
                -- 弹跳：easeOutBounce 风格——快速拉伸然后回弹
                local peak = math.sin(t * math.pi)  -- 0→1→0 正弦弧
                scaleY = scaleY + (fidget.amp - 1.0) * peak
                scaleX = scaleX - (fidget.amp - 1.0) * peak * 0.3  -- 横向微缩
                offsetY = offsetY - peak * 4  -- 向上位移
            elseif fidget.type == "lookAround" then
                -- 张望：快速左右扭头 sin(4π*t) → 两个来回
                wobbleAngle = wobbleAngle + fidget.amp * math.sin(t * 4 * math.pi) * t
            elseif fidget.type == "twitch" then
                -- 抖动：随机方向高频位移
                local seed = fidget.seed or 0
                offsetX = offsetX + fidget.amp * math.sin(t * 30 + seed) * t
                offsetY = offsetY + fidget.amp * math.cos(t * 37 + seed * 1.3) * t
            elseif fidget.type == "yawn" then
                -- 打哈欠：纵向拉伸 + 微后仰，正弦弧形 0→peak→0
                local peak = math.sin(t * math.pi)
                scaleY = scaleY + (fidget.amp - 1.0) * peak
                scaleX = scaleX - (fidget.amp - 1.0) * peak * 0.2  -- 横向微缩
                wobbleAngle = wobbleAngle - fidget.seed * peak  -- 后仰(负=向后)
            elseif fidget.type == "gaze" then
                -- 对视：朝目标方向轻微倾斜
                wobbleAngle = wobbleAngle + fidget.amp * math.sin(t * math.pi)
            end
            -- glow 和 aura 在精灵绘制后叠加，不影响 transform
        elseif p.fidgetType and isPlayer then
            -- 尝试触发新偶发行为（仅玩家单位）
            if p.fidgetType == "aura" then
                -- aura: 确定性周期触发
                if auraAccum_[uid] == nil then
                    -- 首次：用相位错开初始值，避免所有 support 同时触发
                    auraAccum_[uid] = (uid * 1.3) % (p.fidgetInterval or 4.0)
                end
                local acc = auraAccum_[uid]
                if acc >= (p.fidgetInterval or 4.0) then
                    fidgetState_[uid] = { type = "aura", timer = p.fidgetDur, dur = p.fidgetDur, amp = p.fidgetAmp }
                    auraAccum_[uid] = 0
                end
            elseif math.random() < (p.fidgetChance or 0) then
                fidgetState_[uid] = {
                    type = p.fidgetType,
                    timer = p.fidgetDur,
                    dur = p.fidgetDur,
                    amp = p.fidgetAmp or 1.0,
                    seed = math.random() * 100,
                }
            end
        end

        -- ── Phase3: 水晶受损全员抖动 ──
        if crystalShakeTimer_ > 0 and isPlayer then
            local shakeT = crystalShakeTimer_ / CRYSTAL_SHAKE_DUR  -- 1→0 衰减
            offsetX = offsetX + CRYSTAL_SHAKE_AMP * (math.random() - 0.5) * 2 * shakeT
        end

        -- ── Phase2 扩展: BOSS出场全员微颤 ──
        if bossAppearTimer_ > 0 and isPlayer then
            local baCfg = RC.IDLE.BOSS_APPEAR
            local baT = bossAppearTimer_ / baCfg.DUR  -- 1→0 衰减
            -- 高频抖动（比水晶抖动更细腻、持续更久）
            offsetX = offsetX + baCfg.AMP * math.sin(animTime_ * 80 + uid * 7) * baT
            offsetY = offsetY + baCfg.RECOIL * baT  -- 全员微退（向下=远离前线方向）
        end

        -- ── Phase3: 敌人接近警觉态 ──
        if isPlayer and u.nearestEnemyDist then
            local alertRange = (u.attackRange or 60) * 2.5
            if u.nearestEnemyDist < alertRange then
                -- 敌人在感知范围内：呼吸加速(频率×1.5效果 → 额外叠加高频微颤)
                local urgency = 1.0 - (u.nearestEnemyDist / alertRange)  -- 0→1 越近越紧张
                local alertTremor = urgency * 0.5 * math.sin(t2pi * 3.0 + phase)
                wobbleAngle = wobbleAngle + alertTremor
            end
        end
    end

    nvgSave(nvg)

    -- 出生动画：全局透明度
    if spawnAlpha < 1.0 then
        nvgGlobalAlpha(nvg, spawnAlpha)
    end

    nvgTranslate(nvg, ux + offsetX, uy + offsetY)

    -- 出生动画：从底部中心弹出
    if spawnScale < 0.99 then
        nvgTranslate(nvg, 0, spriteSize / 2)
        nvgScale(nvg, spawnScale, spawnScale)
        nvgTranslate(nvg, 0, -spriteSize / 2)
    end

    -- ── P2-A: 成长动画叠加缩放 ──
    local growthFlashAlpha = 0  -- 闪白叠加 alpha (0=无)
    local growth = isPlayer and growthState_[u.type]
    if growth then
        local gt = 1.0 - (growth.timer / growth.duration)  -- 0→1
        -- 缩放：easeOutBack 弹性放大再缩回
        local peakT = 0.35  -- 在 35% 处达到最大
        local growScale
        if gt < peakT then
            local st = gt / peakT
            growScale = 1.0 + (RC.FX.LVUP_GROWTH_SCALE - 1.0) * st
        else
            local st = (gt - peakT) / (1.0 - peakT)
            growScale = RC.FX.LVUP_GROWTH_SCALE - (RC.FX.LVUP_GROWTH_SCALE - 1.0) * st
        end
        scaleX = scaleX * growScale
        scaleY = scaleY * growScale
        -- 闪白：前 LVUP_FLASH_DUR 内全白叠加
        local flashRatio = RC.FX.LVUP_FLASH_DUR / growth.duration
        if gt < flashRatio then
            growthFlashAlpha = math.floor(200 * (1.0 - gt / flashRatio))
        end
    end

    -- 变换中心在底部中点：先平移到脚底 → 旋转+缩放 → 再平移回来
    local needTransform = (wobbleAngle ~= 0) or (scaleX ~= 1.0) or (scaleY ~= 1.0)
    if needTransform then
        nvgTranslate(nvg, 0, spriteSize / 2)
        if wobbleAngle ~= 0 then
            nvgRotate(nvg, math.rad(wobbleAngle))
        end
        if scaleX ~= 1.0 or scaleY ~= 1.0 then
            nvgScale(nvg, scaleX, scaleY)
        end
        nvgTranslate(nvg, 0, -spriteSize / 2)
    end

    -- ── 底部阴影 ──
    local shRx = RC.UNIT.SHADOW_RX
    local shRy = RC.UNIT.SHADOW_RY
    nvgBeginPath(nvg)
    nvgEllipse(nvg, 0, spriteSize / 2 - 2, shRx, shRy)
    nvgFillColor(nvg, nvgRGBA(0, 0, 0, RC.UNIT.SHADOW_ALPHA))
    nvgFill(nvg)

    -- ── 选中光圈（脚下脉冲白环） ──
    local isSelected = isPlayer and selectedType_ and (u.type == selectedType_)
    if isSelected then
        local ringR = RC.UNIT.SELECT_RING_R
        local pulse = RC.UNIT.SELECT_PULSE_MIN +
            (RC.UNIT.SELECT_PULSE_MAX - RC.UNIT.SELECT_PULSE_MIN) *
            (0.5 + 0.5 * math.sin(animTime_ * RC.UNIT.SELECT_PULSE_SPD * 2 * math.pi))
        local sc = RC.COLORS.SELECT_RING
        nvgBeginPath(nvg)
        nvgEllipse(nvg, 0, spriteSize / 2 - 2, ringR * pulse, ringR * pulse * 0.4)
        nvgStrokeColor(nvg, nvgRGBA(sc[1], sc[2], sc[3], sc[4]))
        nvgStrokeWidth(nvg, 2.0)
        nvgStroke(nvg)

        -- 内部淡填充
        nvgBeginPath(nvg)
        nvgEllipse(nvg, 0, spriteSize / 2 - 2, ringR * pulse, ringR * pulse * 0.4)
        nvgFillColor(nvg, nvgRGBA(sc[1], sc[2], sc[3], 30))
        nvgFill(nvg)
    end

    -- ── BOSS 脉冲光环 ──
    if isBoss then
        local pulse = 0.8 + 0.2 * math.sin(animTime_ * 3.0)
        local gc = RC.COLORS.BOSS_GLOW
        local glowR = spriteSize / 2 + 6
        nvgBeginPath(nvg)
        nvgCircle(nvg, 0, 0, glowR * pulse)
        nvgStrokeColor(nvg, nvgRGBA(gc[1], gc[2], gc[3], gc[4]))
        nvgStrokeWidth(nvg, 2)
        nvgStroke(nvg)
    end

    -- ── Phase3: 朝向翻转（面向左侧时水平翻转精灵） ──
    -- 用内层 Save/Restore 将翻转隔离到精灵+fidget 范围内，
    -- 防止 HP 条和标签气泡文字被镜像。
    local flipped = false
    nvgSave(nvg)  -- 内层保存：翻转作用域开始
    if u.facingAngle then
        -- facingAngle: 0=右, 90=下, 180=左, 270=上（顺时针角度）
        if u.facingAngle > 90 and u.facingAngle < 270 then
            nvgScale(nvg, -1, 1)
            flipped = true
        end
    end

    -- ── 全身立绘 ──
    local typeId = u.type or "ENFJ"
    local imgHandle = SC.getSprite(typeId, not isPlayer)

    if imgHandle and imgHandle > 0 then
        -- 获取原始图片尺寸以保持宽高比
        local imgW, imgH = SC.getSpriteSize(typeId, not isPlayer)
        local drawW, drawH
        if imgW > 0 and imgH > 0 then
            local aspect = imgW / imgH
            if aspect >= 1 then
                drawW = spriteSize
                drawH = spriteSize / aspect
            else
                drawH = spriteSize
                drawW = spriteSize * aspect
            end
        else
            drawW = spriteSize
            drawH = spriteSize
        end

        local drawX = -drawW / 2
        local drawY = -drawH / 2

        local imgPaint = nvgImagePattern(nvg,
            drawX, drawY, drawW, drawH, 0, imgHandle, 1.0)
        nvgBeginPath(nvg)
        nvgRect(nvg, drawX, drawY, drawW, drawH)
        nvgFillPaint(nvg, imgPaint)
        nvgFill(nvg)
    else
        -- 降级：画色块圆形
        local c = u.color or { 180, 180, 180 }
        local fallbackR = isBoss and 16 or 10
        nvgBeginPath(nvg)
        nvgCircle(nvg, 0, 0, fallbackR)
        nvgFillColor(nvg, nvgRGBA(c[1], c[2], c[3], 220))
        nvgFill(nvg)
    end

    -- ── P2-A: 闪白叠加层（成长动画） ──
    if growthFlashAlpha > 0 then
        local drawW2, drawH2 = spriteSize, spriteSize
        nvgBeginPath(nvg)
        nvgRect(nvg, -drawW2 / 2, -drawH2 / 2, drawW2, drawH2)
        nvgFillColor(nvg, nvgRGBA(255, 255, 255, growthFlashAlpha))
        nvgFill(nvg)
    end

    -- ── CC 控制效果视觉标记（魅惑/叛变/减速） ──
    if isPlayer then
        local ccSlowT  = u._slowTimer    or 0
        local ccCharmT = u._charmTimer   or 0
        local ccCtrlT  = u._controlTimer or 0
        local halfS = spriteSize / 2

        -- 减速：脚下蓝色冰霜环 + 蓝色半透叠加
        if ccSlowT > 0 then
            local frostR = halfS * 0.7
            local frostAlpha = math.min(1.0, ccSlowT) * 140
            -- 冰霜环
            nvgBeginPath(nvg)
            nvgEllipse(nvg, 0, halfS - 2, frostR, frostR * 0.35)
            nvgStrokeColor(nvg, nvgRGBA(100, 180, 255, math.floor(frostAlpha)))
            nvgStrokeWidth(nvg, 1.5)
            nvgStroke(nvg)
            -- 内圈淡填充
            nvgBeginPath(nvg)
            nvgEllipse(nvg, 0, halfS - 2, frostR * 0.7, frostR * 0.25)
            nvgFillColor(nvg, nvgRGBA(140, 210, 255, math.floor(frostAlpha * 0.3)))
            nvgFill(nvg)
            -- 蓝色色调叠加全身
            nvgBeginPath(nvg)
            nvgRect(nvg, -halfS, -halfS, spriteSize, spriteSize)
            nvgFillColor(nvg, nvgRGBA(80, 140, 255, math.floor(frostAlpha * 0.2)))
            nvgFill(nvg)
        end

        -- 魅惑：粉色染色 + 头顶爱心符号
        if ccCharmT > 0 then
            local charmAlpha = math.min(1.0, ccCharmT) * 160
            -- 粉色叠加全身
            nvgBeginPath(nvg)
            nvgRect(nvg, -halfS, -halfS, spriteSize, spriteSize)
            nvgFillColor(nvg, nvgRGBA(255, 100, 150, math.floor(charmAlpha * 0.25)))
            nvgFill(nvg)
            -- 头顶爱心 ♥（浮动动画）
            local heartY = -halfS - 6 + math.sin(animTime_ * 4.0) * 2
            nvgFontFace(nvg, UI.Theme.FontFace("sans", "normal"))
            nvgFontSize(nvg, UI.Theme.FontSize(12))
            nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
            nvgFillColor(nvg, nvgRGBA(255, 80, 140, math.floor(charmAlpha)))
            nvgText(nvg, 0, heartY, "\xE2\x99\xA5")
        end

        -- 叛变：紫色染色 + 头顶旋涡符号
        if ccCtrlT > 0 then
            local ctrlAlpha = math.min(1.0, ccCtrlT) * 160
            -- 紫色叠加全身
            nvgBeginPath(nvg)
            nvgRect(nvg, -halfS, -halfS, spriteSize, spriteSize)
            nvgFillColor(nvg, nvgRGBA(180, 60, 255, math.floor(ctrlAlpha * 0.25)))
            nvgFill(nvg)
            -- 头顶旋涡圈（旋转动画）
            local spiralY = -halfS - 6
            local spiralAngle = animTime_ * 5.0
            local spiralR = 5
            nvgSave(nvg)
            nvgTranslate(nvg, 0, spiralY)
            nvgRotate(nvg, spiralAngle)
            -- 绘制简易旋涡：两段弧
            nvgBeginPath(nvg)
            nvgArc(nvg, 0, 0, spiralR, 0, math.pi, NVG_CW)
            nvgArc(nvg, 0, 0, spiralR * 0.5, math.pi, 0, NVG_CW)
            nvgStrokeColor(nvg, nvgRGBA(200, 80, 255, math.floor(ctrlAlpha)))
            nvgStrokeWidth(nvg, 1.5)
            nvgStroke(nvg)
            nvgRestore(nvg)
        end
    end

    -- ── Phase2: fidget 视觉特效（glow / aura，精灵之上叠加） ──
    local uid = u.id or 0
    local fidget = fidgetState_[uid]
    if fidget and isPlayer then
        local t = math.max(0, fidget.timer / fidget.dur)  -- 1→0
        if fidget.type == "glow" then
            -- healer 治疗光晕：从角色中心扩散的柔和圆
            local glowAlpha = fidget.amp * math.sin(t * math.pi)  -- 0→peak→0
            local glowR = spriteSize * 0.45
            local gc = u.color or { 180, 255, 200 }
            nvgBeginPath(nvg)
            nvgCircle(nvg, 0, 0, glowR)
            nvgFillColor(nvg, nvgRGBA(gc[1], gc[2], gc[3], math.floor(glowAlpha)))
            nvgFill(nvg)
        elseif fidget.type == "aura" then
            -- support 光环涟漪：向外扩散的圆环
            local progress = 1.0 - t  -- 0→1 扩散
            local ringR = fidget.amp * progress
            local ringAlpha = math.floor(120 * t)  -- 淡出
            local gc = u.color or { 200, 200, 255 }
            nvgBeginPath(nvg)
            nvgCircle(nvg, 0, spriteSize * 0.1, ringR)
            nvgStrokeColor(nvg, nvgRGBA(gc[1], gc[2], gc[3], ringAlpha))
            nvgStrokeWidth(nvg, 1.5)
            nvgStroke(nvg)
        end
    end

    nvgRestore(nvg)  -- 内层恢复：翻转作用域结束，HP条/标签在非翻转空间绘制

    -- ── HP 条（非满血时显示） ──
    if u.hp < u.maxHp then
        local hpW = RC.UNIT.HP_BAR_W
        local hpH = RC.UNIT.HP_BAR_H
        local hpX = -hpW / 2
        local hpY = -spriteSize / 2 + RC.UNIT.HP_BAR_OFFSET_Y

        -- 背景
        local bgc = RC.COLORS.HP_BG
        nvgBeginPath(nvg)
        nvgRect(nvg, hpX, hpY, hpW, hpH)
        nvgFillColor(nvg, nvgRGBA(bgc[1], bgc[2], bgc[3], bgc[4]))
        nvgFill(nvg)

        -- 填充
        local ratio = math.max(0, u.hp / u.maxHp)
        local hc = isPlayer and RC.COLORS.HP_PLAYER or RC.COLORS.HP_ENEMY
        nvgBeginPath(nvg)
        nvgRect(nvg, hpX, hpY, hpW * ratio, hpH)
        nvgFillColor(nvg, nvgRGBA(hc[1], hc[2], hc[3], hc[4]))
        nvgFill(nvg)
    end

    -- ── BOSS 名称标签 ──
    if isBoss and u.name then
        nvgFontFace(nvg, UI.Theme.FontFace("sans", "normal"))
        nvgFontSize(nvg, UI.Theme.FontSize(10))
        nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_BOTTOM)
        local gc = RC.COLORS.BOSS_GLOW
        nvgFillColor(nvg, nvgRGBA(gc[1], gc[2], gc[3], 220))
        nvgText(nvg, 0, -spriteSize / 2 - 10, u.name)
    end

    -- ── 选中信息浮窗（MBTI代码 + 等级 + HP） ──
    if isSelected and selectInfoTimer_ > 0 then
        local infoAlpha = math.min(1.0, selectInfoTimer_ / 0.5) -- 最后0.5s淡出
        local alphaI = math.floor(220 * infoAlpha)
        local topY = -spriteSize / 2 - (isBoss and 22 or 12)

        -- 背景气泡
        local bubbleW = 72
        local bubbleH = 28
        nvgBeginPath(nvg)
        nvgRoundedRect(nvg, -bubbleW / 2, topY - bubbleH, bubbleW, bubbleH, 4)
        nvgFillColor(nvg, nvgRGBA(10, 14, 25, math.floor(200 * infoAlpha)))
        nvgFill(nvg)
        nvgStrokeColor(nvg, nvgRGBA(80, 100, 160, math.floor(120 * infoAlpha)))
        nvgStrokeWidth(nvg, 1.0)
        nvgStroke(nvg)

        -- MBTI 代码 + Lv
        local lvl = u.level or 0
        nvgFontFace(nvg, UI.Theme.FontFace("sans", "normal"))
        nvgFontSize(nvg, UI.Theme.FontSize(10))
        nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)

        local group = RC.MBTI_TO_GROUP[typeId]
        local gc = group and RC.COLOR_GROUPS[group]
        local tc = gc and gc.color or { 200, 200, 200 }
        nvgFillColor(nvg, nvgRGBA(tc[1], tc[2], tc[3], alphaI))
        nvgText(nvg, 0, topY - bubbleH / 2 - 2,
            string.format("%s Lv.%d", typeId, lvl))

        -- HP 文字
        nvgFontSize(nvg, UI.Theme.FontSize(8))
        nvgFillColor(nvg, nvgRGBA(200, 220, 255, math.floor(160 * infoAlpha)))
        nvgText(nvg, 0, topY - bubbleH / 2 + 9,
            string.format("HP %d/%d", math.floor(u.hp), math.floor(u.maxHp)))
    end

    nvgRestore(nvg)
end

-- ============================================================================
-- 批量绘制
-- ============================================================================

--- 绘制所有单位（调用前 nvg 已在地图坐标空间）
---@param nvg NVGContextWrapper
---@param units table[] 单位列表
---@param isPlayer boolean
function UR.drawAll(nvg, units, isPlayer)
    for _, u in ipairs(units) do
        UR.drawUnit(nvg, u, isPlayer)
    end
end

return UR
