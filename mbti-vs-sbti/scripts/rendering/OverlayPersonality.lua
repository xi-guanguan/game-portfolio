-- ============================================================================
-- OverlayPersonality.lua — 人格纵览覆盖层 (P5-2)
-- 底部指挥面板"人格"按钮打开，全屏覆盖层查看 16 种 MBTI 人格等级
-- 设计参考：渲染层设计.md §8.7
-- ============================================================================

local UI  = require("urhox-libs/UI")
local RC  = require("rendering.RenderConfig")
local MA  = require("rendering.MechanismAdapter")
local CFG = require("data.config")

local OPP = {}

---@type table|nil
local panel_ = nil
local isOpen_ = false

-- ============================================================================
-- 4×4 网格布局：按色组分行
-- 行1: analysts  (紫/北) INTJ INTP ENTJ ENTP
-- 行2: diplomats (绿/南) INFJ INFP ENFJ ENFP
-- 行3: sentinels (蓝/西) ISTJ ISFJ ESTJ ESFJ
-- 行4: explorers (黄/东) ISTP ISFP ESTP ESFP
-- ============================================================================
local GRID_ROWS = {
    { group = "analysts",  codes = { "INTJ", "INTP", "ENTJ", "ENTP" } },
    { group = "diplomats", codes = { "INFJ", "INFP", "ENFJ", "ENFP" } },
    { group = "sentinels", codes = { "ISTJ", "ISFJ", "ESTJ", "ESFJ" } },
    { group = "explorers", codes = { "ISTP", "ISFP", "ESTP", "ESFP" } },
}

-- 等级名称（与 config PERSONALITY_LEVELS 对齐）
local LEVEL_NAMES = { [0]="基础", "觉醒", "成长", "强化", "精英", "极致" }

-- 八维度展示顺序
local SIDE_ORDER = { "E", "I", "S", "N", "T", "F", "J", "P" }

-- ============================================================================
-- 创建 UI 面板（Start 时调用一次）
-- ============================================================================

--- 创建覆盖层 UI 面板
---@return table panel UI.Panel
function OPP.create()
    local ns = RC.NINE_SLICE.PANEL_GEM
    panel_ = UI.Panel {
        id = "overlay_personality",
        visible = false,
        position = "absolute", top = 0, left = 0, right = 0, bottom = 0,
        justifyContent = "center", alignItems = "center",
        backgroundColor = { 0, 0, 0, 180 },
        children = {
            UI.Panel {
                id = "opp_card",
                width = "92%", maxWidth = 400,
                maxHeight = "85%",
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
                        paddingBottom = 12,
                        children = {
                            UI.Label {
                                text = "人格总览",
                                fontSize = 17,
                                fontColor = { 150, 180, 255, 255 },
                            },
                            UI.Panel {
                                width = 32, height = 32,
                                alignItems = "center",
                                justifyContent = "center",
                                onClick = function()
                                    OPP.close()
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
                        backgroundColor = { 60, 70, 130, 50 },
                    },
                    -- 4×4 网格内容区域（动态填充）
                    UI.Panel {
                        id = "opp_grid",
                        width = "100%",
                        gap = 8,
                        paddingTop = 14,
                        paddingBottom = 10,
                        flexShrink = 1,
                        overflow = "scroll",
                    },
                    -- 底部分隔线
                    UI.Panel {
                        width = "100%", height = 1,
                        backgroundColor = { 60, 70, 130, 50 },
                    },
                    -- 底部八维度汇总
                    UI.Panel {
                        id = "opp_dimensions",
                        width = "100%",
                        paddingTop = 12,
                        gap = 6,
                        alignItems = "center",
                        children = {
                            UI.Label {
                                id = "opp_dim_title",
                                text = "维度经验",
                                fontSize = 11,
                                fontColor = { 120, 140, 190, 160 },
                                textAlign = "center",
                            },
                            UI.Panel {
                                id = "opp_dim_row",
                                width = "100%",
                                flexDirection = "row",
                                justifyContent = "center",
                                gap = 6,
                                flexWrap = "wrap",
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
-- 构建单张人格卡片
-- ============================================================================

--- 构建一张人格卡片
---@param code string MBTI代码 e.g. "ENFJ"
---@param groupColor table {r, g, b}
---@param snapshot table {level, totalExp}
---@return table UI.Panel
local function buildCard(code, groupColor, snapshot)
    local troop = CFG.TROOP_TYPES[code]
    local level = snapshot and snapshot.level or 0
    local totalExp = snapshot and snapshot.totalExp or 0
    local lvName = LEVEL_NAMES[level] or "?"
    local gc = groupColor

    -- 等级越高亮度越高
    local alpha = math.min(255, 120 + level * 28)
    local bgAlpha = math.min(200, 80 + level * 20)

    return UI.Panel {
        width = "23%",
        aspectRatio = 1.15,
        justifyContent = "center",
        alignItems = "center",
        gap = 2,
        backgroundColor = { gc[1], gc[2], gc[3], bgAlpha * 0.15 },
        borderRadius = 10,
        borderWidth = level >= 3 and 2 or 1,
        borderColor = { gc[1], gc[2], gc[3], alpha },
        padding = 4,
        children = {
            -- MBTI 代码
            UI.Label {
                text = code,
                fontSize = 13,
                fontColor = { gc[1], gc[2], gc[3], alpha },
                textAlign = "center",
            },
            -- 角色名
            UI.Label {
                text = troop and troop.name or "",
                fontSize = 9,
                fontColor = { 180, 190, 210, 160 },
                textAlign = "center",
            },
            -- 等级
            UI.Label {
                text = "Lv." .. tostring(level),
                fontSize = 12,
                fontColor = level >= 3
                    and { 255, 220, 120, 255 }
                    or { 200, 210, 230, 200 },
                textAlign = "center",
            },
            -- 等级名称（小字）
            UI.Label {
                text = lvName,
                fontSize = 8,
                fontColor = { 140, 150, 175, 130 },
                textAlign = "center",
            },
        },
    }
end

-- ============================================================================
-- 构建维度徽章
-- ============================================================================

--- 构建一个维度经验徽章
---@param side string "E"/"I"/...
---@param count number 该侧经验值
---@return table UI.Panel
local function buildDimBadge(side, count)
    -- 根据维度分配颜色
    local dimColors = {
        E = { 255, 180, 80 },  I = { 100, 160, 255 },
        S = { 80, 200, 140 },  N = { 200, 130, 255 },
        T = { 120, 200, 255 }, F = { 255, 130, 160 },
        J = { 160, 180, 255 }, P = { 255, 200, 100 },
    }
    local dc = dimColors[side] or { 180, 180, 180 }
    local intensity = math.min(255, 100 + count * 30)

    return UI.Panel {
        flexDirection = "row",
        alignItems = "center",
        gap = 3,
        paddingLeft = 6, paddingRight = 6,
        paddingTop = 3, paddingBottom = 3,
        backgroundColor = { dc[1], dc[2], dc[3], 20 },
        borderRadius = 8,
        borderWidth = 1,
        borderColor = { dc[1], dc[2], dc[3], 50 },
        children = {
            UI.Label {
                text = side,
                fontSize = 12,
                fontColor = { dc[1], dc[2], dc[3], intensity },
            },
            UI.Label {
                text = tostring(count),
                fontSize = 12,
                fontColor = { 200, 210, 230, 200 },
            },
        },
    }
end

-- ============================================================================
-- 刷新内容
-- ============================================================================

--- 刷新人格网格内容（每次打开时调用）
function OPP.refresh()
    if not panel_ then return end
    local grid = panel_:FindById("opp_grid")
    local dimRow = panel_:FindById("opp_dim_row")
    if not grid then return end

    grid:ClearChildren()

    -- 获取快照数据
    local snapshot = MA.Personality.getSnapshot()
    local sideSnap = MA.Personality.getSideSnapshot()

    -- 4×4 网格
    for _, row in ipairs(GRID_ROWS) do
        local gc = RC.COLOR_GROUPS[row.group]
        local groupColor = gc and gc.color or { 180, 180, 180 }

        local rowPanel = UI.Panel {
            width = "100%",
            flexDirection = "row",
            justifyContent = "space-between",
            gap = 6,
        }

        for _, code in ipairs(row.codes) do
            local cardData = snapshot[code]
            rowPanel:AddChild(buildCard(code, groupColor, cardData))
        end

        grid:AddChild(rowPanel)
    end

    -- 八维度汇总
    if dimRow then
        dimRow:ClearChildren()
        for _, side in ipairs(SIDE_ORDER) do
            local sd = sideSnap[side]
            local count = sd and sd.choices or 0
            dimRow:AddChild(buildDimBadge(side, count))
        end
    end
end

-- ============================================================================
-- 公开 API
-- ============================================================================

function OPP.open()
    if not panel_ then return end
    OPP.refresh()
    panel_:SetVisible(true)
    isOpen_ = true
end

function OPP.close()
    if not panel_ then return end
    panel_:SetVisible(false)
    isOpen_ = false
end

function OPP.toggle()
    if isOpen_ then OPP.close() else OPP.open() end
end

---@return boolean
function OPP.isOpen()
    return isOpen_
end

function OPP.reset()
    isOpen_ = false
    if panel_ then panel_:SetVisible(false) end
end

return OPP
