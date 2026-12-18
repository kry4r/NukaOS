#!/usr/bin/env python3
"""Offscreen Qt6/QML real render harness for the NukaOS 28px Quickshell Bar & Proxy Popup.

Renders the real `BarContent.qml` + `ProxyPopup.qml` components on top of the NukaOS wallpaper
so we can visually compare them against `docs/design/desktop/01-desktop-dark.jpg`.
"""

from __future__ import annotations

import os
from pathlib import Path
import sys

os.environ.setdefault("QT_QPA_PLATFORM", "offscreen")
os.environ.setdefault("QT_QUICK_BACKEND", "software")
os.environ.setdefault("QT_QUICK_CONTROLS_STYLE", "Basic")
if os.name == "nt":
    os.environ.setdefault("QT_QPA_FONTDIR", r"C:\Windows\Fonts")

from PySide6.QtCore import QTimer, QUrl  # noqa: E402
from PySide6.QtGui import QFont, QFontDatabase, QGuiApplication  # noqa: E402
from PySide6.QtQuick import QQuickView  # noqa: E402

SHELL_DIR = Path(__file__).resolve().parent
REPO_ROOT = SHELL_DIR.parent.parent

HARNESS_QML = """\
import QtQuick
import "components"

Rectangle {
    id: stage
    width: 1280
    height: 400
    color: "#08080A"

    Image {
        anchors.fill: parent
        source: previewCfg.wallpaperUrl
        fillMode: Image.PreserveAspectCrop
        smooth: true
    }

    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0.03, 0.03, 0.04, 0.25)
    }

    BarContent {
        id: bar
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.topMargin: 8
        anchors.leftMargin: 12
        anchors.rightMargin: 12
        isDark: true
        fontFamily: previewCfg.uiFont
        logoUrl: previewCfg.logoFlatDarkUrl
        activeWorkspace: 1
        clockText: "Fri Dec 18 · 14:10"
        proxyConnected: true
        proxyMode: "Rule"
        proxyLatencyMs: 38
        proxyPopupOpen: true
        batteryPercent: 94
    }

    ProxyPopup {
        anchors.top: bar.bottom
        anchors.topMargin: 8
        anchors.right: parent.right
        anchors.rightMargin: 44
        isDark: true
        fontFamily: previewCfg.uiFont
        monoFont: previewCfg.monoFont
        connected: true
        currentMode: "Rule"
        activeGroup: "AI-Claude"
    }
}
"""


def _resolve_fonts() -> tuple[str, str]:
    if os.name == "nt":
        win_fonts = Path(os.environ.get("WINDIR", r"C:\Windows")) / "Fonts"
        for ttf in ("segoeui.ttf", "seguisb.ttf", "consola.ttf", "msyh.ttc"):
            p = win_fonts / ttf
            if p.exists():
                QFontDatabase.addApplicationFont(str(p))
    available = set(QFontDatabase.families())
    ui_font = next((f for f in ("Inter", "Segoe UI", "Arial") if f in available), "Sans Serif")
    mono_font = next((f for f in ("JetBrains Mono", "Consolas", "Courier New") if f in available), ui_font)
    return ui_font, mono_font


def main() -> int:
    out_dir = Path(sys.argv[1]) if len(sys.argv) > 1 else (REPO_ROOT / "docs" / "design" / "desktop" / "renders")
    out_dir.mkdir(parents=True, exist_ok=True)

    app = QGuiApplication(sys.argv)
    ui_font, mono_font = _resolve_fonts()
    app.setFont(QFont(ui_font, 10))

    harness_path = SHELL_DIR / "_preview_harness.qml"
    harness_path.write_text(HARNESS_QML, encoding="utf-8", newline="\n")

    cfg = {
        "uiFont": ui_font,
        "monoFont": mono_font,
        "wallpaperUrl": QUrl.fromLocalFile(str(REPO_ROOT / "installer-gui" / "assets" / "wallpaper-obsidian-gold.jpg")).toString(),
        "logoFlatDarkUrl": QUrl.fromLocalFile(str(REPO_ROOT / "assets" / "logo" / "nuka-logo-flat-dark.svg")).toString(),
    }

    view = QQuickView()
    warnings: list[str] = []
    view.engine().warnings.connect(lambda ws: warnings.extend(w.toString() for w in ws))
    view.rootContext().setContextProperty("previewCfg", cfg)
    view.setResizeMode(QQuickView.ResizeMode.SizeRootObjectToView)
    view.setSource(QUrl.fromLocalFile(str(harness_path)))

    if view.status() == QQuickView.Status.Error:
        for err in view.errors():
            print("QML ERROR:", err.toString(), file=sys.stderr)
        harness_path.unlink(missing_ok=True)
        return 1

    view.resize(1280, 400)
    view.show()

    def capture() -> None:
        img = view.grabWindow()
        dest = out_dir / "render-bar-dark.png"
        ok = img.save(str(dest))
        print(f"[{'OK' if ok else 'FAIL'}] {dest} ({img.width()}x{img.height()})")
        if warnings:
            print(f"QML WARNINGS ({len(warnings)}):", file=sys.stderr)
            for w in warnings:
                print(" ", w, file=sys.stderr)
        else:
            print("Zero QML warnings.")
        harness_path.unlink(missing_ok=True)
        app.quit()

    QTimer.singleShot(260, capture)
    rc = app.exec()
    harness_path.unlink(missing_ok=True)
    return 1 if warnings else rc


if __name__ == "__main__":
    sys.exit(main())
