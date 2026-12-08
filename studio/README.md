# Portable Studio (`studio/`)

**Portable Studio** 是面向开源复古掌机（RG351P / `3:2`、`4:3`、`1:1`、`16:9`）的非传统 IDE 可视化工作台。应用**不暴露文件树与源码编辑器**——开发者只需打开一个项目目录、选择本地已安装的 AI Harness CLI，即可通过自然语言完成：

1. **Vibe Build**：自然语言生成/迭代 LuaJIT 5.1 / LÖVE 11.5 游戏与应用
2. **Asset Forge**：像素素材规格约束、调色板映射与清单资源注册
3. **Controls & Theme**：物理按键 -> 逻辑动作 -> 屏幕字形三层重映射，5 套掌机主题实时切换
4. **Playtest & Sim**：多纵横比实机边框试玩、`simulator/simctl.py` 集成与故障注入
5. **Package & Ship**：生成启动脚本、`portable.manifest.json` 与 `registry/store.unistore.json` 发布产线

## 目录结构

```text
studio/
├── README.md
├── protocol/
│   └── portable-studio.schema.json   # Studio 请求/事件/清单元数据 JSON Schema (Draft 2020-12)
├── bridge/
│   └── portable-studio-bridge.py     # 本地 Loopback (127.0.0.1:18420) Companion Bridge（MAS 沙盒桥接与 CLI 探测）
├── macos/
│   ├── PortableStudio/               # SwiftUI macOS 原生应用工程（macOS 14+, Swift 5.9）
│   ├── Packaging/                    # Info.plist / PrivacyInfo.xcprivacy / Dual-Edition Entitlements / ExportOptions
│   └── scripts/
│       ├── generate-icon.py          # 纯 Python 1024x1024 应用图标 & AppIcon.icns 生成器
│       └── build-macos-app.sh        # 一键编译 .app / 签名 / 打包 .dmg / 可选 MAS .pkg
└── windows/
    └── README.md                     # Windows 版（WinUI 3 / Tauri）后期架构预留说明
```

## 快速构建与测试（macOS 14+）

```bash
# 运行 Swift 单元测试
cd studio/macos/PortableStudio && swift test

# 检查本机 Harness CLI 与桥接健康状态
python3 studio/bridge/portable-studio-bridge.py --check

# 编译发布版本 .app 与 .dmg（输出至 studio/macos/dist/）
bash studio/macos/scripts/build-macos-app.sh --version 0.1.0 --run-tests
```

详见架构与 App Store 上架方案：[docs/12-portable-studio-architecture-and-appstore-plan.md](../docs/12-portable-studio-architecture-and-appstore-plan.md)。
