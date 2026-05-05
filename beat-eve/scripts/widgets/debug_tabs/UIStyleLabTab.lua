-- ============================================================================
-- debug_tabs/UIStyleLabTab.lua - UI 画图机实验台 v4.0
-- 双模式: A=配方实验台(滑块同步修复) + B=UI配置面板(用户方案+自动保存)
--
-- v3.0 → v4.0 改进:
--   1. Mode A: 切换预设/方案时重建全部滑块，初始值=当前参数（滑块同步修复）
--   2. Mode B: UMC.set() 自动保存到文件 + DMPanel 版本号驱动自动刷新
--   3. Mode B: 支持选择用户方案（Mode A 配出的），实现预设差异化
--   4. Mode B: 完整参数编辑（展开全部 DM 参数组，而非仅3个快捷键）
-- ============================================================================

local UI = require("urhox-libs/UI")
local Shared = require("widgets.debug_tabs._Shared")
local AudioManager = require("core.AudioManager")
local DM = require("core.DrawingMachine")
local UMC = require("core.UIMaterialConfig")
local USM = require("core.UserSchemeManager")
local cjson = cjson ---@diagnostic disable-line: undefined-global

local C = Shared.C
local SFX = AudioManager.SFX

local M = {}

-- ============================================================================
-- 参数导出
-- ============================================================================
local function paramsToCode(params, name)
    local lines = {}
    table.insert(lines, string.format("-- 画图机参数%s",
        name and (" [" .. name .. "]") or " (由实验台导出)"))
    table.insert(lines, "local STYLE = {")
    for _, group in ipairs(DM.PARAM_GROUPS) do
        table.insert(lines, string.format("    -- %s", group.name))
        for _, k in ipairs(group.keys) do
            local v = params[k]
            if v == nil then v = DM.DEFAULT_PARAMS[k] end
            local meta = DM.PARAM_META[k]
            local label = meta and meta.label or k
            if type(v) == "boolean" then
                table.insert(lines, string.format("    %s = %s,  -- %s", k, tostring(v), label))
            elseif type(v) == "number" then
                if v == math.floor(v) then
                    table.insert(lines, string.format("    %s = %.0f,  -- %s", k, v, label))
                else
                    table.insert(lines, string.format("    %s = %.1f,  -- %s", k, v, label))
                end
            elseif type(v) == "string" then
                table.insert(lines, string.format("    %s = \"%s\",  -- %s", k, v, label))
            end
        end
    end
    table.insert(lines, "}")
    return table.concat(lines, "\n")
end

-- ============================================================================
-- 预览控件 — NanoVG 渲染 (两种模式共用)
-- ============================================================================
local StylePreview = UI.Widget:Extend("StylePreview")

function StylePreview:Init(props)
    props = props or {}
    props.width = props.width or "100%"
    props.height = props.height or 200
    UI.Widget.Init(self, props)
    self.params_ = {}
    for k, v in pairs(DM.DEFAULT_PARAMS) do
        self.params_[k] = v
    end
    self.dmAlpha_ = 255
    self.infoText_ = nil
end

function StylePreview:SetParam(key, value)
    self.params_[key] = value
end

function StylePreview:SetAllParams(params)
    for k, v in pairs(DM.DEFAULT_PARAMS) do
        self.params_[k] = params[k] ~= nil and params[k] or v
    end
end

function StylePreview:GetParams()
    local copy = {}
    for k, v in pairs(self.params_) do
        copy[k] = v
    end
    return copy
end

function StylePreview:SetDMAlpha(a)
    self.dmAlpha_ = a or 255
end

function StylePreview:SetInfoText(t)
    self.infoText_ = t
end

function StylePreview:Render(nvg)
    local l = self:GetAbsoluteLayout()
    local px, py, pw, ph = l.x, l.y, l.w, l.h
    local p = self.params_

    nvgSave(nvg)
    nvgIntersectScissor(nvg, px, py, pw, ph)

    -- 预览区背景
    nvgBeginPath(nvg)
    nvgRect(nvg, px, py, pw, ph)
    nvgFillColor(nvg, nvgRGBA(15, 10, 25, 255))
    nvgFill(nvg)

    -- 棋盘格
    local gridSize = 12
    for gy = 0, math.floor(ph / gridSize) do
        for gx = 0, math.floor(pw / gridSize) do
            if (gx + gy) % 2 == 0 then
                nvgBeginPath(nvg)
                nvgRect(nvg, px + gx * gridSize, py + gy * gridSize, gridSize, gridSize)
                nvgFillColor(nvg, nvgRGBA(25, 18, 40, 255))
                nvgFill(nvg)
            end
        end
    end

    -- 调用画图机渲染
    local bw = p.width or 200
    local bh = p.height or 48
    local bx = px + (pw - bw) / 2
    local by = py + (ph - bh) / 2

    local needAlpha = self.dmAlpha_ < 255
    if needAlpha then
        nvgSave(nvg)
        nvgGlobalAlpha(nvg, self.dmAlpha_ / 255.0)
    end
    DM.RenderAuto(nvg, bx, by, bw, bh, p)
    if needAlpha then
        nvgRestore(nvg)
    end

    -- 示意文字
    nvgFontFace(nvg, "sans")
    nvgFontSize(nvg, 16)
    nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    nvgFillColor(nvg, nvgRGBA(240, 230, 255, 220))
    nvgText(nvg, bx + bw / 2, by + bh / 2, "Preview")

    -- 标注信息
    nvgFontSize(nvg, 10)
    nvgTextAlign(nvg, NVG_ALIGN_LEFT + NVG_ALIGN_TOP)
    nvgFillColor(nvg, nvgRGBA(160, 150, 180, 150))

    if p.pipeline == "textured" then
        local texIdx = p.tpTexType or 1
        local entry = DM.TEXTURE_LIB[texIdx]
        local modeName = DM.RENDER_MODE_LABELS and DM.RENDER_MODE_LABELS[p.tpRenderMode or 1] or "?"
        nvgText(nvg, px + 6, py + 4,
            string.format("%.0fx%.0f r=%.0f  纹理管线  %s  %s  a=%d",
                bw, bh, p.cornerRadius or 0, modeName,
                entry and entry.label or ("tex#" .. texIdx), self.dmAlpha_))
    else
        local layerCount = 1
        if p.shadowEnable then layerCount = layerCount + 1 end
        if p.centerDimEnable then layerCount = layerCount + 1 end
        if p.topHighEnable then layerCount = layerCount + 1 end
        if p.botGlowEnable then layerCount = layerCount + 1 end
        if p.innerGlowEnable then layerCount = layerCount + 1 end
        if p.innerStrokeEnable then layerCount = layerCount + 1 end
        if p.outerStrokeEnable then layerCount = layerCount + 1 end
        if p.textureEnable then layerCount = layerCount + 1 end
        if p.toneVarEnable then layerCount = layerCount + 1 end
        local r, g, b = DM.HueTone(p.hue or 270, p.saturation or 65, p.brightness or 35)
        nvgText(nvg, px + 6, py + 4,
            string.format("%.0fx%.0f r=%.0f  %.0f层  H%.0f S%.0f B%.0f  a=%d",
                bw, bh, p.cornerRadius or 0, layerCount,
                p.hue or 0, p.saturation or 0, p.brightness or 0, self.dmAlpha_))
    end

    -- 模式B 额外信息
    if self.infoText_ then
        nvgFontSize(nvg, 10)
        nvgTextAlign(nvg, NVG_ALIGN_RIGHT + NVG_ALIGN_TOP)
        nvgFillColor(nvg, nvgRGBA(212, 165, 255, 180))
        nvgText(nvg, px + pw - 6, py + 4, self.infoText_)
    end

    nvgRestore(nvg)
end

-- ============================================================================
-- 色相条预览控件
-- ============================================================================
local HueBar = UI.Widget:Extend("HueBar")

function HueBar:Init(props)
    props = props or {}
    props.width = props.width or "100%"
    props.height = props.height or 16
    UI.Widget.Init(self, props)
    self.hue_ = props.hue or 270
    self.sat_ = props.sat or 65
    self.bright_ = props.bright or 35
end

function HueBar:SetHSB(h, s, b)
    self.hue_ = h
    self.sat_ = s
    self.bright_ = b
end

function HueBar:Render(nvg)
    local l = self:GetAbsoluteLayout()
    local x, y, w, h = l.x, l.y, l.w, l.h

    local steps = 36
    local sw = w / steps
    for i = 0, steps - 1 do
        local hue = (i / steps) * 360
        local r, g, b = DM.HueTone(hue, self.sat_, self.bright_)
        nvgBeginPath(nvg)
        nvgRect(nvg, x + i * sw, y, sw + 1, h)
        nvgFillColor(nvg, nvgRGBA(r, g, b, 255))
        nvgFill(nvg)
    end

    local markerX = x + (self.hue_ / 360) * w
    nvgBeginPath(nvg)
    nvgRect(nvg, markerX - 1, y, 3, h)
    nvgFillColor(nvg, nvgRGBA(255, 255, 255, 220))
    nvgFill(nvg)

    local cr, cg, cb = DM.HueTone(self.hue_, self.sat_, self.bright_)
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, x + w - 24, y + 1, 22, h - 2, 3)
    nvgFillColor(nvg, nvgRGBA(cr, cg, cb, 255))
    nvgFill(nvg)
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, x + w - 24, y + 1, 22, h - 2, 3)
    nvgStrokeWidth(nvg, 1)
    nvgStrokeColor(nvg, nvgRGBA(255, 255, 255, 100))
    nvgStroke(nvg)
end

-- ============================================================================
-- 工具函数
-- ============================================================================
local function Divider(label)
    return UI.Panel {
        flexDirection = "row", alignItems = "center", gap = 6,
        width = "100%", marginTop = 8, marginBottom = 4,
        children = {
            UI.Panel { height = 1, flex = 1, backgroundColor = { 80, 70, 100, 100 } },
            UI.Label { text = label, fontSize = 10, fontFamily = "sans", fontColor = C.accent },
            UI.Panel { height = 1, flex = 1, backgroundColor = { 80, 70, 100, 100 } },
        },
    }
end

-- ============================================================================
-- 参数滑块组构建器 — 根据当前参数值创建滑块（核心：修复同步问题）
-- ============================================================================

--- 构建全部参数滑块组，初始值来自 currentParams（而非 DEFAULT_PARAMS）
---@param preview table
---@param hueBar table
---@param currentParams table 当前参数表（来自预设或方案）
---@param onParamChange? fun(key: string, value: any) 额外回调
---@return table children, fun() refreshPipelineVisibility
local function buildParamSliders(preview, hueBar, currentParams, onParamChange)
    local children = {}

    local texturedGroupContainers = {}
    local proceduralGroupContainers = {}
    local pipelineToggleBtn = nil
    local texNameLabel_ = nil
    local tpTexNameLabel_ = nil
    local tpRenderModeLabel_ = nil

    local function syncHueBar()
        local p = preview:GetParams()
        hueBar:SetHSB(p.hue or 270, p.saturation or 65, p.brightness or 35)
    end

    local refreshPipelineVisibility
    refreshPipelineVisibility = function()
        local isTextured = (preview:GetParams().pipeline == "textured")
        for _, c in ipairs(texturedGroupContainers) do
            c:SetStyle({ display = isTextured and "flex" or "none" })
        end
        for _, c in ipairs(proceduralGroupContainers) do
            c:SetStyle({ display = isTextured and "none" or "flex" })
        end
        if pipelineToggleBtn then
            pipelineToggleBtn:SetStyle({
                text = isTextured and "管线: 纹理面板" or "管线: 程序化(L0-L9)",
                backgroundColor = isTextured and { 40, 30, 70, 220 } or { 30, 50, 70, 200 },
                textColor = isTextured and { 200, 160, 255, 255 } or { 100, 200, 255, 255 },
                borderColor = isTextured and { 130, 80, 200, 180 } or { 60, 140, 200, 150 },
            })
        end
    end

    for _, group in ipairs(DM.PARAM_GROUPS) do
        local pgType = group.pipelineGroup
        local groupContainer = UI.Panel { width = "100%", gap = 2 }
        groupContainer:AddChild(Divider(group.name))

        if group.name == "色彩" then
            groupContainer:AddChild(hueBar)
        end

        for _, key in ipairs(group.keys) do
            local meta = DM.PARAM_META[key]
            if not meta then goto continue end

            -- 使用当前参数值（不是 DEFAULT_PARAMS），这是修复滑块同步的关键
            local curVal = currentParams[key]
            if curVal == nil then curVal = DM.DEFAULT_PARAMS[key] end

            if meta.pipelineToggle then
                local isTextured = (curVal == "textured")
                pipelineToggleBtn = UI.Button {
                    text = isTextured and "管线: 纹理面板" or "管线: 程序化(L0-L9)",
                    width = "100%", height = 30, fontSize = 11, fontFamily = "sans",
                    backgroundColor = isTextured and { 40, 30, 70, 220 } or { 30, 50, 70, 200 },
                    textColor = isTextured and { 200, 160, 255, 255 } or { 100, 200, 255, 255 },
                    borderRadius = 6, borderWidth = 1,
                    borderColor = isTextured and { 130, 80, 200, 180 } or { 60, 140, 200, 150 },
                    onClick = function()
                        AudioManager.PlaySFX(SFX.UI_CLICK, 0.4)
                        local cur = preview:GetParams().pipeline
                        local newVal = (cur == "textured") and "procedural" or "textured"
                        preview:SetParam("pipeline", newVal)
                        if onParamChange then onParamChange("pipeline", newVal) end
                        refreshPipelineVisibility()
                    end,
                }
                groupContainer:AddChild(pipelineToggleBtn)
            elseif meta.toggle then
                local toggleBtn
                local function updateToggleText()
                    local val = preview:GetParams()[key]
                    toggleBtn:SetStyle({
                        text = meta.label .. ": " .. (val and "ON" or "OFF"),
                        backgroundColor = val and { 30, 70, 50, 200 } or { 50, 30, 30, 200 },
                        textColor = val and C.green or { 200, 120, 100, 255 },
                        borderColor = val and { 60, 140, 80, 150 } or { 140, 60, 50, 120 },
                    })
                end
                toggleBtn = UI.Button {
                    text = meta.label .. ": " .. (curVal and "ON" or "OFF"),
                    width = "100%", height = 26, fontSize = 10, fontFamily = "sans",
                    backgroundColor = curVal and { 30, 70, 50, 200 } or { 50, 30, 30, 200 },
                    textColor = curVal and C.green or { 200, 120, 100, 255 },
                    borderRadius = 5, borderWidth = 1,
                    borderColor = curVal and { 60, 140, 80, 150 } or { 140, 60, 50, 120 },
                    onClick = function()
                        AudioManager.PlaySFX(SFX.UI_CLICK, 0.3)
                        local current = preview:GetParams()[key]
                        local newVal = not current
                        preview:SetParam(key, newVal)
                        if onParamChange then onParamChange(key, newVal) end
                        updateToggleText()
                    end,
                }
                groupContainer:AddChild(toggleBtn)
            else
                local sliderMin = meta.min or 0
                local sliderMax = meta.max or 100
                local sliderVal = curVal or 0

                local displayMultiplier = 1
                local fmt = nil
                if meta.step and meta.step < 1 then
                    displayMultiplier = math.floor(1 / meta.step)
                    sliderMin = sliderMin * displayMultiplier
                    sliderMax = sliderMax * displayMultiplier
                    sliderVal = sliderVal * displayMultiplier
                    fmt = { format = string.format("%%.%df", math.ceil(-math.log(meta.step, 10))) }
                end

                if key == "textureType" then
                    local initIdx = math.floor(sliderVal / displayMultiplier + 0.5)
                    local initEntry = DM.TEXTURE_LIB[initIdx]
                    texNameLabel_ = UI.Label {
                        text = initEntry and ("-> " .. initEntry.label) or "",
                        fontSize = 9, fontFamily = "sans", fontColor = C.accent,
                        width = "100%", textAlign = "center",
                        marginTop = -2, marginBottom = 2,
                    }
                end
                if key == "tpTexType" then
                    local initIdx = math.floor(sliderVal / displayMultiplier + 0.5)
                    local initEntry = DM.TEXTURE_LIB[initIdx]
                    tpTexNameLabel_ = UI.Label {
                        text = initEntry and ("-> " .. initEntry.label) or "",
                        fontSize = 9, fontFamily = "sans", fontColor = C.accent,
                        width = "100%", textAlign = "center",
                        marginTop = -2, marginBottom = 2,
                    }
                end
                if key == "tpRenderMode" then
                    local initIdx = math.floor(sliderVal / displayMultiplier + 0.5)
                    local initLabel = DM.RENDER_MODE_LABELS and DM.RENDER_MODE_LABELS[initIdx] or "?"
                    tpRenderModeLabel_ = UI.Label {
                        text = "-> " .. initLabel,
                        fontSize = 9, fontFamily = "sans", fontColor = C.accent,
                        width = "100%", textAlign = "center",
                        marginTop = -2, marginBottom = 2,
                    }
                end

                groupContainer:AddChild(Shared.SliderRow(
                    meta.label, sliderMin, sliderMax, sliderVal,
                    function(v)
                        local actualVal = v / displayMultiplier
                        preview:SetParam(key, actualVal)
                        if onParamChange then onParamChange(key, actualVal) end
                        if key == "hue" or key == "saturation" or key == "brightness" then
                            syncHueBar()
                        end
                        if key == "textureType" and texNameLabel_ then
                            local idx = math.floor(actualVal + 0.5)
                            local entry = DM.TEXTURE_LIB[idx]
                            texNameLabel_:SetStyle({ text = entry and ("-> " .. entry.label) or ("-> #" .. idx) })
                        end
                        if key == "tpTexType" and tpTexNameLabel_ then
                            local idx = math.floor(actualVal + 0.5)
                            local entry = DM.TEXTURE_LIB[idx]
                            tpTexNameLabel_:SetStyle({ text = entry and ("-> " .. entry.label) or ("-> #" .. idx) })
                        end
                        if key == "tpRenderMode" and tpRenderModeLabel_ then
                            local idx = math.floor(actualVal + 0.5)
                            local labels = DM.RENDER_MODE_LABELS or {}
                            tpRenderModeLabel_:SetStyle({ text = "-> " .. (labels[idx] or "?") })
                        end
                    end, fmt
                ))

                if key == "textureType" and texNameLabel_ then
                    groupContainer:AddChild(texNameLabel_)
                end
                if key == "tpTexType" and tpTexNameLabel_ then
                    groupContainer:AddChild(tpTexNameLabel_)
                end
                if key == "tpRenderMode" and tpRenderModeLabel_ then
                    groupContainer:AddChild(tpRenderModeLabel_)
                end
            end

            ::continue::
        end

        table.insert(children, groupContainer)

        if pgType == "textured" then
            table.insert(texturedGroupContainers, groupContainer)
        elseif pgType == nil then
            local shared = { ["形状"] = true, ["L0 外阴影"] = true }
            if not shared[group.name] then
                table.insert(proceduralGroupContainers, groupContainer)
            end
        end
    end

    refreshPipelineVisibility()
    return children, refreshPipelineVisibility
end

-- ============================================================================
-- UMC 配置键按屏幕分组
-- ============================================================================
local SCREEN_GROUPS = {
    { name = "战斗",   prefix = "battle." },
    { name = "主菜单", prefix = "title." },
    { name = "地图",   prefix = "map." },
    { name = "商店",   prefix = "shop." },
    { name = "奖励",   prefix = "reward." },
    { name = "事件",   prefix = "event." },
    { name = "休息",   prefix = "rest." },
    { name = "图鉴",   prefix = "codex." },
    { name = "教学",   prefix = "tutorial." },
    { name = "导航",   prefix = "nav." },
    { name = "暂停",   prefix = "pause." },
    { name = "生涯",   prefix = "career." },
    { name = "百科",   prefix = "encyclopedia." },
}

---@return table[]
local function groupConfigKeys()
    local allKeys = UMC.keys()
    local groups = {}
    local used = {}
    for _, sg in ipairs(SCREEN_GROUPS) do
        local gKeys = {}
        for _, k in ipairs(allKeys) do
            if k:sub(1, #sg.prefix) == sg.prefix then
                table.insert(gKeys, k)
                used[k] = true
            end
        end
        if #gKeys > 0 then
            table.insert(groups, { name = sg.name, keys = gKeys })
        end
    end
    local misc = {}
    for _, k in ipairs(allKeys) do
        if not used[k] then table.insert(misc, k) end
    end
    if #misc > 0 then
        table.insert(groups, { name = "其他", keys = misc })
    end
    return groups
end

local function shortName(key)
    local dot = key:find("%.")
    if dot then return key:sub(dot + 1) end
    return key
end

-- ============================================================================
-- 模式A: 配方实验台 (滑块同步修复版)
-- ============================================================================
local function BuildModeA(preview, hueBar, statusLabel, setStatus)
    local children = {}
    local currentPresetName = nil

    -- 滑块区容器 — 切换预设/方案时重建此区域内容
    local slidersContainer = UI.Panel { width = "100%", gap = 2 }

    --- 将当前预设/方案参数加载到 preview 并重建滑块
    local function loadParams(params, name, isUserScheme)
        preview:SetAllParams(params)
        preview:SetDMAlpha(255)
        hueBar:SetHSB(params.hue or 270, params.saturation or 65, params.brightness or 35)
        currentPresetName = name

        -- 重建滑块区（核心修复：用当前参数值初始化滑块）
        slidersContainer:ClearChildren()
        local sliderItems = buildParamSliders(preview, hueBar, params, nil)
        for _, item in ipairs(sliderItems) do
            slidersContainer:AddChild(item)
        end

        local typeStr = isUserScheme and "用户方案" or "内置配方"
        setStatus("已载入" .. typeStr .. ": " .. (name or "默认"), C.accent)
    end

    -- ==== 内置配方快速切换 ====
    table.insert(children, Divider("内置配方"))

    local builtinNames = {}
    for name in pairs(DM.PRESETS) do
        table.insert(builtinNames, name)
    end
    table.sort(builtinNames)

    local builtinRow = UI.Panel {
        flexDirection = "row", flexWrap = "wrap",
        gap = 4, width = "100%",
    }
    for _, name in ipairs(builtinNames) do
        builtinRow:AddChild(UI.Button {
            text = name, height = 24, fontSize = 9, fontFamily = "sans",
            paddingHorizontal = 6,
            backgroundColor = { 30, 25, 55, 200 },
            textColor = { 180, 160, 220, 255 },
            borderRadius = 5, borderWidth = 1,
            borderColor = { 80, 60, 130, 120 },
            onClick = function()
                AudioManager.PlaySFX(SFX.UI_CLICK, 0.3)
                local p = DM.PRESETS[name]
                if p then
                    -- 合并 DEFAULT + 预设
                    local full = {}
                    for k, v in pairs(DM.DEFAULT_PARAMS) do full[k] = v end
                    for k, v in pairs(p) do full[k] = v end
                    loadParams(full, name, false)
                end
            end,
        })
    end
    table.insert(children, builtinRow)

    -- ==== 用户方案管理区 ====
    table.insert(children, Divider("用户方案"))

    local presetNameField = UI.TextField {
        placeholder = "输入方案名",
        fontSize = 11, width = "100%", height = 28,
        backgroundColor = { 20, 15, 40, 220 },
        textColor = { 200, 190, 230, 255 },
        borderWidth = 1, borderColor = { 80, 70, 120, 150 },
        borderRadius = 6, paddingHorizontal = 8,
    }
    table.insert(children, presetNameField)

    local presetListContainer = UI.Panel { width = "100%", gap = 3, marginTop = 4 }

    local function refreshPresetList()
        presetListContainer:ClearChildren()
        local names = USM.list()

        if #names == 0 then
            presetListContainer:AddChild(UI.Label {
                text = "暂无保存的方案", fontSize = 9, fontFamily = "sans", fontColor = C.dim,
                textAlign = "center", width = "100%", paddingVertical = 4,
            })
            return
        end

        for _, name in ipairs(names) do
            local isCurrent = (name == currentPresetName)
            presetListContainer:AddChild(UI.Panel {
                flexDirection = "row", gap = 4, width = "100%", alignItems = "center",
                children = {
                    UI.Button {
                        text = isCurrent and ("* " .. name) or name,
                        flex = 1, height = 26, fontSize = 10, fontFamily = "sans",
                        backgroundColor = isCurrent and { 40, 30, 80, 220 } or { 30, 25, 50, 180 },
                        textColor = isCurrent and { 212, 165, 255, 255 } or C.text,
                        borderWidth = 1,
                        borderColor = isCurrent and C.accent or { 60, 50, 80, 120 },
                        borderRadius = 5,
                        onClick = function()
                            AudioManager.PlaySFX(SFX.UI_CLICK, 0.3)
                            local p = USM.get(name)
                            if p then
                                loadParams(p, name, true)
                                refreshPresetList()
                            end
                        end,
                    },
                    UI.Button {
                        text = "导出", width = 36, height = 26, fontSize = 9, fontFamily = "sans",
                        backgroundColor = { 30, 60, 80, 180 },
                        textColor = { 100, 180, 255, 255 },
                        borderRadius = 5, borderWidth = 1,
                        borderColor = { 60, 120, 180, 120 },
                        onClick = function()
                            AudioManager.PlaySFX(SFX.UI_CLICK, 0.3)
                            local p = USM.get(name)
                            if p then
                                print("[StyleLab] 导出 [" .. name .. "]:")
                                print(paramsToCode(p, name))
                                setStatus("[" .. name .. "] 已导出到日志", C.green)
                            end
                        end,
                    },
                    UI.Button {
                        text = "删", width = 26, height = 26, fontSize = 9, fontFamily = "sans",
                        backgroundColor = { 70, 30, 30, 180 },
                        textColor = { 255, 130, 110, 255 },
                        borderRadius = 5, borderWidth = 1,
                        borderColor = { 140, 60, 50, 120 },
                        onClick = function()
                            AudioManager.PlaySFX(SFX.UI_CLICK, 0.4)
                            USM.delete(name)
                            if currentPresetName == name then currentPresetName = nil end
                            setStatus("已删除: " .. name, C.orange)
                            refreshPresetList()
                        end,
                    },
                },
            })
        end
    end

    table.insert(children, UI.Panel {
        flexDirection = "row", gap = 6, width = "100%", marginTop = 4,
        children = {
            UI.Button {
                text = "保存方案", flex = 1, height = 28, fontSize = 10, fontFamily = "sans",
                backgroundColor = { 30, 70, 50, 200 },
                textColor = C.green, borderRadius = 6,
                borderWidth = 1, borderColor = { 60, 140, 80, 180 },
                onClick = function()
                    AudioManager.PlaySFX(SFX.UI_CLICK, 0.4)
                    local name = presetNameField:GetValue()
                    if not name or name == "" then
                        setStatus("请先输入方案名", C.orange)
                        return
                    end
                    USM.save(name, preview:GetParams())
                    currentPresetName = name
                    setStatus("已保存: " .. name, C.green)
                    refreshPresetList()
                end,
            },
            UI.Button {
                text = "全部导出", flex = 1, height = 28, fontSize = 10, fontFamily = "sans",
                backgroundColor = { 30, 60, 80, 180 },
                textColor = { 100, 180, 255, 255 }, borderRadius = 6,
                borderWidth = 1, borderColor = { 60, 120, 180, 150 },
                onClick = function()
                    AudioManager.PlaySFX(SFX.UI_CLICK, 0.4)
                    local names = USM.list()
                    if #names == 0 then
                        setStatus("暂无方案可导出", C.dim)
                        return
                    end
                    print("[StyleLab] ========== 全部方案 ==========")
                    for _, n in ipairs(names) do
                        local p = USM.get(n)
                        if p then
                            print("")
                            print(paramsToCode(p, n))
                        end
                    end
                    print("[StyleLab] ========== 导出结束 ==========")
                    setStatus(string.format("已导出 %d 个方案到日志", #names), C.green)
                end,
            },
        },
    })

    table.insert(children, presetListContainer)
    refreshPresetList()

    -- ==== 参数滑块区（初始用默认参数构建，切换预设/方案时重建） ====
    table.insert(children, slidersContainer)

    -- 初始构建滑块（用默认参数）
    local initParams = preview:GetParams()
    local sliderItems = buildParamSliders(preview, hueBar, initParams, nil)
    for _, item in ipairs(sliderItems) do
        slidersContainer:AddChild(item)
    end

    -- ==== 操作区 ====
    table.insert(children, Divider("操作"))

    table.insert(children, UI.Panel {
        flexDirection = "row", gap = 6, width = "100%", marginBottom = 4,
        children = {
            UI.Button {
                text = "重置默认", flex = 1, height = 28, fontSize = 10, fontFamily = "sans",
                backgroundColor = { 80, 50, 30, 180 },
                textColor = C.orange, borderRadius = 6,
                borderWidth = 1, borderColor = { 150, 100, 40, 150 },
                onClick = function()
                    AudioManager.PlaySFX(SFX.UI_CLICK, 0.4)
                    local defaults = {}
                    for k, v in pairs(DM.DEFAULT_PARAMS) do defaults[k] = v end
                    loadParams(defaults, nil, false)
                    currentPresetName = nil
                    setStatus("已重置为默认值", C.orange)
                    refreshPresetList()
                end,
            },
            UI.Button {
                text = "导出到日志", flex = 1, height = 28, fontSize = 10, fontFamily = "sans",
                backgroundColor = { 30, 60, 80, 180 },
                textColor = { 100, 180, 255, 255 }, borderRadius = 6,
                borderWidth = 1, borderColor = { 60, 120, 180, 150 },
                onClick = function()
                    AudioManager.PlaySFX(SFX.UI_CLICK, 0.4)
                    local code = paramsToCode(preview:GetParams(), currentPresetName)
                    print("[StyleLab] 导出参数:")
                    print(code)
                    setStatus("已导出到日志", C.green)
                end,
            },
        },
    })

    return children
end

-- ============================================================================
-- 模式B: UI 配置面板 (用户方案+自动保存+完整参数编辑)
-- ============================================================================
local function BuildModeB(preview, hueBar, statusLabel, setStatus)
    local children = {}
    local groups = groupConfigKeys()
    local selectedKey = nil

    -- 详情编辑区
    local detailContainer = UI.Panel { width = "100%", gap = 4 }

    -- 收集内置预设名列表
    local presetNames = {}
    for name in pairs(DM.PRESETS) do
        table.insert(presetNames, name)
    end
    table.sort(presetNames)

    -- 当前展开的详情滑块区容器
    local detailSlidersContainer = nil

    --- 解析 configKey 对应的完整 DM 参数（合并预设+覆盖）
    ---@param key string
    ---@return table fullParams, string sourceName, number dmAlpha
    local function resolveFullParams(key)
        local cfg = UMC.get(key)
        if not cfg then
            return {}, "(无)", 255
        end

        local baseParams = {}
        for k, v in pairs(DM.DEFAULT_PARAMS) do baseParams[k] = v end

        local sourceName = "(未知)"

        -- 优先级: userScheme > preset > dmParams
        if cfg.userScheme then
            local schemeParams = USM.get(cfg.userScheme)
            if schemeParams then
                for k, v in pairs(schemeParams) do baseParams[k] = v end
                sourceName = "方案: " .. cfg.userScheme
            else
                sourceName = "方案缺失: " .. cfg.userScheme
            end
        elseif cfg.preset then
            local p = DM.PRESETS[cfg.preset]
            if p then
                for k, v in pairs(p) do baseParams[k] = v end
                sourceName = "预设: " .. cfg.preset
            else
                sourceName = "预设缺失: " .. cfg.preset
            end
        elseif cfg.dmParams then
            for k, v in pairs(cfg.dmParams) do baseParams[k] = v end
            sourceName = "(自定义参数)"
        end

        -- 应用层覆盖
        if cfg.cornerRadius then baseParams.cornerRadius = cfg.cornerRadius end
        if cfg.dmOpts then
            for k, v in pairs(cfg.dmOpts) do baseParams[k] = v end
        end

        return baseParams, sourceName, cfg.dmAlpha or 255
    end

    --- 元素列表按钮引用（用于更新高亮）
    local elementButtons = {}

    --- 更新元素按钮文本（使用中文标签）
    local function updateElementBtn(key)
        local btn = elementButtons[key]
        if not btn then return end
        local cfg = UMC.get(key)
        local src = "?"
        if cfg then
            if cfg.userScheme then src = "方案:" .. cfg.userScheme
            elseif cfg.preset then src = cfg.preset
            end
        end
        local alphaStr = cfg and cfg.dmAlpha and tostring(cfg.dmAlpha) or "255"
        local cnLabel = UMC.getLabel(key)
        local hasOv = UMC.hasOverride(key)
        local isSel = (key == selectedKey)
        btn:SetStyle({
            text = cnLabel .. "  [" .. src .. "]  a=" .. alphaStr,
            backgroundColor = isSel and { 50, 35, 85, 240 } or { 30, 25, 55, 180 },
            borderColor = isSel and C.accent or { 70, 55, 120, 100 },
            textColor = isSel and C.gold or (hasOv and { 255, 200, 100, 255 } or C.text),
        })
    end

    --- 加载选中元素到预览和编辑区
    local function loadElement(key)
        selectedKey = key

        -- 更新所有元素按钮高亮
        for k in pairs(elementButtons) do
            updateElementBtn(k)
        end

        local fullParams, sourceName, dmAlpha = resolveFullParams(key)
        local cfg = UMC.get(key) or {}

        -- 更新预览
        preview:SetAllParams(fullParams)
        preview:SetDMAlpha(dmAlpha)
        preview:SetInfoText(key)
        hueBar:SetHSB(fullParams.hue or 270, fullParams.saturation or 65, fullParams.brightness or 35)

        -- 重建详情编辑区
        detailContainer:ClearChildren()

        -- 标题行（中文标签 + configKey）
        local cnLabel, cnDesc = UMC.getLabel(key)
        detailContainer:AddChild(UI.Panel {
            flexDirection = "row", alignItems = "center", gap = 4, width = "100%",
            children = {
                UI.Label {
                    text = cnLabel, fontSize = 13, fontFamily = "sans", fontColor = C.gold, fontWeight = "bold",
                },
                UI.Label {
                    text = key, fontSize = 9, fontFamily = "sans", fontColor = C.dim,
                },
                UI.Panel { flex = 1 },
                UI.Label {
                    text = UMC.hasOverride(key) and "已修改" or "默认",
                    fontSize = 9, fontFamily = "sans",
                    fontColor = UMC.hasOverride(key) and C.orange or C.dim,
                },
            },
        })

        -- 描述信息
        if cnDesc and cnDesc ~= "" then
            detailContainer:AddChild(UI.Label {
                text = cnDesc, fontSize = 9, fontFamily = "sans", fontColor = { 140, 130, 170, 180 },
                width = "100%", marginBottom = 2,
            })
        end

        -- 当前来源
        detailContainer:AddChild(UI.Label {
            text = sourceName, fontSize = 10, fontFamily = "sans", fontColor = C.accent, width = "100%",
        })

        -- ==== 来源选择器（内置预设 + 用户方案） ====
        detailContainer:AddChild(Divider("切换预设/方案"))

        -- 内置预设按钮行
        local presetRow = UI.Panel {
            flexDirection = "row", flexWrap = "wrap",
            gap = 3, width = "100%",
        }
        for _, pName in ipairs(presetNames) do
            local isCurrent = (cfg.preset == pName and not cfg.userScheme)
            presetRow:AddChild(UI.Button {
                text = pName, height = 22, fontSize = 8, fontFamily = "sans",
                paddingHorizontal = 5,
                backgroundColor = isCurrent and { 60, 40, 100, 240 } or { 30, 25, 55, 180 },
                textColor = isCurrent and C.gold or { 170, 150, 210, 255 },
                borderRadius = 4, borderWidth = 1,
                borderColor = isCurrent and C.gold or { 70, 55, 120, 100 },
                onClick = function()
                    AudioManager.PlaySFX(SFX.UI_CLICK, 0.3)
                    -- 清除 userScheme，设为内置预设
                    local curOver = UMC.getOverride(key) or {}
                    curOver.preset = pName
                    curOver.userScheme = nil
                    curOver.dmParams = nil
                    UMC.override(key, curOver)
                    setStatus(key .. " -> 预设: " .. pName, C.accent)
                    loadElement(key)
                end,
            })
        end
        detailContainer:AddChild(presetRow)

        -- 用户方案按钮行
        local userNames = USM.list()
        if #userNames > 0 then
            detailContainer:AddChild(UI.Label {
                text = "用户方案:", fontSize = 9, fontFamily = "sans", fontColor = C.dim,
                width = "100%", marginTop = 4,
            })
            local schemeRow = UI.Panel {
                flexDirection = "row", flexWrap = "wrap",
                gap = 3, width = "100%",
            }
            for _, sName in ipairs(userNames) do
                local isCurrent = (cfg.userScheme == sName)
                schemeRow:AddChild(UI.Button {
                    text = sName, height = 22, fontSize = 8, fontFamily = "sans",
                    paddingHorizontal = 5,
                    backgroundColor = isCurrent and { 40, 70, 50, 240 } or { 25, 45, 35, 180 },
                    textColor = isCurrent and C.green or { 140, 200, 160, 255 },
                    borderRadius = 4, borderWidth = 1,
                    borderColor = isCurrent and C.green or { 50, 100, 60, 100 },
                    onClick = function()
                        AudioManager.PlaySFX(SFX.UI_CLICK, 0.3)
                        -- 设为用户方案
                        local curOver = UMC.getOverride(key) or {}
                        curOver.userScheme = sName
                        curOver.preset = nil
                        curOver.dmParams = nil
                        UMC.override(key, curOver)
                        setStatus(key .. " -> 方案: " .. sName, C.green)
                        loadElement(key)
                    end,
                })
            end
            detailContainer:AddChild(schemeRow)
        else
            detailContainer:AddChild(UI.Label {
                text = "无用户方案（去配方实验台创建）",
                fontSize = 9, fontFamily = "sans", fontColor = C.dim,
                width = "100%", marginTop = 2,
            })
        end

        -- ==== 应用层参数（cornerRadius + dmAlpha） ====
        detailContainer:AddChild(Divider("应用层参数"))

        local curCR = cfg.cornerRadius or fullParams.cornerRadius or 10
        detailContainer:AddChild(Shared.SliderRow(
            "圆角半径", 0, 40, curCR,
            function(v)
                v = math.floor(v + 0.5)
                UMC.set(key, { cornerRadius = v })
                preview:SetParam("cornerRadius", v)
                updateElementBtn(key)
            end
        ))

        detailContainer:AddChild(Shared.SliderRow(
            "透明度", 0, 255, dmAlpha,
            function(v)
                v = math.floor(v + 0.5)
                UMC.set(key, { dmAlpha = v })
                preview:SetDMAlpha(v)
                updateElementBtn(key)
            end
        ))

        -- ==== 完整参数编辑（展开全部 DM 参数组滑块） ====
        detailContainer:AddChild(Divider("完整参数编辑 (dmOpts)"))

        detailContainer:AddChild(UI.Label {
            text = "调参自动保存，退出面板即生效",
            fontSize = 9, fontFamily = "sans", fontColor = C.dim, width = "100%",
        })

        detailSlidersContainer = UI.Panel { width = "100%", gap = 2 }

        -- 用 fullParams 构建滑块，修改通过 dmOpts 写入 UMC
        local sliderItems = buildParamSliders(preview, hueBar, fullParams,
            function(paramKey, paramVal)
                -- 每次滑块变化 → 写入 UMC.dmOpts
                local curCfg = UMC.get(key) or {}
                local newOpts = {}
                if curCfg.dmOpts then
                    for ok, ov in pairs(curCfg.dmOpts) do newOpts[ok] = ov end
                end
                newOpts[paramKey] = paramVal
                UMC.set(key, { dmOpts = newOpts })
            end
        )
        for _, item in ipairs(sliderItems) do
            detailSlidersContainer:AddChild(item)
        end
        detailContainer:AddChild(detailSlidersContainer)

        -- ==== 操作按钮 ====
        detailContainer:AddChild(Divider("操作"))
        detailContainer:AddChild(UI.Panel {
            flexDirection = "row", gap = 6, width = "100%",
            children = {
                UI.Button {
                    text = "重置此项", flex = 1, height = 26, fontSize = 10, fontFamily = "sans",
                    backgroundColor = { 80, 50, 30, 180 },
                    textColor = C.orange, borderRadius = 5,
                    borderWidth = 1, borderColor = { 150, 100, 40, 150 },
                    onClick = function()
                        AudioManager.PlaySFX(SFX.UI_CLICK, 0.4)
                        UMC.reset(key)
                        setStatus("已重置: " .. key, C.orange)
                        loadElement(key)
                    end,
                },
                UI.Button {
                    text = "导出配置", flex = 1, height = 26, fontSize = 10, fontFamily = "sans",
                    backgroundColor = { 30, 60, 80, 180 },
                    textColor = { 100, 180, 255, 255 }, borderRadius = 5,
                    borderWidth = 1, borderColor = { 60, 120, 180, 150 },
                    onClick = function()
                        AudioManager.PlaySFX(SFX.UI_CLICK, 0.3)
                        local c = UMC.get(key)
                        if c then
                            local parts = { "[\"" .. key .. "\"] = {" }
                            for ck, cv in pairs(c) do
                                if type(cv) == "string" then
                                    table.insert(parts, "    " .. ck .. " = \"" .. cv .. "\",")
                                elseif type(cv) == "number" then
                                    table.insert(parts, "    " .. ck .. " = " .. cv .. ",")
                                elseif type(cv) == "table" then
                                    local inner = {}
                                    for ik, iv in pairs(cv) do
                                        table.insert(inner, ik .. " = " .. tostring(iv))
                                    end
                                    table.insert(parts, "    " .. ck .. " = { " .. table.concat(inner, ", ") .. " },")
                                end
                            end
                            table.insert(parts, "},")
                            print("[StyleLab-UMC] " .. key .. ":")
                            print(table.concat(parts, "\n"))
                            setStatus("已导出到日志: " .. key, C.green)
                        end
                    end,
                },
            },
        })
    end

    -- ==== 元素选择器（按屏幕分组，中文标签） ====
    for _, group in ipairs(groups) do
        table.insert(children, Divider(group.name .. " (" .. #group.keys .. ")"))
        for _, key in ipairs(group.keys) do
            local cfg = UMC.get(key)
            local src = "?"
            if cfg then
                if cfg.userScheme then src = "方案:" .. cfg.userScheme
                elseif cfg.preset then src = cfg.preset
                end
            end
            local alphaStr = cfg and cfg.dmAlpha and tostring(cfg.dmAlpha) or "255"
            local cnLabel = UMC.getLabel(key)
            local hasOv = UMC.hasOverride(key)

            local btnRow = UI.Panel {
                flexDirection = "row", gap = 3, width = "100%", alignItems = "center",
            }

            local btn = UI.Button {
                text = cnLabel .. "  [" .. src .. "]  a=" .. alphaStr,
                flex = 1, height = 28, fontSize = 9, fontFamily = "sans",
                textAlign = "left", paddingHorizontal = 8,
                backgroundColor = { 30, 25, 55, 180 },
                textColor = hasOv and { 255, 200, 100, 255 } or C.text,
                borderRadius = 5, borderWidth = 1,
                borderColor = { 70, 55, 120, 100 },
                onClick = function()
                    AudioManager.PlaySFX(SFX.UI_CLICK, 0.3)
                    loadElement(key)
                end,
            }
            elementButtons[key] = btn
            btnRow:AddChild(btn)

            -- 单元素快速重置按钮（仅有覆盖时显示醒目样式）
            local resetBtn = UI.Button {
                text = "↺",
                width = 26, height = 28, fontSize = 12, fontFamily = "sans",
                backgroundColor = hasOv and { 80, 50, 30, 200 } or { 40, 35, 60, 120 },
                textColor = hasOv and C.orange or { 100, 90, 120, 100 },
                borderRadius = 5, borderWidth = 1,
                borderColor = hasOv and { 150, 100, 40, 150 } or { 60, 50, 80, 80 },
                onClick = function()
                    AudioManager.PlaySFX(SFX.UI_CLICK, 0.4)
                    UMC.reset(key)
                    setStatus("已重置: " .. cnLabel, C.orange)
                    updateElementBtn(key)
                    if selectedKey == key then loadElement(key) end
                end,
            }
            btnRow:AddChild(resetBtn)

            table.insert(children, btnRow)
        end
    end

    -- ==== 详情编辑区 ====
    table.insert(children, Divider("元素详情"))
    table.insert(children, detailContainer)

    -- ==== 全局操作 ====
    table.insert(children, Divider("全局操作"))
    table.insert(children, UI.Panel {
        flexDirection = "row", gap = 6, width = "100%", marginBottom = 4,
        children = {
            UI.Button {
                text = "重置全部覆盖", flex = 1, height = 28, fontSize = 10, fontFamily = "sans",
                backgroundColor = { 80, 30, 30, 180 },
                textColor = C.red, borderRadius = 6,
                borderWidth = 1, borderColor = { 160, 60, 60, 150 },
                onClick = function()
                    AudioManager.PlaySFX(SFX.UI_CLICK, 0.4)
                    UMC.resetAll()
                    setStatus("已重置全部运行时覆盖", C.orange)
                    -- 更新所有按钮文本
                    for k in pairs(elementButtons) do
                        updateElementBtn(k)
                    end
                    if selectedKey then loadElement(selectedKey) end
                end,
            },
            UI.Button {
                text = "导出全部", flex = 1, height = 28, fontSize = 10, fontFamily = "sans",
                backgroundColor = { 30, 60, 80, 180 },
                textColor = { 100, 180, 255, 255 }, borderRadius = 6,
                borderWidth = 1, borderColor = { 60, 120, 180, 150 },
                onClick = function()
                    AudioManager.PlaySFX(SFX.UI_CLICK, 0.4)
                    local allKeys = UMC.keys()
                    -- 序列化为紧凑格式，通过 error() 弹出以便手机复制
                    local lines = {}
                    for _, k in ipairs(allKeys) do
                        local c = UMC.get(k)
                        if c then
                            local parts = {}
                            -- 排序key保证稳定输出
                            local sortedCK = {}
                            for ck in pairs(c) do table.insert(sortedCK, ck) end
                            table.sort(sortedCK)
                            for _, ck in ipairs(sortedCK) do
                                local cv = c[ck]
                                if type(cv) == "table" then
                                    local inner = {}
                                    local sortedIK = {}
                                    for ik in pairs(cv) do table.insert(sortedIK, ik) end
                                    table.sort(sortedIK)
                                    for _, ik in ipairs(sortedIK) do
                                        table.insert(inner, ik .. "=" .. tostring(cv[ik]))
                                    end
                                    table.insert(parts, ck .. "={" .. table.concat(inner, ",") .. "}")
                                else
                                    table.insert(parts, ck .. "=" .. tostring(cv))
                                end
                            end
                            table.insert(lines, k .. "|" .. table.concat(parts, ","))
                        end
                    end
                    local dump = "[UMC_FULL]\n" .. table.concat(lines, "\n")
                    -- 同时 print 一份到日志
                    print(dump)
                    -- 通过 error() 弹出，手机可复制
                    error(dump)
                end,
            },
        },
    })

    -- 初始提示
    detailContainer:AddChild(UI.Label {
        text = "点击上方元素查看配置",
        fontSize = 11, fontFamily = "sans", fontColor = C.dim,
        textAlign = "center", width = "100%",
        paddingVertical = 20,
    })

    return children
end

-- ============================================================================
-- 构建 Tab UI（双模式切换）
-- ============================================================================
function M.Build()
    local preview = StylePreview { height = 200 }
    local hueBar = HueBar { height = 16, hue = 270, sat = 65, bright = 35 }

    local statusLabel = UI.Label {
        text = "", fontSize = 9, fontFamily = "sans", fontColor = C.dim,
        textAlign = "center", width = "100%",
    }

    local function setStatus(text, color)
        statusLabel:SetStyle({ text = text, fontColor = color or C.dim })
    end

    -- 模式状态
    local currentMode = "B"
    local scrollContainer = UI.Panel { width = "100%", gap = 2 }

    local modeBtnA, modeBtnB

    local function rebuildScroll()
        scrollContainer:ClearChildren()
        local items
        if currentMode == "A" then
            items = BuildModeA(preview, hueBar, statusLabel, setStatus)
        else
            items = BuildModeB(preview, hueBar, statusLabel, setStatus)
        end
        for _, item in ipairs(items) do
            scrollContainer:AddChild(item)
        end
        scrollContainer:AddChild(statusLabel)
    end

    local function switchMode(mode)
        if mode == currentMode then return end
        currentMode = mode
        AudioManager.PlaySFX(SFX.UI_CLICK, 0.4)

        preview:SetAllParams(DM.DEFAULT_PARAMS)
        preview:SetDMAlpha(255)
        preview:SetInfoText(nil)
        hueBar:SetHSB(270, 65, 35)

        local aSel = (mode == "A")
        if modeBtnA then
            modeBtnA:SetStyle({
                backgroundColor = aSel and { 60, 40, 100, 240 } or { 30, 25, 55, 180 },
                textColor = aSel and C.gold or C.dim,
                borderColor = aSel and C.gold or { 60, 50, 80, 120 },
            })
        end
        if modeBtnB then
            modeBtnB:SetStyle({
                backgroundColor = not aSel and { 60, 40, 100, 240 } or { 30, 25, 55, 180 },
                textColor = not aSel and C.gold or C.dim,
                borderColor = not aSel and C.gold or { 60, 50, 80, 120 },
            })
        end

        rebuildScroll()
        setStatus(mode == "A" and "配方实验台" or "UI配置面板", C.accent)
    end

    modeBtnA = UI.Button {
        text = "配方实验台", flex = 1, height = 26, fontSize = 10, fontFamily = "sans",
        backgroundColor = { 30, 25, 55, 180 },
        textColor = C.dim, borderRadius = 5,
        borderWidth = 1, borderColor = { 60, 50, 80, 120 },
        onClick = function() switchMode("A") end,
    }
    modeBtnB = UI.Button {
        text = "UI配置面板", flex = 1, height = 26, fontSize = 10, fontFamily = "sans",
        backgroundColor = { 60, 40, 100, 240 },
        textColor = C.gold, borderRadius = 5,
        borderWidth = 1, borderColor = C.gold,
        onClick = function() switchMode("B") end,
    }

    rebuildScroll()

    return UI.Panel {
        width = "100%", flexGrow = 1, flexShrink = 1,
        children = {
            -- 顶部固定区
            UI.Panel {
                width = "100%", flexShrink = 0,
                paddingHorizontal = 8, paddingTop = 6, paddingBottom = 4,
                gap = 4,
                children = {
                    UI.Label {
                        text = "画图机 v4.0",
                        fontSize = 14, fontFamily = "sans", fontColor = C.gold, fontWeight = "bold",
                        textAlign = "center", width = "100%", marginBottom = 2,
                    },
                    UI.Panel {
                        flexDirection = "row", gap = 6, width = "100%",
                        children = { modeBtnA, modeBtnB },
                    },
                    UI.Panel {
                        width = "100%", height = 200,
                        borderWidth = 1, borderColor = { 80, 70, 120, 120 },
                        borderRadius = 8, overflow = "hidden",
                        children = { preview },
                    },
                },
            },
            UI.Panel {
                width = "100%", height = 1, flexShrink = 0,
                backgroundColor = { 80, 70, 120, 100 },
            },
            UI.ScrollView {
                width = "100%", flexGrow = 1, flexShrink = 1, gap = 2,
                paddingHorizontal = 8, paddingVertical = 4,
                children = { scrollContainer },
            },
        },
    }
end

return M
