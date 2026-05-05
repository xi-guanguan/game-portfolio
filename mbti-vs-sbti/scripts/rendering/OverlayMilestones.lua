-- ============================================================================
-- OverlayMilestones.lua — 里程碑覆盖层面板 (P4-B2)
-- 底部指挥面板"里程碑"按钮打开，全屏覆盖层展示已解锁/未解锁里程碑
-- ============================================================================

local UI = require("urhox-libs/UI")
local RC = require("rendering.RenderConfig")
local Milestones = require("systems.milestones")

local OMS = {}

---@type table|nil
local panel_ = nil
local isOpen_ = false

-- 解锁/未解锁配色
local COLOR_UNLOCKED = { 220, 195, 80 }   -- 金色
local COLOR_LOCKED   = { 80, 85, 100 }    -- 暗灰
local BG_UNLOCKED    = { 50, 45, 20, 180 }
local BG_LOCKED      = { 30, 32, 40, 140 }

-- ============================================================================
-- 创建 UI 面板（Start 时调用一次）
-- ============================================================================

function OMS.create()
    local ns = RC.NINE_SLICE.PANEL_CRYSTAL
    panel_ = UI.Panel {
        id = "overlay_milestones",
        visible = false,
        position = "absolute", top = 0, left = 0, right = 0, bottom = 0,
        justifyContent = "center", alignItems = "center",
        backgroundColor = { 0, 0, 0, 180 },
        children = {
            UI.Panel {
                id = "oms_card",
                width = "90%", maxWidth = 380,
                maxHeight = "80%",
                padding = 10,
                gap = 0,
                backgroundImage = ns.image,
                backgroundFit = "sliced",
                backgroundSlice = ns.slice,
                children = {
                    -- 顶栏：标题 + 进度 + 关闭按钮
                    UI.Panel {
                        width = "100%",
                        flexDirection = "row",
                        justifyContent = "space-between",
                        alignItems = "center",
                        paddingBottom = 14,
                        children = {
                            UI.Panel {
                                flexDirection = "row",
                                alignItems = "center",
                                gap = 8,
                                children = {
                                    UI.Label {
                                        text = "里程碑",
                                        fontSize = 17,
                                        fontColor = { 220, 195, 80, 255 },
                                    },
                                    UI.Label {
                                        id = "oms_progress",
                                        text = "",
                                        fontSize = 11,
                                        fontColor = { 160, 150, 120, 180 },
                                    },
                                },
                            },
                            UI.Panel {
                                width = 32, height = 32,
                                alignItems = "center",
                                justifyContent = "center",
                                onClick = function()
                                    OMS.close()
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
                        backgroundColor = { 120, 110, 50, 50 },
                    },
                    -- 内容区域（动态填充）
                    UI.Panel {
                        id = "oms_content",
                        width = "100%",
                        gap = 6,
                        paddingTop = 12,
                        paddingBottom = 12,
                        flexShrink = 1,
                        overflow = "scroll",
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

function OMS.refresh()
    if not panel_ then return end
    local content = panel_:FindById("oms_content")
    local progressLabel = panel_:FindById("oms_progress")
    if not content then return end

    content:ClearChildren()

    local milestones = Milestones.getAll()
    local unlockCount, total = Milestones.getProgress()

    -- 进度文字
    if progressLabel then
        progressLabel:SetText(string.format("(%d/%d)", unlockCount, total))
    end

    -- 空状态
    if #milestones == 0 then
        content:AddChild(UI.Label {
            text = "暂无里程碑",
            fontSize = 13,
            fontColor = { 110, 120, 150, 180 },
            textAlign = "center",
        })
        return
    end

    -- 已解锁的排前面
    local sorted = {}
    for _, m in ipairs(milestones) do table.insert(sorted, m) end
    table.sort(sorted, function(a, b)
        if a.unlocked ~= b.unlocked then return a.unlocked end
        return false  -- 保持原始顺序
    end)

    for _, m in ipairs(sorted) do
        local isU = m.unlocked
        local color = isU and COLOR_UNLOCKED or COLOR_LOCKED
        local bg = isU and BG_UNLOCKED or BG_LOCKED

        content:AddChild(UI.Panel {
            width = "100%",
            flexDirection = "row",
            alignItems = "center",
            padding = 8,
            gap = 10,
            backgroundColor = bg,
            borderRadius = 6,
            borderWidth = 1,
            borderColor = { color[1], color[2], color[3], isU and 60 or 20 },
            children = {
                -- 图标徽章
                UI.Panel {
                    width = 32, height = 32,
                    justifyContent = "center", alignItems = "center",
                    backgroundColor = { color[1], color[2], color[3], isU and 30 or 10 },
                    borderRadius = 6,
                    borderWidth = 1,
                    borderColor = { color[1], color[2], color[3], isU and 80 or 25 },
                    children = {
                        UI.Label {
                            text = m.icon,
                            fontSize = 12,
                            fontColor = { color[1], color[2], color[3], isU and 255 or 80 },
                        },
                    },
                },
                -- 名称 + 描述
                UI.Panel {
                    flexShrink = 1, flexGrow = 1,
                    gap = 2,
                    children = {
                        UI.Label {
                            text = m.name,
                            fontSize = 13,
                            fontColor = { color[1], color[2], color[3], isU and 255 or 120 },
                        },
                        UI.Label {
                            text = isU and m.desc or "???",
                            fontSize = 10,
                            fontColor = { color[1], color[2], color[3], isU and 160 or 60 },
                        },
                    },
                },
                -- 状态标记
                UI.Label {
                    text = isU and "✓" or "🔒",
                    fontSize = 14,
                    fontColor = { color[1], color[2], color[3], isU and 200 or 60 },
                },
            },
        })
    end
end

-- ============================================================================
-- 公开 API
-- ============================================================================

function OMS.open()
    if not panel_ then return end
    OMS.refresh()
    panel_:SetVisible(true)
    isOpen_ = true
end

function OMS.close()
    if not panel_ then return end
    panel_:SetVisible(false)
    isOpen_ = false
end

function OMS.toggle()
    if isOpen_ then OMS.close() else OMS.open() end
end

---@return boolean
function OMS.isOpen()
    return isOpen_
end

function OMS.reset()
    isOpen_ = false
    if panel_ then panel_:SetVisible(false) end
end

return OMS
