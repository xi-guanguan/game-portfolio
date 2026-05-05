-- ============================================================================
-- debug_tabs/LogTab.lua - 日志 Tab
-- ============================================================================

local UI = require("urhox-libs/UI")
local DataOverride = require("core.DataOverride")
local AudioManager = require("core.AudioManager")
local Shared = require("widgets.debug_tabs._Shared")

local C = Shared.C
local SFX = AudioManager.SFX

local M = {}

function M.Build()
    local log = DataOverride.GetLog()
    local children = {}

    -- 操作按钮
    table.insert(children, UI.Panel {
        flexDirection = "row", gap = 8, width = "100%", marginBottom = 6,
        children = {
            UI.Button {
                text = "清除日志", width = 80, height = 28, fontSize = 11, fontFamily = "sans",
                backgroundColor = { 80, 30, 30, 180 },
                textColor = C.red,
                borderWidth = 1, borderColor = { 150, 60, 60, 150 }, borderRadius = 6,
                onClick = function()
                    DataOverride.ClearLog()
                    AudioManager.PlaySFX(SFX.UI_CLICK, 0.4)
                end,
            },
            UI.Label {
                text = "共 " .. #log .. " 条",
                fontSize = 11, fontFamily = "sans", fontColor = C.dim,
            },
        },
    })

    -- 日志条目（倒序显示最新的）
    if #log == 0 then
        table.insert(children, UI.Label {
            text = "(暂无日志)", fontSize = 12, fontFamily = "sans", fontColor = C.dim,
            marginTop = 20, textAlign = "center",
        })
    else
        for i = #log, math.max(1, #log - 99), -1 do
            local entry = log[i]
            local timeStr = Shared.FormatTime(entry.time)
            local path = entry.module
            if entry.key and entry.key ~= "" then
                path = path .. "." .. entry.key
            end
            path = path .. "." .. entry.field

            local valueStr = ""
            if entry.field == "RESET" or entry.field == "RESET_ALL" or entry.field == "IMPORT" then
                valueStr = entry.field
            else
                valueStr = Shared.FormatValue(entry.old) .. " -> " .. Shared.FormatValue(entry.new)
            end

            table.insert(children, UI.Label {
                text = "[" .. timeStr .. "] " .. path .. ": " .. valueStr,
                fontSize = 9, fontFamily = "sans", fontColor = C.dim,
                width = "100%",
            })
        end
    end

    return UI.ScrollView {
        width = "100%", flexGrow = 1, flexShrink = 1, gap = 2,
        paddingHorizontal = 8, paddingVertical = 6,
        children = children,
    }
end

return M

