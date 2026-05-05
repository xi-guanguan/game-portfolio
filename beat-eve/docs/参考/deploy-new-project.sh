#!/bin/bash
# ============================================================
# 新项目一键部署脚本 v1.0
# 用法：bash /tmp/beat-eve/docs/deploy-new-project.sh "项目名" "english-name" "游戏类型"
# 示例：bash /tmp/beat-eve/docs/deploy-new-project.sh "太空猫" "space-cat" "横版射击"
# ============================================================

set -e  # 遇到错误立即停止

# ── 参数检查 ──────────────────────────────────────────────────
PROJECT_NAME="$1"
ENGLISH_NAME="$2"
GAME_TYPE="$3"
TODAY=$(date +%Y-%m-%d)
REPO_DIR="/tmp/beat-eve"
TARGET="/workspace"

if [ -z "$PROJECT_NAME" ] || [ -z "$ENGLISH_NAME" ] || [ -z "$GAME_TYPE" ]; then
    echo "============================================"
    echo "错误：缺少参数！"
    echo ""
    echo "用法：bash deploy-new-project.sh \"项目名\" \"english-name\" \"游戏类型\""
    echo "示例：bash deploy-new-project.sh \"太空猫\" \"space-cat\" \"横版射击\""
    echo ""
    echo "  参数1：项目中文名（用于文档标题）"
    echo "  参数2：英文标识（用于代码和仓库名）"
    echo "  参数3：一句话描述核心玩法"
    echo "============================================"
    exit 1
fi

echo ""
echo "================================================"
echo "  新项目一键部署"
echo "  项目名：$PROJECT_NAME"
echo "  英文名：$ENGLISH_NAME"
echo "  类  型：$GAME_TYPE"
echo "================================================"
echo ""

# ── 阶段 1：安装 Skills ──────────────────────────────────────
echo "[1/8] 安装项目级 Skills..."
mkdir -p "$TARGET/project-skills"
if [ -d "$REPO_DIR/project-skills" ]; then
    cp -r "$REPO_DIR/project-skills/"* "$TARGET/project-skills/"
    SKILL_COUNT=$(ls "$TARGET/project-skills/"*/SKILL.md 2>/dev/null | wc -l)
    echo "      已安装 $SKILL_COUNT 个 skill"
else
    echo "      警告：源仓库中没有 project-skills/ 目录"
    SKILL_COUNT=0
fi

# ── 阶段 2：复制通用文档 ──────────────────────────────────────
echo "[2/8] 复制通用文档..."
mkdir -p "$TARGET/docs/开发记录" "$TARGET/docs/dev-diary" "$TARGET/docs/system-contracts"

# 目录类文档
for dir in "UI编辑技巧" "动画技巧" "云端代码仓库" "攻略" "游戏参考" "UI设计"; do
    if [ -d "$REPO_DIR/docs/$dir" ]; then
        cp -r "$REPO_DIR/docs/$dir" "$TARGET/docs/"
    fi
done

# 单文件文档
for file in "ai工作流.txt" "嗒啦啦怎么录入skill.md"; do
    if [ -f "$REPO_DIR/docs/$file" ]; then
        cp "$REPO_DIR/docs/$file" "$TARGET/docs/"
    fi
done

# 开发记录
for file in "BUG修复经验.txt" "省积分技巧.txt" "taptap制造操作指南.md" "i18n国际化说明.txt"; do
    if [ -f "$REPO_DIR/docs/开发记录/$file" ]; then
        cp "$REPO_DIR/docs/开发记录/$file" "$TARGET/docs/开发记录/"
    fi
done

# 删除节拍前夜专属文档
rm -f "$TARGET/docs/动画技巧/03-节拍前夜动画方案.md"
echo "      通用文档复制完成"

# ── 阶段 3：复制并适配 CLAUDE.md ─────────────────────────────
echo "[3/8] 复制并适配 CLAUDE.md..."
if [ -f "$REPO_DIR/CLAUDE.md" ]; then
    cp "$REPO_DIR/CLAUDE.md" "$TARGET/CLAUDE.md"
    sed -i "s/节拍前夜/$PROJECT_NAME/g" "$TARGET/CLAUDE.md"
    sed -i "s/Beat Eve/$ENGLISH_NAME/g" "$TARGET/CLAUDE.md"
    # 删除事故回顾的具体描述（保留禁令规则）
    sed -i '/\*\*事故回顾\*\*/,/^$/d' "$TARGET/CLAUDE.md"
    echo "      CLAUDE.md 已适配"
else
    echo "      警告：源仓库中没有 CLAUDE.md"
fi

# 替换 ai工作流.txt 中的项目名
if [ -f "$TARGET/docs/ai工作流.txt" ]; then
    sed -i "s/节拍前夜/$PROJECT_NAME/g" "$TARGET/docs/ai工作流.txt"
fi

# ── 阶段 4：创建骨架文件 ─────────────────────────────────────
echo "[4/8] 创建项目骨架文件..."

# 主记忆文档
cat > "$TARGET/docs/${PROJECT_NAME}记忆文档.txt" << MEMORY_EOF
# $PROJECT_NAME — 项目记忆文档

> AI 在每个会话开始时阅读此文件，获取项目上下文。

## 1. 项目概述
- 项目名称：$PROJECT_NAME
- 英文标识：$ENGLISH_NAME
- 启动日期：$TODAY
- 当前版本：v0.1.0
- 一句话描述：$GAME_TYPE
- 当前阶段：原型冲刺

## 2. 核心系统
（随开发推进逐步填写）

## 3. 当前状态
- 阶段：项目初始化
- 最近完成：从节拍前夜继承基础设施（${SKILL_COUNT} 个 skill + 通用文档）
- 下一步：搭建核心玩法原型

## 4. 已知问题
（暂无）

## 5. 设计决策记录
（随开发推进逐步填写）
MEMORY_EOF

# 架构文档
cat > "$TARGET/docs/记忆文档-架构与系统.txt" << ARCH_EOF
# $PROJECT_NAME — 架构与系统

## 1. 文件结构
/workspace/
├── scripts/              # 游戏代码（AI 主战场）
│   └── main.lua          # 入口文件
├── assets/               # 游戏资源（图片/音频/模型）
├── docs/                 # 项目文档（记忆/设计/记录）
├── project-skills/       # 项目级 Skill（${SKILL_COUNT}个，平台自动注册）
├── CLAUDE.md             # 智能体准则（始终生效）
├── engine-docs/          # 引擎文档（只读，需要时查阅）
├── examples/             # 示例代码（只读，需要时参考）
├── templates/            # 脚手架（只读，新建时使用）
└── urhox-libs/           # 引擎库（只读，了解 API 用法）

## 2. 模块关系图
（随开发推进绘制）

## 3. 数据流
（待填写）

## 4. 技术选型
- 引擎：UrhoX（基于 Urho3D 1.8）
- 脚本：Lua 5.4
- UI 系统：urhox-libs/UI（Yoga Flexbox + NanoVG）
- 2D 绘图：NanoVG（必须用 NanoVGRender 事件）
- 物理：Box2D（2D）或 Bullet（3D）
ARCH_EOF

# 路线图
cat > "$TARGET/docs/roadmap.md" << ROADMAP_EOF
# $PROJECT_NAME — 路线图
**最后更新**: $TODAY
**当前版本**: v0.1.0

## 阶段概览
| 阶段 | 名称 | 状态 | 说明 |
|------|------|------|------|
| 1 | 原型冲刺 | 进行中 | 核心玩法可运行 |
| 2 | 功能搭建 | 待开始 | 系统逐步完善 |
| 3 | 打磨测试 | 待开始 | 手感/视觉/音效调优 |
| 4 | 发布上架 | 待开始 | 素材+真机+提交 |

## 已完成
| 编号 | 功能 | 完成日期 | 备注 |

## 当前冲刺
| 编号 | 任务 | 状态 | 备注 |

## 待开发
| 编号 | 功能 | 优先级 | 备注 |
ROADMAP_EOF

# 迭代日志
touch "$TARGET/docs/开发记录/迭代日志.txt"

# 系统契约目录说明
cat > "$TARGET/docs/system-contracts/README.md" << CONTRACT_EOF
# 系统契约

> 每添加一个新的游戏系统前，必须先在这里创建契约文件。
> 契约回答 4 个问题：输入、输出、交叉场景、边界情况。
> 这能防止新系统和旧系统产生冲突。

## 契约模板

### [系统名称]
- **输入**：需要什么数据，来自哪里
- **输出**：产生什么变化，影响谁
- **交叉**：和现有系统怎么互动（逐个列出）
- **边界**：极端/异常情况

## 已有契约
（随开发推进填写）
CONTRACT_EOF

# 会话元数据
cat > "$TARGET/docs/dev-diary/session-meta.json" << META_EOF
{
  "project_name": "$PROJECT_NAME",
  "project_start_date": "$TODAY",
  "current_activity": null,
  "last_session": {
    "date": "$TODAY",
    "time": "00:00",
    "summary": "项目初始化，从节拍前夜继承基础设施",
    "next_steps": "搭建核心玩法原型",
    "version": "v0.1.0"
  },
  "stats": { "total_dev_days": 0, "total_diaries": 0, "current_streak": 0, "longest_streak": 0 },
  "developer_habits": { "notes": "" }
}
META_EOF

echo "      骨架文件创建完成"

# ── 阶段 5：生成 Skill 注册表（创新点！）────────────────────
echo "[5/8] 生成 Skill 注册表..."

REGISTRY_FILE="$TARGET/docs/skill-registry.md"
cat > "$REGISTRY_FILE" << 'REGISTRY_HEADER'
# Skill 注册表（自动生成）

> **给嗒啦啦看的**：这份文件从 20 个 SKILL.md 自动提取，让你在一份文件里了解所有可用技能。
> 平台会在下次新会话自动注册这些 skill，但在当前会话你可以读这份摘要来了解它们。
>
> **触发规则**：看到 "MUST trigger when" 的条件满足时，主动执行对应 skill 的流程。

---

REGISTRY_HEADER

# 遍历每个 skill 目录，提取描述信息
for skill_dir in "$TARGET/project-skills/"*/; do
    skill_name=$(basename "$skill_dir")
    skill_file="$skill_dir/SKILL.md"
    if [ -f "$skill_file" ]; then
        # 提取前 30 行作为摘要（包含 description 和触发条件）
        echo "## $skill_name" >> "$REGISTRY_FILE"
        echo "" >> "$REGISTRY_FILE"
        # 提取 YAML frontmatter 中的 description（如果有）
        if head -1 "$skill_file" | grep -q "^---"; then
            # 有 YAML frontmatter，提取 description
            sed -n '/^---$/,/^---$/p' "$skill_file" | grep -A 20 "description:" | head -15 >> "$REGISTRY_FILE"
        else
            # 无 frontmatter，取前 20 行
            head -20 "$skill_file" >> "$REGISTRY_FILE"
        fi
        echo "" >> "$REGISTRY_FILE"
        echo "---" >> "$REGISTRY_FILE"
        echo "" >> "$REGISTRY_FILE"
    fi
done

REGISTRY_LINES=$(wc -l < "$REGISTRY_FILE")
echo "      Skill 注册表已生成（$REGISTRY_LINES 行）"

# ── 阶段 6：Git 提交 ─────────────────────────────────────────
echo "[6/8] Git 提交..."
cd "$TARGET"
git add -A
git commit -m "init: ${PROJECT_NAME}项目初始化，继承通用开发规范" 2>/dev/null || echo "      Git 提交跳过（无变更或非 git 仓库）"

# ── 阶段 7：清理 ─────────────────────────────────────────────
echo "[7/8] 清理临时文件..."
rm -rf "$REPO_DIR"

# ── 阶段 8：验收报告 ─────────────────────────────────────────
echo "[8/8] 验收报告"
echo ""
echo "================================================"
echo "  部署验收报告"
echo "================================================"
echo ""

check_pass() { echo "  [OK] $1"; }
check_fail() { echo "  [!!] $1"; }

# 检查项
[ "$SKILL_COUNT" -ge 15 ] && check_pass "Skills: $SKILL_COUNT 个已安装" || check_fail "Skills: 只有 $SKILL_COUNT 个（预期 ≥ 15）"

[ -f "$TARGET/CLAUDE.md" ] && ! grep -q "节拍前夜" "$TARGET/CLAUDE.md" && check_pass "CLAUDE.md 存在且已适配" || check_fail "CLAUDE.md 缺失或未适配"

[ -f "$TARGET/docs/ai工作流.txt" ] && check_pass "ai工作流.txt 存在" || check_fail "ai工作流.txt 缺失"

[ -f "$TARGET/docs/${PROJECT_NAME}记忆文档.txt" ] && check_pass "主记忆文档已创建" || check_fail "主记忆文档缺失"

[ -f "$TARGET/docs/记忆文档-架构与系统.txt" ] && check_pass "架构文档已创建" || check_fail "架构文档缺失"

[ -f "$TARGET/docs/dev-diary/session-meta.json" ] && check_pass "会话元数据已创建" || check_fail "会话元数据缺失"

[ -f "$TARGET/docs/roadmap.md" ] && check_pass "路线图已创建" || check_fail "路线图缺失"

[ -f "$TARGET/docs/开发记录/BUG修复经验.txt" ] && check_pass "BUG修复经验已复制" || check_fail "BUG修复经验缺失"

[ -d "$TARGET/docs/system-contracts" ] && check_pass "系统契约目录已创建" || check_fail "系统契约目录缺失"

[ -f "$REGISTRY_FILE" ] && check_pass "Skill 注册表已生成" || check_fail "Skill 注册表缺失"

echo ""
echo "================================================"
echo "  部署完成！"
echo ""
echo "  下一步（必须做）："
echo "  1. 嗒啦啦读取 docs/skill-registry.md 了解所有可用技能"
echo "  2. 关闭当前对话，开一个新会话"
echo "  3. 新会话中说\"继续\"即可"
echo "================================================"
