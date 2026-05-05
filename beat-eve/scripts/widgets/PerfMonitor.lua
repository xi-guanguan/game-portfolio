-- ============================================================================
-- PerfMonitor - 开发者模式性能监控浮层
-- 全局 HUD，实时显示 FPS、内存、DrawCall 等关键指标
-- 仅 GM 模式下可用，可在任何屏幕开关
-- ============================================================================

local UI = require("urhox-libs/UI")
local Profiler = require("urhox-libs/Profiler/Profiler")
local ProfilerUI = require("urhox-libs/Profiler/ProfilerUI")

local PerfMonitor = {}

-- 状态
local initialized_ = false
local hudVisible_ = false
local profilerVisible_ = false
local hudRoot_ = nil        ---@type Widget|nil
local profilerUI_ = nil     ---@type ProfilerUI|nil
local profilerWidget_ = nil ---@type Widget|nil
local updateTimer_ = 0
local UPDATE_INTERVAL = 0.5  -- 0.5 秒刷新一次

-- dt 累加 vs 墙钟诊断
local dtAccum_ = 0           -- dt 累加值
local wallStart_ = 0         -- 启动时的墙钟基准

-- 缓存的 label 引用
local labels_ = {}

-- ============================================================================
-- 格式化工具
-- ============================================================================

local function FormatBytes(bytes)
    if bytes < 1024 then
        return string.format("%.0fB", bytes)
    elseif bytes < 1024 * 1024 then
        return string.format("%.1fKB", bytes / 1024)
    else
        return string.format("%.1fMB", bytes / (1024 * 1024))
    end
end

local function FPSColor(fps)
    if fps >= 55 then return { 80, 220, 120, 255 } end
    if fps >= 30 then return { 255, 200, 60, 255 } end
    return { 255, 80, 80, 255 }
end

-- ============================================================================
-- HUD 构建
-- ============================================================================

local function BuildHUD()
    local rowH = 16
    local fontSize = 10
    local labelW = 48
    local valueW = 72
    local dimColor = { 160, 160, 180, 200 }
    local valColor = { 220, 220, 240, 255 }

    local function StatRow(id, label)
        return UI.Panel {
            flexDirection = "row", alignItems = "center", gap = 4,
            height = rowH, width = "100%",
            children = {
                UI.Label {
                    text = label, fontSize = fontSize, fontFamily = "sans", fontColor = dimColor,
                    width = labelW, textAlign = "right",
                },
                UI.Label {
                    id = "perf_val_" .. id,
                    text = "--", fontSize = fontSize, fontFamily = "sans", fontColor = valColor,
                    width = valueW,
                },
            },
        }
    end

    hudRoot_ = UI.Panel {
        id = "perfMonitorHUD",
        position = "absolute",
        top = 86, left = 6,
        width = 140,
        backgroundColor = { 10, 10, 20, 180 },
        borderRadius = 6,
        borderWidth = 1, borderColor = { 60, 60, 80, 100 },
        paddingVertical = 4, paddingHorizontal = 6,
        gap = 1,
        zIndex = 9999,
        pointerEvents = "none",
        children = {
            -- FPS 大字
            UI.Panel {
                flexDirection = "row", alignItems = "center", gap = 4,
                height = 20, width = "100%",
                children = {
                    UI.Label {
                        id = "perf_fps",
                        text = "-- FPS", fontSize = 13, fontFamily = "sans", fontWeight = "bold",
                        fontColor = { 80, 220, 120, 255 },
                        flex = 1,
                    },
                    UI.Label {
                        id = "perf_frametime",
                        text = "--ms", fontSize = 9, fontFamily = "sans",
                        fontColor = dimColor,
                    },
                },
            },
            -- 分隔
            UI.Panel { width = "100%", height = 1, backgroundColor = { 60, 60, 80, 60 } },
            -- 指标行
            StatRow("lua_mem",   "Lua"),
            StatRow("res_mem",   "Res"),
            StatRow("batches",   "Batch"),
            StatRow("prims",     "Prim"),
            StatRow("geoms",     "Geom"),
            -- 分隔
            UI.Panel { width = "100%", height = 1, backgroundColor = { 60, 60, 80, 60 } },
            -- dt vs 墙钟诊断
            StatRow("speed",     "Speed"),
        },
    }

    -- 缓存引用
    labels_.fps = hudRoot_:FindById("perf_fps")
    labels_.frametime = hudRoot_:FindById("perf_frametime")
    labels_.lua_mem = hudRoot_:FindById("perf_val_lua_mem")
    labels_.res_mem = hudRoot_:FindById("perf_val_res_mem")
    labels_.batches = hudRoot_:FindById("perf_val_batches")
    labels_.prims = hudRoot_:FindById("perf_val_prims")
    labels_.geoms = hudRoot_:FindById("perf_val_geoms")
    labels_.speed = hudRoot_:FindById("perf_val_speed")

    return hudRoot_
end

-- ============================================================================
-- 数据刷新
-- ============================================================================

local function RefreshHUD()
    if not hudRoot_ or not hudVisible_ then return end

    -- FPS
    local fps = time:GetFramesPerSecond()
    local dt = time:GetTimeStep()
    if labels_.fps then
        labels_.fps:SetStyle({
            text = string.format("%.0f FPS", fps),
            fontColor = FPSColor(fps),
        })
    end
    if labels_.frametime then
        labels_.frametime:SetStyle({
            text = string.format("%.1fms", dt * 1000),
        })
    end

    -- Lua 内存
    if labels_.lua_mem then
        local luaKB = collectgarbage("count")
        labels_.lua_mem:SetStyle({ text = string.format("%.1fMB", luaKB / 1024) })
    end

    -- 资源缓存内存
    if labels_.res_mem then
        local resBytes = cache:GetTotalMemoryUse()
        labels_.res_mem:SetStyle({ text = FormatBytes(resBytes) })
    end

    -- Draw Calls (batches)
    if labels_.batches then
        labels_.batches:SetStyle({ text = tostring(graphics:GetNumBatches()) })
    end

    -- 三角面
    if labels_.prims then
        local p = graphics:GetNumPrimitives()
        if p >= 1000000 then
            labels_.prims:SetStyle({ text = string.format("%.1fM", p / 1000000) })
        elseif p >= 1000 then
            labels_.prims:SetStyle({ text = string.format("%.1fK", p / 1000) })
        else
            labels_.prims:SetStyle({ text = tostring(p) })
        end
    end

    -- 几何体
    if labels_.geoms then
        local ok, g = pcall(function() return renderer:GetNumGeometries(true) end)
        labels_.geoms:SetStyle({ text = ok and tostring(g) or "N/A" })
    end

    -- Speed: dt累加 / 墙钟时间，正常应为 1.00x（滚动窗口）
    if labels_.speed then
        local wallElapsed = time:GetElapsedTime() - wallStart_
        if wallElapsed > 1.0 then
            local ratio = dtAccum_ / wallElapsed
            local color = (ratio > 0.9 and ratio < 1.1) and { 80, 220, 120, 255 }
                          or (ratio > 0.7) and { 255, 200, 60, 255 }
                          or { 255, 80, 80, 255 }
            labels_.speed:SetStyle({
                text = string.format("%.2fx", ratio),
                fontColor = color,
            })
            -- 重置窗口，避免历史钳位事件永久拖低比值
            wallStart_ = time:GetElapsedTime()
            dtAccum_ = 0
        else
            labels_.speed:SetStyle({ text = "..." })
        end
    end
end

-- ============================================================================
-- 公共 API
-- ============================================================================

--- 初始化（在 main.lua Start() 中调用，仅 GM 模式）
function PerfMonitor.Init()
    if initialized_ then return end
    initialized_ = true
    wallStart_ = time:GetElapsedTime()
    dtAccum_ = 0
    Profiler:init()
    print("[PerfMonitor] Initialized")
end

--- 每帧更新（在 HandleUpdate 中调用）
---@param dt number
function PerfMonitor.Update(dt)
    if not initialized_ then return end

    -- 累加 dt 用于 speed 诊断
    dtAccum_ = dtAccum_ + dt

    -- 始终记录帧数据供 Profiler 使用
    Profiler:recordFrame(dt)

    -- HUD 刷新节流
    if hudVisible_ then
        updateTimer_ = updateTimer_ + dt
        if updateTimer_ >= UPDATE_INTERVAL then
            updateTimer_ = 0
            RefreshHUD()
        end
    end

    -- ProfilerUI 更新
    if profilerVisible_ and profilerUI_ then
        profilerUI_:update()
    end
end

--- 切换 HUD 显示（小浮层）
---@param parentWidget Widget|nil 挂载的父 Widget（为 nil 时隐藏）
function PerfMonitor.ToggleHUD(parentWidget)
    hudVisible_ = not hudVisible_

    if hudVisible_ then
        if not hudRoot_ then
            BuildHUD()
        end
        if parentWidget and hudRoot_ then
            parentWidget:AddChild(hudRoot_)
            hudRoot_:SetStyle({ visible = true })
            updateTimer_ = UPDATE_INTERVAL  -- 立即刷新
        end
    else
        if hudRoot_ then
            hudRoot_:SetStyle({ visible = false })
        end
    end

    return hudVisible_
end

--- 切换 Profiler 完整面板
---@param parentWidget Widget|nil
function PerfMonitor.ToggleProfiler(parentWidget)
    profilerVisible_ = not profilerVisible_

    if profilerVisible_ then
        if not profilerUI_ then
            profilerUI_ = ProfilerUI:new()
            profilerWidget_ = profilerUI_:build()
        end
        if parentWidget and profilerWidget_ then
            parentWidget:AddChild(profilerWidget_)
        end
        if profilerUI_ then
            profilerUI_:setVisible(true)
        end
    else
        if profilerUI_ then
            profilerUI_:setVisible(false)
        end
    end

    return profilerVisible_
end

--- 获取 HUD 可见状态
---@return boolean
function PerfMonitor.IsHUDVisible()
    return hudVisible_
end

--- 设置 HUD 显示/隐藏（供设置面板调用）
---@param visible boolean
function PerfMonitor.SetHUDVisible(visible)
    if visible == hudVisible_ then return end
    local parent = UI.GetRoot()
    if visible then
        if not hudRoot_ then BuildHUD() end
        if parent and hudRoot_ then
            parent:AddChild(hudRoot_)
            hudRoot_:SetStyle({ visible = true })
            updateTimer_ = UPDATE_INTERVAL
        end
        hudVisible_ = true
    else
        if hudRoot_ then hudRoot_:SetStyle({ visible = false }) end
        hudVisible_ = false
    end
end

--- 获取 Profiler 可见状态
---@return boolean
function PerfMonitor.IsProfilerVisible()
    return profilerVisible_
end

--- 获取 HUD Widget（供 ScreenManager 跨屏幕迁移用）
---@return Widget|nil
function PerfMonitor.GetHUDWidget()
    return hudRoot_
end

--- 获取 Profiler Widget
---@return Widget|nil
function PerfMonitor.GetProfilerWidget()
    return profilerWidget_
end

--- 将 HUD 和 Profiler 挂载到新的父 Widget（屏幕切换时调用）
---@param parentWidget Widget
function PerfMonitor.AttachTo(parentWidget)
    if not parentWidget then return end
    if hudVisible_ and hudRoot_ then
        parentWidget:AddChild(hudRoot_)
        hudRoot_:SetStyle({ visible = true })
    end
    if profilerVisible_ and profilerWidget_ then
        parentWidget:AddChild(profilerWidget_)
        if profilerUI_ then profilerUI_:setVisible(true) end
    end
end

--- 将 HUD/Profiler 从当前父节点摘除（不销毁），屏幕切换前调用
function PerfMonitor.Detach()
    if hudRoot_ and hudRoot_.parent then
        hudRoot_.parent:RemoveChild(hudRoot_)
    end
    if profilerWidget_ and profilerWidget_.parent then
        profilerWidget_.parent:RemoveChild(profilerWidget_)
    end
end

--- 是否已初始化
---@return boolean
function PerfMonitor.IsInitialized()
    return initialized_
end

return PerfMonitor
