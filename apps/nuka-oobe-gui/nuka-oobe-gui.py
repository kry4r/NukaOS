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

from PySide6.QtCore import Property, QFileSystemWatcher, QObject, QTimer, QUrl, Signal, Slot
from PySide6.QtGui import QFont, QFontDatabase, QGuiApplication
from PySide6.QtQml import QQmlApplicationEngine

SCRIPT_DIR = Path(__file__).resolve().parent
REPO_ROOT = SCRIPT_DIR.parent.parent
NUKA_CONFIG_DIR = Path.home() / ".config" / "nuka"

DARK_PALETTE: dict[str, str] = {
    "bgWindow": "#09090D",
    "bgBackdrop": "#08080C",
    "bgBackdropTint": "#2205050A",
    "bgTopBar": "#EE0D0D13",
    "borderTopBar": "#20202B",
    "bgWizard": "#13131A",
    "bgToolbar": "#13131A",
    "bgSidebar": "#111116",
    "bgList": "#13131B",
    "bgSurface": "#181822",
    "bgSurfaceAlt": "#13131B",
    "bgSurfaceHover": "#1E1E2B",
    "bgSurfacePressed": "#232332",
    "bgInput": "#111118",
    "bgSelected": "#221D11",
    "bgPill": "#1B1B25",
    "bgPillHover": "#232330",
    "bgToast": "#1B1B26",
    "bgKeycap": "#111118",
    "border": "#282834",
    "borderHover": "#424256",
    "borderCompleted": "#3B3420",
    "divider": "#242430",
    "subDivider": "#22222F",
    "shadowOuter": "#38000000",
    "shadowInner": "#4C000000",
    "gold": "#D4AF37",
    "goldHover": "#E0BD49",
    "goldPressed": "#C29D2B",
    "goldBright": "#E6C665",
    "goldText": "#E8C96B",
    "goldFg": "#111116",
    "goldTintBg": "#211C11",
    "goldTintHover": "#2A2313",
    "goldTintPressed": "#2F2715",
    "goldTintBorder": "#675423",
    "selectionBg": "#4A3E1B",
    "selectionFg": "#FFFFFF",
    "textPrimary": "#F4F4F6",
    "textBody": "#EAEAF0",
    "textSecondary": "#B0B0C0",
    "textMuted": "#848496",
    "statusOk": "#66CC8A",
    "statusOkDot": "#54C47C",
    "statusOkBg": "#14271C",
    "statusOkBorder": "#28583B",
    "statusWarn": "#E5B54F",
    "statusDanger": "#E58787",
    "statusDangerBg": "#1C1214",
    "statusDangerBorder": "#7A343B",
    "switchOffBg": "#252532",
    "switchOffHover": "#303040",
    "switchOffBorder": "#343444",
    "switchKnobOff": "#C4C4D2",
}

LIGHT_PALETTE: dict[str, str] = {
    "bgWindow": "#F3F2ED",
    "bgBackdrop": "#ECEAE4",
    "bgBackdropTint": "#12FFFFFF",
    "bgTopBar": "#EEF5F4F0",
    "borderTopBar": "#DDDAD2",
    "bgWizard": "#F6F5F1",
    "bgToolbar": "#F3F2ED",
    "bgSidebar": "#F1F0EB",
    "bgList": "#F2F1EC",
    "bgSurface": "#FFFFFF",
    "bgSurfaceAlt": "#EFECE5",
    "bgSurfaceHover": "#F6F5F1",
    "bgSurfacePressed": "#E9E7DF",
    "bgInput": "#FFFFFF",
    "bgSelected": "#F5EFE0",
    "bgPill": "#ECEAE3",
    "bgPillHover": "#E2E0D8",
    "bgToast": "#FFFFFF",
    "bgKeycap": "#FAF9F6",
    "border": "#DFDDD5",
    "borderHover": "#C6C3B8",
    "borderCompleted": "#D6C082",
    "divider": "#E4E2DA",
    "subDivider": "#EBE9E2",
    "shadowOuter": "#18101018",
    "shadowInner": "#24101018",
    "gold": "#B59030",
    "goldHover": "#C29C39",
    "goldPressed": "#997822",
    "goldBright": "#8A6510",
    "goldText": "#8A6510",
    "goldFg": "#FFFFFF",
    "goldTintBg": "#F5EFE0",
    "goldTintHover": "#EDE3C8",
    "goldTintPressed": "#E5D7B2",
    "goldTintBorder": "#D6C082",
    "selectionBg": "#E9D9A4",
    "selectionFg": "#121216",
    "textPrimary": "#15151C",
    "textBody": "#24242E",
    "textSecondary": "#525260",
    "textMuted": "#7A7A88",
    "statusOk": "#256336",
    "statusOkDot": "#2E8550",
    "statusOkBg": "#E7F4EC",
    "statusOkBorder": "#A9D5B7",
    "statusWarn": "#8A5E10",
    "statusDanger": "#A83333",
    "statusDangerBg": "#FCECEC",
    "statusDangerBorder": "#E5B2B5",
    "switchOffBg": "#D6D4CC",
    "switchOffHover": "#C8C6BC",
    "switchOffBorder": "#C2C0B6",
    "switchKnobOff": "#FFFFFF",
}

TRANSLATIONS: dict[str, dict[str, str]] = {
    "en": {
        "app_title": "Welcome to NukaOS",
        "step_network": "1 · Network",
        "step_display": "2 · Display",
        "step_lang": "3 · Input",
        "step_theme": "4 · Theme",
        "step_proxy": "5 · Proxy",
        "step_apps": "6 · Apps",
        "step_ready": "7 · Tour",
        "net_title": "Network",
        "display_title": "Display",
        "lang_title": "Language & Input",
        "apps_title": "Workstation",
        "skip": "Skip",
        "back": "Back",
        "continue": "Continue",
        "start_nukaos": "Start Using NukaOS",
        "welcome_title": "Welcome to NukaOS",
        "obsidian_dark": "Obsidian Dark",
        "alabaster_light": "Alabaster Light",
        "toggle_proxy_capsule": "28px Top Bar Proxy Capsule",
        "toggle_battery_pct": "Show Battery Percentage in Top Bar",
        "proxy_clash_title": "Proxy & Clash",
        "mihomo_tun": "Mihomo TUN",
        "mode_label": "Mode",
        "mode_rule": "Rule",
        "mode_global": "Global",
        "mode_direct": "Direct",
        "clash_import_header": "CLASH / MIHOMO YAML IMPORT",
        "optional": "Optional",
        "no_clash_detected": "No local Clash profiles detected",
        "import_yaml_file": "Import YAML File...",
        "import_yaml_dialog": "Import Clash / Mihomo YAML",
        "import_btn": "Import",
        "imported_btn": "Imported",
        "open_proxy_settings": "Open Proxy Settings",
        "ready_title": "Ready for Work",
        "status_theme": "Theme",
        "status_proxy": "Proxy",
        "status_top_bar": "Top Bar",
        "top_bar_ready": "28px Ready",
        "sc_launcher": "Launcher",
        "sc_ghostty": "Ghostty",
        "sc_files": "Nuka Files",
        "sc_mail": "Nuka Mail",
        "sc_settings": "Nuka Settings",
        "sc_theme": "Dark / Light",
        "sub_ready": "Subscription ready",
        "direct_local": "Direct · Local",
        "subscribed": "Subscribed",
        "sub_saved": "Subscription URL saved",
    },
    "zh": {
        "app_title": "欢迎使用 NukaOS",
        "step_network": "1 · 网络",
        "step_display": "2 · 显示",
        "step_lang": "3 · 输入法",
        "step_theme": "4 · 外观",
        "step_proxy": "5 · 代理",
        "step_apps": "6 · 软件",
        "step_ready": "7 · 演练",
        "net_title": "网络",
        "display_title": "显示",
        "lang_title": "语言与输入",
        "apps_title": "工作站套件",
        "skip": "跳过",
        "back": "上一步",
        "continue": "继续",
        "start_nukaos": "开始使用 NukaOS",
        "welcome_title": "欢迎使用 NukaOS",
        "obsidian_dark": "曜石深色",
        "alabaster_light": "雪花浅色",
        "toggle_proxy_capsule": "28px 顶栏代理状态胶囊",
        "toggle_battery_pct": "在顶栏显示电量百分比",
        "proxy_clash_title": "代理与 Clash",
        "mihomo_tun": "Mihomo TUN",
        "mode_label": "模式",
        "mode_rule": "规则",
        "mode_global": "全局",
        "mode_direct": "直连",
        "clash_import_header": "CLASH / MIHOMO YAML 导入",
        "optional": "可选",
        "no_clash_detected": "未检测到本地 Clash 配置",
        "import_yaml_file": "导入 YAML 文件...",
        "import_yaml_dialog": "导入 Clash / Mihomo YAML",
        "import_btn": "导入",
        "imported_btn": "已导入",
        "open_proxy_settings": "打开代理设置",
        "ready_title": "准备就绪",
        "status_theme": "主题",
        "status_proxy": "代理",
        "status_top_bar": "顶栏",
        "top_bar_ready": "28px 就绪",
        "sc_launcher": "Launcher",
        "sc_ghostty": "Ghostty",
        "sc_files": "Nuka Files",
        "sc_mail": "Nuka Mail",
        "sc_settings": "Nuka Settings",
        "sc_theme": "Dark / Light",
        "sub_ready": "订阅已就绪",
        "direct_local": "直连 · 本地",
        "subscribed": "已订阅",
        "sub_saved": "订阅链接已保存",
    },
}

_HEX_COLOR_RE = re.compile(r"#([0-9a-fA-F]{6})\b")


def _recolor_svg_for_light(name: str, svg_text: str) -> str:
    if name in ("check-dark", "arrow-right-dark"):
        return re.sub(r"#111116|#0[eE]0[eE]13", "#FFFFFF", svg_text)
    if name == "sliders":
        svg_text = re.sub(r"#181822", "#FFFFFF", svg_text, flags=re.IGNORECASE)

    exact = {
        "#d4af37": "#9C7614",
        "#66cc8a": "#256336",
        "#7fb88a": "#256336",
    }

    def _sub(match: re.Match[str]) -> str:
        raw = match.group(0).lower()
        if raw in exact:
            return exact[raw]
        hex_val = match.group(1)
        r = int(hex_val[0:2], 16)
        g = int(hex_val[2:4], 16)
        b = int(hex_val[4:6], 16)
        if max(r, g, b) - min(r, g, b) <= 32:
            lum = (0.299 * r + 0.587 * g + 0.114 * b) / 255.0
            if lum >= 0.68:
                return "#242430"
            if lum >= 0.56:
                return "#424252"
            if lum >= 0.38:
                return "#5A5A6C"
        return match.group(0)

    return _HEX_COLOR_RE.sub(_sub, svg_text)


def _detect_theme_is_dark(override: str | None = None) -> bool:
    if override:
        norm = override.strip().lower()
        if norm in ("dark", "light"):
            return norm == "dark"
    gpui_path = NUKA_CONFIG_DIR / "gpui-theme.json"
    if gpui_path.is_file():
        try:
            data = json.loads(gpui_path.read_text(encoding="utf-8"))
            if isinstance(data, dict):
                if "is_dark" in data:
                    return bool(data["is_dark"])
                mode = str(data.get("mode") or "").strip().lower()
                if mode in ("dark", "light"):
                    return mode == "dark"
        except (OSError, json.JSONDecodeError):
            pass
    state_path = NUKA_CONFIG_DIR / "theme-state.toml"
    if state_path.is_file():
        try:
            text = state_path.read_text(encoding="utf-8")
            m = re.search(r'^\s*mode\s*=\s*["\']?(light|dark)["\']?', text, flags=re.IGNORECASE | re.MULTILINE)
            if m:
                return m.group(1).lower() != "light"
        except OSError:
            pass
    return True


def _detect_locale_is_zh(override: str | None = None) -> bool:
    if override:
        return override.strip().lower().startswith("zh")
    locale_path = NUKA_CONFIG_DIR / "locale.json"
    if locale_path.is_file():
        try:
            data = json.loads(locale_path.read_text(encoding="utf-8"))
            if isinstance(data, dict):
                raw_lang = str(data.get("lang") or data.get("locale") or data.get("language") or "").strip()
                if raw_lang:
                    return raw_lang.lower().startswith("zh")
        except (OSError, json.JSONDecodeError):
            pass
    env_lang = os.environ.get("LC_ALL") or os.environ.get("LC_MESSAGES") or os.environ.get("LANG") or "en_US.UTF-8"
    return env_lang.strip().lower().startswith("zh")

DEFAULT_SHELL_CONFIG: dict[str, Any] = {
    "barHeight": 28,
    "workspacesCount": 5,
    "showProxyCapsule": True,
    "showBatteryPercent": True,
    "clockFormat": "ddd MMM d · HH:mm",
}

WORKSTATION_SHORTCUTS: list[dict[str, str]] = [
    {"action_key": "sc_launcher", "icon": "launcher", "mod": "Super", "key": "Space"},
    {"action_key": "sc_ghostty", "icon": "terminal", "mod": "Super", "key": "Return"},
    {"action_key": "sc_files", "icon": "folder", "mod": "Super", "key": "E"},
    {"action_key": "sc_mail", "icon": "mail", "mod": "Super", "key": "M"},
    {"action_key": "sc_settings", "icon": "sliders", "mod": "Super", "key": ","},
    {"action_key": "sc_theme", "icon": "contrast", "mod": "Super", "key": "T"},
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


def _resolve_logo_url(is_dark: bool = True) -> str:
    fname = "nuka-logo-flat-dark.svg" if is_dark else "nuka-logo-flat-light.svg"
    candidates = [
        REPO_ROOT / "assets" / "logo" / fname,
        Path("/usr/share/nuka/logo") / fname,
        REPO_ROOT / "assets" / "logo" / "nuka-logo-flat-dark.svg",
        Path("/usr/share/nuka/logo/nuka-logo-flat-dark.svg"),
        Path("/usr/share/pixmaps/nukaos.svg"),
        SCRIPT_DIR / "icons" / fname,
        SCRIPT_DIR / "icons" / "nuka-logo-flat-dark.svg",
    ]
    for path in candidates:
        if path.exists():
            return QUrl.fromLocalFile(str(path)).toString()
    return ""


def _resolve_wallpaper_url(is_dark: bool = True) -> str:
    if is_dark:
        candidates = [
            REPO_ROOT / "installer-gui" / "assets" / "wallpaper-obsidian-gold.jpg",
            REPO_ROOT / "assets" / "wallpapers" / "nuka-obsidian.jpg",
            REPO_ROOT / "docs" / "design" / "installer" / "00-wallpaper-obsidian-gold.jpg",
            Path("/usr/share/sddm/themes/nuka/assets/wallpaper-obsidian-gold.jpg"),
            Path("/usr/share/nuka/wallpapers/nuka-obsidian.jpg"),
            Path("/usr/share/nuka/wallpapers/obsidian-gold.jpg"),
            Path("/usr/lib/nuka/installer-gui/assets/wallpaper-obsidian-gold.jpg"),
        ]
    else:
        candidates = [
            REPO_ROOT / "assets" / "wallpapers" / "nuka-alabaster.jpg",
            Path("/usr/share/nuka/wallpapers/nuka-alabaster.jpg"),
            Path("/usr/share/nuka/wallpapers/alabaster-gold.jpg"),
            REPO_ROOT / "installer-gui" / "assets" / "wallpaper-obsidian-gold.jpg",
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
    themeChanged = Signal()
    localeChanged = Signal()
    openClashFileDialogRequested = Signal()
    wizardClosed = Signal()

    def __init__(
        self,
        preview_mode: bool = False,
        theme_override: str | None = None,
        lang_override: str | None = None,
        watch_config: bool = True,
        parent: QObject | None = None,
    ) -> None:
        super().__init__(parent)
        self._preview_mode = preview_mode
        self._theme_override = theme_override
        self._preview_policy_dir: Path | None = None
        self._light_icon_dir: Path | None = None
        self._light_icon_cache: dict[str, str] = {}
        self._ui_font, self._mono_font = _resolve_fonts()

        # Step 1 (Network)
        self._current_step = 1
        self._network_connected = True
        self._network_summary = "Ethernet · Online"
        self._wifi_networks: list[dict[str, Any]] = [
            {"ssid": "NukaStudio-6G", "signal": 92, "security": "WPA3", "active": True},
            {"ssid": "Workstation-5G", "signal": 78, "security": "WPA2", "active": False},
        ]

        # Step 2 (Display & Accessibility)
        self._display_scale = "1.25"
        self._display_resolution_badge = "2560x1440 @ 144Hz"
        self._night_light_enabled = False
        self._high_contrast_enabled = False
        self._reduce_motion_enabled = False

        # Step 4 (Theme & Top Bar essentials)
        self._is_dark = _detect_theme_is_dark(theme_override)
        self._theme_mode = "dark" if self._is_dark else "light"
        self._user_picked_theme = False
        self._is_zh = _detect_locale_is_zh(lang_override)
        self._proxy_capsule_enabled = True
        self._battery_percent_enabled = True

        # Step 5 (Proxy & Firewall)
        self._firewall_enabled = True
        self._proxy_tun_enabled = True

        # Step 6 (Curated Workstation Packs — Issues #7, #13, #16)
        self._workstation_packs: list[dict[str, Any]] = [
            {
                "id": "flatpak-flathub",
                "icon": "flatpak",
                "title": "Flathub",
                "title_zh": "Flathub 应用",
                "tag": "Flatpak",
                "selected": True,
            },
            {
                "id": "workstation-containers",
                "icon": "containers",
                "title": "Dev Containers",
                "title_zh": "容器开发环境",
                "tag": "Docker",
                "selected": False,
            },
            {
                "id": "nvidia-cuda-compute",
                "icon": "cuda",
                "title": "NVIDIA CUDA",
                "title_zh": "NVIDIA CUDA",
                "tag": "CUDA",
                "selected": False,
            },
            {
                "id": "remote-desktop",
                "icon": "remote",
                "title": "Remote Desktop",
                "title_zh": "远程桌面",
                "tag": "Sunshine",
                "selected": False,
            },
        ]
        self._tour_done: set[int] = set()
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

        self._watcher: QFileSystemWatcher | None = None
        self._watch_debounce = QTimer(self)
        self._watch_debounce.setSingleShot(True)
        self._watch_debounce.setInterval(80)
        self._watch_debounce.timeout.connect(self._reload_runtime_config)
        if watch_config:
            self._setup_config_watcher()

        atexit.register(self.cleanup)
        self._hydrate_initial_state()

    def cleanup(self) -> None:
        if self._preview_policy_dir is not None and self._preview_policy_dir.exists():
            shutil.rmtree(self._preview_policy_dir, ignore_errors=True)
            self._preview_policy_dir = None
        if self._light_icon_dir is not None and self._light_icon_dir.exists():
            shutil.rmtree(self._light_icon_dir, ignore_errors=True)
            self._light_icon_dir = None

    def _setup_config_watcher(self) -> None:
        self._watcher = QFileSystemWatcher(self)
        self._watcher.directoryChanged.connect(lambda _p: self._watch_debounce.start())
        self._watcher.fileChanged.connect(lambda _p: self._watch_debounce.start())
        self._refresh_watched_paths()

    def _refresh_watched_paths(self) -> None:
        if self._watcher is None:
            return
        targets: list[Path] = [
            NUKA_CONFIG_DIR,
            NUKA_CONFIG_DIR / "gpui-theme.json",
            NUKA_CONFIG_DIR / "theme-state.toml",
            NUKA_CONFIG_DIR / "locale.json",
        ]
        if not NUKA_CONFIG_DIR.exists() and NUKA_CONFIG_DIR.parent.exists():
            targets.append(NUKA_CONFIG_DIR.parent)
        existing = set(self._watcher.directories()) | set(self._watcher.files())
        for path in targets:
            if path.exists():
                p_str = str(path)
                if p_str not in existing:
                    self._watcher.addPath(p_str)

    def _reload_runtime_config(self) -> None:
        self._refresh_watched_paths()
        if not self._user_picked_theme and self._theme_override is None:
            new_dark = _detect_theme_is_dark(None)
            if new_dark != self._is_dark:
                self._is_dark = new_dark
                self._theme_mode = "dark" if new_dark else "light"
                self.themeChanged.emit()
                self.stateChanged.emit()
        new_zh = _detect_locale_is_zh(None)
        if new_zh != self._is_zh:
            self._is_zh = new_zh
            self.localeChanged.emit()
            self.stateChanged.emit()
            self.proxyChanged.emit()

    def _tr(self, key: str) -> str:
        table = TRANSLATIONS["zh" if self._is_zh else "en"]
        return table.get(key, TRANSLATIONS["en"].get(key, key))

    def _palette(self) -> dict[str, str]:
        return DARK_PALETTE if self._is_dark else LIGHT_PALETTE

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

            if self._theme_override is None:
                self._is_dark = _detect_theme_is_dark(None)
                self._theme_mode = "dark" if self._is_dark else "light"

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
            parsed_profs = json.loads(out)
        except json.JSONDecodeError:
            return
        if isinstance(parsed_profs, dict):
            profiles = parsed_profs.get("profiles") or []
        elif isinstance(parsed_profs, list):
            profiles = parsed_profs
        else:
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

    def _persist_subscription_url(self) -> bool:
        url = self._subscription_url.strip()
        if not url or not url.lower().startswith(("http://", "https://")):
            return False
        policy_path = self._resolve_proxy_policy_path()
        ok, out = self._run_cli(
            "nuka-proxy",
            [
                "--policy", str(policy_path),
                "add-subscription",
                "--name", "Primary Subscription",
                "--url", url,
                "--json",
            ],
            timeout=25.0,
            allow_in_preview=False,
        )
        if not ok:
            self._show_toast(f"Subscription failed: {out[:70]}", "error")
            return False
        try:
            summary = json.loads(out)
            if isinstance(summary, dict):
                node_count = int(summary.get("imported_nodes") or 0)
                protocols = summary.get("protocols") or (
                    summary.get("profile", {}).get("protocols")
                    if isinstance(summary.get("profile"), dict)
                    else []
                )
                self._imported_clash_nodes = node_count
                self._imported_clash_badge = _format_imported_badge(node_count, protocols)
        except json.JSONDecodeError:
            pass
        self._subscription_saved = True
        self._persist_proxy_policy_settings()
        return True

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
                # Persist accessibility overrides if changed
                a11y_path = NUKA_CONFIG_DIR / "accessibility.toml"
                a11y_path.parent.mkdir(parents=True, exist_ok=True)
                a11y_path.write_text(
                    f"font_scale = 1.00\n"
                    f"high_contrast = {'true' if self._high_contrast_enabled else 'false'}\n"
                    f"reduce_motion = {'true' if self._reduce_motion_enabled else 'false'}\n"
                    f"screen_reader = false\n"
                    f"magnifier_enabled = false\n"
                    f"magnifier_zoom = 1.50\n",
                    encoding="utf-8",
                    newline="\n",
                )
                self._run_cli("nuka-theme", ["apply", "--mode", mode])
                # Apply selected workstation packs asynchronously in background if opted in
                selected_ids = {p["id"] for p in self._workstation_packs if p.get("selected")}
                if "flatpak-flathub" in selected_ids and shutil.which("nuka-flatpak-setup"):
                    subprocess.Popen(["nuka-flatpak-setup"], start_new_session=True)
                if "workstation-containers" in selected_ids and shutil.which("nuka-workstation-packs"):
                    subprocess.Popen(["nuka-workstation-packs", "install", "containers"], start_new_session=True)
                if "nvidia-cuda-compute" in selected_ids and shutil.which("nuka-workstation-packs"):
                    subprocess.Popen(["nuka-workstation-packs", "install", "cuda"], start_new_session=True)
                self._persist_proxy_policy_settings()
                policy_path = self._resolve_proxy_policy_path()
                self._run_cli("nuka-proxy", ["--policy", str(policy_path), "mode", self._proxy_mode], timeout=2.0)
                raw_input = self._subscription_url.strip()
                if raw_input:
                    if _is_local_yaml_input(raw_input) and self._imported_clash_nodes == 0:
                        self.importClashYaml(raw_input)
                    elif not self._subscription_saved:
                        self._persist_subscription_url()
                if self._imported_clash_nodes > 0 or self._subscription_saved:
                    self._run_cli("nuka-proxy", ["--policy", str(policy_path), "apply", "--json"], timeout=8.0)
            try:
                self._write_sentinel(skipped=skipped)
            except OSError:
                pass
        self.wizardClosed.emit()

    # ---------------------- Font, Theme, Locale & Icon Properties ----------------------

    @Property(str, constant=True)
    def uiFont(self) -> str:
        return self._ui_font

    @Property(str, constant=True)
    def monoFont(self) -> str:
        return self._mono_font

    @Property(bool, notify=themeChanged)
    def isDark(self) -> bool:
        return self._is_dark

    @Property(str, notify=themeChanged)
    def themeKey(self) -> str:
        return "dark" if self._is_dark else "light"

    @Property(str, notify=themeChanged)
    def logoUrl(self) -> str:
        return _resolve_logo_url(self._is_dark)

    @Property(str, notify=themeChanged)
    def wallpaperUrl(self) -> str:
        return _resolve_wallpaper_url(self._is_dark)

    def _glass_asset(self, filename: str) -> str:
        variant = "obsidian" if self._is_dark else "alabaster"
        for base in (
            REPO_ROOT / "assets" / "wallpapers" / "glass" / variant,
            Path("/usr/share/nuka/wallpapers/glass") / variant,
            Path.home() / ".cache" / "nuka" / "glass" / "current",
        ):
            p = base / filename
            if p.is_file():
                return QUrl.fromLocalFile(str(p)).toString()
        return ""

    @Property(str, notify=themeChanged)
    def glassMip4Url(self) -> str:
        return self._glass_asset("mip4.jpg")

    @Property(str, notify=themeChanged)
    def glassMip8Url(self) -> str:
        return self._glass_asset("mip8.jpg")

    @Property(str, notify=themeChanged)
    def glassMip16Url(self) -> str:
        return self._glass_asset("mip16.jpg")

    @Property(str, notify=themeChanged)
    def glassGaussianUrl(self) -> str:
        return self._glass_asset("gaussian.jpg")

    @Property(str, notify=themeChanged)
    def glassProgressiveUrl(self) -> str:
        return self._glass_asset("progressive-bottom.jpg")

    @Property(str, notify=themeChanged)
    def bgWindow(self) -> str:
        return self._palette()["bgWindow"]

    @Property(str, notify=themeChanged)
    def bgBackdrop(self) -> str:
        return self._palette()["bgBackdrop"]

    @Property(str, notify=themeChanged)
    def bgBackdropTint(self) -> str:
        return self._palette()["bgBackdropTint"]

    @Property(str, notify=themeChanged)
    def bgTopBar(self) -> str:
        return self._palette()["bgTopBar"]

    @Property(str, notify=themeChanged)
    def borderTopBar(self) -> str:
        return self._palette()["borderTopBar"]

    @Property(str, notify=themeChanged)
    def bgWizard(self) -> str:
        return self._palette()["bgWizard"]

    @Property(str, notify=themeChanged)
    def bgToolbar(self) -> str:
        return self._palette()["bgToolbar"]

    @Property(str, notify=themeChanged)
    def bgSidebar(self) -> str:
        return self._palette()["bgSidebar"]

    @Property(str, notify=themeChanged)
    def bgList(self) -> str:
        return self._palette()["bgList"]

    @Property(str, notify=themeChanged)
    def bgSurface(self) -> str:
        return self._palette()["bgSurface"]

    @Property(str, notify=themeChanged)
    def bgSurfaceAlt(self) -> str:
        return self._palette()["bgSurfaceAlt"]

    @Property(str, notify=themeChanged)
    def bgSurfaceHover(self) -> str:
        return self._palette()["bgSurfaceHover"]

    @Property(str, notify=themeChanged)
    def bgSurfacePressed(self) -> str:
        return self._palette()["bgSurfacePressed"]

    @Property(str, notify=themeChanged)
    def bgInput(self) -> str:
        return self._palette()["bgInput"]

    @Property(str, notify=themeChanged)
    def bgSelected(self) -> str:
        return self._palette()["bgSelected"]

    @Property(str, notify=themeChanged)
    def bgPill(self) -> str:
        return self._palette()["bgPill"]

    @Property(str, notify=themeChanged)
    def bgPillHover(self) -> str:
        return self._palette()["bgPillHover"]

    @Property(str, notify=themeChanged)
    def bgToast(self) -> str:
        return self._palette()["bgToast"]

    @Property(str, notify=themeChanged)
    def bgKeycap(self) -> str:
        return self._palette()["bgKeycap"]

    @Property(str, notify=themeChanged)
    def border(self) -> str:
        return self._palette()["border"]

    @Property(str, notify=themeChanged)
    def borderHover(self) -> str:
        return self._palette()["borderHover"]

    @Property(str, notify=themeChanged)
    def borderCompleted(self) -> str:
        return self._palette()["borderCompleted"]

    @Property(str, notify=themeChanged)
    def divider(self) -> str:
        return self._palette()["divider"]

    @Property(str, notify=themeChanged)
    def subDivider(self) -> str:
        return self._palette()["subDivider"]

    @Property(str, notify=themeChanged)
    def shadowOuter(self) -> str:
        return self._palette()["shadowOuter"]

    @Property(str, notify=themeChanged)
    def shadowInner(self) -> str:
        return self._palette()["shadowInner"]

    @Property(str, notify=themeChanged)
    def gold(self) -> str:
        return self._palette()["gold"]

    @Property(str, notify=themeChanged)
    def goldHover(self) -> str:
        return self._palette()["goldHover"]

    @Property(str, notify=themeChanged)
    def goldPressed(self) -> str:
        return self._palette()["goldPressed"]

    @Property(str, notify=themeChanged)
    def goldBright(self) -> str:
        return self._palette()["goldBright"]

    @Property(str, notify=themeChanged)
    def goldText(self) -> str:
        return self._palette()["goldText"]

    @Property(str, notify=themeChanged)
    def goldFg(self) -> str:
        return self._palette()["goldFg"]

    @Property(str, notify=themeChanged)
    def goldTintBg(self) -> str:
        return self._palette()["goldTintBg"]

    @Property(str, notify=themeChanged)
    def goldTintHover(self) -> str:
        return self._palette()["goldTintHover"]

    @Property(str, notify=themeChanged)
    def goldTintPressed(self) -> str:
        return self._palette()["goldTintPressed"]

    @Property(str, notify=themeChanged)
    def goldTintBorder(self) -> str:
        return self._palette()["goldTintBorder"]

    @Property(str, notify=themeChanged)
    def selectionBg(self) -> str:
        return self._palette()["selectionBg"]

    @Property(str, notify=themeChanged)
    def selectionFg(self) -> str:
        return self._palette()["selectionFg"]

    @Property(str, notify=themeChanged)
    def textPrimary(self) -> str:
        return self._palette()["textPrimary"]

    @Property(str, notify=themeChanged)
    def textBody(self) -> str:
        return self._palette()["textBody"]

    @Property(str, notify=themeChanged)
    def textSecondary(self) -> str:
        return self._palette()["textSecondary"]

    @Property(str, notify=themeChanged)
    def textMuted(self) -> str:
        return self._palette()["textMuted"]

    @Property(str, notify=themeChanged)
    def statusOk(self) -> str:
        return self._palette()["statusOk"]

    @Property(str, notify=themeChanged)
    def statusOkDot(self) -> str:
        return self._palette()["statusOkDot"]

    @Property(str, notify=themeChanged)
    def statusOkBg(self) -> str:
        return self._palette()["statusOkBg"]

    @Property(str, notify=themeChanged)
    def statusOkBorder(self) -> str:
        return self._palette()["statusOkBorder"]

    @Property(str, notify=themeChanged)
    def statusWarn(self) -> str:
        return self._palette()["statusWarn"]

    @Property(str, notify=themeChanged)
    def statusDanger(self) -> str:
        return self._palette()["statusDanger"]

    @Property(str, notify=themeChanged)
    def statusDangerBg(self) -> str:
        return self._palette()["statusDangerBg"]

    @Property(str, notify=themeChanged)
    def statusDangerBorder(self) -> str:
        return self._palette()["statusDangerBorder"]

    @Property(str, notify=themeChanged)
    def switchOffBg(self) -> str:
        return self._palette()["switchOffBg"]

    @Property(str, notify=themeChanged)
    def switchOffHover(self) -> str:
        return self._palette()["switchOffHover"]

    @Property(str, notify=themeChanged)
    def switchOffBorder(self) -> str:
        return self._palette()["switchOffBorder"]

    @Property(str, notify=themeChanged)
    def switchKnobOff(self) -> str:
        return self._palette()["switchKnobOff"]

    @Property(bool, notify=localeChanged)
    def isZh(self) -> bool:
        return self._is_zh

    @Property(str, notify=localeChanged)
    def langKey(self) -> str:
        return "zh" if self._is_zh else "en"

    @Slot(str, result=str)
    @Slot(str, str, result=str)
    def tr(self, key: str, _lang: str = "") -> str:
        return self._tr(key)

    @Slot(str)
    def setLanguage(self, lang: str) -> None:
        new_zh = str(lang).strip().lower().startswith("zh")
        if new_zh != self._is_zh:
            self._is_zh = new_zh
            self.localeChanged.emit()
            self.stateChanged.emit()
            self.proxyChanged.emit()

    @Property("QVariantList", notify=stateChanged)
    def shortcuts(self) -> list[dict[str, Any]]:
        return [
            {
                "action": self._tr(sc["action_key"]),
                "icon": sc.get("icon", "sliders"),
                "mod": sc["mod"],
                "key": sc["key"],
                "tried": idx in self._tour_done,
            }
            for idx, sc in enumerate(WORKSTATION_SHORTCUTS)
        ]

    @Property(int, notify=stateChanged)
    def tourCompletedCount(self) -> int:
        return len(self._tour_done)

    @Slot(int)
    def markTourStepDone(self, index: int) -> None:
        idx = int(index)
        if 0 <= idx < len(WORKSTATION_SHORTCUTS):
            if idx in self._tour_done:
                self._tour_done.remove(idx)
            else:
                self._tour_done.add(idx)
            self.stateChanged.emit()

    @Property(bool, notify=stateChanged)
    def networkConnected(self) -> bool:
        return self._network_connected

    @Property(str, notify=stateChanged)
    def networkSummary(self) -> str:
        return self._network_summary

    @Property("QVariantList", notify=stateChanged)
    def wifiNetworks(self) -> list[dict[str, Any]]:
        return copy.deepcopy(self._wifi_networks)

    @Slot()
    def refreshWifiNetworks(self) -> None:
        if not self._preview_mode and os.name != "nt" and shutil.which("nmcli"):
            proc = subprocess.run(
                ["nmcli", "-t", "-f", "IN-USE,SSID,SIGNAL,SECURITY", "device", "wifi", "list"],
                capture_output=True, text=True, timeout=4.0, check=False,
            )
            if proc.returncode == 0:
                nets = []
                seen = set()
                for ln in proc.stdout.splitlines():
                    p = ln.split(":")
                    if len(p) >= 4 and p[1] and p[1] not in seen:
                        seen.add(p[1])
                        nets.append({"active": p[0].strip() == "*", "ssid": p[1], "signal": int(p[2]) if p[2].isdigit() else 0, "security": p[3] or "Open"})
                if nets:
                    self._wifi_networks = nets[:5]
                    self._network_connected = any(n["active"] for n in nets)
                    self._network_summary = next((f"Wi-Fi · {n['ssid']}" for n in nets if n["active"]), "Offline")
        self.stateChanged.emit()
        self._show_toast("Wi-Fi networks refreshed", "ok")

    @Slot(str, str)
    def connectWifi(self, ssid: str, password: str) -> None:
        clean = ssid.strip()
        if not clean:
            return
        if not self._preview_mode and os.name != "nt" and shutil.which("nmcli"):
            cmd = ["nmcli", "device", "wifi", "connect", clean]
            if password:
                cmd += ["password", password]
            proc = subprocess.run(cmd, capture_output=True, text=True, timeout=12.0, check=False)
            if proc.returncode != 0:
                self._show_toast("Wi-Fi connection failed", "error")
                return
        for row in self._wifi_networks:
            row["active"] = row["ssid"] == clean
        self._network_connected = True
        self._network_summary = f"Wi-Fi · {clean}"
        self.stateChanged.emit()
        self._show_toast(f"Connected to {clean}", "ok")

    @Property(str, notify=stateChanged)
    def displayScale(self) -> str:
        return self._display_scale

    @Property(str, notify=stateChanged)
    def displayResolutionBadge(self) -> str:
        return self._display_resolution_badge

    @Slot(str)
    def setDisplayScale(self, scale: str) -> None:
        self._display_scale = str(scale)
        if not self._preview_mode and os.name != "nt" and shutil.which("hyprctl"):
            subprocess.run(["hyprctl", "keyword", "monitor", f",preferred,auto,{self._display_scale}"], capture_output=True, timeout=2.0, check=False)
        self.stateChanged.emit()
        self._show_toast(f"Display scale -> {self._display_scale}x", "ok")

    @Property(bool, notify=stateChanged)
    def nightLightEnabled(self) -> bool:
        return self._night_light_enabled

    @Slot(bool)
    def setNightLightEnabled(self, enabled: bool) -> None:
        self._night_light_enabled = bool(enabled)
        if not self._preview_mode and os.name != "nt":
            if enabled and shutil.which("hyprsunset"):
                subprocess.Popen(["hyprsunset", "-t", "4200"], start_new_session=True)
            elif not enabled:
                subprocess.run(["pkill", "-x", "hyprsunset"], capture_output=True, timeout=2.0, check=False)
        self.stateChanged.emit()

    @Property(bool, notify=stateChanged)
    def highContrastEnabled(self) -> bool:
        return self._high_contrast_enabled

    @Slot(bool)
    def setHighContrastEnabled(self, enabled: bool) -> None:
        self._high_contrast_enabled = bool(enabled)
        self.stateChanged.emit()

    @Property(bool, notify=stateChanged)
    def reduceMotionEnabled(self) -> bool:
        return self._reduce_motion_enabled

    @Slot(bool)
    def setReduceMotionEnabled(self, enabled: bool) -> None:
        self._reduce_motion_enabled = bool(enabled)
        self.stateChanged.emit()

    @Slot(str)
    def setUiLanguage(self, code: str) -> None:
        self.setLanguage(code)
        if not self._preview_mode:
            NUKA_CONFIG_DIR.mkdir(parents=True, exist_ok=True)
            locale = "zh_CN.UTF-8" if self._is_zh else "en_US.UTF-8"
            (NUKA_CONFIG_DIR / "locale.json").write_text(json.dumps({"lang": locale}, indent=2) + "\n", encoding="utf-8", newline="\n")

    @Property(bool, notify=stateChanged)
    def firewallEnabled(self) -> bool:
        return self._firewall_enabled

    @Slot(bool)
    def setFirewallEnabled(self, enabled: bool) -> None:
        self._firewall_enabled = bool(enabled)
        self.stateChanged.emit()

    @Property("QVariantList", notify=stateChanged)
    def workstationPacks(self) -> list[dict[str, Any]]:
        return copy.deepcopy(self._workstation_packs)

    @Property(int, notify=stateChanged)
    def selectedPackCount(self) -> int:
        return sum(1 for p in self._workstation_packs if p.get("selected"))

    @Slot(str, bool)
    def toggleWorkstationPack(self, pack_id: str, selected: bool) -> None:
        for p in self._workstation_packs:
            if p["id"] == pack_id:
                p["selected"] = bool(selected)
        self.stateChanged.emit()

    def _light_icon_url(self, name: str, src_path: Path) -> str:
        cached = self._light_icon_cache.get(name)
        if cached:
            return cached
        if self._light_icon_dir is None:
            self._light_icon_dir = Path(tempfile.mkdtemp(prefix="nuka-oobe-icons-"))
        out_path = self._light_icon_dir / f"{name}__light.svg"
        try:
            recolored = _recolor_svg_for_light(name, src_path.read_text(encoding="utf-8"))
            out_path.write_text(recolored, encoding="utf-8", newline="\n")
            url = QUrl.fromLocalFile(str(out_path)).toString()
            self._light_icon_cache[name] = url
            return url
        except OSError:
            return QUrl.fromLocalFile(str(src_path)).toString()

    @Slot(str, result=str)
    @Slot(str, str, result=str)
    def iconUrl(self, name: str, _theme_key: str = "") -> str:
        if not name:
            return ""
        svg_path = SCRIPT_DIR / "icons" / f"{name}.svg"
        if not svg_path.exists():
            return ""
        if self._is_dark:
            return QUrl.fromLocalFile(str(svg_path)).toString()
        return self._light_icon_url(name, svg_path)

    # ---------------------- Reactive Properties ----------------------

    @Property(int, notify=stateChanged)
    def currentStep(self) -> int:
        return self._current_step

    @Property(str, notify=stateChanged)
    def themeMode(self) -> str:
        return self._theme_mode

    @Property(str, notify=stateChanged)
    def themeDisplayName(self) -> str:
        return self._tr("alabaster_light") if self._theme_mode == "light" else self._tr("obsidian_dark")

    @Property(bool, notify=stateChanged)
    def proxyCapsuleEnabled(self) -> bool:
        return self._proxy_capsule_enabled

    @Property(bool, notify=stateChanged)
    def batteryPercentEnabled(self) -> bool:
        return self._battery_percent_enabled

    @Property(str, notify=stateChanged)
    def topBarReadySummary(self) -> str:
        return self._tr("top_bar_ready")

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
            return self._tr("sub_ready")
        mode_label = self._tr(f"mode_{self._proxy_mode}")
        if self._proxy_mode == "direct":
            return self._tr("direct_local")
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
            if self._is_zh:
                return f"已导入 · {self._imported_clash_nodes} 节点"
            unit = "node" if self._imported_clash_nodes == 1 else "nodes"
            return f"Imported · {self._imported_clash_nodes} {unit}"
        if self._subscription_saved:
            return self._tr("subscribed")
        mode_label = self._tr(f"mode_{self._proxy_mode}")
        if self._proxy_mode == "direct":
            return mode_label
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
        clamped = max(1, min(7, int(step)))
        if clamped != self._current_step:
            self._current_step = clamped
            self.stateChanged.emit()

    @Slot()
    def nextStep(self) -> None:
        if self._current_step < 7:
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
        new_dark = clean != "light"
        self._user_picked_theme = True
        if clean != self._theme_mode or new_dark != self._is_dark:
            self._theme_mode = clean
            self._is_dark = new_dark
            self.themeChanged.emit()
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
            if self._preview_mode:
                self._subscription_saved = True
                self.proxyChanged.emit()
                self._show_toast("Subscription URL saved", "ok")
                return
            if self._persist_subscription_url():
                self.proxyChanged.emit()
                self._show_toast("Subscription imported into Mihomo profile", "ok")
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
        choices=[1, 2, 3, 4, 5, 6, 7],
        help="Initial wizard step (1..7)",
    )
    parser.add_argument(
        "--preview",
        action="store_true",
        help="Run live read-only Clash detection with isolated temp storage without mutating ~/.config/nuka",
    )
    parser.add_argument(
        "--theme",
        choices=["dark", "light"],
        default=None,
        help="Override initial theme polarity (dark|light)",
    )
    parser.add_argument(
        "--lang",
        default=None,
        help="Override UI language (en|zh)",
    )
    args, qt_args = parser.parse_known_args()

    if not args.force and not args.preview and _oobe_sentinel_path().exists():
        return 0

    os.environ.setdefault("QT_QUICK_CONTROLS_STYLE", "Basic")
    app = QGuiApplication([sys.argv[0], *qt_args])
    app.setApplicationName("nuka-oobe")
    app.setDesktopFileName("nuka-oobe")
    app.setOrganizationName("NukaOS")

    bridge = OobeBridge(
        preview_mode=args.preview,
        theme_override=args.theme,
        lang_override=args.lang,
    )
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
