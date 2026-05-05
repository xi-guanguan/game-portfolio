# NanoVG 技法知识库 — AI 接入指南

> **用途**：复制本文件到任何项目，让该项目的 AI 助手获得 NanoVG 矢量绘图能力。
> **维护方式**：本文件指向远程仓库，技法内容随仓库更新自动生效，无需修改本文件。

---

## 仓库地址

```
https://gitee.com/xi_guanguan/nanovg-bindcraft
```

## 核心文件（按需获取）

| 文件 | 原始链接 | 何时读取 |
|------|---------|---------|
| **README.md** | `https://gitee.com/xi_guanguan/nanovg-bindcraft/raw/master/README.md` | 首次接触项目时，了解有哪些技法、风格速查、课程索引 |
| **COOKBOOK.md** | `https://gitee.com/xi_guanguan/nanovg-bindcraft/raw/master/COOKBOOK.md` | 需要具体代码实现时，按效果分类直接取用代码片段 |

## AI 工作流程

### 场景 1：用户要求绘制 NanoVG 图形

```
1. 联网获取 COOKBOOK.md（优先）
2. 按效果分类查找匹配的代码片段
3. 适配到当前项目的坐标/尺寸/配色
4. 如果 COOKBOOK 没有完全匹配的效果，组合多个片段
```

### 场景 2：用户提到某种视觉风格

```
1. 联网获取 README.md
2. 查看「风格速查表」定位对应课程编号
3. 联网获取该课程源码（路径在 README 中有链接）
4. 参考完整实现来编写代码
```

### 场景 3：遇到 NanoVG 渲染问题

```
1. 联网获取 COOKBOOK.md
2. 查看「踩坑速查」和「参数阈值速查」章节
3. 对照已验证的阈值调整参数
```

## 课程源码获取模式

单个课程源码的 raw 链接格式：

```
https://gitee.com/xi_guanguan/nanovg-bindcraft/raw/master/lessons/{课程编号}/main.lua
```

示例：
```
https://gitee.com/xi_guanguan/nanovg-bindcraft/raw/master/lessons/LG1-05/main.lua
```

课程编号从 README.md 的课程列表中获取。

## 技法文档获取模式

独立技法文档的 raw 链接格式：

```
https://gitee.com/xi_guanguan/nanovg-bindcraft/raw/master/techniques/{文件名}
```

文件名从 README.md 的技法手册索引中获取。

## 关键提醒

1. **始终联网获取最新版本** — 仓库持续更新，不要缓存旧内容
2. **COOKBOOK.md 是最高效的入口** — 单文件包含所有已验证的代码片段
3. **代码可直接复用** — 片段基于 UrhoX NanoVG（与标准 NanoVG C API 对齐），函数签名通用
4. **hash() 是核心工具函数** — 大量效果依赖它生成确定性随机值，优先从 COOKBOOK 复制
