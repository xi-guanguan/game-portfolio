-- ============================================================================
-- debug_tabs/InstrumentsTab.lua - 乐器 Tab
-- ============================================================================

local UI = require("urhox-libs/UI")
local DataOverride = require("core.DataOverride")
local InstrumentData = require("data.InstrumentData")
local Shared = require("widgets.debug_tabs._Shared")

local C = Shared.C

local M = {}

function M.Build()
    local children = {}
    local instTiers = { "starter", "common", "tuned", "custom", "legendary" }

    for _, tier in ipairs(instTiers) do
        local tierColor = InstrumentData.TIER_COLOR[tier] or C.gold
        local tierLabel = InstrumentData.TIER_LABEL[tier] or tier

        table.insert(children, UI.Label {
            text = "-- " .. tierLabel .. " --",
            fontSize = 13, fontFamily = "sans", fontColor = tierColor, fontWeight = "bold",
            marginTop = 6, textAlign = "center",
        })

        local instruments = InstrumentData.GetByTier(tier)
        for _, baseInst in ipairs(instruments) do
            local inst = InstrumentData.Get(baseInst.id) or baseInst
            local hasOv = DataOverride.HasOverride("instruments", inst.id)

            -- 参数摘要
            local paramsSummary = ""
            if inst.params then
                local parts = {}
                local keys = {}
                for k in pairs(inst.params) do keys[#keys + 1] = k end
                table.sort(keys)
                for _, k in ipairs(keys) do
                    local p = inst.params[k]
                    if type(p) == "table" and p.value ~= nil then
                        local lbl = p.label or k
                        local val = p.pct and string.format("%.0f%%", p.value * 100) or tostring(p.value)
                        parts[#parts + 1] = lbl .. "=" .. val
                    end
                end
                if #parts > 0 then paramsSummary = " | " .. table.concat(parts, ", ") end
            end

            table.insert(children, UI.Label {
                text = (hasOv and "[OV] " or "") .. inst.name .. " (" .. inst.id .. ")",
                fontSize = 11, fontFamily = "sans", fontColor = hasOv and C.orange or C.text,
                fontWeight = "bold", marginTop = 4,
            })
            table.insert(children, UI.Label {
                text = (inst.description or "") .. paramsSummary,
                fontSize = 9, fontFamily = "sans", fontColor = C.dim,
            })
            if inst.detail and inst.detail ~= "" then
                table.insert(children, UI.Label {
                    text = inst.detail,
                    fontSize = 9, fontFamily = "sans", fontColor = { 160, 155, 180, 200 },
                })
            end

            -- 参数编辑滑条
            local rawInst = InstrumentData.GetRaw(baseInst.id) or baseInst
            local paramSliders = Shared.BuildParamsSliders("instruments", inst.id, inst.params, rawInst.params)
            for _, w in ipairs(paramSliders) do
                table.insert(children, w)
            end

            -- SFX 绑定选择
            table.insert(children, Shared.BuildSFXBindingRow(inst.id))

            -- 分隔线
            table.insert(children, UI.Panel {
                width = "100%", height = 1, backgroundColor = { 60, 50, 80, 80 },
                marginTop = 2,
            })
        end
    end

    return UI.ScrollView {
        width = "100%", flexGrow = 1, flexShrink = 1, gap = 1,
        paddingHorizontal = 8, paddingVertical = 6,
        children = children,
    }
end

return M

