#!/bin/bash
XDG_DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_DIR="${SCRIPT_DIR}"
[ -d "/roms/ports/ui-showcase" ] && APP_DIR="/roms/ports/ui-showcase"

if command -v love >/dev/null 2>&1; then
  LOVE_BIN="$(command -v love)"
elif [ -x "/roms/ports/PortMaster/runtimes/love_11.5/love" ]; then
  LOVE_BIN="/roms/ports/PortMaster/runtimes/love_11.5/love"
else
  echo "ERROR: LÖVE 11.5 binary not found" >&2
  exit 1
fi

export SDL_AUDIODRIVER="${SDL_AUDIODRIVER:-alsa}"
if [ -z "${DISPLAY:-}" ] && [ -z "${WAYLAND_DISPLAY:-}" ]; then
  export SDL_VIDEODRIVER="${SDL_VIDEODRIVER:-kmsdrm}"
  export SDL_RENDER_DRIVER="${SDL_RENDER_DRIVER:-opengles2}"
fi

exec "$LOVE_BIN" "$APP_DIR"
