# 🐕 狗狗（Dog）生成代码总结

本文档总结了项目中狗狗模型的完整生成代码，涵盖 **材质定义**、**模型创建**、**放置逻辑**、**行为动画** 和 **清除逻辑** 五个部分。

---

## 一、材质定义

> 文件：`src/ResourceManager.js` — 构造函数 `constructor()`

狗狗使用了 **8 种** `MeshToonMaterial` 材质：

| 材质 key | 颜色值 | 颜色描述 | 用途 |
|---|---|---|---|
| `dog_body` | `0xc8a26a` | 金棕色 | 身体、头部、腿 |
| `dog_belly` | `0xfff3e0` | 浅米色 | 肚子、口鼻部 |
| `dog_ear` | `0x8d6e63` | 深棕色 | 耳朵 |
| `dog_nose` | `0x212121` | 黑色 | 鼻子 |
| `dog_eye` | `0x212121` | 黑色 | 眼睛 |
| `dog_tongue` | `0xf48fb1` | 粉色 | 舌头 |
| `dog_tail` | `0xc8a26a` | 金棕色 | 尾巴 |
| `dog_collar` | `0xe53935` | 红色 | 项圈 |

### 四季配色变体

| 材质 key | 春 (spring) | 夏 (summer) | 秋 (autumn) | 冬 (winter) |
|---|---|---|---|---|
| `dog_body` | `0xc8a26a` | `0xb8924a` | `0xa07840` | `0xbcaaa4` |
| `dog_belly` | `0xfff3e0` | `0xffe0b2` | `0xffd9a0` | `0xf5f5f5` |
| `dog_ear` | `0x8d6e63` | `0x795548` | `0x6d4c41` | `0x8d6e63` |
| `dog_nose` | `0x212121` | `0x212121` | `0x212121` | `0x424242` |
| `dog_eye` | `0x212121` | `0x212121` | `0x212121` | `0x212121` |
| `dog_tongue` | `0xf48fb1` | `0xef5350` | `0xe57373` | `0xffcdd2` |
| `dog_tail` | `0xc8a26a` | `0xb8924a` | `0xa07840` | `0xbcaaa4` |
| `dog_collar` | `0xe53935` | `0xc62828` | `0xb71c1c` | `0xe57373` |

---

## 二、模型创建

> 文件：`src/ResourceManager.js` — `_createDog(group)` 方法

使用 Three.js 基础几何体拼装出一个 **Low Poly 金毛/柴犬风格** 的狗狗模型。

### 模型结构树

```
狗狗模型 (THREE.Group)
├── 身体 body — BoxGeometry(0.3, 0.25, 0.55), dog_body, y=0.22
├── 肚子 belly — BoxGeometry(0.22, 0.12, 0.4), dog_belly, y=0.12
├── 头部 head — BoxGeometry(0.3, 0.26, 0.28), dog_body, y=0.35, z=0.35
├── 口鼻部 snout — BoxGeometry(0.18, 0.14, 0.16), dog_belly, y=0.3, z=0.52
├── 鼻子 nose — BoxGeometry(0.08, 0.06, 0.05), dog_nose, y=0.33, z=0.6
├── 左眼 eyeL — SphereGeometry(r=0.035), dog_eye, x=-0.08, y=0.38, z=0.48
├── 右眼 eyeR — SphereGeometry(r=0.035), dog_eye, x=+0.08, y=0.38, z=0.48
├── 左耳 earL — BoxGeometry(0.1, 0.18, 0.08), dog_ear, x=-0.16, rotation.z=0.3, name='earL'
├── 右耳 earR — BoxGeometry(0.1, 0.18, 0.08), dog_ear, x=+0.16, rotation.z=-0.3, name='earR'
├── 舌头 tongue — BoxGeometry(0.06, 0.02, 0.08), dog_tongue, y=0.24, z=0.56, name='tongue'
├── 项圈 collar — BoxGeometry(0.32, 0.05, 0.32), dog_collar, y=0.32, z=0.22
├── 前左腿 legFL — CylinderGeometry(r=0.045, h=0.16), dog_body, x=-0.1, z=0.18, name='legFL'
├── 前右腿 legFR — CylinderGeometry(r=0.045, h=0.16), dog_body, x=+0.1, z=0.18, name='legFR'
├── 后左腿 legBL — CylinderGeometry(r=0.045, h=0.16), dog_body, x=-0.1, z=-0.18, name='legBL'
├── 后右腿 legBR — CylinderGeometry(r=0.045, h=0.16), dog_body, x=+0.1, z=-0.18, name='legBR'
├── 尾巴1 tail1 — CylinderGeometry(0.04→0.03, h=0.2), dog_tail, rotation.x=-0.8, name='tail1'
└── 尾巴2 tail2 — CylinderGeometry(0.03→0.02, h=0.12), dog_tail, rotation.x=-1.2, name='tail2'
```

### 行为数据初始化

模型创建时在 `group.userData.dogData` 上挂载行为状态数据：

```js
group.userData.dogData = {
    originX: 0,          // 放置原点 X
    originZ: 0,          // 放置原点 Z
    targetX: 0,          // 移动目标 X
    targetZ: 0,          // 移动目标 Z
    speed: 0.007 + Math.random() * 0.006,  // 移动速度（比猫快）
    state: 'idle',       // 状态: idle / walking / sitting / running
    stateTimer: 0,       // 状态计时器
    stateDuration: 2 + Math.random() * 3,  // 当前状态持续时间
    walkPhase: 0,        // 走路动画相位
    wanderRadius: 3.5,   // 活动范围半径（比猫大）
    tailWagSpeed: 8      // 尾巴摇摆速度
};
```

### 与猫猫的对比

| 属性 | 猫猫 | 狗狗 |
|---|---|---|
| 移动速度 | `0.005 + random*0.005` | `0.007 + random*0.006` |
| 活动范围 | `2.5` | `3.5` |
| 行为状态 | idle / walking / sitting | idle / walking / sitting / **running** |
| 特有部件 | 三角耳、粉色耳内侧 | 垂耳、舌头、项圈 |
| 尾巴摇摆 | 慢速 | 快速（tailWagSpeed=8） |

---

## 三、放置逻辑

> 文件：`src/GridSystem.js` — `placeObject()` 方法

狗狗采用**特殊放置**逻辑——需要有地块但**不占用 object 槽位**，可以与其他物体共存于同一格子：

```js
} else if (this.currentType === 'dog') {
    const key = `${x},${z}`;
    const cell = this.gridData.get(key);
    if (!cell || !cell.ground) return; // 必须有地块

    const mesh = this.resourceManager.createMesh('dog');
    mesh.position.set(x, 0.2, z);
    this.scene.add(mesh);

    // 设置活动原点
    mesh.userData.dogData.originX = x;
    mesh.userData.dogData.originZ = z;
    mesh.userData.dogData.targetX = x;
    mesh.userData.dogData.targetZ = z;

    this.dogs.push(mesh);

    // 入场缩放动画
    mesh.scale.set(0, 0, 0);
    this.animateScale(mesh, 1);
}
```

**关键点：**
- 狗狗独立存储在 `this.dogs` 数组中，不写入 `gridData` 的 `object` 字段
- 放置高度为 `y=0.2`（地块表面）
- 入场时有从 0 到 1 的缩放动画

---

## 四、行为动画

> 文件：`src/World.js` — `animate()` 方法

狗狗有 **4 种行为状态**，在每帧的 `animate()` 中通过状态机驱动更新。

### 状态切换流程

```
┌─────────────────────────────────────────────────┐
│                  状态切换概率                      │
├──────────┬──────────┬──────────┬─────────────────┤
│ walking  │ running  │  idle    │   sitting       │
│  35%     │  20%     │  25%    │    20%          │
│ 2~5秒    │ 1.5~3.5秒│ 1~3.5秒 │   2~5秒         │
└──────────┴──────────┴──────────┴─────────────────┘
```

### 各状态动画详解

#### 1. walking（行走）

```js
// 移动：朝目标点移动，速度为 data.speed
// 朝向：cat.rotation.y = Math.atan2(dx, dz)
// 腿部：前后交替摆动，幅度 0.35
//   legFL/legBR: sin(walkPhase) * 0.35
//   legFR/legBL: -sin(walkPhase) * 0.35
// 尾巴：快速摇摆
//   tail1: sin(time * tailWagSpeed) * 0.4
//   tail2: sin(time * tailWagSpeed + 0.5) * 0.5
// 耳朵：轻微晃动
//   earL: sin(walkPhase * 0.5) * 0.1
//   earR: -sin(walkPhase * 0.5) * 0.1
// 身体：微微弹跳 y = 0.2 + |sin(walkPhase)| * 0.015
```

#### 2. running（奔跑）— 狗狗独有

```js
// 移动：速度 = data.speed * 2.5（是行走的2.5倍）
// 腿部：大幅摆动，幅度 0.6
// 尾巴：疯狂摇摆，速度 * 1.5
//   tail1: sin(time * tailWagSpeed * 1.5) * 0.5
//   tail2: sin(time * tailWagSpeed * 1.5 + 0.5) * 0.6
// 舌头：伸出来！scale.y = 1.5, position.y = 0.22
// 耳朵：向后飘 rotation.x = 0.3
// 身体：弹跳幅度更大 y = 0.2 + |sin(walkPhase)| * 0.04
```

#### 3. idle（发呆）

```js
// 身体：轻微呼吸起伏 y = 0.2 + sin(time * 2) * 0.005
// 腿部：缓慢恢复 rotation.x *= 0.9
// 尾巴：慢速摇摆（即使发呆也摇尾巴——狗狗特色）
//   tail1: sin(time * 3) * 0.25
//   tail2: sin(time * 3 + 0.5) * 0.3
// 耳朵：缓慢恢复 rotation.x *= 0.9
// 舌头：缓慢收回 scale.y = scale.y * 0.95 + 1 * 0.05
```

#### 4. sitting（坐下）

```js
// 身体：降低 y = 0.16 + sin(time * 1.5) * 0.003
// 后腿：弯曲 rotation.x → 0.5（缓动）
// 前腿：恢复 rotation.x *= 0.9
// 尾巴：轻轻摇
//   tail1: sin(time * 2) * 0.15
//   tail2: sin(time * 2 + 0.5) * 0.2 + 0.2
// 耳朵：恢复 rotation.x *= 0.9
```

### 状态转换图

```
         ┌──────────┐
    ┌───>│  idle    │<───┐
    │    │ (25%)    │    │
    │    └────┬─────┘    │
    │         │          │
    │    ┌────▼─────┐    │
    ├───>│ walking  │────┤  到达目标 → idle
    │    │ (35%)    │    │
    │    └────┬─────┘    │
    │         │          │
    │    ┌────▼─────┐    │
    ├───>│ running  │────┤  到达目标 → idle
    │    │ (20%)    │    │
    │    └────┬─────┘    │
    │         │          │
    │    ┌────▼─────┐    │
    └────│ sitting  │────┘
         │ (20%)    │
         └──────────┘
```

---

## 五、清除逻辑

> 文件：`src/UIManager.js` — `clearAll()` 方法

```js
// 清除所有狗狗
if (this.gridSystem.dogs) {
    this.gridSystem.dogs.forEach(dog => {
        this.world.scene.remove(dog);
    });
    this.gridSystem.dogs = [];
}
```

---

## 六、完整生命周期

```
材质定义 (ResourceManager 构造函数)
    ↓
模型创建 (_createDog: 几何体拼装 + 行为数据初始化)
    ↓
放置到场景 (GridSystem.placeObject: 检查地块 → 创建模型 → 设置原点 → 入场动画)
    ↓
每帧状态机驱动动画 (World.animate: 状态切换 → 移动/腿部/尾巴/耳朵/舌头动画)
    ↓
清除回收 (UIManager.clearAll: 从场景移除 → 清空数组)
```

---

## 七、狗狗独有特征（与猫猫的区别）

1. **奔跑状态 (running)**：猫猫没有此状态，狗狗奔跑时速度是行走的 2.5 倍
2. **舌头伸缩**：奔跑时舌头伸出（scale.y=1.5），停下后缓慢收回
3. **耳朵飘动**：奔跑时耳朵向后飘（rotation.x=0.3），模拟风吹效果
4. **项圈装饰**：红色项圈（`dog_collar`），猫猫没有
5. **垂耳设计**：使用 BoxGeometry 模拟垂耳，猫猫使用 ConeGeometry 模拟尖耳
6. **尾巴摇摆更快**：专属 `tailWagSpeed` 参数控制，即使发呆也会摇尾巴
7. **活动范围更大**：`wanderRadius=3.5`（猫猫为 2.5）
8. **移动速度更快**：基础速度 `0.007~0.013`（猫猫为 `0.005~0.01`）
