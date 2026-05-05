-- ============================================================================
-- UIEditOverlay - UI 可视化编辑模式 (PPT式拖拽)
-- 在游戏屏幕上叠加可拖拽编辑框，实时调整立绘/背景的位置、大小、透明度
-- 通过 DataOverride 持久化，屏幕加载时自动应用
-- ============================================================================

local UI = require("urhox-libs/UI")
local DataOverride = require("core.DataOverride")
local AudioManager = require("core.AudioManager")
local GM = require("core.GM")

local UIEditOverlay = {}

-- ============================================================================
-- 颜色
-- ============================================================================
local C = {
    handle    = { 100, 200, 255, 220 },
    border    = { 100, 200, 255, 100 },
    selected  = { 255, 200, 60, 255 },
    selBorder = { 255, 200, 60, 150 },
    text      = { 255, 255, 255, 230 },
    bg        = { 20, 15, 40, 220 },
    dim       = { 160, 150, 180, 200 },
    green     = { 100, 200, 100, 255 },
    orange    = { 255, 180, 60, 255 },
    red       = { 255, 100, 100, 255 },
    panel     = { 30, 22, 50, 240 },
    btnBg     = { 60, 45, 90, 200 },
    btnActive = { 80, 60, 130, 230 },
}

-- ============================================================================
-- 可编辑元素注册表
-- ============================================================================

--- 属性范围定义
local PROP_DEFS = {
    opacity    = { label = "透明度", min = 0,    max = 100,  fmt = "%.0f%%", scale = 100 },
    height     = { label = "高度%",  min = 20,   max = 120,  fmt = "%.0f" },
    translateX = { label = "X偏移",  min = -400, max = 400,  fmt = "%.0f" },
    translateY = { label = "Y偏移",  min = -400, max = 400,  fmt = "%.0f" },
    left       = { label = "左边距", min = -200, max = 500,  fmt = "%.0f" },
    right      = { label = "右边距", min = -200, max = 500,  fmt = "%.0f" },
    scale      = { label = "缩放",   min = 30,   max = 200,  fmt = "%.0f%%", scale = 100 },
    bottom     = { label = "底边距", min = -200, max = 200,  fmt = "%.0f" },
    widthPx    = { label = "宽度",   min = 100,  max = 1200, fmt = "%.0f" },
    heightPx   = { label = "高度",   min = 50,   max = 600,  fmt = "%.0f" },
}

--- 屏幕可编辑元素注册表
---@type table<string, table[]>
UIEditOverlay.ELEMENTS = {
    Event = {
        {
            id = "event_bg", label = "事件背景",
            defaults = { opacity = 0.25 },
            props = { "opacity" },
            draggable = false, -- 背景不可拖
        },
        {
            id = "event_portrait", label = "玩家立绘",
            defaults = { height = 85, opacity = 0.6, translateX = 0, translateY = 0, left = 0 },
            props = { "height", "opacity", "translateX", "translateY", "left" },
            draggable = true,
            dragProps = { x = "translateX", y = "translateY" },
        },
    },
    Shop = {
        {
            id = "shop_bg", label = "商店背景",
            defaults = { opacity = 0.2 },
            props = { "opacity" },
            draggable = false,
        },
        {
            id = "shop_player_portrait", label = "玩家立绘",
            defaults = { height = 85, opacity = 0.5, translateX = 0, translateY = 0, left = 0 },
            props = { "height", "opacity", "translateX", "translateY", "left" },
            draggable = true,
            dragProps = { x = "translateX", y = "translateY" },
        },
        {
            id = "shop_boss_portrait", label = "老板立绘",
            defaults = { height = 85, opacity = 0.5, translateX = 0, translateY = 0, right = 0 },
            props = { "height", "opacity", "translateX", "translateY", "right" },
            draggable = true,
            dragProps = { x = "translateX", y = "translateY" },
        },
        {
            id = "shop_top_bar", label = "顶部栏",
            defaults = { translateX = 0, translateY = 0 },
            props = { "translateX", "translateY" },
            draggable = true,
            dragProps = { x = "translateX", y = "translateY" },
        },
    },
    Rest = {
        {
            id = "rest_bg", label = "休息背景",
            defaults = { opacity = 0.25 },
            props = { "opacity" },
            draggable = false,
        },
    },
    Title = {
        {
            id = "title_bg", label = "标题背景",
            defaults = { opacity = 1.0 },
            props = { "opacity" },
            draggable = false,
        },
        {
            id = "title_logo", label = "标题Logo",
            defaults = { translateX = 0, translateY = 0, scale = 1.0, widthPx = 720, heightPx = 360 },
            props = { "translateX", "translateY", "scale", "widthPx", "heightPx" },
            draggable = true,
            dragProps = { x = "translateX", y = "translateY" },
        },
        {
            id = "title_menu", label = "菜单",
            defaults = { translateX = 0, translateY = 0, scale = 1.5 },
            props = { "translateX", "translateY", "scale" },
            draggable = true,
            dragProps = { x = "translateX", y = "translateY" },
        },
        {
            id = "title_settings", label = "设置按钮",
            defaults = { translateX = 0, translateY = 0 },
            props = { "translateX", "translateY" },
            draggable = true,
            dragProps = { x = "translateX", y = "translateY" },
        },
    },
    Battle = {
        {
            id = "battle_player_portrait", label = "玩家立绘",
            defaults = { height = 75, translateX = 0, translateY = 0 },
            props = { "height", "translateX", "translateY" },
            draggable = true,
            dragProps = { x = "translateX", y = "translateY" },
        },
        {
            id = "battle_enemy_portrait", label = "敌方立绘",
            defaults = { height = 70, translateX = 0, translateY = 0 },
            props = { "height", "translateX", "translateY" },
            draggable = true,
            dragProps = { x = "translateX", y = "translateY" },
        },
        {
            id = "battle_player_info", label = "玩家信息",
            defaults = { translateX = 0, translateY = 0 },
            props = { "translateX", "translateY" },
            draggable = true,
            dragProps = { x = "translateX", y = "translateY" },
        },
        {
            id = "battle_enemy_info", label = "敌方信息",
            defaults = { translateX = 0, translateY = 0 },
            props = { "translateX", "translateY" },
            draggable = true,
            dragProps = { x = "translateX", y = "translateY" },
        },
        {
            id = "battle_intent", label = "意图标签",
            defaults = { translateX = 0, translateY = 0, scale = 1.0 },
            props = { "translateX", "translateY", "scale" },
            draggable = true,
            dragProps = { x = "translateX", y = "translateY" },
        },
        {
            id = "battle_player_loadout", label = "玩家装备",
            defaults = { translateX = 0, translateY = 0, opacity = 1.0 },
            props = { "translateX", "translateY", "opacity" },
            draggable = true,
            dragProps = { x = "translateX", y = "translateY" },
        },
        {
            id = "battle_enemy_loadout", label = "敌方装备",
            defaults = { translateX = 0, translateY = 0, opacity = 1.0 },
            props = { "translateX", "translateY", "opacity" },
            draggable = true,
            dragProps = { x = "translateX", y = "translateY" },
        },
        {
            id = "battle_skill_zone", label = "技能按钮区",
            defaults = { translateX = 0, translateY = 0 },
            props = { "translateX", "translateY" },
            draggable = true,
            dragProps = { x = "translateX", y = "translateY" },
        },
        {
            id = "battle_rhythm_btn", label = "跟拍按钮",
            defaults = { translateX = 0, translateY = 0, scale = 1.0 },
            props = { "translateX", "translateY", "scale" },
            draggable = true,
            dragProps = { x = "translateX", y = "translateY" },
        },
    },
    Map = {
        {
            id = "map_bg", label = "地图背景",
            defaults = { opacity = 1.0 },
            props = { "opacity" },
            draggable = false,
        },
        {
            id = "map_top_bar", label = "顶部状态栏",
            defaults = { translateX = 0, translateY = 0 },
            props = { "translateX", "translateY" },
            draggable = true,
            dragProps = { x = "translateX", y = "translateY" },
        },
        {
            id = "map_legend", label = "导航图例",
            defaults = { translateX = 0, translateY = 0, opacity = 1.0 },
            props = { "translateX", "translateY", "opacity" },
            draggable = true,
            dragProps = { x = "translateX", y = "translateY" },
        },
    },
}

-- ============================================================================
-- 覆盖值读写
-- ============================================================================

--- 检查某个 context 是否启用了独立设置（_custom 标志）
---@param context string|nil
---@return boolean
function UIEditOverlay.IsCustomEnabled(context)
    if not context then return false end
    local ovs = DataOverride.GetOverrides("uiLayout")
    return ovs["_custom:" .. context] == true
end

--- 获取元素的编辑属性（合并默认值 + 覆盖值，根据 _custom 标志决定是否读 specific）
--- 当 _custom:<context> 为 true 时：defaults → 全局 → context 特定
--- 当 _custom:<context> 为 false/不存在时：defaults → 全局（跳过 specific）
---@param elementId string
---@param defaults table
---@param context string|nil 上下文 ID（如 enemyId / eventId），用于分层覆盖
---@return table
function UIEditOverlay.GetElementStyle(elementId, defaults, context)
    local ovs = DataOverride.GetOverrides("uiLayout")
    local merged = {}
    for k, v in pairs(defaults) do merged[k] = v end
    -- 先合并全局覆盖
    local ov = ovs[elementId]
    if ov and type(ov) == "table" then
        for k, v in pairs(ov) do
            if type(v) ~= "table" then merged[k] = v end
        end
    end
    -- 仅当 _custom 启用时，再合并 context 特定覆盖
    if context and ovs["_custom:" .. context] == true then
        local cov = ovs[elementId .. ":" .. context]
        if cov and type(cov) == "table" then
            for k, v in pairs(cov) do
                if type(v) ~= "table" then merged[k] = v end
            end
        end
    end
    return merged
end

--- 获取单个属性值（根据 _custom 标志决定回退链）
--- _custom 启用：context特定 -> 全局 -> default
--- _custom 未启用：全局 -> default
---@param elementId string
---@param prop string
---@param default any
---@param context string|nil 上下文 ID（如 enemyId / eventId）
---@return any
function UIEditOverlay.GetProp(elementId, prop, default, context)
    local ovs = DataOverride.GetOverrides("uiLayout")
    -- 仅当 _custom 启用时查 context 特定
    if context and ovs["_custom:" .. context] == true then
        local cov = ovs[elementId .. ":" .. context]
        if cov and cov[prop] ~= nil and type(cov[prop]) ~= "table" then
            return cov[prop]
        end
    end
    -- 再查全局
    local ov = ovs[elementId]
    if ov and ov[prop] ~= nil and type(ov[prop]) ~= "table" then
        return ov[prop]
    end
    return default
end

--- 获取当前 scope 对应的属性值（编辑面板专用）
--- global 模式：defaults + 全局覆盖
--- specific 模式：defaults + 全局覆盖 + context 特定覆盖（完整链，用于编辑时看到有效基线）
---@param elementId string
---@param defaults table
---@param context string|nil
---@param scope string "global"|"specific"
---@return table
function UIEditOverlay.GetScopedStyle(elementId, defaults, context, scope)
    local ovs = DataOverride.GetOverrides("uiLayout")
    local merged = {}
    for k, v in pairs(defaults) do merged[k] = v end
    -- 总是先合并全局覆盖
    local ov = ovs[elementId]
    if ov and type(ov) == "table" then
        for k, v in pairs(ov) do
            if type(v) ~= "table" then merged[k] = v end
        end
    end
    -- specific 模式下再合并 context 覆盖
    if scope == "specific" and context then
        local cov = ovs[elementId .. ":" .. context]
        if cov and type(cov) == "table" then
            for k, v in pairs(cov) do
                if type(v) ~= "table" then merged[k] = v end
            end
        end
    end
    return merged
end

--- 设置单个属性
---@param elementId string
---@param prop string
---@param value any
---@param oldValue any|nil
function UIEditOverlay.SetProp(elementId, prop, value, oldValue)
    DataOverride.SetProp("uiLayout", elementId, prop, value, oldValue)
end

-- ============================================================================
-- 编辑模式状态
-- ============================================================================

local editing_ = false
local currentScreen_ = nil
local targets_ = {}            -- { [elementId] = widget }
local overlayWidgets_ = {}     -- { [elementId] = overlayWidget }
local selectedId_ = nil
local propsPanel_ = nil
local toolbarWidget_ = nil
local parentWidget_ = nil
local onClose_ = nil
local dragStartValues_ = {}    -- 拖拽开始时的属性值
local savedPointerEvents_ = {} -- { [elementId] = originalPointerEvents } 保存原始 pointerEvents 以便恢复
local context_ = nil           -- { id = "amateur_singer", label = "社团新人" } | nil
local scopeMode_ = "global"   -- "global" | "specific"
local scopeBtns_ = {}          -- 作用域切换按钮引用

--- 根据当前 scope 计算实际写入的 elementId
---@param baseId string
---@return string
local function ScopedId(baseId)
    if scopeMode_ == "specific" and context_ then
        return baseId .. ":" .. context_.id
    end
    return baseId
end

-- ============================================================================
-- 属性面板
-- ============================================================================

--- 构建属性滑条
local function PropSlider(label, min, max, value, onChange, opts)
    opts = opts or {}
    local valLabel = UI.Label {
        text = opts.format and string.format(opts.format, value) or tostring(math.floor(value)),
        fontSize = 10, fontColor = C.text, width = 44, textAlign = "right",
    }
    local slider_ = UI.Slider {
        flex = 1, height = 16,
        min = min, max = max, value = value,
        onChange = function(self, v)
            if opts.step then v = math.floor(v / opts.step + 0.5) * opts.step end
            local display = opts.format and string.format(opts.format, v) or tostring(math.floor(v))
            valLabel:SetStyle({ text = display })
            if onChange then onChange(v) end
        end,
    }
    return UI.Panel {
        flexDirection = "row", alignItems = "center", gap = 4, width = "100%",
        children = {
            UI.Label { text = label, fontSize = 10, fontColor = C.dim, width = 52 },
            slider_,
            valLabel,
        },
    }
end

--- 刷新选中元素的属性面板
local function RebuildPropsPanel()
    if not propsPanel_ then return end
    propsPanel_:ClearChildren()

    if not selectedId_ then
        propsPanel_:AddChild(UI.Label {
            text = "点击元素开始编辑",
            fontSize = 11, fontColor = C.dim, textAlign = "center", width = "100%",
        })
        return
    end

    -- 查找元素定义
    local elemDef = nil
    local elements = UIEditOverlay.ELEMENTS[currentScreen_]
    if elements then
        for _, e in ipairs(elements) do
            if e.id == selectedId_ then elemDef = e; break end
        end
    end
    if not elemDef then return end

    local targetWidget = targets_[selectedId_]
    local ctxId = context_ and context_.id or nil
    -- 读取当前 scope 对应的值：
    -- global 模式 → 读全局覆盖（不含 context 特定）
    -- specific 模式 → 读 context 特定覆盖（不含全局回退）
    local writeId = ScopedId(elemDef.id)
    local style = UIEditOverlay.GetScopedStyle(elemDef.id, elemDef.defaults, ctxId, scopeMode_)

    -- 作用域提示
    if context_ then
        local scopeLabel = scopeMode_ == "specific"
            and ("仅: " .. context_.label) or "全局"
        propsPanel_:AddChild(UI.Label {
            text = "作用域: " .. scopeLabel,
            fontSize = 9, fontColor = scopeMode_ == "specific" and C.orange or C.green,
            textAlign = "center", width = "100%", marginBottom = 2,
        })
    end

    -- 标题
    propsPanel_:AddChild(UI.Panel {
        flexDirection = "row", alignItems = "center", width = "100%", gap = 4,
        children = {
            UI.Label {
                text = elemDef.label,
                fontSize = 11, fontColor = C.selected, fontWeight = "bold", flex = 1,
            },
            UI.Button {
                text = "重置", width = 40, height = 20, fontSize = 9,
                backgroundColor = { 80, 40, 30, 180 }, textColor = C.orange,
                borderRadius = 3,
                onClick = function()
                    local ovs = DataOverride.GetOverrides("uiLayout")
                    local resetKey = ScopedId(elemDef.id)
                    if ovs[resetKey] then
                        ovs[resetKey] = nil
                        DataOverride._AddLog("uiLayout", resetKey, "RESET", nil, nil)
                        DataOverride._ScheduleSave()
                    end
                    -- 还原 widget 样式：重置后应用"实际生效值"
                    -- specific 重置后回退到全局覆盖（如有），global 重置后回退到默认值
                    if targetWidget then
                        local cid = context_ and context_.id or nil
                        local effective = UIEditOverlay.GetElementStyle(elemDef.id, elemDef.defaults, cid)
                        local resetStyle = {}
                        for _, p in ipairs(elemDef.props) do
                            local v = effective[p]
                            if p == "opacity" then resetStyle.opacity = v
                            elseif p == "height" then resetStyle.height = v .. "%"
                            else resetStyle[p] = v end
                        end
                        targetWidget:SetStyle(resetStyle)
                    end
                    AudioManager.PlaySFX(AudioManager.SFX.UI_CLICK, 0.3)
                    RebuildPropsPanel()
                end,
            },
        },
    })

    -- 属性滑条
    for _, prop in ipairs(elemDef.props) do
        local def = PROP_DEFS[prop]
        if not def then goto continue end

        local curVal = style[prop]
        if curVal == nil then curVal = elemDef.defaults[prop] or 0 end
        local displayVal = def.scale and (curVal * def.scale) or curVal

        propsPanel_:AddChild(PropSlider(def.label, def.min, def.max, displayVal, function(v)
            local realVal = def.scale and (v / def.scale) or math.floor(v)
            UIEditOverlay.SetProp(writeId, prop, realVal, elemDef.defaults[prop])
            -- 实时应用到 widget
            if targetWidget then
                if prop == "opacity" then
                    targetWidget:SetStyle({ opacity = realVal })
                elseif prop == "height" then
                    targetWidget:SetStyle({ height = realVal .. "%" })
                elseif prop == "widthPx" then
                    targetWidget:SetStyle({ width = realVal })
                elseif prop == "heightPx" then
                    targetWidget:SetStyle({ height = realVal })
                else
                    targetWidget:SetStyle({ [prop] = realVal })
                end
            end
        end, { format = def.fmt }))

        ::continue::
    end

    -- 可拖拽提示
    if elemDef.draggable then
        propsPanel_:AddChild(UI.Label {
            text = "可直接拖拽元素移动位置",
            fontSize = 9, fontColor = C.green, marginTop = 4, textAlign = "center", width = "100%",
        })
    end
end

-- ============================================================================
-- 拖拽手柄覆盖层（叠加在目标元素上）
-- ============================================================================

--- 为一个可编辑元素创建叠加边框 + 拖拽手柄
---@param elemDef table 元素定义
---@param targetWidget any 目标 widget
---@return table overlayWidget
local function CreateElementOverlay(elemDef, targetWidget)
    local isSelected = (elemDef.id == selectedId_)
    local borderColor = isSelected and C.selBorder or C.border

    -- 选中/拖拽回调
    local function onSelect()
        if selectedId_ ~= elemDef.id then
            -- 取消旧选中
            if selectedId_ and overlayWidgets_[selectedId_] then
                overlayWidgets_[selectedId_]:SetStyle({
                    borderColor = C.border,
                })
            end
            selectedId_ = elemDef.id
            overlayWidgets_[elemDef.id]:SetStyle({
                borderColor = C.selBorder,
            })
            RebuildPropsPanel()
        end
    end

    local overlay
    if elemDef.draggable then
        -- 可拖拽元素：覆盖一个透明但可交互的层
        local startTX, startTY = 0, 0

        overlay = UI.Panel {
            position = "absolute",
            left = 0, top = 0,
            width = "100%", height = "100%",
            borderWidth = 2,
            borderColor = borderColor,
            borderRadius = 4,
            zIndex = 90,
            backgroundColor = isSelected and { 255, 200, 60, 15 } or { 100, 200, 255, 10 },
            cursor = "move",
        }

        -- Pan 手势处理（拖拽移动）
        function overlay:OnPanStart(event)
            onSelect()
            -- 拖拽起始值：读取当前 scope 对应的值（与面板滑条一致）
            local ctxId = context_ and context_.id or nil
            local style = UIEditOverlay.GetScopedStyle(elemDef.id, elemDef.defaults, ctxId, scopeMode_)
            local dpX = elemDef.dragProps and elemDef.dragProps.x or "translateX"
            local dpY = elemDef.dragProps and elemDef.dragProps.y or "translateY"
            startTX = style[dpX] or 0
            startTY = style[dpY] or 0
            return true
        end

        function overlay:OnPanMove(event)
            local dpX = elemDef.dragProps and elemDef.dragProps.x or "translateX"
            local dpY = elemDef.dragProps and elemDef.dragProps.y or "translateY"
            local newTX = math.floor(startTX + event.totalDeltaX)
            local newTY = math.floor(startTY + event.totalDeltaY)
            -- 实时应用
            if targetWidget then
                targetWidget:SetStyle({ [dpX] = newTX, [dpY] = newTY })
            end
            -- 持久化（写入 scoped ID）
            local wId = ScopedId(elemDef.id)
            UIEditOverlay.SetProp(wId, dpX, newTX, elemDef.defaults[dpX])
            UIEditOverlay.SetProp(wId, dpY, newTY, elemDef.defaults[dpY])
        end

        function overlay:OnPanEnd(event)
            RebuildPropsPanel() -- 拖拽结束刷新面板数值
        end

        -- 点击选中
        function overlay:OnClick(event)
            onSelect()
        end
    else
        -- 不可拖拽（背景等）：只显示边框 + 点击选中
        overlay = UI.Panel {
            position = "absolute",
            left = 0, top = 0,
            width = "100%", height = "100%",
            borderWidth = 1,
            borderColor = borderColor,
            borderStyle = "dashed",
            borderRadius = 4,
            zIndex = 90,
            backgroundColor = isSelected and { 255, 200, 60, 10 } or { 0, 0, 0, 0 },
        }
        function overlay:OnClick(event)
            onSelect()
        end
    end

    -- 标签（左上角显示元素名）
    local nameTag = UI.Panel {
        position = "absolute", left = 2, top = 2,
        backgroundColor = isSelected and { 50, 40, 20, 200 } or { 20, 40, 60, 180 },
        borderRadius = 3,
        paddingHorizontal = 6, paddingVertical = 2,
        zIndex = 91,
        children = {
            UI.Label {
                text = elemDef.label,
                fontSize = 9,
                fontColor = isSelected and C.selected or C.handle,
            },
        },
    }
    overlay:AddChild(nameTag)

    return overlay
end

-- ============================================================================
-- 公共 API
-- ============================================================================

--- 检查编辑模式是否开启
---@return boolean
function UIEditOverlay.IsOpen()
    return editing_
end

--- 获取当前编辑的屏幕名
---@return string|nil
function UIEditOverlay.GetCurrentScreen()
    return currentScreen_
end

--- 打开编辑模式
---@param screenName string 屏幕名（对应 ELEMENTS 的 key）
---@param targets table<string, any> { elementId = widget } 映射
---@param parentWidget any 父容器
---@param onClose function|nil 关闭回调
---@param contextInfo table|nil { id = "amateur_singer", label = "社团新人" } 上下文信息（用于 per-enemy / per-event 覆盖）
function UIEditOverlay.Open(screenName, targets, parentWidget, onClose, contextInfo)
    local elements = UIEditOverlay.ELEMENTS[screenName]
    if not elements or #elements == 0 then
        print("[UIEditOverlay] No editable elements for: " .. screenName)
        return
    end

    UIEditOverlay.Close()

    editing_ = true
    currentScreen_ = screenName
    targets_ = targets or {}
    selectedId_ = nil
    overlayWidgets_ = {}
    parentWidget_ = parentWidget
    onClose_ = onClose
    context_ = contextInfo or nil
    -- 默认全局；仅当 _custom 已开启时才默认 specific
    if contextInfo and UIEditOverlay.IsCustomEnabled(contextInfo.id) then
        scopeMode_ = "specific"
    else
        scopeMode_ = "global"
    end
    scopeBtns_ = {}

    -- 为每个已注册目标创建编辑覆盖层
    savedPointerEvents_ = {}
    for _, elemDef in ipairs(elements) do
        local target = targets_[elemDef.id]
        if target then
            -- 修复：pointerEvents="none" 的 widget 会跳过所有子元素的命中测试
            -- 编辑模式下临时改为 "box-none"（自身不拦截但子元素可交互）
            local pe = target.props and target.props.pointerEvents
            if pe == "none" then
                savedPointerEvents_[elemDef.id] = pe
                target:SetStyle({ pointerEvents = "box-none" })
            end
            local overlay = CreateElementOverlay(elemDef, target)
            target:AddChild(overlay)
            overlayWidgets_[elemDef.id] = overlay
        end
    end

    -- 自动选中第一个元素
    if #elements > 0 then
        local firstTarget = nil
        for _, e in ipairs(elements) do
            if targets_[e.id] then firstTarget = e; break end
        end
        if firstTarget then
            selectedId_ = firstTarget.id
            if overlayWidgets_[firstTarget.id] then
                overlayWidgets_[firstTarget.id]:SetStyle({
                    borderColor = C.selBorder,
                    backgroundColor = { 255, 200, 60, 15 },
                })
            end
        end
    end

    -- 底部工具栏
    propsPanel_ = UI.Panel {
        width = "100%", gap = 3,
    }

    -- 元素选择按钮栏
    local elemBtns = {}
    for _, elemDef in ipairs(elements) do
        if targets_[elemDef.id] then
            local isSel = (elemDef.id == selectedId_)
            local btn
            btn = UI.Button {
                text = elemDef.label,
                height = 24, fontSize = 10,
                paddingHorizontal = 10,
                backgroundColor = isSel and C.btnActive or C.btnBg,
                textColor = isSel and C.selected or C.text,
                borderWidth = 1,
                borderColor = isSel and C.selected or { 80, 70, 120, 100 },
                borderRadius = 4,
                onClick = function()
                    -- 选中此元素
                    if selectedId_ and overlayWidgets_[selectedId_] then
                        overlayWidgets_[selectedId_]:SetStyle({
                            borderColor = C.border,
                            backgroundColor = { 100, 200, 255, 10 },
                        })
                    end
                    selectedId_ = elemDef.id
                    if overlayWidgets_[elemDef.id] then
                        overlayWidgets_[elemDef.id]:SetStyle({
                            borderColor = C.selBorder,
                            backgroundColor = { 255, 200, 60, 15 },
                        })
                    end
                    -- 更新按钮高亮
                    for _, b in ipairs(elemBtns) do
                        local isThis = (b._elemId == elemDef.id)
                        b:SetStyle({
                            backgroundColor = isThis and C.btnActive or C.btnBg,
                            textColor = isThis and C.selected or C.text,
                            borderColor = isThis and C.selected or { 80, 70, 120, 100 },
                        })
                    end
                    RebuildPropsPanel()
                    AudioManager.PlaySFX(AudioManager.SFX.UI_CLICK, 0.3)
                end,
            }
            btn._elemId = elemDef.id
            table.insert(elemBtns, btn)
        end
    end

    toolbarWidget_ = UI.Panel {
        position = "absolute",
        left = 8, right = 8, bottom = 8,
        backgroundColor = C.panel,
        borderWidth = 1, borderColor = { 100, 80, 150, 180 },
        borderRadius = 10,
        paddingHorizontal = 12, paddingVertical = 8,
        gap = 6,
        zIndex = 100,
        children = {
            -- 标题栏
            UI.Panel {
                flexDirection = "row", alignItems = "center", width = "100%",
                children = {
                    UI.Label {
                        text = "UI 编辑 - " .. screenName,
                        fontSize = 13, fontColor = C.text, fontWeight = "bold", flex = 1,
                    },
                    UI.Button {
                        text = "全部重置", height = 24, fontSize = 10,
                        paddingHorizontal = 10,
                        backgroundColor = { 80, 40, 30, 180 }, textColor = C.orange,
                        borderRadius = 4, marginRight = 6,
                        onClick = function()
                            local ovs = DataOverride.GetOverrides("uiLayout")
                            local elems = UIEditOverlay.ELEMENTS[currentScreen_] or {}
                            for _, e in ipairs(elems) do
                                local rk = ScopedId(e.id)
                                if ovs[rk] then ovs[rk] = nil end
                            end
                            DataOverride._AddLog("uiLayout", currentScreen_, "RESET_ALL", scopeMode_, nil)
                            DataOverride._ScheduleSave()
                            AudioManager.PlaySFX(AudioManager.SFX.UI_CLICK, 0.3)
                            -- 关闭并重新进入屏幕以应用
                            UIEditOverlay.Close()
                            if onClose_ then onClose_() end
                        end,
                    },
                    UI.Button {
                        text = "完成", height = 24, fontSize = 10,
                        paddingHorizontal = 12,
                        backgroundColor = { 40, 100, 50, 200 }, textColor = C.green,
                        borderRadius = 4,
                        onClick = function()
                            UIEditOverlay.Close()
                            if onClose_ then onClose_() end
                        end,
                    },
                },
            },
            -- 元素选择栏
            UI.Panel {
                flexDirection = "row", gap = 4, width = "100%",
                flexWrap = "wrap",
                children = elemBtns,
            },
            -- 作用域切换栏（仅当有 context 时显示）
            context_ and (function()
                local customEnabled = UIEditOverlay.IsCustomEnabled(context_.id)

                -- "使用独立设置"开关
                local toggleBtn
                toggleBtn = UI.Button {
                    text = (customEnabled and "✓ " or "☐ ") .. "使用独立设置 (仅: " .. context_.label .. ")",
                    height = 24, fontSize = 10,
                    paddingHorizontal = 10,
                    backgroundColor = customEnabled and { 60, 90, 50, 200 } or C.btnBg,
                    textColor = customEnabled and C.green or C.dim,
                    borderWidth = 1,
                    borderColor = customEnabled and C.green or { 60, 50, 80, 100 },
                    borderRadius = 4,
                    onClick = function()
                        local ovs = DataOverride.GetOverrides("uiLayout")
                        local flagKey = "_custom:" .. context_.id
                        local nowEnabled = ovs[flagKey] == true
                        if nowEnabled then
                            -- 关闭独立设置：回到全局模式（保留数据不删除）
                            ovs[flagKey] = nil
                            DataOverride._AddLog("uiLayout", flagKey, "OFF", nil, nil)
                            scopeMode_ = "global"
                        else
                            -- 开启独立设置：如果 specific 数据为空，从全局复制一份作为起点
                            ovs[flagKey] = true
                            DataOverride._AddLog("uiLayout", flagKey, "ON", nil, nil)
                            local elems = UIEditOverlay.ELEMENTS[currentScreen_] or {}
                            for _, e in ipairs(elems) do
                                local specificKey = e.id .. ":" .. context_.id
                                if not ovs[specificKey] then
                                    -- 复制全局覆盖到 specific（如有）
                                    local globalOv = ovs[e.id]
                                    if globalOv and type(globalOv) == "table" then
                                        ovs[specificKey] = {}
                                        for k, v in pairs(globalOv) do
                                            if type(v) ~= "table" then
                                                ovs[specificKey][k] = v
                                            end
                                        end
                                    end
                                end
                            end
                            scopeMode_ = "specific"
                        end
                        DataOverride._ScheduleSave()
                        -- 更新开关外观
                        local en = ovs[flagKey] == true
                        toggleBtn:SetStyle({
                            text = (en and "✓ " or "☐ ") .. "使用独立设置 (仅: " .. context_.label .. ")",
                            backgroundColor = en and { 60, 90, 50, 200 } or C.btnBg,
                            textColor = en and C.green or C.dim,
                            borderColor = en and C.green or { 60, 50, 80, 100 },
                        })
                        -- 更新 scope 按钮
                        for m, b in pairs(scopeBtns_) do
                            local s = (m == scopeMode_)
                            b:SetStyle({
                                backgroundColor = s and C.btnActive or C.btnBg,
                                textColor = s and C.orange or C.dim,
                                borderColor = s and C.orange or { 60, 50, 80, 100 },
                                disabled = not en and m == "specific",
                                opacity = (not en and m == "specific") and 0.4 or 1.0,
                            })
                        end
                        RebuildPropsPanel()
                        AudioManager.PlaySFX(AudioManager.SFX.UI_CLICK, 0.3)
                    end,
                }

                -- 全局/独立 切换按钮
                local function makeScopeBtn(mode, label)
                    local isSel = (scopeMode_ == mode)
                    local isDisabled = (not customEnabled and mode == "specific")
                    local btn = UI.Button {
                        text = label,
                        height = 22, fontSize = 9,
                        paddingHorizontal = 8,
                        backgroundColor = isSel and C.btnActive or C.btnBg,
                        textColor = isSel and C.orange or C.dim,
                        borderWidth = 1,
                        borderColor = isSel and C.orange or { 60, 50, 80, 100 },
                        borderRadius = 3,
                        disabled = isDisabled,
                        opacity = isDisabled and 0.4 or 1.0,
                        onClick = function()
                            -- 只有 custom 开启时才能切到 specific
                            if mode == "specific" and not UIEditOverlay.IsCustomEnabled(context_.id) then
                                return
                            end
                            scopeMode_ = mode
                            for m, b in pairs(scopeBtns_) do
                                local s = (m == mode)
                                b:SetStyle({
                                    backgroundColor = s and C.btnActive or C.btnBg,
                                    textColor = s and C.orange or C.dim,
                                    borderColor = s and C.orange or { 60, 50, 80, 100 },
                                })
                            end
                            RebuildPropsPanel()
                            AudioManager.PlaySFX(AudioManager.SFX.UI_CLICK, 0.2)
                        end,
                    }
                    scopeBtns_[mode] = btn
                    return btn
                end

                return UI.Panel {
                    gap = 4, width = "100%",
                    children = {
                        toggleBtn,
                        UI.Panel {
                            flexDirection = "row", gap = 4, width = "100%", alignItems = "center",
                            children = {
                                UI.Label { text = "编辑范围:", fontSize = 9, fontColor = C.dim },
                                makeScopeBtn("global", "全局"),
                                makeScopeBtn("specific", "仅: " .. context_.label),
                            },
                        },
                    },
                }
            end)() or nil,
            -- 分割线
            UI.Panel { width = "100%", height = 1, backgroundColor = { 80, 70, 120, 100 } },
            -- 属性面板
            propsPanel_,
        },
    }

    parentWidget:AddChild(toolbarWidget_)
    RebuildPropsPanel()
end

--- 关闭编辑模式
function UIEditOverlay.Close()
    -- 移除覆盖层并恢复 pointerEvents
    for id, overlay in pairs(overlayWidgets_) do
        local target = targets_[id]
        if target and overlay then
            target:RemoveChild(overlay)
            -- 恢复被临时修改的 pointerEvents
            if savedPointerEvents_[id] then
                target:SetStyle({ pointerEvents = savedPointerEvents_[id] })
            end
        end
    end
    overlayWidgets_ = {}
    savedPointerEvents_ = {}

    -- 移除工具栏
    if toolbarWidget_ and parentWidget_ then
        parentWidget_:RemoveChild(toolbarWidget_)
    end
    toolbarWidget_ = nil
    propsPanel_ = nil

    editing_ = false
    currentScreen_ = nil
    targets_ = {}
    selectedId_ = nil
    parentWidget_ = nil
    onClose_ = nil
    context_ = nil
    scopeMode_ = "global"
    scopeBtns_ = {}
end

--- 创建浮动"编辑UI"按钮（放在屏幕右上角，仅 GM 模式可见）
---@param screenName string
---@param getTargets function 返回 { elementId = widget } 表
---@param parentWidget any 屏幕的 root widget
---@param contextInfo table|nil { id = string, label = string } 上下文（per-enemy / per-event）
---@return table|nil button widget（无可编辑元素返回 nil）
function UIEditOverlay.CreateEditButton(screenName, getTargets, parentWidget, contextInfo)
    local elements = UIEditOverlay.ELEMENTS[screenName]
    if not elements or #elements == 0 then return nil end
    if not GM.IsGM() then return nil end

    local btn = UI.Button {
        text = "编辑UI",
        position = "absolute", right = 8, bottom = 8,
        height = 28, fontSize = 11,
        paddingHorizontal = 10,
        backgroundColor = { 80, 60, 130, 89 },
        textColor = { 200, 180, 255, 230 },
        borderWidth = 1, borderColor = { 120, 100, 180, 150 },
        borderRadius = 6,
        zIndex = 999,
        onClick = function()
            if UIEditOverlay.IsOpen() then
                UIEditOverlay.Close()
            else
                local targets = getTargets()
                UIEditOverlay.Open(screenName, targets, parentWidget, nil, contextInfo)
            end
            AudioManager.PlaySFX(AudioManager.SFX.UI_CLICK, 0.3)
        end,
    }
    return btn
end

return UIEditOverlay

