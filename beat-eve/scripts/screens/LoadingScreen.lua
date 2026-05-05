-- ============================================================================
-- LoadingScreen - DWP 加载屏（美化版 v2）
-- 视觉特性：
--   1. 选卡背景图 + 暗色渐变遮罩（景深感）
--   2. Logo 图替代文字标题
--   3. DrawingMachine 纹理化进度条（华丽卷纹边框 + HP条填充）
--   4. 手指/鼠标追踪互动粒子（音符涟漪）
--   5. 浮动音符环境粒子
-- ============================================================================

local UI = require("urhox-libs/UI")
local ScreenManager = require("core.ScreenManager")
local DrawingMachine = require("core.DrawingMachine")
local DataOverride = require("core.DataOverride")
local FSC = require("core.FontStyleConfig")

local LoadingScreen = {}
FSC.Register("loading.title", "display", 28)
FSC.Register("loading.percent", "impact", 16)
FSC.Register("loading.tip", "fangsong", 12)
FSC.Register("loading.complete", "sans", 15)

-- ============================================================================
-- 资源清单
-- ============================================================================

local ALL_RESOURCES = {
    -- === 音乐 ===
    "Music/battle_bgm.ogg",
    "Music/map_bgm.ogg",
    "Music/title_bgm.ogg",

    -- === 音效 (Sounds/) ===
    "Sounds/defeat.ogg",
    "Sounds/hit_drum.ogg",
    "Sounds/miss.ogg",
    "Sounds/node_unlock.ogg",
    "Sounds/ui_click.ogg",

    -- === 音频 (audio/) ===
    "audio/BOOM - Evil Neuro.ogg",
    "audio/Elite Battle 2.ogg",
    "audio/LIFE - Neuro-sama.ogg",
    "audio/attack_small_v2.ogg",
    "audio/defeat.ogg",
    "audio/hit_drum_v2.ogg",
    "audio/node_unlock.ogg",
    "audio/sfx/attack_big.ogg",
    "audio/sfx/attack_small.ogg",
    "audio/sfx/attack_small_v2.ogg",
    "audio/sfx/beat_hit_light.ogg",
    "audio/sfx/beat_perfect_light.ogg",
    "audio/sfx/button_hover.ogg",
    "audio/sfx/charge_break.ogg",
    "audio/sfx/charge_up.ogg",
    "audio/sfx/combo_complete.ogg",
    "audio/sfx/countdown_go.ogg",
    "audio/sfx/countdown_ready.ogg",
    "audio/sfx/countdown_steady.ogg",
    "audio/sfx/counter_hit.ogg",
    "audio/sfx/counter_reflect.ogg",
    "audio/sfx/damage_taken.ogg",
    "audio/sfx/defeat.ogg",
    "audio/sfx/defend_block.ogg",
    "audio/sfx/enemy_intent.ogg",
    "audio/sfx/execution_hurt.ogg",
    "audio/sfx/heal_sound.ogg",
    "audio/sfx/hit_drum_v2.ogg",
    "audio/sfx/instrument_equip.ogg",
    "audio/sfx/legendary_shine.ogg",
    "audio/sfx/node_unlock.ogg",
    "audio/sfx/perfect_hit.ogg",
    "audio/sfx/perfect_judge.ogg",
    "audio/sfx/phase_transition.ogg",
    "audio/sfx/piano_choice_confirm.ogg",
    "audio/sfx/round_start.ogg",
    "audio/sfx/scene_confirm.ogg",
    "audio/sfx/screen_whoosh.ogg",
    "audio/sfx/skill_acquire.ogg",
    "audio/sfx/skill_trigger.ogg",
    "audio/sfx/victory.ogg",
    "audio/一层boss.ogg",
    "audio/一层小怪3.ogg",
    "audio/一层精英1.ogg",
    "audio/小怪1.ogg",
    "audio/小怪备用.ogg",
    "audio/标题.ogg",

    -- === 贴图 (Textures/) ===
    "Textures/title_background.jpg",
    "Textures/map_background.jpg",
    "Textures/nav_background.png",
    "Textures/UI/coarse_noise_64.png",
    "Textures/UI/fabric_weave_64.png",
    "Textures/UI/fine_grain_64.png",
    "Textures/UI/grain_32.png",
    "Textures/UI/noise_fine_32.png",
    "Textures/UI/noise_tile_64.png",
    "Textures/UI/organic_pattern_128.png",
    "Textures/UI/panels/clean_frame_1.png",
    "Textures/UI/panels/clean_frame_3.png",
    "Textures/UI/panels/diamond_frame_1.png",
    "Textures/UI/panels/dot_frame_1.png",
    "Textures/UI/panels/filled_panel_1.png",
    "Textures/UI/panels/glow_frame_1.png",
    "Textures/UI/panels/hp_bar_design.png",
    "Textures/UI/panels/hp_bar_fill.png",
    "Textures/UI/panels/hp_bar_frame.png",
    "Textures/UI/panels/icon_frame_1.png",
    "Textures/UI/panels/icon_frame_5.png",
    "Textures/UI/panels/marble_1.png",
    "Textures/UI/panels/marble_5.png",
    "Textures/UI/panels/marble_9.png",
    "Textures/UI/panels/ornate_frame_1.png",
    "Textures/UI/panels/panel_beige.png",
    "Textures/UI/panels/panel_blue.png",
    "Textures/UI/panels/panel_brown.png",
    "Textures/UI/panels/vine_frame_1.png",
    "Textures/UI/panels/weave_frame_1.png",
    "Textures/UI/speckle_dot_64.png",
    "Textures/skills/accent.png",
    "Textures/skills/adagio.png",
    "Textures/skills/afterglow.png",
    "Textures/skills/beat_chain.png",
    "Textures/skills/buildup.png",
    "Textures/skills/chord.png",
    "Textures/skills/counterpoint.png",
    "Textures/skills/crescendo.png",
    "Textures/skills/deathknell.png",
    "Textures/skills/distortion.png",
    "Textures/skills/echo.png",
    "Textures/skills/encore.png",
    "Textures/skills/fermata.png",
    "Textures/skills/finale.png",
    "Textures/skills/forte.png",
    "Textures/skills/ghost_style.png",
    "Textures/skills/groove.png",
    "Textures/skills/harmonics.png",
    "Textures/skills/improvise.png",
    "Textures/skills/offbeat.png",
    "Textures/skills/overdrive.png",
    "Textures/skills/piano_touch.png",
    "Textures/skills/prelude.png",
    "Textures/skills/quick_beat.png",
    "Textures/skills/resonance.png",
    "Textures/skills/rest.png",
    "Textures/skills/staccato.png",
    "Textures/skills/syncopation.png",
    "Textures/skills/tremolo.png",
    "Textures/skills/variation.png",
    "Textures/skills/vitality.png",
    "Textures/skills/warspirit.png",

    -- === 图片 (image/) ===
    "image/btn_lace_frame.png",
    "image/btn_rect_frame.png",
    "image/canye.jpg",
    "image/enemy_boss_f.png",
    "image/enemy_boss_m.png",
    "image/enemy_elite_f.png",
    "image/enemy_elite_m.png",
    "image/enemy_singer_f.png",
    "image/enemy_singer_m.png",
    "image/go.png",
    "image/hero_portrait.png",
    "image/icon_close_lg.png",
    "image/jing.png",
    "image/logo.png",
    "image/map.jpg",
    "image/map_background.jpg",
    "image/ming.png",
    "image/new one.jpg",
    "image/nojing.png",
    "image/noming.png",
    "image/noyin.png",
    "image/nozou.png",
    "image/oldshop.jpg",
    "image/ready.png",
    "image/senior.jpg",
    "image/shop.jpg",
    "image/starting.png",
    "image/starting_compressed.jpg",
    "image/steady.png",
    "image/studio.jpg",
    "image/tiantai.jpg",
    "image/title_background.png",
    "image/yin.png",
    "image/yyls.png",
    "image/yyls_portrait_compressed.png",
    "image/zou.png",
    "image/三角铁.jpg",
    "image/乐器.png",
    "image/乐录背景.png",
    "image/休止.png",
    "image/传奇飞V.jpg",
    "image/余韵.png",
    "image/共鸣.png",
    "image/军鼓.jpg",
    "image/切分.png",
    "image/前奏.png",
    "image/加速拍.png",
    "image/即兴.png",
    "image/双颈吉他.jpg",
    "image/变奏.png",
    "image/口琴.jpg",
    "image/合成器键盘.jpg",
    "image/售货机.jpg",
    "image/圆号.jpg",
    "image/坚定.png",
    "image/增幅.png",
    "image/大提琴.jpg",
    "image/安可.png",
    "image/定制架子鼓.jpg",
    "image/定制话筒.jpg",
    "image/对位.png",
    "image/对抗.jpg",
    "image/幽灵风格.png",
    "image/开始比赛.png",
    "image/弃赛.png",
    "image/强音.png",
    "image/战意.png",
    "image/手风琴.jpg",
    "image/技艺.png",
    "image/技艺专精卡面.png",
    "image/技艺入门卡面.png",
    "image/技艺进阶卡面.png",
    "image/拍感.png",
    "image/拨片.jpg",
    "image/指挥棒.jpg",
    "image/效果器踏板.jpg",
    "image/断音器.jpg",
    "image/木吉他.jpg",
    "image/柔板.png",
    "image/校园歌手.jpg",
    "image/校赛boss.jpg",
    "image/校赛精英.jpg",
    "image/泛音.png",
    "image/渐强.png",
    "image/电吉他.jpg",
    "image/电子鼓机.jpg",
    "image/电贝斯.jpg",
    "image/白川泠事件立绘.png",
    "image/破音.png",
    "image/社团乐手.jpg",
    "image/社团新人.jpg",
    "image/神秘转学生.jpg",
    "image/管风琴.jpg",
    "image/练习鼓垫.jpg",
    "image/终章.png",
    "image/绝响.png",
    "image/继续比赛.png",
    "image/翻盘.png",
    "image/老板.png",
    "image/节拍器.jpg",
    "image/蓄势.png",
    "image/设置背景.png",
    "image/跟拍失败右手.png",
    "image/跟拍失败左手.png",
    "image/跟拍失败电脑.png",
    "image/跟拍常态右手.png",
    "image/跟拍常态左手.png",
    "image/跟拍常态电脑.png",
    "image/跟拍成功右手.png",
    "image/跟拍成功左手.png",
    "image/跟拍成功电脑.png",
    "image/转学生.png",
    "image/转学生事件.jpg",
    "image/轮指.png",
    "image/进阶电吉他.jpg",
    "image/选卡背景.png",
    "image/重音.png",
    "image/钢琴.jpg",
    "image/铃鼓.jpg",
    "image/长笛.jpg",
    "image/音乐爱好者.jpg",
    "image/音乐老师新手战斗.jpg",
}

-- ============================================================================
-- LoadingWidget
-- ============================================================================

local LoadingWidget = UI.Widget:Extend("LoadingWidget")

local NOTE_SYMBOLS = { "♪", "♫", "♬", "♩" }
local SPARK_SYMBOLS = { "✦", "✨", "·" }

-- 模块级状态
local targetProgress_ = 0
local displayProgress_ = 0
local downloadDone_ = false
local totalTime_ = 0
local lastProgressTime_ = 0
local TIMEOUT_SECONDS = 30
local showTimeout_ = false
local switching_ = false
local doneDelay_ = 0
local downloadGroupId_ = nil

-- 纹理句柄（DWP 下延迟加载）
local bgHandle_ = 0
local logoHandle_ = 0
local lastTexCheck_ = -1

-- 触摸/鼠标交互
local touchX_ = 0.5
local touchY_ = 0.5
local touching_ = false

-- 进度条动画
local shimmerPhase_ = 0

function LoadingWidget:Init(props)
    props = props or {}
    props.width = "100%"
    props.height = "100%"
    UI.Widget.Init(self, props)

    -- 环境浮动粒子（音符）
    self.ambientParticles_ = {}
    for i = 1, 10 do
        self.ambientParticles_[i] = self:CreateAmbientParticle()
    end

    -- 触摸跟踪粒子
    self.touchParticles_ = {}

    -- 涟漪效果
    self.ripples_ = {}

    self.retryBtn_ = nil
end

function LoadingWidget:CreateAmbientParticle()
    return {
        x = math.random(),
        y = math.random(),
        vx = (math.random() - 0.5) * 0.015,
        vy = -(math.random() * 0.012 + 0.005),
        alpha = math.random() * 50 + 20,
        size = math.random() * 6 + 8,
        symbol = NOTE_SYMBOLS[math.random(1, #NOTE_SYMBOLS)],
        life = math.random() * 5 + 3,
        maxLife = 0,
        rotation = math.random() * 360,
        rotSpeed = (math.random() - 0.5) * 30,
    }
end

function LoadingWidget:CreateTouchParticle(nx, ny)
    local angle = math.random() * math.pi * 2
    local speed = math.random() * 0.06 + 0.02
    return {
        x = nx,
        y = ny,
        vx = math.cos(angle) * speed,
        vy = math.sin(angle) * speed - 0.02,
        alpha = math.random() * 100 + 155,
        size = math.random() * 4 + 3,
        symbol = SPARK_SYMBOLS[math.random(1, #SPARK_SYMBOLS)],
        life = math.random() * 0.8 + 0.4,
        maxLife = 0,
    }
end

function LoadingWidget:CreateRipple(nx, ny)
    return {
        x = nx,
        y = ny,
        radius = 0,
        maxRadius = math.random() * 30 + 40,
        alpha = 180,
        life = 0.6,
        maxLife = 0.6,
    }
end

function LoadingWidget:OnUpdate(dt)
    totalTime_ = totalTime_ + dt
    shimmerPhase_ = shimmerPhase_ + dt * 1.2

    -- 读取触摸/鼠标位置
    local dpr = graphics:GetDPR()
    local W = graphics:GetWidth() / dpr
    local H = graphics:GetHeight() / dpr

    local isPress = input:GetMouseButtonPress(MOUSEB_LEFT)
    if W > 0 and H > 0 then
        local mx = input.mousePosition.x / dpr
        local my = input.mousePosition.y / dpr
        local nx = mx / W
        local ny = my / H

        -- 检测鼠标是否移动（与上一帧位置比较）
        local moved = math.abs(nx - touchX_) > 0.002 or math.abs(ny - touchY_) > 0.002
        touchX_ = nx
        touchY_ = ny

        -- 鼠标移动即生成跟手粒子（不需要按住）
        if moved and nx > 0 and nx < 1 and ny > 0 and ny < 1 then
            touching_ = true
            local p = self:CreateTouchParticle(touchX_, touchY_)
            p.maxLife = p.life
            self.touchParticles_[#self.touchParticles_ + 1] = p
        else
            touching_ = false
        end

        -- 点击时生成涟漪
        if isPress then
            local r = self:CreateRipple(touchX_, touchY_)
            self.ripples_[#self.ripples_ + 1] = r
        end

        -- 触屏多点（num touches）
        if input.numTouches and input.numTouches > 0 then
            for ti = 0, input.numTouches - 1 do
                ---@type TouchState
                local ts = input:GetTouch(ti)
                if ts then
                    local tx = ts.position.x / dpr / W
                    local ty = ts.position.y / dpr / H
                    touchX_ = tx
                    touchY_ = ty
                    touching_ = true
                    local p = self:CreateTouchParticle(tx, ty)
                    p.maxLife = p.life
                    self.touchParticles_[#self.touchParticles_ + 1] = p
                end
            end
        end
    end

    -- 更新环境粒子
    for i, p in ipairs(self.ambientParticles_) do
        p.x = p.x + p.vx * dt
        p.y = p.y + p.vy * dt
        p.life = p.life - dt
        p.rotation = p.rotation + p.rotSpeed * dt
        if p.life <= 0 or p.y < -0.1 then
            self.ambientParticles_[i] = self:CreateAmbientParticle()
            self.ambientParticles_[i].maxLife = self.ambientParticles_[i].life
            self.ambientParticles_[i].y = 1.1
        end
        if p.x < -0.05 then p.x = 1.05 end
        if p.x > 1.05 then p.x = -0.05 end
    end

    -- 更新触摸粒子
    local alive = {}
    for _, p in ipairs(self.touchParticles_) do
        p.x = p.x + p.vx * dt
        p.y = p.y + p.vy * dt
        p.vy = p.vy + 0.05 * dt  -- 微重力
        p.life = p.life - dt
        if p.life > 0 then
            alive[#alive + 1] = p
        end
    end
    self.touchParticles_ = alive

    -- 更新涟漪
    local aliveRipples = {}
    for _, r in ipairs(self.ripples_) do
        r.life = r.life - dt
        local t = 1 - (r.life / r.maxLife)
        r.radius = r.maxRadius * t
        r.alpha = math.floor(180 * (1 - t * t))
        if r.life > 0 then
            aliveRipples[#aliveRipples + 1] = r
        end
    end
    self.ripples_ = aliveRipples

    -- 限制粒子数量
    if #self.touchParticles_ > 60 then
        local trimmed = {}
        for i = #self.touchParticles_ - 59, #self.touchParticles_ do
            trimmed[#trimmed + 1] = self.touchParticles_[i]
        end
        self.touchParticles_ = trimmed
    end

    -- 平滑插值进度条（最短停留 1 秒，避免闪屏；实际下载慢则按真实进度走）
    local VIRTUAL_MIN_DURATION = 1.0
    if displayProgress_ < targetProgress_ then
        -- 时间限速：即使下载瞬间完成，进度条也按时间匀速推进
        local timeCap = math.min(1.0, totalTime_ / VIRTUAL_MIN_DURATION)
        local cappedTarget = math.min(targetProgress_, timeCap)

        displayProgress_ = displayProgress_ + (cappedTarget - displayProgress_) * math.min(1, dt * 5)
        if cappedTarget - displayProgress_ < 0.001 then
            displayProgress_ = cappedTarget
        end
    end

    -- 超时检测
    if not downloadDone_ and not showTimeout_ and totalTime_ > 3.0
       and totalTime_ - lastProgressTime_ > TIMEOUT_SECONDS then
        showTimeout_ = true
        print("[LoadingScreen] Download timeout detected")
    end

    -- 重试按钮点击
    if showTimeout_ and self.retryBtn_ then
        if isPress then
            local mx = input.mousePosition.x / dpr
            local my = input.mousePosition.y / dpr
            local btn = self.retryBtn_
            if mx >= btn.x and mx <= btn.x + btn.w and my >= btn.y and my <= btn.y + btn.h then
                print("[LoadingScreen] Retry clicked")
                showTimeout_ = false
                lastProgressTime_ = totalTime_
                LoadingScreen.StartDownload()
            end
        end
    end

    -- 下载完成 → 切换（等待 DataOverride 云端数据就绪，超时 5s 兜底防止卡死 —— BUG-72c clientScore 回调不可靠）
    if downloadDone_ and not switching_ then
        doneDelay_ = doneDelay_ + dt
        if doneDelay_ > 0.3 and displayProgress_ >= 0.99 then
            local dataReady = DataOverride.IsLoaded()
            if dataReady or doneDelay_ > 5.0 then
                if not dataReady then
                    print("[LoadingScreen] WARNING: DataOverride not loaded after 5s, proceeding with defaults")
                end
                switching_ = true
                print("[LoadingScreen] All resources downloaded, switching to title screen")
                ScreenManager.Switch("title")
            end
        end
    end
end

-- ============================================================================
-- 渲染
-- ============================================================================

function LoadingWidget:Render(nvg)
    local l = self:GetAbsoluteLayout()
    local x, y, W, H = l.x, l.y, l.w, l.h
    if W <= 0 or H <= 0 then return end

    nvgSave(nvg)
    nvgIntersectScissor(nvg, x, y, W, H)

    -- ── 尝试加载图片纹理（DWP 下延迟可用）──
    if totalTime_ - lastTexCheck_ > 0.5 then
        lastTexCheck_ = totalTime_
        if bgHandle_ == 0 then
            bgHandle_ = nvgCreateImage(nvg, "image/选卡背景.png", 0)
        end
        if logoHandle_ == 0 then
            logoHandle_ = nvgCreateImage(nvg, "image/logo.png", NVG_IMAGE_PREMULTIPLIED)
        end
    end

    -- ── 1. 背景层 ──
    self:RenderBackground(nvg, x, y, W, H)

    -- ── 2. 涟漪效果（在背景上方、UI下方）──
    self:RenderRipples(nvg, x, y, W, H)

    -- ── 3. 环境粒子 ──
    self:RenderAmbientParticles(nvg, x, y, W, H)

    -- ── 4. 触摸跟踪粒子 ──
    self:RenderTouchParticles(nvg, x, y, W, H)

    -- ── 5. Logo ──
    self:RenderLogo(nvg, x, y, W, H)

    -- ── 6. 进度条 ──
    self:RenderProgressBar(nvg, x, y, W, H)

    -- ── 7. 提示文字 ──
    self:RenderTipText(nvg, x, y, W, H)

    -- ── 8. 重试按钮 ──
    if showTimeout_ then
        self:RenderRetryButton(nvg, x, y, W, H)
    else
        self.retryBtn_ = nil
    end

    nvgRestore(nvg)
end

-- ── 背景：选卡背景图 + 暗色遮罩 + 暗角 ──
function LoadingWidget:RenderBackground(nvg, x, y, W, H)
    -- 底色渐变（始终可见，作为图片加载前的兜底）
    local bgPaint = nvgLinearGradient(nvg, x, y, x, y + H,
        nvgRGBA(18, 12, 35, 255),
        nvgRGBA(30, 18, 50, 255))
    nvgBeginPath(nvg)
    nvgRect(nvg, x, y, W, H)
    nvgFillPaint(nvg, bgPaint)
    nvgFill(nvg)

    -- 背景图叠加（DWP 下载完成后渐现）
    if bgHandle_ > 0 then
        -- cover 模式铺满
        local imgW, imgH = nvgImageSize(nvg, bgHandle_)
        if imgW > 0 and imgH > 0 then
            local scale = math.max(W / imgW, H / imgH)
            local drawW = imgW * scale
            local drawH = imgH * scale
            local ox = x + (W - drawW) / 2
            local oy = y + (H - drawH) / 2
            local imgPaint = nvgImagePattern(nvg, ox, oy, drawW, drawH, 0, bgHandle_, 0.45)
            nvgBeginPath(nvg)
            nvgRect(nvg, x, y, W, H)
            nvgFillPaint(nvg, imgPaint)
            nvgFill(nvg)
        end
    end

    -- 暗色遮罩（让前景元素更突出）
    local overlayPaint = nvgLinearGradient(nvg, x, y, x, y + H,
        nvgRGBA(10, 5, 25, 120),
        nvgRGBA(15, 8, 35, 180))
    nvgBeginPath(nvg)
    nvgRect(nvg, x, y, W, H)
    nvgFillPaint(nvg, overlayPaint)
    nvgFill(nvg)

    -- 暗角（四角变暗，聚焦中心）
    local vigR = math.max(W, H) * 0.7
    local vigPaint = nvgRadialGradient(nvg,
        x + W / 2, y + H / 2,
        vigR * 0.4, vigR,
        nvgRGBA(0, 0, 0, 0),
        nvgRGBA(0, 0, 0, 100))
    nvgBeginPath(nvg)
    nvgRect(nvg, x, y, W, H)
    nvgFillPaint(nvg, vigPaint)
    nvgFill(nvg)
end

-- ── Logo ──
function LoadingWidget:RenderLogo(nvg, x, y, W, H)
    local centerX = x + W / 2
    local logoY = y + H * 0.32

    if logoHandle_ > 0 then
        local imgW, imgH = nvgImageSize(nvg, logoHandle_)
        if imgW > 0 and imgH > 0 then
            -- 自适应大小，最大宽度 50% 屏幕宽
            local maxLogoW = math.min(W * 0.5, 480)
            local scale = maxLogoW / imgW
            local drawW = imgW * scale
            local drawH = imgH * scale
            local lx = centerX - drawW / 2
            local ly = logoY - drawH / 2

            -- Logo 微光晕
            local glowPaint = nvgRadialGradient(nvg,
                centerX, logoY,
                drawW * 0.3, drawW * 0.8,
                nvgRGBA(140, 100, 220, 25),
                nvgRGBA(140, 100, 220, 0))
            nvgBeginPath(nvg)
            nvgRect(nvg, lx - drawW * 0.3, ly - drawH * 0.3, drawW * 1.6, drawH * 1.6)
            nvgFillPaint(nvg, glowPaint)
            nvgFill(nvg)

            -- Logo 图片
            local logoPaint = nvgImagePattern(nvg, lx, ly, drawW, drawH, 0, logoHandle_, 1.0)
            nvgBeginPath(nvg)
            nvgRect(nvg, lx, ly, drawW, drawH)
            nvgFillPaint(nvg, logoPaint)
            nvgFill(nvg)
        end
    else
        -- 图片未加载时显示简约文字（兜底）
        nvgFontFace(nvg, FSC.Get("loading.title").face)
        nvgFontSize(nvg, FSC.Get("loading.title").size)
        nvgFillColor(nvg, nvgRGBA(200, 180, 240, 180))
        nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
        nvgText(nvg, centerX, logoY, T("loading.fallback_title"))
    end
end

-- ── 进度条（DrawingMachine 纹理 + NanoVG 基础层）──
function LoadingWidget:RenderProgressBar(nvg, x, y, W, H)
    -- 进度条位置：中下区域
    local barW = math.min(W * 0.65, 520)
    local barH = 28
    local barX = x + (W - barW) / 2
    local barY = y + H * 0.68

    -- 外层阴影
    local shadowPaint = nvgBoxGradient(nvg,
        barX, barY + 2, barW, barH,
        barH / 2, 10,
        nvgRGBA(0, 0, 0, 80),
        nvgRGBA(0, 0, 0, 0))
    nvgBeginPath(nvg)
    nvgRect(nvg, barX - 15, barY - 8, barW + 30, barH + 25)
    nvgFillPaint(nvg, shadowPaint)
    nvgFill(nvg)

    -- 进度条背景轨道
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, barX, barY, barW, barH, barH / 2)
    nvgFillColor(nvg, nvgRGBA(20, 12, 40, 200))
    nvgFill(nvg)

    -- 内凹效果
    local innerShadow = nvgBoxGradient(nvg,
        barX, barY, barW, barH,
        barH / 2, 3,
        nvgRGBA(0, 0, 0, 60),
        nvgRGBA(0, 0, 0, 0))
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, barX, barY, barW, barH, barH / 2)
    nvgFillPaint(nvg, innerShadow)
    nvgFill(nvg)

    -- 进度条填充（紫色渐变 + 发光）
    if displayProgress_ > 0.005 then
        local fillW = barW * displayProgress_
        local pad = 3
        local fillH = barH - pad * 2
        local fillX = barX + pad
        local fillY = barY + pad
        local actualFillW = math.max(fillH, fillW - pad * 2)

        nvgSave(nvg)
        nvgIntersectScissor(nvg, fillX, fillY, actualFillW, fillH)

        -- 主体渐变填充
        local fillPaint = nvgLinearGradient(nvg,
            fillX, fillY, fillX + actualFillW, fillY,
            nvgRGBA(100, 50, 180, 255),
            nvgRGBA(180, 100, 255, 255))
        nvgBeginPath(nvg)
        nvgRoundedRect(nvg, fillX, fillY, actualFillW, fillH, fillH / 2)
        nvgFillPaint(nvg, fillPaint)
        nvgFill(nvg)

        -- 顶部高光带
        local hlPaint = nvgLinearGradient(nvg,
            fillX, fillY, fillX, fillY + fillH * 0.4,
            nvgRGBA(255, 255, 255, 50),
            nvgRGBA(255, 255, 255, 0))
        nvgBeginPath(nvg)
        nvgRoundedRect(nvg, fillX, fillY, actualFillW, fillH * 0.5, fillH / 2)
        nvgFillPaint(nvg, hlPaint)
        nvgFill(nvg)

        -- 流动光效（shimmer）
        local shimmerX = fillX + (actualFillW * ((math.sin(shimmerPhase_) + 1) / 2))
        local shimmerW = 60
        local shimmerPaint = nvgLinearGradient(nvg,
            shimmerX - shimmerW / 2, fillY,
            shimmerX + shimmerW / 2, fillY,
            nvgRGBA(255, 255, 255, 0),
            nvgRGBA(255, 255, 255, 35))
        nvgBeginPath(nvg)
        nvgRoundedRect(nvg, fillX, fillY, actualFillW, fillH, fillH / 2)
        nvgFillPaint(nvg, shimmerPaint)
        nvgFill(nvg)

        nvgRestore(nvg)

        -- 进度条末端发光点
        local tipGlowX = fillX + actualFillW
        local tipGlowY = fillY + fillH / 2
        local tipGlow = nvgRadialGradient(nvg,
            tipGlowX, tipGlowY,
            2, 15,
            nvgRGBA(220, 180, 255, 120),
            nvgRGBA(220, 180, 255, 0))
        nvgBeginPath(nvg)
        nvgCircle(nvg, tipGlowX, tipGlowY, 15)
        nvgFillPaint(nvg, tipGlow)
        nvgFill(nvg)
    end

    -- DrawingMachine 华丽卷纹边框叠加
    -- 尺寸比进度条稍大，形成装饰框
    local frameMargin = 8
    DrawingMachine.RenderCatalogPanel(nvg,
        barX - frameMargin,
        barY - frameMargin,
        barW + frameMargin * 2,
        barH + frameMargin * 2,
        "ornate_frame_1",
        {
            tintColor = { 140, 100, 220, 180 },
        }
    )

    -- 外边框描边
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, barX - 1, barY - 1, barW + 2, barH + 2, barH / 2 + 1)
    nvgStrokeColor(nvg, nvgRGBA(140, 100, 220, 60))
    nvgStrokeWidth(nvg, 1)
    nvgStroke(nvg)

    -- 百分比文字
    nvgFontFace(nvg, FSC.Get("loading.percent").face)
    nvgFontSize(nvg, FSC.Get("loading.percent").size)
    nvgFillColor(nvg, nvgRGBA(230, 210, 255, 220))
    nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    local pctText = string.format("%.0f%%", displayProgress_ * 100)
    nvgText(nvg, x + W / 2, barY + barH + 22, pctText)
end

-- ── 提示文字 ──
function LoadingWidget:RenderTipText(nvg, x, y, W, H)
    local barY = y + H * 0.68
    local tipY = barY + 28 + 42

    local tipText = T("loading.tip")
    if showTimeout_ then
        tipText = T("loading.timeout")
    elseif displayProgress_ >= 0.99 then
        tipText = T("loading.done")
    end
    nvgFontFace(nvg, FSC.Get("loading.tip").face)
    nvgFontSize(nvg, FSC.Get("loading.tip").size)
    nvgFillColor(nvg, nvgRGBA(160, 140, 200, 130))
    nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    nvgText(nvg, x + W / 2, tipY, tipText)
end

-- ── 环境粒子 ──
function LoadingWidget:RenderAmbientParticles(nvg, x, y, W, H)
    nvgFontFace(nvg, "sans")
    for _, p in ipairs(self.ambientParticles_) do
        local lifeRatio = p.life / (p.maxLife > 0 and p.maxLife or 1)
        local a = math.floor(p.alpha * lifeRatio)
        if a > 2 then
            nvgSave(nvg)
            local px = x + p.x * W
            local py = y + p.y * H
            nvgTranslate(nvg, px, py)
            nvgRotate(nvg, math.rad(p.rotation))
            nvgFontSize(nvg, p.size)
            nvgFillColor(nvg, nvgRGBA(160, 120, 230, a))
            nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
            nvgText(nvg, 0, 0, p.symbol)
            nvgRestore(nvg)
        end
    end
end

-- ── 触摸跟踪粒子 ──
function LoadingWidget:RenderTouchParticles(nvg, x, y, W, H)
    for _, p in ipairs(self.touchParticles_) do
        local lifeRatio = p.life / (p.maxLife > 0 and p.maxLife or 1)
        local a = math.floor(p.alpha * lifeRatio)
        if a > 2 then
            local px = x + p.x * W
            local py = y + p.y * H
            local sz = p.size * (0.5 + lifeRatio * 0.5)

            -- 粒子光晕
            local glowPaint = nvgRadialGradient(nvg,
                px, py, 0, sz * 2.5,
                nvgRGBA(180, 140, 255, math.floor(a * 0.3)),
                nvgRGBA(180, 140, 255, 0))
            nvgBeginPath(nvg)
            nvgCircle(nvg, px, py, sz * 2.5)
            nvgFillPaint(nvg, glowPaint)
            nvgFill(nvg)

            -- 粒子核心
            nvgBeginPath(nvg)
            nvgCircle(nvg, px, py, sz)
            nvgFillColor(nvg, nvgRGBA(220, 190, 255, a))
            nvgFill(nvg)
        end
    end
end

-- ── 涟漪效果 ──
function LoadingWidget:RenderRipples(nvg, x, y, W, H)
    for _, r in ipairs(self.ripples_) do
        if r.alpha > 2 then
            local rx = x + r.x * W
            local ry = y + r.y * H
            nvgBeginPath(nvg)
            nvgCircle(nvg, rx, ry, r.radius)
            nvgStrokeColor(nvg, nvgRGBA(160, 120, 240, r.alpha))
            nvgStrokeWidth(nvg, 1.5)
            nvgStroke(nvg)
        end
    end
end

-- ── 重试按钮 ──
function LoadingWidget:RenderRetryButton(nvg, x, y, W, H)
    local barY = y + H * 0.68
    local btnW = 130
    local btnH = 38
    local btnX = x + (W - btnW) / 2
    local btnY = barY + 90

    -- 按钮阴影
    local shadowPaint = nvgBoxGradient(nvg,
        btnX, btnY + 2, btnW, btnH,
        19, 6,
        nvgRGBA(0, 0, 0, 60),
        nvgRGBA(0, 0, 0, 0))
    nvgBeginPath(nvg)
    nvgRect(nvg, btnX - 10, btnY - 5, btnW + 20, btnH + 20)
    nvgFillPaint(nvg, shadowPaint)
    nvgFill(nvg)

    -- 按钮背景
    local btnPaint = nvgLinearGradient(nvg,
        btnX, btnY, btnX, btnY + btnH,
        nvgRGBA(120, 70, 200, 200),
        nvgRGBA(90, 50, 170, 220))
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, btnX, btnY, btnW, btnH, 19)
    nvgFillPaint(nvg, btnPaint)
    nvgFill(nvg)

    -- 按钮高光
    local btnHl = nvgLinearGradient(nvg,
        btnX, btnY, btnX, btnY + btnH * 0.45,
        nvgRGBA(255, 255, 255, 30),
        nvgRGBA(255, 255, 255, 0))
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, btnX, btnY, btnW, btnH * 0.5, 19)
    nvgFillPaint(nvg, btnHl)
    nvgFill(nvg)

    -- 按钮边框
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, btnX, btnY, btnW, btnH, 19)
    nvgStrokeColor(nvg, nvgRGBA(180, 140, 255, 120))
    nvgStrokeWidth(nvg, 1)
    nvgStroke(nvg)

    -- 按钮文字
    nvgFontFace(nvg, FSC.Get("loading.complete").face)
    nvgFontSize(nvg, FSC.Get("loading.complete").size)
    nvgFillColor(nvg, nvgRGBA(255, 255, 255, 240))
    nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    nvgText(nvg, x + W / 2, btnY + btnH / 2, T("loading.retry"))

    self.retryBtn_ = { x = btnX, y = btnY, w = btnW, h = btnH }
end

-- ============================================================================
-- 下载控制
-- ============================================================================

function LoadingScreen.StartDownload()
    print(string.format("[LoadingScreen] Starting batch download of %d resources...", #ALL_RESOURCES))

    if downloadGroupId_ then
        pcall(function() cache:CancelDownloadGroup(downloadGroupId_) end)
        downloadGroupId_ = nil
    end

    downloadGroupId_ = cache:DownloadResources(
        ALL_RESOURCES,
        function(success, failedCount)
            if success then
                print("[LoadingScreen] All resources downloaded successfully!")
            else
                print(string.format("[LoadingScreen] !! Download completed with %d failures !!", failedCount or 0))
                -- 逐个检查哪些资源没下到，直接报错
                local missingList = {}
                for _, path in ipairs(ALL_RESOURCES) do
                    if not cache:Exists(path) then
                        table.insert(missingList, path)
                        print(string.format("[LoadingScreen] ERROR: resource missing -> %s", path))
                    end
                end
                if #missingList > 0 then
                    print(string.format("[LoadingScreen] === %d resources FAILED to download ===", #missingList))
                end
            end
            targetProgress_ = 1.0
            downloadDone_ = true
        end,
        function(completed, total, downloadedBytes, totalBytes)
            if total > 0 then
                local p = completed / total
                if p > targetProgress_ then
                    targetProgress_ = p
                    lastProgressTime_ = totalTime_
                    showTimeout_ = false
                end
            end
            if completed % 20 == 0 or completed == total then
                print(string.format("[LoadingScreen] Progress: %d/%d (%.1f%%) - %.1f KB",
                    completed, total, (total > 0 and completed / total * 100 or 0),
                    (downloadedBytes or 0) / 1024))
            end
        end
    )
end

-- ============================================================================
-- Screen 接口
-- ============================================================================

---@type Widget|nil
local loadingWidget_ = nil

function LoadingScreen.Create(params)
    print("[LoadingScreen] Create (v2 - beautified)")

    -- 重置状态
    targetProgress_ = 0
    displayProgress_ = 0
    downloadDone_ = false
    switching_ = false
    doneDelay_ = 0
    totalTime_ = 0
    lastProgressTime_ = 0
    showTimeout_ = false
    downloadGroupId_ = nil
    bgHandle_ = 0
    logoHandle_ = 0
    lastTexCheck_ = -1
    shimmerPhase_ = 0

    loadingWidget_ = LoadingWidget {}

    local root = UI.Panel {
        id = "loadingRoot",
        width = "100%", height = "100%",
        children = { loadingWidget_ },
    }

    LoadingScreen.StartDownload()
    return root
end

function LoadingScreen.Destroy()
    print("[LoadingScreen] Destroy")

    if downloadGroupId_ then
        pcall(function() cache:CancelDownloadGroup(downloadGroupId_) end)
        downloadGroupId_ = nil
    end

    -- 清理纹理
    -- 注意：nvg 上下文在此处不可用，不能调用 nvgDeleteImage
    -- 句柄会随 UI 系统的 nvg 上下文一起释放
    bgHandle_ = 0
    logoHandle_ = 0
    loadingWidget_ = nil
end

function LoadingScreen.Update(dt)
    if loadingWidget_ then
        loadingWidget_:OnUpdate(dt)
    end
end

return LoadingScreen
