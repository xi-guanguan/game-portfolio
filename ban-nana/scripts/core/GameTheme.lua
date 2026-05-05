-- core/GameTheme.lua — 全局色彩系统与视觉常量
local M = {}

-- ══ GameTheme 色板（spec 设计语言对齐） ══
M.bg          = {245, 230, 200}      -- 暖沙米底色
M.grass       = {126, 200, 80}       -- 明快草绿
M.surface     = {255, 255, 255}      -- 纯白容器
M.textPrimary = {74, 53, 88}         -- 紫棕文字
M.accent      = {255, 215, 0}        -- 香蕉黄强调
M.furniture   = {200, 137, 154}      -- 粉紫玫瑰
M.soil        = {139, 111, 71}       -- 泥土棕
M.btnGreen    = {108, 198, 68}       -- 按钮绿

-- ══ 天空渐变 ══
M.skyTop    = {170, 215, 255}
M.skyBottom = {230, 242, 255}

-- ══ HUD 常量 ══
M.SAFE_TOP   = 16
M.SAFE_RIGHT = 80

-- ══ 工具 ══
function M.rgba(c, a)
    return nvgRGBA(c[1], c[2], c[3], a or 255)
end

return M
