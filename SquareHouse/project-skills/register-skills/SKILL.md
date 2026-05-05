---
name: register-skills
description: |
  智能体 Skill 注册工具。新开 Maker 项目时，从 Gitee 旧项目拉取 skill 并安装到
  全局 /home/Maker/.claude/skills/ 目录，使平台自动发现并加载。
  也可从本地目录批量导入 skill。
  MUST trigger when: (1) 新项目初始化、需要继承旧项目 skill,
  (2) 用户说"注册skill"/"添加智能体skill"/"同步skill"/"安装skill",
  (3) 迁移方案中的"操作1.7"步骤。
  不触发: 正常开发过程中 skill 已注册完毕。
---

# Skill 注册工具

## 背景

平台从 `/home/Maker/.claude/skills/` 发现可用 skill。
新开 Maker 项目时这个目录是空的，需要从旧项目导入。

## 用法

### 方式 1：从 Gitee 拉取（推荐，新项目初始化用）

```bash
bash /home/Maker/.claude/skills/register-skills/scripts/sync-skills.sh \
  --from-git https://user:token@gitee.com/user/old-project.git
```

脚本自动：克隆到 /tmp → 扫描 project-skills/ → 同步到全局目录 → 清理临时文件。

### 方式 2：从本地目录导入

```bash
bash /home/Maker/.claude/skills/register-skills/scripts/sync-skills.sh \
  --from-dir /tmp/old-project/project-skills
```

### 方式 3：查看当前已注册 skill

```bash
bash /home/Maker/.claude/skills/register-skills/scripts/sync-skills.sh --list
```

## 注意事项

- 同步包括 SKILL.md 和子目录（scripts/references/assets）
- 已存在且内容相同的 skill 跳过，不重复复制
- 内容有变化的 skill 会被更新
- 同步完成后需要**开新会话**才能生效
