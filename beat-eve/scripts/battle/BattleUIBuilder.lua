-- ============================================================================
-- BattleUIBuilder - 战斗界面 UI 构建（纯创建，不含运行时逻辑）
-- 颜色常量、蓄力槽、弹窗、技能按钮、UI树
-- 从 BattleScreen 拆分出的独立模块
-- ============================================================================

local UI = require("urhox-libs/UI")
local GameRun = require("core.GameRun")
local BattleLogic = require("battle.BattleLogic")
local PortraitData = require("data.PortraitData")
local AudioManager = require("core.AudioManager")
local SkillTooltipWidget = require("widgets.SkillTooltipWidget")
local Settings = require("core.Settings")
local SkillData = require("data.SkillData")
local InstrumentData = require("data.InstrumentData")
local UIEditOverlay = require("widgets.UIEditOverlay")
local BattlePauseModal = require("battle.BattlePauseModal")
local RarityStyle = require("ui.RarityStyle")
local GT = require("core.GameTheme")
local DMPanel = require("widgets.DMPanel")
local FSC = require("core.FontStyleConfig")

local BattleUIBuilder = {}

-- 手机/平板适配: 横屏时放大 UI 元素
-- 使用 Settings.IsSmallScreen() 综合检测 (原生平台 + Web预览 DPR/屏幕尺寸)
local isMobile_ = Settings.IsSmallScreen()

-- 装备图标子模块
local BattleLoadoutIcons = require("battle.BattleLoadoutIcons")
BattleLoadoutIcons.init({ isMobile = isMobile_ })
BattleUIBuilder.ClearLoadoutIconRegistry   = BattleLoadoutIcons.ClearLoadoutIconRegistry
BattleUIBuilder._BuildEnemyLoadoutPanel    = BattleLoadoutIcons.BuildEnemyLoadoutPanel
BattleUIBuilder._BuildPlayerLoadoutPanel   = BattleLoadoutIcons.BuildPlayerLoadoutPanel
BattleUIBuilder.RevealPlayerIcon           = BattleLoadoutIcons.RevealPlayerIcon
BattleUIBuilder.RevealAllPlayerIcons       = BattleLoadoutIcons.RevealAllPlayerIcons
BattleUIBuilder.RevealEnemyIcon            = BattleLoadoutIcons.RevealEnemyIcon
BattleUIBuilder.RevealAllEnemyIcons        = BattleLoadoutIcons.RevealAllEnemyIcons
BattleUIBuilder.GetPlayerIconPosition      = BattleLoadoutIcons.GetPlayerIconPosition
BattleUIBuilder.GetEnemyIconPosition       = BattleLoadoutIcons.GetEnemyIconPosition
BattleUIBuilder.GetPlayerIconCount         = BattleLoadoutIcons.GetPlayerIconCount
BattleUIBuilder.GetEnemyIconCount          = BattleLoadoutIcons.GetEnemyIconCount

-- 手机安全边距
local safeMargin_ = Settings.GetSafeMargin()

-- 手机横屏尺寸倍率
local M = {}
if isMobile_ then
    M.skillBtnSize = 100
    M.skillBtnFontSize = 34
    M.skillDescFontSize = 12
    M.skillValFontSize = 13
    M.skillAnnotFontSize = 11
    M.skillGap = 20
    M.rhythmBtnSize = 210          -- 跟拍图标尺寸（约技能按钮2倍）
    M.infoFontSize = 17
    M.skillContainerMinH = 150
else
    M.skillBtnSize = 80
    M.skillBtnFontSize = 28
    M.skillDescFontSize = 10
    M.skillValFontSize = 11
    M.skillAnnotFontSize = 9
    M.skillGap = 28
    M.rhythmBtnSize = 170          -- 跟拍图标尺寸（约技能按钮2倍）
    M.infoFontSize = 14
    M.skillContainerMinH = 120
end
-- 圆形按钮 + 装饰边框尺寸
M.skillBtnRadius = M.skillBtnSize / 2
M.skillFrameSize = M.skillBtnSize + 6
M.skillFrameRadius = M.skillFrameSize / 2
-- 跟拍按钮边框尺寸
M.rhythmBtnRadius = M.rhythmBtnSize / 2
M.rhythmFrameSize = M.rhythmBtnSize + 8
M.rhythmFrameRadius = M.rhythmFrameSize / 2
BattleUIBuilder.M = M

FSC.RegisterBatch({
    ["battle.player_name"]  = { "wenkai", 16 },
    ["battle.enemy_name"]   = { "wenkai", 16 },
    ["battle.hp"]           = { "impact", 12 },
    ["battle.round"]        = { "fangsong", M.infoFontSize },
    ["battle.rhythm_label"] = { "sans", M.infoFontSize },
    ["battle.phase"]        = { "sans", M.infoFontSize },
    ["battle.skill_btn"]    = { "sans", M.skillBtnFontSize },
    ["battle.skill_desc"]   = { "heiti", M.skillDescFontSize },
    ["battle.skill_val"]    = { "sans", M.skillValFontSize },
    ["battle.skill_annot"]  = { "sans", M.skillAnnotFontSize },
    ["battle.intent"]       = { "heiti", 11 },
    ["battle.tutorial"]     = { "wenkai", isMobile_ and 14 or 13 },
})

--- 获取指定动作的按键前缀（PC 端返回 "[X]"，手机端返回 ""）
--- 每次调用直接读 Settings，避免 require 缓存导致改键后不生效
---@param action string
---@return string
function BattleUIBuilder.GetKeyPrefix(action)
    if isMobile_ then return "" end
    local bindings = Settings.GetKeyBindings()
    local key = bindings[action]
    if not key then return "" end
    return "[" .. Settings.GetKeyDisplayName(key) .. "]"
end

-- ============================================================================
-- 颜色常量（供其他模块引用）- 主题感知
-- ============================================================================
local battleSC = GT.screenColors("battle")
BattleUIBuilder.COLORS = {
    bg = GT.bg,
    accent = GT.accent,
    accentDim = GT.accentDim,
    textPrimary = GT.textPrimary,
    textSecondary = GT.textSecondary,
    hpPlayer = GT.hpPlayer,
    hpEnemy = GT.hpEnemy,
    gold = GT.gold,
    -- 技能按钮渐变色（功能性色，保留硬编码）
    btnCharge  = { from = { 212, 165, 255, 255 }, to = { 157, 126, 199, 255 } },
    btnAttackS = { from = { 255, 136, 136, 255 }, to = { 204, 85, 85, 255 } },
    btnAttackB = { from = { 255, 68, 68, 255 },   to = { 204, 34, 34, 255 } },
    btnDefend  = { from = { 68, 136, 255, 255 },  to = { 34, 102, 204, 255 } },
    chargeFilled = GT.withAlpha(GT.accent, 230),
    chargeEmpty = battleSC.chargeEmpty,
    enemyChargeFilled = GT.withAlpha(GT.hpEnemy, 230),
    panelBg = GT.panelBg,
    slotBorder = GT.borderFaint,
    shadowPlayer = battleSC.shadowPlayer,
}

-- 意图图标（文字回退，图片优先）
BattleUIBuilder.INTENT_ICONS = {
    charge = "音",
    attackSmall = "奏",
    attackBig = "鸣",
    defend = "静",
}

-- 技能图标贴图路径
BattleUIBuilder.SKILL_ICON_IMAGES = {
    charge      = "image/yin.png",
    attackSmall = "image/zou.png",
    attackBig   = "image/ming.png",
    defend      = "image/jing.png",
}
-- 技能图标 B&W 版本（纯黑白，用于 S1/S4 禁用态）
BattleUIBuilder.SKILL_ICON_IMAGES_BW = {
    charge      = "image/noyin.png",
    attackSmall = "image/nozou.png",
    attackBig   = "image/noming.png",
    defend      = "image/nojing.png",
}

-- 跟拍按钮图标路径（左手/右手/电脑）
BattleUIBuilder.RHYTHM_ICON_IMAGES = {
    mobile_left = {  -- 默认：左手跟拍
        idle    = "image/跟拍常态左手.png",
        success = "image/跟拍成功左手.png",
        fail    = "image/跟拍失败左手.png",
    },
    mobile_right = { -- 交换后：右手跟拍
        idle    = "image/跟拍常态右手.png",
        success = "image/跟拍成功右手.png",
        fail    = "image/跟拍失败右手.png",
    },
    desktop = {
        idle    = "image/跟拍常态电脑.png",
        success = "image/跟拍成功电脑.png",
        fail    = "image/跟拍失败电脑.png",
    },
}

--- 获取当前平台+手型对应的跟拍图标集
---@return table {idle: string, success: string, fail: string}
function BattleUIBuilder.GetRhythmIcons()
    if not isMobile_ then return BattleUIBuilder.RHYTHM_ICON_IMAGES.desktop end
    if Settings.GetSwapHands() then return BattleUIBuilder.RHYTHM_ICON_IMAGES.mobile_right end
    return BattleUIBuilder.RHYTHM_ICON_IMAGES.mobile_left
end

local COLORS = BattleUIBuilder.COLORS

-- ============================================================================
-- 蓄力槽
-- ============================================================================

--- 创建蓄力槽 UI
---@param count number 槽位数量
---@param side string "player"|"enemy"
---@return Widget panel, table slots
function BattleUIBuilder.CreateChargeSlots(count, side)
    local slots = {}
    local children = {}

    for i = 1, count do
        local slot = UI.Panel {
            width = 26, height = 26, borderRadius = 13,
            backgroundColor = COLORS.chargeEmpty,
            borderWidth = 2,
            borderColor = COLORS.slotBorder,
            transition = "backgroundColor 0.2s easeOut, borderColor 0.2s easeOut, scale 0.15s easeOut, opacity 0.1s easeOut",
        }
        slots[i] = slot
        children[i] = slot
    end

    local panel = UI.Panel {
        flexDirection = "row", gap = 5, alignItems = "center",
        children = children,
    }
    return panel, slots
end

--- 更新蓄力槽显示
---@param slots table 槽位数组
---@param charge number 当前蓄力数
---@param side string "player"|"enemy"
function BattleUIBuilder.UpdateChargeSlots(slots, charge, side)
    local fillColor = side == "player" and COLORS.chargeFilled or COLORS.enemyChargeFilled
    local borderFill = side == "player" and GT.withAlpha(GT.accent, 180) or GT.withAlpha(GT.hpEnemy, 180)

    for i, slot in ipairs(slots) do
        if i <= charge then
            slot:SetStyle({ backgroundColor = fillColor, borderColor = borderFill })
        else
            slot:SetStyle({ backgroundColor = COLORS.chargeEmpty, borderColor = COLORS.slotBorder })
        end
    end
end

-- ============================================================================
-- 弹窗
-- ============================================================================

--- 创建暂停弹窗（委托给独立模块）
---@param callbacks table { onResume, onRestart, onQuit }
---@param ui table|nil UI引用表（用于动态挂载确认弹窗到root）
---@return Widget modal
function BattleUIBuilder.CreatePauseModal(callbacks, ui)
    return BattlePauseModal.Create(callbacks, ui)
end

--- 创建乐录弹窗（委托给共享模块）
---@param callbacks table { onClose }
---@return Widget modal
function BattleUIBuilder.CreateEncyclopediaModal(callbacks)
    local EncyclopediaModal = require("widgets.EncyclopediaModal")
    return EncyclopediaModal.Create(callbacks.onClose)
end

-- ============================================================================
-- 技能按钮工厂
-- ============================================================================

--- 创建带描述的技能按钮（含数值预览标签和Tooltip绑定）
---@param action string 行动ID
---@param label string 按钮文字（图标不可用时的回退文字）
---@param grad table 渐变色 { from, to }
---@param descText string 按钮下方描述
---@param onAction function 点击回调
---@return Widget btn, Widget container, Widget descLabel, Widget valueLabel, Widget annotLabel, Widget frame
function BattleUIBuilder.MakeSkillBtn(action, label, grad, descText, onAction)
    local SFX = AudioManager.SFX
    local iconImage = BattleUIBuilder.SKILL_ICON_IMAGES[action]
    local gc = grad.from  -- gradient color shortcut
    local btn = UI.Button {
        id = "btn_" .. action, text = iconImage and "" or label, disabled = true,
        width = M.skillBtnSize, height = M.skillBtnSize, fontSize = M.skillBtnFontSize, fontWeight = "bold",
        backgroundImage = iconImage,
        backgroundFit = "contain",
        backgroundColor = iconImage and GT.transparent or nil,
        backgroundGradient = iconImage and nil or { type = "linear", direction = "to-bottom", from = grad.from, to = grad.to },
        textColor = GT.textPrimary,
        borderRadius = M.skillBtnRadius,
        borderWidth = 0,
        transition = "scale 0.1s easeOut, opacity 0.15s easeOut, translateY 0.12s easeOut",
        onPointerEnter = function(ev, self)
            AudioManager.PlaySFX(SFX.UI_HOVER, 0.3)
            self:SetStyle({ translateY = -2 })
            -- Tooltip: 显示详细效果分解
            local bl = self:GetAbsoluteLayout()
            if bl and BattleUIBuilder.tooltipDataFn_ then
                local lines = BattleUIBuilder.tooltipDataFn_(action)
                if lines and #lines > 0 then
                    SkillTooltipWidget.Show(lines, { x = bl.x, y = bl.y, w = bl.w, h = bl.h })
                end
            end
        end,
        onPointerLeave = function(ev, self)
            -- bounceTimer 激活时跳过恢复，让弹回动画完整播放
            if not (BattleUIBuilder.skillBounceTimers_ and BattleUIBuilder.skillBounceTimers_[action]) then
                self:SetStyle({ translateY = 0, scale = 1.0 })
            end
            SkillTooltipWidget.Hide()
        end,
    }
    -- [P0 FIX] 触控即时响应: 技能回调从 touchend(onClick) 改为 touchstart(OnPointerDown)
    -- Button:OnPointerDown 不调用 props.onPointerDown，需直接覆盖实例方法
    -- 注意: frame 引用在下方声明后通过 upvalue 捕获（btnFrame_ 延迟赋值）
    local btnFrame_ = nil  -- 延迟赋值，frame 创建后设置
    do
        local _origPD = btn.OnPointerDown
        local _origPU = btn.OnPointerUp
        btn.OnPointerDown = function(self, event)
            if _origPD then _origPD(self, event) end
            if event and event:IsPrimaryAction() and not self.props.disabled then
                self:SetStyle({ scale = 0.85 })
                -- 停止呼吸动画，防止 Animate loop 覆盖按压缩放
                if btnFrame_ then
                    btnFrame_:Animate(nil)
                end
                -- frame 按压动画：缩小 + 发光脉冲
                if btnFrame_ then
                    btnFrame_:SetStyle({
                        scale = 0.92,
                        boxShadow = {
                            { x = 0, y = 0, blur = 12, spread = 2, color = { gc[1], gc[2], gc[3], 120 } },
                        },
                    })
                end
                if not BattleUIBuilder.skillBounceTimers_ then
                    BattleUIBuilder.skillBounceTimers_ = {}
                end
                BattleUIBuilder.skillBounceTimers_[action] = 0.12
                SkillTooltipWidget.Hide()
                onAction(action)
            end
        end
        btn.OnPointerUp = function(self, event)
            if _origPU then _origPU(self, event) end
            if event and event:IsPrimaryAction() then
                if not (BattleUIBuilder.skillBounceTimers_ and BattleUIBuilder.skillBounceTimers_[action]) then
                    self:SetStyle({ scale = 1.0 })
                    if btnFrame_ then
                        btnFrame_:SetStyle({
                            scale = 1.0,
                            boxShadow = {
                                { x = 0, y = 0, blur = 6, spread = 1, color = { gc[1], gc[2], gc[3], 0 } },
                            },
                        })
                    end
                end
            end
        end
    end
    -- 灰色禁用遮罩（覆盖在按钮上方，disabled 时显示）
    local greyOverlay = UI.Panel {
        id = "grey_" .. action,
        position = "absolute", top = 0, left = 0,
        width = M.skillBtnSize, height = M.skillBtnSize,
        borderRadius = M.skillBtnRadius,
        backgroundColor = battleSC.statusBg,
        opacity = 0,
        pointerEvents = "none",
        transition = "opacity 0.2s easeOut",
    }
    -- 装饰边框圈（王者荣耀风格圆形技能框）
    local frame = UI.Panel {
        id = "frame_" .. action,
        width = M.skillFrameSize, height = M.skillFrameSize,
        borderRadius = M.skillFrameRadius,
        backgroundColor = { gc[1], gc[2], gc[3], 20 },
        borderWidth = 2,
        borderColor = { gc[1], gc[2], gc[3], 80 },
        boxShadow = {
            { x = 0, y = 0, blur = 6, spread = 1, color = { gc[1], gc[2], gc[3], 0 } },
        },
        justifyContent = "center", alignItems = "center",
        overflow = "visible",
        transition = "borderColor 0.3s easeOut, opacity 0.3s easeOut, scale 0.1s easeOut, boxShadow 0.15s easeOut",
        children = { btn, greyOverlay },
    }
    btnFrame_ = frame  -- 延迟赋值给 OnPointerDown/Up 的 upvalue
    local descLabel = UI.Label {
        text = descText, fontSize = FSC.Get("battle.skill_desc").size,
        fontFamily = FSC.Get("battle.skill_desc").face,
        fontColor = { gc[1], gc[2], gc[3], 180 },
        whiteSpace = "nowrap", flexShrink = 0,
    }
    -- 数值预览标签 (实时更新)
    local valueLabel = UI.Label {
        id = "val_" .. action,
        text = "", fontSize = FSC.Get("battle.skill_val").size, fontWeight = "bold",
        fontFamily = FSC.Get("battle.skill_val").face,
        fontColor = GT.withAlpha(GT.textPrimary, 220),
    }
    -- 附加效果摘要标签（限宽+换行，防止长文本撑开容器）
    local annotLabel = UI.Label {
        id = "annot_" .. action,
        text = "", fontSize = FSC.Get("battle.skill_annot").size,
        fontFamily = FSC.Get("battle.skill_annot").face,
        fontColor = GT.withAlpha(GT.gold, 160),
        whiteSpace = "normal", textAlign = "center",
        width = M.skillBtnSize + 70,
    }
    local container = UI.Panel {
        alignItems = "center", gap = 2, minHeight = M.skillContainerMinH,
        width = M.skillBtnSize + 70, overflow = "visible",
        children = { frame, descLabel, valueLabel, annotLabel },
    }
    return btn, container, descLabel, valueLabel, annotLabel, frame, greyOverlay
end

-- ============================================================================
-- 构建完整 UI 树
-- ============================================================================

--- 构建战斗界面的完整 UI 树
---@param battle_ table 战斗状态
---@param ui_ table UI引用表（会被写入组件引用）
---@param callbacks table { onPause, onEncyclopedia, onNavigation, onRhythmHit, onActionSelected }
---@return Widget rootWidget
function BattleUIBuilder.BuildUITree(battle_, ui_, callbacks)
    -- 清空图标注册表（重建 UI 时重新收集）
    BattleUIBuilder.ClearLoadoutIconRegistry()

    -- 手机端: 根据 Settings 缩放刷新 M 表尺寸
    if isMobile_ then
        local rs = Settings.GetRhythmBtnScale()
        local ss = Settings.GetSkillBtnScale()
        M.rhythmBtnSize = math.floor(210 * rs)
        M.skillBtnSize  = math.floor(100 * ss)
        M.skillGap      = math.floor(20 * ss)
        M.skillBtnFontSize = math.floor(34 * ss)
        M.skillDescFontSize = math.max(10, math.floor(12 * ss))
        M.skillValFontSize  = math.max(10, math.floor(13 * ss))
        M.skillAnnotFontSize = math.max(9, math.floor(11 * ss))
        M.skillContainerMinH = math.floor(150 * ss)
        -- 重新计算派生值
        M.skillBtnRadius = M.skillBtnSize / 2
        M.skillFrameSize = M.skillBtnSize + 6
        M.skillFrameRadius = M.skillFrameSize / 2
        M.rhythmBtnRadius = M.rhythmBtnSize / 2
        M.rhythmFrameSize = M.rhythmBtnSize + 8
        M.rhythmFrameRadius = M.rhythmFrameSize / 2
    end

    local SFX = AudioManager.SFX
    local eData = battle_.enemyData
    -- per-enemy UI 覆盖上下文（含性别后缀，因男女立绘不同）
    local genderSuffix = battle_.enemyGender and ("_" .. battle_.enemyGender) or ""
    local enemyCtx = eData.id .. genderSuffix

    -- 蓄力槽 (动态上限)
    local pChargePanel, pChargeSlots = BattleUIBuilder.CreateChargeSlots(GameRun.GetChargeCap(), "player")
    local eChargePanel, eChargeSlots = BattleUIBuilder.CreateChargeSlots(battle_.enemyChargeCap, "enemy")
    ui_.playerChargeSlots = pChargeSlots
    ui_.enemyChargeSlots = eChargeSlots

    -- 跟拍按钮（图标版）
    local rhythmIcons = BattleUIBuilder.GetRhythmIcons()
    ui_.rhythmIconIdle = rhythmIcons.idle
    ui_.rhythmIconSuccess = rhythmIcons.success
    ui_.rhythmIconFail = rhythmIcons.fail

    ui_.rhythmBtn = UI.Button {
        id = "rhythmBtn", text = "", disabled = true,
        width = M.rhythmBtnSize, height = M.rhythmBtnSize,
        backgroundImage = rhythmIcons.idle,
        backgroundFit = "contain",
        backgroundColor = GT.transparent,
        borderRadius = M.rhythmBtnRadius,
        borderWidth = 0,
        transition = "scale 0.12s easeOut, opacity 0.15s easeOut",
    }
    -- [P0 FIX] 触控即时响应: 跟拍回调从 touchend(onClick) 改为 touchstart(OnPointerDown)
    -- Button:OnPointerDown 不调用 props.onPointerDown，需直接覆盖实例方法
    do
        local _origPD = ui_.rhythmBtn.OnPointerDown
        local _origPU = ui_.rhythmBtn.OnPointerUp
        ui_.rhythmBtn.OnPointerDown = function(self, event)
            if _origPD then _origPD(self, event) end
            if event and event:IsPrimaryAction() and not self.props.disabled then
                local isPrelude = battle_ and (battle_.phase == "prep" or battle_.phase == "countdown")
                self:SetStyle({ scale = isPrelude and 0.80 or 0.85 })
                callbacks.onRhythmHit()
            end
        end
        ui_.rhythmBtn.OnPointerUp = function(self, event)
            if _origPU then _origPU(self, event) end
            if event and event:IsPrimaryAction() then
                if not (battle_ and battle_.rhythmBtnBounceTimer_) then
                    self:SetStyle({ scale = 1.0 })
                end
            end
        end
    end
    -- 跟拍按钮装饰边框（与技能按钮风格一致 + 舞台金色微辉）
    local rhythmGc = COLORS.accent
    local stageGold = GT.nvg.notePerfect
    ui_.rhythmFrame = UI.Panel {
        id = "rhythmFrame",
        width = M.rhythmFrameSize, height = M.rhythmFrameSize,
        borderRadius = M.rhythmFrameRadius,
        backgroundColor = { rhythmGc[1], rhythmGc[2], rhythmGc[3], 15 },
        borderWidth = 2,
        borderColor = { rhythmGc[1], rhythmGc[2], rhythmGc[3], 60 },
        boxShadow = {
            { x = 0, y = 0, blur = 8, spread = 2, color = { rhythmGc[1], rhythmGc[2], rhythmGc[3], 0 } },
            { x = 0, y = 0, blur = 20, spread = 0, color = { stageGold[1], stageGold[2], stageGold[3], 12 } },  -- 舞台金色外晕
        },
        justifyContent = "center", alignItems = "center",
        overflow = "visible",
        transition = "borderColor 0.3s easeOut, opacity 0.3s easeOut, scale 0.12s easeOut",
        children = { ui_.rhythmBtn },
    }
    -- 跟拍按钮整体容器（含描述标签）
    ui_.rhythmContainer = UI.Panel {
        id = "rhythmContainer",
        alignItems = "center", alignSelf = "center", gap = 2,
        marginTop = isMobile_ and 0 or 40,
        children = {
            ui_.rhythmFrame,
            UI.Label {
                id = "rhythmDescLabel",
                text = BattleUIBuilder.GetKeyPrefix("rhythm") .. T("battle_ui.rhythm_tap"), fontSize = FSC.Get("battle.skill_desc").size,
                fontFamily = FSC.Get("battle.skill_desc").face,
                fontColor = { rhythmGc[1], rhythmGc[2], rhythmGc[3], 180 },
            },
        },
    }

    -- 新手教程标签（独立图层，不参与 flex 布局）
    -- whiteSpace = "normal" 启用多行模式（Label 只认 "normal"，不认 "pre-wrap"）
    -- 需要固定 width 让 nvgTextBox 知道在哪换行，\n 也会被自动处理
    ui_.tutorialLabel = UI.Label {
        id = "tutorialLabel",
        text = "",
        fontSize = FSC.Get("battle.tutorial").size,
        fontFamily = FSC.Get("battle.tutorial").face,
        fontColor = { 255, 255, 180, 220 },  -- 教程专用暖白色
        textAlign = "right",
        whiteSpace = "normal",
        width = isMobile_ and 460 or 440,
        opacity = 0,
        pointerEvents = "none",
        transition = "opacity 0.3s easeOut",
    }

    -- 技能按钮
    local A = BattleLogic.ACTION
    local PD = BattleLogic.PLAYER_DAMAGE

    local gkp = BattleUIBuilder.GetKeyPrefix
    local chargeBtn, chargeCtn, chargeDescLabel, chargeValLabel, chargeAnnotLabel, chargeFrame, chargeGrey = BattleUIBuilder.MakeSkillBtn(A.CHARGE, "音", COLORS.btnCharge, gkp("charge") .. T("battle_ui.charge_desc"), callbacks.onActionSelected)
    local atkSBtn, atkSCtn, atkSDescLabel, atkSValLabel, atkSAnnotLabel, atkSFrame, atkSGrey = BattleUIBuilder.MakeSkillBtn(A.ATTACK_SMALL, "奏", COLORS.btnAttackS,
        gkp("attackSmall") .. T("battle_ui.attack_small_desc", { base = PD.attackSmall.base, bonus = PD.attackSmall.bonus }), callbacks.onActionSelected)
    local atkBBtn, atkBCtn, atkBDescLabel, atkBValLabel, atkBAnnotLabel, atkBFrame, atkBGrey = BattleUIBuilder.MakeSkillBtn(A.ATTACK_BIG, "鸣", COLORS.btnAttackB,
        gkp("attackBig") .. T("battle_ui.attack_big_desc", { base = PD.attackBig.base, bonus = PD.attackBig.bonus }), callbacks.onActionSelected)
    -- 静: 描述由 BattleUIUpdater 实时更新（含幽灵风格判断）
    local defBtn, defCtn, defDescLabel, defValLabel, defAnnotLabel, defFrame, defGrey = BattleUIBuilder.MakeSkillBtn(A.DEFEND, "静", COLORS.btnDefend,
        gkp("defend") .. T("battle_ui.defend_desc"), callbacks.onActionSelected)

    ui_.skillBtns = {
        charge      = chargeBtn,
        attackSmall = atkSBtn,
        attackBig   = atkBBtn,
        defend      = defBtn,
    }
    ui_.skillFrames = {
        charge      = chargeFrame,
        attackSmall = atkSFrame,
        attackBig   = atkBFrame,
        defend      = defFrame,
    }
    ui_.skillDescLabels = {
        charge      = chargeDescLabel,
        attackSmall = atkSDescLabel,
        attackBig   = atkBDescLabel,
        defend      = defDescLabel,
    }
    ui_.skillValueLabels = {
        charge      = chargeValLabel,
        attackSmall = atkSValLabel,
        attackBig   = atkBValLabel,
        defend      = defValLabel,
    }
    ui_.skillAnnotLabels = {
        charge      = chargeAnnotLabel,
        attackSmall = atkSAnnotLabel,
        attackBig   = atkBAnnotLabel,
        defend      = defAnnotLabel,
    }
    ui_.skillGreyOverlays = {
        charge      = chargeGrey,
        attackSmall = atkSGrey,
        attackBig   = atkBGrey,
        defend      = defGrey,
    }

    -- UI 树
    local rootWidget = UI.Panel {
        id = "battleRoot",
        width = "100%", height = "100%",
        backgroundColor = COLORS.bg,
        flexDirection = "column",
        overflow = "hidden",
        children = {
            -- 顶部栏: 手机端左对齐(暂停→乐录→导航), 桌面端右对齐(导航→乐录→暂停)
            UI.Panel {
                id = "topBar",
                flexDirection = "row",
                justifyContent = isMobile_ and "flex-start" or "flex-end",
                alignItems = "center",
                paddingLeft = 12 + safeMargin_,
                paddingRight = isMobile_ and (12 + safeMargin_) or (12 + safeMargin_),
                paddingTop = 6 + safeMargin_,
                paddingBottom = 6,
                height = 44 + safeMargin_, gap = 10, zIndex = 100,
                children = isMobile_ and {
                    -- 手机端顺序: 暂停 → 乐录 → 导航（圆形emoji+花边框）
                    UI.Button {
                        id = "pauseBtn", text = "||",
                        width = 44, height = 44, fontSize = 18, fontWeight = "bold",
                        backgroundColor = battleSC.intentAttackBg,
                        backgroundImage = "image/btn_lace_frame.png", backgroundFit = "fill",
                        imageTint = { GT.accent[1] or 255, GT.accent[2] or 200, GT.accent[3] or 100, 255 },
                        textColor = COLORS.accent,
                        borderRadius = 22, borderWidth = 0,
                        transition = "scale 0.1s easeOut, translateY 0.12s easeOut",
                        onPointerDown = function(ev, self) self:SetStyle({ scale = 0.95 }) end,
                        onPointerUp = function(ev, self) self:SetStyle({ scale = 1.0 }) end,
                        onClick = function() callbacks.onPause() end,
                    },
                    UI.Button {
                        id = "encyclopediaBtn", text = "\u{1F4D6}",
                        width = 44, height = 44, fontSize = 18,
                        backgroundColor = battleSC.intentDefendBg,
                        backgroundImage = "image/btn_lace_frame.png", backgroundFit = "fill",
                        imageTint = { GT.accentDim[1] or 180, GT.accentDim[2] or 180, GT.accentDim[3] or 180, 255 },
                        textColor = COLORS.accentDim,
                        borderRadius = 22, borderWidth = 0,
                        transition = "scale 0.1s easeOut, translateY 0.12s easeOut",
                        onPointerDown = function(ev, self) self:SetStyle({ scale = 0.95 }) end,
                        onPointerUp = function(ev, self) self:SetStyle({ scale = 1.0 }) end,
                        onClick = function() callbacks.onEncyclopedia() end,
                    },
                    UI.Button {
                        id = "navigationBtn", text = "\u{1F9ED}",
                        width = 44, height = 44, fontSize = 18,
                        backgroundColor = battleSC.intentBuffBg,
                        backgroundImage = "image/btn_lace_frame.png", backgroundFit = "fill",
                        imageTint = { GT.accentDim[1] or 180, GT.accentDim[2] or 180, GT.accentDim[3] or 180, 255 },
                        textColor = COLORS.accentDim,
                        borderRadius = 22, borderWidth = 0,
                        transition = "scale 0.1s easeOut, translateY 0.12s easeOut",
                        onPointerDown = function(ev, self) self:SetStyle({ scale = 0.95 }) end,
                        onPointerUp = function(ev, self) self:SetStyle({ scale = 1.0 }) end,
                        onClick = function() if callbacks.onNavigation then callbacks.onNavigation() end end,
                    },
                } or {
                    -- 桌面端顺序: 导航 → 乐录 → 暂停（右对齐，圆形emoji+花边框）
                    UI.Button {
                        id = "navigationBtn", text = "\u{1F9ED}",
                        width = 36, height = 36, fontSize = 16,
                        backgroundColor = battleSC.intentBuffBg,
                        backgroundImage = "image/btn_lace_frame.png", backgroundFit = "fill",
                        imageTint = { GT.accentDim[1] or 180, GT.accentDim[2] or 180, GT.accentDim[3] or 180, 255 },
                        textColor = COLORS.accentDim,
                        borderRadius = 18, borderWidth = 0,
                        transition = "scale 0.1s easeOut, translateY 0.12s easeOut",
                        onPointerEnter = function(ev, self)
                            AudioManager.PlaySFX(SFX.UI_HOVER, 0.25)
                            self:SetStyle({ translateY = -2 })
                        end,
                        onPointerLeave = function(ev, self)
                            self:SetStyle({ translateY = 0, scale = 1.0 })
                        end,
                        onPointerDown = function(ev, self) self:SetStyle({ scale = 0.95 }) end,
                        onPointerUp = function(ev, self) self:SetStyle({ scale = 1.0 }) end,
                        onClick = function() if callbacks.onNavigation then callbacks.onNavigation() end end,
                    },
                    UI.Button {
                        id = "encyclopediaBtn", text = "\u{1F4D6}",
                        width = 36, height = 36, fontSize = 16,
                        backgroundColor = battleSC.intentDefendBg,
                        backgroundImage = "image/btn_lace_frame.png", backgroundFit = "fill",
                        imageTint = { GT.accentDim[1] or 180, GT.accentDim[2] or 180, GT.accentDim[3] or 180, 255 },
                        textColor = COLORS.accentDim,
                        borderRadius = 18, borderWidth = 0,
                        transition = "scale 0.1s easeOut, translateY 0.12s easeOut",
                        onPointerEnter = function(ev, self)
                            AudioManager.PlaySFX(SFX.UI_HOVER, 0.25)
                            self:SetStyle({ translateY = -2 })
                        end,
                        onPointerLeave = function(ev, self)
                            self:SetStyle({ translateY = 0, scale = 1.0 })
                        end,
                        onPointerDown = function(ev, self) self:SetStyle({ scale = 0.95 }) end,
                        onPointerUp = function(ev, self) self:SetStyle({ scale = 1.0 }) end,
                        onClick = function() callbacks.onEncyclopedia() end,
                    },
                    UI.Button {
                        id = "pauseBtn", text = "||",
                        width = 36, height = 36, fontSize = 16, fontWeight = "bold",
                        backgroundColor = battleSC.intentAttackBg,
                        backgroundImage = "image/btn_lace_frame.png", backgroundFit = "fill",
                        imageTint = { GT.accent[1] or 255, GT.accent[2] or 200, GT.accent[3] or 100, 255 },
                        textColor = COLORS.accent,
                        borderRadius = 18, borderWidth = 0,
                        transition = "scale 0.1s easeOut, translateY 0.12s easeOut",
                        onPointerEnter = function(ev, self)
                            AudioManager.PlaySFX(SFX.UI_HOVER, 0.25)
                            self:SetStyle({ translateY = -2 })
                        end,
                        onPointerLeave = function(ev, self)
                            self:SetStyle({ translateY = 0, scale = 1.0 })
                        end,
                        onPointerDown = function(ev, self) self:SetStyle({ scale = 0.95 }) end,
                        onPointerUp = function(ev, self) self:SetStyle({ scale = 1.0 }) end,
                        onClick = function() callbacks.onPause() end,
                    },
                },
            },

            -- 舞台区域
            UI.Panel {
                id = "stageContainer",
                flexGrow = 1, flexBasis = 0,
                position = "relative", overflow = "hidden",
                transition = "translateX 0.05s easeOut, translateY 0.05s easeOut",
                children = {
                    -- 战斗背景图片（按敌人切换）
                    UI.Panel {
                        id = "stageBgImage",
                        position = "absolute", top = 0, left = 0, right = 0, bottom = 0,
                        zIndex = 0,
                        backgroundImage = battle_.enemyData and battle_.enemyData.battleBg or nil,
                        backgroundFit = "cover",
                        backgroundPosition = "center",
                    },
                    -- NanoVG 特效叠加层
                    UI.Panel {
                        position = "absolute", top = 0, left = 0, right = 0, bottom = 0,
                        zIndex = 1, children = { ui_.stageBg },
                    },
                    -- 音波律动叠加层（V3 全场景模式，夹在背景和前景之间）
                    ui_.rhythmTrack and UI.Panel {
                        id = "rhythmOverlay",
                        position = "absolute", top = 0, left = 0, right = 0, bottom = 0,
                        zIndex = 20, pointerEvents = "none",
                        children = { ui_.rhythmTrack },
                    } or nil,
                    -- 玩家阴影
                    UI.Panel {
                        position = "absolute", left = "8%", bottom = "10%",
                        width = "16%", height = 16, borderRadius = 100,
                        backgroundColor = COLORS.shadowPlayer, zIndex = 5,
                    },
                    -- 玩家立绘（容器比例匹配512x1024=1:2，contain完美填充无边缘伪影）
                    UI.Panel {
                        id = "playerPortrait",
                        position = "absolute", left = "11%", bottom = "1%",
                        height = UIEditOverlay.GetProp("battle_player_portrait", "height", 75, enemyCtx) .. "%",
                        aspectRatio = 1/2,
                        backgroundImage = PortraitData.Hero,
                        backgroundFit = "contain",
                        zIndex = 10,
                        translateX = UIEditOverlay.GetProp("battle_player_portrait", "translateX", 0, enemyCtx),
                        translateY = UIEditOverlay.GetProp("battle_player_portrait", "translateY", 0, enemyCtx),
                        transition = "opacity 0.15s easeOut, scale 0.15s easeOut, translateX 0.12s easeOut, translateY 0.12s easeOut",
                    },
                    -- 玩家名+节奏感(HP)+蓄力
                    UI.Panel {
                        id = "playerInfoPanel",
                        position = "absolute", left = "2%", bottom = "1%",
                        width = "28%", zIndex = 15,
                        alignItems = "center", gap = 3,
                        translateX = UIEditOverlay.GetProp("battle_player_info", "translateX", 0, enemyCtx),
                        translateY = UIEditOverlay.GetProp("battle_player_info", "translateY", 0, enemyCtx),
                        children = {
                            UI.Label {
                                id = "playerNameLabel",
                                text = T("battle_ui.player_name"), fontSize = FSC.Get("battle.player_name").size,
                                fontFamily = FSC.Get("battle.player_name").face,
                                fontColor = COLORS.accent, fontWeight = "bold",
                                whiteSpace = "nowrap",
                            },
                            UI.Panel {
                                flexDirection = "row", alignItems = "center", gap = 4, width = "100%",
                                children = {
                                    UI.Panel {
                                        flexGrow = 1, height = 12,
                                        backgroundColor = GT.hpBarBg, borderRadius = 6,
                                        overflow = "hidden", position = "relative",
                                        children = {
                                            UI.Panel {
                                                id = "playerHp_fill",
                                                width = "100%", height = "100%",
                                                backgroundColor = COLORS.hpPlayer,
                                                borderRadius = 6,
                                                transition = "width 0.3s easeOut",
                                            },
                                            -- 护盾条 (蓝色覆盖层)
                                            UI.Panel {
                                                id = "playerShield_fill",
                                                position = "absolute", top = 0, left = 0,
                                                width = "0%", height = "100%",
                                                backgroundColor = GT.hpShield,
                                                borderRadius = 6, opacity = 0,
                                                transition = "width 0.3s easeOut, opacity 0.2s easeOut",
                                            },
                                        },
                                    },
                                    UI.Label {
                                        id = "playerHp_text", text = "80/80",
                                        fontSize = FSC.Get("battle.hp").size, fontFamily = FSC.Get("battle.hp").face,
                                        fontColor = COLORS.textPrimary,
                                        whiteSpace = "nowrap",
                                    },
                                },
                            },
                            pChargePanel,
                        },
                    },
                    -- 敌方阴影
                    UI.Panel {
                        position = "absolute", right = "8%", bottom = "10%",
                        width = "16%", height = 16, borderRadius = 100,
                        backgroundColor = battleSC.enemyDamageBg, zIndex = 5,
                    },
                    -- 敌方装备图标面板（非教程战斗用空槽模式，等轮盘动画填充）
                    BattleUIBuilder._BuildEnemyLoadoutPanel(battle_, not battle_.isTutorial),
                    -- 玩家装备图标面板（非教程战斗用空槽模式，等轮盘动画填充）
                    BattleUIBuilder._BuildPlayerLoadoutPanel(battle_, not battle_.isTutorial),
                    -- 敌方立绘（容器比例匹配512x1024=1:2，contain完美填充无边缘伪影）
                    UI.Panel {
                        id = "enemyPortrait",
                        position = "absolute", right = "11%",
                        bottom = (14 + (battle_.enemyPortraitOffset or 0)) .. "%",
                        height = UIEditOverlay.GetProp("battle_enemy_portrait", "height", 70, enemyCtx) .. "%",
                        aspectRatio = 1/2,
                        backgroundImage = battle_.enemyPortrait,
                        backgroundFit = "contain",
                        zIndex = 10,
                        translateX = UIEditOverlay.GetProp("battle_enemy_portrait", "translateX", 0, enemyCtx),
                        translateY = UIEditOverlay.GetProp("battle_enemy_portrait", "translateY", 0, enemyCtx),
                        transition = "opacity 0.15s easeOut, scale 0.15s easeOut, translateX 0.12s easeOut, translateY 0.12s easeOut",
                    },
                    -- 敌方名+节奏感(HP)+蓄力+意图
                    UI.Panel {
                        id = "enemyInfoPanel",
                        position = "absolute", right = "2%", bottom = "1%",
                        width = "28%", zIndex = 15,
                        alignItems = "center", gap = 3,
                        translateX = UIEditOverlay.GetProp("battle_enemy_info", "translateX", 0, enemyCtx),
                        translateY = UIEditOverlay.GetProp("battle_enemy_info", "translateY", 0, enemyCtx),
                        children = {
                            UI.Label {
                                id = "enemyNameLabel",
                                text = eData.name .. (battle_.enemyGender == "m" and " ♂" or battle_.enemyGender == "f" and " ♀" or ""),
                                fontSize = FSC.Get("battle.enemy_name").size,
                                fontFamily = FSC.Get("battle.enemy_name").face,
                                fontColor = COLORS.hpEnemy, fontWeight = "bold",
                                whiteSpace = "nowrap",
                            },
                            UI.Panel {
                                flexDirection = "row", alignItems = "center", gap = 4, width = "100%",
                                children = {
                                    UI.Panel {
                                        flexGrow = 1, height = 12,
                                        backgroundColor = GT.hpBarBg, borderRadius = 6,
                                        overflow = "hidden",
                                        children = {
                                            UI.Panel {
                                                id = "enemyHp_fill",
                                                width = "100%", height = "100%",
                                                backgroundColor = COLORS.hpEnemy,
                                                borderRadius = 6,
                                                transition = "width 0.3s easeOut",
                                            },
                                        },
                                    },
                                    UI.Label {
                                        id = "enemyHp_text", text = eData.hp .. "/" .. eData.hp,
                                        fontSize = FSC.Get("battle.hp").size, fontFamily = FSC.Get("battle.hp").face,
                                        fontColor = COLORS.textPrimary,
                                        whiteSpace = "nowrap",
                                    },
                                },
                            },
                            eChargePanel,
                        },
                    },
                    -- 意图 badge（独立 absolute 元素，显示在敌方头顶）
                    UI.Panel {
                        id = "intentBadge",
                        position = "absolute", right = "11%", top = "20%",
                        zIndex = 16,
                        translateX = UIEditOverlay.GetProp("battle_intent", "translateX", 0, enemyCtx),
                        translateY = UIEditOverlay.GetProp("battle_intent", "translateY", 0, enemyCtx),
                        scale = UIEditOverlay.GetProp("battle_intent", "scale", 1.0, enemyCtx),
                        flexDirection = "row", alignItems = "center", justifyContent = "center",
                        gap = 6, paddingHorizontal = 12, paddingVertical = 5,
                        backgroundColor = GT.transparent,
                        borderRadius = 10, borderWidth = 1,
                        borderColor = GT.withAlpha(GT.gold, 80),
                        overflow = "hidden",
                        children = {
                            -- DMPanel 纹理背景
                            DMPanel {
                                configKey = "battle.skillPanel",
                                position = "absolute", top = 0, left = 0, right = 0, bottom = 0,
                                pointerEvents = "none",
                                zIndex = 0,
                            },
                            -- 图标容器：问号和技能图标叠放，初始 width=0 不占位
                            UI.Panel {
                                id = "intentIconBox",
                                width = 0, height = 22, position = "relative",
                                overflow = "hidden",
                                children = {
                                    UI.Label {
                                        id = "intentIconUnknown", text = "?",
                                        position = "absolute", top = 0, left = 0, width = 22, height = 22,
                                        fontSize = 18, fontFamily = FSC.Get("battle.intent").face,
                                        fontColor = GT.textSecondary, fontWeight = "bold",
                                        textAlign = "center",
                                        transition = "opacity 0.15s easeOut",
                                    },
                                    UI.Panel {
                                        id = "intentIcon",
                                        position = "absolute", top = 0, left = 0, width = 22, height = 22,
                                        backgroundFit = "contain",
                                        opacity = 0,
                                        transition = "opacity 0.15s easeOut",
                                    },
                                },
                            },
                            UI.Label {
                                id = "intentLabel", text = T("battle_ui.enemy_intent_unknown"),
                                fontSize = FSC.Get("battle.intent").size, fontFamily = FSC.Get("battle.intent").face,
                                fontColor = COLORS.gold, fontWeight = "bold",
                                whiteSpace = "nowrap",
                            },
                        },
                    },
                    -- 反馈文字已合并到 BattleLogWidget（最新行大字显示）
                    -- 浮动数字 (B6-2)
                    UI.Panel {
                        position = "absolute", top = 0, left = 0, right = 0, bottom = 0,
                        zIndex = 25, pointerEvents = "none",
                        children = { ui_.floatingText },
                    },
                    -- 战斗日志（开局叙事用，居中大字样式）
                    ui_.battleLog and UI.Panel {
                        position = "absolute", top = 0, left = 0, right = 0, bottom = 0,
                        zIndex = 30, pointerEvents = "none",
                        children = { ui_.battleLog },
                    } or nil,
                    -- 三区信息系统：左侧公告（玩家）
                    ui_.announceL and UI.Panel {
                        position = "absolute", top = 0, left = 0, right = 0, bottom = 0,
                        zIndex = 27, pointerEvents = "none",
                        children = { ui_.announceL },
                    } or nil,
                    -- 三区信息系统：右侧公告（敌方）
                    ui_.announceR and UI.Panel {
                        position = "absolute", top = 0, left = 0, right = 0, bottom = 0,
                        zIndex = 27, pointerEvents = "none",
                        children = { ui_.announceR },
                    } or nil,
                    -- 三区信息系统：中央状态栏
                    ui_.statusBar and UI.Panel {
                        position = "absolute", top = 0, left = 0, right = 0, bottom = 0,
                        zIndex = 27, pointerEvents = "none",
                        children = { ui_.statusBar },
                    } or nil,
                    -- 粒子
                    UI.Panel {
                        position = "absolute", top = 0, left = 0, right = 0, bottom = 0,
                        zIndex = 30, pointerEvents = "none",
                        children = { ui_.particleWidget },
                    },
                },
            },

            -- 底部音游区（DMPanel 纹理背景 + 半透明覆盖）
            UI.Panel {
                id = "rhythmZone",
                height = "42%", flexShrink = 0,
                backgroundColor = GT.transparent,
                borderRadius = { 16, 16, 0, 0 },
                borderWidth = 1,
                borderColor = GT.withAlpha(GT.accent, 50),
                boxShadow = {
                    { x = 0, y = -3, blur = 18, spread = 0, color = GT.withAlpha(GT.gold, 18) },  -- 舞台金色微辉
                },
                paddingHorizontal = 16, paddingVertical = 6,
                gap = 4, alignItems = "center",
                overflow = "hidden",
                position = "relative",
                children = {
                    -- DMPanel 纹理背景层（absolute 铺满，不参与 Flex 布局）
                    (function()
                        ui_.infoBarDM = DMPanel {
                            configKey = "battle.infoBar",
                            position = "absolute", top = 0, left = 0, right = 0, bottom = 0,
                            pointerEvents = "none",
                            zIndex = 0,
                        }
                        return ui_.infoBarDM
                    end)(),
                    -- 信息行
                    UI.Panel {
                        flexDirection = "row", justifyContent = "space-between",
                        alignItems = "center",
                        width = "100%",
                        children = {
                            -- 回合标签
                            UI.Label {
                                id = "roundLabel", text = T("battle_ui.round_label", { round = 1 }),
                                fontSize = FSC.Get("battle.round").size, fontFamily = FSC.Get("battle.round").face,
                                fontColor = COLORS.accent, fontWeight = "bold",
                                whiteSpace = "nowrap",
                            },
                            UI.Label {
                                id = "rhythmLabel", text = T("battle_ui.wait_start"),
                                fontSize = FSC.Get("battle.rhythm_label").size, fontFamily = FSC.Get("battle.rhythm_label").face,
                                fontColor = COLORS.textSecondary,
                                whiteSpace = "nowrap",
                            },
                            -- 阶段标签
                            UI.Label {
                                id = "phaseLabel", text = T("battle_ui.phase_prep"),
                                fontSize = FSC.Get("battle.phase").size, fontFamily = FSC.Get("battle.phase").face,
                                fontColor = COLORS.textSecondary,
                                whiteSpace = "nowrap",
                            },
                        },
                    },
                    -- 节拍轨道已移至 stageContainer 作为全场景叠加层
                    -- 技能按钮行 + 跟拍按钮（手机/电脑分别布局）
                    -- 顺序统一改为: 音、静、[跟拍]、奏、鸣
                    isMobile_ and
                    -- ======== 手机端: 占位（技能区改用 absolute 定位，避免 overflow 裁剪点击） ========
                    UI.Panel { id = "skillZonePlaceholder", height = M.skillContainerMinH }
                    or
                    -- ======== 电脑端: 左2 + 跟拍 + 右2 居中 ========
                    UI.Panel {
                        id = "skillZone",
                        flexDirection = "row", justifyContent = "center",
                        alignItems = "flex-start", gap = M.skillGap, paddingTop = 2,
                        translateX = UIEditOverlay.GetProp("battle_skill_zone", "translateX", 0, enemyCtx),
                        translateY = UIEditOverlay.GetProp("battle_skill_zone", "translateY", 0, enemyCtx),
                        -- 顺序: 音、静、跟拍、奏、鸣
                        children = { chargeCtn, defCtn, ui_.rhythmContainer, atkSCtn, atkBCtn },
                    },
                },
            },
        },
    }

    -- 手机/平板: 技能区 + 跟拍按钮都用 absolute 定位（避免 overflow 裁剪点击区域）
    if isMobile_ then
        local swapped = Settings.GetSwapHands()
        -- swapHands=false (默认): 左跟拍, 右技能
        -- swapHands=true  (原始): 左技能, 右跟拍

        local skillBottom = math.max(16, safeMargin_) + 27
        local edgeMargin = 86 + safeMargin_
        local skillZoneProps = {
            id = "skillZone",
            position = "absolute",
            bottom = UIEditOverlay.GetProp("battle_skill_zone", "bottom", skillBottom, enemyCtx),
            zIndex = 50,
            flexDirection = "row", alignItems = "flex-start", gap = M.skillGap,
            translateX = UIEditOverlay.GetProp("battle_skill_zone", "translateX", 0, enemyCtx),
            translateY = UIEditOverlay.GetProp("battle_skill_zone", "translateY", 0, enemyCtx),
            children = { chargeCtn, defCtn, atkSCtn, atkBCtn },
        }
        if swapped then
            -- 原始布局: 技能在左
            skillZoneProps.left = UIEditOverlay.GetProp("battle_skill_zone", "left", edgeMargin, enemyCtx)
        else
            -- 新默认: 技能在右
            skillZoneProps.right = UIEditOverlay.GetProp("battle_skill_zone", "right", edgeMargin, enemyCtx)
        end
        rootWidget:AddChild(UI.Panel(skillZoneProps))

        local rhythmBottom = math.max(16, safeMargin_) + 20
        local rhythmEdge = math.max(16, safeMargin_) + 20
        local rhythmBtnProps = {
            id = "rhythmBtnContainer",
            position = "absolute",
            bottom = UIEditOverlay.GetProp("battle_rhythm_btn", "bottom", rhythmBottom, enemyCtx),
            zIndex = 50,
            translateX = UIEditOverlay.GetProp("battle_rhythm_btn", "translateX", 0, enemyCtx),
            translateY = UIEditOverlay.GetProp("battle_rhythm_btn", "translateY", 0, enemyCtx),
            scale = UIEditOverlay.GetProp("battle_rhythm_btn", "scale", 1.0, enemyCtx),
            children = { ui_.rhythmContainer },
        }
        if swapped then
            -- 原始布局: 跟拍在右
            rhythmBtnProps.right = UIEditOverlay.GetProp("battle_rhythm_btn", "right", rhythmEdge, enemyCtx)
        else
            -- 新默认: 跟拍在左
            rhythmBtnProps.left = UIEditOverlay.GetProp("battle_rhythm_btn", "left", rhythmEdge, enemyCtx)
        end
        rootWidget:AddChild(UI.Panel(rhythmBtnProps))

        -- 手机端教程标签：跟拍按钮旁边
        local tutBottom = rhythmBottom - 5
        local tutProps = {
            id = "tutorialContainer",
            position = "absolute",
            bottom = tutBottom,
            zIndex = 50,
            pointerEvents = "none",
            children = { ui_.tutorialLabel },
        }
        if swapped then
            tutProps.right = rhythmEdge + M.rhythmFrameSize + 50
        else
            tutProps.left = rhythmEdge + M.rhythmFrameSize + 50
        end
        rootWidget:AddChild(UI.Panel(tutProps))
    else
        -- 桌面端教程标签：挂在 rootWidget 上 absolute 定位
        -- 位置：跟拍键中心(=屏幕水平中心)，左移 1/2 跟拍键宽 + 50，底部对齐
        rootWidget:AddChild(UI.Panel {
            id = "tutorialContainer",
            position = "absolute",
            bottom = 44,
            right = "50%",
            translateX = -(M.rhythmFrameSize / 2 + 50),  -- 向左偏移，到左侧技能按钮附近
            zIndex = 60,
            pointerEvents = "none",
            children = { ui_.tutorialLabel },
        })
    end

    return rootWidget
end

-- ============================================================================
-- 技能按钮 bounce 动画（键盘/点击通用）
-- ============================================================================

--- 技能帧发光色（与 BattleUIUpdater.FRAME_COLORS 一致）
local BOUNCE_GLOW = {
    charge      = { GT.accent[1], GT.accent[2], GT.accent[3] },
    attackSmall = { 255, 136, 136 },
    attackBig   = { 255, 68, 68 },
    defend      = { 68, 136, 255 },
}

--- 触发技能按钮 bounce 动画（无论键盘还是触控/鼠标）
---@param action string 行动ID (charge/defend/attackSmall/attackBig)
---@param ui_ table UI引用表
function BattleUIBuilder.TriggerSkillBounce(action, ui_)
    -- 已在 bounce 中（OnPointerDown 先触发的情况），跳过
    if BattleUIBuilder.skillBounceTimers_ and BattleUIBuilder.skillBounceTimers_[action] then
        return
    end
    local btn = ui_.skillBtns and ui_.skillBtns[action]
    if not btn then return end
    local frame = ui_.skillFrames and ui_.skillFrames[action]
    local gc = BOUNCE_GLOW[action]

    -- 按钮缩小
    btn:SetStyle({ scale = 0.85 })
    -- 框缩小 + 发光
    if frame then
        frame:Animate(nil)
        if gc then
            frame:SetStyle({
                scale = 0.92,
                boxShadow = {
                    { x = 0, y = 0, blur = 12, spread = 2, color = { gc[1], gc[2], gc[3], 120 } },
                },
            })
        end
    end
    -- 设置 bounceTimer，由 BattleScreenV2 Update 统一恢复
    if not BattleUIBuilder.skillBounceTimers_ then
        BattleUIBuilder.skillBounceTimers_ = {}
    end
    BattleUIBuilder.skillBounceTimers_[action] = 0.12
end

-- ============================================================================
-- 装备图标工厂 → 已提取到 battle.BattleLoadoutIcons
-- ClearLoadoutIconRegistry / _BuildEnemyLoadoutPanel / _BuildPlayerLoadoutPanel
-- 通过代理挂载（见文件顶部）
-- ============================================================================

return BattleUIBuilder

