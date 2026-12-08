# `games/hello-vibe` — 手柄脉冲试炼（首个可预览原型）

`hello-vibe` 是 Portable 仓库内首个可直接在桌面浏览器或掌机 Tier 1 WebView 中运行的 **单文件 Canvas2D + W3C Gamepad API 物理手柄自检与脉冲街机小游戏**。

## 验证目的

1. **三档屏幕比例安全区验证**：同时适配 `4:3`（`RG406H` 960×720）、`1:1`（`RG Cube` 720×720）与 `16:9`（`RG556` 1920×1080），按 `X` / `西键` 可开关 5% 安全区参考线。
2. **霍尔摇杆 & 线性扳机实时观测**：实时绘制 `lx/ly`、`rx/ry` 偏移与 `lt/rt`（0.00–1.00）线性行程，可用于到货或刷入 `GammaOS Next` 后的快速驱动回归。
3. **三层键位解耦演示**：按 `SELECT` 可在 Xbox（南键确认）与 Nintendo（东键确认）模式间实时切换；长按 `SELECT+START`（800 ms）触发受保护系统暂停浮层。
4. **键盘降级调试**：在 Mac/PC 无手柄直连时，支持 `WASD`/方向键移动、`Space`/`J` 确认射击、`Shift`/`K` 冲刺、`P` 暂停、`M` 切换键帽布局。

## 本地试跑

直接在现代浏览器打开 [`index.html`](index.html) 或启动静态服务：

```bash
python3 -m http.server 8080 --directory games/hello-vibe
```
