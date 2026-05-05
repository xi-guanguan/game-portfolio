-- ============================================================================
-- Settings - 全局设置（跨局保持）
-- UI/文字缩放等玩家个性化设置
-- ============================================================================

local UI = require("urhox-libs/UI")
local SaveMigration = require("core.SaveMigration")

local Settings = {}

local SETTINGS_KEY = "beat_eve_settings"
local CURRENT_VERSION = 5

-- 迁移函数表
local migrations = {
    [1] = function(data)
        -- v1 -> v2: 新增手机端适配和键位绑定字段（均使用默认值）
        -- swapHands, rhythmBtnScale, skillBtnScale, keyBindings 字段不存在即为默认
    end,
    [2] = function(data)
        -- v2 -> v3: 新增教学系统标记
        -- hasShownZeroTutorial, threeLevelGuide 字段不存在即为默认
    end,
    [3] = function(data)
        -- v3 -> v4: 新增音频偏移校准
        -- audioOffset 字段不存在即为默认值 0
    end,
    [4] = function(data)
        -- v4 -> v5: 新增盘面风格选择
        -- diskRing / diskCore 字段不存在即为默认值 nil（使用硬编码默认纹理）
    end,
}

local data_ = {
    uiScale = nil,  -- UI/文字缩放倍率, nil 表示使用默认值 (手机1.3, 桌面1.0)
    hasShownLandscapeTip = false,  -- 是否已展示过横屏提醒
    hasShownTutorial = false,  -- 是否已展示过新手教程
    forceNewbie = false,  -- 开发者选项：强制新手模式（显示战斗教程）
    forceNewbieSet = false,  -- 用户是否主动设置过 forceNewbie
    -- v2 新增
    swapHands = false,       -- 手机端交换左右手 (false=左跟拍右技能, true=右跟拍左技能)
    rhythmBtnScale = 1.0,    -- 手机端跟拍按钮缩放 (0.5~1.5)
    skillBtnScale = 1.0,     -- 手机端技能区缩放 (0.5~1.5)
    keyBindings = nil,       -- PC端键位绑定 (nil=使用默认值)
    -- v3 新增: 教学系统
    hasShownZeroTutorial = false,  -- 是否已经历零级教学事件（选是或选否都算）
    didTutorialBattle = false,     -- 是否实际完成了教学战（选"是"并打完才为 true）
    threeLevelGuide = 0,           -- 1-3关文字提示进度 (0=未开始, 1/2/3=已完成到第N关)
    -- v4 新增: 音频偏移校准
    audioOffset = 0,               -- 音频偏移(ms), 正值=音频延迟(蓝牙耳机等), 范围 -300~+300
    -- v5 新增: 盘面风格
    diskRing = nil,                -- 外环纹理路径 (nil=使用默认)
    diskCore = nil,                -- 内核纹理路径 (nil=使用默认)
}

--- 默认键位绑定
Settings.DEFAULT_KEY_BINDINGS = {
    rhythm     = KEY_SPACE,
    charge     = KEY_A,
    defend     = KEY_F,
    attackSmall = KEY_J,
    attackBig  = KEY_SEMICOLON,
}

local loaded_ = false
local cachedSmallScreen_ = nil
local cachedMobilePlatform_ = nil

--- 获取默认 UI 缩放倍率 (手机1.2, 桌面1.0)
--- 基于平台判断（手指触控需要更大 UI），与屏幕尺寸无关
---@return number
local function GetDefaultUIScale()
    return Settings.IsMobilePlatform() and 1.2 or 1.0
end

--- 获取 UI 缩放倍率
---@return number
function Settings.GetUIScale()
    return data_.uiScale or GetDefaultUIScale()
end

--- 设置 UI 缩放倍率并立即应用
---@param v number 范围 1.0 ~ 2.0
function Settings.SetUIScale(v)
    data_.uiScale = math.max(1.0, math.min(2.0, v))
    Settings._Save()
end

--- 获取 Modal 尺寸（手机端自动降级 fullscreen）
--- fullscreen 在手机端降级为 xl，避免关闭按钮被 TapTap 3 点菜单遮挡
--- （fullscreen=90% 时关闭按钮距右屏边仅 ~42 逻辑像素，xl=800 时约 279 逻辑像素）
--- 基于平台判断（TapTap 菜单是平台特征），与屏幕尺寸无关
---@param size string Modal size 预设: "sm"|"md"|"lg"|"xl"|"fullscreen"
---@return string 适配后的 size
function Settings.ModalSize(size)
    if not Settings.IsMobilePlatform() then return size end
    if size == "fullscreen" then return "xl" end
    return size
end

--- 获取手机端安全边距 (像素, 基于设计尺寸)
--- 手机端返回 screenShortSide * 5%, 桌面端返回 0
--- 基于平台判断（安全区是平台特征），与屏幕尺寸无关
---@return number safeMargin 安全边距像素值 (未缩放, 设计空间)
function Settings.GetSafeMargin()
    if not Settings.IsMobilePlatform() then return 0 end
    -- 使用设计尺寸的 5% 作为安全边距
    local designSize = UI.GetDesignSize() or 1080
    return math.floor(designSize * 0.04 + 0.5)  -- ~43px@1080 设计分辨率
end

--- 应用当前缩放到 UI 系统
--- 在 designSize 模式下，baseScale = min(screenW, screenH) / designSize
--- 最终 scale = baseScale * uiScale
function Settings.ApplyScale()
    local baseScale = math.min(graphics:GetWidth(), graphics:GetHeight()) / (UI.GetDesignSize() or 1080)
    UI.SetScale(baseScale * Settings.GetUIScale())
end

--- 是否已展示过横屏提醒
---@return boolean
function Settings.HasShownLandscapeTip()
    return data_.hasShownLandscapeTip
end

--- 标记已展示横屏提醒
function Settings.MarkLandscapeTipShown()
    data_.hasShownLandscapeTip = true
    Settings._Save()
end

--- 是否已展示过新手教程
---@return boolean
function Settings.HasShownTutorial()
    return data_.hasShownTutorial
end

--- 标记已展示新手教程
function Settings.MarkTutorialShown()
    data_.hasShownTutorial = true
    Settings._Save()
end

--- 是否强制新手模式（开发者选项）
---@return boolean
function Settings.IsForceNewbie()
    return data_.forceNewbie
end

--- 设置强制新手模式（用户手动操作）
---@param v boolean
function Settings.SetForceNewbie(v)
    data_.forceNewbie = v
    data_.forceNewbieSet = true
    Settings._Save()
end

--- 自动设置新手模式默认值（不标记 forceNewbieSet，下次仍可根据生涯数据重新判断）
---@param v boolean
function Settings.SetForceNewbieAuto(v)
    data_.forceNewbie = v
    Settings._Save()
end

--- 用户是否主动设置过 forceNewbie（用于首次根据生涯数据自动设定默认值）
---@return boolean
function Settings.HasForceNewbieBeenSet()
    return data_.forceNewbieSet
end

-- ============================================================================
-- 教学系统 (v3)
-- ============================================================================

--- 是否已完成零级教学战
---@return boolean
function Settings.HasShownZeroTutorial()
    return data_.hasShownZeroTutorial
end

--- 标记零级教学事件已经历（选是或选否都调用）
function Settings.MarkZeroTutorialShown()
    data_.hasShownZeroTutorial = true
    Settings._Save()
end

--- 是否实际完成了教学战（选"是"并打完）
---@return boolean
function Settings.DidTutorialBattle()
    return data_.didTutorialBattle
end

--- 标记教学战实际完成
function Settings.MarkTutorialBattleDone()
    data_.didTutorialBattle = true
    Settings._Save()
end

--- 清除教学战完成标记（玩家选"否"跳过教学时调用，覆盖上一局状态）
function Settings.ClearTutorialBattleDone()
    data_.didTutorialBattle = false
    Settings._Save()
end

--- 获取渐进式提示阶段 (0=未开始, 1-4=当前阶段, 5=全部完成)
---@return number
function Settings.GetThreeLevelGuide()
    return data_.threeLevelGuide or 0
end

--- 推进渐进式提示阶段（只进不退）
---@param stage number 1-5
function Settings.MarkThreeLevelGuide(stage)
    if stage > (data_.threeLevelGuide or 0) then
        data_.threeLevelGuide = stage
        Settings._Save()
    end
end

--- 重置所有教学标记（开发者用）
function Settings.ResetTutorialFlags()
    data_.hasShownTutorial = false
    data_.hasShownZeroTutorial = false
    data_.didTutorialBattle = false
    data_.threeLevelGuide = 0
    data_.forceNewbie = true  -- 确保 GM 重置后能触发教学战（绕过 totalRuns 检查）
    Settings._Save()
end

-- ============================================================================
-- 音频偏移校准 (v4)
-- 补偿设备音频延迟（蓝牙耳机、WebView 等），正值=音频比画面延迟
-- ============================================================================

--- 获取音频偏移 (毫秒)
---@return number ms
function Settings.GetAudioOffset()
    return data_.audioOffset or 0
end

--- 设置音频偏移 (毫秒, 范围 -300 ~ +300)
--- 同时通知 AudioManager 立即生效
---@param ms number 偏移量(毫秒)
function Settings.SetAudioOffset(ms)
    data_.audioOffset = math.max(-300, math.min(300, math.floor(ms + 0.5)))
    Settings._Save()
    -- 立即同步到 AudioManager（如果已加载）
    local ok, AudioManager = pcall(require, "core.AudioManager")
    if ok and AudioManager then
        AudioManager.SetAudioOffset(data_.audioOffset / 1000)
    end
end

-- ============================================================================
-- 盘面风格 (v5)
-- ============================================================================

--- 默认盘面纹理
Settings.DEFAULT_DISK_RING = "image/disk_ring_abyss_echo_20260407151704.png"
Settings.DEFAULT_DISK_CORE = "image/disk_core_vinyl_noir_20260407123209.png"

--- 获取当前外环纹理路径
---@return string
function Settings.GetDiskRing()
    return data_.diskRing or Settings.DEFAULT_DISK_RING
end

--- 获取当前内核纹理路径
---@return string
function Settings.GetDiskCore()
    return data_.diskCore or Settings.DEFAULT_DISK_CORE
end

--- 设置盘面风格（ring + core 同时设置）
---@param ring string|nil 外环路径（nil=恢复默认）
---@param core string|nil 内核路径（nil=恢复默认）
function Settings.SetDiskStyle(ring, core)
    data_.diskRing = ring
    data_.diskCore = core
    Settings._Save()
end

-- ============================================================================
-- 手机端适配 (v2)
-- ============================================================================

--- 获取左右手交换状态
---@return boolean
function Settings.GetSwapHands()
    return data_.swapHands
end

--- 设置左右手交换
---@param v boolean
function Settings.SetSwapHands(v)
    data_.swapHands = v
    Settings._Save()
end

--- 获取跟拍按钮缩放
---@return number
function Settings.GetRhythmBtnScale()
    return data_.rhythmBtnScale or 1.0
end

--- 设置跟拍按钮缩放
---@param v number 范围 0.5 ~ 1.5
function Settings.SetRhythmBtnScale(v)
    data_.rhythmBtnScale = math.max(0.5, math.min(1.5, v))
    Settings._Save()
end

--- 获取技能区缩放
---@return number
function Settings.GetSkillBtnScale()
    return data_.skillBtnScale or 1.0
end

--- 设置技能区缩放
---@param v number 范围 0.5 ~ 1.5
function Settings.SetSkillBtnScale(v)
    data_.skillBtnScale = math.max(0.5, math.min(1.5, v))
    Settings._Save()
end

-- ============================================================================
-- PC端键位绑定 (v2)
-- ============================================================================

--- 获取当前键位绑定（合并默认值和自定义值）
---@return table
function Settings.GetKeyBindings()
    local result = {}
    for k, v in pairs(Settings.DEFAULT_KEY_BINDINGS) do
        result[k] = v
    end
    if data_.keyBindings then
        for k, v in pairs(data_.keyBindings) do
            result[k] = v
        end
    end
    return result
end

--- 设置单个键位绑定
---@param action string 操作名 (rhythm/charge/defend/attackSmall/attackBig)
---@param key number 按键枚举值
function Settings.SetKeyBinding(action, key)
    if not Settings.DEFAULT_KEY_BINDINGS[action] then return end
    if not data_.keyBindings then data_.keyBindings = {} end
    data_.keyBindings[action] = key
    Settings._Save()
end

--- 重置所有键位为默认
function Settings.ResetKeyBindings()
    data_.keyBindings = nil
    Settings._Save()
end

--- 获取按键显示名称
---@param keyCode number 按键枚举值
---@return string
function Settings.GetKeyDisplayName(keyCode)
    if keyCode == KEY_SPACE then return "空格"
    elseif keyCode == KEY_SEMICOLON then return ";"
    elseif keyCode == KEY_RETURN then return "回车"
    elseif keyCode == KEY_TAB then return "Tab"
    elseif keyCode == KEY_SHIFT then return "Shift"
    elseif keyCode == KEY_CTRL then return "Ctrl"
    elseif keyCode == KEY_ALT then return "Alt"
    else
        local name = input:GetKeyName(keyCode)
        if name and #name > 0 then return name:upper() end
        return "?" .. keyCode
    end
end

--- 判断是否为移动平台（Android/iOS/手机Web）
--- 纯平台特征判断，与屏幕尺寸无关。用于：
---   - 安全边距（TapTap 覆盖层）
---   - Modal 降级（避开 TapTap 3 点菜单）
---   - 默认 UI 缩放（触控需要更大按钮）
---   - TapTap 按钮避让 paddingTop
---@return boolean
function Settings.IsMobilePlatform()
    if cachedMobilePlatform_ ~= nil then return cachedMobilePlatform_ end
    local PlatformUtils = require("urhox-libs.Platform.PlatformUtils")
    if PlatformUtils.IsMobilePlatform() then
        cachedMobilePlatform_ = true
        return true
    end
    -- Web 平台下通过 DPR + 逻辑短边检测手机 Web 预览
    local dpr = graphics:GetDPR()
    if dpr >= 2.0 then
        local physW = graphics:GetWidth()
        local physH = graphics:GetHeight()
        local logicalShort = math.min(physW, physH) / dpr
        if logicalShort <= 500 then
            cachedMobilePlatform_ = true
            return true
        end
    end
    cachedMobilePlatform_ = false
    return false
end

--- 判断是否为小屏设备（影响 UI 布局选择）
--- 基于实际屏幕尺寸判断，横屏且长边 >= 1280 物理像素的设备不算小屏。
--- 现代手机横屏长边通常 2000+ 物理像素，与桌面 1080p 可比，
--- 应使用桌面布局（三列、完整尺寸等），触控适配由 IsMobilePlatform + uiScale 处理。
---@return boolean
function Settings.IsSmallScreen()
    if cachedSmallScreen_ ~= nil then return cachedSmallScreen_ end
    local physW = graphics:GetWidth()
    local physH = graphics:GetHeight()
    local longSide = math.max(physW, physH)
    -- 横屏且长边足够大 → 不算小屏（覆盖现代手机横屏 + 桌面 + 平板）
    if longSide >= 1280 then
        cachedSmallScreen_ = false
        return false
    end
    -- 低分辨率设备回退到平台判断
    local PlatformUtils = require("urhox-libs.Platform.PlatformUtils")
    if PlatformUtils.IsMobilePlatform() then
        cachedSmallScreen_ = true
        return true
    end
    cachedSmallScreen_ = false
    return false
end

--- 加载设置 (异步, 应在启动时调用一次)
---@param callback function|nil function(success)
function Settings.Load(callback)
    if not clientScore then
        loaded_ = true
        if callback then callback(true) end
        return
    end
    clientScore:Get(SETTINGS_KEY, {
        ok = function(values)
            local saved = values[SETTINGS_KEY]
            if saved and type(saved) == "table" then
                SaveMigration.Run(saved, CURRENT_VERSION, migrations, "Settings")
                if saved.uiScale then data_.uiScale = saved.uiScale end
                if saved.hasShownLandscapeTip ~= nil then data_.hasShownLandscapeTip = saved.hasShownLandscapeTip end
                if saved.hasShownTutorial ~= nil then data_.hasShownTutorial = saved.hasShownTutorial end
                if saved.forceNewbie ~= nil then data_.forceNewbie = saved.forceNewbie end
                if saved.forceNewbieSet ~= nil then data_.forceNewbieSet = saved.forceNewbieSet end
                -- v2 字段
                if saved.swapHands ~= nil then data_.swapHands = saved.swapHands end
                if saved.rhythmBtnScale ~= nil then data_.rhythmBtnScale = saved.rhythmBtnScale end
                if saved.skillBtnScale ~= nil then data_.skillBtnScale = saved.skillBtnScale end
                if saved.keyBindings ~= nil then data_.keyBindings = saved.keyBindings end
                -- v3 字段
                if saved.hasShownZeroTutorial ~= nil then data_.hasShownZeroTutorial = saved.hasShownZeroTutorial end
                if saved.didTutorialBattle ~= nil then data_.didTutorialBattle = saved.didTutorialBattle end
                if saved.threeLevelGuide ~= nil then data_.threeLevelGuide = saved.threeLevelGuide end
                -- v4 字段
                if saved.audioOffset ~= nil then data_.audioOffset = saved.audioOffset end
                -- v5 字段
                if saved.diskRing ~= nil then data_.diskRing = saved.diskRing end
                if saved.diskCore ~= nil then data_.diskCore = saved.diskCore end
            end
            loaded_ = true
            print("[Settings] Load OK")
            if callback then callback(true) end
        end,
        error = function(code, reason)
            print("[Settings] Load failed: " .. tostring(reason))
            loaded_ = true
            if callback then callback(false) end
        end,
    })
end

--- 是否已加载
---@return boolean
function Settings.IsLoaded()
    return loaded_
end

--- 内部保存
function Settings._Save()
    if not clientScore then return end
    clientScore:Set(SETTINGS_KEY, {
        _version = CURRENT_VERSION,
        uiScale = data_.uiScale,
        hasShownLandscapeTip = data_.hasShownLandscapeTip,
        hasShownTutorial = data_.hasShownTutorial,
        forceNewbie = data_.forceNewbie,
        forceNewbieSet = data_.forceNewbieSet,
        -- v2 字段
        swapHands = data_.swapHands,
        rhythmBtnScale = data_.rhythmBtnScale,
        skillBtnScale = data_.skillBtnScale,
        keyBindings = data_.keyBindings,
        -- v3 字段
        hasShownZeroTutorial = data_.hasShownZeroTutorial,
        didTutorialBattle = data_.didTutorialBattle,
        threeLevelGuide = data_.threeLevelGuide,
        -- v4 字段
        audioOffset = data_.audioOffset,
        -- v5 字段
        diskRing = data_.diskRing,
        diskCore = data_.diskCore,
    }, {
        ok = function() end,
        error = function(code, reason)
            print("[Settings] Save failed: " .. tostring(reason))
        end,
    })
end

return Settings

