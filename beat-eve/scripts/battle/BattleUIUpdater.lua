-- ============================================================================
-- BattleUIUpdater - 战斗界面运行时 UI 更新
-- 从 BattleScreen 拆分出的独立模块
-- ============================================================================

local GameRun = require("core.GameRun")
local BattleLogic = require("battle.BattleLogic")
local SIPreviewCalc = require("battle.SIPreviewCalculator")
local SIEngine = require("battle.SkillInstrumentEngine")
local GT = require("core.GameTheme")
local BattleUIUpdater = {}

-- 战斗反馈色常量（运行时动态反馈，集中管理）
local FB = {
    hurtRed       = GT.dangerRed,                        -- 受伤闪烁
    outputGold    = { 255, 220, 100, 255 },              -- 输出伤害=金（功能色）
    defendBlue    = GT.skillBlue,                        -- 防御=蓝
    chargePurple  = GT.accent,                           -- 蓄力=紫
    failRed       = { 255, 120, 120, 255 },              -- 失败/miss=浅红（功能色）
    perfectGold   = { 255, 220, 80, 255 },               -- 完美/连击=亮金（功能色）
    victoryGreen  = GT.healGreen,                        -- 胜利=绿
    defeatRed     = { 200, 100, 100, 255 },              -- 败北=暗红（功能色）
    -- 数值预览状态色
    valBuffed     = GT.withAlpha(GT.gold, 220),          -- buff增益=金
    valDebuffed   = { 255, 80, 80, 220 },                -- debuff减益=红（功能色）
    valMixed      = { 255, 180, 100, 220 },              -- 增减混合=橙（功能色）
    valNormal     = GT.withAlpha(GT.textPrimary, 220),   -- 正常=白
    -- 蓄力槽动画
    chargeGlow    = GT.withAlpha(GT.accentGlow, 255),    -- 蓄力填充光晕
    chargeBorder  = GT.withAlpha(GT.accent, 180),        -- 蓄力填充边框
    enemyChargeGlow   = { 255, 150, 150, 255 },          -- 敌方蓄力光晕（功能色）
    enemyChargeBorder = GT.withAlpha(GT.hpEnemy, 180),   -- 敌方蓄力边框
    -- 注解标签
    annotGold     = GT.withAlpha(GT.gold, 160),
    -- 跟拍闪烁
    rhythmSuccess = GT.withAlpha(GT.healGreen, 180),
    rhythmFail    = GT.withAlpha(GT.hpEnemy, 180),
    -- 双颈吉他
    doubleNeck    = { 255, 200, 50, 220 },               -- 双颈提示（功能色）
    -- 幽灵风格防御描述
    ghostDefend   = GT.withAlpha(GT.accent, 200),
    normalDefend  = { 68, 136, 255, 180 },               -- 防御蓝（功能色）
    -- 浮动数字
    floatDmg      = { 255, 80, 80 },                     -- 浮动伤害数字=红
    floatHeal     = { 80, 255, 80 },                      -- 浮动回复数字=绿
}

-- 从 BattleUIBuilder 获取颜色常量（延迟加载避免循环）
local COLORS_

local function GetColors()
    if not COLORS_ then
        COLORS_ = require("battle.BattleUIBuilder").COLORS
    end
    return COLORS_
end

--- 上次节奏感快照（用于检测变化）
local lastPlayerHp_ = -1
local lastEnemyHp_ = -1
local lastPlayerCharge_ = -1
local lastEnemyCharge_ = -1

--- 重置模块状态（战斗间调用，防止残留动画/闪烁）
function BattleUIUpdater.Reset()
    lastPlayerHp_ = -1
    lastEnemyHp_ = -1
    lastPlayerCharge_ = -1
    lastEnemyCharge_ = -1
end

--- 更新所有基础 UI（节奏感条、蓄力槽、回合数）+ 变化闪烁
---@param battle_ table 战斗状态
---@param ui_ table UI引用
function BattleUIUpdater.UpdateAllUI(battle_, ui_)
    local r = ui_.root
    if not r then return end
    local UpdateChargeSlots = require("battle.BattleUIBuilder").UpdateChargeSlots
    local COLORS = GetColors()

    -- 同步蓄力到 GameRun，供 SIEngine/Preview 的共鸣等技艺读取
    GameRun.Set("charge", battle_.playerCharge or 0)

    -- 节奏感
    local playerHp = GameRun.Get("playerHp")
    local maxPlayerHp = GameRun.Get("maxPlayerHp")
    local playerHpPct = maxPlayerHp > 0 and (playerHp / maxPlayerHp) or 1
    local enemyHpPct = battle_.enemyMaxHp > 0
        and (battle_.enemyHp / battle_.enemyMaxHp) or 1

    local pFill = r:FindById("playerHp_fill")
    if pFill then
        pFill:SetStyle({ width = math.floor(playerHpPct * 100) .. "%" })
        -- 节奏感下降时闪红
        if lastPlayerHp_ >= 0 and playerHp < lastPlayerHp_ then
            pFill:SetStyle({ backgroundColor = GT.dangerRed })
            pFill:SetStyle({ backgroundColor = COLORS.hpPlayer })
        end
        -- 节奏感低于 30% 时颜色变为橙色
        if playerHpPct < 0.3 then
            pFill:SetStyle({ backgroundColor = GT.shopOrange })
        end
    end

    -- B6-2: 玩家节奏感浮动伤害数字
    if lastPlayerHp_ >= 0 and playerHp ~= lastPlayerHp_ and ui_.floatingText then
        local delta = playerHp - lastPlayerHp_
        if pFill then
            local bl = pFill:GetAbsoluteLayout()
            if bl then
                local color = delta < 0 and FB.floatDmg or FB.floatHeal
                local text = delta > 0 and ("+" .. delta) or tostring(delta)
                ui_.floatingText:Spawn(bl.x + bl.w * 0.5, bl.y - 8, text, color, 20)
            end
        end
    end
    lastPlayerHp_ = playerHp

    local pText = r:FindById("playerHp_text")
    if pText then
        local shield = battle_.playerShield or 0
        if shield > 0 then
            pText:SetText(playerHp .. "+" .. shield .. "/" .. maxPlayerHp)
        else
            pText:SetText(playerHp .. "/" .. maxPlayerHp)
        end
    end

    -- 护盾条显示 (叠加在HP条上方)
    local shieldFill = r:FindById("playerShield_fill")
    if shieldFill then
        local shield = battle_.playerShield or 0
        if shield > 0 and maxPlayerHp > 0 then
            local shieldPct = math.min(1, shield / maxPlayerHp)
            shieldFill:SetStyle({
                width = math.floor(shieldPct * 100) .. "%",
                opacity = 0.8,
            })
        else
            shieldFill:SetStyle({ width = "0%", opacity = 0 })
        end
    end

    local eFill = r:FindById("enemyHp_fill")
    if eFill then
        eFill:SetStyle({ width = math.floor(enemyHpPct * 100) .. "%" })
        -- 敌方节奏感下降闪白
        if lastEnemyHp_ >= 0 and battle_.enemyHp < lastEnemyHp_ then
            eFill:SetStyle({ backgroundColor = { 255, 255, 200, 255 } })  -- 闪白反馈（功能色）
            eFill:SetStyle({ backgroundColor = COLORS.hpEnemy })
        end
    end

    -- B6-2: 敌方节奏感浮动伤害数字
    if lastEnemyHp_ >= 0 and battle_.enemyHp ~= lastEnemyHp_ and ui_.floatingText then
        local delta = battle_.enemyHp - lastEnemyHp_
        if eFill then
            local bl = eFill:GetAbsoluteLayout()
            if bl then
                local color = delta < 0 and FB.floatDmg or FB.floatHeal
                local text = delta > 0 and ("+" .. delta) or tostring(delta)
                ui_.floatingText:Spawn(bl.x + bl.w * 0.5, bl.y - 8, text, color, 20)
            end
        end
    end
    lastEnemyHp_ = battle_.enemyHp

    local eText = r:FindById("enemyHp_text")
    if eText then eText:SetText(battle_.enemyHp .. "/" .. battle_.enemyMaxHp) end

    -- 蓄力槽（变化时有缩放动画）
    UpdateChargeSlots(ui_.playerChargeSlots, battle_.playerCharge, "player")
    UpdateChargeSlots(ui_.enemyChargeSlots, battle_.enemyCharge, "enemy")

    -- B6-3: 蓄力变化时，槽位弹跳 + 光晕脉冲
    if lastPlayerCharge_ >= 0 and battle_.playerCharge ~= lastPlayerCharge_ then
        local gained = battle_.playerCharge > lastPlayerCharge_
        local changedIdx = gained and battle_.playerCharge or lastPlayerCharge_
        if changedIdx >= 1 and changedIdx <= #ui_.playerChargeSlots then
            local slot = ui_.playerChargeSlots[changedIdx]
            if gained then
                -- 填充光晕：放大 + 边框高亮 → 回弹
                slot:Animate({
                    keyframes = {
                        [0]   = { scale = 1.6, borderColor = FB.chargeGlow },
                        [1]   = { scale = 1.0, borderColor = FB.chargeBorder },
                    },
                    duration = 0.2,
                    easing = "easeOut",
                    fillMode = "forwards",
                })
            else
                slot:Animate({
                    keyframes = {
                        [0]   = { scale = 1.4 },
                        [1]   = { scale = 1.0 },
                    },
                    duration = 0.15,
                    easing = "easeOut",
                    fillMode = "forwards",
                })
            end
        end
    end
    lastPlayerCharge_ = battle_.playerCharge

    if lastEnemyCharge_ >= 0 and battle_.enemyCharge ~= lastEnemyCharge_ then
        local gained = battle_.enemyCharge > lastEnemyCharge_
        local changedIdx = gained and battle_.enemyCharge or lastEnemyCharge_
        if changedIdx >= 1 and changedIdx <= #ui_.enemyChargeSlots then
            local slot = ui_.enemyChargeSlots[changedIdx]
            if gained then
                slot:Animate({
                    keyframes = {
                        [0]   = { scale = 1.6, borderColor = FB.enemyChargeGlow },
                        [1]   = { scale = 1.0, borderColor = FB.enemyChargeBorder },
                    },
                    duration = 0.2,
                    easing = "easeOut",
                    fillMode = "forwards",
                })
            else
                slot:Animate({
                    keyframes = {
                        [0]   = { scale = 1.4 },
                        [1]   = { scale = 1.0 },
                    },
                    duration = 0.15,
                    easing = "easeOut",
                    fillMode = "forwards",
                })
            end
        end
    end
    lastEnemyCharge_ = battle_.enemyCharge

    -- 回合
    if ui_.roundLabel then
        ui_.roundLabel:SetText("第 " .. battle_.round .. " 回合")
    end

    -- 实时数值预览
    BattleUIUpdater.UpdateSkillValuePreviews(battle_, ui_)
end

--- 显示反馈文字（带缩放 + 上浮 + 大小区分 + 颜色编码）(B7-1)
---@param battle_ table 战斗状态
---@param ui_ table UI引用
---@param text string 反馈内容
function BattleUIUpdater.ShowFeedback(battle_, ui_, text)
    battle_.feedbackText = text
    battle_.feedbackTimer = 2.0
    if ui_.feedbackLabel then
        -- 根据内容选择颜色和字号
        local fontColor = GT.textPrimary
        local fontSize = 18  -- 默认次要
        local isImportant = false

        if text:find("伤害") and text:find("受到") then
            fontColor = FB.hurtRed                      -- 受伤=红
            fontSize = 24; isImportant = true
        elseif text:find("伤害") and text:find("造成") then
            fontColor = FB.outputGold                   -- 输出=金
            fontSize = 24; isImportant = true
        elseif text:find("防御") then
            fontColor = FB.defendBlue                   -- 防御=蓝
            fontSize = 20
        elseif text:find("蓄力") then
            fontColor = FB.chargePurple                 -- 蓄力=紫
            fontSize = 16
        elseif text:find("失败") or text:find("miss") or text:find("超时") then
            fontColor = FB.failRed                      -- 失败=浅红
            fontSize = 22; isImportant = true
        elseif text:find("完美") or text:find("COMBO") or text:find("连击") then
            fontColor = FB.perfectGold                  -- 完美=亮金
            fontSize = 24; isImportant = true
        elseif text:find("胜利") then
            fontColor = FB.victoryGreen                 -- 胜利=绿
            fontSize = 26; isImportant = true
        elseif text:find("败北") then
            fontColor = FB.defeatRed                    -- 败北=暗红
            fontSize = 26; isImportant = true
        end

        -- 上浮 + 弹入动画：从下方 translateY=5 弹到 0，同时缩放
        local startScale = isImportant and 1.4 or 1.2
        -- 长文本换行（每行最多21个字符）
        local displayText = text
        local charCount = utf8.len(text) or #text
        if charCount > 21 then
            displayText = ""
            local lineLen = 0
            for _, code in utf8.codes(text) do
                local ch = utf8.char(code)
                displayText = displayText .. ch
                lineLen = lineLen + 1
                if lineLen >= 21 then
                    displayText = displayText .. "\n"
                    lineLen = 0
                end
            end
        end

        ui_.feedbackLabel:SetStyle({
            fontColor = fontColor,
            fontSize = fontSize,
            scale = startScale,
            translateY = 6,
            textShadowColor = { 0, 0, 0, 180 },
            textShadowOffset = { 0, 2 },
        })
        ui_.feedbackLabel:SetText(displayText)
        ui_.feedbackLabel:SetStyle({ scale = 1.0, translateY = 0 })
    end
end

--- 更新阶段标签
---@param ui_ table UI引用
---@param text string 阶段文字
function BattleUIUpdater.UpdatePhaseLabel(ui_, text)
    if ui_.phaseLabel then ui_.phaseLabel:SetText(text) end
end

--- 更新敌方意图显示（图标+描述）
--- 支持隐藏模式: hidden=true 时显示 "?" 而非实际意图
---@param battle_ table 战斗状态
---@param ui_ table UI引用
---@param hidden boolean|nil 是否隐藏意图（默认false=可见）
function BattleUIUpdater.UpdateIntent(battle_, ui_, hidden)
    if not ui_.root then return end
    local INTENT_ICONS = require("battle.BattleUIBuilder").INTENT_ICONS

    local SKILL_ICON_IMAGES = require("battle.BattleUIBuilder").SKILL_ICON_IMAGES

    -- 图标容器引用
    local intentIconBox = ui_.root and ui_.root:FindById("intentIconBox") or nil

    -- 隐藏模式: 收起图标容器，仅用文字表示未知
    if hidden then
        if intentIconBox then intentIconBox:SetStyle({ width = 0 }) end
        if ui_.intentIconUnknown then
            ui_.intentIconUnknown:SetStyle({ opacity = 0 })
        end
        if ui_.intentIcon then
            ui_.intentIcon:SetStyle({ opacity = 0 })
        end
        if ui_.intentLabel then
            ui_.intentLabel:SetText("敌方意图未知...")
        end
        battle_.intentHidden_ = true
        return
    end

    battle_.intentHidden_ = false

    local action = battle_.enemyIntent
    local actionInfo = BattleLogic.ACTION_INFO[action]
    if not actionInfo then return end

    -- 揭示: 隐藏问号，显示图标贴图
    if ui_.intentIconUnknown then
        ui_.intentIconUnknown:SetStyle({ opacity = 0 })
    end
    local iconImg = SKILL_ICON_IMAGES[action]
    if ui_.intentIcon then
        if iconImg then
            -- 展开容器，显示技能图标
            if intentIconBox then intentIconBox:SetStyle({ width = 22 }) end
            ui_.intentIcon:SetStyle({ backgroundImage = iconImg, opacity = 1.0 })
        else
            -- 无图标时收起容器
            if intentIconBox then intentIconBox:SetStyle({ width = 0 }) end
            ui_.intentIcon:SetStyle({ opacity = 0 })
        end
    end

    local desc = BattleLogic.GetIntentDesc(battle_.enemyData, battle_.enemyCharge, action, battle_.enemyConsecDefend or 0)

    -- 追加敌方最终伤害预览
    local eDmg, eAnnots = SIPreviewCalc.PreviewEnemyDamage(battle_)
    if eDmg > 0 then
        desc = desc .. " (" .. eDmg .. ")"
    end

    if ui_.intentLabel then
        ui_.intentLabel:SetText(desc)
    end
end

--- 揭示敌方意图（结算阶段调用）
--- 如果意图已经可见则不重复操作
---@param battle_ table 战斗状态
---@param ui_ table UI引用
function BattleUIUpdater.RevealIntent(battle_, ui_)
    if not battle_.intentHidden_ then return end
    BattleUIUpdater.UpdateIntent(battle_, ui_, false)
end

--- 启用/禁用技能按钮（含可用性检查 + 静按钮描述动态更新）
---@param battle_ table 战斗状态
---@param ui_ table UI引用
---@param enabled boolean
---@param overrideCharge number|nil 覆盖蓄力值（钢琴第2次抉择用预测蓄力）
function BattleUIUpdater.SetActionButtonsEnabled(battle_, ui_, enabled, overrideCharge)
    -- 每个技能按钮对应的主题色 (用于 frame 发光)
    -- 技能帧发光色（功能色，与 BattleUIBuilder 按钮渐变色对应，需解构 gc[1..3]）
    local FRAME_COLORS = {
        charge      = { GT.accent[1], GT.accent[2], GT.accent[3] },
        attackSmall = { 255, 136, 136 },  -- 功能色：小攻击
        attackBig   = { 255, 68, 68 },    -- 功能色：大攻击
        defend      = { 68, 136, 255 },   -- 功能色：防御
    }

    -- ── 始终评估各技能可用性（4态灰度需要） ──
    local ACTION_MAP = {
        charge      = BattleLogic.ACTION.CHARGE,
        attackSmall = BattleLogic.ACTION.ATTACK_SMALL,
        attackBig   = BattleLogic.ACTION.ATTACK_BIG,
        defend      = BattleLogic.ACTION.DEFEND,
    }
    local checkCharge = overrideCharge or battle_.playerCharge
    local canAction = {}
    for key, actionEnum in pairs(ACTION_MAP) do
        local ok, _ = BattleLogic.CanUseAction(actionEnum, checkCharge)
        canAction[key] = ok
    end
    -- 效果器踏板：敌方禁用攻击时，奏/鸣强制不可用
    if battle_.playerAttackDisabled then
        canAction.attackSmall = false
        canAction.attackBig = false
    end

    -- 彩色 / B&W 图标路径
    local UIBuilder = require("battle.BattleUIBuilder")
    local ICONS_COLOR = UIBuilder.SKILL_ICON_IMAGES
    local ICONS_BW    = UIBuilder.SKILL_ICON_IMAGES_BW

    -- ── 4态视觉状态 ──
    -- S1: disabled + 不可用 → 纯 B&W 图标 (无遮罩, btn 0.8)
    -- S2: disabled + 可用   → 浅灰预测 (彩色 icon, btn 0.75, grey 0.45)
    -- S3: enabled  + 可用   → 全彩 (彩色 icon, btn 1.0, 无遮罩)
    -- S4: enabled  + 不可用 → 纯 B&W 图标 (无遮罩, btn 0.8)
    for key, btn in pairs(ui_.skillBtns) do
        -- bounceTimer 保护：弹跳动画期间跳过视觉重置，让按压缩放完整播放
        local bouncing = UIBuilder.skillBounceTimers_ and UIBuilder.skillBounceTimers_[key]
        local can = canAction[key]
        if enabled and can then
            -- S3: 全彩可用
            btn:SetDisabled(false)
            if not bouncing then
                btn:SetStyle({ opacity = 1.0, backgroundImage = ICONS_COLOR[key] })
            else
                btn:SetStyle({ backgroundImage = ICONS_COLOR[key] })
            end
        elseif not enabled and can then
            -- S2: 浅灰预测（下个窗口可用）
            btn:SetDisabled(true)
            btn.props.disabled = true
            if not bouncing then
                btn:SetStyle({ opacity = 0.75, backgroundImage = ICONS_COLOR[key] })
            else
                btn:SetStyle({ backgroundImage = ICONS_COLOR[key] })
            end
        else
            -- S1 / S4: 纯黑白 — 直接使用 B&W 图标，不加遮罩
            btn:SetDisabled(true)
            btn.props.disabled = true
            if not bouncing then
                btn:SetStyle({ opacity = 0.8, backgroundImage = ICONS_BW[key] })
            else
                btn:SetStyle({ backgroundImage = ICONS_BW[key] })
            end
        end
    end

    -- 仅抉择窗口打开时更新数值预览
    if enabled then
        BattleUIUpdater.UpdateSkillValuePreviews(battle_, ui_)
    end

    -- ── 灰色禁用遮罩 ──
    if ui_.skillGreyOverlays then
        for key, overlay in pairs(ui_.skillGreyOverlays) do
            if enabled and canAction[key] then
                -- S3: 无遮罩
                overlay:SetStyle({ opacity = 0 })
            elseif not enabled and canAction[key] then
                -- S2: 浅灰遮罩（预测性暗示）
                overlay:SetStyle({ opacity = 0.35 })
            else
                -- S1 / S4: B&W 图标已表达禁用，不叠加有色遮罩
                overlay:SetStyle({ opacity = 0 })
            end
        end
    end

    -- ── frame 发光 + 呼吸动画 ──
    if ui_.skillFrames then
        for key, frame in pairs(ui_.skillFrames) do
            local gc = FRAME_COLORS[key]
            if not gc then goto continue end
            local can = canAction[key]
            -- bounceTimer 保护：弹跳期间不覆盖 frame 的 scale/animate
            local bouncing = UIBuilder.skillBounceTimers_ and UIBuilder.skillBounceTimers_[key]
            if enabled and can then
                -- S3: 可用 → 亮边框 + glow + 舞台金色辅光 + 呼吸
                frame:SetStyle({
                    opacity = 1.0,
                    borderColor = { gc[1], gc[2], gc[3], 160 },
                    boxShadow = {
                        { x = 0, y = 0, blur = 10, spread = 2, color = { gc[1], gc[2], gc[3], 70 } },
                        { x = 0, y = 0, blur = 18, spread = 0, color = GT.withAlpha(GT.gold, 15) },  -- 舞台金色辅光
                    },
                    -- 恢复含 scale 的 transition（呼吸动画需要）
                    transition = "borderColor 0.3s easeOut, opacity 0.3s easeOut, scale 0.15s easeOut",
                })
                if not bouncing then
                    frame:Animate({
                        keyframes = {
                            [0]   = { scale = 1.0 },
                            [0.5] = { scale = 1.06 },
                            [1]   = { scale = 1.0 },
                        },
                        duration = 2.0,
                        easing = "easeInOut",
                        loop = true,
                    })
                end
            elseif not enabled and can then
                -- S2: 预测 → 微弱边框, 无 glow, 无呼吸
                if not bouncing then
                    frame:Animate(nil)
                    frame:SetStyle({
                        scale = 1.0,
                        opacity = 0.55,
                        borderColor = { gc[1], gc[2], gc[3], 60 },
                        boxShadow = {
                            { x = 0, y = 0, blur = 0, spread = 0, color = GT.transparent },
                        },
                        -- 移除 scale transition，防止残留动画
                        transition = "borderColor 0.3s easeOut, opacity 0.3s easeOut",
                    })
                else
                    -- 弹跳中：只更新非 scale 属性
                    frame:SetStyle({
                        opacity = 0.55,
                        borderColor = { gc[1], gc[2], gc[3], 60 },
                        boxShadow = {
                            { x = 0, y = 0, blur = 0, spread = 0, color = GT.transparent },
                        },
                    })
                end
            else
                -- S1 / S4: 纯黑白 → 暗淡, 无 glow, 停止动画
                if not bouncing then
                    frame:Animate(nil)
                    frame:SetStyle({
                        scale = 1.0,
                        opacity = enabled and 0.45 or 0.3,
                        borderColor = { gc[1], gc[2], gc[3], 30 },
                        boxShadow = {
                            { x = 0, y = 0, blur = 0, spread = 0, color = GT.transparent },
                        },
                        -- 移除 scale transition，防止残留动画
                        transition = "borderColor 0.3s easeOut, opacity 0.3s easeOut",
                    })
                else
                    -- 弹跳中：只更新非 scale 属性，保留 scale transition 让弹回动画平滑
                    frame:SetStyle({
                        opacity = enabled and 0.45 or 0.3,
                        borderColor = { gc[1], gc[2], gc[3], 30 },
                        boxShadow = {
                            { x = 0, y = 0, blur = 0, spread = 0, color = GT.transparent },
                        },
                    })
                end
            end
            ::continue::
        end
    end
end

-- ============================================================================
-- 实时数值预览
-- ============================================================================

--- 精简 annotation 文字为简短标签
---@param text string 原始 annotation 文字
---@return string 精简后的标签
local function shortenAnnot(text)
    return text
        :gsub("节奏感%(HP%)", "HP")
        :gsub("概率偷一蓄", "偷蓄")
        :gsub("已激活 ", "")
        :gsub("对蓄力%+", "蓄力+")
        :gsub(" 不丢蓄%+怒气", " 不丢蓄")
end

--- 将 annotations 列表（跳过第一条基础信息）写入 annotLabel，每条一行
---@param label Widget annotLabel 控件
---@param annots table annotations 数组
function BattleUIUpdater._SetAnnotTags(label, annots)
    if #annots <= 1 then
        label:SetText("")
        return
    end
    local tags = {}
    for i = 2, #annots do
        tags[#tags + 1] = shortenAnnot(annots[i].text)
    end
    label:SetText(table.concat(tags, "\n"))
    label:SetStyle({ fontColor = FB.annotGold })
end

--- 更新技能按钮下方的数值预览标签
---@param battle_ table 战斗状态
---@param ui_ table UI引用
function BattleUIUpdater.UpdateSkillValuePreviews(battle_, ui_)
    local valLabels = ui_.skillValueLabels
    local annotLabels = ui_.skillAnnotLabels
    if not valLabels then return end

    local A = BattleLogic.ACTION

    -- 音(蓄力): valLabel显示简要状态，annotLabel显示效果关键词（每行一个）
    if valLabels.charge then
        local chargeAnnots = SIPreviewCalc.PreviewCharge(battle_)
        local charge = battle_.playerCharge or 0
        local cap = GameRun.GetChargeCap()

        -- valLabel: 简要状态（已满 / 空白）
        if charge >= cap then
            valLabels.charge:SetText("已满!")
            valLabels.charge:SetStyle({ fontColor = FB.valDebuffed })
        else
            valLabels.charge:SetText("")
        end

        -- annotLabel: 效果关键词标签（跳过"已满!"，已在valLabel显示）
        if annotLabels.charge then
            -- 过滤掉"已满!"后用通用函数
            local filtered = { chargeAnnots[1] }  -- 保留第一条（基础信息，会被 _SetAnnotTags 跳过）
            for i = 2, #chargeAnnots do
                if chargeAnnots[i].text ~= "已满!" then
                    filtered[#filtered + 1] = chargeAnnots[i]
                end
            end
            BattleUIUpdater._SetAnnotTags(annotLabels.charge, filtered)
        end
    end

    -- 奏(小攻击): 显示最终伤害
    if valLabels.attackSmall then
        local dmg, annots, buffed, debuffed = SIPreviewCalc.PreviewPlayerDamage(A.ATTACK_SMALL, battle_)
        valLabels.attackSmall:SetText(dmg .. " 伤害")
        if buffed and debuffed then
            valLabels.attackSmall:SetStyle({ fontColor = FB.valMixed })
        elseif buffed then
            valLabels.attackSmall:SetStyle({ fontColor = FB.valBuffed })
        elseif debuffed then
            valLabels.attackSmall:SetStyle({ fontColor = FB.valDebuffed })
        else
            valLabels.attackSmall:SetStyle({ fontColor = FB.valNormal })
        end
        if annotLabels.attackSmall then
            BattleUIUpdater._SetAnnotTags(annotLabels.attackSmall, annots)
        end
    end

    -- 鸣(大攻击): 显示最终伤害
    if valLabels.attackBig then
        local dmg, annots, buffed, debuffed = SIPreviewCalc.PreviewPlayerDamage(A.ATTACK_BIG, battle_)
        valLabels.attackBig:SetText(dmg .. " 伤害")
        if buffed and debuffed then
            valLabels.attackBig:SetStyle({ fontColor = FB.valMixed })
        elseif buffed then
            valLabels.attackBig:SetStyle({ fontColor = FB.valBuffed })
        elseif debuffed then
            valLabels.attackBig:SetStyle({ fontColor = FB.valDebuffed })
        else
            valLabels.attackBig:SetStyle({ fontColor = FB.valNormal })
        end
        if annotLabels.attackBig then
            BattleUIUpdater._SetAnnotTags(annotLabels.attackBig, annots)
        end
    end

    -- 静(防御): 显示最终护盾值
    if valLabels.defend then
        local block, annots, buffed, debuffed = SIPreviewCalc.PreviewPlayerDefend(battle_)
        local isConsec = (battle_.playerConsecDefend or 0) >= 1
        valLabels.defend:SetText("护盾 " .. block .. (isConsec and "↑" or ""))
        if buffed and debuffed then
            valLabels.defend:SetStyle({ fontColor = FB.valMixed })
        elseif buffed then
            valLabels.defend:SetStyle({ fontColor = FB.valBuffed })
        elseif debuffed then
            valLabels.defend:SetStyle({ fontColor = FB.valDebuffed })
        else
            valLabels.defend:SetStyle({ fontColor = FB.valNormal })
        end
        if annotLabels.defend then
            BattleUIUpdater._SetAnnotTags(annotLabels.defend, annots)
        end
    end

    -- ========== 实时描述标签更新 ==========
    local descLabels = ui_.skillDescLabels
    if descLabels then
        local PD = BattleLogic.PLAYER_DAMAGE
        local charge = battle_.playerCharge or 0
        local gkp = require("battle.BattleUIBuilder").GetKeyPrefix

        -- 奏: 显示公式 "7+2×3"
        if descLabels.attackSmall then
            descLabels.attackSmall:SetText(gkp("attackSmall") .. "奏：需1音 " .. PD.attackSmall.base .. "+" .. PD.attackSmall.bonus .. "×" .. charge)
        end

        -- 鸣: 显示消耗+公式 "需2 18+5×3"
        if descLabels.attackBig then
            local bigCost = SIEngine.GetAttackBigCost()
            local bigBonus = SIEngine.GetAttackBigBonus()
            descLabels.attackBig:SetText(gkp("attackBig") .. "鸣：需" .. bigCost .. "音 " .. PD.attackBig.base .. "+" .. bigBonus .. "×" .. charge)
        end

        -- 静: 幽灵风格 → "耗1蓄力 无敌", 常规 → "基础9" / "连续↑ 基础17"
        if descLabels.defend then
            local PDef = BattleLogic.PLAYER_DEFEND
            local dp = gkp("defend")
            if SIEngine.HasGhostStyle() then
                descLabels.defend:SetText(dp .. "静：耗1音蓄 无敌")
                descLabels.defend:SetStyle({ fontColor = FB.ghostDefend })
            else
                local isConsec = (battle_.playerConsecDefend or 0) >= 1
                if isConsec then
                    descLabels.defend:SetText(dp .. "静：连续↑ 基础" .. PDef.consecutive)
                else
                    descLabels.defend:SetText(dp .. "静：基础" .. PDef.base)
                end
                descLabels.defend:SetStyle({ fontColor = FB.normalDefend })
            end
        end
    end

    -- 双颈吉他: 蓄力未满时提示 "双颈x2"
    if GameRun.HasRelic("double_neck") and (battle_.playerCharge or 0) < GameRun.GetChargeCap() then
        local dnColor = FB.doubleNeck
        for _, key in ipairs({ "charge", "attackSmall", "attackBig", "defend" }) do
            if annotLabels[key] then
                local cur = annotLabels[key]:GetText() or ""
                if cur ~= "" then
                    annotLabels[key]:SetText(cur .. "\n双颈x2")
                else
                    annotLabels[key]:SetText("双颈x2")
                end
                annotLabels[key]:SetStyle({ fontColor = dnColor })
            end
        end
    end
end

--- 绑定 Tooltip 数据回调到 BattleUIBuilder
--- 应在 BuildUITree 后调用一次
---@param battle_ table 战斗状态
function BattleUIUpdater.BindTooltipDataFn(battle_)
    local BattleUIBuilder = require("battle.BattleUIBuilder")
    local A = BattleLogic.ACTION

    BattleUIBuilder.tooltipDataFn_ = function(action)
        local lines = {}
        if action == A.CHARGE then
            local annots = SIPreviewCalc.PreviewCharge(battle_)
            for _, a in ipairs(annots) do
                lines[#lines + 1] = { text = a.text, color = a.color }
            end
        elseif action == A.ATTACK_SMALL then
            local _, annots = SIPreviewCalc.PreviewPlayerDamage(A.ATTACK_SMALL, battle_)
            for _, a in ipairs(annots) do
                lines[#lines + 1] = { text = a.text, color = a.color }
            end
        elseif action == A.ATTACK_BIG then
            local _, annots = SIPreviewCalc.PreviewPlayerDamage(A.ATTACK_BIG, battle_)
            for _, a in ipairs(annots) do
                lines[#lines + 1] = { text = a.text, color = a.color }
            end
        elseif action == A.DEFEND then
            local _, annots = SIPreviewCalc.PreviewPlayerDefend(battle_)
            for _, a in ipairs(annots) do
                lines[#lines + 1] = { text = a.text, color = a.color }
            end
        end
        return lines
    end
end

-- UpdateRhythmButton 已移除 (V1 专用, V2 使用 BattleScreenV2.UpdateRhythmButtonV2)

--- 切换跟拍按钮图标（常态/成功/失败）
--- 成功/失败状态会在短暂展示后自动回到常态
---@param ui_ table UI引用
---@param state string "idle"|"success"|"fail"
function BattleUIUpdater.SetRhythmIcon(ui_, state)
    if not ui_.rhythmBtn then return end
    local icon
    if state == "success" then
        icon = ui_.rhythmIconSuccess
    elseif state == "fail" then
        icon = ui_.rhythmIconFail
    else
        icon = ui_.rhythmIconIdle
    end
    if icon then
        ui_.rhythmBtn:SetStyle({ backgroundImage = icon })
    end
    -- 成功/失败短暂闪烁后恢复常态
    if state == "success" or state == "fail" then
        -- 闪烁动画
        if ui_.rhythmFrame then
            local flashColor = state == "success"
                and FB.rhythmSuccess
                or FB.rhythmFail
            ui_.rhythmFrame:SetStyle({
                borderColor = flashColor,
                boxShadow = {
                    { x = 0, y = 0, blur = 16, spread = 4, color = { flashColor[1], flashColor[2], flashColor[3], 120 } },
                },
            })
        end
    end
end

--- 跟拍按钮恢复常态图标（供外部延迟调用）
---@param ui_ table UI引用
function BattleUIUpdater.ResetRhythmIcon(ui_)
    BattleUIUpdater.SetRhythmIcon(ui_, "idle")
end

return BattleUIUpdater

