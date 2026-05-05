# data/ — 静态数据层

> 游戏核心配置：敌人、技艺、乐器、地图、教学文案。
> **总计: 10 文件, ~2074 行**

## 文件索引

| 文件 | 行数 | 说明 |
|------|------|------|
| SkillData.lua | 408 | 全部32个技艺（入门13/进阶13/专精6），含效果参数和叠加上限 |
| InstrumentData.lua | 323 | 全部26个乐器（初始1/普通7/调校7/定制7/典藏4），含可调参数 |
| EnemyData.lua | 275 | 11种敌人（教学+tier-0+普通+精英+Boss），含HP/伤害/AI权重 |
| MapGenerator.lua | 554 | 竖向网状地图随机生成器（18层，自动连边算法） |
| MapData.lua | 234 | 地图节点类型定义（6种节点）+ 品质概率表 |
| TutorialDialogues.lua | 106 | 教学对话文案（事件对话+气泡对话，音乐老师+主角白川泠） |
| PortraitData.lua | 59 | 角色立绘路径管理（主角固定，敌人按tier随机） |
| IntroNarrativeData.lua | 55 | 战斗前奏叙事文案（每种敌人2句随机） |
| baked_overrides.lua | 40 | 项目级数据覆盖配置（由DebugPanel生成） |
| ExecutionData.lua | 20 | 斩杀机制数据（BGM结束时HP流失惩罚比例） |

## 关键依赖

- **对外依赖**: `core.SeedManager`(确定性随机) + `core.DataOverride`(运行时覆盖)
- **内部依赖**: `MapGenerator` → `MapData`
- **被广泛引用**: SkillData/InstrumentData/EnemyData 被 screens/ 和 widgets/ 大量使用

## 数据获取入口

```lua
EnemyData.Get(id)           -- 获取敌人配置（含DataOverride覆盖）
SkillData.Get(id)           -- 获取技艺配置
InstrumentData.Get(id)      -- 获取乐器配置
MapGenerator.Generate()     -- 生成18层网状地图
MapData.GetSkillQuality(layer)  -- 某层技艺品质概率
```
