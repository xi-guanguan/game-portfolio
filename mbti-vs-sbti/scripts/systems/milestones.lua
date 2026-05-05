-- ============================================================================
-- 里程碑系统 (Milestone System)
-- P4-B2: 跨局成长感——首次通关、首次击杀BOSS、全人格Lv.5等
-- 本模块负责：里程碑定义、运行时检测、状态管理
-- 持久化由 P4-B3 (clientCloud) 后续实现
-- ============================================================================

local CFG = require("data.config")

local M = {}

-- ============================================================================
-- 里程碑定义
-- ============================================================================
-- 每个里程碑: { id, name, desc, icon, check(ctx) → bool }
-- ctx 包含当前局运行时数据，由 check() 判断是否解锁
-- ============================================================================

M.DEFINITIONS = {
    -- === 战斗成就 ===
    { id = "first_wave5",     name = "初战告捷",     desc = "首次存活到第 5 波",
      icon = "5",  check = function(ctx) return ctx.wave >= 5 end },
    { id = "first_wave10",    name = "站稳脚跟",     desc = "首次存活到第 10 波",
      icon = "10", check = function(ctx) return ctx.wave >= 10 end },
    { id = "first_wave20",    name = "中流砥柱",     desc = "首次存活到第 20 波",
      icon = "20", check = function(ctx) return ctx.wave >= 20 end },
    { id = "first_wave30",    name = "百战不殆",     desc = "首次存活到第 30 波",
      icon = "30", check = function(ctx) return ctx.wave >= 30 end },
    { id = "first_victory",   name = "通关！",       desc = "首次通关全 40 波",
      icon = "V",  check = function(ctx) return ctx.victory == true end },
    { id = "first_endless50", name = "无尽先锋",     desc = "无尽模式存活到第 50 波",
      icon = "50", check = function(ctx) return ctx.wave >= 50 and ctx.endless end },

    -- === BOSS 击杀 ===
    { id = "first_boss_kill", name = "弑龙勇士",     desc = "首次击杀 BOSS",
      icon = "B",  check = function(ctx) return ctx.bossKills >= 1 end },
    { id = "boss_kill_5",     name = "BOSS 猎手",    desc = "单局击杀 5 个 BOSS",
      icon = "B5", check = function(ctx) return ctx.bossKills >= 5 end },

    -- === 击杀量 ===
    { id = "kills_100",       name = "百人斩",       desc = "单局击杀 100 个敌人",
      icon = "百", check = function(ctx) return ctx.kills >= 100 end },
    { id = "kills_500",       name = "五百人斩",     desc = "单局击杀 500 个敌人",
      icon = "五", check = function(ctx) return ctx.kills >= 500 end },

    -- === 人格成长 ===
    { id = "first_lv3",       name = "初窥门径",     desc = "任意人格达到 Lv.3",
      icon = "L3", check = function(ctx) return ctx.maxPersonalityLv >= 3 end },
    { id = "first_lv5",       name = "登峰造极",     desc = "任意人格达到 Lv.5",
      icon = "L5", check = function(ctx) return ctx.maxPersonalityLv >= 5 end },
    { id = "all_lv3",         name = "全面发展",     desc = "全部 16 人格达到 Lv.3",
      icon = "A3", check = function(ctx) return ctx.minPersonalityLv >= 3 end },

    -- === 天赋 ===
    { id = "talents_10",      name = "天赋异禀",     desc = "单局获取 10 个天赋",
      icon = "T",  check = function(ctx) return ctx.talentCount >= 10 end },
}

-- 按 id 建索引
M.DEF_MAP = {}
for _, def in ipairs(M.DEFINITIONS) do
    M.DEF_MAP[def.id] = def
end

-- ============================================================================
-- 运行时状态
-- ============================================================================

-- 已解锁的里程碑 { [id] = true }
-- 本局新解锁的里程碑 id 列表
local unlocked = {}
local newlyUnlocked = {}

--- 重置（新局开始时调用）
function M.reset()
    -- 注意：unlocked 跨局保留（直到被 loadSave 覆盖或进程重启）
    -- newlyUnlocked 每局重置
    newlyUnlocked = {}
end

--- 硬重置（进程级别，全部清空）
function M.hardReset()
    unlocked = {}
    newlyUnlocked = {}
end

--- 从存档加载已解锁列表
---@param saved table { [id] = true }
function M.loadSave(saved)
    unlocked = {}
    if saved then
        for id, v in pairs(saved) do
            if v then unlocked[id] = true end
        end
    end
    newlyUnlocked = {}
end

--- 获取已解锁列表（用于存档）
---@return table { [id] = true }
function M.getSaveData()
    local copy = {}
    for id, v in pairs(unlocked) do
        copy[id] = v
    end
    return copy
end

--- 检查里程碑解锁（在波次结束/结算时调用）
---@param ctx table 运行时上下文
---@return string[] 本次新解锁的里程碑 id 列表
function M.check(ctx)
    local justUnlocked = {}
    for _, def in ipairs(M.DEFINITIONS) do
        if not unlocked[def.id] and def.check(ctx) then
            unlocked[def.id] = true
            table.insert(newlyUnlocked, def.id)
            table.insert(justUnlocked, def.id)
        end
    end
    return justUnlocked
end

--- 获取本局所有新解锁的里程碑
---@return string[]
function M.getNewlyUnlocked()
    return newlyUnlocked
end

--- 获取所有里程碑的状态列表（用于 UI 展示）
---@return table[] { id, name, desc, icon, unlocked }
function M.getAll()
    local result = {}
    for _, def in ipairs(M.DEFINITIONS) do
        table.insert(result, {
            id = def.id,
            name = def.name,
            desc = def.desc,
            icon = def.icon,
            unlocked = unlocked[def.id] == true,
        })
    end
    return result
end

--- 获取已解锁数量
---@return number unlocked, number total
function M.getProgress()
    local count = 0
    for _ in pairs(unlocked) do
        count = count + 1
    end
    return count, #M.DEFINITIONS
end

--- 是否指定里程碑已解锁
---@param id string
---@return boolean
function M.isUnlocked(id)
    return unlocked[id] == true
end

return M
