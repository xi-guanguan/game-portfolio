# 版本历史

> AI 每次 POST-2 git commit 后自动追加到表头。最新版本在最上面。
> 用户可直接说"回退到 vX.X.X"。

| 版本 | 日期 | 变更摘要 |
|------|------|---------|
| v0.15.4 | 2026-04-18 | 布局从barTop反向推算: gridOffY=barTop-55-canvasH，致谢上方30px=画布下方，画布上方30px=播放器，cellSize限=(barTop-125)/GRID_H |
| v0.15.3 | 2026-04-18 | drawMusicPlayer py公式改为gridOffY-playerH-30: 间距固定30px，播放器随画布居中下移但始终紧贴画布上方30px |
| v0.15.2 | 2026-04-18 | gridOffY居中公式: topReserve+max(0,floor(extra/2))，消除竖屏画布下方堆积的大量空白(extra平均分配到上下) |
| v0.15.1 | 2026-04-18 | main.lua布局修复: cellSize预留top/bottomReserve(100+50)避免竖屏溢出, gridOffY=100固定(播放器-画布30px间距), attribution用math.max锚定在工具栏上方 |
| v0.15.0 | 2026-04-17 | fluid.lua CA-lite重写: 删除Phase2(速度扩散)+Phase3(4次压力MAX), 合并为1次遍历(1-iter MAX+gradient→velocity), 总遍历7→1次, species/blow_wind零改动 |
| v0.14.1 | 2026-04-17 | fluid活跃区域裁剪从方形bbox改圆形(center+radius+distance check, padding 2→6), 消除火焰燃粉尘时方形扩散边界 |
| v0.14.0 | 2026-04-17 | windSplat高斯衰减(sigma=radius/2,中心强边缘弱,修复粒子沿圆形笔刷轮廓跑) + fluid活跃区域bbox裁剪(Phase2/3/4仅迭代活跃区+2padding,小火减少~96%计算量) |
| v0.13.0 | 2026-04-17 | fluid降频每2帧1次(S:减半~90ms) + windSplat去掉pressure/density注入(修复圆形涡旋+持续太久) + windSplat显式设windActive(防early-exit) |
| v0.12.1 | 2026-04-17 | hotfix: fluid.lua死区拓宽[123,129]/pr<=3/dn<=5覆盖所有integer固定点 + universe.lua reset()清空wind/burn SoA数组(修复火后/重置后帧率永不恢复) |
| v0.12.0 | 2026-04-17 | 移动端性能优化第二轮: wind衰减死区(修复windActive永不清零) + 颜色缓存validate-on-read(Dust/Oil强制重算) + Pass2内联代检查跳过已更新格子 + simAccum限制1步打断死亡螺旋 + 移除第二次hash_noise |
| v0.11.0 | 2026-04-17 | 移动端纯代码性能优化(不降质量): drawGrid ClearInt+跳过空格子 + burns清零合并fluid Phase1 + hasBurns/windActive idle跳过 + blow_wind内联tick + simTime累加+性能面板S:/R: |
| v0.10.2 | 2026-04-17 | BGM音量控制: 默认音量降至30% + 播放器右侧新增-/+按钮(步长10%, 范围0~100%) + 百分比标签 |
| v0.10.1 | 2026-04-17 | BGM暂停修复(PauseSoundType/ResumeSoundType保留播放位置) + 播放器UI重新设计(40px磨砂深色面板+32x32触控按钮+播放键圆形背景+居中控制区+底边薄进度条) |
| v0.10.0 | 2026-04-16 | BGM播放器: 3首AI生成钢琴BGM(Gentle Grains/Drifting Sands/Still Waters) + NanoVG播放器UI(上一首/播放暂停/下一首/曲名进度条/循环模式) + 游戏命名"元素与沙盒" |
| v0.9.3 | 2026-04-16 | 竖屏锁定(portrait), grid-toolbar间隙添加MIT致谢文本, 性能HUD精简为右上角胶囊FPS指示器(颜色随帧率变化) |
| v0.9.2 | 2026-04-16 | 重写undo/reset图标箭头几何, 元素全部改双字名(沙子/石头/虫子等), 橡皮擦移到控制行独立按钮, Wind改名风力, Wind Bresenham插值修复离散圆圈 |
| v0.9.0 | 2026-04-16 | 4项改进: (1)undo系统(universe快照push/pop max50步) (2)修复拖拽进toolbar误触发(drawingOnGrid标志) (3)暂停/重置/回退按钮改NanoVG矢量图标 (4)Wind工具重写为windSplat(注入鼠标方向速度) |
| v0.8.2 | 2026-04-16 | 修复Phase4对角线扩散bug: 梯度赋值交换(wDx-=gy, wDy-=gx)匹配blow_wind的dx/dy swap，冲击波从对角线改为径向扩散 |
| v0.8.1 | 2026-04-16 | fluid.lua新增Phase4: 压力梯度→速度转换(gradientSubtract), GRAD_SCALE=0.15, 实现爆炸冲击波(压力差→向外速度→推动粒子) |
| v0.8.0 | 2026-04-16 | fluid.lua重写: burns注入swap+scale匹配GPU(velocity.yx+=burns*-25), 压力MAX传播4次迭代替代GS平均, 耗散调参(VEL0.82/PRESS0.80), burns压力放大x50; universe.lua y扫描修正为顶→底 |
| v0.7.0 | 2026-04-16 | fluid耗散调参+Bresenham连续绘制+护眼背景(暖米白)+UI工具栏美化; 完成调查报告:species代码1:1正确,问题在fluid.lua扩散不足(GPU N-S vs CPU GS) |
| v0.6.0 | 2026-04-15 | winds/burns SoA扁平化: 8个flat数组替代table-of-tables, 消除~630K次/帧string-key hash查找; get_fluid/set_fluid改为多值返回/参数 |
| v0.5.1 | 2026-04-15 | 修复性能HUD计时: os.clock()在WASM返回0, 替换为引擎Time API(GetSystemTime+GetFramesPerSecond) |
| v0.5.0 | 2026-04-15 | 性能全面优化: SetPixelInt替代SetPixel, fluid三遍→两遍合并, universe列基址预计算, colors热路径局部化+内联hash, 性能HUD |
| v0.4.1 | 2026-04-15 | 修复 nvgCreateVideo 类型错误: Texture2D→VideoTexture, Initialize(w,h) 初始化 |
| v0.4.0 | 2026-04-15 | 像素缓冲渲染优化: Image+VideoTexture+nvgCreateVideo, 网格渲染从数千draw call降为1次 |
| v0.3.0 | 2026-04-15 | 修复重力方向(wind初始化126) + 性能优化(列合并渲染/GC减压/get()引用/30Hz限频/fluid迭代减半) + SandApi前置声明 |
| v0.2.0 | 2026-04-15 | sandspiel核心移植: universe.lua(框架) + species.lua(17元素) + fluid.lua(风力) + colors.lua(颜色) + main.lua(渲染入口) |
| v0.1.0 | 2026-04-15 | 部署记忆系统，初始化项目结构 |
