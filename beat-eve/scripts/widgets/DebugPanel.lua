-- ============================================================================
-- DebugPanel - GM 开发者数据编辑面板
-- 运行时修改游戏数据，实时预览，持久化，支持回滚/导出/导入
-- ============================================================================

local UI = require("urhox-libs/UI")
local DataOverride = require("core.DataOverride")
local AudioManager = require("core.AudioManager")
local Settings = require("core.Settings")

-- Tab 模块（按需加载）
local AudioTab = require("widgets.debug_tabs.AudioTab")
local LogTab = require("widgets.debug_tabs.LogTab")
local SkillsTab = require("widgets.debug_tabs.SkillsTab")
local InstrumentsTab = require("widgets.debug_tabs.InstrumentsTab")
local EnemiesTab = require("widgets.debug_tabs.EnemiesTab")
local MapTab = require("widgets.debug_tabs.MapTab")
local ShopTab = require("widgets.debug_tabs.ShopTab")
local EventsTab = require("widgets.debug_tabs.EventsTab")
local UILayoutTab = require("widgets.debug_tabs.UILayoutTab")
local UIStyleLabTab = require("widgets.debug_tabs.UIStyleLabTab")

local Shared = require("widgets.debug_tabs._Shared")
local C = Shared.C

local SFX = AudioManager.SFX

local DebugPanel = {}

-- ============================================================================
-- Tab 定义
-- ============================================================================
local TABS = {
    { id = "audio",       label = "音效" },
    { id = "skills",      label = "技艺" },
    { id = "instruments", label = "乐器" },
    { id = "enemies",     label = "敌人" },
    { id = "map",         label = "地图" },
    { id = "shop",        label = "商店" },
    { id = "events",      label = "事件" },
    { id = "uiLayout",    label = "UI" },
    { id = "styleLab",    label = "画风" },
    { id = "log",         label = "日志" },
}

-- Tab ID → Build 函数映射
local TAB_BUILDERS = {
    audio       = AudioTab.Build,
    skills      = SkillsTab.Build,
    instruments = InstrumentsTab.Build,
    enemies     = EnemiesTab.Build,
    map         = MapTab.Build,
    shop        = ShopTab.Build,
    events      = EventsTab.Build,
    uiLayout    = UILayoutTab.Build,
    styleLab    = UIStyleLabTab.Build,
    log         = LogTab.Build,
}

--- 构建占位 Tab（无内容）
local function BuildPlaceholderTab(tabId)
    return UI.Panel {
        width = "100%", flexGrow = 1,
        justifyContent = "center", alignItems = "center",
        children = {
            UI.Label {
                text = tabId .. " - 敬请期待",
                fontSize = 16, fontFamily = "sans", fontColor = C.dim,
            },
        },
    }
end

-- ============================================================================
-- 公共 API
-- ============================================================================

--- 创建 DebugPanel Modal
---@return Widget modal
function DebugPanel.Create()
    local currentTab = "audio"
    local tabContents = {}   -- { [tabId] = widget }
    local tabBtnWidgets = {} -- { [tabId] = widget }
    local contentArea = nil  -- Tab 内容容器

    -- 构建 tab 内容（首次创建时自动挂到 contentArea 并隐藏）
    local function GetTabContent(tabId)
        if tabContents[tabId] then return tabContents[tabId] end

        local builder = TAB_BUILDERS[tabId]
        local content = builder and builder() or BuildPlaceholderTab(tabId)

        tabContents[tabId] = content
        -- 挂到 contentArea 并默认隐藏，由 SwitchTab 控制显示
        if contentArea then
            contentArea:AddChild(content)
            YGNodeStyleSetDisplay(content.node, YGDisplayNone)
        end
        return content
    end

    -- 切换 Tab
    local function SwitchTab(tabId)
        if tabId == currentTab then return end
        AudioManager.PlaySFX(SFX.UI_CLICK, 0.3)

        -- 更新按钮样式
        if tabBtnWidgets[currentTab] then
            tabBtnWidgets[currentTab]:SetStyle({
                backgroundColor = C.tabNorm,
                textColor = C.dim,
                borderColor = C.border,
            })
        end
        if tabBtnWidgets[tabId] then
            tabBtnWidgets[tabId]:SetStyle({
                backgroundColor = C.tabSel,
                textColor = { 255, 255, 255, 255 },
                borderColor = C.accent,
            })
        end

        -- 隐藏旧内容，显示新内容
        if tabContents[currentTab] then
            YGNodeStyleSetDisplay(tabContents[currentTab].node, YGDisplayNone)
        end

        currentTab = tabId

        -- Log tab 每次切换都重建（显示最新日志）
        if tabId == "log" then
            tabContents["log"] = nil
        end

        local content = GetTabContent(tabId)
        YGNodeStyleSetDisplay(content.node, YGDisplayFlex)
    end

    -- Tab 按钮栏
    local tabButtons = {}
    for _, tab in ipairs(TABS) do
        local isSelected = (tab.id == currentTab)
        local btn = UI.Button {
            text = tab.label,
            flex = 1, height = 30, fontSize = 10, fontFamily = "sans",
            backgroundColor = isSelected and C.tabSel or C.tabNorm,
            textColor = isSelected and { 255, 255, 255, 255 } or C.dim,
            borderWidth = 1,
            borderColor = isSelected and C.accent or C.border,
            borderRadius = 6,
            transition = "backgroundColor 0.12s easeOut, borderColor 0.12s easeOut",
            onClick = function()
                SwitchTab(tab.id)
            end,
        }
        tabBtnWidgets[tab.id] = btn
        table.insert(tabButtons, btn)
    end

    -- 内容区域
    contentArea = UI.Panel {
        width = "100%",
        flexGrow = 1,
        flexShrink = 1,
        overflow = "hidden",
    }

    -- 初始化当前 tab
    local initContent = GetTabContent(currentTab)
    YGNodeStyleSetDisplay(initContent.node, YGDisplayFlex)

    -- 底部操作栏
    local overrideCountLabel = UI.Label {
        text = "覆盖: " .. DataOverride.GetOverrideCount(),
        fontSize = 11, fontFamily = "sans", fontColor = C.dim,
    }

    local saveStatusLabel = UI.Label {
        text = "已保存", fontSize = 11, fontFamily = "sans", fontColor = C.green,
    }

    -- 回滚按钮
    ---@type any
    local rollbackBtn
    rollbackBtn = UI.Button {
        text = "回滚", height = 28, fontSize = 10, fontFamily = "sans",
        paddingHorizontal = 10,
        backgroundColor = DataOverride.HasSnapshot() and { 50, 40, 90, 200 } or { 40, 35, 55, 100 },
        textColor = DataOverride.HasSnapshot() and { 180, 160, 255, 255 } or { 100, 90, 120, 120 },
        borderWidth = 1,
        borderColor = DataOverride.HasSnapshot() and { 120, 100, 200, 180 } or { 60, 50, 80, 80 },
        borderRadius = 6,
        onClick = function()
            if not DataOverride.HasSnapshot() then
                saveStatusLabel:SetStyle({ text = "无快照可回滚", fontColor = C.dim })
                return
            end
            AudioManager.PlaySFX(SFX.UI_CLICK, 0.5)
            DataOverride.Rollback()
            -- 重建当前 tab 以反映回滚后的数据
            if tabContents[currentTab] then
                YGNodeStyleSetDisplay(tabContents[currentTab].node, YGDisplayNone)
            end
            tabContents[currentTab] = nil
            local content = GetTabContent(currentTab)
            YGNodeStyleSetDisplay(content.node, YGDisplayFlex)
            overrideCountLabel:SetStyle({
                text = "覆盖: " .. DataOverride.GetOverrideCount(),
            })
            saveStatusLabel:SetStyle({ text = "已回滚", fontColor = { 180, 160, 255, 255 } })
            rollbackBtn:SetStyle({
                backgroundColor = DataOverride.HasSnapshot() and { 50, 40, 90, 200 } or { 40, 35, 55, 100 },
                textColor = DataOverride.HasSnapshot() and { 180, 160, 255, 255 } or { 100, 90, 120, 120 },
                borderColor = DataOverride.HasSnapshot() and { 120, 100, 200, 180 } or { 60, 50, 80, 80 },
            })
        end,
    }

    -- 保存按钮
    local saveBtn = UI.Button {
        text = "保存", height = 28, fontSize = 10, fontFamily = "sans",
        paddingHorizontal = 10,
        backgroundColor = { 30, 70, 50, 200 },
        textColor = C.green,
        borderWidth = 1, borderColor = { 60, 140, 80, 180 }, borderRadius = 6,
        onClick = function()
            if not DataOverride.IsDirty() then
                saveStatusLabel:SetStyle({ text = "无修改", fontColor = C.dim })
                return
            end
            AudioManager.PlaySFX(SFX.UI_CLICK, 0.4)
            DataOverride.SaveNow()
            saveStatusLabel:SetStyle({ text = "已保存", fontColor = C.green })
        end,
    }

    -- 放弃修改按钮
    local discardBtn = UI.Button {
        text = "放弃", height = 28, fontSize = 10, fontFamily = "sans",
        paddingHorizontal = 10,
        backgroundColor = { 70, 40, 40, 180 },
        textColor = { 255, 150, 130, 255 },
        borderWidth = 1, borderColor = { 140, 70, 60, 150 }, borderRadius = 6,
        onClick = function()
            if not DataOverride.IsDirty() then
                saveStatusLabel:SetStyle({ text = "无修改可放弃", fontColor = C.dim })
                return
            end
            AudioManager.PlaySFX(SFX.UI_CLICK, 0.5)
            DataOverride.DiscardChanges(function(ok)
                if ok then
                    if tabContents[currentTab] then
                        YGNodeStyleSetDisplay(tabContents[currentTab].node, YGDisplayNone)
                    end
                    tabContents[currentTab] = nil
                    local content = GetTabContent(currentTab)
                    YGNodeStyleSetDisplay(content.node, YGDisplayFlex)
                    overrideCountLabel:SetStyle({ text = "覆盖: " .. DataOverride.GetOverrideCount() })
                    saveStatusLabel:SetStyle({ text = "已恢复", fontColor = C.green })
                    DataOverride.SetManualSaveMode(true)
                end
            end)
        end,
    }

    ---@type Widget
    local modal  -- forward declaration for use in onClick callbacks

    local bottomBar = UI.Panel {
        flexDirection = "row", gap = 6, alignItems = "center",
        flexWrap = "wrap",
        width = "100%", paddingHorizontal = 8, paddingVertical = 6,
        flexShrink = 0,
        children = {
            saveBtn,
            discardBtn,
            rollbackBtn,
            UI.Button {
                text = "重置本页", height = 28, fontSize = 10, fontFamily = "sans",
                paddingHorizontal = 10,
                backgroundColor = { 80, 50, 30, 180 },
                textColor = C.orange,
                borderWidth = 1, borderColor = { 150, 100, 40, 150 }, borderRadius = 6,
                onClick = function()
                    local ovs = DataOverride.GetOverrides(currentTab)
                    if not ovs or not next(ovs) then
                        saveStatusLabel:SetStyle({ text = "本页无覆盖", fontColor = C.dim })
                        return
                    end
                    AudioManager.PlaySFX(SFX.UI_CLICK, 0.5)
                    DataOverride.Reset(currentTab)
                    if tabContents[currentTab] then
                        YGNodeStyleSetDisplay(tabContents[currentTab].node, YGDisplayNone)
                    end
                    tabContents[currentTab] = nil
                    local content = GetTabContent(currentTab)
                    YGNodeStyleSetDisplay(content.node, YGDisplayFlex)
                    overrideCountLabel:SetStyle({
                        text = "覆盖: " .. DataOverride.GetOverrideCount(),
                    })
                    saveStatusLabel:SetStyle({ text = "已重置本页", fontColor = C.orange })
                end,
            },
            UI.Button {
                text = "全部重置", height = 28, fontSize = 10, fontFamily = "sans",
                paddingHorizontal = 10,
                backgroundColor = { 80, 30, 30, 180 },
                textColor = C.red,
                borderWidth = 1, borderColor = { 150, 60, 60, 150 }, borderRadius = 6,
                onClick = function()
                    if DataOverride.GetOverrideCount() == 0 then
                        saveStatusLabel:SetStyle({ text = "无覆盖可重置", fontColor = C.dim })
                        return
                    end
                    AudioManager.PlaySFX(SFX.UI_CLICK, 0.5)
                    DataOverride.ResetAll()
                    for tabId, widget in pairs(tabContents) do
                        YGNodeStyleSetDisplay(widget.node, YGDisplayNone)
                    end
                    tabContents = {}
                    local content = GetTabContent(currentTab)
                    YGNodeStyleSetDisplay(content.node, YGDisplayFlex)
                    overrideCountLabel:SetStyle({
                        text = "覆盖: " .. DataOverride.GetOverrideCount(),
                    })
                    AudioManager.SetMasterVolume(0.8)
                    AudioManager.SetMusicVolume(0.7)
                    AudioManager.SetSFXVolume(1.0)
                    saveStatusLabel:SetStyle({ text = "已全部重置", fontColor = C.red })
                end,
            },
            UI.Button {
                text = "复制摘要", height = 28, fontSize = 10, fontFamily = "sans",
                paddingHorizontal = 10,
                backgroundColor = { 30, 60, 80, 180 },
                textColor = { 100, 180, 255, 255 },
                borderWidth = 1, borderColor = { 60, 120, 180, 150 }, borderRadius = 6,
                onClick = function()
                    if DataOverride.GetOverrideCount() == 0 then
                        saveStatusLabel:SetStyle({ text = "无覆盖可复制", fontColor = C.dim })
                        return
                    end
                    AudioManager.PlaySFX(SFX.UI_CLICK, 0.4)
                    local summary = DataOverride.GetReadableSummary()
                    print("[DebugPanel] 覆盖摘要:")
                    print(summary)

                    -- 弹出可选文本面板
                    local summaryLines = {}
                    for line in (summary .. "\n"):gmatch("([^\n]*)\n") do
                        table.insert(summaryLines, line)
                    end
                    local lineWidgets = {}
                    for _, line in ipairs(summaryLines) do
                        if line == "" then
                            table.insert(lineWidgets, UI.Panel { width = "100%", height = 6 })
                        else
                            local isHeader = line:match("^[=-]")
                            table.insert(lineWidgets, UI.Label {
                                text = line,
                                fontSize = isHeader and 12 or 10, fontFamily = "sans",
                                fontColor = isHeader and C.gold or C.text,
                                fontWeight = isHeader and "bold" or nil,
                                width = "100%",
                            })
                        end
                    end

                    ---@type TextField
                    local copyField = nil
                    local summaryModal
                    summaryModal = UI.Modal {
                        title = "覆盖摘要 (长按文本框可复制)",
                        size = Settings.ModalSize("fullscreen"),
                        onClose = function()
                            copyField = nil
                        end,
                        children = {
                            UI.Label {
                                text = "以下文本框已全选，长按可复制全文：",
                                fontSize = 10, fontFamily = "sans", fontColor = C.accent,
                                width = "100%", textAlign = "center",
                                paddingHorizontal = 8, paddingTop = 4,
                            },
                            (function()
                                copyField = UI.TextField {
                                    value = summary,
                                    fontSize = 9,
                                    width = "100%",
                                    height = 32,
                                    backgroundColor = { 20, 15, 40, 255 },
                                    textColor = { 180, 220, 255, 255 },
                                    borderWidth = 1,
                                    borderColor = { 80, 120, 200, 200 },
                                    borderRadius = 4,
                                    marginHorizontal = 8,
                                    marginTop = 4,
                                }
                                return copyField
                            end)(),
                            UI.Panel {
                                width = "100%", height = 1,
                                backgroundColor = { 80, 70, 100, 150 },
                                marginTop = 4,
                            },
                            UI.ScrollView {
                                width = "100%",
                                flexGrow = 1, flexShrink = 1,
                                paddingHorizontal = 8, paddingVertical = 6,
                                gap = 2,
                                children = lineWidgets,
                            },
                        },
                    }
                    if modal and modal.parent then
                        modal.parent:AddChild(summaryModal)
                    end
                    summaryModal:Open()
                    if copyField then
                        copyField:SelectAll()
                    end
                end,
            },
            UI.Button {
                text = "同步到项目", height = 28, fontSize = 10, fontFamily = "sans",
                paddingHorizontal = 10,
                backgroundColor = { 30, 80, 50, 180 },
                textColor = { 100, 255, 160, 255 },
                borderWidth = 1, borderColor = { 60, 180, 100, 150 }, borderRadius = 6,
                onClick = function()
                    if DataOverride.GetOverrideCount() == 0 then
                        saveStatusLabel:SetStyle({ text = "无覆盖可同步", fontColor = C.dim })
                        return
                    end
                    AudioManager.PlaySFX(SFX.UI_CLICK, 0.5)
                    DataOverride.RequestBake()
                    saveStatusLabel:SetStyle({ text = "已输出到日志", fontColor = { 100, 255, 160, 255 } })
                end,
            },
            UI.Button {
                text = "清除云端", height = 28, fontSize = 10, fontFamily = "sans",
                paddingHorizontal = 10,
                backgroundColor = { 80, 50, 20, 180 },
                textColor = C.orange,
                borderWidth = 1, borderColor = { 150, 100, 40, 150 }, borderRadius = 6,
                onClick = function()
                    AudioManager.PlaySFX(SFX.UI_CLICK, 0.5)
                    DataOverride.ClearCloudAndReloadBaked()
                    for tabId, widget in pairs(tabContents) do
                        YGNodeStyleSetDisplay(widget.node, YGDisplayNone)
                    end
                    tabContents = {}
                    local content = GetTabContent(currentTab)
                    YGNodeStyleSetDisplay(content.node, YGDisplayFlex)
                    overrideCountLabel:SetStyle({
                        text = "覆盖: " .. DataOverride.GetOverrideCount(),
                    })
                    saveStatusLabel:SetStyle({
                        text = "云端已清除，仅保留baked值",
                        fontColor = C.orange,
                    })
                end,
            },
            overrideCountLabel,
            saveStatusLabel,
        },
    }

    -- 监听保存状态
    local origScheduleSave = DataOverride._ScheduleSave
    local origDoSave = DataOverride._DoSave
    DataOverride._ScheduleSave = function()
        origScheduleSave()
        if DataOverride.IsManualSaveMode() then
            saveStatusLabel:SetStyle({ text = "未保存*", fontColor = C.orange })
        else
            saveStatusLabel:SetStyle({ text = "保存中...", fontColor = C.orange })
        end
        overrideCountLabel:SetStyle({ text = "覆盖: " .. DataOverride.GetOverrideCount() })
    end
    DataOverride._DoSave = function()
        origDoSave()
        saveStatusLabel:SetStyle({ text = "已保存", fontColor = C.green })
    end

    -- 组装 Modal
    modal = UI.Modal {
        title = "开发者面板",
        size = Settings.ModalSize("fullscreen"),
        onOpen = function()
            AudioManager.PauseBGMOnly()
            DataOverride.SetManualSaveMode(true)
        end,
        onClose = function()
            AudioManager.ResumeBGMOnly()
            if DataOverride.IsDirty() then
                DataOverride.SaveNow()
            end
            DataOverride.SetManualSaveMode(false)
            DataOverride._ScheduleSave = origScheduleSave
            DataOverride._DoSave = origDoSave
        end,
        children = {
            -- Tab 栏
            UI.Panel {
                flexDirection = "row", gap = 3, width = "100%",
                paddingHorizontal = 6, paddingVertical = 4,
                children = tabButtons,
            },
            -- 分割线
            UI.Panel {
                width = "100%", height = 1,
                backgroundColor = { 80, 70, 100, 150 },
            },
            -- 内容区
            contentArea,
            -- 分割线
            UI.Panel {
                width = "100%", height = 1,
                backgroundColor = { 80, 70, 100, 150 },
            },
            -- 底部操作栏
            bottomBar,
        },
    }

    return modal
end

return DebugPanel

