-- ============================================================================
-- debug_tabs/EnemiesTab.lua - 敌人 Tab
-- ============================================================================

local UI = require("urhox-libs/UI")
local DataOverride = require("core.DataOverride")
local EnemyData = require("data.EnemyData")
local Shared = require("widgets.debug_tabs._Shared")

local C = Shared.C
local SliderRow = Shared.SliderRow

local M = {}

function M.Build()
    local children = {}
    local enemyTiers = { "normal", "elite", "boss" }
    local tierLabels = { normal = "普通", elite = "精英", boss = "Boss" }
    local tierColors = {
        normal = { 180, 170, 200, 255 },
        elite  = { 255, 215, 0, 255 },
        boss   = { 255, 80, 80, 255 },
    }

    local enemyFields = {
        { field = "hp",              label = "HP",   min = 10, max = 300 },
        { field = "baseDamageSmall", label = "奏伤", min = 0,  max = 50 },
        { field = "bonusSmall",      label = "奏加", min = 0,  max = 20 },
        { field = "defendBase",      label = "防御", min = 0,  max = 30 },
        { field = "defendConsecutive", label = "连防", min = 0, max = 40 },
        { field = "chargeCap",       label = "蓄力帽", min = 1, max = 5 },
        { field = "goldReward",      label = "金币", min = 0,  max = 200 },
    }
    local enemyBigFields = {
        { field = "baseDamageBig", label = "鸣伤", min = 0, max = 60 },
        { field = "bonusBig",      label = "鸣加", min = 0, max = 20 },
    }
    local aiWeightFields = {
        { field = "charge",      label = "蓄力", min = 0, max = 100 },
        { field = "attackSmall", label = "奏攻", min = 0, max = 100 },
        { field = "attackBig",   label = "鸣攻", min = 0, max = 100 },
        { field = "defend",      label = "防御", min = 0, max = 100 },
    }

    for _, tier in ipairs(enemyTiers) do
        table.insert(children, UI.Label {
            text = "-- " .. tierLabels[tier] .. " --",
            fontSize = 13, fontFamily = "sans", fontColor = tierColors[tier], fontWeight = "bold",
            marginTop = 6, textAlign = "center",
        })

        local ids = EnemyData.GetByTier(tier)
        for _, eid in ipairs(ids) do
            local raw = EnemyData.GetRaw(eid)
            if not raw then goto continue_enemy end
            local enemy = EnemyData.Get(eid) or raw
            local hasOv = DataOverride.HasOverride("enemies", eid)

            table.insert(children, UI.Label {
                text = (hasOv and "[OV] " or "") .. enemy.name .. " (" .. eid .. ")",
                fontSize = 11, fontFamily = "sans", fontColor = hasOv and C.orange or C.text,
                fontWeight = "bold", marginTop = 4,
            })

            for _, def in ipairs(enemyFields) do
                local curVal = enemy[def.field] or raw[def.field] or 0
                table.insert(children, SliderRow(def.label, def.min, def.max, curVal, function(v)
                    DataOverride.Set("enemies", eid, def.field, math.floor(v + 0.5), raw[def.field])
                end, { labelWidth = 50 }))
            end

            if raw.canAttackBig then
                for _, def in ipairs(enemyBigFields) do
                    local curVal = enemy[def.field] or raw[def.field] or 0
                    table.insert(children, SliderRow(def.label, def.min, def.max, curVal, function(v)
                        DataOverride.Set("enemies", eid, def.field, math.floor(v + 0.5), raw[def.field])
                    end, { labelWidth = 50 }))
                end
            end

            local failPct = (enemy.rhythmFailChance or raw.rhythmFailChance or 0) * 100
            table.insert(children, SliderRow("失败率", 0, 100, failPct, function(v)
                DataOverride.Set("enemies", eid, "rhythmFailChance", v / 100, raw.rhythmFailChance)
            end, { labelWidth = 50, format = "%.0f%%" }))

            table.insert(children, UI.Label {
                text = "AI权重:", fontSize = 9, fontFamily = "sans", fontColor = C.accent, marginTop = 2,
            })
            local rawAW = raw.aiWeights or {}
            local curAW = enemy.aiWeights or rawAW
            for _, def in ipairs(aiWeightFields) do
                if def.field ~= "attackBig" or raw.canAttackBig then
                    local curVal = curAW[def.field] or 0
                    table.insert(children, SliderRow(def.label, def.min, def.max, curVal, function(v)
                        DataOverride.SetSub("enemies", eid, "aiWeights", def.field, math.floor(v + 0.5), rawAW[def.field])
                    end, { labelWidth = 50 }))
                end
            end

            table.insert(children, UI.Panel {
                width = "100%", height = 1, backgroundColor = { 60, 50, 80, 80 }, marginTop = 2,
            })

            ::continue_enemy::
        end
    end

    return UI.ScrollView {
        width = "100%", flexGrow = 1, flexShrink = 1, gap = 1,
        paddingHorizontal = 8, paddingVertical = 6,
        children = children,
    }
end

return M

