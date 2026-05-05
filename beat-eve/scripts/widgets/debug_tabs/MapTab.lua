-- ============================================================================
-- debug_tabs/MapTab.lua - 地图 Tab
-- ============================================================================

local UI = require("urhox-libs/UI")
local DataOverride = require("core.DataOverride")
local MapData = require("data.MapData")
local Shared = require("widgets.debug_tabs._Shared")

local C = Shared.C
local SliderRow = Shared.SliderRow

local M = {}

function M.Build()
    local children = {}
    local weights = MapData.GetBaseWeights()

    -- ====== 基础权重 ======
    table.insert(children, UI.Label {
        text = "-- 基础权重 --",
        fontSize = 13, fontFamily = "sans", fontColor = C.gold, fontWeight = "bold", marginTop = 2, textAlign = "center",
    })
    local weightKeys = { "battle", "encounter", "rest", "elite", "shop" }
    local weightLabels = { battle = "战斗", encounter = "遭遇", rest = "休息", elite = "精英", shop = "商店" }
    for _, key in ipairs(weightKeys) do
        local curVal = weights[key] or MapData.BaseWeights[key] or 0
        table.insert(children, SliderRow(weightLabels[key] or key, 0, 100, curVal, function(v)
            DataOverride.SetFlat("mapBaseWeights", key, math.floor(v + 0.5), MapData.BaseWeights[key])
        end, { labelWidth = 50 }))
    end

    -- ====== 难度缩放 ======
    table.insert(children, UI.Label {
        text = "-- 难度缩放 --",
        fontSize = 13, fontFamily = "sans", fontColor = C.gold, fontWeight = "bold", marginTop = 8, textAlign = "center",
    })
    local diffArr = DataOverride.ApplyArray("mapDifficulty", MapData.DifficultyScale)
    local diffFields = {
        { field = "hpScale",  label = "HP%",  min = 10, max = 500, fmt = "%.0f%%", toDisplay = 100, fromDisplay = 0.01 },
        { field = "dmgScale", label = "DMG%", min = 10, max = 500, fmt = "%.0f%%", toDisplay = 100, fromDisplay = 0.01 },
        { field = "goldMin",  label = "金min", min = 0, max = 200 },
        { field = "goldMax",  label = "金max", min = 0, max = 300 },
    }
    for idx, d in ipairs(diffArr) do
        local idxStr = tostring(idx)
        local layerLabel = "L" .. d.layerMin .. "-" .. d.layerMax
        table.insert(children, UI.Label {
            text = layerLabel, fontSize = 10, fontFamily = "sans", fontColor = C.accent, marginTop = 4, fontWeight = "bold",
        })
        local rawD = MapData.DifficultyScale[idx] or d
        for _, def in ipairs(diffFields) do
            local rawVal = rawD[def.field] or 0
            local curVal = d[def.field] or rawVal
            local displayVal = def.toDisplay and (curVal * def.toDisplay) or curVal
            table.insert(children, SliderRow(def.label, def.min, def.max, displayVal, function(v)
                local storeVal = def.fromDisplay and (v * def.fromDisplay) or math.floor(v + 0.5)
                DataOverride.SetProp("mapDifficulty", idxStr, def.field, storeVal, rawVal)
            end, { labelWidth = 50, format = def.fmt }))
        end
    end

    -- ====== 技艺品质概率 ======
    table.insert(children, UI.Label {
        text = "-- 技艺品质 --",
        fontSize = 13, fontFamily = "sans", fontColor = C.gold, fontWeight = "bold", marginTop = 8, textAlign = "center",
    })
    local sqArr = DataOverride.ApplyArray("mapSkillQuality", MapData.SkillQualityByLayer)
    local sqFields = {
        { field = "beginner", label = "入门", min = 0, max = 100 },
        { field = "advanced", label = "进阶", min = 0, max = 100 },
        { field = "expert",   label = "大师", min = 0, max = 100 },
    }
    for idx, q in ipairs(sqArr) do
        local idxStr = tostring(idx)
        local layerLabel = "L" .. q.layerMin .. "-" .. q.layerMax
        table.insert(children, UI.Label {
            text = layerLabel, fontSize = 10, fontFamily = "sans", fontColor = C.accent, marginTop = 4, fontWeight = "bold",
        })
        local rawQ = MapData.SkillQualityByLayer[idx] or q
        for _, def in ipairs(sqFields) do
            local curVal = q[def.field] or rawQ[def.field] or 0
            table.insert(children, SliderRow(def.label, def.min, def.max, curVal, function(v)
                DataOverride.SetProp("mapSkillQuality", idxStr, def.field, math.floor(v + 0.5), rawQ[def.field])
            end, { labelWidth = 50 }))
        end
    end

    -- ====== 乐器品质概率 ======
    table.insert(children, UI.Label {
        text = "-- 乐器品质 --",
        fontSize = 13, fontFamily = "sans", fontColor = C.gold, fontWeight = "bold", marginTop = 8, textAlign = "center",
    })
    local iqArr = DataOverride.ApplyArray("mapInstrumentQuality", MapData.InstrumentQualityByLayer)
    local iqFields = {
        { field = "common",    label = "普通", min = 0, max = 100 },
        { field = "tuned",     label = "调音", min = 0, max = 100 },
        { field = "custom",    label = "定制", min = 0, max = 100 },
        { field = "legendary", label = "传奇", min = 0, max = 100 },
    }
    for idx, q in ipairs(iqArr) do
        local idxStr = tostring(idx)
        local layerLabel = "L" .. q.layerMin .. "-" .. q.layerMax
        table.insert(children, UI.Label {
            text = layerLabel, fontSize = 10, fontFamily = "sans", fontColor = C.accent, marginTop = 4, fontWeight = "bold",
        })
        local rawQ = MapData.InstrumentQualityByLayer[idx] or q
        for _, def in ipairs(iqFields) do
            local curVal = q[def.field] or rawQ[def.field] or 0
            table.insert(children, SliderRow(def.label, def.min, def.max, curVal, function(v)
                DataOverride.SetProp("mapInstrumentQuality", idxStr, def.field, math.floor(v + 0.5), rawQ[def.field])
            end, { labelWidth = 50 }))
        end
    end

    return UI.ScrollView {
        width = "100%", flexGrow = 1, flexShrink = 1, gap = 1,
        paddingHorizontal = 8, paddingVertical = 6,
        children = children,
    }
end

return M

