# 字体使用规范

> 本文档是**踩云之上**项目的字体使用规范，所有新增文本渲染必须遵循此规范。

---

## 字体清单

| NanoVG 名称 | 文件 | 字体全名 | 用途 | 授权 |
|------------|------|---------|------|------|
| `"body"` | `Fonts/LXGWWenKai-Regular.ttf` | 霞鹜文楷 Regular | 正文、UI 标签、数据文本 | SIL OFL 1.1 (免费商用) |
| `"title"` | `Fonts/LXGWWenKai-Bold.ttf` | 霞鹜文楷 Medium | 标题、分数、强调文本 | SIL OFL 1.1 (免费商用) |
| `"xiaokai"` | `Fonts/SlideYouRan.ttf` | 演示悠然小楷 | 游戏名称、装饰性大标题 | 免费商用 (作者声明) |
| `"sans"` | `Fonts/MiSans-Regular.ttf` | MiSans Regular | 保留 fallback，不主动使用 | 免费商用 |

### 字体来源

- **霞鹜文楷** — https://github.com/lxgw/LxgwWenKai (SIL OFL 1.1)
- **演示悠然小楷** — https://github.com/FWHP-Enfun/Slide-Font (免费商用)
- **MiSans** — 引擎内置

---

## 使用场景速查

| 场景 | 字体 | 示例 |
|------|------|------|
| 游戏主标题 "踩云之上" | `xiaokai` | 开始画面大字 |
| 面板标题（设置、排行榜） | `title` | "设 置"、"排 行 榜" |
| 实时分数（大数字） | `title` | 游戏中顶部分数、结算分数 |
| 弹分特效 (+100) | `title` | 踩云得分弹出 |
| 新纪录徽章 | `title` | "新纪录!" |
| 正文/标签 | `body` | "点击屏幕开始"、"音 效"、高度文本 |
| 表格数据（排行榜列表） | `body` | 玩家名、排名数字 |
| 提示/小字 | `body` | "最高分: 1234" |

---

## 初始化代码

字体在 `main.lua` 的 `Start()` 函数中一次性注册：

```lua
-- Load fonts (只在 Start 中调用一次，不要每帧调用！)
fontSans    = nvgCreateFont(vg, "sans",    "Fonts/MiSans-Regular.ttf")
fontBody    = nvgCreateFont(vg, "body",    "Fonts/LXGWWenKai-Regular.ttf")
fontTitle   = nvgCreateFont(vg, "title",   "Fonts/LXGWWenKai-Bold.ttf")
fontXiaoKai = nvgCreateFont(vg, "xiaokai", "Fonts/SlideYouRan.ttf")
```

> **注意**: `nvgCreateFont` 只能调用一次，重复调用会显存泄漏。

---

## 使用规则

### 1. 根据内容选择字体

```lua
-- 装饰性大标题
nvgFontFace(vg, "xiaokai")
nvgFontSize(vg, 42)
nvgText(vg, x, y, "踩云之上", nil)

-- 分数/强调
nvgFontFace(vg, "title")
nvgFontSize(vg, 44)
nvgText(vg, x, y, "1234", nil)

-- 正文/标签
nvgFontFace(vg, "body")
nvgFontSize(vg, 16)
nvgText(vg, x, y, "高度 52.3m", nil)
```

### 2. 切换字体后记得切回

在同一个绘制函数中如果临时切了字体，画完之后要切回默认字体，
避免影响后续文本：

```lua
-- 画标题
nvgFontFace(vg, "xiaokai")
nvgText(vg, x, y, "踩云之上", nil)

-- 画完切回正文
nvgFontFace(vg, "body")
nvgText(vg, x, y, "点击屏幕开始", nil)
```

### 3. 不要使用 "sans"

`"sans"` (MiSans) 仅作为历史兼容保留。新增文本一律使用
`"body"` / `"title"` / `"xiaokai"`。

### 4. 子模块无需重新注册

`settings.lua`、`leaderboard.lua` 等子模块共享同一个 NanoVG 上下文，
字体在 `main.lua` 中注册后全局可用，直接 `nvgFontFace(v, "body")` 即可。

---

## 推荐字号

| 用途 | 字号 | 字体 |
|------|------|------|
| 游戏标题 | 42 | xiaokai |
| 面板标题 | 24-26 | title |
| 实时大分数 | 44 | title |
| 结算大分数 | 48 | title |
| 弹分特效 | 18 | title |
| 正文标签 | 16-18 | body |
| 小字提示 | 13-14 | body |
| 数值/数据 | 15-16 | body |

---

## 新增字体流程

如果将来需要添加新字体：

1. 将 `.ttf` 文件放入 `assets/Fonts/` 目录
2. 在 `main.lua` 的 `Start()` 函数中添加 `nvgCreateFont(vg, "name", "Fonts/xxx.ttf")`
3. 在文件顶部添加 `local fontXxx = -1` 变量
4. 更新本文档的字体清单和使用场景表
5. **确保字体授权允许商用**
