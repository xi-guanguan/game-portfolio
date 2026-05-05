# 云端 Git 一键部署攻略

> **独立部署文档** — 丢进任何项目的 `docs/` 目录即可使用。
> 把你的项目代码安全备份到云端 Git 仓库（GitHub / Gitee / GitLab 均可）。
> 你只需要准备好账号和仓库，剩下的全部交给 AI 执行。

---

## 使用方法

1. **你先完成下面的"准备工作"**（注册、建仓库、拿 Token）
2. **把本文件放到你项目的 `docs/` 目录下**
3. **对 AI 说**：`请按照 docs/ 里的云端Git部署攻略，帮我部署`
4. AI 会读这个文件，一步步帮你搞定

---

## 准备工作（你来做，大约 3 分钟）

### 1. 选一个平台，注册账号

| 平台 | 网址 | 特点 |
|------|------|------|
| **Gitee（码云）** | https://gitee.com | 国内快，中文界面，推荐 |
| **GitHub** | https://github.com | 全球最大，英文界面 |
| **GitLab** | https://gitlab.com | 可自建服务器 |

### 2. 在平台上创建一个空仓库

- **Gitee**：右上角 `+` → `新建仓库`
- **GitHub**：右上角 `+` → `New repository`
- **GitLab**：`New project` → `Create blank project`

**创建时注意：**

| 设置项 | 填什么 |
|--------|--------|
| 仓库名 | 英文，比如 `my-game` |
| 可见性 | Private（私有）或 Public |
| 初始化 README | **不勾选** |
| 添加 .gitignore | **不勾选** |
| 添加许可证 | **不勾选** |

> 必须是**空仓库**，有内容会和本地冲突。

创建完成后复制仓库地址，类似：`https://gitee.com/你的用户名/my-game.git`

### 3. 生成个人访问令牌（Token）

Token 就像一把钥匙，让 AI 能代替你登录推送代码。

<details>
<summary><b>Gitee 用户 — 点击展开</b></summary>

1. 登录 → 右上角头像 → `设置`
2. 左侧 → `私人令牌` → `生成新令牌`
3. 名称随便填，权限勾 `projects`
4. 提交 → **立刻复制 Token**

帮助文档：https://gitee.com/help/articles/4181
</details>

<details>
<summary><b>GitHub 用户 — 点击展开</b></summary>

1. 登录 → 右上角头像 → `Settings`
2. 左侧最下面 → `Developer settings`
3. `Personal access tokens` → `Tokens (classic)` → `Generate new token`
4. Expiration 选 `No expiration`，权限勾 `repo`
5. Generate → **立刻复制 Token**

帮助文档：https://docs.github.com/en/authentication/keeping-your-account-and-data-secure/managing-your-personal-access-tokens
</details>

<details>
<summary><b>GitLab 用户 — 点击展开</b></summary>

1. 登录 → 左上角头像 → `Preferences`
2. 左侧 → `Access Tokens` → `Add new token`
3. 权限勾 `write_repository`
4. Create → **立刻复制 Token**

帮助文档：https://docs.gitlab.com/user/profile/personal_access_tokens/
</details>

**Token 只显示一次，关掉页面就没了，务必立刻复制保存！**

### 4. 把信息告诉 AI

准备好后，对 AI 说：

```
帮我部署云端 Git。

平台：Gitee
仓库地址：https://gitee.com/zhangsan/my-game.git
用户名：zhangsan
Token：你复制的那串字符
```

接下来全部交给 AI。

---

## 以下是 AI 执行指令（用户无需阅读）

> **AI 请从这里开始执行。以上是给用户看的准备指南。**

---

### 阶段 A：收集信息

向用户确认以下信息（缺哪个问哪个）：

| 必需信息 | 示例 |
|---------|------|
| 平台 | Gitee / GitHub / GitLab |
| 仓库 HTTPS 地址 | `https://gitee.com/zhangsan/my-game.git` |
| 用户名 | `zhangsan` |
| Token | `ghp_xxxx` 或 `abc123` |

全部拿到后，拼接认证 URL：

```
https://<用户名>:<Token>@<平台域名>/<用户名>/<仓库名>.git
```

示例：`https://zhangsan:abc123@gitee.com/zhangsan/my-game.git`

#### 阶段 B：确认推送白名单

向用户展示并确认（可根据项目实际调整）：

```
以下内容会推送到云端，请确认：

  ✅ scripts/          — 游戏代码
  ✅ docs/             — 项目文档
  ✅ CLAUDE.md         — 项目配置（如果有）

以下内容不会推送（太大或无需备份）：

  ❌ assets/           — 图片音频（建议用网盘备份）
  ❌ dist/ .build/     — 构建产物
  ❌ logs/             — 日志
  ❌ engine-docs/ urhox-libs/ examples/ templates/ — 引擎内置
  ❌ .claude/ .emmylua/ .project/ .tmp/ — 内部配置

要调整吗？比如还需要推送其他文件夹？
```

用户确认后，将配置写入 `.git-deploy-config.json`（此文件本身不推送）：

```json
{
  "remote_url": "拼接好的认证URL",
  "platform": "gitee",
  "push_whitelist": ["scripts/", "docs/", "CLAUDE.md"],
  "branch": "master",
  "created_at": "当天日期"
}
```

#### 阶段 C：执行推送

**核心安全原则：所有 git 操作在 /tmp/ 隔离目录执行，绝不在 /workspace/ 执行 git push/pull。**

分步执行以下命令（不要合并成一个脚本，逐步执行方便排错）：

```bash
# C1. 清理旧临时目录
rm -rf /tmp/cloud-git-deploy

# C2. 尝试 clone 远程仓库到临时目录
#     沙箱环境必须配置代理
git -c http.proxy=http://127.0.0.1:1080 -c https.proxy=http://127.0.0.1:1080 \
    clone "<认证URL>" /tmp/cloud-git-deploy

# C2-备选. 如果 clone 失败（空仓库），手动初始化
mkdir -p /tmp/cloud-git-deploy
cd /tmp/cloud-git-deploy
git init
git remote add origin "<认证URL>"

# C3. 进入临时目录，清理旧文件（保留 .git）
cd /tmp/cloud-git-deploy
find . -maxdepth 1 ! -name '.' ! -name '.git' -exec rm -rf {} +

# C4. 从 /workspace/ 复制白名单内容
#     逐项复制，跳过不存在的
cp -r /workspace/scripts/ ./scripts/ 2>/dev/null && echo "✅ scripts/"
cp -r /workspace/docs/ ./docs/ 2>/dev/null && echo "✅ docs/"
cp /workspace/CLAUDE.md ./CLAUDE.md 2>/dev/null && echo "✅ CLAUDE.md"
# （如果用户要求了其他目录，在这里追加）

# C5. 配置 git 用户信息（临时目录内，不影响全局）
git config user.email "maker@taptap.com"
git config user.name "Maker"

# C6. 提交
git add -A
git commit -m "sync: $(date +%Y-%m-%d) 云端同步"

# C7. 推送
git -c http.proxy=http://127.0.0.1:1080 -c https.proxy=http://127.0.0.1:1080 \
    push -u origin master
# 如果被拒绝（空仓库首次或历史冲突），改用 force push：
# git push -u origin master --force
```

#### 阶段 D：验证并报告

```bash
# 验证远端
cd /tmp/cloud-git-deploy
git ls-remote origin | head -5
git log --oneline -3
```

向用户报告：

```
✅ 云端部署完成！

推送了以下内容：
  - scripts/ （XX 个文件）
  - docs/ （XX 个文件）
  - ...

仓库地址：https://gitee.com/zhangsan/my-game
你可以在浏览器打开上面的地址查看。

以后想同步最新代码，对我说"推送到云端"就行。
```

---

### 后续推送（用户说"推送到云端"时执行）

1. 读取 `.git-deploy-config.json` 获取配置
2. 重复阶段 C 的全部步骤
3. 报告结果

如果配置文件不存在，提示用户先完成首次部署。

---

### 提交规范（AI 自动遵守）

项目内的 git commit 遵循以下规范（不影响云端推送，但保证本地 commit 历史清晰）：

```
[emoji] [类型]: [一句话描述]
```

| 类型 | emoji | 场景 |
|------|-------|------|
| 初始化 | 🎬 | 项目初始化 |
| 方向 | 📝 | 设计文档确认 |
| 原型 | 🎮 | 核心原型完成 |
| 功能 | ✨ | 新功能 |
| 修复 | 🐛 | bug 修复 |
| 打磨 | 💄 | 视觉/手感/音效 |
| 重构 | ♻️ | 架构调整 |
| 自修复 | 🔧 | 审查自动修复 |
| 素材 | 🎨 | 图标/截图 |
| 发布 | 🚀 | 提交上架 |
| 存档 | 💾 | 存档点 |
| 文档 | 📋 | 文档更新 |

**云端推送 commit 统一用**：`sync: YYYY-MM-DD 云端同步`（与项目内 commit 区分开）。

---

### 版本管理（可选，与项目协议体系对接）

如果项目使用了共创协议（有 `docs/project/versions.md`），每次交付后 AI 会在 versions.md 表头下方第一行插入版本记录（倒序排列，最新在最上）。

云端推送时，versions.md 会作为 `docs/` 的一部分自动同步上去，无需额外操作。

### 回退协议

需要回退版本时：

1. 从 `docs/project/versions.md` 查找对应 commit hash
2. `git checkout <commit> -- scripts/ assets/`（只回退代码，不回退文档）
3. 在 versions.md 追加回退记录
4. 告知用户"已回退到 [版本]，之前的记忆保留"

> **注意**：回退操作只在 `/workspace/` 本地执行。云端仓库通过下一次推送自动同步。

---

### 异常处理

| 问题 | 解决方案 |
|------|---------|
| clone 失败（空仓库） | 走 C2-备选，git init + remote add |
| push 被拒绝 non-fast-forward | `git push --force`（本地是主体，覆盖远端） |
| push 超时 | `git ls-remote` 检查是否已成功；未成功等 60 秒重试 |
| 认证失败 401/403 | 请用户重新生成 Token |
| 仓库不存在 404 | 请用户去平台确认仓库已创建 |
| 网络不通 | 检查代理配置 `http.proxy=http://127.0.0.1:1080` |
| 仓库膨胀（误推大文件） | 告诉用户去平台删仓库重建，**不要在本地用 filter-repo 等命令清理** |

---

### 安全红线（绝对禁止）

```
❌ 不要在 /workspace/ 执行 git push — 会推送所有文件含大文件
❌ 不要在 /workspace/ 执行 git pull/fetch — 可能覆盖本地文件
❌ 不要执行 git filter-repo / filter-branch — 会重写历史删除文件
❌ 不要执行 git rm / git clean -fd / git reset --hard — 会删除本地文件
❌ 不要把 Token 写入任何会被推送的文件中
❌ 不要推送白名单以外的目录
```

---

### 每次推送自查

- [ ] 所有 git 操作都在 /tmp/ 隔离目录中？
- [ ] 没有在 /workspace/ 执行 git push/pull？
- [ ] 只复制了白名单内的内容？
- [ ] Token 没有出现在推送的文件里？
- [ ] 推送后执行了 ls-remote 验证？

---

### 与 CLAUDE.md 的对接（可选）

如果项目有 CLAUDE.md，可在其中添加以下内容，让 AI 在每次交付后提醒用户推送：

```
MUST: 完成阶段性交付后，提醒用户"要推送到云端吗？"（不强制，只提醒一次）
```

---

## 常见问题（用户和 AI 都可参考）

**Q: 推送失败，提示认证错误（401 / 403）**
去平台重新生成 Token，把新 Token 告诉 AI。

**Q: 推送失败，提示仓库不存在（404）**
去平台确认仓库存在，检查地址拼写，确认末尾有 `.git`。

**Q: 推送失败，提示 non-fast-forward**
告诉 AI "强制推送"，本地代码是最新的，覆盖云端即可。

**Q: 推送超时**
等一分钟重试；检查是否误推了 assets/ 等大目录。

**Q: 仓库变得很大（几百 MB）**
去平台删掉仓库，重新建一个空的，再推一次。不要在本地清理。

**Q: Token 泄露了**
立刻去平台删除该 Token 并重新生成，旧的马上失效。

**Q: 想在另一台电脑拉代码**
`git clone https://gitee.com/你的用户名/my-game.git`，输入用户名和 Token。

---

## 安全须知

1. **Token 等于密码** — 不要发群里、贴论坛
2. **本地代码是主体** — 云端只是备份，冲突时以本地为准
3. **大文件用网盘** — 图片音频不要推 Git，用百度网盘/阿里云盘
4. **不要 git pull** — 除非你清楚自己在做什么

---

*版本: v2.0*
*基于搬nana项目实践整理*
*适用环境: Claude Code 沙箱（代理 http://127.0.0.1:1080 + /tmp/ 隔离推送）*
