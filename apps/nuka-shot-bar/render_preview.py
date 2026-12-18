#!/usr/bin/env python3
"""Render offscreen Dark & Light PNG previews of the NukaOS Smart Screenshot Action Bar.

Validates `qml/Main.qml` and captures the real 390x48 `ShotBarPill.qml` floating over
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
    width: 540
    height: 168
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

    // Feathered soft ambient shadow
    Repeater {
        model: [
            { pad: 18, dy: 10, r: 24, da: 0.08, la: 0.022 },
            { pad: 13, dy: 8,  r: 21, da: 0.12, la: 0.028 },
            { pad: 9,  dy: 6,  r: 19, da: 0.16, la: 0.034 },
            { pad: 5,  dy: 4,  r: 17, da: 0.20, la: 0.040 },
            { pad: 2,  dy: 2,  r: 15, da: 0.24, la: 0.045 }
        ]
        Rectangle {
            required property var modelData
            anchors.centerIn: parent
            anchors.verticalCenterOffset: modelData.dy
            width: 390 + modelData.pad * 2
            height: 48 + modelData.pad * 2
            radius: modelData.r
            color: stageCfg.isDark
                   ? Qt.rgba(0.0, 0.0, 0.0, modelData.da)
                   : Qt.rgba(0.14, 0.12, 0.09, modelData.la)
        }
    }

    ShotBarPill {
        anchors.centerIn: parent
        width: 390
        height: 48
    }
}
"""


def _load_app_module():
    spec = importlib.util.spec_from_file_location("nuka_shot_bar", SCRIPT_DIR / "nuka-shot-bar.py")
    assert spec is not None and spec.loader is not None
    mod = importlib.util.module_from_spec(spec)
    sys.modules[spec.name] = mod
    spec.loader.exec_module(mod)
    return mod


def main() -> int:
    parser = argparse.ArgumentParser(description="Render Nuka Shot Bar offscreen PNG previews")
    parser.add_argument("out_dir", nargs="?", default=None, help="Output directory for renders")
    parser.add_argument("--lang", default="en", help="UI language (en|zh)")
    args, qt_args = parser.parse_known_args()

    out_dir = Path(args.out_dir) if args.out_dir else (REPO_ROOT / "docs" / "design" / "v2-hud" / "renders")
    out_dir.mkdir(parents=True, exist_ok=True)

    bar_mod = _load_app_module()
    app = QGuiApplication([sys.argv[0], *qt_args])
    app.setQuitOnLastWindowClosed(False)

    bridge = bar_mod.ShotBarBridge(
        image_path=REPO_ROOT / "docs" / "design" / "v2-hud" / "02-quicklook-and-shot-light.jpg",
        theme_override="dark",
        lang_override=args.lang,
        watch_config=False,
    )
    app.setFont(QFont(bridge.uiFont, 10))

    warnings: list[str] = []

    # 1. Validate Main.qml directly
    main_engine = QQmlApplicationEngine()
    main_engine.warnings.connect(lambda ws: warnings.extend(w.toString() for w in ws))
    main_engine.rootContext().setContextProperty("shot", bridge)
    main_engine.load(QUrl.fromLocalFile(str(SCRIPT_DIR / "qml" / "Main.qml")))
    if not main_engine.rootObjects():
        print("ERROR: Main.qml produced no root objects", file=sys.stderr)
        for w in warnings:
            print("  QML warning:", w, file=sys.stderr)
        return 1
    for obj in main_engine.rootObjects():
        obj.close()

    # 2. Capture staged Dark & Light renders
    stage_path = SCRIPT_DIR / "_preview_stage.qml"
    stage_path.write_text(STAGE_QML, encoding="utf-8", newline="\n")

    variants = [
        (
            "render-shotbar-dark.png",
            "dark",
            QUrl.fromLocalFile(str(REPO_ROOT / "assets" / "wallpapers" / "nuka-obsidian.jpg")).toString(),
        ),
        (
            "render-shotbar-light.png",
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
        view.rootContext().setContextProperty("shot", bridge)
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

        view.resize(540, 168)
        view.show()

        def grab() -> None:
            img = view.grabWindow()
            dest = out_dir / fname
            ok = img.save(str(dest))
            print(f"[{'OK' if ok else 'FAIL'}] {dest} ({img.width()}x{img.height()})")
            view.close()
            QTimer.singleShot(80, lambda: render_next(idx + 1))

        QTimer.singleShot(260, grab)

    QTimer.singleShot(15000, lambda: app.exit(2))
    QTimer.singleShot(120, lambda: render_next(0))
    try:
        rc = app.exec()
    finally:
        stage_path.unlink(missing_ok=True)
    return 1 if warnings else rc


if __name__ == "__main__":
    sys.exit(main())
