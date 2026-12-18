#!/usr/bin/env python3
"""Render offscreen PNG screenshots of every NukaOS Installer QML screen.

Runs under `QT_QPA_PLATFORM=offscreen` + `QT_QUICK_BACKEND=software` so it never
opens desktop windows and exercises the exact software rasterizer used inside
VMware/nomodeset Live ISO sessions.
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
    spec = importlib.util.spec_from_file_location("nuka_installer_gui", SCRIPT_DIR / "nuka-installer-gui.py")
    assert spec is not None and spec.loader is not None
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def main() -> int:
    out_dir = Path(sys.argv[1]) if len(sys.argv) > 1 else (SCRIPT_DIR.parent / "docs" / "design" / "installer" / "renders")
    out_dir.mkdir(parents=True, exist_ok=True)

    gui_mod = _load_gui_module()
    app = QGuiApplication(sys.argv)

    bridge = gui_mod.InstallerBridge(force_dry_run=True)
    app.setFont(QFont(bridge.uiFont, 10))
    # Use clean realistic preview copy matching our Fedora-style design sheets
    bridge._dry_run = False
    bridge._is_linux_live = True
    bridge._network_online = True
    bridge._network_summary = "Online · Wired"
    bridge._network_detail = "Wired Ethernet · enp3s0 connected"
    bridge._cpu_headline = "AMD Ryzen 7 H 255"
    bridge._cpu_detail = "amd-ucode · amd_pstate=active"
    bridge._gpu_headline = "Radeon 780M (amdgpu)"
    bridge._gpu_detail = "mesa · vulkan-radeon"
    bridge._chassis_headline = "Laptop · Bare Metal"
    bridge._chassis_detail = "power-profiles-daemon"
    bridge.preflightChanged.emit()
    bridge.hardwarePlanChanged.emit()

    engine = QQmlApplicationEngine()
    warnings: list[str] = []
    engine.warnings.connect(lambda ws: warnings.extend(w.toString() for w in ws))
    engine.rootContext().setContextProperty("installer", bridge)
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

    shots = [
        ("render-01-welcome.png", 0, lambda: win.setProperty("uiLang", "en")),
        ("render-02-hardware.png", 1, lambda: win.setProperty("uiLang", "en")),
        ("render-03-storage.png", 2, lambda: (
            win.setProperty("uiLang", "zh"),
            win.setProperty("encryptEnabled", False),
        )),
        ("render-04-identity.png", 3, lambda: (
            win.setProperty("uiLang", "en"),
            win.setProperty("password", "nukaos1234"),
            win.setProperty("passwordConfirm", "nukaos1234"),
        )),
        ("render-05-review.png", 4, lambda: (
            win.setProperty("uiLang", "zh"),
            win.setProperty("diskConfirmInput", "确认"),
        )),
        ("render-06-install.png", 5, lambda: (
            win.setProperty("uiLang", "en"),
            setattr(bridge, "_installing", True),
            setattr(bridge, "_install_percent", 62),
            setattr(bridge, "_current_stage_index", 5),
            setattr(bridge, "_current_stage_title", "Stage 5: Pacstrap Base + Dynamic Hardware Plan"),
            setattr(bridge, "_install_log_lines", ["(48/112) installing mesa [####################] 100%"]),
            bridge.installingChanged.emit(),
            bridge.installProgressChanged.emit(),
        )),
        ("render-07-network-wifi.png", 0, lambda: (
            win.setProperty("uiLang", "zh"),
            setattr(bridge, "_installing", False),
            bridge.installingChanged.emit(),
            bridge.scanWifi(),
            win.setProperty("networkTab", "wifi"),
            win.setProperty("showHiddenWifi", False),
            win.setProperty("showProxyConfig", False),
            win.setProperty("wifiSsid", "NukaLab-5G"),
            win.setProperty("wifiSelectedSecured", True),
            win.setProperty("wifiSelectedInUse", True),
            win.setProperty("showWifiModal", True),
        )),
        ("render-08-network-wired.png", 0, lambda: (
            win.setProperty("uiLang", "en"),
            bridge.refreshNetworkDevices(),
            win.setProperty("networkTab", "wired"),
            win.setProperty("selectedWiredDevice", "ens33"),
            win.setProperty("showProxyConfig", False),
            win.setProperty("showWifiModal", True),
        )),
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

        fname, step, setup_fn = shots[i]
        win.setProperty("currentStep", step)
        if setup_fn is not None:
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

        QTimer.singleShot(180, grab)

    QTimer.singleShot(15000, lambda: app.exit(2))
    QTimer.singleShot(250, capture_next)
    rc = app.exec()
    return 1 if warnings else rc


if __name__ == "__main__":
    sys.exit(main())
