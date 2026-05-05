# 设计语言规范

## 设计语言

扁平设计（Flat Design），追求商业级品质。美术和 UI 先行，重视视觉呈现。UI 文案必须贴合项目主题，拒绝通用/泛化术语。

## 图标素材

- 所有图标必须是纯图标，不带任何内置特效（发光、闪光、光晕、光线等）
- 特效一律由代码层实现，保持素材的可控性和复用性
- 禁止使用 Emoji 字符作为 UI 元素，必须使用生成的图标素材替代

## 配色与一致性

- 不同功能模块之间的 UI 配色必须统一，避免视觉割裂
- 支持多套主题皮肤，每套主题包含独立的配色方案、背景、音乐
- 标题界面保持简洁克制，不堆砌元素

## 按钮与控件

- 按钮统一使用圆角矩形，禁止纯椭圆/胶囊形
- 最小字号 >= 20，绝对红线
- 右上角区域留空，不放置任何信息或按钮（防系统级 UI 遮挡）

## 布局

- 采用设计分辨率模式（Mode A），竖屏 750x1334
- 面板垂直居中基于可视区域中心计算，不假设全设计高度可见
- 设定可视高度下限，防止极端宽高比下 UI 被压缩

## 渲染方式

- 纯 NanoVG + 图片素材渲染，不使用任何 UI 框架/库
- 动效（呼吸脉动、缓动弹跳、粒子等）全部由代码实现

## 素材管理

- 素材必须实际生成或下载，不允许用占位符敷衍
- 删除素材时必须同步清理对应的 .meta 文件
- 批量新增素材后需多轮构建，确保纹理压缩配额全部消化

---

## 风格预设库（NanoVG 参数表）

> 来源：[awesome-design-md](https://github.com/VoltAgent/awesome-design-md)，58 个品牌设计系统的精华提取。
> 用途：为 NanoVG 大师课各课程提供**量化的风格种子**——精确的色号、阴影参数、圆角、字号，不再凭感觉调参。

### CSS → NanoVG 转换速查

| CSS 概念 | NanoVG 对应 |
|----------|-----------|
| `background: #121212` | `nvgRGBA(18, 18, 18, 255)` |
| `border-radius: 8px` | `nvgRoundedRect(vg, x, y, w, h, 8)` |
| `box-shadow: rgba(0,0,0,0.5) 0 8px 24px` | `nvgBoxGradient(vg, x, y+8, w, h, cr, 24, nvgRGBA(0,0,0,128), nvgRGBA(0,0,0,0))` |
| `font-weight: 700` | `nvgFontFace(vg, "sans-bold")` |
| `letter-spacing: 1.4px` | `nvgTextLetterSpacing(vg, 1.4)` |
| `linear-gradient(top, bot)` | `nvgLinearGradient(vg, x, y1, x, y2, c1, c2)` |
| `border: 1px solid #4d4d4d` | `nvgStrokeWidth(vg, 1) + nvgStrokeColor(vg, nvgRGBA(77,77,77,255))` |
| `rgba(r,g,b,a)` (a=0~1) | `nvgRGBA(r, g, b, math.floor(a*255))` |
| `backdrop-filter: blur(N)` | 不支持；用低 alpha 填充 + feather 模拟 |

---

### A. 暗色科技风（Dark Tech）

适用课程：L1 基础控件、L2 复合组件、L5 赛博朋克

#### A1. Linear — 精确暗紫

```lua
local Linear = {
    bg        = { 26, 26, 46 },     -- #1A1A2E 深海军蓝
    surface   = { 30, 30, 50 },     -- #1E1E32
    surfaceH  = { 37, 37, 64 },     -- #252540 hover
    accent    = { 94, 106, 210 },   -- #5E6AD2 靛紫
    text      = { 255, 255, 255 },  -- #FFFFFF
    textSec   = { 160, 160, 180 },  -- 二级文字
    border    = { 50, 50, 70 },     -- 微弱边框
    shadow    = { alpha = 0.4, offsetY = 6, feather = 16 }, -- 黑基阴影
    radius    = { sm = 4, md = 6, lg = 8, xl = 12 },
    font      = { body = 14, title = 20, display = 24 },
}
-- 气质：精密工具、克制、紫色点缀
```

#### A2. Raycast — macOS 原生暗

```lua
local Raycast = {
    bg        = { 26, 27, 30 },     -- #1A1B1E
    surface   = { 35, 36, 40 },     -- #232428
    surfaceH  = { 44, 45, 49 },     -- #2C2D31
    accent    = { 255, 99, 99 },    -- #FF6363 珊瑚红
    text      = { 255, 255, 255 },
    textSec   = { 140, 140, 150 },
    border    = { 55, 55, 65 },
    shadow    = { alpha = 0.35, offsetY = 8, feather = 20, blur = 72 }, -- 多层 + 毛玻璃
    radius    = { sm = 4, md = 8, lg = 10, xl = 12 },
    font      = { body = 14, title = 20 },
}
-- 气质：macOS 原生感、圆润、珊瑚红强调
```

#### A3. Cursor — AI IDE 暗

```lua
local Cursor = {
    bg        = { 30, 30, 30 },     -- #1E1E1E (VS Code 背景)
    surface   = { 37, 37, 38 },     -- #252526
    surfaceH  = { 42, 45, 46 },     -- #2A2D2E
    accent    = { 169, 112, 255 },  -- #A970FF 淡紫
    text      = { 255, 255, 255 },
    textSec   = { 150, 150, 155 },
    border    = { 60, 60, 65 },     -- 边框优先于阴影
    shadow    = { alpha = 0.2, offsetY = 4, feather = 12 }, -- 较弱，靠边框建层
    radius    = { sm = 3, md = 4, lg = 6, xl = 8 },  -- 偏小
    font      = { body = 13, code = 14, title = 18 }, -- 偏小紧凑
}
-- 气质：代码编辑器、紧凑、紫色 AI 标识
```

#### A4. Vercel — 极致黑白

```lua
local Vercel = {
    bg        = { 0, 0, 0 },        -- #000000 纯黑
    surface   = { 10, 10, 10 },     -- #0A0A0A
    surfaceH  = { 17, 17, 17 },     -- #111111
    accent    = { 255, 255, 255 },  -- 白色即强调（独特！）
    accentB   = { 0, 112, 243 },    -- #0070F3 蓝色链接
    accentOK  = { 121, 255, 225 },  -- #79FFE1 青绿成功
    text      = { 237, 237, 237 },  -- #EDEDED
    textSec   = { 136, 136, 136 },  -- #888888
    border    = { 34, 34, 34 },     -- #222 边框分层代替阴影
    shadow    = nil,                -- 几乎不用阴影！靠边框亮度分级
    radius    = { sm = 4, md = 8, lg = 12, xl = 16 },
    font      = { body = 14, display = 48, mono = 14 },
}
-- 气质：手术刀般精确、无阴影、纯黑白 + 边框层级
```

#### A5. Superhuman — 奢华暗紫

```lua
local Superhuman = {
    bg        = { 26, 26, 46 },     -- #1A1A2E 深空蓝
    surface   = { 30, 30, 53 },     -- #1E1E35
    surfaceH  = { 37, 37, 66 },     -- #252542
    accent    = { 139, 92, 246 },   -- #8B5CF6 紫罗兰
    text      = { 255, 255, 255 },
    textSec   = { 160, 160, 180 },
    border    = { 50, 50, 75 },
    shadow    = { alpha = 0.4, offsetY = 8, feather = 20 },
    glow      = { 139, 92, 246, alpha = 0.15 }, -- 紫色辉光（独特！）
    radius    = { sm = 4, md = 8, lg = 12, xl = 16 },
    font      = { body = 14, display = 32, maxWeight = 600 },
}
-- 气质：极速奢华、紫色辉光（glow）是灵魂、比 Linear 更张扬
```

#### A6. Warp — 温暖暗色

```lua
local Warp = {
    bg        = { 20, 20, 19 },     -- 温暖近黑（不冷！）
    surface   = { 53, 53, 52 },     -- #353534 温灰
    surfaceH  = { 69, 69, 68 },     -- #454544
    accent    = nil,                -- 几乎无强调色（独特！）
    text      = { 250, 249, 246 },  -- #FAF9F6 羊皮纸白
    textSec   = { 175, 174, 172 },  -- #AFAEAC 灰棕
    textTri   = { 134, 133, 132 },  -- #868584 石灰
    border    = { 226, 226, 226, alpha = 0.35 }, -- 半透明边框
    shadow    = { alpha = 0.04, color = {255,255,255} }, -- 白色微光覆盖层
    radius    = { sm = 6, md = 8, lg = 12, pill = 50 },
    font      = { body = 16, title = 48 },
}
-- 气质：篝火般温暖、无强调色的单色系、羊皮纸文字色
```

---

### B. 暗色沉浸风（Dark Immersive）

适用课程：L3-03 音游 HUD、L5 赛博朋克系列

#### B1. Spotify — 音乐沉浸黑

```lua
local Spotify = {
    bg        = { 18, 18, 18 },     -- #121212 极暗
    surface   = { 24, 24, 24 },     -- #181818
    surfaceH  = { 40, 40, 40 },     -- #282828
    accent    = { 30, 215, 96 },    -- #1ED760 绿（仅功能性使用）
    text      = { 255, 255, 255 },
    textSec   = { 179, 179, 179 },  -- #B3B3B3
    errRed    = { 243, 114, 127 },  -- #F3727F
    warnOrg   = { 255, 164, 43 },   -- #FFA42B
    infoBlu   = { 83, 157, 245 },   -- #539DF5
    border    = { 77, 77, 77 },     -- #4D4D4D
    shadow    = { alpha = 0.5, offsetY = 8, feather = 24 }, -- 极重阴影
    radius    = { sm = 2, md = 4, lg = 8, pill = 9999, circle = "50%" },
    font      = { body = 14, display = 64, btnSpacing = 1.4 }, -- 按钮大写+宽字距
}
-- 气质：剧院般沉浸、绿色仅功能用、药丸按钮、极重阴影
-- 独特：按钮 uppercase + letter-spacing 1.4px
```

#### B2. NVIDIA — 科技绿强势

```lua
local NVIDIA = {
    bg        = { 0, 0, 0 },        -- #000000 纯黑
    surface   = { 26, 26, 26 },     -- #1A1A1A
    accent    = { 118, 185, 0 },    -- #76B900 NVIDIA 绿（仅边框/下划线）
    accentLt  = { 191, 242, 48 },   -- #BFF230 亮绿悬停
    text      = { 255, 255, 255 },
    textSec   = { 137, 137, 137 },  -- #898989
    textTri   = { 117, 117, 117 },  -- #757575
    borderG   = { 94, 94, 94 },     -- #5E5E5E
    orange    = { 223, 101, 0 },    -- #DF6500 暖色点缀
    purple    = { 77, 19, 104 },    -- #4D1368 深紫渐变
    errRed    = { 229, 32, 32 },    -- #E52020
    shadow    = { alpha = 0.3, offsetY = 0, feather = 5 }, -- 极弱环境阴影
    radius    = { sm = 1, md = 2 },  -- 极小！工程感
    font      = { body = 14, display = 56 },
}
-- 气质：硬件工程、绿色仅做边框/下划线信号、几乎无圆角
-- 独特：radius 仅 1-2px，全行业最锐利
```

#### B3. Framer — 纯黑虚空

```lua
local Framer = {
    bg        = { 0, 0, 0 },        -- #000000 绝对纯黑
    surface   = { 9, 9, 9 },        -- #090909
    accent    = { 0, 153, 255 },    -- #0099FF 冷电蓝
    text      = { 255, 255, 255 },
    textSec   = { 166, 166, 166 },  -- #A6A6A6
    frosted   = { 255, 255, 255, alpha = 0.1 }, -- 毛玻璃按钮
    frostedH  = { 255, 255, 255, alpha = 0.5 }, -- 毛玻璃悬停
    glowBlue  = { 0, 153, 255, alpha = 0.15 },  -- 蓝色光环
    shadow    = { -- 多层复合阴影
        highlight = { 255,255,255, alpha = 0.1, offsetY = 0.5, feather = 0 },
        ambient   = { 0,0,0, alpha = 0.25, offsetY = 10, feather = 30 },
    },
    radius    = { sm = 8, lg = 10, pill = 100 },
    font      = { body = 16, display = 110, letterSpacing = -5.5 }, -- 极致紧凑标题
}
-- 气质：深空虚空、毛玻璃按钮、冷蓝光环、标题字距 -5.5px
-- 独特：frosted 半透明按钮 + 蓝色 ring shadow
```

---

### C. 明亮极简风（Light Minimal）

适用课程：L3 扁平卡通中的浅色变体、L8 手绘纸质风

#### C1. Apple — 极致克制

```lua
local Apple = {
    bg        = { 255, 255, 255 },  -- #FFFFFF
    surface   = { 245, 245, 247 },  -- #F5F5F7 标志性暖灰
    accent    = { 0, 113, 227 },    -- #0071E3 苹果蓝
    text      = { 29, 29, 31 },     -- #1D1D1F
    textSec   = { 134, 134, 139 },  -- #86868B
    border    = nil,                -- 几乎不用边框
    shadow    = { alpha = 0.04, offsetY = 2, feather = 8 }, -- 极弱！靠毛玻璃
    radius    = { sm = 6, md = 12, lg = 20, pill = 980 },
    font      = { body = 17, display = 96, weight = 600 }, -- 超大标题
}
-- 气质：产品即一切、UI 隐身、超大留白、超大标题
-- 独特：shadow alpha 仅 0.04，全行业最弱
```

#### C2. Stripe — 信任感浅色

```lua
local Stripe = {
    bg        = { 255, 255, 255 },  -- #FFFFFF
    surface   = { 246, 249, 252 },  -- #F6F9FC 冷蓝灰
    accent    = { 99, 91, 255 },    -- #635BFF blurple
    text      = { 66, 71, 112 },    -- #424770 蓝灰文字
    textSec   = { 105, 115, 134 },  -- #697386
    border    = { 228, 232, 237 },  -- #E4E8ED
    shadow    = { -- 双层复合阴影（独特！）
        layer1 = { 50,50,93, alpha = 0.11, offsetY = 1, feather = 3 },
        layer2 = { 0,0,0, alpha = 0.08, offsetY = 1, feather = 1 },
    },
    radius    = { sm = 4, md = 6, lg = 8, xl = 12, pill = 500 },
    font      = { body = 16, display = 80 },
}
-- 气质：金融级信任、蓝灰文字、双层精致阴影
-- 独特：文字色不是黑色，是蓝灰 #424770
```

#### C3. Notion — 温暖米白

```lua
local Notion = {
    bg        = { 255, 255, 255 },  -- #FFFFFF
    sidebar   = { 247, 246, 243 },  -- #F7F6F3 标志性暖米色
    accent    = { 35, 131, 226 },   -- #2383E2 蓝（极少使用）
    text      = { 55, 53, 47 },     -- #37352F 暖黑
    textSec   = { 120, 119, 116 },  -- #787774 暖灰
    -- 9 种块颜色色调（Notion 独特）
    blockColors = {
        red = {255, 226, 221}, blue = {211, 229, 239},
        green = {219, 237, 219}, yellow = {251, 243, 219},
        orange = {250, 222, 201}, purple = {232, 222, 238},
        pink = {245, 224, 233}, gray = {227, 226, 224},
        brown = {238, 224, 218},
    },
    border    = { 233, 233, 231 },  -- #E9E9E7 几乎不可见
    shadow    = { alpha = 0.06, offsetY = 2, feather = 6 }, -- 极弱
    radius    = { sm = 3, md = 4, lg = 6, xl = 8 },  -- 偏小
    font      = { body = 16, title = 40 }, -- 支持 serif/mono 切换
}
-- 气质：纸张般温暖、9 色块系统、几乎无装饰
-- 独特：sidebar 暖米色 #F7F6F3 是灵魂
```

#### C4. Claude — 文学沙龙

```lua
local Claude = {
    bg        = { 245, 244, 237 },  -- #F5F4ED 羊皮纸色
    surface   = { 250, 249, 245 },  -- #FAF9F5 象牙白
    accent    = { 201, 100, 66 },   -- #C96442 赤陶色（反科技！）
    accentLt  = { 217, 119, 87 },   -- #D97757 珊瑚
    text      = { 20, 20, 19 },     -- #141413 暖黑（带橄榄色调）
    textSec   = { 94, 93, 89 },     -- #5E5D59 暖灰
    textTri   = { 135, 134, 127 },  -- #87867F 石灰
    btnBg     = { 232, 230, 220 },  -- #E8E6DC 暖沙
    darkBg    = { 48, 48, 46 },     -- #30302E 暖炭（暗区域用）
    darkDeep  = { 20, 20, 19 },     -- #141413 深暗背景
    border    = { 240, 238, 230 },  -- #F0EEE6 乳白边框
    ring      = { 209, 207, 197 },  -- #D1CFC5 按钮 ring shadow
    errRed    = { 181, 51, 51 },    -- #B53333 温暖深红
    shadow    = nil,                -- 无传统阴影！用 ring-based shadow
    radius    = { sm = 6, md = 10, lg = 20, pill = 999 },
    font      = { body = 16, display = 48 }, -- Serif 标题（独特！）
}
-- 气质：文学温暖、羊皮纸底、赤陶强调、全暖色调无冷灰
-- 独特：ring shadow 代替 box-shadow；serif 字体做标题
```

---

### D. 明亮活力风（Light Vibrant）

适用课程：L3 扁平卡通、LG1 扁平图标

#### D1. Figma — 活力工具

```lua
local Figma = {
    bg        = { 255, 255, 255 },  -- #FFFFFF 营销页
    editorBg  = { 30, 30, 30 },     -- #1E1E1E 编辑器画布
    editorPnl = { 44, 44, 44 },     -- #2C2C2C 编辑器面板
    accent    = { 13, 153, 255 },   -- #0D99FF 蓝
    accentPur = { 151, 71, 255 },   -- #9747FF 紫（组件标识）
    text      = { 0, 0, 0 },
    textSec   = { 100, 100, 100 },
    shadow    = { -- 营销 vs 编辑器双套阴影
        light = { alpha = 0.10, offsetY = 4, feather = 12 },
        dark  = { alpha = 0.30, offsetY = 6, feather = 16 },
    },
    radius    = { editor = 4, sm = 8, md = 12, lg = 16 }, -- 编辑器内 4px
    font      = { editorBody = 11, body = 16, display = 72 },
}
-- 气质：蓝紫双色、编辑器内极紧凑(11px)、营销页极放大(72px)
```

#### D2. Pinterest — 温暖手工

```lua
local Pinterest = {
    bg        = { 255, 255, 255 },
    accent    = { 230, 0, 35 },     -- #E60023 红
    text      = { 33, 25, 34 },     -- #211922 暗梅色文字（独特！）
    textSec   = { 98, 98, 91 },     -- #62625B 暖橄榄灰
    btnSec    = { 229, 229, 224 },  -- #E5E5E0 暖沙按钮
    badge     = { 255, 255, 250, alpha = 0.5 }, -- hsla(60,20%,98%,.5) 暖黄
    border    = { 205, 205, 200 },
    shadow    = { alpha = 0.1, offsetY = 2, feather = 8 },
    radius    = { sm = 8, md = 16, lg = 24, xl = 40, circle = "50%" }, -- 大圆角！
    font      = { body = 16, display = 60, weight = 700 },
}
-- 气质：手工温暖、文字色带梅色调、大圆角、红色信心满满
-- 独特：radius 16-40px，全行业最圆润（非药丸）
```

#### D3. Intercom — 专业对话蓝

```lua
local Intercom = {
    bg        = { 255, 255, 255 },
    sidebar   = { 31, 45, 61 },     -- #1F2D3D 深灰蓝侧栏
    accent    = { 40, 110, 250 },   -- #286EFA 蓝
    accentH   = { 26, 92, 224 },    -- #1A5CE0 悬停
    text      = { 31, 45, 61 },     -- #1F2D3D 深灰蓝
    textSec   = { 99, 110, 124 },   -- #636E7C
    textTri   = { 138, 149, 163 },  -- #8A95A3
    errRed    = { 217, 50, 81 },    -- #D93251
    okGreen   = { 27, 173, 98 },    -- #1BAD62
    warnYel   = { 237, 161, 36 },   -- #EDA124
    border    = { 232, 236, 240 },  -- #E8ECF0
    borderSub = { 243, 245, 247 },  -- #F3F5F7 极淡
    shadow    = { -- 6 级阴影系统（最完整！）
        xs = { alpha = 0.04, offsetY = 1, feather = 2 },
        sm = { alpha = 0.06, offsetY = 2, feather = 4 },
        md = { alpha = 0.08, offsetY = 4, feather = 12 },
        lg = { alpha = 0.10, offsetY = 8, feather = 24 },
        xl = { alpha = 0.12, offsetY = 16, feather = 48 },
        messenger = { alpha = 0.20, offsetY = 8, feather = 48 },
    },
    radius    = { sm = 4, md = 6, lg = 8, xl = 12, xxl = 16, pill = 9999 },
    font      = { micro = 11, caption = 12, body = 14, h1 = 36, display = 48 },
    -- 聊天气泡独特圆角
    bubbleUser = { 16, 16, 4, 16 }, -- 右下角小圆角
    bubbleBot  = { 16, 16, 16, 4 }, -- 左下角小圆角
}
-- 气质：SaaS 专业蓝、6 级阴影体系、聊天气泡非对称圆角
-- 独特：shadow 从 xs 到 messenger 共 6 级，最完整的阴影阶梯
```

---

### E. 品牌强烈风（Brand-Heavy）

适用课程：L4 拟物奇幻、L7 东方美学（配色参考）

#### E1. Tesla — 极致留白

```lua
local Tesla = {
    bg        = { 255, 255, 255 },  -- #FFFFFF
    surfaceAlt= { 244, 244, 244 },  -- #F4F4F4 几乎不可见
    accent    = { 62, 106, 225 },   -- #3E6AE1 唯一的颜色
    text      = { 23, 26, 32 },     -- #171A20 碳黑（蓝底调）
    textSec   = { 57, 60, 65 },     -- #393C41 石墨
    textTri   = { 92, 94, 98 },     -- #5C5E62 锡灰
    textPlh   = { 142, 142, 142 },  -- #8E8E8E 占位
    frost     = { 255, 255, 255, alpha = 0.75 }, -- 导航毛玻璃
    border    = { 238, 238, 238 },  -- #EEEEEE
    shadow    = nil,                -- 完全无阴影、无渐变、无边框
    radius    = { sm = 4, card = 12 }, -- 极少圆角
    font      = { body = 14, display = 40, weight = 500 },
}
-- 气质：产品图即一切、UI 彻底消失、单色蓝CTA、无任何装饰
-- 独特：可能是全行业最极简——零阴影零渐变零纹理
```

#### E2. Coinbase — 金融信赖

```lua
local Coinbase = {
    bg        = { 255, 255, 255 },
    darkBg    = { 10, 11, 13 },     -- #0A0B0D 暗区段
    surface   = { 238, 240, 243 },  -- #EEF0F3 冷灰
    accent    = { 0, 82, 255 },     -- #0052FF 纯蓝
    accentH   = { 87, 139, 250 },   -- #578BFA 悬停蓝
    text      = { 10, 11, 13 },     -- #0A0B0D
    darkCard  = { 40, 43, 49 },     -- #282B31
    border    = { 91, 97, 110, alpha = 0.2 },
    shadow    = nil,                -- 靠深浅色段对比建立深度
    radius    = { btn = 56, pill = 100000 }, -- 巨大药丸
    font      = { body = 16, display = 80 }, -- 4 套专用字体
}
-- 气质：金融专业、蓝白双色、56px 药丸按钮、深浅色段交替
```

#### E3. Supabase — 开发者暗绿

```lua
local Supabase = {
    bg        = { 23, 23, 23 },     -- #171717 非纯黑
    deepBg    = { 15, 15, 15 },     -- #0F0F0F 最深表面
    accent    = { 62, 207, 142 },   -- #3ECF8E 翡翠绿
    accentLnk = { 0, 197, 115 },    -- #00C573 链接绿
    accentBdr = { 62, 207, 142, alpha = 0.3 }, -- 绿色边框
    text      = { 250, 250, 250 },  -- #FAFAFA
    textSec   = { 137, 137, 137 },  -- #898989
    border    = { 46, 46, 46 },     -- #2E2E2E
    borderMid = { 54, 54, 54 },     -- #363636
    glass     = { 41, 41, 41, alpha = 0.84 }, -- 毛玻璃暗面
    violet    = { 139, 92, 246 },   -- HSL(251,63%,63%) 紫色点缀
    shadow    = nil,                -- 几乎无阴影，靠边框分层
    radius    = { sm = 6, pill = 9999 },
    font      = { body = 14, display = 48 },
}
-- 气质：终端编辑器进化版、HSL 色彩令牌系统、翡翠绿仅做标识
```

#### E4. Sentry — 开发者暗粉

```lua
local Sentry = {
    bg        = { 29, 20, 46 },     -- #1D1428 深紫
    surface   = { 43, 34, 63 },     -- #2B223F
    accent    = { 248, 132, 163 },  -- #F884A3 粉色（独特！）
    accentSec = { 191, 119, 246 },  -- #BF77F6 紫
    text      = { 255, 255, 255 },
    textSec   = { 180, 170, 200 },
    okGreen   = { 57, 219, 128 },   -- #39DB80
    warnYel   = { 255, 201, 78 },   -- #FFC94E
    errRed    = { 255, 106, 106 },  -- #FF6A6A
    border    = { 65, 55, 90 },
    shadow    = { alpha = 0.3, offsetY = 6, feather = 16 },
    radius    = { sm = 4, md = 8, lg = 12 },
    font      = { body = 14, display = 56 },
}
-- 气质：暗紫底+粉色强调（极罕见配色）、开发者工具感
```

#### E5. Tesla Dark / SpaceX — 碳纤维暗

```lua
local SpaceXDark = {
    bg        = { 23, 26, 32 },     -- #171A20 碳暗（Tesla 暗面）
    surface   = { 30, 33, 40 },
    accent    = { 62, 106, 225 },   -- #3E6AE1 同 Tesla
    text      = { 255, 255, 255 },
    textSec   = { 142, 142, 142 },
    frost     = { 255, 255, 255, alpha = 0.75 },
    border    = { 60, 60, 65 },
    shadow    = nil,
    radius    = { sm = 4 },
    font      = { body = 14, display = 40 },
}
-- 气质：碳纤维质感、无装饰的工程美学、Tesla 暗色变体
```

---

### 风格预设速查表

| 预设 | 底色 | 强调色 | 阴影强度 | 圆角 | 适用课程 |
|------|------|--------|---------|------|---------|
| **Linear** | 深海军蓝 | 靛紫 | 中 | 4-12 | L1/L2 深色科技 |
| **Raycast** | 近黑 | 珊瑚红 | 中+毛玻璃 | 4-12 | L1/L2 |
| **Cursor** | IDE暗 | 淡紫 | 弱(靠边框) | 3-8 | L1/L2 |
| **Vercel** | 纯黑 | 白+青 | 无(靠边框) | 4-16 | L5 赛博 |
| **Superhuman** | 深空蓝 | 紫罗兰+辉光 | 中+紫glow | 4-16 | L5 赛博 |
| **Warp** | 温暖近黑 | 无 | 极弱 | 6-50 | L7 东方/L8 手绘 |
| **Spotify** | 极暗 | 绿 | 极重 | 2-9999 | L3-03 音游 |
| **NVIDIA** | 纯黑 | 绿边框 | 极弱 | 1-2 | L5 赛博 |
| **Framer** | 纯黑虚空 | 冷电蓝 | 多层复合 | 8-100 | L5 赛博 |
| **Apple** | 白 | 蓝 | 极弱0.04 | 6-980 | L3 扁平浅色 |
| **Stripe** | 白 | blurple | 双层精致 | 4-500 | L3 扁平浅色 |
| **Notion** | 暖米白 | 蓝(极少) | 极弱 | 3-8 | L8 纸质 |
| **Claude** | 羊皮纸 | 赤陶 | ring-based | 6-999 | L7 东方/L8 手绘 |
| **Figma** | 白/编辑器暗 | 蓝+紫 | 双套 | 4-16 | L3 扁平 |
| **Pinterest** | 白 | 红 | 弱 | 8-40 | L3-01 糖果 |
| **Intercom** | 白 | 蓝 | 6级阶梯 | 4-9999 | L2 卡片/输入框 |
| **Tesla** | 白 | 蓝(唯一) | 零 | 4-12 | 极简参考 |
| **Coinbase** | 白/暗交替 | 纯蓝 | 靠对比 | 56-100000 | 金融风参考 |
| **Supabase** | 温黑 | 翡翠绿 | 无(靠边框) | 6-9999 | L5 赛博 |
| **Sentry** | 深紫 | 粉色 | 中 | 4-12 | L5 赛博(独特配色) |
| **SpaceX Dark** | 碳暗 | 蓝 | 零 | 4 | L4 拟物工程 |

### 关键设计洞察

**阴影哲学的三大流派**：
1. **重阴影派**（Spotify alpha=0.5）：暗底 + 重投影 = 剧院感
2. **边框代替派**（Vercel/Supabase/NVIDIA）：零阴影，靠边框亮度递增分层
3. **ring-based 派**（Claude）：`0 0 0 1px` 线环代替扩散阴影 = 纸质触感

**圆角的性格光谱**：
- 1-2px（NVIDIA）= 硬件/工程/锐利
- 3-6px（Cursor/Notion）= 工具/紧凑/功能性
- 8-12px（Linear/Stripe）= 商业/专业/平衡
- 16-40px（Pinterest）= 温暖/手工/亲和
- 500-9999px（Spotify/Coinbase）= 药丸按钮/触控优化

**暗色背景的温度**：
- 冷黑：`#000000`（Vercel/NVIDIA/Framer）= 科技/硬核
- 中性暗：`#121212-#1E1E1E`（Spotify/Cursor）= 沉浸/聚焦
- 暖黑：`#1A1A2E`（Linear/Superhuman）= 精致/奢华
- 篝火暗：自然暖黑（Warp）= 温暖/人文
