-- ============================================================================
-- PauseMenu - 通用暂停菜单（所有场景共用）
-- 提供音量控制 + UI/文字缩放 + 继续/返回标题
-- ============================================================================

local UI = require("urhox-libs/UI")
local AudioManager = require("core.AudioManager")
local ScreenManager = require("core.ScreenManager")
local Settings = require("core.Settings")
local SeedManager = require("core.SeedManager")
local SaveManager = require("core.SaveManager")
local CareerManager = require("core.CareerManager")
local GameRun = require("core.GameRun")

local ModalGlow = require("ui.ModalGlow")
local PerfMonitor = require("widgets.PerfMonitor")
local GT = require("core.GameTheme")
local DMPanel = require("widgets.DMPanel")
local MaterialEditOverlay = require("widgets.MaterialEditOverlay")
local DM = require("core.DrawingMachine")
local UMC = require("core.UIMaterialConfig")
local FSC = require("core.FontStyleConfig")
local SFX = AudioManager.SFX

FSC.RegisterBatch({
    ["pause.title"]   = { "display", 18 },
    ["pause.section"] = { "display", 16 },
    ["pause.label"]   = { "sans", 13 },
    ["pause.value"]   = { "impact", 12 },
    ["pause.btn"]     = { "sans", 12 },
    ["pause.hint"]    = { "sans", 11 },
    ["pause.seed"]    = { "sans", 11 },
})

local PauseMenu = {}

--- 收集当前 run 的统计信息用于生涯记录
local function CollectRunDetails()
    local skills = GameRun.Get("skills") or {}
    local relics = GameRun.Get("relics") or {}
    local skillCount = 0
    for _ in pairs(skills) do skillCount = skillCount + 1 end
    local relicCount = 0
    for _ in pairs(relics) do relicCount = relicCount + 1 end
    local completedNodes = GameRun.Get("completedNodes") or {}
    local defeated = 0
    for _ in pairs(completedNodes) do defeated = defeated + 1 end
    return {
        layer = GameRun.Get("currentLayer") or 0,
        seed = SeedManager.GetSeed(),
        enemiesDefeated = defeated,
        skills = skillCount,
        relics = relicCount,
    }
end

local COLORS = GT.screenColors("pause")
local hintColor = COLORS.hint

--- 音量调节行
local function MakeVolumeRow(label, initVal, onChangeFunc)
    local pct = math.floor(initVal * 100 + 0.5)
    local valLabel = UI.Label {
        text = pct .. "%", fontSize = FSC.Get("pause.value").size, fontFamily = FSC.Get("pause.value").face, fontColor = COLORS.textPrimary,
        width = 46, textAlign = "right",
    }
    return UI.Panel {
        flexDirection = "row", alignItems = "center", gap = 8, width = "100%",
        children = {
            UI.Label { text = label, fontSize = FSC.Get("pause.label").size, fontFamily = FSC.Get("pause.label").face, fontColor = COLORS.accent, width = 50 },
            UI.Slider {
                flex = 1, height = 24,
                min = 0, max = 100, value = pct,
                onChange = function(self, v)
                    local nv = v / 100
                    onChangeFunc(nv)
                    if valLabel and valLabel.SetStyle then
                        valLabel:SetStyle({ text = math.floor(v + 0.5) .. "%" })
                    end
                end,
            },
            valLabel,
        },
    }
end

--- 创建暂停按钮（放置在屏幕角落）
---@param onPause function 点击暂停时的回调
---@return Widget button
function PauseMenu.CreatePauseButton(onPause)
    local sm = Settings.GetSafeMargin()
    local isMobile = Settings.IsSmallScreen()
    return UI.Button {
        text = "||",
        position = "absolute",
        top = 6 + sm, right = isMobile and "20%" or (8 + sm),
        width = isMobile and 44 or 36, height = isMobile and 44 or 36,
        fontSize = isMobile and 18 or 16,
        fontWeight = "bold",
        backgroundColor = GT.btnBg,
        textColor = GT.btnText,
        borderWidth = 1,
        borderColor = GT.border,
        borderRadius = 18,
        zIndex = 30,
        onClick = function()
            AudioManager.PlaySFX(SFX.UI_CLICK, 0.5)
            if onPause then onPause() end
        end,
    }
end

--- 创建百分比滑块行
---@param label string 标签文字
---@param initPct number 初始百分比值 (如 100)
---@param min number 最小值
---@param max number 最大值
---@param onChange function(number) 值改变回调 (传入 0~1 范围值)
local function MakePercentRow(label, initPct, min, max, onChange)
    local valLabel = UI.Label {
        text = initPct .. "%", fontSize = FSC.Get("pause.value").size, fontFamily = FSC.Get("pause.value").face, fontColor = COLORS.textPrimary,
        width = 46, textAlign = "right",
    }
    return UI.Panel {
        flexDirection = "row", alignItems = "center", gap = 8, width = "100%",
        children = {
            UI.Label { text = label, fontSize = FSC.Get("pause.label").size, fontFamily = FSC.Get("pause.label").face, fontColor = COLORS.accent, width = 70 },
            UI.Slider {
                flex = 1, height = 24,
                min = min, max = max, value = initPct,
                onChange = function(self, v)
                    local nv = v / 100
                    onChange(nv)
                    if valLabel and valLabel.SetStyle then
                        valLabel:SetStyle({ text = math.floor(v + 0.5) .. "%" })
                    end
                end,
            },
            valLabel,
        },
    }
end

--- 获取按键显示名称
---@param keyCode number
---@return string
local function GetKeyDisplayName(keyCode)
    if keyCode == KEY_SPACE then return T("pause.key_space")
    elseif keyCode == KEY_SEMICOLON then return ";"
    elseif keyCode == KEY_RETURN then return T("pause.key_enter")
    elseif keyCode == KEY_TAB then return "Tab"
    elseif keyCode == KEY_SHIFT then return "Shift"
    elseif keyCode == KEY_CTRL then return "Ctrl"
    elseif keyCode == KEY_ALT then return "Alt"
    else
        local name = input:GetKeyName(keyCode)
        if name and #name > 0 then return name:upper() end
        return "?" .. keyCode
    end
end

--- 当前正在监听按键的行（全局唯一，防止多行同时监听）
local activeListeningRow_ = nil

--- 创建键位绑定行（PC端设置，两步确认模式）
---@param actionName string 操作显示名
---@param actionKey string 操作键名 (Settings中的key)
---@param bindings table 当前键位表（工作副本）
---@param pendingBindings table 待确认键位表（工作副本）
local function MakeKeyBindRow(actionName, actionKey, bindings, pendingBindings)
    local keyBtn
    local listening = false

    local function GetDisplayText()
        local pending = pendingBindings[actionKey]
        if pending and pending ~= bindings[actionKey] then
            return GetKeyDisplayName(pending) .. " *"
        end
        return "[" .. GetKeyDisplayName(pendingBindings[actionKey] or bindings[actionKey]) .. "]"
    end

    keyBtn = UI.Button {
        text = GetDisplayText(),
        width = 90, height = 30, fontSize = FSC.Get("pause.btn").size, fontFamily = FSC.Get("pause.btn").face,
        backgroundColor = COLORS.sectionBg,
        textColor = COLORS.textPrimary,
        borderRadius = 6, borderWidth = 1,
        borderColor = GT.border,
        onClick = function()
            if listening then return end
            -- 取消其他正在监听的行
            if activeListeningRow_ and activeListeningRow_ ~= keyBtn then
                activeListeningRow_ = nil
                UnsubscribeFromEvent("KeyDown")
            end
            listening = true
            activeListeningRow_ = keyBtn
            keyBtn:SetStyle({ text = T("pause.key_listening"), borderColor = GT.gold })
            SubscribeToEvent("KeyDown", function(_, evtData)
                local newKey = evtData:GetInt("Key")
                UnsubscribeFromEvent("KeyDown")
                listening = false
                activeListeningRow_ = nil
                if newKey == KEY_ESCAPE then
                    -- 取消
                    keyBtn:SetStyle({
                        text = GetDisplayText(),
                        borderColor = GT.border,
                    })
                else
                    -- 记录到待确认表，不立即保存
                    pendingBindings[actionKey] = newKey
                    keyBtn:SetStyle({
                        text = GetKeyDisplayName(newKey) .. " *",
                        borderColor = GT.goldDim,
                    })
                end
            end)
        end,
    }

    -- 暴露刷新方法供确认/重置后刷新显示
    keyBtn.refreshDisplay_ = function()
        keyBtn:SetStyle({
            text = GetDisplayText(),
            borderColor = GT.border,
        })
    end

    return UI.Panel {
        flexDirection = "row", alignItems = "center", gap = 8, width = "100%",
        children = {
            UI.Label { text = actionName, fontSize = FSC.Get("pause.label").size, fontFamily = FSC.Get("pause.label").face, fontColor = COLORS.accent, width = 50 },
            keyBtn,
        },
    }, keyBtn
end

-- ============================================================================
-- 共享设置面板（音量/显示/操作），供 PauseMenu、BattlePauseModal、TitleScreen 复用
-- ============================================================================

local PANEL_STYLE = {
    width = "100%", gap = 8, paddingVertical = 10, paddingHorizontal = 12,
    backgroundColor = GT.modalBg, borderRadius = 12,
    borderWidth = 1, borderColor = GT.borderFaint,
}

--- 创建面板的辅助函数（合并 PANEL_STYLE + children + DMPanel 背景）
local function SettingsPanel(children)
    local panelChildren = {
        DMPanel {
            configKey = "pause.settingsPanel",
            position = "absolute", left = 0, top = 0,
            width = "100%", height = "100%",
            pointerEvents = "none",
        },
    }
    for _, c in ipairs(children) do
        table.insert(panelChildren, c)
    end
    return UI.Panel {
        width = PANEL_STYLE.width, gap = PANEL_STYLE.gap,
        paddingVertical = PANEL_STYLE.paddingVertical, paddingHorizontal = PANEL_STYLE.paddingHorizontal,
        backgroundColor = { 0, 0, 0, 0 }, borderRadius = PANEL_STYLE.borderRadius,
        borderWidth = PANEL_STYLE.borderWidth, borderColor = PANEL_STYLE.borderColor,
        overflow = "hidden",
        children = panelChildren,
    }
end

--- 创建音量设置面板
---@return Widget panel
function PauseMenu.CreateVolumePanel()
    local vols = AudioManager.GetVolumes()
    return SettingsPanel {
        UI.Label { text = T("pause.volume"), fontSize = FSC.Get("pause.section").size, fontFamily = FSC.Get("pause.section").face, fontColor = GT.gold, fontWeight = "bold", marginBottom = 4 },
        MakeVolumeRow(T("pause.vol_master"), vols.master, AudioManager.SetMasterVolume),
        MakeVolumeRow(T("pause.vol_music"),   vols.music,  AudioManager.SetMusicVolume),
        MakeVolumeRow(T("pause.vol_sfx"),   vols.sfx,    AudioManager.SetSFXVolume),
    }
end

--- 创建显示设置面板（UI缩放 + 性能监控）
---@return Widget panel
function PauseMenu.CreateDisplayPanel()
    local curScale = Settings.GetUIScale()
    local scaleRow = MakePercentRow(T("pause.ui_scale"), math.floor(curScale * 100 + 0.5), 100, 200,
        function(nv) Settings.SetUIScale(nv); Settings.ApplyScale() end)

    return SettingsPanel {
        UI.Label { text = T("pause.display"), fontSize = FSC.Get("pause.section").size, fontFamily = FSC.Get("pause.section").face, fontColor = GT.gold, fontWeight = "bold", marginBottom = 4 },
        scaleRow,
        -- 性能监控开关
        UI.Panel {
            flexDirection = "row", alignItems = "center", justifyContent = "space-between",
            width = "100%", marginTop = 4,
            children = {
                UI.Label { text = T("pause.perf_monitor"), fontSize = FSC.Get("pause.label").size, fontFamily = FSC.Get("pause.label").face, fontColor = COLORS.accent },
                UI.Toggle {
                    value = PerfMonitor.IsHUDVisible(),
                    onChange = function(self, v)
                        PerfMonitor.SetHUDVisible(v)
                    end,
                },
            },
        },
        UI.Label { text = T("pause.perf_hint"), fontSize = FSC.Get("pause.hint").size, fontFamily = FSC.Get("pause.hint").face, fontColor = hintColor },
        UI.Label { text = T("pause.scale_hint"), fontSize = FSC.Get("pause.hint").size, fontFamily = FSC.Get("pause.hint").face, fontColor = hintColor },
    }
end

--- 创建手机端操作设置面板（交换左右手 + 按钮大小）
--- 非手机端返回 nil
---@return Widget|nil panel
function PauseMenu.CreateMobileControlPanel()
    if not Settings.IsSmallScreen() then return nil end

    return SettingsPanel {
        UI.Label { text = T("pause.controls"), fontSize = FSC.Get("pause.section").size, fontFamily = FSC.Get("pause.section").face, fontColor = GT.gold, fontWeight = "bold", marginBottom = 4 },
        UI.Panel {
            flexDirection = "row", alignItems = "center", justifyContent = "space-between",
            width = "100%",
            children = {
                UI.Label { text = T("pause.swap_hands"), fontSize = FSC.Get("pause.label").size, fontFamily = FSC.Get("pause.label").face, fontColor = GT.accent },
                UI.Toggle {
                    value = Settings.GetSwapHands(),
                    onChange = function(self, v) Settings.SetSwapHands(v) end,
                },
            },
        },
        UI.Label { text = T("pause.swap_hint"), fontSize = FSC.Get("pause.hint").size, fontFamily = FSC.Get("pause.hint").face, fontColor = hintColor },
        MakePercentRow(T("pause.rhythm_size"),
            math.floor(Settings.GetRhythmBtnScale() * 100 + 0.5), 50, 150,
            function(nv) Settings.SetRhythmBtnScale(nv) end),
        MakePercentRow(T("pause.skill_size"),
            math.floor(Settings.GetSkillBtnScale() * 100 + 0.5), 50, 150,
            function(nv) Settings.SetSkillBtnScale(nv) end),
        UI.Label { text = T("pause.battle_hint"), fontSize = FSC.Get("pause.hint").size, fontFamily = FSC.Get("pause.hint").face, fontColor = hintColor },
    }
end

--- 创建键位设置面板（可复用，供所有屏幕调用）
---@return Widget panel
function PauseMenu.CreateKeyBindPanel()
    local isMobile = Settings.IsSmallScreen()
    if isMobile then return nil end

    local bindings = Settings.GetKeyBindings()
    -- 工作副本：待确认的键位
    local pendingBindings = {}
    for k, v in pairs(bindings) do pendingBindings[k] = v end

    local keyBtnRefs = {}
    local rows = {}

    local actionNames = {
        { T("pause.action_rhythm"), "rhythm" },
        { T("pause.action_charge"), "charge" },
        { T("pause.action_defend"), "defend" },
        { T("pause.action_attack_small"), "attackSmall" },
        { T("pause.action_attack_big"), "attackBig" },
    }

    for _, pair in ipairs(actionNames) do
        local row, btn = MakeKeyBindRow(pair[1], pair[2], bindings, pendingBindings)
        table.insert(rows, row)
        keyBtnRefs[pair[2]] = btn
    end

    local function RefreshAll()
        for _, pair in ipairs(actionNames) do
            local btn = keyBtnRefs[pair[2]]
            if btn and btn.refreshDisplay_ then btn.refreshDisplay_() end
        end
    end

    local keyBindChildren = {
        UI.Panel {
            flexDirection = "row", alignItems = "center", gap = 5, marginBottom = 4,
            children = {
                UI.Label { text = T("pause.controls"), fontSize = FSC.Get("pause.section").size, fontFamily = FSC.Get("pause.section").face, fontColor = GT.gold, fontWeight = "bold" },
            },
        },
        UI.Label { text = T("pause.keybind_hint"), fontSize = FSC.Get("pause.hint").size, fontFamily = FSC.Get("pause.hint").face, fontColor = hintColor, marginBottom = 2 },
    }
    for _, row in ipairs(rows) do
        table.insert(keyBindChildren, row)
    end

    -- 确认保存按钮
    table.insert(keyBindChildren, UI.Panel {
        flexDirection = "row", gap = 8, marginTop = 4, alignItems = "center",
        children = {
            UI.Button {
                text = T("pause.confirm_save"), width = 100, height = 30, fontSize = FSC.Get("pause.btn").size, fontFamily = FSC.Get("pause.btn").face,
                backgroundColor = COLORS.confirmBtnBg, borderRadius = 6,
                textColor = GT.textPrimary,
                onClick = function()
                    -- 将 pending 写入 Settings
                    for _, pair in ipairs(actionNames) do
                        local actionKey = pair[2]
                        if pendingBindings[actionKey] and pendingBindings[actionKey] ~= bindings[actionKey] then
                            Settings.SetKeyBinding(actionKey, pendingBindings[actionKey])
                            bindings[actionKey] = pendingBindings[actionKey]
                        end
                    end
                    RefreshAll()
                    AudioManager.PlaySFX(SFX.UI_CLICK, 0.5)
                end,
            },
            UI.Button {
                text = T("pause.reset_default"), width = 100, height = 30, fontSize = FSC.Get("pause.btn").size, fontFamily = FSC.Get("pause.btn").face,
                backgroundColor = COLORS.cancelBtnBg, borderRadius = 6,
                textColor = GT.textSecondary,
                onClick = function()
                    Settings.ResetKeyBindings()
                    local defaults = Settings.GetKeyBindings()
                    for k, v in pairs(defaults) do
                        bindings[k] = v
                        pendingBindings[k] = v
                    end
                    RefreshAll()
                end,
            },
        },
    })

    local kbPanelChildren = {
        DMPanel {
            configKey = "pause.keybindPanel",
            position = "absolute", left = 0, top = 0,
            width = "100%", height = "100%",
            pointerEvents = "none",
        },
    }
    for _, c in ipairs(keyBindChildren) do
        table.insert(kbPanelChildren, c)
    end
    return UI.Panel {
        width = "100%", gap = 8, paddingVertical = 10, paddingHorizontal = 12,
        backgroundColor = { 0, 0, 0, 0 }, borderRadius = 12,
        borderWidth = 1, borderColor = COLORS.kbPanelBorder, boxShadow = nil,
        overflow = "hidden",
        children = kbPanelChildren,
    }
end

-- ============================================================================
-- ApplyDMBackground: 将 DM 背景覆写应用到任意 Modal
-- 读取 UMC "pause.modalContent" 配置，替换 Modal 默认的 surface 背景
-- 同时隐藏 ModalGlow 常态边框（DM 背景图自带边框）
-- ============================================================================

-- 尺寸预设（与 Modal 内部保持一致）
local SIZE_PRESETS_MODAL = {
    sm = { width = 320, maxHeight = 400 },
    md = { width = 480, maxHeight = 600 },
    lg = { width = 640, maxHeight = 720 },
    xl = { width = 800, maxHeight = 800 },
    fullscreen = { width = "90%", maxHeight = "90%" },
}

--- 为 Modal 应用 DM 背景 + 隐藏 ModalGlow 常态边框
---@param modal Widget Modal 控件（已创建，尚未 attach ModalGlow）
---@param opts? table { configKey?: string, onPostRender?: fun(nvg, x, y, w, h, alpha) }
---   configKey: UMC 配置 key（默认 "pause.modalContent"）
---   onPostRender: DM 背景绘制后、Border 绘制前的叠加回调
---   bgColor: 九宫格底色（可选），在 DM 前填充同色底以遮住边缘滤波黑线
function PauseMenu.ApplyDMBackground(modal, opts)
    if not modal then return end
    opts = opts or {}
    local configKey = opts.configKey or "pause.modalContent"
    local onPostRender = opts.onPostRender
    local bgColor = opts.bgColor

    local Theme = require("urhox-libs/UI/Core/Theme")
    local origRenderModalContent = modal.RenderModalContent

    -- DM 配置缓存
    local dmCfgVersion_ = UMC.version()
    local dmResolved_ = nil
    local dmAlpha_ = 255
    local dmCornerRadius_ = 12
    local dmCatalogKey_ = nil

    local function refreshDMConfig()
        local cfg = UMC.get(configKey)
        if not cfg then
            dmResolved_ = nil
            dmCatalogKey_ = nil
            return
        end
        dmAlpha_ = cfg.dmAlpha or 255
        dmCornerRadius_ = cfg.cornerRadius or 12
        dmCatalogKey_ = cfg.catalogKey or nil
        if cfg.catalogKey then
            dmResolved_ = {}
        elseif cfg.preset then
            dmResolved_ = DM.PRESETS[cfg.preset]
        elseif cfg.dmParams then
            dmResolved_ = cfg.dmParams
        else
            dmResolved_ = nil
        end
    end
    refreshDMConfig()

    modal.RenderModalContent = function(self, nvg)
        local curVer = UMC.version()
        if curVer ~= dmCfgVersion_ then
            dmCfgVersion_ = curVer
            refreshDMConfig()
        end

        if not dmResolved_ then
            origRenderModalContent(self, nvg)
            return
        end

        local screenWidth = UI.GetWidth() or 800
        local screenHeight = UI.GetHeight() or 600
        local borderRadius = self.borderRadius_
        local title = self.title_
        local showCloseButton = self.showCloseButton_

        local headerHeight = 56
        local footerHeight = 64
        local contentPadding = 16

        local sizePreset = SIZE_PRESETS_MODAL[self.size_] or SIZE_PRESETS_MODAL.md
        local modalWidth = sizePreset.width
        local modalMaxHeight = sizePreset.maxHeight

        if type(modalWidth) == "string" and modalWidth:match("%%$") then
            local percent = tonumber(modalWidth:match("(%d+)")) / 100
            modalWidth = screenWidth * percent
        end
        if type(modalMaxHeight) == "string" and modalMaxHeight:match("%%$") then
            local percent = tonumber(modalMaxHeight:match("(%d+)")) / 100
            modalMaxHeight = screenHeight * percent
        end

        local alpha = self.animProgress_
        local animScale = 0.9 + 0.1 * self.animProgress_

        -- Overlay backdrop
        local overlayAlpha = math.floor(alpha * 180)
        nvgBeginPath(nvg)
        nvgRect(nvg, 0, 0, screenWidth, screenHeight)
        nvgFillColor(nvg, nvgRGBA(0, 0, 0, overlayAlpha))
        nvgFill(nvg)

        local contentAreaWidth = modalWidth - contentPadding * 2

        local modalHeight = self:CalculateContentHeight(contentAreaWidth)
            + (title and headerHeight or 0)
            + (self.footerWidget_ and footerHeight or 0)
        modalHeight = math.min(modalHeight, modalMaxHeight)

        local modalX = (screenWidth - modalWidth * animScale) / 2
        local modalY = (screenHeight - modalHeight * animScale) / 2

        nvgSave(nvg)
        nvgTranslate(nvg, screenWidth / 2, screenHeight / 2)
        nvgScale(nvg, animScale, animScale)
        nvgTranslate(nvg, -screenWidth / 2, -screenHeight / 2)

        -- Shadow
        nvgBeginPath(nvg)
        nvgRoundedRect(nvg, modalX - 4, modalY - 2, modalWidth + 8, modalHeight + 12, borderRadius + 4)
        nvgFillColor(nvg, nvgRGBA(0, 0, 0, math.floor(60 * alpha)))
        nvgFill(nvg)

        -- 九宫格底色（遮住边缘滤波黑线）
        if bgColor then
            nvgBeginPath(nvg)
            nvgRoundedRect(nvg, modalX, modalY, modalWidth, modalHeight, dmCornerRadius_ or borderRadius)
            nvgFillColor(nvg, nvgRGBA(bgColor[1], bgColor[2], bgColor[3], math.floor((bgColor[4] or 255) * alpha)))
            nvgFill(nvg)
        end

        -- DM 背景（scissor 向外扩展，给花纹边框留空间）
        local borderTexMargin = 0
        if dmResolved_ and dmResolved_.tpBorderTexEnable then
            local rawScale = dmResolved_.tpBorderTexScale
            if rawScale == nil or rawScale == 0 then rawScale = 100 end
            local borderOffset = dmResolved_.tpBorderTexOffset or 0
            borderTexMargin = math.ceil(24 * rawScale / 100) + math.abs(borderOffset) + 4
        end
        nvgSave(nvg)
        nvgIntersectScissor(nvg,
            modalX - borderTexMargin, modalY - borderTexMargin,
            modalWidth + borderTexMargin * 2, modalHeight + borderTexMargin * 2)
        local needAlpha = dmAlpha_ < 255 or alpha < 1
        if needAlpha then
            nvgGlobalAlpha(nvg, (dmAlpha_ / 255.0) * alpha)
        end
        if dmCatalogKey_ then
            DM.RenderCatalogPanel(nvg, modalX, modalY, modalWidth, modalHeight, dmCatalogKey_, {
                cornerRadius = dmCornerRadius_ or 0,
            })
        else
            local dmParams = dmResolved_
            if dmCornerRadius_ then
                local merged = {}
                for k, v in pairs(dmParams) do merged[k] = v end
                merged.cornerRadius = dmCornerRadius_
                dmParams = merged
            end
            DM.RenderAuto(nvg, modalX, modalY, modalWidth, modalHeight, dmParams)
        end
        nvgRestore(nvg)

        -- 叠加绘制回调（五线谱纹路等）
        if onPostRender then
            nvgSave(nvg)
            nvgIntersectScissor(nvg, modalX, modalY, modalWidth, modalHeight)
            onPostRender(nvg, modalX, modalY, modalWidth, modalHeight, alpha)
            nvgRestore(nvg)
        end

        -- Border
        local borderColor = Theme.Color("border")
        nvgBeginPath(nvg)
        nvgRoundedRect(nvg, modalX, modalY, modalWidth, modalHeight, borderRadius)
        nvgStrokeColor(nvg, nvgRGBA(borderColor[1], borderColor[2], borderColor[3], math.floor(100 * alpha)))
        nvgStrokeWidth(nvg, 1)
        nvgStroke(nvg)

        self.modalLayout_ = { x = modalX, y = modalY, w = modalWidth, h = modalHeight }

        local contentY = modalY

        -- Header
        if title then
            contentY = self:RenderHeader(nvg, modalX, modalY, modalWidth, title, showCloseButton, alpha)
        elseif showCloseButton then
            self:RenderCloseButton(nvg, modalX + modalWidth - 44, modalY + 8, alpha)
            contentY = modalY + 16
        end

        -- Content
        local footerHeightActual = self.footerWidget_ and footerHeight or 0
        local contentHeight = modalHeight - (contentY - modalY) - footerHeightActual

        if #self.contentContainer_.children > 0 then
            YGNodeCalculateLayout(self.contentContainer_.node, contentAreaWidth, contentHeight, YGDirectionLTR)
            self.contentContainer_.renderOffsetX_ = modalX + contentPadding
            self.contentContainer_.renderOffsetY_ = contentY
            self.contentContainer_.renderWidth_ = contentAreaWidth
            self.contentContainer_.renderHeight_ = contentHeight

            nvgSave(nvg)
            nvgIntersectScissor(nvg, modalX + contentPadding, contentY, contentAreaWidth, contentHeight)
            UI.RenderWidgetSubtree(self.contentContainer_, nvg)
            nvgRestore(nvg)
        end

        -- Footer
        if self.footerWidget_ then
            self:RenderFooter(nvg, modalX, modalY + modalHeight - footerHeight, modalWidth, footerHeight, alpha)
        end

        nvgRestore(nvg)
    end
end

--- 创建暂停弹窗
---@param callbacks table { onResume: function, onQuit?: function }
---@param opts? table { matEditBtn?: Widget } 可选：将材质编辑按钮嵌入面板内
---@return Widget modal
function PauseMenu.CreateModal(callbacks, opts)
    callbacks = callbacks or {}
    opts = opts or {}

    -- === 设置面板内容（使用共享方法）===
    local settingsChildren = {}

    -- [0] 材质编辑按钮（嵌入面板顶部，仅GM模式有）
    if opts.matEditBtn then
        -- 覆盖 absolute 定位，改为行内按钮
        opts.matEditBtn:SetStyle({
            position = "relative",
            right = 0, bottom = 0, top = 0, left = 0,
            alignSelf = "flex-end",
            marginBottom = 4,
        })
        table.insert(settingsChildren, opts.matEditBtn)
    end

    -- [1] 音量设置
    table.insert(settingsChildren, PauseMenu.CreateVolumePanel())

    -- [1.5] 延迟校准按钮（粉笔风格，音量设置下方）
    if callbacks.onCalibrate then
        local isMobile = (GetPlatform and (GetPlatform() == "Android" or GetPlatform() == "iOS"))
                         or (input and input.screenKeyboardSupport) or false
        local calBtnW = isMobile and 220 or 200
        local calBtnH = isMobile and 42 or 36
        table.insert(settingsChildren, UI.Button {
            text = "延迟校准",
            width = calBtnW, height = calBtnH,
            fontSize = FSC.Get("pause.btn").size,
            fontFamily = FSC.Get("pause.btn").face,
            fontWeight = "bold",
            backgroundImage = "image/btn_rect_frame.png",
            backgroundFit = "fill",
            imageTint = { 85, 75, 65, 200 },
            borderRadius = 8,
            borderWidth = 0,
            textColor = { 255, 220, 180, 230 },
            marginTop = 4,
            onClick = function()
                AudioManager.PlaySFX(SFX.UI_CLICK, 0.5)
                callbacks.onCalibrate()
            end,
        })
    end

    -- [2] 显示设置（UI缩放 + 性能监控）
    table.insert(settingsChildren, PauseMenu.CreateDisplayPanel())

    -- [3] 手机端操作设置（交换左右手 + 按钮大小）
    local mobilePanel = PauseMenu.CreateMobileControlPanel()
    if mobilePanel then
        table.insert(settingsChildren, mobilePanel)
    end

    -- [4] PC端键位绑定
    local keyBindPanel = PauseMenu.CreateKeyBindPanel()
    if keyBindPanel then
        table.insert(settingsChildren, keyBindPanel)
    end

    -- 种子信息
    table.insert(settingsChildren, UI.Label {
        text = T("pause.seed", { seed = tostring(SeedManager.GetSeed()) }),
        fontSize = FSC.Get("pause.seed").size, fontFamily = FSC.Get("pause.seed").face, fontColor = GT.versionColor,
        marginTop = 2,
    })

    -- 按钮
    local rectTint_ = { GT.borderFaint[1] or 150, GT.borderFaint[2] or 150, GT.borderFaint[3] or 150, 200 }
    table.insert(settingsChildren, UI.Button {
        text = T("pause.resume"), width = 240, height = 50, variant = "primary", fontSize = FSC.Get("pause.btn").size, fontFamily = FSC.Get("pause.btn").face,
        backgroundColor = COLORS.kbBtnBg, borderRadius = 8,
        backgroundImage = "image/btn_rect_frame.png", backgroundFit = "fill",
        imageTint = rectTint_,
        borderWidth = 0, boxShadow = nil,
        onClick = function()
            if callbacks.onResume then callbacks.onResume() end
        end,
    })
    table.insert(settingsChildren, UI.Button {
        text = T("pause.save_quit"), width = 240, height = 50, variant = "secondary", fontSize = FSC.Get("pause.btn").size, fontFamily = FSC.Get("pause.btn").face, borderRadius = 8,
        backgroundImage = "image/btn_rect_frame.png", backgroundFit = "fill",
        imageTint = rectTint_,
        borderWidth = 0,
        onClick = function()
            SaveManager.Save(function()
                if callbacks.onSaveQuit then
                    callbacks.onSaveQuit()
                else
                    AudioManager.Resume()
                    ScreenManager.Switch("title")
                end
            end)
        end,
    })
    table.insert(settingsChildren, UI.Button {
        text = T("pause.abandon"), width = 240, height = 44, variant = "secondary", fontSize = FSC.Get("pause.btn").size, fontFamily = FSC.Get("pause.btn").face, borderRadius = 8,
        backgroundImage = "image/btn_rect_frame.png", backgroundFit = "fill",
        imageTint = rectTint_,
        borderWidth = 0,
        fontColor = GT.dangerRed,
        onClick = function()
            CareerManager.RecordRun("abandon", CollectRunDetails())
            if callbacks.onAbandon then
                callbacks.onAbandon()
            else
                SaveManager.ClearSave(function()
                    AudioManager.Resume()
                    ScreenManager.Switch("title")
                end)
            end
        end,
    })

    local scrollView = UI.ScrollView {
        flex = 1,
        scrollY = true, bounces = false, maxHeight = 500,
        children = {
            UI.Panel {
                gap = 14, alignItems = "center", width = "100%",
                paddingBottom = 20,
                overflow = "hidden",
                children = (function()
                    local c = {
                        UI.Label { text = T("pause.game_paused"), fontSize = FSC.Get("pause.title").size, fontFamily = FSC.Get("pause.title").face, fontColor = COLORS.textSecondary },
                    }
                    for _, child in ipairs(settingsChildren) do
                        table.insert(c, child)
                    end
                    return c
                end)(),
            },
        },
    }

    local modal = UI.Modal {
        title = T("pause.title"), size = "xl",
        closeOnOverlay = false, closeOnEscape = true, showCloseButton = true,
        onClose = function()
            if callbacks.onResume then callbacks.onResume() end
        end,
        children = { scrollView },
    }

    modal.OnWheel = function(self, dx, dy)
        scrollView:OnWheel(dx, dy)
    end

    PauseMenu.ApplyDMBackground(modal)

    ModalGlow.attach(modal, {
        borderColor = { 0, 0, 0, 0 },  -- DM 背景图自带边框，隐藏 ModalGlow 常态边框
        borderWidth = 0,
    })

    return modal
end

--- 打开暂停菜单的便捷方法
--- 创建暂停弹窗并添加到 root，返回 modal 引用
---@param root Widget 屏幕根节点
---@param callbacks? table 可选回调
---@return Widget|nil modal 已打开时返回 nil
function PauseMenu.Open(root, callbacks)
    -- 防止重复打开（多次点击暂停键会叠加 modal 导致卡死）
    if PauseMenu.isOpen_ then return nil end
    if not root then
        print("[PauseMenu] Open: root is nil, skipping (screen may have been destroyed)")
        return nil
    end
    PauseMenu.isOpen_ = true

    callbacks = callbacks or {}

    AudioManager.Pause()

    local matEditBtn_ = nil
    local editHost_  -- 前置声明，下方赋值
    local function cleanup()
        PauseMenu.isOpen_ = false
        if matEditBtn_ and matEditBtn_.Destroy then
            matEditBtn_:Destroy()
            matEditBtn_ = nil
        end
        if MaterialEditOverlay.IsOpen and MaterialEditOverlay.IsOpen() then
            MaterialEditOverlay.Close()
        end
        if editHost_ then
            UI.PopOverlay(editHost_)
            if editHost_.Destroy then
                editHost_:Destroy()
            end
            editHost_ = nil
        end
    end

    -- 编辑材质按钮（仅GM模式）— 创建高 zIndex 宿主容器，使编辑面板浮于 Modal 之上
    editHost_ = UI.Panel {
        position = "absolute", left = 0, top = 0,
        width = "100%", height = "100%",
        zIndex = 99999,
        pointerEvents = "box-none",  -- 自身不拦截，子元素（编辑面板）可交互
    }
    root:AddChild(editHost_)

    -- 覆写 Render + CustomRenderChildren：将 editHost 整棵子树推到 overlay 渲染阶段，
    -- 确保编辑面板视觉上在 Modal 遮罩之上。
    -- 关键：必须同时阻止 children 在正常树遍历中渲染，否则子节点会在 Modal overlay 之下。
    local origEditHostRender = editHost_.Render
    editHost_.Render = function(self, nvg)
        if not self:IsVisible() then return end
        UI.QueueOverlay(function(overlayNvg)
            origEditHostRender(self, overlayNvg)
            -- 在 overlay 阶段渲染所有子节点（编辑面板）
            local renderList = self:GetRenderChildren()
            for i = 1, #renderList do
                UI.RenderWidgetSubtree(renderList[i], overlayNvg)
            end
        end)
    end
    -- 阻止子节点在正常树遍历中渲染（它们已在上面的 QueueOverlay 中渲染）
    editHost_.CustomRenderChildren = function(self, nvg, renderFn)
        -- 空实现：子节点由 QueueOverlay 回调渲染
    end

    -- 覆写 HitTest：只在点击命中编辑面板子节点时返回 true，
    -- 否则返回 false 让事件透传给 Modal 正常处理
    editHost_.HitTest = function(self, x, y)
        if not self.children then return false end
        for _, child in ipairs(self.children) do
            if child:IsVisible() then
                local l = child:GetAbsoluteLayoutForHitTest()
                if l and l.w == l.w and l.h == l.h then
                    if x >= l.x and x <= l.x + l.w and y >= l.y and y <= l.y + l.h then
                        return true
                    end
                end
            end
        end
        return false
    end

    matEditBtn_ = MaterialEditOverlay.CreateEditButton("Pause", editHost_, { bottom = 10 })

    local modal
    local modalCallbacks = {}

    -- 练习模式中 PracticeMode 已在运行，不能再创建校准实例（单例冲突），
    -- 通过 callbacks.hideCalibration 隐藏校准按钮
    if not callbacks.hideCalibration then
        modalCallbacks.onCalibrate = function()
            print("[PauseMenu] onCalibrate: cleanup + LaunchCalibration, root=" .. tostring(root))
            cleanup()
            AudioManager.Resume()
            modal:Close()
            PauseMenu.LaunchCalibration(root, function()
                print("[PauseMenu] calibration onDone: reopening PauseMenu, root=" .. tostring(root) .. " valid=" .. tostring(root ~= nil))
                PauseMenu.Open(root, callbacks)
            end)
        end
    end

    modal = PauseMenu.CreateModal({
        onCalibrate = modalCallbacks.onCalibrate,
        onResume = function()
            cleanup()
            AudioManager.Resume()
            modal:Close()
            if callbacks.onResume then callbacks.onResume() end
        end,
        onSaveQuit = function()
            print("[PauseMenu] onSaveQuit: switching to title")
            cleanup()
            -- 取消 RestScreen/EventScreen 的自动返回计时器，防止竞态覆盖 Switch
            local ok1, RestScreen = pcall(require, "screens.RestScreen")
            if ok1 and RestScreen and RestScreen.CancelAutoReturn then RestScreen.CancelAutoReturn() end
            local ok2, EventScreen = pcall(require, "screens.EventScreen")
            if ok2 and EventScreen and EventScreen.CancelAutoReturn then EventScreen.CancelAutoReturn() end
            AudioManager.Resume()
            modal:Close()
            if callbacks.onSaveQuit then
                print("[PauseMenu] onSaveQuit: using custom callback")
                callbacks.onSaveQuit()
            else
                print("[PauseMenu] onSaveQuit: ScreenManager.Switch('title')")
                ScreenManager.Switch("title")
            end
        end,
        onAbandon = function()
            print("[PauseMenu] onAbandon: clearing save + switching to title")
            cleanup()
            -- 取消 RestScreen/EventScreen 的自动返回计时器，防止竞态覆盖 Switch
            local ok1, RestScreen = pcall(require, "screens.RestScreen")
            if ok1 and RestScreen and RestScreen.CancelAutoReturn then RestScreen.CancelAutoReturn() end
            local ok2, EventScreen = pcall(require, "screens.EventScreen")
            if ok2 and EventScreen and EventScreen.CancelAutoReturn then EventScreen.CancelAutoReturn() end
            AudioManager.Resume()
            modal:Close()
            SaveManager.ClearSave(function()
                print("[PauseMenu] onAbandon: ClearSave done, switching to title")
                if callbacks.onAbandon then
                    callbacks.onAbandon()
                else
                    ScreenManager.Switch("title")
                end
            end)
        end,
    }, { matEditBtn = matEditBtn_ })

    root:AddChild(modal)
    modal:Open()
    -- editHost 推入 overlayStack（在 Modal 之后），事件优先级高于 Modal
    UI.PushOverlay(editHost_)

    return modal
end

-- ============================================================================
-- 延迟校准共享方法 — 供 PauseMenu.Open / TitleScreenModals / BattlePauseModal 调用
-- ============================================================================

--- 创建"延迟校准"按钮（粉笔风格）
---@param onClick function 点击回调
---@return Widget button
function PauseMenu.CreateCalibrationButton(onClick)
    local isMobile = (GetPlatform and (GetPlatform() == "Android" or GetPlatform() == "iOS"))
                     or (input and input.screenKeyboardSupport) or false
    local calBtnW = isMobile and 220 or 200
    local calBtnH = isMobile and 42 or 36
    return UI.Button {
        text = "延迟校准",
        width = calBtnW, height = calBtnH,
        fontSize = FSC.Get("pause.btn").size,
        fontFamily = FSC.Get("pause.btn").face,
        fontWeight = "bold",
        backgroundImage = "image/btn_rect_frame.png",
        backgroundFit = "fill",
        imageTint = { 85, 75, 65, 200 },
        borderRadius = 8,
        borderWidth = 0,
        textColor = { 255, 220, 180, 230 },
        marginTop = 4,
        onClick = function()
            AudioManager.PlaySFX(SFX.UI_CLICK, 0.5)
            if onClick then onClick() end
        end,
    }
end

--- 启动校准模式的通用流程（创建 overlay → PracticeMode → 返回后执行 onDone）
---@param root Widget 屏幕根节点
---@param onDone function 校准完成后的回调（通常是重新打开暂停菜单）
function PauseMenu.LaunchCalibration(root, onDone)
    if not root then
        print("[PauseMenu] LaunchCalibration: root is nil, skipping")
        if onDone then onDone() end
        return
    end
    local overlay = UI.Panel {
        id = "calibrationOverlay",
        position = "absolute",
        left = 0, top = 0,
        width = "100%", height = "100%",
        zIndex = 200,
        backgroundImage = "image/选卡背景.png",
        backgroundFit = "cover",
    }
    root:AddChild(overlay)
    -- 懒加载 PracticeMode 避免循环依赖
    local ok, PracticeMode = pcall(require, "tutorial.PracticeMode")
    if ok and PracticeMode and PracticeMode.Create then
        PracticeMode.Create(overlay, {
            calibrationMode = true,
            onComplete = function()
                if overlay and overlay.parent then
                    overlay.parent:RemoveChild(overlay)
                end
                if onDone then onDone() end
            end,
        })
    end
end

return PauseMenu
