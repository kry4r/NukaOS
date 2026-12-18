#!/usr/bin/env python3
"""Render ultra-crisp 512x512 Retina PNG avatars for Hyprlock & SDDM from vector SVGs."""
from __future__ import annotations

import os
from pathlib import Path
import sys

os.environ.setdefault("QT_QPA_PLATFORM", "offscreen")

from PySide6.QtCore import QRectF, Qt  # noqa: E402
from PySide6.QtGui import QGuiApplication, QImage, QPainter  # noqa: E402
from PySide6.QtSvg import QSvgRenderer  # noqa: E402

LOGO_DIR = Path(__file__).resolve().parent


def render_svg_to_png(svg_path: Path, png_path: Path, size: int = 512) -> None:
    renderer = QSvgRenderer(str(svg_path))
    if not renderer.isValid():
        raise RuntimeError(f"Invalid SVG: {svg_path}")
    img = QImage(size, size, QImage.Format.Format_ARGB32_Premultiplied)
    img.fill(Qt.GlobalColor.transparent)
    painter = QPainter(img)
    painter.setRenderHint(QPainter.RenderHint.Antialiasing, True)
    painter.setRenderHint(QPainter.RenderHint.SmoothPixmapTransform, True)
    renderer.render(painter, QRectF(0, 0, size, size))
    painter.end()
    if not img.save(str(png_path), "PNG"):
        raise RuntimeError(f"Failed saving {png_path}")
    print(f"[OK] {png_path} ({size}x{size}, {png_path.stat().st_size / 1024:.1f} KiB)")


def main() -> int:
    _app = QGuiApplication(sys.argv)
    for stem in ("nuka-avatar-dark", "nuka-avatar-light"):
        render_svg_to_png(LOGO_DIR / f"{stem}.svg", LOGO_DIR / f"{stem}.png", size=512)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
