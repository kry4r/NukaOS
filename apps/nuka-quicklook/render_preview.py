#!/usr/bin/env python3
"""Render offscreen Dark & Light PNG previews of NukaOS Quick Look (`docs/ARCHITECTURE-V2.md`).

Validates `qml/Main.qml` and captures the real `QuickLookCard.qml` floating over the
Obsidian Dark and Alabaster Light NukaOS wallpapers under `QT_QPA_PLATFORM=offscreen`
+ `QT_QUICK_BACKEND=software`, failing on any QML warning.
"""

from __future__ import annotations

import argparse
import importlib.util
import os
from pathlib import Path
import sys

os.environ.setdefault("QT_QPA_PLATFORM", "offscreen")
os.environ.setdefault("QT_QUICK_BACKEND", "software")
os.environ.setdefault("QT_QUICK_CONTROLS_STYLE", "Basic")
if os.name == "nt":
    os.environ.setdefault("QT_QPA_FONTDIR", r"C:\Windows\Fonts")

from PySide6.QtCore import QTimer, QUrl  # noqa: E402
from PySide6.QtGui import QFont, QGuiApplication  # noqa: E402
from PySide6.QtQml import QQmlApplicationEngine  # noqa: E402
from PySide6.QtQuick import QQuickView  # noqa: E402

SCRIPT_DIR = Path(__file__).resolve().parent
REPO_ROOT = SCRIPT_DIR.parent.parent

STAGE_QML = """\
import QtQuick
import "qml"

Rectangle {
    id: stage
    width: 960
    height: 640
    color: stageCfg.isDark ? "#08080A" : "#F5F5F7"

    Image {
        anchors.fill: parent
        source: stageCfg.wallpaperUrl
        fillMode: Image.PreserveAspectCrop
        smooth: true
    }

    Rectangle {
        anchors.fill: parent
        color: stageCfg.isDark ? Qt.rgba(0.03, 0.03, 0.04, 0.22) : Qt.rgba(0.96, 0.95, 0.92, 0.14)
    }

    // Smooth multi-layer feathered ambient shadow (software-rasterizer safe)
    Repeater {
        model: [
            { pad: 24, dy: 14, r: 30, da: 0.08, la: 0.022 },
            { pad: 18, dy: 11, r: 26, da: 0.11, la: 0.028 },
            { pad: 13, dy: 8,  r: 23, da: 0.14, la: 0.032 },
            { pad: 8,  dy: 5,  r: 20, da: 0.18, la: 0.038 },
            { pad: 4,  dy: 3,  r: 18, da: 0.22, la: 0.042 },
            { pad: 1,  dy: 1,  r: 17, da: 0.24, la: 0.045 }
        ]
        Rectangle {
            required property var modelData
            anchors.centerIn: parent
            anchors.verticalCenterOffset: modelData.dy
            width: 780 + modelData.pad * 2
            height: 520 + modelData.pad * 2
            radius: modelData.r
            color: stageCfg.isDark
                   ? Qt.rgba(0.0, 0.0, 0.0, modelData.da)
                   : Qt.rgba(0.14, 0.12, 0.09, modelData.la)
        }
    }

    QuickLookCard {
        anchors.centerIn: parent
        width: 780
        height: 520
    }
}
"""


def _load_app_module():
    spec = importlib.util.spec_from_file_location("nuka_quicklook", SCRIPT_DIR / "nuka-quicklook.py")
    assert spec is not None and spec.loader is not None
    mod = importlib.util.module_from_spec(spec)
    sys.modules[spec.name] = mod
    spec.loader.exec_module(mod)
    return mod


def main() -> int:
    parser = argparse.ArgumentParser(description="Render Nuka Quick Look offscreen PNG previews")
    parser.add_argument("out_dir", nargs="?", default=None, help="Output directory for renders")
    parser.add_argument("--file", default=None, help="Target file to preview (default: docs/ARCHITECTURE-V2.md)")
    parser.add_argument("--lang", default="en", help="UI language (en|zh)")
    args, qt_args = parser.parse_known_args()

    out_dir = Path(args.out_dir) if args.out_dir else (REPO_ROOT / "docs" / "design" / "v2-hud" / "renders")
    out_dir.mkdir(parents=True, exist_ok=True)
    target_file = Path(args.file).resolve() if args.file else (REPO_ROOT / "docs" / "ARCHITECTURE-V2.md")

    ql_mod = _load_app_module()
    app = QGuiApplication([sys.argv[0], *qt_args])
    app.setQuitOnLastWindowClosed(False)

    bridge = ql_mod.QuickLookBridge(
        target_path=target_file,
        theme_override="dark",
        lang_override=args.lang,
        watch_config=False,
    )
    app.setFont(QFont(bridge.uiFont, 10))

    warnings: list[str] = []

    # 1. Validate real Main.qml produces zero QML warnings
    main_engine = QQmlApplicationEngine()
    main_engine.warnings.connect(lambda ws: warnings.extend(w.toString() for w in ws))
    main_engine.rootContext().setContextProperty("ql", bridge)
    main_engine.load(QUrl.fromLocalFile(str(SCRIPT_DIR / "qml" / "Main.qml")))
    if not main_engine.rootObjects():
        print("ERROR: Main.qml produced no root objects", file=sys.stderr)
        for w in warnings:
            print("  QML warning:", w, file=sys.stderr)
        return 1
    for obj in main_engine.rootObjects():
        obj.close()

    # 2. Render staged Dark & Light previews over NukaOS wallpapers
    stage_path = SCRIPT_DIR / "_preview_stage.qml"
    stage_path.write_text(STAGE_QML, encoding="utf-8", newline="\n")

    variants = [
        (
            "render-quicklook-dark.png",
            "dark",
            QUrl.fromLocalFile(str(REPO_ROOT / "assets" / "wallpapers" / "nuka-obsidian.jpg")).toString(),
        ),
        (
            "render-quicklook-light.png",
            "light",
            QUrl.fromLocalFile(str(REPO_ROOT / "assets" / "wallpapers" / "nuka-alabaster.jpg")).toString(),
        ),
    ]

    def render_next(idx: int) -> None:
        if idx >= len(variants):
            if warnings:
                print(f"QML WARNINGS ({len(warnings)}):", file=sys.stderr)
                for w in warnings:
                    print(" ", w, file=sys.stderr)
            else:
                print("Zero QML warnings.")
            app.quit()
            return

        fname, mode, wallpaper_url = variants[idx]
        bridge.setThemeMode(mode)

        view = QQuickView()
        view.engine().warnings.connect(lambda ws: warnings.extend(w.toString() for w in ws))
        view.rootContext().setContextProperty("ql", bridge)
        view.rootContext().setContextProperty(
            "stageCfg",
            {"isDark": mode == "dark", "wallpaperUrl": wallpaper_url},
        )
        view.setResizeMode(QQuickView.ResizeMode.SizeRootObjectToView)
        view.setSource(QUrl.fromLocalFile(str(stage_path)))

        if view.status() == QQuickView.Status.Error:
            for err in view.errors():
                print("QML ERROR:", err.toString(), file=sys.stderr)
            warnings.append(f"Failed loading stage for {fname}")
            view.close()
            render_next(idx + 1)
            return

        view.resize(960, 640)
        view.show()

        def grab() -> None:
            img = view.grabWindow()
            dest = out_dir / fname
            ok = img.save(str(dest))
            print(f"[{'OK' if ok else 'FAIL'}] {dest} ({img.width()}x{img.height()})")
            view.close()
            QTimer.singleShot(80, lambda: render_next(idx + 1))

        QTimer.singleShot(260, grab)

    QTimer.singleShot(20000, lambda: app.exit(2))
    QTimer.singleShot(120, lambda: render_next(0))
    try:
        rc = app.exec()
    finally:
        stage_path.unlink(missing_ok=True)
    return 1 if warnings else rc


if __name__ == "__main__":
    sys.exit(main())
