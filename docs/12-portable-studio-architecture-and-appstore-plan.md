# `Portable Studio` macOS（及未来 Windows）非传统 IDE 视觉工作台与双轨上架架构

> **核心定位**：`Portable Studio` **不提供代码编辑器、也不提供复杂的文件树**。开发者或玩家只需要“打开一个作品目录 → 选中本机任意 AI Harness CLI → 通过自然语言驱动资产生成、游戏与 UI 修改、真机比例与故障注入试玩、一键打包上传”。

---

## 1. 整体架构：三端共享 `portable-studio.schema.json`

```mermaid
flowchart LR
    UI["Portable Studio Native UI (macOS SwiftUI / 未来 Windows WinUI3)"] -->|Typed DTO: studio/protocol| Backend{"执行后端路由"}
    Backend -->|Direct DMG 版: Hardened Runtime| Direct["本机 Process 执行器"]
    Backend -->|App Store 沙箱版: 127.0.0.1 loopback| Bridge["portable-studio-bridge (可选伴侣) / 云端 Worker"]
    Direct & Bridge --> CLIs["本机 Harness CLIs: Codex / Claude / Antigravity / Grok / Kimi / CodexHost"]
    Direct & Bridge --> Sim["RG351P 硬件孪生 (simctl.py) & LÖVE 11.5 / H5 WebView"]
    Direct & Bridge --> Ship["产物打包 (.love/.zip + SHA-256) / UniStore PR / GitHub Pages"]
```

- 统一契约文件：[`../studio/protocol/portable-studio.schema.json`](../studio/protocol/portable-studio.schema.json)（Draft 2020-12，支持 `hello`、`workspace.open`、`job.start`、`job.state`、`job.progress`、`preview.input` 全部类型化消息）。

---

## 2. 本机六大 Harness CLI 非交互调度规范（2026-12-08 实机核对）

Studio 独立探测 `~/.local/bin`、`~/.grok/bin`、`~/.kimi-code/bin`、`/opt/homebrew/bin` 及 `/Applications/codexhost.app/Contents/MacOS/codexhost`（不依赖终端环境变量 `PATH`），通过以下精准非交互命令自动注入当前作品的视口（如 `480×320 · 3:2`）、`PortableSDK` 与目标需求：

| Harness | 实测安装路径 / 版本 | 非交互执行命令模板 | 进度解析方式 |
|---|---|---|---|
| **Codex** | `~/.local/bin/codex` (`0.172.0`) | `codex exec -C <ROOT> --sandbox workspace-write --skip-git-repo-check --json -`（`stdin` 传入 Prompt） | 解析 stdout JSONL 事件 |
| **Claude Code** | `~/.local/bin/claude` (`2.1.336`) | `claude -p --verbose --output-format stream-json --include-partial-messages`（`cwd=<ROOT>`，`stdin` 传入） | 解析流式 JSON 块与终态 result |
| **Antigravity (`agy`)** | `~/.local/bin/agy` (`1.5.24`) | `agy -p <PROMPT> --sandbox --output-format stream-json`（`cwd=<ROOT>`） | 解析 NDJSON 事件流 |
| **Grok** | `~/.grok/bin/grok` (`1.0.106`) | `grok --cwd <ROOT> --output-format stream-json --include-partial-messages -p <PROMPT>` | 解析 stream-json 增量正文 |
| **Kimi Code** | `~/.kimi-code/bin/kimi` (`2.9.0`) | `kimi -p <PROMPT> --output-format stream-json`（`cwd=<ROOT>`） | 解析 stream-json 输出 |
| **CodexHost** | `/Applications/codexhost.app/.../codexhost` (`0.38.0`) | `codexhost delegate start --harness <id> --cwd <ROOT> --task-file - --format json`，配合 `thread wait` / `thread read` | 结构化 Thread 状态流 |

---

## 3. 五大可视化舞台（Zero-Code-Editor UX）

桌面铬框采用「**试验台 Workbench**」视觉风格（深褐黑底 `#12110E`、工坊米白卡片 `#E7E1D4`、PCB 阻焊绿主按钮 `#1E3A28`、印章红撤回 `#D0121A`、黄铜焦环 `#C6A15B`），保证与掌机预览区内部的 5 套主题严格区分、互不干扰：

1. **`1 · Vibe Build`（自然语言开发台）**：顶部 6 枚 Harness CLI 实时可用状态胶囊 + 1 句话自然语言输入框 + 快捷需求芯片 + **非代码变更摘要卡**（只显示“改了什么手感/画面 + 一键验证”）。
2. **`2 · Asset Forge`（资源生成工坊）**：精灵（`16×16 / 32×32` 4 色）、4/8 色调色板、可拼接瓦片、4 声道芯片音乐、短于 200 ms 音效、掌机图标等带技术约束只读戳记的预设生成 + 像素整数倍资产画廊。
3. **`3 · Controls & Themes`（可视化键位与主题工坊）**：在掌机实体轮廓图上点击按键切换动作映射、切换 `Xbox / NS / PS` 键帽与摇杆死区，实时切换并预览 5 套掌机主题一键写回项目 `portable.studio.json`。
4. **`4 · Playtest & Sim`（嵌入式实机框试玩 + 硬件故障注入）**：切换 `RG351P (3:2)` / `RG406H (4:3)` / `RG Cube (1:1)` / `RG556 (16:9)` 实机边框，H5 作品直接在内置 `WKWebView` 试玩，LÖVE 作品一键拉起；右侧集成 **电量 / CPU 温度 / 1 GB 剩余内存 / Wi-Fi·有线·断网** 滑块直连 [`simulator/simctl.py`](../simulator/simctl.py)。
5. **`5 · Package & Ship`（一键打包 & 发布）**：产出 `.love` / `.zip` 及完整小写 SHA-256，一键生成 `registry/packages/<id>.json`、展示所在文件夹，或无线推送到 RG 掌机。

---

## 4. Mac App Store 合规 vs GitHub Pages Direct DMG 双轨发行策略

| 维度 | **Direct DMG 轨（GitHub Releases + Pages 下载）** | **Mac App Store 轨（沙箱合规上架）** |
|---|---|---|
| **可执行能力** | 无沙盒，Hardened Runtime，**直接 `Process` 调度本机所有 CLI、LÖVE 11.5 与 `simctl.py`** | 严格遵守 **Guideline 2.4.5**（`com.apple.security.app-sandbox`、`user-selected.read-write`、`bookmarks.app-scope`、`network.client`）；内含内置示例工作区供审核员离线零配置验收，本机 CLI 可通过独立的 [`portable-studio-bridge`](../studio/bridge/portable-studio-bridge.py)（`127.0.0.1:18420`）或云端接口完成调度 |
| **签名与公证** | `Developer ID Application` + `xcrun notarytool` 公证装订 + `hdiutil` 生成 `.dmg` | `Apple Distribution` 签名 App + `3rd Party Mac Developer Installer` (`productbuild`) 生成 `.pkg` 上传 App Store Connect（**不走** `notarytool`） |
| **隐私合规文件** | 内置 `Info.plist` + `PrivacyInfo.xcprivacy`（`CA92.1` / `3B52.1` / `C617.1` / `85F4.1` / `E174.1`，无多余 API 声明） | 同左，App Store 隐私标签 **Data Not Collected**，不含 Sparkle 与应用外更新器 |

### 打包脚本与实操（[`studio/macos/scripts/build-macos-app.sh`](../studio/macos/scripts/build-macos-app.sh)）
```bash
# 1. 运行 Swift 单元测试并构建 Release .app 与 .dmg（本地验证 / GitHub Release）
cd studio/macos/PortableStudio && swift test
bash studio/macos/scripts/build-macos-app.sh --version 0.1.0

# 2. 使用已安装的 Developer ID 正式签名并准备公证（Direct DMG 轨）
bash studio/macos/scripts/build-macos-app.sh --version 0.1.0 \
  --identity "Developer ID Application: Ziying Zhang (NK99R2LC45)"

# 3. App Store 轨（Apple Distribution + Mac Installer Distribution 生成 .pkg）
bash studio/macos/scripts/build-macos-app.sh --version 0.1.0 --app-store \
  --identity "Apple Distribution: Ziying Zhang (NK99R2LC45)" \
  --installer-identity "3rd Party Mac Developer Installer: <Your Name> (<TEAMID>)"
```

---

## 5. 分阶段开发计划（P0 → P3）

- **P0（本轮已完成交付）**：`sdk/lua/portable/` 全套 5 模块引擎/UI/主题/映射 SDK、`apps/ui-showcase/` 可运行验证应用、`studio/protocol/` 协议、`studio/bridge/` 本地伴侣桥、`studio/macos/PortableStudio` SwiftUI 原生桌面应用与单元测试、真实 `.app`/`.dmg` 打包、GitHub 公开仓库 + Release + Pages 下载门户（`site/`）。
- **P1（Apple 公证与 App Store Connect 送审）**：在 Xcode Organizer / Transporter 补齐 `3rd Party Mac Developer Installer` 证书与 Provisioning Profile，完成 `notarytool` 公证装订与 App Store 提审（使用 [`docs/12` 第 4 节](#4-mac-app-store-合规-vs-github-pages-direct-dmg-双轨发行策略) 的自包含审核路径）。
- **P2（真机端闭环联动）**：将 `Studio` 的 Playtest 按钮直连 `portable-mcp` / SSH 实时帧流与真机控制，打通“改一句话 → RG351P / RG406H 掌机屏幕实时刷新”。
- **P3（Windows 版补齐）**：基于 [`studio/windows/README.md`](../studio/windows/README.md) 落地 WinUI 3 或 Tauri v2 客户端，100% 复用 `studio/protocol/` 与 `portable-studio-bridge`。
