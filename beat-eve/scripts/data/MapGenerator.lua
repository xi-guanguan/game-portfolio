-- ============================================================================
-- MapGenerator - 竖向网状地图随机生成器
-- 根据策划文档规则生成18层网状地图（前3层tier-0入门区）
-- ============================================================================

local MapData = require("data.MapData")
local SeedManager = require("core.SeedManager")

local MapGenerator = {}

-- ============================================================================
-- 工具函数
-- ============================================================================

--- 按权重随机选择（排序键保证种子确定性）
---@param weights table { [key] = weight }
---@return string key
local function WeightedRandom(weights)
    -- 排序键，确保 pairs 遍历顺序不影响种子确定性
    local sorted = {}
    local total = 0
    for k, w in pairs(weights) do
        sorted[#sorted + 1] = k
        total = total + w
    end
    if total <= 0 then return nil end
    table.sort(sorted)

    local r = SeedManager.Random("map") * total
    local acc = 0
    for _, k in ipairs(sorted) do
        acc = acc + weights[k]
        if r <= acc then
            return k
        end
    end
    -- fallback
    for k, _ in pairs(weights) do
        return k
    end
end

--- 浅拷贝表
local function ShallowCopy(t)
    local out = {}
    for k, v in pairs(t) do out[k] = v end
    return out
end

--- 检查数组是否包含某值
local function ArrayContains(arr, val)
    for _, v in ipairs(arr) do
        if v == val then return true end
    end
    return false
end

-- ============================================================================
-- 地图生成
-- ============================================================================

--- 生成一局完整地图
---@return table mapData { layers = { [layerIdx] = { nodes = {...}, ... } }, edges = {...} }
function MapGenerator.Generate()
    -- 种子由 SeedManager 统一管理，不再在这里初始化

    local map = {
        totalLayers = MapData.TOTAL_LAYERS,
        layers = {},   -- layers[i] = { nodes = { {id, type, x, ...}, ... } }
        edges = {},    -- { {fromId, toId}, ... }
    }

    -- Step 1: 生成每层节点数量
    for layer = 1, MapData.TOTAL_LAYERS do
        local minN, maxN = MapData.GetNodeCount(layer)
        local count = minN
        if maxN > minN then
            count = SeedManager.Random("map", minN, maxN)
        end
        map.layers[layer] = { nodes = {} }
        for i = 1, count do
            local nodeId = string.format("L%d_N%d", layer, i)
            table.insert(map.layers[layer].nodes, {
                id = nodeId,
                layer = layer,
                index = i,        -- 在本层中的位置 (1-based, 从左到右)
                type = nil,       -- 待分配
            })
        end
    end

    -- Step 2: 分配节点类型
    MapGenerator._AssignNodeTypes(map)

    -- Step 3: 生成连线
    MapGenerator._GenerateEdges(map)

    -- Step 4: 验证连通性
    MapGenerator._ValidateConnectivity(map)

    -- Step 5: 计算节点水平位置 (0~1 范围, 用于渲染)
    MapGenerator._CalculatePositions(map)

    print("[MapGenerator] Generated map: " .. MapData.TOTAL_LAYERS .. " layers")
    for layer = 1, MapData.TOTAL_LAYERS do
        local types = {}
        for _, node in ipairs(map.layers[layer].nodes) do
            table.insert(types, node.type)
        end
        print("  Layer " .. layer .. " (Day " .. MapData.GetCountdownDay(layer) .. "): " .. table.concat(types, ", "))
    end

    return map
end

-- ============================================================================
-- Step 2: 节点类型分配
-- ============================================================================

function MapGenerator._AssignNodeTypes(map)
    local lastShopLayer = 0  -- 上次商店出现的层

    for layer = 1, MapData.TOTAL_LAYERS do
        local nodes = map.layers[layer].nodes

        -- 固定规则: Layer 1-3 全部战斗（tier-0入门区）
        if layer <= 3 then
            for _, node in ipairs(nodes) do
                node.type = "battle"
            end
            goto continue
        end

        if layer == 18 then
            -- Layer 18: Boss（原15）
            nodes[1].type = "boss"
            goto continue
        end

        -- Layer 17: Boss前休息，所有节点固定为休息（原14）
        if layer == 17 then
            for _, node in ipairs(nodes) do
                node.type = "rest"
            end
            goto continue
        end

        -- Layer 10: 至少1个休息（原7）
        local needRest = (layer == 10)
        -- Layer 13: 至少1个精英（原10）
        local needElite = (layer == 13)

        -- 先处理固定约束
        local fixedIndices = {}
        if needRest then
            local restIdx = SeedManager.Random("map", 1, #nodes)
            nodes[restIdx].type = "rest"
            fixedIndices[restIdx] = true
        end
        if needElite then
            -- 找一个还没分配的位置
            local available = {}
            for i, n in ipairs(nodes) do
                if not fixedIndices[i] then
                    table.insert(available, i)
                end
            end
            if #available > 0 then
                local idx = available[SeedManager.Random("map", 1, #available)]
                nodes[idx].type = "elite"
                fixedIndices[idx] = true
            end
        end

        -- 其余节点按概率分配
        for i, node in ipairs(nodes) do
            if not fixedIndices[i] then
                local weights = ShallowCopy(MapData.GetBaseWeights())

                -- Layer 4: 禁止战斗（刚过tier-0区域，确保多样性）
                if layer == 4 then
                    weights.battle = 0
                end

                -- Layer 1-7 不出现精英（原1-4，+3偏移）
                if layer <= 7 then
                    weights.elite = 0
                end

                -- 后半段调整（原layer>=10，+3偏移）
                if layer >= 13 then
                    for k, adj in pairs(MapData.LateGameAdjust) do
                        weights[k] = math.max(0, (weights[k] or 0) + adj)
                    end
                end

                -- 商店间隔约束（两个商店间至少隔2层）
                if layer - lastShopLayer < 2 then
                    weights.shop = 0
                end

                node.type = WeightedRandom(weights)
            end
        end

        -- 记录商店层
        for _, node in ipairs(nodes) do
            if node.type == "shop" then
                lastShopLayer = layer
                break
            end
        end

        -- 路径多样性保障：同一层不能全部相同类型（跳过固定约束节点）
        if #nodes >= 2 then
            local allSame = true
            local firstType = nodes[1].type
            for i = 2, #nodes do
                if nodes[i].type ~= firstType then
                    allSame = false
                    break
                end
            end
            if allSame then
                -- 只改非固定约束的节点
                local changeableCandidates = {}
                for i = 1, #nodes do
                    if not fixedIndices[i] then
                        table.insert(changeableCandidates, i)
                    end
                end
                -- 如果所有节点都是固定的，跳过多样性检查（保持约束优先）
                if #changeableCandidates > 0 then
                    local changeIdx = changeableCandidates[SeedManager.Random("map", 1, #changeableCandidates)]
                    local weights = ShallowCopy(MapData.GetBaseWeights())
                    weights[firstType] = 0  -- 排除当前类型
                    if layer == 4 then weights.battle = 0 end
                    if layer <= 7 then weights.elite = 0 end
                    if layer - lastShopLayer < 2 then weights.shop = 0 end
                    local newType = WeightedRandom(weights)
                    if newType then
                        nodes[changeIdx].type = newType
                    end
                end
            end
        end

        ::continue::
    end
end

-- ============================================================================
-- Step 3: 连线生成（杀戮尖塔逐层连接风格）
-- 规则参考杀戮尖塔文档：
--   每个节点最多导出3个连接，最多导入3个连接
--   导出1个的最多(60%)，2个(30%)，3个(10%)
--   连接只到附近节点(±1索引)，保证不交叉
-- ============================================================================

function MapGenerator._GenerateEdges(map)
    map.edges = {}

    for layer = 1, MapData.TOTAL_LAYERS - 1 do
        local curNodes = map.layers[layer].nodes
        local nextNodes = map.layers[layer + 1].nodes
        local curCount = #curNodes
        local nextCount = #nextNodes

        -- connections[i] = 当前层节点 i 连接到下一层的目标索引列表(已排序)
        local connections = {}
        for i = 1, curCount do connections[i] = {} end

        -- hasIncoming[j] = 下一层节点 j 是否有入边
        local hasIncoming = {}
        for j = 1, nextCount do hasIncoming[j] = false end

        -- Step A: 为每个节点分配连接
        for i = 1, curCount do
            -- 计算"自然目标"：按位置比例映射到下一层
            local ratio = curCount == 1 and 0.5 or (i - 1) / (curCount - 1)
            local targetFloat = 1 + ratio * (nextCount - 1)
            local naturalTarget = math.max(1, math.min(nextCount, math.floor(targetFloat + 0.5)))

            -- 决定连接数: 1个(60%), 2个(30%), 3个(10%)
            local roll = SeedManager.Random("map")
            local numConns = 1
            if roll < 0.10 then
                numConns = 3
            elseif roll < 0.40 then
                numConns = 2
            end

            -- 主连接: 自然目标
            local targets = { naturalTarget }
            hasIncoming[naturalTarget] = true

            -- 额外连接: 向右邻居
            if numConns >= 2 and naturalTarget < nextCount then
                targets[#targets + 1] = naturalTarget + 1
                hasIncoming[naturalTarget + 1] = true
            elseif numConns >= 2 and naturalTarget > 1 then
                -- 右边没空间，向左
                table.insert(targets, 1, naturalTarget - 1)
                hasIncoming[naturalTarget - 1] = true
            end

            -- 第三条连接: 向左邻居
            if numConns >= 3 and naturalTarget > 1 and not ArrayContains(targets, naturalTarget - 1) then
                table.insert(targets, 1, naturalTarget - 1)
                hasIncoming[naturalTarget - 1] = true
            elseif numConns >= 3 and naturalTarget + 1 <= nextCount and not ArrayContains(targets, naturalTarget + 1) then
                targets[#targets + 1] = naturalTarget + 1
                hasIncoming[naturalTarget + 1] = true
            end

            table.sort(targets)
            connections[i] = targets
        end

        -- Step B: 去除交叉边
        -- 规则: 从左到右扫描所有边，to值必须单调不递减
        local allEdges = {}
        for i = 1, curCount do
            for _, t in ipairs(connections[i]) do
                allEdges[#allEdges + 1] = { from = i, to = t }
            end
        end
        table.sort(allEdges, function(a, b)
            if a.from == b.from then return a.to < b.to end
            return a.from < b.from
        end)

        -- 过滤: 只保留 to 单调不递减的边
        local maxTo = 0
        local validEdges = {}
        for _, edge in ipairs(allEdges) do
            if edge.to >= maxTo then
                validEdges[#validEdges + 1] = edge
                maxTo = edge.to
            end
            -- else: 这条边会交叉，跳过
        end

        -- 重建 connections
        for i = 1, curCount do connections[i] = {} end
        hasIncoming = {}
        for j = 1, nextCount do hasIncoming[j] = false end

        for _, edge in ipairs(validEdges) do
            connections[edge.from][#connections[edge.from] + 1] = edge.to
            hasIncoming[edge.to] = true
        end

        -- Step C: 确保每个当前层节点至少有1条出边
        for i = 1, curCount do
            if #connections[i] == 0 then
                -- 找一个不交叉的最小目标
                local minValid = 1
                for j = 1, i - 1 do
                    for _, t in ipairs(connections[j]) do
                        if t > minValid then minValid = t end
                    end
                end
                local target = math.max(minValid, math.min(nextCount, i))
                target = math.min(target, nextCount)
                connections[i] = { target }
                hasIncoming[target] = true
            end
        end

        -- Step D: 确保每个下一层节点至少有1条入边
        for j = 1, nextCount do
            if not hasIncoming[j] then
                -- 找最近的、不交叉的上层节点
                local bestFrom = nil
                local bestDist = math.huge

                for i = 1, curCount do
                    local dist = math.abs(i - j)
                    if dist < bestDist then
                        -- 不交叉检查: i连接j不能与已有连接交叉
                        local wouldCross = false
                        for other = 1, curCount do
                            if other ~= i then
                                for _, otherT in ipairs(connections[other]) do
                                    if (i < other and j > otherT) or (i > other and j < otherT) then
                                        wouldCross = true
                                        break
                                    end
                                end
                            end
                            if wouldCross then break end
                        end
                        if not wouldCross then
                            bestDist = dist
                            bestFrom = i
                        end
                    end
                end

                if not bestFrom then
                    -- 实在找不到不交叉的，用最近的(允许轻微交叉)
                    bestFrom = math.max(1, math.min(curCount, j))
                end

                connections[bestFrom][#connections[bestFrom] + 1] = j
                table.sort(connections[bestFrom])
                hasIncoming[j] = true
            end
        end

        -- Step E: 写入 edges（去重）
        local seen = {}
        for i = 1, curCount do
            for _, j in ipairs(connections[i]) do
                local key = i .. "_" .. j
                if not seen[key] then
                    seen[key] = true
                    table.insert(map.edges, { from = curNodes[i].id, to = nextNodes[j].id })
                end
            end
        end
    end
end

-- ============================================================================
-- Step 4: 验证连通性
-- ============================================================================

function MapGenerator._ValidateConnectivity(map)
    -- 构建邻接表
    local adj = {}
    for _, edge in ipairs(map.edges) do
        if not adj[edge.from] then adj[edge.from] = {} end
        table.insert(adj[edge.from], edge.to)
    end

    -- BFS 从所有起点（支持多起点）
    local visited = {}
    local queue = {}
    for _, startNode in ipairs(map.layers[1].nodes) do
        visited[startNode.id] = true
        queue[#queue + 1] = startNode.id
    end
    local head = 1

    while head <= #queue do
        local cur = queue[head]
        head = head + 1
        if adj[cur] then
            for _, next in ipairs(adj[cur]) do
                if not visited[next] then
                    visited[next] = true
                    table.insert(queue, next)
                end
            end
        end
    end

    -- 检查所有节点可达
    local allReachable = true
    for layer = 1, MapData.TOTAL_LAYERS do
        for _, node in ipairs(map.layers[layer].nodes) do
            if not visited[node.id] then
                print("[MapGenerator] WARNING: Node " .. node.id .. " unreachable! Fixing...")
                allReachable = false
                -- 修复：连接到上一层的随机节点
                if layer > 1 then
                    local prevNodes = map.layers[layer - 1].nodes
                    local fromNode = prevNodes[SeedManager.Random("map", 1, #prevNodes)]
                    table.insert(map.edges, { from = fromNode.id, to = node.id })
                end
            end
        end
    end

    if allReachable then
        print("[MapGenerator] Connectivity check: OK")
    end
end

-- ============================================================================
-- Step 5: 计算水平位置
-- ============================================================================

function MapGenerator._CalculatePositions(map)
    for layer = 1, MapData.TOTAL_LAYERS do
        local nodes = map.layers[layer].nodes
        local count = #nodes
        for i, node in ipairs(nodes) do
            if count == 1 then
                -- 单节点也加小偏移，避免全部居中成一条直线
                node.x = 0.5 + (SeedManager.Random("map") - 0.5) * 0.08
            else
                -- 均匀分布基础 + 随机偏移
                local baseX = 0.15 + (i - 1) / (count - 1) * 0.7
                -- 计算节点间距，偏移量不超过间距的35%，避免重叠
                local spacing = 0.7 / (count - 1)
                local jitter = (SeedManager.Random("map") - 0.5) * spacing * 0.35
                node.x = math.max(0.08, math.min(0.92, baseX + jitter))
            end
        end
    end
end

-- ============================================================================
-- 辅助查询
-- ============================================================================

--- 根据ID查找节点
---@param map table
---@param nodeId string
---@return table|nil node
function MapGenerator.FindNode(map, nodeId)
    for layer = 1, map.totalLayers do
        for _, node in ipairs(map.layers[layer].nodes) do
            if node.id == nodeId then
                return node
            end
        end
    end
    return nil
end

--- 获取某节点的所有后继节点ID
---@param map table
---@param nodeId string
---@return string[] nextIds
function MapGenerator.GetNextNodes(map, nodeId)
    local result = {}
    for _, edge in ipairs(map.edges) do
        if edge.from == nodeId then
            table.insert(result, edge.to)
        end
    end
    return result
end

--- 获取某节点的所有前驱节点ID
---@param map table
---@param nodeId string
---@return string[] prevIds
function MapGenerator.GetPrevNodes(map, nodeId)
    local result = {}
    for _, edge in ipairs(map.edges) do
        if edge.to == nodeId then
            table.insert(result, edge.from)
        end
    end
    return result
end

return MapGenerator

