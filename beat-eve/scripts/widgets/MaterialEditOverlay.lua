-- ============================================================================
-- MaterialEditOverlay — 游戏内实时材质编辑覆盖层 v2.1
-- 可拖拽浮窗 + 全参数可折叠分组 + 预设 prev/next 切换
--
-- v2.1 修复:
--   - 滑块/Toggle 使用 UMC.setQuiet（不写磁盘），消除 I/O 延迟
--   - Toggle 按钮视觉状态即时更新
--   - 新增保存按钮 + 关闭自动保存
--   - 战斗时停改用 FreezeBattle（不弹暂停面板）
--   - 与 UIEditOverlay 互斥
-- ============================================================================

local UI = require("urhox-libs/UI")
local UMC = require("core.UIMaterialConfig")
local USM = require("core.UserSchemeManager")
local DM = require("core.DrawingMachine")
local AudioManager = require("core.AudioManager")
local GM = require("core.GM")
local DataOverride = require("core.DataOverride")
local FSC = require("core.FontStyleConfig")

local MaterialEditOverlay = {}

-- 布局属性定义（字典结构，与 UIEditOverlay.PROP_DEFS 对齐）
local LAYOUT_PROPS = {
    translateX = { label = "X偏移",  min = -400, max = 400, fmt = "%.0f" },
    translateY = { label = "Y偏移",  min = -400, max = 400, fmt = "%.0f" },
    opacity    = { label = "透明度", min = 0,    max = 100, fmt = "%.0f%%", scale = 100 },
    height     = { label = "高度%",  min = 20,   max = 120, fmt = "%.0f" },
    scale      = { label = "缩放",   min = 30,   max = 200, fmt = "%.0f%%", scale = 100 },
    left       = { label = "左边距", min = -200, max = 500, fmt = "%.0f" },
    right      = { label = "右边距", min = -200, max = 500, fmt = "%.0f" },
    bottom     = { label = "底边距", min = -200, max = 200, fmt = "%.0f" },
}

-- ============================================================================
-- 颜色常量
-- ============================================================================
local C = {
    text      = { 220, 210, 240, 255 },
    dim       = { 160, 150, 180, 200 },
    accent    = { 212, 165, 255, 255 },
    gold      = { 255, 215, 0, 220 },
    green     = { 100, 200, 100, 255 },
    orange    = { 255, 180, 60, 255 },
    red       = { 255, 100, 100, 255 },
    panel     = { 25, 18, 45, 220 },
    btnBg     = { 50, 40, 75, 200 },
    btnActive = { 80, 60, 130, 230 },
    border    = { 80, 70, 120, 150 },
    selBorder = { 212, 165, 255, 200 },
    groupBg   = { 35, 28, 55, 200 },
    groupHdr  = { 45, 35, 70, 230 },
}

-- 面板尺寸
local PANEL_W = 270
local PANEL_INIT_LEFT = 6  -- 默认左侧，避免遮挡战斗右侧意图栏
local PANEL_INIT_TOP = 40

-- ============================================================================
-- 屏幕 → configKey 映射
-- ============================================================================
---@type table<string, string[]>
MaterialEditOverlay.SCREEN_KEYS = {
    Battle = { "battle.skillPanel", "battle.infoBar" },
    Title  = { "title.btnContinue", "title.btnStart", "title.btnAbandon", "title.btnRules", "title.btnCodex", "title.btnCareer" },
    Map    = { "map.navPanel", "map.topBar" },
    Shop   = { "shop.itemCard", "shop.itemCardInstrument", "shop.topBar", "shop.tuneButton", "shop.tuneModal", "shop.tuneSkillCard", "shop.skillCard.beginner", "shop.skillCard.advanced", "shop.skillCard.expert" },
    Reward = { "reward.summaryCard", "reward.skillCard", "reward.skillCard.beginner", "reward.skillCard.advanced", "reward.skillCard.expert", "reward.instrumentCard", "reward.selectionBg" },
    Event  = { "event.bossInfo", "event.resultCard", "event.optionButton" },
    Rest   = { "rest.restButton", "rest.practiceButton", "rest.resultCard" },
    Codex  = { "codex.topBar" },
    Tutorial = { "tutorial.dialogueBox", "tutorial.choiceButton" },
    Nav    = { "nav.header", "nav.legend" },
    Pause  = { "pause.settingsPanel", "pause.keybindPanel", "pause.modalContent" },
    Career = { "career.statsPanel", "career.historyPanel" },
    Encyclopedia = { "encyclopedia.contentPanel" },
}

-- ============================================================================
-- 内部状态
-- ============================================================================
local editing_ = false
local currentScreen_ = nil
local panelWidget_ = nil
local parentWidget_ = nil
local onClose_ = nil
local selectedKey_ = nil
local pauseCallback_ = nil
local resumeCallback_ = nil
local dirty_ = false  -- 是否有未保存的修改
local saving_ = false -- 云端保存进行中（阻止重复点击）
local snapshot_ = {}  -- 打开时的 OVERRIDES 快照，关闭时恢复
local currentTab_ = "material"  -- "material" | "font" | "layout"

-- UI 布局编辑目标（合并 UIEditOverlay）
local uiTargets_ = {}       -- { elementId = widget }
local contextInfo_ = nil    -- { id = string, label = string } | nil

-- 拖拽状态
local panelPosX_ = nil
local panelPosY_ = PANEL_INIT_TOP
local dragStartX_ = 0
local dragStartY_ = 0

-- 折叠状态：groupName → boolean (true = 展开)
local expandedGroups_ = {}

-- UI 引用
local scrollContent_ = nil
local elementBtns_ = {}
local saveIndicator_ = nil
local elementRow_ = nil
local tabBtns_ = {}  -- { material = btn, font = btn, layout = btn }

-- ============================================================================
-- 内置预设名列表（缓存）
-- ============================================================================
local presetNames_ = nil
local function getPresetNames()
    if not presetNames_ then
        presetNames_ = {}
        for name in pairs(DM.PRESETS) do
            table.insert(presetNames_, name)
        end
        table.sort(presetNames_)
    end
    return presetNames_
end

-- ============================================================================
-- 辅助：解析 configKey 对应的完整 DM 参数
-- ============================================================================
local function resolveParams(key)
    local cfg = UMC.get(key)
    if not cfg then return DM.DEFAULT_PARAMS end

    local baseParams = {}
    for k, v in pairs(DM.DEFAULT_PARAMS) do baseParams[k] = v end

    if cfg.userScheme then
        local sp = USM.get(cfg.userScheme)
        if sp then
            for k, v in pairs(sp) do baseParams[k] = v end
        end
    elseif cfg.preset then
        local p = DM.PRESETS[cfg.preset]
        if p then
            for k, v in pairs(p) do baseParams[k] = v end
        end
    elseif cfg.dmParams then
        for k, v in pairs(cfg.dmParams) do baseParams[k] = v end
    end

    if cfg.cornerRadius then baseParams.cornerRadius = cfg.cornerRadius end
    if cfg.dmOpts then
        for k, v in pairs(cfg.dmOpts) do baseParams[k] = v end
    end
    return baseParams
end

-- ============================================================================
-- 标记脏 + 更新保存指示器
-- ============================================================================
local function markDirty()
    dirty_ = true
    if saveIndicator_ then
        saveIndicator_:SetStyle({ text = "*未保存", fontColor = C.orange })
    end
end

-- ============================================================================
-- 修改 dmOpts 参数（不写磁盘）
-- ============================================================================
local function setDmOptQuiet(key, paramKey, value)
    local newOpts = {}
    local curCfg = UMC.get(key) or {}
    if curCfg.dmOpts then
        for ok, ov in pairs(curCfg.dmOpts) do newOpts[ok] = ov end
    end
    newOpts[paramKey] = value
    UMC.setQuiet(key, { dmOpts = newOpts })
    markDirty()
end

-- ============================================================================
-- 紧凑滑块组件
-- ============================================================================
local function SliderRow(label, min, max, value, onChange, opts)
    opts = opts or {}
    local valLabel = UI.Label {
        text = opts.format and string.format(opts.format, value) or tostring(math.floor(value + 0.5)),
        fontSize = 9, fontColor = C.text, width = 32, textAlign = "right",
    }
    local slider = UI.Slider {
        flex = 1, height = 14,
        min = min, max = max, value = value,
        onChange = function(self, v)
            if opts.step and opts.step >= 1 then
                v = math.floor(v / opts.step + 0.5) * opts.step
            elseif opts.step then
                v = math.floor(v / opts.step + 0.5) * opts.step
            end
            valLabel:SetStyle({
                text = opts.format and string.format(opts.format, v) or tostring(math.floor(v + 0.5)),
            })
            if onChange then onChange(v) end
        end,
    }
    return UI.Panel {
        flexDirection = "row", alignItems = "center", gap = 2, width = "100%",
        height = 18,
        children = {
            UI.Label { text = label, fontSize = 9, fontColor = C.dim, width = 56, flexShrink = 0 },
            slider,
            valLabel,
        },
    }
end

-- ============================================================================
-- Toggle 组件（视觉即时更新）
-- ============================================================================
local function ToggleRow(label, value, onChange)
    local isOn = value and true or false
    local toggleBtn
    toggleBtn = UI.Button {
        text = isOn and "ON" or "OFF",
        width = 36, height = 16, fontSize = 8,
        backgroundColor = isOn and { 40, 90, 50, 200 } or { 80, 40, 40, 200 },
        textColor = isOn and C.green or C.red,
        borderRadius = 3,
        onClick = function()
            isOn = not isOn
            -- 即时更新视觉
            toggleBtn:SetStyle({
                text = isOn and "ON" or "OFF",
                backgroundColor = isOn and { 40, 90, 50, 200 } or { 80, 40, 40, 200 },
                textColor = isOn and C.green or C.red,
            })
            AudioManager.PlaySFX(AudioManager.SFX.UI_CLICK, 0.2)
            if onChange then onChange(isOn) end
        end,
    }
    return UI.Panel {
        flexDirection = "row", alignItems = "center", gap = 2, width = "100%",
        height = 20,
        children = {
            UI.Label { text = label, fontSize = 9, fontColor = C.dim, width = 56, flexShrink = 0 },
            UI.Panel { flex = 1 },
            toggleBtn,
        },
    }
end

-- ============================================================================
-- 前向声明（buildGroupControls 中的 pipeline toggle 回调需要引用）
-- ============================================================================
local rebuildScrollContent

-- ============================================================================
-- 构建参数组的控件列表
-- ============================================================================
local function buildGroupControls(key, group)
    local controls = {}
    local fullParams = resolveParams(key)

    for _, paramKey in ipairs(group.keys) do
        local meta = DM.PARAM_META[paramKey]
        if not meta then goto continue end

        local curVal = fullParams[paramKey]
        if curVal == nil then curVal = 0 end

        if meta.pipelineToggle then
            -- pipeline 特殊处理：在 "procedural" ↔ "textured" 间切换
            local isTextured = (curVal == "textured")
            table.insert(controls, ToggleRow(meta.label, isTextured, function(v)
                setDmOptQuiet(key, paramKey, v and "textured" or "procedural")
                rebuildScrollContent()  -- 切换管线后重建UI（显示/隐藏TP组）
            end))
        elseif meta.toggle then
            local boolVal = false
            if type(curVal) == "boolean" then
                boolVal = curVal
            elseif type(curVal) == "number" then
                boolVal = (curVal ~= 0)
            else
                boolVal = curVal and true or false
            end
            table.insert(controls, ToggleRow(meta.label, boolVal, function(v)
                setDmOptQuiet(key, paramKey, v)
            end))
        else
            local step = meta.step or 1
            local fmt = nil
            if step < 1 then fmt = "%.1f" end
            table.insert(controls, SliderRow(
                meta.label, meta.min, meta.max, curVal,
                function(v)
                    if step >= 1 then v = math.floor(v + 0.5) end
                    setDmOptQuiet(key, paramKey, v)
                end,
                { step = step, format = fmt }
            ))
        end

        ::continue::
    end
    return controls
end

-- ============================================================================
-- 构建可折叠参数组
-- ============================================================================
local function buildAccordionGroup(key, group)
    local groupName = group.name
    local isExpanded = expandedGroups_[groupName] or false

    local arrow = isExpanded and "▼" or "▶"
    local header = UI.Button {
        text = arrow .. " " .. groupName,
        width = "100%", height = 22, fontSize = 10,
        textColor = C.accent,
        backgroundColor = C.groupHdr,
        borderRadius = 3,
        textAlign = "left",
        paddingLeft = 6,
        onClick = function()
            AudioManager.PlaySFX(AudioManager.SFX.UI_CLICK, 0.15)
            expandedGroups_[groupName] = not expandedGroups_[groupName]
            rebuildScrollContent()
        end,
    }

    if not isExpanded then
        return UI.Panel {
            width = "100%", gap = 0, marginBottom = 1,
            children = { header },
        }
    end

    local controls = buildGroupControls(key, group)
    return UI.Panel {
        width = "100%", gap = 0, marginBottom = 1,
        children = {
            header,
            UI.Panel {
                width = "100%", gap = 2,
                paddingHorizontal = 4, paddingVertical = 3,
                backgroundColor = C.groupBg,
                children = controls,
            },
        },
    }
end

-- ============================================================================
-- 预设切换 prev/next
-- ============================================================================
local function buildPresetSwitcher(key)
    local cfg = UMC.get(key) or {}
    local pNames = getPresetNames()
    local curPreset = cfg.preset or pNames[1] or "?"
    local curIdx = 1
    for i, n in ipairs(pNames) do
        if n == curPreset then curIdx = i; break end
    end

    local userNames = USM.list()
    local isUserScheme = cfg.userScheme ~= nil
    local sourceText = isUserScheme and ("方案:" .. cfg.userScheme) or curPreset

    local function switchPreset(delta)
        AudioManager.PlaySFX(AudioManager.SFX.UI_CLICK, 0.2)
        local newIdx = curIdx + delta
        if newIdx < 1 then newIdx = #pNames end
        if newIdx > #pNames then newIdx = 1 end
        local curOver = UMC.getOverride(key) or {}
        curOver.preset = pNames[newIdx]
        curOver.userScheme = nil
        curOver.dmParams = nil
        curOver.dmOpts = nil  -- 清理旧参数，避免污染新预设
        UMC.overrideQuiet(key, curOver)
        markDirty()
        rebuildScrollContent()
        MaterialEditOverlay._updateBtns()
    end

    local children = {
        UI.Button {
            text = "◀", width = 22, height = 20, fontSize = 10,
            backgroundColor = C.btnBg, textColor = C.text, borderRadius = 3,
            onClick = function() switchPreset(-1) end,
        },
        UI.Label {
            text = sourceText, fontSize = 9, fontColor = C.gold,
            flex = 1, textAlign = "center", flexShrink = 1,
        },
        UI.Button {
            text = "▶", width = 22, height = 20, fontSize = 10,
            backgroundColor = C.btnBg, textColor = C.text, borderRadius = 3,
            onClick = function() switchPreset(1) end,
        },
    }

    -- 用户方案/预设模式切换
    if #userNames > 0 then
        table.insert(children, UI.Button {
            text = isUserScheme and "预设" or "方案",
            width = 32, height = 20, fontSize = 8,
            backgroundColor = isUserScheme and C.btnBg or { 30, 60, 40, 200 },
            textColor = isUserScheme and C.text or C.green,
            borderRadius = 3, marginLeft = 2,
            onClick = function()
                AudioManager.PlaySFX(AudioManager.SFX.UI_CLICK, 0.2)
                local curOver = UMC.getOverride(key) or {}
                if isUserScheme then
                    curOver.userScheme = nil
                    curOver.preset = pNames[1]
                    curOver.dmParams = nil
                else
                    if #userNames > 0 then
                        curOver.userScheme = userNames[1]
                        curOver.preset = nil
                        curOver.dmParams = nil
                    end
                end
                UMC.overrideQuiet(key, curOver)
                markDirty()
                rebuildScrollContent()
                MaterialEditOverlay._updateBtns()
            end,
        })
    end

    return UI.Panel {
        flexDirection = "row", alignItems = "center", gap = 2, width = "100%",
        height = 24,
        children = children,
    }
end

-- 用户方案 prev/next（方案模式下）
local function buildUserSchemeSwitcher(key)
    local cfg = UMC.get(key) or {}
    if not cfg.userScheme then return nil end

    local userNames = USM.list()
    if #userNames <= 1 then return nil end

    local curIdx = 1
    for i, n in ipairs(userNames) do
        if n == cfg.userScheme then curIdx = i; break end
    end

    local function switchScheme(delta)
        AudioManager.PlaySFX(AudioManager.SFX.UI_CLICK, 0.2)
        local newIdx = curIdx + delta
        if newIdx < 1 then newIdx = #userNames end
        if newIdx > #userNames then newIdx = 1 end
        local curOver = UMC.getOverride(key) or {}
        curOver.userScheme = userNames[newIdx]
        curOver.preset = nil
        curOver.dmParams = nil
        UMC.overrideQuiet(key, curOver)
        markDirty()
        rebuildScrollContent()
        MaterialEditOverlay._updateBtns()
    end

    return UI.Panel {
        flexDirection = "row", alignItems = "center", gap = 2, width = "100%",
        height = 22,
        children = {
            UI.Button {
                text = "◀", width = 22, height = 18, fontSize = 9,
                backgroundColor = C.btnBg, textColor = C.green, borderRadius = 3,
                onClick = function() switchScheme(-1) end,
            },
            UI.Label {
                text = cfg.userScheme, fontSize = 9, fontColor = C.green,
                flex = 1, textAlign = "center",
            },
            UI.Button {
                text = "▶", width = 22, height = 18, fontSize = 9,
                backgroundColor = C.btnBg, textColor = C.green, borderRadius = 3,
                onClick = function() switchScheme(1) end,
            },
        },
    }
end

-- ============================================================================
-- Tab 切换样式更新
-- ============================================================================
local function updateTabStyles()
    local labels = { material = "材质", font = "字体", layout = "布局" }
    for tab, btn in pairs(tabBtns_) do
        local isSel = (tab == currentTab_)
        btn:SetStyle({
            text = labels[tab],
            backgroundColor = isSel and C.btnActive or { 30, 25, 50, 180 },
            textColor = isSel and C.gold or C.dim,
            borderBottomWidth = isSel and 2 or 0,
            borderBottomColor = isSel and C.accent or { 0, 0, 0, 0 },
        })
    end
end

-- ============================================================================
-- 字体角色手风琴组件
-- ============================================================================
local function buildFontRoleAccordion(roleKey)
    local groupName = "font:" .. roleKey
    local isExpanded = expandedGroups_[groupName] or false
    local label = FSC.LABELS[roleKey] or roleKey
    local hasOv = FSC.HasOverride(roleKey)
    local arrow = isExpanded and "▼" or "▶"
    local labelColor = hasOv and C.orange or C.accent

    local header = UI.Button {
        text = arrow .. " " .. label,
        width = "100%", height = 22, fontSize = 10,
        textColor = labelColor,
        backgroundColor = C.groupHdr,
        borderRadius = 3,
        textAlign = "left",
        paddingLeft = 6,
        onClick = function()
            AudioManager.PlaySFX(AudioManager.SFX.UI_CLICK, 0.15)
            expandedGroups_[groupName] = not expandedGroups_[groupName]
            rebuildScrollContent()
        end,
    }

    if not isExpanded then
        return UI.Panel { width = "100%", gap = 0, marginBottom = 1, children = { header } }
    end

    local cur = FSC.Get(roleKey)
    local defaults = FSC.GetDefaults()[roleKey] or { face = "sans", size = 14 }
    local controls = {}

    -- 字体族 prev/next 切换
    local families = FSC.FONT_FAMILIES
    local curFaceIdx = 1
    for i, f in ipairs(families) do
        if f == cur.face then curFaceIdx = i; break end
    end
    local faceLabel = FSC.FONT_FAMILY_LABELS[cur.face] or cur.face

    local function switchFace(delta)
        AudioManager.PlaySFX(AudioManager.SFX.UI_CLICK, 0.2)
        local newIdx = curFaceIdx + delta
        if newIdx < 1 then newIdx = #families end
        if newIdx > #families then newIdx = 1 end
        DataOverride.SetProp("fontStyle", roleKey, "fontFamily", families[newIdx], defaults.face)
        markDirty()
        FSC.NotifyChange(roleKey)
        rebuildScrollContent()
    end

    table.insert(controls, UI.Panel {
        flexDirection = "row", alignItems = "center", gap = 2, width = "100%", height = 22,
        children = {
            UI.Label { text = "字体", fontSize = 9, fontColor = C.dim, width = 56, flexShrink = 0 },
            UI.Button {
                text = "◀", width = 22, height = 18, fontSize = 9,
                backgroundColor = C.btnBg, textColor = C.text, borderRadius = 3,
                onClick = function() switchFace(-1) end,
            },
            UI.Label {
                text = faceLabel, fontSize = 9, fontColor = C.gold,
                flex = 1, textAlign = "center",
            },
            UI.Button {
                text = "▶", width = 22, height = 18, fontSize = 9,
                backgroundColor = C.btnBg, textColor = C.text, borderRadius = 3,
                onClick = function() switchFace(1) end,
            },
        },
    })

    -- 字号滑条
    table.insert(controls, SliderRow("字号", 6, 48, cur.size, function(v)
        v = math.floor(v + 0.5)
        DataOverride.SetProp("fontStyle", roleKey, "fontSize", v, defaults.size)
        markDirty()
        FSC.NotifyChange(roleKey)
    end))

    -- 单项重置
    table.insert(controls, UI.Panel {
        flexDirection = "row", justifyContent = "flex-end", width = "100%",
        children = {
            UI.Button {
                text = "重置", width = 40, height = 16, fontSize = 8,
                backgroundColor = { 80, 50, 30, 150 },
                textColor = C.orange, borderRadius = 3,
                onClick = function()
                    AudioManager.PlaySFX(AudioManager.SFX.UI_CLICK, 0.3)
                    local ovs = DataOverride.GetOverrides("fontStyle")
                    if ovs[roleKey] then
                        ovs[roleKey] = nil
                        DataOverride._ScheduleSave()
                    end
                    markDirty()
                    FSC.NotifyChange(roleKey)
                    rebuildScrollContent()
                end,
            },
        },
    })

    return UI.Panel {
        width = "100%", gap = 0, marginBottom = 1,
        children = {
            header,
            UI.Panel {
                width = "100%", gap = 2,
                paddingHorizontal = 4, paddingVertical = 3,
                backgroundColor = C.groupBg,
                children = controls,
            },
        },
    }
end

-- ============================================================================
-- 字体 Tab 内容
-- ============================================================================
local function buildFontTabContent()
    if not scrollContent_ then return end

    local roles = FSC.SCREEN_ROLES[currentScreen_]
    if not roles or #roles == 0 then
        scrollContent_:AddChild(UI.Label {
            text = "此屏幕暂无字体角色",
            fontSize = 10, fontColor = C.dim, width = "100%",
            textAlign = "center", marginTop = 20,
        })
        return
    end

    scrollContent_:AddChild(UI.Label {
        text = "字体样式",
        fontSize = 11, fontColor = C.gold, fontWeight = "bold",
        width = "100%", marginBottom = 4,
    })

    for _, roleKey in ipairs(roles) do
        scrollContent_:AddChild(buildFontRoleAccordion(roleKey))
    end

    -- 底部：全部重置
    scrollContent_:AddChild(UI.Panel {
        width = "100%", height = 1, backgroundColor = { 80, 70, 120, 80 },
        marginTop = 4, marginBottom = 2,
    })
    scrollContent_:AddChild(UI.Button {
        text = "重置全部字体", width = "100%", height = 22, fontSize = 9,
        backgroundColor = { 90, 30, 30, 180 },
        textColor = C.red, borderRadius = 4,
        borderWidth = 1, borderColor = { 150, 50, 50, 100 },
        onClick = function()
            AudioManager.PlaySFX(AudioManager.SFX.UI_CLICK, 0.4)
            local ovs = DataOverride.GetOverrides("fontStyle")
            for _, rk in ipairs(roles) do
                ovs[rk] = nil
            end
            DataOverride._ScheduleSave()
            markDirty()
            for _, rk in ipairs(roles) do
                FSC.NotifyChange(rk)
            end
            rebuildScrollContent()
        end,
    })
end

-- ============================================================================
-- 布局 Tab 内容
-- ============================================================================
local function buildLayoutTabContent()
    if not scrollContent_ then return end

    local ok2, UIEditOverlay = pcall(require, "widgets.UIEditOverlay")
    if not ok2 or not UIEditOverlay or not UIEditOverlay.ELEMENTS then
        scrollContent_:AddChild(UI.Label {
            text = "布局模块未加载", fontSize = 10, fontColor = C.dim,
            width = "100%", textAlign = "center", marginTop = 20,
        })
        return
    end

    local screenElems = UIEditOverlay.ELEMENTS[currentScreen_]
    if not screenElems or #screenElems == 0 then
        scrollContent_:AddChild(UI.Label {
            text = "此屏幕暂无布局项",
            fontSize = 10, fontColor = C.dim, width = "100%",
            textAlign = "center", marginTop = 20,
        })
        return
    end

    scrollContent_:AddChild(UI.Label {
        text = "UI 布局调整",
        fontSize = 11, fontColor = { 100, 200, 255, 255 },
        fontWeight = "bold", width = "100%", marginBottom = 4,
    })

    for _, elemDef in ipairs(screenElems) do
        local layoutGroupName = "layout:" .. elemDef.id
        local isLayoutExpanded = expandedGroups_[layoutGroupName] or false
        local layoutArrow = isLayoutExpanded and "▼" or "▶"

        local ovs = DataOverride.GetOverrides("uiLayout")
        local layoutHasOv = ovs[elemDef.id] ~= nil
        local labelColor = layoutHasOv and C.orange or { 100, 200, 255, 255 }

        local layoutHeader = UI.Button {
            text = layoutArrow .. " " .. elemDef.label,
            width = "100%", height = 22, fontSize = 10,
            textColor = labelColor,
            backgroundColor = C.groupHdr,
            borderRadius = 3,
            textAlign = "left",
            paddingLeft = 6,
            onClick = function()
                AudioManager.PlaySFX(AudioManager.SFX.UI_CLICK, 0.15)
                expandedGroups_[layoutGroupName] = not expandedGroups_[layoutGroupName]
                rebuildScrollContent()
            end,
        }

        if not isLayoutExpanded then
            scrollContent_:AddChild(UI.Panel {
                width = "100%", gap = 0, marginBottom = 1,
                children = { layoutHeader },
            })
        else
            local layoutControls = {}
            local curOv = ovs[elemDef.id]

            for _, propKey in ipairs(elemDef.props) do
                local lp = LAYOUT_PROPS[propKey]
                if not lp then goto nextProp end

                local curVal = elemDef.defaults[propKey] or 0
                if curOv and curOv[propKey] ~= nil then
                    curVal = curOv[propKey]
                end
                local displayVal = lp.scale and (curVal * lp.scale) or curVal
                local targetWidget = uiTargets_[elemDef.id]

                table.insert(layoutControls, SliderRow(
                    lp.label, lp.min, lp.max, displayVal,
                    function(v)
                        local realVal = lp.scale and (v / lp.scale) or math.floor(v)
                        DataOverride.SetProp("uiLayout", elemDef.id, propKey, realVal, elemDef.defaults[propKey])
                        if targetWidget then
                            if propKey == "opacity" then
                                targetWidget:SetStyle({ opacity = realVal })
                            elseif propKey == "height" then
                                targetWidget:SetStyle({ height = realVal .. "%" })
                            else
                                targetWidget:SetStyle({ [propKey] = realVal })
                            end
                        end
                    end,
                    { format = lp.fmt }
                ))
                ::nextProp::
            end

            table.insert(layoutControls, UI.Panel {
                flexDirection = "row", justifyContent = "flex-end", width = "100%",
                children = {
                    UI.Button {
                        text = "重置", width = 40, height = 16, fontSize = 8,
                        backgroundColor = { 80, 50, 30, 150 },
                        textColor = C.orange, borderRadius = 3,
                        onClick = function()
                            AudioManager.PlaySFX(AudioManager.SFX.UI_CLICK, 0.3)
                            local o = DataOverride.GetOverrides("uiLayout")
                            if o[elemDef.id] then
                                o[elemDef.id] = nil
                                DataOverride._AddLog("uiLayout", elemDef.id, "RESET", nil, nil)
                                DataOverride._ScheduleSave()
                            end
                            local tw = uiTargets_[elemDef.id]
                            if tw then
                                local resetStyle = {}
                                for _, p in ipairs(elemDef.props) do
                                    local dv = elemDef.defaults[p]
                                    if p == "opacity" then resetStyle.opacity = dv
                                    elseif p == "height" then resetStyle.height = dv .. "%"
                                    else resetStyle[p] = dv end
                                end
                                tw:SetStyle(resetStyle)
                            end
                            rebuildScrollContent()
                        end,
                    },
                },
            })

            scrollContent_:AddChild(UI.Panel {
                width = "100%", gap = 0, marginBottom = 1,
                children = {
                    layoutHeader,
                    UI.Panel {
                        width = "100%", gap = 2,
                        paddingHorizontal = 4, paddingVertical = 3,
                        backgroundColor = C.groupBg,
                        children = layoutControls,
                    },
                },
            })
        end
    end
end

-- ============================================================================
-- 重建滚动区域内容（核心函数）
-- ============================================================================
rebuildScrollContent = function()
    if not scrollContent_ then return end
    scrollContent_:ClearChildren()

    -- Tab 分发
    if currentTab_ == "font" then
        buildFontTabContent()
        return
    elseif currentTab_ == "layout" then
        buildLayoutTabContent()
        return
    end

    -- ---- 材质 Tab ----
    if not selectedKey_ then return end

    local key = selectedKey_
    local cnLabel, cnDesc = UMC.getLabel(key)
    local cfg = UMC.get(key) or {}
    local hasOv = UMC.hasOverride(key)

    -- ---- 标题行 ----
    scrollContent_:AddChild(UI.Panel {
        flexDirection = "row", alignItems = "center", gap = 2, width = "100%",
        children = {
            UI.Label { text = cnLabel, fontSize = 11, fontColor = C.gold, fontWeight = "bold" },
            UI.Panel { flex = 1 },
            UI.Label {
                text = hasOv and "已改" or "默认",
                fontSize = 8,
                fontColor = hasOv and C.orange or C.dim,
            },
        },
    })
    scrollContent_:AddChild(UI.Label {
        text = key, fontSize = 7, fontColor = C.dim, width = "100%",
    })

    -- ---- 预设切换 ----
    scrollContent_:AddChild(buildPresetSwitcher(key))

    local schemeSwitcher = buildUserSchemeSwitcher(key)
    if schemeSwitcher then
        scrollContent_:AddChild(schemeSwitcher)
    end

    -- ---- 分隔线 ----
    scrollContent_:AddChild(UI.Panel {
        width = "100%", height = 1, backgroundColor = { 80, 70, 120, 80 },
        marginTop = 2, marginBottom = 2,
    })

    -- ---- 透明度（不在 PARAM_GROUPS 中） ----
    local dmAlpha = cfg.dmAlpha or 255
    scrollContent_:AddChild(SliderRow("整体透明", 0, 255, dmAlpha, function(v)
        v = math.floor(v + 0.5)
        UMC.setQuiet(key, { dmAlpha = v })
        markDirty()
        MaterialEditOverlay._updateBtns()
    end))

    -- 圆角
    local cr = cfg.cornerRadius or 10
    scrollContent_:AddChild(SliderRow("圆角半径", 0, 40, cr, function(v)
        v = math.floor(v + 0.5)
        UMC.setQuiet(key, { cornerRadius = v })
        markDirty()
    end))

    -- ---- 分隔线 ----
    scrollContent_:AddChild(UI.Panel {
        width = "100%", height = 1, backgroundColor = { 80, 70, 120, 80 },
        marginTop = 2, marginBottom = 2,
    })

    -- ---- 18 个参数组（手风琴折叠） ----
    local fullParams = resolveParams(key)
    local isTexturedPipeline = (fullParams.pipeline == "textured")

    for _, group in ipairs(DM.PARAM_GROUPS) do
        if group.pipelineGroup == "textured" and not isTexturedPipeline then
            goto nextGroup
        end
        scrollContent_:AddChild(buildAccordionGroup(key, group))
        ::nextGroup::
    end

    -- ---- 图片染色（仅 catalogKey 模式且 tintable=true 时显示） ----
    local tintCfg = UMC.get(key) or {}
    if tintCfg.catalogKey then
        local catEntry = DM.TEXTURE_CATALOG[tintCfg.catalogKey]
        if catEntry and catEntry.tintable then
            local imgTintGroupName = "imgTint"
            local imgTintExpanded = expandedGroups_[imgTintGroupName] or false
            local imgTintArrow = imgTintExpanded and "▼" or "▶"

            local imgTintHeader = UI.Button {
                text = imgTintArrow .. " 图片染色",
                width = "100%", height = 22, fontSize = 10,
                textColor = C.accent,
                backgroundColor = C.groupHdr,
                borderRadius = 3,
                textAlign = "left",
                paddingLeft = 6,
                onClick = function()
                    AudioManager.PlaySFX(AudioManager.SFX.UI_CLICK, 0.15)
                    expandedGroups_[imgTintGroupName] = not expandedGroups_[imgTintGroupName]
                    rebuildScrollContent()
                end,
            }

            if not imgTintExpanded then
                scrollContent_:AddChild(UI.Panel {
                    width = "100%", gap = 0, marginBottom = 1,
                    children = { imgTintHeader },
                })
            else
                local dmOpts = tintCfg.dmOpts or {}
                local tintControls = {}

                -- 辅助：合并写入 dmOpts（避免浅合并丢失其他字段）
                local function setImgTintOpt(prop, val)
                    local cur = UMC.get(key) or {}
                    local merged = {}
                    if cur.dmOpts then
                        for k2, v2 in pairs(cur.dmOpts) do merged[k2] = v2 end
                    end
                    merged[prop] = val
                    UMC.setQuiet(key, { dmOpts = merged })
                    markDirty()
                end

                -- 开关
                table.insert(tintControls, ToggleRow("启用", dmOpts.imgTintEnable, function(on)
                    setImgTintOpt("imgTintEnable", on)
                end))

                -- HSB 滑块
                table.insert(tintControls, SliderRow("色相", 0, 360, dmOpts.imgTintHue or 0, function(v)
                    setImgTintOpt("imgTintHue", math.floor(v + 0.5))
                end, { step = 1, format = "%.0f°" }))

                table.insert(tintControls, SliderRow("饱和度", 0, 100, dmOpts.imgTintSat or 100, function(v)
                    setImgTintOpt("imgTintSat", math.floor(v + 0.5))
                end, { step = 1, format = "%.0f%%" }))

                table.insert(tintControls, SliderRow("明度", 0, 100, dmOpts.imgTintBright or 100, function(v)
                    setImgTintOpt("imgTintBright", math.floor(v + 0.5))
                end, { step = 1, format = "%.0f%%" }))

                table.insert(tintControls, SliderRow("不透明度", 0, 255, dmOpts.imgTintAlpha or 255, function(v)
                    setImgTintOpt("imgTintAlpha", math.floor(v + 0.5))
                end, { step = 1, format = "%.0f" }))

                scrollContent_:AddChild(UI.Panel {
                    width = "100%", gap = 0, marginBottom = 1,
                    children = {
                        imgTintHeader,
                        UI.Panel {
                            width = "100%", gap = 2,
                            paddingHorizontal = 4, paddingVertical = 3,
                            backgroundColor = C.groupBg,
                            children = tintControls,
                        },
                    },
                })
            end
        end
    end

    -- ---- 底部操作 ----
    scrollContent_:AddChild(UI.Panel {
        width = "100%", height = 1, backgroundColor = { 80, 70, 120, 80 },
        marginTop = 4, marginBottom = 2,
    })
    scrollContent_:AddChild(UI.Panel {
        flexDirection = "row", gap = 4, width = "100%",
        children = {
            UI.Button {
                text = "重置此项", flex = 1, height = 22, fontSize = 9,
                backgroundColor = { 80, 50, 30, 180 },
                textColor = C.orange, borderRadius = 4,
                borderWidth = 1, borderColor = { 150, 100, 40, 100 },
                onClick = function()
                    AudioManager.PlaySFX(AudioManager.SFX.UI_CLICK, 0.4)
                    UMC.reset(key)  -- reset 写磁盘，一次性操作没问题
                    dirty_ = false
                    rebuildScrollContent()
                    MaterialEditOverlay._updateBtns()
                    if saveIndicator_ then
                        saveIndicator_:SetStyle({ text = "已保存", fontColor = C.green })
                    end
                end,
            },
            UI.Button {
                text = "全部重置", flex = 1, height = 22, fontSize = 9,
                backgroundColor = { 90, 30, 30, 180 },
                textColor = C.red, borderRadius = 4,
                borderWidth = 1, borderColor = { 150, 50, 50, 100 },
                onClick = function()
                    AudioManager.PlaySFX(AudioManager.SFX.UI_CLICK, 0.4)
                    local keys = MaterialEditOverlay.SCREEN_KEYS[currentScreen_]
                    if keys then
                        for _, k in ipairs(keys) do UMC.reset(k) end
                    end
                    dirty_ = false
                    rebuildScrollContent()
                    MaterialEditOverlay._updateBtns()
                    if saveIndicator_ then
                        saveIndicator_:SetStyle({ text = "已保存", fontColor = C.green })
                    end
                end,
            },
        },
    })
end

-- ============================================================================
-- 更新元素选择按钮样式
-- ============================================================================
function MaterialEditOverlay._updateBtns()
    for key, btn in pairs(elementBtns_) do
        local cnLabel = UMC.getLabel(key)
        local hasOv = UMC.hasOverride(key)
        local isSel = (key == selectedKey_)
        btn:SetStyle({
            text = cnLabel,
            backgroundColor = isSel and C.btnActive or C.btnBg,
            textColor = isSel and C.gold or (hasOv and C.orange or C.text),
            borderColor = isSel and C.selBorder or C.border,
        })
    end
end

-- ============================================================================
-- 保存到磁盘
-- ============================================================================
local function doSave()
    if saving_ then return end  -- 防止重复点击
    saving_ = true
    dirty_ = false

    -- 立即显示"保存中..."
    if saveIndicator_ then
        saveIndicator_:SetStyle({ text = "保存中...", fontColor = C.orange })
    end

    -- 同时保存字体样式数据（走 DataOverride 通道）
    DataOverride.SaveNow()

    UMC.save({
        ok = function()
            saving_ = false
            if saveIndicator_ then
                saveIndicator_:SetStyle({ text = "已保存", fontColor = C.green })
            end
            -- 保存成功后更新快照为当前状态，关闭时不会回退已保存的修改
            if snapshot_ then
                for key, _ in pairs(snapshot_) do
                    local ov = UMC.getOverride(key)
                    if ov then
                        local copy = {}
                        for k, v in pairs(ov) do copy[k] = v end
                        snapshot_[key] = copy
                    else
                        snapshot_[key] = false
                    end
                end
            end
            -- 同步更新字体快照
            if fontSnapshot_ then
                local curFontOvs = DataOverride.GetOverrides("fontStyle")
                fontSnapshot_ = {}
                for rk, rv in pairs(curFontOvs) do
                    if type(rv) == "table" then
                        local copy = {}
                        for k, v in pairs(rv) do copy[k] = v end
                        fontSnapshot_[rk] = copy
                    end
                end
            end
        end,
        error = function(reason)
            saving_ = false
            print("[MaterialEdit] 云端保存失败: " .. tostring(reason))
            if saveIndicator_ then
                saveIndicator_:SetStyle({ text = "保存失败!", fontColor = {255,80,80,255} })
            end
            -- 保存失败，标记回脏状态，允许用户重试
            dirty_ = true
        end,
    })
end

-- ============================================================================
-- 公共 API
-- ============================================================================

function MaterialEditOverlay.IsOpen()
    return editing_
end

--- 获取当前编辑状态（用于 FSC 静默重建时保存/恢复）
---@return table|nil state { screenName, tab }
function MaterialEditOverlay.GetEditState()
    if not editing_ then return nil end
    return { screenName = currentScreen_, tab = currentTab_ }
end

--- 打开材质编辑浮窗
---@param screenName string
---@param parentWidget any
---@param opts? { onClose?: function, onPause?: function, onResume?: function, uiTargets?: table, contextInfo?: table, initialTab?: string }
function MaterialEditOverlay.Open(screenName, parentWidget, opts)
    opts = opts or {}
    local keys = MaterialEditOverlay.SCREEN_KEYS[screenName]
    if not keys or #keys == 0 then
        print("[MaterialEditOverlay] No material keys for: " .. screenName)
        return
    end

    -- 互斥：关闭 UIEditOverlay
    local ok, UIEditOverlay = pcall(require, "widgets.UIEditOverlay")
    if ok and UIEditOverlay and UIEditOverlay.IsOpen then
        if UIEditOverlay.IsOpen() then
            UIEditOverlay.Close()
        end
    end

    MaterialEditOverlay.Close()

    editing_ = true
    currentScreen_ = screenName
    parentWidget_ = parentWidget
    onClose_ = opts.onClose
    pauseCallback_ = opts.onPause
    resumeCallback_ = opts.onResume
    uiTargets_ = opts.uiTargets or {}
    contextInfo_ = opts.contextInfo or nil
    selectedKey_ = keys[1]
    elementBtns_ = {}
    expandedGroups_ = {}
    dirty_ = false

    -- 支持恢复到指定 Tab（FSC 静默重建用）
    if opts.initialTab then
        currentTab_ = opts.initialTab
    end

    -- 打开时快照所有编辑 key 的当前 OVERRIDES（关闭时恢复用）
    snapshot_ = {}
    for _, key in ipairs(keys) do
        local ov = UMC.getOverride(key)
        if ov then
            -- 深拷贝一层
            local copy = {}
            for k, v in pairs(ov) do copy[k] = v end
            snapshot_[key] = copy
        else
            snapshot_[key] = false  -- 标记"原本没有覆盖"
        end
    end

    -- 打开时快照当前屏幕的字体样式覆盖（关闭时恢复用）
    fontSnapshot_ = {}
    local fontRoles = FSC.SCREEN_ROLES[screenName]
    if fontRoles then
        local fontOvs = DataOverride.GetOverrides("fontStyle")
        for _, rk in ipairs(fontRoles) do
            local ov = fontOvs[rk]
            if ov and type(ov) == "table" then
                local copy = {}
                for k, v in pairs(ov) do copy[k] = v end
                fontSnapshot_[rk] = copy
            else
                fontSnapshot_[rk] = false
            end
        end
    end

    -- 战斗冻结
    if pauseCallback_ then
        pauseCallback_()
    end

    -- 初始化面板位置
    local sw = graphics:GetWidth() / graphics:GetDPR()
    if panelPosX_ == nil then
        panelPosX_ = PANEL_INIT_LEFT  -- 左侧默认，不遮挡右侧意图栏
    end
    panelPosY_ = PANEL_INIT_TOP

    -- 元素选择按钮
    local elemBtnList = {}
    for _, key in ipairs(keys) do
        local cnLabel = UMC.getLabel(key)
        local isSel = (key == selectedKey_)
        local hasOv = UMC.hasOverride(key)

        local btn = UI.Button {
            text = cnLabel,
            height = 20, fontSize = 8,
            paddingHorizontal = 5,
            backgroundColor = isSel and C.btnActive or C.btnBg,
            textColor = isSel and C.gold or (hasOv and C.orange or C.text),
            borderWidth = 1,
            borderColor = isSel and C.selBorder or C.border,
            borderRadius = 3,
            onClick = function()
                AudioManager.PlaySFX(AudioManager.SFX.UI_CLICK, 0.2)
                selectedKey_ = key
                MaterialEditOverlay._updateBtns()
                rebuildScrollContent()
            end,
        }
        elementBtns_[key] = btn
        table.insert(elemBtnList, btn)
    end

    -- 滚动内容容器
    scrollContent_ = UI.Panel { width = "100%", gap = 2 }

    -- 保存状态指示
    saveIndicator_ = UI.Label {
        text = "", fontSize = 8, fontColor = C.dim,
    }

    -- ---- 标题栏（可拖拽） ----
    local titleBar = UI.Panel {
        flexDirection = "row", alignItems = "center", width = "100%",
        height = 34,
        paddingHorizontal = 6,
        backgroundColor = { 40, 30, 65, 250 },
        borderTopLeftRadius = 8, borderTopRightRadius = 8,
        cursor = "move",
        children = {
            UI.Label {
                text = "编辑",
                fontSize = 10, fontColor = C.text, fontWeight = "bold",
            },
            UI.Label {
                text = " " .. screenName,
                fontSize = 8, fontColor = C.dim,
            },
            UI.Panel { flex = 1 },
            saveIndicator_,
            UI.Button {
                text = "保存", width = 34, height = 20, fontSize = 8,
                backgroundColor = { 40, 80, 50, 220 },
                textColor = C.green, borderRadius = 3,
                marginLeft = 4,
                onClick = function()
                    AudioManager.PlaySFX(AudioManager.SFX.UI_CLICK, 0.3)
                    doSave()
                end,
            },
            UI.Button {
                text = "×", width = 20, height = 20, fontSize = 12,
                backgroundColor = { 0, 0, 0, 0 }, textColor = C.red,
                borderRadius = 10, marginLeft = 2,
                onClick = function()
                    MaterialEditOverlay.Close()
                end,
            },
        },
    }

    -- 拖拽事件
    function titleBar:OnPanStart(event)
        dragStartX_ = panelPosX_
        dragStartY_ = panelPosY_
        self.state = self.state or {}
        self.state.isDragging = true
        return true
    end
    function titleBar:OnPanMove(event)
        local tx = event.totalDeltaX or 0
        local ty = event.totalDeltaY or 0
        panelPosX_ = dragStartX_ + tx
        panelPosY_ = dragStartY_ + ty
        local scrW = graphics:GetWidth() / graphics:GetDPR()
        local scrH = graphics:GetHeight() / graphics:GetDPR()
        panelPosX_ = math.max(0, math.min(panelPosX_, scrW - 60))
        panelPosY_ = math.max(0, math.min(panelPosY_, scrH - 60))
        if panelWidget_ then
            panelWidget_:SetStyle({ left = panelPosX_, top = panelPosY_ })
        end
    end
    function titleBar:OnPanEnd(event)
        self.state = self.state or {}
        self.state.isDragging = false
    end

    -- ---- Tab 栏 ----
    local TAB_DEFS = {
        { key = "material", label = "材质" },
        { key = "font",     label = "字体" },
        { key = "layout",   label = "布局" },
    }
    tabBtns_ = {}
    local tabBtnList = {}
    for _, td in ipairs(TAB_DEFS) do
        local isSel = (td.key == currentTab_)
        local btn = UI.Button {
            text = td.label,
            height = 22, fontSize = 9,
            paddingHorizontal = 8,
            backgroundColor = isSel and C.accent or C.btnBg,
            textColor = isSel and { 30, 20, 50, 255 } or C.dim,
            fontWeight = isSel and "bold" or "normal",
            borderRadius = 4,
            onClick = function()
                AudioManager.PlaySFX(AudioManager.SFX.UI_CLICK, 0.2)
                currentTab_ = td.key
                updateTabStyles()
                -- 材质 tab 显示元素选择行，其他 tab 隐藏
                if elementRow_ then
                    elementRow_:SetStyle({ display = (currentTab_ == "material") and "flex" or "none" })
                end
                rebuildScrollContent()
            end,
        }
        tabBtns_[td.key] = btn
        table.insert(tabBtnList, btn)
    end

    local tabBar = UI.Panel {
        flexDirection = "row", gap = 3, width = "100%",
        paddingHorizontal = 6, paddingVertical = 3,
        backgroundColor = { 35, 25, 55, 200 },
        children = tabBtnList,
    }

    -- 元素选择行（仅材质 tab 可见）
    elementRow_ = UI.Panel {
        flexDirection = "row", gap = 3, width = "100%",
        flexWrap = "wrap",
        paddingHorizontal = 6, paddingVertical = 4,
        children = elemBtnList,
    }

    -- ---- 浮窗主体 ----
    panelWidget_ = UI.Panel {
        position = "absolute",
        left = panelPosX_,
        top = panelPosY_,
        width = PANEL_W,
        maxHeight = "85%",
        backgroundColor = C.panel,
        borderWidth = 1, borderColor = C.border,
        borderRadius = 8,
        gap = 0,
        zIndex = 200,
        children = {
            titleBar,
            tabBar,
            elementRow_,
            -- 分隔线
            UI.Panel { width = "100%", height = 1, backgroundColor = { 80, 70, 120, 80 } },
            -- 可滚动参数区
            UI.ScrollView {
                width = "100%", flexGrow = 1, flexShrink = 1,
                paddingHorizontal = 6, paddingVertical = 4,
                gap = 1,
                children = { scrollContent_ },
            },
        },
    }

    parentWidget:AddChild(panelWidget_)
    rebuildScrollContent()
end

--- 实际执行关闭清理（内部用）
local function doCloseCleanup()
    if panelWidget_ and parentWidget_ then
        parentWidget_:RemoveChild(panelWidget_)
    end
    panelWidget_ = nil
    scrollContent_ = nil
    saveIndicator_ = nil
    elementBtns_ = {}
    elementRow_ = nil
    tabBtns_ = {}
    currentTab_ = "material"

    -- 战斗解冻
    if resumeCallback_ then
        resumeCallback_()
    end

    local closeCb = onClose_
    editing_ = false
    currentScreen_ = nil
    parentWidget_ = nil
    onClose_ = nil
    selectedKey_ = nil
    pauseCallback_ = nil
    resumeCallback_ = nil
    saving_ = false
    snapshot_ = {}
    fontSnapshot_ = nil
    uiTargets_ = {}
    contextInfo_ = nil

    if closeCb then closeCb() end
end

--- 关闭材质编辑浮窗（不保存，恢复到打开时的状态）
function MaterialEditOverlay.Close()
    -- 恢复 UMC 快照：将所有编辑 key 的 OVERRIDES 还原到打开前的状态
    if snapshot_ then
        for key, saved in pairs(snapshot_) do
            if saved == false then
                UMC.overrideQuiet(key, nil)
            else
                UMC.overrideQuiet(key, saved)
            end
        end
        snapshot_ = {}
    end

    -- 恢复字体样式快照：将 DataOverride fontStyle 还原到打开前的状态
    if fontSnapshot_ then
        local fontOvs = DataOverride.GetOverrides("fontStyle")
        for rk, saved in pairs(fontSnapshot_) do
            if saved == false then
                fontOvs[rk] = nil
            else
                fontOvs[rk] = saved
            end
        end
        fontSnapshot_ = nil
    end

    doCloseCleanup()
end

--- 创建浮动"编辑"按钮（材质+UI布局统一入口，仅 GM 模式可见）
---@param screenName string
---@param parentWidget any
---@param opts? { onPause?: function, onResume?: function, bottom?: number, right?: number, getUITargets?: function, contextInfo?: table }
---@return table|nil
function MaterialEditOverlay.CreateEditButton(screenName, parentWidget, opts)
    local keys = MaterialEditOverlay.SCREEN_KEYS[screenName]
    if not keys or #keys == 0 then return nil end
    if not GM.IsGM() then return nil end

    opts = opts or {}

    local btn = UI.Button {
        text = "编辑",
        position = "absolute",
        right = opts.right or 8,
        bottom = opts.bottom or 42,
        height = 28, fontSize = 11,
        paddingHorizontal = 10,
        backgroundColor = { 100, 60, 40, 89 },
        textColor = { 255, 200, 150, 230 },
        borderWidth = 1, borderColor = { 160, 100, 60, 150 },
        borderRadius = 6,
        zIndex = 80,
        onClick = function()
            AudioManager.PlaySFX(AudioManager.SFX.UI_CLICK, 0.3)
            if MaterialEditOverlay.IsOpen() then
                MaterialEditOverlay.Close()
            else
                local uiTgts = opts.getUITargets and opts.getUITargets() or {}
                MaterialEditOverlay.Open(screenName, parentWidget, {
                    onPause = opts.onPause,
                    onResume = opts.onResume,
                    uiTargets = uiTgts,
                    contextInfo = opts.contextInfo,
                })
            end
        end,
    }
    return btn
end

return MaterialEditOverlay
