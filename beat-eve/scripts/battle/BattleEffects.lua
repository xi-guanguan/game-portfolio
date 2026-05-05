-- ============================================================================
-- BattleEffects - 战斗视觉反馈效果（升级版）
-- 震屏、立绘闪烁、粒子喷射、屏幕闪光
-- ============================================================================

local AudioManager = require("core.AudioManager")
local SFX = AudioManager.SFX

local BattleEffects = {}

-- ============================================================================
-- 立绘动效关键帧队列
-- ============================================================================

---@type table<string, { frames: table[], index: number, timer: number }>
local portraitAnims_ = {}

--- 重置模块状态（战斗间调用，防止残留动画引用旧控件）
function BattleEffects.Reset()
    portraitAnims_ = {}
end

--- 推入一组关键帧到队列（覆盖同一 portrait 的旧动画）
---@param portrait any UI widget
---@param id string 唯一标识 "playerPortrait"|"enemyPortrait"
---@param frames table[] 关键帧列表 { { delay=秒, style={...} }, ... }
local function PushPortraitAnim(portrait, id, frames)
    portraitAnims_[id] = {
        portrait = portrait,
        frames = frames,
        index = 1,
        timer = frames[1].delay or 0,
    }
    -- 立即应用第一帧（如果 delay=0）
    if frames[1].delay <= 0 then
        portrait:SetStyle(frames[1].style)
        portraitAnims_[id].index = 2
        if #frames >= 2 then
            portraitAnims_[id].timer = frames[2].delay or 0
        end
    end
end

--- 查询指定立绘是否有正在播放的动画
---@param id string "playerPortrait"|"enemyPortrait"
---@return boolean
function BattleEffects.IsPortraitAnimating(id)
    return portraitAnims_[id] ~= nil
end

--- 每帧更新立绘动效队列
---@param dt number 帧间隔
function BattleEffects.UpdatePortraitAnims(dt)
    for id, anim in pairs(portraitAnims_) do
        if anim.index > #anim.frames then
            portraitAnims_[id] = nil
        else
            anim.timer = anim.timer - dt
            if anim.timer <= 0 then
                local frame = anim.frames[anim.index]
                anim.portrait:SetStyle(frame.style)
                anim.index = anim.index + 1
                if anim.index <= #anim.frames then
                    anim.timer = anim.frames[anim.index].delay or 0
                end
            end
        end
    end
end

-- ============================================================================
-- 震屏
-- ============================================================================

--- 触发震屏
---@param shake_ table 震屏状态表 { active, timer, intensity }
---@param intensity number|nil 强度，默认4
---@param duration number|nil 持续时间，默认0.3
function BattleEffects.TriggerShake(shake_, intensity, duration)
    shake_.active = true
    shake_.timer = duration or 0.3
    shake_.intensity = intensity or 4
end

--- 每帧更新震屏位移
---@param shake_ table 震屏状态表
---@param ui_ table UI引用表（需要 stageContainer）
---@param dt number 帧间隔
function BattleEffects.UpdateShake(shake_, ui_, dt)
    if not shake_.active then return end
    shake_.timer = shake_.timer - dt
    if shake_.timer <= 0 then
        shake_.active = false
        if ui_.stageContainer then
            ui_.stageContainer:SetStyle({ translateX = 0, translateY = 0 })
        end
        return
    end
    -- 震动幅度随时间衰减
    local decay = shake_.timer / (shake_.timer + dt)
    local dx = (math.random() - 0.5) * shake_.intensity * 2 * decay
    local dy = (math.random() - 0.5) * shake_.intensity * 2 * decay
    if ui_.stageContainer then
        ui_.stageContainer:SetStyle({ translateX = dx, translateY = dy })
    end
end

-- ============================================================================
-- 立绘闪烁（按行动类型区分颜色和强度）
-- ============================================================================

--- 闪烁立绘 - 轻击：单次闪烁 (B2-3)
---@param ui_ table UI引用表
---@param side string "player"|"enemy"
---@param color table|nil {r,g,b,a}
function BattleEffects.FlashPortrait(ui_, side, color)
    local portrait = ui_.root and ui_.root:FindById(side .. "Portrait")
    if portrait then
        local id = side .. "Portrait"
        PushPortraitAnim(portrait, id, {
            { delay = 0,    style = { opacity = 0.5, scale = 1.05 } },
            { delay = 0.12, style = { opacity = 1.0, scale = 1.0 } },
        })
    end
end

--- 重击闪烁 - 连闪2次 + 更大幅度 (B2-3)
---@param ui_ table UI引用表
---@param side string "player"|"enemy"
function BattleEffects.FlashPortraitHeavy(ui_, side)
    local portrait = ui_.root and ui_.root:FindById(side .. "Portrait")
    if portrait then
        local id = side .. "Portrait"
        PushPortraitAnim(portrait, id, {
            { delay = 0,    style = { opacity = 0.3, scale = 1.12 } },
            { delay = 0.08, style = { opacity = 0.8, scale = 1.06 } },
            { delay = 0.08, style = { opacity = 0.3, scale = 1.10 } },
            { delay = 0.10, style = { opacity = 1.0, scale = 1.0 } },
        })
    end
end

-- ============================================================================
-- 粒子喷射辅助（通过 particleWidget）
-- ============================================================================

--- 在角色位置喷射粒子
---@param ui_ table UI引用表（需要 particleWidget, root）
---@param side string "player"|"enemy"
---@param count number 粒子数量
---@param color table {r,g,b,a}
function BattleEffects.SpawnParticlesAtCharacter(ui_, side, count, color)
    if not ui_.particleWidget or not ui_.root then return end

    local portrait = ui_.root:FindById(side .. "Portrait")
    if portrait then
        local pl = portrait:GetAbsoluteLayout()
        local cx = pl.x + pl.w * 0.5
        local cy = pl.y + pl.h * 0.4
        ui_.particleWidget:Spawn(cx, cy, count, color)
    end
end

-- ============================================================================
-- 行动特效组合（视觉 + 音效）
-- ============================================================================

--- 蓄力特效（B4-1 螺旋聚拢升级 + 音符粒子）
function BattleEffects.PlayChargeEffect(ui_, side)
    local color = side == "player" and { 212, 165, 255, 255 } or { 255, 120, 120, 255 }
    if ui_.particleWidget and ui_.root then
        local portrait = ui_.root:FindById(side .. "Portrait")
        if portrait then
            local pl = portrait:GetAbsoluteLayout()
            local cx = pl.x + pl.w * 0.5
            local cy = pl.y + pl.h * 0.8
            local h = pl.h * 0.6
            ui_.particleWidget:SpawnSpiral(cx, cy, h, 8, color)
            -- 蓄力时飘出音符
            ui_.particleWidget:SpawnNotes(cx, cy - h * 0.5, 3, color)
        else
            BattleEffects.SpawnParticlesAtCharacter(ui_, side, 6, color)
        end
    else
        BattleEffects.SpawnParticlesAtCharacter(ui_, side, 6, color)
    end
    AudioManager.PlaySFX(SFX.CHARGE_UP, 0.5)
end

--- 轻攻击特效（B4-2 弧形音波线升级 + 音符粒子）
function BattleEffects.PlayAttackSmallEffect(ui_, attackerSide, defenderSide, shake_)
    local hitColor = { 255, 180, 100, 255 }
    BattleEffects.SpawnParticlesAtCharacter(ui_, defenderSide, 10, hitColor)
    BattleEffects.FlashPortrait(ui_, defenderSide, hitColor)
    BattleEffects.TriggerShake(shake_, 4, 0.25)
    -- B4-2: 弧形音波线
    if ui_.particleWidget and ui_.root then
        local atkP = ui_.root:FindById(attackerSide .. "Portrait")
        local defP = ui_.root:FindById(defenderSide .. "Portrait")
        if atkP and defP then
            local al = atkP:GetAbsoluteLayout()
            local dl = defP:GetAbsoluteLayout()
            local ax = al.x + al.w * 0.5
            local ay = al.y + al.h * 0.4
            local dx = dl.x + dl.w * 0.5
            local dy = dl.y + dl.h * 0.4
            ui_.particleWidget:SpawnArcWave(ax, ay, dx, dy, hitColor)
            -- 音符粒子从受击处飞出
            ui_.particleWidget:SpawnNotes(dx, dy, 3, { 255, 200, 120, 255 })
        end
    end
    AudioManager.PlaySFX(SFX.ATTACK_SMALL, 0.5)
end

--- 重攻击特效（B4-3 全屏闪光+冲击波升级 + 音符爆发）
function BattleEffects.PlayAttackBigEffect(ui_, attackerSide, defenderSide, shake_)
    local hitColor = { 255, 80, 50, 255 }
    BattleEffects.SpawnParticlesAtCharacter(ui_, defenderSide, 18, hitColor)
    BattleEffects.FlashPortraitHeavy(ui_, defenderSide)
    BattleEffects.TriggerShake(shake_, 8, 0.45)
    -- B4-3: 全屏闪光 + 冲击波 + 音符爆发
    if ui_.particleWidget and ui_.root then
        ui_.particleWidget:TriggerFlash(80)
        local defP = ui_.root:FindById(defenderSide .. "Portrait")
        if defP then
            local dl = defP:GetAbsoluteLayout()
            local cx = dl.x + dl.w * 0.5
            local cy = dl.y + dl.h * 0.4
            ui_.particleWidget:SpawnShockwave(cx, cy, hitColor)
            -- 重击音符爆发（更多、更大）
            ui_.particleWidget:SpawnNotes(cx, cy, 6, { 255, 100, 60, 255 })
        end
    end
    AudioManager.PlaySFX(SFX.ATTACK_BIG, 0.2)
end

--- 防御格挡特效 (B4-4: 盾形护罩升级，方向区分)
function BattleEffects.PlayDefendEffect(ui_, side)
    local shieldColor = side == "player" and { 68, 136, 255, 255 } or { 200, 80, 120, 255 }
    BattleEffects.SpawnParticlesAtCharacter(ui_, side, 6, shieldColor)
    -- B4-4: 盾形护罩（传递 side 区分方向）
    if ui_.particleWidget and ui_.root then
        local portrait = ui_.root:FindById(side .. "Portrait")
        if portrait then
            local pl = portrait:GetAbsoluteLayout()
            local cx = pl.x + pl.w * 0.5
            local cy = pl.y + pl.h * 0.4
            local sw = pl.w * 1.2
            local sh = pl.h * 0.8
            ui_.particleWidget:SpawnShield(cx, cy, sw, sh, side)
        end
    end
    AudioManager.PlaySFX(SFX.DEFEND_BLOCK, 0.5)
end

--- 蓄力被打断特效 (B4-5: 碎裂环升级)
function BattleEffects.PlayChargeBreakEffect(ui_, side, shake_)
    local breakColor = { 255, 100, 100, 255 }
    BattleEffects.SpawnParticlesAtCharacter(ui_, side, 6, breakColor)
    -- B4-5: 蓄力碎裂环
    if ui_.particleWidget and ui_.root then
        local portrait = ui_.root:FindById(side .. "Portrait")
        if portrait then
            local pl = portrait:GetAbsoluteLayout()
            local cx = pl.x + pl.w * 0.5
            local cy = pl.y + pl.h * 0.4
            ui_.particleWidget:SpawnChargeBreak(cx, cy)
        end
    end
    BattleEffects.TriggerShake(shake_, 3, 0.15)
    AudioManager.PlaySFX(SFX.CHARGE_BREAK, 0.5)
end

--- 反击特效 (B4-6: 电弧线升级 + 音符爆发)
function BattleEffects.PlayCounterEffect(ui_, side, shake_)
    local counterColor = { 255, 255, 100, 255 }
    BattleEffects.SpawnParticlesAtCharacter(ui_, side, 10, counterColor)
    -- B4-6: 反击电弧 + 音符
    if ui_.particleWidget and ui_.root then
        local portrait = ui_.root:FindById(side .. "Portrait")
        if portrait then
            local pl = portrait:GetAbsoluteLayout()
            local cx = pl.x + pl.w * 0.5
            local cy = pl.y + pl.h * 0.4
            ui_.particleWidget:SpawnLightning(cx, cy)
            ui_.particleWidget:SpawnNotes(cx, cy, 4, counterColor)
        end
    end
    BattleEffects.TriggerShake(shake_, 3, 0.15)
    AudioManager.PlaySFX(SFX.COUNTER_HIT, 0.5)
end

--- 受伤特效（玩家专用，区别于普通受击）
---@param heavy boolean|nil 是否重击受伤
function BattleEffects.PlayDamageEffect(ui_, shake_, heavy)
    local dmgColor = { 255, 50, 50, 255 }
    BattleEffects.SpawnParticlesAtCharacter(ui_, "player", heavy and 12 or 8, dmgColor)
    if heavy then
        BattleEffects.FlashPortraitHeavy(ui_, "player")
    else
        BattleEffects.FlashPortrait(ui_, "player", dmgColor)
    end
    BattleEffects.TriggerShake(shake_, heavy and 8 or 6, heavy and 0.4 or 0.35)
    AudioManager.PlaySFX(SFX.DAMAGE_TAKEN, 0.55)
end

--- 治疗特效
function BattleEffects.PlayHealEffect(ui_)
    local healColor = { 68, 255, 68, 255 }
    BattleEffects.SpawnParticlesAtCharacter(ui_, "player", 8, healColor)
    AudioManager.PlaySFX(SFX.HEAL, 0.43)
end

-- ============================================================================
-- 角色立绘行动动效（基于时间的关键帧队列）
-- 玩家: 音=上下微颤, 奏=右上摇动, 鸣=左上→右下重击, 静=左后退
-- 敌方: 水平镜像 (左右反转)
-- 立绘已有 CSS transition (translateX/Y 0.12s, scale 0.15s)，
-- 关键帧只需在正确时刻设置目标值，transition 自动补间。
-- ============================================================================

--- 播放角色立绘行动动效
---@param ui_ table UI引用
---@param side string "player"|"enemy"
---@param action string 行动类型: "charge"|"attackSmall"|"attackBig"|"defend"
function BattleEffects.PlayActionPortraitAnim(ui_, side, action)
    if not ui_.root then return end
    local portrait = ui_.root:FindById(side .. "Portrait")
    if not portrait then return end

    local id = side .. "Portrait"
    -- 敌方镜像系数: 水平方向反转
    local mx = (side == "enemy") and -1 or 1

    if action == "charge" then
        -- 音: 上下微颤 — 快速抖动3次后归位
        PushPortraitAnim(portrait, id, {
            { delay = 0,    style = { translateY = -6 } },
            { delay = 0.08, style = { translateY = 5 } },
            { delay = 0.08, style = { translateY = -4 } },
            { delay = 0.08, style = { translateY = 3 } },
            { delay = 0.06, style = { translateY = 0, opacity = 1.0 } },
        })

    elseif action == "attackSmall" then
        -- 奏: 向右上颤动10%后回位 (敌方镜像为左上)
        PushPortraitAnim(portrait, id, {
            { delay = 0,    style = { translateX = 10 * mx, translateY = -8, scale = 1.06 } },
            { delay = 0.12, style = { translateX = 0, translateY = 0, scale = 1.0, opacity = 1.0 } },
        })

    elseif action == "attackBig" then
        -- 鸣: 先向左上小颤动10%，再向右下小颤动10%，回位
        PushPortraitAnim(portrait, id, {
            { delay = 0,    style = { translateX = -8 * mx, translateY = -10, scale = 1.08 } },
            { delay = 0.12, style = { translateX = 14 * mx, translateY = 6, scale = 1.12 } },
            { delay = 0.14, style = { translateX = 0, translateY = 0, scale = 1.0, opacity = 1.0 } },
        })

    elseif action == "defend" then
        -- 静: 向左(后方)后退10%后回位 (敌方镜像为右后退)
        PushPortraitAnim(portrait, id, {
            { delay = 0,    style = { translateX = -12 * mx, scale = 0.95 } },
            { delay = 0.15, style = { translateX = 0, scale = 1.0, opacity = 1.0 } },
        })
    end
end

return BattleEffects

