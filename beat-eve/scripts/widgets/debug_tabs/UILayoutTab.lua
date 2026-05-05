-- ============================================================================
-- debug_tabs/UILayoutTab.lua - UI 布局 Tab
-- ============================================================================

local UI = require("urhox-libs/UI")
local DataOverride = require("core.DataOverride")
local AudioManager = require("core.AudioManager")
local UIEditOverlay = require("widgets.UIEditOverlay")
local Shared = require("widgets.debug_tabs._Shared")

local C = Shared.C
local SFX = AudioManager.SFX

local M = {}

function M.Build()
    local children = {}

    table.insert(children, UI.Label {
        text = "UI 可视化编辑 (PPT模式)",
        fontSize = 14, fontFamily = "sans", fontColor = C.gold, fontWeight = "bold",
        textAlign = "center", width = "100%", marginBottom = 4,
    })
    table.insert(children, UI.Label {
        text = "进入对应屏幕后，点击右上角「编辑UI」按钮\n即可拖拽调整立绘/背景的位置、大小、透明度",
        fontSize = 10, fontFamily = "sans", fontColor = C.dim, textAlign = "center", width = "100%",
        marginBottom = 8,
    })

    local screenOrder = { "Title", "Map", "Event", "Shop", "Rest", "Battle" }
    local screenLabels = {
        Title = "标题屏幕", Map = "地图屏幕", Event = "事件屏幕",
        Shop = "商店屏幕", Rest = "休息屏幕", Battle = "战斗屏幕",
    }
    local screenIcons = {
        Title = "\u{1F3B5}", Map = "\u{1F5FA}", Event = "\u{2753}",
        Shop = "\u{1F3EA}", Rest = "\u{1F3B9}", Battle = "\u{2694}",
    }

    for _, screenName in ipairs(screenOrder) do
        local elements = UIEditOverlay.ELEMENTS[screenName]
        if elements and #elements > 0 then
            local ovCount = 0
            local elemNames = {}
            local ovs = DataOverride.GetOverrides("uiLayout")
            for _, e in ipairs(elements) do
                table.insert(elemNames, e.label)
                if DataOverride.HasOverride("uiLayout", e.id) then
                    ovCount = ovCount + 1
                end
                for k in pairs(ovs) do
                    if type(k) == "string" and k:sub(1, #e.id + 1) == e.id .. ":" then
                        ovCount = ovCount + 1
                    end
                end
            end
            local statusText = ovCount > 0
                and (ovCount .. "/" .. #elements .. " 项已修改")
                or (#elements .. " 个可编辑元素")
            local statusColor = ovCount > 0 and C.orange or C.dim

            table.insert(children, UI.Panel {
                flexDirection = "row", alignItems = "center", gap = 8,
                width = "100%", marginTop = 4,
                paddingVertical = 8, paddingHorizontal = 10,
                backgroundColor = { 40, 30, 60, 150 },
                borderRadius = 8,
                borderWidth = 1, borderColor = { 80, 70, 120, 80 },
                children = {
                    UI.Label {
                        text = (screenIcons[screenName] or "") .. " " .. (screenLabels[screenName] or screenName),
                        fontSize = 13, fontFamily = "sans", fontColor = C.text, fontWeight = "bold",
                        flex = 1,
                    },
                    UI.Label {
                        text = statusText,
                        fontSize = 10, fontFamily = "sans", fontColor = statusColor,
                    },
                    ovCount > 0 and UI.Button {
                        text = "重置", width = 40, height = 22, fontSize = 9, fontFamily = "sans",
                        backgroundColor = { 80, 40, 30, 180 },
                        textColor = C.orange, borderRadius = 4,
                        onClick = function()
                            local resetOvs = DataOverride.GetOverrides("uiLayout")
                            for _, e in ipairs(elements) do
                                if resetOvs[e.id] then resetOvs[e.id] = nil end
                                for k in pairs(resetOvs) do
                                    if type(k) == "string" and k:sub(1, #e.id + 1) == e.id .. ":" then
                                        resetOvs[k] = nil
                                    end
                                end
                            end
                            DataOverride._AddLog("uiLayout", screenName, "RESET_ALL", nil, nil)
                            DataOverride._ScheduleSave()
                            AudioManager.PlaySFX(SFX.UI_CLICK, 0.4)
                        end,
                    } or UI.Panel { width = 0, height = 0 },
                },
            })

            -- 元素详情
            if ovCount > 0 then
                local uiPropLabels = {
                    opacity = "透明度", height = "高度", translateX = "X偏移",
                    translateY = "Y偏移", left = "左边距", right = "右边距",
                    scale = "缩放", bottom = "底边距",
                }
                local uiPropScale = { opacity = 100, scale = 100 }
                local uiPropSuffix = { opacity = "%", height = "%", scale = "%" }
                local ovs2 = DataOverride.GetOverrides("uiLayout")
                local function formatOvProps(ov)
                    local propParts = {}
                    for prop, val in pairs(ov) do
                        if type(val) ~= "table" then
                            local lbl = uiPropLabels[prop] or prop
                            local dv = val
                            if uiPropScale[prop] then dv = val * uiPropScale[prop] end
                            propParts[#propParts + 1] = lbl .. "=" .. string.format("%.0f", dv) .. (uiPropSuffix[prop] or "")
                        end
                    end
                    return table.concat(propParts, ", ")
                end
                for _, e in ipairs(elements) do
                    local ov = ovs2[e.id]
                    if ov and type(ov) == "table" and next(ov) ~= nil then
                        table.insert(children, UI.Label {
                            text = "    * " .. e.label .. ": " .. formatOvProps(ov),
                            fontSize = 9, fontFamily = "sans", fontColor = C.orange, marginBottom = 1,
                        })
                    else
                        table.insert(children, UI.Label {
                            text = "    - " .. e.label,
                            fontSize = 9, fontFamily = "sans", fontColor = { 140, 130, 160, 120 }, marginBottom = 1,
                        })
                    end
                    for k, v in pairs(ovs2) do
                        if type(k) == "string" and k:sub(1, #e.id + 1) == e.id .. ":"
                            and type(v) == "table" and next(v) ~= nil then
                            local ctx = k:sub(#e.id + 2)
                            table.insert(children, UI.Label {
                                text = "      [" .. ctx .. "] " .. formatOvProps(v),
                                fontSize = 9, fontFamily = "sans", fontColor = { 255, 160, 80, 200 }, marginBottom = 1,
                            })
                        end
                    end
                end
            else
                table.insert(children, UI.Label {
                    text = "  " .. table.concat(elemNames, "、"),
                    fontSize = 9, fontFamily = "sans", fontColor = { 140, 130, 160, 160 },
                    marginBottom = 2,
                })
            end
        end
    end

    -- 全部重置
    table.insert(children, UI.Panel {
        width = "100%", marginTop = 12, alignItems = "center",
        children = {
            UI.Button {
                text = "全部重置 UI 覆盖", width = 180, height = 32, fontSize = 12, fontFamily = "sans",
                backgroundColor = { 120, 40, 30, 200 },
                textColor = C.orange, borderRadius = 6,
                onClick = function()
                    local ovs = DataOverride.GetOverrides("uiLayout")
                    for k in pairs(ovs) do ovs[k] = nil end
                    DataOverride._AddLog("uiLayout", "*", "RESET_ALL", nil, nil)
                    DataOverride._ScheduleSave()
                    AudioManager.PlaySFX(SFX.UI_CLICK, 0.5)
                end,
            },
        },
    })

    table.insert(children, UI.Label {
        text = "提示：关闭此面板后，在各屏幕右上角\n点击「编辑UI」进入拖拽编辑模式",
        fontSize = 9, fontFamily = "sans", fontColor = C.dim, marginTop = 8, textAlign = "center",
    })

    return UI.ScrollView {
        width = "100%", flexGrow = 1, flexShrink = 1, gap = 2,
        paddingHorizontal = 8, paddingVertical = 6,
        children = children,
    }
end

return M

