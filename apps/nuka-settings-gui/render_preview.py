#!/usr/bin/env python3
"""Render offscreen 1280x720 PNG previews of NukaOS System Settings QML views.

Exercises the exact `QT_QPA_PLATFORM=offscreen` + `QT_QUICK_BACKEND=software`
rasterizer with zero QML warnings, tests real `nuka-proxy import-yaml` against
a clean sanitized synthetic Clash YAML in an isolated temp directory, and outputs:
  - docs/design/desktop/renders/render-settings-proxy.png
  - docs/design/desktop/renders/render-settings-ai.png
  - docs/design/desktop/renders/render-settings-appearance.png
"""

from __future__ import annotations

import importlib.util
import os
from pathlib import Path
import sys
import tempfile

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

SYNTHETIC_CLASH_YAML = """\
mixed-port: 7890
proxies:
  - { name: "剩余流量：120GB", type: ss, server: 198.51.100.1, port: 443, cipher: aes-128-gcm, password: "demo" }
  - { name: "Tokyo-VLESS-01", type: vless, server: jp.example.invalid, port: 443, uuid: "00000000-0000-0000-0000-000000000001", tls: true, reality-opts: { public-key: "demo-pub-key", short-id: "ab" } }
  - name: "US-HY2-02"
    type: hysteria2
    server: us.example.invalid
    port: 8443
    password: "demo-hy2-password"
    sni: "us.example.invalid"
  - name: "SG-Trojan-03"
    type: trojan
    server: sg.example.invalid
    port: 443
    password: "demo-trojan-password"
  - name: "US-Residential-Hop"
    type: http
    server: 198.51.100.20
    port: 8080
    dialer-proxy: "Tokyo-VLESS-01"
rules:
  - DOMAIN,relay.example.invalid,DIRECT
  - DOMAIN-SUFFIX,anthropic.com,AI-Claude
"""


def _load_gui_module():
    spec = importlib.util.spec_from_file_location("nuka_settings_gui", SCRIPT_DIR / "nuka-settings-gui.py")
    assert spec is not None and spec.loader is not None
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def _seed_isolated_proxy_preview(bridge, tmp_dir: Path) -> None:
    """Import a clean sanitized synthetic Clash YAML via real `nuka-proxy` into `tmp_dir`."""
    yaml_path = tmp_dir / "workstation-nodes.yaml"
    yaml_path.write_text(SYNTHETIC_CLASH_YAML, encoding="utf-8", newline="\n")

    imported_ok = bridge.importClashYaml(str(yaml_path), "Workstation Nodes", True)
    if not imported_ok:
        raise RuntimeError(f"Real nuka-proxy importClashYaml failed: {bridge.toastMessage}")

    node_values = {n["value"] for n in bridge.availableNodes}
    expected = {"Tokyo-VLESS-01", "US-HY2-02", "SG-Trojan-03", "US-Residential-Hop"}
    missing = expected - node_values
    if missing:
        raise RuntimeError(f"Expected compiled Clash nodes missing from availableNodes: {sorted(missing)}")

    bridge.addChain(
        "Chain-US-Clean",
        "Tokyo-VLESS-01",
        "socks5",
        "198.51.100.42",
        1080,
        "",
        "",
        False,
        "AI-Claude",
    )
    bridge.setHarnessNode("claude", "Chain-US-Clean")
    bridge.setHarnessNode("codex", "Tokyo-VLESS-01")
    bridge.setHarnessNode("gemini", "US-HY2-02")
    bridge.setHarnessNode("cn-models", "DIRECT")
    bridge.addCustomRule("PROCESS-NAME", "cursor", "AI-Claude")
    bridge.addCustomRule("IP-CIDR", "100.64.0.0/10", "DIRECT")
    bridge.clearToast()

    print(
        f"[OK] Real nuka-proxy imported {len(bridge.localProfiles)} profile(s), "
        f"{len(expected)} synthetic nodes verified ({', '.join(sorted(expected))})"
    )


def main() -> int:
    out_dir = (
        Path(sys.argv[1])
        if len(sys.argv) > 1
        else (REPO_ROOT / "docs" / "design" / "desktop" / "renders")
    )
    out_dir.mkdir(parents=True, exist_ok=True)

    gui_mod = _load_gui_module()
    app = QGuiApplication(sys.argv)

    with tempfile.TemporaryDirectory(prefix="nuka-settings-preview-") as tmp_root:
        tmp_dir = Path(tmp_root)
        policy_path = tmp_dir / "policy.toml"
        bridge = gui_mod.SettingsBridge(preview_mode=True, policy_path=policy_path)
        _seed_isolated_proxy_preview(bridge, tmp_dir)

        app.setFont(QFont(bridge.uiFont, 10))

        engine = QQmlApplicationEngine()
        warnings: list[str] = []
        engine.warnings.connect(lambda ws: warnings.extend(w.toString() for w in ws))
        engine.rootContext().setContextProperty("settingsBridge", bridge)
        engine.load(QUrl.fromLocalFile(str(SCRIPT_DIR / "qml" / "Main.qml")))

        if not engine.rootObjects():
            print("ERROR: Main.qml produced no root objects", file=sys.stderr)
            for w in warnings:
                print("  QML warning:", w, file=sys.stderr)
            return 1

        win = engine.rootObjects()[0]
        win.setProperty("previewBackdrop", True)
        win.setWidth(1280)
        win.setHeight(720)
        win.show()

        shots = [
            ("render-settings-proxy.png", "proxy"),
            ("render-settings-ai.png", "ai-harnesses"),
            ("render-settings-appearance.png", "appearance"),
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

            fname, tab_id = shots[i]
            bridge.setActiveTab(tab_id)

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
