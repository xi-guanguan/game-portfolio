#!/usr/bin/env bash
# ============================================================
# check-post6.sh — Stop hook
# 检查本次会话是否有代码变更但未更新 CLAUDE.md（POST-6 遗忘检测）
# 用法: bash docs/workflow/scripts/check-post6.sh
# 退出码: 0 = 通过或无代码变更, 1 = 检测到 POST-6 遗忘
# ============================================================

set -euo pipefail
cd "$(dirname "$0")/../../.."   # 回到 workspace 根目录

# 检查是否是 git 仓库
if ! git rev-parse --is-inside-work-tree &>/dev/null; then
  echo "[SKIP] 非 git 仓库，跳过 POST-6 检查"
  exit 0
fi

# 获取本次会话的变更（未提交 + 最近一次提交）
CODE_CHANGED=false
CLAUDE_CHANGED=false

# 检查暂存区和工作区
if git diff --name-only HEAD 2>/dev/null | grep -qE '^scripts/'; then
  CODE_CHANGED=true
fi
if git diff --cached --name-only 2>/dev/null | grep -qE '^scripts/'; then
  CODE_CHANGED=true
fi

# 也检查最近一次 commit（可能刚提交）
if git log -1 --name-only --pretty=format: 2>/dev/null | grep -qE '^scripts/'; then
  CODE_CHANGED=true
fi

# 检查 CLAUDE.md 是否有变更
if git diff --name-only HEAD 2>/dev/null | grep -q '^CLAUDE.md$'; then
  CLAUDE_CHANGED=true
fi
if git diff --cached --name-only 2>/dev/null | grep -q '^CLAUDE.md$'; then
  CLAUDE_CHANGED=true
fi
if git log -1 --name-only --pretty=format: 2>/dev/null | grep -q '^CLAUDE.md$'; then
  CLAUDE_CHANGED=true
fi

# ---- 判断 ----
if [ "$CODE_CHANGED" = false ]; then
  echo "[PASS] 无代码变更，无需 POST-6"
  exit 0
fi

if [ "$CLAUDE_CHANGED" = true ]; then
  echo "[PASS] 代码有变更，CLAUDE.md 已更新（POST-6 已执行）"
  exit 0
fi

# 代码变更但 CLAUDE.md 未更新 = POST-6 遗忘
echo ""
echo "================================================"
echo "[ALERT] POST-6 遗忘检测！"
echo "================================================"
echo ""
echo "检测到 scripts/ 有代码变更，但 CLAUDE.md 未更新。"
echo ""
echo "POST-6 必须执行以下更新："
echo "  1. 当前状态（版本号、阶段）"
echo "  2. likely_next_task（下次会话的预测任务）"
echo "  3. 关键避雷（新增的抗体/教训）"
echo ""
echo "跳过 POST-6 = 下次对话从零开始 = 记忆断裂"
echo ""
exit 1
