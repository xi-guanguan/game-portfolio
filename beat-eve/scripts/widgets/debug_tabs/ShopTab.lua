-- ============================================================================
-- debug_tabs/ShopTab.lua - 商店 Tab
-- ============================================================================

local UI = require("urhox-libs/UI")
local DataOverride = require("core.DataOverride")
local LootUtils = require("utils.LootUtils")
local Shared = require("widgets.debug_tabs._Shared")

local C = Shared.C
local SliderRow = Shared.SliderRow

local M = {}

function M.Build()
    local children = {}
    local defaults = LootUtils.ShopDefaults

    -- ====== 技艺价格 ======
    table.insert(children, UI.Label {
        text = "-- 技艺价格 --",
        fontSize = 13, fontFamily = "sans", fontColor = C.gold, fontWeight = "bold", marginTop = 2, textAlign = "center",
    })
    local skillTiers = {
        { key = "skill_beginner", label = "入门" },
        { key = "skill_advanced", label = "进阶" },
        { key = "skill_expert",   label = "专精" },
    }
    for _, tier in ipairs(skillTiers) do
        local minKey = tier.key .. "_min"
        local maxKey = tier.key .. "_max"
        local curMin = DataOverride.GetOverrides("shopPrices")[minKey] or defaults[minKey]
        local curMax = DataOverride.GetOverrides("shopPrices")[maxKey] or defaults[maxKey]
        table.insert(children, UI.Label {
            text = tier.label, fontSize = 10, fontFamily = "sans", fontColor = C.accent, marginTop = 4, fontWeight = "bold",
        })
        table.insert(children, SliderRow("最低", 0, 300, curMin, function(v)
            DataOverride.SetFlat("shopPrices", minKey, math.floor(v + 0.5), defaults[minKey])
        end, { labelWidth = 40 }))
        table.insert(children, SliderRow("最高", 0, 300, curMax, function(v)
            DataOverride.SetFlat("shopPrices", maxKey, math.floor(v + 0.5), defaults[maxKey])
        end, { labelWidth = 40 }))
    end

    -- ====== 乐器价格 ======
    table.insert(children, UI.Label {
        text = "-- 乐器价格 --",
        fontSize = 13, fontFamily = "sans", fontColor = C.gold, fontWeight = "bold", marginTop = 8, textAlign = "center",
    })
    local instTiers = {
        { key = "inst_common",    label = "普通" },
        { key = "inst_tuned",     label = "调校" },
        { key = "inst_custom",    label = "定制" },
        { key = "inst_legendary", label = "典藏" },
    }
    for _, tier in ipairs(instTiers) do
        local minKey = tier.key .. "_min"
        local maxKey = tier.key .. "_max"
        local curMin = DataOverride.GetOverrides("shopPrices")[minKey] or defaults[minKey]
        local curMax = DataOverride.GetOverrides("shopPrices")[maxKey] or defaults[maxKey]
        table.insert(children, UI.Label {
            text = tier.label, fontSize = 10, fontFamily = "sans", fontColor = C.accent, marginTop = 4, fontWeight = "bold",
        })
        table.insert(children, SliderRow("最低", 0, 400, curMin, function(v)
            DataOverride.SetFlat("shopPrices", minKey, math.floor(v + 0.5), defaults[minKey])
        end, { labelWidth = 40 }))
        table.insert(children, SliderRow("最高", 0, 400, curMax, function(v)
            DataOverride.SetFlat("shopPrices", maxKey, math.floor(v + 0.5), defaults[maxKey])
        end, { labelWidth = 40 }))
    end

    -- ====== 典藏概率 ======
    table.insert(children, UI.Label {
        text = "-- 概率 --",
        fontSize = 13, fontFamily = "sans", fontColor = C.gold, fontWeight = "bold", marginTop = 8, textAlign = "center",
    })
    local curLegPct = DataOverride.GetOverrides("shopPrices").legendary_pct or defaults.legendary_pct
    table.insert(children, SliderRow("典藏概率", 0, 100, curLegPct, function(v)
        DataOverride.SetFlat("shopPrices", "legendary_pct", math.floor(v + 0.5), defaults.legendary_pct)
    end, { labelWidth = 60, format = "%.0f%%" }))

    return UI.ScrollView {
        width = "100%", flexGrow = 1, flexShrink = 1, gap = 1,
        paddingHorizontal = 8, paddingVertical = 6,
        children = children,
    }
end

return M

