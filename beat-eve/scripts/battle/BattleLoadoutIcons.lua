-- ============================================================================
-- BattleLoadoutIcons - 装备图标工厂（技艺/乐器图标框 + Tooltip 交互）
-- 从 BattleUIBuilder 提取的独立子模块
-- ============================================================================

local UI = require("urhox-libs/UI")
local GameRun = require("core.GameRun")
local RarityStyle = require("ui.RarityStyle")
local SkillTooltipWidget = require("widgets.SkillTooltipWidget")
local UIEditOverlay = require("widgets.UIEditOverlay")
local GT = require("core.GameTheme")
local Settings = require("core.Settings")

local SkillData = require("data.SkillData")

local M = {}

-- 模块级状态
local loadoutIconRegistry_ = {}
local playerSkillIcons_ = {}   -- { { wrapper=Widget, item=table }, ... } 玩家技艺图标（空槽→填充动画）
local enemySkillIcons_ = {}    -- { { wrapper=Widget, item=table }, ... } 敌方技艺图标（空槽→填充动画）

-- 注入的外部依赖
local isMobile_
local onSkillInspect_  -- function(skill)|nil 点击技艺图标时的外部回调

--- 初始化：接收来自 BattleUIBuilder 的共享状态
---@param helpers table { isMobile: boolean, onSkillInspect?: function }
function M.init(helpers)
    isMobile_ = helpers.isMobile
    onSkillInspect_ = helpers.onSkillInspect
end

--- 运行时更新 onSkillInspect 回调（BattleScreenV2 延迟注入）
---@param fn function(skill)|nil
function M.SetOnSkillInspect(fn)
    onSkillInspect_ = fn
end

-- ============================================================================
-- 公开 API
-- ============================================================================

--- 基调优先排序（与 TwelveToneDiskWidget.buildIconList 保持一致）
--- 基调技艺放前面，普通技艺放后面，同类内部保持原始顺序
---@param skills table[]
---@return table[]
local function sortKeynoteFirst(skills)
    local key, norm = {}, {}
    for _, s in ipairs(skills) do
        local isKN = s.keynote == true or s.tier == "keynote"
        if isKN then
            key[#key + 1] = s
        else
            norm[#norm + 1] = s
        end
    end
    -- 合并：基调先，普通后
    local result = {}
    for _, s in ipairs(key) do result[#result + 1] = s end
    for _, s in ipairs(norm) do result[#result + 1] = s end
    return result
end

--- 清空图标注册表（每次 BuildUITree 前调用）
function M.ClearLoadoutIconRegistry()
    loadoutIconRegistry_ = {}
    playerSkillIcons_ = {}
    enemySkillIcons_ = {}
end

-- tier 英文→中文映射
local TIER_CN = {
    beginner = "入门", advanced = "进阶", expert = "专精",
    starter = "初始", common = "普通", tuned = "调校", custom = "定制", legendary = "典藏",
}

--- 格式化技艺/乐器数据为 Tooltip 行
---@param item table { id, name, tier, description?, detail? }
---@param tierColor table { r, g, b, a? }
---@param itemType string "skill"|"instrument"
---@return table lines
local function _FormatItemTooltipLines(item, tierColor, itemType)
    local lines = {}
    -- 标题行：名称 + 品阶颜色（tier 翻译为中文）
    local tierRaw = item.tier or ""
    local tierLabel = TIER_CN[tierRaw] or tierRaw
    table.insert(lines, {
        text = item.name .. (tierLabel ~= "" and (" [" .. tierLabel .. "]") or ""),
        color = tierColor,
    })
    -- 类型行
    table.insert(lines, {
        text = itemType == "skill" and "技艺" or "乐器",
        color = GT.textFaint,
    })
    -- 描述 + 词条后缀（基调/叠奏/钉选/永恒）
    if item.description and #item.description > 0 then
        local desc = item.description
        if itemType == "skill" and item.id then
            local keywords = SkillData.GetKeywords(item.id)
            if #keywords > 0 then
                desc = desc .. "，" .. table.concat(keywords, "，")
            end
        end
        table.insert(lines, {
            text = desc,
            color = GT.textLight,
        })
    end
    -- 详细说明
    if item.detail and #item.detail > 0 then
        table.insert(lines, {
            text = item.detail,
            color = GT.textDim,
        })
    end
    return lines
end

--- 显示指定图标的 Tooltip
---@param item table
---@param tierColor table
---@param itemType string
---@param widget Widget
local function _ShowLoadoutTooltip(item, tierColor, itemType, widget)
    local bl = widget:GetAbsoluteLayout()
    if not bl then return end
    local lines = _FormatItemTooltipLines(item, tierColor, itemType)
    if #lines > 0 then
        SkillTooltipWidget.Show(lines, { x = bl.x, y = bl.y, w = bl.w, h = bl.h })
    end
end

--- 创建单个装备小图标（图标框 + Tooltip 交互）
---@param item table { id, name, tier, icon?, description?, detail? }
---@param size number 图标边长(px)
---@param itemType string "skill"|"instrument"
---@param emptySlot? boolean 空槽模式：框体可见但图标内容透明（等待轮盘填充）
---@return Widget wrapper, Widget? innerIcon 外层包装器, 内层图标(空槽模式时返回)
local function _MakeLoadoutIcon(item, size, itemType, emptySlot)
    local tierColor = RarityStyle.getColor(item.tier) or GT.textSecondary
    local rarityStyle = RarityStyle.getStyle(item.tier, "small")
    -- 取名称首字作为文本占位
    local fallbackChar = item.name and item.name:sub(1, 3) or "?"  -- UTF-8 中文 3 bytes
    local hasIcon = item.icon and #item.icon > 0
    -- 空槽模式：wrapper 整体近不可见（"幽影"效果），reveal 时 opacity→1
    local iconWidget = UI.Panel {
        width = size, height = size,
        backgroundColor = rarityStyle.base.backgroundColor,
        boxShadow = rarityStyle.base.boxShadow,
        justifyContent = "center", alignItems = "center",
        backgroundImage = hasIcon and item.icon or nil,
        backgroundFit = "contain",
        opacity = 1,  -- icon 本身始终可见，由 wrapper 控制整体透明度
        children = not hasIcon and {
            UI.Label {
                text = fallbackChar, fontSize = math.floor(size * 0.5),
                fontColor = tierColor,
                textAlign = "center",
                pointerEvents = "none",
            },
        } or nil,
    }
    -- legendary 呼吸动画
    RarityStyle.applyAnimation(iconWidget, item.tier, "small")

    -- 点击 → 打开技艺大卡详情（PC 和手机通用）
    if itemType == "skill" and onSkillInspect_ then
        iconWidget.props.onClick = function()
            SkillTooltipWidget.CancelSchedule()
            SkillTooltipWidget.Hide()
            onSkillInspect_(item)
        end
        iconWidget.props.cursor = "pointer"
    end

    -- PC 端：鼠标悬停即时显示 tooltip
    if not isMobile_ then
        iconWidget.props.onPointerEnter = function(ev, self)
            self:SetStyle(RarityStyle.getHoverStyle(item.tier))
            _ShowLoadoutTooltip(item, tierColor, itemType, self)
        end
        iconWidget.props.onPointerLeave = function(ev, self)
            self:SetStyle(RarityStyle.getNormalStyle(item.tier, "small"))
            SkillTooltipWidget.Hide()
        end
    else
        -- 手机端：长按显示 tooltip，滑动切换，松手隐藏
        local origPD = iconWidget.OnPointerDown
        local origPU = iconWidget.OnPointerUp
        local origPM = iconWidget.OnPointerMove

        iconWidget.OnPointerDown = function(self, event)
            if origPD then origPD(self, event) end
            self:SetStyle(RarityStyle.getHoverStyle(item.tier))
            local bl = self:GetAbsoluteLayout()
            if bl then
                local lines = _FormatItemTooltipLines(item, tierColor, itemType)
                SkillTooltipWidget.ScheduleShow(lines, { x = bl.x, y = bl.y, w = bl.w, h = bl.h }, 0.3)
            end
        end

        iconWidget.OnPointerUp = function(self, event)
            if origPU then origPU(self, event) end
            self:SetStyle(RarityStyle.getNormalStyle(item.tier, "small"))
            SkillTooltipWidget.CancelSchedule()
            SkillTooltipWidget.Hide()
            -- 重置所有图标高亮
            for _, entry in ipairs(loadoutIconRegistry_) do
                entry.widget:SetStyle(RarityStyle.getNormalStyle(entry.item.tier, "small"))
            end
        end

        iconWidget.OnPointerMove = function(self, event)
            if origPM then origPM(self, event) end
            -- 检查手指是否滑到其他图标上
            if not event then return end
            local px = event.x
            local py = event.y
            for _, entry in ipairs(loadoutIconRegistry_) do
                local bl = entry.widget:GetAbsoluteLayout()
                if bl and px >= bl.x and px <= bl.x + bl.w
                       and py >= bl.y and py <= bl.y + bl.h then
                    if entry.widget ~= self or not SkillTooltipWidget.IsVisible() then
                        -- 滑到新图标：即时切换，不需要重新长按
                        for _, e2 in ipairs(loadoutIconRegistry_) do
                            e2.widget:SetStyle(RarityStyle.getNormalStyle(e2.item.tier, "small"))
                        end
                        entry.widget:SetStyle(RarityStyle.getHoverStyle(entry.item.tier))
                        SkillTooltipWidget.CancelSchedule()
                        _ShowLoadoutTooltip(entry.item, entry.tierColor, entry.itemType, entry.widget)
                    end
                    return
                end
            end
        end
    end

    -- 注册到图标表
    table.insert(loadoutIconRegistry_, {
        widget = iconWidget,
        item = item,
        tierColor = tierColor,
        itemType = itemType,
    })

    -- 花边框覆盖层（品阶色染色）
    local wrapper = RarityStyle.wrapWithFrame(iconWidget, itemType, item.tier, size)
    -- 空槽模式：wrapper 整体设为近不可见（幽影效果），reveal 时淡入
    if emptySlot then
        wrapper:SetStyle({ opacity = 0, transition = "opacity 0.3s easeOut" })
    end
    -- 空槽模式时返回追踪数据 { wrapper, item }，供 Reveal 和位置查询使用
    return wrapper, emptySlot and { wrapper = wrapper, item = item } or nil
end

--- 创建一行图标（技艺或乐器）
--- 可叠加技艺展开为多个图标，同种之间贴紧（gap=1），不同种之间保持正常间距
---@param items table[] 列表 { {id, name, tier, stack?, icon?}, ... }
---@param iconSize number 图标边长
---@param gap number 不同技艺间距
---@param itemType string "skill"|"instrument"
---@param emptySlot? boolean 空槽模式
---@param trackRefs? boolean 是否将图标记录到追踪列表
---@param trackTarget? string "player"|"enemy" 追踪目标（默认 "player"）
---@return Widget
local function _MakeLoadoutRow(items, iconSize, gap, itemType, emptySlot, trackRefs, trackTarget)
    local iconChildren = {}
    local targetList = trackTarget == "enemy" and enemySkillIcons_ or playerSkillIcons_
    for i, item in ipairs(items) do
        local count = item.stack or 1
        for s = 1, count do
            local icon, trackEntry = _MakeLoadoutIcon(item, iconSize, itemType, emptySlot)
            -- 同种技艺的第2+个图标贴紧前一个（marginLeft 抵消容器 gap，只留1px）
            if s > 1 then
                icon:SetStyle({ marginLeft = -(gap - 1) })
            end
            table.insert(iconChildren, icon)
            -- 记录追踪数据 { wrapper, item }，供 Reveal 和位置查询使用
            if trackRefs and trackEntry then
                table.insert(targetList, trackEntry)
            end
        end
    end
    return UI.Panel {
        flexDirection = "row", flexWrap = "wrap",
        alignItems = "center", gap = gap,
        children = iconChildren,
    }
end

-- ============================================================================
-- 敌方装备图标面板 (图标框式两行布局)
-- 位置：意图栏中心上移 40px、左移 300px，400×120px，透明背景
-- ============================================================================

---@param battle_ table 战斗数据
---@param emptySlot? boolean 空槽模式：技艺图标初始近不可见，等轮盘填充
function M.BuildEnemyLoadoutPanel(battle_, emptySlot)
    local loadout = battle_.enemyLoadout
    if not loadout then
        return UI.Panel { width = 0, height = 0 }
    end

    local skills = sortKeynoteFirst(loadout.skills or {})  -- 基调优先，与轮盘动画一致
    local instruments = loadout.instruments or {}
    if #skills == 0 and #instruments == 0 then
        return UI.Panel { width = 0, height = 0 }
    end

    local ICON_SIZE = 28
    local ICON_GAP = 4
    local ROW_GAP = 6

    -- 空槽模式下清空并重建引用列表
    if emptySlot then
        enemySkillIcons_ = {}
    end

    local rows = {}

    -- 技艺行（空槽模式下 trackRefs=true，记录每个图标以便逐个填充）
    if #skills > 0 then
        table.insert(rows, _MakeLoadoutRow(skills, ICON_SIZE, ICON_GAP, "skill", emptySlot, emptySlot, "enemy"))
    end

    -- 乐器行 — 乐器不参与轮盘动画，直接显示
    if #instruments > 0 then
        table.insert(rows, _MakeLoadoutRow(instruments, ICON_SIZE, ICON_GAP, "instrument"))
    end

    local gSuffix = battle_.enemyGender and ("_" .. battle_.enemyGender) or ""
    local eid = battle_.enemyData and (battle_.enemyData.id .. gSuffix) or nil
    -- 定位：敌方立绘头部上方
    -- 注意：不使用 translateX 做偏移，因为 translate 不影响 hit-test 坐标，会导致悬停检测偏移
    -- 改用 marginLeft 将偏移合并到 Yoga 布局中，保证 hit-test 与视觉位置一致
    local offsetX = UIEditOverlay.GetProp("battle_enemy_loadout", "translateX", 300, eid)
    local offsetY = UIEditOverlay.GetProp("battle_enemy_loadout", "translateY", 0, eid)
    return UI.Panel {
        id = "enemyLoadoutPanel",
        position = "absolute",
        right = "11%",
        top = "2%",
        width = 400, maxHeight = 120,
        zIndex = 14,
        gap = ROW_GAP, paddingHorizontal = 8, paddingVertical = 6,
        backgroundColor = GT.transparent,
        pointerEvents = "box-none",
        marginLeft = offsetX,
        marginTop = offsetY,
        opacity = UIEditOverlay.GetProp("battle_enemy_loadout", "opacity", 1.0, eid),
        visibility = "hidden",  -- 初始隐藏，等十二律盘动画完成后由 BattleScreenV2 显示
        children = rows,
    }
end

-- ============================================================================
-- 玩家装备图标面板 (图标框式两行布局)
-- 位置：英雄立绘头部上方 80px，400×135px，透明背景
-- ============================================================================

---@param battle_ table 战斗数据
---@param emptySlot? boolean 空槽模式：技艺图标初始透明，等轮盘填充
function M.BuildPlayerLoadoutPanel(battle_, emptySlot)
    local skills = sortKeynoteFirst(GameRun.GetActiveSkills())  -- 基调优先，与轮盘动画一致
    local instruments = GameRun.GetRelics()

    if #skills == 0 and #instruments == 0 then
        return UI.Panel { width = 0, height = 0 }
    end

    local ICON_SIZE = 32
    local ICON_GAP = 4
    local ROW_GAP = 6

    -- 空槽模式下清空并重建引用列表
    if emptySlot then
        playerSkillIcons_ = {}
    end

    local rows = {}

    -- 技艺行（空槽模式下 trackRefs=true，记录每个图标以便逐个填充）
    if #skills > 0 then
        table.insert(rows, _MakeLoadoutRow(skills, ICON_SIZE, ICON_GAP, "skill", emptySlot, emptySlot))
    end

    -- 乐器行（图标略大）— 乐器不参与轮盘动画，直接显示
    if #instruments > 0 then
        table.insert(rows, _MakeLoadoutRow(instruments, ICON_SIZE + 4, ICON_GAP, "instrument"))
    end

    local gSuffix = battle_.enemyGender and ("_" .. battle_.enemyGender) or ""
    local eid = battle_.enemyData and (battle_.enemyData.id .. gSuffix) or nil
    -- 定位：英雄立绘(left=11%, bottom=1%, height=75%)头部上方 80px
    -- 注意：不使用 translateX 做偏移，改用 margin，保证 hit-test 与视觉位置一致
    local pOffsetX = UIEditOverlay.GetProp("battle_player_loadout", "translateX", 0, eid)
    local pOffsetY = UIEditOverlay.GetProp("battle_player_loadout", "translateY", 0, eid)
    return UI.Panel {
        id = "playerLoadoutPanel",
        position = "absolute",
        left = "11%",
        top = "2%",
        width = 400, maxHeight = 135,
        zIndex = 14,
        gap = ROW_GAP, paddingHorizontal = 8, paddingVertical = 6,
        backgroundColor = GT.transparent,
        pointerEvents = "box-none",
        marginLeft = pOffsetX,
        marginTop = pOffsetY,
        opacity = UIEditOverlay.GetProp("battle_player_loadout", "opacity", 1.0, eid),
        visibility = "hidden",  -- 初始隐藏，等十二律盘动画完成后由 BattleScreenV2 显示
        children = rows,
    }
end

-- ============================================================================
-- 空槽填充动画 API（十二律盘联动）
-- ============================================================================

--- 获取玩家技艺图标总数（用于轮盘分发）
---@return number
function M.GetPlayerIconCount()
    return #playerSkillIcons_
end

--- 获取敌方技艺图标总数（用于轮盘分发）
---@return number
function M.GetEnemyIconCount()
    return #enemySkillIcons_
end

--- 显示指定索引的玩家技艺图标（从幽影→实体）
--- 由 TwelveToneDiskWidget 在图标 arrived 时调用
---@param index number 1-based 图标索引
function M.RevealPlayerIcon(index)
    local entry = playerSkillIcons_[index]
    if not entry then return end
    entry.wrapper:SetStyle({ opacity = 1 })
end

--- 一次性显示所有玩家技艺图标（跳过动画时的 fallback）
function M.RevealAllPlayerIcons()
    for i = 1, #playerSkillIcons_ do
        M.RevealPlayerIcon(i)
    end
end

--- 显示指定索引的敌方技艺图标（从幽影→实体）
---@param index number 1-based 图标索引
function M.RevealEnemyIcon(index)
    local entry = enemySkillIcons_[index]
    if not entry then return end
    entry.wrapper:SetStyle({ opacity = 1 })
end

--- 一次性显示所有敌方技艺图标
function M.RevealAllEnemyIcons()
    for i = 1, #enemySkillIcons_ do
        M.RevealEnemyIcon(i)
    end
end

--- 获取玩家技艺图标的屏幕中心坐标（用于轮盘飞出目标）
---@param index number 1-based 图标索引
---@return number? x, number? y 中心坐标，图标不存在时返回 nil
function M.GetPlayerIconPosition(index)
    local entry = playerSkillIcons_[index]
    if not entry then return nil, nil end
    local bl = entry.wrapper:GetAbsoluteLayout()
    if not bl then return nil, nil end
    return bl.x + bl.w / 2, bl.y + bl.h / 2
end

--- 获取敌方技艺图标的屏幕中心坐标（用于轮盘飞出目标）
---@param index number 1-based 图标索引
---@return number? x, number? y 中心坐标，图标不存在时返回 nil
function M.GetEnemyIconPosition(index)
    local entry = enemySkillIcons_[index]
    if not entry then return nil, nil end
    local bl = entry.wrapper:GetAbsoluteLayout()
    if not bl then return nil, nil end
    return bl.x + bl.w / 2, bl.y + bl.h / 2
end

return M
