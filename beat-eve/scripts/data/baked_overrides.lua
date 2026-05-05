-- ============================================================================
-- Baked Overrides - 项目级数据覆盖（随项目分享）
-- 由 DebugPanel「同步到项目」功能生成，勿手动编辑
-- ============================================================================
return {
    audioSfx = {
        DEFEND_BLOCK    = { gain = 0.67 },
        CHARGE_BREAK    = { gain = 0.51 },
        CHARGE_UP       = { gain = 1.38 },
        LEGENDARY_SHINE = { gain = 0.75 },
        SKILL_ACQUIRE   = { gain = 0.80 },
        SCREEN_WHOOSH   = { gain = 0.80 },
        SCENE_CONFIRM   = { gain = 0.75 },
        UI_CLICK        = { gain = 0.92 },
        UI_HOVER        = { gain = 0.99 },
        COMBO_COMPLETE  = { gain = 0.58 },
        DAMAGE_TAKEN    = { gain = 1.87 },
        MISS            = { gain = 1.39 },
        ATTACK_SMALL    = { gain = 0.76 },
        VICTORY         = { gain = 0.41 },
        ROUND_START     = { gain = 0.28 },
        ENEMY_INTENT    = { gain = 1.59 },
        DEFEAT          = { gain = 1.49 },
        NODE_UNLOCK     = { gain = 0.84 },
        ATTACK_BIG      = { gain = 0.31 },
    },
    uiLayout = {
        map_bg = { opacity = 1.0 },
        shop_player_portrait = { left = 0, opacity = 1.0 },
        shop_bg = { opacity = 0.60 },
        shop_boss_portrait = { right = -7, opacity = 1.0 },
        title_menu = { translateX = -26, translateY = -18, scale = 1.52 },
        title_logo = { translateY = 17 },
        battle_rhythm_btn = {},
        battle_enemy_loadout = { translateX = 28, translateY = 0 },
        battle_intent = { translateX = -7 },
        battle_skill_zone = {},
        event_portrait = { opacity = 0.90 },
        event_bg = { opacity = 0.82 },
    },
    fontStyle = {
        -- Battle 战斗
        ["battle.judgment"]     = { fontSize = 26, fontFamily = "impact" },
        ["battle.damage"]       = { fontSize = 25, fontFamily = "impact" },
        ["battle.announce"]     = { fontSize = 15, fontFamily = "heiti" },
        ["battle.rhythm_combo"] = { fontSize = 29, fontFamily = "fun" },
        ["battle.round"]        = { fontFamily = "fangsong" },
        ["battle.hp"]           = { fontFamily = "impact" },
        ["battle.player_name"]  = { fontFamily = "wenkai" },
        ["battle.enemy_name"]   = { fontFamily = "wenkai" },
        ["battle.intent"]       = { fontSize = 11, fontFamily = "heiti" },
        ["battle.skill_desc"]   = { fontFamily = "heiti" },
        ["battle.skill_val"]    = { fontFamily = "sans" },
        -- Battle Pause 暂停
        ["bpause.btn_pri"]      = { fontFamily = "sans" },
        -- Title 标题
        ["title.btn_text"]      = { fontSize = 19, fontFamily = "display" },
        ["title.note_decor"]    = { fontSize = 35, fontFamily = "display" },
        -- Map 地图
        ["map.timer"]           = { fontSize = 17, fontFamily = "impact" },
        ["map.legend_title"]    = { fontFamily = "display" },
        ["map.legend_icon"]     = { fontFamily = "sans" },
        ["map.legend_label"]    = { fontSize = 13, fontFamily = "sans" },
        -- SkillCard 卡片（联动组 — fontFamily 统一，fontSize 按卡片宽度等比）
        ["sc.name"]             = { fontFamily = "impact" },
        ["codex.card_name"]     = { fontFamily = "impact" },
        ["tune.skill_name"]     = { fontFamily = "impact" },
        -- Shop 商店
        ["shop.item_name"]      = { fontFamily = "impact" },
        ["shop.item_desc"]      = { fontFamily = "sans" },
        ["shop.price"]          = { fontFamily = "wenkai" },
        ["shop.flavor"]         = { fontFamily = "wenkai" },
        -- Reward 奖励
        ["reward.victory_title"] = { fontFamily = "fun" },
        ["reward.subtitle"]      = { fontFamily = "fangsong" },
        ["reward.gold"]          = { fontFamily = "fun" },
        ["reward.heal"]          = { fontFamily = "fun" },
        ["reward.inst_title"]    = { fontFamily = "fun" },
        ["reward.inst_name"]     = { fontFamily = "heiti" },
        ["reward.inst_desc"]     = { fontFamily = "sans" },
        ["reward.discard_btn"]   = { fontFamily = "impact" },
        ["reward.pick_title"]    = { fontFamily = "impact" },
        ["reward.skill_name"]    = { fontFamily = "serif" },
        ["reward.skill_desc"]    = { fontFamily = "heiti" },
        ["reward.skip_btn"]      = { fontFamily = "sans" },
        ["reward.card_name"]     = { fontFamily = "impact" },
        ["reward.card_tier"]     = { fontFamily = "heiti" },
        ["reward.card_desc"]     = { fontFamily = "sans" },
        -- Event 事件
        ["event.title"]          = { fontFamily = "display" },
        ["event.desc"]           = { fontSize = 17, fontFamily = "sans" },
        ["event.result_title"]   = { fontFamily = "fangsong" },
        ["event.result_desc"]    = { fontFamily = "fun" },
        -- Rest 休息
        ["rest.title"]           = { fontSize = 27, fontFamily = "impact" },
        ["rest.btn_label"]       = { fontSize = 18, fontFamily = "fun" },
        ["rest.btn_desc"]        = { fontSize = 12, fontFamily = "sans" },
        -- Tutorial 教程
        ["tutorial.name"]        = { fontFamily = "sans" },
        ["tutorial.text"]        = { fontFamily = "wenkai" },
        ["tutorial.choice"]      = { fontFamily = "fun" },
    },
}

