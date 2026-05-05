-- ============================================================================
-- OverlayTalentList.lua — 天赋列表覆盖层 (P5-1)
-- 底部指挥面板"天赋"按钮打开，全屏覆盖层查看已获取天赋
-- 设计参考：渲染层设计.md §8.6
-- ============================================================================

local UI = require("urhox-libs/UI")
local RC = require("rendering.RenderConfig")
local MA = require("rendering.MechanismAdapter")

local OTL = {}

---@type table|nil
local panel_ = nil
local isOpen_ = false

-- 稀有度配色
local RARITY_COLORS = {
    N = { 140, 190, 140 },
    R = { 90, 150, 255 },
    E = { 255, 185, 50 },
}

local RARITY_BG = {
    N = { 35, 50, 35, 180 },
    R = { 28, 40, 70, 180 },
    E = { 55, 45, 18, 180 },
}

-- ============================================================================
-- 创建 UI 面板（Start 时调用一次）
-- ============================================================================

--- 创建覆盖层 UI 面板
---@return table panel UI.Panel
function OTL.create()
    local ns = RC.NINE_SLICE.PANEL_CRYSTAL
    panel_ = UI.Panel {
        id = "overlay_talent_list",
        visible = false,
        position = "absolute", top = 0, left = 0, right = 0, bottom = 0,
        justifyContent = "center", alignItems = "center",
        backgroundColor = { 0, 0, 0, 180 },
        children = {
            UI.Panel {
                id = "otl_card",
                width = "90%", maxWidth = 380,
                maxHeight = "80%",
                padding = 10,
                gap = 0,
                backgroundImage = ns.image,
                backgroundFit = "sliced",
                backgroundSlice = ns.slice,
                children = {
                    -- 顶栏：标题 + 关闭按钮
                    UI.Panel {
                        width = "100%",
                        flexDirection = "row",
                        justifyContent = "space-between",
                        alignItems = "center",
                        paddingBottom = 14,
                        children = {
                            UI.Label {
                                text = "已获取天赋",
                                fontSize = 17,
                                fontColor = { 200, 180, 255, 255 },
                            },
                            UI.Panel {
                                width = 32, height = 32,
                                alignItems = "center",
                                justifyContent = "center",
                                onClick = function()
                                    OTL.close()
                                end,
                                children = {
                                    UI.Label {
                                        text = "✕",
                                        fontSize = 16,
                                        fontColor = { 140, 140, 160, 200 },
                                    },
                                },
                            },
                        },
                    },
                    -- 分隔线
                    UI.Panel {
                        width = "100%", height = 1,
                        backgroundColor = { 80, 70, 140, 50 },
                    },
                    -- 内容区域（动态填充）
                    UI.Panel {
                        id = "otl_content",
                        width = "100%",
                        gap = 8,
                        paddingTop = 14,
                        paddingBottom = 14,
                        flexShrink = 1,
                        overflow = "scroll",
                    },
                    -- 底部分隔线
                    UI.Panel {
                        width = "100%", height = 1,
                        backgroundColor = { 80, 70, 140, 50 },
                    },
                    -- 底部汇总
                    UI.Panel {
                        width = "100%",
                        paddingTop = 12,
                        alignItems = "center",
                        children = {
                            UI.Label {
                                id = "otl_summary_text",
                                text = "",
                                fontSize = 11,
                                fontColor = { 150, 135, 195, 180 },
                                textAlign = "center",
                            },
                        },
                    },
                },
            },
        },
    }
    return panel_
end

-- ============================================================================
-- 刷新内容
-- ============================================================================

--- 刷新天赋列表内容（每次打开时调用）
function OTL.refresh()
    if not panel_ then return end
    local content = panel_:FindById("otl_content")
    local summaryText = panel_:FindById("otl_summary_text")
    if not content then return end

    content:ClearChildren()

    local talents = MA.Talent.getSelectedTalents()

    -- 空状态
    if #talents == 0 then
        content:AddChild(UI.Panel {
            width = "100%",
            padding = 28,
            alignItems = "center",
            justifyContent = "center",
            gap = 8,
            children = {
                UI.Label {
                    text = "尚未获得天赋",
                    fontSize = 14,
                    fontColor = { 110, 120, 150, 180 },
                    textAlign = "center",
                },
                UI.Label {
                    text = "战斗中每隔几波可选择天赋，继续加油！",
                    fontSize = 11,
                    fontColor = { 90, 100, 130, 140 },
                    textAlign = "center",
                },
            },
        })
        if summaryText then summaryText:SetText("") end
        return
    end

    -- 逐条添加天赋行
    for i, t in ipairs(talents) do
        local rc = RARITY_COLORS[t.rarity] or { 180, 180, 180 }
        local bg = RARITY_BG[t.rarity] or { 32, 35, 50, 180 }

        content:AddChild(UI.Panel {
            width = "100%",
            flexDirection = "row",
            alignItems = "center",
            padding = 10,
            gap = 10,
            backgroundColor = bg,
            borderRadius = 8,
            children = {
                -- 稀有度徽章
                UI.Panel {
                    width = 30, height = 30,
                    justifyContent = "center", alignItems = "center",
                    backgroundColor = { rc[1], rc[2], rc[3], 30 },
                    borderRadius = 6,
                    borderWidth = 1,
                    borderColor = { rc[1], rc[2], rc[3], 80 },
                    children = {
                        UI.Label {
                            text = t.rarity,
                            fontSize = 14,
                            fontColor = { rc[1], rc[2], rc[3], 255 },
                        },
                    },
                },
                -- 名称 + 效果描述
                UI.Panel {
                    flexShrink = 1, flexGrow = 1,
                    gap = 3,
                    children = {
                        UI.Label {
                            text = t.name,
                            fontSize = 13,
                            fontColor = { rc[1], rc[2], rc[3], 255 },
                        },
                        UI.Label {
                            text = t.desc or "",
                            fontSize = 10,
                            fontColor = { 135, 145, 175, 180 },
                        },
                    },
                },
                -- 获取序号
                UI.Label {
                    text = "#" .. tostring(i),
                    fontSize = 10,
                    fontColor = { 100, 105, 135, 120 },
                },
            },
        })
    end

    -- 汇总统计
    if summaryText then
        local nCount, rCount, eCount = 0, 0, 0
        for _, t in ipairs(talents) do
            if t.rarity == "N" then nCount = nCount + 1
            elseif t.rarity == "R" then rCount = rCount + 1
            elseif t.rarity == "E" then eCount = eCount + 1
            end
        end
        local parts = {}
        if nCount > 0 then table.insert(parts, string.format("普通×%d", nCount)) end
        if rCount > 0 then table.insert(parts, string.format("稀有×%d", rCount)) end
        if eCount > 0 then table.insert(parts, string.format("史诗×%d", eCount)) end
        summaryText:SetText(string.format(
            "共 %d 个天赋 | %s", #talents, table.concat(parts, "  ")))
    end
end

-- ============================================================================
-- 公开 API
-- ============================================================================

function OTL.open()
    if not panel_ then return end
    OTL.refresh()
    panel_:SetVisible(true)
    isOpen_ = true
end

function OTL.close()
    if not panel_ then return end
    panel_:SetVisible(false)
    isOpen_ = false
end

function OTL.toggle()
    if isOpen_ then OTL.close() else OTL.open() end
end

---@return boolean
function OTL.isOpen()
    return isOpen_
end

function OTL.reset()
    isOpen_ = false
    if panel_ then panel_:SetVisible(false) end
end

return OTL
