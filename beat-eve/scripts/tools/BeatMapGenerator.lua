-- ============================================================================
-- BeatMapGenerator - 从简化 BPM 数据生成完整节拍图
-- 
-- 用法：在游戏中调用或命令行运行
-- 输入：bpm（必须）、duration（音频总长秒）、introHint（大约前奏秒数）
-- 输出：完整的 beat map JSON 字符串，可直接保存为 .json 文件
--
-- 工作原理：
--   1. 根据 BPM 计算等间隔拍时间戳
--   2. 将 introHint 对齐到最近的小节首拍（4拍边界）
--   3. 生成 beats[], beat_positions[], downbeats[], segments[]
-- ============================================================================

local cjson = cjson ---@diagnostic disable-line: undefined-global

local BeatMapGenerator = {}

--- 从简化 BPM 数据生成完整节拍图
---@param opts table { bpm: number, duration: number, introHint?: number, title?: string }
---   bpm: 每分钟节拍数（必须）
---   duration: 音频总时长秒（必须）
---   introHint: 大约前奏结束时间秒（可选，默认 0 = 无前奏）
---   title: 曲目标题（可选，用于 segments label）
---@return string jsonStr 完整 beat map JSON
---@return table data 解析后的表
function BeatMapGenerator.Generate(opts)
    local bpm = opts.bpm
    local duration = opts.duration
    local introHint = opts.introHint or 0
    local title = opts.title or "generated"

    assert(bpm and bpm > 0, "BPM must be positive")
    assert(duration and duration > 0, "Duration must be positive")

    local beatInterval = 60.0 / bpm  -- 一拍的时长（秒）
    local measureDuration = beatInterval * 4  -- 一小节的时长（秒）

    -- ────────────────────────────────────────────
    -- Step 1: 确定第一个小节首拍的时间
    -- 将 introHint 对齐到最近的小节首拍边界
    -- ────────────────────────────────────────────

    local firstDownbeat
    if introHint <= 0 then
        -- 无前奏，从 0 开始（或一个极小偏移）
        firstDownbeat = beatInterval * 0  -- 从 0 开始
    else
        -- 找到 introHint 附近的小节边界
        -- 假设拍从 0 开始等间隔排列
        -- 小节首拍位于 0, 4*interval, 8*interval, ...
        -- 找最近的一个 >= introHint - 2*beatInterval 的首拍
        local measureIndex = math.floor(introHint / measureDuration + 0.5)
        firstDownbeat = measureIndex * measureDuration
        -- 确保不为负
        if firstDownbeat < 0 then firstDownbeat = 0 end
    end

    -- ────────────────────────────────────────────
    -- Step 2: 生成所有拍的时间戳
    -- 向前扩展到 0 附近（前奏部分也要有拍标记）
    -- ────────────────────────────────────────────

    -- 从 firstDownbeat 向前推导到音频开头
    local startBeat = firstDownbeat
    while startBeat - beatInterval >= -0.01 do
        startBeat = startBeat - beatInterval
    end
    -- 对齐到合理起点（不小于 0）
    if startBeat < 0 then startBeat = startBeat + beatInterval end

    -- 确定 startBeat 在小节中的位置
    -- firstDownbeat 是 position=1 的时刻
    -- startBeat 到 firstDownbeat 之间有多少拍？
    local beatsBeforeDownbeat = math.floor((firstDownbeat - startBeat) / beatInterval + 0.5)
    -- startBeat 的 position = (4 - beatsBeforeDownbeat % 4) % 4 + 1... 
    -- 更直接：从 firstDownbeat 往回数
    local startPosition = 1 - (beatsBeforeDownbeat % 4)
    if startPosition <= 0 then startPosition = startPosition + 4 end

    local beats = {}
    local beat_positions = {}
    local downbeats = {}

    local t = startBeat
    local pos = startPosition
    while t <= duration + beatInterval do  -- 多生成一拍确保覆盖
        table.insert(beats, math.floor(t * 100 + 0.5) / 100)  -- 精确到 0.01s
        table.insert(beat_positions, pos)
        if pos == 1 then
            table.insert(downbeats, math.floor(t * 100 + 0.5) / 100)
        end
        t = t + beatInterval
        pos = pos % 4 + 1
    end

    -- ────────────────────────────────────────────
    -- Step 3: 生成 segments（简单划分）
    -- ────────────────────────────────────────────

    local segments = {}

    -- intro 段（如果有前奏）
    if firstDownbeat > beatInterval then
        table.insert(segments, {
            start = 0,
            ["end"] = firstDownbeat,
            label = "intro",
        })
    end

    -- main 段
    local mainStart = firstDownbeat > beatInterval and firstDownbeat or 0
    table.insert(segments, {
        start = mainStart,
        ["end"] = duration,
        label = "main",
    })

    -- ────────────────────────────────────────────
    -- Step 4: 组装结果
    -- ────────────────────────────────────────────

    local totalMeasures = 0
    for _, p in ipairs(beat_positions) do
        if p == 1 then totalMeasures = totalMeasures + 1 end
    end

    local data = {
        bpm = bpm,
        beats = beats,
        beat_positions = beat_positions,
        downbeats = downbeats,
        segments = segments,
        -- 附加元数据
        _generated = true,
        _title = title,
        _duration = duration,
        _introHint = introHint,
        _firstDownbeat = firstDownbeat,
        _totalMeasures = totalMeasures,
    }

    local jsonStr = cjson.encode(data)

    print("[BeatMapGenerator] Generated beat map:")
    print("  BPM: " .. bpm)
    print("  Duration: " .. string.format("%.1f", duration) .. "s")
    print("  First downbeat: " .. string.format("%.2f", firstDownbeat) .. "s")
    print("  Total beats: " .. #beats)
    print("  Total measures: " .. totalMeasures)
    print("  Intro: " .. (firstDownbeat > beatInterval and string.format("%.2fs", firstDownbeat) or "none"))

    return jsonStr, data
end

--- 便捷方法：生成并保存到文件
---@param opts table 同 Generate
---@param outputPath string 输出文件路径（如 "BeatMaps/my_song.json"）
---@return boolean success
function BeatMapGenerator.GenerateAndSave(opts, outputPath)
    local jsonStr, data = BeatMapGenerator.Generate(opts)

    local file = io.open(outputPath, "w")
    if not file then
        -- 尝试通过 fileSystem 写入（UrhoX 环境）
        local fs = fileSystem ---@diagnostic disable-line: undefined-global
        if fs then
            -- 用 cache 路径转绝对路径
            print("[BeatMapGenerator] Saving to: " .. outputPath)
            -- 直接写字符串
            local f = io.open(outputPath, "w")
            if f then
                f:write(jsonStr)
                f:close()
                print("[BeatMapGenerator] Saved successfully!")
                return true
            end
        end
        print("[BeatMapGenerator] ERROR: Cannot write to " .. outputPath)
        return false
    end

    file:write(jsonStr)
    file:close()
    print("[BeatMapGenerator] Saved to: " .. outputPath)
    return true
end

return BeatMapGenerator

