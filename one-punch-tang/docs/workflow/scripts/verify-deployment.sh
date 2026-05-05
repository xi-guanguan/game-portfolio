#!/usr/bin/env bash
# ============================================================
# verify-deployment.sh — SessionStart hook
# 检查共创协议要求的全部种子文件是否已部署
# 用法: bash docs/workflow/scripts/verify-deployment.sh
# 退出码: 0 = 全部通过, 1 = 有缺失（仅警告，不阻断）
# ============================================================

set -euo pipefail
cd "$(dirname "$0")/../../.."   # 回到 workspace 根目录

MISSING=()

# ---- docs/ 目录文件（bash 可直接检测） ----
DOCS_FILES=(
  "docs/workflow/ai-workflow.md"
  "docs/workflow/dispatcher.md"
  "docs/workflow/skills/workflow-auto.md"
  "docs/workflow/skills/planning-loop.md"
  "docs/workflow/skills/dev-plan.md"
  "docs/workflow/skills/dev-review.md"
  "docs/workflow/skills/memory.md"
  "docs/workflow/skills/git-version.md"
  "docs/contracts/module-independence.md"
  "docs/project/roadmap.md"
  "docs/project/memory-index.md"
  "docs/project/game-brief.md"
  "docs/project/ui-style-guide.md"
  "docs/project/milestones.md"
  "docs/project/persona.md"
  "docs/project/versions.md"
  "docs/workflow/templates/01-feature-plan.tpl.md"
  "docs/workflow/templates/02-implementation-plan.tpl.md"
  "docs/workflow/templates/03-progress.tpl.md"
  "docs/workflow/templates/04-acceptance.tpl.md"
  "docs/workflow/templates/decision.tpl.md"
  "docs/workflow/templates/system-contract.tpl.md"
  "docs/workflow/scripts/verify-deployment.sh"
  "docs/workflow/scripts/check-post6.sh"
  "docs/workflow/scripts/validate-trace.sh"
  "CLAUDE.md"
)

for f in "${DOCS_FILES[@]}"; do
  if [ ! -f "$f" ]; then
    MISSING+=("$f")
  fi
done

# ---- .claude/ 目录文件（root 所有，bash 可能看不到） ----
# 这些文件由 mcp__mkr__Write 写入，bash find/ls 可能返回空
# 仍然尝试检测，检测失败时标记为 WARN 而非 MISSING
CLAUDE_FILES=(
  ".claude/settings.json"
  ".claude/skills/cocreate-post/SKILL.md"
  ".claude/skills/cocreate-new-feature/SKILL.md"
  ".claude/skills/cocreate-health-check/SKILL.md"
  ".claude/skills/cocreate-dev-review/SKILL.md"
  ".claude/skills/cocreate-developer-wellness/SKILL.md"
)

CLAUDE_WARN=()
for f in "${CLAUDE_FILES[@]}"; do
  if [ ! -f "$f" ]; then
    CLAUDE_WARN+=("$f")
  fi
done

# ---- 输出结果 ----
echo "=== 共创协议部署验证 ==="
echo ""

if [ ${#MISSING[@]} -eq 0 ] && [ ${#CLAUDE_WARN[@]} -eq 0 ]; then
  echo "[PASS] 全部 $(( ${#DOCS_FILES[@]} + ${#CLAUDE_FILES[@]} )) 个种子文件已部署"
  exit 0
fi

if [ ${#MISSING[@]} -gt 0 ]; then
  echo "[FAIL] 以下 docs/ 文件缺失，必须从协议重新部署:"
  for f in "${MISSING[@]}"; do
    echo "  - $f"
  done
  echo ""
fi

if [ ${#CLAUDE_WARN[@]} -gt 0 ]; then
  echo "[WARN] 以下 .claude/ 文件 bash 无法检测到（可能是权限问题）:"
  echo "       请用 mcp__mkr__Read 逐一验证，如缺失则用 mcp__mkr__Write 重新部署:"
  for f in "${CLAUDE_WARN[@]}"; do
    echo "  - $f"
  done
  echo ""
  echo "部署方法: 从 docs/game-cocreate-protocol-v9.0.md 的 FILE 块提取内容，用 mcp__mkr__Write 写入"
fi

# 只有 docs/ 文件缺失才返回错误码
if [ ${#MISSING[@]} -gt 0 ]; then
  exit 1
fi
exit 0
