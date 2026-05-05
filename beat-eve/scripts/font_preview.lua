-- ============================================================================
-- 字体预览器 (Font Preview Tool)
-- 用途: 在引擎内直观对比各候选字体在不同场景下的表现
-- ============================================================================

local UI = require("urhox-libs/UI")

-- ============================================================================
-- 字体候选列表
-- ============================================================================
local FONT_CANDIDATES = {
    -- ======== 正文黑体（已选用） ========
    { family = "alibaba",      label = "阿里巴巴普惠体 (sans)",  file = "Fonts/AlibabaPuHuiTi-Regular.ttf",   category = "body" },
    { family = "sourcehans",   label = "思源黑体 (heiti)",       file = "Fonts/SourceHanSansSC-Regular.otf",  category = "body" },

    -- ======== 正文宋体/仿宋（已选用） ========
    { family = "sourceserif",  label = "思源宋体 (serif)",       file = "Fonts/SourceHanSerifSC-Regular.otf", category = "serif" },
    { family = "zhuque",       label = "朱雀仿宋 (fangsong)",    file = "Fonts/ZhuqueFangsong-Regular.ttf",   category = "serif" },

    -- ======== 标题/装饰字体（已选用） ========
    { family = "smiley",       label = "得意黑 (display)",       file = "Fonts/SmileySans-Oblique.ttf",       category = "display" },
    { family = "zkklt",        label = "站酷快乐体 (fun)",       file = "Fonts/ZhanKuKuaiLeTi.ttf",           category = "display" },
    { family = "wenkai",       label = "霞鹜文楷 (wenkai)",      file = "Fonts/LXGWWenKai-Regular.ttf",       category = "display" },
    { family = "ysbth",        label = "优设标题黑 (impact)",    file = "Fonts/YouSheBiaoTiHei.ttf",          category = "display" },

    -- ======== 等宽字体（已选用） ========
    { family = "firacode",     label = "Fira Code Regular (mono)", file = "Fonts/FiraCode-Regular.ttf",       category = "sans" },
    { family = "firacode-b",   label = "Fira Code Bold (mono)",   file = "Fonts/FiraCode-Bold.ttf",           category = "sans" },
}

-- 预览场景样本文本
local SAMPLES = {
    title       = "节拍前夜 Beat Eve",
    subtitle    = "第三章 · 暗流涌动",
    body        = "在这个充满节奏与旋律的世界里，每一次精准的击打都将化为力量。准备好了吗？让音乐引导你的战斗！",
    button      = "开始游戏",
    score       = "1,280,450",
    combo       = "COMBO x128",
    fps         = "60.0 FPS",
    damage      = "造成 2,847 伤害!",
    hint        = "提示: 按住屏幕可以蓄力攻击，松手释放",
    mixed       = "Lv.99 暗影刺客 ATK:1280 DEF:540 HP:12800/15000",
    digits      = "0123456789 + - × ÷ = % . ,",
    alphabet    = "ABCDEFGHIJKLMNOPQRSTUVWXYZ abcdefghijklmnopqrstuvwxyz",
    -- emoji 样本已移除：引擎 emoji fallback 在多字体注册时有线程安全问题
}

-- 颜色
local C = {
    bg          = { 18, 16, 28, 255 },
    cardBg      = { 30, 28, 45, 240 },
    cardBorder  = { 60, 55, 90, 120 },
    white       = { 255, 255, 255, 255 },
    dim         = { 180, 170, 200, 200 },
    gold        = { 255, 215, 0, 255 },
    accent      = { 130, 100, 255, 255 },
    green       = { 80, 220, 120, 255 },
    red         = { 255, 80, 80, 255 },
    cyan        = { 80, 200, 255, 255 },
    categoryBody    = { 80, 180, 255, 255 },
    categorySerif   = { 220, 140, 255, 255 },
    categoryDisplay = { 255, 180, 80, 255 },
    categoryMono    = { 80, 255, 180, 255 },
    sectionBg   = { 40, 36, 60, 200 },
}

-- ============================================================================
-- 响应式布局参数
-- ============================================================================
local Layout = {}

local function CalcLayout()
    local physW = graphics:GetWidth()
    local dpr = graphics:GetDPR()
    local logicalW = physW / dpr
    local isMobile = logicalW < 600

    Layout.isMobile = isMobile
    Layout.cardPadding = isMobile and 10 or 16
    Layout.rootPadding = isMobile and 8 or 16
    Layout.gap = isMobile and 8 or 12
    Layout.labelWidth = isMobile and 56 or 80
    Layout.labelFontSize = isMobile and 8 or 9
    Layout.headerFontSize = isMobile and 18 or 22
    Layout.subHeaderFontSize = isMobile and 10 or 12
    Layout.fileFontSize = isMobile and 7 or 9

    -- 移动端字号缩小一档
    Layout.fontScale = isMobile and 0.8 or 1.0

    print(string.format("[FontPreview] logical width=%.0f, isMobile=%s, dpr=%.1f",
        logicalW, tostring(isMobile), dpr))
end

-- ============================================================================
-- 生命周期
-- ============================================================================

function Start()
    graphics.windowTitle = "Font Preview Tool"

    -- 构建 fonts 配置：所有候选字体各注册一个 family
    local fontConfigs = {}
    for _, f in ipairs(FONT_CANDIDATES) do
        table.insert(fontConfigs, {
            family = f.family,
            weights = { normal = f.file },
        })
    end

    UI.Init({
        fonts = fontConfigs,
        scale = UI.Scale.DEFAULT,
    })

    CalcLayout()
    CreatePreviewUI()
    SubscribeToEvent("KeyDown", "HandleKeyDown")
    print("=== Font Preview Tool Started ===")
    print("Total candidates: " .. #FONT_CANDIDATES)
end

function Stop()
    UI.Shutdown()
end

---@param eventType string
---@param eventData KeyDownEventData
function HandleKeyDown(eventType, eventData)
    local key = eventData["Key"]:GetInt()
    if key == KEY_ESCAPE then
        engine:Exit()
    end
end

-- ============================================================================
-- UI 构建
-- ============================================================================

function CreatePreviewUI()
    local children = {}

    -- 标题栏
    table.insert(children, CreateHeader())

    -- 分三大区块：正文字体 / 标题字体 / 等宽字体
    local sections = {
        { prefix = "正文黑体 Body",       category = "body",    color = C.categoryBody },
        { prefix = "正文宋体/仿宋 Serif", category = "serif",   color = C.categorySerif },
        { prefix = "标题字体 Display",    category = "display", color = C.categoryDisplay },
        { prefix = "等宽字体 Monospace",  category = "sans",    color = C.categoryMono },
    }

    for _, sec in ipairs(sections) do
        table.insert(children, CreateSectionHeader(sec.prefix, sec.color))
        for _, f in ipairs(FONT_CANDIDATES) do
            if f.category == sec.category then
                table.insert(children, CreateFontCard(f))
            end
        end
    end

    -- 底部间距
    table.insert(children, UI.Panel { height = 40 })

    local root = UI.Panel {
        width = "100%",
        height = "100%",
        backgroundColor = C.bg,
        children = {
            UI.ScrollView {
                width = "100%",
                height = "100%",
                children = {
                    UI.Panel {
                        width = "100%",
                        padding = Layout.rootPadding,
                        gap = Layout.gap,
                        alignItems = "center",
                        children = children,
                    }
                }
            }
        }
    }

    UI.SetRoot(root)
end

--- 顶部标题
function CreateHeader()
    return UI.Panel {
        width = "100%",
        maxWidth = 900,
        padding = Layout.cardPadding,
        gap = 4,
        alignItems = "center",
        children = {
            UI.Label {
                text = "Font Preview Tool",
                fontSize = Layout.headerFontSize,
                fontColor = C.white,
            },
            UI.Label {
                text = "节拍前夜 · 字体候选对比  |  共 " .. #FONT_CANDIDATES .. " 款候选",
                fontSize = Layout.subHeaderFontSize,
                fontColor = C.dim,
            },
        }
    }
end

--- 分区标题
function CreateSectionHeader(title, color)
    return UI.Panel {
        width = "100%",
        maxWidth = 900,
        marginTop = 8,
        paddingLeft = 8,
        paddingBottom = 4,
        borderBottomWidth = 1,
        borderColor = { color[1], color[2], color[3], 80 },
        children = {
            UI.Label {
                text = title,
                fontSize = Layout.isMobile and 12 or 14,
                fontColor = color,
            },
        }
    }
end

--- 单个字体的预览卡片
function CreateFontCard(fontInfo)
    local fm = fontInfo.family
    local categoryColors = {
        body = C.categoryBody, serif = C.categorySerif,
        display = C.categoryDisplay, mono = C.categoryMono,
    }
    local categoryColor = categoryColors[fontInfo.category] or C.categoryBody

    -- 根据字体类型选择不同的预览内容
    local previewRows = {}

    local s = Layout.fontScale
    if fontInfo.category == "body" or fontInfo.category == "serif" then
        previewRows = {
            CreatePreviewRow(fm, "标题",    SAMPLES.title,    math.floor(22 * s), C.white),
            CreatePreviewRow(fm, "副标题",  SAMPLES.subtitle, math.floor(16 * s), C.gold),
            CreatePreviewRow(fm, "正文",    SAMPLES.body,     math.floor(13 * s), C.white),
            CreatePreviewRow(fm, "按钮",    SAMPLES.button,   math.floor(14 * s), C.accent),
            CreatePreviewRow(fm, "提示",    SAMPLES.hint,     math.floor(11 * s), C.dim),
            CreatePreviewRow(fm, "混合",    SAMPLES.mixed,    math.floor(12 * s), C.cyan),
        }
    elseif fontInfo.category == "display" then
        previewRows = {
            CreatePreviewRow(fm, "大标题", SAMPLES.title,    math.floor(28 * s), C.white),
            CreatePreviewRow(fm, "章节",   SAMPLES.subtitle, math.floor(22 * s), C.gold),
            CreatePreviewRow(fm, "按钮",   SAMPLES.button,   math.floor(16 * s), C.accent),
            CreatePreviewRow(fm, "伤害",   SAMPLES.damage,   math.floor(20 * s), C.red),
            CreatePreviewRow(fm, "正文",   SAMPLES.body,     math.floor(13 * s), C.dim),
        }
    else
        previewRows = {
            CreatePreviewRow(fm, "分数",   SAMPLES.score,    math.floor(20 * s), C.gold),
            CreatePreviewRow(fm, "Combo",  SAMPLES.combo,    math.floor(18 * s), C.accent),
            CreatePreviewRow(fm, "FPS",    SAMPLES.fps,      math.floor(14 * s), C.green),
            CreatePreviewRow(fm, "数字",   SAMPLES.digits,   math.floor(16 * s), C.white),
            CreatePreviewRow(fm, "字母",   SAMPLES.alphabet, math.floor(13 * s), C.dim),
        }
    end

    -- 卡片头部：字体名称用该字体自身渲染，更直观
    local nameFontSize = Layout.isMobile and 16 or 20
    local cardChildren = {
        -- 顶部区域：彩色标记条 + 字体名 + 文件路径
        UI.Panel {
            width = "100%",
            paddingBottom = 8,
            gap = 4,
            borderBottomWidth = 1,
            borderColor = { 60, 55, 90, 80 },
            children = {
                -- 彩色标记条
                UI.Panel {
                    width = "100%",
                    height = 3,
                    borderRadius = 2,
                    backgroundColor = categoryColor,
                    marginBottom = 4,
                },
                -- 字体名称（用该字体自身渲染！）
                UI.Label {
                    text = fontInfo.label,
                    fontSize = nameFontSize,
                    fontColor = C.white,
                    fontFamily = fm,
                },
                -- 文件路径
                UI.Label {
                    text = fontInfo.file,
                    fontSize = Layout.fileFontSize,
                    fontColor = { 120, 110, 150, 160 },
                },
            },
        },
    }

    for _, row in ipairs(previewRows) do
        table.insert(cardChildren, row)
    end

    return UI.Panel {
        width = "100%",
        maxWidth = 900,
        padding = Layout.cardPadding,
        gap = Layout.isMobile and 4 or 6,
        backgroundColor = C.cardBg,
        borderRadius = Layout.isMobile and 8 or 10,
        borderWidth = 1,
        borderColor = C.cardBorder,
        children = cardChildren,
    }
end

--- 单行预览
function CreatePreviewRow(fontFamily, label, text, fontSize, fontColor)
    if Layout.isMobile then
        -- 移动端：标签在上，预览文本在下，纵向排列
        return UI.Panel {
            width = "100%",
            gap = 1,
            children = {
                UI.Label {
                    text = label,
                    fontSize = Layout.labelFontSize,
                    fontColor = { 100, 95, 130, 180 },
                },
                UI.Label {
                    text = text,
                    fontSize = fontSize,
                    fontColor = fontColor,
                    fontFamily = fontFamily,
                },
            }
        }
    else
        return UI.Panel {
            width = "100%",
            flexDirection = "row",
            gap = 12,
            alignItems = "flex-start",
            children = {
                UI.Label {
                    text = label,
                    fontSize = Layout.labelFontSize,
                    fontColor = { 100, 95, 130, 180 },
                    width = Layout.labelWidth,
                    flexShrink = 0,
                    paddingTop = 2,
                },
                UI.Label {
                    text = text,
                    fontSize = fontSize,
                    fontColor = fontColor,
                    fontFamily = fontFamily,
                    flexShrink = 1,
                },
            }
        }
    end
end
