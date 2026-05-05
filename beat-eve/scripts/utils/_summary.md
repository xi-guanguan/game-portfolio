# utils/ — 工具函数

> 通用工具函数，供 screens/ 和 widgets/ 调用。
> **总计: 1 文件, ~268 行**

## 文件索引

| 文件 | 行数 | 说明 |
|------|------|------|
| LootUtils.lua | 268 | 战利品抽取工具：技艺/乐器品质概率、去重筛选、商店价格计算 |

## 主要入口

```lua
LootUtils.RollSkillTier(layer)              -- 按层级抽技艺品质
LootUtils.PickSkills(tier, count, exclude)   -- 选择技艺（去重）
LootUtils.PickInstruments(tier, count, exclude) -- 选择乐器（去重）
LootUtils.RollShopPrice(type, tier)          -- 计算商店价格
```

## 依赖

- `data.SkillData` / `data.InstrumentData` — 数据源
- `data.MapData` — 品质概率表
- `core.SeedManager` — 确定性随机
- `core.GameRun` — 当前持有装备（去重用）
