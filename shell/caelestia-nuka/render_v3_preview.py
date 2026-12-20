#!/usr/bin/env python3
"""Offscreen Qt6/QML real render harness for NukaOS v3.0 Evolution UI.

Verifies zero QML warnings and outputs real Dark + Light rendered PNGs to
`docs/design/v3-evolution/renders/`:
  1. render-v3-desktop-island-dock-dark.png / -light.png  (3-Group Top Bar + Media Island + Dock)
  2. render-v3-topbar-zoom-dark.png / -light.png          (2x zoomed Top Bar right icon & spacing audit)
  3. render-v3-panels-dark.png / -light.png               (Kanban + ServerStatus Probes + Perf + Wallpaper Popover)
  4. render-v3-wallpaper-studio-dark.png / -light.png     (3-Pane Pro Wallpaper Studio window)
  5. render-v3-settings-plugins-dark.png / -light.png     (Settings -> Plugins tab)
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

from PySide6.QtCore import Qt, QTimer, QUrl  # noqa: E402
from PySide6.QtGui import QFont, QFontDatabase, QGuiApplication  # noqa: E402
from PySide6.QtQml import QQmlApplicationEngine  # noqa: E402
from PySide6.QtQuick import QQuickView  # noqa: E402

SHELL_DIR = Path(__file__).resolve().parent
REPO_ROOT = SHELL_DIR.parent.parent
OUT_DIR = REPO_ROOT / "docs" / "design" / "v3-evolution" / "renders"

DESKTOP_V3_QML = """\
import QtQuick
import "components"

Rectangle {
    id: stage
    width: 1280
    height: 720
    color: cfg.isDark ? "#08080A" : "#F5F5F7"

    Image {
        anchors.fill: parent
        source: cfg.wallpaperUrl
        fillMode: Image.PreserveAspectCrop
        smooth: true
    }

    Rectangle {
        anchors.fill: parent
        color: cfg.isDark ? Qt.rgba(0.03, 0.03, 0.04, 0.20) : Qt.rgba(0.96, 0.96, 0.98, 0.08)
    }

    BarContent {
        id: bar
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.topMargin: 6
        anchors.leftMargin: 10
        anchors.rightMargin: 10
        isDark: cfg.isDark
        fontFamily: cfg.uiFont
        monoFont: cfg.monoFont
        logoUrl: cfg.logoUrl
        activeWorkspace: 1
        clockText: "Sun Dec 20 · 19:42"
        shortClockText: "19:42"
        showMediaIsland: true
        mediaHasActive: true
        mediaPlaying: true
        mediaTitle: "Midnight City"
        mediaIslandOpen: true
        showProxyCapsule: true
        proxyConnected: true
        proxyMode: "Rule"
        proxyLatencyMs: 38
        showProbesPill: true
        probesOnline: 3
        probesTotal: 3
        showPerfPill: true
        perfCpuPercent: 24
        showKanbanPill: true
        kanbanOpenCount: 6
        showWallpaperButton: true
        notificationCount: 1
        hasBattery: true
        batteryPercent: 94
        animateTransitions: false
    }

    NukaSdfShadow {
        x: island.x + island.shoulder - spread
        y: island.y - spread + 8
        targetWidth: island.bodyWidth
        targetHeight: island.height
        radius: 14
        spread: 22
        shadowColor: cfg.isDark ? "#040408" : "#12121A"
        shadowOpacity: cfg.isDark ? 0.42 : 0.14
    }

    MediaIsland {
        id: island
        anchors.top: bar.bottom
        anchors.horizontalCenter: parent.horizontalCenter
        isDark: cfg.isDark
        lang: "en"
        fontFamily: cfg.uiFont
        monoFont: cfg.monoFont
        activeId: "spotify"
        players: [
            {
                id: "spotify",
                app_name: "Spotify",
                media_kind: "audio",
                title: "Midnight City",
                artist: "M83",
                album: "Hurry Up, We're Dreaming",
                art_url: cfg.artUrl,
                status: "playing",
                position_secs: 104,
                duration_secs: 243,
                shuffle: false
            },
            {
                id: "firefox.1",
                app_name: "Firefox",
                media_kind: "video",
                title: "Late Night Radio",
                artist: "Lofi Stream",
                album: "",
                art_url: "",
                status: "paused",
                position_secs: 42,
                duration_secs: 1800,
                shuffle: false
            }
        ]
    }

    NukaSdfShadow {
        x: dock.x - spread + 4
        y: dock.y + 28 - spread + 6
        targetWidth: dock.width - 8
        targetHeight: 46
        radius: 13
        spread: 20
        shadowColor: cfg.isDark ? "#040408" : "#12121A"
        shadowOpacity: cfg.isDark ? 0.42 : 0.14
    }

    NukaDock {
        id: dock
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 10
        isDark: cfg.isDark
        lang: "en"
        fontFamily: cfg.uiFont
        animateTransitions: false
        focusedAppId: "files"
        runningAppIds: ["files", "terminal", "browser"]
        hoveredIndex: 1
    }
}
"""

PANELS_V3_QML = """\
import QtQuick
import "components"

Rectangle {
    id: stage
    width: 1460
    height: 860
    color: cfg.isDark ? "#08080A" : "#F5F5F7"

    Image {
        anchors.fill: parent
        source: cfg.wallpaperUrl
        fillMode: Image.PreserveAspectCrop
        smooth: true
    }

    Rectangle {
        anchors.fill: parent
        color: cfg.isDark ? Qt.rgba(0.03, 0.03, 0.04, 0.26) : Qt.rgba(0.96, 0.96, 0.98, 0.12)
    }

    BarContent {
        id: bar
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.topMargin: 6
        anchors.leftMargin: 10
        anchors.rightMargin: 10
        isDark: cfg.isDark
        fontFamily: cfg.uiFont
        monoFont: cfg.monoFont
        logoUrl: cfg.logoUrl
        activeWorkspace: 2
        clockText: "Sun Dec 20 · 19:42"
        shortClockText: "19:42"
        showMediaIsland: true
        mediaHasActive: false
        showProxyCapsule: true
        proxyConnected: true
        proxyMode: "Rule"
        proxyLatencyMs: 38
        showProbesPill: true
        probesOnline: 3
        probesTotal: 3
        probesOpen: true
        showPerfPill: true
        perfCpuPercent: 24
        perfOpen: true
        showKanbanPill: true
        kanbanOpenCount: 6
        kanbanOpen: true
        showWallpaperButton: true
        wallpaperOpen: true
        hasBattery: true
        batteryPercent: 94
        animateTransitions: false
    }

    // Left: System Kanban Board (clean header without redundant gh/glab chips)
    NukaSdfShadow {
        x: kb.x - spread; y: kb.y - spread + 6
        targetWidth: kb.width; targetHeight: kb.height; radius: 12; spread: 20
        shadowColor: cfg.isDark ? "#040408" : "#12121A"; shadowOpacity: cfg.isDark ? 0.42 : 0.13
    }
    KanbanPanel {
        id: kb
        x: 18
        y: 46
        isDark: cfg.isDark
        lang: "en"
        fontFamily: cfg.uiFont
        monoFont: cfg.monoFont
        githubConnected: true
        gitlabConnected: true
        tasks: [
            { id: "l1", title: "Audit memory footprint", source: "local", kind: "task", column: "todo", ref_label: "" },
            { id: "g1", title: "Fix layer-shell focus", source: "github", kind: "issue", column: "todo", ref_label: "#142" },
            { id: "l2", title: "Refactor probe polling", source: "local", kind: "task", column: "in_progress", ref_label: "" },
            { id: "gl1", title: "Add EEVDF telemetry", source: "gitlab", kind: "merge_request", column: "in_progress", ref_label: "!86" },
            { id: "g2", title: "Merge IPC schema v3", source: "github", kind: "review_request", column: "review", ref_label: "#145" },
            { id: "gl2", title: "Update glass frost pass", source: "gitlab", kind: "review_request", column: "review", ref_label: "!88" }
        ]
    }

    // Bottom-Left: Enhanced Top-Bar Wallpaper Popover (6 curated wallpapers in 3x2 grid)
    NukaSdfShadow {
        x: wp.x - spread; y: wp.y - spread + 6
        targetWidth: wp.width; targetHeight: wp.height; radius: 12; spread: 20
        shadowColor: cfg.isDark ? "#040408" : "#12121A"; shadowOpacity: cfg.isDark ? 0.42 : 0.13
    }
    WallpaperPopover {
        id: wp
        x: 18
        y: kb.y + kb.height + 16
        isDark: cfg.isDark
        lang: "en"
        fontFamily: cfg.uiFont
        monoFont: cfg.monoFont
        darkWallpaperUrl: cfg.darkWallUrl
        lightWallpaperUrl: cfg.lightWallUrl
        slideshowEnabled: true
        slideshowMins: 30
        wallpapers: cfg.curatedWallpapers
    }

    // Center-Right: ServerStatus-Grade Probes Panel
    NukaSdfShadow {
        x: pr.x - spread; y: pr.y - spread + 6
        targetWidth: pr.width; targetHeight: pr.height; radius: 12; spread: 20
        shadowColor: cfg.isDark ? "#040408" : "#12121A"; shadowOpacity: cfg.isDark ? 0.42 : 0.13
    }
    ServerProbePanel {
        id: pr
        x: 654
        y: 46
        isDark: cfg.isDark
        lang: "en"
        fontFamily: cfg.uiFont
        monoFont: cfg.monoFont
        onlineCount: 3
        totalCount: 3
        servers: [
            {
                id: "hk", name: "hk-prod-01", region: "HK", status: "online", latency_ms: 18,
                metrics: {
                    online4: true, online6: true, uptime_secs: 1209600,
                    cpu_percent: 28, mem_percent: 54, disk_percent: 41,
                    net_rx_kib_s: 4920, net_tx_kib_s: 1240,
                    net_total_rx_gib: 512.0, net_total_tx_gib: 924.0,
                    pings: [
                        { name: "CF", latency_ms: 4, loss_percent: 0 },
                        { name: "GG", latency_ms: 9, loss_percent: 0 },
                        { name: "CN", latency_ms: 28, loss_percent: 0 }
                    ]
                },
                cpu_history: [18, 22, 25, 21, 30, 26, 29, 28, 34, 27, 28]
            },
            {
                id: "tyo", name: "tokyo-edge", region: "JP", status: "online", latency_ms: 42,
                metrics: {
                    online4: true, online6: true, uptime_secs: 3888000,
                    cpu_percent: 16, mem_percent: 38, disk_percent: 29,
                    net_rx_kib_s: 1120, net_tx_kib_s: 360,
                    net_total_rx_gib: 240.0, net_total_tx_gib: 410.0,
                    pings: [
                        { name: "CF", latency_ms: 3, loss_percent: 0 },
                        { name: "GG", latency_ms: 6, loss_percent: 0 },
                        { name: "CN", latency_ms: 64, loss_percent: 0 }
                    ]
                },
                cpu_history: [14, 15, 19, 17, 16, 14, 18, 17, 15, 16, 16]
            },
            {
                id: "eu", name: "eu-build-02", region: "DE", status: "degraded", latency_ms: 118,
                metrics: {
                    online4: true, online6: false, uptime_secs: 604800,
                    cpu_percent: 88, mem_percent: 76, disk_percent: 64,
                    net_rx_kib_s: 12400, net_tx_kib_s: 6200,
                    net_total_rx_gib: 1840.0, net_total_tx_gib: 2150.0,
                    pings: [
                        { name: "CF", latency_ms: 11, loss_percent: 0 },
                        { name: "GG", latency_ms: 14, loss_percent: 0 },
                        { name: "CN", latency_ms: 176, loss_percent: 4 }
                    ]
                },
                cpu_history: [62, 70, 74, 81, 85, 80, 91, 86, 89, 87, 88]
            }
        ]
    }

    // Far-Right: Performance Monitor HUD
    NukaSdfShadow {
        x: pf.x - spread; y: pf.y - spread + 6
        targetWidth: pf.width; targetHeight: pf.height; radius: 12; spread: 20
        shadowColor: cfg.isDark ? "#040408" : "#12121A"; shadowOpacity: cfg.isDark ? 0.42 : 0.13
    }
    PerfMonitorPanel {
        id: pf
        x: 1088
        y: 46
        isDark: cfg.isDark
        lang: "en"
        fontFamily: cfg.uiFont
        monoFont: cfg.monoFont
        cpuPercent: 24
        cpuTempC: 54
        ramUsedGib: 11.2
        ramTotalGib: 32
        ramPercent: 35
        gpuPercent: 18
        gpuTempC: 48
        netRxMbs: 4.2
        netTxMbs: 1.1
        schedulerMode: "Auto · EEVDF"
        cpuHistory: [18, 22, 19, 26, 28, 23, 25, 21, 27, 24, 22, 24]
        ramHistory: [33, 33, 34, 34, 35, 35, 34, 35, 35, 35, 35, 35]
        gpuHistory: [12, 16, 14, 22, 19, 15, 17, 21, 18, 16, 19, 18]
        netHistory: [2.1, 3.8, 5.2, 4.1, 6.4, 3.2, 4.9, 5.5, 4.8, 5.1, 5.3, 5.3]
        topProcesses: [
            { name: "rust-analyzer", cpu_percent: 8.4, rss_mib: 2150 },
            { name: "zen-browser",   cpu_percent: 6.1, rss_mib: 3480 },
            { name: "quickshell",    cpu_percent: 2.3, rss_mib: 148 },
            { name: "ghostty",       cpu_percent: 1.4, rss_mib: 112 }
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
    avail = set(QFontDatabase.families())
    ui = next((f for f in ("Inter", "Segoe UI", "Arial") if f in avail), "Sans Serif")
    mono = next((f for f in ("JetBrains Mono", "Consolas", "Courier New") if f in avail), ui)
    return ui, mono


def _wp_url(name: str) -> str:
    return QUrl.fromLocalFile(str(REPO_ROOT / "assets" / "wallpapers" / name)).toString()


def main() -> int:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    app = QGuiApplication(sys.argv)
    app.setQuitOnLastWindowClosed(False)
    ui_font, mono_font = _resolve_fonts()
    app.setFont(QFont(ui_font, 10))

    h_desk = SHELL_DIR / "_v3_desktop_harness.qml"
    h_panels = SHELL_DIR / "_v3_panels_harness.qml"
    h_desk.write_text(DESKTOP_V3_QML, encoding="utf-8", newline="\n")
    h_panels.write_text(PANELS_V3_QML, encoding="utf-8", newline="\n")

    dark_wall = _wp_url("nuka-obsidian.jpg")
    light_wall = _wp_url("nuka-alabaster.jpg")
    art_url = QUrl.fromLocalFile(str(REPO_ROOT / "assets" / "logo" / "derived" / "obsidian-glass.jpg")).toString()

    curated_wallpapers = [
        {"path": "a", "url": _wp_url("nuka-obsidian.jpg"),        "name": "nuka-obsidian",        "title": "Obsidian Planes",    "tone": "dark",  "favorite": True,  "active_dark": True,  "active_light": False},
        {"path": "b", "url": _wp_url("nuka-monolith-dark.jpg"),   "name": "nuka-monolith-dark",   "title": "Brutalist Monolith", "tone": "dark",  "favorite": True,  "active_dark": False, "active_light": False},
        {"path": "c", "url": _wp_url("nuka-titanium-dark.jpg"),   "name": "nuka-titanium-dark",   "title": "Titanium Waves",     "tone": "dark",  "favorite": False, "active_dark": False, "active_light": False},
        {"path": "d", "url": _wp_url("nuka-alabaster.jpg"),       "name": "nuka-alabaster",       "title": "Alabaster Planes",   "tone": "light", "favorite": True,  "active_dark": False, "active_light": True},
        {"path": "e", "url": _wp_url("nuka-arches-light.jpg"),    "name": "nuka-arches-light",    "title": "Alabaster Arches",   "tone": "light", "favorite": False, "active_dark": False, "active_light": False},
        {"path": "f", "url": _wp_url("nuka-courtyard-light.jpg"), "name": "nuka-courtyard-light", "title": "Minimal Courtyard",  "tone": "light", "favorite": False, "active_dark": False, "active_light": False},
    ]

    dark_cfg = {
        "isDark": True,
        "uiFont": ui_font,
        "monoFont": mono_font,
        "wallpaperUrl": dark_wall,
        "darkWallUrl": dark_wall,
        "lightWallUrl": light_wall,
        "artUrl": art_url,
        "curatedWallpapers": curated_wallpapers,
        "logoUrl": QUrl.fromLocalFile(str(REPO_ROOT / "assets" / "logo" / "nuka-logo-flat-dark.svg")).toString(),
    }
    light_cfg = {
        "isDark": False,
        "uiFont": ui_font,
        "monoFont": mono_font,
        "wallpaperUrl": light_wall,
        "darkWallUrl": dark_wall,
        "lightWallUrl": light_wall,
        "artUrl": art_url,
        "curatedWallpapers": curated_wallpapers,
        "logoUrl": QUrl.fromLocalFile(str(REPO_ROOT / "assets" / "logo" / "nuka-logo-flat-light.svg")).toString(),
    }

    jobs = [
        (OUT_DIR / "render-v3-desktop-island-dock-dark.png", h_desk, 1280, 720, dark_cfg, OUT_DIR / "render-v3-topbar-zoom-dark.png"),
        (OUT_DIR / "render-v3-desktop-island-dock-light.png", h_desk, 1280, 720, light_cfg, OUT_DIR / "render-v3-topbar-zoom-light.png"),
        (OUT_DIR / "render-v3-panels-dark.png", h_panels, 1460, 860, dark_cfg, None),
        (OUT_DIR / "render-v3-panels-light.png", h_panels, 1460, 860, light_cfg, None),
    ]

    warnings: list[str] = []
    keep_alive: list[object] = []

    def cleanup() -> None:
        h_desk.unlink(missing_ok=True)
        h_panels.unlink(missing_ok=True)

    sys.path.insert(0, str(REPO_ROOT / "apps" / "nuka-wallpaper-gui"))
    sys.path.insert(0, str(REPO_ROOT / "apps" / "nuka-settings-gui"))
    import importlib.util  # noqa: E402

    wp_spec = importlib.util.spec_from_file_location("nuka_wp", REPO_ROOT / "apps" / "nuka-wallpaper-gui" / "nuka-wallpaper-gui.py")
    wp_mod = importlib.util.module_from_spec(wp_spec)
    wp_spec.loader.exec_module(wp_mod)

    set_spec = importlib.util.spec_from_file_location("nuka_set", REPO_ROOT / "apps" / "nuka-settings-gui" / "nuka-settings-gui.py")
    set_mod = importlib.util.module_from_spec(set_spec)
    set_spec.loader.exec_module(set_mod)

    window_jobs = [
        ("wp", "dark", OUT_DIR / "render-v3-wallpaper-studio-dark.png"),
        ("wp", "light", OUT_DIR / "render-v3-wallpaper-studio-light.png"),
        ("settings", "dark", OUT_DIR / "render-v3-settings-plugins-dark.png"),
        ("settings", "light", OUT_DIR / "render-v3-settings-plugins-light.png"),
    ]

    def render_window_job(widx: int) -> None:
        if widx >= len(window_jobs):
            if warnings:
                print(f"QML WARNINGS ({len(warnings)}):", file=sys.stderr)
                for w in warnings:
                    print(" ", w, file=sys.stderr)
            else:
                print("Zero QML warnings across ALL v3.0 views!")
            cleanup()
            app.quit()
            return

        kind, mode, dest = window_jobs[widx]
        engine = QQmlApplicationEngine()
        engine.warnings.connect(lambda ws: warnings.extend(w.toString() for w in ws))
        if kind == "wp":
            bridge = wp_mod.WallpaperStudioBridge(theme_override=mode, lang_override="en", preview_mode=True)
            keep_alive.extend([engine, bridge])
            engine.rootContext().setContextProperty("wpBridge", bridge)
            engine.load(QUrl.fromLocalFile(str(REPO_ROOT / "apps" / "nuka-wallpaper-gui" / "qml" / "Main.qml")))
        else:
            bridge = set_mod.SettingsBridge(preview_mode=True)
            bridge.setThemePolarity(mode)
            bridge.setActiveTab("plugins")
            keep_alive.extend([engine, bridge])
            engine.rootContext().setContextProperty("settingsBridge", bridge)
            engine.load(QUrl.fromLocalFile(str(REPO_ROOT / "apps" / "nuka-settings-gui" / "qml" / "Main.qml")))

        if not engine.rootObjects():
            warnings.append(f"Failed to load {kind} ({mode})")
            render_window_job(widx + 1)
            return

        win = engine.rootObjects()[0]
        win.show()

        def grab_win() -> None:
            img = win.grabWindow()
            ok = img.save(str(dest))
            print(f"[{'OK' if ok else 'FAIL'}] {dest.name} ({img.width()}x{img.height()})")
            win.close()
            QTimer.singleShot(40, lambda: render_window_job(widx + 1))

        QTimer.singleShot(280, grab_win)

    def render_next(idx: int) -> None:
        if idx >= len(jobs):
            render_window_job(0)
            return
        dest, qml_path, width, height, cfg, zoom_dest = jobs[idx]
        view = QQuickView()
        view.engine().warnings.connect(lambda ws: warnings.extend(w.toString() for w in ws))
        view.rootContext().setContextProperty("cfg", cfg)
        view.setResizeMode(QQuickView.ResizeMode.SizeRootObjectToView)
        view.setSource(QUrl.fromLocalFile(str(qml_path)))
        if view.status() == QQuickView.Status.Error:
            for err in view.errors():
                warnings.append(err.toString())
            render_next(idx + 1)
            return
        view.resize(width, height)
        view.show()

        def grab() -> None:
            img = view.grabWindow()
            ok = img.save(str(dest))
            print(f"[{'OK' if ok else 'FAIL'}] {dest.name} ({img.width()}x{img.height()})")
            if zoom_dest is not None:
                crop = img.copy(img.width() - 620, 0, 620, 44)
                zoomed = crop.scaled(
                    crop.width() * 2,
                    crop.height() * 2,
                    Qt.AspectRatioMode.IgnoreAspectRatio,
                    Qt.TransformationMode.SmoothTransformation,
                )
                zoomed.save(str(zoom_dest))
                print(f"[OK] {zoom_dest.name} ({zoomed.width()}x{zoomed.height()})")
            view.close()
            QTimer.singleShot(30, lambda: render_next(idx + 1))

        QTimer.singleShot(260, grab)

    render_next(0)
    rc = app.exec()
    cleanup()
    return 1 if warnings else rc


if __name__ == "__main__":
    sys.exit(main())
