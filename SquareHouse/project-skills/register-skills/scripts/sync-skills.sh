#\!/bin/bash
# sync-skills.sh — Skill 注册工具
#
# 用法:
#   --from-git <repo-url>    从 Gitee 仓库拉取 skill
#   --from-dir <dir>         从本地目录导入 skill
#   --list                   列出当前已注册的 skill
#
# 示例:
#   bash sync-skills.sh --from-git https://user:token@gitee.com/user/project.git
#   bash sync-skills.sh --from-dir /tmp/old-project/project-skills
#   bash sync-skills.sh --list

set -euo pipefail

TARGET_DIR="/home/Maker/.claude/skills"
PROXY="${HTTP_PROXY:-${http_proxy:-http://127.0.0.1:1080}}"

# 颜色
if [ -t 1 ]; then
  GREEN='\033[0;32m'; YELLOW='\033[1;33m'; CYAN='\033[0;36m'; NC='\033[0m'
else
  GREEN=''; YELLOW=''; CYAN=''; NC=''
fi

# ---- 列出已注册 skill ----
list_skills() {
  echo "=== 已注册 Skill ==="
  local count=0
  for skill_file in "$TARGET_DIR"/*/SKILL.md; do
    [ -f "$skill_file" ] || continue
    local name=$(basename "$(dirname "$skill_file")")
    local desc=$(sed -n '/^description:/,/^---$/{ /^description:/d; /^---$/d; s/^  //; p; }' "$skill_file" | head -1)
    printf "  %-30s %s\n" "$name" "$desc"
    count=$((count + 1))
  done
  echo ""
  echo "共 $count 个 skill"
}

# ---- 同步 skill ----
sync_skills() {
  local source_dir="$1"

  if [ \! -d "$source_dir" ]; then
    echo "错误: 源目录不存在: $source_dir"
    exit 1
  fi

  mkdir -p "$TARGET_DIR"

  local added=0 updated=0 skipped=0 total=0
  local added_list="" updated_list=""

  for skill_dir in "$source_dir"/*/; do
    local skill_name=$(basename "$skill_dir")
    local skill_file="$skill_dir/SKILL.md"

    [ -f "$skill_file" ] || continue
    total=$((total + 1))

    local target_skill_dir="$TARGET_DIR/$skill_name"
    local target_skill_file="$target_skill_dir/SKILL.md"

    if [ \! -f "$target_skill_file" ]; then
      # 新增
      mkdir -p "$target_skill_dir"
      cp "$skill_file" "$target_skill_file"
      for sub in scripts references assets; do
        [ -d "$skill_dir/$sub" ] && cp -r "$skill_dir/$sub" "$target_skill_dir/"
      done
      added=$((added + 1))
      added_list="$added_list  + $skill_name\n"

    elif \! diff -q "$skill_file" "$target_skill_file" > /dev/null 2>&1; then
      # 更新
      cp "$skill_file" "$target_skill_file"
      for sub in scripts references assets; do
        if [ -d "$skill_dir/$sub" ]; then
          mkdir -p "$target_skill_dir/$sub"
          cp -r "$skill_dir/$sub/." "$target_skill_dir/$sub/"
        fi
      done
      updated=$((updated + 1))
      updated_list="$updated_list  ~ $skill_name\n"

    else
      skipped=$((skipped + 1))
    fi
  done

  echo "--- 同步报告 ---"
  echo "扫描: $total 个 skill"
  [ $added -gt 0 ] && echo -e "${GREEN}新增: $added 个${NC}" && echo -e "$added_list"
  [ $updated -gt 0 ] && echo -e "${YELLOW}更新: $updated 个${NC}" && echo -e "$updated_list"
  echo "跳过(已同步): $skipped 个"

  local registered=$(ls "$TARGET_DIR"/*/SKILL.md 2>/dev/null | wc -l)
  echo ""
  echo "全局已注册: $registered 个 skill"

  if [ $added -eq 0 ] && [ $updated -eq 0 ]; then
    echo "所有 skill 已是最新。"
  else
    echo ""
    echo -e "${CYAN}同步完成！开新会话即可生效。${NC}"
  fi
}

# ---- 从 Git 拉取 ----
from_git() {
  local repo_url="$1"
  local tmp_dir="/tmp/_skill_import_$$"

  echo "=== 从 Git 拉取 Skill ==="
  echo "仓库: $repo_url"
  echo ""

  export https_proxy="$PROXY"
  export http_proxy="$PROXY"

  git clone --depth 1 "$repo_url" "$tmp_dir" 2>&1 | tail -1

  # 优先找 project-skills/，其次找 .claude/skills/
  local source=""
  if [ -d "$tmp_dir/project-skills" ]; then
    source="$tmp_dir/project-skills"
  elif [ -d "$tmp_dir/.claude/skills" ]; then
    source="$tmp_dir/.claude/skills"
  else
    echo "错误: 仓库中未找到 project-skills/ 或 .claude/skills/ 目录"
    rm -rf "$tmp_dir"
    exit 1
  fi

  echo "找到 skill 目录: $(basename "$source")/"
  echo ""

  sync_skills "$source"

  rm -rf "$tmp_dir"
  echo ""
  echo "临时文件已清理。"
}

# ---- 主入口 ----
case "${1:-}" in
  --from-git)
    [ -z "${2:-}" ] && echo "用法: $0 --from-git <repo-url>" && exit 1
    from_git "$2"
    ;;
  --from-dir)
    [ -z "${2:-}" ] && echo "用法: $0 --from-dir <dir>" && exit 1
    echo "=== 从本地目录导入 Skill ==="
    sync_skills "$2"
    ;;
  --list)
    list_skills
    ;;
  *)
    echo "Skill 注册工具"
    echo ""
    echo "用法:"
    echo "  $0 --from-git <repo-url>    从 Gitee 仓库拉取并注册"
    echo "  $0 --from-dir <dir>         从本地目录导入并注册"
    echo "  $0 --list                   列出已注册 skill"
    echo ""
    list_skills
    ;;
esac
