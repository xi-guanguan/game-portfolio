-- ============================================================================
-- InstrumentData - 全部 26 个乐器的数据定义
-- 初始 1 / 普通 7 / 调校 7 / 定制 7 / 典藏 4
-- v2.1: 等级调整 + 数值重平衡 + 6个新乐器
-- ============================================================================

local InstrumentData = {}

--- 等级常量
InstrumentData.TIER = {
    STARTER   = "starter",    -- 初始
    COMMON    = "common",     -- 普通
    TUNED     = "tuned",      -- 调校
    CUSTOM    = "custom",     -- 定制
    LEGENDARY = "legendary",  -- 典藏
}

--- 等级显示名
InstrumentData.TIER_LABEL = {
    starter   = T("tier.starter"),
    common    = T("tier.common"),
    tuned     = T("tier.tuned"),
    custom    = T("tier.custom"),
    legendary = T("tier.legendary"),
}

--- 等级颜色
InstrumentData.TIER_COLOR = {
    starter   = { 160, 220, 160, 255 },
    common    = { 180, 180, 180, 255 },
    tuned     = { 100, 180, 255, 255 },
    custom    = { 212, 165, 255, 255 },
    legendary = { 255, 215, 0, 255 },
}

--- 全部乐器定义 (每个唯一, 不可重复获取)
InstrumentData.ALL = {
    -- ========== 初始级 (1) - 不占乐器总限额 ==========
    {
        id = "electric_guitar",
        name = "老师送的电吉他",
        tier = "starter",
        isStarter = true,
        description = "跟拍容错+1，允许2次miss仍可行动",
        detail = "初始乐器，每局自动携带且不占乐器槽位。跟拍允许的miss次数+1（默认1次→2次），即3拍中miss2次仍可选择行动。钢琴模式下失效。",
        icon = "image/电吉他.jpg",
        params = { missBonus = { label = "容错+", value = 1, min = 0, max = 3 } },
    },

    -- ========== 普通级 (7) ==========
    {
        id = "practice_pad",
        name = "练习鼓垫",
        tier = "common",
        description = "前3回合开始时自动+5护盾",
        detail = "战斗的前3个回合，回合开始时自动获得5点护盾(无需使用静)。帮助开局站稳脚跟，之后效果消失。",
        icon = "image/练习鼓垫.jpg",
        params = { rounds = { label = "有效回合", value = 3, min = 0, max = 10 }, shieldBonus = { label = "自动护盾", value = 5, min = 0, max = 30 } },
    },
    {
        id = "acoustic_guitar",
        name = "木吉他",
        tier = "common",
        description = "攻击命中12%概率回复12节奏感(HP)",
        detail = "每次攻击(奏或鸣)命中敌方时，有12%概率回复12点节奏感(HP)。温和的续航补充。",
        icon = "image/木吉他.jpg",
        params = { healChance = { label = "回复概率", value = 0.12, min = 0, max = 1, step = 0.01, pct = true }, healAmount = { label = "回复HP", value = 12, min = 0, max = 30 } },
    },
    {
        id = "triangle",
        name = "三角铁",
        tier = "common",
        description = "每2回合防御时额外回复7节奏感(HP)",
        detail = "每隔2个回合(第2/4/6...回合)，若该回合选择静(防御)，额外回复7节奏感(HP)。自动计数。",
        icon = "image/三角铁.jpg",
        params = { interval = { label = "间隔回合", value = 2, min = 1, max = 5 }, heal = { label = "回复HP", value = 7, min = 0, max = 20 } },
    },
    {
        id = "tambourine",
        name = "铃鼓",
        tier = "common",
        description = "PERFECT命中20%即时揭示意图",
        detail = "跟拍阶段每次PERFECT命中独立20%概率立即揭示敌方意图。4连PERFECT约59%概率触发。",
        icon = "image/铃鼓.jpg",
        params = { revealChance = { label = "揭示概率", value = 0.20, min = 0, max = 1, step = 0.01, pct = true } },
    },
    {
        id = "recorder",
        name = "竖笛",
        tier = "common",
        description = "击败对手金币+10%, 胜利25%概率+15金币",
        detail = "击败对手获得的金币(仅对手基础奖励部分)增加10%。另外战斗胜利时有25%概率额外获得15金币。",
        icon = "image/长笛.jpg",
        params = { goldBonusPct = { label = "金币加成%", value = 0.10, min = 0, max = 0.5, step = 0.05, pct = true }, goldChance = { label = "金币概率", value = 0.25, min = 0, max = 1, step = 0.05, pct = true }, goldAmount = { label = "金币量", value = 15, min = 0, max = 50 } },
    },
    {
        id = "tuned_bass",
        name = "电贝斯",
        tier = "common",
        description = "蓄力>=2时攻击伤害+5",
        detail = "当你的蓄力层数>=2时，奏和鸣的伤害额外+5。条件简单的稳定加成。",
        icon = "image/电贝斯.jpg",
        params = { chargeReq = { label = "需蓄力层", value = 2, min = 1, max = 5 }, bonusDmg = { label = "伤害+", value = 5, min = 0, max = 30 } },
    },
    {
        id = "guitar_pick",
        name = "拨片",
        tier = "common",
        description = "奏命中后下次奏+4",
        detail = "奏命中后获得标记，下一次奏伤害+4并消耗标记。连续奏的小加成，与跳音配合极佳。",
        icon = "image/拨片.jpg",
        params = { bonusDmg = { label = "下次奏+", value = 4, min = 0, max = 15 } },
    },

    -- ========== 调校级 (7) ==========
    {
        id = "harmonica",
        name = "口琴",
        tier = "tuned",
        description = "3/3 PERFECT后蓄力效率翻倍(+2)",
        detail = "跟拍阶段3拍全部PERFECT命中后，下回合蓄力效率翻倍: 选音时获得+2蓄力而非+1。",
        icon = "image/口琴.jpg",
        params = { bonusCharge = { label = "额外蓄力", value = 1, min = 0, max = 5 } },
    },
    {
        id = "metronome",
        name = "节拍器",
        tier = "tuned",
        description = "判定窗口+30%, PERFECT回1HP",
        detail = "跟拍判定窗口扩大30%，更容易命中。每次PERFECT判定回复1HP，稳定跟拍即可持续回血。",
        icon = "image/节拍器.jpg",
        params = {
            windowBonus = { label = "窗口扩大%", value = 0.30, min = 0, max = 1, step = 0.05, pct = true },
            healPerPerfect = { label = "PERFECT回血", value = 1, min = 0, max = 5 },
        },
    },
    {
        id = "effects_pedal",
        name = "效果器踏板",
        tier = "tuned",
        description = "鸣命中50%禁用敌方攻击1回合",
        detail = "使用鸣命中敌方时，50%概率使敌方下回合无法使用攻击(奏和鸣)。强制敌方陷入被动。",
        icon = "image/效果器踏板.jpg",
        params = { disableChance = { label = "禁攻概率", value = 0.5, min = 0, max = 1, step = 0.05, pct = true } },
    },
    {
        id = "synth_keyboard",
        name = "合成器键盘",
        tier = "tuned",
        description = "互蓄时44%概率偷取敌方1层蓄力",
        detail = "当双方同时选择音(蓄力)时，44%概率偷取敌方1层蓄力: 你+2蓄力、敌方不获得蓄力。",
        icon = "image/合成器键盘.jpg",
        params = { stealChance = { label = "偷取概率", value = 0.44, min = 0, max = 1, step = 0.01, pct = true } },
    },
    {
        id = "snare_drum",
        name = "军鼓",
        tier = "tuned",
        description = "命中蓄力中敌方后追击+10",
        detail = "当敌方正在蓄力(音)而你攻击(奏或鸣)命中时，下回合攻击额外+10伤害。惩罚敌方贪蓄。",
        icon = "image/军鼓.jpg",
        params = { bonusDmg = { label = "追击伤害", value = 10, min = 0, max = 50 } },
    },
    {
        id = "cello",
        name = "大提琴",
        tier = "tuned",
        description = "获取时节奏感(HP)上限+33",
        detail = "获取时节奏感(HP)上限永久+33，并立即回复33节奏感(HP)。纯生存类乐器，无代价的安全选择。",
        icon = "image/大提琴.jpg",
        params = { maxHpGain = { label = "HP上限+", value = 33, min = 0, max = 80 } },
    },
    {
        id = "electronic_drums",
        name = "电子鼓机",
        tier = "tuned",
        description = "miss时50%自动修正为hit",
        detail = "跟拍阶段miss时，50%概率自动修正为hit(但不是PERFECT)。半自动辅助跟拍。",
        icon = "image/电子鼓机.jpg",
        params = { correctChance = { label = "修正概率", value = 0.5, min = 0, max = 1, step = 0.05, pct = true } },
    },

    -- ========== 定制级 (5) ==========
    {
        id = "custom_guitar",
        name = "定制电吉他",
        tier = "custom",
        description = "HP降低+1层电音标记, 每层+12",
        detail = "任何HP降低后获得1层电音标记(可叠加)，攻击时消耗全部层数，每层+12伤害。多次受伤叠加更强。",
        icon = "image/进阶电吉他.jpg",
        params = { scarDmg = { label = "电音标记每层伤害", value = 12, min = 0, max = 30 } },
    },
    {
        id = "custom_drums",
        name = "定制架子鼓",
        tier = "custom",
        description = "COMBO每达到20→永久+1基本功攻击",
        detail = "PERFECT连击(COMBO)累计每达到20次时，永久获得基本功攻击+1(与录音房练习叠加,跨战斗保持)。触发后COMBO重新计数，可反复触发。",
        icon = "image/定制架子鼓.jpg",
        params = { comboRequired = { label = "需COMBO数", value = 20, min = 5, max = 50 }, bonusDmg = { label = "永久基本功攻击+", value = 1, min = 0, max = 5 } },
    },
    {
        id = "custom_mic",
        name = "定制话筒",
        tier = "custom",
        description = "防御成功反弹8伤害+偷1蓄力",
        detail = "使用静(防御)成功挡住敌方攻击时，反弹8点伤害并偷取敌方1层蓄力。攻守兼备的强力乐器。",
        icon = "image/定制话筒.jpg",
        params = { counterDmg = { label = "反弹伤害", value = 8, min = 0, max = 50 }, stealCharge = { label = "偷蓄力", value = 1, min = 0, max = 3 } },
    },
    {
        id = "accordion",
        name = "手风琴",
        tier = "custom",
        description = "3回合不受伤→回复28节奏感(HP)+自动护盾+6",
        detail = "和声层机制: 每回合未受到伤害则和声层+1。和声层达到3时自动触发: 回复28节奏感(HP)、自动获得护盾+6(无需使用静)，然后重置计数。",
        icon = "image/手风琴.jpg",
        params = { layersRequired = { label = "需和声层", value = 3, min = 1, max = 5 }, heal = { label = "回复HP", value = 28, min = 0, max = 70 }, shieldBonus = { label = "护盾+", value = 6, min = 0, max = 35 } },
    },
    {
        id = "french_horn",
        name = "圆号",
        tier = "custom",
        description = "蓄力上限+2, 但静护盾-4",
        detail = "获取时蓄力上限+2(3→5)，但静(防御)护盾永久-4。与增幅(技艺)效果叠加可达蓄力上限6。",
        icon = "image/圆号.jpg",
        params = { chargeCapBonus = { label = "蓄力上限+", value = 2, min = 0, max = 3 }, shieldPenalty = { label = "护盾惩罚", value = 4, min = 0, max = 25 } },
    },
    {
        id = "pipe_organ",
        name = "管风琴",
        tier = "custom",
        description = "节奏感(HP)上限+50, 判定窗口-15%",
        detail = "获取时节奏感(HP)上限+50并立即回复50节奏感(HP)，但跟拍判定窗口永久缩小15%。大量节奏感(HP)换操作难度。",
        icon = "image/管风琴.jpg",
        params = { maxHpGain = { label = "HP上限+", value = 50, min = 0, max = 120 }, windowPenalty = { label = "窗口缩小%", value = 0.15, min = 0, max = 0.5, step = 0.05, pct = true } },
    },
    {
        id = "mute_device",
        name = "断音器",
        tier = "custom",
        description = "攻击敌方蓄力时打断(不扣蓄力)",
        detail = "攻击命中正在蓄力的敌方时，打断其蓄力行动(敌方本回合不获得蓄力)，但不扣除其已有蓄力层数。战术压制利器。",
        icon = "image/断音器.jpg",
    },

    -- ========== 典藏级 (4) ==========
    {
        id = "legendary_flying_v",
        name = "传奇飞V",
        tier = "legendary",
        description = "鸣只需1蓄力",
        detail = "鸣的蓄力消耗从全部降为1层，但蓄力层数带来的伤害加成不变。快速连发鸣的爆发流核心。",
        icon = "image/传奇飞V.jpg",
        params = { bigAttackCost = { label = "鸣蓄力消耗", value = 1, min = 1, max = 5 }, bigAttackBonus = { label = "鸣蓄力加伤", value = 2, min = 0, max = 10 } },
    },
    {
        id = "double_neck",
        name = "双颈吉他",
        tier = "legendary",
        description = "蓄力未满时双倍行动(全额), 敌方伤害x1.5",
        detail = "选择行动时若蓄力未满(检测抉择前一刻)，该行动效果翻倍: 伤害x2、护盾x2、蓄力增益x2，消耗不翻倍。代价: 战斗中敌方所有伤害x1.5。",
        icon = "image/双颈吉他.jpg",
        params = { multiplier = { label = "效果倍率", value = 2, min = 1, max = 5, step = 0.5 }, enemyDmgMultiplier = { label = "敌方伤害倍率", value = 1.5, min = 1, max = 3, step = 0.1 } },
    },
    {
        id = "baton",
        name = "指挥棒",
        tier = "legendary",
        description = "意图持续可见, 判定窗口-20%",
        detail = "敌方意图不再隐藏，每回合都能看见。代价: 跟拍判定窗口缩小20%，跟拍更难。信息换难度。",
        icon = "image/指挥棒.jpg",
        params = { windowPenalty = { label = "窗口缩小%", value = 0.20, min = 0, max = 0.5, step = 0.05, pct = true } },
    },
    {
        id = "piano",
        name = "钢琴",
        tier = "legendary",
        description = "双行动交替节奏机制",
        detail = "彻底改变战斗节奏: 行动阶段变为交替节奏+选择。节拍1→选行动1→节拍3→选行动2，两个行动同时结算。操作强度翻倍!",
        icon = "image/钢琴.jpg",
    },
}

-- 建立 ID 索引
InstrumentData._byId = {}
for _, inst in ipairs(InstrumentData.ALL) do
    InstrumentData._byId[inst.id] = inst
end

--- 根据 ID 获取乐器定义（含 Debug 覆盖）
---@param id string
---@return table|nil
function InstrumentData.Get(id)
    local original = InstrumentData._byId[id]
    if not original then return nil end
    local DataOverride = require("core.DataOverride")
    return DataOverride.Apply("instruments", id, original)
end

--- 获取乐器原始数据（不含覆盖，DebugPanel 用）
---@param id string
---@return table|nil
function InstrumentData.GetRaw(id)
    return InstrumentData._byId[id]
end

--- 获取指定等级的所有乐器
---@param tier string
---@return table[]
function InstrumentData.GetByTier(tier)
    local result = {}
    for _, inst in ipairs(InstrumentData.ALL) do
        local merged = InstrumentData.Get(inst.id) or inst
        if merged.tier == tier then
            table.insert(result, merged)
        end
    end
    return result
end

return InstrumentData

