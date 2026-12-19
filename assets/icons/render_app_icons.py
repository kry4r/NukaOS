#!/usr/bin/env python3
"""Render NukaOS flat minimalist SVG app icons to crisp hicolor PNGs and a verification contact sheet."""

from __future__ import annotations

import os
from pathlib import Path
import sys

os.environ.setdefault("QT_QPA_PLATFORM", "offscreen")

from PySide6.QtCore import QRectF, Qt
from PySide6.QtGui import QColor, QFont, QFontDatabase, QGuiApplication, QImage, QPainter
from PySide6.QtSvg import QSvgRenderer

ICONS_DIR = Path(__file__).resolve().parent / "apps"
OUT_DERIVED = Path(__file__).resolve().parent / "derived" / "hicolor"
PREVIEW_OUT = Path(__file__).resolve().parents[2] / "docs" / "design" / "desktop" / "renders" / "render-app-icons-flat.png"

SIZES = (48, 128, 256)
LABELS = [
    ("nuka-files", "Files"),
    ("nuka-mail", "Mail"),
    ("nuka-player", "Player"),
    ("nuka-settings", "Settings"),
    ("nuka-oobe", "Welcome"),
    ("nuka-browser", "Zen Browser"),
    ("nuka-terminal", "Ghostty"),
    ("nuka-displays", "Displays"),
    ("nuka-audio", "Audio"),
    ("nuka-monitor", "Monitor"),
    ("nuka-ime", "Input Method"),
]


def render_svg_to_image(svg_path: Path, size: int) -> QImage:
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
    return img


def main() -> int:
    _app = QGuiApplication(sys.argv)
    ui_family = "Inter"
    if os.name == "nt":
        win_fonts = Path(os.environ.get("WINDIR", r"C:\Windows")) / "Fonts"
        for ttf in ("segoeui.ttf", "seguisb.ttf", "arial.ttf"):
            fp = win_fonts / ttf
            if fp.exists():
                QFontDatabase.addApplicationFont(str(fp))
        avail = set(QFontDatabase.families())
        ui_family = next((f for f in ("Segoe UI", "Arial") if f in avail), _app.font().family())

    rendered_64: dict[str, QImage] = {}
    rendered_26: dict[str, QImage] = {}

    for icon_id, _label in LABELS:
        svg_path = ICONS_DIR / f"{icon_id}.svg"
        if not svg_path.is_file():
            raise FileNotFoundError(svg_path)
        for sz in SIZES:
            dest = OUT_DERIVED / f"{sz}x{sz}" / "apps" / f"{icon_id}.png"
            dest.parent.mkdir(parents=True, exist_ok=True)
            img = render_svg_to_image(svg_path, sz)
            img.save(str(dest), "PNG")
        rendered_64[icon_id] = render_svg_to_image(svg_path, 64)
        rendered_26[icon_id] = render_svg_to_image(svg_path, 26)

    # Render side-by-side Obsidian Dark & Alabaster Light verification contact sheet
    sheet = QImage(1240, 520, QImage.Format.Format_ARGB32)
    painter = QPainter(sheet)
    painter.setRenderHint(QPainter.RenderHint.Antialiasing, True)
    painter.setRenderHint(QPainter.RenderHint.TextAntialiasing, True)

    # Top half: Obsidian Dark
    painter.fillRect(0, 0, 1240, 260, QColor("#0E0E13"))
    # Bottom half: Alabaster Light
    painter.fillRect(0, 260, 1240, 260, QColor("#F5F5F7"))

    title_font = QFont(ui_family, 11, QFont.Weight.DemiBold)
    label_font = QFont(ui_family, 9, QFont.Weight.Medium)

    for band, (bg_title, fg_color, y_off) in enumerate(
        [
            ("Obsidian Dark — Flat Geometric App Icons (64px + 26px Rofi scale)", "#F2F2F4", 0),
            ("Alabaster Light — Flat Geometric App Icons (64px + 26px Rofi scale)", "#121216", 260),
        ]
    ):
        painter.setFont(title_font)
        painter.setPen(QColor(fg_color))
        painter.drawText(28, y_off + 32, bg_title)

        for idx, (icon_id, label) in enumerate(LABELS):
            col = idx % 6
            row = idx // 6
            cx = 28 + col * 198
            cy = y_off + 54 + row * 98
            painter.drawImage(cx, cy, rendered_64[icon_id])
            painter.drawImage(cx + 76, cy + 19, rendered_26[icon_id])
            painter.setFont(label_font)
            painter.setPen(QColor(fg_color))
            painter.drawText(cx, cy + 82, label)

    painter.end()
    PREVIEW_OUT.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(str(PREVIEW_OUT), "PNG")
    print(f"Rendered {len(LABELS)} flat app icons -> {OUT_DERIVED} and {PREVIEW_OUT}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
