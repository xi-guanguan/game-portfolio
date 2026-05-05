# 版本历史

> 最新在最上面。由灰语记忆系统 v3.9.1 自动维护。

| 版本 | 日期 | 类型 | 摘要 |
|------|------|------|------|
| v3.5.32 | 2026-05-01 | docs | 蒸馏#111 长宁-瓦片地图编辑器(L1, 07类)；删除源文件文档传输.txt |
| v3.5.31 | 2026-05-01 | docs | 撰写TapTap创作资源申请帖（计划三600K/28天），整合72游戏市场分析数据+44项路线图任务+其他游戏项目（唐三藏踩云之上/一拳唐三藏） |
| v3.5.30 | 2026-04-30 | fix | BUG-74终修：SubscribeToEvent("Update")覆盖main.lua HandleUpdate导致选卡后全局卡死→改为main.lua驱动SkillTermFloater.Update() |
| v3.5.29 | 2026-04-29 | chore | 烘焙title_menu最新UIEditOverlay调整(translateX=-26,translateY=-18,scale=1.52)到baked_overrides |
| v3.5.28 | 2026-04-29 | chore | 首次烘焙title_menu/title_logo到baked_overrides |
| v3.5.27 | 2026-04-29 | fix | DataOverride超时兜底：LoadingScreen等待IsLoaded()最多5s，超时放行防卡死（BUG-77补丁，应对BUG-72c回调不可靠） |
| v3.5.26 | 2026-04-29 | fix | DataOverride加载时序修复：LoadingScreen切换条件增加DataOverride.IsLoaded()检查，防止clientScore云端数据未就绪时菜单/logo位置偏移(BUG-77) |
| v3.5.25 | 2026-04-29 | fix | 三项BUG修复：logo translateY恢复云端覆盖读取+ScreenManager快切修复(DoSwitch设currentName_)+菜单transformOrigin修正("left bottom"→"bottom-left"解决竖屏底部截断) |
| v3.5.24 | 2026-04-29 | feat | TitleScreen菜单改版：去虚线+heiti字体+8向描边+提透明度+去退出+logo位置重置+弃赛图标换icon_close_lg染红+入场动画stage清理 |
| v3.5.23 | 2026-04-28 | fix | TitleScreen呼吸边框斜边平移修正：w缩50px保持角度(修复v3.5.22 skew角度错误) |
| v3.5.22 | 2026-04-28 | fix | TitleScreen呼吸边框斜边左移50px(BREATH_SKEW_EXTRA)+左直角边常亮底线(1.2px) — ⚠️ 角度错误 |
| v3.5.21 | 2026-04-28 | feat | TitleScreen梯形呼吸虚线边框(30%若隐若现)+弃赛图标左移(marginLeft=8) |
| v3.5.20 | 2026-04-28 | feat | DataOverride添加UILayout自动备份：保存/加载时输出[UIL_BACKUP_START/END]到控制台日志 |
| v3.5.19 | 2026-04-28 | feat | TitleScreen倒直角梯形菜单+等比缩放重新实现：TitleMenuItems直角梯形渲染+tierSize线性插值+overflow=hidden |
| v3.5.18 | 2026-04-28 | fix | TitleScreen菜单项初始全亮修复：入场动画不再设paraBg visible，hover高亮仅由鼠标事件控制 |
| v3.5.17 | 2026-04-28 | fix | TitleScreen菜单回退到v3.5.14版本（移除倒梯形+tierSize等比缩放） |
| v3.5.16 | 2026-04-28 | fix | TitleScreen layout overflow修复：菜单项overflow=hidden防溢出+logo maxWidth=100%窄屏适配 |
| v3.5.15 | 2026-04-27 | feat | TitleScreen倒梯形菜单：7项等比缩放(w320→260/h58→46/fs17→14)+直角梯形hover+线性渐变+左边缘高光 |
| v3.5.14 | 2026-04-27 | fix | BUG-74深修：suppress改时间戳(不依赖onUpdate)+SubscribeToEvent懒注册+pcall防崩 |
| v3.5.13 | 2026-04-26 | fix | BUG-74图鉴滚动+商城延迟：onUpdate鼠标位置检测补偿滚动离开、HideDelayed(0.6)商城购买等动画 |
| v3.5.12 | 2026-04-26 | fix | BUG-74全场景收口：图鉴(关闭+点卡)、商店(点卡+购买)均主动SkillTermFloater.Hide() |
| v3.5.11 | 2026-04-26 | fix | BUG-74最终修复：RewardScreen选卡回调主动SkillTermFloater.Hide()+清理诊断日志 |
| v3.5.10 | 2026-04-26 | fix | GM工具栏子按钮fadeIn修复：入场动画Stage7+跳过动画两处同步fadeIn子按钮 |
| v3.5.9 | 2026-04-26 | fix | 弃赛确认弹窗改DM材质风格(与覆盖存档一致)+GM.IsGM加debug日志 |
| v3.5.8 | 2026-04-26 | fix | TitleScreen修复：翻译键(settings/quit)+弃赛图标统一风格+弃赛确认弹窗 |
| v3.5.7 | 2026-04-26 | refactor | TitleScreen三栏菜单重构：DMPanel/FSC移除，TitleMenuItems工厂+平行四边形hover，1419→1129行 |
| v3.5.6 | 2026-04-26 | fix | BUG-74修复：SkillTermFloater选卡后浮窗残留，增加isWidgetTreeVisible祖先链存活检测 |
| v3.5.5 | 2026-04-25 | chore | 归档旧主记忆文档+四份活跃文档关联+skill-config/CLAUDE.md路径统一 |
| v3.5.4 | 2026-04-24 | feat | 记忆系统补完：变更映射写入规则+19skill钩子表+废弃memory-docs/context-saver |
| v3.5.3 | 2026-04-24 | feat | 部署灰语记忆系统 v3.9.1；路线图 v6.1 追加 B7/B8/B9/I5 |
| v3.5.2 | 2026-04-23 | fix | B2渐强修复/B3连锁修复/B6战斗日志路由修复 |
| v3.5.1 | 2026-04-22 | feat | SkillDetailModal v2.1, FontSize联动 |
| v3.5.0 | 2026-04-21 | feat | TwelveToneDisk, SkillCardWidget统一, 迭代#052-#056 |
