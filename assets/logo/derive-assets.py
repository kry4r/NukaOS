#!/usr/bin/env python3
"""NukaOS brand asset vectorization and multi-medium derivation pipeline.

Single source of truth:
  - assets/logo/nuka-logo.png (original bitmap)
  - assets/logo/nuka-logo.svg (canonical smooth cubic-Bezier master SVG)

Usage:
  python assets/logo/derive-assets.py --vectorize   # Fit nuka-logo.svg from nuka-logo.png
  python assets/logo/derive-assets.py               # Generate all derived PNG/Plymouth/Limine/ASCII assets
  python assets/logo/derive-assets.py --check       # Generate & verify dimensions, alpha, and non-emptiness
"""

from __future__ import annotations

import argparse
import math
import re
import sys
import xml.etree.ElementTree as ET
from pathlib import Path
from typing import Iterable

from PIL import Image, ImageDraw, ImageFilter, ImageOps

ROOT = Path(__file__).resolve().parent
REPO_ROOT = ROOT.parent.parent
PNG_SRC = ROOT / "nuka-logo.png"
LOGO_3D_DARK = ROOT / "nuka-logo-3d-dark.png"
SVG_MASTER = ROOT / "nuka-logo.svg"
DERIVED_DIR = ROOT / "derived"
DOCS_MEDIA_DIR = REPO_ROOT / "docs" / "media"
INSTALLER_ASSETS_DIR = REPO_ROOT / "installer-gui" / "assets"
WALLPAPERS_DIR = REPO_ROOT / "assets" / "wallpapers"
GLASS_DIR = WALLPAPERS_DIR / "glass"

ICON_SIZES = (16, 32, 48, 64, 128, 256, 512)
PLYMOUTH_IMAGES = {"background": (960, 540), "logo": (108, 108), "track": (112, 4), "progress": (112, 4)}

Point = tuple[float, float]
Cubic = tuple[Point, Point, Point, Point]


def _dist(a: Point, b: Point) -> float:
    return math.hypot(a[0] - b[0], a[1] - b[1])


def _add(a: Point, b: Point) -> Point:
    return (a[0] + b[0], a[1] + b[1])


def _sub(a: Point, b: Point) -> Point:
    return (a[0] - b[0], a[1] - b[1])


def _mul(a: Point, s: float) -> Point:
    return (a[0] * s, a[1] * s)


def _dot(a: Point, b: Point) -> float:
    return a[0] * b[0] + a[1] * b[1]


def _norm(v: Point) -> Point:
    length = math.hypot(v[0], v[1])
    return (v[0] / length, v[1] / length) if length > 1e-9 else (0.0, 0.0)


def eval_cubic(bez: Cubic, t: float) -> Point:
    u = 1.0 - t
    p0, p1, p2, p3 = bez
    return (
        u * u * u * p0[0] + 3 * u * u * t * p1[0] + 3 * u * t * t * p2[0] + t * t * t * p3[0],
        u * u * u * p0[1] + 3 * u * u * t * p1[1] + 3 * u * t * t * p2[1] + t * t * t * p3[1],
    )


def _chord_params(chain: list[Point]) -> list[float]:
    u = [0.0]
    for i in range(1, len(chain)):
        u.append(u[-1] + _dist(chain[i], chain[i - 1]))
    total = u[-1] or 1.0
    return [x / total for x in u]


def _fit_single_cubic(chain: list[Point], t1: Point, t2: Point) -> Cubic:
    u = _chord_params(chain)
    p0, p3 = chain[0], chain[-1]
    c00 = c01 = c11 = x0 = x1 = 0.0
    for pt, t in zip(chain, u):
        b0 = (1.0 - t) ** 3
        b1 = 3.0 * (1.0 - t) ** 2 * t
        b2 = 3.0 * (1.0 - t) * t ** 2
        b3 = t ** 3
        a1 = _mul(t1, b1)
        a2 = _mul(t2, b2)
        c00 += _dot(a1, a1)
        c01 += _dot(a1, a2)
        c11 += _dot(a2, a2)
        tmp = _sub(pt, _add(_mul(p0, b0 + b1), _mul(p3, b2 + b3)))
        x0 += _dot(a1, tmp)
        x1 += _dot(a2, tmp)
    det = c00 * c11 - c01 * c01
    seg_len = _dist(p0, p3)
    if abs(det) > 1e-6:
        alpha1 = (c11 * x0 - c01 * x1) / det
        alpha2 = (c00 * x1 - c01 * x0) / det
    else:
        alpha1 = alpha2 = seg_len / 3.0
    if alpha1 < 1e-3 or alpha2 < 1e-3:
        alpha1 = alpha2 = seg_len / 3.0
    return (p0, _add(p0, _mul(t1, alpha1)), _add(p3, _mul(t2, alpha2)), p3)


def _fit_chain(chain: list[Point], t1: Point, t2: Point, max_err: float = 1.4) -> list[Cubic]:
    if len(chain) <= 2:
        p0, p3 = chain[0], chain[-1]
        d = _dist(p0, p3) / 3.0
        return [(p0, _add(p0, _mul(t1, d)), _add(p3, _mul(t2, d)), p3)]
    bez = _fit_single_cubic(chain, t1, t2)
    u = _chord_params(chain)
    max_d = 0.0
    split = len(chain) // 2
    for i in range(1, len(chain) - 1):
        d = _dist(chain[i], eval_cubic(bez, u[i]))
        if d > max_d:
            max_d = d
            split = i
    if max_d <= max_err or len(chain) < 8:
        return [bez]
    k = min(3, split, len(chain) - 1 - split)
    t_mid = _norm(_sub(chain[split + k], chain[split - k]))
    return _fit_chain(chain[: split + 1], t1, _mul(t_mid, -1.0), max_err) + _fit_chain(
        chain[split:], t_mid, t2, max_err
    )


def vectorize_from_png() -> None:
    """Fit smooth cubic Bezier master SVG directly from nuka-logo.png alpha contour."""
    im = Image.open(PNG_SRC).convert("RGBA")
    w, h = im.size
    px = im.load()
    iso = 127.5

    def val(x: int, y: int) -> float:
        return float(px[x, y][3]) if 0 <= x < w and 0 <= y < h else 0.0

    def interp(p1: Point, p2: Point, a: float, b: float) -> Point:
        t = (iso - a) / (b - a) if b != a else 0.5
        return (p1[0] + t * (p2[0] - p1[0]), p1[1] + t * (p2[1] - p1[1]))

    segs: list[tuple[Point, Point]] = []
    for y in range(h - 1):
        for x in range(w - 1):
            v00, v10, v11, v01 = val(x, y), val(x + 1, y), val(x + 1, y + 1), val(x, y + 1)
            idx = (
                (1 if v00 >= iso else 0)
                | (2 if v10 >= iso else 0)
                | (4 if v11 >= iso else 0)
                | (8 if v01 >= iso else 0)
            )
            if idx in (0, 15):
                continue
            top = interp((x, y), (x + 1, y), v00, v10)
            right = interp((x + 1, y), (x + 1, y + 1), v10, v11)
            bottom = interp((x, y + 1), (x + 1, y + 1), v01, v11)
            left = interp((x, y), (x, y + 1), v00, v01)
            table = {
                1: [(left, top)],
                2: [(top, right)],
                3: [(left, right)],
                4: [(right, bottom)],
                5: [(left, bottom), (top, right)],
                6: [(top, bottom)],
                7: [(left, bottom)],
                8: [(bottom, left)],
                9: [(bottom, top)],
                10: [(top, left), (bottom, right)],
                11: [(bottom, right)],
                12: [(right, left)],
                13: [(right, top)],
                14: [(top, left)],
            }
            segs.extend(table[idx])

    def key(pt: Point) -> tuple[float, float]:
        return (round(pt[0], 3), round(pt[1], 3))

    adj: dict[tuple[float, float], list[tuple[int, Point]]] = {}
    for i, (a, b) in enumerate(segs):
        adj.setdefault(key(a), []).append((i, b))
        adj.setdefault(key(b), []).append((i, a))

    used = {0}
    loop = [segs[0][0], segs[0][1]]
    while True:
        cur = loop[-1]
        nxt = None
        for ei, pt in adj[key(cur)]:
            if ei not in used:
                used.add(ei)
                nxt = pt
                break
        if nxt is None or key(nxt) == key(loop[0]):
            break
        loop.append(nxt)

    scale = 512.0 / float(w)
    pts = [(p[0] * scale, p[1] * scale) for p in loop]
    corners = [0, 166, 198, 282, 568]

    beziers: list[Cubic] = []
    for ci in range(len(corners)):
        a = corners[ci]
        b = corners[(ci + 1) % len(corners)]
        chain = pts[a : b + 1] if b > a else pts[a:] + pts[: b + 1]
        k = min(4, len(chain) - 1)
        t1 = _norm(_sub(chain[k], chain[0]))
        t2 = _norm(_sub(chain[-1 - k], chain[-1]))
        beziers.extend(_fit_chain(chain, t1, t2, max_err=1.4))

    parts = [f"M {beziers[0][0][0]:.2f} {beziers[0][0][1]:.2f}"]
    for _, p1, p2, p3 in beziers:
        parts.append(f"C {p1[0]:.2f} {p1[1]:.2f}, {p2[0]:.2f} {p2[1]:.2f}, {p3[0]:.2f} {p3[1]:.2f}")
    parts.append("Z")
    path_d = " ".join(parts)

    svg = (
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 512" width="512" height="512" '
        'role="img" aria-label="NukaOS Emblem">\n'
        "  <defs>\n"
        '    <linearGradient id="nuka-silver-grad" x1="8%" y1="4%" x2="92%" y2="96%">\n'
        '      <stop offset="0%" stop-color="#F2F2F4"/>\n'
        '      <stop offset="38%" stop-color="#B0B0BE"/>\n'
        '      <stop offset="72%" stop-color="#52525E"/>\n'
        '      <stop offset="100%" stop-color="#1E1E24"/>\n'
        "    </linearGradient>\n"
        '    <linearGradient id="nuka-gold-grad" x1="0%" y1="0%" x2="100%" y2="100%">\n'
        '      <stop offset="0%" stop-color="#F7E5A8"/>\n'
        '      <stop offset="48%" stop-color="#D4AF37"/>\n'
        '      <stop offset="100%" stop-color="#9A7412"/>\n'
        "    </linearGradient>\n"
        "  </defs>\n"
        '  <g id="nuka-emblem">\n'
        f'    <path id="ribbon-silver" d="{path_d}" fill="url(#nuka-silver-grad)"/>\n'
        f'    <path id="ribbon-gold-accent" d="{path_d}" fill="none" stroke="url(#nuka-gold-grad)" '
        'stroke-width="6" stroke-linejoin="round" opacity="0.94"/>\n'
        "  </g>\n"
        "</svg>\n"
    )
    SVG_MASTER.write_text(svg, encoding="utf-8", newline="\n")
    print(f"[vectorize] Wrote {SVG_MASTER} ({len(beziers)} cubic Bezier segments)")


def parse_svg_cubics(svg_path: Path) -> list[Cubic]:
    """Parse M / C / Z path commands from #ribbon-silver in nuka-logo.svg."""
    tree = ET.parse(svg_path)
    root = tree.getroot()
    path_d = None
    for elem in root.iter():
        if elem.attrib.get("id") == "ribbon-silver":
            path_d = elem.attrib["d"]
            break
    if not path_d:
        raise ValueError(f"Could not find path#ribbon-silver in {svg_path}")

    tokens = re.findall(r"[MCZ]|-?\d+(?:\.\d+)?", path_d)
    idx = 0
    cur: Point = (0.0, 0.0)
    cubics: list[Cubic] = []
    while idx < len(tokens):
        cmd = tokens[idx]
        idx += 1
        if cmd == "M":
            cur = (float(tokens[idx]), float(tokens[idx + 1]))
            idx += 2
        elif cmd == "C":
            p1 = (float(tokens[idx]), float(tokens[idx + 1]))
            p2 = (float(tokens[idx + 2]), float(tokens[idx + 3]))
            p3 = (float(tokens[idx + 4]), float(tokens[idx + 5]))
            idx += 6
            cubics.append((cur, p1, p2, p3))
            cur = p3
        elif cmd == "Z":
            break
    return cubics


def sample_polygon(cubics: Iterable[Cubic], scale: float, samples_per_seg: int = 20) -> list[Point]:
    pts: list[Point] = []
    for bez in cubics:
        for step in range(samples_per_seg):
            x, y = eval_cubic(bez, step / float(samples_per_seg))
            pts.append((x * scale, y * scale))
    return pts


def _lerp_rgb(c1: tuple[int, int, int], c2: tuple[int, int, int], t: float) -> tuple[int, int, int]:
    t = max(0.0, min(1.0, t))
    return (
        int(c1[0] + (c2[0] - c1[0]) * t),
        int(c1[1] + (c2[1] - c1[1]) * t),
        int(c1[2] + (c2[2] - c1[2]) * t),
    )


def _diagonal_gradient(size: tuple[int, int], stops: list[tuple[float, tuple[int, int, int]]]) -> Image.Image:
    w, h = size
    # Render on compact grid then smooth-upscale for instant speed & silky banding-free gradients
    gw, gh = min(w, 256), min(h, 256)
    img = Image.new("RGBA", (gw, gh))
    px = img.load()
    denom = float((gw - 1) + (gh - 1)) or 1.0
    for y in range(gh):
        for x in range(gw):
            t = (x + y) / denom
            col = stops[-1][1]
            for i in range(len(stops) - 1):
                t0, c0 = stops[i]
                t1, c1 = stops[i + 1]
                if t0 <= t <= t1:
                    local = (t - t0) / (t1 - t0) if t1 > t0 else 0.0
                    col = _lerp_rgb(c0, c1, local)
                    break
            px[x, y] = (col[0], col[1], col[2], 255)
    return img.resize((w, h), Image.Resampling.BICUBIC)


def render_emblem(
    cubics: list[Cubic],
    size: int,
    *,
    gold_sheen_pos: float | None = None,
    reveal_ratio: float = 1.0,
    style: str = "silver-gold",
) -> Image.Image:
    """Render crisp 4x-supersampled NukaOS emblem with transparent background."""
    ss = 4 if size <= 256 else 2
    hi = size * ss
    scale = hi / 512.0
    poly = sample_polygon(cubics, scale)

    out = Image.new("RGBA", (hi, hi), (0, 0, 0, 0))
    mask = Image.new("L", (hi, hi), 0)
    ImageDraw.Draw(mask).polygon(poly, fill=255)

    if style == "flat-dark":
        # Ultra-clean flat minimalist off-white emblem (post-boot desktop, Fastfetch dark)
        flat = Image.new("RGBA", (hi, hi), (242, 242, 247, 255))
        out.paste(flat, (0, 0), mask)
        return out.resize((size, size), Image.Resampling.LANCZOS)
    if style == "flat-light":
        # Ultra-clean flat minimalist obsidian emblem (post-boot desktop, Fastfetch light)
        flat = Image.new("RGBA", (hi, hi), (24, 24, 30, 255))
        out.paste(flat, (0, 0), mask)
        return out.resize((size, size), Image.Resampling.LANCZOS)

    if style == "gold":
        stops = [(0.0, (247, 229, 168)), (0.5, (212, 175, 55)), (1.0, (154, 116, 18))]
        rim_col = (212, 175, 55, 240)
    elif style == "obsidian-gold":
        # High-contrast dark ribbon + deep antique gold rim for light backgrounds
        stops = [
            (0.0, (74, 74, 86)),
            (0.45, (34, 34, 42)),
            (0.82, (16, 16, 20)),
            (1.0, (8, 8, 10)),
        ]
        rim_col = (179, 139, 29, 245)
    else:
        # Luminous alabaster-to-silver ribbon + champagne gold rim for dark backgrounds
        stops = [
            (0.0, (242, 242, 244)),
            (0.42, (176, 176, 190)),
            (0.76, (92, 92, 106)),
            (1.0, (44, 44, 54)),
        ]
        rim_col = (212, 175, 55, 240)
    fill_grad = _diagonal_gradient((hi, hi), stops)

    if gold_sheen_pos is not None:
        # Overlay a 120-degree metallic champagne gold sweep across the ribbon
        gw = min(hi, 256)
        sheen = Image.new("RGBA", (gw, gw), (0, 0, 0, 0))
        spx = sheen.load()
        for y in range(gw):
            for x in range(gw):
                diag = (0.866 * x + 0.5 * y) / (1.366 * gw)
                d = abs(diag - gold_sheen_pos)
                if d < 0.16:
                    alpha = int(235 * (0.5 * (1.0 + math.cos(math.pi * d / 0.16))))
                    spx[x, y] = (247, 229, 168, alpha)
        sheen_hi = sheen.resize((hi, hi), Image.Resampling.BICUBIC)
        fill_grad = Image.alpha_composite(fill_grad, sheen_hi)

    if reveal_ratio >= 1.0:
        out.paste(fill_grad, (0, 0), mask)
    elif reveal_ratio > 0.0:
        # Reveal fade-in fill during late animation stage
        fill_alpha = mask.point(lambda a: int(a * reveal_ratio))
        out.paste(fill_grad, (0, 0), fill_alpha)

    # Brushed champagne gold outline rim
    rim_count = max(2, int(len(poly) * min(1.0, max(0.05, reveal_ratio))))
    rim_pts = poly[:rim_count] + ([poly[0]] if reveal_ratio >= 1.0 else [])
    rim_width = max(2, int(round(6 * scale)))
    ImageDraw.Draw(out).line(rim_pts, fill=rim_col, width=rim_width, joint="curve")

    return out.resize((size, size), Image.Resampling.LANCZOS)


def generate_ascii_art(emblem: Image.Image, width: int = 38) -> str:
    """Derive crisp monochrome TTY ASCII fallback art from the rendered emblem."""
    aspect = 0.50
    height = max(12, int(width * aspect))
    small = emblem.resize((width, height), Image.Resampling.LANCZOS)
    px = small.load()
    ramp = " .:-=+*#%@"
    lines = []
    for y in range(height):
        row = []
        for x in range(width):
            r, g, b, a = px[x, y]
            if a < 64:
                row.append(" ")
            else:
                lum = (0.299 * r + 0.587 * g + 0.114 * b) / 255.0
                idx = min(len(ramp) - 1, max(1, int(lum * (len(ramp) - 1))))
                row.append(ramp[idx])
        lines.append("".join(row).rstrip())
    return "\n".join(lines).strip("\n") + "\n"


def _render_3d_emblem(
    master_rgba: Image.Image,
    size: int,
    *,
    gold_sheen_pos: float | None = None,
    reveal_ratio: float = 1.0,
) -> Image.Image:
    """Derive crisp transparent emblem from the sculpted 3D master PNG."""
    base = master_rgba.resize((size, size), Image.Resampling.LANCZOS)
    if gold_sheen_pos is not None:
        alpha_mask = base.getchannel("A")
        sheen = Image.new("RGBA", (size, size), (0, 0, 0, 0))
        spx = sheen.load()
        mpx = alpha_mask.load()
        denom = 1.366 * max(size, 1)
        for y in range(size):
            for x in range(size):
                ma = mpx[x, y]
                if ma < 16:
                    continue
                diag = (0.866 * x + 0.5 * y) / denom
                d = abs(diag - gold_sheen_pos)
                if d < 0.15:
                    strength = 0.5 * (1.0 + math.cos(math.pi * d / 0.15))
                    a = int(175 * strength * (ma / 255.0))
                    spx[x, y] = (247, 229, 168, a)
        base = Image.alpha_composite(base, sheen)
        base.putalpha(alpha_mask)

    if reveal_ratio < 1.0:
        # Smooth upward sculptural fade-in for Plymouth early frames
        r, g, b, a = base.split()
        cutoff_y = int(size * (1.0 - reveal_ratio))
        soft = max(12, size // 6)
        apx = a.load()
        for y in range(size):
            if y < cutoff_y - soft:
                mult = 0.0
            elif y > cutoff_y + soft:
                mult = reveal_ratio
            else:
                t = (y - (cutoff_y - soft)) / float(2 * soft)
                mult = max(0.0, min(1.0, t)) * max(0.18, reveal_ratio)
            if mult < 0.999:
                for x in range(size):
                    apx[x, y] = int(apx[x, y] * mult)
        base = Image.merge("RGBA", (r, g, b, a))

    return base


def generate_boot_images(cubics: list[Cubic], limine: Path, plymouth: Path) -> None:
    """Bake the neutral glass once. Plymouth only scales the backdrop at startup."""
    wallpaper = Image.open(WALLPAPERS_DIR / "nuka-obsidian.jpg")
    gray = ImageOps.grayscale(ImageOps.fit(wallpaper, (1920, 1080), Image.Resampling.LANCZOS))
    neutral = ImageOps.colorize(gray, "#050609", "#c3c9d4")
    neutral.resize((1600, 900), Image.Resampling.LANCZOS).save(DERIVED_DIR / "obsidian-glass.jpg", quality=93)
    bg = neutral.filter(ImageFilter.GaussianBlur(6))
    bg.resize(PLYMOUTH_IMAGES["background"], Image.Resampling.LANCZOS).save(plymouth / "background.png", optimize=True)
    render_emblem(cubics, 108, style="flat-dark").save(plymouth / "logo.png", optimize=True)
    for name, color in (("track", "#505259"), ("progress", "#f2f2f6")):
        bar = Image.new("RGBA", PLYMOUTH_IMAGES[name])
        ImageDraw.Draw(bar).rounded_rectangle((0, 0, 111, 3), radius=2, fill=color)
        bar.save(plymouth / f"{name}.png", optimize=True)

    glass = Image.new("RGBA", bg.size)
    ImageDraw.Draw(glass).rounded_rectangle(
        (555, 294, 1365, 786), radius=33, fill=(15, 17, 23, 192), outline=(255, 255, 255, 49)
    )
    menu = Image.alpha_composite(bg.convert("RGBA"), glass)
    menu.alpha_composite(render_emblem(cubics, 82, style="flat-dark"), (919, 867))
    menu.convert("RGB").save(limine / "nuka-bg-1920x1080.png", optimize=True)


def derive_all(check: bool = False) -> None:
    if not SVG_MASTER.exists():
        raise FileNotFoundError(f"Master SVG missing: {SVG_MASTER} (run with --vectorize first)")

    cubics = parse_svg_cubics(SVG_MASTER)
    dark_master = Image.open(LOGO_3D_DARK).convert("RGBA") if LOGO_3D_DARK.exists() else None

    icons_dir = DERIVED_DIR / "icons"
    fastfetch_dir = DERIVED_DIR / "fastfetch"
    limine_dir = DERIVED_DIR / "limine"
    plymouth_dir = DERIVED_DIR / "plymouth"
    for d in (icons_dir, fastfetch_dir, limine_dir, plymouth_dir):
        d.mkdir(parents=True, exist_ok=True)

    # 1. Hicolor desktop icons (flat minimalist adaptive dark + light)
    for sz in ICON_SIZES:
        img = render_emblem(cubics, sz, style="flat-dark")
        img.save(icons_dir / f"nukaos-{sz}.png", optimize=True)
        img_light = render_emblem(cubics, sz, style="flat-light")
        img_light.save(icons_dir / f"nukaos-light-{sz}.png", optimize=True)

    # 2. Fastfetch Kitty PNG (flat minimalist dark + light) & TTY ASCII + README logos
    ff_dark = render_emblem(cubics, 256, style="flat-dark")
    ff_light = render_emblem(cubics, 256, style="flat-light")
    ff_dark.save(fastfetch_dir / "nuka-logo-256.png", optimize=True)
    ff_light.save(fastfetch_dir / "nuka-logo-light-256.png", optimize=True)
    ascii_txt = generate_ascii_art(ff_dark, width=38)
    (fastfetch_dir / "nuka-ascii.txt").write_text(ascii_txt, encoding="utf-8", newline="\n")

    DOCS_MEDIA_DIR.mkdir(parents=True, exist_ok=True)
    ff_dark.save(DOCS_MEDIA_DIR / "nuka-logo-dark.png", optimize=True)
    ff_light.save(DOCS_MEDIA_DIR / "nuka-logo-light.png", optimize=True)

    if INSTALLER_ASSETS_DIR.exists():
        (
            _render_3d_emblem(dark_master, 256)
            if dark_master
            else ff_dark
        ).save(INSTALLER_ASSETS_DIR / "nuka-logo-3d-dark.png", optimize=True)

    generate_boot_images(cubics, limine_dir, plymouth_dir)

    # 4. Pre-baked 4x/8x/16x frosted-glass mipmap pyramids + bottom-up progressive blur backdrops
    glass_summary = derive_wallpaper_glass_pyramids()

    print(f"[derive] Flat icons, Fastfetch, Limine, Plymouth and glass pyramids ({glass_summary})")

    if check:
        verify_derived()


def derive_wallpaper_glass_pyramids() -> str:
    """Bake 4x/8x/16x frosted-glass mipmaps & bottom-up progressive blur for Obsidian & Alabaster wallpapers."""
    import importlib.machinery
    import importlib.util

    baker_path = REPO_ROOT / "tools" / "nuka-glass-bake"
    loader = importlib.machinery.SourceFileLoader("nuka_glass_bake", str(baker_path))
    spec = importlib.util.spec_from_loader("nuka_glass_bake", loader)
    assert spec is not None and spec.loader is not None
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)

    parts: list[str] = []
    for variant, filename in (("obsidian", "nuka-obsidian.jpg"), ("alabaster", "nuka-alabaster.jpg")):
        src = WALLPAPERS_DIR / filename
        if not src.is_file():
            continue
        meta = mod.bake_glass_pyramid(src, GLASS_DIR / variant, force=True)
        mip_kb = int(meta["mip_total_bytes"]) / 1024.0
        prog_kb = int(meta["progressive_bytes"]) / 1024.0
        parts.append(f"{variant}: mips={mip_kb:.1f}KiB prog={prog_kb:.1f}KiB")
    return ", ".join(parts) if parts else "skipped"


def verify_derived() -> None:
    for sz in ICON_SIZES:
        for prefix in ("nukaos", "nukaos-light"):
            p = DERIVED_DIR / "icons" / f"{prefix}-{sz}.png"
            with Image.open(p) as im:
                assert im.size == (sz, sz), f"{p} size mismatch: {im.size}"
                assert im.mode == "RGBA", f"{p} must preserve alpha"
                assert im.getchannel("A").getbbox() is not None, f"{p} is completely transparent"

    for name in ("nuka-logo-256.png", "nuka-logo-light-256.png"):
        ff_png = DERIVED_DIR / "fastfetch" / name
        with Image.open(ff_png) as im:
            assert im.size == (256, 256) and im.getchannel("A").getbbox() is not None

    ff_txt = (DERIVED_DIR / "fastfetch" / "nuka-ascii.txt").read_text(encoding="utf-8")
    assert len(ff_txt.splitlines()) >= 12 and any(ch in ff_txt for ch in "#%@*+"), "ASCII art empty"

    lim_bg = DERIVED_DIR / "limine" / "nuka-bg-1920x1080.png"
    with Image.open(lim_bg) as im:
        assert im.size == (1920, 1080), f"Limine bg mismatch: {im.size}"

    total_plymouth_bytes = 0
    for name, dimensions in PLYMOUTH_IMAGES.items():
        p = DERIVED_DIR / "plymouth" / f"{name}.png"
        total_plymouth_bytes += p.stat().st_size
        with Image.open(p) as im:
            assert im.size == dimensions and im.getbbox() is not None, p
    assert total_plymouth_bytes < 512 * 1024, "Plymouth images exceed 512 KiB"

    total_glass_bytes = 0
    for variant in ("obsidian", "alabaster"):
        vdir = GLASS_DIR / variant
        for fname in ("mip4.jpg", "mip8.jpg", "mip16.jpg", "gaussian.jpg", "progressive-bottom.jpg"):
            fp = vdir / fname
            assert fp.is_file(), f"Missing glass pyramid texture: {fp}"
            total_glass_bytes += fp.stat().st_size
            with Image.open(fp) as im:
                assert im.width >= 64 and im.height >= 36, f"Degenerate glass mip {fp}: {im.size}"
        with Image.open(vdir / "mip4.jpg") as m4, Image.open(vdir / "mip8.jpg") as m8, Image.open(vdir / "mip16.jpg") as m16:
            assert m4.width > m8.width > m16.width, f"Mip hierarchy broken for {variant}: {m4.size}, {m8.size}, {m16.size}"

    assert total_glass_bytes < 512 * 1024, f"Glass pyramids unexpectedly large: {total_glass_bytes} bytes"
    print(
        f"[check] PASS — all derived assets verified "
        f"(Plymouth image total: {total_plymouth_bytes / 1024:.1f} KiB, "
        f"4x/8x/16x glass pyramids: {total_glass_bytes / 1024:.1f} KiB)"
    )


def main() -> int:
    parser = argparse.ArgumentParser(description="NukaOS brand asset vectorization & derivation pipeline")
    parser.add_argument("--vectorize", action="store_true", help="Re-fit nuka-logo.svg from nuka-logo.png")
    parser.add_argument("--check", action="store_true", help="Verify all generated assets after derivation")
    args = parser.parse_args()

    if args.vectorize:
        vectorize_from_png()
    derive_all(check=args.check)
    return 0


if __name__ == "__main__":
    sys.exit(main())
