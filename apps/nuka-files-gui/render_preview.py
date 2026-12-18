#!/usr/bin/env python3
"""Render offscreen 1280x720 PNG screenshots of the NukaOS Arke-modeled File Manager.

Runs under `QT_QPA_PLATFORM=offscreen` + `QT_QUICK_BACKEND=software` to exercise the
exact software rasterizer used in headless/VM verification and fails on any QML warning.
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
    spec = importlib.util.spec_from_file_location("nuka_files_gui", SCRIPT_DIR / "nuka-files-gui.py")
    assert spec is not None and spec.loader is not None
    mod = importlib.util.module_from_spec(spec)
    sys.modules[spec.name] = mod
    spec.loader.exec_module(mod)
    return mod


def main() -> int:
    parser = argparse.ArgumentParser(description="Render Nuka Files offscreen PNG previews")
    parser.add_argument("out_dir", nargs="?", default=None, help="Output directory for PNG renders")
    parser.add_argument("--theme", choices=["dark", "light", "both"], default="both", help="Theme polarity to capture")
    parser.add_argument("--lang", default="en", help="UI language (en|zh)")
    args, qt_args = parser.parse_known_args()

    out_dir = Path(args.out_dir) if args.out_dir else (REPO_ROOT / "docs" / "design" / "desktop" / "renders")
    out_dir.mkdir(parents=True, exist_ok=True)

    gui_mod = _load_gui_module()
    app = QGuiApplication([sys.argv[0], *qt_args])

    initial_theme = "light" if args.theme == "light" else "dark"
    bridge = gui_mod.FilesBridge(
        initial_dir=REPO_ROOT,
        theme_override=initial_theme,
        lang_override=args.lang,
        watch_config=False,
    )
    app.setFont(QFont(bridge.uiFont, 10))

    # Populate realistic real-repo open tabs so the Arke sidebar tabs look authentic
    crates_dir = REPO_ROOT / "crates"
    theme_dir = REPO_ROOT / "theme"
    if crates_dir.is_dir():
        bridge.addTab(str(crates_dir))
    if theme_dir.is_dir():
        bridge.addTab(str(theme_dir))
    bridge.switchTab(0)

    # Seed one back-history entry so Back button state is demonstrable without changing cwd
    if crates_dir.is_dir():
        bridge._current_left_pane().history_back.append(crates_dir.resolve())
        bridge.workspaceChanged.emit()

    cargo_toml = (REPO_ROOT / "Cargo.toml").resolve()
    nuka_files_dir = (crates_dir / "nuka-files").resolve()

    engine = QQmlApplicationEngine()
    warnings: list[str] = []
    engine.warnings.connect(lambda ws: warnings.extend(w.toString() for w in ws))
    engine.rootContext().setContextProperty("files", bridge)
    engine.load(QUrl.fromLocalFile(str(SCRIPT_DIR / "qml" / "Main.qml")))

    if not engine.rootObjects():
        print("ERROR: Main.qml produced no root objects", file=sys.stderr)
        for w in warnings:
            print("  QML warning:", w, file=sys.stderr)
        return 1

    win = engine.rootObjects()[0]
    win.setWidth(1280)
    win.setHeight(720)
    win.show()

    def setup_dark_single() -> None:
        bridge.setThemeMode("dark")
        bridge.setDualPane(False)
        bridge.setShowPreview(True)
        bridge.switchTab(0)
        if cargo_toml.is_file():
            bridge.selectRow(0, str(cargo_toml))

    def setup_light_single() -> None:
        bridge.setThemeMode("light")
        bridge.setDualPane(False)
        bridge.setShowPreview(True)
        bridge.switchTab(0)
        if cargo_toml.is_file():
            bridge.selectRow(0, str(cargo_toml))

    def setup_dual_pane() -> None:
        bridge.setThemeMode("dark")
        bridge.switchTab(0)
        bridge.setDualPane(True)
        bridge.setShowPreview(False)
        if crates_dir.is_dir():
            bridge.selectRow(0, str(crates_dir.resolve()))
            bridge.navigatePaneTo(1, str(crates_dir.resolve()))
        if nuka_files_dir.is_dir():
            bridge.selectRow(1, str(nuka_files_dir))

    if args.theme == "dark":
        shots = [
            ("render-files-dark.png", setup_dark_single),
            ("render-files-dual.png", setup_dual_pane),
        ]
    elif args.theme == "light":
        shots = [
            ("render-files-light.png", setup_light_single),
        ]
    else:
        shots = [
            ("render-files-dark.png", setup_dark_single),
            ("render-files-light.png", setup_light_single),
            ("render-files-dual.png", setup_dual_pane),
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

        fname, setup_fn = shots[i]
        setup_fn()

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

        QTimer.singleShot(220, grab)

    QTimer.singleShot(15000, lambda: app.exit(2))
    QTimer.singleShot(250, capture_next)
    rc = app.exec()
    return 1 if warnings else rc


if __name__ == "__main__":
    sys.exit(main())
