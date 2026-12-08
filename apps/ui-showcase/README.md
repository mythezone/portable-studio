# `apps/ui-showcase` — 自适应 UI / 5 主题 / 改键 / 引擎 SDK 交互演示

基于 [`sdk/lua/portable/`](../../sdk/lua/portable/init.lua) 构建的 LÖVE 11.5 全功能演示应用：

1. **`1:THEMES`**：实时热切换 5 套 WCAG 主题（`Midnight Neon`、`DMG Olive`、`Famicom Classic`、`AMOLED Black`、`Paper Light`）并按 `3:2`、`4:3`、`1:1`、`16:9` 自动重排网格列数。
2. **`2:REMAP`**：纯手柄在线互换逻辑动作映射、切换 `Xbox / NS / PS / KBD` 键帽图例、调节摇杆死区滑块。
3. **`3:OSK`**：纯手柄全向软键盘（On-Screen Keyboard）与 A/B 双槽校验存档弹窗。
4. **`4:ENGINE`**：60 Hz 固定步长迷你世界（整数像素缩放）+ Trauma 震屏 + 纯 Lua 程序化复古音效 + 安全区 DebugHUD。

## 本地运行

```bash
love apps/ui-showcase
# 自动化无阻塞自检：
PORTABLE_SELFTEST=1 love apps/ui-showcase
```
