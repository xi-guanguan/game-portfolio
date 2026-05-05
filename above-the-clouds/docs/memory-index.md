# 记忆索引 — 唐三藏：踩云之上

> ≤60行。超出归档到 docs/archive/。每次 POST-1 更新。

## 项目概要

- **类型**：竖屏2D跳跃（Doodle Jump风格），UrhoX + 纯NanoVG手绘UI
- **IP**：造梦西游换皮；禁用 urhox-libs/UI；色彩紫(278)金(42)
- **当前版本**：v1.17.1，修复签到面板皮肤缩略图不显示(预加载时机)，准备发布

## 关键文件

`main.lua` 入口+ADS_ENABLED+G表同步 | `bg_renderer.lua` 背景渲染 | `loading_screen_renderer.lua` 加载画面 | `game_ui.lua` 游戏UI | `game_renderer.lua` 游戏对象渲染 | `psychedelic_fx.lua` 佛光迷幻特效(3100万~3300万) | `dash.lua` 冲刺系统 | `dash_charge.lua` 充能逻辑 | `vote.lua` 投票面板 | `ad_monitor.lua` GM统计 | `ad_recovery.lua` 崩溃恢复 | `leaderboard.lua` 功德榜 | `RankTracker.lua` 实时排名 | `settings.lua` GM开关 | `gm_ad_stats.lua` 广告埋点（独立，防循环依赖） | `checkin.lua` 7日签到系统 | `cloud_skin.lua` 云朵皮肤系统

## 当前参数

ADS_ENABLED=false | AdGuard宽限期=3s | 周循环=6-bit(≤63) | 广告充能上限=20 | 单局最大冲刺=5

## 开发历程

| 版本 | 日期 | 里程碑 |
|------|------|------|
| v1.0 | 04-13 | 项目初始化，完整游戏循环，反作弊（签名+XOR混淆） |
| v1.1 | 04-13 | 金刚冲刺核心模块，多Tab排行榜，DWP加载屏 |
| v1.2 | 04-13 | 双轨充能系统（广告持久化+局内积攒），冲刺VFX，AdGuard三层 |
| v1.3 | 04-13 | 充能环UI，GM统计面板+埋点，投票系统，广告穿透防护 |
| v1.4 | 04-13 | GM UID白名单，免广告投票，循环依赖修复 |
| v1.5 | 04-14 | 广告崩溃恢复（先写后播+5s防刷），云存档防护，超高屏适配 |
| v1.6 | 04-15 | GM监测云端化，AdGuard加固3s，防重复发奖 |
| v1.7 | 04-17 | ADS_ENABLED官方活动无广告版 |
| v1.8 | 04-18 | 迁移@Huiyu-Skill记忆系统 |
| v1.12.0 | 04-21 | 难度再平衡v2.2实施：7参数延后+逆风系统(250万起)+六耳迷云(2000万起)+经幡风向标 |
| v1.10.1 | 04-20 | S2拆为4层视差（far/mid1/mid2/near），S2 far+near重生成v3修正棋盘格和过密问题 |
| v1.10.0 | 04-20 | S2-S5视差层素材v2（12张重生成，居中透明边），聚散转场效果，aMax降低 |
| v1.9 | 04-19 | 5场景背景切换系统：SCENE_DATA+sceneImg，alpha混合过渡，开发者快捷键1-9+0 |

## 避雷清单

- 广告回调必须用 `GetInt`（非`GetFloat`，否则永远无效）
- AdGuard宽限期 ≥3s（过短→ok永远为0）
- `gm_ad_stats` ↔ `dash` 禁止互相require（循环依赖→启动崩溃）
- 周循环6-bit（≤63，超出溢出丢数据）
- 文件读写用 `File()` 构造函数（旧API刷新后丢失）
- 广告期间拦截所有点击（同帧MouseDown/TouchBegin双触发穿透）
- 风力/外力推px时必须同步推touchTargetX+pcTargetX（否则松手后角色被拉回目标位置，位移被抵消）
- PC端必须按住鼠标才控制（delta追踪），松开重置pcLastMouseX=nil（否则鼠标到屏幕边缘无法对抗风力）
- 复活冲刺回PLAYING时必须重算nextHH（否则从HORSE_FIRST=900追赶到当前高度，每帧刷一匹白龙马）

## 场景系统架构（v1.9新增）

- `SCENE_DATA[1..5]` 含 skyPath + layers(key/path/speed/aMax)，高度阈值 20000/70000/250000/850000
- `sceneImg.sky[si]` flag=0（不重复），`sceneImg.layer[key]` flag=3（XY重复）
- `GetSceneAndAlpha(curH)` → (sA, sB, blend)；过渡带 ±1500 units
- `DrawBackground()` 顺序：渐变→天空图alpha混合→视差层alpha混合→地面
- 开发快捷键：1=S1预览，2-5=场景过渡传送，6=传送≈240万分(风起前)，7-9=过渡中点，0=切换HUD
- `devTeleported` 全局标记（避免local-limit 200上限），两处排行榜提交被 guard
- v1.10: 聚散转场 — `DrawSceneLayers(idx, alpha, mode, t01)` mode="leave"散开/"enter"聚拢
  - leave: far先动near后动，ease-in加速飞出，奇偶层左右交替
  - enter: near先稳far后稳，ease-out减速归位，方向相反
  - 0.25 stagger 错开量，0.5×screenW 最大位移

## 避雷清单（新增）

- main.lua 已达 Lua 200 local 上限，新增 local 变量/函数必改全局或合并已有函数
- `devTeleported` 必须用全局（不能 local）
- 模块化架构：G表单向同步（syncToG每帧写→模块只读），输入处理因耦合深不拆分

## 模块化架构（v1.11.0）

- `G = {}` 全局表，`syncToG()` 每帧在 HandleRender 中调用一次
- 4个渲染模块：bg_renderer / loading_screen_renderer / game_ui / game_renderer
- 模块只读G，不写回；工具函数（DrawSprite/EffX/EffY/GetSquashStretch/easeOut*）通过G暴露
- 输入处理（HandleMouseDown/TouchBegin/KeyDown等）保留在main.lua（与StartGame/状态变量深度耦合）

## 难度再平衡 v1.12.0（已实施）

- 方案文档：`docs/project/difficulty-rebalance.md`（v2.2）
- 7参数调整：cSpread/cYJitter/cloudMove/edgeBias/cloudGap/oscillation/jolt 封顶分数大幅延后，MAX 值×1.2
- 逆风系统：250万起，WIND全局表，GetWindStrength(smoothstep)/UpdateWind(随机游走)/ApplyWind(等推)
  - 经幡风向标：game_ui.lua，250万分淡入（与风同步，用户修正设计文档原2000万为误）
  - "风起"横幅：game_ui.lua，250万分首次触发，紫金配色滑入横幅(3s)，windBannerTimer/windBannerTriggered
  - 软边界：云/马允许漂出半身位，随机游走自然回归
  - 传送冷启动修复：teleport时立即以对应强度初始化风（跳过2s冷启动）
- 六耳迷云：2000万起，MIRAGE全局表，SpawnOneCloud生成镜像云+80px最小间距
  - 消散：正下方最近N朵真云全被踩→碎裂（P1:最近2朵/P2:最近1朵），避免远处旧云干扰
  - 碰撞：CheckCloudCollision，玩家穿过触发碎裂，goto continue_cloud_check 跳过弹跳
  - 距离维护：MIN_DIST=180px，生成时一次性保证，无每帧软排斥（迷云独立运动）
  - 漏云惩罚排除迷云（`not other.isMirage`），避免正确躲避被扣分
  - 渲染：game_renderer.lua 传 mirrorFlip 给 DrawSprite
  - 闪烁：alpha 正弦波动 ±FLICKER_AMP(0.05)
- sinking动画支持 c.sinkDuration 自定义时长（or CLOUD_SINK_FADE fallback）
- 佛光迷幻特效：psychedelic_fx.lua，3100万~3300万快速爬升（原10万~200万），6阶段压缩200万区间
  - P1(3100万)HueShift → P2(3130万)+暗角 → P3(3160万)+3方案 → P4(3200万)+7方案 → P5(3240万)+双叠 → P6(3270万)+三叠混沌 → MAX(3300万)
  - GetBuddhaLightMod 死代码已清理

## 避雷清单（v1.12 新增）

- 迷云消散必须找"正下方最近N朵"而非"范围内所有被踩云"（后者会秒消）；也不能用linkedCloud.hit（变成两个云都可交互）
- 风向标淡入阈值与风同步（250万），设计文档原写2000万为误，已修正代码
- 传送模式必须立即初始化风（跳过冷启动），否则teleport后2s无风

## 签到+皮肤系统（v1.13.0）

- `checkin.lua`：7日累计签到，每天签到+0.5局外冲刺(adCharges)，第7天送青云皮肤
  - 持久化：clientCloud(checkin_day/checkin_ts) + File(checkin.json) 双写
  - UI：中国风NanoVG面板，5层结构（外发光→深紫渐变→内底纹→金边框→角L装饰）
  - 红点机制：签到按钮标记红点/绿勾，可签到时自动弹出
- `cloud_skin.lua`：7款云朵皮肤（id 0-6），签到第7天解锁青云(id=2)
  - READY页面"换肤"按钮入口，面板展示6款皮肤（排除默认白云）
  - ApplyToImgTable() 每帧在syncToG前调用，替换 img.cloud/img.cloud_hit
  - 12张AI生图素材：skin_cloud_{purple/jade/golden/flame/lotus/rainbow}[_hit].png
- 开发者面板安全改造：
  - v1.13: 长按设置3秒 → v1.14: 右下角独立DEV按钮(36px圆，仅READY+DEV_MODE可见)
  - 点击处理在 HandleMouseDown/HandleTouchBegin 中（非 HandleUpdate 自检测）
  - 键盘快捷键(KEY_1~KEY_0)同样被 Dash.DEV_MODE 门控
- main.lua 11个模块require + 2变量改全局（突破200 local上限）
  - 全局模块：PsychedelicFX/RankTracker/SecureVars/AdStats/AdRecovery/BgRenderer/LoadingScreen/GameUI/GameRenderer/Checkin/CloudSkin
  - 全局变量：devTeleported/defaultCloudImg/defaultCloudHitImg

## 避雷清单（v1.13 新增）

- 开发者面板已改为右下角DEV按钮（v1.14），长按检测代码已删除
- CloudSkin.ApplyToImgTable() 必须在 syncToG() 之前调用（否则G表写入旧图）
- checkin 红点状态依赖 File() 读取（非 clientCloud），确保低延迟
- main.lua 已达 local 200 上限，新增变量/模块必须用全局
- gameOffsetY 不存在（游戏无纵向偏移），HandleUpdate 中禁止引用
- 签到按钮已移至风向标位置(BTN_X=10, BTN_Y=62)，仅READY可见；换装按钮移至左下角圆形(云皮肤图标)
- cjson 是引擎全局注入，禁止 require "cjson"（模块不存在会崩溃）
- AI生图文件名带时间戳后缀（如 `skin_cloud_purple_20260423140229.png`），代码引用需用简洁路径（cp/rename 去掉时间戳）

## 皮肤素材美术方向（v1.14.1）

- 紫云(id=1)和天门云(id=3)保留原有卡通脸风格不变
- 青云/火烧云/莲云/彩云(id=2,4,5,6)已重绘：去除卡通脸，改为中国传统卷云纹画风
- 参考风格：背景场景云（紫气/敦煌/赤霞），成熟的云纹旋涡而非Q版表情
- 碎裂版保持爆裂碎片飞溅的效果，颜色与对应正常版一致
- 所有皮肤素材均为256x256透明PNG

## DEV面板功能清单

- S2/S3/S4/S5/风前 传送（5个按钮）
- +1冲刺（绿色按钮，不关闭面板）
- 皮肤全解/锁定（蓝/橙切换按钮，调用CloudSkin.DevUnlockAll/DevReset，不关闭面板）
- 清除皮肤（红橙色按钮，调用CloudSkin.DevReset，不关闭面板）
- 签到+1（青色按钮，调用Checkin.DevSignDays(当前天数+1)，不关闭面板）
- 签到清除（品红色按钮，调用Checkin.DevReset()，不关闭面板）
- 关闭（红色按钮）
- 面板尺寸：200x451，11个按钮(32px高+5px间距)

## 避雷清单（v1.14.5 新增）

- 默认白云素材 192×129（扁长），皮肤云素材 256×256（正方形），两者宽高比不同
- 渲染云朵时必须区分：默认云用 DrawSprite 原始拉伸；皮肤云用 cover-fit（nvgImagePattern 1:1 比例+垂直居中裁剪）
- 左下角换装按钮图标同理：默认云 patW=btnInner×1.49，patH=btnInner；皮肤云 patW=patH=btnInner×(256/192)
- G.cloudSkinSquare 标志在 syncToG 中设置，game_renderer.lua 据此选择渲染路径
- v1.14.6: 皮肤云 patW/patH 统一乘以 256/192（≈1.333），让 256px 皮肤云与 192px 默认云内容等效缩放

## 避雷清单（v1.15.0 新增）

- CanSignToday() 首签特判：startDay<=0 直接 return true（否则 GetWindowDayIndex()=0→false，首次玩家永远无法签到）
- DEV面板尺寸 200x451（11个按钮），HandleDevPanelClick 索引必须与 game_ui.lua labels 对齐
- 签到红点需同时检查 HasClaimable() 和 CanSignToday()（否则有奖励可领但无红点）
- 关闭签到面板时必须恢复红点（否则关闭后红点消失直到下次进入READY）
- DevReset/DevSignDays 红点必须检查 CanSignToday()（首签startDay=0→true，否则重置后红点不亮）

## 避雷清单（v1.15.2 新增）

- CheckHeightUnlocks 必须独立于 devTeleported 判断（皮肤解锁≠排行榜反作弊，传送后的高度也应触发解锁）
- 高度皮肤解锁用 `math.max(hiHeight, maxHeight)` 取峰值（不受 hiChanged 限制）
- 签到面板 PANEL_H=460（从420增加40px容纳QQ群引导区），qqY = panelY + PANEL_H - 42
- 皮肤解锁描述文案用 HEIGHT_UNLOCK_NAMES 映射表（70000→南天门, 250000→凌霄宝殿, 850000→西天灵山），有 fallback

## 场景报幕系统（v1.16.0 新增）

- `SCENE_BANNER_NAMES = {"三十三天","南天门","凌霄宝殿","大雷音寺"}` — 4个场景对应 SCENE_HEIGHTS 阈值
- 状态变量：`sceneBannerTimer`(倒计时)、`sceneBannerText`(文案)、`sceneBannersTriggered`(触发记录)
- 触发：curHeight >= SCENE_HEIGHTS[i] 时首次触发，3秒显示
- 渲染：game_ui.lua，纯金色艺术字无背景条，0.6s滑入+0.8s淡出，金色脉冲发光+两侧渐变金线装饰
- 每局重置（StartGame 中初始化）

## 避雷清单（v1.16.0 新增）

- 签到面板皮肤缩略图必须用当前渲染上下文 `v` 调用 LoadSkinImages（不能用模块级 `_vg`，可能为 nil 或已失效）
- 场景报幕文字宽度估算：中文用 `math.floor(#txt/3)` 获取字符数（`#txt` 返回字节数，UTF-8 中文 3 bytes/char）

## 皮肤解锁红点 + 排行榜版本重置（v1.17.0）

- **红点提示**：`CloudSkin.showRedDot` 布尔标志
  - `Unlock()` 中 changed=true 时置 true（覆盖高度解锁+签到奖励两条路径）
  - `DrawButton()` 末尾绘制3层红点（外发光+实体+白高光，同 checkin 样式）
  - `HandleClick()` 打开面板时置 false
- **排行榜版本重置**：总榜 key `high_score` → `high_score_v2`，签名 key `high_score_sig` → `high_score_v2_sig`
  - 影响文件：leaderboard.lua（_DoSubmitScore + _FetchTotal）、RankTracker.lua（GetRankTotal/GetUserRank/GetRankList/iscore）
  - daily_score / merit_total 不变（每日榜和功德榜不受影响）

## 避雷清单（v1.17.1 新增）

- 签到皮肤缩略图必须在 Checkin.Init(vg) 中预加载（Start()阶段），不能懒加载于 DrawRewardCell（nvgCreateImage 在渲染帧内调用可能因 DWP 或时序问题失败）
- 排查 nvgCreateImage 失败：先确认 dist 有文件（manifest）、再确认路径匹配、最后检查加载时机（Start vs Render）

## 下一步

v1.17.1 签到皮肤缩略图修复完成，准备发布。
