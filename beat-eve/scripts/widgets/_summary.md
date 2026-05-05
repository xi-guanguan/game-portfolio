# widgets/ — UI控件与工具层

> 战斗控件、视觉特效、弹窗组件、开发者工具。
> **总计: 36 文件 (含 debug_tabs/ 11文件), ~13264 行**

## 文件索引

### 战斗控件
| 文件 | 行数 | 说明 |
|------|------|------|
| RhythmTrackV3.lua | 807 | 双向音波对撞律动条（判定线居中，对称音波） |
| RhythmTrackV2.lua | 775 | 无限滚动律动条（BGM驱动，拍点左移） |
| BattleTextFX.lua | 718 | 判定文字特效（Perfect/Hit抛射碎裂，Miss颤抖淡出） |
| ParticleWidget.lua | 576 | NanoVG粒子效果（喷射、弧形波、冲击波、闪光） |
| BattleLogWidget.lua | 285 | 战斗日志上推控件（底部出现、淡出滑走） |
| SkillTooltipWidget.lua | 278 | 技能按钮多行详情浮层（NanoVG全局组件） |
| BattleSideAnnounce.lua | 178 | 双侧报幕系统（左玩家/右敌方，文字淡入淡出） |
| BattleStatusBar.lua | 150 | 中间状态栏（带边框，单行文字实时覆盖） |
| FloatingTextWidget.lua | 109 | 浮动文字效果（伤害数值弹出） |

### 背景与视觉特效
| 文件 | 行数 | 说明 |
|------|------|------|
| StageBackgroundWidget.lua | 382 | 舞台背景（渐变天空+聚光灯+飘浮粒子+段落驱动） |
| TitleBackgroundWidget.lua | 216 | 标题背景（浮动音符+脉冲光环+星光） |
| MapGraphWidget.lua | 472 | 地图网状图渲染（节点连线+状态高亮+Boss标记） |

### 弹窗与模态组件
| 文件 | 行数 | 说明 |
|------|------|------|
| PauseMenu.lua | 625 | 通用暂停菜单（音量+缩放+继续/返回） |
| DialogueModal.lua | 368 | 美少女游戏风格对话框（暗幕+立绘+打字机文字） |
| CareerModal.lua | 312 | 比赛生涯弹窗+最近战绩全屏弹窗 |
| SpeechBubble.lua | 247 | 语音气泡组件（教学战斗用） |
| NavigationOverlay.lua | 228 | 地图导航弹出面板 |
| EncyclopediaModal.lua | 171 | 乐录弹窗（持有技艺/乐器展示） |

### 核心绘图组件
| 文件 | 行数 | 说明 |
|------|------|------|
| DMPanel.lua | 266 | DrawingMachine渲染面板（继承UI.Panel，支持预设/配置键） |

### 开发者工具
| 文件 | 行数 | 说明 |
|------|------|------|
| MaterialEditOverlay.lua | 1037 | 实时材质编辑浮窗（拖拽+全参数+预设切换） |
| UIEditOverlay.lua | 1009 | UI可视化编辑模式（PPT式拖拽调整立绘/背景位置） |
| UITextureTestModal.lua | 943 | 新UI预览弹窗（画廊+纹理调参+面板预设） |
| DebugPanel.lua | 531 | GM数据编辑面板（多Tab运行时编辑+持久化） |
| DevTestModal.lua | 381 | 开发者测试弹窗（快速启动战斗/技艺测试） |
| PerfMonitor.lua | 378 | 性能监控浮层（FPS+内存+DrawCall+Profiler） |

### debug_tabs/ 子目录
| 文件 | 行数 | 说明 |
|------|------|------|
| UIStyleLabTab.lua | 1346 | UI画图机实验台（配方实验+UI配置面板+用户方案） |
| _Shared.lua | 244 | 共享工具（颜色常量+SliderRow+参数构建器） |
| UILayoutTab.lua | 189 | UI布局Tab（可视化编辑模式入口） |
| AudioTab.lua | 172 | 音效Tab（音量+SFX试听+节拍偏移） |
| EventsTab.lua | 158 | 事件Tab（事件参数编辑+深层覆写） |
| MapTab.lua | 124 | 地图Tab（权重+难度缩放+层数编辑） |
| EnemiesTab.lua | 116 | 敌人Tab（HP/伤害/防御/AI权重编辑） |
| SkillsTab.lua | 93 | 技艺Tab（参数+叠加次数+品质） |
| InstrumentsTab.lua | 93 | 乐器Tab（参数+品质分级） |
| ShopTab.lua | 90 | 商店Tab（价格区间+休息费用） |
| LogTab.lua | 79 | 日志Tab（DataOverride操作日志） |

## 关键依赖

- `urhox-libs/UI` — 所有Widget基类
- `core.DrawingMachine` + `core.UIMaterialConfig` — 程序化渲染链
- `core.DataOverride` — 调试面板数据持久化
- `DebugPanel` 延迟加载各 `debug_tabs/*` 模块
