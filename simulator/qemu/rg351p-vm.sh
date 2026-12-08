#!/usr/bin/env bash
# QEMU aarch64 KMSDRM Virtual Machine Runner for Anbernic RG351P Simulation
# Emulates: 4x ARM64 vCPU, 1024 MiB RAM, 480x320 virtio-gpu (/dev/dri/card0),
#           ALSA audio, 9p /workspace live mount, SSH (:2222), and uinput gamepad (:18352).
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"
CACHE_DIR="$REPO_ROOT/simulator/.vm-cache"
CI_DIR="$SCRIPT_DIR/cloud-init"

BASE_IMG_URL="https://cloud.debian.org/images/cloud/bookworm/latest/debian-12-genericcloud-arm64.qcow2"
BASE_IMG="$CACHE_DIR/debian-12-genericcloud-arm64.qcow2"
DISK_IMG="$CACHE_DIR/rg351p-disk.qcow2"
VARS_IMG="$CACHE_DIR/edk2-vars.fd"
SEED_ISO="$CACHE_DIR/seed.iso"

find_uefi_code() {
  for p in \
    /opt/homebrew/share/qemu/edk2-aarch64-code.fd \
    /usr/local/share/qemu/edk2-aarch64-code.fd \
    /usr/share/AAVMF/AAVMF_CODE.fd \
    /usr/share/qemu-efi-aarch64/QEMU_EFI.fd; do
    if [ -r "$p" ]; then
      echo "$p"
      return 0
    fi
  done
  return 1
}

find_uefi_vars_template() {
  for p in \
    /opt/homebrew/share/qemu/edk2-arm-vars.fd \
    /usr/local/share/qemu/edk2-arm-vars.fd \
    /usr/share/AAVMF/AAVMF_VARS.fd; do
    if [ -r "$p" ]; then
      echo "$p"
      return 0
    fi
  done
  return 1
}

cmd_doctor() {
  local host_os host_arch missing=0
  host_os="$(uname -s)"
  host_arch="$(uname -m)"
  echo "=== Portable RG351P QEMU VM Doctor ==="
  echo "Host: $host_os / $host_arch"

  if command -v qemu-system-aarch64 >/dev/null 2>&1; then
    echo "[OK] qemu-system-aarch64: $(command -v qemu-system-aarch64)"
  else
    echo "[MISSING] qemu-system-aarch64 (install on macOS: brew install qemu)"
    missing=1
  fi

  if command -v qemu-img >/dev/null 2>&1; then
    echo "[OK] qemu-img: $(command -v qemu-img)"
  else
    echo "[MISSING] qemu-img (included in qemu package)"
    missing=1
  fi

  if uefi_code=$(find_uefi_code); then
    echo "[OK] UEFI aarch64 firmware: $uefi_code"
  else
    echo "[INFO] UEFI aarch64 firmware not found yet (bundled with brew install qemu / apt install qemu-efi-aarch64)"
  fi

  if [ "$host_os" = "Darwin" ]; then
    if [ "$host_arch" = "arm64" ]; then
      echo "[OK] Accelerator: Apple Silicon HVF (-machine virt,accel=hvf)"
    else
      echo "[WARN] Intel Mac: will fall back to TCG software ARM64 emulation"
    fi
    command -v hdiutil >/dev/null 2>&1 && echo "[OK] ISO builder: hdiutil"
  else
    if [ -w /dev/kvm ] && [ "$host_arch" = "aarch64" ]; then
      echo "[OK] Accelerator: KVM (-machine virt,accel=kvm)"
    else
      echo "[WARN] Accelerator: TCG software ARM64 emulation"
    fi
  fi

  return $missing
}

cmd_init() {
  mkdir -p "$CACHE_DIR"
  command -v qemu-img >/dev/null 2>&1 || { echo "Install qemu first: brew install qemu" >&2; exit 1; }

  if [ ! -f "$BASE_IMG" ]; then
    echo "Downloading Debian 12 ARM64 cloud image into $BASE_IMG ..."
    curl -fL "$BASE_IMG_URL" -o "$BASE_IMG.tmp"
    mv "$BASE_IMG.tmp" "$BASE_IMG"
  fi

  if [ ! -f "$DISK_IMG" ]; then
    echo "Creating 8G overlay disk (virtual RG351P SD card) at $DISK_IMG ..."
    qemu-img create -f qcow2 -F qcow2 -b "$BASE_IMG" "$DISK_IMG" 8G
  fi

  if [ ! -f "$VARS_IMG" ]; then
    if vars_src=$(find_uefi_vars_template); then
      cp "$vars_src" "$VARS_IMG"
    else
      truncate -s 64m "$VARS_IMG"
    fi
  fi

  echo "Building cloud-init seed ISO at $SEED_ISO ..."
  rm -f "$SEED_ISO"
  if [ "$(uname -s)" = "Darwin" ]; then
    hdiutil makehybrid -o "$SEED_ISO" "$CI_DIR" -hfs -joliet -iso -default-volume-name cidata >/dev/null
  elif command -v cloud-localds >/dev/null 2>&1; then
    cloud-localds "$SEED_ISO" "$CI_DIR/user-data" "$CI_DIR/meta-data"
  elif command -v xorrisofs >/dev/null 2>&1; then
    xorrisofs -output "$SEED_ISO" -volid cidata -joliet -rock "$CI_DIR"
  elif command -v genisoimage >/dev/null 2>&1; then
    genisoimage -output "$SEED_ISO" -volid cidata -joliet -rock "$CI_DIR"
  else
    echo "No ISO builder found (need hdiutil, cloud-localds, xorrisofs, or genisoimage)." >&2
    exit 1
  fi
  echo "[OK] VM initialized. Start with: $0 up"
}

cmd_up() {
  local headless=0
  [ "${1:-}" = "--headless" ] && headless=1

  [ -f "$DISK_IMG" ] && [ -f "$SEED_ISO" ] || { echo "Run '$0 init' first." >&2; exit 1; }
  local uefi_code host_os host_arch machine_args cpu_args display_args audio_args
  uefi_code=$(find_uefi_code) || { echo "Missing UEFI aarch64 firmware." >&2; exit 1; }
  host_os="$(uname -s)"
  host_arch="$(uname -m)"

  if [ "$host_os" = "Darwin" ] && [ "$host_arch" = "arm64" ]; then
    machine_args="-machine virt,accel=hvf"
    cpu_args="-cpu host"
  elif [ "$host_os" = "Linux" ] && [ "$host_arch" = "aarch64" ] && [ -w /dev/kvm ]; then
    machine_args="-machine virt,accel=kvm"
    cpu_args="-cpu host"
  else
    machine_args="-machine virt"
    cpu_args="-cpu cortex-a53"
  fi

  if [ "$headless" -eq 1 ]; then
    display_args="-nographic -serial mon:stdio"
    audio_args=""
  else
    if [ "$host_os" = "Darwin" ]; then
      display_args="-display cocoa -serial mon:stdio"
      audio_args="-audiodev coreaudio,id=snd0 -device intel-hda -device hda-duplex,audiodev=snd0"
    else
      display_args="-display default,show-cursor=on -serial mon:stdio"
      audio_args="-audiodev alsa,id=snd0 -device intel-hda -device hda-duplex,audiodev=snd0"
    fi
  fi

  echo "Booting RG351P ARM64 VM (4 cores, 1024 MiB RAM, 480x320 virtio-gpu)..."
  echo "SSH when ready: $0 ssh  (user: ark / pass: ark)"
  # shellcheck disable=SC2086
  exec qemu-system-aarch64 \
    $machine_args \
    $cpu_args \
    -smp 4 \
    -m 1024 \
    -drive "if=pflash,format=raw,readonly=on,file=$uefi_code" \
    -drive "if=pflash,format=raw,file=$VARS_IMG" \
    -drive "if=none,id=hd0,file=$DISK_IMG,format=qcow2" \
    -device virtio-blk-pci,drive=hd0 \
    -drive "if=none,id=cd0,file=$SEED_ISO,format=raw,readonly=on" \
    -device virtio-blk-pci,drive=cd0 \
    -device virtio-gpu-pci,xres=480,yres=320 \
    -device qemu-xhci \
    -device usb-kbd \
    -netdev "user,id=net0,hostfwd=tcp:127.0.0.1:2222-:22,hostfwd=tcp:127.0.0.1:18351-:8351,hostfwd=tcp:127.0.0.1:18352-:8352" \
    -device virtio-net-pci,netdev=net0 \
    -virtfs "local,path=$REPO_ROOT,mount_tag=portable,security_model=mapped-xattr" \
    $audio_args \
    $display_args
}

cmd_ssh() {
  exec ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -p 2222 ark@127.0.0.1 "$@"
}

case "${1:-doctor}" in
  doctor) cmd_doctor ;;
  init) cmd_init ;;
  up) shift; cmd_up "${1:-}" ;;
  ssh) shift; cmd_ssh "$@" ;;
  *)
    echo "Usage: $0 {doctor|init|up [--headless]|ssh}" >&2
    exit 2
    ;;
esac
