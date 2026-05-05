-- ============================================================================
-- RestScreen - 录音房界面
-- 二选一: A) 休息 最大HP+12+20%回复  B) 练习 随机技艺+基本功(攻+2或防+2)
-- ============================================================================

local UI = require("urhox-libs/UI")
local ScreenManager = require("core.ScreenManager")
local GameRun = require("core.GameRun")
local AudioManager = require("core.AudioManager")
local SeedManager = require("core.SeedManager")
local LootUtils = require("utils.LootUtils")
local PauseMenu = require("widgets.PauseMenu")
local EncyclopediaModal = require("widgets.EncyclopediaModal")
local NavigationOverlay = require("widgets.NavigationOverlay")
local Settings = require("core.Settings")

local UIEditOverlay = require("widgets.UIEditOverlay")
local MaterialEditOverlay = require("widgets.MaterialEditOverlay")
local RarityStyle = require("ui.RarityStyle")
local LootBeam = require("ui.LootBeam")
local GT = require("core.GameTheme")
local DMPanel = require("widgets.DMPanel")
local FSC = require("core.FontStyleConfig")

FSC.RegisterBatch({
    ["rest.title"]          = { "display", 24 },
    ["rest.btn_label"]      = { "sans", 18 },
    ["rest.btn_desc"]       = { "impact", 13 },
    ["rest.result_title"]   = { "sans", 18 },
    ["rest.result_desc"]    = { "impact", 14 },
    ["rest.result_value"]   = { "impact", 20 },
    ["rest.preview_label"]  = { "sans", 13 },
    ["rest.continue_btn"]   = { "sans", 14 },
})

local SFX = AudioManager.SFX

local RestScreen = {}
local encBtn_ = nil  -- 乐录按钮引用（流光吸收目标）
local matEditBtn_ = nil



local function uiProp(elementId, prop, default)
    return UIEditOverlay.GetProp(elementId, prop, default)
end

---@type Widget|nil
local root_ = nil
local chosen_ = false        -- 是否已做选择
local resultTimer_ = 0       -- 结果展示倒计时
local params_ = nil
local bgWidget_ = nil
local pendingLootBeam_ = nil -- 延迟到下一帧触发 LootBeam（等待 resultPanel 布局计算完成）
local resultPanel_ = nil     -- 结果面板引用（用于 LootBeam 发射位置）
local restDM_ = nil       -- 休息按钮 DMPanel 引用（NanoVG 渲染，需显式隐藏）
local practiceDM_ = nil   -- 练习按钮 DMPanel 引用
local resultDM_ = nil     -- 结果卡 DMPanel 引用

-- 颜色（来自 GameTheme 统一管理）
local COLORS = GT.screenColors("rest")

-- ============================================================================
-- Create
-- ============================================================================

function RestScreen.Create(params)
    print("[RestScreen] Create")
    params_ = params or {}
    chosen_ = false
    resultTimer_ = 0

    local hp = GameRun.Get("playerHp") or 80
    local maxHp = GameRun.Get("maxPlayerHp") or 80
    local fundAtk = GameRun.GetFundamentalAtk()
    local fundDef = GameRun.GetFundamentalDef()

    -- 结果面板引用（带 DMPanel 背景）
    resultDM_ = DMPanel {
        configKey = "rest.resultCard",
        position = "absolute", left = 0, top = 0,
        width = "100%", height = "100%",
        pointerEvents = "none",
        visibility = "hidden",  -- 初始隐藏：父级 display:none 不阻止 NanoVG 渲染
    }
    local resultPanel = UI.Panel {
        id = "resultPanel",
        width = "33%",
        minWidth = 200,
        alignItems = "center",
        gap = 8,
        paddingVertical = 12,
        paddingHorizontal = 10,
        opacity = 0,
        display = "none",
        transition = "opacity 0.4s easeOut",
        overflow = "hidden",
        borderRadius = 10,
        borderWidth = 1,
        borderColor = COLORS.practiceBtnBorder,
        zIndex = 1,  -- 必须高于 overlay mask(zIndex=0)，否则不稳定排序可能导致遮罩覆盖内容
        children = { resultDM_ },
    }

    resultPanel_ = resultPanel  -- 保存引用用于 LootBeam 发射位置

    -- 选项按钮容器
    local optionsPanel = UI.Panel {
        id = "optionsPanel",
        width = "100%",
        gap = 12,
        paddingHorizontal = 24,
        alignItems = "center",
        transition = "opacity 0.3s easeOut",
        zIndex = 1,  -- 必须高于 overlay mask(zIndex=0)，否则不稳定排序可能导致遮罩覆盖内容
    }

    -- 选项A: 休息（最大HP+12 + 回复20%新最大HP）
    local newMaxHpPreview = maxHp + 12
    local healAmount = math.floor(newMaxHpPreview * 0.2)
    local previewHp = math.min(hp + healAmount, newMaxHpPreview)

    local btnRest = UI.Button {
        text = "",
        variant = "ghost",
        width = "85%",
        height = 80,
        backgroundColor = COLORS.healBtnBg,
        hoverBackgroundColor = { 0, 0, 0, 0 },
        pressedBackgroundColor = { 0, 0, 0, 0 },
        borderWidth = 1.5,
        borderColor = COLORS.healBtnBorder,
        borderRadius = 12,
        overflow = "hidden",
        boxShadow = {
            { x = 0, y = 0, blur = 12, spread = 2, color = GT.withAlpha(COLORS.btnGlow, 100) },
        },
        onClick = function()
            if chosen_ then return end
            chosen_ = true
            -- 立即标记节点完成，防止保存退出后可重复进入
            GameRun.MarkNodeCompleted(params_.mapNodeId, params_.mapLayer)
            AudioManager.PlaySFX(SFX.HEAL, 0.6)

            -- 最大HP+12
            GameRun.ChangeMaxHp(12)
            local state = GameRun.GetState()
            local finalMaxHp = state.maxPlayerHp
            -- 回复20%新最大HP
            local heal = math.floor(finalMaxHp * 0.2)
            state.playerHp = math.min(state.playerHp + heal, finalMaxHp)
            local newHp = state.playerHp

            -- 隐藏选项（visibility:hidden 保留布局空间，避免标题上移）
            optionsPanel:SetStyle({ opacity = 0, visibility = "hidden" })
            -- DMPanel（NanoVG 渲染）：visibility:hidden 使 renderWidgetTree 跳过渲染
            if restDM_ then restDM_:SetStyle({ visibility = "hidden" }) end
            if practiceDM_ then practiceDM_:SetStyle({ visibility = "hidden" }) end

            -- 显示结果
            if resultDM_ then resultDM_:SetStyle({ visibility = "visible" }) end
            resultPanel:AddChild(FSC.Label("rest.result_title", {
                text = T("rest.result_rest"),
                fontColor = COLORS.accent, fontWeight = "bold",
            }))
            resultPanel:AddChild(FSC.Label("rest.result_value", {
                text = T("rest.result_heal", { heal = heal }),
                fontColor = COLORS.healGreen, fontWeight = "bold",
            }))
            resultPanel:AddChild(FSC.Label("rest.result_desc", {
                text = T("rest.result_hp", { hp = newHp, maxHp = finalMaxHp }),
                fontColor = COLORS.textSecondary,
            }))
            resultPanel:SetStyle({ display = "flex", opacity = 1 })
            resultTimer_ = 2.0
        end,
    }

    -- 休息按钮内容用 Panel 布局
    -- DM 纹理背景
    restDM_ = DMPanel {
        configKey = "rest.restButton",
        position = "absolute", left = 0, top = 0,
        width = "100%", height = "100%",
        pointerEvents = "none",
    }
    btnRest:AddChild(restDM_)
    btnRest:AddChild(UI.Panel {
        position = "absolute", left = 0, top = 0,
        width = "100%", height = "100%",
        alignItems = "center", justifyContent = "center", gap = 4,
        pointerEvents = "none",
        children = {
            FSC.Label("rest.btn_label", {
                text = T("rest.btn_rest"),
                fontColor = COLORS.healGreen, fontWeight = "bold",
                pointerEvents = "none",
            }),
            FSC.Label("rest.btn_desc", {
                text = T("rest.rest_preview", { heal = healAmount, hp = hp, maxHp = maxHp, newHp = previewHp, newMaxHp = newMaxHpPreview }),
                fontColor = { 210, 205, 225, 255 },
                pointerEvents = "none",
            }),
        },
    })

    -- 选项B: 练习（随机技艺 + 基本功攻+2或防+2）
    local btnPractice = UI.Button {
        text = "",
        variant = "ghost",
        width = "85%",
        height = 80,
        backgroundColor = COLORS.practiceBtnBg,
        hoverBackgroundColor = { 0, 0, 0, 0 },
        pressedBackgroundColor = { 0, 0, 0, 0 },
        borderWidth = 1.5,
        borderColor = COLORS.practiceBtnBorder,
        borderRadius = 12,
        overflow = "hidden",
        boxShadow = {
            { x = 0, y = 0, blur = 12, spread = 2, color = GT.withAlpha(COLORS.btnGlow, 100) },
        },
        onClick = function()
            if chosen_ then return end
            chosen_ = true
            -- 立即标记节点完成，防止保存退出后可重复进入
            GameRun.MarkNodeCompleted(params_.mapNodeId, params_.mapLayer)
            AudioManager.PlaySFX(SFX.SKILL_ACQUIRE, 0.65)

            -- 1) 获得随机入门技艺
            local skillDef = LootUtils.RollBeginnerSkill()
            local skillName = nil
            if skillDef then
                GameRun.AddSkill(skillDef.id)
                skillName = skillDef.name
                -- 流光吸收效果：延迟到 resultPanel 显示并完成布局后触发
                if root_ and encBtn_ then
                    local tc = RarityStyle.getColor(skillDef.tier or "beginner")
                    pendingLootBeam_ = { color = tc }
                end
            end

            -- 2) 随机决定+攻还是+防
            local roll = SeedManager.Random("event", 1, 2)
            local fundLabel
            if roll == 1 then
                GameRun.AddFundamentalAtk(2)
                fundLabel = T("rest.fund_atk")
            else
                GameRun.AddFundamentalDef(2)
                fundLabel = T("rest.fund_def")
            end

            -- 隐藏选项（visibility:hidden 保留布局空间，避免标题上移）
            optionsPanel:SetStyle({ opacity = 0, visibility = "hidden" })
            -- DMPanel（NanoVG 渲染）：visibility:hidden 使 renderWidgetTree 跳过渲染
            if restDM_ then restDM_:SetStyle({ visibility = "hidden" }) end
            if practiceDM_ then practiceDM_:SetStyle({ visibility = "hidden" }) end

            -- 显示结果 — 练习结果卡根据技艺品质动态变色
            if resultDM_ and skillDef then
                -- 品质 → 色相映射: beginner=绿(120), advanced=蓝(217), expert=金(31)
                local tierHueMap = { beginner = 120, advanced = 217, expert = 31 }
                local tierBorderHueMap = { beginner = 140, advanced = 220, expert = 40 }
                local tierSatMap = { beginner = 60, advanced = 70, expert = 80 }
                local sTier = skillDef.tier or "beginner"
                local cardHue = tierHueMap[sTier] or 120
                local borderHue = tierBorderHueMap[sTier] or 140
                local borderSat = tierSatMap[sTier] or 60
                -- 动态覆盖 DMPanel 的色彩参数（浅拷贝避免污染 CONFIG 原始表）
                local newOpts = {}
                if resultDM_.dmOpts_ then
                    for k, v in pairs(resultDM_.dmOpts_) do newOpts[k] = v end
                end
                newOpts.hue = cardHue
                newOpts.tpBorderTexTintHue = borderHue
                newOpts.tpBorderTexTintSat = borderSat
                resultDM_.dmOpts_ = newOpts
            end
            if resultDM_ then resultDM_:SetStyle({ visibility = "visible" }) end
            resultPanel:AddChild(FSC.Label("rest.result_title", {
                text = T("rest.result_practice"),
                fontColor = COLORS.skillBlue, fontWeight = "bold",
            }))
            if skillDef then
                local hasIcon = skillDef.icon and #skillDef.icon > 0
                local sTier = skillDef.tier or "beginner"
                local sRarity = RarityStyle.getStyle(sTier, "medium")
                local sTierColor = RarityStyle.getColor(sTier)
                local skillCard = UI.Panel {
                    flexDirection = "row", alignItems = "center", gap = 8,
                    paddingLeft = 10, paddingRight = 14, paddingTop = 8, paddingBottom = 8,
                    borderRadius = 8,
                    borderWidth = sRarity.base.borderWidth,
                    borderColor = sRarity.base.borderColor,
                    boxShadow = sRarity.base.boxShadow,
                    backgroundColor = sRarity.base.backgroundColor,
                    children = {
                        RarityStyle.wrapWithFrame(
                            UI.Panel {
                                width = 36, height = 36,
                                backgroundColor = { sTierColor[1], sTierColor[2], sTierColor[3], 40 },
                                justifyContent = "center", alignItems = "center",
                                backgroundImage = hasIcon and skillDef.icon or nil,
                                backgroundFit = "contain",
                                children = not hasIcon and {
                                    UI.Label { text = "\u{1F3B5}", fontSize = 18 },
                                } or nil,
                            },
                            "skill", sTier, 36
                        ),
                        FSC.Label("rest.result_title", {
                            text = T("rest.result_skill", { name = skillName or "" }),
                            fontColor = { sTierColor[1], sTierColor[2], sTierColor[3], 255 },
                            fontWeight = "bold",
                        }),
                    },
                }
                resultPanel:AddChild(skillCard)
                RarityStyle.applyAnimation(skillCard, sTier, "medium")
            end
            resultPanel:AddChild(FSC.Label("rest.result_title", {
                text = T("rest.fund_label", { label = fundLabel }),
                fontColor = COLORS.textPrimary, fontWeight = "bold",
            }))
            resultPanel:AddChild(FSC.Label("rest.result_desc", {
                text = T("rest.fund_stats", { atk = GameRun.GetFundamentalAtk(), def = GameRun.GetFundamentalDef() }),
                fontColor = COLORS.textSecondary,
            }))
            resultPanel:SetStyle({ display = "flex", opacity = 1 })
            resultTimer_ = 2.5
        end,
    }

    -- DM 纹理背景
    practiceDM_ = DMPanel {
        configKey = "rest.practiceButton",
        position = "absolute", left = 0, top = 0,
        width = "100%", height = "100%",
        pointerEvents = "none",
    }
    btnPractice:AddChild(practiceDM_)
    btnPractice:AddChild(UI.Panel {
        position = "absolute", left = 0, top = 0,
        width = "100%", height = "100%",
        alignItems = "center", justifyContent = "center", gap = 2,
        pointerEvents = "none",
        children = {
            FSC.Label("rest.btn_label", {
                text = T("rest.btn_practice"),
                fontColor = COLORS.skillBlue, fontWeight = "bold",
                pointerEvents = "none",
            }),
            FSC.Label("rest.preview_label", {
                text = T("rest.practice_preview", { atk = fundAtk, def = fundDef }),
                fontColor = { 210, 205, 225, 255 },
                pointerEvents = "none",
            }),
        },
    })

    optionsPanel:AddChild(btnRest)
    optionsPanel:AddChild(btnPractice)

    bgWidget_ = UI.Panel {
        position = "absolute",
        left = 0, top = 0,
        width = "100%", height = "100%",
        zIndex = 0, pointerEvents = "none",
        backgroundImage = "image/studio.jpg",
        backgroundFit = "cover",
        backgroundPosition = "center",
        opacity = uiProp("rest_bg", "opacity", 0.25),
    }

    root_ = UI.Panel {
        id = "restRoot",
        width = "100%",
        height = "100%",
        backgroundColor = COLORS.bg,
        justifyContent = "center",
        alignItems = "center",
        gap = 20,
        children = {
            -- 全屏背景图
            bgWidget_,
            -- 半透明遮罩
            UI.Panel {
                position = "absolute",
                left = 0, top = 0,
                width = "100%", height = "100%",
                zIndex = 0, pointerEvents = "none",
                backgroundColor = COLORS.overlayBg,
            },

            -- 标题 + 状态栏
            UI.Panel {
                alignItems = "center", gap = 4, zIndex = 2,
                children = {
                    FSC.Label("rest.title", {
                        text = T("rest.title"),
                        fontColor = COLORS.accent,
                        fontWeight = "bold",
                    }),
                    UI.Panel {
                        flexDirection = "row", gap = 16, alignItems = "center",
                        children = {
                            UI.Label {
                                text = "\u{2764} " .. hp .. "/" .. maxHp,
                                fontSize = 13, fontFamily = "impact", fontColor = COLORS.healGreen,
                                whiteSpace = "nowrap",
                            },
                            UI.Label {
                                text = "\u{1F4B0} " .. (GameRun.Get("gold") or 0),
                                fontSize = 13, fontFamily = "impact", fontColor = COLORS.gold,
                                whiteSpace = "nowrap",
                            },
                        },
                    },
                },
            },
            UI.Label {
                text = T("rest.flavor"),
                fontSize = 13, fontFamily = "fangsong",
                fontColor = COLORS.textSecondary,
                textAlign = "center",
                paddingHorizontal = 32,
                zIndex = 2,
            },

            -- 选项区
            optionsPanel,

            -- 结果区
            resultPanel,
        },
    }

    -- 导航+乐录+暂停按钮组
    local sm_ = Settings.GetSafeMargin()
    local isMobile_ = Settings.IsSmallScreen()
    local navOverlay_ = nil
    local btnSize_ = isMobile_ and 44 or 36
    local btnRadius_ = isMobile_ and 22 or 18
    local btnTint_ = { COLORS.btnBorder[1] or 180, COLORS.btnBorder[2] or 180, COLORS.btnBorder[3] or 180, 255 }
    local navBtn_ = UI.Button {
        text = "\u{1F9ED}",
        width = btnSize_, height = btnSize_,
        fontSize = isMobile_ and 18 or 16,
        backgroundColor = COLORS.btnBg,
        backgroundImage = "image/btn_lace_frame.png", backgroundFit = "fill",
        imageTint = btnTint_,
        textColor = COLORS.btnText,
        borderWidth = 0,
        borderRadius = btnRadius_,
        onClick = function()
            if navOverlay_ then return end
            navOverlay_ = NavigationOverlay.Show(
                root_,
                params_ and params_.mapNodeId or nil,
                function() navOverlay_ = nil end
            )
        end,
    }
    encBtn_ = UI.Button {
        text = "\u{1F4D6}",
        width = btnSize_, height = btnSize_,
        fontSize = isMobile_ and 18 or 16,
        backgroundColor = COLORS.btnBg,
        backgroundImage = "image/btn_lace_frame.png", backgroundFit = "fill",
        imageTint = btnTint_,
        textColor = COLORS.btnText,
        borderWidth = 0,
        borderRadius = btnRadius_,
        onClick = function()
            AudioManager.PlaySFX(SFX.UI_CLICK, 0.5)
            local modal = EncyclopediaModal.Create(function() end, root_)
            root_:AddChild(modal)
            modal:Open()
        end,
    }
    local pauseBtn_ = UI.Button {
        text = "||",
        width = btnSize_, height = btnSize_,
        fontSize = isMobile_ and 18 or 16, fontWeight = "bold",
        backgroundColor = COLORS.btnBg,
        backgroundImage = "image/btn_lace_frame.png", backgroundFit = "fill",
        imageTint = btnTint_,
        textColor = COLORS.btnText,
        borderWidth = 0,
        borderRadius = btnRadius_,
        onClick = function()
            AudioManager.PlaySFX(SFX.UI_CLICK, 0.5)
            PauseMenu.Open(root_)
        end,
    }
    if isMobile_ then
        -- 手机端：放在左上角（与 EventScreen 一致）
        root_:AddChild(UI.Panel {
            position = "absolute",
            top = 6 + sm_, left = 200 + sm_,
            flexDirection = "row", gap = 8,
            zIndex = 30,
            children = { pauseBtn_, encBtn_, navBtn_ },
        })
    else
        -- 桌面端：放在右上角
        root_:AddChild(UI.Panel {
            position = "absolute",
            top = 6 + sm_, right = 8 + sm_,
            flexDirection = "row", gap = 8,
            zIndex = 30,
            children = { navBtn_, encBtn_, pauseBtn_ },
        })
    end

    -- 编辑按钮（材质+UI布局统一入口，仅GM模式）
    matEditBtn_ = MaterialEditOverlay.CreateEditButton("Rest", root_, {
        getUITargets = function() return { rest_bg = bgWidget_ } end,
    })
    if matEditBtn_ then root_:AddChild(matEditBtn_) end

    return root_
end

-- ============================================================================
-- Update
-- ============================================================================

function RestScreen.Update(dt)
    -- 延迟触发 LootBeam（等待 resultPanel 布局完成后从其中心发射）
    if pendingLootBeam_ and resultPanel_ and root_ and encBtn_ then
        local cl = resultPanel_:GetAbsoluteLayout()
        if cl and cl.w > 0 then
            local fx = cl.x + cl.w * 0.5
            local fy = cl.y + cl.h * 0.5
            LootBeam.play(root_, fx, fy, encBtn_, { color = pendingLootBeam_.color })
            pendingLootBeam_ = nil
        end
    end

    if chosen_ and resultTimer_ > 0 then
        -- 编辑模式下暂停倒计时，防止结果卡在编辑时消失
        if not (UIEditOverlay.IsOpen() or MaterialEditOverlay.IsOpen()) then
            resultTimer_ = resultTimer_ - dt
            if resultTimer_ <= 0 then
                -- 返回地图
                if params_ and params_.mapNodeId then
                    ScreenManager.Switch("map", {
                        completedNodeId = params_.mapNodeId,
                    })
                else
                    ScreenManager.Switch("map")
                end
            end
        end
    end
end

--- 取消自动返回倒计时（弃赛/保存退出时调用，防止竞态覆盖 ScreenManager.Switch）
function RestScreen.CancelAutoReturn()
    resultTimer_ = -1
end

-- ============================================================================
-- Destroy
-- ============================================================================

--- 屏幕切换前清理（backgroundImage 不继承父级 opacity，必须直接设 0）
function RestScreen.WillHide()
    if not root_ then return end
    local fadeStyle = { opacity = 0 }
    -- backgroundImage 元素：直接 opacity=0 (BUG-15 Pattern 21)
    if bgWidget_ then bgWidget_:SetStyle(fadeStyle) end
    -- DMPanel（NanoVG 渲染）：visibility:hidden 使 renderWidgetTree 跳过渲染
    if restDM_ then restDM_:SetStyle({ visibility = "hidden" }) end
    if practiceDM_ then practiceDM_:SetStyle({ visibility = "hidden" }) end
    if resultDM_ then resultDM_:SetStyle({ visibility = "hidden" }) end
    -- matEditBtn
    if matEditBtn_ then matEditBtn_:SetStyle(fadeStyle) end
end

function RestScreen.Destroy()
    print("[RestScreen] Destroy")
    if UIEditOverlay.IsOpen() then UIEditOverlay.Close() end
    if MaterialEditOverlay.IsOpen and MaterialEditOverlay.IsOpen() then
        MaterialEditOverlay.Close()
    end
    root_ = nil
    params_ = nil
    bgWidget_ = nil
    encBtn_ = nil
    restDM_ = nil
    practiceDM_ = nil
    resultDM_ = nil
    resultPanel_ = nil
    pendingLootBeam_ = nil
    matEditBtn_ = nil
end

return RestScreen

