#!/usr/bin/env bash
set -euo pipefail

SIM_ROOT="${PORTABLE_SYSFS_ROOT:-/tmp/portable-rg351p-sim}"
REPORT_PATH="${PORTABLE_HW_REPORT:-/tmp/portable-hw-report.json}"

python3 /workspace/simulator/simctl.py init --root "$SIM_ROOT" >/dev/null
sh /workspace/rg-system/rg351p/hw-probe.sh "$REPORT_PATH"

MODE="${1:-selftest}"
case "$MODE" in
  selftest)
    export PORTABLE_SELFTEST=1
    exec xvfb-run -a -s "-screen 0 480x320x24" love /workspace/apps/hw-inspector
    ;;
  screenshot)
    OUT_PNG="${2:-/tmp/rg351p-480x320.png}"
    xvfb-run -a -s "-screen 0 480x320x24" sh -c "
      love /workspace/apps/hw-inspector &
      PID=\$!
      sleep 2
      import -window root \"$OUT_PNG\"
      kill \$PID 2>/dev/null || true
    "
    echo "[OK] Captured 480x320 screenshot at $OUT_PNG"
    ;;
  shell)
    exec /bin/bash
    ;;
  *)
    exec "$@"
    ;;
esac
