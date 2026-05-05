-- lib/textures.lua — 材质纹理毕业函数库
-- 准入标准: 课题总分 >= 4.50/5 (8维度截图验证)
-- 已收录课题: L4-01(4.52), L4-02(4.50)

local M = {}

--- 确定性伪随机 hash 函数
--- 不依赖 math.random，帧间结果一致，适合程序化纹理
--- @param x number 整数种子
--- @return number [0,1) 浮点伪随机数
--- [L4-01] 引入，解决 math.random 每帧闪烁问题
function M.hash(x)
    local h = x * 374761393
    h = ((h >> 16) ~ h) * 668265263
    h = ((h >> 16) ~ h)
    return (h % 1000) / 1000
end

--- 羊皮纸纤维纹理
--- @param ctx any NanoVG上下文
--- @param x number 区域左边界
--- @param y number 区域上边界
--- @param w number 区域宽度
--- @param h number 区域高度
--- [L4-02] strokeWidth=1.0 (R7=0.7不可见，R8=1.0验证通过)
--- [L4-02] alpha 45~70 (R1=15完全不可见)
--- [L4-02] 间距2.8px (R7=3.5太稀疏)
function M.drawParchmentFibers(ctx, x, y, w, h)
    local hash = M.hash
    nvgStrokeWidth(ctx, 1.0)
    for i = 1, math.floor(h / 3) do
        local fy = y + i * 2.8 + hash(i * 37 + 3) * 2.5
        local startX = x + hash(i * 53) * w * 0.08
        local endX = x + w * (0.35 + hash(i * 71) * 0.65)
        nvgBeginPath(ctx)
        nvgMoveTo(ctx, startX, fy)
        for dx = startX, endX, 6 do
            nvgLineTo(ctx, dx, fy + (hash(math.floor(dx) * 11 + i) - 0.5) * 2.2)
        end
        nvgStrokeColor(ctx, nvgRGBA(140, 118, 78, 45 + math.floor(hash(i * 91) * 25)))
        nvgStroke(ctx)
    end
end

--- 老化狐斑 (Foxing Spots)
--- @param ctx any NanoVG上下文
--- @param x number 区域左边界
--- @param y number 区域上边界
--- @param w number 区域宽度
--- @param h number 区域高度
--- @param count? number 斑点数量(默认12)
--- [L4-02] 外层椭圆RadialGradient(alpha 50->0) + 内层实心(alpha 65)
function M.drawFoxingSpots(ctx, x, y, w, h, count)
    local hash = M.hash
    count = count or 12
    for i = 1, count do
        local fx = x + w * 0.1 + hash(i * 401 + 7) * w * 0.8
        local fy = y + h * 0.1 + hash(i * 421 + 13) * h * 0.8
        local fr = 3 + hash(i * 443 + 19) * 8
        nvgBeginPath(ctx)
        nvgEllipse(ctx, fx, fy, fr * 2.0, fr * 1.4)
        nvgFillPaint(ctx, nvgRadialGradient(ctx, fx, fy, fr * 0.2, fr * 2.0,
            nvgRGBA(135, 95, 45, 50), nvgRGBA(135, 95, 45, 0)))
        nvgFill(ctx)
        nvgBeginPath(ctx)
        nvgEllipse(ctx, fx, fy, fr * 0.7, fr * 0.5)
        nvgFillColor(ctx, nvgRGBA(120, 80, 30, 65))
        nvgFill(ctx)
    end
end

--- 皮革颗粒噪点
--- @param ctx any NanoVG上下文
--- @param x number 区域左边界
--- @param y number 区域上边界
--- @param w number 区域宽度
--- @param h number 区域高度
--- @param density? number 除数因子(默认60，越小越密)
--- [L4-01] 基础版density=90
--- [L4-02] R6提高到60，视觉密度提升50%
function M.drawLeatherGrain(ctx, x, y, w, h, density)
    local hash = M.hash
    density = density or 60
    local dotCount = math.floor(w * h / density)
    for i = 1, dotCount do
        local dx = x + hash(i * 73 + 1) * w
        local dy = y + hash(i * 97 + 2) * h
        local dr = 0.5 + hash(i * 131 + 3) * 0.7
        nvgBeginPath(ctx)
        nvgCircle(ctx, dx, dy, dr)
        nvgFillColor(ctx, nvgRGBA(25, 12, 4, 50 + math.floor(hash(i * 151) * 25)))
        nvgFill(ctx)
    end
end

--- 皮革划痕线
--- @param ctx any NanoVG上下文
--- @param x number 区域左边界
--- @param y number 区域上边界
--- @param w number 区域宽度
--- @param h number 区域高度
--- @param count? number 划痕数量(默认18)
--- [L4-02] R8引入，alpha 35~60，长度8~26px
function M.drawLeatherScratches(ctx, x, y, w, h, count)
    local hash = M.hash
    count = count or 18
    for i = 1, count do
        local sx = x + hash(i * 281 + 11) * w
        local sy = y + hash(i * 283 + 13) * h
        local sLen = 8 + hash(i * 293 + 17) * 18
        local sAngle = hash(i * 307 + 19) * math.pi
        local ex = sx + math.cos(sAngle) * sLen
        local ey = sy + math.sin(sAngle) * sLen
        nvgBeginPath(ctx)
        nvgMoveTo(ctx, sx, sy)
        nvgLineTo(ctx, ex, ey)
        nvgStrokeColor(ctx, nvgRGBA(25, 12, 4, 35 + math.floor(hash(i * 311) * 25)))
        nvgStrokeWidth(ctx, 0.3 + hash(i * 317) * 0.4)
        nvgStroke(ctx)
    end
end

return M
