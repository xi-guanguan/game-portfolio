-- ============================================================================
-- NavigationOverlay - 可复用的地图导航弹出面板
-- 从 BattleScreen.ShowNavigation 抽取，供所有屏幕复用
-- ============================================================================

local UI = require("urhox-libs/UI")
local GameRun = require("core.GameRun")
local MapData = require("data.MapData")
local MapGraphWidget = require("widgets.MapGraphWidget")
local AudioManager = require("core.AudioManager")
local Settings = require("core.Settings")
local GT = require("core.GameTheme")
local DMPanel = require("widgets.DMPanel")
local MaterialEditOverlay = require("widgets.MaterialEditOverlay")
local FSC = require("core.FontStyleConfig")

FSC.RegisterBatch({
    ["nav.title"]       = { "sans", 16 },
    ["nav.hp"]          = { "sans", 13 },
    ["nav.gold"]        = { "sans", 13 },
    ["nav.legend_icon"] = { "sans", 16 },
    ["nav.legend_label"]= { "sans", 12 },
    ["nav.close_btn"]   = { "sans", 13 },
})

local NAV = GT.screenColors("navigation")

local NavigationOverlay = {}

--- 创建地图导航 overlay 并挂载到 parentRoot
---@param parentRoot Widget 父容器（root）
---@param currentNodeId string|nil 当前所在节点 ID
---@param onClose function 关闭时回调
---@return Widget overlay
function NavigationOverlay.Show(parentRoot, currentNodeId, onClose)
    -- 从 GameRun 读取地图状态
    local mapData = GameRun.Get("mapData")
    local completedNodes = GameRun.Get("completedNodes") or {}
    local chosenPath = GameRun.Get("chosenPath") or {}

    -- 计算节点状态
    local nodeStates = {}
    local completedEdges = {}

    if mapData then
        for nodeId, _ in pairs(completedNodes) do
            nodeStates[nodeId] = "completed"
        end
        for i = 1, #chosenPath - 1 do
            completedEdges[chosenPath[i] .. "->" .. chosenPath[i + 1]] = true
        end
        if currentNodeId then
            nodeStates[currentNodeId] = "current"
        end
        for layer = 1, mapData.totalLayers do
            for _, node in ipairs(mapData.layers[layer].nodes) do
                if not nodeStates[node.id] then
                    nodeStates[node.id] = "locked"
                end
            end
        end
    end

    -- 地图渲染控件
    local graphWidget = MapGraphWidget {
        position = "absolute",
        top = 0, left = 0, right = 0, bottom = 0,
        mapData = mapData,
        nodeStates = nodeStates,
        completedEdges = completedEdges,
        currentPath = {},
    }

    -- 导航图例
    local legendItems = {}
    local typeOrder = { "battle", "elite", "rest", "shop", "encounter", "boss" }
    for _, typeId in ipairs(typeOrder) do
        local typeDef = MapData.NodeTypes[typeId]
        if typeDef then
            table.insert(legendItems, UI.Panel {
                flexDirection = "row", alignItems = "center",
                gap = 6, height = 24, width = "100%",
                children = {
                    UI.Label { text = typeDef.icon, fontSize = FSC.Get("nav.legend_icon").size, fontFamily = FSC.Get("nav.legend_icon").face, width = 22, textAlign = "center" },
                    UI.Label { text = typeDef.label, fontSize = FSC.Get("nav.legend_label").size, fontFamily = FSC.Get("nav.legend_label").face, fontColor = GT.textDim },
                },
            })
        end
    end

    -- 计算当前节点所在层
    local currentLayer = 1
    if mapData and currentNodeId then
        for layer = 1, mapData.totalLayers do
            for _, node in ipairs(mapData.layers[layer].nodes) do
                if node.id == currentNodeId then
                    currentLayer = layer
                end
            end
        end
    end

    -- 地图滚动区域
    local navScrollView = UI.ScrollView {
        flexGrow = 1, flexShrink = 1, flexBasis = 0,
        scrollY = true, bounces = false,
        children = {
            UI.Panel {
                width = "100%", height = 1600,
                children = { graphWidget },
            },
        },
    }

    -- 编辑材质按钮（仅GM模式）— editHost 放在 overlay 内部
    local editHost = UI.Panel {
        position = "absolute", left = 0, top = 0,
        width = "100%", height = "100%",
        zIndex = 200,
        pointerEvents = "box-none",  -- 自身不拦截，子元素（编辑面板）可交互
    }
    local matEditBtn = MaterialEditOverlay.CreateEditButton("Nav", editHost, { bottom = 80 })
    if matEditBtn then
        matEditBtn:SetStyle({
            position = "relative",
            right = 0, bottom = 0, top = 0, left = 0,
            marginLeft = 8,
        })
    end

    -- 构建标题栏 children：DMPanel(bg) + 标题 + [编辑按钮] + 关闭按钮
    local headerChildren = {
        DMPanel {
            configKey = "nav.header",
            position = "absolute", left = 0, top = 0,
            width = "100%", height = "100%",
            pointerEvents = "none",
            zIndex = 0,
        },
        UI.Label {
            text = T("nav.title"),
            fontSize = FSC.Get("nav.title").size, fontFamily = FSC.Get("nav.title").face,
            fontWeight = "bold",
            fontColor = GT.textLight,
        },
    }
    -- 编辑按钮插在关闭按钮前面
    if matEditBtn then
        table.insert(headerChildren, matEditBtn)
    end

    -- 全屏覆盖面板
    ---@type Widget
    local overlay = nil
    overlay = UI.Panel {
        id = "navOverlay",
        position = "absolute",
        top = 0, left = 0, right = 0, bottom = 0,
        zIndex = 200,
        backgroundColor = NAV.overlayBg,
        children = {
            -- 背景图层（笔记本手绘地图）
            UI.Panel {
                position = "absolute", top = 0, left = 0, right = 0, bottom = 0,
                zIndex = 0, pointerEvents = "none",
                backgroundImage = "Textures/nav_background.png",
                backgroundFit = "cover",
                opacity = 0.3,
            },
            -- 顶部标题栏
            UI.Panel {
                flexDirection = "row",
                justifyContent = Settings.IsSmallScreen() and "flex-start" or "space-between",
                alignItems = "center",
                gap = Settings.IsSmallScreen() and 12 or 0,
                paddingHorizontal = 16, paddingVertical = 8,
                backgroundColor = GT.transparent,
                overflow = "hidden",
                borderBottomWidth = 1,
                borderColor = NAV.panelBorder,
                children = (function()
                    -- 关闭按钮放最后（需要引用 overlay，此时已有前置声明）
                    table.insert(headerChildren, UI.Button {
                        text = T("ui.close"),
                        width = 80, height = 34, fontSize = FSC.Get("nav.close_btn").size, fontFamily = FSC.Get("nav.close_btn").face,
                        backgroundColor = NAV.dangerBg,
                        fontColor = GT.withAlpha(GT.dangerRed, 200),
                        borderRadius = 6,
                        backgroundImage = "image/btn_rect_frame.png", backgroundFit = "fill",
                        imageTint = GT.withAlpha(GT.dangerRed, 140),
                        borderWidth = 0,
                        onClick = function()
                            if MaterialEditOverlay.IsOpen and MaterialEditOverlay.IsOpen() then
                                MaterialEditOverlay.Close()
                            end
                            overlay:Remove()
                            if onClose then onClose() end
                        end,
                    })
                    return headerChildren
                end)(),
            },
            -- 内容区：地图 + 图例
            UI.Panel {
                flexGrow = 1, flexShrink = 1, flexBasis = 0,
                flexDirection = "row",
                width = "100%",
                children = {
                    navScrollView,
                    -- 右侧图例（手机端下移70避开TapTap按钮）
                    UI.Panel {
                        width = 110, paddingHorizontal = 8,
                        paddingTop = Settings.IsMobilePlatform() and 80 or 10,
                        paddingBottom = 10,
                        backgroundColor = GT.transparent,
                        overflow = "hidden",
                        borderLeftWidth = 1,
                        borderColor = NAV.deepPanelBorder,
                        gap = 2,
                        children = (function()
                            local items = {
                                DMPanel {
                                    configKey = "nav.legend",
                                    position = "absolute", left = 0, top = 0,
                                    width = "100%", height = "100%",
                                    pointerEvents = "none",
                                    zIndex = 0,
                                },
                            }
                            for _, item in ipairs(legendItems) do
                                table.insert(items, item)
                            end
                            return items
                        end)(),
                    },
                },
            },
        },
    }

    parentRoot:AddChild(overlay)
    -- editHost 挂在 overlay 内部，编辑面板不会被挡住
    overlay:AddChild(editHost)

    -- 自动滚动到当前节点所在层（中下方 65% 位置）
    local MAP_H = 1600
    local TOP_PAD, BOTTOM_PAD = 30, 30
    local usableH = MAP_H - TOP_PAD - BOTTOM_PAD
    local totalLayers = mapData and mapData.totalLayers or 15
    local t = (currentLayer - 1) / math.max(1, totalLayers - 1)
    local nodeY = TOP_PAD + (1 - t) * usableH
    local dpr = graphics:GetDPR()
    local screenH = graphics:GetHeight() / dpr
    local viewH = screenH - 50  -- 顶栏约50
    local scrollY = nodeY - viewH * 0.65
    local maxScroll = MAP_H - viewH
    scrollY = math.max(0, math.min(maxScroll, scrollY))
    navScrollView:SetScroll(0, scrollY)

    AudioManager.PlaySFX(AudioManager.SFX.UI_CLICK, 0.6)

    return overlay
end

return NavigationOverlay

