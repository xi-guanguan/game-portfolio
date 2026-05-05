-- ============================================================================
-- debug_tabs/AudioTab.lua - 音效 Tab（音量控制 + SFX 试听）
-- ============================================================================

local UI = require("urhox-libs/UI")
local DataOverride = require("core.DataOverride")
local AudioManager = require("core.AudioManager")
local Shared = require("widgets.debug_tabs._Shared")

local C = Shared.C
local SliderRow = Shared.SliderRow
local SFX = AudioManager.SFX

local M = {}

function M.Build()
    local vols = AudioManager.GetVolumes()
    local children = {}

    -- 音量控制
    table.insert(children, UI.Label {
        text = "-- 音量 --",
        fontSize = 12, fontFamily = "sans", fontColor = C.gold, fontWeight = "bold", marginBottom = 4,
    })

    table.insert(children, SliderRow("主音量", 0, 100, vols.master * 100, function(v)
        local val = v / 100
        AudioManager.SetMasterVolume(val)
        DataOverride.SetFlat("audio", "master", val, vols.master)
        vols.master = val
    end, { labelWidth = 60 }))

    table.insert(children, SliderRow("音乐", 0, 100, vols.music * 100, function(v)
        local val = v / 100
        AudioManager.SetMusicVolume(val)
        DataOverride.SetFlat("audio", "music", val, vols.music)
        vols.music = val
    end, { labelWidth = 60 }))

    table.insert(children, SliderRow("音效", 0, 100, vols.sfx * 100, function(v)
        local val = v / 100
        AudioManager.SetSFXVolume(val)
        DataOverride.SetFlat("audio", "sfx", val, vols.sfx)
        vols.sfx = val
    end, { labelWidth = 60 }))

    -- 音频偏移校准（每首歌节拍对齐）
    table.insert(children, UI.Label {
        text = "-- 节拍偏移校准 --",
        fontSize = 12, fontFamily = "sans", fontColor = C.gold, fontWeight = "bold", marginTop = 8, marginBottom = 2,
    })
    table.insert(children, UI.Label {
        text = "调整后节拍判定窗口整体前移/后移（正=音频延迟）",
        fontSize = 9, fontFamily = "sans", fontColor = C.dim, marginBottom = 4,
    })

    local curOffset = AudioManager.GetAudioOffset()
    local offsetLabel ---@type Widget
    offsetLabel = UI.Label {
        text = string.format("%+dms", math.floor(curOffset * 1000 + 0.5)),
        fontSize = 11, fontFamily = "sans", fontColor = C.text, width = 52, textAlign = "right",
    }

    table.insert(children, UI.Panel {
        flexDirection = "row", alignItems = "center", gap = 4, width = "100%",
        children = {
            UI.Label { text = "偏移", fontSize = 10, fontFamily = "sans", fontColor = C.accent, width = 40 },
            UI.Slider {
                flex = 1, height = 24,
                min = -300, max = 300, value = math.floor(curOffset * 1000 + 0.5),
                onChange = function(self, v)
                    local sec = v / 1000
                    AudioManager.SetAudioOffset(sec)
                    if offsetLabel and offsetLabel.SetStyle then
                        offsetLabel:SetStyle({ text = string.format("%+dms", math.floor(v + 0.5)) })
                    end
                end,
            },
            offsetLabel,
            UI.Button {
                text = "归零", width = 40, height = 22, fontSize = 9, fontFamily = "sans",
                backgroundColor = { 80, 60, 60, 180 },
                textColor = C.text,
                borderWidth = 1, borderColor = { 120, 80, 80, 150 }, borderRadius = 4,
                onClick = function()
                    AudioManager.SetAudioOffset(0)
                    if offsetLabel and offsetLabel.SetStyle then
                        offsetLabel:SetStyle({ text = "+0ms" })
                    end
                end,
            },
        },
    })

    -- SFX 试听列表
    table.insert(children, UI.Label {
        text = "-- 音效试听 --",
        fontSize = 12, fontFamily = "sans", fontColor = C.gold, fontWeight = "bold", marginTop = 8, marginBottom = 2,
    })
    table.insert(children, UI.Label {
        text = "拖动滑块调音量，点播放即时听到效果",
        fontSize = 9, fontFamily = "sans", fontColor = C.dim, marginBottom = 4,
    })

    -- 收集 SFX 条目并排序
    local sfxList = {}
    for name, path in pairs(SFX) do
        table.insert(sfxList, { name = name, path = path })
    end
    table.sort(sfxList, function(a, b) return a.name < b.name end)

    -- 每个 SFX 的独立音量
    local sfxVolumes = {}
    local audioOv = DataOverride.GetOverrides("audioSfx")
    for _, sfx in ipairs(sfxList) do
        sfxVolumes[sfx.name] = (audioOv[sfx.name] and audioOv[sfx.name].gain) or 0.8
    end

    for _, sfx in ipairs(sfxList) do
        local curGain = sfxVolumes[sfx.name]
        local gainLabel ---@type Widget
        gainLabel = UI.Label {
            text = math.floor(curGain * 100 + 0.5) .. "%",
            fontSize = 9, fontFamily = "sans", fontColor = C.text, width = 38, textAlign = "right",
        }

        table.insert(children, UI.Panel {
            flexDirection = "row", alignItems = "center", gap = 4, width = "100%",
            paddingVertical = 1,
            children = {
                UI.Button {
                    text = "\u{25B6}", width = 26, height = 22, fontSize = 10, fontFamily = "sans",
                    backgroundColor = { 60, 80, 60, 180 },
                    textColor = C.green,
                    borderWidth = 1, borderColor = { 80, 120, 80, 150 }, borderRadius = 4,
                    onClick = function()
                        AudioManager.PlaySFX(sfx.path, sfxVolumes[sfx.name])
                    end,
                },
                UI.Label {
                    text = sfx.name, fontSize = 9, fontFamily = "sans", fontColor = C.accent, width = 100,
                },
                UI.Slider {
                    flex = 1, height = 20,
                    min = 0, max = 200, value = math.floor(curGain * 100 + 0.5),
                    onChange = function(self, v)
                        local val = v / 100
                        sfxVolumes[sfx.name] = val
                        if gainLabel and gainLabel.SetStyle then
                            gainLabel:SetStyle({ text = math.floor(v + 0.5) .. "%" })
                        end
                        AudioManager.SetSFXGainOverride(sfx.name, val)
                        local ovs = DataOverride.GetOverrides("audioSfx")
                        if not ovs[sfx.name] then ovs[sfx.name] = {} end
                        ovs[sfx.name].gain = val
                        DataOverride._ScheduleSave()
                    end,
                },
                gainLabel,
            },
        })
    end

    return UI.ScrollView {
        width = "100%", flexGrow = 1, flexShrink = 1, gap = 4,
        paddingHorizontal = 8, paddingVertical = 6,
        children = children,
    }
end

return M

