-- ============================================================================
-- MapScreen - 竖向网状地图 (v3)
-- 18层随机生成，竖向滚动，NanoVG 连线+节点绘制
-- ============================================================================

local UI = require("urhox-libs/UI")
local ScreenManager = require("core.ScreenManager")
local GameRun = require("core.GameRun")
local MapData = require("data.MapData")
local MapGenerator = require("data.MapGenerator")
local AudioManager = require("core.AudioManager")
local TitleBackgroundWidget = require("widgets.TitleBackgroundWidget")
local MapGraphWidget = require("widgets.MapGraphWidget")
local PauseMenu = require("widgets.PauseMenu")
local EncyclopediaModal = require("widgets.EncyclopediaModal")
local SeedManager = require("core.SeedManager")
local SaveManager = require("core.SaveManager")
local CareerManager = require("core.CareerManager")
local Settings = require("core.Settings")
local CodexUnlock = require("core.CodexUnlock")

local UIEditOverlay = require("widgets.UIEditOverlay")
local MaterialEditOverlay = require("widgets.MaterialEditOverlay")
local DialogueModal = require("widgets.DialogueModal")
local TutorialDialogues = require("data.TutorialDialogues")

local GT = require("core.GameTheme")
local DMPanel = require("widgets.DMPanel")
local ClickExpansionWidget = require("widgets.ClickExpansionWidget")
local FSC = require("core.FontStyleConfig")

FSC.RegisterBatch({
    ["map.legend_title"] = { "sans", 14 },
    ["map.legend_icon"]  = { "sans", 18 },
    ["map.legend_label"] = { "sans", 13 },
    ["map.hp"]           = { "impact", 14 },
    ["map.gold"]         = { "impact", 14 },
    ["map.timer"]        = { "display", 16 },
    ["map.topbar_btn"]   = { "sans", 15 },
    ["map.victory"]      = { "display", 22 },
    ["map.victory_desc"] = { "fun", 14 },
    ["map.victory_hint"] = { "fun", 12 },
    ["map.victory_btn"]  = { "sans", 14 },
    ["map.dev_title"]    = { "sans", 11 },
    ["map.dev_btn"]      = { "sans", 16 },
    ["map.dev_btn_text"] = { "sans", 14 },
    ["map.dev_label"]    = { "sans", 9 },
})

local SFX = AudioManager.SFX

local MapScreen = {}

-- ============================================================================
-- 颜色常量 — 引用 GameTheme 统一色板
-- ============================================================================

local COLORS = GT.screenColors("map")

-- ============================================================================
-- 布局常量（与 MapGraphWidget 保持一致）
-- ============================================================================

local MAP_CONTENT_H = 1920    -- 滚动内容总高度（18层）
local NODE_TOP_PAD = 30       -- 与 MapGraphWidget 的 TOP_PAD 一致
local NODE_BOTTOM_PAD = 30    -- 与 MapGraphWidget 的 BOTTOM_PAD 一致
local NODE_RADIUS = 30
local BTN_SIZE = 70           -- 点击热区大小（匹配放大的节点）

-- ============================================================================
-- 模块状态
-- ============================================================================

---@type Widget|nil
local root_ = nil
local bgWidget_ = nil
local bgImageWidget_ = nil
local graphWidget_ = nil
local scrollView_ = nil
local expansionWidget_ = nil     -- 点击扩散效果
local pendingExpansionNode_ = nil -- 等待扩散完成后进入的节点

-- 地图数据
local mapState_ = {
    map = nil,
    currentLayer = 1,
    currentNodeId = nil,
    completedNodes = {},
    chosenPath = {},
}

-- 动画
local entranceTimer_ = 0
local entranceDone_ = false

-- 滚动动画
local scrollAnim_ = {
    phase = "none",   -- "none" | "delay" | "animating"
    startY = 0,
    targetY = 0,
    elapsed = 0,
    duration = 0,
    delayTimer = 0,
}

-- 是否从节点返回（用于 BGM 判断）
local fromNode_ = false

-- (通关自动返回已移除，玩家手动返回)



-- ============================================================================
-- 节点坐标计算（与 MapGraphWidget 同公式）
-- ============================================================================

local function GetNodeY(layer, totalLayers)
    local usableH = MAP_CONTENT_H - NODE_TOP_PAD - NODE_BOTTOM_PAD
    local t = (layer - 1) / (totalLayers - 1)
    return NODE_TOP_PAD + (1 - t) * usableH
end

-- ============================================================================
-- 节点状态计算
-- ============================================================================

local function ComputeStates()
    local map = mapState_.map
    if not map then return {}, {}, {} end

    local nodeStates = {}
    local completedEdges = {}
    local currentEdges = {}

    for nodeId, _ in pairs(mapState_.completedNodes) do
        nodeStates[nodeId] = "completed"
    end

    for i = 1, #mapState_.chosenPath - 1 do
        local key = mapState_.chosenPath[i] .. "->" .. mapState_.chosenPath[i + 1]
        completedEdges[key] = true
    end

    local currentLayer = mapState_.currentLayer
    if currentLayer == 1 and #mapState_.chosenPath == 0 then
        for _, node in ipairs(map.layers[1].nodes) do
            if not nodeStates[node.id] then
                nodeStates[node.id] = "current"
            end
        end
    elseif #mapState_.chosenPath > 0 then
        local lastNodeId = mapState_.chosenPath[#mapState_.chosenPath]
        local nextIds = MapGenerator.GetNextNodes(map, lastNodeId)
        if #nextIds == 0 and currentLayer <= map.totalLayers then
            -- 安全回退：如果最后节点无后继（数据异常），用 currentLayer 查找可用节点
            print("[MapScreen] WARN: No next nodes for " .. tostring(lastNodeId) .. ", fallback to layer " .. currentLayer)
            for _, node in ipairs(map.layers[currentLayer].nodes) do
                if not mapState_.completedNodes[node.id] then
                    nodeStates[node.id] = "current"
                end
            end
        end
        for _, nid in ipairs(nextIds) do
            if not mapState_.completedNodes[nid] then
                nodeStates[nid] = "current"
                local key = lastNodeId .. "->" .. nid
                currentEdges[key] = true
            end
        end
    end

    for layer = 1, map.totalLayers do
        for _, node in ipairs(map.layers[layer].nodes) do
            if not nodeStates[node.id] then
                nodeStates[node.id] = "locked"
            end
        end
    end

    return nodeStates, completedEdges, currentEdges
end

-- ============================================================================
-- 节点点击
-- ============================================================================

local function OnNodeClicked(node)
    if pendingExpansionNode_ then return end  -- 正在扩散中，忽略重复点击
    local typeDef = MapData.NodeTypes[node.type]
    if not typeDef then return end

    AudioManager.PlaySFX(SFX.UI_CLICK, 0.7)

    -- 直接用 scrollView 布局+滚动偏移计算屏幕坐标（避免嵌套 absolute 在 ScrollView 内坐标不准）
    if expansionWidget_ and scrollView_ and mapState_.map then
        local svl = scrollView_:GetAbsoluteLayout()
        local _, scrollY = scrollView_:GetScroll()
        if svl then
            local totalLayers = mapState_.map.totalLayers
            local nodeY = GetNodeY(node.layer, totalLayers)
            local nodeX = node.x * svl.w
            local screenCx = svl.x + nodeX
            local screenCy = svl.y + nodeY - scrollY
            print(string.format("[MapScreen] Expansion at screen (%.0f, %.0f), nodeY=%.0f, scrollY=%.0f, svl.y=%.0f",
                screenCx, screenCy, nodeY, scrollY, svl.y))
            local typeColor = typeDef.color or { 200, 180, 255, 255 }
            expansionWidget_:Start(screenCx, screenCy, node.type, typeColor)
            pendingExpansionNode_ = node
            return
        end
    end
    -- 兜底：无法获取坐标时直接进入
    MapScreen._EnterNode(node)
end

-- ============================================================================
-- 进入节点 / 完成节点
-- ============================================================================

function MapScreen._EnterNode(node)
    -- 0血检查: 防止死亡状态进入新节点
    if not GameRun.IsAlive() then
        print("[MapScreen] Player has 0 HP, cannot enter node")
        ScreenManager.Switch("title")
        return
    end

    AudioManager.PlaySFX(SFX.NODE_UNLOCK, 0.8)
    MapScreen._SaveState()

    if node.type == "battle" or node.type == "elite" or node.type == "boss" then
        -- 检查是否有缓存的战斗数据（存档恢复后重入同一节点）
        local pending = GameRun.Get("pendingBattle")
        if pending and pending.mapNodeId == node.id then
            print("[MapScreen] Reusing cached battle data for node " .. node.id)
            -- 根据节点类型选择 BGM 和节拍图（自动去重相邻场次）
            local tier = (node.type == "elite") and "elite" or (node.type == "boss") and "boss" or "normal"
            local bgmPath, beatMapPath, audioOffset = AudioManager.GetBattleBGM(tier)
            ScreenManager.Switch("battle_v2", {
                enemyId = pending.enemyId,
                cachedEnemyData = pending.cachedEnemyData,
                cachedLoadout = pending.cachedLoadout,
                cachedPortrait = pending.cachedPortrait,
                cachedGender = pending.cachedGender,
                fromMap = true,
                mapNodeId = node.id,
                mapLayer = node.layer,
                nodeType = node.type,
                devMode = GameRun.Get("devMode") or false,
                bgmPath = bgmPath,
                beatMapPath = beatMapPath,
                audioOffset = audioOffset,
            })
        else
            local enemyId
            if node.type == "boss" then
                local pool = MapData.BossEnemyPool
                enemyId = pool[SeedManager.Random("enemy", 1, #pool)]
            elseif node.type == "elite" then
                local pool = MapData.EliteEnemyPool
                enemyId = pool[SeedManager.Random("enemy", 1, #pool)]
            else
                local pool = MapData.GetNormalEnemies(node.layer)
                enemyId = pool[SeedManager.Random("enemy", 1, #pool)]
            end

            -- 根据节点类型选择 BGM 和节拍图（随机抽取，相邻不重复）
            local tier = (node.type == "elite") and "elite" or (node.type == "boss") and "boss" or "normal"
            local bgmPath, beatMapPath, audioOffset = AudioManager.GetBattleBGM(tier)
            ScreenManager.Switch("battle_v2", {
                enemyId = enemyId,
                fromMap = true,
                mapNodeId = node.id,
                mapLayer = node.layer,
                nodeType = node.type,
                devMode = GameRun.Get("devMode") or false,
                bgmPath = bgmPath,
                beatMapPath = beatMapPath,
                audioOffset = audioOffset,
            })
        end
    elseif node.type == "rest" then
        ScreenManager.Switch("rest", {
            mapNodeId = node.id,
            mapLayer = node.layer,
        })
    elseif node.type == "shop" then
        ScreenManager.Switch("shop", {
            mapNodeId = node.id,
            mapLayer = node.layer,
        })
    elseif node.type == "encounter" then
        -- 问号节点：小概率变成战斗(15%)或商店(10%)，其余正常奇遇
        local roll = SeedManager.Random("event")
        if roll < 0.15 then
            -- 变成普通战斗
            print("[MapScreen] Encounter → surprise battle!")
            local enemies = MapData.GetNormalEnemies(node.layer)
            local enemyId = enemies[SeedManager.Random("enemy", 1, #enemies)]
            local encBgm, encBeatMap, encOffset = AudioManager.GetBattleBGM("normal")
            ScreenManager.Switch("battle_v2", {
                enemyId = enemyId,
                fromMap = true,
                mapNodeId = node.id,
                mapLayer = node.layer,
                nodeType = "battle",
                devMode = GameRun.Get("devMode") or false,
                bgmPath = encBgm,
                beatMapPath = encBeatMap,
                audioOffset = encOffset,
            })
        elseif roll < 0.25 then
            -- 变成商店
            print("[MapScreen] Encounter → surprise shop!")
            ScreenManager.Switch("shop", {
                mapNodeId = node.id,
                mapLayer = node.layer,
            })
        else
            -- 正常奇遇事件
            ScreenManager.Switch("encounter", {
                mapNodeId = node.id,
                mapLayer = node.layer,
            })
        end
    end
end

function MapScreen._CompleteNode(nodeId)
    local node = MapGenerator.FindNode(mapState_.map, nodeId)
    if not node then return end

    -- 已由 GameRun.MarkNodeCompleted 标记过则跳过，防止重复插入 chosenPath
    if mapState_.completedNodes[nodeId] then
        -- 确保 currentLayer 仍然正确推进
        local targetLayer = node.layer + 1
        if mapState_.currentLayer < targetLayer then
            mapState_.currentLayer = targetLayer
        end
        MapScreen._SaveState()
        MapScreen._RefreshGraph()
        return
    end

    -- 节点完成，清除缓存的战斗数据
    GameRun.Set("pendingBattle", nil)

    mapState_.completedNodes[nodeId] = true
    table.insert(mapState_.chosenPath, nodeId)
    mapState_.currentLayer = node.layer + 1

    GameRun.Set("currentLayer", mapState_.currentLayer)
    MapScreen._SaveState()
    MapScreen._RefreshGraph()

    print("[MapScreen] Node completed: " .. nodeId .. ", advancing to layer " .. mapState_.currentLayer)
end

-- ============================================================================
-- 刷新地图
-- ============================================================================

function MapScreen._RefreshGraph()
    if not graphWidget_ or not scrollView_ then return end

    local nodeStates, completedEdges, currentEdges = ComputeStates()
    graphWidget_:UpdateStates(nodeStates, completedEdges, currentEdges)

    -- 重建点击按钮：清空旧的滚动内容，重新添加
    MapScreen._RebuildScrollContent(nodeStates, completedEdges, currentEdges)
end

function MapScreen._RebuildScrollContent(nodeStates, completedEdges, currentEdges)
    if not scrollView_ then return end
    local map = mapState_.map
    if not map then return end

    -- 清空 ScrollView 旧内容
    scrollView_:RemoveAllChildren()

    -- 地图图形
    graphWidget_:UpdateStates(nodeStates, completedEdges, currentEdges)

    -- 内容容器
    local content = UI.Panel {
        width = "100%",
        height = MAP_CONTENT_H,
    }
    content:AddChild(graphWidget_)

    -- 为当前可选节点创建点击按钮
    local btnCount = 0
    for layer = 1, map.totalLayers do
        for _, node in ipairs(map.layers[layer].nodes) do
            local st = nodeStates[node.id] or "locked"
            if st == "current" then
                btnCount = btnCount + 1
                local nodeY = GetNodeY(node.layer, map.totalLayers)
                local leftPct = string.format("%.1f%%", node.x * 100)

                content:AddChild(UI.Button {
                    text = "",
                    position = "absolute",
                    left = leftPct,
                    top = nodeY - BTN_SIZE / 2,
                    marginLeft = -BTN_SIZE / 2,
                    width = BTN_SIZE,
                    height = BTN_SIZE,
                    backgroundColor = GT.transparent,
                    borderWidth = 0,
                    borderRadius = BTN_SIZE / 2,
                    onClick = function()
                        OnNodeClicked(node)
                    end,
                })
            end
        end
    end

    scrollView_:AddChild(content)
    print("[MapScreen] _RebuildScrollContent: " .. btnCount .. " clickable buttons created, chosenPath=" .. #mapState_.chosenPath .. ", currentLayer=" .. mapState_.currentLayer)
end

-- ============================================================================
-- 保存/加载状态
-- ============================================================================

function MapScreen._SaveState()
    GameRun.Set("mapData", mapState_.map)
    GameRun.Set("currentLayer", mapState_.currentLayer)
    GameRun.Set("currentNode", mapState_.currentNodeId)
    GameRun.Set("completedNodes", mapState_.completedNodes)
    GameRun.Set("chosenPath", mapState_.chosenPath)
end

function MapScreen._LoadState()
    local savedMap = GameRun.Get("mapData")
    if savedMap then
        mapState_.map = savedMap
        mapState_.currentLayer = GameRun.Get("currentLayer") or 1
        mapState_.currentNodeId = GameRun.Get("currentNode")
        mapState_.completedNodes = GameRun.Get("completedNodes") or {}
        mapState_.chosenPath = GameRun.Get("chosenPath") or {}

        -- BUG-53修复：清理开发者模式虚拟节点（dev_xxx 不在地图 edges 中，会导致地图卡死）
        local cleanPath = {}
        local dirty = false
        for _, nid in ipairs(mapState_.chosenPath) do
            if type(nid) == "string" and nid:sub(1, 4) == "dev_" then
                mapState_.completedNodes[nid] = nil
                dirty = true
            else
                table.insert(cleanPath, nid)
            end
        end
        if dirty then
            mapState_.chosenPath = cleanPath
            -- 重新计算 currentLayer 基于最后一个真实节点
            if #cleanPath > 0 then
                local lastRealId = cleanPath[#cleanPath]
                local lastNode = MapGenerator.FindNode(mapState_.map, lastRealId)
                if lastNode then
                    mapState_.currentLayer = lastNode.layer + 1
                end
            end
            -- 同步修复到 GameRun 状态和存档
            MapScreen._SaveState()
            print("[MapScreen] Cleaned dev_ nodes from save, recalculated currentLayer=" .. mapState_.currentLayer)
        end

        return true
    end
    return false
end

-- ============================================================================
-- Create
-- ============================================================================

--- 计算将目标层放到视口中下方的滚动 Y 值
---@param targetLayer number
---@return number scrollY
local function CalcScrollYForLayer(targetLayer)
    if not mapState_.map then return 0 end
    local totalLayers = mapState_.map.totalLayers
    local layer = math.max(1, math.min(totalLayers, targetLayer))
    local nodeY = GetNodeY(layer, totalLayers)
    -- 视口高度 = 逻辑屏幕高度 - 顶栏(36)
    local dpr = graphics:GetDPR()
    local screenH = graphics:GetHeight() / dpr
    local viewH = screenH - 36
    -- 将目标层放在视口 65% 处（中下方）
    local scrollY = nodeY - viewH * 0.65
    -- 限制范围
    local maxScroll = MAP_CONTENT_H - viewH
    return math.max(0, math.min(maxScroll, scrollY))
end

function MapScreen.Create(params)
    print("[MapScreen] Create")

    entranceTimer_ = 0
    entranceDone_ = false

    -- 判断是否从节点返回
    fromNode_ = params and params.completedNodeId ~= nil

    -- BGM：始终播放地图BGM（临时导航窗口在战斗中打开，不经过这里）
    AudioManager.PlayBGM(AudioManager.BGM.MAP, 0.3)

    -- 处理从战斗返回
    if fromNode_ then
        MapScreen._LoadState()
        MapScreen._CompleteNode(params.completedNodeId)
    elseif not MapScreen._LoadState() then
        -- 首次进入：生成新地图
        local ok, result = pcall(MapGenerator.Generate)
        if ok then
            mapState_.map = result
            print("[MapScreen] Map generation succeeded")
        else
            print("[MapScreen] ERROR: Map generation FAILED: " .. tostring(result))
            mapState_.map = nil
        end
        mapState_.currentLayer = 1
        mapState_.currentNodeId = nil
        mapState_.completedNodes = {}
        mapState_.chosenPath = {}
        if mapState_.map then
            MapScreen._SaveState()
        end
    end

    -- 计算节点状态
    local nodeStates, completedEdges, currentEdges = ComputeStates()

    -- NanoVG 背景粒子
    bgWidget_ = TitleBackgroundWidget {}

    -- 地图图形控件（NanoVG 渲染）
    graphWidget_ = MapGraphWidget {
        position = "absolute",
        top = 0, left = 0, right = 0, bottom = 0,
        mapData = mapState_.map,
        nodeStates = nodeStates,
        completedEdges = completedEdges,
        currentPath = currentEdges,
    }

    -- NanoVG 控件初始禁用：ScreenManager 淡入期间 root opacity 0→1，
    -- 但 NanoVG 不继承父级 opacity，会在淡入期间就全亮——先禁用，延迟启用
    graphWidget_:SetEnabled(false)
    bgWidget_:SetEnabled(false)

    -- I-5: 首次进入地图时播放灯串入场动画
    if not fromNode_ and #mapState_.chosenPath == 0 then
        graphWidget_:StartEntrance()
    end

    -- ScrollView（地图可滚动区域）
    local sm_ = Settings.GetSafeMargin()
    scrollView_ = UI.ScrollView {
        flexGrow = 1, flexShrink = 1, flexBasis = 0,
        scrollY = true,
        showScrollbar = true,
        bounces = false,
    }

    -- 构建滚动内容
    MapScreen._RebuildScrollContent(nodeStates, completedEdges, currentEdges)

    -- 滚动设置：用 SetScrollDirect 在布局前预设位置，避免第一帧闪现 boss 区域
    -- SetScrollDirect 绕过布局检查，直接设置 scrollY，ScreenManager fadein 自然遮盖过渡
    local preScrollY = CalcScrollYForLayer(mapState_.currentLayer)
    scrollView_:SetScrollDirect(0, preScrollY)
    -- 布局完成后再用 SetScroll 精确定位（clamp 到合法范围）
    scrollAnim_.delayTimer = 0
    scrollAnim_.elapsed = 0
    scrollAnim_.positioned = false
    scrollAnim_.phase = "delay"
    scrollAnim_.duration = 0
    scrollAnim_.animate = false

    -- 倒计时文字
    local countdownDay = MapData.GetCountdownDay(mapState_.currentLayer)
    local countdownColor = MapData.GetCountdownColor(mapState_.currentLayer)
    local countdownText
    if mapState_.currentLayer > MapData.TOTAL_LAYERS then
        countdownText = T("map.match_day")
    else
        countdownText = T("map.countdown", { days = countdownDay })
    end

    -- 状态栏
    local hp = GameRun.Get("playerHp") or 80
    local maxHp = GameRun.Get("maxPlayerHp") or 80
    local gold = GameRun.Get("gold") or 0

    -- 检查是否通关
    local map = mapState_.map
    local bossNode = map and map.layers[MapData.TOTAL_LAYERS] and map.layers[MapData.TOTAL_LAYERS].nodes[1]
    local isVictory = bossNode and mapState_.completedNodes[bossNode.id]

    -- 背景图（提取为变量以供 UIEditOverlay 引用）
    bgImageWidget_ = UI.Panel {
        position = "absolute", top = 0, left = 0, right = 0, bottom = 0,
        zIndex = 0, pointerEvents = "none",
        backgroundImage = "Textures/map_background.jpg",
        backgroundFit = "cover",
        opacity = UIEditOverlay.GetProp("map_bg", "opacity", 1.0),
    }

    -- 主布局
    root_ = UI.Panel {
        id = "mapRoot",
        width = "100%",
        height = "100%",
        children = {
            -- 背景图层
            bgImageWidget_,

            -- NanoVG 粒子层
            UI.Panel {
                position = "absolute", top = 0, left = 0, right = 0, bottom = 0,
                zIndex = 1, pointerEvents = "none",
                children = { bgWidget_ },
            },

            -- 暗色遮罩（全屏固定，不随滚动）
            UI.Panel {
                position = "absolute", top = 0, left = 0, right = 0, bottom = 0,
                zIndex = 2, pointerEvents = "none",
                backgroundColor = COLORS.overlayBg,
            },

            -- 地图区域 + 导航图例（flex-row 并排，避免图例遮挡地图节点）
            UI.Panel {
                position = "absolute",
                top = 36, left = 0, right = 0, bottom = 0,
                flexDirection = "row",
                zIndex = 5,
                children = {
                    -- 地图滚动区域（占剩余空间）
                    scrollView_,
                    -- 右侧导航图例（固定宽度，手机端下移避开 TapTap 按钮）
                    UI.Panel {
                        id = "legendPanel",
                        width = Settings.IsSmallScreen() and 100 or 120,
                        paddingVertical = 10,
                        paddingHorizontal = Settings.IsSmallScreen() and 8 or 12,
                        paddingTop = Settings.IsMobilePlatform() and 80 or 10,
                        translateX = UIEditOverlay.GetProp("map_legend", "translateX", 0),
                        translateY = UIEditOverlay.GetProp("map_legend", "translateY", 0),
                        opacity = UIEditOverlay.GetProp("map_legend", "opacity", 1.0),
                        backgroundColor = { 0, 0, 0, 0 },
                        overflow = "hidden",
                        borderLeftWidth = 1,
                        borderColor = COLORS.panelBorder,
                        gap = 2,
                        children = (function()
                            local items = {}
                            -- DMPanel 纹理背景（深色系，保证浅色文字可读）
                            table.insert(items, DMPanel {
                                configKey = "map.navPanel",
                                position = "absolute", left = 0, top = 0,
                                width = "100%", height = "100%",
                                pointerEvents = "none",
                            })
                            -- 标题行（带音符装饰）
                            table.insert(items, UI.Panel {
                                flexDirection = "row",
                                alignItems = "center",
                                justifyContent = "center",
                                width = "100%",
                                marginBottom = 4,
                                gap = 4,
                                children = {
                                    FSC.Label("map.legend_title", {
                                        text = T("map.nav_label"),
                                        fontColor = COLORS.textMuted,
                                        fontWeight = "bold",
                                        whiteSpace = "nowrap",
                                    }),
                                },
                            })
                            -- 各节点类型
                            local typeOrder = { "battle", "elite", "rest", "shop", "encounter", "boss" }
                            for _, typeId in ipairs(typeOrder) do
                                local typeDef = MapData.NodeTypes[typeId]
                                if typeDef then
                                    table.insert(items, UI.Panel {
                                        flexDirection = "row",
                                        alignItems = "center",
                                        gap = Settings.IsSmallScreen() and 4 or 8,
                                        height = Settings.IsSmallScreen() and 24 or 30,
                                        width = "100%",
                                        children = {
                                            FSC.Label("map.legend_icon", {
                                                text = typeDef.icon,
                                                width = Settings.IsSmallScreen() and 20 or 24,
                                                textAlign = "center",
                                            }),
                                            FSC.Label("map.legend_label", {
                                                text = typeDef.label,
                                                fontColor = COLORS.textDim,
                                                whiteSpace = "nowrap",
                                            }),
                                        },
                                    })
                                end
                            end
                            return items
                        end)(),
                    },
                },
            },

            -- 顶部状态栏（手机端: 暂停+乐录在金币右侧; 桌面端: 按钮在右侧）
            (function()
                local isSmall = Settings.IsSmallScreen()
                local sm = Settings.GetSafeMargin()
                -- 暂停按钮
                local mapBtnSize = isSmall and 44 or 34
                local mapBtnRadius = isSmall and 22 or 17
                local mapBtnTint = { COLORS.btnBorder[1] or 180, COLORS.btnBorder[2] or 180, COLORS.btnBorder[3] or 180, 255 }
                local pauseBtn = FSC.Button("map.topbar_btn", {
                    text = "||",
                    width = mapBtnSize, height = mapBtnSize,
                    fontWeight = "bold",
                    backgroundColor = COLORS.btnBg,
                    backgroundImage = "image/btn_lace_frame.png", backgroundFit = "fill",
                    imageTint = mapBtnTint,
                    textColor = COLORS.btnText,
                    borderWidth = 0, borderRadius = mapBtnRadius,
                    onClick = function()
                        AudioManager.PlaySFX(SFX.UI_CLICK, 0.5)
                        if not root_ then
                            print("[MapScreen] pauseBtn: root_ is nil, screen destroyed?")
                            return
                        end
                        PauseMenu.Open(root_)
                    end,
                })
                -- 乐录按钮
                local codexBtn = FSC.Button("map.topbar_btn", {
                    text = "\u{1F4D6}",
                    width = mapBtnSize, height = mapBtnSize,
                    backgroundColor = COLORS.btnBg,
                    backgroundImage = "image/btn_lace_frame.png", backgroundFit = "fill",
                    imageTint = mapBtnTint,
                    textColor = COLORS.btnText,
                    borderWidth = 0, borderRadius = mapBtnRadius,
                    onClick = function()
                        AudioManager.PlaySFX(SFX.UI_CLICK, 0.5)
                        if not root_ then
                            print("[MapScreen] codexBtn: root_ is nil, screen destroyed?")
                            return
                        end
                        local modal = EncyclopediaModal.Create(function() end, root_)
                        root_:AddChild(modal)
                        modal:Open()
                    end,
                })
                -- 左侧内容: HP + 金币 + (手机端: 暂停 + 乐录)
                local leftChildren = {
                    FSC.Label("map.hp", {
                        id = "hpLabel",
                        text = "\u{2764} " .. hp .. "/" .. maxHp,
                        fontColor = GT.healGreen,
                        whiteSpace = "nowrap",
                    }),
                    FSC.Label("map.gold", {
                        id = "goldLabel",
                        text = "\u{1F4B0} " .. gold,
                        fontColor = GT.gold,
                        whiteSpace = "nowrap",
                    }),
                }
                if isSmall then
                    table.insert(leftChildren, pauseBtn)
                    table.insert(leftChildren, codexBtn)
                end
                -- topBar children
                local topBarChildren
                if isSmall then
                    -- 手机端: 倒计时居中显示（absolute 定位），左侧只放状态+按钮
                    topBarChildren = {
                        UI.Panel {
                            flexDirection = "row", gap = 10, alignItems = "center",
                            children = leftChildren,
                        },
                        -- 倒计时文字: 绝对定位居中偏右
                        FSC.Label("map.timer", {
                            id = "countdownLabel",
                            text = countdownText,
                            fontColor = countdownColor,
                            fontWeight = "bold",
                            position = "absolute",
                            left = 500, right = 0,
                            textAlign = "center",
                            pointerEvents = "none",
                            whiteSpace = "nowrap",
                        }),
                    }
                else
                    -- 桌面端: 三列布局 space-between
                    topBarChildren = {
                        UI.Panel {
                            flexDirection = "row", gap = 16, alignItems = "center",
                            children = leftChildren,
                        },
                        FSC.Label("map.timer", {
                            id = "countdownLabel",
                            text = countdownText,
                            fontColor = countdownColor,
                            fontWeight = "bold",
                        }),
                        UI.Panel {
                            flexDirection = "row", gap = 8, alignItems = "center",
                            children = { codexBtn, pauseBtn },
                        },
                    }
                end
                -- DMPanel 纹理背景（深色系，保证HP/金币文字可读）
                table.insert(topBarChildren, 1, DMPanel {
                    configKey = "map.topBar",
                    position = "absolute", left = 0, top = 0,
                    width = "100%", height = "100%",
                    pointerEvents = "none",
                })
                return UI.Panel {
                    id = "topBar",
                    position = "absolute", top = 0, left = 0, right = 0,
                    flexDirection = "row",
                    justifyContent = "space-between",
                    alignItems = "center",
                    translateX = UIEditOverlay.GetProp("map_top_bar", "translateX", 0),
                    translateY = UIEditOverlay.GetProp("map_top_bar", "translateY", 0),
                    paddingLeft = 16 + sm,
                    paddingRight = isSmall and (16 + sm) or (16 + sm),
                    paddingTop = 8,
                    paddingBottom = 8,
                    zIndex = 20,
                    backgroundColor = { 0, 0, 0, 0 },
                    overflow = "hidden",
                    children = topBarChildren,
                }
            end)(),

            -- 底部操作栏已移除: 返回标题功能由暂停菜单提供
        },
    }

    -- ── 教学地图对话（从教学战返回地图时触发）───────────────
    if params and params.fromTutorial then
        -- 延迟一帧显示，确保 root_ 已挂载
        MapScreen._pendingTutorialDialogue = true
    end

    -- 胜利横幅
    if isVictory then
        -- 不自动返回标题，让玩家自行查看本局 build 后手动返回
        root_:AddChild(UI.Panel {
            id = "victoryBanner",
            position = "absolute",
            left = "10%", right = "10%", top = "30%",
            padding = 20,
            backgroundColor = COLORS.victoryBg,
            borderRadius = 12,
            borderWidth = 2,
            borderColor = GT.withAlpha(GT.gold, 200),
            alignItems = "center",
            gap = 8,
            zIndex = 50,
            opacity = 0,
            transition = "opacity 0.6s easeOut, scale 0.4s easeOut",
            scale = 0.9,
            boxShadow = {
                { 0, 0, 30, 4, GT.withAlpha(GT.gold, 35) },  -- 金色舞台光晕
            },
            children = {
                FSC.Label("map.victory", {
                    text = T("map.victory_title"),
                    fontColor = GT.gold,
                    fontWeight = "bold",
                }),
                FSC.Label("map.victory_desc", {
                    text = T("map.victory_desc"),
                    fontColor = COLORS.victoryText,
                }),
                FSC.Label("map.victory_hint", {
                    text = T("map.victory_hint"),
                    fontColor = COLORS.textFaint,
                    marginTop = 4,
                }),
                FSC.Button("map.victory_btn", {
                    text = T("map.return_title"),
                    width = 140, height = 38,
                    variant = "primary",
                    marginTop = 8,
                    onClick = function()
                        AudioManager.PlaySFX(SFX.UI_CLICK, 0.6)
                        ScreenManager.Switch("title", { message = T("map.victory_message") })
                    end,
                }),
            },
        })
    end

    -- 点击扩散霓虹效果控件（全屏覆盖，高 zIndex）
    expansionWidget_ = ClickExpansionWidget {
        position = "absolute",
        top = 0, left = 0, right = 0, bottom = 0,
        zIndex = 90,
    }
    root_:AddChild(expansionWidget_)

    -- 编辑按钮（材质+UI布局统一入口，仅GM模式）
    local matEditBtn = MaterialEditOverlay.CreateEditButton("Map", root_, {
        getUITargets = function()
            return {
                map_bg = bgImageWidget_,
                map_top_bar = root_ and root_:FindById("topBar") or nil,
                map_legend = root_ and root_:FindById("legendPanel") or nil,
            }
        end,
    })
    if matEditBtn then root_:AddChild(matEditBtn) end

    -- 通关时记录生涯并清除存档
    if isVictory then
        local skills = GameRun.Get("skills") or {}
        local relics = GameRun.Get("relics") or {}
        local skillCount = 0
        for _ in pairs(skills) do skillCount = skillCount + 1 end
        local relicCount = 0
        for _ in pairs(relics) do relicCount = relicCount + 1 end
        local completedNodes = GameRun.Get("completedNodes") or {}
        local defeated = 0
        for _ in pairs(completedNodes) do defeated = defeated + 1 end
        CareerManager.RecordRun("win", {
            layer = MapData.TOTAL_LAYERS,
            seed = SeedManager.GetSeed(),
            enemiesDefeated = defeated,
            skills = skillCount,
            relics = relicCount,
        })
        SaveManager.ClearSave()
    else
        -- 自动保存 (每次进入地图时，未通关)
        SaveManager.Save()
        -- 保存图鉴解锁数据
        CodexUnlock.Save()
    end

    -- 开发者模式：左侧房间类型快捷选择器
    if GameRun.Get("devMode") then
        local devLayer = mapState_.currentLayer or 1
        local devRoomTypes = {
            { type = "battle",    label = "战斗", icon = "\u{2694}" },
            { type = "elite",     label = "精英", icon = "\u{1F525}" },
            { type = "boss",      label = "Boss", icon = "\u{1F480}" },
            { type = "rest",      label = "休息", icon = "\u{1F3B9}" },
            { type = "shop",      label = "商店", icon = "\u{1F3EA}" },
            { type = "encounter",      label = "奇遇", icon = "\u{2753}" },
            { type = "tutorial_event", label = "开局", icon = "\u{1F393}" },
        }

        local devBtns = {}
        table.insert(devBtns, FSC.Label("map.dev_title", {
            text = "\u{1F6E0} DEV",
            fontColor = GT.withAlpha(GT.shopOrange, 220), fontWeight = "bold",
            textAlign = "center", width = "100%", marginBottom = 2,
        }))

        for _, rt in ipairs(devRoomTypes) do
            table.insert(devBtns, FSC.Button("map.dev_btn", {
                text = rt.icon,
                width = 36, height = 36,
                backgroundColor = COLORS.devBtnBg,
                borderWidth = 1,
                borderColor = COLORS.devBtnBorder,
                borderRadius = 6,
                onClick = function()
                    AudioManager.PlaySFX(SFX.UI_CLICK, 0.5)
                    local fakeNodeId = "dev_" .. rt.type
                    if rt.type == "battle" then
                        local enemies = MapData.GetNormalEnemies(devLayer)
                        local enemyId = enemies[SeedManager.Random("enemy", 1, #enemies)]
                        local devBgm, devBeatMap, devOffset = AudioManager.GetBattleBGM("normal")
                        ScreenManager.Switch("battle_v2", {
                            enemyId = enemyId, fromMap = true,
                            mapNodeId = fakeNodeId, mapLayer = devLayer,
                            nodeType = "battle", devMode = true,
                            bgmPath = devBgm,
                            beatMapPath = devBeatMap,
                            audioOffset = devOffset,
                        })
                    elseif rt.type == "elite" then
                        local pool = MapData.EliteEnemyPool
                        local enemyId = pool[SeedManager.Random("enemy", 1, #pool)]
                        local devBgm, devBeatMap, devOffset = AudioManager.GetBattleBGM("elite")
                        ScreenManager.Switch("battle_v2", {
                            enemyId = enemyId, fromMap = true,
                            mapNodeId = fakeNodeId, mapLayer = devLayer,
                            nodeType = "elite", devMode = true,
                            bgmPath = devBgm,
                            beatMapPath = devBeatMap,
                            audioOffset = devOffset,
                        })
                    elseif rt.type == "boss" then
                        local pool = MapData.BossEnemyPool
                        local enemyId = pool[SeedManager.Random("enemy", 1, #pool)]
                        local devBgm, devBeatMap, devOffset = AudioManager.GetBattleBGM("boss")
                        ScreenManager.Switch("battle_v2", {
                            enemyId = enemyId, fromMap = true,
                            mapNodeId = fakeNodeId, mapLayer = devLayer,
                            nodeType = "boss", devMode = true,
                            bgmPath = devBgm,
                            beatMapPath = devBeatMap,
                            audioOffset = devOffset,
                        })
                    elseif rt.type == "rest" then
                        ScreenManager.Switch("rest", {
                            mapNodeId = fakeNodeId, mapLayer = devLayer,
                        })
                    elseif rt.type == "shop" then
                        ScreenManager.Switch("shop", {
                            mapNodeId = fakeNodeId, mapLayer = devLayer,
                        })
                    elseif rt.type == "encounter" then
                        -- 弹出事件选择列表
                        local eventList = {
                            { id = nil,                      label = "\u{1F3B2} 随机" },
                            { id = "rooftop",                label = "\u{1F3B5} 天台练习" },
                            { id = "sheet_music",            label = "\u{1F3BC} 乐谱残页" },
                            { id = "club_recruit",           label = "\u{1F3A4} 社团招新" },
                            { id = "vending_machine",        label = "\u{1F964} 自动贩卖机" },
                            { id = "practice_room_conflict", label = "\u{1F3B8} 练习室冲突" },
                            { id = "transfer_student",       label = "\u{2728} 神秘转学生" },
                            { id = "old_music_shop",         label = "\u{1F3BB} 旧琴行" },
                            { id = "senior_advice",          label = "\u{1F393} 学长的忠告" },
                        }
                        local modal = UI.Modal {
                            title = "选择奇遇事件",
                            size = "md",
                        }
                        -- 用 ScrollView 包裹按钮列表，避免内容超出 modal 高度
                        local scrollInner = UI.Panel {
                            width = "100%", gap = 6, alignItems = "center",
                        }
                        for _, ev in ipairs(eventList) do
                            scrollInner:AddChild(FSC.Button("map.dev_btn_text", {
                                text = ev.label,
                                width = "100%", height = 38,
                                backgroundColor = COLORS.devBtnBg,
                                textColor = COLORS.devBtnText,
                                borderWidth = 1,
                                borderColor = COLORS.devBtnBorder,
                                borderRadius = 8,
                                onClick = function()
                                    AudioManager.PlaySFX(SFX.UI_CLICK, 0.5)
                                    modal:Close()
                                    ScreenManager.Switch("encounter", {
                                        mapNodeId = fakeNodeId, mapLayer = devLayer,
                                        eventId = ev.id,
                                    })
                                end,
                            }))
                        end
                        local scrollView = UI.ScrollView {
                            width = "100%", maxHeight = 360,
                            scrollY = true,
                        }
                        scrollView:AddChild(scrollInner)
                        modal:AddContent(scrollView)
                        root_:AddChild(modal)
                        modal:Open()
                    elseif rt.type == "tutorial_event" then
                        -- 开局事件（独立分类，不混入奇遇）
                        local tutOptions = {
                            { label = "\u{1F476} 首次流程（新手）",   isReturnVisit = false },
                            { label = "\u{1F504} 回访流程（老玩家）", isReturnVisit = true },
                        }
                        local modal = UI.Modal {
                            title = "开局事件测试",
                            size = "sm",
                        }
                        local inner = UI.Panel {
                            width = "100%", gap = 8, alignItems = "center",
                        }
                        for _, opt in ipairs(tutOptions) do
                            inner:AddChild(FSC.Button("map.dev_btn_text", {
                                text = opt.label,
                                width = "100%", height = 42,
                                backgroundColor = COLORS.devBtnBg,
                                textColor = COLORS.devBtnText,
                                borderWidth = 1,
                                borderColor = COLORS.devBtnBorder,
                                borderRadius = 8,
                                onClick = function()
                                    AudioManager.PlaySFX(SFX.UI_CLICK, 0.5)
                                    modal:Close()
                                    ScreenManager.Switch("tutorial_event", {
                                        isReturnVisit = opt.isReturnVisit,
                                    })
                                end,
                            }))
                        end
                        modal:AddContent(inner)
                        root_:AddChild(modal)
                        modal:Open()
                    end
                end,
            }))
            table.insert(devBtns, FSC.Label("map.dev_label", {
                text = rt.label,
                fontColor = COLORS.devLabelColor,
                textAlign = "center", width = "100%",
            }))
        end

        root_:AddChild(UI.Panel {
            id = "devPanel",
            position = "absolute",
            top = 46, left = 6,
            width = 48,
            paddingVertical = 6,
            paddingHorizontal = 4,
            backgroundColor = COLORS.devPanelBg,
            borderRadius = 8,
            borderWidth = 1,
            borderColor = GT.withAlpha(GT.shopOrange, 100),
            zIndex = 25,
            alignItems = "center",
            gap = 2,
            children = devBtns,
        })
    end

    return root_
end

-- ============================================================================
-- Update
-- ============================================================================

function MapScreen.Update(dt)
    if not root_ then return end

    -- 教学对话动画更新
    DialogueModal.Update(dt)

    -- 延迟触发教学地图对话
    if MapScreen._pendingTutorialDialogue and root_ then
        MapScreen._pendingTutorialDialogue = nil
        local dlg = TutorialDialogues.MAP_FIRST
        DialogueModal.Show(root_, {
            portrait = dlg.portrait,
            portraitSide = dlg.portraitSide,
            characterName = dlg.characterName,
            lines = dlg.lines,
            onComplete = function()
                print("[MapScreen] Tutorial map dialogue completed")
            end,
        })
    end

    if bgWidget_ then bgWidget_:OnUpdate(dt) end
    if graphWidget_ then graphWidget_:OnUpdate(dt) end

    -- 扩散霓虹动画更新
    if expansionWidget_ then expansionWidget_:OnUpdate(dt) end
    -- 扩散动画进行到 30% 时提前触发切屏过渡（corner wipe 黑幕与扩散大部分重叠，无空挡）
    if pendingExpansionNode_ and expansionWidget_ then
        if expansionWidget_.elapsed_ >= ClickExpansionWidget.DURATION * 0.3 then
            local node = pendingExpansionNode_
            pendingExpansionNode_ = nil
            MapScreen._EnterNode(node)
        end
    end

    -- 滚动定位/动画
    if scrollAnim_.phase == "delay" then
        scrollAnim_.delayTimer = scrollAnim_.delayTimer + dt
        -- 0.1s 后布局完成，用 SetScroll 精确定位（clamp 到合法范围）
        if not scrollAnim_.positioned and scrollAnim_.delayTimer >= 0.1 then
            local targetY = CalcScrollYForLayer(mapState_.currentLayer)
            scrollView_:SetScroll(0, targetY)
            scrollAnim_.positioned = true
            scrollAnim_.phase = "none"
        end
    elseif scrollAnim_.phase == "animating" then
        scrollAnim_.elapsed = scrollAnim_.elapsed + dt
        local t = math.min(1.0, scrollAnim_.elapsed / scrollAnim_.duration)
        -- ease-out cubic
        local eased = 1.0 - (1.0 - t) * (1.0 - t) * (1.0 - t)
        local y = scrollAnim_.startY + (scrollAnim_.targetY - scrollAnim_.startY) * eased
        scrollView_:SetScroll(0, y)
        if t >= 1.0 then
            scrollAnim_.phase = "none"
        end
    end

    entranceTimer_ = entranceTimer_ + dt

    -- ScreenManager 淡入完成后启用 NanoVG 控件（不继承父级 opacity，需延迟到淡入结束）
    if not entranceDone_ and entranceTimer_ >= 0.35 then
        if graphWidget_ and not graphWidget_.enabled_ then
            graphWidget_:SetEnabled(true)
            graphWidget_:StartEntrance()  -- 灯串淡入（逐层渐显）
        end
        if bgWidget_ and not bgWidget_.enabled_ then
            bgWidget_.globalAlpha_ = 0   -- 从全透明开始淡入
            bgWidget_:SetEnabled(true)
        end
    end

    -- bgWidget_ 背景粒子淡入（0.35s 后 ~0.4s 渐变到全亮）
    if bgWidget_ and bgWidget_.enabled_ and bgWidget_.globalAlpha_ < 1.0 then
        local fadeElapsed = entranceTimer_ - 0.35
        bgWidget_.globalAlpha_ = math.min(1.0, fadeElapsed / 0.4)
    end

    if not entranceDone_ and entranceTimer_ >= 0.8 then
        local v = root_:FindById("victoryBanner")
        if v then v:SetStyle({ opacity = 1, scale = 1.0 }) end
        entranceDone_ = true
    end

    -- 通关自动返回已移除，玩家手动点击返回标题
end

-- ============================================================================
-- WillHide - 屏幕淡出前隐藏不跟随父级 opacity 的元素
-- ============================================================================

function MapScreen.WillHide()
    -- NanoVG 渲染的控件不读取 Widget opacity，必须用 SetEnabled(false) 停止渲染
    -- backgroundImage 也不继承父级 opacity，用 SetStyle 隐藏
    if graphWidget_ then graphWidget_:SetEnabled(false) end
    if bgWidget_ then bgWidget_:SetEnabled(false) end
    if bgImageWidget_ then bgImageWidget_:SetStyle({ opacity = 0 }) end
    if expansionWidget_ then expansionWidget_.active_ = false end
end

-- ============================================================================
-- Destroy
-- ============================================================================

function MapScreen.Destroy()
    print("[MapScreen] Destroy")
    AudioManager.StopBGM()
    DialogueModal.Reset()

    if UIEditOverlay.IsOpen() and UIEditOverlay.GetCurrentScreen() == "Map" then
        UIEditOverlay.Close()
    end

    if bgWidget_ then bgWidget_:SetEnabled(false) end
    bgWidget_ = nil
    bgImageWidget_ = nil

    if graphWidget_ then graphWidget_:SetEnabled(false) end
    graphWidget_ = nil

    if expansionWidget_ then expansionWidget_.active_ = false end
    expansionWidget_ = nil
    pendingExpansionNode_ = nil

    scrollView_ = nil
    root_ = nil
end

-- ============================================================================
-- 重置
-- ============================================================================

function MapScreen.ResetProgress()
    mapState_.map = nil
    mapState_.currentLayer = 1
    mapState_.currentNodeId = nil
    mapState_.completedNodes = {}
    mapState_.chosenPath = {}
end

return MapScreen

