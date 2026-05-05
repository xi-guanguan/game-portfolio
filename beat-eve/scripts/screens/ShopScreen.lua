-- ============================================================================
-- ShopScreen - 商店界面
-- 4个技艺 + 3个乐器，花金币购买
-- ============================================================================

local UI = require("urhox-libs/UI")
local ScreenManager = require("core.ScreenManager")
local GameRun = require("core.GameRun")
local AudioManager = require("core.AudioManager")
local LootUtils = require("utils.LootUtils")
local SkillData = require("data.SkillData")
local InstrumentData = require("data.InstrumentData")
local PauseMenu = require("widgets.PauseMenu")
local EncyclopediaModal = require("widgets.EncyclopediaModal")
local NavigationOverlay = require("widgets.NavigationOverlay")
local Settings = require("core.Settings")

local UIEditOverlay = require("widgets.UIEditOverlay")
local MaterialEditOverlay = require("widgets.MaterialEditOverlay")
local TuningModal = require("widgets.TuningModal")

local RarityStyle = require("ui.RarityStyle")
local ButtonGlow = require("ui.ButtonGlow")
local ParticleWidget = require("widgets.ParticleWidget")
local LootBeam = require("ui.LootBeam")
local GT = require("core.GameTheme")
local DMPanel = require("widgets.DMPanel")
local FSC = require("core.FontStyleConfig")
local SkillCardWidget = require("widgets.SkillCardWidget")
local SkillDetailModal = require("widgets.SkillDetailModal")
local SkillTermFloater = require("widgets.SkillTermFloater")

FSC.RegisterBatch({
    ["shop.title"]     = { "fun", 20 },
    ["shop.flavor"]    = { "fun", 12 },
    -- shop.item_name/tier/desc 已由 SkillCardWidget 统一按卡宽比例注册
    ["shop.price"]     = { "sans", 13 },
    ["shop.buy_btn"]   = { "sans", 12 },
    ["shop.hp"]        = { "sans", 16 },
    ["shop.gold"]      = { "sans", 16 },
    ["shop.section"]   = { "sans", 15 },
    ["shop.leave_btn"] = { "sans", 16 },
    ["shop.tune_btn"]  = { "sans", 13 },
    ["shop.tune_price"]= { "sans", 11 },
})

local SFX = AudioManager.SFX

local ShopScreen = {}
local encBtn_ = nil  -- 乐录按钮引用（流光吸收目标）
-- FSC 动态字体更新已迁移到 ScreenManager 全局自动刷新
local fadeOutQueue_ = {}  -- 购买后待淡出移除的卡片队列 { card, parent, delay, fadeDur, elapsed }
local tuneBtn_ = nil      -- 调音按钮引用
local tunePriceLabel_ = nil  -- 调音价格标签引用
local tunedThisShop_ = false -- 本店是否已调音（每店限一次）

local function uiProp(elementId, prop, default)
    return UIEditOverlay.GetProp(elementId, prop, default)
end

---@type Widget|nil
local root_ = nil
local params_ = nil
local goldLabel_ = nil
local playerPortrait_ = nil
local bossPortrait_ = nil
local bgWidget_ = nil
local particleWidget_ = nil
local playerEnterDelay_ = nil
local bossEnterDelay_ = nil
local playerAnimTime_ = nil
local bossAnimTime_ = nil

-- 颜色常量（从 GameTheme 获取）
local COLORS = GT.screenColors("shop")
local TC = COLORS  -- ShopScreen 的 TC 和 COLORS 统一为同一张表

-- ============================================================================
-- 调音按钮（十二律系统）
-- ============================================================================

--- 创建调音按钮（"旦"结构：上圆 + 下矩形）
---@param onTune function 点击回调
---@return Widget
local function CreateTuneButton(onTune)
    local skills = GameRun.GetSkills()
    local price = GameRun.GetTuningPrice()

    -- 检查是否有可移除的技艺（排除永恒技艺）
    local hasRemovable = false
    for _, sk in ipairs(skills) do
        local keywords = SkillData.GetKeywords(sk.id)
        local isEternal = false
        for _, kw in ipairs(keywords) do
            if kw == "永恒" then isEternal = true; break end
        end
        if not isEternal then hasRemovable = true; break end
    end

    local enabled = hasRemovable and not tunedThisShop_
    local canAfford = (GameRun.Get("gold") or 0) >= price

    -- T() 可能因加载时序返回 "[shop.tune]"，兜底中文
    local tuneText = T("shop.tune")
    if tuneText:sub(1, 1) == "[" then tuneText = "调音" end

    -- 价格标签
    tunePriceLabel_ = FSC.Label("shop.tune_price", {
        text = "\u{1FA99}" .. price,
        fontColor = (enabled and canAfford) and COLORS.gold or { 180, 180, 180, 150 },
        whiteSpace = "nowrap",
        pointerEvents = "none",
    })

    -- 调音按钮：三素材一体（圆图标 + keynote底图 + 文字）
    -- keynote 底图自然尺寸 256×191，1.5 倍 → 显示 150×112（UI 合理化）
    local iconSize = 72
    local bgW, bgH = 150, 112
    local iconOverlap = 30  -- 圆形嵌入底图的深度
    local textOffsetX = math.floor(bgW * 0.15)  -- 15% 右偏 ≈ 23px

    local btn = UI.Panel {
        width = bgW,
        alignItems = "center",
        opacity = enabled and 1.0 or 0.5,
        cursor = enabled and "pointer" or "default",
        children = {
            -- 整体容器：圆图标 + keynote 底图叠层
            UI.Panel {
                width = bgW,
                height = iconSize - iconOverlap + bgH, -- 圆形露出部分 + 底图高度
                alignItems = "center",
                children = {
                    -- 圆形图标：居中在底图竖直中心线上方
                    UI.Panel {
                        position = "absolute",
                        top = 0,
                        left = (bgW - iconSize) / 2,  -- 水平居中
                        width = iconSize, height = iconSize,
                        borderRadius = iconSize / 2,
                        overflow = "hidden",
                        backgroundImage = "image/tuning_button_icon_v2_20260401210853.png",
                        backgroundFit = "cover",
                        pointerEvents = "none",
                        zIndex = 2,
                    },
                    -- keynote 底图（1.5x）：在圆形下方
                    UI.Panel {
                        position = "absolute",
                        top = iconSize - iconOverlap,  -- 从圆形底部向上嵌入
                        left = 0,
                        width = bgW, height = bgH,
                        backgroundImage = "image/keyword_tag_keynote_20260401210859.png",
                        backgroundFit = "fill",
                        borderRadius = 10,
                        pointerEvents = "none",
                        opacity = enabled and 0.85 or 0.3,
                        zIndex = 1,
                    },
                    -- 文字 + 价格：在底图区域内，中心线右移 15%
                    UI.Panel {
                        position = "absolute",
                        top = iconSize - iconOverlap,  -- 与底图对齐
                        left = 0,
                        width = bgW, height = bgH,
                        flexDirection = "row",
                        alignItems = "center",
                        justifyContent = "center",
                        paddingLeft = textOffsetX,  -- 文字整体右移 15%
                        gap = 4,
                        pointerEvents = "none",
                        zIndex = 3,
                        children = {
                            FSC.Label("shop.tune_btn", {
                                text = tuneText,
                                fontColor = enabled and { 255, 240, 220, 255 } or { 160, 160, 160, 150 },
                                fontWeight = "bold",
                                pointerEvents = "none",
                            }),
                            tunePriceLabel_,
                        },
                    },
                },
            },
        },
        onClick = function()
            if tunedThisShop_ then
                AudioManager.PlaySFX(SFX.MISS, 0.4)
                return
            end
            if not hasRemovable then
                AudioManager.PlaySFX(SFX.MISS, 0.5)
                return
            end
            AudioManager.PlaySFX(SFX.UI_CLICK, 0.6)
            if onTune then onTune() end
        end,
    }

    tuneBtn_ = btn
    return btn
end

--- 金碎消融动画：在调音按钮位置播放金色粒子飞散效果
---@param root Widget 根容器
local function PlayTuneDissolveEffect(root)
    if not tuneBtn_ or not root then return end
    local layout = tuneBtn_:GetAbsoluteLayout()
    if not layout then return end

    local cx = layout.x + layout.w * 0.5
    local cy = layout.y + layout.h * 0.5
    local goldColor = { 255, 215, 0 }

    -- 金色碎片飞散
    local count = 14
    for i = 1, count do
        local angle = (i - 1) / count * math.pi * 2 + (math.random() - 0.5) * 0.5
        local dist = 30 + math.random() * 50
        local sz = 3 + math.random() * 4
        local dur = 0.5 + math.random() * 0.4
        local dx = math.cos(angle) * dist
        local dy = math.sin(angle) * dist - 10  -- 轻微上飘

        local p = UI.Panel {
            position = "absolute",
            left = cx - sz * 0.5,
            top = cy - sz * 0.5,
            width = sz, height = sz,
            backgroundColor = { goldColor[1], goldColor[2], goldColor[3], 240 },
            borderRadius = sz,
            zIndex = 70,
            pointerEvents = "none",
            opacity = 0,
            boxShadow = {
                { x = 0, y = 0, blur = sz + 2, spread = 0,
                  color = { goldColor[1], goldColor[2], goldColor[3], 100 } },
            },
        }
        root:AddChild(p)

        p:Animate({
            duration = dur,
            easing = "easeOut",
            fillMode = "forwards",
            keyframes = {
                [0]   = { opacity = 1, scale = 1.2, translateX = 0, translateY = 0 },
                [0.3] = { opacity = 1, scale = 1.0, translateX = dx * 0.4, translateY = dy * 0.4 },
                [1]   = { opacity = 0, scale = 0.3, translateX = dx, translateY = dy },
            },
        })
    end

    -- 中心闪光环
    local glowSz = 60
    local glow = UI.Panel {
        position = "absolute",
        left = cx - glowSz * 0.5,
        top = cy - glowSz * 0.5,
        width = glowSz, height = glowSz,
        borderRadius = glowSz * 0.5,
        backgroundColor = { goldColor[1], goldColor[2], goldColor[3], 60 },
        zIndex = 69,
        pointerEvents = "none",
        opacity = 0,
    }
    root:AddChild(glow)
    glow:Animate({
        duration = 0.5,
        easing = "easeOut",
        fillMode = "forwards",
        keyframes = {
            [0]   = { opacity = 0.9, scale = 0.4 },
            [0.4] = { opacity = 0.6, scale = 1.6 },
            [1]   = { opacity = 0, scale = 2.2 },
        },
    })
end

--- 调音完成后禁用按钮（淡出 + 标记"已调音"文案）
local function DisableTuneButton()
    if not tuneBtn_ then return end
    tuneBtn_:Animate({
        duration = 0.6,
        easing = "easeOut",
        fillMode = "forwards",
        keyframes = {
            [0]   = { opacity = 1 },
            [1]   = { opacity = 0.35 },
        },
    })
    -- 更新价格标签为"已调音"
    if tunePriceLabel_ then
        tunePriceLabel_:SetText("✓")
        tunePriceLabel_:SetStyle({ fontColor = { 160, 160, 160, 180 } })
    end
end

-- ============================================================================
-- 竖向技艺卡牌（Step 7C）
-- ============================================================================

local function CreateSkillShopCard(itemData, onBuy)
    local def = itemData.def
    local price = itemData.price
    local sold = false
    local tierColor = RarityStyle.getColor(def.tier)

    local cardRef = nil

    local priceLabel = FSC.Label("shop.price", {
        text = "\u{1FA99}" .. price,
        fontColor = COLORS.gold, fontWeight = "bold",
        pointerEvents = "none",
        whiteSpace = "nowrap",
    })

    ---@type Widget
    local buyBtn
    buyBtn = FSC.Button("shop.buy_btn", {
        text = T("shop.buy"),
        width = 56, height = 26,
        backgroundColor = GT.withAlpha(GT.shopOrange, 200),
        textColor = COLORS.gold,
        borderRadius = 13,
        borderWidth = 1,
        borderColor = GT.withAlpha(GT.gold, 120),
        transition = "opacity 0.2s easeOut",
        onClick = function()
            if sold then return end
            local gold = GameRun.Get("gold") or 0
            if gold < price then
                AudioManager.PlaySFX(SFX.MISS, 0.75)
                return
            end

            local ok, reason = GameRun.AddSkill(def.id)
            if ok then
                GameRun.ChangeGold(-price)
                -- I-4: 购买确认冲击波
                if particleWidget_ and buyBtn then
                    local bl = buyBtn:GetAbsoluteLayout()
                    if bl then
                        particleWidget_:SpawnShockwave(
                            bl.x + bl.w * 0.5, bl.y + bl.h * 0.5,
                            GT.withAlpha(GT.gold, 120))
                    end
                end
                AudioManager.PlaySFX(SFX.SKILL_ACQUIRE, 0.65)
                -- 流光吸收效果：粒子飞向乐录按钮
                if root_ and encBtn_ and buyBtn then
                    local bl = buyBtn:GetAbsoluteLayout()
                    if bl then
                        LootBeam.play(root_, bl.x + bl.w * 0.5, bl.y + bl.h * 0.5,
                            encBtn_, { color = tierColor })
                    end
                end
                sold = true
                SkillTermFloater.HideAndSuppress(0.2)
                onBuy()
                buyBtn:SetStyle({ opacity = 0 })
                if cardRef then
                    table.insert(fadeOutQueue_, {
                        card = cardRef,
                        dm = nil,  -- SkillCardWidget 内部管理 DMPanel，通过 card opacity 统一淡出
                        delay = 0.6,
                        fadeDur = 0.4,
                        elapsed = 0,
                        started = false,
                    })
                end
                -- 更新金币显示
                if goldLabel_ then
                    goldLabel_:SetText("\u{1F4B0} " .. (GameRun.Get("gold") or 0))
                end
            else
                AudioManager.PlaySFX(SFX.MISS, 0.75)
            end
        end,
    })

    -- 底部价格 + 购买按钮栏（卡片内部，绝对定位在底部，无黑幕）
    local buyBar = UI.Panel {
        position = "absolute",
        bottom = 0, left = 0,
        width = "100%",
        flexDirection = "row",
        alignItems = "center", justifyContent = "center",
        gap = 6,
        paddingVertical = 8,
        children = {
            priceLabel,
            buyBtn,
        },
    }

    local card = SkillCardWidget.Create(def, {
        mode = "shop",
        extraChildren = { buyBar },
        onClick = function()
            SkillTermFloater.Hide()
            SkillDetailModal.Open(def)
        end,
    })

    cardRef = card

    return card
end

-- ============================================================================
-- 构建商品卡片（乐器用横向条目）
-- ============================================================================

local function CreateShopItem(itemData, isInstrument, onBuy)
    local def = itemData.def
    local price = itemData.price
    local sold = false

    local tierColor = RarityStyle.getColor(def.tier)
    local rarityStyle = RarityStyle.getStyle(def.tier, "medium")
    local tierLabel
    if isInstrument then
        tierLabel = InstrumentData.TIER_LABEL[def.tier] or def.tier
    else
        tierLabel = SkillData.TIER_LABEL[def.tier] or def.tier
    end

    local cardBg = isInstrument and GT.cardInstBg or TC.cardSkillBg

    -- 叠加信息
    local stackInfo = ""
    if not isInstrument then
        local currentStack = GameRun.GetSkillStack(def.id)
        if currentStack > 0 then
            stackInfo = T("ui.stack_info", { count = currentStack })
        end
    end

    local cardRef = nil
    local cardDMRef = nil

    local priceLabel = FSC.Label("shop.price", {
        text = "\u{1FA99}" .. price,
        fontColor = COLORS.gold, fontWeight = "bold",
        pointerEvents = "none",
        whiteSpace = "nowrap",
    })

    ---@type Widget
    local buyBtn
    buyBtn = FSC.Button("shop.buy_btn", {
        text = T("shop.buy"),
        width = 60, height = 28,
        backgroundColor = GT.withAlpha(GT.shopOrange, 200),
        textColor = COLORS.gold,
        borderRadius = 14,
        borderWidth = 1,
        borderColor = GT.withAlpha(GT.gold, 120),
        transition = "opacity 0.2s easeOut",
        onClick = function()
            if sold then return end
            local gold = GameRun.Get("gold") or 0
            if gold < price then
                AudioManager.PlaySFX(SFX.MISS, 0.75)
                return
            end

            -- 购买
            local ok, reason
            if isInstrument then
                ok, reason = GameRun.AddRelic(def.id)
            else
                ok, reason = GameRun.AddSkill(def.id)
            end

            if ok then
                GameRun.ChangeGold(-price)
                -- I-4: 购买确认冲击波
                if particleWidget_ and buyBtn then
                    local bl = buyBtn:GetAbsoluteLayout()
                    if bl then
                        particleWidget_:SpawnShockwave(
                            bl.x + bl.w * 0.5, bl.y + bl.h * 0.5,
                            GT.withAlpha(GT.gold, 120))
                    end
                end
                -- C7: 区分技艺获取 vs 乐器装备音效
                if isInstrument then
                    if def.tier == "legendary" then
                        AudioManager.PlaySFX(SFX.LEGENDARY_SHINE, 0.7)
                    else
                        AudioManager.PlaySFX(SFX.INSTRUMENT_EQUIP, 0.65)
                    end
                else
                    AudioManager.PlaySFX(SFX.SKILL_ACQUIRE, 0.65)
                end
                -- 流光吸收效果：粒子飞向乐录按钮
                if root_ and encBtn_ and buyBtn then
                    local bl = buyBtn:GetAbsoluteLayout()
                    if bl then
                        LootBeam.play(root_, bl.x + bl.w * 0.5, bl.y + bl.h * 0.5,
                            encBtn_, { color = tierColor })
                    end
                end
                sold = true
                onBuy()
                -- 隐藏购买按钮，防止重复点击
                buyBtn:SetStyle({ opacity = 0 })
                -- 加入淡出队列：延迟 0.6s 后开始淡出（等 LootBeam 飞完）
                if cardRef then
                    table.insert(fadeOutQueue_, {
                        card = cardRef,
                        dm = cardDMRef,
                        delay = 0.6,    -- LootBeam 飞行等待
                        fadeDur = 0.4,  -- 淡出持续时间
                        elapsed = 0,
                        started = false,
                    })
                end
                -- 更新金币显示
                if goldLabel_ then
                    goldLabel_:SetText("\u{1F4B0} " .. (GameRun.Get("gold") or 0))
                end
            else
                AudioManager.PlaySFX(SFX.MISS, 0.75)
            end
        end,
    })

    -- 图标
    local hasIcon = def.icon and #def.icon > 0

    -- DM 纹理背景层（绝对定位，铺满卡片）
    -- 乐器用亮色调，技艺用暗色调（通过 configKey 从 UIMaterialConfig 查表）
    local cardDM = DMPanel {
        configKey = isInstrument and "shop.itemCardInstrument" or "shop.itemCard",
        position = "absolute", left = 0, top = 0,
        width = "100%", height = "100%",
        pointerEvents = "none",
    }
    cardDMRef = cardDM

    local card = UI.Panel {
        width = "100%",
        flexDirection = "row",
        alignItems = "center",
        padding = 10,
        gap = 8,
        backgroundColor = { 0, 0, 0, 0 },  -- 透明，由 DMPanel 绘制背景
        borderWidth = rarityStyle.base.borderWidth,
        borderColor = rarityStyle.base.borderColor,
        borderRadius = 8,
        boxShadow = rarityStyle.base.boxShadow,
        overflow = "hidden",
        children = {
            cardDM,
            -- 图标区（花边框覆盖层）
            RarityStyle.wrapWithFrame(
                UI.Panel {
                    width = 40, height = 40,
                    backgroundColor = rarityStyle.base.backgroundColor,
                    justifyContent = "center", alignItems = "center",
                    backgroundImage = hasIcon and def.icon or nil,
                    backgroundFit = "contain",
                    children = not hasIcon and {
                        UI.Label {
                            text = string.sub(def.name, 1, 3),
                            fontSize = 12, fontColor = tierColor, fontWeight = "bold",
                        },
                    } or nil,
                },
                isInstrument and "instrument" or "skill", def.tier, 40
            ),
            -- 信息区
            UI.Panel {
                flexGrow = 1, flexShrink = 1, gap = 2,
                children = {
                    UI.Panel {
                        flexDirection = "row", alignItems = "center", gap = 6,
                        children = {
                            FSC.Label("shop.item_name", {
                                text = def.name .. stackInfo,
                                fontColor = COLORS.textPrimary, fontWeight = "bold",
                            }),
                            UI.Panel {
                                paddingHorizontal = 5, paddingVertical = 1,
                                backgroundColor = { tierColor[1], tierColor[2], tierColor[3], 40 },
                                borderRadius = 3,
                                children = {
                                    FSC.Label("shop.item_tier", { text = tierLabel, fontColor = tierColor }),
                                },
                            },
                        },
                    },
                    FSC.Label("shop.item_desc", {
                        text = def.description,
                        fontColor = COLORS.textSecondary,
                    }),
                },
            },
            -- 价格+购买
            UI.Panel {
                alignItems = "center", gap = 4,
                children = {
                    priceLabel,
                    buyBtn,
                },
            },
        },
    }

    cardRef = card

    -- 传奇呼吸动画
    RarityStyle.applyAnimation(card, def.tier, "medium")

    return card
end

-- ============================================================================
-- Create
-- ============================================================================

function ShopScreen.Create(params)
    print("[ShopScreen] Create")
    params_ = params or {}

    -- 进入商店即标记节点完成，防止保存退出后可重复进入
    GameRun.MarkNodeCompleted(params_.mapNodeId, params_.mapLayer)

    local layer = params_.mapLayer or 5
    local gold = GameRun.Get("gold") or 0

    -- 生成商品 (固定槽位: 2入门+1进阶+1专精技艺, 1普通+1调校+1高级乐器)
    local shopSkills = LootUtils.GenerateShopSkills(layer)
    local shopInstruments = LootUtils.GenerateShopInstruments(layer)

    -- HP + 金币标签
    local hp = GameRun.Get("playerHp") or 80
    local maxHp = GameRun.Get("maxPlayerHp") or 80
    local hpLabel = FSC.Label("shop.hp", {
        text = "\u{2764} " .. hp .. "/" .. maxHp,
        fontColor = GT.healGreen, fontWeight = "bold",
        whiteSpace = "nowrap",
    })
    goldLabel_ = FSC.Label("shop.gold", {
        text = "\u{1F4B0} " .. gold,
        fontColor = COLORS.gold, fontWeight = "bold",
        whiteSpace = "nowrap",
    })

    local function RefreshGold()
        if goldLabel_ then
            goldLabel_:SetText("\u{1F4B0} " .. (GameRun.Get("gold") or 0))
        end
    end

    -- 技艺区（竖向卡牌横排，固定最大宽度保证不因分辨率偏移）
    local skillCardRow = UI.Panel {
        maxWidth = 660,  -- 4×150 + 3×10(gap) + 余量
        flexDirection = "row",
        flexWrap = "wrap",
        justifyContent = "center",
        alignSelf = "center",
        gap = 10,
    }
    for _, item in ipairs(shopSkills) do
        skillCardRow:AddChild(CreateSkillShopCard(item, RefreshGold))
    end

    local skillSection = UI.Panel {
        width = "100%", gap = 8,
        alignItems = "center",
        children = {
            UI.Panel {
                flexDirection = "row", alignItems = "center", gap = 6,
                children = {
                    FSC.Label("shop.section", {
                        text = T("shop.skill_section"),
                        fontColor = TC.skillTitle, fontWeight = "bold",
                    }),
                },
            },
            skillCardRow,
        },
    }

    -- 乐器区
    local instrumentSection = UI.Panel {
        width = "100%", gap = 6, marginTop = 12,
        children = {
            UI.Panel {
                flexDirection = "row", alignItems = "center", gap = 6,
                children = {
                    FSC.Label("shop.section", {
                        text = T("shop.instrument_section"),
                        fontColor = COLORS.gold, fontWeight = "bold",
                    }),
                },
            },
        },
    }
    for _, item in ipairs(shopInstruments) do
        instrumentSection:AddChild(CreateShopItem(item, true, RefreshGold))
    end

    bgWidget_ = UI.Panel {
        position = "absolute",
        left = 0, top = 0,
        width = "100%", height = "100%",
        zIndex = 0, pointerEvents = "none",
        backgroundImage = "image/shop.jpg",
        backgroundFit = "cover",
        backgroundPosition = "center",
        opacity = uiProp("shop_bg", "opacity", 0.2),
    }

    root_ = UI.Panel {
        id = "shopRoot",
        width = "100%",
        height = "100%",
        backgroundColor = COLORS.bg,
        children = {
            -- 全屏背景图
            bgWidget_,
            -- 半透明遮罩
            UI.Panel {
                position = "absolute",
                left = 0, top = 0,
                width = "100%", height = "100%",
                zIndex = 0, pointerEvents = "none",
                backgroundColor = TC.overlayBg,
            },
            -- 立绘在 Update 中延迟动态创建（避免闪烁）
            -- 顶部栏
            UI.Panel {
                id = "shopTopBar",
                flexDirection = "row",
                justifyContent = "flex-start",
                alignItems = "center",
                gap = 12,
                paddingHorizontal = 16 + Settings.GetSafeMargin(),
                paddingTop = 10 + Settings.GetSafeMargin(),
                paddingBottom = 10,
                backgroundColor = { 0, 0, 0, 0 },
                borderWidth = { 0, 0, 1, 0 },
                borderColor = { COLORS.accent[1], COLORS.accent[2], COLORS.accent[3], 60 },
                overflow = "hidden",
                zIndex = 5,
                translateX = UIEditOverlay.GetProp("shop_top_bar", "translateX", 0),
                translateY = UIEditOverlay.GetProp("shop_top_bar", "translateY", 0),
                children = {
                    -- DM 纹理背景
                    DMPanel {
                        configKey = "shop.topBar",
                        position = "absolute", left = 0, top = 0,
                        width = "100%", height = "100%",
                        pointerEvents = "none",
                    },
                    UI.Panel {
                        flexDirection = "row", alignItems = "center", gap = 6,
                        children = {
                            FSC.Label("shop.title", {
                                text = T("shop.title"),
                                fontColor = COLORS.accent, fontWeight = "bold",
                            }),
                        },
                    },
                    hpLabel,
                    goldLabel_,
                },
            },

            -- 中间三栏布局：左留白 | 商品列表 | 右留白
            UI.Panel {
                width = "100%", flexGrow = 1,
                flexDirection = "row",
                zIndex = 2,
                children = {
                    -- 左侧留白（给主角立绘）
                    UI.Panel { width = "18%", pointerEvents = "none" },
                    -- 中间商品列表
                    UI.ScrollView {
                        flexGrow = 1, flexShrink = 1,
                        scrollY = true,
                        children = {
                            UI.Panel {
                                width = "100%",
                                paddingHorizontal = 12, paddingVertical = 12,
                                gap = 6,
                                alignItems = "center",
                                children = {
                                    FSC.Label("shop.flavor", {
                                        text = T("shop.flavor"),
                                        fontColor = COLORS.textSecondary,
                                        textAlign = "center",
                                        marginBottom = 6,
                                    }),
                                    skillSection,
                                    instrumentSection,
                                },
                            },
                        },
                    },
                    -- 右侧留白（给老板立绘）
                    UI.Panel { width = "18%", pointerEvents = "none" },
                },
            },

            -- 底部离开按钮已移到绝对定位（见下方 AddChild）
        },
    }

    -- I-4: 确认冲击波粒子层
    particleWidget_ = ParticleWidget { zIndex = 45 }
    root_:AddChild(particleWidget_)

    -- 按钮组 + 离开商店
    local sm_ = Settings.GetSafeMargin()
    local isMobile_ = Settings.IsSmallScreen()
    local navOverlay_ = nil

    local btnSize_ = isMobile_ and 44 or 36
    local btnRadius_ = isMobile_ and 22 or 18
    local btnTint_ = { TC.btnBorder[1] or 180, TC.btnBorder[2] or 180, TC.btnBorder[3] or 180, 255 }
    local navBtn_ = UI.Button {
        text = "\u{1F9ED}",
        width = btnSize_, height = btnSize_,
        fontSize = isMobile_ and 18 or 16,
        backgroundColor = TC.btnBg,
        backgroundImage = "image/btn_lace_frame.png", backgroundFit = "fill",
        imageTint = btnTint_,
        textColor = TC.btnText,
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
        backgroundColor = TC.btnBg,
        backgroundImage = "image/btn_lace_frame.png", backgroundFit = "fill",
        imageTint = btnTint_,
        textColor = TC.btnText,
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
        backgroundColor = TC.btnBg,
        backgroundImage = "image/btn_lace_frame.png", backgroundFit = "fill",
        imageTint = btnTint_,
        textColor = TC.btnText,
        borderWidth = 0,
        borderRadius = btnRadius_,
        onClick = function()
            AudioManager.PlaySFX(SFX.UI_CLICK, 0.5)
            PauseMenu.Open(root_)
        end,
    }

    local leaveOnClick_ = function()
        AudioManager.PlaySFX(SFX.UI_CLICK, 0.6)
        if params_ and params_.mapNodeId then
            ScreenManager.Switch("map", { completedNodeId = params_.mapNodeId })
        else
            ScreenManager.Switch("map")
        end
    end

    if isMobile_ then
        -- 手机端：暂停+乐录+导航放在左上角（右移避开金币文字）
        root_:AddChild(UI.Panel {
            position = "absolute",
            top = 6 + sm_, left = 400 + sm_,
            flexDirection = "row", gap = 8,
            zIndex = 30,
            children = { pauseBtn_, encBtn_, navBtn_ },
        })
        -- 手机端：右中上位置大离开按钮
        local leaveBtn = FSC.Button("shop.leave_btn", {
            text = T("shop.leave"),
            position = "absolute",
            right = "5%", top = "20%",
            width = 120, height = 50,
            backgroundColor = TC.leaveBg,
            textColor = COLORS.textPrimary,
            borderRadius = 8,
            borderWidth = 0,
            backgroundImage = "image/btn_rect_frame.png", backgroundFit = "fill",
            imageTint = { TC.leaveBorder[1] or 150, TC.leaveBorder[2] or 150, TC.leaveBorder[3] or 150, 200 },
            zIndex = 30,
            onClick = leaveOnClick_,
        })
        root_:AddChild(leaveBtn)
        ButtonGlow.flashEntrance(leaveBtn, TC.leaveBorder, 0.3)
        -- 手机端：调音按钮靠近老板立绘手旁区域
        local tuneBtnWidget = CreateTuneButton(function()
            TuningModal.Open(root_, function()
                -- 调音完成：刷新金币 + 每店限一次
                RefreshGold()
                tunedThisShop_ = true
                PlayTuneDissolveEffect(root_)
                DisableTuneButton()
            end)
        end)
        tuneBtnWidget:SetStyle({
            position = "absolute",
            right = "8%", bottom = "15%",
            zIndex = 30,
        })
        root_:AddChild(tuneBtnWidget)
    else
        -- 电脑端：导航+乐录+暂停在右上
        root_:AddChild(UI.Panel {
            position = "absolute",
            top = 6 + sm_, right = 8 + sm_,
            flexDirection = "row", gap = 8,
            zIndex = 30,
            children = { navBtn_, encBtn_, pauseBtn_ },
        })
        -- 电脑端：按钮组下方70px离开按钮
        local leaveBtn = FSC.Button("shop.leave_btn", {
            text = T("shop.leave"),
            position = "absolute",
            right = 8 + sm_, top = 6 + sm_ + 36 + 70,
            width = 140, height = 44,
            backgroundColor = TC.leaveBg,
            textColor = COLORS.textPrimary,
            borderRadius = 8,
            borderWidth = 0,
            backgroundImage = "image/btn_rect_frame.png", backgroundFit = "fill",
            imageTint = { TC.leaveBorder[1] or 150, TC.leaveBorder[2] or 150, TC.leaveBorder[3] or 150, 200 },
            zIndex = 30,
            onClick = leaveOnClick_,
        })
        root_:AddChild(leaveBtn)
        ButtonGlow.flashEntrance(leaveBtn, TC.leaveBorder, 0.3)
        -- 电脑端：调音按钮靠近老板立绘手旁区域
        local tuneBtnWidget = CreateTuneButton(function()
            TuningModal.Open(root_, function()
                -- 调音完成：刷新金币 + 每店限一次
                RefreshGold()
                tunedThisShop_ = true
                PlayTuneDissolveEffect(root_)
                DisableTuneButton()
            end)
        end)
        tuneBtnWidget:SetStyle({
            position = "absolute",
            right = "10%", bottom = "18%",
            zIndex = 30,
        })
        root_:AddChild(tuneBtnWidget)
    end

    -- 立绘延迟动态创建（避免闪烁）
    playerEnterDelay_ = 0.3
    bossEnterDelay_ = 0.5

    -- 编辑按钮（材质+UI布局统一入口，仅GM模式）
    local matEditBtn = MaterialEditOverlay.CreateEditButton("Shop", root_, {
        getUITargets = function()
            return {
                shop_bg = bgWidget_,
                shop_player_portrait = playerPortrait_,
                shop_boss_portrait = bossPortrait_,
                shop_top_bar = root_ and root_:FindById("shopTopBar") or nil,
            }
        end,
    })
    if matEditBtn then root_:AddChild(matEditBtn) end

    -- FSC 字体实时更新由 ScreenManager 全局自动刷新处理（FontStyleConfig.SetupAutoRefresh）

    return root_
end

-- ============================================================================
-- Update / Destroy
-- ============================================================================

function ShopScreen.Update(dt)
    -- 已购卡片淡出移除
    local i = 1
    while i <= #fadeOutQueue_ do
        local entry = fadeOutQueue_[i]
        entry.elapsed = entry.elapsed + dt
        if entry.elapsed < entry.delay then
            -- 等待 LootBeam 飞行
            i = i + 1
        else
            if not entry.started then
                entry.started = true
                RarityStyle.stopAnimation(entry.card)
            end
            -- 手动逐帧淡出（不依赖 transition）
            local fadeT = entry.elapsed - entry.delay
            local t = math.min(fadeT / entry.fadeDur, 1.0)
            local alpha = 1.0 - t
            entry.card:SetStyle({
                opacity = alpha,
                borderColor = { 0, 0, 0, 0 },
                boxShadow = {},
            })
            if entry.dm then
                entry.dm.dmAlpha_ = math.floor(alpha * 255)
            end
            if t >= 1.0 then
                -- 淡出完成，保留占位不移除（原地留白）
                entry.card:SetStyle({ opacity = 0, pointerEvents = "none" })
                if entry.dm then
                    entry.dm.dmAlpha_ = 0
                end
                table.remove(fadeOutQueue_, i)
            else
                i = i + 1
            end
        end
    end

    -- 主角立绘进入动画（手动逐帧动画，不依赖 transition）
    if playerEnterDelay_ then
        playerEnterDelay_ = playerEnterDelay_ - dt
        if playerEnterDelay_ <= 0 then
            playerEnterDelay_ = nil
            playerAnimTime_ = 0
        end
    elseif playerAnimTime_ ~= nil then
        local dur = 0.8
        playerAnimTime_ = playerAnimTime_ + dt
        local t = math.min(playerAnimTime_ / dur, 1.0)
        local ease = 1.0 - (1.0 - t) * (1.0 - t)
        local pTargetOpacity = uiProp("shop_player_portrait", "opacity", 0.5)
        local curOpacity = pTargetOpacity * ease
        local userTransX = uiProp("shop_player_portrait", "translateX", 0)
        local curTransX = userTransX + (-40 * (1.0 - ease))

        if not playerPortrait_ then
            local pHeight = uiProp("shop_player_portrait", "height", 85)
            local pLeft = uiProp("shop_player_portrait", "left", 0)
            local pTransY = uiProp("shop_player_portrait", "translateY", 0)
            playerPortrait_ = UI.Panel {
                position = "absolute",
                left = pLeft, bottom = 0,
                height = pHeight .. "%", aspectRatio = 1438/2048,
                zIndex = 1, pointerEvents = "none",
                backgroundImage = "image/白川泠事件立绘.png",
                backgroundFit = "contain",
                opacity = curOpacity,
                translateX = curTransX,
                translateY = pTransY,
            }
            root_:AddChild(playerPortrait_)
        else
            playerPortrait_:SetStyle({ opacity = curOpacity, translateX = curTransX })
        end

        if t >= 1.0 then playerAnimTime_ = nil end
    end
    -- 老板立绘进入动画（手动逐帧动画）
    if bossEnterDelay_ then
        bossEnterDelay_ = bossEnterDelay_ - dt
        if bossEnterDelay_ <= 0 then
            bossEnterDelay_ = nil
            bossAnimTime_ = 0
        end
    elseif bossAnimTime_ ~= nil then
        local dur = 0.8
        bossAnimTime_ = bossAnimTime_ + dt
        local t = math.min(bossAnimTime_ / dur, 1.0)
        local ease = 1.0 - (1.0 - t) * (1.0 - t)
        local bTargetOpacity = uiProp("shop_boss_portrait", "opacity", 0.5)
        local curOpacity = bTargetOpacity * ease
        local userTransX = uiProp("shop_boss_portrait", "translateX", 0)
        local curTransX = userTransX + (40 * (1.0 - ease))

        if not bossPortrait_ then
            local bHeight = uiProp("shop_boss_portrait", "height", 85)
            local bRight = uiProp("shop_boss_portrait", "right", 0)
            local bTransY = uiProp("shop_boss_portrait", "translateY", 0)
            bossPortrait_ = UI.Panel {
                position = "absolute",
                right = bRight, bottom = 0,
                height = bHeight .. "%", aspectRatio = 1536/2048,
                zIndex = 1, pointerEvents = "none",
                backgroundImage = "image/老板.png",
                backgroundFit = "contain",
                opacity = curOpacity,
                translateX = curTransX,
                translateY = bTransY,
            }
            root_:AddChild(bossPortrait_)
        else
            bossPortrait_:SetStyle({ opacity = curOpacity, translateX = curTransX })
        end

        if t >= 1.0 then bossAnimTime_ = nil end
    end
end

function ShopScreen.Destroy()
    print("[ShopScreen] Destroy")
    -- FSC listener 已迁移到 ScreenManager 全局自动刷新
    if UIEditOverlay.IsOpen() then UIEditOverlay.Close() end
    root_ = nil
    goldLabel_ = nil
    params_ = nil
    playerPortrait_ = nil
    bossPortrait_ = nil
    bgWidget_ = nil
    particleWidget_ = nil
    playerEnterDelay_ = nil
    bossEnterDelay_ = nil
    playerAnimTime_ = nil
    bossAnimTime_ = nil
    encBtn_ = nil
    fadeOutQueue_ = {}
    tuneBtn_ = nil
    tunePriceLabel_ = nil
    tunedThisShop_ = false
end

return ShopScreen

