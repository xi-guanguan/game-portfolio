return {
    -- 投票轮次 ID（修改此值会清零旧投票数据，开启新一轮投票）
    round_id = "round_002",

    -- 说明文字（4行）
    line1 = "三藏的未来，由你看广告决定",
    line2 = "每一次观看，都是对独立开发者的支持",
    line3 = "每天投一票即可查看实时票数，最多10票",
    line4 = "大家的热情与对新游戏的期待我已看到，\n一拳唐三藏正在开发中……以下是新投票:",

    -- 每人每天最大投票次数
    max_daily_votes = 10,

    -- QQ 群号（底部引导区）
    qq_group = "763689941",

    -- 方案 A
    option_a = {
        title = "天庭来袭",
        desc  = "增加天庭干扰项\n解锁地图道具系统",
        image = "image/vote_option_a_round2_20260413141303.png",
        color = { 200, 140, 50 },
    },

    -- 方案 B
    option_b = {
        title = "场景变化",
        desc  = "从九重天到南天门\n到凌霄宝殿的风景变幻",
        image = "image/vote_option_b_round2_20260413141257.png",
        color = { 100, 80, 160 },
    },

    -- 更新公告（面板底部展示）
    announcement = {
        title = "v1.2 更新速报",
        items = {
            "新增冲刺技能 + 充能系统",
            "新增功德榜，感谢每位支持者",
            "优化排行榜显示与云端同步",
            "投票广告额外赠送冲刺充能x2",
            "今日看满10次广告可免广告投票",
        },
    },

    -- 兑换码入口
    redeem_enabled = true,
    redeem_label   = "兑换码",
}
