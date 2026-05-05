# SBTI 大战 MBTI — 项目核心记忆

> AI 自维护，每次 POST 自动更新。详细规则见 memory-system skill。

## 当前状态
- 版本: 0.9.47.4-self-promo-v2
- 进度: **普通怪DPS硬上限+高DPS怪物下调**+BOSS全波次数值重做；代码模块化拆分完成(4/5模块)；**自荐帖撰写指南v2完成（编辑推荐适配版）**
- 上次交付: 自荐帖撰写指南v2重写——docs/自荐帖撰写指南.md(9章+4附录)：基于7期TapTap制造Token奖励编辑推荐周报+CEO新分发政策公告，逆向工程编辑评选5维度(突破性/品类拓展/完成度/技术力/设计深度)+突破标签分类法；新增第二章"定位包装术"(突破角度挖掘法5步+弱项转化话术+竞品借鉴正确表述法)；从"茶馆聊天"风格升级为"提案书"风格(编辑可引用句/突破标签暗示)；同步skill副本(.agent/skills/forum-self-recommendation/SKILL.md)

## 用户画像摘要
- 语言偏好: 中文
- 决策风格: 喜欢多方案探索后决策
- 工作习惯: 先规划再动手，重视 skill 驱动开发流程

## 预测下一步
- likely_next_task: (1)**用此指南撰写本游戏的TapTap自荐帖**（用户明确表示"后面我会根据这个skill文档指导你写我们这个游戏的"）；(2)TapTap上架材料(截图×3+宣传图+description/trial_note文案更新)；(3)数值平衡/社交系统/留存系统等Post-MVP迭代
- 相关文件: docs/自荐帖撰写指南.md, .agent/skills/forum-self-recommendation/SKILL.md, .project/project.json
- 并行会话状态: 机制层v0.6.0编码同步**已完成**，MechanismAdapter的stub注释已过时(所有函数已连接真实实现)

## 恢复指令（新会话必执行）
1. 读本文件 → 获取项目状态和避雷清单
2. 读 `docs/memory-index.md` → 恢复项目上下文
3. 读 `docs/persona.md` → 加载用户画像和偏好
4. 自测：项目是什么？上次做了什么？下一步？不够清楚就多读文件
5. 如有 likely_next_task → 预加载相关文件
6. 详细规则见 memory-system skill（`**/skills/@Huiyu-Skill_memory-system/SKILL.md`）

## 避雷清单
- POST 是记忆存活唯一入口，每次交付后必须执行 3 步 POST
- 答题无对错之分！选项对应不同人格兵种升级，不是答对答错
- 答题是升级人格维度，不是直接出兵！兵种始终在场，人格等级决定兵种强度
- **DPS双硬上限（v0.9.47.2）**：普通怪getEnemyDPS cap=15，BOSS getBossDPS cap=20；修改baseDPS时需验证cap后数值仍然合理
- 数值不能拍脑袋！必须基于竞品调研和数学建模，用户要求前40波可控
- 游戏是无限波次生存（非线形关卡），灵感来自元气骑士塔防模式
- 玩家成长感来自天赋乘法叠加（无上限）+ 人格等级持续成长（Lv.0-5，不再封顶于 Lv.3）
- 是 16 种 MBTI 人格兵种（ENFJ/INFP/...），不是 8 种维度侧兵种！选 E 时所有含 E 的 8 种人格同时受益
- SBTI 敌人是 27 种（美术已全部完成），不是 8 种
- 另一个会话在并行做编码开发，本会话专注设计工作
- 设计文档统一放 docs/ 目录（用户文档面板只能看到 docs/），不要用 design/ 目录
- GameConfig.lua 是渲染层配置，被 BattleFieldWidget.lua 引用，机制系统不引用它；机制数据权威源是 data/config.lua
- 天赋 target 字段已迁移为 targetRole（按角色名而非维度侧），talent.lua 纯数据传递无需改动
- v0.6.0 战斗框架重设计：中央水晶防守+四方向刷怪+RTS调兵(地图直选兵种→点目标位置)，旧的双基地水平行军设计已废弃
- 卡牌上不显示角色定位（玩家自己发现）、不显示驻守方向（兵种在地图上可见）
- 调兵是全程实时的（RTS式），不限于波间准备阶段
- 波间改为1道题（非2道），维度轮转E/I→S/N→T/F→J/P循环
- Lv.0兵种也在场（不跳过），16兵种开局全员上阵
- **角色名称已标准化（v0.6.1）**：所有角色昵称统一使用 docs/角色图鉴.md 中的官方名（16Personalities/SBTI），config.lua和docs/已全量同步。新增角色或修改名称时必须查该文件，不要自创昵称
- **BOSS出场名是递增S系列**：BOS→BOSS→BOSSS→BOSSSS→BOSSSSS→BO S×6→BO S×7→BO S×8（波5到波40每5波一个），不要改回中文军衔名，显示时直接用bossName不加"BOSS:"前缀
- **BOSS类型始终只生成1个**：_getWaveData()中波次乘数不应缩放BOSS数量(e[1]=="BOSS"时count固定为1)，否则高波次会生成2+个BOSS实体(只有第一个获得isBoss=true大体型，其余是普通大小)
- **美术风格是低多边形立体主义（Low-poly Cubism）+ 中世纪×现代融合主题**，不是涂鸦手绘风！几何棱角+扁平色块+大头小身+中世纪元素（城堡砖墙/石板/火把）与现代元素（霓虹/科技感线条/人格标签）混搭，参考实际角色素材确认
- **单位渲染是无框全身立绘**，不要圆形裁剪+边框！角色是完整的人，不是头像
- **方向木桩：升起=挡路无怪，降下=通道开放有怪**，不要搞反！用户原话"升起是没有怪"
- **QUIZ答题界面极简**：只显示问题+两选项，不暴露维度标签(E/I)、不显示受益人格头像、不暗示"正确答案"
- **SFXManager独立音频场景**：游戏无3D场景(纯NanoVG+UI)，SFXManager内部创建私有Scene()+Octree用于托管SoundSource组件，不依赖外部scene_
- **BOSS每波都出现**，不要设计BOSS入场演出动画（用户："每次都是BOSS出现，每次都来个演出那不是蠢死了"）
- **天赋有两个界面**：TALENT_PICK（三选一卡片，每N波触发）和天赋列表（查看已获取，从底部面板打开），不要混淆
- **人格纵览面板不写色组文字标题**（如"[紫] 分析师"），4×4网格排好16张卡，用边框色自然分组
- **活人感系统三层全部实现**：L1呼吸感(v0.9.2)+L2个性感fidget(v0.9.21: bounce/lookAround/glow/aura/twitch状态机)+L3环境感(v0.9.21: facingAngle平滑转向+crystalShake全员抖动+alertTremor敌人接近微颤)；设计文档docs/gdd/活人感系统设计.md
- **level_up音效已移除不要加回去**：用户反馈"太吵了"主动删除了SFX.play("level_up")，v0.9.20误加回被用户发现，已在main.lua移除并加注释
- **Tutorial引导步骤设计原则**：7步覆盖前3波(W1×3+W2×2+W3×2)，duration=nil表示需手动advance()推进(状态切换时)，delay字段表示进入状态后延迟触发；首次游玩检测用tutorial_done.flag本地文件(File API)；渲染层级L10.7(box select之上、BFX screen之下)
- **设置系统(settings.lua)**：user_settings.json持久化BGM/SFX音量(0-100)，Settings.load()启动时调一次，Settings.save()滑块onChangeEnd保存；BGMManager/SFXManager各有masterGain_(0-1乘法器)由applyVolumeSettings()同步
- **暂停菜单是UI.Panel不是NanoVG**：pause_menu id的UI.Panel(visible=false)含音量滑块+继续/返回按钮；NanoVG L14暂停遮罩已移除；暂停按钮hitTest设置paused_=true并ShowVisible(true)，继续按钮设paused_=false并SetVisible(false)
- **标题界面设置弹窗**：title_settings id的UI.Panel覆盖层，BGM/SFX滑块复用CreateSettingsContent()工厂函数；title_milestones面板异步加载云端里程碑(clientCloud:BatchGet:Key("milestones"):Fetch)
- **渲染层通过 MechanismAdapter 访问机制层**：main.lua 不直接 require systems/*，统一走 MA.*（rendering/MechanismAdapter.lua），这样机制层 API 变更时只改 Adapter 一处
- **存档系统双写策略**：save_manager.lua 本地File API(同步)+云clientCloud(异步)双写，择优加载(progressScore=wave×10000+kills)，防降级保护(低进度不覆盖高进度云端存档)；WAVE_CLEAR自动存档(波间无敌人安全时机)；克隆体(_cloneTimer)不存档；deserialize后需重新registerCallbacks
- **机制层v0.6.0编码同步已完成**：battlefield.lua已重写为十字坐标系+水晶防守，MA的stub函数（getCrystal/getActiveDirections/deployUnit/getCrossMap）现在有真实实现可替代
- **资源预下载策略(v0.9.43)**：resources.json分两组——startup(字体+标题背景+UI九宫格)预下载确保标题秒开，default(**全量)走DWP按需加载；SpriteCache.preload()在Start()触发全部精灵加载，DWP自动排队；旧EnemyRenderer.lua已被SpriteCache.lua重构替代，双前缀bug不复存在
- **孤儿资源清理规则**：tile纹理只保留_v2_版本（CrossMapRenderer引用），旧版(无v2/旧时间戳)是废弃资源；audio/sfx/old_backup/是旧SFX备份可删除；mbti/sbti精灵通过SpriteCache字符串拼接动态加载，不要误判为孤儿
- **文档命名规范**：项目内容文档（GDD/设计/档案等）使用中文命名，记忆核心文件（memory-index.md/persona.md/versions.md/CLAUDE.md）保持英文，资源和代码文件保持ASCII命名
- **多BGM系统（v0.9.44）**：BGMManager.lua完全重写——7曲目(menu/battle/battle2/battle3/boss/intense1/intense2)+三档波次分层(early=1-9只battle/mid=10-19轮换battle×3/late=20+轮换intense×2)+BOSS战切换(playBoss记住preBossTrack_/endBoss恢复)+onWaveStart跨tier边界自动换曲+anti-repeat随机+循环兜底(update()检测IsPlaying()==false则重播)+_playImmediate双保险looped；main.lua集成4处(bossSpawned→playBoss/enemyDeath isBoss→endBoss/BATTLE onEnter→onWaveStart/GAME_INIT→playBattle(wave))；5首新BGM统一D小调中世纪管弦风格(鲁特琴+战鼓+法号,negativeTags排除电子/8bit/人声)
- **BGM音量架构修复（v0.9.44.1）**：BGMManager.lua引入currentGain_/syncGain()架构——currentGain_是独立的逻辑音量(0-1,不含masterGain_)，syncGain()是唯一出口(bgmSource_.gain=currentGain_×masterGain_)；**永远不要从bgmSource_.gain读回音量再乘masterGain_**——这会造成指数衰减(每帧音量越来越小)；fadeSpeed_==0时必须走syncGain()而非early return(否则setMasterGain滑块变更不生效)；BOSS BGM触发链路=startNextWave()设bossSpawnedThisFrame_→**必须在onEnter立即调detectBattleEvents(0)**→不能等到onUpdate(flag在Battlefield.update()开头被重置为false)
- **loadGame失败路径事件注册顺序（v0.9.44.4）**：RegisterBattleEvents()必须在MA.resetGame()之后调用(失败回退路径)，否则事件回调闭包可能引用旧的/半初始化的状态
- **ESC键必须清理框选状态（v0.9.44.4）**：ESC返回标题时补selectMode_=false+clearBoxSelection()，否则框选矩形/模式会跨局残留
- **RTS框选替代拖拽部署**：v0.9.6的unitDrag_(长按快捷栏拖拽)已被v0.9.9的selectMode_+boxSelect_(矩形框选)替换；调兵方式=切换按钮进入框选模式→拖拽矩形选兵→点击目标位置统一移动；moveUnits按ID调兵（非按类型），支持混编队伍
- **摄影机缩放是连续平滑的**：使用targetZoom+指数衰减插值(1-exp(-speed*dt))，不是离散步进；乘法步进curZoom*(1+wheel*0.12)保证比例感
- **瓦片铺设是用户确认的最终方案**（v0.9.10）：用户明确要求瓦片逐格铺设而非拉伸填充；v0.9.7色差根因是v1(深色)+v2(暖色)混合，修复方案=仅v2纹理+加权哈希(70%基础/30%变体)；v0.9.8回退拉伸是误解用户意图
- **方向臂用中心石材纹理+色组色调叠加**（v0.9.19）：色组纹理(analysts/diplomats/sentinels/explorers)的大面积几何图案压缩到36×36造成拉伸感，用户反馈"一张图拉长"；修复=臂通道统一用center石材纹理fillWithTiles铺底+叠加色组半透明色调(RGBA gc alpha=38)保留方向辨识度
- **走廊门框+木桩门程序化绘制**（v0.9.22）：drawColorGroupEdge(3px薄线)→drawCorridorWalls(8px厚石墙+色带)+drawDoorFrame(石柱+宝石+横梁)；stake_gate.png纹理拉伸→drawSingleStake统一逐根+横梁栅栏门；激活态装饰在if active块内(锁定臂不显示,避免穿透迷雾)
- **VFXRenderer是独立模块**（v0.9.23）：投射物/伤害数字/击杀粒子/移动阻挡标记四种特效对象池在VFXRenderer.lua，不要和BattleFX.lua混淆（BattleFX是旧的hitFlash/deathAnim/levelUpPulse等）
- **moveBlocked事件链路**（v0.9.23）：battlefield.lua deployUnit/moveUnits返回clamped标志→MechanismAdapter emit("moveBlocked")→main.lua订阅→VFX.addBlockMarker()+SFX.play("crystal_hit",0.3)
- **刷怪公式使用floor(sqrt(wave)×2)+1**（v0.9.23）：不再是旧的8+floor(wave/20)线性增长；配合SPAWN_STAGGER=0.15s分批出生
- **坦克阻挡数tankBlockCounts**（v0.9.23）：每帧预计算，敌人选择tank目标时检查blockCount<maxBlock跳过已满的tank，避免所有敌人堆积在一个tank上
- **寻路三函数约束**（v0.9.12）：isInCrossLogic()/clampToCross()/avoidCrystal()防止单位走出十字区域或穿过水晶，应用于部署/追击/巡逻三种移动
- **怪物分批出生**（v0.9.12）：_spawnDelay字段+SPAWN_STAGGER=0.15s，同方向怪物依次交错出现；延迟期间不渲染、不移动、不可被攻击
- **框选按钮在底部左侧**（v0.9.12）：右上角300×400为TapTap安全区，框选切换按钮放在gameAreaH底部左侧(btnX=8, btnY=gameAreaH-btnH-8)
- **Lua local function必须定义在调用之前**（v0.9.14）：新增helper函数时，如果被CMR.draw()等主函数调用，必须放在主函数之前定义，否则运行时为nil崩溃（Lua local作用域规则）
- **DevPanel是开发者调试工具**（v0.9.30）：scripts/debug/DevPanel.lua悬浮面板，左上角[Dev]切换显隐，[清场]清空所有敌人自然触发wave_clear，[跳波]=清场+requestSkipWave flag→consumeSkipWave在WAVE_CLEAR/QUIZ/TALENT_PICK三处onUpdate/onEnter检查→直接跳到BATTLE；UnitRenderer.lua翻转Bug同版本修复（内层nvgSave/Restore隔离flip作用域）
- **水晶实体化后敌人有_siegingCrystal标志**（v0.9.35）：敌人到达水晶碰撞范围后设`_siegingCrystal=true`驻留攻击，不再被碰死；围攻敌人不参与反击(counterattack guard)、不移动(movement guard)、不追击玩家；水晶自卫攻击优先打围攻者；BOSS召唤的小怪也需初始化`_siegingCrystal=false,_crystalAtkTimer=0`
- **水晶HP从10改为800**（v0.9.35）：config.lua BASE_HP=800，所有相关天赋已百分比化(N09回血1→80/R05吸血0.5→8/R07狂暴0.03→missingPct×0.30)，不要用旧的绝对值公式
- **BOSS数值三层修复（v0.9.47.1）**：(1)BOSS_HP_MULT={1.5/2.5/3/2.5/2/2/2/1.5}倒U型曲线(中段最难末段回收)；(2)BOSS DPS用独立getBossDPS()(waveMult^0.35×0.6+cap=20)替代通用getEnemyDPS，防止后期一击秒杀兵种；(3)Phase2 DPS倍率1.5→1.2；baseHP=200/baseDPS=15不变；全波次击杀时间10-25秒
- **E03灵魂燃烧用当前HP而非最大HP**（v0.9.36）：`applySoulBurn`公式=`stacks×crystal.hp×0.05`（递减衰减），不要改回`crystal.maxHp`——用户反馈maxHp体感不好
- **docs/ ↔ config.lua 双向同步规则**（强制）：游戏数据有两份镜像——`scripts/data/config.lua`（代码权威源）和 `docs/` 下的内容文档（人类可读镜像：题库.md / 兵种档案.md / 敌人档案.md / 天赋池.md）。**任何一侧发生变更时，必须同步更新另一侧**。具体规则：
  - 修改 config.lua 中的兵种/敌人/天赋/题库数据 → 同步更新对应 docs/*.md
  - 修改 docs/*.md 中的内容（如用户在文档面板编辑题目/调整属性）→ 同步更新 config.lua
  - 每份内容文档顶部都有 `同步源: scripts/data/config.lua` 标记和最后同步时间
  - POST 阶段检查：如果本次交付涉及上述任一文件的修改，必须确认双侧已同步

## 工作流模板（收到任务后立即创建）

```
TodoWrite([
  { content: "DEV: [具体任务描述]", status: "in_progress" },
  { content: "POST-1 更新记忆：CLAUDE.md + memory-index.md + persona.md", status: "pending" },
  { content: "POST-2 持久化：versions.md + git commit", status: "pending" },
  { content: "POST-3 同步随行记忆：.agent/memory-runtime/", status: "pending" }
])
```
