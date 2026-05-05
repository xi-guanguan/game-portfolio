-- ============================================================================
-- 数值混淆模块
-- 防止 GameGuardian / Cheat Engine 等内存扫描工具直接搜索到数值
--
-- 用法：
--   local G = SecureVars.new({ score = 0, cScore = 10 })
--   G.score = 100       -- 写入（内部 XOR 混淆存储）
--   print(G.score)      -- 读取（自动解码，返回 100）
--   G.score = G.score + 50  -- 正常算术
--
-- 原理：
--   每个字段的真实值 v 存储为 v XOR random_key
--   每次写入都换 key，内存中永远看不到稳定明文
--   搜索 "100" 找不到，因为存的是 100 XOR 随机大数
-- ============================================================================

local SecureVars = {}

--- 创建安全变量组
---@param initValues table  初始键值对，如 { score = 0, cScore = 10 }
---@return table proxy      透明代理，像普通 table 一样读写
function SecureVars.new(initValues)
    local keys   = {}   -- field -> xor key
    local stored = {}   -- field -> value XOR key

    local function encode(field, value)
        local k = math.random(100000, 999999999)
        keys[field]   = k
        stored[field] = value ~ k
    end

    -- 初始化
    for field, value in pairs(initValues or {}) do
        encode(field, value)
    end

    local proxy = {}
    local mt = {
        __newindex = function(_, field, value)
            encode(field, value)
        end,
        __index = function(_, field)
            local k = keys[field]
            if k == nil then return nil end
            return stored[field] ~ k
        end,
    }
    setmetatable(proxy, mt)
    return proxy
end

return SecureVars
