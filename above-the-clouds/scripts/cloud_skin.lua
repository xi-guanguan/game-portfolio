---@diagnostic disable: undefined-global
-- ============================================================================
-- cloud_skin.lua — 云朵皮肤系统
-- 7款皮肤（含默认白云），通过签到/成就解锁
-- 持久化：clientCloud:Set (values) + 本地 File 双写
-- ============================================================================

-- cjson 由引擎全局注入，无需 require

local CloudSkin = {}

-- ============================================================================
-- 皮肤定义
-- ============================================================================
-- artMethod: "default" 已有素材, "recolor" 重着色, "ai" AI独立美术
-- unlockType: "default" 默认解锁, "checkin" 签到奖励, "height" 成就高度, "locked" 未开放
CloudSkin.SKINS = {
    [0] = {
        name     = "白云",
        artMethod = "default",
        unlockType = "default",
        unlockValue = 0,
        colorRef  = "白色",
        cloud     = nil,  -- nil 表示使用默认图
        cloud_hit = nil,
    },
    [1] = {
        name     = "紫云",
        artMethod = "recolor",
        unlockType = "checkin",
        unlockValue = 2,   -- 签到第2天奖励
        colorRef  = "S2紫色宫殿",
        cloud     = "image/skin_cloud_purple.png",
        cloud_hit = "image/skin_cloud_purple_hit.png",
    },
    [2] = {
        name     = "青云",
        artMethod = "ai",
        unlockType = "checkin",
        unlockValue = 7,   -- 签到第7天奖励
        colorRef  = "翠绿玉雕",
        cloud     = "image/skin_cloud_jade.png",
        cloud_hit = "image/skin_cloud_jade_hit.png",
    },
    [3] = {
        name     = "天门云",
        artMethod = "recolor",
        unlockType = "height",
        unlockValue = 70000,   -- S3 天宫门阶段
        colorRef  = "S3金色",
        cloud     = "image/skin_cloud_golden.png",
        cloud_hit = "image/skin_cloud_golden_hit.png",
    },
    [4] = {
        name     = "火烧云",
        artMethod = "ai",
        unlockType = "height",
        unlockValue = 250000,  -- S4 九重天
        colorRef  = "S4赤焰色",
        cloud     = "image/skin_cloud_flame.png",
        cloud_hit = "image/skin_cloud_flame_hit.png",
    },
    [5] = {
        name     = "佛光莲云",
        artMethod = "ai",
        unlockType = "height",
        unlockValue = 850000,  -- S5 西天极乐
        colorRef  = "敦煌壁画金莲色",
        cloud     = "image/skin_cloud_lotus.png",
        cloud_hit = "image/skin_cloud_lotus_hit.png",
    },
    [6] = {
        name     = "七彩祥云",
        artMethod = "ai",
        unlockType = "locked",   -- 未来广告解锁
        unlockValue = 0,
        colorRef  = "彩虹渐变",
        cloud     = "image/skin_cloud_rainbow.png",
        cloud_hit = "image/skin_cloud_rainbow_hit.png",
    },
}

CloudSkin.SKIN_COUNT  = 7    -- 0-6
CloudSkin.DEFAULT_SKIN = 0

-- ============================================================================
-- 常量
-- ============================================================================
local CLOUD_KEY   = "cloud_skin_data"
local LOCAL_FILE  = "cloud_skin.json"

-- ============================================================================
-- 状态
-- ============================================================================
CloudSkin.unlockedBits = 1    -- 位掩码: bit0=白云(默认解锁) bit1=紫云 ...
CloudSkin.selectedSkin = 0    -- 当前选中皮肤 ID
CloudSkin.loaded       = false
CloudSkin.panelOpen    = false
CloudSkin.showRedDot   = false   -- 是否显示红点提示（有新解锁皮肤）

-- 图片句柄缓存（NanoVG image handles, 仅已加载的皮肤）
CloudSkin._imgCache = {}  -- { [skinId] = { cloud=handle, cloud_hit=handle } }

-- 回调
CloudSkin.onSkinChanged = nil  -- function(skinId): 皮肤切换时

-- ── 加载重试 ──
local loadRetryCount = 0
local LOAD_MAX_RETRIES = 3
local LOAD_RETRY_DELAY = 2.0
local loadRetryTimer   = 0

-- ============================================================================
-- 查询接口
-- ============================================================================

--- 皮肤是否已解锁
---@param skinId number 0-6
---@return boolean
function CloudSkin.IsUnlocked(skinId)
    if skinId == 0 then return true end  -- 白云永远解锁
    return (CloudSkin.unlockedBits & (1 << skinId)) ~= 0
end

--- 解锁皮肤
---@param skinId number 0-6
---@return boolean changed 是否有新解锁
function CloudSkin.Unlock(skinId)
    if skinId < 0 or skinId >= CloudSkin.SKIN_COUNT then return false end
    if CloudSkin.IsUnlocked(skinId) then return false end

    CloudSkin.unlockedBits = CloudSkin.unlockedBits | (1 << skinId)
    CloudSkin.showRedDot = true   -- 新解锁皮肤，显示红点
    print("[CloudSkin] Unlocked skin " .. skinId .. ": " .. (CloudSkin.SKINS[skinId] and CloudSkin.SKINS[skinId].name or "?"))
    CloudSkin._Save()
    return true
end

--- 选择皮肤（必须已解锁）
---@param skinId number 0-6
---@return boolean success
function CloudSkin.Select(skinId)
    if not CloudSkin.IsUnlocked(skinId) then
        print("[CloudSkin] Cannot select locked skin " .. skinId)
        return false
    end

    if CloudSkin.selectedSkin == skinId then return true end

    CloudSkin.selectedSkin = skinId
    print("[CloudSkin] Selected skin " .. skinId .. ": " .. (CloudSkin.SKINS[skinId] and CloudSkin.SKINS[skinId].name or "?"))
    CloudSkin._Save()

    if CloudSkin.onSkinChanged then
        CloudSkin.onSkinChanged(skinId)
    end

    return true
end

--- 检查成就解锁（基于 hiHeight），在每次记录刷新时调用
---@param hiHeight number 历史最高高度
function CloudSkin.CheckHeightUnlocks(hiHeight)
    local anyNew = false
    for id = 0, CloudSkin.SKIN_COUNT - 1 do
        local skin = CloudSkin.SKINS[id]
        if skin and skin.unlockType == "height" and skin.unlockValue > 0 then
            if hiHeight >= skin.unlockValue and not CloudSkin.IsUnlocked(id) then
                CloudSkin.Unlock(id)
                anyNew = true
            end
        end
    end
    return anyNew
end

--- 获取当前皮肤数据
---@return table skinDef
function CloudSkin.GetCurrentSkin()
    return CloudSkin.SKINS[CloudSkin.selectedSkin] or CloudSkin.SKINS[0]
end

--- 获取已解锁皮肤数量
---@return number
function CloudSkin.GetUnlockedCount()
    local n = 0
    local bits = CloudSkin.unlockedBits
    while bits > 0 do
        n = n + (bits & 1)
        bits = bits >> 1
    end
    return n
end

-- ============================================================================
-- 图片管理（NanoVG image handles）
-- ============================================================================

--- 为皮肤加载 NanoVG 图片句柄（懒加载）
---@param vg userdata NanoVG context
---@param skinId number
---@return table|nil { cloud=handle, cloud_hit=handle }
function CloudSkin.LoadSkinImages(vg, skinId)
    if CloudSkin._imgCache[skinId] then
        return CloudSkin._imgCache[skinId]
    end

    local skin = CloudSkin.SKINS[skinId]
    if not skin or not skin.cloud then
        return nil  -- 默认皮肤不需要额外图片
    end

    local cloudH = nvgCreateImage(vg, skin.cloud, 0)
    local hitH   = nvgCreateImage(vg, skin.cloud_hit, 0)

    if cloudH > 0 and hitH > 0 then
        CloudSkin._imgCache[skinId] = { cloud = cloudH, cloud_hit = hitH }
        print("[CloudSkin] Loaded images for skin " .. skinId .. ": " .. skin.name)
        return CloudSkin._imgCache[skinId]
    else
        print("[CloudSkin] Failed to load images for skin " .. skinId
            .. " cloud=" .. tostring(cloudH) .. " hit=" .. tostring(hitH))
        return nil
    end
end

--- 应用当前皮肤到 img 表（替换 cloud/cloud_hit handle）
--- 应在 syncToG 之前调用
---@param vg userdata NanoVG context
---@param img table 主 img 表 (img.cloud, img.cloud_hit)
---@param defaultCloud number 默认白云 handle
---@param defaultCloudHit number 默认碎裂白云 handle
function CloudSkin.ApplyToImgTable(vg, img, defaultCloud, defaultCloudHit)
    -- 缓存默认云图句柄（换装按钮图标用）
    CloudSkin._defaultCloudImg = defaultCloud

    local skinId = CloudSkin.selectedSkin

    if skinId == 0 then
        -- 默认白云
        img.cloud     = defaultCloud
        img.cloud_hit = defaultCloudHit
        return
    end

    local cached = CloudSkin.LoadSkinImages(vg, skinId)
    if cached then
        img.cloud     = cached.cloud
        img.cloud_hit = cached.cloud_hit
    else
        -- 皮肤图片加载失败，回退默认
        img.cloud     = defaultCloud
        img.cloud_hit = defaultCloudHit
    end
end

-- ============================================================================
-- 持久化
-- ============================================================================

function CloudSkin._Serialize()
    return {
        unlockedBits = CloudSkin.unlockedBits,
        selectedSkin = CloudSkin.selectedSkin,
    }
end

function CloudSkin._Deserialize(data)
    if type(data) ~= "table" then return end
    CloudSkin.unlockedBits = (data.unlockedBits or 1) | 1  -- bit0 强制置位（白云永远解锁）
    local sel = data.selectedSkin or 0
    -- 确保选中的皮肤已解锁
    if CloudSkin.IsUnlocked(sel) then
        CloudSkin.selectedSkin = sel
    else
        CloudSkin.selectedSkin = 0
    end
end

function CloudSkin._Save()
    local data = CloudSkin._Serialize()

    -- 1. 本地文件
    local ok1, err1 = pcall(function()
        local f = File(LOCAL_FILE, FILE_WRITE)
        if f:IsOpen() then
            f:WriteString(cjson.encode(data))
            f:Close()
        end
    end)
    if not ok1 then print("[CloudSkin] Local save error: " .. tostring(err1)) end

    -- 2. 云端
    if clientCloud then
        clientCloud:Set(CLOUD_KEY, data, {
            ok = function()
                print("[CloudSkin] Cloud saved: unlocked=" .. CloudSkin.unlockedBits
                    .. " selected=" .. CloudSkin.selectedSkin)
            end,
            error = function(code, msg)
                print("[CloudSkin] Cloud save error: " .. tostring(code) .. " " .. tostring(msg))
            end
        })
    end
end

function CloudSkin._LoadLocal()
    if not fileSystem:FileExists(LOCAL_FILE) then return nil end
    local ok, result = pcall(function()
        local f = File(LOCAL_FILE, FILE_READ)
        if f:IsOpen() then
            local str = f:ReadString()
            f:Close()
            local ok2, data = pcall(cjson.decode, str)
            if ok2 and type(data) == "table" then return data end
        end
        return nil
    end)
    if ok then return result end
    return nil
end

function CloudSkin.LoadFromCloud()
    -- 先加载本地
    local localData = CloudSkin._LoadLocal()
    if localData then
        CloudSkin._Deserialize(localData)
        print("[CloudSkin] Local loaded: unlocked=" .. CloudSkin.unlockedBits
            .. " selected=" .. CloudSkin.selectedSkin)
    end

    if not clientCloud then
        CloudSkin.loaded = true
        print("[CloudSkin] No clientCloud, using local data")
        return
    end

    clientCloud:Get(CLOUD_KEY, {
        ok = function(values, iscores)
            loadRetryCount = 0
            local cloudData = values and values[CLOUD_KEY]
            if cloudData and type(cloudData) == "table" then
                -- 合并：取更多解锁的
                local mergedUnlocked = (CloudSkin.unlockedBits or 1) | (cloudData.unlockedBits or 1)
                CloudSkin.unlockedBits = mergedUnlocked | 1  -- bit0 强制

                -- selectedSkin: 云端优先
                local cloudSel = cloudData.selectedSkin or 0
                if CloudSkin.IsUnlocked(cloudSel) then
                    CloudSkin.selectedSkin = cloudSel
                end

                print("[CloudSkin] Cloud loaded & merged: unlocked=" .. CloudSkin.unlockedBits
                    .. " selected=" .. CloudSkin.selectedSkin)

                -- 合并后回写
                CloudSkin._Save()
            end

            CloudSkin.loaded = true
        end,
        error = function(code, msg)
            print("[CloudSkin] Cloud load error: " .. tostring(code) .. " " .. tostring(msg))
            loadRetryCount = loadRetryCount + 1
            if loadRetryCount <= LOAD_MAX_RETRIES then
                loadRetryTimer = LOAD_RETRY_DELAY
                print("[CloudSkin] Will retry in " .. LOAD_RETRY_DELAY .. "s ("
                    .. loadRetryCount .. "/" .. LOAD_MAX_RETRIES .. ")")
            else
                print("[CloudSkin] Load retries exhausted, using local data")
                CloudSkin.loaded = true
            end
        end
    })
end

function CloudSkin.UpdateRetry(dt)
    if loadRetryTimer > 0 then
        loadRetryTimer = loadRetryTimer - dt
        if loadRetryTimer <= 0 then
            loadRetryTimer = 0
            CloudSkin.LoadFromCloud()
        end
    end
end

-- ============================================================================
-- 开发者工具
-- ============================================================================

--- 解锁所有皮肤（仅开发用）
function CloudSkin.DevUnlockAll()
    CloudSkin.unlockedBits = (1 << CloudSkin.SKIN_COUNT) - 1
    CloudSkin._Save()
    print("[CloudSkin] DEV: All skins unlocked, bits=" .. CloudSkin.unlockedBits)
end

--- 重置皮肤数据（仅开发用）
function CloudSkin.DevReset()
    CloudSkin.unlockedBits = 1  -- 只保留白云
    CloudSkin.selectedSkin = 0
    CloudSkin._imgCache = {}
    CloudSkin._Save()
    print("[CloudSkin] DEV: Reset all skin data")
end

-- ============================================================================
-- UI 渲染（NanoVG 中国风皮肤选择面板）
-- ============================================================================

local SKIN_PANEL_W = 340
local SKIN_PANEL_H = 370
local SKIN_HEADER_H = 60
local SKIN_CELL_W = 72
local SKIN_CELL_H = 92
local SKIN_CELL_GAP = 6

-- 入口按钮（READY 页面底部居中）
local SKIN_BTN_SIZE   = 48
local SKIN_BTN_MARGIN = 15

local _vg = nil  -- NanoVG context

function CloudSkin.Init(vg)
    _vg = vg
end

-- ── 面板框架（5 层结构，与 checkin/vote 统一）──────────────────
local function DrawPanelFrame(v, px, py, pw, ph)
    local r = 16
    -- 外发光
    local glow = nvgBoxGradient(v, px - 4, py - 4, pw + 8, ph + 8, r + 4, 20,
        nvgRGBA(180, 140, 60, 50), nvgRGBA(0, 0, 0, 0))
    nvgBeginPath(v)
    nvgRoundedRect(v, px - 12, py - 12, pw + 24, ph + 24, r + 8)
    nvgFillPaint(v, glow)
    nvgFill(v)
    -- 主体背景
    local bgGrad = nvgLinearGradient(v, px, py, px, py + ph,
        nvgRGBA(25, 15, 40, 235), nvgRGBA(15, 8, 25, 245))
    nvgBeginPath(v)
    nvgRoundedRect(v, px, py, pw, ph, r)
    nvgFillPaint(v, bgGrad)
    nvgFill(v)
    -- 内部纹理
    local innerGrad = nvgLinearGradient(v, px, py, px + pw, py + ph,
        nvgRGBA(180, 140, 60, 12), nvgRGBA(120, 80, 30, 8))
    nvgBeginPath(v)
    nvgRoundedRect(v, px + 3, py + 3, pw - 6, ph - 6, r - 2)
    nvgFillPaint(v, innerGrad)
    nvgFill(v)
    -- 金色外边框
    nvgBeginPath(v)
    nvgRoundedRect(v, px, py, pw, ph, r)
    nvgStrokeWidth(v, 2.5)
    nvgStrokeColor(v, nvgRGBA(200, 160, 60, 180))
    nvgStroke(v)
    -- 淡金色内边框
    nvgBeginPath(v)
    nvgRoundedRect(v, px + 4, py + 4, pw - 8, ph - 8, r - 3)
    nvgStrokeWidth(v, 1)
    nvgStrokeColor(v, nvgRGBA(220, 180, 80, 60))
    nvgStroke(v)
    -- 四角 L 形装饰
    local cLen, cOff = 22, 8
    nvgStrokeWidth(v, 2)
    nvgStrokeColor(v, nvgRGBA(220, 180, 80, 140))
    nvgBeginPath(v)
    nvgMoveTo(v, px + cOff, py + cOff + cLen)
    nvgLineTo(v, px + cOff, py + cOff)
    nvgLineTo(v, px + cOff + cLen, py + cOff)
    nvgStroke(v)
    nvgBeginPath(v)
    nvgMoveTo(v, px + pw - cOff - cLen, py + cOff)
    nvgLineTo(v, px + pw - cOff, py + cOff)
    nvgLineTo(v, px + pw - cOff, py + cOff + cLen)
    nvgStroke(v)
    nvgBeginPath(v)
    nvgMoveTo(v, px + cOff, py + ph - cOff - cLen)
    nvgLineTo(v, px + cOff, py + ph - cOff)
    nvgLineTo(v, px + cOff + cLen, py + ph - cOff)
    nvgStroke(v)
    nvgBeginPath(v)
    nvgMoveTo(v, px + pw - cOff - cLen, py + ph - cOff)
    nvgLineTo(v, px + pw - cOff, py + ph - cOff)
    nvgLineTo(v, px + pw - cOff, py + ph - cOff - cLen)
    nvgStroke(v)
end

-- ── 关闭按钮 ──────────────────────────────────────────────
local function DrawCloseButton(v, px, py, pw)
    local cx = px + pw - 26
    local cy = py + 24
    local cr = 14
    nvgBeginPath(v)
    nvgCircle(v, cx, cy, cr)
    nvgFillColor(v, nvgRGBA(120, 40, 30, 180))
    nvgFill(v)
    nvgStrokeWidth(v, 1.5)
    nvgStrokeColor(v, nvgRGBA(200, 160, 60, 150))
    nvgStroke(v)
    local xr = 6
    nvgBeginPath(v)
    nvgMoveTo(v, cx - xr, cy - xr)
    nvgLineTo(v, cx + xr, cy + xr)
    nvgMoveTo(v, cx + xr, cy - xr)
    nvgLineTo(v, cx - xr, cy + xr)
    nvgStrokeWidth(v, 2)
    nvgStrokeColor(v, nvgRGBA(255, 220, 180, 230))
    nvgStroke(v)
end

-- ── 标题 ──────────────────────────────────────────────────
local function DrawSkinTitle(v, px, py, pw)
    local titleY = py + 38
    -- 底部装饰线
    nvgBeginPath(v)
    nvgMoveTo(v, px + 30, py + SKIN_HEADER_H - 4)
    nvgLineTo(v, px + pw - 30, py + SKIN_HEADER_H - 4)
    nvgStrokeWidth(v, 1)
    nvgStrokeColor(v, nvgRGBA(200, 160, 60, 80))
    nvgStroke(v)
    -- 两侧短线
    local lineCx = px + pw / 2
    nvgStrokeWidth(v, 1.5)
    nvgStrokeColor(v, nvgRGBA(200, 160, 60, 120))
    nvgBeginPath(v)
    nvgMoveTo(v, lineCx - 80, titleY)
    nvgLineTo(v, lineCx - 30, titleY)
    nvgStroke(v)
    nvgBeginPath(v)
    nvgMoveTo(v, lineCx + 30, titleY)
    nvgLineTo(v, lineCx + 80, titleY)
    nvgStroke(v)
    -- 标题文字
    useFont(v, "title")
    nvgFontSize(v, 22)
    nvgTextAlign(v, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    nvgFillColor(v, nvgRGBA(230, 200, 100, 255))
    nvgText(v, lineCx, titleY, "云朵换装", nil)
end

-- ── 皮肤解锁条件文字 ──────────────────────────────────────
-- 高度解锁→故事地名映射
local HEIGHT_UNLOCK_NAMES = {
    [70000]  = "到达南天门",
    [250000] = "到达凌霄宝殿",
    [850000] = "到达西天灵山",
}

local function GetUnlockDesc(skin)
    if skin.unlockType == "default" then return "默认" end
    if skin.unlockType == "checkin" then return "签到第" .. skin.unlockValue .. "天" end
    if skin.unlockType == "height" then
        local name = HEIGHT_UNLOCK_NAMES[skin.unlockValue]
        if name then return name end
        -- fallback（未来新增高度皮肤时）
        if skin.unlockValue >= 10000 then
            return string.format("%.0fw高度", skin.unlockValue / 10000)
        end
        return skin.unlockValue .. "高度"
    end
    if skin.unlockType == "locked" then return "敬请期待" end
    return ""
end

-- ── 皮肤格子（单个）──────────────────────────────────────
-- 缓存格子点击区域
CloudSkin._cellRects = {}

local function DrawSkinCell(v, cx, cy, cw, ch, skinId, gameTime)
    local skin = CloudSkin.SKINS[skinId]
    if not skin then return end

    local isUnlocked = CloudSkin.IsUnlocked(skinId)
    local isSelected = CloudSkin.selectedSkin == skinId
    local r = 8

    -- 存储点击区域
    CloudSkin._cellRects[skinId] = { x = cx, y = cy, w = cw, h = ch, unlocked = isUnlocked }

    -- ── 格子背景 ──
    if isSelected then
        -- 选中：金色发光边框
        local selGlow = nvgBoxGradient(v, cx - 2, cy - 2, cw + 4, ch + 4, r + 2, 8,
            nvgRGBA(220, 180, 60, 80), nvgRGBA(0, 0, 0, 0))
        nvgBeginPath(v)
        nvgRoundedRect(v, cx - 6, cy - 6, cw + 12, ch + 12, r + 4)
        nvgFillPaint(v, selGlow)
        nvgFill(v)

        local bg = nvgLinearGradient(v, cx, cy, cx, cy + ch,
            nvgRGBA(60, 45, 20, 220), nvgRGBA(40, 30, 15, 235))
        nvgBeginPath(v)
        nvgRoundedRect(v, cx, cy, cw, ch, r)
        nvgFillPaint(v, bg)
        nvgFill(v)

        nvgBeginPath(v)
        nvgRoundedRect(v, cx, cy, cw, ch, r)
        nvgStrokeWidth(v, 2)
        nvgStrokeColor(v, nvgRGBA(220, 180, 60, 200))
        nvgStroke(v)
    elseif isUnlocked then
        -- 已解锁：深紫渐变
        local bg = nvgLinearGradient(v, cx, cy, cx, cy + ch,
            nvgRGBA(35, 20, 50, 200), nvgRGBA(25, 12, 35, 220))
        nvgBeginPath(v)
        nvgRoundedRect(v, cx, cy, cw, ch, r)
        nvgFillPaint(v, bg)
        nvgFill(v)

        nvgBeginPath(v)
        nvgRoundedRect(v, cx, cy, cw, ch, r)
        nvgStrokeWidth(v, 1)
        nvgStrokeColor(v, nvgRGBA(180, 140, 60, 80))
        nvgStroke(v)
    else
        -- 未解锁：暗黑
        local bg = nvgLinearGradient(v, cx, cy, cx, cy + ch,
            nvgRGBA(20, 12, 30, 180), nvgRGBA(12, 6, 18, 200))
        nvgBeginPath(v)
        nvgRoundedRect(v, cx, cy, cw, ch, r)
        nvgFillPaint(v, bg)
        nvgFill(v)

        nvgBeginPath(v)
        nvgRoundedRect(v, cx, cy, cw, ch, r)
        nvgStrokeWidth(v, 1)
        nvgStrokeColor(v, nvgRGBA(80, 60, 40, 60))
        nvgStroke(v)
    end

    -- ── 云朵缩略图 ──
    local thumbW, thumbH = 54, 24
    local thumbX = cx + (cw - thumbW) / 2
    local thumbY = cy + 10

    if skinId == 0 then
        -- 默认白云：用 main.lua 的默认云朵 handle（192×129，原始拉伸即可）
        local cloudH = defaultCloudImg
        if cloudH and cloudH > 0 then
            local paint = nvgImagePattern(v, thumbX, thumbY, thumbW, thumbH, 0, cloudH, 1.0)
            nvgBeginPath(v)
            nvgRoundedRect(v, thumbX, thumbY, thumbW, thumbH, 4)
            nvgFillPaint(v, paint)
            nvgFill(v)
        else
            -- fallback：绘制简单的白色椭圆
            nvgBeginPath(v)
            nvgEllipse(v, cx + cw / 2, thumbY + thumbH / 2, thumbW / 2.5, thumbH / 2.2)
            nvgFillColor(v, nvgRGBA(255, 255, 255, 180))
            nvgFill(v)
        end
    else
        -- 其他皮肤：尝试加载缩略图
        local cached = CloudSkin._imgCache[skinId]
        if not cached and _vg then
            cached = CloudSkin.LoadSkinImages(_vg, skinId)
        end
        if cached and cached.cloud > 0 then
            -- 皮肤云 256×256 (1:1): 缩小到192px等效尺寸，水平+垂直居中
            local patW = thumbW * (192 / 256)
            local patH = patW  -- 1:1
            local patX = thumbX + (thumbW - patW) / 2  -- 水平居中
            local patY = thumbY + (thumbH - patH) / 2  -- 垂直居中
            if isUnlocked then
                local paint = nvgImagePattern(v, patX, patY, patW, patH, 0, cached.cloud, 1.0)
                nvgBeginPath(v)
                nvgRoundedRect(v, thumbX, thumbY, thumbW, thumbH, 4)
                nvgFillPaint(v, paint)
                nvgFill(v)
            else
                -- 黑色剪影：极低透明度显示轮廓
                local paint = nvgImagePattern(v, patX, patY, patW, patH, 0, cached.cloud, 0.10)
                nvgBeginPath(v)
                nvgRoundedRect(v, thumbX, thumbY, thumbW, thumbH, 4)
                nvgFillPaint(v, paint)
                nvgFill(v)
            end
        else
            -- fallback：带颜色的椭圆占位
            local colors = {
                [1] = { 160, 100, 200 },  -- 紫云
                [2] = { 80, 200, 160 },   -- 青云
                [3] = { 220, 180, 60 },   -- 天门云
                [4] = { 220, 80, 40 },    -- 火烧云
                [5] = { 230, 200, 100 },  -- 佛光莲云
                [6] = { 180, 120, 220 },  -- 七彩祥云
            }
            local c = colors[skinId] or { 200, 200, 200 }
            local a = isUnlocked and 180 or 25
            nvgBeginPath(v)
            nvgEllipse(v, cx + cw / 2, thumbY + thumbH / 2, thumbW / 2.5, thumbH / 2.2)
            nvgFillColor(v, nvgRGBA(c[1], c[2], c[3], a))
            nvgFill(v)
        end
    end

    -- ── 名称 ──
    useFont(v, "body")
    nvgFontSize(v, 13)
    nvgTextAlign(v, NVG_ALIGN_CENTER + NVG_ALIGN_TOP)
    if isSelected then
        nvgFillColor(v, nvgRGBA(255, 220, 100, 255))
    elseif isUnlocked then
        nvgFillColor(v, nvgRGBA(220, 200, 170, 220))
    else
        nvgFillColor(v, nvgRGBA(170, 150, 120, 180))
    end
    nvgText(v, cx + cw / 2, thumbY + thumbH + 6, skin.name, nil)

    -- ── 状态标签 ──
    nvgFontSize(v, 10)
    local labelY = thumbY + thumbH + 24
    if isSelected then
        nvgFillColor(v, nvgRGBA(100, 220, 100, 200))
        nvgText(v, cx + cw / 2, labelY, "使用中", nil)
    elseif isUnlocked then
        nvgFillColor(v, nvgRGBA(180, 160, 120, 150))
        nvgText(v, cx + cw / 2, labelY, "可选择", nil)
    else
        -- 解锁条件：醒目金色，不被暗布遮挡
        nvgFillColor(v, nvgRGBA(255, 210, 100, 220))
        nvgText(v, cx + cw / 2, labelY, GetUnlockDesc(skin), nil)
    end

    -- ── 锁图标（未解锁）──
    if not isUnlocked then
        local lockCx = cx + cw / 2
        local lockCy = thumbY + thumbH / 2
        -- 锁体
        nvgBeginPath(v)
        nvgRoundedRect(v, lockCx - 7, lockCy - 2, 14, 12, 2)
        nvgFillColor(v, nvgRGBA(80, 60, 40, 200))
        nvgFill(v)
        -- 锁环
        nvgBeginPath(v)
        nvgArc(v, lockCx, lockCy - 2, 6, math.pi, 0, 2)
        nvgStrokeWidth(v, 2)
        nvgStrokeColor(v, nvgRGBA(80, 60, 40, 200))
        nvgStroke(v)
    end
end

-- ── 主面板 ──────────────────────────────────────────────────
function CloudSkin.DrawPanel(screenW, screenH, gameTime)
    if not CloudSkin.panelOpen then return end
    local v = _vg
    if not v then return end

    -- 半透明遮罩
    nvgBeginPath(v)
    nvgRect(v, 0, 0, screenW, screenH)
    nvgFillColor(v, nvgRGBA(0, 0, 0, 140))
    nvgFill(v)

    local panelX = (screenW - SKIN_PANEL_W) / 2
    local panelY = (screenH - SKIN_PANEL_H) / 2

    DrawPanelFrame(v, panelX, panelY, SKIN_PANEL_W, SKIN_PANEL_H)
    DrawCloseButton(v, panelX, panelY, SKIN_PANEL_W)
    DrawSkinTitle(v, panelX, panelY, SKIN_PANEL_W)

    -- 皮肤网格：4列 × 2行
    local cols = 4
    local gridW = cols * SKIN_CELL_W + (cols - 1) * SKIN_CELL_GAP
    local startX = panelX + (SKIN_PANEL_W - gridW) / 2
    local startY = panelY + SKIN_HEADER_H + 16

    for id = 0, CloudSkin.SKIN_COUNT - 1 do
        local row = math.floor(id / cols)
        local col = id % cols
        -- 第二行居中（只有 3 个）
        local rowStartX = startX
        local rowCount = cols
        if row == 1 then
            rowCount = CloudSkin.SKIN_COUNT - cols
            local rowW = rowCount * SKIN_CELL_W + (rowCount - 1) * SKIN_CELL_GAP
            rowStartX = panelX + (SKIN_PANEL_W - rowW) / 2
        end
        local cx = rowStartX + col * (SKIN_CELL_W + SKIN_CELL_GAP)
        local cy = startY + row * (SKIN_CELL_H + SKIN_CELL_GAP + 8)
        DrawSkinCell(v, cx, cy, SKIN_CELL_W, SKIN_CELL_H, id, gameTime or 0)
    end

    -- 底部已解锁统计
    useFont(v, "body")
    nvgFontSize(v, 12)
    nvgTextAlign(v, NVG_ALIGN_CENTER + NVG_ALIGN_BOTTOM)
    nvgFillColor(v, nvgRGBA(160, 140, 100, 120))
    local unlocked = CloudSkin.GetUnlockedCount()
    nvgText(v, panelX + SKIN_PANEL_W / 2, panelY + SKIN_PANEL_H - 12,
        "已解锁 " .. unlocked .. "/" .. CloudSkin.SKIN_COUNT, nil)
end

-- ── 入口按钮（READY 页面显示） ──────────────────────────────
function CloudSkin.DrawButton(screenW, screenH, gameTime)
    local v = _vg
    if not v then return end

    -- 左下角圆形按钮，图标为当前云皮肤
    local bx = SKIN_BTN_MARGIN
    local by = screenH - SKIN_BTN_SIZE - SKIN_BTN_MARGIN
    local cx = bx + SKIN_BTN_SIZE / 2
    local cy = by + SKIN_BTN_SIZE / 2
    local r  = SKIN_BTN_SIZE / 2

    -- 圆形背景（深紫渐变）
    nvgBeginPath(v)
    nvgCircle(v, cx, cy, r)
    local bg = nvgLinearGradient(v, bx, by, bx, by + SKIN_BTN_SIZE,
        nvgRGBA(50, 25, 70, 200), nvgRGBA(30, 12, 45, 220))
    nvgFillPaint(v, bg)
    nvgFill(v)

    -- 金色边框
    nvgStrokeWidth(v, 1.5)
    nvgStrokeColor(v, nvgRGBA(200, 160, 60, 160))
    nvgStroke(v)

    -- 当前云皮肤图标
    local cloudHandle = nil
    local skinId = CloudSkin.selectedSkin
    if skinId == 0 then
        cloudHandle = CloudSkin._defaultCloudImg
    else
        local cached = CloudSkin._imgCache[skinId]
        if not cached then cached = CloudSkin.LoadSkinImages(v, skinId) end
        if cached then cloudHandle = cached.cloud end
    end

    if cloudHandle and cloudHandle > 0 then
        local pad = 6
        local btnInner = SKIN_BTN_SIZE - pad * 2  -- 36
        nvgSave(v)
        -- 裁剪到圆形区域
        nvgBeginPath(v)
        nvgCircle(v, cx, cy, r - pad + 2)
        -- cover-fit：保持源图宽高比，居中裁剪
        local patW, patH
        if skinId == 0 then
            -- 默认白云 192×129 (AR≈1.49): 以高度填满，宽度按比例扩展
            local srcAR = 192 / 129
            patH = btnInner
            patW = btnInner * srcAR
        else
            -- 皮肤云 256×256 (1:1): 缩小到192px等效尺寸
            patW = btnInner * (192 / 256)
            patH = patW
        end
        local patX = cx - patW / 2
        local patY = cy - patH / 2
        local pat = nvgImagePattern(v, patX, patY, patW, patH, 0, cloudHandle, 0.9)
        nvgFillPaint(v, pat)
        nvgFill(v)
        nvgRestore(v)
    end

    -- 外圈脉动光效
    local pulse = 0.5 + 0.5 * math.sin((gameTime or 0) * 2.0)
    nvgBeginPath(v)
    nvgCircle(v, cx, cy, r + 2)
    nvgStrokeWidth(v, 1.0)
    nvgStrokeColor(v, nvgRGBA(220, 180, 80, math.floor(40 + 40 * pulse)))
    nvgStroke(v)

    -- 红点（新皮肤解锁提示）
    if CloudSkin.showRedDot then
        local dotR = 6
        local dotX = bx + SKIN_BTN_SIZE - dotR - 2
        local dotY = by + dotR + 2
        -- 外发光
        nvgBeginPath(v)
        nvgCircle(v, dotX, dotY, dotR + 2)
        nvgFillColor(v, nvgRGBA(255, 50, 30, 80))
        nvgFill(v)
        -- 实体
        nvgBeginPath(v)
        nvgCircle(v, dotX, dotY, dotR)
        nvgFillColor(v, nvgRGBA(240, 50, 30, 255))
        nvgFill(v)
        -- 白色高光
        nvgBeginPath(v)
        nvgCircle(v, dotX - 1.5, dotY - 1.5, 2)
        nvgFillColor(v, nvgRGBA(255, 255, 255, 180))
        nvgFill(v)
    end
end

-- ── 点击处理 ──────────────────────────────────────────────
---@param x number
---@param y number
---@param screenW number
---@param screenH number
---@param isTouchDevice boolean
---@return boolean consumed
function CloudSkin.HandleClick(x, y, screenW, screenH, isTouchDevice)
    local pad = isTouchDevice and 8 or 0

    if not CloudSkin.panelOpen then
        -- 入口按钮检测（左下角圆形按钮）
        local bx = SKIN_BTN_MARGIN
        local by = screenH - SKIN_BTN_SIZE - SKIN_BTN_MARGIN
        if x >= bx - pad and x <= bx + SKIN_BTN_SIZE + pad
            and y >= by - pad and y <= by + SKIN_BTN_SIZE + pad then
            CloudSkin.panelOpen = true
            CloudSkin.showRedDot = false   -- 打开面板清红点
            return true
        end
        return false
    end

    -- 面板打开状态
    local panelX = (screenW - SKIN_PANEL_W) / 2
    local panelY = (screenH - SKIN_PANEL_H) / 2

    -- 关闭按钮
    local closeX = panelX + SKIN_PANEL_W - 42
    local closeY = panelY + 6
    if x >= closeX and x <= closeX + 36 and y >= closeY and y <= closeY + 36 then
        CloudSkin.panelOpen = false
        return true
    end

    -- 皮肤格子点击
    if CloudSkin._cellRects then
        for skinId, rect in pairs(CloudSkin._cellRects) do
            if x >= rect.x and x <= rect.x + rect.w
                and y >= rect.y and y <= rect.y + rect.h then
                if rect.unlocked then
                    CloudSkin.Select(skinId)
                else
                    print("[CloudSkin] Skin " .. skinId .. " is locked")
                end
                return true
            end
        end
    end

    -- 面板外点击关闭
    if x < panelX or x > panelX + SKIN_PANEL_W or y < panelY or y > panelY + SKIN_PANEL_H then
        CloudSkin.panelOpen = false
        return true
    end

    return true  -- 面板内吃掉所有点击
end

return CloudSkin
