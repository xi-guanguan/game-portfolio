-- ============================================================================
-- rendering/InputHandler.lua
-- 地图输入处理（从 main.lua 提取）
-- P4: 拖拽平移 + 点选兵种 + 调兵
-- Q5b Mode C: 未选兵拖=平移，选了兵点=部署
-- ============================================================================

local RC    = require("rendering.RenderConfig")
local CP    = require("rendering.CommandPanel")
local CMR   = require("rendering.CrossMapRenderer")
local MA    = require("rendering.MechanismAdapter")
local URR   = require("rendering.UnitRenderer")
local HUD   = require("rendering.BattleHUD")
local SFX   = require("rendering.SFXManager")
local OTL   = require("rendering.OverlayTalentList")
local OPP   = require("rendering.OverlayPersonality")
local OMS   = require("rendering.OverlayMilestones")
local SCard = require("rendering.ShareCard")
local DP    = require("debug.DevPanel")
local UI    = require("urhox-libs/UI")

local SM = MA.SM

local InputHandler = {}

--- 共享可变状态表（由 main.lua 传入）
---@type table
local G = nil

function InputHandler.init(gameState)
    G = gameState
end

-- ============================================================================
-- 常量 & 状态变量
-- ============================================================================

--- 允许地图交互的状态集合
local MAP_INTERACT_STATES = {
    DEPLOY     = true,
    BATTLE     = true,
    WAVE_CLEAR = true,
}

--- 拖拽/点击状态机
local drag_ = {
    active   = false,   -- 是否正在按住
    dragging = false,   -- 是否已判定为拖拽（移动超过死区）
    startLx  = 0,       -- 按下时的逻辑坐标
    startLy  = 0,
    inPanel  = false,   -- 按下点是否在面板内
}
local DRAG_DEAD_ZONE = 5  -- 点击/拖拽判定死区（逻辑像素）

--- 触摸防抖：防止移动端触摸+模拟鼠标双重触发（P4-A2 fix）
local gameTime_ = 0            -- 累积运行时间（秒），由 HandleMapInput 递增
local lastTouchTime_ = -1      -- 上次触摸事件的 gameTime_
local TOUCH_MOUSE_GUARD = 0.4  -- 触摸后忽略鼠标事件的时间窗口（秒）

--- DEV-2: 小地图拖拽状态
local minimapDrag_ = false  -- 是否正在拖拽小地图

--- 双指缩放状态
local pinch_ = {
    active   = false,
    lastDist = 0,       -- 上一帧两指间距
}

--- RTS 框选模式
local selectMode_ = false        -- 是否处于框选模式（由按钮切换）
local boxSelect_ = {
    dragging    = false,          -- 正在拖拽画框
    startLx     = 0,              -- 框选起点（屏幕逻辑坐标）
    startLy     = 0,
    endLx       = 0,              -- 框选终点
    endLy       = 0,
    selectedIds = {},             -- 已选中的单位 ID 列表
    hasSelection = false,         -- 是否有有效选中
}

-- ============================================================================
-- 内部辅助函数
-- ============================================================================

--- 判断逻辑坐标是否在底部面板区域内
---@param lx number 逻辑 X
---@param ly number 逻辑 Y
---@return boolean
local function isInPanel(lx, ly)
    return CP.isInPanel(ly, G.logicalH)
end

--- 检查屏幕坐标是否命中框选按钮
---@param lx number 逻辑坐标 X
---@param ly number 逻辑坐标 Y
---@return boolean
local function hitSelectButton(lx, ly)
    local btnW, btnH = 36, 36
    local btnX = 8
    local gameAreaH = G.logicalH - RC.LAYOUT.PANEL_H
    local btnY = gameAreaH - btnH - 8
    return lx >= btnX and lx <= btnX + btnW and ly >= btnY and ly <= btnY + btnH
end

--- 执行框选：计算屏幕矩形内的我方单位 ID
---@param x1 number 屏幕矩形左上 X（逻辑坐标）
---@param y1 number 屏幕矩形左上 Y
---@param x2 number 屏幕矩形右下 X
---@param y2 number 屏幕矩形右下 Y
---@return table unitIds 选中的单位 ID 数组
local function computeBoxSelection(x1, y1, x2, y2)
    local ids = {}
    local units = MA.getPlayerUnits()
    local vpOx, vpOy = CMR.getViewportOffset()
    local zoom = CMR.getZoom()

    -- 屏幕矩形归一化
    local sx1, sy1 = math.min(x1, x2), math.min(y1, y2)
    local sx2, sy2 = math.max(x1, x2), math.max(y1, y2)

    for _, u in ipairs(units) do
        if u.alive then
            -- 地图坐标 → 屏幕坐标
            local sx = (u.x - vpOx) * zoom
            local sy = (u.y - vpOy) * zoom
            if sx >= sx1 and sx <= sx2 and sy >= sy1 and sy <= sy2 then
                table.insert(ids, u.id)
            end
        end
    end
    return ids
end

--- 在地图坐标上命中测试我方单位
---@param mapX number
---@param mapY number
---@return table|nil unit 命中的单位
local function hitTestPlayerUnit(mapX, mapY)
    local units = MA.getPlayerUnits()
    local hitR = RC.UNIT.COLLISION_R + 10  -- 碰撞半径+容错
    local bestDist = hitR
    local bestUnit = nil
    for _, u in ipairs(units) do
        if u.alive ~= false and (u.hp or 0) > 0 then
            local dx = mapX - u.x
            local dy = mapY - u.y
            local dist = math.sqrt(dx * dx + dy * dy)
            if dist < bestDist then
                bestDist = dist
                bestUnit = u
            end
        end
    end
    return bestUnit
end

--- 统一设置选中兵种（同步 CP + URR）
---@param mbtiType string|nil
local function setSelectedUnit(mbtiType)
    CP.setSelectedUnit(mbtiType)
    URR.setSelectedType(mbtiType)
    if mbtiType then
        SFX.play("btn_click", 0.4)  -- 选兵确认音（区别于 deploy 部署音）
    end
end

--- 处理地图点击（非拖拽的短按）
---@param lx number 点击位置（逻辑坐标）
---@param ly number
local function handleMapTap(lx, ly)
    -- 屏幕坐标 → 地图坐标（画布左上角 = 0,0）
    local mapX, mapY = CMR.screenToMap(lx, ly, 0, 0)
    local selected = CP.getSelectedUnit()

    -- 命中测试：是否点到了某个兵种
    local hitUnit = hitTestPlayerUnit(mapX, mapY)

    if hitUnit then
        if selected == hitUnit.type then
            -- 再次点击已选中 → 取消选中
            setSelectedUnit(nil)
            print("[Input] Deselect: " .. hitUnit.type)
        else
            -- 选中新兵种
            setSelectedUnit(hitUnit.type)
            print("[Input] Select: " .. hitUnit.type)
        end
    elseif selected then
        -- 已选中 + 点击空白 → 调兵到目标
        if CMR.isInCross(mapX, mapY) then
            MA.deployUnit(selected, mapX, mapY)
            HUD.showToast(string.format("%s → 部署", selected))
            SFX.play("deploy", 0.5)
            print(string.format("[Input] Deploy %s → (%.0f, %.0f)", selected, mapX, mapY))
            -- 调兵后保持选中（连续调兵），P4 设计允许
        else
            -- 点击十字外 → 取消选中
            setSelectedUnit(nil)
            print("[Input] Deselect (outside cross)")
        end
    end
    -- 未选中 + 点击空白 → 什么也不做
end

--- 处理底部面板点击（委托给 CP.hitTest）
---@param lx number 点击位置（逻辑坐标）
---@param ly number
local function handlePanelTap(lx, ly)
    local hit = CP.hitTest(lx, ly, G.logicalW, G.logicalH)
    if not hit then return end

    if hit.zone == "minimap" then
        -- 小地图点击 → 视口跳转到对应位置
        local targetOx = hit.normX * RC.MAP.TOTAL_W - G.logicalW / 2
        local targetOy = hit.normY * RC.MAP.TOTAL_H - G.logicalH / 2
        local vpOx, vpOy = CMR.getViewportOffset()
        CMR.panViewport(targetOx - vpOx, targetOy - vpOy, G.logicalW, G.logicalH)
        print(string.format("[Input] Minimap jump → (%.0f, %.0f)", targetOx, targetOy))

    elseif hit.zone == "quickbar" and hit.mbtiType then
        -- 选兵栏头像点击 → 选中/取消 + 视口跳转
        local current = CP.getSelectedUnit()
        if current == hit.mbtiType then
            setSelectedUnit(nil)
            print("[Input] Quickbar deselect: " .. hit.mbtiType)
        else
            setSelectedUnit(hit.mbtiType)
            -- 跳转视口到该兵种位置
            local units = MA.getPlayerUnits()
            for _, u in ipairs(units) do
                if u.type == hit.mbtiType then
                    local vpOx, vpOy = CMR.getViewportOffset()
                    local targetOx = u.x - G.logicalW / 2
                    local targetOy = u.y - G.logicalH / 2
                    CMR.panViewport(targetOx - vpOx, targetOy - vpOy, G.logicalW, G.logicalH)
                    break
                end
            end
            print("[Input] Quickbar select: " .. hit.mbtiType)
        end

    elseif hit.zone == "talent" then
        OTL.toggle()

    elseif hit.zone == "personality" then
        OPP.toggle()

    elseif hit.zone == "milestone" then
        OMS.toggle()
    end
end

-- ============================================================================
-- 公开 API
-- ============================================================================

--- 清除框选
function InputHandler.clearBoxSelection()
    boxSelect_.selectedIds = {}
    boxSelect_.hasSelection = false
    boxSelect_.dragging = false
end

--- 清除框选模式
function InputHandler.clearSelectMode()
    selectMode_ = false
end

--- 绘制框选 overlay（框选矩形 + 已选中单位高亮 + 框选按钮）
---@param nvg NVGContextWrapper
---@param layoutW number
---@param layoutH number
function InputHandler.drawBoxSelectOverlay(nvg, layoutW, layoutH)
    local gameAreaH = layoutH - RC.LAYOUT.PANEL_H

    -- ── 框选模式按钮（底部面板上方，左侧，远离右上安全区）──
    local btnW, btnH = 36, 36
    local btnX = 8
    local btnY = gameAreaH - btnH - 8
    local btnActive = selectMode_

    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, btnX, btnY, btnW, btnH, 8)
    nvgFillColor(nvg, nvgRGBA(
        btnActive and 60 or 30,
        btnActive and 140 or 40,
        btnActive and 220 or 60,
        btnActive and 220 or 160
    ))
    nvgFill(nvg)
    nvgStrokeColor(nvg, nvgRGBA(180, 200, 255, btnActive and 255 or 100))
    nvgStrokeWidth(nvg, btnActive and 2.0 or 1.0)
    nvgStroke(nvg)

    -- 框选图标：虚线矩形
    local iconMargin = 8
    local ix, iy = btnX + iconMargin, btnY + iconMargin
    local iw, ih = btnW - iconMargin * 2, btnH - iconMargin * 2
    nvgBeginPath(nvg)
    nvgRect(nvg, ix, iy, iw, ih)
    nvgStrokeColor(nvg, nvgRGBA(255, 255, 255, btnActive and 255 or 180))
    nvgStrokeWidth(nvg, 1.5)
    nvgStroke(nvg)
    -- 四角加粗标记
    local cornerL = 4
    nvgBeginPath(nvg)
    -- 左上
    nvgMoveTo(nvg, ix, iy + cornerL); nvgLineTo(nvg, ix, iy); nvgLineTo(nvg, ix + cornerL, iy)
    -- 右上
    nvgMoveTo(nvg, ix + iw - cornerL, iy); nvgLineTo(nvg, ix + iw, iy); nvgLineTo(nvg, ix + iw, iy + cornerL)
    -- 右下
    nvgMoveTo(nvg, ix + iw, iy + ih - cornerL); nvgLineTo(nvg, ix + iw, iy + ih); nvgLineTo(nvg, ix + iw - cornerL, iy + ih)
    -- 左下
    nvgMoveTo(nvg, ix + cornerL, iy + ih); nvgLineTo(nvg, ix, iy + ih); nvgLineTo(nvg, ix, iy + ih - cornerL)
    nvgStrokeColor(nvg, nvgRGBA(255, 255, 255, btnActive and 255 or 200))
    nvgStrokeWidth(nvg, 2.5)
    nvgStroke(nvg)

    -- ── 框选矩形（拖拽中绘制）──
    if boxSelect_.dragging then
        local x1 = math.min(boxSelect_.startLx, boxSelect_.endLx)
        local y1 = math.min(boxSelect_.startLy, boxSelect_.endLy)
        local x2 = math.max(boxSelect_.startLx, boxSelect_.endLx)
        local y2 = math.max(boxSelect_.startLy, boxSelect_.endLy)

        -- 半透明填充
        nvgBeginPath(nvg)
        nvgRect(nvg, x1, y1, x2 - x1, y2 - y1)
        nvgFillColor(nvg, nvgRGBA(60, 160, 255, 30))
        nvgFill(nvg)
        -- 边框
        nvgStrokeColor(nvg, nvgRGBA(80, 180, 255, 200))
        nvgStrokeWidth(nvg, 1.5)
        nvgStroke(nvg)
    end

    -- ── 已选中单位高亮（在地图坐标空间画圈）──
    if boxSelect_.hasSelection and #boxSelect_.selectedIds > 0 then
        local idSet = {}
        for _, id in ipairs(boxSelect_.selectedIds) do idSet[id] = true end

        local units = MA.getPlayerUnits()
        local vpOx, vpOy = CMR.getViewportOffset()
        local zoom = CMR.getZoom()

        for _, u in ipairs(units) do
            if u.alive and idSet[u.id] then
                -- 地图坐标 → 屏幕坐标
                local sx = (u.x - vpOx) * zoom
                local sy = (u.y - vpOy) * zoom
                -- 只在游戏区域内绘制
                if sy < gameAreaH then
                    local r = RC.UNIT.COLLISION_R * zoom
                    nvgBeginPath(nvg)
                    nvgCircle(nvg, sx, sy, r + 4)
                    nvgStrokeColor(nvg, nvgRGBA(80, 200, 255, 200))
                    nvgStrokeWidth(nvg, 2.0)
                    nvgStroke(nvg)

                    -- 底部小圈选中标记
                    nvgBeginPath(nvg)
                    nvgCircle(nvg, sx, sy + r + 2, 3)
                    nvgFillColor(nvg, nvgRGBA(80, 200, 255, 255))
                    nvgFill(nvg)
                end
            end
        end

        -- 选中数量提示（按钮右侧）
        nvgFontFace(nvg, UI.Theme.FontFace("sans", "normal"))
        nvgFontSize(nvg, UI.Theme.FontSize(10))
        nvgTextAlign(nvg, NVG_ALIGN_LEFT + NVG_ALIGN_MIDDLE)
        nvgFillColor(nvg, nvgRGBA(80, 200, 255, 255))
        nvgText(nvg, btnX + btnW + 6, btnY + btnH / 2,
            string.format("×%d", #boxSelect_.selectedIds))
    end
end

--- 主输入处理（每帧调用）
---@param dt number 帧时间步长
function InputHandler.HandleMapInput(dt)
    -- 累积运行时间，用于触摸防抖
    gameTime_ = gameTime_ + dt  -- P4-A2

    local subState = MA.getRenderSubState and MA.getRenderSubState() or ""
    if not MAP_INTERACT_STATES[subState] then
        drag_.active = false
        -- 离开战斗相关状态时自动清除暂停
        if G.paused then
            G.paused = false
            local pm = G.uiRoot and G.uiRoot:FindById("pause_menu")
            if pm then pm:SetVisible(false) end
        end
        return
    end

    -- ── 获取当前指针状态（触摸优先，否则鼠标）──
    local pressed = false   -- 当前帧是否按住
    local lx, ly = 0, 0    -- 当前逻辑坐标
    local dx, dy = 0, 0    -- 帧间移动量（逻辑像素）

    local numTouches = input:GetNumTouches()
    if numTouches > 0 then
        local touch = input:GetTouch(0)
        lx = touch.position.x / G.uiScale
        ly = touch.position.y / G.uiScale
        dx = touch.delta.x / G.uiScale
        dy = touch.delta.y / G.uiScale
        pressed = true
        lastTouchTime_ = gameTime_  -- P4-A2: 记录触摸时间
    elseif (gameTime_ - lastTouchTime_) < TOUCH_MOUSE_GUARD then
        -- P4-A2: 触摸事件刚结束，忽略模拟鼠标事件，防止面板双重触发
        pressed = false
    else
        if input:GetMouseButtonDown(MOUSEB_LEFT) then
            local pos = input:GetMousePosition()
            local px, py = pos.x, pos.y
            -- BUG-3 fix: 鼠标超出窗口范围时视为未按下，避免拖出屏幕后回来仍判定按着
            local physW = graphics:GetWidth()
            local physH = graphics:GetHeight()
            if px < 0 or py < 0 or px >= physW or py >= physH then
                pressed = false
            else
                lx = px / G.uiScale
                ly = py / G.uiScale
                local move = input:GetMouseMove()
                dx = move.x / G.uiScale
                dy = move.y / G.uiScale
                pressed = true
            end
        end
    end

    -- ── 缩放处理（滚轮 + 双指捏合）──
    local gameAreaH = G.logicalH - RC.LAYOUT.PANEL_H

    -- 鼠标滚轮缩放（钳制单帧增量，避免一帧跳到极值）
    local wheel = input:GetMouseMoveWheel()
    if wheel ~= 0 then
        -- BUG-4 fix: 钳制wheel值到[-1,1]，避免高DPI鼠标或累积值导致瞬间跳到极值
        wheel = math.max(-1, math.min(1, wheel))
        local pos = input:GetMousePosition()
        local focusX = pos.x / G.uiScale
        local focusY = pos.y / G.uiScale
        local curZoom = CMR.getZoom()
        CMR.setZoom(curZoom * (1 + wheel * 0.15), focusX, focusY, G.logicalW, gameAreaH)
    end

    -- 双指缩放
    if numTouches >= 2 then
        local t0 = input:GetTouch(0)
        local t1 = input:GetTouch(1)
        local ax, ay = t0.position.x / G.uiScale, t0.position.y / G.uiScale
        local bx, by = t1.position.x / G.uiScale, t1.position.y / G.uiScale
        local dist = math.sqrt((bx - ax) * (bx - ax) + (by - ay) * (by - ay))

        if pinch_.active and pinch_.lastDist > 10 then
            local ratio = dist / pinch_.lastDist
            local midX = (ax + bx) * 0.5
            local midY = (ay + by) * 0.5
            local curZoom = CMR.getZoom()
            CMR.setZoom(curZoom * ratio, midX, midY, G.logicalW, gameAreaH)
        end
        pinch_.active = true
        pinch_.lastDist = dist
    else
        pinch_.active = false
    end

    -- ── 状态机 ──
    if pressed and not drag_.active then
        -- 按下瞬间：记录起始
        drag_.active = true
        drag_.dragging = false
        drag_.startLx = lx
        drag_.startLy = ly
        drag_.inPanel = isInPanel(lx, ly)
        -- DEV-2: 检测小地图区域 → 立即启动小地图拖拽
        minimapDrag_ = false
        if drag_.inPanel then
            local hit = CP.hitTest(lx, ly, G.logicalW, G.logicalH)
            if hit and hit.zone == "minimap" then
                minimapDrag_ = true
                -- 立即跳转到按下位置
                local targetOx = hit.normX * RC.MAP.TOTAL_W - G.logicalW / 2
                local targetOy = hit.normY * RC.MAP.TOTAL_H - G.logicalH / 2
                local vpOx, vpOy = CMR.getViewportOffset()
                CMR.panViewport(targetOx - vpOx, targetOy - vpOy, G.logicalW, G.logicalH)
            end
        end

    elseif pressed and drag_.active then
        -- 按住持续中
        if not drag_.dragging then
            -- 检查是否超过死区
            local totalDx = lx - drag_.startLx
            local totalDy = ly - drag_.startLy
            if math.abs(totalDx) > DRAG_DEAD_ZONE or math.abs(totalDy) > DRAG_DEAD_ZONE then
                drag_.dragging = true
                -- 框选模式 + 在地图区域开始 → 启动框选拖拽
                if selectMode_ and not drag_.inPanel then
                    boxSelect_.dragging = true
                    boxSelect_.startLx = drag_.startLx
                    boxSelect_.startLy = drag_.startLy
                    boxSelect_.endLx = lx
                    boxSelect_.endLy = ly
                end
            end
        end

        -- 更新拖拽位置
        -- DEV-2: 小地图拖拽 → 连续更新视口
        if minimapDrag_ then
            local nx, ny = CP.getMinimapNormPos(lx, ly, G.logicalW, G.logicalH)
            local targetOx = nx * RC.MAP.TOTAL_W - G.logicalW / 2
            local targetOy = ny * RC.MAP.TOTAL_H - G.logicalH / 2
            local vpOx, vpOy = CMR.getViewportOffset()
            CMR.panViewport(targetOx - vpOx, targetOy - vpOy, G.logicalW, G.logicalH)
        elseif boxSelect_.dragging then
            boxSelect_.endLx = lx
            boxSelect_.endLy = ly
        elseif drag_.dragging and not drag_.inPanel and not OTL.isOpen() and not OPP.isOpen() and not OMS.isOpen() and not SCard.isOpen() then
            -- 普通拖拽 → 平移视口
            if math.abs(dx) > 0.1 or math.abs(dy) > 0.1 then
                CMR.panViewport(-dx, -dy, G.logicalW, gameAreaH)
            end
        end

    elseif not pressed and drag_.active then
        -- 释放
        drag_.active = false

        -- DEV-2: 小地图拖拽释放
        if minimapDrag_ then
            minimapDrag_ = false
            drag_.dragging = false
            return  -- 小地图拖拽不触发后续点击/框选逻辑
        end

        if boxSelect_.dragging then
            -- 框选释放 → 计算选中单位
            boxSelect_.dragging = false
            local ids = computeBoxSelection(
                boxSelect_.startLx, boxSelect_.startLy,
                boxSelect_.endLx, boxSelect_.endLy
            )
            if #ids > 0 then
                boxSelect_.selectedIds = ids
                boxSelect_.hasSelection = true
                HUD.showToast(string.format("选中 %d 个单位", #ids))
                SFX.play("btn_click", 0.3)
                print(string.format("[Input] Box-selected %d units", #ids))
            else
                InputHandler.clearBoxSelection()
            end

        elseif not drag_.dragging then
            -- 点击！

            -- ── 暂停状态：由 UI 暂停菜单处理恢复，此处跳过其他点击 ──
            if G.paused then
                drag_.active = false
                return
            end

            -- ── 暂停按钮 hitTest（DevPanel 右侧，左上角）──
            do
                local subSt = MA.getRenderSubState and MA.getRenderSubState() or ""
                if subSt == "BATTLE" or subSt == "WAVE_CLEAR" or subSt == "DEPLOY" then
                    local pbtnX, pbtnY, pbtnW, pbtnH = 60, 40, 32, 22
                    if drag_.startLx >= pbtnX and drag_.startLx <= pbtnX + pbtnW
                    and drag_.startLy >= pbtnY and drag_.startLy <= pbtnY + pbtnH then
                        G.paused = true
                        local pm = G.uiRoot and G.uiRoot:FindById("pause_menu")
                        if pm then pm:SetVisible(true) end
                        SFX.play("btn_click", 0.3)
                        print("[Main] Game paused")
                        drag_.active = false
                        return
                    end
                end
            end

            -- ── 开发者面板 hitTest（优先级最高，拦截后不继续处理其他逻辑）──
            local devAction = DP.hitTest(drag_.startLx, drag_.startLy)
            if devAction == DP.ACTIONS.TOGGLE then
                DP.toggle()
            elseif devAction == DP.ACTIONS.CLEAR then
                MA.Dev.clearEnemies()
                HUD.showToast("已清场 → 进入波间阶段")
                print("[Dev] clearEnemies triggered")
            elseif devAction == DP.ACTIONS.SKIP_WAVE then
                MA.Dev.clearEnemies()
                MA.Dev.requestSkipWave()
                HUD.showToast("跳波 → 直接下一波")
                print("[Dev] skipWave triggered")
            elseif devAction == DP.ACTIONS.SAVE then
                MA.saveGame({ endlessMode = G.endlessMode }, function(ok, msg)
                    HUD.showToast(ok and "手动存档成功" or "存档失败: " .. tostring(msg))
                    print(string.format("[Dev] Manual save: %s (%s)", ok and "OK" or "FAIL", tostring(msg)))
                end)
            elseif devAction == DP.ACTIONS.LOAD then
                HUD.showToast("读档中...")
                G.isLoadingGame = true
                SM.transition(MA.STATES.GAME_INIT)
                print("[Dev] Manual load triggered → GAME_INIT")
            elseif devAction == DP.ACTIONS.DEL_SAVE then
                MA.deleteSave()
                HUD.showToast("存档已删除")
                print("[Dev] Save deleted")
            elseif MA.getRenderSubState() == "DEPLOY" and not isInPanel(drag_.startLx, drag_.startLy) then
                -- DEPLOY 状态点击地图任意位置 → 开始战斗
                SFX.play("btn_click", 0.5)
                SM.transition(MA.STATES.BATTLE, { skipWaveStart = true })
                print("[Input] Start battle (map tap)")

            elseif hitSelectButton(drag_.startLx, drag_.startLy) then
                -- 点击框选按钮 → 切换模式
                selectMode_ = not selectMode_
                if not selectMode_ then InputHandler.clearBoxSelection() end
                SFX.play("btn_click", 0.3)
                HUD.showToast(selectMode_ and "框选模式" or "普通模式")
                print("[Input] Select mode: " .. tostring(selectMode_))

            elseif OTL.isOpen() then
                OTL.close()
            elseif OPP.isOpen() then
                OPP.close()
            elseif OMS.isOpen() then
                OMS.close()
            elseif SCard.isOpen() then
                SCard.close()
            elseif drag_.inPanel then
                handlePanelTap(drag_.startLx, drag_.startLy)

            elseif boxSelect_.hasSelection and not isInPanel(drag_.startLx, drag_.startLy) then
                -- 已有框选 + 点击地图 → 命令选中单位移动到目标
                local mapX, mapY = CMR.screenToMap(drag_.startLx, drag_.startLy, 0, 0)
                if CMR.isInCross(mapX, mapY) then
                    local moved = MA.moveUnits(boxSelect_.selectedIds, mapX, mapY)
                    HUD.showToast(string.format("%d 个单位出发", moved))
                    SFX.play("deploy", 0.5)
                    print(string.format("[Input] Move %d units → (%.0f, %.0f)",
                        moved, mapX, mapY))
                    InputHandler.clearBoxSelection()
                    -- 自动退出框选模式
                    selectMode_ = false
                else
                    -- BUG-5 fix: 点击十字外无效区域 → 取消框选模式
                    InputHandler.clearBoxSelection()
                    selectMode_ = false
                    HUD.showToast("取消框选")
                end
            elseif selectMode_ and not isInPanel(drag_.startLx, drag_.startLy) then
                -- BUG-5 fix: 框选模式下点击无效区域（非十字区域内且非面板）→ 取消
                local mapX, mapY = CMR.screenToMap(drag_.startLx, drag_.startLy, 0, 0)
                if not CMR.isInCross(mapX, mapY) then
                    selectMode_ = false
                    InputHandler.clearBoxSelection()
                    HUD.showToast("取消框选")
                else
                    handleMapTap(drag_.startLx, drag_.startLy)
                end
            else
                handleMapTap(drag_.startLx, drag_.startLy)
            end
        end
        drag_.dragging = false
    end
end

return InputHandler
