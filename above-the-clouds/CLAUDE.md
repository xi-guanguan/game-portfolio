# 唐三藏：踩云之上 — 项目级 AI 准则

> 每次新会话自动加载。包含本项目特有的工作流和约束。

---

## 恢复指令

> 由 memory-system skill 自动维护。新会话按此顺序恢复。

1. 读 `docs/memory-index.md` — 恢复项目上下文、关键文件、避雷清单
2. 读 `docs/persona.md` — 恢复用户画像和偏好
3. 自测三问（内部）：项目是什么？上次做了什么？下一步？
4. 简要告知用户记忆恢复状态，然后处理请求

**当前状态**：v1.17.1——修复签到面板皮肤缩略图不显示(预加载时机)，准备发布。

---

## 开发工作流

**任何非纯讨论任务，收到后第一个动作**：用 TodoWrite 创建包含 POST 的工作流：

```
TodoWrite([
  { content: "DEV: [具体任务]", status: "in_progress" },
  { content: "POST-1 更新记忆：CLAUDE.md + memory-index.md", status: "pending" },
  { content: "POST-2 持久化：versions.md + git commit", status: "pending" },
  { content: "POST-3 同步随行记忆", status: "pending" }
])
```

| 触发场景 | 执行 |
|----------|------|
| 新会话开始 | 执行恢复指令 → developer-wellness(问候) |
| 完成功能/修复 | POST 完整三步 |
| 用户说"收工" | developer-wellness(写日记) → POST-2 git存档 |

---

## 项目约束

| 约束 | 说明 |
|------|------|
| 渲染 | 纯 NanoVG 手绘，不使用 `urhox-libs/UI` |
| 视觉风格 | 紫底金框中国风面板，造梦西游 Flash 画风 |
| 禁止 emoji | 所有图标/装饰通过素材图片或 NanoVG 程序化绘制 |
| 色彩体系 | 主色调 hue=278(紫)、强调色 hue=42(金) |
| 字体 | `body`=霞鹜文楷Regular、`title`=霞鹜文楷Bold |
| ADS_ENABLED | 当前 false（官方活动版），改回 true 前需确认 |

---

## 文档映射

| 改了什么 | 写回哪里 |
|---------|---------|
| 项目上下文/关键文件/避雷 | `docs/memory-index.md` |
| 核心规则/游戏流程/物理参数 | `docs/project/game-design.md` |
| 美术风格/AI生图提示词 | `docs/project/art-prompts.md` |
| 投票功能/广告逻辑 | `docs/project/vote-feature-design.md` |
| 字体配置 | `docs/fonts.md` |
| 版本里程碑 | `docs/versions.md`（表头插入，最新在上） |

---

## 避雷清单（活跃）

- 广告SDK回调必须用 `GetInt`，不是 `GetFloat`
- AdGuard 宽限期必须 ≥3s
- gm_ad_stats 与 dash 禁止互相 require（循环依赖）
- 周循环计数用 6-bit（≤63），超出溢出
- 红点/状态存读用 `File()` 构造函数
- gameOffsetY 不存在（游戏只有水平偏移 gameOffsetX），HandleUpdate 中不要引用
- 签到按钮 BTN_X=184（第4位），不能与 Vote(126) 重叠
- AI生图文件名带时间戳后缀，代码引用时必须用简洁路径（cp/rename去掉时间戳）
- CanSignToday() 首签特判：startDay<=0 直接 return true（否则 GetWindowDayIndex()=0→false）
- DEV面板尺寸 200x451（11个按钮），HandleDevPanelClick 索引必须与 game_ui.lua labels 对齐
- 排行榜总榜 key 已从 high_score 改为 high_score_v2（v1.17.0版本重置），daily_score/merit_total 不变
- CloudSkin.showRedDot 在 Unlock(changed=true) 时置 true，打开面板置 false
- DevReset/DevSignDays 重置后红点必须检查 CanSignToday()（首签startDay=0→true）
- CheckHeightUnlocks 不能放在 `if not devTeleported` 块内（皮肤解锁是成就系统≠排行榜反作弊）
- 签到面板高度 PANEL_H=460（含QQ群引导区），底部qqY = panelY + PANEL_H - 42
- 签到皮肤缩略图必须在 Checkin.Init(vg) 中预加载（Start()阶段），不能在 DrawRewardCell 渲染时懒加载（nvgCreateImage 在渲染帧内调用可能失败）
