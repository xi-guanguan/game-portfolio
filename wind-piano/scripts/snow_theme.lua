-- ============================================================================
-- snow_theme.lua — TapTap 十周年雪夜主题
--
-- 功能: 雪夜背景 + 嗒啦啦立绘 + 表情弹出 + 十周年logo + 多层雪花动画
-- 弹琴联动: 雪花密度/速度随弹琴波动, 连续弹琴触发表情弹出
-- 设置时停: showSettings 时冻结所有动画和计时
-- ============================================================================

local M = {}

-- ============================================================================
-- 配置常量
-- ============================================================================

local CONFIG = {
    -- 背景图 (可在此切换方案)
    bgImage = "image/bg_snow_town_v2_b_20260331164234.png",

    -- 嗒啦啦立绘
    charImage = "image/冬装立绘_TRR_v1_2DF_2021_01.png",
    charHeightRatio = 0.80,       -- 立绘高度占屏幕高度的比例
    charBreathAmp = 2.0,          -- 呼吸浮动幅度 (px)
    charBreathPeriod = 4.0,       -- 呼吸周期 (秒)

    -- 十周年 logo
    logoImage = "image/裁剪头像为512x512 (3).png",
    logoSizeRatio = 0.10,         -- logo 显示大小占屏幕高度的比例 (~200%)
    logoYRatio = 0.04,            -- logo 垂直位置 (屏幕高度的比例)

    -- 表情弹出
    emoteImages = {
        "image/串串_TRR_v1_2DQ_2021_02.png",
        "image/串串_TRR_v1_2DQ_2021_04.png",
        "image/串串_TRR_v1_2DQ_2021_05.png",
    },
    emoteSizeRatio = 0.10,        -- 表情大小占屏幕高度的比例
    emoteAppearDur = 0.35,        -- 弹入动画时长
    emoteHoldDur = 2.8,           -- 持续显示时长
    emoteDisappearDur = 0.25,     -- 弹出动画时长
    emoteFirstDelay = { 15, 30 }, -- 首次触发的弹琴时长范围 (秒)
    emoteNextDelay = { 12, 25 },  -- 后续触发间隔范围 (秒)

    -- 雪花系统
    snowBaseCount = 30,           -- 基础小雪数量
    snowMaxCount = 120,           -- 最大暴雪数量
    snowBaseIntensity = 0.15,     -- 基础密度 (停弹状态)

    -- 弹琴检测
    playingThreshold = 2.0,       -- 两次按键间隔 < 此值算"在弹" (秒)

    -- 密度波动
    intensityRetargetInterval = { 3.0, 5.0 }, -- 重选目标密度的间隔范围
    intensityPlayingRange = { 0.2, 1.0 },     -- 弹琴时目标密度范围
    intensityLerpSpeed = 0.3,                  -- 弹琴时趋近速度
    intensityDecaySpeed = 0.08,                -- 停弹时回归速度

    -- 图层分配比例
    layerBottom = 0.30,           -- 底层 (立绘后面)
    layerMiddle = 0.65,           -- 中层 (立绘前面)
    layerTop = 0.05,              -- 顶层 (琴键前面)
}

-- ============================================================================
-- 内部状态
-- ============================================================================

-- NanoVG 上下文
local bgCtx_ = nil              -- 背景上下文 (renderOrder=100)
local decorCtx_ = nil           -- 装饰上下文引用 (外部传入, 用于顶层雪花)

-- 初始屏幕尺寸 (仅用于雪花初始化, 渲染时实时获取)
local initScreenW_ = 0
local initScreenH_ = 0

-- 图片句柄 & 尺寸
local bgImg_ = 0
local bgImgW_ = 0
local bgImgH_ = 0
local charImg_ = 0
local logoImg_ = 0
local emoteImgs_ = {}           -- { [1]=handle, [2]=handle, [3]=handle }

-- 立绘原始图片尺寸 (像素)
local charImgW_ = 0
local charImgH_ = 0

-- logo 原始图片尺寸 (像素)
local logoImgW_ = 0
local logoImgH_ = 0

-- 表情原始图片尺寸 (像素)
local emoteImgW_ = {}
local emoteImgH_ = {}

-- 动画时间
local totalTime_ = 0            -- 累计时间 (不含暂停)

-- Logo 抖动状态 (表情弹出时联动)
local logoShakeTimer_ = 0       -- 抖动剩余时间
local logoShakeOffsetX_ = 0
local logoShakeOffsetY_ = 0
local logoShakeRotation_ = 0

-- 弹琴检测
local lastNoteTime_ = -999      -- 上次按键时间
local playingDuration_ = 0      -- 连续弹琴时长

-- 雪花密度
local intensity_ = CONFIG.snowBaseIntensity   -- 当前密度
local targetIntensity_ = CONFIG.snowBaseIntensity  -- 目标密度
local retargetTimer_ = 0        -- 重选目标的计时器

-- 表情弹出状态
local emoteState_ = "idle"      -- idle / appear / hold / disappear
local emoteTimer_ = 0           -- 当前状态计时
local emoteIndex_ = 0           -- 当前表情索引 (1-3)
local emoteTriggerTime_ = 0     -- 触发表情需要的弹琴时长
local emoteScale_ = 0           -- 当前缩放
local emoteAlpha_ = 0           -- 当前透明度
local emoteRotation_ = 0        -- 当前旋转角度
local emoteOffsetX_ = 0         -- 水平偏移 (弹入方向)
local emoteOffsetY_ = 0         -- 垂直浮动

-- 雪花粒子池
local snowflakes_ = {}          -- { x, y, radius, alpha, speed, driftFreq, driftPhase, driftAmp, layer, speedMul }

-- ============================================================================
-- 缓动函数
-- ============================================================================

--- easeOutBack: 干净的过冲回弹 (皇室战争风格)
local function easeOutBack(t)
    local s = 1.70158
    t = t - 1
    return t * t * ((s + 1) * t + s) + 1
end

--- easeInBack: 弹出时的收缩加速
local function easeInBack(t)
    local s = 1.70158
    return t * t * ((s + 1) * t - s)
end

--- 线性插值
local function lerp(a, b, t)
    return a + (b - a) * t
end

--- 范围内随机浮点数
local function randRange(min, max)
    return min + math.random() * (max - min)
end

-- ============================================================================
-- 雪花管理
-- ============================================================================

--- 创建一个雪花
---@param layer number 0=底层, 1=中层, 2=顶层
---@param screenW number
---@param screenH number
---@param spawnAtTop boolean 是否在顶部生成 (false=随机高度, 用于初始化)
local function CreateSnowflake(layer, screenW, screenH, spawnAtTop)
    -- 根据类型分配属性
    local typeRoll = math.random()
    local radius, alpha, speed

    if typeRoll < 0.6 then
        -- 小雪粒 (60%)
        radius = randRange(1, 3)
        alpha = randRange(0.3, 0.5)
        speed = randRange(40, 80)
    elseif typeRoll < 0.9 then
        -- 中雪花 (30%)
        radius = randRange(3, 6)
        alpha = randRange(0.4, 0.7)
        speed = randRange(25, 50)
    else
        -- 大雪花 (10%)
        radius = randRange(5, 10)
        alpha = randRange(0.2, 0.5)
        speed = randRange(15, 30)
    end

    -- 顶层雪花强制小且透明
    if layer == 2 then
        radius = randRange(1.5, 3.5)
        alpha = randRange(0.15, 0.35)
    end

    return {
        x = math.random() * screenW,
        y = spawnAtTop and (-radius * 2) or (math.random() * screenH),
        radius = radius,
        alpha = alpha,
        speed = speed,
        driftFreq = randRange(0.3, 1.2),     -- 水平飘动频率
        driftPhase = math.random() * math.pi * 2,  -- 随机起始相位
        driftAmp = randRange(10, 40),         -- 水平飘动幅度
        layer = layer,
        speedMul = 1.0,                       -- 速度倍率 (受密度影响)
    }
end

--- 获取当前逻辑像素屏幕尺寸 (每帧实时计算)
local function GetScreenSize()
    local dpr = graphics:GetDPR()
    return graphics:GetWidth() / dpr, graphics:GetHeight() / dpr
end

--- 根据当前密度调整雪花总数
local function AdjustSnowflakeCount()
    local targetCount = math.floor(lerp(CONFIG.snowBaseCount, CONFIG.snowMaxCount, intensity_))
    local sw, sh = GetScreenSize()

    -- 补充不足的雪花
    while #snowflakes_ < targetCount do
        -- 按比例分配到各图层
        local roll = math.random()
        local layer
        if roll < CONFIG.layerBottom then
            layer = 0
        elseif roll < CONFIG.layerBottom + CONFIG.layerMiddle then
            layer = 1
        else
            layer = 2
        end
        snowflakes_[#snowflakes_ + 1] = CreateSnowflake(layer, sw, sh, true)
    end

    -- 移除多余的雪花 (从末尾移除, 自然消失)
    while #snowflakes_ > targetCount do
        snowflakes_[#snowflakes_] = nil
    end
end

--- 更新所有雪花位置
local function UpdateSnowflakes(dt)
    -- 速度倍率: 弱跟随密度 + 随机波动
    local baseSpeedMul = 0.7 + 0.6 * intensity_
    local sw, sh = GetScreenSize()

    for i = #snowflakes_, 1, -1 do
        local sf = snowflakes_[i]

        -- 更新位置
        local effectiveSpeed = sf.speed * sf.speedMul * baseSpeedMul
        sf.y = sf.y + effectiveSpeed * dt
        sf.x = sf.x + math.sin(totalTime_ * sf.driftFreq + sf.driftPhase) * sf.driftAmp * dt

        -- 偶尔微调速度倍率 (每帧 1% 概率)
        if math.random() < 0.01 then
            sf.speedMul = randRange(0.7, 1.3)
        end

        -- 超出屏幕底部 → 回到顶部
        if sf.y > sh + sf.radius * 2 then
            sf.y = -sf.radius * 2
            sf.x = math.random() * sw
        end

        -- 超出屏幕左右 → 环绕
        if sf.x < -sf.radius * 2 then
            sf.x = sw + sf.radius
        elseif sf.x > sw + sf.radius * 2 then
            sf.x = -sf.radius
        end
    end
end

--- 绘制指定图层的雪花
---@param vg userdata NanoVG 上下文
---@param layer number 图层 (0/1/2)
---@param scale number DPR 缩放
local function DrawSnowflakes(vg, layer, scale)
    for _, sf in ipairs(snowflakes_) do
        if sf.layer == layer then
            local px = sf.x * scale
            local py = sf.y * scale
            local pr = sf.radius * scale

            if pr > 4 * scale then
                -- 大雪花: 径向渐变柔光圆
                local inner = nvgRGBA(255, 255, 255, math.floor(sf.alpha * 255))
                local outer = nvgRGBA(255, 255, 255, 0)
                local paint = nvgRadialGradient(vg, px, py, 0, pr, inner, outer)
                nvgBeginPath(vg)
                nvgCircle(vg, px, py, pr)
                nvgFillPaint(vg, paint)
                nvgFill(vg)
            else
                -- 小/中雪花: 实心圆
                nvgBeginPath(vg)
                nvgCircle(vg, px, py, pr)
                nvgFillColor(vg, nvgRGBA(255, 255, 255, math.floor(sf.alpha * 255)))
                nvgFill(vg)
            end
        end
    end
end

-- ============================================================================
-- 表情弹出系统
-- ============================================================================

--- 重置表情触发计时器 (随机间隔)
local function ResetEmoteTrigger(isFirst)
    local range = isFirst and CONFIG.emoteFirstDelay or CONFIG.emoteNextDelay
    emoteTriggerTime_ = randRange(range[1], range[2])
end

--- 触发 logo 抖动 (表情弹出时联动)
local function TriggerLogoShake()
    logoShakeTimer_ = 0.5  -- 抖动持续 0.5 秒
end

--- 更新 logo 抖动动画
local function UpdateLogoShake(dt)
    if logoShakeTimer_ <= 0 then
        logoShakeOffsetX_ = 0
        logoShakeOffsetY_ = 0
        logoShakeRotation_ = 0
        return
    end

    logoShakeTimer_ = logoShakeTimer_ - dt
    -- 衰减的随机抖动
    local intensity = logoShakeTimer_ / 0.5  -- 1→0 衰减
    logoShakeOffsetX_ = math.sin(totalTime_ * 45) * 3 * intensity
    logoShakeOffsetY_ = math.cos(totalTime_ * 37) * 2 * intensity
    logoShakeRotation_ = math.sin(totalTime_ * 53) * math.rad(4) * intensity

    if logoShakeTimer_ <= 0 then
        logoShakeOffsetX_ = 0
        logoShakeOffsetY_ = 0
        logoShakeRotation_ = 0
    end
end

--- 更新表情状态机
local function UpdateEmote(dt)
    if emoteState_ == "idle" then
        -- 检查是否达到触发条件
        if playingDuration_ >= emoteTriggerTime_ then
            -- 触发弹出
            emoteIndex_ = math.random(1, #CONFIG.emoteImages)
            emoteState_ = "appear"
            emoteTimer_ = 0
            emoteScale_ = 0
            emoteAlpha_ = 0
            emoteRotation_ = 0
            emoteOffsetX_ = -30   -- 从左侧飞入
            emoteOffsetY_ = 0
            -- 触发 logo 抖动
            TriggerLogoShake()
            -- 重置触发计时（下次要弹琴多久才再触发）
            playingDuration_ = 0
            ResetEmoteTrigger(false)
        end

    elseif emoteState_ == "appear" then
        emoteTimer_ = emoteTimer_ + dt
        local t = math.min(1.0, emoteTimer_ / CONFIG.emoteAppearDur)
        local eased = easeOutBack(t)

        emoteScale_ = eased * 1.0
        emoteAlpha_ = math.min(1.0, t / 0.3)  -- 前 30% 淡入
        emoteRotation_ = math.sin(t * math.pi * 3) * math.rad(8) * (1 - t) -- 摆动衰减
        emoteOffsetX_ = lerp(-30, 0, eased)    -- 从左侧飞入

        if t >= 1.0 then
            emoteState_ = "hold"
            emoteTimer_ = 0
            emoteScale_ = 1.0
            emoteAlpha_ = 1.0
            emoteRotation_ = 0
            emoteOffsetX_ = 0
        end

    elseif emoteState_ == "hold" then
        emoteTimer_ = emoteTimer_ + dt

        -- 微弱浮动呼吸
        emoteOffsetY_ = math.sin(totalTime_ * (2 * math.pi / 3.0)) * 2
        -- 微弱左右摇摆
        emoteRotation_ = math.sin(totalTime_ * (2 * math.pi / 2.5)) * math.rad(3)

        if emoteTimer_ >= CONFIG.emoteHoldDur then
            emoteState_ = "disappear"
            emoteTimer_ = 0
        end

    elseif emoteState_ == "disappear" then
        emoteTimer_ = emoteTimer_ + dt
        local t = math.min(1.0, emoteTimer_ / CONFIG.emoteDisappearDur)
        local eased = easeInBack(t)

        emoteScale_ = lerp(1.0, 0.3, eased)
        emoteAlpha_ = lerp(1.0, 0, t)
        emoteOffsetY_ = lerp(0, -15, t)  -- 轻微向上飘走
        emoteRotation_ = lerp(0, math.rad(-10), t)

        if t >= 1.0 then
            emoteState_ = "idle"
            emoteTimer_ = 0
            emoteScale_ = 0
            emoteAlpha_ = 0
        end
    end
end

--- 计算立绘显示尺寸 (基于当前屏幕)
---@param sw number 逻辑屏幕宽度
---@param sh number 逻辑屏幕高度
---@return number charDisplayW 立绘显示宽度
---@return number charDisplayH 立绘显示高度
local function CalcCharDisplaySize(sw, sh)
    if charImgW_ <= 0 or charImgH_ <= 0 then return 0, 0 end
    local h = sh * CONFIG.charHeightRatio
    local w = h * (charImgW_ / charImgH_)
    return w, h
end

--- 绘制表情弹出
---@param vg userdata
---@param scale number DPR 缩放
---@param sw number 逻辑屏幕宽度
---@param sh number 逻辑屏幕高度
local function DrawEmote(vg, scale, sw, sh)
    if emoteState_ == "idle" then return end
    if emoteIndex_ < 1 or emoteIndex_ > #emoteImgs_ then return end

    local imgHandle = emoteImgs_[emoteIndex_]
    if imgHandle <= 0 then return end

    -- 表情大小: 按屏幕高度比例
    local emoteSize = sh * CONFIG.emoteSizeRatio

    -- 表情位置: 跟随立绘右侧偏上
    local charDW, charDH = CalcCharDisplaySize(sw, sh)
    local charRightX = charDW * 0.75   -- 立绘中右部 (考虑人物站姿偏左)
    local emoteX = charRightX + emoteSize * 0.2  -- 立绘右侧 + 小间距
    local emoteY = sh * 0.22           -- 立绘上半部分

    -- 应用偏移
    emoteX = emoteX + emoteOffsetX_
    emoteY = emoteY + emoteOffsetY_

    -- 物理像素坐标
    local px = emoteX * scale
    local py = emoteY * scale
    local pSize = emoteSize * scale

    -- 获取表情图片实际尺寸，保持宽高比
    local iw = emoteImgW_[emoteIndex_] or 1
    local ih = emoteImgH_[emoteIndex_] or 1
    local aspect = iw / ih
    local drawW = pSize * aspect
    local drawH = pSize

    -- 变换: 平移到中心 → 缩放 → 旋转
    nvgSave(vg)
    nvgTranslate(vg, px, py)
    nvgScale(vg, emoteScale_, emoteScale_)
    nvgRotate(vg, emoteRotation_)

    -- 绘制
    local halfW = drawW / 2
    local halfH = drawH / 2
    local imgPaint = nvgImagePattern(vg, -halfW, -halfH, drawW, drawH, 0, imgHandle, emoteAlpha_)
    nvgBeginPath(vg)
    nvgRoundedRect(vg, -halfW, -halfH, drawW, drawH, 8 * scale)
    nvgFillPaint(vg, imgPaint)
    nvgFill(vg)

    nvgRestore(vg)
end

-- ============================================================================
-- 密度波动系统
-- ============================================================================

--- 更新密度 (弹琴联动 + 随机波动)
local function UpdateIntensity(dt, isPlaying)
    if isPlaying then
        -- 弹琴时: 目标密度随机波动
        retargetTimer_ = retargetTimer_ - dt
        if retargetTimer_ <= 0 then
            -- 重选目标密度 (允许偶尔低于基线)
            local range = CONFIG.intensityPlayingRange
            targetIntensity_ = randRange(range[1], range[2])
            -- 偶尔来一次低谷 (15% 概率)
            if math.random() < 0.15 then
                targetIntensity_ = randRange(0.05, CONFIG.snowBaseIntensity)
            end
            retargetTimer_ = randRange(
                CONFIG.intensityRetargetInterval[1],
                CONFIG.intensityRetargetInterval[2]
            )
        end
        -- 平滑趋近目标
        intensity_ = lerp(intensity_, targetIntensity_, CONFIG.intensityLerpSpeed * dt)
    else
        -- 停弹: 缓慢回归基线
        targetIntensity_ = CONFIG.snowBaseIntensity
        intensity_ = lerp(intensity_, targetIntensity_, CONFIG.intensityDecaySpeed * dt)
    end

    -- 钳制范围
    intensity_ = math.max(0.0, math.min(1.0, intensity_))
end

-- ============================================================================
-- 背景上下文渲染回调
-- ============================================================================

--- NanoVGRender 回调: 绘制背景层所有内容
function HandleBgNanoVGRender(eventType, eventData)
    if not bgCtx_ then return end

    local physW = graphics:GetWidth()
    local physH = graphics:GetHeight()
    local dpr = graphics:GetDPR()
    local sw = physW / dpr   -- 当前逻辑宽度
    local sh = physH / dpr   -- 当前逻辑高度

    nvgBeginFrame(bgCtx_, physW, physH, 1.0)

    -- 1. 背景图 (cover 模式: 等比缩放裁切, 不拉伸变形)
    if bgImg_ > 0 then
        local iw, ih = bgImgW_, bgImgH_
        if iw > 0 and ih > 0 then
            local screenAspect = physW / physH
            local imgAspect = iw / ih
            local drawW, drawH, drawX, drawY
            if screenAspect > imgAspect then
                -- 屏幕更宽: 图片宽度铺满, 高度裁切
                drawW = physW
                drawH = physW / imgAspect
                drawX = 0
                drawY = (physH - drawH) / 2
            else
                -- 屏幕更高: 图片高度铺满, 宽度裁切
                drawH = physH
                drawW = physH * imgAspect
                drawX = (physW - drawW) / 2
                drawY = 0
            end
            local imgPaint = nvgImagePattern(bgCtx_, drawX, drawY, drawW, drawH, 0, bgImg_, 1.0)
            nvgBeginPath(bgCtx_)
            nvgRect(bgCtx_, 0, 0, physW, physH)
            nvgFillPaint(bgCtx_, imgPaint)
            nvgFill(bgCtx_)
        else
            -- 尺寸未知, 回退 stretch
            local imgPaint = nvgImagePattern(bgCtx_, 0, 0, physW, physH, 0, bgImg_, 1.0)
            nvgBeginPath(bgCtx_)
            nvgRect(bgCtx_, 0, 0, physW, physH)
            nvgFillPaint(bgCtx_, imgPaint)
            nvgFill(bgCtx_)
        end
    else
        -- 回退: 纯深蓝色背景
        nvgBeginPath(bgCtx_)
        nvgRect(bgCtx_, 0, 0, physW, physH)
        nvgFillColor(bgCtx_, nvgRGBA(25, 30, 45, 255))
        nvgFill(bgCtx_)
    end

    -- 2. 底层雪花 (立绘后面, 30%)
    DrawSnowflakes(bgCtx_, 0, dpr)

    -- 3. 嗒啦啦立绘 (左侧, 微动呼吸)
    local charDW, charDH = CalcCharDisplaySize(sw, sh)
    if charImg_ > 0 and charDW > 0 then
        local breathOffset = math.sin(totalTime_ * (2 * math.pi / CONFIG.charBreathPeriod)) * CONFIG.charBreathAmp
        local cx = 0  -- 左边缘对齐
        local cy = (sh - charDH) + breathOffset  -- 底部对齐 + 呼吸
        local px = cx * dpr
        local py = cy * dpr
        local pw = charDW * dpr
        local ph = charDH * dpr

        local charPaint = nvgImagePattern(bgCtx_, px, py, pw, ph, 0, charImg_, 0.9)
        nvgBeginPath(bgCtx_)
        nvgRect(bgCtx_, px, py, pw, ph)
        nvgFillPaint(bgCtx_, charPaint)
        nvgFill(bgCtx_)
    end

    -- 4. 中层雪花 (立绘前面, 65%)
    DrawSnowflakes(bgCtx_, 1, dpr)

    -- 5. 表情弹出
    DrawEmote(bgCtx_, dpr, sw, sh)

    -- 6. 十周年 logo (顶部居中, 带抖动)
    if logoImg_ > 0 then
        local logoDisplaySize = sh * CONFIG.logoSizeRatio
        local logoAspect = (logoImgW_ > 0 and logoImgH_ > 0) and (logoImgW_ / logoImgH_) or 1
        local lw = logoDisplaySize * logoAspect
        local lh = logoDisplaySize
        local lx = (sw - lw) / 2 + logoShakeOffsetX_
        local ly = sh * CONFIG.logoYRatio + logoShakeOffsetY_

        local px = lx * dpr
        local py = ly * dpr
        local pw = lw * dpr
        local ph = lh * dpr

        nvgSave(bgCtx_)
        -- 绕中心旋转 (抖动)
        if math.abs(logoShakeRotation_) > 0.001 then
            local cx = px + pw / 2
            local cy = py + ph / 2
            nvgTranslate(bgCtx_, cx, cy)
            nvgRotate(bgCtx_, logoShakeRotation_)
            nvgTranslate(bgCtx_, -cx, -cy)
        end

        local logoPaint = nvgImagePattern(bgCtx_, px, py, pw, ph, 0, logoImg_, 0.95)
        nvgBeginPath(bgCtx_)
        nvgRoundedRect(bgCtx_, px, py, pw, ph, 6 * dpr)
        nvgFillPaint(bgCtx_, logoPaint)
        nvgFill(bgCtx_)
        nvgRestore(bgCtx_)
    end

    nvgEndFrame(bgCtx_)
end

-- ============================================================================
-- 公开接口
-- ============================================================================

--- 初始化雪夜主题
---@param decorCtx userdata 装饰层 NanoVG 上下文 (用于顶层雪花)
---@param sw number 屏幕宽度 (逻辑像素)
---@param sh number 屏幕高度 (逻辑像素)
function M.Init(decorCtx, sw, sh)
    decorCtx_ = decorCtx
    initScreenW_ = sw
    initScreenH_ = sh

    -- 创建背景 NanoVG 上下文 (renderOrder=100, 在 UI 之下)
    bgCtx_ = nvgCreate(1)
    if not bgCtx_ then
        print("[SnowTheme] ERROR: 无法创建背景 NanoVG 上下文")
        return
    end
    nvgSetRenderOrder(bgCtx_, 100)

    -- 加载图片
    bgImg_ = nvgCreateImage(bgCtx_, CONFIG.bgImage, 0)
    if bgImg_ > 0 then
        bgImgW_, bgImgH_ = nvgImageSize(bgCtx_, bgImg_)
        print("[SnowTheme] 背景图加载成功: " .. bgImgW_ .. "x" .. bgImgH_ .. " " .. CONFIG.bgImage)
    else
        print("[SnowTheme] WARN: 背景图加载失败: " .. CONFIG.bgImage)
    end

    charImg_ = nvgCreateImage(bgCtx_, CONFIG.charImage, 0)
    if charImg_ > 0 then
        charImgW_, charImgH_ = nvgImageSize(bgCtx_, charImg_)
        print("[SnowTheme] 立绘加载成功: " .. charImgW_ .. "x" .. charImgH_)
    else
        print("[SnowTheme] WARN: 立绘加载失败: " .. CONFIG.charImage)
    end

    logoImg_ = nvgCreateImage(bgCtx_, CONFIG.logoImage, 0)
    if logoImg_ > 0 then
        logoImgW_, logoImgH_ = nvgImageSize(bgCtx_, logoImg_)
        print("[SnowTheme] Logo 加载成功: " .. logoImgW_ .. "x" .. logoImgH_)
    else
        print("[SnowTheme] WARN: Logo 加载失败: " .. CONFIG.logoImage)
    end

    for i, path in ipairs(CONFIG.emoteImages) do
        emoteImgs_[i] = nvgCreateImage(bgCtx_, path, 0)
        if emoteImgs_[i] > 0 then
            emoteImgW_[i], emoteImgH_[i] = nvgImageSize(bgCtx_, emoteImgs_[i])
            print("[SnowTheme] 表情" .. i .. "加载成功: " .. emoteImgW_[i] .. "x" .. emoteImgH_[i])
        else
            print("[SnowTheme] WARN: 表情" .. i .. "加载失败: " .. path)
        end
    end

    -- 初始化雪花 (随机散布在屏幕上)
    for i = 1, CONFIG.snowBaseCount do
        local roll = math.random()
        local layer
        if roll < CONFIG.layerBottom then
            layer = 0
        elseif roll < CONFIG.layerBottom + CONFIG.layerMiddle then
            layer = 1
        else
            layer = 2
        end
        snowflakes_[#snowflakes_ + 1] = CreateSnowflake(layer, initScreenW_, initScreenH_, false)
    end

    -- 初始化表情触发计时
    ResetEmoteTrigger(true)

    -- 订阅背景渲染事件
    SubscribeToEvent(bgCtx_, "NanoVGRender", "HandleBgNanoVGRender")

    print("[SnowTheme] 初始化完成: " .. #snowflakes_ .. " 片雪花")
end

--- 通知有音符被弹奏
function M.OnNotePressed()
    lastNoteTime_ = totalTime_
end

--- 每帧更新 (由 main.lua HandleUpdate 调用)
---@param dt number 帧间隔
---@param paused boolean 是否暂停 (设置面板打开)
function M.Update(dt, paused)
    if not bgCtx_ then return end
    if paused then return end  -- 设置时停: 跳过所有更新

    totalTime_ = totalTime_ + dt

    -- 判断是否在弹琴
    local isPlaying = (totalTime_ - lastNoteTime_) < CONFIG.playingThreshold

    -- 更新弹琴持续时长
    if isPlaying then
        playingDuration_ = playingDuration_ + dt
    else
        -- 停弹: 不重置 playingDuration_, 让它保持 (下次弹琴继续累加)
        -- 但如果长时间不弹, 重置
        if (totalTime_ - lastNoteTime_) > 10 then
            playingDuration_ = 0
        end
    end

    -- 更新密度
    UpdateIntensity(dt, isPlaying)

    -- 调整雪花数量
    AdjustSnowflakeCount()

    -- 更新雪花位置
    UpdateSnowflakes(dt)

    -- 更新表情
    UpdateEmote(dt)

    -- 更新 logo 抖动
    UpdateLogoShake(dt)
end

--- 在装饰上下文中绘制顶层雪花 (由 main.lua HandleNanoVGRender 调用)
--- 注意: 此函数在 nvgBeginFrame 和 nvgEndFrame 之间调用, 不需要自己管帧
---@param vg userdata 装饰层 NanoVG 上下文
---@param physW number 物理宽度
---@param physH number 物理高度
function M.RenderTopSnow(vg, physW, physH)
    if not vg then return end
    local dpr = graphics:GetDPR()
    DrawSnowflakes(vg, 2, dpr)
end

--- 清理资源
function M.Shutdown()
    if bgCtx_ then
        if bgImg_ > 0 then nvgDeleteImage(bgCtx_, bgImg_) end
        if charImg_ > 0 then nvgDeleteImage(bgCtx_, charImg_) end
        if logoImg_ > 0 then nvgDeleteImage(bgCtx_, logoImg_) end
        for _, h in ipairs(emoteImgs_) do
            if h > 0 then nvgDeleteImage(bgCtx_, h) end
        end
        nvgDelete(bgCtx_)
        bgCtx_ = nil
    end
    snowflakes_ = {}
    print("[SnowTheme] 已清理")
end

return M
