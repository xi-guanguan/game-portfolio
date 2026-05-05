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

**Gitee 用户**：
1. 登录 → 右上角头像 → `设置`
2. 左侧 → `私人令牌` → `生成新令牌`
3. 名称随便填，权限勾 `projects`
4. 提交 → **立刻复制 Token**

**GitHub 用户**：
1. 登录 → 右上角头像 → `Settings`
2. 左侧最下面 → `Developer settings`
3. `Personal access tokens` → `Tokens (classic)` → `Generate new token`
4. Expiration 选 `No expiration`，权限勾 `repo`
5. Generate → **立刻复制 Token**

**GitLab 用户**：
1. 登录 → 左上角头像 → `Preferences`
2. 左侧 → `Access Tokens` → `Add new token`
3. 权限勾 `write_repository`
4. Create → **立刻复制 Token**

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

## 安全须知

1. **Token 等于密码** — 不要发群里、贴论坛
2. **本地代码是主体** — 云端只是备份，冲突时以本地为准
3. **大文件用网盘** — 图片音频不要推 Git，用百度网盘/阿里云盘
4. **不要 git pull** — 除非你清楚自己在做什么

---

## 常见问题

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

*版本: v2.0*
*适用环境: Claude Code 沙箱（代理 http://127.0.0.1:1080 + /tmp/ 隔离推送）*
