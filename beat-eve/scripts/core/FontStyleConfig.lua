-- ============================================================================
-- FontStyleConfig — 字体样式配置模块 v2
-- 各屏幕/widget 注册默认字体/字号，运行时从 DataOverride "fontStyle"
-- 读取覆盖值，供 MaterialEditOverlay 字体 Tab 编辑。
-- v2: 全屏幕覆盖 + 变更通知机制（UI.Label 动态响应）
-- ============================================================================

local DataOverride = require("core.DataOverride")

local FontStyleConfig = {}

-- ============================================================================
-- 内部状态
-- ============================================================================

---@type table<string, { face: string, size: number }>
local DEFAULTS = {}

--- 变更监听器 { [id] = { roles = { [roleKey] = true }, callback = fn } }
local listeners_ = {}
local listenerIdCounter_ = 0

--- 字号比例联动表（前向声明，供 Get 使用）
local fontSizeLinks_ = {}     -- key → { baseKey, ratios = { key → ratio }, keys = {...} }

-- ============================================================================
-- 可用字体族（对应 main.lua UI.Init 注册的 8 个字体）
-- ============================================================================
FontStyleConfig.FONT_FAMILIES = {
    "sans", "heiti", "display", "impact", "fun",
    "wenkai", "serif", "fangsong",
}

-- 字体族中文标签（编辑器显示用）
FontStyleConfig.FONT_FAMILY_LABELS = {
    sans     = "普惠体",
    heiti    = "黑体",
    display  = "得意黑",
    impact   = "标题黑",
    fun      = "快乐体",
    wenkai   = "文楷",
    serif    = "宋体",
    fangsong = "仿宋",
}

-- ============================================================================
-- 角色中文标签（全屏幕覆盖）
-- ============================================================================
FontStyleConfig.LABELS = {
    -- ---- Battle 战斗 (NanoVG widgets) ----
    ["battle.judgment"]       = "判定文本",
    ["battle.damage"]         = "伤害浮字",
    ["battle.log"]            = "战斗日志",
    ["battle.log_headline"]   = "日志标题",
    ["battle.status"]         = "状态栏",
    ["battle.announce"]       = "双侧公告",
    ["battle.rhythm_combo"]   = "节奏连击",
    ["battle.rhythm_info"]    = "节奏信息",
    -- ---- Battle 战斗 (BattleUIBuilder) ----
    ["battle.player_name"]    = "玩家名",
    ["battle.enemy_name"]     = "敌人名",
    ["battle.hp"]             = "血量",
    ["battle.round"]          = "回合数",
    ["battle.rhythm_label"]   = "节奏标签",
    ["battle.phase"]          = "阶段标签",
    ["battle.skill_btn"]      = "技艺按钮",
    ["battle.skill_desc"]     = "技艺描述",
    ["battle.skill_val"]      = "技艺数值",
    ["battle.skill_annot"]    = "技艺注解",
    ["battle.intent"]         = "敌人意图",
    ["battle.tutorial"]       = "教程提示",
    -- ---- Battle 战斗 (SkillTooltip) ----
    ["battle.tooltip"]        = "技艺提示",
    -- ---- Battle 暂停 (BattlePauseModal) ----
    ["bpause.title"]          = "暂停标题",
    ["bpause.btn"]            = "暂停按钮",
    ["bpause.btn_pri"]        = "主要按钮",
    ["bpause.confirm"]        = "撤退确认",
    ["bpause.warn"]           = "撤退警告",
    ["bpause.abandon"]        = "放弃按钮",
    ["bpause.seed"]           = "种子信息",

    -- ---- Title 标题 ----
    ["title.btn_text"]     = "按钮文字",
    ["title.note_decor"]   = "浮动音符",

    -- ---- Map 地图 ----
    ["map.node_icon"]      = "节点图标",
    ["map.node_label"]     = "节点标签",
    ["map.layer"]          = "层号",
    ["map.hp"]             = "血量",
    ["map.gold"]           = "金币",
    ["map.timer"]          = "倒计时",
    ["map.legend_title"]   = "图例标题",
    ["map.legend_icon"]    = "图例图标",
    ["map.legend_label"]   = "图例标签",
    ["map.topbar_btn"]     = "顶栏按钮",
    ["map.victory"]        = "胜利标题",
    ["map.victory_desc"]   = "胜利描述",
    ["map.victory_hint"]   = "胜利提示",
    ["map.victory_btn"]    = "胜利按钮",
    ["map.dev_title"]      = "开发标题",
    ["map.dev_btn"]        = "开发按钮",
    ["map.dev_btn_text"]   = "开发按钮文字",
    ["map.dev_label"]      = "开发标签",

    -- ---- Shop 商店 ----
    ["shop.title"]         = "商店标题",
    ["shop.flavor"]        = "风味文字",
    ["shop.item_name"]     = "物品名称",
    ["shop.item_tier"]     = "稀有度",
    ["shop.item_desc"]     = "物品描述",
    ["shop.price"]         = "价格",
    ["shop.buy_btn"]       = "购买按钮",
    ["shop.hp"]            = "血量",
    ["shop.gold"]          = "金币",
    ["shop.section"]       = "分区标题",
    ["shop.leave_btn"]     = "离开按钮",

    -- ---- Reward 奖励 ----
    ["reward.victory_title"]  = "胜利标题",
    ["reward.subtitle"]       = "副标题",
    ["reward.gold"]           = "金币奖励",
    ["reward.heal"]           = "回复量",
    ["reward.inst_title"]     = "乐器标题",
    ["reward.inst_name"]      = "乐器名称",
    ["reward.inst_tier"]      = "乐器稀有度",
    ["reward.inst_desc"]      = "乐器描述",
    ["reward.discard_btn"]    = "丢弃按钮",
    ["reward.pick_title"]     = "选择标题",
    ["reward.skill_name"]     = "选中结果-名称",
    ["reward.skill_desc"]     = "选中结果-描述",
    ["reward.skill_maxed"]    = "已满级",
    ["reward.skip_btn"]       = "跳过按钮",
    ["reward.no_skills"]      = "无可选",
    ["reward.continue_btn"]   = "继续按钮",
    ["reward.card_name"]      = "卡片名称",
    ["reward.card_tier"]      = "卡片稀有度",
    ["reward.card_desc"]      = "卡片描述",

    -- ---- Event 事件 ----
    ["event.title"]        = "事件标题",
    ["event.desc"]         = "事件描述",
    ["event.option"]       = "选项文字",
    ["event.option_detail"]= "选项详情",
    ["event.result_title"] = "结果标题",
    ["event.result_desc"]  = "结果描述",

    -- ---- Rest 休息 ----
    ["rest.title"]         = "休息标题",
    ["rest.btn_label"]     = "按钮标签",
    ["rest.btn_desc"]      = "按钮描述",
    ["rest.result_title"]  = "结果标题",
    ["rest.result_desc"]   = "结果描述",
    ["rest.result_value"]  = "结果数值",
    ["rest.preview_label"] = "预览标签",
    ["rest.continue_btn"]  = "继续按钮",

    -- ---- Codex 图鉴 ----
    ["codex.title"]        = "图鉴标题",
    ["codex.tab"]          = "标签页",
    ["codex.card_name"]    = "卡片名称",
    ["codex.card_tier"]    = "卡片稀有度",
    ["codex.card_desc"]    = "卡片描述",
    ["codex.card_detail"]  = "卡片详情",
    ["codex.tier_count"]   = "稀有度统计",
    ["codex.empty"]        = "空提示",

    -- ---- Tutorial 教程 ----
    ["tutorial.name"]      = "角色名",
    ["tutorial.text"]      = "教程文字",
    ["tutorial.indicator"]  = "继续提示",
    ["tutorial.choice"]    = "选择按钮",

    -- ---- Nav 导航 ----
    ["nav.title"]          = "导航标题",
    ["nav.hp"]             = "血量",
    ["nav.gold"]           = "金币",
    ["nav.legend_icon"]    = "图例图标",
    ["nav.legend_label"]   = "图例标签",
    ["nav.close_btn"]      = "关闭按钮",

    -- ---- Pause 暂停 ----
    ["pause.title"]        = "暂停标题",
    ["pause.section"]      = "设置分区",
    ["pause.label"]        = "设置标签",
    ["pause.value"]        = "设置值",
    ["pause.btn"]          = "设置按钮",
    ["pause.hint"]         = "底部提示",
    ["pause.seed"]         = "种子信息",

    -- ---- Career 生涯 ----
    ["career.title"]       = "生涯标题",
    ["career.section"]     = "分区标题",
    ["career.stat_label"]  = "统计标签",
    ["career.stat_value"]  = "统计数值",
    ["career.record"]      = "记录文字",
    ["career.close_btn"]   = "关闭按钮",

    -- ---- Encyclopedia 百科 ----
    ["enc.section"]        = "分区标题",
    ["enc.item_name"]      = "条目名称",
    ["enc.item_tier"]      = "条目稀有度",
    ["enc.item_desc"]      = "条目描述",
    ["enc.item_detail"]    = "条目详情",
    ["enc.empty"]          = "空提示",

    -- ---- Loading 加载 ----
    ["loading.title"]      = "标题",
    ["loading.percent"]    = "百分比",
    ["loading.tip"]        = "提示文字",
    ["loading.complete"]   = "加载完成",
}

-- ============================================================================
-- 屏幕 → 角色 key 映射（字体 Tab 按屏幕过滤显示）
-- ============================================================================
FontStyleConfig.SCREEN_ROLES = {
    Battle  = {
        -- NanoVG widgets
        "battle.judgment", "battle.damage",
        "battle.log", "battle.log_headline",
        "battle.status", "battle.announce",
        "battle.rhythm_combo", "battle.rhythm_info",
        -- BattleUIBuilder
        "battle.player_name", "battle.enemy_name",
        "battle.hp", "battle.round",
        "battle.rhythm_label", "battle.phase",
        "battle.skill_btn", "battle.skill_desc",
        "battle.skill_val", "battle.skill_annot",
        "battle.intent", "battle.tutorial",
        -- SkillTooltip
        "battle.tooltip",
        -- BattlePauseModal
        "bpause.title", "bpause.btn", "bpause.btn_pri",
        "bpause.confirm", "bpause.warn",
        "bpause.abandon", "bpause.seed",
    },
    Title   = { "title.btn_text", "title.note_decor" },
    Map     = {
        "map.node_icon", "map.node_label", "map.layer",
        "map.hp", "map.gold", "map.timer",
        "map.legend_title", "map.legend_icon", "map.legend_label",
        "map.topbar_btn",
        "map.victory", "map.victory_desc",
        "map.victory_hint", "map.victory_btn",
        "map.dev_title", "map.dev_btn", "map.dev_btn_text",
        "map.dev_label",
    },
    Shop    = {
        "shop.title", "shop.flavor",
        "shop.item_name", "shop.item_tier", "shop.item_desc",
        "shop.price", "shop.buy_btn",
        "shop.hp", "shop.gold",
        "shop.section", "shop.leave_btn",
    },
    Reward  = {
        "reward.victory_title", "reward.subtitle",
        "reward.gold", "reward.heal",
        "reward.inst_title", "reward.inst_name",
        "reward.inst_tier", "reward.inst_desc", "reward.discard_btn",
        "reward.pick_title",
        -- 卡片文本（联动组）
        "reward.card_name", "reward.card_tier", "reward.card_desc",
        "reward.skip_btn", "reward.no_skills",
        -- 选中结果面板
        "reward.skill_name", "reward.skill_desc",
        "reward.skill_maxed", "reward.continue_btn",
    },
    Event   = {
        "event.title", "event.desc",
        "event.option", "event.option_detail",
        "event.result_title", "event.result_desc",
    },
    Rest    = {
        "rest.title", "rest.btn_label", "rest.btn_desc",
        "rest.result_title", "rest.result_desc", "rest.result_value",
        "rest.preview_label", "rest.continue_btn",
    },
    Codex   = {
        "codex.title", "codex.tab",
        "codex.card_name", "codex.card_tier",
        "codex.card_desc", "codex.card_detail",
        "codex.tier_count", "codex.empty",
    },
    Tutorial = {
        "tutorial.name", "tutorial.text",
        "tutorial.indicator", "tutorial.choice",
    },
    Nav     = {
        "nav.title", "nav.hp", "nav.gold",
        "nav.legend_icon", "nav.legend_label", "nav.close_btn",
    },
    Pause   = {
        "pause.title", "pause.section", "pause.label",
        "pause.value", "pause.btn", "pause.hint", "pause.seed",
    },
    Career  = {
        "career.title", "career.section",
        "career.stat_label", "career.stat_value",
        "career.record", "career.close_btn",
    },
    Encyclopedia = {
        "enc.section",
        "enc.item_name", "enc.item_tier",
        "enc.item_desc", "enc.item_detail",
        "enc.empty",
    },
    Loading = { "loading.title", "loading.percent", "loading.tip", "loading.complete" },
}



-- ============================================================================
-- 公共 API
-- ============================================================================

--- 注册默认字体样式（各 widget 模块加载时调用一次）
---@param roleKey string  如 "battle.combo"
---@param face string     如 "impact"
---@param size number     如 16
function FontStyleConfig.Register(roleKey, face, size)
    DEFAULTS[roleKey] = { face = face, size = size }
end

--- 批量注册默认值（简化各屏幕的接入代码）
---@param defs table<string, { [1]: string, [2]: number }> { roleKey = { face, size } }
function FontStyleConfig.RegisterBatch(defs)
    for roleKey, def in pairs(defs) do
        DEFAULTS[roleKey] = { face = def[1], size = def[2] }
    end
end

--- 获取字体配置（合并默认值 + DataOverride 覆盖）
---@param roleKey string
---@return { face: string, size: number }
function FontStyleConfig.Get(roleKey)
    local d = DEFAULTS[roleKey] or { face = "sans", size = 14 }
    local ovs = DataOverride.GetOverrides("fontStyle")
    local ov = ovs[roleKey]

    -- fontFamily: DataOverride 优先，否则用 DEFAULTS
    local face = (ov and ov.fontFamily) or d.face

    -- fontSize: 如果 key 参与了 fontSizeLink，从 baseKey 动态计算
    -- 这样旧的云端覆盖值不会干扰统一比例系统
    local size = d.size
    local link = fontSizeLinks_[roleKey]
    if link then
        local baseDef = DEFAULTS[link.baseKey]
        local baseOv = ovs[link.baseKey]
        local effectiveBase = (baseOv and baseOv.fontSize) or (baseDef and baseDef.size) or 14
        local ratio = link.ratios[roleKey] or 1.0
        size = math.max(8, math.floor(effectiveBase * ratio + 0.5))
    elseif ov and ov.fontSize then
        size = ov.fontSize
    end

    return { face = face, size = size }
end

--- 获取所有已注册的默认值表（编辑器用）
---@return table<string, { face: string, size: number }>
function FontStyleConfig.GetDefaults()
    return DEFAULTS
end

--- 检查某个角色是否有覆盖
---@param roleKey string
---@return boolean
function FontStyleConfig.HasOverride(roleKey)
    local ovs = DataOverride.GetOverrides("fontStyle")
    return ovs[roleKey] ~= nil
end

-- ============================================================================
-- 变更通知机制（UI.Label 动态响应）
-- ============================================================================

--- 注册变更监听器
---@param roleKeys string[] 关注的角色 key 列表
---@param callback fun(roleKey: string, style: { face: string, size: number }) 变更回调
---@return number listenerId 用于取消监听
function FontStyleConfig.Listen(roleKeys, callback)
    listenerIdCounter_ = listenerIdCounter_ + 1
    local id = listenerIdCounter_
    local roleSet = {}
    for _, rk in ipairs(roleKeys) do
        roleSet[rk] = true
    end
    listeners_[id] = { roles = roleSet, callback = callback }
    return id
end

--- 取消监听
---@param listenerId number
function FontStyleConfig.Unlisten(listenerId)
    listeners_[listenerId] = nil
end

--- roleKey → { widget1, widget2, ... }（必须在 NotifyChange 之前声明）
local boundWidgets_ = {}

-- ── 字体联动 ──────────────────────────────────────────────────
-- 一组 key 共享 fontFamily：改一个，其余自动跟随
-- 一组 key 的 fontSize 按比例联动：改一个，其余按注册时的默认字号比例换算
local fontFamilyLinks_ = {}   -- key → group_keys_table
-- fontSizeLinks_ 已在文件顶部前向声明
local propagating_ = false    -- 防止循环传播

--- 将一组 FSC key 的字体族联动（改任意一个，其余自动同步 fontFamily）
--- fontSize 保持各自独立，不会互相影响
---@param keys string[] 需要联动的 FSC key 列表
function FontStyleConfig.LinkFontFamily(keys)
    for _, k in ipairs(keys) do
        fontFamilyLinks_[k] = keys
    end
end

--- 将一组 FSC key 的字号按比例联动
--- 以 baseKey 的 fontSize 为基准，其他 key 按比例换算
--- 改任意一个 key 的字号时，先反算出基准字号，再按比例同步到其他 key
---@param baseKey string 基准 key（通常是最大卡片，如 reward.card_name）
---@param keys string[] 需要联动的 FSC key 列表（必须包含 baseKey）
---@param explicitRatios? table<string, number> 显式比例表（如 { ["shop.item_name"] = 150/210 }）。若提供，优先使用；否则从注册默认字号推导。
function FontStyleConfig.LinkFontSize(baseKey, keys, explicitRatios)
    local baseDef = DEFAULTS[baseKey]
    if not baseDef then
        print("[FSC] LinkFontSize: baseKey '" .. baseKey .. "' not registered")
        return
    end
    local baseSize = baseDef.size
    -- 计算各 key 的比例
    local ratios = {}
    for _, k in ipairs(keys) do
        if explicitRatios and explicitRatios[k] then
            ratios[k] = explicitRatios[k]
        else
            local d = DEFAULTS[k]
            if d then
                ratios[k] = d.size / baseSize
            else
                ratios[k] = 1.0
            end
        end
    end
    -- 所有 key 共享同一个联动组描述
    local group = { baseKey = baseKey, baseSize = baseSize, ratios = ratios, keys = keys }
    for _, k in ipairs(keys) do
        fontSizeLinks_[k] = group
    end
end

--- 通知变更（编辑器修改字体时调用）
--- 1) 就地更新所有通过 FSC.Label/BindWidget 绑定的 widget（无需重建屏幕）
--- 2) 通知所有 Listen 注册的回调（BattleScreen 等自管理屏幕）
--- 3) 如果 key 在字体族联动组中，自动传播 fontFamily 到同组其他 key
---@param roleKey string
function FontStyleConfig.NotifyChange(roleKey)
    local style = FontStyleConfig.Get(roleKey)

    -- 就地更新绑定的 widget
    local widgets = boundWidgets_[roleKey]
    if widgets then
        local j = 0
        for i = 1, #widgets do
            local w = widgets[i]
            -- 检查 widget 是否仍然存活（被 Destroy 的 widget SetStyle 会报错）
            local ok, err = pcall(function()
                w:SetStyle({ fontFamily = style.face, fontSize = style.size })
            end)
            if ok then
                j = j + 1
                widgets[j] = w
            end
        end
        -- 清除已失效的 widget 引用
        for i = j + 1, #widgets do
            widgets[i] = nil
        end
    end

    -- 通知 Listen 回调
    for _, listener in pairs(listeners_) do
        if listener.roles[roleKey] then
            local ok, err = pcall(listener.callback, roleKey, style)
            if not ok then
                print("[FSC] Listener error for " .. roleKey .. ": " .. tostring(err))
            end
        end
    end

    -- ── 联动传播（fontFamily + fontSize 比例）──────────────────
    if not propagating_ then
        propagating_ = true
        local ovs = DataOverride.GetOverrides("fontStyle")

        -- 辅助：刷新某 key 的 widget + listener
        local function refreshKey(gk)
            local gStyle = FontStyleConfig.Get(gk)
            local gWidgets = boundWidgets_[gk]
            if gWidgets then
                local gj = 0
                for gi = 1, #gWidgets do
                    local gw = gWidgets[gi]
                    local gok = pcall(function()
                        gw:SetStyle({ fontFamily = gStyle.face, fontSize = gStyle.size })
                    end)
                    if gok then gj = gj + 1; gWidgets[gj] = gw end
                end
                for gi = gj + 1, #gWidgets do gWidgets[gi] = nil end
            end
            for _, listener in pairs(listeners_) do
                if listener.roles[gk] then
                    pcall(listener.callback, gk, gStyle)
                end
            end
        end

        -- 1) 字体族联动：传播 fontFamily（持久化到 DataOverride）
        local familyGroup = fontFamilyLinks_[roleKey]
        if familyGroup then
            for _, gk in ipairs(familyGroup) do
                if gk ~= roleKey then
                    local curFamily = ovs[gk] and ovs[gk].fontFamily
                    if curFamily ~= style.face then
                        DataOverride.Set("fontStyle", gk, "fontFamily", style.face, curFamily)
                        refreshKey(gk)
                    end
                end
            end
        end

        -- 2) 字号比例联动：按注册默认字号的比例换算（持久化到 DataOverride）
        local sizeGroup = fontSizeLinks_[roleKey]
        if sizeGroup then
            local myRatio = sizeGroup.ratios[roleKey] or 1.0
            -- 反算出基准字号（无论哪个 key 触发，都能推算出 base）
            local effectiveBase = style.size / myRatio
            for _, gk in ipairs(sizeGroup.keys) do
                if gk ~= roleKey then
                    local gRatio = sizeGroup.ratios[gk] or 1.0
                    local newSize = math.max(8, math.floor(effectiveBase * gRatio + 0.5))
                    local curSize = ovs[gk] and ovs[gk].fontSize
                    if curSize ~= newSize then
                        DataOverride.Set("fontStyle", gk, "fontSize", newSize, curSize)
                        refreshKey(gk)
                    end
                end
            end
        end

        propagating_ = false
    end
end

--- 通知某屏幕所有角色变更（切屏时用于刷新）
---@param screenName string
function FontStyleConfig.NotifyScreen(screenName)
    local roles = FontStyleConfig.SCREEN_ROLES[screenName]
    if not roles then return end
    for _, rk in ipairs(roles) do
        FontStyleConfig.NotifyChange(rk)
    end
end

--- 重置指定屏幕的所有 fontStyle 覆盖（恢复为代码默认值）
---@param screenName string SCREEN_ROLES 中的屏幕名
---@return number count 清除的覆盖数量
function FontStyleConfig.ResetScreenOverrides(screenName)
    local roles = FontStyleConfig.SCREEN_ROLES[screenName]
    if not roles then return 0 end
    local ovs = DataOverride.GetOverrides("fontStyle")
    local count = 0
    for _, rk in ipairs(roles) do
        if ovs[rk] then
            ovs[rk] = nil
            count = count + 1
        end
    end
    if count > 0 then
        DataOverride._ScheduleSave()
        print("[FSC] ResetScreenOverrides('" .. screenName .. "'): cleared " .. count .. " overrides")
    end
    return count
end

-- ============================================================================
-- Widget 绑定追踪（FSC.Label 自动绑定，NotifyChange 就地更新）
-- ============================================================================

--- 绑定 widget 到指定 roleKey（字体变更时自动 SetStyle）
---@param roleKey string
---@param widget Widget
function FontStyleConfig.BindWidget(roleKey, widget)
    if not boundWidgets_[roleKey] then
        boundWidgets_[roleKey] = {}
    end
    local list = boundWidgets_[roleKey]
    list[#list + 1] = widget
end

--- 清除所有绑定（ScreenManager 切屏时调用）
function FontStyleConfig.ClearAllBindings()
    boundWidgets_ = {}
end

--- 创建带 FSC 绑定的 Label（替代手动 FSC.Get + UI.Label）
--- 用法: FSC.Label("rest.btn_label", { text = "休息", fontColor = {...} })
---@param roleKey string FSC 角色 key
---@param props table UI.Label 属性（fontSize/fontFamily 自动从 FSC 填充）
---@return Widget label
function FontStyleConfig.Label(roleKey, props)
    local UI = require("urhox-libs/UI")
    local style = FontStyleConfig.Get(roleKey)
    props.fontSize = style.size
    props.fontFamily = style.face
    local label = UI.Label(props)
    FontStyleConfig.BindWidget(roleKey, label)
    return label
end

--- FSC.Button 工厂：创建 UI.Button 并自动绑定 FSC 字体
---@param roleKey string FSC 角色 key
---@param props table UI.Button 属性（fontSize/fontFamily 自动从 FSC 填充）
---@return Widget button
function FontStyleConfig.Button(roleKey, props)
    local UI = require("urhox-libs/UI")
    local style = FontStyleConfig.Get(roleKey)
    props.fontSize = style.size
    props.fontFamily = style.face
    local btn = UI.Button(props)
    FontStyleConfig.BindWidget(roleKey, btn)
    return btn
end

return FontStyleConfig
