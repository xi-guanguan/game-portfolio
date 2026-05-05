-- ============================================================================
-- DMPanel — DrawingMachine 渲染面板
-- 继承 UI.Panel，在 Render 中用 DrawingMachine 替代纯色填充
--
-- 用法:
--   local DMPanel = require("widgets.DMPanel")
--   DMPanel { preset = "紫对话框", width = 300, height = 60, children = {...} }
--   DMPanel { configKey = "map.topBar", width = "100%", height = "100%" }
--   DMPanel { catalogKey = "marble_1", width = 230, height = 48 }
--   DMPanel { dmParams = { hue=270, saturation=80, ... }, width = 200, height = 100 }
--
-- 支持所有 UI.Panel 的 props（children, padding, margin, flexDirection 等）
-- 额外 props:
--   configKey    string    UIMaterialConfig 配置键（优先级最高，自动查表填充参数）
--   preset       string    DrawingMachine 预设名称（互斥 catalogKey/dmParams）
--   catalogKey   string    TEXTURE_CATALOG 键名（互斥 preset/dmParams）
--   dmParams     table     自定义 DrawingMachine 参数表（与 preset/catalogKey 互斥）
--   tintColor    table     染色 {r,g,b,a}（仅 catalogKey 模式有效）
--   dmAlpha      number    整体透明度 0~255（默认 255）
--   cornerRadius number    覆盖预设的 cornerRadius（可选）
--   dmOpts       table     额外参数传给 RenderCatalogPanel/RenderAuto（可选）
--
-- v1.3 — 2026-03-09  新增 configKey 支持 UIMaterialConfig 配置中心
-- v1.4 — 2026-03-09  版本号驱动自动刷新：配置面板改参数后退出即可看到效果
-- ============================================================================

local UI = require("urhox-libs/UI")
local DM = require("core.DrawingMachine")

local DMPanel = UI.Panel:Extend("DMPanel")

--- 懒加载 UIMaterialConfig（避免循环引用）
---@type table|nil
local _UMC = nil
local function getUMC()
    if not _UMC then
        _UMC = require("core.UIMaterialConfig")
    end
    return _UMC
end

--- 懒加载用户方案（避免循环引用）
---@type table|nil
local _userSchemes = nil
local function getUserSchemes()
    if not _userSchemes then
        -- 延迟加载 StyleLab 方案管理器
        local ok, mgr = pcall(require, "core.UserSchemeManager")
        if ok and mgr then
            _userSchemes = mgr
        end
    end
    return _userSchemes
end

function DMPanel:Init(props)
    props = props or {}

    -- configKey 模式：从 UIMaterialConfig 查表，填充缺失字段
    local cfgKey = props.configKey
    if cfgKey then
        local cfg = getUMC().get(cfgKey)
        if cfg then
            -- 配置表中的字段作为默认值，props 中的显式值优先
            for k, v in pairs(cfg) do
                if props[k] == nil then
                    props[k] = v
                end
            end
        else
            print("[DMPanel] WARNING: configKey not found in UIMaterialConfig: " .. tostring(cfgKey))
        end
    end
    -- 记住 configKey 用于版本号检测
    self.configKey_ = cfgKey
    self.cfgVersion_ = cfgKey and getUMC().version() or 0
    props.configKey = nil  -- 不传给 Panel 基类

    -- 提取 DM 专属 props（不传给 Panel 基类）
    self.dmPreset_      = props.preset
    self.dmCatalogKey_  = props.catalogKey
    self.dmParams_      = props.dmParams
    self.dmTintColor_   = props.tintColor
    self.dmAlpha_       = props.dmAlpha or 255
    self.dmCornerRadius_ = props.cornerRadius
    self.dmOpts_        = props.dmOpts

    -- 解析 userScheme → dmParams
    if props.userScheme then
        self.dmUserScheme_ = props.userScheme
        self:_resolveUserScheme()
    end
    props.userScheme = nil

    -- 解析渲染参数
    self:_resolveDMParams()

    -- 清理不属于 Panel 的 props
    props.preset       = nil
    props.catalogKey   = nil
    props.dmParams     = nil
    props.tintColor    = nil
    props.dmAlpha      = nil
    props.dmOpts       = nil

    -- 调用 Panel 基类 Init
    if not props.backgroundColor then
        props.backgroundColor = { 0, 0, 0, 0 }
    end

    UI.Panel.Init(self, props)
end

--- 解析 userScheme 名称 → dmParams
function DMPanel:_resolveUserScheme()
    local schemeName = self.dmUserScheme_
    if not schemeName then return end
    local mgr = getUserSchemes()
    if mgr then
        local schemeParams = mgr.get(schemeName)
        if schemeParams then
            self.dmPreset_ = nil
            self.dmParams_ = schemeParams
        else
            print("[DMPanel] WARNING: userScheme not found: " .. tostring(schemeName))
        end
    end
end

--- 解析并缓存 DM 渲染参数
function DMPanel:_resolveDMParams()
    if self.dmPreset_ then
        local p = DM.PRESETS[self.dmPreset_]
        if p then
            self.resolvedParams_ = p
        else
            print("[DMPanel] WARNING: preset not found: " .. tostring(self.dmPreset_))
            self.resolvedParams_ = nil
        end
    elseif self.dmCatalogKey_ then
        self.resolvedParams_ = nil
    elseif self.dmParams_ then
        self.resolvedParams_ = self.dmParams_
    else
        self.resolvedParams_ = nil
    end
end

--- 检查 UMC 版本号，版本变化时自动刷新
function DMPanel:_checkConfigVersion()
    if not self.configKey_ then return end
    local curVer = getUMC().version()
    if curVer ~= self.cfgVersion_ then
        self.cfgVersion_ = curVer
        self:ApplyConfig(self.configKey_)
    end
end

--- 覆盖 Panel 的 Render：用 DrawingMachine 替代 RenderFullBackground
function DMPanel:Render(nvg)
    -- 版本号检测：UMC 配置变化时自动刷新
    self:_checkConfigVersion()

    local l = self:GetAbsoluteLayout()
    if not l or l.w <= 0 or l.h <= 0 then return end

    local x, y, w, h = l.x, l.y, l.w, l.h
    local cr = self.dmCornerRadius_

    if self.dmCatalogKey_ then
        local opts = {
            tintColor    = self.dmTintColor_,
            alpha        = self.dmAlpha_,
            cornerRadius = cr or 0,
        }
        if self.dmOpts_ then
            for k, v in pairs(self.dmOpts_) do opts[k] = v end
        end
        -- imgTint HSB → tintColor 转换（编辑器"图片染色"功能）
        if opts.imgTintEnable and opts.imgTintHue then
            local r, g, b = DM.HueTone(
                opts.imgTintHue or 0,
                opts.imgTintSat or 100,
                opts.imgTintBright or 100
            )
            opts.tintColor = { r, g, b, opts.imgTintAlpha or 255 }
        end
        DM.RenderCatalogPanel(nvg, x, y, w, h, self.dmCatalogKey_, opts)
    elseif self.resolvedParams_ then
        local needAlpha = self.dmAlpha_ < 255
        if needAlpha then
            nvgSave(nvg)
            nvgGlobalAlpha(nvg, self.dmAlpha_ / 255.0)
        end

        local params = self.resolvedParams_
        if cr or self.dmOpts_ then
            local merged = {}
            for k, v in pairs(params) do merged[k] = v end
            if cr then merged.cornerRadius = cr end
            if self.dmOpts_ then
                for k, v in pairs(self.dmOpts_) do merged[k] = v end
            end
            params = merged
        end
        DM.RenderAuto(nvg, x, y, w, h, params)

        if needAlpha then
            nvgRestore(nvg)
        end
    else
        self:RenderFullBackground(nvg)
    end
end

--- 运行时切换预设
---@param presetName string
function DMPanel:SetPreset(presetName)
    self.dmPreset_     = presetName
    self.dmCatalogKey_ = nil
    self.dmParams_     = nil
    self.dmUserScheme_ = nil
    self:_resolveDMParams()
end

--- 运行时切换 Catalog
---@param catalogKey string
---@param tintColor? table {r,g,b,a}
function DMPanel:SetCatalog(catalogKey, tintColor)
    self.dmPreset_     = nil
    self.dmCatalogKey_ = catalogKey
    self.dmTintColor_  = tintColor
    self.dmParams_     = nil
    self.dmUserScheme_ = nil
    self:_resolveDMParams()
end

--- 运行时切换自定义参数
---@param params table
function DMPanel:SetDMParams(params)
    self.dmPreset_     = nil
    self.dmCatalogKey_ = nil
    self.dmParams_     = params
    self.dmUserScheme_ = nil
    self:_resolveDMParams()
end

--- 运行时通过 configKey 重新加载配置（从 UIMaterialConfig 查表）
---@param configKey string
function DMPanel:ApplyConfig(configKey)
    local cfg = getUMC().get(configKey)
    if not cfg then
        print("[DMPanel] WARNING: configKey not found: " .. tostring(configKey))
        return
    end
    self.dmPreset_       = cfg.preset
    self.dmCatalogKey_   = cfg.catalogKey
    self.dmParams_       = cfg.dmParams
    self.dmTintColor_    = cfg.tintColor
    self.dmAlpha_        = cfg.dmAlpha or 255
    self.dmCornerRadius_ = cfg.cornerRadius
    self.dmOpts_         = cfg.dmOpts

    -- userScheme 支持
    if cfg.userScheme then
        self.dmUserScheme_ = cfg.userScheme
        self:_resolveUserScheme()
    else
        self.dmUserScheme_ = nil
    end

    self:_resolveDMParams()
end

return DMPanel
