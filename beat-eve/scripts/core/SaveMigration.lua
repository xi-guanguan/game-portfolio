-- ============================================================================
-- SaveMigration - 存档版本迁移运行器
-- 提供通用的链式迁移机制，各存档模块共用
-- ============================================================================

local SaveMigration = {}

--- 运行链式迁移
--- 将 data 从 data._version (默认1) 逐步迁移到 currentVersion
--- 每步迁移用 pcall 保护，失败不中断后续步骤
---@param data table 存档数据 (会被原地修改)
---@param currentVersion number 当前版本号
---@param migrations table<number, function> 迁移函数表, key=源版本号, value=function(data)
---@param moduleName string 模块名 (用于日志)
---@return table data 迁移后的数据
function SaveMigration.Run(data, currentVersion, migrations, moduleName)
    local dataVersion = data._version or 1

    if dataVersion >= currentVersion then
        data._version = currentVersion
        return data
    end

    print("[SaveMigration] " .. moduleName .. ": v" .. dataVersion .. " -> v" .. currentVersion)

    for v = dataVersion, currentVersion - 1 do
        if migrations[v] then
            local ok, err = pcall(migrations[v], data)
            if ok then
                print("[SaveMigration] " .. moduleName .. ": step v" .. v .. " -> v" .. (v + 1) .. " OK")
            else
                print("[SaveMigration] " .. moduleName .. ": step v" .. v .. " -> v" .. (v + 1) .. " FAILED: " .. tostring(err))
            end
        end
    end

    data._version = currentVersion
    return data
end

return SaveMigration

