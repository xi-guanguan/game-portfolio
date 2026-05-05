-- ============================================================================
-- i18n - 国际化文本查找模块
-- 用法: T("battle.damage_dealt", { damage = 42 })
-- 字符串表: docs/{locale}.json  ← 用户可直接编辑（符号链接到 scripts/i18n/）
-- ============================================================================

local i18n = {}

local cjson = cjson ---@diagnostic disable-line: undefined-global

local strings_ = {}
local currentLocale_ = "zh"
local fallbackLocale_ = "zh"

--- 从资源目录加载 JSON 字符串表
---@param locale string
---@return boolean
local function loadLocaleJSON(locale)
    local path = "i18n/" .. locale .. ".json"
    local file = cache:GetFile(path)
    if not file then
        print("[i18n] File not found: " .. path)
        return false
    end
    local jsonStr = file:ReadString()
    file:Close()
    if not jsonStr or jsonStr == "" then
        print("[i18n] Empty file: " .. path)
        return false
    end
    local ok, tbl = pcall(cjson.decode, jsonStr)
    if ok and type(tbl) == "table" then
        strings_[locale] = tbl
        print("[i18n] Loaded " .. path .. " (" .. #jsonStr .. " bytes)")
        return true
    else
        print("[i18n] JSON parse error in " .. path .. ": " .. tostring(tbl))
        return false
    end
end

--- 初始化语言环境
---@param locale string|nil  "zh" (默认), "en", etc.
function i18n.Init(locale)
    currentLocale_ = locale or "zh"
    if not loadLocaleJSON(currentLocale_) then
        print("[i18n] Failed to load locale: " .. currentLocale_)
    end
    -- 始终加载 fallback
    if currentLocale_ ~= fallbackLocale_ then
        loadLocaleJSON(fallbackLocale_)
    end
end

--- 文本查找（核心函数）
---@param key string  点分隔 key，如 "battle.damage_dealt"
---@param params table|nil  模板插值参数，如 { damage = 5 }
---@return string
function i18n.T(key, params)
    local s = (strings_[currentLocale_] and strings_[currentLocale_][key])
           or (strings_[fallbackLocale_] and strings_[fallbackLocale_][key])
    if not s then
        print("[i18n] MISSING KEY: " .. key)
        return "[" .. key .. "]"
    end
    if not params then return s end
    -- 模板插值: {name} -> params.name
    -- ⚠️ gsub 返回 (string, count) 两个值，必须加括号丢弃 count，
    --    否则 table.insert(t, T(...)) 会被展开为三参数形式导致报错
    return (s:gsub("{(%w+)}", function(k)
        local v = params[k]
        if v == nil then return "{" .. k .. "}" end
        return tostring(v)
    end))
end

--- 获取当前语言
---@return string
function i18n.GetLocale()
    return currentLocale_
end

return i18n
