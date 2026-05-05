-- ============================================================================
-- prologue_video.lua -- 序幕播放系统 (v5: 视频 + 图片幻灯片双模式)
-- 职责：在序章(chapter.id==0)中，用全屏视觉 + 对话框 取代静态 ADV
--
-- v5: 新增移动端图片幻灯片模式
--   ● 桌面端：视频模式（不变）
--   ● 移动端：图片幻灯片模式（首帧→尾帧 交叉淡入淡出）
--   ● 对话打字机、长按跳过等逻辑完全复用
--
-- 设计:
--   ● 两段都是【自动推进】(计时驱动), 不能点击推进
--   ● 0.16s/字逐字显示, 打完+阅读停顿后自动下一行
--   ● A段最后一行打完后暂停, 等点击 → 3x3
--   ● 长按2s跳过: A段→跳到最后一行(暂停), B段→直接章节结尾
--   ● 视频/图片时长精确匹配对话组时长 (误差<1s)
--
--   Segment A = storyBefore (9行) → 全自动, L9暂停等点击
--     → 点击L9 → 网格转场 → 3x3
--   Segment B = storyAfter (17行) → 全自动
--     → 播完 → 网格转场 → 章节结尾
--
-- 时序计算:
--   每行时长 = 字数 × 0.16s + 0.60s阅读停顿
--   空行 = 1.50s (场景切换)
--   A段: 49.7s (5段视频: 8+13+13+12+4 = 50s, 误差0.6%)
--   B段: 70.8s (6段视频: 13+11+12+14+12+8 = 70s, 误差1.1%)
-- ============================================================================

local UI = require("urhox-libs/UI")
local Video = require("urhox-libs/Video")
local VideoResolver = require("video_url_resolver")

local PrologueVideo = {}

-- ============================================================================
-- 常量
-- ============================================================================

local CHAR_SPEED = 0.16           -- 固定打字速度 (秒/字)
local READ_PAUSE = 0.60           -- 一行打完后的阅读停顿 (秒)
local EMPTY_LINE_PAUSE = 1.50     -- 空行 (场景切换) 停顿 (秒)
local LONG_PRESS_DURATION = 2.0   -- 长按跳过所需时间 (秒)

-- ============================================================================
-- 视频片段配置 (首尾帧衔接, 时长精确匹配对话组)
--
-- A段 5段: 对话49.7s → 视频50s
--   A-1: L1+L2       =  7.9s → 8s   [教室+安静的脑子]
--   A-2: L3+L4       = 13.2s → 13s  [焦灼铁锈味+感受他人情绪]
--   A-3: L5+L6       = 13.4s → 13s  [等教室散场+调色盘]
--   A-4: L7+L8       = 11.6s → 12s  [班主任发纸+舒尔特说明]
--   A-5: L9           =  3.6s → 4s   [同桌催促, 最后暂停]
--
-- B段 6段: 对话70.8s → 视频70s
--   B-1: L1-L4       = 13.3s → 13s  [盯格子, 安静了, 情绪灭了]
--   B-2: L5-L7       = 10.8s → 11s  [剩数字, 放笔, 发生了什么]
--   B-3: L8-L10      = 11.8s → 12s  [空行过渡, 考心理学硕士]
--   B-4: L11-L13     = 14.4s → 14s  [发现更多, 毛线/灯, 方格碎]
--   B-5: L14-L15     = 12.1s → 12s  [租房方格屋, 棋牌室]
--   B-6: L16-L17     =  8.4s → 8s   [三个月四个人, 房租到期]
-- ============================================================================

local CLIPS_A = {
    { path = "video/prologue_a1.mp4", startLine = 1, endLine = 2, duration = 8,
      firstFrame = "image/prologue_frames/a1_first.jpg", lastFrame = "image/prologue_frames/a1_last.jpg" },
    { path = "video/prologue_a2.mp4", startLine = 3, endLine = 4, duration = 13,
      firstFrame = "image/prologue_frames/a2_first.jpg", lastFrame = "image/prologue_frames/a2_last.jpg" },
    { path = "video/prologue_a3.mp4", startLine = 5, endLine = 6, duration = 13,
      firstFrame = "image/prologue_frames/a3_first.jpg", lastFrame = "image/prologue_frames/a3_last.jpg" },
    { path = "video/prologue_a4.mp4", startLine = 7, endLine = 8, duration = 12,
      firstFrame = "image/prologue_frames/a4_first.jpg", lastFrame = "image/prologue_frames/a4_last.jpg" },
    { path = "video/prologue_a5.mp4", startLine = 9, endLine = 9, duration = 4,
      firstFrame = "image/prologue_frames/a5_first.jpg", lastFrame = "image/prologue_frames/a5_last.jpg" },
}
local CLIPS_B = {
    { path = "video/prologue_b1.mp4", startLine = 1,  endLine = 4, duration = 13,
      firstFrame = "image/prologue_frames/b1_first.jpg", lastFrame = "image/prologue_frames/b1_last.jpg" },
    { path = "video/prologue_b2.mp4", startLine = 5,  endLine = 7, duration = 11,
      firstFrame = "image/prologue_frames/b2_first.jpg", lastFrame = "image/prologue_frames/b2_last.jpg" },
    { path = "video/prologue_b3.mp4", startLine = 8,  endLine = 10, duration = 12,
      firstFrame = "image/prologue_frames/b3_first.jpg", lastFrame = "image/prologue_frames/b3_last.jpg" },
    { path = "video/prologue_b4.mp4", startLine = 11, endLine = 13, duration = 14,
      firstFrame = "image/prologue_frames/b4_first.jpg", lastFrame = "image/prologue_frames/b4_last.jpg" },
    { path = "video/prologue_b5.mp4", startLine = 14, endLine = 15, duration = 12,
      firstFrame = "image/prologue_frames/b5_first.jpg", lastFrame = "image/prologue_frames/b5_last.jpg" },
    { path = "video/prologue_b6.mp4", startLine = 16, endLine = 17, duration = 8,
      firstFrame = "image/prologue_frames/b6_first.jpg", lastFrame = "image/prologue_frames/b6_last.jpg" },
}

-- ============================================================================
-- 模块内部状态
-- ============================================================================

local active_ = false
local segment_ = nil            -- "A" | "B"
local uiRoot_ = nil             -- 本模块的 UI 根节点
local videoWidget_ = nil        -- Video.VideoPlayer widget (视频模式)
local slideshowMode_ = false    -- 幻灯片模式标志 (移动端)

-- 幻灯片模式状态
local slidePanel_ = nil         -- 前景图层 Panel (显示当前帧)
local slideBgPanel_ = nil       -- 背景图层 Panel (显示上一帧，用于交叉淡入)
local slideClipTimer_ = 0       -- 当前 clip 内已过时间
local slideClipDuration_ = 0    -- 当前 clip 总时长
local SLIDE_CROSSFADE = 0.8     -- 切换 clip 时交叉淡入淡出持续时间(秒)
local slideCrossfading_ = false -- 是否正在交叉淡入
local slideCrossfadeTimer_ = 0  -- 交叉淡入计时器

-- 视频分段
local clips_ = {}               -- 当前 segment 的视频配置列表
local clipIndex_ = 1            -- 当前播放到第几个 clip

-- 预加载 (双播放器: 消除切换黑屏)
local preloadPlayer_ = nil      -- C++ VideoPlayer 实例, 用于后台 AsyncLoad 下一段
local preloadedClipIdx_ = 0     -- 已预加载完成的 clip 索引 (0=无)
local preloadingClipIdx_ = 0    -- 正在预加载中的 clip 索引 (0=无)

-- 视频加载超时检测
local VIDEO_LOAD_TIMEOUT = 3.0  -- 第一个 clip 3秒内必须 ready, 否则 fallback
local videoLoadTimer_ = -1      -- >=0 表示正在计时, <0 表示已停止

-- 对话
local dialogLines_ = {}         -- 当前 segment 的对话文本

-- 打字机
local currentLine_ = 1
local typewriterChar_ = 0
local typewriterTimer_ = 0
local typewriterComplete_ = false
local lineTimer_ = 0            -- 当前行已过的时间

-- A段最后一行暂停
local pausedAtLastLine_ = false  -- A段最后一行: 暂停等点击进3x3

-- 长按跳过
local longPressTimer_ = 0
local longPressActive_ = false

-- 回调
local callbacks_ = {}

-- 章节信息
local chapterCharacter_ = "白方亭"
local chapterColors_ = { primary = { 180, 165, 140, 255 } }

-- ============================================================================
-- UI 构建
-- ============================================================================

--- 判断说话人
local function getLineSpeaker(line)
    if not line or line == "" then return "独白" end
    local firstChar = ""
    for _, c in utf8.codes(line) do
        firstChar = utf8.char(c)
        break
    end
    if firstChar == "\u{300c}" then  -- 「
        return chapterCharacter_
    end
    return "独白"
end

--- 计算单行的打字时长(不含阅读停顿)
---@param line string
---@return number
local function calcTypeTime(line)
    if not line or line == "" then return 0 end
    local charCount = utf8.len(line) or #line
    return charCount * CHAR_SPEED
end

--- 计算单行的完整时长(含阅读停顿)
---@param line string
---@return number
local function calcLineDuration(line)
    if not line or line == "" then return EMPTY_LINE_PAUSE end
    return calcTypeTime(line) + READ_PAUSE
end

--- 查找当前行应该使用哪个视频片段
---@param lineIndex number
---@return number clipIdx 应该播放的clip索引(1-based)
local function findClipForLine(lineIndex)
    for i, clip in ipairs(clips_) do
        if lineIndex >= clip.startLine and lineIndex <= clip.endLine then
            return i
        end
    end
    return #clips_  -- fallback: 最后一个
end

--- 创建序幕视频播放 UI
local function buildUI(firstClipPath)
    -- 底部对话框
    local dialogBox = UI.Panel {
        position = "absolute",
        bottom = 0,
        left = 0,
        right = 0,
        zIndex = 10,
        padding = { 16, 20, 24, 20 },
        children = {
            UI.Panel {
                id = "pvSpeakerTag",
                backgroundColor = { 80, 75, 70, 200 },
                borderRadius = 6,
                paddingHorizontal = 14,
                paddingVertical = 4,
                alignSelf = "flex-start",
                marginBottom = 6,
                children = {
                    UI.Label {
                        id = "pvSpeakerLabel",
                        text = "独白",
                        fontSize = 13,
                        fontWeight = "bold",
                        fontColor = { 255, 255, 255, 255 },
                    },
                },
            },
            UI.Panel {
                id = "pvStoryBox",
                width = "100%",
                minHeight = 90,
                padding = { 16, 18 },
                backgroundColor = { 35, 32, 28, 220 },
                borderRadius = 18,
                boxShadow = {
                    { x = 0, y = -2, blur = 16, spread = 0, color = { 0, 0, 0, 30 } },
                },
                children = {
                    UI.Label {
                        id = "pvStoryLabel",
                        text = "",
                        fontSize = 15,
                        fontColor = { 240, 235, 225, 255 },
                        whiteSpace = "normal",
                        lineHeight = 1.8,
                    },
                },
            },
            UI.Label {
                id = "pvHint",
                text = "",
                fontSize = 11,
                fontColor = { 180, 180, 180, 180 },
                textAlign = "right",
                marginTop = 6,
            },
        },
    }

    -- 长按跳过进度条
    local skipBar = UI.Panel {
        id = "pvSkipBar",
        position = "absolute",
        bottom = 4,
        left = "20%",
        right = "20%",
        height = 3,
        borderRadius = 2,
        backgroundColor = { 255, 255, 255, 40 },
        zIndex = 20,
        children = {
            UI.Panel {
                id = "pvSkipFill",
                width = "0%",
                height = "100%",
                borderRadius = 2,
                backgroundColor = { 255, 255, 255, 180 },
            },
        },
    }

    -- 长按提示文字
    local skipHint = UI.Label {
        id = "pvSkipHint",
        position = "absolute",
        bottom = 12,
        width = "100%",
        textAlign = "center",
        text = "",
        fontSize = 12,
        fontColor = { 255, 255, 255, 0 },
        zIndex = 20,
    }

    -- 渐变遮罩(底部)
    local gradientOverlay = UI.Panel {
        position = "absolute",
        left = 0, right = 0, bottom = 0,
        height = "50%",
        zIndex = 5,
        backgroundGradient = {
            type = "linear", direction = "to-bottom",
            from = { 0, 0, 0, 0 },
            to   = { 0, 0, 0, 160 },
        },
    }

    -- 触摸/鼠标交互层 (全屏, 仅拦截触摸用于长按检测)
    local touchLayer = UI.Panel {
        id = "pvTouchLayer",
        position = "absolute",
        top = 0, left = 0, right = 0, bottom = 0,
        zIndex = 15,
        backgroundColor = { 0, 0, 0, 0 },
        onClick = function()
            PrologueVideo.HandleClick()
        end,
    }

    -- 主体布局：视频模式 or 幻灯片模式
    if not slideshowMode_ and Video.isSupported then
        -- 视频模式 (桌面端)
        videoWidget_ = Video.VideoPlayer {
            id = "pvVideo",
            src = VideoResolver.resolve(firstClipPath),
            width = "100%",
            height = "100%",
            textureWidth = 1080,
            textureHeight = 1920,
            autoPlay = true,
            loop = false,
            muted = true,
            objectFit = "cover",
            backgroundColor = { 20, 18, 16, 255 },
            pointerEvents = "none",

            onReady = function(self)
                -- 视频首次就绪，停止超时计时
                if videoLoadTimer_ >= 0 then
                    videoLoadTimer_ = -1
                    print("[PrologueVideo] Video ready, load timeout cancelled")
                end
            end,

            onEnded = function(self)
                PrologueVideo.OnClipEnded()
            end,

            -- 叠加 UI 层
            gradientOverlay,
            touchLayer,
            dialogBox,
            skipBar,
            skipHint,
        }
        videoWidget_.OnPointerUp = function(self, event) end
        -- 手机端 GetVideoWidth/Height 返回 0 的 workaround
        if PatchVideoSizeForMobile then PatchVideoSizeForMobile(videoWidget_) end
        uiRoot_ = videoWidget_
    else
        -- 幻灯片模式 (移动端 or 无视频支持)
        local firstClip = clips_[1]
        local firstImage = firstClip and firstClip.firstFrame or nil

        -- 背景图层 (交叉淡入时显示旧图)
        slideBgPanel_ = UI.Panel {
            id = "pvSlideBg",
            position = "absolute",
            top = 0, left = 0, right = 0, bottom = 0,
            backgroundColor = { 20, 18, 16, 255 },
            backgroundImage = firstImage,
            backgroundFit = "cover",
        }

        -- 前景图层 (当前显示的图片)
        slidePanel_ = UI.Panel {
            id = "pvSlide",
            position = "absolute",
            top = 0, left = 0, right = 0, bottom = 0,
            backgroundColor = { 20, 18, 16, 0 },
            backgroundImage = firstImage,
            backgroundFit = "cover",
        }

        -- 初始化 clip 计时
        slideClipTimer_ = 0
        slideClipDuration_ = firstClip and firstClip.duration or 8

        uiRoot_ = UI.Panel {
            width = "100%", height = "100%",
            backgroundColor = { 20, 18, 16, 255 },
            slideBgPanel_,
            slidePanel_,
            gradientOverlay,
            touchLayer,
            dialogBox,
            skipBar,
            skipHint,
        }

        print(string.format("[PrologueVideo] Slideshow mode: first image=%s, duration=%ds",
            tostring(firstImage), slideClipDuration_))
    end

    UI.SetRoot(uiRoot_)
end

-- ============================================================================
-- UI 更新辅助
-- ============================================================================

local function updateSpeaker(line)
    if not uiRoot_ then return end
    local speaker = getLineSpeaker(line)
    local label = uiRoot_:FindById("pvSpeakerLabel")
    local tag = uiRoot_:FindById("pvSpeakerTag")
    if label then label:SetText(speaker) end
    if tag then
        if speaker == "独白" then
            tag:SetStyle({ backgroundColor = { 80, 75, 70, 200 } })
        else
            tag:SetStyle({ backgroundColor = chapterColors_.primary })
        end
    end
end

local function updateStoryText(text)
    if not uiRoot_ then return end
    local label = uiRoot_:FindById("pvStoryLabel")
    if label then label:SetText(text) end
end

local function updateHint(text)
    if not uiRoot_ then return end
    local hint = uiRoot_:FindById("pvHint")
    if hint then hint:SetText(text) end
end

local function updateSkipProgress(ratio)
    if not uiRoot_ then return end
    local fill = uiRoot_:FindById("pvSkipFill")
    if fill then
        local pct = math.floor(math.min(1, math.max(0, ratio)) * 100)
        fill:SetStyle({ width = pct .. "%" })
    end
    local hint = uiRoot_:FindById("pvSkipHint")
    if hint then
        if ratio > 0 then
            hint:SetText("长按跳过")
            hint:SetStyle({ fontColor = { 255, 255, 255, math.floor(math.min(1, ratio * 3) * 180) } })
        else
            hint:SetText("")
            hint:SetStyle({ fontColor = { 255, 255, 255, 0 } })
        end
    end
end

-- ============================================================================
-- 预加载系统
-- ============================================================================

--- 确保预加载播放器存在
local function ensurePreloadPlayer()
    if not preloadPlayer_ and VideoPlayer then
        preloadPlayer_ = VideoPlayer:new()
        preloadPlayer_:SetMuted(true)
        print("[PrologueVideo] Created preload player")
    end
end

--- 预加载下一个片段 (异步, 不阻塞当前播放)
---@param nextIdx number 要预加载的 clip 索引
local function preloadNextClip(nextIdx)
    if nextIdx < 1 or nextIdx > #clips_ then return end
    -- 已经预加载过或正在加载
    if nextIdx == preloadedClipIdx_ or nextIdx == preloadingClipIdx_ then return end

    ensurePreloadPlayer()
    if not preloadPlayer_ then return end

    local clip = clips_[nextIdx]
    preloadingClipIdx_ = nextIdx
    preloadedClipIdx_ = 0

    local resolvedPath = VideoResolver.resolve(clip.path)
    print(string.format("[PrologueVideo] AsyncLoad clip %d: %s → %s", nextIdx, clip.path, resolvedPath))
    preloadPlayer_:AsyncLoad(resolvedPath, 1080, 1920, function(result)
        if result == 0 then
            preloadedClipIdx_ = nextIdx
            preloadingClipIdx_ = 0
            -- 加载完成后立即播放+暂停, 让解码器预热首帧
            if preloadPlayer_ then
                preloadPlayer_:Play()
                preloadPlayer_:Pause()
            end
            print(string.format("[PrologueVideo] Preload complete + warmed: clip %d", nextIdx))
        else
            preloadingClipIdx_ = 0
            print(string.format("[PrologueVideo] Preload failed: clip %d, result=%d", nextIdx, result))
        end
    end)
end

--- 用预加载的播放器替换当前播放器 (零延迟切换)
---@param targetIdx number 目标 clip 索引
---@return boolean swapped 是否成功使用预加载
local function swapPreloadedPlayer(targetIdx)
    if not videoWidget_ or not videoWidget_.player_ then return false end
    if targetIdx ~= preloadedClipIdx_ or not preloadPlayer_ then return false end

    -- 停止旧播放器, 变成新的预加载器
    local oldPlayer = videoWidget_.player_
    oldPlayer:Stop()

    -- 把预加载好的播放器交给 widget
    videoWidget_.player_ = preloadPlayer_
    videoWidget_.nvgImageHandle_ = nil  -- 重置 NVG 纹理缓存, 让 Render 重建
    if PatchVideoSizeForMobile then PatchVideoSizeForMobile(videoWidget_) end

    -- 立即检查: 预加载器已经 ready 就直接标记, 避免闪 "Loading..."
    if preloadPlayer_:IsReady() then
        videoWidget_:SetState({ ready = true })
    else
        videoWidget_:SetState({ ready = false })
    end

    -- 旧播放器变成新的预加载器
    preloadPlayer_ = oldPlayer
    preloadPlayer_:SetMuted(true)
    preloadedClipIdx_ = 0
    preloadingClipIdx_ = 0

    print(string.format("[PrologueVideo] Swapped to preloaded player for clip %d (ready=%s)",
        targetIdx, tostring(videoWidget_.state.ready)))
    return true
end

-- ============================================================================
-- 视频切换
-- ============================================================================

--- 幻灯片模式: 切换到指定 clip 的图片
---@param targetIdx number clip 索引
local function switchSlideToClip(targetIdx)
    local clip = clips_[targetIdx]
    if not clip or not slidePanel_ then return end

    -- 将当前前景图设为背景（用于交叉淡入）
    if slideBgPanel_ then
        -- 背景层显示旧前景图（当前可见的帧），完全不透明
        local oldImage = slidePanel_.props.backgroundImage
        slideBgPanel_:SetStyle({ backgroundImage = oldImage, imageTint = { 255, 255, 255, 255 } })
    end

    -- 前景层切换到新 clip 的首帧，透明度从 0 开始渐入
    slidePanel_:SetStyle({
        backgroundImage = clip.firstFrame,
        imageTint = { 255, 255, 255, 0 },
    })

    -- 启动交叉淡入
    slideCrossfading_ = true
    slideCrossfadeTimer_ = 0

    -- 重置 clip 内计时
    slideClipTimer_ = 0
    slideClipDuration_ = clip.duration or 8

    print(string.format("[PrologueVideo] Slide switch to clip %d: %s → %s (%ds)",
        targetIdx, clip.firstFrame, clip.lastFrame, slideClipDuration_))
end

--- 幻灯片帧更新 (每帧调用)
---@param dt number
local function updateSlideshow(dt)
    if not slidePanel_ then return end

    local clip = clips_[clipIndex_]
    if not clip then return end

    -- 交叉淡入阶段: 新 clip 首帧从透明渐变到不透明
    if slideCrossfading_ then
        slideCrossfadeTimer_ = slideCrossfadeTimer_ + dt
        local ratio = math.min(1.0, slideCrossfadeTimer_ / SLIDE_CROSSFADE)
        local alpha = math.floor(ratio * 255)
        slidePanel_:SetStyle({ imageTint = { 255, 255, 255, alpha } })

        if ratio >= 1.0 then
            slideCrossfading_ = false
            -- 交叉淡入完成，背景层可以隐藏
            if slideBgPanel_ then
                slideBgPanel_:SetStyle({ imageTint = { 255, 255, 255, 0 } })
            end
        end
        return  -- 交叉淡入期间不做首→尾渐变
    end

    -- clip 内渐变: firstFrame → lastFrame
    slideClipTimer_ = slideClipTimer_ + dt
    local progress = math.min(1.0, slideClipTimer_ / slideClipDuration_)

    -- 当进度超过 20% 时开始从首帧渐变到尾帧
    -- 背景层显示首帧, 前景层显示尾帧(渐变透明度)
    if progress > 0.2 then
        local fadeProgress = (progress - 0.2) / 0.8  -- 0→1 映射到 20%→100%
        local alpha = math.floor(fadeProgress * 255)

        -- 背景层保持首帧
        slideBgPanel_:SetStyle({
            backgroundImage = clip.firstFrame,
            imageTint = { 255, 255, 255, 255 },
        })
        -- 前景层切换到尾帧并渐入
        slidePanel_:SetStyle({
            backgroundImage = clip.lastFrame,
            imageTint = { 255, 255, 255, alpha },
        })
    end
end

--- 切换到对应行号的视频/图片片段
local function switchClipForLine(lineIndex)
    local targetClip = findClipForLine(lineIndex)
    if targetClip ~= clipIndex_ and targetClip >= 1 and targetClip <= #clips_ then
        clipIndex_ = targetClip
        local clip = clips_[clipIndex_]
        print(string.format("[PrologueVideo] Switching to clip %d: %s (L%d-L%d)",
            clipIndex_, clip.path, clip.startLine, clip.endLine))

        if slideshowMode_ then
            -- 幻灯片模式: 切换图片
            switchSlideToClip(clipIndex_)
        elseif videoWidget_ then
            -- 视频模式: 切换视频
            -- 优先使用预加载的播放器 (零延迟)
            if swapPreloadedPlayer(clipIndex_) then
                videoWidget_.player_:Play()
            else
                -- 没有预加载, 回退到同步加载
                print("[PrologueVideo] No preload available, falling back to sync load")
                videoWidget_:SetSrc(VideoResolver.resolve(clip.path))
                videoWidget_:Play()
            end

            -- 立即开始预加载下一段
            preloadNextClip(clipIndex_ + 1)
        end
    end
end

-- ============================================================================
-- 行管理
-- ============================================================================

--- 开始显示指定行
local function startLine(lineIndex)
    currentLine_ = lineIndex
    typewriterChar_ = 0
    typewriterTimer_ = 0
    typewriterComplete_ = false
    lineTimer_ = 0

    local line = dialogLines_[currentLine_]
    if not line then return end

    -- 检查是否需要切换视频片段
    switchClipForLine(currentLine_)

    if line == "" then
        -- 空行: 场景切换停顿
        typewriterComplete_ = true
        updateStoryText("")
        updateHint("")
        print(string.format("[PrologueVideo] L%d: (empty line, pause %.1fs)", currentLine_, EMPTY_LINE_PAUSE))
    else
        updateSpeaker(line)
        updateStoryText("")
        updateHint("")

        local charCount = utf8.len(line) or #line
        print(string.format("[PrologueVideo] L%d: %d字 x%.2f = %.1fs + %.1f = %.1fs  [%s]",
            currentLine_, charCount, CHAR_SPEED,
            charCount * CHAR_SPEED, READ_PAUSE,
            calcLineDuration(line),
            string.sub(line, 1, 40)))
    end
end

-- ============================================================================
-- 公开 API
-- ============================================================================

--- 外部预加载的第一段视频播放器（免责声明期间加载好的）
local externalPreloadPlayer_ = nil

function PrologueVideo.Init()
    print("[PrologueVideo] Init v4 (full-auto time-sync, 0.16s/char)")
end

--- 设置外部预加载好的第一段视频播放器
---@param player userdata|nil C++ VideoPlayer 实例（已 AsyncLoad + Play + Pause 预热过）
function PrologueVideo.SetPreloadedFirstClip(player)
    externalPreloadPlayer_ = player
    if player then
        print("[PrologueVideo] 收到外部预加载播放器")
    end
end

function PrologueVideo.IsActive()
    return active_
end

function PrologueVideo.IsPausedAtLastLine()
    return pausedAtLastLine_
end

--- 启动 Segment A (storyBefore, 自动推进, L9暂停等点击)
---@param lines string[]
---@param chapter table
---@param cbs table
---@param forceSlideshow boolean|nil 强制使用幻灯片模式
function PrologueVideo.StartSegmentA(lines, chapter, cbs, forceSlideshow)
    print("[PrologueVideo] StartSegmentA (auto-advance, last-line pause), lines=" .. #lines)
    active_ = true
    segment_ = "A"
    clips_ = CLIPS_A
    clipIndex_ = 1
    dialogLines_ = lines
    callbacks_ = cbs or {}
    pausedAtLastLine_ = false
    longPressTimer_ = 0
    longPressActive_ = false
    slideshowMode_ = forceSlideshow or false

    chapterCharacter_ = chapter.character or "白方亭"
    chapterColors_ = chapter.colors or { primary = { 180, 165, 140, 255 } }

    -- 打印时间线
    local modeStr = slideshowMode_ and "slideshow" or "video"
    print("[PrologueVideo] Segment A Timeline (" .. modeStr .. ", L" .. #lines .. " pauses):")
    local totalEst = 0
    for i, line in ipairs(lines) do
        local dur = calcLineDuration(line)
        totalEst = totalEst + dur
        local charCount = line ~= "" and (utf8.len(line) or #line) or 0
        print(string.format("  L%d: %2d字 = %.1fs  累计%.1fs", i, charCount, dur, totalEst))
    end
    print(string.format("  总时长: %.1fs (L%d打完后暂停)", totalEst, #lines))

    buildUI(clips_[1].path)

    if slideshowMode_ then
        -- 幻灯片模式: 无需视频预加载
        videoLoadTimer_ = -1
        externalPreloadPlayer_ = nil
        print("[PrologueVideo] Slideshow mode active, no video preload needed")
    else
        -- 视频模式: 如果有外部预加载好的播放器（免责声明期间加载的），直接交换进去
        if externalPreloadPlayer_ and videoWidget_ and videoWidget_.player_ then
            local oldPlayer = videoWidget_.player_
            oldPlayer:Stop()
            externalPreloadPlayer_:SetMuted(true)
            videoWidget_.player_ = externalPreloadPlayer_
            videoWidget_.nvgImageHandle_ = nil
            if PatchVideoSizeForMobile then PatchVideoSizeForMobile(videoWidget_) end
            videoWidget_.player_:Play()
            videoWidget_:SetState({ ready = true })
            externalPreloadPlayer_ = nil
            videoLoadTimer_ = -1  -- 无需超时计时，已经就绪
            print("[PrologueVideo] 使用外部预加载播放器（零延迟）")
        else
            -- 没有外部预加载，走原有超时逻辑
            videoLoadTimer_ = 0
            externalPreloadPlayer_ = nil
        end

        -- 第1段开始播放后, 立即预加载第2段
        preloadNextClip(2)
    end

    startLine(1)
end

--- 启动 Segment B (storyAfter, 完全自动推进)
---@param lines string[]
---@param chapter table
---@param cbs table
---@param forceSlideshow boolean|nil 强制使用幻灯片模式
function PrologueVideo.StartSegmentB(lines, chapter, cbs, forceSlideshow)
    print("[PrologueVideo] StartSegmentB (full auto-advance), lines=" .. #lines)
    active_ = true
    segment_ = "B"
    clips_ = CLIPS_B
    clipIndex_ = 1
    dialogLines_ = lines
    callbacks_ = cbs or {}
    pausedAtLastLine_ = false
    longPressTimer_ = 0
    longPressActive_ = false
    slideshowMode_ = forceSlideshow or false

    chapterCharacter_ = chapter.character or "白方亭"
    chapterColors_ = chapter.colors or { primary = { 180, 165, 140, 255 } }

    -- 打印时间线
    local modeStr = slideshowMode_ and "slideshow" or "video"
    print("[PrologueVideo] Segment B Timeline (" .. modeStr .. "):")
    local totalEst = 0
    for i, line in ipairs(lines) do
        local dur = calcLineDuration(line)
        totalEst = totalEst + dur
        local charCount = line ~= "" and (utf8.len(line) or #line) or 0
        print(string.format("  L%d: %2d字 = %.1fs  累计%.1fs", i, charCount, dur, totalEst))
    end
    print(string.format("  总时长: %.1fs", totalEst))

    buildUI(clips_[1].path)
    startLine(1)

    if slideshowMode_ then
        -- 幻灯片模式: 无需视频预加载和超时检测
        videoLoadTimer_ = -1
        externalPreloadPlayer_ = nil
        print("[PrologueVideo] Slideshow mode active for segment B")
    else
        -- 视频模式: 如果有外部预加载好的B1播放器（方格玩法期间加载的），直接交换进去
        if externalPreloadPlayer_ and videoWidget_ and videoWidget_.player_ then
            local oldPlayer = videoWidget_.player_
            oldPlayer:Stop()
            externalPreloadPlayer_:SetMuted(true)
            videoWidget_.player_ = externalPreloadPlayer_
            videoWidget_.nvgImageHandle_ = nil
            if PatchVideoSizeForMobile then PatchVideoSizeForMobile(videoWidget_) end
            videoWidget_.player_:Play()
            videoWidget_:SetState({ ready = true })
            externalPreloadPlayer_ = nil
            videoLoadTimer_ = -1
            print("[PrologueVideo] B段使用外部预加载播放器（零延迟）")
        else
            videoLoadTimer_ = 0
            externalPreloadPlayer_ = nil
        end

        -- 第1段开始播放后, 立即预加载第2段
        preloadNextClip(2)
    end
end

--- 帧更新
function PrologueVideo.Update(dt)
    if not active_ then return end

    -- 视频模式: 加载超时检测 (幻灯片模式无需此逻辑)
    if not slideshowMode_ and videoLoadTimer_ >= 0 then
        videoLoadTimer_ = videoLoadTimer_ + dt
        if videoLoadTimer_ > VIDEO_LOAD_TIMEOUT then
            videoLoadTimer_ = -1
            print("[PrologueVideo] Video load timeout! Triggering fallback to ADV mode")
            PrologueVideo.Stop()
            if callbacks_.onVideoFailed then
                callbacks_.onVideoFailed()
            end
            return
        end
    end

    -- 视频模式: 驱动预加载播放器
    if not slideshowMode_ and preloadPlayer_ and (preloadingClipIdx_ > 0 or preloadedClipIdx_ > 0) then
        preloadPlayer_:Update()
    end

    -- 幻灯片模式: 更新图片渐变
    if slideshowMode_ and not pausedAtLastLine_ then
        updateSlideshow(dt)
    end

    -- A段最后一行暂停, 只检测长按
    if pausedAtLastLine_ then
        PrologueVideo.UpdateLongPress(dt)
        return
    end

    PrologueVideo.UpdateTypewriter(dt)
    PrologueVideo.UpdateLongPress(dt)
end

--- 打字机 + 自动推进 (A段B段统一逻辑)
function PrologueVideo.UpdateTypewriter(dt)
    local line = dialogLines_[currentLine_]
    if not line then return end

    lineTimer_ = lineTimer_ + dt

    -- 空行: 等停顿时间后自动推进
    if line == "" then
        if lineTimer_ >= EMPTY_LINE_PAUSE then
            PrologueVideo.AdvanceLine()
        end
        return
    end

    -- 打字中
    if not typewriterComplete_ then
        typewriterTimer_ = typewriterTimer_ + dt

        if typewriterTimer_ >= CHAR_SPEED then
            typewriterTimer_ = typewriterTimer_ - CHAR_SPEED
            typewriterChar_ = typewriterChar_ + 1

            local lineLen = utf8.len(line) or #line

            if typewriterChar_ >= lineLen then
                typewriterChar_ = lineLen
                typewriterComplete_ = true
                updateStoryText(line)
            else
                -- 截取到当前字符
                local sub = ""
                local count = 0
                for _, c in utf8.codes(line) do
                    count = count + 1
                    if count > typewriterChar_ then break end
                    sub = sub .. utf8.char(c)
                end
                updateStoryText(sub)
            end
        end
    end

    -- 打字完成后: 自动推进 (A段B段统一)
    if typewriterComplete_ then
        -- A段最后一行: 暂停等点击
        if segment_ == "A" and currentLine_ >= #dialogLines_ then
            if not pausedAtLastLine_ then
                pausedAtLastLine_ = true
                updateHint("点击继续")
                if videoWidget_ then
                    videoWidget_:Pause()
                end
                -- 序章最后一行：播放提示音效引导玩家点击
                if PlaySFX then PlaySFX("complete", 0.4) end
                print("[PrologueVideo] Segment A last line reached, paused for click")
                if callbacks_.onPausedAtLastLine then
                    callbacks_.onPausedAtLastLine()
                end
            end
            return  -- 不再自动推进
        end

        -- 其他行: 打字完成 + 阅读停顿后自动推进
        local targetEnd = calcTypeTime(line) + READ_PAUSE
        if lineTimer_ >= targetEnd then
            PrologueVideo.AdvanceLine()
        end
    end
end

--- 推进到下一行
function PrologueVideo.AdvanceLine()
    if currentLine_ >= #dialogLines_ then
        PrologueVideo.OnAllLinesComplete()
        return
    end

    currentLine_ = currentLine_ + 1
    startLine(currentLine_)
end

--- 所有对话行播完
function PrologueVideo.OnAllLinesComplete()
    print("[PrologueVideo] All lines complete for segment " .. (segment_ or "?"))

    if segment_ == "A" then
        -- A段: 理论上在 UpdateTypewriter 中已暂停, 这里做兜底
        if not pausedAtLastLine_ then
            pausedAtLastLine_ = true
            updateHint("点击继续")
            if videoWidget_ then videoWidget_:Pause() end
            if PlaySFX then PlaySFX("complete", 0.4) end
        end
    else
        -- B段: 完成
        PrologueVideo.Stop()
        if callbacks_.onSegmentComplete then
            callbacks_.onSegmentComplete()
        end
    end
end

--- 视频片段播放结束 (仅视频模式触发，幻灯片模式通过 switchClipForLine 切换)
function PrologueVideo.OnClipEnded()
    if not active_ or slideshowMode_ then return end

    -- 如果当前暂停在A段最后一行, 不自动切下一段
    if pausedAtLastLine_ then return end

    local nextIdx = clipIndex_ + 1
    if nextIdx <= #clips_ then
        clipIndex_ = nextIdx
        local clip = clips_[clipIndex_]
        print(string.format("[PrologueVideo] Auto-advancing to clip %d: %s", clipIndex_, clip.path))
        if videoWidget_ then
            -- 优先使用预加载的播放器
            if swapPreloadedPlayer(clipIndex_) then
                videoWidget_.player_:Play()
            else
                print("[PrologueVideo] No preload available, falling back to sync load")
                videoWidget_:SetSrc(VideoResolver.resolve(clip.path))
                videoWidget_:Play()
            end

            -- 预加载下一段
            preloadNextClip(clipIndex_ + 1)
        end
    else
        print("[PrologueVideo] All clips finished, dialog continues on last frame")
        -- 视频全部播完, 对话继续在最后一帧上显示
    end
end

--- 长按检测更新
function PrologueVideo.UpdateLongPress(dt)
    local isPressed = input:GetMouseButtonDown(MOUSEB_LEFT)

    if isPressed then
        longPressTimer_ = longPressTimer_ + dt
        local ratio = longPressTimer_ / LONG_PRESS_DURATION
        updateSkipProgress(ratio)

        if longPressTimer_ >= LONG_PRESS_DURATION and not longPressActive_ then
            longPressActive_ = true
            PrologueVideo.HandleSkip()
        end
    else
        if longPressTimer_ > 0 then
            longPressTimer_ = 0
            longPressActive_ = false
            updateSkipProgress(0)
        end
    end
end

--- 点击处理 (播放中点击无效, 只有A段暂停时可点击)
-- 点击防抖（手机 WebView 一次触摸触发 Touch + 模拟 Mouse，导致双击）
local CLICK_DEBOUNCE_SEC = 0.25
local lastPrologueClickTime_ = 0

function PrologueVideo.HandleClick()
    local now = time:GetElapsedTime()
    if (now - lastPrologueClickTime_) < CLICK_DEBOUNCE_SEC then return end
    lastPrologueClickTime_ = now

    -- A段最后一行暂停状态: 点击进入方格游戏（视频和幻灯片通用）
    if pausedAtLastLine_ and segment_ == "A" then
        print("[PrologueVideo] Click on paused last line -> enter 3x3")
        PrologueVideo.Stop()
        if callbacks_.onRequestGridToGame then
            callbacks_.onRequestGridToGame()
        end
        return
    end

    -- 幻灯片模式: 点击快进（完成打字机 → 下一句）
    if slideshowMode_ and not pausedAtLastLine_ then
        local line = dialogLines_[currentLine_]
        if not line then return end

        if not typewriterComplete_ then
            -- 打字机正在打字 → 立即显示完整文本
            typewriterComplete_ = true
            if line ~= "" then
                local lineLen = utf8.len(line) or #line
                typewriterChar_ = lineLen
                updateStoryText(line)
            end
            print(string.format("[PrologueVideo] Tap: complete typewriter L%d", currentLine_))
        else
            -- 打字已完成 → 立即推进到下一行
            print(string.format("[PrologueVideo] Tap: advance from L%d", currentLine_))
            PrologueVideo.AdvanceLine()
        end
        return
    end

    -- 视频模式: 其他时候点击无效 (只有长按可以跳过)
end

--- 执行跳过 (长按触发)
function PrologueVideo.HandleSkip()
    print("[PrologueVideo] Long-press skip triggered, segment=" .. (segment_ or "?"))

    if segment_ == "A" then
        -- A段: 跳到最后一行, 暂停等点击进3x3
        local lastLine = dialogLines_[#dialogLines_]
        currentLine_ = #dialogLines_
        typewriterComplete_ = true
        updateSpeaker(lastLine)
        updateStoryText(lastLine)
        updateHint("点击继续")
        pausedAtLastLine_ = true

        if videoWidget_ then
            videoWidget_:Pause()
        end

        updateSkipProgress(0)
        longPressTimer_ = 0
        longPressActive_ = false

        print("[PrologueVideo] Skipped to last line of A, waiting for click")
        if callbacks_.onPausedAtLastLine then
            callbacks_.onPausedAtLastLine()
        end
    else
        -- B段: 直接跳到章节结尾
        PrologueVideo.Stop()
        updateSkipProgress(0)
        if callbacks_.onRequestChapterEnd then
            callbacks_.onRequestChapterEnd()
        end
        print("[PrologueVideo] Skipped B, jumping to chapter end")
    end
end

--- 停止并清理
function PrologueVideo.Stop()
    print("[PrologueVideo] Stop")
    active_ = false
    segment_ = nil
    pausedAtLastLine_ = false
    videoLoadTimer_ = -1  -- 停止超时计时

    -- 清理预加载播放器 (视频模式)
    if preloadPlayer_ then
        preloadPlayer_:Stop()
        preloadPlayer_ = nil
    end
    preloadedClipIdx_ = 0
    preloadingClipIdx_ = 0

    if videoWidget_ then
        videoWidget_:Stop()
        videoWidget_ = nil
    end

    -- 清理幻灯片状态
    slidePanel_ = nil
    slideBgPanel_ = nil
    slideshowMode_ = false
    slideCrossfading_ = false

    uiRoot_ = nil
end

function PrologueVideo.Destroy()
    PrologueVideo.Stop()
end

return PrologueVideo
