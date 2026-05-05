---@diagnostic disable: undefined-global
-- ============================================================================
-- 设置面板模块 (Settings Panel)
-- 音效/音乐音量滑条、触控灵敏度调节、云端+本地双写存档
-- 使用 AI 生成的中国风 UI 素材
-- ============================================================================

local DashCharge = require "dash_charge"
local Dash = require "dash"
local AdStats    = require "gm_ad_stats"

local Settings = {}

-- ── GM 开发者开关（仅 Dash.DEV_MODE 时可见） ──
-- GM 行提供"免广告特权"三态切换: nil(正常) → false(强制无) → true(强制有) → nil ...
local GM_LABELS = { [0] = "正常", [1] = "关闭", [2] = "开启" }
local GM_COLORS = {
    [0] = { r = 180, g = 170, b = 160 },  -- 灰（正常）
    [1] = { r = 220, g = 100, b = 80 },   -- 红（强制无特权）
    [2] = { r = 100, g = 220, b = 120 },   -- 绿（强制有特权）
}

local function gmStateIndex()
    if DashCharge.devForceFree == nil then return 0
    elseif DashCharge.devForceFree == false then return 1
    else return 2 end
end

local function gmCycleState()
    local idx = (gmStateIndex() + 1) % 3
    if idx == 0 then DashCharge.devForceFree = nil
    elseif idx == 1 then DashCharge.devForceFree = false
    else DashCharge.devForceFree = true end
    print("[GM] devForceFree → " .. tostring(DashCharge.devForceFree))
end

-- ── 状态 ──
Settings.visible = false
Settings.sfxVolume = 1.0       -- 音效音量 0.0~1.0
Settings.musicVolume = 0.5     -- 音乐音量 0.0~1.0
Settings.sensitivity = 3.5     -- 触控灵敏度 (1.0 ~ 8.0)
Settings.cloudLoaded = false

-- ── 常量 ──
local SENS_MIN = 1.0
local SENS_MAX = 8.0
local PANEL_W = 300
local BTN_SIZE = 44
local SLIDER_W = 140
local SLIDER_H = 14            -- 滑轨可视高度（仅绘制用）
local KNOB_SIZE = 32           -- 旋钮图片尺寸
local KNOB_HIT = 20            -- 旋钮点击判定半径
local ROW_H = 70               -- 行间距
local HEADER_H = 70            -- 标题区高度
local PADDING_BOTTOM = 20

-- ── 图标/素材 ──
local icons = {}
local uiImg = {}
local iconPaths = {
    settings    = "image/icon_settings_20260408230401.png",
    sound_on    = "image/icon_sound_on_20260408230425.png",
    sound_off   = "image/icon_sound_off_20260408230553.png",
    music_on    = "image/icon_music_on_20260408230355.png",
    music_off   = "image/icon_music_off_20260408230357.png",
}
local uiPaths = {
    slider_knob = "image/ui_slider_knob_20260408232611.png",
    slider_track = "image/ui_slider_track_20260408232030.png",
    slider_fill = "image/ui_slider_fill_20260408232649.png",
    btn_close   = "image/ui_btn_close_20260408232539.png",
}

-- ── 拖拽状态 ──
local draggingSlider = nil  -- "sfx" / "music" / "sens" / nil

-- ── 缓存布局 ──
local cachedPanelX = 0
local cachedPanelY = 0
local cachedPanelH = 0
local cachedRows = {}
local cachedSliderX = 0

-- ============================================================================
-- 计算面板布局（draw 和 click 共用）
-- ============================================================================

local function CalcLayout(screenW, screenH, isTouchDevice)
    local rowCount = 3  -- 音效 + 音乐 + 灵敏度（双端通用）
    if Dash.DEV_MODE then rowCount = rowCount + 1 end  -- GM 行
    local panelH = HEADER_H + rowCount * ROW_H + PADDING_BOTTOM
    local panelX = (screenW - PANEL_W) / 2
    local panelY = (screenH - panelH) / 2

    local sliderX = panelX + PANEL_W - 26 - SLIDER_W

    local row1Y = panelY + HEADER_H + ROW_H * 0.5
    local row2Y = row1Y + ROW_H
    local row3Y = row2Y + ROW_H
    local gmRowY = row3Y + ROW_H  -- GM 行在最后

    cachedPanelX = panelX
    cachedPanelY = panelY
    cachedPanelH = panelH
    cachedSliderX = sliderX
    cachedRows = { sfx = row1Y, music = row2Y, sens = row3Y, gm = gmRowY }
end

-- ============================================================================
-- 初始化
-- ============================================================================

function Settings.Init(nvgCtx)
    Settings.vg = nvgCtx
    for k, path in pairs(iconPaths) do
        icons[k] = nvgCreateImage(nvgCtx, path, 0)
    end
    for k, path in pairs(uiPaths) do
        uiImg[k] = nvgCreateImage(nvgCtx, path, 0)
    end
    Settings.LoadFromCloud()
    print("[Settings] Init complete")
end

-- ============================================================================
-- 存档（云端 + 本地双写）
-- ============================================================================

local CLOUD_KEY = "user_settings"
local LOCAL_FILE = "user_settings.json"

--- 构造当前设置的数据表
local function BuildSettingsData()
    return {
        sensitivity = Settings.sensitivity,
        sfxVolume   = Settings.sfxVolume,
        musicVolume = Settings.musicVolume,
    }
end

--- 将 saved table 应用到 Settings（取值校验）
local function ApplyFromSaved(saved)
    if not saved then return false end
    local changed = false
    local sens = tonumber(saved.sensitivity)
    if sens and sens >= SENS_MIN and sens <= SENS_MAX then
        Settings.sensitivity = sens; changed = true
    end
    local sfxVol = tonumber(saved.sfxVolume)
    if sfxVol and sfxVol >= 0 and sfxVol <= 1 then
        Settings.sfxVolume = sfxVol; changed = true
    end
    local musicVol = tonumber(saved.musicVolume)
    if musicVol and musicVol >= 0 and musicVol <= 1 then
        Settings.musicVolume = musicVol; changed = true
    end
    return changed
end

--- 本地文件读取（同步）
local function LoadSettingsLocal()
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

--- 本地文件写入
local function SaveSettingsLocal(data)
    local ok, err = pcall(function()
        local f = File(LOCAL_FILE, FILE_WRITE)
        if f:IsOpen() then
            f:WriteString(cjson.encode(data))
            f:Close()
        end
    end)
    if not ok then print("[Settings] Local save error: " .. tostring(err)) end
end

function Settings.LoadFromCloud()
    -- 1. 先同步读本地（立即生效，不用等网络）
    local localData = LoadSettingsLocal()
    if localData and ApplyFromSaved(localData) then
        Settings.ApplyAudio()
        print("[Settings] Local loaded: sens=" .. Settings.sensitivity
            .. " sfx=" .. Settings.sfxVolume .. " music=" .. Settings.musicVolume)
    end

    -- 2. 再异步读云端（云端优先，覆盖本地）
    if not clientCloud then return end
    clientCloud:Get(CLOUD_KEY, {
        ok = function(values, iscores)
            if values and values[CLOUD_KEY] then
                if ApplyFromSaved(values[CLOUD_KEY]) then
                    Settings.cloudLoaded = true
                    Settings.ApplyAudio()
                    -- 云端数据回写本地（保持同步）
                    SaveSettingsLocal(BuildSettingsData())
                    print("[Settings] Cloud loaded: sens=" .. Settings.sensitivity
                        .. " sfx=" .. Settings.sfxVolume
                        .. " music=" .. Settings.musicVolume)
                end
            end
        end,
        error = function(code, msg)
            print("[Settings] Cloud load error: " .. tostring(code) .. " " .. tostring(msg))
        end
    })
end

function Settings.SaveToCloud()
    local data = BuildSettingsData()

    -- 1. 本地（始终保存，不依赖云端状态）
    SaveSettingsLocal(data)

    -- 2. 云端：加载保护——未成功从云端加载前，禁止写云端（防默认值覆盖）
    if not clientCloud then return end
    if not Settings.cloudLoaded then
        print("[Settings] Cloud not loaded yet, skip cloud save (local saved)")
        return
    end
    clientCloud:Set(CLOUD_KEY, data, {
        ok = function()
            print("[Settings] Cloud saved: sens=" .. data.sensitivity
                .. " sfx=" .. data.sfxVolume .. " music=" .. data.musicVolume)
        end,
        error = function(code, msg)
            print("[Settings] Cloud save error: " .. tostring(code) .. " " .. tostring(msg))
        end
    })
end

-- ============================================================================
-- 音频
-- ============================================================================

function Settings.ApplyAudio()
    audio:SetMasterGain("Effect", Settings.sfxVolume)
    audio:SetMasterGain("Music", Settings.musicVolume)
end

-- ============================================================================
-- 滑条坐标转换
-- ============================================================================

local function SliderXToValue(x, minV, maxV)
    local t = math.max(0, math.min(1, (x - cachedSliderX) / SLIDER_W))
    return minV + t * (maxV - minV)
end

local function IsInSliderRow(x, y, rowY)
    return y >= rowY - KNOB_HIT - 8 and y <= rowY + KNOB_HIT + 8
        and x >= cachedSliderX - KNOB_HIT and x <= cachedSliderX + SLIDER_W + KNOB_HIT
end

-- ============================================================================
-- 输入处理
-- ============================================================================

function Settings.HandleClick(x, y, screenW, screenH, isTouchDevice)
    local btnX, btnY = 10, 10
    if not Settings.visible then
        -- Expand touch hit area for mobile (finger is larger than cursor)
        local pad = isTouchDevice and 8 or 0
        if x >= btnX - pad and x <= btnX + BTN_SIZE + pad
            and y >= btnY - pad and y <= btnY + BTN_SIZE + pad then
            Settings.visible = true
            return true
        end
        return false
    end

    CalcLayout(screenW, screenH, isTouchDevice)

    -- 关闭按钮
    local closeX = cachedPanelX + PANEL_W - 42
    local closeY = cachedPanelY + 6
    if x >= closeX and x <= closeX + 36 and y >= closeY and y <= closeY + 36 then
        Settings.visible = false
        return true
    end

    -- 音效滑条
    if IsInSliderRow(x, y, cachedRows.sfx) then
        Settings.sfxVolume = math.floor(SliderXToValue(x, 0, 1) * 20 + 0.5) / 20
        Settings.ApplyAudio()
        draggingSlider = "sfx"
        return true
    end

    -- 音乐滑条
    if IsInSliderRow(x, y, cachedRows.music) then
        Settings.musicVolume = math.floor(SliderXToValue(x, 0, 1) * 20 + 0.5) / 20
        Settings.ApplyAudio()
        draggingSlider = "music"
        return true
    end

    -- 灵敏度滑条
    if IsInSliderRow(x, y, cachedRows.sens) then
        Settings.sensitivity = math.floor(SliderXToValue(x, SENS_MIN, SENS_MAX) * 10 + 0.5) / 10
        draggingSlider = "sens"
        return true
    end

    -- GM 行：免广告特权开关 + 广告统计按钮
    if Dash.DEV_MODE and cachedRows.gm then
        local gmBtnW = 80
        local gmBtnH = 30
        local gmBtnX = cachedPanelX + PANEL_W / 2 + 20
        local gmBtnY = cachedRows.gm - gmBtnH / 2
        if x >= gmBtnX and x <= gmBtnX + gmBtnW
            and y >= gmBtnY and y <= gmBtnY + gmBtnH then
            gmCycleState()
            return true
        end
        -- "广告统计"按钮（GM 行左侧下方）
        local statBtnW = 70
        local statBtnH = 24
        local statBtnX = cachedPanelX + 24
        local statBtnY = cachedRows.gm + 14
        if x >= statBtnX and x <= statBtnX + statBtnW
            and y >= statBtnY and y <= statBtnY + statBtnH then
            AdStats.visible = true
            Settings.visible = false
            return true
        end
    end

    -- 面板外关闭
    if x < cachedPanelX or x > cachedPanelX + PANEL_W
        or y < cachedPanelY or y > cachedPanelY + cachedPanelH then
        Settings.visible = false
        return true
    end

    return true
end

function Settings.HandleDrag(x, y, screenW, screenH, isTouchDevice)
    if not Settings.visible then return false end
    CalcLayout(screenW, screenH, isTouchDevice)

    if draggingSlider == "sfx" then
        Settings.sfxVolume = math.max(0, math.min(1,
            math.floor(SliderXToValue(x, 0, 1) * 20 + 0.5) / 20))
        Settings.ApplyAudio()
        return true
    elseif draggingSlider == "music" then
        Settings.musicVolume = math.max(0, math.min(1,
            math.floor(SliderXToValue(x, 0, 1) * 20 + 0.5) / 20))
        Settings.ApplyAudio()
        return true
    elseif draggingSlider == "sens" then
        Settings.sensitivity = math.max(SENS_MIN, math.min(SENS_MAX,
            math.floor(SliderXToValue(x, SENS_MIN, SENS_MAX) * 10 + 0.5) / 10))
        return true
    end

    -- 新拖拽
    if IsInSliderRow(x, y, cachedRows.sfx) then
        draggingSlider = "sfx"
        return Settings.HandleDrag(x, y, screenW, screenH, isTouchDevice)
    elseif IsInSliderRow(x, y, cachedRows.music) then
        draggingSlider = "music"
        return Settings.HandleDrag(x, y, screenW, screenH, isTouchDevice)
    elseif IsInSliderRow(x, y, cachedRows.sens) then
        draggingSlider = "sens"
        return Settings.HandleDrag(x, y, screenW, screenH, isTouchDevice)
    end

    return false
end

function Settings.HandleRelease()
    if draggingSlider then
        Settings.SaveToCloud()
    end
    draggingSlider = nil
end

-- ============================================================================
-- NanoVG 绘制辅助
-- ============================================================================

--- 绘制一个 NanoVG 图片（居中在 cx,cy）
local function DrawImage(v, imgH, cx, cy, w, h, alpha)
    if not imgH or imgH < 0 then return end
    alpha = alpha or 1.0
    local dx, dy = cx - w / 2, cy - h / 2
    local paint = nvgImagePattern(v, dx, dy, w, h, 0, imgH, alpha)
    nvgBeginPath(v)
    nvgRect(v, dx, dy, w, h)
    nvgFillPaint(v, paint)
    nvgFill(v)
end

--- 绘制图片拉伸到矩形
local function DrawImageRect(v, imgH, x, y, w, h, alpha)
    if not imgH or imgH < 0 then return end
    alpha = alpha or 1.0
    local paint = nvgImagePattern(v, x, y, w, h, 0, imgH, alpha)
    nvgBeginPath(v)
    nvgRect(v, x, y, w, h)
    nvgFillPaint(v, paint)
    nvgFill(v)
end

-- ============================================================================
-- 绘制滑条行
-- ============================================================================

local function DrawSliderRow(v, panelX, rowY, label, iconOn, iconOff, value, minV, maxV, unit)
    local iconX = panelX + 20
    local iconS = 30

    -- 图标
    local isOn = value > 0.01
    local ic = isOn and iconOn or iconOff
    DrawImage(v, ic, iconX + iconS / 2, rowY, iconS, iconS)

    -- 标签
    useFont(v, "body")
    nvgFontSize(v, 17)
    nvgTextAlign(v, NVG_ALIGN_LEFT + NVG_ALIGN_MIDDLE)
    nvgFillColor(v, nvgRGBA(255, 240, 200, 240))
    nvgText(v, iconX + iconS + 10, rowY - 12, label, nil)

    -- 滑轨（素材图片）
    local sliderX = cachedSliderX
    local t = math.max(0, math.min(1, (value - minV) / (maxV - minV)))
    local trackY = rowY - SLIDER_H / 2

    -- 滑轨背景图
    DrawImageRect(v, uiImg.slider_track, sliderX, trackY, SLIDER_W, SLIDER_H, 0.7)

    -- 已填充部分（裁剪绘制）
    local fillW = SLIDER_W * t
    if fillW > 2 then
        nvgSave(v)
        nvgScissor(v, sliderX, trackY - 2, fillW, SLIDER_H + 4)
        DrawImageRect(v, uiImg.slider_fill, sliderX, trackY, SLIDER_W, SLIDER_H, 0.9)
        nvgResetScissor(v)
        nvgRestore(v)
    end

    -- 旋钮（素材图片）
    local knobX = sliderX + SLIDER_W * t
    DrawImage(v, uiImg.slider_knob, knobX, rowY, KNOB_SIZE, KNOB_SIZE)

    -- 数值
    nvgFontSize(v, 13)
    nvgTextAlign(v, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    nvgFillColor(v, nvgRGBA(255, 220, 140, 200))
    local displayVal = value
    if maxV <= 1.0 and minV >= 0 then displayVal = value * 100 end
    nvgText(v, panelX + PANEL_W / 2, rowY + 20,
        string.format(unit, displayVal), nil)
end

-- ============================================================================
-- 绘制齿轮按钮
-- ============================================================================

function Settings.DrawButton(screenW, screenH)
    local v = Settings.vg
    if not v then return end

    local btnX, btnY = 10, 10
    -- 半透明圆底
    nvgBeginPath(v)
    nvgCircle(v, btnX + BTN_SIZE / 2, btnY + BTN_SIZE / 2, BTN_SIZE / 2)
    nvgFillColor(v, nvgRGBA(0, 0, 0, 80))
    nvgFill(v)

    -- 齿轮图标
    local pad = 6
    DrawImageRect(v, icons.settings,
        btnX + pad, btnY + pad, BTN_SIZE - pad * 2, BTN_SIZE - pad * 2, 0.9)
end

-- ============================================================================
-- 绘制设置面板
-- ============================================================================

function Settings.DrawPanel(screenW, screenH, isTouchDevice)
    if not Settings.visible then return end
    local v = Settings.vg
    if not v then return end

    CalcLayout(screenW, screenH, isTouchDevice)

    -- ── 半透明遮罩 ──
    nvgBeginPath(v)
    nvgRect(v, 0, 0, screenW, screenH)
    nvgFillColor(v, nvgRGBA(0, 0, 0, 130))
    nvgFill(v)

    local panelX = cachedPanelX
    local panelY = cachedPanelY
    local panelH = cachedPanelH

    -- ── 面板背景（程序化绘制） ──
    local r = 16  -- 圆角
    -- 外发光
    local glow = nvgBoxGradient(v, panelX - 4, panelY - 4, PANEL_W + 8, panelH + 8, r + 4, 20,
        nvgRGBA(180, 140, 60, 50), nvgRGBA(0, 0, 0, 0))
    nvgBeginPath(v)
    nvgRoundedRect(v, panelX - 12, panelY - 12, PANEL_W + 24, panelH + 24, r + 8)
    nvgFillPaint(v, glow)
    nvgFill(v)

    -- 主体背景（深紫+渐变）
    local bgGrad = nvgLinearGradient(v, panelX, panelY, panelX, panelY + panelH,
        nvgRGBA(25, 15, 40, 235), nvgRGBA(15, 8, 25, 245))
    nvgBeginPath(v)
    nvgRoundedRect(v, panelX, panelY, PANEL_W, panelH, r)
    nvgFillPaint(v, bgGrad)
    nvgFill(v)

    -- 内部装饰层（淡金色纹理感）
    local innerGrad = nvgLinearGradient(v, panelX, panelY, panelX + PANEL_W, panelY + panelH,
        nvgRGBA(180, 140, 60, 12), nvgRGBA(120, 80, 30, 8))
    nvgBeginPath(v)
    nvgRoundedRect(v, panelX + 3, panelY + 3, PANEL_W - 6, panelH - 6, r - 2)
    nvgFillPaint(v, innerGrad)
    nvgFill(v)

    -- 金色外边框
    nvgBeginPath(v)
    nvgRoundedRect(v, panelX, panelY, PANEL_W, panelH, r)
    nvgStrokeWidth(v, 2.5)
    nvgStrokeColor(v, nvgRGBA(200, 160, 60, 180))
    nvgStroke(v)

    -- 内边框（更细更亮）
    nvgBeginPath(v)
    nvgRoundedRect(v, panelX + 4, panelY + 4, PANEL_W - 8, panelH - 8, r - 3)
    nvgStrokeWidth(v, 1)
    nvgStrokeColor(v, nvgRGBA(220, 180, 80, 60))
    nvgStroke(v)

    -- 四角装饰
    local cornerLen = 20
    local cornerOff = 8
    local cornerAlpha = 140
    nvgStrokeWidth(v, 2)
    nvgStrokeColor(v, nvgRGBA(220, 180, 80, cornerAlpha))
    -- 左上
    nvgBeginPath(v)
    nvgMoveTo(v, panelX + cornerOff, panelY + cornerOff + cornerLen)
    nvgLineTo(v, panelX + cornerOff, panelY + cornerOff)
    nvgLineTo(v, panelX + cornerOff + cornerLen, panelY + cornerOff)
    nvgStroke(v)
    -- 右上
    nvgBeginPath(v)
    nvgMoveTo(v, panelX + PANEL_W - cornerOff - cornerLen, panelY + cornerOff)
    nvgLineTo(v, panelX + PANEL_W - cornerOff, panelY + cornerOff)
    nvgLineTo(v, panelX + PANEL_W - cornerOff, panelY + cornerOff + cornerLen)
    nvgStroke(v)
    -- 左下
    nvgBeginPath(v)
    nvgMoveTo(v, panelX + cornerOff, panelY + panelH - cornerOff - cornerLen)
    nvgLineTo(v, panelX + cornerOff, panelY + panelH - cornerOff)
    nvgLineTo(v, panelX + cornerOff + cornerLen, panelY + panelH - cornerOff)
    nvgStroke(v)
    -- 右下
    nvgBeginPath(v)
    nvgMoveTo(v, panelX + PANEL_W - cornerOff - cornerLen, panelY + panelH - cornerOff)
    nvgLineTo(v, panelX + PANEL_W - cornerOff, panelY + panelH - cornerOff)
    nvgLineTo(v, panelX + PANEL_W - cornerOff, panelY + panelH - cornerOff - cornerLen)
    nvgStroke(v)

    -- ── 标题区域 ──
    -- 标题底部装饰线
    local titleY = panelY + 38
    nvgBeginPath(v)
    nvgMoveTo(v, panelX + 30, panelY + HEADER_H - 4)
    nvgLineTo(v, panelX + PANEL_W - 30, panelY + HEADER_H - 4)
    nvgStrokeWidth(v, 1)
    nvgStrokeColor(v, nvgRGBA(200, 160, 60, 80))
    nvgStroke(v)

    -- 标题左右装饰短线
    local titleTextW = 72  -- 大概文字宽度
    local lineCx = panelX + PANEL_W / 2
    nvgStrokeWidth(v, 1.5)
    nvgStrokeColor(v, nvgRGBA(200, 160, 60, 120))
    nvgBeginPath(v)
    nvgMoveTo(v, lineCx - titleTextW - 10, titleY)
    nvgLineTo(v, lineCx - titleTextW - 40, titleY)
    nvgStroke(v)
    nvgBeginPath(v)
    nvgMoveTo(v, lineCx + titleTextW + 10, titleY)
    nvgLineTo(v, lineCx + titleTextW + 40, titleY)
    nvgStroke(v)

    -- 标题文字（带阴影）
    useFont(v, "title")
    nvgFontSize(v, 24)
    nvgTextAlign(v, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
    nvgFillColor(v, nvgRGBA(0, 0, 0, 80))
    nvgText(v, panelX + PANEL_W / 2 + 1, titleY + 1, "设  置", nil)
    nvgFillColor(v, nvgRGBA(255, 235, 180, 255))
    nvgText(v, panelX + PANEL_W / 2, titleY, "设  置", nil)

    -- ── 关闭按钮（程序化绘制） ──
    local closeCx = panelX + PANEL_W - 26
    local closeCy = panelY + 24
    local closeR = 14
    -- 圆形背景
    nvgBeginPath(v)
    nvgCircle(v, closeCx, closeCy, closeR)
    nvgFillColor(v, nvgRGBA(120, 40, 30, 180))
    nvgFill(v)
    nvgStrokeWidth(v, 1.5)
    nvgStrokeColor(v, nvgRGBA(200, 160, 60, 150))
    nvgStroke(v)
    -- X 号
    local cx = 6
    nvgBeginPath(v)
    nvgMoveTo(v, closeCx - cx, closeCy - cx)
    nvgLineTo(v, closeCx + cx, closeCy + cx)
    nvgMoveTo(v, closeCx + cx, closeCy - cx)
    nvgLineTo(v, closeCx - cx, closeCy + cx)
    nvgStrokeWidth(v, 2)
    nvgStrokeColor(v, nvgRGBA(255, 220, 180, 230))
    nvgStroke(v)

    -- ── 音效滑条 ──
    DrawSliderRow(v, panelX, cachedRows.sfx, "音  效",
        icons.sound_on, icons.sound_off,
        Settings.sfxVolume, 0, 1, "%.0f%%")

    -- ── 音乐滑条 ──
    DrawSliderRow(v, panelX, cachedRows.music, "音  乐",
        icons.music_on, icons.music_off,
        Settings.musicVolume, 0, 1, "%.0f%%")

    -- ── 灵敏度滑条（双端通用：移动端触控 / PC端按住鼠标） ──
    DrawSliderRow(v, panelX, cachedRows.sens, "灵敏度",
        icons.settings, icons.settings,
        Settings.sensitivity, SENS_MIN, SENS_MAX, "%.1f")

    -- ── GM 开发者行 ──
    if Dash.DEV_MODE and cachedRows.gm then
        local gmY = cachedRows.gm
        local centerX = panelX + PANEL_W / 2

        -- 分隔线
        nvgBeginPath(v)
        nvgMoveTo(v, panelX + 30, gmY - ROW_H * 0.4)
        nvgLineTo(v, panelX + PANEL_W - 30, gmY - ROW_H * 0.4)
        nvgStrokeWidth(v, 0.8)
        nvgStrokeColor(v, nvgRGBA(200, 160, 60, 60))
        nvgStroke(v)

        -- "GM" 标签
        useFont(v, "title")
        nvgFontSize(v, 13)
        nvgTextAlign(v, NVG_ALIGN_LEFT + NVG_ALIGN_MIDDLE)
        nvgFillColor(v, nvgRGBA(255, 100, 80, 200))
        nvgText(v, panelX + 26, gmY, "GM", nil)

        -- "免广告" 标签
        useFont(v, "body")
        nvgFontSize(v, 13)
        nvgFillColor(v, nvgRGBA(200, 190, 180, 200))
        nvgText(v, panelX + 52, gmY, "免广告特权", nil)

        -- 状态按钮
        local idx = gmStateIndex()
        local lbl = GM_LABELS[idx]
        local clr = GM_COLORS[idx]
        local gmBtnW = 80
        local gmBtnH = 30
        local gmBtnX = centerX + 20
        local gmBtnY = gmY - gmBtnH / 2

        -- 按钮背景
        nvgBeginPath(v)
        nvgRoundedRect(v, gmBtnX, gmBtnY, gmBtnW, gmBtnH, 6)
        nvgFillColor(v, nvgRGBA(clr.r, clr.g, clr.b, 40))
        nvgFill(v)
        nvgBeginPath(v)
        nvgRoundedRect(v, gmBtnX, gmBtnY, gmBtnW, gmBtnH, 6)
        nvgStrokeWidth(v, 1.2)
        nvgStrokeColor(v, nvgRGBA(clr.r, clr.g, clr.b, 160))
        nvgStroke(v)

        -- 按钮文字
        useFont(v, "title")
        nvgFontSize(v, 14)
        nvgTextAlign(v, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
        nvgFillColor(v, nvgRGBA(clr.r, clr.g, clr.b, 240))
        nvgText(v, gmBtnX + gmBtnW / 2, gmY, lbl, nil)

        -- "广告统计" 按钮（GM 行下方左侧）
        local statBtnW = 70
        local statBtnH = 24
        local statBtnX = panelX + 24
        local statBtnY = gmY + 14
        nvgBeginPath(v)
        nvgRoundedRect(v, statBtnX, statBtnY, statBtnW, statBtnH, 5)
        nvgFillColor(v, nvgRGBA(100, 80, 160, 40))
        nvgFill(v)
        nvgBeginPath(v)
        nvgRoundedRect(v, statBtnX, statBtnY, statBtnW, statBtnH, 5)
        nvgStrokeWidth(v, 1.0)
        nvgStrokeColor(v, nvgRGBA(160, 140, 200, 120))
        nvgStroke(v)
        useFont(v, "body")
        nvgFontSize(v, 12)
        nvgTextAlign(v, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
        nvgFillColor(v, nvgRGBA(180, 170, 220, 200))
        nvgText(v, statBtnX + statBtnW / 2, statBtnY + statBtnH / 2, "广告统计", nil)
    end
end

return Settings
