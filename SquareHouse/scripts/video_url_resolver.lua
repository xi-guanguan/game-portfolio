-- ============================================================================
-- video_url_resolver.lua — 视频 URL 解析器 (v0.9.36 直通模式)
--
-- v0.9.35 的探测式 CDN 直连方案已证实不可行：
--   1. WASM 下 AsyncLoad 返回假阳性（result=0 但 URL 实际不可达）
--   2. 项目资源的 CDN base URL 在 manifest 中不存在（部署时才注入）
--   3. Lua 侧没有任何 API 能获取运行时的 CDN base URL
--
-- 当前策略：直通模式，resolve() 始终返回虚拟路径（恢复 v0.9.34 行为）
-- 保留 setBaseUrl() 接口，以便将来引擎提供 API 后可以启用 CDN 直连
-- ============================================================================

local CdnMap = require("video_cdn_map")

local M = {}

local confirmedBase_ = nil  -- 手动设置的 CDN base URL（当前未使用）

--- 获取虚拟路径对应的 CDN 文件名
---@param virtualPath string 如 "video/title_loop.mp4"
---@return string|nil cdnFilename 如 "ETF-SWULtIT8yfaA6wkgloKI-5b3a665b.mp4"
local function getCdnFilename(virtualPath)
    return CdnMap.files[virtualPath]
end

-- ============================================================================
-- 公开 API
-- ============================================================================

--- 解析虚拟路径为最终可用的 URL
--- 当前直通模式：始终返回虚拟路径
--- 如果手动设置了 CDN base URL，则返回 HTTPS 直链
---@param virtualPath string 如 "video/title_loop.mp4"
---@return string resolvedUrl
function M.resolve(virtualPath)
    if confirmedBase_ then
        local cdnFilename = getCdnFilename(virtualPath)
        if cdnFilename then
            return confirmedBase_ .. cdnFilename
        end
    end
    return virtualPath
end

--- 启动探测（当前为空操作，立即回调）
---@param onComplete fun(success: boolean)|nil
function M.startProbe(onComplete)
    print("[VideoResolver] 直通模式：跳过 CDN 探测，使用虚拟路径")
    if onComplete then onComplete(false) end
end

--- 手动设置 CDN base URL（跳过探测，用于已知 URL 的场景）
---@param baseUrl string 以 / 结尾的 base URL
function M.setBaseUrl(baseUrl)
    confirmedBase_ = baseUrl
    print("[VideoResolver] 手动设置 CDN base URL: " .. baseUrl)
end

--- 检查是否已确认 CDN base URL
---@return boolean
function M.isReady()
    return confirmedBase_ ~= nil
end

--- 检查是否已放弃 CDN（直通模式始终为 true）
---@return boolean
function M.isFailed()
    return confirmedBase_ == nil
end

--- 返回确认的 CDN base URL（如果有）
---@return string|nil
function M.getBaseUrl()
    return confirmedBase_
end

return M
