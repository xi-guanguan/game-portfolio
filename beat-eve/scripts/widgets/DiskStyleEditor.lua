-- ============================================================================
-- DiskStyleEditor - 十二律盘面风格编辑器
-- 选择 ring（外环）+ core（内核）纹理组合，实时旋转预览
--
-- TODO [时装系统] 未来接入时装/皮肤商城后，本模块将作为"律盘皮肤"
--   选择界面复用。届时需要：
--   - 对接皮肤解锁/购买状态（替换当前的全量展示）
--   - 在标题页或角色页添加入口按钮
--   - 支持皮肤预览试穿 → 购买确认流程
-- ============================================================================

local UI = require("urhox-libs/UI")
local Settings = require("core.Settings")
local AudioManager = require("core.AudioManager")
local ModalGlow = require("ui.ModalGlow")
local GT = require("core.GameTheme")
local FSC = require("core.FontStyleConfig")
local SFX = AudioManager.SFX

FSC.RegisterBatch({
    ["diskEditor.title"]   = { "display", 16 },
    ["diskEditor.section"] = { "display", 14 },
    ["diskEditor.label"]   = { "sans", 11 },
    ["diskEditor.btn"]     = { "sans", 12 },
})

local DiskStyleEditor = {}

-- ============================================================================
-- 资源注册表
-- ============================================================================

---@class DiskTexture
---@field path string 资源路径
---@field label string 显示名称

---@type DiskTexture[]
local RINGS = {
    { path = "image/disk_fusion_ring_silver_20260402125844.png", label = "银月融合" },
    { path = "image/disk_fusion_ring_blue_20260402125851.png",   label = "蓝焰融合" },
    { path = "image/disk_ring_abyss_echo_20260407151704.png",    label = "深渊回响" },
    { path = "image/disk_ring_neon_vinyl_20260407151657.png",    label = "霓虹唱片" },
    { path = "image/disk_ring_stardust_ripple_20260407151637.png", label = "星尘涟漪" },
    { path = "image/disk_ring_ink_wave_20260407152322.png",      label = "墨韵波纹" },
    { path = "image/disk_ring_ink_wave_20260407152412.png",      label = "墨韵波纹II" },
}

---@type DiskTexture[]
local CORES = {
    { path = "image/disk_fusion_core_silver_20260402125851.png", label = "银月融合" },
    { path = "image/disk_fusion_core_blue_20260402125846.png",   label = "蓝焰融合" },
    { path = "image/disk_core_abyss_echo_20260407151518.png",    label = "深渊回响" },
    { path = "image/disk_core_neon_vinyl_20260407151514.png",    label = "霓虹唱片" },
    { path = "image/disk_core_stardust_ripple_20260407151638.png", label = "星尘涟漪" },
    { path = "image/disk_core_vinyl_noir_20260407123209.png",    label = "黑胶唱片" },
    { path = "image/disk_core_ink_wave_v2_20260407155757.png",   label = "墨韵波纹" },
    { path = "image/disk_core_ink_wave_20260407151102.png",      label = "墨韵波纹II" },
    { path = "image/disk_core_ink_wave_20260407152837.png",      label = "墨韵波纹III" },
}

-- ============================================================================
-- DiskPreviewWidget - 自定义 NanoVG Widget（在 UI 渲染管线内绘制）
-- ============================================================================

local DiskPreviewWidget = UI.Widget:Extend("DiskPreviewWidget")

function DiskPreviewWidget:Init(props)
    props = props or {}
    props.pointerEvents = "none"
    UI.Widget.Init(self, props)

    self.ringPath_ = props.ringPath or ""
    self.corePath_ = props.corePath or ""
    self.ringAngle_ = 0
    self.coreAngle_ = 0
    self.imgCache_ = {}
end

function DiskPreviewWidget:SetPaths(ringPath, corePath)
    if ringPath ~= self.ringPath_ then
        self.ringPath_ = ringPath
        self.imgCache_[ringPath] = nil  -- 切换时不清全部，惰性加载
    end
    if corePath ~= self.corePath_ then
        self.corePath_ = corePath
        self.imgCache_[corePath] = nil
    end
end

function DiskPreviewWidget:OnUpdate(dt)
    self.ringAngle_ = self.ringAngle_ + dt * math.pi * 0.4
    self.coreAngle_ = self.coreAngle_ - dt * math.pi * 0.15
end

---@param nvg userdata
function DiskPreviewWidget:Render(nvg)
    local l = self:GetAbsoluteLayout()
    if not l or l.w <= 0 or l.h <= 0 then return end

    local cx = l.x + l.w / 2
    local cy = l.y + l.h / 2
    local sz = math.min(l.w, l.h) - 8  -- 留少许边距
    local halfSz = sz / 2
    local coreSz = sz * 0.5
    local halfCore = coreSz / 2

    -- 背景圆（深色底）
    nvgBeginPath(nvg)
    nvgCircle(nvg, cx, cy, halfSz + 4)
    nvgFillColor(nvg, nvgRGBA(15, 10, 30, 200))
    nvgFill(nvg)

    -- 外环
    local ringH = self:_getImage(nvg, self.ringPath_)
    if ringH > 0 then
        nvgSave(nvg)
        nvgTranslate(nvg, cx, cy)
        nvgRotate(nvg, self.ringAngle_)
        local paint = nvgImagePattern(nvg, -halfSz, -halfSz, sz, sz, 0, ringH, 1.0)
        nvgBeginPath(nvg)
        nvgCircle(nvg, 0, 0, halfSz)
        nvgFillPaint(nvg, paint)
        nvgFill(nvg)
        nvgRestore(nvg)
    end

    -- 内核
    local coreH = self:_getImage(nvg, self.corePath_)
    if coreH > 0 then
        nvgSave(nvg)
        nvgTranslate(nvg, cx, cy)
        nvgRotate(nvg, self.coreAngle_)
        local paint = nvgImagePattern(nvg, -halfCore, -halfCore, coreSz, coreSz, 0, coreH, 1.0)
        nvgBeginPath(nvg)
        nvgCircle(nvg, 0, 0, halfCore)
        nvgFillPaint(nvg, paint)
        nvgFill(nvg)
        nvgRestore(nvg)
    end

    -- 边框描边
    nvgBeginPath(nvg)
    nvgCircle(nvg, cx, cy, halfSz + 1)
    nvgStrokeColor(nvg, nvgRGBA(160, 120, 220, 120))
    nvgStrokeWidth(nvg, 1.5)
    nvgStroke(nvg)
end

---@param nvg userdata
---@param path string
---@return integer
function DiskPreviewWidget:_getImage(nvg, path)
    if not path or #path == 0 then return 0 end
    if self.imgCache_[path] then return self.imgCache_[path] end
    local h = nvgCreateImage(nvg, path, 0)
    if h and h > 0 then
        self.imgCache_[path] = h
    end
    return h or 0
end

-- ============================================================================
-- 创建缩略图选择项
-- ============================================================================

local COLORS = GT.screenColors("pause")

---@param item DiskTexture
---@param isSelected boolean
---@param onSelect function
---@param thumbSize number
local function MakeThumb(item, isSelected, onSelect, thumbSize)
    local borderColor = isSelected
        and { 220, 180, 255, 255 }
        or  { 80, 60, 120, 120 }
    local borderW = isSelected and 2.5 or 1

    return UI.Panel {
        width = thumbSize, height = thumbSize,
        borderRadius = thumbSize / 2,
        borderWidth = borderW, borderColor = borderColor,
        overflow = "hidden",
        backgroundColor = { 20, 15, 35, 200 },
        backgroundImage = item.path,
        backgroundFit = "cover",
        transition = "borderColor 0.15s easeOut, borderWidth 0.15s easeOut, scale 0.1s easeOut",
        onPointerEnter = function(ev, self)
            if not isSelected then
                self:SetStyle({ borderColor = { 180, 140, 220, 200 } })
            end
        end,
        onPointerLeave = function(ev, self)
            if not isSelected then
                self:SetStyle({ borderColor = { 80, 60, 120, 120 } })
            end
        end,
        onPointerDown = function(ev, self) self:SetStyle({ scale = 0.92 }) end,
        onPointerUp = function(ev, self) self:SetStyle({ scale = 1.0 }) end,
        onClick = function()
            AudioManager.PlaySFX(SFX.UI_CLICK, 0.5)
            onSelect()
        end,
    }
end

-- ============================================================================
-- Create / Open
-- ============================================================================

---@param opts? { onClose?: function }
---@return Widget modal
function DiskStyleEditor.Create(opts)
    opts = opts or {}

    -- 当前选中
    local selRing = Settings.GetDiskRing()
    local selCore = Settings.GetDiskCore()

    -- 重建函数（选中变化时重建缩略图列表）
    local ringContainer, coreContainer
    ---@type Widget|nil
    local previewWidget
    local modal

    local isMobile = Settings.IsSmallScreen()
    local thumbSize = isMobile and 48 or 58
    local previewSize = isMobile and 110 or 140

    local function rebuildThumbs()
        if not ringContainer or not coreContainer then return end
        -- 更新预览路径
        if previewWidget then
            previewWidget:SetPaths(selRing, selCore)
        end
        -- Ring
        local ringKids = {}
        for _, item in ipairs(RINGS) do
            ringKids[#ringKids + 1] = MakeThumb(item, item.path == selRing, function()
                selRing = item.path
                rebuildThumbs()
            end, thumbSize)
        end
        ringContainer:ClearChildren()
        for _, kid in ipairs(ringKids) do ringContainer:AddChild(kid) end

        -- Core
        local coreKids = {}
        for _, item in ipairs(CORES) do
            coreKids[#coreKids + 1] = MakeThumb(item, item.path == selCore, function()
                selCore = item.path
                rebuildThumbs()
            end, thumbSize)
        end
        coreContainer:ClearChildren()
        for _, kid in ipairs(coreKids) do coreContainer:AddChild(kid) end
    end

    -- ── 预览 Widget（自定义 NanoVG 渲染，在 UI 渲染管线内） ──
    previewWidget = DiskPreviewWidget {
        width = previewSize + 8, height = previewSize + 8,
        alignSelf = "center",
        ringPath = selRing,
        corePath = selCore,
    }

    -- ── Ring 选择区 ──
    ringContainer = UI.Panel {
        flexDirection = "row", flexWrap = "wrap",
        gap = 6, padding = 4,
        justifyContent = "center",
        width = "100%",
    }

    -- ── Core 选择区 ──
    coreContainer = UI.Panel {
        flexDirection = "row", flexWrap = "wrap",
        gap = 6, padding = 4,
        justifyContent = "center",
        width = "100%",
    }

    -- ── 底部按钮 ──
    local btnRow = UI.Panel {
        flexDirection = "row", gap = 12, justifyContent = "center",
        width = "100%", paddingTop = 6,
        children = {
            UI.Button {
                text = "恢复默认", variant = "ghost",
                fontSize = FSC.Get("diskEditor.btn").size,
                fontFamily = FSC.Get("diskEditor.btn").face,
                width = 100, height = 34, borderRadius = 17,
                onClick = function()
                    AudioManager.PlaySFX(SFX.UI_CLICK, 0.5)
                    selRing = Settings.DEFAULT_DISK_RING
                    selCore = Settings.DEFAULT_DISK_CORE
                    rebuildThumbs()
                end,
            },
            UI.Button {
                text = "确认", variant = "primary",
                fontSize = FSC.Get("diskEditor.btn").size,
                fontFamily = FSC.Get("diskEditor.btn").face,
                width = 100, height = 34, borderRadius = 17,
                onClick = function()
                    AudioManager.PlaySFX(SFX.UI_CLICK, 0.7)
                    local ringVal = (selRing ~= Settings.DEFAULT_DISK_RING) and selRing or nil
                    local coreVal = (selCore ~= Settings.DEFAULT_DISK_CORE) and selCore or nil
                    Settings.SetDiskStyle(ringVal, coreVal)
                    print("[DiskStyleEditor] Saved: ring=" .. tostring(selRing) .. " core=" .. tostring(selCore))
                    if modal then modal:Close() end
                end,
            },
        }
    }

    -- ── 组装内容 ──
    local sectionFont = FSC.Get("diskEditor.section")

    local contentPanel = UI.Panel {
        width = "100%", padding = 10,
        gap = 8, alignItems = "center",
        paddingBottom = 16,
        children = {
            previewWidget,

            UI.Label {
                text = "外环纹理",
                fontSize = sectionFont.size, fontFamily = sectionFont.face,
                fontColor = { 200, 170, 240, 255 },
                alignSelf = "flexStart", paddingLeft = 4,
            },
            ringContainer,

            -- 分隔线
            UI.Panel {
                width = "90%", height = 1,
                backgroundColor = { 100, 70, 160, 60 },
                alignSelf = "center",
            },

            UI.Label {
                text = "内核纹理",
                fontSize = sectionFont.size, fontFamily = sectionFont.face,
                fontColor = { 200, 170, 240, 255 },
                alignSelf = "flexStart", paddingLeft = 4,
            },
            coreContainer,

            btnRow,
        },
    }

    -- 用 ScrollView 包裹，防止内容溢出
    local scrollView = UI.ScrollView {
        flex = 1, width = "100%",
        scrollY = true, bounces = false,
        children = { contentPanel },
    }

    modal = UI.Modal {
        title = "律盘风格",
        size = "xl",
        children = { scrollView },
        onClose = function()
            if opts.onClose then opts.onClose() end
        end,
    }

    modal.OnWheel = function(self, dx, dy)
        scrollView:OnWheel(dx, dy)
    end

    ModalGlow.attach(modal, {
        borderColor = { 100, 60, 180, 100 },
    })

    -- 初始构建缩略图
    rebuildThumbs()

    return modal
end

return DiskStyleEditor
