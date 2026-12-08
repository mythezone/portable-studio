# `studio/windows/` — Windows 可视化工作台演进骨架

`Portable Studio` 的 Windows 客户端将在后续补齐，**100% 复用相同的架构契约、五阶段视觉体验与通信协议**：

1. **推荐技术栈**：**WinUI 3 (Windows App SDK)** 或 **Tauri v2（Rust 后端 + 原生 WebView2）**，与 macOS 保持统一的「试验台 Workbench」深褐黑 + 工坊纸卡片色调（仅将全局快捷键从 `Cmd` 映射到 `Ctrl`）。
2. **协议与桥接复用**：
   - 直接复用 [`../protocol/portable-studio.schema.json`](../protocol/portable-studio.schema.json) 契约；
   - 本地调度同样支持内置进程执行器（Direct MSIX/Installer）与 [`../bridge/portable-studio-bridge.py`](../bridge/portable-studio-bridge.py)（Microsoft Store 沙箱伴侣模式）。
3. **Windows 侧试玩差异**：
   - H5 试玩画布使用 **WebView2**；
   - LÖVE 11.5 直接调度本机 `love.exe`（视口 `viewport` 模式直接覆盖 `3:2` / `4:3` / `1:1` / `16:9`），在检测到 WSL2 挂载了 Linux 环境时开放 `rg351p-twin` 全系统仿真模式。
