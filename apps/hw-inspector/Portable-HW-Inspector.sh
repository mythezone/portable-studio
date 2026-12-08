#!/bin/bash
# PortMaster / ArkOS / AmberELEC / Minimal Linux launcher for RG351P HW Inspector
# Copy apps/hw-inspector into /roms/ports/hw-inspector and place this script in /roms/ports/

XDG_DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

if [ -d "/roms/ports/hw-inspector" ]; then
  APP_DIR="/roms/ports/hw-inspector"
elif [ -d "$SCRIPT_DIR/hw-inspector" ]; then
  APP_DIR="$SCRIPT_DIR/hw-inspector"
else
  APP_DIR="$SCRIPT_DIR"
fi

# Run hardware probe first
if [ -x "$APP_DIR/../../rg-system/rg351p/hw-probe.sh" ]; then
  sh "$APP_DIR/../../rg-system/rg351p/hw-probe.sh" /tmp/portable-hw-report.json || true
elif [ -x "/opt/portable/rg351p/hw-probe.sh" ]; then
  sh "/opt/portable/rg351p/hw-probe.sh" /tmp/portable-hw-report.json || true
fi

# Locate LÖVE 11.5 runtime (system or PortMaster)
if command -v love >/dev/null 2>&1; then
  LOVE_BIN="$(command -v love)"
elif [ -x "/roms/ports/PortMaster/runtimes/love_11.5/love" ]; then
  LOVE_BIN="/roms/ports/PortMaster/runtimes/love_11.5/love"
elif [ -x "/usr/local/bin/love" ]; then
  LOVE_BIN="/usr/local/bin/love"
else
  echo "ERROR: LÖVE 11.5 binary not found. Install via PortMaster or apt install love." >&2
  exit 1
fi

export SDL_AUDIODRIVER="${SDL_AUDIODRIVER:-alsa}"
if [ -z "${DISPLAY:-}" ] && [ -z "${WAYLAND_DISPLAY:-}" ]; then
  export SDL_VIDEODRIVER="${SDL_VIDEODRIVER:-kmsdrm}"
  export SDL_RENDER_DRIVER="${SDL_RENDER_DRIVER:-opengles2}"
fi

exec "$LOVE_BIN" "$APP_DIR"
