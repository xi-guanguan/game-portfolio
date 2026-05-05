-- ============================================================================
-- BattleTextFX - 判定文字特效系统（从零重写）
-- 所有文字在判定线中心生成 → 放大 → 停留 → 抛射/淡出
-- Perfect/Hit: 中心放大 → 停留(无颤抖) → 向外抛射 → 碎裂消失
-- Miss:        中心放大 → 停留(微颤抖) → 原地淡出(无抛射/无碎裂)
-- ============================================================================

local BattleTextFX = {}
local FSC = require("core.FontStyleConfig")
FSC.Register("battle.judgment", "fun", 26)

---@type table[]
local effects_ = {}

-- ============================================================================
-- 固定参数（不可动态调整）
-- ============================================================================
local SCALE_UP_DUR = 0.10      -- 中心放大时长（0→1倍，纯线性）
local STAY_DUR     = 0.10      -- 中心停留时长
local FLY_DUR      = 0.60      -- 抛射/淡出时长（飞得远一点）

-- Miss 颤抖参数
local MISS_TREMBLE_X    = 1.2   -- X幅度(px)
local MISS_TREMBLE_Y    = 0.8   -- Y幅度(px)
local MISS_TREMBLE_FREQ = 30    -- 频率(Hz)

-- Perfect/Hit 斜抛运动参数
local FLY_SPEED_MIN  = 240     -- 初速度下限(px/s)
local FLY_SPEED_MAX  = 380     -- 初速度上限(px/s)
local FLY_ANGLE_MIN  = 30      -- 抛射角度下限(度，从水平向上)
local FLY_ANGLE_MAX  = 75      -- 抛射角度上限(度)
local FLY_GRAVITY    = 420     -- 文字抛射重力(px/s²，将文字拉回下方)

-- 碎裂参数
local SHATTER_FLY_FRAC = 0.85  -- 飞行85%路程后碎裂
local SHATTER_DUR      = 0.40  -- 碎片存活时间
local DEBRIS_GRAVITY   = 480   -- 碎片重力

-- ============================================================================
-- 颜色预设
-- ============================================================================
local COLORS = {
    PERFECT = { 255, 215,   0 },
    GOOD    = { 100, 220, 100 },
    MISS    = { 255,  68,  68 },
    COMBO   = { 255, 200,  80 },
    DEFAULT = { 220, 220, 255 },
}

local function detectColor(text)
    if text:find("PERFECT") or text:find("完美") then return COLORS.PERFECT end
    if text:find("GOOD")    or text:find("命中") then return COLORS.GOOD    end
    if text:find("MISS")    or text:find("失误") then return COLORS.MISS    end
    if text:find("COMBO")   or text:find("连击") then return COLORS.COMBO   end
    return COLORS.DEFAULT
end

-- ============================================================================
-- COMBO 彩虹调色板（8种鲜艳色，不含纯黑白，与PERFECT金色区分）
-- ============================================================================
local COMBO_RAINBOW_POOL = {
    { 255,  60,  90 },  -- 玫红
    { 255, 140,  30 },  -- 橙
    {  50, 210,  80 },  -- 翠绿
    {  30, 180, 255 },  -- 天蓝
    { 160,  80, 255 },  -- 紫
    { 255,  80, 200 },  -- 粉紫
    {   0, 220, 200 },  -- 青
    { 255, 230,  50 },  -- 柠黄
}

--- 从8色池中随机抽5个用于COMBO字母
local function shuffleComboRainbow()
    local pool = {}
    for i = 1, #COMBO_RAINBOW_POOL do pool[i] = COMBO_RAINBOW_POOL[i] end
    for i = #pool, 2, -1 do
        local j = math.random(1, i)
        pool[i], pool[j] = pool[j], pool[i]
    end
    local result = {}
    for i = 1, 5 do result[i] = pool[i] end
    return result
end

-- ============================================================================
-- UTF-8 字符拆分（碎裂用）
-- ============================================================================
local function utf8Chars(str)
    local chars = {}
    local i = 1
    local len = #str
    while i <= len do
        local b = str:byte(i)
        local cLen = 1
        if b >= 0xF0 then     cLen = 4
        elseif b >= 0xE0 then cLen = 3
        elseif b >= 0xC0 then cLen = 2
        end
        chars[#chars + 1] = str:sub(i, i + cLen - 1)
        i = i + cLen
    end
    return chars
end

--- 将文字拆成 2-3 块
local function splitChunks(text)
    local chars = utf8Chars(text)
    local n = #chars
    if n <= 1 then return { text } end
    if n <= 3 then
        local mid = math.ceil(n / 2)
        local c1, c2 = {}, {}
        for i = 1, mid     do c1[#c1 + 1] = chars[i] end
        for i = mid + 1, n do c2[#c2 + 1] = chars[i] end
        return { table.concat(c1), table.concat(c2) }
    end
    local s1 = math.ceil(n / 3)
    local s2 = math.ceil(2 * n / 3)
    local c1, c2, c3 = {}, {}, {}
    for i = 1,      s1 do c1[#c1 + 1] = chars[i] end
    for i = s1 + 1, s2 do c2[#c2 + 1] = chars[i] end
    for i = s2 + 1, n  do c3[#c3 + 1] = chars[i] end
    return { table.concat(c1), table.concat(c2), table.concat(c3) }
end

-- ============================================================================
-- API: Spawn
-- ============================================================================

--- 生成判定文字特效
---@param text string   显示文字（PERFECT / GOOD / MISS 等）
---@param tx number     判定线 X 坐标（绝对）
---@param ty number     判定线 Y 坐标（绝对）
---@param opts table|nil { color={r,g,b}, fontSize=number }
function BattleTextFX.Spawn(text, tx, ty, opts)
    opts = opts or {}
    local color = opts.color or detectColor(text)
    local fontSize = opts.fontSize or 20

    local isMiss = (text:find("MISS") ~= nil)

    -- Perfect/Hit: 斜抛运动（随机角度10-75度向上，左右随机）
    local flyVx = 0
    local flyVy = 0
    if not isMiss then
        local signX = math.random() > 0.5 and 1 or -1
        local speed = FLY_SPEED_MIN + math.random() * (FLY_SPEED_MAX - FLY_SPEED_MIN)
        local angleDeg = FLY_ANGLE_MIN + math.random() * (FLY_ANGLE_MAX - FLY_ANGLE_MIN)
        local angleRad = math.rad(angleDeg)
        flyVx = signX * speed * math.cos(angleRad)   -- 水平分量，左右随机
        flyVy = -speed * math.sin(angleRad)           -- 向上为负（屏幕坐标）
    end

    -- COMBO文字：数字金色 + "COMBO"字母彩虹
    local isCombo = (text:find("COMBO") ~= nil)
    local comboRainbow = nil
    local comboLetterStart = nil  -- "COMBO"在文本中的起始byte位置
    if isCombo then
        comboRainbow = shuffleComboRainbow()
        comboLetterStart = text:find("COMBO")
    end

    -- 发光强度：10+combo开始，COMBO是PERFECT的2倍，上限combo=50
    local comboCount = opts.comboCount or 0
    local isPerfect = (text:find("PERFECT") ~= nil)
    local glowIntensity = 0
    if comboCount >= 10 and (isPerfect or isCombo) then
        local t = math.min((comboCount - 10) / 40, 1.0)  -- 10→50线性, 50封顶
        -- 二次曲线让高combo差异更明显
        t = t * t * 0.6 + t * 0.4  -- 混合线性+二次，低combo也有效果
        glowIntensity = isCombo and (t * 2.0) or t
        glowIntensity = math.min(glowIntensity, 2.0)
    end

    -- 预生成逐字符泛光形状配置（Spawn时确定，不每帧随机）
    -- 混合形状：pill/circle/diamond/hexagon，打破重复排列消除马赛克
    local charGlowShapes = nil
    if glowIntensity > 0 then
        local shapePool = { "pill", "circle", "diamond", "hexagon" }
        charGlowShapes = {}
        for ci = 1, #text do
            charGlowShapes[ci] = {
                shape  = shapePool[math.random(#shapePool)],
                scaleX = 0.9 + math.random() * 0.3,    -- 0.9~1.2
                scaleY = 0.85 + math.random() * 0.3,   -- 0.85~1.15
                offX   = (math.random() - 0.5) * 2.5,  -- ±1.25px
                offY   = (math.random() - 0.5) * 2,    -- ±1px
            }
        end
    end

    effects_[#effects_ + 1] = {
        text     = text,
        color    = { color[1], color[2], color[3] },
        fontSize = fontSize,
        isMiss   = isMiss,
        isPerfect = isPerfect,
        isCombo  = isCombo,
        comboRainbow = comboRainbow,
        comboLetterStart = comboLetterStart,
        comboCount = comboCount,
        glowIntensity = glowIntensity,
        charGlowShapes = charGlowShapes,
        spawnTime = os.clock(),
        -- 判定线中心坐标（固定锚点）
        tx = tx, ty = ty,
        -- 斜抛运动初速度（仅 Perfect/Hit 有值）
        flyVx = flyVx,
        flyVy = flyVy,
        -- 生命周期
        age = 0,
        totalLife = SCALE_UP_DUR + STAY_DUR + FLY_DUR,
        -- 碎裂状态
        shattered = false,
        chunks = nil,
        debris = nil,
    }
end

-- ============================================================================
-- API: Update
-- ============================================================================
function BattleTextFX.Update(dt)
    local i = 1
    while i <= #effects_ do
        local e = effects_[i]
        e.age = e.age + dt

        -- 碎裂碎片物理更新
        if e.chunks then
            for _, c in ipairs(e.chunks) do
                c.vy    = c.vy + DEBRIS_GRAVITY * dt
                c.x     = c.x  + c.vx * dt
                c.y     = c.y  + c.vy * dt
                c.rot   = c.rot + c.rotSpd * dt
            end
        end
        if e.debris then
            for _, d in ipairs(e.debris) do
                d.vy    = d.vy + DEBRIS_GRAVITY * dt
                d.x     = d.x  + d.vx * dt
                d.y     = d.y  + d.vy * dt
                d.rot   = d.rot + d.rotSpd * dt
            end
        end

        -- Perfect/Hit: 飞行60%时触发一次碎裂
        if not e.isMiss and not e.shattered then
            local flyStart = SCALE_UP_DUR + STAY_DUR
            if e.age > flyStart then
                local flyT = (e.age - flyStart) / FLY_DUR
                if flyT >= SHATTER_FLY_FRAC then
                    e.shattered = true
                    -- 碎裂时的文字位置（抛物线解析式）
                    local shatterTime = FLY_DUR * SHATTER_FLY_FRAC
                    local shatterX = e.tx + e.flyVx * shatterTime
                    local shatterY = e.ty + e.flyVy * shatterTime + 0.5 * FLY_GRAVITY * shatterTime * shatterTime

                    -- 字符碎块
                    e.chunks = {}
                    local parts = splitChunks(e.text)
                    for _, part in ipairs(parts) do
                        local a = math.random() * math.pi * 2
                        local spd = 70 + math.random() * 130
                        e.chunks[#e.chunks + 1] = {
                            text = part,
                            x = shatterX, y = shatterY,
                            vx = math.cos(a) * spd,
                            vy = math.sin(a) * spd - 50,
                            rot    = 0,
                            rotSpd = (math.random() - 0.5) * 8,
                        }
                    end

                    -- 几何碎片
                    e.debris = {}
                    local dCount = 5 + math.random(4)
                    for _ = 1, dCount do
                        local a   = math.random() * math.pi * 2
                        local spd = 90 + math.random() * 170
                        e.debris[#e.debris + 1] = {
                            shape  = math.random(3),
                            x = shatterX + (math.random() - 0.5) * 16,
                            y = shatterY + (math.random() - 0.5) * 8,
                            vx = math.cos(a) * spd,
                            vy = math.sin(a) * spd - 70,
                            size   = 2.5 + math.random() * 4.5,
                            rot    = math.random() * 6.28,
                            rotSpd = (math.random() - 0.5) * 14,
                            r = e.color[1], g = e.color[2], b = e.color[3],
                        }
                    end
                end
            end
        end

        -- 移除：主文字生命结束 + 碎裂动画结束
        local removeAge = e.totalLife
        if e.shattered then
            -- 碎裂后额外存活 SHATTER_DUR
            removeAge = SCALE_UP_DUR + STAY_DUR + FLY_DUR * SHATTER_FLY_FRAC + SHATTER_DUR
        end
        if e.age >= removeAge then
            table.remove(effects_, i)
        else
            i = i + 1
        end
    end
end

-- ============================================================================
-- 内部绘制：几何碎片
-- ============================================================================
local function drawDebris(nvg, d, alpha)
    if alpha <= 1 then return end
    local a = math.floor(alpha)
    local s = d.size
    nvgSave(nvg)
    nvgTranslate(nvg, d.x, d.y)
    nvgRotate(nvg, d.rot)
    nvgBeginPath(nvg)
    if d.shape == 1 then        -- ▲
        nvgMoveTo(nvg, 0, -s)
        nvgLineTo(nvg,  s * 0.866, s * 0.5)
        nvgLineTo(nvg, -s * 0.866, s * 0.5)
        nvgClosePath(nvg)
    elseif d.shape == 2 then    -- ■
        nvgRect(nvg, -s * 0.5, -s * 0.5, s, s)
    else                        -- ◆
        nvgMoveTo(nvg, 0, -s)
        nvgLineTo(nvg,  s * 0.7, 0)
        nvgLineTo(nvg, 0,  s)
        nvgLineTo(nvg, -s * 0.7, 0)
        nvgClosePath(nvg)
    end
    nvgFillColor(nvg, nvgRGBA(d.r, d.g, d.b, a))
    nvgFill(nvg)
    nvgRestore(nvg)
end

-- ============================================================================
-- API: Render
-- ============================================================================
function BattleTextFX.Render(nvg)
    local judgFace = FSC.Get("battle.judgment").face
    for _, e in ipairs(effects_) do
        local scaleEnd = SCALE_UP_DUR
        local stayEnd  = scaleEnd + STAY_DUR
        local age = e.age

        -- 碎裂后不再绘制主文字，只绘制碎片
        if e.shattered then
            local shatterAge = age - (SCALE_UP_DUR + STAY_DUR + FLY_DUR * SHATTER_FLY_FRAC)
            local shatterFade = math.max(0, 1 - shatterAge / SHATTER_DUR)

            if e.chunks then
                for _, c in ipairs(e.chunks) do
                    local ca = math.floor(255 * shatterFade)
                    if ca > 1 then
                        nvgSave(nvg)
                        nvgTranslate(nvg, c.x, c.y)
                        nvgRotate(nvg, c.rot)
                        nvgFontFace(nvg, judgFace)
                        nvgFontSize(nvg, e.fontSize)
                        nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
                        nvgFillColor(nvg, nvgRGBA(e.color[1], e.color[2], e.color[3], ca))
                        nvgText(nvg, 0, 0, c.text)
                        nvgRestore(nvg)
                    end
                end
            end
            if e.debris then
                for _, d in ipairs(e.debris) do
                    drawDebris(nvg, d, 255 * shatterFade)
                end
            end
            goto continue_effect
        end

        -- === 主文字绘制 ===
        do
            local scale = 1.0
            local alpha = 255
            local renderX = e.tx   -- 绝对固定在判定线中心
            local renderY = e.ty
            local trembleX = 0
            local trembleY = 0

            -- 阶段1：中心线性放大（0→1倍）
            if age < scaleEnd then
                scale = age / scaleEnd  -- 纯线性，无缓动，无位移
                -- 强制固定中心，无任何偏移
                renderX = e.tx
                renderY = e.ty
                trembleX = 0
                trembleY = 0

            -- 阶段2：中心停留（仅 Miss 颤抖）
            elseif age < stayEnd then
                scale = 1.0
                renderX = e.tx
                renderY = e.ty
                if e.isMiss then
                    trembleX = math.sin(age * MISS_TREMBLE_FREQ * 2 * math.pi) * MISS_TREMBLE_X
                    trembleY = math.cos(age * MISS_TREMBLE_FREQ * 2 * math.pi) * MISS_TREMBLE_Y
                end

            -- 阶段3：抛射/淡出
            else
                local flyAge = age - stayEnd
                local flyT = math.min(flyAge / FLY_DUR, 1.0)

                if e.isMiss then
                    -- Miss: 中心颤抖 + 淡出，无抛射
                    renderX = e.tx
                    renderY = e.ty
                    trembleX = math.sin(age * MISS_TREMBLE_FREQ * 2 * math.pi) * MISS_TREMBLE_X * (1 - flyT)
                    trembleY = math.cos(age * MISS_TREMBLE_FREQ * 2 * math.pi) * MISS_TREMBLE_Y * (1 - flyT)
                    alpha = math.floor(255 * (1 - flyT))
                else
                    -- Perfect/Hit: 抛物线斜抛运动
                    local flyTime = flyAge  -- 实际飞行秒数
                    renderX = e.tx + e.flyVx * flyTime
                    renderY = e.ty + e.flyVy * flyTime + 0.5 * FLY_GRAVITY * flyTime * flyTime
                    -- 飞行60%后开始淡出（碎裂前短暂淡出）
                    if flyT > SHATTER_FLY_FRAC then
                        alpha = math.floor(255 * (1 - (flyT - SHATTER_FLY_FRAC) / (1 - SHATTER_FLY_FRAC)))
                    end
                end
            end

            -- 绘制
            local finalX = renderX + trembleX
            local finalY = renderY + trembleY

            nvgSave(nvg)
            nvgTranslate(nvg, finalX, finalY)
            nvgScale(nvg, scale, scale)

            nvgFontFace(nvg, judgFace)
            nvgFontSize(nvg, e.fontSize)
            nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)

            -- ========== 发光层（10+combo） ==========
            if e.glowIntensity > 0 and alpha > 10 then
                local gi = e.glowIntensity  -- 0~2.0
                local alphaF = alpha / 255

                -- 20+combo 脉动呼吸
                local pulse = 1.0
                if e.comboCount >= 20 then
                    local elapsed = os.clock() - e.spawnTime
                    local pulseStrength = math.min((e.comboCount - 20) / 30, 1.0)
                    pulse = 1.0 + math.sin(elapsed * 8.0) * 0.18 * pulseStrength
                end

                local totalW = nvgTextBounds(nvg, 0, 0, e.text)
                local halfW = totalW * 0.5
                local halfH = e.fontSize * 0.55  -- 文字近似半高

                -- 泛光颜色（COMBO用彩虹均色）
                local glowR, glowG, glowB = e.color[1], e.color[2], e.color[3]
                if e.isCombo then
                    local rainbow = e.comboRainbow
                    local ar, ag, ab = 0, 0, 0
                    for ri = 1, #rainbow do
                        ar = ar + rainbow[ri][1]
                        ag = ag + rainbow[ri][2]
                        ab = ab + rainbow[ri][3]
                    end
                    glowR = math.floor(ar / #rainbow)
                    glowG = math.floor(ag / #rainbow)
                    glowB = math.floor(ab / #rainbow)
                end

                -- ── 第一层：整段文字 BoxGradient 大胶囊（底层柔光基底） ──
                local baseFeather = (30 + gi * 25) * pulse
                local baseAlpha = math.floor((0.18 + gi * 0.12) * alphaF * 255)
                local bw = totalW + baseFeather * 0.8
                local bh = halfH * 2 + baseFeather * 0.3
                local bcr = bh * 0.5
                local grad1 = nvgBoxGradient(nvg, -bw / 2, -bh / 2, bw, bh, bcr, baseFeather,
                    nvgRGBA(glowR, glowG, glowB, baseAlpha),
                    nvgRGBA(glowR, glowG, glowB, 0))
                nvgBeginPath(nvg)
                nvgRoundedRect(nvg, -bw / 2 - baseFeather, -bh / 2 - baseFeather,
                    bw + baseFeather * 2, bh + baseFeather * 2, bcr + baseFeather)
                nvgFillPaint(nvg, grad1)
                nvgFill(nvg)

                -- ── 第二层：逐字符彩色泛光（COMBO独有，超长衰减+混合形状） ──
                -- 核心思路：衰减距离极长(60-100px)，初始亮度低，
                -- 梯度过渡太缓以至于肉眼无法感知"边界"→ 无马赛克
                if e.isCombo and e.charGlowShapes then
                    local cls = e.comboLetterStart
                    local cle = cls + 4
                    local rainbow = e.comboRainbow
                    local ri = 1
                    local curX = -halfW
                    -- 衰减距离：适中范围，相邻字符最多重叠2-3个（避免全部叠加）
                    local charFade = (80 + gi * 50) * pulse
                    -- 86%透明（alpha≈36/255），多字符重叠也不会糊成一片
                    local charAlpha = math.floor(36 * alphaF)
                    -- 小内径，中心微亮
                    local innerFrac = math.max(5, halfH * 0.35)

                    for ci = 1, #e.text do
                        local ch = e.text:sub(ci, ci)
                        local chW = nvgTextBounds(nvg, 0, 0, ch)
                        local cx = curX + chW * 0.5
                        local cfg = e.charGlowShapes[ci]

                        -- 颜色：COMBO区间用彩虹，其余金色
                        local cr, cg, cb
                        if ci >= cls and ci <= cle then
                            local rc = rainbow[((ri - 1) % #rainbow) + 1]
                            cr, cg, cb = rc[1], rc[2], rc[3]
                            ri = ri + 1
                        else
                            cr, cg, cb = e.color[1], e.color[2], e.color[3]
                        end

                        local shCx = cx + cfg.offX
                        local shCy = cfg.offY

                        if cfg.shape == "pill" then
                            -- 药丸胶囊形 (BoxGradient, 超长feather)
                            local pw = chW * 1.8 * cfg.scaleX
                            local ph = halfH * 2.2 * cfg.scaleY
                            local pcr = ph * 0.5
                            local grad = nvgBoxGradient(nvg,
                                shCx - pw / 2, shCy - ph / 2, pw, ph,
                                pcr, charFade,
                                nvgRGBA(cr, cg, cb, charAlpha),
                                nvgRGBA(cr, cg, cb, 0))
                            nvgBeginPath(nvg)
                            nvgRoundedRect(nvg,
                                shCx - pw / 2 - charFade, shCy - ph / 2 - charFade,
                                pw + charFade * 2, ph + charFade * 2,
                                pcr + charFade)
                            nvgFillPaint(nvg, grad)
                            nvgFill(nvg)

                        elseif cfg.shape == "circle" then
                            -- 圆形 (RadialGradient, 超长外径)
                            local outerR = charFade * cfg.scaleX
                            local grad = nvgRadialGradient(nvg,
                                shCx, shCy, innerFrac, outerR,
                                nvgRGBA(cr, cg, cb, charAlpha),
                                nvgRGBA(cr, cg, cb, 0))
                            nvgBeginPath(nvg)
                            nvgCircle(nvg, shCx, shCy, outerR)
                            nvgFillPaint(nvg, grad)
                            nvgFill(nvg)

                        elseif cfg.shape == "diamond" then
                            -- 菱形 (RadialGradient, 超长外径)
                            local outerR = charFade * cfg.scaleX
                            local ry = charFade * 0.7 * cfg.scaleY
                            local grad = nvgRadialGradient(nvg,
                                shCx, shCy, innerFrac, outerR,
                                nvgRGBA(cr, cg, cb, charAlpha),
                                nvgRGBA(cr, cg, cb, 0))
                            nvgBeginPath(nvg)
                            nvgMoveTo(nvg, shCx, shCy - ry)
                            nvgLineTo(nvg, shCx + outerR, shCy)
                            nvgLineTo(nvg, shCx, shCy + ry)
                            nvgLineTo(nvg, shCx - outerR, shCy)
                            nvgClosePath(nvg)
                            nvgFillPaint(nvg, grad)
                            nvgFill(nvg)

                        elseif cfg.shape == "hexagon" then
                            -- 六边形 (RadialGradient, 超长外径)
                            local outerR = charFade * 0.9 * cfg.scaleX
                            local grad = nvgRadialGradient(nvg,
                                shCx, shCy, innerFrac, outerR,
                                nvgRGBA(cr, cg, cb, charAlpha),
                                nvgRGBA(cr, cg, cb, 0))
                            nvgBeginPath(nvg)
                            for hi = 0, 5 do
                                local ang = math.rad(60 * hi - 30)
                                local hx = shCx + math.cos(ang) * outerR
                                local hy = shCy + math.sin(ang) * outerR * cfg.scaleY
                                if hi == 0 then nvgMoveTo(nvg, hx, hy)
                                else nvgLineTo(nvg, hx, hy) end
                            end
                            nvgClosePath(nvg)
                            nvgFillPaint(nvg, grad)
                            nvgFill(nvg)
                        end

                        curX = curX + chW
                    end
                end

                -- ── 20+combo 额外超远柔光层 ──
                if e.comboCount >= 20 then
                    local extraFeather = (50 + gi * 40) * pulse
                    local extraAlpha = math.floor((0.10 + gi * 0.06) * alphaF * 255)
                    local ew = totalW + extraFeather * 1.2
                    local eh = halfH * 2 + extraFeather * 0.6
                    local ecr = eh * 0.5
                    local grad2 = nvgBoxGradient(nvg, -ew / 2, -eh / 2, ew, eh, ecr, extraFeather,
                        nvgRGBA(glowR, glowG, glowB, extraAlpha),
                        nvgRGBA(glowR, glowG, glowB, 0))
                    nvgBeginPath(nvg)
                    nvgRoundedRect(nvg, -ew / 2 - extraFeather, -eh / 2 - extraFeather,
                        ew + extraFeather * 2, eh + extraFeather * 2, ecr + extraFeather)
                    nvgFillPaint(nvg, grad2)
                    nvgFill(nvg)
                end

                -- ── 第三层：fontBlur 文字紧贴锐利光芒（blur≥3不糊主文字） ──
                local blurLayers = {
                    { blur = 3   + gi * 2,   alphaK = 0.55 },
                    { blur = 7   + gi * 4,   alphaK = 0.35 },
                    { blur = 14  + gi * 7,   alphaK = 0.18 },
                }
                if e.comboCount >= 20 then
                    blurLayers[#blurLayers + 1] = { blur = 22 + gi * 12, alphaK = 0.10 }
                end
                local drawCount = gi >= 1.0 and 2 or 1

                if e.isCombo then
                    local cls = e.comboLetterStart
                    local cle = cls + 4
                    local rainbow = e.comboRainbow
                    for _, bl in ipairs(blurLayers) do
                        nvgFontBlur(nvg, bl.blur * pulse)
                        for _ = 1, drawCount do
                            local gCurX = -halfW
                            local gri = 1
                            for ci = 1, #e.text do
                                local ch = e.text:sub(ci, ci)
                                local ga = math.min(255, math.floor(alpha * bl.alphaK))
                                if ci >= cls and ci <= cle then
                                    local rc = rainbow[((gri - 1) % #rainbow) + 1]
                                    nvgFillColor(nvg, nvgRGBA(rc[1], rc[2], rc[3], ga))
                                    gri = gri + 1
                                else
                                    nvgFillColor(nvg, nvgRGBA(e.color[1], e.color[2], e.color[3], ga))
                                end
                                nvgTextAlign(nvg, NVG_ALIGN_LEFT + NVG_ALIGN_MIDDLE)
                                nvgText(nvg, gCurX, 0, ch)
                                gCurX = gCurX + nvgTextBounds(nvg, 0, 0, ch)
                            end
                        end
                    end
                else
                    for _, bl in ipairs(blurLayers) do
                        nvgFontBlur(nvg, bl.blur * pulse)
                        local ga = math.min(255, math.floor(alpha * bl.alphaK))
                        nvgFillColor(nvg, nvgRGBA(e.color[1], e.color[2], e.color[3], ga))
                        nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
                        for _ = 1, drawCount do
                            nvgText(nvg, 0, 0, e.text)
                        end
                    end
                end
                nvgFontBlur(nvg, 0)
                nvgTextAlign(nvg, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
            end

            -- ========== 主文字层 ==========
            -- COMBO文字：数字金色 + "COMBO"字母逐字彩虹
            if e.isCombo and alpha > 1 then
                local totalW = nvgTextBounds(nvg, 0, 0, e.text)
                local startX = -totalW * 0.5
                local curX = startX
                local cls = e.comboLetterStart
                local cle = cls + 4
                local rainbow = e.comboRainbow
                local ri = 1
                for ci = 1, #e.text do
                    local ch = e.text:sub(ci, ci)
                    -- 描边
                    nvgFillColor(nvg, nvgRGBA(0, 0, 0, math.floor(alpha * 0.5)))
                    nvgTextAlign(nvg, NVG_ALIGN_LEFT + NVG_ALIGN_MIDDLE)
                    nvgText(nvg, curX + 1, 1, ch)
                    -- 主色：COMBO区间用彩虹，其余金色
                    if ci >= cls and ci <= cle then
                        local rc = rainbow[((ri - 1) % #rainbow) + 1]
                        nvgFillColor(nvg, nvgRGBA(rc[1], rc[2], rc[3], alpha))
                        ri = ri + 1
                    else
                        nvgFillColor(nvg, nvgRGBA(e.color[1], e.color[2], e.color[3], alpha))
                    end
                    nvgText(nvg, curX, 0, ch)
                    curX = curX + nvgTextBounds(nvg, 0, 0, ch)
                end
            else
                -- 描边增强可读性
                if alpha > 10 then
                    nvgFillColor(nvg, nvgRGBA(0, 0, 0, math.floor(alpha * 0.5)))
                    nvgText(nvg, 1, 1, e.text)
                end

                -- 主文字
                nvgFillColor(nvg, nvgRGBA(e.color[1], e.color[2], e.color[3], alpha))
                nvgText(nvg, 0, 0, e.text)
            end

            nvgRestore(nvg)
        end

        ::continue_effect::
    end
end

--- 清空所有特效
function BattleTextFX.Clear()
    effects_ = {}
end

--- 是否有活跃特效
function BattleTextFX.HasActive()
    return #effects_ > 0
end

return BattleTextFX
