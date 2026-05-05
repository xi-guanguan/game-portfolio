-- ============================================================================
-- BattlePauseModal - 战斗暂停弹窗
-- 从 BattleUIBuilder 拆分出的独立模块
-- ============================================================================

local UI = require("urhox-libs/UI")
local GameRun = require("core.GameRun")
local AudioManager = require("core.AudioManager")
local SeedManager = require("core.SeedManager")
local CareerManager = require("core.CareerManager")
local SaveManager = require("core.SaveManager")
local PauseMenu = require("widgets.PauseMenu")
local ModalGlow = require("ui.ModalGlow")
local FSC = require("core.FontStyleConfig")

FSC.RegisterBatch({
    ["bpause.title"]   = { "display", 18 },
    ["bpause.btn"]     = { "sans", 16 },
    ["bpause.btn_pri"] = { "sans", 18 },
    ["bpause.confirm"] = { "fangsong", 18 },
    ["bpause.warn"]    = { "fangsong", 15 },
    ["bpause.abandon"] = { "sans", 14 },
    ["bpause.seed"]    = { "sans", 11 },
})

local BattlePauseModal = {}

-- 颜色常量（与 BattleUIBuilder.COLORS 对齐）
local COLORS = {
    textSecondary = { 180, 170, 200, 255 },
}

-- ============================================================================
-- 暂停弹窗创建
-- ============================================================================

--- 创建暂停弹窗
---@param callbacks table { onResume, onRestart, onQuit }
---@param ui table|nil UI引用表（用于动态挂载确认弹窗到root）
---@return Widget modal
function BattlePauseModal.Create(callbacks, ui)
    -- 动态构建暂停菜单内容（使用 PauseMenu 共享设置面板）
    local pauseModal  -- forward declaration for calibration closure
    local pauseItems = {
        UI.Label { text = T("pause.game_paused"), fontSize = FSC.Get("bpause.title").size, fontFamily = FSC.Get("bpause.title").face, fontColor = COLORS.textSecondary },
        PauseMenu.CreateVolumePanel(),
    }

    -- 延迟校准按钮（音量设置下方）
    local closingForCalibration_ = false  -- 标记：为校准关闭modal时不触发onResume
    if ui and ui.root then
        table.insert(pauseItems, PauseMenu.CreateCalibrationButton(function()
            closingForCalibration_ = true  -- 阻止onClose中的callbacks.onResume()
            if pauseModal then pauseModal:Close() end
            -- 恢复音效通道（校准需要播放节拍音效），但不恢复战斗逻辑
            -- RhythmEngineV2 和 battle_.phase 保持暂停状态
            pcall(function() audio:ResumeSoundType("Effect") end)
            PauseMenu.LaunchCalibration(ui.root, function()
                -- 校准完成，重新暂停音效通道，恢复暂停弹窗
                pcall(function() audio:PauseSoundType("Effect") end)
                closingForCalibration_ = false
                if pauseModal then
                    ui.root:AddChild(pauseModal)
                    pauseModal:Open()
                end
            end)
        end))
    end

    table.insert(pauseItems, PauseMenu.CreateDisplayPanel())

    -- 手机端操作设置
    local mobilePanel = PauseMenu.CreateMobileControlPanel()
    if mobilePanel then
        table.insert(pauseItems, mobilePanel)
    end

    -- PC端键位设置
    local keyBindPanel = PauseMenu.CreateKeyBindPanel()
    if keyBindPanel then
        table.insert(pauseItems, keyBindPanel)
    end

    -- 操作按钮
    local rectTint_ = { 150, 150, 160, 200 }
    table.insert(pauseItems, UI.Button {
        text = T("pause.resume"), width = 240, height = 50, variant = "primary", fontSize = FSC.Get("bpause.btn_pri").size, fontFamily = FSC.Get("bpause.btn_pri").face,
        backgroundColor = { 80, 50, 140, 220 }, borderRadius = 8,
        backgroundImage = "image/btn_rect_frame.png", backgroundFit = "fill",
        imageTint = rectTint_,
        borderWidth = 0,
        onClick = function() callbacks.onResume() end,
    })
    table.insert(pauseItems, UI.Button {
        text = T("battle_pause.restart"), width = 240, height = 50, variant = "secondary", fontSize = FSC.Get("bpause.btn").size, fontFamily = FSC.Get("bpause.btn").face, borderRadius = 8,
        backgroundImage = "image/btn_rect_frame.png", backgroundFit = "fill",
        imageTint = rectTint_,
        borderWidth = 0,
        onClick = function() callbacks.onRestart() end,
    })
    table.insert(pauseItems, UI.Button {
        text = T("battle_pause.retreat"), width = 240, height = 50, variant = "secondary", fontSize = FSC.Get("bpause.btn").size, fontFamily = FSC.Get("bpause.btn").face, borderRadius = 8,
        backgroundImage = "image/btn_rect_frame.png", backgroundFit = "fill",
        imageTint = rectTint_,
        borderWidth = 0,
        fontColor = { 255, 200, 130, 255 },
        onClick = function()
            -- 关闭暂停弹窗，打开确认弹窗（避免两个 Modal 层级冲突）
            if ui and ui.pauseModal then ui.pauseModal:Close() end
            local confirmed = false
            local confirmModal
            confirmModal = UI.Modal {
                title = T("battle_pause.retreat"), size = "sm",
                isOpen = false,
                closeOnOverlay = false, closeOnEscape = true, showCloseButton = false,
                onClose = function()
                    if confirmModal then confirmModal:Remove() end
                    if ui then ui.retreatConfirmModal = nil end
                    if not confirmed and ui and ui.pauseModal then
                        ui.pauseModal:Open()
                    end
                end,
                children = {
                    UI.Panel {
                        gap = 14, alignItems = "center", width = "100%",
                        paddingVertical = 10,
                        children = {
                            UI.Label {
                                text = T("battle_pause.retreat_confirm"),
                                fontSize = FSC.Get("bpause.confirm").size, fontFamily = FSC.Get("bpause.confirm").face, fontWeight = "bold",
                                fontColor = { 255, 220, 170, 255 },
                                textAlign = "center", width = "100%",
                            },
                            UI.Label {
                                text = T("battle_pause.retreat_warning"),
                                fontSize = FSC.Get("bpause.warn").size, fontFamily = FSC.Get("bpause.warn").face,
                                fontColor = { 255, 140, 100, 255 },
                                textAlign = "center", width = "100%",
                                marginBottom = 6,
                            },
                            UI.Panel {
                                flexDirection = "row", gap = 20, justifyContent = "center", width = "100%",
                                children = {
                                    UI.Button {
                                        text = T("battle_pause.confirm_leave"), width = 130, height = 48, fontSize = FSC.Get("bpause.warn").size, fontFamily = FSC.Get("bpause.warn").face,
                                        backgroundColor = { 180, 60, 40, 220 }, borderRadius = 8,
                                        backgroundImage = "image/btn_rect_frame.png", backgroundFit = "fill",
                                        imageTint = { 200, 120, 100, 200 },
                                        borderWidth = 0,
                                        fontColor = { 255, 255, 255, 255 },
                                        onClick = function()
                                            confirmed = true
                                            confirmModal:Close()
                                            -- BUG-72 fix: 本地同步保存 + 云端 fire-and-forget，不阻塞导航
                                            SaveManager.SaveLocal()
                                            callbacks.onQuit()
                                        end,
                                    },
                                    UI.Button {
                                        text = T("ui.cancel"), width = 130, height = 48, fontSize = FSC.Get("bpause.warn").size, fontFamily = FSC.Get("bpause.warn").face,
                                        variant = "secondary", borderRadius = 8,
                                        backgroundImage = "image/btn_rect_frame.png", backgroundFit = "fill",
                                        imageTint = rectTint_,
                                        borderWidth = 0,
                                        onClick = function()
                                            confirmModal:Close()
                                        end,
                                    },
                                },
                            },
                        },
                    },
                },
            }
            if ui and ui.root then
                ModalGlow.attach(confirmModal)
                ui.retreatConfirmModal = confirmModal
                ui.root:AddChild(confirmModal)
                confirmModal:Open()
            end
        end,
    })
    table.insert(pauseItems, UI.Button {
        text = T("pause.abandon"), width = 240, height = 44, variant = "secondary", fontSize = FSC.Get("bpause.abandon").size, fontFamily = FSC.Get("bpause.abandon").face, borderRadius = 8,
        backgroundImage = "image/btn_rect_frame.png", backgroundFit = "fill",
        imageTint = rectTint_,
        borderWidth = 0,
        fontColor = { 255, 120, 120, 255 },
        onClick = function()
            local skills = GameRun.Get("skills") or {}
            local relics = GameRun.Get("relics") or {}
            local skillCount, relicCount, defeated = 0, 0, 0
            for _ in pairs(skills) do skillCount = skillCount + 1 end
            for _ in pairs(relics) do relicCount = relicCount + 1 end
            local completedNodes = GameRun.Get("completedNodes") or {}
            for _ in pairs(completedNodes) do defeated = defeated + 1 end
            CareerManager.RecordRun("abandon", {
                layer = GameRun.Get("currentLayer") or 0,
                seed = SeedManager.GetSeed(),
                enemiesDefeated = defeated,
                skills = skillCount,
                relics = relicCount,
            })
            -- BUG-72 fix: 本地同步清除 + 云端 fire-and-forget，不阻塞导航
            SaveManager.ClearSaveLocal()
            callbacks.onQuit()
        end,
    })
    table.insert(pauseItems, UI.Label {
        text = T("pause.seed", { seed = tostring(SeedManager.GetSeed()) }),
        fontSize = FSC.Get("bpause.seed").size, fontFamily = FSC.Get("bpause.seed").face, fontColor = { 140, 130, 160, 180 },
        marginTop = 2,
    })

    local scrollView = UI.ScrollView {
        flex = 1,
        scrollY = true, bounces = false, maxHeight = 500,
        children = {
            UI.Panel {
                gap = 14, alignItems = "center", width = "100%",
                paddingBottom = 20,
                children = pauseItems,
            },
        },
    }

    pauseModal = UI.Modal {
        title = T("pause.title"), size = "xl",
        closeOnOverlay = false, closeOnEscape = true, showCloseButton = true,
        onClose = function()
            if closingForCalibration_ then return end  -- 校准时不恢复战斗
            callbacks.onResume()
        end,
        children = { scrollView },
    }

    pauseModal.OnWheel = function(self, dx, dy)
        scrollView:OnWheel(dx, dy)
    end

    PauseMenu.ApplyDMBackground(pauseModal)
    ModalGlow.attach(pauseModal, {
        borderColor = { 0, 0, 0, 0 },
        borderWidth = 0,
    })

    return pauseModal
end

return BattlePauseModal
