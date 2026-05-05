# UrhoX 游戏项目 — 项目核心记忆

> AI 自维护，每次 POST 自动更新。详细规则见 memory-system skill。

## 当前状态
- 版本: 0.15.4
- 进度: 布局全部锚定到致谢文字，构建通过
- 上次交付: v0.15.4: gridOffY改为从barTop反向推算: 致谢文字锚定barTop-25，画布底部=barTop-55(上方30px)，gridOffY=barTop-55-canvasH，cellSize垂直上限=(barTop-125)/GRID_H。播放器紧贴画布上方30px不变

## 用户画像摘要
- 偏好简洁直接，跳过了人格初始化
- 审美：禁用引擎UI库，纯NanoVG手绘；全项目禁用emoji
- 开发方式：要求1:1忠实移植原项目代码

## 预测下一步
- likely_next_task: 用户TapTap扫码测试v0.15.4布局: 确认(1)致谢文字紧靠工具栏上方25px (2)画布底部距致谢文字30px (3)播放器紧贴画布上方30px (4)三者作为整体下沉到屏幕下方
- 相关文件: scripts/main.lua(布局锚定公式)
- 如果仍有问题: (a)播放器贴顶→gridOffY太小→barTop太小→toolbar太高，检查computeToolbarLayout (b)画布太小→cellSize被125限制住，125=40+30+30+25，可适当缩小

## 恢复指令（新会话必执行）
1. 读本文件 → 获取项目状态和避雷清单
2. 读 `docs/memory-index.md` → 恢复项目上下文
3. 读 `docs/persona.md` → 加载用户画像和偏好
4. 自测：项目是什么？上次做了什么？下一步？不够清楚就多读文件
5. 如有 likely_next_task → 预加载相关文件
6. 详细规则见 memory-system skill（`**/skills/memory-system/SKILL.md`）

## 避雷清单
- POST 是记忆存活唯一入口，每次交付后必须执行 3 步 POST
- 项目内容文档（GDD、设计、档案等）使用中文命名，记忆核心文件（memory-index.md、persona.md、versions.md）保持英文
- sandspiel 移植：Rust Copy 语义 → Lua 需手动 field-by-field 拷贝；u8 wrapping → %256
- sandspiel 移植：Rust unsafe transmute → SPECIES_FROM_U8 查表替代
- sandspiel 移植：WebGL Navier-Stokes 不可用 → CPU Gauss-Seidel 4次迭代近似
- NanoVG 无 pixel buffer API → 用 Image+VideoTexture+nvgCreateVideo 像素缓冲渲染（1 draw call）
- nvgCreateVideo 需要 VideoTexture（Texture2D 子类），不接受普通 Texture2D！用 VideoTexture:Initialize(w,h) 初始化
- nvgCreateVideo 创建的是引用（非拷贝），每帧更新 VideoTexture 数据自动反映到 NanoVG
- Image:SetPixelInt(x,y,uint) 比 SetPixel(x,y,Color) 快得多（避免 Color 对象字段赋值+float除法），uint 格式 0xAABBGGRR
- ClearInt 使用 ABGR 字节序，当前空格子背景为 0xFFDCEBF0（暖米白 R=240,G=235,B=220）
- colors.lua 的 LSP undefined-doc-name 误报 → 文件顶部加 @diagnostic disable
- wind 初始化必须用 126（中性值），不能用 0！0 会导致 blow_wind 计算出 wx=-126，所有粒子被吹向左上
- universe.lua 中 SandApi 类必须前置声明（在 tick() 之前），否则 LSP 报 undefined-global
- tick() 扫描方向必须从底向上（y=h-1 to 0），否则沙子不能正确下落
- tick() 热循环中避免创建临时 table，用可复用的 tmpCell/tmpApi 减少 GC 压力
- SandApi:get() 返回直接引用（非拷贝）是安全的，因为 species.lua 中 set() 是 field-by-field 拷贝
- 仿真帧率需限制（30Hz + max 1步/渲染帧），避免死亡螺旋
- os.clock() 在 WASM 环境返回 0，计时必须用引擎 time:GetSystemTime()（毫秒），FPS 用 time:GetFramesPerSecond()
- winds/burns 已改为 SoA 扁平数组：windDx/windDy/windPressure/windDensity/burnDx/burnDy/burnPressure/burnDensity，不再是 table-of-tables
- get_fluid() 返回 4 个值 (dx, dy, pressure, density)，不再返回 table 引用
- set_fluid() 接受 4 个参数 (dx, dy, pressure, density)，不再接受 table
- blow_wind() 接受 (cell, wDx, wDy, api)，不再接受 wind table
- 调查结论(v0.7.0): species.lua 所有17种元素逻辑与原作Rust 1:1一致，问题全在fluid.lua
- 火焰右飘根因: set_fluid dy=150 -> windDy累积 -> wx=windDy-126持续为正 -> blow_wind向右吹。原作GPU shader能快速扩散掉能量，我们CPU 1次迭代扩散不够
- 无爆炸根因: pressure通过1次Gauss-Seidel每帧只传播1格，衰减0.60/帧，到达隔壁Dust时远低于120阈值。原作GPU压力求解器同帧内传播到大范围
- burns注入语义: 我们是 winds += burns (累加)，原作是GPU shader混合。累加导致windDy快速饱和到255
- tick() Pass1 y扫描方向: 原作上到下(0..h)，我们下到上(h-1..0)，可能影响风吹对称性
- 禁止再对species.lua做"1:1修正"式大改 -- 已验证species代码与原作一致，问题在fluid层
- fluid.lua v0.8.0: burns注入必须swap(burns.dy->windDx, burns.dx->windDy)并乘BURN_VEL_SCALE=-0.06，匹配GPU的velocity.yx+=burns*-25
- fluid.lua v0.8.0: 压力用MAX传播(保留峰值)而非GS平均(抹平峰值)，4次交替方向迭代，衰减0.90/格
- universe.lua v0.8.0: tick() y扫描方向必须从0到h-1(顶→底)，匹配Rust原作for y in 0..height
- fluid.lua v0.8.1: Phase4压力梯度→速度(gradientSubtract)是爆炸冲击波的核心! 没有这步pressure再高也不会推动粒子(blow_wind只看windDx/windDy)
- fluid.lua v0.8.2: Phase4梯度→速度赋值必须交换! 因blow_wind有dx/dy swap(wx=wDy-126,wy=wDx-126)，x梯度gx必须写入wDy(控制水平风)，y梯度gy必须写入wDx(控制垂直风)。反过来会导致对角线扩散
- Wind工具不是Species! 原作中Wind设selectedElement=-1，paint.js跳过绘制，通过fluid.js splat注入鼠标移动方向(dx*10,dy*10)的速度高斯场。我们的windSplat函数注入鼠标delta到windDx/windDy(注意blow_wind swap: vx→wDy, vy→wDx)
- undo快照是全cells数组的field-by-field拷贝(species/ra/rb/clock)，max 50步，push_undo在mousedown/touchbegin(在grid上)和reset前调用
- drawingOnGrid标志: mousedown/touchbegin在grid上时设true，防止拖拽进toolbar时误触发按钮选择
- NanoVG arc方向常量: NVG_CW(=2)和NVG_CCW(=1)，不是NVG_DIR_CW!
- BGM播放器: 3首OGG在assets/audio/，SoundSource挂在独立Scene的Node上(不影响游戏场景)，looped=false由bgmCheckAutoAdvance手动管理循环
- BGM播放器UI: drawMusicPlayer()在gridOffY区域绘制磨砂深色面板(40px)，handleMusicPlayerClick()在MouseDown/TouchBegin中优先于toolbar检查
- Sound.length获取音频总时长(秒)，bgmSource.timePosition获取当前播放位置(秒)
- BGM暂停/恢复: 必须用audio:PauseSoundType("Music")/ResumeSoundType("Music")，不能用Stop()/Play()（会丢失播放位置）
- bgmCheckAutoAdvance: 必须检查IsSoundTypePaused防止暂停状态下误触发自动切歌
- blow_wind已内联到tick() Pass1(v0.11.0): 不再有独立blow_wind函数，风力逻辑直接在tick热循环中执行，减少~18k次/tick函数调用开销
- burns清零已移到fluid.lua Phase1(v0.11.0): tick()不再清零burns数组，fluid.step()在Phase1读取burns后立即清零，语义不变但消除tick中9万次冗余写入
- hasBurns/windActive标志(v0.11.0): universe.hasBurns由set_fluid()注入时置true，fluid.step()清零；universe.windActive由fluid.step()检测wind/pressure后设置。两者都为false时fluid.step()提前return跳过全部4-phase运算
- drawGrid ClearInt(v0.11.0): 用Image:ClearInt(0xFFDCEBF0)一次C++调用清整图，只对非Empty格子调SetPixelInt，空画布时SetPixelInt调用从22500降至0
- perfStats.simTime累加(v0.11.0): HandleUpdate中simTotal跨多个sim步累加，循环结束后一次性写入perfStats.simTime，drawFPS显示"S:xx R:xx"耗时
- fluid.lua wind死区(v0.12.0): dissipation后dx在[125,127]snap到126, pr<=1→0, dn<=1→0; 否则integer floor(127*0.82)=127永远不到126导致windActive永不清零
- 颜色缓存validate-on-read(v0.12.0): SoA数组cacheSpecies/cacheRa/cacheRb/cacheColor, drawGrid中比较cell的species/ra/rb与缓存, 命中直接用cacheColor[idx]; Dust/Oil有M.time依赖必须强制重算
- simAccum限1步非2步(v0.12.0): 2步cap导致死亡螺旋(低帧→累积2步→更低帧), 1步cap打断螺旋(粒子卡顿时稍慢但帧率恢复更快)
- Pass2代检查内联(v0.12.0): 在tmpCell拷贝前检查(src.clock-gen)%256~=1, 跳过已更新格子省4次field拷贝+函数调用
- colors.lua第二次hash_noise已移除(v0.12.0): lightness*=(0.975+n2%1000*0.000025)变化极微(0.975~1.0), 视觉差异可忽略
- 死区范围必须覆盖所有integer dissipation固定点(v0.12.1): velocity 0.82→固定点|d|<=2即[124,128]，用[123,129]; pressure 0.80→固定点pr<=2，用pr<=3; density 0.90→固定点dn<=5，用dn<=5。太窄(如[125,127])会导致128等值永不衰减
- reset()必须清空wind/burn SoA数组(v0.12.1): 原来只清cells不清wind，导致火后重置帧率不恢复。8个SoA数组(windDx/Dy/Pressure/Density + burn同)全部归零+windActive/hasBurns=false
- fluid降频(v0.13.0): fluidSkip计数器每2个sim tick才调1次Fluid.step()，S:时间减半(~180→~90ms)，风扩散稍慢但可接受
- windSplat禁止注入pressure/density(v0.13.0): 各向同性pressure经Phase3 MAX传播+Phase4梯度→速度会产生径向发散速度，覆盖方向性速度注入形成圆形涡旋；且pressure→velocity→pressure自循环使涡旋永不消散
- windSplat必须显式设windActive=true(v0.13.0): 去掉pressure/density注入后，windSplat不再触发hasPressure路径，必须显式标记windActive防止fluid.step() early-exit跳过速度扩散
- windSplat必须用高斯衰减不能用硬边圆形(v0.14.0): 均匀注入导致圆形边界内所有粒子同方向运动、沿轮廓走。高斯(sigma=radius/2)让中心强边缘弱产生自然流体推力
- fluid活跃区域裁剪必须用圆形不能用方形(v0.14.0→v0.14.1): 方形bbox+2padding导致火焰扩散呈方形边界(Phase3 MAX传播被bbox边界截断)。改为圆形: center=(axMin+axMax)/2, radius=sqrt(halfW^2+halfH^2)+6, Phase2/3/4内循环加距离检查ddx2+ddy2<=R2。padding从2增到6覆盖Phase3的4次迭代+邻居访问
- v0.15.0 CA-lite重写: 删除Phase2(速度GS扩散)和Phase3(4次压力MAX迭代), 合并为Phase2-lite(1次遍历: 1-iter MAX拉取 + gradient→velocity内联)。总遍历次数7→1。圆形裁剪移除(1次遍历无方形边界问题), bbox padding 6→2(只需1格邻居访问)
- CA-lite设计决策: 研究了7个参考落沙项目(FallingSandJava/ProjectSand/sandbox/Sand/sand-game/JustAnotherSandGame), 全部使用纯元胞自动机而非N-S流体。选择"替换fluid层,species不动"方案: set_fluid/get_fluid/blow_wind接口全部不变,只改fluid.step()内部实现
- CA-lite压力传播变慢: 原4-iter MAX每帧传播4格, 现1-iter每帧传播1格。爆炸冲击波从"即时"变为"逐帧扩散波前"(压力255到达d=4需要4帧而非1帧)。视觉上可能反而更好(可见波前)
- CA-lite无速度扩散: 删除Phase2 GS扩散后,火焰速度只存在于火焰格子本身不会扩散到邻居。但火焰每帧在所有火焰位置注入速度,覆盖了火焰区域。Wind工具靠Gaussian splat半径覆盖,无需GS扩散
- main.lua布局: GRID_W=GRID_H=150(正方形网格),竖屏手机时cellSize=logW/150,画布=logW×logW正方形,画布下方有大量空白区域→需要预留bottomReserve才能让画布撑满可用高度
- main.lua cellSize必须先预留topReserve+bottomReserve再计算: cellSize=min(logW/GRID_W, max(1, availH-top-bottom)/GRID_H)。不预留会导致画布超出reserved区域或横屏时gridOffY为负
- main.lua attribution定位用math.max(gridBottom+25, barTop-25): max取两者中更靠近工具栏的值。用math.min会取靠近画布的值，导致工具栏上方有大片空白
- 音乐播放器-画布间距公式: gap=(gridOffY-playerH)/2。playerH=40，gap=30px →gridOffY=100。但gridOffY不能固定100，应用居中公式
- gridOffY固定=topReserve会导致宽度受限的竖屏画布下方堆积大量空白(extra全部在下方)。正确做法: gridOffY=topReserve+max(0,floor(extra/2))，平均分配上下空白
- drawMusicPlayer py公式必须用`gridOffY-playerH-30`而非`(gridOffY-playerH)*0.5`: 后者使gap=gridOffY/2-20，gridOffY每增2px间距增1px，居中后间距从30暴增到62px。固定30px公式使间距与gridOffY解耦，播放器始终紧贴画布上方
- 布局必须从barTop反向推算(v0.15.4): gridOffY=barTop-55-canvasH(55=30+25)，cellSize垂直限=(barTop-125)/GRID_H(125=playerH40+gap30+gap30+textHalf25)。不能用topReserve/bottomReserve正向计算，会导致致谢文字远离工具栏飘在中间

## 工作流模板（收到任务后立即创建）

**核心原则：POST 前置，不是后置。** 收到任何非纯讨论的任务后，第一个动作就是用 TodoWrite 创建包含 POST 的完整工作流。这样即使后续上下文被冲，POST 条目仍然存在，AI 会被未完成的 todo 驱动继续执行。

```
TodoWrite([
  { content: "DEV: [具体任务描述]", status: "in_progress" },
  { content: "POST-1 更新记忆：CLAUDE.md（状态+避雷）+ memory-index.md（变更记录）+ persona.md（用户特征）", status: "pending" },
  { content: "POST-2 持久化：versions.md 追加版本行 + git add + commit", status: "pending" },
  { content: "POST-3 同步随行记忆：合并写入 .agent/memory-runtime/（persona + antibodies + preferences）", status: "pending" }
])
```

**强制判定原则**：每个 POST 步骤执行时必须做"执行/跳过"判定：
- 执行 → 正常完成并标记 completed
- 跳过 → 必须在 TodoWrite 条目中标注理由，如 `POST-3 [判定跳过: 小调整无跨项目信息]`
- 禁止：直接删除 POST 条目、不做判定就跳过、因为"上次跳过了"这次也跳过

**小调整可简化判定**: POST-1 简写 + POST-2，POST-3 判定跳过并标注理由。
