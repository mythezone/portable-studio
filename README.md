# Portable Studio

> Visual natural-language workbench (**zero file-tree / source editor**) & adaptive multi-screen Lua / LÖVE 11.5 SDK for retro handheld consoles (`RG351P` `3:2`, `4:3`, `1:1`, `16:9`).

- **Download & Interactive Preview (GitHub Pages)**: <https://mythezone.github.io/portable-studio/>
- **macOS DMG Release (`v0.1.0`)**: [PortableStudio-0.1.0-macOS-arm64.dmg](https://github.com/mythezone/portable-studio/releases/download/v0.1.0/PortableStudio-0.1.0-macOS-arm64.dmg)

## What's Inside

- `studio/macos/PortableStudio/` — Native SwiftUI macOS 14+ workbench with 5 visual stages (**Vibe Build**, **Asset Forge**, **Controls & Theme**, **Playtest & Sim**, **Package & Ship**) and local Harness CLI detection (`codex`, `claude`, `agy`, `grok`, `kimi`, `codexhost`) + loopback companion bridge (`studio/bridge/portable-studio-bridge.py`).
- `studio/protocol/portable-studio.schema.json` — Draft 2020-12 protocol schema (`28` `$defs`).
- `sdk/lua/portable/` — LuaJIT 5.1 / LÖVE 11.5 adaptive UI, theme (`5` WCAG-verified palettes), 3-layer input mapping (`Physical -> Action -> Glyph`), and handheld engine runtime (`display.lua`, `theme.lua`, `input.lua`, `ui.lua`, `engine.lua`, `init.lua`).
- `apps/ui-showcase/`, `apps/hw-inspector/`, `games/hello-vibe/` — Playable handheld examples with automated `PORTABLE_SELFTEST=1` verification.
- `simulator/` — Cross-device resolution bezel & hardware fault-injection simulator (`simctl.py`).
- `site/` — Source of the public download portal published to GitHub Pages.

## Quick Start (macOS)

```bash
# Run Swift unit tests
cd studio/macos/PortableStudio && swift test

# Build release .app and .dmg locally
bash studio/macos/scripts/build-macos-app.sh --version 0.1.0 --run-tests

# Run the interactive Lua UI Showcase on desktop (requires LÖVE 11.5)
love apps/ui-showcase
```

## Documentation

- [Adaptive UI, Input & LÖVE 11.5 Engine SDK](docs/11-adaptive-ui-input-and-engine-sdk.md)
- [Portable Studio Architecture & App Store Plan](docs/12-portable-studio-architecture-and-appstore-plan.md)
- [RG351P Simulator & Test Matrix](docs/rg351p-simulator-and-vm-testing.md)
