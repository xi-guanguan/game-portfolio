---
name: asset-library-placement
description: |
  TapTap Maker 素材库文件放置规则。生成图片或音频素材后，必须移动到正确的子目录才能在 Maker 网页素材库中可见。
  MUST trigger when: (1) 使用 generate_image / batch_generate_images / edit_image 生成图片后,
  (2) 使用 text_to_music 生成音乐后, (3) 使用 text_to_sound_effect / batch_sound_effects 生成音效后,
  (4) 用户提到"素材库"、"资源库"并要求放入素材。
  不触发: 使用 generate_game_material / upload_game_material 上传发布物料（ICON/SCREENSHOT/PROMO）时不需要此规则。
---

# 素材库文件放置规则

## MANDATORY POST-ACTION（生成后必须立即执行，不要等用户提醒）

**每次调用 generate_image / batch_generate_images / edit_image / text_to_music / text_to_sound_effect / batch_sound_effects 之后，必须紧接着执行 mv 命令将文件移到正确目录。这是自动流程的一部分，不需要用户指示。**

生成工具默认保存到 `workspace/assets/` 根目录，但 **Maker 网页素材库只显示以下子目录**：

| 素材类型 | 必须放置的目录 | 代码引用路径 |
|---------|--------------|-------------|
| 图片 | `/workspace/assets/image/` | `"image/文件名.png"` |
| 音频（音乐/音效） | `/workspace/assets/audio/` | `"audio/文件名.ogg"` |

## 操作模板

### 图片生成后（generate_image / batch_generate_images / edit_image）

```bash
# 生成后【立即】移动，不要等用户说
mv /workspace/assets/生成的文件名.png /workspace/assets/image/简化文件名.png
```

### 音乐生成后（text_to_music）

```bash
mv /workspace/assets/生成的文件名.ogg /workspace/assets/audio/简化文件名.ogg
```

### 音效生成后（text_to_sound_effect / batch_sound_effects）

```bash
mv /workspace/assets/生成的文件名.ogg /workspace/assets/audio/简化文件名.ogg
```

## 注意

- **英文命名**：新文件必须用英文命名（见 `asset-english-naming` skill），去掉时间戳后缀
  - 示例：`吉他猫_20260304165103.png` → `guitar_cat.png`（不是 `吉他猫.png`）
- 代码引用：`assets/` 是根目录，引用从下一级开始（`"image/guitar_cat.png"`），不加 `assets/` 前缀
- 不适用于 `generate_game_material` / `upload_game_material`，那些是发布物料，走单独流程
