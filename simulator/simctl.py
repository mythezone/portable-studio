#!/usr/bin/env python3
"""
Portable RG351P Hardware Twin Simulator Controller (`simctl.py`)

Creates and mutates a virtualized RK3326 / RG351P sysfs/procfs hardware root,
drives `rg-system/rg351p/hw-probe.sh` & `apps/hw-inspector` (LOVE 11.5), and runs
automated fault-injection regression scenarios (low battery, thermal throttling,
1GB RAM OOM pressure, Wi-Fi dongle vs USB-C Ethernet vs offline).
"""

from __future__ import annotations

import argparse
import json
import os
import pathlib
import shutil
import subprocess
import sys

REPO_ROOT = pathlib.Path(__file__).resolve().parents[1]
HW_PROBE_SH = REPO_ROOT / "rg-system" / "rg351p" / "hw-probe.sh"
DEFAULT_SIM_ROOT = pathlib.Path("/tmp/portable-rg351p-sim")
DEFAULT_REPORT_PATH = pathlib.Path("/tmp/portable-sim-hw-report.json")

NET_PRESETS = {
    "wifi": (
        "05e3:0608 Genesys Logic GL850G USB 2.0 Hub; 0bda:8179 Realtek RTL8188EUS 802.11n",
        "wlan0=192.168.1.151/24",
    ),
    "usb-eth": (
        "05e3:0608 Genesys Logic GL850G USB 2.0 Hub; 0bda:8153 Realtek RTL8153 USB Ethernet",
        "eth0=10.16.100.201/24",
    ),
    "offline": (
        "05e3:0608 Genesys Logic GL850G USB 2.0 Hub",
        "",
    ),
}


def write_text(path: pathlib.Path, content: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(content, encoding="utf-8")


def write_bytes(path: pathlib.Path, content: bytes) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(content)


def init_sysroot(root: pathlib.Path) -> None:
    if root.exists():
        shutil.rmtree(root)

    write_bytes(root / "proc/device-tree/model", b"Anbernic RG351P (RK3326 Sim)\x00")
    cpuinfo = "\n".join(
        f"processor\t: {i}\nBogoMIPS\t: 48.00\nFeatures\t: fp asimd evtstrm aes pmull sha1 sha2 crc32 cpuid\nCPU architecture: 8\n"
        for i in range(4)
    )
    write_text(root / "proc/cpuinfo", cpuinfo)
    write_text(
        root / "proc/meminfo",
        "MemTotal:        1015808 kB\nMemFree:          612000 kB\nMemAvailable:     841728 kB\n",
    )
    write_text(root / "proc/asound/cards", " 0 [rk817          ]: rk817 - rk817-codec\n                      rk817-codec\n")
    write_text(
        root / "proc/bus/input/devices",
        'I: Bus=0003 Vendor=1209 Product=3100 Version=0111\n'
        'N: Name="OpenSimHardware OSH PB Controller"\n\n'
        'I: Bus=0019 Vendor=0001 Product=0001 Version=0100\n'
        'N: Name="pwm-vibrator"\n',
    )

    write_text(root / "sys/class/drm/card0-DSI-1/modes", "480x320\n")
    write_text(root / "sys/class/backlight/backlight/max_brightness", "255\n")
    write_text(root / "sys/class/backlight/backlight/brightness", "204\n")
    write_text(root / "sys/class/thermal/thermal_zone0/temp", "44000\n")

    bat = root / "sys/class/power_supply/rk817-battery"
    write_text(bat / "type", "Battery\n")
    write_text(bat / "capacity", "82\n")
    write_text(bat / "status", "Discharging\n")
    write_text(bat / "voltage_now", "3980000\n")

    write_text(root / "sys/class/leds/pwm-vibrator/brightness", "0\n")

    write_text(root / "etc/portable-sim/os.txt", "Linux\n")
    write_text(root / "etc/portable-sim/arch.txt", "aarch64\n")
    write_text(root / "etc/portable-sim/kernel.txt", "6.6.32-rk3326-sim\n")
    usb_txt, net_txt = NET_PRESETS["wifi"]
    write_text(root / "etc/portable-sim/usb-devices.txt", usb_txt + "\n")
    write_text(root / "etc/portable-sim/net-ifaces.txt", net_txt + "\n")


def mutate_sysroot(root: pathlib.Path, args: argparse.Namespace) -> None:
    if not (root / "proc/meminfo").is_file():
        init_sysroot(root)

    bat = root / "sys/class/power_supply/rk817-battery"
    if args.battery is not None:
        val = max(0, min(100, args.battery))
        write_text(bat / "capacity", f"{val}\n")
    if args.status is not None:
        write_text(bat / "status", f"{args.status}\n")
    if args.voltage_mv is not None:
        write_text(bat / "voltage_now", f"{args.voltage_mv * 1000}\n")
    if args.temp_c is not None:
        write_text(root / "sys/class/thermal/thermal_zone0/temp", f"{args.temp_c * 1000}\n")
    if args.backlight is not None:
        pct = max(0, min(100, args.backlight))
        raw = int(round(pct * 255 / 100))
        write_text(root / "sys/class/backlight/backlight/brightness", f"{raw}\n")
    if args.mem_avail_mib is not None:
        avail_kb = max(16, min(992, args.mem_avail_mib)) * 1024
        write_text(
            root / "proc/meminfo",
            f"MemTotal:        1015808 kB\nMemFree:          {avail_kb // 2} kB\nMemAvailable:     {avail_kb} kB\n",
        )
    if args.net is not None:
        usb_txt, net_txt = NET_PRESETS[args.net]
        write_text(root / "etc/portable-sim/usb-devices.txt", usb_txt + "\n")
        write_text(root / "etc/portable-sim/net-ifaces.txt", net_txt + "\n")


def sim_env(root: pathlib.Path, report_path: pathlib.Path, scale: int = 1, selftest: bool = False) -> dict[str, str]:
    env = os.environ.copy()
    env["PORTABLE_SYSFS_ROOT"] = str(root)
    env["PORTABLE_FORCE_LINUX_PROBE"] = "1"
    env["PORTABLE_HW_REPORT"] = str(report_path)
    env["PORTABLE_WINDOW_SCALE"] = str(scale)
    if selftest:
        env["PORTABLE_SELFTEST"] = "1"
    return env


def run_probe(root: pathlib.Path, report_path: pathlib.Path) -> dict:
    if not (root / "proc/meminfo").is_file():
        init_sysroot(root)
    env = sim_env(root, report_path)
    subprocess.run(["sh", str(HW_PROBE_SH), str(report_path)], env=env, check=True)
    return json.loads(report_path.read_text(encoding="utf-8"))


def run_love(target: str, root: pathlib.Path, report_path: pathlib.Path, scale: int, selftest: bool) -> subprocess.CompletedProcess[str]:
    love_bin = shutil.which("love")
    if not love_bin:
        raise RuntimeError("`love` binary not found in PATH. Install LÖVE 11.5 (`brew install --cask love` or `apt install love`).")
    target_path = (REPO_ROOT / target).resolve() if not os.path.isabs(target) else pathlib.Path(target)
    if not target_path.exists():
        raise FileNotFoundError(f"Target directory not found: {target_path}")
    run_probe(root, report_path)
    env = sim_env(root, report_path, scale=scale, selftest=selftest)
    return subprocess.run(
        [love_bin, str(target_path)],
        env=env,
        capture_output=selftest,
        text=True,
        check=True,
    )


def run_test_matrix(root: pathlib.Path, probe_only: bool) -> int:
    scenarios = [
        {
            "name": "nominal_wifi",
            "args": {"battery": 85, "status": "Discharging", "voltage_mv": 4010, "temp_c": 43, "backlight": 80, "mem_avail_mib": 820, "net": "wifi"},
            "expect": {
                "os": "Linux",
                "arch": "aarch64",
                "model": "Anbernic RG351P (RK3326 Sim)",
                "cpuCores": 4,
                "memTotalMiB": 992,
                "memAvailMiB": 820,
                "displayModes": "480x320",
                "batteryPct": 85,
                "cpuTempC": 43,
                "netIfaces": "wlan0=192.168.1.151/24",
            },
        },
        {
            "name": "low_battery_offline",
            "args": {"battery": 5, "status": "Discharging", "voltage_mv": 3390, "temp_c": 38, "backlight": 20, "mem_avail_mib": 790, "net": "offline"},
            "expect": {
                "batteryPct": 5,
                "batteryVoltMv": 3390,
                "backlightPct": 20,
                "netIfaces": "",
            },
        },
        {
            "name": "thermal_oom_pressure",
            "args": {"battery": 42, "status": "Charging", "voltage_mv": 4120, "temp_c": 79, "backlight": 100, "mem_avail_mib": 64, "net": "wifi"},
            "expect": {
                "batteryStatus": "Charging",
                "cpuTempC": 79,
                "memAvailMiB": 64,
                "backlightPct": 100,
            },
        },
        {
            "name": "macmini_usb_ethernet",
            "args": {"battery": 95, "status": "Full", "voltage_mv": 4190, "temp_c": 41, "backlight": 75, "mem_avail_mib": 840, "net": "usb-eth"},
            "expect": {
                "batteryStatus": "Full",
                "netIfaces": "eth0=10.16.100.201/24",
            },
        },
    ]

    report_path = DEFAULT_REPORT_PATH
    for sc in scenarios:
        init_sysroot(root)
        ns = argparse.Namespace(**sc["args"])
        mutate_sysroot(root, ns)
        report = run_probe(root, report_path)
        for k, expected in sc["expect"].items():
            actual = report.get(k)
            if actual != expected:
                raise AssertionError(f"[{sc['name']}] mismatch for '{k}': expected {expected!r}, got {actual!r}")
        if "OpenSimHardware OSH PB Controller" not in report.get("inputDevices", ""):
            raise AssertionError(f"[{sc['name']}] missing virtual OpenSimHardware controller")
        if "rk817" not in report.get("audio", ""):
            raise AssertionError(f"[{sc['name']}] missing rk817 audio codec")

        love_note = "probe-only"
        if not probe_only:
            res = run_love("apps/hw-inspector", root, report_path, scale=1, selftest=True)
            if "HW_INSPECTOR_SELFTEST_OK" not in res.stdout:
                raise AssertionError(f"[{sc['name']}] Love2D selftest failed output: {res.stdout!r}")
            love_note = res.stdout.strip()

        print(f"PASS [{sc['name']}] -> {love_note}")
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description="RG351P Hardware Twin Simulator Controller")
    sub = parser.add_subparsers(dest="cmd", required=True)

    p_init = sub.add_parser("init", help="Initialize virtual RG351P sysfs/procfs twin")
    p_init.add_argument("--root", type=pathlib.Path, default=DEFAULT_SIM_ROOT)

    p_set = sub.add_parser("set", help="Inject hardware state changes into virtual twin")
    p_set.add_argument("--root", type=pathlib.Path, default=DEFAULT_SIM_ROOT)
    p_set.add_argument("--battery", type=int)
    p_set.add_argument("--status", choices=["Charging", "Discharging", "Full"])
    p_set.add_argument("--voltage-mv", type=int)
    p_set.add_argument("--temp-c", type=int)
    p_set.add_argument("--backlight", type=int)
    p_set.add_argument("--mem-avail-mib", type=int)
    p_set.add_argument("--net", choices=sorted(NET_PRESETS.keys()))

    p_probe = sub.add_parser("probe", help="Run hw-probe.sh against virtual twin and print JSON")
    p_probe.add_argument("--root", type=pathlib.Path, default=DEFAULT_SIM_ROOT)
    p_probe.add_argument("--report", type=pathlib.Path, default=DEFAULT_REPORT_PATH)

    p_run = sub.add_parser("run", help="Launch Love2D app/game against virtual RG351P hardware twin")
    p_run.add_argument("target", nargs="?", default="apps/hw-inspector")
    p_run.add_argument("--root", type=pathlib.Path, default=DEFAULT_SIM_ROOT)
    p_run.add_argument("--report", type=pathlib.Path, default=DEFAULT_REPORT_PATH)
    p_run.add_argument("--scale", type=int, choices=[1, 2, 3], default=2)
    p_run.add_argument("--selftest", action="store_true")

    p_mat = sub.add_parser("test-matrix", help="Run 4-scenario hardware fault-injection regression suite")
    p_mat.add_argument("--root", type=pathlib.Path, default=DEFAULT_SIM_ROOT)
    p_mat.add_argument("--probe-only", action="store_true")

    args = parser.parse_args()
    if args.cmd == "init":
        init_sysroot(args.root)
        print(f"Initialized RG351P hardware twin at {args.root}")
        return 0
    if args.cmd == "set":
        mutate_sysroot(args.root, args)
        report = run_probe(args.root, DEFAULT_REPORT_PATH)
        print(json.dumps(report, indent=2))
        return 0
    if args.cmd == "probe":
        report = run_probe(args.root, args.report)
        print(json.dumps(report, indent=2))
        return 0
    if args.cmd == "run":
        res = run_love(args.target, args.root, args.report, args.scale, args.selftest)
        if res.stdout:
            print(res.stdout, end="")
        return res.returncode
    if args.cmd == "test-matrix":
        return run_test_matrix(args.root, args.probe_only)
    return 1


if __name__ == "__main__":
    sys.exit(main())
