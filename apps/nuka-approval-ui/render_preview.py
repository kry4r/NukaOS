#!/usr/bin/env python3
"""Offscreen Dark & Light render verification for `nuka-approval-ui` (0 QML warnings)."""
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
REPO_ROOT = SCRIPT_DIR.parent.parent
OUT_DIR = REPO_ROOT / "docs" / "design" / "v2-hud" / "renders"

spec = importlib.util.spec_from_file_location("nuka_approval_ui", SCRIPT_DIR / "nuka-approval-ui.py")
mod = importlib.util.module_from_spec(spec)
assert spec and spec.loader
spec.loader.exec_module(mod)


def main() -> int:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    app = QGuiApplication(sys.argv)
    ui_font, mono_font = mod._resolve_fonts()
    app.setFont(QFont(ui_font, 10))

    req = {
        "tier": "tier2",
        "source": "OpenCode (ACP)",
        "action": "Modify /etc/nftables.d/50-nuka-proxy.nft",
        "guard": "Snapper pre-snapshot #42",
        "diff": "- reject\n+ accept tcp dport 7890",
        "require_auth": True,
    }

    variants = [
        ("render-approval-dark.png", "dark", "en"),
        ("render-approval-light.png", "light", "zh"),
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
        fname, theme, lang = variants[idx]
        bridge = mod.ApprovalBridge(req, ui_font, mono_font, theme_override=theme, lang_override=lang, preview_fingerprint=True)
        engine = QQmlApplicationEngine()
        keep_refs.append((bridge, engine))
        engine.warnings.connect(lambda ws: warnings.extend(w.toString() for w in ws))
        engine.rootContext().setContextProperty("approvalBridge", bridge)
        engine.load(QUrl.fromLocalFile(str(SCRIPT_DIR / "qml" / "Main.qml")))
        roots = engine.rootObjects()
        if not roots:
            warnings.append(f"Failed loading {fname}")
            run_next(idx + 1)
            return
        win = roots[0]
        win.setProperty("previewBackdrop", True)

        def grab() -> None:
            img = win.grabWindow()
            dest = OUT_DIR / fname
            ok = img.save(str(dest))
            print(f"[{'OK' if ok else 'FAIL'}] {dest} ({img.width()}x{img.height()})")
            win.close()
            engine.deleteLater()
            run_next(idx + 1)

        QTimer.singleShot(260, grab)

    run_next(0)
    rc = app.exec()
    return 1 if warnings else rc


if __name__ == "__main__":
    raise SystemExit(main())
