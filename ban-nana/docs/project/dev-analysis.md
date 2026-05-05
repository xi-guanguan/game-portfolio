# 开发反思与实施方案

> 2026-04-11 | 模块化重构完成后的阶段性复盘

---

## 一、现状诊断

**我们有什么**：11 个模块的骨架 + 6 张占位精灵 + 一份极其详细的设计文档。

**我们缺什么**：一个能让人玩进去、想回来的最小闭环。

当前代码只实现了"种→收→架→卖"的单线流程，没有顾客、没有收银台、没有解锁。问题不在于功能少，而在于**缺少让玩家产生"再跑一趟"冲动的反馈回路**。Monkey Mart 的核心爽感不是种香蕉，而是"货架空了→顾客在等→我赶紧跑过去补货→钞票哗哗进账→解锁新东西"这个**紧迫-满足**循环。

---

## 二、可能遇到的问题

### 1. 范围失控（最大风险）

设计文档写了 6 个摊位、加工链、喂养链、工人系统、广告系统……全做完再测试，周期会拉得很长。Kolibri Games（Idle Miner Tycoon 开发商）的经验是：**8 周出 MVP，只测 Day 1 留存，什么社交/IAP/云存档全砍掉**。他们用这个方法做到了 75% 的次日留存。

### 2. "看着不像游戏"

NanoVG 程序化绘制 + AI 生图的混合管线，风格一致性是个挑战。Monkey Mart 的美术是统一的 3D 预渲染精灵，视觉非常整体。我们目前 6 张 AI 生图和 NanoVG 画的菱形地砖，风格差异明显。

### 3. NanoVG 性能天花板

当地图扩大、实体增多（顾客 5-10 个 + 工人 + 动物 + 作物 + 货架），每帧 draw call 会快速增长。NanoVG 本身是矢量绘图库，不是游戏精灵引擎——没有 batch rendering。需要做视口裁剪，否则大地图会卡。

### 4. 交互手感的"一念之差"

"路过即拿 / 停下才放"这个不对称设计是 Monkey Mart 的精髓，但实现起来细节很多：速度阈值多少算"停下"？多远算"路过"？手感差一点点，要么觉得"怎么拿不到"，要么觉得"总是误拾取"。

---

## 三、方案：常规路线优先

参考 Kolibri Games 的方法论和 Monkey Mart 的实际产品，建议**分三个版本递进**，每个版本都是可玩的、可测试的：

### v0.1.0 — 最小经济闭环（MVP）

**目标**：一个能跑通"赚钱→花钱→赚更多钱"的闭环。

| 要做 | 说明 |
|------|------|
| 顾客系统 | 3-5 个顾客循环进出，走到货架取货，走到收银台排队 |
| 收银台 | 玩家走过去 → 钞票被吸走 → 入账 |
| 解锁气泡 | 至少 1 个解锁点（玉米摊位），钞票吸出动画 |
| 地图扩大 | 从 10x8 扩到约 16x12，商店区+农场区分开 |
| 停留交互（DwellSystem） | 统一"停下才触发"的判定逻辑 |

**不做**：工人、加工链、喂养链、升级系统、广告、多 Mart。

**为什么这么切**：有了顾客和收银台，货架才有"被清空"的压力；有了解锁，钱才有花的地方。这两个加上去，核心循环就成立了。

### v0.2.0 — 第二摊位 + 工人

| 要做 | 说明 |
|------|------|
| 玉米摊位完整流程 | 种植→收割→上架→售卖 |
| 第一个工人 | 搬运员，自动搬货但会睡着 |
| 升级系统基础 | 速度/搬运量/体力三维度，至少对玩家生效 |

**为什么**：第二种商品出现后，"路线规划"和"误拾取"的策略性才体现出来。工人的加入让玩家感受到"从亲力亲为到管理者"的角色转变——这是放置经营的核心爽感。

### v0.3.0 — 加工链 + 动物

| 要做 | 说明 |
|------|------|
| 鸡/牛 + 喂养链 | 玉米→喂鸡→鸡蛋；玉米→喂牛→牛奶 |
| 加工机器 | 微波炉（玉米→爆米花）|
| 更多顾客类型 | 多种商品需求组合 |

---

## 四、技术选型确认

| 决策点 | 选择 | 理由 |
|--------|------|------|
| 渲染 | NanoVG 精灵为主 | 已有基础，AI 生图做精灵，NanoVG 画地面/UI/特效 |
| 地面 | NanoVG 程序化菱形 | 灵活，颜色可控，不需要瓦片图 |
| 实体 | AI 生图 PNG | 角色/商品/动物统一风格批量生成 |
| NPC 寻路 | 预设路径点 | Monkey Mart 的顾客也是走固定路线，不需要 A* |
| 状态机 | 已有 FSM.lua | 顾客/工人/动物复用同一套 |
| 性能 | 视口裁剪 + 实体上限 | 只渲染摄像机可见范围，顾客上限 8-10 个 |

---

## 五、竞品用户迁移视角

**Monkey Mart 玩家来了会找什么**：
1. 同样丝滑的摇杆手感和"路过拾取"
2. 顾客排队、货架清空的紧迫感
3. 不断解锁新东西的成长感
4. 零压力、不会 Game Over

**我们能给什么 Monkey Mart 给不了的**：
1. 更深的加工链（酸奶、爆米花有多步加工）
2. "混搬"机制（可以同时搬不同商品，Monkey Mart 不行）
3. TapTap 平台原生分发优势

**底线**：v0.1.0 必须让 Monkey Mart 玩家觉得"手感对了、节奏对了"，否则其他差异化都没意义。

---

## 六、参考资料

- [Idle vs Incremental vs Tycoon: Core Mechanics](https://medium.com/tindalos-games/idle-vs-incremental-vs-tycoon-understanding-the-core-mechanics-f12d62f4b9f7)
- [Making Games the Lean Way - Kolibri Games](https://www.kolibrigames.com/blog/making-games-the-lean-way-part-1/)
- [How to Build MVP for Games](https://remarkablecoder.com/build-mvp-for-games/)
- [Ditch the MVP: Minimum Delightful Product](https://www.wayline.io/blog/ditch-mvp-minimum-delightful-product-game-dev)
- [Isometric Game Optimization](https://retrostylegames.com/blog/best-features-optimize-2d-3d-isometric-games/)
- [The Math of Idle Games](https://blog.kongregate.com/the-math-of-idle-games-part-i/)
