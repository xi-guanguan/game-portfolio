-- ============================================================================
-- ScreenManager - 屏幕切换状态机 (菱形虹膜过渡动画)
-- 每个 Screen 需实现: Create() -> widget, Destroy(), Update(dt)
-- ============================================================================

local UI = require("urhox-libs/UI")
local Settings = require("core.Settings")
local AudioManager = require("core.AudioManager")
local PerfMonitor = require("widgets.PerfMonitor")
local ScreenTransition = require("core.ScreenTransition")

local ScreenManager = {}

local currentScreen_ = nil
local currentName_ = ""
local screens_ = {}
---@type Widget|nil
local rootWidget_ = nil
local transitioning_ = false
local pendingSwitch_ = nil       -- { name, params }


--- 注册屏幕模块
---@param name string
---@param screen table 需实现 Create/Destroy/Update
function ScreenManager.Register(name, screen)
    screens_[name] = screen
end

--- 切换到指定屏幕（菱形虹膜过渡：合拢→切换→拉开）
---@param name string
---@param params table|nil 传递给 Create 的参数
function ScreenManager.Switch(name, params)
    print("[ScreenManager] Switch: " .. currentName_ .. " -> " .. name)

    -- 首次进入（无旧屏幕）直接创建，无过渡动画
    if currentName_ == "" then
        ScreenManager.DoSwitch(name, params)
        return
    end

    -- 防止切换到同一个屏幕
    if name == currentName_ and not transitioning_ then
        print("[ScreenManager] Already on screen: " .. name .. ", skip")
        return
    end

    -- 已在过渡中，替换待切换目标
    if transitioning_ then
        pendingSwitch_ = { name = name, params = params }
        return
    end

    transitioning_ = true
    pendingSwitch_ = { name = name, params = params }

    -- 启动菱形虹膜合拢动画
    ScreenTransition.Start(
        function()
            -- onMidpoint: 画面完全被黑幕遮住，执行切换
            -- 通知旧屏幕即将隐藏（处理 DMPanel 等不跟随 opacity 的元素）
            if currentScreen_ and currentScreen_.WillHide then
                currentScreen_.WillHide()
            end
            local ps = pendingSwitch_
            pendingSwitch_ = nil
            if ps then
                ScreenManager.DoSwitch(ps.name, ps.params)
            end
        end,
        function()
            -- onComplete: 幕布完全拉开，过渡结束
            transitioning_ = false
        end
    )
end

--- 实际执行切换（内部方法，分两帧执行减少卡顿）
--- 第一帧: 暂停音频 + 销毁旧屏幕
--- 第二帧: 创建新屏幕 + 恢复音频 + 播放音效
local deferredCreate_ = nil  -- { name, params } 延迟到下一帧执行 Create

function ScreenManager.DoSwitch(name, params)
    print("[ScreenManager] DoSwitch: target=" .. name .. " current=" .. currentName_)
    -- 暂停音频，防止 Destroy/Create 阻塞期间音频 buffer 卡顿
    AudioManager.Pause()

    -- 清除 FSC widget 绑定（旧屏幕的 widget 即将被销毁）
    local FSC = require("core.FontStyleConfig")
    FSC.ClearAllBindings()

    -- 销毁旧屏幕
    if currentScreen_ and currentScreen_.Destroy then
        currentScreen_.Destroy()
    end

    -- 清空 overlay 栈，防止旧屏幕残留的 modal/overlay 拦截新屏幕的点击
    local overlayStack = UI.GetOverlayStack()
    while #overlayStack > 0 do
        UI.PopOverlay(nil)
    end

    -- 应用 UI 缩放设置
    Settings.ApplyScale()

    -- 立即更新 currentName_，防止快速连点时同名跳过失效
    -- （DoDeferredCreate 中会再次赋值，幂等无副作用）
    currentName_ = name

    -- 延迟 Create 到下一帧，分散单帧负载
    deferredCreate_ = { name = name, params = params }
    print("[ScreenManager] DoSwitch: deferredCreate_ set for " .. name)
end

--- 延迟创建新屏幕（由 Update 在下一帧调用）
function ScreenManager.DoDeferredCreate(dc)
    local name = dc.name
    local params = dc.params
    print("[ScreenManager] DoDeferredCreate: creating screen '" .. name .. "'")

    -- 创建新屏幕
    currentName_ = name
    currentScreen_ = screens_[name]
    if not currentScreen_ then
        print("[ScreenManager] ERROR: Screen not found: " .. name)
        AudioManager.Resume()
        return
    end

    local ok, widget = pcall(currentScreen_.Create, params)
    if not ok then
        print("[ScreenManager] ERROR: Screen.Create('" .. name .. "') failed: " .. tostring(widget))
        AudioManager.Resume()
        return
    end
    if widget then
        -- 在 Destroy 旧 root 之前，先将 PerfMonitor 从旧 root 摘除，
        -- 否则 UI.SetRoot(_, true) 递归 Destroy 旧 root 时会连带销毁
        -- PerfMonitor 的 hudRoot_，导致后续 AddChild 访问已释放的 Yoga 节点崩溃。
        if PerfMonitor.IsInitialized() then
            PerfMonitor.Detach()
        end

        -- 新屏幕直接以 opacity=1 创建（被黑幕遮住，幕布拉开时自然露出）
        rootWidget_ = widget
        UI.SetRoot(rootWidget_, true)

        -- 迁移性能监控浮层到新屏幕
        if PerfMonitor.IsInitialized() then
            PerfMonitor.AttachTo(rootWidget_)
        end
    end

    -- 恢复音频 + 播放过渡音效（阻塞已结束，音频不会卡顿）
    AudioManager.Resume()
    AudioManager.PlaySFX(AudioManager.SFX.SCREEN_WHOOSH, 0.35)
end

--- 每帧更新
---@param dt number
function ScreenManager.Update(dt)
    -- DataOverride 防抖保存
    local DataOverride = require("core.DataOverride")
    DataOverride.Update(dt)

    -- 延迟创建：DoSwitch 第一帧销毁完成后，第二帧执行 Create
    if deferredCreate_ then
        local dc = deferredCreate_
        deferredCreate_ = nil
        ScreenManager.DoDeferredCreate(dc)
        return
    end

    if currentScreen_ and currentScreen_.Update then
        currentScreen_.Update(dt)
    end
end

--- 重启当前屏幕（同屏重载，绕过同名跳过检测）
---@param params table|nil 传递给 Create 的参数
function ScreenManager.Restart(params)
    local name = currentName_
    if name == "" then return end
    print("[ScreenManager] Restart: " .. name)

    if transitioning_ then
        pendingSwitch_ = { name = name, params = params }
        return
    end

    transitioning_ = true
    pendingSwitch_ = { name = name, params = params }

    -- 启动菱形虹膜合拢动画
    ScreenTransition.Start(
        function()
            -- onMidpoint: 画面全黑，执行切换
            if currentScreen_ and currentScreen_.WillHide then
                currentScreen_.WillHide()
            end
            local ps = pendingSwitch_
            pendingSwitch_ = nil
            if ps then
                ScreenManager.DoSwitch(ps.name, ps.params)
            end
        end,
        function()
            -- onComplete: 过渡结束
            transitioning_ = false
        end
    )
end

--- 获取当前屏幕名
---@return string
function ScreenManager.GetCurrent()
    return currentName_
end

return ScreenManager
