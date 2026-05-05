-- ============================================================================
-- TuningModal — 调音弹窗（十二律系统）
-- 展示当前所有技艺，允许选择并移除（永恒技艺置灰不可选）
-- 确认后扣除金币并执行 RemoveSkill
--
-- 用法:
--   local TuningModal = require("widgets.TuningModal")
--   TuningModal.Open(root, function() --[[刷新商店UI]] end)
--
-- v1.0 — 2026-04-02
-- ============================================================================

local UI = require("urhox-libs/UI")
local GameRun = require("core.GameRun")
local SkillData = require("data.SkillData")
local Settings = require("core.Settings")
local AudioManager = require("core.AudioManager")
local RarityStyle = require("ui.RarityStyle")
local ModalGlow = require("ui.ModalGlow")
local GT = require("core.GameTheme")
local DMPanel = require("widgets.DMPanel")
local PauseMenu = require("widgets.PauseMenu")
local MaterialEditOverlay = require("widgets.MaterialEditOverlay")
local FSC = require("core.FontStyleConfig")

FSC.RegisterBatch({
    ["tune.title"]       = { "display", 16 },
    ["tune.subtitle"]    = { "sans", 11 },
    -- tune.skill_name/tier/desc 已由 SkillCardWidget 统一按卡宽比例注册
    ["tune.keyword"]     = { "sans", 9 },
    ["tune.confirm_btn"] = { "sans", 13 },
    ["tune.confirm_msg"] = { "sans", 12 },
    ["tune.price"]       = { "sans", 14 },
    ["tune.empty"]       = { "sans", 13 },
})

local SFX = AudioManager.SFX

-- 颜色
local COLORS = {
    bg            = { 20, 12, 35, 245 },
    accent        = { 200, 160, 255, 255 },
    textPrimary   = { 230, 220, 245, 255 },
    textSecondary = { 170, 160, 190, 200 },
    gold          = { 255, 215, 0, 220 },
    danger        = { 255, 100, 100, 255 },
    dangerBg      = { 80, 20, 20, 200 },
    eternalDim    = { 100, 90, 110, 150 },
    selectedBorder= { 255, 180, 60, 255 },
    cardBg        = { 30, 22, 50, 180 },
    cardHover     = { 50, 38, 75, 200 },
    confirmBg     = { 40, 28, 65, 240 },
}

local TuningModal = {}

--- 打开调音弹窗
---@param root Widget 父容器（用于挂载编辑按钮）
---@param onComplete function 调音完成后的回调（刷新商店UI）
function TuningModal.Open(root, onComplete)
    local skills = GameRun.GetSkills()
    local price = GameRun.GetTuningPrice()
    local gold = GameRun.Get("gold") or 0
    local isMobile_ = Settings.IsSmallScreen()

    ---@type Widget|nil
    local modal_ = nil
    ---@type Widget|nil
    local confirmPanel_ = nil
    ---@type string|nil
    local selectedSkillId_ = nil

    -- ========================================================================
    -- 判断技艺是否永恒
    -- ========================================================================
    local function isEternal(skillId)
        local keywords = SkillData.GetKeywords(skillId)
        for _, kw in ipairs(keywords) do
            if kw == "永恒" then return true end
        end
        return false
    end

    -- ========================================================================
    -- 前置声明（createSkillCard 中引用）
    -- ========================================================================
    local showConfirmPanel
    local hideConfirmPanel

    -- ========================================================================
    -- 创建技艺卡片
    -- ========================================================================
    local cardRefs = {}  -- skillId → cardWidget

    local function createSkillCard(skill)
        local eternal = isEternal(skill.id)
        local keywords = SkillData.GetKeywords(skill.id)
        local tierColor = RarityStyle.getColor(skill.tier)
        local tierLabel = SkillData.TIER_LABEL[skill.tier] or skill.tier or ""
        local hasIcon = skill.icon and #skill.icon > 0

        -- 关键词标签列表
        local kwChildren = {}
        for _, kw in ipairs(keywords) do
            local kwColor = SkillData.KeywordColors[kw] or { 180, 180, 180 }
            table.insert(kwChildren, UI.Panel {
                paddingHorizontal = 5, paddingVertical = 2,
                borderRadius = 4,
                backgroundColor = { kwColor[1], kwColor[2], kwColor[3], 40 },
                children = {
                    FSC.Label("tune.keyword", {
                        text = kw,
                        fontColor = { kwColor[1], kwColor[2], kwColor[3], eternal and 120 or 220 },
                        whiteSpace = "nowrap",
                    }),
                },
            })
        end

        -- 图标
        local iconWidget = RarityStyle.wrapWithFrame(
            UI.Panel {
                width = 32, height = 32,
                backgroundColor = { tierColor[1], tierColor[2], tierColor[3], 30 },
                justifyContent = "center", alignItems = "center",
                backgroundImage = hasIcon and skill.icon or nil,
                backgroundFit = "contain",
                children = not hasIcon and {
                    UI.Label {
                        text = string.sub(skill.name or "?", 1, 3),
                        fontSize = 10, fontColor = tierColor,
                    },
                } or nil,
            },
            "skill", skill.tier or "beginner", 32
        )

        -- 叠加层数
        local stackText = ""
        if skill.stack and skill.stack > 1 then
            stackText = " x" .. skill.stack
        end

        local card
        card = UI.Panel {
            width = "100%",
            flexDirection = "row",
            alignItems = "center",
            gap = 8,
            padding = 8,
            borderRadius = 10,
            borderWidth = 2,
            borderColor = { 0, 0, 0, 0 },
            overflow = "hidden",
            opacity = eternal and 0.45 or 1.0,
            cursor = eternal and "default" or "pointer",
            children = {
                -- DMPanel 背景
                DMPanel {
                    configKey = "shop.tuneSkillCard",
                    position = "absolute", left = 0, top = 0,
                    width = "100%", height = "100%",
                    pointerEvents = "none",
                    opacity = eternal and 0.3 or 1.0,
                },
                -- 图标
                iconWidget,
                -- 信息列
                UI.Panel {
                    flexGrow = 1, flexShrink = 1,
                    gap = 3,
                    pointerEvents = "none",
                    children = {
                        -- 名称 + 稀有度行
                        UI.Panel {
                            flexDirection = "row", alignItems = "center", gap = 6,
                            pointerEvents = "none",
                            children = {
                                FSC.Label("tune.skill_name", {
                                    text = (skill.name or skill.id) .. stackText,
                                    fontColor = eternal and COLORS.eternalDim or COLORS.textPrimary,
                                    fontWeight = "bold",
                                    whiteSpace = "nowrap",
                                }),
                                FSC.Label("tune.skill_tier", {
                                    text = tierLabel,
                                    fontColor = eternal and COLORS.eternalDim or tierColor,
                                    whiteSpace = "nowrap",
                                }),
                            },
                        },
                        -- 描述
                        FSC.Label("tune.skill_desc", {
                            text = skill.description or "",
                            fontColor = eternal and COLORS.eternalDim or COLORS.textSecondary,
                            whiteSpace = "normal",
                        }),
                        -- 关键词标签行
                        #kwChildren > 0 and UI.Panel {
                            flexDirection = "row", gap = 4, flexWrap = "wrap",
                            pointerEvents = "none",
                            children = kwChildren,
                        } or nil,
                    },
                },
                -- 永恒标记
                eternal and UI.Panel {
                    paddingHorizontal = 6, paddingVertical = 3,
                    borderRadius = 4,
                    backgroundColor = COLORS.dangerBg,
                    children = {
                        FSC.Label("tune.keyword", {
                            text = "不可移除",
                            fontColor = COLORS.danger,
                            whiteSpace = "nowrap",
                        }),
                    },
                } or nil,
            },
            onClick = function()
                if eternal then
                    AudioManager.PlaySFX(SFX.MISS, 0.5)
                    return
                end
                AudioManager.PlaySFX(SFX.UI_CLICK, 0.5)
                -- 切换选中状态
                if selectedSkillId_ == skill.id then
                    selectedSkillId_ = nil
                else
                    selectedSkillId_ = skill.id
                end
                -- 更新所有卡片的选中样式
                for sid, cw in pairs(cardRefs) do
                    if sid == selectedSkillId_ then
                        cw:SetStyle({
                            borderColor = COLORS.selectedBorder,
                            borderWidth = 2,
                        })
                    else
                        cw:SetStyle({
                            borderColor = { 0, 0, 0, 0 },
                            borderWidth = 2,
                        })
                    end
                end
                -- 显示/隐藏确认面板
                if confirmPanel_ then
                    if selectedSkillId_ then
                        showConfirmPanel(selectedSkillId_)
                    else
                        hideConfirmPanel()
                    end
                end
            end,
        }

        cardRefs[skill.id] = card
        return card
    end

    -- ========================================================================
    -- 确认面板（底部区域）
    -- ========================================================================
    local confirmNameLabel_ = nil
    local confirmPriceLabel_ = nil
    local confirmBtn_ = nil

    showConfirmPanel = function(skillId)
        if not confirmPanel_ then return end
        local def = SkillData.Get(skillId)
        local name = def and def.name or skillId
        local currentGold = GameRun.Get("gold") or 0
        local canAfford = currentGold >= price

        if confirmNameLabel_ then
            confirmNameLabel_:SetText("移除: " .. name)
        end
        if confirmPriceLabel_ then
            confirmPriceLabel_:SetText("\u{1FA99}" .. price)
            confirmPriceLabel_:SetStyle({
                fontColor = canAfford and COLORS.gold or COLORS.danger,
            })
        end
        if confirmBtn_ then
            confirmBtn_:SetStyle({
                opacity = canAfford and 1.0 or 0.4,
                cursor = canAfford and "pointer" or "default",
            })
        end
        confirmPanel_:SetStyle({ display = "flex" })
    end

    ---@diagnostic disable-next-line: redefined-local
    hideConfirmPanel = function()
        if confirmPanel_ then
            confirmPanel_:SetStyle({ display = "none" })
        end
    end

    -- 构建确认面板
    confirmNameLabel_ = FSC.Label("tune.confirm_msg", {
        text = "",
        fontColor = COLORS.textPrimary,
        fontWeight = "bold",
        whiteSpace = "nowrap",
    })
    confirmPriceLabel_ = FSC.Label("tune.price", {
        text = "",
        fontColor = COLORS.gold,
        fontWeight = "bold",
        whiteSpace = "nowrap",
    })
    confirmBtn_ = FSC.Button("tune.confirm_btn", {
        text = "确认调音",
        width = 120, height = 36,
        backgroundColor = { 180, 60, 60, 220 },
        textColor = { 255, 240, 240, 255 },
        borderRadius = 18,
        borderWidth = 1,
        borderColor = GT.withAlpha(COLORS.danger, 150),
        onClick = function()
            if not selectedSkillId_ then return end
            local currentGold = GameRun.Get("gold") or 0
            if currentGold < price then
                AudioManager.PlaySFX(SFX.MISS, 0.75)
                return
            end

            local ok, reason = GameRun.RemoveSkill(selectedSkillId_)
            if ok then
                GameRun.ChangeGold(-price)
                AudioManager.PlaySFX(SFX.SKILL_REMOVE or SFX.UI_CLICK, 0.7)
                print("[TuningModal] 调音成功: 移除 " .. selectedSkillId_ .. ", 花费 " .. price .. " 金币")

                -- 关闭弹窗
                if modal_ then
                    modal_:Close()
                end
                -- 回调刷新
                if onComplete then onComplete() end
            else
                AudioManager.PlaySFX(SFX.MISS, 0.75)
                print("[TuningModal] 调音失败: " .. (reason or "unknown"))
            end
        end,
    })

    confirmPanel_ = UI.Panel {
        width = "100%",
        flexDirection = "row",
        justifyContent = "space-between",
        alignItems = "center",
        paddingHorizontal = 16,
        paddingVertical = 10,
        borderRadius = 10,
        backgroundColor = COLORS.confirmBg,
        borderWidth = 1,
        borderColor = GT.withAlpha(COLORS.accent, 40),
        display = "none",
        children = {
            -- 左侧：选中技艺名
            UI.Panel {
                flexDirection = "column", gap = 2, flexShrink = 1,
                children = {
                    confirmNameLabel_,
                    FSC.Label("tune.confirm_msg", {
                        text = "此操作不可撤销",
                        fontColor = COLORS.danger,
                    }),
                },
            },
            -- 右侧：价格 + 确认按钮
            UI.Panel {
                flexDirection = "row", alignItems = "center", gap = 10,
                children = {
                    confirmPriceLabel_,
                    confirmBtn_,
                },
            },
        },
    }

    -- ========================================================================
    -- 构建技艺列表
    -- ========================================================================
    local skillCards = {}
    local removableCount = 0
    for _, skill in ipairs(skills) do
        table.insert(skillCards, createSkillCard(skill))
        if not isEternal(skill.id) then
            removableCount = removableCount + 1
        end
    end

    -- 空状态
    if #skills == 0 then
        table.insert(skillCards, UI.Panel {
            width = "100%", height = 80,
            justifyContent = "center", alignItems = "center",
            children = {
                FSC.Label("tune.empty", {
                    text = "暂无技艺可调音",
                    fontColor = COLORS.textSecondary,
                }),
            },
        })
    end

    -- 说明文字
    local subtitle = FSC.Label("tune.subtitle", {
        text = "选择一个技艺移除 · 当前费用 \u{1FA99}" .. price .. " · 可移除 " .. removableCount .. " 个",
        fontColor = COLORS.textSecondary,
        textAlign = "center",
        whiteSpace = "normal",
    })

    -- 滚动区
    local scrollView = UI.ScrollView {
        width = "100%", flexGrow = 1, flexShrink = 1, flexBasis = 0,
        scrollY = true,
        gap = 6, paddingVertical = 4,
        children = skillCards,
    }

    -- ========================================================================
    -- 编辑按钮（GM 模式）
    -- ========================================================================
    local editHost_ = UI.Panel {
        position = "absolute", left = 0, top = 0,
        width = "100%", height = "100%",
        zIndex = 99999,
        pointerEvents = "box-none",
    }

    -- overlay 渲染技巧（与 EncyclopediaModal 相同）
    local origEditHostRender = editHost_.Render
    editHost_.Render = function(self, nvg)
        if not self:IsVisible() then return end
        UI.QueueOverlay(function(overlayNvg)
            origEditHostRender(self, overlayNvg)
            local renderList = self:GetRenderChildren()
            for i = 1, #renderList do
                UI.RenderWidgetSubtree(renderList[i], overlayNvg)
            end
        end)
    end
    editHost_.CustomRenderChildren = function(self, nvg, renderFn) end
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

    local matEditBtn_ = MaterialEditOverlay.CreateEditButton("Shop", editHost_, {
        bottom = 0,
    })

    -- 内容面板
    local contentChildren = {}
    if matEditBtn_ then
        matEditBtn_:SetStyle({
            position = "relative",
            alignSelf = "flex-end",
            marginBottom = 4,
        })
        table.insert(contentChildren, matEditBtn_)
    end
    table.insert(contentChildren, subtitle)
    table.insert(contentChildren, scrollView)
    table.insert(contentChildren, confirmPanel_)

    local contentPanel = UI.Panel {
        width = "100%", flexGrow = 1, flexShrink = 1, flexBasis = 0,
        padding = 10, borderRadius = 10,
        backgroundColor = { 0, 0, 0, 0 },
        borderWidth = 1, borderColor = GT.withAlpha(COLORS.accent, 40),
        overflow = "hidden",
        gap = 6,
        children = contentChildren,
    }

    -- ========================================================================
    -- Modal
    -- ========================================================================
    modal_ = UI.Modal {
        title = "调音",
        size = Settings.ModalSize("lg"),
        children = { contentPanel },
        onClose = function()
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
        end,
    }

    -- 挂载编辑宿主
    if root then
        root:AddChild(editHost_)
    end

    -- 覆写 Open/Close 管理 overlay
    local origModalOpen = modal_.Open
    modal_.Open = function(self)
        local result = origModalOpen(self)
        UI.PushOverlay(editHost_)
        return result
    end
    local origModalClose = modal_.Close
    modal_.Close = function(self)
        UI.PopOverlay(editHost_)
        return origModalClose(self)
    end

    -- wheel 转发
    modal_.OnWheel = function(self, dx, dy)
        scrollView:OnWheel(dx, dy)
    end

    -- 背景
    PauseMenu.ApplyDMBackground(modal_, {
        configKey = "shop.tuneModal",
        bgColor = COLORS.bg,
    })
    ModalGlow.attach(modal_, {
        borderColor = GT.withAlpha(COLORS.accent, 80),
        borderWidth = 1,
    })

    -- 打开
    modal_:Open()
    AudioManager.PlaySFX(SFX.UI_OPEN or SFX.UI_CLICK, 0.5)

    return modal_
end

return TuningModal
