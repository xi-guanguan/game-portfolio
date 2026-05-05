# 版本历史

> 最新版本在最上面。每次 POST-2 时追加到表头。
> 版本号按里程碑分组，每个 feat 批次升一个小版本，修复用 patch。

| 版本 | 日期 | 变更摘要 |
|------|------|---------|
| v1.17.1 | 2026-04-24 | 修复签到面板皮肤缩略图不显示：根因为nvgCreateImage在渲染帧内懒加载失败(DWP/时序)，改为Checkin.Init(vg)中预加载所有皮肤图片(Start阶段与其他图片同步加载)；清理DrawRewardCell中的debug print |
| v1.17.0 | 2026-04-24 | 皮肤解锁红点提示(CloudSkin.showRedDot：Unlock时changed=true置红点，DrawButton末尾3层NanoVG红点——外发光+实体+白高光同checkin样式，HandleClick打开面板清除)；排行榜版本重置(总榜key high_score→high_score_v2、sig同步更名，leaderboard.lua+RankTracker.lua双文件同步，daily_score/merit_total不变——新难度版本独立排名) |
| v1.16.0 | 2026-04-24 | 签到面板皮肤缩略图修复(DrawRewardCell改用当前渲染上下文v调用LoadSkinImages，去除模块级_vg依赖)；场景切换古风报幕(SCENE_BANNER_NAMES 4场景——三十三天/南天门/凌霄宝殿/大雷音寺，curHeight触发，3s显示，金色艺术字+脉冲发光+两侧渐变金线，无背景条，0.6s滑入+0.8s淡出) |
| v1.15.2 | 2026-04-24 | 皮肤解锁文案故事化(HEIGHT_UNLOCK_NAMES映射表：7w→到达南天门/25w→到达凌霄宝殿/85w→到达西天灵山，fallback保留旧格式)；修复高度解锁BUG(CheckHeightUnlocks从devTeleported/hiChanged块中提出，用math.max(hiHeight,maxHeight)取峰值，成就≠排行榜分离)；签到面板增加QQ群引导区(PANEL_H 420→460，底部装饰线+文案+群号763689941，样式同投票箱) |
| v1.15.1 | 2026-04-24 | DEV面板新增"签到清除"按钮(品红色，第10个按钮，面板200x414→200x451共11按钮)；修复DevReset红点BUG(重置后startDay=0→CanSignToday()=true但showRedDot被设为false)；修复DevSignDays红点BUG(缺少CanSignToday()检查)；双存档审查通过(checkin双写OK/cloudSkin双写OK/dashCharge云端only反作弊设计) |
| v1.15.0 | 2026-04-24 | 皮肤面板6项修复：(1)换装面板缩略图水平+垂直居中(patX/patY居中公式修正)；(2)未解锁皮肤改黑色剪影(alpha=0.10)+解锁条件文字改亮金色(255,210,100)不被暗遮罩遮挡；(3)修复首次签到BUG(CanSignToday startDay<=0特判，否则GetWindowDayIndex=0→永远false)；(4)签到面板皮肤奖励格显示36x36云朵缩略图(通过CloudSkin._imgCache)；(5)DEV面板新增"清除皮肤"(红橙色)+"\u7b7e\u5230+1"(青色)两按钮，面板200x340→200x414共10按钮；(6)签到红点修复——TryAutoSign/关闭面板均检查HasClaimable()+CanSignToday() |
| v1.14.6 | 2026-04-24 | 皮肤云缩放等效尺寸：256px皮肤云图与192px默认云尺寸不匹配，三处渲染(游戏内/按钮图标/面板缩略图)的patW/patH统一乘以256/192(≈1.333)，让皮肤云内容以与默认云相同的视觉比例显示 |
| v1.14.5 | 2026-04-24 | 修复云朵皮肤显示比例：默认白云192×129(扁长) vs 皮肤云256×256(正方形)，渲染尺寸不匹配导致——(1)游戏内皮肤云被上下压扁(108×48拉伸1:1图)，改用cover-fit(nvgImagePattern 1:1比例+垂直居中裁剪)；(2)左下角按钮默认云被水平挤压(36×36拉伸1.49:1图)，改为patW=btnInner×AR居中；(3)面板缩略图皮肤云同步cover-fit。G.cloudSkinSquare标志控制渲染路径 |
| v1.14.4-fix1 | 2026-04-24 | 修复复活冲刺白龙马刷屏BUG：STATE_FALLING重置nextHH=900，复活回高处后每帧满足height>=nextHH生成白龙马；修复方式=复活回PLAYING时按当前高度重算nextHH跳到位 |
| v1.14.4 | 2026-04-24 | PC端冲刺改空格键触发：HandleMouseDown去掉双击CheckDoubleTap(避免触控板误触)，HandleKeyDown空格PLAYING状态触发Dash.TriggerDash；dash.lua提示文案按G.isTouchDevice区分——PC"空格键冲刺"/手机"双击屏幕冲刺" |
| v1.14.3 | 2026-04-24 | DEV面板新增"皮肤全解/锁定"切换按钮：蓝色(全解)→调用CloudSkin.DevUnlockAll()，橙色(锁定)→调用CloudSkin.DevReset()；面板高度200x300→200x340，按钮总数7→8；game_ui.lua渲染+main.lua点击处理双端同步 |
| v1.14.2 | 2026-04-24 | 云皮肤素材最终选定：青云/火烧云正常版换为用户选定的早批版本(161346/161349)，全部6款皮肤12张素材实装完成 |
| v1.14.1 | 2026-04-24 | 重绘4款云皮肤素材(青云/火烧云/莲云/彩云)：去除卡通脸改为中国传统卷云纹画风，正常版+碎裂版共8张256x256透明PNG；紫云和天门云保留原风格不变 |
| v1.14.0 | 2026-04-23 | UI布局改造：换装按钮移左下角圆形(48px，显示当前云皮肤图标nvgImagePattern)；签到按钮移风向标位置(BTN_X=10,BTN_Y=62，仅READY可见)；DEV按钮替代长按设置(右下角36px圆，仅DEV_MODE+READY可见，点击在HandleMouseDown/HandleTouchBegin处理)；删除HandleUpdate长按检测代码；Checkin/CloudSkin点击链限READY状态 |
| v1.13.2 | 2026-04-23 | 修复皮肤图片资源路径：AI生图文件名带时间戳后缀(如skin_cloud_purple_20260423140229.png)，代码引用简洁路径(skin_cloud_purple.png)，将12张最新版图片cp为代码期望的文件名 |
| v1.13.1 | 2026-04-23 | 修复两个运行时崩溃：(1) gameOffsetY nil——HandleUpdate长按检测引用了不存在的gameOffsetY变量，去掉Y偏移(游戏无纵向偏移)；(2) 签到按钮与投票按钮位置重叠(BTN_X均为126)——签到改为第4位BTN_X=184，间距58px(Settings=10,Leaderboard=68,Vote=126,Checkin=184)；(3) 上一版修复：cjson require删除(引擎全局注入) |
| v1.13.0 | 2026-04-23 | 签到+皮肤+安全三合一：7日累计签到系统(checkin.lua，每日+0.5冲刺，第7天送青云皮肤，双写持久化clientCloud+File)；云朵皮肤系统(cloud_skin.lua，7款皮肤id0-6，READY页换肤按钮，ApplyToImgTable替换渲染句柄)；12张AI生图素材(6色×正常+碎裂)；开发者面板安全改造(旧:左下角5连点→新:长按设置按钮3秒+UID门控Dash.DEV_MODE，HandleUpdate自闭环检测，键盘快捷键KEY_1~0同步门控)；main.lua 11模块+2变量改全局突破200 local上限 |
| v1.12.5 | 2026-04-23 | 修复风力双端无效：ApplyWind同步推touchTargetX+pcTargetX；PC端改为按住鼠标控制（hold-to-control），松开后pcLastMouseX重置，玩家可移回鼠标再按住继续操控，解决鼠标到屏幕边缘无法对抗风力问题 |
| v1.12.4 | 2026-04-22 | 手机开发者面板（READY左下角连点5次触发，DEV传送面板含S2/S3/S4/S5/风前5个传送+关闭，紫金配色NanoVG渲染）；风力加倍FORCE_MAX 80→160（PC鼠标锁定体感弱，手机端体感更强）；双端兼容（HandleMouseDown+HandleTouchBegin均注入拦截+触发） |
| v1.12.3 | 2026-04-22 | "风起"横幅提示（250万分首次触发，紫金配色NanoVG滑入横幅3s，windBannerTimer/Triggered）；开发者KEY_6传送≈240万分（height=225000，替换原S1→S2中点预览） |
| v1.12.2 | 2026-04-22 | 迷云独立运动（MIN_DIST 80→180px，移除每帧软排斥）；漏云惩罚排除迷云（`not isMirage`）；佛光迷幻特效阈值后移（10万~200万→3100万~3300万，6阶段压缩200万快速爬升）；清理GetBuddhaLightMod死代码 |
| v1.12.1 | 2026-04-21 | 热修复3项：经幡风向标淡入改250万分（与风同步，修正设计文档原2000万为误）；迷云消散改linkedCloud.hit（计数法导致迷云秒消不可见）；传送模式风冷启动修复（teleport立即初始化对应强度） |
| v1.12.0 | 2026-04-21 | 难度再平衡v2.2实施：7参数封顶延后+MAX×1.2，逆风系统（250万起，WIND全局表，随机游走等推+软边界，经幡风向标），六耳迷云（2000万起，MIRAGE全局表，镜像生成+80px间距+软排斥，碰撞穿透+碎裂，mirrorFlip渲染），sinkDuration自定义时长支持 |
| v1.11.0 | 2026-04-20 | 模块化重构：main.lua 3227→2604行（-19%），提取4个渲染模块（bg_renderer/loading_screen_renderer/game_ui/game_renderer），G表单向同步架构，释放local-limit压力 |
| v1.10.2 | 2026-04-20 | 开发者传送系统：标题界面按2-5直达S2-S5高度开局（StartGame合并teleport逻辑），devTeleported全局标记+双路排行榜guard，分数估算三段式云距模型（P1:117px/P2:137px/P3:157px→n²+9n），解决Lua 200 local-limit |
| v1.10.1 | 2026-04-20 | S2拆为4层视差（far palace v3/mid1 cloud v3/mid2 cloud v2/near qi v3），S2 far+near重生成v3修正棋盘格和过密问题 |
| v1.10.0 | 2026-04-20 | S2-S5视差层素材v2（12张居中透明边重生成），聚散转场效果（scatter/gather交替位移+错开时序），aMax全面降低(120-150) |
| v1.9.0 | 2026-04-19 | 5场景背景切换系统：SCENE_DATA+sceneImg，alpha混合过渡，开发者快捷键1-9+0，5套天空+视差素材 |
| v1.8.0 | 2026-04-18 | 迁移到 @Huiyu-Skill_memory-system，部署 memory-index/persona/versions |
| v1.7.0 | 2026-04-17 | ADS_ENABLED开关——官方活动无广告版（隐藏投票/功德榜/广告按钮） |
| v1.6.3 | 2026-04-15 | AdGuard宽限期0.5s→3s；防重复发奖（SDK回调+救活路径） |
| v1.6.2 | 2026-04-15 | 冲刺看广告成功后+1功德 |
| v1.6.1 | 2026-04-15 | 广告监测BUG×2：周循环6-bit防溢出 + 生涯tab改adm_total防漏人 |
| v1.6.0 | 2026-04-15 | GM广告监测云端化（clientCloud iscores虚拟服务端） |
| v1.5.4 | 2026-04-14 | 红点文件读写改用File()构造函数，修复刷新后丢失 |
| v1.5.3 | 2026-04-14 | 投票面板精修×3：x2提示+免费投票标注+loading超时保护+卡片高度 |
| v1.5.2 | 2026-04-14 | 超高屏(9:20+)地面自适应——根据屏幕高宽比动态调整groundY |
| v1.5.1 | 2026-04-14 | 云存档防护加固：设置/充能加载保护+排行榜提交重试 |
| v1.5.0 | 2026-04-14 | 广告崩溃恢复（先写后播）+ AdGuard强制结束补发 + 5s防刷校验 |
| v1.4.3 | 2026-04-13 | GM面板UID白名单制；投票去水印；免广告投票+兑换码 |
| v1.4.2 | 2026-04-13 | 广告穿透防护（同帧双触发）；GM关闭特权走真实广告流程 |
| v1.4.1 | 2026-04-13 | gm_ad_stats↔dash循环依赖修复（启动崩溃） |
| v1.4.0 | 2026-04-13 | GM广告统计面板 + 设置入口 + 各广告调用点埋点；GM三态开关 |
| v1.3.3 | 2026-04-13 | 排行榜：前10全显示；弹窗UpdatePopup移到全局Update；面板增高 |
| v1.3.2 | 2026-04-13 | 冲刺按钮：TV图标+中国风确认弹窗；双击触发；禁用态灰化 |
| v1.3.1 | 2026-04-13 | 充能逻辑修正：combo≥20变红；踩马+1；跨局重置；冲刺音效 |
| v1.3.0 | 2026-04-13 | 局内冲刺充能环UI + 踩云脉冲反馈；冲刺VFX全面升级（法阵/八角罩/残影） |
| v1.2.3 | 2026-04-13 | 冲刺后云朵修复：着陆区补生云+禁止误清理；里程碑显示格式优化 |
| v1.2.2 | 2026-04-13 | nvgTextBounds修正；排名徽章改里程碑驱动；每日榜独立提交 |
| v1.2.1 | 2026-04-13 | ad-reward-guard skill + 广告最佳实践文档；AdGuard三层防护 |
| v1.2.0 | 2026-04-13 | 双轨冲刺充能系统（广告充能持久化 + 局内能量积攒）；冲刺音效组 |
| v1.1.3 | 2026-04-13 | string.format浮点崩溃修复；UI图片引用修复；Twemoji跨线程修复 |
| v1.1.2 | 2026-04-13 | 实时排名追踪系统（RankTracker）；多Tab排行榜（总榜/每日/功德榜） |
| v1.1.1 | 2026-04-13 | 开局加载屏+金色进度条（DWP）；字体DWP热替换；InitGame覆盖修复 |
| v1.1.0 | 2026-04-13 | 金刚冲刺(Vajra Dash) — dash.lua模块 + main.lua全量集成 |
| v1.0.1 | 2026-04-13 | 数据签名校验 + XOR内存混淆反作弊 |
| v1.0.0 | 2026-04-13 | 项目初始化：完整游戏循环（标题/游戏/死亡/结算），中国风NanoVG UI，功德值系统，反作弊框架 |
