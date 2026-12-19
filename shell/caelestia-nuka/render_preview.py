#!/usr/bin/env python3
"""Offscreen Qt6/QML real render harness for the NukaOS v2.0 Unified HUD.

Renders:
  1. Existing 1280x400 Top Bar + ProxyPopup previews:
       - docs/design/desktop/renders/render-bar-dark.png
       - docs/design/desktop/renders/render-bar-light.png
  2. Full 1280x720 Unified Liquid Frosted Glass HUD previews (Top Bar +
     expanded Control Center + Notification Toast + bottom-center Capsule OSD):
       - docs/design/v2-hud/renders/render-hud-dark.png
       - docs/design/v2-hud/renders/render-hud-light.png
  3. Headless zero-warning compile & layout verification for NotificationDrawer.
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

BAR_HARNESS_QML = """\
import QtQuick
import "components"

Rectangle {
    id: stage
    width: 1280
    height: 400
    color: previewCfg.isDark ? "#08080A" : "#F5F5F7"

    Image {
        anchors.fill: parent
        source: previewCfg.wallpaperUrl
        fillMode: Image.PreserveAspectCrop
        smooth: true
    }

    Rectangle {
        anchors.fill: parent
        color: previewCfg.isDark ? Qt.rgba(0.03, 0.03, 0.04, 0.25) : Qt.rgba(0.96, 0.96, 0.98, 0.12)
    }

    BarContent {
        id: bar
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.topMargin: 8
        anchors.leftMargin: 12
        anchors.rightMargin: 12
        isDark: previewCfg.isDark
        fontFamily: previewCfg.uiFont
        logoUrl: previewCfg.logoUrl
        activeWorkspace: 1
        clockText: "Fri Dec 18 · 14:10"
        proxyConnected: true
        proxyMode: "Rule"
        proxyLatencyMs: 38
        proxyPopupOpen: true
        notificationCount: 1
        hasBattery: true
        batteryPercent: 94
        glassMip4Url: previewCfg.mip4Url
        glassMip8Url: previewCfg.mip8Url
        glassMip16Url: previewCfg.mip16Url
        glassStageWidth: stage.width
        glassStageHeight: stage.height
        glassOffsetX: 12
        glassOffsetY: 8
    }

    NukaSdfShadow {
        x: pop.x - spread
        y: pop.y - spread + 6
        targetWidth: pop.width
        targetHeight: pop.height
        radius: 10
        spread: 20
        shadowColor: previewCfg.isDark ? "#040408" : "#12121A"
        shadowOpacity: previewCfg.isDark ? 0.40 : 0.13
    }

    ProxyPopup {
        id: pop
        anchors.top: bar.bottom
        anchors.topMargin: 8
        anchors.right: parent.right
        anchors.rightMargin: 44
        isDark: previewCfg.isDark
        goldPrimary: previewCfg.isDark ? "#D4AF37" : "#9C7614"
        textPrimary: previewCfg.isDark ? "#F2F2F4" : "#121216"
        textMuted: previewCfg.isDark ? "#8A8A98" : "#575763"
        fontFamily: previewCfg.uiFont
        monoFont: previewCfg.monoFont
        glassMip4Url: previewCfg.mip4Url
        glassMip8Url: previewCfg.mip8Url
        glassMip16Url: previewCfg.mip16Url
        glassStageWidth: stage.width
        glassStageHeight: stage.height
        glassOffsetX: stage.width - 44 - width
        glassOffsetY: 44
        connected: true
        currentMode: "Rule"
        activeGroup: "Proxy"
        groupOrder: ["Proxy", "Auto", "Streaming", "Gaming"]
        groupSelections: ({
            "Proxy": "HK-IEPL-01",
            "Auto": "JP-Tokyo-02",
            "Streaming": "SG-BGP-01",
            "Gaming": "KR-Seoul-01"
        })
        nodes: [
            { name: "HK-IEPL-01", delay: 38, proxy_type: "VLESS" },
            { name: "JP-Tokyo-02", delay: 52, proxy_type: "HY2" },
            { name: "SG-BGP-01", delay: 64, proxy_type: "Trojan" },
            { name: "US-West-01", delay: 148, proxy_type: "VLESS" },
            { name: "Auto", delay: 42, proxy_type: "URLTest" },
            { name: "DIRECT", delay: 0, tag: "Local" }
        ]
    }
}
"""

HUD_HARNESS_QML = """\
import QtQuick
import "components"

Rectangle {
    id: stage
    width: 1280
    height: 720
    color: previewCfg.isDark ? "#08080A" : "#F5F5F7"

    Image {
        anchors.fill: parent
        source: previewCfg.wallpaperUrl
        fillMode: Image.PreserveAspectCrop
        smooth: true
    }

    Rectangle {
        anchors.fill: parent
        color: previewCfg.isDark ? Qt.rgba(0.03, 0.03, 0.04, 0.22) : Qt.rgba(0.96, 0.96, 0.98, 0.10)
    }

    BarContent {
        id: bar
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.topMargin: 8
        anchors.leftMargin: 12
        anchors.rightMargin: 12
        isDark: previewCfg.isDark
        fontFamily: previewCfg.uiFont
        logoUrl: previewCfg.logoUrl
        activeWorkspace: 1
        clockText: "Fri Dec 18 · 10:42"
        proxyConnected: true
        proxyMode: "Rule"
        proxyLatencyMs: 38
        controlCenterOpen: true
        notificationCount: 2
        hasBattery: true
        batteryPercent: 94
        glassMip4Url: previewCfg.mip4Url
        glassMip8Url: previewCfg.mip8Url
        glassMip16Url: previewCfg.mip16Url
        glassStageWidth: stage.width
        glassStageHeight: stage.height
        glassOffsetX: 12
        glassOffsetY: 8
    }

    NukaSdfShadow {
        x: cc.x - spread
        y: cc.y - spread + 6
        targetWidth: cc.width
        targetHeight: cc.height
        radius: 12
        spread: 20
        shadowColor: previewCfg.isDark ? "#040408" : "#12121A"
        shadowOpacity: previewCfg.isDark ? 0.40 : 0.13
    }

    ControlCenter {
        id: cc
        anchors.top: bar.bottom
        anchors.topMargin: 10
        anchors.right: parent.right
        anchors.rightMargin: 12
        isDark: previewCfg.isDark
        lang: "en"
        fontFamily: previewCfg.uiFont
        monoFont: previewCfg.monoFont
        goldPrimary: previewCfg.isDark ? "#D4AF37" : "#9C7614"
        textPrimary: previewCfg.isDark ? "#F2F2F4" : "#121216"
        textMuted: previewCfg.isDark ? "#A2A2B0" : "#575763"
        glassMip4Url: previewCfg.mip4Url
        glassMip8Url: previewCfg.mip8Url
        glassMip16Url: previewCfg.mip16Url
        glassStageWidth: stage.width
        glassStageHeight: stage.height
        glassOffsetX: stage.width - 12 - width
        glassOffsetY: 46
        proxyConnected: true
        proxyMode: "Rule"
        mcpActive: true
        aiStatus: "ACP Ready"
        schedulerProfile: "Auto"
        wifiEnabled: true
        bluetoothEnabled: true
        dndActive: false
        volumePercent: 72
        brightnessPercent: 85
    }

    NukaSdfShadow {
        x: toast.x - spread
        y: toast.y - spread + 5
        targetWidth: toast.width
        targetHeight: toast.height
        radius: 10
        spread: 18
        shadowColor: previewCfg.isDark ? "#040408" : "#12121A"
        shadowOpacity: previewCfg.isDark ? 0.36 : 0.12
    }

    NotificationToast {
        id: toast
        anchors.top: cc.bottom
        anchors.topMargin: 10
        anchors.right: parent.right
        anchors.rightMargin: 12
        isDark: previewCfg.isDark
        lang: "en"
        fontFamily: previewCfg.uiFont
        monoFont: previewCfg.monoFont
        goldPrimary: previewCfg.isDark ? "#D4AF37" : "#9C7614"
        textPrimary: previewCfg.isDark ? "#F2F2F4" : "#121216"
        textMuted: previewCfg.isDark ? "#8A8A98" : "#575763"
        notificationId: "preview-1"
        summary: "System Health · NetworkManager"
        body: "Service restarted automatically"
        severity: "normal"
        actionLabel: "Ask AI"
        actionKey: "ask-ai"
        glassMip4Url: previewCfg.mip4Url
        glassMip8Url: previewCfg.mip8Url
        glassMip16Url: previewCfg.mip16Url
        glassStageWidth: stage.width
        glassStageHeight: stage.height
        glassOffsetX: stage.width - 12 - width
        glassOffsetY: cc.y + cc.height + 10
    }

    NukaSdfShadow {
        x: osdCap.x - spread
        y: osdCap.y - spread + 5
        targetWidth: osdCap.width
        targetHeight: osdCap.height
        radius: 10
        spread: 18
        shadowColor: previewCfg.isDark ? "#040408" : "#12121A"
        shadowOpacity: previewCfg.isDark ? 0.38 : 0.13
    }

    OsdCapsule {
        id: osdCap
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 30
        isDark: previewCfg.isDark
        fontFamily: previewCfg.uiFont
        monoFont: previewCfg.monoFont
        goldPrimary: previewCfg.isDark ? "#D4AF37" : "#9C7614"
        textPrimary: previewCfg.isDark ? "#F2F2F4" : "#121216"
        textMuted: previewCfg.isDark ? "#A2A2B0" : "#575763"
        glassMip4Url: previewCfg.mip4Url
        glassMip8Url: previewCfg.mip8Url
        glassMip16Url: previewCfg.mip16Url
        glassStageWidth: stage.width
        glassStageHeight: stage.height
        glassOffsetX: (stage.width - width) * 0.5
        glassOffsetY: stage.height - 30 - height
        kind: "volume"
        value: 72
        showBar: true
    }
}
"""

DRAWER_CHECK_QML = """\
import QtQuick
import "components"

Rectangle {
    width: 400
    height: 460
    color: previewCfg.isDark ? "#08080A" : "#F5F5F7"

    NotificationDrawer {
        anchors.centerIn: parent
        isDark: previewCfg.isDark
        lang: "en"
        fontFamily: previewCfg.uiFont
        monoFont: previewCfg.monoFont
        notifications: [
            { id: "1", summary: "System Health · NetworkManager", body: "Service restarted automatically", severity: "normal", actionLabel: "Ask AI", actionKey: "ask-ai", time: "10:42" },
            { id: "2", summary: "Snapper Snapshot", body: "Pre-update snapshot #48 created", severity: "ok", actionLabel: "", actionKey: "", time: "10:38" },
            { id: "3", summary: "Thermal Guard", body: "CPU package reached 92C", severity: "critical", actionLabel: "Ask AI", actionKey: "ask-ai", time: "10:31" }
        ]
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
    desktop_out_dir = Path(sys.argv[1]) if len(sys.argv) > 1 else (REPO_ROOT / "docs" / "design" / "desktop" / "renders")
    hud_out_dir = REPO_ROOT / "docs" / "design" / "v2-hud" / "renders"
    desktop_out_dir.mkdir(parents=True, exist_ok=True)
    hud_out_dir.mkdir(parents=True, exist_ok=True)

    app = QGuiApplication(sys.argv)
    ui_font, mono_font = _resolve_fonts()
    app.setFont(QFont(ui_font, 10))

    bar_harness = SHELL_DIR / "_preview_bar_harness.qml"
    hud_harness = SHELL_DIR / "_preview_hud_harness.qml"
    drawer_harness = SHELL_DIR / "_preview_drawer_check.qml"
    bar_harness.write_text(BAR_HARNESS_QML, encoding="utf-8", newline="\n")
    hud_harness.write_text(HUD_HARNESS_QML, encoding="utf-8", newline="\n")
    drawer_harness.write_text(DRAWER_CHECK_QML, encoding="utf-8", newline="\n")

    glass_dark = REPO_ROOT / "assets" / "wallpapers" / "glass" / "obsidian"
    glass_light = REPO_ROOT / "assets" / "wallpapers" / "glass" / "alabaster"
    dark_cfg = {
        "isDark": True,
        "uiFont": ui_font,
        "monoFont": mono_font,
        "wallpaperUrl": QUrl.fromLocalFile(str(REPO_ROOT / "assets" / "wallpapers" / "nuka-obsidian.jpg")).toString(),
        "mip4Url": QUrl.fromLocalFile(str(glass_dark / "mip4.jpg")).toString(),
        "mip8Url": QUrl.fromLocalFile(str(glass_dark / "mip8.jpg")).toString(),
        "mip16Url": QUrl.fromLocalFile(str(glass_dark / "mip16.jpg")).toString(),
        "logoUrl": QUrl.fromLocalFile(str(REPO_ROOT / "assets" / "logo" / "nuka-logo-flat-dark.svg")).toString(),
    }
    light_cfg = {
        "isDark": False,
        "uiFont": ui_font,
        "monoFont": mono_font,
        "wallpaperUrl": QUrl.fromLocalFile(str(REPO_ROOT / "assets" / "wallpapers" / "nuka-alabaster.jpg")).toString(),
        "mip4Url": QUrl.fromLocalFile(str(glass_light / "mip4.jpg")).toString(),
        "mip8Url": QUrl.fromLocalFile(str(glass_light / "mip8.jpg")).toString(),
        "mip16Url": QUrl.fromLocalFile(str(glass_light / "mip16.jpg")).toString(),
        "logoUrl": QUrl.fromLocalFile(str(REPO_ROOT / "assets" / "logo" / "nuka-logo-flat-light.svg")).toString(),
    }

    jobs: list[tuple[Path | None, Path, int, int, dict]] = [
        (desktop_out_dir / "render-bar-dark.png", bar_harness, 1280, 400, dark_cfg),
        (desktop_out_dir / "render-bar-light.png", bar_harness, 1280, 400, light_cfg),
        (hud_out_dir / "render-hud-dark.png", hud_harness, 1280, 720, dark_cfg),
        (hud_out_dir / "render-hud-light.png", hud_harness, 1280, 720, light_cfg),
        (None, drawer_harness, 400, 460, dark_cfg),
        (None, drawer_harness, 400, 460, light_cfg),
    ]

    warnings: list[str] = []

    def cleanup() -> None:
        for p in (bar_harness, hud_harness, drawer_harness):
            p.unlink(missing_ok=True)

    def render_next(idx: int) -> None:
        if idx >= len(jobs):
            if warnings:
                print(f"QML WARNINGS ({len(warnings)}):", file=sys.stderr)
                for w in warnings:
                    print(" ", w, file=sys.stderr)
            else:
                print("Zero QML warnings.")
            cleanup()
            app.quit()
            return

        dest, qml_path, width, height, cfg = jobs[idx]
        view = QQuickView()
        view.engine().warnings.connect(lambda ws: warnings.extend(w.toString() for w in ws))
        view.rootContext().setContextProperty("previewCfg", cfg)
        view.setResizeMode(QQuickView.ResizeMode.SizeRootObjectToView)
        view.setSource(QUrl.fromLocalFile(str(qml_path)))

        if view.status() == QQuickView.Status.Error:
            for err in view.errors():
                print("QML ERROR:", err.toString(), file=sys.stderr)
            warnings.append(f"Failed loading {qml_path.name}")
            render_next(idx + 1)
            return

        view.resize(width, height)
        view.show()

        def grab() -> None:
            img = view.grabWindow()
            if dest is not None:
                ok = img.save(str(dest))
                print(f"[{'OK' if ok else 'FAIL'}] {dest} ({img.width()}x{img.height()})")
            else:
                mode = "dark" if cfg["isDark"] else "light"
                print(f"[CHECK] NotificationDrawer ({mode}) rendered cleanly ({img.width()}x{img.height()})")
            view.close()
            render_next(idx + 1)

        QTimer.singleShot(260, grab)

    render_next(0)
    rc = app.exec()
    cleanup()
    return 1 if warnings else rc


if __name__ == "__main__":
    sys.exit(main())
