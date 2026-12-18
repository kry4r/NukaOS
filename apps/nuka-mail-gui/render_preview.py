#!/usr/bin/env python3
"""Render offscreen PNG screenshots of Nuka Mail QML views.

Runs under `QT_QPA_PLATFORM=offscreen` + `QT_QUICK_BACKEND=software` with zero
QML warnings, matching the software rasterizer safety target.
"""

from __future__ import annotations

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


def _load_gui_module():
    spec = importlib.util.spec_from_file_location("nuka_mail_gui", SCRIPT_DIR / "nuka-mail-gui.py")
    assert spec is not None and spec.loader is not None
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def main() -> int:
    default_out = SCRIPT_DIR.parent.parent / "docs" / "design" / "desktop" / "renders"
    out_dir = Path(sys.argv[1]) if len(sys.argv) > 1 else default_out
    out_dir.mkdir(parents=True, exist_ok=True)

    gui_mod = _load_gui_module()
    app = QGuiApplication(sys.argv)

    bridge = gui_mod.MailBridge(preview_mode=True)
    app.setFont(QFont(bridge.uiFont, 10))

    engine = QQmlApplicationEngine()
    warnings: list[str] = []
    engine.warnings.connect(lambda ws: warnings.extend(w.toString() for w in ws))
    engine.rootContext().setContextProperty("mail", bridge)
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

    def _setup_dark() -> None:
        win.setProperty("showAddAccountModal", False)
        win.setProperty("showComposeModal", False)
        win.setProperty("privacyCollapsed", False)
        bridge.selectAccount("unified")
        bridge.selectFolder("inbox")
        bridge.selectMessage("msg-arch-review")
        bridge.runPrivacyAi("msg-arch-review")

    def _setup_add_account() -> None:
        win.setProperty("showComposeModal", False)
        win.setProperty("presetCategory", "All")
        win.setProperty("addDisplayName", "Nuka Dev")
        win.setProperty("addPassword", "nuka-app-pass-163")
        win.setProperty("addPasswordVisible", False)
        # Exercise live email-domain auto-inference for NetEase 163 (RFC 2971 ID + GB18030)
        win.updateEmailInference("dev@163.com")
        win.setProperty("showAddAccountModal", True)

    shots = [
        ("render-mail-dark.png", _setup_dark),
        ("render-mail-add-account.png", _setup_add_account),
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

        QTimer.singleShot(200, grab)

    QTimer.singleShot(15000, lambda: app.exit(2))
    QTimer.singleShot(250, capture_next)
    rc = app.exec()
    return 1 if warnings else rc


if __name__ == "__main__":
    sys.exit(main())
