-- ============================================================================
-- core/DrawingMachineData.lua - 画图机纯数据表
-- 从 DrawingMachine.lua 提取的纯数据定义（预设/参数/纹理注册表）
-- 不含任何渲染逻辑，不依赖 NanoVG
-- ============================================================================

local D = {}

-- ============================================================================
-- 默认参数（完整参数表，含 L8 + 质感增强）
-- ============================================================================
D.DEFAULT_PARAMS = {
    -- 形状
    width           = 200,
    height          = 48,
    cornerRadius    = 12,    -- v3.0: 从10→12，匹配已调好的主流圆角

    -- 色彩（v3.0: 基于已调好的标题/战斗/商店按钮提炼的最佳默认值）
    hue             = 278,   -- 紫色系主调（从270→278，匹配实际主题色）
    saturation      = 72,    -- 从65→72，更饱和有活力
    brightness      = 42,    -- 从35→42，略提亮避免过暗

    -- L0 外阴影（v3.0: 加重阴影提升立体感，匹配已调好的按钮风格）
    shadowEnable    = true,
    shadowOffsetY   = 4,     -- 从3→4
    shadowSpread    = 10,    -- 从6→10，更强的投影扩散
    shadowAlpha     = 80,    -- 从60→80，更明显的阴影

    -- L1 背景渐变（v3.0: 更明显的明暗渐变）
    gradTopOffset   = 12,    -- 从10→12，顶部更亮
    gradBotOffset   = -12,   -- 从-10→-12，底部更暗
    gradAlpha       = 255,

    -- L2 中心暗区（v3.0: 默认开启，增加深度感）
    centerDimEnable = true,  -- 从false→true！大多数已调好的元素都开启了此项
    centerDimSpread = 70,    -- 从60→70，更柔和的暗区过渡
    centerDimAlpha  = 100,

    -- L3 顶部高光带（v3.0: 默认开启，增加材质光泽感）
    topHighEnable   = true,  -- 从false→true！
    topHighRatio    = 15,    -- 从12→15
    topHighAlpha    = 65,    -- 从80→65，柔和不刺眼

    -- L4 底部反光（v3.0: 默认开启，匹配已调好的按钮）
    botGlowEnable   = true,  -- 从false→true！
    botGlowRatio    = 10,    -- 从8→10
    botGlowAlpha    = 45,    -- 从40→45

    -- L5 内发光/内阴影（v3.0: 增强参数）
    innerGlowEnable = true,
    innerGlowSpread = 12,    -- 从4→12，更宽的内发光
    innerGlowAlpha  = 80,    -- 从40→80，更明显
    innerGlowBright = 20,    -- 从30→20，稍暗一点更自然

    -- L6 内描边（v3.0: 默认开启，增加边界清晰度）
    innerStrokeEnable = true,  -- 从false→true！
    innerStrokeWidth  = 2.5,   -- 从2→2.5
    innerStrokeBright = 10,    -- 从-30→10，亮描边更有质感

    -- L7 外描边
    outerStrokeEnable = true,
    outerStrokeWidth  = 2.0,   -- 从1.0→2.0
    outerStrokeBright = -15,   -- 从20→-15，暗外描边形成凹陷感

    -- L8 微纹理（v3.0: 默认开启织物纹理，增加质感）
    textureEnable   = true,  -- 从false→true！
    textureType     = 1,     -- 1=fabric_weave（最常用）
    textureAlpha    = 25,    -- 从15→25，更明显但不抢眼
    textureScale    = 1.5,   -- 从1.0→1.5
    textureTint     = 2,     -- 从0→2（暗色调），匹配已调好的按钮

    -- L9 色调微变（v3.0: 默认开启，增加有机质感）
    toneVarEnable   = true,  -- 从false→true！
    toneVarStrength = 15,    -- 从20→15，适中的变化

    -- L10 对角光扫（v4.0: 斜向光带扫过面板，可动画驱动）
    sweepEnable     = false,  -- 默认关闭，按需开启
    sweepAlpha      = 40,     -- 光带透明度 0~255
    sweepWidth      = 30,     -- 光带宽度百分比 (0~100)
    sweepAngle      = 45,     -- 扫描角度（度）
    sweepProgress   = 0.5,    -- 光带位置 0~1（动画驱动）

    -- L11 四角辉光（v4.0: 角落径向发光，增加高级感）
    cornerGlowEnable  = false,
    cornerGlowAlpha   = 35,   -- 辉光透明度 0~255
    cornerGlowRadius  = 40,   -- 辉光半径占比百分比
    cornerGlowColor   = nil,  -- {r,g,b} 自定义颜色，nil=白色
    cornerGlowAlphas  = nil,  -- {a1,a2,a3,a4} 四角独立透明度

    -- L12 暗角/渐晕（v4.0: 中心→边缘渐暗，聚焦效果）
    vignetteEnable    = false,
    vignetteAlpha     = 50,    -- 边缘暗度 0~255
    vignetteStrength  = 60,    -- 暗区范围 0~100
    vignetteColor     = nil,   -- {r,g,b} 自定义颜色，nil=黑色

    -- L13 扫描线（v4.0: CRT/赛博朋克水平细线）
    scanlineEnable    = false,
    scanlineAlpha     = 20,    -- 线透明度 0~255
    scanlineSpacing   = 4,     -- 线间距（像素）
    scanlineThickness = 1,     -- 线粗（像素）
    scanlineColor     = nil,   -- {r,g,b} 自定义颜色，nil=黑色

    -- L14 边缘柔化（v4.0: 四边独立羽化暗化）
    featherEnable     = false,
    featherSize       = 15,    -- 默认羽化宽度（像素）
    featherAlpha      = 30,    -- 羽化透明度
    featherColor      = nil,   -- {r,g,b}，nil=黑色
    featherTop        = nil,   -- 单独控制各边（nil=使用featherSize）
    featherBottom     = nil,
    featherLeft       = nil,
    featherRight      = nil,

    -- L15 对角渐变叠加（v4.0: 打破上下对称的斜向色彩层）
    diagGradEnable    = false,
    diagGradAlpha     = 30,     -- 渐变透明度
    diagGradAngle     = 135,    -- 渐变角度（度）
    diagGradColorFrom = nil,    -- {r,g,b}，nil=白色
    diagGradColorTo   = nil,    -- {r,g,b}，nil=基色暗化

    -- ═══ 渲染管线 ═══
    pipeline        = "procedural", -- "procedural" = L0-L9程序化, "textured" = 纹理面板

    -- ═══ 纹理面板参数 (pipeline="textured" 时生效) ═══
    -- 纹理选择
    tpTexType       = 1,     -- 纹理索引 1~8 (对应 TEXTURE_LIB)
    tpRenderMode    = 1,     -- 1=nine_slice, 2=tile, 3=stretch
    tpTexAlpha      = 255,   -- 纹理不透明度 0~255

    -- 九宫格切片 (renderMode=1 时生效)
    tpSliceLeft     = 16,
    tpSliceTop      = 16,
    tpSliceRight    = 16,
    tpSliceBottom   = 16,

    -- 叠色
    tpOverlayEnable = false,
    tpOverlayHue    = 270,
    tpOverlaySat    = 50,
    tpOverlayBright = 40,
    tpOverlayAlpha  = 60,

    -- 描边
    tpBorderEnable  = true,
    tpBorderWidth   = 1,
    tpBorderAlpha   = 120,
    tpBorderBright  = 20,

    -- 纹理边框（v2.6: 独立纹理边框层，叠加在叠色之上、程序化描边之前）
    tpBorderTexEnable    = false,
    tpBorderTexType      = 1,       -- BORDER_TEX_LIB 索引
    tpBorderTexAlpha     = 255,
    tpBorderTexScale     = 100,     -- 缩放百分比（50~300 → 0.5x~3.0x），默认100=原始大小
    tpBorderTexOffset    = 0,       -- 额外偏移（正=向外扩，负=向内收），默认0
    tpBorderTexTintEnable = false,
    tpBorderTexTintHue   = 270,
    tpBorderTexTintSat   = 50,
    tpBorderTexTintBright = 60,
}

-- ============================================================================
-- 纹理库
-- ============================================================================

-- 纹理库（v2.4: 合并全部 8 种可用纹理，统一管理）
-- 每项: { path, size, label }
-- textureType 1~8 对应此数组下标
D.TEXTURE_LIB = {
    { path = "Textures/UI/fabric_weave_64.png",     size = 64,  label = "织物纹理 64" },
    { path = "Textures/UI/fine_grain_64.png",       size = 64,  label = "细颗粒 64" },
    { path = "Textures/UI/coarse_noise_64.png",     size = 64,  label = "粗噪声 64" },
    { path = "Textures/UI/organic_pattern_128.png", size = 128, label = "有机花纹 128" },
    { path = "Textures/UI/speckle_dot_64.png",      size = 64,  label = "斑点 64" },
    { path = "Textures/UI/noise_fine_32.png",       size = 32,  label = "噪声细 32" },
    { path = "Textures/UI/noise_tile_64.png",       size = 64,  label = "噪声平铺 64" },
    { path = "Textures/UI/grain_32.png",            size = 32,  label = "颗粒 32" },
    -- v3.0: 新增纹理素材
    { path = "Textures/UI/velvet_purple_64.png",    size = 64,  label = "丝绒紫 64" },
    { path = "Textures/UI/brushed_metal_64.png",    size = 64,  label = "拉丝金属 64" },
    { path = "Textures/UI/hex_grid_128.png",        size = 128, label = "蜂巢网格 128" },
}

-- v2.6: 边框纹理库（基于 TEXTURE_CATALOG 的可染色边框素材）
D.BORDER_TEX_LIB = {
    { catalogKey = "clean_frame_1",  label = "干净边框-1" },
    { catalogKey = "clean_frame_3",  label = "干净边框-3" },
    { catalogKey = "icon_frame_1",   label = "图标边框-1" },
    { catalogKey = "icon_frame_5",   label = "图标边框-5" },
    { catalogKey = "ornate_frame_1", label = "华丽卷纹" },
    { catalogKey = "diamond_frame_1",label = "钻石双线" },
    { catalogKey = "dot_frame_1",    label = "圆点几何" },
    { catalogKey = "weave_frame_1",  label = "编织结纹" },
    { catalogKey = "glow_frame_1",   label = "霓虹发光" },
    { catalogKey = "vine_frame_1",   label = "藤蔓自然" },
    -- v3.0: 新增边框素材
    { catalogKey = "double_line_frame", label = "双线边框" },
    { catalogKey = "music_note_frame",  label = "音符装饰" },
}

-- 兼容旧接口：按 index 取路径/尺寸
D.TEXTURE_PATHS = {}
D.TEXTURE_SIZES = {}
for i, entry in ipairs(D.TEXTURE_LIB) do
    D.TEXTURE_PATHS[i] = entry.path
    D.TEXTURE_SIZES[i] = entry.size
end

-- ============================================================================
-- 参数组定义与元信息（用于UI分组展示/滑块生成）
-- ============================================================================

D.PARAM_GROUPS = {
    { name = "形状",     keys = { "width", "height", "cornerRadius" } },
    { name = "色彩",     keys = { "hue", "saturation", "brightness" } },
    { name = "L0 外阴影", keys = { "shadowEnable", "shadowOffsetY", "shadowSpread", "shadowAlpha" } },
    { name = "L1 背景渐变", keys = { "gradTopOffset", "gradBotOffset", "gradAlpha" } },
    { name = "L2 中心暗区", keys = { "centerDimEnable", "centerDimSpread", "centerDimAlpha" } },
    { name = "L3 顶部高光", keys = { "topHighEnable", "topHighRatio", "topHighAlpha" } },
    { name = "L4 底部反光", keys = { "botGlowEnable", "botGlowRatio", "botGlowAlpha" } },
    { name = "L5 内发光",   keys = { "innerGlowEnable", "innerGlowSpread", "innerGlowAlpha", "innerGlowBright" } },
    { name = "L6 内描边",   keys = { "innerStrokeEnable", "innerStrokeWidth", "innerStrokeBright" } },
    { name = "L7 外描边",   keys = { "outerStrokeEnable", "outerStrokeWidth", "outerStrokeBright" } },
    { name = "L8 微纹理",  keys = { "textureEnable", "textureType", "textureAlpha", "textureScale", "textureTint" } },
    { name = "L9 色调微变", keys = { "toneVarEnable", "toneVarStrength" } },

    -- ═══ 纹理面板管线参数组 ═══
    { name = "渲染管线",   keys = { "pipeline" },           pipelineGroup = "switch" },
    { name = "TP-纹理选择", keys = { "tpTexType", "tpRenderMode", "tpTexAlpha" }, pipelineGroup = "textured" },
    { name = "TP-九宫格切片", keys = { "tpSliceLeft", "tpSliceTop", "tpSliceRight", "tpSliceBottom" }, pipelineGroup = "textured" },
    { name = "TP-叠色",    keys = { "tpOverlayEnable", "tpOverlayHue", "tpOverlaySat", "tpOverlayBright", "tpOverlayAlpha" }, pipelineGroup = "textured" },
    { name = "TP-描边",    keys = { "tpBorderEnable", "tpBorderWidth", "tpBorderAlpha", "tpBorderBright" }, pipelineGroup = "textured" },
    { name = "花纹边框", keys = { "tpBorderTexEnable", "tpBorderTexType", "tpBorderTexAlpha", "tpBorderTexScale", "tpBorderTexOffset", "tpBorderTexTintEnable", "tpBorderTexTintHue", "tpBorderTexTintSat", "tpBorderTexTintBright" } },
}

D.PARAM_META = {
    width           = { label = "宽度",       min = 40,   max = 500,  step = 1 },
    height          = { label = "高度",       min = 20,   max = 200,  step = 1 },
    cornerRadius    = { label = "圆角半径",    min = 0,    max = 40,   step = 1 },
    hue             = { label = "色相",       min = 0,    max = 360,  step = 1 },
    saturation      = { label = "饱和度",     min = 0,    max = 100,  step = 1 },
    brightness      = { label = "明度",       min = 0,    max = 100,  step = 1 },
    shadowEnable    = { label = "开启",       toggle = true },
    shadowOffsetY   = { label = "偏移Y",      min = 0,    max = 15,   step = 1 },
    shadowSpread    = { label = "扩散",       min = 0,    max = 30,   step = 1 },
    shadowAlpha     = { label = "强度",       min = 0,    max = 200,  step = 1 },
    gradTopOffset   = { label = "顶部偏移",   min = -50,  max = 50,   step = 1 },
    gradBotOffset   = { label = "底部偏移",   min = -50,  max = 50,   step = 1 },
    gradAlpha       = { label = "不透明度",   min = 0,    max = 255,  step = 1 },
    centerDimEnable = { label = "开启",       toggle = true },
    centerDimSpread = { label = "收敛距离",   min = 5,    max = 150,  step = 1 },
    centerDimAlpha  = { label = "暗区强度",   min = 0,    max = 200,  step = 1 },
    topHighEnable   = { label = "开启",       toggle = true },
    topHighRatio    = { label = "高度%",      min = 2,    max = 50,   step = 1 },
    topHighAlpha    = { label = "透明度",     min = 0,    max = 200,  step = 1 },
    botGlowEnable   = { label = "开启",       toggle = true },
    botGlowRatio    = { label = "高度%",      min = 2,    max = 30,   step = 1 },
    botGlowAlpha    = { label = "透明度",     min = 0,    max = 150,  step = 1 },
    innerGlowEnable = { label = "开启",       toggle = true },
    innerGlowSpread = { label = "扩散",       min = 0,    max = 30,   step = 1 },
    innerGlowAlpha  = { label = "强度",       min = 0,    max = 200,  step = 1 },
    innerGlowBright = { label = "亮度方向",   min = -80,  max = 80,   step = 1 },
    innerStrokeEnable = { label = "开启",     toggle = true },
    innerStrokeWidth  = { label = "宽度",     min = 0.5,  max = 12,   step = 0.5 },
    innerStrokeBright = { label = "亮度偏移", min = -80,  max = 80,   step = 1 },
    outerStrokeEnable = { label = "开启",     toggle = true },
    outerStrokeWidth  = { label = "宽度",     min = 0.5,  max = 6,    step = 0.5 },
    outerStrokeBright = { label = "亮度偏移", min = -50,  max = 80,   step = 1 },
    textureEnable   = { label = "开启",       toggle = true },
    textureType     = { label = "纹理类型",   min = 1,    max = 11,   step = 1 },  -- v3.0: 从8→11（新增丝绒紫/拉丝金属/蜂巢）
    textureAlpha    = { label = "纹理强度",   min = 0,    max = 80,   step = 1 },
    textureScale    = { label = "纹理缩放",   min = 0.25, max = 4,    step = 0.25 },
    textureTint     = { label = "着色模式",   min = 0,    max = 3,    step = 1 },
    toneVarEnable   = { label = "开启",       toggle = true },
    toneVarStrength = { label = "变化强度",   min = 0,    max = 60,   step = 1 },

    -- ═══ 渲染管线 ═══
    pipeline        = { label = "管线切换",   toggle = true, pipelineToggle = true }, -- 特殊标记

    -- ═══ 纹理面板参数 ═══
    tpTexType       = { label = "纹理类型",   min = 1,    max = 11,   step = 1 },  -- v3.0: 从8→11
    tpRenderMode    = { label = "渲染模式",   min = 1,    max = 3,    step = 1 },
    tpTexAlpha      = { label = "纹理不透明", min = 0,    max = 255,  step = 1 },
    tpSliceLeft     = { label = "左切片",     min = 0,    max = 64,   step = 1 },
    tpSliceTop      = { label = "上切片",     min = 0,    max = 64,   step = 1 },
    tpSliceRight    = { label = "右切片",     min = 0,    max = 64,   step = 1 },
    tpSliceBottom   = { label = "下切片",     min = 0,    max = 64,   step = 1 },
    tpOverlayEnable = { label = "叠色开关",   toggle = true },
    tpOverlayHue    = { label = "叠色色相",   min = 0,    max = 360,  step = 1 },
    tpOverlaySat    = { label = "叠色饱和度", min = 0,    max = 100,  step = 1 },
    tpOverlayBright = { label = "叠色明度",   min = 0,    max = 100,  step = 1 },
    tpOverlayAlpha  = { label = "叠色强度",   min = 0,    max = 200,  step = 1 },
    tpBorderEnable  = { label = "描边开关",   toggle = true },
    tpBorderWidth   = { label = "描边宽度",   min = 0.5,  max = 6,    step = 0.5 },
    tpBorderAlpha   = { label = "描边强度",   min = 0,    max = 255,  step = 1 },
    tpBorderBright  = { label = "描边亮度偏移", min = -50, max = 80,  step = 1 },

    -- ═══ v2.6: 纹理边框参数 ═══
    tpBorderTexEnable    = { label = "纹理边框开关", toggle = true },
    tpBorderTexType      = { label = "边框类型",     min = 1,   max = #D.BORDER_TEX_LIB, step = 1 },
    tpBorderTexAlpha     = { label = "边框不透明",   min = 0,   max = 255, step = 1 },
    tpBorderTexScale     = { label = "边框缩放",     min = 50,  max = 300, step = 5 },
    tpBorderTexOffset    = { label = "边框偏移",     min = -20, max = 30,  step = 1 },
    tpBorderTexTintEnable = { label = "边框染色",    toggle = true },
    tpBorderTexTintHue   = { label = "边框色相",     min = 0,   max = 360, step = 1 },
    tpBorderTexTintSat   = { label = "边框饱和度",   min = 0,   max = 100, step = 1 },
    tpBorderTexTintBright = { label = "边框明度",    min = 0,   max = 100, step = 1 },
}

-- ============================================================================
-- 预设配方（从参考素材学到的画法）
-- ============================================================================
D.PRESETS = {
    -- ═══════ 对话框系列 ═══════
    ["紫对话框"] = {
        width = 300, height = 60, cornerRadius = 15,
        hue = 300, saturation = 84, brightness = 31,
        shadowEnable = true, shadowOffsetY = 3, shadowSpread = 8, shadowAlpha = 80,
        gradTopOffset = 10, gradBotOffset = -20, gradAlpha = 255,
        centerDimEnable = true, centerDimSpread = 80, centerDimAlpha = 120,
        topHighEnable = false,
        botGlowEnable = false,
        innerGlowEnable = true, innerGlowSpread = 15, innerGlowAlpha = 100, innerGlowBright = 30,
        innerStrokeEnable = false,
        outerStrokeEnable = false,
        textureEnable = true, textureType = 2, textureAlpha = 14, textureScale = 1.5, textureTint = 1,
        toneVarEnable = true, toneVarStrength = 15,
    },
    ["灰对话框(凹陷)"] = {
        width = 300, height = 60, cornerRadius = 15,
        hue = 0, saturation = 0, brightness = 24,
        shadowEnable = true, shadowOffsetY = 2, shadowSpread = 6, shadowAlpha = 60,
        gradTopOffset = 5, gradBotOffset = -10, gradAlpha = 255,
        centerDimEnable = true, centerDimSpread = 60, centerDimAlpha = 100,
        topHighEnable = true, topHighRatio = 10, topHighAlpha = 180,
        botGlowEnable = false,
        innerGlowEnable = true, innerGlowSpread = 12, innerGlowAlpha = 80, innerGlowBright = 25,
        innerStrokeEnable = true, innerStrokeWidth = 8, innerStrokeBright = -70,
        outerStrokeEnable = false,
        textureEnable = true, textureType = 2, textureAlpha = 10, textureScale = 1.0, textureTint = 0,
        toneVarEnable = false,
    },
    ["橙对话框(警告)"] = {
        width = 300, height = 60, cornerRadius = 15,
        hue = 11, saturation = 92, brightness = 36,
        shadowEnable = true, shadowOffsetY = 3, shadowSpread = 8, shadowAlpha = 80,
        gradTopOffset = 5, gradBotOffset = -15, gradAlpha = 255,
        centerDimEnable = false,
        topHighEnable = true, topHighRatio = 10, topHighAlpha = 120,
        botGlowEnable = false,
        innerGlowEnable = true, innerGlowSpread = 8, innerGlowAlpha = 50, innerGlowBright = 10,
        innerStrokeEnable = true, innerStrokeWidth = 5, innerStrokeBright = -50,
        outerStrokeEnable = false,
        textureEnable = true, textureType = 2, textureAlpha = 10, textureScale = 1.2, textureTint = 1,
        toneVarEnable = true, toneVarStrength = 12,
    },
    ["蓝对话框"] = {
        width = 300, height = 60, cornerRadius = 15,
        hue = 201, saturation = 71, brightness = 40,
        shadowEnable = true, shadowOffsetY = 3, shadowSpread = 6, shadowAlpha = 60,
        gradTopOffset = 5, gradBotOffset = -5, gradAlpha = 255,
        centerDimEnable = false,
        topHighEnable = true, topHighRatio = 15, topHighAlpha = 50,
        botGlowEnable = false,
        innerGlowEnable = false,
        innerStrokeEnable = true, innerStrokeWidth = 2, innerStrokeBright = -60,
        outerStrokeEnable = false,
        textureEnable = true, textureType = 2, textureAlpha = 8, textureScale = 1.0, textureTint = 1,
        toneVarEnable = true, toneVarStrength = 10,
    },

    -- ═══════ TextBox 系列 ═══════
    ["TextBox亮"] = {
        width = 100, height = 100, cornerRadius = 24,
        hue = 239, saturation = 30, brightness = 28,
        shadowEnable = false,
        gradTopOffset = 5, gradBotOffset = -5, gradAlpha = 255,
        centerDimEnable = true, centerDimSpread = 40, centerDimAlpha = 90,
        topHighEnable = false,
        botGlowEnable = false,
        innerGlowEnable = true, innerGlowSpread = 10, innerGlowAlpha = 100, innerGlowBright = 25,
        innerStrokeEnable = true, innerStrokeWidth = 3, innerStrokeBright = -25,
        outerStrokeEnable = false,
        textureEnable = false,
        toneVarEnable = true, toneVarStrength = 8,
    },
    ["TextBox暗"] = {
        width = 100, height = 100, cornerRadius = 24,
        hue = 223, saturation = 45, brightness = 24,
        shadowEnable = false,
        gradTopOffset = 5, gradBotOffset = -5, gradAlpha = 255,
        centerDimEnable = true, centerDimSpread = 40, centerDimAlpha = 95,
        topHighEnable = false,
        botGlowEnable = false,
        innerGlowEnable = true, innerGlowSpread = 10, innerGlowAlpha = 100, innerGlowBright = 28,
        innerStrokeEnable = true, innerStrokeWidth = 3, innerStrokeBright = -20,
        outerStrokeEnable = false,
        textureEnable = false,
        toneVarEnable = true, toneVarStrength = 10,
    },
    ["TextBoxSmall亮边"] = {
        width = 150, height = 36, cornerRadius = 8,
        hue = 243, saturation = 22, brightness = 33,
        shadowEnable = false,
        gradTopOffset = 8, gradBotOffset = -8, gradAlpha = 255,
        centerDimEnable = true, centerDimSpread = 30, centerDimAlpha = 130,
        topHighEnable = false,
        botGlowEnable = false,
        innerGlowEnable = false,
        innerStrokeEnable = true, innerStrokeWidth = 2, innerStrokeBright = 15,
        outerStrokeEnable = false,
        textureEnable = true, textureType = 3, textureAlpha = 32, textureScale = 0.75, textureTint = 2,
        toneVarEnable = true, toneVarStrength = 25,
    },
    ["TextBoxSmall暗边"] = {
        width = 150, height = 36, cornerRadius = 8,
        hue = 240, saturation = 28, brightness = 26,
        shadowEnable = false,
        gradTopOffset = 8, gradBotOffset = -8, gradAlpha = 255,
        centerDimEnable = true, centerDimSpread = 30, centerDimAlpha = 135,
        topHighEnable = false,
        botGlowEnable = false,
        innerGlowEnable = false,
        innerStrokeEnable = true, innerStrokeWidth = 2, innerStrokeBright = 20,
        outerStrokeEnable = false,
        textureEnable = true, textureType = 3, textureAlpha = 30, textureScale = 0.75, textureTint = 2,
        toneVarEnable = true, toneVarStrength = 25,
    },

    -- ═══════ 卡面框 ═══════
    ["卡面框-品质紫"] = {
        width = 120, height = 180, cornerRadius = 0,
        hue = 261, saturation = 42, brightness = 16,
        shadowEnable = true, shadowOffsetY = 4, shadowSpread = 10, shadowAlpha = 100,
        gradTopOffset = 0, gradBotOffset = 0, gradAlpha = 255,
        centerDimEnable = false,
        topHighEnable = true, topHighRatio = 8, topHighAlpha = 60,
        botGlowEnable = true, botGlowRatio = 8, botGlowAlpha = 60,
        innerGlowEnable = false,
        innerStrokeEnable = false,
        outerStrokeEnable = true, outerStrokeWidth = 2, outerStrokeBright = 30,
        textureEnable = true, textureType = 4, textureAlpha = 20, textureScale = 1.0, textureTint = 1,
        toneVarEnable = true, toneVarStrength = 12,
    },

    -- ═══════ 毛毯/织物背景风格 ═══════
    ["毛毯-紫"] = {
        width = 200, height = 120, cornerRadius = 6,
        hue = 280, saturation = 68, brightness = 38,
        shadowEnable = true, shadowOffsetY = 2, shadowSpread = 6, shadowAlpha = 50,
        gradTopOffset = 3, gradBotOffset = -3, gradAlpha = 255,
        centerDimEnable = false,
        topHighEnable = false,
        botGlowEnable = false,
        innerGlowEnable = false,
        innerStrokeEnable = false,
        outerStrokeEnable = true, outerStrokeWidth = 1.5, outerStrokeBright = 25,
        textureEnable = true, textureType = 1, textureAlpha = 35, textureScale = 1.0, textureTint = 2,
        toneVarEnable = true, toneVarStrength = 18,
    },
    ["毛毯-蓝"] = {
        width = 200, height = 120, cornerRadius = 6,
        hue = 220, saturation = 82, brightness = 50,
        shadowEnable = true, shadowOffsetY = 2, shadowSpread = 6, shadowAlpha = 50,
        gradTopOffset = 3, gradBotOffset = -3, gradAlpha = 255,
        centerDimEnable = false,
        topHighEnable = false,
        botGlowEnable = false,
        innerGlowEnable = false,
        innerStrokeEnable = false,
        outerStrokeEnable = true, outerStrokeWidth = 1.5, outerStrokeBright = 25,
        textureEnable = true, textureType = 1, textureAlpha = 30, textureScale = 1.0, textureTint = 2,
        toneVarEnable = true, toneVarStrength = 15,
    },

    -- ═══════ 哥特风格 ═══════
    ["哥特-暗金"] = {
        width = 160, height = 80, cornerRadius = 4,
        hue = 30, saturation = 55, brightness = 22,
        shadowEnable = true, shadowOffsetY = 3, shadowSpread = 8, shadowAlpha = 100,
        gradTopOffset = 8, gradBotOffset = -12, gradAlpha = 255,
        centerDimEnable = true, centerDimSpread = 50, centerDimAlpha = 80,
        topHighEnable = true, topHighRatio = 8, topHighAlpha = 50,
        botGlowEnable = false,
        innerGlowEnable = true, innerGlowSpread = 6, innerGlowAlpha = 60, innerGlowBright = -15,
        innerStrokeEnable = false,
        outerStrokeEnable = false,
        textureEnable = true, textureType = 4, textureAlpha = 40, textureScale = 0.75, textureTint = 1,
        toneVarEnable = true, toneVarStrength = 30,
    },

    -- ═══════ 休闲风格 ═══════
    ["休闲-暖木"] = {
        width = 180, height = 60, cornerRadius = 12,
        hue = 25, saturation = 50, brightness = 45,
        shadowEnable = true, shadowOffsetY = 3, shadowSpread = 6, shadowAlpha = 60,
        gradTopOffset = 10, gradBotOffset = -8, gradAlpha = 255,
        centerDimEnable = false,
        topHighEnable = true, topHighRatio = 15, topHighAlpha = 80,
        botGlowEnable = false,
        innerGlowEnable = false,
        innerStrokeEnable = false,
        outerStrokeEnable = true, outerStrokeWidth = 2.0, outerStrokeBright = -20,
        textureEnable = true, textureType = 5, textureAlpha = 35, textureScale = 1.0, textureTint = 1,
        toneVarEnable = true, toneVarStrength = 20,
    },

    -- ═══════ 纹理面板预设（pipeline="textured"）═══════
    ["TP-紫叠色九宫格"] = {
        pipeline = "textured",
        width = 200, height = 80, cornerRadius = 10,
        shadowEnable = true, shadowOffsetY = 3, shadowSpread = 6, shadowAlpha = 60,
        tpTexType = 7, tpRenderMode = 1, tpTexAlpha = 255,
        tpSliceLeft = 16, tpSliceTop = 16, tpSliceRight = 16, tpSliceBottom = 16,
        tpOverlayEnable = true, tpOverlayHue = 270, tpOverlaySat = 50, tpOverlayBright = 40, tpOverlayAlpha = 60,
        tpBorderEnable = true, tpBorderWidth = 1, tpBorderAlpha = 120, tpBorderBright = 20,
    },
    ["TP-暗蓝平铺"] = {
        pipeline = "textured",
        width = 200, height = 80, cornerRadius = 8,
        shadowEnable = true, shadowOffsetY = 2, shadowSpread = 5, shadowAlpha = 50,
        tpTexType = 6, tpRenderMode = 2, tpTexAlpha = 200,
        tpSliceLeft = 16, tpSliceTop = 16, tpSliceRight = 16, tpSliceBottom = 16,
        tpOverlayEnable = true, tpOverlayHue = 210, tpOverlaySat = 60, tpOverlayBright = 30, tpOverlayAlpha = 80,
        tpBorderEnable = true, tpBorderWidth = 1, tpBorderAlpha = 100, tpBorderBright = 15,
    },
    ["TP-拉伸无叠色"] = {
        pipeline = "textured",
        width = 200, height = 80, cornerRadius = 6,
        shadowEnable = false,
        tpTexType = 4, tpRenderMode = 3, tpTexAlpha = 255,
        tpSliceLeft = 16, tpSliceTop = 16, tpSliceRight = 16, tpSliceBottom = 16,
        tpOverlayEnable = false,
        tpBorderEnable = false,
    },
    ["TP-金边织物"] = {
        pipeline = "textured",
        width = 200, height = 80, cornerRadius = 4,
        shadowEnable = true, shadowOffsetY = 4, shadowSpread = 8, shadowAlpha = 80,
        tpTexType = 1, tpRenderMode = 2, tpTexAlpha = 255,
        tpSliceLeft = 16, tpSliceTop = 16, tpSliceRight = 16, tpSliceBottom = 16,
        tpOverlayEnable = true, tpOverlayHue = 35, tpOverlaySat = 45, tpOverlayBright = 35, tpOverlayAlpha = 50,
        tpBorderEnable = true, tpBorderWidth = 2, tpBorderAlpha = 180, tpBorderBright = 40,
    },
}

-- ============================================================================
-- 渲染模式常量与标签
-- ============================================================================
D.RENDER_MODES = { "nine_slice", "tile", "stretch", "cover", "contain" }
D.RENDER_MODE_LABELS = { "九宫格", "平铺", "拉伸", "覆盖", "适应" }

-- ============================================================================
-- v2.5: TEXTURE_CATALOG — 导入素材注册表
-- 映射预设名 → 纹理路径/尺寸/切片/染色能力
-- ============================================================================
D.TEXTURE_CATALOG = {
    -- ═══ 简约面板（100x100, nine_slice corner=16, 不可tint） ═══
    ["panel_beige"]    = { path = "Textures/UI/panels/panel_beige.png",    w = 100, h = 100, mode = "nine_slice", slice = {16,16,16,16}, tintable = false, label = "简约面板-米色" },
    ["panel_blue"]     = { path = "Textures/UI/panels/panel_blue.png",     w = 100, h = 100, mode = "nine_slice", slice = {16,16,16,16}, tintable = false, label = "简约面板-蓝灰" },
    ["panel_brown"]    = { path = "Textures/UI/panels/panel_brown.png",    w = 100, h = 100, mode = "nine_slice", slice = {16,16,16,16}, tintable = false, label = "简约面板-棕色" },

    -- ═══ 大理石按钮（230x80, nine_slice corner=16, 不可tint） ═══
    ["marble_1"]       = { path = "Textures/UI/panels/marble_1.png",       w = 230, h = 80,  mode = "nine_slice", slice = {16,16,16,16}, tintable = false, label = "大理石-灰白" },
    ["marble_5"]       = { path = "Textures/UI/panels/marble_5.png",       w = 230, h = 80,  mode = "nine_slice", slice = {16,16,16,16}, tintable = false, label = "大理石-金棕" },
    ["marble_9"]       = { path = "Textures/UI/panels/marble_9.png",       w = 230, h = 80,  mode = "nine_slice", slice = {16,16,16,16}, tintable = false, label = "大理石-红棕" },

    -- ═══ HP条（nine_slice, 不可tint） ═══
    ["hp_bar_fill"]    = { path = "Textures/UI/panels/hp_bar_fill.png",    w = 64,  h = 21,  mode = "nine_slice", slice = {5,5,5,5},     tintable = false, label = "HP条-填充" },
    ["hp_bar_design"]  = { path = "Textures/UI/panels/hp_bar_design.png",  w = 76,  h = 25,  mode = "nine_slice", slice = {5,5,5,5},     tintable = false, label = "HP条-设计" },
    ["hp_bar_frame"]   = { path = "Textures/UI/panels/hp_bar_frame.png",   w = 128, h = 64,  mode = "nine_slice", slice = {16,16,16,16}, tintable = false, label = "HP条-外框" },

    -- ═══ 白色边框（可tint染色） ═══
    ["icon_frame_1"]   = { path = "Textures/UI/panels/icon_frame_1.png",   w = 96,  h = 96,  mode = "nine_slice", slice = {4,4,4,4},     tintable = true,  label = "图标边框-1" },
    ["icon_frame_5"]   = { path = "Textures/UI/panels/icon_frame_5.png",   w = 96,  h = 96,  mode = "nine_slice", slice = {4,4,4,4},     tintable = true,  label = "图标边框-5" },
    ["filled_panel_1"] = { path = "Textures/UI/panels/filled_panel_1.png", w = 96,  h = 96,  mode = "nine_slice", slice = {8,8,8,8},     tintable = true,  label = "实星面板-1" },
    ["clean_frame_1"]  = { path = "Textures/UI/panels/clean_frame_1.png",  w = 48,  h = 64,  mode = "nine_slice", slice = {8,8,8,8},     tintable = true,  label = "干净边框-1" },
    ["clean_frame_3"]  = { path = "Textures/UI/panels/clean_frame_3.png",  w = 64,  h = 64,  mode = "nine_slice", slice = {8,8,8,8},     tintable = true,  label = "干净边框-3" },

    -- ═══ 花纹边框（96x96, nine_slice, 可tint） ═══
    ["ornate_frame_1"] = { path = "Textures/UI/panels/ornate_frame_1.png", w = 96, h = 96, mode = "nine_slice", slice = {12,12,12,12}, tintable = true, label = "华丽卷纹边框" },
    ["diamond_frame_1"]= { path = "Textures/UI/panels/diamond_frame_1.png",w = 96, h = 96, mode = "nine_slice", slice = {12,12,12,12}, tintable = true, label = "钻石双线边框" },
    ["dot_frame_1"]    = { path = "Textures/UI/panels/dot_frame_1.png",    w = 96, h = 96, mode = "nine_slice", slice = {10,10,10,10}, tintable = true, label = "圆点几何边框" },
    ["weave_frame_1"]  = { path = "Textures/UI/panels/weave_frame_1.png",  w = 96, h = 96, mode = "nine_slice", slice = {12,12,12,12}, tintable = true, label = "编织结纹边框" },
    ["glow_frame_1"]   = { path = "Textures/UI/panels/glow_frame_1.png",   w = 96, h = 96, mode = "nine_slice", slice = {12,12,12,12}, tintable = true, label = "霓虹发光边框" },
    ["vine_frame_1"]   = { path = "Textures/UI/panels/vine_frame_1.png",   w = 96, h = 96, mode = "nine_slice", slice = {12,12,12,12}, tintable = true, label = "藤蔓自然边框" },

    -- ═══ v3.0: 新增边框素材（可tint染色） ═══
    ["double_line_frame"] = { path = "Textures/UI/panels/double_line_frame.png", w = 96, h = 96, mode = "nine_slice", slice = {12,12,12,12}, tintable = true, label = "双线边框" },
    ["music_note_frame"]  = { path = "Textures/UI/panels/music_note_frame.png",  w = 96, h = 96, mode = "nine_slice", slice = {14,14,14,14}, tintable = true, label = "音符装饰边框" },

    -- ═══ 标题按钮自定义图片（用户导入, stretch, tintable=true 支持编辑器染色） ═══
    ["btn_start"]      = { path = "image/开始比赛.png",   w = 205, h = 55,  mode = "stretch", slice = {0,0,0,0}, tintable = true, label = "标题-开始比赛" },
    ["btn_abandon"]    = { path = "image/弃赛.png",       w = 406, h = 170, mode = "stretch", slice = {0,0,0,0}, tintable = true, label = "标题-弃赛" },
    ["btn_continue"]   = { path = "image/继续比赛.png",   w = 406, h = 158, mode = "stretch", slice = {0,0,0,0}, tintable = true, label = "标题-继续比赛" },

    -- ═══ 技艺奖励卡面（按品阶分三档, stretch, tintable=true） ═══
    ["skill_card_beginner"] = { path = "image/技艺入门卡面.png", w = 1286, h = 2048, mode = "stretch", slice = {0,0,0,0}, tintable = true, label = "技艺卡面-入门" },
    ["skill_card_advanced"] = { path = "image/技艺进阶卡面.png", w = 1286, h = 2048, mode = "stretch", slice = {0,0,0,0}, tintable = true, label = "技艺卡面-进阶" },
    ["skill_card_expert"]   = { path = "image/技艺专精卡面.png", w = 1286, h = 2048, mode = "stretch", slice = {0,0,0,0}, tintable = true, label = "技艺卡面-专精" },

    -- ═══ 选卡区域背景 ═══
    ["selection_bg"] = { path = "image/选卡背景.png", w = 2048, h = 2048, mode = "stretch", slice = {0,0,0,0}, tintable = true, label = "选卡背景" },

    -- ═══ 设置面板背景（96x96 九宫格拉伸） ═══
    ["settings_bg"] = { path = "image/设置背景.png", w = 96, h = 96, mode = "nine_slice", slice = {6,6,6,6}, tintable = true, label = "设置背景" },

    -- ═══ 乐录/图鉴面板背景（100x100 九宫格拉伸，泛黄乐谱纸） ═══
    ["encyclopedia_bg"] = { path = "image/乐录背景.png", w = 100, h = 100, mode = "nine_slice", slice = {8,8,8,8}, tintable = true, label = "乐录背景" },
}

-- ============================================================================
-- v2.5: 新纹理预设（基于导入素材，合并到 PRESETS 表）
-- ============================================================================

-- 简约面板预设
D.PRESETS["TP-简约面板-米"] = {
    pipeline = "textured",
    width = 200, height = 80, cornerRadius = 0,
    shadowEnable = true, shadowOffsetY = 2, shadowSpread = 5, shadowAlpha = 50,
    tpCatalogKey = "panel_beige",
    tpTexAlpha = 255,
    tpOverlayEnable = false,
    tpBorderEnable = false,
}
D.PRESETS["TP-简约面板-蓝"] = {
    pipeline = "textured",
    width = 200, height = 80, cornerRadius = 0,
    shadowEnable = true, shadowOffsetY = 2, shadowSpread = 5, shadowAlpha = 50,
    tpCatalogKey = "panel_blue",
    tpTexAlpha = 255,
    tpOverlayEnable = false,
    tpBorderEnable = false,
}
D.PRESETS["TP-简约面板-棕"] = {
    pipeline = "textured",
    width = 200, height = 80, cornerRadius = 0,
    shadowEnable = true, shadowOffsetY = 2, shadowSpread = 5, shadowAlpha = 50,
    tpCatalogKey = "panel_brown",
    tpTexAlpha = 255,
    tpOverlayEnable = false,
    tpBorderEnable = false,
}

-- 大理石按钮预设
D.PRESETS["TP-大理石-灰白"] = {
    pipeline = "textured",
    width = 230, height = 48, cornerRadius = 0,
    shadowEnable = true, shadowOffsetY = 2, shadowSpread = 5, shadowAlpha = 60,
    tpCatalogKey = "marble_1",
    tpTexAlpha = 255,
    tpOverlayEnable = false,
    tpBorderEnable = false,
}
D.PRESETS["TP-大理石-金棕"] = {
    pipeline = "textured",
    width = 230, height = 48, cornerRadius = 0,
    shadowEnable = true, shadowOffsetY = 2, shadowSpread = 5, shadowAlpha = 60,
    tpCatalogKey = "marble_5",
    tpTexAlpha = 255,
    tpOverlayEnable = false,
    tpBorderEnable = false,
}
D.PRESETS["TP-大理石-红棕"] = {
    pipeline = "textured",
    width = 230, height = 48, cornerRadius = 0,
    shadowEnable = true, shadowOffsetY = 2, shadowSpread = 5, shadowAlpha = 60,
    tpCatalogKey = "marble_9",
    tpTexAlpha = 255,
    tpOverlayEnable = false,
    tpBorderEnable = false,
}

-- HP条预设
D.PRESETS["TP-HP条"] = {
    pipeline = "textured",
    width = 200, height = 24, cornerRadius = 0,
    shadowEnable = false,
    tpCatalogKey = "hp_bar_frame",
    tpTexAlpha = 255,
    tpOverlayEnable = false,
    tpBorderEnable = false,
}

-- 白色边框预设（可tint染色 — 默认紫色调）
D.PRESETS["TP-图标边框-紫"] = {
    pipeline = "textured",
    width = 96, height = 96, cornerRadius = 0,
    shadowEnable = false,
    tpCatalogKey = "icon_frame_1",
    tpTintColor = { 180, 120, 220, 255 },
    tpTexAlpha = 255,
    tpOverlayEnable = false,
    tpBorderEnable = false,
}
D.PRESETS["TP-实星面板-紫"] = {
    pipeline = "textured",
    width = 120, height = 120, cornerRadius = 0,
    shadowEnable = true, shadowOffsetY = 2, shadowSpread = 4, shadowAlpha = 40,
    tpCatalogKey = "filled_panel_1",
    tpTintColor = { 140, 90, 200, 255 },
    tpTexAlpha = 255,
    tpOverlayEnable = false,
    tpBorderEnable = false,
}
D.PRESETS["TP-干净边框-蓝"] = {
    pipeline = "textured",
    width = 160, height = 100, cornerRadius = 0,
    shadowEnable = false,
    tpCatalogKey = "clean_frame_1",
    tpTintColor = { 100, 140, 220, 255 },
    tpTexAlpha = 255,
    tpOverlayEnable = false,
    tpBorderEnable = false,
}

-- ═══════ v3.0: 通用按钮系列（基于已调好的标题/战斗按钮提炼） ═══════
-- 这些预设让新界面的按钮"开箱即用"，无需从零调参
D.PRESETS["按钮-标准紫"] = {
    width = 200, height = 48, cornerRadius = 12,
    hue = 278, saturation = 72, brightness = 42,
    shadowEnable = true, shadowOffsetY = 4, shadowSpread = 10, shadowAlpha = 80,
    gradTopOffset = 12, gradBotOffset = -12, gradAlpha = 255,
    centerDimEnable = true, centerDimSpread = 70, centerDimAlpha = 100,
    topHighEnable = true, topHighRatio = 15, topHighAlpha = 65,
    botGlowEnable = true, botGlowRatio = 10, botGlowAlpha = 45,
    innerGlowEnable = true, innerGlowSpread = 12, innerGlowAlpha = 80, innerGlowBright = 20,
    innerStrokeEnable = true, innerStrokeWidth = 2.5, innerStrokeBright = 10,
    outerStrokeEnable = true, outerStrokeWidth = 2.0, outerStrokeBright = -15,
    textureEnable = true, textureType = 1, textureAlpha = 25, textureScale = 1.5, textureTint = 2,
    toneVarEnable = true, toneVarStrength = 15,
}
D.PRESETS["按钮-蓝"] = {
    width = 200, height = 48, cornerRadius = 12,
    hue = 205, saturation = 75, brightness = 45,
    shadowEnable = true, shadowOffsetY = 4, shadowSpread = 10, shadowAlpha = 80,
    gradTopOffset = 12, gradBotOffset = -12, gradAlpha = 255,
    centerDimEnable = true, centerDimSpread = 70, centerDimAlpha = 100,
    topHighEnable = true, topHighRatio = 15, topHighAlpha = 65,
    botGlowEnable = true, botGlowRatio = 10, botGlowAlpha = 45,
    innerGlowEnable = true, innerGlowSpread = 12, innerGlowAlpha = 80, innerGlowBright = 20,
    innerStrokeEnable = true, innerStrokeWidth = 2.5, innerStrokeBright = 10,
    outerStrokeEnable = true, outerStrokeWidth = 2.0, outerStrokeBright = -15,
    textureEnable = true, textureType = 1, textureAlpha = 25, textureScale = 1.5, textureTint = 2,
    toneVarEnable = true, toneVarStrength = 15,
}
D.PRESETS["按钮-金"] = {
    width = 200, height = 48, cornerRadius = 12,
    hue = 52, saturation = 70, brightness = 48,
    shadowEnable = true, shadowOffsetY = 4, shadowSpread = 10, shadowAlpha = 80,
    gradTopOffset = 14, gradBotOffset = -10, gradAlpha = 255,
    centerDimEnable = true, centerDimSpread = 70, centerDimAlpha = 90,
    topHighEnable = true, topHighRatio = 15, topHighAlpha = 70,
    botGlowEnable = true, botGlowRatio = 10, botGlowAlpha = 40,
    innerGlowEnable = true, innerGlowSpread = 12, innerGlowAlpha = 72, innerGlowBright = 5,
    innerStrokeEnable = true, innerStrokeWidth = 2.5, innerStrokeBright = 15,
    outerStrokeEnable = true, outerStrokeWidth = 2.0, outerStrokeBright = -15,
    textureEnable = true, textureType = 1, textureAlpha = 20, textureScale = 1.5, textureTint = 2,
    toneVarEnable = true, toneVarStrength = 12,
}
D.PRESETS["按钮-红(危险)"] = {
    width = 200, height = 48, cornerRadius = 12,
    hue = 350, saturation = 72, brightness = 40,
    shadowEnable = true, shadowOffsetY = 4, shadowSpread = 10, shadowAlpha = 80,
    gradTopOffset = 12, gradBotOffset = -14, gradAlpha = 255,
    centerDimEnable = true, centerDimSpread = 70, centerDimAlpha = 100,
    topHighEnable = true, topHighRatio = 12, topHighAlpha = 60,
    botGlowEnable = true, botGlowRatio = 10, botGlowAlpha = 50,
    innerGlowEnable = true, innerGlowSpread = 12, innerGlowAlpha = 80, innerGlowBright = 15,
    innerStrokeEnable = true, innerStrokeWidth = 2.5, innerStrokeBright = 48,
    outerStrokeEnable = true, outerStrokeWidth = 2.0, outerStrokeBright = -15,
    textureEnable = true, textureType = 1, textureAlpha = 25, textureScale = 1.5, textureTint = 2,
    toneVarEnable = true, toneVarStrength = 15,
}
D.PRESETS["按钮-白(亮色)"] = {
    width = 200, height = 48, cornerRadius = 12,
    hue = 360, saturation = 8, brightness = 80,
    shadowEnable = true, shadowOffsetY = 3, shadowSpread = 6, shadowAlpha = 40,
    gradTopOffset = 8, gradBotOffset = -6, gradAlpha = 255,
    centerDimEnable = true, centerDimSpread = 60, centerDimAlpha = 50,
    topHighEnable = true, topHighRatio = 15, topHighAlpha = 40,
    botGlowEnable = false,
    innerGlowEnable = true, innerGlowSpread = 8, innerGlowAlpha = 40, innerGlowBright = 10,
    innerStrokeEnable = true, innerStrokeWidth = 2, innerStrokeBright = -30,
    outerStrokeEnable = true, outerStrokeWidth = 1.5, outerStrokeBright = -20,
    textureEnable = true, textureType = 2, textureAlpha = 12, textureScale = 1.0, textureTint = 0,
    toneVarEnable = false,
}

-- ═══════ v3.0: 信息面板/卡片系列 ═══════
D.PRESETS["面板-深紫"] = {
    width = 300, height = 200, cornerRadius = 16,
    hue = 278, saturation = 55, brightness = 25,
    shadowEnable = true, shadowOffsetY = 5, shadowSpread = 14, shadowAlpha = 100,
    gradTopOffset = 8, gradBotOffset = -8, gradAlpha = 255,
    centerDimEnable = true, centerDimSpread = 80, centerDimAlpha = 80,
    topHighEnable = true, topHighRatio = 10, topHighAlpha = 45,
    botGlowEnable = false,
    innerGlowEnable = true, innerGlowSpread = 15, innerGlowAlpha = 60, innerGlowBright = 20,
    innerStrokeEnable = true, innerStrokeWidth = 2, innerStrokeBright = 15,
    outerStrokeEnable = true, outerStrokeWidth = 2.0, outerStrokeBright = -20,
    textureEnable = true, textureType = 9, textureAlpha = 20, textureScale = 1.5, textureTint = 2,
    toneVarEnable = true, toneVarStrength = 10,
}
D.PRESETS["面板-暗蓝"] = {
    width = 300, height = 200, cornerRadius = 16,
    hue = 220, saturation = 60, brightness = 22,
    shadowEnable = true, shadowOffsetY = 5, shadowSpread = 14, shadowAlpha = 100,
    gradTopOffset = 8, gradBotOffset = -8, gradAlpha = 255,
    centerDimEnable = true, centerDimSpread = 80, centerDimAlpha = 80,
    topHighEnable = true, topHighRatio = 10, topHighAlpha = 45,
    botGlowEnable = false,
    innerGlowEnable = true, innerGlowSpread = 15, innerGlowAlpha = 60, innerGlowBright = 20,
    innerStrokeEnable = true, innerStrokeWidth = 2, innerStrokeBright = 15,
    outerStrokeEnable = true, outerStrokeWidth = 2.0, outerStrokeBright = -20,
    textureEnable = true, textureType = 1, textureAlpha = 18, textureScale = 1.5, textureTint = 2,
    toneVarEnable = true, toneVarStrength = 10,
}
D.PRESETS["面板-极暗(弹窗底)"] = {
    width = 400, height = 300, cornerRadius = 20,
    hue = 270, saturation = 40, brightness = 15,
    shadowEnable = true, shadowOffsetY = 6, shadowSpread = 20, shadowAlpha = 140,
    gradTopOffset = 5, gradBotOffset = -5, gradAlpha = 255,
    centerDimEnable = true, centerDimSpread = 100, centerDimAlpha = 60,
    topHighEnable = true, topHighRatio = 8, topHighAlpha = 35,
    botGlowEnable = false,
    innerGlowEnable = true, innerGlowSpread = 18, innerGlowAlpha = 50, innerGlowBright = 25,
    innerStrokeEnable = true, innerStrokeWidth = 2, innerStrokeBright = 20,
    outerStrokeEnable = true, outerStrokeWidth = 2.5, outerStrokeBright = -25,
    textureEnable = true, textureType = 1, textureAlpha = 15, textureScale = 2.0, textureTint = 2,
    toneVarEnable = true, toneVarStrength = 8,
}

-- ═══════ v3.0: 导航栏/状态栏系列 ═══════
D.PRESETS["栏-顶部导航"] = {
    width = 400, height = 44, cornerRadius = 0,
    hue = 275, saturation = 60, brightness = 20,
    shadowEnable = true, shadowOffsetY = 3, shadowSpread = 8, shadowAlpha = 80,
    gradTopOffset = 5, gradBotOffset = -8, gradAlpha = 255,
    centerDimEnable = false,
    topHighEnable = true, topHighRatio = 20, topHighAlpha = 30,
    botGlowEnable = true, botGlowRatio = 15, botGlowAlpha = 35,
    innerGlowEnable = false,
    innerStrokeEnable = false,
    outerStrokeEnable = false,
    textureEnable = true, textureType = 1, textureAlpha = 20, textureScale = 1.0, textureTint = 2,
    toneVarEnable = true, toneVarStrength = 10,
}
D.PRESETS["栏-底部工具"] = {
    width = 400, height = 52, cornerRadius = 0,
    hue = 270, saturation = 50, brightness = 18,
    shadowEnable = true, shadowOffsetY = -3, shadowSpread = 8, shadowAlpha = 60,
    gradTopOffset = 8, gradBotOffset = -5, gradAlpha = 255,
    centerDimEnable = false,
    topHighEnable = true, topHighRatio = 10, topHighAlpha = 25,
    botGlowEnable = false,
    innerGlowEnable = false,
    innerStrokeEnable = false,
    outerStrokeEnable = false,
    textureEnable = true, textureType = 1, textureAlpha = 15, textureScale = 1.0, textureTint = 2,
    toneVarEnable = true, toneVarStrength = 8,
}

-- ═══════ v3.0: 凹陷/输入区域系列 ═══════
D.PRESETS["凹陷-输入框"] = {
    width = 220, height = 36, cornerRadius = 8,
    hue = 260, saturation = 35, brightness = 18,
    shadowEnable = false,
    gradTopOffset = -5, gradBotOffset = 5, gradAlpha = 255,  -- 反向渐变=凹陷感
    centerDimEnable = true, centerDimSpread = 40, centerDimAlpha = 130,
    topHighEnable = false,
    botGlowEnable = false,
    innerGlowEnable = false,
    innerStrokeEnable = true, innerStrokeWidth = 2, innerStrokeBright = -40,
    outerStrokeEnable = true, outerStrokeWidth = 1.5, outerStrokeBright = 10,
    textureEnable = true, textureType = 3, textureAlpha = 28, textureScale = 0.75, textureTint = 2,
    toneVarEnable = true, toneVarStrength = 20,
}
D.PRESETS["凹陷-列表行(斑马暗)"] = {
    width = 300, height = 40, cornerRadius = 6,
    hue = 268, saturation = 30, brightness = 16,
    shadowEnable = false,
    gradTopOffset = 3, gradBotOffset = -3, gradAlpha = 255,
    centerDimEnable = true, centerDimSpread = 50, centerDimAlpha = 80,
    topHighEnable = false,
    botGlowEnable = false,
    innerGlowEnable = false,
    innerStrokeEnable = true, innerStrokeWidth = 1.5, innerStrokeBright = -20,
    outerStrokeEnable = false,
    textureEnable = false,
    toneVarEnable = true, toneVarStrength = 8,
}
D.PRESETS["凹陷-列表行(斑马亮)"] = {
    width = 300, height = 40, cornerRadius = 6,
    hue = 268, saturation = 28, brightness = 22,
    shadowEnable = false,
    gradTopOffset = 3, gradBotOffset = -3, gradAlpha = 255,
    centerDimEnable = true, centerDimSpread = 50, centerDimAlpha = 60,
    topHighEnable = false,
    botGlowEnable = false,
    innerGlowEnable = false,
    innerStrokeEnable = true, innerStrokeWidth = 1.5, innerStrokeBright = -15,
    outerStrokeEnable = false,
    textureEnable = false,
    toneVarEnable = true, toneVarStrength = 8,
}

-- ═══════ v3.0: 徽章/标签系列 ═══════
D.PRESETS["标签-紫(小圆)"] = {
    width = 80, height = 28, cornerRadius = 14,
    hue = 278, saturation = 75, brightness = 50,
    shadowEnable = true, shadowOffsetY = 2, shadowSpread = 4, shadowAlpha = 60,
    gradTopOffset = 15, gradBotOffset = -10, gradAlpha = 255,
    centerDimEnable = false,
    topHighEnable = true, topHighRatio = 20, topHighAlpha = 80,
    botGlowEnable = false,
    innerGlowEnable = false,
    innerStrokeEnable = false,
    outerStrokeEnable = true, outerStrokeWidth = 1.5, outerStrokeBright = -10,
    textureEnable = false,
    toneVarEnable = false,
}
D.PRESETS["标签-金(稀有)"] = {
    width = 80, height = 28, cornerRadius = 14,
    hue = 45, saturation = 80, brightness = 55,
    shadowEnable = true, shadowOffsetY = 2, shadowSpread = 4, shadowAlpha = 60,
    gradTopOffset = 15, gradBotOffset = -10, gradAlpha = 255,
    centerDimEnable = false,
    topHighEnable = true, topHighRatio = 20, topHighAlpha = 90,
    botGlowEnable = false,
    innerGlowEnable = false,
    innerStrokeEnable = false,
    outerStrokeEnable = true, outerStrokeWidth = 1.5, outerStrokeBright = -10,
    textureEnable = false,
    toneVarEnable = false,
}

-- ═══════ v3.0: 带音符边框装饰面板 ═══════
D.PRESETS["TP-音符装饰面板"] = {
    pipeline = "textured",
    width = 200, height = 120, cornerRadius = 0,
    shadowEnable = true, shadowOffsetY = 3, shadowSpread = 8, shadowAlpha = 70,
    tpCatalogKey = "panel_beige",
    tpTexAlpha = 255,
    tpOverlayEnable = true, tpOverlayHue = 278, tpOverlaySat = 45, tpOverlayBright = 25, tpOverlayAlpha = 130,
    tpBorderEnable = false,
    tpBorderTexEnable = true, tpBorderTexType = 12, tpBorderTexAlpha = 220,
    tpBorderTexScale = 100, tpBorderTexOffset = 0,
    tpBorderTexTintEnable = true, tpBorderTexTintHue = 278, tpBorderTexTintSat = 60, tpBorderTexTintBright = 55,
}
D.PRESETS["TP-双线边框面板"] = {
    pipeline = "textured",
    width = 200, height = 120, cornerRadius = 0,
    shadowEnable = true, shadowOffsetY = 3, shadowSpread = 8, shadowAlpha = 70,
    tpCatalogKey = "panel_blue",
    tpTexAlpha = 255,
    tpOverlayEnable = true, tpOverlayHue = 270, tpOverlaySat = 50, tpOverlayBright = 30, tpOverlayAlpha = 100,
    tpBorderEnable = false,
    tpBorderTexEnable = true, tpBorderTexType = 11, tpBorderTexAlpha = 240,
    tpBorderTexScale = 100, tpBorderTexOffset = 0,
    tpBorderTexTintEnable = true, tpBorderTexTintHue = 50, tpBorderTexTintSat = 65, tpBorderTexTintBright = 60,
}

-- v2.6: 纹理边框 demo 预设
D.PRESETS["TP-紫金纹理边框"] = {
    pipeline = "textured",
    width = 200, height = 100, cornerRadius = 0,
    shadowEnable = true, shadowOffsetY = 3, shadowSpread = 6, shadowAlpha = 60,
    tpCatalogKey = "panel_beige",
    tpTexAlpha = 255,
    tpOverlayEnable = true, tpOverlayHue = 270, tpOverlaySat = 40, tpOverlayBright = 25, tpOverlayAlpha = 120,
    tpBorderEnable = false,
    tpBorderTexEnable = true, tpBorderTexType = 3, tpBorderTexAlpha = 230,
    tpBorderTexTintEnable = true, tpBorderTexTintHue = 45, tpBorderTexTintSat = 70, tpBorderTexTintBright = 65,
}

-- ============================================================================
-- v3.0: 智能预设匹配系统
-- 根据 UI 元素的语义类型自动选择最佳预设，让新界面"开箱即用"
-- ============================================================================

-- 语义类型 → 预设映射表
-- AI 创建新 UI 时，根据元素用途自动匹配预设
D.SMART_PRESETS = {
    -- ─── 按钮类 ───
    button              = "按钮-标准紫",      -- 通用按钮
    button_primary      = "按钮-标准紫",      -- 主操作按钮
    button_secondary    = "按钮-蓝",          -- 次要操作按钮
    button_confirm      = "按钮-金",          -- 确认/购买
    button_danger       = "按钮-红(危险)",    -- 删除/取消/退出
    button_light        = "按钮-白(亮色)",    -- 亮色辅助按钮

    -- ─── 面板/容器类 ───
    panel               = "面板-深紫",        -- 通用信息面板
    panel_info          = "面板-深紫",        -- 信息展示面板
    panel_dark          = "面板-暗蓝",        -- 暗色面板
    panel_modal         = "面板-极暗(弹窗底)",-- 弹窗/模态底面板
    panel_card          = "卡面框-品质紫",    -- 卡片/物品展示

    -- ─── 对话框类 ───
    dialog              = "紫对话框",         -- 通用对话框
    dialog_warning      = "橙对话框(警告)",   -- 警告对话框
    dialog_info         = "蓝对话框",         -- 信息对话框

    -- ─── 导航/栏类 ───
    navbar              = "栏-顶部导航",      -- 顶部导航栏
    toolbar             = "栏-底部工具",      -- 底部工具栏
    statusbar           = "栏-顶部导航",      -- 状态栏（复用导航栏）

    -- ─── 输入/凹陷类 ───
    input               = "凹陷-输入框",      -- 文本输入框
    textbox             = "TextBox亮",        -- 文本区域
    textbox_dark        = "TextBox暗",        -- 暗色文本区域
    list_row_odd        = "凹陷-列表行(斑马暗)", -- 列表奇数行
    list_row_even       = "凹陷-列表行(斑马亮)", -- 列表偶数行

    -- ─── 标签/徽章类 ───
    badge               = "标签-紫(小圆)",    -- 通用标签
    badge_rare          = "标签-金(稀有)",    -- 稀有/高级标签

    -- ─── 纹理面板类 ───
    textured_panel      = "TP-紫叠色九宫格",  -- 纹理面板
    textured_ornate     = "TP-紫金纹理边框",  -- 华丽装饰面板
    textured_music      = "TP-音符装饰面板",  -- 音乐主题面板

    -- ─── 按钮变体 ───
    button_disabled     = "按钮-白(亮色)",    -- 禁用态按钮（降饱和度）
    button_small        = "按钮-标准紫",      -- 小尺寸按钮
    button_gold         = "按钮-金",          -- 金色按钮（同confirm）
    button_option       = "按钮-蓝",          -- 选项/选择按钮

    -- ─── 面板变体 ───
    panel_header        = "栏-顶部导航",      -- 区域标题栏
    panel_section       = "面板-暗蓝",        -- 分区容器
    panel_overlay       = "面板-极暗(弹窗底)",-- 全屏遮罩底板
    panel_tooltip       = "面板-深紫",        -- 工具提示/气泡

    -- ─── 卡片类 ───
    card                = "卡面框-品质紫",    -- 通用卡片
    card_skill          = "卡面框-品质紫",    -- 技能卡
    card_item           = "卡面框-品质紫",    -- 物品卡
    card_reward         = "卡面框-品质紫",    -- 奖励卡

    -- ─── 进度/指示类 ───
    progress_track      = "凹陷-输入框",      -- 进度条背景槽
    hp_bar              = "TP-HP条",          -- HP/血条
    icon_frame          = "TP-图标边框-紫",   -- 图标外框

    -- ─── 纹理面板变体 ───
    textured_clean      = "TP-干净边框-蓝",   -- 干净蓝边框面板
    textured_marble     = "TP-大理石-灰白",   -- 大理石底纹面板
    textured_star       = "TP-实星面板-紫",   -- 星星装饰面板
    textured_simple     = "TP-简约面板-米",   -- 米色简约面板

    -- ─── 对话/教学类 ───
    dialog_choice       = "按钮-蓝",          -- 对话选项按钮
    dialog_npc          = "紫对话框",         -- NPC对话气泡
    tutorial_bubble     = "紫对话框",         -- 教学提示气泡

    -- ─── 织物/背景类 ───
    fabric              = "毛毯-紫",          -- 织物质感背景
    fabric_blue         = "毛毯-蓝",          -- 蓝色织物背景

    -- ─── 特殊用途 ───
    tab_active          = "按钮-标准紫",      -- 激活态标签页
    tab_inactive        = "凹陷-输入框",      -- 未激活标签页
    separator           = "凹陷-列表行(斑马暗)", -- 分隔线/分割区
    list_item           = "面板-暗蓝",        -- 通用列表项
}

--- 根据语义类型获取预设参数
--- @param semanticType string 语义类型（如 "button", "panel_modal" 等）
--- @return table|nil preset 预设参数表，未找到返回 nil
function D.getSmartPreset(semanticType)
    local presetName = D.SMART_PRESETS[semanticType]
    if not presetName then return nil end
    return D.PRESETS[presetName]
end

--- 根据语义类型获取完整的参数表（DEFAULT_PARAMS + 预设覆盖）
--- @param semanticType string 语义类型
--- @return table params 可直接用于 DrawingMachine 渲染的完整参数
function D.getSmartParams(semanticType)
    local params = {}
    -- 先复制默认参数
    for k, v in pairs(D.DEFAULT_PARAMS) do
        params[k] = v
    end
    -- 如有匹配预设则覆盖
    local preset = D.getSmartPreset(semanticType)
    if preset then
        for k, v in pairs(preset) do
            params[k] = v
        end
    end
    return params
end

--- 获取所有可用的语义类型列表（供编辑器下拉选择）
--- @return table list { {type, presetName, label}, ... }
function D.listSmartPresets()
    local list = {}
    for sType, pName in pairs(D.SMART_PRESETS) do
        list[#list + 1] = { type = sType, presetName = pName }
    end
    table.sort(list, function(a, b) return a.type < b.type end)
    return list
end

-- ============================================================================
-- v3.2: 配色方案系统（COLOR_PALETTES）
-- 从 frontend-design SKILL + 联网搜索的配色理论提炼
-- 每套配色含5个角色色：bg/surface/text/accent/border
-- 用法: D.COLOR_PALETTES.cyberpunk → 赛博朋克配色
--       D.applyPalette("button", "cyberpunk") → 用赛博朋克色的按钮
-- ============================================================================

--- 配色方案定义（HSB格式: {hue, saturation, brightness}）
--- 角色色系统 (Role-based color, 源自 remotion V1-V4 规则):
---   bg      = 主背景色（最深层面板）
---   surface = 表面色（卡片/面板/弹窗）— 比 bg 亮一档
---   text    = 主文字色（高对比度）
---   muted   = 次要文字色 / 辅助信息
---   accent  = 强调色（按钮/高亮/交互态）
---   border  = 边框/分割线色
---   danger  = 警告/危险色
D.COLOR_PALETTES = {
    -- ─── 默认紫夜（当前游戏主题色） ───
    purple_night = {
        label = "紫夜",
        desc  = "节拍前夜默认主题，深紫色系",
        bg      = { 270, 40, 12 },  -- 极深紫底
        surface = { 275, 45, 22 },  -- 面板紫
        text    = { 0,   0,  95 },  -- 近白文字
        muted   = { 270, 15, 55 },  -- 淡紫灰辅助
        accent  = { 278, 72, 55 },  -- 亮紫强调
        border  = { 268, 30, 30 },  -- 暗紫边框
        danger  = { 350, 72, 50 },  -- 红色警告
    },

    -- ─── 赛博朋克（源自 frontend-design: dominant + sharp accents） ───
    cyberpunk = {
        label = "赛博朋克",
        desc  = "霓虹青+品红在深色底上，适合科幻/电子风",
        bg      = { 240, 30,  8 },  -- 极深蓝黑（避免纯黑 #000）
        surface = { 235, 35, 16 },  -- 深蓝灰面板
        text    = { 180, 10, 92 },  -- 淡青白文字
        muted   = { 220, 15, 50 },  -- 蓝灰辅助
        accent  = { 180, 85, 65 },  -- 霓虹青
        border  = { 300, 60, 45 },  -- 品红边框
        danger  = { 0,   80, 55 },  -- 红色
    },

    -- ─── 暖金奢华（源自 web search: desaturated golds + dark bg） ───
    warm_gold = {
        label = "暖金奢华",
        desc  = "深棕底+暖金色调，适合RPG/奇幻/成就系统",
        bg      = { 30,  35, 10 },  -- 极深棕
        surface = { 35,  30, 20 },  -- 暗金棕面板
        text    = { 45,  15, 90 },  -- 暖白文字
        muted   = { 35,  20, 50 },  -- 棕灰辅助
        accent  = { 45,  75, 60 },  -- 金色强调
        border  = { 40,  40, 35 },  -- 暗金边框
        danger  = { 10,  75, 50 },  -- 橙红
    },

    -- ─── 森林暗夜（源自 web search: tinted grays + nature hues） ───
    forest = {
        label = "森林暗夜",
        desc  = "深绿底+翡翠强调，适合自然/生存/农场",
        bg      = { 150, 30, 10 },  -- 极深绿
        surface = { 145, 25, 20 },  -- 暗绿面板
        text    = { 120, 8,  90 },  -- 淡绿白文字
        muted   = { 140, 15, 50 },  -- 绿灰辅助
        accent  = { 140, 70, 55 },  -- 翡翠绿
        border  = { 148, 30, 28 },  -- 暗绿边框
        danger  = { 25,  75, 55 },  -- 琥珀橙
    },

    -- ─── 极地冰蓝（源自 remotion V1: role-based + 3-tier text） ───
    arctic = {
        label = "极地冰蓝",
        desc  = "冷蓝底+冰蓝高亮，适合冬季/科技/策略",
        bg      = { 210, 25, 10 },  -- 极深蓝
        surface = { 215, 30, 20 },  -- 暗蓝面板
        text    = { 200, 5,  92 },  -- 冰白文字
        muted   = { 210, 12, 52 },  -- 蓝灰辅助
        accent  = { 195, 75, 62 },  -- 冰蓝强调
        border  = { 212, 28, 30 },  -- 暗蓝边框
        danger  = { 355, 70, 55 },  -- 冰红
    },

    -- ─── 烈焰赤红（高饱和暖色系） ───
    inferno = {
        label = "烈焰赤红",
        desc  = "深红底+橙焰强调，适合动作/格斗/火系主题",
        bg      = { 5,   35, 10 },  -- 极深红
        surface = { 8,   30, 18 },  -- 暗红面板
        text    = { 30,  10, 92 },  -- 暖白文字
        muted   = { 10,  18, 50 },  -- 红灰辅助
        accent  = { 25,  85, 60 },  -- 橙焰强调
        border  = { 0,   35, 28 },  -- 暗红边框
        danger  = { 50,  80, 55 },  -- 金黄警告（红底用黄告警）
    },
}

--- 根据配色方案和角色获取 HSB 参数
--- @param paletteName string 配色方案名（如 "cyberpunk"）
--- @param role string 角色名（"bg"/"surface"/"accent"/"text"/"muted"/"border"/"danger"）
--- @return number|nil hue, number|nil sat, number|nil bright
function D.getPaletteColor(paletteName, role)
    local palette = D.COLOR_PALETTES[paletteName]
    if not palette then return nil end
    local c = palette[role]
    if not c then return nil end
    return c[1], c[2], c[3]
end

--- 用指定配色方案生成完整参数
--- 自动映射: bg → 面板底色, surface → 卡片/弹窗, accent → 按钮
--- @param semanticType string 语义类型
--- @param paletteName string 配色方案名
--- @param techniqueName string|nil 可选技法
--- @param overrides table|nil 可选覆盖
--- @return table params
function D.applyPalette(semanticType, paletteName, techniqueName, overrides)
    local palette = D.COLOR_PALETTES[paletteName]
    if not palette then
        print("[DrawingMachineData] WARNING: palette '" .. tostring(paletteName) .. "' not found")
        return D.styled(semanticType, techniqueName, overrides)
    end

    -- 根据语义类型自动选择配色角色
    local colorRole = "surface"  -- 默认用 surface 色
    local sType = semanticType or ""
    if sType:find("button") or sType:find("badge") or sType:find("tab_active") then
        colorRole = "accent"
    elseif sType:find("panel_modal") or sType:find("panel_overlay") or sType:find("panel_dark") then
        colorRole = "bg"
    elseif sType:find("danger") or sType:find("warning") then
        colorRole = "danger"
    elseif sType:find("input") or sType:find("progress_track") or sType:find("inset") or sType:find("list_row") then
        colorRole = "bg"
    elseif sType:find("border") or sType:find("separator") then
        colorRole = "border"
    end

    local c = palette[colorRole]
    local colorOverrides = { hue = c[1], saturation = c[2], brightness = c[3] }

    -- 合并用户 overrides
    if overrides then
        for k, v in pairs(overrides) do
            colorOverrides[k] = v
        end
    end

    return D.styled(semanticType, techniqueName, colorOverrides)
end

--- 列出所有配色方案（供编辑器/调试）
--- @return table list { {name, label, desc}, ... }
function D.listPalettes()
    local list = {}
    for name, pal in pairs(D.COLOR_PALETTES) do
        list[#list + 1] = { name = name, label = pal.label, desc = pal.desc }
    end
    table.sort(list, function(a, b) return a.name < b.name end)
    return list
end

-- ============================================================================
-- v3.2: 设计规则表（DESIGN_RULES）
-- 源自 frontend-design SKILL 的 "Anti-AI-Slop" 检查清单
-- 每种元素类型的最小活跃层数要求，防止生成"千篇一律"的平面 UI
-- ============================================================================

D.DESIGN_RULES = {
    --- 最小活跃层数要求（L0-L9 中至少开启多少层）
    --- 源自 frontend-design SKILL: "每个元素至少3-5个活跃层"
    minActiveLayers = {
        button          = 5,  -- 按钮：shadow + grad + topHigh + innerStroke + texture
        panel           = 4,  -- 面板：shadow + grad + innerGlow + innerStroke
        dialog          = 5,  -- 对话框：shadow + grad + centerDim + innerGlow + texture
        navbar          = 3,  -- 导航栏：shadow + grad + topHigh（简约但不能太平）
        input           = 3,  -- 输入框：grad + centerDim + innerStroke
        badge           = 3,  -- 徽章：shadow + grad + topHigh
        card            = 4,  -- 卡片：shadow + grad + innerGlow + outerStroke
        toast           = 4,  -- 提示：shadow + grad + innerStroke + texture
        tooltip         = 3,  -- 工具提示：shadow + grad + innerStroke
    },

    --- 8pt 网格系统常量（源自 web search: 8-point grid system）
    --- 所有间距/内边距应为 8 的倍数
    gridUnit = 8,
    spacing = {
        xs = 4,   -- 极小（半个网格，仅用于紧凑场景）
        sm = 8,   -- 小
        md = 16,  -- 中
        lg = 24,  -- 大
        xl = 32,  -- 极大
        xxl = 48, -- 超大（区域间距）
    },

    --- 圆角尺度表（源自 frontend-design SKILL）
    cornerScale = {
        none   = 0,   -- 无圆角（哥特/科幻/硬朗）
        subtle = 4,   -- 微圆角
        small  = 8,   -- 小圆角（输入框/标签）
        medium = 12,  -- 中圆角（按钮/面板，DEFAULT）
        large  = 16,  -- 大圆角（卡片/弹窗）
        pill   = 999, -- 胶囊形（徽章/小按钮）
    },

    --- 文字对比度层级（源自 remotion V1: 3-tier text hierarchy）
    textAlpha = {
        primary   = 230,  -- 主标题/关键文字 (约 90% 不透明)
        secondary = 180,  -- 副标题/正文 (约 70%)
        tertiary  = 130,  -- 辅助说明/提示 (约 50%)
        disabled  = 80,   -- 禁用态文字 (约 30%)
        hint      = 50,   -- 极弱提示 (约 20%)
    },

    --- 动画时长标准（源自 web search: micro-interaction 200-500ms）
    animDuration = {
        instant = 0.08,  -- 即时反馈（hover态变化）
        fast    = 0.15,  -- 快速（按钮按下/释放）
        normal  = 0.25,  -- 正常（面板展开/收起）
        slow    = 0.40,  -- 慢速（弹窗出入）
        lazy    = 0.60,  -- 惰性（全屏过渡）
    },
}

--- 检查参数表是否满足指定类型的最小层数要求
--- @param params table 参数表
--- @param elementType string 元素类型（如 "button", "panel"）
--- @return boolean pass, number activeLayers, number minRequired
function D.checkLayerQuality(params, elementType)
    local minReq = D.DESIGN_RULES.minActiveLayers[elementType] or 3
    local active = 0
    if params.shadowEnable   then active = active + 1 end
    -- L1 渐变始终存在，但显著渐变才算
    if math.abs(params.gradTopOffset or 0) >= 5 or math.abs(params.gradBotOffset or 0) >= 5 then
        active = active + 1
    end
    if params.centerDimEnable then active = active + 1 end
    if params.topHighEnable   then active = active + 1 end
    if params.botGlowEnable   then active = active + 1 end
    if params.innerGlowEnable then active = active + 1 end
    if params.innerStrokeEnable then active = active + 1 end
    if params.outerStrokeEnable then active = active + 1 end
    if params.textureEnable   then active = active + 1 end
    if params.toneVarEnable   then active = active + 1 end
    return active >= minReq, active, minReq
end

-- ============================================================================
-- v3.2: 技法叠加系统（TECHNIQUES）— 扩展版
-- v3.1 的 8 种基础技法 + v3.2 新增 6 种高级技法
-- 从 Skills 学习 + 联网搜索的 UI 美化技巧提炼而来
-- 用法: D.applyTechnique(params, "glass") → 在现有参数上叠加玻璃拟态效果
-- ============================================================================

--- 技法定义：每个技法是一组参数覆盖 + 说明
--- 技法不改变 hue/saturation（保留基础预设的颜色），只改光影/质感层
D.TECHNIQUES = {
    -- ─── 玻璃拟态：半透明 + 亮内描边 + 细噪点纹理 ───
    glass = {
        label = "玻璃拟态",
        desc  = "半透明磨砂玻璃效果，适合弹窗/覆盖层/工具提示",
        params = {
            gradAlpha        = 180,   -- 半透明（不是255不透明）
            innerStrokeEnable = true,
            innerStrokeWidth  = 1.5,
            innerStrokeBright = 25,   -- 亮边模拟光折射
            innerGlowEnable  = true,
            innerGlowSpread  = 18,
            innerGlowAlpha   = 45,
            innerGlowBright  = 20,
            textureEnable    = true,
            textureType      = 2,     -- 细颗粒=磨砂感
            textureAlpha     = 15,
            textureScale     = 1.0,
            textureTint      = 0,     -- 原色纹理不染色
            outerStrokeEnable = false, -- 玻璃不要粗外描边
        },
    },

    -- ─── 霓虹/发光：高亮内描边 + 大范围内发光 + 彩色阴影 + 四角辉光 ───
    neon = {
        label = "霓虹发光",
        desc  = "霓虹灯管效果，适合科幻/赛博朋克/强调元素",
        params = {
            innerStrokeEnable = true,
            innerStrokeWidth  = 2,
            innerStrokeBright = 35,   -- 很亮的内边=灯管
            innerGlowEnable  = true,
            innerGlowSpread  = 20,
            innerGlowAlpha   = 100,
            innerGlowBright  = 25,    -- 向外扩散的光晕
            shadowEnable     = true,
            shadowSpread     = 18,    -- 大范围柔和阴影=光照投影
            shadowAlpha      = 60,
            outerStrokeEnable = false,
            textureEnable    = false, -- 霓虹不要纹理
            toneVarEnable    = false,
            -- v4.0: 利用 L11 四角辉光增强霓虹扩散感
            cornerGlowEnable = true,
            cornerGlowAlpha  = 30,
            cornerGlowRadius = 50,
        },
    },

    -- ─── 浮雕/凸起：顶部高光 + 底部暗边 + 内描边亮 ───
    emboss = {
        label = "浮雕凸起",
        desc  = "元素凸起于背景的3D浮雕效果，适合重要按钮/标题栏",
        params = {
            topHighEnable    = true,
            topHighRatio     = 18,
            topHighAlpha     = 80,    -- 强顶部高光
            botGlowEnable    = false,
            innerStrokeEnable = true,
            innerStrokeWidth  = 2,
            innerStrokeBright = 15,   -- 亮色内描边
            outerStrokeEnable = true,
            outerStrokeWidth  = 2,
            outerStrokeBright = -25,  -- 暗色外描边=底部阴影
            shadowEnable     = true,
            shadowOffsetY    = 5,
            shadowSpread     = 12,
            shadowAlpha      = 100,   -- 强阴影强化浮起感
        },
    },

    -- ─── 凹陷/内嵌：反向渐变 + 暗内描边 + 强中心暗区 ───
    inset = {
        label = "凹陷内嵌",
        desc  = "元素凹入背景效果，适合输入框/进度条背景槽/分隔区域",
        params = {
            gradTopOffset    = -5,    -- 反向渐变：上暗下亮
            gradBotOffset    = 5,
            centerDimEnable  = true,
            centerDimSpread  = 50,
            centerDimAlpha   = 140,   -- 强暗区
            topHighEnable    = false,
            botGlowEnable    = true,
            botGlowRatio     = 12,
            botGlowAlpha     = 55,    -- 凹槽底部反光
            innerStrokeEnable = true,
            innerStrokeWidth  = 2,
            innerStrokeBright = -30,  -- 暗内描边=凹陷边缘
            outerStrokeEnable = true,
            outerStrokeWidth  = 1.5,
            outerStrokeBright = 10,   -- 微亮外描边=上沿
            shadowEnable     = false, -- 凹陷不要外阴影
        },
    },

    -- ─── 柔糖/软按钮：大范围柔阴影 + 微弱渐变 + 柔和内光 ───
    soft = {
        label = "柔糖软体",
        desc  = "软糖般柔和立体感，适合休闲/可爱风格/圆角按钮",
        params = {
            shadowEnable     = true,
            shadowSpread     = 16,    -- 大范围
            shadowAlpha      = 45,    -- 低alpha=柔和
            shadowOffsetY    = 3,
            gradTopOffset    = 6,
            gradBotOffset    = -6,    -- 微弱渐变
            innerGlowEnable  = true,
            innerGlowSpread  = 14,
            innerGlowAlpha   = 50,
            innerGlowBright  = 15,
            topHighEnable    = true,
            topHighRatio     = 20,
            topHighAlpha     = 45,    -- 柔和顶光
            innerStrokeEnable = false,
            outerStrokeEnable = false,
            textureEnable    = false, -- 软糖不需要纹理
        },
    },

    -- ─── 金属拉丝：拉丝纹理 + 强反光 + 锐利描边 ───
    metallic = {
        label = "金属质感",
        desc  = "拉丝金属效果，适合工具栏/武器面板/科技风UI",
        params = {
            textureEnable    = true,
            textureType      = 10,    -- 拉丝金属纹理
            textureAlpha     = 35,
            textureScale     = 1.0,
            textureTint      = 1,
            topHighEnable    = true,
            topHighRatio     = 12,
            topHighAlpha     = 90,    -- 强反光=金属光泽
            botGlowEnable    = true,
            botGlowRatio     = 8,
            botGlowAlpha     = 55,
            innerStrokeEnable = true,
            innerStrokeWidth  = 1.5,
            innerStrokeBright = 20,   -- 锐利亮边
            outerStrokeEnable = true,
            outerStrokeWidth  = 1.5,
            outerStrokeBright = -20,
        },
    },

    -- ─── 丝绒织物：织物纹理 + 色调微变 + 柔和无锐利边缘 ───
    velvet = {
        label = "丝绒质感",
        desc  = "柔软织物/丝绒效果，适合背景面板/卡片底/装饰区域",
        params = {
            textureEnable    = true,
            textureType      = 9,     -- 丝绒紫纹理
            textureAlpha     = 30,
            textureScale     = 1.5,
            textureTint      = 2,
            toneVarEnable    = true,
            toneVarStrength  = 20,    -- 较强色调变化=织物不均匀感
            innerStrokeEnable = false,
            outerStrokeEnable = true,
            outerStrokeWidth  = 1.5,
            outerStrokeBright = 15,   -- 微亮边=织物边缘
            topHighEnable    = false, -- 织物不需要硬高光
            botGlowEnable    = false,
        },
    },

    -- ─── 科幻网格：六角纹理 + 内发光 + 精密描边 + 扫描线 ───
    scifi = {
        label = "科幻网格",
        desc  = "六角网格/HUD/未来科技风，适合状态面板/HUD/技能冷却",
        params = {
            textureEnable    = true,
            textureType      = 11,    -- 六角网格纹理
            textureAlpha     = 30,
            textureScale     = 1.0,
            textureTint      = 1,
            innerGlowEnable  = true,
            innerGlowSpread  = 10,
            innerGlowAlpha   = 70,
            innerGlowBright  = 20,
            innerStrokeEnable = true,
            innerStrokeWidth  = 1.5,
            innerStrokeBright = 20,
            outerStrokeEnable = true,
            outerStrokeWidth  = 1,
            outerStrokeBright = -10,
            toneVarEnable    = false,
            -- v4.0: 利用 L13 扫描线增强科幻 HUD 感
            scanlineEnable   = true,
            scanlineAlpha    = 12,
            scanlineSpacing  = 3,
            scanlineThickness = 1,
        },
    },

    -- ═══════════════════════════════════════════════════════════════════════
    -- v3.2 新增技法（源自 Skills 深度学习 + 联网搜索知识提炼）
    -- ═══════════════════════════════════════════════════════════════════════

    -- ─── 磨砂玻璃：比 glass 更强的模糊感 + 顶部高光模拟光线折射 ───
    -- 源自: web search "glassmorphism" + frontend-design "layered transparencies"
    frosted = {
        label = "磨砂玻璃",
        desc  = "深度磨砂效果，模拟 iOS/macOS 毛玻璃，适合浮层/遮罩/侧边栏",
        params = {
            gradAlpha        = 150,   -- 比 glass(180) 更透
            gradTopOffset    = 4,     -- 微弱渐变（磨砂感不需要强渐变）
            gradBotOffset    = -4,
            innerStrokeEnable = true,
            innerStrokeWidth  = 1,    -- 极细内描边=玻璃边缘
            innerStrokeBright = 30,   -- 亮边模拟顶部光折射
            innerGlowEnable  = true,
            innerGlowSpread  = 22,    -- 比 glass(18) 更大扩散=更强模糊感
            innerGlowAlpha   = 35,    -- 低 alpha=柔和不抢眼
            innerGlowBright  = 25,
            topHighEnable    = true,
            topHighRatio     = 10,
            topHighAlpha     = 50,    -- 顶部光带模拟真实玻璃反光
            textureEnable    = true,
            textureType      = 6,     -- 噪声细=磨砂颗粒感
            textureAlpha     = 10,    -- 极低 alpha（2-5%范围=premium feel）
            textureScale     = 0.75,
            textureTint      = 0,
            outerStrokeEnable = false,
            botGlowEnable    = false,
            toneVarEnable    = false,
            centerDimEnable  = false,
        },
    },

    -- ─── 拟态/新拟态：配对明暗阴影 + 柔和单色 ───
    -- 源自: web search "neumorphism paired light+dark shadows"
    neumorphic = {
        label = "新拟态",
        desc  = "凸出于同色背景的软浮雕，适合休闲/设置页/音量滑块",
        params = {
            shadowEnable     = true,
            shadowOffsetY    = 6,     -- 较大偏移=凸出感
            shadowSpread     = 14,    -- 大扩散=柔和阴影
            shadowAlpha      = 55,    -- 暗阴影（右下）
            gradTopOffset    = 8,
            gradBotOffset    = -4,    -- 微弱渐变（拟态靠阴影不靠渐变）
            topHighEnable    = true,
            topHighRatio     = 25,    -- 大面积柔和高光（左上"光源"）
            topHighAlpha     = 55,
            botGlowEnable    = false,
            innerGlowEnable  = false,
            innerStrokeEnable = false,-- 拟态不需要描边
            outerStrokeEnable = false,
            textureEnable    = false, -- 拟态追求干净单色
            toneVarEnable    = false,
            centerDimEnable  = false,
        },
    },

    -- ─── 全息/虹彩：色调微变极强 + 多彩内发光 + 高亮描边 ───
    -- 源自: frontend-design "quality/rarity mapping" + remotion V5 "highlight wipe"
    holographic = {
        label = "全息虹彩",
        desc  = "彩虹全息效果，适合SSR/传说品质/限定/成就展示",
        params = {
            toneVarEnable    = true,
            toneVarStrength  = 50,    -- 极强色调变化=虹彩
            innerGlowEnable  = true,
            innerGlowSpread  = 16,
            innerGlowAlpha   = 90,
            innerGlowBright  = 30,    -- 强内发光=全息反射
            innerStrokeEnable = true,
            innerStrokeWidth  = 2,
            innerStrokeBright = 35,   -- 高亮描边=边缘彩虹
            topHighEnable    = true,
            topHighRatio     = 18,
            topHighAlpha     = 85,    -- 强顶部高光=金属反射
            botGlowEnable    = true,
            botGlowRatio     = 12,
            botGlowAlpha     = 60,    -- 底部也有光=双面反射
            textureEnable    = true,
            textureType      = 8,     -- 颗粒纹理=微闪光点
            textureAlpha     = 20,
            textureScale     = 0.5,
            textureTint      = 1,
            outerStrokeEnable = true,
            outerStrokeWidth  = 1.5,
            outerStrokeBright = 25,   -- 亮外描边=光晕
        },
    },

    -- ─── 羊皮纸/古卷：有机纹理 + 强色调变化 + 暖色偏移 ───
    -- 源自: web search "procedural texture organic noise" + frontend-design "texture overlay"
    parchment = {
        label = "羊皮纸",
        desc  = "古旧纸张/卷轴效果，适合任务日志/图鉴/书信/RPG文字面板",
        params = {
            textureEnable    = true,
            textureType      = 4,     -- 有机花纹=纸张纤维
            textureAlpha     = 45,    -- 较高alpha=明显纹理
            textureScale     = 1.2,
            textureTint      = 1,     -- 亮色调着色
            toneVarEnable    = true,
            toneVarStrength  = 35,    -- 强色调变化=纸张不均匀
            gradTopOffset    = 6,
            gradBotOffset    = -8,    -- 上浅下深=卷轴光照
            centerDimEnable  = true,
            centerDimSpread  = 90,
            centerDimAlpha   = 40,    -- 轻微中心暗=纸张自然弯曲
            innerGlowEnable  = true,
            innerGlowSpread  = 20,
            innerGlowAlpha   = 45,
            innerGlowBright  = 15,    -- 边缘泛光=纸张翘边
            innerStrokeEnable = false,-- 纸张没有硬边框
            outerStrokeEnable = false,
            topHighEnable    = false,
            botGlowEnable    = false,
            shadowEnable     = true,
            shadowOffsetY    = 3,
            shadowSpread     = 10,
            shadowAlpha      = 50,    -- 柔和阴影=纸张浮起
        },
    },

    -- ─── 水晶/宝石：高对比渐变 + 强反光 + 锐利内描边 ───
    -- 源自: remotion V28-V29 "material colors" + web search "premium UI feel"
    crystal = {
        label = "水晶宝石",
        desc  = "通透水晶质感，适合宝石/能量/技能图标底/精致小组件",
        params = {
            gradTopOffset    = 18,    -- 极强渐变=透明感
            gradBotOffset    = -15,
            topHighEnable    = true,
            topHighRatio     = 12,
            topHighAlpha     = 95,    -- 极强顶部高光=宝石切面
            botGlowEnable    = true,
            botGlowRatio     = 10,
            botGlowAlpha     = 70,    -- 底部强反光=通透感
            innerStrokeEnable = true,
            innerStrokeWidth  = 2,
            innerStrokeBright = 25,   -- 亮内描边=切面边缘
            innerGlowEnable  = true,
            innerGlowSpread  = 8,
            innerGlowAlpha   = 60,
            innerGlowBright  = 25,    -- 内发光=内部折射
            outerStrokeEnable = true,
            outerStrokeWidth  = 1.5,
            outerStrokeBright = -20,  -- 暗外描边=深色轮廓
            centerDimEnable  = false, -- 宝石不要中心暗区
            textureEnable    = false, -- 宝石要通透不要纹理
            toneVarEnable    = false,
            shadowEnable     = true,
            shadowOffsetY    = 4,
            shadowSpread     = 12,
            shadowAlpha      = 90,    -- 强阴影=漂浮感
        },
    },

    -- ─── 电影感/剧场：极暗底 + 暗角 + 边缘柔化 + 对角渐变 ───
    -- 源自: remotion V9-V12 "padding proportions" + web search "cinematic UI dark mode"
    cinematic = {
        label = "电影剧场",
        desc  = "电影画面感的暗色面板，适合剧情/过场/全屏背景板/结算",
        params = {
            shadowEnable     = true,
            shadowOffsetY    = 8,     -- 大偏移=戏剧性
            shadowSpread     = 24,    -- 极大扩散=电影柔光
            shadowAlpha      = 120,   -- 强阴影=深沉
            gradTopOffset    = 5,
            gradBotOffset    = -3,    -- 微弱渐变（暗底不需要强渐变）
            topHighEnable    = true,
            topHighRatio     = 6,
            topHighAlpha     = 25,    -- 极微弱顶光=屏幕反光
            botGlowEnable    = false,
            centerDimEnable  = false, -- v4.0: 改用真正的 L12 暗角替代模拟
            innerGlowEnable  = true,
            innerGlowSpread  = 25,
            innerGlowAlpha   = 30,
            innerGlowBright  = 15,    -- 极柔和内发光=屏幕泛光
            innerStrokeEnable = true,
            innerStrokeWidth  = 1,
            innerStrokeBright = 12,   -- 极细亮边=屏幕边框
            outerStrokeEnable = false,
            textureEnable    = true,
            textureType      = 8,     -- 颗粒=电影胶片颗粒感
            textureAlpha     = 8,     -- 极低alpha=高级质感(2-3%)
            textureScale     = 1.0,
            textureTint      = 0,
            toneVarEnable    = true,
            toneVarStrength  = 8,     -- 微弱色调变化=底片色偏
            -- v4.0: 利用新渲染层
            vignetteEnable   = true,  -- L12 真正的暗角效果
            vignetteAlpha    = 60,
            vignetteStrength = 50,
            featherEnable    = true,  -- L14 边缘柔化
            featherSize      = 20,
            featherAlpha     = 25,
            diagGradEnable   = true,  -- L15 对角渐变=电影色调
            diagGradAlpha    = 20,
            diagGradAngle    = 135,
        },
    },

    -- ═══════════════════════════════════════════════════════════════════════
    -- v4.0 新增技法（利用 L10-L15 全新渲染层，真正的新渲染能力）
    -- ═══════════════════════════════════════════════════════════════════════

    -- ─── 光扫闪耀：对角光带 + 四角辉光 = 高光质按钮/卡片 ───
    shimmer = {
        label = "光扫闪耀",
        desc  = "动态光带扫过表面+四角微光，适合稀有物品/VIP按钮/成就卡片",
        params = {
            sweepEnable      = true,   -- L10 对角光扫
            sweepAlpha       = 45,
            sweepWidth       = 25,
            sweepAngle       = 45,
            sweepProgress    = 0.3,    -- 静态时偏左上（动画可更新此值）
            cornerGlowEnable = true,   -- L11 四角辉光
            cornerGlowAlpha  = 25,
            cornerGlowRadius = 35,
            topHighEnable    = true,
            topHighRatio     = 12,
            topHighAlpha     = 70,
            innerStrokeEnable = true,
            innerStrokeWidth  = 1.5,
            innerStrokeBright = 20,
            outerStrokeEnable = true,
            outerStrokeWidth  = 1,
            outerStrokeBright = -10,
        },
    },

    -- ─── 赛博朋克：扫描线 + 对角光扫 + 霓虹描边 ───
    cyberpunk = {
        label = "赛博朋克",
        desc  = "全套赛博朋克视觉：扫描线+光扫+锐利描边，适合科幻HUD/黑客界面",
        params = {
            scanlineEnable    = true,  -- L13 扫描线
            scanlineAlpha     = 18,
            scanlineSpacing   = 3,
            scanlineThickness = 1,
            sweepEnable       = true,  -- L10 对角光扫
            sweepAlpha        = 30,
            sweepWidth        = 20,
            sweepAngle        = 30,
            sweepProgress     = 0.6,
            cornerGlowEnable  = true,  -- L11 四角辉光
            cornerGlowAlpha   = 20,
            cornerGlowRadius  = 30,
            innerStrokeEnable = true,
            innerStrokeWidth  = 2,
            innerStrokeBright = 30,    -- 亮内描边=霓虹边框
            outerStrokeEnable = true,
            outerStrokeWidth  = 1,
            outerStrokeBright = -15,
            textureEnable     = true,
            textureType       = 11,   -- 六角网格
            textureAlpha      = 20,
            textureScale      = 1.0,
            textureTint       = 1,
            toneVarEnable     = false,
        },
    },

    -- ─── 暗角聚焦：暗角 + 边缘柔化 = 视觉重心集中 ───
    focused = {
        label = "暗角聚焦",
        desc  = "四周渐暗聚焦中心内容，适合弹窗/对话框/技能详情/物品展示",
        params = {
            vignetteEnable   = true,   -- L12 暗角
            vignetteAlpha    = 55,
            vignetteStrength = 55,
            featherEnable    = true,   -- L14 边缘柔化
            featherSize      = 12,
            featherAlpha     = 25,
            innerGlowEnable  = true,
            innerGlowSpread  = 15,
            innerGlowAlpha   = 40,
            innerGlowBright  = 20,
            topHighEnable    = true,
            topHighRatio     = 10,
            topHighAlpha     = 45,
            innerStrokeEnable = true,
            innerStrokeWidth  = 1,
            innerStrokeBright = 15,
            outerStrokeEnable = false,
        },
    },

    -- ─── 斜光色彩：对角渐变 + 四角辉光 = 不对称高级感 ───
    diagonal = {
        label = "斜光色彩",
        desc  = "打破对称的对角色彩渐变，适合卡片/标题栏/面板装饰/背景",
        params = {
            diagGradEnable   = true,   -- L15 对角渐变
            diagGradAlpha    = 35,
            diagGradAngle    = 135,    -- 左上亮→右下暗
            cornerGlowEnable = true,   -- L11 左上角辉光强调
            cornerGlowAlpha  = 20,
            cornerGlowRadius = 45,
            cornerGlowAlphas = {35, 10, 5, 10}, -- 左上最亮
            topHighEnable    = true,
            topHighRatio     = 15,
            topHighAlpha     = 55,
            innerStrokeEnable = true,
            innerStrokeWidth  = 1.5,
            innerStrokeBright = 12,
            outerStrokeEnable = true,
            outerStrokeWidth  = 1,
            outerStrokeBright = -12,
        },
    },

    -- ─── 边缘柔光：四边独立羽化 = 柔和嵌入感 ───
    softedge = {
        label = "边缘柔光",
        desc  = "四边柔和暗化过渡，元素与背景自然融合，适合卡片/列表项/文本区",
        params = {
            featherEnable    = true,   -- L14 边缘柔化
            featherSize      = 18,
            featherAlpha     = 35,
            featherTop       = 20,    -- 上边略强
            featherBottom    = 15,
            featherLeft      = 10,
            featherRight     = 10,
            innerGlowEnable  = false,  -- 不用 L5 的 BoxGradient 内发光
            innerStrokeEnable = false, -- 柔光不要硬描边
            outerStrokeEnable = false,
            shadowEnable     = true,
            shadowSpread     = 12,
            shadowAlpha      = 35,
        },
    },

    -- ─── 全息高级：光扫 + 暗角 + 对角渐变 + 四角辉光 = 极致豪华 ───
    luxe = {
        label = "极致豪华",
        desc  = "叠加多个新层的最高品质效果，适合SSR展示/活动横幅/首充奖励",
        params = {
            sweepEnable       = true,  -- L10 光扫
            sweepAlpha        = 35,
            sweepWidth        = 20,
            sweepAngle        = 40,
            sweepProgress     = 0.35,
            cornerGlowEnable  = true,  -- L11 四角辉光
            cornerGlowAlpha   = 25,
            cornerGlowRadius  = 40,
            vignetteEnable    = true,  -- L12 暗角
            vignetteAlpha     = 35,
            vignetteStrength  = 45,
            diagGradEnable    = true,  -- L15 对角渐变
            diagGradAlpha     = 25,
            diagGradAngle     = 135,
            topHighEnable     = true,
            topHighRatio      = 14,
            topHighAlpha      = 75,
            botGlowEnable     = true,
            botGlowRatio      = 8,
            botGlowAlpha      = 45,
            innerStrokeEnable = true,
            innerStrokeWidth  = 2,
            innerStrokeBright = 18,
            outerStrokeEnable = true,
            outerStrokeWidth  = 1.5,
            outerStrokeBright = -15,
            textureEnable     = true,
            textureType       = 2,    -- 细颗粒
            textureAlpha      = 12,
            textureScale      = 1.0,
            textureTint       = 0,
        },
    },
}

--- 将技法叠加到参数表上（不修改原表，返回新表）
--- @param baseParams table 基础参数（来自预设或 DEFAULT_PARAMS）
--- @param techniqueName string 技法名称（如 "glass", "neon", "emboss"）
--- @return table newParams 叠加技法后的新参数表
function D.applyTechnique(baseParams, techniqueName)
    local technique = D.TECHNIQUES[techniqueName]
    if not technique then
        print("[DrawingMachineData] WARNING: technique '" .. tostring(techniqueName) .. "' not found")
        return baseParams
    end
    local result = {}
    for k, v in pairs(baseParams) do
        result[k] = v
    end
    for k, v in pairs(technique.params) do
        result[k] = v
    end
    return result
end

--- 一键创建完整参数：语义类型 + 可选技法 + 可选覆盖
--- 用法:
---   D.styled("button_confirm")                         → 金色确认按钮
---   D.styled("button_confirm", "neon")                 → 金色确认按钮 + 霓虹发光
---   D.styled("button_confirm", "neon", {hue=180})      → 青色霓虹按钮
---   D.styled("panel", nil, {hue=220, brightness=18})   → 蓝色面板（无技法，仅调色）
--- @param semanticType string SMART_PRESETS 中的语义类型
--- @param techniqueName string|nil 可选技法名称
--- @param overrides table|nil 最终覆盖参数（hue/brightness/width/height等）
--- @return table params 可直接用于画图机渲染的完整参数
function D.styled(semanticType, techniqueName, overrides)
    -- 第一层：默认参数
    local params = {}
    for k, v in pairs(D.DEFAULT_PARAMS) do
        params[k] = v
    end
    -- 第二层：语义预设覆盖
    local preset = D.getSmartPreset(semanticType)
    if preset then
        for k, v in pairs(preset) do
            params[k] = v
        end
    end
    -- 第三层：技法叠加
    if techniqueName then
        local technique = D.TECHNIQUES[techniqueName]
        if technique then
            for k, v in pairs(technique.params) do
                params[k] = v
            end
        else
            print("[DrawingMachineData] WARNING: technique '" .. tostring(techniqueName) .. "' not found")
        end
    end
    -- 第四层：用户自定义覆盖（最高优先级）
    if overrides then
        for k, v in pairs(overrides) do
            params[k] = v
        end
    end
    return params
end

--- 快捷方法：只变色不变质感（最常用场景）
--- 用法: D.recolor("button", 220)         → 蓝色按钮
---       D.recolor("button", 45, 80, 50)  → 金色按钮(指定饱和度+亮度)
--- @param semanticType string 语义类型
--- @param hue number 色相 0-360
--- @param saturation number|nil 可选饱和度(不传保留预设值)
--- @param brightness number|nil 可选亮度(不传保留预设值)
--- @return table params 完整参数
function D.recolor(semanticType, hue, saturation, brightness)
    local overrides = { hue = hue }
    if saturation then overrides.saturation = saturation end
    if brightness then overrides.brightness = brightness end
    return D.styled(semanticType, nil, overrides)
end

--- 列出所有可用技法（供编辑器/调试）
--- @return table list { {name, label, desc}, ... }
function D.listTechniques()
    local list = {}
    for name, tech in pairs(D.TECHNIQUES) do
        list[#list + 1] = { name = name, label = tech.label, desc = tech.desc }
    end
    table.sort(list, function(a, b) return a.name < b.name end)
    return list
end

-- ============================================================================
-- v3.2: 新增预设（从设计知识提炼的常用 UI 元素）
-- ============================================================================

-- ─── Toast 提示条：小圆角 + 半透明 + 简约描边 ───
D.PRESETS["提示-Toast暗"] = {
    width = 260, height = 40, cornerRadius = 8,
    hue = 270, saturation = 35, brightness = 20,
    shadowEnable = true, shadowOffsetY = 3, shadowSpread = 8, shadowAlpha = 70,
    gradTopOffset = 5, gradBotOffset = -5, gradAlpha = 200,
    centerDimEnable = false,
    topHighEnable = false,
    botGlowEnable = false,
    innerGlowEnable = true, innerGlowSpread = 10, innerGlowAlpha = 40, innerGlowBright = 15,
    innerStrokeEnable = true, innerStrokeWidth = 1.5, innerStrokeBright = 15,
    outerStrokeEnable = false,
    textureEnable = true, textureType = 6, textureAlpha = 8, textureScale = 1.0, textureTint = 0,
    toneVarEnable = false,
}
D.PRESETS["提示-Toast成功"] = {
    width = 260, height = 40, cornerRadius = 8,
    hue = 140, saturation = 55, brightness = 28,
    shadowEnable = true, shadowOffsetY = 3, shadowSpread = 8, shadowAlpha = 70,
    gradTopOffset = 8, gradBotOffset = -5, gradAlpha = 220,
    centerDimEnable = false,
    topHighEnable = true, topHighRatio = 12, topHighAlpha = 45,
    botGlowEnable = false,
    innerGlowEnable = true, innerGlowSpread = 10, innerGlowAlpha = 45, innerGlowBright = 15,
    innerStrokeEnable = true, innerStrokeWidth = 1.5, innerStrokeBright = 18,
    outerStrokeEnable = false,
    textureEnable = false,
    toneVarEnable = false,
}
D.PRESETS["提示-Toast警告"] = {
    width = 260, height = 40, cornerRadius = 8,
    hue = 35, saturation = 65, brightness = 35,
    shadowEnable = true, shadowOffsetY = 3, shadowSpread = 8, shadowAlpha = 70,
    gradTopOffset = 8, gradBotOffset = -5, gradAlpha = 220,
    centerDimEnable = false,
    topHighEnable = true, topHighRatio = 12, topHighAlpha = 50,
    botGlowEnable = false,
    innerGlowEnable = true, innerGlowSpread = 10, innerGlowAlpha = 45, innerGlowBright = 15,
    innerStrokeEnable = true, innerStrokeWidth = 1.5, innerStrokeBright = 18,
    outerStrokeEnable = false,
    textureEnable = false,
    toneVarEnable = false,
}

-- ─── 工具提示气泡 ───
D.PRESETS["气泡-工具提示"] = {
    width = 180, height = 36, cornerRadius = 6,
    hue = 265, saturation = 30, brightness = 25,
    shadowEnable = true, shadowOffsetY = 2, shadowSpread = 6, shadowAlpha = 80,
    gradTopOffset = 5, gradBotOffset = -3, gradAlpha = 240,
    centerDimEnable = false,
    topHighEnable = false,
    botGlowEnable = false,
    innerGlowEnable = false,
    innerStrokeEnable = true, innerStrokeWidth = 1.5, innerStrokeBright = 18,
    outerStrokeEnable = false,
    textureEnable = false,
    toneVarEnable = false,
}

-- ─── 成就/奖励面板 ───
D.PRESETS["面板-成就金"] = {
    width = 300, height = 80, cornerRadius = 14,
    hue = 42, saturation = 60, brightness = 30,
    shadowEnable = true, shadowOffsetY = 5, shadowSpread = 14, shadowAlpha = 100,
    gradTopOffset = 12, gradBotOffset = -8, gradAlpha = 255,
    centerDimEnable = true, centerDimSpread = 80, centerDimAlpha = 70,
    topHighEnable = true, topHighRatio = 12, topHighAlpha = 70,
    botGlowEnable = true, botGlowRatio = 8, botGlowAlpha = 45,
    innerGlowEnable = true, innerGlowSpread = 14, innerGlowAlpha = 65, innerGlowBright = 20,
    innerStrokeEnable = true, innerStrokeWidth = 2, innerStrokeBright = 20,
    outerStrokeEnable = true, outerStrokeWidth = 2, outerStrokeBright = -15,
    textureEnable = true, textureType = 1, textureAlpha = 18, textureScale = 1.5, textureTint = 2,
    toneVarEnable = true, toneVarStrength = 12,
}

-- ─── 分隔线/装饰线 ───
D.PRESETS["分隔线-暗"] = {
    width = 280, height = 3, cornerRadius = 1,
    hue = 270, saturation = 25, brightness = 30,
    shadowEnable = false,
    gradTopOffset = 8, gradBotOffset = -8, gradAlpha = 180,
    centerDimEnable = false,
    topHighEnable = true, topHighRatio = 50, topHighAlpha = 40,
    botGlowEnable = false,
    innerGlowEnable = false,
    innerStrokeEnable = false,
    outerStrokeEnable = false,
    textureEnable = false,
    toneVarEnable = false,
}

-- ─── 加载/骨架屏占位 ───
D.PRESETS["占位-骨架屏"] = {
    width = 200, height = 20, cornerRadius = 4,
    hue = 270, saturation = 15, brightness = 18,
    shadowEnable = false,
    gradTopOffset = 3, gradBotOffset = -3, gradAlpha = 255,
    centerDimEnable = false,
    topHighEnable = false,
    botGlowEnable = false,
    innerGlowEnable = true, innerGlowSpread = 8, innerGlowAlpha = 30, innerGlowBright = 10,
    innerStrokeEnable = false,
    outerStrokeEnable = false,
    textureEnable = false,
    toneVarEnable = true, toneVarStrength = 5,
}

-- ─── 按钮-绿(确认/正向) ───
D.PRESETS["按钮-绿"] = {
    width = 200, height = 48, cornerRadius = 12,
    hue = 140, saturation = 65, brightness = 40,
    shadowEnable = true, shadowOffsetY = 4, shadowSpread = 10, shadowAlpha = 80,
    gradTopOffset = 12, gradBotOffset = -12, gradAlpha = 255,
    centerDimEnable = true, centerDimSpread = 70, centerDimAlpha = 100,
    topHighEnable = true, topHighRatio = 15, topHighAlpha = 65,
    botGlowEnable = true, botGlowRatio = 10, botGlowAlpha = 45,
    innerGlowEnable = true, innerGlowSpread = 12, innerGlowAlpha = 80, innerGlowBright = 20,
    innerStrokeEnable = true, innerStrokeWidth = 2.5, innerStrokeBright = 10,
    outerStrokeEnable = true, outerStrokeWidth = 2.0, outerStrokeBright = -15,
    textureEnable = true, textureType = 1, textureAlpha = 25, textureScale = 1.5, textureTint = 2,
    toneVarEnable = true, toneVarStrength = 15,
}

-- ─── 按钮-橙(警告/次要确认) ───
D.PRESETS["按钮-橙"] = {
    width = 200, height = 48, cornerRadius = 12,
    hue = 25, saturation = 75, brightness = 48,
    shadowEnable = true, shadowOffsetY = 4, shadowSpread = 10, shadowAlpha = 80,
    gradTopOffset = 12, gradBotOffset = -12, gradAlpha = 255,
    centerDimEnable = true, centerDimSpread = 70, centerDimAlpha = 95,
    topHighEnable = true, topHighRatio = 15, topHighAlpha = 65,
    botGlowEnable = true, botGlowRatio = 10, botGlowAlpha = 45,
    innerGlowEnable = true, innerGlowSpread = 12, innerGlowAlpha = 75, innerGlowBright = 18,
    innerStrokeEnable = true, innerStrokeWidth = 2.5, innerStrokeBright = 12,
    outerStrokeEnable = true, outerStrokeWidth = 2.0, outerStrokeBright = -15,
    textureEnable = true, textureType = 1, textureAlpha = 22, textureScale = 1.5, textureTint = 2,
    toneVarEnable = true, toneVarStrength = 14,
}

-- ─── 面板-毛玻璃浮层 ───
D.PRESETS["面板-毛玻璃"] = {
    width = 300, height = 200, cornerRadius = 16,
    hue = 270, saturation = 30, brightness = 25,
    shadowEnable = true, shadowOffsetY = 5, shadowSpread = 18, shadowAlpha = 90,
    gradTopOffset = 4, gradBotOffset = -4, gradAlpha = 160,
    centerDimEnable = false,
    topHighEnable = true, topHighRatio = 10, topHighAlpha = 45,
    botGlowEnable = false,
    innerGlowEnable = true, innerGlowSpread = 20, innerGlowAlpha = 35, innerGlowBright = 22,
    innerStrokeEnable = true, innerStrokeWidth = 1, innerStrokeBright = 28,
    outerStrokeEnable = false,
    textureEnable = true, textureType = 6, textureAlpha = 10, textureScale = 0.75, textureTint = 0,
    toneVarEnable = false,
}

-- ─── 标签页-激活态/非激活态 ───
D.PRESETS["标签页-激活"] = {
    width = 120, height = 36, cornerRadius = 8,
    hue = 278, saturation = 65, brightness = 45,
    shadowEnable = true, shadowOffsetY = 2, shadowSpread = 6, shadowAlpha = 60,
    gradTopOffset = 10, gradBotOffset = -8, gradAlpha = 255,
    centerDimEnable = false,
    topHighEnable = true, topHighRatio = 15, topHighAlpha = 60,
    botGlowEnable = false,
    innerGlowEnable = true, innerGlowSpread = 8, innerGlowAlpha = 50, innerGlowBright = 15,
    innerStrokeEnable = true, innerStrokeWidth = 2, innerStrokeBright = 10,
    outerStrokeEnable = false,
    textureEnable = false,
    toneVarEnable = false,
}
D.PRESETS["标签页-未激活"] = {
    width = 120, height = 36, cornerRadius = 8,
    hue = 268, saturation = 25, brightness = 20,
    shadowEnable = false,
    gradTopOffset = 3, gradBotOffset = -3, gradAlpha = 255,
    centerDimEnable = true, centerDimSpread = 40, centerDimAlpha = 60,
    topHighEnable = false,
    botGlowEnable = false,
    innerGlowEnable = false,
    innerStrokeEnable = true, innerStrokeWidth = 1.5, innerStrokeBright = -15,
    outerStrokeEnable = false,
    textureEnable = false,
    toneVarEnable = false,
}

-- ─── 进度条-填充条 ───
D.PRESETS["进度条-填充"] = {
    width = 200, height = 12, cornerRadius = 6,
    hue = 140, saturation = 70, brightness = 50,
    shadowEnable = false,
    gradTopOffset = 15, gradBotOffset = -8, gradAlpha = 255,
    centerDimEnable = false,
    topHighEnable = true, topHighRatio = 30, topHighAlpha = 80,
    botGlowEnable = false,
    innerGlowEnable = false,
    innerStrokeEnable = false,
    outerStrokeEnable = false,
    textureEnable = false,
    toneVarEnable = false,
}

-- ============================================================================
-- v3.2: 扩展 SMART_PRESETS 映射（新增语义类型 → 新增预设）
-- ============================================================================

-- 提示/通知类
D.SMART_PRESETS["toast"]           = "提示-Toast暗"
D.SMART_PRESETS["toast_success"]   = "提示-Toast成功"
D.SMART_PRESETS["toast_warning"]   = "提示-Toast警告"
D.SMART_PRESETS["tooltip"]         = "气泡-工具提示"

-- 成就/奖励类
D.SMART_PRESETS["achievement"]     = "面板-成就金"
D.SMART_PRESETS["reward"]          = "面板-成就金"

-- 分隔/装饰类
D.SMART_PRESETS["divider"]         = "分隔线-暗"
D.SMART_PRESETS["skeleton"]        = "占位-骨架屏"

-- 按钮扩展
D.SMART_PRESETS["button_success"]  = "按钮-绿"
D.SMART_PRESETS["button_warning"]  = "按钮-橙"

-- 面板扩展
D.SMART_PRESETS["panel_frosted"]   = "面板-毛玻璃"
D.SMART_PRESETS["panel_gothic"]    = "哥特-暗金"

-- 标签页
D.SMART_PRESETS["tab_active"]      = "标签页-激活"
D.SMART_PRESETS["tab_inactive"]    = "标签页-未激活"

-- 进度条
D.SMART_PRESETS["progress_fill"]   = "进度条-填充"

-- ============================================================================
-- v3.2: HSB 色彩工具函数
-- 从配色理论 + remotion 视觉规则提炼的实用色彩操作
-- ============================================================================

--- 生成 HSB 色彩渐变序列（Color Ramp）
--- 源自 web search: "HSB color ramps - brightness down + saturation up for shadows"
--- @param baseHue number 基础色相 0-360
--- @param baseSat number 基础饱和度 0-100
--- @param baseBright number 基础亮度 0-100
--- @param steps number 步数（默认 5）
--- @return table ramp { {hue,sat,bright}, ... } 从亮到暗
function D.colorRamp(baseHue, baseSat, baseBright, steps)
    steps = steps or 5
    local ramp = {}
    for i = 1, steps do
        local t = (i - 1) / (steps - 1)  -- 0 到 1
        -- 从亮到暗: 亮度递减, 饱和度递增（阴影更饱和=自然规律）
        local bright = baseBright + (1 - t) * 25 - t * 15
        local sat = baseSat + t * 15
        ramp[i] = {
            math.floor(baseHue),
            math.floor(math.min(100, math.max(0, sat))),
            math.floor(math.min(100, math.max(0, bright))),
        }
    end
    return ramp
end

--- 暗色主题海拔提升（Dark Theme Elevation）
--- 源自 web search: "Material Design dark theme elevation = lighter surface"
--- 每提升一级海拔，表面亮度增加 2-3 个单位
--- @param baseParams table 基础参数
--- @param level number 海拔层级 0-5（0=最底层, 5=最顶层浮窗）
--- @return table params 调整后的参数
function D.elevate(baseParams, level)
    level = math.max(0, math.min(5, level or 0))
    local result = {}
    for k, v in pairs(baseParams) do result[k] = v end
    -- 每级海拔: 亮度+2.5, 阴影更强
    local brightBoost = level * 2.5
    result.brightness = math.min(100, (result.brightness or 30) + brightBoost)
    -- 阴影随海拔增大
    if level >= 1 then
        result.shadowEnable = true
        result.shadowAlpha = math.min(200, 40 + level * 25)
        result.shadowSpread = math.min(30, 4 + level * 4)
        result.shadowOffsetY = math.min(10, 1 + level * 1.5)
    end
    return result
end

--- 生成按钮状态变体（normal / hover / pressed / disabled）
--- 源自 frontend-design SKILL: "button state variations"
--- @param semanticType string 语义类型
--- @param techniqueName string|nil 可选技法
--- @return table states { normal, hover, pressed, disabled }
function D.buttonStates(semanticType, techniqueName)
    local normal = D.styled(semanticType, techniqueName)
    local baseBright = normal.brightness or 42
    local baseSat = normal.saturation or 72

    -- hover: 亮度+8, 阴影加大
    local hover = D.styled(semanticType, techniqueName, {
        brightness = math.min(100, baseBright + 8),
        shadowSpread = (normal.shadowSpread or 10) + 4,
        shadowAlpha = math.min(200, (normal.shadowAlpha or 80) + 20),
    })

    -- pressed: 亮度-5, 阴影缩小, 渐变反转
    local pressed = D.styled(semanticType, techniqueName, {
        brightness = math.max(0, baseBright - 5),
        shadowSpread = math.max(2, (normal.shadowSpread or 10) - 4),
        shadowOffsetY = 1,
        gradTopOffset = -(normal.gradTopOffset or 12),
        gradBotOffset = -(normal.gradBotOffset or -12),
    })

    -- disabled: 饱和度降到20%, 亮度降低, 阴影关闭
    local disabled = D.styled(semanticType, techniqueName, {
        saturation = math.floor(baseSat * 0.3),
        brightness = math.max(0, baseBright - 10),
        shadowEnable = false,
        topHighAlpha = 20,
        innerGlowAlpha = 20,
    })

    return {
        normal   = normal,
        hover    = hover,
        pressed  = pressed,
        disabled = disabled,
    }
end

--- 组合技法：同时叠加多个技法（后面的覆盖前面的）
--- 用法: D.multiTechnique("button", {"soft", "glass"}, {hue=180})
--- @param semanticType string 语义类型
--- @param techniqueNames table 技法名称数组
--- @param overrides table|nil 最终覆盖
--- @return table params
function D.multiTechnique(semanticType, techniqueNames, overrides)
    local params = D.styled(semanticType)
    for _, tName in ipairs(techniqueNames) do
        local technique = D.TECHNIQUES[tName]
        if technique then
            for k, v in pairs(technique.params) do
                params[k] = v
            end
        end
    end
    if overrides then
        for k, v in pairs(overrides) do
            params[k] = v
        end
    end
    return params
end

--- 快速诊断参数表质量（供 AI 自检使用）
--- 输出激活的层 + 未达标警告
--- @param params table 参数表
--- @param elementType string 元素类型
--- @return string report 诊断报告
function D.diagnose(params, elementType)
    local pass, active, minReq = D.checkLayerQuality(params, elementType)
    local layers = {}
    if params.shadowEnable then layers[#layers+1] = "L0阴影" end
    if math.abs(params.gradTopOffset or 0) >= 5 or math.abs(params.gradBotOffset or 0) >= 5 then
        layers[#layers+1] = "L1渐变"
    end
    if params.toneVarEnable    then layers[#layers+1] = "L9色调" end
    if params.centerDimEnable  then layers[#layers+1] = "L2暗区" end
    if params.topHighEnable    then layers[#layers+1] = "L3高光" end
    if params.botGlowEnable    then layers[#layers+1] = "L4反光" end
    if params.innerGlowEnable  then layers[#layers+1] = "L5内光" end
    if params.innerStrokeEnable then layers[#layers+1] = "L6内描" end
    if params.outerStrokeEnable then layers[#layers+1] = "L7外描" end
    if params.textureEnable    then layers[#layers+1] = "L8纹理" end

    local status = pass and "PASS" or "WARN"
    local report = string.format("[%s] %s: %d/%d 层活跃 [%s]",
        status, elementType or "unknown", active, minReq,
        table.concat(layers, ", "))
    if not pass then
        report = report .. string.format(" ← 建议至少 %d 层", minReq)
    end
    return report
end

return D
