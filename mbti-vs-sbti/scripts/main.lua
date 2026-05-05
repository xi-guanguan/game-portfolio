-- ============================================================================
-- 十六人格大战SBTI — 主入口
-- 竖屏无限波次生存策略游戏
-- v0.7.0 渲染层重写 P2: 十字底图 + 全身立绘 + 水晶
-- ============================================================================

local UI  = require("urhox-libs/UI")
local CFG = require("data.config")
local RC  = require("rendering.RenderConfig")
local SC  = require("rendering.SpriteCache")
local MA  = require("rendering.MechanismAdapter")
local CMR = require("rendering.CrossMapRenderer")
local CRR = require("rendering.CrystalRenderer")
local URR = require("rendering.UnitRenderer")
local BFX = require("rendering.BattleFX")
local VFX = require("rendering.VFXRenderer")
local HUD = require("rendering.BattleHUD")
local CP  = require("rendering.CommandPanel")
local OTL = require("rendering.OverlayTalentList")
local OPP = require("rendering.OverlayPersonality")
local SFX = require("rendering.SFXManager")
local BGM = require("rendering.BGMManager")
local TUT = require("rendering.Tutorial")
local OMS = require("rendering.OverlayMilestones")
local SCard = require("rendering.ShareCard")
local UIScreens = require("rendering.UIScreens")
local Milestones = require("systems.milestones")
local Settings   = require("systems.settings")
local DP  = require("debug.DevPanel")
local InputHandler = require("rendering.InputHandler")
local SM  = MA.SM

-- ============================================================================
-- 全局状态
-- ============================================================================

--- 共享可变状态（与 UIScreens / InputHandler 模块共享）
local G = {
    paused = false,
    uiRoot = nil,
    isLoadingGame = false,
    endlessMode = false,
    logicalW = 0,
    logicalH = 0,
    uiScale = 1.0,
}

--- 当前 QUIZ 阶段数据
local quizData_ = {
    questions = {},
    currentIndex = 0,
}

--- 当前天赋候选列表
local talentCandidates_ = {}

local loadedSaveInfo_ = nil  -- { wave, source, gameState }

-- ============================================================================
-- BattleCanvas — 战斗画布 Widget（P2: 十字地图 + 全身立绘）
-- 职责：编排渲染顺序，具体绘制委托给子模块
-- ============================================================================
local BattleCanvas = UI.Widget:Extend("BattleCanvas")

function BattleCanvas:Init(props)
    props = props or {}
    props.width = props.width or "100%"
    props.height = props.height or "100%"
    props.backgroundColor = props.backgroundColor or RC.COLORS.BG_DARK
    UI.Widget.Init(self, props)
    self.viewportInited_ = false
end

function BattleCanvas:Render(nvg)
    self:RenderFullBackground(nvg)
    local l = self:GetAbsoluteLayout()
    if l.w < 1 or l.h < 1 then return end

    -- 游戏区域高度 = 全画布 - 底部面板（游戏内容不渗透到面板下方）
    local gameAreaH = l.h - RC.LAYOUT.PANEL_H

    -- 首次渲染时居中视口（基于游戏区域高度）
    if not self.viewportInited_ then
        CMR.centerViewport(l.w, gameAreaH)
        self.viewportInited_ = true
    end

    -- ── 游戏区域裁剪块：L0-L7 只在上方区域渲染 ──
    nvgSave(nvg)
    nvgIntersectScissor(nvg, l.x, l.y, l.w, gameAreaH)

    -- L0-L1: 十字地图底图 + 瓦片 + 木桩
    CMR.draw(nvg, l)

    -- L3-L7: 单位 + 水晶 + 特效（在地图坐标空间内绘制）
    local vpOx, vpOy = CMR.getViewportOffset()
    local shakeOx, shakeOy = BFX.getShakeOffset()
    local crShakeOx, crShakeOy = CRR.getShakeOffset()
    shakeOx, shakeOy = shakeOx + crShakeOx, shakeOy + crShakeOy
    local zoom = CMR.getZoom()
    nvgSave(nvg)
    nvgTranslate(nvg, l.x + shakeOx, l.y + shakeOy)
    nvgScale(nvg, zoom, zoom)
    nvgTranslate(nvg, -vpOx, -vpOy)

    -- L3: 敌方单位（先画，被我方遮挡）
    URR.drawAll(nvg, MA.getEnemyUnits(), false)

    -- L4: 我方兵种
    local playerUnits = MA.getPlayerUnits()
    URR.checkMutualGaze(playerUnits)  -- Phase2: 同色组对视检查（内部节流）
    URR.drawAll(nvg, playerUnits, true)

    -- L5: 水晶
    local crystal = MA.getCrystal()
    CRR.draw(nvg, crystal)

    -- L6: 伤害数字特效（旧粒子系统兼容）
    self:DrawParticles(nvg)

    -- L6.5: VFX 视觉反馈（投射物弹丸 + 增强伤害数字 + 击杀爆发粒子）
    VFX.draw(nvg)

    -- L7: 战斗特效（打击闪光/死亡/升级/方向解锁）
    BFX.draw(nvg)

    nvgRestore(nvg)  -- 退出地图坐标空间
    nvgRestore(nvg)  -- 退出游戏区域裁剪

    -- L7.5: 危险晕影（水晶HP低时全屏红色边缘，屏幕坐标）
    if crystal then
        local hpRatio = crystal.hp / crystal.maxHp
        CRR.drawDangerVignette(nvg, l.w, l.h, hpRatio)
    end

    -- ── 全画布区域：L8-L9 HUD/Panel（屏幕坐标，不被游戏区域裁剪限制）──
    nvgSave(nvg)
    nvgIntersectScissor(nvg, l.x, l.y, l.w, l.h)

    -- L8: NanoVG HUD 覆盖层（屏幕坐标空间）
    HUD.draw(nvg, l.w, l.h)

    -- L9: 底部指挥面板（屏幕坐标空间）
    CP.draw(nvg, l.w, l.h, l.w, l.h)

    -- L10: 框选 overlay（屏幕坐标空间，最顶层）
    InputHandler.drawBoxSelectOverlay(nvg, l.w, l.h)

    -- L10.5: DEPLOY 状态浮空「点击开始」提示（屏幕坐标空间）
    if MA.getRenderSubState() == "DEPLOY" then
        local mapCX = RC.MAP.TOTAL_W / 2
        local mapCY = RC.MAP.TOTAL_H / 2
        local sx, sy = CMR.mapToScreen(mapCX, mapCY, 0, 0)
        -- 文字位于水晶上方，带浮动动画
        local t = self.time or 0
        local floatY = math.sin(t * 2.0) * 3          -- 上下浮动 ±3px
        local breathAlpha = 0.75 + 0.25 * math.sin(t * 3.0) -- 呼吸脉冲 0.75~1.0
        local textY = sy - 55 + floatY

        -- 发光底衬
        nvgFontFace(nvg, UI.Theme.FontFace("sans", "normal"))
        nvgFontSize(nvg, UI.Theme.FontSize(16))
        nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
        nvgFillColor(nvg, nvgRGBA(255, 200, 60, math.floor(60 * breathAlpha)))
        nvgText(nvg, sx, textY + 1, "- 点击开始 -")

        -- 主文字
        nvgFillColor(nvg, nvgRGBA(255, 220, 80, math.floor(240 * breathAlpha)))
        nvgText(nvg, sx, textY, "- 点击开始 -")
    end

    -- L10.7: 新手引导覆盖层（箭头+提示面板）
    TUT.draw(nvg, l.w, l.h)

    -- L11: P2-A 屏幕坐标空间特效（升级文字等，最顶层）
    BFX.drawScreen(nvg, l.w, l.h)

    -- L12: 开发者面板（始终显示，最顶层）
    DP.setWave(MA.getCurrentWave())
    DP.draw(nvg, l.w, l.h)

    -- L13: 暂停按钮（仅战斗相关状态显示，左上角 DevPanel 右侧）
    do
        local subSt = MA.getRenderSubState and MA.getRenderSubState() or ""
        if subSt == "BATTLE" or subSt == "WAVE_CLEAR" or subSt == "DEPLOY" then
            local pbtnX = 60
            local pbtnY = 40
            local pbtnW = 32
            local pbtnH = 22
            -- 按钮背景
            nvgBeginPath(nvg)
            nvgRoundedRect(nvg, pbtnX, pbtnY, pbtnW, pbtnH, 4)
            nvgFillColor(nvg, nvgRGBA(40, 36, 50, 180))
            nvgFill(nvg)
            nvgStrokeColor(nvg, nvgRGBA(160, 150, 170, 120))
            nvgStrokeWidth(nvg, 1)
            nvgStroke(nvg)
            -- 暂停图标（两条竖线 ❚❚）
            nvgFontFace(nvg, UI.Theme.FontFace("sans", "normal"))
            nvgFontSize(nvg, UI.Theme.FontSize(12))
            nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
            nvgFillColor(nvg, nvgRGBA(220, 210, 230, 220))
            nvgText(nvg, pbtnX + pbtnW / 2, pbtnY + pbtnH / 2, "| |")
        end
    end

    -- L14: 暂停遮罩已移至 UI.Panel（pause_menu），NanoVG 不再绘制

    nvgRestore(nvg)  -- 退出全画布裁剪
end

--- 绘制伤害数字粒子（已在地图坐标空间内）
function BattleCanvas:DrawParticles(nvg)
    local particles = MA.getParticles()
    for _, p in ipairs(particles) do
        local alpha = math.floor(255 * (1 - p.timer / p.duration))
        nvgFontFace(nvg, UI.Theme.FontFace("sans", "normal"))
        nvgFontSize(nvg, UI.Theme.FontSize(RC.FX.DMG_FONT_SIZE))
        nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
        nvgFillColor(nvg, nvgRGBA(p.color[1], p.color[2], p.color[3], alpha))
        nvgText(nvg, p.x, p.y, p.text)
    end
end

-- ============================================================================
-- 答题逻辑
-- ============================================================================

local function ShowCurrentQuestion()
    local q = quizData_.questions[quizData_.currentIndex]
    if not q then return end

    local questionLabel = G.uiRoot:FindById("quiz_question")
    local btnALabel = G.uiRoot:FindById("btn_optA_label")
    local btnBLabel = G.uiRoot:FindById("btn_optB_label")

    if questionLabel then questionLabel:SetText(q.question) end
    if btnALabel then btnALabel:SetText(q.optionA.text) end
    if btnBLabel then btnBLabel:SetText(q.optionB.text) end
end

function OnQuizAnswer(choice)
    local q = quizData_.questions[quizData_.currentIndex]
    if not q then return end

    local side = (choice == "A") and q.optionA.side or q.optionB.side

    -- 记录答题前的人格等级快照（用于检测升级）
    local prevLevels = {}
    local allSnap = MA.Personality.getSnapshot()
    for code, info in pairs(allSnap) do
        prevLevels[code] = info.level
    end

    MA.Personality.addChoice(side)
    SFX.play("quiz_answer", 0.3)
    print(string.format("[Main] Answered %s → %s", choice, side))

    -- 检测升级：对比前后等级，触发升级视觉反馈（P2-A 增强）
    local newSnap = MA.Personality.getSnapshot()
    for code, info in pairs(newSnap) do
        local prev = prevLevels[code] or 0
        if info.level > prev then
            MA.emit("levelUp", code, info.level, prev)
            print(string.format("[Main] %s leveled up Lv.%d → Lv.%d!", code, prev, info.level))
        end
    end

    quizData_.currentIndex = quizData_.currentIndex + 1
    if quizData_.currentIndex <= #quizData_.questions then
        ShowCurrentQuestion()
    else
        local wave = MA.getCurrentWave()
        local candidates = MA.Talent.generateCandidates(wave)
        if #candidates > 0 then
            talentCandidates_ = candidates
            SM.transition(MA.STATES.TALENT_PICK)
        else
            SM.transition(MA.STATES.BATTLE)
        end
    end
end

-- ============================================================================
-- 天赋选择逻辑
-- ============================================================================

local function PopulateTalentChoices()
    local container = G.uiRoot:FindById("talent_container")
    if not container then return end

    container:ClearChildren()

    -- 标题
    container:AddChild(UI.Label {
        text = "选择天赋",
        fontSize = 17,
        fontColor = { 200, 180, 255, 255 },
    })

    -- 间隔线
    container:AddChild(UI.Panel {
        width = "30%", height = 1,
        backgroundColor = { 120, 90, 200, 60 },
    })

    local rarityColors = {
        N = { 140, 190, 140 },
        R = { 90, 150, 255 },
        E = { 255, 185, 50 },
    }
    local rarityBg = {
        N = { 30, 45, 30, 200 },
        R = { 22, 35, 65, 200 },
        E = { 50, 40, 15, 200 },
    }
    local rarityLabel = { N = "普通", R = "稀有", E = "史诗" }

    -- 三卡片并排行
    local cardsRow = UI.Panel {
        width = "100%",
        flexDirection = "row",
        justifyContent = "space-between",
        gap = 8,
    }

    for _, t in ipairs(talentCandidates_) do
        local rc = rarityColors[t.rarity] or { 180, 180, 180 }
        local bg = rarityBg[t.rarity] or { 30, 35, 50, 200 }
        local rl = rarityLabel[t.rarity] or ""

        local cardNs = RC.NINE_SLICE.CARD_GEM
        cardsRow:AddChild(UI.Panel {
            flexGrow = 1, flexShrink = 1,
            flexBasis = 0,
            padding = 10, gap = 6,
            alignItems = "center",
            justifyContent = "flex-start",
            backgroundImage = cardNs.image,
            backgroundFit = "sliced",
            backgroundSlice = cardNs.slice,
            imageTint = { rc[1], rc[2], rc[3], 200 },
            children = {
                -- 稀有度标签
                UI.Panel {
                    paddingLeft = 8, paddingRight = 8,
                    paddingTop = 2, paddingBottom = 2,
                    backgroundColor = { rc[1], rc[2], rc[3], 40 },
                    borderRadius = 6,
                    children = {
                        UI.Label {
                            text = rl,
                            fontSize = 9,
                            fontColor = { rc[1], rc[2], rc[3], 240 },
                            textAlign = "center",
                        },
                    },
                },
                -- 天赋名称
                UI.Label {
                    text = t.name,
                    fontSize = 13,
                    fontColor = { rc[1], rc[2], rc[3], 255 },
                    textAlign = "center",
                },
                -- 效果描述
                UI.Label {
                    text = t.desc or "",
                    fontSize = 9,
                    fontColor = { 200, 200, 220, 200 },
                    textAlign = "center",
                },
                -- 选择按钮（九宫格宝石按钮）
                UI.Panel {
                    width = "90%",
                    height = 32,
                    alignItems = "center",
                    justifyContent = "center",
                    backgroundImage = RC.NINE_SLICE.BTN_GEM.image,
                    backgroundFit = "sliced",
                    backgroundSlice = RC.NINE_SLICE.BTN_GEM.slice,
                    onClick = function()
                        MA.Talent.selectTalent(t)
                        SFX.play("talent_pick", 0.6)
                        print(string.format("[Main] Talent picked: %s", t.name))
                        SM.transition(MA.STATES.BATTLE)
                    end,
                    children = {
                        UI.Label {
                            text = "选择",
                            fontSize = 11,
                            fontColor = { 255, 245, 220, 255 },
                            textAlign = "center",
                        },
                    },
                },
            },
        })
    end

    container:AddChild(cardsRow)
end

-- ============================================================================
-- 状态机绑定
-- ============================================================================

--- 注册渲染事件绑定（GAME_INIT 中 新游戏/加载存档 两条路径共用）
local function RegisterBattleEvents()
    MA.on("crystalHit", function(hp, maxHp)
        BFX.screenShake()
        CRR.triggerHurtFlash()
        URR.triggerCrystalShake()
        local cx = RC.MAP.TOTAL_W / 2
        local cy = RC.MAP.TOTAL_H / 2
        BFX.hitFlash(cx, cy)
        SFX.play("crystal_hit", 0.7)
    end)
    MA.on("enemyDeath", function(mx, my, isBoss, unitType)
        local group = unitType and RC.MBTI_TO_GROUP[unitType]
        local color = group and RC.COLOR_GROUPS[group] and RC.COLOR_GROUPS[group].color
            or { 180, 60, 60 }
        BFX.deathAnim(mx, my, color, isBoss)
        VFX.addKillBurst(mx, my, color, isBoss)
        SFX.play("unit_death", 0.4)
        -- BOSS 死亡 → 恢复战斗 BGM
        if isBoss then
            BGM.endBoss()
        end
    end)
    MA.on("playerDeath", function(mx, my, isBoss, unitType)
        local group = unitType and RC.MBTI_TO_GROUP[unitType]
        local color = group and RC.COLOR_GROUPS[group] and RC.COLOR_GROUPS[group].color
            or { 100, 180, 100 }
        BFX.deathAnim(mx, my, color, false)
        SFX.play("unit_death", 0.3)
    end)
    MA.on("directionUnlocked", function(dir)
        BFX.directionUnlock(dir)
        SFX.play("direction_unlock", 0.7)
    end)
    MA.on("levelUp", function(mbtiCode, newLevel, prevLevel)
        local group = RC.MBTI_TO_GROUP[mbtiCode]
        local color = group and RC.COLOR_GROUPS[group] and RC.COLOR_GROUPS[group].color
            or { 200, 180, 255 }
        local units = MA.getPlayerUnits()
        for _, u in ipairs(units) do
            if u.type == mbtiCode then
                BFX.levelUpPulse(u.x, u.y, color)
            end
        end
        URR.triggerGrowth(mbtiCode, color)
        local prev = prevLevel or 0
        BFX.levelUpText(mbtiCode, prev, newLevel, color)
        CP.highlightCell(mbtiCode, color)
        local prevCount = (CFG.PERSONALITY_LEVELS[prev] or {}).count or 1
        local newCount = (CFG.PERSONALITY_LEVELS[newLevel] or {}).count or 1
        if newCount > prevCount then
            local delta = newCount - prevCount
            HUD.showToast(string.format("%s +%d 单位", mbtiCode, delta), 2.5)
        end
    end)
    MA.on("combatHit", function()
        SFX.play("battle_hit", 0.25)
    end)
    MA.on("combatHitDetail", function(hit)
        VFX.addProjectile(hit)
    end)
    MA.on("bossSpawned", function()
        SFX.play("boss_appear", 0.8)
        URR.triggerBossAppear()
        BGM.playBoss()
    end)
    MA.on("moveBlocked", function(clampedMapX, clampedMapY, origMapX, origMapY)
        VFX.addBlockMarker(clampedMapX, clampedMapY)
        SFX.play("crystal_hit", 0.3)
    end)
    MA.on("subStateChanged", function()
        OTL.close()
        OPP.close()
        OMS.close()
        SCard.close()
    end)
end

local function WireStateMachine()
    local S = MA.STATES

    -- ── GAME_INIT ──
    SM.on("onEnter:" .. S.GAME_INIT, function()
        -- ── 清除旧事件监听（防止暂停→返回标题→再进游戏时重复注册） ──
        MA.clearEvents()

        -- ── 渲染层子系统统一 reset（新游戏和加载都需要） ──
        CRR.reset()
        URR.reset()
        BFX.reset()
        VFX.reset()
        HUD.reset()
        CP.reset()
        OTL.reset()
        OPP.reset()
        OMS.reset()
        SCard.reset()
        SFX.reset()
        BGM.reset()
        TUT.reset()
        CMR.resetFog()
        InputHandler.clearSelectMode()
        InputHandler.clearBoxSelection()
        SFX.init()
        BGM.init()

        -- ── 加载存档 vs 新游戏 ──
        if G.isLoadingGame then
            print("[Main] === LOAD GAME ===")
            G.isLoadingGame = false
            -- 先设尺寸（deserialize 中 logicToScreen 需要）
            MA.setFieldSize(G.logicalW, G.logicalH)
            MA.loadGame(function(ok, info)
                if ok and info then
                    RegisterBattleEvents()
                    G.endlessMode = info.gameState and info.gameState.endlessMode or false
                    loadedSaveInfo_ = info
                    HUD.showToast(string.format("存档已加载 (第%d波)", info.wave), 2.5)
                    BGM.playBattle(info.wave)
                    -- 加载成功 → 进入 DEPLOY（跳过 startNextWave，当前波已恢复）
                    MA.setRenderSubState("DEPLOY")
                    SM.transition(S.DEPLOY)
                else
                    -- 加载失败 → 回退到新游戏（先重置再注册事件，避免闭包引用旧状态）
                    print("[Main] Load failed, falling back to new game")
                    HUD.showToast("存档加载失败，开始新游戏", 2.5)
                    MA.resetGame()
                    Milestones.reset()
                    MA.setFieldSize(G.logicalW, G.logicalH)
                    G.endlessMode = false
                    RegisterBattleEvents()
                    BGM.playBattle(1)
                    MA.setRenderSubState("DEPLOY")
                    SM.transition(S.DEPLOY)
                end
            end)
            return  -- 异步回调中处理后续，提前返回
        end

        -- ── 新游戏路径 ──
        print("[Main] === NEW GAME ===")
        MA.deleteSave()  -- 清除旧存档（避免下次仍显示"继续游戏"）
        MA.resetGame()
        Milestones.reset()
        MA.setFieldSize(G.logicalW, G.logicalH)
        G.endlessMode = false
        loadedSaveInfo_ = nil
        BGM.playBattle(1)

        -- 注册渲染事件（提取为共用函数）
        RegisterBattleEvents()

        MA.setRenderSubState("DEPLOY")
        SM.transition(S.DEPLOY)
    end)

    -- ── DEPLOY ──
    SM.on("onEnter:" .. S.DEPLOY, function()
        print("[Main] Deploy phase")
        MA.startNextWave()
        MA.setRenderSubState("DEPLOY")
        UIScreens.ShowScreens({})  -- 浮空文字在 NanoVG 层绘制，无需 UI screen
        TUT.onStateEnter("DEPLOY", MA.getCurrentWave())
    end)

    SM.on("onUpdate:" .. S.DEPLOY, function(dt, timer)
        if timer >= CFG.GAME.DEPLOY_TIMEOUT then
            print("[Main] Deploy timeout, auto-start")
            SM.transition(S.BATTLE, { skipWaveStart = true })
        end
    end)

    -- ── BATTLE ──
    SM.on("onEnter:" .. S.BATTLE, function(_, stateData)
        TUT.advance()  -- 推进 DEPLOY 阶段的无时限引导步骤
        MA.applySoulBurn()
        local skipWaveStart = stateData and stateData.skipWaveStart
        if not skipWaveStart then
            local info = MA.startNextWave()
            -- BUG-1 fix: bossSpawnedThisFrame_ 在 onEnter 设置但在 onUpdate 的
            -- Battlefield.update() 开头被重置，detectBattleEvents 读到 false。
            -- 在此立即调用一次，让 bossSpawned 事件在 flag 被重置前触发。
            MA.detectBattleEvents(0)
            print(string.format("[Main] Battle: wave=%d, p=%d, e=%d",
                info.wave, info.playerCount, info.enemyCount))
        end

        local wave = MA.getCurrentWave()
        local hudWave = G.uiRoot:FindById("hud_wave")
        if hudWave then
            hudWave:SetText(string.format("第 %d 波", wave))
        end

        -- 波次横幅动画
        HUD.showWaveBanner(wave)

        -- 通知 BGM 管理器波次变化（跨 tier 边界时自动换曲）
        BGM.onWaveStart(wave)

        MA.setRenderSubState("BATTLE")
        UIScreens.ShowScreens({})
        TUT.onStateEnter("BATTLE", wave)
    end)

    SM.on("onUpdate:" .. S.BATTLE, function(dt)
        local result = MA.updateBattle(dt)

        -- 帧对比检测战斗事件 → 触发 BattleFX / SFX
        MA.detectBattleEvents(dt)

        local pAlive, eAlive = MA.getAliveCount()
        local hudCount = G.uiRoot:FindById("hud_count")
        if hudCount then
            hudCount:SetText(string.format("友军: %d | 敌军: %d", pAlive, eAlive))
        end

        if result == "wave_clear" then
            SM.transition(S.WAVE_CLEAR)
        elseif result == "base_destroyed" then
            SM.transition(S.GAME_OVER)
        end
    end)

    -- ── WAVE_CLEAR ──
    SM.on("onEnter:" .. S.WAVE_CLEAR, function()
        local wave = MA.getCurrentWave()
        local clearText = G.uiRoot:FindById("wave_clear_text")
        if clearText then
            if wave >= CFG.GAME.VICTORY_WAVE and not G.endlessMode then
                clearText:SetText(string.format("全 %d 波 通关！", wave))
            else
                clearText:SetText(string.format("第 %d 波 通关!", wave))
            end
        end
        SFX.play("wave_clear", 0.7)

        -- 波间自动存档（无敌人，安全时机）
        MA.saveGame({ endlessMode = G.endlessMode }, function(ok, msg)
            print(string.format("[Main] Auto-save wave %d: %s (%s)",
                wave, ok and "OK" or "FAIL", tostring(msg)))
        end)

        MA.setRenderSubState("WAVE_CLEAR")
        UIScreens.ShowScreens({ "screen_wave_clear" })
    end)

    SM.on("onUpdate:" .. S.WAVE_CLEAR, function(dt, timer)
        -- [Dev] 跳波：跳过波间动画直接进入下一波战斗
        if MA.Dev.consumeSkipWave() then
            SM.transition(S.BATTLE)
            return
        end
        if timer >= CFG.GAME.WAVE_CLEAR_DURATION then
            -- P4-B1: 通关检查（到达胜利波次且未进入无尽模式 → 胜利结算）
            local wave = MA.getCurrentWave()
            if wave >= CFG.GAME.VICTORY_WAVE and not G.endlessMode then
                SM.transition(S.SETTLEMENT, { victory = true })
            else
                SM.transition(S.QUIZ)
            end
        end
    end)

    -- ── QUIZ ──
    SM.on("onEnter:" .. S.QUIZ, function()
        -- [Dev] 跳波：跳过答题直接进入下一波战斗
        if MA.Dev.consumeSkipWave() then
            SM.transition(S.BATTLE)
            return
        end

        quizData_.questions = MA.Quiz.getWaveQuestions()
        quizData_.currentIndex = 1

        if #quizData_.questions == 0 then
            print("[Main] No questions left, skip QUIZ")
            local wave = MA.getCurrentWave()
            local candidates = MA.Talent.generateCandidates(wave)
            if #candidates > 0 then
                talentCandidates_ = candidates
                SM.transition(S.TALENT_PICK)
            else
                SM.transition(S.BATTLE)
            end
            return
        end

        MA.setRenderSubState("QUIZ")
        UIScreens.ShowScreens({ "screen_quiz" })
        ShowCurrentQuestion()
        TUT.onStateEnter("QUIZ", MA.getCurrentWave())
    end)

    -- ── TALENT_PICK ──
    SM.on("onEnter:" .. S.TALENT_PICK, function()
        -- [Dev] 跳波：跳过天赋选择直接进入下一波战斗
        if MA.Dev.consumeSkipWave() then
            SM.transition(S.BATTLE)
            return
        end

        if #talentCandidates_ == 0 then
            SM.transition(S.BATTLE)
            return
        end
        MA.setRenderSubState("TALENT_PICK")
        PopulateTalentChoices()
        UIScreens.ShowScreens({ "screen_talent" })
        TUT.onStateEnter("TALENT_PICK", MA.getCurrentWave())
    end)

    -- ── GAME_OVER ──
    SM.on("onEnter:" .. S.GAME_OVER, function()
        local stats = MA.getBattleStats()
        local wave = MA.getCurrentWave()
        local talentCount = MA.Talent.getCount()

        -- 波次成就语
        local waveMsg = G.uiRoot:FindById("gameover_wave_msg")
        if waveMsg then
            waveMsg:SetText(string.format("这次打到了第 %d 波", wave))
        end

        -- 统计数据逐行填充
        local statsBox = G.uiRoot:FindById("gameover_stats_box")
        if statsBox then
            statsBox:ClearChildren()
            local statItems = {
                { label = "消灭敌人", value = tostring(stats.kills) },
                { label = "BOSS击杀", value = tostring(stats.bossKills) },
                { label = "总伤害",   value = tostring(math.floor(stats.totalDamage)) },
                { label = "获得天赋", value = tostring(talentCount) },
            }
            for _, item in ipairs(statItems) do
                statsBox:AddChild(UI.Panel {
                    width = "85%",
                    flexDirection = "row",
                    justifyContent = "space-between",
                    paddingTop = 3, paddingBottom = 3,
                    children = {
                        UI.Label {
                            text = item.label,
                            fontSize = 12,
                            fontColor = { 160, 150, 165, 180 },
                        },
                        UI.Label {
                            text = item.value,
                            fontSize = 12,
                            fontColor = { 230, 210, 200, 240 },
                        },
                    },
                })
            end
        end

        -- 失败 → 删除存档（不允许继续游戏）
        MA.deleteSave()
        print("[Main] Game over → save deleted")

        SFX.play("game_over", 0.8)
        BGM.play("menu")
        MA.setRenderSubState("GAME_OVER")
        UIScreens.ShowScreens({ "screen_gameover" })
    end)

    SM.on("onUpdate:" .. S.GAME_OVER, function(dt, timer)
        if timer >= CFG.GAME.GAME_OVER_DURATION then
            SM.transition(S.SETTLEMENT)
        end
    end)

    -- ── SETTLEMENT ──
    SM.on("onEnter:" .. S.SETTLEMENT, function(oldState, data)
        local isVictory = data and data.victory or false
        local mbti = MA.Personality.getMBTIType()
        local stats = MA.getBattleStats()
        local wave = MA.getCurrentWave()

        -- 通关 → 删除存档（已打通，不需要继续）
        if isVictory then
            MA.deleteSave()
            print("[Main] Victory → save deleted")
        end

        -- P4-C3: 准备分享卡片数据
        SCard.setData({
            mbti         = mbti,
            wave         = wave,
            kills        = stats.kills,
            bossKills    = stats.bossKills,
            totalDamage  = stats.totalDamage,
            talentCount  = MA.Talent.getCount(),
            sideSnapshot = MA.Personality.getSideSnapshot(),
            victory      = isVictory,
            endless      = G.endlessMode,
        })

        -- P4-B1: 根据胜利/失败切换标题
        local titleLabel = G.uiRoot:FindById("settlement_title")
        if titleLabel then
            titleLabel:SetText(isVictory and "通关！" or "战斗结算")
        end

        local mbtiLabel = G.uiRoot:FindById("settlement_mbti")
        if mbtiLabel then
            mbtiLabel:SetText("你的人格类型: " .. mbti)
        end

        local statsLabel = G.uiRoot:FindById("settlement_stats")
        if statsLabel then
            local waveLabel = isVictory and "通关波次" or "存活波次"
            statsLabel:SetText(string.format(
                "%s: %d\n击杀数: %d (BOSS: %d)\n总伤害: %d\n天赋数: %d",
                waveLabel, wave, stats.kills, stats.bossKills,
                math.floor(stats.totalDamage), MA.Talent.getCount()))
        end

        -- (settlement_endless_btn / settlement_talents 已移除，P4未来再加)

        -- ── P4-B2: 里程碑上下文（预构建，云端回调内执行检查）──
        local snap = MA.Personality.getSnapshot()
        local maxLv, minLv = 0, 999
        for _, info in pairs(snap) do
            if info.level > maxLv then maxLv = info.level end
            if info.level < minLv then minLv = info.level end
        end
        if minLv == 999 then minLv = 0 end
        local msCtx = {
            wave             = wave,
            victory          = isVictory,
            endless          = G.endlessMode,
            bossKills        = stats.bossKills,
            kills            = stats.kills,
            maxPersonalityLv = maxLv,
            minPersonalityLv = minLv,
            talentCount      = MA.Talent.getCount(),
        }

        -- ── 云存档：保存最高波次+统计+里程碑 ──
        local cloudStatus = G.uiRoot:FindById("settlement_cloud_status")
        if cloudStatus then cloudStatus:SetText("保存中...") end

        clientCloud:BatchGet()
            :Key("best_wave")
            :Key("total_kills")
            :Key("milestones")
            :Fetch({
                ok = function(values, iscores)
                    local oldBest = iscores.best_wave or 0
                    local isNewRecord = wave > oldBest

                    -- P4-B3: 从云端恢复已解锁里程碑 → 再检查新解锁
                    local savedMs = values.milestones
                    if type(savedMs) == "table" then
                        Milestones.loadSave(savedMs)
                    end
                    local justUnlocked = Milestones.check(msCtx)
                    if #justUnlocked > 0 then
                        for _, id in ipairs(justUnlocked) do
                            local def = Milestones.DEF_MAP[id]
                            if def then
                                HUD.showToast("成就解锁: " .. def.name)
                                print(string.format("[Milestone] Unlocked: %s (%s)", def.name, id))
                            end
                        end
                        OMS.refresh()
                        SFX.play("talent_pick", 0.5)
                    end

                    -- 写入云端：最高波次(iscore,可排行)+击杀数+游玩次数+人格类型+里程碑
                    local batch = clientCloud:BatchSet()
                    if isNewRecord then
                        batch:SetInt("best_wave", wave)
                    end
                    batch:SetInt("total_kills", (iscores.total_kills or 0) + stats.kills)
                    batch:Add("play_count", 1)
                    batch:Set("last_mbti", mbti)
                    batch:Set("milestones", Milestones.getSaveData())
                    batch:Save("结算存档", {
                        ok = function()
                            if cloudStatus then
                                cloudStatus:SetText(isNewRecord
                                    and string.format("新纪录! 第 %d 波", wave)
                                    or string.format("已保存 (最高: 第 %d 波)", oldBest))
                            end
                            print("[Cloud] 存档成功, best=" .. math.max(wave, oldBest))
                        end,
                        error = function(code, reason)
                            if cloudStatus then cloudStatus:SetText("存档失败") end
                            print("[Cloud] 存档失败: " .. tostring(reason))
                        end,
                    })

                    -- 获取排行榜
                    clientCloud:GetRankList("best_wave", 0, 5, {
                        ok = function(rankList)
                            local rankBox = G.uiRoot:FindById("settlement_rank_list")
                            if not rankBox then return end
                            -- 收集 userId 用于昵称查询
                            local userIds = {}
                            local entries = {}
                            for i, item in ipairs(rankList) do
                                table.insert(entries, {
                                    rank = i,
                                    userId = item.userId,
                                    wave = item.iscore.best_wave or 0,
                                    isMe = item.userId == clientCloud.userId,
                                })
                                table.insert(userIds, item.userId)
                            end
                            if #userIds == 0 then
                                rankBox:ClearChildren()
                                rankBox:AddChild(UI.Label {
                                    text = "暂无数据",
                                    fontSize = 10, fontColor = RC.COLORS.TEXT_DIM,
                                })
                                return
                            end
                            -- 查询昵称后渲染
                            GetUserNickname({
                                userIds = userIds,
                                onSuccess = function(nicknames)
                                    local nameMap = {}
                                    for _, info in ipairs(nicknames) do
                                        nameMap[info.userId] = info.nickname or "???"
                                    end
                                    rankBox:ClearChildren()
                                    for _, e in ipairs(entries) do
                                        local name = nameMap[e.userId] or "???"
                                        if #name > 6 then name = string.sub(name, 1, 6) .. ".." end
                                        local isMeColor = e.isMe
                                            and { 255, 220, 80, 255 }
                                            or  { 180, 175, 190, 200 }
                                        rankBox:AddChild(UI.Panel {
                                            width = "92%",
                                            flexDirection = "row",
                                            justifyContent = "space-between",
                                            paddingTop = 2, paddingBottom = 2,
                                            children = {
                                                UI.Label {
                                                    text = string.format("#%d %s", e.rank, name),
                                                    fontSize = 11, fontColor = isMeColor,
                                                },
                                                UI.Label {
                                                    text = string.format("第 %d 波", e.wave),
                                                    fontSize = 11, fontColor = isMeColor,
                                                },
                                            },
                                        })
                                    end
                                end,
                                onError = function()
                                    -- 昵称失败也显示排行（用ID）
                                    rankBox:ClearChildren()
                                    for _, e in ipairs(entries) do
                                        rankBox:AddChild(UI.Panel {
                                            width = "92%",
                                            flexDirection = "row",
                                            justifyContent = "space-between",
                                            paddingTop = 2, paddingBottom = 2,
                                            children = {
                                                UI.Label {
                                                    text = string.format("#%d %s", e.rank,
                                                        e.isMe and "我" or "玩家"),
                                                    fontSize = 11,
                                                    fontColor = e.isMe
                                                        and { 255, 220, 80, 255 }
                                                        or  { 180, 175, 190, 200 },
                                                },
                                                UI.Label {
                                                    text = string.format("第 %d 波", e.wave),
                                                    fontSize = 11,
                                                    fontColor = RC.COLORS.TEXT_DIM,
                                                },
                                            },
                                        })
                                    end
                                end,
                            })
                        end,
                        error = function()
                            local rankBox = G.uiRoot:FindById("settlement_rank_list")
                            if rankBox then
                                rankBox:ClearChildren()
                                rankBox:AddChild(UI.Label {
                                    text = "排行榜加载失败",
                                    fontSize = 10, fontColor = { 200, 100, 100, 180 },
                                })
                            end
                        end,
                    }, "total_kills", "play_count")
                end,
                error = function(code, reason)
                    if cloudStatus then cloudStatus:SetText("云端连接失败") end
                    print("[Cloud] BatchGet失败: " .. tostring(reason))
                end,
            })

        MA.setRenderSubState("SETTLEMENT")
        UIScreens.ShowScreens({ "screen_settlement" })
    end)

    -- ── TITLE ──
    SM.on("onEnter:" .. S.TITLE, function()
        MA.setRenderSubState("TITLE")
        UIScreens.ShowScreens({ "screen_title" })
        BGM.play("menu")

        -- 异步查询存档，决定"继续游戏"按钮显隐
        local btnContinue = G.uiRoot and G.uiRoot:FindById("btn_continue")
        if btnContinue then btnContinue:SetVisible(false) end
        MA.hasSave(function(exists, info)
            if exists and btnContinue then
                local label = G.uiRoot:FindById("btn_continue_label")
                if label and info and info.wave then
                    label:SetText(string.format("继续游戏 (第%d波)", info.wave))
                end
                btnContinue:SetVisible(true)
            end
        end)

        -- 异步加载云端里程碑，更新标题页进度
        local msPanel = G.uiRoot and G.uiRoot:FindById("title_milestones")
        local msLabel = G.uiRoot and G.uiRoot:FindById("title_milestone_label")
        if msPanel and msLabel then
            clientCloud:BatchGet()
                :Key("milestones")
                :Fetch({
                    ok = function(values)
                        local saved = values and values.milestones
                        if type(saved) == "table" then
                            Milestones.loadSave(saved)
                        end
                        local unlocked, total = Milestones.getProgress()
                        msLabel:SetText(string.format("成就 %d/%d", unlocked, total))
                    end,
                    fail = function()
                        -- 网络失败时显示本地缓存数据
                        local unlocked, total = Milestones.getProgress()
                        msLabel:SetText(string.format("成就 %d/%d", unlocked, total))
                    end,
                })
        end
    end)
end

-- ============================================================================
-- 引擎生命周期
-- ============================================================================

function Start()
    graphics.windowTitle = CFG.GAME.TITLE

    -- 锁定竖屏方向（原生平台生效）
    graphics:SetOrientations("Portrait")

    -- 计算逻辑屏幕尺寸
    local physW = graphics:GetWidth()
    local physH = graphics:GetHeight()
    local dpr = graphics:GetDPR()
    local shortSide = math.min(physW / dpr, physH / dpr)
    local densityFactor = math.max(0.625, math.min(1.0, math.sqrt(shortSide / 720)))
    local scale = dpr * densityFactor
    G.uiScale = scale
    G.logicalW = physW / scale
    G.logicalH = physH / scale
    print(string.format("[Main] Screen: phys=%dx%d, dpr=%.1f, scale=%.2f, logical=%.0fx%.0f",
        physW, physH, dpr, scale, G.logicalW, G.logicalH))

    -- 解析百分比布局为实际像素值
    RC.resolve(G.logicalW, G.logicalH)

    -- 初始化 UI
    UI.Init({
        fonts = {
            { family = "sans", weights = { normal = "Fonts/MiSans-Regular.ttf" } },
            { family = "title", weights = { normal = "Fonts/SmileySans-Oblique.ttf" } },
        },
        scale = UI.Scale.DEFAULT,
    })

    -- 初始化渲染子系统
    MA.init()
    SC.preload()
    SFX.preload()
    BGM.preload()
    BGM.init()

    -- 加载用户设置并应用音量
    Settings.load()
    UIScreens.applyVolumeSettings()

    -- 绑定状态机
    WireStateMachine()

    -- 初始化 UIScreens 模块（共享可变状态表）
    UIScreens.init(G)
    InputHandler.init(G)
    DP.init()  -- 白名单检查：非开发者账号隐藏 DevPanel

    -- 构建 UI 树
    G.uiRoot = UI.Panel {
        id = "root",
        width = "100%",
        height = "100%",
        children = {
            BattleCanvas { id = "battle_canvas" },
            UIScreens.CreateTitleScreen(),
            UIScreens.CreateDeployScreen(),
            UIScreens.CreateQuizScreen(),
            UIScreens.CreateBattleHUD(),
            UIScreens.CreateWaveClearOverlay(),
            UIScreens.CreateTalentScreen(),
            UIScreens.CreateGameOverScreen(),
            UIScreens.CreateSettlementScreen(),
            OTL.create(),
            OPP.create(),
            OMS.create(),
            SCard.create(),
            UIScreens.CreatePauseMenu(),
            UIScreens.CreateTitleSettingsOverlay(),
        },
    }
    UI.SetRoot(G.uiRoot)

    SubscribeToEvent("Update", "HandleUpdate")
    SubscribeToEvent("KeyDown", "HandleKeyDown")

    print("[Main] === 十六人格大战SBTI v0.7.0-P4 Ready ===")

    -- 进入标题状态（触发 onEnter:TITLE → hasSave 查询 → 显示"继续游戏"按钮）
    SM.transition(MA.STATES.TITLE)
end

function Stop()
    UI.Shutdown()
end

---@param eventType string
---@param eventData UpdateEventData
function HandleUpdate(eventType, eventData)
    local dt = eventData["TimeStep"]:GetFloat()

    -- 暂停时只处理输入（让玩家能解除暂停）和BGM，跳过所有游戏逻辑
    InputHandler.HandleMapInput(dt)
    BGM.update(dt)

    if G.paused then return end

    CMR.updateZoom(dt)
    CMR.updateFog(dt)
    CRR.update(dt)
    URR.update(dt)
    BFX.update(dt)
    VFX.update(dt)
    HUD.update(dt)
    CP.update(dt)
    TUT.update(dt)
    SM.update(dt)
end

---@param eventType string
---@param eventData KeyDownEventData
function HandleKeyDown(eventType, eventData)
    local key = eventData["Key"]:GetInt()
    if key == KEY_ESCAPE then
        if not SM.is(MA.STATES.TITLE) then
            -- 清除暂停状态和暂停菜单（可能在暂停中按 ESC）
            G.paused = false
            InputHandler.clearSelectMode()
            InputHandler.clearBoxSelection()
            local pm = G.uiRoot and G.uiRoot:FindById("pause_menu")
            if pm then pm:SetVisible(false) end
            SM.transition(MA.STATES.TITLE)
        end
    end
end
