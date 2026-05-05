-- ============================================================================
-- CareerModal - 比赛生涯弹窗 + 最近战绩全屏弹窗
-- 从 TitleScreen 提取
-- ============================================================================

local UI = require("urhox-libs/UI")
local AudioManager = require("core.AudioManager")
local CareerManager = require("core.CareerManager")
local Settings = require("core.Settings")

local ModalGlow = require("ui.ModalGlow")
local GT = require("core.GameTheme")
local DMPanel = require("widgets.DMPanel")
local MaterialEditOverlay = require("widgets.MaterialEditOverlay")
local FSC = require("core.FontStyleConfig")
local SFX = AudioManager.SFX

FSC.RegisterBatch({
    ["career.title"]      = { "display", 20 },
    ["career.section"]    = { "sans", 13 },
    ["career.stat_label"] = { "sans", 14 },
    ["career.stat_value"] = { "impact", 14 },
    ["career.record"]     = { "sans", 12 },
    ["career.close_btn"]  = { "sans", 13 },
})

local CareerModal = {}

-- ============================================================================
-- 最近战绩全屏弹窗
-- ============================================================================

---@param root Widget 父容器
---@param data table CareerManager 数据
---@param colors table 颜色配置
---@return Widget modal
local function OpenHistoryModal(root, data, colors)
    local rows = {}
    for i = 1, #data.history do
        local rec = data.history[i]
        local resultLabel, resultColor
        if rec.result == "win" then
            resultLabel = T("career.wins")
            resultColor = colors.win
        elseif rec.result == "loss" then
            resultLabel = T("career.losses")
            resultColor = colors.loss
        else
            resultLabel = T("career.abandons")
            resultColor = colors.abandon
        end

        table.insert(rows, UI.Panel {
            flexDirection = "row", alignItems = "center", width = "100%",
            paddingVertical = 8, paddingHorizontal = 12,
            backgroundColor = (i % 2 == 0) and colors.rowEvenBg or colors.rowOddBg,
            borderRadius = 6,
            children = {
                UI.Label { text = "#" .. i, fontSize = FSC.Get("career.stat_value").size, fontFamily = FSC.Get("career.stat_value").face, fontColor = colors.dim, width = 28, whiteSpace = "nowrap" },
                UI.Label { text = resultLabel, fontSize = FSC.Get("career.stat_label").size, fontFamily = FSC.Get("career.stat_label").face, fontColor = resultColor, fontWeight = "bold", width = 48, whiteSpace = "nowrap" },
                UI.Label { text = T("career.layer_format", { layer = rec.layer }), fontSize = FSC.Get("career.stat_value").size, fontFamily = FSC.Get("career.stat_value").face, fontColor = colors.text, width = 52, whiteSpace = "nowrap" },
                UI.Label {
                    text = T("career.build_format", { skills = rec.skills, relics = rec.relics }),
                    fontSize = FSC.Get("career.record").size, fontFamily = FSC.Get("career.record").face, fontColor = colors.dim, flex = 1, textAlign = "right", whiteSpace = "nowrap",
                },
            },
        })
    end

    if #rows == 0 then
        table.insert(rows, UI.Label {
            text = T("career.no_records"), fontSize = FSC.Get("career.stat_label").size, fontFamily = FSC.Get("career.stat_label").face, fontColor = colors.dim,
            textAlign = "center", marginTop = 20,
        })
    end

    local modal = UI.Modal {
        title = T("career.recent_title"),
        size = Settings.ModalSize("fullscreen"),
        children = {
            UI.ScrollView {
                flex = 1, width = "100%",
                children = {
                    UI.Panel {
                        gap = 4, width = "100%", padding = 8,
                        children = rows,
                    },
                },
            },
        },
    }
    ModalGlow.attach(modal)
    root:AddChild(modal)
    modal:Open()
    return modal
end

-- ============================================================================
-- 比赛生涯弹窗
-- ============================================================================

--- 创建比赛生涯弹窗
---@param root Widget 父容器（用于添加历史子弹窗）
---@return Widget modal
function CareerModal.Create(root)
    local colors = GT.screenColors("career")

    local data = CareerManager.GetData()

    -- 如果尚未加载或无数据
    if not data then
        return ModalGlow.wrap(UI.Modal {
            title = T("career.title"),
            size = "md",
            children = {
                UI.Label {
                    text = T("career.loading"),
                    fontSize = FSC.Get("career.stat_label").size, fontFamily = FSC.Get("career.stat_label").face, fontColor = colors.dim, textAlign = "center",
                },
            },
        })
    end

    -- 胜率百分比
    local winRate = CareerManager.GetWinRate()
    local winPct = string.format("%.0f%%", winRate * 100)

    -- 统计概览
    local statsChildren = {
        UI.Panel {
            flexDirection = "row", justifyContent = "space-between", width = "100%",
            children = {
                UI.Label { text = T("career.total_runs"), fontSize = FSC.Get("career.stat_label").size, fontFamily = FSC.Get("career.stat_label").face, fontColor = colors.dim, whiteSpace = "nowrap" },
                UI.Label { text = T("career.runs_unit", { count = data.totalRuns }), fontSize = FSC.Get("career.stat_value").size, fontFamily = FSC.Get("career.stat_value").face, fontColor = colors.text, fontWeight = "bold", whiteSpace = "nowrap" },
            },
        },
        UI.Panel {
            flexDirection = "row", justifyContent = "space-between", width = "100%",
            children = {
                UI.Label { text = T("career.wins"), fontSize = FSC.Get("career.stat_label").size, fontFamily = FSC.Get("career.stat_label").face, fontColor = colors.win, whiteSpace = "nowrap" },
                UI.Label { text = tostring(data.wins), fontSize = FSC.Get("career.stat_value").size, fontFamily = FSC.Get("career.stat_value").face, fontColor = colors.win, fontWeight = "bold", whiteSpace = "nowrap" },
            },
        },
        UI.Panel {
            flexDirection = "row", justifyContent = "space-between", width = "100%",
            children = {
                UI.Label { text = T("career.losses"), fontSize = FSC.Get("career.stat_label").size, fontFamily = FSC.Get("career.stat_label").face, fontColor = colors.loss, whiteSpace = "nowrap" },
                UI.Label { text = tostring(data.losses), fontSize = FSC.Get("career.stat_value").size, fontFamily = FSC.Get("career.stat_value").face, fontColor = colors.loss, fontWeight = "bold", whiteSpace = "nowrap" },
            },
        },
        UI.Panel {
            flexDirection = "row", justifyContent = "space-between", width = "100%",
            children = {
                UI.Label { text = T("career.abandons"), fontSize = FSC.Get("career.stat_label").size, fontFamily = FSC.Get("career.stat_label").face, fontColor = colors.abandon, whiteSpace = "nowrap" },
                UI.Label { text = tostring(data.abandons), fontSize = FSC.Get("career.stat_value").size, fontFamily = FSC.Get("career.stat_value").face, fontColor = colors.abandon, fontWeight = "bold", whiteSpace = "nowrap" },
            },
        },
        -- 分隔线
        UI.Panel { width = "100%", height = 1, backgroundColor = colors.separator, marginTop = 4, marginBottom = 4 },
        UI.Panel {
            flexDirection = "row", justifyContent = "space-between", width = "100%",
            children = {
                UI.Label { text = T("career.win_rate"), fontSize = FSC.Get("career.stat_label").size, fontFamily = FSC.Get("career.stat_label").face, fontColor = colors.dim, whiteSpace = "nowrap" },
                UI.Label { text = winPct, fontSize = FSC.Get("career.stat_value").size, fontFamily = FSC.Get("career.stat_value").face, fontColor = colors.accent, fontWeight = "bold", whiteSpace = "nowrap" },
            },
        },
        UI.Panel {
            flexDirection = "row", justifyContent = "space-between", width = "100%",
            children = {
                UI.Label { text = T("career.best_layer"), fontSize = FSC.Get("career.stat_label").size, fontFamily = FSC.Get("career.stat_label").face, fontColor = colors.dim, whiteSpace = "nowrap" },
                UI.Label { text = tostring(data.bestLayer), fontSize = FSC.Get("career.stat_value").size, fontFamily = FSC.Get("career.stat_value").face, fontColor = colors.accent, fontWeight = "bold", whiteSpace = "nowrap" },
            },
        },
        UI.Panel {
            flexDirection = "row", justifyContent = "space-between", width = "100%",
            children = {
                UI.Label { text = T("career.total_enemies"), fontSize = FSC.Get("career.stat_label").size, fontFamily = FSC.Get("career.stat_label").face, fontColor = colors.dim, whiteSpace = "nowrap" },
                UI.Label { text = tostring(data.totalEnemiesDefeated), fontSize = FSC.Get("career.stat_value").size, fontFamily = FSC.Get("career.stat_value").face, fontColor = colors.text, fontWeight = "bold", whiteSpace = "nowrap" },
            },
        },
    }

    -- 最近战绩摘要 (显示最近3条 + 点击查看全部)
    local previewChildren = {}
    local totalHistory = #data.history
    if totalHistory == 0 then
        table.insert(previewChildren, UI.Label {
            text = T("career.no_records"),
            fontSize = FSC.Get("career.record").size, fontFamily = FSC.Get("career.record").face, fontColor = colors.dim, textAlign = "center", marginTop = 4,
        })
    else
        local previewCount = math.min(totalHistory, 3)
        for i = 1, previewCount do
            local rec = data.history[i]
            local resultLabel, resultColor
            if rec.result == "win" then
                resultLabel = T("career.wins")
                resultColor = colors.win
            elseif rec.result == "loss" then
                resultLabel = T("career.losses")
                resultColor = colors.loss
            else
                resultLabel = T("career.abandons")
                resultColor = colors.abandon
            end
            table.insert(previewChildren, UI.Panel {
                flexDirection = "row", justifyContent = "space-between", width = "100%",
                paddingTop = 2, paddingBottom = 2,
                children = {
                    UI.Label { text = resultLabel, fontSize = FSC.Get("career.record").size, fontFamily = FSC.Get("career.record").face, fontColor = resultColor, fontWeight = "bold", width = 40, whiteSpace = "nowrap" },
                    UI.Label { text = "L" .. tostring(rec.layer), fontSize = FSC.Get("career.record").size, fontFamily = FSC.Get("career.stat_value").face, fontColor = colors.text, width = 30, textAlign = "center", whiteSpace = "nowrap" },
                    UI.Label { text = T("career.build_short", { skills = rec.skills, relics = rec.relics }), fontSize = FSC.Get("career.record").size, fontFamily = FSC.Get("career.record").face, fontColor = colors.dim, flex = 1, textAlign = "right", whiteSpace = "nowrap" },
                },
            })
        end
    end

    ---@type Widget|nil
    local historyModal_ = nil
    local matEditBtn_ = nil

    local modal = UI.Modal {
        title = T("career.title"),
        size = "lg",
        onClose = function()
            -- 关闭时销毁历史子弹窗
            if historyModal_ then
                historyModal_:Destroy()
                historyModal_ = nil
            end
            -- 关闭时销毁材质编辑按钮
            if matEditBtn_ and matEditBtn_.Destroy then
                matEditBtn_:Destroy()
                matEditBtn_ = nil
            end
            if MaterialEditOverlay.IsOpen and MaterialEditOverlay.IsOpen() then
                MaterialEditOverlay.Close()
            end
        end,
        children = {
            UI.ScrollView {
                flex = 1, width = "100%",
                children = {
                    UI.Panel {
                        gap = 6, alignItems = "center", width = "100%", padding = 4,
                        children = {
                            -- 统计概览区
                            (function()
                                local statsPanelChildren = {
                                    DMPanel {
                                        configKey = "career.statsPanel",
                                        position = "absolute", left = 0, top = 0,
                                        width = "100%", height = "100%",
                                        pointerEvents = "none",
                                    },
                                }
                                for _, c in ipairs(statsChildren) do
                                    table.insert(statsPanelChildren, c)
                                end
                                return UI.Panel {
                                    gap = 4, width = "100%", padding = 8,
                                    backgroundColor = { 0, 0, 0, 0 }, borderRadius = 10,
                                    borderWidth = 1, borderColor = colors.sectionBorder,
                                    overflow = "hidden",
                                    boxShadow = nil,
                                    children = statsPanelChildren,
                                }
                            end)(),
                            -- 最近战绩摘要 + 点击入口
                            (function()
                                local histBtn = UI.Button {
                                width = "100%", marginTop = 4,
                                padding = 8, borderRadius = 10,
                                backgroundColor = { 0, 0, 0, 0 },
                                borderWidth = 1, borderColor = colors.sectionBorder,
                                overflow = "hidden",
                                boxShadow = nil,
                                onClick = function()
                                    AudioManager.PlaySFX(SFX.UI_CLICK, 0.5)
                                    if historyModal_ then
                                        historyModal_:Destroy()
                                    end
                                    historyModal_ = OpenHistoryModal(root, data, colors)
                                end,
                                children = {
                                    DMPanel {
                                        configKey = "career.historyPanel",
                                        position = "absolute", left = 0, top = 0,
                                        width = "100%", height = "100%",
                                        pointerEvents = "none",
                                    },
                                    UI.Panel {
                                        flexDirection = "row", justifyContent = "space-between", alignItems = "center", width = "100%",
                                        marginBottom = 4,
                                        children = {
                                            UI.Label { text = T("career.recent_title"), fontSize = FSC.Get("career.section").size, fontFamily = FSC.Get("career.section").face, fontColor = colors.accent, fontWeight = "bold", whiteSpace = "nowrap" },
                                            UI.Label { text = T("career.records_count", { count = totalHistory }), fontSize = FSC.Get("career.record").size, fontFamily = FSC.Get("career.stat_value").face, fontColor = colors.dim, whiteSpace = "nowrap" },
                                        },
                                    },
                                    table.unpack(previewChildren),
                                },
                            }
                                return histBtn
                            end)(),
                        },
                    },
                },
            },
        },
    }

    ModalGlow.attach(modal)

    -- 编辑材质按钮（仅GM模式）
    matEditBtn_ = MaterialEditOverlay.CreateEditButton("Career", root, { bottom = 80 })
    if matEditBtn_ then root:AddChild(matEditBtn_) end

    return modal
end

return CareerModal

