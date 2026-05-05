-- ============================================================================
-- ShareCard.lua — 分享卡片覆盖层 (P4-C3)
-- 结算时展示人格雷达图 + 战绩摘要，采用 UI overlay 模式
-- 雷达图通过自定义 Widget:Render(nvg) 内嵌 NanoVG 绘制
-- ============================================================================

local UI = require("urhox-libs/UI")
local RC = require("rendering.RenderConfig")
local Milestones = require("systems.milestones")

local SC = {}

---@type table|nil
local panel_ = nil
local isOpen_ = false

-- 缓存的分享数据（由 setData 填充）
local shareData_ = nil

-- ============================================================================
-- 自定义雷达图 Widget
-- ============================================================================

local RadarChart = UI.Widget:Extend("RadarChart")

function RadarChart:Init(props)
    props = props or {}
    props.width = props.width or 200
    props.height = props.height or 200
    UI.Widget.Init(self, props)
end

function RadarChart:Render(nvg)
    local l = self:GetAbsoluteLayout()
    if not l then return end

    local data = self.props.data  -- { E=n, I=n, S=n, N=n, T=n, F=n, J=n, P=n }
    if not data then return end

    local cx = l.x + l.w * 0.5
    local cy = l.y + l.h * 0.5
    local maxR = math.min(l.w, l.h) * 0.38  -- 雷达半径（留出标签空间）

    -- 8 维度按顺时针排列（从正上方开始）
    local dims = { "E", "S", "T", "J", "I", "N", "F", "P" }
    local dimLabels = {
        E = "外向", I = "内向",
        S = "实感", N = "直觉",
        T = "思考", F = "情感",
        J = "判断", P = "知觉",
    }

    -- 维度颜色（对立面同色系）
    local dimColors = {
        E = { 241, 196, 15 },   -- 金黄
        I = { 155, 89, 182 },   -- 紫
        S = { 52, 152, 219 },   -- 蓝
        N = { 46, 204, 113 },   -- 绿
        T = { 231, 76, 60 },    -- 红
        F = { 230, 126, 34 },   -- 橙
        J = { 26, 188, 156 },   -- 青
        P = { 243, 156, 18 },   -- 深金
    }

    local numDims = #dims
    local angleStep = (2 * math.pi) / numDims

    -- 计算每个维度的值（归一化到 0-1）
    local maxVal = 0
    for _, d in ipairs(dims) do
        local v = data[d] or 0
        if v > maxVal then maxVal = v end
    end
    if maxVal < 1 then maxVal = 1 end  -- 防止除零

    -- 辅助函数：角度转坐标（从正上方开始，顺时针）
    local function dimPos(i, r)
        local angle = -math.pi / 2 + (i - 1) * angleStep
        return cx + math.cos(angle) * r, cy + math.sin(angle) * r
    end

    -- ── 1. 绘制同心网格 ──
    for ring = 1, 4 do
        local r = (ring / 4) * maxR
        nvgBeginPath(nvg)
        for i = 1, numDims do
            local x, y = dimPos(i, r)
            if i == 1 then
                nvgMoveTo(nvg, x, y)
            else
                nvgLineTo(nvg, x, y)
            end
        end
        nvgClosePath(nvg)
        nvgStrokeColor(nvg, nvgRGBA(180, 170, 150, ring == 4 and 60 or 30))
        nvgStrokeWidth(nvg, 1)
        nvgStroke(nvg)
    end

    -- ── 2. 绘制射线 ──
    for i = 1, numDims do
        local x, y = dimPos(i, maxR)
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, cx, cy)
        nvgLineTo(nvg, x, y)
        nvgStrokeColor(nvg, nvgRGBA(180, 170, 150, 40))
        nvgStrokeWidth(nvg, 1)
        nvgStroke(nvg)
    end

    -- ── 3. 绘制数据多边形（填充 + 描边）──
    nvgBeginPath(nvg)
    for i = 1, numDims do
        local dim = dims[i]
        local val = (data[dim] or 0) / maxVal
        val = math.max(val, 0.08)  -- 最小半径，避免看不到
        local x, y = dimPos(i, val * maxR)
        if i == 1 then
            nvgMoveTo(nvg, x, y)
        else
            nvgLineTo(nvg, x, y)
        end
    end
    nvgClosePath(nvg)
    nvgFillColor(nvg, nvgRGBA(100, 180, 255, 50))
    nvgFill(nvg)
    nvgStrokeColor(nvg, nvgRGBA(120, 200, 255, 180))
    nvgStrokeWidth(nvg, 2)
    nvgStroke(nvg)

    -- ── 4. 绘制数据点 ──
    for i = 1, numDims do
        local dim = dims[i]
        local val = (data[dim] or 0) / maxVal
        val = math.max(val, 0.08)
        local x, y = dimPos(i, val * maxR)
        nvgBeginPath(nvg)
        nvgCircle(nvg, x, y, 3)
        local dc = dimColors[dim]
        nvgFillColor(nvg, nvgRGBA(dc[1], dc[2], dc[3], 220))
        nvgFill(nvg)
    end

    -- ── 5. 绘制维度标签 ──
    nvgFontFace(nvg, "sans")
    nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    for i = 1, numDims do
        local dim = dims[i]
        local labelR = maxR + 18
        local x, y = dimPos(i, labelR)
        local dc = dimColors[dim]
        local val = data[dim] or 0

        -- 维度字母
        nvgFontSize(nvg, 13)
        nvgFillColor(nvg, nvgRGBA(dc[1], dc[2], dc[3], 240))
        nvgText(nvg, x, y - 6, dim)

        -- 维度中文名 + 数值
        nvgFontSize(nvg, 9)
        nvgFillColor(nvg, nvgRGBA(200, 190, 170, 160))
        nvgText(nvg, x, y + 7, string.format("%s(%d)", dimLabels[dim], val))
    end
end

-- ============================================================================
-- 创建 UI 面板（Start 时调用一次）
-- ============================================================================

function SC.create()
    local ns = RC.NINE_SLICE.PANEL_GEM
    panel_ = UI.Panel {
        id = "overlay_share_card",
        visible = false,
        position = "absolute", top = 0, left = 0, right = 0, bottom = 0,
        justifyContent = "center", alignItems = "center",
        backgroundColor = { 0, 0, 0, 200 },
        children = {
            UI.Panel {
                id = "sc_card",
                width = "92%", maxWidth = 380,
                maxHeight = "88%",
                padding = 14, gap = 6,
                alignItems = "center",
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
                        children = {
                            UI.Label {
                                text = "战绩报告",
                                fontSize = 17,
                                fontFamily = "title",
                                fontColor = RC.COLORS.TEXT_GOLD,
                            },
                            UI.Panel {
                                width = 32, height = 32,
                                alignItems = "center",
                                justifyContent = "center",
                                onClick = function() SC.close() end,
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
                        width = "40%", height = 1,
                        backgroundColor = { 220, 190, 80, 50 },
                    },
                    -- MBTI 类型
                    UI.Label {
                        id = "sc_mbti",
                        text = "",
                        fontSize = 22,
                        fontFamily = "title",
                        fontColor = { 180, 200, 255, 255 },
                        textAlign = "center",
                    },
                    -- MBTI 色组名称
                    UI.Label {
                        id = "sc_mbti_group",
                        text = "",
                        fontSize = 11,
                        fontColor = { 200, 190, 170, 160 },
                        textAlign = "center",
                    },
                    -- 雷达图容器
                    UI.Panel {
                        width = "100%",
                        alignItems = "center",
                        justifyContent = "center",
                        paddingTop = 4, paddingBottom = 4,
                        children = {
                            RadarChart {
                                id = "sc_radar",
                                width = 220,
                                height = 220,
                                data = nil,
                            },
                        },
                    },
                    -- 分隔线
                    UI.Panel {
                        width = "30%", height = 1,
                        backgroundColor = { 220, 190, 80, 40 },
                    },
                    -- 战绩摘要
                    UI.Panel {
                        id = "sc_stats_box",
                        width = "100%",
                        gap = 3,
                        paddingTop = 4, paddingBottom = 4,
                    },
                    -- 分隔线
                    UI.Panel {
                        width = "25%", height = 1,
                        backgroundColor = { 220, 190, 80, 30 },
                    },
                    -- 里程碑进度
                    UI.Label {
                        id = "sc_milestones",
                        text = "",
                        fontSize = 10,
                        fontColor = { 220, 195, 80, 180 },
                        textAlign = "center",
                    },
                    -- 品牌标识
                    UI.Label {
                        text = "十六人格大战SBTI",
                        fontSize = 9,
                        fontColor = { 140, 135, 120, 100 },
                        textAlign = "center",
                        marginTop = 4,
                    },
                },
            },
        },
    }
    return panel_
end

-- ============================================================================
-- 设置分享数据
-- ============================================================================

--- 设置分享卡片数据
---@param data table { mbti:string, wave:number, kills:number, bossKills:number, totalDamage:number, talentCount:number, sideSnapshot:table, victory:boolean, endless:boolean }
function SC.setData(data)
    shareData_ = data
end

-- ============================================================================
-- 刷新内容
-- ============================================================================

function SC.refresh()
    if not panel_ or not shareData_ then return end
    local d = shareData_

    -- MBTI 类型
    local mbtiLabel = panel_:FindById("sc_mbti")
    if mbtiLabel then
        mbtiLabel:SetText(d.mbti or "????")
        -- 色组着色
        local groupName = RC.MBTI_TO_GROUP[d.mbti]
        local groupInfo = groupName and RC.COLOR_GROUPS[groupName]
        if groupInfo then
            local gc = groupInfo.color
            mbtiLabel:SetFontColor({ gc[1], gc[2], gc[3], 255 })
        end
    end

    -- 色组名称
    local groupLabel = panel_:FindById("sc_mbti_group")
    if groupLabel then
        local groupName = RC.MBTI_TO_GROUP[d.mbti]
        local groupInfo = groupName and RC.COLOR_GROUPS[groupName]
        if groupInfo then
            groupLabel:SetText(groupInfo.name)
        end
    end

    -- 雷达图数据
    local radar = panel_:FindById("sc_radar")
    if radar and d.sideSnapshot then
        -- 从 sideSnapshot 提取 choices 数据
        local radarData = {}
        for side, info in pairs(d.sideSnapshot) do
            radarData[side] = info.choices or 0
        end
        radar.props.data = radarData
    end

    -- 战绩摘要
    local statsBox = panel_:FindById("sc_stats_box")
    if statsBox then
        statsBox:ClearChildren()
        local waveLabel = d.victory and "通关波次" or "存活波次"
        local items = {
            { label = waveLabel, value = tostring(d.wave or 0) },
            { label = "击杀数",   value = string.format("%d (BOSS: %d)", d.kills or 0, d.bossKills or 0) },
            { label = "总伤害",   value = tostring(math.floor(d.totalDamage or 0)) },
            { label = "天赋数",   value = tostring(d.talentCount or 0) },
        }
        for _, item in ipairs(items) do
            statsBox:AddChild(UI.Panel {
                width = "90%",
                flexDirection = "row",
                justifyContent = "space-between",
                alignSelf = "center",
                paddingTop = 2, paddingBottom = 2,
                children = {
                    UI.Label {
                        text = item.label,
                        fontSize = 12,
                        fontColor = { 200, 190, 170, 200 },
                    },
                    UI.Label {
                        text = item.value,
                        fontSize = 12,
                        fontColor = { 255, 245, 220, 240 },
                    },
                },
            })
        end
    end

    -- 里程碑进度
    local msLabel = panel_:FindById("sc_milestones")
    if msLabel then
        local unlocked, total = Milestones.getProgress()
        msLabel:SetText(string.format("成就: %d/%d", unlocked, total))
    end
end

-- ============================================================================
-- 公开 API
-- ============================================================================

function SC.open()
    if not panel_ then return end
    SC.refresh()
    panel_:SetVisible(true)
    isOpen_ = true
end

function SC.close()
    if not panel_ then return end
    panel_:SetVisible(false)
    isOpen_ = false
end

function SC.toggle()
    if isOpen_ then SC.close() else SC.open() end
end

---@return boolean
function SC.isOpen()
    return isOpen_
end

function SC.reset()
    isOpen_ = false
    shareData_ = nil
    if panel_ then panel_:SetVisible(false) end
end

return SC
