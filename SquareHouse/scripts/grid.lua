-- ============================================================================
-- 《方格屋》舒尔特方格核心模块
-- 负责：方格生成、布局、点击判定、动画反馈
-- 支持：classic / reverse / keyword / poetry（古诗词方格）
-- 支持：非正方形方格（rows × cols）
-- ============================================================================

local UI = require("urhox-libs/UI")

local Grid = {}

-- 创建舒尔特方格数据
-- @param gridSize number 正方形边长（3=3x3, 4=4x4, 5=5x5），当 opts.gridRows/gridCols 存在时仅作 fallback
-- @param gridType string "classic"|"reverse"|"keyword"|"poetry"
-- @param keywords table|nil 关键词/诗字列表（keyword/poetry 类型时使用）
-- @param opts table|nil 可选参数 { gridRows, gridCols }
-- @return table 方格数据
function Grid.CreateData(gridSize, gridType, keywords, opts)
    opts = opts or {}
    local rows = opts.gridRows or gridSize
    local cols = opts.gridCols or gridSize
    local total = rows * cols
    local cells = {}

    if gridType == "keyword" or gridType == "poetry" then
        -- 关键词 / 古诗词方格：使用提供的文字列表
        for i = 1, total do
            cells[i] = {
                value = keywords and keywords[i] or tostring(i),
                displayValue = keywords and keywords[i] or tostring(i),
                index = i,          -- 正确的点击顺序（1-based）
                state = "normal",   -- normal / correct / wrong / flashing
                flashTimer = 0,
            }
        end
    else
        -- 数字方格：生成 1~total
        for i = 1, total do
            cells[i] = {
                value = i,
                displayValue = tostring(i),
                index = i,
                state = "normal",
                flashTimer = 0,
            }
        end
    end

    -- 打乱位置（Fisher-Yates 洗牌）
    for i = total, 2, -1 do
        local j = math.random(1, i)
        cells[i], cells[j] = cells[j], cells[i]
    end

    -- 确定点击顺序
    local targetOrder
    if gridType == "reverse" then
        -- 倒序：从 total 到 1
        targetOrder = {}
        for i = total, 1, -1 do
            targetOrder[#targetOrder + 1] = i
        end
    elseif gridType == "keyword" or gridType == "poetry" then
        -- 关键词/诗词：按原始列表顺序
        targetOrder = {}
        for i = 1, total do
            targetOrder[i] = keywords and keywords[i] or i
        end
    else
        -- 经典：从 1 到 total
        targetOrder = {}
        for i = 1, total do
            targetOrder[i] = i
        end
    end

    return {
        size = gridSize,        -- 向后兼容
        rows = rows,
        cols = cols,
        total = total,
        cells = cells,
        targetOrder = targetOrder,
        currentTarget = 1,       -- 当前应该点击第几个目标（targetOrder 的索引）
        completed = false,
        gridType = gridType,
    }
end

-- 处理点击，返回结果
-- @param gridData table 方格数据
-- @param cellIndex number 被点击的格子索引（在 cells 数组中的位置，1-based）
-- @return string "correct"|"wrong"|"completed"|"ignore"
function Grid.HandleClick(gridData, cellIndex)
    if gridData.completed then return "completed" end

    local cell = gridData.cells[cellIndex]
    if not cell then return "wrong" end
    -- 已经点对的格子不算错，静默忽略（防止 Touch+Mouse 双击导致误判）
    if cell.state == "correct" then return "ignore" end

    local expectedValue = gridData.targetOrder[gridData.currentTarget]

    if cell.value == expectedValue then
        cell.state = "correct"
        gridData.currentTarget = gridData.currentTarget + 1

        if gridData.currentTarget > gridData.total then
            gridData.completed = true
            return "completed"
        end
        return "correct"
    else
        cell.state = "wrong"
        cell.flashTimer = 0.4  -- 错误闪烁持续时间
        return "wrong"
    end
end

-- 获取当前目标值（玩家接下来应该点的数字/字）
function Grid.GetCurrentTargetValue(gridData)
    if gridData.completed then return nil end
    return gridData.targetOrder[gridData.currentTarget]
end

-- 获取进度百分比
function Grid.GetProgress(gridData)
    return (gridData.currentTarget - 1) / gridData.total
end

-- 更新方格动画状态
function Grid.Update(gridData, dt)
    for _, cell in ipairs(gridData.cells) do
        if cell.state == "wrong" then
            cell.flashTimer = cell.flashTimer - dt
            if cell.flashTimer <= 0 then
                cell.state = "normal"
                cell.flashTimer = 0
            end
        end
    end
end

-- ============================================================================
-- UI 构建：创建方格 UI 控件
-- ============================================================================

-- 纸质纹理贴图路径
local PAPER_TEXTURE = "image/tex_paper.png"

-- 创建方格 UI
-- @param gridData table 方格数据
-- @param onCellClick function(cellIndex) 点击回调
-- @param options table { cellSize, gap, flickerEnabled, lowContrastEnabled, depressionSaturation }
-- @return Widget 方格根控件, table 格子控件数组
function Grid.CreateUI(gridData, onCellClick, options)
    options = options or {}
    local cellSize = options.cellSize or 56
    local gap = options.gap or 6
    local lowContrast = options.lowContrastEnabled or false
    local saturation = options.depressionSaturation or 1.0

    local rows = gridData.rows or gridData.size
    local cols = gridData.cols or gridData.size
    local totalW = cols * cellSize + (cols - 1) * gap

    local cellWidgets = {}

    for i = 1, gridData.total do
        local cell = gridData.cells[i]

        -- 空格：完全透明不可见（wobbleSpread 外圈）
        local isEmptyCell = (cell.state == "empty" or cell.isEmpty)

        -- 计算格子样式
        local bgColor, textColor, useTexture
        if isEmptyCell then
            bgColor = { 0, 0, 0, 0 }
            textColor = { 0, 0, 0, 0 }
            useTexture = false
        elseif cell.state == "correct" then
            bgColor = { 120, 200, 120, 255 }
            textColor = { 255, 255, 255, 255 }
            useTexture = false
        elseif cell.state == "wrong" then
            bgColor = { 230, 100, 100, 255 }
            textColor = { 255, 255, 255, 255 }
            useTexture = false
        else
            bgColor = { 248, 244, 236, 255 }  -- 暖米白底色（纹理下方）
            textColor = { 50, 45, 40, 255 }
            useTexture = true
        end

        -- 低对比度模式（抑郁症章节）
        if lowContrast and cell.state == "normal" then
            local factor = saturation
            bgColor = { 220 + math.floor(35 * factor), 220 + math.floor(35 * factor), 220 + math.floor(35 * factor), 255 }
            textColor = { 180 - math.floor(120 * factor), 180 - math.floor(120 * factor), 180 - math.floor(120 * factor), 255 }
            useTexture = false  -- 低对比度模式不叠加纹理
        end

        -- 字号：根据网格大小和内容类型自适应
        local maxDim = math.max(rows, cols)
        local fontSize
        if gridData.gridType == "keyword" then
            fontSize = maxDim <= 3 and 14 or 12
        elseif gridData.gridType == "poetry" then
            fontSize = maxDim <= 3 and 22 or (maxDim <= 4 and 18 or 15)
        else
            fontSize = maxDim <= 3 and 22 or (maxDim <= 4 and 18 or 15)
        end

        -- 构建格子样式
        local cellStyle = {
            id = "cell_" .. i,
            width = cellSize,
            height = cellSize,
            backgroundColor = bgColor,
            borderRadius = isEmptyCell and 0 or 6,
            borderWidth = isEmptyCell and 0 or 1,
            borderColor = isEmptyCell and { 0, 0, 0, 0 } or { 210, 200, 185, 200 },
            boxShadow = isEmptyCell and {} or {
                { x = 0, y = 1, blur = 3, spread = 0, color = { 160, 145, 120, 40 } },
            },
            justifyContent = "center",
            alignItems = "center",
            transition = "backgroundColor 0.15s easeOut, scale 0.1s easeOutBack",
            children = {
                UI.Label {
                    id = "cellLabel_" .. i,
                    text = (isEmptyCell or cell.state == "correct") and "" or cell.displayValue,
                    fontSize = fontSize,
                    fontColor = textColor,
                    textAlign = "center",
                },
            },
            onClick = function(self)
                -- 动态检查当前状态（不用闭包的 isEmptyCell，因为扩散后会变）
                if not cell.isEmpty and cell.state ~= "empty" and cell.state ~= "correct" then
                    onCellClick(i)
                end
            end,
        }

        -- normal 状态叠加纸质纹理（空格不叠加）
        if useTexture and not isEmptyCell then
            cellStyle.backgroundImage = PAPER_TEXTURE
            cellStyle.backgroundFit = "cover"
        end

        local cellWidget = UI.Panel(cellStyle)

        cellWidgets[i] = cellWidget
    end

    -- 用 SimpleGrid 布局，列数使用 cols
    local gridWidget = UI.SimpleGrid {
        id = "schulteGrid",
        columns = cols,
        gap = gap,
        width = totalW,
        alignSelf = "center",
        children = cellWidgets,
    }

    return gridWidget, cellWidgets
end

-- 刷新方格 UI 状态
-- @param gridData table 方格数据
-- @param cellWidgets table 格子控件数组
-- @param options table { lowContrastEnabled, depressionSaturation }
function Grid.RefreshUI(gridData, cellWidgets, options)
    options = options or {}
    local lowContrast = options.lowContrastEnabled or false
    local saturation = options.depressionSaturation or 1.0

    for i = 1, gridData.total do
        local cell = gridData.cells[i]
        local widget = cellWidgets[i]
        if not widget then goto continue end

        local isEmptyCell = (cell.state == "empty" or cell.isEmpty)

        local bgColor, textColor, useTexture
        if isEmptyCell then
            bgColor = { 0, 0, 0, 0 }
            textColor = { 0, 0, 0, 0 }
            useTexture = false
        elseif cell.state == "correct" then
            bgColor = { 120, 200, 120, 255 }
            textColor = { 255, 255, 255, 255 }
            useTexture = false
        elseif cell.state == "wrong" then
            bgColor = { 230, 100, 100, 255 }
            textColor = { 255, 255, 255, 255 }
            useTexture = false
        else
            bgColor = { 248, 244, 236, 255 }
            textColor = { 50, 45, 40, 255 }
            useTexture = true
        end

        if lowContrast and cell.state == "normal" then
            local factor = saturation
            bgColor = { 220 + math.floor(35 * factor), 220 + math.floor(35 * factor), 220 + math.floor(35 * factor), 255 }
            textColor = { 180 - math.floor(120 * factor), 180 - math.floor(120 * factor), 180 - math.floor(120 * factor), 255 }
            useTexture = false
        end

        local style = {
            backgroundColor = bgColor,
            borderRadius = isEmptyCell and 0 or 6,
            borderWidth = isEmptyCell and 0 or 1,
            borderColor = isEmptyCell and { 0, 0, 0, 0 } or { 210, 200, 185, 200 },
            boxShadow = isEmptyCell and {} or {
                { x = 0, y = 1, blur = 3, spread = 0, color = { 160, 145, 120, 40 } },
            },
        }
        if useTexture and not isEmptyCell then
            style.backgroundImage = PAPER_TEXTURE
            style.backgroundFit = "cover"
        else
            style.backgroundImage = ""
        end
        widget:SetStyle(style)

        local label = widget:FindById("cellLabel_" .. i)
        if label then
            label:SetText((isEmptyCell or cell.state == "correct") and "" or cell.displayValue)
            label:SetFontColor(textColor)
        end

        ::continue::
    end
end

-- ============================================================================
-- wobbleSpread 专用：6×6 棋盘，初始只有中心 4×4 有数字
-- 点对一个数字后，边缘的某个数字向外扩散到空格
-- ============================================================================

--- 创建 wobbleSpread 方格数据
--- 6×6 棋盘，中心 4×4 有 16 个数字，外圈空
--- @return table gridData (含 spreadCells 标记哪些是空位)
function Grid.CreateSpreadData()
    local outerRows, outerCols = 6, 6
    local innerRows, innerCols = 4, 4
    local total = outerRows * outerCols  -- 36
    local numCount = innerRows * innerCols  -- 16

    -- 生成 16 个数字并打乱
    local numbers = {}
    for i = 1, numCount do
        numbers[i] = i
    end
    for i = numCount, 2, -1 do
        local j = math.random(1, i)
        numbers[i], numbers[j] = numbers[j], numbers[i]
    end

    -- 构建 6×6 的 cells 数组
    -- 中心 4×4 区域: row 2-5, col 2-5 (1-indexed)
    local cells = {}
    local numIdx = 1
    for r = 1, outerRows do
        for c = 1, outerCols do
            local idx = (r - 1) * outerCols + c
            local isInner = (r >= 2 and r <= 5 and c >= 2 and c <= 5)
            if isInner then
                cells[idx] = {
                    value = numbers[numIdx],
                    displayValue = tostring(numbers[numIdx]),
                    index = numbers[numIdx],
                    state = "normal",
                    flashTimer = 0,
                    isEmpty = false,
                }
                numIdx = numIdx + 1
            else
                cells[idx] = {
                    value = 0,
                    displayValue = "",
                    index = 0,
                    state = "empty",  -- 空格
                    flashTimer = 0,
                    isEmpty = true,
                }
            end
        end
    end

    -- 目标顺序：1→16
    local targetOrder = {}
    for i = 1, numCount do
        targetOrder[i] = i
    end

    return {
        size = 6,
        rows = outerRows,
        cols = outerCols,
        total = total,
        numCount = numCount,   -- 实际数字数量（16）
        cells = cells,
        targetOrder = targetOrder,
        currentTarget = 1,
        completed = false,
        gridType = "classic",
        isSpreadGrid = true,   -- 标记这是扩散方格
    }
end

--- 扩散操作：将一个边缘数字移动到相邻空格
--- @param gridData table
--- @return number|nil fromIdx, number|nil toIdx 移动的起止位置
function Grid.SpreadOneCell(gridData)
    local rows = gridData.rows
    local cols = gridData.cols

    -- 收集所有有数字且 state=="normal" 的格子
    local numberCells = {}
    for i, cell in ipairs(gridData.cells) do
        if not cell.isEmpty and cell.state == "normal" then
            numberCells[#numberCells + 1] = i
        end
    end

    -- 随机打乱，找一个有相邻空格的数字格
    for i = #numberCells, 2, -1 do
        local j = math.random(1, i)
        numberCells[i], numberCells[j] = numberCells[j], numberCells[i]
    end

    for _, cellIdx in ipairs(numberCells) do
        local r = math.ceil(cellIdx / cols)
        local c = cellIdx - (r - 1) * cols

        -- 检查四个方向的邻居
        local neighbors = {}
        if r > 1 then neighbors[#neighbors + 1] = (r - 2) * cols + c end  -- 上
        if r < rows then neighbors[#neighbors + 1] = r * cols + c end     -- 下
        if c > 1 then neighbors[#neighbors + 1] = (r - 1) * cols + (c - 1) end  -- 左
        if c < cols then neighbors[#neighbors + 1] = (r - 1) * cols + (c + 1) end  -- 右

        -- 随机打乱邻居方向
        for ni = #neighbors, 2, -1 do
            local nj = math.random(1, ni)
            neighbors[ni], neighbors[nj] = neighbors[nj], neighbors[ni]
        end

        for _, nIdx in ipairs(neighbors) do
            if gridData.cells[nIdx] and gridData.cells[nIdx].isEmpty then
                -- 找到了！把数字移过去
                local fromCell = gridData.cells[cellIdx]
                local toCell = gridData.cells[nIdx]

                toCell.value = fromCell.value
                toCell.displayValue = fromCell.displayValue
                toCell.index = fromCell.index
                toCell.state = "normal"
                toCell.isEmpty = false

                fromCell.value = 0
                fromCell.displayValue = ""
                fromCell.index = 0
                fromCell.state = "empty"
                fromCell.isEmpty = true

                return cellIdx, nIdx
            end
        end
    end

    return nil, nil  -- 没有可扩散的
end

--- 覆盖 HandleClick：跳过空格的点击
function Grid.HandleSpreadClick(gridData, cellIndex)
    if gridData.completed then return "completed" end

    local cell = gridData.cells[cellIndex]
    if not cell or cell.isEmpty then
        return "ignore"  -- 空格点击忽略
    end
    -- 已经点对的格子也忽略（防止 Touch+Mouse 双击）
    if cell.state == "correct" then return "ignore" end

    local expectedValue = gridData.targetOrder[gridData.currentTarget]

    if cell.value == expectedValue then
        cell.state = "correct"
        gridData.currentTarget = gridData.currentTarget + 1

        if gridData.currentTarget > gridData.numCount then
            gridData.completed = true
            return "completed"
        end
        return "correct"
    else
        cell.state = "wrong"
        cell.flashTimer = 0.4
        return "wrong"
    end
end

return Grid
