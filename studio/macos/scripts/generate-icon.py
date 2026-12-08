#!/usr/bin/env python3
"""Generate the Portable Studio 1024x1024 PNG icon and macOS AppIcon.icns.

Pure Python rasterizer (no external dependencies such as Pillow required).
Uses sips + iconutil on macOS to emit studio/macos/Packaging/AppIcon.icns and
saves site/assets/icon-1024.png for the download website.
"""

from __future__ import annotations

import math
import shutil
import struct
import subprocess
import tempfile
import zlib
from pathlib import Path

SIZE = 1024


def hex_rgba(h: str, a: int = 255) -> tuple[int, int, int, int]:
    h = h.lstrip("#")
    return int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), a


def blend_pixel(buf: bytearray, idx: int, r: int, g: int, b: int, a: float) -> None:
    if a <= 0.0:
        return
    if a >= 1.0:
        buf[idx] = r
        buf[idx + 1] = g
        buf[idx + 2] = b
        buf[idx + 3] = 255
        return
    inv = 1.0 - a
    da = buf[idx + 3] / 255.0
    out_a = a + da * inv
    if out_a <= 1e-6:
        return
    buf[idx] = int((r * a + buf[idx] * da * inv) / out_a)
    buf[idx + 1] = int((g * a + buf[idx + 1] * da * inv) / out_a)
    buf[idx + 2] = int((b * a + buf[idx + 2] * da * inv) / out_a)
    buf[idx + 3] = int(out_a * 255)


def fill_rounded_rect(
    buf: bytearray,
    w: int,
    x0: float,
    y0: float,
    x1: float,
    y1: float,
    radius: float,
    color: tuple[int, int, int, int],
) -> None:
    r, g, b, ca = color
    alpha_scale = ca / 255.0
    ix0 = max(0, int(math.floor(x0)))
    iy0 = max(0, int(math.floor(y0)))
    ix1 = min(w - 1, int(math.ceil(x1)))
    iy1 = min(w - 1, int(math.ceil(y1)))
    cx_left = x0 + radius
    cx_right = x1 - radius
    cy_top = y0 + radius
    cy_bottom = y1 - radius

    for py in range(iy0, iy1 + 1):
        y = py + 0.5
        if y < y0 or y > y1:
            continue
        dy = 0.0
        if y < cy_top:
            dy = cy_top - y
        elif y > cy_bottom:
            dy = y - cy_bottom
        row_off = py * w * 4

        if dy == 0.0:
            # Fast horizontal span
            for px in range(ix0, ix1 + 1):
                blend_pixel(buf, row_off + px * 4, r, g, b, alpha_scale)
            continue

        # Compute valid horizontal span inside corner radius
        span = math.sqrt(max(0.0, radius * radius - dy * dy))
        lx = cx_left - span
        rx = cx_right + span
        for px in range(max(ix0, int(math.floor(lx)) - 1), min(ix1, int(math.ceil(rx)) + 1) + 1):
            x = px + 0.5
            dx = 0.0
            if x < cx_left:
                dx = cx_left - x
            elif x > cx_right:
                dx = x - cx_right
            dist = math.hypot(dx, dy) - radius
            cov = max(0.0, min(1.0, 0.5 - dist))
            if cov > 0.0:
                blend_pixel(buf, row_off + px * 4, r, g, b, cov * alpha_scale)


def fill_circle(
    buf: bytearray,
    w: int,
    cx: float,
    cy: float,
    radius: float,
    color: tuple[int, int, int, int],
) -> None:
    r, g, b, ca = color
    alpha_scale = ca / 255.0
    ix0 = max(0, int(math.floor(cx - radius - 1)))
    iy0 = max(0, int(math.floor(cy - radius - 1)))
    ix1 = min(w - 1, int(math.ceil(cx + radius + 1)))
    iy1 = min(w - 1, int(math.ceil(cy + radius + 1)))
    for py in range(iy0, iy1 + 1):
        dy = (py + 0.5) - cy
        row_off = py * w * 4
        for px in range(ix0, ix1 + 1):
            dx = (px + 0.5) - cx
            dist = math.hypot(dx, dy) - radius
            cov = max(0.0, min(1.0, 0.5 - dist))
            if cov > 0.0:
                blend_pixel(buf, row_off + px * 4, r, g, b, cov * alpha_scale)


def fill_rect(
    buf: bytearray,
    w: int,
    x0: int,
    y0: int,
    x1: int,
    y1: int,
    color: tuple[int, int, int, int],
) -> None:
    r, g, b, ca = color
    alpha_scale = ca / 255.0
    cx0 = max(0, x0)
    cy0 = max(0, y0)
    cx1 = min(w, x1)
    cy1 = min(w, y1)
    if ca == 255:
        pixel = bytes((r, g, b, 255))
        span = pixel * (cx1 - cx0)
        for py in range(cy0, cy1):
            start = (py * w + cx0) * 4
            buf[start : start + len(span)] = span
    else:
        for py in range(cy0, cy1):
            row_off = py * w * 4
            for px in range(cx0, cx1):
                blend_pixel(buf, row_off + px * 4, r, g, b, alpha_scale)


def render_icon(size: int = SIZE) -> bytes:
    buf = bytearray(size * size * 4)

    # Outer drop shadow + industrial anodized console silhouette
    fill_rounded_rect(buf, size, 92, 108, 932, 948, 200, hex_rgba("#000000", 88))
    fill_rounded_rect(buf, size, 88, 88, 936, 936, 200, hex_rgba("#12110E", 255))

    # Subtle machined brass rim & inner dark matte faceplate
    fill_rounded_rect(buf, size, 98, 98, 926, 926, 190, hex_rgba("#C6A15B", 110))
    fill_rounded_rect(buf, size, 108, 108, 916, 916, 180, hex_rgba("#1C1A16", 255))

    # Top recessed diagnostic header strip + red stamp stripe
    fill_rounded_rect(buf, size, 168, 152, 856, 566, 68, hex_rgba("#0B0E14", 255))
    fill_rounded_rect(buf, size, 174, 158, 850, 560, 62, hex_rgba("#16202C", 255))

    # Inner handheld LCD display (phosphor solder green + midnight neon hybrid)
    fill_rounded_rect(buf, size, 208, 194, 816, 526, 32, hex_rgba("#070B12", 255))
    fill_rounded_rect(buf, size, 214, 200, 810, 520, 28, hex_rgba("#0D1821", 255))

    # Red laboratory calibration badge in bezel corner & cyan power LED
    fill_rounded_rect(buf, size, 232, 166, 338, 182, 8, hex_rgba("#D0121A", 255))
    fill_circle(buf, size, 774, 174, 11, hex_rgba("#5CFFE6", 255))
    fill_circle(buf, size, 774, 174, 18, hex_rgba("#5CFFE6", 70))

    # Crisp workbench matrix grid inside LCD
    grid_color = hex_rgba("#5CFFE6", 28)
    for gx in range(254, 790, 46):
        fill_rect(buf, size, gx, 212, gx + 2, 508, grid_color)
    for gy in range(238, 505, 46):
        fill_rect(buf, size, 226, gy, 798, gy + 2, grid_color)

    # Top-left HUD bar + Solder Green status pill on display
    fill_rounded_rect(buf, size, 244, 224, 520, 260, 12, hex_rgba("#1E3A28", 255))
    fill_rounded_rect(buf, size, 252, 232, 344, 252, 8, hex_rgba("#9BBC0F", 255))
    fill_rounded_rect(buf, size, 358, 236, 496, 248, 6, hex_rgba("#5CFFE6", 200))

    # Pixel-art Workbench Spark / Console Sprite centered in screen
    px = 28  # crisp pixel unit
    ox, oy = 372, 294
    sprite = [
        ("..CCCC..", "#5CFFE6"),
        (".CCCCCC.", "#5CFFE6"),
        ("CCGGGGCC", "#9BBC0F"),
        ("CGGMMGGC", "#FF4D8D"),
        ("CCGGGGCC", "#9BBC0F"),
        (".CCCCCC.", "#5CFFE6"),
        ("..B..B..", "#C6A15B"),
        (".BB..BB.", "#C6A15B"),
    ]
    palette = {
        "C": hex_rgba("#5CFFE6", 255),
        "G": hex_rgba("#9BBC0F", 255),
        "M": hex_rgba("#FF4D8D", 255),
        "B": hex_rgba("#C6A15B", 255),
    }
    for row_idx, (pattern, _) in enumerate(sprite):
        for col_idx, ch in enumerate(pattern):
            if ch in palette:
                x0 = ox + col_idx * px
                y0 = oy + row_idx * px
                fill_rounded_rect(
                    buf,
                    size,
                    x0 + 2,
                    y0 + 2,
                    x0 + px - 2,
                    y0 + px - 2,
                    5,
                    palette[ch],
                )

    # Adaptive screen ratio brackets on right side of display (3:2 / 4:3 / 1:1 / 16:9 motif)
    fill_rounded_rect(buf, size, 646, 296, 774, 382, 12, hex_rgba("#182236", 255))
    fill_rounded_rect(buf, size, 654, 304, 766, 374, 8, hex_rgba("#5CFFE6", 190))
    fill_rounded_rect(buf, size, 662, 312, 758, 366, 6, hex_rgba("#101826", 255))
    fill_rounded_rect(buf, size, 676, 326, 744, 352, 6, hex_rgba("#FF4D8D", 230))

    # Bottom hardware control deck (D-Pad, Menu/Bridge pill, ABXY tactical buttons)
    # D-Pad housing
    fill_circle(buf, size, 306, 738, 102, hex_rgba("#12110E", 255))
    fill_rounded_rect(buf, size, 274, 650, 338, 826, 16, hex_rgba("#302C25", 255))
    fill_rounded_rect(buf, size, 218, 706, 394, 770, 16, hex_rgba("#302C25", 255))
    fill_circle(buf, size, 306, 738, 22, hex_rgba("#1A1713", 255))

    # Center tactile bridge & select/start pills
    fill_rounded_rect(buf, size, 452, 776, 572, 804, 14, hex_rgba("#1E3A28", 255))
    fill_rounded_rect(buf, size, 460, 782, 564, 798, 8, hex_rgba("#5CFFE6", 215))

    # ABXY Dual-tone buttons (Red stamp A + Brass B + Matte X/Y)
    fill_circle(buf, size, 774, 738, 40, hex_rgba("#D0121A", 255))  # A
    fill_circle(buf, size, 698, 806, 40, hex_rgba("#C6A15B", 255))  # B
    fill_circle(buf, size, 698, 670, 40, hex_rgba("#2E2A24", 255))  # X
    fill_circle(buf, size, 622, 738, 40, hex_rgba("#2E2A24", 255))  # Y
    fill_circle(buf, size, 774, 738, 22, hex_rgba("#FF4D8D", 90))

    # Subtle machined speaker grille bars at bottom right
    for i in range(3):
        sx = 768 + i * 24
        fill_rounded_rect(buf, size, sx, 846, sx + 12, 884, 6, hex_rgba("#0B0A08", 255))

    return bytes(buf)


def encode_png(rgba: bytes, width: int, height: int) -> bytes:
    def chunk(tag: bytes, payload: bytes) -> bytes:
        crc = zlib.crc32(tag + payload) & 0xFFFFFFFF
        return struct.pack(">I", len(payload)) + tag + payload + struct.pack(">I", crc)

    raw_rows = bytearray()
    stride = width * 4
    for y in range(height):
        raw_rows.append(0)  # filter type 0 (None)
        raw_rows.extend(rgba[y * stride : (y + 1) * stride])

    compressed = zlib.compress(bytes(raw_rows), level=6)
    ihdr = struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0)
    return b"".join(
        [
            b"\x89PNG\r\n\x1a\n",
            chunk(b"IHDR", ihdr),
            chunk(b"IDAT", compressed),
            chunk(b"IEND", b""),
        ]
    )


def build_icns(master_png: Path, icns_out: Path) -> None:
    icns_out.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="portable_icon_") as tmpdir:
        iconset = Path(tmpdir) / "AppIcon.iconset"
        iconset.mkdir(parents=True, exist_ok=True)
        specs = [
            ("icon_16x16.png", 16),
            ("icon_16x16@2x.png", 32),
            ("icon_32x32.png", 32),
            ("icon_32x32@2x.png", 64),
            ("icon_128x128.png", 128),
            ("icon_128x128@2x.png", 256),
            ("icon_256x256.png", 256),
            ("icon_256x256@2x.png", 512),
            ("icon_512x512.png", 512),
            ("icon_512x512@2x.png", 1024),
        ]
        for filename, px in specs:
            dest = iconset / filename
            if px == 1024:
                shutil.copy2(master_png, dest)
            else:
                subprocess.run(
                    ["sips", "-z", str(px), str(px), str(master_png), "--out", str(dest)],
                    check=True,
                    stdout=subprocess.DEVNULL,
                )
        subprocess.run(
            ["iconutil", "-c", "icns", str(iconset), "-o", str(icns_out)],
            check=True,
        )


def main() -> None:
    root = Path(__file__).resolve().parents[3]
    site_icon = root / "site" / "assets" / "icon-1024.png"
    icns_out = root / "studio" / "macos" / "Packaging" / "AppIcon.icns"

    site_icon.parent.mkdir(parents=True, exist_ok=True)
    rgba = render_icon(SIZE)
    site_icon.write_bytes(encode_png(rgba, SIZE, SIZE))
    build_icns(site_icon, icns_out)
    print(f"Generated {site_icon} ({site_icon.stat().st_size} bytes)")
    print(f"Generated {icns_out} ({icns_out.stat().st_size} bytes)")


if __name__ == "__main__":
    main()
