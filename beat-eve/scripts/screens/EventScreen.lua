-- ============================================================================
-- EventScreen - 奇遇事件界面
-- 8个随机事件，每个有2-3个选项
-- ============================================================================

local UI = require("urhox-libs/UI")
local ScreenManager = require("core.ScreenManager")
local GameRun = require("core.GameRun")
local AudioManager = require("core.AudioManager")
-- LootUtils, SkillData, InstrumentData, EnemyData, MapData → 已迁移至 EventScreenEvents.lua
local PauseMenu = require("widgets.PauseMenu")
local EncyclopediaModal = require("widgets.EncyclopediaModal")
local NavigationOverlay = require("widgets.NavigationOverlay")
local SeedManager = require("core.SeedManager")
local SaveManager = require("core.SaveManager")
local CareerManager = require("core.CareerManager")
local Settings = require("core.Settings")

local UIEditOverlay = require("widgets.UIEditOverlay")
local MaterialEditOverlay = require("widgets.MaterialEditOverlay")
local RarityStyle = require("ui.RarityStyle")
local LootBeam = require("ui.LootBeam")
local GT = require("core.GameTheme")
local DMPanel = require("widgets.DMPanel")
local FSC = require("core.FontStyleConfig")

FSC.RegisterBatch({
    ["event.title"]         = { "display", 22 },
    ["event.desc"]          = { "wenkai", 14 },
    ["event.option"]        = { "wenkai", 15 },
    ["event.option_detail"] = { "wenkai", 11 },
    ["event.result_title"]  = { "display", 18 },
    ["event.result_desc"]   = { "wenkai", 13 },
})

local SFX = AudioManager.SFX

local EventScreen = {}

-- ============================================================================
-- 事件数据子模块 → screens.EventScreenEvents
-- ============================================================================
local EventEvents = require("screens.EventScreenEvents")

local currentEventCtx_ = nil  -- { id = "rooftop", label = "天台练习" } | nil
local encBtn_ = nil  -- 乐录按钮引用（流光吸收目标）
local matEditBtn_ = nil



--- 读取 UI 布局覆盖值
---@param elementId string
---@param prop string
---@param default any
---@return any
local function uiProp(elementId, prop, default)
    local ctx = currentEventCtx_ and currentEventCtx_.id or nil
    return UIEditOverlay.GetProp(elementId, prop, default, ctx)
end

---@type Widget|nil
local root_ = nil
local params_ = nil
local chosen_ = false
local returnTimer_ = nil
local portraitWidget_ = nil
local bgWidget_ = nil  -- 背景图 widget 引用（编辑模式用）
local portraitEnterDelay_ = nil
local portraitAnimTime_ = nil  -- 手动动画计时器
local optionsPanel_ = nil  -- 选项面板（含 DMPanel，WillHide 需要）
local resultPanel_ = nil   -- 结果面板（含 DMPanel，WillHide 需要）

-- 颜色常量（从 GameTheme 获取）
local COLORS = GT.screenColors("event")

-- 事件背景图映射（来自子模块）
local EVENT_BG_MAP = EventEvents.EVENT_BG_MAP

-- ============================================================================
-- 绑定事件子模块依赖（CheckNonBattleDeath / EVENTS 定义在 EventScreenEvents.lua）
-- ============================================================================
EventEvents.Bind({
    EventScreen     = EventScreen,
    getParams       = function() return params_ end,
    setReturnTimer  = function(v) returnTimer_ = v end,
    setParamsField  = function(k, v)
        params_ = params_ or {}
        params_[k] = v
    end,
})

local EVENTS = EventEvents.EVENTS

-- 暴露事件列表供 DebugPanel 读取
EventScreen.EVENTS = EVENTS


--- 获取事件（含覆盖）：覆盖 title/desc/minLayer/maxLayer 和选项 text/hint/goldCost
---@param ev table 原始事件
---@return table 合并后的事件
function EventScreen.ApplyEventOverride(ev)
    local DataOverride = require("core.DataOverride")
    local ovs = DataOverride.GetOverrides("events")
    local itemOv = ovs[ev.id]
    if not itemOv or next(itemOv) == nil then return ev end

    -- 浅拷贝事件
    local copy = {}
    for k, v in pairs(ev) do copy[k] = v end

    -- 覆盖顶层字段
    for _, f in ipairs({ "title", "desc", "minLayer", "maxLayer" }) do
        if itemOv[f] ~= nil then copy[f] = itemOv[f] end
    end

    -- 覆盖选项字段
    if itemOv.options and copy.options then
        local newOpts = {}
        for i, opt in ipairs(copy.options) do
            local optOv = itemOv.options[tostring(i)]
            if optOv then
                local optCopy = {}
                for k, v in pairs(opt) do optCopy[k] = v end
                for _, f in ipairs({ "text", "hint", "goldCost" }) do
                    if optOv[f] ~= nil then optCopy[f] = optOv[f] end
                end
                -- 合并 params 覆盖（逐字段合并，保留未覆盖的原始值）
                if optOv.params and opt.params then
                    local paramsCopy = {}
                    for k, v in pairs(opt.params) do paramsCopy[k] = v end
                    for k, v in pairs(optOv.params) do paramsCopy[k] = v end
                    optCopy.params = paramsCopy
                end
                newOpts[i] = optCopy
            else
                newOpts[i] = opt
            end
        end
        copy.options = newOpts
    end

    return copy
end

-- ============================================================================
-- 显示结果
-- ============================================================================

---@param panel Widget
---@param title string
---@param detail string
---@param color table|nil
---@param opts table|nil  { icon = "Textures/...", tier = "beginner"|"advanced"|... }
function EventScreen._ShowResult(panel, title, detail, color, opts)
    panel:ClearChildren()
    -- 构建子元素列表
    local cardChildren = {}
    -- 可选图标
    local iconPath = opts and opts.icon
    local hasIcon = iconPath and #iconPath > 0
    local tier = opts and opts.tier
    -- 品阶颜色（如有）
    local tierColor = tier and RarityStyle.getColor(tier) or nil

    if hasIcon then
        -- 图标框使用品阶颜色
        local iconBgColor = tierColor
            and { tierColor[1], tierColor[2], tierColor[3], 30 }
            or { (color or COLORS.textPrimary)[1], (color or COLORS.textPrimary)[2], (color or COLORS.textPrimary)[3], 30 }
        -- 根据 tier 推断类型：skill tiers = beginner/advanced/expert
        local SKILL_TIERS = { beginner = true, advanced = true, expert = true }
        local itemType = (tier and SKILL_TIERS[tier]) and "skill" or "instrument"
        local iconPanel = UI.Panel {
            width = 48, height = 48,
            backgroundColor = iconBgColor,
            justifyContent = "center", alignItems = "center",
            backgroundImage = iconPath,
            backgroundFit = "contain",
        }
        -- 花边框覆盖层（品阶色染色）
        if tier then
            cardChildren[#cardChildren + 1] = RarityStyle.wrapWithFrame(iconPanel, itemType, tier, 48)
        else
            cardChildren[#cardChildren + 1] = iconPanel
        end
    end
    cardChildren[#cardChildren + 1] = FSC.Label("event.result_title", {
        text = title,
        fontColor = tierColor or color or COLORS.textPrimary, fontWeight = "bold",
        textAlign = "center",
    })
    -- detail 支持 \n 分行，每行独立 Label
    if detail and detail ~= "" then
        for line in detail:gmatch("[^\n]+") do
            cardChildren[#cardChildren + 1] = FSC.Label("event.result_desc", {
                text = line,
                fontColor = COLORS.textSecondary,
                textAlign = "center",
            })
        end
    end

    -- 结果卡片：有品阶时使用裱框样式
    local cardStyle = {
        alignItems = "center", gap = 6,
        backgroundColor = { 0, 0, 0, 0 },
        borderRadius = 12, borderWidth = 1,
        borderColor = COLORS.resultCardBorder,
        paddingVertical = 14, paddingHorizontal = 24,
        overflow = "hidden",
    }
    if tier then
        local rarityStyle = RarityStyle.getStyle(tier, "medium")
        cardStyle.borderWidth = rarityStyle.base.borderWidth
        cardStyle.borderColor = rarityStyle.base.borderColor
        cardStyle.boxShadow = rarityStyle.base.boxShadow
    end
    -- 在子元素最前面插入 DMPanel 纹理背景
    table.insert(cardChildren, 1, DMPanel {
        configKey = "event.resultCard",
        position = "absolute", left = 0, top = 0,
        width = "100%", height = "100%",
        pointerEvents = "none",
    })
    cardStyle.children = cardChildren

    local resultCard = UI.Panel(cardStyle)
    panel:AddChild(resultCard)
    panel:SetStyle({ opacity = 1 })
    returnTimer_ = 2.5

    -- 品阶动画（呼吸光效）
    if tier then
        RarityStyle.applyAnimation(resultCard, tier, "medium")
    end

    -- 流光吸收效果（有图标 = 获得了技艺/乐器）
    if hasIcon and root_ and encBtn_ then
        local beamColor = tierColor or color
        -- 从结果卡片中心飞向乐录按钮
        local cl = resultCard:GetAbsoluteLayout()
        local fx = cl and (cl.x + cl.w * 0.5) or (graphics:GetWidth() / graphics:GetDPR() * 0.5)
        local fy = cl and (cl.y + cl.h * 0.5) or (graphics:GetHeight() / graphics:GetDPR() * 0.5)
        LootBeam.play(root_, fx, fy, encBtn_, { color = beamColor })
    end
end

-- ============================================================================
-- Create
-- ============================================================================

function EventScreen.Create(params)
    print("[EventScreen] Create")
    params_ = params or {}
    chosen_ = false
    returnTimer_ = nil

    -- 过滤可用事件（楼层限制 + 唯一性），应用覆盖后的 minLayer/maxLayer
    local layer = params_.mapLayer or 1
    local usedEvents = GameRun.Get("usedEvents") or {}
    local availableEvents = {}
    for _, ev in ipairs(EVENTS) do
        local ov = EventScreen.ApplyEventOverride(ev)
        local minL = ov.minLayer or 1
        local maxL = ov.maxLayer or 99
        if layer >= minL and layer <= maxL and not usedEvents[ev.id] then
            table.insert(availableEvents, ev)
        end
    end
    -- 如果全被用过了，放开唯一性限制（只保留楼层限制）
    if #availableEvents == 0 then
        for _, ev in ipairs(EVENTS) do
            local ov = EventScreen.ApplyEventOverride(ev)
            local minL = ov.minLayer or 1
            local maxL = ov.maxLayer or 99
            if layer >= minL and layer <= maxL then
                table.insert(availableEvents, ev)
            end
        end
    end
    -- 如果还是空（不太可能），用全部事件
    if #availableEvents == 0 then
        availableEvents = EVENTS
    end

    -- dev 模式可指定事件 ID
    local event
    if params_.eventId then
        for _, ev in ipairs(EVENTS) do
            if ev.id == params_.eventId then
                event = ev
                break
            end
        end
    end
    -- 未指定或未找到则随机选一个
    if not event then
        event = availableEvents[SeedManager.Random("event", 1, #availableEvents)]
    end

    -- 应用数据覆盖（title/desc/minLayer/maxLayer/options文本）
    event = EventScreen.ApplyEventOverride(event)

    -- 记录已用事件（唯一性）
    usedEvents[event.id] = true
    GameRun.Set("usedEvents", usedEvents)

    -- per-event UI 覆盖上下文
    currentEventCtx_ = { id = event.id, label = event.title or event.id }

    -- 结果面板
    resultPanel_ = UI.Panel {
        id = "eventResult",
        width = "100%",
        alignItems = "center",
        gap = 6,
        paddingVertical = 10,
        opacity = 0,
        transition = "opacity 0.4s easeOut",
    }

    -- 选项按钮区
    optionsPanel_ = UI.Panel {
        id = "eventOptions",
        width = "100%",
        gap = 10,
        paddingHorizontal = 24,
        alignItems = "center",
        transition = "opacity 0.3s easeOut",
    }

    local currentGold = GameRun.Get("gold") or 0

    for _, opt in ipairs(event.options) do
        -- 检查金币是否足够
        local canAfford = true
        if opt.goldCost and opt.goldCost > 0 then
            canAfford = currentGold >= opt.goldCost
        end

        local btnBorder = canAfford
            and GT.withAlpha(COLORS.accent, 100)
            or COLORS.disabledBorder
        local textColor = canAfford and COLORS.textPrimary or COLORS.disabledText
        local hintColor = canAfford and COLORS.textSecondary or COLORS.disabledHint
        local hintText = opt.hint
        if not canAfford then
            hintText = opt.hint .. "  (金币不足)"
        end

        local btn = UI.Button {
            text = "",
            width = "85%",
            height = 70,
            backgroundColor = { 0, 0, 0, 0 },
            borderWidth = 1,
            borderColor = btnBorder,
            borderRadius = 10,
            overflow = "hidden",
            disabled = not canAfford,
            opacity = canAfford and 1.0 or 0.5,
            transition = "opacity 0.3s easeOut",
            onClick = function()
                if chosen_ then return end
                if not canAfford then return end
                chosen_ = true
                -- 立即标记节点完成，防止保存退出后可重复进入
                GameRun.MarkNodeCompleted(params_ and params_.mapNodeId, params_ and params_.mapLayer)
                -- 淡出所有选项按钮（包括 disabled 的）
                for _, child in ipairs(optionsPanel_:GetChildren()) do
                    child:SetStyle({ opacity = 0 })
                end
                -- 收缩选项面板高度为0，避免 resultPanel 出现时将淡出中的选项顶上去
                -- visibility:hidden 使 renderWidgetTree 跳过 DMPanel 渲染
                optionsPanel_:SetStyle({ height = 0, overflow = "hidden", opacity = 0, visibility = "hidden" })
                opt.execute(resultPanel_, opt)
            end,
        }
        -- DMPanel 纹理背景
        btn:AddChild(DMPanel {
            configKey = "event.optionButton",
            position = "absolute", left = 0, top = 0,
            width = "100%", height = "100%",
            pointerEvents = "none",
        })
        btn:AddChild(UI.Panel {
            width = "100%", alignItems = "center", gap = 3,
            pointerEvents = "none",
            children = {
                FSC.Label("event.option", {
                    text = opt.text,
                    fontColor = textColor, fontWeight = "bold",
                    pointerEvents = "none",
                }),
                FSC.Label("event.option_detail", {
                    text = hintText,
                    fontColor = hintColor,
                    pointerEvents = "none",
                }),
            },
        })
        optionsPanel_:AddChild(btn)
    end

    -- 背景图路径
    local bgImage = EVENT_BG_MAP[event.id]

    -- 白川泠立绘延迟创建（避免闪烁，在 Update 中动态添加）
    portraitWidget_ = nil

    -- 背景图 widget（需要引用以支持编辑模式）
    bgWidget_ = bgImage and UI.Panel {
        position = "absolute",
        left = 0, top = 0,
        width = "100%", height = "100%",
        zIndex = 0, pointerEvents = "none",
        backgroundImage = bgImage,
        backgroundFit = "cover",
        backgroundPosition = "center",
        opacity = uiProp("event_bg", "opacity", 0.25),
    } or nil

    root_ = UI.Panel {
        id = "eventRoot",
        width = "100%",
        height = "100%",
        backgroundColor = COLORS.bg,
        children = {
            -- 全屏背景图层
            bgWidget_,

            -- 半透明遮罩（让文字更清晰）
            bgImage and UI.Panel {
                position = "absolute",
                left = 0, top = 0,
                width = "100%", height = "100%",
                zIndex = 0, pointerEvents = "none",
                backgroundColor = COLORS.overlayBg,
            } or nil,

            -- 三栏布局：左留白 | 中间内容 | 右留白（避免立绘遮挡文字）
            UI.Panel {
                width = "100%", flexGrow = 1,
                flexDirection = "row",
                zIndex = 2,
                children = {
                    -- 左侧留白（给立绘）
                    UI.Panel { width = "18%", pointerEvents = "none" },
                    -- 中间内容区
                    UI.Panel {
                        flexGrow = 1, flexShrink = 1,
                        justifyContent = "center",
                        alignItems = "center",
                        gap = 16,
                        children = {
                            -- 事件图标
                            UI.Label {
                                text = "\u{2753}",
                                fontSize = 40,
                            },
                            -- 标题 + 状态栏
                            FSC.Label("event.title", {
                                text = event.title,
                                fontColor = COLORS.accent,
                                fontWeight = "bold",
                            }),
                            UI.Panel {
                                flexDirection = "row", gap = 16, alignItems = "center",
                                children = {
                                    UI.Label {
                                        text = "\u{2764} " .. (GameRun.Get("playerHp") or 80) .. "/" .. (GameRun.Get("maxPlayerHp") or 80),
                                        fontSize = 13, fontColor = COLORS.healGreen,
                                        whiteSpace = "nowrap",
                                    },
                                    UI.Label {
                                        text = "\u{1F4B0} " .. (GameRun.Get("gold") or 0),
                                        fontSize = 13, fontColor = COLORS.gold,
                                        whiteSpace = "nowrap",
                                    },
                                },
                            },
                            -- 描述
                            FSC.Label("event.desc", {
                                text = event.desc,
                                fontColor = COLORS.textSecondary,
                                textAlign = "center",
                                paddingHorizontal = 12,
                            }),

                            -- 选项
                            optionsPanel_,

                            -- 结果
                            resultPanel_,
                        },
                    },
                    -- 右侧留白
                    UI.Panel { width = "5%", pointerEvents = "none" },
                },
            },
        },
    }

    -- 按钮组（暂停/乐录/导航）— 手机端左上角，电脑端右上角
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
        borderWidth = 0, borderRadius = btnRadius_,
        onClick = function()
            if chosen_ or returnTimer_ or navOverlay_ then return end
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
        borderWidth = 0, borderRadius = btnRadius_,
        onClick = function()
            if chosen_ or returnTimer_ then return end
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
        borderWidth = 0, borderRadius = btnRadius_,
        onClick = function()
            if chosen_ or returnTimer_ then return end
            AudioManager.PlaySFX(SFX.UI_CLICK, 0.5)
            PauseMenu.Open(root_)
        end,
    }

    local btnGroupProps_ = {
        position = "absolute",
        top = 6 + sm_,
        flexDirection = "row", gap = 8,
        zIndex = 30,
    }
    if isMobile_ then
        btnGroupProps_.left = 200 + sm_
        btnGroupProps_.children = { pauseBtn_, encBtn_, navBtn_ }
    else
        btnGroupProps_.right = 8 + sm_
        btnGroupProps_.children = { navBtn_, encBtn_, pauseBtn_ }
    end
    root_:AddChild(UI.Panel(btnGroupProps_))

    -- 延迟触发白川泠立绘进入动画（0.3秒后动态创建并滑入）
    portraitEnterDelay_ = 0.3

    -- 编辑按钮（材质+UI布局统一入口，仅GM模式）
    matEditBtn_ = MaterialEditOverlay.CreateEditButton("Event", root_, {
        getUITargets = function()
            return {
                event_bg = bgWidget_,
                event_portrait = portraitWidget_,
            }
        end,
        contextInfo = currentEventCtx_,
    })
    if matEditBtn_ then root_:AddChild(matEditBtn_) end

    return root_
end

-- ============================================================================
-- Update / Destroy
-- ============================================================================

function EventScreen.Update(dt)
    -- 白川泠立绘进入动画（手动逐帧动画，不依赖 transition）
    if portraitEnterDelay_ then
        portraitEnterDelay_ = portraitEnterDelay_ - dt
        if portraitEnterDelay_ <= 0 then
            portraitEnterDelay_ = nil
            portraitAnimTime_ = 0
        end
    elseif portraitAnimTime_ ~= nil then
        local dur = 0.8  -- 动画时长
        portraitAnimTime_ = portraitAnimTime_ + dt
        local t = math.min(portraitAnimTime_ / dur, 1.0)
        -- easeOut: 1 - (1-t)^2
        local ease = 1.0 - (1.0 - t) * (1.0 - t)
        local targetOpacity = uiProp("event_portrait", "opacity", 0.6)
        local curOpacity = targetOpacity * ease
        local userTransX = uiProp("event_portrait", "translateX", 0)
        local curTransX = userTransX + (-40 * (1.0 - ease))

        if not portraitWidget_ then
            -- 首帧：创建立绘，初始 opacity=0 不可见
            local pHeight = uiProp("event_portrait", "height", 85)
            local pLeft = uiProp("event_portrait", "left", 0)
            local pTransY = uiProp("event_portrait", "translateY", 0)
            portraitWidget_ = UI.Panel {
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
            root_:AddChild(portraitWidget_)
        else
            portraitWidget_:SetStyle({ opacity = curOpacity, translateX = curTransX })
        end

        if t >= 1.0 then
            portraitAnimTime_ = nil  -- 动画结束
        end
    end

    if returnTimer_ then
        -- 编辑模式下暂停倒计时，防止结果卡在编辑时消失
        if not (UIEditOverlay.IsOpen() or MaterialEditOverlay.IsOpen()) then
            returnTimer_ = returnTimer_ - dt
            if returnTimer_ <= 0 then
                returnTimer_ = nil
                -- 死亡：清存档后返回标题（与战斗死亡一致）
                if params_ and params_.deathReturn then
                    local skills = GameRun.Get("skills") or {}
                    local relics = GameRun.Get("relics") or {}
                    local skillCount = 0
                    for _ in pairs(skills) do skillCount = skillCount + 1 end
                    local relicCount = 0
                    for _ in pairs(relics) do relicCount = relicCount + 1 end
                    local completedNodes = GameRun.Get("completedNodes") or {}
                    local defeated = 0
                    for _ in pairs(completedNodes) do defeated = defeated + 1 end
                    CareerManager.RecordRun("loss", {
                        layer = GameRun.Get("currentLayer") or 0,
                        seed = SeedManager.GetSeed(),
                        enemiesDefeated = defeated,
                        skills = skillCount,
                        relics = relicCount,
                    })
                    SaveManager.ClearSave()
                    ScreenManager.Switch("title")
                    return
                end
                -- 正常：返回地图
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
function EventScreen.CancelAutoReturn()
    returnTimer_ = nil
end

--- 屏幕切换前清理（backgroundImage 不继承父级 opacity，必须直接设 0）
function EventScreen.WillHide()
    if not root_ then return end
    local fadeStyle = { opacity = 0 }
    local hideStyle = { opacity = 0, visibility = "hidden" }  -- visibility:hidden 使 renderWidgetTree 跳过 DMPanel 渲染
    -- backgroundImage 元素：直接 opacity=0 (BUG-15 Pattern 21)
    if portraitWidget_ then portraitWidget_:SetStyle(fadeStyle) end
    if bgWidget_ then bgWidget_:SetStyle(fadeStyle) end
    -- optionsPanel 含 event.optionButton DMPanel（NanoVG 渲染，不继承父级 opacity）
    if optionsPanel_ then optionsPanel_:SetStyle(hideStyle) end
    -- resultPanel 含 event.resultCard / event.bossInfo DMPanel
    if resultPanel_ then resultPanel_:SetStyle(hideStyle) end
    -- matEditBtn
    if matEditBtn_ then matEditBtn_:SetStyle(fadeStyle) end
end

function EventScreen.Destroy()
    print("[EventScreen] Destroy")
    if UIEditOverlay.IsOpen() then UIEditOverlay.Close() end
    if MaterialEditOverlay.IsOpen and MaterialEditOverlay.IsOpen() then
        MaterialEditOverlay.Close()
    end
    root_ = nil
    params_ = nil
    returnTimer_ = nil
    portraitWidget_ = nil
    bgWidget_ = nil
    portraitEnterDelay_ = nil
    portraitAnimTime_ = nil
    encBtn_ = nil
    matEditBtn_ = nil
    optionsPanel_ = nil
    resultPanel_ = nil
end

return EventScreen

