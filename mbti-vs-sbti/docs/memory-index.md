<!-- RECOVERY INSTRUCTIONS -->
<!-- 新会话 AI 读到此文件时： -->
<!-- 0. CLAUDE.md 已自动注入 → 已知当前状态和关键避雷 -->
<!-- 1. 读取本文件 → 恢复项目上下文 -->
<!-- 2. 读取 docs/persona.md → 加载助手人格 + 用户偏好 -->
<!-- 3. 如果记忆文件缺失 → 读取 docs/memory-system-seed.md 重新部署 -->
<!-- END RECOVERY INSTRUCTIONS -->

# 项目记忆索引

项目：十六人格大战SBTI
当前版本：0.9.47.4-self-promo-v2
简述：竖屏无限波次生存策略游戏，中央水晶防守+四方向刷怪+RTS实时调兵+波间答题，16种人格兵种 vs 27种SBTI敌人（**全部13/13系统GDD定稿**——MVP 9系统+垂直切片4系统S10-S13，机制层v0.6.0编码同步完成，渲染层全部完成，**P0-P3品质提升全部完成+CC视觉标记+新手引导系统+底部面板UI优化+品牌重命名合规+开发者工具+UI素材简化+标题UI精简+UX修复+水晶实体化+灵魂燃烧递减+活人感Phase2扩展+存档系统+暂停系统+分享引导+失败清档+设置菜单+音量控制持久化+多BGM系统+项目自检修复+数值分析报告+代码模块化拆分+数值平衡重构**）
最后巩固：2026-04-24

## 项目概况
- 技术栈：UrhoX Lua + NanoVG
- 游戏类型：竖屏休闲策略对战
- 核心玩法：中央水晶防守 + 实时调兵(地图直选兵种→点目标位置) + 波间答题升级 + 天赋三选一
- 灵感来源：元气骑士塔防模式 + Vampire Survivors + 女神异闻录/弹丸论破(UI美学) + SBTI/MBTI 人格测试
- 阵营：MBTI（16种人格兵种） vs SBTI（27种敌人，分4梯队解锁）

## 关键文件
| 文件 | 用途 |
|------|------|
| scripts/main.lua | 游戏主入口（**~1196行，v0.9.45三次模块化抽取后**：BattleCanvas薄编排器+状态机编排；**UI屏幕→UIScreens.lua**(847行)+**输入处理→InputHandler.lua**(672行)；通过`require("rendering.UIScreens")`+`require("rendering.InputHandler")`共享状态表G；剩余：Start()+HandleUpdate()+状态机onEnter/onUpdate委托+NanoVGRender层级编排+MA事件接线） |
| scripts/rendering/UIScreens.lua | **v0.9.44.5新增**UI屏幕创建模块（847行，从main.lua提取~822行）：`local M={}`/`return M`模式+共享可变状态表G(paused/uiRoot/isLoadingGame/endlessMode)；14个导出函数：init/applyVolumeSettings/CreateSettingsContent/CreatePauseMenu/CreateTitleSettingsOverlay/CreateTitleScreen/CreateQuizScreen/CreateDeployScreen/CreateBattleHUD/CreateWaveClearOverlay/CreateTalentScreen/CreateGameOverScreen/CreateSettlementScreen/ShowScreens |
| scripts/rendering/InputHandler.lua | **v0.9.45新增**输入处理模块（672行，从main.lua提取）：`local M={}`/`return M`模式+共享状态表G；触摸/鼠标输入统一处理：拖拽平移+点选调兵+面板交互+RTS框选系统selectMode_/boxSelect_+连续平滑缩放+鼠标窗口边界检查+滚轮clamp±1+框选按钮底部左侧+点无效区取消框选+小地图拖动minimapDrag_ |
| scripts/rendering/RenderConfig.lua | 渲染层视觉常量（竖屏约束RC.SCREEN+百分比布局LAYOUT_PCT+RC.resolve()+十字地图几何/四色组/单位尺寸/特效参数） |
| scripts/rendering/SpriteCache.lua | 精灵预加载（16 MBTI + 27 SBTI = 43张立绘） |
| scripts/rendering/MechanismAdapter.lua | 机制适配器（统一API门面+stub兜底+事件总线+坐标映射+deployUnit地图→逻辑坐标转换+moveUnits按ID调兵） |
| scripts/rendering/CrossMapRenderer.lua | P2十字底图渲染（视口管理+**v0.9.10瓦片集逐格铺设(v2纹理16张5组TEX_POOLS+tileHash加权70/30+fillWithTiles 36×36,v0.9.11移除locked组)**+NanoVG特效叠加+12段围墙+4角连接+方向木桩+**v0.9.9平滑缩放(targetZoom+指数衰减updateZoom+乘法步进0.8x-3.0x)**+**v0.9.11增强战争迷雾(锁定臂用正常纹理+双层云团drawCloudBlob内核+外晕+drawArmFog半透底色+6朵云/臂)**+**v0.9.13 artHandles_6张AI美术素材(fog_cloud/wall_tile/wall_torch/stake_gate/ground_decor+CrystalRenderer personality_crystal)+drawCloudBlob纹理替换渐变圆+drawWallSegment石砖贴图+drawWallTorches火把装饰+drawStakes木桩门纹理+decorHash确定性散布+drawGroundDecor四象限旋转L1.5层**） |
| scripts/rendering/CrystalRenderer.lua | P2水晶渲染（八角形+渐变+三阶裂纹+受伤闪烁+连续渐变HP条）；**v0.9.35水晶攻击动画(充能辉光atkTimer脉冲glow+攻击光线nvgMoveTo/LineTo冰蓝射线atkTargetX/Y)** |
| scripts/rendering/CommandPanel.lua | P4底部指挥面板（双层布局：上层2×8 MBTI头像网格+下层小地图+功能按钮+hitTest点击检测；**P6.5 GDD美术合规：斜切边角面板chamferedRect+菱形头像diamondPath+六边形按钮hexagonPath+暖灰色板**） |
| scripts/rendering/UnitRenderer.lua | P2单位渲染（全身立绘+摇晃动画+阴影+HP条+BOSS光环+P4选中光圈+信息浮窗+**P1alive idle微动画:呼吸缩放+重心晃动+漂浮+role差异化**；**v0.9.30翻转Bug修复：内层nvgSave/Restore隔离flip作用域，HP条+标签在非翻转空间**；**v0.9.37 Phase2扩展：yawn打哈欠(idleSince_8s阈值+概率门+SCALE_Y拉伸+后仰)+BOSS出场微颤(bossAppearTimer_高频sin振荡+垂直回弹)+同色组对视(checkMutualGaze色组分桶+最近对60px+双向gaze fidget)**） |
| scripts/systems/settings.lua | **v0.9.41新增**用户设置持久化模块（user_settings.json本地File API读写+cjson编解码/defaults bgmVolume=100 sfxVolume=100/load()+save()+get(key)+set(key,val) API） |
| scripts/systems/save_manager.lua | **v0.9.39新增**存档系统核心模块（双写策略local File+clientCloud async/择优加载best-pick compareProgressScore/防降级保护cloud anti-downgrade/progressScore=wave×10000+min(kills,9999)/save envelope version+timestamp+data{battlefield,personality,quiz,talent,milestones,gameState}/clone过滤_cloneTimer） |
| scripts/debug/DevPanel.lua | **v0.9.30新增**开发者调试面板（左上角[Dev]开关，[清场]清空所有敌人，[跳波]通过MA.Dev._skipWaveFlag跳过波间阶段直达BATTLE，**v0.9.39新增**存档/读档/删档三按钮第二行+main.lua action handler接线） |
| scripts/rendering/BattleFX.lua | P3战斗特效（5种：打击闪光/死亡旋转/升级脉冲/方向解锁光柱/屏幕震动，对象池模式，P6增加easeOutQuad缓动+双环升级+扫光解锁） |
| scripts/rendering/SFXManager.lua | P6音效管理（12个SFX预加载deploy/battle_hit/crystal_hit/unit_death/boss_appear/level_up/direction_unlock/wave_clear/talent_pick/btn_click/quiz_answer/game_over+独立音频Scene托管SoundSource+play(name,gain) API；**v0.9.41新增masterGain_(0-1乘法器)+setMasterGain/getMasterGain API**） |
| scripts/rendering/BGMManager.lua | **v0.9.44完全重写**多BGM管理器——7曲目表(menu/battle/battle2/battle3/boss/intense1/intense2)+三档波次分层TIER_POOLS(early波1-9/mid波10-19/late波20+)+BOSS战切换(playBoss/endBoss记住恢复preBossTrack_)+onWaveStart跨tier自动换曲+anti-repeat轮换+循环兜底(update() IsPlaying==false则重播)+_playImmediate双保险looped+交叉淡化1.2s+masterGain_全局音量 |
| scripts/rendering/BattleHUD.lua | P3战斗HUD（NanoVG绘制顶部信息条+波次横幅动画+Toast提示，v0.9.4统一暖灰色板RC.COLORS） |
| scripts/data/config.lua | 中央数据定义（兵种/敌人/天赋/题库/波次表）；**v0.9.35水晶常量(BASE_HP=800/CRYSTAL_ATK_DPS=8/INTERVAL=1.0/RANGE=60/ENEMY_CRYSTAL_ATK_INTERVAL=0.5/IMSB_CRYSTAL_DAMAGE=100/DEAD_CRYSTAL_DAMAGE=15)+天赋数值换算(N09 1→80/R05 0.5→8/R07 0.03→0.30)** |
| scripts/systems/state_machine.lua | S1 游戏状态机（8状态事件驱动） |
| scripts/systems/numerical.lua | S2 数值引擎（**v0.9.46 getWaveMultiplier多项式重写：1.0+(wave-1)×0.15+(wave/10)^2.2×0.5，波40≈27×取代旧576×**；分段缩放/天赋乘法） |
| scripts/systems/quiz.lua | S3 题库系统（91题轮转出题，EI:22/SN:22/TF:23/JP:24） |
| scripts/systems/personality.lua | S4 人格等级系统（16种MBTI人格Lv.0-5，维度驱动） |
| scripts/systems/talent.lua | S9 天赋系统（multCache架构重写~370行：静态缓存globalMult_/roleMult_/specialMult_+registerCallback事件通知+getGlobalMult/getRoleMult/getSpecial 17查询API+即时/持续/动态三类天赋处理+24天赋加权三选一）；**v0.9.35 getBerserkBonus百分比公式(missingHP×0.03→missingPct×0.30)** |
| scripts/systems/enemy_ai.lua | **v0.9.45新增**敌方AI模块（371行，从battlefield.lua提取）：`local M={}`/`return M`模式+state参数接收battlefield局部状态；敌人移动AI(leash/chase/crystal march)+仇恨追击(AGGRO_RANGE/LEASH_RANGE/CHASE_SPEED)+水晶围攻(_siegingCrystal)+特殊行为(BOSS Phase2召唤/速度异常/死亡触发/控制CC) |
| scripts/systems/player_combat.lua | **v0.9.45新增**玩家战斗模块（424行，从battlefield.lua提取）：`local M={}`/`return M`模式+state参数；4导出函数deployPlayerTroops/refreshAndReinforce/deployUnit/moveUnits+1内部createUnit helper(~40字段单位创建)+18常量(色组映射/部署spread/速度) |
| scripts/systems/battlefield.lua | S5-S8 战场系统（**~2767行，v0.9.45 enemy_ai+player_combat抽取后**；v0.9.12十字坐标系+水晶防守+方向渐进解锁+色组部署+deployUnit RTS调兵+moveUnits按ID调兵+多方向刷怪+水晶碰撞+双坐标存储+**isInCrossLogic/clampToCross/avoidCrystal寻路约束+target.alive清理+_spawnDelay分批出生**+**v0.9.15 BUG-7:isInLockedArm/clampToUnlockedArea脑雾禁入五处约束+BUG-8:ENEMY_AGGRO_RANGE=80/LEASH=140/CHASE_SPEED=0.8仇恨追击重写+deploying单位被动参战**+**v0.9.20 SFX帧事件标志:combatHitThisFrame_/bossSpawnedThisFrame_+hasCombatHitThisFrame()/hasBossSpawnedThisFrame()查询API**+**v0.9.31 CC反击fix：charm/control处理器goto nextPlayer前添加mini反击块(eu.target.id==pu.id)，修复"两人原地摇摆谁也不打"bug**+**v0.9.35水晶实体化：Section4 MOBA围攻(_siegingCrystal+DPS×interval连续伤害)+Section4.5水晶自卫攻击(DPS=8 range=60 single-target)+IMSB自爆100crystal dmg+applySoulBurn递减公式(stacks×crystal.hp×0.05,v0.9.36改为当前HP)+counterattack/movement guard+BOSS summon字段初始化**+**v0.9.46数值平衡：_getWaveMult()对数公式(2.0+log(1+wave×0.05)×1.5)+呼吸波(BOSS后首波×0.65)+startNextWave()波间回血(5%/BOSS后12%)+水晶HP缩放(每5波+10%复利)**） |
| docs/gdd/游戏概念.md | 游戏概念文档（已批准，16人格+27敌人，含美术/音效方案） |
| docs/gdd/数值模型-前40波.md | 前40波数值模型（基于旧8兵种，待同步更新） |
| docs/gdd/系统索引.md | 系统分解索引（14个系统，S1/S2/S3/S7已设计，MVP进度4/9） |
| docs/gdd/游戏状态机.md | S1 游戏状态机 GDD（已完成，含BOSS简报+技术规格） |
| docs/gdd/战场与碰撞.md | S7 战场与碰撞 GDD（十字形战场/水晶/碰撞/调兵/方向管理） |
| docs/gdd/题库系统.md | S3 题库系统 GDD（维度轮转/去重/答题结果传递） |
| docs/gdd/数值引擎.md | S2 数值引擎 GDD（四层乘法模型+5段敌方缩放+人格等级Lv.0-5+天赋乘法+13个公共API） |
| docs/gdd/人格等级.md | S4 人格等级系统 GDD（维度驱动经验+PersonalityLevelUp事件+双模式查询+11个API+升级节奏分析） |
| docs/gdd/兵种系统.md | S5 兵种系统 GDD（属性计算管线+实例管理+初始部署+6定位行为+动态更新+16调优旋钮） |
| docs/gdd/敌方系统.md | S6 敌方系统 GDD（4梯队+波次缩放+waveStatsCache+8类特殊行为+BOSS双阶段+效果系统+25调优旋钮） |
| docs/gdd/波次管理器.md | S8 波次管理器 GDD（波次编排+逐个生成+方向渐进解锁+BOSS波处理+无限波次程序化+波次清除判定） |
| docs/gdd/天赋系统.md | S9 天赋系统 GDD（天赋池24个+每波加权3选1+同类加法异类乘法+multCache+8特殊天赋+17查询API） |
| docs/gdd/战斗HUD.md | S10 战斗HUD GDD（NanoVG顶部信息条+波次横幅+Toast三层设计+暖灰色板+6调优旋钮） |
| docs/gdd/结算与分享.md | S11 结算与分享GDD（GAME_OVER 2s+SETTLEMENT双阶段+7个MA数据源+暖红→蓝金情感过渡） |
| docs/gdd/标题与菜单.md | S12 标题与菜单GDD（极简标题+GAME_INIT 12系统重置序列+ESC全局退出+8状态屏幕映射） |
| docs/gdd/音频系统.md | S13 音频系统GDD（SFXManager 12音效+**BGMManager v0.9.44重写7曲目+三档波次分层+BOSS切换**+4级音量阶梯+私有Scene架构+battle_hit 0.3s节流） |
| scripts/rendering/VFXRenderer.lua | P0-A视觉反馈系统（投射物弹道+伤害数字弹出+击杀粒子爆发+移动阻挡红X标记，四种对象池模式，独立于BattleFX） |
| scripts/rendering/Tutorial.lua | 新手引导系统（7步嵌入式引导W1×3+W2×2+W3×2，首次游玩检测tutorial_done.flag，NanoVG L10.7暗底面板+金色边框+脉冲箭头，状态管理init/advance/draw/update） |
| docs/待办与优化方案.md | 用户12条反馈全量诊断+7款竞品调研+P0-P3四级执行方案(25项检查清单)+代码影响矩阵+15维品质体检5.98分 |
| docs/数值分析报告.md | **v0.9.44.4新增**基于三份手册的数值/难度/关卡设计全面检查(40波曲线分析+战斗时长推演+锯齿难度/DDA/水晶生存诊断+优化建议) |
| .claude/skills/game-quality-review/SKILL.md | 15维品质评估skill(加权评分体系+质量分层+提分路线+难度分级+迭代模式) |
| docs/自荐帖撰写指南.md | **TapTap自荐帖撰写指南v2(编辑推荐适配版)**(9章+4附录)：基于7篇编辑推荐周报逆向工程+CEO分发政策+8篇真实案例分析；核心新增Ch2定位包装术("把臭的说成香的"：7种弱点转化策略+突破角度挖掘法5步+竞品对标三术)+Ch3编辑文风分析(5维评价体系/突破标签分类/编辑可引用句)+Ch1推荐机制解读(Token奖励/边界突破vs亮点游戏/连续推荐奖励)；黄金结构v2(7段式适配编辑推荐：Hook突破宣言→灵魂陈述→核心体验→记忆锚点→内容概览→社交证明→收束)；同步部署为跨项目skill |
| .agent/skills/forum-self-recommendation/SKILL.md | 自荐帖撰写skill v2(跨项目复用，内容同docs/自荐帖撰写指南.md) |
| docs/gdd/渲染层设计.md | 渲染层设计方案（24/25已确认，含9章：布局/视觉/指挥面板/特效/音频/接口/美术风格/UI动效界面/决策） |
| docs/gdd/活人感系统设计.md | 活人感系统设计（三层：L1呼吸感微动画+L2个性感role差异化+L3环境感朝向/反应，猛攻兄弟文章蒸馏+NanoVG约束适配） |
| docs/角色图鉴.md | 角色图鉴对照表（MBTI 16种 + SBTI 27种，防幻觉参考） |
| docs/题库.md | 题库内容文档（91题可读表格，3源去重改写，同步自config.lua） |
| docs/兵种档案.md | 兵种档案（16种MBTI兵种详情+成长表+四色组，同步自config.lua） |
| docs/敌人档案.md | 敌人档案（27+1种SBTI敌人+40波编排表，同步自config.lua） |
| docs/天赋池.md | 天赋池（24个天赋详情+抽取规则，同步自config.lua） |

## 有效决策
- D-001: 选定"答题出兵对撞"玩法，答案无对错，选项对应不同人格兵种升级（v0.1.0）
- D-002: 从线形关卡改为无限波次生存模式（灵感：元气骑士塔防模式）（v0.2.0）
- D-003: 核心循环 = 答题(2题)→同时释放战斗→天赋三选一→下一波（v0.2.0）
- D-004: 玩家成长 = 人格等级(有上限Lv.3) × 天赋buff(无上限乘法叠加)（v0.2.0）
- D-005: 前40波数值模型完成，基于BTD6/VS/Idle竞品调研，分段缩放设计（v0.2.0）
- D-006: 系统分解14个系统，3个核心集群（答题成长/战场战斗/表现反馈），MVP 9个系统（v0.3.0）
- D-007: game-concept.md 全面同步更新为无限波次+天赋系统设计（v0.3.0）
- D-008: 兵种体系从8维度侧改为16种MBTI完整人格（ENFJ/INFP/...），选E惠及所有含E的8种人格（v0.4.0）
- D-009: SBTI敌人从8种扩展为27种（美术全部完成），分4梯队：普通(8)/精英(9)/稀有(9)/BOSS(1)（v0.4.0）
- D-010: 人格等级上限从Lv.3提升到Lv.5（题库足够深，不必封顶太快）（v0.4.0）
- D-011: S1游戏状态机GDD完成，8状态事件驱动架构（v0.4.0）
- D-012: GDD输出双格式——BOSS简报（简单易懂）+ 技术规格（8章节完整GDD）（v0.4.0）
- D-013: MVP编码完成：7个系统模块+main.lua，基于旧8维度侧兵种，待与设计会话同步16人格重构（v0.5.0）
- D-014: 机制代码与GDD v0.4.0同步完成：config.lua(16兵种+27敌人+40波次+Lv.0-5)、numerical.lua(Lv.0-5)、personality.lua(MBTI双模式getLevel)、battlefield.lua(角色专属天赋出兵)，构建通过（v0.5.1）
- D-015: 战斗框架重设计——废弃双基地水平行军，改为中央人格水晶防守+四方向刷怪（元气骑士塔防模式灵感）（v0.6.0）
- D-016: 调兵方式=RTS实时操作（地图直选兵种→点目标位置），全程可调，不限波间（v0.6.0）
- D-017: 卡牌极简设计：仅显示MBTI代码+昵称+等级条，不显示角色定位和驻守方向（玩家自行发现）（v0.6.0）
- D-018: 波间答题从每波2题改为1题，维度轮转E/I→S/N→T/F→J/P循环（v0.6.0）
- D-019: 方向渐进解锁：波1-5仅北→波6+1侧→波11三方向→波16+四方向全开；BOSS方向有隐藏规律可预判（v0.6.0）
- D-020: UI美学方向=女神异闻录/弹丸论破风格（斜切边角、大胆配色、高对比度），融入底部指挥面板设计（v0.6.0）
- D-021: 状态机重设计——移除PREP，新增DEPLOY(仅首波布阵)+QUIZ(波间答题)，9状态架构（v0.6.0）
- D-022: 事件接口更新——WaveStarted废弃，新增DeployStarted/QuizStarted/BattleStarted(含activeDirections)（v0.6.0）
- D-023: DEPLOY超时机制——15s自动进入BATTLE，防新手首波卡住（v0.6.0）
- D-024: S7战场GDD定稿——十字形战场(CENTER=160px,ARM_W=120px,ARM_L=200px)、水晶HP=格数制(每碰1格)、圆形碰撞(UNIT_R=18px,CRYSTAL_R=24px)、6定位攻击范围、兵种行为状态机(idle/fighting/deploying)（v0.6.0）
- D-025: 四色组方向分配——分析家(紫)=北、外交家(绿)=南、守护者(蓝)=西、探险家(黄)=东（v0.6.0）
- D-026: S3题库GDD定稿——维度严格轮转EI→SN→TF→JP、同局去重+回退、题库耗尽循环复用(round+1)、S3只出题不处理结果(QuizAnswered由S10广播→S4消费)（v0.6.0）
- D-027: ~~题库规模目标60道~~ → 已完成91道(EI:22/SN:22/TF:23/JP:24)，支持88+波不重复（v0.6.0→v0.8.0完成）
- D-028: 建立docs/↔config.lua双向同步规则——游戏数据（题库/兵种/敌人/天赋）有代码权威源和人类可读镜像两份，任一侧变更必须同步另一侧；写入CLAUDE.md避雷清单强制执行（v0.6.0）
- D-029: 创建4份内容文档（题库.md/兵种档案.md/敌人档案.md/天赋池.md），从config.lua提取为可读表格供文档面板阅读和协作（v0.6.0）
- D-030: 角色名称标准化（Option A）——所有MBTI兵种昵称和SBTI敌人昵称统一使用角色图鉴.md中的官方名（16Personalities/sbti.dev来源）；涉及config.lua(6 MBTI+21 SBTI+2 trait重设计)+GameConfig.lua(3处)+5份docs文档全量同步；ENFP trait从"高移速冲锋"改为"热情感染AOE爆发"，DIOR-S trait从"时间冻结"改为"真实伤害"；最终grep验证零残留（v0.6.1）
- D-031: 美术风格确认为低多边形立体主义（Low-poly Cubism），非涂鸦手绘风（v0.6.2）
- D-032: 单位渲染为无框全身立绘（非圆形裁剪头像），角色自身配色区分阵营（v0.6.2）
- D-033: 行走=摇晃平移、攻击=立绘碰撞（前倾撞击/后仰回弹），无需额外打击特效（v0.6.2）
- D-034: 方向木桩机制——木桩升起=挡路无怪，木桩降下=通道开放有怪（v0.6.2）
- D-035: 水晶受伤分级反馈——首次重反馈(全屏红框+文字警告)，后续轻反馈(闪红)，裂纹随HP累积（v0.6.2）
- D-036: BGM废弃8-bit风格，改为中世纪×现代交织风格（新BGM已生成：music_1776020281171.ogg）（v0.6.2）
- D-037: 地图直选为主+底部指挥面板(小地图+快速选兵+功能按钮)为辅，淘汰传统卡牌托盘（v0.6.2）
- D-038: 5个界面设计确认——QUIZ极简浮层/TALENT_PICK三选一/天赋列表/人格4×4网格/GameOver水晶破碎+统计；BOSS入场演出取消（v0.6.2）
- D-039: S2数值引擎GDD定稿——四层乘法DPS模型(baseDPS×人格等级×天赋×兵数)、5段敌方缩放公式、16兵种匹配度升级节奏(二项分布C(4,k)=1/4/6/4/1)、BOSS HP倍率表(前重后轻)、powHPG平衡指标、13个公共API规格；与旧numerical-model文档5处差异已对照记录（v0.6.3）
- D-040: 美术文档全量同步——S1/S7/systems-index/rendering-design五份GDD统一术语：卡牌托盘→底部指挥面板、点卡牌→地图直选兵种、圆形头像→无框全身立绘、deployUnit(unitId)→deployUnit(typeId)；game-concept.md已在先前会话同步（v0.6.4）
- D-041: S4人格等级系统GDD定稿——维度驱动经验(选E→8种含E人格各+1 exp)、PersonalityLevelUp事件(bundled levelUps数组)、双模式getLevel(MBTI代码/维度侧)、等级Lv.0-5阈值(0/1/3/6/10/15)、匹配度升级节奏(C(4,k)=1/4/6/4/1)、0/4反面人格永远Lv.0、11个公共API、3处现有代码差异(需加事件广播+事件监听+升级判定)（v0.6.5）
- D-042: S5兵种系统GDD定稿——属性计算管线(四层乘法statsCache：baseDPS×人格等级mult×天赋mult→actualDPS×count=totalDPS)、实例管理(BattleUnit结构复用S7定义)、初始部署(16种全员Lv.0上阵,按四色组方向分配)、6定位行为(assault追击×3range/tank截击最近水晶/ranged风筝后撤/healer最低HP治疗/support被动光环/special独特机制)、行为状态机(idle→fighting/healing↔deploying)、动态更新(PersonalityLevelUp→HP差值增+DPS重算/TalentSelected→乘法重算)、9处现有代码差异(Lv.0跳过/水平布局/无状态机/无角色行为等)、16个调优旋钮（v0.6.6）
- D-043: S6敌方系统GDD定稿——4梯队体系(normal8/elite9/rare9/BOSS1按波段解锁)、波次缩放属性计算(actualHP=baseHP×waveMult, actualDPS=baseDPS×waveMult×0.6)、waveStatsCache(28条缓存每波一次计算)、8类特殊行为(基础直线/速度异常GOGO-HHHH-DRUNK-OJBK/死亡触发DEAD-OH_NO-THAN_K-ATM_ER/控制JOKER-CTRL-SEXY/伪装FAKE/自伤FUCK-IMSB/辅助MUM-THIN_K/特殊ZZZZ-MONK等)、MVP仅实现基础AI+速度异常+BOSS双阶段(Phase1正常→Phase2 HP≤50% speed×1.3+DPS×1.5+每8s召唤2小怪)、效果系统(6种StatusEffect:slow/charm/control/shield/panic/berserk+IMFW和BOSS免疫控制)、9个公共API、12边界情况、25调优旋钮（v0.6.7）
- D-044: S8波次管理器GDD定稿——波次编排(前40手工WAVE_TABLE+41+程序化无限生成)、逐个生成机制(SpawnEntry队列+SPAWN_INTERVAL定时+Round-Robin方向分配)、方向渐进解锁4阶段(波1北/波6+随机侧整局固定/波11三方向/波16全开)、BOSS波处理(队尾生成+BOSS_SPAWN_DELAY 1.5s延迟+最近解锁方向规律)、无限波次程序化(梯队比例衰变normal40%→10%/elite35%→40%/rare25%→50%+数量缩放8+2/5波max30+BOSS HP倍率线性增长5.0+0.5/5波)、波次清除双条件判定(队列清空+全灭)、7事件接口(EnemySpawned/BossSpawned/NewEnemyTypeRevealed/WaveCompleted/SpawningComplete/DirectionUnlocked/AllEnemiesDefeated)、8查询API、生成间隔加速(0.4s×波段倍率1.0→0.50)、9边界情况、9调优旋钮、MVP三批分层（v0.6.8）
- D-045: S9天赋系统GDD定稿（**MVP最后1个系统**）——天赋池24个(10N+8R+6E,按稀有度加权P(N)66.7%/P(R)26.7%/P(E)6.7%)、每波触发3选1(与S2增长模型1.12^(n-1)对齐)、同类加法异类乘法叠加规则(attack+attack→加法,attack×aspeed×crit→乘法)、multCache架构(全局5维globalAttack/Survive/Aspeed/CritRate/CritDmg+角色2维roleAttack/roleSurvive+特殊2维extraCount/effectSplash)、8特殊天赋三类处理(即时:N09回血/N10随机+1/E04强制升级;持续:R05吸血/E03DPS+水晶扣血;动态:R06协同/R07狂暴/E06共鸣)、17查询API供S5/S7/S10/S11消费、允许重复选取(叠加专精)、9处现有代码差异(缺multCache/无事件广播/无特殊天赋等)、12边界情况、12调优旋钮、MVP三批分层、15验收标准（v0.6.9）
- D-047: 机制层v0.6.0编码同步完成——battlefield.lua完整重写：十字坐标系(crystal at origin 0,0)+方向渐进解锁(波1北→6+侧→11三→16全开)+色组部署(analysts北/diplomats南/sentinels西/explorers东)+Lv.0不跳过(16种全员上阵)+deployUnit RTS(同类全移+speed×1.5+spread)+多方向刷怪(Round-Robin+BOSS从lastUnlocked)+水晶碰撞(dist<42→HP-1)+双坐标存储(lx/ly逻辑+x/y屏幕)+logicToScreen映射+后向兼容shim(getPlayerBase/getField)（v0.7.0-P1.1）
- D-048: 渲染层P4交互模式确认——Mode C模式(Q5b)：未选中+拖拽=平移地图；已选中+点空地=部署调兵；点击兵种=选中/取消选中(toggle)；面板点击统一委托CP.hitTest()；选中状态CP↔URR双向同步（v0.7.0-P4）
- D-049: 竖屏百分比分辨率约束——固定竖屏模式(portrait)+参考分辨率390×844+LAYOUT_PCT百分比定义(11项%w/%h)+RC.resolve()运行时解析+CommandPanel.lua去缓存化动态读取+BattleHUD.lua padX→L.PADDING（v0.7.0-P4.1）
- D-050: 底部面板双层布局——16头像从单行改为2×8网格(Row1分析家+外交家/Row2守护者+探险家)，面板分上下两层(上层头像+下层小地图+功能按钮)；deployUnit坐标转换在MechanismAdapter层完成(地图像素→逻辑坐标)（v0.7.0-P4.2）
- D-051: 题库扩充完成——从2套公开MBTI 93题源+现有32题去重改写，最终91题(EI:22/SN:22/TF:23/JP:24)，全部改写为游戏口语风格，极性标准化(textA→维度左侧E/S/T/J, textB→右侧I/N/F/P)，quiz.lua无需改动兼容大题库（v0.8.0）
- D-052: SFXManager独立音频场景——游戏无3D场景(纯NanoVG+UI)，SFXManager内部创建私有Scene()+Octree托管SoundSource，fire-and-forget模式(REMOVE_COMPONENT)（v0.9.0-P6）
- D-053: 缓动曲线全面升级——BattleFX所有动画从线性改为easeOutQuad(1-(1-t)²)；升级脉冲单环→双环(延迟0.15)+浮动LV UP文字；方向解锁闪烁→扫光条(从臂端扫向中央)（v0.9.0-P6）
- D-054: 水晶受击增强——8%脉冲缩放(nvgTranslate+nvgScale)+光晕增亮(alpha 40→80)，CrystalRenderer坐标系重构为局部坐标(0,0)（v0.9.0-P6）
- D-055: 活人感系统设计——三层方案(L1呼吸感:breathing/sway/bob纯渲染微动画+L2个性感:6种role差异化IDLE_PERSONALITY参数表+偶发行为fidget状态机+L3环境感:facingAngle朝向系统+水晶受损全员抖动+敌人接近警觉态)；蒸馏猛攻兄弟文章7条原则适配塔防RTS；Phase1→Phase2→Phase3渐进实施；Phase1纯渲染层零依赖即可解决80%雕塑感（v0.9.1设计）
- D-056: 活人感Phase1实现——RC.IDLE配置表(PHASE_STEP=0.7+DEFAULT兜底+6种role差异化：assault好动高频/tank沉稳低幅/ranged平衡/healer灵性漂浮/support中庸/special古灵精怪最大幅)；UnitRenderer idle分支(breathAmp呼吸Y主X半缩放+swayAngle重心晃动+bobAmp上下漂浮+phaseOffset=id×0.7错开同步+BOSS额外0.015低频脉冲)；变换顺序translate→rotate→scale→translate-back以脚底为中心；纯渲染层改动零机制依赖（v0.9.2）
- D-057: P6.5 GDD美术合规——用户截图反馈"这不是我们的美术方案"，对照GDD Ch7(低多边形立体主义)进行合规修正：(1)6张瓦片纹理重生成(暖灰米黄基底+几何色块拼贴,512×512)替换原暗黑纹理；(2)RenderConfig.lua COLORS色板全面重写(BG_DARK{58,54,48}/TILE_ACTIVE{165,155,138}/新增PANEL_BG/PANEL_BORDER/PANEL_ACCENT暖金色系)；(3)CommandPanel.lua新增3个几何路径工具(chamferedRect斜切矩形/diamondPath菱形/hexagonPath六边形)+面板底色→斜切上角+菱形分隔装饰+头像圆形→菱形+功能按钮圆形→六边形+全部颜色引用RC.COLORS（v0.9.3-P6.5）
- D-058: 兵种智能AI升级——攻击范围整体提升(assault 30→45/ranged 80→120等)+寻敌倍率从2.5提升到5.0+追击全速+波间保留存活单位位置(_refreshAndReinforce替代清空重建)+无敌人巡逻行为(向最近活跃臂60%前线缓速移动PATROL_SPEED_MULT=0.25)（v0.9.3-smartAI）
- D-059: 美术精细化——移除AI纹理平铺(nvgImagePattern条纹伪影)+改为程序化NanoVG几何绘制(checkerboard棋盘格+geometricDecor几何装饰+innerShadow四侧内阴影)+臂廊过渡渐变(armTransition 24px)+色组发光边缘(colorGroupEdge 3px实线+12px渐变)+BattleHUD 6处硬编码深海蓝→RC.COLORS暖灰色板统一（v0.9.4-artPolish）
- D-060: 纹理+NanoVG双管齐下+围墙——恢复6套v2纹理(center/analysts/diplomats/explorers/sentinels/locked)使用nvgImagePattern拉伸填充(pattern size=region size不平铺)替代纯程序化棋盘格；NanoVG特效作为叠加层(内阴影/过渡渐变/色组边缘/网格)保留；新增drawWalls()十字地图外围12段围墙+4角连接组(低多边形石墙8px高,暖灰石色95,88,75)（v0.9.5-textureWall）
- D-061: 游戏/UI区域分离——nvgScissor裁剪游戏画面到面板上方区域，底部CommandPanel不被地图内容遮挡；main.lua BattleCanvas:Render中地图渲染前nvgIntersectScissor(0,0,W,gameAreaH)（v0.9.6-uxPolish）
- D-062: 摄影机缩放——CrossMapRenderer新增zoom状态(默认1.5x)+applyZoom()/setZoom()/getZoom() API；滚轮MouseWheel事件+双指pinch缩放；缩放范围0.8x-3.0x；缩放以视口中心为锚点(zoom-to-center)（v0.9.6-uxPolish）
- D-063: 战争迷雾——CrossMapRenderer drawFog()对locked方向臂绘制云雾覆盖：多层NanoVG半透圆模拟云团+nvgGlobalAlpha 0.6+浅灰色{180,175,165}；已开启方向不绘制迷雾（v0.9.6-uxPolish）
- D-064: 怪物出生动画——battlefield.lua _spawnEnemies添加_spawnTimer/_spawnDuration(普通0.4s/BOSS 0.6s)；出生期间跳过移动和被攻击；UnitRenderer drawUnit添加spawnAlpha线性淡入+spawnScale easeOutBack(s=1.70158)从0.3→1.0弹出；变换以脚底中心为原点（v0.9.6-uxPolish）
- D-065: 拖动选兵部署——main.lua新增unitDrag_状态机：按下时CP.hitTest预检测quickbar命中→拖拽阈值触发→菱形指示器(MBTI色组颜色+代码文字+连线+准心)→释放在地图区域deployUnit+Toast+SFX，释放在面板区域取消；前向声明模式解决LSP forward-ref问题（v0.9.6-uxPolish）
- D-066: 纹理瓦片集最终方案——v0.9.7首次尝试30张纹理(v1+v2混合)色差严重；v0.9.8误解用户意图回退拉伸；v0.9.10正确修复：用户明确要求瓦片铺设，根因是v1暗色纹理混入v2暖色池，修复方案=仅保留16张v2暖色纹理(6组)+加权哈希(BASE_WEIGHT=70%基础/30%变体)+逐格36×36无CLUSTER
- D-067: 摄影机缩放改为连续平滑——用户反馈v0.9.6缩放"只有几个栏位"(离散步进)，改为targetZoom+指数衰减插值(1-exp(-ZOOM_SPEED*dt))+乘法步进curZoom*(1+wheel*0.12)；范围0.8x-3.0x不变；焦点追踪保持缩放中心稳定（v0.9.9-rtsSelect）
- D-068: RTS框选替代拖拽部署——用户反馈v0.9.6的unitDrag_(长按快捷栏拖拽)理解有误，真正需求是RTS矩形框选；因拖拽同时用于画面平移，添加右上角切换按钮selectMode_进入框选模式；框选流程=拖拽矩形→computeBoxSelection选兵→点击目标位置→moveUnits按ID移动；moveUnits是新API(battlefield.lua+MA包装)，按个体ID而非类型调兵支持混编（v0.9.9-rtsSelect）
- D-069: 寻路约束三函数——isInCrossLogic(十字区域判定)+clampToCross(最近合法位置)+avoidCrystal(径向推出水晶碰撞区CRYSTAL_AVOID_R=46)；应用于deploy/chase/wander三种移动防止越界和穿晶（v0.9.12-bugfix6）
- D-070: 怪物分批出生——SPAWN_STAGGER=0.15s，dirSpawnCount按方向计数，每个怪物_spawnDelay=序号×0.15s(BOSS=0)，延迟期不渲染/不移动/不可被攻击；视觉效果为各方向怪物鱼贯而出（v0.9.12-bugfix6）
- D-071: 战争迷雾视觉修复——用户反馈"暗色砖块≠迷雾"；根因：drawArm()锁定分支使用locked暗色纹理+重内阴影(depth=22,alpha=75)+暗角叠加→视觉效果像暗砖而非雾；修复：锁定臂使用该方向正常色组纹理(DIR_TO_TEX映射)+标准特效，迷雾效果完全交给drawFog()；增强drawCloudBlob()双层云团(内核浓雾+外晕扩散)+drawArmFog()半透底色层+6朵云/臂(原4朵)+opacity 180→220；移除locked纹理池(TEX_POOLS.locked删除)（v0.9.11-fogFix）
- D-076: BUG-9迷雾云团溢出修复——drawArmFog()的drawCloudBlob子调用含drift漂移动画+1.25×扩大因子，无scissor裁剪导致云团飘出臂边界；修复=nvgIntersectScissor(arm区域)包裹整个函数（v0.9.16-bugfix8）
- D-077: BUG-10脑雾遮盖中心房间修复——三方向锁定时脑雾从三侧合围遮盖水晶和单位,根因:臂区域(arm)紧贴中心边缘(零间距)+入口云团87%位置仅26px+drift漂移+1.25×扩大→视觉侵入中心;修复三重防御:(1)scissor裁剪区中心侧缩进FOG_CENTER_MARGIN=25px(north底/south顶/west右/east左),(2)入口云团位置87%→80%远离中心14px,(3)入口云团尺寸缩小(0.65→0.55/0.22→0.18)+透明度降低(0.75→0.65)（v0.9.17-bugfix9）
- D-078: BUG-11脑雾云团漂移散开修复——drawCloudBlob动画参数全面削减：driftX振幅6→1.2(频率0.3→0.15)/driftY振幅4→0.8(频率0.2→0.1)；breathAlpha呼吸范围78%-100%→93%-100%；膨胀因子1.25→1.15；纹理旋转速度0.05→0.008；云团从±6px游移改为±1.2px微动，视觉稳定覆盖（v0.9.18-bugfix10）
- D-079: BUG-12方向臂纹理拉伸感修复——用户反馈"一张图拉长"；根因：色组纹理(analysts紫/diplomats绿/sentinels蓝/explorers黄)有大面积几何图案(三角/菱形/花瓣)，压缩到36×36瓦片后视觉上像拉伸的单张图；修复：drawArm()两个分支(active/locked)的fillWithTiles从色组纹理texKey改为"center"统一石材底+叠加nvgFillColor色组半透明色调(gc alpha=38)保留方向辨识度（v0.9.19-bugfix11）
- D-081: P0-A视觉反馈系统——新建VFXRenderer.lua独立于BattleFX.lua，四种对象池：projectiles_(弹道投射物从攻击者飞向目标)、dmgNumbers_(伤害数字弹出上飘淡出)、killBursts_(击杀粒子12方向碎片+缩放环)、blockMarkers_(移动阻挡红X+圆圈淡出)；main.lua通过MA事件接线combatHitDetail/enemyDeath/moveBlocked；增强死亡动画deathAnim改为碎片飞散（v0.9.23）
- D-082: P0-B怪潮感重写——刷怪公式从8+floor(wave/20)改为floor(sqrt(wave)×2)+1(平方根增长：波1=3/波10=7/波25=11/波40=13)；同方向多波次同时刷怪(activeDirections全部参与Round-Robin)；配合SPAWN_STAGGER=0.15s分批入场（v0.9.23）
- D-083: P0-C单位AI修复——C1:tank拦截(寻敌优先最近水晶的敌人而非最近自己的)+C2:healer跟随(最低HP友军+保持healRange/2距离)+C3:移动阻挡反馈(deployUnit/moveUnits返回clamped→moveBlocked事件→VFX红X+SFX)+C4:坦克阻挡数(tankBlockCounts预计算+maxBlock=3限制单tank被攻击数)（v0.9.23）
- D-084: support跟随最近友军——support定位改为跟随最近非support友军(保持auraRange/2距离)，确保光环覆盖前线而非聚堆（v0.9.23）
- D-085: P1-A天赋深化——config.lua新增7个机制类天赋(R08棘刺反甲/R09E闪避/N11减速光环/E05暴击风暴/E06共鸣波动重做/N12治疗强化/R10护盾)，talent.lua新增specialState缓存层(thornReflect/dodgeChance/slowAura/critStorm/resonanceWave/healBoost/shield)+对应查询API；battlefield.lua战斗逻辑7处集成(反伤/闪避/减速/暴击/共鸣/治疗/护盾)（v0.9.24）
- D-086: P1-B水晶HP增强——CrystalRenderer.lua重写HP条为10段式分段显示+4阶段渐变色(健康绿→警告黄→危险橙→濒危红)+受击震动getShakeOffset()+低HP危险晕影drawDangerVignette()；main.lua集成震动偏移叠加+晕影绘制（v0.9.24）
- D-087: P1-C水晶近距回血光环——battlefield.lua新增CRYSTAL_HEAL_RADIUS=60+CRYSTAL_HEAL_RATE=0.02(maxHP×2%/s)，距水晶中心<60逻辑像素的友军被动回复+每秒绿色"+N"飘字；CrystalRenderer.lua绘制绿色径向渐变光环+脉冲边缘线；getCrystal()返回healRadius供渲染层使用（v0.9.24）
- D-088: P2-A升级视觉反馈——UnitRenderer.lua升级动画三要素：放大闪白(scale 1.5×+白色叠加0.5s)、出生动画(easeOutBack缩放0→1)、文字提示("Lv.X UP!"黄色飘字上浮淡出)；BattleFX.lua levelUpPulse双环+扫光保留（v0.9.25）
- D-089: P2-B人格水晶美化——CrystalRenderer.lua四层特效叠加：符文环(旋转六芒星+符文字符环绕)、治愈粒子(绿色上浮粒子池12个+sin波水平漂移)、冲击波(受击时圆环扩散淡出)、地面裂纹(HP<50%时程序化径向裂纹+阶段性扩展)；与P1-B分段HP条共存（v0.9.25）
- D-090: P3-A战斗面板重做——CommandPanel.lua底部面板重写：左侧2×8头像网格改为带数量badge+HP条的角色卡片、职能图标(assault剑/tank盾/ranged弓/healer杖/support光环/special星)叠加在头像右下角、选中态蓝色边框+脉冲；BattleHUD.lua顶部信息条增加兵种存活数统计（v0.9.25）
- D-091: P3-B云存档+结算+分享——main.lua SETTLEMENT状态重写：clientCloud BatchGet("best_wave","best_kills","best_mbti")→本地比较→BatchSet更新最佳记录(SetInt创建iscore排行键)→GetRankList("best_wave",0,5)拉取Top5→GetUserNickname解析昵称→UI渲染排行榜列表；GAME_OVER→SETTLEMENT自动过渡2s；分享按钮占位（v0.9.25）
- D-092: P3-C数值平衡验算——numerical.lua getEnemyDPS()公式从waveMult×0.6改为sqrt(waveMult)×0.6，压平后期敌方DPS指数增长；波20 DPS从≈42降至≈24，波40从≈180降至≈50；玩家天赋乘法叠加仍可无限成长，敌方增速被根号压制确保前40波可控（v0.9.25）
- D-093: CC控制效果视觉标记——UnitRenderer.lua drawUnit()插入~70行NanoVG代码(位于闪白叠加层之后、fidget之前)，三种CC效果仅影响玩家单位(isPlayer)：减速(_slowTimer)=脚下蓝色冰霜椭圆环nvgEllipse+蓝色半透叠加全身；魅惑(_charmTimer)=粉色半透叠加+头顶浮动爱心♥(sin波上下动画)；叛变(_controlTimer)=紫色半透叠加+头顶旋转旋涡nvgArc双段弧；CC字段从battlefield.lua通过MechanismAdapter引用透传(无新API)；同时修复talent.lua M.reset()缺少7个P1-A specialState字段(frostNovaStacks等)导致hasFrostNova nil崩溃（v0.9.26）
- D-094: 新手引导系统——Tutorial.lua独立模块7步嵌入式引导(W1×3+W2×2+W3×2)，首次游玩检测tutorial_done.flag(File API)，NanoVG L10.7暗底面板+金色边框+脉冲箭头，main.lua 9处集成钩子(Start/GAME_INIT/DEPLOY/QUIZ/BATTLE/NanoVGRender/Update/handleMapTap/handlePanelTap)（v0.9.27）
- D-095: 底部面板UI优化四项——(1)16头像间距优化(PANEL_H/QUICKBAR_ROW_H/CELL_GAP增大+level badge/alive count紧凑信息替代"Lv1 ×1"长文本+MBTI代码标签)；(2)小地图支持拖动(minimapDrag_状态+连续视口更新)；(3)人格详情面板(drawDetailPanel左立绘+右数值6行+buff高亮)；(4)SAFE_BOTTOM底部安全区+最小PANEL_H clamp防iPad等宽屏截断（v0.9.28）
- D-080: 走廊门框+木桩门程序化重写——用户反馈"门这里的贴图还是很丑"，参考元气骑士roguelike关卡门设计；(1)drawColorGroupEdge(3px薄线+12px渐变)→drawCorridorWalls(8px厚石墙base+3px色组色带+1px高光线)；(2)新增drawDoorFrame(14×10石柱+线性渐变3D效果+暗色描边+45°菱形宝石装饰+辉光+横梁)；(3)drawArm重写为共通层(瓦片+网格+阴影+过渡)+激活态专属层(走廊暗化+石墙+门框)，锁定臂由迷雾覆盖不穿透；(4)drawStakes移除stake_gate.png纹理拉伸(正面视角木门框在俯视角完全不对)→统一drawSingleStake逐根绘制+升起状态添加4px暖灰棕横梁(nvgRoundedRect+高光)连接木桩形成栅栏门（v0.9.22-doorRedesign）
- D-073: Lua local function前向引用修复——v0.9.13新增的drawWallTorches/decorHash/drawGroundDecor三个local function定义在CMR.draw()之后(行1085-1207)但被CMR.draw()内部调用(行792/810/936)，Lua要求local function必须在调用之前定义否则运行时为nil；修复方式=将三函数移到CMR.draw()之前(行770区域)；写入避雷清单强制执行（v0.9.14-bugfix7）
- D-072: AI美术素材全面集成——6张低多边形立体主义风格素材(fog_cloud 256×256紫色云团/wall_tile 128×128中世纪石砖/wall_torch 86×128火把/stake_gate 128×86木桩门/personality_crystal 128×128紫蓝水晶/ground_decor 256×256裂纹石子符文苔藓)全部通过nvgCreateImage懒加载+nvgImagePattern渲染，artHandles_集中管理；drawCloudBlob纹理替换渐变圆+drawWallSegment石砖贴图+drawWallTorches火把点缀+drawStakes木桩门纹理+CrystalRenderer水晶素材+decorHash确定性散布(15%密度+4子类型+4旋转)+drawGroundDecor四象限纹理采样L1.5层渲染（v0.9.13-artAssets）
- D-074: BUG-7脑雾区域禁入——新增isInLockedArm(lx,ly)检测坐标是否在锁定方向臂+clampToUnlockedArea(lx,ly)钳位到解锁区域；五处约束点(deployUnit/moveUnits/Section1-deploying/Section3-chase/Section3-wander)全部从clampToCross替换为clampToUnlockedArea；M.isInLockedArm导出供渲染层视觉反馈（v0.9.15-combatAI）
- D-096: 存档系统双写策略——save_manager.lua同时写入本地文件(File API sync)和云端(clientCloud async)；本地写失败不影响云端，云端失败不影响本地；两路独立互不阻塞（v0.9.39）
- D-097: 存档择优加载——loadGame从本地和云端同时读取，比较progressScore(wave×10000+min(kills,9999))选择进度更高的存档；云端不可用时fallback本地；本地也没有则返回无存档（v0.9.39）
- D-098: 存档防降级保护——云端写入前先读取现有云端数据，若现有progressScore≥新progressScore则跳过写入，防止低进度覆盖高进度(多设备场景)（v0.9.39）
- D-099: 存档时机为WAVE_CLEAR——波次清除时自动存档(无敌人状态数据干净)；新游戏时deleteSave清除旧存档；4个子系统(battlefield/personality/quiz/talent)各自实现serialize/deserialize（v0.9.39）
- D-100: 存档clone过滤——battlefield.serialize排除_cloneTimer临时克隆单位(E04天赋创建)，仅保存永久单位；单位存储lx/ly逻辑坐标，加载时通过logicToScreen重算屏幕坐标（v0.9.39）
- D-101: 加载后RegisterBattleEvents——loadGame callback顶部调用RegisterBattleEvents()确保事件注册(波次清除/答题/天赋等)不因跳过新游戏路径而遗漏；isLoadingGame_标志分支GAME_INIT新游戏vs加载游戏（v0.9.39）
- D-102: 暂停系统设计——暂停按钮放左上角x=60(DevPanel右侧)而非右上角(TapTap安全区)；L13渲染暂停按钮+L14全屏遮罩；paused_时HandleUpdate仅保留BGM.update+输入处理跳过所有游戏逻辑；离开MAP_INTERACT_STATES自动清除暂停；点任意位置恢复（v0.9.40）
- D-103: 分享引导设计——screen_gameover和screen_settlement顶部右上角UI.Panel气泡(position=absolute top=8 right=8)，↗箭头+三行文字"点击右上角「···」分享叫朋友来守护人格水晶"指向小程序系统按钮（v0.9.40）
- D-104: 失败/通关清档——GAME_OVER onEnter和SETTLEMENT isVictory时调用MA.deleteSave()删除存档，Roguelike每局独立不允许继续游戏（v0.9.40）
- D-075: BUG-8怪物仇恨追击重写——三常量(ENEMY_AGGRO_RANGE=80索敌半径/ENEMY_LEASH_RANGE=140牵绳距离/ENEMY_CHASE_SPEED_MULT=0.8追击速度倍率)；Section2敌人移动重写(leash距离检查→清除target+active search最近玩家单位within aggro range→chase追击移向target+fallback向水晶行军)；Section3玩家战斗重写(deploying单位被动参战：被攻击时反击但不主动索敌，state保持deploying以便Section1继续移动，击杀后继续deploying而非idle)（v0.9.15-combatAI）
- D-105: 代码拆分——InputHandler.lua模块化抽取（main.lua→rendering/InputHandler.lua）——672行输入处理逻辑抽取：HandleMapInput/HandlePanelInput/HandleKeyboard/HandleMouseWheel/HandlePinch/HandleTouchBegin/HandleMultiGesture/HandleTouchEnd+框选状态(selectMode_/boxSelect_/selectedUnitIds_)+拖拽状态(cameraDrag_/minimapDrag_)；init(G)共享可变状态表模式与UIScreens.lua一致（v0.9.45）
- D-106: 代码拆分——enemy_ai.lua模块化抽取（battlefield.lua→systems/enemy_ai.lua）——371行敌方AI逻辑抽取：updateEnemyMovement()/updateEnemyAttack()/handleEnemyCrystalSiege()/handleBossPhase2()四个导出函数；state table delegation模式(接收battlefield.lua局部变量包)；18个常量本地别名实现零调用点修改（v0.9.45）
- D-107: 代码拆分——player_combat.lua模块化抽取（battlefield.lua→systems/player_combat.lua）——424行玩家战斗逻辑抽取：updatePlayerCombat()/updatePlayerMovement()/handlePlayerHealing()/handlePlayerSpecials()四个导出+createUnit内部helper(去重~40字段单位创建表)；state table delegation模式同enemy_ai；18个常量本地别名（v0.9.45）
- D-109: 数值平衡重构五项改动——(1)HP/DPS乘数：getWaveMultiplier()从分段函数(波40=576×)改为多项式1.0+(wave-1)×0.15+(wave/10)^2.2×0.5(波40≈27×)；(2)数量乘数：_getWaveMult()从分段阶梯(1.0-3.5)改为对数2.0+log(1+wave×0.05)×1.5(基数2.0补偿WAVE_TABLE低基数)；(3)呼吸波：BOSS后首波(波6/11/16/21/26/31/36)数量×0.65，放在_getWaveData()层不影响HP/DPS；(4)波间回血+水晶HP缩放：startNextWave()普通波后5%maxHP/BOSS波后12%maxHP回血+每5波maxHP×1.10复利缩放；(5)BOSS_HP_MULT从{6,8,10,10,8,6,5,5}降至{5,6,7,7,6,5,4,4}配合HP乘数下调（v0.9.46）
- D-108: 代码拆分效果总结——main.lua 2652→1196行(-55%)/battlefield.lua 3248→2746行(-15%)；5个拆分目标完成4个(UIScreens/InputHandler/enemy_ai/player_combat)；GameStates.lua拆分在先前会话标记完成但文件未持久化(find+grep验证零痕迹)，因main.lua已降至1196行(低于1500阈值)不再重执行，标记为未来优化项（v0.9.45）
- D-046: 渲染层重写P1骨架完成——新建rendering/目录，3个新模块：RenderConfig.lua(视觉常量，十字地图CENTER=160/ARM_W=120/ARM_L=200、四色组颜色+方向映射、单位/水晶/特效/木桩参数)、SpriteCache.lua(预加载43张角色立绘到ImageCache)、MechanismAdapter.lua(统一API门面+stub兜底getCrystal/getActiveDirections/deployUnit/getCrossMap+内部事件总线+坐标映射mechanismToMapXY+renderSubState管理)；main.lua重写(所有机制调用走MA.*解耦、BattleCanvas临时保留圆形渲染待P2升级为精灵)（v0.7.0-P1）

## 活跃系统契约
| 契约 | 文件 | 状态 |
|------|------|------|

## 避雷清单
> 踩过的坑，永不再犯。本章节不计入行数上限，严禁压缩/精简。
- **TodoWrite 必须前置创建，包含完整工作流**。收到任务后第一个动作就是用 TodoWrite 创建 DEV + POST-1/2/3 条目。POST 是记忆存活的唯一入口，跳过 POST = 记忆断裂。
- **POST 条目禁止删除，只能判定跳过并标注理由**。不做判定就跳过 = 违规。

## TodoWrite 前置模板
> 本章节不计入行数上限，严禁压缩/精简。

收到非纯讨论任务后，第一个动作用 TodoWrite 创建：

```
TodoWrite([
  { content: "DEV: [具体任务]", status: "in_progress" },
  { content: "POST-1 更新记忆：CLAUDE.md + memory-index.md + persona.md", status: "pending" },
  { content: "POST-2 持久化：versions.md + git commit", status: "pending" },
  { content: "POST-3 同步随行记忆：.agent/memory-runtime/", status: "pending" }
])
```

**强制判定**：每个 POST 步骤执行时必须做"执行/跳过"判定，跳过需标注理由。禁止直接删除 POST 条目。

## 最近变更
- v0.9.47.2-self-promo-guide: **通用TapTap自荐帖撰写指南**——docs/自荐帖撰写指南.md(25KB,8章+3附录)：分析8篇真实自荐帖案例(3篇优秀+3篇中等+2篇待改进)提炼成功模式和常见陷阱；结合MDA/SDT/15维品质评估框架，输出7段式黄金结构(Hook开场→灵魂陈述→核心体验→记忆锚点→内容概览→社交证明→收束)；含截图指南(3-6张横屏/4-8张竖屏+标注要求)+文风要求(第一人称+口语化+禁用空洞形容词)+AI协作工作流(5步骤：素材收集→结构生成→截图配置→润色校对→发布优化)；同步部署为跨项目skill(.agent/skills/forum-self-recommendation/SKILL.md)；纯文档交付无代码变更
- v0.9.46-balance: **数值平衡重构五项改动**——(1)numerical.lua getWaveMultiplier()从分段函数改为多项式`1.0+(wave-1)*0.15+(wave/10)^2.2*0.5`(波40≈27×取代旧576×)；(2)battlefield.lua _getWaveMult()从分段阶梯改为对数`2.0+log(1+wave*0.05)*1.5`(基数2.0,波40≈3.36)；(3)_getWaveData()呼吸波(BOSS后首波×0.65)；(4)startNextWave()波间回血(普通5%/BOSS 12%maxHP)+水晶HP缩放(每5波maxHP×1.10复利)；(5)config.lua BOSS_HP_MULT降低{5,6,7,7,6,5,4,4}；基于docs/数值分析报告.md三份手册诊断结论实施；存档兼容(crystal.hp/maxHp已在serialize/deserialize中)；构建通过
- v0.9.45-code-split: **代码模块化拆分完成(4/5)**——main.lua(2652→1196行,-55%)+battlefield.lua(3248→2746行,-15%)；新增4个模块：rendering/UIScreens.lua(847行,14个UI屏幕创建函数)+rendering/InputHandler.lua(672行,8个输入处理函数+框选/拖拽状态)+systems/enemy_ai.lua(371行,4个敌方AI函数)+systems/player_combat.lua(424行,4个玩家战斗函数+createUnit helper)；模式=`local M={}`+`return M`+共享状态表(G表或state table delegation)+本地常量别名；GameStates.lua拆分未持久化(先前会话标记完成但find+grep确认文件不存在)标记为未来优化项；构建通过0 LSP错误
- v0.9.44.5-uiscreens-extract: **UI屏幕创建函数模块化抽取**——main.lua(~2652行→~1830行,-822行)中14个UI屏幕创建函数抽取到新模块scripts/rendering/UIScreens.lua(847行)；采用`local M={}`/`return M`模块模式+共享可变状态表G(paused/uiRoot/isLoadingGame/endlessMode)；UIScreens.init(gameState)接收G表直接引用；14个导出函数(init/applyVolumeSettings/CreateSettingsContent/CreatePauseMenu/CreateTitleSettingsOverlay/CreateTitleScreen/CreateQuizScreen/CreateDeployScreen/CreateBattleHUD/CreateWaveClearOverlay/CreateTalentScreen/CreateGameOverScreen/CreateSettlementScreen/ShowScreens)；main.lua Start()改为UIScreens.init(G)+逐个Create*()调用+8处ShowScreens→UIScreens.ShowScreens+1处applyVolumeSettings→UIScreens.applyVolumeSettings；纯机械搬迁无逻辑变更；构建通过0 LSP错误
- v0.9.40-ux-polish: **UX三项打磨**——(1)结尾分享引导：screen_gameover和screen_settlement顶部右上角添加UI.Panel分享气泡(↗箭头+「点击右上角···分享叫朋友来守护人格水晶」三行文字，position=absolute top=8 right=8指向小程序系统按钮)；(2)暂停系统：BattleCanvas L13暂停按钮(左上角x=60 DevPanel右侧,32×22圆角矩形"| |",仅BATTLE/WAVE_CLEAR/DEPLOY状态显示)+L14暂停遮罩(全屏黑色alpha=160+"已暂停"+点击恢复提示)；HandleMapInput暂停hitTest(点任意位置恢复/点按钮暂停)+HandleUpdate paused_跳过游戏逻辑(仅保留BGM.update+输入处理)；离开MAP_INTERACT_STATES自动清除暂停；paused_前向声明(line~37修复LSP forward-ref)；(3)失败清档：GAME_OVER onEnter调用MA.deleteSave()删除存档(死亡不能继续游戏)；SETTLEMENT isVictory时同样deleteSave()清档(通关也重新开始)；(4)BattleHUD单位数移位：兵力计数从右上角(NVG_ALIGN_RIGHT rightX)移到HP条右侧(NVG_ALIGN_LEFT countX=hpX+hpBarW+10)避开TapTap安全区。4文件修改(main.lua+BattleHUD.lua)构建通过
- v0.9.39-save-system: **存档系统完整实现**——(1)新建save_manager.lua核心模块(~250行)：双写策略(File API sync本地+clientCloud async云端独立写入)、择优加载(loadGame同时读local+cloud比较progressScore取高)、防降级保护(云端写前读现有数据progressScore≥新值则跳过)、progressScore公式wave×10000+min(kills,9999)；(2)4个子系统serialize/deserialize(battlefield.lua排除_cloneTimer克隆+lx/ly逻辑坐标存储/personality.lua exp+levels/quiz.lua questionHistory+currentRound/talent.lua selectedTalents+multCache重建)；(3)MechanismAdapter.lua新增saveGame/loadGame/hasSave/deleteSave/restoreFromSave五个API；(4)main.lua集成：标题屏"继续游戏"按钮(hasSave检测)+GAME_INIT isLoadingGame_分支(新游戏deleteSave+resetGame vs loadGame callback内RegisterBattleEvents+restoreFromSave)+WAVE_CLEAR自动存档；(5)DevPanel.lua新增SAVE/LOAD/DEL_SAVE三按钮第二行+main.lua action handler接线；8文件修改构建通过
- v0.9.38-tutorial-bgm: **教程文本修复+战斗BGM更新**——(1)Tutorial.lua教程首步subText「点击地图上的「开始战斗」」→「点击地图任意位置开始」(与v0.9.34实际UX一致,不再有"开始战斗"按钮)；注释同步更新。(2)战斗BGM替换：AI生成中世纪管弦风格曲目bgm_battle.ogg(3.2分钟,战鼓+鲁特琴+史诗管弦,instrumental)替换旧music_1776020281171.ogg；BGMManager.lua TRACKS.battle路径更新；构建通过
- v0.9.37-phase2-alive: **活人感Phase2三项扩展**——(1)打哈欠yawn：UnitRenderer.lua新增idleSince_[uid]每帧跟踪idle时长，超过IDLE_THRESHOLD=8s后每帧CHANCE=0.001概率触发"yawn" fidget(DUR=1.2s SCALE_Y=1.08垂直拉伸+TILT_ANGLE=3°后仰)；(2)BOSS出场微颤：bossAppearTimer_全局计时器，由main.lua bossSpawned事件触发triggerBossAppear()，所有单位高频水平振荡sin(animTime_×80+uid×7)×AMP=2.5+垂直回弹RECOIL=1.5，DUR=0.35s；(3)同色组对视：checkMutualGaze(units)每6s(gazeAccum_)按RC.MBTI_TO_GROUP色组分桶，桶内找距离<DIST_THRESHOLD=60px最近对，双向触发±4°"gaze" fidget DUR=1.0s；RenderConfig.lua新增3个配置块RC.IDLE.YAWN/BOSS_APPEAR/MUTUAL_GAZE；main.lua接线bossSpawned→triggerBossAppear+drawAll前调checkMutualGaze；构建通过
- v0.9.36-soulburn-fix: **E03灵魂燃烧递减衰减**——applySoulBurn公式从`stacks×crystal.maxHp×0.05`改为`stacks×crystal.hp×0.05`（基于当前HP而非最大HP）；用户反馈maxHP体感不好（恒定伤害无论剩余HP多少），改为当前HP后递减衰减（血越少扣越少，理论上永远不会被灵魂燃烧杀死）；battlefield.lua单行公式修改+注释更新+日志格式调整；构建通过
- v0.9.35-crystal-entity: **水晶实体化**——水晶从"碰1格HP"变为MOBA式可攻击实体(BASE_HP=800)：(1)Section4重写MOBA围攻(_siegingCrystal标志+停止移动+DPS×interval连续伤害+ENEMY_CRYSTAL_ATK_INTERVAL=0.5s)；(2)Section4.5新增水晶自卫攻击(CRYSTAL_ATK_DPS=8/INTERVAL=1.0s/RANGE=60px/single-target nearest sieging enemy)；(3)特殊敌人水晶交互(IMSB自爆=IMSB_CRYSTAL_DAMAGE=100/FUCK 0.25s高频/MONK berserk时DPS×2/SHIT远程固定15伤害DEAD_CRYSTAL_DAMAGE)；(4)applySoulBurn百分比公式(stacks×maxHp×0.05替代stacks×0.5)；(5)counterattack guard(_siegingCrystal→skip counterattack)+movement guard(sieging→skip movement)；(6)BOSS summon字段初始化(_summonTimer/_summonCount)；(7)天赋数值HP 10→800换算(config.lua N09 1→80/R05 0.5→8/R07 0.03→0.30/talent.lua getBerserkBonus missingHP→missingPct×0.30)；(8)渲染层视觉(RenderConfig PROJ_CRYSTAL冰蓝/VFXRenderer crystal角色色/MechanismAdapter getCrystal()扩展atkTimer+atkTargetX/Y/CrystalRenderer充能辉光+攻击光线)；7文件修改构建通过
- v0.9.34-ux-fix: **开始战斗UX+水晶HP条连续化**——(1)DEV-1 DEPLOY状态点击地图任意位置开始战斗：移除hitStartBattleText()hitbox检测函数，改为MA.getRenderSubState()=="DEPLOY" and not isInPanel()反向判断，浮空提示简化为"- 点击开始 -"(fontSize 16)；(2)DEV-2水晶HP条从P1-B 10段式改为连续渐变条：CR.drawHP()重写为单条nvgRoundedRect(fillW=totalW×hpRatio)+三阶段颜色(>50%绿80,200,120/25-50%黄橙渐变/≤25%红240,60,60)+顶部高光+受伤闪红叠加+抖动+外框描边；移除segBreakAnim_/lastSegCount_分段动画死代码
- v0.9.33-title-ui: **标题UI精简**——用户反馈标题面板"分布不太好"，CreateTitleScreen去掉九宫格PANEL_GEM边框面板+去掉18字标语("答题升级人格·兵种自动作战·无限生存挑战")+Logo艺术字放大2.5倍(height 65→162)+整体下移200px(marginTop 60→260)；移除ns=RC.NINE_SLICE.PANEL_GEM引用；简化为裸Logo+开始按钮两层结构；确认当前无中途存档/继续游戏机制(Roguelike每局重开设计)；构建通过
- v0.9.32-ui-simplify: **九宫格UI素材简化**——用户反馈A组AI生成华丽宝石/水晶边框素材"太繁杂"，切换到B组预制简洁素材；RenderConfig.lua NINE_SLICE表4个键替换：PANEL_GEM→ui_9s_panel_gold.png(slice 8)/PANEL_CRYSTAL→ui_9s_panel_stone.png(slice 8)/CARD_GEM→ui_9s_card_blue.png(slice 8)/BTN_GEM→ui_9s_btn_gold.png(slice 5)；main.lua 4处+OverlayTalentList.lua 1处+OverlayPersonality.lua 1处共6处padding 18→10匹配B组8px边框宽度；键名保持不变(PANEL_GEM/PANEL_CRYSTAL/CARD_GEM/BTN_GEM)仅素材路径+slice值替换，最小化变更范围
- v0.9.29-rebrand: **品牌重命名合规**——(1)游戏名从「MBTI大战SBTI」→「十六人格大战SBTI」：scripts/data/config.lua TITLE字段+scripts/GameConfig.lua注释+scripts/main.lua注释+UI标题文字+print Ready消息+docs/gdd/游戏概念.md标题/核心身份表+docs/gdd/标题与菜单.md+.project/project.json title字段+docs/persona.md项目足迹共7处；(2)16张MBTI士兵立绘用AI重绘：以每张原图为reference_image，低多边形立体主义风格神似形不似，四色组保留(绿=外交/紫=分析/蓝=哨兵/黄=探险)，批量生成后mv重命名替换assets/image/mbti_*.png；icon_url CDN历史路径无法改名不影响游戏内显示
- v0.9.28-panel-ui: **底部面板UI优化四项**——(1)DEV-1 16头像间距优化：RenderConfig.lua调整PANEL_H 190→230/844、QUICKBAR_ROW_H 30→38/390、CELL_GAP 3→5/390+CommandPanel.lua头像文本替换为level badge(右上圆形)+alive count(左下数字)+MBTI 4字母代码标签(HP条下方)；(2)DEV-2小地图拖动：main.lua新增minimapDrag_状态+按下检测hitTest minimap+拖拽连续视口更新CP.getMinimapNormPos()；(3)DEV-3人格详情面板：CommandPanel.lua新增getDetailRect()+drawDetailPanel(~176行,左侧SpriteCache立绘+右侧6行数据Name/Role/DPS/HP/Speed/Trait,金色高亮buff增幅)；(4)DEV-4分辨率适配：MINIMAP_W/H 100→85/390、FUNC_BTN_W 70→60/390+新增SAFE_BOTTOM=12/390底部安全区+RC.resolve()最小PANEL_H clamp(宽高比异常iPad等设备保护)
- v0.9.27-tutorial: **新手引导系统**——(1)新建Tutorial.lua独立模块(~320行)：7步嵌入式引导覆盖前3波(W1步骤1-3:观察水晶/认识兵种/首次部署+W2步骤4-5:答题引导/天赋选择+W3步骤6-7:框选调兵/自由战斗)；duration=nil需手动advance()推进(状态切换时)，delay字段延迟触发；NanoVG L10.7渲染层(暗底半透面板+金色边框+脉冲箭头指示器+步骤进度条)；首次游玩检测tutorial_done.flag本地文件(File API)；(2)main.lua 9处集成钩子：Start()初始化+GAME_INIT重置+DEPLOY/QUIZ/BATTLE onEnter自动advance+NanoVGRender L10.7绘制+Update计时+handleMapTap/handlePanelTap拦截未完成步骤；15维品质教程维度3.5→预期7.0
- v0.9.26-ccvfx: **CC控制效果视觉标记+talent bugfix**——(1)UnitRenderer.lua新增~70行CC视觉代码：减速=蓝色冰霜椭圆环脚下+蓝色半透叠加、魅惑=粉色半透叠加+头顶浮动爱心♥sin波动画、叛变=紫色半透叠加+头顶旋转双段弧旋涡；仅影响玩家单位isPlayer；CC字段(_slowTimer/_charmTimer/_controlTimer)从battlefield.lua通过MA引用透传无新API；(2)talent.lua bugfix: M.reset()缺少7个P1-A specialState字段(chainLightning/ironWallStacks/doubleShot/thornRatio/frostNovaStacks/soulReapStacks/soulReapEnergy)导致hasFrostNova()每帧128次nil崩溃
- v0.9.25-p2p3: **P2+P3品质提升全部完成（15维品质P1 7.8→P2P3预期8.3）**——(1)P2-A升级视觉反馈：UnitRenderer.lua放大闪白+出生easeOutBack+文字提示"Lv.X UP!"飘字；(2)P2-B水晶美化：CrystalRenderer.lua符文环+治愈粒子12个+冲击波+地面裂纹；(3)P3-A战斗面板重做：CommandPanel.lua角色卡片带数量badge+HP条+职能图标+选中脉冲；(4)P3-B云存档+结算：clientCloud BatchGet/BatchSet+GetRankList Top5+GetUserNickname昵称解析+排行榜UI；(5)P3-C数值平衡验算：getEnemyDPS从waveMult×0.6改为sqrt(waveMult)×0.6压平后期秒杀
- v0.9.24-p1abc: **P1-A/B/C品质三大系统完成（15维品质P0 7.2→P1预期7.8）**——(1)P1-A天赋深化：config.lua新增7个机制类天赋(R08棘刺反甲15%/R09闪避12%/N11减速光环20%/E05暴击风暴+25%crit/E06共鸣波动AOE/N12治疗强化+30%/R10护盾吸收200%atk)；talent.lua新增specialState_缓存层+7个查询API(getThornReflect/getDodgeChance/getSlowAura等)；battlefield.lua战斗循环7处集成(Section2敌人受伤→反甲反伤+闪避判定/Section2移动→减速光环/Section3玩家攻击→暴击风暴+共鸣波动AOE/Section2.6治疗→治疗强化/受伤→护盾吸收)。(2)P1-B水晶HP增强：CrystalRenderer.lua HP条重写10段式分段显示(每段=10%maxHP)+4阶段渐变色(>60%绿/>30%黄/>15%橙/红)+受击震动getShakeOffset()+低HP危险晕影drawDangerVignette(hpRatio<0.4时红色边缘渐变)；main.lua集成震动偏移叠加+晕影屏幕坐标绘制。(3)P1-C水晶近距回血光环：battlefield.lua CRYSTAL_HEAL_RADIUS=60+CRYSTAL_HEAL_RATE=0.02(maxHP×2%/s)友军被动回复+累积飘字(1s间隔绿色"+N")；CrystalRenderer.lua绿色径向渐变光环(1.2Hz脉冲)+边缘细线；getCrystal()返回healRadius
- v0.9.23-p0abc: **P0-A/B/C品质三大系统完成**——(1)P0-A VFXRenderer.lua新建(弹道投射物+伤害数字弹出+击杀粒子12碎片+移动阻挡红X四种对象池,独立于BattleFX)；(2)P0-B怪潮感重写(刷怪公式floor(sqrt(wave)×2)+1替代线性8+floor(wave/20),多方向同时刷怪activeDirections全参与Round-Robin)；(3)P0-C单位AI修复(C1:tank拦截优先最近水晶敌人,C2:healer/support跟随友军,C3:moveBlocked事件链battlefield→MA→main→VFX+SFX,C4:tankBlockCounts预计算maxBlock=3)；(4)增强死亡动画deathAnim碎片飞散；main.lua三事件接线combatHitDetail/enemyDeath/moveBlocked；15维品质5.98→预期7.2
- v0.9.22-qualityReview: **15维品质体检+发呆根因修正+数值诊断+skill创建**——(1)用户5条追问逐条回应：数值正面诊断(脆皮HP+30%/治疗效率0.7→0.85建议)、怪物增加需同步数值重算(count×4→个体HP/DPS降至50-60%)、发呆根因=SEXY魅惑4s+CTRL叛变3s+JOKER减速3s控制状态无视觉标记(非仅Tank AI)、game-quality-review skill创建；(2)15维品质体检写入待办与优化方案.md：加权总分5.98/10(代码8.5/性能8.0/视觉7.5最高,社交2.5/留存3.0/教程3.5最低),P0完成→7.2,P0+P1→7.8,P0-P3→8.3；(3)F11诊断增补控制效果作为发呆根因
- v0.9.22-todoAnalysis: **用户12条反馈全量诊断+竞品调研+执行方案**——联网搜索7款竞品(Vampire Survivors/明日方舟/元气骑士/Rogue Defense等)解决方案+全量代码实查(config.lua/battlefield.lua/UnitRenderer.lua/CommandPanel.lua/CrystalRenderer.lua)+输出docs/待办与优化方案.md(~500行)：F1-F12逐条代码定位诊断+竞品可搬运方案表+P0-P3四级执行方案(P0-A视觉反馈大补课/P0-B怪潮感/P0-C单位AI修复/P1-A天赋深化/P1-B水晶HP增强/P1-C水晶近距回血/P2升级反馈+水晶美化/P3面板重做+云存档+数值校验)+25项检查清单+代码影响矩阵
- v0.1.0: 项目初始化，部署记忆系统，确定游戏方向
- v0.2.0: 数值模型完成（40波），game-concept 定稿
- v0.3.0: 系统分解完成（14个系统），game-concept 全面更新为无限波次
- v0.4.0: S1 GDD完成，兵种体系重构（8→16人格，8→27敌人），等级上限Lv.3→Lv.5
- v0.5.0: MVP编码完成！7系统模块(config/state_machine/numerical/quiz/personality/talent/battlefield)+main.lua，NanoVG战场渲染+UI库全屏管理，构建通过零错误
- v0.5.1: 机制代码与GDD v0.4.0完全同步——config.lua重写(16兵种+27敌人+角色系统+40波次重新设计)、numerical.lua扩展Lv.0-5、personality.lua重写(MBTI双模式查询)、battlefield.lua出兵逻辑重构(角色天赋加成)；GameConfig.lua留待美术会话同步
- v0.6.0: **战斗框架重设计**——中央水晶防守+四方向+RTS调兵+波间1题；9状态机重写；S7/S3 GDD定稿；内容文档4份+双向同步规则
- v0.6.1: **角色名称标准化**——Option A官方名全量替换：config.lua(6 MBTI+21 SBTI名+ENFP/DIOR-S trait重设计)+GameConfig.lua(3处)+5份docs文档同步（troop-profiles/enemy-profiles/game-concept/rendering-design/numerical-model）；grep验证零残留
- v0.6.2: **渲染层设计全面定稿**——rendering-design.md从19/24推进到24/25确认；新增Ch7美术风格定义(低多边形立体主义)+Ch8 UI动效与5界面设计(QUIZ/TALENT_PICK/天赋列表/人格纵览/GameOver)；方向木桩机制定义；分级水晶受伤反馈；无框全身立绘+摇晃平移+立绘碰撞动画方案；新BGM生成(中世纪×现代,music_1776020281171.ogg)；底部指挥面板设计(小地图+快速选兵+功能按钮)取代传统卡牌托盘
- v0.6.5: **S4人格等级系统GDD定稿**——personality-level.md全新编写：维度驱动经验(选E→8种含E人格+1 exp)+PersonalityLevelUp事件(bundled levelUps+side+wave)+双模式getLevel(MBTI/维度侧)+等级Lv.0-5阈值表(0/1/3/6/10/15)+倍率输出(DPS×1.0-5.0/HP×1.0-3.0/数量1-4)+MBTI类型判定(平局规则)+升级节奏分析(C(4,k)匹配度)+0/4反面人格永远Lv.0+11个公共API+10个边界情况+3处现有代码差异(事件广播+事件监听+升级判定)；systems-index.md同步(MVP进度5/9)
- v0.6.6: **S5兵种系统GDD定稿**——troop-system.md全新编写：属性计算管线(四层乘法statsCache:baseDPS×人格等级mult×天赋mult→actualDPS×count=totalDPS)+实例管理(BattleUnit结构复用S7)+初始部署(16种全员Lv.0上阵,四色组方向分配)+6定位行为(assault追击/tank截击/ranged风筝/healer治疗/support光环/special独特)+行为状态机(idle→fighting/healing↔deploying)+动态更新(HP差值增策略)+9处现有代码差异+16个调优旋钮+10个边界情况；systems-index.md同步(MVP进度6/9)
- v0.6.7: **S6敌方系统GDD定稿**——enemy-system.md全新编写：4梯队体系(normal8/elite9/rare9/BOSS1)+波次缩放属性计算(HP×waveMult/DPS×waveMult×0.6)+waveStatsCache(28条每波缓存)+8类特殊行为(MVP仅基础AI+速度异常+BOSS双阶段)+BOSS双阶段战斗(Phase2 HP≤50%: speed×1.3/DPS×1.5/每8s召唤2小怪)+效果系统(6种StatusEffect+免疫规则)+9个公共API+12边界情况+25调优旋钮+实现清单；systems-index.md同步(MVP进度7/9)
- v0.6.4: **美术文档全量同步**——S1 game-state-machine/S7 battlefield-collision/systems-index/rendering-design四份GDD统一术语对齐rendering-design.md v0.6.2决策：卡牌托盘→底部指挥面板、点卡牌→地图直选兵种、圆形头像→无框全身立绘、deployUnit(unitId→typeId)；memory-index.md自身3处旧术语修复；game-concept.md已在先前会话完成同步；grep验证全量零残留（仅rendering-design历史记录保留1处"传统卡牌托盘被淘汰"）
- v0.6.8: **S8波次管理器GDD定稿**——wave-manager.md全新编写：波次编排(前40手工WAVE_TABLE+41+程序化无限生成tier比例衰变)+逐个生成机制(SpawnEntry队列+SPAWN_INTERVAL 0.4s×波段加速+Round-Robin方向分配)+方向渐进解锁4阶段(波1北/波6+随机侧整局固定/波11三方向/波16全开)+BOSS波处理(队尾+1.5s延迟+最近解锁方向)+波次清除双条件判定(队列清空+全灭)+7事件接口+8查询API+9边界情况+9调优旋钮+MVP三批分层+15验收标准；systems-index.md同步(MVP进度8/9)
- v0.6.9: **S9天赋系统GDD定稿（MVP 9/9全部完成！）**——talent-system.md全新编写：天赋池24个(10N+8R+6E)+每波加权随机3选1(P(N)66.7%/P(R)26.7%/P(E)6.7%)+同类加法异类乘法叠加规则+multCache架构(全局5维+角色2维+特殊2维)+8特殊天赋处理(即时N09/N10/E04+持续R05/E03+动态R06/R07/E06)+17查询API供S5/S7/S10/S11消费+等价增长模型1.12^(n-1)+9处现有代码差异+12边界情况+12调优旋钮+MVP三批分层+15验收标准；systems-index.md同步(MVP 9/9全部定稿)
- v0.7.0-P1.1: **机制层v0.6.0编码同步完成**——battlefield.lua完整重写(771行)：十字坐标系(crystal at origin(0,0), Y-down=南, X-right=东)+方向渐进解锁(波1北→6+随机侧→11三方向→16全开, randomSideChosen整局固定)+色组初始部署(analysts→北/diplomats→南/sentinels→西/explorers→东, 4MBTI/组90°扇形排列)+Lv.0不跳过(16种全员上阵)+deployUnit RTS(同类型全移+state=deploying+speed×1.5+spread排列)+多方向刷怪(Round-Robin活跃方向+BOSS从lastUnlockedDirection)+水晶碰撞(dist<CRYSTAL_R+UNIT_R=42→HP-1)+双坐标存储(lx/ly逻辑+x/y屏幕每帧sync)+logicToScreen映射(mapScale_适配屏幕)+后向兼容shim(getPlayerBase→crystal HP/getField→屏幕bounds)；Batch 1已随v0.7.0-P1提交(config.lua十字常量+state_machine.lua DEPLOY/QUIZ枚举+main.lua状态流重写)；构建通过LSP零错误
- v0.6.3: **S2数值引擎GDD定稿**——numerical-engine.md全新编写：四层乘法DPS模型(baseDPS×人格等级mult×天赋mult×兵数)+5段敌方缩放公式+BOSS HP倍率表(前重后轻)+人格等级Lv.0-5表格+16兵种匹配度升级节奏(二项分布C(4,k)=1/4/6/4/1)+天赋乘法规则+powHPG平衡指标+13个公共API规格+与旧numerical-model文档5处差异对照；systems-index.md同步(MVP进度4/9)
- v0.7.0-P3: **渲染层P3完成**——新建2个渲染模块：BattleFX.lua(~260行,5种特效对象池：hitFlash白色扩散圆+4星芒/deathAnim旋转菱形碎片+缩小淡出/levelUpPulse扩散环+内辉光+上升箭头/directionUnlock臂通道泛光+中心线高亮/screenShake衰减随机偏移)、BattleHUD.lua(~200行,NanoVG绘制顶部信息条：渐变背景+WAVE金字+水晶HP条三色渐变+八角图标+兵力计数；波次横幅大字动画scale-in→hold→fade-out；Toast底部胶囊自动消失)；main.lua集成(BattleCanvas.Render新增shake偏移到nvgTranslate+L7 BFX.draw地图空间+L8 HUD.draw屏幕空间，GAME_INIT添加BFX/HUD.reset，BATTLE onEnter添加HUD.showWaveBanner，HandleUpdate添加BFX/HUD.update，移除旧UI screen_battle_hud)；构建通过LSP零错误；nanovg-bindcraft skill已创建打包
- v0.9.0-P6: **渲染层P6美术打磨完成**——P6-1瓦片纹理(CrossMapRenderer棋盘格+对角线装饰)+P6-2木桩低多边形升级+P6-3特效事件接线(MA.on→BFX.*/SFX.*5个事件触发)+P6-4音效系统(SFXManager.lua新建:5个SFX生成deploy/crystal_hit/unit_death/level_up/direction_unlock+独立音频Scene+REMOVE_COMPONENT自动回收)+P6-5打磨调优(BattleFX全面easeOutQuad缓动:hitFlash+deathAnim+levelUpPulse双环+LV UP浮字+方向解锁扫光条；CrystalRenderer受击8%脉冲缩放+光晕增亮+坐标系重构为(0,0)局部)；main.lua集成SFX require+preload+init+5事件接线+deploy音效
- v0.9.3-P6.5: **GDD美术合规修正**——用户截图反馈后对照GDD Ch7(低多边形立体主义)全面修正：(1)6张瓦片纹理重生成(暖灰米黄基底+几何色块拼贴512×512,替换原暗黑纹理)；(2)RenderConfig.lua COLORS色板重写(BG_DARK→{58,54,48}暖灰/TILE_ACTIVE→{165,155,138}暖米灰/新增PANEL_BG/PANEL_BORDER/PANEL_ACCENT暖金色系)；(3)CommandPanel.lua新增3个几何路径工具(chamferedRect斜切矩形+diamondPath菱形+hexagonPath六边形)+面板底色→斜切上角多边形+分隔线→菱形装饰+头像圆形→菱形+功能按钮圆形→六边形+全部硬编码颜色→RC.COLORS引用；构建通过
- v0.9.6-uxPolish: **UX五项打磨**——(1)F5游戏/UI区域分离:main.lua nvgIntersectScissor裁剪地图到面板上方；(2)F1摄影机缩放:CrossMapRenderer zoom默认1.5x+setZoom/getZoom API+滚轮MouseWheel+双指pinch缩放(0.8x-3.0x)+zoom-to-center；(3)F2战争迷雾:CrossMapRenderer drawFog()对locked方向绘制多层半透圆云团覆盖(浅灰{180,175,165}+alpha 0.6)；(4)F3怪物出生动画:battlefield.lua _spawnTimer/_spawnDuration(普通0.4s/BOSS 0.6s)+UnitRenderer spawnAlpha淡入+spawnScale easeOutBack(s=1.70158)0.3→1.0弹出+出生期跳过移动和被攻击；(5)F4拖动选兵部署:main.lua unitDrag_状态机+CP.hitTest预检测+菱形指示器(色组颜色+MBTI文字+连线+准心)+释放deployUnit/取消；构建通过
- v0.9.18-bugfix10: **BUG-11脑雾云团漂移散开修复**——用户反馈"还是会飘走，越来越淡"(BUG-10 scissor阻止溢出但云团在臂内游移变淡)；根因：drawCloudBlob的driftX±6px/driftY±4px漂移+breathAlpha 78%-100%呼吸+1.25×膨胀+0.05旋转速度导致视觉不稳定；修复：driftX振幅6→1.2(频率0.3→0.15)/driftY振幅4→0.8(频率0.2→0.1)；呼吸范围93%-100%(几乎恒定)；膨胀1.25→1.15；旋转0.05→0.008(几乎静止)；云团从大幅漂移改为±1px级微动，稳定覆盖方向臂；构建通过
- v0.9.17-bugfix9: **BUG-10脑雾遮盖中心房间修复**——三方向锁定时脑雾从三侧合围遮盖水晶和单位；根因：臂区域紧贴中心边缘+入口云团87%仅26px from center+drift+1.25×；修复三重防御：(1)scissor裁剪中心侧缩进FOG_CENTER_MARGIN=25px；(2)入口云团87%→80%；(3)入口云团尺寸0.65→0.55/0.22→0.18+alpha 0.75→0.65；底色层也跟随缩进区域；构建通过
- v0.9.16-bugfix8: **BUG-9迷雾云团溢出修复**——drawArmFog()缺少nvgIntersectScissor裁剪，drawCloudBlob的driftX/driftY漂移动画(±6/±4px)+RX扩大因子1.25×导致云团飘出方向臂边界进入中心区域；修复=nvgSave+nvgIntersectScissor(arm.x,arm.y,arm.w,arm.h)+nvgRestore包裹整个drawArmFog函数体；构建通过
- v0.9.15-combatAI: **BUG-7+BUG-8战斗AI修复**——BUG-7:isInLockedArm()/clampToUnlockedArea()脑雾区域禁入五处约束(deploy/move/deploying/chase/wander)+BUG-8:ENEMY_AGGRO_RANGE=80/LEASH=140/CHASE_SPEED=0.8仇恨追击重写(leash→search→chase→fallback)+deploying单位被动参战；全面审查确认程序端待办清单(4部分实现+3完全缺失+S10-S14为GDD非代码)
- v0.9.14-bugfix7: **Lua前向引用修复**——CrossMapRenderer.lua中drawWallTorches/decorHash/drawGroundDecor三个local function定义在CMR.draw()之后但被其调用，移到CMR.draw()之前修复91次/帧nil崩溃；避雷清单新增"local function必须定义在调用之前"
- v0.9.13-artAssets: **AI美术素材全面集成**——6张低多边形立体主义风格素材全部集成到渲染层：(1)fog_cloud.png 256×256紫色云团→CrossMapRenderer drawCloudBlob()纹理替换NanoVG渐变圆，保留双层结构(内核+外晕)；(2)wall_tile.png 128×128中世纪石砖→drawWallSegment()石砖贴图填充围墙亮面/暗面；(3)wall_torch.png 86×128火把→新增drawWallTorches()每段围墙中点添加火把装饰；(4)stake_gate.png 128×86木桩门→drawStakes()纹理替换程序化三角形；(5)personality_crystal.png 128×128紫蓝水晶→CrystalRenderer CR.draw()素材底层+NanoVG特效叠加(裂纹/闪烁/HP条)；(6)ground_decor.png 256×256地面装饰→新增decorHash()确定性散布(15%密度+4子类型+4旋转)+drawGroundDecor()四象限纹理采样+55%透明度+L1.5层渲染(瓦片之上/木桩迷雾之下)；artHandles_集中管理6个纹理句柄懒加载；构建通过
- v0.9.12-bugfix6: **6项BUG修复**——(1)BUG-1怪物不出门:battlefield.lua _spawnEnemies target.alive清理+isInCrossLogic前置判定修复死循环；(2)BUG-2寻路越界+水晶实心:新增isInCrossLogic()十字区域判定+clampToCross()边界钳位+avoidCrystal()水晶绕行(CRYSTAL_AVOID_R=46)三函数约束寻路；(3)BUG-3鼠标出屏:main.lua HandleMouseButtonUp+HandleMouseMove窗口边界检查(x<0||y<0||x>physW_||y>physH_自动释放拖拽)；(4)BUG-4滚轮缩放:clamp rawWheel到±1防止大值跳跃；(5)BUG-5框选UX:按钮移到底部左侧(panelTop-44)+右上角300×400安全区禁放+点击无效区(非十字地图/面板)自动取消框选模式；(6)BUG-6分批出生:SPAWN_STAGGER=0.15s+dirSpawnCount逐方向计数+_spawnDelay独立字段(BOSS=0)+延迟期间跳过渲染/移动/被攻击；构建通过
- v0.9.11-fogFix: **战争迷雾视觉修复**——用户反馈锁定区域"暗色砖块≠迷雾"；根因：drawArm()锁定分支使用locked暗色纹理+重内阴影(depth=22,alpha=75)+暗角叠加→视觉像暗砖；修复：(1)锁定臂改用DIR_TO_TEX映射的正常色组纹理+标准特效(内阴影depth=12,alpha=45)；(2)drawCloudBlob增强为双层(内核浓雾nvgRadialGradient rx×0.55紫白色+外晕扩散rx×1.0)+opacity 180→220；(3)drawArmFog增强：新增半透底色层(RGBA 155,140,170,alpha×100)+从4朵云增至6朵/臂(新增中心填充+入口端两朵)；(4)TEX_POOLS.locked删除(16→13张纹理,6→5组)；构建通过
- v0.9.10-tileFixV2: **瓦片铺设v2修复**——用户纠正v0.9.8误解(用户要瓦片铺设不是拉伸)；根因分析：v0.9.7色差是v1暗色(深紫/深蓝/深灰)+v2暖色混在同一TEX_POOLS；修复：(1)TEX_POOLS仅保留v2暖色纹理(30→16张,6组:center3/analysts3/diplomats2/explorers3/sentinels2/locked3)；(2)tileHash加权选取(BASE_WEIGHT=70%基础纹理+30%变体)确保色调一致性；(3)fillWithTiles逐格36×36无CLUSTER；(4)保留v0.9.9全部代码(平滑缩放+RTS框选)；构建通过
- v0.9.9-rtsSelect: **RTS框选+平滑缩放**——(1)摄影机缩放改为连续平滑：CrossMapRenderer.lua移除ZOOM_STEP,新增ZOOM_SPEED=8.0+targetZoom+指数衰减插值updateZoom(dt)(1-exp(-speed*dt))+焦点追踪+乘法步进curZoom*(1+wheel*0.12)；ZOOM_MIN=0.8/ZOOM_MAX=3.0不变；(2)RTS框选系统：main.lua移除unitDrag_,新增selectMode_+boxSelect_状态+右上角36×36切换按钮(角框图标)+矩形拖拽选兵(蓝色半透)+computeBoxSelection()坐标比对+选中高亮圆+moveUnits按ID命令移动+自动退出框选；drawBoxSelectOverlay_前向声明+hitSelectButton()/clearBoxSelection()辅助函数；(3)按ID调兵API：battlefield.lua M.moveUnits(unitIds,targetX,targetY)个体ID集合+spread扇形排列+MechanismAdapter.lua MA.moveUnits()坐标转换包装；构建通过
- v0.9.8-texRevert (已废弃): **误解用户意图的拉伸回退**——v0.9.7瓦片色差后误以为用户要拉伸填充，实际用户要瓦片铺设修复；已被v0.9.10取代
- v0.9.7-tileset (已修复→v0.9.10): **纹理瓦片集首次尝试**——30张v1+v2混合纹理导致色差斑点；根因已在v0.9.10修复(仅v2+加权选取)
- v0.9.5-textureWall: **纹理+NanoVG双管齐下+围墙**——CrossMapRenderer.lua重写：恢复6套v2纹理(TEX_PATHS 6键center/analysts/diplomats/explorers/sentinels/locked)使用nvgCreateImage加载+nvgImagePattern(pattern size=region size)拉伸填充不平铺；NanoVG特效作为叠加层保留(drawInnerShadow/drawArmTransition/drawColorGroupEdge/drawGridOverlay)；移除纯程序化fillCheckerboard/drawGeometricDecor/tintColor；新增drawWalls()十字地图外围12段围墙+drawWallSegment()渲染墙面(亮/暗面+顶面+底线+砖缝纹理)+4角连接组填补中央宽于臂廊的缝隙(低多边形石墙wallH=8px暖灰石色95,88,75)；绘制顺序walls→center→arms→stakes→fog；构建通过
- v0.9.4-artPolish: **美术精细化**——CrossMapRenderer.lua完全重写：移除AI纹理平铺(ensureTextures/nvgImagePattern全部删除，消除条纹伪影)→程序化NanoVG绘制(fillCheckerboard棋盘格+drawGeometricDecor对角线+三角装饰+drawInnerShadow四侧渐变阴影depth=10-20+drawArmTransition 24px臂廊过渡渐变+drawColorGroupEdge 3px实线+12px发光边缘+tintColor 12%色组染色)；BattleHUD.lua 6处硬编码深海蓝色→RC.COLORS暖灰色板统一(PANEL_BG/PANEL_BORDER/HP_BG/TEXT_WHITE)；木桩颜色冷蓝灰→暖灰(110,100,88)；CrystalRenderer确认已合规无需改动；构建通过
- v0.9.3-smartAI: **兵种智能AI升级**——battlefield.lua四项改进：(1)攻击范围全面提升(assault 30→45/tank 30→40/ranged 80→120/healer 60→90/support+special 50→70)；(2)寻敌倍率DETECT_MULT从硬编码2.5提升为配置化5.0+追击速度从半速改为全速+追击状态从idle改为moving启用摇晃动画；(3)startNextWave()波2+不再清空playerUnits，新增_refreshAndReinforce()保留存活单位位置+按HP比例刷新属性+仅补充阵亡单位；(4)无敌人时巡逻行为：寻找最近活跃方向臂60%前线位置，以PATROL_SPEED_MULT=0.25缓速移动，距目标<30逻辑像素时停止
- v0.9.2-P1alive: **活人感Phase1实现**——RenderConfig.lua新增RC.IDLE配置表(PHASE_STEP=0.7相位错开+DEFAULT兜底+6种role差异化参数：assault好动breathAmp=0.025/swayAngle=3°/bobAmp=2.0、tank沉稳breathAmp=0.015/swayAngle=1°/bobAmp=0.8、ranged平衡、healer灵性bobAmp=1.8、support中庸、special古灵精怪swayAngle=3.5°/bobAmp=2.5)；UnitRenderer.lua drawUnit() idle分支重写(moving/deploying保持原wobble逻辑，else走idle微动画：呼吸缩放scaleY=1±breathAmp+scaleX=1±breathAmp×0.5、重心晃动wobbleAngle=swayAngle×sin、上下漂浮offsetY=bobAmp×sin、BOSS额外±0.015低频脉冲、phaseOffset=unitId×0.7、nvgScale变换以脚底为旋转中心translate→rotate→scale→translate-back)；纯渲染层改动零机制依赖，u.role直接从battlefield.lua透传可用
- v0.8.0: **题库扩充32→91题**——抓取2套公开MBTI 93题源(chameiwang.com+sssch.net)+现有32题，去重改写为游戏口语风格，极性标准化(textA→E/S/T/J, textB→I/N/F/P)；config.lua M.QUESTIONS全量替换(91题:EI22/SN22/TF23/JP24)；docs/题库.md同步重写；quiz.lua验证兼容无需改动；支持88+波不重复
- v0.7.0-P4.2: **调兵坐标修复+底部面板双层布局重写**——MechanismAdapter.lua deployUnit新增地图像素→逻辑坐标转换(mapX-TOTAL_W/2,mapY-TOTAL_H/2)修复单位往右下角跑的bug；CommandPanel.lua完全重写为双层布局(上层2×8 MBTI头像网格按色组分两行+下层小地图100px+功能按钮)；RenderConfig.lua LAYOUT_PCT调整(PANEL_H 140→190/MINIMAP 120→100/AVATAR 44→28/新增QUICKBAR_ROW_H 30+QUICKBAR_SEP 4/PADDING 8→6/BTN_SIZE 36→32)；main.lua移除physW/physH swap hack；构建通过
- v0.7.0-P4.1: **竖屏百分比分辨率约束**——RenderConfig.lua新增RC.SCREEN竖屏约束(orientation=portrait,REF_W=390,REF_H=844,MIN_ASPECT=9:16,MAX_ASPECT=3:4)+LAYOUT_PCT百分比定义(11项：HUD_H/PANEL_H/MINIMAP_W/H/QUICKBAR_H/AVATAR_SIZE/FUNC_BTN_W/PADDING/BTN_SIZE/BTN_GAP/CELL_GAP，基于%w或%h)+RC.resolve(screenW,screenH)运行时解析+模块加载时用参考分辨率初始化默认值；CommandPanel.lua移除6个模块级缓存局部变量(panelH_/minimapW_/minimapH_/avatarSz_/funcBtnW_/padding_)改为L=RC.LAYOUT动态引用+drawFuncButtons/hitTest中btnSize/gap也改为L.BTN_SIZE/L.BTN_GAP；BattleHUD.lua padX=12→RC.LAYOUT.PADDING；main.lua Start()中RC.resolve(logicalW_,logicalH_)在UI.Init之前调用；构建通过
- v0.7.0-P4: **渲染层P4完成**——底部指挥面板交互+地图拖拽平移+点选调兵+选中光圈：CommandPanel.lua新增hitTest()(小地图/快速选兵/功能按钮三区域点击检测)+isInPanel()快速判断；UnitRenderer.lua新增选中状态跟踪(selectedType_)+脉冲白色椭圆选中光圈(SELECT_RING_R=24,PULSE_SPD=3.0)+选中信息浮窗(MBTI代码+Lv+HP气泡,3s自动消失)；main.lua修复hitTestPlayerUnit引用不存在的RC.MAP.UNIT_HIT_RADIUS→RC.UNIT.COLLISION_R+10+新增setSelectedUnit()统一同步CP↔URR选中状态+handlePanelTap重写为CP.hitTest()委托(消除重复逻辑)+选兵toggle行为(点同一兵种取消选中)+handleMapTap添加deployUnit后HUD.showToast反馈+isInPanel()简化为CP.isInPanel()委托；构建通过
- v0.7.0-P3.1: **文档中文命名迁移**——docs/下6个内容文档(题库/兵种档案/敌人档案/天赋池/角色图鉴/NanoVG绘图指南)+13个GDD文档全部从英文kebab-case重命名为中文；CLAUDE.md/memory-index.md/所有文档内交叉引用同步更新；memory-system skill SKILL.md新增"文档命名规范"段落(内容文档中文命名/核心文件英文不可改/资源代码ASCII)+claude-md-init.md模板避雷清单新增命名约定；历史记录(versions.md/最近变更)保留原始文件名不改
- v0.7.0-P2: **渲染层P2完成**——新建3个渲染子模块：CrossMapRenderer.lua(~240行,视口管理centerViewport/panViewport/clampViewport+十字底图棋盘格瓦片+臂廊绘制active/locked+四色组边缘高亮+方向木桩3×4升起/降下三角尖)、CrystalRenderer.lua(~160行,八角形主体线性渐变+外发光径向渐变+三阶裂纹HP<75%/50%/25%+受伤闪烁hurtFlash_+濒死指示HP<15%+HP条颜色过渡)、UnitRenderer.lua(~150行,全身立绘nvgImagePattern+aspect-ratio保持+无精灵时fallback色圆+阴影椭圆+摇晃动画±5°sin波+BOSS脉冲金色光环+HP条+名标签)；main.lua BattleCanvas从130行P1圆形占位重写为50行薄编排器(CMR.draw→URR.drawAll×2→CRR.draw→DrawParticles)，视口首次居中+地图坐标空间nvgTranslate统一偏移；HandleUpdate添加CRR/URR.update(dt)、GAME_INIT添加CRR/URR.reset()；构建通过
- v0.9.22-gdd: **S10-S13垂直切片GDD全部定稿（13/13系统完成！）**——(1)战斗HUD.md(S10:NanoVG三层设计——顶部信息条wave+水晶HP+兵力/波次横幅scale-in动画/Toast底部胶囊,暖灰色板RC.COLORS,6调优旋钮)；(2)结算与分享.md(S11:双阶段GAME_OVER 2s暖红→SETTLEMENT蓝金,10设计决策,6实体,7个MA数据源getCurrentWave/getBattleStats/getMBTIType等,7 Post-MVP项含雷达图/指挥官称号/分享卡片)；(3)标题与菜单.md(S12:极简标题+tagline+1按钮,GAME_INIT 12系统重置序列文档化,ESC全局退出8状态行为表,ShowScreens排他可见性,9状态×屏幕映射表)；(4)音频系统.md(S13:SFXManager 12音效3类别+BGMManager 2轨1.5s淡入淡出,4级音量阶梯0.8/0.6-0.7/0.4-0.5/0.25-0.3,battle_hit 0.3s节流max 3/s,level_up静默不播放历史记录,私有Scene+Octree架构,14音频文件清单)；系统索引.md同步(垂直切片4/4已设计,全部13/13定稿)
- v0.9.22-doorRedesign: **走廊门框+木桩门程序化重写**——用户反馈"门贴图很丑"参考元气骑士roguelike门设计：(1)drawColorGroupEdge→drawCorridorWalls(8px厚石墙+3px色组色带+1px高光)；(2)新增drawDoorFrame(14×10石柱+渐变+宝石+横梁)；(3)drawArm共通/激活层分离(迷雾不穿透)；(4)drawStakes移除stake_gate.png纹理拉伸→统一drawSingleStake+横梁栅栏门；构建通过
- v0.9.20-sfxTalent: **S9天赋架构multCache重写+SFX音效全接线**——(1)talent.lua重写(~95→~370行)：multCache三层静态缓存(globalMult_全局5维/roleMult_角色2维/specialMult_特殊2维)+registerCallback()事件通知+rebuildCache()增量重建+getGlobalMult/getRoleMult/getSpecial等17查询API+即时天赋(N09回血/N10随机+1/E04强制升级)/持续天赋(R05吸血/E03DPS+水晶扣血)/动态天赋(R06协同/R07狂暴/E06共鸣)三类处理；(2)battlefield.lua简化：删除7处手动talent迭代循环替换为talent.getGlobalMult/getRoleMult O(1)查询；(3)SFX音效全接线：battlefield.lua新增combatHitThisFrame_/bossSpawnedThisFrame_帧事件标志+查询API；MechanismAdapter.lua detectBattleEvents(dt)新增combatHit(0.3s节流)+bossSpawned事件检测；main.lua接线battle_hit(0.25)/boss_appear(0.8)/level_up(0.5恢复)+选兵btn_click(0.4)区分deploy(0.5)；personality.lua修复stale @param doc注释；构建通过

## 下一步
0. ~~**P0-P3品质提升全部完成**~~ ✅ **v0.9.25-p2p3完成** → ~~**新手引导系统**~~ ✅ **v0.9.27-tutorial完成** → ~~**底部面板UI优化**~~ ✅ **v0.9.28-panel-ui完成** → ~~**品牌重命名合规**~~ ✅ **v0.9.29-rebrand完成** → ~~**水晶实体化**~~ ✅ **v0.9.35-crystal-entity完成** → ~~**存档系统**~~ ✅ **v0.9.39-save-system完成**（双写local+cloud/择优加载/防降级/4子系统serialize）→ **下一优先级：社交系统(2.5分最低)/留存系统(3.0)/多BGM制作/分享卡片/雷达图等Post-MVP迭代；或TapTap上架材料更新(icon/截图/描述文案)；或battlefield.lua拆分(已达3023行)**
1. ~~S9天赋系统GDD设计~~ ✅ **MVP 9/9 全部定稿！**
2. ~~编码会话同步v0.6.0机制代码~~ ✅ **机制层同步完成（config+SM+main+battlefield）**
3. ~~渲染层P2（十字底图+全身立绘+水晶）~~ ✅ **P2完成**
4. ~~渲染层P3（战斗特效+NanoVG HUD）~~ ✅ **P3完成**（BattleFX 5种特效+BattleHUD信息条+横幅+Toast）
5. ~~渲染层P4（底部指挥面板+地图交互）~~ ✅ **P4完成**（CommandPanel hitTest+UnitRenderer选中光圈+main.lua输入系统）
6. ~~渲染层P6（特效打磨+音效）~~ ✅ **P6完成**（SFXManager 5SFX+easeOutQuad+双环升级+水晶脉冲+扫光解锁）
6b. ~~活人感Phase1~~ ✅ **P1alive完成**（idle微动画：呼吸缩放+重心晃动+漂浮+6种role差异化+BOSS额外脉冲）
6c. ~~UX五项打磨~~ ✅ **uxPolish完成**（摄影机缩放1.5x+战争迷雾+出生动画easeOutBack+拖拽部署+区域分离）
6d. ~~RTS框选+平滑缩放~~ ✅ **rtsSelect完成**（连续平滑缩放targetZoom指数衰减+RTS矩形框选selectMode_+moveUnits按ID调兵）
6e. ~~瓦片铺设修复~~ ✅ **tileFixV2完成**（v2纹理16张+加权哈希70/30+逐格36×36）
7. ~~渲染层P5（浮层界面QUIZ/TALENT_PICK/天赋列表/人格纵览/GAMEOVER）~~ ✅ **P5已全部实现**（main.lua 5个CreateXxxScreen+OverlayTalentList.lua+OverlayPersonality.lua）
7b. ~~5个SFX生成~~ ✅ **已有12+个SFX文件**（assets/audio/sfx/）
8. ~~BGM播放代码~~ ✅ **v0.9.20完成**（SFXManager BGM播放+main.lua集成）
9. ~~兵种分化AI（S5六定位行为）~~ ✅ **v0.9.20完成**（assault追击/tank拦截/ranged风筝/healer治疗/support光环/special独特）
10. ~~敌人特殊行为（S6八类行为）~~ ✅ **v0.9.20完成**（速度异常+死亡触发+控制效果+BOSS Phase2等）
11. ~~天赋高级架构（S9 multCache）~~ ✅ **v0.9.20完成**（talent.lua重写~370行：globalMult_/roleMult_/specialMult_三层缓存+17查询API+即时/持续/动态天赋）
12. ~~活人感Phase2（fidget偶发行为）~~ ✅ **v0.9.37-phase2-alive完成**（yawn打哈欠+BOSS出场微颤+同色组对视）+Phase3（环境反应）
13. 多BGM制作（用户要求"后面搞多个bgm"）
14. ~~垂直切片系统设计GDD：S10-S13~~ ✅ **全部定稿（4/4）**（战斗HUD/结算与分享/标题与菜单/音频系统）
15. ~~题库扩充~~ ✅ **v0.8.0完成（32→91题）**
16. ~~活人感Phase2(fidget偶发行为)~~ ✅ **v0.9.37完成**+Phase3(环境反应)
17. 多BGM制作（用户要求"后面搞多个bgm"）
18. ~~UX三项打磨（分享引导+暂停系统+失败清档）~~ ✅ **v0.9.40-ux-polish完成**
19. Post-MVP迭代（社交系统2.5分最低/留存系统3.0/多BGM/battlefield.lua拆分3248行）
