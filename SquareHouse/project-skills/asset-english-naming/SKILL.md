---
name: asset-english-naming
description: |
  资源文件英文命名守卫。所有新增的图片、音频等资源文件必须使用清晰无歧义的英文命名，
  禁止使用中文、拼音缩写或 Lua 转义序列作为文件名。拿不定主意时必须询问开发者确认。
  MUST trigger when: (1) 使用 generate_image / batch_generate_images / edit_image 生成图片,
  (2) 使用 text_to_music 生成音乐, (3) 使用 text_to_sound_effect / batch_sound_effects 生成音效,
  (4) 在代码中新增资源路径引用, (5) 用 mv/cp 移动或复制资源文件时。
  不触发: 读取/引用已有中文文件名（历史遗留不改，避免批量重命名风险）。
---

# 资源文件英文命名守卫

## 背景

项目曾因中文文件名在 Lua 源码中被存储为 `\NNN` 转义序列，导致 UTF-8 字节损坏，
DWP 下载管理器无法匹配文件 → 静默返回 1×1 占位符 → UI 布局全部错乱。
**根治方案：所有新资源一律用英文命名，从源头杜绝编码问题。**

## 规则

### 1. 新文件必须英文命名

```
✅ enemy_boss_f.png, btn_lace_frame.png, bgm_battle_01.ogg
❌ 幽灵风格.png, 校赛boss.jpg, 一层精英1.ogg
```

### 2. 命名规范

| 规则 | 示例 |
|------|------|
| 全小写 + 下划线分隔 | `hero_portrait.png` |
| 带语义前缀分类 | `icon_close_lg.png`, `bgm_title.ogg`, `sfx_jump.ogg`, `enemy_elite_m.png` |
| 禁止拼音缩写（易歧义） | ❌ `yyls.png` → ✅ `music_lover.png` |
| 禁止空格 | ❌ `new one.jpg` → ✅ `new_one.jpg` |
| 禁止中文/日文/韩文字符 | ❌ `三角铁.jpg` → ✅ `instrument_triangle.jpg` |

### 3. 语义前缀表

| 前缀 | 用途 | 示例 |
|------|------|------|
| `icon_` | UI 图标 | `icon_close_sm.png` |
| `btn_` | 按钮素材 | `btn_rect_frame.png` |
| `bg_` | 背景图 | `bg_title.png`, `bg_battle.jpg` |
| `portrait_` | 角色立绘 | `portrait_hero.png` |
| `enemy_` | 敌人图像 | `enemy_boss_m.png` |
| `item_` | 道具/物品 | `item_pick.jpg` |
| `instrument_` | 乐器图片 | `instrument_piano.jpg` |
| `skill_` | 技艺图标 | `skill_resonance.png` |
| `ui_` | 通用 UI 元素 | `ui_card_frame.png` |
| `bgm_` | 背景音乐 | `bgm_battle_01.ogg` |
| `sfx_` | 音效 | `sfx_click.ogg` |
| `vox_` | 角色语音 | `vox_hero_greeting.ogg` |

### 4. 拿不定主意 → 问开发者

遇到以下情况**必须询问**，不要自行决定：

- 游戏专有概念的翻译（如技艺名"幽灵风格"→ `skill_ghost_style` 还是 `skill_phantom`？）
- 角色名/地名的英文写法（如"白川泠"→ `shirakawa_rei` 还是 `bai_chuanling`？）
- 含多个合理翻译的物品名

**询问模板**：
```
这个资源需要命名，我建议用：
  A) skill_ghost_style.png  （直译：幽灵风格）
  B) skill_phantom.png      （意译：幻影）
你选哪个？或者有其他想法？
```

### 5. 历史文件不动

已有的中文命名文件（约 100+ 个）**不主动重命名**——批量改名需要同步更新所有引用，
风险大于收益。此规则只约束**新增文件**。

## 与 asset-library-placement 的配合

本 skill 在 asset-library-placement **之前**执行：

```
生成资源 → 【本 skill】确定英文文件名 → 【asset-library-placement】mv 到正确子目录
```

示例流程：
```bash
# 1. 生成图片（工具默认输出中文名）
#    输出: /workspace/assets/幽灵风格_20260317.png

# 2. 本 skill：确定英文名
#    → skill_ghost_style.png（如果拿不定主意先问开发者）

# 3. asset-library-placement：移到正确目录
mv /workspace/assets/幽灵风格_20260317.png /workspace/assets/image/skill_ghost_style.png
```

## 检查清单

交付前自查：
- [ ] 新文件名是否全英文小写+下划线？
- [ ] 是否带语义前缀？
- [ ] 有无拼音缩写或中文字符？
- [ ] 不确定的命名是否已问过开发者？
