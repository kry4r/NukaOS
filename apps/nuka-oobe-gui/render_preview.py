#!/usr/bin/env python3
"""Render offscreen 1280x720 PNG previews of NukaOS OOBE Welcome Wizard views.

Uses `QT_QPA_PLATFORM=offscreen` + `QT_QUICK_BACKEND=software` with zero QML
warnings and writes:
  - docs/design/desktop/renders/render-oobe-dark.png (Step 1 Obsidian Dark)
  - docs/design/desktop/renders/render-oobe-light.png (Step 1 Alabaster Light)
  - docs/design/desktop/renders/render-oobe-step1.png (Step 1 Theme)
  - docs/design/desktop/renders/render-oobe-step2.png (Step 2 Proxy)
  - docs/design/desktop/renders/render-oobe-step3.png (Step 3 Ready)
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
from PySide6.QtQuick import QQuickWindow  # noqa: E402

SCRIPT_DIR = Path(__file__).resolve().parent
REPO_ROOT = SCRIPT_DIR.parent.parent


def _load_gui_module():
    spec = importlib.util.spec_from_file_location("nuka_oobe_gui", SCRIPT_DIR / "nuka-oobe-gui.py")
    assert spec is not None and spec.loader is not None
    mod = importlib.util.module_from_spec(spec)
    sys.modules[spec.name] = mod
    spec.loader.exec_module(mod)
    return mod


def main() -> int:
    parser = argparse.ArgumentParser(description="Render Nuka OOBE offscreen PNG previews")
    parser.add_argument("out_dir", nargs="?", default=None, help="Output directory for PNG renders")
    parser.add_argument("--theme", choices=["dark", "light", "both"], default="both", help="Theme polarity to capture")
    parser.add_argument("--lang", default="en", help="UI language (en|zh)")
    args, qt_args = parser.parse_known_args()

    out_dir = (
        Path(args.out_dir)
        if args.out_dir
        else (REPO_ROOT / "docs" / "design" / "desktop" / "renders")
    )
    out_dir.mkdir(parents=True, exist_ok=True)

    gui_mod = _load_gui_module()
    app = QGuiApplication([sys.argv[0], *qt_args])

    initial_theme = "light" if args.theme == "light" else "dark"
    bridge = gui_mod.OobeBridge(
        preview_mode=True,
        theme_override=initial_theme,
        lang_override=args.lang,
        watch_config=False,
    )
    app.setFont(QFont(bridge.uiFont, 10))

    engine = QQmlApplicationEngine()
    warnings: list[str] = []
    engine.warnings.connect(lambda ws: warnings.extend(w.toString() for w in ws))
    engine.rootContext().setContextProperty("oobeBridge", bridge)
    engine.load(QUrl.fromLocalFile(str(SCRIPT_DIR / "qml" / "Main.qml")))

    if not engine.rootObjects():
        print("ERROR: Main.qml produced no root objects", file=sys.stderr)
        for w in warnings:
            print("  QML warning:", w, file=sys.stderr)
        bridge.cleanup()
        return 1

    win = engine.rootObjects()[0]
    win.setProperty("previewBackdrop", True)
    win.setWidth(1280)
    win.setHeight(720)
    win.show()

    if args.theme == "dark":
        shots = [
            ("render-oobe-dark.png", 1, "dark"),
            ("render-oobe-step1.png", 1, "dark"),
            ("render-oobe-step2.png", 2, "dark"),
            ("render-oobe-step3.png", 3, "dark"),
        ]
    elif args.theme == "light":
        shots = [
            ("render-oobe-light.png", 1, "light"),
        ]
    else:
        shots = [
            ("render-oobe-dark.png", 1, "dark"),
            ("render-oobe-light.png", 1, "light"),
            ("render-oobe-step1.png", 1, "dark"),
            ("render-oobe-step2.png", 2, "dark"),
            ("render-oobe-step3.png", 3, "dark"),
        ]
    state = {"idx": 0}

    def capture_next() -> None:
        i = state["idx"]
        if i >= len(shots):
            if warnings:
                print(f"QML WARNINGS ({len(warnings)}):", file=sys.stderr)
                for w in warnings:
                    print(" ", w, file=sys.stderr)
            else:
                print("Zero QML warnings.")
            app.quit()
            return

        fname, step_num, theme_mode = shots[i]
        bridge.setThemeMode(theme_mode)
        bridge.setCurrentStep(step_num)

        def grab() -> None:
            try:
                assert isinstance(win, QQuickWindow)
                img = win.grabWindow()
                dest = out_dir / fname
                ok = img.save(str(dest))
                print(f"[{'OK' if ok else 'FAIL'}] {dest} ({img.width()}x{img.height()})")
                state["idx"] += 1
                QTimer.singleShot(80, capture_next)
            except Exception as exc:  # noqa: BLE001
                print(f"ERROR grabbing {fname}: {exc}", file=sys.stderr)
                app.exit(1)

        QTimer.singleShot(240, grab)

    QTimer.singleShot(20000, lambda: app.exit(2))
    QTimer.singleShot(250, capture_next)
    rc = app.exec()
    bridge.cleanup()
    return 1 if warnings else rc


if __name__ == "__main__":
    sys.exit(main())
