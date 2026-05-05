-- ============================================================================
-- ResourceManager - 开发者资源管理器
-- 缩略图浏览图片 + 点击放大预览 + 音频播放
-- 仅对 author.id 开发者可见
-- ============================================================================

local UI = require("urhox-libs/UI")
local AudioManager = require("core.AudioManager")
local Settings = require("core.Settings")

local ResourceManager = {}

-- ============================================================================
-- 权限控制
-- ============================================================================
local AUTHOR_ID = "1193166727"

--- 检查当前用户是否为开发者
--- 预览环境中 lobby 可能不存在，此时默认返回 true（开发者本人在用）
---@return boolean
function ResourceManager.IsDevUser()
    local ok, result = pcall(function()
        ---@diagnostic disable-next-line: undefined-global
        return lobby:GetMyUserId()
    end)
    if ok and result then
        return tostring(result) == AUTHOR_ID
    end
    -- fallback: 尝试 clientScore
    local ok2, result2 = pcall(function()
        ---@diagnostic disable-next-line: undefined-global
        return clientScore and clientScore.userId
    end)
    if ok2 and result2 then
        return tostring(result2) == AUTHOR_ID
    end
    -- 预览/开发环境中无法获取用户ID，默认允许（发布后才生效权限控制）
    return true
end

-- ============================================================================
-- 资源目录
-- ============================================================================

local IMAGE_CATALOG = {
    -- 角色立绘
    { path = "image/hero_portrait.png",       name = "主角立绘" },
    { path = "image/enemy_singer_m.png",      name = "社团新人(男)" },
    { path = "image/enemy_singer_f.png",      name = "社团新人(女)" },
    { path = "image/enemy_elite_m.png",       name = "精英(男)" },
    { path = "image/enemy_elite_f.png",       name = "精英(女)" },
    { path = "image/enemy_boss_m.png",        name = "Boss(男)" },
    { path = "image/enemy_boss_f.png",        name = "Boss(女)" },
    -- 技能图标
    { path = "image/yin.png",                 name = "技能·音" },
    { path = "image/zou.png",                 name = "技能·奏" },
    { path = "image/ming.png",                name = "技能·鸣" },
    { path = "image/jing.png",                name = "技能·静" },
    -- NPC立绘
    { path = "image/老板.png",                name = "商人立绘" },
    { path = "image/转学生.png",              name = "转学生立绘" },
    -- 事件/房间背景图
    { path = "image/tiantai.jpg",             name = "天台背景" },
    { path = "image/canye.jpg",               name = "乐谱残页背景" },
    { path = "image/new one.jpg",             name = "社团招新背景" },
    { path = "image/售货机.jpg",              name = "售货机背景" },
    { path = "image/对抗.jpg",                name = "琴房冲突背景" },
    { path = "image/转学生事件.jpg",           name = "转学生事件背景" },
    { path = "image/senior.jpg",              name = "学长情报背景" },
    { path = "image/oldshop.jpg",             name = "旧乐器店背景" },
    { path = "image/shop.jpg",                name = "商店背景" },
    { path = "image/studio.jpg",              name = "录音房背景" },
    -- UI / 场景
    { path = "image/logo.png",                name = "标题Logo" },
    { path = "Textures/title_background.jpg", name = "标题背景" },
    { path = "Textures/map_background.jpg",   name = "地图背景" },
    { path = "image/map.jpg",                 name = "地图节点图" },
    -- 倒计时艺术字
    { path = "image/ready.png",               name = "倒计时-Ready" },
    { path = "image/steady.png",              name = "倒计时-Steady" },
    { path = "image/go.png",                  name = "倒计时-Go" },
    -- 跟拍按钮图标
    { path = "image/跟拍常态左手.png",         name = "跟拍-常态(左手)" },
    { path = "image/跟拍成功左手.png",         name = "跟拍-成功(左手)" },
    { path = "image/跟拍失败左手.png",         name = "跟拍-失败(左手)" },
    { path = "image/跟拍常态右手.png",         name = "跟拍-常态(右手)" },
    { path = "image/跟拍成功右手.png",         name = "跟拍-成功(右手)" },
    { path = "image/跟拍失败右手.png",         name = "跟拍-失败(右手)" },
    { path = "image/跟拍常态电脑.png",         name = "跟拍-常态(电脑)" },
    { path = "image/跟拍成功电脑.png",         name = "跟拍-成功(电脑)" },
    { path = "image/跟拍失败电脑.png",         name = "跟拍-失败(电脑)" },
    -- 参考
    { path = "image/白川泠事件立绘.png",       name = "白川泠事件立绘" },
}

local AUDIO_CATALOG = {
    { category = "BGM", items = {
        { path = "Music/title_bgm.ogg",   name = "标题BGM" },
        { path = "Music/battle_bgm.ogg",  name = "战斗BGM" },
        { path = "Music/map_bgm.ogg",     name = "地图BGM" },
        { path = "audio/LIFE - Neuro-sama.ogg",  name = "LIFE (Neuro-sama)" },
        { path = "audio/BOOM - Evil Neuro.ogg",  name = "BOOM (Evil Neuro)" },
        { path = "audio/一层精英1.ogg",            name = "战斗8bit(精英1)" },
    }},
    { category = "基础音效", items = {
        { path = "Sounds/ui_click.ogg",    name = "UI点击" },
        { path = "Sounds/hit_drum.ogg",    name = "鼓点命中" },
        { path = "Sounds/miss.ogg",        name = "跟拍失误" },
        { path = "Sounds/defeat.ogg",      name = "失败" },
        { path = "Sounds/node_unlock.ogg", name = "节点解锁" },
    }},
    { category = "战斗音效", items = {
        { path = "audio/sfx/charge_up.ogg",        name = "蓄力" },
        { path = "audio/sfx/attack_small.ogg",      name = "轻击" },
        { path = "audio/sfx/attack_big.ogg",        name = "重击" },
        { path = "audio/sfx/defend_block.ogg",      name = "格挡" },
        { path = "audio/sfx/counter_hit.ogg",       name = "反击" },
        { path = "audio/sfx/damage_taken.ogg",      name = "受伤" },
        { path = "audio/sfx/charge_break.ogg",      name = "蓄力打断" },
        { path = "audio/sfx/perfect_hit.ogg",       name = "完美命中" },
        { path = "audio/sfx/combo_complete.ogg",    name = "连击完成" },
        { path = "audio/sfx/enemy_intent.ogg",      name = "敌方意图" },
        { path = "audio/sfx/phase_transition.ogg",  name = "阶段转换" },
        { path = "audio/sfx/round_start.ogg",       name = "回合开始" },
        { path = "audio/sfx/scene_confirm.ogg",     name = "场景确认" },
        { path = "audio/sfx/heal_sound.ogg",        name = "治愈" },
        { path = "audio/sfx/button_hover.ogg",      name = "按钮悬停" },
        { path = "audio/sfx/hit_drum_v2.ogg",       name = "鼓点v2" },
        { path = "audio/sfx/victory.ogg",           name = "胜利(v2)" },
        { path = "audio/sfx/defeat.ogg",            name = "失败(v2)" },
        { path = "audio/sfx/node_unlock.ogg",       name = "节点解锁(v2)" },
    }},
    { category = "技艺/乐器音效", items = {
        { path = "audio/sfx/screen_whoosh.ogg",          name = "屏幕过渡" },
        { path = "audio/sfx/skill_trigger.ogg",          name = "技艺触发" },
        { path = "audio/sfx/skill_acquire.ogg",          name = "获得技艺" },
        { path = "audio/sfx/instrument_equip.ogg",       name = "获得乐器" },
        { path = "audio/sfx/perfect_judge.ogg",          name = "PERFECT判定" },
        { path = "audio/sfx/counter_reflect.ogg",        name = "伤害反弹" },
        { path = "audio/sfx/legendary_shine.ogg",        name = "典藏乐器" },
        { path = "audio/sfx/piano_choice_confirm.ogg",   name = "钢琴选择确认" },
        { path = "audio/sfx/attack_small_v2.ogg",        name = "轻击v2(待替换)" },
        { path = "audio/sfx/countdown_ready.ogg",        name = "倒计时-Ready" },
        { path = "audio/sfx/countdown_steady.ogg",       name = "倒计时-Steady" },
        { path = "audio/sfx/countdown_go.ogg",           name = "倒计时-Go" },
    }},
}

-- ============================================================================
-- 状态
-- ============================================================================
local modal_ = nil
local previewModal_ = nil
local previewingBGM_ = nil  -- 当前预览的 BGM 路径 (nil = 未预览)
local rootRef_ = nil         -- 挂载 root 引用（用于独立挂载预览弹窗）
local scrollView_ = nil      -- ScrollView 引用（切换时替换内容）

-- ============================================================================
-- 颜色常量
-- ============================================================================
local C = {
    accent   = { 212, 165, 255, 255 },
    text     = { 220, 210, 240, 255 },
    dim      = { 160, 150, 180, 255 },
    gold     = { 255, 215, 0, 220 },
    bg       = { 40, 25, 70, 150 },
    bgHover  = { 60, 40, 100, 200 },
    cardBg   = { 30, 20, 55, 180 },
    playBtn  = { 50, 120, 70, 200 },
    stopBtn  = { 150, 50, 50, 200 },
}

-- ============================================================================
-- 图片预览弹窗（独立 Modal，挂载到 root 上，利用 overlay stack 自动堆叠）
-- ============================================================================
local function OpenPreview(imgEntry)
    if previewModal_ then
        previewModal_:Close()
        if rootRef_ then rootRef_:RemoveChild(previewModal_) end
        previewModal_ = nil
    end

    -- 用屏幕逻辑高度计算预览区高度（扣除标题栏等约 80px）
    local dpr = graphics:GetDPR()
    local screenH = graphics:GetHeight() / dpr
    local previewH = math.max(300, screenH * 0.75)

    previewModal_ = UI.Modal {
        title = imgEntry.name,
        size = Settings.ModalSize("fullscreen"),
        onClose = function()
            if previewModal_ and rootRef_ then
                rootRef_:RemoveChild(previewModal_)
            end
            previewModal_ = nil
        end,
        children = {
            UI.Panel {
                width = "100%", height = previewH,
                justifyContent = "center", alignItems = "center",
                backgroundImage = imgEntry.path,
                backgroundFit = "contain",
            },
        },
    }

    if rootRef_ then
        rootRef_:AddChild(previewModal_)
        previewModal_:Open()
    end
end

-- ============================================================================
-- BGM 预览（播放/停止切换，关闭时恢复标题BGM）
-- ============================================================================
local function ToggleBGMPreview(path, btnWidget)
    if previewingBGM_ == path then
        -- 停止预览，恢复标题BGM
        previewingBGM_ = nil
        AudioManager.PlayBGM(AudioManager.BGM.TITLE, 0.3)
        if btnWidget then
            btnWidget:SetStyle({
                text = "播放",
                backgroundColor = C.playBtn,
            })
        end
    else
        -- 切换到新BGM
        previewingBGM_ = path
        AudioManager.PlayBGM(path, 0.5)
        if btnWidget then
            btnWidget:SetStyle({
                text = "停止",
                backgroundColor = C.stopBtn,
            })
        end
    end
end

-- ============================================================================
-- 构建图片区域子节点（返回 children 数组，非 ScrollView）
-- ============================================================================
local function BuildImageChildren()
    local thumbChildren = {}

    for _, img in ipairs(IMAGE_CATALOG) do
        local card = UI.Panel {
            width = 120, height = 150,
            alignItems = "center", gap = 4,
            padding = 4,
            backgroundColor = C.cardBg,
            borderRadius = 8,
            borderWidth = 1, borderColor = { 80, 60, 120, 100 },
            transition = "borderColor 0.15s easeOut, backgroundColor 0.15s easeOut",
            cursor = "pointer",
            onPointerEnter = function(ev, self)
                self:SetStyle({
                    borderColor = C.accent,
                    backgroundColor = C.bgHover,
                })
            end,
            onPointerLeave = function(ev, self)
                self:SetStyle({
                    borderColor = { 80, 60, 120, 100 },
                    backgroundColor = C.cardBg,
                })
            end,
            onClick = function()
                AudioManager.PlaySFX(AudioManager.SFX.UI_CLICK, 0.4)
                OpenPreview(img)
            end,
            children = {
                UI.Panel {
                    width = 108, height = 108,
                    backgroundImage = img.path,
                    backgroundFit = "contain",
                    borderRadius = 4,
                    backgroundColor = { 20, 15, 40, 200 },
                },
                UI.Label {
                    text = img.name, fontFamily = "sans",
                    fontSize = 10, fontColor = C.dim,
                    textAlign = "center",
                    width = 108,
                },
            },
        }
        table.insert(thumbChildren, card)
    end

    return {
        UI.Panel {
            width = "100%",
            flexDirection = "row", flexWrap = "wrap",
            gap = 10, justifyContent = "flex-start",
            children = thumbChildren,
        },
        -- 底部占位
        UI.Panel { width = "100%", height = 48 },
    }
end

-- ============================================================================
-- 构建音频区域子节点（返回 children 数组，非 ScrollView）
-- ============================================================================
local function BuildAudioChildren()
    local sectionChildren = {}

    for _, cat in ipairs(AUDIO_CATALOG) do
        local isBGM = (cat.category == "BGM")
        local headerColor = isBGM and C.gold or C.accent

        table.insert(sectionChildren, UI.Label {
            text = "── " .. cat.category .. " ──", fontFamily = "sans",
            fontSize = 13, fontColor = headerColor, fontWeight = "bold",
            marginTop = 6, textAlign = "center", width = "100%",
        })

        for _, item in ipairs(cat.items) do
            local playBtn ---@type Widget

            if isBGM then
                playBtn = UI.Button {
                    text = "播放",
                    width = 52, height = 26, fontSize = 10,
                    backgroundColor = C.playBtn,
                    textColor = { 200, 255, 200, 255 },
                    borderRadius = 6,
                    onClick = function()
                        ToggleBGMPreview(item.path, playBtn)
                    end,
                }
            else
                playBtn = UI.Button {
                    text = "播放",
                    width = 52, height = 26, fontSize = 10,
                    backgroundColor = C.playBtn,
                    textColor = { 200, 255, 200, 255 },
                    borderRadius = 6,
                    onClick = function()
                        AudioManager.PlaySFX(item.path, 0.8)
                    end,
                }
            end

            table.insert(sectionChildren, UI.Panel {
                flexDirection = "row", alignItems = "center", gap = 8,
                width = "100%", paddingHorizontal = 8, paddingVertical = 4,
                backgroundColor = C.cardBg,
                borderRadius = 6,
                children = {
                    UI.Label {
                        text = item.name, fontSize = 12, fontFamily = "sans", fontColor = C.text,
                        flex = 1,
                    },
                    UI.Label {
                        text = item.path, fontSize = 9, fontFamily = "sans", fontColor = { 120, 110, 150, 150 },
                        flexShrink = 1,
                    },
                    playBtn,
                },
            })
        end
    end

    -- 底部占位行，把最后一项顶上来
    for i = 1, 3 do
        table.insert(sectionChildren, UI.Panel {
            flexDirection = "row", alignItems = "center",
            width = "100%", paddingHorizontal = 8, paddingVertical = 4,
            backgroundColor = C.cardBg,
            borderRadius = 6,
            children = {
                UI.Label {
                    text = "（未定义）", fontSize = 12, fontFamily = "sans", fontColor = { 100, 90, 120, 100 },
                    flex = 1,
                },
            },
        })
    end

    return sectionChildren
end

-- ============================================================================
-- 填充 ScrollView 内容（清空后重新添加子节点）
-- ============================================================================
local function FillScrollContent(children)
    if not scrollView_ then return end
    scrollView_:ClearChildren()
    for _, child in ipairs(children) do
        scrollView_:AddChild(child)
    end
    scrollView_:ScrollToTop()
end

-- ============================================================================
-- 创建资源管理器弹窗
-- root: UI root 节点引用（用于挂载预览弹窗）
-- ============================================================================
function ResourceManager.CreateModal(root)
    previewingBGM_ = nil
    rootRef_ = root

    local activeTab = "images"

    -- Tab 按钮样式
    local tabActiveBg = C.accent
    local tabActiveTxt = { 30, 20, 50, 255 }
    local tabInactiveBg = { 60, 45, 100, 180 }
    local tabInactiveTxt = C.dim

    ---@type Widget
    local btnImages
    ---@type Widget
    local btnAudio

    -- 切换逻辑：清空 ScrollView 后填入对应内容
    local function switchTab(tabId)
        if activeTab == tabId then return end
        activeTab = tabId
        AudioManager.PlaySFX(AudioManager.SFX.UI_CLICK, 0.3)
        if tabId == "images" then
            FillScrollContent(BuildImageChildren())
            btnImages:SetStyle({ backgroundColor = tabActiveBg, textColor = tabActiveTxt })
            btnAudio:SetStyle({ backgroundColor = tabInactiveBg, textColor = tabInactiveTxt })
        else
            FillScrollContent(BuildAudioChildren())
            btnImages:SetStyle({ backgroundColor = tabInactiveBg, textColor = tabInactiveTxt })
            btnAudio:SetStyle({ backgroundColor = tabActiveBg, textColor = tabActiveTxt })
        end
    end

    btnImages = UI.Button {
        text = "图片资源", fontFamily = "sans",
        width = 100, height = 32, fontSize = 12,
        borderRadius = 16,
        backgroundColor = tabActiveBg,
        textColor = tabActiveTxt,
        onClick = function() switchTab("images") end,
    }
    btnAudio = UI.Button {
        text = "音频资源", fontFamily = "sans",
        width = 100, height = 32, fontSize = 12,
        borderRadius = 16,
        backgroundColor = tabInactiveBg,
        textColor = tabInactiveTxt,
        onClick = function() switchTab("audio") end,
    }

    scrollView_ = UI.ScrollView {
        width = "100%", flexGrow = 1, flexShrink = 1, flexBasis = 0,
        scrollY = true, bounces = false,
        paddingBottom = 40,
    }
    -- 默认填充图片内容
    FillScrollContent(BuildImageChildren())

    modal_ = UI.Modal {
        title = "资源管理器",
        size = Settings.ModalSize("fullscreen"),
        onClose = function()
            if previewingBGM_ then
                previewingBGM_ = nil
                AudioManager.PlayBGM(AudioManager.BGM.TITLE, 0.3)
            end
            if previewModal_ then
                previewModal_:Close()
                if rootRef_ then rootRef_:RemoveChild(previewModal_) end
                previewModal_ = nil
            end
        end,
        children = {
            -- Tab 切换栏
            UI.Panel {
                width = "100%", flexDirection = "row",
                justifyContent = "center", gap = 12,
                paddingVertical = 6,
                children = { btnImages, btnAudio },
            },
            -- 滚动内容区
            scrollView_,
        },
    }

    return modal_
end

--- 获取预览弹窗引用（用于 Destroy 清理）
function ResourceManager.GetPreviewModal()
    return previewModal_
end

--- 关闭并清理
function ResourceManager.Cleanup()
    if previewModal_ then
        if rootRef_ then rootRef_:RemoveChild(previewModal_) end
        previewModal_ = nil
    end
    if modal_ then
        if modal_:IsOpen() then modal_:Close() end
    end
    previewingBGM_ = nil
    modal_ = nil
    rootRef_ = nil
    scrollView_ = nil
end

return ResourceManager

