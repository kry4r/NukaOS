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

from PySide6.QtCore import Property, QObject, QTimer, QUrl, Signal, Slot  # noqa: E402
from PySide6.QtGui import QFont, QFontDatabase, QGuiApplication  # noqa: E402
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

    wp_dark = REPO_ROOT / "assets" / "wallpapers" / "nuka-obsidian.jpg"
    wp_light = REPO_ROOT / "assets" / "wallpapers" / "nuka-alabaster.jpg"
    glass_dark = REPO_ROOT / "assets" / "wallpapers" / "glass" / "obsidian"
    glass_light = REPO_ROOT / "assets" / "wallpapers" / "glass" / "alabaster"
    av_dark = REPO_ROOT / "assets" / "logo" / "nuka-avatar-dark.png"
    av_light = REPO_ROOT / "assets" / "logo" / "nuka-avatar-light.png"
    flat_dark = REPO_ROOT / "assets" / "logo" / "nuka-logo-flat-dark.svg"
    flat_light = REPO_ROOT / "assets" / "logo" / "nuka-logo-flat-light.svg"

    variants = [
        (
            "render-sddm-dark.png",
            {
                "Mode": "dark",
                "BgStart": "#09090D",
                "BgMid": "#111117",
                "BgEnd": "#191922",
                "TextPrimary": "#F2F2F6",
                "TextMuted": "#9697A6",
                "RadiusLg": 16,
                "FontFamily": ui_font,
                "Background": QUrl.fromLocalFile(str(wp_dark)).toString(),
                "ProgressiveBackground": QUrl.fromLocalFile(str(glass_dark / "progressive-bottom.jpg")).toString(),
                "GlassMip4": QUrl.fromLocalFile(str(glass_dark / "mip4.jpg")).toString(),
                "GlassMip8": QUrl.fromLocalFile(str(glass_dark / "mip8.jpg")).toString(),
                "GlassMip16": QUrl.fromLocalFile(str(glass_dark / "mip16.jpg")).toString(),
                "GlassGaussian": QUrl.fromLocalFile(str(glass_dark / "gaussian.jpg")).toString(),
                "LogoDark": QUrl.fromLocalFile(str(av_dark)).toString(),
                "LogoLight": QUrl.fromLocalFile(str(av_light)).toString(),
                "FlatLogoDark": QUrl.fromLocalFile(str(flat_dark)).toString(),
                "FlatLogoLight": QUrl.fromLocalFile(str(flat_light)).toString(),
                "PreviewTime": "19:12",
                "PreviewDate": "Friday, December 18",
                "PreviewPassword": "",
            },
        ),
        (
            "render-sddm-light.png",
            {
                "Mode": "light",
                "BgStart": "#F6F5F1",
                "BgMid": "#EFECE6",
                "BgEnd": "#E6E2D9",
                "TextPrimary": "#18181E",
                "TextMuted": "#6B6A76",
                "RadiusLg": 16,
                "FontFamily": ui_font,
                "Background": QUrl.fromLocalFile(str(wp_light)).toString(),
                "ProgressiveBackground": QUrl.fromLocalFile(str(glass_light / "progressive-bottom.jpg")).toString(),
                "GlassMip4": QUrl.fromLocalFile(str(glass_light / "mip4.jpg")).toString(),
                "GlassMip8": QUrl.fromLocalFile(str(glass_light / "mip8.jpg")).toString(),
                "GlassMip16": QUrl.fromLocalFile(str(glass_light / "mip16.jpg")).toString(),
                "GlassGaussian": QUrl.fromLocalFile(str(glass_light / "gaussian.jpg")).toString(),
                "LogoDark": QUrl.fromLocalFile(str(av_dark)).toString(),
                "LogoLight": QUrl.fromLocalFile(str(av_light)).toString(),
                "FlatLogoDark": QUrl.fromLocalFile(str(flat_dark)).toString(),
                "FlatLogoLight": QUrl.fromLocalFile(str(flat_light)).toString(),
                "PreviewTime": "19:12",
                "PreviewDate": "Friday, December 18",
                "PreviewPassword": "",
            },
        ),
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

        fname, cfg = variants[idx]
        sddm = MockSddm()
        users = MockUserModel()
        sessions = MockSessionModel()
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

        view.resize(1280, 720)
        view.show()

        def capture() -> None:
            img = view.grabWindow()
            dest = out_dir / fname
            ok = img.save(str(dest))
            print(f"[{'OK' if ok else 'FAIL'}] {dest} ({img.width()}x{img.height()})")
            view.close()
            run_next(idx + 1)

        QTimer.singleShot(260, capture)

    run_next(0)
    rc = app.exec()
    return 1 if warnings else rc


if __name__ == "__main__":
    sys.exit(main())
