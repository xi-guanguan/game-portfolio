-- ============================================================================
-- debug_tabs/EventsTab.lua - 事件 Tab
-- ============================================================================

local UI = require("urhox-libs/UI")
local DataOverride = require("core.DataOverride")
local EventScreen = require("screens.EventScreen")
local Shared = require("widgets.debug_tabs._Shared")

local C = Shared.C
local SliderRow = Shared.SliderRow

local M = {}

function M.Build()
    local children = {}
    local events = EventScreen.EVENTS or {}

    local PARAM_SLIDER_DEFS = {
        healHp        = { min = 0,   max = 100, label = "回复HP" },
        damage        = { min = 0,   max = 50,  label = "伤害" },
        failDamage    = { min = 0,   max = 50,  label = "失败伤害" },
        goldGain      = { min = 0,   max = 200, label = "获得金币" },
        refundGold    = { min = 0,   max = 100, label = "退还金币" },
        successChance = { min = 0,   max = 100, label = "成功率", pct = true },
        commonChance  = { min = 0,   max = 100, label = "普通概率", pct = true },
        outcomes      = { min = 1,   max = 10,  label = "结果数" },
    }

    local PARAM_LABELS = {
        healHp = "回复HP", damage = "伤害", failDamage = "失败伤害",
        goldGain = "获得金币", refundGold = "退还金币",
        successChance = "成功率", commonChance = "普通概率",
        outcomes = "结果数", skillTier = "技艺品质", instrumentTier = "乐器品质",
    }

    --- 深层写入 events override
    local function SetEventDeep(evId, path, value, oldValue)
        local ovs = DataOverride.GetOverrides("events")
        if not ovs[evId] then
            local stateOvs = DataOverride.GetOverrides("events")
            if not stateOvs[evId] then
                DataOverride.Set("events", evId, "__init", true, nil)
                ovs = DataOverride.GetOverrides("events")
                if ovs[evId] then ovs[evId].__init = nil end
            end
        end
        if not ovs[evId] then ovs[evId] = {} end
        local node = ovs[evId]
        for i = 1, #path - 1 do
            local k = path[i]
            if not node[k] then node[k] = {} end
            node = node[k]
        end
        local lastKey = path[#path]
        local cur = node[lastKey]
        if cur == value then return end
        if cur == nil and value == oldValue then return end
        node[lastKey] = value
        local logField = table.concat(path, ".")
        DataOverride._AddLog("events", evId, logField, oldValue, value)
        DataOverride._ScheduleSave()
    end

    for _, ev in ipairs(events) do
        local ovEv = EventScreen.ApplyEventOverride(ev)
        local hasOv = DataOverride.HasOverride("events", ev.id)

        table.insert(children, UI.Label {
            text = (hasOv and "[OV] " or "") .. ev.title .. " (" .. ev.id .. ")",
            fontSize = 11, fontFamily = "sans", fontColor = hasOv and C.orange or C.text,
            fontWeight = "bold", marginTop = 4,
        })

        if ev.desc and ev.desc ~= "" then
            table.insert(children, UI.Label {
                text = ev.desc, fontSize = 9, fontFamily = "sans", fontColor = C.dim,
            })
        end

        -- 层数范围
        local rawMinL = ev.minLayer or 1
        local rawMaxL = ev.maxLayer or 15
        local curMinL = ovEv.minLayer or rawMinL
        local curMaxL = ovEv.maxLayer or rawMaxL
        table.insert(children, SliderRow("最低层", 1, 15, curMinL, function(v)
            DataOverride.Set("events", ev.id, "minLayer", math.floor(v + 0.5), rawMinL)
        end, { labelWidth = 50 }))
        table.insert(children, SliderRow("最高层", 1, 15, curMaxL, function(v)
            DataOverride.Set("events", ev.id, "maxLayer", math.floor(v + 0.5), rawMaxL)
        end, { labelWidth = 50 }))

        -- 选项编辑
        if ev.options then
            for i, opt in ipairs(ev.options) do
                local idxStr = tostring(i)
                local curOpt = (ovEv.options and ovEv.options[i]) or opt

                table.insert(children, UI.Label {
                    text = "  " .. i .. ". " .. (curOpt.text or "?") .. (curOpt.hint and (" (" .. curOpt.hint .. ")") or ""),
                    fontSize = 10, fontFamily = "sans", fontColor = C.accent, marginTop = 2,
                })

                if opt.goldCost then
                    local curGC = curOpt.goldCost or opt.goldCost
                    table.insert(children, SliderRow("花费金", 0, 200, curGC, function(v)
                        SetEventDeep(ev.id, { "options", idxStr, "goldCost" }, math.floor(v + 0.5), opt.goldCost)
                    end, { labelWidth = 50 }))
                end

                if opt.params then
                    local paramKeys = {}
                    for k in pairs(opt.params) do paramKeys[#paramKeys + 1] = k end
                    table.sort(paramKeys)

                    for _, pk in ipairs(paramKeys) do
                        local rawVal = opt.params[pk]
                        local sliderDef = PARAM_SLIDER_DEFS[pk]

                        if sliderDef and type(rawVal) == "number" then
                            local curVal = (curOpt.params and curOpt.params[pk]) or rawVal

                            if sliderDef.pct then
                                table.insert(children, SliderRow(sliderDef.label, sliderDef.min, sliderDef.max, curVal * 100, function(v)
                                    SetEventDeep(ev.id, { "options", idxStr, "params", pk }, v / 100, rawVal)
                                end, { labelWidth = 50, format = "%.0f%%" }))
                            else
                                table.insert(children, SliderRow(sliderDef.label, sliderDef.min, sliderDef.max, curVal, function(v)
                                    SetEventDeep(ev.id, { "options", idxStr, "params", pk }, math.floor(v + 0.5), rawVal)
                                end, { labelWidth = 50 }))
                            end
                        elseif type(rawVal) == "string" then
                            local lbl = PARAM_LABELS[pk] or pk
                            table.insert(children, UI.Label {
                                text = "    " .. lbl .. ": " .. rawVal,
                                fontSize = 9, fontFamily = "sans", fontColor = { 160, 155, 180, 200 },
                            })
                        end
                    end
                end
            end
        end

        -- 分隔线
        table.insert(children, UI.Panel {
            width = "100%", height = 1, backgroundColor = { 60, 50, 80, 80 }, marginTop = 2,
        })
    end

    return UI.ScrollView {
        width = "100%", flexGrow = 1, flexShrink = 1, gap = 1,
        paddingHorizontal = 8, paddingVertical = 6,
        children = children,
    }
end

return M

