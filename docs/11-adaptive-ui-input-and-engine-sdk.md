# 掌机多屏自适应 UI、五套主题、三层操作映射与 LÖVE 11.5 引擎 SDK 规范

> **设计目标**：让任何 AI Agent 或开发者写的掌机 App 与游戏，用**同一套纯 Lua (`sdk/lua/portable/`) 代码**，无需修改业务逻辑即可在 `RG351P (480×320 · 3:2)`、`RG406H (960×720 · 4:3)`、`RG Cube (720×720 · 1:1)`、`RG556 (1920×1080 · 16:9)` 四类屏幕、五套高对比度主题、Xbox/NS/PS/键盘四套键帽以及玩家自定义按键之间无缝自适应切换。

---

## 1. 模块边界（`sdk/lua/portable/`，严格遵守 LuaJIT 5.1 语法）

| 模块 | 职责与持有状态 | 对作品暴露的核心能力 |
|---|---|---|
| [`display.lua`](../sdk/lua/portable/display.lua) | 当前窗口/Drawable 像素、DPI、安全边距、虚拟画布变换 | `measure()`, `aspectClass`, `columnsForAspect()`, 像素世界画布 (`240×160` 整数倍缩放) 与 UI 重排两阶段绘制 |
| [`theme.lua`](../sdk/lua/portable/theme.lua) | 5 套语义化主题表、当前激活主题 ID、修订号 `revision` | 12 项标准语义 Token 查询、`set(id)` / `next()` 零状态丢失热切换与 JSON 持久化 |
| [`input.lua`](../sdk/lua/portable/input.lua) | 物理按钮/摇杆/扳机、径向死区校准、DAS/ARR 连发、120ms 缓冲 | 三层映射 (`physical → action → glyph`)、运行时可视化改键 `rebind()`、`SELECT+START` 800 ms 和弦 |
| [`ui.lua`](../sdk/lua/portable/ui.lua) | 控件树、稳定焦点 ID、模态栈、提示队列 | 纯手柄 `FocusGrid`、`TabBar`、`Card`、`Toggle`、`Slider`、`Modal`、`Toast`、`OnScreenKeyboard`、`DebugHUD` |
| [`engine.lua`](../sdk/lua/portable/engine.lua) | 场景栈、60 Hz 定步长累积器、相机、音源池、存档槽 | `SceneManager`、`FixedTimestep`、`Camera2D` (Trauma 震屏)、`AudioSynth` (纯 Lua 音效)、`SaveStore` (A/B 双槽校验) |

---

## 2. 多屏自适应与双画布分离（`display.lua`）

1. **逻辑标尺与 5% 短边安全区**：设物理像素宽高为 `W, H`，`short = min(W, H)`，`unit = short / 360`，安全距 `pad = ceil(0.05 * short)` 与系统 inset 取较大值形成 `safeRect`。背景全屏铺满，核心文本、焦点环、按键图标与软键盘必须留在 `safeRect` 内部。
2. **宽高比自动分类与栏位重排**：`a = W / H`，`a < 1.20` 为 `square`（最大 1 列）、`1.20 <= a < 1.60` 为 `classic`（最大 2 列）、`a >= 1.60` 为 `wide`（最大 3 列），通过 `columnsForAspect(layout, minCard)` 自动重排，重排时**保留当前焦点控件 ID**。

| 代表机型 / 分辨率 | 分类 (`aspect`) | 5% 安全距 | `unit` | 默认卡片列数 | 像素世界画布（短边 ≥ 160） |
|---|---|---:|---:|---:|---|
| **RG351P** `480×320` (`3:2`) | `classic` | 16 px | `0.889` | 2 | `240×160`（整 2×） |
| **兼容档** `640×480` (`4:3`) | `classic` | 24 px | `1.333` | 2 | `213×160`（整 3×，横余 1 px） |
| **RG406H** `960×720` (`4:3`) | `classic` | 36 px | `2.000` | 2 | `240×180`（整 4×） |
| **RG Cube** `720×720` (`1:1`) | `square` | 36 px | `2.000` | 1 | `180×180`（整 4×） |
| **便携 720p** `1280×720` (`16:9`) | `wide` | 36 px | `2.000` | 3 | `320×180`（整 4×） |
| **RG556** `1920×1080` (`16:9`) | `wide` | 54 px | `3.000` | 3 | `320×180`（整 6×） |

3. **世界整数缩放与 UI 原生重排分离**：游戏世界用 `nearest` 整数倍缩放保证像素刀锋锐利；HUD 与菜单脱离相机震动和低分世界画布，直接按 `unit` 渲染在高清屏幕坐标中。

---

## 3. 五套高对比度可切换主题（WCAG 核验）

所有控件仅引用 12 个语义 Token（`bg`, `surface`, `panel`, `border`, `primary`, `accent`, `text`, `muted`, `ok`, `warn`, `danger`, `focus`），按 WCAG 相对亮度保证小屏可读性（正文 ≥ 4.5:1，边框与焦点环 ≥ 3:1）且状态从不单独靠颜色传达（必配文字或前导色条）。

| 主题 ID | 适用场景与视觉定位 | `bg` | `surface` | `panel` | `primary` | `accent` | `text` | `focus` |
|---|---|---|---|---|---|---|---|---|
| **`midnight_neon`** | 默认赛博暗夜（RG351P / IPS 最佳） | `#070B12` | `#101826` | `#182236` | `#5CFFE6` | `#FF4D8D` | `#F4F7FF` | `#FFE14A` |
| **`dmg_olive`** | 初代 Game Boy 反射式橄榄绿液晶 | `#C6D4A4` | `#B7C98A` | `#9BBC0F` | `#0F380F` | `#245624` | `#0F380F` | `#0F380F` |
| **`famicom_classic`** | 红白机暖黑壳 + 卡带金红 | `#1A120E` | `#2A1B14` | `#3A261C` | `#C8102E` | `#E6B325` | `#FFF4E5` | `#FFD56A` |
| **`amoled_black`** | RG556 等 OLED 屏纯黑灭点省电模式 | `#000000` | `#000000` | `#101010` | `#7CFFB2` | `#FFD56A` | `#F2F2F2` | `#FFFFFF` |
| **`paper_light`** | 强光户外高对比浅色墨水屏模式 | `#F7F4EC` | `#E7E1D4` | `#FFFCF7` | `#0E3A78` | `#9A3412` | `#14120E` | `#0B1F4D` |

---

## 4. 三层操作映射与手柄手感引擎（`input.lua`）

```text
物理位置层 (physical-v1)  ──►  语义动作层 (context: ui / game)  ──►  设备键帽图例层 (glyph)
south/east/west/north           confirm / cancel / jump / action      Xbox: A / B / X / Y
up/down/left/right              menu / prev_tab / next_tab            NS:   B / A / Y / X
l1/r1/l2/r2/l3/r3/select/start  (支持玩家可视化互换 rebind)            PS:   × / ○ / □ / △
                                                                      KBD:  Z / X / C / V
```

- **手感时钟三大约束**：
  1. **方向连发器**：首次按下即响应，长按 **DAS = 240 ms** 后按 **ARR = 75 ms** 连发（左摇杆模拟方向共用）。
  2. **120 ms 动作缓冲**：在落地前按下的 `jump` 动作保存 120 ms，在条件合法的首个物理步消费一次。
  3. **`SELECT+START` 800 ms 系统保留和弦**：物理层双键共同按住满 800 ms 触发退出/暂停浮层；提前松开或单按时正常透传给当前上下文。
- **径向死区**：设默认死区 `d = 0.16`、非线性曲线 `γ = 1.5`，先去死区再做 `((r - d)/(1 - d))^γ` 平滑归一化，兼顾霍尔摇杆与 RG351P 电位器摇杆微操。

---

## 5. 展示与验收入口

已构建交互式验收应用 [`apps/ui-showcase/`](../apps/ui-showcase/README.md)，覆盖 4 个页签（`1:THEMES` 5 主题 + 4 种分辨率动态重排、`2:REMAP` 在线改键 + Xbox/NS/PS/KBD 切换 + 死区滑块、`3:OSK` 纯手柄软键盘与弹窗、`4:ENGINE` 60 Hz 固定步长 + Camera2D 震屏 + AudioSynth 音效 + DebugHUD）。本地终端运行 `love apps/ui-showcase` 即可立即体验（支持 `PORTABLE_SELFTEST=1` 自动化验证）。
