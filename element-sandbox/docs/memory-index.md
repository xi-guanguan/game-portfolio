<\!-- RECOVERY INSTRUCTIONS -->
<\!-- 新会话 AI 读到此文件时： -->
<\!-- 0. CLAUDE.md 已自动注入 → 已知当前状态和关键避雷 -->
<\!-- 1. 读取本文件 → 恢复项目上下文 -->
<\!-- 2. 读取 docs/persona.md → 加载助手人格 + 用户偏好 -->
<\!-- 3. 如果记忆文件缺失 → 读取 docs/memory-system-seed.md 重新部署 -->
<\!-- END RECOVERY INSTRUCTIONS -->

# 项目记忆索引

项目：sandspiel（落沙游戏）移植
当前版本：0.15.4
简述：将 sandspiel.club 落沙游戏 1:1 移植到 UrhoX + Lua，使用 NanoVG 纯手绘渲染
最后巩固：2026-04-17v15.0

## 项目概况
- 技术栈：UrhoX 引擎 + Lua 5.4 + NanoVG（禁用引擎UI库）
- 原项目：sandspiel.club（Rust WASM + WebGL）
- 架构：5 个模块 → universe.lua / species.lua / fluid.lua / colors.lua / main.lua
- 状态：核心移植 + 重力修复 + 像素缓冲渲染优化完成，构建通过（0 errors 0 warnings），待运行验证

## 关键文件
| 文件 | 用途 |
|------|------|
| scripts/universe.lua | 核心框架：Species枚举、Cell构造、Universe类（tick/paint，SoA winds/burns）、SandApi类 |
| scripts/species.lua | 17种元素更新函数（sand/water/fire/lava/wood/ice/plant等） |
| scripts/fluid.lua | CPU风力扩散（替代WebGL Navier-Stokes） |
| scripts/colors.lua | HSV颜色系统（移植自sand.glsl着色器） |
| scripts/main.lua | NanoVG渲染 + 元素选择工具栏 + 鼠标/触摸输入 + 入口 |
| references/sandspiel/ | 原项目源码参考（Rust/JS/GLSL） |
| references/ | 另外6个参考项目（备用方案来源） |

## 有效决策
- 禁用引擎UI库，纯NanoVG手绘（用户美术规则）
- 全项目禁用emoji（用户美术规则）
- Rust Copy 语义 → Lua field-by-field 拷贝
- Rust unsafe transmute → SPECIES_FROM_U8 查表
- WebGL fluid sim → CPU CA-lite(1次遍历替代7次, v0.15.0)
- simplex noise → deterministic hash_noise 函数
- NanoVG 无 pixel buffer → Image+Texture2D+nvgCreateVideo 像素缓冲渲染（1 draw call 替代数千次）
- 默认网格 150x150，列优先索引 x*h+y+1
- wind 中性值=126，初始化必须用 126 而非 0
- tick() 扫描方向：顶→底（y=0 to h-1），匹配 Rust 原版 for y in 0..height
- SandApi:get() 返回直接引用（非拷贝），经别名安全分析确认安全
- 仿真帧率 30Hz 限频 + 每渲染帧最多 1 步（打断死亡螺旋）

## 活跃系统契约
| 契约 | 文件 | 状态 |
|------|------|------|
| 1:1移植sandspiel | scripts/*.lua | 核心完成 |

## 避雷清单
> 踩过的坑，永不再犯。本章节不计入行数上限，严禁压缩/精简。
- **TodoWrite 必须前置创建，包含完整工作流**。收到任务后第一个动作就是用 TodoWrite 创建 DEV + POST-1/2/3 条目。POST 是记忆存活的唯一入口，跳过 POST = 记忆断裂。
- **POST 条目禁止删除，只能判定跳过并标注理由**。不做判定就跳过 = 违规。
- [更多避雷条目在使用中积累]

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

**强制判定**：每个 POST 步骤执行时必须做"执行/跳过"判定，跳过需标注理由（如 `POST-3 [判定跳过: 小调整无跨项目信息]`）。禁止直接删除 POST 条目。

<\!-- 领域扩展：防御记忆（可选，启用后取消注释） -->
<\!-- ## 抗体清单 -->
<\!-- > DEV 阶段修改相关模块前必须查阅。本章节不计入行数上限，严禁压缩/精简。 -->
<\!-- - [AB-XXX] [模块名] 抗体描述（触发版本） -->

<\!-- ## 回归场景库 -->
<\!-- > REV 阶段审查代码变更时必须扫描。本章节不计入行数上限，严禁压缩/精简。 -->
<\!-- - [RS-XXX] [触发条件组合] → [现象]（修复版本） -->

## 最近变更
- v0.15.1: main.lua布局三连修复：(1)cellSize预留topReserve(100)+bottomReserve(50)再算: min(logW/GRID_W, max(1,availH-150)/GRID_H)，避免竖屏画布超出/横屏gridOffY为负 (2)gridOffY固定=topReserve=100，实现播放器-画布30px间距(gap=(100-40)/2=30) (3)attribution用math.max(gridBottom+25,barTop-25)锚定在工具栏上方而非画布下方
- v0.15.0: fluid.lua CA-lite重写: 研究7个参考落沙项目发现全部用纯CA而非N-S流体。删除Phase2(速度GS扩散)+Phase3(4次压力MAX迭代), 合并为Phase2-lite单次遍历(1-iter MAX拉取+gradient→velocity内联)。总遍历次数7→1, bbox padding 6→2, 圆形距离检查移除。species.lua/blow_wind/set_fluid/get_fluid零改动。压力传播从4格/帧降到1格/帧(冲击波变为逐帧波前)
- v0.14.1: fluid活跃区域裁剪改圆形: 方形bbox+2padding导致火焰扩散呈方形边界(Phase3 MAX传播被截断)。改为圆形裁剪(center+radius+distance check), padding从2增到6覆盖Phase3的4次迭代
- v0.14.0: windSplat高斯衰减+fluid活跃区域裁剪: (1)windSplat从硬圆均匀注入改为高斯衰减(sigma=radius/2,中心100%边缘~13%),修复粒子沿圆形笔刷轮廓运动的问题 (2)fluid.lua Phase1改为嵌套xy循环追踪活跃区域bbox(axMin/axMax/ayMin/ayMax), Phase2/3/4仅迭代bbox+2范围,小火~30x30活跃区减少~96%计算量, 无活跃cell时early-exit
- v0.13.0: fluid降频+风力修复: (1)main.lua fluidSkip计数器每2个sim tick调1次Fluid.step()减半S:时间(~180→~90ms) (2)windSplat去掉pressure=30/density=30注入(各向同性pressure经Phase3+4形成圆形涡旋+永不消散的自循环) (3)windSplat显式设windActive=true(去掉pressure后必须手动标记防止fluid.step early-exit)
- v0.12.1: hotfix死区+reset: (1)fluid.lua死区拓宽[123,129]/pr<=3/dn<=5覆盖所有integer dissipation固定点(128/124/pr=2/dn=2~5全是固定点) (2)universe.lua reset()清空8个wind/burn SoA数组+windActive/hasBurns标志(修复火后重置帧率不恢复)
- v0.12.0: 移动端性能优化第二轮(5项): (1)fluid.lua wind衰减死区修复windActive永不清零(125~127→126) (2)main.lua颜色缓存validate-on-read(Dust/Oil强制重算,其余比对species/ra/rb) (3)universe.lua Pass2内联代检查跳过已更新格子(省4字段拷贝+函数调用) (4)main.lua simAccum限制1步打断死亡螺旋(旧2步) (5)colors.lua移除第二次hash_noise减少缓存miss开销
- v0.11.0: 移动端纯代码性能优化(不降质量): (1)drawGrid ClearInt+跳过空格子(消除~50% SetPixelInt Lua->C++调用) (2)burns清零合并到fluid Phase1(消除tick中9万次冗余数组写入) (3)hasBurns+windActive标志实现fluid idle全跳过(无风火时跳过2.4M次运算) (4)blow_wind内联到tick热循环(消除~18k次/tick函数调用) (5)simTime累加修正(跨多sim步累加)+drawFPS性能面板显示S:/R:耗时
- v0.10.2: (1)默认BGM音量从0.5降至0.3(bgmVolume变量) (2)播放器右侧新增音量-/+按钮(26x26 smallBtn,步长0.1,范围0~1) (3)音量百分比标签(9pt)显示在-/+按钮上方 (4)handleMusicPlayerClick新增volDnBtn/volUpBtn点击处理,实时设置bgmSource.gain
- v0.10.1: (1)修复bgmToggle暂停逻辑: Stop/Play→PauseSoundType/ResumeSoundType保留播放位置 (2)bgmCheckAutoAdvance增加IsSoundTypePaused守卫防暂停时误切歌 (3)播放器UI重新设计: 40px磨砂深色面板(rgba40,38,48,210匹配toolbar风格)+32x32触控友好按钮+播放键圆形背景accent色+控制区居中(prev|play|next)+左侧曲名+右侧循环模式+底边2.5px薄进度条(替代旧版大进度条)
- v0.10.0: (1)AI生成3首钢琴古典舒缓BGM(Gentle Grains 2.4min / Drifting Sands 3.0min / Still Waters 4.0min) (2)音频后端:独立Scene+SoundSource,播放/暂停/切歌/3种循环模式(无循环/列表循环/单曲循环)/自动切歌 (3)NanoVG播放器UI:gridOffY区域半透明胶囊条(上一首|播放暂停|下一首|曲名+进度条|循环模式) (4)输入:MouseDown/TouchBegin中播放器区域优先于toolbar检查 (5)游戏命名"元素与沙盒"(category:simulation)
- v0.9.3: (1)project.json screen_orientation改portrait锁定竖屏 (2)grid与toolbar间隙添加致谢文本"Based on sandspiel.club by Max Bittker | MIT License"(drawAttribution函数) (3)性能HUD从4行精简为右上角胶囊FPS指示器(drawFPS函数,颜色随帧率:绿>=50/黄>=30/红<30) (4)修正nvgTextBounds调用(返回值而非传入table)
- v0.9.2: (1)重写undo/reset图标箭头几何(正确弧线+箭头方向) (2)元素全部改双字名(沙子/石头/虫子/天然气/克隆体/粉尘/石油/催化剂/基岩等) (3)橡皮擦从元素网格移到控制行独立按钮(擦除) (4)Wind按钮改名"风力" (5)Wind工具Bresenham插值修复离散圆圈
- v0.9.0: (1)undo系统: universe.lua新增push_undo/pop_undo/flush_undos(快照max50步) (2)修复拖拽画图进toolbar误触发按钮(drawingOnGrid标志,mousedown先判toolbar) (3)暂停/重置/回退按钮改NanoVG矢量图标(drawIconBtn) (4)Wind工具重写: windSplat注入鼠标移动方向速度(vx->wDy,vy->wDx匹配blow_wind swap)替代旧固定值方案
- v0.8.2: 修复Phase4对角线扩散bug: 因blow_wind的dx/dy交换(wx=wDy-126,wy=wDx-126), Phase4梯度赋值也需交换: wDx-=gy, wDy-=gx (之前反了导致冲击波走对角线而非径向)
- v0.8.1: fluid.lua新增Phase4压力梯度→速度转换(gradientSubtract), PRESSURE_GRAD_SCALE=0.15, 实现GPU的velocity.xy-=vec2(R-L,T-B)对应逻辑, 使压力差产生向外速度推动粒子形成爆炸冲击波
- v0.8.0: (1)fluid.lua重写: burns注入swap+scale匹配GPU gradientSubtract.glsl(velocity.yx+=burns*-25), BURN_VEL_SCALE=-0.06; (2)压力MAX传播4次交替迭代替代GS平均(保留峰值, 衰减0.90/格); (3)耗散调参(VEL 0.82, PRESS 0.80, DENSITY 0.90); (4)burns压力放大BURN_PRESSURE_AMPLIFY=50; (5)universe.lua y扫描方向修正为顶→底(匹配Rust 0..height)
- v0.7.0: (1)fluid耗散加快(DENSITY 0.92/VEL 0.90/PRESS 0.60/迭代1次) (2)Bresenham连续绘制 (3)护眼背景(暖米白0xFFDCEBF0)+网格边框 (4)UI工具栏美化。完成调查报告：species代码1:1正确，问题全出在fluid.lua扩散不足(GPU N-S vs CPU GS 1次迭代)导致压力传不开(无爆炸)、windDy累积(火焰右飘)
- v0.6.0: winds/burns SoA扁平化 — 8个flat数组替代table-of-tables，消除约630K次/帧string-key hash查找；get_fluid/set_fluid改为多值返回/参数；blow_wind改为直接传dx,dy整数
- v0.5.1: 修复性能HUD计时 — os.clock()在WASM返回0，替换为引擎Time API（GetSystemTime毫秒 + GetFramesPerSecond），同时修复randomseed
- v0.5.0: 性能全面优化 — (1) SetPixelInt替代SetPixel消除Color对象开销（22500次/帧float除法+字段赋值→1次int乘加）; (2) fluid.lua三遍→两遍合并（注入+耗散合为一遍）; (3) universe.lua列基址预计算+Species局部化; (4) colors.lua热路径优化（math.*局部引用、hash_noise内联、1/255→乘法）; (5) 性能HUD显示FPS/Sim耗时/Render耗时/Grid尺寸
- v0.4.1: 修复nvgCreateVideo类型错误: Texture2D→VideoTexture
- v0.4.0: 像素缓冲渲染优化 — Image:SetPixel→Texture2D:SetData→nvgCreateVideo+nvgImagePattern，网格渲染从数千draw call降为1次；参考原版render.js（regl texture+shader）确认方向正确
- v0.3.0: 修复重力方向（wind初始化126） + 性能优化（列合并渲染、GC减压tmpCell/tmpApi、get()返回引用、30Hz限频、fluid迭代4→2）+ SandApi前置声明修复LSP错误
- v0.2.0: sandspiel 核心移植完成（5模块：universe/species/fluid/colors/main）
- v0.1.0: 部署记忆系统，初始化项目结构

## 下一步
1. 用户TapTap扫码测试v0.15.0: 确认(1)火焰场景S:大幅下降 (2)爆炸冲击波仍有效(1-iter MAX+gradient) (3)Wind工具仍有效 (4)视觉效果可接受
2. 如效果不够: (a)爆炸太弱→加一次性径向blast (b)Wind太生硬→条件性启用1-pass速度扩散 (c)仍卡→降频2改3
3. 可能的后续: 保存/加载/分享功能、发布准备
