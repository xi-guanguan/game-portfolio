-- ============================================================================
-- EncyclopediaModal - 乐录弹窗（共享组件）
-- 显示当前持有的技艺和乐器，可在任何界面中使用
-- ============================================================================

local UI = require("urhox-libs/UI")
local GameRun = require("core.GameRun")
local Settings = require("core.Settings")
local SkillData = require("data.SkillData")
local InstrumentData = require("data.InstrumentData")
local ModalGlow = require("ui.ModalGlow")
local RarityStyle = require("ui.RarityStyle")
local GT = require("core.GameTheme")
local MaterialEditOverlay = require("widgets.MaterialEditOverlay")
local PauseMenu = require("widgets.PauseMenu")
local MusicNotationDecor = require("ui.MusicNotationDecor")
local FSC = require("core.FontStyleConfig")
local SkillCardWidget = require("widgets.SkillCardWidget")
local SkillDetailModal = require("widgets.SkillDetailModal")
local SkillTermFloater = require("widgets.SkillTermFloater")

FSC.RegisterBatch({
    ["enc.section"]     = { "display", 16 },
    ["enc.item_name"]   = { "heiti", 13 },
    ["enc.item_tier"]   = { "sans", 10 },
    ["enc.item_desc"]   = { "serif", 11 },
    ["enc.item_detail"] = { "sans", 10 },
    ["enc.empty"]       = { "sans", 13 },
})

-- 颜色（来自 GameTheme 统一管理）
local COLORS = GT.screenColors("encyclopedia")

--- 将亮色加深以适配浅色背景（乘以因子，保持色相不变）
---@param c table {r,g,b,a}
---@param factor? number 0~1，越小越深（默认0.55）
---@return table
local function darkenColor(c, factor)
    factor = factor or 0.55
    return {
        math.floor(c[1] * factor),
        math.floor(c[2] * factor),
        math.floor(c[3] * factor),
        c[4] or 255,
    }
end

local EncyclopediaModal = {}

--- 创建乐录弹窗
---@param onClose function 关闭回调
---@param root? Widget 父容器（可选，用于挂载材质编辑按钮）
---@return Widget modal
function EncyclopediaModal.Create(onClose, root)
    local skills = GameRun.GetSkills()
    local relics = GameRun.GetRelics()
    local children = {}

    table.insert(children, UI.Panel {
        flexDirection = "row", alignItems = "center", gap = 5,
        children = {
            UI.Label { text = "技艺 (" .. #skills .. ")", fontSize = FSC.Get("enc.section").size, fontFamily = FSC.Get("enc.section").face, fontColor = COLORS.accent, fontWeight = "bold", whiteSpace = "nowrap" },
        },
    })
    if #skills == 0 then
        table.insert(children, UI.Label { text = "暂无技艺", fontSize = FSC.Get("enc.empty").size, fontFamily = FSC.Get("enc.empty").face, fontColor = COLORS.textSecondary })
    else
        -- 卡牌网格（codex_card 模式）
        local cardGrid = {}
        for _, s in ipairs(skills) do
            local card = SkillCardWidget.Create(s, {
                mode = "codex_card",
                isUnlocked = true,
                onClick = function()
                    SkillTermFloater.Hide()
                    SkillDetailModal.Open(s)
                end,
            })
            table.insert(cardGrid, card)
        end
        table.insert(children, UI.Panel {
            width = "100%",
            flexDirection = "row",
            flexWrap = "wrap",
            justifyContent = "center",
            gap = 8,
            paddingVertical = 4,
            children = cardGrid,
        })
    end

    table.insert(children, UI.Panel { height = 8 })
    table.insert(children, UI.Panel {
        flexDirection = "row", alignItems = "center", gap = 5,
        children = {
            UI.Label { text = "乐器 (" .. #relics .. ")", fontSize = FSC.Get("enc.section").size, fontFamily = FSC.Get("enc.section").face, fontColor = COLORS.gold, fontWeight = "bold", whiteSpace = "nowrap" },
        },
    })
    if #relics == 0 then
        table.insert(children, UI.Label { text = "暂无乐器", fontSize = FSC.Get("enc.empty").size, fontFamily = FSC.Get("enc.empty").face, fontColor = COLORS.textSecondary })
    else
        for _, r in ipairs(relics) do
            local tierColor = darkenColor(InstrumentData.TIER_COLOR[r.tier] or COLORS.gold)
            local tierLabel = InstrumentData.TIER_LABEL[r.tier] or r.tier or ""
            local rarityStyle = RarityStyle.getStyle(r.tier or "common", "small")
            local hasIcon = r.icon and #r.icon > 0
            local iconChild = RarityStyle.wrapWithFrame(
                UI.Panel {
                    width = 36, height = 36,
                    backgroundColor = { tierColor[1], tierColor[2], tierColor[3], 30 },
                    justifyContent = "center", alignItems = "center",
                    backgroundImage = hasIcon and r.icon or nil,
                    backgroundFit = "contain",
                    children = not hasIcon and {
                        UI.Label { text = string.sub(r.name or "?", 1, 3), fontSize = 12, fontColor = tierColor, fontWeight = "bold" },
                    } or nil,
                },
                "instrument", r.tier or "common", 36
            )
            table.insert(children, UI.Panel {
                flexDirection = "row", gap = 8, padding = 8, alignItems = "center",
                borderRadius = 8, width = "100%",
                borderWidth = rarityStyle.base.borderWidth or 0,
                borderColor = rarityStyle.base.borderColor or { 0, 0, 0, 0 },
                backgroundColor = COLORS.instRowBg,
                children = {
                    iconChild,
                    UI.Panel {
                        flexGrow = 1, flexShrink = 1, gap = 3,
                        children = {
                            UI.Panel {
                                flexDirection = "row", alignItems = "center", gap = 6, flexWrap = "wrap",
                                children = {
                                    FSC.Label("enc.item_name", { text = r.name or r.id, fontColor = COLORS.gold, fontWeight = "bold", whiteSpace = "nowrap", flexShrink = 1 }),
                                    UI.Panel {
                                        paddingHorizontal = 5, paddingVertical = 2,
                                        backgroundColor = { tierColor[1], tierColor[2], tierColor[3], 40 },
                                        borderRadius = 4, flexShrink = 0,
                                        children = {
                                            FSC.Label("enc.item_tier", { text = tierLabel, fontColor = tierColor }),
                                        },
                                    },
                                },
                            },
                            FSC.Label("enc.item_desc", { text = r.description or "", fontColor = COLORS.textSecondary, whiteSpace = "normal" }),
                        },
                    },
                },
            })
        end
    end

    local scrollView = UI.ScrollView {
        width = "100%", flexGrow = 1, flexShrink = 1, flexBasis = 0,
        scrollY = true,
        gap = 6, paddingVertical = 4,
        children = children,
    }

    -- 编辑材质按钮（仅GM模式）— editHost 优先挂在 root 层级（避免 Modal 裁剪编辑面板）
    local matEditBtn_ = nil
    local editHost_ = UI.Panel {
        position = "absolute", left = 0, top = 0,
        width = "100%", height = "100%",
        zIndex = 99999,
        pointerEvents = "box-none",  -- 自身不拦截，子元素（编辑面板）可交互
    }

    -- 覆写 Render + CustomRenderChildren：将 editHost 整棵子树推到 overlay 渲染阶段，
    -- 确保编辑面板视觉上在 Modal 遮罩之上。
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
    -- 阻止子节点在正常树遍历中渲染
    editHost_.CustomRenderChildren = function(self, nvg, renderFn)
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

    matEditBtn_ = MaterialEditOverlay.CreateEditButton("Encyclopedia", editHost_, {
        bottom = 0,
    })
    if matEditBtn_ then
        matEditBtn_:SetStyle({
            position = "relative",
            right = 0, bottom = 0, top = 0, left = 0,
            alignSelf = "flex-end",
            marginBottom = 4,
        })
    end

    -- 构建 contentPanel children：编辑按钮(可选) + scrollView（无 DMPanel，纯透明让纸张背景透出）
    local contentChildren = {}
    if matEditBtn_ then
        table.insert(contentChildren, matEditBtn_)
    end
    table.insert(contentChildren, scrollView)

    local contentPanel = UI.Panel {
        width = "100%", flexGrow = 1, flexShrink = 1, flexBasis = 0,
        padding = 8, borderRadius = 10,
        backgroundColor = { 0, 0, 0, 0 },
        borderWidth = 1, borderColor = COLORS.contentBorder,
        overflow = "hidden",
        boxShadow = nil,
        children = contentChildren,
    }

    local modal = UI.Modal {
        title = "乐录", size = Settings.ModalSize("fullscreen"),
        children = { contentPanel },
        onClose = function()
            SkillTermFloater.Hide()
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
            if onClose then onClose() end
        end,
    }
    -- editHost 挂在 root 层级用于 Yoga 布局，通过 QueueOverlay + PushOverlay 处理渲染和事件
    if root then
        root:AddChild(editHost_)
    end

    -- 覆写 Modal 的 Open/Close：在 Modal overlay 之上 push/pop editHost overlay
    local origModalOpen = modal.Open
    modal.Open = function(self)
        local result = origModalOpen(self)
        UI.PushOverlay(editHost_)
        return result
    end
    local origModalClose = modal.Close
    modal.Close = function(self)
        UI.PopOverlay(editHost_)
        return origModalClose(self)
    end

    -- Modal 内 contentContainer 的 wheel 事件无法自动冒泡到 ScrollView，
    -- 因为 contentContainer.parent = Modal，parent chain 上没有 OnWheel。
    -- 手动将 Modal 的 wheel 事件转发到 ScrollView。
    modal.OnWheel = function(self, dx, dy)
        scrollView:OnWheel(dx, dy)
    end

    -- ========================================================================
    -- 乐录背景：九宫格泛黄乐谱纸 + 五线谱/音符装饰纹路
    -- ========================================================================
    PauseMenu.ApplyDMBackground(modal, {
        configKey = "encyclopedia.modalContent",
        bgColor = { 211, 191, 143, 255 },  -- 纸张同色底，遮住九宫格边缘黑线
        onPostRender = function(nvg, x, y, w, h, alpha)
            MusicNotationDecor.renderModalDecor(nvg, x, y, w, h, alpha)
        end,
    })
    ModalGlow.attach(modal, {
        borderColor = { 0, 0, 0, 0 },
        borderWidth = 0,
    })

    -- 覆写关闭按钮：用图片替代 NanoVG 线条绘制的叉叉
    local closeIconHandle_
    modal.RenderCloseButton = function(self, nvg, x, y, alpha)
        local size = 28
        local iconPad = 6
        local iconSize = size - iconPad * 2
        self.closeButtonLayout_ = { x = x, y = y, w = size, h = size }
        -- hover 背景
        if self.closeButtonHovered_ then
            nvgBeginPath(nvg)
            nvgRoundedRect(nvg, x, y, size, size, 6)
            nvgFillColor(nvg, nvgRGBA(128, 128, 128, math.floor(50 * alpha)))
            nvgFill(nvg)
        end
        -- 用图片绘制叉叉
        if not closeIconHandle_ then
            closeIconHandle_ = nvgCreateImage(nvg, "image/icon_close_lg.png", 0)
        end
        if closeIconHandle_ and closeIconHandle_ > 0 then
            local imgPaint = nvgImagePattern(nvg, x + iconPad, y + iconPad, iconSize, iconSize, 0, closeIconHandle_, alpha)
            nvgBeginPath(nvg)
            nvgRect(nvg, x + iconPad, y + iconPad, iconSize, iconSize)
            nvgFillPaint(nvg, imgPaint)
            nvgFill(nvg)
        end
    end

    return modal
end

return EncyclopediaModal

