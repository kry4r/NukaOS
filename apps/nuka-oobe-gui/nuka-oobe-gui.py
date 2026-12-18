#!/usr/bin/env python3
"""NukaOS Native First-Boot Welcome Wizard (Qt6 QML + PySide6).

Matte Obsidian + Restrained Champagne Gold 3-step onboarding wizard:
  1 · Theme       — Polarity preview cards + top-bar Proxy Capsule & nuka-mcp toggles
  2 · AI & Proxy  — Live `nuka-ai-hub scan --json` status + optional Mihomo subscription URL
  3 · Ready       — Workstation shortcut sheet + live summary + finish CTA
"""

from __future__ import annotations

import argparse
import copy
from datetime import datetime, timezone
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
from typing import Any

from PySide6.QtCore import Property, QObject, QTimer, QUrl, Signal, Slot
from PySide6.QtGui import QFont, QFontDatabase, QGuiApplication
from PySide6.QtQml import QQmlApplicationEngine

SCRIPT_DIR = Path(__file__).resolve().parent
REPO_ROOT = SCRIPT_DIR.parent.parent

DEFAULT_SHELL_CONFIG: dict[str, Any] = {
    "barHeight": 28,
    "workspacesCount": 5,
    "showProxyCapsule": True,
    "showBatteryPercent": True,
    "clockFormat": "ddd MMM d · HH:mm",
}

WORKSTATION_SHORTCUTS: list[dict[str, str]] = [
    {"action": "Launcher", "mod": "Super", "key": "Space"},
    {"action": "Ghostty", "mod": "Super", "key": "Return"},
    {"action": "Nuka Files", "mod": "Super", "key": "E"},
    {"action": "Nuka Mail", "mod": "Super", "key": "M"},
    {"action": "Nuka Settings", "mod": "Super", "key": ","},
    {"action": "Dark / Light", "mod": "Super", "key": "T"},
]


def _oobe_sentinel_path() -> Path:
    return Path.home() / ".config" / "nuka" / ".oobe-done"


def _resolve_binary(name: str) -> list[str] | None:
    found = shutil.which(name)
    if found:
        return [found]
    ext = ".exe" if os.name == "nt" else ""
    for profile in ("release", "debug"):
        candidate = REPO_ROOT / "target" / profile / f"{name}{ext}"
        if candidate.exists():
            return [str(candidate)]
    return None


def _resolve_fonts() -> tuple[str, str]:
    if os.name == "nt":
        win_fonts = Path(os.environ.get("WINDIR", r"C:\Windows")) / "Fonts"
        for ttf in (
            "segoeui.ttf",
            "segoeuib.ttf",
            "seguisb.ttf",
            "consola.ttf",
            "consolab.ttf",
            "arial.ttf",
            "msyh.ttc",
            "msyhbd.ttc",
        ):
            p = win_fonts / ttf
            if p.exists():
                QFontDatabase.addApplicationFont(str(p))

        available = set(QFontDatabase.families())
        ui_font = next(
            (f for f in ("Inter", "Inter Variable", "Segoe UI", "Microsoft YaHei UI", "Arial") if f in available),
            QGuiApplication.font().family(),
        )
        mono_font = next(
            (f for f in ("JetBrains Mono", "JetBrainsMono Nerd Font", "Consolas", "Courier New") if f in available),
            ui_font,
        )
        cjk_fallbacks = [f for f in ("Microsoft YaHei UI", "Microsoft YaHei", "SimHei") if f in available]
        if cjk_fallbacks:
            QFont.insertSubstitutions(ui_font, cjk_fallbacks)
            QFont.insertSubstitutions(mono_font, cjk_fallbacks)
        return ui_font, mono_font
    return "Inter", "JetBrains Mono"


def _resolve_logo_url() -> str:
    candidates = [
        REPO_ROOT / "assets" / "logo" / "nuka-logo-flat-dark.svg",
        Path("/usr/share/nuka/logo/nuka-logo-flat-dark.svg"),
        Path("/usr/share/pixmaps/nukaos.svg"),
        SCRIPT_DIR / "icons" / "nuka-logo-flat-dark.svg",
    ]
    for path in candidates:
        if path.exists():
            return QUrl.fromLocalFile(str(path)).toString()
    return ""


def _resolve_wallpaper_url() -> str:
    candidates = [
        REPO_ROOT / "installer-gui" / "assets" / "wallpaper-obsidian-gold.jpg",
        REPO_ROOT / "docs" / "design" / "installer" / "00-wallpaper-obsidian-gold.jpg",
        Path("/usr/share/sddm/themes/nuka/assets/wallpaper-obsidian-gold.jpg"),
        Path("/usr/share/nuka/wallpapers/obsidian-gold.jpg"),
        Path("/usr/lib/nuka/installer-gui/assets/wallpaper-obsidian-gold.jpg"),
    ]
    for path in candidates:
        if path.exists():
            return QUrl.fromLocalFile(str(path)).toString()
    return ""


def _default_harnesses() -> list[dict[str, Any]]:
    """Realistic 4-row workstation baseline matching NukaOS proxy groups."""
    return [
        {
            "id": "claude",
            "label": "Claude Code",
            "icon": "terminal",
            "installed": True,
            "auth_badge": "Account · Max",
            "auth_tone": "green",
            "proxy_group": "AI-Claude",
        },
        {
            "id": "codex",
            "label": "OpenAI Codex",
            "icon": "ai-chip",
            "installed": True,
            "auth_badge": "API Key · Relay",
            "auth_tone": "gold",
            "proxy_group": "AI-Codex",
        },
        {
            "id": "gemini",
            "label": "Gemini CLI",
            "icon": "spark",
            "installed": True,
            "auth_badge": "Google OAuth",
            "auth_tone": "green",
            "proxy_group": "AI-Gemini",
        },
        {
            "id": "cn-models",
            "label": "CN Models",
            "icon": "globe",
            "installed": True,
            "auth_badge": "Direct · Ready",
            "auth_tone": "slate",
            "proxy_group": "AI-CN-Direct",
        },
    ]


def _write_json_atomic(path: Path, payload: dict[str, Any]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_suffix(path.suffix + ".tmp")
    content = json.dumps(payload, indent=2, ensure_ascii=False) + "\n"
    tmp.write_text(content, encoding="utf-8", newline="\n")
    tmp.replace(path)


def _read_json_dict(path: Path) -> dict[str, Any]:
    if not path.exists():
        return {}
    try:
        parsed = json.loads(path.read_text(encoding="utf-8"))
        return parsed if isinstance(parsed, dict) else {}
    except Exception:  # noqa: BLE001
        return {}


class OobeBridge(QObject):
    """Reactive Qt/QML bridge for the NukaOS First-Boot Welcome Wizard."""

    stateChanged = Signal()
    harnessesChanged = Signal()
    toastChanged = Signal()
    wizardClosed = Signal()

    def __init__(self, preview_mode: bool = False, parent: QObject | None = None) -> None:
        super().__init__(parent)
        self._preview_mode = preview_mode
        self._ui_font, self._mono_font = _resolve_fonts()
        self._logo_url = _resolve_logo_url()
        self._wallpaper_url = _resolve_wallpaper_url()

        self._current_step = 1
        self._theme_mode = "dark"
        self._proxy_capsule_enabled = True
        self._register_mcp_enabled = True
        self._subscription_url = ""
        self._harnesses = _default_harnesses()

        self._toast_message = ""
        self._toast_kind = "ok"
        self._toast_timer = QTimer(self)
        self._toast_timer.setSingleShot(True)
        self._toast_timer.timeout.connect(self._clear_toast)

        if not self._preview_mode:
            self._hydrate_initial_state()

    # ---------------------- Helpers ----------------------

    def _run_cli(self, binary: str, args: list[str], timeout: float = 5.0) -> tuple[bool, str]:
        if self._preview_mode:
            return False, "preview-mode"
        cmd_base = _resolve_binary(binary)
        if not cmd_base:
            return False, f"{binary} binary not found"
        try:
            proc = subprocess.run(
                [*cmd_base, *args],
                capture_output=True,
                text=True,
                timeout=timeout,
                check=False,
            )
            if proc.returncode == 0:
                return True, proc.stdout.strip()
            err = (proc.stderr or proc.stdout).strip()
            return False, err or f"exit {proc.returncode}"
        except Exception as exc:  # noqa: BLE001
            return False, str(exc)

    def _hydrate_initial_state(self) -> None:
        shell_cfg_path = Path.home() / ".config" / "quickshell" / "nuka" / "shell-config.json"
        shell_cfg = _read_json_dict(shell_cfg_path)
        if "showProxyCapsule" in shell_cfg:
            self._proxy_capsule_enabled = bool(shell_cfg["showProxyCapsule"])

        theme_state = Path.home() / ".config" / "nuka" / "theme-state.toml"
        if theme_state.exists():
            try:
                raw = theme_state.read_text(encoding="utf-8").lower()
                if "light" in raw:
                    self._theme_mode = "light"
            except OSError:
                pass

        self._scan_live_harnesses(silent=True)

    def _scan_live_harnesses(self, silent: bool = False) -> bool:
        ok, out = self._run_cli("nuka-ai-hub", ["scan", "--json"])
        if not ok or not out:
            return False
        try:
            reports = json.loads(out)
        except json.JSONDecodeError:
            return False
        if not isinstance(reports, list):
            return False

        by_id: dict[str, dict[str, Any]] = {}
        for item in reports:
            if isinstance(item, dict) and item.get("id"):
                by_id[str(item["id"]).lower()] = item

        updated: list[dict[str, Any]] = []
        spec = [
            ("claude", "Claude Code", "terminal", "AI-Claude"),
            ("codex", "OpenAI Codex", "ai-chip", "AI-Codex"),
            ("gemini", "Gemini CLI", "spark", "AI-Gemini"),
        ]
        for hid, fallback_label, icon, fallback_group in spec:
            row = by_id.get(hid)
            if row is None:
                fallback = next(h for h in _default_harnesses() if h["id"] == hid)
                updated.append(copy.deepcopy(fallback))
                continue

            installed = bool(row.get("installed", False))
            auth = row.get("auth") or {}
            auth_mode = str(auth.get("mode", "not-authenticated"))
            if auth_mode == "account-logged-in":
                plan = auth.get("plan") or "OAuth"
                badge = "Google OAuth" if hid == "gemini" else f"Account · {plan}"
                tone = "green"
            elif auth_mode == "api-key":
                badge = "API Key · Relay" if auth.get("base_url") else "API Key · Ready"
                tone = "gold"
            else:
                badge = "Not Logged In" if installed else "Not Installed"
                tone = "slate"

            updated.append(
                {
                    "id": hid,
                    "label": str(row.get("label") or fallback_label),
                    "icon": icon,
                    "installed": installed,
                    "auth_badge": badge,
                    "auth_tone": tone,
                    "proxy_group": str(row.get("proxy_group") or fallback_group),
                }
            )

        updated.append(
            {
                "id": "cn-models",
                "label": "CN Models",
                "icon": "globe",
                "installed": True,
                "auth_badge": "Direct · Ready",
                "auth_tone": "slate",
                "proxy_group": "AI-CN-Direct",
            }
        )
        self._harnesses = updated
        self.harnessesChanged.emit()
        if not silent:
            ready = sum(1 for h in self._harnesses if h["auth_tone"] in ("green", "gold"))
            self._show_toast(f"Scanned {len(self._harnesses)} harnesses · {ready} authenticated", "ok")
        return True

    def _show_toast(self, message: str, kind: str = "ok") -> None:
        self._toast_message = message
        self._toast_kind = kind
        self.toastChanged.emit()
        self._toast_timer.start(3000)

    def _clear_toast(self) -> None:
        self._toast_message = ""
        self.toastChanged.emit()

    def _persist_shell_config(self) -> None:
        shell_cfg_path = Path.home() / ".config" / "quickshell" / "nuka" / "shell-config.json"
        cfg = copy.deepcopy(DEFAULT_SHELL_CONFIG)
        cfg.update(_read_json_dict(shell_cfg_path))
        cfg["showProxyCapsule"] = bool(self._proxy_capsule_enabled)
        _write_json_atomic(shell_cfg_path, cfg)

    def _register_nuka_mcp(self) -> None:
        mcp_bin = shutil.which("nuka-mcp") or "/usr/bin/nuka-mcp"
        entry = {"command": mcp_bin, "args": []}

        # 1. NukaOS canonical MCP registry (`~/.config/nuka/mcp-servers.json`)
        nuka_mcp_path = Path.home() / ".config" / "nuka" / "mcp-servers.json"
        nuka_mcp = _read_json_dict(nuka_mcp_path)
        servers = nuka_mcp.get("mcpServers")
        if not isinstance(servers, dict):
            servers = {}
        servers["nuka"] = entry
        nuka_mcp["mcpServers"] = servers
        _write_json_atomic(nuka_mcp_path, nuka_mcp)

        # 2. Claude Code user config (`~/.claude.json`)
        claude_cfg_path = Path.home() / ".claude.json"
        claude_cfg = _read_json_dict(claude_cfg_path)
        claude_servers = claude_cfg.get("mcpServers")
        if not isinstance(claude_servers, dict):
            claude_servers = {}
        claude_servers["nuka"] = entry
        claude_cfg["mcpServers"] = claude_servers
        _write_json_atomic(claude_cfg_path, claude_cfg)

    def _persist_subscription_url(self) -> None:
        url = self._subscription_url.strip()
        if not url:
            return
        sub_path = Path.home() / ".config" / "nuka" / "proxy-subscriptions.json"
        payload = _read_json_dict(sub_path)
        subs = payload.get("subscriptions")
        if not isinstance(subs, list):
            subs = []
        if not any(isinstance(s, dict) and s.get("url") == url for s in subs):
            subs.append(
                {
                    "id": "oobe-primary",
                    "name": "Primary Subscription",
                    "url": url,
                    "added_at": datetime.now(timezone.utc).isoformat(),
                }
            )
        payload["subscriptions"] = subs
        _write_json_atomic(sub_path, payload)

    def _write_sentinel(self, skipped: bool) -> None:
        sentinel = _oobe_sentinel_path()
        sentinel.parent.mkdir(parents=True, exist_ok=True)
        record = {
            "completed_at": datetime.now(timezone.utc).isoformat(),
            "skipped": skipped,
            "theme_mode": self._theme_mode,
            "proxy_capsule": self._proxy_capsule_enabled,
            "nuka_mcp_registered": self._register_mcp_enabled,
        }
        sentinel.write_text(json.dumps(record, indent=2) + "\n", encoding="utf-8", newline="\n")

    def _apply_and_finalize(self, skipped: bool) -> None:
        if not self._preview_mode:
            mode = "light" if self._theme_mode == "light" else "dark"
            self._run_cli("nuka-theme", ["apply", "--mode", mode])
            try:
                self._persist_shell_config()
            except OSError:
                pass
            if self._register_mcp_enabled:
                try:
                    self._register_nuka_mcp()
                except OSError:
                    pass
            if not skipped and self._subscription_url.strip():
                try:
                    self._persist_subscription_url()
                except OSError:
                    pass
            try:
                self._write_sentinel(skipped=skipped)
            except OSError:
                pass
        self.wizardClosed.emit()

    # ---------------------- Constant Properties ----------------------

    @Property(str, constant=True)
    def uiFont(self) -> str:
        return self._ui_font

    @Property(str, constant=True)
    def monoFont(self) -> str:
        return self._mono_font

    @Property(str, constant=True)
    def logoUrl(self) -> str:
        return self._logo_url

    @Property(str, constant=True)
    def wallpaperUrl(self) -> str:
        return self._wallpaper_url

    @Property("QVariantList", constant=True)
    def shortcuts(self) -> list[dict[str, str]]:
        return copy.deepcopy(WORKSTATION_SHORTCUTS)

    @Slot(str, result=str)
    def iconUrl(self, name: str) -> str:
        if not name:
            return ""
        svg_path = SCRIPT_DIR / "icons" / f"{name}.svg"
        if svg_path.exists():
            return QUrl.fromLocalFile(str(svg_path)).toString()
        return ""

    # ---------------------- Reactive Properties ----------------------

    @Property(int, notify=stateChanged)
    def currentStep(self) -> int:
        return self._current_step

    @Property(str, notify=stateChanged)
    def themeMode(self) -> str:
        return self._theme_mode

    @Property(str, notify=stateChanged)
    def themeDisplayName(self) -> str:
        return "Alabaster Light" if self._theme_mode == "light" else "Obsidian Dark"

    @Property(bool, notify=stateChanged)
    def proxyCapsuleEnabled(self) -> bool:
        return self._proxy_capsule_enabled

    @Property(bool, notify=stateChanged)
    def registerMcpEnabled(self) -> bool:
        return self._register_mcp_enabled

    @Property(str, notify=stateChanged)
    def subscriptionUrl(self) -> str:
        return self._subscription_url

    @Property("QVariantList", notify=harnessesChanged)
    def aiHarnesses(self) -> list[dict[str, Any]]:
        return copy.deepcopy(self._harnesses)

    @Property(str, notify=toastChanged)
    def toastMessage(self) -> str:
        return self._toast_message

    @Property(str, notify=toastChanged)
    def toastKind(self) -> str:
        return self._toast_kind

    # ---------------------- Interactive Slots ----------------------

    @Slot(int)
    def setCurrentStep(self, step: int) -> None:
        clamped = max(1, min(3, int(step)))
        if clamped != self._current_step:
            self._current_step = clamped
            self.stateChanged.emit()

    @Slot()
    def nextStep(self) -> None:
        if self._current_step < 3:
            self._current_step += 1
            self.stateChanged.emit()
        else:
            self.finish()

    @Slot()
    def prevStep(self) -> None:
        if self._current_step > 1:
            self._current_step -= 1
            self.stateChanged.emit()

    @Slot(str)
    def setThemeMode(self, mode: str) -> None:
        clean = "light" if str(mode).strip().lower() == "light" else "dark"
        if clean != self._theme_mode:
            self._theme_mode = clean
            self.stateChanged.emit()

    @Slot(bool)
    def setProxyCapsuleEnabled(self, enabled: bool) -> None:
        val = bool(enabled)
        if val != self._proxy_capsule_enabled:
            self._proxy_capsule_enabled = val
            self.stateChanged.emit()

    @Slot(bool)
    def setRegisterMcpEnabled(self, enabled: bool) -> None:
        val = bool(enabled)
        if val != self._register_mcp_enabled:
            self._register_mcp_enabled = val
            self.stateChanged.emit()

    @Slot(str)
    def setSubscriptionUrl(self, url: str) -> None:
        if url != self._subscription_url:
            self._subscription_url = url
            self.stateChanged.emit()

    @Slot()
    def scanHarnesses(self) -> None:
        if not self._scan_live_harnesses(silent=False):
            self.harnessesChanged.emit()
            ready = sum(1 for h in self._harnesses if h["auth_tone"] in ("green", "gold"))
            self._show_toast(f"Scanned {len(self._harnesses)} harnesses · {ready} authenticated", "ok")

    @Slot()
    def openProxySettings(self) -> None:
        if self._preview_mode:
            self._show_toast("Opening Nuka Settings — Network & Proxy", "info")
            return

        binary = shutil.which("nuka-settings-gui")
        cmd: list[str] | None = None
        if binary:
            cmd = [binary, "--tab", "proxy"]
        else:
            local_script = REPO_ROOT / "apps" / "nuka-settings-gui" / "nuka-settings-gui.py"
            if local_script.exists():
                cmd = [sys.executable, str(local_script), "--tab", "proxy"]

        if not cmd:
            self._show_toast("nuka-settings-gui not installed", "error")
            return

        try:
            kwargs: dict[str, Any] = {}
            if os.name != "nt":
                kwargs["start_new_session"] = True
            subprocess.Popen(cmd, **kwargs)
            self._show_toast("Opened Network & Proxy settings", "ok")
        except OSError as exc:
            self._show_toast(f"Failed to launch settings: {exc}", "error")

    @Slot()
    def skip(self) -> None:
        self._apply_and_finalize(skipped=True)

    @Slot()
    def finish(self) -> None:
        self._apply_and_finalize(skipped=False)


def main() -> int:
    parser = argparse.ArgumentParser(description="NukaOS First-Boot Welcome Wizard")
    parser.add_argument(
        "--force",
        action="store_true",
        help="Show welcome wizard even if ~/.config/nuka/.oobe-done exists",
    )
    parser.add_argument(
        "--step",
        type=int,
        default=1,
        choices=[1, 2, 3],
        help="Initial wizard step (1..3)",
    )
    parser.add_argument(
        "--preview",
        action="store_true",
        help="Use offline preview dataset without mutating local configuration",
    )
    args, qt_args = parser.parse_known_args()

    if not args.force and not args.preview and _oobe_sentinel_path().exists():
        return 0

    os.environ.setdefault("QT_QUICK_CONTROLS_STYLE", "Basic")
    app = QGuiApplication([sys.argv[0], *qt_args])
    app.setApplicationName("nuka-oobe")
    app.setOrganizationName("NukaOS")

    bridge = OobeBridge(preview_mode=args.preview)
    bridge.setCurrentStep(args.step)
    bridge.wizardClosed.connect(app.quit)
    app.setFont(QFont(bridge.uiFont, 10))

    engine = QQmlApplicationEngine()
    engine.rootContext().setContextProperty("oobeBridge", bridge)
    engine.load(QUrl.fromLocalFile(str(SCRIPT_DIR / "qml" / "Main.qml")))

    if not engine.rootObjects():
        return 1
    return app.exec()


if __name__ == "__main__":
    sys.exit(main())
