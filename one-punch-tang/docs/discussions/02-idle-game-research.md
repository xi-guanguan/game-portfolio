# 02 放置/点击游戏行业调查

> 调查时间：2026-04-06

## 核心循环（行业黄金公式）

```
点击/挂机 → 赚币 → 买升级 → 自动化 → 数值撞墙 → 转生(Prestige) → 永久加成 → 更快地重来
```

## 七大关键机制

| # | 机制 | 说明 | 和咱游戏的关系 |
|---|------|------|---------------|
| 1 | **点击→挂机过渡** | 开局手动点，逐渐解锁自动化 | 核心——唐僧从一拳秒杀到自动清场 |
| 2 | **指数成本 + 线性产出** | 升级越来越贵，推动转生 | 必须有的数值骨架 |
| 3 | **离线收益（有上限）** | 关了游戏也在赚，但有封顶 | 提高留存的利器 |
| 4 | **转生(Prestige)系统** | 重置换永久加成，制造"二周目爽感" | 叙事上可包装成"重走西天路" |
| 5 | **多层升级树** | 装备/伙伴/技能多条线 | 四个徒弟天然就是四条线 |
| 6 | **里程碑解锁** | 到达某阶段解锁新内容 | 八十一难 = 81 个天然里程碑 |
| 7 | **限时活动/挑战** | 保持长期活跃 | 后期再加 |

## 数值设计要点

### 成本公式

```
cost_next = cost_base × (rate_growth) ^ owned
production_total = (production_base × owned) × multipliers
```

### 数值膨胀控制

- **新手期**：线性公式（属性值 = 基础值 + 系数 × 投入资源）
- **中期**：二次公式（技能解锁后的质变节点）
- **后期**：对数公式（边际效益骤减，推动转生）

### Prestige 转生设计

- 转生货币可基于：最大收入 / 累计收益 / 本轮购买数量
- 大多数用分数指数（平方根/立方根），而非对数
- 转生间隔要有节奏感——慢和快交替，不能全是匀速爬坡
- 叙事包装很重要（如 Trailer Park Boys 把转生包装成"被抓进监狱"）

## 2025-2026 行业趋势

- **混合玩法**：放置 + RPG / 放置 + Roguelike / 放置 + 塔防
- 纯点击已不够，需要在"放置骨架"上嫁接有趣次级玩法
- UI 更精致，但核心循环依然是 earn → upgrade → automate → prestige
- 碎片化适配：竖屏、极短反馈周期、每分钟都有收获感

## "一拳"IP 的独特设计机会

知乎讨论的核心矛盾：**主角太强了，怎么做出挑战感？**

现有一拳超人手游的解法：不让你用埼玉 / 让埼玉迟到。

**咱们的解法**：反过来——爽就完事了。放置游戏本来就不需要挑战感，要的是成长感和数值爆炸的爽感。一拳秒杀 = 完美适配放置品类。

## 参考资料

- [Idle Clicker Games: Best Practices](https://games.themindstudios.com/post/idle-clicker-game-design-and-monetization/)
- [The Math of Idle Games, Part I](https://www.gamedeveloper.com/design/the-math-of-idle-games-part-i)
- [The Math of Idle Games, Part III](https://www.gamedeveloper.com/design/the-math-of-idle-games-part-iii)
- [Top 7 Idle Game Mechanics](https://mobilefreetoplay.com/top-7-idle-game-mechanics/)
- [放置类游戏和放置性 - indienova](https://indienova.com/indie-game-news/idle-games-and-incremental/)
- [七大放置游戏机制 - 玩匠16p](https://news.16p.com/871581.html)
- [如何把一拳超人做成游戏 - 知乎](https://www.zhihu.com/question/38257276)
- [从零开始实现放置游戏 - CSDN](https://blog.csdn.net/lyosaki88/article/details/107458099)
