#!/usr/bin/env python3
"""Offscreen Qt6/QML preview renderer for NukaOS SDDM login theme.

Mocks SDDM's runtime context properties (`config`, `sddm`, `userModel`, `sessionModel`, `keyboard`)
so `branding/sddm/Main.qml` can be rendered and compared visually against `docs/design/desktop/04-sddm-login.jpg`.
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

from PySide6.QtCore import Property, QObject, QTimer, QUrl, Signal, Slot  # noqa: E402
from PySide6.QtGui import QFont, QFontDatabase, QGuiApplication  # noqa: E402
from PySide6.QtQml import QQmlApplicationEngine  # noqa: E402
from PySide6.QtQuick import QQuickView  # noqa: E402

SDDM_DIR = Path(__file__).resolve().parent
REPO_ROOT = SDDM_DIR.parent.parent


class MockSddm(QObject):
    loginFailed = Signal()
    loginSucceeded = Signal()

    @Property(bool, constant=True)
    def canSuspend(self) -> bool:
        return True

    @Property(bool, constant=True)
    def canReboot(self) -> bool:
        return True

    @Property(bool, constant=True)
    def canPowerOff(self) -> bool:
        return True

    @Slot(str, str, int)
    def login(self, user: str, password: str, session_index: int) -> None:
        self.loginSucceeded.emit()

    @Slot()
    def suspend(self) -> None:
        pass

    @Slot()
    def reboot(self) -> None:
        pass

    @Slot()
    def powerOff(self) -> None:
        pass


class MockUserModel(QObject):
    @Property(int, constant=True)
    def lastIndex(self) -> int:
        return 0

    @Slot(int, result=str)
    def userNameAt(self, idx: int) -> str:
        return "uka"


class MockSessionModel(QObject):
    @Property(int, constant=True)
    def lastIndex(self) -> int:
        return 0

    @Slot(int, result=str)
    def sessionNameAt(self, idx: int) -> str:
        return "Hyprland"


def _resolve_ui_font() -> str:
    if os.name == "nt":
        win_fonts = Path(os.environ.get("WINDIR", r"C:\Windows")) / "Fonts"
        for ttf in ("segoeuil.ttf", "segoeui.ttf", "seguisb.ttf", "msyh.ttc"):
            p = win_fonts / ttf
            if p.exists():
                QFontDatabase.addApplicationFont(str(p))
    available = set(QFontDatabase.families())
    return next((f for f in ("Inter", "Segoe UI", "Arial") if f in available), "Sans Serif")


def main() -> int:
    out_dir = Path(sys.argv[1]) if len(sys.argv) > 1 else (REPO_ROOT / "docs" / "design" / "desktop" / "renders")
    out_dir.mkdir(parents=True, exist_ok=True)

    app = QGuiApplication(sys.argv)
    ui_font = _resolve_ui_font()
    app.setFont(QFont(ui_font, 10))

    wallpaper_path = REPO_ROOT / "installer-gui" / "assets" / "wallpaper-obsidian-gold.jpg"
    logo_dark_path = REPO_ROOT / "assets" / "logo" / "nuka-logo-3d-dark.png"
    logo_light_path = REPO_ROOT / "assets" / "logo" / "nuka-logo-3d-light.png"
    flat_dark_path = REPO_ROOT / "assets" / "logo" / "nuka-logo-flat-dark.svg"
    flat_light_path = REPO_ROOT / "assets" / "logo" / "nuka-logo-flat-light.svg"

    cfg = {
        "Mode": "dark",
        "BgStart": "#08080A",
        "BgMid": "#121217",
        "BgEnd": "#1C1C23",
        "Surface0": "#0B0B0F",
        "Surface1": "#121217",
        "GoldPrimary": "#D4AF37",
        "GoldHigh": "#F1D882",
        "TextPrimary": "#F2F2F4",
        "TextMuted": "#8E8E9C",
        "RadiusLg": 12,
        "FontFamily": ui_font,
        "Background": QUrl.fromLocalFile(str(wallpaper_path)).toString(),
        "LogoDark": QUrl.fromLocalFile(str(logo_dark_path)).toString(),
        "LogoLight": QUrl.fromLocalFile(str(logo_light_path)).toString(),
        "FlatLogoDark": QUrl.fromLocalFile(str(flat_dark_path)).toString(),
        "FlatLogoLight": QUrl.fromLocalFile(str(flat_light_path)).toString(),
        "PreviewTime": "13:18",
        "PreviewDate": "Friday, December 18",
        "PreviewPassword": "password",
    }

    sddm = MockSddm()
    users = MockUserModel()
    sessions = MockSessionModel()

    view = QQuickView()
    warnings: list[str] = []
    view.engine().warnings.connect(lambda ws: warnings.extend(w.toString() for w in ws))
    ctx = view.rootContext()
    ctx.setContextProperty("config", cfg)
    ctx.setContextProperty("sddm", sddm)
    ctx.setContextProperty("userModel", users)
    ctx.setContextProperty("sessionModel", sessions)

    view.setResizeMode(QQuickView.ResizeMode.SizeRootObjectToView)
    view.setSource(QUrl.fromLocalFile(str(SDDM_DIR / "Main.qml")))
    if view.status() == QQuickView.Status.Error:
        for err in view.errors():
            print("QML ERROR:", err.toString(), file=sys.stderr)
        return 1

    view.resize(1280, 720)
    view.show()

    def capture() -> None:
        img = view.grabWindow()
        dest = out_dir / "render-sddm.png"
        ok = img.save(str(dest))
        print(f"[{'OK' if ok else 'FAIL'}] {dest} ({img.width()}x{img.height()})")
        if warnings:
            print(f"QML WARNINGS ({len(warnings)}):", file=sys.stderr)
            for w in warnings:
                print(" ", w, file=sys.stderr)
        else:
            print("Zero QML warnings.")
        app.quit()

    QTimer.singleShot(260, capture)
    rc = app.exec()
    return 1 if warnings else rc


if __name__ == "__main__":
    sys.exit(main())
