-- ============================================================================
-- debug_tabs/SkillsTab.lua - 技艺 Tab
-- ============================================================================

local UI = require("urhox-libs/UI")
local DataOverride = require("core.DataOverride")
local SkillData = require("data.SkillData")
local Shared = require("widgets.debug_tabs._Shared")

local C = Shared.C

local M = {}

function M.Build()
    local children = {}
    local skillTiers = { "beginner", "advanced", "expert" }

    for _, tier in ipairs(skillTiers) do
        local tierColor = SkillData.TIER_COLOR[tier] or C.accent
        local tierLabel = SkillData.TIER_LABEL[tier] or tier

        table.insert(children, UI.Label {
            text = "-- " .. tierLabel .. " --",
            fontSize = 13, fontFamily = "sans", fontColor = tierColor, fontWeight = "bold",
            marginTop = 6, textAlign = "center",
        })

        local skills = SkillData.GetByTier(tier)
        for _, baseSkill in ipairs(skills) do
            local skill = SkillData.Get(baseSkill.id) or baseSkill
            local hasOv = DataOverride.HasOverride("skills", skill.id)

            local stackTxt = skill.stackable == false and "不可叠加" or ("叠加:" .. tostring(skill.stackable == 0 and "∞" or skill.stackable))
            local paramsSummary = ""
            if skill.params then
                local parts = {}
                local keys = {}
                for k in pairs(skill.params) do keys[#keys + 1] = k end
                table.sort(keys)
                for _, k in ipairs(keys) do
                    local p = skill.params[k]
                    if type(p) == "table" and p.value ~= nil then
                        local lbl = p.label or k
                        local val = p.pct and string.format("%.0f%%", p.value * 100) or tostring(p.value)
                        parts[#parts + 1] = lbl .. "=" .. val
                    end
                end
                if #parts > 0 then paramsSummary = " | " .. table.concat(parts, ", ") end
            end

            table.insert(children, UI.Label {
                text = (hasOv and "[OV] " or "") .. skill.name .. " (" .. skill.id .. ")",
                fontSize = 11, fontFamily = "sans", fontColor = hasOv and C.orange or C.text,
                fontWeight = "bold", marginTop = 4,
            })
            table.insert(children, UI.Label {
                text = stackTxt .. paramsSummary,
                fontSize = 9, fontFamily = "sans", fontColor = C.dim,
            })
            if skill.description and skill.description ~= "" then
                table.insert(children, UI.Label {
                    text = skill.description,
                    fontSize = 9, fontFamily = "sans", fontColor = { 160, 155, 180, 200 },
                })
            end

            -- 参数编辑滑条
            local rawSkill = SkillData.GetRaw(baseSkill.id) or baseSkill
            local paramSliders = Shared.BuildParamsSliders("skills", skill.id, skill.params, rawSkill.params)
            for _, w in ipairs(paramSliders) do
                table.insert(children, w)
            end

            -- SFX 绑定选择
            table.insert(children, Shared.BuildSFXBindingRow(skill.id))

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

