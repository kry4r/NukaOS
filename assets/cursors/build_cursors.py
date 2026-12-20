#!/usr/bin/env python3
"""NukaOS v3.0 Dual-Polarity Cursor Theme Builder (Overwatch Prototype -> Obsidian & Alabaster).

Synthesizes two complete X11/Wayland Xcursor + Hyprcursor themes from the Overwatch-inspired
geometric master silhouettes stored in `assets/cursors/masters/`:

  1. `Nuka-Alabaster` (White body + Obsidian rim + Brushed Champagne Gold accents) — for Dark mode
  2. `Nuka-Obsidian`  (Matte Obsidian body + Ivory rim + Brushed Champagne Gold accents) — for Light mode

Features:
  - Pure-Python Xcursor v1.0 binary encoder (zero `xcursorgen` dependency; works on Windows & Linux)
  - Multi-size mipmaps (24, 32, 48, 64 px) with exact scaled hotspots & animated frame delays
  - Full Hyprcursor (`manifest.hl` + `hyprcursors/<shape>/meta.hl`) native Wayland output
  - Deterministic visual showcase contact sheet (`docs/design/v3-evolution/renders/cursor-showcase.png`)
"""

from __future__ import annotations

import argparse
import math
import os
from pathlib import Path
import shutil
import struct
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT_DIR = Path(__file__).resolve().parent
REPO_ROOT = ROOT_DIR.parent.parent
MASTERS_DIR = ROOT_DIR / "masters"
DERIVED_DIR = ROOT_DIR / "derived"
SHOWCASE_PATH = REPO_ROOT / "docs" / "design" / "v3-evolution" / "renders" / "cursor-showcase.png"

SIZES = (24, 32, 48, 64)

# Canonical shape specs: (xcursor_name, master_rel_or_dir, hotspot_64, delay_ms, aliases)
CURSOR_SPECS: list[tuple[str, str, tuple[int, int], int, tuple[str, ...]]] = [
    (
        "default",
        "pointer.png",
        (2, 2),
        0,
        ("left_ptr", "arrow", "top_left_arrow", "dnd-none", "dnd-move"),
    ),
    (
        "pointer",
        "link.png",
        (16, 2),
        0,
        ("hand2", "hand1", "hand", "pointing_hand", "openhand", "grab", "grabbing", "closedhand", "e29285e634086352946a0e7090d73106"),
    ),
    (
        "text",
        "text.png",
        (14, 20),
        0,
        ("xterm", "ibeam", "vertical-text"),
    ),
    (
        "crosshair",
        "cross.png",
        (22, 22),
        0,
        ("cross", "tcross", "plus", "cell"),
    ),
    (
        "move",
        "move.png",
        (28, 28),
        0,
        ("fleur", "all-scroll", "size_all"),
    ),
    (
        "ew-resize",
        "horz.png",
        (28, 28),
        0,
        ("sb_h_double_arrow", "size_hor", "col-resize", "split_h", "h_double_arrow", "e-resize", "w-resize", "left_side", "right_side"),
    ),
    (
        "ns-resize",
        "vert.png",
        (28, 30),
        0,
        ("sb_v_double_arrow", "size_ver", "row-resize", "split_v", "v_double_arrow", "n-resize", "s-resize", "top_side", "bottom_side"),
    ),
    (
        "nwse-resize",
        "dgn1.png",
        (28, 28),
        0,
        ("size_fdiag", "fd_double_arrow", "nw-resize", "se-resize", "top_left_corner", "bottom_right_corner", "bd_double_arrow"),
    ),
    (
        "nesw-resize",
        "dgn2.png",
        (28, 28),
        0,
        ("size_bdiag", "ne-resize", "sw-resize", "top_right_corner", "bottom_left_corner"),
    ),
    (
        "not-allowed",
        "unavailiable.png",
        (20, 20),
        0,
        ("no-drop", "crossed_circle", "forbidden", "circle", "03b6e0fcb3499374a867c041f52298f0"),
    ),
    (
        "help",
        "help.png",
        (2, 2),
        0,
        ("question_arrow", "whats_this", "left_ptr_help", "d9ce0ab605698f320427677b458ad60b"),
    ),
    (
        "pencil",
        "handwriting.png",
        (2, 2),
        0,
        ("draft", "color-picker"),
    ),
    (
        "right_ptr",
        "alternate.png",
        (18, 2),
        0,
        ("up-arrow", "center_ptr", "draft_large"),
    ),
    (
        "alias",
        "pin.png",
        (16, 2),
        0,
        ("link", "dnd-link", "3085a0e285430894940527032f8b26df"),
    ),
    (
        "copy",
        "person.png",
        (16, 2),
        0,
        ("dnd-copy", "context-menu", "1081e37283d90000800003c07f3ef6bf"),
    ),
    (
        "wait",
        "Busy",
        (30, 30),
        55,
        ("watch", "clock"),
    ),
    (
        "progress",
        "Work",
        (2, 2),
        75,
        ("left_ptr_watch", "half-busy", "08e8e1c95fe2fc01f976f1e063a24ccd", "3ecb610c1bf2410f44200f48c40d3599"),
    ),
]


def _add_crisp_halo(rgba: np.ndarray, rim_rgb: tuple[int, int, int], halo_strength: float = 0.88) -> np.ndarray:
    """Add a subtle 1px high-contrast outer outline around silhouette for universal legibility."""
    alpha_img = Image.fromarray(rgba[..., 3], mode="L")
    # 3x3 max filter creates a crisp 1px outer silhouette expansion
    dilated = alpha_img.filter(ImageFilter.MaxFilter(3))
    dilated_soft = dilated.filter(ImageFilter.GaussianBlur(radius=0.45))
    halo_a = np.asarray(dilated_soft, dtype=np.float32) / 255.0 * halo_strength

    fg_a = rgba[..., 3].astype(np.float32) / 255.0
    fg_rgb = rgba[..., :3].astype(np.float32)

    out_a = fg_a + halo_a * (1.0 - fg_a)
    safe_a = np.where(out_a > 1e-5, out_a, 1.0)
    rim = np.array(rim_rgb, dtype=np.float32)[None, None, :]
    out_rgb = (fg_rgb * fg_a[..., None] + rim * (halo_a * (1.0 - fg_a))[..., None]) / safe_a[..., None]

    res = np.zeros_like(rgba)
    res[..., :3] = np.clip(np.round(out_rgb), 0, 255).astype(np.uint8)
    res[..., 3] = np.clip(np.round(out_a * 255.0), 0, 255).astype(np.uint8)
    return res


def _recolor_cursor(
    img: Image.Image,
    variant: str,
    shape_name: str,
    frame_idx: int = 0,
    frame_count: int = 1,
) -> Image.Image:
    """Semantically transform an Overwatch master RGBA into Nuka-Alabaster (white) or Nuka-Obsidian (black)."""
    arr = np.asarray(img.convert("RGBA"), dtype=np.float32)
    r, g, b, a = arr[..., 0], arr[..., 1], arr[..., 2], arr[..., 3]
    cmax = np.maximum(np.maximum(r, g), b)
    cmin = np.minimum(np.minimum(r, g), b)
    sat = np.where(cmax > 1.0, (cmax - cmin) / np.maximum(cmax, 1.0), 0.0)
    lum = (0.299 * r + 0.587 * g + 0.114 * b) / 255.0

    is_white = variant == "alabaster"
    out = np.zeros_like(arr)
    out[..., 3] = a

    if shape_name == "not-allowed":
        # Refined NukaOS crimson emblem with crisp polarity-inverted rim
        crimson = np.array([218.0, 82.0, 82.0] if is_white else [188.0, 56.0, 56.0], dtype=np.float32)
        shade = np.clip(0.76 + 0.34 * lum, 0.72, 1.08)
        out[..., :3] = np.clip(crimson[None, None, :] * shade[..., None], 0, 255)
        u8 = np.clip(np.round(out), 0, 255).astype(np.uint8)
        rim = (18, 18, 24) if is_white else (246, 246, 250)
        return Image.fromarray(_add_crisp_halo(u8, rim, 0.92), mode="RGBA")

    # Classify semantic channels smoothly:
    # - Accent mask: saturated pixels (amber/gold/colored tail, center gems, honeycomb, question mark)
    accent_w = np.clip((sat - 0.16) / 0.24, 0.0, 1.0)

    # Target champagne gold (breathes gently in `progress` / Work animation instead of neon rainbow)
    if shape_name == "progress" and frame_count > 1:
        phase = 0.5 + 0.5 * math.sin(2.0 * math.pi * frame_idx / float(frame_count))
        gold_low = np.array([152.0, 118.0, 26.0] if is_white else [136.0, 102.0, 20.0])
        gold_hi = np.array([248.0, 224.0, 138.0] if is_white else [232.0, 198.0, 88.0])
        gold_rgb = gold_low * (1.0 - phase) + gold_hi * phase
    elif shape_name == "wait":
        gold_rgb = np.array([224.0, 188.0, 74.0] if is_white else [204.0, 162.0, 44.0])
    else:
        gold_rgb = np.array([222.0, 184.0, 68.0] if is_white else [206.0, 164.0, 44.0])

    # Subtle metallic luminance modulation on gold accent
    gold_mod = np.clip(0.84 + 0.26 * lum, 0.75, 1.12)
    accent_color = np.clip(gold_rgb[None, None, :] * gold_mod[..., None], 0, 255)

    # Achromatic body + inner edge bevel remapping:
    # Original master has body ~0.92..1.0 and inner border ~0.38..0.72
    body_t = np.clip((lum - 0.42) / 0.48, 0.0, 1.0)
    if is_white:
        # Nuka-Alabaster: luminous matte alabaster white body + dark obsidian bevel outline
        edge_col = np.array([24.0, 24.0, 32.0], dtype=np.float32)
        body_col = np.array([246.0, 246.0, 249.0], dtype=np.float32)
    else:
        # Nuka-Obsidian: deep matte obsidian black body + crisp alabaster ivory outline
        edge_col = np.array([242.0, 242.0, 247.0], dtype=np.float32)
        body_col = np.array([20.0, 20.0, 28.0], dtype=np.float32)

    achrom_color = edge_col[None, None, :] * (1.0 - body_t[..., None]) + body_col[None, None, :] * body_t[..., None]
    blended = achrom_color * (1.0 - accent_w[..., None]) + accent_color * accent_w[..., None]
    out[..., :3] = np.clip(blended, 0, 255)

    u8 = np.clip(np.round(out), 0, 255).astype(np.uint8)
    rim = (16, 16, 22) if is_white else (246, 246, 250)
    # Slightly lighter halo on busy honeycomb so hex gaps stay ultra-crisp
    strength = 0.72 if shape_name == "wait" else 0.90
    return Image.fromarray(_add_crisp_halo(u8, rim, strength), mode="RGBA")


def _encode_xcursor(frames_by_size: list[tuple[int, int, int, int, Image.Image]]) -> bytes:
    """Encode multi-size / animated Xcursor binary (`Xcur` v1.0, chunk type 0xfffd0002).

    Each tuple is (nominal_size, xhot, yhot, delay_ms, rgba_image).
    Pixels are premultiplied BGRA little-endian uint32 per Xcursor spec.
    """
    magic = b"Xcur"
    header_size = 16
    version = 0x00010000
    ntoc = len(frames_by_size)

    chunks: list[tuple[int, int, bytes]] = []
    for nominal, xhot, yhot, delay_ms, im in frames_by_size:
        rgba = np.asarray(im.convert("RGBA"), dtype=np.uint32)
        h, w = rgba.shape[0], rgba.shape[1]
        a = rgba[..., 3]
        r = (rgba[..., 0] * a + 127) // 255
        g = (rgba[..., 1] * a + 127) // 255
        b = (rgba[..., 2] * a + 127) // 255
        packed = (a << 24) | (r << 16) | (g << 8) | b
        pixel_bytes = packed.astype("<u4").tobytes()
        # Image chunk header: size=36, type=0xfffd0002, subtype=nominal, version=1,
        # width, height, xhot, yhot, delay
        chunk_hdr = struct.pack(
            "<9I",
            36,
            0xFFFD0002,
            nominal,
            1,
            w,
            h,
            max(0, min(w - 1, xhot)),
            max(0, min(h - 1, yhot)),
            delay_ms,
        )
        chunks.append((0xFFFD0002, nominal, chunk_hdr + pixel_bytes))

    pos = header_size + ntoc * 12
    toc_parts = []
    body_parts = []
    for ctype, subtype, payload in chunks:
        toc_parts.append(struct.pack("<3I", ctype, subtype, pos))
        body_parts.append(payload)
        pos += len(payload)

    return struct.pack("<4s3I", magic, header_size, version, ntoc) + b"".join(toc_parts) + b"".join(body_parts)


def _load_master_frames(rel_path: str) -> list[Image.Image]:
    p = MASTERS_DIR / rel_path
    if p.is_dir():
        files = sorted(p.glob("*.png"), key=lambda x: int(x.stem) if x.stem.isdigit() else 0)
        return [Image.open(f).convert("RGBA") for f in files]
    return [Image.open(p).convert("RGBA")]


def _build_theme(theme_name: str, variant: str, comment: str) -> dict[str, Image.Image]:
    theme_dir = DERIVED_DIR / theme_name
    cursors_dir = theme_dir / "cursors"
    hypr_dir = theme_dir / "hyprcursors"
    if theme_dir.exists():
        shutil.rmtree(theme_dir)
    cursors_dir.mkdir(parents=True, exist_ok=True)
    hypr_dir.mkdir(parents=True, exist_ok=True)

    # X11 / GTK / Qt / Wayland Xcursor index.theme
    (theme_dir / "index.theme").write_text(
        f"[Icon Theme]\nName={theme_name}\nComment={comment}\nInherits=hicolor\n",
        encoding="utf-8",
        newline="\n",
    )

    # Native Hyprcursor manifest.hl
    (theme_dir / "manifest.hl").write_text(
        f"name = {theme_name}\n"
        f"description = {comment}\n"
        f"version = 3.0.0\n"
        f"cursors_directory = hyprcursors\n",
        encoding="utf-8",
        newline="\n",
    )

    preview_64: dict[str, Image.Image] = {}

    for shape_name, master_rel, (hx64, hy64), delay_ms, aliases in CURSOR_SPECS:
        masters = _load_master_frames(master_rel)
        recolored_64 = [
            _recolor_cursor(m, variant, shape_name, idx, len(masters))
            for idx, m in enumerate(masters)
        ]
        # Representative frame for showcase sheet
        rep_idx = len(recolored_64) // 2 if shape_name == "wait" else 0
        preview_64[shape_name] = recolored_64[rep_idx]

        # Build Xcursor multi-size frames
        xcur_frames: list[tuple[int, int, int, int, Image.Image]] = []
        for sz in SIZES:
            scale = sz / 64.0
            hx = int(round(hx64 * scale))
            hy = int(round(hy64 * scale))
            for im64 in recolored_64:
                im_sz = im64 if sz == 64 else im64.resize((sz, sz), Image.Resampling.LANCZOS)
                xcur_frames.append((sz, hx, hy, delay_ms if len(recolored_64) > 1 else 0, im_sz))

        xcur_bytes = _encode_xcursor(xcur_frames)
        primary_path = cursors_dir / shape_name
        primary_path.write_bytes(xcur_bytes)

        # Write alias links (relative symlink on POSIX; compact file copy on Windows, PKGBUILD converts to symlinks)
        for alias in aliases:
            alias_path = cursors_dir / alias
            if alias_path.exists() or alias_path.is_symlink():
                alias_path.unlink()
            if os.name == "posix":
                os.symlink(shape_name, alias_path)
            else:
                alias_path.write_bytes(xcur_bytes)

        # Build Hyprcursor directory (`hyprcursors/<shape>/meta.hl` + 64px PNG frames)
        hc_shape_dir = hypr_dir / shape_name
        hc_shape_dir.mkdir(parents=True, exist_ok=True)
        meta_lines = [
            "resize_algorithm = bilinear",
            f"hotspot_x = {hx64 / 64.0:.4f}",
            f"hotspot_y = {hy64 / 64.0:.4f}",
            "",
        ]
        for idx, im64 in enumerate(recolored_64):
            fname = f"{shape_name}_{idx:02d}.png"
            im64.save(hc_shape_dir / fname, format="PNG", optimize=True)
            if len(recolored_64) > 1:
                meta_lines.append(f"define_size = 64, {fname}, {delay_ms}")
            else:
                meta_lines.append(f"define_size = 64, {fname}")
        for alias in aliases:
            meta_lines.append(f"define_override = {alias}")
        (hc_shape_dir / "meta.hl").write_text("\n".join(meta_lines) + "\n", encoding="utf-8", newline="\n")

    return preview_64


def _render_showcase(white_map: dict[str, Image.Image], black_map: dict[str, Image.Image]) -> None:
    """Render a crisp dual-polarity cursor showcase comparing White-on-Obsidian vs Black-on-Alabaster."""
    shapes = list(white_map.keys())
    cols = 6
    rows = math.ceil(len(shapes) / cols)
    cell_w, cell_h = 112, 98
    pad = 24
    header_h = 44
    half_w = pad * 2 + cols * cell_w
    total_w = half_w * 2
    total_h = header_h + pad + rows * cell_h + pad

    canvas = Image.new("RGBA", (total_w, total_h), (12, 12, 17, 255))
    draw = ImageDraw.Draw(canvas)

    # Left half: Obsidian Dark backdrop with Nuka-Alabaster (White) cursors
    draw.rectangle([0, 0, half_w, total_h], fill=(13, 13, 19, 255))
    # Right half: Alabaster Light backdrop with Nuka-Obsidian (Black) cursors
    draw.rectangle([half_w, 0, total_w, total_h], fill=(244, 243, 239, 255))
    # Crisp 1px champagne gold center divider
    draw.line([(half_w, 0), (half_w, total_h)], fill=(212, 175, 55, 255), width=2)

    draw.text((pad, 14), "Nuka-Alabaster (White Set · Dark Mode)", fill=(242, 242, 246, 255))
    draw.text((half_w + pad, 14), "Nuka-Obsidian (Black Set · Light Mode)", fill=(20, 20, 26, 255))

    for panel_idx, (cursor_map, x_off, tile_bg, tile_border, txt_col) in enumerate(
        [
            (white_map, 0, (22, 22, 30, 255), (42, 42, 54, 255), (168, 168, 182, 255)),
            (black_map, half_w, (254, 254, 252, 255), (218, 216, 210, 255), (72, 72, 84, 255)),
        ]
    ):
        for idx, shape in enumerate(shapes):
            col = idx % cols
            row = idx // cols
            tx = x_off + pad + col * cell_w
            ty = header_h + row * cell_h
            draw.rounded_rectangle(
                [tx + 4, ty + 4, tx + cell_w - 6, ty + cell_h - 6],
                radius=8,
                fill=tile_bg,
                outline=tile_border,
                width=1,
            )
            im = cursor_map[shape]
            # Draw at crisp 48x48 centered inside tile
            im48 = im.resize((48, 48), Image.Resampling.LANCZOS)
            ix = tx + (cell_w - 48) // 2
            iy = ty + 14
            canvas.alpha_composite(im48, (ix, iy))
            draw.text((tx + 12, ty + cell_h - 24), shape[:13], fill=txt_col)

    SHOWCASE_PATH.parent.mkdir(parents=True, exist_ok=True)
    canvas.convert("RGB").save(SHOWCASE_PATH, format="PNG", optimize=True)
    print(f"[OK] Showcase saved -> {SHOWCASE_PATH}")


def main() -> int:
    parser = argparse.ArgumentParser(description="Build Nuka-Alabaster & Nuka-Obsidian cursor themes")
    parser.add_argument("--check", action="store_true", help="Verify derived cursor themes exist")
    args = parser.parse_args()

    if args.check:
        ok = all(
            (DERIVED_DIR / name / "cursors" / "default").is_file()
            and (DERIVED_DIR / name / "manifest.hl").is_file()
            for name in ("Nuka-Alabaster", "Nuka-Obsidian")
        )
        if not ok:
            print("Derived cursor themes missing; regenerating...", file=sys.stderr)
        else:
            print("[OK] Nuka-Alabaster & Nuka-Obsidian cursor themes verified.")
            return 0

    white_preview = _build_theme(
        "Nuka-Alabaster",
        "alabaster",
        "NukaOS White Architectural Cursor Theme (Overwatch Prototype · Obsidian Gold)",
    )
    black_preview = _build_theme(
        "Nuka-Obsidian",
        "obsidian",
        "NukaOS Black Architectural Cursor Theme (Overwatch Prototype · Champagne Gold)",
    )
    _render_showcase(white_preview, black_preview)

    for name in ("Nuka-Alabaster", "Nuka-Obsidian"):
        tdir = DERIVED_DIR / name
        n_cur = sum(1 for _ in (tdir / "cursors").iterdir())
        n_hc = sum(1 for _ in (tdir / "hyprcursors").iterdir())
        print(f"[OK] {name:<16} xcursors={n_cur} hyprcursors={n_hc}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
