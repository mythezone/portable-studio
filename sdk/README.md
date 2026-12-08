# PortableSDK — 端侧统一运行时接口与 LÖVE 11.5 UI/引擎 SDK

本目录既包含面向 **Tier 1 WebView (`window.PortableSDK`)** 的接口契约，也包含面向 **Tier 2 LÖVE 11.5 (LuaJIT 5.1)** 的**开箱即用可运行 SDK (`sdk/lua/portable/`)**。

## 1. LÖVE 11.5 掌机引擎与自适应 UI SDK (`sdk/lua/portable/`)

- [`lua/portable/display.lua`](lua/portable/display.lua)：支持 `3:2` (`480×320`)、`4:3` (`960×720`)、`1:1` (`720×720`)、`16:9` (`1920×1080`) 自适应重排、5% 短边安全区、像素世界整数缩放与设备边框预设。
- [`lua/portable/theme.lua`](lua/portable/theme.lua)：内置 `midnight_neon`、`dmg_olive`、`famicom_classic`、`amoled_black`、`paper_light` 五套高对比度语义主题及热切换持久化。
- [`lua/portable/input.lua`](lua/portable/input.lua)：物理位置层 → 逻辑动作层 → `xbox`/`ns`/`ps`/`kbd` 键帽层三层解耦、在线可视化改键 `rebind()`、径向死区校准、120 ms 动作缓冲与 `SELECT+START` 800 ms 和弦。
- [`lua/portable/ui.lua`](lua/portable/ui.lua)：纯手柄控件库（`FocusGrid`、`TabBar`、`Card`、`Toggle`、`Slider`、`Modal`、`Toast`、`OnScreenKeyboard`、`DebugHUD`）。
- [`lua/portable/engine.lua`](lua/portable/engine.lua)：`SceneManager`、`FixedTimestep` (60 Hz)、`Camera2D` (Trauma 震屏)、`AudioSynth` (纯 Lua 程序化音效) 与 `SaveStore` (JSON 槽位存取)。
- [`lua/portable/init.lua`](lua/portable/init.lua)：统一入口 `require("portable")`。

> 可运行演示见 [`../apps/ui-showcase/README.md`](../apps/ui-showcase/README.md)，设计规范见 [`../docs/11-adaptive-ui-input-and-engine-sdk.md`](../docs/11-adaptive-ui-input-and-engine-sdk.md)。

## 2. `window.PortableSDK` v1 接口概览（Tier 1 Web）

| 命名空间 | 核心方法 | 说明 |
|---|---|---|
| `device` | `getProfile()` / `onChange(fn)` | 获取设备型号、SoC、屏幕像素/DPR/安全边距、`refreshHz`、布局模式（`xbox`/`ns`）、确认键（`south`/`east`）及硬件能力集 |
| `input` | `snapshot()` / `subscribe(fn)` / `glyph(action)` | **同步零跨桥读最新物理输入帧**（按键、`lx/ly/rx/ry` ∈ `[-1,1]`、`lt/rt` ∈ `[0,1]`），按物理位置表达并动态返回本地化键帽字符 |
| `haptics` | `play({durationMs, strong, weak})` / `stop()` | 1–1000 ms 震动控制；无马达设备返回 `UNSUPPORTED`，不阻塞主逻辑 |
| `sensors` | `subscribe("gyro", {hz}, fn)` | 15/30/60 Hz 六轴角速度订阅（rad/s），自动按当前屏幕方向对齐坐标系，后台自动休眠 |
| `storage` | `list()` / `read()` / `write()` / `remove()` / `sync()` / `resolve()` | 分槽位持久化与基于 ETag（`ifRev`）的云端乐观锁同步及手动冲突裁决 |
| `lifecycle` | `state()` / `on(event, fn)` / `requestExit()` | 监听 `pause`/`resume`/`background`/`memoryPressure`，将退出权交给 `console-hub` |
| `hmr` | `accept(moduleId, fn)` / `dispose(moduleId, fn)` / `ready(rev)` | Tier 1 `<300 ms` 热重载状态交换（上限 256 KiB）；正式发布环境 `hmr.enabled === false` |
| `net` | `fetch(url, options)` | 仅限 manifest 中声明 `net_fetch` 且命中 `https://` `origins` 白名单的受管网络请求 |
| `account` | `getUser()` / `getDeviceBadge()` / `checkEntitlement()` | 获取当前 `Portable ID`、像素名片、绑定掌机徽章与付费作品/同乐券离线签发授权票据 |
| `social` | `getFriends()` / `setPresence(state)` / `shareWork(opts)` | 拉取好友在线富状态（Rich Presence），触发面对面 `L1+R1` 近场交友与按 `sharing.mode` 规则向好友隔空传包或发放同乐券 |
| `netplay` | `inviteFriend(friendId)` / `onInvite(fn)` / `sendState(buf)` / `onPeerState(fn)` | **零 IP 配置原生好友联机**：同局域网自动走 `<3ms` mDNS P2P 直连，跨公网自动切换 STUN/云端中继 |
| `achievements` | `unlock(id)` / `list()` | 触发系统统一像素奖杯浮层与震动，由闭源 `portable-agentd` 本地硬件签名防篡改并联网同步至个人主页 |

> **开闭源职责边界**：`PortableSDK` 接口声明与开发工具链完全公开免费；底层账号密钥、近场交友握手、`guest_pass` 同乐券租约锁、云中继穿透与防作弊成就账本均由闭源核心系统（`portable-agentd` + `apps/console-hub`）安全承载。完整架构见 [`../docs/09-social-account-and-closed-core-strategy.md`](../docs/09-social-account-and-closed-core-strategy.md) 与 [`../docs/02-network-console-architecture.md`](../docs/02-network-console-architecture.md)。
