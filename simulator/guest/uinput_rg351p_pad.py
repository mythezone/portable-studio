#!/usr/bin/env python3
"""
Virtual RG351P Kernel Gamepad Daemon (`uinput_rg351p_pad.py`)

Creates a Linux `/dev/uinput` evdev device mimicking the RG351P internal
`OpenSimHardware OSH PB Controller` (USB 1209:3100, 16 buttons + 4 analog axes)
inside QEMU / Linux VMs, and exposes an HTTP input-injection endpoint for
automated Agent / MCP game playtesting.
"""

from __future__ import annotations

import argparse
import fcntl
import json
import os
import platform
import struct
import sys
import time
from http.server import BaseHTTPRequestHandler, HTTPServer

# Linux uinput ioctls & event constants (64-bit little-endian Linux)
UI_SET_EVBIT = 0x40045564
UI_SET_KEYBIT = 0x40045565
UI_SET_ABSBIT = 0x40045567
UI_DEV_CREATE = 0x5501
UI_DEV_DESTROY = 0x5502
UI_DEV_SETUP = 0x405C5503
UI_ABS_SETUP = 0x401C5504

EV_SYN = 0x00
EV_KEY = 0x01
EV_ABS = 0x03
SYN_REPORT = 0
BUS_USB = 0x03

BUTTON_CODES = {
    "south": 304,   # BTN_SOUTH (A)
    "east": 305,    # BTN_EAST (B)
    "north": 307,   # BTN_NORTH (X)
    "west": 308,    # BTN_WEST (Y)
    "l1": 310,      # BTN_TL
    "r1": 311,      # BTN_TR
    "l2": 312,      # BTN_TL2
    "r2": 313,      # BTN_TR2
    "select": 314,  # BTN_SELECT
    "start": 315,   # BTN_START
    "l3": 317,      # BTN_THUMBL
    "r3": 318,      # BTN_THUMBR
    "up": 544,      # BTN_DPAD_UP
    "down": 545,    # BTN_DPAD_DOWN
    "left": 546,    # BTN_DPAD_LEFT
    "right": 547,   # BTN_DPAD_RIGHT
}

AXIS_CODES = {
    "lx": 0x00,  # ABS_X
    "ly": 0x01,  # ABS_Y
    "rx": 0x03,  # ABS_RX
    "ry": 0x04,  # ABS_RY
}


def encode_uinput_setup(name: str = "OpenSimHardware OSH PB Controller", vendor: int = 0x1209, product: int = 0x3100) -> bytes:
    name_bytes = name.encode("ascii")[:79].ljust(80, b"\x00")
    return struct.pack("<HHHH80sI", BUS_USB, vendor, product, 0x0111, name_bytes, 0)


def encode_abs_setup(code: int, minimum: int = -32768, maximum: int = 32767, fuzz: int = 16, flat: int = 128) -> bytes:
    return struct.pack("<HHiiiiii", code, 0, 0, minimum, maximum, fuzz, flat, 0)


def encode_input_event(ev_type: int, code: int, value: int, now: float | None = None) -> bytes:
    t = time.time() if now is None else now
    sec = int(t)
    usec = int((t - sec) * 1_000_000)
    return struct.pack("<qqHHi", sec, usec, ev_type, code, int(value))


class VirtualRG351Pad:
    def __init__(self, dry_run: bool = False) -> None:
        self.dry_run = dry_run
        self.fd: int | None = None
        if not dry_run:
            self.fd = os.open("/dev/uinput", os.O_WRONLY | os.O_NONBLOCK)
            fcntl.ioctl(self.fd, UI_SET_EVBIT, EV_SYN)
            fcntl.ioctl(self.fd, UI_SET_EVBIT, EV_KEY)
            for code in BUTTON_CODES.values():
                fcntl.ioctl(self.fd, UI_SET_KEYBIT, code)
            fcntl.ioctl(self.fd, UI_SET_EVBIT, EV_ABS)
            for code in AXIS_CODES.values():
                fcntl.ioctl(self.fd, UI_SET_ABSBIT, code)
                fcntl.ioctl(self.fd, UI_ABS_SETUP, encode_abs_setup(code))
            fcntl.ioctl(self.fd, UI_DEV_SETUP, encode_uinput_setup())
            fcntl.ioctl(self.fd, UI_DEV_CREATE)
            time.sleep(0.1)

    def emit(self, ev_type: int, code: int, value: int) -> None:
        pkt = encode_input_event(ev_type, code, value)
        syn = encode_input_event(EV_SYN, SYN_REPORT, 0)
        if self.fd is not None:
            os.write(self.fd, pkt)
            os.write(self.fd, syn)

    def set_button(self, name: str, down: bool) -> None:
        if name not in BUTTON_CODES:
            raise KeyError(f"Unknown button '{name}'")
        self.emit(EV_KEY, BUTTON_CODES[name], 1 if down else 0)

    def set_axis(self, name: str, val: float) -> None:
        if name not in AXIS_CODES:
            raise KeyError(f"Unknown axis '{name}'")
        clamped = max(-1.0, min(1.0, float(val)))
        raw = int(round(clamped * 32767))
        self.emit(EV_ABS, AXIS_CODES[name], raw)

    def apply_events(self, events: list[dict]) -> int:
        applied = 0
        for ev in events:
            if "button" in ev:
                self.set_button(ev["button"], bool(ev.get("down", True)))
                applied += 1
                hold_ms = int(ev.get("holdMs", 0))
                if hold_ms > 0 and ev.get("down", True):
                    time.sleep(hold_ms / 1000.0)
                    self.set_button(ev["button"], False)
            elif "axis" in ev:
                self.set_axis(ev["axis"], float(ev.get("value", 0.0)))
                applied += 1
            elif "waitMs" in ev:
                time.sleep(max(0, int(ev["waitMs"])) / 1000.0)
        return applied

    def close(self) -> None:
        if self.fd is not None:
            try:
                fcntl.ioctl(self.fd, UI_DEV_DESTROY)
            finally:
                os.close(self.fd)
                self.fd = None


def serve_daemon(pad: VirtualRG351Pad, bind: str, port: int) -> None:
    class Handler(BaseHTTPRequestHandler):
        def _send(self, code: int, payload: dict) -> None:
            body = json.dumps(payload).encode("utf-8")
            self.send_response(code)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)

        def do_GET(self) -> None:  # noqa: N802
            if self.path == "/health":
                self._send(200, {"ok": True, "device": "OpenSimHardware OSH PB Controller", "buttons": sorted(BUTTON_CODES.keys()), "axes": sorted(AXIS_CODES.keys())})
            else:
                self._send(404, {"error": "not found"})

        def do_POST(self) -> None:  # noqa: N802
            if self.path != "/v1/input":
                self._send(404, {"error": "not found"})
                return
            length = int(self.headers.get("Content-Length", "0"))
            raw = self.rfile.read(length)
            try:
                data = json.loads(raw.decode("utf-8"))
                applied = pad.apply_events(data.get("events", []))
                self._send(200, {"ok": True, "applied": applied})
            except Exception as exc:
                self._send(400, {"ok": False, "error": str(exc)})

        def log_message(self, format: str, *args: object) -> None:
            return

    server = HTTPServer((bind, port), Handler)
    print(f"Virtual RG351P uinput gamepad listening on http://{bind}:{port}")
    try:
        server.serve_forever()
    finally:
        pad.close()


def main() -> int:
    parser = argparse.ArgumentParser(description="RG351P Virtual /dev/uinput Gamepad")
    parser.add_argument("--dry-run", action="store_true", help="Validate binary ioctl structs & event logic without opening /dev/uinput")
    parser.add_argument("--check", action="store_true", help="Verify /dev/uinput presence on Linux")
    parser.add_argument("--sequence", type=str, help="Comma-separated sequence e.g. south:120,wait:80,right:100")
    parser.add_argument("--daemon", action="store_true", help="Run HTTP input injection endpoint")
    parser.add_argument("--bind", default="127.0.0.1")
    parser.add_argument("--port", type=int, default=8352)
    args = parser.parse_args()

    if args.dry_run:
        setup_pkt = encode_uinput_setup()
        abs_pkt = encode_abs_setup(AXIS_CODES["lx"])
        ev_pkt = encode_input_event(EV_KEY, BUTTON_CODES["south"], 1, now=1700000000.5)
        assert len(setup_pkt) == 92, f"Expected 92-byte uinput_setup, got {len(setup_pkt)}"
        assert len(abs_pkt) == 28, f"Expected 28-byte uinput_abs_setup, got {len(abs_pkt)}"
        assert len(ev_pkt) == 24, f"Expected 24-byte input_event, got {len(ev_pkt)}"
        pad = VirtualRG351Pad(dry_run=True)
        applied = pad.apply_events([
            {"button": "south", "down": True, "holdMs": 10},
            {"axis": "lx", "value": 0.75},
            {"axis": "lx", "value": 0.0},
        ])
        assert applied == 3
        print(f"UINPUT_DRYRUN_OK host={platform.system()} setup={len(setup_pkt)}B abs={len(abs_pkt)}B event={len(ev_pkt)}B buttons={len(BUTTON_CODES)}")
        return 0

    if args.check:
        exists = os.path.exists("/dev/uinput")
        writable = os.access("/dev/uinput", os.W_OK)
        print(json.dumps({"platform": platform.system(), "uinputExists": exists, "writable": writable}))
        return 0 if (exists and writable) else 1

    pad = VirtualRG351Pad(dry_run=False)
    try:
        if args.sequence:
            evs = []
            for item in args.sequence.split(","):
                item = item.strip()
                if not item:
                    continue
                if ":" in item:
                    k, v = item.split(":", 1)
                    ms = int(v)
                else:
                    k, ms = item, 80
                if k == "wait":
                    evs.append({"waitMs": ms})
                else:
                    evs.append({"button": k, "down": True, "holdMs": ms})
            applied = pad.apply_events(evs)
            print(f"Injected {applied} gamepad action(s).")
            return 0
        if args.daemon:
            serve_daemon(pad, args.bind, args.port)
            return 0
    finally:
        if not args.daemon:
            pad.close()

    parser.print_help()
    return 1


if __name__ == "__main__":
    sys.exit(main())
