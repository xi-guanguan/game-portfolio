-- ============================================================================
-- SpriteCache.lua — 角色精灵预加载与查询
-- 加载 16 MBTI + 27 SBTI 全部角色立绘到 ImageCache
-- ============================================================================

local ImageCache = require("urhox-libs/UI/Core/ImageCache")

local SC = {}

--- 所有 MBTI 代码列表（16个）
local MBTI_IDS = {
    "ENFJ", "ENFP", "ENTJ", "ENTP",
    "ESFJ", "ESFP", "ESTJ", "ESTP",
    "INFJ", "INFP", "INTJ", "INTP",
    "ISFJ", "ISFP", "ISTJ", "ISTP",
}

--- 所有 SBTI 代码列表（27个）
local SBTI_IDS = {
    "ATM-ER", "BOSS", "CTRL", "DEAD", "DIOR-S", "DRUNK", "FAKE",
    "FUCK", "GOGO", "HHHH", "IMFW", "IMSB", "JOKER", "LOVE-R",
    "MALO", "MONK", "MUM", "OH-NO", "OJBK", "POOR", "SEXY",
    "SHIT", "SOLO", "THAN-K", "THIN-K", "WOC", "ZZZZ",
}

--- ID → 图片路径映射（缓存）
local pathCache_ = {}

--- 获取角色图片路径
---@param typeId string MBTI 代码（如 "ENFJ"）或 SBTI 代码（如 "BOSS"）
---@param isEnemy boolean|nil 是否敌方
---@return string path 资源路径
local function getPath(typeId, isEnemy)
    local key = (isEnemy and "sbti_" or "mbti_") .. typeId
    if pathCache_[key] then return pathCache_[key] end

    local path
    if isEnemy then
        path = "image/sbti_" .. typeId .. ".png"
    else
        path = "image/mbti_" .. typeId .. ".png"
    end
    pathCache_[key] = path
    return path
end

--- 预加载所有角色精灵（在 Start 时调用一次）
function SC.preload()
    for _, id in ipairs(MBTI_IDS) do
        local path = getPath(id, false)
        local handle = ImageCache.Get(path)
        if handle == 0 then
            print(string.format("[SpriteCache] WARN: failed to load MBTI sprite: %s", path))
        end
    end
    for _, id in ipairs(SBTI_IDS) do
        local path = getPath(id, true)
        local handle = ImageCache.Get(path)
        if handle == 0 then
            print(string.format("[SpriteCache] WARN: failed to load SBTI sprite: %s", path))
        end
    end
    print(string.format("[SpriteCache] Preloaded %d MBTI + %d SBTI sprites",
        #MBTI_IDS, #SBTI_IDS))
end

--- 获取角色精灵图片 handle
---@param typeId string MBTI 或 SBTI 代码
---@param isEnemy boolean|nil
---@return number handle NanoVG 图片句柄（0=失败）
function SC.getSprite(typeId, isEnemy)
    return ImageCache.Get(getPath(typeId, isEnemy))
end

--- 获取角色精灵原始尺寸
---@param typeId string
---@param isEnemy boolean|nil
---@return number w, number h
function SC.getSpriteSize(typeId, isEnemy)
    return ImageCache.GetSize(getPath(typeId, isEnemy))
end

return SC
