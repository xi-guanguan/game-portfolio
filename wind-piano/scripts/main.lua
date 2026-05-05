-- ============================================================================
-- 风物之钢琴 — 21键钢琴演奏器
-- v0.7.1 — TapTap 十周年雪夜主题
--
-- 功能:
--   雪夜背景 + 嗒啦啦立绘(呼吸动画) + 表情弹出(弹琴联动) + 十周年Logo(抖动)
--   多层雪花动画(密度波动) + 罗盘玫瑰装饰 + 音符符文
--   设置面板(nvgScissor裁剪) + 双层存档(本地+云端)
-- ============================================================================

local UI = require("urhox-libs/UI")
local GenshinDecor = require("genshin_decor")
---@diagnostic disable-next-line: undefined-global
local cjson = cjson

-- ============================================================================
-- 1. 主题配色 (genshin-music HarmonicKey 风格, 深度美化)
-- ============================================================================

local THEME = {
    -- 主背景
    bg         = { 42, 48, 55, 255 },        -- 更深沉的深蓝灰
    -- 功能色
    primary    = { 73, 84, 102, 255 },        -- #495466
    accent     = { 99, 174, 167, 255 },       -- #63aea7 薄荷绿
    -- 琴键
    noteBg     = { 255, 249, 239, 255 },      -- #fff9ef 暖白
    noteText   = { 160, 155, 120, 255 },      -- 暖灰绿
    hkGold     = { 221, 176, 85, 200 },       -- #ddb055 金色边框
    hkPressed  = { 225, 203, 163, 255 },      -- #e1cba3 按下色
    -- 文字
    lightText  = { 234, 232, 230, 255 },      -- #eae8e6
    dimText    = { 160, 155, 148, 120 },
    -- 设置面板 (温暖奶白)
    menuBg     = { 245, 240, 232, 250 },      -- 奶白底色
    menuText   = { 65, 60, 52, 255 },         -- 深褐文字
    menuSub    = { 130, 125, 115, 200 },      -- 副标题灰
    menuDivider= { 215, 210, 200, 150 },      -- 分割线
    -- 侧边栏
    sidebarBg  = { 35, 40, 48, 235 },         -- 深色侧边栏
    sidebarIcon= { 190, 185, 178, 255 },
    -- 顶栏
    headerBg   = { 38, 44, 52, 200 },
    -- recRed 已移除（录制功能已删除）
    -- 滑块美化色
    sliderTrack  = { 210, 205, 198, 255 },    -- 浅暖灰轨道
    sliderFill   = { 99, 174, 167, 255 },     -- accent 填充
    sliderThumb  = { 255, 255, 255, 255 },    -- 白色滑块
    sliderThumbBorder = { 99, 174, 167, 255 },-- accent 边框
    -- 遮罩
    overlay    = { 0, 0, 0, 100 },
    -- 涟漪
    rippleBorder = { 99, 174, 167, 160 },
}

-- ============================================================================
-- 2. 音符与键盘配置
-- ============================================================================

local NOTE_NAMES_DO = { "do", "re", "mi", "fa", "so", "la", "ti" }
local NOTE_NAMES_C  = { "C",  "D",  "E",  "F",  "G",  "A",  "B"  }
local NOTE_NAMES_NUM= { "1",  "2",  "3",  "4",  "5",  "6",  "7"  }

local KB_ROWS = {
    { "Q", "W", "E", "R", "T", "Y", "U" },
    { "A", "S", "D", "F", "G", "H", "J" },
    { "Z", "X", "C", "V", "B", "N", "M" },
}

local OCTAVES = {
    { startIndex = 0,  kbRow = 1 },  -- 高音 C5-B5
    { startIndex = 7,  kbRow = 2 },  -- 中音 C4-B4
    { startIndex = 14, kbRow = 3 },  -- 低音 C3-B3
}

local KEY_MAP = {
    [KEY_Q] = 0,  [KEY_W] = 1,  [KEY_E] = 2,  [KEY_R] = 3,
    [KEY_T] = 4,  [KEY_Y] = 5,  [KEY_U] = 6,
    [KEY_A] = 7,  [KEY_S] = 8,  [KEY_D] = 9,  [KEY_F] = 10,
    [KEY_G] = 11, [KEY_H] = 12, [KEY_J] = 13,
    [KEY_Z] = 14, [KEY_X] = 15, [KEY_C] = 16, [KEY_V] = 17,
    [KEY_B] = 18, [KEY_N] = 19, [KEY_M] = 20,
}

-- ============================================================================
-- 3. 全局状态
-- ============================================================================

local uiRoot_ = nil
---@type Scene
local audioScene_ = nil
local sounds_ = {}            -- Sound[0..20]

-- 音频多声道池
local SOURCE_POOL_SIZE = 5
local sourcePools_ = {}

local keyWidgets_ = {}        -- 琴键 Panel 引用[0..20]
local noteLabels_ = {}        -- 音符名 Label 引用[0..20]
local kbLabels_ = {}          -- 键位提示 Label 引用[0..20]
local rippleWidgets_ = {}     -- 涟漪环 Panel 引用[0..20]

local keyPressed_ = {}        -- 长按过滤状态表
local pressedNotes_ = {}      -- 琴键按下状态 (NanoVG 装饰用)[noteIdx]=true
local pendingVisualFX_ = {}   -- 延迟一帧处理的视觉反馈队列 (A1优化)

-- 设置状态 (带默认值)
local showSettings_ = false
local settings_ = {
    keyboardSize  = 100,     -- 80-150%
    keyboardYPos  = 0,       -- -60 ~ 180
    volume        = 80,      -- 0-100
    noteDisplay   = 1,       -- 1=do re mi, 2=C D E, 3=1 2 3, 4=隐藏
    showKbHints   = true,    -- 显示键盘快捷键提示
    buttonGap     = 0,       -- 按钮水平间距 (0-30px, 额外间距)
    rowGap        = 0,       -- 行竖直间距 (0-50px, 额外间距)
}

-- 默认设置 (恢复默认用)
local DEFAULT_SETTINGS = {
    keyboardSize  = 100,
    keyboardYPos  = 0,
    volume        = 80,
    noteDisplay   = 1,
    showKbHints   = true,
    buttonGap     = 0,
    rowGap        = 0,
}

--- 统一的键盘区域底部间距计算 (唯一计算点, 三处引用)
function GetKeyboardPaddingBottom()
    return math.max(0, 10 + settings_.keyboardYPos)
end

-- 雪夜主题模块
local SnowTheme = require("snow_theme")

-- 屏幕尺寸与响应式参数
local screenW_ = 0
local screenH_ = 0
local keySize_ = 50
local baseGap_ = 6  -- 基础水平间距
local baseRowGap_ = 8  -- 基础竖直间距

-- 存档系统
local SAVE_KEY = "wind_piano_settings"
local SAVE_FILE = "wind_piano_settings.json"
local saveDebounceTimer_ = 0
local savePending_ = false
local cloudLoaded_ = false

-- NanoVG 上下文 (用于菱形装饰, 独立于 UI 库)
local nvgCtx_ = nil

-- ============================================================================
-- 4. 生命周期
-- ============================================================================

function Start()
    graphics.windowTitle = "风物之钢琴"

    -- 计算屏幕尺寸
    local dpr = graphics:GetDPR()
    screenW_ = graphics:GetWidth() / dpr
    screenH_ = graphics:GetHeight() / dpr

    -- 响应式按键大小: 8vw, 更适合手机触摸
    keySize_ = math.floor(screenW_ * 0.08)
    keySize_ = math.max(48, math.min(100, keySize_))

    -- 基础间距
    baseGap_ = math.max(6, math.floor(keySize_ * 0.14))
    baseRowGap_ = math.max(8, math.floor(keySize_ * 0.18))

    -- 完整分辨率链路日志 — 群友平板拉扁问题诊断用
    local physW = graphics:GetWidth()
    local physH = graphics:GetHeight()
    print("╔══════════ 分辨率诊断 ══════════")
    print("║ 物理分辨率: " .. physW .. "x" .. physH .. " (aspect=" .. string.format("%.3f", physW/physH) .. ")")
    print("║ DPR: " .. dpr)
    print("║ 逻辑分辨率: " .. string.format("%.1f", screenW_) .. "x" .. string.format("%.1f", screenH_) .. " (aspect=" .. string.format("%.3f", screenW_/screenH_) .. ")")
    print("║ keySize: " .. keySize_ .. "px (8vw, raw=" .. math.floor(screenW_ * 0.08) .. ")")
    print("║ UI.Scale: " .. (UI.GetScale and string.format("%.3f", UI.GetScale()) or "N/A"))
    print("╚═══════════════════════════════")

    -- 解锁帧率：降低输入延迟（默认可能锁 30/60fps，钢琴需要最快响应）
    engine.maxFps = 200
    print("[Init] maxFps=" .. engine.maxFps)

    InitUI()
    InitAudio()
    LoadSettings()
    CreateUI()
    InitNanoVG()
    SnowTheme.Init(nvgCtx_, screenW_, screenH_)

    SubscribeToEvent("Update", "HandleUpdate")
    SubscribeToEvent("KeyDown", "HandleKeyDown")
    SubscribeToEvent("KeyUp", "HandleKeyUp")

    print("=== 风物之钢琴 v0.7.1 — 十周年雪夜主题 ===")
    print("[Init] 罗盘玫瑰+音符符文+NanoVG标签(scale变换补偿)")
    print("[Init] 音频: " .. SOURCE_POOL_SIZE .. "声道轮询池")
end

function Stop()
    SnowTheme.Shutdown()
    if nvgCtx_ then
        nvgDelete(nvgCtx_)
        nvgCtx_ = nil
    end
    UI.Shutdown()
end

-- ============================================================================
-- 5. 初始化
-- ============================================================================

function InitUI()
    UI.Init({
        fonts = {
            { family = "sans", weights = {
                normal = "Fonts/MiSans-Regular.ttf",
            } }
        },
        scale = UI.Scale.DEFAULT,
        theme = {
            colors = {
                primary = THEME.accent,
                primaryHover = { 110, 185, 178, 255 },
                primaryPressed = { 80, 155, 148, 255 },
                surface = THEME.sliderTrack,
            },
        },
    })
end

function InitAudio()
    audioScene_ = Scene()
    local loaded = 0

    -- 使用原始采样 (Piano/) — WAV 格式，零解码开销，移动端延迟最低
    local audioDir = "Sounds/Piano/"
    print("[Audio] 使用 HarmonicKey 合成采样 (WAV)")

    for i = 0, 20 do
        local path = audioDir .. i .. ".wav"
        local sound = cache:GetResource("Sound", path)
        if sound then
            sounds_[i] = sound
            local pool = { sources = {}, cursor = 1 }
            for p = 1, SOURCE_POOL_SIZE do
                local node = audioScene_:CreateChild("N" .. i .. "_" .. p)
                local src = node:CreateComponent("SoundSource")
                src.gain = settings_.volume / 100
                pool.sources[p] = src
            end
            sourcePools_[i] = pool
            loaded = loaded + 1
        else
            print("[Audio] FAIL: " .. path)
        end
    end
    print("[Audio] 加载: " .. loaded .. "/21, 声道池: " .. loaded * SOURCE_POOL_SIZE)
end

--- 播放音符
---@param idx number 文件索引 0..20
function PlayNote(idx)
    local snd = sounds_[idx]
    local pool = sourcePools_[idx]
    if snd and pool then
        local src = pool.sources[pool.cursor]
        src:Play(snd)
        pool.cursor = pool.cursor % SOURCE_POOL_SIZE + 1
    end
end

--- 更新全局音量
function UpdateVolume()
    for i = 0, 20 do
        local pool = sourcePools_[i]
        if pool then
            for p = 1, SOURCE_POOL_SIZE do
                pool.sources[p].gain = settings_.volume / 100
            end
        end
    end
end

-- ============================================================================
-- 6. 存档系统 — clientCloud + 本地 File 双层
-- ============================================================================

--- 从本地文件加载设置 (同步, 优先)
function LoadSettingsFromFile()
    if fileSystem:FileExists(SAVE_FILE) then
        local file = File(SAVE_FILE, FILE_READ)
        if file:IsOpen() then
            local ok, data = pcall(cjson.decode, file:ReadString())
            file:Close()
            if ok and type(data) == "table" then
                MergeSettings(data)
                print("[Save] 本地设置已加载")
                return true
            end
        end
    end
    return false
end

--- 从云端加载设置 (异步)
function LoadSettingsFromCloud()
    clientCloud:Get(SAVE_KEY, {
        ok = function(values, iscores)
            if values and values[SAVE_KEY] then
                local data = values[SAVE_KEY]
                if type(data) == "table" then
                    MergeSettings(data)
                    ApplySettingsToUI()
                    cloudLoaded_ = true
                    SaveSettingsToFile()
                    print("[Save] 云端设置已同步")
                end
            else
                if cloudLoaded_ == false then
                    SaveSettingsToCloud()
                    cloudLoaded_ = true
                    print("[Save] 云端无数据，本地设置已上传")
                end
            end
        end,
        error = function(code, reason)
            print("[Save] 云端读取失败: " .. tostring(reason))
            cloudLoaded_ = true
        end,
    })
end

--- 合并设置到当前状态
function MergeSettings(data)
    if data.keyboardSize then settings_.keyboardSize = data.keyboardSize end
    if data.keyboardYPos then settings_.keyboardYPos = data.keyboardYPos end
    if data.volume then settings_.volume = data.volume end
    if data.noteDisplay then settings_.noteDisplay = data.noteDisplay end
    if data.showKbHints ~= nil then settings_.showKbHints = data.showKbHints end
    if data.buttonGap then settings_.buttonGap = data.buttonGap end
    if data.rowGap then settings_.rowGap = data.rowGap end
end

--- 加载设置 (启动时调用)
function LoadSettings()
    LoadSettingsFromFile()
    LoadSettingsFromCloud()
end

--- 保存设置到本地文件
function SaveSettingsToFile()
    local file = File(SAVE_FILE, FILE_WRITE)
    if file:IsOpen() then
        file:WriteString(cjson.encode(settings_))
        file:Close()
    end
end

--- 保存设置到云端
function SaveSettingsToCloud()
    clientCloud:Set(SAVE_KEY, settings_, {
        ok = function()
            print("[Save] 云端保存成功")
        end,
        error = function(code, reason)
            print("[Save] 云端保存失败: " .. tostring(reason))
        end,
    })
end

--- 触发设置保存 (带 2 秒防抖)
function ScheduleSave()
    savePending_ = true
    saveDebounceTimer_ = 2.0
end

--- 应用设置到 UI (云端异步回调后)
function ApplySettingsToUI()
    UpdateVolume()
    local kb = uiRoot_ and uiRoot_:FindById("keyboard")
    if kb then kb:SetStyle({ scale = settings_.keyboardSize / 100 }) end
    local area = uiRoot_ and uiRoot_:FindById("keyboardArea")
    if area then area:SetStyle({ paddingBottom = GetKeyboardPaddingBottom() }) end
    UpdateNoteDisplay()
    UpdateKeyboardHints()
    UpdateButtonGap()
end

-- ============================================================================
-- 7. UI 构建 — 精简美化版
-- ============================================================================

function CreateUI()
    uiRoot_ = UI.Panel {
        id = "root",
        width = "100%",
        height = "100%",
        backgroundColor = { 0, 0, 0, 0 },  -- 透明，让 NanoVG 雪夜背景露出
        children = {
            UI.SafeAreaView {
                width = "100%",
                height = "100%",
                flexDirection = "row",
                children = {
                    CreateSidebar(),
                    CreateMainArea(),
                }
            },
            CreateSettingsOverlay(),
        }
    }
    UI.SetRoot(uiRoot_)
end

-- ── 左侧边栏 (精简: 只保留设置按钮) ──
function CreateSidebar()
    local btnSize = math.max(36, math.floor(keySize_ * 0.65))

    return UI.Panel {
        id = "sidebar",
        width = btnSize + 16,
        height = "100%",
        flexDirection = "column",
        justifyContent = "flex-end",
        alignItems = "center",
        paddingVertical = 16,
        paddingBottom = 24,
        pointerEvents = "box-none",  -- 黑边自身不拦截触摸，但设置按钮仍可点击
        backgroundColor = { 35, 40, 48, 160 },  -- 半透明，立绘隐约可见
        children = {
            -- 设置按钮 (使用文字避免乱码)
            UI.Panel {
                width = btnSize,
                height = btnSize,
                borderRadius = math.floor(btnSize / 2),
                backgroundColor = { 255, 255, 255, 15 },
                justifyContent = "center",
                alignItems = "center",
                zIndex = 10,  -- 设置按钮始终在琴键之上
                pointerEvents = "auto",
                transition = "backgroundColor 0.15s easeOut, scale 0.1s easeOut",
                onClick = function() ToggleSettings() end,
                onPointerDown = function(e, w)
                    w:SetStyle({ backgroundColor = { 255, 255, 255, 40 }, scale = 0.9 })
                end,
                onPointerUp = function(e, w)
                    w:SetStyle({ backgroundColor = { 255, 255, 255, 15 }, scale = 1.0 })
                end,
                onPointerLeave = function(e, w)
                    w:SetStyle({ backgroundColor = { 255, 255, 255, 15 }, scale = 1.0 })
                end,
                children = {
                    UI.Label {
                        text = "设置",
                        fontSize = math.max(11, math.floor(btnSize * 0.3)),
                        fontColor = THEME.sidebarIcon,
                    },
                },
            },
        }
    }
end

-- ── 主区域: 键盘 (顶栏已移除) ──
function CreateMainArea()
    return UI.Panel {
        id = "mainArea",
        flex = 1,
        flexDirection = "column",
        pointerEvents = "box-none",  -- 容器不拦截，只让琴键接收触摸
        children = {
            CreateKeyboardArea(),
        }
    }
end

-- ── 键盘区域: 底部对齐 ──
function CreateKeyboardArea()
    return UI.Panel {
        id = "keyboardArea",
        flex = 1,
        flexDirection = "column",
        justifyContent = "flex-end",
        alignItems = "center",
        paddingBottom = GetKeyboardPaddingBottom(),
        pointerEvents = "box-none",  -- 容器不拦截
        children = {
            CreateKeyboard(),
        }
    }
end

-- ── 键盘: 3行 x 7列 ──
function CreateKeyboard()
    local rows = {}
    for octIdx = 1, 3 do
        rows[#rows + 1] = CreateNoteRow(octIdx)
    end

    return UI.Panel {
        id = "keyboard",
        flexDirection = "column",
        alignItems = "center",
        gap = baseRowGap_ + settings_.rowGap,
        scale = settings_.keyboardSize / 100,
        pointerEvents = "box-none",  -- 容器不拦截
        children = rows,
    }
end

-- ── 单行: 7个琴键 ──
function CreateNoteRow(octIdx)
    local oct = OCTAVES[octIdx]
    local kbLabelsRow = KB_ROWS[oct.kbRow]

    local keys = {}
    for noteIdx = 1, 7 do
        local fileIndex = oct.startIndex + (noteIdx - 1)
        keys[#keys + 1] = CreateNoteKey(fileIndex, noteIdx, kbLabelsRow[noteIdx])
    end

    local totalGap = baseGap_ + settings_.buttonGap

    return UI.Panel {
        id = "noteRow_" .. octIdx,
        flexDirection = "row",
        justifyContent = "center",
        alignItems = "center",
        pointerEvents = "box-none",  -- 行容器不拦截
        gap = totalGap,
        children = keys,
    }
end

-- ── 单个琴键 (含涟漪环 + NanoVG 菱形装饰) ──
function CreateNoteKey(fileIndex, noteIdx, kbLabel)
    local noteNames = GetCurrentNoteNames()
    local noteName = noteNames[noteIdx] or ""

    -- 音符名 Label (隐藏 — 由 NanoVG 装饰层绘制, 避免层级冲突)
    local noteLabel = UI.Label {
        text = "",
        fontSize = 1,
        fontColor = { 0, 0, 0, 0 },
    }
    noteLabels_[fileIndex] = noteLabel

    -- 键位提示 Label
    local kbHintLabel = UI.Label {
        text = settings_.showKbHints and kbLabel or "",
        fontSize = math.max(9, math.floor(keySize_ * 0.2)),
        fontColor = THEME.dimText,
    }
    kbLabels_[fileIndex] = kbHintLabel

    -- 涟漪扩展环
    local rippleRing = UI.Panel {
        id = "ripple_" .. fileIndex,
        position = "absolute",
        width = keySize_,
        height = keySize_,
        borderRadius = 999,
        borderWidth = 2,
        borderColor = THEME.rippleBorder,
        backgroundColor = { 0, 0, 0, 0 },
        opacity = 0,
        scale = 0.8,
        pointerEvents = "none",
    }
    rippleWidgets_[fileIndex] = rippleRing

    -- 圆形琴键 (精致样式: 双层边框效果)
    local circleKey = UI.Panel {
        id = "key_" .. fileIndex,
        width = keySize_,
        aspectRatio = 1,
        borderRadius = 999,
        backgroundColor = THEME.noteBg,
        borderWidth = 2,
        borderColor = THEME.hkGold,
        justifyContent = "center",
        alignItems = "center",
        pointerEvents = "auto",
        transition = "scale 0.08s easeOut, backgroundColor 0.08s easeOut",

        onPointerDown = function(event, widget)
            -- 防连点: 同一琴键已按下则跳过 (键盘路径已有此保护)
            if pressedNotes_[fileIndex] then return end
            -- ① 音频立即播放 (纯净调用, 零额外开销)
            PlayNote(fileIndex)
            pressedNotes_[fileIndex] = true
            SnowTheme.OnNotePressed()
            -- ② 视觉特效延迟到下一帧处理 (A1优化: 减少音频帧内阻塞)
            pendingVisualFX_[#pendingVisualFX_ + 1] = {
                widget = widget, index = fileIndex,
            }
        end,
        onPointerUp = function(event, widget)
            pressedNotes_[fileIndex] = nil
            widget:SetStyle({
                backgroundColor = THEME.noteBg,
                scale = 1.0,
            })
        end,
        onPointerLeave = function(event, widget)
            pressedNotes_[fileIndex] = nil
            widget:SetStyle({
                backgroundColor = THEME.noteBg,
                scale = 1.0,
            })
        end,

        children = {
            noteLabel,
        },
    }

    keyWidgets_[fileIndex] = circleKey

    -- 包装容器
    return UI.Panel {
        alignItems = "center",
        gap = 3,
        children = {
            UI.Panel {
                width = keySize_ + 8,
                height = keySize_ + 8,
                justifyContent = "center",
                alignItems = "center",
                children = {
                    rippleRing,
                    circleKey,
                },
            },
            kbHintLabel,
        }
    }
end

-- ============================================================================
-- 8. 涟漪特效 — genshin-music 风格扩展环
-- ============================================================================

function TriggerRipple(fileIndex)
    local ring = rippleWidgets_[fileIndex]
    if not ring then return end
    ring:StopAnimation()
    ring:Animate({
        keyframes = {
            [0]   = { opacity = 0.9, scale = 0.8 },
            [0.3] = { opacity = 0.6, scale = 1.15 },
            [1]   = { opacity = 0,   scale = 1.5 },
        },
        duration = 0.5,
        easing = "easeOut",
        fillMode = "forwards",
    })
end

-- ============================================================================
-- 9. NanoVG 罗盘玫瑰 + 音符符文 (genshin-music 视觉资源)
-- ============================================================================

--- 初始化独立 NanoVG 上下文 (在 UI 之上渲染罗盘玫瑰 + 音符符文 + 标签)
function InitNanoVG()
    nvgCtx_ = nvgCreate(1)
    if not nvgCtx_ then
        print("[NanoVG] 创建上下文失败，罗盘玫瑰装饰将不可用")
        return
    end
    -- 渲染顺序高于 UI (999990)
    nvgSetRenderOrder(nvgCtx_, 999995)

    -- 创建字体 (站酷快乐体, 只创建一次)
    local fontId = nvgCreateFont(nvgCtx_, "kuaile", "Fonts/ZCOOLKuaiLe-Regular.ttf")
    if fontId < 0 then
        print("[NanoVG] WARN: 站酷快乐体加载失败, 回退 MiSans")
        nvgCreateFont(nvgCtx_, "kuaile", "Fonts/MiSans-Regular.ttf")
    end

    SubscribeToEvent(nvgCtx_, "NanoVGRender", "HandleNanoVGRender")
    print("[NanoVG] 装饰上下文初始化: renderOrder=999995, font=kuaile")
end

--- 在 NanoVGRender 事件中绘制罗盘玫瑰边框 + 音符符文 + 标签
--- 坐标系: 物理像素画布, 手动补偿 keyboard 的 CSS scale 变换
function HandleNanoVGRender(eventType, eventData)
    if not nvgCtx_ then return end

    local physW = graphics:GetWidth()
    local physH = graphics:GetHeight()
    local uiScale = UI.GetScale()
    local kbScale = settings_.keyboardSize / 100  -- keyboard 的 CSS scale

    nvgBeginFrame(nvgCtx_, physW, physH, 1.0)

    -- ★ 设置面板打开时: 用 nvgScissor 裁剪, 只在面板右侧绘制装饰
    --   装饰始终在 UI 之上 (renderOrder=999995), 透过半透明遮罩可见
    --   但不会画到不透明的设置面板上
    if showSettings_ then
        local settingsPanel = uiRoot_ and uiRoot_:FindById("settingsPanel")
        if settingsPanel then
            local spLayout = settingsPanel:GetAbsoluteLayout()
            if spLayout then
                local panelRight = (spLayout.x + spLayout.w) * uiScale
                nvgScissor(nvgCtx_, panelRight, 0, physW - panelRight, physH)
            end
        end
    end

    -- ★ 获取 keyboard Panel 的中心 = CSS scale 的变换原点
    local kbWidget = uiRoot_ and uiRoot_:FindById("keyboard")
    if not kbWidget then
        nvgEndFrame(nvgCtx_)
        return
    end
    local kbLayout = kbWidget:GetAbsoluteLayout()
    if not kbLayout then
        nvgEndFrame(nvgCtx_)
        return
    end
    local kbCx = (kbLayout.x + kbLayout.w / 2) * uiScale
    local kbCy = (kbLayout.y + kbLayout.h / 2) * uiScale

    -- 获取当前音符名称表
    local noteNames = GetCurrentNoteNames()
    local labelFontSize = math.max(10, math.floor(keySize_ * 0.24)) * uiScale * kbScale

    for i = 0, 20 do
        local keyWidget = keyWidgets_[i]
        if keyWidget then
            local layout = keyWidget:GetAbsoluteLayout()
            if layout then
                -- base pixels → 物理像素 (不含 keyboard scale)
                local rawCx = (layout.x + layout.w / 2) * uiScale
                local rawCy = (layout.y + layout.h / 2) * uiScale

                -- ★ 施加 keyboard 的 CSS scale 变换 (围绕 keyboard 中心)
                local cx = kbCx + (rawCx - kbCx) * kbScale
                local cy = kbCy + (rawCy - kbCy) * kbScale
                local keyR = (layout.w / 2) * uiScale * kbScale
                local outerR = keyR + 4 * uiScale * kbScale
                local physKeyW = layout.w * uiScale * kbScale
                local isPressed = pressedNotes_[i]

                -- 按下时缩放装饰 (匹配 UI 的 scale 0.9 动画)
                if isPressed then
                    nvgSave(nvgCtx_)
                    nvgTranslate(nvgCtx_, cx, cy)
                    nvgScale(nvgCtx_, 0.9, 0.9)
                    nvgTranslate(nvgCtx_, -cx, -cy)
                end

                -- ① 罗盘玫瑰边框 (环形, 外部)
                local borderColor = isPressed
                    and nvgRGBA(225, 203, 163, 200)
                    or  nvgRGBA(221, 176, 85, 55)
                GenshinDecor.DrawRosetteBorder(
                    nvgCtx_, cx, cy, outerR, keyR + 0.5 * uiScale * kbScale, borderColor)

                -- ② 音符符文 (上半部, 半透明)
                local noteIdx = (i % 7) + 1
                local glyphColor = isPressed
                    and nvgRGBA(255, 255, 255, 220)
                    or  nvgRGBA(221, 176, 85, 40)
                GenshinDecor.DrawNoteGlyph(
                    nvgCtx_, cx, cy, physKeyW, noteIdx, glyphColor)

                -- ③ 标签文字 (下半部, 站酷快乐体)
                local noteName = noteNames[noteIdx] or ""
                if settings_.noteDisplay ~= 4 and noteName ~= "" then
                    local labelColor = isPressed
                        and nvgRGBA(255, 255, 255, 240)
                        or  nvgRGBA(160, 155, 120, 255)
                    GenshinDecor.DrawNoteLabel(
                        nvgCtx_, cx, cy, keyR, noteName, labelColor, labelFontSize)
                end

                if isPressed then
                    nvgRestore(nvgCtx_)
                end
            end
        end
    end

    -- ★ 顶层雪花：极少量飘在琴键之上（5%），增加次元感
    SnowTheme.RenderTopSnow(nvgCtx_, physW, physH)

    nvgEndFrame(nvgCtx_)
end

-- ============================================================================
-- 10. 设置面板 — 精美版左侧滑出
-- ============================================================================

function CreateSettingsOverlay()
    local panelWidth = math.min(290, math.floor(screenW_ * 0.40))

    return UI.Panel {
        id = "settingsOverlay",
        visible = false,
        position = "absolute",
        width = "100%",
        height = "100%",
        flexDirection = "row",
        children = {
            -- 左侧设置面板
            UI.Panel {
                id = "settingsPanel",
                width = panelWidth,
                height = "100%",
                backgroundColor = THEME.menuBg,
                flexDirection = "column",
                pointerEvents = "auto",
                borderRightWidth = 1,
                borderRightColor = THEME.menuDivider,
                children = {
                    -- 标题栏 (带渐变效果)
                    UI.Panel {
                        flexDirection = "row",
                        justifyContent = "space-between",
                        alignItems = "center",
                        paddingHorizontal = 18,
                        paddingVertical = 16,
                        backgroundColor = { 238, 232, 222, 255 },
                        borderBottomWidth = 1,
                        borderBottomColor = THEME.menuDivider,
                        children = {
                            UI.Panel {
                                flexDirection = "column",
                                gap = 2,
                                children = {
                                    UI.Label {
                                        text = "设置",
                                        fontSize = 18,
                                        fontColor = THEME.menuText,
                                    },
                                    UI.Label {
                                        text = "调整键盘与音量",
                                        fontSize = 11,
                                        fontColor = THEME.menuSub,
                                    },
                                },
                            },
                            -- 关闭按钮 (圆形X)
                            UI.Panel {
                                width = 30, height = 30,
                                borderRadius = 15,
                                backgroundColor = { 0, 0, 0, 0 },
                                justifyContent = "center",
                                alignItems = "center",
                                pointerEvents = "auto",
                                transition = "backgroundColor 0.15s easeOut",
                                onClick = function() ToggleSettings() end,
                                onPointerDown = function(e, w)
                                    w:SetStyle({ backgroundColor = { 0, 0, 0, 25 } })
                                end,
                                onPointerUp = function(e, w)
                                    w:SetStyle({ backgroundColor = { 0, 0, 0, 0 } })
                                end,
                                children = {
                                    UI.Label {
                                        text = "x",
                                        fontSize = 16,
                                        fontColor = THEME.menuSub,
                                    },
                                },
                            },
                        }
                    },
                    -- 滚动内容区
                    UI.ScrollView {
                        flex = 1,
                        flexBasis = 0,
                        scrollY = true,
                        paddingHorizontal = 18,
                        paddingVertical = 14,
                        children = {
                            UI.Panel {
                                flexDirection = "column",
                                gap = 4,
                                children = {
                                    -- 键盘分组
                                    CreateSettingGroup("键盘", {
                                        CreateStyledSlider("大小", "sizeValue",
                                            settings_.keyboardSize, 50, 200, 5, "%",
                                            function(v)
                                                settings_.keyboardSize = v
                                                local kb = uiRoot_:FindById("keyboard")
                                                if kb then kb:SetStyle({ scale = v / 100 }) end
                                                ScheduleSave()
                                            end),
                                        CreateStyledSlider("垂直位置", "yPosValue",
                                            settings_.keyboardYPos, -100, 300, 10, "px",
                                            function(v)
                                                settings_.keyboardYPos = v
                                                local area = uiRoot_:FindById("keyboardArea")
                                                if area then
                                                    area:SetStyle({ paddingBottom = GetKeyboardPaddingBottom() })
                                                end
                                                ScheduleSave()
                                            end),
                                        CreateStyledSlider("按钮间距", "gapValue",
                                            settings_.buttonGap, 0, 50, 1, "px",
                                            function(v)
                                                settings_.buttonGap = v
                                                UpdateButtonGap()
                                                ScheduleSave()
                                            end),
                                        CreateStyledSlider("行间距", "rowGapValue",
                                            settings_.rowGap, -40, 50, 1, "px",
                                            function(v)
                                                settings_.rowGap = v
                                                UpdateRowGap()
                                                ScheduleSave()
                                            end),
                                    }),
                                    -- 音量分组
                                    CreateSettingGroup("音量", {
                                        CreateStyledSlider("主音量", "volValue",
                                            settings_.volume, 0, 100, 5, "%",
                                            function(v)
                                                settings_.volume = v
                                                UpdateVolume()
                                                ScheduleSave()
                                            end),
                                    }),
                                    -- 显示分组
                                    CreateSettingGroup("显示", {
                                        CreateNoteDisplaySetting(),
                                        CreateToggleSetting("键位提示",
                                            settings_.showKbHints,
                                            function(v)
                                                settings_.showKbHints = v
                                                UpdateKeyboardHints()
                                                ScheduleSave()
                                            end),
                                    }),
                                    -- 恢复默认按钮
                                    UI.Panel {
                                        width = "100%",
                                        marginTop = 12,
                                        alignItems = "center",
                                        children = {
                                            UI.Panel {
                                                paddingHorizontal = 24,
                                                paddingVertical = 10,
                                                borderRadius = 20,
                                                borderWidth = 1,
                                                borderColor = THEME.menuSub,
                                                backgroundColor = { 0, 0, 0, 0 },
                                                justifyContent = "center",
                                                alignItems = "center",
                                                pointerEvents = "auto",
                                                transition = "backgroundColor 0.15s easeOut, scale 0.08s easeOut",
                                                onClick = function() RestoreDefaults() end,
                                                onPointerDown = function(e, w)
                                                    w:SetStyle({ backgroundColor = { 0, 0, 0, 15 }, scale = 0.95 })
                                                end,
                                                onPointerUp = function(e, w)
                                                    w:SetStyle({ backgroundColor = { 0, 0, 0, 0 }, scale = 1.0 })
                                                end,
                                                onPointerLeave = function(e, w)
                                                    w:SetStyle({ backgroundColor = { 0, 0, 0, 0 }, scale = 1.0 })
                                                end,
                                                children = {
                                                    UI.Label {
                                                        text = "恢复默认设置",
                                                        fontSize = 13,
                                                        fontColor = THEME.menuSub,
                                                    },
                                                },
                                            },
                                        },
                                    },
                                }
                            },
                        }
                    },
                }
            },
            -- 右侧遮罩
            UI.Panel {
                flex = 1,
                height = "100%",
                backgroundColor = THEME.overlay,
                pointerEvents = "auto",
                onClick = function() ToggleSettings() end,
            },
        }
    }
end

--- 创建设置分组 (带标题和分隔线)
function CreateSettingGroup(title, items)
    local children = {
        -- 分组标题
        UI.Panel {
            flexDirection = "row",
            alignItems = "center",
            gap = 8,
            marginBottom = 10,
            marginTop = 8,
            children = {
                UI.Panel {
                    width = 3, height = 14,
                    borderRadius = 2,
                    backgroundColor = THEME.accent,
                },
                UI.Label {
                    text = title,
                    fontSize = 14,
                    fontColor = THEME.menuText,
                },
            },
        },
    }

    for _, item in ipairs(items) do
        children[#children + 1] = item
    end

    -- 底部分隔线
    children[#children + 1] = UI.Panel {
        width = "100%",
        height = 1,
        backgroundColor = THEME.menuDivider,
        marginTop = 8,
    }

    return UI.Panel {
        flexDirection = "column",
        gap = 12,
        children = children,
    }
end

--- 创建精美滑块 (使用 UI.Slider 但加大美化)
function CreateStyledSlider(label, valueId, initVal, minVal, maxVal, step, unit, onChangeFn)
    return UI.Panel {
        flexDirection = "column",
        gap = 6,
        children = {
            UI.Panel {
                flexDirection = "row",
                justifyContent = "space-between",
                alignItems = "center",
                children = {
                    UI.Label {
                        text = label,
                        fontSize = 13,
                        fontColor = THEME.menuText,
                    },
                    -- 数值标签 (带圆角背景)
                    UI.Panel {
                        paddingHorizontal = 8,
                        paddingVertical = 2,
                        borderRadius = 10,
                        backgroundColor = { 99, 174, 167, 20 },
                        children = {
                            UI.Label {
                                id = valueId,
                                text = math.floor(initVal) .. unit,
                                fontSize = 12,
                                fontColor = THEME.accent,
                            },
                        },
                    },
                }
            },
            UI.Slider {
                value = initVal,
                min = minVal,
                max = maxVal,
                step = step,
                trackHeight = 6,
                thumbSize = 20,
                onChange = function(self, value)
                    local lbl = uiRoot_:FindById(valueId)
                    if lbl then
                        lbl:SetText(math.floor(value) .. unit)
                    end
                    onChangeFn(value)
                end,
            },
        }
    }
end

--- 音符显示模式选择 (精美按钮组)
function CreateNoteDisplaySetting()
    local modes = {
        { label = "唱名", mode = 1 },
        { label = "音名", mode = 2 },
        { label = "数字", mode = 3 },
        { label = "隐藏", mode = 4 },
    }

    local btns = {}
    for _, m in ipairs(modes) do
        local isActive = (settings_.noteDisplay == m.mode)
        btns[#btns + 1] = UI.Panel {
            id = "noteMode_" .. m.mode,
            flex = 1,
            paddingVertical = 7,
            borderRadius = 8,
            backgroundColor = isActive and THEME.accent or { 230, 225, 218, 255 },
            justifyContent = "center",
            alignItems = "center",
            pointerEvents = "auto",
            transition = "backgroundColor 0.15s easeOut, scale 0.08s easeOut",
            onClick = function(self)
                settings_.noteDisplay = m.mode
                UpdateNoteDisplay()
                for _, mm in ipairs(modes) do
                    local btn = uiRoot_:FindById("noteMode_" .. mm.mode)
                    if btn then
                        btn:SetStyle({
                            backgroundColor = (mm.mode == m.mode) and THEME.accent or { 230, 225, 218, 255 },
                        })
                    end
                    -- 更新文字颜色
                    local lbl = uiRoot_:FindById("noteModeLabel_" .. mm.mode)
                    if lbl then
                        lbl:SetStyle({
                            fontColor = (mm.mode == m.mode) and { 255, 255, 255, 255 } or THEME.menuText,
                        })
                    end
                end
                ScheduleSave()
            end,
            onPointerDown = function(e, w)
                w:SetStyle({ scale = 0.95 })
            end,
            onPointerUp = function(e, w)
                w:SetStyle({ scale = 1.0 })
            end,
            children = {
                UI.Label {
                    id = "noteModeLabel_" .. m.mode,
                    text = m.label,
                    fontSize = 12,
                    fontColor = isActive and { 255, 255, 255, 255 } or THEME.menuText,
                },
            }
        }
    end

    return UI.Panel {
        flexDirection = "column",
        gap = 6,
        children = {
            UI.Label {
                text = "音符显示",
                fontSize = 13,
                fontColor = THEME.menuText,
            },
            UI.Panel {
                flexDirection = "row",
                gap = 5,
                children = btns,
            },
        }
    }
end

--- 开关设置项 (精美版)
function CreateToggleSetting(label, initVal, onChangeFn)
    local isOn = initVal
    local trackW = 44
    local trackH = 24
    local thumbD = 18
    local thumbPad = (trackH - thumbD) / 2

    return UI.Panel {
        flexDirection = "row",
        justifyContent = "space-between",
        alignItems = "center",
        children = {
            UI.Label {
                text = label,
                fontSize = 13,
                fontColor = THEME.menuText,
            },
            UI.Panel {
                id = "toggle_" .. label,
                width = trackW, height = trackH,
                borderRadius = trackH / 2,
                backgroundColor = isOn and THEME.accent or { 200, 195, 188, 255 },
                pointerEvents = "auto",
                transition = "backgroundColor 0.2s easeOut",
                onClick = function(self)
                    isOn = not isOn
                    self:SetStyle({
                        backgroundColor = isOn and THEME.accent or { 200, 195, 188, 255 },
                    })
                    local dot = uiRoot_:FindById("toggleDot_" .. label)
                    if dot then
                        dot:SetStyle({ marginLeft = isOn and (trackW - thumbD - thumbPad) or thumbPad })
                    end
                    onChangeFn(isOn)
                end,
                children = {
                    UI.Panel {
                        id = "toggleDot_" .. label,
                        width = thumbD, height = thumbD,
                        borderRadius = thumbD / 2,
                        backgroundColor = { 255, 255, 255, 255 },
                        marginTop = thumbPad,
                        marginLeft = isOn and (trackW - thumbD - thumbPad) or thumbPad,
                        transition = "marginLeft 0.2s easeOut",
                    },
                },
            },
        }
    }
end

-- ============================================================================
-- 11. 设置联动
-- ============================================================================

function ToggleSettings()
    showSettings_ = not showSettings_
    local overlay = uiRoot_:FindById("settingsOverlay")
    if overlay then
        overlay:SetVisible(showSettings_)
    end
    -- ★ 关闭设置时: 如果有待保存的更改, 立即保存 (防止防抖期间关闭丢失)
    if not showSettings_ and savePending_ then
        savePending_ = false
        saveDebounceTimer_ = 0
        SaveSettingsToFile()
        SaveSettingsToCloud()
        print("[Save] 关闭设置, 强制保存")
    end
end

--- 恢复默认设置 (重置所有参数并重建 UI)
function RestoreDefaults()
    -- 重置所有设置为默认值
    for k, v in pairs(DEFAULT_SETTINGS) do
        settings_[k] = v
    end
    UpdateVolume()

    -- 重建 UI (最可靠的方式, 滑块位置也会正确重置)
    showSettings_ = false
    keyWidgets_ = {}
    noteLabels_ = {}
    kbLabels_ = {}
    rippleWidgets_ = {}
    CreateUI()

    -- 立即保存
    savePending_ = false
    saveDebounceTimer_ = 0
    SaveSettingsToFile()
    SaveSettingsToCloud()
    print("[Settings] 已恢复默认设置")
end

function GetCurrentNoteNames()
    if settings_.noteDisplay == 1 then return NOTE_NAMES_DO
    elseif settings_.noteDisplay == 2 then return NOTE_NAMES_C
    elseif settings_.noteDisplay == 3 then return NOTE_NAMES_NUM
    else return {}
    end
end

function UpdateNoteDisplay()
    -- 音符标签由 NanoVG 装饰层绘制, 每帧读取 settings_.noteDisplay
    -- 此函数保留以兼容设置面板的回调, 无需额外操作
end

function UpdateKeyboardHints()
    for i = 0, 20 do
        local lbl = kbLabels_[i]
        if lbl then
            local octIdx = math.floor(i / 7) + 1
            local noteIdx = (i % 7) + 1
            local txt = ""
            if settings_.showKbHints and KB_ROWS[octIdx] then
                txt = KB_ROWS[octIdx][noteIdx] or ""
            end
            lbl:SetText(txt)
        end
    end
end

--- 更新按钮水平间距
function UpdateButtonGap()
    local totalGap = baseGap_ + settings_.buttonGap
    for octIdx = 1, 3 do
        local row = uiRoot_ and uiRoot_:FindById("noteRow_" .. octIdx)
        if row then
            row:SetStyle({ gap = totalGap })
        end
    end
end

--- 更新行竖直间距
function UpdateRowGap()
    local kb = uiRoot_ and uiRoot_:FindById("keyboard")
    if kb then
        kb:SetStyle({ gap = baseRowGap_ + settings_.rowGap })
    end
end

-- ============================================================================
-- 12. 事件处理
-- ============================================================================

---@param eventType string
---@param eventData UpdateEventData
function HandleUpdate(eventType, eventData)
    local dt = eventData["TimeStep"]:GetFloat()

    -- A1优化: 处理上一帧积压的视觉反馈 (PlayNote 已在上一帧立即执行)
    if #pendingVisualFX_ > 0 then
        for _, fx in ipairs(pendingVisualFX_) do
            fx.widget:SetStyle({
                backgroundColor = THEME.hkPressed,
                scale = 0.9,
            })
            TriggerRipple(fx.index)
        end
        pendingVisualFX_ = {}
    end

    -- 雪夜主题更新（设置面板打开时暂停）
    SnowTheme.Update(dt, showSettings_)

    -- 存档防抖
    if savePending_ then
        saveDebounceTimer_ = saveDebounceTimer_ - dt
        if saveDebounceTimer_ <= 0 then
            savePending_ = false
            SaveSettingsToFile()
            SaveSettingsToCloud()
            print("[Save] 设置已保存 (防抖)")
        end
    end
end

---@param eventType string
---@param eventData KeyDownEventData
function HandleKeyDown(eventType, eventData)
    local key = eventData["Key"]:GetInt()

    if key == KEY_ESCAPE then
        if showSettings_ then ToggleSettings() end
        return
    end

    local idx = KEY_MAP[key]
    if idx ~= nil then
        if keyPressed_[key] then return end
        keyPressed_[key] = true
        pressedNotes_[idx] = true

        PlayNote(idx)
        SnowTheme.OnNotePressed()
        local w = keyWidgets_[idx]
        if w then
            w:SetStyle({
                backgroundColor = THEME.hkPressed,
                scale = 0.9,
            })
        end
        TriggerRipple(idx)
    end
end

---@param eventType string
---@param eventData KeyUpEventData
function HandleKeyUp(eventType, eventData)
    local key = eventData["Key"]:GetInt()

    local idx = KEY_MAP[key]
    if idx ~= nil then
        keyPressed_[key] = nil
        pressedNotes_[idx] = nil
        local w = keyWidgets_[idx]
        if w then
            w:SetStyle({
                backgroundColor = THEME.noteBg,
                scale = 1.0,
            })
        end
    end
end
