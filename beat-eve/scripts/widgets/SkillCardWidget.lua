-- ============================================================================
-- SkillCardWidget — 统一技艺卡牌组件
-- 各场景共用的技艺展示卡牌，支持多种模式和关键词彩色渲染
--
-- 模式 (mode):
--   "reward"  — 竖向大卡 210×335（奖励选择）
--   "shop"    — 竖向中卡 150×260（商店购买）
--   "codex"   — 横向宽卡 100%（图鉴解锁）
--   "tuning"  — 横向条目 100%（调音选择）
--   "compact" — 横向小条 100%（乐录/其他简略场景）
--
-- 用法:
--   local SkillCardWidget = require("widgets.SkillCardWidget")
--   local card = SkillCardWidget.Create(skillDef, {
--       mode = "reward",
--       onClick = function(skill) ... end,
--       onKeywordClick = function(keyword, widget) ... end,
--   })
--
-- v1.0 — 2026-04-02
-- ============================================================================

local UI = require("urhox-libs/UI")
local SkillData = require("data.SkillData")
local GameRun = require("core.GameRun")
local SkillTermFloater = require("widgets.SkillTermFloater")
local RarityStyle = require("ui.RarityStyle")
local GT = require("core.GameTheme")
local DMPanel = require("widgets.DMPanel")
local FSC = require("core.FontStyleConfig")

-- ── FSC 注册（以 reward 选卡界面为基准，按卡宽比例统一派生）──
-- 基准：reward 卡宽 210px，手调字号 name=18 tier=12 desc=11
-- 其他模式按 卡宽/210 等比缩放（下限 8）
local BASE_W = 210
local BASE_NAME, BASE_TIER, BASE_DESC = 18, 12, 11

local function scaled(base, cardW)
    return math.max(8, math.floor(base * cardW / BASE_W + 0.5))
end

-- reward=210  codex_card=210  shop=150  tune=150  sc(compact)=120
FSC.RegisterBatch({
    -- reward（选卡）— 基准
    ["reward.card_name"] = { "heiti", BASE_NAME },               -- 18
    ["reward.card_tier"] = { "sans",  BASE_TIER },               -- 12
    ["reward.card_desc"] = { "serif", BASE_DESC },               -- 11
    -- codex（图鉴）— 同宽 210 → 同字号
    ["codex.card_name"]  = { "heiti", scaled(BASE_NAME, 210) },  -- 18
    ["codex.card_tier"]  = { "sans",  scaled(BASE_TIER, 210) },  -- 12
    ["codex.card_desc"]  = { "serif", scaled(BASE_DESC, 210) },  -- 11
    -- shop（商店）— 卡宽 150
    ["shop.item_name"]   = { "heiti", scaled(BASE_NAME, 150) },  -- 13
    ["shop.item_tier"]   = { "sans",  scaled(BASE_TIER, 150) },  -- 9
    ["shop.item_desc"]   = { "serif", scaled(BASE_DESC, 150) },  -- 8
    -- tune（调音）— 卡宽 150
    ["tune.skill_name"]  = { "heiti", scaled(BASE_NAME, 150) },  -- 13
    ["tune.skill_tier"]  = { "sans",  scaled(BASE_TIER, 150) },  -- 9
    ["tune.skill_desc"]  = { "serif", scaled(BASE_DESC, 150) },  -- 8
    -- sc / compact — 卡宽 120
    ["sc.name"]          = { "heiti", scaled(BASE_NAME, 120) },  -- 10
    ["sc.tier"]          = { "sans",  scaled(BASE_TIER, 120) },  -- 8
    ["sc.desc"]          = { "serif", scaled(BASE_DESC, 120) },  -- 8
    ["sc.keyword"]       = { "sans", 9 },
    ["sc.detail"]        = { "serif", 11 },
    ["sc.stack"]         = { "sans", 10 },
})

-- 字体族联动：所有卡片描述共享 fontFamily
FSC.LinkFontFamily({
    "sc.desc", "codex.card_desc", "reward.card_desc",
    "shop.item_desc", "tune.skill_desc",
})
-- 卡片名称也联动
FSC.LinkFontFamily({
    "sc.name", "codex.card_name", "reward.card_name",
    "shop.item_name", "tune.skill_name",
})

-- 字号比例联动：以 reward 为基准，全部归为一组
-- 改 reward 的字号 → 其他模式按卡宽比例等比缩放
local ALL_NAME = { "reward.card_name", "codex.card_name", "shop.item_name", "tune.skill_name", "sc.name" }
local ALL_DESC = { "reward.card_desc", "codex.card_desc", "shop.item_desc", "tune.skill_desc", "sc.desc" }
local ALL_TIER = { "reward.card_tier", "codex.card_tier", "shop.item_tier", "tune.skill_tier", "sc.tier" }
FSC.LinkFontSize("reward.card_name", ALL_NAME)
FSC.LinkFontSize("reward.card_desc", ALL_DESC)
FSC.LinkFontSize("reward.card_tier", ALL_TIER)

-- ── 颜色常量 ──────────────────────────────────────────────────
local COLORS = {
    textPrimary   = { 230, 220, 245, 255 },
    textSecondary = { 170, 160, 190, 200 },
    lockedName    = { 130, 125, 140, 200 },
    lockedDesc    = { 100, 95, 110, 180 },
    detailBg      = { 0, 0, 0, 40 },
    accentDim     = { 160, 150, 180, 180 },
}

-- ── configKey 映射 ────────────────────────────────────────────
local CONFIG_KEY_MAP = {
    reward = {
        beginner = "reward.skillCard.beginner",
        advanced = "reward.skillCard.advanced",
        expert   = "reward.skillCard.expert",
    },
    shop = {
        beginner = "shop.skillCard.beginner",
        advanced = "shop.skillCard.advanced",
        expert   = "shop.skillCard.expert",
    },
    tuning = {
        _default = "shop.tuneSkillCard",  -- tuning 使用统一背景
    },
    codex_card = {
        beginner = "reward.skillCard.beginner",
        advanced = "reward.skillCard.advanced",
        expert   = "reward.skillCard.expert",
    },
    -- codex / compact 不使用 DMPanel
}

--- 获取 configKey
---@param mode string
---@param tier string
---@return string|nil
local function getConfigKey(mode, tier)
    local map = CONFIG_KEY_MAP[mode]
    if not map then return nil end
    return map[tier] or map._default or nil
end

-- ── 模式预设 ──────────────────────────────────────────────────
local MODE_PRESETS = {
    reward = {
        layout = "vertical",
        width = 210, height = 335,
        iconSize = 64,
        nameKey = "reward.card_name", tierKey = "reward.card_tier", descKey = "reward.card_desc",
        borderRadius = 14,
        padding = { h = 22, top = 32, bottom = 28 },
        gap = 6,
        descWrapLen = 10,
        descWidth = 150,
        raritySize = "large",
        showKeywords = true,
        useDMPanel = true,
    },
    shop = {
        layout = "vertical",
        width = 150, height = 260,
        iconSize = 40,
        nameKey = "shop.item_name", tierKey = "shop.item_tier", descKey = "shop.item_desc",
        borderRadius = 12,
        padding = { h = 12, top = 14, bottom = 8 },
        gap = 4,
        descWrapLen = 9,
        descWidth = 125,
        raritySize = "medium",
        showKeywords = true,
        useDMPanel = true,
    },
    codex = {
        layout = "horizontal",
        iconSize = 56,
        nameKey = "codex.card_name", tierKey = "codex.card_tier", descKey = "codex.card_desc",
        borderRadius = 8,
        padding = { all = 10 },
        gap = 10,
        raritySize = "medium",
        showKeywords = true,
        showDetail = true,
        useDMPanel = false,
    },
    codex_card = {
        layout = "vertical",
        width = 210, height = 335,
        iconSize = 64,
        nameKey = "codex.card_name", tierKey = "codex.card_tier", descKey = "codex.card_desc",
        borderRadius = 14,
        padding = { h = 22, top = 32, bottom = 28 },
        gap = 6,
        descWrapLen = 10,
        descWidth = 150,
        raritySize = "large",
        showKeywords = true,
        useDMPanel = true,
    },
    tuning = {
        layout = "horizontal",
        iconSize = 32,
        nameKey = "tune.skill_name", tierKey = "tune.skill_tier", descKey = "tune.skill_desc",
        borderRadius = 10,
        padding = { all = 8 },
        gap = 8,
        raritySize = "small",
        showKeywords = true,
        useDMPanel = true,
    },
    compact = {
        layout = "horizontal",
        iconSize = 28,
        nameKey = "sc.name", tierKey = "sc.tier", descKey = "sc.desc",
        borderRadius = 6,
        padding = { all = 6 },
        gap = 6,
        raritySize = "small",
        showKeywords = false,
        useDMPanel = false,
    },
}

-- ============================================================================
-- 关键词彩色文本渲染
-- ============================================================================

--- 将描述文本渲染为 flex row + wrap 逐字符 Label（关键词着色）
--- 避免 RichText 标签边界导致的强制换行问题：
--- 每个 CJK 字符是独立 flex item，连续 ASCII 合并为一个 item，
--- 关键词字符只是颜色不同，不会被当作整体块推到新行。
---@param text string 描述文本（已含关键词后缀）
---@param fscKey string FSC key
---@param normalColor table 普通文本颜色
---@param opts table { onKeywordClick?, pointerEvents? }
---@return Widget[] children 单元素数组
local function renderKeywordText(text, fscKey, normalColor, opts)
    opts = opts or {}
    local keywords = SkillData.KeywordDict
    local kwColors = SkillData.KeywordColors

    -- 构建关键词字节范围表
    local spans = {}
    for kw, _ in pairs(keywords) do
        local s, e = string.find(text, kw, 1, true)
        while s do
            table.insert(spans, { s = s, e = e, kw = kw })
            s, e = string.find(text, kw, e + 1, true)
        end
    end
    table.sort(spans, function(a, b) return a.s < b.s end)
    local cleanSpans = {}
    for _, sp in ipairs(spans) do
        if #cleanSpans == 0 or sp.s > cleanSpans[#cleanSpans].e then
            table.insert(cleanSpans, sp)
        end
    end

    local fscConf = FSC.Get(fscKey)
    local fontSize = fscConf and fscConf.size or 11
    local fontFamily = fscConf and fscConf.face or "sans"

    -- 创建 Label 并绑定 FSC（字体编辑器可调）
    local function makeLabel(txt, clr)
        local label = UI.Label {
            text = txt,
            fontColor = clr,
            fontSize = fontSize,
            fontFamily = fontFamily,
            pointerEvents = "none",
        }
        FSC.BindWidget(fscKey, label)
        return label
    end

    -- 判断字节位置是否在关键词内，返回关键词颜色或 nil
    local function getKwColor(bytePos)
        for _, sp in ipairs(cleanSpans) do
            if bytePos >= sp.s and bytePos <= sp.e then
                return kwColors[sp.kw] or { 200, 200, 200 }
            end
        end
        return nil
    end

    -- 逐 UTF-8 字符拆分为 flex items（CJK 逐字，ASCII 连续合并）
    local children = {}
    local i = 1
    local textLen = #text
    while i <= textLen do
        local byte = string.byte(text, i)
        local charLen
        if byte < 0x80 then charLen = 1
        elseif byte < 0xE0 then charLen = 2
        elseif byte < 0xF0 then charLen = 3
        else charLen = 4
        end

        local kwCol = getKwColor(i)
        local color = kwCol or normalColor

        if byte < 0x80 then
            -- ASCII: 智能分组——在自然断点处拆分，避免过长不可拆分块
            -- 断点规则：) ] , % 之后可断；( [ < > 之前可断
            local BREAK_AFTER  = { [41]=true, [93]=true, [44]=true, [37]=true }  -- ) ] , %
            local BREAK_BEFORE = { [40]=true, [91]=true, [60]=true, [62]=true }  -- ( [ < >
            local j = i + 1
            local groupStart = i
            while j <= textLen do
                local nb = string.byte(text, j)
                if nb >= 0x80 then break end
                local nkw = getKwColor(j)
                if (kwCol == nil) ~= (nkw == nil) then break end
                local prevByte = string.byte(text, j - 1)
                -- 在自然断点处切割：前一个字符是 break-after 或当前字符是 break-before
                if BREAK_AFTER[prevByte] or BREAK_BEFORE[nb] then
                    table.insert(children, makeLabel(string.sub(text, groupStart, j - 1), color))
                    groupStart = j
                end
                j = j + 1
            end
            -- 输出最后一组
            table.insert(children, makeLabel(string.sub(text, groupStart, j - 1), color))
            i = j
        else
            table.insert(children, makeLabel(string.sub(text, i, i + charLen - 1), color))
            i = i + charLen
        end
    end

    return {
        UI.Panel {
            width = "100%",
            children = {
                UI.Panel {
                    flexDirection = "row",
                    flexWrap = "wrap",
                    width = "100%",
                    children = children,
                },
            },
        },
    }
end

-- ============================================================================
-- 关键词标签行（小色块标签）
-- ============================================================================

--- 创建关键词标签行
---@param keywordList string[] 关键词列表
---@param opts table { dimmed?, onKeywordClick? }
---@return Widget|nil
local function createKeywordRow(keywordList, opts)
    opts = opts or {}
    if #keywordList == 0 then return nil end

    local kwChildren = {}
    for _, kw in ipairs(keywordList) do
        local kwColor = SkillData.KeywordColors[kw] or { 180, 180, 180 }
        local alpha = opts.dimmed and 120 or 220
        local kwWidget
        kwWidget = UI.Panel {
            paddingHorizontal = 5, paddingVertical = 2,
            borderRadius = 4,
            backgroundColor = { kwColor[1], kwColor[2], kwColor[3], 40 },
            cursor = opts.onKeywordClick and "pointer" or nil,
            onClick = opts.onKeywordClick and function()
                opts.onKeywordClick(kw, kwWidget)
            end or nil,
            children = {
                FSC.Label("sc.keyword", {
                    text = kw,
                    fontColor = { kwColor[1], kwColor[2], kwColor[3], alpha },
                    whiteSpace = "nowrap",
                    pointerEvents = "none",
                }),
            },
        }
        table.insert(kwChildren, kwWidget)
    end

    return UI.Panel {
        flexDirection = "row", gap = 4, flexWrap = "wrap",
        pointerEvents = opts.onKeywordClick and "auto" or "none",
        children = kwChildren,
    }
end

-- ============================================================================
-- 文本换行工具
-- ============================================================================

--- 按指定字符数换行
---@param text string
---@param lineLen number 每行最大字符数
---@return string
local function wrapText(text, lineLen)
    if not text or text == "" then return "" end
    local result = ""
    local count = 0
    for _, code in utf8.codes(text) do
        local ch = utf8.char(code)
        result = result .. ch
        count = count + 1
        if count >= lineLen then
            result = result .. "\n"
            count = 0
        end
    end
    return result
end

-- ============================================================================
-- 图标构建
-- ============================================================================

--- 创建带花边框的技艺图标
---@param skill table 技艺定义
---@param iconSize number 图标尺寸
---@param opts table { isUnlocked?, tierColor? }
---@return Widget
local function createIcon(skill, iconSize, opts)
    opts = opts or {}
    local tierColor = opts.tierColor or RarityStyle.getColor(skill.tier)
    local hasIcon = opts.isUnlocked ~= false and skill.icon and #skill.icon > 0
    local fallbackText = (opts.isUnlocked == false) and "?"
        or string.sub(skill.name or "?", 1, 3)
    local fallbackSize = math.max(10, math.floor(iconSize * 0.35))

    return RarityStyle.wrapWithFrame(
        UI.Panel {
            width = iconSize, height = iconSize,
            backgroundColor = { tierColor[1], tierColor[2], tierColor[3], 30 },
            justifyContent = "center", alignItems = "center",
            backgroundImage = hasIcon and skill.icon or nil,
            backgroundFit = "contain",
            pointerEvents = "none",
            children = not hasIcon and {
                UI.Label {
                    text = fallbackText,
                    fontSize = fallbackSize,
                    fontColor = tierColor,
                    fontWeight = "bold",
                    pointerEvents = "none",
                },
            } or nil,
        },
        "skill", skill.tier or "beginner", iconSize
    )
end

-- ============================================================================
-- SkillCardWidget
-- ============================================================================

local SkillCardWidget = {}

--- 创建技艺卡牌
---@param skill table 技艺定义 { id, name, tier, description, icon, detail, ... }
---@param opts table 配置选项
---   mode: string ("reward"|"shop"|"codex"|"tuning"|"compact")
---   onClick: function(skill)? 点击卡片回调
---   onKeywordClick: function(keyword, widget)? 关键词点击回调
---   isUnlocked: boolean? (codex 模式专用，默认 true)
---   dimmed: boolean? 是否置灰（tuning 永恒技艺）
---   selected: boolean? 是否选中态
---   extraChildren: Widget[]? 额外子元素（如底部购买栏）
---   widthOverride: number? 覆盖宽度
---   heightOverride: number? 覆盖高度
---   stackableText: string? 叠加上限描述（codex 专用，如 "(最多×3)"）
---   detailTextColor: table? 详情文本颜色覆盖
---   onInspect: function(skill)? 查看详情回调（PC右键/移动端长按触发）
---@return Widget card
function SkillCardWidget.Create(skill, opts)
    opts = opts or {}
    local mode = opts.mode or "compact"
    local preset = MODE_PRESETS[mode]
    if not preset then
        print("[SkillCardWidget] Unknown mode: " .. tostring(mode) .. ", fallback to compact")
        preset = MODE_PRESETS.compact
        mode = "compact"
    end

    local tierColor = RarityStyle.getColor(skill.tier)
    local rarityStyle = RarityStyle.getStyle(skill.tier, preset.raritySize)
    local tierLabel = SkillData.TIER_LABEL[skill.tier] or skill.tier or ""
    local isUnlocked = opts.isUnlocked ~= false  -- 默认 true
    local dimmed = opts.dimmed == true
    local keywords = SkillData.GetKeywords(skill.id)

    -- 构建关键词后缀（追加到描述末尾，中文逗号连接，紧跟文本不换行）
    local keywordSuffix = ""
    if #keywords > 0 and isUnlocked then
        local parts = {}
        for _, kw in ipairs(keywords) do
            table.insert(parts, kw)
        end
        keywordSuffix = "，" .. table.concat(parts, "，")
    end

    -- 叠加信息
    local stackInfo = ""
    local currentStack = skill.stack or GameRun.GetSkillStack(skill.id)
    if currentStack and currentStack > 0 then
        stackInfo = " x" .. currentStack
    end

    -- 颜色（解锁/置灰）
    local nameColor = dimmed and { 100, 90, 110, 150 } or
        (isUnlocked and COLORS.textPrimary or COLORS.lockedName)
    local descColor = dimmed and { 100, 90, 110, 130 } or
        (isUnlocked and COLORS.textSecondary or COLORS.lockedDesc)

    -- 图标
    local iconWidget = createIcon(skill, preset.iconSize, {
        isUnlocked = isUnlocked,
        tierColor = tierColor,
    })

    -- configKey
    local configKey = getConfigKey(mode, skill.tier)

    -- ────────────────────────────────────────────────────────────
    -- 竖向布局 (reward / shop)
    -- ────────────────────────────────────────────────────────────
    if preset.layout == "vertical" then
        local cardW = opts.widthOverride or preset.width
        local cardH = opts.heightOverride or preset.height
        local pad = preset.padding

        -- 描述文本（关键词追加到末尾）
        -- 注意：不使用 wrapText，因为容器已设置 flexWrap="wrap"，
        -- Label 会自动换行。手动插入 \n 会触发 Label 多行模式，
        -- 导致 alignSelf="stretch" 在 row 容器中破坏布局。
        local desc = isUnlocked and ((skill.description or "") .. keywordSuffix) or "尚未发现"

        -- 描述文本（统一 RichText 渲染，关键词彩色）
        local descChildren = renderKeywordText(desc, preset.descKey, descColor, {
            onKeywordClick = (isUnlocked and not dimmed) and opts.onKeywordClick or nil,
        })

        -- 内容子元素
        local contentChildren = {
            -- 名称
            FSC.Label(preset.nameKey, {
                text = isUnlocked and skill.name or "???",
                fontColor = nameColor, fontWeight = "bold",
                textAlign = "center",
                pointerEvents = "none",
            }),
            -- 品阶标签
            UI.Panel {
                paddingHorizontal = 8, paddingVertical = 3,
                backgroundColor = { tierColor[1], tierColor[2], tierColor[3], dimmed and 15 or 40 },
                borderRadius = 6,
                pointerEvents = "none",
                children = {
                    FSC.Label(preset.tierKey, {
                        text = tierLabel .. stackInfo,
                        fontColor = dimmed and { 100, 90, 110, 150 } or tierColor,
                        pointerEvents = "none",
                    }),
                },
            },
            -- 图标
            iconWidget,
        }

        -- 描述区容器
        table.insert(contentChildren, UI.Panel {
            width = preset.descWidth,
            justifyContent = "center",
            alignItems = "center",
            pointerEvents = opts.onKeywordClick and "auto" or "none",
            flexShrink = 0,
            children = descChildren,
        })

        -- 组装外壳
        local cardChildren = {}

        -- DMPanel 背景层
        if preset.useDMPanel and configKey then
            table.insert(cardChildren, DMPanel {
                configKey = configKey,
                position = "absolute", left = 0, top = 0,
                width = "100%", height = "100%",
                pointerEvents = "none",
                opacity = dimmed and 0.3 or 1.0,
            })
        end

        -- 内容层
        table.insert(cardChildren, UI.Panel {
            width = "100%", height = "100%",
            alignItems = "center", justifyContent = "flex-start",
            gap = preset.gap,
            paddingHorizontal = pad.h, paddingTop = pad.top, paddingBottom = pad.bottom,
            pointerEvents = "none",
            children = contentChildren,
        })

        -- 额外子元素（如底部购买栏）
        if opts.extraChildren then
            for _, child in ipairs(opts.extraChildren) do
                table.insert(cardChildren, child)
            end
        end

        local card = UI.Panel {
            width = cardW,
            height = cardH,
            backgroundColor = { 0, 0, 0, 0 },
            borderWidth = rarityStyle.base.borderWidth,
            borderColor = opts.selected and { 255, 180, 60, 255 } or rarityStyle.base.borderColor,
            borderRadius = preset.borderRadius,
            boxShadow = dimmed and nil or rarityStyle.base.boxShadow,
            overflow = "hidden",
            opacity = dimmed and 0.45 or 1.0,
            cursor = (opts.onClick or opts.onInspect) and "pointer" or nil,
            onClick = opts.onClick and function() opts.onClick(skill) end or nil,
            -- 右键 → onInspect（PC）
            onPointerDown = opts.onInspect and function(ev)
                if ev and ev.IsSecondaryButton and ev:IsSecondaryButton() then
                    opts.onInspect(skill)
                end
            end or nil,
            -- 长按 → onInspect（移动端）
            onLongPress = opts.onInspect and function()
                opts.onInspect(skill)
            end or nil,
            children = cardChildren,
        }

        -- 传奇呼吸动画（非置灰）
        if not dimmed and isUnlocked then
            RarityStyle.applyAnimation(card, skill.tier, preset.raritySize)
        end

        -- 悬浮效果：hover 时上浮 + 轻微放大 + tooltip（有交互回调且未置灰时启用）
        if (opts.onClick or opts.onInspect) and not dimmed then
            card:SetStyle({ transition = "translateY 0.15s easeOut, scale 0.15s easeOut" })
            card.props.onPointerEnter = function()
                card:SetStyle({ translateY = -8, scale = 1.05 })
                if isUnlocked then
                    local bl = card:GetAbsoluteLayoutForHitTest()
                    if bl and bl.w and bl.w > 0 then
                        SkillTermFloater.Show(skill, { x = bl.x, y = bl.y, w = bl.w, h = bl.h }, card)
                    end
                end
            end
            card.props.onPointerLeave = function()
                card:SetStyle({ translateY = 0, scale = 1.0 })
                SkillTermFloater.Hide()
            end
        end

        return card
    end

    -- ────────────────────────────────────────────────────────────
    -- 横向布局 (codex / tuning / compact)
    -- ────────────────────────────────────────────────────────────
    local pad = preset.padding

    -- 描述（关键词追加到末尾）
    local desc = isUnlocked and ((skill.description or "") .. keywordSuffix) or "尚未发现"
    local descChildren = renderKeywordText(desc, preset.descKey, descColor, {
        onKeywordClick = (isUnlocked and not dimmed) and opts.onKeywordClick or nil,
    })

    -- 右侧文字内容
    local nameRowChildren = {
        FSC.Label(preset.nameKey, {
            text = isUnlocked and ((skill.name or skill.id) .. stackInfo) or "???",
            fontColor = nameColor, fontWeight = "bold",
            whiteSpace = "nowrap",
            flexShrink = 1,
        }),
        UI.Panel {
            paddingHorizontal = 6, paddingVertical = 2,
            backgroundColor = { tierColor[1], tierColor[2], tierColor[3], dimmed and 15 or 40 },
            borderRadius = 4,
            flexShrink = 0,
            pointerEvents = "none",
            children = {
                FSC.Label(preset.tierKey, {
                    text = tierLabel,
                    fontColor = dimmed and { 100, 90, 110, 150 } or tierColor,
                    pointerEvents = "none",
                }),
            },
        },
    }
    -- stackableText（codex 页面显示叠加上限）
    if opts.stackableText and #opts.stackableText > 0 then
        table.insert(nameRowChildren, FSC.Label(preset.tierKey, {
            text = opts.stackableText,
            fontColor = COLORS.accentDim,
            flexShrink = 0,
            pointerEvents = "none",
        }))
    end

    local textChildren = {
        -- 名称行
        UI.Panel {
            flexDirection = "row", alignItems = "center", gap = 6,
            flexWrap = "wrap",
            pointerEvents = "none",
            children = nameRowChildren,
        },
        -- 描述（内联关键词）
        UI.Panel {
            flexDirection = "row", flexWrap = "wrap",
            pointerEvents = opts.onKeywordClick and "auto" or "none",
            children = descChildren,
        },
    }

    -- 详情（codex 专属）
    if preset.showDetail and isUnlocked and skill.detail then
        table.insert(textChildren, UI.Panel {
            width = "100%", marginTop = 2,
            paddingHorizontal = 8, paddingVertical = 6,
            backgroundColor = COLORS.detailBg,
            borderRadius = 4,
            pointerEvents = "none",
            children = {
                FSC.Label(preset.descKey, {
                    text = skill.detail,
                    fontColor = opts.detailTextColor or COLORS.textSecondary,
                    pointerEvents = "none",
                }),
            },
        })
    end

    -- 背景色
    local bgColor = opts.backgroundColor or (dimmed and { 30, 22, 50, 80 } or { 30, 22, 50, 180 })

    -- 横向卡主体
    local cardChildren = {}

    -- DMPanel 背景层
    if preset.useDMPanel and configKey then
        table.insert(cardChildren, DMPanel {
            configKey = configKey,
            position = "absolute", left = 0, top = 0,
            width = "100%", height = "100%",
            pointerEvents = "none",
            opacity = dimmed and 0.3 or 1.0,
        })
    end

    -- 图标
    table.insert(cardChildren, iconWidget)

    -- 文字列
    table.insert(cardChildren, UI.Panel {
        flexGrow = 1, flexShrink = 1,
        gap = 3,
        pointerEvents = "none",
        children = textChildren,
    })

    -- 额外子元素（如永恒标记、按钮等）
    if opts.extraChildren then
        for _, child in ipairs(opts.extraChildren) do
            table.insert(cardChildren, child)
        end
    end

    local card = UI.Panel {
        width = opts.widthOverride or "100%",
        flexDirection = "row",
        alignItems = mode == "codex" and "flex-start" or "center",
        gap = preset.gap,
        padding = pad.all or 8,
        borderRadius = preset.borderRadius,
        borderWidth = opts.selected and 2 or (rarityStyle.base.borderWidth or 0),
        borderColor = opts.selected and { 255, 180, 60, 255 }
            or (preset.useDMPanel and { 0, 0, 0, 0 } or (rarityStyle.base.borderColor or { 0, 0, 0, 0 })),
        boxShadow = dimmed and nil or (isUnlocked and rarityStyle.base.boxShadow or nil),
        backgroundColor = not preset.useDMPanel and bgColor or { 0, 0, 0, 0 },
        overflow = "hidden",
        opacity = dimmed and 0.45 or 1.0,
        cursor = (opts.onClick or opts.onInspect) and "pointer" or nil,
        onClick = opts.onClick and function() opts.onClick(skill) end or nil,
        -- 右键 → onInspect（PC）
        onPointerDown = opts.onInspect and function(ev)
            if ev and ev.IsSecondaryButton and ev:IsSecondaryButton() then
                opts.onInspect(skill)
            end
        end or nil,
        -- 长按 → onInspect（移动端）
        onLongPress = opts.onInspect and function()
            opts.onInspect(skill)
        end or nil,
        children = cardChildren,
    }

    -- 传奇呼吸动画
    if not dimmed and isUnlocked then
        RarityStyle.applyAnimation(card, skill.tier, preset.raritySize)
    end

    -- 悬浮效果：hover 时轻微上浮 + tooltip（有交互回调且未置灰时启用）
    if (opts.onClick or opts.onInspect) and not dimmed then
        card:SetStyle({ transition = "translateY 0.15s easeOut" })
        card.props.onPointerEnter = function()
            card:SetStyle({ translateY = -4 })
            if isUnlocked then
                local bl = card:GetAbsoluteLayoutForHitTest()
                if bl and bl.w and bl.w > 0 then
                    SkillTermFloater.Show(skill, { x = bl.x, y = bl.y, w = bl.w, h = bl.h }, card)
                end
            end
        end
        card.props.onPointerLeave = function()
            card:SetStyle({ translateY = 0 })
            SkillTermFloater.Hide()
        end
    end

    return card
end

-- ============================================================================
-- 工具函数（导出供外部使用）
-- ============================================================================

--- 渲染关键词彩色文本
SkillCardWidget.renderKeywordText = renderKeywordText

--- 创建关键词标签行
SkillCardWidget.createKeywordRow = createKeywordRow

--- 文本换行
SkillCardWidget.wrapText = wrapText

return SkillCardWidget
