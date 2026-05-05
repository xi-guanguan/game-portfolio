#!/usr/bin/env bash
# ============================================================
# validate-trace.sh — PreToolUse hook (exit 2 = 阻断写入)
# 校验 trace 文件格式是否包含必要字段
# 用法: bash docs/workflow/scripts/validate-trace.sh <file_path> [content]
# 退出码: 0 = 通过, 2 = 格式不合规（阻断写入）
#
# 注意: 此脚本只在写入 docs/traces/ 路径时被触发
# ============================================================

set -euo pipefail

FILE_PATH="${1:-}"
CONTENT="${2:-}"

# 只检查 docs/traces/ 目录下的文件
if [[ ! "$FILE_PATH" =~ docs/traces/ ]]; then
  exit 0
fi

# 如果没有传入内容，尝试读取文件
if [ -z "$CONTENT" ] && [ -f "$FILE_PATH" ]; then
  CONTENT=$(cat "$FILE_PATH")
fi

if [ -z "$CONTENT" ]; then
  echo "[WARN] 无法获取 trace 文件内容，跳过校验"
  exit 0
fi

# ---- 必要字段检查 ----
REQUIRED_FIELDS=("日期:" "分类:" "触发:" "grep关键词:")
MISSING=()

for field in "${REQUIRED_FIELDS[@]}"; do
  if ! echo "$CONTENT" | grep -q "$field"; then
    MISSING+=("$field")
  fi
done

if [ ${#MISSING[@]} -eq 0 ]; then
  echo "[PASS] trace 文件格式校验通过: $FILE_PATH"
  exit 0
fi

echo ""
echo "================================================"
echo "[BLOCK] trace 文件格式不合规！写入已阻断"
echo "================================================"
echo ""
echo "文件: $FILE_PATH"
echo ""
echo "缺少以下必要字段:"
for f in "${MISSING[@]}"; do
  echo "  - $f"
done
echo ""
echo "trace 文件必须包含以下结构（用于 grep 检索）:"
echo "  日期: YYYY-MM-DD"
echo "  分类: 新功能|bug修复|调整优化|流程改进"
echo "  触发: 触发该开发的原因"
echo "  grep关键词: 逗号分隔的检索关键词"
echo ""
echo "请补全后重新写入。"
exit 2
