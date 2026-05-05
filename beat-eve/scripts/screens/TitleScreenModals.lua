-- ============================================================================
-- TitleScreenModals - 标题界面弹窗工厂
-- 从 TitleScreen.lua 提取的弹窗创建函数
-- ============================================================================

local UI = require("urhox-libs/UI")
local GT = require("core.GameTheme")
local Settings = require("core.Settings")
local PauseMenu = require("widgets.PauseMenu")
local ModalGlow = require("ui.ModalGlow")
local MaterialEditOverlay = require("widgets.MaterialEditOverlay")

local M = {}

-- ============================================================================
-- 规则弹窗
-- ============================================================================
function M.CreateRuleModal()
    local textColor = GT.textLight
    local headColor = GT.accent

    local function Section(title, lines)
        local children = {
            UI.Label { text = title, fontSize = 16, fontFamily = "display", fontColor = headColor, fontWeight = "bold", marginTop = 8 },
        }
        for _, line in ipairs(lines) do
            table.insert(children, UI.Label {
                text = line, fontSize = 13, fontFamily = "fangsong", fontColor = textColor, marginTop = 2,
            })
        end
        return UI.Panel { gap = 2, width = "100%", children = children }
    end

    local ruleModal = UI.Modal {
        title = "游戏规则",
        size = Settings.ModalSize("fullscreen"),
        children = {
            UI.ScrollView {
                gap = 6, width = "100%",
                flexGrow = 1, flexShrink = 1, flexBasis = 0,
                scrollY = true, bounces = false,
                paddingHorizontal = 8, paddingVertical = 4,
                children = {
                    Section("核心玩法", {
                        "每回合4拍: 拍1~3跟拍, 拍4选行动。",
                        "跟拍允许1次miss, 2次及以上则跳过行动。",
                        "初始乐器「老师送的电吉他」额外+1容错(允许2次miss)。",
                    }),
                    Section("四个行动", {
                        "音(蓄力): 蓄力+1, 上限3层, 不消耗蓄力。",
                        "奏(轻击): 消耗1层蓄力, 造成伤害。",
                        "鸣(重击): 消耗2层蓄力, 造成大量伤害。",
                        "静(防御): 不消耗蓄力, 获得护盾吸收伤害。",
                    }),
                    Section("暗牌与意图", {
                        "敌方意图默认隐藏(暗牌), 拍4揭示。",
                    }),
                    Section("跟拍与连击", {
                        "跟拍判定: PERFECT / GOOD / MISS。",
                        "连击(Combo)计算的是连续不miss内perfect的次数, miss将重置。",
                        "敌方也会跟拍, 失败则该回合行动无效。",
                    }),
                    Section("技艺与乐器", {
                        "技艺: 战斗中被动生效, 可叠加增强。",
                        "乐器: 独特装备效果, 不可重复获取。",
                        "详见图鉴页面查看全部说明。",
                    }),
                    UI.Label {
                        text = "读懂节奏, 预判意图, 击败所有敌人!",
                        fontSize = 13, fontFamily = "fangsong", fontColor = GT.goldDim, marginTop = 8,
                    },
                },
            },
        },
    }
    ModalGlow.attach(ruleModal)
    return ruleModal
end

-- ============================================================================
-- 设置弹窗辅助函数
-- ============================================================================
local function MakeVolumeRow(label, initVal, onChangeFunc)
    local pct = math.floor(initVal * 100 + 0.5)
    local valLabel  ---@type Widget
    valLabel = UI.Label {
        text = pct .. "%", fontSize = 12, fontFamily = "impact", fontColor = GT.textLight,
        width = 46, textAlign = "right",
    }
    return UI.Panel {
        flexDirection = "row", alignItems = "center", gap = 8, width = "100%",
        children = {
            UI.Label { text = label, fontSize = 13, fontFamily = "sans", fontColor = GT.accent, width = 50 },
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

--- 百分比滑块行（手机端操作设置用）
local function MakePercentRow(label, initPct, min, max, onChange)
    local valLabel = UI.Label {
        text = initPct .. "%", fontSize = 12, fontFamily = "impact", fontColor = GT.textLight,
        width = 46, textAlign = "right",
    }
    return UI.Panel {
        flexDirection = "row", alignItems = "center", gap = 8, width = "100%",
        children = {
            UI.Label { text = label, fontSize = 13, fontFamily = "sans", fontColor = GT.accent, width = 70 },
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

-- ============================================================================
-- 设置弹窗
-- ============================================================================
--- @param matEditBtn Widget|nil 材质编辑按钮（GM模式）
--- @param root Widget|nil 屏幕根节点（用于挂载校准 overlay）
function M.CreateSettingsModal(matEditBtn, root)
    local settingsItems = {}

    -- [0] 材质编辑按钮（嵌入面板顶部，仅GM模式有）— 参考 PauseMenu.CreateModal
    if matEditBtn then
        matEditBtn:SetStyle({
            position = "relative",
            right = 0, bottom = 0, top = 0, left = 0,
            alignSelf = "flex-end",
            marginBottom = 4,
        })
        table.insert(settingsItems, matEditBtn)
    end

    table.insert(settingsItems, PauseMenu.CreateVolumePanel())

    -- [1.5] 延迟校准按钮
    local settingsModal  -- forward declaration for closure
    if root then
        table.insert(settingsItems, PauseMenu.CreateCalibrationButton(function()
            print("[TitleModals] Calibration button clicked, closing settingsModal")
            if settingsModal then settingsModal:Close() end
            PauseMenu.LaunchCalibration(root, function()
                print("[TitleModals] Calibration onDone, reopening settingsModal")
                if settingsModal then
                    settingsModal:Open()
                    print("[TitleModals] settingsModal:Open() called, isOpen_=" .. tostring(settingsModal.isOpen_)
                        .. " animProgress_=" .. tostring(settingsModal.animProgress_))
                else
                    print("[TitleModals] settingsModal is nil, cannot reopen!")
                end
            end)
        end))
    end

    table.insert(settingsItems, PauseMenu.CreateDisplayPanel())

    -- 手机端操作设置
    local mobilePanel = PauseMenu.CreateMobileControlPanel()
    if mobilePanel then
        table.insert(settingsItems, mobilePanel)
    end

    -- PC端键位设置
    local keyBindPanel = PauseMenu.CreateKeyBindPanel()
    if keyBindPanel then
        table.insert(settingsItems, keyBindPanel)
    end

    local settingsScrollView = UI.ScrollView {
        flex = 1,
        scrollY = true, bounces = false,
        maxHeight = 500,
        children = {
            UI.Panel {
                gap = 12, alignItems = "center", width = "100%",
                paddingBottom = 20,
                children = settingsItems,
            },
        },
    }

    settingsModal = UI.Modal {
        title = "设置",
        size = "lg",
        children = { settingsScrollView },
        onClose = function()
            -- 注意：不销毁 editHost_/matEditBtn_，它们在屏幕生命周期内持续存在
            -- （editHost_ 是 pointerEvents=none 的纯面板宿主，matEditBtn_ 随 Modal 隐藏）
            -- 仅关闭可能打开的 MaterialEditOverlay
            if MaterialEditOverlay.IsOpen and MaterialEditOverlay.IsOpen() then
                MaterialEditOverlay.Close()
            end
        end,
    }
    -- wheel 事件转发到 ScrollView（Modal contentContainer 不在 ScrollView parent chain 上）
    settingsModal.OnWheel = function(self, dx, dy)
        settingsScrollView:OnWheel(dx, dy)
    end

    PauseMenu.ApplyDMBackground(settingsModal)
    ModalGlow.attach(settingsModal, {
        borderColor = { 0, 0, 0, 0 },
        borderWidth = 0,
    })
    return settingsModal
end

return M
