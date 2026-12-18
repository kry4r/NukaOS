#!/usr/bin/env python3
"""NukaOS Native First-Boot Welcome Wizard (Qt6 QML + PySide6).

Matte Obsidian + Restrained Champagne Gold 3-step onboarding wizard:
  1 · Theme  — Polarity preview cards + 28px Top Bar essentials
  2 · Proxy  — Dedicated Mihomo TUN / mode + real Clash YAML detection & import
  3 · Ready  — Workstation shortcut sheet + live 3-item status strip + finish CTA
"""

from __future__ import annotations

import argparse
import atexit
import copy
from datetime import datetime, timezone
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import tomllib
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

PROTOCOL_ABBR: dict[str, str] = {
    "hysteria2": "hy2",
    "hysteria": "hy",
    "shadowsocks": "ss",
    "shadowsocksr": "ssr",
    "wireguard": "wg",
}

PROTOCOL_PRIORITY: dict[str, int] = {
    "vless": 0,
    "hy2": 1,
    "trojan": 2,
    "ss": 3,
    "vmess": 4,
    "tuic": 5,
    "anytls": 6,
    "wg": 7,
    "socks5": 8,
    "http": 9,
}

PROXY_MODES = ("rule", "global", "direct")


def _oobe_sentinel_path() -> Path:
    return Path.home() / ".config" / "nuka" / ".oobe-done"


def _shell_config_path() -> Path:
    env_override = os.environ.get("NUKA_SHELL_CONFIG", "").strip()
    if env_override:
        return Path(env_override).expanduser()
    return Path.home() / ".config" / "quickshell" / "nuka" / "shell-config.json"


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


def _write_text_atomic(path: Path, content: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_suffix(path.suffix + ".tmp")
    tmp.write_text(content, encoding="utf-8", newline="\n")
    tmp.replace(path)


def _write_json_atomic(path: Path, payload: dict[str, Any]) -> None:
    content = json.dumps(payload, indent=2, ensure_ascii=False) + "\n"
    _write_text_atomic(path, content)


def _read_json_dict(path: Path) -> dict[str, Any]:
    if not path.exists():
        return {}
    try:
        parsed = json.loads(path.read_text(encoding="utf-8"))
        return parsed if isinstance(parsed, dict) else {}
    except Exception:  # noqa: BLE001
        return {}


def _short_clash_client(client: str) -> str:
    clean = client.strip()
    if clean.lower() == "clash verge rev":
        return "Clash Verge"
    if clean.endswith(" Rev"):
        return clean[:-4].strip()
    return clean or "Clash"


def _ordered_protocol_abbrs(protocols_raw: Any) -> list[str]:
    names: list[str] = []
    if isinstance(protocols_raw, dict):
        names = [str(k).strip().lower() for k in protocols_raw if str(k).strip()]
    elif isinstance(protocols_raw, list):
        names = [str(item).strip().lower() for item in protocols_raw if str(item).strip()]

    abbrs: list[str] = []
    for proto in names:
        short = PROTOCOL_ABBR.get(proto, proto)
        if short not in abbrs:
            abbrs.append(short)

    abbrs.sort(key=lambda p: (PROTOCOL_PRIORITY.get(p, 50), p))
    return abbrs


def _format_protocols_inline(protocols_raw: Any, sep: str = " / ", max_items: int = 4) -> str:
    abbrs = _ordered_protocol_abbrs(protocols_raw)
    if not abbrs:
        return ""
    if len(abbrs) <= max_items:
        return sep.join(abbrs)
    return f"{sep.join(abbrs[:max_items])}+{len(abbrs) - max_items}"


def _format_imported_badge(node_count: int, protocols_raw: Any = None) -> str:
    unit = "node" if node_count == 1 else "nodes"
    proto_text = _format_protocols_inline(protocols_raw, sep="/", max_items=3)
    if proto_text:
        return f"Imported · {node_count} {unit} ({proto_text})"
    return f"Imported · {node_count} {unit}"


def _normalize_local_path(raw: str) -> Path:
    text = raw.strip().strip('"').strip("'")
    if text.startswith("file://"):
        local = QUrl(text).toLocalFile()
        if local:
            return Path(local)
    return Path(text).expanduser()


def _is_local_yaml_input(raw: str) -> bool:
    text = raw.strip().strip('"').strip("'")
    if not text:
        return False
    lower = text.lower()
    if lower.startswith(("http://", "https://")):
        return False
    if lower.startswith("file://") or lower.endswith((".yaml", ".yml")):
        return True
    try:
        return _normalize_local_path(text).is_file()
    except OSError:
        return False


def _update_policy_toml_scalars(path: Path, tun_enabled: bool, mode: str) -> None:
    """Update top-level `tun_enabled` and `mode` keys in policy.toml while preserving all tables."""
    clean_mode = mode if mode in PROXY_MODES else "rule"
    tun_line = f"tun_enabled = {'true' if tun_enabled else 'false'}"
    mode_line = f'mode = "{clean_mode}"'

    if not path.exists():
        _write_text_atomic(path, f"{tun_line}\n{mode_line}\n")
        return

    raw = path.read_text(encoding="utf-8")
    lines = raw.splitlines()
    split_idx = len(lines)
    for i, line in enumerate(lines):
        if line.lstrip().startswith("["):
            split_idx = i
            break

    header = lines[:split_idx]
    body = lines[split_idx:]

    new_header: list[str] = []
    saw_tun = False
    saw_mode = False
    for line in header:
        if re.match(r"^\s*tun_enabled\s*=", line):
            new_header.append(tun_line)
            saw_tun = True
        elif re.match(r"^\s*mode\s*=", line):
            new_header.append(mode_line)
            saw_mode = True
        else:
            new_header.append(line)

    while new_header and not new_header[-1].strip():
        new_header.pop()

    if not saw_tun:
        new_header.append(tun_line)
    if not saw_mode:
        new_header.append(mode_line)

    if body:
        new_header.append("")
        merged = [*new_header, *body]
    else:
        merged = new_header

    _write_text_atomic(path, "\n".join(merged).rstrip("\n") + "\n")


class OobeBridge(QObject):
    """Reactive Qt/QML bridge for the NukaOS 3-Step First-Boot Welcome Wizard."""

    stateChanged = Signal()
    proxyChanged = Signal()
    toastChanged = Signal()
    openClashFileDialogRequested = Signal()
    wizardClosed = Signal()

    def __init__(self, preview_mode: bool = False, parent: QObject | None = None) -> None:
        super().__init__(parent)
        self._preview_mode = preview_mode
        self._preview_policy_dir: Path | None = None
        self._ui_font, self._mono_font = _resolve_fonts()
        self._logo_url = _resolve_logo_url()
        self._wallpaper_url = _resolve_wallpaper_url()

        # Step 1 (Theme & Top Bar essentials)
        self._current_step = 1
        self._theme_mode = "dark"
        self._proxy_capsule_enabled = True
        self._battery_percent_enabled = True

        # Step 2 (Proxy & Clash)
        self._proxy_tun_enabled = True
        self._proxy_mode = "rule"
        self._subscription_url = ""
        self._subscription_saved = False
        self._detected_clash_profiles: list[dict[str, Any]] = []
        self._detected_clash_paths: list[str] = []
        self._imported_clash_badge = ""
        self._imported_clash_nodes = 0
        self._imported_clash_index = -1

        self._toast_message = ""
        self._toast_kind = "ok"
        self._toast_timer = QTimer(self)
        self._toast_timer.setSingleShot(True)
        self._toast_timer.timeout.connect(self._clear_toast)

        atexit.register(self.cleanup)
        self._hydrate_initial_state()

    def cleanup(self) -> None:
        if self._preview_policy_dir is not None and self._preview_policy_dir.exists():
            shutil.rmtree(self._preview_policy_dir, ignore_errors=True)
            self._preview_policy_dir = None

    # ---------------------- Helpers ----------------------

    def _resolve_proxy_policy_path(self) -> Path:
        if self._preview_mode:
            if self._preview_policy_dir is None:
                self._preview_policy_dir = Path(tempfile.mkdtemp(prefix="nuka-oobe-preview-"))
            return self._preview_policy_dir / "policy.toml"
        env_override = os.environ.get("NUKA_PROXY_POLICY", "").strip()
        if env_override:
            return Path(env_override).expanduser()
        return Path.home() / ".config" / "nuka" / "proxy" / "policy.toml"

    def _run_cli(
        self,
        binary: str,
        args: list[str],
        timeout: float = 8.0,
        allow_in_preview: bool = False,
    ) -> tuple[bool, str]:
        if self._preview_mode and not allow_in_preview:
            return False, "preview-mode"
        cmd_base = _resolve_binary(binary)
        if not cmd_base:
            return False, f"{binary} binary not found"
        try:
            kwargs: dict[str, Any] = {
                "capture_output": True,
                "text": True,
                "encoding": "utf-8",
                "errors": "replace",
                "timeout": timeout,
                "check": False,
            }
            no_window = getattr(subprocess, "CREATE_NO_WINDOW", 0)
            if os.name == "nt" and no_window:
                kwargs["creationflags"] = no_window
            proc = subprocess.run([*cmd_base, *args], **kwargs)
            if proc.returncode == 0:
                return True, proc.stdout.strip()
            err = (proc.stderr or proc.stdout).strip()
            return False, err or f"exit {proc.returncode}"
        except Exception as exc:  # noqa: BLE001
            return False, str(exc)

    def _hydrate_initial_state(self) -> None:
        if not self._preview_mode:
            shell_cfg = _read_json_dict(_shell_config_path())
            if "showProxyCapsule" in shell_cfg:
                self._proxy_capsule_enabled = bool(shell_cfg["showProxyCapsule"])
            if "showBatteryPercent" in shell_cfg:
                self._battery_percent_enabled = bool(shell_cfg["showBatteryPercent"])

            theme_state = Path.home() / ".config" / "nuka" / "theme-state.toml"
            if theme_state.exists():
                try:
                    raw = theme_state.read_text(encoding="utf-8").lower()
                    if "light" in raw:
                        self._theme_mode = "light"
                except OSError:
                    pass

            self._hydrate_existing_proxy_policy()

        # Always run real read-only Clash detection (including in --preview mode).
        self._detect_local_clash(silent=True)

    def _hydrate_existing_proxy_policy(self) -> None:
        policy_path = self._resolve_proxy_policy_path()
        if not policy_path.exists():
            return
        try:
            parsed = tomllib.loads(policy_path.read_text(encoding="utf-8"))
            if "tun_enabled" in parsed:
                self._proxy_tun_enabled = bool(parsed["tun_enabled"])
            raw_mode = str(parsed.get("mode") or "").strip().lower()
            if raw_mode in PROXY_MODES:
                self._proxy_mode = raw_mode
        except Exception:  # noqa: BLE001
            pass

        ok, out = self._run_cli(
            "nuka-proxy",
            ["--policy", str(policy_path), "list-profiles", "--json"],
            allow_in_preview=False,
        )
        if not ok or not out:
            return
        try:
            profiles = json.loads(out)
        except json.JSONDecodeError:
            return
        if not isinstance(profiles, list) or not profiles:
            return

        enabled = [p for p in profiles if isinstance(p, dict) and p.get("enabled", True)]
        if not enabled:
            return
        total_nodes = sum(int(p.get("node_count", 0)) for p in enabled)
        all_protos: list[str] = []
        for prof in enabled:
            protos = prof.get("protocols")
            if isinstance(protos, list):
                all_protos.extend(str(x) for x in protos)
        if total_nodes > 0:
            self._imported_clash_nodes = total_nodes
            self._imported_clash_badge = _format_imported_badge(total_nodes, all_protos)

    def _persist_proxy_policy_settings(self) -> bool:
        policy_path = self._resolve_proxy_policy_path()
        try:
            _update_policy_toml_scalars(policy_path, self._proxy_tun_enabled, self._proxy_mode)
        except OSError:
            return False
        ok, _ = self._run_cli(
            "nuka-proxy",
            ["--policy", str(policy_path), "validate", "--json"],
            allow_in_preview=True,
        )
        return ok

    def _detect_local_clash(self, silent: bool = True) -> bool:
        ok, out = self._run_cli(
            "nuka-proxy",
            ["detect-clash", "--json"],
            allow_in_preview=True,
        )
        if not ok or not out:
            self._detected_clash_profiles = []
            self._detected_clash_paths = []
            self.proxyChanged.emit()
            return False

        try:
            rows = json.loads(out)
        except json.JSONDecodeError:
            self._detected_clash_profiles = []
            self._detected_clash_paths = []
            self.proxyChanged.emit()
            return False

        if not isinstance(rows, list):
            rows = []

        safe_profiles: list[dict[str, Any]] = []
        real_paths: list[str] = []
        for entry in rows:
            if not isinstance(entry, dict):
                continue
            raw_path = str(entry.get("path") or "").strip()
            node_count = int(entry.get("node_count") or 0)
            if not raw_path or node_count <= 0:
                continue
            client = str(entry.get("client") or "Clash").strip()
            display_client = _short_clash_client(client)
            unit = "node" if node_count == 1 else "nodes"
            raw_protos = entry.get("protocols") if isinstance(entry.get("protocols"), list) else []
            ordered_protos = _ordered_protocol_abbrs(raw_protos)
            proto_line = _format_protocols_inline(raw_protos, sep=" / ", max_items=4)
            detail_line = f"{node_count} {unit} · {proto_line}" if proto_line else f"{node_count} {unit}"

            # Privacy-safe view model: NEVER expose raw paths, private filenames, or server IPs.
            safe_profiles.append(
                {
                    "client": client,
                    "display_client": display_client,
                    "node_count": node_count,
                    "protocols": ordered_protos,
                    "protocols_summary": proto_line,
                    "detail_line": detail_line,
                    "has_rules": bool(entry.get("has_rules", False)),
                    "has_dialer_proxy": bool(entry.get("has_dialer_proxy", False)),
                    "label": f"Import {display_client} ({node_count} {unit})",
                }
            )
            real_paths.append(raw_path)

        self._detected_clash_profiles = safe_profiles
        self._detected_clash_paths = real_paths
        self.proxyChanged.emit()

        if not silent and safe_profiles:
            self._show_toast(f"Detected {len(safe_profiles)} local Clash profile(s)", "info")
        return True

    def _import_clash_yaml_internal(
        self,
        path: Path,
        alias: str | None = None,
        detected_index: int = -1,
    ) -> bool:
        if not path.is_file():
            self._show_toast("Clash YAML file not found", "error")
            return False

        policy_path = self._resolve_proxy_policy_path()
        args = ["--policy", str(policy_path), "import-yaml", str(path)]
        clean_alias = (alias or "").strip()
        if clean_alias:
            args.extend(["--name", clean_alias])
        args.append("--json")

        # Allowed in preview mode because _resolve_proxy_policy_path() uses an isolated temp dir.
        ok, out = self._run_cli("nuka-proxy", args, timeout=12.0, allow_in_preview=True)
        if not ok:
            self._show_toast("Failed to import Clash YAML (invalid or empty proxies)", "error")
            return False

        try:
            summary = json.loads(out)
        except json.JSONDecodeError:
            self._show_toast("Invalid import summary from nuka-proxy", "error")
            return False

        if not isinstance(summary, dict):
            self._show_toast("Unexpected import response from nuka-proxy", "error")
            return False

        # Ensure user's chosen TUN + mode preferences stay reflected in policy.toml.
        self._persist_proxy_policy_settings()

        node_count = int(summary.get("imported_nodes") or 0)
        protocols = summary.get("protocols")
        if not protocols and isinstance(summary.get("profile"), dict):
            protocols = summary["profile"].get("protocols")

        self._imported_clash_nodes = node_count
        self._imported_clash_badge = _format_imported_badge(node_count, protocols)
        self._imported_clash_index = detected_index
        self.proxyChanged.emit()

        unit = "node" if node_count == 1 else "nodes"
        self._show_toast(f"Imported {node_count} {unit} into NukaOS proxy policy", "ok")
        return True

    def _show_toast(self, message: str, kind: str = "ok") -> None:
        self._toast_message = message
        self._toast_kind = kind
        self.toastChanged.emit()
        self._toast_timer.start(3200)

    def _clear_toast(self) -> None:
        self._toast_message = ""
        self.toastChanged.emit()

    def _persist_shell_config(self) -> None:
        shell_cfg_path = _shell_config_path()
        cfg = copy.deepcopy(DEFAULT_SHELL_CONFIG)
        cfg.update(_read_json_dict(shell_cfg_path))
        cfg["showProxyCapsule"] = bool(self._proxy_capsule_enabled)
        cfg["showBatteryPercent"] = bool(self._battery_percent_enabled)
        _write_json_atomic(shell_cfg_path, cfg)

    def _persist_subscription_url(self) -> None:
        url = self._subscription_url.strip()
        if not url or not url.lower().startswith(("http://", "https://")):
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
            "battery_percent": self._battery_percent_enabled,
            "proxy_tun_enabled": self._proxy_tun_enabled,
            "proxy_mode": self._proxy_mode,
            "imported_clash_nodes": self._imported_clash_nodes,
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
            if not skipped:
                self._persist_proxy_policy_settings()
                self._run_cli("nuka-proxy", ["mode", self._proxy_mode], timeout=2.0)
                raw_input = self._subscription_url.strip()
                if raw_input:
                    if _is_local_yaml_input(raw_input) and self._imported_clash_nodes == 0:
                        self.importClashYaml(raw_input)
                    else:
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
    def batteryPercentEnabled(self) -> bool:
        return self._battery_percent_enabled

    @Property(str, notify=stateChanged)
    def topBarReadySummary(self) -> str:
        return "28px Ready"

    @Property(bool, notify=proxyChanged)
    def proxyTunEnabled(self) -> bool:
        return self._proxy_tun_enabled

    @Property(str, notify=proxyChanged)
    def proxyMode(self) -> str:
        return self._proxy_mode

    @Property(str, notify=proxyChanged)
    def proxyHeaderBadge(self) -> str:
        if self._imported_clash_badge:
            return self._imported_clash_badge
        if self._subscription_saved:
            return "Subscription ready"
        mode_label = self._proxy_mode.title()
        if self._proxy_mode == "direct":
            return "Direct · Local"
        return f"{mode_label} · {'TUN' if self._proxy_tun_enabled else 'Mixed'}"

    @Property(str, notify=proxyChanged)
    def proxyHeaderTone(self) -> str:
        if self._imported_clash_badge or self._subscription_saved:
            return "green"
        if self._proxy_mode != "direct" and self._proxy_tun_enabled:
            return "gold"
        return "slate"

    @Property(str, notify=proxyChanged)
    def proxyReadySummary(self) -> str:
        if self._imported_clash_nodes > 0:
            unit = "node" if self._imported_clash_nodes == 1 else "nodes"
            return f"Imported · {self._imported_clash_nodes} {unit}"
        if self._subscription_saved:
            return "Subscribed"
        mode_label = self._proxy_mode.title()
        if self._proxy_mode == "direct":
            return "Direct"
        return f"{mode_label} · TUN" if self._proxy_tun_enabled else mode_label

    @Property(str, notify=proxyChanged)
    def subscriptionUrl(self) -> str:
        return self._subscription_url

    @Property("QVariantList", notify=proxyChanged)
    def detectedClashProfiles(self) -> list[dict[str, Any]]:
        return copy.deepcopy(self._detected_clash_profiles)

    @Property("QVariantList", notify=proxyChanged)
    def topDetectedClashProfiles(self) -> list[dict[str, Any]]:
        return copy.deepcopy(self._detected_clash_profiles[:3])

    @Property(str, notify=proxyChanged)
    def importedClashBadge(self) -> str:
        return self._imported_clash_badge

    @Property(int, notify=proxyChanged)
    def importedClashNodes(self) -> int:
        return self._imported_clash_nodes

    @Property(int, notify=proxyChanged)
    def importedClashIndex(self) -> int:
        return self._imported_clash_index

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
    def setBatteryPercentEnabled(self, enabled: bool) -> None:
        val = bool(enabled)
        if val != self._battery_percent_enabled:
            self._battery_percent_enabled = val
            self.stateChanged.emit()

    @Slot(bool)
    def setProxyTunEnabled(self, enabled: bool) -> None:
        val = bool(enabled)
        if val != self._proxy_tun_enabled:
            self._proxy_tun_enabled = val
            self._persist_proxy_policy_settings()
            self.proxyChanged.emit()

    @Slot(str)
    def setProxyMode(self, mode: str) -> None:
        clean = str(mode).strip().lower()
        if clean not in PROXY_MODES:
            return
        if clean != self._proxy_mode:
            self._proxy_mode = clean
            self._persist_proxy_policy_settings()
            if not self._preview_mode:
                self._run_cli("nuka-proxy", ["mode", clean], timeout=2.0)
            self.proxyChanged.emit()

    @Slot(str)
    def setSubscriptionUrl(self, url: str) -> None:
        if url != self._subscription_url:
            self._subscription_url = url
            if not url.strip():
                self._subscription_saved = False
            self.proxyChanged.emit()

    @Slot()
    def detectClashProfiles(self) -> None:
        self._detect_local_clash(silent=False)

    @Slot()
    def importClashYamlDialog(self) -> None:
        """Ask QML to open native QtQuick.Dialogs FileDialog for *.yaml / *.yml."""
        self.openClashFileDialogRequested.emit()

    @Slot()
    def submitProxyInput(self) -> None:
        """Import typed local YAML path, save subscription URL, or open FileDialog if empty."""
        raw = self._subscription_url.strip()
        if not raw:
            self.openClashFileDialogRequested.emit()
            return
        if raw.lower().startswith(("http://", "https://")):
            self._subscription_saved = True
            if not self._preview_mode:
                try:
                    self._persist_subscription_url()
                except OSError:
                    pass
            self.proxyChanged.emit()
            self._show_toast("Subscription URL saved", "ok")
            return
        self.importClashYaml(raw)

    @Slot(str, result=bool)
    def importClashYaml(self, raw_path: str) -> bool:
        path = _normalize_local_path(raw_path)
        return self._import_clash_yaml_internal(path, detected_index=-1)

    @Slot(int, result=bool)
    def importDetectedClash(self, index: int) -> bool:
        idx = int(index)
        if idx < 0 or idx >= len(self._detected_clash_paths):
            self._show_toast("Detected Clash profile unavailable", "error")
            return False
        path = Path(self._detected_clash_paths[idx])
        alias = self._detected_clash_profiles[idx].get("display_client", "Clash")
        return self._import_clash_yaml_internal(path, alias=str(alias), detected_index=idx)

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
        help="Run live read-only Clash detection with isolated temp storage without mutating ~/.config/nuka",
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
    rc = app.exec()
    bridge.cleanup()
    return rc


if __name__ == "__main__":
    sys.exit(main())
