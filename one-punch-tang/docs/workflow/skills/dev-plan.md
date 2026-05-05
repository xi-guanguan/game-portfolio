
# SKILL: 功能开发文档体系 (dev-plan) v1.1

> 每次新增功能时，必须按此规范创建完整的四维度文档。
> 与 planning-loop 协同：planning-loop 负责提案确认，dev-plan 负责文档化和跟踪。

## 触发条件

当以下情况出现时，**必须**执行此 SKILL：
1. planning-loop 第 4 步方案确认后
2. 用户要求开始一个新的开发阶段
3. AI 判断当前任务属于独立可交付的功能单元

## 目录结构规范

```
docs/dev-plans/
└── v{版本号}-{功能名称}/        # 例: v0.2-feed-system
    ├── 01-feature-plan.md       # 功能开发方案
    ├── 02-implementation-plan.md # 功能开发实施方案
    ├── 03-progress.md           # 功能开发进度
    └── 04-acceptance.md         # 功能开发验收
```

### 命名规则

- **版本号**：遵循语义化版本，与 `docs/project/versions.md` 对齐
  - 新功能：递增次版本号（v0.1, v0.2, v0.3...）
  - 功能迭代/优化：递增修订号（v0.1.1, v0.1.2...）
- **功能名称**：简短英文，用连字符分隔（如 `feed-system`, `async-battle`）

<!-- @seed:devplan:four-dimension -->
## 四维度文档规范

> 模板文件位于 `docs/workflow/templates/`，创建新文档时复制对应模板并替换占位符。

### 01-feature-plan.md（功能开发方案）

定义"做什么"和"为什么做"。

**模板**: `docs/workflow/templates/01-feature-plan.tpl.md`

**必须包含**：
- 功能概述（一段话说清核心价值和体验目标）
- 核心设计维度（每个维度含参数表 + 体验示例）
- 待决策清单（标注优先级和状态，支持延期标记）
- 参考案例

### 02-implementation-plan.md（功能开发实施方案）

定义"怎么做"。

**模板**: `docs/workflow/templates/02-implementation-plan.tpl.md`

**必须包含**：
- 技术选型（框架、渲染、依赖）
- 架构规则（引用 `docs/contracts/module-independence.md`）
- 模块划分（文件结构 + 职责说明表）
- 实施阶段（分阶段 checklist，含预估复杂度）
- 关键技术点（伪代码占位）
- 依赖清单

### 03-progress.md（功能开发进度）

跟踪"做到哪了"。

**模板**: `docs/workflow/templates/03-progress.tpl.md`

**必须包含**：
- 进度总览表格（阶段 / 状态 / 完成度）
- 已确认决策表（从 01 方案同步）
- 版本范围表（明确 in-scope / out-of-scope）
- 变更日志（按阶段分节，含 commit hash）

**更新规则**：
- 每次开发会话结束时更新
- 完成一个阶段时更新状态和百分比
- 遇到阻塞时记录原因
- 决策确认后同步到"已确认决策"表
- POST-1 联动更新

### 04-acceptance.md（功能开发验收）

定义"怎么算做完"。

**模板**: `docs/workflow/templates/04-acceptance.tpl.md`

**必须包含**：
- 验收标准（分类 checklist + 代码审查结论占位）
- 测试用例表格（含验证方式列）
- 发现并修复的问题表（验收过程中记录）
- 已知风险及缓解措施
- 运行时验收清单（部署后逐项确认）

## 执行流程

```
planning-loop CONFIRM
  ↓
1. 确定版本号和功能名称（从 docs/project/roadmap.md 获取）
  ↓
2. 创建 docs/dev-plans/v{X.Y}-{name}/ 目录
  ↓
3. 按模板创建四个文档（先填已知信息，待定项标注"待定"）
  ↓
4. 与用户讨论待决策项 → 更新 01-feature-plan.md
  ↓
5. 决策完成后 → 细化 02-implementation-plan.md
  ↓
6. 开发过程中 → 持续更新 03-progress.md
  ↓
7. 开发完成后 → 逐项检查 04-acceptance.md
  ↓
8. 验收通过 → 更新 docs/project/roadmap.md 状态为"已完成"
```

## 模块独立性契约

所有代码**必须遵守** `docs/contracts/module-independence.md`，核心要求：

1. **单一职责**：每个文件只承担一个明确的职责
2. **模块返回 API 表**：`local M = {} ... return M`
3. **require + API 调用**：模块间不共享全局变量
4. **依赖单向**：禁止循环依赖
5. **事件驱动解耦**：跨层通信使用事件系统
6. **类型标注**：公开函数必须有 `---@param` / `---@return`
7. **API 文档归档**：模块完成后生成 `docs/api/{模块名}.md`

**自检触发**：每次提交代码前，按契约中的自检清单逐项检查。

## API 文档即时生成

新增/修改模块的公开 API 后**必须立即**生成/更新 `docs/api/{模块名}.md`，不得延迟到 POST 步骤。

## 注意事项

- 四个文档**必须同时创建**，即使内容暂时为空也要用模板占位
- 文档状态必须与实际进度一致，不要遗忘更新
- 功能方案中的待决策项解决后，及时标注为"已确认"并记录结论
- 进度文档是会话间的桥梁，新会话恢复时首先读取 03-progress.md
- 验收通过后必须同步更新 `docs/project/roadmap.md`（标记完成 + 阶段状态）

<!-- @seed:devplan:version-rule -->
## 版本号规则

| 变更类型 | 版本号递增 | 示例 |
|---------|-----------|------|
| 新系统/大功能 | 次版本号 | v1.1.0 → v1.2.0 |
| 功能迭代/优化 | 修订号 | v1.2.0 → v1.2.1 |
| Bug 修复 | 修订号 | v1.2.1 → v1.2.2 |

