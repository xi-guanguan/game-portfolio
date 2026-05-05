# 九宫格（9-Slice）边框纹饰使用指南

## 什么是九宫格？

九宫格（9-Slice / 9-Patch）是一种 UI 纹理拉伸技术，将一张图片分成 9 个区域：

```
┌────────┬────────────────┬────────┐
│  左上  │       上       │  右上  │  ← 角落区域：不拉伸
├────────┼────────────────┼────────┤
│   左   │      中心      │   右   │  ← 左右边：垂直拉伸
├────────┼────────────────┼────────┤
│  左下  │       下       │  右下  │     上下边：水平拉伸
└────────┴────────────────┴────────┘     中心：双向拉伸
```

**优势**：一张 256x256 的边框纹理可以无损地应用到任意大小的按钮、面板、卡片上，角落的装饰花纹始终保持原样，不会因为拉伸而变形。

---

## 素材清单

### 原始完整边框（可直接用于九宫格渲染）

| 文件名 | 尺寸 | 用途 |
|--------|------|------|
| `image/九宫格_普通按钮边框_20260402132349.png` | 256x256 | 按钮边框 A（水墨风格） |
| `image/九宫格_普通按钮边框_20260402134133.png` | 256x256 | 按钮边框 B（水墨风格） |

> 切割后的单独切片在 `image/九宫格切片/` 目录下，共 18 个文件（每种边框 9 片）。
> 如果使用 UrhoX UI 的内置九宫格渲染，**直接用原始完整图片即可**，不需要手动使用切片。

### 切片参数

所有边框统一使用 **64px** 的边距（margin）：

```
原图 256 x 256

  64px      128px      64px
┌──────┬──────────────┬──────┐
│      │              │      │ 64px
├──────┼──────────────┼──────┤
│      │              │      │
│      │    中心区    │      │ 128px
│      │              │      │
├──────┼──────────────┼──────┤
│      │              │      │ 64px
└──────┴──────────────┴──────┘
```

---

## 使用方法

### 方法一：UrhoX UI 内置九宫格（推荐）

UrhoX UI 系统原生支持九宫格渲染，**直接使用完整原图**，引擎会自动处理拉伸：

```lua
local UI = require("urhox-libs/UI")

-- 初始化 UI
UI.Init({
    fonts = {
        { family = "sans", weights = { normal = "Fonts/MiSans-Regular.ttf" } }
    },
    scale = UI.Scale.DEFAULT,
})
```

#### 按钮示例

```lua
UI.Button {
    text = "开始修炼",
    width = 200, height = 60,
    backgroundImage = "image/九宫格_普通按钮边框_20260402132349.png",
    backgroundFit = "sliced",
    backgroundSlice = {64, 64, 64, 64},  -- {上, 右, 下, 左}
    onClick = function(self)
        print("点击了按钮")
    end,
}
```

#### 面板示例

```lua
UI.Panel {
    width = 400, height = 300,
    backgroundImage = "image/九宫格_普通按钮边框_20260402134133.png",
    backgroundFit = "sliced",
    backgroundSlice = {64, 64, 64, 64},
    padding = 20,
    children = {
        UI.Label { text = "灵宠信息", fontSize = 20 },
        UI.Label { text = "名称：小白", fontSize = 16 },
    }
}
```

#### 不同大小的按钮复用同一张图

```lua
-- 小按钮
UI.Button {
    text = "确定",
    width = 120, height = 50,
    backgroundImage = "image/九宫格_普通按钮边框_20260402132349.png",
    backgroundFit = "sliced",
    backgroundSlice = {64, 64, 64, 64},
}

-- 中等按钮
UI.Button {
    text = "进入副本",
    width = 240, height = 60,
    backgroundImage = "image/九宫格_普通按钮边框_20260402132349.png",
    backgroundFit = "sliced",
    backgroundSlice = {64, 64, 64, 64},
}

-- 大按钮
UI.Button {
    text = "突破瓶颈·化神期",
    width = 360, height = 80,
    backgroundImage = "image/九宫格_普通按钮边框_20260402132349.png",
    backgroundFit = "sliced",
    backgroundSlice = {64, 64, 64, 64},
}
```

### 方法二：NanoVG 手动绘制切片

如果不使用 UI 库，而是直接用 NanoVG 渲染，可以使用切好的 9 张子图手动拼接：

```lua
-- 加载切片（在 Start() 中执行，只加载一次）
local slices = {}
local names = {"左上", "上", "右上", "左", "中", "右", "左下", "下", "右下"}
for _, name in ipairs(names) do
    slices[name] = nvgCreateImage(vg, "image/九宫格切片/按钮边框A_" .. name .. ".png", 0)
end

-- 绘制九宫格（在 NanoVGRender 事件中调用）
function DrawNineSlice(x, y, w, h, margin)
    local m = margin  -- 64
    local cw = w - m * 2  -- 中间宽度
    local ch = h - m * 2  -- 中间高度

    -- 四个角落（不拉伸）
    DrawImage(slices["左上"], x,         y,         m,  m)
    DrawImage(slices["右上"], x + w - m, y,         m,  m)
    DrawImage(slices["左下"], x,         y + h - m, m,  m)
    DrawImage(slices["右下"], x + w - m, y + h - m, m,  m)

    -- 四条边（单方向拉伸）
    DrawImage(slices["上"], x + m,     y,         cw, m)
    DrawImage(slices["下"], x + m,     y + h - m, cw, m)
    DrawImage(slices["左"], x,         y + m,     m,  ch)
    DrawImage(slices["右"], x + w - m, y + m,     m,  ch)

    -- 中心（双向拉伸）
    DrawImage(slices["中"], x + m,     y + m,     cw, ch)
end

function DrawImage(imgHandle, x, y, w, h)
    local paint = nvgImagePattern(vg, x, y, w, h, 0, imgHandle, 1.0)
    nvgBeginPath(vg)
    nvgRect(vg, x, y, w, h)
    nvgFillPaint(vg, paint)
    nvgFill(vg)
end
```

---

## backgroundSlice 参数说明

```lua
backgroundSlice = {上, 右, 下, 左}
```

顺序与 CSS 的 `border` 简写一致（顺时针：上 → 右 → 下 → 左）。

| 参数 | 含义 | 本套素材的值 |
|------|------|-------------|
| 上   | 顶部不拉伸区域的高度 | 64 |
| 右   | 右侧不拉伸区域的宽度 | 64 |
| 下   | 底部不拉伸区域的高度 | 64 |
| 左   | 左侧不拉伸区域的宽度 | 64 |

**注意事项**：
- 组件的宽高应 **大于** slice 值的两倍（即 > 128px），否则角落区域会重叠
- 如果按钮很小，可以适当缩小 slice 值（如 `{32, 32, 32, 32}`），但角落纹饰会被裁切

---

## 切片文件一览

`assets/image/九宫格切片/` 目录下：

| 文件名 | 尺寸 | 区域 |
|--------|------|------|
| `按钮边框A_左上.png` | 64x64 | 左上角 |
| `按钮边框A_上.png` | 128x64 | 上边 |
| `按钮边框A_右上.png` | 64x64 | 右上角 |
| `按钮边框A_左.png` | 64x128 | 左边 |
| `按钮边框A_中.png` | 128x128 | 中心 |
| `按钮边框A_右.png` | 64x128 | 右边 |
| `按钮边框A_左下.png` | 64x64 | 左下角 |
| `按钮边框A_下.png` | 128x64 | 下边 |
| `按钮边框A_右下.png` | 64x64 | 右下角 |

边框 B 的命名规则相同，前缀为 `按钮边框B_`。

---

## 快速上手模板

复制以下代码即可在游戏中使用九宫格边框：

```lua
local UI = require("urhox-libs/UI")

UI.Init({
    fonts = {
        { family = "sans", weights = { normal = "Fonts/MiSans-Regular.ttf" } }
    },
    scale = UI.Scale.DEFAULT,
})

local BORDER_A = "image/九宫格_普通按钮边框_20260402132349.png"
local BORDER_B = "image/九宫格_普通按钮边框_20260402134133.png"
local SLICE = {64, 64, 64, 64}

local root = UI.Panel {
    width = "100%", height = "100%",
    justifyContent = "center",
    alignItems = "center",
    gap = 16,
    children = {
        -- 使用边框 A 的面板
        UI.Panel {
            width = 320, height = 200,
            backgroundImage = BORDER_A,
            backgroundFit = "sliced",
            backgroundSlice = SLICE,
            padding = 24,
            justifyContent = "center",
            alignItems = "center",
            children = {
                UI.Label { text = "修仙世界", fontSize = 24 },
            }
        },
        -- 使用边框 B 的按钮
        UI.Button {
            text = "开始游戏",
            width = 200, height = 60,
            backgroundImage = BORDER_B,
            backgroundFit = "sliced",
            backgroundSlice = SLICE,
            onClick = function(self)
                print("游戏开始！")
            end,
        },
    }
}

UI.SetRoot(root)
```
