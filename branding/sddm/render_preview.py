#!/usr/bin/env python3
"""Offscreen Qt6/QML preview renderer for NukaOS SDDM login theme (Dark & Light, 0 QML warnings)."""

from __future__ import annotations

import os
from pathlib import Path
import sys

os.environ.setdefault("QT_QPA_PLATFORM", "offscreen")
os.environ.setdefault("QT_QUICK_BACKEND", "software")
os.environ.setdefault("QT_QUICK_CONTROLS_STYLE", "Basic")
if os.name == "nt":
    os.environ.setdefault("QT_QPA_FONTDIR", r"C:\Windows\Fonts")

from PySide6.QtCore import Property, QObject, QTimer, QUrl, Signal, Slot, Qt  # noqa: E402
from PySide6.QtGui import QFont, QFontDatabase, QGuiApplication, QStandardItem, QStandardItemModel  # noqa: E402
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
        self.attempt = (user, session_index)
        self.loginFailed.emit()

    @Slot()
    def suspend(self) -> None:
        pass

    @Slot()
    def reboot(self) -> None:
        pass

    @Slot()
    def powerOff(self) -> None:
        pass


class GreeterModel(QStandardItemModel):
    """The actual greeter supplies roles, not userNameAt/sessionNameAt methods."""

    def __init__(self, *rows):
        super().__init__()
        roles = {int(Qt.UserRole) + i: key.encode() for i, key in enumerate(("name", "realName", "icon"))}
        self.setItemRoleNames(roles)
        for row in rows:
            item = QStandardItem()
            for role, value in zip(roles, row):
                item.setData(value, role)
            self.appendRow(item)

    @Property(int, constant=True)
    def lastIndex(self) -> int:
        return 0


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

    logo = REPO_ROOT / "assets/logo"
    dark_wall = logo / "derived/obsidian-glass.jpg"
    if not dark_wall.is_file():
        raise RuntimeError("Run python assets/logo/derive-assets.py --check before previewing SDDM")
    light_wall = REPO_ROOT / "assets/wallpapers/nuka-alabaster.jpg"

    def url(path):
        return QUrl.fromLocalFile(str(path)).toString()

    variants = [
        ("render-sddm-dark.png", "dark", 1280, 720, ""),
        ("render-sddm-light.png", "light", 1280, 720, ""),
        ("render-sddm-avatar.png", "dark", 960, 540, url(light_wall)),
        ("render-sddm-compact.png", "dark", 800, 450, ""),
    ]

    warnings: list[str] = []
    keep_refs: list[object] = []

    def run_next(idx: int) -> None:
        if idx >= len(variants):
            if warnings:
                print(f"QML WARNINGS ({len(warnings)}):", file=sys.stderr)
                for w in warnings:
                    print(" ", w, file=sys.stderr)
            else:
                print("Zero QML warnings.")
            app.quit()
            return

        fname, mode, width, height, portrait = variants[idx]
        cfg = {
            "Mode": mode, "FontFamily": ui_font, "PreviewTime": "19:12", "PreviewDate": "Friday, December 18",
            "PreviewBackground": url(dark_wall if mode == "dark" else light_wall),
            "GlassGaussian": url(REPO_ROOT / "assets/wallpapers/glass" / ("obsidian" if mode == "dark" else "alabaster") / "gaussian.jpg"),
            "FlatLogoDark": url(logo / "nuka-logo-flat-dark.svg"),
            "FlatLogoLight": url(logo / "nuka-logo-flat-light.svg"),
        }
        sddm = MockSddm()
        users = GreeterModel(("uka", "", portrait), ("test", "Second User", ""))
        sessions = GreeterModel(("Hyprland",), ("Gamescope",))
        view = QQuickView()
        keep_refs.append((sddm, users, sessions, view))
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
                warnings.append(err.toString())
            run_next(idx + 1)
            return

        view.resize(width, height)
        view.show()

        def capture() -> None:
            img = view.grabWindow()
            dest = out_dir / fname
            ok = img.save(str(dest))
            print(f"[{'OK' if ok else 'FAIL'}] {dest} ({img.width()}x{img.height()})")
            root = view.rootObject()
            password = root.findChild(QObject, "password")
            password.setProperty("text", "fixture")
            root.selectNextUser()
            if root.property("username") != "test" or password.property("text"):
                warnings.append("User switch did not clear credentials or update login name")
            root.setProperty("sessionIndex", 1)
            password.setProperty("text", "fixture")
            root.login()
            if getattr(sddm, "attempt", None) != ("test", 1) or password.property("text") or root.property("submitting"):
                warnings.append("Incorrect session selection or login failure handling")
            if not ok:
                warnings.append(f"Image save failed for {dest}")
            view.close()
            run_next(idx + 1)

        QTimer.singleShot(260, capture)

    run_next(0)
    rc = app.exec()
    return 1 if warnings else rc


if __name__ == "__main__":
    sys.exit(main())
