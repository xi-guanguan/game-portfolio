-- ============================================================================
-- debug_tabs/_Shared.lua - DebugPanel 共享工具（颜色、滑条、参数构建器等）
-- ============================================================================

local UI = require("urhox-libs/UI")
local DataOverride = require("core.DataOverride")
local AudioManager = require("core.AudioManager")

local M = {}

-- ============================================================================
-- 颜色常量
-- ============================================================================
M.C = {
    accent   = { 212, 165, 255, 255 },
    text     = { 220, 210, 240, 255 },
    dim      = { 160, 150, 180, 255 },
    gold     = { 255, 215, 0, 220 },
    bg       = { 30, 22, 50, 240 },
    bgField  = { 50, 35, 80, 120 },
    border   = { 80, 70, 100, 100 },
    tabSel   = { 100, 50, 160, 200 },
    tabNorm  = { 50, 35, 80, 120 },
    green    = { 100, 200, 100, 255 },
    red      = { 255, 100, 100, 255 },
    orange   = { 255, 180, 60, 255 },
}

-- ============================================================================
-- SliderRow - 标签+滑条+数值输入行
-- ============================================================================

--- 创建标签+滑条行
---@param label string
---@param min number
---@param max number
---@param value number
---@param onChange fun(v: number)?
---@param opts? { labelWidth?: number, step?: number, format?: string }
---@return Widget
function M.SliderRow(label, min, max, value, onChange, opts)
    opts = opts or {}
    ---@type any
    local slider_ = nil
    local valField = UI.TextField {
        value = opts.format and string.format(opts.format, value) or tostring(math.floor(value)),
        fontSize = 10, fontFamily = "sans", textColor = M.C.text, width = 48, height = 20,
        textAlign = "right",
        backgroundColor = { 40, 30, 65, 100 },
        borderWidth = 1, borderColor = M.C.border, borderRadius = 3,
        paddingHorizontal = 2,
        onSubmit = function(self, text)
            local num = tonumber(text:match("[%-%.%d]+"))
            if not num then return end
            num = math.max(min, math.min(max, num))
            if opts.step then
                num = math.floor(num / opts.step + 0.5) * opts.step
            end
            local display
            if opts.format then
                display = string.format(opts.format, num)
            else
                display = tostring(math.floor(num))
            end
            self:SetStyle({ value = display })
            if slider_ then slider_:SetStyle({ value = num }) end
            if onChange then onChange(num) end
        end,
    }
    local lastCommitVal_ = value
    slider_ = UI.Slider {
        flex = 1, height = 18,
        min = min, max = max, value = value,
        onChange = function(self, v)
            if opts.step then
                v = math.floor(v / opts.step + 0.5) * opts.step
            end
            local display
            if opts.format then
                display = string.format(opts.format, v)
            else
                display = tostring(math.floor(v))
            end
            valField:SetStyle({ value = display })
            if v == lastCommitVal_ then return end
            lastCommitVal_ = v
            if onChange then onChange(v) end
        end,
    }
    return UI.Panel {
        flexDirection = "row", alignItems = "center", gap = 6, width = "100%",
        children = {
            UI.Label {
                text = label, fontSize = 11, fontFamily = "sans", fontColor = M.C.accent,
                width = opts.labelWidth or 80,
            },
            slider_,
            valField,
        },
    }
end

-- ============================================================================
-- BuildParamsSliders - 为 params 表生成滑条组
-- ============================================================================

---@param moduleName "skills"|"instruments"
---@param id string
---@param params table|nil
---@param rawParams table|nil
---@return table children
function M.BuildParamsSliders(moduleName, id, params, rawParams)
    local items = {}
    if not params then return items end

    local keys = {}
    for k, _ in pairs(params) do keys[#keys + 1] = k end
    table.sort(keys)

    for _, paramName in ipairs(keys) do
        local p = params[paramName]
        if type(p) == "table" and p.value ~= nil then
            local rawP = rawParams and rawParams[paramName]
            local label = p.label or paramName
            local curVal = p.value
            local pMin = p.min or 0
            local pMax = p.max or 100
            local pStep = p.step
            local isPct = p.pct

            local displayVal = isPct and (curVal * 100) or curVal
            local displayMin = isPct and (pMin * 100) or pMin
            local displayMax = isPct and (pMax * 100) or pMax
            local displayStep = pStep and (isPct and (pStep * 100) or pStep) or nil
            local fmt = isPct and "%.0f%%" or (pStep and pStep < 1 and "%.1f" or nil)

            table.insert(items, M.SliderRow(label, displayMin, displayMax, displayVal, function(v)
                local storeVal
                if isPct then
                    storeVal = v / 100
                else
                    storeVal = v
                end
                if not pStep or pStep >= 1 then
                    if not isPct then storeVal = math.floor(storeVal + 0.5) end
                end
                local newEntry = {}
                for ek, ev in pairs(p) do newEntry[ek] = ev end
                newEntry.value = storeVal
                DataOverride.SetSub(moduleName, id, "params", paramName, newEntry, rawP)
            end, {
                labelWidth = 70,
                step = displayStep,
                format = fmt,
            }))
        end
    end

    return items
end

-- ============================================================================
-- BuildSFXBindingRow - 音效绑定选择行
-- ============================================================================

---@param effectId string
---@return Widget
function M.BuildSFXBindingRow(effectId)
    local sfxList = AudioManager.GetSFXList()
    table.insert(sfxList, 1, { key = "(默认)", path = "" })

    local audioOv = DataOverride.GetOverrides("sfxBindings")
    local curPath = (audioOv and audioOv[effectId]) or ""

    local curIdx = 1
    for i, s in ipairs(sfxList) do
        if s.path == curPath then curIdx = i; break end
    end

    local nameLabel = UI.Label {
        text = sfxList[curIdx].key,
        fontSize = 9, fontFamily = "sans", fontColor = M.C.text,
        flex = 1, textAlign = "center",
    }

    local function updateTo(idx)
        idx = ((idx - 1) % #sfxList) + 1
        curIdx = idx
        local entry = sfxList[idx]
        nameLabel:SetStyle({ text = entry.key })
        DataOverride.SetFlat("sfxBindings", effectId, entry.path, nil)
    end

    return UI.Panel {
        flexDirection = "row", alignItems = "center", gap = 2, width = "100%",
        children = {
            UI.Label { text = "音效", fontSize = 9, fontFamily = "sans", fontColor = M.C.dim, width = 28 },
            UI.Button {
                text = "◀", width = 20, height = 18, fontSize = 9, fontFamily = "sans",
                backgroundColor = M.C.bgField, textColor = M.C.accent,
                borderRadius = 3,
                onClick = function() updateTo(curIdx - 1) end,
            },
            nameLabel,
            UI.Button {
                text = "▶", width = 20, height = 18, fontSize = 9, fontFamily = "sans",
                backgroundColor = M.C.bgField, textColor = M.C.accent,
                borderRadius = 3,
                onClick = function() updateTo(curIdx + 1) end,
            },
            UI.Button {
                text = "\u{25B6}", width = 22, height = 18, fontSize = 9, fontFamily = "sans",
                backgroundColor = { 60, 80, 60, 180 }, textColor = M.C.green,
                borderRadius = 3,
                onClick = function()
                    local entry = sfxList[curIdx]
                    local path = entry.path ~= "" and entry.path or AudioManager.SFX.SKILL_TRIGGER
                    AudioManager.PlaySFX(path, 0.5)
                end,
            },
        },
    }
end

-- ============================================================================
-- 格式化工具
-- ============================================================================

function M.FormatTime(ts)
    local d = os.date("*t", ts)
    return string.format("%02d:%02d:%02d", d.hour, d.min, d.sec)
end

function M.FormatValue(v)
    if v == nil then return "nil" end
    if type(v) == "number" then
        if v == math.floor(v) then return tostring(v) end
        return string.format("%.2f", v)
    end
    return tostring(v)
end

return M

